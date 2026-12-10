class_name Autoplay
## Балансный прогон: автоигрок проходит всю кампанию через настоящий движок (Campaign.dispatch),
## зная контент (верные заключения, хвосты, лучшие ответы на встречах и полиграфе).
## Стратегии:
##   careful — уходит от хвоста, сверяет пакет по всем каналам, реализует «Список» с флагом
##             «Ховард» и естественными провалами, не больше двух «чистых» арестов за ночь,
##             готовит полиграф полностью, тормозит траты «Кроноса», платит без формы 4789;
##   hasty   — не уходит от хвоста, принимает пакет сразу, арестовывает всех в первую ночь,
##             платит наличными одной суммой, к полиграфу не готовится;
##   rush    — осторожно до «Списка», а в финале спешит: пакет без проверки, все аресты
##             в первую ночь, полиграф без подготовки (исторический вектор: «Центр продавил»).
## Результат: {ending, state, weeks: {act: [from, to]}, snapshots: [{act, week, risks, trust, fund}], errors}.

##   «средние» — играют как careful, но ошибаются в одном месте финала (SLIPS):
##   trusting    — не уходит от хвоста у тайника с пробным пакетом и принимает пакет без проверки;
##   unprepared  — идёт на полиграф без подготовки, а на встрече перед повторной проверкой давит;
##   busy        — не отвечает на письма из дома;
##   spendthrift — платит наличными одной суммой и не тормозит траты «Кроноса»;
##   impatient   — в «Окне арестов» арестует всех в первую ночь.
##   «исследователи» explore_N (EXPLORERS, для теста охвата контента; в балансный прогон не
##   входят) — играют как careful, но ведут все разговоры, осматривают вещдоки, ходят на все
##   выходы, а варианты решений, резолюций, писем и предложений Центра и исход разговоров
##   выбирают по зерну N: вместе исследователи проходят все ветки. Зерно 1 — полиграф без
##   подготовки, 2 — худшие ответы на полиграфе, 3 — хвост у тайника с пакетом, но пакет проверяет.
const STRATEGIES := ["careful", "rush", "hasty", "trusting", "unprepared", "busy", "spendthrift", "impatient"]
const EXPLORERS := ["explore_0", "explore_1", "explore_2", "explore_3", "explore_4", "explore_5", "explore_6", "explore_7",
	"explore_8", "explore_9", "explore_10", "explore_11", "explore_12", "explore_13"]
## Ошибки исследователей по зерну: polygraph — без подготовки, polygraph_worst — ответы, при
## которых проверка проваливается (путь к «fail»),
## package_tail — хвост у тайника с пакетом (пакет он проверяет), list_cascade — однажды
## арестует за ночь на одно дело больше порога каскада, handling_break — срывает встречи на связи,
## drop_tail — не уходит от хвоста у тайников, late_only — идёт осторожно до 5-й фазы, чтобы
## открывать оставшиеся ветки финала.
const EXPLORER_SLIPS := {1: ["polygraph"], 2: ["polygraph", "polygraph_worst"], 3: ["package_tail"],
	4: ["polygraph", "polygraph_worst", "list_cascade"], 5: ["handling_break"], 6: ["polygraph", "polygraph_worst"],
	7: ["list_cascade", "drop_tail"], 8: ["polygraph", "polygraph_worst", "drop_tail"], 9: ["drop_tail"],
	10: ["polygraph", "polygraph_worst"], 11: ["polygraph"], 12: ["late_only"],
	13: ["late_only", "polygraph", "polygraph_worst"]}
const SLIPS := {"trusting": ["package"], "unprepared": ["polygraph"], "busy": ["letters"], "spendthrift": ["money"], "impatient": ["list"]}


## Ошибка «среднего» игрока в этом месте (SLIPS).
static func _slip(ctx: Dictionary, part: String) -> bool:
	return SLIPS.get(ctx.st, []).has(part) or (_explorer(ctx) and EXPLORER_SLIPS.get(_seed(ctx), []).has(part))
const MAX_WEEKS := 80


