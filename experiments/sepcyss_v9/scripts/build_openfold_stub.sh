#!/usr/bin/env bash
# Build openfold CPU stub extension for ESM-Fold (attn_core_inplace_cuda)
set -euo pipefail
OPENFOLD_DIR="/lustre1/liutao/liutao_syy/AMix-1/experiments/sepcyss_v9/third_party/openfold"
cd "${OPENFOLD_DIR}"
/home/liutao/liutao_syy/lustre1/envs/AMix/bin/python setup_stub.py build_ext --inplace
ls -la attn_core_inplace_cuda*.so
