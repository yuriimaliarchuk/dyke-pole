extends "res://scripts/ui_gear.gd"
## Вкладка «Люди»: жителі, пари, весілля.

# ================= Люди =================

const PersonCard = preload("res://scenes/ui/person_card.tscn")


## Рамка в колір типу жителя: копія стилю з теми, змінено лише колір рамки.
func _tint_border(c: Control, col: Color) -> void:
	var s: StyleBox = get_theme_stylebox("panel", c.theme_type_variation).duplicate()   # картка ще не в дереві — беремо з теми екрана
	if s is StyleBoxFlat:
		s.border_color = col
	c.add_theme_stylebox_override("panel", s)

func _people_sheet() -> void:
	sheet_box.add_child(_title("Люди хутора: %d з %d" % [G.people.size(), G.liudy.housing()], 34))
	sheet_box.add_child(_live(_rich("", 22), func():
		var eat := G.liudy.home_count() * G.FOOD_PER_PERSON_H
		var prod: float = G.kukhnia.kitchen_flow()[0]
		var col := _hex(C_GOOD) if prod >= eat else _hex(C_BAD)
		var lines: Array[String] = ["Лад: [b]%d[/b] (робота ×%.2f)" % [int(G.lad), G.liudy.lad_mult()]]
		for e in G.podii.lad_explain():
			lines.append("[color=%s]• %s[/color]" % [_hex(C_GOOD) if e[1] else _hex(C_BAD), e[0]])
		if not G.lad_history.is_empty():
			var hist: Array[String] = []
			for hh in G.lad_history:
				hist.append("%s %+d" % [hh[0], int(hh[1])])
			lines.append("[color=%s]Нещодавно: %s[/color]" % [_hex(C_MUTED), ", ".join(hist)])
		lines.append("Харч: їдять [b]%.1f/год[/b], кухня варить [color=%s][b]%.1f/год[/b][/color]" % [eat, col, prod])
		lines.append("Наймитів: %d, платня %d тал. на добу" % [G.liudy.naimyt_count(), int(G.liudy.naimyt_count() * G.chas.WAGE_PER_DAY)])
		return "\n".join(lines)))
	sheet_box.add_child(_live(_rich("", 20), func(): return _stock_line(["honey"])))
	sheet_box.add_child(_live(_button("", func(): G.khutir.feast()),
		func(): return "Влаштувати гуляння (лад +%d) · %d тал., %d меду" % [int(G.khutir.FEAST_LAD), G.khutir.FEAST_COST_TALERS, G.khutir.FEAST_COST_HONEY],
		func(): return G.khutir.feast_reason() != ""))
	sheet_box.add_child(_live(_label("", 19, C_MUTED), func(): return G.khutir.feast_reason()))
	sheet_box.add_child(HSeparator.new())
	sheet_box.add_child(_title("Найняти людей", 28))
	_hire_block(sheet_box, 3)
	sheet_box.add_child(_label("Ще люди: козак із Січі (мапа → Січ, зі звання «Господар»), свати в округу (кнопка «Весілля…» у картці), а інколи хтось приходить сам.", 18, C_MUTED))
	sheet_box.add_child(HSeparator.new())
	sheet_box.add_child(_type_legend())
	var pgrid := GridContainer.new()
	pgrid.columns = 2
	pgrid.add_theme_constant_override("h_separation", 14)
	pgrid.add_theme_constant_override("v_separation", 14)
	pgrid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet_box.add_child(pgrid)
	for p in G.people:
		# картка — scenes/ui/person_card.tscn (рамка й розклад), вигляд — теми PersonCard, PortraitFrame, CardName
		var card: PanelContainer = PersonCard.instantiate()
		var tcol: Color = TYPE_COL[G.liudy.person_type(p)]
		_tint_border(card, tcol)
		_tint_border(card.get_node("%PortraitFrame"), tcol)
		card.get_node("%Portrait").texture = _portrait_tex(p)
		card.get_node("%Name").text = p["name"]
		var v: VBoxContainer = card.get_node("%Lines")
		var status: String = "у поході" if p["away"] else ("робота: " + G.khutir.B(p["job"])["name"].to_lower() if p["job"] != "" else "без роботи")
		if G.lykho.is_sick(p):
			status += " · [хворіє ще %s]" % G.fmt_time(float(p["sick_until"]) - G.clock)
		if p["kind"] == "vorozhka":
			v.add_child(_label("ворожка · не працює", 20, C_MUTED))
			var vd := _label(G.PLACES["vorozhka"]["desc"], 20, Color("#d9c189"))
			vd.add_theme_font_override("font", serif)
			v.add_child(vd)
			var vh := _label(G.lykho.lyho_hint(), 19, Color("#d9c189"))
			vh.add_theme_font_override("font", serif)
			v.add_child(vh)
			_unwrap_width(v)
			pgrid.add_child(card)
			continue
		v.add_child(_label("%s · %s" % [G.liudy.kind_name(p["kind"], p.get("sex", "m")), status], 20, C_MUTED))
		var sp = G.liudy.spouse_of(p)
		if sp != null:
			var who := "Дружина" if p.get("sex", "m") == "m" else "Чоловік"
			var fam := "%s: %s" % [who, "ти" if sp["kind"] == "hero" else sp["name"]]
			if G.liudy.spouse_away(p):
				fam += " · [color=%s]чекає з дороги, робота ×%.1f[/color]" % [_hex(C_BAD), G.liudy.MISSING_MULT]
			v.add_child(_rich(fam, 20))
		if G.liudy.grieving(p):
			v.add_child(_rich("[color=%s]У жалобі ще %s: робота ×%.1f[/color]" % [_hex(C_BAD), G.fmt_time(float(p["grief_until"]) - G.clock), G.liudy.GRIEF_MULT], 20))
		if not p["away"] and p["job"] != "" and not G.liudy.on_shift(p):
			v.add_child(_label("Постійний працівник: без настрою дня й утоми", 20, C_MUTED))
		if not p["away"] and (p["job"] == "" or G.liudy.on_shift(p)):
			var md: Dictionary = G.MOODS[p["mood"]]
			var mood_col := _hex(C_GOOD) if float(md["mult"]) > 1.0 else (_hex(C_BAD) if float(md["mult"]) < 1.0 else _hex(C_TEXT))
			var line := "Цієї зміни: [color=%s][b]%s[/b][/color]" % [mood_col, md["name"]]
			if md["desc"] != "":
				line += " — " + md["desc"]
			if p["job"] != "" and G.liudy.fatigue_mult(p, p["job"]) < 1.0:
				line += "\n[color=%s]Утома: %d-та зміна поспіль на цій роботі (×%.1f)[/color]" % [_hex(C_BAD), G.liudy.streak_for(p, p["job"]), G.liudy.fatigue_mult(p, p["job"])]
			v.add_child(_rich(line, 20))
		for t in p["traits"]:
			v.add_child(_rich("[b]%s[/b] — %s" % [G.liudy.trait_name(t, p), G.TRAITS[t]["desc"]], 20))
		var pid: int = int(p["id"])
		var btns: Array = []
		if p["job"] != "" and not p["away"]:
			btns.append(_button("Зняти з роботи", func(): G.liudy.assign(pid, "")))
		if G.liudy.is_single(p) and not p["away"]:
			btns.append(_button("Весілля…", func(): _open_wedding(pid)))
		if G.sporiad.can_lead(p):
			var pp: Dictionary = p
			btns.append(_button("Спорядження", func(): _open_gear(pp)))
		for bt in btns:
			card.get_node("%Buttons").add_child(bt)
		_unwrap_width(v)
		pgrid.add_child(card)


