class_name DialogView
## Магнитофон «Тембр-2М» и вербовочная беседа. Слева — магнитофон и катушки с записями встреч;
## справа — идущая встреча (индикаторы Раппорт и Тревога с видимыми порогами, стенограмма,
## козыри из досье, тоны ответа, «Сделать предложение» и «Прервать контакт»), разбор катушки
## (таймкоды, перемотка ← →, пробел — к следующей оговорке; оговорки снимаются на доску)
## или список целей, с которыми можно встретиться.

const LEFT_W := 440.0
const RIGHT_X := 500.0
const RIGHT_W := 1008.0
const TOP := 76.0
const H := 660.0
const TAPE_BG := Color("#efe9d6")


static func build() -> Control:
	var s: Dictionary = Game.state
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var note := T.t("dialog.note")
	if s.meeting != null:
		var t := Campaign.target_by_id(Game.content, s.meeting.target_id)
		if not t.is_empty():
			note = T.t("dialog.cover", {"cover": T.loc(t.approach.cover), "flag": T.t("board.channel." + t.approach.flag_mode)})
	root.add_child(ModuleView.header(T.t("module.dialog.name"), note))
	root.add_child(_left(s))
	if s.meeting != null:
		# Встреча целиком в прокрутке: при любом числе сведений кнопки тонов достижимы.
		var ms := ScrollContainer.new()
		ms.name = "meeting-scroll"
		ms.position = Vector2(RIGHT_X, TOP)
		ms.size = Vector2(RIGHT_W + 16, H)
		ms.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		var mv := _meeting(s)
		mv.position = Vector2.ZERO
		ms.add_child(mv)
		root.add_child(ms)
	elif Game.report_selected != "" and s.get("reports", {}).has(Game.report_selected):
		root.add_child(_report_view(s, Game.report_selected))
	elif Game.tape_selected >= 0 and Game.tape_selected < s.tapes.size():
		root.add_child(_review(s, s.tapes[Game.tape_selected]))
	else:
		root.add_child(_candidates(s))
	return root


# ——— Магнитофон и катушки ———

static func _left(s: Dictionary) -> Control:
	var v := Style.vbox(10)
	v.position = Vector2(28, TOP)
	v.custom_minimum_size = Vector2(LEFT_W, 0)
	var deck := Control.new()
	deck.custom_minimum_size = Vector2(LEFT_W, 250)
	deck.add_child(Style.art("recorder", Rect2(0, 0, LEFT_W, 250)))
	if s.meeting != null:
		var rec := Style.panel(Style.STAMP_RED, 6)
		rec.name = "recording"
		rec.position = Vector2(16, 12)
		rec.add_child(Style.label(T.t("dialog.recording"), Style.form(true), 14, Style.PAPER_LIGHT, false))
		deck.add_child(rec)
	# Живой таймкод на корпусе магнитофона во время записи или разбора катушки.
	var tc_text := ""
	if s.meeting != null:
		var md := Meeting.dialog_by_id(Game.content, s.meeting.dialog_id)
		var codes := timecodes(md, s.meeting.lines)
		tc_text = _timecode(codes[-1] if not codes.is_empty() else 0)
	elif Game.tape_selected >= 0 and Game.tape_selected < s.tapes.size():
		var tp: Dictionary = s.tapes[Game.tape_selected]
		var td := Meeting.dialog_by_id(Game.content, tp.dialog_id)
		var codes := timecodes(td, tp.lines)
		var idx := clampi(Game.tape_cursor, 0, maxi(0, codes.size() - 1))
		tc_text = _timecode(codes[idx] if not codes.is_empty() else 0)
	if tc_text != "":
		var counter := Style.panel(Color(0.05, 0.05, 0.04, 0.88), 5, Color(Style.PAPER, 0.45), 1)
		counter.name = "recorder-timecode"
		counter.position = Vector2(LEFT_W - 118, 12)
		counter.add_child(Style.label(tc_text, Style.mono(), 14, Color("#e9d8a6"), false))
		deck.add_child(counter)
	v.add_child(deck)
	v.add_child(Style.label(T.t("dialog.tapes").to_upper(), Style.form(true), 16, Style.PAPER))
	var reports: Dictionary = s.get("reports", {})
	if s.tapes.is_empty() and reports.is_empty():
		v.add_child(Style.para(T.t("dialog.noTapes"), LEFT_W, Style.mono(), 13, Color(Style.PAPER, 0.6)))
	var scroll := ScrollContainer.new()
	scroll.name = "tapes-scroll"
	scroll.set_meta("scroll_key", "dialog-tapes")
	scroll.custom_minimum_size = Vector2(LEFT_W, 300)
	var list := Style.vbox(6)
	list.custom_minimum_size.x = LEFT_W - 12
	# Донесения агентов: неразобранные — сверху и с красной рамкой.
	var ids: Array = reports.keys()
	ids.sort_custom(func(a, b):
		var na: bool = not s.clues.has(a)
		var nb: bool = not s.clues.has(b)
		return na if na != nb else int(reports[a].week) > int(reports[b].week))
	for id in ids:
		var clue := Campaign.clue_by_id(Game.content, id)
		if clue.is_empty():
			continue
		var fresh: bool = not s.clues.has(id)
		var on: bool = Game.report_selected == id and s.meeting == null
		var who := T.loc(Campaign.target_by_id(Game.content, clue.source.from).get("name", {"ru": ""}))
		var b := Style.button("%s · %s\n%s" % [T.t("calendar.week", {"week": reports[id].week}), T.t("dialog.report.item", {"name": who}),
			T.t("dialog.report.new") if fresh else T.t("dialog.report.done")],
			"report-" + id, Style.INK if on else Style.PAPER, Style.PAPER if on else Color(0, 0, 0, 0.25),
			Style.STAMP_RED if fresh else Color(Style.PAPER, 0.5), 13)
		b.custom_minimum_size.x = LEFT_W - 12
		b.disabled = s.meeting != null
		b.pressed.connect(Game.select_report.bind(id))
		list.add_child(b)
	for i in range(s.tapes.size() - 1, -1, -1):
		var tape: Dictionary = s.tapes[i]
		var on: bool = Game.tape_selected == i and s.meeting == null
		var td := Meeting.dialog_by_id(Game.content, tape.dialog_id)
		var slips := slip_lines(s, td, tape.lines).size()
		var pname := T.loc(Meeting.person_name(Game.content, td))
		var sub := T.t("dialog.outcome." + tape.outcome) + (" · оговорок: %d" % slips if slips > 0 else "")
		var b := Style.button("%s · %s\n%s" % [T.t("calendar.week", {"week": tape.week}), pname, sub],
			"tape-%d" % i, Style.INK if on else Style.PAPER, Style.PAPER if on else Color(0, 0, 0, 0.25),
			Style.STAMP_RED if slips > 0 else Color(Style.PAPER, 0.5), 13)
		if slips > 0 and not on:
			(b.get_theme_stylebox("normal") as StyleBoxFlat).set_border_width_all(2)
		b.custom_minimum_size.x = LEFT_W - 12
		b.disabled = s.meeting != null
		b.pressed.connect(Game.select_tape.bind(i))
		list.add_child(b)
	scroll.add_child(list)
	v.add_child(scroll)
	return v


