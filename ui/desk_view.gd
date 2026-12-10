class_name DeskView
## Кабинет на сцене 1600×900: стена (0–300) и стол (300–900). Предметы — кнопки:
## клик открывает модуль. Координаты — в пикселях сцены (окончательная раскладка, арт — шаг 9).

## Прямоугольники предметов: name → [x, y, w, h, поворот°, svg].
const OBJECTS := {
	"mice": [750, 26, 310, 260, 0.0, "corkboard"],
	"counterintel": [1110, 30, 250, 250, 0.0, "console"],
	"map": [50, 360, 520, 416, -2.5, "map"],
	"cipher": [620, 330, 300, 290, 0.0, "fialka"],
	"inbox": [610, 650, 290, 222, 0.0, "inbox"],
	"finance": [950, 560, 230, 280, 5.0, "ledger"],
	"dialog": [1230, 590, 320, 260, 0.0, "recorder"],
	"archive": [40, 166, 300, 118, 0.0, "archive"],
	"evidence": [1395, 36, 180, 240, 0.0, "safe"],
}


static func build() -> Control:
	var room := Control.new()
	room.name = "room"
	room.set_anchors_preset(Control.PRESET_FULL_RECT)
	room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Кабинет рисуется на слой ниже: ярлыки и счётчики предметов (z_index 1) выходят над светом
	# лампы и остаются читаемыми, но модули, открытые поверх стола, их закрывают.
	room.z_index = -1
	var photo := photo_texture()
	if photo != null:
		_build_photo(room, photo)
		return room
	# Стена — крашеная штукатурка, стол — ореховый шпон (фотофактуры CC0, assets/textures).
	room.add_child(Style.surface("wall_plaster", Rect2(0, 0, 1600, 300), Color(0.36, 0.41, 0.33)))
	room.add_child(Style.gradient(Color(0, 0, 0, 0.3), Color(0, 0, 0, 0.0), Rect2(0, 0, 1600, 300)))
	room.add_child(Style.surface("desk_walnut", Rect2(0, 300, 1600, 600), Color(0.66, 0.52, 0.42)))
	room.add_child(Style.rect(Color(Style.VENEER, 0.4), Rect2(0, 300, 1600, 600)))
	room.add_child(Style.gradient(Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.35), Rect2(0, 300, 1600, 600)))
	# Кромка столешницы: блик сверху и тень, которую стол отбрасывает на стену.
	room.add_child(Style.gradient(Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.5), Rect2(0, 270, 1600, 30)))
	room.add_child(Style.rect(Color(0.62, 0.47, 0.33), Rect2(0, 300, 1600, 2)))
	room.add_child(Style.rect(Color(0.29, 0.2, 0.13), Rect2(0, 302, 1600, 5)))
	var lamp := Style.art("lamp", Rect2(1000, 322, 150, 190))
	lamp.name = "desk-lamp"
	room.add_child(lamp)
	for v in OBJECTS:
		room.add_child(_object(v))
	# Стакан крепкого чая в подстаканнике — ночная смена без пепельницы (контент 16+).
	room.add_child(TeaGlass.new(Rect2(930, 440, 62, 92)))
	room.add_child(_lamp_light())
	room.add_child(_lighting())
	room.add_child(_plaque())
	room.add_child(Calendar.build())
	return room


## Фотокадр стола (этап 2 реализма): assets/art/desk_photo.* — один снимок всего кабинета,
## предметы на местах DeskView.OBJECTS. Вечером и ночью — desk_photo_night, если он есть.
## Нет файла — стол собирается из фактур и SVG, как раньше.
const PHOTO_EXT := ["webp", "png", "jpg"]
static func photo_texture() -> Texture2D:
	if not Style.use_photo:
		return null
	var phase := str(Game.state.get("phase", "morning")) if not Game.state.is_empty() else "morning"
	var names := ["desk_photo_night", "desk_photo"] if phase in ["evening", "night"] else ["desk_photo"]
	for n in names:
		for ext in PHOTO_EXT:
			var path := "res://assets/art/%s.%s" % [n, ext]
			if ResourceLoader.exists(path):
				return Style.tex(path)
	return null


