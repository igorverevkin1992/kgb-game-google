extends Control
## Главная сцена: перестраивает экран при каждом изменении Game (это миллисекунды) и
## обрабатывает клавиши: 1–7 — модули и почта (без меню), Esc — закрыть открытое,
## на чистом столе — служебная папка (сохранения и настройки).


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = Style.scroll_theme()
	Game.changed.connect(_render)
	_render()


var _render_gen := 0
var _last_view := ""
var _last_overlay := ""


func _fade_in(c: Control) -> void:
	if Game.settings.get("instant_text", false):
		return
	c.modulate.a = 0.0
	var tw := c.create_tween()
	tw.tween_property(c, "modulate:a", 1.0, 0.1)


func _render() -> void:
	_render_gen += 1
	var gen := _render_gen
	if T.track:
		T.seen.clear()
	var scrolls := _scroll_positions()
	for c in get_children():
		remove_child(c)
		c.queue_free()
	if Game.content.is_empty():
		add_child(Style.label("Контент игры содержит ошибки — запустите tools/validate.sh", Style.form(true), 24, Style.STAMP_RED))
		return
	if not (Game.menu_open and DeskView.photo_texture() != null):
		add_child(DeskView.build())
	if Game.menu_open:
		_last_view = ""
		_last_overlay = "menu"
		add_child(MainMenu.build())
		if Game.settings.get("author", false):
			add_child(AuthorView.badge())
		if not Game.author_edit.is_empty():
			add_child(AuthorView.editor())
		if Game.notice != "" and Time.get_ticks_msec() - Game.notice_at < 2400:
			add_child(_notice())
		if not scrolls.is_empty():
			_restore_scrolls.call_deferred(scrolls, gen)
		return
	if Game.view != "":
		var mv := ModuleView.build(Game.view)
		add_child(mv)
		if Game.view != _last_view:
			_fade_in(mv)
	_last_view = Game.view
	var cur_overlay := ""
	var top_overlay: Control = null
	if Game.close_preview and Game.state.ending == null:
		cur_overlay = "close_preview"
		top_overlay = Overlays.close_act()
		add_child(top_overlay)
	if Game.act1_briefing and Game.state.ending == null and not Game.service_open:
		cur_overlay = "act1_briefing"
		top_overlay = Overlays.act1_intro()
		add_child(top_overlay)
	elif Game.phase_card > 0 and Game.state.ending == null and not Game.service_open:
		cur_overlay = "phase_card"
		top_overlay = Overlays.phase_card(Game.phase_card)
		add_child(top_overlay)
	elif Game.epilogue_page >= 0 and not Game.service_open:
		cur_overlay = "epilogue"
		top_overlay = EpilogueView.build()
		add_child(top_overlay)
	elif Game.state.ending != null and not Game.service_open and Game.view != "archive":
		cur_overlay = "ending"
		top_overlay = Overlays.ending()
		add_child(top_overlay)
	if Game.analyst_open and not Game.service_open:
		cur_overlay = "analyst"
		top_overlay = Overlays.analyst()
		add_child(top_overlay)
	if Game.service_open:
		cur_overlay = "service"
		top_overlay = Overlays.service()
		add_child(top_overlay)
	if top_overlay != null and cur_overlay != _last_overlay:
		_fade_in(top_overlay)
	_last_overlay = cur_overlay
	# Обучение: памятка модуля поверх всего, иначе — записка наставника и подсветка.
	var overlay_open: bool = Game.close_preview or Game.service_open or Game.analyst_open or Game.act1_briefing or Game.phase_card > 0 or Game.epilogue_page >= 0 or Game.state.ending != null
	if Game.help_open != "":
		add_child(TutorialView.help_card(Game.help_open))
	elif not overlay_open:
		var step := Game.tutorial_step()
		if not step.is_empty():
			add_child(TutorialView.note(step))
			if step.highlight != "":
				_highlight.call_deferred(step.highlight, gen)
	if Game.settings.get("author", false):
		add_child(AuthorView.badge())
	if not Game.author_edit.is_empty():
		add_child(AuthorView.editor())
	if Game.notice != "" and Time.get_ticks_msec() - Game.notice_at < 2400:
		add_child(_notice())
	if Game.settings.get("crt", true) and not Game.service_open:
		add_child(_crt())
	# Списки не прыгают наверх после каждого действия: прокрутка восстанавливается, когда
	# контейнеры разложат содержимое (отложенный вызов идёт после их раскладки).
	if not scrolls.is_empty():
		_restore_scrolls.call_deferred(scrolls, gen)


