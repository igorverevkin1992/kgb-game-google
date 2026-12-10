class_name MapModule
## Оперативная карта Вашингтона и Северной Вирджинии (GDD, Блок 3, модуль 1).
## День — выбор операции и прокладка проверочного маршрута из трёх бытовых точек.
## Вечер — выезд: «Сбор» (точка за точкой) → «Вердикт» с блокнотом сравнения примет → итог.

const PANEL_W := 420.0
const VERDICT_W := 680.0


static func build() -> Control:
	var s: Dictionary = Game.state
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(ModuleView.header(T.t("module.map.name"), "%s · %s" % [T.t("phase." + s.phase), T.t("sdr.legend")]))

	var run: Dictionary = Game.sdr_run
	var draft: Dictionary = Game.map_draft
	var planning: bool = s.phase == "day" and draft.op_id != ""
	var running: bool = not run.is_empty() and run.result == "" and s.routes.has(run.op_id)
	var verdict_wide: bool = running and bool(run.get("verdict", false))
	var route: Array = s.routes[run.op_id].stops if running else (draft.stops if planning else [])
	var target_id := ""
	if not run.is_empty():
		target_id = Campaign.op_by_id(Game.content, run.op_id).get("location", {}).get("site_id", "")
	elif planning:
		target_id = Campaign.op_by_id(Game.content, draft.op_id).location.site_id

	var canvas := MapCanvas.new(route, target_id, planning and run.is_empty(), run.step if running else -1,
		Signals.sog_marks(s.risks.sog_heat), s.site_visits.keys(), Game.map_zoom)
	canvas.position = Vector2(24, 70)
	if canvas.topo == null:
		Style.paper(canvas)
	canvas.stop_clicked.connect(_toggle_stop)
	root.add_child(canvas)
	if canvas.topo != null:
		# Масштаб: общая карта или центр города (там точки Джорджтауна, Арлингтона и центра).
		var zr := Style.hbox(8)
		zr.position = Vector2(24, 712)
		for z in ["region", "center"]:
			var cur: bool = Game.map_zoom == z
			var zb := Style.button(T.t("map.zoom." + z), "map-zoom-" + z, Style.INK if cur else Style.PAPER_LIGHT,
				Style.PAPER_LIGHT if cur else Color(0, 0, 0, 0.55), Color(Style.PAPER, 0.7), 14)
			zb.pressed.connect(Game.set_map_zoom.bind(z))
			zr.add_child(zb)
		root.add_child(zr)

	var pw: float = VERDICT_W if verdict_wide else PANEL_W
	var px_pos: float = (1572.0 - pw - 16.0) if verdict_wide else 1088.0
	var right_wrap: Control
	var right_col := Style.vbox(8)
	if verdict_wide:
		var backdrop := Style.panel(Color(0.06, 0.055, 0.05, 0.96), 12, Color(Style.PAPER, 0.45), 1)
		var sb := backdrop.get_theme_stylebox("panel") as StyleBoxFlat
		sb.shadow_color = Color(0, 0, 0, 0.6)
		sb.shadow_size = 16
		backdrop.position = Vector2(px_pos - 12, 64)
		backdrop.size = Vector2(pw + 40, 682)
		right_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
		backdrop.add_child(right_col)
		right_wrap = backdrop
	else:
		right_col.position = Vector2(px_pos, 70)
		right_col.size = Vector2(pw + 16, 670)
		right_wrap = right_col

	var scroll := ScrollContainer.new()
	scroll.name = "map-panel-scroll"
	scroll.set_meta("scroll_key", "map-panel")
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var panel := Style.vbox(10)
	panel.name = "map-panel"
	panel.custom_minimum_size.x = pw
	var sticky_footer: Control = null
	if not run.is_empty():
		_run_panel(panel, run, pw)
	elif s.phase == "day":
		sticky_footer = _plan_panel(panel, canvas)
	elif s.phase == "evening":
		panel.add_child(_situation_block())
		panel.add_child(_h3(T.t("sdr.evening.title")))
		if s.planned_ops.is_empty():
			panel.add_child(_note(T.t("sdr.evening.none")))
		_planned(panel, false, true)
	else:
		panel.add_child(_note(T.t("sdr.idle")))
		_planned(panel, false, false)
	scroll.add_child(panel)
	right_col.add_child(scroll)
	if sticky_footer != null:
		right_col.add_child(sticky_footer)
	root.add_child(right_wrap)
	return root


static func _toggle_stop(id: String) -> void:
	var d: Dictionary = Game.map_draft
	var stops: Array = d.stops.duplicate()
	if stops.has(id):
		stops.erase(id)
	elif stops.size() < 3:
		stops.append(id)
	Game.set_map_draft(d.op_id, stops)


static func _h3(text: String) -> Label:
	return Style.label(text.to_upper(), Style.form(true), 19, Style.PAPER_LIGHT)


