extends TestCase
## Русская версия: никакой латиницы в том, что видит игрок (кроме плейсхолдеров {x}, римских цифр
## и английских терминов в скобках в листах архива).


func _latin(text: String) -> Array:
	var cleaned := RegEx.create_from_string("\\{\\w+\\}").sub(text, "", true)
	cleaned = RegEx.create_from_string("\\b[IVX]+\\b").sub(cleaned, "", true)
	return RegEx.create_from_string("[A-Za-z]+").search_all(cleaned).map(func(m): return m.get_string())


func test_ui_strings() -> void:
	var bad: Array = []
	for k in T.keys():
		if not _latin(T.t(k)).is_empty():
			bad.append("%s: %s" % [k, T.t(k)])
	eq(bad, [])


func test_content_texts() -> void:
	var bad: Array = []
	_walk(H.content(), "content", bad)
	eq(bad, [])


func _walk(v: Variant, path: String, bad: Array) -> void:
	if typeof(v) == TYPE_ARRAY:
		for i in v.size():
			_walk(v[i], "%s[%d]" % [path, i], bad)
	elif typeof(v) == TYPE_DICTIONARY:
		if v.has("ru") and typeof(v.ru) == TYPE_STRING:
			var text: String = v.ru
			# Листы архива (справки об эпохе): английский термин в скобках разрешён, как и
			# аббревиатура перед расшифровкой — «MICE (Money, Ideology, …)».
			if path.begins_with("content.archive"):
				text = RegEx.create_from_string("(\\b[A-Z]{2,}\\s*)?\\([^()]*\\)").sub(text, "", true)
			if not _latin(text).is_empty():
				bad.append("%s: %s" % [path, v.ru])
			return
		for k in v:
			_walk(v[k], "%s.%s" % [path, k], bad)


func test_engine_errors() -> void:
	var s := H.fresh()
	for a in [H.plan("op_a1_recon_first_virginia", []), {"type": "recruitment", "target_id": "tar_vargas_ellen", "result": "success"},
			H.report("truth"), {"type": "read_cable", "cable_id": "cable_a1_w3_intercept"}]:
		var err: String = Campaign.dispatch(s, H.content(), a).error
		ok(err != "")
		eq(_latin(err), [], err)


func test_money_and_dates() -> void:
	eq(Fmt.usd(40000), "40 000 долларов")
	eq(Fmt.usd(21), "21 доллар")
	eq(Fmt.usd(3), "3 доллара")
	eq(Fmt.usd(12), "12 долларов")
	eq(Fmt.date(Campaign.week_date(H.content(), 1, 1)), "1 октября 1984 г.")
	eq(Fmt.date(Campaign.week_date(H.content(), 1, 6)), "5 ноября 1984 г.")
	eq(T.t("desk.locked", {"phase": Fmt.op_phase_in(2)}), "Откроется во второй фазе операции")
	eq(Fmt.op_phase(1), "Первая фаза операции")
	eq(Fmt.op_phase_gen(3), "третьей фазы операции")


func test_signed_numbers_use_minus_sign() -> void:
	# Изменения шкал в предпросмотрах — с типографским минусом, а не дефисом.
	eq([Fmt.signed(5), Fmt.signed(-3), Fmt.signed(0)], ["+5", "−3", "0"])
	eq(Fmt.thousands(-12500), "−" + Fmt.thousands(12500))


## Суммы в текстах контента не разрываются переносом: пробел в «11 400 долларов» — неразрывный.
func test_sums_keep_together() -> void:
	var nb := " "
	eq(T.nbsp("обещано 11 400 долларов"), "обещано 11%s400%sдолларов" % [nb, nb], "тысячи и «долларов»")
	eq(T.nbsp("в 1984 году 3 агента"), "в 1984 году 3 агента", "прочие числа — как есть")
	eq(T.nbsp("1 200 000 долларов"), "1%s200%s000%sдолларов" % [nb, nb, nb], "миллионы")
	eq(T.loc({"ru": "транш 5 000 долларов"}), "транш 5%s000%sдолларов" % [nb, nb], "через T.loc")
