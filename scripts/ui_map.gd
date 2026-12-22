extends "res://scripts/ui_base.gd"
## Мапа: панель місця, ярмарок, найм, ворожка, Січ, шляхи й походи, митниці, легенда.

func _layout_map_panel() -> void:
	build_fab.visible = false
	var visible_h := AREA_H
	map_clip.size = Vector2(VIEW_W, AREA_H)
	map_view.fill_size = Vector2(VIEW_W, AREA_H)
	map_view.clip_size = Vector2(VIEW_W - (POP_W + 24.0 if panel.visible else 0.0), AREA_H)
	map_view.pan(Vector2.ZERO)
	if not _map_centered:
		_map_centered = true
		map_view.zoom_at(0.75, Vector2.ZERO)
		map_view.center_on(map_view.place_pos("khutir"), visible_h, false)
	var sel := map_view.selected
	if sel != _last_map_focus:
		_last_map_focus = sel
		if sel.begins_with("exp:"):
			var e = G.pokhody.expedition_by_id(int(sel.substr(4)))
			if e != null:
				map_view.center_on(map_view.expedition_pos(e), visible_h)
		elif sel != "":
			map_view.center_on(map_view.place_pos(sel), visible_h)


## Панель під мапою: загальне, вибране місце, валка чи заглушка повної мапи.
func _map_panel() -> void:
	var sel := map_view.selected
	if sel == "":
		panel_box.add_child(_title("Мапа Запоріжжя", 32))
		var nr = G.yarmarok.next_rank()
		panel_box.add_child(_rich("Твоє звання: [b]%s[/b]. Вплив %d%s." % [G.yarmarok.rank_name(), G.vplyv,
			(", до звання «%s» треба %d" % [nr["name"], int(nr["vplyv"])]) if nr != null else ""], 21))
		panel_box.add_child(_label("Тапни місце чи шлях на мапі. Бліді місця з позначкою «на паузі» — заготовки повної мапи.", 19, C_MUTED))
		_map_road()
		panel_box.add_child(_button("Що вже працює, а що на паузі", _show_map_legend))
		return
	var close := _button("×", func():
		map_view.selected = ""
		_refresh())
	close.custom_minimum_size = Vector2(60, 50)
	if sel.begins_with("exp:"):
		var eid := int(sel.substr(4))
		var e = G.pokhody.expedition_by_id(eid)
		var head := _title("Повернулися" if e == null else (G.ROUTES[e.get("route", "solonyi")]["name"] if e["kind"] == "trade" else G.PLACES["pokhid"]["name"]), 28)
		head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel_box.add_child(_row([head, close]))
		if e != null:
			var names: Array[String] = []
			for pid in e["people"]:
				var pp = G.liudy.person_by_id(int(pid))
				if pp != null:
					names.append("ти" if pp["kind"] == "hero" else pp["name"])
			panel_box.add_child(_label("У дорозі: " + ", ".join(names), 20))
			if not e["cargo"].is_empty():
				var parts: Array[String] = []
				for r in e["cargo"]:
					parts.append("%s ×%d" % [G.RES[r]["name"].to_lower(), int(e["cargo"][r])])
				panel_box.add_child(_label("Везуть: " + ", ".join(parts), 20))
			panel_box.add_child(_live(_label("", 22, C_GOLD), func():
				var ex = G.pokhody.expedition_by_id(eid)
				if ex == null:
					return "Повернулися."
				if ex["waiting"]:
					return "Гонець чекає твого рішення!"
				return "Повернуться за %s" % G.fmt_time(float(ex["end"]) - G.clock)))
			for l in e.get("log", []):
				panel_box.add_child(_label("• " + l, 19, C_MUTED))
		return
	if G.MAP["paused"].has(sel):
		var pz: Dictionary = G.MAP["paused"][sel]
		var head := _title(pz["name"], 28)
		head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel_box.add_child(_row([head, close]))
		panel_box.add_child(_rich("[color=%s][b]НА ПАУЗІ[/b][/color] · заготовка повної мапи" % _hex(C_GOLD), 20))
		panel_box.add_child(_label(pz["desc"], 21))
		panel_box.add_child(_button("Що вже працює, а що на паузі", _show_map_legend))
		return
	var pl: Dictionary = G.MAP["places"][sel]
	var head := _title(pl["name"], 28)
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel_box.add_child(_row([head, close]))
	match sel:
		"khutir":
			panel_box.add_child(_label(pl["desc"], 20, C_MUTED))
			panel_box.add_child(_button("Перейти на хутір", func(): _set_tab("khutir")))
			_map_road()
		"yarmarok":
			_map_yarmarok()
		"sich":
			_map_sich()
			mbox.add_child(HSeparator.new())
			_expedition_block("war")
		"vorozhka":
			_map_vorozhka()
		_:
			if pl.has("desc"):
				panel_box.add_child(_label(pl["desc"], 20, C_MUTED))
			if pl.has("route"):
				_routes_block(pl["route"])


