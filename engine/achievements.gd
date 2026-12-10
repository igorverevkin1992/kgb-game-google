class_name Achievements
## Достижения (Steam): какие события движка их открывают. Описание — content/achievements/*.json:
##   {id: "ACH_…", title, description, event: тип события, match: {поле: значение}}.
## Чистая функция: по списку событий одного действия — id открытых достижений.

## События движка, на которые можно повесить достижение (проверяет валидатор).
const EVENTS := ["target_unlocked", "target_recruited", "target_lost", "op_resolved", "act_completed",
	"directive_verified", "promise_kept", "analysis_approved", "meeting_ended", "lie_uncovered",
	"game_over", "request_answered", "ctr_filed", "clue_found", "agent_broke",
	"decision_made", "contact_established", "operative_report",
	"package_received", "package_checked", "package_accepted", "package_rejected",
	"list_arrested", "list_game", "list_cascade", "list_fake_revealed", "list_window_closed", "quota_contested",
	"polygraph_scheduled", "polygraph_result", "polygraph_rehearsed", "flag_set"]


static func unlocked_by(content: Dictionary, events: Array) -> Array:
	var out: Array = []
	for a in content.get("achievements", []):
		if out.has(a.id):
			continue
		for e in events:
			if e.type == a.event and _matches(e, a.match):
				out.append(a.id)
				break
	return out


static func _matches(e: Dictionary, m: Dictionary) -> bool:
	for k in m:
		if not e.has(k) or str(e[k]) != str(m[k]):
			return false
	return true


## Все достижения, заработанные в этой кампании, — по журналу событий состояния (state.log).
## Нужны при запуске и загрузке: если Steam был не запущен или игрок вернулся к старому
## сохранению, пропущенные достижения открываются заново (повторное открытие безопасно).
static func from_log(content: Dictionary, s: Dictionary) -> Array:
	return unlocked_by(content, s.get("log", []).map(func(x): return x.get("event", {})))