# ——— Идущая встреча ———

static func _meeting(s: Dictionary) -> Control:
	var m: Dictionary = s.meeting
	var c: Dictionary = Game.content
	var d := Meeting.dialog_by_id(c, m.dialog_id)
	var v := Style.vbox(10)
	v.name = "meeting"
	v.position = Vector2(RIGHT_X, TOP)
	v.custom_minimum_size = Vector2(RIGHT_W, H - 4)
	var head := Style.hbox(14)
	var mp := Style.portrait(m.target_id, 54, 2.0)
	if mp != null:
		head.add_child(mp)
	var hcol := Style.vbox(4)
	hcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hcol.add_child(Style.label("%s · %s" % [T.loc(Meeting.person_name(c, d)), T.loc(d.title)], Style.form(true), 20, Style.PAPER))
	var total_beats: int = d.beats.size()
	var step_row := Style.hbox(8)
	step_row.add_child(Dots.new(mini(int(m.beat), total_beats), total_beats))
	var step_txt := "Тема %d из %d" % [mini(int(m.beat) + 1, total_beats), total_beats] if int(m.beat) < total_beats else "Все темы исчерпаны"
	step_row.add_child(Style.label(step_txt, Style.mono(), 12, Color(Style.PAPER, 0.72)))
	hcol.add_child(step_row)
	head.add_child(hcol)
	v.add_child(head)
	var dr_txt := ""
	var da_txt := ""
	if not Game.last_meeting_delta.is_empty():
		var dr := int(Game.last_meeting_delta.get("dr", 0))
		var da := int(Game.last_meeting_delta.get("da", 0))
		if dr != 0:
			dr_txt = " (%s)" % Fmt.signed(dr)
		if da != 0:
			da_txt = " (%s)" % Fmt.signed(da)
	var bars := Style.hbox(24)
	bars.add_child(_bar("meeting-rapport", T.t("dialog.rapport"), m.rapport, int(d.offer_rapport), T.t("dialog.offerAt", {"n": d.offer_rapport}), Color("#7fae6e"), false, dr_txt))
	bars.add_child(_bar("meeting-anxiety", T.t("dialog.anxiety"), m.anxiety, Meeting.max_anxiety(d), T.t("dialog.breakAt", {"n": Meeting.max_anxiety(d)}), Color("#d0614c"), true, da_txt))
	v.add_child(bars)
	if Meeting.is_agreement(d):
		var stakes := Style.para(_stakes(d), RIGHT_W, Style.mono(), 12, Color(Style.PAPER, 0.75))
		stakes.name = "meeting-stakes"
		v.add_child(stakes)
	var topics := Meeting.topics_left(d, m)
	var trumps := Meeting.available_trumps(s, c, m)
	# Стенограмма занимает всё свободное пространство; кнопки тонов и предложения остаются внизу.
	var script_box := _transcript(d, m.lines, 130, -1, false)
	script_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(script_box)

	if topics and not trumps.is_empty():
		v.add_child(Style.label(T.t("dialog.trumps"), Style.form(true), 14, Color(Style.PAPER, 0.85)))
		var row := HFlowContainer.new()
		row.add_theme_constant_override("h_separation", 8)
		row.add_theme_constant_override("v_separation", 6)
		for tr in trumps:
			var clue := Campaign.clue_by_id(c, tr.clue_id)
			var on: bool = Game.meeting_trump == tr.clue_id
			var ready: bool = int(m.rapport) >= int(tr.min_rapport)
			var axes: Array = clue.reveals.filter(func(r): return r.target_id == m.target_id).map(func(r): return T.t("mice.axis.%s.short" % r.axis))
			var status_tag := " [готов]" if ready else " [рано]"
			var label := "%s%s · %s%s" % [("[%s] " % "/".join(axes)) if not axes.is_empty() else "", T.loc(clue.title), T.t("dialog.trumpReady", {"n": tr.min_rapport}), status_tag]
			if Meeting.is_coercive(c, m.target_id, "", tr.clue_id) > 0:
				label += " · " + T.t("dialog.coerciveMark")
			var bg := Style.PAPER if on else (Color("#2c4624", 0.55) if ready else Color("#523418", 0.45))
			var border := Style.OCHRE if on else (Color("#7fae6e") if ready else Color("#c98a3a"))
			var b := Style.button(label, "trump-" + tr.clue_id, Style.INK if on else Style.PAPER, bg, border, 13)
			b.tooltip_text = T.loc(tr.line) if tr.has("line") else T.loc(clue.text)
			b.pressed.connect(Game.select_trump.bind(tr.clue_id))
			row.add_child(b)
		row.custom_minimum_size.x = RIGHT_W
		row.size.x = RIGHT_W
		v.add_child(row)
	if topics and not Meeting.is_agreement(d):
		var mb: Dictionary = c.balance
		var co := Style.para(T.t("dialog.coercion", {"n": int(m.get("coercion", 0)), "max": mb.meeting.coercion_threshold,
			"p": mb.finance.coerced_loyalty_penalty, "w": mb.finance.loyalty_coerced_week}), RIGHT_W, Style.mono(), 12,
			Color("#e2a27f") if int(m.get("coercion", 0)) >= int(mb.meeting.coercion_threshold) else Color(Style.PAPER, 0.65))
		co.name = "meeting-coercion"
		co.set_meta("value", int(m.get("coercion", 0)))
		v.add_child(co)
	if topics:
		v.add_child(Style.label(T.t("dialog.toneHint") if Game.meeting_trump == "" else T.t("dialog.toneWithTrump"), Style.form(true), 14, Color(Style.PAPER, 0.85)))
		var tones := Style.hbox(8)
		var beat_tones: Dictionary = d.beats[m.beat].get("tones", {}) if int(m.beat) < d.beats.size() else {}
		for tone in Meeting.TONES:
			var is_press: bool = tone == "pressure" and not Meeting.is_agreement(d)
			var b := Style.button(T.t("dialog.tone." + tone), "tone-" + tone,
				Color("#f5cdc4") if is_press else Style.PAPER,
				Color("#4a201a", 0.55) if is_press else Color(0, 0, 0, 0.3),
				Color("#c96a5c") if is_press else Color(Style.PAPER, 0.6), 15)
			if beat_tones.has(tone) and beat_tones[tone].has("line"):
				var tip := T.loc(beat_tones[tone].line)
				if is_press:
					tip += "\n(Нажим — засчитывается как принуждение)"
				b.tooltip_text = tip
			b.pressed.connect(Game.meeting_reply.bind(tone))
			tones.add_child(b)
		v.add_child(tones)
	else:
		v.add_child(Style.para(T.t("dialog.noTopics"), RIGHT_W, Style.mono(), 14, Color(Style.PAPER, 0.8)))

	var acts := Style.hbox(10)
	var handling := Meeting.is_agreement(d)
	var missing_axes: Array = []
	if not handling and s.targets.has(m.target_id):
		var target := Campaign.target_by_id(c, m.target_id)
		missing_axes = target.approach.key_axes.filter(func(a): return not s.targets[m.target_id].discovered_axes.has(a))
	var offer_ready: bool = Meeting.can_offer(d, m) and missing_axes.is_empty()
	var offer := Style.button(T.t("dialog.agree" if handling else "dialog.offer", {"n": d.offer_rapport}), "meeting-offer",
		Style.PAPER_LIGHT if offer_ready else Style.PAPER,
		Color("#3d6b2e") if offer_ready else Color("#3d5a32", 0.45),
		Color("#b9d99a") if offer_ready else Color(Style.PAPER, 0.45), 15)
	if offer_ready:
		(offer.get_theme_stylebox("normal") as StyleBoxFlat).set_border_width_all(2)
	offer.disabled = not offer_ready
	offer.pressed.connect(Game.dispatch.bind({"type": "meeting_offer"}))
	acts.add_child(offer)
	var abort := Style.button(T.t("dialog.abort"), "meeting-abort", Style.PAPER, Color("#5a2a22"), Color(Style.PAPER, 0.6), 15)
	var abort_txt := T.t("dialog.abortHint", {"n": c.balance.meeting.anxiety_cooldown}) if not handling \
		else "Прервать и вернуться в другой день."
	abort.tooltip_text = abort_txt
	abort.pressed.connect(Game.dispatch.bind({"type": "meeting_abort"}))
	acts.add_child(abort)
	acts.add_child(Style.para(abort_txt, 420, Style.mono(), 12, Color(Style.PAPER, 0.6)))
	v.add_child(acts)
	if not missing_axes.is_empty():
		var axes_str := ", ".join(missing_axes.map(func(a): return Campaign.AXIS_NAME_RU[a]))
		v.add_child(Style.para("Не вскрыты ведущие мотивы: %s" % axes_str, RIGHT_W, Style.mono(), 13, Color("#e2a27f")))
	return v


