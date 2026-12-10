class_name T
## Строки интерфейса из i18n/ru.json (сейчас только русская версия; en.json заморожен).
## T.t("calendar.week", {"week": 2}) → «Неделя 2».

static var _dict := {}
static var _en := {}
static var lang := "ru"
## Режим правки текстов: что откуда показано на экране (нормализованный текст → источник).
static var track := false
static var seen := {}
## Ключи, которых нет в ru.json (игрок увидел бы имя ключа): сценарии интерфейса считают это провалом.
static var missing := {}


static func _load() -> void:
	if _dict.is_empty():
		var r := Util.read_json("res://i18n/ru.json")
		_dict = r.data if r.ok else {}
	if lang == "en" and _en.is_empty():
		var e := Util.read_json("res://i18n/en.json")
		_en = e.data if e.ok else {}


static func _record(norm_text: String, src: String) -> void:
	var arr: Array = seen.get(norm_text, [])
	if not arr.has(src):
		arr.append(src)
	seen[norm_text] = arr


static func t(key: String, params := {}) -> String:
	_load()
	var tpl: String = (_en.get(key, "") if lang == "en" else "")
	if tpl == "":
		if not _dict.has(key) and not missing.has(key):
			missing[key] = true
			push_warning("[перевод] нет строки «%s» в i18n/ru.json" % key)
		tpl = _dict.get(key, key)
	for k in params:
		tpl = tpl.replace("{%s}" % k, str(params[k]))
	if track:
		_record(AuthorMode.norm(tpl), "i18n:" + key)
	return tpl


## Неразрывные пробелы в суммах: «11 400 долларов» не переносится по частям — так же, как суммы
## из Fmt.usd. Авторы пишут обычный пробел, замена — при выводе.
static var _sum_re: RegEx


static func nbsp(s: String) -> String:
	if not s.contains(" "):
		return s
	if _sum_re == null:
		_sum_re = RegEx.create_from_string("(\\d) (?=\\d{3}(?!\\d)|доллар)")
	return _sum_re.sub(s, "$1\u00a0", true)


## Есть ли такая строка интерфейса.
static func has(key: String) -> bool:
	_load()
	return _dict.has(key)


## Строка интерфейса без подстановок и её правка (режим правки текстов).
static func raw(key: String) -> String:
	_load()
	return String(_dict.get(key, ""))


static func set_raw(key: String, text: String) -> void:
	_load()
	_dict[key] = text


static func keys() -> Array:
	_load()
	return _dict.keys()


## Двуязычный текст из контента на текущем языке.
static func loc(text: Variant) -> String:
	if typeof(text) != TYPE_DICTIONARY:
		return str(text)
	if lang == "en" and String(text.get("en", "")) != "":
		return text.en
	var out: String = nbsp(text.get("ru", ""))
	if track and text.has("_src"):
		_record(AuthorMode.norm(out), text._src)
	return out
