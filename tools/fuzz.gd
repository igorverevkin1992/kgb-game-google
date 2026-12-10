extends SceneTree
## Фаззер движка: случайные (в том числе бессмысленные) действия от снимков кампании, после
## каждого — проверка инвариантов: шкалы и Доверие 0–100, валютные средства не в минусе,
## сохранение записывается и загружается. Снимки — недели прохождения исследователя.
## Запуск: tools/fuzz.sh [шагов на снимок, по умолчанию 200] [зерно]

const TONES := ["empathy", "pragmatic", "pressure", "ego"]

var rng := RandomNumberGenerator.new()
var c: Dictionary
var problems: Array = []


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var steps := int(args[0]) if args.size() > 0 else 200
	rng.seed = int(args[1]) if args.size() > 1 else 1985
	c = ContentLoader.game_content()
	var snaps := _snapshots()
	print("Снимков: %d, шагов на снимок: %d" % [snaps.size(), steps])
	var done := 0
	for s0 in snaps:
		var s: Dictionary = s0
		for i in steps:
			var a := _action(s)
			var r := Campaign.dispatch(s, c, a)
			done += 1
			if r.error == "":
				s = r.state
				_check(s, a)
			if s.ending != null:
				break
	print("Действий: %d, нарушений: %d" % [done, problems.size()])
	for p in problems.slice(0, 30):
		print("  ✗ " + p)
	quit(1 if not problems.is_empty() else 0)


## Состояния по неделям прохождения: исследователь с зерном 0 (через Autoplay с записью).
func _snapshots() -> Array:
	var out: Array = []
	var res := Autoplay.run(c, "explore_0", "", {}, true)
	for st in res.states:
		out.append(st)
	return out


func _check(s: Dictionary, a: Dictionary) -> void:
	var where := "неделя %d, %s, действие %s" % [s.week, s.phase, JSON.stringify(a)]
	for k in s.risks:
		if int(s.risks[k]) < 0 or int(s.risks[k]) > 100:
			problems.append("%s: шкала %s = %d" % [where, k, s.risks[k]])
	if int(s.centre_trust) < 0 or int(s.centre_trust) > 100:
		problems.append("%s: Доверие %d" % [where, s.centre_trust])
	if int(s.fund_usd) < 0:
		problems.append("%s: валютные средства %d" % [where, s.fund_usd])
	if rng.randf() < 0.05:
		var back := Saves.deserialize(Saves.serialize(s), c)
		if not back.ok:
			problems.append("%s: сохранение не загружается: %s" % [where, back.get("error", "")])


func _any(list: Array) -> Variant:
	return list[rng.randi() % list.size()] if not list.is_empty() else ""


## Случайное действие: чаще — осмысленное по текущему состоянию, иногда — мусор.
func _action(s: Dictionary) -> Dictionary:
	var t: String = _any(["advance_phase", "advance_phase", "plan_op", "resolve_op", "decide", "pay_agent",
		"meeting_turn", "meeting_offer", "start_meeting", "take_clue", "pin_clue", "submit_analysis",
		"resolve_document", "answer_task", "reply_letter", "list_action", "polygraph_answer", "submit_report",
		"read_cable", "verify_cable", "inspect_detail", "cancel_op", "close_act", "junk"])
	match t:
		"plan_op":
			return {"type": t, "op_id": _any(Campaign.available_ops(s, c).map(func(o): return o.op_id)),
				"route": Autoplay.route(c), "time": _any(["morning", "day", "evening"])}
		"resolve_op", "cancel_op":
			return {"type": t, "op_id": _any(s.planned_ops), "decision": _any(["continue", "abort"])}
		"decide":
			var d = _any(Decisions.pending(s, c))
			return {"type": t, "decision_id": d.decision_id, "option_id": _any(d.options).option_id} if d is Dictionary else {"type": t}
		"pay_agent":
			return {"type": t, "target_id": _any(Finance.agents(s)), "amount": rng.randi_range(-100, 60000),
				"instrument": _any(["cash", "escrow", "legend"]), "parts": rng.randi_range(0, 6)}
		"meeting_turn":
			return {"type": t, "tone": _any(TONES), "clue_id": _any(s.clues) if rng.randf() < 0.3 else ""}
		"start_meeting":
			return {"type": t, "dialog_id": _any(c.dialogs).dialog_id, "target_id": _any(c.targets).target_id}
		"take_clue", "pin_clue":
			return {"type": t, "clue_id": _any(c.clues).clue_id, "target_id": _any(c.targets).target_id, "axis": _any(["money", "ideology", "compromise", "ego", ""])}
		"submit_analysis":
			return {"type": t, "target_id": _any(c.targets).target_id, "axis": _any(["money", "ideology", "compromise", "ego"]),
				"access": "x", "channel": "y"}
		"resolve_document":
			var cab = _any(Paperwork.waiting(s, c))
			return {"type": t, "cable_id": cab.cable_id, "option_id": _any(cab.resolution.options).option_id} if cab is Dictionary else {"type": t}
		"reply_letter":
			var l = _any(Family.waiting(s, c))
			return {"type": t, "cable_id": l.cable_id, "option_id": _any(l.reply.options).option_id} if l is Dictionary else {"type": t}
		"answer_task":
			var tk = _any(CentreTasks.open_tasks(s, c))
			if not (tk is Dictionary):
				return {"type": t}
			var ans := {}
			for q in tk.questions:
				var opts: Array = CentreTasks.options(s, c, q)
				ans[q.q_id] = _any(opts).id if not opts.is_empty() else ""
			return {"type": t, "task_id": tk.task_id, "answers": ans}
		"list_action":
			return {"type": t, "card_id": _any(c.get("list", [])).get("card_id", "") if not c.get("list", []).is_empty() else "",
				"action": _any(["arrest", "natural", "game", "cancel"])}
		"polygraph_answer":
			var ch: Array = Polygraph.choices(c, s) if s.get("polygraph") != null and s.polygraph.get("exam") != null else []
			return {"type": t, "choice_id": _any(ch).choice_id if not ch.is_empty() else ""}
		"submit_report":
			return {"type": t, "report": _any(["truth", "embellished", "silence"])}
		"read_cable", "verify_cable":
			return {"type": t, "cable_id": _any(s.delivered_cables), "decision": _any(["accept", "query"])}
		"inspect_detail":
			var it = _any(Evidence.arrived(s, c))
			if not (it is Dictionary):
				return {"type": t}
			return {"type": t, "item_id": it.item_id, "detail_id": _any(_any(it.sides).details).detail_id}
		"junk":
			return {"type": _any(["submit_analysis", "pay_agent", "plan_op", "decide", "nonsense"]), "op_id": 7, "amount": "x", "route": {}, "target_id": null}
	return {"type": t}
