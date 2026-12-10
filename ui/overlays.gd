class_name Overlays
## Оверлеи поверх стола: сводка аналитика, служебная папка (сохранения и настройки), итог кампании.

const PANEL_W := 860.0


static func _overlay(name: String, close_on_click := true, on_close := Callable()) -> Array:
	var root := Control.new()
	root.name = name + "-overlay"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.03, 0.02, 0.74)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)
	# Длинный лист (настройки при крупном тексте) не помещается в 900 точек: оверлей прокручивается
	# целиком, лист стоит по центру экрана, пока помещается. Щелчок мимо листа закрывает оверлей.
	var sc := ScrollContainer.new()
	sc.name = name + "-scroll"
	sc.set_anchors_preset(Control.PRESET_FULL_RECT)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.set_meta("scroll_key", name + "-scroll")
	if close_on_click:
		var closer: Callable = on_close if on_close.is_valid() else Game.close
		sc.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: closer.call())
	root.add_child(sc)
	var center := CenterContainer.new()
	center.custom_minimum_size = Vector2(1600, 900)
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sc.add_child(center)
	var sb := Style.box(Style.PAPER, Color(0, 0, 0, 0), 0, 0, 44)
	sb.content_margin_left = 52
	sb.content_margin_right = 52
	sb.shadow_color = Color(0, 0, 0, 0.6)
	sb.shadow_size = 30
	var panel := PanelContainer.new()
	panel.name = name
	panel.add_theme_stylebox_override("panel", sb)
	Style.paper(panel, "form")
	var pad := MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_constant_override("margin_top", 24)
	pad.add_theme_constant_override("margin_bottom", 24)
	pad.add_child(panel)
	center.add_child(pad)
	var v := Style.vbox(10)
	v.custom_minimum_size.x = PANEL_W - 104
	panel.add_child(v)
	return [root, v, panel]


static func _title(v: VBoxContainer, title: String, stamp: String) -> void:
	var h := Style.hbox(12)
	h.add_child(Style.label(title.to_upper(), Style.form(true), 28, Style.INK))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(sp)
	h.add_child(Style.stamp(stamp))
	v.add_child(h)


static func _h3(text: String) -> Label:
	return Style.label(text.to_upper(), Style.form(true), 17, Style.INK)


static func _toggle_btn(on: bool, name: String) -> Button:
	return Style.button(T.t("settings.on") if on else T.t("settings.off"), name,
		Style.PAPER if on else Style.INK, Style.INK if on else Color(0, 0, 0, 0), Style.INK)


## Выбор уровня сложности для новой игры: три кнопки и описание выбранного уровня с числами.
static func difficulty_picker(width: float) -> VBoxContainer:
	var v := Style.vbox(6)
	v.name = "difficulty-picker"
	v.add_child(_h3(T.t("difficulty.title")))
	var row := Style.flow(8)
	for level in Difficulty.LEVELS:
		var on: bool = Game.new_difficulty == level
		var b := Style.button(T.t("difficulty.%s.name" % level), "difficulty-" + level, Style.PAPER if on else Style.INK,
			Style.INK if on else Color(0, 0, 0, 0), Style.INK, 15)
		b.pressed.connect(Game.set_new_difficulty.bind(level))
		row.add_child(b)
	v.add_child(row)
	var level := Game.new_difficulty
	var b: Dictionary = Difficulty.for_level(Game.content, level).balance
	var an: Dictionary = b.get("analysis", {})
	var nums := {"trust": int(b.start.centre_trust), "quiet": -int(b.sog_heat.quiet_week), "rejected": -int(an.get("rejected_trust", 0)),
		"mole": int(b.endings.triumph_mole_hunt_below), "control": int(b.endings.control_below)}
	var text := T.t("difficulty.%s.text" % level) + " " + T.t("difficulty.numbers" if nums.rejected > 0 else "difficulty.numbersFree", nums)
	var d := Style.para(text, width, Style.mono(), 13, Color(Style.INK, 0.8))
	d.name = "difficulty-text"
	v.add_child(d)
	v.add_child(Style.para(T.t("difficulty.fixed"), width, Style.mono(), 13, Color(Style.INK, 0.65)))
	return v


# ——— Сводка аналитика ———

