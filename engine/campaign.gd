class_name Campaign
## Движок кампании. `dispatch(state, content, action)` — чистая функция: возвращает
## {state, events, error}; исходное состояние не меняется, неверное действие — error по-русски.
## Неделя: утро (почта, донесения агентов) → день (plan_op) → вечер (resolve_op, recruitment)
## → ночь (submit_report: сверка лжи, пересчёт рисков, концовки, следующий акт).
## Действия:
##   {type: "advance_phase"} · {type: "read_cable", cable_id}
##   {type: "plan_op", op_id, route: [3 site_id]} · {type: "cancel_op", op_id}
##   {type: "resolve_op", op_id, decision: "continue"|"abort"}
##   {type: "recruitment", target_id, result: "success"|"failed"|"postponed"}
##   {type: "take_clue", clue_id} — снять улику-фрагмент из документа (любая фаза)
##   {type: "pin_clue", clue_id, target_id, axis} — приколоть улику к досье (axis "" — общее поле)
##   {type: "submit_analysis", target_id, axis, access, channel} — заключение по досье (проверка тройкой)
##   {type: "use_hint", target_id} — подсказка: намёк → документ → ответ
##   {type: "start_meeting", target_id} · {type: "meeting_turn", tone, clue_id?} — вербовочная беседа
##   {type: "meeting_offer"} · {type: "meeting_abort"} — сделать предложение / прервать контакт
##   (`recruitment` — прямой исход без беседы, для тестов и отладки)
##   {type: "pay_agent", target_id, amount, instrument: "cash"|"escrow", parts} — транш (день и вечер)
##   {type: "plan_op", …, operative: "op_…"} — поручить выход подчинённому (resolve_op решает сам)
##   {type: "decide", decision_id, option_id} — решение резидента
##   {type: "verify_cable", cable_id, decision: "accept"|"query"} — сверка директивы (шифроузел)
##   {type: "check_package", channel: "archive"} · {type: "accept_package"} · {type: "reject_package"}
##     — пробный пакет «крота» и проверка на подставу (Dangle)
##   {type: "list_action", card_id, action: "arrest"|"natural"|"game"|"cancel"} — «Окно арестов»
##   {type: "contest_quota"} — оспорить ближайшую квоту Центра · {type: "restrain_agent", target_id}
##     — «притормозить» траты агента (раз в неделю)
##   {type: "polygraph_prep", prep_id} · {type: "polygraph_start", rehearsal: bool}
##   {type: "polygraph_answer", choice_id} · {type: "polygraph_rationalize", option_id} — полиграф ЦРУ
##   {type: "submit_report", report: "truth"|"embellished"|"silence"} — быстрое донесение, или
##   {type: "submit_report", choices: {fact_key: "as_is"|"embellish"|"omit"}, request: "req_…"|""}
##     — шифрограмма из фактов недели (Cipher.week_facts); вид донесения определяет Cipher.classify

const PHASES := ["morning", "day", "evening", "night"]
const RISKS := ["sog_heat", "mole_hunt", "treasury", "moscow_pressure"]
const NEXT_PHASE := {"morning": "day", "day": "evening", "evening": "night"}
## Части недели — дни: понедельник (почта), среда (подготовка), пятница (выходы), воскресенье (доклад).
const PHASE_RU := {"morning": "понедельник", "day": "среда", "evening": "пятница", "night": "воскресенье"}
## Сдвиг дня части недели от понедельника (дата на календаре).
const PHASE_DAY := {"morning": 0, "day": 2, "evening": 4, "night": 6}
## Названия мотивов для сообщений игроку (доска мотивов: Д/И/К/Э).
const AXIS_NAME_RU := {"money": "деньги", "ideology": "идеология", "compromise": "компромат", "ego": "эго"}
const IRONMAN_FLAG := "mode_ironman"
## Демоверсия: кампания заканчивается после фазы campaign.demo.last_act итогом DEMO_END;
## в полной игре такое сохранение продолжается со следующей фазы (continue_full).
const DEMO_FLAG := "mode_demo"
const DEMO_END := "demo_complete"


# ——— Новая кампания ———

## level — уровень сложности (Difficulty: recruit, operative, resident); "" — по умолчанию.
static func new_campaign(raw_content: Dictionary, level := "") -> Dictionary:
	if level == "":
		level = Difficulty.DEFAULT
	var content := Difficulty.for_level(raw_content, level)
	var acts: Array = content.campaign.acts.duplicate()
	acts.sort_custom(func(a, b): return a.act < b.act)
	var first: Dictionary = acts[0]
	var b: Dictionary = content.balance
	var targets := {}
	for t in content.targets:
		targets[t.target_id] = initial_target_state(t)
	var s := {
		"act": first.act,
		"week": first.weeks.from,
		"phase": "morning",
		"risks": b.start.risks.duplicate(),
		"centre_trust": b.start.centre_trust,
		"fund_usd": b.start.fund_usd,
		"flags": [],
		"delivered_cables": [],
		"read_cables": [],
		"clues": [],
		"targets": targets,
		"planned_ops": [],
		"routes": {},
		"op_results": {},
		"site_visits": {},
		"week_failures": 0,
		"week_field_activity": false,
		"lies": [],
		"goal_reached": false,
		"close_requested": false,
		"pinned": [],
		"analysis": {},
		"verified": {},
		"requests": [],
		"meeting": null,
		"tapes": [],
		"agents": {},
		"payments": [],
		"decisions": {},
		"tasks": {},
		"evidence": {},
		"family": int(b.family.start),
		"replies": {},
		"resolutions": {},
		"arrived": {},
		"radio": false,
		"play_seconds": 0,
		"reports": {},
		"away": {},
		"personal_ops": 0,
		"package": null,
		"handled": {},
		"list": null,
		"polygraph": null,
		"rng": b.start.seed,
		"difficulty": level,
		"campaign_id": "",
		"ending": null,
		"log": [],
	}
	var ctx := _ctx(s, content)
	_start_morning(ctx)
	return {"state": s, "events": ctx.events}


static func initial_target_state(t: Dictionary) -> Dictionary:
	return {
		"unlocked": false, "recruited": false, "lost": false, "discovered_axes": [],
		"rapport": t.initial_state.rapport, "paranoia": t.initial_state.paranoia, "reports_delivered": 0,
	}


# ——— Главная функция ———

## Строковые поля действий: недостающие становятся "" (неполное действие отклоняется
## по-русски, а не роняет движок). Числа и словари читаются через get с умолчанием.
## (decision, operative, time — со своими умолчаниями, их не трогаем.)
const STRING_FIELDS := ["type", "access", "action", "axis", "cable_id", "card_id", "channel", "clue_id",
	"instrument", "op_id", "option_id", "prep_id", "result", "target_id", "tone", "choice_id", "dialog_id",
	"decision_id", "item_id", "detail_id", "task_id", "report", "request"]

## Поля-словари и списки: значение другого типа отбрасывается (как будто поля нет).
const SHAPED_FIELDS := {"choices": TYPE_DICTIONARY, "answers": TYPE_DICTIONARY, "route": TYPE_ARRAY, "cable_ids": TYPE_ARRAY,
	"amount": TYPE_INT, "parts": TYPE_INT, "rehearsal": TYPE_BOOL, "cancel": TYPE_BOOL,
	"operative": TYPE_STRING, "time": TYPE_STRING, "decision": TYPE_STRING}


