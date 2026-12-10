#!/usr/bin/env bash
# Охват контента прохождением: что автоигрок не встретил ни в одной стратегии (engine/coverage.gd).
set -uo pipefail
cd "$(dirname "$0")/.."
G=$(tools/get-godot.sh) || exit 1
timeout 900 "$G" --headless --path . -s res://tools/coverage.gd 2>&1 | grep -vE "^Godot Engine|ObjectDB|resources still|   at: "
