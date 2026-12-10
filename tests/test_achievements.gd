extends TestCase
## Достижения Steam: какие события их открывают; валидатор ловит неизвестное событие.


func test_unlocked_by_events() -> void:
	var c := H.content()
	eq(Achievements.unlocked_by(c, [{"type": "op_resolved", "outcome": "clean"}]), [])
	eq(Achievements.unlocked_by(c, [{"type": "op_resolved", "outcome": "aborted"}]), ["ACH_ONCE_IS_CHANCE"])
	eq(Achievements.unlocked_by(c, [{"type": "act_completed", "act": 1}, {"type": "promise_kept", "target_id": "x"}]), ["ACH_PROMISE", "ACH_PHASE_ONE"])
	# Полный путь движком: первая установленная цель даёт достижение.
	var r := H.play(self, H.fresh(), H.quiet_week() + H.quiet_week() + [H.NEXT, H.plan("op_a1_recon_potomac_cellar"), H.NEXT, H.resolve("op_a1_recon_potomac_cellar")])
	ok(Achievements.unlocked_by(c, r.events).has("ACH_FIRST_CANDIDATE"))


## Сверка при запуске и загрузке: всё, что заработано в кампании, — по журналу состояния.
func test_from_log_after_campaign() -> void:
	var r := H.autoplay("careful")
	var ids := Achievements.from_log(H.content(), r.state)
	for id in ["ACH_FIRST_AGENT", "ACH_PHASE_ONE", "ACH_PHASE_TWO", "ACH_PHASE_THREE", "ACH_PHASE_FOUR", "ACH_KRONOS",
			"ACH_NON_DECEPTIVE", "ACH_HANDED_OVER", "ACH_HOME", "ACH_CLEAN_TRIUMPH"]:
		ok(ids.has(id), "после «Чистого триумфа» есть %s" % id)
	ok(not ids.has("ACH_PYRRHIC"), "чужой концовки нет")
	eq(Achievements.from_log(H.content(), H.fresh()), [], "новая кампания — пусто")


func test_validator_unknown_event() -> void:
	var e := H.entries()
	var a: Array = H.file(e, "achievements/steam.json")
	a[0].event = "nonexistent_event"
	has_issue(H.errors(e), "achievements", "Неизвестное событие")



func test_epilogue_opens_in_final() -> void:
	var s := H.fresh()
	eq(Archive.epilogue(s, H.content()), [], "до финала эпилога нет")
	s.ending = "recalled"
	eq(Archive.epilogue(s, H.content()), [], "в отзыве в Москву — тоже")
	s.ending = "campaign_complete"
	s.flags.append("family_kept")  # итог семьи ставит движок в финале
	var pages := Archive.epilogue(s, H.content())
	var ames: Array = pages.filter(func(x): return String(x.id).begins_with("arc_ames_"))
	eq(ames.size(), 5, "пять листов хроники дела Эймса")
	eq(pages[0].id, "arc_fate_home", "сначала — возвращение домой")
