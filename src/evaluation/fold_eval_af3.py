# Copyright (c) 2025 Institute for AI Industry Research (AIR), Tsinghua University, and AI For Science Group, Shanghai Artificial Intelligence Laboratory
# SPDX-License-Identifier: Apache-2.0
"""AlphaFold3 batch evaluation for TTS (MSA template reuse + cluster launch modes)."""

from __future__ import annotations

import argparse
import json
import logging
import os
import subprocess
import sys
import time
from pathlib import Path
from typing import Dict, List, Tuple

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from utils import parse_fasta, write_fasta

from evaluation.af3_msa_patch import patch_af3_data_json
from evaluation.af3_output_parser import copy_best_model_cif, parse_af3_output

logger = logging.getLogger(__name__)
logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s | %(levelname)s | %(name)s | %(message)s",
)


def _env_int(name: str, default: int) -> int:
    val = os.environ.get(name)
    return int(val) if val is not None else default


def _resolve_launch_mode(n_jobs: int) -> str:
    mode = os.environ.get("AF3_LAUNCH_MODE", "auto").lower()
    threshold = _env_int("AF3_BATCH_THRESHOLD", 50)
    if mode == "auto":
        return "slurm" if n_jobs >= threshold else "local"
    return mode


def _require_abs(path: Path, var_name: str) -> Path:
    path = path.resolve()
    if not path.is_absolute():
        raise ValueError(f"{var_name} must be an absolute path: {path}")
    return path


def _load_template(template_path: Path) -> Tuple[dict, str]:
    with template_path.open() as handle:
        template = json.load(handle)
    protein = next(entry["protein"] for entry in template["sequences"] if "protein" in entry)
    wt_seq = protein["sequence"]
    return template, wt_seq


def _write_job_jsons(
    sequences,
    template: dict,
    wt_seq: str,
    job_dir: Path,
) -> List[Tuple[str, str, Path]]:
    """Return list of (seq_id, job_name, json_path)."""
    job_dir.mkdir(parents=True, exist_ok=True)
    jobs = []
    for seq in sequences:
        seq_id = seq["id"].split()[0]
        data = patch_af3_data_json(template, seq_id, seq["seq"], wt_seq)
        job_name = data["name"]
        json_path = job_dir / f"{job_name}_data.json"
        with json_path.open("w") as handle:
            json.dump(data, handle)
        jobs.append((seq_id, job_name, json_path))
    return jobs


def _build_local_cmd(work_dir: Path, json_paths: List[Path]) -> List[str]:
    script = os.environ.get("AF3_SINGLE_SCRIPT", "AF3.01RUN.sh")
    return ["bash", str(work_dir / script)] + [str(p) for p in json_paths]


def _build_slurm_cmd(work_dir: Path, job_dir: Path, json_paths: List[Path]) -> List[str]:
    queue = os.environ.get("AF3_SLURM_QUEUE", "l48")
    runner = "bjmurun-l40" if queue == "l40" else "bjmurun-l48"
    threshold = _env_int("AF3_BATCH_THRESHOLD", 50)
    if len(json_paths) >= threshold:
        script = os.environ.get(
            "AF3_INPUT_DIR_SCRIPT",
            "AF3.01RUN.input_dir_noembeddings_v2.sh",
        )
        return [runner, "1", "1", str(work_dir / script), str(job_dir)]
    script = os.environ.get("AF3_SINGLE_SCRIPT", "AF3.01RUN.sh")
    return [runner, "1", "1", str(work_dir / script)] + [str(p) for p in json_paths]


def _wait_for_outputs(
    work_dir: Path,
    jobs: List[Tuple[str, str, Path]],
    timeout_sec: int,
    poll_interval: int,
) -> None:
    pending = {job_name: _output_dir_name(job_name) for _, job_name, _ in jobs}
    deadline = time.time() + timeout_sec
    while pending and time.time() < deadline:
        done = []
        for job_name, out_name in pending.items():
            ranking = work_dir / out_name / f"{out_name}_ranking_scores.csv"
            if ranking.exists():
                done.append(job_name)
        for job_name in done:
            del pending[job_name]
        if pending:
            logger.info("Waiting for AF3 outputs (%d remaining)...", len(pending))
            time.sleep(poll_interval)
    if pending:
        raise TimeoutError(
            f"Timed out waiting for AF3 outputs: {sorted(pending.keys())}"
        )


