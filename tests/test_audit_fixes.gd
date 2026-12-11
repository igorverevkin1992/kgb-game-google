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


func test_board_unpin_clue_and_motive_general_guard() -> void:
	var c := ContentLoader.game_content()
	var s: Dictionary = Campaign.new_campaign(c).state
	var v := "tar_vargas_ellen"
	s.targets[v].unlocked = true
	s.clues.append("clue_vargas_clinic_debt")
	s.clues.append("clue_vargas_hospital_calls")
	s.clues.append("clue_vargas_bank_position")
	# Мотивационную улику нельзя приколоть в общее поле (защита от тупика).
	var bad := Campaign.dispatch(s, c, {"type": "pin_clue", "clue_id": "clue_vargas_clinic_debt", "target_id": v, "axis": ""})
	ok(bad.error != "", "UX 1.3: мотивационная улика в общее поле отклоняется")
	var r1 := Campaign.dispatch(s, c, {"type": "pin_clue", "clue_id": "clue_vargas_clinic_debt", "target_id": v, "axis": "money"})
	eq(r1.error, "", "улика приколота к оси money")
	ok(r1.state.pinned.any(func(p): return p.clue_id == "clue_vargas_clinic_debt" and p.target_id == v and p.axis == "money"), "улика есть на оси money")
	var r2 := Campaign.dispatch(r1.state, c, {"type": "unpin_clue", "clue_id": "clue_vargas_clinic_debt", "target_id": v, "axis": "money"})
	eq(r2.error, "", "UX 1.3: до утверждения заключения улику можно снять")
	ok(not r2.state.pinned.any(func(p): return p.clue_id == "clue_vargas_clinic_debt" and p.target_id == v), "улика снята с оси money")
	# После утверждения заключения снимать улики нельзя.
	var s2 := H.run(r2.state, [
		{"type": "pin_clue", "clue_id": "clue_vargas_clinic_debt", "target_id": v, "axis": "money"},
		{"type": "pin_clue", "clue_id": "clue_vargas_hospital_calls", "target_id": v, "axis": "money"},
		{"type": "pin_clue", "clue_id": "clue_vargas_bank_position", "target_id": v, "axis": ""},
		{"type": "submit_analysis", "target_id": v, "axis": "money", "access": "cia_staff_accounts", "channel": "false_flag"},
	])
	var locked := Campaign.dispatch(s2, c, {"type": "unpin_clue", "clue_id": "clue_vargas_clinic_debt", "target_id": v, "axis": "money"})
	ok(locked.error != "", "после утверждения заключения unpin_clue запрещён")


func test_polygraph_unprep_verdict_checks_and_curves() -> void:
	var c := ContentLoader.game_content()
	var e := Polygraph.exam_def(c)
	var s: Dictionary = H.act4_state(["tar_caldwell_arthur", "tar_jenkins_clara"])
	s.week = int(e.week)
	s.phase = "day"
	s.polygraph = Polygraph.new_state(s, c, e)
	var r1 := Campaign.dispatch(s, c, {"type": "polygraph_prep", "prep_id": "prep_sleep_order"})
	eq(r1.error, "", "пункт инструктажа выбран")
	eq(r1.state.polygraph.prep.size(), 1)
	var r2 := Campaign.dispatch(r1.state, c, {"type": "polygraph_unprep", "prep_id": "prep_sleep_order"})
	eq(r2.error, "", "UX 5.2: пункт инструктажа можно отменить до реальной проверки")
	eq(r2.state.polygraph.prep.size(), 0)
	# На реальной проверке отмена запрещена; кривые не раздуваются от рационализаций.
	var r3 := Campaign.dispatch(r1.state, c, {"type": "polygraph_start", "rehearsal": false})
	eq(r3.error, "", "проверка началась")
	var locked := Campaign.dispatch(r3.state, c, {"type": "polygraph_unprep", "prep_id": "prep_sleep_order"})
	ok(locked.error != "", "во время реальной проверки unprep запрещён")
	var x: Dictionary = r3.state.polygraph.exam.duplicate(true)
	x.lines = [
		{"q_id": "q1", "choice_id": "c1", "kind": "control_comparison", "peak": 40, "spike": false, "rapport": 60},
		{"q_id": "q2", "choice_id": "c2", "kind": "relevant_critical", "peak": 55, "spike": true, "rapport": 55},
		{"q_id": "", "choice_id": "r1", "kind": "rationalization", "peak": 0, "spike": false},
	]
	var crv := Polygraph.curves(x)
	eq(crv.size(), 2, "UX 1.4: рационализация не добавляет лишний слот на ленту")
	ok(crv[1].get("rationalized", false), "пик помечен как объяснённый")
	var checks := Polygraph.verdict_checks(c, x, e.exam_id)
	ok(checks.size() >= 2, "UX 5.2: verdict_checks возвращает разбор условий")


func test_tutorial_sent_report_requires_sunday() -> void:
	var c := ContentLoader.game_content()
	var s: Dictionary = Campaign.new_campaign(c).state
	s.phase = "morning"
	ok(not Tutorial.ready("sent_report", s, c), "UX 1.10: шаг доклада не готов в понедельник")
	s.phase = "day"
	ok(not Tutorial.ready("sent_report", s, c), "шаг доклада не готов в среду")
	s.phase = "night"
	ok(Tutorial.ready("sent_report", s, c), "шаг доклада готов в воскресенье")


