extends Node
## Прогін логіки хутора без UI. Запуск: відкрити tests/test_runner.tscn і F6 (або headless).

## Екземпляр будівлі певного типу (перший).
func S(t: String) -> String:
	return G.first_of(t)


## Почати будувати: відбудувати руїну або поставити нову на першому вільному місці.
func _build(t: String) -> void:
	G.res["wood"] = maxf(G.res["wood"], 300.0)
	var b := G.first_of(t)
	if b != "" and G.buildings[b]["level"] == 0:
		G.talers = maxi(G.talers, G.build_cost(b))
		G.start_build(b)
		return
	G.talers = maxi(G.talers, int(G.BUILD[t]["cost"][0]))
	for y in G.GRID.y:
		for x in G.GRID.x:
			if G.place_reason(t, Vector2i(x, y)) == "":
				G.place_building(t, Vector2i(x, y))
				return


## Хутір як після навчання: ставок і кухня відбудовані, Одарка куховарить.
func _start_kitchen() -> void:
	G.buildings[S("stavok")]["level"] = 1
	G.buildings[S("kukhnia")]["level"] = 1
	G.flags["kitchen_intro"] = true
	G.assign(int(G.people[3]["id"]), S("kukhnia"))


func _check(cond: bool, what: String) -> void:
	print(("OK   " if cond else "FAIL ") + what)

