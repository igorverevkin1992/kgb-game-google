extends UiTest
## Крупный шрифт (до 130 %): главные кнопки модулей видны целиком — не уходят за край колонки,
## стены или экрана. Кадры — build/screens/scale130-*.

const WALL_BOTTOM := 300.0
const FRAME_RIGHT := 1568.0


## Узел целиком в границах по горизонтали: внутри своей прокрутки (по вертикали её можно листать)
## и внутри рамки модуля.
func _inside(name: String, right := FRAME_RIGHT) -> void:
	var c := node(name) as Control
	if c == null:
		failures.append("нет «%s»" % name)
		return
	var r := c.get_global_rect()
	ok(r.end.x <= right + 1.0, "«%s» выходит за правый край (%d > %d)" % [name, int(r.end.x), int(right)])
	var p := c.get_parent()
	while p != null and not (p is ScrollContainer):
		p = p.get_parent()
	if p is ScrollContainer:
		var sr := (p as ScrollContainer).get_global_rect()
		ok(r.end.x <= sr.end.x + 1.0, "«%s» обрезан прокруткой справа (%d > %d)" % [name, int(r.end.x), int(sr.end.x)])


func scene_scale130_modules() -> void:
	Game.reset_for_test(H.act4_state())
	await frames(3)
	for sc in Game.TEXT_SCALES:
		Game.set_text_scale(sc)
		await frames(2)
		var tag := "%d" % int(round(sc * 100))
		# Стол: колонка у календаря не сползает на стол.
		for b in ["advance-phase", "analyst-toggle", "save-game"]:
			var c := node(b) as Control
			ok(c != null and c.get_global_rect().end.y <= WALL_BOTTOM + 1.0, "%s %%: «%s» ниже края стены" % [tag, b])
		if sc > 1.2:
			await shot("scale130-desk")
		Game.open("finance")
		await frames(3)
		for n in ["tranche-send", "tranche-preview", "amount-rest", "instrument-escrow"]:
			if exists(n):
				_inside(n)
		if sc > 1.2:
			await shot("scale130-finance")
		Game.open("counterintel")
		await frames(3)
		_inside("list-week-38")
		_inside("list-contest")
		var grid := node("list-grid") as Control
		var sched := node("list-schedule") as Control
		ok(grid.get_global_rect().position.y >= sched.get_global_rect().end.y, "%s %%: картотека наезжает на график" % tag)
		if sc > 1.2:
			await shot("scale130-counterintel")
			Game.select_card(Game.content.list[0].card_id)
			await frames(3)
			await shot("scale130-counterintel-card")
		Game.close()
		await frames(2)
	if true:
		Game.set_text_scale(1.3)
		for v in ["map", "mice", "cipher", "dialog", "inbox", "archive", "evidence"]:
			Game.open(v)
			await frames(3)
			await shot("scale130-" + v)
		Game.close()
	Game.set_text_scale(1.0)


## Служебная папка на вкладке «Настройки» выше экрана: она прокручивается, и до кнопок внизу
## (громкость, «Назад», «Выйти») можно долистать при 100 % и 130 %.
func scene_service_folder_scrolls() -> void:
	await start()
	for sc in [1.0, 1.3]:
		Game.set_text_scale(sc)
		Game.open_service()
		await press("service-tab-settings")
		var scroll := node("service-folder-scroll") as ScrollContainer
		ok(scroll != null, "служебная папка прокручивается")
		scroll.scroll_vertical = 100000
		await frames(3)
		for n in ["vol-ambient-0", "service-close", "service-quit"]:
			var c := node(n) as Control
			ok(c != null and c.get_global_rect().end.y <= 900.0 + 1.0, "%d %%: «%s» видна после прокрутки" % [int(sc * 100), n])
		if sc > 1.2:
			await shot("scale130-service-bottom")
		await press("service-close")
		ok(not exists("service-folder"), "папка закрыта кнопкой внизу")
	Game.set_text_scale(1.0)


## Опечатка в имени модуля не роняет экран: модуль просто не открывается.
func scene_open_unknown_view() -> void:
	await start()
	Game.open("board")
	await frames()
	eq(Game.view, "", "неизвестный модуль")
	ok(exists("desk-object-map"), "стол на месте")
