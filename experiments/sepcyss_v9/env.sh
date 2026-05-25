#!/usr/bin/env bash
# SepCysS pipeline environment (sourced by run_step.sh and scripts)
PROJECT_ROOT="/lustre1/liutao/liutao_syy/AMix-1"
CONDA_ENV="/home/liutao/liutao_syy/lustre1/envs/AMix"
OPENFOLD_DIR="${PROJECT_ROOT}/experiments/sepcyss_v9/third_party/openfold"

export PATH="${CONDA_ENV}/bin:${PATH}"
export HF_ENDPOINT="${HF_ENDPOINT:-https://hf-mirror.com}"
export HUGGINGFACE_HUB_ENDPOINT="${HUGGINGFACE_HUB_ENDPOINT:-https://hf-mirror.com}"

if [[ ! -d "${OPENFOLD_DIR}/openfold" ]]; then
  echo "Cloning openfold v2.2.0 for ESM-Fold dependency..."
  mkdir -p "$(dirname "${OPENFOLD_DIR}")"
  git clone --depth 1 https://github.com/aqlaboratory/openfold.git "${OPENFOLD_DIR}"
  (cd "${OPENFOLD_DIR}" && git fetch --depth 1 origin 4b41059694619831a7db195b7e0988fc4ff3a307 && git checkout 4b41059694619831a7db195b7e0988fc4ff3a307)
fi

# Build CPU stub for attn_core_inplace_cuda if missing (ESM-Fold dependency)
shopt -s nullglob
stub_so=("${OPENFOLD_DIR}"/attn_core_inplace_cuda*.so)
if (( ${#stub_so[@]} == 0 )); then
  echo "Building openfold attn_core_inplace_cuda CPU stub..."
  (cd "${OPENFOLD_DIR}" && python setup_stub.py build_ext --inplace)
fi
shopt -u nullglob

COMPAT_SCRIPT="${PROJECT_ROOT}/experiments/sepcyss_v9/scripts/apply_openfold_compat.sh"
if [[ -f "${COMPAT_SCRIPT}" ]]; then
  bash "${COMPAT_SCRIPT}" "${OPENFOLD_DIR}"
fi

export PYTHONPATH="${OPENFOLD_DIR}:${PYTHONPATH:-}"
