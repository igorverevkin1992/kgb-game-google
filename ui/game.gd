extends Node
## Глобальное состояние (автозагрузка Game): контент, кампания, настройки и состояние интерфейса.
## Любое изменение испускает `changed` — главная сцена перестраивает экран.
## Отладка из командной строки: godot -- --new (начать заново), --act=3 (стол как в акте 3).

signal changed

const VIEWS := ["map", "mice", "cipher", "finance", "dialog", "counterintel", "inbox", "archive", "evidence"]
const SETTINGS_SLOT := "settings"
const TEXT_SCALES := [1.0, 1.15, 1.3]

## Контент игры с балансом уровня сложности текущей кампании (Difficulty.of): интерфейс
## показывает в предпросмотрах те же числа, что применит движок.
var content: Dictionary = {}:
	get:
		return Difficulty.of(_content, state)
	set(v):
		_content = v
var _content: Dictionary = {}
var state: Dictionary = {}
## Уровень сложности для новой игры (выбор в главном меню и на вкладке «Сохранения»).
var new_difficulty := Difficulty.DEFAULT
var storage = null
## Отладка: стол как в акте N (на сам движок не влияет).
var debug_act := 0
const DEFAULT_SETTINGS := {"text_scale": 1.0, "instant_text": false, "crt": true, "fullscreen": true, "vol_master": 80, "vol_sfx": 80, "vol_ambient": 50, "telemetry": true,
	"tutorial": true, "tutorial_ack": [], "help_seen": [], "author": false}
const VOLUME_STEPS := [0, 25, 50, 80, 100]
var settings := DEFAULT_SETTINGS.duplicate(true)
## Звук стола (нет в консольных инструментах).
var sound: SoundBank = null
## Сборка демоверсии (экспорт «Windows Demo» с признаком demo); тесты задают сами.
var demo_build := OS.has_feature("demo")
## Сборка для VK Play (признак vkplay): Steam работает через «Эмуляцию Steam» VK Play, ссылки на
## магазин ведут на страницу VK Play.
var vkplay_build := OS.has_feature("vkplay")
## Сборка для магазина (tools/export.sh release / vkplay / web): без инструментов плейтеста —
## режима правки текстов, журнала плейтеста и F8. Признак «store» (а не встроенный «release» от --export-release).
var release_build := OS.has_feature("store")
## Steam (GodotSteam в Windows-сборке; без него — заглушка) и журнал плейтеста.
var steam: SteamBridge = null
var telemetry: Telemetry = null
## Короткое уведомление поверх стола (например, «отметка записана»): текст и момент показа.
var notice := ""
var notice_at := 0

## Режим правки текстов: открытая правка {shown, candidates, idx}, черновик текста и заметки.
var author_edit := {}
var author_draft := ""
var author_note := ""

## Главное меню: открыто ли и какой пункт справа ("", new, load, settings, about).
var menu_open := false
var menu_page := ""
var menu_error := ""

## Обучение: записка наставника свёрнута; открытая памятка модуля ("" — нет).
var tutorial_folded := false
var help_open := ""

## Открытый модуль/лоток или "" — виден весь стол.
var view := ""
var analyst_open := false
## Лист «Доложить о завершении фазы»: что останется непрожитым (Campaign.skipped_if_closed).
var close_preview := false
## Что случилось с автосохранением при запуске (восстановлено из копии, повреждено) — строка в меню.
var save_notice := ""
var service_open := false
var last_events: Array = []
var last_error := ""
var saved_at := 0
## Время игры: копится, пока открыт стол (не меню, окно в фокусе, игрок не отошёл больше чем на
## IDLE_LIMIT секунд), и прибавляется к state.play_seconds при каждом сохранении.
const IDLE_LIMIT := 300.0
var _play_acc := 0.0
var _idle := 0.0
## Открытый документ в лотке входящих и выбранный ящик (InboxView.FOLDERS).
var inbox_selected := ""
var inbox_folder := "all"
## Сколько документов списка «Входящих» показано (InboxView.PAGE и больше — «Показать ещё»).
var inbox_limit := 0
## Черновики ответов на задания Центра: {task_id: {q_id: option_id}}.
var task_draft := {}
const QUICKSAVE := "quicksave"
var _test_mode := false
var act1_briefing := false
## Утренняя сводка понедельника (события прошедшего воскресенья/ночи, очищается игроком или при уходе с понедельника).
var morning_events: Array = []
## Возврат из материала в открытое задание Центра (task_id).
var inbox_back_id := ""
## Доска мотивов: выбранная улика из стопки, открытое заключение и его черновики по целям.
var board_selected := ""
var board_analysis := ""
var board_form := {}
var board_forms := {}
## Черновик маршрута (день): {op_id, stops}.
var map_draft := {"op_id": "", "stops": []}
## Масштаб оперативной карты: "region" — Вашингтон и пригороды, "center" — центр города.
var map_zoom := "region"
## Идущий выезд (вечер): {op_id, step, verdict, marks, result} или пустой словарь.
var sdr_run := {}
## Шифроузел: вкладка (incoming / outgoing), выбранная директива, директива с выставленным
## ключом, идущая расшифровка {cable_id, start}, время проворота дисков и черновик шифрограммы.
const DECODE_SECONDS := 1.6
var cipher_tab := "incoming"
var cipher_selected := ""
var cipher_key_set := ""
var cipher_rotor_at := 0
var cipher_anim := {}
var cipher_draft := {"week": 0, "choices": {}, "request": ""}
## Беседа: выбранный козырь, последний шаг (дельты) и итог только что завершённой встречи.
var meeting_trump := ""
var last_meeting_delta := {}
var last_meeting_result := {}
## Финансовый журнал: выбранный агент и черновики траншей {target_id: {amount, instrument, parts}}.
var finance_agent := ""
## «Архив 1985»: открытая запись, фильтр раздела и признак возврата в эпилог.
var archive_selected := ""
var archive_section := "all"
var return_to_epilogue := false
## Сейф с вещдоками: выбранный предмет и его сторона.
var evidence_selected := ""
var evidence_side := 0
## Пульт обстановки: выбранное дело «Списка», фильтр и вкладка (картотека / полиграф).
var card_selected := ""
var counterintel_filter := "all"
var console_tab := "list"
## Документальный эпилог после финала: открытый лист (-1 — закрыт).
var epilogue_page := -1
## Карточка смены фаз операции: номер завершённой фазы (0 — не показывать).
var phase_card := 0
var finance_forms := {}
var tape_selected := -1
## Донесение агента, открытое на «Тембре» (clue_id), "" — нет.
var report_selected := ""
var tape_cursor := 0


