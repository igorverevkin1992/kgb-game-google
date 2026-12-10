extends TestCase
## Охват контента прохождением (engine/coverage.gd): все стратегии автоигрока и исследователи
## вместе встречают почти весь контент. Нижние пределы — по видам; что именно не встретилось,
## показывает tools/coverage.sh. Падение ниже предела значит, что линия стала недостижимой
## (так нашлись ветки неудачи разговоров, которые нельзя было получить никак).

const FLOOR := {"cables": 0.9, "dialogs": 0.95, "decisions": 0.9, "evidence": 1.0, "ops": 1.0,
	"achievements": 0.9, "archive": 0.8}


func test_content_coverage() -> void:
	var done: Array = Autoplay.STRATEGIES.map(func(st): return H.autoplay(st))
	var cov := Coverage.collect(H.content(), Autoplay.EXPLORERS.map(func(x): return [x, ""]), done)
	eq(cov.errors, [], "прогоны без отклонённых действий")
	for kind in Coverage.KINDS:
		var all: int = cov.all[kind]
		var miss: Array = cov.missing[kind]
		var share := float(all - miss.size()) / maxf(1.0, float(all))
		ok(share >= FLOOR[kind], "%s: встречено %d из %d, не встречены: %s" % [Coverage.KIND_RU[kind], all - miss.size(), all, ", ".join(miss)])


## Ветки неудачи у разговоров и встреч на связи достижимы: самый резкий разговор либо доводит
## настороженность до предела, либо исчерпывает темы без контакта (Meeting.talked_out).
func test_agreement_failures_reachable() -> void:
	for d in H.content().dialogs:
		if not Meeting.is_agreement(d) or d.get("failure") == null:
			continue
		var m := {"beat": 0, "rapport": int(d.get("start_rapport", 40)), "anxiety": int(d.get("start_anxiety", 20)), "lines": [], "used": [], "coercion": 0}
		ok(not Autoplay._breaking_tones(d, m).is_empty(), "неудача разговора %s достижима" % d.dialog_id)