static func dispatch(state: Dictionary, raw_content: Dictionary, raw_action: Dictionary) -> Dictionary:
	var action := raw_action.duplicate()
	for k in STRING_FIELDS:
		if not (action.get(k) is String):
			action[k] = str(action[k]) if action.get(k) is StringName else ""
	for k in SHAPED_FIELDS:
		if action.has(k) and typeof(action[k]) != SHAPED_FIELDS[k]:
			# Числа из JSON приходят float — их оставляем целыми.
			if SHAPED_FIELDS[k] == TYPE_INT and action[k] is float:
				action[k] = int(action[k])
			elif SHAPED_FIELDS[k] == TYPE_STRING and action[k] is StringName:
				action[k] = str(action[k])
			else:
				action.erase(k)
	# Числа баланса — с поправками уровня сложности этой кампании.
	var content := Difficulty.of(raw_content, state)
	if state.ending != null:
		return _reject(state, "Операция завершена")
	var s: Dictionary = state.duplicate(true)
	var ctx := _ctx(s, content)
	var phase_ru: String = PHASE_RU[s.phase]
	match action.type:
		"advance_phase":
			if not NEXT_PHASE.has(s.phase):
				return _reject(state, "В воскресенье неделя закрывается докладом в Центр")
			if s.meeting != null:
				return _reject(state, "Идёт встреча: сделайте вербовочное предложение или прервите контакт")
			if s.phase == "evening" and not s.planned_ops.is_empty():
				return _reject(state, "Не проведены выходы: %s" % ", ".join(s.planned_ops.map(func(id): return _op_title(content, id))))
			var pg_adv = s.get("polygraph")
			if pg_adv != null and pg_adv.exam != null and not pg_adv.exam.rehearsal and not pg_adv.exam.has("verdict"):
				return _reject(state, "Идёт проверка на полиграфе: завершите экзамен (пульт обстановки)")
			if s.phase == "evening" and pg_adv != null and pg_adv.result == "" and int(s.week) >= int(Polygraph.by_id(content, pg_adv.exam_id).week):
				return _reject(state, "Сначала — проверка «Кроноса» на полиграфе (пульт обстановки)")
			_set_phase(ctx, NEXT_PHASE[s.phase])

		"close_act":
			# Задача фазы выполнена: резидент сам решает, когда доложить о завершении. Фаза
			# закроется в воскресенье после доклада; до последней недели фазы можно работать дальше.
			if action.get("cancel", false):
				s.close_requested = false
			else:
				if not s.goal_reached:
					return _reject(state, "Задача фазы ещё не выполнена")
				s.close_requested = true

		"read_cables":
			# «Отметить прочитанными» во «Входящих»: несколько документов разом.
			for id in action.get("cable_ids", []):
				if not s.delivered_cables.has(id):
					return _reject(state, "Этот документ ещё не поступал")
				if not s.read_cables.has(id):
					s.read_cables.append(id)

		"read_cable":
			if not s.delivered_cables.has(action.cable_id):
				return _reject(state, "Этот документ ещё не поступал")
			if not s.read_cables.has(action.cable_id):
				s.read_cables.append(action.cable_id)

		"plan_op":
			if s.phase != "day":
				return _reject(state, "Выходы в город готовят в среду, а сейчас %s" % phase_ru)
			if s.meeting != null:
				return _reject(state, "Сначала закончите идущую встречу")
			if not available_ops(s, content).any(func(o): return o.op_id == action.op_id):
				return _reject(state, "Мероприятие «%s» сейчас недоступно" % _op_title(content, action.op_id))
			# Встречи с кандидатами и агентами в лимит выходов недели не входят.
			if not Meeting.is_exit(action.op_id) and s.planned_ops.filter(func(id): return not Meeting.is_exit(id)).size() >= int(content.balance.ops.per_week):
				return _reject(state, "На неделю можно подготовить не больше %d выходов" % content.balance.ops.per_week)
			var expense := int(content.balance.finance.op_expense_usd)
			var ferr := cost_error(s, content, -expense)
			if ferr != "":
				return _reject(state, ferr)
			var route: Array = action.get("route", [])
			if not MapGeo.analyze_route(content, route).blocking.is_empty():
				return _reject(state, "Проверочный маршрут — это три разные бытовые точки на карте")
			var op := op_by_id(content, action.op_id)
			var who: String = action.get("operative", Delegation.RESIDENT)
			if who != Delegation.RESIDENT and op.type == "personal_meeting":
				return _reject(state, "На личные встречи заместитель резидента ходит сам. Подчинённому можно поручить тайник или разведку места")
			if who != Delegation.RESIDENT:
				if Delegation.operative(content, who).is_empty():
					return _reject(state, "Такого оперработника нет")
				if not Delegation.unlocked(s, content):
					return _reject(state, "Поручать выходы подчинённым можно после %d личных выходов" % content.balance.delegation.unlock_after_personal_ops)
				if not Delegation.available(s, content).any(func(o): return o.operative_id == who):
					return _reject(state, "Этот оперработник на этой неделе занят или выведен из работы")
			var stops: Array = route.map(func(id): return MapGeo.site(content, id))
			var time: String = action.get("time", "day")
			if String(op_by_id(content, action.op_id).get("time", "")) != "":
				time = op_by_id(content, action.op_id).time  # встреча — в условленное время
			if not Paperwork.TIMES.has(time):
				return _reject(state, "Время выхода — утро, день или вечер")
			# Выход-встреча: будет ли наружка, решает бросок с видимой вероятностью (растёт с наружкой ФБР).
			var meet_tail := false
			if op.has("meeting_dialog"):
				op = op.duplicate(true)
				meet_tail = _roll(ctx) * 100.0 < float(Meeting.exit_tail_chance(s, content))
				var tails: Array = content.cues.filter(func(x): return x.kind == "tail" and not x.has("variants") and x.tag != "light_plane").map(func(x): return x.tag)
				op.sdr.surveillance_present = meet_tail
				op.sdr.repeating_cue = tails[int(floor(_roll(ctx) * tails.size()))] if meet_tail and not tails.is_empty() else null
			var has_tail := meet_tail if op.has("meeting_dialog") else tail_present(ctx.s, op, ctx.content)
			var obs := _build_observations(ctx, op, stops, has_tail)
			s.routes[op.op_id] = {"stops": route.duplicate(), "observations": obs, "operative": who, "time": time,
				"cleared": _radio_cleared(ctx, op, obs), "tail": meet_tail}
			s.planned_ops.append(op.op_id)
			_emit(ctx, {"type": "op_planned", "op_id": op.op_id})

		"cancel_op":
			if s.phase != "day":
				return _reject(state, "Отменить выход можно только в среду")
			if not s.planned_ops.has(action.op_id):
				return _reject(state, "Этот выход не готовился")
			s.planned_ops = Util.without(s.planned_ops, action.op_id)
			s.routes.erase(action.op_id)
			_emit(ctx, {"type": "op_cancelled", "op_id": action.op_id})

		"resolve_op":
			if s.phase != "evening":
				return _reject(state, "В город выходят в пятницу, а сейчас %s" % phase_ru)
			if not s.planned_ops.has(action.op_id):
				return _reject(state, "Этот выход не готовился")
			if s.meeting != null:
				return _reject(state, "Сначала закончите идущую встречу")
			var who: String = s.routes.get(action.op_id, {}).get("operative", Delegation.RESIDENT)
			if who != Delegation.RESIDENT and (Delegation.is_out(s, who) or Delegation.away_until(s, who) > 0):
				who = Delegation.RESIDENT
				if s.routes.has(action.op_id):
					s.routes[action.op_id].operative = who
			var decision: String = action.get("decision", "continue")
			if who != Delegation.RESIDENT:
				# Подчинённый решает сам: заметил наружку — ушёл на бытовое прикрытие.
				decision = "continue"
				var op_d := op_by_id(content, action.op_id)
				if tail_present(s, op_d, content):
					var p := Delegation.notice_chance(content, who, s.routes[action.op_id].stops, s)
					var noticed := _roll(ctx) < p
					_emit(ctx, {"type": "operative_report", "op_id": action.op_id, "operative": who, "noticed": noticed})
					if noticed:
						decision = "abort"
			else:
				s.personal_ops = int(s.get("personal_ops", 0)) + 1
			_resolve_op(ctx, op_by_id(content, action.op_id), decision)

		"recruitment":
			if s.phase != "evening":
				return _reject(state, "Вербовочные беседы проводятся в пятницу, а сейчас %s" % phase_ru)
			var target := target_by_id(content, action.target_id)
			if target.is_empty() or not s.targets.has(action.target_id):
				return _reject(state, "Такого кандидата нет")
			var ts: Dictionary = s.targets[action.target_id]
			if ts.recruited or ts.lost:
				return _reject(state, "Работа с этим кандидатом уже закончена")
			if not ts.unlocked:
				return _reject(state, "Кандидат ещё не установлен: не хватает сведений")
			match action.result:
				"success":
					if not analysis_state(s, target.target_id).approved:
						return _reject(state, "Заключение по делу ещё не утверждено: сначала доска мотивов")
					var missing: Array = target.approach.key_axes.filter(func(a): return not ts.discovered_axes.has(a))
					if not missing.is_empty():
						return _reject(state, "Не вскрыты ведущие мотивы: %s" % ", ".join(missing.map(func(a): return AXIS_NAME_RU[a])))
					_recruit(ctx, target.target_id)
				"failed":
					_lose(ctx, target.target_id)
				"postponed":
					_emit(ctx, {"type": "recruitment_postponed", "target_id": target.target_id})
				_:
					return _reject(state, "Неизвестный исход вербовки")

		"take_clue":
			var clue := clue_by_id(content, action.clue_id)
			if clue.is_empty() or not ["document", "meeting", "agent"].has(clue.source.channel):
				return _reject(state, "Эти сведения нельзя взять из документов")
			if clue.source.channel == "agent" and not s.get("reports", {}).has(clue.clue_id):
				return _reject(state, "Этого донесения ещё нет на магнитофоне")
			if clue.source.channel == "document" and not s.delivered_cables.has(clue.source.from):
				return _reject(state, "Этот документ ещё не поступал")
			if clue.source.channel == "meeting" and not Meeting.heard(s, content, clue):
				return _reject(state, "Эта фраза ещё не прозвучала на встречах")
			if s.clues.has(clue.clue_id):
				return _reject(state, "Эти сведения уже отмечены")
			_give_clue(ctx, clue.clue_id)

		"pin_clue":
			var err := _pin_error(s, content, action.clue_id, action.target_id, action.get("axis", ""))
			if err != "":
				return _reject(state, err)
			s.pinned.append({"clue_id": action.clue_id, "target_id": action.target_id, "axis": action.get("axis", "")})
			_emit(ctx, {"type": "clue_pinned", "clue_id": action.clue_id, "target_id": action.target_id, "axis": action.get("axis", "")})

		"unpin_clue":
			var tid: String = action.target_id
			var cid: String = action.clue_id
			var ax: String = action.get("axis", "")
			if cid == "" or tid == "":
				return _reject(state, "Укажите сведения и дело")
			if s.targets.has(tid) and (s.targets[tid].recruited or s.targets[tid].lost):
				return _reject(state, "Работа по этому делу уже завершена")
			if analysis_state(s, tid).approved:
				return _reject(state, "Заключение уже утверждено — карточки закреплены в деле")
			var idx := -1
			for i in s.pinned.size():
				if s.pinned[i].clue_id == cid and s.pinned[i].target_id == tid and s.pinned[i].axis == ax:
					idx = i
					break
			if idx < 0:
				return _reject(state, "Эти сведения не приобщены к этому делу")
			s.pinned.remove_at(idx)
			_emit(ctx, {"type": "clue_unpinned", "clue_id": cid, "target_id": tid, "axis": ax})

		"submit_analysis":
			var target := target_by_id(content, action.target_id)
			if target.is_empty() or not s.targets.has(action.target_id) or not s.targets[action.target_id].unlocked:
				return _reject(state, "Дело ещё не заведено: кандидат не установлен")
			var an: Dictionary = analysis_state(s, action.target_id)
			if an.approved:
				return _reject(state, "Заключение по этому делу уже утверждено")
			if pinned_clue_count(s, action.target_id) < ContentRules.THREE_CLUES:
				return _reject(state, "Мало сведений в деле: для заключения нужно не меньше трёх")
			var right := 0
			right += 1 if action.axis == target.analysis.leading_axis else 0
			right += 1 if action.access == target.analysis.correct_access else 0
			right += 1 if action.channel == target.approach.flag_mode else 0
			an.attempts += 1
			an.wrong = 3 - right
			s.analysis[action.target_id] = an
			if right == 3:
				an.approved = true
				_emit(ctx, {"type": "analysis_approved", "target_id": action.target_id})
			else:
				_emit(ctx, {"type": "analysis_rejected", "target_id": action.target_id, "wrong": 3 - right})
				# Центр возвращает заключение на доработку — цена видна у кнопки.
				var ab: Dictionary = analysis_costs(content)
				_add_trust(ctx, int(ab.rejected_trust), "analysis_rejected")
				_add_risk(ctx, "moscow_pressure", int(ab.rejected_pressure), "analysis_rejected")

		"use_hint":
			if not s.targets.has(action.target_id) or not s.targets[action.target_id].unlocked:
				return _reject(state, "Дело ещё не заведено: кандидат не установлен")
			var ts_h: Dictionary = s.targets[action.target_id]
			var an: Dictionary = analysis_state(s, action.target_id)
			if an.approved or ts_h.recruited or ts_h.lost:
				return _reject(state, "По этому делу подсказки больше не нужны")
			if an.hint_level >= 3:
				return _reject(state, "Подсказок больше нет")
			an.hint_level += 1
			s.analysis[action.target_id] = an
			if an.hint_level == 3:
				_add_trust(ctx, int(analysis_costs(content).answer_hint_trust), "hint_answer")
			_emit(ctx, {"type": "hint_used", "target_id": action.target_id, "level": an.hint_level})

		"start_meeting":
			var did: String = action.get("dialog_id", "")
			var tid: String = action.get("target_id", "")
			if did != "":
				var hd := Meeting.dialog_by_id(content, did)
				tid = hd.get("target_id", tid)
			var hdd := Meeting.dialog_by_id(content, did)
			var err := ""
			if did == "":
				err = Meeting.meet_error(s, content, tid)
			elif Meeting.is_conversation(hdd):
				err = Meeting.conversation_error(s, content, did)
			else:
				err = Meeting.handling_error(s, content, did)
			if Meeting.needs_exit(hdd if did != "" else Meeting.dialog_for(content, tid)):
				err = "Встречу назначают выходом в город на оперативной карте: в среду — маршрут, в пятницу — проверка; если чисто, беседа начнётся на месте."
			if err != "":
				return _reject(state, err)
			s.meeting = Meeting.start(s, content, tid, did)
			_emit(ctx, {"type": "meeting_started", "target_id": tid, "dialog_id": s.meeting.dialog_id})

		"meeting_turn":
			if s.meeting == null:
				return _reject(state, "Встреча не идёт")
			var d := Meeting.dialog_by_id(content, s.meeting.dialog_id)
			if not Meeting.topics_left(d, s.meeting):
				return _reject(state, "Темы для разговора исчерпаны: сделайте вербовочное предложение или прервите контакт")
			if not Meeting.TONES.has(action.get("tone", "")):
				return _reject(state, "Выберите тон ответа")
			var clue_id: String = action.get("clue_id", "")
			if clue_id != "" and not Meeting.available_trumps(s, content, s.meeting).any(func(t): return t.clue_id == clue_id):
				return _reject(state, "Эти сведения сейчас не предъявить: они должны быть приобщены к делу и ещё не использованы")
			s.meeting = Meeting.apply_turn(d, s.meeting, action.tone, clue_id, Meeting.is_coercive(content, s.meeting.target_id, action.tone, clue_id))
			if s.meeting.anxiety >= Meeting.max_anxiety(d) or Meeting.talked_out(d, s.meeting):
				_finish_meeting(ctx, "failed")

		"meeting_offer":
			if s.meeting == null:
				return _reject(state, "Встреча не идёт")
			var d := Meeting.dialog_by_id(content, s.meeting.dialog_id)
			if not Meeting.can_offer(d, s.meeting):
				return _reject(state, "Рано: контакт ниже %d%%" % d.offer_rapport)
			var target := target_by_id(content, s.meeting.target_id)
			var handling := Meeting.is_agreement(d)
			var missing: Array = [] if handling else target.approach.key_axes.filter(func(a): return not s.targets[target.target_id].discovered_axes.has(a))
			if not missing.is_empty():
				return _reject(state, "Не вскрыты ведущие мотивы: %s" % ", ".join(missing.map(func(a): return AXIS_NAME_RU[a])))
			if handling:
				var suc = d.get("success")
				var planned_res: int = s.planned_ops.size() * int(content.balance.finance.op_expense_usd)
				if suc is Dictionary and int(suc.get("fund_usd", 0)) < 0 and int(s.fund_usd) - planned_res + int(suc.fund_usd) < 0:
					return _reject(state, "Не хватает валютных средств: нужно %d долларов, свободно %d" % [-int(suc.fund_usd), maxi(0, int(s.fund_usd) - planned_res)])
			s.meeting.lines.append({"kind": "my_offer"})
			s.meeting.lines.append({"kind": "reply_offer"})
			_finish_meeting(ctx, "agreed" if handling else "recruited")

		"meeting_abort":
			if s.meeting == null:
				return _reject(state, "Встреча не идёт")
			_finish_meeting(ctx, "aborted")

		"pay_agent":
			if s.phase != "day" and s.phase != "evening":
				return _reject(state, "Выплаты производят в среду или пятницу, а сейчас %s" % phase_ru)
			var plan := Finance.plan(s, content, action.get("target_id", ""), int(action.get("amount", 0)), action.get("instrument", ""), int(action.get("parts", 1)))
			if plan.error != "":
				return _reject(state, plan.error)
			_change_fund(ctx, -int(action.amount), "tranche", action.target_id)
			for p in plan.parts:
				s.payments.append(p)
			_emit(ctx, {"type": "tranche_sent", "target_id": action.target_id, "amount": int(action.amount), "instrument": action.instrument, "parts": plan.parts.size()})
			_deliver_payments(ctx)

		"decide":
			var d := Decisions.by_id(content, action.get("decision_id", ""))
			if d.is_empty() or not Decisions.pending(s, content).any(func(x): return x.decision_id == d.decision_id):
				return _reject(state, "Это решение сейчас не требуется")
			var o := Decisions.option(d, action.get("option_id", ""))
			if o.is_empty():
				return _reject(state, "Выберите один из вариантов")
			var derr := cost_error(s, content, int(o.effects.get("fund_usd", 0)))
			if derr != "":
				return _reject(state, derr)
			_decide(ctx, d, o)

		"reply_letter":
			var lid: String = action.get("cable_id", "")
			var lerr := Family.reply_error(s, content, lid, action.get("option_id", ""))
			if lerr != "":
				return _reject(state, lerr)
			var lo := Family.option(cable_by_id(content, lid), action.option_id)
			if not s.has("replies"):
				s.replies = {}
			s.replies[lid] = lo.option_id
			_emit(ctx, {"type": "letter_replied", "cable_id": lid, "option_id": lo.option_id})
			_add_family(ctx, int(lo.family), "reply")
			_add_trust(ctx, int(lo.centre_trust), "letter")

		"resolve_document":
			var rid: String = action.get("cable_id", "")
			var rerr := Paperwork.resolve_error(s, content, rid, action.get("option_id", ""))
			if rerr != "":
				return _reject(state, rerr)
			var ro := Paperwork.option(cable_by_id(content, rid), action.option_id)
			if not s.has("resolutions"):
				s.resolutions = {}
			s.resolutions[rid] = ro.option_id
			_emit(ctx, {"type": "document_resolved", "cable_id": rid, "option_id": ro.option_id})
			_apply_effects(ctx, ro.effects, "resolution", rid)

		"inspect_detail":
			var iid: String = action.get("item_id", "")
			var did: String = action.get("detail_id", "")
			var ierr := Evidence.inspect_error(s, content, iid, did)
			if ierr != "":
				return _reject(state, ierr)
			_inspect(ctx, Evidence.by_id(content, iid), did)

		"answer_task":
			var tid: String = action.get("task_id", "")
			var answers: Dictionary = action.get("answers", {})
			var terr := CentreTasks.answer_error(s, content, tid, answers)
			if terr != "":
				return _reject(state, terr)
			_answer_task(ctx, CentreTasks.by_id(content, tid), answers)

		"check_package":
			if not Dangle.open(s):
				return _reject(state, "Пробного пакета нет или решение по нему уже принято")
			if action.get("channel", "") != "archive":
				return _reject(state, "Сверка с картотекой — здесь; запрос в Центр — с ночной шифрограммой")
			if s.package.archive != "":
				return _reject(state, "С картотекой пакет уже сверен")
			if not Dangle.archive_available(s, content):
				return _reject(state, "Сверить не с кем: нужен агент с доступом к картотеке ЦРУ")
			s.package.archive = Dangle.check_result(s)
			_emit(ctx, {"type": "package_checked", "channel": "archive", "result": s.package.archive})

		"accept_package":
			if not Dangle.open(s):
				return _reject(state, "Пробного пакета нет или решение по нему уже принято")
			s.package.accepted = true
			_set_flag(ctx, Dangle.ACCEPTED_FLAG)
			if s.package.dangle:
				_set_flag(ctx, Dangle.DANGLE_FLAG)
			_emit(ctx, {"type": "package_accepted", "checked": Dangle.count(s, content, "ok")})
			_check_goal(ctx)

		"reject_package":
			if not Dangle.can_reject(s, content):
				return _reject(state, "Другого канала передачи нет: пакет можно только принять")
			s.package.rejected = true
			_set_flag(ctx, Dangle.REJECTED_FLAG)
			_emit(ctx, {"type": "package_rejected"})

		"list_action":
			var err := ArrestWindow.action_error(s, content, action.get("card_id", ""), action.get("action", ""))
			if err != "":
				return _reject(state, err)
			var st: Dictionary = s.list.cards[action.card_id]
			match action.action:
				"arrest":
					st.status = "arrest"
					st.week = 0
				"natural":
					st.status = "prep"
					st.week = int(s.week) + int(content.balance.list.natural_prep_weeks)
				"game":
					st.status = "game_plan"
					st.week = 0
				"cancel":
					st.status = "pending"
					st.week = 0
			_emit(ctx, {"type": "list_planned", "card_id": action.card_id, "action": action.action})

		"contest_quota":
			if not ArrestWindow.open(s, content):
				return _reject(state, "«Окно арестов» закрыто")
			if s.phase == "night":
				return _reject(state, "В воскресенье квоту уже не оспорить — решайте в понедельник, среду или пятницу")
			var q := ArrestWindow.next_quota(s, content)
			if q.is_empty():
				return _reject(state, "Квот Центра больше нет")
			if s.list.get("contests", []).has(int(q.by_week)):
				return _reject(state, "Эту квоту уже оспаривали")
			var lb: Dictionary = content.balance.list
			if not s.list.has("contests"):
				s.list.contests = []
			s.list.contests.append(int(q.by_week))
			var granted := ArrestWindow.contest_granted(s, content)
			_emit(ctx, {"type": "quota_contested", "by_week": int(q.by_week), "granted": granted})
			if granted:
				s.list.quotas[str(q.by_week)] = "contested"
				_add_trust(ctx, -int(lb.contest_trust_cost), "quota_contested")
			else:
				_add_risk(ctx, "moscow_pressure", int(lb.contest_refused_pressure), "quota_contested")

		"restrain_agent":
			var id: String = action.get("target_id", "")
			if not Finance.agents(s).has(id):
				return _reject(state, "Такого агента нет")
			var ag: Dictionary = s.agents[id]
			if int(ag.lifestyle) <= 0:
				return _reject(state, "Агент и так живёт скромно")
			if int(ag.get("restrained_week", 0)) == int(s.week):
				return _reject(state, "С агентом уже говорили об этом на этой неделе")
			var lb: Dictionary = content.balance.list
			ag.restrained_week = int(s.week)
			ag.lifestyle = Util.clamp100(int(ag.lifestyle) + int(lb.restrain_lifestyle))
			var from: int = ag.loyalty
			ag.loyalty = Util.clamp100(from + int(lb.restrain_loyalty))
			_emit(ctx, {"type": "agent_restrained", "target_id": id})
			_emit(ctx, {"type": "loyalty_changed", "target_id": id, "from": from, "to": ag.loyalty, "reason": "restrained"})

		"polygraph_prep":
			var err := Polygraph.prep_error(s, content, action.get("prep_id", ""))
			if err != "":
				return _reject(state, err)
			s.polygraph.prep.append(action.prep_id)
			_emit(ctx, {"type": "polygraph_prep", "prep_id": action.prep_id})

		"polygraph_unprep":
			var err := Polygraph.unprep_error(s, action.get("prep_id", ""))
			if err != "":
				return _reject(state, err)
			s.polygraph.prep.erase(action.prep_id)
			_emit(ctx, {"type": "polygraph_unprep", "prep_id": action.prep_id})

		"polygraph_start":
			var p = s.get("polygraph")
			if p == null or p.result != "":
				return _reject(state, "Проверки на полиграфе сейчас нет")
			var rehearsal: bool = action.get("rehearsal", false)
			var e := Polygraph.by_id(content, p.exam_id)
			if p.exam != null and not p.exam.rehearsal:
				return _reject(state, "Проверка уже идёт")
			if not rehearsal and int(s.week) < int(e.week):
				return _reject(state, "Проверка назначена на неделю %d — пока можно провести репетицию" % e.week)
			if s.phase == "night":
				return _reject(state, "В воскресенье проверку не проводят")
			p.exam = Polygraph.start_exam(s, content, rehearsal)
			if rehearsal:
				p.rehearsals = int(p.rehearsals) + 1
			_emit(ctx, {"type": "polygraph_started", "rehearsal": rehearsal})

		"polygraph_answer", "polygraph_rationalize":
			var p = s.get("polygraph")
			if p == null or p.exam == null or p.exam.has("verdict"):
				return _reject(state, "Проверка не идёт")
			var e := Polygraph.by_id(content, p.exam_id)
			if action.type == "polygraph_answer":
				if p.exam.pending:
					return _reject(state, "Пик на значимом вопросе: сначала объясните волнение")
				var ch: Array = Polygraph.choices(content, s).filter(func(c): return c.choice_id == action.get("choice_id", ""))
				if ch.is_empty():
					return _reject(state, "Такого ответа нет")
				p.exam = Polygraph.answer(content, s, ch[0])
			else:
				if not p.exam.pending:
					return _reject(state, "Объяснять нечего: пика не было")
				var opt: Array = e.rationalizations.filter(func(o): return o.option_id == action.get("option_id", "") and not p.exam.used.has(o.option_id))
				if opt.is_empty():
					return _reject(state, "Этим объяснением уже воспользовались")
				p.exam = Polygraph.rationalize(s, opt[0])
			if Polygraph.finished(content, s):
				_finish_polygraph(ctx)

		"verify_cable":
			var cable := cable_by_id(content, action.cable_id)
			if cable.is_empty() or cable.kind != "directive" or not s.delivered_cables.has(cable.cable_id):
				return _reject(state, "Такого указания не поступало")
			if not s.read_cables.has(cable.cable_id):
				return _reject(state, "Сначала расшифруйте указание")
			if s.verified.has(cable.cable_id):
				return _reject(state, "Решение по этому указанию уже принято")
			if not ["accept", "query"].has(action.get("decision", "")):
				return _reject(state, "Указание можно принять к исполнению или запросить подтверждение")
			_verify(ctx, cable, action.decision)

		"submit_report":
			if s.phase != "night":
				return _reject(state, "Доклад в Центр отправляют в воскресенье, а сейчас %s" % phase_ru)
			var waiting := Decisions.pending(s, content)
			if not waiting.is_empty():
				return _reject(state, "Сначала примите решение: «%s»" % waiting[0].title.ru)
			var pg = s.get("polygraph")
			if pg != null and pg.result == "" and int(s.week) >= int(Polygraph.by_id(content, pg.exam_id).week):
				return _reject(state, "Сначала — проверка «Кроноса» на полиграфе (пульт обстановки)")
			var report: String = action.get("report", "")
			if action.has("choices"):
				var choices: Dictionary = action.choices
				if choices.values().any(func(c): return not Cipher.CHOICES.has(c)):
					return _reject(state, "По каждому пункту: как есть, приукрасить или умолчать")
				report = Cipher.classify(Cipher.week_facts(s), choices)
			if not Cipher.REPORTS.has(report):
				return _reject(state, "Неизвестный вид доклада")
			var request: String = action.get("request", "")
			if request != "" and not Cipher.available_requests(s, content).any(func(r): return r.request_id == request):
				return _reject(state, "Это ходатайство сейчас направить нельзя")
			_end_week(ctx, report, request)

		_:
			return _reject(state, "Неизвестное действие")
	return {"state": s, "events": ctx.events, "error": ""}