func _show_map_legend() -> void:
	var lines: Array[String] = ["[b]Уже працює[/b]"]
	for x in G.MAP["live_systems"]:
		lines.append("• %s — %s" % [x[0], x[1]])
	lines.append("\n[b][color=#8a5a1f]На паузі[/color][/b] (бліді місця на мапі)")
	for x in G.MAP["paused_systems"]:
		lines.append("• %s — %s" % [x[0], x[1]])
	show_dialog("Мапа: що є, а що буде", "\n".join(lines), [{"text": "Зрозуміло", "cb": func(): pass}], true)


# ================= Мапа =================

## Вкладка «Мапа»: панель під мапою показує вибране місце. Блоки пишуть у mbox (= panel_box).


func _map_road() -> void:
	# Походи в дорозі
	if not G.pokhody.expeditions.is_empty():
		mbox.add_child(HSeparator.new())
		mbox.add_child(_title("У дорозі", 28))
		for e in G.pokhody.expeditions:
			var eid: int = int(e["id"])
			mbox.add_child(_live(_label("", 22), func():
				var ex = G.pokhody.expedition_by_id(eid)
				if ex == null:
					return "Повернулися."
				var nm: String = G.ROUTES[ex.get("route", "solonyi")]["name"] if ex["kind"] == "trade" else G.PLACES["pokhid"]["name"]
				if ex["waiting"]:
					return "%s: гонець чекає твого рішення!" % nm
				return "%s: повернуться за %s" % [nm, G.fmt_time(ex["end"] - G.clock)]))


func _map_yarmarok() -> void:
	# Ярмарок
	mbox.add_child(_label(G.PLACES["yarmarok"]["desc"], 20, C_MUTED))
	# по рядку на добро: назва й запас ліворуч, «−10» і «+10» праворуч (вміщається в бічну панель)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	for r in G.RES:
		if not G.RES[r].get("trade", true):
			continue
		var rid: String = r
		var info := _live(_rich("", 19), func(): return "[b]%s[/b]\n[color=%s]є %d · по %s[/color]" % [G.RES[rid]["name"], _hex(C_MUTED), int(G.res[rid]), str(G.yarmarok.sell_price(rid))])
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(info)
		var sb := _button("Продати 10", func(): G.yarmarok.sell(rid, 10))
		var bb := _button("Купити 10 · %d" % (G.yarmarok.buy_price(rid) * 10), func(): G.yarmarok.buy(rid, 10))
		for x in [sb, bb]:
			x.add_theme_font_size_override("font_size", 17)
			x.custom_minimum_size = Vector2(0, 46)
		grid.add_child(_live(sb, Callable(), func(): return G.res[rid] < 1.0))
		grid.add_child(_live(bb, Callable(), func(): return G.talers < G.yarmarok.buy_price(rid) or G.res[rid] >= G.khutir.storage()))
	mbox.add_child(grid)
	mbox.add_child(_live(_button("Купити 10 припасів · %d тал." % (G.yarmarok.buy_price("pryp") * 10), func(): G.yarmarok.buy("pryp", 10)), Callable(),
		func(): return G.talers < G.yarmarok.buy_price("pryp") or G.res["pryp"] >= G.khutir.storage()))
	_hire_block(mbox, 1)
	_gear_offers(mbox)


