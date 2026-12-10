class_name ModuleView
## Открытый модуль: предмет «приближен» и занимает стол, по нижнему краю — кромка стола с
## остальными предметами (переход одним кликом или клавишей 1–7), Esc — к столу. Без меню.

const FRAME := Rect2(32, 24, 1536, 756)
const MINI := {"map": "map", "mice": "corkboard_mini", "cipher": "fialka", "finance": "ledger", "dialog": "recorder", "counterintel": "console", "inbox": "inbox_full", "archive": "archive", "evidence": "safe_mini"}
const BG := {
	"map": Color("#3b2d20"), "mice": Color("#4a3421"), "cipher": Color("#1d1e1b"), "finance": Color("#8a6a3b"),
	"dialog": Color("#454b38"), "counterintel": Color("#3b3f35"), "inbox": Color("#2a2119"), "archive": Color("#2f2a22"),
	"evidence": Color("#33362f"),
}


static func build(view: String) -> Control:
	var root := Control.new()
	root.name = "module-view"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(Style.rect(Color(0.03, 0.02, 0.016, 0.78), Rect2(0, 0, 1600, 900)))
	# Перехватываем клики, чтобы они не проваливались на стол под рамкой.
	var blocker := Control.new()
	blocker.set_anchors_preset(Control.PRESET_FULL_RECT)
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(blocker)

	var frame := Panel.new()
	frame.name = "module-panel-" + view
	frame.position = FRAME.position
	frame.size = FRAME.size
	frame.clip_contents = true
	var sb := Style.box(BG[view])
	sb.shadow_color = Color(0, 0, 0, 0.7)
	sb.shadow_size = 30
	frame.add_theme_stylebox_override("panel", sb)
	# Фотофон модуля (этап 2 реализма): assets/art/module_<модуль>.webp — крупный план предмета.
	var photo := photo_texture(view)
	if photo != null:
		var bg := TextureRect.new()
		bg.name = "module-photo"
		bg.texture = photo
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		bg.size = FRAME.size
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# Фото чуть притушено, а сверху — тень под заголовок: светлые надписи модуля читаются.
		# Светлые фоны (крышка магнитофона, ящик картотеки) притушены сильнее: мелкие подсказки
		# модуля написаны бледным шрифтом.
		var dim: float = {"dialog": 0.5, "counterintel": 0.6}.get(view, 0.78)
		bg.modulate = Color(dim, dim * 0.97, dim * 0.92)
		frame.add_child(bg)
		frame.add_child(Style.gradient(Color(0, 0, 0, 0.72), Color(0, 0, 0, 0.0), Rect2(0, 0, FRAME.size.x, 150)))
	frame.add_child(_content(view))
	if Game.last_error != "":
		var err := Style.panel(Color("#4a1814", 0.95), 8, Color("#f2b994", 0.75), 1)
		err.name = "module-error"
		err.position = Vector2(28, 58)
		var eh := Style.hbox(12)
		eh.add_child(Style.para(Game.last_error, FRAME.size.x - 180, Style.mono(), 14, Color("#f5d0c5")))
		var close_err := Style.button(T.t("board.close"), "module-error-close", Color("#f5d0c5"), Color(0, 0, 0, 0.25), Color("#f2b994", 0.55), 13)
		close_err.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		close_err.pressed.connect(func():
			Game.last_error = ""
			Game.changed.emit())
		eh.add_child(close_err)
		err.add_child(eh)
		frame.add_child(err)
	root.add_child(frame)
	root.add_child(_edge(view))
	return root


## Фотофон модуля или null — тогда рамка однотонная, как раньше.
static func photo_texture(view: String) -> Texture2D:
	for ext in ["webp", "png", "jpg"]:
		var path := "res://assets/art/module_%s.%s" % [view, ext]
		if ResourceLoader.exists(path):
			return Style.tex(path)
	return null


static func _content(view: String) -> Control:
	match view:
		"map":
			return MapModule.build()
		"mice":
			return BoardView.build()
		"inbox":
			return InboxView.build()
		"cipher":
			return CipherView.build()
		"finance":
			return FinanceView.build()
		"dialog":
			return DialogView.build()
		"archive":
			return ArchiveView.build()
		"evidence":
			return EvidenceView.build()
		_:
			return CounterintelView.build()


