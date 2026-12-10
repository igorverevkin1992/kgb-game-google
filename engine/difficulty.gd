class_name Difficulty
## Уровни сложности: «Новобранец», «Оперативник», «Резидент».
## Уровень выбирают при новой игре, он хранится в состоянии (`state.difficulty`).
## В `balance.json → difficulty.levels` у каждого уровня — поправки к базовым числам баланса
## (те же ключи, что в balance.json; значения заменяют базовые). Пустые поправки — базовый баланс.
## `of(content, state)` возвращает контент с балансом уровня: им пользуются движок (dispatch) и
## интерфейс (Game.content), поэтому предпросмотры показывают те же числа, что применит движок.

const DEFAULT := "operative"
const LEVELS := ["recruit", "operative", "resident"]

static var _cache := {}


## Уровень состояния (старые сохранения — уровень по умолчанию).
static func level_of(s) -> String:
	if s is Dictionary:
		return String(s.get("difficulty", DEFAULT))
	return DEFAULT


## Контент с балансом уровня. Повторный вызов на уже собранном контенте ничего не копирует.
static func of(content: Dictionary, s) -> Dictionary:
	return for_level(content, level_of(s))


static func for_level(content: Dictionary, level: String) -> Dictionary:
	if content.is_empty():
		return content
	if content.get("_difficulty", "") == level:
		return content
	var base := _base(content)
	var patch: Dictionary = base.balance.get("difficulty", {}).get("levels", {}).get(level, {})
	if patch.is_empty():
		return base
	var key := level
	var hit: Array = _cache.get(key, [])
	if hit.size() == 3 and is_same(hit[0], base) and is_same(hit[1], base.balance):
		return hit[2]
	var out := base.duplicate()
	out.balance = merge(base.balance, patch)
	out["_difficulty"] = level
	out["_base"] = base
	_cache[key] = [base, base.balance, out]
	return out


## Глубокое слияние: значения patch заменяют значения base (словари — по ключам).
static func merge(base: Dictionary, patch: Dictionary) -> Dictionary:
	var out := base.duplicate(true)
	for k in patch:
		if out.get(k) is Dictionary and patch[k] is Dictionary:
			out[k] = merge(out[k], patch[k])
		else:
			out[k] = patch[k]
	return out


## Поправки уровня, которых нет в базовом балансе или которые не того типа (для валидатора).
static func patch_errors(balance: Dictionary) -> Array:
	var out := []
	var lv: Dictionary = balance.get("difficulty", {}).get("levels", {})
	for level in lv:
		_check(balance, lv[level], level, "", out)
	for level in LEVELS:
		if not lv.has(level):
			out.append("нет уровня «%s»" % level)
	for level in lv:
		if not LEVELS.has(level):
			out.append("неизвестный уровень «%s» (возможны: %s)" % [level, ", ".join(LEVELS)])
	return out


static func _check(base: Dictionary, patch: Dictionary, level: String, path: String, out: Array) -> void:
	for k in patch:
		if path == "" and k == "difficulty":
			out.append("уровень «%s»: поправки не могут менять сами уровни" % level)
			continue
		var p: String = (path + "." + k) if path != "" else String(k)
		if not base.has(k):
			out.append("уровень «%s»: в балансе нет поля %s" % [level, p])
		elif base[k] is Dictionary:
			if patch[k] is Dictionary:
				_check(base[k], patch[k], level, p, out)
			else:
				out.append("уровень «%s»: %s — ожидался объект" % [level, p])
		elif typeof(base[k]) in [TYPE_INT, TYPE_FLOAT] and not typeof(patch[k]) in [TYPE_INT, TYPE_FLOAT]:
			out.append("уровень «%s»: %s — ожидалось число" % [level, p])


static func _base(content: Dictionary) -> Dictionary:
	return content.get("_base", content)