## explored — флаги, уже открытые прежними прогонами исследователей (общий словарь: прогон
## дополняет его своими флагами); исследователь выбирает ветки, которые ещё никто не открывал.
## record — сохранить состояние в начале каждой недели (states; для фаззера tools/fuzz.gd).
static func run(raw_content: Dictionary, strategy := "careful", level := "", explored := {}, record := false) -> Dictionary:
	var s0: Dictionary = Campaign.new_campaign(raw_content, level).state
	var content := Difficulty.of(raw_content, s0)
	var ctx := {"c": content, "st": strategy, "s": s0, "errors": [], "snapshots": [], "weeks": {}, "heat": {}, "explored": explored}
	var guard := 0
	var states: Array = []
	while ctx.s.ending == null and guard < MAX_WEEKS:
		guard += 1
		if record:
			states.append(ctx.s.duplicate(true))
		_week(ctx)
	for f in ctx.s.flags:
		explored[f] = true
	return {"ending": ctx.s.ending, "state": ctx.s, "weeks": ctx.weeks, "snapshots": ctx.snapshots, "errors": ctx.errors, "heat": ctx.heat, "states": states}


static func _do(ctx: Dictionary, a: Dictionary) -> bool:
	var r := Campaign.dispatch(ctx.s, ctx.c, a)
	if r.error != "":
		return false
	ctx.s = r.state
	# Сводка рисков по причинам (для разбора баланса: tools/balance.sh).
	for e in r.events:
		if e.type == "risk_changed":
			var k := "%s:%s" % [e.risk, e.reason]
			ctx.heat[k] = int(ctx.heat.get(k, 0)) + int(e.to) - int(e.from)
		elif e.type == "trust_changed":
			var k := "trust:%s" % e.reason
			ctx.heat[k] = int(ctx.heat.get(k, 0)) + int(e.to) - int(e.from)
	return true


## Осторожность на маршрутах, в деньгах и встречах (у rush — тоже).
static func _careful(ctx: Dictionary) -> bool:
	return ctx.st != "hasty"


## Осторожность в финале: part — пакет (package), «Окно арестов» (list), полиграф (polygraph).
static func _careful_finale(ctx: Dictionary, part: String) -> bool:
	return _patient(ctx) and not _slip(ctx, part)


## Проживает фазы целиком (весь сюжет): осторожный и «средние».
static func _patient(ctx: Dictionary) -> bool:
	return ctx.st == "careful" or SLIPS.has(ctx.st) or _explorer(ctx)


static func _explorer(ctx: Dictionary) -> bool:
	return EXPLORERS.has(ctx.st)


static func _seed(ctx: Dictionary) -> int:
	return int(ctx.st.trim_prefix("explore_")) if _explorer(ctx) else 0


## Номер варианта из n для выбора id: careful и «средние» — первый; исследователи — по зерну
## и id, так что разные зёрна выбирают в одном решении разные варианты.
## flags — флаг каждого варианта ("" — без флага): вариант с флагом, который ещё никто не
## открывал, исследователь выбирает в первую очередь.
static func _pick(ctx: Dictionary, n: int, id := "", flags: Array = []) -> int:
	if n <= 1 or not _explorer(ctx) or (_slip(ctx, "late_only") and int(ctx.s.act) < 5):
		return 0
	var fresh: Array = []
	for i in flags.size():
		if String(flags[i]) != "" and not ctx.explored.has(flags[i]) and not ctx.s.flags.has(flags[i]):
			fresh.append(i)
	if not fresh.is_empty():
		return fresh[absi(("%s#%d" % [id, _seed(ctx)]).hash()) % fresh.size()]
	return absi(("%s#%d" % [id, _seed(ctx)]).hash()) % n


static func _flags_of(options: Array) -> Array:
	return options.map(func(o): return String(o.get("effects", {}).get("flag_set", "")))


# ——— Неделя ———