## Крам на ярмарку: речі спорядження (оновлюються разом з охочими до найму).
func _gear_offers(box: VBoxContainer) -> void:
	if G.sporiad.offers.is_empty():
		return
	box.add_child(_label("Крам: спорядження для отаманів", 21, C_GOLD))
	for id in G.sporiad.offers:
		var it: Dictionary = G.sporiad.item(id)
		var gid: String = id
		var price: int = G.sporiad.market_price(id)
		var mods: Dictionary = it.get("mods", {})
		box.add_child(_rich("[b]%s[/b] (%s) — %s%s" % [it["name"], String(G.sporiad.SLOT_NAMES[G.sporiad.slot_of(id)]).to_lower(),
			it.get("desc", ""), ("\n[color=%s]%s[/color]" % [_hex(C_GOOD), G.sporiad.mods_text(mods)]) if not mods.is_empty() else ""], 19))
		box.add_child(_live(_button("Купити · %d тал." % price, func(): G.sporiad.buy_market(gid)), Callable(), func(): return G.talers < price))


## Охочі до роботи: на ярмарку стовпчиком, у «Людях» — по кілька в ряд.
func _hire_block(box: VBoxContainer, columns: int) -> void:
	box.add_child(_live(_rich("", 21), func():
		var free := G.liudy.free_housing()
		return "Охочі до роботи · наймит бере %d тал. на добу · вільних місць у хаті: [color=%s][b]%d[/b][/color]" % [
			int(G.chas.WAGE_PER_DAY), _hex(C_GOOD) if free > 0 else _hex(C_BAD), free]))
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cands: Array = G.yarmarok.market["candidates"]
	for i in cands.size():
		var c: Dictionary = cands[i]
		var ci: int = i
		var tr: Array[String] = []
		for t in c["traits"]:
			tr.append("%s (%s)" % [G.liudy.trait_name(t, c), G.TRAITS[t]["desc"]])
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ch := HBoxContainer.new()
		ch.add_theme_constant_override("separation", 12)
		ch.add_child(_portrait(c, 72))
		var ctext := _rich("[b]%s[/b] · %s\n%s" % [c["name"], G.liudy.kind_name("naimyt", c.get("sex", "m")), "; ".join(tr)], 19)
		ctext.custom_minimum_size.x = 0
		ctext.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ch.add_child(ctext)
		v.add_child(ch)
		v.add_child(_live(_button("Найняти · %d тал." % G.yarmarok.HIRE_COST, func(): G.yarmarok.hire(ci)), Callable(),
			func(): return G.talers < G.yarmarok.HIRE_COST or G.liudy.free_housing() <= 0))
		grid.add_child(v)
	box.add_child(grid)
	if cands.is_empty():
		box.add_child(_label("Сьогодні охочих нема. Нові прийдуть завтра.", 19, C_MUTED))
	if G.liudy.free_housing() <= 0:
		box.add_child(_label("У хаті немає місця. Розбудуй хату або постав ще одну.", 19, C_BAD))
	box.add_child(_live(_button("Покликати інших · %d червінці" % G.yarmarok.REROLL_COST, func(): G.yarmarok.reroll_market()), Callable(), func(): return G.chervintsi < G.yarmarok.REROLL_COST))


