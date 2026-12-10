class_name CounterintelView
## Пульт контрразведывательной обстановки: Московская картотека («Окно арестов»).
## Сверху — график недель окна с квотами Центра и счётчик арестов «без Ховарда» на эту ночь
## (предупреждение о каскаде заранее). Слева — 18 карточек дел, справа — выбранное дело:
## что о нём известно, какие меры возможны и что каждая изменит (никаких скрытых чисел).

const DAMAGE_COLOR := {"critical": Color("#8e2b22"), "high": Color("#a0662a"), "medium": Color("#6b6a4e")}
const CARD_W := 296.0
const CARD_H := 80.0
const DETAIL_W := 528.0
const BOTTOM := 740.0  # низ рабочей области модуля (край стола)
const FILTERS := [["all", "Все"], ["critical", "Крит."], ["howard", "Ховард"], ["pending", "Ждут"]]

static var _confirm_contest_week := -1


static func build() -> Control:
	var s: Dictionary = Game.state
	var c: Dictionary = Game.content
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var cfg := ArrestWindow.config(c)
	var on_poly: bool = s.get("polygraph") != null and Game.console_tab == "polygraph"
	var base_note := "Протокол полиграфа ЦРУ" if on_poly else (T.t("counterintel.note", {"from": cfg.get("from", 0), "to": cfg.get("to", 0)}) if not cfg.is_empty() else "")
	var meters := "Охота %d%% · Давление %d%% · Доверие %d%%" % [int(s.risks.mole_hunt), int(s.risks.moscow_pressure), int(s.centre_trust)]
	var tags: Array = []
	if s.flags.has(ArrestWindow.ANLACE_FLAG):
		tags.append("Анлейс")
	if s.flags.has(ArrestWindow.CASCADE_FLAG):
		tags.append("Драконовские меры")
	if s.flags.has("treasury_audit"):
		tags.append("Минфин вдвое")
	var full_note := "%s  |  %s" % [base_note, meters] if base_note != "" else meters
	if not tags.is_empty():
		full_note += "  [%s]" % ", ".join(tags)
	root.add_child(ModuleView.header(T.t("module.counterintel.name"), full_note))
	# Вкладки: картотека и протокол полиграфа (когда «Кроноса» вызвали на проверку).
	if s.get("polygraph") != null:
		var tabs := Style.hbox(8)
		tabs.position = Vector2(28, 70)
		for t in ["list", "polygraph"]:
			var on: bool = Game.console_tab == t
			var b := Style.button(T.t("counterintel.tab." + t), "console-tab-" + t, Style.INK if on else Style.PAPER, Style.PAPER if on else Color(0, 0, 0, 0.25), Color(Style.PAPER, 0.5), 14)
			b.pressed.connect(func():
				_confirm_contest_week = -1
				Game.set_console_tab(t))
			tabs.add_child(b)
		root.add_child(tabs)
		if on_poly:
			root.add_child(PolygraphView.build())
			return root
	if s.get("list") == null:
		var empty := Style.para(T.t("counterintel.empty"), 900, Style.mono(), 15, Color(Style.PAPER, 0.8))
		empty.position = Vector2(28, 90)
		root.add_child(empty)
		return root
	# График сверху, под ним картотека и выбранное дело: при крупном тексте график выше,
	# и обе колонки сдвигаются вниз, а не наезжают на него.
	var top := 70.0 if s.get("polygraph") == null else 112.0
	var body := Style.vbox(10)
	body.position = Vector2(28, top)
	body.size = Vector2(1480, BOTTOM - top)
	body.add_child(_schedule(s, c, cfg))
	var cols := Style.hbox(22)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_child(_grid_column(s, c))
	var ds := ScrollContainer.new()
	ds.name = "card-detail-scroll"
	ds.set_meta("scroll_key", "card-detail-" + Game.card_selected)
	ds.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ds.custom_minimum_size.x = DETAIL_W + 16
	ds.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ds.add_child(_detail(s, c))
	cols.add_child(ds)
	body.add_child(cols)
	root.add_child(body)
	return root


