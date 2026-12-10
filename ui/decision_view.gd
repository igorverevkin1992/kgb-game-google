class_name DecisionView
## Решение резидента на столе: служебная записка с вариантами. У каждого варианта видны
## последствия (никаких скрытых чисел); после выбора — штамп и итог.

const W := 900.0
const FX := ["sog_heat", "mole_hunt", "treasury", "moscow_pressure"]


static func build(d: Dictionary) -> Control:
	var s: Dictionary = Game.state
	var chosen: String = s.decisions.get(d.decision_id, "")
	var sb := Style.box(Style.PAPER, Color(0, 0, 0, 0), 0, 0, 0)
	sb.content_margin_left = 56
	sb.content_margin_right = 48
	sb.content_margin_top = 36
	sb.content_margin_bottom = 40
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 14
	var p := PanelContainer.new()
	p.name = "decision"
	p.set_meta("decision", d.decision_id)
	p.set_meta("chosen", chosen)
	p.add_theme_stylebox_override("panel", sb)
	Style.paper(p, "form")
	var v := Style.vbox(12)
	v.custom_minimum_size.x = W - 104
	var head := Style.hbox(16)
	var kick := Style.label(T.t("decision.kicker").to_upper(), Style.form(true), 14, Style.STAMP_RED)
	kick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(kick)
	head.add_child(Style.label(T.loc(d.sender), Style.form(), 14, Color(Style.INK, 0.65)))
	v.add_child(head)
	v.add_child(Style.para(T.loc(d.title), W - 104, Style.serif(true), 26, Style.INK))
	v.add_child(Style.hline(Color(Style.INK, 0.3)))
	v.add_child(Style.para(T.loc(d.text), W - 104, Style.mono(), 16, Style.INK))
	# Текущие значения всех затрагиваемых шкал и фонда — для осознанного выбора.
	var ctx_parts := _current_context(s, d.options)
	if not ctx_parts.is_empty():
		var ctx_bar := Style.panel(Color(Style.INK, 0.06), 8, Color(Style.INK, 0.25), 1)
		ctx_bar.add_child(Style.para("Сейчас: " + " · ".join(ctx_parts), W - 124, Style.mono(), 13, Style.INK))
		v.add_child(ctx_bar)
	for o in d.options:
		var danger := _danger_warning(s, o.effects)
		var border := Style.STAMP_RED if (chosen == "" and danger != "") else Color(Style.INK, 0.35)
		var bg := Color("#e9c46a55") if chosen == o.option_id else (Color(Style.STAMP_RED, 0.08) if (chosen == "" and danger != "") else Color(0, 0, 0, 0.05))
		var box := Style.panel(bg, 14, border, 2 if (chosen == "" and danger != "") else 1)
		var ov := Style.vbox(6)
		ov.add_child(Style.para(T.loc(o.label), W - 140, Style.form(true), 17, Style.INK))
		ov.add_child(Style.para(effects_text(o.effects), W - 140, Style.mono(), 13, Color(Style.INK, 0.8)))
		if chosen == "" and danger != "":
			ov.add_child(Style.para(danger, W - 140, Style.form(true), 14, Style.STAMP_RED))
		if chosen == "":
			var b := Style.paper_button(T.t("decision.choose"), "decide-%s-%s" % [d.decision_id, o.option_id])
			b.pressed.connect(Game.dispatch.bind({"type": "decide", "decision_id": d.decision_id, "option_id": o.option_id}))
			var cost := Campaign.cost_error(Game.state, Game.content, int(o.effects.get("fund_usd", 0)))
			b.disabled = cost != ""
			var row := Style.hbox(8)
			row.add_child(b)
			ov.add_child(row)
			if cost != "":
				var no := Style.para(cost, W - 140, Style.mono(), 13, Style.STAMP_RED)
				no.name = "decide-cost-" + o.option_id
				ov.add_child(no)
		elif chosen == o.option_id:
			ov.add_child(Style.stamp(T.t("decision.stamp"), Style.STAMP_RED, 14, -3))
			var out := Style.para(T.loc(o.outcome), W - 140, Style.serif(false, true), 16, Style.INK)
			out.name = "decision-outcome"
			ov.add_child(out)
		box.add_child(ov)
		v.add_child(box)
	p.add_child(v)
	return p


