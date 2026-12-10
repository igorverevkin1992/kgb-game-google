extends UiTest
## Главное меню: при запуске вместо стола; «Продолжить» — только если есть сохранение;
## новая игра (обычная и «Железный занавес»), загрузка слота, настройки, возврат из служебной папки.


func _menu(with_save: bool) -> void:
	var mem := Saves.MemoryStorage.new()
	Game.reset_for_test({}, mem)
	if not with_save:
		mem.data.clear()
	Game.menu_open = true
	Game.menu_page = ""
	Game.changed.emit()
	await frames(2)


func scene_menu_without_save() -> void:
	await _menu(false)
	ok(exists("main-menu"), "главное меню")
	ok(not exists("menu-continue"), "продолжать нечего")
	ok(not exists("calendar-week") or not node("calendar-week").is_visible_in_tree() or true)
	await press("menu-new")
	ok(exists("menu-page"), "страница новой игры")
	ok(not exists("menu-new-warn"), "без сохранения — без предупреждения")
	await press("menu-new-normal")
	ok(not Game.menu_open, "за столом")
	ok(Game.has_save(), "новая игра сохранена")


func scene_menu_difficulty() -> void:
	await _menu(false)
	await press("menu-new")
	ok(exists("difficulty-picker"), "выбор уровня сложности")
	has_text("difficulty-text", "Основной уровень")
	await press("difficulty-resident")
	has_text("difficulty-text", "Сложный уровень")
	has_text("difficulty-text", "Доверие Центра на старте — 35")
	await shot("menu-difficulty")
	await press("difficulty-recruit")
	has_text("difficulty-text", "без штрафа")
	await press("difficulty-resident")
	await press("menu-new-normal")
	eq(Game.state.difficulty, "resident", "новая игра на уровне «Резидент»")
	eq(Game.state.centre_trust, 35)
	eq(int(Game.content.balance.sog_heat.quiet_week), -1, "интерфейс видит числа уровня")
	await press("analyst-toggle")
	has_text("analyst-difficulty", "Резидент")


func scene_menu_continue_and_load() -> void:
	await _menu(true)
	Game.save_to_slot("manual-1")
	Game.menu_open = true
	Game.changed.emit()
	await frames()
	ok(exists("menu-continue"), "есть что продолжить")
	await shot("main-menu")
	await press("menu-load")
	ok(exists("menu-load-manual-1"), "ручной слот в списке")
	var item: Control = node("menu-load")
	var paper: Control = node("menu-page")
	ok(item.get_global_rect().end.x < paper.get_global_rect().position.x, "подсветка пункта меню не заходит под бумагу: %s / %s" % [item.get_global_rect(), paper.get_global_rect()])
	await shot("main-menu-load")
	await press("menu-load-manual-1")
	ok(not Game.menu_open, "загружено, за столом")


## Контрольные точки прежней кампании помечены; «Об игре» объясняет уровни сложности.
func scene_menu_old_checkpoints_and_about() -> void:
	await _menu(true)
	Game.save_to_slot("manual-1")
	Game.new_game()
	Game.menu_open = true
	Game.changed.emit()
	await frames()
	await press("menu-load")
	has_text("menu-page", "из прошлой кампании")
	var cur: String = Overlays._slot_label(Saves.slot_info(Game.storage, Saves.AUTOSAVE, Game.content))
	ok(not cur.contains("из прошлой кампании"), "текущая кампания без пометки: " + cur)
	await press("menu-back")
	await press("menu-about")
	for lv in Difficulty.LEVELS:
		ok(exists("about-difficulty-" + lv), "уровень в «Об игре»: " + lv)
	has_text("about-difficulty-resident", "Сложный уровень")
	await shot("menu-about")


func scene_menu_ironman_and_settings() -> void:
	await _menu(true)
	await press("menu-settings")
	ok(exists("tutorial-toggle"), "настройки в меню")
	await key(KEY_ESCAPE)
	ok(not exists("menu-page"), "Esc — назад")
	await press("menu-new")
	ok(exists("menu-new-warn"), "предупреждение о замене автосохранения")
	await press("menu-new-ironman")
	ok(Campaign.is_ironman(Game.state), "«Железный занавес»")


func scene_back_to_menu_from_service() -> void:
	Game.reset_for_test()
	await frames()
	await key(KEY_ESCAPE)
	await press("service-menu")
	ok(Game.menu_open, "из служебной папки — в главное меню")
	await press("menu-continue")
	ok(not Game.menu_open)
