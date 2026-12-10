class_name Style
## Палитра «Контейнера» (GDD, Блок 5), шрифты и фабрики элементов интерфейса.
## Масштаб текста из настроек (100–130 %) применяется ко всем «текстовым» размерам через fs().

const VENEER_DARK := Color("#17110c")
const VENEER := Color("#3a2a1d")
const VENEER_LIGHT := Color("#523b28")
const WALL := Color("#2c3027")
const WALL_DARK := Color("#1c1f19")
const OLIVE := Color("#4f5640")
const OLIVE_DARK := Color("#343a2b")
const OCHRE := Color("#b8955a")
const OCHRE_DARK := Color("#8a6a3b")
const PAPER := Color("#d9d4c5")
const PAPER_LIGHT := Color("#e6e1d3")
const INK := Color("#2a2620")
const NEWSPRINT := Color("#eee7d6")
const STAMP_RED := Color("#8e2b22")
const THREAD_RED := Color("#b3271c")
const US_BLUE := Color("#2f5f9e")
const DIM := Color(1, 1, 1, 0.65)

## Масштаб текста (1.0 / 1.15 / 1.3), задаётся из настроек.
static var text_scale := 1.0
static var _fonts := {}


static func _font(family: String) -> Font:
	if _fonts.has(family):
		return _fonts[family]
	var files := {
		"mono": ["pt-mono-cyrillic-400-normal", "pt-mono-latin-400-normal"],
		"serif": ["pt-serif-cyrillic-400-normal", "pt-serif-latin-400-normal"],
		"serif_bold": ["pt-serif-cyrillic-700-normal", "pt-serif-latin-700-normal"],
		"serif_italic": ["pt-serif-cyrillic-400-italic", "pt-serif-latin-400-italic"],
		"form": ["pt-sans-narrow-cyrillic-400-normal", "pt-sans-narrow-latin-400-normal"],
		"form_bold": ["pt-sans-narrow-cyrillic-700-normal", "pt-sans-narrow-latin-700-normal"],
	}
	var pair: Array = files[family]
	# В кириллическом файле нет цифр и знаков — их берём из латинского (fallback).
	var main: FontFile = load("res://assets/fonts/%s.woff2" % pair[0]).duplicate()
	main.fallbacks = [load("res://assets/fonts/%s.woff2" % pair[1])]
	_fonts[family] = main
	return main


## Машинопись «Ятрань» — советские документы.
static func mono() -> Font:
	return _font("mono")


## Американская пресса.
static func serif(bold := false, italic := false) -> Font:
	return _font("serif_bold" if bold else ("serif_italic" if italic else "serif"))


## ГОСТ-бланки, ярлыки, таблички.
static func form(bold := false) -> Font:
	return _font("form_bold" if bold else "form")


## Размер шрифта с учётом настройки «Размер текста».
## Самый мелкий текст в сцене 1600×900: на ноутбуке 1366×768 он ужмётся примерно до 12 пикселей —
## мельче читать трудно (аудит, декабрь 2026).
const MIN_SIZE := 14


static func fs(size: int) -> int:
	return int(round(maxi(size, MIN_SIZE) * text_scale))


static func label(text: String, font: Font = null, size := 16, color := PAPER, scalable := true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font if font != null else form())
	l.add_theme_font_size_override("font_size", fs(size) if scalable else maxi(size, 13))
	l.add_theme_color_override("font_color", readable(color))
	return l


## Текст не бледнее MIN_ALPHA: приглушённые подписи и закрытые пункты остаются заметно тусклее
## обычных, но читаются (аудит, декабрь 2026). Полностью прозрачный текст (a = 0) не трогаем.
const MIN_ALPHA := 0.62


static func readable(c: Color) -> Color:
	return Color(c, MIN_ALPHA) if c.a > 0.0 and c.a < MIN_ALPHA else c