## Индикатор 0–100 с отметкой порога; значение и порог подписаны (никаких скрытых чисел).
static func _bar(id: String, title: String, value: int, mark: int, mark_text: String, color: Color, danger_right := false, delta_suffix := "") -> Control:
	var box := Style.vbox(4)
	box.name = id
	box.set_meta("value", value)
	box.add_child(Style.label("%s: %d%%%s  ·  %s" % [title, value, delta_suffix, mark_text], Style.form(true), 15, Style.PAPER))
	box.add_child(Bar.new(value, mark, color, [], 0, danger_right))
	return box


# ——— Стенограмма ———

## Стенограмма с таймкодами. cursor >= 0 — подсвеченная строка при разборе катушки.
static func _transcript(d: Dictionary, lines: Array, height: float, cursor: int, clickable := false) -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "transcript"
	scroll.set_meta("scroll_key", "")  # прокручивает себя сам — к последней реплике
	scroll.custom_minimum_size = Vector2(RIGHT_W, height)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var p := Style.panel(TAPE_BG, 18)
	var v := Style.vbox(8)
	v.custom_minimum_size.x = RIGHT_W - 52
	var codes := timecodes(d, lines)
	var target: Control = null
	for i in lines.size():
		var row := _line(d, lines[i], codes[i], i == cursor, i if clickable else -1)
		row.name = "line-%d" % i
		v.add_child(row)
		if i == cursor:
			target = row
	p.add_child(v)
	scroll.add_child(p)
	# Живая встреча — к последней реплике; разбор — к строке под головкой.
	v.sort_children.connect(func():
		var y := 1000000 if cursor < 0 or target == null else maxi(0, int(target.position.y) - 60)
		scroll.set_deferred("scroll_vertical", y))
	return scroll


