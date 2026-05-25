#!/usr/bin/env bash
# Step 3: Export Top-N candidates from completed Round0 TTS run
set -euo pipefail
cd /lustre1/liutao/liutao_syy/AMix-1

EXP_DIR="experiments/sepcyss_v9/round0_runs/50_50_10_pLDDT"
FINAL_JSON="${EXP_DIR}/round_10/filtered_sequences_round_10.json"

if [[ ! -f "${FINAL_JSON}" ]]; then
  echo "[$(date '+%Y-%m-%d %H:%M:%S')] ERROR: TTS not complete, missing ${FINAL_JSON}"
  exit 1
fi

mkdir -p experiments/sepcyss_v9/candidates

python experiments/sepcyss_v9/scripts/export_candidates.py \
  --exp-dir "${EXP_DIR}" \
  --round 10 \
  --top-n 20 \
  --out-fasta experiments/sepcyss_v9/candidates/round0_top20.fasta \
  --out-csv experiments/sepcyss_v9/candidates/summary.csv \
  --baseline-plddt 77.60

echo "[$(date '+%Y-%m-%d %H:%M:%S')] Exported candidates:"
ls -la experiments/sepcyss_v9/candidates/round0_top20.fasta experiments/sepcyss_v9/candidates/summary.csv