static func analyst() -> Control:
	var o := _overlay("analyst", true, Game.toggle_analyst)
	var v: VBoxContainer = o[1]
	var s: Dictionary = Game.state
	var c: Dictionary = Game.content
	var w := PANEL_W - 104
	_title(v, T.t("analyst.title"), T.t("analyst.stamp"))
	# Задача фазы, срок и активные факторы обстановки.
	var act_def := Campaign.current_act_def(s, c)
	if not act_def.is_empty():
		var deadline := Cipher.act_deadline(s, c)
		var status_str := T.t("analyst.goalDone") if s.goal_reached else T.t("analyst.goalDue", {"due": deadline, "week": int(s.week)})
		var goal_box := Style.panel(Color(Style.INK, 0.06), 10, Color(Style.INK, 0.25), 1)
		goal_box.name = "analyst-goal"
		var gv := Style.vbox(4)
		gv.add_child(Style.para("%s «%s» · %s" % [Fmt.op_phase(s.act), T.loc(Campaign.act_text(s, act_def, "title")), status_str], w - 24, Style.form(true), 16, Style.INK))
		var mods: Array = []
		if s.flags.has(ArrestWindow.ANLACE_FLAG):
			mods.append("ФБР: опергруппа «Анлейс»")
		if s.flags.has(ArrestWindow.CASCADE_FLAG):
			mods.append("Лэнгли: «драконовские меры»")
		if int(s.risks.treasury) >= 100 or s.flags.has("treasury_audit"):
			mods.append("Проверка Минфина: поиск в Лэнгли ускорен вдвое")
		if not s.get("lies", []).is_empty():
			mods.append("Непроверенных приписок в докладах: %d" % s.lies.size())
		var fam_crisis := int(Family.cfg(c).crisis_below)
		if int(s.get("family", 60)) < fam_crisis + 15:
			mods.append("Семья: порог кризиса — ниже %d%%" % fam_crisis)
		if not mods.is_empty():
			gv.add_child(Style.para(T.t("analyst.activeFactors", {"list": " · ".join(mods)}), w - 24, Style.mono(), 13, Style.STAMP_RED))
		goal_box.add_child(gv)
		v.add_child(goal_box)
	for r in Campaign.RISKS:
		v.add_child(_bar("risk-" + r, T.t("risk." + r), s.risks[r], Campaign.risk_level(s.risks[r], c), T.t("risk.%s.at100" % r)))
	v.add_child(_bar("centre-trust", T.t("analyst.trust"), s.centre_trust, "trust", ""))
	var fam_val := int(s.get("family", 60))
	v.add_child(_bar("family", T.t("analyst.family"), fam_val, "trust", T.t("analyst.familyCrisis", {"n": int(Family.cfg(c).crisis_below)})))
	v.add_child(Style.label(T.t("analyst.fund", {"usd": Fmt.usd(s.fund_usd)}), Style.mono(), 14, Style.INK))
	var lv := Style.label(T.t("analyst.difficulty", {"level": T.t("difficulty.%s.name" % Difficulty.level_of(s))}), Style.mono(), 14, Style.INK)
	lv.name = "analyst-difficulty"
	v.add_child(lv)
	v.add_child(_h3(T.t("analyst.journal")))
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(w, 230)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var journal := Style.vbox(3)
	journal.name = "journal"
	var lines: Array = []
	var cable_names: Array = []
	var cable_week := 0
	var flush_cables := func(w_num: int):
		if not cable_names.is_empty():
			if cable_names.size() == 1:
				lines.append("%s  %s" % [T.t("calendar.week", {"week": w_num}), T.t("event.cable_delivered", {"name": cable_names[0]})])
			else:
				lines.append("%s  %s" % [T.t("calendar.week", {"week": w_num}), T.t("analyst.cablesBatch", {"n": cable_names.size(), "list": ", ".join(cable_names)})])
			cable_names.clear()
	for entry in s.log:
		if entry.event.get("type", "") == "cable_delivered":
			if not cable_names.is_empty() and int(entry.week) != cable_week:
				flush_cables.call(cable_week)
			cable_week = int(entry.week)
			cable_names.append(T.loc(Campaign.cable_by_id(c, entry.event.cable_id).subject))
			continue
		flush_cables.call(cable_week)
		var text := _event_text(entry.event)
		if text != "":
			lines.append("%s  %s" % [T.t("calendar.week", {"week": entry.week}), text])
	flush_cables.call(cable_week)
	lines.reverse()
	for line in lines.slice(0, 35):
		journal.add_child(Style.para(line, w - 16, Style.mono(), 13, Style.INK))
	sc.add_child(journal)
	v.add_child(sc)
	var frow := Style.hbox(12)
	var close := Style.paper_button("%s  [Esc]" % T.t("board.close"), "analyst-close")
	close.pressed.connect(Game.toggle_analyst)
	frow.add_child(close)
	v.add_child(frow)
	return o[0]


static func _bar(name: String, title: String, value: int, level: String, at100: String) -> Control:
	var col := Style.vbox(2)
	col.name = name
	var row := Style.hbox(10)
	var l := Style.label(title, Style.form(), 17, Style.INK, false)
	l.custom_minimum_size.x = 228
	row.add_child(l)
	var bar_w: float = PANEL_W - 104 - 238 - 118
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(bar_w, 18)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(Style.rect(Color(Style.INK, 0.14), Rect2(0, 0, bar_w, 18)))
	var color: Color = {"calm": Color("#5d6a49"), "warning": Style.OCHRE_DARK, "danger": Style.STAMP_RED, "trust": Color("#36546e")}[level]
	bar.add_child(Style.rect(color, Rect2(0, 0, bar_w * value / 100.0, 18)))
	if level != "trust":
		var th: Dictionary = Game.content.balance.thresholds
		bar.add_child(Style.rect(Style.OCHRE_DARK, Rect2(bar_w * th.warning / 100.0, -3, 2, 24)))
		bar.add_child(Style.rect(Style.STAMP_RED, Rect2(bar_w * th.danger / 100.0, -3, 2, 24)))
	row.add_child(bar)
	var lv_tag: String = {"calm": "", "warning": " · трев.", "danger": " · опас.", "trust": ""}[level]
	var pct := Style.label("%d%%%s" % [value, lv_tag], Style.mono(), 13, Style.STAMP_RED if level == "danger" else Style.INK, false)
	pct.custom_minimum_size.x = 108
	pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(pct)
	col.add_child(row)
	if at100 != "":
		var note := Style.para(at100, PANEL_W - 104, Style.form(), 13, Color(Style.INK, 0.72))
		col.add_child(note)
	return col


static func _tname(id: String) -> String:
	return T.loc(Campaign.target_by_id(Game.content, id).get("name", {"ru": id}))


