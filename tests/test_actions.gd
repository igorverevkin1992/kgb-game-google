extends TestCase
## Неполные и неверные действия отклоняются по-русски и не роняют движок (аудит, декабрь 2026).
## Ошибка скрипта здесь — провал прогона (tools/test.sh ищет SCRIPT ERROR).

const TYPES := ["advance_phase", "close_act", "read_cables", "read_cable", "plan_op", "cancel_op", "resolve_op",
	"recruitment", "take_clue", "pin_clue", "unpin_clue", "submit_analysis", "use_hint", "start_meeting", "meeting_turn",
	"meeting_offer", "meeting_abort", "pay_agent", "decide", "reply_letter", "resolve_document", "inspect_detail",
	"answer_task", "check_package", "accept_package", "reject_package", "list_action", "contest_quota",
	"restrain_agent", "polygraph_prep", "polygraph_unprep", "polygraph_start", "polygraph_answer", "polygraph_rationalize",
	"verify_cable", "submit_report"]
## Значения не того типа во всех полях.
const GARBAGE := {"cable_id": 5, "op_id": null, "target_id": [], "clue_id": {}, "tone": 1.5, "amount": "много",
	"parts": null, "route": "нет", "choices": [], "answers": "все", "option_id": 0, "rehearsal": "да",
	"decision": 3, "operative": 4, "time": [], "cable_ids": {}, "axis": 1, "access": null, "channel": false}


func _states() -> Array:
	var c := H.content()
	var out: Array = [H.fresh()]
	var s := H.fresh()
	for i in 3:
		s = Campaign.dispatch(s, c, H.NEXT).state
		out.append(s)
	out.append(H.act3_state(["tar_caldwell_arthur"]))
	out.append(H.act4_state())
	return out


func test_empty_actions_rejected() -> void:
	var c := H.content()
	for s in _states():
		for t in TYPES:
			if t == "advance_phase" or t == "read_cables" or t == "close_act":
				continue  # действия без полей
			var r := Campaign.dispatch(s, c, {"type": t})
			ok(r.error != "" or t in ["meeting_abort", "accept_package", "reject_package", "contest_quota", "check_package"], "%s без полей отклонено (неделя %d, %s)" % [t, s.week, s.phase])


func test_garbage_actions_do_not_crash() -> void:
	var c := H.content()
	for s in _states():
		for t in TYPES:
			var a := GARBAGE.duplicate()
			a.type = t
			var r := Campaign.dispatch(s, c, a)
			ok(r.has("error"), t)
	eq(Campaign.dispatch(H.fresh(), c, {}).error, "Неизвестное действие")
	eq(Campaign.dispatch(H.fresh(), c, {"type": 7}).error, "Неизвестное действие")
