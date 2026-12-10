class_name PolygraphView
## Протокол полиграфа на пульте обстановки. Слева — карта предтестового состояния: когда
## проверка, кто экзаменатор (если источник в Управлении безопасности ЦРУ его назвал), пункты
## инструктажа «Кроноса» с их действием. Справа — бумажная лента с тремя кривыми (дыхание,
## давление и пульс, кожно-гальваническая реакция), шкалы контакта и скепсиса экзаменатора,
## вопрос и варианты ответа; после пика на значимом вопросе — объяснение волнения.

const LEFT_W := 560.0
const RIGHT_X := 620.0
const RIGHT_W := 888.0
const CURVE_COLORS := {"breath": Color("#2f5f9e"), "pulse": Color("#8e2b22"), "gsr": Color("#3d6b3a")}


static func build() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var s: Dictionary = Game.state
	var p = s.get("polygraph")
	if p == null:
		var empty := Style.para(T.t("polygraph.empty"), 900, Style.mono(), 15, Color(Style.PAPER, 0.8))
		empty.position = Vector2(28, 120)
		root.add_child(empty)
		return root
	var e := Polygraph.by_id(Game.content, p.exam_id)
	root.add_child(_prep(s, p, e))
	root.add_child(_tape(s, p, e))
	return root


# ——— Подготовка ———

static func _prep(s: Dictionary, p: Dictionary, e: Dictionary) -> Control:
	var c: Dictionary = Game.content
	var scroll := ScrollContainer.new()
	scroll.name = "polygraph-prep-scroll"
	scroll.set_meta("scroll_key", "polygraph-prep")
	scroll.position = Vector2(28, 118)
	scroll.size = Vector2(LEFT_W + 16, 636)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var panel := Style.panel(Color("#e8dcb8"), 20)
	panel.name = "polygraph-prep"
	panel.custom_minimum_size.x = LEFT_W
	Style.paper(panel, "form")
	var v := Style.vbox(8)
	var w := LEFT_W - 40
	var d := Campaign.week_date(c, int(e.act), int(e.week))
	v.add_child(Style.label(T.t("polygraph.prepTitle").to_upper(), Style.form(true), 14, Style.STAMP_RED))
	v.add_child(Style.para(T.loc(e.title), w, Style.serif(true), 19, Style.INK))
	v.add_child(Style.para(T.t("polygraph.when", {"week": e.week, "date": Fmt.date(d) if d.size() > 0 else ""}), w, Style.form(true), 14, Style.INK))
	v.add_child(Style.para(T.loc(e.notice.text_with_source if p.source else e.notice.text_without), w, Style.mono(), 13, Color(Style.INK, 0.85)))
	var prof := T.t("polygraph.examiner", {"name": T.loc(e.examiner_profile.name), "text": T.loc(e.examiner_profile.description)}) if p.source else T.t("polygraph.examinerUnknown")
	var pl := Style.para(prof, w, Style.mono(), 13, Style.INK)
	pl.name = "polygraph-examiner"
	v.add_child(pl)
	v.add_child(Style.hline(Color(Style.INK, 0.3)))
	var slots := Style.label(T.t("polygraph.slots", {"used": p.prep.size(), "of": p.slots}), Style.form(true), 14, Style.INK)
	slots.name = "polygraph-slots"
	v.add_child(slots)
	# Сводка предтестового состояния сразу под слотами — видна без прокрутки.
	var sm := Polygraph.prep_summary(s, c)
	var sum_box := Style.panel(Color(Style.INK, 0.06), 10, Color(Style.INK, 0.25), 1)
	var sum := Style.para(T.t("polygraph.summary", {"st": sm.stability, "r": Fmt.signed(sm.rapport), "sk": Fmt.signed(sm.skepticism),
		"fin": T.t("polygraph.shield." + (sm.shield_reason if sm.finance_shield else "none"), {"n": e.finance_stress})}), w - 22, Style.mono(), 13, Style.INK)
	sum.name = "polygraph-summary"
	sum_box.add_child(sum)
	v.add_child(sum_box)
	# Общая причина (проверка идёт, время вышло, завершена) — одной строкой.
	var common := Polygraph.prep_closed(s)
	if common != "":
		var cl := Style.para(common, w, Style.mono(), 13, Style.STAMP_RED)
		cl.name = "polygraph-prep-closed"
		v.add_child(cl)
	for o in e.prep_options:
		var box := Style.vbox(3)
		box.name = "prep-" + o.prep_id
		box.add_child(Style.para(T.loc(o.label), w, Style.form(true), 14, Style.INK))
		box.add_child(Style.para(T.loc(o.text) + " " + _prep_fx(o, e, p.source), w, Style.mono(), 12, Color(Style.INK, 0.75)))
		if p.prep.has(o.prep_id):
			var row := Style.hbox(8)
			row.add_child(Style.stamp(T.t("polygraph.prepDone"), Style.STAMP_RED, 12, -2))
			if Polygraph.unprep_error(s, o.prep_id) == "":
				var ub := Style.paper_button(T.t("polygraph.cancelPrep"), "prep-undo-" + o.prep_id)
				ub.pressed.connect(Game.dispatch.bind({"type": "polygraph_unprep", "prep_id": o.prep_id}))
				row.add_child(ub)
			box.add_child(row)
		elif common == "":
			var err := Polygraph.prep_error(s, c, o.prep_id)
			if err == "":
				var b := Style.paper_button(T.t("polygraph.prepDo"), "prep-do-" + o.prep_id)
				b.pressed.connect(Game.dispatch.bind({"type": "polygraph_prep", "prep_id": o.prep_id}))
				box.add_child(b)
			else:
				box.add_child(Style.para(err, w, Style.mono(), 12, Color(Style.INK, 0.55)))
		v.add_child(box)
	v.add_child(Style.hline(Color(Style.INK, 0.3)))
	v.add_child(Style.para(T.t("polygraph.rule"), w, Style.serif(false, true), 13, Color(Style.INK, 0.8)))
	panel.add_child(v)
	scroll.add_child(panel)
	return scroll