def _output_dir_name(job_name: str) -> str:
    return job_name.lower()


def run_af3_jobs(
    jobs: List[Tuple[str, str, Path]],
    work_dir: Path,
    job_dir: Path,
    dry_run: bool = False,
) -> None:
    launch_mode = _resolve_launch_mode(len(jobs))
    json_paths = [p for _, _, p in jobs]

    if launch_mode == "local":
        cmd = _build_local_cmd(work_dir, json_paths)
    else:
        cmd = _build_slurm_cmd(work_dir, job_dir, json_paths)

    logger.info("AF3 launch mode=%s, n_jobs=%d", launch_mode, len(jobs))
    logger.info("Command: %s", " ".join(cmd))

    if dry_run:
        return

    subprocess.run(cmd, cwd=str(work_dir), check=True)

    timeout = _env_int("AF3_WAIT_TIMEOUT_SEC", 86400)
    poll = _env_int("AF3_POLL_INTERVAL_SEC", 60)
    _wait_for_outputs(work_dir, jobs, timeout, poll)


def annotate_fasta_from_outputs(
    sequences,
    jobs: List[Tuple[str, str, Path]],
    work_dir: Path,
    struct_dir: Path,
) -> None:
    job_map = {seq_id: job_name for seq_id, job_name, _ in jobs}
    for seq in sequences:
        seq_id = seq["id"].split()[0]
        job_name = job_map.get(seq_id)
        if not job_name:
            continue
        out_name = _output_dir_name(job_name)
        output_dir = work_dir / out_name
        try:
            scores = parse_af3_output(output_dir, job_name)
        except FileNotFoundError as exc:
            logger.error("AF3 output missing for %s: %s", seq_id, exc)
            continue
        seq.setdefault("annotations", {})
        seq["annotations"]["pLDDT"] = f"{scores['pLDDT']:.2f}"
        seq["annotations"]["pTM"] = f"{scores['pTM']:.3f}"
        copy_best_model_cif(output_dir, job_name, struct_dir / f"{seq_id}.cif")


def main():
    parser = argparse.ArgumentParser(description="AF3 structure evaluation for TTS")
    parser.add_argument("-i", "--fasta", required=True, help="Input FASTA file")
    parser.add_argument("-o", "--output-dir", required=True, help="Output directory for structures")
    parser.add_argument("--dry-run", action="store_true", help="Only generate job JSON and print command")
    args = parser.parse_args()

    work_dir = os.environ.get("AF3_WORK_DIR")
    template_path = os.environ.get("AF3_MSA_DATA_TEMPLATE")
    job_dir_env = os.environ.get("AF3_JOB_DIR")

    if not work_dir:
        raise EnvironmentError("AF3_WORK_DIR is not set")
    if not template_path:
        raise EnvironmentError("AF3_MSA_DATA_TEMPLATE is not set")
    if not job_dir_env:
        raise EnvironmentError("AF3_JOB_DIR is not set (must be absolute path for slurm)")

    work_dir = Path(work_dir)
    template_path = Path(template_path)
    job_dir = _require_abs(Path(job_dir_env), "AF3_JOB_DIR")
    struct_dir = Path(args.output_dir)
    struct_dir.mkdir(parents=True, exist_ok=True)

    sequences = parse_fasta(args.fasta)
    template, wt_seq = _load_template(template_path)
    jobs = _write_job_jsons(sequences, template, wt_seq, job_dir)

    run_af3_jobs(jobs, work_dir, job_dir, dry_run=args.dry_run)

    if not args.dry_run:
        annotate_fasta_from_outputs(sequences, jobs, work_dir, struct_dir)
        write_fasta(sequences, args.fasta)


if __name__ == "__main__":
    main()