static func _week(ctx: Dictionary) -> void:
	var s: Dictionary = ctx.s
	var act := int(s.act)
	if not ctx.weeks.has(act):
		ctx.weeks[act] = [int(s.week), int(s.week)]
	ctx.weeks[act][1] = int(s.week)
	_desk(ctx)
	_do(ctx, {"type": "advance_phase"})  # день
	_desk(ctx)
	_pay(ctx)  # обещанное агенту — прежде выходов: деньги на выходы откладываются при планировании
	_plan_ops(ctx)
	_do(ctx, {"type": "advance_phase"})  # вечер
	_resolve_ops(ctx)
	_meetings(ctx)
	_conversations(ctx)
	_desk(ctx)
	_pay(ctx)
	_do(ctx, {"type": "advance_phase"})  # ночь
	_desk(ctx)  # решения, пришедшие вечером
	var req := ""
	if Dangle.centre_waiting(ctx.s) and _careful_finale(ctx, "package"):
		req = String(Dangle.config(ctx.c).request_id)
	elif not Cipher.available_requests(ctx.s, ctx.c).is_empty():
		for r in Cipher.available_requests(ctx.s, ctx.c):
			if int(r.granted.get("fund_usd", 0)) > 0 and Cipher.would_grant(ctx.s, r):
				req = r.request_id
				break
	# Задача фазы выполнена: осторожный проживает фазу до конца (весь сюжет), остальные
	# сразу докладывают о завершении.
	if ctx.s.goal_reached and not _patient(ctx):
		_do(ctx, {"type": "close_act"})
	ctx.snapshots.append({"act": int(ctx.s.act), "week": int(ctx.s.week), "risks": ctx.s.risks.duplicate(), "trust": int(ctx.s.centre_trust), "fund": int(ctx.s.fund_usd)})
	if not _do(ctx, {"type": "submit_report", "report": "truth", "request": req}):
		if not _do(ctx, {"type": "submit_report", "report": "truth"}):
			ctx.errors.append("неделя %d: доклад не принят" % ctx.s.week)
			ctx.s.ending = "recalled"


## Всё, что делают за столом в любую фазу: почта, улики, директивы, решения, доска,
## пакет, «Окно арестов», полиграф, траты агентов.
static func _desk(ctx: Dictionary) -> void:
	var c: Dictionary = ctx.c
	for id in Campaign.unread_cables(ctx.s):
		_do(ctx, {"type": "read_cable", "cable_id": id})
	for cl in c.clues:
		if not ctx.s.clues.has(cl.clue_id) and (["document", "meeting"].has(cl.source.channel) or ctx.s.reports.has(cl.clue_id)):
			_do(ctx, {"type": "take_clue", "clue_id": cl.clue_id})
	for cab in Cipher.pending_directives(ctx.s, c):
		_do(ctx, {"type": "verify_cable", "cable_id": cab.cable_id, "decision": "query" if cab.forged and _careful(ctx) else "accept"})
	for d in Decisions.pending(ctx.s, c):
		_do(ctx, {"type": "decide", "decision_id": d.decision_id, "option_id": _decision_choice(ctx, d)})
	_tasks(ctx)
	# Письма домой: внимательный резидент отвечает тепло (первый вариант), беспечный молчит.
	if ctx.st != "hasty":
		for cab in (Family.waiting(ctx.s, c) if not _slip(ctx, "letters") else []):
			_do(ctx, {"type": "reply_letter", "cable_id": cab.cable_id, "option_id": cab.reply.options[_pick(ctx, cab.reply.options.size(), cab.cable_id)].option_id})
		# Рапорты с просьбой об указаниях: первая резолюция (беспечный — молчит).
		for cab in Paperwork.waiting(ctx.s, c):
			var ropts: Array = cab.resolution.options
			var ro: Dictionary = ropts[_pick(ctx, ropts.size(), cab.cable_id, _flags_of(ropts))]
			if Campaign.cost_error(ctx.s, c, int(ro.effects.get("fund_usd", 0))) != "":
				ro = ropts[0]
			_do(ctx, {"type": "resolve_document", "cable_id": cab.cable_id, "option_id": ro.option_id})
	_evidence(ctx)
	for t in c.targets:
		_board(ctx, t)
	_package(ctx)
	_list(ctx)
	_polygraph(ctx)
	if _careful(ctx) and not _slip(ctx, "money"):
		for id in Finance.agents(ctx.s):
			if int(ctx.s.agents[id].lifestyle) >= int(c.balance.thresholds.warning):
				_do(ctx, {"type": "restrain_agent", "target_id": id})