func test_telemetry_summary_acts_funnel() -> void:
	var sessions := [[
		{"type": "start", "t": 1, "ctx": {"act": 1, "week": 1, "phase": "morning", "view": ""}},
		{"type": "event", "t": 10, "e": "act_completed", "act": 1, "ctx": {"act": 1, "week": 6, "phase": "night", "view": ""}},
		{"type": "event", "t": 20, "e": "act_completed", "act": 2, "ctx": {"act": 2, "week": 16, "phase": "night", "view": ""}},
		{"type": "stuck", "t": 25, "ctx": {"act": 3, "week": 17, "phase": "day", "view": "map"}},
	]]
	var sm := TelemetrySummary.summarize(sessions)
	eq(int(sm.acts_done.get(1, 0)), 1, "воронка считает завершение 1-й фазы")
	eq(int(sm.acts_done.get(2, 0)), 1, "воронка считает завершение 2-й фазы")
	var txt := TelemetrySummary.format(sm)
	ok(txt.contains("среда"), "UX 6.5: названия дней недели обновлены")
	ok(txt.contains("Воронка по фазам"), "UX 6.5: сводка включает воронку по фазам")


func test_inspector_hostile_applied_in_lie_check() -> void:
	var c := ContentLoader.game_content()
	var s: Dictionary = Campaign.new_campaign(c).state
	var base := Cipher.lie_uncover_chance(s, c, "embellished")
	s.flags.append("inspector_hostile")
	ok(Cipher.lie_uncover_chance(s, c, "embellished") > base + 0.14, "H1: inspector_hostile повышает шанс вскрытия приписки")
	s.flags = ["inspector_satisfied"]
	ok(Cipher.lie_uncover_chance(s, c, "embellished") < base, "inspector_satisfied снижает шанс вскрытия")


func test_unpin_clue_matches_axis_on_multi_axis_clue() -> void:
	var c := ContentLoader.game_content()
	var s: Dictionary = Campaign.new_campaign(c).state
	var cal := "tar_caldwell_arthur"
	s.targets[cal].unlocked = true
	s.clues.append("clue_caldwell_jaguar")
	s = Campaign.dispatch(s, c, {"type": "pin_clue", "clue_id": "clue_caldwell_jaguar", "target_id": cal, "axis": "money"}).state
	s = Campaign.dispatch(s, c, {"type": "pin_clue", "clue_id": "clue_caldwell_jaguar", "target_id": cal, "axis": "ego"}).state
	var r := Campaign.dispatch(s, c, {"type": "unpin_clue", "clue_id": "clue_caldwell_jaguar", "target_id": cal, "axis": "ego"})
	eq(r.error, "", "H2: снятие второй оси двухосевой улики")
	ok(r.state.pinned.any(func(p): return p.clue_id == "clue_caldwell_jaguar" and p.axis == "money"), "ось money осталась приколотой")
	ok(not r.state.pinned.any(func(p): return p.clue_id == "clue_caldwell_jaguar" and p.axis == "ego"), "ось ego снята")


func test_polygraph_prep_blocked_during_rehearsal() -> void:
	var c := ContentLoader.game_content()
	var e := Polygraph.exam_def(c)
	var s: Dictionary = H.act4_state(["tar_caldwell_arthur", "tar_jenkins_clara"])
	s.week = int(e.week)
	s.phase = "day"
	s.polygraph = Polygraph.new_state(s, c, e)
	s = Campaign.dispatch(s, c, {"type": "polygraph_prep", "prep_id": "prep_sleep_order"}).state
	s = Campaign.dispatch(s, c, {"type": "polygraph_start", "rehearsal": true}).state
	ok(Campaign.dispatch(s, c, {"type": "polygraph_prep", "prep_id": "prep_ban_pills"}).error != "", "M2: подготовка заблокирована во время репетиции")
	ok(Campaign.dispatch(s, c, {"type": "polygraph_unprep", "prep_id": "prep_sleep_order"}).error != "", "M2: отмена подготовки заблокирована во время репетиции")


func test_list_action_direct_switch_and_contest_sunday_guard() -> void:
	var c := ContentLoader.game_content()
	var s: Dictionary = H.act4_state()
	var r1 := Campaign.dispatch(s, c, {"type": "list_action", "card_id": "card_k_officer", "action": "arrest"})
	eq(r1.error, "")
	var r2 := Campaign.dispatch(r1.state, c, {"type": "list_action", "card_id": "card_k_officer", "action": "natural"})
	eq(r2.error, "", "M8: прямое переключение меры без отмены работает за один dispatch")
	eq(ArrestWindow.status(r2.state, "card_k_officer"), "prep")
	var night: Dictionary = r2.state.duplicate(true)
	night.phase = "night"
	ok(Campaign.dispatch(night, c, {"type": "contest_quota"}).error != "", "в воскресенье квоту оспорить нельзя")


func test_narrative_flags_carryover_and_ending_notes() -> void:
	var c := ContentLoader.game_content()
	var s: Dictionary = H.act4_state(["tar_caldwell_arthur"])
	s.centre_trust = int(c.balance.list.contest_min_trust) - 3
	ok(not ArrestWindow.contest_granted(s, c), "без yasenevo_backed доверия не хватает")
	s.flags.append("yasenevo_backed")
	ok(ArrestWindow.contest_granted(s, c), "yasenevo_backed снижает порог оспаривания квоты")
	s.flags.append_array(["mendoza_paid", "vargas_handed", "natasha_told", "successor_ready"])
	var ns := Endings.notes(s)
	ok(ns.has("mendoza_paid") and ns.has("vargas_handed") and ns.has("natasha_told") and ns.has("successor_ready"), "новые флаги отражаются в Endings.notes")

