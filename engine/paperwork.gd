class_name Paperwork
## Что из документа следует для игры (аудит документов, декабрь 2026): документ — не только чтение.
##
## • Обстановка (`situation`): сводка радиоконтроля, рапорт или вырезка на несколько недель меняет
##   наружку за выход — в районах `districts` и во время выхода `time`. Действует с недели прихода
##   документа (`state.arrived`), видна на оперативной карте со ссылкой на документ.
## • Время выхода (`plan_op.time`: утро, день, вечер) — базовая наружка из `balance.sdr.times`
##   плюс обстановка.
## • Радиоконтроль (`radio`): пока он работает (`state.radio`), на маршруте по одной ложной
##   примете помечено «не наружка»; документ с `radio: off` выключает подсказки.
## • Резолюция (`resolution`): рапорт просит указаний — заместитель резидента выбирает вариант с
##   видимыми последствиями (действие `resolve_document`, `state.resolutions`). У части — срок:
##   промолчал — последствия `silence` (ночью, `night`).
## • Ссылка на решение (`decision_id`) и «Для сведения» — `purpose()`: всё, что игрок может
##   сделать с документом, одной строкой на каждый пункт.

const TIMES := ["morning", "day", "evening"]
const TIME_RU := {"morning": "утро", "day": "день", "evening": "вечер"}
const SILENCE := "none"


# ——— Обстановка и время выхода ———

## Неделя, с которой действует документ (неделя прихода; старые сохранения — неделя документа).
static func arrived_week(s: Dictionary, cab: Dictionary) -> int:
	return int(s.get("arrived", {}).get(cab.cable_id, cab.week))


## Последняя неделя, в которую действует обстановка документа.
static func until_week(s: Dictionary, cab: Dictionary) -> int:
	return arrived_week(s, cab) + int(cab.situation.weeks) - 1


## Обстановка, которая действует на неделе week: [{cable, situation, until}].
static func active_situations(s: Dictionary, content: Dictionary, week := -1) -> Array:
	var w: int = int(s.week) if week < 0 else week
	var out: Array = []
	for id in s.delivered_cables:
		var cab := Campaign.cable_by_id(content, id)
		if cab.get("situation") == null:
			continue
		if w >= arrived_week(s, cab) and w <= until_week(s, cab):
			out.append({"cable": cab, "situation": cab.situation, "until": until_week(s, cab)})
	return out


static func time_heat(content: Dictionary, time: String) -> int:
	var t: Dictionary = content.balance.sdr.get("times", {"morning": 0, "day": 0, "evening": 2})
	return int(t.get(time, 0))


## Касается ли обстановка выхода: время совпадает и цель или точка маршрута — в её районе.
static func situation_applies(sit: Dictionary, districts: Array, time: String) -> bool:
	if String(sit.get("time", "")) != "" and sit.time != time:
		return false
	var only: Array = sit.get("districts", [])
	return only.is_empty() or districts.any(func(d): return only.has(d))


## Районы выхода: точки маршрута и место мероприятия.
static func op_districts(content: Dictionary, op: Dictionary, route: Array) -> Array:
	var out: Array = []
	for id in route + [op.get("location", {}).get("site_id", "")]:
		var st = MapGeo.site(content, id)
		if st != null and not out.has(st.district):
			out.append(st.district)
	return out


## Наружка за выход в это время с этим маршрутом: {total, parts: [{label, delta, cable_id}]} —
## те же числа, что применит движок (предпросмотр на карте).
static func exit_heat(s: Dictionary, content: Dictionary, op: Dictionary, route: Array, time: String) -> Dictionary:
	var parts: Array = []
	var base := time_heat(content, time)
	if base != 0:
		parts.append({"label": "Время выхода: " + TIME_RU.get(time, time), "delta": base, "cable_id": ""})
	var districts := op_districts(content, op, route)
	for a in active_situations(s, content):
		if situation_applies(a.situation, districts, time):
			parts.append({"label": T_note(a.situation), "delta": int(a.situation.sog_heat), "cable_id": a.cable.cable_id})
	var total := 0
	for p in parts:
		total += int(p.delta)
	return {"total": total, "parts": parts}


static func T_note(sit: Dictionary) -> String:
	var n = sit.get("note", "")
	return String(n.get("ru", "")) if n is Dictionary else String(n)


# ——— Радиоконтроль ———

static func radio_on(s: Dictionary) -> bool:
	return bool(s.get("radio", false))


# ——— Резолюции ———

static func option(cab: Dictionary, option_id: String) -> Dictionary:
	if cab.get("resolution") == null:
		return {}
	for o in cab.resolution.options:
		if o.option_id == option_id:
			return o
	return {}


## Документы, ждущие резолюции.
static func waiting(s: Dictionary, content: Dictionary) -> Array:
	var out: Array = []
	for id in s.delivered_cables:
		var cab := Campaign.cable_by_id(content, id)
		if cab.get("resolution") != null and not s.get("resolutions", {}).has(id):
			out.append(cab)
	return out


## Неделя, до воскресенья которой нужна резолюция (0 — без срока).
static func due_week(s: Dictionary, cab: Dictionary) -> int:
	var d := int(cab.resolution.get("due_weeks", 0))
	return 0 if d <= 0 else arrived_week(s, cab) + d


