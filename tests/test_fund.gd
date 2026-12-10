extends TestCase
## Валютные средства не уходят в минус: платные решения, резолюции, задания и разговоры
## требуют свободных денег, а расходы на подготовленные выходы отложены до вечера.


func _wednesday() -> Dictionary:
	return H.play(self, H.fresh(), H.quiet_week() + H.quiet_week() + [H.NEXT]).state


func test_planned_ops_reserve_expense() -> void:
	var c := H.content()
	var expense := int(c.balance.finance.op_expense_usd)
	var s := _wednesday()
	s.fund_usd = expense + 100
	var r := Campaign.dispatch(s, c, H.plan("op_a1_recon_first_virginia"))
	eq(r.error, "", "на первый выход денег хватает")
	eq(Campaign.free_fund(r.state, c), 100, "расход на выход отложен")
	var r2 := Campaign.dispatch(r.state, c, H.plan("op_a1_recon_potomac_cellar"))
	ok(r2.error.contains("отложено на подготовленные выходы"), "второй выход не на что готовить: " + r2.error)


func test_cost_error() -> void:
	var c := H.content()
	var s := _wednesday()
	s.fund_usd = 2000
	eq(Campaign.cost_error(s, c, 0), "", "без расхода — без ошибки")
	eq(Campaign.cost_error(s, c, 5000), "", "приход денег не проверяется")
	eq(Campaign.cost_error(s, c, -2000), "", "ровно на всё — можно")
	ok(Campaign.cost_error(s, c, -2001).contains("нужно 2001 долларов, в наличии 2000"), "сумма и остаток в тексте")


func test_resolution_needs_money() -> void:
	var c := H.content()
	var s := _wednesday()
	var cab := Campaign.cable_by_id(c, "cable_a2_w16_centre_assessment")
	var paid: Dictionary = cab.resolution.options.filter(func(o): return int(o.effects.get("fund_usd", 0)) < 0)[0]
	var free: Dictionary = cab.resolution.options.filter(func(o): return int(o.effects.get("fund_usd", 0)) == 0)[0]
	s.delivered_cables.append(cab.cable_id)
	s.fund_usd = 0
	ok(Paperwork.resolve_error(s, c, cab.cable_id, paid.option_id).contains("Не хватает"), "платная резолюция без денег")
	eq(Paperwork.resolve_error(s, c, cab.cable_id, free.option_id), "", "бесплатная — можно")
	var r := Campaign.dispatch(s, c, {"type": "resolve_document", "cable_id": cab.cable_id, "option_id": paid.option_id})
	ok(r.error != "", "движок тоже отклоняет")


func test_every_costly_decision_has_free_option() -> void:
	for d in H.content().decisions:
		ok(d.options.any(func(o): return int(o.effects.get("fund_usd", 0)) >= 0), "у решения %s есть вариант без расходов" % d.decision_id)


func test_conversation_cost() -> void:
	var c := H.content()
	var d := Meeting.dialog_by_id(c, "dlg_c_driver")
	eq(Meeting.fund_cost(d), int(d.success.fund_usd), "расход разговора — из итога")
	eq(Meeting.fund_cost(Meeting.dialog_by_id(c, "dlg_c_yasenevo")), 0, "приход денег — не расход")


func test_task_cost() -> void:
	var t := CentreTasks.by_id(H.content(), "task_a3_kronos")
	var answers := {}
	var paid := 0
	for q in t.questions:
		for o in q.get("options", []):
			if int(o.get("effects", {}).get("fund_usd", 0)) < 0:
				answers[q.q_id] = o.id
				paid += int(o.effects.fund_usd)
	ok(paid < 0, "в задании есть платное предложение")
	eq(CentreTasks.fund_cost(t, answers), paid)


func test_autoplay_fund_never_negative() -> void:
	for st in ["careful", "rush", "spendthrift"]:
		var res := H.autoplay(st)
		for snap in res.snapshots:
			if int(snap.fund) < 0:
				ok(false, "%s: валютные средства %d на неделе %d" % [st, snap.fund, snap.week])
				break


func test_costly_decision_rejected_without_money() -> void:
	var c := H.content()
	var s := H.act3_state()
	s.clues.append("clue_mendoza_engagement")
	ok(Decisions.pending(s, c).any(func(d): return d.decision_id == "dec_a3_wedding"), "решение о свадьбе ждёт")
	s.fund_usd = 5000
	var r := Campaign.dispatch(s, c, {"type": "decide", "decision_id": "dec_a3_wedding", "option_id": "reserve"})
	ok(r.error.contains("нужно 10000 долларов"), "резерв не на что сделать: " + r.error)
	r = Campaign.dispatch(s, c, {"type": "decide", "decision_id": "dec_a3_wedding", "option_id": "keep"})
	eq(r.error, "", "бесплатный вариант доступен")
	eq(r.state.fund_usd, 5000)