## Таймкоды строк: 3 секунды на реплику плюс время на чтение.
static func timecodes(d: Dictionary, lines: Array) -> Array:
	var out: Array = []
	var sec := 0
	for line in lines:
		out.append(sec)
		sec += 3 + int(String(Meeting.line_text(d, line).get("ru", "")).length() / 14.0)
	return out


static func _timecode(sec: int) -> String:
	return "%02d:%02d:%02d" % [sec / 3600, (sec / 60) % 60, sec % 60]


static func _line(d: Dictionary, line: Dictionary, sec: int, current: bool, jump_idx := -1) -> Control:
	var who := Meeting.speaker(line)
	# Строка под головкой подсвечена.
	var wrap := PanelContainer.new()
	wrap.add_theme_stylebox_override("panel", Style.box(Color("#e9c46a55") if current else Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 2))
	if current:
		wrap.set_meta("cursor", true)
	if jump_idx >= 0:
		wrap.mouse_filter = Control.MOUSE_FILTER_PASS
		wrap.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		wrap.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				Game.tape_jump(jump_idx))
	var row := Style.hbox(10)
	row.mouse_filter = Control.MOUSE_FILTER_PASS if jump_idx >= 0 else Control.MOUSE_FILTER_IGNORE
	wrap.add_child(row)
	var code := Style.label(("» " if current else "  ") + _timecode(sec), Style.mono(), 12, Style.STAMP_RED if current else Color(Style.INK, 0.5))
	code.custom_minimum_size.x = 96
	row.add_child(code)
	var col := Style.vbox(2)
	col.mouse_filter = Control.MOUSE_FILTER_PASS if jump_idx >= 0 else Control.MOUSE_FILTER_IGNORE
	var w := RIGHT_W - 52 - 110
	match who:
		"scene":
			var text := T.loc(Meeting.line_text(d, line)) if line.kind == "setting" else T.t("dialog.end." + line.outcome)
			col.add_child(Style.para(text, w, Style.serif(false, true), 15, Color(Style.INK, 0.75)))
		"me":
			var tag: String = T.t("dialog.me")
			if line.has("tone"):
				tag += " (%s)" % T.t("dialog.tone." + line.tone).to_lower()
			col.add_child(Style.label(tag.to_upper(), Style.form(true), 12, Color(Style.INK, 0.6)))
			col.add_child(Style.para(T.loc(Meeting.line_text(d, line)), w, Style.mono(), 15, Style.INK))
		_:
			col.add_child(Style.label(T.loc(Meeting.person_name(Game.content, d)).to_upper(), Style.form(true), 12, Style.STAMP_RED))
			col.add_child(_rich(d, line, w))
			if line.has("dr"):
				var fx := Style.label(T.t("dialog.fx", {"r": Fmt.signed(line.dr), "a": Fmt.signed(line.da)}) + ("" if not line.has("ready") else ("  ·  " + T.t("dialog.trumpOk" if line.ready else "dialog.trumpEarly"))),
					Style.form(), 12, Color(Style.INK, 0.6))
				col.add_child(fx)
	row.add_child(col)
	return wrap


## Реплика собеседника; оговорки (улики с канала «беседа») подсвечены и снимаются кликом.
static func _rich(d: Dictionary, line: Dictionary, w: float) -> RichTextLabel:
	var text := T.loc(Meeting.line_text(d, line))
	var out := text.replace("[", "[lb]")
	for clue in Game.content.clues:
		if clue.source.channel == "meeting" and clue.source.from == d.dialog_id:
			var chunk := T.nbsp(String(clue.chunk))
			if text.contains(chunk):
				var piece: String = chunk.replace("[", "[lb]")
				if Game.state.clues.has(clue.clue_id):
					out = out.replace(piece, "[u]%s[/u]" % piece)
				else:
					out = out.replace(piece, "[url=%s][bgcolor=#e9c46a99]%s[/bgcolor][/url]" % [clue.clue_id, piece])
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.custom_minimum_size.x = w
	r.add_theme_font_override("normal_font", Style.mono())
	r.add_theme_font_size_override("normal_font_size", Style.fs(15))
	r.add_theme_color_override("default_color", Style.INK)
	r.meta_underlined = false
	r.text = out
	r.meta_clicked.connect(func(meta): Game.take_clue(str(meta)))
	return r


# ——— Разбор катушки ———