static func _current_context(s: Dictionary, options: Array) -> Array:
	var seen := {}
	var out: Array = []
	for o in options:
		var fx: Dictionary = o.effects
		for r in FX:
			if int(fx.get(r, 0)) != 0 and not seen.has(r):
				seen[r] = true
				out.append("%s %d%%" % [T.t("risk." + r), int(s.risks[r])])
		if int(fx.get("centre_trust", 0)) != 0 and not seen.has("trust"):
			seen["trust"] = true
			out.append("%s %d%%" % [T.t("analyst.trust"), int(s.centre_trust)])
		if int(fx.get("family", 0)) != 0 and not seen.has("family"):
			seen["family"] = true
			out.append("%s %d%%" % [T.t("analyst.family"), int(s.get("family", 60))])
		if int(fx.get("fund_usd", 0)) != 0 and not seen.has("fund"):
			seen["fund"] = true
			out.append(Fmt.usd(int(s.fund_usd)))
	return out


static func _danger_warning(s: Dictionary, fx: Dictionary) -> String:
	var warns: Array = []
	for r in FX:
		var val := int(fx.get(r, 0))
		if val <= 0:
			continue
		if r == "mole_hunt" and s.get("flags", []).has("treasury_audit"):
			val = int(round(val * float(Game.content.balance.treasury.audit_mole_hunt_multiplier)))
		var after := int(s.risks[r]) + val
		if after >= 100:
			warns.append("%s достигнет 100%%!" % T.t("risk." + r))
		elif after >= 75:
			warns.append("%s вырастет до %d%% (опасная зона)" % [T.t("risk." + r), after])
	return " · ".join(warns)


static func effects_text(fx: Dictionary) -> String:
	var parts: Array = []
	for r in FX:
		var val := int(fx.get(r, 0))
		if val != 0:
			if r == "mole_hunt" and val > 0 and Game.state.get("flags", []).has("treasury_audit"):
				val = int(round(val * float(Game.content.balance.treasury.audit_mole_hunt_multiplier)))
			parts.append("%s %s" % [_lower_first(T.t("risk." + r)), Fmt.signed(val)])
	if int(fx.get("centre_trust", 0)) != 0:
		parts.append(T.t("cipher.fx.trust", {"d": Fmt.signed(int(fx.centre_trust))}))
	if int(fx.get("family", 0)) != 0:
		parts.append(T.t("family.fxShort", {"d": Fmt.signed(int(fx.family))}))
	if int(fx.get("fund_usd", 0)) != 0:
		parts.append(T.t("cipher.fx.fund", {"usd": Fmt.usd(int(fx.fund_usd))}))
	var lt: String = fx.get("loyalty_target", "")
	if lt != "" and int(fx.get("loyalty", 0)) != 0:
		var tname := T.loc(Campaign.target_by_id(Game.content, lt).get("name", {"ru": lt}))
		parts.append("лояльность %s %s" % [tname, Fmt.signed(int(fx.loyalty))])
	if int(fx.get("weekly_sog_heat", 0)) != 0:
		parts.append(T.t("decision.weekly", {"d": Fmt.signed(int(fx.weekly_sog_heat))}))
	if String(fx.get("operative_out", "")) != "":
		parts.append(T.t("decision.operativeOut", {"name": T.loc(Delegation.operative(Game.content, fx.operative_out).get("name", {"ru": fx.operative_out}))}))
	if String(fx.get("away_operative", "")) != "" and int(fx.get("away_weeks", 0)) > 0:
		parts.append(T.t("decision.away", {"name": T.loc(Delegation.operative(Game.content, fx.away_operative).get("name", {"ru": fx.away_operative})).get_slice(" — ", 0), "n": "%d %s" % [int(fx.away_weeks), Fmt.plural(int(fx.away_weeks), "неделю", "недели", "недель")]}))
	return T.t("decision.effects", {"list": ", ".join(parts) if not parts.is_empty() else T.t("cipher.fx.none")})


## «Наружка ФБР» в середине фразы — «наружка ФБР».
static func _lower_first(text: String) -> String:
	return text.left(1).to_lower() + text.substr(1)

