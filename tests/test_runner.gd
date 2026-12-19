extends Node
## Прогін логіки хутора без UI. Запуск: відкрити tests/test_runner.tscn і F6 (або headless).

func _check(cond: bool, what: String) -> void:
	print(("OK   " if cond else "FAIL ") + what)

func _ready() -> void:
	G.reset_save()
	G.popups.clear()
	G.speed = 0.0  # вимикаємо _process
	_check(G.people.size() == 3, "старт: 3 людини")
	G.start_build("stavok")
	_check(G.buildings["stavok"]["build_until"] > 0.0, "ставок будується")
	G.advance(3 * 60)
	_check(G.buildings["stavok"]["level"] == 1, "ставок збудовано")
	G.claim_goal()
	for p in G.people:
		if p["kind"] != "naimyt":
			G.assign(int(p["id"]), "stavok")
	_check(G.workers("stavok").size() == 2, "двоє на ставку")
	G.claim_goal()
	print("     ставок: %.1f риби/год" % G.building_rate("stavok"))
	G.advance(3600 * 4)
	var n := G.collect("stavok")
	_check(n > 0, "зібрано риби: %d" % n)
	G.advance(3600 * 3)
	G.collect("stavok")
	_check(G.goal_done(), "завдання «30 риби» виконано: %s" % str(G.goal_progress(G.current_goal())))
	G.claim_goal()
	G.talers += 200
	G.start_build("pole")
	G.advance(15 * 60)
	G.claim_goal()
	G.sell("fish", 40)
	G.res["honey"] = 30; G.sell("honey", 10)
	_check(G.goal_done(), "вторговано 50: %s" % str(G.goal_progress(G.current_goal())))
	G.claim_goal()
	G.hire(0)
	_check(G.people.size() == 4, "найняли наймита")
	G.claim_goal()
	G.talers += 500
	for i in 6: G.donate("talers")
	_check(G.rank_index() == 1, "звання: %s (вплив %d)" % [G.rank_name(), G.vplyv])
	# торговий похід
	G.res["honey"] = 40; G.res["wool"] = 20; G.res["fish"] = 70; G.res["pryp"] = 60
	_check(G.expedition_reason("trade", 4) != "", "основних працівників у похід не беруть: %s" % G.expedition_reason("trade", 4))
	print("     валок: ", G.expedition_reason("trade", 2), " cargo=", G.trade_cargo(2))
	G.start_expedition("trade", 2)
	_check(G.expeditions.size() == 1, "валок вирушив")
	var guard := 0
	while not G.expeditions.is_empty() and guard < 100:
		G.advance(1800)
		for p in G.popups:
			if p["type"] == "event":
				print("     подія в дорозі: ", p["event"], " -> ", G.resolve(p["event"], 0, int(p.get("exp", -1))).left(60))
		G.popups = G.popups.filter(func(p): return p["type"] != "event")
		guard += 1
	_check(G.stats["expeditions"]["trade"] == 1, "валок повернувся, талери=%d" % G.talers)
	# військовий похід
	G.res["powder"] = 20; G.res["fish"] = 80; G.res["grain"] = 80; G.res["pryp"] = 150
	for p in G.people: G.assign(int(p["id"]), "")
	G.talers += 300
	G.call_kozak(); G.call_kozak()
	var before := G.people.size()
	print("     похід: ", G.expedition_reason("war", 3))
	G.start_expedition("war", 3)
	guard = 0
	while not G.expeditions.is_empty() and guard < 100:
		G.advance(1800)
		for p in G.popups:
			if p["type"] == "event":
				print("     подія в поході: ", p["event"], " -> ", G.resolve(p["event"], 0, int(p.get("exp", -1))).left(60))
		G.popups = G.popups.filter(func(p): return p["type"] != "event")
		guard += 1
	_check(G.stats["expeditions"]["war"] == 1, "похід завершено, людей %d -> %d, вплив %d" % [before, G.people.size(), G.vplyv])
	for p in G.popups:
		if p["type"] == "result":
			print("     ", p["title"], ": ", p["text"].replace("\n", " | ").left(140))
	# усі події, усі вибори
	var cnt := 0
	for ev in G.EVENTS:
		for i in ev["choices"].size():
			G.talers = 500; G.res["honey"] = 20; G.res["fish"] = 20
			G.resolve(ev["id"], i)
			cnt += 1
	_check(cnt >= 40, "розіграно виборів у подіях: %d" % cnt)
	# голод
	G.res["fish"] = 0; G.res["grain"] = 0; G.res["kharch"] = 0
	for b in G.buildings: G.buildings[b]["ready"] = 0.0
	for p in G.people: p["job"] = ""
	var lad0 := G.lad
	G.advance(3600 * 5)
	_check(G.lad < lad0, "голод знижує лад: %.0f -> %.0f" % [lad0, G.lad])
	# сейв / завантаження / офлайн
	G.lad = 60.0; G.res["fish"] = 100
	for p in G.people:
		if p["kind"] == "hero": G.assign(int(p["id"]), "stavok")
	G.save_game()
	var t := G.talers
	var f := FileAccess.open(G.SAVE_PATH, FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text()); f.close()
	d["saved_real"] = float(d["saved_real"]) - 3 * 3600.0
	f = FileAccess.open(G.SAVE_PATH, FileAccess.WRITE); f.store_string(JSON.stringify(d)); f.close()
	G.talers = 0
	_check(G.load_game(), "сейв завантажено")
	_check(G.talers >= t - 3, "талери збереглись (мінус платня за офлайн): %d" % G.talers)
	var summ = G.popups.filter(func(p): return p["type"] == "summary")
	_check(not summ.is_empty(), "офлайн-підсумок: %s" % str(summ[0] if not summ.is_empty() else ""))
	print("     ставок готово після офлайну: %.1f" % G.buildings["stavok"]["ready"])
	# сезони
	G.reset_save(); G.popups.clear()
	_check(G.yield_known() and G.season_name() == "Весна", "перший сезон відомий: %s" % G.season_text())
	G.advance(G.SEASON_H * 3600 + 60)
	_check(G.season_name() == "Літо", "новий сезон: %s" % G.season_text())
	_check(not G.yield_known() or G.season_idx == 0, "врожай літа поки невідомий")
	G.advance(G.REVEAL_H * 3600)
	_check(G.yield_known(), "через добу врожай відомий: %s" % G.season_text())
	G.advance(G.SEASON_H * 3600 * 2)
	_check(G.is_winter() and G.season_mult("pole") == G.WINTER_MULT and G.season_mult("stavok") == 1.0, "зима: поле ×%.1f, ставок ×1" % G.season_mult("pole"))
	# ворожка
	G.chervintsi = 100
	G.buy_vorozhka()
	_check(G.has_vorozhka() and G.lyho > 0, "ворожка на хуторі, лихо %d" % int(G.lyho))
	var hits := 0
	for i in 40:
		G.advance(G.SEASON_H * 3600)
		if not G.is_winter():
			if G.season_forecast == G.season_yield: hits += 1
	_check(hits >= 18, "ворожка вгадує здебільшого: %d із ~30" % hits)
	var vz = G.people.filter(func(p): return p["kind"] == "vorozhka")[0]
	G.assign(int(vz["id"]), "stavok")
	_check(vz["job"] == "", "ворожку не можна поставити на роботу")
	# їдять з тоні, коли комора порожня
	G.reset_save(); G.popups.clear()
	G.start_build("stavok"); G.advance(200)
	G.assign(int(G.people[1]["id"]), "stavok")
	G.advance(3600 * 3)
	G.res["fish"] = 0; G.res["grain"] = 0; G.res["kharch"] = 0
	for p in G.people: if p["job"] == "kukhnia": G.assign(int(p["id"]), "")
	var lad1 := G.lad
	G.advance(3600)
	_check(G.eating_raw and G.lad > lad1 - 2.0, "без харчу їдять сировину з тоні: лад %.1f -> %.1f" % [lad1, G.lad])
	# кухня
	G.reset_save(); G.popups.clear()
	_check(G.buildings["kukhnia"]["level"] == 1 and G.workers("kukhnia").size() == 1, "кухня з кухарем на старті")
	G.res["fish"] = 50; G.res["kharch"] = 0
	G.advance(3600 * 2)
	_check(G.res["kharch"] > 0.5 and G.res["fish"] < 50, "юшка: риба -> харч (харч %.1f, риба %.1f)" % [G.res["kharch"], G.res["fish"]])
	G.set_recipe("kulish"); G.res["fish"] = 30; G.res["grain"] = 30
	var g0: float = G.res["grain"]
	G.advance(3600)
	_check(G.res["grain"] < g0 and G._kulish_active and G.lad_target() > G.LAD_BASE, "куліш бере і рибу, і зерно, лад-ціль %.0f" % G.lad_target())
	# заготівля
	G.talers = 999; G.vplyv = 40
	G.start_build("zahotivlia"); G.advance(31 * 60)
	G.assign(int(G.people[0]["id"]), "zahotivlia")
	G.res["fish"] = 40; G.res["pryp"] = 0
	G.advance(3600)
	_check(G.res["pryp"] < 0.01, "заготівля не сушить, поки не скажеш")
	G.set_zahot_mode("taranya"); G.advance(3600 * 2)
	_check(G.res["pryp"] > 1.0, "тараня сушиться: припасів %.1f" % G.res["pryp"])
	for p in G.people: G.assign(int(p["id"]), "")
	G.res["honey"] = 20; G.res["pryp"] = 10
	_check(G.expedition_reason("trade", 2).begins_with("Бракує припасів"), "похід вимагає припасів: %s" % G.expedition_reason("trade", 2))
	# зміни, настрій, утома
	G.reset_save(); G.popups.clear()
	G.start_build("stavok"); G.advance(200)
	var hero = G.people[0]
	G.assign(int(hero["id"]), "stavok")
	var sn := G.shift_no
	G.advance(G.SHIFT_H * 3600 + 10)
	_check(G.shift_no == sn + 1, "нова зміна: №%d" % G.shift_no)
	var moods := {}
	G.assign(int(G.people[1]["id"]), "stavok")
	for i in 20:
		G.advance(G.SHIFT_H * 3600)
		for p in G.people: moods[p["mood"]] = true
	_check(moods.size() >= 3, "настрої трапляються різні: %s" % str(moods.keys()))
	G.assign(int(G.people[1]["id"]), "")
	_check(hero["slot"] == "base" and hero["streak"] == 0 and G.work_mult(hero, "stavok") == G.trait_mult(hero, "stavok"), "основне місце: без утоми й настрою (×%.2f)" % G.work_mult(hero, "stavok"))
	var ost = G.people[1]
	G.assign(int(ost["id"]), "stavok")
	_check(ost["slot"] == "base" and hero["slot"] == "extra", "рибалка займає основне місце, господар переходить на додаткове")
	G.assign(int(ost["id"]), ""); G.assign(int(hero["id"]), "stavok"); G.assign(int(ost["id"]), "stavok")
	ost = hero
	for i in 6: G.advance(G.SHIFT_H * 3600)
	_check(ost["streak"] >= 5 and G.fatigue_mult(ost, "stavok") < 1.0, "додаткове місце втомлює: змін %d, ×%.1f" % [ost["streak"], G.fatigue_mult(ost, "stavok")])
	_check(G.fatigue_mult(hero, "pole") == 1.0, "інша робота без утоми")
	G.assign(int(G.people[2]["id"]), "")
	G.auto_shift("stavok")
	_check(G.workers_in("stavok", "extra").size() == 1, "«Розставити на зміну» заповнює додаткові місця")
	G.assign(int(hero["id"]), ""); G.advance(G.SHIFT_H * 3600)
	_check(hero["streak"] == 0, "відпочив: утома скинута, настрій %s" % hero["mood"])
	# події під час гри
	G.reset_save(); G.popups.clear()
	G.advance(3600 * 5)
	_check(not G.popups.any(func(p): return p["type"] == "event"), "прискорений час не засипає подіями")
	G.tick_events(7 * 60)
	_check(G.popups.any(func(p): return p["type"] == "event"), "перша подія через кілька хвилин реального часу")
	G.tick_events(7 * 60); G.tick_events(45 * 60)
	_check(G.popups.filter(func(p): return p["type"] == "event").size() == 1, "поки подія чекає, нова не з'являється")
	var stuck := []
	for e in G.EVENTS:
		if not e["choices"].any(func(c): return not c.has("requires")):
			stuck.append(e["id"])
	_check(stuck.is_empty(), "у кожної події є вибір без умов: %s" % str(stuck))
	# великі справи
	G.vplyv = 300
	var d0: Dictionary = G.DEEDS[5]
	_check(G.deed_done(d0), "велика справа «%s» виконана" % d0["title"])
	G.claim_deed(d0["id"])
	_check(G.deeds_claimed.has(d0["id"]), "нагорода за справу отримана, червінці %d" % G.chervintsi)
	G.reset_save()
	get_tree().quit()