static func _prep_fx(o: Dictionary, e: Dictionary, source: bool) -> String:
	var parts: Array = []
	if int(o.stability) != 0:
		parts.append(T.t("polygraph.fx.stability", {"n": o.stability}))
	if int(o.skepticism) != 0:
		parts.append(T.t("polygraph.fx.skepticism", {"n": Fmt.signed(int(o.skepticism))}))
	if o.kind == "strategy":
		parts.append(T.t("polygraph.fx.strategy", {"n": o.rapport}) if source else T.t("polygraph.fx.strategyBlind", {"n": o.rapport}))
	elif int(o.rapport) != 0:
		parts.append(T.t("polygraph.fx.rapport", {"n": Fmt.signed(int(o.rapport))}))
	if o.kind == "legend":
		parts.append(T.t("polygraph.fx.legend", {"n": e.finance_stress}))
	return "(" + ", ".join(parts) + ")" if not parts.is_empty() else ""


# ——— Лента и допрос ———

static func _tape(s: Dictionary, p: Dictionary, e: Dictionary) -> Control:
	var c: Dictionary = Game.content
	var scroll := ScrollContainer.new()
	scroll.name = "polygraph-tape-scroll"
	scroll.position = Vector2(RIGHT_X, 118)
	scroll.size = Vector2(RIGHT_W + 16, 636)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := Style.vbox(10)
	v.name = "polygraph-tape"
	v.custom_minimum_size.x = RIGHT_W
	var x = p.exam
	if x != null and x.rehearsal:
		var ban := Style.panel(Color("#5c4616", 0.9), 8, Style.OCHRE, 2)
		ban.name = "polygraph-rehearsal-banner"
		ban.add_child(Style.label(T.t("polygraph.rehearsalBanner"), Style.form(true), 14, Style.PAPER_LIGHT))
		v.add_child(ban)
	var head := Style.hbox(16)
	var title := T.t("polygraph.tapeRehearsal") if x != null and x.rehearsal else T.t("polygraph.tape")
	var tl := Style.label(title.to_upper(), Style.form(true), 15, Style.PAPER)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tl)
	for k in ["breath", "pulse", "gsr"]:
		head.add_child(Style.label("— " + T.t("polygraph.curve." + k), Style.form(), 13, CURVE_COLORS[k].lightened(0.35)))
	v.add_child(head)
	var cpeak := int(x.control_peak) if x != null else 0
	var tape := TapeCanvas.new(Polygraph.curves(x) if x != null else [], Vector2(RIGHT_W, 196), cpeak)
	tape.name = "polygraph-curves"
	v.add_child(tape)
	if x != null:
		var bars := Style.hbox(20)
		bars.add_child(_bar("polygraph-rapport", T.t("polygraph.rapport", {"n": x.rapport, "need": e.examiner_profile.rapport_threshold_pass}), int(x.rapport), int(e.examiner_profile.rapport_threshold_pass), Color("#4f7a3e"), false))
		bars.add_child(_bar("polygraph-skepticism", T.t("polygraph.skepticism", {"n": x.skepticism, "limit": e.examiner_profile.skepticism_fail_limit}), int(x.skepticism), int(e.examiner_profile.skepticism_fail_limit), Color("#8e2b22"), true))
		v.add_child(bars)
		var peak_panel := Style.panel(Color(0, 0, 0, 0.35), 8, Color(Style.PAPER, 0.25), 1)
		var peaks := Style.label(T.t("polygraph.peaks", {"c": x.control_peak, "r": x.relevant_peak}), Style.mono(), 13, Style.PAPER_LIGHT)
		peaks.name = "polygraph-peaks"
		peak_panel.add_child(peaks)
		v.add_child(peak_panel)
	v.add_child(_question_box(s, p, e, x))
	scroll.add_child(v)
	return scroll