static func _note(text: String, w := PANEL_W) -> Label:
	return Style.para(text, w, Style.mono(), 13, Color(Style.PAPER, 0.75))


static func _site_name(id: String) -> String:
	var s = MapGeo.site(Game.content, id)
	return T.loc(s.name) if s != null else id


static func _issue_text(issue: Dictionary) -> String:
	match issue.kind:
		"few_districts":
			# Три точки маршрута: замечание бывает только при одном или двух районах.
			return T.t("sdr.warn.fewDistricts", {"districts": T.t("sdr.districts.one" if int(issue.districts) <= 1 else "sdr.districts.two")})
		"outside_zone":
			return T.t("sdr.warn.outsideZone", {"name": _site_name(issue.site_id)})
	return T.t("sdr.warn.invalid")


## Дополнительная наружка за повтор места и выезд за 25 миль (совпадает с движком в campaign.gd).
static func _extra_heat_parts(s: Dictionary, c: Dictionary, op: Dictionary, stops: Array) -> Array:
	var out: Array = []
	var b: Dictionary = c.balance.sog_heat
	var out_delta := int(b.outside_25_mile_zone)
	for id in stops:
		var st = MapGeo.site(c, id)
		if st != null and not MapGeo.within_zone(c, st):
			out.append({"label": "За 25 милями: " + T.loc(st.name).get_slice(",", 0), "delta": out_delta})
	var target_id: String = op.get("location", {}).get("site_id", "")
	var target = MapGeo.site(c, target_id)
	if target != null and not MapGeo.within_zone(c, target):
		out.append({"label": "Цель за 25 милями", "delta": out_delta})
	if not op.has("meeting_dialog") and target_id != "":
		var visits := int(s.site_visits.get(target_id, 0))
		if visits > 0:
			out.append({"label": "Повтор места (%d-й раз)" % (visits + 1), "delta": int(b.site_reuse_per_use) * visits})
	return out


## Суммарная дельта активной обстановки для района и выбранного времени выхода.
static func _district_situation_delta(s: Dictionary, c: Dictionary, did: String, time: String) -> int:
	var total := 0
	for a in Paperwork.active_situations(s, c):
		var sit: Dictionary = a.situation
		if String(sit.get("time", "")) != "" and sit.time != time:
			continue
		var only: Array = sit.get("districts", [])
		if not only.is_empty() and only.has(did):
			total += int(sit.sog_heat)
	return total


