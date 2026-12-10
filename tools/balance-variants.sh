#!/usr/bin/env bash
# Сравнение вариантов баланса (tools/balance_variants.gd): таблица по стратегиям автоигрока.
# Контент не меняется — поправки применяются только в памяти.
set -uo pipefail
cd "$(dirname "$0")/.."
G=$(tools/get-godot.sh) || exit 1
timeout 1200 "$G" --headless --path . --script res://tools/balance_variants.gd -- "$@" 2>&1 | grep -vE "^(Godot Engine|WARNING|   at:)|ObjectDB"