func _ready() -> void:
	G.reset_save()
	G.popups.clear()
	G.speed = 0.0  # вимикаємо _process
	_check(G.people.size() == 4 and G.spouse_of(G.people[1]) == G.people[3], "старт: 4 людини, Остап з Одаркою")
	_check(G.buildings[S("kukhnia")]["level"] == 0 and G.build_block_reason(S("kukhnia")).begins_with("Спершу потрібне джерело їжі"), "кухня — руїна, без ставка не відбудуєш")
	_check(G.recipe_reason("khlib") != "", "хліб недоступний: %s" % G.recipe_reason("khlib"))
	_build("stavok")
	_check(G.buildings[S("stavok")]["build_until"] > 0.0, "ставок будується")
	G.advance(3 * 60)
	_check(G.buildings[S("stavok")]["level"] == 1, "ставок збудовано")
	G.claim_goal()
	G.assign(int(G.people[1]["id"]), S("stavok"))
	G.assign(int(G.people[0]["id"]), S("stavok"))
	_check(G.workers(S("stavok")).size() == 2 and G.goal_done(), "на ставку люди, завдання виконано")
	G.claim_goal()
	print("     ставок: %.1f риби/год" % G.building_rate(S("stavok")))
	G.advance(3600 * 2)
	var n := G.collect(S("stavok"))
	_check(n > 0 and G.goal_done(), "зібрано риби: %d, завдання «5 риби» виконано" % n)
	G.claim_goal()
	_check(G.build_block_reason(S("kukhnia")) == "", "після ставка кухню можна відбудувати")
	G.popups.clear()
	_build("kukhnia")
	G.advance(4 * 60)
	_check(G.buildings[S("kukhnia")]["level"] == 1 and G.goal_done(), "кухню відбудовано")
	_check(G.popups.filter(func(p): return p.get("title", "") == "Кухня ожила").size() == 1, "Сірко пояснив кухню")
	G.claim_goal()
	G.assign(int(G.people[3]["id"]), S("kukhnia"))
	_check(G.goal_done(), "кухаря поставлено")
	G.claim_goal()
	G.talers += 200
	_build("lisopylka")
	_check(S("lisopylka") != "" and G.forest_mult(S("lisopylka")) > 0.0, "лісопилка біля лісу: ×%.2f" % G.forest_mult(S("lisopylka")))
	G.advance(11 * 60)
	_check(G.goal_done(), "завдання «лісопилка» виконано")
	G.claim_goal()
	_build("pole")
	G.advance(15 * 60)
	_check(G.recipe_reason("khlib") == "", "з полем хліб доступний")
	G.claim_goal()
	G.assign(int(G.people[2]["id"]), S("pole"))
	G.advance(3600 * 3)
	G.collect(S("pole"))
	_check(G.goal_done(), "завдання «5 зерна»: %s" % str(G.goal_progress(G.current_goal())))
	G.claim_goal()
	G.sell("fish", 40)
	G.res["honey"] = 30; G.sell("honey", 10)
	_check(G.goal_done(), "вторговано 50: %s" % str(G.goal_progress(G.current_goal())))
	G.claim_goal()
	G.hire(0); G.hire(0)
	_check(G.people.size() == 6, "найняли двох")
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
			if p["type"] == "customs":
				print("     митниця: ", G.resolve_customs(int(p["exp"]), int(p["idx"]), "pay").left(60))
		G.popups = G.popups.filter(func(p): return p["type"] != "event" and p["type"] != "customs")
		guard += 1
	_check(G.stats["expeditions"]["trade"] == 1 and G.res["salt"] > 0, "валка повернулася з сіллю, талери=%d, сіль=%d" % [G.talers, int(G.res["salt"])])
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
			if p["type"] == "battle":
				print("     бій (%s): " % p["enemy"], G.auto_battle(int(p["exp"]), "zasidka").replace("\n", " | ").left(140))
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
		if p["kind"] == "hero": G.assign(int(p["id"]), S("stavok"))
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
	G.assign(int(vz["id"]), S("stavok"))
	_check(vz["job"] == "", "ворожку не можна поставити на роботу")
	# їдять з тоні, коли комора порожня
	G.reset_save(); G.popups.clear(); _start_kitchen()
	_build("stavok"); G.advance(200)
	G.assign(int(G.people[1]["id"]), S("stavok"))
	G.advance(3600 * 3)
	G.res["fish"] = 0; G.res["grain"] = 0; G.res["kharch"] = 0
	for p in G.people: if p["job"] == S("kukhnia"): G.assign(int(p["id"]), "")
	var lad1 := G.lad
	G.advance(3600)
	_check(G.eating_raw and G.lad > lad1 - 2.0, "без харчу їдять сировину з тоні: лад %.1f -> %.1f" % [lad1, G.lad])
	# кухня
	G.reset_save(); G.popups.clear(); _start_kitchen()
	_check(G.buildings[S("kukhnia")]["level"] == 1 and G.workers(S("kukhnia")).size() == 1, "кухня з кухарем на старті")
	G.res["fish"] = 50; G.res["kharch"] = 0
	G.advance(3600 * 2)
	_check(G.res["kharch"] > 0.5 and G.res["fish"] < 50, "юшка: риба -> харч (харч %.1f, риба %.1f)" % [G.res["kharch"], G.res["fish"]])
	_check(G.recipe_reason("kulish") == "нема поля", "куліш без поля недоступний")
	_build("pole"); G.advance(15 * 60)
	G.set_recipe("kulish"); G.res["fish"] = 30; G.res["grain"] = 30
	var g0: float = G.res["grain"]
	G.advance(3600)
	_check(G.res["grain"] < g0 and G.diet == "kulish" and G.lad_target() > G.LAD_BASE, "куліш бере і рибу, і зерно, лад-ціль %.0f" % G.lad_target())
	var r_k: float = G.diet_mult()
	_check(absf(r_k - 1.15) < 0.001, "куліш у господині: робота ×%.2f" % r_k)
	G.set_recipe("korzhi")
	_check(G.kitchen_recipe == "kulish", "медові коржі закриті на 1 рівні кухні")
	# одна кухня годує десятьох
	G.reset_save(); G.popups.clear(); _start_kitchen()
	while G.people.size() < 10:
		var np: Dictionary = G.people[0].duplicate(true)
		np["id"] = 900 + G.people.size(); np["job"] = ""; np["slot"] = ""
		G.people.append(np)
	G.res["fish"] = 200; G.res["kharch"] = 0
	G.advance(3600 * 6)
	_check(not G.eating_raw and not G.starving and G.diet == "yushka", "одна кухня годує 10 людей (харч %.1f, риба %.1f)" % [G.res["kharch"], G.res["fish"]])
	_check(G.res["kharch"] <= 10 * G.KITCHEN_BUFFER_H + 1.0, "кухня не переводить усю рибу в харч (харч %.1f)" % G.res["kharch"])
	# заготівля
	G.talers = 999; G.vplyv = 40
	_build("zahotivlia"); G.advance(31 * 60)
	G.assign(int(G.people[0]["id"]), S("zahotivlia"))
	G.res["fish"] = 40; G.res["pryp"] = 0
	G.advance(3600)
	_check(G.res["pryp"] < 0.01, "заготівля не сушить, поки не скажеш")
	G.set_zahot_mode("taranya"); G.advance(3600 * 2)
	_check(G.res["pryp"] > 1.0, "тараня сушиться: припасів %.1f" % G.res["pryp"])
	for p in G.people: G.assign(int(p["id"]), "")
	G.res["honey"] = 20; G.res["pryp"] = 10
	_check(G.expedition_reason("trade", 2).begins_with("Бракує припасів"), "похід вимагає припасів: %s" % G.expedition_reason("trade", 2))
	# зміни, настрій, утома
	G.reset_save(); G.popups.clear(); _start_kitchen()
	_build("stavok"); G.advance(200)
	var hero = G.people[0]
	G.assign(int(hero["id"]), S("stavok"))
	var sn := G.shift_no
	G.advance(G.SHIFT_H * 3600 + 10)
	_check(G.shift_no == sn + 1, "нова зміна: №%d" % G.shift_no)
	var moods := {}
	G.assign(int(G.people[1]["id"]), S("stavok"))
	for i in 20:
		G.advance(G.SHIFT_H * 3600)
		for p in G.people: moods[p["mood"]] = true
	_check(moods.size() >= 3, "настрої трапляються різні: %s" % str(moods.keys()))
	G.assign(int(G.people[1]["id"]), "")
	_check(hero["slot"] == "base" and hero["streak"] == 0 and G.work_mult(hero, S("stavok")) == G.trait_mult(hero, S("stavok")), "основне місце: без утоми й настрою (×%.2f)" % G.work_mult(hero, S("stavok")))
	var ost = G.people[1]
	G.assign(int(ost["id"]), S("stavok"))
	_check(ost["slot"] == "base" and hero["slot"] == "extra", "рибалка займає основне місце, господар переходить на додаткове")
	G.assign(int(ost["id"]), ""); G.assign(int(hero["id"]), S("stavok")); G.assign(int(ost["id"]), S("stavok"))
	ost = hero
	for i in 6: G.advance(G.SHIFT_H * 3600)
	_check(ost["streak"] >= 5 and G.fatigue_mult(ost, S("stavok")) < 1.0, "додаткове місце втомлює: змін %d, ×%.1f" % [ost["streak"], G.fatigue_mult(ost, S("stavok"))])
	_check(G.fatigue_mult(hero, S("pole")) == 1.0, "інша робота без утоми")
	G.assign(int(G.people[2]["id"]), "")
	G.auto_shift(S("stavok"))
	_check(G.workers_in(S("stavok"), "extra").size() == 1, "«Розставити на зміну» заповнює додаткові місця")
	G.assign(int(hero["id"]), ""); G.advance(G.SHIFT_H * 3600)
	_check(hero["streak"] == 0, "відпочив: утома скинута, настрій %s" % hero["mood"])
	# події під час гри
	G.reset_save(); G.popups.clear(); _start_kitchen()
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
	# розміщення на сітці
	G.reset_save(); G.popups.clear(); _start_kitchen()
	_check(G.buildings.size() == 4 and G.T(S("stavok")) == "stavok", "старт: хата, комора, кухня й руїна ставка на сітці")
	_check(G.place_reason("stavok", Vector2i(10, 4)) != "", "ставок не можна посеред степу: %s" % G.place_reason("stavok", Vector2i(10, 4)))
	_check(G.place_reason("pole", Vector2i(11, 3)) == "", "поле на ріллі можна")
	_check(G.place_reason("hata", Vector2i(11, 3)) != "", "хату на ріллі не можна: %s" % G.place_reason("hata", Vector2i(11, 3)))
	_check(G.place_reason("hata", Vector2i(7, 8)) == "Місце зайняте", "на зайняте місце не можна")
	G.talers = 2000; G.res["wood"] = 500
	_check(G.new_build_reason("pasika") != "", "пасіка ще закрита: %s" % G.new_build_reason("pasika"))
	var h2 := G.place_building("hata", Vector2i(3, 3))
	_check(h2 == "", "другу хату молодому козаку не можна: %s" % G.new_build_reason("hata"))
	G.vplyv = 40
	h2 = G.place_building("hata", Vector2i(3, 3))
	_check(h2 != "", "господар ставить другу хату")
	G.advance(25 * 60)
	_check(G.housing() == 12, "дві хати: %d місць" % G.housing())
	var p2 := G.place_building("pole", Vector2i(11, 3))
	G.advance(15 * 60)
	G.assign(int(G.people[0]["id"]), p2)
	_check(G.workers(p2).size() == 1 and G.building_rate(p2) > 0.0, "люди працюють на новому полі")
	# перенесення старого сейву (будівлі за типами)
	G.reset_save(); G.popups.clear(); _start_kitchen()
	var old := {}
	for bt in G.BUILD:
		old[bt] = {"level": 0, "ready": 0.0, "build_until": 0.0, "build_to": 0}
	old["hata"]["level"] = 2; old["komora"]["level"] = 1; old["kukhnia"]["level"] = 1
	old["stavok"]["level"] = 1; old["stavok"]["ready"] = 12.0; old["pole"]["level"] = 1
	G.buildings = old
	G.people[0]["job"] = "stavok"; G.people[2]["job"] = "kukhnia"
	G._migrate_buildings()
	var st := G.first_of("stavok")
	_check(st != "" and G.buildings[st]["level"] == 1 and G.buildings[st]["ready"] == 12.0, "старий сейв: ставок перенесено з готовою рибою")
	_check(G.people[0]["job"] == st and G.T(G.people[2]["job"]) == "kukhnia", "старий сейв: люди лишились на своїх роботах")
	_check(G.max_level("hata") == 2 and G.first_of("pole") != "" and G.first_of("pasika") == "", "старий сейв: рівні збережено, незбудоване не з'явилось")
	# характерник і корчування
	G.reset_save(); G.popups.clear(); _start_kitchen()
	var forest := Vector2i(-1, -1)
	var grass := Vector2i(-1, -1)
	for y in G.GRID.y:
		for x in G.GRID.x:
			var c := Vector2i(x, y)
			if G.occupied_by(c) != "":
				continue
			if forest.x < 0 and G.terrain_at(c) == "t": forest = c
			if grass.x < 0 and G.terrain_at(c) == "." and x > 2 and y > 2: grass = c
	G.chervintsi = 100
	_check(G.khar_cost() == 5, "характерник уперше коштує 5")
	_check(G.terraform(grass, "w") and G.terrain_at(grass) == "w" and G.chervintsi == 95, "характерник викопав ставок")
	_check(G.khar_cost() == 15, "удруге дорожче: %d" % G.khar_cost())
	_check(G.place_reason("stavok", grass + Vector2i(1, 0)) == "" or G.place_reason("stavok", grass + Vector2i(1, -1)) == "" or G.place_reason("stavok", grass + Vector2i(-2, 0)) == "", "біля нової води можна ставити ставок")
	_check(not G.terraform(Vector2i(G.buildings[G.first_of("hata")]["cell"][0], G.buildings[G.first_of("hata")]["cell"][1]), "w"), "під будівлею землю не міняють")
	G.talers = 100
	G.start_clearing(forest)
	_check(G.talers == 60 and G.clearing.size() == 1, "корчування почалось")
	G.advance(3600 * 25)
	_check(G.terrain_at(forest) == "." and G.clearing.is_empty(), "за добу ліс розкорчували")
	G.save_game(); G.terrain_mods = {}; G.load_game()
	_check(G.terrain_at(forest) == "." and G.terrain_at(grass) == "w" and G.khar_used == 1, "змінена земля зберігається")
	# шляхи й митниці
	G.reset_save(); G.popups.clear(); _start_kitchen()
	_check(G.route_reason("kuchmanskyi") != "" and G.route_reason("solonyi") == "", "Кучманський шлях закритий для молодого козака")
	G.res["honey"] = 30; G.res["pryp"] = 100
	G.hire(0); G.hire(0)
	var free_n: int = G.free_people().filter(func(p): return G.can_go(p)).size()
	G.start_expedition("trade", 2, "solonyi")
	_check(G.expeditions.size() == 1 and G.expeditions[0]["customs"].size() == 1, "валка з однією митницею (вільних було %d)" % free_n)
	var got_customs := false
	var g2 := 0
	while not G.expeditions.is_empty() and g2 < 100:
		G.advance(1800)
		for p in G.popups:
			if p["type"] == "customs":
				got_customs = true
				var m0: float = G.expedition_by_id(int(p["exp"]))["mult"]
				G.resolve_customs(int(p["exp"]), int(p["idx"]), "pay")
				_check(absf(G.expedition_by_id(int(p["exp"]))["mult"] - m0 * 0.85) < 0.001, "мито забирає 15%")
			if p["type"] == "event":
				G.resolve(p["event"], 0, int(p.get("exp", -1)))
		G.popups = G.popups.filter(func(p): return p["type"] != "event" and p["type"] != "customs")
		g2 += 1
	_check(got_customs and G.expeditions.is_empty(), "митниця зупинила валку, а після рішення вона повернулась")
	# сіль у заготівлі
	G.reset_save(); G.popups.clear(); _start_kitchen()
	G.talers = 999; G.vplyv = 40
	_build("zahotivlia"); G.advance(31 * 60)
	G.assign(int(G.people[0]["id"]), S("zahotivlia"))
	G.set_zahot_mode("taranya")
	G.set_recipe("khlib"); G.res["grain"] = 100
	G.res["fish"] = 40; G.res["salt"] = 10; G.res["pryp"] = 0
	var f0: float = G.res["fish"]
	G.advance(3600)
	var used: float = f0 - G.res["fish"]
	_check(G.res["pryp"] > used * 1.9 and G.res["salt"] < 10, "тараня з сіллю: риби %.1f -> припасів %.1f" % [used, G.res["pryp"]])
	# пари
	G.reset_save(); G.popups.clear(); _start_kitchen()
	var w_hero = G.people[0]
	var w_ostap = G.people[1]
	var w_odarka = G.people[3]
	var lt0 := G.lad_target()
	_check(G.couples_home() == 1 and lt0 >= G.LAD_BASE + 2.0, "пара вдома піднімає лад: %.0f" % lt0)
	_check(not G.can_go_kind(w_odarka, "war") and G.can_go_kind(G.people[2], "war"), "жінки на війну не йдуть")
	G.talers = 500; G.res["honey"] = 50
	_check(G.send_svaty(int(w_hero["id"])) and G.spouse_of(w_hero) != null and G.people.size() == 5, "свати привели дружину господареві")
	var w_wife = G.spouse_of(w_hero)
	_check(w_wife["sex"] == "f" and w_wife["kind"] == "druzhyna", "дружина — жінка з родини")
	# чекає з дороги і жалоба
	G.assign(int(w_ostap["id"]), "")
	w_ostap["away"] = true
	_check(G.family_mult(w_odarka) < 1.0, "Одарка чекає Остапа: ×%.1f" % G.family_mult(w_odarka))
	w_ostap["away"] = false
	var lad_b := G.lad
	G._person_gone(w_ostap, true); G.people.erase(w_ostap)
	_check(G.grieving(w_odarka) and G.is_single(w_odarka) and G.lad < lad_b, "загибель чоловіка: жалоба й лад падає")
	G.res["fish"] = 300; G.res["grain"] = 300
	G.advance(3600 * 49)
	_check(not G.grieving(w_odarka), "жалоба минає")
	# весілля двох вільних
	var w_petro = G.people[1] if G.people[1]["name"].begins_with("Петро") else G.people[2]
	G.talers = 100; G.res["honey"] = 20
	_check(G.marry(int(w_petro["id"]), int(w_odarka["id"])) and G.spouse_of(w_petro) == w_odarka, "весілля Петра й Одарки")
	G.save_game(); G.load_game()
	_check(int(G.person_by_id(int(w_petro["id"]))["spouse"]) == int(w_odarka["id"]), "пари зберігаються")
	var fem := 0
	for i in 40:
		if G.make_person("naimyt")["sex"] == "f": fem += 1
	_check(fem > 5 and fem < 30, "на ярмарку наймаються й жінки (%d з 40)" % fem)
	# дерево
	G.reset_save(); G.popups.clear(); _start_kitchen()
	_check(G.res["wood"] == 30.0, "на старті 30 дерева")
	G.talers = 999; G.res["wood"] = 5
	_check(G.build_block_reason(S("stavok")).begins_with("Бракує дерева"), "без дерева не будують: %s" % G.build_block_reason(S("stavok")))
	_check(G.new_build_reason("lisopylka") == "", "лісопилка не потребує дерева")
	var lis_cell := Vector2i(-1, -1)
	var far_cell := Vector2i(-1, -1)
	for y in G.GRID.y:
		for x in G.GRID.x:
			var c := Vector2i(x, y)
			if G.place_reason("lisopylka", c) == "" and lis_cell.x < 0: lis_cell = c
			if G.place_reason("lisopylka", c) == "Лісопилку треба ставити біля лісу" and far_cell.x < 0: far_cell = c
	_check(lis_cell.x >= 0 and far_cell.x >= 0, "лісопилку ставлять лише біля лісу")
	var lp := G.place_building("lisopylka", lis_cell)
	G.advance(11 * 60)
	G.assign(int(G.people[2]["id"]), lp)
	var w0: float = G.res["wood"]
	G.advance(3600 * 3)
	G.collect(lp)
	_check(G.res["wood"] > w0, "лісопилка дає дерево: %.0f -> %.0f" % [w0, G.res["wood"]])
	G.chervintsi = 50
	var gc := Vector2i(-1, -1)
	for y in range(3, G.GRID.y):
		for x in range(3, G.GRID.x):
			var c := Vector2i(x, y)
			if gc.x < 0 and G.terrain_at(c) == "." and G.occupied_by(c) == "": gc = c
	_check(G.terraform(gc, "t") and G.terrain_at(gc) == "t", "характерник виростив ліс")
	# наповнити одразу за червінці
	G.reset_save(); G.popups.clear(); _start_kitchen()
	_build("stavok"); G.advance(3 * 60)
	G.assign(int(G.people[1]["id"]), S("stavok"))
	G.collect(S("stavok"))
	G.chervintsi = 20
	var fc := G.fill_cost(S("stavok"))
	_check(fc >= 1 and fc <= 8, "наповнити порожній ставок: %d червінців" % fc)
	G.fill_now(S("stavok"))
	_check(G.chervintsi == 20 - fc and G.buildings[S("stavok")]["ready"] >= G.ready_cap(S("stavok")) - 0.01, "ставок наповнено одразу")
	_check(G.fill_reason(S("stavok")) == "Уже повно, збирай", "повний ставок не наповнюють")
	_check(G.fill_reason(S("kukhnia")) != "", "кухню не наповнюють")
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
		if not ResourceLoader.exists("res://assets/portraits/%s.png" % G.portrait_key(p)): ok_p = false
	_check(ok_p, "у кожного на старті є портрет")
	var cand: Dictionary = G.make_person("naimyt", "f")
	var k_single := G.portrait_key(cand)
	G.talers = 200; G.hire(0)
	var hired = G.people[-1]
	var odarka_key := G.portrait_key(G.people[3])
	_check(odarka_key.ends_with("_m") and k_single.ends_with("_s"), "заміжня в очіпку, неодружена у вінку")
	var c0: Dictionary = G.market["candidates"][0]
	var face_before := G.portrait_key(c0)
	G.hire(0)
	_check(G.portrait_key(G.people[-1]) == face_before, "після найму обличчя те саме, що на ярмарку")
	# рада: старшина, кандидати, ролі, угоди, підкуп, обіцянки, посади, честь
	G.reset_save(); G.popups.clear(); _start_kitchen()
	_check(G.kurens.size() == 10 and G.npcs.size() == 12 and G.posts["kosh"] != "" and G.phase() == "between", "рада: 10 куренів, 12 старшин, кошовий є, між виборами")
	_check(G.sway_reason("irkliiv", "talk").begins_with("Кампанія"), "між виборами курені не агітують")
	# висування
	G.election_at = G.clock + G.CAMPAIGN_H * 3600.0 - 10.0
	G.advance(60)
	_check(G.nominated and G.candidates.size() >= 2 and G.phase() == "campaign", "висування: кандидатів %d" % G.candidates.size())
	var r_c0: String = G.candidates[0]
	_check(G.sway_reason("irkliiv", "talk") == "Спершу обери, за кого ти", "без ролі курені не схиляють")
	# спонсор з угодою
	G.talers = 1000; G.res["honey"] = 50; G.vplyv = 100
	G.sponsor(r_c0, 150, "duty")
	_check(G.stance["kind"] == "sponsor" and G.npc_by_id(r_c0)["funds"] >= 150 and G.talers == 850, "фінансуєш кандидата з угодою")
	_check(G.endorse_reason(r_c0) != "" and G.candidate_reason() != "", "одна роль на цикл")
	G.sponsor(r_c0, 50, "post")
	_check(G.stance["paid"] == 200 and G.stance["deal"] == "duty", "можна докинути тому самому, угода та сама")
	# схилити курінь за свого
	var r_kk = G.kuren_by_id("pashkiv")
	G.sway("pashkiv", "treat")
	_check(r_kk["cand"] == r_c0 and int(r_kk["strength"]) > 0, "пригощений курінь за твого кандидата")
	_check(G.sway_reason("pashkiv", "talk").begins_with("Курінь ще пам'ятає"), "раз на добу на курінь")
	_check(G.sway_reason("irkliiv", "promise") == "Посади обіцяє лише сам кандидат", "спонсор посад не обіцяє")
	# підкуп: з ризиком скандалу
	var r_scandals := 0
	for i in 40:
		G.talers = 1000
		var r_k2 = G.kurens[i % 10]
		r_k2["cool_until"] = 0.0
		var r_h0 := G.honor
		G.sway(r_k2["id"], "bribe")
		if G.honor < r_h0:
			r_scandals += 1
		G.honor = 50.0
	_check(r_scandals > 3 and r_scandals < 20, "підкуп часом викривають: %d з 40" % r_scandals)
	# чесний виконує угоду
	G.popups.clear()
	G.npc_by_id(r_c0)["trait"] = "chesnyi"
	for k in G.kurens:
		k["cand"] = r_c0; k["strength"] = 90
	G.hold_election()
	_check(G.posts["kosh"] == r_c0 and G.duty() == 0.0 and not G.nominated, "чесний переміг і дав пільгу на мито")
	_check(G.election_at > G.clock + (G.YEAR_H - 1) * 3600.0, "наступна рада через рік гри")
	# підступний може не виконати
	var r_broken := 0
	for i in 30:
		G.duty_free_until = 0.0
		G.election_at = G.clock + 1.0; G.nominate()
		var r_cc: String = G.candidates[0]
		G.npc_by_id(r_cc)["trait"] = "pidstupnyi"
		G.talers = 500; G.honor = 60.0
		G.sponsor(r_cc, 50, "duty")
		for k in G.kurens:
			k["cand"] = r_cc; k["strength"] = 90
		G.popups.clear()
		G.hold_election()
		if G.duty_free_until <= G.clock:
			r_broken += 1
	_check(r_broken > 8 and r_broken < 28, "підступний не дотримав слова %d з 30" % r_broken)
	# сам кандидат, обіцянки, перемога й призначення
	G.popups.clear()
	G.election_at = G.clock + 1.0; G.nominate()
	G.vplyv = 500; G.talers = 2000; G.res["honey"] = 100
	G.set_my_party("volia")
	G.become_candidate()
	_check(G.candidate and G.stance["kind"] == "self", "висунувся сам")
	G.sway("irkliiv", "promise")
	G.sway("kaniv", "promise")
	_check(G.promises_made() == 2, "дві обіцянки посад")
	for k in G.kurens:
		k["cand"] = "player"; k["strength"] = 90
	G.popups.clear()
	G.hold_election()
	_check(G.is_kosh and G.kosh_party == "volia" and G.pending_appoint.size() == 5, "тебе обрали кошовим, треба роздати 5 посад")
	var r_hb := G.honor
	G.appoint("suddia", "otaman:irkliiv")
	var r_opts := G.appoint_options()
	for p in G.pending_appoint.duplicate():
		for o in G.appoint_options():
			if not o.begins_with("otaman:"):
				G.appoint(p, o)
				break
	_check(G.pending_appoint.is_empty() and G.honor < r_hb + 5.0 and G.kuren_by_id("kaniv")["grudge"], "одну обіцянку виконав, другу порушив — честь і образа")
	# наказ кошового
	G.talers = 0
	G.issue_decree("podatok")
	_check(G.talers == 150 and G.decree_reason() != "", "наказ: податок, раз на сезон")
	G.issue_decree("pokhid")
	_check(G.decree["id"] == "podatok", "другий наказ за сезон не діє")
	# посади: купівля, влада
	G.posts["kosh"] = G.npcs[0]["id"]; G._sync_flags()
	G.npcs[0]["trait"] = "zhadibnyi"; G.npcs[0]["rel"] = 0
	G.talers = 1000
	var r_pr := G.buy_post_price("pysar")
	G.buy_post("pysar")
	_check(G.has_post("pysar") and r_pr < int(G.SICH["posts"]["pysar"]["price"]), "у жадібного кошового купив посаду писаря дешевше: %d" % r_pr)
	G.posts["oboz"] = "player"
	_check(G.supplies_need("trade", 2, "solonyi") < int(ceil(2 * 24 * G.FOOD_PER_PERSON_H)), "обозний: припасів менше")
	G.npcs[0]["trait"] = "chesnyi"
	_check(G.buy_post_reason("osavul").ends_with("посадами не торгує"), "чесний посад не продає")
	G.save_game(); G.load_game()
	_check(G.has_post("pysar") and G.npcs.size() == 12 and G.honor >= 0.0, "рада зберігається")
	# лихо: знаки, біди, каплиця
	G.reset_save(); G.popups.clear(); _start_kitchen()
	_check(G.lyho == 0.0 and G.lyho_signs().is_empty(), "на старті лиха нема")
	G.add_lyho(65)
	_check(G.lyho_signs().size() == 3 and G.honey_mult() < 1.0 and G.lyho_lad() < 0.0, "лихо 65: вороння, собаки й мед, туман")
	var lx_ok := false
	for le in G.lad_explain():
		if String(le[0]).begins_with("над хатою"): lx_ok = true
	_check(lx_ok, "знаки видно в поясненні ладу")
	var mis := 0
	for i in 200:
		G.lyho = 90.0
		G.popups.clear()
		G._misfortune()
		if G.lyho < 90.0: mis += 1
	_check(mis == 200, "біда трапляється й трохи розряджає лихо")
	var w_sick = G.people[1]
	w_sick["sick_until"] = G.clock + 3600.0
	_check(G.work_mult(w_sick, S("stavok")) == 0.0, "хворий не працює")
	w_sick["sick_until"] = 0.0
	G.lyho = 40.0
	G.talers = 999; G.res["wood"] = 999
	_build("kaplytsia"); G.advance(21 * 60)
	_check(G.max_level("kaplytsia") == 1, "каплицю збудовано")
	var l0 := G.lyho
	G.flags["raw_notice"] = true
	G.res["fish"] = 300
	G.advance(3600 * 24 * 3)
	_check(G.lyho <= l0 - 3 * (G.LYHO_DECAY_DAY + G.KAPLYTSIA_DECAY_DAY) + 0.01 or G.lyho < l0 - 5.0, "каплиця розвіює лихо: %.1f -> %.1f" % [l0, G.lyho])
	G.lyho = 0.0
	var kg := G.event_by_id("kurgan")
	G.apply_effects({"lyho": 20})
	_check(G.lyho == 20.0, "курган додає лиха (приховано)")
	# події ради між виборами
	G.kosh_party = "moskva"
	_check("garnizon" in G.pevent_pool(), "московський кошовий — гарнізон у пулі подій")
	var t0 := G.talers
	G.resolve_pevent("garnizon", "a")
	_check(G.talers == t0 - 60, "пустив гарнізон: −60 тал.")
	var hb2 := G.honor
	G.resolve_pevent("khan", "b")
	_check(G.honor > hb2, "повернув ханські дарунки — честь вища")
	var all_ok := true
	for pid in ["garnizon", "posolstvo", "khan", "donos", "sud", "skarga", "rada_starshyn"]:
		var tx := G.pevent_text(pid)
		if tx["choices"].size() != 2 or G.resolve_pevent(pid, "a") == "" or G.resolve_pevent(pid, "b") == "":
			all_ok = false
	_check(all_ok, "усі 7 подій ради мають два рішення з наслідками")
	_battle_tests()
	_dev_tests()
	G.reset_save()
	get_tree().quit()