# ——— Внутренности ———

static func _ctx(s: Dictionary, content: Dictionary) -> Dictionary:
	return {"s": s, "content": content, "events": []}


static func _reject(state: Dictionary, error: String) -> Dictionary:
	return {"state": state, "events": [], "error": error}


static func _emit(ctx: Dictionary, event: Dictionary) -> void:
	ctx.events.append(event)
	ctx.s.log.append({"week": ctx.s.week, "phase": ctx.s.phase, "event": event})


static func _set_phase(ctx: Dictionary, phase: String) -> void:
	ctx.s.phase = phase
	_emit(ctx, {"type": "phase_changed", "phase": phase})


static func _set_flag(ctx: Dictionary, flag: String) -> void:
	if ctx.s.flags.has(flag):
		return
	ctx.s.flags.append(flag)
	_emit(ctx, {"type": "flag_set", "flag": flag})


static func _add_risk(ctx: Dictionary, risk: String, delta: int, reason: String) -> void:
	if delta == 0:
		return
	var d := delta
	if risk == "mole_hunt" and d > 0 and ctx.s.flags.has("treasury_audit"):
		d = int(round(d * float(ctx.content.balance.treasury.audit_mole_hunt_multiplier)))
	var from: int = ctx.s.risks[risk]
	var to := Util.clamp100(from + d)
	if to == from:
		return
	ctx.s.risks[risk] = to
	_emit(ctx, {"type": "risk_changed", "risk": risk, "from": from, "to": to, "reason": reason})
	if risk == "treasury" and to >= 100:
		_set_flag(ctx, "treasury_audit")


