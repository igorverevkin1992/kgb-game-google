class_name DocumentView
## Документ на столе. Визуальная дуальность (GDD, Блок 5): советские бумаги — серый бланк
## по ГОСТ, машинопись, гриф и штамп; американские — газетная вырезка; перехват — телетайпная лента.


static func build(cable: Dictionary) -> Control:
	var doc: Control
	match cable.kind:
		"press_clipping":
			doc = _clipping(cable)
		"intercept", "anonymous":
			doc = _intercept(cable)
		"letter":
			doc = _letter(cable)
		_:
			doc = _form(cable)
	var after := consequences(cable)
	var has_back := Game.inbox_back_id != ""
	if after == null and not has_back:
		return doc
	var col := Style.vbox(12)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	var top_bar := Style.hbox(10)
	top_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if has_back:
		var back := Style.button("« %s" % T.t("menu.back"), "doc-back-task", Style.PAPER, Color(0, 0, 0, 0.35), Color(Style.PAPER, 0.6), 13)
		back.pressed.connect(Game.select_document.bind(Game.inbox_back_id))
		top_bar.add_child(back)
	if after != null:
		var jump_txt := T.t("doc.resolution.title") if InboxView._awaits(cable, Game.state) else T.t("doc.after.title")
		var jump := Style.button(jump_txt + " »", "doc-jump-after", Style.PAPER_LIGHT, Color(Style.STAMP_RED, 0.72) if InboxView._awaits(cable, Game.state) else Color(0, 0, 0, 0.35), Color(Style.PAPER, 0.6), 13)
		jump.pressed.connect(func():
			var p: Node = col.get_parent()
			while p != null and not (p is ScrollContainer):
				p = p.get_parent()
			if p is ScrollContainer:
				var sc: ScrollContainer = p
				sc.scroll_vertical = int(sc.get_v_scroll_bar().max_value))
		top_bar.add_child(jump)
	if top_bar.get_child_count() > 0:
		col.add_child(top_bar)
	col.add_child(doc)
	if after != null:
		after.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		col.add_child(after)
	return col