func _battle_tests() -> void:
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
	for k in 40: bm.step(0.1)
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
	G.call_kozak(); G.call_kozak(); G.call_kozak()
	for p in G.people: G.assign(int(p["id"]), "")
	G.res["powder"] = 40; G.res["pryp"] = 400; G.vplyv = 500
	G.goal_index = 99
	_check(G.expedition_reason("war", 3) == "", "похід можна почати: %s" % G.expedition_reason("war", 3))
	G.start_expedition("war", 3)
	var e: Dictionary = G.expeditions[0]
	_check(e.has("enemy") and not e["battle_done"], "у поході чекає бій: %s" % e.get("enemy", "?"))
	var guard := 0
	while G.popups.filter(func(p): return p["type"] == "battle").is_empty() and guard < 200:
		G.advance(600); guard += 1
	var bp: Array = G.popups.filter(func(p): return p["type"] == "battle")
	_check(bp.size() == 1 and e["waiting"], "гонець приніс звістку про бій, загін чекає")
	var end0: float = e["end"]
	G.advance(3600)
	_check(float(e["end"]) >= end0 + 3599.0, "поки думаєш — похід стоїть")
	# закрили гру посеред бою — після завантаження гонець знову тут
	G.save_game(); G.popups.clear()
	G.load_game()
	_check(G.popups.filter(func(p): return p["type"] == "battle").size() == 1, "після перезапуску бій не загубився")
	e = G.expeditions[0]
	var pw0: float = G.res["powder"]
	var b = G.new_battle(int(e["id"]), "")
	_check(G.res["powder"] == pw0, "без тактик бій не бере додаткового пороху")
	b.run_auto()
	var won: bool = b.won
	var m0: float = e["mult"]
	var txt := G.finish_battle(int(e["id"]), b)
	_check(txt != "" and not e["waiting"] and e["fought"], "бій завершено: " + txt.replace("\n", " | ").left(120))
	_check((float(e["mult"]) > m0) == won, "здобич залежить від бою: ×%.2f" % float(e["mult"]))
	var wounded := G.people.filter(func(p): return float(p.get("sick_until", 0.0)) > G.clock)
	G.popups.clear()
	guard = 0
	while not G.expeditions.is_empty() and guard < 200:
		G.advance(1800); guard += 1
	var res_p: Array = G.popups.filter(func(p): return p["type"] == "result" and String(p["title"]).begins_with("Загін"))
	_check(res_p.size() == 1 and int(G.stats.get("battles", 0)) == 1, "загін повернувся, бій у звіті: " + (res_p[0]["text"].replace("\n", " | ").left(140) if res_p.size() > 0 else "-"))
	if not wounded.is_empty():
		_check(G.is_sick(wounded[0]), "поранений %s ще лежить після повернення" % wounded[0]["name"])