## Заголовок модуля: название слева, контекст недели/дня, подпись, «Справка [Tab]» и «Памятка» справа.
static func header(title: String, note: String) -> Control:
	var h := Style.hbox(14)
	h.position = Vector2(28, 16)
	h.size = Vector2(FRAME.size.x - 56, 40)
	h.add_child(Style.label(title.to_upper(), Style.form(true), 28, Style.PAPER_LIGHT, false))
	var s: Dictionary = Game.state
	if not s.is_empty():
		var chip := Style.panel(Color(0, 0, 0, 0.28), 4, Color(Style.PAPER, 0.28), 1)
		chip.name = "module-date"
		chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		chip.add_child(Style.label("%s · %s" % [T.t("calendar.week", {"week": s.week}), T.t("phase." + s.phase)], Style.form(), 14, Color(Style.PAPER, 0.85), false))
		h.add_child(chip)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(spacer)
	var n := Style.label(note, Style.form(), 15, Color(Style.PAPER, 0.78), false)
	n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(n)
	var ab := Style.button("%s [Tab]" % T.t("analyst.open").split(" ")[0], "module-analyst", Style.PAPER, Color(0, 0, 0, 0.25), Color(Style.PAPER, 0.45), 13)
	ab.tooltip_text = T.t("analyst.open") + " [Tab]"
	ab.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ab.pressed.connect(Game.toggle_analyst)
	h.add_child(ab)
	# «Памятка» — как работать с модулем (та же карточка, что при первом открытии).
	if not Tutorial.help_for(Game.content, Game.view).is_empty():
		var hb := Style.button(T.t("help.button"), "help-button", Style.PAPER, Color(0, 0, 0, 0.25), Color(Style.PAPER, 0.5), 13)
		hb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.pressed.connect(Game.show_help.bind(Game.view))
		h.add_child(hb)
	return h


static func _edge(current: String) -> Control:
	var edge := Control.new()
	edge.name = "desk-edge"
	edge.position = Vector2(0, 796)
	edge.size = Vector2(1600, 104)
	edge.add_child(Style.gradient(Color("#4a3624"), Style.VENEER_DARK, Rect2(Vector2.ZERO, edge.size)))
	edge.add_child(Style.rect(Color("#6b4f35"), Rect2(0, 0, 1600, 4)))
	var row := Style.hbox(6)
	row.position = Vector2(32, 10)
	row.size = Vector2(1536, 82)
	var back := Style.button("%s\n[Esc]" % T.t("desk.back"), "module-close", Style.PAPER, Color(0, 0, 0, 0.2), Color(Style.PAPER, 0.4), 13)
	back.add_theme_font_size_override("font_size", 14)
	back.custom_minimum_size = Vector2(146, 82)
	back.pressed.connect(Game.close)
	row.add_child(back)
	for v in Modules.ORDER:
		var unlocked := Game.is_unlocked(v)
		var b := Button.new()
		b.name = "edge-" + v
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if unlocked else Control.CURSOR_ARROW
		b.disabled = not unlocked
		b.clip_contents = true
		if not unlocked:
			b.tooltip_text = T.t("desk.locked", {"phase": Fmt.op_phase_in(Modules.unlock_act(v))})
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 82)
		var cur: bool = v == current
		b.add_theme_stylebox_override("normal", Style.box(Color(Style.PAPER, 0.14) if cur else Color(0, 0, 0, 0), Style.STAMP_RED if cur else Color(0, 0, 0, 0), 0, 4, 4))
		if cur:
			(b.get_theme_stylebox("normal") as StyleBoxFlat).border_width_bottom = 3
		b.add_theme_stylebox_override("hover", Style.box(Color(1, 1, 1, 0.08), Color(0, 0, 0, 0), 0, 4, 4))
		b.add_theme_stylebox_override("pressed", Style.box(Color(1, 1, 1, 0.12), Color(0, 0, 0, 0), 0, 4, 4))
		b.add_theme_stylebox_override("disabled", Style.box(Color(0, 0, 0, 0)))
		b.set_meta("current", cur)
		b.pressed.connect(Game.open.bind(v))
		var h := Style.hbox(5)
		h.position = Vector2(4, 18)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tex := Style.art(MINI[v], Rect2(0, 0, 38, 38))
		tex.custom_minimum_size = Vector2(38, 38)
		h.add_child(tex)
		var name_key: String = "inbox.name" if v == "inbox" else "module.%s.name" % v
		var lbl := Style.label(T.t(name_key), Style.form(), 14, Style.PAPER, false)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.custom_minimum_size.x = 96
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(lbl)
		b.add_child(h)
		if unlocked:
			# Клавиша [1]–[9] закреплена в верхнем правом углу — не обрезается при 130%.
			var hk := Style.label("[%d]" % Modules.hotkey(v), Style.mono(), 13, Color(Style.PAPER, 0.7), false)
			hk.anchor_left = 1.0
			hk.anchor_right = 1.0
			hk.offset_left = -32
			hk.offset_right = -4
			hk.offset_top = 2
			hk.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			hk.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(hk)
			var badge := DeskView.badge_for(Game.state, Game.content, v)
			if not badge.is_empty():
				var bp := Style.panel(badge.color, 2)
				bp.name = "edge-badge-" + v
				bp.position = Vector2(4, 2)
				bp.mouse_filter = Control.MOUSE_FILTER_IGNORE
				bp.add_child(Style.label(badge.text, Style.form(true), 13, Style.PAPER_LIGHT, false))
				b.add_child(bp)
		b.modulate = Color(1, 1, 1, 1.0 if cur else (0.85 if unlocked else 0.28))
		row.add_child(b)
	edge.add_child(row)
	return edge