## Единый расчёт бейджей для всех предметов стола и нижней кромки модулей.
static func badge_for(s: Dictionary, c: Dictionary, v: String) -> Dictionary:
	if s.is_empty() or not Game.is_unlocked(v):
		return {}
	match v:
		"inbox":
			var unread_ids := {}
			for id in Cipher.unread_mail(s, c):
				unread_ids[id] = true
			var read_waiting := 0
			for cab in Paperwork.waiting(s, c):
				if not unread_ids.has(cab.cable_id):
					read_waiting += 1
			for cab in Family.waiting(s, c):
				if not unread_ids.has(cab.cable_id):
					read_waiting += 1
			var n := unread_ids.size() + read_waiting + Decisions.pending(s, c).size() \
				+ CentreTasks.open_tasks(s, c).size() + (1 if Dangle.open(s) else 0)
			if n > 0:
				return {"text": str(n), "color": Style.STAMP_RED, "name": "inbox-unread"}
		"mice":
			var fresh := Campaign.unpinned_clues(s, c).size()
			if fresh > 0:
				var any_open: bool = s.targets.values().any(func(t): return t.unlocked)
				return {"text": str(fresh), "color": Style.STAMP_RED if any_open else Color("#6e6552"), "name": "board-new"}
		"cipher":
			var pending := Cipher.pending_directives(s, c).size()
			if pending > 0:
				return {"text": str(pending), "color": Style.STAMP_RED, "name": "cipher-pending"}
			if s.phase == "night":
				return {"text": "!", "color": Style.OCHRE_DARK, "name": "cipher-night"}
		"dialog":
			var ready: int = Meeting.pending_count(s, c)
			if s.meeting != null:
				return {"text": T.t("dialog.recording"), "color": Style.STAMP_RED, "name": "dialog-ready"}
			if ready > 0:
				return {"text": str(ready), "color": Style.STAMP_RED, "name": "dialog-ready"}
		"evidence":
			var left: int = Evidence.open_count(s, c)
			if left > 0:
				return {"text": str(left), "color": Style.STAMP_RED, "name": "evidence-new"}
		"map":
			if s.phase == "evening" and not s.planned_ops.is_empty():
				return {"text": str(s.planned_ops.size()), "color": Style.STAMP_RED, "name": "map-planned"}
			if s.phase == "day" and s.planned_ops.is_empty():
				var avail := Campaign.available_ops(s, c).size()
				if avail > 0:
					return {"text": str(avail), "color": Style.OCHRE_DARK, "name": "map-available"}
		"finance":
			var n := 0
			var danger := false
			for id in s.get("agents", {}):
				var ts: Dictionary = s.targets.get(id, {})
				if ts.get("lost", false):
					continue
				var a: Dictionary = s.agents[id]
				var left_usd := Finance.promise_left(s, c, id)
				var owed: bool = left_usd > 0 and Finance.in_transit(s, id) < left_usd
				var hot: bool = int(a.get("lifestyle", 0)) >= int(c.balance.thresholds.danger)
				if hot:
					danger = true
				if owed or hot:
					n += 1
			if n > 0:
				return {"text": str(n), "color": Style.STAMP_RED if danger else Style.OCHRE_DARK, "name": "finance-alert"}
		"counterintel":
			var pg = s.get("polygraph")
			if pg != null and pg.result == "":
				var urgent: bool = int(s.week) >= int(Polygraph.by_id(c, pg.exam_id).get("week", 999))
				return {"text": "!", "color": Style.STAMP_RED if urgent else Style.OCHRE_DARK, "name": "ci-alert"}
			if s.get("list") != null and not s.flags.has(ArrestWindow.WINDOW_CLOSED_FLAG) and s.phase != "night":
				var nq := ArrestWindow.next_quota(s, c)
				if not nq.is_empty() and ArrestWindow.quota_progress(s, c, nq) < int(nq.arrests):
					return {"text": "!", "color": Style.STAMP_RED if int(nq.by_week) <= int(s.week) else Style.OCHRE_DARK, "name": "ci-alert"}
	return {}


