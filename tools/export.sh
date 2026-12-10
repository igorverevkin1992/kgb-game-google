#!/usr/bin/env bash
# Сборки игры: tools/export.sh windows | demo | release | vkplay | web | all
#   release → build/release/ и build/release-demo/: сборки для Steam (признак release — без режима
#   правки текстов, журнала плейтеста и F8; steam_appid.txt не кладётся: App ID даёт сам Steam).
#   windows → build/windows/GodShpionov.exe, demo → build/windows-demo/GodShpionovDemo.exe
#   (признак demo: кампания заканчивается после фазы campaign.demo.last_act), web → build/web/,
#   vkplay → build/vkplay/ и build/vkplay-demo/ (признаки vkplay и release: «Эмуляция Steam» VK Play —
#   в steam_appid.txt ID эмуляции из project.godot, vkplay/emulation_id; без него сборка пропускается).
# Windows-сборки — на шаблоне GodotSteam (Godot со встроенным Steam, tools/get-godotsteam.sh), если
# он доступен; рядом кладутся steam_api64.dll и steam_appid.txt. Без шаблона — сборка без Steam.
set -uo pipefail
cd "$(dirname "$0")/.."
# build/ — скриншоты и сборки: Godot не должен их импортировать как ресурсы.
mkdir -p build && touch build/.gdignore
G=$(tools/get-godot.sh templates) || exit 1
what=${1:-all}
case "$what" in
  windows|demo|release|vkplay|web|all) ;;
  *) echo "Неизвестная цель: $what (допустимы: windows, demo, release, vkplay, web, all)" >&2; exit 2 ;;
esac
code=0
preset=export_presets.cfg
steam_tpl=""

cleanup() {
  [ -f "$preset.bak" ] && mv -f "$preset.bak" "$preset" || true
}
trap cleanup EXIT INT TERM

backup_preset() {
  [ -f "$preset.bak" ] || cp "$preset" "$preset.bak"
}

# Шаблон GodotSteam подставляется только на время сборки: в репозитории пресеты без него.
use_steam_template() {  # [required]
  local req="${1:-}"
  steam_tpl=$(tools/get-godotsteam.sh 2>/dev/null || true)
  if [ -n "$steam_tpl" ] && [ -f "$steam_tpl" ]; then
    backup_preset
    sed -i "/^binary_format\/embed_pck=true/a custom_template/release=\"$steam_tpl\"" "$preset"
    echo "Сборка со Steam: $(basename "$steam_tpl")"
  elif [ "$req" = required ]; then
    echo "✖ Магазинная сборка требует шаблон GodotSteam (tools/get-godotsteam.sh)" >&2
    return 1
  else
    steam_tpl=""
    echo "⚠ Сборка без Steam: шаблон GodotSteam недоступен"
  fi
}

build_windows() {  # пресет, папка, файл [App ID | none]
  mkdir -p "$2"
  rm -f "$2/$3" "$2/steam_appid.txt" "$2/steam_api64.dll"
  if [ -n "$steam_tpl" ]; then
    cp "$(dirname "$steam_tpl")/steam_api64.dll" "$2/"
    # Для проверки Steam Overlay без своей страницы в Steam: тестовое приложение Valve «Spacewar» (480).
    # Сборке для магазина файл не нужен: игру запускает Steam со своим App ID.
    [ "${4:-480}" != none ] && echo "${4:-480}" > "$2/steam_appid.txt"
  fi
  timeout 600 "$G" --headless --path . --export-release "$1" "$2/$3" 2>&1 | grep -vE "audio|   at: " | tail -5
  local ec=${PIPESTATUS[0]}
  if [ "$ec" -eq 0 ] && [ -f "$2/$3" ]; then
    ls -la "$2/"
  else
    echo "✖ Ошибка экспорта $1 (код $ec)" >&2
    code=1
  fi
}

if [ "$what" = windows ] || [ "$what" = demo ] || [ "$what" = all ]; then
  use_steam_template
  if [ "$what" != demo ]; then build_windows "Windows Desktop" build/windows GodShpionov.exe; fi
  if [ "$what" != windows ]; then build_windows "Windows Demo" build/windows-demo GodShpionovDemo.exe; fi
  cleanup
fi
if [ "$what" = release ]; then
  if use_steam_template required; then
    backup_preset
    # Признак release — только на время сборки (в репозитории пресеты для тестеров).
    sed -i 's/^custom_features=""$/custom_features="release"/; s/^custom_features="demo"$/custom_features="demo,release"/' "$preset"
    build_windows "Windows Desktop" build/release GodShpionov.exe none
    build_windows "Windows Demo" build/release-demo GodShpionovDemo.exe none
    cleanup
  else
    code=1
  fi
fi
if [ "$what" = vkplay ] || [ "$what" = all ]; then
  vk_id=$(sed -n 's/^emulation_id=\([0-9]*\).*/\1/p' project.godot | head -1)
  if [ -z "$vk_id" ] || [ "$vk_id" = 0 ]; then
    # Без своего ID эмуляции сборка для VK Play бесполезна: в магазин её не загрузить.
    echo "⚠ VK Play: ID эмуляции Steam не задан (project.godot, [vkplay] emulation_id) — сборка VK Play пропущена"
    [ "$what" = vkplay ] && code=1
  elif use_steam_template required; then
    backup_preset
    # Сборки VK Play — магазинные: признак release (без режима правки текстов и журнала плейтеста).
    sed -i 's/^custom_features="vkplay"$/custom_features="vkplay,release"/; s/^custom_features="demo,vkplay"$/custom_features="demo,vkplay,release"/' "$preset"
    build_windows "Windows VK Play" build/vkplay GodShpionov.exe "$vk_id"
    build_windows "Windows VK Play Demo" build/vkplay-demo GodShpionovDemo.exe "$vk_id"
    cleanup
  else
    code=1
  fi
fi
if [ "$what" = web ] || [ "$what" = all ]; then
  rm -rf build/web
  mkdir -p build/web
  timeout 600 "$G" --headless --path . --export-release "Web" build/web/index.html 2>&1 | grep -vE "audio|   at: " | tail -5
  ec=${PIPESTATUS[0]}
  if [ "$ec" -eq 0 ] && [ -f build/web/index.html ]; then
    ls -la build/web | head
  else
    echo "✖ Ошибка экспорта Web (код $ec)" >&2
    code=1
  fi
fi
exit $code