## Задания Центра: отвечать по делу и по документам; из предложений — самое осторожное
## (второй вариант: «сохранить объём»). Беспечный резидент задания не открывает.
static func _tasks(ctx: Dictionary) -> void:
	if ctx.st == "hasty":
		return
	for t in CentreTasks.open_tasks(ctx.s, ctx.c):
		var answers := {}
		for q in t.questions:
			var right := CentreTasks.correct(ctx.s, ctx.c, q)
			var opts: Array = CentreTasks.options(ctx.s, ctx.c, q)
			answers[q.q_id] = right if right != "" else opts[_task_pick(ctx, opts, t.task_id + q.q_id)].id
		if CentreTasks.answer_error(ctx.s, ctx.c, t.task_id, answers).begins_with("Не хватает"):
			for q in t.questions:
				if q.has("options"):
					answers[q.q_id] = q.options[0].id
		_do(ctx, {"type": "answer_task", "task_id": t.task_id, "answers": answers})


## Предложение в задании Центра: осторожный — второй вариант («сохранить объём»),
## исследователи — по зерну.
static func _task_pick(ctx: Dictionary, opts: Array, id: String) -> int:
	return _pick(ctx, opts.size(), id, _flags_of(opts)) if _explorer(ctx) else mini(1, opts.size() - 1)


static func _decision_choice(ctx: Dictionary, d: Dictionary) -> String:
	if _careful(ctx):
		var pref := {"dec_a3_defector": "calm", "dec_a2_monopoly": "game"}
		if pref.has(d.decision_id) and not Decisions.option(d, pref[d.decision_id]).is_empty():
			return pref[d.decision_id]
	var want: Dictionary = d.options[_pick(ctx, d.options.size(), d.decision_id, _flags_of(d.options))]
	if _explorer(ctx) and Campaign.cost_error(ctx.s, ctx.c, int(want.effects.get("fund_usd", 0))) == "":
		return want.option_id
	# Первый вариант, на который хватает валютных средств (у каждого решения есть бесплатный).
	for o in d.options:
		if Campaign.cost_error(ctx.s, ctx.c, int(o.effects.get("fund_usd", 0))) == "":
			return o.option_id
	return d.options[0].option_id


## Доска мотивов: приколоть всё по делу и утвердить верное заключение, когда хватает сведений.
static func _board(ctx: Dictionary, t: Dictionary) -> void:
	var s: Dictionary = ctx.s
	var c: Dictionary = ctx.c
	var ts = s.targets.get(t.target_id)
	if ts == null or not ts.unlocked or ts.recruited or ts.lost or Campaign.analysis_state(s, t.target_id).approved:
		return
	for cl in c.clues:
		if not s.clues.has(cl.clue_id) or not Campaign.clue_relevant(c, cl, t.target_id):
			continue
		var axes: Array = cl.reveals.filter(func(r): return r.target_id == t.target_id).map(func(r): return r.axis)
		if axes.is_empty():
			axes = [""]
		for axis in axes:
			_do(ctx, {"type": "pin_clue", "clue_id": cl.clue_id, "target_id": t.target_id, "axis": axis})
	if not t.approach.key_axes.all(func(a): return ctx.s.targets[t.target_id].discovered_axes.has(a)):
		return
	_do(ctx, {"type": "submit_analysis", "target_id": t.target_id, "axis": t.analysis.leading_axis,
		"access": t.analysis.correct_access, "channel": t.approach.flag_mode})


# ——— Выходы в город ———

## Правильный проверочный маршрут: три бытовые точки в разных районах внутри зоны.
static func route(c: Dictionary) -> Array:
	var used := {}
	var out: Array = []
	for st in c.map.sites:
		if st.role == "stop" and MapGeo.within_zone(c, st) and not used.has(st.district):
			used[st.district] = true
			out.append(st.site_id)
			if out.size() == 3:
				break
	return out


## Наружка за выход по обстановке, выше которой осторожный резидент выход откладывает.
const HEAVY_WEEK := 2


