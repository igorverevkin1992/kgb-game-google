# «Год шпионов» — заметки для Claude

Диегетический UI-симулятор офицера ПГУ КГБ в Вашингтоне 1984–1986: герой — заместитель резидента
по линии КР (полковник; над ним — резидент, генерал-майор Арефьев, наставник первых недель). Однопользовательская
кампания на 7–10 часов, 5 фаз (четыре по концепту и пятая — «Рим», с развилкой по итогам). Платформа: **только Windows x64** (Steam + VK Play),
macOS и Linux не делаем. Движок: **Godot 4.7 (GDScript, рендерер Compatibility)** — по
рекомендации концепта и исследования жанра.

## Документы
- `docs/plan.md`: утверждённый пошаговый план (шаги 0–19). Пользователь говорит
  «делаем шаг N», и ты сверяешься с этим файлом.
- `docs/concept/concept-bible.txt`: полный текст концепта. По нему проверяй механику, числа, имена, тон.
- `docs/best-practices.md`: что берём из исследования UI-детективов (правила дизайна по шагам).
- `docs/content-guide.md`: памятка пользователю по правке контента.
- `docs/game-bible.md`: библия игры — эпоха, персонажи, места, хронология, линии, механики,
  концовки. Разделы 1–13 правь вручную при каждом изменении сюжета (новая линия, персонаж,
  концовка, правило); приложение «Указатели» собирает `python3 tools/bible.py` — запускай после
  любой правки `content/`.

## Godot в облачном контейнере
Сайт Godot из контейнера недоступен. Workflow «Godot tools» кладёт официальную сборку
(`tools/godot-version.txt`) в релиз репозитория, `tools/get-godot.sh` скачивает её в `.godot-bin/`
через REST API (`gh release download` не работает — GraphQL закрыт). После добавления скриптов
с новым `class_name` нужен импорт: `"$(tools/get-godot.sh)" --headless --path . --import`.
Любой запуск Godot — только с `timeout`: скрипт с ошибкой компиляции может повиснуть.

```
tools/validate.sh            # проверка контента (--dir=путь, --en — напомнить о переводе, --words — объём текста)
tools/test.sh [фильтр]       # unit-тесты движка (tests/test_*.gd), headless; фильтр «a|b» — несколько
tools/ui-test.sh [фильтр]    # сценарии интерфейса под Xvfb + OpenGL, скриншоты в build/screens/
tools/export.sh windows|web|all   # build/windows/GodShpionov.exe (+ Steam), build/web/
tools/export.sh release      # релиз: build/release, build/release-demo (без автора, журнала и steam_appid.txt)
tools/telemetry-report.sh [папка] # сводка журналов плейтеста (session-*.jsonl)
tools/balance.sh             # балансный прогон: автоигрок проходит кампанию всеми стратегиями
tools/coverage.sh            # охват контента: что автоигрок не встретил ни в одной стратегии
tools/fuzz.sh [шагов] [зерно] # фаззер движка: случайные действия, инварианты, загрузка сохранения
tools/perf.sh                # замер перестройки экрана и сохранения в поздней кампании
tools/balance-variants.sh    # сравнение вариантов баланса (поправки в памяти, контент не меняется)
tools/store-shots.sh         # скриншоты для магазинов 1920×1080 → build/store/screenshots/
tools/store-art.sh [имя]     # заглушки капсул Steam и обложек VK Play → build/store/art/
tools/trailer.sh             # черновой трейлер (Movie Maker + ffmpeg) → build/store/trailer.mp4
```
Шаг готов, когда зелёные все три проверки и снят скриншот нового экрана. `test.sh` и `ui-test.sh`
сначала запускают `tools/check_scripts.tscn` — проверку, что все скрипты компилируются. Прогон, в выводе
которого есть `SCRIPT ERROR`, считается проваленным (скрипты это проверяют).

## Архитектура
- `content/`: игровые данные JSON (пользователь правит сам). `campaign.json`, `balance.json`,
  `map/sites.json`, `map/cues.json`, `targets/`, `clues/`, `cables/`, `ops/`, `polygraph/`, `requests/`, `dialogs/`.