static func _build_photo(room: Control, photo: Texture2D) -> void:
	var bg := TextureRect.new()
	bg.name = "desk-photo"
	bg.texture = photo
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.size = Vector2(1600, 900)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room.add_child(bg)
	# Варианты кадра — заплатки поверх фото (tools/desk-patch.py): почты нет — лоток пуст,
	# пульт ещё не выдан — под чехлом с пломбой.
	var night := photo.resource_path.contains("night")
	if badge_for(Game.state, Game.content, "inbox").is_empty():
		_patch(room, "inbox_empty", night)
	if not Game.is_unlocked("counterintel"):
		_patch(room, "console_covered", night)
	for v in OBJECTS:
		room.add_child(_object(v, true))
	# На фото свой свет лампы. Вечером и ночью без ночного кадра — лёгкий полумрак поверх.
	var phase := str(Game.state.get("phase", "morning")) if not Game.state.is_empty() else "morning"
	if phase in ["evening", "night"] and not photo.resource_path.contains("night"):
		room.add_child(_lighting(true))
	room.add_child(_plaque(true))
	room.add_child(Calendar.build())


const PATCH_RECTS := {"inbox_empty": Rect2(600, 640, 310, 250), "console_covered": Rect2(1095, 18, 280, 280)}


static func _patch(room: Control, name: String, night: bool) -> void:
	for n in (["desk_patch_%s_night" % name] if night else []) + ["desk_patch_%s" % name]:
		var path := "res://assets/art/%s.webp" % n
		if ResourceLoader.exists(path):
			var tr := TextureRect.new()
			tr.name = "patch-" + name
			tr.texture = Style.tex(path)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_SCALE
			tr.position = PATCH_RECTS[name].position
			tr.size = PATCH_RECTS[name].size
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			room.add_child(tr)
			return


static func _plaque(photo := false) -> Control:
	var b := Button.new()
	b.name = "plaque"
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.position = Vector2(40, 40)
	b.size = Vector2(300, 112)
	b.tooltip_text = T.t("service.title")
	var sb := Style.box(Color("#7d6a40"), Color("#5e4e2c"), 2, 0, 14)
	var hover := Style.box(Color("#8f7a4a"), Color("#5e4e2c"), 2, 0, 14)
	if photo:
		# Латунная табличка есть на фото — кнопка прозрачная, при наведении чуть светлеет.
		# Вечером и ночью (полумрак поверх фото) латунь подсвечена, чтобы тёмные буквы читались.
		var dusk := not Game.state.is_empty() and str(Game.state.get("phase", "")) in ["evening", "night"]
		sb = Style.box(Color(0.66, 0.54, 0.3, 0.45) if dusk else Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 14)
		hover = Style.box(Color(1, 0.92, 0.7, 0.16), Color(0, 0, 0, 0), 0, 0, 14)
	for s in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(s, sb if s != "hover" else hover)
	b.pressed.connect(Game.open_service)
	var v := Style.vbox(2)
	v.position = Vector2(16, 12)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(Style.label(T.t("game.title").to_upper(), Style.form(true), 22, Color("#1f1a0f"), false))
	v.add_child(Style.label(T.t("game.subtitle"), Style.form(), 14, Color("#1f1a0f"), false))
	var act := Style.label(Fmt.op_phase_named(Game.act(), Game.content), Style.form(true), 14, Color("#1f1a0f"), false)
	act.name = "act"
	v.add_child(act)
	v.add_child(Style.label("%s  [Esc]" % T.t("service.title"), Style.form(true), 13, Color("#1f1a0f"), false))
	b.add_child(v)
	return b


