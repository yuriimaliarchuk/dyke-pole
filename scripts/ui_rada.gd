extends "res://scripts/ui_people.gd"
## Екран ради: курені, кандидати, посади, події ради.

# ================= Екран ради =================

func _rada_col(title: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.custom_minimum_size = Vector2(380, 0)
	v.add_child(_title(title, 28))
	return v


func _party_tag(party: String) -> String:
	var P: Dictionary = G.SICH["parties"]
	return "[color=%s]%s[/color]" % [P[party]["color"], P[party]["short"]]


func _rada_sheet() -> void:
	var P: Dictionary = G.SICH["parties"]
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	var ttl := _title("Рада Війська Запорозького", 32)
	ttl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(ttl)
	head.add_child(_button("← До мапи", func(): _set_tab("map")))
	sheet_box.add_child(head)
	sheet_box.add_child(_live(_rich("", 21), func():
		var ph := ""
		if G.phase() == "campaign":
			ph = "[color=%s][b]Кампанія[/b][/color] · рада через %s" % [_hex(C_GOLD), G.fmt_time(G.election_at - G.clock)]
		else:
			ph = "Між виборами · висування через %s" % G.fmt_time(G.election_at - G.CAMPAIGN_H * 3600.0 - G.clock)
		var role := ""
		match G.stance["kind"]:
			"self": role = "ти кандидат від «%s»" % G.party_name(G.my_party)
			"sponsor": role = "фінансуєш %s (%d тал., угода: %s)" % [G.holder_name(G.stance["cand"]), int(G.stance["paid"]), G.SICH["deals"][G.stance["deal"]]["name"]]
			"endorse": role = "підтримуєш %s" % G.holder_name(G.stance["cand"])
			_: role = "ще не обрав роль" if G.nominated else "—"
		return "%s    Честь: [b]%d[/b] (агітація ×%.2f)    Твоя роль: %s" % [ph, int(G.honor), G.honor_mult(), role]))
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 22)
	sheet_box.add_child(cols)
	var c1 := _rada_col("Старшина")
	var c2 := _rada_col("Кандидати")
	var c3 := _rada_col("Курені")
	cols.add_child(c1)
	cols.add_child(c2)
	cols.add_child(c3)
	_rada_posts(c1)
	_rada_candidates(c2)
	_rada_kurens(c3)
	var dbg := _row([_button("Висування зараз (тест)", func():
		G.election_at = G.clock + G.CAMPAIGN_H * 3600.0
		G.nominate()), _button("Рада зараз (тест)", func(): G.hold_election())])
	if DEBUG_UI:
		sheet_box.add_child(dbg)


func _rada_posts(col: VBoxContainer) -> void:
	for p in G.POSTS:
		var pid: String = p
		var info: Dictionary = G.SICH["posts"][p]
		var holder: String = G.posts.get(p, "")
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 3)
		var who := G.holder_name(holder) if holder != "" else "—"
		var tag := ""
		var n = G.npc_by_id(holder)
		if n != null:
			tag = " · " + _party_tag(n["party"]) + " · " + G.SICH["traits"][n["trait"]]["name"]
		var mine: bool = holder == "player"
		box.add_child(_rich("[b]%s[/b]: %s%s" % [info["name"], ("[color=%s]ти[/color]" % _hex(C_GOOD)) if mine else who, tag], 19))
		box.add_child(_label(info["power"], 16, C_MUTED))
		if mine and p == "skarb":
			box.add_child(_button("Взяти з казни %d тал. (ризик)" % G.TREASURY_TAKE, func(): G.take_treasury()))
		elif not mine and p != "kosh" and not G.is_kosh:
			box.add_child(_live(_button("Купити посаду · %d тал." % G.buy_post_price(p), func(): G.buy_post(pid)), Callable(),
				func(): return G.buy_post_reason(pid) != ""))
			box.add_child(_live(_label("", 15, C_MUTED), func():
				var r := G.buy_post_reason(pid)
				return r if not r.begins_with("Треба") else ""))
		col.add_child(box)
	if G.is_kosh:
		col.add_child(HSeparator.new())
		col.add_child(_title("Наказ кошового", 24))
		col.add_child(_live(_label("", 17, C_MUTED), func():
			var r := G.decree_reason()
			if G.decree["id"] != "" and G.clock < float(G.decree["until"]):
				return "Діє: %s" % G.SICH["decrees"][G.decree["id"]]["name"]
			return r if r != "" else "Раз на сезон можна видати наказ."))
		for d in G.SICH["decrees"]:
			var did: String = d
			col.add_child(_live(_button("%s — %s" % [G.SICH["decrees"][d]["name"], G.SICH["decrees"][d]["desc"]], func(): G.issue_decree(did)),
				Callable(), func(): return G.decree_reason() != ""))