static func _reason_ru(reason: String) -> String:
	const MAP := {
		"quiet_week": "спокойная неделя", "op_exit": "выход в город", "tail_missed": "пропущена наружка",
		"outside_25_miles": "за 25-мильной зоной", "site_reuse": "повторная точка",
		"forged_directive": "подложная директива", "directive_exposed": "раскрыта провокация",
		"directive_false_alarm": "лишний запрос", "report": "доклад в Центр", "lie_uncovered": "вскрыта приписка",
		"no_progress": "нет прогресса по фазе", "act_overdue": "просрочка фазы", "analysis_rejected": "возврат заключения",
		"analysis_hint": "подсказка Центра", "task": "задание Центра", "task_overdue": "сорвано задание",
		"resolution": "резолюция", "decision": "решение", "letter": "письмо домой", "no_reply": "нет ответа домой",
		"meeting": "встреча", "ctr": "форма 4789", "structuring": "дробление", "lifestyle": "образ жизни агента",
		"arrest": "арест по «Списку»", "natural_arrest": "естественный провал", "operational_game": "оперативная игра",
		"cascade": "каскад в Лэнгли", "quota_met": "квота выполнена", "quota_failed": "квота сорвана",
		"quota_contested": "спор по квоте", "polygraph": "полиграф", "fake_arrested": "арест подделки",
		"fbi_at_package_drop": "ФБР у тайника", "request": "ходатайство", "weekly": "обстановка",
	}
	return MAP.get(reason, "")


static func _with_reason(base: String, e: Dictionary) -> String:
	var r := _reason_ru(str(e.get("reason", "")))
	return "%s (%s)" % [base, r] if r != "" else base


static func _event_text(e: Dictionary) -> String:
	var c: Dictionary = Game.content
	match e.type:
		"cable_delivered":
			return T.t("event.cable_delivered", {"name": T.loc(Campaign.cable_by_id(c, e.cable_id).subject)})
		"clue_found":
			return T.t("event.clue_found", {"name": T.loc(Campaign.clue_by_id(c, e.clue_id).title)})
		"target_unlocked":
			return T.t("event.target_unlocked", {"name": T.loc(Campaign.target_by_id(c, e.target_id).name)})
		"target_recruited":
			return T.t("event.target_recruited", {"name": T.loc(Campaign.target_by_id(c, e.target_id).name)})
		"target_lost":
			return T.t("event.target_lost", {"name": T.loc(Campaign.target_by_id(c, e.target_id).name)})
		"op_resolved":
			return T.t("event.op_" + e.outcome, {"name": T.loc(Campaign.op_by_id(c, e.op_id).title)})
		"risk_changed":
			return _with_reason(T.t("event.risk_changed", {"risk": T.t("risk." + e.risk), "from": e.from, "to": e.to}), e)
		"trust_changed":
			return _with_reason(T.t("event.trust_changed", {"from": e.from, "to": e.to}), e)
		"family_changed":
			return _with_reason("%s: с %d%% до %d%%" % [T.t("analyst.family"), int(e.from), int(e.to)], e)
		"lie_uncovered":
			return T.t("event.lie_uncovered", {"week": e.lie_week})
		"act_completed":
			return T.t("event.act_completed", {"phase": Fmt.op_phase_gen(e.act)})
		"directive_verified":
			return T.t("event.directive_" + e.outcome, {"name": T.loc(Campaign.cable_by_id(c, e.cable_id).subject)})
		"report_submitted":
			return T.t("event.report_" + e.report)
		"request_answered":
			return T.t("event.request_" + ("granted" if e.granted else "refused"), {"name": T.loc(Cipher.request_by_id(c, e.request_id).title)})
		"decision_made":
			return T.t("event.decision_made", {"name": T.loc(Decisions.by_id(c, e.decision_id).get("title", {"ru": e.decision_id}))})
		"task_arrived":
			return "%s: «%s»" % [T.t("task.kicker"), T.loc(CentreTasks.by_id(c, e.task_id).get("title", {"ru": e.task_id}))]
		"task_answered":
			var tk := T.loc(CentreTasks.by_id(c, e.task_id).get("title", {"ru": e.task_id}))
			return "%s «%s»: %s" % [T.t("task.kicker"), tk, T.t("task.status.done") if int(e.get("wrong", 0)) == 0 else T.t("task.status.partial", {"n": int(e.wrong)})]
		"task_failed":
			return "%s «%s»: %s" % [T.t("task.kicker"), T.loc(CentreTasks.by_id(c, e.task_id).get("title", {"ru": e.task_id})), T.t("task.status.failed")]
		"document_resolved":
			return "Резолюция: «%s»" % T.loc(Campaign.cable_by_id(c, e.cable_id).get("subject", {"ru": e.cable_id}))
		"document_unanswered":
			return "Резолюция не наложена в срок: «%s»" % T.loc(Campaign.cable_by_id(c, e.cable_id).get("subject", {"ru": e.cable_id}))
		"letter_replied":
			return "Отправлен ответ на письмо: «%s»" % T.loc(Campaign.cable_by_id(c, e.cable_id).get("subject", {"ru": e.cable_id}))
		"letter_unanswered":
			return "Письмо из дома осталось без ответа"
		"analysis_approved":
			return "Утверждено заключение: %s" % _tname(e.target_id)
		"analysis_rejected":
			return "Возвращено заключение: %s" % _tname(e.target_id)
		"evidence_found":
			return "Осмотр вещдока: «%s»" % T.loc(Evidence.by_id(c, e.item_id).get("title", {"ru": e.item_id}))
		"contact_established":
			return T.t("event.contact_established", {"name": _tname(e.target_id)})
		"operative_report":
			return T.t("event.operative_noticed" if e.noticed else "event.operative_missed", {"name": T.loc(Delegation.operative(c, e.operative).get("name", {"ru": e.operative}))})
		"agent_broke":
			return T.t("event.agent_broke", {"name": _tname(e.target_id)})
		"meeting_ended":
			return T.t("event.meeting_" + e.outcome, {"name": T.loc(Meeting.person_name(c, Meeting.dialog_by_id(c, e.get("dialog_id", Meeting.dialog_for(c, e.target_id).get("dialog_id", "")))))})
		"tranche_sent":
			return T.t("event.tranche_sent", {"name": _tname(e.target_id), "usd": Fmt.usd(e.amount), "how": T.t("finance.instrument." + e.instrument)})
		"tranche_delivered":
			return T.t("event.tranche_delivered", {"name": _tname(e.target_id), "usd": Fmt.usd(e.amount)})
		"ctr_filed":
			return T.t("event.ctr_filed", {"name": _tname(e.target_id), "usd": Fmt.usd(e.amount)})
		"structuring_noted":
			return T.t("event.structuring_noted", {"name": _tname(e.target_id)})
		"promise_kept":
			return T.t("event.promise_kept", {"name": _tname(e.target_id)})
		"loyalty_changed":
			return T.t("event.loyalty_changed", {"name": _tname(e.target_id), "from": e.from, "to": e.to})
		"fund_changed":
			if e.get("reason", "") == "allocation":
				return T.t("event.fund_allocation", {"usd": Fmt.usd(e.to - e.from)})
			return T.t("event.fund_changed", {"from": Fmt.usd(e.from), "to": Fmt.usd(e.to)})
		"package_received", "package_accepted", "package_rejected":
			return T.t("event." + e.type)
		"list_arrested", "list_game", "list_fake_arrested", "list_fake_revealed":
			return T.t("event." + e.type, {"name": T.loc(ArrestWindow.card(c, e.card_id).get("name", {"ru": e.card_id}))})
		"list_planned":
			return T.t("event.list_planned", {"name": T.loc(ArrestWindow.card(c, e.card_id).get("name", {"ru": e.card_id})), "action": T.t("counterintel.action." + e.action).to_lower()})
		"list_cascade":
			return T.t("event.list_cascade")
		"quota_checked":
			return T.t("event.quota_met" if e.met else "event.quota_failed", {"week": e.by_week, "done": e.get("done", 0), "need": e.get("need", 0)})
		"quota_contested":
			return T.t("event.quota_contested_yes" if e.granted else "event.quota_contested_no", {"week": e.by_week})
		"list_window_closed":
			return T.t("event.list_window_closed", {"n": e.realized})
		"polygraph_scheduled":
			return T.t("event.polygraph_scheduled", {"week": e.week})
		"polygraph_prep":
			return T.t("event.polygraph_prep", {"name": T.loc(Polygraph.prep_option(Polygraph.exam_def(c), e.prep_id).get("label", {"ru": e.prep_id}))})
		"polygraph_started":
			return T.t("event.polygraph_rehearsal" if e.rehearsal else "event.polygraph_started")
		"polygraph_rehearsed", "polygraph_result":
			return T.t("event." + e.type, {"result": T.t("polygraph.verdict." + e.result)})
		"agent_restrained":
			return T.t("event.agent_restrained", {"name": _tname(e.target_id)})
		"package_checked":
			return T.t("event.package_checked." + e.result, {"channel": T.t("package.channel." + e.channel)})
	return ""


