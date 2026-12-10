#!/usr/bin/env bash
# Reproducibility gate: regenerate every asset from tools/ and compare with assets/.
#
#   tools/check_reproducible.sh            regenerate, diff, (re)write assets/MANIFEST.txt
#   tools/check_reproducible.sh --check    regenerate, diff, verify MANIFEST hashes + versions
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PYTHON="${PYTHON:-python3}"
MODE="${1:-write}"
ASSETS="$ROOT/assets"
MANIFEST="$ASSETS/MANIFEST.txt"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

cp -a "$ROOT/tools" "$TMP/tools"
for gen in gen_cards.py gen_ui.py gen_sfx.py; do
	if [ -f "$TMP/tools/$gen" ]; then
		( cd "$TMP" && "$PYTHON" "tools/$gen" --out "$TMP/assets" )
	fi
done

if ! diff -r --exclude='*.import' --exclude='*.uid' --exclude='*.gdshader' \
	--exclude='MANIFEST.txt' \
	--exclude='bg_title.png' \
	--exclude='music_classic.ogg' \
	--exclude='music_midnight.ogg' \
	"$TMP/assets" "$ASSETS"; then
	echo "FAIL: assets/ is not reproducible from tools/"
	exit 1
fi

hashes() {
	(
		cd "$1"
		find . -type f \( -name '*.png' -o -name '*.wav' \) ! -name '*.import' -print0 |
			LC_ALL=C sort -z | xargs -0 -r sha256sum
	)
}

PY_VERSION="$("$PYTHON" -c 'import platform; print(platform.python_version())')"
PIL_VERSION="$("$PYTHON" -c 'import PIL; print(PIL.__version__)')"

if [ "$MODE" = "--check" ]; then
	if [ ! -f "$MANIFEST" ]; then
		echo "FAIL: $MANIFEST is missing"
		exit 1
	fi
	if ! grep -qx "# python $PY_VERSION" "$MANIFEST"; then
		echo "FAIL: MANIFEST python version != $PY_VERSION"
		exit 1
	fi
	if ! grep -qx "# pillow $PIL_VERSION" "$MANIFEST"; then
		echo "FAIL: MANIFEST pillow version != $PIL_VERSION"
		exit 1
	fi
	if ! diff <(grep -v '^#' "$MANIFEST") <(hashes "$ASSETS") > /dev/null; then
		echo "FAIL: MANIFEST hashes do not match assets/"
		exit 1
	fi
	echo "OK: assets/ reproducible, MANIFEST verified"
	exit 0
fi

{
	echo "# respect-solitaire generated assets"
	echo "# python $PY_VERSION"
	echo "# pillow $PIL_VERSION"
	hashes "$ASSETS"
} > "$MANIFEST"
echo "OK: assets/ reproduced, MANIFEST written"
