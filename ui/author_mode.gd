class_name AuthorMode
## Режим правки текстов: пока автор играет, Ctrl+щелчок по любому тексту открывает его правку.
## Каждый русский текст контента помечается источником «<id элемента>|<путь поля>», строки
## интерфейса — «i18n:<ключ>». Правки и заметки хранятся в user://author/edits.json и
## применяются при каждом запуске; tools/apply-edits.py переносит их в content/ и i18n/ru.json.

const DIR := "user://author"
const FILE := "user://author/edits.json"
## Поле id у элементов разделов контента.
const ID_FIELD := {"targets": "target_id", "clues": "clue_id", "cables": "cable_id", "ops": "op_id",
	"polygraph": "exam_id", "requests": "request_id", "dialogs": "dialog_id", "achievements": "id",
	"archive": "id", "operatives": "operative_id", "decisions": "decision_id", "list": "card_id",
	"evidence": "item_id", "tasks": "task_id", "tutorial": "step_id", "help": "view"}
const SINGLES := ["campaign", "balance", "map", "cues"]

## {src: {text, orig, note}} — правки и заметки автора.
static var edits := {}
## src → словарь {ru: …} в контенте (для правки на лету).
static var nodes := {}
static var _annotated := false


static func load_edits() -> void:
	var r := Util.read_json(FILE)
	edits = r.data if r.ok and typeof(r.data) == TYPE_DICTIONARY else {}


static func save_edits() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(edits, "  "))


## Пометить тексты контента источником и применить сохранённые правки.
static func prepare(content: Dictionary) -> void:
	if not _annotated:
		for key in ID_FIELD:
			for item in content.get(key, []):
				_walk(item, String(item.get(ID_FIELD[key], key)), "")
		for key in SINGLES:
			if content.has(key):
				_walk(content[key], key, "")
		_annotated = true
	for src in edits:
		var e: Dictionary = edits[src]
		if String(e.get("text", "")) != "":
			apply(src, e.text)


static func _walk(v: Variant, id: String, path: String) -> void:
	if typeof(v) == TYPE_DICTIONARY:
		if v.has("ru") and typeof(v.ru) == TYPE_STRING:
			var src := "%s|%s" % [id, path]
			v["_src"] = src
			nodes[src] = v
			return
		for k in v:
			if k != "_src":
				_walk(v[k], id, ("%s.%s" % [path, k]) if path != "" else String(k))
	elif typeof(v) == TYPE_ARRAY:
		for i in v.size():
			_walk(v[i], id, "%s[%d]" % [path, i])


## Текущий текст по источнику.
static func current(src: String) -> String:
	if src.begins_with("i18n:"):
		return T.raw(src.trim_prefix("i18n:"))
	return String(nodes.get(src, {}).get("ru", ""))


## Исходный текст (до правок этой сессии и прошлых) — для переноса в репозиторий.
static func original(src: String) -> String:
	return String(edits[src].orig) if edits.has(src) and edits[src].has("orig") else current(src)


static func apply(src: String, text: String) -> void:
	if src.begins_with("i18n:"):
		T.set_raw(src.trim_prefix("i18n:"), text)
	elif nodes.has(src):
		nodes[src].ru = text


## Сохранить правку (text == "" — только заметка) и сразу показать её в игре.
static func save(src: String, text: String, note: String) -> void:
	var e: Dictionary = edits.get(src, {"orig": current(src)})
	if text != "" and text != e.orig:
		e.text = text
	else:
		e.erase("text")
	if note.strip_edges() != "":
		e.note = note.strip_edges()
	else:
		e.erase("note")
	if e.has("text") or e.has("note"):
		edits[src] = e
	else:
		edits.erase(src)
	apply(src, String(e.get("text", e.orig)))
	save_edits()


static func revert(src: String) -> void:
	if edits.has(src):
		apply(src, String(edits[src].orig))
		edits.erase(src)
		save_edits()