func _rada_candidates(col: VBoxContainer) -> void:
	var P: Dictionary = G.SICH["parties"]
	var pysar := G.has_post("pysar")
	if not G.nominated:
		col.add_child(_label("Кандидатів висувають за два тижні до ради. Поки що курені схиляються до партій:", 18, C_MUTED))
		var t := G.party_tally()
		var lines: Array[String] = []
		for p in ["volia", "korona", "porta", "moskva", "none"]:
			if int(t[p]) > 0:
				lines.append("%s — %d козаків" % [_party_tag(p), int(t[p])])
		col.add_child(_rich("\n".join(lines), 19))
		col.add_child(_label("Якщо хочеш балотуватися сам — обери свою партію заздалегідь:", 18, C_MUTED))
	else:
		var t := G.tally()
		var bar := HBoxContainer.new()
		bar.add_theme_constant_override("separation", 2)
		bar.custom_minimum_size = Vector2(0, 16)
		for c in G.candidates + [""]:
			if int(t.get(c, 0)) <= 0:
				continue
			var seg := ColorRect.new()
			seg.color = Color(P[G.cand_party(c)]["color"]) if c != "" else Color(P["none"]["color"])
			seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			seg.size_flags_stretch_ratio = float(t[c])
			bar.add_child(seg)
		col.add_child(_label("Якби рада була сьогодні:", 17, C_MUTED))
		col.add_child(bar)
		for c in G.candidates:
			var cid: String = c
			var card := VBoxContainer.new()
			card.add_theme_constant_override("separation", 4)
			var mark := " ← твій" if G.ally() == c else ""
			if c == "player":
				card.add_child(_rich("[b]Ти[/b] · %s · %d козаків%s" % [_party_tag(G.my_party), int(t.get(c, 0)), mark], 19))
			else:
				var n: Dictionary = G.npc_by_id(c)
				var funds := (" · каса %d" % int(n["funds"])) if pysar else ""
				card.add_child(_rich("[b]%s[/b] · %s · %s · %d козаків%s%s" % [n["name"], _party_tag(n["party"]), G.SICH["traits"][n["trait"]]["name"],
					int(t.get(c, 0)), funds, mark], 19))
				card.add_child(_label(G.SICH["traits"][n["trait"]]["desc"] + ("  Ставлення до тебе: %d." % int(n["rel"])), 15, C_MUTED))
				if G.stance["kind"] == "none" or (G.stance["kind"] == "sponsor" and G.stance["cand"] == c):
					var row: Array = []
					for amt in [50, 150]:
						var a: int = amt
						var b := _button("Фінансувати %d" % a, func(): _sponsor_dialog(cid, a))
						b.add_theme_font_size_override("font_size", 15)
						b.custom_minimum_size = Vector2(0, 42)
						b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
						row.append(_live(b, Callable(), func(): return G.sponsor_reason(cid, a) != ""))
					if G.stance["kind"] == "none":
						var e := _button("Підтримати · %d вп." % G.ENDORSE_VPLYV, func(): G.endorse(cid))
						e.add_theme_font_size_override("font_size", 15)
						e.custom_minimum_size = Vector2(0, 42)
						e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
						row.append(_live(e, Callable(), func(): return G.endorse_reason(cid) != ""))
					card.add_child(_row(row))
			col.add_child(card)
	# власне висування
	var sides: Array = []
	for p in ["volia", "korona", "porta"]:
		var pid: String = p
		var b := _button(P[p]["short"], func(): G.set_my_party(pid))
		b.toggle_mode = true
		b.button_pressed = G.my_party == p
		b.disabled = G.candidate
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sides.append(b)
	col.add_child(_row(sides))
	if not G.candidate:
		col.add_child(_live(_button("Висунутися в кошові самому", func(): G.become_candidate()), Callable(), func(): return G.candidate_reason() != ""))
		col.add_child(_live(_label("", 16, C_MUTED), func(): return G.candidate_reason()))


func _sponsor_dialog(cid: String, amount: int) -> void:
	var n: Dictionary = G.npc_by_id(cid)
	if G.stance["kind"] == "sponsor":
		G.sponsor(cid, amount, G.stance["deal"])
		return
	var choices: Array = []
	for d in G.SICH["deals"]:
		var did: String = d
		var dn: String = G.SICH["deals"][d]["name"]
		choices.append({"text": "%s — %s" % [dn.left(1).to_upper() + dn.substr(1), G.SICH["deals"][d]["desc"]], "cb": func(): G.sponsor(cid, amount, did)})
	show_dialog("Угода: %s" % n["name"], "Ти даєш %d тал. на кампанію. Що він пообіцяє натомість, якщо переможе?\n\n[i]%s[/i]" % [amount, G.SICH["traits"][n["trait"]]["desc"]], choices, true)