static func _plan_panel(panel: VBoxContainer, canvas: MapCanvas) -> Control:
	var s: Dictionary = Game.state
	var draft: Dictionary = Game.map_draft
	var ops := Campaign.available_ops(s, Game.content)
	# Встречи с кандидатами и агентами в лимит выходов недели не входят.
	var limit: bool = s.planned_ops.filter(func(id): return not Meeting.is_exit(id)).size() >= int(Game.content.balance.ops.per_week)
	panel.add_child(_situation_block())
	panel.add_child(_h3(T.t("sdr.plan.title")))
	if ops.is_empty():
		panel.add_child(_note(T.t("map.noOps")))
	else:
		panel.add_child(_note(T.t("map.opExpense", {"usd": Fmt.usd(int(Game.content.balance.finance.op_expense_usd)), "fund": Fmt.usd(maxi(0, Campaign.free_fund(s, Game.content)))})))
	for op in ops:
		var cur: bool = op.op_id == draft.op_id
		var sched := _schedule_note(op)
		var b := Style.button("%s\n%s%s" % [T.loc(op.title), _site_name(op.location.site_id), ("\n" + sched) if sched != "" else ""], "op-" + op.op_id, Style.PAPER,
			Color(Style.OCHRE, 0.22) if cur else Color(0, 0, 0, 0.25), Style.OCHRE if cur else Color(Style.PAPER, 0.55), 13)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size.x = PANEL_W
		b.disabled = limit and not Meeting.is_exit(op.op_id)
		var oid: String = op.op_id
		b.pressed.connect(func():
			if Game.map_draft.get("op_id", "") != oid:
				Game.set_map_draft(oid, []))
		panel.add_child(b)
	if limit:
		panel.add_child(_note(T.t("sdr.plan.limit", {"n": Game.content.balance.ops.per_week})))
	var footer: Control = null
	if draft.op_id != "" and ops.any(func(o): return o.op_id == draft.op_id):
		var builder := Style.vbox(8)
		builder.name = "route-builder"
		builder.add_child(_note(T.t("sdr.plan.hint")))
		for i in 3:
			if i < draft.stops.size():
				var st_id: String = draft.stops[i]
				var st = MapGeo.site(Game.content, st_id)
				var txt := "%d.  %s  [убрать]\n     %s · %s" % [i + 1, T.loc(st.name), T.loc(Game.content.map.districts[st.district]), T.loc(st.get("cover_reason", {"ru": ""}))]
				var sb := Style.button(txt, "route-slot-%d" % (i + 1), Style.PAPER, Color(Style.OCHRE, 0.14), Color(Style.OCHRE, 0.6), 13)
				sb.alignment = HORIZONTAL_ALIGNMENT_LEFT
				sb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				sb.custom_minimum_size.x = PANEL_W
				sb.tooltip_text = "Нажмите, чтобы убрать точку из маршрута"
				sb.mouse_entered.connect(canvas.set_hovered.bind(st_id))
				sb.mouse_exited.connect(canvas.set_hovered.bind(""))
				sb.pressed.connect(_toggle_stop.bind(st_id))
				builder.add_child(sb)
			else:
				var txt := "%d.  %s" % [i + 1, T.t("sdr.plan.empty")]
				builder.add_child(Style.label(txt, Style.form(), 15, Color(Style.PAPER, 0.5)))
		var analysis := MapGeo.analyze_route(Game.content, draft.stops)
		if draft.stops.size() == 3 and not analysis.warnings.is_empty():
			var warn := Style.panel(Color(Style.STAMP_RED, 0.25), 10)
			warn.name = "route-warnings"
			var wv := Style.vbox(4)
			for w in analysis.warnings:
				wv.add_child(Style.para("• " + _issue_text(w), PANEL_W - 24, Style.mono(), 13, Style.PAPER))
			warn.add_child(wv)
			builder.add_child(warn)
		builder.add_child(_time_picker(draft))
		builder.add_child(_executor(draft))
		# Список бытовых точек по районам (цвет — как у булавок на карте).
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 4)
		var sel_time: String = draft.get("time", "day")
		var full: bool = draft.stops.size() >= 3
		for did in Game.content.map.districts:
			var stops: Array = Game.content.map.sites.filter(func(x): return x.role == "stop" and x.district == did)
			if stops.is_empty():
				continue
			var col := Style.vbox(4)
			col.custom_minimum_size.x = (PANEL_W - 10) / 2
			var head := Style.hbox(6)
			var sw := ColorRect.new()
			sw.color = MapCanvas.district_color(did)
			sw.custom_minimum_size = Vector2(10, 10)
			sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			head.add_child(sw)
			head.add_child(Style.label(T.loc(Game.content.map.districts[did]), Style.form(true), 14, Color(Style.PAPER, 0.85)))
			var sdelta := _district_situation_delta(s, Game.content, did, sel_time)
			if sdelta != 0:
				head.add_child(Style.label(Fmt.signed(sdelta), Style.mono(), 12, Color("#f2b994") if sdelta > 0 else Color("#b9d99a")))
			col.add_child(head)
			for st in stops:
				var idx: int = draft.stops.find(st.site_id)
				var dim_stop: bool = full and idx < 0
				var b := Style.button(("[%d] " % (idx + 1) if idx >= 0 else "") + T.loc(st.name), "stop-" + st.site_id,
					Color(Style.PAPER, 0.5) if dim_stop else Style.PAPER,
					Color(Style.OCHRE, 0.28) if idx >= 0 else Color(0, 0, 0, 0.25),
					Style.OCHRE if idx >= 0 else Color(Style.PAPER, 0.22 if dim_stop else 0.45), 12)
				b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				b.custom_minimum_size.x = (PANEL_W - 10) / 2
				var sid: String = st.site_id
				b.mouse_entered.connect(canvas.set_hovered.bind(sid))
				b.mouse_exited.connect(canvas.set_hovered.bind(""))
				b.pressed.connect(_toggle_stop.bind(sid))
				col.add_child(b)
			grid.add_child(col)
		builder.add_child(grid)
		panel.add_child(builder)

		# Закреплённый нижний футер с «Утвердить маршрут» и «Сбросить».
		var fbox := Style.panel(Color(0.08, 0.075, 0.065, 0.92), 10, Color(Style.PAPER, 0.35), 1)
		fbox.custom_minimum_size.x = PANEL_W
		var fv := Style.vbox(6)
		var cost := Campaign.cost_error(s, Game.content, -int(Game.content.balance.finance.op_expense_usd))
		if cost != "":
			fv.add_child(Style.para(cost, PANEL_W - 20, Style.mono(), 12, Color("#e2a27f")))
		var actions := Style.hbox(8)
		var ready: bool = analysis.blocking.is_empty() and cost == ""
		var confirm := Style.button(T.t("sdr.plan.confirm"), "confirm-route", Style.PAPER,
			Color("#3d5a32") if ready else Color(0, 0, 0, 0.25), Style.OCHRE if ready else Color(Style.PAPER, 0.5), 13)
		confirm.disabled = not ready
		confirm.pressed.connect(func():
			var stops: Array = Game.map_draft.stops.duplicate()
			var op_id: String = Game.map_draft.op_id
			var who: String = Game.map_draft.get("operative", Delegation.RESIDENT)
			var time: String = Game.map_draft.get("time", "day")
			Game.dispatch({"type": "plan_op", "op_id": op_id, "route": stops, "operative": who, "time": time})
			if Game.last_error == "":
				Game.set_map_draft("", []))
		actions.add_child(confirm)
		var reset := Style.button(T.t("sdr.plan.reset"), "reset-route")
		reset.disabled = draft.stops.is_empty()
		reset.pressed.connect(Game.set_map_draft.bind(draft.op_id, []))
		actions.add_child(reset)
		fv.add_child(actions)
		fbox.add_child(fv)
		footer = fbox
	_planned(panel, true, false)
	return footer


