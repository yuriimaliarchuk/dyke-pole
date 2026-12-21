extends "res://scripts/game_yarmarok.gd"
## Хутір: будівлі, наповнення за червінці, гуляння, сезони, кухня й заготівля, характерник і корчування, розміщення на сітці.

# ================= Будівлі =================

func building_rate(b: String) -> float:
	var bd: Dictionary = buildings[b]
	if bd["level"] <= 0 or not (B(b).has("produces") or B(b).has("converts")):
		return 0.0
	var base: float = B(b)["rate"]
	var r := 0.0
	for p in workers(b):
		r += base * work_mult(p, b)
	var fm := forest_mult(b) if B(b).get("terrain", "") == "near_forest" else 1.0
	var hm := honey_mult() if B(b).get("produces", "") == "honey" else 1.0
	return r * LEVEL_MULT[bd["level"] - 1] * lad_mult() * season_mult(b) * diet_mult() * fm * hm


func ready_cap(b: String) -> float:
	return maxf(10.0, building_rate(b) * READY_CAP_HOURS)


## Яке добро вже заповнило комору (для попередження вгорі).
func full_goods() -> Array[String]:
	var out: Array[String] = []
	var cap := storage()
	for r in ["wood", "fish", "grain", "honey", "wool", "powder", "salt", "pryp"]:
		if res[r] >= cap - 0.5:
			out.append(RES[r]["name"].to_lower())
	return out


func defense() -> float:
	var d := 0.0
	for p in workers_of_type("varta"):
		var m := 1.0
		for t in p["traits"]:
			m *= float(TRAITS[t].get("defense", 1.0))
		d += float(BUILD["varta"]["defense"]) * m
	return d + minf(res["powder"], 10.0)


func collect(b: String) -> int:
	var bd: Dictionary = buildings[b]
	var r: String = B(b).get("produces", "")
	if r == "":
		return 0
	var room := maxf(0.0, storage() - res[r])
	var amount := floorf(minf(bd["ready"], room))
	if amount <= 0.0:
		return 0
	bd["ready"] -= amount
	res[r] += amount
	stats["collected"][r] = stats["collected"].get(r, 0) + int(amount)
	sfx.emit("collect")
	changed.emit()
	return int(amount)


func build_cost(b: String) -> int:
	var lvl: int = buildings[b]["level"]
	if lvl >= 3:
		return -1
	return int(B(b)["cost"][lvl])


func build_wood(b: String) -> int:
	var lvl: int = buildings[b]["level"]
	if lvl >= 3 or not B(b).has("wood"):
		return 0
	return int(B(b)["wood"][lvl])


## Чи є все, що потрібно цій будівлі (наприклад, кухні — ставок як джерело їжі).
func needs_reason(t: String) -> String:
	var nd: Dictionary = BUILD[t].get("needs", {})
	for need in nd:
		if max_level(need) < int(nd[need]):
			if t == "kukhnia":
				return "Спершу потрібне джерело їжі: відбудуй ставок"
			return "Спершу потрібна будівля: %s" % BUILD[need]["name"].to_lower()
	return ""


func new_wood(t: String) -> int:
	return int(BUILD[t]["wood"][0]) if BUILD[t].has("wood") else 0


func build_time(b: String) -> float:
	var lvl: int = buildings[b]["level"]
	return float(B(b)["time_min"][mini(lvl, 2)]) * 60.0


func build_block_reason(b: String) -> String:
	var bd: Dictionary = buildings[b]
	if bd["build_until"] > 0.0:
		return "Уже будується"
	if bd["level"] >= 3:
		return "Найвищий рівень"
	if bd["level"] == 0 and rank_index() < type_rank(T(b)):
		return "Потрібне звання: %s" % RANKS[type_rank(T(b))]["name"]
	if buildings[b]["level"] == 0 and needs_reason(T(b)) != "":
		return needs_reason(T(b))
	if talers < build_cost(b):
		return "Бракує талерів"
	if res["wood"] < build_wood(b):
		return "Бракує дерева: треба %d, є %d" % [build_wood(b), int(res["wood"])]
	return ""