static func _plan_ops(ctx: Dictionary) -> void:
	var ops: Array = Campaign.available_ops(ctx.s, ctx.c)
	# Сначала ключевые и связанные с кандидатами, потом разведка, которая ещё что-то даст.
	ops.sort_custom(func(a, b): return _op_priority(ctx, a) > _op_priority(ctx, b))
	for op in ops:
		if _op_priority(ctx, op) <= 0:
			continue
		var r: Array = route(ctx.c)
		var time := "day"
		# Внимательный резидент выбирает время с наименьшей наружкой по обстановке.
		if _careful(ctx):
			var best := 999
			for t in Paperwork.TIMES:
				var h: int = int(Paperwork.exit_heat(ctx.s, ctx.c, op, r, t).total)
				if h < best:
					best = h
					time = t
		# В неделю с тяжёлой обстановкой осторожный резидент откладывает всё, кроме обязательного.
		if _careful(ctx) and not op.get("essential", false) and int(Paperwork.exit_heat(ctx.s, ctx.c, op, r, time).total) > HEAVY_WEEK:
			continue
		_do(ctx, {"type": "plan_op", "op_id": op.op_id, "route": r, "time": time})


static func _op_priority(ctx: Dictionary, op: Dictionary) -> int:
	# Встреча с кандидатом — всегда; встречи на связи осторожная игра не пропускает.
	if op.has("meeting_dialog"):
		return 9 if not Meeting.is_handling(Meeting.dialog_by_id(ctx.c, op.meeting_dialog)) or _careful(ctx) else 0
	var p := 0
	if op.get("essential", false) or op.get("contact_target_id", "") != "":
		p += 10
	if ctx.c.clues.any(func(cl): return cl.source.channel == "field" and cl.source.from == op.op_id and not ctx.s.clues.has(cl.clue_id)):
		p += 5
	if Dangle.package_ops(ctx.c).has(op.op_id) and ctx.s.get("package") != null and not ctx.s.package.rejected:
		p = 0
	# Исследователь ходит на все выходы, когда есть место.
	return maxi(p, 1) if _explorer(ctx) and p == 0 and not Dangle.package_ops(ctx.c).has(op.op_id) else p


static func _resolve_ops(ctx: Dictionary) -> void:
	for id in ctx.s.planned_ops.duplicate():
		var op := Campaign.op_by_id(ctx.c, id)
		var tail := Campaign.tail_present(ctx.s, op, ctx.c)
		# Доверчивый не уходит от хвоста у тайника с пробным пакетом: пакет подменят.
		var hurry: bool = (_slip(ctx, "package") or _slip(ctx, "package_tail")) and Dangle.package_ops(ctx.c).has(id)
		hurry = hurry or (_slip(ctx, "drop_tail") and op.type == "dead_drop_load" and not Dangle.package_ops(ctx.c).has(id))
		_do(ctx, {"type": "resolve_op", "op_id": id, "decision": "abort" if tail and _careful(ctx) and not hurry else "continue"})
		if ctx.s.meeting != null:  # встреча началась на месте
			_play_meeting(ctx)


# ——— Встречи ———

## Встречи за рубежом (Вена, Рим) — без карты, с магнитофона. Встречи в Вашингтоне начинаются
## сами на выходе в город (`_resolve_ops`).
static func _meetings(ctx: Dictionary) -> void:
	if not _careful(ctx):
		return
	for t in ctx.c.targets:
		var nh := Meeting.next_handling(ctx.s, ctx.c, t.target_id)
		if nh.is_empty() or Meeting.needs_exit(nh) or Meeting.handling_error(ctx.s, ctx.c, nh.dialog_id) != "":
			continue
		_do(ctx, {"type": "start_meeting", "dialog_id": nh.dialog_id})
		if ctx.s.meeting != null and _slip(ctx, "handling_break"):
			_break_meeting(ctx)
			continue
		_play_meeting(ctx)


