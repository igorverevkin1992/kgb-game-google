class_name Calendar
## Отрывной календарь на стене (между табличкой и доской мотивов): неделя, дата, фаза, кнопка перехода. Ночью — донесение в Центр:
## «как есть» одной кнопкой или шифрограмма на «Фиалке».


## Ширина колонки кнопок справа от листа календаря (до доски мотивов на x=750 остаётся зазор).
const COL_W := 220.0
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
		var tl := Style.label(T.t("calendar.task", {"week": s.tasks[t.task_id].due}), Style.form(true), 13, Style.STAMP_RED, false)
		tl.name = "calendar-task"
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tl.custom_minimum_size.x = 136
		v.add_child(tl)
	var urgent := _urgent_hint(s, Game.content)
	if urgent != "":
		var ul := Style.label(urgent, Style.form(true), 13, Style.STAMP_RED, false)
		ul.name = "calendar-urgent"
		ul.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ul.custom_minimum_size.x = 136
		v.add_child(ul)
	if Campaign.is_demo(s):
		var dm := Style.label(T.t("calendar.demo"), Style.form(true), 13, Style.STAMP_RED, false)
		dm.name = "calendar-demo"
		dm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dm.custom_minimum_size.x = 136
		v.add_child(dm)
	sheet.add_child(v)
	root.add_child(sheet)

	# Управление.
	var c := Style.vbox(5)
	c.position = Vector2(172, 0)
	c.custom_minimum_size = Vector2(COL_W, 0)
	# Подсказка дня (узкий шрифт form() помещается при 100%; на 130% уходит в тултип первой кнопки).
	var hint := Style.para(T.t("phase.%s.hint" % s.phase), COL_W, Style.form(), 14, Color(Style.PAPER, 0.8)) if not s.goal_reached else null
	if hint != null:
		hint.name = "calendar-hint"
		c.add_child(hint)
	var primary_bg := Color("#4e281d", 0.92)
	var primary_border := Style.OCHRE
	if s.phase == "night":
		# Быстрое донесение «как есть» или шифрограмма на «Фиалке» (приукрасить, умолчать, запрос).
		var tb := Style.button(T.t("report.truth"), "report-truth", Style.PAPER_LIGHT, primary_bg, primary_border, 13)
		tb.tooltip_text = T.t("report.truth.hint") + ("\n\n" + urgent if urgent != "" else "")
		tb.pressed.connect(Game.dispatch.bind({"type": "submit_report", "report": "truth"}))
		c.add_child(tb)
		var cb := Style.button(T.t("report.compose"), "report-compose", Style.PAPER, Color(0, 0, 0, 0.25), Color(Style.PAPER, 0.55), 13)
		cb.tooltip_text = T.t("report.compose.hint")
		cb.disabled = not Game.is_unlocked("cipher")
		cb.pressed.connect(Game.open_cipher.bind("outgoing"))
		c.add_child(cb)
	else:
		var nb := Style.button(T.t("calendar.next", {"next": T.t("phase." + Campaign.NEXT_PHASE[s.phase]).to_lower()}), "advance-phase", Style.PAPER_LIGHT, primary_bg, primary_border, 13)
		if urgent != "":
			nb.tooltip_text = urgent
		nb.pressed.connect(Game.dispatch.bind({"type": "advance_phase"}))
		c.add_child(nb)
	# Задача фазы выполнена: фаза идёт до последней недели, доложить о завершении можно раньше.
	if s.goal_reached:
		if s.get("close_requested", false):
			c.add_child(Style.para(T.t("calendar.closing"), COL_W, Style.form(), 14, Color("#a9c89c")))
			var cc := Style.button(T.t("calendar.closeCancel"), "close-act-cancel", Color(Style.PAPER, 0.85), Color(0, 0, 0, 0.15), Color(Style.PAPER, 0.35), 13)
			cc.pressed.connect(Game.cancel_close_act)
			c.add_child(cc)
		else:
			var done := Style.para(T.t("calendar.goalDone", {"week": Campaign.current_act_def(s, Game.content).get("weeks", {}).get("to", s.week)}), COL_W, Style.form(), 14, Color("#a9c89c"))
			done.name = "calendar-goal-done"
			c.add_child(done)
			var cl := Style.button(T.t("calendar.close"), "close-act", Style.PAPER, Color(0, 0, 0, 0.25), Color(Style.PAPER, 0.55), 13)
			cl.pressed.connect(Game.open_close_preview)
			c.add_child(cl)
	var ab := Style.button("%s [Tab]" % T.t("analyst.open"), "analyst-toggle", Color(Style.PAPER, 0.88), Color(0, 0, 0, 0.18), Color(Style.PAPER, 0.38), 13)
	ab.pressed.connect(Game.toggle_analyst)
	c.add_child(ab)
	var sv := Style.button(T.t("calendar.save"), "save-game", Color(Style.PAPER, 0.88), Color(0, 0, 0, 0.18), Color(Style.PAPER, 0.38), 13)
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
		var saved := Style.label(T.t("saves.saved").to_upper(), Style.form(true), 13, Color("#a9c89c"), false)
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
	root.add_child(c)
	# Баннер ошибки-блокера (вне тесной колонки, с кнопкой перехода к источнику блокера).
	if Game.last_error != "":
		root.add_child(_error_banner(Game.last_error))
	# Утренняя сводка дежурного по итогам воскресенья (на свободном участке стола у лампы).
	var clean_desk: bool = Game.view == "" and Game.last_error == "" and not Game.analyst_open and not Game.service_open and not Game.close_preview and not Game.act1_briefing and Game.phase_card == 0 and Game.epilogue_page < 0 and Game.state.get("ending") == null
	if clean_desk and s.phase == "morning" and not Game.morning_events.is_empty() and Game.tutorial_step().is_empty():
		var ms := _morning_summary(Game.morning_events)
		if ms != null:
			root.add_child(ms)
	return root


