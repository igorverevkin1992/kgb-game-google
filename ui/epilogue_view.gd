class_name EpilogueView
## Документальный эпилог после финала операции: хроника дела Эймса по листам — как офицер
## линии КР вашингтонской резидентуры привёл к одному из крупнейших успехов советской разведки
## и чем это обернулось. Тексты — в content/archive (раздел «epilogue»); те же листы потом
## лежат в «Архиве 1985».

const W := 980.0


static func build() -> Control:
	var pages := Archive.epilogue(Game.state, Game.content)
	var root := Control.new()
	root.name = "epilogue-overlay"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.015, 0.01, 0.88)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)
	if pages.is_empty():
		return root
	var i := clampi(Game.epilogue_page, 0, pages.size() - 1)
	var e: Dictionary = pages[i]
	var p := Style.panel(Color("#ece4cc"), 40)
	p.name = "epilogue"
	p.set_meta("page", i)
	p.set_meta("entry", e.id)
	p.position = Vector2((1600 - W) / 2, 56)
	p.size = Vector2(W, 788)
	var psb := p.get_theme_stylebox("panel") as StyleBoxFlat
	psb.shadow_color = Color(0, 0, 0, 0.65)
	psb.shadow_size = 18
	Style.paper(p, "form")
	var v := Style.vbox(14)
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var head := Style.hbox(16)
	var kicker := Style.label(T.t("epilogue.kicker").to_upper(), Style.form(true), 15, Color(Style.INK, 0.65))
	kicker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(kicker)
	head.add_child(Style.stamp(T.t("archive.status." + e.status), ArchiveView.STATUS_COLOR[e.status], 14, -3))
	v.add_child(head)
	v.add_child(Style.para(T.loc(e.title), W - 80, Style.serif(true), 28, Style.INK))
	v.add_child(Style.hline(Color(Style.INK, 0.35)))
	# Прокручивается только текст листа — шапка и кнопки навигации всегда закреплены.
	var sc := ScrollContainer.new()
	sc.name = "epilogue-scroll"
	sc.set_meta("scroll_key", "epilogue-%d" % i)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var body := Style.para(T.loc(e.text), W - 96, Style.serif(), 20, Style.INK)
	body.name = "epilogue-text"
	body.add_theme_constant_override("line_spacing", 7)
	sc.add_child(body)
	v.add_child(sc)
	v.add_child(Style.hline(Color(Style.INK, 0.25)))
	var foot := Style.hbox(12)
	var count := Style.label(T.t("epilogue.page", {"n": i + 1, "of": pages.size()}), Style.mono(), 13, Color(Style.INK, 0.65))
	foot.add_child(count)
	var dots := PageDots.new(i, pages.size())
	dots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(dots)
	if i > 0:
		var prev := Style.paper_button(T.t("epilogue.prev"), "epilogue-prev")
		prev.pressed.connect(Game.set_epilogue_page.bind(i - 1))
		foot.add_child(prev)
	if i < pages.size() - 1:
		var nxt := Style.paper_button(T.t("epilogue.next"), "epilogue-next")
		nxt.pressed.connect(Game.set_epilogue_page.bind(i + 1))
		foot.add_child(nxt)
	else:
		var arc := Style.paper_button(T.t("epilogue.toArchive"), "epilogue-archive")
		arc.pressed.connect(func():
			Game.open_archive("arc_epilogue_fiction", true))
		foot.add_child(arc)
	var close := Style.paper_button(T.t("epilogue.close") + " [Esc]", "epilogue-close")
	close.pressed.connect(Game.set_epilogue_page.bind(-1))
	foot.add_child(close)
	v.add_child(foot)
	p.add_child(v)
	root.add_child(p)
	return root


class PageDots extends Control:
	var current := 0
	var total := 0
	func _init(p_cur: int, p_tot: int) -> void:
		current = p_cur
		total = p_tot
		custom_minimum_size = Vector2(mini(total, 16) * 12, 16)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		if total <= 1:
			return
		var n := mini(total, 20)
		var step := minf(12.0, (size.x - 10.0) / maxf(1.0, float(n)))
		for k in n:
			var c := Vector2(8.0 + k * step, size.y / 2.0)
			if k == current:
				draw_circle(c, 4.0, Style.STAMP_RED)
			else:
				draw_circle(c, 2.5, Color(Style.INK, 0.35))
