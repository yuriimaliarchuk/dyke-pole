extends Node
## Прогін логіки хутора без UI. Запуск: відкрити tests/test_runner.tscn і F6 (або headless).

## Екземпляр будівлі певного типу (перший).
func S(t: String) -> String:
	return G.khutir.first_of(t)


## Почати будувати: відбудувати руїну або поставити нову на першому вільному місці.
func _build(t: String) -> void:
	G.res["wood"] = maxf(G.res["wood"], 300.0)
	var b := G.khutir.first_of(t)
	if b != "" and G.buildings[b]["level"] == 0:
		G.talers = maxi(G.talers, G.khutir.build_cost(b))
		G.khutir.start_build(b)
		return
	G.talers = maxi(G.talers, int(G.BUILD[t]["cost"][0]))
	for y in G.GRID.y:
		for x in G.GRID.x:
			if G.khutir.place_reason(t, Vector2i(x, y)) == "":
				G.khutir.place_building(t, Vector2i(x, y))
				return


## Хутір як після навчання: ставок і кухня відбудовані, Одарка куховарить.
func _start_kitchen() -> void:
	G.buildings[S("stavok")]["level"] = 1
	G.buildings[S("kukhnia")]["level"] = 1
	G.chas.flags["kitchen_intro"] = true
	G.liudy.assign(int(G.people[3]["id"]), S("kukhnia"))


func _check(cond: bool, what: String) -> void:
	print(("OK   " if cond else "FAIL ") + what)

