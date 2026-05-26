#!/usr/bin/env bash
# Step 2: Round0 AMix-1 EvoAMix-1 TTS (AF3 pLDDT + ESM fitness)
set -euo pipefail
cd /lustre1/liutao/liutao_syy/AMix-1

EXP_DIR="/lustre1/liutao/liutao_syy/AMix-1/experiments/sepcyss_v9/round0_runs/50_50_10_af3_esm"
if [[ -d "${EXP_DIR}" ]]; then
  echo "Removing previous failed/incomplete run: ${EXP_DIR}"
  rm -rf "${EXP_DIR}"
fi

echo "Round0: STRUCTURE_BACKEND=af3, EVAL_FILTER=pLDDT>=75,esm_fitness>=0"
./run_tts.sh \
  --rounds 10 \
  --num-seqs 50 \
  --top-k 10 \
  --infer-step 50 \
  --structure-backend af3 \
  --eval-task-weights "pLDDT:0.6,esm_fitness:0.4" \
  --eval-filter "pLDDT>=75,esm_fitness>=0" \
  --esm-fold-gpus 1