## «Что следует из документа»: резолюция, обстановка, радиоконтроль, связанные решение,
## разговор, задание Центра и вещдок. null — у документа нет ничего, кроме текста и сведений.
static func consequences(cable: Dictionary) -> Control:
	var s: Dictionary = Game.state
	var c: Dictionary = Game.content
	var items := Paperwork.purpose(s, c, cable).filter(func(x): return not x.kind in ["clues", "reply"])
	if items.is_empty():
		return null
	var w := 640.0
	var box := Style.panel(Color(0, 0, 0, 0.55), 18, Color(Style.PAPER, 0.4), 1)
	box.name = "doc-consequences"
	var v := Style.vbox(8)
	v.custom_minimum_size.x = w
	v.add_child(Style.label(T.t("doc.after.title").to_upper(), Style.form(true), 16, Style.PAPER_LIGHT))
	var col := Style.PAPER
	for it in items:
		match it.kind:
			"resolution":
				v.add_child(resolution_block(cable, w))
			"situation":
				var sit: Dictionary = cable.situation
				var where: Array = []
				for d in sit.get("districts", []):
					where.append(T.loc(c.map.districts[d]))
				var scope := ", ".join(where) if not where.is_empty() else T.t("sdr.situation.everywhere")
				if String(sit.get("time", "")) != "":
					scope += ", " + T.t("sdr.time." + sit.time)
				var n := int(sit.sog_heat)
				var key := "doc.after.situation" if it.active else "doc.after.situationOver"
				var l := Style.para(T.t(key, {"note": T.loc(sit.note), "heat": Fmt.signed(n), "scope": scope, "until": it.until}),
					w, Style.mono(), 14, Color("#f2b994") if n > 0 else Color("#b9d99a"))
				l.name = "after-situation"
				v.add_child(l)
				if it.active:
					var mb := Style.button(T.t("sdr.backToMap"), "after-map", Style.PAPER, Color(0, 0, 0, 0.25), Color(Style.PAPER, 0.6), 13)
					mb.pressed.connect(Game.open.bind("map"))
					v.add_child(mb)
			"radio_on", "radio_off", "teaches":
				v.add_child(Style.para(T.t("doc.after." + it.kind), w, Style.mono(), 14, col))
			"evidence":
				v.add_child(Style.para(T.t("doc.after.evidence"), w, Style.mono(), 14, col))
				var ev_id := ""
				for ev in Evidence.arrived(s, c):
					if str(ev.get("cable_id", "")) == cable.cable_id:
						ev_id = ev.item_id
						break
				var eb := Style.button(T.t("module.evidence.name"), "after-evidence", Style.PAPER, Color(0, 0, 0, 0.25), Color(Style.PAPER, 0.6), 13)
				eb.pressed.connect(func():
					if ev_id != "":
						Game.open_evidence(ev_id)
					else:
						Game.open("evidence"))
				v.add_child(eb)
			"decision":
				var dt := T.loc(it.decision.title)
				if it.done:
					v.add_child(Style.para(T.t("doc.after.decisionDone", {"title": dt}), w, Style.mono(), 14, col))
				elif it.arrived:
					v.add_child(Style.para(T.t("doc.after.decision", {"title": dt}), w, Style.mono(), 14, Color("#f2b994")))
					var b := Style.button(T.t("doc.after.open"), "after-decision-" + it.decision.decision_id, Style.PAPER, Color(0, 0, 0, 0.25), Color(Style.PAPER, 0.6), 13)
					b.pressed.connect(Game.select_document.bind(it.decision.decision_id))
					v.add_child(b)
				else:
					v.add_child(Style.para(T.t("doc.after.decisionLater"), w, Style.mono(), 14, col))
			"dialog":
				var title := T.loc(it.dialog.title)
				if it.done:
					v.add_child(Style.para(T.t("doc.after.dialogDone", {"title": title}), w, Style.mono(), 14, col))
				else:
					v.add_child(Style.para(T.t("doc.after.dialog", {"title": title}), w, Style.mono(), 14, Color("#f2b994")))
					var db := Style.button(T.t("doc.after.openDialog"), "after-dialog-" + it.dialog.dialog_id, Style.PAPER, Color(0, 0, 0, 0.25), Color(Style.PAPER, 0.6), 13)
					db.pressed.connect(Game.open_dialog_list)
					v.add_child(db)
			"task":
				var tt := T.loc(it.task.title)
				if it.arrived:
					v.add_child(Style.para(T.t("doc.after.task", {"title": tt}), w, Style.mono(), 14, col))
					var tb := Style.button(T.t("doc.after.open"), "after-task-" + it.task.task_id, Style.PAPER, Color(0, 0, 0, 0.25), Color(Style.PAPER, 0.6), 13)
					tb.pressed.connect(Game.select_document.bind(it.task.task_id))
					v.add_child(tb)
				else:
					v.add_child(Style.para(T.t("doc.after.taskLater"), w, Style.mono(), 14, col))
	box.add_child(v)
	return box


## Резолюция заместителя резидента: варианты с исходом и последствиями или наложенная резолюция.
static func resolution_block(cable: Dictionary, w: float) -> Control:
	var s: Dictionary = Game.state
	var v := Style.vbox(8)
	v.name = "resolution"
	var done: String = s.get("resolutions", {}).get(cable.cable_id, "")
	if done == "":
		v.add_child(Style.label(T.t("doc.resolution.title"), Style.form(true), 15, Color("#f2b994")))
		var due := Paperwork.due_week(s, cable)
		if due > 0:
			var sil = cable.resolution.get("silence")
			var what := T.loc(sil.outcome) + " " + DecisionView.effects_text(sil.effects) if sil != null else ""
			v.add_child(Style.para(T.t("doc.resolution.due", {"week": due, "what": what}), w, Style.mono(), 13, Style.PAPER))
		for o in cable.resolution.options:
			var b := Style.button(T.loc(o.label), "resolve-" + o.option_id, Style.PAPER, Color(0, 0, 0, 0.3), Color(Style.PAPER, 0.6), 15)
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b.custom_minimum_size.x = w
			b.pressed.connect(Game.dispatch.bind({"type": "resolve_document", "cable_id": cable.cable_id, "option_id": o.option_id}))
			var cost := Campaign.cost_error(s, Game.content, int(o.effects.get("fund_usd", 0)))
			b.disabled = cost != ""
			v.add_child(b)
			v.add_child(Style.para("%s %s" % [T.loc(o.outcome), DecisionView.effects_text(o.effects)], w, Style.mono(), 13, Color(Style.PAPER, 0.9)))
			if cost != "":
				v.add_child(Style.para(cost, w, Style.mono(), 13, Color("#e2a27f")))
	elif done == Paperwork.SILENCE:
		var sil = cable.resolution.get("silence")
		var l := Style.para(T.t("doc.resolution.silence", {"what": T.loc(sil.outcome) if sil != null else ""}), w, Style.mono(), 14, Color("#f2b994"))
		l.name = "resolution-done"
		v.add_child(l)
	else:
		var o := Paperwork.option(cable, done)
		var l := Style.para(T.t("doc.resolution.done", {"label": T.loc(o.label), "outcome": T.loc(o.outcome)}), w, Style.serif(false, true), 15, Color("#f0d9a0"))
		l.name = "resolution-done"
		v.add_child(l)
	return v