func _ready() -> void:
	G.reset_save()
	G.popups.clear()
	G.speed = 0.0  # вимикаємо _process
	_check(G.people.size() == 4 and G.liudy.spouse_of(G.people[1]) == G.people[3], "старт: 4 людини, Остап з Одаркою")
	_check(G.buildings[S("kukhnia")]["level"] == 0 and G.khutir.build_block_reason(S("kukhnia")).begins_with("Спершу потрібне джерело їжі"), "кухня — руїна, без ставка не відбудуєш")
	_check(G.kukhnia.recipe_reason("khlib") != "", "хліб недоступний: %s" % G.kukhnia.recipe_reason("khlib"))
	_build("stavok")
	_check(G.buildings[S("stavok")]["build_until"] > 0.0, "ставок будується")
	G.chas.advance(3 * 60)
	_check(G.buildings[S("stavok")]["level"] == 1, "ставок збудовано")
	G.podii.claim_goal()
	G.liudy.assign(int(G.people[1]["id"]), S("stavok"))
	G.liudy.assign(int(G.people[0]["id"]), S("stavok"))
	_check(G.liudy.workers(S("stavok")).size() == 2 and G.podii.goal_done(), "на ставку люди, завдання виконано")
	G.podii.claim_goal()
	print("     ставок: %.1f риби/год" % G.khutir.building_rate(S("stavok")))
	G.chas.advance(3600 * 2)
	var n := G.khutir.collect(S("stavok"))
	_check(n > 0 and G.podii.goal_done(), "зібрано риби: %d, завдання «5 риби» виконано" % n)
	G.podii.claim_goal()
	_check(G.khutir.build_block_reason(S("kukhnia")) == "", "після ставка кухню можна відбудувати")
	G.popups.clear()
	_build("kukhnia")
	G.chas.advance(4 * 60)
	_check(G.buildings[S("kukhnia")]["level"] == 1 and G.podii.goal_done(), "кухню відбудовано")
	_check(G.popups.filter(func(p): return p.get("title", "") == "Кухня ожила").size() == 1, "Сірко пояснив кухню")
	G.podii.claim_goal()
	G.liudy.assign(int(G.people[3]["id"]), S("kukhnia"))
	_check(G.podii.goal_done(), "кухаря поставлено")
	G.podii.claim_goal()
	G.talers += 200
	_build("lisopylka")
	_check(S("lisopylka") != "" and G.khutir.forest_mult(S("lisopylka")) > 0.0, "лісопилка біля лісу: ×%.2f" % G.khutir.forest_mult(S("lisopylka")))
	G.chas.advance(11 * 60)
	_check(G.podii.goal_done(), "завдання «лісопилка» виконано")
	G.podii.claim_goal()
	_build("pole")
	G.chas.advance(15 * 60)
	_check(G.kukhnia.recipe_reason("khlib") == "", "з полем хліб доступний")
	G.podii.claim_goal()
	G.liudy.assign(int(G.people[2]["id"]), S("pole"))
	G.chas.advance(3600 * 3)
	G.khutir.collect(S("pole"))
	_check(G.podii.goal_done(), "завдання «5 зерна»: %s" % str(G.podii.goal_progress(G.podii.current_goal())))
	G.podii.claim_goal()
	G.yarmarok.sell("fish", 40)
	G.res["honey"] = 30; G.yarmarok.sell("honey", 10)
	_check(G.podii.goal_done(), "вторговано 50: %s" % str(G.podii.goal_progress(G.podii.current_goal())))
	G.podii.claim_goal()
	G.yarmarok.hire(0); G.yarmarok.hire(0)
	_check(G.people.size() == 6, "найняли двох")
	G.podii.claim_goal()
	G.talers += 500
	for i in 6: G.yarmarok.donate("talers")
	_check(G.rank_index() == 1, "звання: %s (вплив %d)" % [G.yarmarok.rank_name(), G.vplyv])
	# торговий похід
	G.res["honey"] = 40; G.res["wool"] = 20; G.res["fish"] = 70; G.res["pryp"] = 60
	_check(G.pokhody.expedition_reason("trade", 4) != "", "основних працівників у похід не беруть: %s" % G.pokhody.expedition_reason("trade", 4))
	print("     валок: ", G.pokhody.expedition_reason("trade", 2), " cargo=", G.pokhody.trade_cargo(2))
	G.pokhody.start_expedition("trade", 2)
	_check(G.pokhody.expeditions.size() == 1, "валок вирушив")
	var guard := 0
	while not G.pokhody.expeditions.is_empty() and guard < 100:
		G.chas.advance(1800)
		for p in G.popups:
			if p["type"] == "event":
				print("     подія в дорозі: ", p["event"], " -> ", G.podii.resolve(p["event"], 0, int(p.get("exp", -1))).left(60))
			if p["type"] == "customs":
				print("     митниця: ", G.pokhody.resolve_customs(int(p["exp"]), int(p["idx"]), "pay").left(60))
		G.popups = G.popups.filter(func(p): return p["type"] != "event" and p["type"] != "customs")
		guard += 1
	_check(G.stats["expeditions"]["trade"] == 1 and G.res["salt"] > 0, "валка повернулася з сіллю, талери=%d, сіль=%d" % [G.talers, int(G.res["salt"])])
	# військовий похід
	G.res["powder"] = 20; G.res["fish"] = 80; G.res["grain"] = 80; G.res["pryp"] = 150
	for p in G.people: G.liudy.assign(int(p["id"]), "")
	G.talers += 300
	G.yarmarok.call_kozak(); G.yarmarok.call_kozak()
	var before := G.people.size()
	print("     похід: ", G.pokhody.expedition_reason("war", 3))
	G.pokhody.start_expedition("war", 3)
	guard = 0
	while not G.pokhody.expeditions.is_empty() and guard < 100:
		G.chas.advance(1800)
		for p in G.popups:
			if p["type"] == "event":
				print("     подія в поході: ", p["event"], " -> ", G.podii.resolve(p["event"], 0, int(p.get("exp", -1))).left(60))
			if p["type"] == "battle":
				print("     бій (%s): " % p["enemy"], G.pokhody.auto_battle(int(p["exp"]), "zasidka").replace("\n", " | ").left(140))
		G.popups = G.popups.filter(func(p): return p["type"] != "event" and p["type"] != "battle")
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
			G.podii.resolve(ev["id"], i)
			cnt += 1
	_check(cnt >= 40, "розіграно виборів у подіях: %d" % cnt)
	# голод
	G.res["fish"] = 0; G.res["grain"] = 0; G.res["kharch"] = 0
	for b in G.buildings: G.buildings[b]["ready"] = 0.0
	for p in G.people: p["job"] = ""
	var lad0 := G.lad
	G.chas.advance(3600 * 5)
	_check(G.lad < lad0, "голод знижує лад: %.0f -> %.0f" % [lad0, G.lad])
	# сейв / завантаження / офлайн
	G.lad = 60.0; G.res["fish"] = 100
	for p in G.people:
		if p["kind"] == "hero": G.liudy.assign(int(p["id"]), S("stavok"))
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
	print("     ставок готово після офлайну: %.1f" % G.buildings[S("stavok")]["ready"])
	# сезони
	G.reset_save(); G.popups.clear(); _start_kitchen()
	_check(G.sezony.yield_known() and G.sezony.season_name() == "Весна", "перший сезон відомий: %s" % G.sezony.season_text())
	G.chas.advance(G.sezony.SEASON_H * 3600 + 60)
	_check(G.sezony.season_name() == "Літо", "новий сезон: %s" % G.sezony.season_text())
	_check(not G.sezony.yield_known() or G.sezony.season_idx == 0, "врожай літа поки невідомий")
	G.chas.advance(G.sezony.REVEAL_H * 3600)
	_check(G.sezony.yield_known(), "через добу врожай відомий: %s" % G.sezony.season_text())
	G.chas.advance(G.sezony.SEASON_H * 3600 * 2)
	_check(G.sezony.is_winter() and G.sezony.season_mult("pole") == G.sezony.WINTER_MULT and G.sezony.season_mult("stavok") == 1.0, "зима: поле ×%.1f, ставок ×1" % G.sezony.season_mult("pole"))
	# ворожка
	G.chervintsi = 100
	G.sezony.buy_vorozhka()
	_check(G.sezony.has_vorozhka() and G.lykho.lyho > 0, "ворожка на хуторі, лихо %d" % int(G.lykho.lyho))
	var hits := 0
	for i in 40:
		G.chas.advance(G.sezony.SEASON_H * 3600)
		if not G.sezony.is_winter():
			if G.sezony.season_forecast == G.sezony.season_yield: hits += 1
	_check(hits >= 18, "ворожка вгадує здебільшого: %d із ~30" % hits)
	var vz = G.people.filter(func(p): return p["kind"] == "vorozhka")[0]
	G.liudy.assign(int(vz["id"]), S("stavok"))
	_check(vz["job"] == "", "ворожку не можна поставити на роботу")
	# їдять з тоні, коли комора порожня
	G.reset_save(); G.popups.clear(); _start_kitchen()
	_build("stavok"); G.chas.advance(200)
	G.liudy.assign(int(G.people[1]["id"]), S("stavok"))
	G.chas.advance(3600 * 3)
	G.res["fish"] = 0; G.res["grain"] = 0; G.res["kharch"] = 0
	for p in G.people: if p["job"] == S("kukhnia"): G.liudy.assign(int(p["id"]), "")
	var lad1 := G.lad
	G.chas.advance(3600)
	_check(G.chas.eating_raw and G.lad > lad1 - 2.0, "без харчу їдять сировину з тоні: лад %.1f -> %.1f" % [lad1, G.lad])
	# кухня
	G.reset_save(); G.popups.clear(); _start_kitchen()
	_check(G.buildings[S("kukhnia")]["level"] == 1 and G.liudy.workers(S("kukhnia")).size() == 1, "кухня з кухарем на старті")
	G.res["fish"] = 50; G.res["kharch"] = 0
	G.chas.advance(3600 * 2)
	_check(G.res["kharch"] > 0.5 and G.res["fish"] < 50, "юшка: риба -> харч (харч %.1f, риба %.1f)" % [G.res["kharch"], G.res["fish"]])
	_check(G.kukhnia.recipe_reason("kulish") == "нема поля", "куліш без поля недоступний")
	_build("pole"); G.chas.advance(15 * 60)
	G.kukhnia.set_recipe("kulish"); G.res["fish"] = 30; G.res["grain"] = 30
	var g0: float = G.res["grain"]
	G.chas.advance(3600)
	_check(G.res["grain"] < g0 and G.kukhnia.diet == "kulish" and G.liudy.lad_target() > G.LAD_BASE, "куліш бере і рибу, і зерно, лад-ціль %.0f" % G.liudy.lad_target())
	var r_k: float = G.liudy.diet_mult()
	_check(absf(r_k - 1.15) < 0.001, "куліш у господині: робота ×%.2f" % r_k)
	G.kukhnia.set_recipe("korzhi")
	_check(G.kukhnia.kitchen_recipe == "kulish", "медові коржі закриті на 1 рівні кухні")
	# одна кухня годує десятьох
	G.reset_save(); G.popups.clear(); _start_kitchen()
	while G.people.size() < 10:
		var np: Dictionary = G.people[0].duplicate(true)
		np["id"] = 900 + G.people.size(); np["job"] = ""; np["slot"] = ""
		G.people.append(np)
	G.res["fish"] = 200; G.res["kharch"] = 0
	G.chas.advance(3600 * 6)
	_check(not G.chas.eating_raw and not G.chas.starving and G.kukhnia.diet == "yushka", "одна кухня годує 10 людей (харч %.1f, риба %.1f)" % [G.res["kharch"], G.res["fish"]])
	_check(G.res["kharch"] <= 10 * G.kukhnia.KITCHEN_BUFFER_H + 1.0, "кухня не переводить усю рибу в харч (харч %.1f)" % G.res["kharch"])
	# заготівля
	G.talers = 999; G.vplyv = 40
	_build("zahotivlia"); G.chas.advance(31 * 60)
	G.liudy.assign(int(G.people[0]["id"]), S("zahotivlia"))
	G.res["fish"] = 40; G.res["pryp"] = 0
	G.chas.advance(3600)
	_check(G.res["pryp"] < 0.01, "заготівля не сушить, поки не скажеш")
	G.kukhnia.set_zahot_mode("taranya"); G.chas.advance(3600 * 2)
	_check(G.res["pryp"] > 1.0, "тараня сушиться: припасів %.1f" % G.res["pryp"])
	for p in G.people: G.liudy.assign(int(p["id"]), "")
	G.res["honey"] = 20; G.res["pryp"] = 10
	_check(G.pokhody.expedition_reason("trade", 2).begins_with("Бракує припасів"), "похід вимагає припасів: %s" % G.pokhody.expedition_reason("trade", 2))
	# зміни, настрій, утома
	G.reset_save(); G.popups.clear(); _start_kitchen()
	_build("stavok"); G.chas.advance(200)
	var hero = G.people[0]
	G.liudy.assign(int(hero["id"]), S("stavok"))
	var sn := G.liudy.shift_no
	G.chas.advance(G.chas.SHIFT_H * 3600 + 10)
	_check(G.liudy.shift_no == sn + 1, "нова зміна: №%d" % G.liudy.shift_no)
	var moods := {}
	G.liudy.assign(int(G.people[1]["id"]), S("stavok"))
	for i in 20:
		G.chas.advance(G.chas.SHIFT_H * 3600)
		for p in G.people: moods[p["mood"]] = true
	_check(moods.size() >= 3, "настрої трапляються різні: %s" % str(moods.keys()))
	G.liudy.assign(int(G.people[1]["id"]), "")
	_check(hero["slot"] == "base" and hero["streak"] == 0 and G.liudy.work_mult(hero, S("stavok")) == G.liudy.trait_mult(hero, S("stavok")), "основне місце: без утоми й настрою (×%.2f)" % G.liudy.work_mult(hero, S("stavok")))
	var ost = G.people[1]
	G.liudy.assign(int(ost["id"]), S("stavok"))
	_check(ost["slot"] == "base" and hero["slot"] == "extra", "рибалка займає основне місце, господар переходить на додаткове")
	G.liudy.assign(int(ost["id"]), ""); G.liudy.assign(int(hero["id"]), S("stavok")); G.liudy.assign(int(ost["id"]), S("stavok"))
	ost = hero
	for i in 6: G.chas.advance(G.chas.SHIFT_H * 3600)
	_check(ost["streak"] >= 5 and G.liudy.fatigue_mult(ost, S("stavok")) < 1.0, "додаткове місце втомлює: змін %d, ×%.1f" % [ost["streak"], G.liudy.fatigue_mult(ost, S("stavok"))])
	_check(G.liudy.fatigue_mult(hero, S("pole")) == 1.0, "інша робота без утоми")
	G.liudy.assign(int(G.people[2]["id"]), "")
	G.liudy.auto_shift(S("stavok"))
	_check(G.liudy.workers_in(S("stavok"), "extra").size() == 1, "«Розставити на зміну» заповнює додаткові місця")
	G.liudy.assign(int(hero["id"]), ""); G.chas.advance(G.chas.SHIFT_H * 3600)
	_check(hero["streak"] == 0, "відпочив: утома скинута, настрій %s" % hero["mood"])
	# події під час гри
	G.reset_save(); G.popups.clear(); _start_kitchen()
	G.chas.advance(3600 * 5)
	_check(not G.popups.any(func(p): return p["type"] == "event"), "прискорений час не засипає подіями")
	G.chas.tick_events(7 * 60)
	_check(G.popups.any(func(p): return p["type"] == "event"), "перша подія через кілька хвилин реального часу")
	G.chas.tick_events(7 * 60); G.chas.tick_events(45 * 60)
	_check(G.popups.filter(func(p): return p["type"] == "event").size() == 1, "поки подія чекає, нова не з'являється")
	var stuck := []
	for e in G.EVENTS:
		if not e["choices"].any(func(c): return not c.has("requires")):
			stuck.append(e["id"])
	_check(stuck.is_empty(), "у кожної події є вибір без умов: %s" % str(stuck))
	# великі справи
	G.vplyv = 300
	var d0: Dictionary = G.DEEDS[5]
	_check(G.podii.deed_done(d0), "велика справа «%s» виконана" % d0["title"])
	G.podii.claim_deed(d0["id"])
	_check(G.podii.deeds_claimed.has(d0["id"]), "нагорода за справу отримана, червінці %d" % G.chervintsi)
	# розміщення на сітці
	G.reset_save(); G.popups.clear(); _start_kitchen()
	_check(G.buildings.size() == 4 and G.khutir.T(S("stavok")) == "stavok", "старт: хата, комора, кухня й руїна ставка на сітці")
	_check(G.khutir.place_reason("stavok", Vector2i(10, 4)) != "", "ставок не можна посеред степу: %s" % G.khutir.place_reason("stavok", Vector2i(10, 4)))
	_check(G.khutir.place_reason("pole", Vector2i(11, 3)) == "", "поле на ріллі можна")
	_check(G.khutir.place_reason("hata", Vector2i(11, 3)) != "", "хату на ріллі не можна: %s" % G.khutir.place_reason("hata", Vector2i(11, 3)))
	_check(G.khutir.place_reason("hata", Vector2i(7, 8)) == "Місце зайняте", "на зайняте місце не можна")
	G.talers = 2000; G.res["wood"] = 500
	_check(G.khutir.new_build_reason("pasika") != "", "пасіка ще закрита: %s" % G.khutir.new_build_reason("pasika"))
	var h2 := G.khutir.place_building("hata", Vector2i(3, 3))
	_check(h2 == "", "другу хату молодому козаку не можна: %s" % G.khutir.new_build_reason("hata"))
	G.vplyv = 40
	h2 = G.khutir.place_building("hata", Vector2i(3, 3))
	_check(h2 != "", "господар ставить другу хату")
	G.chas.advance(25 * 60)
	_check(G.liudy.housing() == 12, "дві хати: %d місць" % G.liudy.housing())
	var p2 := G.khutir.place_building("pole", Vector2i(11, 3))
	G.chas.advance(15 * 60)
	G.liudy.assign(int(G.people[0]["id"]), p2)
	_check(G.liudy.workers(p2).size() == 1 and G.khutir.building_rate(p2) > 0.0, "люди працюють на новому полі")
	# перенесення старого сейву (будівлі за типами)
	G.reset_save(); G.popups.clear(); _start_kitchen()
	var old := {}
	for bt in G.BUILD:
		old[bt] = {"level": 0, "ready": 0.0, "build_until": 0.0, "build_to": 0}
	old["hata"]["level"] = 2; old["komora"]["level"] = 1; old["kukhnia"]["level"] = 1
	old["stavok"]["level"] = 1; old["stavok"]["ready"] = 12.0; old["pole"]["level"] = 1
	G.buildings = old
	G.people[0]["job"] = "stavok"; G.people[2]["job"] = "kukhnia"
	G.khutir._migrate_buildings()
	var st := G.khutir.first_of("stavok")
	_check(st != "" and G.buildings[st]["level"] == 1 and G.buildings[st]["ready"] == 12.0, "старий сейв: ставок перенесено з готовою рибою")
	_check(G.people[0]["job"] == st and G.khutir.T(G.people[2]["job"]) == "kukhnia", "старий сейв: люди лишились на своїх роботах")
	_check(G.khutir.max_level("hata") == 2 and G.khutir.first_of("pole") != "" and G.khutir.first_of("pasika") == "", "старий сейв: рівні збережено, незбудоване не з'явилось")
	# характерник і корчування
	G.reset_save(); G.popups.clear(); _start_kitchen()
	var forest := Vector2i(-1, -1)
	var grass := Vector2i(-1, -1)
	for y in G.GRID.y:
		for x in G.GRID.x:
			var c := Vector2i(x, y)
			if G.khutir.occupied_by(c) != "":
				continue
			if forest.x < 0 and G.khutir.terrain_at(c) == "t": forest = c
			if grass.x < 0 and G.khutir.terrain_at(c) == "." and x > 2 and y > 2: grass = c
	G.chervintsi = 100
	_check(G.khutir.khar_cost() == 5, "характерник уперше коштує 5")
	_check(G.khutir.terraform(grass, "w") and G.khutir.terrain_at(grass) == "w" and G.chervintsi == 95, "характерник викопав ставок")
	_check(G.khutir.khar_cost() == 15, "удруге дорожче: %d" % G.khutir.khar_cost())
	_check(G.khutir.place_reason("stavok", grass + Vector2i(1, 0)) == "" or G.khutir.place_reason("stavok", grass + Vector2i(1, -1)) == "" or G.khutir.place_reason("stavok", grass + Vector2i(-2, 0)) == "", "біля нової води можна ставити ставок")
	_check(not G.khutir.terraform(Vector2i(G.buildings[G.khutir.first_of("hata")]["cell"][0], G.buildings[G.khutir.first_of("hata")]["cell"][1]), "w"), "під будівлею землю не міняють")
	G.talers = 100
	G.khutir.start_clearing(forest)
	_check(G.talers == 60 and G.khutir.clearing.size() == 1, "корчування почалось")
	G.chas.advance(3600 * 25)
	_check(G.khutir.terrain_at(forest) == "." and G.khutir.clearing.is_empty(), "за добу ліс розкорчували")
	G.save_game(); G.khutir.terrain_mods = {}; G.load_game()
	_check(G.khutir.terrain_at(forest) == "." and G.khutir.terrain_at(grass) == "w" and G.khutir.khar_used == 1, "змінена земля зберігається")
	# шляхи й митниці
	G.reset_save(); G.popups.clear(); _start_kitchen()
	_check(G.pokhody.route_reason("kuchmanskyi") != "" and G.pokhody.route_reason("solonyi") == "", "Кучманський шлях закритий для молодого козака")
	G.res["honey"] = 30; G.res["pryp"] = 100
	G.yarmarok.hire(0); G.yarmarok.hire(0)
	var free_n: int = G.pokhody.free_people().filter(func(p): return G.liudy.can_go(p)).size()
	G.pokhody.start_expedition("trade", 2, "solonyi")
	_check(G.pokhody.expeditions.size() == 1 and G.pokhody.expeditions[0]["customs"].size() == 1, "валка з однією митницею (вільних було %d)" % free_n)
	var got_customs := false
	var g2 := 0
	while not G.pokhody.expeditions.is_empty() and g2 < 100:
		G.chas.advance(1800)
		for p in G.popups:
			if p["type"] == "customs":
				got_customs = true
				var m0: float = G.pokhody.expedition_by_id(int(p["exp"]))["mult"]
				G.pokhody.resolve_customs(int(p["exp"]), int(p["idx"]), "pay")
				_check(absf(G.pokhody.expedition_by_id(int(p["exp"]))["mult"] - m0 * 0.85) < 0.001, "мито забирає 15%")
			if p["type"] == "event":
				G.podii.resolve(p["event"], 0, int(p.get("exp", -1)))
		G.popups = G.popups.filter(func(p): return p["type"] != "event" and p["type"] != "customs")
		g2 += 1
	_check(got_customs and G.pokhody.expeditions.is_empty(), "митниця зупинила валку, а після рішення вона повернулась")
	# сіль у заготівлі
	G.reset_save(); G.popups.clear(); _start_kitchen()
	G.talers = 999; G.vplyv = 40
	_build("zahotivlia"); G.chas.advance(31 * 60)
	G.liudy.assign(int(G.people[0]["id"]), S("zahotivlia"))
	G.kukhnia.set_zahot_mode("taranya")
	G.kukhnia.set_recipe("khlib"); G.res["grain"] = 100
	G.res["fish"] = 40; G.res["salt"] = 10; G.res["pryp"] = 0
	var f0: float = G.res["fish"]
	G.chas.advance(3600)
	var used: float = f0 - G.res["fish"]
	_check(G.res["pryp"] > used * 1.9 and G.res["salt"] < 10, "тараня з сіллю: риби %.1f -> припасів %.1f" % [used, G.res["pryp"]])
	# пари
	G.reset_save(); G.popups.clear(); _start_kitchen()
	var w_hero = G.people[0]
	var w_ostap = G.people[1]
	var w_odarka = G.people[3]
	var lt0 := G.liudy.lad_target()
	_check(G.liudy.couples_home() == 1 and lt0 >= G.LAD_BASE + 2.0, "пара вдома піднімає лад: %.0f" % lt0)
	_check(not G.liudy.can_go_kind(w_odarka, "war") and G.liudy.can_go_kind(G.people[2], "war"), "жінки на війну не йдуть")
	G.talers = 500; G.res["honey"] = 50
	_check(G.liudy.send_svaty(int(w_hero["id"])) and G.liudy.spouse_of(w_hero) != null and G.people.size() == 5, "свати привели дружину господареві")
	var w_wife = G.liudy.spouse_of(w_hero)
	_check(w_wife["sex"] == "f" and w_wife["kind"] == "druzhyna", "дружина — жінка з родини")
	# чекає з дороги і жалоба
	G.liudy.assign(int(w_ostap["id"]), "")
	w_ostap["away"] = true
	_check(G.liudy.family_mult(w_odarka) < 1.0, "Одарка чекає Остапа: ×%.1f" % G.liudy.family_mult(w_odarka))
	w_ostap["away"] = false
	var lad_b := G.lad
	G.liudy.person_gone(w_ostap, true); G.people.erase(w_ostap)
	_check(G.liudy.grieving(w_odarka) and G.liudy.is_single(w_odarka) and G.lad < lad_b, "загибель чоловіка: жалоба й лад падає")
	G.res["fish"] = 300; G.res["grain"] = 300
	G.chas.advance(3600 * 49)
	_check(not G.liudy.grieving(w_odarka), "жалоба минає")
	# весілля двох вільних
	var w_petro = G.people[1] if G.people[1]["name"].begins_with("Петро") else G.people[2]
	G.talers = 100; G.res["honey"] = 20
	_check(G.liudy.marry(int(w_petro["id"]), int(w_odarka["id"])) and G.liudy.spouse_of(w_petro) == w_odarka, "весілля Петра й Одарки")
	G.save_game(); G.load_game()
	_check(int(G.liudy.person_by_id(int(w_petro["id"]))["spouse"]) == int(w_odarka["id"]), "пари зберігаються")
	var fem := 0
	for i in 40:
		if G.liudy.make_person("naimyt")["sex"] == "f": fem += 1
	_check(fem > 5 and fem < 30, "на ярмарку наймаються й жінки (%d з 40)" % fem)
	# дерево
	G.reset_save(); G.popups.clear(); _start_kitchen()
	_check(G.res["wood"] == 30.0, "на старті 30 дерева")
	G.talers = 999; G.res["wood"] = 5
	_check(G.khutir.build_block_reason(S("stavok")).begins_with("Бракує дерева"), "без дерева не будують: %s" % G.khutir.build_block_reason(S("stavok")))
	_check(G.khutir.new_build_reason("lisopylka") == "", "лісопилка не потребує дерева")
	var lis_cell := Vector2i(-1, -1)
	var far_cell := Vector2i(-1, -1)
	for y in G.GRID.y:
		for x in G.GRID.x:
			var c := Vector2i(x, y)
			if G.khutir.place_reason("lisopylka", c) == "" and lis_cell.x < 0: lis_cell = c
			if G.khutir.place_reason("lisopylka", c) == "Лісопилку треба ставити біля лісу" and far_cell.x < 0: far_cell = c
	_check(lis_cell.x >= 0 and far_cell.x >= 0, "лісопилку ставлять лише біля лісу")
	var lp := G.khutir.place_building("lisopylka", lis_cell)
	G.chas.advance(11 * 60)
	G.liudy.assign(int(G.people[2]["id"]), lp)
	var w0: float = G.res["wood"]
	G.chas.advance(3600 * 3)
	G.khutir.collect(lp)
	_check(G.res["wood"] > w0, "лісопилка дає дерево: %.0f -> %.0f" % [w0, G.res["wood"]])
	G.chervintsi = 50
	var gc := Vector2i(-1, -1)
	for y in range(3, G.GRID.y):
		for x in range(3, G.GRID.x):
			var c := Vector2i(x, y)
			if gc.x < 0 and G.khutir.terrain_at(c) == "." and G.khutir.occupied_by(c) == "": gc = c
	_check(G.khutir.terraform(gc, "t") and G.khutir.terrain_at(gc) == "t", "характерник виростив ліс")
	# наповнити одразу за червінці
	G.reset_save(); G.popups.clear(); _start_kitchen()
	_build("stavok"); G.chas.advance(3 * 60)
	G.liudy.assign(int(G.people[1]["id"]), S("stavok"))
	G.khutir.collect(S("stavok"))
	G.chervintsi = 20
	var fc := G.khutir.fill_cost(S("stavok"))
	_check(fc >= 1 and fc <= 8, "наповнити порожній ставок: %d червінців" % fc)
	G.khutir.fill_now(S("stavok"))
	_check(G.chervintsi == 20 - fc and G.buildings[S("stavok")]["ready"] >= G.khutir.ready_cap(S("stavok")) - 0.01, "ставок наповнено одразу")
	_check(G.khutir.fill_reason(S("stavok")) == "Уже повно, збирай", "повний ставок не наповнюють")
	_check(G.khutir.fill_reason(S("kukhnia")) != "", "кухню не наповнюють")
	# мапа: дані узгоджені з шляхами
	var ok_map := true
	for rk in G.ROUTES:
		if not G.MAP["routes"].has(rk): ok_map = false
		for cn in G.ROUTES[rk]["customs"]:
			if not G.MAP["customs"].has(cn): ok_map = false
	_check(ok_map and G.MAP["routes"].has("war"), "кожен шлях має лінію на мапі, кожна митниця — місце")
	var ok_pl := true
	for id in G.MAP["places"]:
		var pl: Dictionary = G.MAP["places"][id]
		if pl.has("route") and not G.ROUTES.has(pl["route"]): ok_pl = false
	_check(ok_pl and G.MAP["paused"].size() >= 10, "місця на мапі ведуть на справжні шляхи; заглушок: %d" % G.MAP["paused"].size())
	var mv = load("res://scripts/map_view.gd").new()
	mv.data = G.MAP
	var e_fake := {"kind": "trade", "route": "solonyi", "start": G.clock - 100.0, "end": G.clock + 100.0}
	var mid: Vector2 = mv.expedition_pos(e_fake)
	_check(mid.distance_to(mv.P(G.MAP["routes"]["solonyi"][-1])) < 1.0, "валка на півдорозі часу стоїть у кінці шляху")
	mv.free()
	# портрети: файл існує для кожного жителя, у жінки змінюється після весілля
	G.reset_save(); G.popups.clear(); _start_kitchen()
	var ok_p := true
	for p in G.people:
		if not ResourceLoader.exists("res://assets/portraits/%s.png" % G.liudy.portrait_key(p)): ok_p = false
	_check(ok_p, "у кожного на старті є портрет")
	var cand: Dictionary = G.liudy.make_person("naimyt", "f")
	var k_single := G.liudy.portrait_key(cand)
	G.talers = 200; G.yarmarok.hire(0)
	var hired = G.people[-1]
	var odarka_key := G.liudy.portrait_key(G.people[3])
	_check(odarka_key.ends_with("_m") and k_single.ends_with("_s"), "заміжня в очіпку, неодружена у вінку")
	var c0: Dictionary = G.yarmarok.market["candidates"][0]
	var face_before := G.liudy.portrait_key(c0)
	G.yarmarok.hire(0)
	_check(G.liudy.portrait_key(G.people[-1]) == face_before, "після найму обличчя те саме, що на ярмарку")
	# рада: старшина, кандидати, ролі, угоди, підкуп, обіцянки, посади, честь
	G.reset_save(); G.popups.clear(); _start_kitchen()
	_check(G.rada.kurens.size() == 10 and G.rada.npcs.size() == 12 and G.rada.posts["kosh"] != "" and G.rada.phase() == "between", "рада: 10 куренів, 12 старшин, кошовий є, між виборами")
	_check(G.rada.sway_reason("irkliiv", "talk").begins_with("Кампанія"), "між виборами курені не агітують")
	# висування
	G.rada.election_at = G.clock + G.rada.CAMPAIGN_H * 3600.0 - 10.0
	G.chas.advance(60)
	_check(G.rada.nominated and G.rada.candidates.size() >= 2 and G.rada.phase() == "campaign", "висування: кандидатів %d" % G.rada.candidates.size())
	var r_c0: String = G.rada.candidates[0]
	_check(G.rada.sway_reason("irkliiv", "talk") == "Спершу обери, за кого ти", "без ролі курені не схиляють")
	# спонсор з угодою
	G.talers = 1000; G.res["honey"] = 50; G.vplyv = 100
	G.rada.sponsor(r_c0, 150, "duty")
	_check(G.rada.stance["kind"] == "sponsor" and G.rada.npc_by_id(r_c0)["funds"] >= 150 and G.talers == 850, "фінансуєш кандидата з угодою")
	_check(G.rada.endorse_reason(r_c0) != "" and G.rada.candidate_reason() != "", "одна роль на цикл")
	G.rada.sponsor(r_c0, 50, "post")
	_check(G.rada.stance["paid"] == 200 and G.rada.stance["deal"] == "duty", "можна докинути тому самому, угода та сама")
	# схилити курінь за свого
	var r_kk = G.rada.kuren_by_id("pashkiv")
	G.rada.sway("pashkiv", "treat")
	_check(r_kk["cand"] == r_c0 and int(r_kk["strength"]) > 0, "пригощений курінь за твого кандидата")
	_check(G.rada.sway_reason("pashkiv", "talk").begins_with("Курінь ще пам'ятає"), "раз на добу на курінь")
	_check(G.rada.sway_reason("irkliiv", "promise") == "Посади обіцяє лише сам кандидат", "спонсор посад не обіцяє")
	# підкуп: з ризиком скандалу
	var r_scandals := 0
	seed(20261221)   # жереб сталий, щоб тест не падав випадково (ризик 25%, з писарем — 12,5%)
	for i in 100:
		G.talers = 1000
		var r_k2 = G.rada.kurens[i % 10]
		r_k2["cool_until"] = 0.0
		var r_h0 := G.rada.honor
		G.rada.sway(r_k2["id"], "bribe")
		if G.rada.honor < r_h0:
			r_scandals += 1
		G.rada.honor = 50.0
	_check(r_scandals > 3 and r_scandals < 45, "підкуп часом викривають: %d зі 100" % r_scandals)
	# чесний виконує угоду
	G.popups.clear()
	G.rada.npc_by_id(r_c0)["trait"] = "chesnyi"
	for k in G.rada.kurens:
		k["cand"] = r_c0; k["strength"] = 90
	G.rada.hold_election()
	_check(G.rada.posts["kosh"] == r_c0 and G.rada.duty() == 0.0 and not G.rada.nominated, "чесний переміг і дав пільгу на мито")
	_check(G.rada.election_at > G.clock + (G.rada.YEAR_H - 1) * 3600.0, "наступна рада через рік гри")
	# підступний може не виконати
	var r_broken := 0
	for i in 30:
		G.rada.duty_free_until = 0.0
		G.rada.election_at = G.clock + 1.0; G.rada.nominate()
		var r_cc: String = G.rada.candidates[0]
		G.rada.npc_by_id(r_cc)["trait"] = "pidstupnyi"
		G.talers = 500; G.rada.honor = 60.0
		G.rada.sponsor(r_cc, 50, "duty")
		for k in G.rada.kurens:
			k["cand"] = r_cc; k["strength"] = 90
		G.popups.clear()
		G.rada.hold_election()
		if G.rada.duty_free_until <= G.clock:
			r_broken += 1
	_check(r_broken > 8 and r_broken < 28, "підступний не дотримав слова %d з 30" % r_broken)
	# сам кандидат, обіцянки, перемога й призначення
	G.popups.clear()
	G.rada.election_at = G.clock + 1.0; G.rada.nominate()
	G.vplyv = 500; G.talers = 2000; G.res["honey"] = 100
	G.rada.set_my_party("volia")
	G.rada.become_candidate()
	_check(G.rada.candidate and G.rada.stance["kind"] == "self", "висунувся сам")
	G.rada.sway("irkliiv", "promise")
	G.rada.sway("kaniv", "promise")
	_check(G.rada.promises_made() == 2, "дві обіцянки посад")
	for k in G.rada.kurens:
		k["cand"] = "player"; k["strength"] = 90
	G.popups.clear()
	G.rada.hold_election()
	_check(G.rada.is_kosh and G.rada.kosh_party == "volia" and G.rada.pending_appoint.size() == 5, "тебе обрали кошовим, треба роздати 5 посад")
	var r_hb := G.rada.honor
	G.rada.appoint("suddia", "otaman:irkliiv")
	var r_opts := G.rada.appoint_options()
	for p in G.rada.pending_appoint.duplicate():
		for o in G.rada.appoint_options():
			if not o.begins_with("otaman:"):
				G.rada.appoint(p, o)
				break
	_check(G.rada.pending_appoint.is_empty() and G.rada.honor < r_hb + 5.0 and G.rada.kuren_by_id("kaniv")["grudge"], "одну обіцянку виконав, другу порушив — честь і образа")
	# наказ кошового
	G.talers = 0
	G.rada.issue_decree("podatok")
	_check(G.talers == 150 and G.rada.decree_reason() != "", "наказ: податок, раз на сезон")
	G.rada.issue_decree("pokhid")
	_check(G.rada.decree["id"] == "podatok", "другий наказ за сезон не діє")
	# посади: купівля, влада
	G.rada.posts["kosh"] = G.rada.npcs[0]["id"]; G.rada._sync_flags()
	G.rada.npcs[0]["trait"] = "zhadibnyi"; G.rada.npcs[0]["rel"] = 0
	G.talers = 1000
	var r_pr := G.rada.buy_post_price("pysar")
	G.rada.buy_post("pysar")
	_check(G.rada.has_post("pysar") and r_pr < int(G.SICH["posts"]["pysar"]["price"]), "у жадібного кошового купив посаду писаря дешевше: %d" % r_pr)
	G.rada.posts["oboz"] = "player"
	_check(G.sezony.supplies_need("trade", 2, "solonyi") < int(ceil(2 * 24 * G.FOOD_PER_PERSON_H)), "обозний: припасів менше")
	G.rada.npcs[0]["trait"] = "chesnyi"
	_check(G.rada.buy_post_reason("osavul").ends_with("посадами не торгує"), "чесний посад не продає")
	G.save_game(); G.load_game()
	_check(G.rada.has_post("pysar") and G.rada.npcs.size() == 12 and G.rada.honor >= 0.0, "рада зберігається")
	# лихо: знаки, біди, каплиця
	G.reset_save(); G.popups.clear(); _start_kitchen()
	_check(G.lykho.lyho == 0.0 and G.lykho.lyho_signs().is_empty(), "на старті лиха нема")
	G.lykho.add_lyho(65)
	_check(G.lykho.lyho_signs().size() == 3 and G.lykho.honey_mult() < 1.0 and G.lykho.lyho_lad() < 0.0, "лихо 65: вороння, собаки й мед, туман")
	var lx_ok := false
	for le in G.podii.lad_explain():
		if String(le[0]).begins_with("над хатою"): lx_ok = true
	_check(lx_ok, "знаки видно в поясненні ладу")
	var mis := 0
	for i in 200:
		G.lykho.lyho = 90.0
		G.popups.clear()
		G.lykho._misfortune()
		if G.lykho.lyho < 90.0: mis += 1
	_check(mis == 200, "біда трапляється й трохи розряджає лихо")
	var w_sick = G.people[1]
	w_sick["sick_until"] = G.clock + 3600.0
	_check(G.liudy.work_mult(w_sick, S("stavok")) == 0.0, "хворий не працює")
	w_sick["sick_until"] = 0.0
	G.lykho.lyho = 40.0
	G.talers = 999; G.res["wood"] = 999
	_build("kaplytsia"); G.chas.advance(21 * 60)
	_check(G.khutir.max_level("kaplytsia") == 1, "каплицю збудовано")
	var l0 := G.lykho.lyho
	G.chas.flags["raw_notice"] = true
	G.res["fish"] = 300
	G.chas.advance(3600 * 24 * 3)
	_check(G.lykho.lyho <= l0 - 3 * (G.lykho.LYHO_DECAY_DAY + G.lykho.KAPLYTSIA_DECAY_DAY) + 0.01 or G.lykho.lyho < l0 - 5.0, "каплиця розвіює лихо: %.1f -> %.1f" % [l0, G.lykho.lyho])
	G.lykho.lyho = 0.0
	var kg := G.podii.event_by_id("kurgan")
	G.podii.apply_effects({"lyho": 20})
	_check(G.lykho.lyho == 20.0, "курган додає лиха (приховано)")
	# події ради між виборами
	G.rada.kosh_party = "moskva"
	_check("garnizon" in G.rada.pevent_pool(), "московський кошовий — гарнізон у пулі подій")
	var t0 := G.talers
	G.rada.resolve_pevent("garnizon", "a")
	_check(G.talers == t0 - 60, "пустив гарнізон: −60 тал.")
	var hb2 := G.rada.honor
	G.rada.resolve_pevent("khan", "b")
	_check(G.rada.honor > hb2, "повернув ханські дарунки — честь вища")
	var all_ok := true
	for pid in ["garnizon", "posolstvo", "khan", "donos", "sud", "skarga", "rada_starshyn"]:
		var tx := G.rada.pevent_text(pid)
		if tx["choices"].size() != 2 or G.rada.resolve_pevent(pid, "a") == "" or G.rada.resolve_pevent(pid, "b") == "":
			all_ok = false
	_check(all_ok, "усі 7 подій ради мають два рішення з наслідками")
	_battle_tests()
	_dev_tests()
	G.reset_save()
	get_tree().quit()