## Подсветка после раскладки: рамка поверх найденного узла, если он виден.
func _highlight(name: String, gen := -1) -> void:
	if gen >= 0 and gen != _render_gen:
		return
	var overlay_open: bool = Game.menu_open or Game.close_preview or Game.service_open or Game.analyst_open or Game.act1_briefing or Game.phase_card > 0 or Game.epilogue_page >= 0 or Game.state.get("ending") != null or Game.help_open != ""
	if overlay_open:
		return
	# Модуль закрывает стол: предмет на столе не виден — подсвечиваем его кнопку на кромке стола,
	# а если нужный модуль уже открыт — ничего. Если нужный узел на столе/календаре — подсвечиваем «Вернуться к столу».
	if Game.view != "" and name.begins_with("desk-object-"):
		var v := name.trim_prefix("desk-object-")
		if v == Game.view:
			return
		name = "edge-" + v
	var n := find_child(name, true, false)
	if Game.view != "" and (n == null or not _in_module(n)):
		n = find_child("module-close", true, false)
	if n is Control and n.is_visible_in_tree() and not n.is_queued_for_deletion():
		var hl := TutorialView.highlight(n)
		add_child(hl)
		var crt := get_node_or_null("crt")
		if crt != null:
			move_child(hl, crt.get_index())


func _in_module(n: Node) -> bool:
	var m := get_node_or_null("module-view")
	return m != null and m.is_ancestor_of(n)


## Позиции прокрутки всех списков на экране: {ключ: [по вертикали, по горизонтали]}.
func _scroll_positions() -> Dictionary:
	var out := {}
	for sc in find_children("*", "ScrollContainer", true, false):
		if sc.is_queued_for_deletion():
			continue
		out[_scroll_key(sc)] = [sc.scroll_vertical, sc.scroll_horizontal]
	return out


func _restore_scrolls(saved: Dictionary, gen := -1) -> void:
	if gen >= 0 and gen != _render_gen:
		return
	for sc in find_children("*", "ScrollContainer", true, false):
		var k := _scroll_key(sc)
		if k != "" and saved.has(k):
			_apply_scroll(sc, int(saved[k][0]), int(saved[k][1]))


## Большие списки (досье на доске) раскладываются позже: пока высота не известна, прокрутка
## упирается в ноль. Тогда ждём, когда полоса прокрутки узнает размер, и ставим позицию снова.
func _apply_scroll(sc: ScrollContainer, v: int, h: int) -> void:
	sc.scroll_vertical = v
	sc.scroll_horizontal = h
	if sc.scroll_vertical < v:
		var bar := sc.get_v_scroll_bar()
		var again := func():
			if is_instance_valid(sc) and sc.scroll_vertical < v:
				sc.scroll_vertical = v
		bar.changed.connect(again, CONNECT_ONE_SHOT)


## Ключ списка — путь от главной сцены: имена узлов, а у безымянных — тип и номер. Список,
## который при смене выбора должен начинаться сверху (текст документа), задаёт свой ключ
## через meta "scroll_key"; пустой ключ — список прокручивает себя сам (стенограмма).
func _scroll_key(n: Node) -> String:
	if n.has_meta("scroll_key"):
		return String(n.get_meta("scroll_key"))
	var parts: Array = []
	while n != null and n != self:
		parts.push_front(n.get_class() + str(n.get_index()) if String(n.name).begins_with("@") else String(n.name))
		n = n.get_parent()
	return "/".join(parts)


