class_name MainMenu
## Главное меню при запуске: «Продолжить», «Новая игра», «Загрузить игру», «Настройки»,
## «Об игре», «Выйти». Фон — затемнённый кабинет резидента. Справа — бумага с открытым пунктом
## (новая игра, загрузка, настройки, об игре). Esc в пункте — назад, в меню — ничего.

const LEFT_X := 120.0
const PAPER_X := 640.0
const PAPER_W := 840.0


static var _shade_tex: GradientTexture2D = null


static func build() -> Control:
	var root := Control.new()
	root.name = "main-menu"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	# Под меню — кабинет: на фотокадре стол виден в полумраке, слева тень под пункты меню.
	dim.color = Color(0.03, 0.025, 0.02, 0.93)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)
	var photo := DeskView.photo_texture()
	if photo != null:
		# Чистый кадр кабинета без ярлыков и календаря, в полумраке.
		dim.color.a = 1.0
		var bg := TextureRect.new()
		bg.texture = photo
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_SCALE
		bg.size = Vector2(1600, 900)
		bg.modulate = Color(0.34, 0.32, 0.3)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(bg)
		if _shade_tex == null:
			var g := Gradient.new()
			g.set_color(0, Color(0.02, 0.015, 0.01, 0.85))
			g.set_color(1, Color(0.02, 0.015, 0.01, 0.0))
			_shade_tex = GradientTexture2D.new()
			_shade_tex.gradient = g
			_shade_tex.fill_from = Vector2(0.1, 0.5)
			_shade_tex.fill_to = Vector2(0.75, 0.5)
		var shade := TextureRect.new()
		shade.texture = _shade_tex
		shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		shade.stretch_mode = TextureRect.STRETCH_SCALE
		shade.size = Vector2(1600, 900)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(shade)

	# Заголовок и пункты меню слева.
	var v := Style.vbox(10)
	v.position = Vector2(LEFT_X, 110)
	v.custom_minimum_size.x = 420
	v.add_child(Style.label(T.t("menu.kicker").to_upper(), Style.mono(), 15, Style.THREAD_RED, false))
	v.add_child(Style.label(T.t("game.title").to_upper(), Style.form(true), 64, Style.PAPER_LIGHT, false))
	v.add_child(Style.label(T.t("game.subtitle") + " · 1984–1986", Style.serif(false, true), 20, Color(Style.PAPER, 0.75), false))
	if Game.demo_build:
		v.add_child(Style.label(T.t("calendar.demo").to_upper(), Style.form(true), 16, Style.STAMP_RED, false))
	var gap := Control.new()
	gap.custom_minimum_size.y = 36
	v.add_child(gap)
	var info := Game.slot_info(Saves.AUTOSAVE)
	var ending = Game.state.get("ending")
	var can_continue: bool = Game.has_save() and (ending == null or (ending == Campaign.DEMO_END and not Game.demo_build) or Endings.is_final(ending))
	if can_continue:
		v.add_child(_item("continue", T.t("menu.continue"), Game.menu_continue))
		if not info.is_empty():
			# Перенос по ширине колонки меню: длинная строка уходила под лист открытого пункта.
			var sub := Style.para(Overlays._slot_label(info), 420, Style.mono(), 13, Color(Style.PAPER, 0.6))
			sub.name = "menu-continue-info"
			v.add_child(sub)
	if Game.save_notice != "":
		var sn := Style.para(Game.save_notice, 420, Style.mono(), 14, Color("#e2b26f"))
		sn.name = "menu-save-notice"
		v.add_child(sn)
	v.add_child(_item("new", T.t("menu.new"), Game.set_menu_page.bind("new")))
	v.add_child(_item("load", T.t("menu.load"), Game.set_menu_page.bind("load")))
	v.add_child(_item("settings", T.t("menu.settings"), Game.set_menu_page.bind("settings")))
	v.add_child(_item("about", T.t("menu.about"), Game.set_menu_page.bind("about")))
	if not OS.has_feature("web"):
		v.add_child(_item("quit", T.t("menu.quit"), Game.quit_game))
	root.add_child(v)
	var ver := Style.label(T.t("menu.version", {"v": ProjectSettings.get_setting("application/config/version", "")}), Style.mono(), 12, Color(Style.PAPER, 0.4), false)
	ver.position = Vector2(LEFT_X, 860)
	root.add_child(ver)

	if Game.menu_page != "":
		root.add_child(_page(Game.menu_page))
	return root


## Пункт меню: крупная надпись, при наведении — красная черта слева.
static func _item(id: String, text: String, action: Callable) -> Button:
	var b := Style.button(text, "menu-" + id, Style.PAPER_LIGHT, Color(0, 0, 0, 0), Color(0, 0, 0, 0), 26)
	b.add_theme_font_size_override("font_size", 26)
	var on: bool = Game.menu_page == id
	var sb := Style.box(Color(Style.PAPER, 0.1) if on else Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 10)
	sb.border_width_left = 4
	sb.border_color = Style.STAMP_RED if on else Color(0, 0, 0, 0)
	b.add_theme_stylebox_override("normal", sb)
	var hov := sb.duplicate()
	hov.border_color = Style.STAMP_RED
	hov.bg_color = Color(Style.PAPER, 0.08)
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("pressed", hov)
	b.add_theme_font_override("font", Style.form(true))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(420, 0)
	# Заголовок шире колонки: без этого пункт растягивается на ширину заголовка и подсветка уходит под бумагу.
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(action)
	return b