static func _wrap(p: PanelContainer, cable: Dictionary) -> PanelContainer:
	# Фактура бумаги под текстом: крапинки и волокна (только когда нет фотофактуры).
	var has_photo := p.material is ShaderMaterial and float((p.material as ShaderMaterial).get_shader_parameter("photo_amount")) >= 1.0
	if not has_photo:
		var grain := PaperGrain.new(hash(cable.cable_id))
		p.add_child(grain)
		p.move_child(grain, 0)
	p.name = "document"
	p.set_meta("kind", cable.kind)
	return p


## Текст документа с подсвеченными фрагментами-уликами (Orwell): клик снимает улику на доску.
## Снятые фрагменты остаются подчёркнутыми.
static func body(cable: Dictionary, width: float, font: Font, size: int, color: Color, upper := false, indent := "") -> RichTextLabel:
	var text: String = T.loc(cable.body)
	var marks: Array = []
	for clue in Game.content.clues:
		if clue.source.channel == "document" and clue.source.from == cable.cable_id and clue.has("chunk"):
			var chunk := T.nbsp(String(clue.chunk))
			var at := text.find(chunk)
			if at >= 0:
				marks.append({"at": at, "len": chunk.length(), "id": clue.clue_id, "taken": Game.state.clues.has(clue.clue_id)})
	marks.sort_custom(func(a, b): return a.at < b.at)
	var out := indent
	var pos := 0
	for m in marks:
		out += _esc(text.substr(pos, m.at - pos), upper)
		var piece := _esc(text.substr(m.at, m.len), upper)
		if m.taken:
			out += "[u]%s[/u]" % piece
		else:
			out += "[url=%s][bgcolor=#e9c46a99]%s[/bgcolor][/url]" % [m.id, piece]
		pos = m.at + m.len
	out += _esc(text.substr(pos), upper)
	var r := RichTextLabel.new()
	r.name = "doc-body"
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.custom_minimum_size.x = width
	r.add_theme_font_override("normal_font", font)
	r.add_theme_font_size_override("normal_font_size", Style.fs(size))
	r.add_theme_color_override("default_color", color)
	r.add_theme_constant_override("line_separation", 8)
	r.meta_underlined = false
	r.text = out
	r.meta_clicked.connect(func(meta): Game.take_clue(str(meta)))
	return r


static func _esc(t: String, upper: bool) -> String:
	return (t.to_upper() if upper else t).replace("[", "[lb]")


## «Интуиция» (Roottrees): сколько улик в документе ещё не снято.
static func intuition(cable: Dictionary, width: float, color: Color) -> Label:
	var n := Campaign.untaken_chunks(Game.state, Game.content, cable.cable_id).size()
	var total: int = Game.content.clues.filter(func(c): return c.source.channel == "document" and c.source.from == cable.cable_id).size()
	var none := T.t("doc.intuitionNone") if Paperwork.is_info(Game.state, Game.content, cable) else T.t("doc.intuitionAfter")
	var text := T.t("doc.intuition", {"n": n}) if n > 0 else (T.t("doc.intuitionDone") if total > 0 else none)
	var l := Style.para(text, width, Style.form(), 14, color)
	l.name = "intuition"
	return l