func start_build(b: String) -> void:
	if build_block_reason(b) != "":
		return
	var bd: Dictionary = buildings[b]
	talers -= build_cost(b)
	res["wood"] -= build_wood(b)
	bd["build_to"] = bd["level"] + 1
	bd["build_until"] = clock + build_time(b)
	log_msg("Почали будувати: %s." % B(b)["name"])
	sfx.emit("build")
	changed.emit()


# ================= Наповнити одразу (за червінці) =================

func fill_cost(b: String) -> int:
	var rate := building_rate(b)
	if rate <= 0.0:
		return -1
	var missing: float = ready_cap(b) - float(buildings[b]["ready"])
	if missing < 1.0:
		return 0
	return maxi(1, int(ceil(missing / rate * FILL_CHERV_PER_H)))


func fill_reason(b: String) -> String:
	var bd: Dictionary = buildings[b]
	if bd["level"] <= 0 or not B(b).has("produces"):
		return "Ця будівля нічого не виробляє"
	if bd["build_until"] > 0.0:
		return "Будується"
	if building_rate(b) <= 0.0:
		return "Нікому працювати: постав людей"
	if fill_cost(b) == 0:
		return "Уже повно, збирай"
	if chervintsi < fill_cost(b):
		return "Треба %d червінців" % fill_cost(b)
	return ""


func fill_now(b: String) -> void:
	if fill_reason(b) != "":
		return
	chervintsi -= fill_cost(b)
	buildings[b]["ready"] = ready_cap(b)
	sfx.emit("coin")
	changed.emit()


func skip_cost(b: String) -> int:
	var rem: float = buildings[b]["build_until"] - clock
	return maxi(1, int(ceil(rem / 60.0 / SKIP_MIN_PER_CHERVINETS)))


# ================= Лад, гуляння =================

func feast_reason() -> String:
	if clock < feast_ready_at:
		return "Ще не відгуляли минуле (%s)" % fmt_time(feast_ready_at - clock)
	if talers < FEAST_COST_TALERS or res["honey"] < FEAST_COST_HONEY:
		return "Потрібно %d тал. і %d меду" % [FEAST_COST_TALERS, FEAST_COST_HONEY]
	return ""


func feast() -> void:
	if feast_reason() != "":
		return
	talers -= FEAST_COST_TALERS
	res["honey"] -= FEAST_COST_HONEY
	lad = minf(100.0, lad + FEAST_LAD)
	_note_lad("Гуляння", FEAST_LAD)
	feast_ready_at = clock + FEAST_COOLDOWN_H * 3600.0
	log_msg("Хутір гуляв до ранку. Лад піднявся.")
	sfx.emit("wedding")
	changed.emit()


# ================= Сезони =================

func supplies_need(kind: String, n: int, route: String = "solonyi") -> int:
	var pl: Dictionary = _place(kind, route)
	return int(ceil(n * float(pl["hours"]) * FOOD_PER_PERSON_H * supplies_mult()))


func season_name() -> String:
	return SEASON_NAMES[season_idx % 4]


func is_winter() -> bool:
	return season_idx % 4 == 3


func season_start() -> float:
	return season_end - SEASON_H * 3600.0


func yield_known() -> bool:
	return season_idx == 0 or is_winter() or clock - season_start() >= REVEAL_H * 3600.0


func season_mult(b: String) -> float:
	var bd: Dictionary = B(b) if buildings.has(b) else BUILD.get(b, {})
	if not bd.get("seasonal", false):
		return 1.0
	if is_winter():
		return WINTER_MULT
	return float(YIELD[season_yield]["mult"])


func season_text() -> String:
	if is_winter():
		return "%s · зимівля (поле, пасіка, кошара ×%.1f)" % [season_name(), WINTER_MULT]
	if yield_known():
		return "%s · рік %s" % [season_name(), YIELD[season_yield]["name"]]
	if season_forecast != "":
		return "%s · ворожка каже: %s" % [season_name(), YIELD[season_forecast]["name"]]
	return "%s · врожай ще невідомий" % season_name()