var _slot_info_cache := {}


func slot_info(slot: String) -> Dictionary:
	if storage == null:
		return {}
	if not _slot_info_cache.has(slot):
		_slot_info_cache[slot] = Saves.slot_info(storage, slot, content)
	return _slot_info_cache[slot]


func _invalidate_slots() -> void:
	_slot_info_cache.clear()


func _ready() -> void:
	# Консольные инструменты (validate, unit-тесты) запускаются через --script: игре там делать нечего.
	if OS.get_cmdline_args().has("--script"):
		return
	content = ContentLoader.game_content()
	if content.is_empty():
		return
	if storage == null:
		storage = Saves.FileStorage.new()
	steam = SteamBridge.new()
	add_child(steam)
	if steam.restarting:
		return
	sound = SoundBank.new()
	add_child(sound)
	telemetry = Telemetry.new()
	add_child(telemetry)
	# Отладочные ключи (--act=N, --new, --desk) в релизной сборке не действуют.
	var args: PackedStringArray = PackedStringArray() if release_build else OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--act="):
			debug_act = clampi(int(a.trim_prefix("--act=")), 1, content.campaign.acts.size())
	_load_settings()
	_prepare_author()
	sound.start_ambient()
	if args.has("--new"):
		new_game(false)  # отладка: сразу за стол
		_start_telemetry()
		return
	# Запуск — с главного меню. За ним виден стол последней игры (или новой, ещё не начатой:
	# она не сохраняется, пока игрок не выберет «Новая игра»).
	menu_open = not args.has("--desk")
	var loaded := Saves.load_slot(storage, Saves.AUTOSAVE, content)
	if loaded.ok:
		state = loaded.state
		sync_achievements()
		if loaded.get("restored", false):
			save_notice = T.t("saves.restored")
			push_warning("[сохранение] %s — взята резервная копия" % loaded.main_error)
	else:
		if loaded.error != "Слот пуст":
			push_warning("[сохранение] %s" % loaded.error)
			save_notice = T.t("saves.broken", {"error": loaded.error})
		state = Campaign.new_campaign(content).state
	_start_telemetry()


## Фон комнаты: до раскрытия «Монополии» под ним едва слышный низкий гул — работы под зданием.
func _sync_ambient() -> void:
	if sound != null and not state.is_empty():
		sound.set_tunnel(not state.flags.has("monopoly_known"))


func close_phase_card() -> void:
	phase_card = 0
	changed.emit()


func _start_telemetry() -> void:
	_sync_ambient()
	telemetry.enabled = bool(settings.telemetry) and not release_build
	telemetry.start_session(state, view)


## Для тестов интерфейса: чистое хранилище в памяти и заданное состояние.
func reset_for_test(new_state: Dictionary = {}, mem_storage = null) -> void:
	_test_mode = true
	storage = mem_storage if mem_storage != null else Saves.MemoryStorage.new()
	_invalidate_slots()
	Overlays.reset_service()
	Overlays.service_tab = "saves"
	state = new_state if not new_state.is_empty() else Campaign.new_campaign(content).state
	Saves.persist(storage, null, state, content)
	debug_act = 0
	new_difficulty = Difficulty.DEFAULT
	_play_acc = 0.0
	demo_build = false
	vkplay_build = false
	release_build = false
	settings = DEFAULT_SETTINGS.duplicate(true)
	menu_open = false
	menu_page = ""
	author_edit = {}
	T.track = false
	settings.instant_text = true
	settings.tutorial = false  # старые сценарии без обучения; сценарии обучения включают его сами
	settings.telemetry = false  # тесты не пишут журнал плейтеста
	settings.fullscreen = false  # сценарии снимают экран в окне 1600×900
	if telemetry != null:
		telemetry.enabled = false
	notice = ""
	_apply_volumes()
	Style.text_scale = 1.0
	_clear_ui()
	saved_at = 0
	changed.emit()


func act() -> int:
	return debug_act if debug_act > 0 else state.act


func _process(delta: float) -> void:
	_idle += delta
	if menu_open or state.is_empty() or state.get("ending") != null or _idle > IDLE_LIMIT:
		return
	if steam != null and steam.overlay_open:
		return
	if not get_window().has_focus():
		return
	_play_acc += delta


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventKey or event is InputEventMouseMotion:
		_idle = 0.0


## Переносит накопленные целые секунды в состояние next (его потом сохраняют).
func _stamp_time(next: Dictionary) -> void:
	var add := int(_play_acc)
	if add <= 0:
		return
	_play_acc -= add
	next["play_seconds"] = int(next.get("play_seconds", 0)) + add


## Всего секунд игры в текущей кампании (сохранённые + ещё не сохранённые).
func play_seconds() -> int:
	return int(state.get("play_seconds", 0)) + int(_play_acc)