## Цена ошибки на доске мотивов: отклонённое заключение и подсказка-ответ (balance.analysis).
static func analysis_costs(content: Dictionary) -> Dictionary:
	return content.balance.get("analysis", {"rejected_trust": 0, "rejected_pressure": 0, "answer_hint_trust": 0})


static func _add_trust(ctx: Dictionary, delta: int, reason: String) -> void:
	var from: int = ctx.s.centre_trust
	var to := Util.clamp100(from + delta)
	if to == from:
		return
	ctx.s.centre_trust = to
	_emit(ctx, {"type": "trust_changed", "from": from, "to": to, "reason": reason})


static func _roll(ctx: Dictionary) -> float:
	var r := Rng.next(ctx.s.rng)
	ctx.s.rng = r[1]
	return r[0]


## Донесение агента: запись на «Тембре». На доску сведения попадут, когда заместитель резидента
## подчеркнёт ключевую фразу (take_clue). dialog_id — передано на встрече на связи, "" — обычной связью.
static func _report(ctx: Dictionary, target_id: String, clue_id: String, dialog_id: String) -> void:
	var s: Dictionary = ctx.s
	if s.clues.has(clue_id) or s.reports.has(clue_id) or clue_by_id(ctx.content, clue_id).is_empty():
		return
	s.reports[clue_id] = {"week": int(s.week), "dialog_id": dialog_id}
	_emit(ctx, {"type": "agent_report", "target_id": target_id, "clue_id": clue_id})


## Донесения на «Тембре», из которых сведения ещё не взяты: свежие сверху.
static func untaken_reports(s: Dictionary, content: Dictionary) -> Array:
	var out: Array = []
	for id in s.get("reports", {}):
		if not s.clues.has(id):
			out.append(clue_by_id(content, id))
	out.sort_custom(func(a, b): return int(s.reports[a.clue_id].week) > int(s.reports[b.clue_id].week))
	return out


static func _give_clue(ctx: Dictionary, clue_id: String) -> void:
	var s: Dictionary = ctx.s
	if s.clues.has(clue_id):
		return
	var clue := clue_by_id(ctx.content, clue_id)
	if clue.is_empty():
		return
	s.clues.append(clue_id)
	_emit(ctx, {"type": "clue_found", "clue_id": clue_id})
	for r in clue.reveals:
		var ts = s.targets.get(r.target_id)
		if ts != null and not ts.discovered_axes.has(r.axis):
			ts.discovered_axes.append(r.axis)
			_emit(ctx, {"type": "axis_discovered", "target_id": r.target_id, "axis": r.axis})
	_check_unlocks(ctx)
	_check_goal(ctx)  # задача фазы может требовать сведений (например, «Список»)


## Кандидаты открываются по найденным сведениям — но не раньше своей фазы операции.
static func _check_unlocks(ctx: Dictionary) -> void:
	var s: Dictionary = ctx.s
	for t in ctx.content.targets:
		var ts = s.targets.get(t.target_id)
		if ts == null or ts.unlocked or int(t.act) > int(s.act):
			continue
		var found: int = t.unlock.clue_ids.filter(func(id): return s.clues.has(id)).size()
		if found >= int(t.unlock.clues_required):
			ts.unlocked = true
			_emit(ctx, {"type": "target_unlocked", "target_id": t.target_id})


## Утро: свежая почта, донесения агентов, обнуление недельных счётчиков.
static func _start_morning(ctx: Dictionary) -> void:
	var s: Dictionary = ctx.s
	var content: Dictionary = ctx.content
	s.phase = "morning"
	s.week_failures = 0
	s.week_field_activity = false
	_emit(ctx, {"type": "week_started", "week": s.week, "act": s.act})
	for cable in content.cables:
		if cable.act <= s.act and cable.week <= s.week and not s.delivered_cables.has(cable.cable_id) \
				and cable.get("requires_flags", []).all(func(f): return s.flags.has(f)) \
				and not cable.get("forbid_flags", []).any(func(f): return s.flags.has(f)):
			s.delivered_cables.append(cable.cable_id)
			if not s.has("arrived"):
				s.arrived = {}
			s.arrived[cable.cable_id] = int(s.week)
			if String(cable.get("radio", "")) != "":
				s.radio = cable.radio == "on"
			_emit(ctx, {"type": "cable_delivered", "cable_id": cable.cable_id})
			# Улики из документов игрок снимает сам (подсвеченные фрагменты, take_clue).
	_deliver_payments(ctx)
	_deliver_tasks(ctx)
	_check_unlocks(ctx)  # новая фаза операции: могли открыться кандидаты по старым сведениям
	_polygraph_notice(ctx)
	# Каждый завербованный агент приносит по одному донесению в неделю — если лоялен.
	for t in content.targets:
		var ts = s.targets.get(t.target_id)
		if ts == null or not ts.recruited or ts.lost:
			continue
		if s.agents.has(t.target_id) and int(s.agents[t.target_id].loyalty) < int(content.balance.finance.reports_min_loyalty):
			continue
		var reports: Array = content.clues.filter(func(c): return c.source.channel == "agent" and c.source.from == t.target_id and int(c.get("act", 1)) <= int(s.act))
		# Первое ещё не полученное донесение (новые фазы операции добавляют свои).
		var fresh: Array = reports.filter(func(c): return not s.clues.has(c.clue_id) and not s.reports.has(c.clue_id))
		if not fresh.is_empty():
			ts.reports_delivered += 1
			_report(ctx, t.target_id, fresh[0].clue_id, "")


## Карточки наблюдений для трёх точек маршрута. На каждой — местная примета и случайный
## прохожий («шум», без повторов). Если за резидентом хвост, его примета мелькает: на маршруте
## через разные районы — дважды («дважды — работа противника»), а если точки в одном-двух
## районах — один раз: бригада наружки меняет машины, и повтор не виден.
static func _build_observations(ctx: Dictionary, op: Dictionary, stops: Array, has_tail := false) -> Array:
	var content: Dictionary = ctx.content
	var noise: Array = content.cues.filter(func(c): return c.kind == "noise").map(func(c): return c.tag)
	for i in range(noise.size() - 1, 0, -1):
		var j := int(floor(_roll(ctx) * (i + 1)))
		var tmp = noise[i]
		noise[i] = noise[j]
		noise[j] = tmp
	var tail = op.sdr.repeating_cue if has_tail else null
	var tail_stops: Array = []
	if tail != null:
		var districts := {}
		for st in stops:
			districts[st.district] = true
		if districts.size() >= int(content.balance.sdr.min_districts_for_double_sighting):
			var skip := int(floor(_roll(ctx) * 3))
			tail_stops = [0, 1, 2].filter(func(i): return i != skip)
		else:
			tail_stops = [2]
	var out: Array = []
	for i in stops.size():
		var cards: Array = []
		var ambient: Array = stops[i].ambient_tags
		if not ambient.is_empty():
			cards.append(ambient[int(floor(_roll(ctx) * ambient.size()))])
		if i < noise.size():
			cards.append(noise[i])
		if tail != null and tail_stops.has(i):
			cards.insert(int(floor(_roll(ctx) * (cards.size() + 1))), tail)
		out.append(cards)
	return out


## Радиоконтроль: пока пост слышит наружку, по одной ложной примете на маршруте помечено
## «не наружка» (первая точка, где такая есть). Примета хвоста не помечается никогда.
static func _radio_cleared(ctx: Dictionary, op: Dictionary, obs: Array) -> Array:
	if not Paperwork.radio_on(ctx.s):
		return []
	var noise: Array = ctx.content.cues.filter(func(c): return c.kind == "noise").map(func(c): return c.tag)
	for cards in obs:
		for tag in cards:
			if noise.has(tag):
				return [tag]
	return []


static func _resolve_op(ctx: Dictionary, op: Dictionary, decision: String) -> void:
	var s: Dictionary = ctx.s
	var content: Dictionary = ctx.content
	var b: Dictionary = content.balance.sog_heat
	var tail := tail_present(s, op, content)
	var route_stops: Array = []
	var route_ids: Array = s.routes.get(op.op_id, {}).get("stops", [])
	var time: String = s.routes.get(op.op_id, {}).get("time", "day")
	# Время выхода и обстановка из документов (сводки радиоконтроля, рапорты): видны на карте.
	for part in Paperwork.exit_heat(s, content, op, route_ids, time).parts:
		_add_risk(ctx, "sog_heat", int(part.delta), "situation")
	if s.routes.has(op.op_id):
		for id in s.routes[op.op_id].stops:
			var st = MapGeo.site(content, id)
			if st != null:
				route_stops.append(st)
	s.planned_ops = Util.without(s.planned_ops, op.op_id)
	s.routes.erase(op.op_id)
	s.week_field_activity = true
	_change_fund(ctx, -int(content.balance.finance.op_expense_usd), "op_expense", op.op_id)
	# Каждая точка маршрута за 25 милями — заметный для ФБР выезд, даже если операцию свернули.
	for st in route_stops:
		if not MapGeo.within_zone(content, st):
			_add_risk(ctx, "sog_heat", b.outside_25_mile_zone, "outside_25_miles")
	if decision == "abort":
		s.op_results[op.op_id] = "aborted"
		s.week_failures += 1
		_emit(ctx, {"type": "op_resolved", "op_id": op.op_id, "outcome": "aborted"})
		return
	var site_id: String = op.location.site_id
	# Место встреч с агентом — его привычный маршрут: встречи не считаются повтором места
	# и не делают его «засвеченным» для обычных выходов.
	if not op.has("meeting_dialog"):
		var visits: int = s.site_visits.get(site_id, 0)
		s.site_visits[site_id] = visits + 1
		if visits > 0:
			_add_risk(ctx, "sog_heat", b.site_reuse_per_use * visits, "site_reuse")
	var target = MapGeo.site(content, site_id)
	if target != null and not MapGeo.within_zone(content, target):
		_add_risk(ctx, "sog_heat", b.outside_25_mile_zone, "outside_25_miles")
	# Хвост был, а игрок продолжил: улики добыты, но ФБР всё зафиксировало (скрытый флаг).
	var outcome := "tail_missed" if tail else "clean"
	if tail:
		var c: Dictionary = op.sdr.get("ignore_consequence", {})
		_add_risk(ctx, "sog_heat", c.get("sog_heat_delta", b.missed_tail_default), "missed_tail")
		if c.has("flag_set"):
			_set_flag(ctx, c.flag_set)
		# Встреча под наружкой: ФБР увидело, с кем встречается советский дипломат.
		if op.has("meeting_dialog"):
			_add_risk(ctx, "mole_hunt", int(content.balance.meeting.get("exit_tail_mole_hunt", 15)), "meeting_exposed")
	s.op_results[op.op_id] = outcome
	_emit(ctx, {"type": "op_resolved", "op_id": op.op_id, "outcome": outcome})
	if outcome == "clean" and String(op.get("success_flag", "")) != "":
		_set_flag(ctx, op.success_flag)
	# Тайник для бесконтактного агента: чистая закладка — контакт установлен.
	var contact: String = op.get("contact_target_id", "")
	if contact != "" and outcome == "clean" and s.targets.has(contact) and not s.targets[contact].recruited and not s.targets[contact].lost:
		_emit(ctx, {"type": "contact_established", "target_id": contact, "op_id": op.op_id})
		_set_flag(ctx, "contact_" + contact)  # для документов линии бесконтактного агента
		_recruit(ctx, contact)
	# Пробный пакет «крота»: из тайника или личной передачей.
	if Dangle.package_ops(content).has(op.op_id):
		s.package = Dangle.received(content, s, op.op_id, outcome)
		_emit(ctx, {"type": "package_received", "source": s.package.source})
	for clue in content.clues:
		if clue.source.channel == "field" and clue.source.from == op.op_id:
			_give_clue(ctx, clue.clue_id)
	_start_exit_meeting(ctx, op)