static func _error_banner(text: String) -> Control:
	var p := Style.panel(Color("#4a1814", 0.95), 10, Color("#f2b994", 0.75), 1)
	p.name = "engine-error-banner"
	p.position = Vector2(0, 278)
	p.z_index = 1
	var h := Style.hbox(10)
	var err := Style.para(text, 390, Style.mono(), 13, Color("#f5d0c5"))
	err.name = "engine-error"
	h.add_child(err)
	var jump := _blocker_jump(text)
	if not jump.is_empty():
		var jb := Style.button(jump.label, "engine-error-jump", Style.PAPER_LIGHT, Color(Style.STAMP_RED, 0.7), Color("#f2b994", 0.8), 13)
		jb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		jb.pressed.connect(jump.action)
		h.add_child(jb)
	var cl := Style.button(T.t("board.close"), "engine-error-close", Color("#f5d0c5"), Color(0, 0, 0, 0.25), Color("#f2b994", 0.5), 13)
	cl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cl.pressed.connect(func():
		Game.last_error = ""
		Game.changed.emit())
	h.add_child(cl)
	p.add_child(h)
	return p


static func _blocker_jump(text: String) -> Dictionary:
	var low := text.to_lower()
	if low.contains("решени") or low.contains("пакет") or low.contains("задани"):
		return {"label": T.t("inbox.name"), "action": Game.open.bind("inbox")}
	if low.contains("выход") or low.contains("маршрут") or low.contains("запланирован"):
		return {"label": T.t("module.map.name"), "action": Game.open.bind("map")}
	if low.contains("встреч") or low.contains("бесед") or low.contains("разговор"):
		return {"label": T.t("module.dialog.name"), "action": Game.open_dialog_list}
	if low.contains("полиграф") or low.contains("окно арестов") or low.contains("спис"):
		if Game.is_unlocked("counterintel"):
			return {"label": T.t("module.counterintel.name"), "action": Game.open.bind("counterintel")}
	if low.contains("указан") or low.contains("директив") or low.contains("фиалк"):
		return {"label": T.t("module.cipher.name"), "action": Game.open.bind("cipher")}
	return {}


## Короткий диегетический листок утренней сводки после ночного/воскресного доклада.
static func _morning_summary(events: Array) -> Control:
	var lines: Array = []
	var new_cables := 0
	var new_tasks := 0
	for e in events:
		var t: String = e.get("type", "")
		if t == "cable_delivered":
			new_cables += 1
			continue
		if t == "task_arrived":
			new_tasks += 1
			continue
		if t in ["phase_changed", "report_submitted"]:
			continue
		var txt := Overlays._event_text(e)
		if txt != "":
			lines.append("• " + txt)
	if new_cables > 0:
		lines.append("• %s: %d" % [T.t("inbox.name"), new_cables])
	if new_tasks > 0:
		lines.append("• %s: %d" % [T.t("inbox.folder.tasks"), new_tasks])
	if lines.is_empty():
		return null
	var p := Style.panel(Style.PAPER, 12, Color(Style.INK, 0.35), 1)
	Style.paper(p, "form")
	p.name = "morning-summary"
	# Координаты относительно Calendar (352, 26) -> (956, 304) в зоне лампы над финансами/магнитофоном.
	p.position = Vector2(604, 278)
	p.custom_minimum_size = Vector2(590, 0)
	p.z_index = 1
	var v := Style.vbox(6)
	var head := Style.hbox(8)
	head.add_child(Style.label(T.t("analyst.title").to_upper() + " · " + T.t("calendar.week", {"week": Game.state.week}), Style.form(true), 15, Style.STAMP_RED, false))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	var open_an := Style.paper_button(T.t("analyst.open"), "morning-summary-analyst")
	open_an.add_theme_font_size_override("font_size", 13)
	open_an.pressed.connect(Game.toggle_analyst)
	head.add_child(open_an)
	var ok_b := Style.paper_button(T.t("help.ok"), "morning-summary-close")
	ok_b.add_theme_font_size_override("font_size", 13)
	ok_b.pressed.connect(Game.dismiss_morning_summary)
	head.add_child(ok_b)
	v.add_child(head)
	v.add_child(Style.hline(Color(Style.INK, 0.2)))
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(564, mini(156, lines.size() * 24 + 8))
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var lv := Style.vbox(3)
	for line in lines.slice(0, 12):
		lv.add_child(Style.para(line, 548, Style.mono(), 13, Style.INK))
	sc.add_child(lv)
	v.add_child(sc)
	p.add_child(v)
	return p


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
	return h + 5.0 * maxi(0, c.get_child_count() - 1)


static func _sheet_box() -> StyleBoxFlat:
	var sb := Style.box(Style.PAPER_LIGHT, Style.STAMP_RED, 0, 0, 12)
	sb.border_width_top = 10
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 8
	return sb


## Напоминание о делах, срок которых истекает на этой неделе (задания Центра, резолюции, письма, директивы).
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
	if not Decisions.pending(s, c).is_empty():
		items.append(T.t("inbox.folder.decisions"))
	if items.is_empty():
		return ""
	return "%s: %s." % [T.t("inbox.folder.new"), ", ".join(items)]