## Короткое уведомление вверху по центру; само бледнеет с учётом прошедшего времени.
func _notice() -> Control:
	var elapsed := (Time.get_ticks_msec() - Game.notice_at) / 1000.0
	var p := Style.panel(Color(0.08, 0.06, 0.04, 0.9), 12, Color(Style.PAPER, 0.5), 1)
	p.name = "notice"
	p.add_child(Style.label(Game.notice, Style.form(true), 16, Style.PAPER_LIGHT, false))
	p.position = Vector2(800 - p.get_combined_minimum_size().x / 2, 10)
	p.resized.connect(func(): p.position.x = 800 - p.size.x / 2)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := p.create_tween()
	if elapsed < 1.6:
		tw.tween_interval(1.6 - elapsed)
		tw.tween_property(p, "modulate:a", 0.0, 0.8)
	else:
		var rem := maxf(0.05, 2.4 - elapsed)
		p.modulate.a = clampf(rem / 0.8, 0.0, 1.0)
		tw.tween_property(p, "modulate:a", 0.0, rem)
	return p


## ЭЛТ-эффект поверх всего (отключается в настройках).
static var _crt_material: ShaderMaterial = null


func _crt() -> Control:
	if _crt_material == null:
		_crt_material = ShaderMaterial.new()
		_crt_material.shader = load("res://ui/crt.gdshader")
	var r := ColorRect.new()
	r.name = "crt"
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.material = _crt_material
	return r


func _exit_tree() -> void:
	_crt_material = null