## Исследователь ведёт все разговоры не с кандидатами (инициативник, родные, инспектор…):
## по зерну — до согласия или срывает нажимом.
static func _conversations(ctx: Dictionary) -> void:
	if not _explorer(ctx):
		return
	for d in Meeting.conversations(ctx.s, ctx.c):
		if Meeting.conversation_error(ctx.s, ctx.c, d.dialog_id) != "":
			continue
		if not _do(ctx, {"type": "start_meeting", "dialog_id": d.dialog_id}):
			continue
		var ends: Array = [String((d.get("success") if d.get("success") is Dictionary else {}).get("flag_set", "")),
			String((d.get("failure") if d.get("failure") is Dictionary else {}).get("flag_set", ""))]
		if _breaking_tones(d, ctx.s.meeting).is_empty():
			ends[1] = ""
		if _pick(ctx, 2, d.dialog_id, ends) == 0:
			_play_meeting(ctx)
		else:
			_break_meeting(ctx)


## Сорвать идущую встречу, если это возможно; иначе провести её как обычно.
static func _break_meeting(ctx: Dictionary) -> void:
	var d := Meeting.dialog_by_id(ctx.c, ctx.s.meeting.dialog_id)
	var breaking := _breaking_tones(d, ctx.s.meeting)
	if breaking.is_empty():
		_play_meeting(ctx)
		return
	for tone in breaking:
		if ctx.s.meeting == null or not _do(ctx, {"type": "meeting_turn", "tone": tone, "clue_id": ""}):
			break
	if ctx.s.meeting != null:
		_do(ctx, {"type": "meeting_abort"})


## Тоны, которыми разговор срывается: каждый ход — самый резкий (больше всего настороженности,
## меньше всего контакта); срыв — настороженность до предела или темы исчерпаны без контакта
## (Meeting.talked_out). Пусто — сорвать так нельзя.
static func _breaking_tones(d: Dictionary, meeting: Dictionary) -> Array:
	var m := meeting
	var out: Array = []
	while int(m.beat) < d.beats.size():
		var best := ""
		var top := -999
		for tone in d.beats[m.beat].tones:
			var fx := Meeting.turn_effects(d, m, tone, "")
			if int(fx.da) - int(fx.dr) > top:
				top = int(fx.da) - int(fx.dr)
				best = tone
		out.append(best)
		m = Meeting.apply_turn(d, m, best, "")
		if int(m.anxiety) >= Meeting.max_anxiety(d) or Meeting.talked_out(d, m):
			return out
	return []


## Вещдоки: исследователь осматривает все верные детали поступивших предметов.
static func _evidence(ctx: Dictionary) -> void:
	if not _explorer(ctx):
		return
	for it in Evidence.arrived(ctx.s, ctx.c):
		for side in it.sides:
			for dt in side.details:
				if dt.correct and Evidence.inspect_error(ctx.s, ctx.c, it.item_id, dt.detail_id) == "":
					_do(ctx, {"type": "inspect_detail", "item_id": it.item_id, "detail_id": dt.detail_id})


## Провести идущую встречу: путь до порога предложения, иначе — прервать контакт.
static func _play_meeting(ctx: Dictionary) -> void:
	var m: Dictionary = ctx.s.meeting
	var d := Meeting.dialog_by_id(ctx.c, m.dialog_id)
	# Неподготовленный и на повторной проверке давит на «Кроноса» — тот срывается.
	if _slip(ctx, "polygraph") and d.get("requires", {}).get("flags", []).has(Polygraph.INCONCLUSIVE_FLAG):
		var guard := 0
		while ctx.s.meeting != null and guard < 20:
			guard += 1
			if not _do(ctx, {"type": "meeting_turn", "tone": "pressure", "clue_id": ""}):
				break
		if ctx.s.meeting != null and not _do(ctx, {"type": "meeting_offer"}):
			_do(ctx, {"type": "meeting_abort"})
		return
	var trumps: Array = [] if Meeting.is_agreement(d) else Meeting.available_trumps(ctx.s, ctx.c, m)
	var path := meeting_path(d, int(m.rapport), int(m.anxiety), trumps)
	if path.is_empty() and not Meeting.can_offer(d, m):
		_do(ctx, {"type": "meeting_abort"})
		return
	for mv in path:
		if ctx.s.meeting == null:
			break
		_do(ctx, {"type": "meeting_turn", "tone": mv[0], "clue_id": mv[1]})
	if ctx.s.meeting != null and not _do(ctx, {"type": "meeting_offer"}):
		_do(ctx, {"type": "meeting_abort"})


