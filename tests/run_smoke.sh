#!/usr/bin/env bash
set -o pipefail
GODOT="${GODOT:-/home/matc/Projects/hermes/home/bin/godot}"
timeout 120 "$GODOT" --headless --script tests/smoke.gd --path . 2>&1 | tee /tmp/godot-smoke.log
rc=${PIPESTATUS[0]}
if grep -q "SCRIPT ERROR" /tmp/godot-smoke.log; then echo "SCRIPT ERROR in smoke log"; exit 1; fi
exit $rc