func _roll_yield() -> String:
	var total := 0.0
	for k in YIELD:
		total += float(YIELD[k]["w"])
	var r := randf() * total
	for k in YIELD:
		r -= float(YIELD[k]["w"])
		if r <= 0.0:
			return k
	return "normal"


func has_vorozhka() -> bool:
	for p in people:
		if p["kind"] == "vorozhka":
			return true
	return false


func _new_season() -> void:
	season_idx += 1
	season_yield = "normal" if is_winter() else _roll_yield()
	season_forecast = ""
	var text := ""
	if is_winter():
		text = "Прийшла зима. Поле, пасіка й кошара дають менше. Хто має запаси, той і зимує."
	elif has_vorozhka():
		var acc: float = PLACES["vorozhka"]["accuracy"]
		if randf() < acc:
			season_forecast = season_yield
		else:
			var others := YIELD.keys().filter(func(k): return k != season_yield)
			season_forecast = others[randi() % others.size()]
		text = "Настала %s. Ворожка довго дивилась на воду, а тоді сказала: «Рік буде %s»." % [season_name().to_lower(), YIELD[season_forecast]["name"]]
	else:
		text = "Настала %s. Яким буде врожай, покажуть перші збори." % season_name().to_lower()
	log_msg("Новий сезон: %s." % season_name())
	popups.append({"type": "result", "title": season_name(), "text": text})
	popup_ready.emit()
	changed.emit()


func buy_vorozhka() -> void:
	var cost: int = PLACES["vorozhka"]["cost"]
	if chervintsi < cost or free_housing() <= 0 or has_vorozhka():
		return
	chervintsi -= cost
	_add_person({"name": "Ворожка Мотря", "kind": "vorozhka", "traits": []})
	add_lyho(25.0)
	if not is_winter() and not yield_known() and season_forecast == "":
		season_forecast = season_yield if randf() < float(PLACES["vorozhka"]["accuracy"]) else "normal"
	log_msg("На хуторі оселилась ворожка.")
	changed.emit()


# ================= Кухня й заготівля =================

func _ready_of(r: String) -> float:
	var t := 0.0
	for b in buildings:
		if B(b).get("produces", "") == r and r in ["fish", "grain"]:
			t += buildings[b]["ready"]
	return t


## Взяти сировину: спершу з комори, потім просто з тоні чи поля.
func _take(r: String, amount: float) -> float:
	var a := minf(res[r], amount)
	res[r] -= a
	var rest := amount - a
	if rest > 0.0 and (r == "fish" or r == "grain"):
		for b in buildings:
			if rest <= 0.0:
				break
			if B(b).get("produces", "") == r:
				var t := minf(buildings[b]["ready"], rest)
				buildings[b]["ready"] -= t
				a += t
				rest -= t
	return a


## Сировина сухом'ятку, коли харчу нема: порівну з риби й зерна, скільки є.
func _take_raw(amount: float) -> float:
	var avail_f: float = res["fish"] + _ready_of("fish")
	var avail_g: float = res["grain"] + _ready_of("grain")
	var total: float = avail_f + avail_g
	if total <= 0.0:
		return 0.0
	var take := minf(amount, total)
	var tf: float = take * avail_f / total
	return _take("fish", tf) + _take("grain", take - tf)


## Кухня з кухарем варить стільки, скільки з'їдять, і тримає запас на KITCHEN_BUFFER_H годин.
func _run_kitchen(h: float) -> void:
	if workers_of_type("kukhnia").is_empty():
		return
	if recipe_locked(kitchen_recipe):
		kitchen_recipe = "yushka"
	var rec: Dictionary = RECIPES[kitchen_recipe]
	var out: float = rec["out"]
	var eat := home_count() * FOOD_PER_PERSON_H
	var want: float = eat * h + eat * KITCHEN_BUFFER_H - float(res["kharch"])
	want = minf(want, maxf(0.0, storage() - res["kharch"]))
	var units: float = want / out
	for r in rec["in"]:
		units = minf(units, (res[r] + _ready_of(r)) / float(rec["in"][r]))
	if units <= 0.0:
		return
	for r in rec["in"]:
		_take(r, units * float(rec["in"][r]))
	res["kharch"] += units * out