## Режим правки текстов: Ctrl+щелчок по любому тексту — раньше, чем щелчок дойдёт до кнопки.
func _input(event: InputEvent) -> void:
	if Game.content.is_empty():
		return
	# Alt+Enter — полный экран / окно (раньше всего: Enter не должен нажать кнопку под фокусом).
	if event is InputEventKey and event.pressed and not event.echo and event.alt_pressed \
			and event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		Game.toggle_fullscreen()
		get_viewport().set_input_as_handled()
		return
	if not Game.settings.get("author", false) or not Game.author_edit.is_empty():
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and event.ctrl_pressed:
		Game.author_open(AuthorMode.text_at(self, event.position))
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if Game.content.is_empty():
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key: int = event.keycode
	if not Game.author_edit.is_empty():
		if key == KEY_ESCAPE:
			Game.author_close()
			get_viewport().set_input_as_handled()
		return
	var focused := get_viewport().gui_get_focus_owner()
	if focused is LineEdit or focused is TextEdit:
		if key == KEY_ESCAPE:
			focused.release_focus()
			get_viewport().set_input_as_handled()
		return
	if Game.menu_open:
		# В меню: Esc закрывает открытый пункт; клавиши модулей и F8 не действуют.
		if key == KEY_ESCAPE and Game.menu_page != "":
			Game.set_menu_page("")
			get_viewport().set_input_as_handled()
		return
	# F8 — «застрял здесь»: отметка в журнале плейтеста (для «Пути мысли»).
	if key == KEY_F8:
		Game.mark_stuck()
		get_viewport().set_input_as_handled()
		return
	if key == KEY_F5:
		Game.quick_save()
		get_viewport().set_input_as_handled()
		return
	if key == KEY_F9:
		Game.quick_load()
		get_viewport().set_input_as_handled()
		return
	if key == KEY_ESCAPE:
		if Game.help_open != "":
			Game.close_help()
		elif Game.service_open:
			Game.service_open = false
			Game.changed.emit()
		elif Game.analyst_open:
			Game.analyst_open = false
			Game.changed.emit()
		elif Game.close_preview:
			Game.close_preview = false
			Game.changed.emit()
		elif Game.act1_briefing:
			Game.close_act1_briefing()
		elif Game.phase_card > 0:
			Game.close_phase_card()
		elif Game.epilogue_page >= 0:
			Game.set_epilogue_page(-1)
		elif Game.board_analysis != "":
			Game.open_analysis("")
		elif Game.view == "archive" and Game.return_to_epilogue:
			Game.return_to_epilogue_view()
		elif Game.view == "dialog" and Game.state.get("meeting") == null and (Game.tape_selected >= 0 or Game.report_selected != ""):
			Game.tape_selected = -1
			Game.report_selected = ""
			Game.changed.emit()
		elif Game.view != "":
			Game.close()
		else:
			Game.open_service()
		get_viewport().set_input_as_handled()
		return
	# Листание документального эпилога стрелками и пробелом.
	if Game.epilogue_page >= 0 and not Game.service_open and not Game.analyst_open:
		var pages := Archive.epilogue(Game.state, Game.content)
		if key == KEY_LEFT and Game.epilogue_page > 0:
			Game.set_epilogue_page(Game.epilogue_page - 1)
			get_viewport().set_input_as_handled()
		elif (key == KEY_RIGHT or key == KEY_SPACE) and Game.epilogue_page < pages.size() - 1:
			Game.set_epilogue_page(Game.epilogue_page + 1)
			get_viewport().set_input_as_handled()
		return
	# Tab — Справка об обстановке (работает и со стола, и из модулей, и с экрана концовки).
	if key == KEY_TAB and not Game.service_open and not Game.close_preview and not Game.act1_briefing and Game.phase_card == 0 and Game.help_open == "" and Game.board_analysis == "":
		Game.toggle_analyst()
		get_viewport().set_input_as_handled()
		return
	var modal_open: bool = Game.service_open or Game.close_preview or Game.analyst_open or Game.act1_briefing or Game.phase_card > 0 \
		or Game.epilogue_page >= 0 or Game.state.get("ending") != null or Game.help_open != "" or Game.board_analysis != ""
	if modal_open or event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		return
	# Пропуск печати ленты «Фиалки» по пробелу.
	if Game.view == "cipher" and not Game.cipher_anim.is_empty() and key == KEY_SPACE:
		Game.finish_decode()
		get_viewport().set_input_as_handled()
		return
	# Переворот вещдока в сейфе: ← → или F.
	if Game.view == "evidence" and key in [KEY_LEFT, KEY_RIGHT, KEY_F]:
		var cur := EvidenceView.current_item(Game.state, Game.content)
		if not cur.is_empty() and cur.sides.size() > 1:
			var d := -1 if key == KEY_LEFT else 1
			Game.set_evidence_side((Game.evidence_side + d + cur.sides.size()) % cur.sides.size())
			get_viewport().set_input_as_handled()
			return
	# Катушка на «Тембр-2М»: ← → — перемотка по строкам, пробел — к следующей оговорке.
	if Game.view == "dialog" and Game.state.meeting == null and Game.tape_selected >= 0:
		if key == KEY_LEFT or key == KEY_RIGHT:
			Game.tape_seek(-1 if key == KEY_LEFT else 1)
			get_viewport().set_input_as_handled()
			return
		if key == KEY_SPACE:
			Game.tape_next_slip()
			get_viewport().set_input_as_handled()
			return
	# Во время живой беседы или активной проверки на полиграфе клавиши 1–9 не уводят из открытого модуля.
	var poly = Game.state.get("polygraph")
	var live_exam: bool = poly != null and poly.get("exam") != null and not poly.exam.has("verdict")
	if key >= KEY_1 and key <= KEY_9:
		var v := Modules.by_hotkey(key - KEY_0)
		if v != "":
			if Game.view == "dialog" and Game.state.get("meeting") != null and v != "dialog":
				return
			if Game.view == "counterintel" and live_exam and v != "counterintel":
				return
			Game.open(v)
			get_viewport().set_input_as_handled()
