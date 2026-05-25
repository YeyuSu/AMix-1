#!/usr/bin/env bash
# SepCysS V9 pipeline step runner: log + exit code tracking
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

mkdir -p "${LOG_DIR}"

if [[ -f "${ENV_SH}" ]]; then
    # shellcheck disable=SC1090
    source "${ENV_SH}"
fi

log_block() {
    local msg="$1"
    echo ""
    echo "================================================================"
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] ${msg}"
    echo "================================================================"
}

{
    log_block "STEP: ${STEP_NAME}"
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

{
    echo ""
    echo "Exit code: ${RC}"
    if [[ ${RC} -eq 0 ]]; then
        echo "RESULT: SUCCESS"
    else
        echo "RESULT: FAILED"
    fi
    log_block "END STEP: ${STEP_NAME}"
} >> "${TMP_LOG}" 2>&1

cat "${TMP_LOG}" | tee -a "${MAIN_LOG}" "${STEP_LOG}"
rm -f "${TMP_LOG}"

exit "${RC}"