## Ходы до порога предложения без срыва ([[tone, clue_id]], пусто — пути нет или уже можно).
static func meeting_path(d: Dictionary, rapport: int, anxiety: int, trumps: Array) -> Array:
	var out: Array = []
	_mp(d, trumps, 0, rapport, anxiety, 0, {}, [], out)
	return out


static func _mp(d: Dictionary, trumps: Array, beat: int, r: int, a: int, used: int, memo: Dictionary, path: Array, out: Array) -> bool:
	if a >= Meeting.max_anxiety(d):
		return false
	if r >= int(d.offer_rapport):
		out.append_array(path)
		return true
	if beat >= d.beats.size():
		return false
	var key := "%d:%d:%d:%d" % [beat, r, a, used]
	if memo.has(key):
		return false
	memo[key] = true
	for tone in Meeting.TONES:
		var t: Dictionary = d.beats[beat].tones[tone]
		for i in range(-1, trumps.size()):
			if i >= 0 and used & (1 << i):
				continue
			var dr := int(t.rapport)
			var da := int(t.anxiety)
			var clue := ""
			var nu := used
			if i >= 0:
				var tr: Dictionary = trumps[i]
				var fx: Dictionary = tr.ready if r >= int(tr.min_rapport) else tr.early
				dr += int(fx.rapport)
				da += int(fx.anxiety)
				clue = tr.clue_id
				nu = used | (1 << i)
			if _mp(d, trumps, beat + 1, Util.clamp100(r + dr), Util.clamp100(a + da), nu, memo, path + [[tone, clue]], out):
				return true
	return false


# ——— Деньги ———

static func _pay(ctx: Dictionary) -> void:
	var c: Dictionary = ctx.c
	var b: Dictionary = c.balance.finance
	var goal_targets: Array = Campaign.current_act_def(ctx.s, c).get("goal", {}).get("recruit_any_of", [])
	for id in Finance.agents(ctx.s):
		var left := Finance.promise_left(ctx.s, c, id)
		var reserve := 0 if goal_targets.has(id) else 2 * int(b.op_expense_usd)
		if left <= 0 or left > Campaign.free_fund(ctx.s, c) - reserve:
			continue
		var inst := "cash"
		var parts := 1
		if _careful(ctx) and not _slip(ctx, "money"):
			if Finance.legend_available(ctx.s, c):
				inst = "legend"
			elif int(ctx.s.agents[id].loyalty) >= int(b.escrow_min_loyalty):
				inst = "escrow"
			elif not Finance.mlca_in_force(ctx.s, c) and not Finance.watch_in_force(ctx.s, c):
				parts = mini(int(b.max_parts), int(ceil(left / float(b.ctr_threshold_usd))))
		_do(ctx, {"type": "pay_agent", "target_id": id, "amount": left, "instrument": inst, "parts": parts})


# ——— Пробный пакет, «Окно арестов», полиграф ———

static func _package(ctx: Dictionary) -> void:
	if not Dangle.open(ctx.s):
		return
	if not _careful_finale(ctx, "package"):
		_do(ctx, {"type": "accept_package"})
		return
	if Dangle.archive_available(ctx.s, ctx.c) and ctx.s.package.archive == "":
		_do(ctx, {"type": "check_package", "channel": "archive"})
	var ch := Dangle.checks(ctx.s, ctx.c)
	if ch.values().has("mismatch") and Dangle.can_reject(ctx.s, ctx.c):
		_do(ctx, {"type": "reject_package"})
	elif ch.centre != "pending" or ch.values().has("mismatch"):
		_do(ctx, {"type": "accept_package"})


