class_name Calendar
## Отрывной календарь на стене (между табличкой и доской мотивов): неделя, дата, фаза, кнопка перехода. Ночью — донесение в Центр:
## «как есть» одной кнопкой или шифрограмма на «Фиалке».


## Ширина колонки кнопок справа от листа календаря.
const COL_W := 210.0
## Сколько колонке места на стене: от верха календаря (26) до края стола (300).
const WALL_H := 268.0


static func build() -> Control:
	var s: Dictionary = Game.state
	var root := Control.new()
	root.name = "calendar"
	root.position = Vector2(352, 26)
	root.size = Vector2(172 + COL_W, 270)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Отрывной лист.
	var sheet := Style.panel(Style.PAPER_LIGHT, 12)
	sheet.position = Vector2(0, 0)
	sheet.custom_minimum_size = Vector2(160, 0)
	sheet.add_theme_stylebox_override("panel", _sheet_box())
	var v := Style.vbox(2)
	var week := Style.label(T.t("calendar.week", {"week": s.week}), Style.form(true), 22, Style.INK, false)
	week.name = "calendar-week"
	v.add_child(week)
	v.add_child(Style.label(Fmt.date(Campaign.phase_date(Game.content, s.act, s.week, s.phase)), Style.form(), 14, Color(Style.INK, 0.75), false))
	var phase := Style.label(T.t("phase." + s.phase).to_upper(), Style.form(true), 20, Style.STAMP_RED, false)
	phase.name = "calendar-phase"
	v.add_child(phase)
	var def := Campaign.current_act_def(s, Game.content)
	if not def.is_empty():
		var ph := Style.label("%s\n«%s»" % [Fmt.op_phase(s.act), T.loc(Campaign.act_text(s, def, "title"))], Style.form(), 13, Color(Style.INK, 0.75), false)
		ph.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ph.custom_minimum_size.x = 136
		v.add_child(ph)
	# Открытые задания Центра со сроком — на листе календаря.
	for t in CentreTasks.open_tasks(s, Game.content):
		var tl := Style.label(T.t("calendar.task", {"week": s.tasks[t.task_id].due}), Style.form(true), 12, Style.STAMP_RED, false)
		tl.name = "calendar-task"
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tl.custom_minimum_size.x = 136
		v.add_child(tl)
	if Campaign.is_demo(s):
		var dm := Style.label(T.t("calendar.demo"), Style.form(true), 12, Style.STAMP_RED, false)
		dm.name = "calendar-demo"
		dm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dm.custom_minimum_size.x = 136
		v.add_child(dm)
	sheet.add_child(v)
	root.add_child(sheet)

	# Управление.
	var c := Style.vbox(6)
	c.position = Vector2(172, 0)
	c.custom_minimum_size = Vector2(COL_W, 0)
	# Подсказка дня уступает место строке о выполненной задаче фазы (колонка не длиннее стены).
	var hint := Style.para(T.t("phase.%s.hint" % s.phase), COL_W, Style.mono(), 12, Color(Style.PAPER, 0.75)) if not s.goal_reached else null
	if hint != null:
		hint.name = "calendar-hint"
		c.add_child(hint)
	var urgent := _urgent_hint(s, Game.content)
	if s.phase == "night":
		# Быстрое донесение «как есть» или шифрограмма на «Фиалке» (приукрасить, умолчать, запрос).
		var tb := Style.button(T.t("report.truth"), "report-truth", Style.PAPER, Color(0, 0, 0, 0.25), Color(Style.PAPER, 0.55), 13)
		tb.tooltip_text = T.t("report.truth.hint") + ("\n\n" + urgent if urgent != "" else "")
		tb.pressed.connect(Game.dispatch.bind({"type": "submit_report", "report": "truth"}))
		c.add_child(tb)
		var cb := Style.button(T.t("report.compose"), "report-compose", Style.PAPER, Color(0, 0, 0, 0.25), Color(Style.PAPER, 0.55), 13)
		cb.tooltip_text = T.t("report.compose.hint")
		cb.disabled = not Game.is_unlocked("cipher")
		cb.pressed.connect(Game.open_cipher.bind("outgoing"))
		c.add_child(cb)
	else:
		var nb := Style.button(T.t("calendar.next", {"next": T.t("phase." + Campaign.NEXT_PHASE[s.phase]).to_lower()}), "advance-phase", Style.PAPER, Color(0, 0, 0, 0.25), Color(Style.PAPER, 0.55), 13)
		if urgent != "":
			nb.tooltip_text = urgent
		nb.pressed.connect(Game.dispatch.bind({"type": "advance_phase"}))
		c.add_child(nb)
	# Задача фазы выполнена: фаза идёт до последней недели, доложить о завершении можно раньше.
	if s.goal_reached:
		if s.get("close_requested", false):
			c.add_child(Style.para(T.t("calendar.closing"), COL_W, Style.mono(), 12, Color("#a9c89c")))
			var cc := Style.button(T.t("calendar.closeCancel"), "close-act-cancel", Color(Style.PAPER, 0.85), Color(0, 0, 0, 0.15), Color(Style.PAPER, 0.35), 13)
			cc.pressed.connect(Game.cancel_close_act)
			c.add_child(cc)
		else:
			var done := Style.para(T.t("calendar.goalDone", {"week": Campaign.current_act_def(s, Game.content).get("weeks", {}).get("to", s.week)}), COL_W, Style.mono(), 12, Color("#a9c89c"))
			done.name = "calendar-goal-done"
			c.add_child(done)
			var cl := Style.button(T.t("calendar.close"), "close-act", Style.PAPER, Color(0, 0, 0, 0.25), Color(Style.PAPER, 0.55), 13)
			cl.pressed.connect(Game.open_close_preview)
			c.add_child(cl)
	var ab := Style.button(T.t("analyst.open"), "analyst-toggle", Color(Style.PAPER, 0.85), Color(0, 0, 0, 0.15), Color(Style.PAPER, 0.35), 13)
	ab.pressed.connect(Game.toggle_analyst)
	c.add_child(ab)
	var sv := Style.button(T.t("calendar.save"), "save-game", Color(Style.PAPER, 0.85), Color(0, 0, 0, 0.15), Color(Style.PAPER, 0.35), 13)
	sv.tooltip_text = T.t("calendar.saveHint")
	sv.pressed.connect(Game.open_saves)
	c.add_child(sv)
	# Кнопки не шире колонки: длинная надпись переносится, а не уходит за край экрана.
	for b in c.get_children():
		if b is Button:
			b.custom_minimum_size.x = COL_W
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Крупный текст: колонка не помещается на стене (до края стола) — подсказка дня уходит
	# во всплывающую подсказку первой кнопки, кнопки остаются на стене.
	if hint != null and _column_height(c) > WALL_H:
		c.remove_child(hint)
		hint.free()
		for b in c.get_children():
			if b is Button:
				b.tooltip_text = T.t("phase.%s.hint" % s.phase) + ("\n\n" + b.tooltip_text if b.tooltip_text != "" else "")
				break
	if Game.saved_at > 0:
		var saved := Style.label(T.t("saves.saved").to_upper(), Style.form(true), 12, Color("#a9c89c"), false)
		saved.name = "save-indicator"
		c.add_child(saved)
		# Штамп «Сохранено» бледнеет через пару секунд (с учётом уже прошедшего времени).
		var elapsed := float(Time.get_ticks_msec() - Game.saved_at) / 1000.0
		if elapsed >= 2.4:
			saved.modulate.a = 0.35
		else:
			var tw := saved.create_tween()
			if elapsed < 1.6:
				tw.tween_interval(1.6 - elapsed)
				tw.tween_property(saved, "modulate:a", 0.35, 0.8)
			else:
				var frac := (elapsed - 1.6) / 0.8
				saved.modulate.a = lerpf(1.0, 0.35, frac)
				tw.tween_property(saved, "modulate:a", 0.35, maxf(0.01, 2.4 - elapsed))
	if Game.last_error != "":
		var err := Style.para(Game.last_error, COL_W, Style.mono(), 12, Color("#e2826f"))
		err.name = "engine-error"
		c.add_child(err)
	root.add_child(c)
	return root


