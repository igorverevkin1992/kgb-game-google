#!/usr/bin/env bash
# Сценарии интерфейса под виртуальным экраном (Xvfb + OpenGL), скриншоты в build/screens/.
#   tools/ui-test.sh [фильтр]
set -uo pipefail
cd "$(dirname "$0")/.."
# build/ — скриншоты и сборки: Godot не должен их импортировать как ресурсы.
mkdir -p build && touch build/.gdignore
# Полный прогон снимает все экраны заново: старые скриншоты (переименованных или удалённых
# сценариев) не остаются в папке. С фильтром — остальные снимки не трогаем.
if [ $# -eq 0 ]; then rm -rf build/screens; fi
G=$(tools/get-godot.sh) || exit 1
LOG=$(mktemp)
trap 'rm -f "$LOG" "$LOG.check"' EXIT
# Сначала — компилируются ли все скрипты (скрипт с ошибкой в сцене заставляет Godot висеть).
timeout 120 "$G" --headless --path . --audio-driver Dummy res://tools/check_scripts.tscn > "$LOG.check" 2>&1
ccode=$?
grep -E "SCRIPT ERROR|at: GDScript|Скрипты|Не компилируются|^  res://" "$LOG.check"
if [ "$ccode" != "0" ] || grep -q "SCRIPT ERROR" "$LOG.check"; then echo "✖ Проверка компиляции не прошла"; exit 1; fi
timeout 900 xvfb-run -a -s "-screen 0 1600x900x24" "$G" --path . --rendering-driver opengl3 --audio-driver Dummy --resolution 1600x900 \
  res://tests/ui/run_ui_tests.tscn -- "$@" 2>&1 | tee "$LOG" | grep -vE "audio|ALSA|V-Sync|   at: |^Godot Engine|OpenGL API|^$"
code=${PIPESTATUS[0]}
# Ошибка скрипта обрывает сценарий молча — считаем её провалом прогона.
if grep -q "SCRIPT ERROR" "$LOG"; then echo "✗ В выводе есть SCRIPT ERROR — прогон считается проваленным"; exit 1; fi
exit "$code"
