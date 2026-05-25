#!/usr/bin/env bash
set -euo pipefail
cd /lustre1/liutao/liutao_syy/AMix-1
echo "Checking init FASTA..."
/home/liutao/liutao_syy/lustre1/envs/AMix/bin/python -c "
from pathlib import Path
p = Path('experiments/sepcyss_v9/init_data/AfSepCysS-V9.fasta')
lines = p.read_text().strip().splitlines()
seq = ''.join(l.strip() for l in lines[1:])
print('seq_id:', lines[0])
print('length:', len(seq))
assert len(seq) == 360, f'expected 360 got {len(seq)}'
"
echo "Checking run_tts.sh SepCysS config..."
grep -E '^(INIT_DATA|EXP_BASE_DIR|EVAL_|ROUNDS|NUM_SEQS|TOP_K|INIT_T)=' run_tts.sh
test -x experiments/sepcyss_v9/run_step.sh
echo "Step 0 prep OK"
