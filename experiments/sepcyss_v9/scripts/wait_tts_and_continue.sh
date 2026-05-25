#!/usr/bin/env bash
# Wait for Step 2 TTS to finish, then run Step 3 + git commits (timestamped log)
set -uo pipefail

PROJECT_ROOT="/lustre1/liutao/liutao_syy/AMix-1"
EXP_ROOT="${PROJECT_ROOT}/experiments/sepcyss_v9"
EXP_DIR="${EXP_ROOT}/round0_runs/50_50_10_pLDDT"
TTS_LOG="${EXP_DIR}/tts.log"
FINAL_JSON="${EXP_DIR}/round_10/filtered_sequences_round_10.json"
WATCHER_LOG="${EXP_ROOT}/logs/pipeline_watcher.log"
POLL_SEC="${POLL_SEC:-300}"
WATCHER_START_TS="$(date '+%Y-%m-%d %H:%M:%S')"
WATCHER_START_EPOCH="$(date +%s)"

GIT=(git -C "${PROJECT_ROOT}" -c user.name=liutao_syy -c user.email=liutao_syy@users.noreply.github.com)

log() {
  local msg="[$(date '+%Y-%m-%d %H:%M:%S')] $*"
  echo "${msg}" | tee -a "${WATCHER_LOG}"
}

format_elapsed() {
  local total="$1"
  local h=$((total / 3600))
  local m=$(((total % 3600) / 60))
  local s=$((total % 60))
  if (( h > 0 )); then
    printf '%dh %dm %ds' "${h}" "${m}" "${s}"
  elif (( m > 0 )); then
    printf '%dm %ds' "${m}" "${s}"
  else
    printf '%ds' "${s}"
  fi
}

current_round() {
  if [[ -f "${TTS_LOG}" ]]; then
    grep -oE 'Starting round [0-9]+' "${TTS_LOG}" 2>/dev/null | tail -1 | awk '{print $3}'
  else
    echo "?"
  fi
}

tts_running() {
  pgrep -f "tts_EvoAMix-1.py.*50_50_10_pLDDT" >/dev/null 2>&1
}

write_tts_summary() {
  local summary="${EXP_ROOT}/logs/round0_tts_summary.txt"
  local tts_first tts_last
  tts_first="$(grep -m1 '^2026-' "${TTS_LOG}" 2>/dev/null || echo unknown)"
  tts_last="$(grep '^2026-' "${TTS_LOG}" 2>/dev/null | tail -1 || echo unknown)"
  {
    echo "generated_at=$(date '+%Y-%m-%d %H:%M:%S')"
    echo "exp_dir=${EXP_DIR}"
    echo "tts_log_first_line=${tts_first}"
    echo "tts_log_last_line=${tts_last}"
    echo "watcher_started=${WATCHER_START_TS}"
    echo "watcher_finished=$(date '+%Y-%m-%d %H:%M:%S')"
    echo "watcher_elapsed=$(format_elapsed $(($(date +%s) - WATCHER_START_EPOCH)))"
    echo ""
    echo "--- tts.log tail (last 30 lines) ---"
    tail -30 "${TTS_LOG}" 2>/dev/null || true
  } > "${summary}"
  log "Wrote TTS summary -> ${summary}"
}

commit_step2_fixes() {
  local staged=0
  for f in \
    run_tts.sh \
    src/evaluation/metrics.py \
    experiments/sepcyss_v9/env.sh \
    experiments/sepcyss_v9/run_step.sh \
    experiments/sepcyss_v9/scripts/step02_round0_tts.sh \
    experiments/sepcyss_v9/scripts/apply_openfold_compat.sh \
    experiments/sepcyss_v9/scripts/step03_export_candidates.sh \
    experiments/sepcyss_v9/scripts/wait_tts_and_continue.sh; do
    if [[ -f "${PROJECT_ROOT}/${f}" ]]; then
      "${GIT[@]}" add "${f}" && staged=1
    fi
  done
  if [[ ${staged} -eq 1 ]] && ! "${GIT[@]}" diff --cached --quiet; then
    log "Committing Step 2 infrastructure fixes..."
    "${GIT[@]}" commit -m "$(cat <<'EOF'
fix(sepcyss): TTS env, openfold compat, timestamped step logs

Use AMix python for fold_eval subprocesses, propagate run_tts exit codes,
patch openfold for flash_attn 2.7.x, and record step start/end/elapsed in logs.
EOF
)"
  else
    log "Step 2 fix commit skipped (nothing new to commit)"
  fi
}