static func _last_spike_question(e: Dictionary, x: Dictionary) -> String:
	for i in range(x.lines.size() - 1, -1, -1):
		var qid: String = x.lines[i].get("q_id", "")
		if qid != "":
			for q in e.question_sequence:
				if q.q_id == qid:
					return T.loc(q.text)
	return ""


static func _question_box(s: Dictionary, p: Dictionary, e: Dictionary, x) -> Control:
	var c: Dictionary = Game.content
	var box := Style.vbox(8)
	box.name = "polygraph-question"
	var w := RIGHT_W
	if x != null and x.has("verdict"):
		var out: Dictionary = e.outcomes[x.verdict]
		# Контрастная бумажная карточка вердикта с разбором всех условий прохождения.
		var card := Style.panel(Style.PAPER, 18, Style.STAMP_RED if x.verdict != "pass" else Color("#2e6b3a"), 2)
		Style.paper(card, "form")
		var cv := Style.vbox(8)
		var srow := Style.hbox(12)
		var st := Style.stamp(T.t("polygraph.verdict." + x.verdict), Style.STAMP_RED if x.verdict != "pass" else Color("#2e6b3a"), 17, -2)
		st.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		srow.add_child(st)
		cv.add_child(srow)
		var checks := Polygraph.verdict_checks(c, x, p.exam_id)
		var clist := Style.vbox(3)
		clist.name = "polygraph-verdict-checks"
		for chk in checks:
			var prefix := "[выполнено] " if chk.ok else "[не выполнено] "
			clist.add_child(Style.para(prefix + String(chk.text), w - 40, Style.mono(), 13, Color("#24572c") if chk.ok else Style.STAMP_RED))
		cv.add_child(clist)
		cv.add_child(Style.hline(Color(Style.INK, 0.25)))
		if x.rehearsal:
			cv.add_child(Style.para(T.t("polygraph.rehearsalDone"), w - 40, Style.mono(), 14, Style.INK))
		else:
			var ot := Style.para(T.loc(out.text), w - 40, Style.serif(false, true), 16, Style.INK)
			ot.name = "polygraph-outcome"
			cv.add_child(ot)
		card.add_child(cv)
		box.add_child(card)
	elif x != null and x.pending:
		var qcard := Style.panel(Color(0.12, 0.05, 0.04, 0.85), 14, Style.STAMP_RED, 2)
		var qv := Style.vbox(6)
		qv.add_child(Style.para(T.t("polygraph.spike"), w - 32, Style.form(true), 15, Color("#f5c2b8")))
		var last_q := _last_spike_question(e, x)
		if last_q != "":
			qv.add_child(Style.para("На вопрос: «%s»" % last_q, w - 32, Style.serif(false, true), 14, Color(Style.PAPER, 0.85)))
		qv.add_child(Style.para("Каждое объяснение можно использовать один раз за проверку.", w - 32, Style.mono(), 12, Color(Style.PAPER, 0.7)))
		for o in Polygraph.rationalizations(e):
			if x.used.has(o.option_id):
				continue
			var b := Style.button(T.loc(o.label) + " — " + _fx(o.effects), "rationalize-" + o.option_id, Style.PAPER, Color(0, 0, 0, 0.35), Color(Style.PAPER, 0.55), 13)
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b.custom_minimum_size.x = w - 32
			b.pressed.connect(Game.dispatch.bind({"type": "polygraph_rationalize", "option_id": o.option_id}))
			qv.add_child(b)
		qcard.add_child(qv)
		box.add_child(qcard)
	elif x != null:
		var q := Polygraph.question(c, s)
		var qcard := Style.panel(Color(0.06, 0.055, 0.05, 0.82), 14, Color(Style.PAPER, 0.35), 1)
		var qv := Style.vbox(8)
		qv.add_child(Style.label(T.t("polygraph.qcat." + q.category) + " · " + T.t("polygraph.qnum", {"n": int(x.step) + 1, "of": e.question_sequence.size()}), Style.form(true), 13, Color(Style.PAPER, 0.75)))
		var qt := Style.para("— " + T.loc(q.text), w - 32, Style.serif(true), 19, Style.PAPER_LIGHT)
		qt.name = "polygraph-qtext"
		qv.add_child(qt)
		for ch in Polygraph.choices(c, s):
			var label := T.loc(ch.label)
			var fx := _fx(ch.effects, q, x, ch)
			if fx != "":
				label += " — " + fx
			var b := Style.button(label, "answer-" + ch.choice_id, Style.PAPER, Color(0, 0, 0, 0.35), Color(Style.PAPER, 0.55), 13)
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b.custom_minimum_size.x = w - 32
			b.pressed.connect(Game.dispatch.bind({"type": "polygraph_answer", "choice_id": ch.choice_id}))
			qv.add_child(b)
		qcard.add_child(qv)
		box.add_child(qcard)
	if p.result == "" and (x == null or x.rehearsal):
		var sunday: bool = s.phase == "night"
		var mid_rehearsal: bool = x != null and x.rehearsal and not x.has("verdict")
		var row := Style.hbox(10)
		var rb := Style.button("Начать репетицию заново" if mid_rehearsal else T.t("polygraph.rehearse"), "polygraph-rehearse", Style.PAPER, Color(0, 0, 0, 0.3), Color(Style.PAPER, 0.6), 14)
		rb.disabled = sunday
		if sunday:
			rb.tooltip_text = "В воскресенье полиграф не проводится"
		rb.pressed.connect(Game.dispatch.bind({"type": "polygraph_start", "rehearsal": true}))
		row.add_child(rb)
		if int(s.week) >= int(e.week) and not mid_rehearsal:
			var sb := Style.button(T.t("polygraph.begin"), "polygraph-begin", Style.PAPER_LIGHT, Color(Style.STAMP_RED, 0.6), Color("#f0b8ad"), 14)
			sb.disabled = sunday
			if sunday:
				sb.tooltip_text = "В воскресенье полиграф не проводится"
			sb.pressed.connect(Game.dispatch.bind({"type": "polygraph_start", "rehearsal": false}))
			row.add_child(sb)
		elif int(s.week) < int(e.week):
			row.add_child(Style.label(T.t("polygraph.notYet", {"week": e.week}), Style.mono(), 13, Color(Style.PAPER, 0.75)))
		box.add_child(row)
		if sunday:
			box.add_child(Style.label("В воскресенье полиграф не проводится — начните в будний день.", Style.mono(), 12, Color("#e2a27f")))
		elif int(s.week) >= int(e.week) and not mid_rehearsal and p.prep.size() < int(p.slots):
			box.add_child(Style.label("Свободные слоты инструктажа ещё остались (%d из %d) — проверьте панель слева." % [p.prep.size(), int(p.slots)], Style.mono(), 12, Style.OCHRE))
	return box


