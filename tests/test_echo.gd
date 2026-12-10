extends TestCase
## Ответ собеседника не начинается с повтора слов героя с многоточием («Живым… Спасибо.»).


func _issues(line: String, reply: String) -> Array:
	var e := H.entries()
	var d: Dictionary = H.file(e, "dialogs/dlg_a1_calloway.json")
	var tone: Dictionary = d.beats[0].tones.empathy
	tone.line.ru = line
	tone.reply.ru = reply
	return ContentLoader.validate(e).issues.filter(func(i): return i.rule == "echo")


func test_echo_warns() -> void:
	var w := _issues("Это нельзя так оставлять. Ты нам нужен живым.", "Живым… Спасибо.")
	eq(w.size(), 1)
	eq(w[0].level, "warning")
	has_text(w[0].message, "Живым")


func test_no_false_positives() -> void:
	eq(_issues("Ты нам нужен живым.", "Спасибо. Это много значит."), [])
	eq(_issues("Ты нам нужен живым.", "Вы мне угрожаете? Нет?"), [])
	eq(ContentLoader.validate(H.entries()).issues.filter(func(i): return i.rule == "echo"), [], "текущий контент чист")
