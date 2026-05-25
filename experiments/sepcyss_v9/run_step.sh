#!/usr/bin/env bash
# SepCysS V9 pipeline step runner: timestamped log + duration + exit code tracking
# Usage: ./run_step.sh <step_name> <command...>
set -uo pipefail

STEP_NAME="${1:?step name required}"
shift

PROJECT_ROOT="/lustre1/liutao/liutao_syy/AMix-1"
EXP_ROOT="${PROJECT_ROOT}/experiments/sepcyss_v9"
LOG_DIR="${EXP_ROOT}/logs"
MAIN_LOG="${LOG_DIR}/sepcyss_v9_pipeline.log"
STEP_LOG="${LOG_DIR}/${STEP_NAME}.log"
CONDA_ENV="/home/liutao/liutao_syy/lustre1/envs/AMix"
TMP_LOG="$(mktemp)"
ENV_SH="${EXP_ROOT}/env.sh"

STEP_START_TS="$(date '+%Y-%m-%d %H:%M:%S')"
STEP_START_EPOCH="$(date +%s)"

mkdir -p "${LOG_DIR}"

if [[ -f "${ENV_SH}" ]]; then
    # shellcheck disable=SC1090
    source "${ENV_SH}"
fi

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

log_block() {
    local msg="$1"
    echo ""
    echo "================================================================"
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] ${msg}"
    echo "================================================================"
}

{
    log_block "STEP: ${STEP_NAME}"
    echo "Started at: ${STEP_START_TS} (epoch ${STEP_START_EPOCH})"
    echo "Hostname: $(hostname)"
    echo "User: $(whoami)"
    echo "PWD: $(pwd)"
    echo "Git branch: $(git -C "${PROJECT_ROOT}" rev-parse --abbrev-ref HEAD 2>/dev/null || echo unknown)"
    echo "Git commit: $(git -C "${PROJECT_ROOT}" rev-parse HEAD 2>/dev/null || echo unknown)"
    echo "Conda env: ${CONDA_ENV}"
    export PATH="${CONDA_ENV}/bin:${PATH}"
    export HF_ENDPOINT="${HF_ENDPOINT:-https://hf-mirror.com}"
    export HUGGINGFACE_HUB_ENDPOINT="${HUGGINGFACE_HUB_ENDPOINT:-https://hf-mirror.com}"
    echo "Python: $(which python 2>/dev/null) ($(python --version 2>&1))"
    echo "Command: $*"
    echo ""
} >> "${TMP_LOG}" 2>&1

set +e
(
    if [[ -f "${ENV_SH}" ]]; then
        # shellcheck disable=SC1090
        source "${ENV_SH}"
    else
        export PATH="${CONDA_ENV}/bin:${PATH}"
        export HF_ENDPOINT="${HF_ENDPOINT:-https://hf-mirror.com}"
        export HUGGINGFACE_HUB_ENDPOINT="${HUGGINGFACE_HUB_ENDPOINT:-https://hf-mirror.com}"
    fi
    cd "${PROJECT_ROOT}"
    "$@"
) >> "${TMP_LOG}" 2>&1
RC=$?
set -e

STEP_END_TS="$(date '+%Y-%m-%d %H:%M:%S')"
STEP_END_EPOCH="$(date +%s)"
STEP_ELAPSED=$((STEP_END_EPOCH - STEP_START_EPOCH))
STEP_ELAPSED_FMT="$(format_elapsed "${STEP_ELAPSED}")"

{
    echo ""
    echo "Finished at: ${STEP_END_TS} (epoch ${STEP_END_EPOCH})"
    echo "Elapsed: ${STEP_ELAPSED_FMT} (${STEP_ELAPSED}s)"
    echo "Exit code: ${RC}"
    if [[ ${RC} -eq 0 ]]; then
        echo "RESULT: SUCCESS"
    else
        echo "RESULT: FAILED"
    fi
    log_block "END STEP: ${STEP_NAME} | elapsed ${STEP_ELAPSED_FMT}"
} >> "${TMP_LOG}" 2>&1

cat "${TMP_LOG}" | tee -a "${MAIN_LOG}" "${STEP_LOG}"
rm -f "${TMP_LOG}"

exit "${RC}"
