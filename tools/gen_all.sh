#!/usr/bin/env bash
# Regenerate every asset from tools/ into assets/.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PYTHON="${PYTHON:-python3}"
SEED="${SEED:-20261210}"
for gen in gen_cards.py gen_ui.py gen_sfx.py; do
	if [ -f "$ROOT/tools/$gen" ]; then
		"$PYTHON" "$ROOT/tools/$gen" --out "$ROOT/assets" --seed "$SEED"
	fi
done
