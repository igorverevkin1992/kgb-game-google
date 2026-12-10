# Steam: что настроить в Steamworks

Игра уже собирается со Steam (GodotSteam, шаблон Godot со встроенным Steam). Пока своей страницы
нет, используется тестовое приложение Valve «Spacewar» (App ID 480, файл `steam_appid.txt`
рядом с .exe). Когда появится своё приложение:

1. **App ID.** В `tools/export.sh` заменить `480` на свой App ID (файл `steam_appid.txt` нужен только
   для запуска не из Steam; в сборку для Steam его не кладут). В `project.godot` записать
   `steam/full_app_id` и `steam/demo_app_id`: релизная сборка, запущенная двойным щелчком по .exe,
   сама перезапустится через Steam (`restartAppIfNecessary`), иначе не будет достижений и оверлея.
2. **Достижения** — Steamworks → Stats & Achievements. API Name каждого — как `id` в
   `content/achievements/steam.json` (30 штук); название и описание — оттуда же. Иконки (256×256,
   цветная и серая) — авторские. При запуске и загрузке сохранения игра сверяет достижения с
   журналом кампании (`Achievements.from_log`): открытое без Steam откроется, как только Steam
   будет запущен.
3. **Облачные сохранения (Steam Auto-Cloud)** — Steamworks → Steam Cloud → Root: `WinAppDataRoaming`,
   Subdirectory: `GodShpionov/saves`, Pattern: `*.json`. (Журнал плейтеста `telemetry/` в облако
   не нужен.)
4. **Depot**: релизная сборка `tools/export.sh release` → `build/release/` (`GodShpionov.exe`,
   `steam_api64.dll`; без `steam_appid.txt`, режима правки текстов и журнала плейтеста).
5. **Демоверсия** — отдельное приложение Steam: depot из `build/release-demo/`, App ID полной игры — в `project.godot` (`steam/full_app_id`), тогда на экране
   «Конец демоверсии» появится кнопка «Добавить полную игру в список желаемого». Страница, капсулы,
   трейлер и Next Fest — `docs/store/README.md`.

## VK Play

Отдельная сборка: `tools/export.sh vkplay` → `build/vkplay/GodShpionov.exe` и
`build/vkplay-demo/GodShpionovDemo.exe` (пресеты «Windows VK Play», «Windows VK Play Demo», признак
`vkplay`; на время сборки добавляется признак `release` — без режима правки текстов и журнала плейтеста).
Сборки собирает и CI — артефакты `GodShpionov-vkplay` и `GodShpionov-vkplay-demo`, когда задан ID эмуляции.

VK Play поддерживает «Эмуляцию Steam»: сборка с GodotSteam работает и там — достижения и облачные
сохранения идут через ту же библиотеку. Что сделать в кабинете разработчика VK Play:

1. **ID эмуляции Steam** — вписать в `project.godot`, раздел `[vkplay]`, `emulation_id`. Скрипт сборки
   положит его в `steam_appid.txt` рядом с .exe (пока 0 — сборка VK Play пропускается с предупреждением).
2. **Достижения** — те же `id`, названия и описания из `content/achievements/steam.json`.
3. **Облачные сохранения** — та же папка, что в Steam: `%APPDATA%\GodShpionov\saves`, `*.json`.
4. **Страница полной игры** — её адрес в `project.godot`, `[vkplay]` → `store_url`: тогда в
   демоверсии для VK Play кнопка «Добавить полную игру в список желаемого» откроет её в браузере.
5. **Загрузка сборки** — содержимое `build/vkplay/` (и отдельно демоверсии — `build/vkplay-demo/`).
   Название на промобаннерах — по-русски, «Год шпионов»; ИИ-контент раскрыть в описании (`docs/assets.md`).

Комиссия VK Play — 5%; для KPI грантов ИРИ засчитываются российские установки (см. `docs/grants.md`).
В служебной строке настроек сборка VK Play показывает «VK Play: подключён / не запущен».

Если Steam не запущен или игра собрана без него, она работает как обычно — без достижений и
оверлея. Статус виден внизу настроек: «Steam: подключён / не запущен / нет в этой сборке».
