#!/usr/bin/env sh
# Quality gate headless (Linux/macOS). GODOT = percorso dell'eseguibile Godot 4.8.
set -e
GODOT="${GODOT:-godot}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
"$GODOT" --headless --path "$ROOT" --import >/dev/null 2>&1 || true
"$GODOT" --headless --path "$ROOT" --script res://tests/run_tests.gd
"$GODOT" --headless --path "$ROOT" res://tests/smoke/smoke_test.tscn
echo "QUALITY GATE: OK"