## Выход прошёл (чисто или с пропущенным хвостом): если это встреча — беседа начинается сразу,
## на месте. Ужин в Джорджтауне и подобные мероприятия (`requires_op` беседы) — тоже встреча.
static func _start_exit_meeting(ctx: Dictionary, op: Dictionary) -> void:
	var s: Dictionary = ctx.s
	var content: Dictionary = ctx.content
	var did: String = op.get("meeting_dialog", "")
	if did == "":
		for d in content.dialogs:
			if String(d.get("requires_op", "")) == op.op_id and not Meeting.is_agreement(d):
				did = d.dialog_id
	if did == "" or s.meeting != null:
		return
	var d := Meeting.dialog_by_id(content, did)
	var handling := Meeting.is_handling(d)
	var err := Meeting.handling_error(s, content, did, true) if handling else Meeting.meet_error(s, content, d.target_id, true)
	if err != "":
		return
	s.meeting = Meeting.start(s, content, d.target_id, did if handling else "")
	_emit(ctx, {"type": "meeting_started", "target_id": d.target_id, "dialog_id": did, "op_id": op.op_id})


## Конец встречи: запись уходит на катушку, исход применяется к цели.
static func _finish_meeting(ctx: Dictionary, outcome: String) -> void:
	var s: Dictionary = ctx.s
	var m: Dictionary = s.meeting
	var d := Meeting.dialog_by_id(ctx.content, m.dialog_id)
	var handling := Meeting.is_agreement(d)
	if handling and outcome == "failed":
		outcome = "broken_off"  # агент не потерян: встреча сорвалась, лояльность падает
	m.lines.append({"kind": "end", "outcome": outcome})
	s.tapes.append({"target_id": m.target_id, "dialog_id": m.dialog_id, "week": s.week, "outcome": outcome, "lines": m.lines})
	s.meeting = null
	if handling:
		_emit(ctx, {"type": "meeting_ended", "target_id": m.target_id, "outcome": outcome, "dialog_id": d.dialog_id})
		_finish_handling(ctx, d, outcome)
		return
	var ts: Dictionary = s.targets[m.target_id]
	ts.rapport = m.rapport
	ts.paranoia = maxi(0, m.anxiety - int(ctx.content.balance.meeting.anxiety_cooldown))
	if outcome == "aborted":
		ts["used_trumps"] = m.used.duplicate()
		ts["coercion"] = int(m.get("coercion", 0))
	else:
		ts.erase("used_trumps")
		ts.erase("coercion")
	_emit(ctx, {"type": "meeting_ended", "target_id": m.target_id, "outcome": outcome})
	match outcome:
		"recruited":
			_recruit(ctx, m.target_id, int(m.get("coercion", 0)) >= int(ctx.content.balance.meeting.coercion_threshold))
		"failed":
			_lose(ctx, m.target_id)


## Итог встречи на связи: договорились — последствия success; сорвалось — failure; прервали —
## встречу можно повторить в другой день. Личная встреча греет наружку при любом исходе.
static func _finish_handling(ctx: Dictionary, d: Dictionary, outcome: String) -> void:
	var s: Dictionary = ctx.s
	var id: String = d.target_id
	if Meeting.is_handling(d):
		_add_risk(ctx, "sog_heat", int(ctx.content.balance.meeting.get("handling_sog_heat", 2)), "agent_meeting")
	if outcome == "aborted":
		return
	if not s.has("handled"):
		s.handled = {}
	s.handled[d.dialog_id] = outcome
	var fx = d.get("success") if outcome == "agreed" else d.get("failure")
	if fx == null:
		return
	if String(fx.get("loyalty_target", "")) != "":
		id = fx.loyalty_target
	var ag = s.agents.get(id)
	if ag != null and int(fx.get("loyalty", 0)) != 0:
		var from: int = ag.loyalty
		ag.loyalty = Util.clamp100(from + int(fx.loyalty))
		_emit(ctx, {"type": "loyalty_changed", "target_id": id, "from": from, "to": ag.loyalty, "reason": "agent_meeting"})
	for r in ["sog_heat", "mole_hunt", "moscow_pressure"]:
		_add_risk(ctx, r, int(fx.get(r, 0)), "agent_meeting")
	_add_trust(ctx, int(fx.get("centre_trust", 0)), "agent_meeting")
	_add_family(ctx, int(fx.get("family", 0)), "conversation")
	_change_fund(ctx, int(fx.get("fund_usd", 0)), "decision", d.dialog_id)
	if String(fx.get("flag_set", "")) != "":
		_set_flag(ctx, fx.flag_set)
	if outcome != "agreed":
		return
	if ag != null and int(fx.get("lifestyle", 0)) != 0:
		ag.lifestyle = Util.clamp100(int(ag.lifestyle) + int(fx.lifestyle))
	for c in fx.get("clue_ids", []):
		_report(ctx, String(d.get("target_id", "")), c, d.dialog_id)
	if int(fx.get("polygraph_slots", 0)) > 0 and s.get("polygraph") != null:
		s.polygraph.slots = int(s.polygraph.slots) + int(fx.polygraph_slots)
	_check_goal(ctx)


## coerced — завербован принуждением: агент неустойчив (ниже лояльность, она падает каждую неделю).
static func _recruit(ctx: Dictionary, target_id: String, coerced := false) -> void:
	var s: Dictionary = ctx.s
	s.targets[target_id].recruited = true
	s.agents[target_id] = Finance.new_agent(s, ctx.content, target_id, coerced)
	_set_flag(ctx, "recruited_" + target_id)  # для документов и разговоров линии агента
	_emit(ctx, {"type": "target_recruited", "target_id": target_id, "coerced": coerced})
	_check_goal(ctx)


## Задача акта: завербовать одну из целей (и, если задано, выплатить ей обещанное).
static func _check_goal(ctx: Dictionary) -> void:
	var s: Dictionary = ctx.s
	var def := current_act_def(s, ctx.content)
	if def.is_empty() or s.goal_reached:
		return
	if not def.goal.get("clues_all", []).all(func(c): return s.clues.has(c)):
		return
	if not def.goal.get("flags_all", []).all(func(f): return s.flags.has(f)):
		return
	if def.goal.get("flags_all", []).has(Polygraph.DONE_FLAG) and s.flags.has(Polygraph.ABSENT_FLAG):
		s.goal_reached = true
		return
	for id in def.goal.recruit_any_of:
		if s.targets.has(id) and s.targets[id].recruited and not s.targets[id].lost \
				and (not def.goal.settle_promise or (s.agents.has(id) and s.agents[id].promise_kept)):
			s.goal_reached = true
			return


## Свободные валютные средства: остаток за вычетом оперативных расходов на подготовленные выходы
## и возможного расхода идущей беседы (их спишут позже, поэтому тратить эти деньги на другое нельзя).
static func free_fund(s: Dictionary, content: Dictionary) -> int:
	var reserve: int = s.planned_ops.size() * int(content.balance.finance.op_expense_usd)
	for op_id in s.planned_ops:
		var op := op_by_id(content, op_id)
		if op.has("meeting_dialog"):
			reserve -= Meeting.fund_cost(Meeting.dialog_by_id(content, op.meeting_dialog))
	if s.get("meeting") != null:
		reserve -= Meeting.fund_cost(Meeting.dialog_by_id(content, s.meeting.dialog_id))
	return int(s.fund_usd) - reserve


## Ошибка, если расход (отрицательное изменение фонда) больше свободных средств; "" — денег хватает.
static func cost_error(s: Dictionary, content: Dictionary, fund_delta: int) -> String:
	if fund_delta >= 0 or -fund_delta <= free_fund(s, content):
		return ""
	var free := maxi(0, free_fund(s, content))
	if s.planned_ops.is_empty():
		return "Не хватает валютных средств: нужно %d долларов, в наличии %d" % [-fund_delta, free]
	return "Не хватает валютных средств: нужно %d долларов, свободно %d — остальное отложено на подготовленные выходы" % [-fund_delta, free]


static func _change_fund(ctx: Dictionary, delta: int, reason: String, ref := "") -> void:
	if delta == 0:
		return
	var s: Dictionary = ctx.s
	var from: int = s.fund_usd
	s.fund_usd = from + delta
	_emit(ctx, {"type": "fund_changed", "from": from, "to": s.fund_usd, "reason": reason, "ref": ref})


## Доставка частей траншей, срок которых наступил: деньги у агента, банк реагирует.
static func _deliver_payments(ctx: Dictionary) -> void:
	var s: Dictionary = ctx.s
	var keep: Array = []
	for p in s.payments:
		if int(p.week) > int(s.week):
			keep.append(p)
			continue
		var ag = s.agents.get(p.target_id)
		if ag == null or s.targets.get(p.target_id, {}).get("lost", false):
			continue
		ag.paid_usd += int(p.amount)
		ag.lifestyle = Util.clamp100(int(ag.lifestyle) + int(p.lifestyle))
		ag.loyalty = Util.clamp100(int(ag.loyalty) + int(p.loyalty))
		_emit(ctx, {"type": "tranche_delivered", "target_id": p.target_id, "amount": int(p.amount), "instrument": p.instrument})
		if p.ctr:
			_emit(ctx, {"type": "ctr_filed", "target_id": p.target_id, "amount": int(p.amount)})
		if p.structuring:
			_emit(ctx, {"type": "structuring_noted", "target_id": p.target_id})
		if int(p.treasury) > 0:
			ag.trace = Util.clamp100(int(ag.trace) + int(p.treasury))
			_add_risk(ctx, "treasury", int(p.treasury), "ctr" if p.ctr else "structuring")
		if not ag.promise_kept and (p.completes_promise or ag.paid_usd >= Finance.promised(ctx.content, p.target_id)):
			ag.promise_kept = true
			_emit(ctx, {"type": "promise_kept", "target_id": p.target_id})
	s.payments = keep
	_check_goal(ctx)


## Ночь: агенты ждут обещанного, образ жизни остывает или бросается в глаза.
static func _agents_night(ctx: Dictionary) -> void:
	var s: Dictionary = ctx.s
	var b: Dictionary = ctx.content.balance.finance
	for id in Finance.agents(s):
		var ag: Dictionary = s.agents[id]
		if not ag.promise_kept and int(s.week) > int(ag.since_week) and Finance.promise_left(s, ctx.content, id) > 0:
			var from: int = ag.loyalty
			ag.loyalty = Util.clamp100(from - int(b.loyalty_unpaid_week))
			_emit(ctx, {"type": "loyalty_changed", "target_id": id, "from": from, "to": ag.loyalty, "reason": "promise_unpaid"})
		var danger := int(ctx.content.balance.thresholds.danger)
		if int(ag.lifestyle) >= danger:
			ag.trace = Util.clamp100(int(ag.trace) + int(b.lifestyle_danger_treasury))
			_add_risk(ctx, "treasury", int(b.lifestyle_danger_treasury), "lifestyle")
			if ArrestWindow.act_of(ctx.content) > 0 and int(s.act) >= ArrestWindow.act_of(ctx.content):
				_add_risk(ctx, "mole_hunt", int(ctx.content.balance.list.lifestyle_mole_hunt), "lifestyle")
		# Агент тратит и сам (дом, машина), но со временем образ жизни остывает.
		var drift := int(Finance.profile(ctx.content, id).get("spending_per_week", 0)) - int(b.lifestyle_decay)
		ag.lifestyle = Util.clamp100(int(ag.lifestyle) + drift)
		# Завербованный принуждением служит из страха, а не по согласию: лояльность тает.
		if ag.get("coerced", false):
			var from: int = ag.loyalty
			ag.loyalty = Util.clamp100(from - int(b.loyalty_coerced_week))
			_emit(ctx, {"type": "loyalty_changed", "target_id": id, "from": from, "to": ag.loyalty, "reason": "coerced"})
		# Лояльность на нуле — агент рвёт связь (и может пойти в ФБР).
		if int(ag.loyalty) <= 0:
			_emit(ctx, {"type": "agent_broke", "target_id": id})
			_lose(ctx, id)


static func _lose(ctx: Dictionary, target_id: String) -> void:
	var s: Dictionary = ctx.s
	s.targets[target_id].lost = true
	s.flags.erase("recruited_" + target_id)
	s.payments = s.payments.filter(func(p): return p.target_id != target_id)
	s.week_failures += 1
	_emit(ctx, {"type": "target_lost", "target_id": target_id})
	_add_risk(ctx, "sog_heat", ctx.content.balance.sog_heat.failed_recruitment, "failed_recruitment")
	var pg = s.get("polygraph")
	if pg != null and pg.result == "" and Polygraph.by_id(ctx.content, pg.exam_id).get("subject", "") == target_id:
		pg.result = "none"
		pg.exam = null
		_set_flag(ctx, Polygraph.DONE_FLAG)
		_set_flag(ctx, Polygraph.ABSENT_FLAG)
		_check_goal(ctx)


## Решение резидента: последствия сразу и (для оперативных игр) каждую ночь.
static func _decide(ctx: Dictionary, d: Dictionary, o: Dictionary) -> void:
	var s: Dictionary = ctx.s
	s.decisions[d.decision_id] = o.option_id
	_emit(ctx, {"type": "decision_made", "decision_id": d.decision_id, "option_id": o.option_id})
	_apply_effects(ctx, o.effects, "decision", d.decision_id)