## Текст с переносом по ширине.
static func para(text: String, width: float, font: Font = null, size := 16, color := PAPER) -> Label:
	var l := label(text, font, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = width
	return l


static func box(bg: Color, border := Color(0, 0, 0, 0), border_w := 0, radius := 0, pad := 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	return sb


static func panel(bg: Color, pad := 16, border := Color(0, 0, 0, 0), border_w := 0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(bg, border, border_w, 0, pad))
	return p


## Кнопка в стиле стола: рамка, моноширинный шрифт.
static func button(text: String, name := "", fg := PAPER, bg := Color(0, 0, 0, 0.25), border := Color(PAPER, 0.55), size := 14) -> Button:
	var b := Button.new()
	b.text = text
	if name != "":
		b.name = name
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", mono())
	b.add_theme_font_size_override("font_size", fs(size))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(state, fg)
	b.add_theme_color_override("font_disabled_color", Color(fg, 0.55))
	b.add_theme_stylebox_override("normal", box(bg, border, 1, 0, 8))
	var hover_bg := Color(fg, 0.14) if bg.a <= 0.01 else Color(bg.lightened(0.15), maxf(bg.a, 0.35))
	b.add_theme_stylebox_override("hover", box(hover_bg, border, 1, 0, 8))
	b.add_theme_stylebox_override("pressed", box(Color(fg, 0.25), border, 1, 0, 8))
	b.add_theme_stylebox_override("disabled", box(Color(bg, bg.a * 0.4), Color(border, 0.3), 1, 0, 8))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	return b


## Тёмная кнопка на светлой бумаге.
static func paper_button(text: String, name := "") -> Button:
	return button(text, name, INK, Color(0, 0, 0, 0), INK)


static var _tex_cache := {}


## Картинка из assets с кэшем: фото сжаты (WebP внутри пакета), и без кэша каждая перестройка
## экрана распаковывала бы их заново.
static func tex(path: String) -> Texture2D:
	if not _tex_cache.has(path):
		_tex_cache[path] = load(path)
	return _tex_cache[path]


## Где предмет на фотокадре стола (координаты сцены 1600×900): вместо SVG — вырезка из фото.
const PHOTO_CROPS := {
	"map": Rect2(45, 350, 535, 440), "corkboard": Rect2(750, 24, 312, 262), "corkboard_mini": Rect2(750, 24, 312, 262),
	"fialka": Rect2(636, 325, 268, 285), "ledger": Rect2(950, 560, 235, 285), "recorder": Rect2(1238, 606, 302, 244),
	"console": Rect2(1115, 32, 240, 246), "inbox": Rect2(628, 692, 256, 172), "inbox_full": Rect2(628, 692, 256, 172),
	"archive": Rect2(42, 168, 300, 124), "safe": Rect2(1398, 42, 172, 228), "safe_mini": Rect2(1398, 42, 172, 228),
}


## false — без фотокадров (образец раскладки для новой генерации рендерится из SVG).
static var use_photo := true


## Дневной фотокадр стола или null.
static func desk_photo() -> Texture2D:
	if not use_photo:
		return null
	for ext in ["webp", "png", "jpg"]:
		var path := "res://assets/art/desk_photo.%s" % ext
		if ResourceLoader.exists(path):
			return tex(path)
	return null


## Фото кандидата на документы (assets/art/portrait_<target_id>.webp) в белой рамке отпечатка,
## чуть повёрнуто, со скрепкой. Нет файла — null (место под фото не занимаем).
static func portrait(target_id: String, w: float, tilt := -2.0) -> Control:
	var path := "res://assets/art/portrait_%s.webp" % target_id
	if not ResourceLoader.exists(path):
		return null
	var h := w * 4.0 / 3.0
	var holder := Control.new()
	holder.name = "portrait-" + target_id
	holder.custom_minimum_size = Vector2(w + 10, h + 12)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var print_card := Panel.new()
	var sb := box(Color("#f3efe4"), Color(0, 0, 0, 0), 0, 0, 0)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 5
	sb.shadow_offset = Vector2(2, 3)
	print_card.add_theme_stylebox_override("panel", sb)
	print_card.position = Vector2(2, 4)
	print_card.size = Vector2(w + 6, h + 6)
	print_card.pivot_offset = print_card.size / 2
	print_card.rotation_degrees = tilt
	print_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var photo := TextureRect.new()
	photo.texture = tex(path)
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	photo.position = Vector2(3, 3)
	photo.size = Vector2(w, h)
	photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	print_card.add_child(photo)
	holder.add_child(print_card)
	# Скрепка сверху.
	var clip := ColorRect.new()
	clip.color = Color("#9aa0a3")
	clip.position = Vector2(w * 0.62, 0)
	clip.size = Vector2(6, 22)
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(clip)
	return holder


static var _crop_textures := {}


static func texture(name: String) -> Texture2D:
	if PHOTO_CROPS.has(name):
		var photo := desk_photo()
		if photo != null:
			var cached: AtlasTexture = _crop_textures.get(name)
			if cached != null and cached.atlas == photo:
				return cached
			var at := AtlasTexture.new()
			at.atlas = photo
			var k := photo.get_width() / 1600.0
			var r: Rect2 = PHOTO_CROPS[name]
			at.region = Rect2(r.position * k, r.size * k)
			_crop_textures[name] = at
			return at
	return load("res://assets/art/%s.svg" % name)


## Текстура, вписанная в прямоугольник с сохранением пропорций.
static func art(name: String, rect: Rect2) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = texture(name)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.position = rect.position
	tr.size = rect.size
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


## Фотофактура (assets/textures, CC0), перекрашенная умножением на tint и заполняющая прямоугольник.
static func surface(name: String, r: Rect2, tint: Color) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = tex("res://assets/textures/%s.jpg" % name)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.position = r.position
	tr.size = r.size
	tr.clip_contents = true
	tr.modulate = tint
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


static var _materials := {}


## Общий материал по имени шейдера ui/<name>.gdshader (paper, shadow, light).
static func material(name: String) -> ShaderMaterial:
	if not _materials.has(name):
		var m := ShaderMaterial.new()
		m.shader = load("res://ui/%s.gdshader" % name)
		_materials[name] = m
	return _materials[name]


## Лист бумаги: фактура волокон поверх цвета подложки (только сам лист, не текст на нём).
## kind — фотофактура: "form" (машинописный бланк), "news" (газетная бумага), "notebook" (блокнот,
## письмо); нет файла assets/textures/paper_<kind>.webp — только шумовая фактура.
static func paper(c: CanvasItem, kind := "") -> CanvasItem:
	var key := "paper_" + kind
	if not _materials.has(key):
		var m: ShaderMaterial = material("paper").duplicate()
		var path := "res://assets/textures/paper_%s.webp" % kind
		if kind != "" and ResourceLoader.exists(path):
			m.set_shader_parameter("photo", tex(path))
			m.set_shader_parameter("photo_amount", 1.0)
		_materials[key] = m
	c.material = _materials[key]
	return c


## Мягкая тень под рисунком предмета: силуэт его текстуры, сдвинутый и размытый.
static func shadow_for(tex: Texture2D, box: Vector2, offset := Vector2(8, 12), spread := 18.0, opacity := 0.55) -> TextureRect:
	var sh := TextureRect.new()
	sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if tex == null:
		return sh
	var ts := tex.get_size()
	if ts.x <= 0.0 or ts.y <= 0.0:
		return sh
	var k := minf(box.x / ts.x, box.y / ts.y)
	var drawn := ts * k
	sh.texture = tex
	sh.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sh.stretch_mode = TextureRect.STRETCH_SCALE
	sh.size = drawn + Vector2(spread, spread) * 2
	sh.position = (box - drawn) / 2 - Vector2(spread, spread) + offset
	var key := "shadow_%d_%d_%.2f_%.2f" % [roundi(sh.size.x), roundi(sh.size.y), spread, opacity]
	if not _materials.has(key):
		var m: ShaderMaterial = material("shadow").duplicate()
		m.set_shader_parameter("inset", Vector2(spread, spread) / sh.size)
		m.set_shader_parameter("blur", Vector2(2.2, 2.2) / sh.size)
		m.set_shader_parameter("opacity", opacity)
		_materials[key] = m
	sh.material = _materials[key]
	return sh


static func rect(color: Color, r: Rect2) -> ColorRect:
	var c := ColorRect.new()
	c.color = color
	c.position = r.position
	c.size = r.size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static var _gradients := {}


static func clear_caches() -> void:
	_fonts.clear()
	_tex_cache.clear()
	_crop_textures.clear()
	_materials.clear()
	_gradients.clear()


## Вертикальный градиент на весь прямоугольник.
static func gradient(top: Color, bottom: Color, r: Rect2) -> TextureRect:
	var key := "%s_%s" % [top.to_html(true), bottom.to_html(true)]
	if not _gradients.has(key):
		var g := Gradient.new()
		g.set_color(0, top)
		g.set_color(1, bottom)
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill_from = Vector2(0, 0)
		gt.fill_to = Vector2(0, 1)
		gt.width = 4
		gt.height = 256
		_gradients[key] = gt
	var tr := TextureRect.new()
	tr.texture = _gradients[key]
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.position = r.position
	tr.size = r.size
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


static func vbox(sep := 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func hbox(sep := 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


## Ряд кнопок с переносом: при крупном тексте (до 130 %) не раздвигает колонку, а уходит на
## следующую строку.
static func flow(sep := 8) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", sep)
	f.add_theme_constant_override("v_separation", sep)
	return f


## Штамп: текст в рамке, повёрнутый на угол.
static func stamp(text: String, color := STAMP_RED, size := 14, angle := -4.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(Color(0, 0, 0, 0), color, 2, 0, 5))
	p.add_child(label(text.to_upper(), form(true), size, color))
	p.rotation_degrees = angle
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


## Горизонтальная линия для контейнеров.
static func hline(color: Color, thickness := 1) -> ColorRect:
	var c := ColorRect.new()
	c.color = color
	c.custom_minimum_size = Vector2(0, thickness)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## Общая тема экрана: заметная полоса прокрутки (тёмная дорожка, светлый ползунок), чтобы
## было видно, что панель листается и ниже есть ещё.
static func scroll_theme() -> Theme:
	var th := Theme.new()
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0, 0, 0, 0.28)
	track.set_corner_radius_all(5)
	track.content_margin_left = 3
	track.content_margin_right = 3
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color("#b9a77f")
	grab.set_corner_radius_all(5)
	grab.border_color = Color(0, 0, 0, 0.45)
	grab.set_border_width_all(1)
	grab.content_margin_left = 5
	grab.content_margin_right = 5
	grab.content_margin_top = 5
	grab.content_margin_bottom = 5
	var hot := grab.duplicate()
	hot.bg_color = Color("#e2cf9f")
	for cls in ["VScrollBar", "HScrollBar"]:
		th.set_stylebox("scroll", cls, track)
		th.set_stylebox("scroll_focus", cls, track)
		th.set_stylebox("grabber", cls, grab)
		th.set_stylebox("grabber_highlight", cls, hot)
		th.set_stylebox("grabber_pressed", cls, hot)
	return th
