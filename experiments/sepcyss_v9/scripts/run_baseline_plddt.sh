#!/usr/bin/env bash
# Baseline structure scores for AfSepCysS-V9 (AF3 or ESMFold via STRUCTURE_BACKEND)
set -euo pipefail
cd /lustre1/liutao/liutao_syy/AMix-1/src
FASTA="../experiments/sepcyss_v9/init_data/AfSepCysS-V9.fasta"
OUTDIR="../experiments/sepcyss_v9/baseline_fold"
mkdir -p "$OUTDIR"

BACKEND="${STRUCTURE_BACKEND:-af3}"
echo "Structure backend: ${BACKEND}"
echo "Input: $FASTA"

python - <<PY
import os
import sys
sys.path.insert(0, ".")
from evaluation.metrics import evaluate_structure
import argparse

args = argparse.Namespace(
    init_data="../experiments/sepcyss_v9/init_data",
    structure_backend="${BACKEND}",
    af3_dry_run=False,
)
evaluate_structure("${FASTA}", structure_gpus=1, args=args)
PY

python - <<'PY'
import sys
sys.path.insert(0, ".")
from utils import parse_fasta
seqs = parse_fasta("../experiments/sepcyss_v9/init_data/AfSepCysS-V9.fasta")
if not seqs or 'pLDDT' not in seqs[0].get('annotations', {}):
    raise SystemExit("pLDDT not found in annotated FASTA")
plddt = float(seqs[0]['annotations']['pLDDT'])
ptm = float(seqs[0]['annotations'].get('pTM', 0))
out = "../experiments/sepcyss_v9/baseline_plddt.txt"
with open(out, 'w') as f:
    f.write(f"mutant_id=AfSepCysS-V9\n")
    f.write(f"sequence_length={len(seqs[0]['seq'])}\n")
    f.write(f"pLDDT={plddt:.2f}\n")
    f.write(f"pTM={ptm:.3f}\n")
print(f"baseline pLDDT={plddt:.2f} pTM={ptm:.3f} -> {out}")
PY