# ——— Служебная папка ———

static var service_tab := "saves"
static var _confirm_new := false
static var _confirm_overwrite := ""
static var _confirm_delete := ""
static var _ironman_choice := false
static var _load_error := ""


## Служебная папка открывается заново: без прежней ошибки загрузки и начатого подтверждения.
static func reset_service() -> void:
	_confirm_new = false
	_confirm_overwrite = ""
	_confirm_delete = ""
	_ironman_choice = false
	_load_error = ""


static func service() -> Control:
	var o := _overlay("service-folder", true, Game.close_service)
	var v: VBoxContainer = o[1]
	_title(v, T.t("service.title"), T.t("service.stamp"))
	var tabs := Style.hbox(8)
	for tab in ["saves", "settings"]:
		var on: bool = service_tab == tab
		var b := Style.button(T.t("service.tab." + tab), "service-tab-" + tab, Style.PAPER if on else Style.INK, Style.INK if on else Color(0, 0, 0, 0), Style.INK)
		b.pressed.connect(func():
			service_tab = tab
			Game.sfx("click")
			Game.changed.emit())
		tabs.add_child(b)
	v.add_child(tabs)
	if service_tab == "saves":
		_saves_tab(v)
	else:
		_settings_tab(v)
	var row := Style.flow(10)
	var close := Style.paper_button("%s  [Esc]" % T.t("desk.back"), "service-close")
	close.pressed.connect(Game.close_service)
	row.add_child(close)
	var menu := Style.paper_button(T.t("service.menu"), "service-menu")
	menu.pressed.connect(Game.open_menu)
	row.add_child(menu)
	# Выход: игра и так сохранена после последнего действия — об этом сказано рядом.
	if not OS.has_feature("web"):
		var quit := Style.paper_button(T.t("service.quit"), "service-quit")
		quit.pressed.connect(Game.quit_game)
		row.add_child(quit)
	v.add_child(row)
	if not OS.has_feature("web"):
		v.add_child(Style.para(T.t("service.quitHint"), PANEL_W - 104, Style.mono(), 12, Color(Style.INK, 0.65)))
	return o[0]


static func _slot_label(info: Dictionary) -> String:
	var at: String = Fmt.saved_at(String(info.saved_at))
	var line := "%s · %s · %s — %s" % [Fmt.op_phase(info.act), T.t("calendar.week", {"week": info.week}), T.t("phase." + info.phase), at]
	line += " · " + T.t("difficulty.%s.name" % info.get("difficulty", Difficulty.DEFAULT))
	var cid := String(info.get("campaign_id", ""))
	var cur_cid := String(Game.state.get("campaign_id", ""))
	if cur_cid != "" and cid != cur_cid:
		line += " · " + T.t("saves.otherCampaign")
	if int(info.get("play_seconds", 0)) > 0:
		line += " · " + T.t("service.playTime", {"time": Fmt.duration(int(info.play_seconds))})
	return line