func _map_vorozhka() -> void:
	# Ворожка
	var vz: Dictionary = G.PLACES["vorozhka"]
	var vdesc := _label(vz["desc"], 20, Color("#d9c189"))
	vdesc.add_theme_font_override("font", serif)
	mbox.add_child(vdesc)
	mbox.add_child(_label("Не працює, але на початку кожного сезону передбачає врожай. Займає місце в хаті.", 20, C_MUTED))
	if G.sezony.has_vorozhka():
		mbox.add_child(_label("Вона вже живе на твоєму хуторі.", 20, C_MUTED))
		var hint := _label(G.lykho.lyho_hint(), 20, Color("#d9c189"))
		hint.add_theme_font_override("font", serif)
		mbox.add_child(hint)
	else:
		mbox.add_child(_live(_button("Прийняти ворожку · %d червінців" % int(vz["cost"]), func(): G.sezony.buy_vorozhka()), Callable(),
			func(): return G.chervintsi < int(vz["cost"]) or G.liudy.free_housing() <= 0))


func _map_sich() -> void:
	# Січ
	mbox.add_child(_label(G.PLACES["sich"]["desc"], 20, C_MUTED))
	mbox.add_child(_live(_rich("", 20), func(): return "Є: [b]%d[/b] тал., " % G.talers + _stock_line(["powder", "honey"]).replace("[color=%s]У коморі:[/color] " % _hex(C_MUTED), "")))
	for what in G.yarmarok.DONATE:
		var w: String = what
		var amount: int = G.yarmarok.DONATE[w][0]
		var gain: int = G.yarmarok.DONATE[w][1]
		var label := ("%d талерів" % amount) if w == "talers" else ("%d %s" % [amount, G.RES[w]["name"].to_lower()])
		mbox.add_child(_live(_button("Внести %s → вплив +%d" % [label, gain], func(): G.yarmarok.donate(w)), Callable(),
			func(): return (G.talers < amount) if w == "talers" else (G.res[w] < amount)))
	mbox.add_child(_live(_button("Покликати козака на хутір · %d тал." % G.yarmarok.KOZAK_COST, func(): G.yarmarok.call_kozak()), Callable(),
		func(): return G.talers < G.yarmarok.KOZAK_COST or G.liudy.free_housing() <= 0 or G.rank_index() < 1))
	if G.rank_index() < 1:
		mbox.add_child(_label("Козаки йдуть лише до господарів (вплив 30).", 20, C_MUTED))
	mbox.add_child(HSeparator.new())
	_map_rada()


## Коротко про раду в панелі Січі на мапі; повний екран — кнопкою.
func _map_rada() -> void:
	var P: Dictionary = G.SICH["parties"]
	mbox.add_child(_title("Рада й вибори кошового", 28))
	var kid: String = G.rada.posts.get("kosh", "")
	mbox.add_child(_rich("Кошовий: [b]%s[/b] · [color=%s]%s[/color]" % [G.rada.holder_name(kid).capitalize() if kid == "player" else G.rada.holder_name(kid),
		P[G.rada.kosh_party]["color"], P[G.rada.kosh_party]["short"]], 20))
	mbox.add_child(_live(_rich("", 20), func():
		if G.rada.phase() == "campaign":
			return "[color=%s]Кампанія![/color] Рада через [b]%s[/b]" % [_hex(C_GOLD), G.fmt_time(G.rada.election_at - G.clock)]
		return "Висування через [b]%s[/b]" % G.fmt_time(G.rada.election_at - G.rada.CAMPAIGN_H * 3600.0 - G.clock)))
	var mine := G.rada.player_posts()
	if not mine.is_empty():
		var names: Array[String] = []
		for p in mine:
			names.append(G.SICH["posts"][p]["name"].to_lower())
		mbox.add_child(_rich("[color=%s]Твої посади: %s[/color]" % [_hex(C_GOOD), ", ".join(names)], 20))
	mbox.add_child(_rich("Честь: [b]%d[/b]" % int(G.rada.honor), 20))
	mbox.add_child(_button("Відкрити раду", func(): _set_tab("rada")))