static func _planned(panel: VBoxContainer, cancellable: bool, departable: bool) -> void:
	var s: Dictionary = Game.state
	if s.planned_ops.is_empty():
		return
	var box := Style.vbox(8)
	box.name = "planned-ops"
	box.add_child(Style.hline(Color(Style.PAPER, 0.3)))
	box.add_child(_h3(T.t("sdr.planned")))
	for id in s.planned_ops:
		var op := Campaign.op_by_id(Game.content, id)
		var rstops: Array = s.routes.get(id, {}).get("stops", [])
		var stops: Array = rstops.map(func(x): return _site_name(x).get_slice(",", 0))
		box.add_child(Style.label(T.loc(op.title), Style.mono(), 14, Style.PAPER_LIGHT))
		box.add_child(Style.para(" — ".join(stops), PANEL_W, Style.form(), 14, Color(Style.PAPER, 0.75)))
		var ptime: String = s.routes.get(id, {}).get("time", "day")
		var heat := Paperwork.exit_heat(s, Game.content, op, rstops, ptime)
		var extra_total := 0
		for ep in _extra_heat_parts(s, Game.content, op, rstops):
			extra_total += int(ep.delta)
		var tl := Style.para(T.t("sdr.time.planned", {"time": T.t("sdr.time." + ptime), "heat": Fmt.signed(int(heat.total) + extra_total)}), PANEL_W, Style.mono(), 13, Color("#e9d8a6"))
		tl.name = "planned-time-" + id
		box.add_child(tl)
		var who: String = s.routes.get(id, {}).get("operative", Delegation.RESIDENT)
		if who != Delegation.RESIDENT:
			box.add_child(Style.para(T.t("sdr.executor.assigned", {"name": T.loc(Delegation.operative(Game.content, who).name),
				"p": int(round(Delegation.notice_chance(Game.content, who, s.routes[id].stops, s) * 100))}), PANEL_W, Style.mono(), 13, Color("#e9d8a6")))
		if op.get("drop") != null:
			box.add_child(Style.para(T.t("sdr.drop", {"code": op.drop.codename, "signal": T.loc(op.drop.signal), "container": T.loc(op.drop.container)}), PANEL_W, Style.mono(), 12, Color(Style.PAPER, 0.7)))
		if cancellable:
			var c := Style.button(T.t("sdr.cancel"), "cancel-" + id)
			c.pressed.connect(Game.dispatch.bind({"type": "cancel_op", "op_id": id}))
			box.add_child(c)
		if departable and who != Delegation.RESIDENT and s.meeting == null:
			var rb := Style.button(T.t("sdr.executor.report", {"name": T.loc(Delegation.operative(Game.content, who).name).get_slice(" — ", 0)}), "report-" + id, Style.PAPER, Color("#3d5a32"), Style.PAPER)
			rb.pressed.connect(_resolve.bind({"op_id": id, "step": 3, "verdict": false, "marks": [], "result": "", "delegated": true}, "auto"))
			box.add_child(rb)
		elif departable and s.meeting == null:
			var d := Style.button(T.t("sdr.depart"), "depart-" + id, Style.PAPER, Color("#3d5a32"), Style.PAPER)
			d.pressed.connect(Game.set_sdr_run.bind({"op_id": id, "step": 1, "verdict": false, "marks": [], "result": ""}))
			box.add_child(d)
	panel.add_child(box)


## Текст приметы; у сменившего одежду — своё описание на каждой точке.
static func _cue_text(tag: String, stop := 0) -> String:
	for c in Game.content.cues:
		if c.tag == tag:
			var vs: Array = c.get("variants", [])
			return T.loc(vs[stop % vs.size()]) if not vs.is_empty() else T.loc(c.text)
	return tag


