# Copyright (c) 2025 Institute for AI Industry Research (AIR), Tsinghua University, and AI For Science Group, Shanghai Artificial Intelligence Laboratory
# SPDX-License-Identifier: Apache-2.0
"""ESM2 pseudo-log-likelihood fitness relative to WT reference sequence."""

from __future__ import annotations

import logging
import os
from pathlib import Path
from typing import Dict, List, Optional, Tuple

import torch

logger = logging.getLogger(__name__)

# fair-esm hub name; weights loaded from ESM_FITNESS_CHECKPOINT (.pt), not Meta CDN
DEFAULT_MODEL = "esm2_t36_3B_UR50D"

_model_cache: Dict[str, Tuple] = {}


def _default_checkpoint_path() -> Path:
    env_path = os.environ.get("ESM_FITNESS_CHECKPOINT")
    if env_path:
        return Path(env_path)
    # src/checkpoints/ relative to this file
    return Path(__file__).resolve().parents[1] / "checkpoints" / "esm2_t36_3B_UR50D.pt"


def _load_reference_seq(init_data: str) -> str:
    from utils import parse_fasta

    for ext in (".fasta", ".a3m"):
        path = os.path.join(init_data, f"AfSepCysS-V9{ext}")
        if os.path.exists(path):
            seqs = parse_fasta(path)
            if seqs:
                return seqs[0]["seq"]
    for name in os.listdir(init_data):
        if name.endswith((".fasta", ".a3m")):
            seqs = parse_fasta(os.path.join(init_data, name))
            if seqs:
                return seqs[0]["seq"]
    raise FileNotFoundError(f"No reference FASTA/A3M found under init_data: {init_data}")


def _get_model(model_name: str):
    cache_key = f"{model_name}:{_default_checkpoint_path()}"
    if cache_key in _model_cache:
        return _model_cache[cache_key]

    import esm

    ckpt = _default_checkpoint_path()
    if ckpt.is_file():
        logger.info("Loading ESM fitness model from local checkpoint: %s", ckpt)
        model, alphabet = esm.pretrained.load_model_and_alphabet_local(str(ckpt))
    else:
        logger.warning(
            "Local checkpoint not found (%s); falling back to esm.pretrained hub download",
            ckpt,
        )
        model, alphabet = esm.pretrained.load_model_and_alphabet(model_name)

    model = model.eval()
    device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
    model = model.to(device)
    batch_converter = alphabet.get_batch_converter()
    _model_cache[cache_key] = (model, alphabet, batch_converter, device)
    return _model_cache[cache_key]


def compute_pll(sequence: str, model_name: str = DEFAULT_MODEL) -> float:
    """Masked pseudo-log-likelihood for a single protein sequence."""
    model, alphabet, batch_converter, device = _get_model(model_name)
    mask_idx = alphabet.mask_idx
    data = [("seq", sequence)]
    _, _, tokens = batch_converter(data)
    tokens = tokens.to(device)

    log_probs = []
    seq_len = tokens.size(1) - 2  # exclude BOS/EOS
    with torch.no_grad():
        for pos in range(1, seq_len + 1):
            masked = tokens.clone()
            original = masked[0, pos].item()
            masked[0, pos] = mask_idx
            out = model(masked)
            token_log_probs = torch.log_softmax(out["logits"], dim=-1)
            log_probs.append(token_log_probs[0, pos, original].item())
    return float(sum(log_probs))


def evaluate_sequences(
    sequences: List[Dict],
    wt_seq: str,
    model_name: Optional[str] = None,
) -> Dict[str, Dict[str, float]]:
    model_name = model_name or os.environ.get("ESM_FITNESS_MODEL", DEFAULT_MODEL)
    wt_pll = compute_pll(wt_seq, model_name)
    logger.info("WT PLL=%.4f (model=%s)", wt_pll, model_name)

    results = {}
    for seq in sequences:
        seq_id = seq["id"].split()[0]
        pll = compute_pll(seq["seq"], model_name)
        fitness = pll - wt_pll
        results[seq_id] = {"esm_pll": pll, "esm_fitness": fitness}
        logger.info("%s esm_pll=%.4f esm_fitness=%.4f", seq_id, pll, fitness)
    return results