- `engine/` — чистый GDScript без узлов и экрана, всё — `static func` над словарями:
  - `schema.gd` + `content_schemas.gd` — проверка схем (замена Zod): русские сообщения,
    значения по умолчанию, предупреждение о неизвестных полях (опечатки);
  - `content_loader.gd` — чтение `content/`, разбор, повторы id, `game_content()` (кэш);
  - `content_rules.gd` — ссылки, «Правило трёх улик», тупики, честность проверочного
    маршрута, недели, длина текстов, полиграф; `content_sim.gd` — «идеальный игрок»;
  - `campaign.gd` — `dispatch(state, content, action)` → `{state, events, error}`; исходное
    состояние не мутирует, error по-русски. Неделя: утро → день (`plan_op` с маршрутом) →
    вечер (`resolve_op`, `recruitment`) → ночь (`submit_report`). Наблюдения на маршруте —
    `_build_observations` при планировании, хранятся в `state.routes`. Доска мотивов (шаг 5):
    улики из документов игрок снимает сам (`take_clue`, поле `chunk`), прикалывает к досье
    (`pin_clue` с осью или "" — общее поле), утверждает заключение (`submit_analysis`: мотив,
    доступ, канал — проверка тройкой) и берёт подсказки (`use_hint`). Вербовка `success` требует
    утверждённого заключения. Знание о мотиве на доске — по приколотым уликам (`axis_knowledge`).
    Шифроузел (шаг 6): `verify_cable` (accept/query, `state.verified`), `submit_report` принимает
    `choices` по фактам недели и `request` — запрос в Центр (`state.requests`). Беседа (шаг 7):
    `start_meeting`, `meeting_turn {tone, clue_id}`, `meeting_offer`, `meeting_abort`;
    `state.meeting` — идущая встреча, `state.tapes` — катушки; `recruitment` — прямой исход для тестов;
  - `finance.gd` — транши: `plan()` (части по неделям, форма 4789, дробление после закона 1986,
    образ жизни, лояльность — те же числа, что применит движок), обещание агенту, `mlca_in_force`.
    В движке: `pay_agent`, `state.agents`, `state.payments` (части в пути доходят утром),
    оперативные расходы на выезд, задача акта с `settle_promise`;
  - `meeting.gd` — беседа: условия встречи, ход «тон + козырь» (ready/early), строки стенограммы
    как ссылки на контент, оговорки (`heard`), `winnable` — поиск для валидатора;
  - `cipher.gd` — ключевой блокнот (ключ и контрольная группа недели), подложные директивы
    (`forged`), факты недели из журнала, `classify` → truth/embellished/silence, `report_effects`
    (те же числа, что применит движок — для предпросмотра), запросы и срок акта с продлением;
  - `saves.gd` — формат v7 (… meeting, tapes, agents, payments; v4–v6 переносятся), проверка при загрузке, автосейв, чекпоинты месяц/акт (до 12),
    3 слота, «Железный занавес» (флаг `mode_ironman`); `FileStorage` (user://saves), `MemoryStorage`;
  - `map_geo.gd` — мили, 25-мильная зона, разбор маршрута; `rng.gd` — mulberry32; `util.gd` —
    JSON (числа из JSON приходят float — `normalize_numbers` делает целые int); `modules.gd`.
- `ui/` — интерфейс. Сцена 1600×900 (`project.godot`: stretch canvas_items + keep), координаты в
  пикселях сцены: стена 0–300, стол 300–900.
  - `game.gd` — автозагрузка `Game`: контент, состояние, настройки, состояние интерфейса
    (`view`, `analyst_open`, `service_open`, `map_draft`, `sdr_run`, `inbox_selected`); любое
    изменение → сигнал `changed`, `main.gd` перестраивает экран целиком (это миллисекунды).
  - Имена узлов = прежние testid: `desk-object-<view>`, `module-panel-<view>`, `edge-<view>`,
    `calendar-week`, `report-truth`, `site-<id>`, `stop-<id>` и т. д. Тесты ищут по ним.
  - `desk_view.gd` (кабинет), `calendar.gd`, `module_view.gd` (рамка + край стола, клавиши 1–9,
    Esc), `inbox_view.gd` + `document_view.gd` (бланк / вырезка / перехват), `shells.gd`
    (оболочки модулей), `board_view.gd` (доска мотивов: стопка улик, ячейки Д/И/К/Э как
    DropZone с drag&drop и кликом, заключение тройкой, подсказки), `map_canvas.gd` + `map_module.gd` (карта, «Сбор» →
    «Вердикт»), `overlays.gd` (сводка аналитика, служебная папка, итог), `cipher_view.gd` (шифроузел:
    блокнот, роторы, лента, сверка, шифрограмма с плашкой последствий), `dialog_view.gd`
    («Тембр-2М»: встреча с индикаторами и козырями, катушки с таймкодами и оговорками),
    `finance_view.gd` (журнал: спецфонд, папка правил, шкалы агентов, калькулятор транша).
  - `steam_bridge.gd` — Steam через GodotSteam (`Game.steam`): Windows-сборка — на шаблоне Godot
    со встроенным Steam (`tools/get-godotsteam.sh`, зеркало в релизе репозитория, workflow «Godot
    tools»); без Steam — тихая заглушка. Достижения — `content/achievements/`, `engine/achievements.gd`;
    сверка по журналу кампании при запуске и загрузке — `Achievements.from_log`, `Game.sync_achievements`;
    релизная сборка, запущенная не из Steam, перезапускается через него (`SteamBridge.release_app_id`:
    `steam/full_app_id`, `steam/demo_app_id` в `project.godot`; 0 — проверки нет);
  - `telemetry.gd` — журнал плейтеста (`Game.telemetry`, user://telemetry/session-*.jsonl, только
    локально; F8 — «застрял здесь»), сводка — `engine/telemetry_summary.gd`;
  - `sound_bank.gd` — звук стола (`Game.sound`, `Game.sfx(имя)`): шины SFX и Ambient, процедурные
    записи Freesound CC0 в `assets/sfx/` (`tools/sfx-build.py`, без файла — тихая заглушка, фон без записи не звучит); `crt.gdshader` — ЭЛТ-эффект (настройка `crt`); реализм (этап 1): фотофактуры CC0 `assets/textures/`
    (`Style.surface`), свет лампы `light.gdshader` (кабинет — `z_index -1`, ярлыки и счётчики — над светом),
    тени `shadow.gdshader` (`Style.shadow_for`), бумага `paper.gdshader` (`Style.paper`).
    Реализм (этап 2): фотокадр стола `assets/art/desk_photo.webp` (ИИ, OpenArt; ночной `desk_photo_night` —
    пятница и воскресенье; исходники без замены карты — `docs/art/desk_photo*_source.webp`) — `DeskView.photo_texture()`, предметы — невидимые зоны с вуалью; без файла — SVG.
    Календарь и кнопки хода — на стене (x 352), доска мотивов 750–1060. Образец раскладки для генерации —
    `docs/art/desk-layout.png` (UI-сценарий `look_layout` + `tools/desk-layout.py`; без вклеенных кусков стола),
    цвет после правок — `tools/match-color.py`.
    Фотофоны модулей — `assets/art/module_<модуль>.webp` (`ModuleView.photo_texture`), предметы в модулях и
    миниатюры кромки — вырезки из фотокадра стола (`Style.PHOTO_CROPS`), главное меню — на кадре стола.
    Оперативная карта — настоящие топокарты USGS 1983–1986 (`assets/art/map_region.webp`, `map_center.webp`;
    `tools/map-build.py` — сшивка листов, русские подписи по `tools/map-labels.json`, пересчёт `pos` точек;
    `tools/desk-map.py` — тот же фрагмент на бумажной карте фотокадра стола), два масштаба
    (`MapCanvas.VIEW`/`CENTER`, `Game.map_zoom`, кнопки `map-zoom-*`, рамка `map-center-area`; выезд
    по центру открывается сразу в центре — `Game.set_sdr_run`).
    Варианты кадра — заплатки `desk_patch_*` (`tools/desk-patch.py`, `DeskView._patch`: пустой лоток, пульт под
    чехлом); бумага документов — фотофактуры `assets/textures/paper_<вид>.webp` (`Style.paper(узел, вид)`).
    Портреты кандидатов — `assets/art/portrait_<target_id>.webp` (`Style.portrait`: досье, «Тембр»).
    Перечень ассетов — `docs/assets.md`;
  - `style.gd` — палитра, шрифты PT (кириллица + латинский запасной файл), фабрики элементов;
    `Style.fs()` применяет масштаб текста 100–130 %. `i18n.gd` (`T.t`, `T.loc`), `fmt.gd` (суммы,
    даты), `signals.gd` (диегетические сигналы рисков).
- Арт-плейсхолдеры — `assets/art/*.svg` (текст и узоры внутри SVG Godot не рисует).
- `tests/` — unit-тесты (`TestCase`, помощники `H`: `play()` сам снимает улики-фрагменты,
  `approve()` прикалывает улики и утверждает заключение); `tests/ui/` — сценарии (`UiTest`:
  `start(actions)` собирает состояние движком, `press`, `click`, `key`, `has_text`, `shot`).
  `Game.reset_for_test` включает «Мгновенный вывод текста» (лента шифроузла без анимации). После действия экран перестроен — узлы, найденные до него, уже удалены: ищи заново по имени.
- Сборки: `export_presets.cfg` — Windows (`.exe` со встроенным pck), Windows Demo (признак `demo`,
  `Game.demo_build`) и Web (без потоков, для Pages; это демоверсия с признаком `release`). Демоверсия: флаг `mode_demo` (`Campaign.DEMO_FLAG`)
  при новой игре, после фазы `campaign.demo.last_act` — итог `demo_complete`; в полной игре
  `Campaign.continue_full` продолжает сохранение. App ID полной игры — `steam/full_app_id` в
  `project.godot`. Материалы для магазинов и Next Fest — `docs/store/`, workflow «Store».
  Каталог данных — `user://` = `%APPDATA%\GodShpionov` (`custom_user_dir_name`). Сборка для
  тестеров — тег `playtest-N` (workflow «Playtest», архив в Releases); памятки `docs/playtest.md`, `docs/steam.md`.
  VK Play (шаг 18): пресеты «Windows VK Play» и «Windows VK Play Demo» (признак `vkplay`, `Game.vkplay_build`,
  `Game.platform_name`, `Game.has_store_page`), `tools/export.sh vkplay` → `build/vkplay*/` с ID эмуляции
  Steam из `project.godot` (`[vkplay] emulation_id`, `store_url`). Фото в `assets/` импортируются со
  сжатием (`compress/mode=1`) — новым картинкам ставить так же; `build/.gdignore` создают скрипты.

## Язык: сейчас только русская версия
Весь видимый текст — по-русски, без латиницы (тест `tests/test_russian.gd`; разрешены `{x}`,
римские цифры и, только в листах архива, английский термин в скобках — «MICE (Money, …)»;
на подложке оперативной карты (топокарты USGS) подписи переведены, мелкие посёлки и номера дорог — английские). Все символы должны быть в шрифтах PT (тест `tests/test_fonts.gd`): стрелок → ←
там нет — используем « » и тире. Английская версия позже (`i18n/en.json` заморожен).
Исключения (подставляются из кода, не из `ru.json`): клавиши `[Esc]`, `[F8]` и название платформы (Steam, VK Play).

Глоссарий (внутренние id в коде прежние: `mice`, `sdr`, `sog_heat`, `act`, `clue`, `target`):
- Тексты — в стиле документов ПГУ КГБ 80-х: «указание Центра», «шифртелеграмма», «справка»,
  «ориентировка», «рапорт», «сводка перехвата», «мероприятие», «выход в город», «кандидат на
  вербовку», «дело», «сведения», «разведывательные возможности», «основа вербовки»,
  «вербовочное предложение», «доклад с приписками», «срыв», «валютные средства», «выплата»,
  «депонирование на счёт в Москве». Модуль шифросвязи — «Шифрпункт «Фиалка»».
- Акт → «фаза операции»: «Первая фаза операции» (`Fmt.op_phase`, `op_phase_gen`, `op_phase_in`).
  Вся кампания — операция «Кобальт» (`campaign.operation`; `Fmt.op_phase_named` — табличка, итог фазы).
  Время суток недели (утро, день, вечер, ночь) словом «фаза» в интерфейсе не называем.
- Беседа: «Контакт» (раппорт) и «Настороженность» (тревога); тоны — «Участие», «Деловой тон»,
  «Нажим», «Игра на самолюбии».
- MICE → «доска мотивов»; мотивы Д / И / К / Э — Деньги, Идеология, Компромат, Эго (тон беседы «Игра на самолюбии» — прежний).
- SDR → «проверочный маршрут»; SOG → «наружка ФБР».
- CTR, форма 4789 → «отчёт о валютной операции (форма 4789)»; BSA → «Закон о банковской тайне
  (1970)»; MLCA → «Закон о борьбе с отмыванием денег (1986)».
- SE Division → «отдел СССР и Восточной Европы ЦРУ»; ANLACE → «опергруппа ФБР „Анлейс“».
- Persona non grata → «персона нон грата». Суммы — словами: «10 000 долларов» (`Fmt.usd`).
- Бренды — транслитом в кавычках: «Ферст Вирджиния бэнк», «Потомак селлар», «Вашингтон пост».

## Правила дизайна (из исследования жанра, `docs/best-practices.md`)
- Никаких скрытых таймеров и скрытых чисел: пороги и последствия видны игроку.
- Сохранения не наказывают: автосейв с индикатором, чекпоинты, ручные слоты; Ironman — опция.
- Правило трёх улик + подсказки «намёк → документ → ответ»; без свободного ввода текста.
- Документ — 1–2 экрана, ключевые факты подсвечены; интерактивное явно выделено.
- Читаемость важнее стилизации: масштаб текста, ЭЛТ отключаемый, мгновенный вывод текста.
- Новые правила по одному и в тихие недели; ритуалы короткие; реальная «Прервать контакт».
- Арт: генеративный ИИ разрешён (решение автора, декабрь 2026) — как инструмент, с ручной доводкой
  под стиль. Обязательно: раскрыть ИИ-контент в анкете Steam (Content Survey) и в описании VK Play;
  без реальных брендов и узнаваемых лиц; кириллица и надписи — только шрифтами игры, не из генерации;
  исторические детали (форма, техника, интерьеры 1984–1986) сверять. Источник каждого файла — в `docs/assets.md`.
- Контент 16+ (436-ФЗ, 15-ФЗ, требование грантов): без табака, сцен употребления алкоголя, мата и
  натурализма; валидатор (правило `age16`) проверяет тексты. Грантовая стратегия и матрица
  «критерий → механика → формулировка» — `docs/grants.md`.
- Принуждение (нажим, компромат на встрече) даёт неустойчивого агента (`coerced`); «Письма из
  дома» — документы `kind: letter`; «Архив 1985» — `content/archive/`, `engine/archive.gd`,
  `ui/archive_view.gd`, клавиша 8, эпилог «Факт и вымысел» открывается после первой фазы.
  Документальный эпилог в финале (`ui/epilogue_view.gd`, `Game.epilogue_page`) — листы раздела
  `epilogue` с `unlock: "ending:campaign_complete"`: хроника дела Эймса (реальные люди — только здесь).

- Вторая фаза (шаг 11): `engine/delegation.gd` (поручения подчинённым, `plan_op.operative`),
  `engine/decisions.gd` (решения резидента, действие `decide`), тайник `op.contact_target_id`,
  приёмы наружки `sdr.technique` + депеши `teaches`, перк `sog_schedule`; UI — `decision_view.gd`,
  карточка смены фаз `Overlays.phase_card` (`Game.phase_card`), гул «Монополии» `SoundBank.set_tunnel`.
- Третья фаза (шаг 12): `engine/dangle.gd` — пробный пакет и проверка на подставу (`state.package`,
  действия `check_package`, `accept_package`, `reject_package`, запрос с `package_check`, блок
  `package` акта в `campaign.json`); «слепое окно» `sdr.blind_window` + perk `sog_schedule`;
  условия выходов `requires_recruited/flags/decisions`, `essential`; беседа с `requires_op`;
  задача акта `goal.clues_all`, перевод Центра `fund_usd`, `days_per_week`; инструмент `legend`
  (perk `legend`, Мендоса). UI — `package_view.gd` (лоток почты, элемент `pkg`).
- Четвёртая фаза (шаг 13): `engine/arrest_window.gd` — «Окно арестов» (`state.list`, дела в
  `content/list/`, блок `arrest_window` акта, баланс `balance.list`; действия `list_action`,
  `contest_quota`, `restrain_agent`; ночь — `Campaign._list_night`); траты агента
  `finance.spending_per_week`; задача акта `goal.flags_all`. UI — `counterintel_view.gd`
  (пульт обстановки, клавиша 6; `Game.card_selected`, `Game.console_tab`).
- Полиграф (шаг 14): `engine/polygraph.gd` (`state.polygraph`, действия `polygraph_prep`,
  `polygraph_start {rehearsal}`, `polygraph_answer`, `polygraph_rationalize`; вызов утром —
  `Campaign._polygraph_notice`; формулы через `Expression`; `Polygraph.winnable` — для
  валидатора). Экзамен — `content/polygraph/`. UI — `polygraph_view.gd` (вкладка пульта).
- Концовки (шаг 15): `engine/endings.gd` — `final()` после четвёртой фазы (clean_triumph,
  pyrrhic_victory, shadow_exchange, double_bottom; пороги `balance.endings`), `checklist()` для
  итогового экрана; `ending:campaign_complete` в архиве — любая из четырёх. Эпилог концовки —
  листы `arc_end_<концовка>`. Балансный прогон — `engine/autoplay.gd` (стратегии careful, rush,
  hasty и «средние» с одной ошибкой — `SLIPS`: trusting → «Двойное дно», unprepared → «Обмен
  тенями», busy → «Пиррова победа», spendthrift и impatient → арест «крота»), `tools/balance.sh`, тест
  `tests/test_balance.gd`; понедельная траектория шкал и Доверие по причинам — `tools/balance_trace.gd`.
  Сложность поднята (декабрь 2026): ошибочное заключение и подсказка-ответ стоят Доверия
  (`balance.analysis`), стартовый фонд 30 000 долларов. Поздняя кампания (декабрь 2026, сравнение
  `tools/balance-variants.sh`, вариант «Б+Г»): тихая неделя −2 наружки, объективный доклад 0 Доверия, доклад с
  приписками +4, задача фазы −15 давления; льготные недели фазы `grace_extra_weeks` (четвёртая +11, пятая +5) —
  давление «нет результата» (`Campaign.goal_pressure`, строка в предпросмотре доклада) не копится, пока задача
  по сюжету недостижима. «Резидент»: объективный доклад +1 (старт Доверия 35 — иначе честному игроку не набрать
  50 на запрос денег во второй фазе), тихая неделя −1.
  Уровни сложности — `engine/difficulty.gd`: «Новобранец» (recruit), «Оперативник» (operative —
  базовый баланс), «Резидент» (resident); поправки к числам — `balance.difficulty.levels`
  (правило валидатора `_difficulty`), уровень — `state.difficulty` (выбор при новой игре,
  `Game.new_difficulty`, `Overlays.difficulty_picker`). `Campaign.dispatch` и `Game.content`
  (свойство с геттером) отдают контент с балансом уровня — `Difficulty.of(content, state)`;
  `Campaign.new_campaign(content, level)`, `Autoplay.run(content, strategy, level)`. Порядок ответов полиграфа и объяснений — постоянный перемешанный
  (`Polygraph.choices`, `Polygraph.rationalizations`): лучший ответ не угадывается по месту.
- Объём (шаг 16): `engine/word_count.gd` (слова по разделам контента и `ru.json`, текст веток
  решений); правила `_volume` (потолок `balance.text_budget`) и `_diamonds` (ветки сходятся:
  `ContentSim` с `choices`).
- Встречи на связи: беседы `kind: "handling"` (`order`, `requires`, `start_anxiety`, `success`,
  `failure`) — с уже завербованным агентом; `start_meeting {dialog_id}`, `Meeting.next_handling`,
  `handling_error`; итог `agreed`/`broken_off` в `state.handled`, `Campaign._finish_handling`;
  наружка за личную встречу — `balance.meeting.handling_sog_heat`. UI — блок у агента на магнитофоне.
- Встречи — выходы в город: у беседы (вербовочной и на связи) `site_id` точки встречи или
  `abroad: true` (Вена, Рим — остаются на магнитофоне; правило валидатора `_meeting_places`).
  `Meeting.exits` — синтетические выходы `meet_<dialog_id>` (`exit_op`, `is_exit`, `needs_exit`) в
  `Campaign.available_ops`, вне лимита выходов недели, без штрафа за повтор места; подчинённому —
  только тайник и разведка. При планировании видимый бросок наружки: `Meeting.exit_tail_chance` =
  `balance.meeting.exit_tail_base` + наружка × `exit_tail_per_heat`, примета в `op.sdr`, итог в
  `state.routes[op].tail`. Вердикт «чисто» → `Campaign._start_exit_meeting` (беседа на «Тембре»);
  `start_meeting` для таких бесед отклоняется. `meet_error`/`handling_error` с `planning=true` —
  проверка без фазы. В тестах — псевдодействие `{type: "meet"}` (`H.meet`, `UiTest.meet`);
  автоигрок `_play_meeting`, `HEAVY_WEEK` (осторожный откладывает тяжёлые недели), `heat` — наружка по причинам.
  Время встречи — поле беседы `time` (утро/день/вечер; в `exit_op`, на карте не выбирается). Встреча при
  незамеченной наружке — охота на «крота» + `balance.meeting.exit_tail_mole_hunt` (видно на карте).
  Встречи не увеличивают `site_visits` (повтор места для обычных выходов).
- Конец фазы (аудит, декабрь 2026): задача выполнена (`goal_reached`) — фаза идёт до `weeks.to`; действие
  `close_act` (`cancel`) ставит `close_requested`, фаза закрывается в воскресенье после доклада
  (`_end_week`: `finish`). `Campaign.skipped_if_closed` — что не наступит (решения, задания, разговоры,
  документы); UI — кнопка `close-act` у календаря, лист `Overlays.close_act` (`Game.close_preview`).
  В тестах старые сценарии докладывают о завершении сами (`H.auto_close` перед докладом).
  Автоигрок: careful проживает фазы целиком, rush и hasty закрывают сразу.
- Сохранения: `FileStorage.write` — через временный файл, прежний — копия `<слот>.bak`; `load_slot`
  берёт копию, если основной файл повреждён (`restored`); `Game.save_notice` — строка в меню, «Продолжить»
  при повреждённом автосохранении не начинает новую игру. Срок ответа на письмо — от недели прихода.
- Аудит, декабрь 2026 (второй): ряды кнопок, которые при крупном тексте не помещаются, — `Style.flow`
  (перенос); подсказка дня у календаря уходит во всплывающую подсказку, если колонка не помещается на
  стене (`Calendar._column_height`); тест `tests/ui/scenes_scale.gd` проверяет 100–130 %. «Входящие» —
  порциями по `InboxView.PAGE` (`Game.inbox_limit`, кнопка `inbox-more`). До Закона 1986 года банк
  проверяет дробление с одобрения законопроекта Сенатом (`balance.finance.structuring_watch_date`,
  `structuring_watch_treasury`, `Finance.watch_in_force`). Неизвестный модуль `Game.open` не открывает.
- Читаемость и окно (аудит, декабрь 2026): `Style.MIN_SIZE` (14) — нижний предел шрифта в `Style.fs()`,
  `Style.readable(c)` (`MIN_ALPHA` 0,62) — нижний предел непрозрачности текста в `Style.label`; полный
  экран по умолчанию, в окне — `Game._fit_window` (1600×900 вписывается в экран). Даты сохранений — местное
  время (`Fmt.saved_at`). «Входящие» — кнопка `inbox-mark-read` (действие `read_cables`; без дела —
  `InboxView.quiet`). Релизная сборка — признак `release` (`Game.release_build`, `tools/export.sh release`):
  без режима правки текстов и журнала плейтеста. Иконка — `tools/icon-build.py` → `assets/icon/`
  (`icon.png` для проекта, `icon.ico` в .exe через `modify_resources`). Потолок объёма — 65 000 слов.
- Аудит, декабрь 2026 (третий): оверлеи (`Overlays._overlay`) прокручиваются целиком (`<имя>-scroll`,
  лист по центру, пока помещается); полосы прокрутки заметны — тема `Style.scroll_theme` на `main.gd`.
  Изменения со знаком — `Fmt.signed` (типографский минус `Fmt.MINUS`, не дефис). Ранние концовки
  объясняют себя — `Endings.cause` (шкала, предел, прирост за 4 недели или сорванный срок), строка
  `ending-cause`. Сейф: при фото — две колонки (снимок `PHOTO_W` слева, детали справа). Стенограмма
  встречи растягивается на свободное место. Подписи карты не выходят за рамку (`MapCanvas._text`).
  Ячейка доски — сила мотива словом (`BoardView.strength`), число — в подсказке; штамп документа —
  «К разбору», пока не сняты сведения. Полный `tools/ui-test.sh` очищает `build/screens/`.
- Аудит, декабрь 2026 (четвёртый): валютные средства не уходят в минус — `Campaign.free_fund` (фонд минус
  расходы подготовленных выходов) и `Campaign.cost_error` в `plan_op`, `Finance.plan`, `decide`,
  `Paperwork.resolve_error`, `CentreTasks.answer_error` (`fund_cost`), `Meeting.conversation_error`
  (`fund_cost`); кнопки без денег неактивны с причиной, в транше — остаток (`tranche-leftover`).
  Разговор или встреча на связи, исчерпавшие темы без контакта, — неудача (`Meeting.talked_out`).
  Поля действий нормализуются в начале `dispatch` (`STRING_FIELDS`, `SHAPED_FIELDS`), тест `test_actions`.
  Пропущенный ключ `ru.json` — `T.missing`, UI-сценарий проваливается. Сборки VK Play — с признаком
  `release`, без ID эмуляции пропускаются; отладочные ключи запуска в релизе не действуют.
  Автоигрок: «нетерпеливый» (`impatient` — все аресты в одну ночь), исследователи `explore_N`
  (`EXPLORERS`, ошибки по зерну `EXPLORER_SLIPS`, выбирают ещё не открытые ветки — `explored`),
  обещанное агенту платит до выходов; охват — `engine/coverage.gd`, тест `test_coverage` (пределы по
  видам), прогоны стратегий в тестах — из кэша `H.autoplay`. Фаззер — `tools/fuzz.gd`.
  Скорость: указатели с кэшем по самому списку (`is_same` + размер) — `Campaign.cable_by_id`,
  `Paperwork._clue_sources`, `Archive._event_types`; «Входящие» — один проход по документам и уликам
  (`InboxView.untaken_by_cable`), порция `PAGE` 25. Суммы в текстах контента — неразрывный пробел при
  выводе (`T.nbsp` в `T.loc`). Метка кампании `state.campaign_id` (новая игра) — чекпоинты и слоты
  прежней игры помечены «из прошлой кампании». «Об игре» — абзац об уровнях сложности.
- Стиль бесед: ответ (`reply`) не начинается с повтора слов героя с многоточием — предупреждение
  валидатора `echo` (`ContentRules._echo`); встречный вопрос допустим.
- Сюжетные линии: документы по условию `cable.requires_flags` (приходят утром после флага);
  разговоры не с кандидатами `kind: "conversation"` (`person`, `requires {act, week, flags}`,
  `start_rapport`, итоги с `flag_set`, рисками, Доверием), список — на магнитофоне;
  `Meeting.conversations`, `person_name`. Варианты фазы `variants [{flags_all, title, intro,
  outro}]` — `Campaign.act_text`. Пятая фаза «Рим»: варианты по `polygraph_passed` /
  `polygraph_inconclusive` / `polygraph_failed` / `kronos_absent`; встречи на связи с одним
  `order` и разными флагами — варианты; `Endings.notes` — строки итога пятой фазы. Флаг
  `contact_<target_id>` — связь с бесконтактным агентом установлена, `recruited_<target_id>` — кандидат
  завербован (линии агентов), `op.success_flag` — флаг чистого выхода. Условие открытия листа
  архива — части через «+» (`ending:…`, `flag:…`, событие): хроники судеб `arc_fate_*`.

- Отзыв плейтеста №1: время недели — дни (`Campaign.PHASE_RU`: понедельник, среда, пятница,
  воскресенье; `PHASE_DAY`, `phase_date`); `main.gd` сохраняет прокрутку списков между перестройками
  (`scroll_key` в meta — свой ключ, "" — не трогать). Обучение — `engine/tutorial.gd` (условия
  шагов), `content/tutorial/`, `content/help/`, `ui/tutorial_view.gd`; прогресс — в настройках
  (`tutorial`, `tutorial_ack`, `help_seen`), в тестах обучение выключено (`reset_for_test`).
  Задания Центра — `engine/centre_tasks.gd`, `content/tasks/`, `state.tasks`, действие
  `answer_task`, срок — `_tasks_night` (входит в предпросмотр доклада `Cipher.report_effects`:
  `report_trust` — только доклад), `ui/task_view.gd`, ящик «Задания»; `H.fresh()` снимает задания
  с контроля, `H.with_tasks()` — с заданиями. Вещдоки — `engine/evidence.gd`, `content/evidence/`,
  `state.evidence`, действие `inspect_detail`, `ui/evidence_view.gd` (сейф на стене, клавиша 9; фото сторон
  `assets/art/evidence/`, места деталей `rect`, текст поверх фото `overlay`; `cable_id` — документ о предмете).
  Новые поля состояния — `Schema.opt` с умолчанием в `saves.gd`: старые сохранения грузятся без переноса.
  Главное меню — `ui/main_menu.gd` (`Game.menu_open`, `menu_page`: new/load/settings/about;
  `menu_continue`, `menu_new_game`, `menu_load`, `open_menu`); игра стартует с меню (`--new` — сразу
  новая игра, `--desk` — без меню), новая кампания пишется на диск только по «Новая игра».
- Письма домой: блок `reply` у документа-письма (варианты с `family` и `centre_trust`), действие
  `reply_letter`, `state.family` (0–100) и `state.replies` (вариант, `none` — промолчал, `old` —
  письмо до обновления); `engine/family.gd`, баланс `balance.family`; молчание после срока —
  `_family_night`, кризис ниже порога — флаг `family_crisis` и решение `dec_fam_crisis`
  (`any_act`), в финале — флаг `family_close` / `family_kept` / `family_lost` (листы
  `arc_fate_home*`, строки итога, условие «Чистого триумфа»). Поле `family` есть и у эффектов
  решений и разговоров. UI — блок ответа под письмом (`DocumentView.reply_block`).
- Документы с механикой (аудит, декабрь 2026): `engine/paperwork.gd` — обстановка `situation`
  (наружка по районам и времени, с недели прихода `state.arrived`), время выхода `plan_op.time`
  (`balance.sdr.times`, `Paperwork.exit_heat` — предпросмотр, риск `situation` в `_resolve_op`),
  радиоконтроль `radio` (`state.radio`, примета `cleared` на маршруте), резолюции `resolution`
  (действие `resolve_document`, `state.resolutions`, срок — `_resolution_night`; эффекты — общий
  `Campaign._apply_effects`, `away_operative`/`away_weeks` → `state.away`), ссылки `decision_id`,
  `dialog_id`; `Paperwork.purpose` — блок «Что следует из документа» (`DocumentView.consequences`),
  пусто — «для сведения»; `Paperwork.received` — дата и время во «Входящих» (свежие сверху).
  Правило валидатора `_paperwork`. Таблица — `docs/audit-documents.md` (`python3 tools/audit-documents.py`
  после правки документов). Счётчик «Тембра» — `Meeting.pending_count`.
- Донесения агентов (сведения `channel: agent`) на доску сами не попадают: `Campaign._report` кладёт
  их в `state.reports` (clue_id → {week, dialog_id}) — запись на «Тембре» (`DialogView._report_view`,
  `Game.report_selected`, кнопки `report-<clue_id>`); игрок подчёркивает `chunk` → `take_clue`.
  `Campaign.untaken_reports` — неразобранные (входят в счётчик `Meeting.pending_count`).
- Материалы операции (`Campaign.operation_material`: сведения, не относящиеся ни к одному кандидату, —
  «Список», схема туннеля) в стопку доски не идут: отдельный раздел `materials` без перетаскивания.
- Время игры: `state.play_seconds` — копится в `Game._process` (стол открыт, окно в фокусе, без
  перерыва дольше 5 минут), переносится в состояние при каждом сохранении (`_stamp_time`,
  `flush_play_time` — выход, меню, слот); видно в слотах, на вкладке «Сохранения» и в итоге.
- Режим правки текстов (для автора во время плейтеста): настройка `author`, Ctrl+щелчок —
  `ui/author_mode.gd` (пометка источника `_src` = «<id>|<путь поля>» или `i18n:<ключ>`,
  `T.track`/`T.seen` — что откуда показано, правки и заметки в `user://author/edits.json`,
  применяются при запуске; защита подстановок и фрагментов-сведений), окно — `ui/author_view.gd`.
  Пользователь присылает edits.json → `python3 tools/apply-edits.py <файл>` (тексты в content/ и
  ru.json, заметки в `docs/author-notes.md`; несколько файлов с разных компьютеров сводятся, разные правки одного текста — показать пользователю) → validate, тесты, `tools/bible.py`, коммит.

## Договорённости
- Пользователь немного программировал. Объясняй ключевые решения коротко и по-русски.
  Код пишешь ты, а тексты, баланс и решения по дизайну — за пользователем.
- Каждый шаг ведёт в свою ветку `step-N-<name>`. Когда все проверки и CI зелёные, ветку сразу
  сливать в `main` (fast-forward) без вопроса пользователю — он так попросил.
- Историческая точность: линию КР в резидентуре вёл заместитель резидента — так и называем героя
  («заместитель резидента», обращение «товарищ полковник»); директивы Центра — «Вашингтон.
  Резиденту, для линии КР»; советские сотрудники живут в жилом корпусе комплекса на Маунт-Алто.
- Персонажи пирамиды вымышлены (Варгас, Кэллоуэй, Хэйлс, Дженкинс, Мендоса, Колдуэлл
  «Кронос»). Реальные люди — только в историческом контексте и хронике. Тон — документальный
  нуар в духе ле Карре, без пропаганды.
- GDScript: тип переменной, взятой из словаря через точку, не выводится — пиши `var x: Dictionary = …`.