## Что изменит ответ (для значимого вопроса — пик реакции при нынешней подготовке).
static func _fx(fx: Dictionary, q := {}, x = null, ch := {}) -> String:
	var parts: Array = []
	if int(fx.rapport) != 0:
		parts.append(T.t("polygraph.fx.rapport", {"n": Fmt.signed(int(fx.rapport))}))
	if int(fx.skepticism) != 0:
		parts.append(T.t("polygraph.fx.skepticism", {"n": Fmt.signed(int(fx.skepticism))}))
	if int(fx.control_peak) != 0:
		parts.append(T.t("polygraph.fx.control", {"n": fx.control_peak}))
	if not q.is_empty() and q.category == "relevant_critical" and x != null:
		parts.append(T.t("polygraph.fx.relevant", {"n": Polygraph.relevant_peak(q, x, ch)}))
	elif int(fx.relevant_peak) != 0:
		parts.append(T.t("polygraph.fx.relevantDelta", {"n": Fmt.signed(int(fx.relevant_peak))}))
	return ", ".join(parts)


static func _bar(id: String, title: String, value: int, mark: int, color: Color, danger_right := false) -> Control:
	var b := Style.vbox(2)
	b.name = id
	b.set_meta("value", value)
	b.add_child(Style.label(title, Style.form(true), 13, Style.PAPER))
	var bar := DialogView.Bar.new(value, mark, color, [], 0, danger_right)
	bar.custom_minimum_size = Vector2(RIGHT_W / 2 - 12, 16)
	b.add_child(bar)
	return b


