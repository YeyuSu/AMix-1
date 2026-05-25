#!/usr/bin/env bash
# Patch third_party openfold for flash_attn 2.7.x + pytorch_lightning 2.x compatibility
set -euo pipefail
OPENFOLD="${1:-/lustre1/liutao/liutao_syy/AMix-1/experiments/sepcyss_v9/third_party/openfold}"

if [[ ! -d "${OPENFOLD}/openfold" ]]; then
  echo "openfold not found at ${OPENFOLD}; skip compat patches"
  exit 0
fi

python - <<PY
from pathlib import Path

openfold = Path("${OPENFOLD}")

primitives = openfold / "openfold/model/primitives.py"
text = primitives.read_text()
old = 'fa_is_installed = importlib.util.find_spec("flash_attn") is not None'
new = '''fa_is_installed = (
    importlib.util.find_spec("flash_attn") is not None
    and importlib.util.find_spec("flash_attn.flash_attention") is not None
)'''
if old in text:
    primitives.write_text(text.replace(old, new, 1))
    print("Patched primitives.py: flash_attn API guard")
elif new.splitlines()[0] in text:
    print("Already patched: primitives.py")
else:
    raise SystemExit("Could not patch primitives.py: unexpected content")

seed = openfold / "openfold/utils/seed.py"
text = seed.read_text()
old_seed = "from pytorch_lightning.utilities.seed import seed_everything"
new_seed = """try:
    from pytorch_lightning.utilities.seed import seed_everything
except ImportError:
    from lightning.fabric.utilities.seed import seed_everything"""
if old_seed in text:
    seed.write_text(text.replace(old_seed, new_seed, 1))
    print("Patched seed.py: lightning seed_everything fallback")
elif "lightning.fabric.utilities.seed import seed_everything" in text:
    print("Already patched: seed.py")
else:
    print("Warning: seed.py patch skipped (unexpected content)")
PY