## Последствия решения или резолюции (поля fx_dec).
static func _apply_effects(ctx: Dictionary, fx: Dictionary, reason: String, source_id: String) -> void:
	var s: Dictionary = ctx.s
	for r in RISKS:
		_add_risk(ctx, r, int(fx.get(r, 0)), reason)
	_add_trust(ctx, int(fx.get("centre_trust", 0)), reason)
	_change_fund(ctx, int(fx.get("fund_usd", 0)), reason, source_id)
	if String(fx.get("flag_set", "")) != "":
		_set_flag(ctx, fx.flag_set)
	if String(fx.get("operative_out", "")) != "":
		_set_flag(ctx, "out_" + fx.operative_out)
	if String(fx.get("away_operative", "")) != "" and int(fx.get("away_weeks", 0)) > 0:
		if not s.has("away"):
			s.away = {}
		s.away[fx.away_operative] = int(s.week) + int(fx.away_weeks)
	_add_family(ctx, int(fx.get("family", 0)), reason)
	var lt: String = fx.get("loyalty_target", "")
	if lt != "" and int(fx.get("loyalty", 0)) != 0 and s.agents.has(lt):
		var ag: Dictionary = s.agents[lt]
		var from: int = ag.loyalty
		ag.loyalty = Util.clamp100(from + int(fx.loyalty))
		_emit(ctx, {"type": "loyalty_changed", "target_id": lt, "from": from, "to": ag.loyalty, "reason": reason})
	_check_goal(ctx)  # задача фазы может ждать флага решения (например, «сеть сдана»)


## Директива сверена: принять к исполнению или запросить подтверждение у Центра.
static func _verify(ctx: Dictionary, cable: Dictionary, decision: String) -> void:
	var b: Dictionary = ctx.content.balance.cipher
	var outcome := Cipher.verify_outcome(cable, decision)
	ctx.s.verified[cable.cable_id] = decision
	_emit(ctx, {"type": "directive_verified", "cable_id": cable.cable_id, "decision": decision, "outcome": outcome})
	match outcome:
		"accepted_forged":
			_add_risk(ctx, "sog_heat", b.accept_forged_sog_heat, "forged_directive")
			_set_flag(ctx, b.accept_forged_flag)
		"confirmed":
			_add_trust(ctx, b.query_genuine_trust, "needless_query")
			_add_risk(ctx, "moscow_pressure", b.query_genuine_pressure, "needless_query")
		"exposed":
			_add_trust(ctx, b.query_forged_trust, "forgery_exposed")


## Запрос в Центр: решение — по Доверию Центра в момент отправки (до последствий донесения).
static func _request(ctx: Dictionary, request_id: String) -> void:
	var s: Dictionary = ctx.s
	var r := Cipher.request_by_id(ctx.content, request_id)
	var granted := Cipher.would_grant(s, r)
	s.requests.append({"request_id": request_id, "act": s.act, "week": s.week, "granted": granted})
	_emit(ctx, {"type": "request_answered", "request_id": request_id, "granted": granted})
	var fx: Dictionary = r.granted if granted else r.refused
	_add_trust(ctx, fx.centre_trust, "request")
	_add_risk(ctx, "moscow_pressure", fx.moscow_pressure, "request")
	if granted:
		_change_fund(ctx, int(fx.get("fund_usd", 0)), "request", request_id)
	if granted and r.get("package_check", false) and Dangle.centre_waiting(s):
		s.package.centre = Dangle.check_result(s)
		_emit(ctx, {"type": "package_checked", "channel": "centre", "result": s.package.centre})


## Ночь: донесение, сверка лжи, пересчёт рисков, концовки и переход к следующей неделе.
static func _end_week(ctx: Dictionary, report: String, request := "") -> void:
	var s: Dictionary = ctx.s
	var content: Dictionary = ctx.content
	var b: Dictionary = content.balance
	var mp: Dictionary = b.moscow_pressure
	var ct: Dictionary = b.centre_trust
	var fx := Cipher.report_effects(s, content, report)
	_emit(ctx, {"type": "report_submitted", "report": report, "request": request})
	if request != "":
		_request(ctx, request)
	# Сорванные задания движок спишет сам в _tasks_night — здесь только сам доклад.
	_add_trust(ctx, int(fx.report_trust), "report_" + report)
	_add_risk(ctx, "moscow_pressure", int(fx.report_pressure), "report_" + report)
	if fx.lie:
		s.lies.append({"week": s.week, "kind": report})

	# Сверка донесений: каждая ложь либо вскрывается, либо уходит в архив навсегда.
	if s.week % int(b.lies.check_every_weeks) == 0 and not s.lies.is_empty():
		for lie in s.lies:
			var chance: float = Cipher.lie_uncover_chance(s, content, lie.kind)
			if _roll(ctx) < chance:
				_emit(ctx, {"type": "lie_uncovered", "lie_week": lie.week})
				_add_trust(ctx, ct.lie_uncovered, "lie_uncovered")
				_add_risk(ctx, "moscow_pressure", mp.lie_uncovered, "lie_uncovered")
				_set_flag(ctx, "centre_caught_lie")
		s.lies = []

	_list_night(ctx)
	_tasks_night(ctx)
	if not s.has("replies"):
		s.replies = {}
	_family_night(ctx)
	_resolution_night(ctx)
	if s.flags.has(ArrestWindow.ANLACE_FLAG):
		_add_risk(ctx, "sog_heat", int(b.list.anlace_weekly_sog), "anlace")
	var act := current_act_def(s, content)
	# Фаза закрывается, когда задача выполнена и резидент доложил о завершении — или вышла
	# последняя неделя фазы. Пока задача выполнена, а фаза идёт, Центр не торопит.
	var finish: bool = s.goal_reached and (s.get("close_requested", false) or act.is_empty() or s.week >= int(act.weeks.to))
	if finish:
		_add_risk(ctx, "moscow_pressure", mp.act_goal_reached, "act_goal_reached")
	else:
		var gp := goal_pressure(s, content)
		if gp.d != 0:
			_add_risk(ctx, "moscow_pressure", gp.d, gp.kind)

	_agents_night(ctx)
	_add_risk(ctx, "sog_heat", Decisions.weekly_sog(s, content), "operational_game")
	if not s.week_field_activity:
		_add_risk(ctx, "sog_heat", b.sog_heat.quiet_week, "quiet_week")

	for pair in [["sog_heat", "persona_non_grata"], ["moscow_pressure", "recalled"], ["mole_hunt", "mole_arrested"]]:
		if s.risks[pair[0]] >= 100:
			_end(ctx, pair[1])
			return

	if finish:
		_emit(ctx, {"type": "act_completed", "act": s.act})
		var nxt := next_act_def(s, content)
		if nxt.is_empty():
			_end(ctx, Endings.final(s, content))  # четыре концовки кампании
			return
		if is_demo(s) and demo_last_act(content) > 0 and int(s.act) >= demo_last_act(content):
			_end(ctx, DEMO_END)  # конец демоверсии: дальше — в полной игре
			return
		_enter_act(ctx, nxt)
	else:
		s.week += 1
		# Задача фазы сорвана окончательно: Центр отзывает резидента.
		if s.week > Cipher.act_deadline(s, content) + int(b.moscow_pressure.get("recall_after_overdue_weeks", 8)):
			_end(ctx, "recalled")
			return
	_start_morning(ctx)


## Переход к следующей фазе операции (утро начинает вызывающий).
static func _enter_act(ctx: Dictionary, nxt: Dictionary) -> void:
	var s: Dictionary = ctx.s
	# Задания прошлой фазы снимаются с контроля без штрафа.
	for id in s.get("tasks", {}):
		if s.tasks[id].status == "open":
			s.tasks[id].status = "withdrawn"
	s.act = nxt.act
	s.week = maxi(s.week + 1, nxt.weeks.from)  # сюжетный скачок во времени между актами
	s.goal_reached = false
	s.close_requested = false
	_change_fund(ctx, int(nxt.get("fund_usd", 0)), "allocation", "act_%d" % nxt.act)
	_apply_act_flag_carryover(ctx, int(nxt.act))
	if nxt.get("arrest_window") != null and s.get("list") == null:
		s.list = ArrestWindow.new_state(ctx.content)
		if s.flags.has("fbi_at_package_drop"):
			_add_risk(ctx, "mole_hunt", 5, "fbi_at_package_drop")


## Механические последствия флагов прошлых фаз при переходе к новой фазе.
static func _apply_act_flag_carryover(ctx: Dictionary, act_num: int) -> void:
	var fl: Array = ctx.s.get("flags", [])
	match act_num:
		2:
			if fl.has("fbi_noted_arlington_bank_visit"):
				_add_risk(ctx, "sog_heat", 3, "fbi_noted_arlington_bank_visit")
			if fl.has("tunnel_probe_reported"):
				_add_trust(ctx, 2, "tunnel_probe_reported")
			if fl.has("tunnel_hinted"):
				_add_risk(ctx, "sog_heat", -2, "tunnel_hinted")
		3:
			if fl.has("fbi_photographed_foxstone"):
				_add_risk(ctx, "sog_heat", 3, "fbi_photographed_foxstone")
			if fl.has("love_genuine"):
				_add_family(ctx, 2, "love_genuine")
			if fl.has("gru_agreed"):
				_add_risk(ctx, "sog_heat", -2, "gru_agreed")
			if fl.has("walkin_burned") or fl.has("walkin_game_failed"):
				_add_risk(ctx, "sog_heat", 2, "walkin_fallout")
			elif fl.has("walkin_closed") or fl.has("walkin_dropped") or fl.has("walkin_gone"):
				_add_risk(ctx, "sog_heat", -1, "walkin_clean")
		4:
			if fl.has("cia_reported"):
				_add_trust(ctx, 2, "cia_reported")
			if fl.has("cia_silent"):
				_add_risk(ctx, "mole_hunt", 3, "cia_silent")
			if fl.has("vargas_warned"):
				_add_risk(ctx, "mole_hunt", -2, "vargas_warned")
			if fl.has("diplomat_blind") or fl.has("diplomat_exposed") or fl.has("diplomat_lost"):
				_add_risk(ctx, "mole_hunt", 2, "diplomat_fallout")
			if fl.has("illegal_watched") or fl.has("illegal_stays"):
				_add_risk(ctx, "sog_heat", 2, "illegal_watch")
			elif fl.has("illegal_steady"):
				_add_risk(ctx, "sog_heat", -2, "illegal_steady")
			if fl.has("calloway_moved") or fl.has("calloway_wife_calm") or fl.has("calloway_listening"):
				_add_risk(ctx, "mole_hunt", -1, "calloway_calm")
			if fl.has("brother_settled") or fl.has("informant_read") or fl.has("love_talked") or fl.has("love_warned") or fl.has("hales_postcard"):
				_add_risk(ctx, "sog_heat", -1, "station_caution")
		5:
			if fl.has("exchange_ny_ally"):
				_add_trust(ctx, 2, "exchange_ny_ally")
			if fl.has("exchange_wife_shaken"):
				_add_family(ctx, -3, "exchange_wife_shaken")
			if fl.has("rome_handover_agreed"):
				_add_trust(ctx, 2, "rome_handover_agreed")


## Что останется непрожитым, если доложить о завершении фазы сейчас: решения и задания
## оставшихся недель фазы (плюс открытые задания, которые снимутся с контроля), и документы
## этих недель (придут разом в начале новой фазы). Разговоры доступны и в следующих фазах.
static func skipped_if_closed(s: Dictionary, content: Dictionary) -> Dictionary:
	var act := current_act_def(s, content)
	var last: int = int(act.weeks.to) if not act.is_empty() else int(s.week)
	var out := {"weeks": maxi(0, last - int(s.week)), "decisions": [], "tasks": [], "conversations": [], "cables": 0}
	var a := int(s.act)
	for d in content.get("decisions", []):
		if d.get("any_act", false) or int(d.act) != a or s.decisions.has(d.decision_id):
			continue
		var w := int(d.trigger.week)
		var cid := String(d.trigger.get("clue_id", ""))
		if w == 0:
			if cid == "" or s.clues.has(cid):
				continue
		else:
			if w <= int(s.week) or w > last:
				continue
			if cid != "" and not s.clues.has(cid):
				continue
		if d.trigger.flag != "" and not s.flags.has(d.trigger.flag):
			continue
		if not d.trigger.get("flags_all", []).all(func(f): return s.flags.has(f)):
			continue
		if d.trigger.get("forbid_flags", []).any(func(f): return s.flags.has(f)):
			continue
		out.decisions.append(d)
	for t in content.get("tasks", []):
		var tid: String = t.task_id
		if s.get("tasks", {}).has(tid):
			if s.tasks[tid].status == "open":
				out.tasks.append(t)
			continue
		if int(t.act) != a or int(t.week) <= int(s.week) or int(t.week) > last:
			continue
		if not t.get("requires_flags", []).all(func(f): return s.flags.has(f)):
			continue
		var req_rec := String(t.get("requires_recruited", ""))
		if req_rec != "" and (not s.targets.has(req_rec) or not s.targets[req_rec].recruited):
			continue
		out.tasks.append(t)
	for cab in content.cables:
		if int(cab.act) == a and int(cab.week) > int(s.week) and int(cab.week) <= last and not s.delivered_cables.has(cab.cable_id) \
				and cab.get("requires_flags", []).all(func(f): return s.flags.has(f)) \
				and not cab.get("forbid_flags", []).any(func(f): return s.flags.has(f)):
			out.cables += 1
	return out


