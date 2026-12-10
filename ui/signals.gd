class_name Signals
## Диегетические сигналы: как шкалы риска видны на столе без цифр (GDD, Блок 3:
## «число отметок SOG на карте, тон резолюций Центра, банковские уведомления»).


## Сколько красных отметок наружки видно на карте: каждые 20 % шкалы — одна отметка.
static func sog_marks(sog_heat: int) -> int:
	return mini(5, sog_heat / 20)


## Уровень диегетической тревоги по шкале: 0 — спокойно, 1 — заметно (от 50%), 2 — опасно (от 75%).
static func risk_tier(value: int) -> int:
	if value >= 75:
		return 2
	if value >= 50:
		return 1
	return 0


static func pressure_tier(s: Dictionary) -> int:
	return risk_tier(int(s.get("risks", {}).get("moscow_pressure", 0)))


static func treasury_tier(s: Dictionary) -> int:
	return risk_tier(int(s.get("risks", {}).get("treasury", 0)))


static func mole_tier(s: Dictionary) -> int:
	return risk_tier(int(s.get("risks", {}).get("mole_hunt", 0)))
