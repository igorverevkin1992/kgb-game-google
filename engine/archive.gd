class_name Archive
## «Архив эпохи: 1985»: какие записи уже открыты (по событиям в журнале кампании).

const SECTIONS := ["history", "technique", "law", "fiction", "epilogue"]
## campaign_complete — любая из четырёх концовок кампании (для листов эпилога, общих для всех).
const ENDINGS := ["persona_non_grata", "recalled", "mole_arrested", "campaign_complete",
	"clean_triumph", "pyrrhic_victory", "shadow_exchange", "double_bottom", "demo_complete"]


## Условие открытия: пусто — сразу; событие движка; «ending:<концовка>»; «flag:<флаг>»;
## несколько условий через «+» должны выполняться все (лист хроники о судьбе агента в финале).
static func is_open(s: Dictionary, entry: Dictionary) -> bool:
	var u: String = entry.get("unlock", "")
	if u == "":
		return true
	if u.contains("+"):
		for part in u.split("+"):
			if not is_open(s, {"unlock": part}):
				return false
		return true
	if u.begins_with("flag:"):
		return s.flags.has(u.trim_prefix("flag:"))
	if u.begins_with("ending:"):
		var want := u.trim_prefix("ending:")
		return s.ending == want or (want == "campaign_complete" and Endings.is_final(s.ending))
	return _event_types(s).has(u)


## Виды событий журнала (тип → true): кэш на один журнал, пока он не вырос. Архив проверяет
## десятки листов, а журнал к пятой фазе — больше тысячи записей.
static var _log_src = null
static var _log_n := -1
static var _log_types := {}


static func _event_types(s: Dictionary) -> Dictionary:
	var events: Array = s.log
	if not is_same(events, _log_src) or events.size() != _log_n:
		_log_src = events
		_log_n = events.size()
		_log_types = {}
		for x in events:
			_log_types[x.event.type] = true
	return _log_types


## Страницы документального эпилога для этой концовки (по порядку в файле).
static func epilogue(s: Dictionary, content: Dictionary) -> Array:
	return content.get("archive", []).filter(func(a): return a.section == "epilogue" and is_open(s, a))


static func entry_by_id(content: Dictionary, id: String) -> Dictionary:
	for a in content.get("archive", []):
		if a.id == id:
			return a
	return {}