static func _list(ctx: Dictionary) -> void:
	var c: Dictionary = ctx.c
	if not ArrestWindow.open(ctx.s, c) or ctx.s.phase == "night":
		return
	var after := int(c.balance.list.cascade_after)
	for card in c.list:
		if ArrestWindow.status(ctx.s, card.card_id) != "pending":
			continue
		if not _careful_finale(ctx, "list"):
			_do(ctx, {"type": "list_action", "card_id": card.card_id, "action": "arrest"})
			continue
		# Исследователь однажды арестует за ночь на одно дело больше порога — каскад.
		if _slip(ctx, "list_cascade") and not card.howard and not ctx.s.flags.has(ArrestWindow.CASCADE_FLAG) and ArrestWindow.plain_tonight(ctx.s, c) <= after:
			_do(ctx, {"type": "list_action", "card_id": card.card_id, "action": "arrest"})
			continue
		var suspicious: bool = ctx.s.flags.has(Dangle.DANGLE_FLAG)
		if card.howard and not suspicious:
			_do(ctx, {"type": "list_action", "card_id": card.card_id, "action": "arrest"})
		elif card.natural != "":
			_do(ctx, {"type": "list_action", "card_id": card.card_id, "action": "natural"})
		elif card.game and (card.damage != "critical" or suspicious):
			_do(ctx, {"type": "list_action", "card_id": card.card_id, "action": "game"})
		elif not suspicious and ArrestWindow.plain_tonight(ctx.s, c) < after:
			_do(ctx, {"type": "list_action", "card_id": card.card_id, "action": "arrest"})


static func _polygraph(ctx: Dictionary) -> void:
	var p = ctx.s.get("polygraph")
	if p == null or p.result != "":
		return
	var e := Polygraph.by_id(ctx.c, p.exam_id)
	if _careful_finale(ctx, "polygraph"):
		var order: Array = []
		for kind in ["sleep", "legend", "strategy", "sedatives"]:
			for o in e.prep_options:
				if o.kind == kind and (kind != "strategy" or o.archetype == ("chummy_veteran" if not p.source else e.examiner_profile.archetype)):
					order.append(o.prep_id)
		for id in order:
			_do(ctx, {"type": "polygraph_prep", "prep_id": id})
	if int(ctx.s.week) < int(e.week) or ctx.s.phase == "night":
		return
	if not _do(ctx, {"type": "polygraph_start", "rehearsal": false}):
		return
	var path := polygraph_path(ctx.c, ctx.s) if _careful_finale(ctx, "polygraph") else []
	if _slip(ctx, "polygraph_worst"):
		path = polygraph_path(ctx.c, ctx.s, "fail")
	for mv in path:
		_do(ctx, mv)
	# Пути к «pass» нет — первые ответы, первые объяснения.
	var guard := 0
	while ctx.s.polygraph.result == "" and guard < 40:
		guard += 1
		if ctx.s.polygraph.exam.pending:
			for o in Polygraph.rationalizations(e):
				if _do(ctx, {"type": "polygraph_rationalize", "option_id": o.option_id}):
					break
		else:
			var ch: Array = Polygraph.choices(ctx.c, ctx.s)
			if ch.is_empty() or not _do(ctx, {"type": "polygraph_answer", "choice_id": ch[0].choice_id}):
				break


## Действия до итога «pass» на идущем экзамене (пусто — такого пути нет).
static func polygraph_path(c: Dictionary, s: Dictionary, want := "pass") -> Array:
	var out: Array = []
	_pp(c, {"polygraph": s.polygraph.duplicate(true), "agents": s.agents}, [], out, want)
	return out


static func _pp(c: Dictionary, s: Dictionary, path: Array, out: Array, want: String) -> bool:
	if Polygraph.finished(c, s):
		if Polygraph.verdict(c, s.polygraph.exam, s.polygraph.exam_id) == want:
			out.append_array(path)
			return true
		return false
	var e := Polygraph.by_id(c, s.polygraph.exam_id)
	if s.polygraph.exam.pending:
		for o in e.rationalizations:
			if s.polygraph.exam.used.has(o.option_id):
				continue
			var n := s.duplicate(true)
			n.polygraph.exam = Polygraph.rationalize(s, o)
			if _pp(c, n, path + [{"type": "polygraph_rationalize", "option_id": o.option_id}], out, want):
				return true
		return false
	for ch in Polygraph.choices(c, s):
		var n := s.duplicate(true)
		n.polygraph.exam = Polygraph.answer(c, s, ch)
		if _pp(c, n, path + [{"type": "polygraph_answer", "choice_id": ch.choice_id}], out, want):
			return true
	return false