func _routes_block(only: String = "") -> void:
	mbox.add_child(_title("Чумацькі шляхи", 30))
	mbox.add_child(_label("Валка везе добро далеко, де за нього дають більше, і вертається із сіллю. Беруть людей без роботи чи з додаткових місць і припаси в дорогу. На митницях вирішуєш ти: платити, дати хабар чи йти манівцями.", 20, C_MUTED))
	var n_lbl := _live(_label("", 24, C_TEXT, false), func(): return "У валці людей: %d" % trade_n)
	var minus := _button("−", func():
		trade_n = maxi(1, trade_n - 1)
		_tick_live())
	var plus := _button("+", func():
		trade_n = mini(G.people.size(), trade_n + 1)
		_tick_live())
	minus.custom_minimum_size = Vector2(70, 60)
	plus.custom_minimum_size = Vector2(70, 60)
	mbox.add_child(_row([minus, n_lbl, plus]))
	mbox.add_child(_live(_rich("", 21), func():
		var can := G.pokhody.free_people().filter(func(p): return G.liudy.can_go(p)).size()
		return "Можуть піти: [b]%d[/b] · припасів є [b]%d[/b] · солі в коморі %d" % [can, int(G.res["pryp"]), int(G.res["salt"])]))
	for rk in G.ROUTES:
		if only != "" and rk != only:
			continue
		var route: String = rk
		var rt: Dictionary = G.ROUTES[rk]
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 6)
		box.add_child(_rich("[b]%s[/b] · %s · %d год · митниць: %d" % [rt["name"], rt["to"], int(rt["hours"]), rt["customs"].size()], 23))
		box.add_child(_label(rt["desc"], 19, C_MUTED))
		box.add_child(_live(_rich("", 20), func():
			var rr := G.pokhody.route_reason(route)
			if rr != "":
				return "[color=%s]%s[/color]" % [_hex(C_BAD), rr]
			var cargo := G.pokhody.trade_cargo(trade_n, route)
			var need := G.sezony.supplies_need("trade", trade_n, route)
			var sup := "Припаси: [color=%s]%d[/color]" % [_hex(C_GOOD) if G.res["pryp"] >= need else _hex(C_BAD), need]
			if cargo.is_empty():
				return "%s · везти нічого" % sup
			var parts: Array[String] = []
			for r in cargo:
				parts.append("%s ×%d" % [G.RES[r]["name"].to_lower(), int(cargo[r])])
			return "%s · візьмуть %s\nДадуть близько [b]%d тал.[/b] (на ярмарку ~%d) і ~%d солі, якщо без утрат" % [
				sup, ", ".join(parts), G.pokhody.trade_value(cargo, route), _local_value(cargo), int(rt["salt_per"]) * trade_n]))
		box.add_child(_live(_button("", func(): G.pokhody.start_expedition("trade", trade_n, route)),
			func(): return "Рушати · %d год" % int(rt["hours"]),
			func(): return G.pokhody.expedition_reason("trade", trade_n, route) != ""))
		box.add_child(_live(_label("", 19, C_BAD), func():
			var r := G.pokhody.expedition_reason("trade", trade_n, route)
			return "" if r == G.pokhody.route_reason(route) else r))
		mbox.add_child(box)