## Графики наружки от агента в ФБР: видно, будет ли хвост на этом выходе.
static func _schedule_note(op: Dictionary) -> String:
	if op.has("meeting_dialog"):
		var mole := int(Game.content.balance.meeting.get("exit_tail_mole_hunt", 15))
		if Game.state.flags.has("treasury_audit"):
			mole = int(round(mole * float(Game.content.balance.treasury.audit_mole_hunt_multiplier)))
		return T.t("sdr.meeting.chance", {"p": Meeting.exit_tail_chance(Game.state, Game.content), "mole": mole})
	var s: Dictionary = Game.state
	var src := ""
	for t in Game.content.targets:
		if t.get("perks", []).has("sog_schedule") and s.targets[t.target_id].recruited and not s.targets[t.target_id].lost:
			src = T.loc(t.name)
	if src == "":
		return T.t("sdr.blind.locked") if op.sdr.get("blind_window", false) else ""
	if Campaign.blind_window(s, op, Game.content):
		return T.t("sdr.schedule.blind", {"name": src})
	return T.t("sdr.schedule.tail" if Campaign.tail_present(s, op, Game.content) else "sdr.schedule.clean", {"name": src})


## Кто идёт: резидент сам (проверочный маршрут вручную) или подчинённый (с видимой вероятностью).
static func _executor(draft: Dictionary) -> Control:
	var s: Dictionary = Game.state
	var c: Dictionary = Game.content
	var who: String = draft.get("operative", Delegation.RESIDENT)
	var box := Style.vbox(6)
	box.name = "executor"
	box.add_child(Style.label(T.t("sdr.executor.title").to_upper(), Style.form(true), 14, Color(Style.PAPER, 0.8)))
	# На личные встречи заместитель резидента ходит сам; подчинённым — тайники и разведка места.
	if Campaign.op_by_id(c, draft.op_id).get("type", "") == "personal_meeting":
		var only := _note(T.t("sdr.executor.personal"))
		only.name = "executor-personal"
		box.add_child(only)
		return box
	var busy := {}
	for id in s.planned_ops:
		busy[str(s.routes.get(id, {}).get("operative", Delegation.RESIDENT))] = true
	var self_on: bool = who == Delegation.RESIDENT
	var sb := Style.button(T.t("sdr.executor.self"), "executor-" + Delegation.RESIDENT, Style.INK if self_on else Style.PAPER,
		Style.PAPER if self_on else Color(0, 0, 0, 0.25), Color(Style.PAPER, 0.5), 12)
	sb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sb.custom_minimum_size.x = PANEL_W
	sb.pressed.connect(Game.set_map_operative.bind(Delegation.RESIDENT))
	box.add_child(sb)
	if Delegation.unlocked(s, c):
		for o in c.get("operatives", []):
			var oid: String = o.operative_id
			var reason := ""
			if Delegation.is_out(s, oid):
				reason = "выбыл из резидентуры"
			elif Delegation.away_until(s, oid) > 0:
				reason = "в отпуске до нед. %d" % Delegation.away_until(s, oid)
			elif busy.has(oid):
				reason = "занят на другом выходе"
			if reason != "":
				var db := Style.button("%s — %s" % [T.loc(o.name), reason], "executor-unavail-" + oid, Color(Style.PAPER, 0.5), Color(0, 0, 0, 0.18), Color(Style.PAPER, 0.25), 12)
				db.disabled = true
				db.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				db.custom_minimum_size.x = PANEL_W
				box.add_child(db)
			else:
				var p := int(round(Delegation.notice_chance(c, oid, draft.stops, s) * 100))
				var label := T.t("sdr.executor.other", {"name": T.loc(o.name), "p": p})
				var penalties: Array = []
				var districts := {}
				for sid in draft.stops:
					var st = MapGeo.site(c, sid)
					if st != null:
						districts[st.district] = true
				if draft.stops.size() > 0 and districts.size() < int(c.balance.sdr.min_districts_for_double_sighting):
					penalties.append("мало районов −%d%%" % int(round(float(c.balance.delegation.few_districts_penalty) * 100)))
				if s.flags.has("tired_" + oid):
					penalties.append("устал −%d%%" % int(round(float(c.balance.delegation.get("tired_penalty", 0.15)) * 100)))
				if not penalties.is_empty():
					label += " (" + ", ".join(penalties) + ")"
				var on: bool = who == oid
				var b := Style.button(label, "executor-" + oid, Style.INK if on else Style.PAPER, Style.PAPER if on else Color(0, 0, 0, 0.25), Color(Style.PAPER, 0.5), 12)
				b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				b.custom_minimum_size.x = PANEL_W
				b.pressed.connect(Game.set_map_operative.bind(oid))
				box.add_child(b)
	if not Delegation.unlocked(s, c):
		box.add_child(_note(T.t("sdr.executor.locked", {"n": c.balance.delegation.unlock_after_personal_ops, "k": int(s.get("personal_ops", 0))})))
	elif who != Delegation.RESIDENT:
		box.add_child(_note(T.loc(Delegation.operative(c, who).bio)))
	return box