## Тести механіки стрільби порівнюють «звичайну» ватагу з шеренговою. Що в data/battle.json
## увімкнено козакам — справа балансу, тому тут козаків на час тесту робимо звичайними.
func _classic_fire(on: bool) -> void:
	var BS = load("res://scripts/battle.gd")
	if on:
		_keep_rank_fire = BS.UTYPES["kozaky"].get("rank_fire", false)
		BS.UTYPES["kozaky"]["rank_fire"] = false
	else:
		BS.UTYPES["kozaky"]["rank_fire"] = _keep_rank_fire


var _keep_rank_fire := false


func _battle_tests() -> void:
	_classic_fire(true)
	G.reset_save(); G.popups.clear(); _start_kitchen()
	var BS = load("res://scripts/battle.gd")
	# баланс: табір проти кінноти, засідка й удар проти залоги, наймити слабші за козаків
	var mk := func(kinds: Array) -> Array:
		var out: Array = []
		for i in kinds.size():
			out.append({"id": i, "kind": kinds[i], "traits": [], "name": "x"})
		return out
	var rate := func(party: Array, enemy: String, tac: String, n: int) -> float:
		var w := 0
		for i in n:
			var bs = BS.new()
			bs.setup(party, enemy, tac, false)
			bs.run_auto()
			if bs.won: w += 1
		return float(w) / n
	var koz: Array = mk.call(["kozak", "kozak", "hero"])
	var nai: Array = mk.call(["naimyt", "naimyt", "hero"])
	var l_z: float = rate.call(koz, "zaloha", "lob", 10)
	# порівнюємо там, де різниця велика (чамбул: ~100% проти ~55%), щоб тест не залежав від жеребу
	var k_c: float = rate.call(koz, "chambul", "lob", 20)
	var n_z: float = rate.call(nai, "chambul", "lob", 20)
	_check(l_z > 0.5, "проти рушничної залоги удар у лоб працює: %d%%" % int(l_z * 100))
	_check(n_z < k_c, "наймити б'ються гірше за козаків: %d%% < %d%%" % [int(n_z * 100), int(k_c * 100)])
	# люди з хутора в бою не гинуть — лише поранені
	var any_dead := false
	var any_wounded := false
	for i in 6:
		var b1 = BS.new(); b1.setup(nai, "zaloha", "lob", false); b1.run_auto()
		var c1: Dictionary = b1.casualties()
		if not c1["dead"].is_empty(): any_dead = true
		if not c1["wounded"].is_empty(): any_wounded = true
		if c1["our_down"] == 0: any_dead = true
	_check(not any_dead and any_wounded, "у бою гинуть рядові, а отамани з хутора лише поранені")
	var bv = BS.new(); bv.setup(koz, "zaloha", "vohon", false)
	var sq0: Dictionary = bv.our_squads()[0]
	var es0: Dictionary = bv.enemy_squads()[0]
	es0["center"] = sq0["center"] + Vector2(75, -75)
	bv._place(es0)
	var a0: int = bv.ammo(sq0)
	var shooters: int = bv._shooters(sq0).size()
	bv.volley(sq0["id"])
	_check(shooters > 0 and bv.ammo(sq0) == a0 - shooters and not bv.can_volley(sq0["id"]), "залп: два передні ряди (%d) витратили по заряду, далі перезарядка" % shooters)
	# фланг і тил: удар збоку валить більше й ламає дух
	var fl := [0, 0]
	for k in 2:
		for rep in 6:
			var bf = BS.new(); bf.setup([{"kind": "kozak", "traits": [], "id": 0}], "zaloha", "lob", false)
			var us: Dictionary = bf.our_squads()[0]
			var them: Dictionary = bf.enemy_squads()[0]
			for x in bf.enemy_squads().slice(1): x["routed"] = true
			them["center"] = Vector2(450, 450)
			them["face"] = Vector2(-1, 1).normalized()
			bf._place(them)
			var dirv: Vector2 = Vector2(them["face"]) if k == 0 else bf.right_of(them)
			us["face"] = -dirv
			us["center"] = them["center"] + dirv * (bf.half_d(them) + bf.half_d(us) + 2.0 if k == 0 else bf.half_w(them) + bf.half_d(us) + 2.0)
			bf._place(us)
			for m in us["men"]: m["ammo"] = 0
			for m in them["men"]: m["ammo"] = 0
			bf.order_hold(us["id"]); them["order"] = "hold"
			for st in 40: bf.step(0.25)
			fl[k] += int(them["n0"]) - bf.live_men(them).size()
	_check(fl[1] > fl[0], "удар у фланг валить більше, ніж у лоб: %d > %d" % [fl[1], fl[0]])
	# шикування лінією
	var bl = BS.new(); bl.setup(koz, "zaloha", "lob", false)
	var sl: Dictionary = bl.our_squads()[0]
	bl.order_form(sl["id"], sl["center"] + Vector2(0, -40), Vector2(1, -1).normalized(), 20)
	for st in 60: bl.step(0.2)
	_check(int(sl["cols"]) == 20 and bl.ranks(sl) == 2, "ватага вишикувалась лінією 20 у два ряди")
	# накази: іти й атакувати
	var bm = BS.new(); bm.setup(koz, "zaloha", "lob", false)
	bm.hills = []
	var s1: Dictionary = bm.our_squads()[1]
	var c0: Vector2 = s1["center"]
	bm.order_move(s1["id"], c0 + Vector2(0, -100))
	for k in 100: bm.step(0.1)   # 20 м кроком у строю — ~15 с
	_check(s1["center"].distance_to(c0 + Vector2(0, -100)) < c0.distance_to(c0 + Vector2(0, -100)) - 30.0, "ватага йде, куди наказали")
	bm.order_attack(s1["id"], bm.enemy_squads()[0]["id"])
	_check(s1["order"] == "attack" and int(s1["target"]) == int(bm.enemy_squads()[0]["id"]), "ватага отримала наказ атакувати")
	# пагорби: з висоти б'ють сильніше, ворог шле крайні ватаги у фланг
	var bh = BS.new(); bh.setup(koz, "zaloha", "lob", false, 5)
	bh.hills = [{"c": Vector2(300, 300), "r": 80.0, "h": 20.0}]
	bh.ravine = {}; bh.river = {}; bh.forests = []
	_check(bh.height(Vector2(300, 300)) > 19.0 and bh.height(Vector2(600, 600)) < 0.5 and bh.height_bonus(Vector2(300, 300), Vector2(500, 500)) > 1.2, "пагорб: висота й перевага згори")
	var roles: Array = bh.enemy_squads().map(func(x): return x["role"])
	_check(roles.count("flank") == 2 and roles.count("reserve") == 1, "ворог: дві ватаги у фланг, одна в резерві, решта — лінія")
	for st in 260: bh.step(0.2)
	var fl_sq = bh.enemy_squads().filter(func(x): return x["role"] == "flank")[0]
	_check(fl_sq["flank_go"] or fl_sq["engaged"] or not bh.active(fl_sq), "фланговий загін дійшов і вдарив")
	_check(bm.our_squads().size() == 3 and bm.total(0) == 120, "три людини — три ватаги по 40 бійців")
	# похід з боєм від початку до кінця
	G.talers += 500
	G.yarmarok.call_kozak(); G.yarmarok.call_kozak(); G.yarmarok.call_kozak()
	for p in G.people: G.liudy.assign(int(p["id"]), "")
	G.res["powder"] = 40; G.res["pryp"] = 400; G.vplyv = 500
	G.podii.goal_index = 99
	_check(G.pokhody.expedition_reason("war", 3) == "", "похід можна почати: %s" % G.pokhody.expedition_reason("war", 3))
	G.pokhody.start_expedition("war", 3)
	var e: Dictionary = G.pokhody.expeditions[0]
	_check(e.has("enemy") and not e["battle_done"], "у поході чекає бій: %s" % e.get("enemy", "?"))
	var guard := 0
	while G.popups.filter(func(p): return p["type"] == "battle").is_empty() and guard < 200:
		G.chas.advance(600); guard += 1
	var bp: Array = G.popups.filter(func(p): return p["type"] == "battle")
	_check(bp.size() == 1 and e["waiting"], "гонець приніс звістку про бій, загін чекає")
	var end0: float = e["end"]
	G.chas.advance(3600)
	_check(float(e["end"]) >= end0 + 3599.0, "поки думаєш — похід стоїть")
	# закрили гру посеред бою — після завантаження гонець знову тут
	G.save_game(); G.popups.clear()
	G.load_game()
	_check(G.popups.filter(func(p): return p["type"] == "battle").size() == 1, "після перезапуску бій не загубився")
	e = G.pokhody.expeditions[0]
	var pw0: float = G.res["powder"]
	var b = G.pokhody.new_battle(int(e["id"]), "")
	_check(G.res["powder"] == pw0, "без тактик бій не бере додаткового пороху")
	b.run_auto()
	var won: bool = b.won
	var m0: float = e["mult"]
	var txt := G.pokhody.finish_battle(int(e["id"]), b)
	_check(txt != "" and not e["waiting"] and e["fought"], "бій завершено: " + txt.replace("\n", " | ").left(120))
	_check((float(e["mult"]) > m0) == won, "здобич залежить від бою: ×%.2f" % float(e["mult"]))
	var wounded := G.people.filter(func(p): return float(p.get("sick_until", 0.0)) > G.clock)
	G.popups.clear()
	guard = 0
	while not G.pokhody.expeditions.is_empty() and guard < 200:
		G.chas.advance(1800); guard += 1
	var res_p: Array = G.popups.filter(func(p): return p["type"] == "result" and String(p["title"]).begins_with("Загін"))
	_check(res_p.size() == 1 and int(G.stats.get("battles", 0)) == 1, "загін повернувся, бій у звіті: " + (res_p[0]["text"].replace("\n", " | ").left(140) if res_p.size() > 0 else "-"))
	if not wounded.is_empty():
		_check(G.lykho.is_sick(wounded[0]), "поранений %s ще лежить після повернення" % wounded[0]["name"])


