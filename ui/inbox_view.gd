class_name InboxView
## Лоток входящих: утренняя почта резидента. Открытый документ отмечается прочитанным.


## Ящики входящих: id → виды документов (пусто — особое правило в in_folder).
## Сколько документов показывать сразу; остальные — кнопкой «Показать ещё».
const PAGE := 25
const FOLDERS := ["all", "new", "tasks", "decisions", "reports", "notes", "press", "letters"]
const FOLDER_KINDS := {
	"reports": ["agent_report", "intercept", "anonymous"],
	"notes": ["vgu_note", "personnel_file"],
	"press": ["press_clipping"],
	"letters": ["letter"],
}


static func in_folder(folder: String, d: Dictionary, s: Dictionary) -> bool:
	match folder:
		"all":
			return true
		"new":
			return not s.read_cables.has(d.cable_id) or _awaits(d, s)
		"decisions":
			return _awaits(d, s)
		"tasks":
			return false
	return FOLDER_KINDS.get(folder, []).has(d.kind)


## Документ, в котором ничего не нужно делать: нет неотмеченных сведений, резолюции и ответа.
static func quiet(d: Dictionary, s: Dictionary, chunks = null) -> bool:
	var left: int = chunks.get(d.cable_id, 0) if chunks is Dictionary else Campaign.untaken_chunks(s, Game.content, d.cable_id).size()
	if _awaits(d, s) or left > 0:
		return false
	return not (d.get("reply") != null and not s.get("replies", {}).has(d.cable_id))


## Неснятые сведения по документам: cable_id → сколько. Один проход по уликам вместо прохода
## на каждую строку списка (к пятой фазе это сотни документов × сотни улик).
static func untaken_by_cable(s: Dictionary) -> Dictionary:
	var out := {}
	for c in Game.content.clues:
		if c.source.channel == "document" and not s.clues.has(c.clue_id):
			out[c.source.from] = out.get(c.source.from, 0) + 1
	return out


## Документ ждёт резолюции заместителя резидента.
static func _awaits(d: Dictionary, s: Dictionary) -> bool:
	return d.get("resolution") != null and not s.get("resolutions", {}).has(d.cable_id)


## «8 октября 1984 г., 07:42» — когда документ поступил в резидентуру.
static func received_text(s: Dictionary, d: Dictionary) -> String:
	var r := Paperwork.received(s, Game.content, d)
	return "%s, %02d:%02d" % [Fmt.date(r.date), r.hour, r.minute]


