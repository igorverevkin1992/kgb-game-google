extends TestCase
## Регрессионные тесты по итогам глубокого аудита (Этапы 1–5):
## A1–A8, B1–B10, C1–C9, D3.


func test_nbsp_clue_chunks_match_rendered_text() -> void:
	var c := ContentLoader.game_content()
	for clue in c.clues:
		if not clue.has("chunk"):
			continue
		var chunk := T.nbsp(String(clue.chunk))
		if clue.source.channel == "document":
			var cable := Campaign.cable_by_id(c, clue.source.from)
			ok(not cable.is_empty(), "документ %s существует" % clue.source.from)
			if not cable.is_empty():
				ok(T.loc(cable.body).contains(chunk), "A1: фрагмент %s найден после T.nbsp()" % clue.clue_id)
		elif clue.source.channel == "agent" and clue.has("report"):
			ok(T.loc(clue.report).contains(chunk), "A1: донесение %s содержит фрагмент после T.nbsp()" % clue.clue_id)


func test_schema_opt_null_default() -> void:
	var field := Schema.opt(Schema.nullable(Schema.s()), null)
	ok(field.has("default"), "A6: Schema.opt с default = null добавляет ключ default")
	eq(field.get("default"), null, "A6: значение по умолчанию — null")
	var no_def := Schema.opt(Schema.s())
	ok(not no_def.has("default"), "A6: Schema.opt без default не добавляет ключ default")


func test_finance_parts_one_no_exploit_and_min_amount() -> void:
	var c := ContentLoader.game_content()
	var s: Dictionary = Campaign.new_campaign(c).state
	s.act = 3
	s.week = 25
	s.phase = "day"
	s.fund_usd = 50000
	s.targets["tar_vargas_ellen"].recruited = true
	s.agents["tar_vargas_ellen"] = {"loyalty": 70, "promised_usd": 15000, "paid_usd": 0, "lifestyle": 0, "unstable": false, "promise_kept": false, "trace": 0}
	var bad := Finance.plan(s, c, "tar_vargas_ellen", 2, "cash", 3)
	ok(bad.error != "", "B4: amount < parts отклоняется")
	var r1 := Campaign.dispatch(s, c, {"type": "pay_agent", "target_id": "tar_vargas_ellen", "amount": 6000, "instrument": "cash", "parts": 1})
	eq(r1.error, "", "первый транш 6000 проходит")
	var r2 := Campaign.dispatch(r1.state, c, {"type": "pay_agent", "target_id": "tar_vargas_ellen", "amount": 6000, "instrument": "cash", "parts": 1})
	eq(r2.error, "", "второй транш 6000 в ту же неделю проходит")
	ok(r2.events.any(func(e): return e.type == "ctr_filed"), "A7: два наличных транша по 6000 за неделю вызывают CTR 4789")


func test_steam_bridge_statuses_have_i18n() -> void:
	for st in ["absent", "not_running", "ready"]:
		ok(T.has("steam." + st), "A8: в i18n/ru.json есть ключ steam." + st)


func test_kronos_absent_ending_and_act4_goal() -> void:
	var c := ContentLoader.game_content()
	var s: Dictionary = Campaign.new_campaign(c).state
	s.act = 4
	s.week = 45
	s.flags.append(ArrestWindow.WINDOW_CLOSED_FLAG)
	s.flags.append(Polygraph.ABSENT_FLAG)
	s.flags.append("recruited_tar_caldwell_arthur")
	s.targets["tar_caldwell_arthur"].recruited = true
	eq(Endings.final(s, c), "shadow_exchange", "A4: kronos_absent ведёт к shadow_exchange")


func test_arrest_window_natural_deadline_and_audit_preview() -> void:
	var c := ContentLoader.game_content()
	var cfg := ArrestWindow.config(c)
	var s: Dictionary = Campaign.new_campaign(c).state
	s.act = ArrestWindow.act_of(c)
	s.week = int(cfg.to)
	s.list = ArrestWindow.new_state(c)
	var nat_card := ""
	for card in c.list:
		if String(card.get("natural", "")) != "":
			nat_card = card.card_id
			break
	ok(nat_card != "", "есть карточка с естественным провалом")
	ok(ArrestWindow.action_error(s, c, nat_card, "natural") != "", "B7: natural запрещён на последней неделе окна")
	s.week = int(cfg.from)
	var p1 := ArrestWindow.preview(s, c, c.list[0].card_id, "arrest")
	s.flags.append("treasury_audit")
	var p2 := ArrestWindow.preview(s, c, c.list[0].card_id, "arrest")
	eq(int(p2.mole_hunt), int(p1.mole_hunt) * 2, "B13: preview учитывает treasury_audit x2")


func test_fmt_plural_negative() -> void:
	eq(Fmt.plural(-1, "доллар", "доллара", "долларов"), "доллар", "D3: -1 доллар")
	eq(Fmt.plural(-2, "доллар", "доллара", "долларов"), "доллара", "D3: -2 доллара")
	eq(Fmt.plural(-5, "доллар", "доллара", "долларов"), "долларов", "D3: -5 долларов")


func test_story_flags_have_mechanical_and_epilogue_effects() -> void:
	var c := ContentLoader.game_content()
	var s: Dictionary = Campaign.new_campaign(c).state
	var e := Polygraph.exam_def(c)
	s.polygraph = Polygraph.new_state(s, c, e)
	var base_sm := Polygraph.prep_summary(s, c)
	s.flags.append("fbi_photo_dinner")
	s.flags.append("kronos_tradecraft")
	var mod_sm := Polygraph.prep_summary(s, c)
	eq(int(mod_sm.skepticism), int(base_sm.skepticism) + 6, "fbi_photo_dinner повышает скепсис на полиграфе")
	eq(int(mod_sm.stability), int(base_sm.stability) + 3, "kronos_tradecraft повышает устойчивость на полиграфе")
	s.flags.append("legend_strengthened")
	var mod2 := Polygraph.prep_summary(s, c)
	eq(int(mod2.skepticism), int(mod_sm.skepticism) - 5, "legend_strengthened снижает скепсис на полиграфе")
	var rep1 := Cipher.report_effects(s, c, "embellished")
	s.flags.append("inspector_hostile")
	var rep2 := Cipher.report_effects(s, c, "embellished")
	ok(float(rep2.lie_chance) > float(rep1.lie_chance), "inspector_hostile повышает шанс раскрытия приукрашивания")
	s.ending = "clean_triumph"
	s.flags.append("rome_handover_agreed")
	ok(Archive.epilogue(s, c).any(func(a): return a.id == "arc_fate_rome_agreed"), "rome_handover_agreed открывает лист хроники")
