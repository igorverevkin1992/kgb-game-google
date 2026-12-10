extends SceneTree
## Охват контента прохождением: какие документы, беседы, решения, вещдоки, выходы, достижения и
## листы архива автоигрок не встретил ни в одной стратегии. Запуск: tools/coverage.sh
## (то же проверяет тест tests/test_coverage.gd).

func _init() -> void:
	var c := ContentLoader.game_content()
	var cov := Coverage.collect(c, Coverage.runs())
	var total := 0
	for kind in cov.missing:
		var miss: Array = cov.missing[kind]
		print("%s: встречено %d из %d" % [Coverage.KIND_RU[kind], cov.all[kind] - miss.size(), cov.all[kind]])
		for id in miss:
			print("   — %s" % id)
		total += miss.size()
	print("Не встречено ни разу: %d" % total)
	for e in cov.errors:
		print("ошибка прогона: " + e)
	quit()