func _dev_tests() -> void:
	G.reset_save(); G.popups.clear(); _start_kitchen()
	var t0 := G.talers
	var c0 := G.chervintsi
	G.dev.dev_add("talers", 1000); G.dev.dev_add("chervintsi", 100)
	_check(G.talers == t0 + 1000 and G.chervintsi == c0 + 100, "меню «Тест»: +1000 тал. і +100 червінців")
	G.dev.dev_fill_storage()
	_check(int(G.res["wood"]) >= G.khutir.storage(), "меню «Тест»: повна комора")
	# стрільба за готовністю, поле зору, рукопашна
	var bf2 = load("res://scripts/battle.gd").new(); bf2.setup([{"kind": "kozak", "traits": [], "id": 0}], "zaloha", "", false, 1)
	bf2.hills = []
	var u2: Dictionary = bf2.our_squads()[0]
	var e2: Dictionary = bf2.enemy_squads()[0]
	u2["center"] = Vector2(400, 500); u2["face"] = Vector2(1, -1).normalized(); bf2._place(u2)
	e2["center"] = Vector2(460, 440); e2["face"] = -Vector2(u2["face"]); bf2._place(e2)
	e2["order"] = "hold"
	for m in e2["men"]: m["ammo"] = 0
	_check(bf2.fire_target(u2) != null, "ворог перед фронтом у досяжності — стріляють самі")
	bf2.set_fire_at_will(u2["id"], false)
	_check(bf2.fire_target(u2) == null, "стрільбу за готовністю вимкнули — без наказу не стріляють")
	bf2.set_fire_at_will(u2["id"], true)
	u2["face"] = Vector2(-1, 1).normalized()
	_check(bf2.fire_target(u2) == null, "ворог за спиною — поза полем зору, не стріляють")
	u2["face"] = Vector2(1, -1).normalized()
	bf2.set_melee(u2["id"], true)
	bf2.order_attack(u2["id"], e2["id"])
	var am0: int = bf2.ammo(u2)
	for st in 25: bf2.step(0.2)
	_check(bf2.live_men(u2).all(func(m): return int(m["ammo"]) == bf2.AMMO) and (u2["engaged"] or bf2.live_men(e2).size() < e2["men"].size()), "рукопашна: біжать у шаблі, набоїв не витрачають")
	_classic_fire(false)
	_battle_tests2()
	_data_tests()
	_save_tests()
	_gear_tests()
	_classic_fire(true)
	_rank_fire_tests()
	_classic_fire(false)
	_formation_tests()
	_run_mode_tests()
	var tb = G.dev.dev_battle("zaloha", "")
	var n_before := G.people.size()
	tb.run_auto()
	_check(tb.done and G.people.size() == n_before and tb.our_squads().size() == G.dev.dev_setup["units"].size() + (1 if G.dev.dev_setup.get("cannon", true) else 0) and tb.enemy_squads().size() == int(G.dev.dev_setup["enemy_n"]), "тренувальний бій за набором: наших %d, ворожих %d, без наслідків" % [tb.our_squads().size(), tb.enemy_squads().size()])