func _dev_tests() -> void:
	G.reset_save(); G.popups.clear(); _start_kitchen()
	var t0 := G.talers
	var c0 := G.chervintsi
	G.dev_add("talers", 1000); G.dev_add("chervintsi", 100)
	_check(G.talers == t0 + 1000 and G.chervintsi == c0 + 100, "меню «Тест»: +1000 тал. і +100 червінців")
	G.dev_fill_storage()
	_check(int(G.res["wood"]) >= G.storage(), "меню «Тест»: повна комора")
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
	_battle_tests2()
	_data_tests()
	_save_tests()
	var tb = G.dev_battle("zaloha", "")
	var n_before := G.people.size()
	tb.run_auto()
	_check(tb.done and G.people.size() == n_before and tb.our_squads().size() == G.dev_setup["units"].size() + (1 if G.dev_setup.get("cannon", true) else 0) and tb.enemy_squads().size() == int(G.dev_setup["enemy_n"]), "тренувальний бій за набором: наших %d, ворожих %d, без наслідків" % [tb.our_squads().size(), tb.enemy_squads().size()])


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
	_check(bd.set_type(s0["id"], "kinnota") and s0["cav"] and float(s0["speed"]) > 25.0, "кіннота: на конях, швидка")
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
	for k in 40: bf.step(0.2)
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
		killed += before - bg.live_men(gt).size()
	_check(killed >= 12 and bg.ammo(gs) == bg.CANNON_SHOTS - 10, "гармата: 10 пострілів — %d убитих" % killed)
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
	var un0: Dictionary = G.battle_unlocks()
	_check(not un0["strilci"] and not un0["kinnota"] and not un0["harmata"], "на початку з хутора — ні стрільців, ні кінноти, ні гармати")


