#!/usr/bin/env bash
# SepCysS pipeline environment (sourced by run_step.sh and scripts)
PROJECT_ROOT="/lustre1/liutao/liutao_syy/AMix-1"
CONDA_ENV="/home/liutao/liutao_syy/lustre1/envs/AMix"
OPENFOLD_DIR="${PROJECT_ROOT}/experiments/sepcyss_v9/third_party/openfold"

export PATH="${CONDA_ENV}/bin:${PATH}"

# HuggingFace：集群统一走 hf-mirror（见 AGENTS.md）
export HF_ENDPOINT="${HF_ENDPOINT:-https://hf-mirror.com}"
export HUGGINGFACE_HUB_ENDPOINT="${HUGGINGFACE_HUB_ENDPOINT:-https://hf-mirror.com}"
export HF_HOME="${HF_HOME:-/appsnew/home/liutao/liutao_syy/lustre1/.cache/huggingface}"
export HF_HUB_CACHE="${HF_HUB_CACHE:-${HF_HOME}/hub}"
export TRANSFORMERS_CACHE="${TRANSFORMERS_CACHE:-${HF_HOME}}"

# ESM2 3B fitness（fair-esm 本地 .pt，与 ESM-Fold 共用 src/checkpoints/）
export ESM_FITNESS_MODEL="${ESM_FITNESS_MODEL:-esm2_t36_3B_UR50D}"
export ESM_FITNESS_CHECKPOINT="${ESM_FITNESS_CHECKPOINT:-${PROJECT_ROOT}/src/checkpoints/esm2_t36_3B_UR50D.pt}"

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

# AlphaFold3 defaults (override AF3_WORK_DIR locally; see AGENTS.md)
export STRUCTURE_BACKEND="${STRUCTURE_BACKEND:-af3}"
export AF3_JOB_DIR="${AF3_JOB_DIR:-${PROJECT_ROOT}/experiments/sepcyss_v9/af3_jobs}"
export AF3_MSA_DATA_TEMPLATE="${AF3_MSA_DATA_TEMPLATE:-${PROJECT_ROOT}/AF3_example/afsepcyss_v9dimer_phsh/afsepcyss_v9dimer_phsh_data.json}"
export AF3_LAUNCH_MODE="${AF3_LAUNCH_MODE:-auto}"
export AF3_BATCH_THRESHOLD="${AF3_BATCH_THRESHOLD:-50}"
export AF3_SLURM_QUEUE="${AF3_SLURM_QUEUE:-l48}"
export AF3_INPUT_DIR_SCRIPT="${AF3_INPUT_DIR_SCRIPT:-AF3.01RUN.input_dir_noembeddings_v2.sh}"
export AF3_SINGLE_SCRIPT="${AF3_SINGLE_SCRIPT:-AF3.01RUN.sh}"
