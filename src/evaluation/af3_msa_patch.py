# Copyright (c) 2025 Institute for AI Industry Research (AIR), Tsinghua University, and AI For Science Group, Shanghai Artificial Intelligence Laboratory
# SPDX-License-Identifier: Apache-2.0
"""Patch AF3 data.json templates for single-point mutants while reusing MSA hits."""

from __future__ import annotations

import copy
import logging
import re
from typing import Any, Dict

logger = logging.getLogger(__name__)

QUERY_HEADER = ">query"


def replace_msa_query(msa_a3m: str, new_query_seq: str) -> str:
    """Replace only the >query block; preserve all homolog rows."""
    if not msa_a3m:
        return msa_a3m

    lines = msa_a3m.splitlines()
    out = []
    i = 0
    replaced = False
    while i < len(lines):
        line = lines[i]
        if line.strip() == QUERY_HEADER:
            out.append(QUERY_HEADER)
            out.append(new_query_seq)
            replaced = True
            i += 1
            while i < len(lines) and not lines[i].startswith(">"):
                i += 1
            continue
        out.append(line)
        i += 1

    if not replaced:
        raise ValueError("MSA block missing >query header")
    return "\n".join(out)


def count_mutations(wt: str, mutant: str) -> int:
    """Hamming distance between aligned sequences of equal length."""
    if len(wt) != len(mutant):
        return max(len(wt), len(mutant))
    return sum(a != b for a, b in zip(wt, mutant))


def _sanitize_job_name(seq_id: str) -> str:
    name = re.sub(r"[^A-Za-z0-9_]+", "_", seq_id)
    return name.strip("_") or "seq"


def patch_af3_data_json(
    template: Dict[str, Any],
    seq_id: str,
    mutant_seq: str,
    wt_seq: str,
    job_name_prefix: str = "AfSepCysS_V9",
) -> Dict[str, Any]:
    """Deep-copy data.json template; patch sequence + both MSAs."""
    data = copy.deepcopy(template)
    n_mut = count_mutations(wt_seq, mutant_seq)
    if n_mut != 1:
        logger.warning(
            "Expected single-point mutant for %s (mutations=%d); MSA query will still be patched",
            seq_id,
            n_mut,
        )

    if len(mutant_seq) >= 209 and mutant_seq[208] != "K":
        logger.warning(
            "Position 209 is not Lys in %s; Schiff-base bondedAtomPairs may be invalid",
            seq_id,
        )

    protein_entry = None
    for entry in data.get("sequences", []):
        if "protein" in entry:
            protein_entry = entry["protein"]
            break
    if protein_entry is None:
        raise ValueError("AF3 template missing protein sequence entry")

    protein_entry["sequence"] = mutant_seq
    for msa_key in ("unpairedMsa", "pairedMsa"):
        if msa_key in protein_entry and protein_entry[msa_key]:
            protein_entry[msa_key] = replace_msa_query(protein_entry[msa_key], mutant_seq)

    safe_id = _sanitize_job_name(seq_id)
    data["name"] = f"{job_name_prefix}_{safe_id}"
    return data