static func _resolve(run: Dictionary, decision: String) -> void:
	Game.dispatch({"type": "resolve_op", "op_id": run.op_id, "decision": decision})
	if Game.last_error != "":
		return
	# Маршрут чист — встреча на месте: сразу беседа на «Тембре» (запись идёт).
	if Game.state.meeting != null:
		Game.sdr_run = {}
		Game.open("dialog")
		return
	var r: Dictionary = run.duplicate()
	r.result = Game.state.op_results.get(run.op_id, "")
	Game.set_sdr_run(r)


static func _toggle_mark(key: String) -> void:
	var r: Dictionary = Game.sdr_run.duplicate(true)
	if r.marks.has(key):
		r.marks.erase(key)
	else:
		r.marks.append(key)
	Game.set_sdr_run(r)


static func _run_panel(panel: VBoxContainer, run: Dictionary, pw := PANEL_W) -> void:
	var s: Dictionary = Game.state
	var op := Campaign.op_by_id(Game.content, run.op_id)
	var target_name := _site_name(op.location.site_id).get_slice(",", 0)

	if run.result != "":
		var res := Style.panel(Style.PAPER, 16)
		res.name = "sdr-result"
		res.set_meta("result", "aborted" if run.result == "aborted" else "done")
		var v := Style.vbox(8)
		var aborted: bool = run.result == "aborted"
		v.add_child(Style.label(T.t("sdr.result.aborted" if aborted else "sdr.result.done").to_upper(), Style.form(true), 20, Style.INK))
		v.add_child(Style.para(T.t("sdr.result.abortedText") if aborted else T.t("sdr.result.doneText", {"name": target_name}), pw - 32, Style.mono(), 14, Style.INK))
		var got_board := false
		var got_package := false
		for e in Game.last_events:
			if e.type == "operative_report":
				v.add_child(Style.para(T.t("sdr.executor.noticed" if e.noticed else "sdr.executor.notNoticed", {"name": T.loc(Delegation.operative(Game.content, e.operative).name)}), pw - 32, Style.mono(), 13, Style.INK))
			elif e.type == "contact_established":
				v.add_child(Style.para("• " + T.t("event.contact_established", {"name": T.loc(Campaign.target_by_id(Game.content, e.target_id).name)}), pw - 32, Style.mono(), 13, Style.STAMP_RED))
			elif e.type == "clue_found":
				got_board = true
				v.add_child(Style.para("• " + T.t("event.clue_found", {"name": T.loc(Campaign.clue_by_id(Game.content, e.clue_id).title)}), pw - 32, Style.mono(), 13, Style.INK))
			elif e.type == "target_unlocked":
				got_board = true
				v.add_child(Style.para("• " + T.t("event.target_unlocked", {"name": T.loc(Campaign.target_by_id(Game.content, e.target_id).name)}), pw - 32, Style.mono(), 13, Style.STAMP_RED))
			elif e.type == "package_received":
				got_package = true
				v.add_child(Style.para("• " + T.t("event.package_received"), pw - 32, Style.mono(), 13, Style.STAMP_RED))
		var btns := Style.flow(8)
		var done := Style.paper_button(T.t("sdr.backToMap"), "sdr-done")
		done.pressed.connect(Game.set_sdr_run.bind({}))
		btns.add_child(done)
		if got_board and Game.act() >= Modules.unlock_act("mice"):
			var to_board := Style.paper_button("К доске [2]", "sdr-to-board")
			to_board.pressed.connect(func():
				Game.sdr_run = {}
				Game.open("mice"))
			btns.add_child(to_board)
		if got_package:
			var to_pkg := Style.paper_button("К пакету [7]", "sdr-to-package")
			to_pkg.pressed.connect(func():
				Game.sdr_run = {}
				Game.inbox_selected = PackageView.ITEM
				Game.open("inbox"))
			btns.add_child(to_pkg)
		v.add_child(btns)
		res.add_child(v)
		panel.add_child(res)
		return

	if not s.routes.has(run.op_id):
		return
	var route: Dictionary = s.routes[run.op_id]

	if run.verdict:
		var box := Style.vbox(10)
		box.name = "sdr-verdict"
		box.add_child(_h3(T.t("sdr.verdict.title")))
		box.add_child(_note(T.t("sdr.verdict.hint"), pw))
		var book := Style.panel(Style.PAPER_LIGHT, 14)
		var cols := Style.hbox(12)
		cols.name = "sdr-notebook"
		var col_w: float = (pw - 56.0) / 3.0
		for i in route.stops.size():
			var col := Style.vbox(6)
			col.custom_minimum_size.x = col_w
			col.add_child(Style.para("%d. %s" % [i + 1, _site_name(route.stops[i]).get_slice(",", 0)], col_w, Style.form(true), 14, Color(Style.INK, 0.85)))
			for tag in route.observations[i]:
				var key := "%d:%s" % [i + 1, tag]
				var marked: bool = run.marks.has(key)
				var cleared: bool = route.get("cleared", []).has(tag)
				var b := Style.button(_cue_text(tag, i) + ("\n" + T.t("sdr.radio.cleared") if cleared else ""), "note-%d-%s" % [i + 1, tag], Color(Style.INK, 0.55) if cleared else Style.INK,
					Color(Style.THREAD_RED, 0.12) if marked else Color(0, 0, 0, 0.03), Style.THREAD_RED if marked else Color(Style.INK, 0.18), 13)
				(b.get_theme_stylebox("normal") as StyleBoxFlat).set_border_width_all(2 if marked else 1)
				(b.get_theme_stylebox("normal") as StyleBoxFlat).set_corner_radius_all(12)
				b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				b.custom_minimum_size.x = col_w
				b.set_meta("cue", tag)
				b.set_meta("marked", marked)
				b.pressed.connect(_toggle_mark.bind(key))
				col.add_child(b)
			cols.add_child(col)
		book.add_child(cols)
		box.add_child(book)
		var vrow := Style.flow(10)
		var clean := Style.button(T.t("sdr.verdict.clean", {"name": target_name}), "sdr-verdict-clean", Style.PAPER, Color("#3d5a32"), Style.PAPER)
		clean.pressed.connect(_resolve.bind(run, "continue"))
		vrow.add_child(clean)
		var tail := Style.button(T.t("sdr.verdict.tail"), "sdr-verdict-tail", Color("#f0b8ad"), Color(Style.STAMP_RED, 0.25), Color("#c96a5c"))
		tail.pressed.connect(_resolve.bind(run, "abort"))
		vrow.add_child(tail)
		var back := Style.button(T.t("sdr.verdict.back"), "sdr-verdict-back")
		back.pressed.connect(func():
			var r: Dictionary = Game.sdr_run.duplicate(true)
			r.verdict = false
			Game.set_sdr_run(r))
		vrow.add_child(back)
		box.add_child(vrow)
		panel.add_child(box)
		return

	# «Сбор»: карточки наблюдений всплывают точка за точкой; клик по карточке сразу обводит примету.
	var box := Style.vbox(10)
	box.name = "sdr-run"
	box.add_child(_h3(T.loc(op.title)))
	box.add_child(_note(T.t("sdr.run.rule")))
	for i in run.step:
		var st = MapGeo.site(Game.content, route.stops[i])
		var stop := Style.panel(Color(Style.OCHRE, 0.14) if i == run.step - 1 else Color(0, 0, 0, 0), 10)
		stop.name = "sdr-stop-%d" % (i + 1)
		var v := Style.vbox(6)
		v.add_child(Style.label("%d. %s" % [i + 1, T.loc(st.name)], Style.form(true), 15, Style.PAPER_LIGHT))
		v.add_child(Style.label(T.loc(st.get("cover_reason", {"ru": ""})), Style.form(), 13, Color(Style.PAPER, 0.65)))
		var cards := HFlowContainer.new()
		cards.add_theme_constant_override("h_separation", 6)
		cards.add_theme_constant_override("v_separation", 6)
		for tag in route.observations[i]:
			var key := "%d:%s" % [i + 1, tag]
			var marked: bool = run.marks.has(key)
			var cleared: bool = route.get("cleared", []).has(tag)
			var label := _cue_text(tag, i) + ("\n" + T.t("sdr.radio.cleared") if cleared else "")
			var card := Style.button(label, ("card-cleared-" if cleared else "card-") + tag,
				Color(Style.INK, 0.55) if cleared else Style.INK,
				Color("#f5e3dc") if marked else Style.PAPER_LIGHT,
				Style.THREAD_RED if marked else Color(Style.INK, 0.28), 13)
			(card.get_theme_stylebox("normal") as StyleBoxFlat).set_border_width_all(2 if marked else 1)
			card.set_meta("cue", tag)
			card.set_meta("marked", marked)
			card.tooltip_text = "Щёлкните, чтобы пометить примету в блокноте"
			card.pressed.connect(_toggle_mark.bind(key))
			cards.add_child(card)
		v.add_child(cards)
		stop.add_child(v)
		box.add_child(stop)
	var actions := Style.vbox(8)
	if run.step < 3:
		var nb := Style.button(T.t("sdr.run.next"), "sdr-next", Style.PAPER, Color("#3d5a32"), Style.PAPER)
		nb.pressed.connect(func():
			var r: Dictionary = Game.sdr_run.duplicate(true)
			r.step += 1
			Game.set_sdr_run(r))
		actions.add_child(nb)
	else:
		var vb := Style.button(T.t("sdr.run.toVerdict"), "sdr-to-verdict", Style.PAPER, Color("#3d5a32"), Style.PAPER)
		vb.pressed.connect(func():
			var r: Dictionary = Game.sdr_run.duplicate(true)
			r.verdict = true
			Game.set_sdr_run(r))
		actions.add_child(vb)
	var ab := Style.button(T.t("sdr.run.abort"), "sdr-abort", Color("#f0b8ad"), Color(Style.STAMP_RED, 0.22), Color("#c96a5c"))
	ab.pressed.connect(_resolve.bind(run, "abort"))
	actions.add_child(ab)
	box.add_child(actions)
	panel.add_child(box)