## Розстановка, втома, типи ватаг, гармата, місцевість, дощ, кіннота.
func _battle_tests2() -> void:
	var BS2 = load("res://scripts/battle.gd")
	var koz3: Array = [{"kind": "kozak", "traits": [], "id": 0}, {"kind": "kozak", "traits": [], "id": 1}, {"kind": "hero", "traits": [], "id": 2}, {"kind": "naimyt", "traits": [], "id": 3}]
	# розстановка
	var bd = BS2.new(); bd.setup(koz3, "zaloha", "", false, -1, {"deploy": true, "unlocks": {"strilci": true, "kinnota": true, "harmata": true}})
	var s0: Dictionary = bd.our_squads()[0]
	bd.order_move(s0["id"], Vector2(700, 200))
	_check(bd.deploying and bd.in_zone(s0["center"]) and s0["order"] == "idle", "розстановка: ватага одразу стає на місце, але лише в своїй зоні")
	for k in 20: bd.step(0.2)
	_check(bd.t == 0.0, "на розстановці час стоїть")
	_check(bd.set_type(s0["id"], "strilci") and bd.ammo(s0) == 40 * 5 and float(s0["range"]) > 130.0, "стрільці: по 5 зарядів, б'ють далі")
	_check(bd.set_type(s0["id"], "rubaky") and not bd.has_ranged(s0) and float(s0["atk"]) > 4.0, "рубаки: без рушниць, сильніші в шаблях")
	_check(bd.set_type(s0["id"], "kinnota") and s0["cav"] and float(s0["speed"]) > float(bd.UTYPES["kozaky"]["speed"]) * 2.0, "кіннота: на конях, удвічі швидша за піхоту")
	var nai_sq: Dictionary = bd.our_squads()[3]
	_check(not bd.set_type(nai_sq["id"], "kinnota"), "наймити не сідають на коней")
	var gun: Dictionary = bd.our_squads()[4]
	_check(gun["gun"] and bd.ammo(gun) == bd.CANNON_SHOTS, "гармата в загоні, %d ядер" % bd.CANNON_SHOTS)
	bd.begin()
	_check(not bd.deploying, "«До бою!» — розстановка скінчилась")
	var bl = BS2.new(); bl.setup(koz3, "zaloha", "", false, -1, {"unlocks": {"strilci": false, "kinnota": false, "harmata": false}})
	_check(bl.types_for(bl.our_squads()[0]) == ["kozaky", "rubaky"] and bl.our_squads().size() == 4, "без кузні й варти — лише козаки й рубаки, без гармати")
	# втома
	var bf = BS2.new(); bf.setup(koz3, "zaloha", "", false); bf.hills = []; bf.forests = []; bf.river = {}; bf.ravine = {}
	var fs: Dictionary = bf.our_squads()[0]
	bf.order_move(fs["id"], fs["center"] + Vector2(-150, 150)); fs["run"] = true
	for k in 100: bf.step(0.2)
	var tired: float = fs["fatigue"]
	_check(tired > 10.0, "біг втомлює: %d" % int(tired))
	fs["fatigue"] = 90.0
	_check(bf.fat_mult(fs) < 0.75 and bf.fatigue_label(fs) == "виснажені", "виснажені б'ють і ходять слабше (×%.2f)" % bf.fat_mult(fs))
	fs["order"] = "hold"; fs["moved"] = 0.0
	for k in 30: bf.step(0.2)
	_check(float(fs["fatigue"]) < 90.0, "відпочинок знімає втому")
	# місцевість
	var bt = BS2.new(); bt.setup(koz3, "zaloha", "", false)
	bt.forests = [{"c": Vector2(450, 450), "r": 60.0}]
	var mid := Vector2(450, 450)
	bt.river = {"a": mid - bt.LINE_DIR * 800.0, "b": mid + bt.LINE_DIR * 800.0, "w": 16.0, "fords": [mid + bt.LINE_DIR * 200.0]}
	_check(bt.terrain_speed(Vector2(450, 450)) < 0.5, "у воді майже стоять")
	_check(bt.terrain_speed(mid + bt.LINE_DIR * 200.0) > 0.8, "брід — переходять нормально")
	_check(bt.in_forest(Vector2(460, 460)), "гай на мапі")
	var e0: Dictionary = bt.enemy_squads()[0]
	var u0: Dictionary = bt.our_squads()[0]
	e0["center"] = Vector2(460, 460); e0["hidden"] = true
	u0["center"] = Vector2(460, 560); u0["face"] = Vector2(0, -1)
	_check(not bt.in_sight(u0, e0), "ворога в гаю не видно здалеку")
	e0["center"] = Vector2(460, 520)
	_check(bt.in_sight(u0, e0), "зблизька в гаю видно")
	# дощ: рушниці осікаються
	var hits := [0, 0]
	for k in 2:
		for rep in 3:
			var br = BS2.new(); br.setup([{"kind": "kozak", "traits": [], "id": 0}], "zaloha", "", false, 1, {"weather": "rain" if k == 1 else "clear"})
			var us: Dictionary = br.our_squads()[0]
			var them: Dictionary = br.enemy_squads()[0]
			them["center"] = Vector2(us["center"]) + Vector2(60, -60); br._place(them)
			for m in us["men"]: m["ammo"] = 30
			for sh in 300:
				br._fire(us, br.live_men(us)[0], them, 1.0)
				br.t += 1.0; br._land_pending()   # куля долетіла
				if br.live_men(them).is_empty(): break
			hits[k] += them["men"].size() - br.live_men(them).size()
	_check(hits[1] < hits[0], "під дощем влучають менше: %d < %d" % [hits[1], hits[0]])
	# гармата: одне ядро — кілька загиблих
	var bg = BS2.new(); bg.setup(koz3, "zaloha", "", false, -1, {"weather": "clear", "unlocks": {"strilci": true, "kinnota": true, "harmata": true}})
	var gs: Dictionary = bg.our_squads()[4]
	var gt: Dictionary = bg.enemy_squads()[0]
	var killed := 0
	for k in 10:
		var before: int = bg.live_men(gt).size()
		bg._cannon(gs, gt)
		bg.t += 5.0; bg._land_pending()   # ядро долетіло
		killed += before - bg.live_men(gt).size()
	_check(killed >= 12 and bg.ammo(gs) == bg.CANNON_SHOTS - 10, "гармата: 10 пострілів — %d убитих" % killed)
	# куля летить: боєць падає не в мить пострілу, а коли вона долетить
	var bb = BS2.new(); bb.setup(koz3, "zaloha", "", false, -1, {"weather": "clear"})
	var bu: Dictionary = bb.our_squads()[0]
	var be: Dictionary = bb.enemy_squads()[0]
	be["center"] = Vector2(bu["center"]) + Vector2(0, -110); bb._place(be)
	bu["acc"] = 1.0
	var n_before: int = bb.live_men(be).size()
	bb._fire(bu, bb.live_men(bu)[0], be, 1.0)
	var flying: bool = bb.live_men(be).size() == n_before and bb.pending.size() == 1 and bb.shots.size() == 1
	var fly: float = float(bb.shots[0]["d"]) if bb.shots.size() > 0 else 0.0
	for i in 20: bb.step(0.05)
	_check(flying and fly > 0.15 and bb.live_men(be).size() < n_before, "куля летить %.2f с і лише тоді влучає" % fly)
	# кіннота добиває утікачів
	var bc = BS2.new(); bc.setup([{"kind": "kozak", "traits": [], "id": 0}], "rozizd", "", false, 1)
	var cu: Dictionary = bc.our_squads()[0]
	var cav: Dictionary = bc.enemy_squads()[0]
	_check(cav["cav"], "роз'їзд — кіннота")
	bc._rout(cu)
	cav["center"] = cu["center"]; cav["order"] = "hold"
	var n0: int = bc.live_men(cu).size()
	for k in 10: bc._men(cu, 0.3)
	_check(bc.live_men(cu).size() < n0, "кіннота добиває утікачів: %d → %d" % [n0, bc.live_men(cu).size()])
	# хутір: що відкривають будівлі
	G.reset_save(); G.popups.clear(); _start_kitchen()
	var un0: Dictionary = G.pokhody.battle_unlocks()
	_check(not un0["strilci"] and not un0["kinnota"] and not un0["harmata"], "на початку з хутора — ні стрільців, ні кінноти, ні гармати")