static func _saves_tab(v: VBoxContainer) -> void:
	var st = Game.storage
	var iron := Campaign.is_ironman(Game.state)
	var w := PANEL_W - 104
	var box := Style.vbox(8)
	box.name = "saves"
	var auto := Game.slot_info(Saves.AUTOSAVE)
	var head := T.t("saves.ironmanOn") if iron else T.t("saves.autosave")
	var auto_l := Style.para("%s %s" % [head, _slot_label(auto) if not auto.is_empty() else ""], w, Style.mono(), 14, Style.INK)
	auto_l.name = "autosave-info"
	box.add_child(auto_l)
	var total := Style.para(T.t("saves.playTotal", {"time": Fmt.duration(Game.play_seconds())}), w, Style.mono(), 14, Style.INK)
	total.name = "play-time"
	box.add_child(total)

	box.add_child(_h3("%s  [F5 / F9]" % T.t("saves.manual")))
	var qs := Game.slot_info(Game.QUICKSAVE)
	if not qs.is_empty():
		var qrow := Style.hbox(10)
		qrow.name = "slot-quicksave"
		var ql := Style.para("[F5]  %s" % _slot_label(qs), w - 210, Style.mono(), 14, Style.INK)
		ql.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qrow.add_child(ql)
		var qld := Style.paper_button(T.t("saves.load"), "load-quicksave")
		qld.disabled = iron
		qld.pressed.connect(func():
			_load_error = Game.load_game(Game.QUICKSAVE)
			if _load_error != "":
				Game.changed.emit())
		qrow.add_child(qld)
		box.add_child(qrow)
	for i in Saves.MANUAL_SLOTS.size():
		var slot: String = Saves.MANUAL_SLOTS[i]
		var info := Game.slot_info(slot)
		var row := Style.hbox(8)
		row.name = "slot-" + slot
		var l := Style.para("%s   %s" % [T.t("saves.slot", {"n": i + 1}), _slot_label(info) if not info.is_empty() else T.t("saves.empty")], w - 310, Style.mono(), 14, Style.INK)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var ask_ow := _confirm_overwrite == slot
		var wb := Style.button(T.t("saves.overwriteConfirm") if ask_ow else T.t("saves.write"), "save-" + slot,
			Style.PAPER if ask_ow else Style.INK, Style.STAMP_RED if ask_ow else Color(0, 0, 0, 0), Style.STAMP_RED if ask_ow else Style.INK)
		wb.disabled = iron
		wb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		wb.pressed.connect(func():
			if not info.is_empty() and _confirm_overwrite != slot:
				_confirm_overwrite = slot
				_confirm_delete = ""
				Game.sfx("click")
				Game.changed.emit()
				return
			_confirm_overwrite = ""
			Game.save_to_slot(slot))
		row.add_child(wb)
		var ld := Style.paper_button(T.t("saves.load"), "load-" + slot)
		ld.disabled = iron or info.is_empty()
		ld.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ld.pressed.connect(func():
			_load_error = Game.load_game(slot)
			if _load_error != "":
				Game.changed.emit())
		row.add_child(ld)
		if not info.is_empty() and not iron:
			var ask_del := _confirm_delete == slot
			var del := Style.button(T.t("saves.deleteConfirm") if ask_del else T.t("saves.delete"), "delete-" + slot,
				Style.PAPER if ask_del else Style.STAMP_RED, Style.STAMP_RED if ask_del else Color(0, 0, 0, 0), Style.STAMP_RED)
			del.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			del.pressed.connect(func():
				if _confirm_delete != slot:
					_confirm_delete = slot
					_confirm_overwrite = ""
					Game.sfx("click")
					Game.changed.emit()
					return
				_confirm_delete = ""
				Game.delete_slot(slot))
			row.add_child(del)
		box.add_child(row)

	box.add_child(_h3(T.t("saves.checkpoints")))
	if iron:
		box.add_child(Style.label(T.t("saves.ironmanNoCheckpoints"), Style.mono(), 14, Style.INK))
	else:
		var list := Saves.list_checkpoints(st)
		list.reverse()
		var cps := Style.vbox(4)
		cps.name = "checkpoints"
		for slot in list:
			var info := Game.slot_info(slot)
			if info.is_empty():
				continue
			var row := Style.hbox(10)
			var l := Style.para(_slot_label(info), w - 140, Style.mono(), 14, Style.INK)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(l)
			var ld := Style.paper_button(T.t("saves.load"), "load-" + slot)
			ld.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ld.pressed.connect(func():
				_load_error = Game.load_game(slot)
				if _load_error != "":
					Game.changed.emit())
			row.add_child(ld)
			cps.add_child(row)
		if cps.get_child_count() == 0:
			cps.add_child(Style.label(T.t("saves.noCheckpoints"), Style.mono(), 14, Style.INK))
		box.add_child(cps)
	if _load_error != "":
		box.add_child(Style.para(_load_error, w, Style.mono(), 14, Style.STAMP_RED))

	box.add_child(_h3(T.t("saves.newTitle")))
	if not _confirm_new:
		var nb := Style.paper_button(T.t("saves.new"), "new-campaign")
		nb.pressed.connect(func():
			_confirm_new = true
			Game.new_difficulty = Difficulty.level_of(Game.state)
			Game.changed.emit())
		box.add_child(nb)
	else:
		box.add_child(difficulty_picker(w))
		var cb := CheckBox.new()
		cb.name = "ironman-toggle"
		cb.text = T.t("saves.ironman")
		cb.focus_mode = Control.FOCUS_NONE
		cb.button_pressed = _ironman_choice
		cb.add_theme_font_override("font", Style.form())
		cb.add_theme_font_size_override("font_size", Style.fs(16))
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			cb.add_theme_color_override(c, Style.INK)
		cb.toggled.connect(func(on): _ironman_choice = on)
		box.add_child(cb)
		box.add_child(Style.para(T.t("saves.ironmanHint"), w, Style.mono(), 13, Color(Style.INK, 0.75)))
		var row := Style.hbox(8)
		var ok := Style.paper_button(T.t("saves.newConfirm"), "new-campaign-confirm")
		ok.pressed.connect(func():
			_confirm_new = false
			Game.new_game(_ironman_choice)
			_ironman_choice = false)
		row.add_child(ok)
		var cancel := Style.paper_button(T.t("saves.cancel"), "new-campaign-cancel")
		cancel.pressed.connect(func():
			_confirm_new = false
			Game.changed.emit())
		row.add_child(cancel)
		box.add_child(row)
	v.add_child(box)