func _rada_kurens(col: VBoxContainer) -> void:
	var P: Dictionary = G.SICH["parties"]
	var pysar := G.has_post("pysar")
	col.add_child(_label("Агітувати — %d впливу (+%d). Пригостити — %d тал. і %d меду (+%d). Підкупити отамана — %d тал. (+%d, ризик %d%%). Пообіцяти посаду (+%d) — лише кандидат. Раз на добу на курінь; сила × честь." % [
		G.AGITATE_VPLYV, G.AGITATE_SHIFT, G.TREAT_TALERS, G.TREAT_HONEY, G.TREAT_SHIFT, G.BRIBE_TALERS, G.BRIBE_SHIFT,
		int(G.BRIBE_RISK * (50 if pysar else 100)), G.PROMISE_SHIFT], 15, C_MUTED))
	for k in G.kurens:
		var kid: String = k["id"]
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 3)
		box.add_child(_live(_rich("", 18), func():
			var kk = G.kuren_by_id(kid)
			var side := ""
			if G.nominated:
				side = "→ %s" % G.holder_name(kk["cand"]) if kk["cand"] != "" else "вагається"
				if kk["cand"] != "":
					side = "[color=%s]%s[/color]" % [P[G.cand_party(kk["cand"])]["color"], side]
			else:
				side = _party_tag(kk["party"])
			var st := ""
			if pysar:
				st = " (%d)" % int(kk["strength"])
			elif int(kk["strength"]) > 0:
				st = " · " + ("твердо" if int(kk["strength"]) >= 60 else ("помірно" if int(kk["strength"]) >= 30 else "хитко"))
			var pr := " · [color=%s]обіцяно посаду[/color]" % _hex(C_GOLD) if kk.get("promise", false) else ""
			return "[b]%s[/b] · %d коз. · %s%s%s" % [kk["name"], int(kk["kozaks"]), side, st, pr]))
		if G.nominated:
			var grid := GridContainer.new()
			grid.columns = 4
			grid.add_theme_constant_override("h_separation", 4)
			for m in ["talk", "treat", "bribe", "promise"]:
				var mode: String = m
				var b := _button({"talk": "Агіт.", "treat": "Пригост.", "bribe": "Підкуп", "promise": "Обіцянка"}[m], func():
					var r := G.sway(kid, mode)
					if r != "" and mode != "bribe":
						_show_toast(r))
				b.add_theme_font_size_override("font_size", 14)
				b.custom_minimum_size = Vector2(0, 38)
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				b.tooltip_text = G.SWAY[m]
				grid.add_child(_live(b, Callable(), func(): return G.sway_reason(kid, mode) != ""))
			grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			box.add_child(grid)
			box.add_child(_live(_label("", 14, C_MUTED), func():
				var r := G.sway_reason(kid, "talk")
				return r if r.begins_with("Курінь") or r.begins_with("Спершу") else ""))
		col.add_child(box)


func _appoint_next() -> void:
	if G.pending_appoint.is_empty():
		return
	var p: String = G.pending_appoint[0]
	var choices: Array = []
	for who in G.appoint_options():
		var w: String = who
		var label := G.holder_name(w)
		if w.begins_with("otaman:"):
			label += " — обіцяно!"
		else:
			var n: Dictionary = G.npc_by_id(w)
			label += " · %s · %s" % [G.SICH["parties"][n["party"]]["short"], G.SICH["traits"][n["trait"]]["name"]]
		choices.append({"text": label, "cb": func():
			G.appoint(p, w)
			_appoint_next()})
	var promised := 0
	for k in G.kurens:
		if k.get("promise", false):
			promised += 1
	show_dialog("Призначити: %s" % G.SICH["posts"][p]["name"].to_lower(),
		"%s\n\nЛишилось роздати посад: %d. Обіцяно отаманам: %d — хто не отримає, той запам'ятає." % [G.SICH["posts"][p]["power"], G.pending_appoint.size(), promised], choices)


func _show_pevent(id: String) -> void:
	var ev := G.pevent_text(id)
	if ev["choices"].is_empty():
		return
	Snd.play("event")
	var choices: Array = []
	for c in ev["choices"]:
		var cid: String = c[1]
		choices.append({"text": c[0], "cb": func():
			var r := G.resolve_pevent(id, cid)
			show_dialog(ev["title"], r, [{"text": "Далі", "cb": func(): pass}])})
	show_dialog(ev["title"], ev["text"], choices)


func _choose_post() -> void:
	var choices: Array = []
	for p in G.POSTS:
		if p == "kosh":
			continue
		var pid: String = p
		choices.append({"text": "%s — %s" % [G.SICH["posts"][p]["name"], G.SICH["posts"][p]["power"]], "cb": func(): G.take_post(pid)})
	show_dialog("Обери посаду", "Кошовий дотримав слова. Яку посаду береш?", choices)