## Плейсхолдеры {x} исходной строки интерфейса должны остаться в правке.
static func missing_placeholders(src: String, text: String) -> Array:
	var re := RegEx.create_from_string("\\{[a-z_]+\\}")
	return re.search_all(original(src)).map(func(m): return m.get_string()).filter(func(p): return not text.contains(p))


## Фрагменты-сведения документа должны остаться в тексте дословно — иначе улику не снять.
static func missing_chunks(src: String, text: String, content: Dictionary) -> Array:
	if not src.ends_with("|body"):
		return []
	var id := src.get_slice("|", 0)
	var out: Array = []
	for c in content.get("clues", []):
		if c.source.channel == "document" and c.source.from == id and c.has("chunk") and not text.contains(c.chunk):
			out.append(c.chunk)
	return out


const FIELDS := {"body": "текст", "subject": "тема", "sender": "отправитель", "title": "название", "text": "текст",
	"setting": "обстановка", "line": "реплика", "reply": "ответ", "prompt": "вопрос", "label": "вариант",
	"outcome": "итог", "name": "имя", "role": "должность", "note": "пометка", "intro": "вводная", "outro": "итог фазы",
	"offer": "предложение", "person": "собеседник", "description": "описание", "source": "откуда"}


## Человеческое название источника: что это за текст.
static func describe(src: String) -> String:
	if src.begins_with("i18n:"):
		return "Строка интерфейса «%s»" % src.trim_prefix("i18n:")
	var id := src.get_slice("|", 0)
	var field := src.get_slice("|", 1)
	var kinds := {"cable_": "Документ", "dlg_": "Беседа", "dec_": "Решение", "clue_": "Сведения", "tar_": "Досье",
		"op_": "Выход в город", "arc_": "Архив", "task_": "Задание Центра", "ev_": "Вещдок", "tut_": "Обучение",
		"card_": "Дело «Списка»", "req_": "Запрос в Центр", "exam_": "Полиграф", "ACH_": "Достижение"}
	var kind := "Контент"
	for p in kinds:
		if id.begins_with(p):
			kind = kinds[p]
	var parts: Array = []
	for w in field.split("."):
		var base := w.get_slice("[", 0)
		parts.append(FIELDS.get(base, base) + (("[" + w.get_slice("[", 1)) if w.contains("[") else ""))
	return "%s %s · поле «%s»" % [kind, id, ".".join(parts)]


# ——— Поиск текста по щелчку ———

## Нормализация для сравнения: строчные буквы, пробелы схлопнуты.
static func norm(s: String) -> String:
	var re := RegEx.create_from_string("\\s+")
	return re.sub(s.to_lower().replace("\u00a0", " "), " ", true).strip_edges()


## Источники, чей текст показан в этом элементе (лучшие — первыми, не больше шести).
static func find(shown: String) -> Array:
	var n := norm(shown)
	if n.length() < 2:
		return []
	var exact: Array = []
	var near: Array = []
	for text in T.seen:
		if text == n:
			exact.append(T.seen[text])
		elif n.length() >= 8 and text.length() >= 8 and (text.contains(n) or n.contains(text)):
			near.append([absi(text.length() - n.length()), T.seen[text]])
	if not exact.is_empty():
		return exact.slice(0, 6)
	near.sort_custom(func(a, b): return a[0] < b[0])
	var out: Array = []
	for x in near:
		if not out.has(x[1]):
			out.append(x[1])
	return out.slice(0, 6)


## Текст элемента интерфейса под курсором (самый маленький с текстом).
static func text_at(root: Node, pos: Vector2) -> String:
	var best := ""
	var best_area := INF
	for n in root.find_children("*", "Control", true, false):
		var c := n as Control
		if c == null or not c.is_visible_in_tree() or not c.get_global_rect().has_point(pos):
			continue
		var t := ""
		if c is RichTextLabel:
			t = (c as RichTextLabel).get_parsed_text()
		elif c is Label:
			t = (c as Label).text
		elif c is Button:
			t = (c as Button).text
		var area := c.size.x * c.size.y
		if t.strip_edges() != "" and area < best_area:
			best = t
			best_area = area
	return best