static func _settings_tab(v: VBoxContainer) -> void:
	var box := Style.vbox(8)
	box.name = "settings"
	var w := PANEL_W - 104
	box.add_child(_h3(T.t("settings.textScale")))
	var row := Style.hbox(8)
	for sc in Game.TEXT_SCALES:
		var on: bool = is_equal_approx(Game.settings.text_scale, sc)
		var b := Style.button("%d%%" % int(round(sc * 100)), "text-scale-%d" % int(round(sc * 100)), Style.PAPER if on else Style.INK, Style.INK if on else Color(0, 0, 0, 0), Style.INK)
		b.pressed.connect(Game.set_text_scale.bind(sc))
		row.add_child(b)
	box.add_child(row)
	box.add_child(Style.para(T.t("settings.textScaleHint"), w, Style.mono(), 13, Color(Style.INK, 0.75)))
	box.add_child(_h3(T.t("settings.instantText")))
	var it := _toggle_btn(bool(Game.settings.instant_text), "instant-text-toggle")
	it.pressed.connect(func(): Game.set_instant_text(not Game.settings.instant_text))
	var irow := Style.hbox(8)
	irow.add_child(it)
	box.add_child(irow)
	box.add_child(Style.para(T.t("settings.instantTextHint"), w, Style.mono(), 13, Color(Style.INK, 0.75)))
	box.add_child(_h3(T.t("settings.tutorial")))
	var tutrow := Style.hbox(8)
	var tut := _toggle_btn(bool(Game.settings.get("tutorial", true)), "tutorial-toggle")
	tut.pressed.connect(func(): Game.set_setting("tutorial", not Game.settings.get("tutorial", true)))
	tutrow.add_child(tut)
	var reset := Style.button(T.t("settings.tutorialReset"), "tutorial-reset", Style.INK, Color(0, 0, 0, 0), Style.INK)
	reset.pressed.connect(Game.reset_tutorial)
	tutrow.add_child(reset)
	box.add_child(tutrow)
	box.add_child(Style.para(T.t("settings.tutorialHint"), w, Style.mono(), 13, Color(Style.INK, 0.75)))
	if not Game.release_build:  # инструменты плейтеста — не в сборке для магазина
		box.add_child(_h3(T.t("settings.author")))
		var arow := Style.hbox(8)
		var at := _toggle_btn(bool(Game.settings.get("author", false)), "author-toggle")
		at.pressed.connect(func(): Game.set_setting("author", not Game.settings.get("author", false)))
		arow.add_child(at)
		if OS.has_feature("pc"):
			var af := Style.button(T.t("settings.authorFolder", {"n": AuthorMode.edits.size()}), "author-folder", Style.INK, Color(0, 0, 0, 0), Style.INK)
			af.pressed.connect(func():
				DirAccess.make_dir_recursive_absolute(AuthorMode.DIR)
				OS.shell_open(ProjectSettings.globalize_path(AuthorMode.DIR)))
			arow.add_child(af)
		box.add_child(arow)
		box.add_child(Style.para(T.t("settings.authorHint", {"key": "Ctrl", "file": "edits.json"}), w, Style.mono(), 13, Color(Style.INK, 0.75)))
	box.add_child(_h3(T.t("settings.crt")))
	var crow := Style.hbox(8)
	var crt := _toggle_btn(bool(Game.settings.crt), "crt-toggle")
	crt.pressed.connect(func(): Game.set_setting("crt", not Game.settings.crt))
	crow.add_child(crt)
	box.add_child(crow)
	box.add_child(Style.para(T.t("settings.crtHint"), w, Style.mono(), 13, Color(Style.INK, 0.75)))
	if not OS.has_feature("web"):
		box.add_child(_h3(T.t("settings.fullscreen")))
		var frow := Style.hbox(8)
		var fs := _toggle_btn(bool(Game.settings.get("fullscreen", false)), "fullscreen-toggle")
		fs.pressed.connect(Game.toggle_fullscreen)
		frow.add_child(fs)
		box.add_child(frow)
		box.add_child(Style.para(T.t("settings.fullscreenHint", {"key": "[Alt+Enter]"}), w, Style.mono(), 13, Color(Style.INK, 0.75)))
	box.add_child(_h3(T.t("settings.sound")))
	for k in ["vol_master", "vol_sfx", "vol_ambient"]:
		var row2 := Style.hbox(8)
		var lab := Style.label(T.t("settings." + k), Style.form(), 15, Style.INK)
		lab.custom_minimum_size.x = 220
		row2.add_child(lab)
		for step in Game.VOLUME_STEPS:
			var on: bool = int(Game.settings[k]) == step
			var vb := Style.button(T.t("settings.mute") if step == 0 else "%d%%" % step, "%s-%d" % [k.replace("_", "-"), step], Style.PAPER if on else Style.INK, Style.INK if on else Color(0, 0, 0, 0), Style.INK)
			vb.pressed.connect(Game.set_setting.bind(k, step))
			row2.add_child(vb)
		box.add_child(row2)
	if not Game.release_build:
		box.add_child(_h3(T.t("settings.telemetry")))
		var trow := Style.hbox(8)
		var tb := _toggle_btn(bool(Game.settings.telemetry), "telemetry-toggle")
		tb.pressed.connect(func(): Game.set_setting("telemetry", not Game.settings.telemetry))
		trow.add_child(tb)
		if OS.has_feature("pc"):
			var fb := Style.button(T.t("settings.telemetryFolder"), "telemetry-folder", Style.INK, Color(0, 0, 0, 0), Style.INK)
			fb.pressed.connect(func():
				DirAccess.make_dir_recursive_absolute(Telemetry.DIR)
				OS.shell_open(ProjectSettings.globalize_path(Telemetry.DIR)))
			trow.add_child(fb)
		box.add_child(trow)
		box.add_child(Style.para(T.t("settings.telemetryHint", {"key": "[F8]"}), w, Style.mono(), 13, Color(Style.INK, 0.75)))
	# Сборка и Steam — для отчётов тестеров.
	var steam_status: String = Game.steam.status if Game.steam != null else "absent"
	var build := Style.para(T.t("settings.build", {"version": ProjectSettings.get_setting("application/config/version", ""), "platform": Game.platform_name(), "steam": T.t("steam." + steam_status)}), w, Style.mono(), 12, Color(Style.INK, 0.65))
	build.name = "build-info"
	box.add_child(build)
	# Переключатель языка вернётся вместе с английской версией (см. docs/plan.md).
	v.add_child(box)