static func _review(s: Dictionary, tape: Dictionary) -> Control:
	var d := Meeting.dialog_by_id(Game.content, tape.dialog_id)
	var tn := Meeting.person_name(Game.content, d)
	var v := Style.vbox(10)
	v.name = "tape-review"
	v.position = Vector2(RIGHT_X, TOP)
	v.size = Vector2(RIGHT_W, H)
	v.add_child(Style.label(T.t("dialog.reviewTitle", {"week": tape.week, "name": T.loc(tn), "outcome": T.t("dialog.outcome." + tape.outcome)}), Style.form(true), 20, Style.PAPER))
	# Карточка итогов только что завершившейся встречи.
	var res: Dictionary = Game.last_meeting_result
	if not res.is_empty() and String(res.get("dialog_id", "")) == String(tape.dialog_id):
		var good: bool = ["recruited", "agreed"].has(String(res.get("outcome", "")))
		var rcard := Style.panel(Color("#2a3d24", 0.85) if good else Color("#4a221c", 0.85), 10, Color("#b9d99a") if good else Color("#e2a27f"), 1)
		rcard.name = "meeting-result-card"
		var rh := Style.hbox(12)
		var rinfo := Style.vbox(3)
		rinfo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rinfo.add_child(Style.label("Итог встречи: " + T.t("dialog.outcome." + tape.outcome), Style.form(true), 15, Style.PAPER_LIGHT))
		var ev_notes: Array = []
		var got_reports := false
		for e in res.get("events", []):
			match e.get("type", ""):
				"report_received":
					got_reports = true
				"agent_loyalty_changed":
					ev_notes.append("лояльность %s" % Fmt.signed(int(e.to) - int(e.from)))
				"risk_changed":
					ev_notes.append("%s %s" % [T.t("risk." + e.risk), Fmt.signed(int(e.to) - int(e.from))])
				"trust_changed":
					ev_notes.append("доверие %s" % Fmt.signed(int(e.to) - int(e.from)))
				"family_changed":
					ev_notes.append("семья %s" % Fmt.signed(int(e.to) - int(e.from)))
		if got_reports:
			ev_notes.append("поступило донесение агента (слева)")
		if not ev_notes.is_empty():
			rinfo.add_child(Style.para(" · ".join(ev_notes), RIGHT_W - 260, Style.mono(), 12, Color(Style.PAPER, 0.9)))
		rh.add_child(rinfo)
		if String(res.get("outcome", "")) == "recruited" and Game.act() >= Modules.unlock_act("finance"):
			var fb := Style.button("К финансам [4]", "meeting-result-finance", Style.INK, Style.PAPER, Style.PAPER, 13)
			var tid: String = res.get("target_id", "")
			fb.pressed.connect(func():
				if tid != "":
					Game.finance_agent = tid
				Game.open("finance"))
			rh.add_child(fb)
		rcard.add_child(rh)
		v.add_child(rcard)
	var slips := slip_lines(s, d, tape.lines)
	v.add_child(Style.para(T.t("dialog.reviewHint", {"n": slips.size()}), RIGHT_W, Style.mono(), 13, Color(Style.PAPER, 0.75)))
	var cursor := clampi(Game.tape_cursor, 0, maxi(0, tape.lines.size() - 1))
	var sc := _transcript(d, tape.lines, 340, cursor, true)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sc)
	var row := Style.hbox(8)
	var back_btn := Style.button(T.t("dialog.rewind"), "tape-back", Style.PAPER, Color(0, 0, 0, 0.3), Color(Style.PAPER, 0.6), 14)
	back_btn.disabled = cursor <= 0
	back_btn.pressed.connect(Game.tape_seek.bind(-1))
	row.add_child(back_btn)
	var fwd_btn := Style.button(T.t("dialog.forward"), "tape-forward", Style.PAPER, Color(0, 0, 0, 0.3), Color(Style.PAPER, 0.6), 14)
	fwd_btn.disabled = cursor >= maxi(0, tape.lines.size() - 1)
	fwd_btn.pressed.connect(Game.tape_seek.bind(1))
	row.add_child(fwd_btn)
	var nx := Style.button(T.t("dialog.nextSlip"), "tape-next-slip", Style.PAPER, Color(Style.OCHRE, 0.3) if not slips.is_empty() else Color(0, 0, 0, 0.3), Style.OCHRE if not slips.is_empty() else Color(Style.PAPER, 0.6), 14)
	nx.disabled = slips.is_empty()
	nx.pressed.connect(Game.tape_next_slip)
	row.add_child(nx)
	var close := Style.button(T.t("dialog.closeTape") + " [Esc]", "tape-close", Style.PAPER, Color(0, 0, 0, 0.3), Color(Style.PAPER, 0.6), 14)
	close.pressed.connect(Game.select_tape.bind(-1))
	row.add_child(close)
	v.add_child(row)
	return v


