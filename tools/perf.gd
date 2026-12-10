extends Node
## Замер перестройки экрана в поздней кампании: стол и каждый модуль (среднее из нескольких
## сборок, число узлов), запись и загрузка сохранения. Запуск: tools/perf.sh
## (под Xvfb + OpenGL, как сценарии интерфейса; программная графика медленнее настоящей).

const REPEAT := 5


func _ready() -> void:
	var main: Control = load("res://ui/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)
	await get_tree().process_frame
	await get_tree().process_frame
	Game.reset_for_test()
	var res := Autoplay.run(Game.content, "careful", "", {}, true)
	var s: Dictionary = res.states[res.states.size() - 8]
	Game.state = s
	Game.menu_open = false
	print("Состояние: фаза %d, неделя %d, журнал %d событий" % [s.act, s.week, s.log.size()])
	for v in [""] + Game.VIEWS:
		Game.view = v
		# Прогрев: первая сборка загружает текстуры, её в замер не берём.
		(ModuleView.build(v) if v != "" else DeskView.build()).free()
		var t0 := Time.get_ticks_usec()
		var nodes := 0
		for i in REPEAT:
			var n: Control = ModuleView.build(v) if v != "" else DeskView.build()
			nodes = _count(n)
			n.free()
		var total := (Time.get_ticks_usec() - t0) / 1000.0 / REPEAT
		var inner := ""
		if v != "":
			var t := Time.get_ticks_usec()
			for i in REPEAT:
				ModuleView._content(v).free()
			var tc := (Time.get_ticks_usec() - t) / 1000.0 / REPEAT
			t = Time.get_ticks_usec()
			for i in REPEAT:
				ModuleView._edge(v).free()
			inner = "  (содержимое %.1f, кромка %.1f)" % [tc, (Time.get_ticks_usec() - t) / 1000.0 / REPEAT]
		print("  %-14s %6.1f мс  узлов %d%s" % [v if v != "" else "стол", total, nodes, inner])
	var t1 := Time.get_ticks_usec()
	var text := Saves.serialize(s)
	var t2 := Time.get_ticks_usec()
	var back := Saves.deserialize(text, Game.content)
	var t3 := Time.get_ticks_usec()
	print("  сохранение   %6.1f КБ, запись %.1f мс, загрузка %.1f мс (%s)" % [text.length() / 1024.0, (t2 - t1) / 1000.0, (t3 - t2) / 1000.0, "ok" if back.ok else back.error])
	main.free()
	Style._tex_cache.clear()
	Style._materials.clear()
	Style._gradients.clear()
	get_tree().quit()


func _count(n: Node) -> int:
	var k := 1
	for ch in n.get_children():
		k += _count(ch)
	return k
