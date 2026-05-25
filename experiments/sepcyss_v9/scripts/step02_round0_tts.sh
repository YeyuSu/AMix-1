#!/usr/bin/env bash
# Step 2: Round0 AMix-1 EvoAMix-1 TTS (F_struct / pLDDT)
set -euo pipefail
cd /lustre1/liutao/liutao_syy/AMix-1

EXP_DIR="/lustre1/liutao/liutao_syy/AMix-1/experiments/sepcyss_v9/round0_runs/50_50_10_pLDDT"
if [[ -d "${EXP_DIR}" ]]; then
  echo "Removing previous failed/incomplete run: ${EXP_DIR}"
  rm -rf "${EXP_DIR}"
fi

echo "Baseline pLDDT threshold: EVAL_FILTER=pLDDT>=75 (V9 baseline=77.60)"
./run_tts.sh \
  --rounds 10 \
  --num-seqs 50 \
  --top-k 10 \
  --infer-step 50 \
  --eval-task-weights "pLDDT:1.0" \
  --eval-filter "pLDDT>=75" \
  --esm-fold-gpus 1