static func _object(v: String, photo := false) -> Control:
	var o: Array = OBJECTS[v]
	var unlocked := Game.is_unlocked(v)
	var b := Button.new()
	b.name = "desk-object-" + v
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if unlocked else Control.CURSOR_ARROW
	b.position = Vector2(o[0], o[1])
	b.size = Vector2(o[2], o[3])
	b.rotation_degrees = o[4]
	b.pivot_offset = b.size / 2
	b.disabled = not unlocked
	b.tooltip_text = T.t(_key(v, "object"))
	b.flat = true
	for s in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(s, StyleBoxEmpty.new())
	b.pressed.connect(Game.open.bind(v))
	# Бумажный ярлык с названием и клавишей (поднимается и подсвечивается при наведении).
	var tag := Style.panel(Style.PAPER_LIGHT, 4, Color(Style.INK, 0.2), 1)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tag_normal := Style.box(Style.PAPER_LIGHT, Color(Style.INK, 0.2), 1, 0, 4)
	var tag_hover := Style.box(Color("#f4efe1"), Style.STAMP_RED, 2, 0, 4)
	tag.add_theme_stylebox_override("panel", tag_normal)
	if photo:
		# Предмет уже на фото: кнопка — невидимая зона. Закрытый — притенён, наведение — тёплый отсвет.
		var veil := ColorRect.new()
		veil.name = "veil"
		veil.size = b.size
		veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		veil.color = Color(0.05, 0.05, 0.04, 0.5) if not unlocked else Color(1, 0.9, 0.7, 0.0)
		b.add_child(veil)
		b.mouse_entered.connect(func():
			if not b.disabled:
				veil.color.a = 0.13
				tag.add_theme_stylebox_override("panel", tag_hover))
		b.mouse_exited.connect(func():
			if not b.disabled:
				veil.color.a = 0.0
				tag.add_theme_stylebox_override("panel", tag_normal))
	else:
		var has_mail := not badge_for(Game.state, Game.content, "inbox").is_empty()
		var tex := Style.art(o[5] if not (v == "inbox" and has_mail) else "inbox_full", Rect2(Vector2.ZERO, b.size))
		if v == "mice":
			tex.stretch_mode = TextureRect.STRETCH_SCALE  # рамка доски — на всю (узкую) зону
		if not unlocked:
			tex.modulate = Color(0.45, 0.45, 0.42)
		b.add_child(Style.shadow_for(tex.texture, b.size, Vector2(6, 9) if o[1] < 300 else Vector2(12, 16), 20.0, 0.7))
		b.add_child(tex)
		b.mouse_entered.connect(func():
			if not b.disabled:
				tex.modulate = Color(1.12, 1.12, 1.1)
				tag.add_theme_stylebox_override("panel", tag_hover))
		b.mouse_exited.connect(func():
			if not b.disabled:
				tex.modulate = Color.WHITE
				tag.add_theme_stylebox_override("panel", tag_normal))
	if v == "map":
		b.add_child(SogMarks.new(Signals.sog_marks(Game.state.risks.sog_heat), b.size))
	# Диегетические маркеры повышенного риска (>=50% / >=75%) на остальных предметах стола.
	if v == "cipher" and Signals.pressure_tier(Game.state) > 0:
		b.add_child(RiskLamp.new(Signals.pressure_tier(Game.state), Vector2(24, 24)))
	if v == "finance" and Signals.treasury_tier(Game.state) > 0:
		b.add_child(RiskLamp.new(Signals.treasury_tier(Game.state), Vector2(22, 26)))
	if v == "mice" and Signals.mole_tier(Game.state) > 0:
		b.add_child(RiskLamp.new(Signals.mole_tier(Game.state), Vector2(22, 24)))
	if v == "counterintel" and unlocked and Signals.mole_tier(Game.state) > 0:
		b.add_child(RiskLamp.new(Signals.mole_tier(Game.state), Vector2(24, 24)))
	if v == "mice" and not photo:
		var cork := Shells.CorkTexture.new(b.size - Vector2(24, 24))
		cork.position = Vector2(12, 12)
		b.add_child(cork)
		b.add_child(CorkCards.new(Game.state.targets.values().filter(func(t): return t.unlocked).size(), b.size))
	var badge := badge_for(Game.state, Game.content, v)
	if not badge.is_empty():
		var bp := Style.panel(badge.color, 6)
		bp.name = badge.name
		var pos_map := {"mice": Vector2(b.size.x - 60, 24), "cipher": Vector2(b.size.x - 52, 20),
			"dialog": Vector2(b.size.x - 68, 20), "inbox": Vector2(b.size.x - 44, 66),
			"evidence": Vector2(b.size.x - 44, 20), "map": Vector2(b.size.x - 54, 22),
			"finance": Vector2(b.size.x - 48, 22), "counterintel": Vector2(b.size.x - 48, 20)}
		bp.position = pos_map.get(v, Vector2(b.size.x - 52, 20))
		bp.add_child(Style.label(badge.text, Style.form(true), 18 if badge.text.length() > 2 else 20, Style.PAPER_LIGHT, false))
		bp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(bp)
	var h := Style.hbox(8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(Style.label(T.t(_key(v, "name")), Style.form(), 15, Style.INK, false))
	h.add_child(Style.label("[%d]" % Modules.hotkey(v) if unlocked else T.t("desk.locked", {"phase": Fmt.op_phase_in(Modules.unlock_act(v))}), Style.form(), 13, Color(Style.INK, 0.7), false))
	tag.add_child(h)
	b.add_child(tag)
	tag.position = Vector2((b.size.x - tag.get_combined_minimum_size().x) / 2, b.size.y - 16)
	# Ярлык и счётчики — над светом и всегда ровно: на повёрнутом предмете (карта, журнал) их
	# поворот обратно, иначе края бумажки рисуются ступеньками.
	for c in b.get_children():
		if c is PanelContainer:
			c.z_index = 1
			if b.rotation != 0.0:
				var pc: PanelContainer = c
				pc.rotation = -b.rotation
				pc.resized.connect(func(): pc.pivot_offset = pc.size / 2)
	return b


## Освещение кабинета: умножающий слой — светлое пятно лампы, полумрак по краям. Вечером и
## ночью полумрак гуще. Календарь с кнопками рисуется поверх — его читаемость не страдает.
static func _lighting(photo := false) -> Control:
	var r := ColorRect.new()
	r.name = "lighting"
	r.position = Vector2.ZERO
	r.size = Vector2(1600, 900)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://ui/light.gdshader")
	var phase := str(Game.state.get("phase", "morning")) if not Game.state.is_empty() else "morning"
	var ambient: float = {"morning": 0.7, "day": 0.68, "evening": 0.56, "night": 0.46}.get(phase, 0.66)
	if photo:
		ambient = 0.8
	m.set_shader_parameter("ambient", ambient)
	r.material = m
	return r


static func _lamp_light() -> Control:
	var g := Gradient.new()
	g.set_color(0, Color(1, 0.9, 0.67, 0.14))
	g.set_color(1, Color(1, 0.9, 0.67, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.22)
	gt.fill_to = Vector2(1.0, 0.22)
	var tr := TextureRect.new()
	tr.texture = gt
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.position = Vector2(640, 300)
	tr.size = Vector2(760, 600)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


static func _key(v: String, part: String) -> String:
	return ("inbox.%s" % part) if v == "inbox" else ("module.%s.%s" % [v, part])


## Красные отметки наружки поверх карты на столе.
class SogMarks extends Control:
	var count := 0
	func _init(n: int, sz: Vector2) -> void:
		count = n
		size = sz
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var pts := [Vector2(0.6, 0.3), Vector2(0.42, 0.57), Vector2(0.72, 0.62), Vector2(0.3, 0.35), Vector2(0.8, 0.42)]
		for i in count:
			var p: Vector2 = pts[i] * size
			draw_line(p - Vector2(9, 9), p + Vector2(9, 9), Color("#c0281c"), 4)
			draw_line(p + Vector2(9, -9), p + Vector2(-9, 9), Color("#c0281c"), 4)


## Сигнальная лампочка/стикер повышенного риска на предмете стола (уровень 1 — охра, 2 — красный).
class RiskLamp extends Control:
	var tier := 0
	func _init(t: int, pos: Vector2) -> void:
		tier = t
		position = pos
		size = Vector2(20, 20)
		z_index = 1
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var c := Style.THREAD_RED if tier >= 2 else Style.OCHRE
		draw_circle(Vector2(10, 10), 9, Color(c, 0.3))
		draw_circle(Vector2(10, 10), 5.5, c)
		draw_arc(Vector2(10, 10), 6.0, 0, TAU, 16, Color(Style.PAPER_LIGHT, 0.7), 1.2)


## Приколотые карточки досье на пробковой доске (по числу установленных целей).
class CorkCards extends Control:
	var count := 0
	func _init(n: int, sz: Vector2) -> void:
		count = n
		size = sz
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		# Места карточек заданы для доски шириной 680; на узкой доске — ужатые и пропорциональные.
		var sx := size.x / 680.0
		var cw := clampf(90.0 * sx * 1.5, 56.0, 90.0)
		var ch := cw * 0.69
		var slots := [Vector2(70, 60), Vector2(250, 40), Vector2(440, 70), Vector2(150, 150), Vector2(360, 160), Vector2(530, 140)]
		var shown: Array = slots.slice(0, count).map(func(p: Vector2) -> Vector2: return Vector2(minf(p.x * sx + 10.0, size.x - cw - 14.0), p.y))
		for i in range(1, shown.size()):
			draw_line(shown[i - 1] + Vector2(cw / 2, 10), shown[i] + Vector2(cw / 2, 10), Style.THREAD_RED, 2)
		for p in shown:
			draw_rect(Rect2(p, Vector2(cw, ch)), Style.PAPER_LIGHT)
			for k in 3:
				draw_line(p + Vector2(8, ch * 0.35 + k * ch * 0.19), p + Vector2(cw - 12 - k * 9, ch * 0.35 + k * ch * 0.19), Color("#8a8578"), 1)
			draw_circle(p + Vector2(cw / 2, 8), 5, Style.THREAD_RED)



## Гранёный стакан с чаем в мельхиоровом подстаканнике.
class TeaGlass extends Control:
	func _init(r: Rect2) -> void:
		name = "tea-glass"
		position = r.position
		size = r.size
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var w := size.x - 16
		var h := size.y
		# Тень на столе.
		draw_circle(Vector2(w / 2 + 4, h - 4), w * 0.55, Color(0, 0, 0, 0.25))
		# Стекло и чай.
		var glass := Rect2(6, 4, w - 12, h * 0.55)
		draw_rect(glass, Color(0.85, 0.9, 0.92, 0.25))
		draw_rect(Rect2(glass.position + Vector2(2, glass.size.y * 0.18), glass.size - Vector2(4, glass.size.y * 0.18)), Color("#7a3b12"))
		for i in 4:
			var x := glass.position.x + 4 + i * (glass.size.x - 8) / 3.0
			draw_line(Vector2(x, glass.position.y), Vector2(x, glass.end.y), Color(1, 1, 1, 0.18), 1)
		# Подстаканник: корпус с узором и ручка.
		var holder := Rect2(2, h * 0.5, w - 4, h * 0.46)
		draw_rect(holder, Color("#a8a59a"))
		draw_rect(Rect2(holder.position, Vector2(holder.size.x, 4)), Color("#d6d3c6"))
		for i in 5:
			var cx := holder.position.x + 6 + i * (holder.size.x - 12) / 4.0
			draw_circle(Vector2(cx, holder.position.y + holder.size.y * 0.5), 3, Color("#7d7a70"))
		draw_rect(Rect2(holder.position.x - 2, holder.end.y - 5, holder.size.x + 4, 5), Color("#8f8c81"))
		draw_arc(Vector2(w + 2, h * 0.68), h * 0.15, -PI / 2, PI / 2, 12, Color("#a8a59a"), 4)
		# Ложечка.
		draw_line(Vector2(w * 0.62, -6), Vector2(w * 0.55, h * 0.4), Color("#c9c6b9"), 2)