static func _form(cable: Dictionary) -> Control:
	var w := 720.0
	var sb := Style.box(Style.PAPER, Color(0, 0, 0, 0), 0, 0, 0)
	sb.content_margin_left = 80
	sb.content_margin_right = 56
	sb.content_margin_top = 40
	sb.content_margin_bottom = 64
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 14
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", sb)
	Style.paper(p, "form")
	var v := Style.vbox(10)
	v.custom_minimum_size.x = w - 136
	var head := Style.hbox(18)
	head.alignment = BoxContainer.ALIGNMENT_END
	head.add_child(Style.label(T.t("doc.secret").to_upper(), Style.form(), 15, Style.STAMP_RED))
	head.add_child(Style.label(T.t("doc.copy").to_upper(), Style.form(), 15, Style.INK))
	v.add_child(head)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	var number := "№ %d/%d-КР" % [cable.week, String(cable.cable_id).length() * 7 + int(cable.week)]
	for row in [[T.t("doc.from"), T.loc(cable.sender)], [T.t("doc.number"), number], [T.t("doc.kind"), T.t("doc.kind." + cable.kind)]]:
		grid.add_child(Style.label(row[0], Style.form(), 15, Color(Style.INK, 0.65)))
		grid.add_child(Style.label(row[1], Style.form(), 15, Style.INK))
	v.add_child(grid)
	v.add_child(Style.hline(Color("#8a8578")))
	var subject := Style.para(T.loc(cable.subject), w - 136, Style.mono(), 18, Style.INK)
	subject.add_theme_constant_override("line_spacing", 4)
	v.add_child(subject)
	v.add_child(body(cable, w - 136, Style.mono(), 17, Style.INK, false, "      "))
	v.add_child(intuition(cable, w - 136, Color(Style.INK, 0.6)))
	var stamp_row := Style.hbox()
	stamp_row.alignment = BoxContainer.ALIGNMENT_END
	# «Учтено» — когда все сведения сняты и резолюция наложена; иначе — «К разбору» (красный).
	var pending := not Campaign.untaken_chunks(Game.state, Game.content, cable.cable_id).is_empty() or InboxView._awaits(cable, Game.state)
	var st := Style.stamp(T.t("doc.stampPending" if pending else "doc.stamp"), Color(0.6, 0.16, 0.12, 0.8) if pending else Color(0.18, 0.29, 0.55, 0.8), 15, -7)
	st.name = "doc-stamp"
	stamp_row.add_child(st)
	v.add_child(stamp_row)
	p.add_child(v)
	return _wrap(p, cable)


static func _clipping(cable: Dictionary) -> Control:
	var sb := Style.box(Style.NEWSPRINT, Color(0, 0, 0, 0), 0, 0, 34)
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 12
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", sb)
	Style.paper(p, "news")
	var v := Style.vbox(10)
	v.custom_minimum_size.x = 470
	var mast := Style.label(T.loc(cable.sender), Style.serif(false, true), 16, Style.INK)
	mast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(mast)
	v.add_child(Style.hline(Style.INK, 3))
	v.add_child(Style.para(T.loc(cable.subject), 470, Style.serif(true), 26, Style.INK))
	v.add_child(body(cable, 470, Style.serif(), 18, Style.INK))
	v.add_child(intuition(cable, 470, Color(Style.INK, 0.6)))
	p.add_child(v)
	p.rotation_degrees = -0.8
	return _wrap(p, cable)


## Письмо из дома: тетрадный лист в линейку, синяя шариковая ручка.
static func _letter(cable: Dictionary) -> Control:
	var sb := Style.box(Color("#f3ecd8"), Color(0, 0, 0, 0), 0, 0, 0)
	sb.content_margin_left = 64
	sb.content_margin_right = 48
	sb.content_margin_top = 36
	sb.content_margin_bottom = 44
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 12
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", sb)
	Style.paper(p, "notebook")
	var ink := Color("#2c3e66")
	var v := Style.vbox(12)
	v.custom_minimum_size.x = 560
	var head := Style.label(T.t("doc.letterFrom", {"from": T.loc(cable.sender), "date": Fmt.date(Campaign.week_date(Game.content, cable.act, cable.week))}), Style.serif(false, true), 14, Color(ink, 0.7))
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_child(head)
	v.add_child(body(cable, 560, Style.serif(false, true), 19, ink))
	# Линейки — под строками текста: шаг = высота строки шрифта плюс межстрочный интервал.
	var font := Style.serif(false, true)
	var line_h := font.get_height(Style.fs(19)) + 8
	var first := head.get_combined_minimum_size().y + 12 + font.get_ascent(Style.fs(19)) + font.get_descent(Style.fs(19)) + 2
	var lines := LinedPaper.new(first, line_h)
	p.add_child(lines)
	p.move_child(lines, 0)
	p.add_child(v)
	p.rotation_degrees = 0.6
	if cable.get("reply") == null:
		return _wrap(p, cable)
	# Ответ домой: под письмом — варианты с последствиями для «Отношений с семьёй».
	var col := Style.vbox(14)
	col.add_child(_wrap(p, cable))
	col.add_child(reply_block(cable))
	return col


