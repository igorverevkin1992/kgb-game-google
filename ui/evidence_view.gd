class_name EvidenceView
## Сейф с вещественными доказательствами: слева — предметы, справа — выбранный предмет. Его
## можно перевернуть (стороны) и указать деталь, которая кажется важной. Верная деталь даёт
## сведения на доску мотивов или продвигает сюжетную линию; неверная — пометка, без штрафа.

const LEFT_W := 420.0
const RIGHT_X := 480.0
const RIGHT_W := 1020.0
const TOP := 76.0
const H := 660.0


static func ordered_items(s: Dictionary, c: Dictionary) -> Array:
	var items: Array = Evidence.arrived(s, c)
	items.reverse()  # свежие сверху
	# Недоосмотренные предметы — вверху списка.
	var unfinished: Array = []
	var finished: Array = []
	for it in items:
		if _left_to_find(it, Evidence.record(s, it.item_id)) > 0:
			unfinished.append(it)
		else:
			finished.append(it)
	return unfinished + finished


static func current_item(s: Dictionary, c: Dictionary) -> Dictionary:
	var items := ordered_items(s, c)
	var cur := Evidence.by_id(c, Game.evidence_selected)
	if cur.is_empty() or not items.has(cur):
		return items[0] if not items.is_empty() else {}
	return cur


static func build() -> Control:
	var s: Dictionary = Game.state
	var c: Dictionary = Game.content
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(ModuleView.header(T.t("module.evidence.name"), T.t("evidence.note")))
	var items := ordered_items(s, c)
	var cur := current_item(s, c)

	var scroll := ScrollContainer.new()
	scroll.position = Vector2(28, TOP)
	scroll.size = Vector2(LEFT_W + 16, H)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := Style.vbox(8)
	list.name = "evidence-list"
	list.custom_minimum_size.x = LEFT_W
	if items.is_empty():
		list.add_child(Style.para(T.t("evidence.empty"), LEFT_W, Style.mono(), 14, Color(Style.PAPER, 0.6)))
	for it in items:
		var r := Evidence.record(s, it.item_id)
		var left := _left_to_find(it, r)
		var on: bool = not cur.is_empty() and it.item_id == cur.item_id
		var b := Style.button("%s\n%s" % [T.loc(it.title), T.t("evidence.left", {"n": left}) if left > 0 else T.t("evidence.done")],
			"evidence-item-" + it.item_id, Style.INK if on else Style.PAPER, Style.PAPER if on else Color(0, 0, 0, 0.25), Style.OCHRE if left > 0 else Color(Style.PAPER, 0.4), 14)
		b.custom_minimum_size.x = LEFT_W
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.pressed.connect(Game.select_evidence.bind(it.item_id))
		list.add_child(b)
	scroll.add_child(list)
	root.add_child(scroll)
	if not cur.is_empty():
		root.add_child(_item(s, cur))
	return root


static func _left_to_find(it: Dictionary, r: Dictionary) -> int:
	var n := 0
	for side in it.sides:
		for d in side.details:
			if d.correct and not r.found.has(d.detail_id):
				n += 1
	return n