## Ожидаемый итог запланированных на сегодняшнюю ночь мер: {mole_hunt, pressure, arrests_all, arrests_crit}.
static func _tonight_plan(s: Dictionary, c: Dictionary) -> Dictionary:
	var b: Dictionary = c.balance.list
	var mh := 0
	var pr := 0
	var plain := 0
	var arr_all := 0
	var arr_crit := 0
	for card in c.list:
		var st := ArrestWindow.status(s, card.card_id)
		if st == "arrest":
			arr_all += 1
			if card.damage == "critical":
				arr_crit += 1
			if card.howard:
				mh += int(b.howard_mole_hunt)
			else:
				plain += 1
				mh += int(b.plain_mole_hunt)
		elif st == "prep":
			var due := int(s.list.cards[card.card_id].get("week", 0))
			if due <= int(s.week):
				arr_all += 1
				if card.damage == "critical":
					arr_crit += 1
		elif st == "game_plan":
			mh += int(b.game_mole_hunt)
			pr += int(b.game_critical_pressure) if card.damage == "critical" else int(b.game_pressure)
	if plain > int(b.cascade_after):
		mh += int(b.cascade_mole_hunt)
	if mh > 0 and s.flags.has("treasury_audit"):
		mh = int(round(mh * float(c.balance.treasury.audit_mole_hunt_multiplier)))
	return {"mole_hunt": mh, "pressure": pr, "arrests_all": arr_all, "arrests_crit": arr_crit}


static func _queued_for_quota(s: Dictionary, c: Dictionary, q: Dictionary) -> int:
	var dmg: String = q.get("damage", "")
	var by_w := int(q.by_week)
	var n := 0
	for card in c.list:
		if dmg != "" and card.damage != dmg:
			continue
		var st := ArrestWindow.status(s, card.card_id)
		if st == "arrest":
			n += 1
		elif st == "prep" and int(s.list.cards[card.card_id].get("week", 999)) <= by_w:
			n += 1
	return n


# ——— График недель и квоты ———

