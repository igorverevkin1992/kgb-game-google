extends TestCase
## Уровни сложности: поправки баланса в balance.json → difficulty.levels, уровень в состоянии,
## сохранения, валидатор и проходимость каждого уровня автоигроком.


func test_levels_change_numbers() -> void:
	var c := H.content()
	var easy: Dictionary = Difficulty.for_level(c, "recruit").balance
	var hard: Dictionary = Difficulty.for_level(c, "resident").balance
	ok(is_same(Difficulty.for_level(c, "operative"), c), "«Оперативник» — базовый баланс без поправок")
	ok(int(easy.sog_heat.quiet_week) < int(c.balance.sog_heat.quiet_week), "на лёгком уровне наружка остывает быстрее")
	ok(int(hard.sog_heat.quiet_week) > int(c.balance.sog_heat.quiet_week), "на сложном — медленнее")
	eq(int(easy.analysis.rejected_trust), 0, "на лёгком ошибочное заключение без штрафа")
	ok(int(hard.analysis.rejected_trust) < int(c.balance.analysis.rejected_trust), "на сложном штраф больше")
	eq(int(hard.start.risks.mole_hunt), int(c.balance.start.risks.mole_hunt), "поправка не стирает соседние поля")
	ok(is_same(Difficulty.for_level(Difficulty.for_level(c, "resident"), "recruit").balance, easy), "повторный выбор — из базового баланса и из кэша")
	ok(not c.balance.has("_difficulty") and int(c.balance.sog_heat.quiet_week) == int(H.content().balance.sog_heat.quiet_week), "базовый контент не меняется")


func test_campaign_uses_its_level() -> void:
	var c := H.content()
	var hard: Dictionary = Campaign.new_campaign(c, "resident").state
	var easy: Dictionary = Campaign.new_campaign(c, "recruit").state
	eq([hard.difficulty, easy.difficulty, H.fresh().difficulty], ["resident", "recruit", "operative"])
	eq(hard.centre_trust, int(Difficulty.for_level(c, "resident").balance.start.centre_trust), "стартовые числа — уровня")
	eq(hard.risks.sog_heat, 15)
	# dispatch берёт числа уровня из состояния: тихая неделя на сложном снимает меньше наружки.
	var r_hard: Dictionary = H.play(self, hard, H.quiet_week()).state
	var r_easy: Dictionary = H.play(self, easy, H.quiet_week()).state
	eq(r_hard.risks.sog_heat, 15 + int(Difficulty.for_level(c, "resident").balance.sog_heat.quiet_week))
	eq(r_easy.risks.sog_heat, 10 + int(Difficulty.for_level(c, "recruit").balance.sog_heat.quiet_week))


func test_save_keeps_level_and_old_saves_default() -> void:
	var c := H.content()
	var s: Dictionary = Campaign.new_campaign(c, "resident").state
	var r := Saves.deserialize(Saves.serialize(s), c)
	ok(r.ok)
	eq(r.state.difficulty, "resident")
	var old: Dictionary = s.duplicate(true)
	old.erase("difficulty")
	eq(Saves.deserialize(Saves.serialize(old), c).state.difficulty, "operative", "старое сохранение — «Оперативник»")


func test_validator_checks_patches() -> void:
	var e := H.entries()
	var b: Dictionary = H.file(e, "balance.json")
	b.difficulty.levels.resident["sog_heet"] = {"quiet_week": -1}
	b.difficulty.levels.recruit["start"] = 5
	b.difficulty.levels.erase("operative")
	var errs := H.errors(e)
	has_issue(errs, "difficulty", "sog_heet")
	has_issue(errs, "difficulty", "ожидался объект")
	has_issue(errs, "difficulty", "нет уровня «operative»")


func test_every_level_is_winnable() -> void:
	# Безошибочная игра даёт «Чистый триумф» на любом уровне; спешка с арестами и на лёгком — арест «крота».
	for level in ["recruit", "resident"]:
		var r := H.autoplay("careful", level)
		eq(r.errors, [], level)
		eq(r.ending, "clean_triumph", "осторожная игра на уровне %s" % level)
	eq(H.autoplay("impatient", "recruit").ending, "mole_arrested")