## Дані з data/*.json: усі назви балансу відомі грі, числа доходять до коду з правильним типом.
func _data_tests() -> void:
	var BS = load("res://scripts/battle.gd")
	_check(G.load_balance().is_empty(), "balance.json: усі назви відомі грі")
	_check(BS.load_data(G._load_json("res://data/battle.json")).is_empty(), "battle.json: усі назви відомі бою")
	_check(typeof(G.START_TALERS) == TYPE_INT and typeof(G.khutir.KHAR_COSTS[0]) == TYPE_INT and typeof(G.chas.SHIFT_H) == TYPE_FLOAT, "баланс: цілі лишаються цілими, дробові — дробовими")
	_check(typeof(BS.CANNON_SHOTS) == TYPE_INT and typeof(BS.ENEMIES["zaloha"]["squad"]) == TYPE_INT and BS.ENEMIES.keys()[0] == "zaloha", "бій: типи й порядок ворогів з JSON")
	_check(G.kukhnia.RECIPES.has("yushka") and G.kukhnia.RECIPES.keys()[0] == "yushka", "рецепти з recipes.json")
	var old: int = G.yarmarok.HIRE_COST
	var tmp := "user://_bal_test.json"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	f.store_string('{"Найм": {"HIRE_COST": 33.0, "NOPE": 1}}')
	f.close()
	var unk: Array = G.load_balance(tmp)
	_check(G.yarmarok.HIRE_COST == 33 and typeof(G.yarmarok.HIRE_COST) == TYPE_INT and unk == ["NOPE"], "баланс: зміна в JSON доходить до гри, хибна назва помічена")
	G.yarmarok.HIRE_COST = old
	DirAccess.remove_absolute(tmp)