## «Обстановка»: что из документов недели меняет наружку за выход (с источником и сроком)
## и работает ли радиоконтроль.
static func _situation_block() -> Control:
	var s: Dictionary = Game.state
	var c: Dictionary = Game.content
	var box := Style.panel(Color(0, 0, 0, 0.35), 10, Color(Style.PAPER, 0.3), 1)
	box.name = "situation"
	var v := Style.vbox(5)
	v.add_child(Style.label(T.t("sdr.situation.title").to_upper(), Style.form(true), 15, Style.PAPER_LIGHT))
	var base: Array = []
	for t in Paperwork.TIMES:
		base.append("%s %s" % [T.t("sdr.time." + t), Fmt.signed(Paperwork.time_heat(c, t))])
	v.add_child(Style.para(T.t("sdr.situation.base", {"list": ", ".join(base)}), PANEL_W - 20, Style.mono(), 12, Color(Style.PAPER, 0.85)))
	var act := Paperwork.active_situations(s, c)
	if act.is_empty():
		v.add_child(Style.para(T.t("sdr.situation.none"), PANEL_W - 20, Style.mono(), 12, Color(Style.PAPER, 0.85)))
	for a in act:
		var sit: Dictionary = a.situation
		var where: Array = []
		for d in sit.get("districts", []):
			where.append(T.loc(c.map.districts[d]))
		var scope := ", ".join(where) if not where.is_empty() else T.t("sdr.situation.everywhere")
		if String(sit.get("time", "")) != "":
			scope += ", " + T.t("sdr.time." + sit.time)
		var line := Style.para(T.t("sdr.situation.line", {"note": T.loc(sit.note), "heat": Fmt.signed(int(sit.sog_heat)), "scope": scope,
			"until": a.until, "source": T.loc(a.cable.subject)}), PANEL_W - 20, Style.mono(), 12,
			Color("#f2b994") if int(sit.sog_heat) > 0 else Color("#b9d99a"))
		line.name = "situation-" + a.cable.cable_id
		v.add_child(line)
	var radio := Style.para(T.t("sdr.radio.on" if Paperwork.radio_on(s) else "sdr.radio.off"), PANEL_W - 20, Style.mono(), 12, Color(Style.PAPER, 0.85))
	radio.name = "radio-status"
	v.add_child(radio)
	box.add_child(v)
	return box