## Донесение агента на «Тембре»: текст записи, ключевую фразу игрок подчёркивает — тогда
## сведения уходят на доску мотивов.
static func _report_view(s: Dictionary, clue_id: String) -> Control:
	var clue := Campaign.clue_by_id(Game.content, clue_id)
	var info: Dictionary = s.reports[clue_id]
	var t := Campaign.target_by_id(Game.content, clue.source.from)
	var v := Style.vbox(12)
	v.name = "report-view"
	v.position = Vector2(RIGHT_X, TOP)
	v.custom_minimum_size = Vector2(RIGHT_W, 0)
	var how := T.t("dialog.report.atMeeting", {"title": T.loc(Meeting.dialog_by_id(Game.content, info.dialog_id).get("title", {"ru": ""})).trim_prefix("Встреча на связи: ")}) \
		if String(info.dialog_id) != "" else T.t("dialog.report.byLink")
	v.add_child(Style.label(T.t("dialog.report.title", {"name": T.loc(t.get("name", {"ru": ""})), "week": info.week}), Style.form(true), 20, Style.PAPER))
	v.add_child(Style.para(how, RIGHT_W, Style.mono(), 13, Color(Style.PAPER, 0.75)))
	var taken: bool = s.clues.has(clue_id)
	var paper := Style.panel(Style.PAPER, 22, Color(Style.INK, 0.4), 1)
	var text := T.loc(clue.text)
	var piece: String = T.nbsp(String(clue.get("chunk", text))).replace("[", "[lb]")
	var out := text.replace("[", "[lb]")
	if taken:
		out = out.replace(piece, "[u]%s[/u]" % piece)
	else:
		out = out.replace(piece, "[url=%s][bgcolor=#e9c46a99]%s[/bgcolor][/url]" % [clue_id, piece])
	var r := RichTextLabel.new()
	r.name = "report-text"
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.custom_minimum_size.x = RIGHT_W - 48
	r.add_theme_font_override("normal_font", Style.mono())
	r.add_theme_font_size_override("normal_font_size", Style.fs(16))
	r.add_theme_color_override("default_color", Style.INK)
	r.meta_underlined = false
	r.text = out
	r.meta_clicked.connect(func(meta): Game.take_clue(str(meta)))
	paper.add_child(r)
	v.add_child(paper)
	if taken:
		var done := Style.para(T.t("dialog.report.taken"), RIGHT_W, Style.mono(), 14, Color("#b9d99a"))
		done.name = "report-taken"
		v.add_child(done)
	else:
		v.add_child(Style.para(T.t("dialog.report.hint"), RIGHT_W, Style.mono(), 14, Style.PAPER))
		var take := Style.button(T.t("dialog.report.take"), "report-take", Style.PAPER, Color("#3d5a32"), Color(Style.PAPER, 0.6), 15)
		take.pressed.connect(Game.take_clue.bind(clue_id))
		v.add_child(take)
	var close := Style.button(T.t("dialog.closeTape") + " [Esc]", "report-close", Style.PAPER, Color(0, 0, 0, 0.3), Color(Style.PAPER, 0.6), 14)
	close.pressed.connect(Game.select_report.bind(""))
	v.add_child(close)
	return v


## Номера строк катушки, где есть ещё не снятая оговорка.
static func slip_lines(s: Dictionary, d: Dictionary, lines: Array) -> Array:
	var out: Array = []
	for i in lines.size():
		if Meeting.speaker(lines[i]) != "them":
			continue
		var text := T.loc(Meeting.line_text(d, lines[i]))
		for clue in Game.content.clues:
			if clue.source.channel == "meeting" and clue.source.from == d.dialog_id and not s.clues.has(clue.clue_id) and text.contains(T.nbsp(String(clue.chunk))):
				out.append(i)
				break
	return out


# ——— Кому назначить встречу ———

static func _candidates(s: Dictionary) -> Control:
	var c: Dictionary = Game.content
	var v := Style.vbox(12)
	v.name = "candidates"
	v.custom_minimum_size = Vector2(RIGHT_W, 0)
	v.add_child(Style.para(T.t("dialog.intro"), RIGHT_W, Style.mono(), 14, Style.PAPER))
	# Разговоры, которых ждут сейчас (инициативник, подчинённый, инспектор, родные).
	for d in Meeting.waiting_conversations(s, c):
		var cp := Style.panel(Color(0.12, 0.05, 0.04, 0.85), 14, Color(Style.PAPER, 0.3), 1)
		cp.name = "conversation-" + d.dialog_id
		var crow := Style.hbox(16)
		var cinfo := Style.vbox(4)
		cinfo.custom_minimum_size.x = 560
		cinfo.add_child(Style.label(T.loc(Meeting.person_name(c, d)), Style.form(true), 18, Style.PAPER))
		cinfo.add_child(Style.para(T.loc(d.title), 560, Style.mono(), 13, Style.PAPER))
		crow.add_child(cinfo)
		var cv := Style.vbox(4)
		var cb := Style.button(T.t("dialog.converse"), "converse-" + d.dialog_id, Style.PAPER, Color("#3d5a32"), Color(Style.PAPER, 0.6), 15)
		cb.pressed.connect(Game.start_meeting.bind("", d.dialog_id))
		var cerr := Meeting.conversation_error(s, c, d.dialog_id)
		cb.disabled = cerr != ""
		cv.add_child(cb)
		cv.add_child(Style.para(_stakes(d), 400, Style.mono(), 14, Style.PAPER))
		if cerr != "":
			var ce := Style.para(cerr, 400, Style.mono(), 13, Color("#e2a27f"))
			ce.name = "conversation-error-" + d.dialog_id
			cv.add_child(ce)
		crow.add_child(cv)
		cp.add_child(crow)
		v.add_child(cp)
	# Активных кандидатов и агентов — сверху, потерянных — вниз списка.
	var ordered: Array = c.targets.filter(func(t): return s.targets[t.target_id].unlocked)
	ordered.sort_custom(func(a, b):
		var la: bool = s.targets[a.target_id].lost
		var lb: bool = s.targets[b.target_id].lost
		return (not la) and lb)
	for t in ordered:
		var ts: Dictionary = s.targets[t.target_id]
		var p := Style.panel(Color(0.07, 0.06, 0.05, 0.55 if ts.lost else 0.82), 14, Color(Style.PAPER, 0.2 if ts.lost else 0.35), 1)
		p.name = "candidate-" + t.target_id
		var row := Style.hbox(16)
		var cp := Style.portrait(t.target_id, 48, -2.0)
		if cp != null:
			row.add_child(cp)
		var info := Style.vbox(4)
		info.add_child(Style.label(T.loc(t.name), Style.form(true), 18, Color(Style.PAPER, 0.6 if ts.lost else 1.0)))
		var status := T.t("dialog.recruited") if ts.recruited else (T.t("dialog.lost") if ts.lost else T.t("dialog.state", {"r": ts.rapport, "a": ts.paranoia}))
		info.add_child(Style.label(status, Style.mono(), 13, Color(Style.PAPER, 0.6 if ts.lost else 1.0)))
		info.custom_minimum_size.x = 560 if cp == null else 496
		row.add_child(info)
		if ts.recruited and not ts.lost:
			row.add_child(_handling_slot(s, c, t))
		if not ts.recruited and not ts.lost:
			var md := Meeting.dialog_for(c, t.target_id)
			if Meeting.needs_exit(md):
				row.add_child(_map_slot(s, md, Meeting.meet_error(s, c, t.target_id, true), "meet-" + t.target_id))
			else:
				var err := Meeting.meet_error(s, c, t.target_id)
				if err == "":
					var b := Style.button(T.t("dialog.meet"), "meet-" + t.target_id, Style.PAPER, Color("#3d5a32"), Color(Style.PAPER, 0.6), 15)
					b.pressed.connect(Game.start_meeting.bind(t.target_id))
					row.add_child(b)
				else:
					row.add_child(Style.para(err, 400, Style.mono(), 13, Color("#f2b994")))
		p.add_child(row)
		v.add_child(p)
	if ordered.is_empty():
		v.add_child(Style.label(T.t("dialog.empty"), Style.mono(), 15, Style.PAPER))
	# Кандидаты и разговоры — в прокручиваемой области: к концу игры их больше, чем помещается.
	var scroll := ScrollContainer.new()
	scroll.name = "candidates-scroll"
	scroll.set_meta("scroll_key", "dialog-candidates")
	scroll.position = Vector2(RIGHT_X, TOP)
	scroll.size = Vector2(RIGHT_W + 16, H)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(v)
	return scroll