static func is_demo(s: Dictionary) -> bool:
	return s.flags.has(DEMO_FLAG)


static func demo_last_act(content: Dictionary) -> int:
	return int(content.campaign.get("demo", {}).get("last_act", 0))


## Сохранение демоверсии в полной игре: снять отметку демоверсии и начать следующую фазу.
static func continue_full(state: Dictionary, raw_content: Dictionary) -> Dictionary:
	if state.ending != DEMO_END:
		return _reject(state, "Продолжить можно только сохранение демоверсии")
	var content := Difficulty.of(raw_content, state)
	var s: Dictionary = state.duplicate(true)
	var ctx := _ctx(s, content)
	s.ending = null
	s.flags.erase(DEMO_FLAG)
	var nxt := next_act_def(s, content)
	if nxt.is_empty():
		return _reject(state, "Следующей фазы операции нет")
	_emit(ctx, {"type": "demo_continued", "act": nxt.act})
	_enter_act(ctx, nxt)
	_start_morning(ctx)
	return {"state": s, "events": ctx.events, "error": ""}


## «Отношения с семьёй»: ниже порога — кризис (флаг для решения «Письмо, которого боялся»).
static func _add_family(ctx: Dictionary, d: int, reason: String) -> void:
	if d == 0:
		return
	var s: Dictionary = ctx.s
	var from := int(s.get("family", Family.cfg(ctx.content).start))
	s.family = Util.clamp100(from + d)
	_emit(ctx, {"type": "family_changed", "from": from, "to": s.family, "reason": reason})
	if int(s.family) < int(Family.cfg(ctx.content).crisis_below):
		_set_flag(ctx, Family.CRISIS_FLAG)


## Воскресенье: письма без ответа после срока — семья решает, что ответа не будет.
static func _family_night(ctx: Dictionary) -> void:
	var s: Dictionary = ctx.s
	for cab in Family.waiting(s, ctx.content):
		if int(s.week) >= Family.due_week(s, ctx.content, cab):
			s.replies[cab.cable_id] = "none"
			_emit(ctx, {"type": "letter_unanswered", "cable_id": cab.cable_id})
			_add_family(ctx, int(Family.cfg(ctx.content).no_reply), "no_reply")


## Резолюция со сроком не наложена до воскресенья недели срока — последствия молчания.
static func _resolution_night(ctx: Dictionary) -> void:
	var s: Dictionary = ctx.s
	for cab in Paperwork.waiting(s, ctx.content):
		var due := Paperwork.due_week(s, cab)
		if due > 0 and int(s.week) >= due:
			s.resolutions[cab.cable_id] = Paperwork.SILENCE
			_emit(ctx, {"type": "document_unanswered", "cable_id": cab.cable_id})
			var sil = cab.resolution.get("silence")
			if sil != null:
				_apply_effects(ctx, sil.effects, "resolution", cab.cable_id)


## Осмотр детали вещдока: верная — сведения на доску и флаг линии, неверная — пометка.
static func _inspect(ctx: Dictionary, item: Dictionary, detail_id: String) -> void:
	var s: Dictionary = ctx.s
	if not s.has("evidence"):
		s.evidence = {}
	var r: Dictionary = s.evidence.get(item.item_id, {"found": [], "tried": []})
	var d := Evidence.detail(item, detail_id)
	r.tried.append(detail_id)
	if d.correct:
		r.found.append(detail_id)
		_emit(ctx, {"type": "evidence_found", "item_id": item.item_id, "detail_id": detail_id})
		if d.clue_id != "":
			_give_clue(ctx, d.clue_id)
		if d.flag_set != "":
			_set_flag(ctx, d.flag_set)
			_check_goal(ctx)
	else:
		_emit(ctx, {"type": "evidence_nothing", "item_id": item.item_id, "detail_id": detail_id})
	s.evidence[item.item_id] = r


## Ответ на задание Центра: Доверие и давление по итогу, последствия выбранных предложений.
static func _answer_task(ctx: Dictionary, t: Dictionary, answers: Dictionary) -> void:
	var s: Dictionary = ctx.s
	var r := CentreTasks.evaluate(s, ctx.content, t, answers)
	var st: Dictionary = s.tasks[t.task_id]
	st.status = "done" if r.wrong == 0 else "partial"
	st.wrong = r.wrong
	st.answers = answers.duplicate()
	st.answered_week = int(s.week)
	_emit(ctx, {"type": "task_answered", "task_id": t.task_id, "wrong": r.wrong})
	_add_trust(ctx, r.trust, "task")
	_add_risk(ctx, "moscow_pressure", r.pressure, "task")
	for fx in r.effects:
		_apply_effects(ctx, fx, "task", t.task_id)


## Утро: новые задания Центра со сроком.
static func _deliver_tasks(ctx: Dictionary) -> void:
	var s: Dictionary = ctx.s
	if not s.has("tasks"):
		s.tasks = {}
	for t in ctx.content.get("tasks", []):
		if not s.tasks.has(t.task_id) and CentreTasks.due_now(s, t):
			s.tasks[t.task_id] = {"status": "open", "week": int(s.week), "due": int(s.week) + int(t.due_weeks) - 1, "wrong": 0, "answered_week": 0, "answers": {}}
			_emit(ctx, {"type": "task_arrived", "task_id": t.task_id})


## Воскресенье: срок вышел — задание сорвано.
static func _tasks_night(ctx: Dictionary) -> void:
	var s: Dictionary = ctx.s
	var b: Dictionary = ctx.content.balance.tasks
	for id in s.get("tasks", {}):
		var st: Dictionary = s.tasks[id]
		if st.status == "open" and int(s.week) >= int(st.due):
			st.status = "failed"
			_emit(ctx, {"type": "task_failed", "task_id": id})
			_add_trust(ctx, -int(b.overdue_trust), "task_overdue")
			_add_risk(ctx, "moscow_pressure", int(b.overdue_pressure), "task_overdue")


## Ночь «Окна арестов»: исполнение мер, каскад тревоги в Лэнгли, квоты Центра, закрытие окна.
static func _list_night(ctx: Dictionary) -> void:
	var s: Dictionary = ctx.s
	var content: Dictionary = ctx.content
	if s.get("list") == null or int(s.act) != ArrestWindow.act_of(content) or s.flags.has(ArrestWindow.WINDOW_CLOSED_FLAG):
		return
	var b: Dictionary = content.balance.list
	var cfg := ArrestWindow.config(content)
	var plain := 0
	for c in content.list:
		var st: Dictionary = s.list.cards[c.card_id]
		var fake := ArrestWindow.is_fake(s, c)
		match st.status:
			"arrest":
				if fake:
					st.status = "fake_arrested"
					_emit(ctx, {"type": "list_fake_arrested", "card_id": c.card_id})
					_add_trust(ctx, int(b.fake_trust), "fake_arrested")
					_set_flag(ctx, ArrestWindow.EXPOSED_FLAG)
				else:
					st.status = "arrested"
					_emit(ctx, {"type": "list_arrested", "card_id": c.card_id, "howard": c.howard, "natural": false})
					_add_risk(ctx, "mole_hunt", int(b.howard_mole_hunt) if c.howard else int(b.plain_mole_hunt), "arrest")
					if not c.howard:
						plain += 1
			"prep":
				if int(st.week) > int(s.week):
					continue
				if fake:
					st.status = "fake"
					_emit(ctx, {"type": "list_fake_revealed", "card_id": c.card_id})
				else:
					st.status = "natural"
					_emit(ctx, {"type": "list_arrested", "card_id": c.card_id, "howard": c.howard, "natural": true})
					_add_risk(ctx, "mole_hunt", int(b.natural_mole_hunt), "natural_arrest")
			"game_plan":
				if fake:
					st.status = "fake"
					_emit(ctx, {"type": "list_fake_revealed", "card_id": c.card_id})
				else:
					st.status = "game"
					_emit(ctx, {"type": "list_game", "card_id": c.card_id})
					_add_risk(ctx, "mole_hunt", int(b.game_mole_hunt), "operational_game")
					_add_risk(ctx, "moscow_pressure", int(b.game_critical_pressure) if c.damage == "critical" else int(b.game_pressure), "operational_game")
	# Слишком много арестов «без Ховарда» за неделю — в Лэнгли понимают, что течёт изнутри.
	if plain > int(b.cascade_after):
		_emit(ctx, {"type": "list_cascade", "arrests": plain})
		_add_risk(ctx, "mole_hunt", int(b.cascade_mole_hunt), "cascade")
		_set_flag(ctx, ArrestWindow.CASCADE_FLAG)
		_set_flag(ctx, ArrestWindow.ANLACE_FLAG)
	if int(s.risks.mole_hunt) >= int(b.anlace_mole_hunt):
		_set_flag(ctx, ArrestWindow.ANLACE_FLAG)
	for q in cfg.quotas:
		var key := str(q.by_week)
		if int(q.by_week) > int(s.week) or s.list.quotas.has(key):
			continue
		var done := ArrestWindow.quota_progress(s, content, q)
		var met: bool = done >= int(q.arrests)
		s.list.quotas[key] = "met" if met else "failed"
		_emit(ctx, {"type": "quota_checked", "by_week": int(q.by_week), "met": met, "done": done, "need": int(q.arrests)})
		if met:
			_add_trust(ctx, int(b.quota_met_trust), "quota_met")
			_add_risk(ctx, "moscow_pressure", int(b.quota_met_pressure), "quota_met")
		else:
			_add_trust(ctx, int(b.quota_failed_trust), "quota_failed")
			_add_risk(ctx, "moscow_pressure", int(b.quota_failed_pressure), "quota_failed")
	if int(s.week) >= int(cfg.to):
		_set_flag(ctx, ArrestWindow.WINDOW_CLOSED_FLAG)
		_emit(ctx, {"type": "list_window_closed", "realized": ArrestWindow.realized(s, content)})
		_check_goal(ctx)


## Утро: «Кроноса» вызывают на плановый полиграф (с источником в Управлении безопасности —
## заранее, без него — в последний момент).
static func _polygraph_notice(ctx: Dictionary) -> void:
	var s: Dictionary = ctx.s
	var e := Polygraph.exam_def(ctx.content)
	if e.is_empty() or s.get("polygraph") != null or int(s.act) != int(e.act) or s.flags.has(Polygraph.DONE_FLAG):
		return
	if int(s.week) < Polygraph.notice_week(s, ctx.content, e):
		return
	var ts = s.targets.get(e.subject)
	s.polygraph = Polygraph.new_state(s, ctx.content, e)
	if ts == null or not ts.recruited or ts.lost:
		s.polygraph.result = "none"
		_set_flag(ctx, Polygraph.DONE_FLAG)
		_set_flag(ctx, Polygraph.ABSENT_FLAG)
		_check_goal(ctx)
		return
	_emit(ctx, {"type": "polygraph_scheduled", "week": int(e.week), "source": s.polygraph.source})


## Итог проверки на полиграфе (репетиция — только вердикт без последствий).
static func _finish_polygraph(ctx: Dictionary) -> void:
	var s: Dictionary = ctx.s
	var p: Dictionary = s.polygraph
	var v := Polygraph.verdict(ctx.content, p.exam, p.exam_id)
	p.exam.verdict = v
	if p.exam.rehearsal:
		_emit(ctx, {"type": "polygraph_rehearsed", "result": v})
		return
	var e := Polygraph.by_id(ctx.content, p.exam_id)
	p.result = v
	_emit(ctx, {"type": "polygraph_result", "result": v})
	_add_risk(ctx, "mole_hunt", int(e.outcomes[v].mole_hunt), "polygraph")
	_set_flag(ctx, {"pass": Polygraph.PASS_FLAG, "inconclusive": Polygraph.INCONCLUSIVE_FLAG, "fail": Polygraph.FAIL_FLAG}[v])
	_set_flag(ctx, Polygraph.DONE_FLAG)
	_check_goal(ctx)