static func build() -> Control:
	var s: Dictionary = Game.state
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(ModuleView.header(T.t("inbox.name"), T.t("inbox.hint")))

	var by_id := {}
	for c in Game.content.cables:
		by_id[c.cable_id] = c
	var all_docs: Array = []
	for id in s.delivered_cables:
		var c: Dictionary = by_id.get(id, {})
		if not c.is_empty() and c.kind != "directive":
			all_docs.append(c)
	var chunks := untaken_by_cable(s)
	# Свежие сверху: по дате и времени поступления (время считаем один раз на документ —
	# к пятой фазе документов под двести, сортировка с пересчётом занимала десятки миллисекунд).
	var received := {}
	var dates := {}
	for d in all_docs:
		received[d.cable_id] = Paperwork.received(s, Game.content, d, dates)
	all_docs.sort_custom(func(a, b): return received[a.cable_id].key > received[b.cable_id].key)
	var folder: String = Game.inbox_folder
	var docs: Array = all_docs.filter(func(d): return in_folder(folder, d, s))
	var show_decisions := folder in ["all", "new", "decisions"]

	# Ящики по темам: число — непрочитанные (и решения, которые ждут ответа).
	var tabs := HFlowContainer.new()
	tabs.name = "inbox-folders"
	tabs.position = Vector2(28, 76)
	tabs.size = Vector2(440, 0)
	tabs.custom_minimum_size.x = 440
	tabs.add_theme_constant_override("h_separation", 6)
	tabs.add_theme_constant_override("v_separation", 6)
	# Счётчики ящиков — один проход по непрочитанным, решения и задания — по разу.
	var unread_docs: Array = all_docs.filter(func(d): return not s.read_cables.has(d.cable_id))
	var arrived_decisions: Array = Decisions.arrived(s, Game.content)
	var waiting_decisions: int = arrived_decisions.filter(func(x): return not s.decisions.has(x.decision_id)).size()
	var open_tasks: int = CentreTasks.open_tasks(s, Game.content).size()
	var letters_waiting: int = Family.waiting(s, Game.content).size()
	for f in FOLDERS:
		var n: int = unread_docs.filter(func(d): return in_folder(f, d, s)).size()
		if f in ["all", "new", "decisions"]:
			n += waiting_decisions
		if f in ["all", "new", "tasks"]:
			n += open_tasks
		if f == "letters":
			n = maxi(n, letters_waiting)
		var on: bool = f == folder
		var label := T.t("inbox.folder." + f) + (" · %d" % n if n > 0 else "")
		var tb := Style.button(label, "inbox-folder-" + f, Style.INK if on else Style.PAPER, Style.PAPER if on else Color(0, 0, 0, 0.25), Color(Style.PAPER, 0.5), 13)
		tb.pressed.connect(Game.set_inbox_folder.bind(f))
		tabs.add_child(tb)
	# «Отметить прочитанными»: только то, где делать нечего, — без неотмеченных сведений,
	# резолюций и писем, ждущих ответа (они остаются новыми).
	var plain: Array = docs.filter(func(d): return not s.read_cables.has(d.cable_id) and quiet(d, s, chunks)).map(func(d): return d.cable_id)
	if not plain.is_empty():
		var mr := Style.button(T.t("inbox.markRead", {"n": plain.size()}), "inbox-mark-read", Color(Style.PAPER, 0.85), Color(0, 0, 0, 0.15), Color(Style.PAPER, 0.35), 13)
		mr.tooltip_text = T.t("inbox.markReadHint")
		mr.pressed.connect(Game.dispatch.bind({"type": "read_cables", "cable_ids": plain}))
		tabs.add_child(mr)
	root.add_child(tabs)

	var scroll := ScrollContainer.new()
	scroll.set_meta("scroll_key", "inbox-list-" + folder)
	scroll.position = Vector2(28, 160)
	scroll.size = Vector2(440, 576)
	# Список начинается под вкладками, сколько бы строк они ни заняли.
	tabs.resized.connect(func():
		scroll.position.y = tabs.position.y + tabs.size.y + 10
		scroll.size.y = 736 - scroll.position.y)
	var list := Style.vbox(8)
	list.name = "inbox-list"
	list.custom_minimum_size.x = 420
	# Пробный пакет «крота» — самым первым, пока ждёт решения.
	if s.get("package") != null and show_decisions and (folder != "new" or Dangle.open(s)):
		var open := Dangle.open(s)
		var pb := Button.new()
		pb.name = "package-item"
		pb.focus_mode = Control.FOCUS_NONE
		var psb := Style.box(Color(Style.STAMP_RED, 0.25 if Game.inbox_selected == PackageView.ITEM else 0.14), Style.STAMP_RED if open else Color(0, 0, 0, 0), 0, 0, 10)
		psb.border_width_left = 4
		for st in ["normal", "hover", "pressed"]:
			pb.add_theme_stylebox_override(st, psb)
		pb.pressed.connect(Game.select_document.bind(PackageView.ITEM))
		var pv := Style.vbox(2)
		pv.position = Vector2(14, 8)
		pv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pv.add_child(Style.label(T.t("package.waiting") if open else T.t("decision.done"), Style.form(), 13, Color(Style.PAPER, 0.75)))
		pv.add_child(Style.para(T.loc(Dangle.config(Game.content).title), 390, Style.form(open), 17, Style.PAPER))
		pb.add_child(pv)
		pb.custom_minimum_size = Vector2(420, 64)
		list.add_child(pb)
	# Задания Центра — самыми первыми: открытые со сроком отмечены красным.
	if folder in ["all", "new", "tasks"]:
		for t in Game.content.get("tasks", []):
			var tst = s.get("tasks", {}).get(t.task_id)
			if tst == null or (folder == "new" and tst.status != "open"):
				continue
			var open_t: bool = tst.status == "open"
			var tb := Button.new()
			tb.name = "task-item-" + t.task_id
			tb.focus_mode = Control.FOCUS_NONE
			var tsb := Style.box(Color(Style.OCHRE, 0.3 if t.task_id == Game.inbox_selected else 0.14), Style.OCHRE if open_t else Color(0, 0, 0, 0), 0, 0, 10)
			tsb.border_width_left = 4
			for stn in ["normal", "hover", "pressed"]:
				tb.add_theme_stylebox_override(stn, tsb)
			tb.pressed.connect(Game.select_document.bind(t.task_id))
			var tv := Style.vbox(2)
			tv.position = Vector2(14, 8)
			tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tv.add_child(Style.label(T.t("task.due", {"week": tst.due}) if open_t else T.t("task.status." + tst.status, {"n": tst.get("wrong", 0)}), Style.form(), 13, Color(Style.PAPER, 0.75)))
			tv.add_child(Style.para(T.loc(t.title), 390, Style.form(open_t), 17, Style.PAPER))
			tb.add_child(tv)
			tb.custom_minimum_size = Vector2(420, 64)
			list.add_child(tb)
	# Старые документы — порциями по PAGE: сотни строк перестраивались бы на каждый щелчок.
	var limit: int = maxi(PAGE, Game.inbox_limit)
	var sel := docs.find(by_id.get(Game.inbox_selected, {}))
	if sel >= limit:
		limit = (sel / PAGE + 1) * PAGE  # открытый документ (по ссылке, из подсказки) виден в списке
	var hidden := maxi(0, docs.size() - limit)
	for d in docs.slice(0, limit):
		var unread: bool = not s.read_cables.has(d.cable_id)
		var cur: bool = d.cable_id == Game.inbox_selected
		var b := Button.new()
		b.name = "inbox-item-" + d.cable_id
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(420, 64)
		var bg := Color(Style.PAPER, 0.22 if cur else 0.08)
		var sb := Style.box(bg, Style.STAMP_RED if unread or _awaits(d, s) else Color(0, 0, 0, 0), 0, 0, 10)
		sb.border_width_left = 4
		b.add_theme_stylebox_override("normal", sb)
		var hov := sb.duplicate()
		hov.bg_color = Color(Style.PAPER, 0.16)
		b.add_theme_stylebox_override("hover", hov)
		b.add_theme_stylebox_override("pressed", hov)
		b.pressed.connect(Game.select_document.bind(d.cable_id))
		var v := Style.vbox(2)
		v.position = Vector2(14, 8)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var left: int = chunks.get(d.cable_id, 0)
		var r: Dictionary = received[d.cable_id]
		var meta := "%s · %s, %02d:%02d" % [T.t("doc.kind." + d.kind), Fmt.date(r.date), r.hour, r.minute]
		if left > 0:
			meta += " · " + T.t("inbox.chunks", {"n": left})
		if _awaits(d, s):
			meta += " · " + T.t("inbox.awaits")
		elif Paperwork.is_info(s, Game.content, d):
			meta += " · " + T.t("inbox.info")
		v.add_child(Style.label(meta, Style.form(), 13, Color(Style.PAPER, 0.7)))
		var subj := Style.para(T.loc(d.subject), 390, Style.form(unread), 17, Style.PAPER)
		subj.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(subj)
		b.add_child(v)
		# Высота по реальному числу строк темы (перенос по ширине 390).
		var subj_h := Style.form(unread).get_multiline_string_size(T.loc(d.subject), HORIZONTAL_ALIGNMENT_LEFT, 390, Style.fs(17)).y
		b.custom_minimum_size.y = maxf(64, subj_h + Style.fs(13) + 30)
		list.add_child(b)
	if hidden > 0:
		var more := Style.button(T.t("inbox.more", {"n": mini(PAGE, hidden), "left": hidden}), "inbox-more", Color(Style.PAPER, 0.85), Color(0, 0, 0, 0.15), Color(Style.PAPER, 0.35), 13)
		more.custom_minimum_size.x = 420
		more.pressed.connect(Game.show_more_inbox.bind(limit + PAGE))
		list.add_child(more)
	# Решения резидента — в конце списка (так просил автор): ждущие решения отмечены красным.
	for dec in (arrived_decisions if show_decisions else []):
		var waiting: bool = not s.decisions.has(dec.decision_id)
		if folder == "new" and not waiting:
			continue
		var on: bool = dec.decision_id == Game.inbox_selected
		var db := Button.new()
		db.name = "decision-item-" + dec.decision_id
		db.focus_mode = Control.FOCUS_NONE
		var dsb := Style.box(Color(Style.STAMP_RED, 0.25 if on else 0.14), Style.STAMP_RED if waiting else Color(0, 0, 0, 0), 0, 0, 10)
		dsb.border_width_left = 4
		db.add_theme_stylebox_override("normal", dsb)
		db.add_theme_stylebox_override("hover", dsb)
		db.add_theme_stylebox_override("pressed", dsb)
		db.pressed.connect(Game.select_document.bind(dec.decision_id))
		var dv := Style.vbox(2)
		dv.position = Vector2(14, 8)
		dv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dv.add_child(Style.label(T.t("decision.waiting") if waiting else T.t("decision.done"), Style.form(), 13, Color(Style.PAPER, 0.75)))
		dv.add_child(Style.para(T.loc(dec.title), 390, Style.form(waiting), 17, Style.PAPER))
		db.add_child(dv)
		db.custom_minimum_size = Vector2(420, 64)
		list.add_child(db)
	scroll.add_child(list)
	root.add_child(scroll)

	var reader := ScrollContainer.new()
	reader.set_meta("scroll_key", "inbox-reader-" + Game.inbox_selected)  # новый документ — сверху
	reader.position = Vector2(500, 76)
	reader.size = Vector2(1010, 660)
	var center := CenterContainer.new()
	center.custom_minimum_size = Vector2(990, 0)
	var cur_doc: Dictionary = by_id.get(Game.inbox_selected, {})
	var cur_dec := Decisions.by_id(Game.content, Game.inbox_selected)
	var cur_task := CentreTasks.by_id(Game.content, Game.inbox_selected)
	if not cur_task.is_empty() and s.get("tasks", {}).has(cur_task.task_id):
		center.add_child(TaskView.build(cur_task))
	elif Game.inbox_selected == PackageView.ITEM and s.get("package") != null:
		center.add_child(PackageView.build())
	elif not cur_dec.is_empty() and arrived_decisions.has(cur_dec):
		center.add_child(DecisionView.build(cur_dec))
	elif not cur_doc.is_empty() and s.delivered_cables.has(cur_doc.cable_id) and cur_doc.kind != "directive":
		center.add_child(DocumentView.build(cur_doc))
	else:
		var has_unread := not Cipher.unread_mail(s, Game.content).is_empty()
		center.add_child(Style.label(T.t("inbox.pick") if has_unread else T.t("inbox.allRead"), Style.mono(), 16, Color(Style.PAPER, 0.6)))
	reader.add_child(center)
	root.add_child(reader)
	return root