func _run_zahotivlia(h: float) -> void:
	if zahot_mode == "off":
		return
	var units := type_rate("zahotivlia") * h
	if units <= 0.0:
		return
	units = minf(units, maxf(0.0, storage() - res["pryp"]))
	var src := "fish"
	if zahot_mode == "sukhari":
		src = "grain"
	elif zahot_mode == "both":
		src = "fish" if res["fish"] >= res["grain"] else "grain"
	units = minf(units, res[src])   # лише з комори: заготівля — свідоме рішення
	if units <= 0.0:
		return
	res[src] -= units
	var bonus := 0.0
	if src == "fish" and res["salt"] > 0.0:
		bonus = minf(units, res["salt"] / SALT_PER_TARANYA)
		bonus = minf(bonus, maxf(0.0, storage() - res["pryp"] - units))
		res["salt"] -= bonus * SALT_PER_TARANYA
	res["pryp"] += units + bonus


## Для UI: [харчу на год, {сировина: на год}]
func kitchen_has_raw() -> bool:
	for r in RECIPES[kitchen_recipe]["in"]:
		if res[r] + _ready_of(r) < 0.5:
			return false
	return true


## Кухня справна: є кухар і є з чого варити.
func kitchen_ok() -> bool:
	return not workers_of_type("kukhnia").is_empty() and kitchen_has_raw()


func kitchen_missing() -> String:
	var miss: Array[String] = []
	for r in RECIPES[kitchen_recipe]["in"]:
		if res[r] + _ready_of(r) < 0.5:
			miss.append(RES[r]["name"].to_lower())
	return ", ".join(miss)


## Для UI: [харчу на год, {сировина: на год}] — кухня варить рівно стільки, скільки їдять.
func kitchen_flow() -> Array:
	var rec: Dictionary = RECIPES[kitchen_recipe]
	var eat := home_count() * FOOD_PER_PERSON_H if kitchen_ok() else 0.0
	var ins := {}
	for r in rec["in"]:
		ins[r] = eat / float(rec["out"]) * float(rec["in"][r])
	return [eat, ins]


const RES_SOURCE := {"fish": "stavok", "grain": "pole", "honey": "pasika"}


func recipe_locked(r: String) -> bool:
	return recipe_reason(r) != ""


## Чому страва недоступна: рівень кухні або нема звідки брати сировину.
func recipe_reason(r: String) -> String:
	if max_level("kukhnia") < int(RECIPES[r]["level"]):
		return "з %d рів." % int(RECIPES[r]["level"])
	for ing in RECIPES[r]["in"]:
		var src: String = RES_SOURCE.get(ing, "")
		if src != "" and max_level(src) < 1:
			return "нема %s" % {"stavok": "ставка", "pole": "поля", "pasika": "пасіки"}[src]
	return ""


func set_recipe(r: String) -> void:
	if not RECIPES.has(r) or recipe_locked(r):
		return
	kitchen_recipe = r
	changed.emit()


func set_zahot_mode(m: String) -> void:
	zahot_mode = m
	changed.emit()


func type_rate(t: String) -> float:
	var r := 0.0
	for b in of_type(t, 1):
		r += building_rate(b)
	return r


# ================= Характерник і корчування =================

func khar_cost() -> int:
	if khar_used < KHAR_COSTS.size():
		return int(KHAR_COSTS[khar_used])
	return int(KHAR_COSTS[-1]) + KHAR_STEP_AFTER * (khar_used - KHAR_COSTS.size() + 1)


func clearing_at(c: Vector2i) -> Variant:
	for cl in clearing:
		if int(cl["cell"][0]) == c.x and int(cl["cell"][1]) == c.y:
			return cl
	return null


## Чому цю клітинку не можна змінити (порожньо — можна).
func terraform_reason(c: Vector2i, to: String) -> String:
	if not in_grid(c):
		return "Це вже не твоя земля"
	if occupied_by(c) != "":
		return "Тут стоїть будівля"
	if clearing_at(c) != null:
		return "Тут уже корчують"
	if not to in TERRAFORM.get(terrain_at(c), []):
		return "Так цю землю не переробиш"
	return ""