## Встреча на связи с агентом: ближайшая по порядку — кнопка или причина, почему нельзя.
static func _handling_slot(s: Dictionary, c: Dictionary, t: Dictionary) -> Control:
	var box := Style.vbox(4)
	box.custom_minimum_size.x = 400
	var all := Meeting.handling_dialogs(c, t.target_id)
	if all.is_empty():
		return box
	var done: int = all.filter(func(d): return s.get("handled", {}).has(d.dialog_id)).size()
	box.add_child(Style.label(T.t("dialog.handlingCount", {"n": done, "of": all.size()}), Style.form(), 15, Style.PAPER))
	var nxt := Meeting.next_handling(s, c, t.target_id)
	if nxt.is_empty():
		return box
	# Название встречи без повтора «Встреча на связи:» — он уже есть в строке выше.
	var title := T.loc(nxt.title).trim_prefix("Встреча на связи: ")
	if Meeting.needs_exit(nxt):
		box.add_child(Style.para(T.t("dialog.handlingNext", {"title": title}), 400, Style.mono(), 14, Style.PAPER))
		box.add_child(Style.para(_stakes(nxt), 400, Style.mono(), 14, Style.PAPER))
		box.add_child(_map_slot(s, nxt, Meeting.handling_error(s, c, nxt.dialog_id, true), "handle-" + nxt.dialog_id))
		return box
	var err := Meeting.handling_error(s, c, nxt.dialog_id)
	if err == "":
		box.add_child(Style.para(T.t("dialog.abroad"), 400, Style.mono(), 13, Color(Style.PAPER, 0.75)))
		var b := Style.button(T.t("dialog.handlingMeet", {"title": title}), "handle-" + nxt.dialog_id, Style.PAPER, Color("#3d5a32"), Color(Style.PAPER, 0.6), 14)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size.x = 400
		b.pressed.connect(Game.start_meeting.bind(t.target_id, nxt.dialog_id))
		box.add_child(b)
		box.add_child(Style.para(_stakes(nxt), 400, Style.mono(), 14, Style.PAPER))
	else:
		box.add_child(Style.para(T.t("dialog.handlingNext", {"title": title}), 400, Style.mono(), 14, Style.PAPER))
		box.add_child(Style.para(err, 400, Style.mono(), 14, Color("#f2b994")))
	return box


## Встреча в Вашингтоне — выход на карте: назначена, можно назначить (в среду сразу с предвыбором) или причина.
static func _map_slot(s: Dictionary, d: Dictionary, err: String, node_name: String) -> Control:
	var box := Style.vbox(4)
	box.custom_minimum_size.x = 400
	var exit_op_id := Meeting.exit_id(d.dialog_id)
	if s.planned_ops.has(exit_op_id):
		var l := Style.para(T.t("dialog.meetPlanned"), 400, Style.mono(), 13, Color("#b9d99a"))
		l.name = node_name + "-planned"
		box.add_child(l)
	elif err == "":
		box.add_child(Style.para(T.t("dialog.meetOnMap"), 400, Style.mono(), 13, Style.PAPER))
		if s.phase == "day":
			var b := Style.button(T.t("board.meetMap"), node_name, Style.PAPER, Color("#3d5a32"), Color(Style.PAPER, 0.6), 14)
			b.pressed.connect(Game.open_map_for.bind(exit_op_id))
			box.add_child(b)
		else:
			var b := Style.button(T.t("board.meetMap") + " (в среду)", node_name, Color(Style.PAPER, 0.65), Color(0, 0, 0, 0.2), Color(Style.PAPER, 0.35), 13)
			b.disabled = true
			b.tooltip_text = "Маршруты выходов на карте назначаются в среду"
			box.add_child(b)
	else:
		box.add_child(Style.para(err, 400, Style.mono(), 13, Color("#f2b994")))
	return box


