#!/usr/bin/env bash
# Замер скорости перестройки экрана и сохранения (tools/perf.gd) под Xvfb + OpenGL.
set -uo pipefail
cd "$(dirname "$0")/.."
mkdir -p build && touch build/.gdignore
G=$(tools/get-godot.sh) || exit 1
timeout 600 xvfb-run -a -s "-screen 0 1600x900x24" "$G" --path . --rendering-driver opengl3 --audio-driver Dummy \
  --resolution 1600x900 res://tools/perf.tscn 2>&1 | grep -vE "audio|ALSA|V-Sync|   at: |^Godot Engine|OpenGL API|ObjectDB|resources still|^$"
