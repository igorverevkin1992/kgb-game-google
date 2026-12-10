extends TestCase
## Сохранения: формат, проверка при загрузке, чекпоинты, слоты, «Железный занавес».


func _weeks(n: int, start: Dictionary = {}) -> Array:
	var s: Dictionary = start if not start.is_empty() else H.fresh()
	var out := [s]
	for i in n:
		s = H.play(self, s, H.quiet_week()).state
		out.append(s)
	return out


func test_roundtrip_and_same_future() -> void:
	var s: Dictionary = H.play(self, H.fresh(), H.quiet_week("embellished") + [H.NEXT, H.plan("op_a1_recon_first_virginia")]).state
	var st := Saves.MemoryStorage.new()
	st.write("autosave", Saves.serialize(s))
	var loaded := Saves.deserialize(st.read("autosave"), H.content())
	ok(loaded.ok, str(loaded.get("error")))
	eq(loaded.state, s)
	var rest := [H.NEXT, H.resolve("op_a1_recon_first_virginia"), H.NEXT, H.report("embellished")] + H.quiet_week("embellished") + H.quiet_week("embellished")
	eq(H.play(self, loaded.state, rest).state, H.play(self, s, rest).state)


func test_broken_saves_explain() -> void:
	has_text(Saves.deserialize("{не json", H.content()).error, "не JSON")
	var data: Dictionary = JSON.parse_string(Saves.serialize(H.fresh()))
	data.state.week = "вторник"
	has_text(Saves.deserialize(JSON.stringify(data), H.content()).error, "week")
	data = JSON.parse_string(Saves.serialize(H.fresh()))
	data.state.clues.append("clue_deleted_long_ago")
	has_text(Saves.deserialize(JSON.stringify(data), H.content()).error, "clue_deleted_long_ago")
	data = JSON.parse_string(Saves.serialize(H.fresh()))
	data.state.decisions["dec_deleted"] = "opt"
	has_text(Saves.deserialize(JSON.stringify(data), H.content()).error, "dec_deleted")
	data = JSON.parse_string(Saves.serialize(H.fresh()))
	data.state.evidence["ev_deleted"] = {"found": [], "tried": []}
	has_text(Saves.deserialize(JSON.stringify(data), H.content()).error, "ev_deleted")
	eq(Saves.deserialize("", H.content()).error, "Слот пуст")


func test_checkpoint_on_new_month() -> void:
	var w := _weeks(6)  # недели 1..7: 1, 8, 15, 22, 29 октября, 5 и 12 ноября
	var ids: Array = []
	for i in range(1, w.size()):
		var id := Saves.checkpoint_for(w[i - 1], w[i], H.content())
		if id != "":
			ids.append(id)
	eq(ids, ["checkpoint-a1-w6"])
	var s0 := H.fresh()
	eq(Saves.checkpoint_for(s0, Campaign.dispatch(s0, H.content(), H.NEXT).state, H.content()), "")


func test_checkpoint_limit() -> void:
	var st := Saves.MemoryStorage.new()
	var s := H.fresh()
	for i in Saves.MAX_CHECKPOINTS + 3:
		Saves.write_checkpoint(st, "checkpoint-test-%d" % i, s)
	var list := Saves.list_checkpoints(st)
	eq(list.size(), Saves.MAX_CHECKPOINTS)
	eq(list[0], "checkpoint-test-3")
	eq(st.read("checkpoint-test-0"), "")


func test_persist_autosave_and_checkpoints() -> void:
	var st := Saves.MemoryStorage.new()
	var w := _weeks(6)
	Saves.persist(st, null, w[0], H.content())
	for i in range(1, w.size()):
		Saves.persist(st, w[i - 1], w[i], H.content())
	eq(Saves.list_checkpoints(st).size(), 2, "старт + ноябрь")
	eq(Saves.slot_info(st, Saves.AUTOSAVE, H.content()).week, w[-1].week)