static func _fx_parts(fx: Dictionary) -> Array:
	var parts: Array = []
	if int(fx.get("loyalty", 0)) != 0:
		parts.append(T.t("dialog.stake.loyalty", {"n": Fmt.signed(int(fx.loyalty))}))
	if int(fx.get("lifestyle", 0)) != 0:
		parts.append(T.t("dialog.stake.lifestyle", {"n": Fmt.signed(int(fx.lifestyle))}))
	if not fx.get("clue_ids", []).is_empty():
		parts.append(T.t("dialog.stake.reports", {"n": fx.clue_ids.size()}))
	if int(fx.get("polygraph_slots", 0)) > 0:
		parts.append(T.t("dialog.stake.polygraph", {"n": fx.polygraph_slots}))
	if int(fx.get("sog_heat", 0)) != 0:
		parts.append(T.t("dialog.stake.sog", {"n": Fmt.signed(int(fx.sog_heat))}))
	if int(fx.get("mole_hunt", 0)) != 0:
		var mh := int(fx.mole_hunt)
		if mh > 0 and Game.state.get("flags", []).has("treasury_audit"):
			mh = int(round(mh * float(Game.content.balance.treasury.audit_mole_hunt_multiplier)))
		parts.append(T.t("dialog.stake.mole", {"n": Fmt.signed(mh)}))
	if int(fx.get("centre_trust", 0)) != 0:
		parts.append(T.t("dialog.stake.trust", {"n": Fmt.signed(int(fx.centre_trust))}))
	if int(fx.get("moscow_pressure", 0)) != 0:
		parts.append(T.t("dialog.stake.pressure", {"n": Fmt.signed(int(fx.moscow_pressure))}))
	if int(fx.get("fund_usd", 0)) != 0:
		parts.append(T.t("cipher.fx.fund", {"usd": Fmt.usd(int(fx.fund_usd))}))
	if int(fx.get("family", 0)) != 0:
		parts.append(T.t("family.fxShort", {"d": Fmt.signed(int(fx.family))}))
	return parts


## Ставки встречи на связи: что даст договорённость и что будет при срыве.
static func _stakes(d: Dictionary) -> String:
	var parts := _fx_parts(d.get("success", {}))
	var fail = d.get("failure")
	var fail_parts := _fx_parts(fail) if fail is Dictionary else []
	if Meeting.is_conversation(d):
		var out := T.t("dialog.stakesTalkPlain", {"n": d.offer_rapport}) if parts.is_empty() \
			else T.t("dialog.stakesTalk", {"n": d.offer_rapport, "ok": ", ".join(parts)})
		if not fail_parts.is_empty():
			out += " При срыве: %s." % ", ".join(fail_parts)
		return out
	var fail_str := ", ".join(fail_parts) if not fail_parts.is_empty() else (Fmt.signed(int(fail.loyalty)) if fail is Dictionary else "0")
	return T.t("dialog.stakes", {"ok": ", ".join(parts), "fail": fail_str,
		"sog": Game.content.balance.meeting.get("handling_sog_heat", 2), "n": d.offer_rapport})


## Индикатор оставшихся тем беседы (рисуется кружками без юникод-символов).
class Dots extends Control:
	var done := 0
	var total := 0
	func _init(p_done: int, p_total: int) -> void:
		done = p_done
		total = p_total
		custom_minimum_size = Vector2(maxi(1, total) * 14, 14)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		for i in total:
			var c := Vector2(7 + i * 14, 7)
			if i < done:
				draw_circle(c, 4.5, Style.OCHRE)
			else:
				draw_arc(c, 4.5, 0, TAU, 16, Color(Style.PAPER, 0.7), 1.6)


## Полоса индикатора с зонами, отметками порогов и опциональным предпросмотром дельты.
class Bar extends Control:
	var value := 0
	var mark := 0
	var color := Color.WHITE
	var marks: Array = []
	var delta := 0
	var danger_right := false
	func _init(v: int, m: int, c: Color, p_marks: Array = [], p_delta := 0, p_danger_right := false) -> void:
		value = v
		mark = m
		color = c
		marks = p_marks
		delta = p_delta
		danger_right = p_danger_right
		custom_minimum_size = Vector2(470, 18)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_rect(Rect2(0, 0, w, h), Color(0, 0, 0, 0.35))
		if mark > 0 and mark < 100:
			var mx := w * mark / 100.0
			var zone := Color(Style.STAMP_RED, 0.2) if danger_right else Color("#4f7a3e", 0.2)
			draw_rect(Rect2(mx, 0, w - mx, h), zone)
		draw_rect(Rect2(0, 0, w * clampi(value, 0, 100) / 100.0, h), color)
		if delta != 0:
			var next_v := clampi(value + delta, 0, 100)
			if next_v > value:
				var x0 := w * value / 100.0
				var x1 := w * next_v / 100.0
				draw_rect(Rect2(x0, 2, x1 - x0, h - 4), Color(color.lightened(0.25), 0.55))
				draw_rect(Rect2(x0, 2, x1 - x0, h - 4), Color(Style.PAPER_LIGHT, 0.7), false, 1.5)
			elif next_v < value:
				var x0 := w * next_v / 100.0
				var x1 := w * value / 100.0
				draw_rect(Rect2(x0, 2, x1 - x0, h - 4), Color(0, 0, 0, 0.4))
		if mark > 0:
			var x := w * mark / 100.0
			draw_line(Vector2(x, -3), Vector2(x, h + 3), Style.PAPER_LIGHT, 3)
		for m in marks:
			var at := int(m.get("at", 0))
			if at > 0 and at < 100:
				var x := w * at / 100.0
				draw_line(Vector2(x, -2), Vector2(x, h + 2), m.get("color", Style.PAPER_LIGHT), 2.5)