## Версії сейвів: старий сейв без нових полів підтягується міграцією, сейв з новішої гри не ламає нашу.
func _save_tests() -> void:
	var SM = load("res://scripts/save_migrations.gd")
	G.save_game()
	var d: Dictionary = _read_save()
	_check(int(d["version"]) == SM.VERSION and d.has("core") and d["systems"].has("rada"), "сейв пишеться з поточною версією %d: ядро й розділи систем" % SM.VERSION)
	# система без свого розділу (з'явилася після сейву) починає з нуля, решта — як була
	G.lykho.lyho = 30.0
	G.save_game()
	d = _read_save()
	var goal0: int = d["systems"]["podii"]["goal_index"]
	d["systems"].erase("lykho")
	_write_save(d)
	_check(G.load_game() and G.lykho.lyho == 0.0 and G.podii.goal_index == goal0, "нова система без розділу в сейві починає з нуля")
	# той самий стан у форматі версії 1 (усе пласко), ще й без полів, які з'явилися пізніше
	G.save_game()
	d = _read_save()
	var old: Dictionary = {"version": 1, "saved_real": d["saved_real"]}
	old.merge(d["core"])
	for k in d["systems"]:
		if k == "rada":
			old["rada"] = d["systems"]["rada"]
		else:
			old.merge(d["systems"][k])
	for k in ["shift_end", "season_idx", "lyho", "terrain_mods", "flags", "kitchen_recipe", "zahot_mode", "deeds_claimed"]:
		old.erase(k)
	for p in old["people"]:
		p.erase("mood"); p.erase("spouse"); p.erase("sex")
	old["rada"].erase("pending_appoint"); old["rada"].erase("envoy_acc")
	var n_people: int = old["people"].size()
	_write_save(old)
	var ok := G.load_game()
	_check(ok and G.people.size() == n_people and G.kukhnia.kitchen_recipe == "yushka" and G.people.all(func(p): return p["mood"] == "normal" and int(p["spouse"]) == -1) and G.rada.pending_appoint == [], "старий сейв (версія 1) підтягнуто міграціями до версії %d" % SM.VERSION)
	# сейв з новішої версії гри — не читаємо
	d["version"] = SM.VERSION + 1
	_write_save(d)
	_check(not G.load_game(), "сейв з новішої гри не завантажується")
	G.save_game()


func _read_save() -> Dictionary:
	var f := FileAccess.open(G.SAVE_PATH, FileAccess.READ)
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	return d