static func _item(s: Dictionary, it: Dictionary) -> Control:
	var r := Evidence.record(s, it.item_id)
	var side_i := clampi(Game.evidence_side, 0, it.sides.size() - 1)
	var side: Dictionary = it.sides[side_i]
	var sc := ScrollContainer.new()
	sc.set_meta("scroll_key", "evidence-%s-%d" % [it.item_id, side_i])
	sc.position = Vector2(RIGHT_X, TOP)
	sc.size = Vector2(RIGHT_W + 16, H)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := Style.vbox(12)
	v.name = "evidence-card"
	v.custom_minimum_size.x = RIGHT_W
	v.add_child(Style.label(T.t("evidence.kind." + it.kind).to_upper() + " · " + T.loc(it.source), Style.form(), 14, Color(Style.PAPER, 0.7)))
	v.add_child(Style.label(T.loc(it.title), Style.form(true), 26, Style.PAPER_LIGHT))
	# Стороны предмета: перевернуть (стрелки или клавиша F).
	var tabs := Style.hbox(8)
	for i in it.sides.size():
		var on: bool = i == side_i
		var sd: Dictionary = it.sides[i]
		var total_d: int = sd.details.size()
		var tried_d: int = sd.details.filter(func(x): return r.tried.has(x.detail_id)).size()
		var tb := Style.button("%s (%d/%d)" % [T.loc(sd.title), tried_d, total_d], "evidence-side-%d" % i,
			Style.INK if on else Style.PAPER, Style.PAPER if on else Color(0, 0, 0, 0.25), Color(Style.PAPER, 0.5), 14)
		tb.pressed.connect(Game.set_evidence_side.bind(i))
		tabs.add_child(tb)
	v.add_child(tabs)
	# Сам предмет: фото стороны (если есть) с местами деталей, иначе — карточка «бумаги» с текстом.
	var img_path := "res://assets/art/evidence/%s.webp" % side.get("image", "")
	var dw := RIGHT_W
	var dv := v
	var spots := {}
	if str(side.get("image", "")) != "" and ResourceLoader.exists(img_path):
		var cols := Style.hbox(20)
		var pv := Style.vbox(10)
		pv.add_child(_photo(it, side, r, Style.tex(img_path), spots))
		if not side.get("overlay", false):
			pv.add_child(Style.para(T.loc(side.text), PHOTO_W - 10, Style.serif(false, true), 16, Color(Style.PAPER, 0.8)))
		cols.add_child(pv)
		dw = RIGHT_W - PHOTO_W - 20
		dv = Style.vbox(12)
		dv.custom_minimum_size.x = dw
		cols.add_child(dv)
		v.add_child(cols)
	else:
		var paper := Style.panel(Color("#ece4cf") if it.kind != "photo" else Color("#cfc8b6"), 28, Color(Style.INK, 0.4), 1)
		Style.paper(paper, "notebook" if it.kind in ["card", "note", "book"] else "form")
		paper.rotation_degrees = -0.4 if side_i == 0 else 0.5
		var pt := Style.para(T.loc(side.text), RIGHT_W - 80, Style.serif(false, it.kind in ["card", "note", "book"]), 19, Style.INK)
		pt.add_theme_constant_override("line_spacing", 5)
		paper.add_child(pt)
		v.add_child(paper)
	dv.add_child(Style.label(T.t("evidence.pick"), Style.form(true), 15, Color(Style.PAPER, 0.85)))
	var found_clue := false
	for d in side.details:
		var did: String = d.detail_id
		var tried: bool = r.tried.has(did)
		var found: bool = r.found.has(did)
		if found and String(d.get("clue_id", "")) != "":
			found_clue = true
		var mark := T.t("evidence.found") if found else (T.t("evidence.nothing") if tried else "")
		var b := Style.button(T.loc(d.label) + mark, "evidence-detail-" + did,
			Style.INK if found else Style.PAPER, Color("#e9c46a") if found else Color(0, 0, 0, 0.25), Color(Style.PAPER, 0.5), 15)
		b.disabled = tried
		# Осмотренная деталь неактивна, но читается: найденная — тёмным по жёлтому.
		b.add_theme_color_override("font_disabled_color", Style.INK if found else Color(Style.PAPER, 0.55))
		if found:
			b.add_theme_stylebox_override("disabled", Style.box(Color("#e9c46a"), Color(Style.PAPER, 0.5), 1, 0, 8))
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size.x = dw
		b.pressed.connect(Game.dispatch.bind({"type": "inspect_detail", "item_id": it.item_id, "detail_id": did}))
		# Кросс-подсветка между кнопкой детали и областью на снимке.
		if spots.has(did) and not tried:
			var sp_info: Dictionary = spots[did]
			var sp_btn: Button = sp_info.btn
			var sp_norm: StyleBox = sp_info.normal
			var sp_hov: StyleBox = sp_info.hover
			var btn_norm: StyleBox = b.get_theme_stylebox("normal")
			var btn_hov: StyleBox = Style.box(Color(Style.OCHRE, 0.22), Color("#e9c46a"), 2, 0, 8)
			b.mouse_entered.connect(func(): sp_btn.add_theme_stylebox_override("normal", sp_hov))
			b.mouse_exited.connect(func(): sp_btn.add_theme_stylebox_override("normal", sp_norm))
			sp_btn.mouse_entered.connect(func(): b.add_theme_stylebox_override("normal", btn_hov))
			sp_btn.mouse_exited.connect(func(): b.add_theme_stylebox_override("normal", btn_norm))
		dv.add_child(b)
		if tried:
			var note := Style.para(T.loc(d.note), dw - 20, Style.serif(false, true), 15, Color("#f0d9a0") if found else Color(Style.PAPER, 0.65))
			note.name = "evidence-note-" + did
			dv.add_child(note)
	if found_clue and Game.act() >= Modules.unlock_act("mice"):
		var to_board := Style.button(T.t("evidence.toBoard"), "evidence-to-board", Style.INK, Style.PAPER, Style.PAPER, 14)
		to_board.pressed.connect(Game.open.bind("mice"))
		dv.add_child(to_board)
	sc.add_child(v)
	return sc


