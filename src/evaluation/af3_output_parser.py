# Copyright (c) 2025 Institute for AI Industry Research (AIR), Tsinghua University, and AI For Science Group, Shanghai Artificial Intelligence Laboratory
# SPDX-License-Identifier: Apache-2.0
"""Parse AlphaFold3 output directories into TTS-compatible pLDDT / pTM scores."""

from __future__ import annotations

import csv
import json
import logging
import shutil
from pathlib import Path
from typing import Dict, Optional, Tuple

logger = logging.getLogger(__name__)


def _output_dir_name(job_name: str) -> str:
    return job_name.lower()


def find_best_sample(output_dir: Path, job_name: str) -> Tuple[int, int, float]:
    ranking_file = output_dir / f"{_output_dir_name(job_name)}_ranking_scores.csv"
    if not ranking_file.exists():
        ranking_file = output_dir / f"{job_name}_ranking_scores.csv"
    if not ranking_file.exists():
        raise FileNotFoundError(f"Missing ranking scores: {ranking_file}")

    best_seed, best_sample, best_score = -1, -1, float("-inf")
    with ranking_file.open(newline="") as handle:
        reader = csv.DictReader(handle)
        for row in reader:
            score = float(row["ranking_score"])
            if score > best_score:
                best_score = score
                best_seed = int(row["seed"])
                best_sample = int(row["sample"])
    if best_seed < 0:
        raise ValueError(f"No ranking scores parsed from {ranking_file}")
    return best_seed, best_sample, best_score


def parse_af3_output(
    output_dir: Path,
    job_name: str,
    plddt_chain: str = "A",
) -> Dict[str, float]:
    """Return pLDDT (chain mean), pTM (iptm), ranking_score for best AF3 sample."""
    base = _output_dir_name(job_name)
    seed, sample, ranking_score = find_best_sample(output_dir, job_name)

    sample_dir = output_dir / f"seed-{seed}_sample-{sample}"
    conf_path = sample_dir / f"{base}_seed-{seed}_sample-{sample}_confidences.json"
    summary_path = sample_dir / f"{base}_seed-{seed}_sample-{sample}_summary_confidences.json"
    if not conf_path.exists():
        conf_path = sample_dir / f"{job_name}_seed-{seed}_sample-{sample}_confidences.json"
    if not summary_path.exists():
        summary_path = sample_dir / f"{job_name}_seed-{seed}_sample-{sample}_summary_confidences.json"

    with conf_path.open() as handle:
        conf = json.load(handle)
    with summary_path.open() as handle:
        summary = json.load(handle)

    chain_plddts = []
    for chain_id, plddt in zip(conf["atom_chain_ids"], conf["atom_plddts"]):
        if chain_id == plddt_chain:
            chain_plddts.append(plddt)
    if not chain_plddts:
        raise ValueError(f"Chain {plddt_chain} not found in {conf_path}")

    mean_plddt = sum(chain_plddts) / len(chain_plddts)
    iptm = float(summary.get("iptm", summary.get("ptm", 0.0)))

    return {
        "pLDDT": round(mean_plddt, 2),
        "pTM": round(iptm, 3),
        "ranking_score": round(ranking_score, 4),
        "best_seed": seed,
        "best_sample": sample,
    }


def copy_best_model_cif(
    output_dir: Path,
    job_name: str,
    dest_cif: Path,
) -> Optional[Path]:
    """Copy best-sample model CIF to dest_cif; return path or None if missing."""
    base = _output_dir_name(job_name)
    seed, sample, _ = find_best_sample(output_dir, job_name)
    sample_dir = output_dir / f"seed-{seed}_sample-{sample}"
    cif_path = sample_dir / f"{base}_seed-{seed}_sample-{sample}_model.cif"
    if not cif_path.exists():
        cif_path = sample_dir / f"{job_name}_seed-{seed}_sample-{sample}_model.cif"
    if not cif_path.exists():
        logger.warning("Best model CIF not found for %s under %s", job_name, output_dir)
        return None
    dest_cif.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(cif_path, dest_cif)
    return dest_cif
