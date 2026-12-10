class_name Coverage
## Охват контента прохождением (аудит, декабрь 2026): автоигрок проходит кампанию разными
## стратегиями, и по итоговым состояниям видно, какой контент не встретился ни разу. Валидатор
## проверяет побочные линии статически; этот прогон — что до них действительно доходят.
## Инструмент — tools/coverage.sh, тест — tests/test_coverage.gd.

const KINDS := ["cables", "dialogs", "decisions", "evidence", "ops", "achievements", "archive"]
const KIND_RU := {"cables": "Документы", "dialogs": "Беседы", "decisions": "Решения", "evidence": "Вещдоки",
	"ops": "Выходы", "achievements": "Достижения", "archive": "Листы архива"}
## Прогоны: все стратегии и исследователи на базовом уровне ([[стратегия, уровень]]).
static func runs() -> Array:
	return (Autoplay.STRATEGIES + Autoplay.EXPLORERS).map(func(x): return [x, ""])


## Всё, что встретилось в одном прохождении: {kind: {id: true}}.
static func seen(content: Dictionary, s: Dictionary) -> Dictionary:
	var out := {}
	for k in KINDS:
		out[k] = {}
	for id in s.delivered_cables:
		out.cables[id] = true
	for t in s.tapes:
		out.dialogs[t.dialog_id] = true
	for id in s.get("handled", {}):
		out.dialogs[id] = true
	for id in s.decisions:
		out.decisions[id] = true
	for id in s.get("evidence", {}):
		if not s.evidence[id].tried.is_empty():
			out.evidence[id] = true
	for x in s.log:
		if x.event.type == "op_resolved":
			out.ops[x.event.op_id] = true
	for id in Achievements.from_log(content, s):
		out.achievements[id] = true
	for a in content.get("archive", []):
		if Archive.is_open(s, a):
			out.archive[a.id] = true
	return out


## Все id контента по видам.
static func ids(content: Dictionary) -> Dictionary:
	return {
		"cables": content.cables.map(func(x): return x.cable_id),
		"dialogs": content.dialogs.map(func(x): return x.dialog_id),
		"decisions": content.get("decisions", []).map(func(x): return x.decision_id),
		"evidence": content.get("evidence", []).map(func(x): return x.item_id),
		"ops": content.ops.map(func(x): return x.op_id),
		"achievements": content.get("achievements", []).map(func(x): return x.id),
		"archive": content.get("archive", []).map(func(x): return x.id),
	}


## Прогоны runs ([[стратегия, уровень]]) → {all: {kind: число}, missing: {kind: [id]}, errors: [строки]}.
## done — уже готовые результаты Autoplay.run (тесты берут их из кэша): учитываются первыми.
static func collect(content: Dictionary, runs: Array, done: Array = []) -> Dictionary:
	var union := {}
	for k in KINDS:
		union[k] = {}
	var errors: Array = []
	var explored := {}
	var results: Array = []
	for res in done:
		for f in res.state.flags:
			explored[f] = true
		results.append(["", res])
	for r in runs:
		results.append(["%s/%s" % [r[0], r[1]], Autoplay.run(content, r[0], r[1], explored)])
	for pair in results:
		var res: Dictionary = pair[1]
		for e in res.errors:
			errors.append("%s: %s" % [pair[0], e])
		var one := seen(content, res.state)
		for k in KINDS:
			union[k].merge(one[k])
	var all := ids(content)
	var out := {"all": {}, "missing": {}, "errors": errors}
	for k in KINDS:
		out.all[k] = all[k].size()
		out.missing[k] = all[k].filter(func(id): return not union[k].has(id))
	return out