## Дані з data/*.json: усі назви балансу відомі грі, числа доходять до коду з правильним типом.
func _data_tests() -> void:
	var BS = load("res://scripts/battle.gd")
	_check(G.load_balance().is_empty(), "balance.json: усі назви відомі грі")
	_check(BS.load_data(G._load_json("res://data/battle.json")).is_empty(), "battle.json: усі назви відомі бою")
	_check(typeof(G.START_TALERS) == TYPE_INT and typeof(G.KHAR_COSTS[0]) == TYPE_INT and typeof(G.SHIFT_H) == TYPE_FLOAT, "баланс: цілі лишаються цілими, дробові — дробовими")
	_check(typeof(BS.CANNON_SHOTS) == TYPE_INT and typeof(BS.ENEMIES["zaloha"]["squad"]) == TYPE_INT and BS.ENEMIES.keys()[0] == "zaloha", "бій: типи й порядок ворогів з JSON")
	_check(G.RECIPES.has("yushka") and G.RECIPES.keys()[0] == "yushka", "рецепти з recipes.json")
	var old: int = G.HIRE_COST
	var tmp := "user://_bal_test.json"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	f.store_string('{"Найм": {"HIRE_COST": 33.0, "NOPE": 1}}')
	f.close()
	var unk: Array = G.load_balance(tmp)
	_check(G.HIRE_COST == 33 and typeof(G.HIRE_COST) == TYPE_INT and unk == ["NOPE"], "баланс: зміна в JSON доходить до гри, хибна назва помічена")
	G.HIRE_COST = old
	DirAccess.remove_absolute(tmp)