## Сохранить время игры, даже если ход не делали (выход, меню, сохранение в слот).
func flush_play_time() -> void:
	if storage == null or state.is_empty() or int(_play_acc) <= 0:
		return
	_stamp_time(state)
	storage.write(Saves.AUTOSAVE, Saves.serialize(state))
	_invalidate_slots()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		flush_play_time()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if sound != null:
			sound.set_focus_muted(true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		if sound != null:
			sound.set_focus_muted(false)
		if telemetry != null:
			telemetry.touch()
		# Синхронизация флага полного экрана, если окно изменили средствами ОС.
		if DisplayServer.get_name() != "headless" and not OS.has_feature("web") and not _test_mode:
			var is_fs := DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
			if bool(settings.get("fullscreen", true)) != is_fs:
				settings.fullscreen = is_fs
				if storage != null:
					storage.write(SETTINGS_SLOT, JSON.stringify(settings))
				changed.emit()


func dispatch(action: Dictionary) -> void:
	var prev := state
	var r := Campaign.dispatch(prev, content, action)
	if telemetry != null:
		telemetry.action(action, r.error, r.events, r.state, view)
	if r.error != "":
		last_error = r.error
		sfx("click", 0.65)
		changed.emit()
		return
	if steam != null:
		steam.unlock_many(Achievements.unlocked_by(content, r.events))
	_stamp_time(r.state)
	Saves.persist(storage, prev, r.state, content)
	_invalidate_slots()
	state = r.state
	if state.phase != prev.phase or state.week != prev.week:
		sdr_run = {}
		map_draft = {"op_id": "", "stops": []}
		if prev.phase == "night" and state.phase == "morning" and state.ending == null:
			morning_events = r.events.duplicate()
		elif state.phase != "morning":
			morning_events = []
	if state.ending != null:
		board_analysis = ""
	for e in r.events:
		if e.type == "analysis_approved":
			board_analysis = ""
		elif e.type == "op_planned":
			map_draft = {"op_id": "", "stops": []}
	_event_sound(r.events)
	_event_notice(r.events)
	if state.ending == null:
		for e in r.events:
			if e.type == "act_completed":
				phase_card = int(e.act)
	_sync_ambient()
	# Ход живой встречи — запоминаем дельты для индикатора последнего шага.
	if prev.meeting != null and state.meeting != null:
		last_meeting_delta = {
			"dr": int(state.meeting.rapport) - int(prev.meeting.rapport),
			"da": int(state.meeting.anxiety) - int(prev.meeting.anxiety),
		}
	elif prev.meeting == null and state.meeting != null:
		last_meeting_delta = {}
		last_meeting_result = {}
	# Встреча закончилась — на магнитофоне сразу её катушка, головка на последней строке.
	if prev.meeting != null and state.meeting == null:
		meeting_trump = ""
		last_meeting_delta = {}
		var outcome := ""
		for e in r.events:
			if e.type == "meeting_ended":
				outcome = str(e.get("outcome", ""))
		last_meeting_result = {"target_id": prev.meeting.target_id, "dialog_id": prev.meeting.dialog_id, "outcome": outcome, "events": r.events.duplicate()}
		if not state.tapes.is_empty():
			tape_selected = state.tapes.size() - 1
			tape_cursor = maxi(0, state.tapes[-1].lines.size() - 1)
	last_events = r.events
	last_error = ""
	saved_at = Time.get_ticks_msec()
	changed.emit()


## Один звук на действие — по самому заметному событию.
const EVENT_SOUNDS := [
	["target_recruited", "stamp"], ["target_unlocked", "stamp"], ["analysis_approved", "stamp"],
	["directive_verified", "stamp"], ["decision_made", "stamp"], ["document_resolved", "stamp"],
	["package_accepted", "stamp"], ["package_rejected", "stamp"], ["polygraph_result", "stamp"],
	["polygraph_rehearsed", "stamp"], ["report_submitted", "teletype"], ["task_answered", "teletype"],
	["quota_contested", "teletype"], ["meeting_started", "reel"], ["meeting_ended", "reel"],
	["polygraph_started", "reel"], ["tranche_sent", "paper"], ["letter_replied", "paper"],
	["list_planned", "pencil"], ["polygraph_prep", "pencil"], ["clue_found", "pencil"],
	["clue_pinned", "pencil"], ["evidence_found", "pencil"], ["evidence_nothing", "click"],
	["analysis_rejected", "click"], ["phase_changed", "click"],
]


func _event_sound(events: Array) -> void:
	for pair in EVENT_SOUNDS:
		if events.any(func(e): return e.type == pair[0]):
			sfx(pair[1])
			return


## Короткое уведомление поверх стола при ключевых находках (без лишнего changed.emit).
func _event_notice(events: Array) -> void:
	for e in events:
		if e.type == "target_unlocked":
			var t := Campaign.target_by_id(content, str(e.target_id))
			if not t.is_empty():
				notice = T.t("event.target_unlocked", {"name": T.loc(t.name)})
				notice_at = Time.get_ticks_msec()
				return
	for e in events:
		if e.type == "clue_found":
			var c := Campaign.clue_by_id(content, str(e.clue_id))
			if not c.is_empty():
				notice = T.t("event.clue_found", {"name": T.loc(c.title)})
				notice_at = Time.get_ticks_msec()
				return


func new_game(ironman := false) -> void:
	var r := Campaign.new_campaign(content, new_difficulty)
	# Метка кампании: контрольные точки прежней игры в списке загрузки помечаются.
	r.state.campaign_id = "%d-%d" % [Time.get_unix_time_from_system(), randi() % 100000]
	if ironman:
		r.state.flags.append(Campaign.IRONMAN_FLAG)
	if demo_build and Campaign.demo_last_act(content) > 0:
		r.state.flags.append(Campaign.DEMO_FLAG)
	_play_acc = 0.0
	Saves.persist(storage, null, r.state, content)
	_invalidate_slots()
	state = r.state
	save_notice = ""
	_sync_ambient()
	last_events = r.events
	_clear_ui()
	act1_briefing = not _test_mode
	saved_at = Time.get_ticks_msec()
	changed.emit()


func close_act1_briefing() -> void:
	act1_briefing = false
	sfx("paper")
	changed.emit()


func dismiss_morning_summary() -> void:
	morning_events = []
	sfx("paper")
	changed.emit()


func set_task_answer(task_id: String, q_id: String, option_id: String) -> void:
	var d: Dictionary = task_draft.get(task_id, {}).duplicate()
	d[q_id] = option_id
	task_draft[task_id] = d
	sfx("pencil")
	changed.emit()


func select_evidence(item_id: String) -> void:
	evidence_selected = item_id
	evidence_side = 0
	sfx("paper")
	if telemetry != null:
		telemetry.touch()
	changed.emit()


func set_evidence_side(i: int) -> void:
	evidence_side = i
	sfx("paper")
	changed.emit()


func show_more_inbox(n: int) -> void:
	inbox_limit = n
	changed.emit()


func set_inbox_folder(f: String) -> void:
	inbox_folder = f
	inbox_limit = 0
	sfx("click")
	changed.emit()


## Сохранение демоверсии в полной игре: следующая фаза операции.
func continue_full() -> void:
	var prev := state
	var r := Campaign.continue_full(prev, content)
	if r.error != "":
		last_error = r.error
		sfx("click", 0.65)
		changed.emit()
		return
	Saves.persist(storage, prev, r.state, content)
	_invalidate_slots()
	state = r.state
	_sync_ambient()
	last_events = r.events
	_clear_ui()
	phase_card = int(prev.act)
	saved_at = Time.get_ticks_msec()
	changed.emit()


## Название платформы для служебной строки (подставляется из кода, не из ru.json).
func platform_name() -> String:
	if OS.has_feature("web"):
		return "Web"
	return "VK Play" if vkplay_build else "Steam"


## Есть ли куда вести из демоверсии: App ID Steam или страница VK Play.
func has_store_page() -> bool:
	if vkplay_build:
		return str(ProjectSettings.get_setting("vkplay/store_url", "")) != ""
	return int(ProjectSettings.get_setting("steam/full_app_id", 0)) > 0


## Демоверсия: страница полной игры в магазине (оверлей Steam, страница VK Play или браузер).
func open_store() -> void:
	if vkplay_build:
		var url := str(ProjectSettings.get_setting("vkplay/store_url", ""))
		if url != "":
			OS.shell_open(url)
		return
	if steam != null:
		steam.open_store(int(ProjectSettings.get_setting("steam/full_app_id", 0)))


## Загрузить слот; возвращает текст ошибки или "".
## Сверка достижений с журналом кампании: открывает то, что было заработано без Steam.
func sync_achievements() -> void:
	if steam != null and not state.is_empty():
		steam.unlock_many(Achievements.from_log(content, state))


func load_game(slot: String) -> String:
	flush_play_time()
	var r := Saves.load_slot(storage, slot, content)
	if not r.ok:
		sfx("click", 0.65)
		return r.error
	_play_acc = 0.0
	storage.write(Saves.AUTOSAVE, Saves.serialize(r.state))
	_invalidate_slots()
	state = r.state
	save_notice = ""
	_sync_ambient()
	sync_achievements()
	last_events = []
	_clear_ui()
	saved_at = Time.get_ticks_msec()
	sfx("paper")
	changed.emit()
	return ""


func save_to_slot(slot: String) -> bool:
	flush_play_time()
	var ok := Saves.save_manual(storage, slot, state)
	if ok:
		_invalidate_slots()
		saved_at = Time.get_ticks_msec()
		sfx("paper")
		notice = T.t("saves.saved")
		notice_at = saved_at
		changed.emit()
	else:
		sfx("click", 0.65)
	return ok


func delete_slot(slot: String) -> void:
	if storage == null or slot == Saves.AUTOSAVE:
		return
	storage.remove(slot)
	_invalidate_slots()
	sfx("click")
	changed.emit()


## F5: быстрое сохранение в отдельный слот (в «Железном занавесе» недоступно).
func quick_save() -> void:
	if state.is_empty() or state.get("ending") != null:
		return
	if Campaign.is_ironman(state):
		sfx("click", 0.65)
		show_notice(T.t("saves.ironmanNoCheckpoints"))
		return
	if save_to_slot(QUICKSAVE):
		show_notice("%s [F5]" % T.t("saves.saved"))


## F9: загрузка быстрого сохранения.
func quick_load() -> void:
	if state.is_empty():
		return
	if Campaign.is_ironman(state):
		sfx("click", 0.65)
		show_notice(T.t("saves.ironmanNoCheckpoints"))
		return
	var err := load_game(QUICKSAVE)
	if err != "":
		show_notice(err)
	else:
		show_notice("%s [F9]" % T.t("saves.load"))


func is_unlocked(v: String) -> bool:
	if not Modules.ORDER.has(v):
		return false  # неизвестный модуль (опечатка в вызове) не открываем — экран не падает
	return v == "inbox" or act() >= Modules.unlock_act(v)


## Звук при открытии модуля — только у «механических» предметов; бумажные открываются тихо
## (раньше на каждый переход шуршала бумага — в плейтесте это звучало как помехи).
const OPEN_SOUNDS := {"evidence": "click", "cipher": "click", "dialog": "reel", "counterintel": "click"}


func open(v: String) -> void:
	if is_unlocked(v):
		if v != view:
			if OPEN_SOUNDS.has(v):
				sfx(OPEN_SOUNDS[v])
			# Не показываем памятку поверх пустого пульта до появления «Списка» или полиграфа.
			var empty_ci: bool = v == "counterintel" and state.get("list") == null and state.get("polygraph") == null
			if not empty_ci and settings.get("tutorial", true) and not settings.get("help_seen", []).has(v) and not Tutorial.help_for(content, v).is_empty():
				help_open = v
			if v == "counterintel":
				var lst_closed: bool = state.get("list") == null or state.flags.has(ArrestWindow.WINDOW_CLOSED_FLAG)
				if lst_closed and state.get("polygraph") != null:
					console_tab = "polygraph"
			if telemetry != null:
				telemetry.view_opened(state, v)
		last_error = ""
		if sdr_run.get("result", "") != "":
			sdr_run = {}
		view = v
		analyst_open = false
		service_open = false
		changed.emit()


func close() -> void:
	var prev_view := view
	close_preview = false
	epilogue_page = -1
	phase_card = 0
	act1_briefing = false
	return_to_epilogue = false
	view = ""
	last_error = ""
	if sdr_run.get("result", "") != "":
		sdr_run = {}
	analyst_open = false
	service_open = false
	if prev_view != "" and telemetry != null:
		telemetry.view_opened(state, "")
	changed.emit()


func open_close_preview() -> void:
	close_preview = true
	changed.emit()


## Доложить о завершении фазы (фаза закроется в воскресенье после доклада).
func confirm_close_act() -> void:
	close_preview = false
	dispatch({"type": "close_act"})


func cancel_close_act() -> void:
	dispatch({"type": "close_act", "cancel": true})


func toggle_analyst() -> void:
	analyst_open = not analyst_open
	sfx("paper")
	if analyst_open and telemetry != null:
		telemetry.view_opened(state, "analyst")
	changed.emit()


## Текущий шаг обучения ({} — нет: выключено, пройдено или игра окончена).
func tutorial_step() -> Dictionary:
	if not settings.get("tutorial", true):
		return {}
	return Tutorial.current(content, state, view, settings.get("tutorial_ack", []))


func ack_tutorial(step_id: String) -> void:
	var acked: Array = settings.get("tutorial_ack", []).duplicate()
	if not acked.has(step_id):
		acked.append(step_id)
	set_setting("tutorial_ack", acked)


func reset_tutorial() -> void:
	settings["tutorial_ack"] = []
	settings["help_seen"] = []
	settings["tutorial"] = true
	storage.write(SETTINGS_SLOT, JSON.stringify(settings))
	sfx("click")
	changed.emit()


func toggle_tutorial_fold() -> void:
	tutorial_folded = not tutorial_folded
	changed.emit()


## Памятка модуля: сама — при первом открытии (если обучение включено), потом — по кнопке.
func show_help(v: String) -> void:
	help_open = v
	sfx("paper")
	if telemetry != null:
		telemetry.view_opened(state, "help", v)
	changed.emit()


func close_help() -> void:
	var seen: Array = settings.get("help_seen", []).duplicate()
	if help_open != "" and not seen.has(help_open):
		seen.append(help_open)
	help_open = ""
	set_setting("help_seen", seen)


## Есть ли что продолжать: автосохранение на диске.
func has_save() -> bool:
	return storage != null and not slot_info(Saves.AUTOSAVE).is_empty()


func open_menu() -> void:
	flush_play_time()
	_clear_ui()
	menu_open = true
	menu_page = ""
	menu_error = ""
	changed.emit()


func set_new_difficulty(level: String) -> void:
	if Difficulty.LEVELS.has(level):
		new_difficulty = level
		sfx("click")
		changed.emit()


func set_menu_page(page: String) -> void:
	if page == "new" and menu_page != "new":
		new_difficulty = Difficulty.level_of(state)  # по умолчанию — уровень текущей кампании
	menu_page = page
	menu_error = ""
	changed.emit()


func menu_continue() -> void:
	var loaded := Saves.load_slot(storage, Saves.AUTOSAVE, content)
	if not loaded.ok:
		# Продолжать нечего: не уходить из меню, иначе первое же действие запишет поверх
		# автосохранения новую кампанию. Игрок выбирает контрольную точку или слот.
		save_notice = T.t("saves.broken", {"error": loaded.error})
		changed.emit()
		return
	state = loaded.state
	last_events = []
	_play_acc = 0.0
	_sync_ambient()
	sync_achievements()
	save_notice = ""
	menu_open = false
	menu_page = ""
	_clear_ui()
	sfx("click")
	changed.emit()


## Открыть вещдок в Сейфе за один перерендер.
func open_evidence(ev_id: String) -> void:
	evidence_selected = ev_id
	evidence_side = 0
	open("evidence")


## Вернуться из Архива в документальный эпилог за один перерендер.
func return_to_epilogue_view() -> void:
	view = ""
	return_to_epilogue = false
	epilogue_page = 0
	sfx("paper")
	changed.emit()


## Закрыть только служебную папку (сохраняя открытый под ней модуль).
func close_service() -> void:
	service_open = false
	sfx("click")
	changed.emit()


## Закрыть только окно предпросмотра завершения фазы.
func close_close_preview() -> void:
	close_preview = false
	sfx("click")
	changed.emit()


func menu_new_game(ironman: bool) -> void:
	menu_open = false
	menu_page = ""
	new_game(ironman)


func menu_load(slot: String) -> void:
	var err := load_game(slot)
	if err != "":
		menu_error = err
		changed.emit()
		return
	menu_open = false
	menu_page = ""
	changed.emit()


# ——— Режим правки текстов ———

## Правки автора применяются всегда (если есть); пометки источников — когда режим включён.
func _prepare_author() -> void:
	if release_build:
		settings.author = false
		T.track = false
		return
	AuthorMode.load_edits()
	if settings.get("author", false) or not AuthorMode.edits.is_empty():
		AuthorMode.prepare(content)
	T.track = settings.get("author", false)


func author_open(shown: String) -> void:
	author_edit = {"shown": shown, "candidates": AuthorMode.find(shown), "idx": 0}
	_author_load_draft()
	changed.emit()


func author_pick(i: int) -> void:
	author_edit.idx = i
	_author_load_draft()
	changed.emit()


func _author_load_draft() -> void:
	var c: Array = author_edit.get("candidates", [])
	if c.is_empty():
		author_draft = ""
		author_note = ""
		return
	var src: String = c[int(author_edit.idx)]
	author_draft = AuthorMode.current(src)
	author_note = String(AuthorMode.edits.get(src, {}).get("note", ""))


func author_save() -> void:
	var src: String = author_edit.candidates[int(author_edit.idx)]
	if not AuthorMode.missing_placeholders(src, author_draft).is_empty() or not AuthorMode.missing_chunks(src, author_draft, content).is_empty():
		changed.emit()
		return
	AuthorMode.save(src, author_draft, author_note)
	author_edit = {}
	show_notice(T.t("author.saved"))


func author_revert() -> void:
	AuthorMode.revert(author_edit.candidates[int(author_edit.idx)])
	author_edit = {}
	show_notice(T.t("author.reverted"))


func author_close() -> void:
	author_edit = {}
	changed.emit()


## Служебная папка сразу на вкладке сохранений (кнопка «Сохранить игру» на календаре).
func open_saves() -> void:
	Overlays.service_tab = "saves"
	open_service()


## Выход из игры: последнее действие уже записано в автосейв.
func quit_game() -> void:
	flush_play_time()
	get_tree().quit()


func open_service() -> void:
	if not service_open:
		Overlays.reset_service()  # старая ошибка загрузки и начатое подтверждение не переживают закрытие
		sfx("paper")
		if telemetry != null:
			telemetry.view_opened(state, "service")
	service_open = true
	analyst_open = false
	changed.emit()


## Короткий звук стола (если звук есть).
func sfx(name: String, pitch := 1.0) -> void:
	if sound != null:
		sound.play(name, pitch)


## F8: «застрял здесь» — отметка в журнале плейтеста с местом в игре.
func mark_stuck() -> void:
	if telemetry == null or release_build:
		return
	telemetry.stuck(state, view)
	show_notice(T.t("telemetry.marked") if telemetry.enabled else T.t("telemetry.off"))


func show_notice(text: String) -> void:
	notice = text
	notice_at = Time.get_ticks_msec()
	changed.emit()


func set_setting(key: String, value: Variant) -> void:
	settings[key] = value
	if key == "author":
		_prepare_author()
	if key == "telemetry" and telemetry != null:
		telemetry.enabled = bool(value) and not release_build
	if key == "fullscreen":
		_apply_window()
	storage.write(SETTINGS_SLOT, JSON.stringify(settings))
	_apply_volumes()
	sfx("click")
	changed.emit()


## Полный экран или окно — по настройке (в тестах и без окна ничего не делаем).
func _apply_window() -> void:
	if DisplayServer.get_name() == "headless" or OS.has_feature("web"):
		return
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if settings.get("fullscreen", true) else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != want:
		DisplayServer.window_set_mode(want)
	if want == DisplayServer.WINDOW_MODE_WINDOWED:
		_fit_window()


## Окно не больше экрана: на ноутбуке 1366×768 или с панелью задач окно 1600×900 не помещается —
## уменьшаем с теми же пропорциями и ставим по центру свободной области экрана.
func _fit_window() -> void:
	var area := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	if area.size.x <= 0 or area.size.y <= 0:
		return
	var base := Vector2(1600, 900)
	var k: float = minf(1.0, minf(area.size.x * 0.94 / base.x, (area.size.y - 40) * 0.94 / base.y))
	var size := Vector2i(base * k)
	DisplayServer.window_set_size(size)
	DisplayServer.window_set_position(area.position + (area.size - size) / 2)


## Alt+Enter — полный экран / окно.
func toggle_fullscreen() -> void:
	set_setting("fullscreen", not settings.get("fullscreen", true))


func _apply_volumes() -> void:
	if sound == null:
		return
	sound.set_volume("Master", int(settings.vol_master))
	sound.set_volume("SFX", int(settings.vol_sfx))
	sound.set_volume("Ambient", int(settings.vol_ambient))


func set_text_scale(scale: float) -> void:
	settings.text_scale = scale
	Style.text_scale = scale
	storage.write(SETTINGS_SLOT, JSON.stringify(settings))
	sfx("click")
	changed.emit()


## «Мгновенный вывод текста»: расшифровка без анимации ленты.
func set_instant_text(on: bool) -> void:
	settings.instant_text = on
	storage.write(SETTINGS_SLOT, JSON.stringify(settings))
	sfx("click")
	changed.emit()


## Открыть документ в лотке; непрочитанный отмечается прочитанным.
func select_document(cable_id: String, from_task := "") -> void:
	inbox_selected = cable_id
	inbox_back_id = from_task
	if telemetry != null:
		telemetry.touch()
	if cable_id == "" or cable_id.begins_with("dec_") or cable_id.begins_with("task_") or cable_id == PackageView.ITEM:
		changed.emit()
		return
	if not state.read_cables.has(cable_id):
		dispatch({"type": "read_cable", "cable_id": cable_id})
	else:
		changed.emit()


## Снять улику-фрагмент из документа (клик по подсвеченной фразе).
func take_clue(clue_id: String) -> void:
	dispatch({"type": "take_clue", "clue_id": clue_id})


func select_board_clue(clue_id: String) -> void:
	board_selected = "" if board_selected == clue_id else clue_id
	sfx("click")
	changed.emit()


## Приколоть улику (выбранную или перетащенную) к досье: axis "" — общее поле.
func pin_clue(clue_id: String, target_id: String, axis: String) -> void:
	if clue_id == "":
		return
	board_selected = ""
	dispatch({"type": "pin_clue", "clue_id": clue_id, "target_id": target_id, "axis": axis})


## Открепить приколотую улику до утверждения заключения.
func unpin_clue(clue_id: String, target_id: String, axis := "") -> void:
	if clue_id == "":
		return
	var a := {"type": "unpin_clue", "clue_id": clue_id, "target_id": target_id}
	if axis != "":
		a.axis = axis
	dispatch(a)


func open_analysis(target_id: String) -> void:
	board_analysis = target_id
	if target_id == "":
		board_form = {}
	else:
		if not board_forms.has(target_id):
			board_forms[target_id] = {}
		board_form = board_forms[target_id]
	sfx("paper")
	changed.emit()


func set_board_form(field: String, value: String) -> void:
	if board_analysis != "":
		if not board_forms.has(board_analysis):
			board_forms[board_analysis] = {}
		board_forms[board_analysis][field] = value
		board_form = board_forms[board_analysis]
	else:
		board_form[field] = value
	sfx("click")
	changed.emit()


func set_map_zoom(zoom: String) -> void:
	if map_zoom != zoom:
		map_zoom = zoom
		sfx("click")
		changed.emit()


func set_map_draft(op_id: String, stops: Array) -> void:
	var same: bool = map_draft.get("op_id", "") == op_id
	var who: String = map_draft.get("operative", Delegation.RESIDENT) if same else Delegation.RESIDENT
	var time: String = map_draft.get("time", "day") if same else "day"
	var fixed: String = Campaign.op_by_id(content, op_id).get("time", "") if op_id != "" else ""
	if fixed != "":
		time = fixed  # встреча — в условленное время
	map_draft = {"op_id": op_id, "stops": stops, "operative": who, "time": time}
	sfx("click")
	changed.emit()


## Открыть карту с сразу выбранной операцией (например, со страницы досье или магнитофона).
func open_map_for(op_id: String) -> void:
	if op_id != "":
		var cur_stops: Array = map_draft.get("stops", []) if map_draft.get("op_id", "") == op_id else []
		var who: String = map_draft.get("operative", Delegation.RESIDENT) if map_draft.get("op_id", "") == op_id else Delegation.RESIDENT
		var time: String = map_draft.get("time", "day") if map_draft.get("op_id", "") == op_id else "day"
		var op := Campaign.op_by_id(content, op_id)
		var fixed: String = op.get("time", "")
		if fixed != "":
			time = fixed
		map_draft = {"op_id": op_id, "stops": cur_stops, "operative": who, "time": time}
		var st = MapGeo.site(content, op.get("location", {}).get("site_id", ""))
		if st != null and MapCanvas.in_center(st):
			map_zoom = "center"
	open("map")


## Время выхода: утро, день или вечер (наружка за выход — по обстановке).
func set_map_time(time: String) -> void:
	map_draft["time"] = time
	sfx("click")
	changed.emit()


## Кому поручить выход: резидент сам или подчинённый.
func set_map_operative(id: String) -> void:
	map_draft["operative"] = id
	sfx("click")
	changed.emit()


func set_sdr_run(run: Dictionary) -> void:
	# Выезд начинается: если весь маршрут и объект — в центре города, карта сразу в центре.
	if sdr_run.is_empty() and not run.is_empty() and state.routes.has(run.op_id):
		var ids: Array = state.routes[run.op_id].stops.duplicate()
		var op: Dictionary = Campaign.op_by_id(content, run.op_id)
		ids.append(op.get("location", {}).get("site_id", ""))
		var all_center := true
		for id in ids:
			var st = MapGeo.site(content, id)
			if st != null and not MapCanvas.in_center(st):
				all_center = false
		map_zoom = "center" if all_center else "region"
	sdr_run = run
	sfx("click")
	changed.emit()


# ——— Финансовый журнал ———

func select_finance_agent(id: String) -> void:
	finance_agent = id
	sfx("click")
	changed.emit()


## Черновик транша: по умолчанию — остаток обещанного наличными одной частью.
func finance_form_for(id: String) -> Dictionary:
	if not finance_forms.has(id):
		var left := Finance.promise_left(state, content, id)
		finance_forms[id] = {"amount": left if left > 0 else 1000, "instrument": "cash", "parts": 1}
	return finance_forms[id]


func set_finance_form(id: String, field: String, value: Variant) -> void:
	finance_form_for(id)[field] = value
	sfx("click")
	changed.emit()


func send_tranche(id: String) -> void:
	var f := finance_form_for(id)
	finance_forms.erase(id)
	dispatch({"type": "pay_agent", "target_id": id, "amount": int(f.amount), "instrument": f.instrument,
		"parts": int(f.parts) if f.instrument == "cash" else 1})


func open_archive(entry_id: String, from_epilogue := false) -> void:
	return_to_epilogue = from_epilogue
	archive_section = "all"
	archive_selected = entry_id
	epilogue_page = -1
	open("archive")


func set_archive_section(sec: String) -> void:
	archive_section = sec
	sfx("click")
	changed.emit()


func set_epilogue_page(i: int) -> void:
	epilogue_page = i
	sfx("paper")
	changed.emit()


func select_card(card_id: String) -> void:
	card_selected = card_id
	sfx("click")
	changed.emit()


func set_counterintel_filter(flt: String) -> void:
	counterintel_filter = flt
	sfx("click")
	changed.emit()


func set_console_tab(tab: String) -> void:
	console_tab = tab
	sfx("click")
	if telemetry != null:
		telemetry.view_opened(state, "counterintel", tab)
	changed.emit()


func select_archive(entry_id: String) -> void:
	archive_selected = entry_id
	sfx("paper")
	if telemetry != null:
		telemetry.touch()
	changed.emit()


# ——— Беседа ———

## Открыть магнитофон сразу на списке кандидатов и ждущих разговоров (сняв старую катушку).
func open_dialog_list() -> void:
	tape_selected = -1
	report_selected = ""
	open("dialog")


func start_meeting(target_id: String, dialog_id := "") -> void:
	meeting_trump = ""
	tape_selected = -1
	report_selected = ""
	last_meeting_delta = {}
	last_meeting_result = {}
	var a := {"type": "start_meeting", "target_id": target_id}
	if dialog_id != "":
		a.dialog_id = dialog_id
	dispatch(a)
	if last_error == "" and view != "dialog":
		view = "dialog"
		changed.emit()


func select_trump(clue_id: String) -> void:
	meeting_trump = "" if meeting_trump == clue_id else clue_id
	sfx("click")
	changed.emit()


## Ответ тоном (вместе с выбранным козырем, если он есть).
func meeting_reply(tone: String) -> void:
	var clue := meeting_trump
	meeting_trump = ""
	var had := state.meeting != null
	dispatch({"type": "meeting_turn", "tone": tone, "clue_id": clue})
	if had and state.meeting != null and last_error == "":
		sfx("click")


func select_tape(i: int) -> void:
	tape_selected = i
	tape_cursor = 0
	report_selected = ""
	last_meeting_result = {}
	sfx("reel")
	changed.emit()


func select_report(clue_id: String) -> void:
	report_selected = clue_id
	tape_selected = -1
	last_meeting_result = {}
	sfx("reel")
	changed.emit()


func tape_seek(delta: int) -> void:
	if tape_selected < 0 or tape_selected >= state.tapes.size():
		return
	var next := clampi(tape_cursor + delta, 0, maxi(0, state.tapes[tape_selected].lines.size() - 1))
	if next != tape_cursor:
		tape_cursor = next
		sfx("click")
		changed.emit()


func tape_jump(index: int) -> void:
	if tape_selected < 0 or tape_selected >= state.tapes.size():
		return
	tape_cursor = clampi(index, 0, maxi(0, state.tapes[tape_selected].lines.size() - 1))
	sfx("click")
	changed.emit()


## Пробел на катушке: к следующей строке с неснятой оговоркой (по кругу).
func tape_next_slip() -> void:
	if tape_selected < 0 or tape_selected >= state.tapes.size():
		return
	var tape: Dictionary = state.tapes[tape_selected]
	var slips := DialogView.slip_lines(state, Meeting.dialog_by_id(content, tape.dialog_id), tape.lines)
	if slips.is_empty():
		return
	var nxt: int = slips[0]
	for i in slips:
		if i > tape_cursor:
			nxt = i
			break
	tape_cursor = nxt
	sfx("click")
	changed.emit()


# ——— Шифроузел ———

func open_cipher(tab: String) -> void:
	cipher_tab = tab
	open("cipher")


func set_cipher_tab(tab: String) -> void:
	cipher_tab = tab
	sfx("click")
	if telemetry != null:
		telemetry.view_opened(state, "cipher", tab)
	changed.emit()


func select_directive(cable_id: String) -> void:
	cipher_tab = "incoming"
	cipher_selected = cable_id
	sfx("click")
	changed.emit()


## Выставить диски по ключевому блокноту (первый шаг ритуала).
func set_cipher_key(cable_id: String) -> void:
	cipher_key_set = cable_id
	cipher_rotor_at = 0 if settings.instant_text else Time.get_ticks_msec()
	sfx("rotor")
	changed.emit()


## Принять шифрограмму: директива расшифрована (прочитана), лента печатает открытый текст.
func decode_directive(cable_id: String) -> void:
	cipher_anim = {} if settings.instant_text else {"cable_id": cable_id, "start": Time.get_ticks_msec()}
	sfx("teletype")
	dispatch({"type": "read_cable", "cable_id": cable_id})


## Пропустить печать ленты (клик по ленте) или закончить её.
func finish_decode() -> void:
	if not cipher_anim.is_empty():
		cipher_anim = {}
		changed.emit()


func verify_directive(cable_id: String, decision: String) -> void:
	dispatch({"type": "verify_cable", "cable_id": cable_id, "decision": decision})


## Черновик шифрограммы живёт до конца недели.
func report_draft() -> Dictionary:
	if cipher_draft.week != state.week:
		cipher_draft = {"week": state.week, "choices": {}, "request": ""}
	return cipher_draft


func set_report_choice(key: String, choice: String) -> void:
	report_draft().choices[key] = choice
	sfx("click")
	changed.emit()


func set_report_request(request_id: String) -> void:
	var d := report_draft()
	d.request = "" if d.request == request_id else request_id
	sfx("click")
	changed.emit()


func send_report() -> void:
	var d := report_draft()
	dispatch({"type": "submit_report", "choices": d.choices.duplicate(), "request": d.request})


func _clear_ui() -> void:
	close_preview = false
	act1_briefing = false
	morning_events = []
	inbox_back_id = ""
	view = ""
	analyst_open = false
	service_open = false
	last_error = ""
	inbox_selected = ""
	inbox_folder = "all"
	inbox_limit = 0
	task_draft = {}
	evidence_selected = ""
	evidence_side = 0
	board_selected = ""
	board_analysis = ""
	board_form = {}
	board_forms = {}
	map_draft = {"op_id": "", "stops": []}
	map_zoom = "region"
	sdr_run = {}
	cipher_tab = "incoming"
	cipher_selected = ""
	cipher_key_set = ""
	cipher_rotor_at = 0
	cipher_anim = {}
	cipher_draft = {"week": 0, "choices": {}, "request": ""}
	meeting_trump = ""
	last_meeting_delta = {}
	last_meeting_result = {}
	tape_selected = -1
	tape_cursor = 0
	report_selected = ""
	finance_agent = ""
	finance_forms = {}
	archive_selected = ""
	archive_section = "all"
	return_to_epilogue = false
	card_selected = ""
	counterintel_filter = "all"
	console_tab = "list"
	epilogue_page = -1
	phase_card = 0
	help_open = ""
	tutorial_folded = false
	notice = ""
	notice_at = 0
	PackageView._confirm_accept = false
	CounterintelView._confirm_contest_week = -1
	FinanceView._confirm_tranche = ""
	BoardView._expanded_pin = ""
	Overlays.reset_service()


func _exit_tree() -> void:
	Style.clear_caches()
	MainMenu._shade_tex = null
	T._sum_re = null
	AuthorMode._ph_re = null
	AuthorMode._norm_re = null
	WordCount._re = null
	ContentRules._echo_re = null
	ContentRules._age16_re.clear()


func _load_settings() -> void:
	var r := Util.parse_json(storage.read(SETTINGS_SLOT))
	if r.ok and typeof(r.data) == TYPE_DICTIONARY:
		var sc: float = r.data.get("text_scale", 1.0)
		if TEXT_SCALES.any(func(x): return is_equal_approx(x, sc)):
			settings.text_scale = sc
		settings.instant_text = r.data.get("instant_text", false) == true
		settings.crt = r.data.get("crt", true) == true
		settings.fullscreen = r.data.get("fullscreen", true) == true
		settings.telemetry = r.data.get("telemetry", true) == true
		settings.tutorial = r.data.get("tutorial", true) == true
		settings.author = r.data.get("author", false) == true
		for k in ["tutorial_ack", "help_seen"]:
			var list = r.data.get(k, [])
			settings[k] = (list as Array).filter(func(x): return typeof(x) == TYPE_STRING) if typeof(list) == TYPE_ARRAY else []
		for k in ["vol_master", "vol_sfx", "vol_ambient"]:
			var v = r.data.get(k, DEFAULT_SETTINGS[k])
			if typeof(v) in [TYPE_INT, TYPE_FLOAT]:
				settings[k] = clampi(int(v), 0, 100)
	_apply_volumes()
	_apply_window()
	Style.text_scale = settings.text_scale