func terraform(c: Vector2i, to: String) -> bool:
	if terraform_reason(c, to) != "" or chervintsi < khar_cost():
		return false
	chervintsi -= khar_cost()
	khar_used += 1
	var from := terrain_at(c)
	terrain_mods["%d,%d" % [c.x, c.y]] = to
	if from == "t":
		res["wood"] += minf(float(KHAR_CLEAR_WOOD), maxf(0.0, storage() - res["wood"]))
	var lines := {
		".": "Зранку на місці лісу — рівна трава, навіть пнів нема. Хто корчував, ніхто не бачив.",
		"p": "Земля за ніч переорана, скиби ще парують. Волів у характерника нема.",
		"w": "Вранці там стоїть вода, чиста й холодна. Звідки взялася — характерник не каже.",
		"t": "Де вчора була трава, зранку шумлять дуби. Старі, наче століття тут росли.",
	}
	if from == "w":
		lines["."] = "Вода пішла в землю, лишилася тверда трава. Риба кудись поділася."
	log_msg(lines[to])
	popups.append({"type": "result", "title": "Характерник зробив своє", "text": lines[to]})
	popup_ready.emit()
	sfx.emit("event")
	changed.emit()
	return true


func clear_reason(c: Vector2i) -> String:
	if terrain_at(c) != "t":
		return "Корчувати можна лише ліс"
	var r := terraform_reason(c, ".")
	if r != "":
		return r
	if clearing.size() >= CLEAR_MAX:
		return "Уже корчують %d ділянки, більше рук нема" % CLEAR_MAX
	if talers < CLEAR_COST:
		return "Треба %d тал." % CLEAR_COST
	return ""


func start_clearing(c: Vector2i) -> void:
	if clear_reason(c) != "":
		return
	talers -= CLEAR_COST
	clearing.append({"cell": [c.x, c.y], "until": clock + CLEAR_H * 3600.0})
	log_msg("Почали корчувати ліс. Буде готово за добу.")
	sfx.emit("build")
	changed.emit()


func _tick_clearing() -> void:
	for cl in clearing.duplicate():
		if clock >= float(cl["until"]):
			clearing.erase(cl)
			terrain_mods["%d,%d" % [int(cl["cell"][0]), int(cl["cell"][1])]] = "."
			var got := minf(float(CLEAR_WOOD), maxf(0.0, storage() - res["wood"]))
			res["wood"] += got
			log_msg("Ліс розкорчували: є нова ділянка під забудову і %d дерева." % int(got))
			changed.emit()


## Скільки клітинок лісу в кільці навколо прямокутника (краї землі не рахуються).
func forest_around(cell: Vector2i, sz: Vector2i) -> int:
	var n := 0
	for dy in range(-1, sz.y + 1):
		for dx in range(-1, sz.x + 1):
			if dx >= 0 and dx < sz.x and dy >= 0 and dy < sz.y:
				continue
			var c := cell + Vector2i(dx, dy)
			if in_grid(c) and terrain_at(c) == "t":
				n += 1
	return n


## Множник лісопилки від лісу навколо: 0.4 при одній клітинці, 1.0 від FOREST_FULL.
func forest_mult(b: String) -> float:
	var cl: Array = buildings[b]["cell"]
	var n := forest_around(Vector2i(int(cl[0]), int(cl[1])), size_of(T(b)))
	if n <= 0:
		return 0.0
	return 0.4 + 0.6 * minf(1.0, float(n) / float(FOREST_FULL))


func occupied_by(c: Vector2i, ignore: String = "") -> String:
	for b in buildings:
		if b == ignore:
			continue
		var cl: Array = buildings[b]["cell"]
		var sz := size_of(T(b))
		if c.x >= int(cl[0]) and c.x < int(cl[0]) + sz.x and c.y >= int(cl[1]) and c.y < int(cl[1]) + sz.y:
			return b
	return ""