commit_step2_results() {
  write_tts_summary
  "${GIT[@]}" add \
    "${EXP_DIR}/config.json" \
    "${EXP_ROOT}/logs/round0_tts_summary.txt" \
    "${EXP_ROOT}/logs/step02_round0_tts.log" \
    "${EXP_ROOT}/logs/sepcyss_v9_pipeline.log" \
    "${EXP_ROOT}/logs/pipeline_watcher.log" 2>/dev/null || true
  if ! "${GIT[@]}" diff --cached --quiet; then
    log "Committing Step 2 TTS completion summary..."
    "${GIT[@]}" commit -m "$(cat <<'EOF'
sepcyss(step2): Round0 TTS complete (pLDDT filter, 10 rounds)

Record config and timestamped run summary; large TTS artifacts remain gitignored.
EOF
)"
  fi
}

commit_step3_results() {
  "${GIT[@]}" add \
    experiments/sepcyss_v9/candidates/round0_top20.fasta \
    experiments/sepcyss_v9/candidates/summary.csv \
    experiments/sepcyss_v9/logs/step03_export_candidates.log \
    experiments/sepcyss_v9/logs/sepcyss_v9_pipeline.log \
    experiments/sepcyss_v9/logs/pipeline_watcher.log
  if ! "${GIT[@]}" diff --cached --quiet; then
    log "Committing Step 3 export results..."
    "${GIT[@]}" commit -m "$(cat <<'EOF'
sepcyss(step3): export Round0 top-20 pLDDT candidates

FASTA and CSV summary for wet-lab selection after 10-round TTS.
EOF
)"
  fi
}

mkdir -p "${EXP_ROOT}/logs"
log "Watcher started (poll every ${POLL_SEC}s). Waiting for TTS in ${EXP_DIR}"

while tts_running; do
  rnd="$(current_round)"
  log "TTS running... latest round=${rnd:-unknown} (next check in ${POLL_SEC}s)"
  sleep "${POLL_SEC}"
done

log "TTS process exited. Verifying artifacts..."

if [[ ! -f "${FINAL_JSON}" ]]; then
  log "ERROR: TTS finished but missing ${FINAL_JSON}"
  if [[ -f "${TTS_LOG}" ]] && grep -q Traceback "${TTS_LOG}"; then
    log "Traceback found in tts.log — see ${TTS_LOG}"
  fi
  exit 1
fi

if [[ -f "${TTS_LOG}" ]] && grep -q Traceback "${TTS_LOG}"; then
  log "WARNING: Traceback present in tts.log but final JSON exists; continuing cautiously"
fi

log "TTS success confirmed at $(date '+%Y-%m-%d %H:%M:%S'). Total watcher wait: $(format_elapsed $(($(date +%s) - WATCHER_START_EPOCH)))"

cd "${PROJECT_ROOT}"
commit_step2_fixes
commit_step2_results

log "Starting Step 3: export candidates..."
if bash "${EXP_ROOT}/run_step.sh" step03_export_candidates bash "${EXP_ROOT}/scripts/step03_export_candidates.sh"; then
  log "Step 3 completed successfully at $(date '+%Y-%m-%d %H:%M:%S')"
  commit_step3_results
  log "Pipeline Step 2→3 done. Latest commits:"
  "${GIT[@]}" log --oneline -5 | tee -a "${WATCHER_LOG}"
else
  log "ERROR: Step 3 failed — see ${EXP_ROOT}/logs/step03_export_candidates.log"
  exit 1
fi