## Высота колонки по размерам шрифта (до раскладки контейнера): текст переносится по ширине колонки,
## у кнопки — поля по 8 пикселей.
static func _column_height(c: VBoxContainer) -> float:
	var h := 0.0
	for n in c.get_children():
		if n is Label or n is Button:
			var font: Font = n.get_theme_font("font")
			var size: int = n.get_theme_font_size("font_size")
			var pad := 16.0 if n is Button else 0.0
			h += font.get_multiline_string_size(n.text, HORIZONTAL_ALIGNMENT_LEFT, COL_W - pad, size).y + pad
	return h + 6.0 * maxi(0, c.get_child_count() - 1)


static func _sheet_box() -> StyleBoxFlat:
	var sb := Style.box(Style.PAPER_LIGHT, Style.STAMP_RED, 0, 0, 12)
	sb.border_width_top = 10
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 8
	return sb


## Напоминание о делах, срок которых истекает на этой неделе (задания Центра, резолюции, письма).
static func _urgent_hint(s: Dictionary, c: Dictionary) -> String:
	var items: Array = []
	var w := int(s.week)
	for id in s.get("tasks", {}):
		var st: Dictionary = s.tasks[id]
		if st.status == "open" and int(st.due) <= w:
			items.append(T.t("inbox.folder.tasks"))
			break
	for cid in s.get("delivered_cables", []):
		var cab := Campaign.cable_by_id(c, cid)
		if cab.is_empty():
			continue
		if cab.get("resolution") != null and not s.get("resolutions", {}).has(cid):
			var due := Paperwork.due_week(s, cab)
			if due > 0 and due <= w:
				items.append(T.t("doc.resolution.title"))
				break
	for cab in Family.waiting(s, c):
		if Family.due_week(s, c, cab) <= w:
			items.append(T.t("inbox.folder.letters"))
			break
	if items.is_empty():
		return ""
	return "%s: %s." % [T.t("inbox.folder.new"), ", ".join(items)]