## Чому тут не можна поставити будівлю (порожньо — можна).
func place_reason(t: String, cell: Vector2i) -> String:
	var sz := size_of(t)
	var need: String = BUILD[t].get("terrain", "")
	var near_water := false
	for dy in sz.y:
		for dx in sz.x:
			var c := cell + Vector2i(dx, dy)
			var ter := terrain_at(c)
			if ter == "t":
				return "Тут ліс або край землі"
			if ter == "w":
				return "Не можна будувати на воді"
			if occupied_by(c) != "":
				return "Місце зайняте"
			if need == "plough" and ter != "p":
				return "Поле можна засіяти лише на ріллі"
			if need != "plough" and ter == "p" :
				return "Рілля лише під поле"
	if need == "near_forest":
		if forest_around(cell, sz) == 0:
			return "Лісопилку треба ставити біля лісу"
	if need == "near_water":
		for dy in range(-1, sz.y + 1):
			for dx in range(-1, sz.x + 1):
				if terrain_at(cell + Vector2i(dx, dy)) == "w":
					near_water = true
		if not near_water:
			return "Ставок треба ставити біля води"
	return ""


func new_build_reason(t: String) -> String:
	if rank_index() < type_rank(t):
		return "Потрібне звання «%s»" % RANKS[type_rank(t)]["name"]
	if type_count(t) >= type_limit(t):
		var nxt := ""
		var mx: Array = BUILD[t]["max"]
		for i in range(rank_index() + 1, mx.size()):
			if int(mx[i]) > type_count(t):
				nxt = " (більше — зі званням «%s»)" % RANKS[i]["name"]
				break
		return "Ліміт: %d з %d%s" % [type_count(t), type_limit(t), nxt]
	if needs_reason(t) != "":
		return needs_reason(t)
	if talers < int(BUILD[t]["cost"][0]):
		return "Бракує талерів"
	if res["wood"] < new_wood(t):
		return "Бракує дерева: треба %d, є %d" % [new_wood(t), int(res["wood"])]
	return ""


func place_building(t: String, cell: Vector2i) -> String:
	if new_build_reason(t) != "" or place_reason(t, cell) != "":
		return ""
	talers -= int(BUILD[t]["cost"][0])
	res["wood"] -= new_wood(t)
	var id := _new_building(t, [cell.x, cell.y], 0)
	buildings[id]["build_to"] = 1
	buildings[id]["build_until"] = clock + float(BUILD[t]["time_min"][0]) * 60.0
	log_msg("Почали будувати: %s." % BUILD[t]["name"])
	sfx.emit("build")
	changed.emit()
	return id


## Старий сейв (будівлі за типами) → екземпляри на сітці.
func _migrate_buildings() -> void:
	if buildings.is_empty():
		return
	var any: Dictionary = buildings.values()[0]
	if any.has("type"):
		return
	var old := buildings
	buildings = {}
	var spots := {"hata": [7, 8], "komora": [10, 9], "kukhnia": [4, 9], "stavok": [5, 15], "pole": [11, 3],
		"pasika": [2, 4], "koshara": [10, 13], "kuznia": [7, 12], "varta": [8, 17], "zahotivlia": [12, 16]}
	var idmap := {}
	for t in old:
		if not BUILD.has(t):
			continue
		var o: Dictionary = old[t]
		if int(o["level"]) <= 0 and float(o["build_until"]) <= 0.0 and t != "stavok":
			continue
		var id := _new_building(t, spots[t], int(o["level"]))
		buildings[id]["ready"] = o.get("ready", 0.0)
		buildings[id]["build_until"] = o.get("build_until", 0.0)
		buildings[id]["build_to"] = int(o.get("build_to", 0))
		idmap[t] = id
	for t in ["hata", "komora", "kukhnia"]:
		if not idmap.has(t):
			idmap[t] = _new_building(t, spots[t], 1)
	for p in people:
		p["job"] = idmap.get(p.get("job", ""), "")
		p["last_job"] = idmap.get(p.get("last_job", ""), "")
		if p["job"] == "":
			p["slot"] = ""