static func _schedule(s: Dictionary, c: Dictionary, cfg: Dictionary) -> Control:
	var box := Style.vbox(6)
	box.name = "list-schedule"
	box.custom_minimum_size.x = 1480
	var weeks := Style.hbox(6)
	for w in range(int(cfg.from), int(cfg.to) + 1):
		var cur: bool = w == int(s.week)
		var q := {}
		for x in cfg.quotas:
			if int(x.by_week) == w:
				q = x
		var d := Campaign.week_date(c, ArrestWindow.act_of(c), w)
		var txt := T.t("counterintel.week", {"week": w, "date": "%d.%02d" % [d.day, d.month]})
		if not q.is_empty():
			var res: String = s.list.quotas.get(str(w), "")
			txt += "\n" + T.t("counterintel.quotaShort", {"n": q.arrests, "what": T.t("counterintel.critical") if q.get("damage", "") == "critical" else T.t("counterintel.total")})
			if res != "":
				txt += " — " + T.t("counterintel.quota." + res)
		# Узкий шрифт бланка: восемь недель помещаются в ряд и при крупном тексте.
		var lb := Style.label(txt, Style.form(), 13, Style.INK if cur else Style.PAPER)
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var p := Style.panel(Style.OCHRE if cur else Color(0, 0, 0, 0.25), 6, Color(Style.PAPER, 0.4), 1)
		p.custom_minimum_size = Vector2(178, 52)
		p.name = "list-week-%d" % w
		p.add_child(lb)
		weeks.add_child(p)
	box.add_child(weeks)
	var line: Container = Style.flow(16)
	var tonight := ArrestWindow.plain_tonight(s, c)
	var after := int(c.balance.list.cascade_after)
	var counts := T.t("counterintel.counts", {"arrested": ArrestWindow.arrests(s, c), "realized": ArrestWindow.realized(s, c), "of": c.list.size()})
	line.add_child(Style.label(counts, Style.form(true), 15, Style.PAPER))
	var t_color := Color("#ff7b6b") if tonight > after else (Color("#e2a27f") if tonight == after else Color(Style.PAPER, 0.8))
	var t_txt := T.t("counterintel.tonight", {"n": tonight, "max": after}) + (" (КАСКАД!)" if tonight > after else "")
	var warn := Style.label(t_txt, Style.form(true), 15, t_color)
	warn.name = "list-tonight"
	line.add_child(warn)
	var plan := _tonight_plan(s, c)
	if plan.mole_hunt != 0 or plan.pressure != 0:
		var pparts: Array = []
		if plan.mole_hunt != 0:
			pparts.append("Охота %s" % Fmt.signed(plan.mole_hunt))
		if plan.pressure != 0:
			pparts.append("Давление %s" % Fmt.signed(plan.pressure))
		line.add_child(Style.label("На ночь: " + ", ".join(pparts), Style.mono(), 13, Color("#e9d8a6")))
	var q := ArrestWindow.next_quota(s, c)
	if not q.is_empty() and ArrestWindow.open(s, c):
		var done := ArrestWindow.quota_progress(s, c, q)
		var queued := _queued_for_quota(s, c, q)
		var qtxt := T.t("counterintel.next", {"text": T.loc(q.text), "week": q.by_week, "done": done, "need": q.arrests})
		if queued > 0:
			qtxt += " (+%d в плане)" % queued
		var qt := Style.label(qtxt, Style.form(), 14, Color("#b9d99a") if done + queued >= int(q.arrests) else Style.PAPER)
		qt.name = "list-quota"
		line.add_child(qt)
		box.add_child(line)
		line = Style.flow(14)
		var lb: Dictionary = c.balance.list
		if not s.list.get("contests", []).has(int(q.by_week)):
			var granted := ArrestWindow.contest_granted(s, c)
			var armed: bool = not granted and _confirm_contest_week == int(q.by_week)
			var btxt := "Подтвердить отказ Центра (+%d давления)?" % int(lb.contest_refused_pressure) if armed \
				else T.t("counterintel.contest", {"fx": T.t("counterintel.contestYes", {"d": lb.contest_trust_cost}) if granted else T.t("counterintel.contestNo", {"d": lb.contest_refused_pressure})})
			var b := Style.button(btxt, "list-contest", Style.PAPER_LIGHT if armed else Style.PAPER,
				Style.STAMP_RED if armed else Color(Style.STAMP_RED, 0.35), Color("#f0b8ad") if armed else Color(Style.PAPER, 0.5), 13)
			b.tooltip_text = "Согласие Центра: Доверие от %d%% или Охота от %d%%" % [int(lb.contest_min_trust), int(lb.contest_panic_mole_hunt)]
			var qw := int(q.by_week)
			b.pressed.connect(func():
				if not granted and _confirm_contest_week != qw:
					_confirm_contest_week = qw
					Game.sfx("click")
					Game.changed.emit()
				else:
					_confirm_contest_week = -1
					Game.dispatch({"type": "contest_quota"}))
			line.add_child(b)
			if armed:
				var cb := Style.button("Отмена", "list-contest-cancel", Style.PAPER, Color(0, 0, 0, 0.3), Color(Style.PAPER, 0.5), 13)
				cb.pressed.connect(func():
					_confirm_contest_week = -1
					Game.changed.emit())
				line.add_child(cb)
			line.add_child(Style.label("Порог согласия: Доверие от %d%% или Охота от %d%%" % [int(lb.contest_min_trust), int(lb.contest_panic_mole_hunt)], Style.mono(), 12, Color(Style.PAPER, 0.7)))
	elif s.flags.has(ArrestWindow.WINDOW_CLOSED_FLAG):
		line.add_child(Style.label(T.t("counterintel.closed"), Style.form(true), 15, Color("#e9d8a6")))
	box.add_child(line)
	if s.flags.has(Dangle.DANGLE_FLAG):
		var dw := Style.para(T.t("counterintel.dangleWarning"), 1480, Style.mono(), 13, Color("#e2a27f"))
		dw.name = "list-dangle-warning"
		box.add_child(dw)
	return box


# ——— Карточки и фильтры ———

static func _matches_filter(s: Dictionary, card: Dictionary, flt: String) -> bool:
	match flt:
		"critical":
			return card.damage == "critical"
		"howard":
			return bool(card.howard)
		"pending":
			return ArrestWindow.status(s, card.card_id) == "pending"
	return true