## Время выхода: три кнопки с наружкой за выход по этому маршруту (база + обстановка + зона/повтор).
static func _time_picker(draft: Dictionary) -> Control:
	var s: Dictionary = Game.state
	var op := Campaign.op_by_id(Game.content, draft.op_id)
	var cur: String = draft.get("time", "day")
	var extras := _extra_heat_parts(s, Game.content, op, draft.stops)
	var extra_sum := 0
	for ep in extras:
		extra_sum += int(ep.delta)
	var box := Style.vbox(6)
	box.name = "time-picker"
	box.add_child(Style.label(T.t("sdr.time.title").to_upper(), Style.form(true), 14, Color(Style.PAPER, 0.8)))
	var row := Style.hbox(6)
	var fixed: String = op.get("time", "")
	for t in Paperwork.TIMES:
		if fixed != "" and t != fixed:
			continue
		var heat := Paperwork.exit_heat(s, Game.content, op, draft.stops, t)
		var on: bool = t == cur
		var b := Style.button("%s\n%s" % [T.t("sdr.time." + t).capitalize(), T.t("sdr.time.heat", {"n": Fmt.signed(int(heat.total) + extra_sum)})], "time-" + t,
			Style.INK if on else Style.PAPER, Style.PAPER if on else Color(0, 0, 0, 0.25), Color(Style.PAPER, 0.5), 12)
		b.custom_minimum_size.x = (PANEL_W - 12) / 3
		b.pressed.connect(Game.set_map_time.bind(t))
		row.add_child(b)
	box.add_child(row)
	if fixed != "":
		box.add_child(_note(T.t("sdr.time.fixed", {"time": T.t("sdr.time." + fixed)})))
	var parts: Array = Paperwork.exit_heat(s, Game.content, op, draft.stops, cur).parts + extras
	for p in parts:
		box.add_child(Style.para("• %s: %s" % [p.label, Fmt.signed(int(p.delta))], PANEL_W, Style.mono(), 12,
			Color("#f2b994") if int(p.delta) > 0 else Color("#b9d99a")))
	if parts.is_empty():
		box.add_child(_note(T.t("sdr.time.neutral")))
	return box
