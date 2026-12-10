extends UiTest
## Возможности из грантовой стратегии: «Архив 1985» и эпилог «факт и вымысел», письма из дома.

const NEXT := {"type": "advance_phase"}
const QUIET := [NEXT, NEXT, NEXT, {"type": "submit_report", "report": "truth"}]
const C := "tar_calloway_martin"


func _pin(clue: String, axis: String) -> Dictionary:
	return {"type": "pin_clue", "clue_id": clue, "target_id": C, "axis": axis}


func scene_archive_reference() -> void:
	await start()
	ok(enabled("desk-object-archive"), "архив на стене")
	await key(KEY_8)
	ok(exists("module-panel-archive"), "архив открыт")
	ok(not enabled("archive-entry-arc_epilogue_real"), "эпилог закрыт до конца фазы")
	has_text("archive-entry-arc_epilogue_real", "после первой фазы операции")
	has_text("archive-entry-arc_cqt", "вызовут на полиграф")
	await press("archive-entry-arc_fialka")
	has_text("archive-text", "десять дисков")
	eq(node("archive-text").get_meta("status"), "fact")
	await shot("archive")


func scene_letter_from_home() -> void:
	await start(QUIET)
	await click("desk-object-inbox")
	await press("inbox-item-cable_a1_w2_letter_home")
	eq(node("document").get_meta("kind"), "letter")
	has_text("document", "Наташа")
	await shot("letter")


func scene_epilogue_after_phase_one() -> void:
	# Финал всей операции — настоящий: осторожный автоигрок проходит кампанию до «Чистого триумфа»,
	# поэтому итоги, условия и строки на экране правдивы (скриншот годится и для магазина).
	var run := Autoplay.run(H.content(), "careful")
	eq(run.ending, "clean_triumph", "осторожная игра — «Чистый триумф»")
	Game.reset_for_test(run.state)
	Game.phase_card = 0
	Game.changed.emit()
	await frames(3)
	eq(node("ending").get_meta("ending"), "clean_triumph")
	has_text("ending", "ЧИСТЫЙ ТРИУМФ")
	has_text("ending-checklist", "Условия «Чистого триумфа»")
	has_text("ending-stats", "реализовано дел")
	ok(not exists("ending-cause"), "у финала кампании нет строки о причине провала")
	await shot("ending-clean-triumph")
	# Эпилог: хроника своей концовки, затем документальная хроника дела Эймса.
	await press("ending-epilogue")
	eq(node("epilogue").get_meta("page"), 0)
	has_text("epilogue", "чистая партия")
	# Дальше — хроники судеб (их число зависит от прохождения), затем дело Эймса: листаем до нужного.
	for want in ["Шереметьеве", "16 апреля 1985", "Черкашин"]:
		while exists("epilogue-next") and not text_of("epilogue").contains(want):
			await press("epilogue-next")
		has_text("epilogue", want)
	await shot("epilogue-cherkashin")
	while exists("epilogue-next"):
		await press("epilogue-next")
	var pages := Archive.epilogue(Game.state, Game.content).size()
	has_text("epilogue", "Лист %d из %d" % [pages, pages])
	await press("epilogue-close")
	ok(exists("ending"), "назад к итогу")
	await press("ending-archive")
	ok(exists("module-panel-archive"), "эпилог в архиве")
	eq(node("archive-text").get_meta("entry"), "arc_epilogue_fiction")
	has_text("archive-text", "вымышлены")
	await shot("archive-epilogue")
	await key(KEY_ESCAPE)
	ok(exists("ending"), "назад к итогу")