## Бумажная лента самописца: три кривые по шагам допроса с линией контрольного пика и
## разными маркерами дорожек (доступно для дальтоников).
class TapeCanvas extends Control:
	var points: Array
	var control_peak := 0
	func _init(p_points: Array, sz: Vector2, p_control_peak := 0) -> void:
		points = p_points
		control_peak = p_control_peak
		clip_contents = true
		custom_minimum_size = sz
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color("#ece4cc"))
		for i in range(0, int(size.x), 24):
			draw_line(Vector2(i, 0), Vector2(i, size.y), Color(0.55, 0.45, 0.35, 0.18))
		for j in range(0, int(size.y), 19):
			draw_line(Vector2(0, j), Vector2(size.x, j), Color(0.55, 0.45, 0.35, 0.18))
		var left_pad := 48.0
		var usable_w := maxf(80.0, size.x - left_pad)
		var lanes := [["breath", 0, "Дых."], ["pulse", 1, "Пульс"], ["gsr", 2, "КГР"]]
		var lane_h := size.y / 3.0
		var step := usable_w / maxf(8.0, float(points.size()))
		# Пунктирная линия контрольного пика в дорожке КГР (ориентир порога для значимых вопросов).
		if control_peak > 0:
			var gsr_base := lane_h * 3.0 - 8.0
			var cy := gsr_base - (float(control_peak) / 100.0) * (lane_h - 14.0)
			draw_dashed_line(Vector2(left_pad, cy), Vector2(size.x - 4, cy), Color("#7a5a1e", 0.75), 1.6, 6.0)
			draw_string(Style.form(true), Vector2(size.x - 74, maxf(lane_h * 2.0 + 12.0, cy - 3.0)), "контр. %d" % control_peak, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#7a5a1e"))
		for lane in lanes:
			var k: String = lane[0]
			var li: int = lane[1]
			var lbl: String = lane[2]
			var base: float = lane_h * (li + 1) - 8.0
			var col: Color = PolygraphView.CURVE_COLORS[k]
			draw_string(Style.form(true), Vector2(6, lane_h * li + lane_h * 0.55), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
			var pts := PackedVector2Array([Vector2(left_pad, base)])
			for i in points.size():
				var v: float = points[i][k]
				var x0 := left_pad + step * i
				# Небольшая «дрожь» пера, одинаковая от запуска к запуску.
				for t in 6:
					var xx := x0 + step * (t + 1) / 6.0
					var amp := (v / 100.0) * (lane_h - 14.0) * sin(PI * (t + 1) / 6.0)
					pts.append(Vector2(xx, base - amp + (2 if t % 2 == 0 else -2)))
			pts.append(Vector2(size.x, base))
			if k == "gsr":
				# Штриховой акцент + ромбы на пиках (различимо без цвета).
				for seg in range(0, pts.size() - 1):
					draw_line(pts[seg], pts[seg + 1], col, 2.2 if seg % 2 == 0 else 1.1)
			else:
				draw_polyline(pts, col, 2.4 if k == "pulse" else 1.8, true)
			# Маркеры вершин для пульса (круг) и КГР (ромб).
			for i in points.size():
				var v: float = points[i][k]
				var px_c := left_pad + step * i + step * 0.5
				var py_c := base - (v / 100.0) * (lane_h - 14.0)
				if k == "pulse":
					draw_circle(Vector2(px_c, py_c), 3.0, col)
				elif k == "gsr":
					draw_colored_polygon(PackedVector2Array([Vector2(px_c, py_c - 3.5), Vector2(px_c + 3.5, py_c), Vector2(px_c, py_c + 3.5), Vector2(px_c - 3.5, py_c)]), col)
		var mark_fs := Style.fs(12)
		for i in points.size():
			var kind: String = points[i].kind
			var mx := left_pad + step * i + step / 2.0
			if kind == "control_comparison":
				draw_string(Style.form(true), Vector2(mx - 4, mark_fs + 2), "К", HORIZONTAL_ALIGNMENT_LEFT, -1, mark_fs, Color(0.2, 0.2, 0.2))
			elif kind == "relevant_critical":
				var spike: bool = points[i].spike
				var rat: bool = points[i].get("rationalized", false)
				var col := Color("#b07a2a") if (spike and rat) else (Color("#8e2b22") if spike else Color(0.2, 0.2, 0.2))
				draw_string(Style.form(true), Vector2(mx - 4, mark_fs + 2), "З", HORIZONTAL_ALIGNMENT_LEFT, -1, mark_fs, col)
				if spike:
					draw_rect(Rect2(left_pad + step * i + 2, 2, step - 4, size.y - 4), col, false, 2.0)