# ——— Смена фаз операции ———

## Вводный бланк первой фазы при старте новой операции (текст из content/campaign.json).
static func act1_intro() -> Control:
	var o := _overlay("act1-intro", false)
	var v: VBoxContainer = o[1]
	var c: Dictionary = Game.content
	var first := Campaign.current_act_def(Game.state, c)
	_title(v, "%s «%s»" % [Fmt.op_phase(1), T.loc(Campaign.act_text(Game.state, first, "title"))], T.t("doc.secret"))
	v.add_child(Style.label(Fmt.date(Campaign.week_date(c, 1, 1)), Style.form(), 15, Color(Style.INK, 0.7)))
	if not first.is_empty() and Campaign.act_text(Game.state, first, "intro") != null:
		v.add_child(Style.para(T.loc(Campaign.act_text(Game.state, first, "intro")), PANEL_W - 104, Style.mono(), 16, Style.INK))
	var row := Style.hbox(12)
	var go := Style.paper_button("%s  [Esc]" % T.t("phase.continue"), "act1-intro-continue")
	go.pressed.connect(Game.close_act1_briefing)
	row.add_child(go)
	v.add_child(row)
	return o[0]


## «Доложить о завершении фазы»: что останется непрожитым — решения, задания Центра, разговоры
## и документы оставшихся недель (те же правила, что у движка, Campaign.skipped_if_closed).
static func close_act() -> Control:
	var o := _overlay("close-act-sheet", true, Game.close_close_preview)
	var v: VBoxContainer = o[1]
	var s: Dictionary = Game.state
	var sk := Campaign.skipped_if_closed(s, Game.content)
	_title(v, T.t("close.title", {"phase": Fmt.op_phase_named(int(s.act), Game.content)}), T.t("close.stamp"))
	v.add_child(Style.para(T.t("close.text", {"weeks": sk.weeks}), PANEL_W - 104, Style.mono(), 15, Style.INK))
	var empty: bool = sk.decisions.is_empty() and sk.tasks.is_empty() and sk.conversations.is_empty() and sk.cables == 0
	if empty:
		v.add_child(Style.para(T.t("close.nothing"), PANEL_W - 104, Style.mono(), 15, Style.INK))
	else:
		var lst := Style.vbox(4)
		lst.name = "close-skipped"
		for d in sk.decisions:
			var dw := int(d.trigger.week)
			var txt := T.t("close.decision", {"title": T.loc(d.title), "week": dw}) if dw > 0 else ("• %s" % T.loc(d.title))
			lst.add_child(Style.para(txt, PANEL_W - 104, Style.mono(), 14, Style.STAMP_RED))
		for t in sk.tasks:
			lst.add_child(Style.para(T.t("close.task", {"title": T.loc(t.title), "week": int(t.week)}), PANEL_W - 104, Style.mono(), 14, Style.STAMP_RED))
		for d in sk.conversations:
			lst.add_child(Style.para(T.t("close.conversation", {"name": T.loc(Meeting.person_name(Game.content, d))}), PANEL_W - 104, Style.mono(), 14, Style.INK))
		if sk.cables > 0:
			lst.add_child(Style.para(T.t("close.cables", {"n": sk.cables}), PANEL_W - 104, Style.mono(), 14, Style.INK))
		v.add_child(lst)
	var row := Style.flow(12)
	var go := Style.paper_button(T.t("close.confirm"), "close-act-confirm")
	go.pressed.connect(Game.confirm_close_act)
	row.add_child(go)
	var back := Style.paper_button(T.t("close.back"), "close-act-back")
	back.pressed.connect(Game.close_close_preview)
	row.add_child(back)
	v.add_child(row)
	return o[0]


static func phase_card(done_act: int) -> Control:
	var o := _overlay("phase-card", false)
	var v: VBoxContainer = o[1]
	var c: Dictionary = Game.content
	var prev := {}
	var next := Campaign.current_act_def(Game.state, c)
	for a in c.campaign.acts:
		if int(a.act) == done_act:
			prev = a
	_title(v, T.t("phase.done", {"phase": Fmt.op_phase_named(done_act, Game.content)}), T.t("phase.stamp"))
	if not prev.is_empty() and Campaign.act_text(Game.state, prev, "outro") != null:
		v.add_child(Style.para(T.loc(Campaign.act_text(Game.state, prev, "outro")), PANEL_W - 104, Style.mono(), 16, Style.INK))
	if not next.is_empty():
		v.add_child(Style.hline(Color(Style.INK, 0.3)))
		v.add_child(Style.label("%s «%s»" % [Fmt.op_phase(next.act), T.loc(Campaign.act_text(Game.state, next, "title"))], Style.serif(true), 22, Style.INK))
		v.add_child(Style.label(Fmt.date(Campaign.week_date(c, next.act, Game.state.week)), Style.form(), 14, Color(Style.INK, 0.65)))
		if Campaign.act_text(Game.state, next, "intro") != null:
			v.add_child(Style.para(T.loc(Campaign.act_text(Game.state, next, "intro")), PANEL_W - 104, Style.mono(), 16, Style.INK))
	var row := Style.hbox(12)
	var go := Style.paper_button(T.t("phase.continue"), "phase-card-continue")
	go.pressed.connect(Game.close_phase_card)
	row.add_child(go)
	v.add_child(row)
	return o[0]