static func _page(page: String) -> Control:
	var sb := Style.box(Style.PAPER, Color(0, 0, 0, 0), 0, 0, 40)
	sb.content_margin_left = 48
	sb.content_margin_right = 48
	sb.shadow_color = Color(0, 0, 0, 0.6)
	sb.shadow_size = 24
	var p := PanelContainer.new()
	p.name = "menu-page"
	p.add_theme_stylebox_override("panel", sb)
	Style.paper(p, "form")
	var v := Style.vbox(10)
	v.custom_minimum_size.x = PAPER_W - 96
	Overlays._title(v, T.t("menu.page." + page), T.t("menu.stamp"))
	match page:
		"new":
			_new_page(v)
		"load":
			_load_page(v)
		"settings":
			Overlays._settings_tab(v)
		"about":
			v.add_child(Style.para(T.t("menu.aboutText", {"key": "[F8]"}), PAPER_W - 96, Style.serif(), 17, Style.INK))
			# Уровни сложности: что меняется (выбирается при новой игре, в кампании не меняется).
			v.add_child(Overlays._h3(T.t("menu.aboutDifficulty")))
			for lv in Difficulty.LEVELS:
				var line := "%s. %s" % [T.t("difficulty.%s.name" % lv), T.t("difficulty.%s.text" % lv)]
				var pl := Style.para(line, PAPER_W - 96, Style.serif(), 16, Style.INK)
				pl.name = "about-difficulty-" + lv
				v.add_child(pl)
	var back := Style.paper_button("%s  [Esc]" % T.t("menu.back"), "menu-back")
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.pressed.connect(Game.set_menu_page.bind(""))
	v.add_child(back)
	p.add_child(v)
	# Длинный пункт (настройки, загрузка) прокручивается.
	var sc := ScrollContainer.new()
	sc.name = "menu-page-scroll"
	sc.set_meta("scroll_key", "menu-page-" + page)
	sc.position = Vector2(PAPER_X, 60)
	sc.size = Vector2(PAPER_W + 16, 780)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.add_child(p)
	return sc


static func _new_page(v: VBoxContainer) -> void:
	v.add_child(Style.para(T.t("menu.newText"), PAPER_W - 96, Style.serif(), 17, Style.INK))
	if Game.has_save():
		var warn := Style.para(T.t("menu.newWarn"), PAPER_W - 96, Style.mono(), 14, Style.STAMP_RED)
		warn.name = "menu-new-warn"
		v.add_child(warn)
	v.add_child(Overlays.difficulty_picker(PAPER_W - 96))
	var normal := Style.paper_button(T.t("menu.newNormal"), "menu-new-normal")
	normal.pressed.connect(Game.menu_new_game.bind(false))
	v.add_child(normal)
	v.add_child(Style.para(T.t("menu.newNormalHint"), PAPER_W - 96, Style.mono(), 13, Color(Style.INK, 0.7)))
	var iron := Style.paper_button(T.t("menu.newIronman"), "menu-new-ironman")
	iron.pressed.connect(Game.menu_new_game.bind(true))
	v.add_child(iron)
	v.add_child(Style.para(T.t("saves.ironmanHint"), PAPER_W - 96, Style.mono(), 13, Color(Style.INK, 0.7)))


static func _load_page(v: VBoxContainer) -> void:
	var st = Game.storage
	var any := false
	v.add_child(Overlays._h3(T.t("saves.manual")))
	var qs := Game.slot_info(Game.QUICKSAVE)
	if not qs.is_empty():
		any = true
		v.add_child(_load_row(Game.QUICKSAVE, "[F5]   %s" % Overlays._slot_label(qs)))
	for i in Saves.MANUAL_SLOTS.size():
		var slot: String = Saves.MANUAL_SLOTS[i]
		var info := Game.slot_info(slot)
		if info.is_empty():
			continue
		any = true
		v.add_child(_load_row(slot, "%s   %s" % [T.t("saves.slot", {"n": i + 1}), Overlays._slot_label(info)]))
	var list := Saves.list_checkpoints(st)
	list.reverse()
	var cps: Array = list.filter(func(x): return not Game.slot_info(x).is_empty())
	v.add_child(Overlays._h3(T.t("saves.checkpoints")))
	for slot in cps:
		any = true
		v.add_child(_load_row(slot, Overlays._slot_label(Game.slot_info(slot))))
	if not any:
		v.add_child(Style.label(T.t("menu.noSaves"), Style.mono(), 14, Style.INK))
	if Game.menu_error != "":
		v.add_child(Style.para(Game.menu_error, PAPER_W - 96, Style.mono(), 14, Style.STAMP_RED))


static func _load_row(slot: String, text: String) -> Control:
	var row := Style.hbox(12)
	var l := Style.para(text, PAPER_W - 230, Style.mono(), 14, Style.INK)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var b := Style.paper_button(T.t("saves.load"), "menu-load-" + slot)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(Game.menu_load.bind(slot))
	row.add_child(b)
	return row