func _write_save(d: Dictionary) -> void:
	var w := FileAccess.open(G.SAVE_PATH, FileAccess.WRITE)
	w.store_string(JSON.stringify(d))
	w.close()


## Спорядження отаманів: що є з початку, як дістати, як діє в бою, що зберігається.
func _gear_tests() -> void:
	G.reset_save(); G.popups.clear()
	var S = G.sporiad
	var hero: Dictionary = G.people[0]
	var ostap: Dictionary = G.people[1]
	var petro: Dictionary = G.people[2]
	_check(S.is_unlocked("kozacka") and S.is_unlocked("shablia") and S.is_unlocked("synii") and not S.is_unlocked("mushket"), "з початку: рушниця й шабля, шабля й пістоль, синій жупан")
	_check(not S.equip(ostap, "mushket") and S.gear_of(ostap)["weapon"] == "kozacka", "чого нема — не вдягнеш")
	_check(S.craft_reason("mushket").begins_with("Треба"), "довгу рушницю кує лише кузня 2-го рівня: " + S.craft_reason("mushket"))
	# кошара є? шиємо кучму з вовни
	var ksh = G.khutir.first_of("koshara")
	if ksh == "":
		G.khutir._new_building("koshara", [3, 3], 1)
	G.res["wool"] = 100.0; G.talers = 500
	var t0: int = G.talers
	_check(S.craft("kuchma") and S.is_unlocked("kuchma") and G.talers == t0 - 20 and is_equal_approx(float(G.res["wool"]), 85.0), "кучму пошито з вовни за 20 талерів")
	_check(not S.craft("kuchma"), "вдруге не шиють — уже є")
	# червінці — лише вигляд
	G.chervintsi = 50
	_check(S.buy_cherv("karmazyn") and G.chervintsi == 30 and S.item("karmazyn").get("mods", {}).is_empty(), "кармазин за червінці, без переваги в силі")
	# ярмарок
	S.offers = ["misiurka"]
	var price: int = S.market_price("misiurka")
	t0 = G.talers
	_check(S.buy_market("misiurka") and G.talers == t0 - price and not "misiurka" in S.offers, "мисюрку куплено на ярмарку за %d тал." % price)
	G.yarmarok.refresh_market()
	_check(S.offers.size() <= S.MARKET_GEAR_N and S.offers.all(func(id): return not S.is_unlocked(id)), "на ярмарку — лише те, чого ще нема")
	# трофей
	var ch: float = S.TROPHY_CHANCE
	S.TROPHY_CHANCE = 1.0
	var tr: String = S.roll_trophy("zaloha")
	_check(tr in ["yatagan", "bork"] and S.is_unlocked(tr), "трофей після перемоги над залогою: " + tr)
	_check(S.roll_trophy("rozizd") == "", "у роз'їзду нема чого взяти")
	S.TROPHY_CHANCE = ch
	# кінь — лише козакам
	S.unlocked["kin"] = true
	_check(not S.equip(petro, "kin") and S.equip(ostap, "kin"), "коня й списа дають козакові, а не наймитові")
	S.unlocked["chervonyi"] = true
	S.equip(ostap, "kuchma")
	S.equip(ostap, "chervonyi")
	S.equip(hero, "misiurka")
	# бій бере спорядження
	var BS2 = load("res://scripts/battle.gd")
	var party: Array = [hero, ostap, petro]
	var bt = BS2.new()
	bt.setup(party, "zaloha", "", false, -1, {"weather": "clear", "unlocks": G.pokhody.battle_unlocks(), "gear": S.battle_gear(party)})
	var by := {}
	for sq in bt.our_squads():
		by[sq["pid"]] = sq
	var so: Dictionary = by[int(ostap["id"])]
	var sh: Dictionary = by[int(hero["id"])]
	var sp: Dictionary = by[int(petro["id"])]
	_check(so["utype"] == "kinnota" and so["cav"], "Остап із конем і списом — кіннота")
	_check(so.get("cloth", "") == "#a83226" and float(so["morale"]) >= 70.0 + 8.0 - 0.01, "червоний жупан фарбує ватагу, кучма додає духу")
	_check(float(sh["speed"]) < float(sp["speed"]) and float(sh["def"]) > 1.3 + 0.29, "мисюрка: захист вищий, ходять повільніше")
	# сейв
	G.save_game()
	G.load_game()
	var o2 = G.liudy.person_by_id(int(ostap["id"]))
	_check(G.sporiad.is_unlocked("kuchma") and G.sporiad.gear_of(o2)["weapon"] == "kin" and G.sporiad.gear_of(o2)["hat"] == "kuchma", "спорядження й відкриті речі зберігаються")
	_check(G.load_balance().is_empty(), "balance.json: назви спорядження відомі грі")


## Стрільба: звичайні — лише перша шеренга; стрільці (rank_fire) — шеренгами по черзі, вогонь густіший.
func _rank_fire_tests() -> void:
	var BS = load("res://scripts/battle.gd")
	var res := {}
	for ut in ["kozaky", "strilci"]:
		seed(5)
		var b = BS.new()
		b.setup([{"kind": "kozak", "traits": [], "id": 0, "name": "А"}], "zaloha", "", false, 1,
			{"weather": "clear", "unlocks": {"strilci": true}, "gear": {0: {"utype": ut, "mods": {}, "wmods": {}, "cloth": ""}}})
		var us: Dictionary = b.our_squads()[0]
		var en: Dictionary = b.enemy_squads()[0]
		en["center"] = Vector2(us["center"]) + Vector2(0, -100); b._place(en)
		var ce: int = b.cols_eff(us)
		var front: Array = b.live_men(us).slice(0, ce)
		var shots := 0
		for i in 200:
			var c0: int = b.shot_count
			b._shoot(us, 0.05)
			shots += b.shot_count - c0
			b.t += 0.05; b._land_pending()
		var fired_back := false
		for m in b.live_men(us).slice(ce):
			if int(m["ammo"]) < int(b.UTYPES[ut]["ammo"]):
				fired_back = true
		var kneel: int = b.live_men(us).filter(func(m): return float(m.get("kneel", 0.0)) > 0.0).size()
		res[ut] = [shots, fired_back, kneel]
	_check(not res["kozaky"][1], "козаки стріляють лише першою шеренгою")
	_check(res["strilci"][1] and res["strilci"][0] > res["kozaky"][0] * 2, "стрільці — шеренгами по черзі: %d пострілів за 10 с проти %d" % [res["strilci"][0], res["kozaky"][0]])
	_check(res["strilci"][2] > 0 and res["kozaky"][2] == 0, "стрільці присідають заряджати (%d), козаки — ні" % res["strilci"][2])


## Перебудова строю: при розвороті кругом бійці не перебігають з краю на край,
## а займають найближчі місця; рушають плавно, а не стрибком на повну швидкість.
func _formation_tests() -> void:
	var BS = load("res://scripts/battle.gd")
	seed(3)
	var b = BS.new()
	b.setup([{"kind": "kozak", "traits": [], "id": 0, "name": "А"}], "zaloha", "", false, 1, {"weather": "clear"})
	b.begin()
	var us: Dictionary = b.our_squads()[0]
	for m in b.live_men(us):
		m["_t0"] = Vector2(m["pos"])
	us["face"] = -Vector2(us["face"])
	us["order"] = "hold"
	b._men(us, 0.05)
	var v0 := 0.0
	for m in b.live_men(us):
		v0 = maxf(v0, Vector2(m["vel"]).length())
	for i in 100:
		b._men(us, 0.05)
	var far := 0.0
	for m in b.live_men(us):
		far = maxf(far, (Vector2(m["pos"]) - Vector2(m["_t0"])).length())
	_check(far < b.SP * 2.5, "розворот кругом: ніхто не перебігає через стрій (макс. %.0f)" % far)
	_check(v0 < 8.0, "бійці рушають плавно (перший крок %.1f)" % v0)
	# хтось упав у передній шеренці — на його місце стає задній, а не зсувається вся шеренга
	var ce: int = b.cols_eff(us)
	var lm: Array = b.live_men(us)
	var gap: Vector2 = b.slot(us, ce / 2, lm.size())
	var victim: Dictionary = lm[ce / 2]
	victim["down"] = true
	for m in lm:
		m["_t0"] = Vector2(m["pos"])
	b._refresh(us)
	var moved := 0
	for i in 60:
		b._men(us, 0.05)
	for m in b.live_men(us):
		if (Vector2(m["pos"]) - Vector2(m["_t0"])).length() > b.SP * 0.6:
			moved += 1
	var filled := false
	for m in b.live_men(us):
		if (Vector2(m["pos"]) - gap).length() < b.SP * 0.5:
			filled = true
	_check(filled and moved <= b.live_men(us).size() / 2, "місце полеглого займає сусід ззаду (зрушили %d з %d)" % [moved, b.live_men(us).size()])


## Режим бігу (R): ватага бігає на всі накази, доки не вимкнути; без нього — кроком.
func _run_mode_tests() -> void:
	var BS = load("res://scripts/battle.gd")
	var b = BS.new()
	b.setup([{"kind": "kozak", "traits": [], "id": 0, "name": "А"}], "zaloha", "", false, 1, {"weather": "clear"})
	b.begin()
	var us: Dictionary = b.our_squads()[0]
	b.order_move(us["id"], Vector2(us["center"]) + Vector2(50, 0))
	var walk: bool = not us["run"]
	b.set_run_mode(us["id"], true)
	var now_runs: bool = us["run"]
	b.order_move(us["id"], Vector2(us["center"]) + Vector2(-50, 0))
	var keeps: bool = us["run"]
	b.order_attack(us["id"], b.enemy_squads()[0]["id"])
	var attack_runs: bool = us["run"]
	b.set_run_mode(us["id"], false)
	b.order_move(us["id"], Vector2(us["center"]) + Vector2(0, 30))
	_check(walk and now_runs and keeps and attack_runs and not us["run"], "біг (R): вмикається одразу, тримається на нових наказах, вимикається")
