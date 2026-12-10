#!/usr/bin/env bash
# Фаззер движка (tools/fuzz.gd): tools/fuzz.sh [шагов на снимок] [зерно]
# Провал — нарушение инварианта или ошибка скрипта (SCRIPT ERROR).
set -uo pipefail
cd "$(dirname "$0")/.."
G=$(tools/get-godot.sh) || exit 1
out=$(timeout 1800 "$G" --headless --path . -s res://tools/fuzz.gd -- "$@" 2>&1)
code=$?
echo "$out" | grep -vE "^Godot Engine|ObjectDB|resources still|   at: |^$"
if echo "$out" | grep -q "SCRIPT ERROR"; then
  echo "✗ В выводе есть SCRIPT ERROR"
  exit 1
fi
exit $code