## Версії сейвів: старий сейв без нових полів підтягується міграцією, сейв з новішої гри не ламає нашу.
func _save_tests() -> void:
	var SM = load("res://scripts/save_migrations.gd")
	G.save_game()
	var f := FileAccess.open(G.SAVE_PATH, FileAccess.READ)
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	_check(int(d["version"]) == SM.VERSION, "сейв пишеться з поточною версією %d" % SM.VERSION)
	# сейв версії 1 без полів, які з'явилися пізніше
	d["version"] = 1
	for k in ["shift_end", "season_idx", "lyho", "terrain_mods", "flags", "kitchen_recipe", "zahot_mode", "deeds_claimed"]:
		d.erase(k)
	for p in d["people"]:
		p.erase("mood"); p.erase("spouse"); p.erase("sex")
	d["rada"].erase("pending_appoint"); d["rada"].erase("envoy_acc")
	var n_people: int = d["people"].size()
	var w := FileAccess.open(G.SAVE_PATH, FileAccess.WRITE)
	w.store_string(JSON.stringify(d))
	w.close()
	var ok := G.load_game()
	_check(ok and G.people.size() == n_people and G.kitchen_recipe == "yushka" and G.people.all(func(p): return p["mood"] == "normal" and int(p["spouse"]) == -1) and G.pending_appoint == [], "старий сейв (версія 1) підтягнуто міграцією")
	# сейв з новішої версії гри — не читаємо (і не затираємо в пам'яті)
	d["version"] = SM.VERSION + 1
	w = FileAccess.open(G.SAVE_PATH, FileAccess.WRITE)
	w.store_string(JSON.stringify(d))
	w.close()
	_check(not G.load_game(), "сейв з новішої гри не завантажується")
	G.save_game()