static func resolve_error(s: Dictionary, content: Dictionary, cable_id: String, option_id: String) -> String:
	var cab := Campaign.cable_by_id(content, cable_id)
	if cab.is_empty() or cab.get("resolution") == null or not s.delivered_cables.has(cable_id):
		return "Этот документ не требует резолюции"
	if s.get("resolutions", {}).has(cable_id):
		return "Резолюция уже наложена"
	var o := option(cab, option_id)
	if o.is_empty():
		return "Выберите один из вариантов резолюции"
	return Campaign.cost_error(s, content, int(o.get("effects", {}).get("fund_usd", 0)))


# ——— Что следует из документа ———

## Всё, что игрок может сделать с документом или что документ меняет в игре:
## [{kind, ...}]. Пусто — документ «для сведения».
## Документы, из которых снимают сведения (cable_id → true): строится заново при смене списка улик.
static var _src_clues = null
static var _src_n := -1
static var _src_idx := {}


static func _clue_sources(content: Dictionary) -> Dictionary:
	var list: Array = content.clues
	if not is_same(list, _src_clues) or list.size() != _src_n:
		_src_clues = list
		_src_n = list.size()
		_src_idx = {}
		for c in list:
			if c.source.channel == "document":
				_src_idx[c.source.from] = true
	return _src_idx


static func purpose(s: Dictionary, content: Dictionary, cab: Dictionary) -> Array:
	var out: Array = []
	var id: String = cab.cable_id
	if _clue_sources(content).has(id):
		out.append({"kind": "clues"})
	if cab.get("resolution") != null:
		out.append({"kind": "resolution", "done": s.get("resolutions", {}).has(id)})
	if cab.get("reply") != null:
		out.append({"kind": "reply", "done": s.get("replies", {}).has(id)})
	if cab.get("situation") != null:
		out.append({"kind": "situation", "until": until_week(s, cab), "active": int(s.week) <= until_week(s, cab)})
	if String(cab.get("radio", "")) != "":
		out.append({"kind": "radio_" + String(cab.radio)})
	if String(cab.get("teaches", "")) != "":
		out.append({"kind": "teaches"})
	var dec := Decisions.by_id(content, String(cab.get("decision_id", "")))
	if not dec.is_empty():
		out.append({"kind": "decision", "decision": dec, "arrived": Decisions.arrived(s, content).has(dec), "done": s.decisions.has(dec.decision_id)})
	var dlg := Meeting.dialog_by_id(content, String(cab.get("dialog_id", "")))
	if not dlg.is_empty():
		out.append({"kind": "dialog", "dialog": dlg, "done": s.get("handled", {}).has(dlg.dialog_id) \
			or s.get("tapes", []).any(func(t): return t.get("dialog_id", "") == dlg.dialog_id)})
	for t in content.get("tasks", []):
		if t.get("needs_cables", []).has(id):
			out.append({"kind": "task", "task": t, "arrived": s.get("tasks", {}).has(t.task_id)})
	if content.get("evidence", []).any(func(e): return String(e.get("cable_id", "")) == id):
		out.append({"kind": "evidence"})
	return out


static func is_info(s: Dictionary, content: Dictionary, cab: Dictionary) -> bool:
	return cab.kind != "directive" and purpose(s, content, cab).is_empty()


# ——— Дата и время поступления ———

## Окно времени поступления по виду документа (минуты от полуночи понедельника): сводки поста
## радиоперехвата — с ночной смены, анонимные письма — из ящика рано утром, остальное — с утренней
## почтой и диппочтой.
const RECEIVED_WINDOW := {
	"intercept": [15, 345], "anonymous": [360, 450], "agent_report": [450, 570], "vgu_note": [480, 600],
	"personnel_file": [480, 600], "press_clipping": [420, 510], "letter": [540, 660], "directive": [120, 300],
}


static func act_of_week(content: Dictionary, week: int) -> int:
	var acts: Array = content.campaign.acts
	for a in acts:
		if week >= int(a.weeks.from) and week <= int(a.weeks.to):
			return int(a.act)
	return int(acts[-1].act) if not acts.is_empty() and week > int(acts[-1].weeks.to) else 1


## Когда документ поступил в резидентуру: {date, hour, minute, key} — понедельник недели прихода,
## время — постоянное для документа (по его id) в окне его вида. key — для сортировки.
## dates — необязательный кэш дат по неделям (для списка из сотен документов).
static func received(s: Dictionary, content: Dictionary, cab: Dictionary, dates = null) -> Dictionary:
	var w := arrived_week(s, cab)
	var win: Array = RECEIVED_WINDOW.get(cab.kind, [480, 600])
	var m: int = int(win[0]) + absi(String(cab.cable_id).hash()) % maxi(1, int(win[1]) - int(win[0]))
	var d: Dictionary
	if dates is Dictionary and dates.has(w):
		d = dates[w]
	else:
		d = Campaign.phase_date(content, act_of_week(content, w), w, "morning")
		if dates is Dictionary:
			dates[w] = d
	return {"date": d, "hour": m / 60, "minute": m % 60, "key": w * 10000 + m}