func test_manual_slot() -> void:
	var st := Saves.MemoryStorage.new()
	var s: Dictionary = _weeks(2)[-1]
	ok(Saves.save_manual(st, "manual-1", s))
	eq(Saves.load_slot(st, "manual-1", H.content()).state, s)
	var info := Saves.slot_info(st, "manual-1", H.content())
	eq([info.week, info.act, info.ironman], [s.week, 1, false])


func test_ironman() -> void:
	var st := Saves.MemoryStorage.new()
	var start := H.fresh()
	start.flags.append(Campaign.IRONMAN_FLAG)
	var w := _weeks(6, start)
	Saves.persist(st, null, w[0], H.content())
	for i in range(1, w.size()):
		Saves.persist(st, w[i - 1], w[i], H.content())
	eq(Saves.list_checkpoints(st), [])
	ok(not Saves.save_manual(st, "manual-1", w[-1]))
	ok(Saves.slot_info(st, Saves.AUTOSAVE, H.content()).ironman)


func test_play_seconds_kept_and_old_saves_default() -> void:
	var c := H.content()
	var s: Dictionary = Campaign.new_campaign(c).state
	eq(s.play_seconds, 0, "новая кампания — ноль секунд")
	s.play_seconds = 3725
	var r := Saves.deserialize(Saves.serialize(s), c)
	ok(r.ok, "сохранение читается")
	eq(r.state.play_seconds, 3725, "время игры сохраняется")
	var old: Dictionary = s.duplicate(true)
	old.erase("play_seconds")
	var r2 := Saves.deserialize(Saves.serialize(old), c)
	ok(r2.ok, "старое сохранение без времени грузится")
	eq(r2.state.play_seconds, 0, "у старого сохранения время — ноль")
	var st := Saves.MemoryStorage.new()
	Saves.save_manual(st, Saves.MANUAL_SLOTS[0], s)
	eq(Saves.slot_info(st, Saves.MANUAL_SLOTS[0], c).play_seconds, 3725, "время — в сведениях о слоте")
	eq(Fmt.duration(3725), "1 ч 2 мин")
	eq(Fmt.duration(2700), "45 мин")
	eq(Fmt.duration(7200), "2 ч")
	eq(Fmt.duration(30), "меньше минуты")


## Сбой посреди записи: основной файл испорчен — загрузка берёт резервную копию (предыдущую
## запись), а не молча начинает новую кампанию.
func test_backup_when_autosave_broken() -> void:
	var c := H.content()
	var w := _weeks(2)
	var st := Saves.MemoryStorage.new()
	st.write(Saves.AUTOSAVE, Saves.serialize(w[1]))
	st.write(Saves.AUTOSAVE, Saves.serialize(w[2]))
	st.data[Saves.AUTOSAVE] = "{\"format\": \"liniya-kr-sa"  # обрыв записи
	var r := Saves.load_slot(st, Saves.AUTOSAVE, c)
	ok(r.ok, "загружена резервная копия")
	ok(r.get("restored", false))
	eq(r.state.week, w[1].week, "потеряна только последняя запись")
	ok(not Saves.slot_info(st, Saves.AUTOSAVE, c).is_empty(), "«Продолжить» доступно")
	st.data.erase(Saves.AUTOSAVE + Saves.BACKUP)
	ok(not Saves.load_slot(st, Saves.AUTOSAVE, c).ok, "нет ни файла, ни копии — честная ошибка")


## Файловое хранилище: запись через временный файл, прежний файл — резервная копия.
func test_file_storage_keeps_backup() -> void:
	var dir := "user://test_saves_%d" % Time.get_ticks_usec()
	var st := Saves.FileStorage.new(dir)
	st.write("slot", "первая")
	st.write("slot", "вторая")
	eq(st.read("slot"), "вторая")
	eq(st.read("slot" + Saves.BACKUP), "первая", "прежняя запись — в копии")
	ok(not FileAccess.file_exists(dir.path_join("slot.tmp")), "временный файл не остаётся")
	st.remove("slot")
	eq(st.read("slot"), "")
	eq(st.read("slot" + Saves.BACKUP), "", "копия удаляется вместе со слотом")
	DirAccess.remove_absolute(dir)