## Блок ответа на письмо семьи: шкала отношений, срок, варианты или отправленный ответ.
static func reply_block(cable: Dictionary) -> Control:
	var s: Dictionary = Game.state
	var c: Dictionary = Game.content
	var box := Style.panel(Color(0, 0, 0, 0.22), 18, Color(Style.PAPER, 0.35), 1)
	box.name = "letter-reply"
	var v := Style.vbox(8)
	v.custom_minimum_size.x = 640
	var fam := int(s.get("family", Family.cfg(c).start))
	var head := Style.label(T.t("family.scale", {"n": fam}), Style.form(true), 16, Style.PAPER_LIGHT, false)
	head.name = "family-scale"
	head.set_meta("value", fam)
	v.add_child(head)
	var done: String = s.get("replies", {}).get(cable.cable_id, "")
	if done == "":
		v.add_child(Style.para(T.t("family.due", {"week": Family.due_week(Game.state, c, cable), "n": absi(int(Family.cfg(c).no_reply))}), 640, Style.mono(), 13, Color(Style.PAPER, 0.75)))
		for o in cable.reply.options:
			var fx := T.t("family.fx", {"d": Fmt.signed(int(o.family))})
			if int(o.get("centre_trust", 0)) != 0:
				fx += T.t("family.fxTrust", {"d": Fmt.signed(int(o.centre_trust))})
			var b := Style.button("%s — %s" % [T.loc(o.label), fx], "reply-" + o.option_id, Style.PAPER, Color(0, 0, 0, 0.25), Color(Style.PAPER, 0.5), 14)
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b.custom_minimum_size.x = 640
			b.pressed.connect(Game.dispatch.bind({"type": "reply_letter", "cable_id": cable.cable_id, "option_id": o.option_id}))
			v.add_child(b)
	else:
		var o := Family.option(cable, done)
		var text := T.t("family.sent", {"text": T.loc(o.label)}) if not o.is_empty() else T.t("family." + done)
		var sent := Style.para(text, 640, Style.serif(false, true), 15, Color("#f0d9a0"))
		sent.name = "letter-replied"
		v.add_child(sent)
	box.add_child(v)
	return box


## Линейки тетрадного листа и красное поле.
class LinedPaper extends Control:
	var first := 30.0
	var step := 30.0
	func _init(f: float, st: float) -> void:
		first = f
		step = st
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var y := first
		while y < size.y + 20:
			draw_line(Vector2(-40, y), Vector2(size.x + 30, y), Color(0.45, 0.6, 0.8, 0.35), 1)
			y += step
		draw_line(Vector2(-18, -36), Vector2(-18, size.y + 44), Color(0.8, 0.3, 0.3, 0.45), 1)


static func _intercept(cable: Dictionary) -> Control:
	var sb := Style.box(Color("#f1ecdc"), Color("#2a2119"), 0, 0, 30)
	sb.content_margin_left = 44
	sb.content_margin_right = 44
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 12
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", sb)
	Style.paper(p, "form")
	var v := Style.vbox(10)
	v.custom_minimum_size.x = 640
	v.add_child(Style.para("%s · %s" % [T.loc(cable.sender).to_upper(), T.loc(cable.subject).to_upper()], 640, Style.mono(), 14, Color(Style.INK, 0.7)))
	v.add_child(body(cable, 640, Style.mono(), 17, Style.INK, true))
	v.add_child(intuition(cable, 640, Color(Style.INK, 0.6)))
	p.add_child(v)
	return _wrap(p, cable)



## Фактура бумаги: редкие крапинки и короткие волокна, одинаковые от запуска к запуску.
class PaperGrain extends Control:
	var seed_value := 0
	func _init(sd: int) -> void:
		seed_value = sd
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var n := int(size.x * size.y / 900.0)
		for i in n:
			var p := Vector2(rng.randf() * size.x, rng.randf() * size.y)
			draw_circle(p, rng.randf_range(0.4, 1.1), Color(0.3, 0.25, 0.15, rng.randf_range(0.05, 0.16)))
		for i in n / 8:
			var p := Vector2(rng.randf() * size.x, rng.randf() * size.y)
			var d := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(4, 12)
			draw_line(p, p + d, Color(0.35, 0.3, 0.2, 0.08), 1)
