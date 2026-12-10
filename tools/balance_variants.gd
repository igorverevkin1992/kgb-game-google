extends SceneTree
## Сравнение вариантов баланса: автоигрок проходит кампанию всеми стратегиями на каждом
## варианте (базовый баланс + поправки) и печатает таблицу: концовка, шкалы в конце, «провисание»
## поздней кампании (недели 40+ с Доверием ≥ 95 и средняя наружка). Контент не меняется.
## Запуск: tools/balance-variants.sh [начало названия варианта…]

## Поправки: путь «раздел.ключ» в balance.json или «act3.fund_usd» — перевод Центра фазе.
const VARIANTS := [
	["База", {}],
	["А · деньги 3-й фазы", {"act3.fund_usd": 65000}],
	["Б · напряжённый финал", {"sog_heat.quiet_week": -2, "centre_trust.report_embellished": 4, "centre_trust.report_truth": 0, "moscow_pressure.act_goal_reached": -15}],
	["В · мягче Рим", {"moscow_pressure.grace_weeks": 4, "moscow_pressure.per_week_without_goal": 3}],
	["Г · льготы 4–5 фаз", {"act4.grace_extra_weeks": 11, "act5.grace_extra_weeks": 5}],
	["Б′+Г (честный доклад +1)", {"sog_heat.quiet_week": -2, "centre_trust.report_embellished": 4, "moscow_pressure.act_goal_reached": -15, "act4.grace_extra_weeks": 11, "act5.grace_extra_weeks": 5}],
	["Б+Г", {"sog_heat.quiet_week": -2, "centre_trust.report_embellished": 4, "centre_trust.report_truth": 0, "moscow_pressure.act_goal_reached": -15, "act4.grace_extra_weeks": 11, "act5.grace_extra_weeks": 5}],
]

const LATE_WEEK := 40


func _init() -> void:
	var base := ContentLoader.game_content()
	var runs: Array = Autoplay.STRATEGIES + Autoplay.EXPLORERS.slice(0, 4)
	# tools/balance-variants.sh «Б+В» — только варианты, чьё название начинается так.
	var only: PackedStringArray = OS.get_cmdline_user_args()
	for v in VARIANTS:
		if not only.is_empty() and not Array(only).any(func(x): return String(v[0]).begins_with(x)):
			continue
		var c := _patched(base, v[1])
		print("━━ %s %s" % [v[0], JSON.stringify(v[1]) if not v[1].is_empty() else ""])
		print("   %-14s %-22s %5s %6s %6s %6s %6s %6s %8s %7s" % ["стратегия", "концовка", "фаза", "Дов.", "наруж", "крот", "след", "давл.", "Дов≥95", "наруж40+"])
		var endings := {}
		for st in runs:
			var r := Autoplay.run(c, st, Difficulty.DEFAULT)
			var s: Dictionary = r.state
			var late: Array = r.snapshots.filter(func(x): return x.week >= LATE_WEEK)
			var high := late.filter(func(x): return x.trust >= 95).size()
			var sog := 0.0
			for x in late:
				sog += x.risks.sog_heat
			sog = sog / late.size() if not late.is_empty() else 0.0
			endings[r.ending] = endings.get(r.ending, 0) + 1
			print("   %-14s %-22s %5d %6d %6d %6d %6d %6d %5d/%-2d %7.1f%s" % [st, str(r.ending), s.act, s.centre_trust, s.risks.sog_heat, s.risks.mole_hunt,
				s.risks.treasury, s.risks.moscow_pressure, high, late.size(), sog, ("  ! " + r.errors[0]) if not r.errors.is_empty() else ""])
		print("   итог: %s" % ", ".join(endings.keys().map(func(k): return "%s × %d" % [k, endings[k]])))
	quit()


func _patched(base: Dictionary, patch: Dictionary) -> Dictionary:
	if patch.is_empty():
		return base
	var c := base.duplicate()
	c.balance = base.balance.duplicate(true)
	c.campaign = base.campaign.duplicate(true)
	for path in patch:
		var parts: PackedStringArray = String(path).split(".")
		if parts[0].begins_with("act"):
			var n := int(parts[0].trim_prefix("act"))
			for a in c.campaign.acts:
				if int(a.act) == n:
					a[parts[1]] = patch[path]
			continue
		var d: Dictionary = c.balance
		for i in parts.size() - 1:
			d = d[parts[i]]
		d[parts[parts.size() - 1]] = patch[path]
	return c