func _expedition_block(kind: String) -> void:
	var pl: Dictionary = G.PLACES["pokhid"]
	mbox.add_child(_title(pl["name"], 28))
	mbox.add_child(_label(pl["desc"], 20, C_MUTED))
	var n_lbl := _live(_label("", 24, C_TEXT, false), func(): return "Людей: %d" % (trade_n if kind == "trade" else war_n))
	var minus := _button("−", func():
		if kind == "trade": trade_n = maxi(1, trade_n - 1)
		else: war_n = maxi(1, war_n - 1)
		_tick_live())
	var plus := _button("+", func():
		if kind == "trade": trade_n = mini(G.people.size(), trade_n + 1)
		else: war_n = mini(G.people.size(), war_n + 1)
		_tick_live())
	minus.custom_minimum_size = Vector2(70, 60)
	plus.custom_minimum_size = Vector2(70, 60)
	mbox.add_child(_row([minus, n_lbl, plus]))
	mbox.add_child(_live(_rich("", 21), func():
		var n := trade_n if kind == "trade" else war_n
		var can := G.pokhody.free_people().filter(func(p): return G.liudy.can_go_kind(p, kind)).size()
		var need := G.sezony.supplies_need(kind, n)
		var have := int(G.res["pryp"])
		return "Можуть піти (без роботи чи з додаткових місць): [b]%d[/b]\nПрипаси в дорогу: [b]%d[/b], є [color=%s]%d[/color] (заготівля або ярмарок)" % [
			can, need, _hex(C_GOOD) if have >= need else _hex(C_BAD), have]))
	if kind == "trade":
		mbox.add_child(_live(_rich("", 21), func():
			var cargo := G.pokhody.trade_cargo(trade_n)
			if cargo.is_empty():
				return "Везти нічого: потрібні мед або вовна."
			var parts: Array[String] = []
			for r in cargo:
				parts.append("%s ×%d" % [G.RES[r]["name"].to_lower(), int(cargo[r])])
			return "Візьмуть: %s (по %d на людину)\nУ Криму дадуть близько [b]%d тал.[/b] (на ярмарку ~%d)" % [
				", ".join(parts), int(pl["carry"]), G.pokhody.trade_value(cargo), _local_value(cargo)]))
	else:
		mbox.add_child(_live(_rich("", 21), func():
			return "Порох: потрібно [b]%d[/b], є %d. Здобич близько [b]%d тал.[/b] і вплив +%d.\nБез бувалого в загоні гинуть частіше." % [
				war_n * int(pl["powder_per"]), int(G.res["powder"]), G.pokhody.WAR_TALERS_PER * war_n, G.pokhody.WAR_VPLYV_PER * war_n]))
	mbox.add_child(_live(_button("", func(): G.pokhody.start_expedition(kind, trade_n if kind == "trade" else war_n)),
		func(): return "Вирушати · %d год" % int(pl["hours"]),
		func(): return G.pokhody.expedition_reason(kind, trade_n if kind == "trade" else war_n) != ""))
	mbox.add_child(_live(_label("", 20, C_BAD), func(): return G.pokhody.expedition_reason(kind, trade_n if kind == "trade" else war_n)))


func _local_value(cargo: Dictionary) -> int:
	var v := 0.0
	for r in cargo:
		v += cargo[r] * G.yarmarok.sell_price(r)
	return int(v)


func _show_customs(eid: int, idx: int) -> void:
	var e = G.pokhody.expedition_by_id(eid)
	if e == null:
		return
	Snd.play("event")
	var cname: String = e["customs"][idx]["name"]
	var bribe := G.pokhody.bribe_cost(e)
	var text := "[color=#6b4a2a]Гонець від валки:[/color]\n\nДорогу перегородив шлагбаум: %s. Митник ходить між возами й рахує мішки.\n\nМито — %d%% товару. Можна сунути йому в руку, а можна звернути з дороги й піти степом, та там неспокійно." % [cname, int(G.rada.DUTY * 100)]
	var done := func(res_text: String): show_dialog(cname, res_text, [{"text": "Далі", "cb": func(): pass}])
	show_dialog(cname, text, [
		{"text": "Заплатити мито (−%d%% товару)" % int(G.rada.DUTY * 100), "cb": func(): done.call(G.pokhody.resolve_customs(eid, idx, "pay"))},
		{"text": "Дати хабар · %d тал.  (шанс ~%d%%)" % [bribe, int((1.0 - G.pokhody.BRIBE_CAUGHT) * 100)], "disabled": G.talers < bribe,
			"cb": func(): done.call(G.pokhody.resolve_customs(eid, idx, "bribe"))},
		{"text": "Обійти манівцями (довше, можуть бути розбійники)", "cb": func(): done.call(G.pokhody.resolve_customs(eid, idx, "detour"))},
	])