static func _grid_column(s: Dictionary, c: Dictionary) -> Control:
	var col := Style.vbox(8)
	col.custom_minimum_size.x = 930
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var fbar := Style.hbox(6)
	for f in FILTERS:
		var fid: String = f[0]
		var cnt: int = c.list.filter(func(card): return _matches_filter(s, card, fid)).size()
		var on: bool = Game.counterintel_filter == fid
		var fb := Style.button("%s (%d)" % [f[1], cnt], "list-filter-" + fid, Style.INK if on else Style.PAPER,
			Style.PAPER if on else Color(0, 0, 0, 0.25), Color(Style.PAPER, 0.5), 13)
		fb.pressed.connect(Game.set_counterintel_filter.bind(fid))
		fbar.add_child(fb)
	col.add_child(fbar)
	var scroll := ScrollContainer.new()
	scroll.name = "list-grid-scroll"
	scroll.set_meta("scroll_key", "list-grid")
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.x = 930
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var grid := GridContainer.new()
	grid.name = "list-grid"
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	for card in c.list:
		if _matches_filter(s, card, Game.counterintel_filter):
			grid.add_child(_card(s, card))
	scroll.add_child(grid)
	col.add_child(scroll)
	return col


static func _card(s: Dictionary, card: Dictionary) -> Control:
	var st := ArrestWindow.status(s, card.card_id)
	var sel: bool = Game.card_selected == card.card_id
	var b := Button.new()
	b.name = "card-" + card.card_id
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.clip_contents = true
	b.custom_minimum_size = Vector2(CARD_W, CARD_H * maxf(1.0, Style.text_scale))
	var done: bool = ArrestWindow.DONE.has(st)
	var planned: bool = ["arrest", "prep", "game_plan"].has(st)
	var bg := Color("#fbf5e2") if sel else (Color("#b9ad8c") if done else (Color("#dfd09b") if planned else Color("#efe5c8")))
	var sb := Style.box(bg, Style.INK if sel else Color(0, 0, 0, 0.3), 3 if sel else 1, 2, 0)
	sb.border_width_left = 7
	sb.border_color = Style.INK if sel else DAMAGE_COLOR[card.damage]
	var hov := sb.duplicate()
	hov.bg_color = bg.lightened(0.06)
	hov.border_color = Style.INK if sel else Style.OCHRE
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("pressed", hov)
	b.pressed.connect(Game.select_card.bind(card.card_id))
	var v := Style.vbox(2)
	v.position = Vector2(14, 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top := T.t("counterintel.damage." + card.damage)
	if card.howard:
		top += " · " + T.t("counterintel.howardShort")
	v.add_child(Style.label(top, Style.form(true), 12, DAMAGE_COLOR[card.damage]))
	v.add_child(Style.label(T.loc(card.name), Style.form(true), 16, Style.INK))
	var st_txt := T.t("counterintel.status." + st)
	if st == "prep":
		st_txt += " (нед. %d)" % int(s.list.cards[card.card_id].get("week", 0))
	v.add_child(Style.label(st_txt, Style.mono(), 12, Style.STAMP_RED if planned else Color(Style.INK, 0.75)))
	b.add_child(v)
	return b


# ——— Выбранное дело ———

static func _can_plan_fresh(s: Dictionary, c: Dictionary, card: Dictionary, a: String) -> String:
	if a == "natural" and card.natural == "":
		return "Естественный провал здесь не обосновать"
	if a == "natural" and int(s.week) + int(c.balance.list.natural_prep_weeks) > int(ArrestWindow.config(c).to):
		return "До закрытия окна не успеть подготовить естественный провал"
	if a == "game" and not card.game:
		return "Для оперативной игры агент не годится"
	return ""


static func _detail(s: Dictionary, c: Dictionary) -> Control:
	var panel := Style.panel(Color("#e8dcb8"), 22)
	panel.name = "card-detail"
	panel.custom_minimum_size = Vector2(DETAIL_W, 0)
	Style.paper(panel, "form")
	var v := Style.vbox(8)
	v.custom_minimum_size.x = DETAIL_W - 44
	var card := ArrestWindow.card(c, Game.card_selected)
	if card.is_empty():
		v.add_child(Style.para(T.t("counterintel.pick"), DETAIL_W - 44, Style.mono(), 14, Color(Style.INK, 0.7)))
		panel.add_child(v)
		return panel
	var w := DETAIL_W - 44
	var st := ArrestWindow.status(s, card.card_id)
	v.add_child(Style.label(T.t("counterintel.damage." + card.damage).to_upper() + " · " + T.t("counterintel.agency." + card.agency), Style.form(true), 13, DAMAGE_COLOR[card.damage]))
	v.add_child(Style.para(T.loc(card.name), w, Style.serif(true), 22, Style.INK))
	v.add_child(Style.para(T.loc(card.role), w, Style.form(), 15, Color(Style.INK, 0.8)))
	v.add_child(Style.hline(Color(Style.INK, 0.3)))
	v.add_child(Style.para(T.loc(card.text), w, Style.mono(), 13, Style.INK))
	v.add_child(Style.para(T.t("counterintel.howard." + ("yes" if card.howard else "no")), w, Style.mono(), 13, Color(Style.INK, 0.85)))
	v.add_child(Style.para(T.t("counterintel.natural." + (card.natural if card.natural != "" else "none")), w, Style.mono(), 13, Color(Style.INK, 0.85)))
	v.add_child(Style.para(T.t("counterintel.game." + ("yes" if card.game else "no")), w, Style.mono(), 13, Color(Style.INK, 0.85)))
	var st_stamp_txt := T.t("counterintel.status." + st)
	if st == "prep":
		st_stamp_txt += " (к нед. %d)" % int(s.list.cards[card.card_id].get("week", 0))
	var stamp := Style.stamp(st_stamp_txt, Style.STAMP_RED, 13, -2)
	stamp.name = "card-status"
	v.add_child(stamp)
	if ArrestWindow.open(s, c) and s.phase != "night":
		var planned: bool = ["arrest", "prep", "game_plan"].has(st)
		var cur_act := "arrest" if st == "arrest" else ("natural" if st == "prep" else ("game" if st == "game_plan" else ""))
		if st == "pending" or planned:
			for a in ["arrest", "natural", "game"]:
				if planned and a == cur_act:
					continue
				var err := _can_plan_fresh(s, c, card, a)
				if err != "":
					# На последней неделе (38) показываем причину недоступности естественного провала.
					if a == "natural" and card.natural != "":
						var db := Style.paper_button("%s — %s" % [T.t("counterintel.action." + a), err], "card-action-" + a + "-disabled")
						db.disabled = true
						db.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
						db.custom_minimum_size.x = w
						v.add_child(db)
					continue
				var fx := ArrestWindow.preview(s, c, card.card_id, a)
				var prefix := ("Сменить на: " if planned else "") + T.t("counterintel.action." + a)
				var label := prefix + " — " + _fx_text(fx)
				var b := Style.paper_button(label, "card-action-" + a)
				if fx.cascade:
					b.add_theme_color_override("font_color", Style.STAMP_RED)
				b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				b.custom_minimum_size.x = w
				var cid: String = card.card_id
				var act_name: String = a
				if planned:
					b.pressed.connect(func():
						Game.dispatch({"type": "list_action", "card_id": cid, "action": "cancel"})
						if Game.last_error == "":
							Game.dispatch({"type": "list_action", "card_id": cid, "action": act_name}))
				else:
					b.pressed.connect(Game.dispatch.bind({"type": "list_action", "card_id": cid, "action": act_name}))
				v.add_child(b)
		if planned:
			var cb := Style.paper_button(T.t("counterintel.action.cancel"), "card-action-cancel")
			cb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cb.custom_minimum_size.x = w
			cb.pressed.connect(Game.dispatch.bind({"type": "list_action", "card_id": card.card_id, "action": "cancel"}))
			v.add_child(cb)
	elif ArrestWindow.open(s, c):
		v.add_child(Style.para(T.t("counterintel.nightNote"), w, Style.mono(), 13, Color(Style.INK, 0.7)))
	panel.add_child(v)
	return panel


static func _fx_text(fx: Dictionary) -> String:
	var parts: Array = []
	if int(fx.mole_hunt) != 0:
		parts.append("%s %s" % [T.t("risk.mole_hunt"), Fmt.signed(int(fx.mole_hunt))])
	if int(fx.pressure) != 0:
		parts.append("%s %s" % [T.t("risk.moscow_pressure"), Fmt.signed(int(fx.pressure))])
	if fx.cascade:
		parts.append(T.t("counterintel.cascade"))
	return ", ".join(parts) if not parts.is_empty() else T.t("cipher.fx.none")
