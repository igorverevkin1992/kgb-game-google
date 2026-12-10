class_name SteamBridge
extends Node
## Связь со Steam через GodotSteam: Windows-сборка собирается на шаблоне Godot со встроенным
## Steam (tools/get-godotsteam.sh). Если Steam в сборке нет (веб, редактор, тесты) или он не
## запущен — игра работает как обычно, без достижений и оверлея. Вызовы идут через call():
## код компилируется и без GodotSteam.
##
## Для проверки без своей страницы в Steam рядом с .exe лежит steam_appid.txt с 480
## (тестовое приложение Valve «Spacewar»).

## available — расширение загружено; connected — Steam запущен и инициализирован.
var available := false
var connected := false
var restarting := false
var status := "absent"   # absent | not_running | ready
var overlay_open := false
var _steam: Object = null


func _ready() -> void:
	if not Engine.has_singleton("Steam"):
		return
	_steam = Engine.get_singleton("Steam")
	available = true
	status = "not_running"
	# Релизная сборка для Steam, запущенная напрямую (.exe без Steam): Steam перезапускает игру
	# сам — иначе не будет ни достижений, ни оверлея. Пока App ID нет (0), проверку пропускаем.
	var app_id := release_app_id()
	if app_id > 0 and _steam.has_method("restartAppIfNecessary") and bool(_steam.call("restartAppIfNecessary", app_id)):
		restarting = true
		get_tree().quit()
		return
	var res = null
	if _steam.has_method("steamInitEx"):
		res = _steam.call("steamInitEx")
	elif _steam.has_method("steamInit"):
		res = _steam.call("steamInit")
	# steamInitEx → {status: 0 — успех, verbal}; старый steamInit → {status: 1 — успех}.
	if typeof(res) == TYPE_DICTIONARY:
		var code := int(res.get("status", -1))
		connected = code == 0 if _steam.has_method("steamInitEx") else code == 1
	elif typeof(res) == TYPE_BOOL:
		connected = res
	if not connected:
		push_warning("[Steam] не запущен или нет steam_appid.txt: %s" % str(res))
		return
	status = "ready"
	if _steam.has_signal("overlay_toggled"):
		_steam.connect("overlay_toggled", _on_overlay)


## App ID для перезапуска через Steam: только релизная сборка Steam (не VK Play — там своя
## «Эмуляция Steam»): полная игра или демоверсия (project.godot, раздел steam).
static func release_app_id() -> int:
	if not OS.has_feature("release") or OS.has_feature("vkplay"):
		return 0
	var key := "steam/demo_app_id" if OS.has_feature("demo") else "steam/full_app_id"
	return int(ProjectSettings.get_setting(key, 0))


func _process(_delta: float) -> void:
	if connected and _steam.has_method("run_callbacks"):
		_steam.call("run_callbacks")


func _on_overlay(active: bool, _user_initiated := false, _app_id := 0) -> void:
	overlay_open = active


## Открыть достижение (повторный вызов безопасен).
func unlock(id: String) -> void:
	if not connected:
		return
	if _steam.has_method("setAchievement"):
		_steam.call("setAchievement", id)
	if _steam.has_method("storeStats"):
		_steam.call("storeStats")


## Открыть несколько достижений одной записью статистики (сверка при запуске и загрузке).
func unlock_many(ids: Array) -> void:
	if not connected or ids.is_empty():
		return
	if _steam.has_method("setAchievement"):
		for id in ids:
			_steam.call("setAchievement", id)
	if _steam.has_method("storeStats"):
		_steam.call("storeStats")


## Страница полной игры: оверлей Steam, без Steam — магазин в браузере. 0 — App ID ещё нет.
func open_store(app_id: int) -> void:
	if app_id <= 0:
		return
	var can_overlay := connected and _steam.has_method("activateGameOverlayToStore") \
		and (not _steam.has_method("isOverlayEnabled") or bool(_steam.call("isOverlayEnabled")))
	if can_overlay:
		_steam.call("activateGameOverlayToStore", app_id, 0)
	else:
		OS.shell_open("https://store.steampowered.com/app/%d/" % app_id)