## Фото стороны: снимок на весь ряд (до PHOTO_H по высоте), текст стороны поверх (overlay) и
## прозрачные зоны деталей — наведение подсвечивает, щелчок осматривает; найденная — жёлтая рамка.
const PHOTO_H := 560.0
const PHOTO_W := 620.0


static func _photo(it: Dictionary, side: Dictionary, r: Dictionary, tex: Texture2D, spots := {}) -> Control:
	var ts := tex.get_size()
	var sc := minf((PHOTO_W - 16) / ts.x, PHOTO_H / ts.y)  # 16 — белые поля фотографии
	var size := ts * sc
	var holder := Control.new()
	holder.name = "evidence-photo"
	holder.custom_minimum_size = Vector2(PHOTO_W, size.y + 8)
	var frame := Panel.new()
	var sb := Style.box(Color("#f3efe4") if it.kind == "photo" else Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 0)
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 10
	frame.add_theme_stylebox_override("panel", sb)
	var pad := 8.0 if it.kind == "photo" else 0.0
	frame.position = Vector2(maxf(0.0, (PHOTO_W - size.x) / 2 - pad), 0)
	frame.size = size + Vector2(pad * 2, pad * 2)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(frame)
	var pic := TextureRect.new()
	pic.texture = tex
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_SCALE
	pic.position = Vector2(pad, pad)
	pic.size = size
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(pic)
	var tr: Array = side.get("text_rect", [])
	if side.get("overlay", false) and tr.size() == 4:
		# Лицевая сторона — печать, оборот и надписи — от руки (курсив). Автоподбор кегля под рамку при 130%.
		var hand: bool = it.sides.find(side) > 0
		var box_w: float = size.x * tr[2]
		var box_h: float = size.y * tr[3]
		var font: Font = Style.serif(false, hand)
		var txt := T.loc(side.text)
		var fs_px: int = Style.fs(17)
		while fs_px > 11:
			var est_lines := ceili(font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_px).x / maxf(40.0, box_w * 0.88))
			if est_lines * (fs_px + 5) <= box_h:
				break
			fs_px -= 1
		var lbl := Style.para(txt, box_w, font, 17, Style.INK if not hand else Color("#2c3e66"))
		lbl.add_theme_font_size_override("font_size", fs_px)
		lbl.name = "evidence-overlay"
		lbl.position = pic.position + Vector2(size.x * tr[0], size.y * tr[1])
		lbl.custom_minimum_size = Vector2(box_w, box_h)
		lbl.size = Vector2(box_w, box_h)
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		frame.add_child(lbl)
	for d in side.details:
		var rc: Array = d.get("rect", [])
		if rc.size() != 4:
			continue
		var tried: bool = r.tried.has(d.detail_id)
		var found: bool = r.found.has(d.detail_id)
		var hb := Button.new()
		hb.name = "evidence-spot-" + d.detail_id
		hb.focus_mode = Control.FOCUS_NONE
		hb.tooltip_text = T.loc(d.label)
		hb.position = pic.position + Vector2(size.x * rc[0], size.y * rc[1])
		hb.size = Vector2(size.x * rc[2], size.y * rc[3])
		var col := Color("#e9c46a") if found else (Color(Style.PAPER, 0.45) if tried else Color(Style.PAPER, 0.25))
		var normal := Style.box(Color(0, 0, 0, 0), col, 3 if found else (2 if tried else 1), 0, 0)
		var hover := Style.box(Color(1, 0.95, 0.75, 0.16), Color("#e9c46a"), 2, 0, 0)
		for st in ["normal", "disabled", "focus"]:
			hb.add_theme_stylebox_override(st, normal)
		hb.add_theme_stylebox_override("hover", hover if not tried else normal)
		hb.add_theme_stylebox_override("pressed", hover)
		hb.disabled = tried
		hb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not tried else Control.CURSOR_ARROW
		hb.pressed.connect(Game.dispatch.bind({"type": "inspect_detail", "item_id": it.item_id, "detail_id": d.detail_id}))
		frame.add_child(hb)
		spots[d.detail_id] = {"btn": hb, "normal": normal, "hover": hover}
	return holder