func _open_wedding(pid: int) -> void:
	var p = G.liudy.person_by_id(pid)
	if p == null:
		return
	var choices: Array = []
	var cost := "%d тал., %d меду" % [G.liudy.WEDDING_TALERS, G.liudy.WEDDING_HONEY]
	for q in G.liudy.match_candidates(p):
		var qid: int = int(q["id"])
		var tr: Array[String] = []
		for t in q["traits"]:
			tr.append(G.liudy.trait_name(t, q))
		var qn: String = "тобою" if q["kind"] == "hero" else q["name"]
		choices.append({"text": "Побратися з %s · %s\n%s" % [qn, cost, ", ".join(tr)], "disabled": G.liudy.wedding_reason(p) != "",
			"cb": func(): G.liudy.marry(pid, qid)})
	if p.get("sex", "m") == "m":
		var r := G.liudy.svaty_reason(p)
		choices.append({"text": "Послати сватів в округу · %d тал., %d меду\n%s" % [G.liudy.SVATY_TALERS + G.liudy.WEDDING_TALERS, G.liudy.WEDDING_HONEY,
			r if r != "" else "Молода прийде на хутір і займе місце в хаті"], "disabled": r != "", "cb": func(): G.liudy.send_svaty(pid)})
	var who: String = "Тобі" if p["kind"] == "hero" else p["name"]
	var txt := "%s час подумати про пару. Подружжя вдома піднімає лад, а весілля — свято на весь хутір (лад +%d).\n\nАле пам'ятай: коли один у дорозі, другий сумує, а якщо не повернеться — горе." % [who, int(G.liudy.WEDDING_LAD)]
	if choices.is_empty():
		txt += "\n\nВільних наречених на хуторі нема. Найми когось на ярмарку."
	show_dialog("Весілля", txt, choices, true)