# ——— Итог кампании ———

static func ending() -> Control:
	var o := _overlay("ending", false)
	var v: VBoxContainer = o[1]
	var e: String = Game.state.ending
	o[2].set_meta("ending", e)
	_title(v, T.t("ending.%s.title" % e), T.t("ending.demo_stamp" if e == Campaign.DEMO_END else "ending.stamp"))
	v.add_child(Style.para(T.t("ending.%s.text" % e, {"week": Game.state.week}), PANEL_W - 104, Style.mono(), 16, Style.INK))
	# Ранний провал: какая шкала дошла до предела (или какой срок сорван) — без скрытых чисел.
	var why := Endings.cause(Game.state, Game.content)
	if not why.is_empty():
		var wl: Label
		if why.kind == "risk":
			wl = Style.para(T.t("ending.cause.risk", {"risk": T.t("risk." + why.risk), "value": why.value, "limit": why.limit,
				"recent": why.recent, "weeks": why.weeks}), PANEL_W - 104, Style.mono(), 14, Style.STAMP_RED)
		else:
			wl = Style.para(T.t("ending.cause.overdue", {"deadline": why.deadline, "after": why.after}), PANEL_W - 104, Style.mono(), 14, Style.STAMP_RED)
		wl.name = "ending-cause"
		v.add_child(wl)
	if Game.play_seconds() > 0:
		var pt := Style.label(T.t("ending.playTime", {"time": Fmt.duration(Game.play_seconds())}), Style.mono(), 14, Style.INK)
		pt.name = "ending-play-time"
		v.add_child(pt)
	# Итог кампании: цифры и условия «Чистого триумфа» — без скрытых чисел.
	if Endings.is_final(e):
		var st: Dictionary = Game.state
		var poly = st.get("polygraph")
		var stats := Style.para(T.t("ending.stats", {"realized": ArrestWindow.realized(st, Game.content), "total": Game.content.get("list", []).size(), "sog": st.risks.sog_heat,
			"mole": st.risks.mole_hunt, "tr": st.risks.treasury, "mp": st.risks.moscow_pressure,
			"poly": T.t("ending.poly." + (poly.result if poly != null and poly.result != "" else "none"))}), PANEL_W - 104, Style.mono(), 14, Style.INK)
		stats.name = "ending-stats"
		v.add_child(stats)
		var ns: Array = Endings.notes(st)
		if not ns.is_empty():
			var nl := Style.para(" ".join(ns.map(func(f): return T.t("ending.note." + f))), PANEL_W - 104, Style.serif(false, true), 14, Style.INK)
			nl.name = "ending-notes"
			v.add_child(nl)
		var chk := Style.vbox(2)
		chk.name = "ending-checklist"
		chk.add_child(Style.label(T.t("ending.check.title"), Style.form(true), 14, Style.INK))
		for x in Endings.checklist(st, Game.content):
			chk.add_child(Style.para((T.t("ending.check.yes") if x.ok else T.t("ending.check.no")) + T.t("ending.check." + x.id, {"need": x.need, "value": x.value}), PANEL_W - 104, Style.mono(), 13, Style.INK if x.ok else Style.STAMP_RED))
		v.add_child(chk)
	var row := Style.flow(10)
	# Конец демоверсии: в демоверсии — страница полной игры, в полной игре — продолжить.
	if e == Campaign.DEMO_END:
		if Game.demo_build:
			if Game.has_store_page():
				var wb := Style.paper_button(T.t("ending.wishlist"), "ending-wishlist")
				wb.pressed.connect(Game.open_store)
				row.add_child(wb)
		else:
			var cb := Style.paper_button(T.t("ending.continue_full"), "ending-continue-full")
			cb.pressed.connect(Game.continue_full)
			row.add_child(cb)
	var an := Style.paper_button(T.t("analyst.open"), "ending-analyst")
	an.pressed.connect(Game.toggle_analyst)
	row.add_child(an)
	if not Campaign.is_ironman(Game.state):
		var ld := Style.paper_button(T.t("ending.load"), "ending-load")
		ld.pressed.connect(Game.open_saves)
		row.add_child(ld)
	# Документальный эпилог: хроника дела Эймса (в финале операции).
	if not Archive.epilogue(Game.state, Game.content).is_empty():
		var eb := Style.paper_button(T.t("ending.epilogue"), "ending-epilogue")
		eb.pressed.connect(Game.set_epilogue_page.bind(0))
		row.add_child(eb)
	# Факт и вымысел (открывается вместе с концом фазы операции).
	var epi := Archive.entry_by_id(Game.content, "arc_epilogue_real")
	if not epi.is_empty() and Archive.is_open(Game.state, epi):
		var ab := Style.paper_button(T.t("ending.archive"), "ending-archive")
		ab.pressed.connect(Game.open_archive.bind("arc_epilogue_fiction"))
		row.add_child(ab)
	var nb := Style.paper_button(T.t("ending.new_game"), "new-game")
	nb.pressed.connect(func():
		Game.new_difficulty = Difficulty.level_of(Game.state)
		Game.new_game(false))
	row.add_child(nb)
	var mm := Style.paper_button(T.t("service.menu"), "ending-menu")
	mm.pressed.connect(Game.open_menu)
	row.add_child(mm)
	v.add_child(row)
	return o[0]