static func _end(ctx: Dictionary, ending: String) -> void:
	# Финал кампании: как сложилось с семьёй — хроника возвращения домой и строка итога.
	if Endings.is_final(ending):
		_set_flag(ctx, Family.final_flag(ctx.s, ctx.content))
	ctx.s.ending = ending
	_emit(ctx, {"type": "game_over", "ending": ending})


# ——— Селекторы ———

static func op_by_id(content: Dictionary, id: String) -> Dictionary:
	if Meeting.is_exit(id):
		return Meeting.exit_op(content, id.trim_prefix(Meeting.EXIT_PREFIX))
	for o in content.ops:
		if o.op_id == id:
			return o
	return {}


static func target_by_id(content: Dictionary, id: String) -> Dictionary:
	for t in content.targets:
		if t.target_id == id:
			return t
	return {}


static func clue_by_id(content: Dictionary, id: String) -> Dictionary:
	for c in content.clues:
		if c.clue_id == id:
			return c
	return {}


## Указатель документов по id: строится заново, когда меняется сам список (другой контент,
## уровень сложности или тест, дописавший документ). Линейный поиск на каждый вызов к пятой
## фазе стоил миллисекунды на одну перестройку «Входящих».
static var _cable_src = null
static var _cable_n := -1
static var _cable_idx := {}


## Давление Центра за невыполненную задачу фазы этой ночью (то же число — в предпросмотре доклада):
## kind — act_overdue (срок вышел), no_progress (льготные недели прошли) или "" (Центр не торопит);
## since — первая неделя, с которой Центр ждёт результата. Льготные недели — balance.moscow_pressure.grace_weeks
## плюс grace_extra_weeks фазы: пока задача по сюжету ещё недостижима (полиграф, отъезд), Центр не торопит.
static func goal_pressure(s: Dictionary, content: Dictionary) -> Dictionary:
	var act := current_act_def(s, content)
	var mp: Dictionary = content.balance.moscow_pressure
	var out := {"d": 0, "kind": "", "since": 0}
	if act.is_empty() or s.goal_reached:
		return out
	out.since = int(act.weeks.from) + int(mp.grace_weeks) + int(act.get("grace_extra_weeks", 0))
	if s.week > Cipher.act_deadline(s, content):
		out.d = int(mp.per_week_overdue)
		out.kind = "act_overdue"
	elif s.week >= out.since:
		out.d = int(mp.per_week_without_goal)
		out.kind = "no_progress"
	return out


static func cable_by_id(content: Dictionary, id: String) -> Dictionary:
	var list: Array = content.cables
	if not is_same(list, _cable_src) or list.size() != _cable_n:
		_cable_src = list
		_cable_n = list.size()
		_cable_idx = {}
		for c in list:
			_cable_idx[c.cable_id] = c
	var c: Dictionary = _cable_idx.get(id, {})
	if not c.is_empty() and c.cable_id != id:  # документ переименовали на месте — пересобрать
		_cable_src = null
		return cable_by_id(content, id)
	return c


static func _op_title(content: Dictionary, id: String) -> String:
	var op := op_by_id(content, id)
	return op.title.ru if not op.is_empty() else id


static func current_act_def(s: Dictionary, content: Dictionary) -> Dictionary:
	for a in content.campaign.acts:
		if a.act == s.act:
			return a
	return {}


## Название, вводная или итог фазы с учётом вариантов (по флагам кампании).
static func act_text(s: Dictionary, def: Dictionary, key: String):
	for v in def.get("variants", []):
		if v.flags_all.all(func(f): return s.flags.has(f)) and v.get(key) != null:
			return v[key]
	return def.get(key)


static func next_act_def(s: Dictionary, content: Dictionary) -> Dictionary:
	var best := {}
	for a in content.campaign.acts:
		if a.act > s.act and (best.is_empty() or a.act < best.act):
			best = a
	return best


## Операции, которые можно запланировать прямо сейчас.
static func available_ops(s: Dictionary, content: Dictionary) -> Array:
	return content.ops.filter(func(op):
		var r = s.op_results.get(op.op_id)
		var ct: String = op.get("contact_target_id", "")
		return op.act <= s.act and op.week <= s.week and r != "clean" and (r != "tail_missed" or ct != "") \
			and not s.planned_ops.has(op.op_id) \
			and op.requires_targets_unlocked.all(func(t): return s.targets.has(t) and s.targets[t].unlocked) \
			and op.get("requires_recruited", []).all(func(t): return s.targets.has(t) and s.targets[t].recruited and not s.targets[t].lost) \
			and op.get("requires_flags", []).all(func(f): return s.flags.has(f)) \
			and op.get("requires_decisions", []).all(func(d): return s.decisions.has(d)) \
			and (ct == "" or (s.targets.has(ct) and analysis_state(s, ct).approved \
				and not s.targets[ct].recruited and not s.targets[ct].lost))) + Meeting.exits(s, content)


## Есть ли хвост на маршруте. Вовремя свернув на бытовую легенду, игрок «спасает операцию»:
## повторный выход после отказа проходит чисто (GDD, Блок 3).
## «Слепое окно»: агент с графиками наружки знает пересменку бригад — на таком выходе хвоста нет.
static func tail_present(s: Dictionary, op: Dictionary, content := {}) -> bool:
	if op.has("meeting_dialog"):  # выход-встреча: наружку бросили при планировании
		return bool(s.routes.get(op.op_id, {}).get("tail", false))
	if not op.sdr.surveillance_present or s.op_results.get(op.op_id) == "aborted":
		return false
	return not blind_window(s, op, content)


static func blind_window(s: Dictionary, op: Dictionary, content: Dictionary) -> bool:
	return not content.is_empty() and op.sdr.get("blind_window", false) and Finance.perk_active(s, content, "sog_schedule")


## Что игрок знает о мотиве цели по своей доске: unknown → hypothesis (1–2 приколотые улики)
## → confirmed (3+, «Правило трёх улик»: открывается истинная цифра уязвимости).
static func axis_knowledge(s: Dictionary, _content: Dictionary, target_id: String, axis: String) -> String:
	var n := axis_pin_count(s, target_id, axis)
	if n == 0:
		return "unknown"
	return "confirmed" if n >= ContentRules.THREE_CLUES else "hypothesis"


static func axis_pin_count(s: Dictionary, target_id: String, axis: String) -> int:
	return s.pinned.filter(func(p): return p.target_id == target_id and p.axis == axis).size()


## Сколько разных улик приколото к досье (для заключения нужно три).
static func pinned_clue_count(s: Dictionary, target_id: String) -> int:
	var ids := {}
	for p in s.pinned:
		if p.target_id == target_id:
			ids[p.clue_id] = true
	return ids.size()


## Относится ли улика к цели: вскрывает её мотив или входит в улики, по которым цель устанавливают.
static func clue_relevant(content: Dictionary, clue: Dictionary, target_id: String) -> bool:
	if clue.reveals.any(func(r): return r.target_id == target_id):
		return true
	var t := target_by_id(content, target_id)
	return not t.is_empty() and t.unlock.clue_ids.has(clue.clue_id)


## Почему нельзя приколоть улику (пустая строка — можно).
static func _pin_error(s: Dictionary, content: Dictionary, clue_id: String, target_id: String, axis: String) -> String:
	var clue := clue_by_id(content, clue_id)
	if clue.is_empty() or not s.clues.has(clue_id):
		return "Сведения ещё не добыты"
	if not s.targets.has(target_id) or not s.targets[target_id].unlocked:
		return "Дело ещё не заведено: кандидат не установлен"
	if s.pinned.any(func(p): return p.clue_id == clue_id and p.target_id == target_id and p.axis == axis):
		return "Эти сведения уже приобщены сюда"
	if axis == "":
		if not clue_relevant(content, clue, target_id):
			return "Не вяжется: сведения не относятся к этому кандидату"
		if clue.reveals.any(func(r): return r.target_id == target_id):
			return "Эти сведения указывают на мотив — приколите их в ячейку Д, И, К или Э"
		return ""
	if not clue.reveals.any(func(r): return r.target_id == target_id and r.axis == axis):
		return "Не вяжется: эти сведения ничего не говорят об этом мотиве" if clue_relevant(content, clue, target_id) else "Не вяжется: сведения не относятся к этому кандидату"
	return ""


## Улики, которые ещё лежат в стопке «Новые улики»: найдены, но ни разу не приколоты.
static func unpinned_clues(s: Dictionary, content: Dictionary) -> Array:
	var pinned := {}
	for p in s.pinned:
		pinned[p.clue_id] = true
	return content.clues.filter(func(c): return s.clues.has(c.clue_id) and not pinned.has(c.clue_id) \
		and not clue_case_closed(s, content, c) and not operation_material(content, c))


## Материал операции («Список», схема туннеля): сведения не о кандидате — ни мотива, ни
## установления. В досье их не приобщают; на доске они лежат отдельно.
static func operation_material(content: Dictionary, clue: Dictionary) -> bool:
	return not content.targets.any(func(t): return clue_relevant(content, clue, t.target_id))


## Добытые материалы операции (для раздела доски).
static func operation_materials(s: Dictionary, content: Dictionary) -> Array:
	return content.clues.filter(func(c): return s.clues.has(c.clue_id) and operation_material(content, c))


## Сведения только о кандидатах, чьё дело закрыто (завербован или потерян), на доске больше не
## нужны: приколоть их к досье уже незачем, и стопка «Новые сведения» их не показывает.
static func clue_case_closed(s: Dictionary, content: Dictionary, clue: Dictionary) -> bool:
	var related: Array = content.targets.filter(func(t): return clue_relevant(content, clue, t.target_id))
	if related.is_empty():
		return false
	return related.all(func(t):
		var ts: Dictionary = s.targets.get(t.target_id, {})
		return ts.get("recruited", false) or ts.get("lost", false))


## Улики-фрагменты в документе, которые игрок ещё не снял («Интуиция»).
static func untaken_chunks(s: Dictionary, content: Dictionary, cable_id: String) -> Array:
	return content.clues.filter(func(c): return c.source.channel == "document" and c.source.from == cable_id and not s.clues.has(c.clue_id))


## Сколько улик по цели ещё не найдено («Интуиция» на досье).
static func undiscovered_for_target(s: Dictionary, content: Dictionary, target_id: String) -> int:
	return content.clues.filter(func(c): return clue_relevant(content, c, target_id) and not s.clues.has(c.clue_id)).size()


static func analysis_state(s: Dictionary, target_id: String) -> Dictionary:
	var a: Dictionary = s.analysis.get(target_id, {})
	return {"approved": a.get("approved", false), "attempts": a.get("attempts", 0), "wrong": a.get("wrong", -1), "hint_level": a.get("hint_level", 0)}


static func risk_level(value: int, content: Dictionary) -> String:
	var th: Dictionary = content.balance.thresholds
	if value >= th.danger:
		return "danger"
	return "warning" if value >= th.warning else "calm"


static func unread_cables(s: Dictionary) -> Array:
	return s.delivered_cables.filter(func(id): return not s.read_cables.has(id))


## Календарная дата начала недели по start_date акта: {year, month, day}.
## Дата дня недели: понедельник недели + сдвиг части недели (PHASE_DAY).
static func phase_date(content: Dictionary, act: int, week: int, phase: String) -> Dictionary:
	var d := week_date(content, act, week)
	if d.is_empty():
		return d
	var unix := Time.get_unix_time_from_datetime_dict({"year": d.year, "month": d.month, "day": d.day, "hour": 12})
	var x := Time.get_datetime_dict_from_unix_time(unix + int(PHASE_DAY.get(phase, 0)) * 86400)
	return {"year": x.year, "month": x.month, "day": x.day}


static func week_date(content: Dictionary, act: int, week: int) -> Dictionary:
	for a in content.campaign.acts:
		if a.act == act:
			var parts: PackedStringArray = String(a.start_date).split("-")
			var unix := Time.get_unix_time_from_datetime_dict({"year": int(parts[0]), "month": int(parts[1]), "day": int(parts[2]), "hour": 12})
			unix += (week - int(a.weeks.from)) * int(a.get("days_per_week", 7)) * 86400
			var d := Time.get_datetime_dict_from_unix_time(unix)
			return {"year": d.year, "month": d.month, "day": d.day}
	return {}


static func is_ironman(s: Dictionary) -> bool:
	return s.flags.has(IRONMAN_FLAG)
