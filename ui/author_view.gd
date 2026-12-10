class_name AuthorView
## Окно правки текста (режим правки текстов): откуда текст, поле правки, заметка для
## разработчика, кнопки «Сохранить», «Вернуть исходный», «Закрыть». Значок режима на экране.

const W := 860.0


static func badge() -> Control:
	var p := Style.panel(Color(Style.STAMP_RED, 0.9), 8)
	p.name = "author-badge"
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(Style.label(T.t("author.badge", {"n": AuthorMode.edits.size(), "key": "Ctrl"}), Style.form(true), 13, Style.PAPER_LIGHT, false))
	p.position = Vector2(1600 - 330, 4)
	return p


static func editor() -> Control:
	var e: Dictionary = Game.author_edit
	var root := Control.new()
	root.name = "author-editor"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)
	var p := Style.panel(Style.PAPER_LIGHT, 28, Style.STAMP_RED, 2)
	var v := Style.vbox(10)
	v.custom_minimum_size.x = W
	v.add_child(Style.label(T.t("author.title").to_upper(), Style.form(true), 22, Style.STAMP_RED, false))
	var cands: Array = e.get("candidates", [])
	if cands.is_empty():
		v.add_child(Style.para(T.t("author.notFound", {"text": String(e.get("shown", "")).substr(0, 160)}), W, Style.mono(), 14, Style.INK))
	else:
		if cands.size() > 1:
			v.add_child(Style.label(T.t("author.pick"), Style.form(true), 14, Style.INK))
			var flow := HFlowContainer.new()
			flow.add_theme_constant_override("h_separation", 6)
			flow.add_theme_constant_override("v_separation", 6)
			for i in cands.size():
				var on: bool = i == int(e.get("idx", 0))
				var cb := Style.button(AuthorMode.describe(cands[i]), "author-cand-%d" % i, Style.PAPER if on else Style.INK, Style.INK if on else Color(0, 0, 0, 0), Color(Style.INK, 0.4), 12)
				cb.pressed.connect(Game.author_pick.bind(i))
				flow.add_child(cb)
			flow.custom_minimum_size.x = W
			v.add_child(flow)
		var src: String = cands[int(e.get("idx", 0))]
		var where := Style.label(AuthorMode.describe(src), Style.mono(), 13, Color(Style.INK, 0.7))
		where.name = "author-source"
		v.add_child(where)
		var te := TextEdit.new()
		te.name = "author-text"
		te.text = Game.author_draft
		te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		te.custom_minimum_size = Vector2(W, 230)
		te.add_theme_font_override("font", Style.serif())
		te.add_theme_font_size_override("font_size", Style.fs(17))
		te.text_changed.connect(func(): Game.author_draft = te.text)
		v.add_child(te)
		v.add_child(Style.label(T.t("author.note"), Style.form(true), 14, Style.INK))
		var ne := TextEdit.new()
		ne.name = "author-note"
		ne.text = Game.author_note
		ne.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		ne.custom_minimum_size = Vector2(W, 70)
		ne.add_theme_font_size_override("font_size", Style.fs(14))
		ne.text_changed.connect(func(): Game.author_note = ne.text)
		v.add_child(ne)
		var chunks := AuthorMode.missing_chunks(src, Game.author_draft, Game.content)
		if not chunks.is_empty():
			var cw := Style.para(T.t("author.chunks", {"list": "»; «".join(chunks)}), W, Style.mono(), 13, Style.STAMP_RED)
			cw.name = "author-chunks"
			v.add_child(cw)
		var miss := AuthorMode.missing_placeholders(src, Game.author_draft)
		if not miss.is_empty():
			var w := Style.para(T.t("author.placeholders", {"list": ", ".join(miss)}), W, Style.mono(), 13, Style.STAMP_RED)
			w.name = "author-warning"
			v.add_child(w)
		if AuthorMode.edits.has(src) and AuthorMode.edits[src].has("text"):
			v.add_child(Style.para(T.t("author.orig", {"text": AuthorMode.original(src)}), W, Style.mono(), 12, Color(Style.INK, 0.6)))
	var row := Style.hbox(10)
	if not cands.is_empty():
		var save := Style.paper_button(T.t("author.save"), "author-save")
		save.pressed.connect(Game.author_save)
		row.add_child(save)
		var src2: String = cands[int(e.get("idx", 0))]
		if AuthorMode.edits.has(src2):
			var rv := Style.paper_button(T.t("author.revert"), "author-revert")
			rv.pressed.connect(Game.author_revert)
			row.add_child(rv)
	var close := Style.paper_button("%s  [Esc]" % T.t("author.close"), "author-close")
	close.pressed.connect(Game.author_close)
	row.add_child(close)
	v.add_child(row)
	p.add_child(v)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.position = Vector2((1600 - (W + 76)) / 2, 50)
	sc.size = Vector2(W + 76, 800)
	sc.add_child(p)
	root.add_child(sc)
	return root
