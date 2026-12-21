extends RefCounted
## Хутір: будівлі на сітці, виробництво й збір, будівництво, наповнення за червінці, гуляння, характерник і корчування.
## Спільний стан (гроші, ресурси, люди, будівлі, час) — у G; інші системи — через G.<система>.
## Свій стан система зберігає й відновлює сама: save_state() / load_state().

var KHAR_COSTS := [5, 15, 30, 50, 80, 120]
var KHAR_STEP_AFTER := 50
var CLEAR_COST := 40              # корчувати ліс своїми силами: талери й доба часу
var CLEAR_H := 24.0
var CLEAR_MAX := 2                # скільки ділянок корчують одночасно
const TERRAIN_NAMES := {".": "трава", "w": "вода", "p": "рілля", "t": "ліс"}
const TERRAFORM := {"t": ["."], ".": ["p", "w", "t"], "p": [".", "w"], "w": ["."]}
const TERRAFORM_VERB := {".": "Розчистити під траву", "p": "Розорати на ріллю", "w": "Викопати ставок", "t": "Виростити ліс"}
var CLEAR_WOOD := 15              # корчування дає дерево
var KHAR_CLEAR_WOOD := 10
var FOREST_FULL := 6              # стільки клітинок лісу навколо лісопилки — повна швидкість       # кухня тримає харчу на стільки годин наперед, не більше
var LEVEL_MULT := [1.0, 1.3, 1.7]
var READY_CAP_HOURS := 4.0        # скільки годин виробництва вміщає будівля, поки не зберуть
var SKIP_MIN_PER_CHERVINETS := 10.0
var FILL_CHERV_PER_H := 2.0
var FEAST_COST_TALERS := 30
var FEAST_COST_HONEY := 10
var FEAST_LAD := 20.0
var FEAST_COOLDOWN_H := 12.0
var feast_ready_at := 0.0
var terrain_mods := {}              # "x,y" -> нова місцевість
var khar_used := 0
var clearing: Array = []

# ================= Стан системи: нова гра, сейв =================

const START_LAYOUT := {"hata": [7, 8], "komora": [10, 9], "kukhnia": [4, 9], "stavok": [5, 15]}


func reset() -> void:
	feast_ready_at = 0.0
	terrain_mods = {}
	khar_used = 0
	clearing = []


## Стартові будівлі нового хутора (ставок і кухня — руїни, їх відбудовують за завданням).
func place_start_layout() -> void:
	for t in START_LAYOUT:
		_new_building(t, START_LAYOUT[t], 0 if t in ["stavok", "kukhnia"] else 1)


func save_state() -> Dictionary:
	return {"feast_ready_at": feast_ready_at, "terrain_mods": terrain_mods, "khar_used": khar_used, "clearing": clearing}


## Будівлі лежать у спільному G.buildings (їх читають усі), але їхній формат — справа хутора.
func load_state(d: Dictionary) -> void:
	feast_ready_at = float(d["feast_ready_at"])
	terrain_mods = d["terrain_mods"]; khar_used = int(d["khar_used"]); clearing = d["clearing"]
	_migrate_buildings()
	for b in G.buildings:
		var bd: Dictionary = G.buildings[b]
		bd["level"] = int(bd["level"])
		bd["build_to"] = int(bd["build_to"])
		var cl: Array = bd["cell"]
		bd["cell"] = [int(cl[0]), int(cl[1])]

func storage() -> int:
	var n := 0
	for b in of_type("komora", 1):
		n += int(G.BUILD["komora"]["storage"][G.buildings[b]["level"] - 1])
	return maxi(n, 40)


func T(b: String) -> String:
	return G.buildings[b]["type"]


func B(b: String) -> Dictionary:
	return G.BUILD[G.buildings[b]["type"]]


func _new_building(t: String, cell: Array, level: int) -> String:
	var id := "b%d" % G.next_id
	G.next_id += 1
	G.buildings[id] = {"type": t, "cell": [int(cell[0]), int(cell[1])], "level": level, "ready": 0.0, "build_until": 0.0, "build_to": 0}
	return id


func of_type(t: String, min_level: int = 0) -> Array:
	var out: Array = []
	for b in G.buildings:
		if G.buildings[b]["type"] == t and (int(G.buildings[b]["level"]) >= min_level or (min_level == 0)):
			out.append(b)
	return out


func first_of(t: String) -> String:
	var l := of_type(t)
	return l[0] if not l.is_empty() else ""


func max_level(t: String) -> int:
	var m := 0
	for b in of_type(t):
		m = maxi(m, int(G.buildings[b]["level"]))
	return m


func workers_of_type(t: String) -> Array:
	var out: Array = []
	for b in of_type(t, 1):
		out.append_array(G.liudy.workers(b))
	return out


## Мінімальне звання, з якого будівлю цього типу взагалі можна ставити.
func type_rank(t: String) -> int:
	var mx: Array = G.BUILD[t]["max"]
	for i in mx.size():
		if int(mx[i]) > 0:
			return i
	return mx.size() - 1


func type_limit(t: String) -> int:
	var mx: Array = G.BUILD[t]["max"]
	return int(mx[mini(G.rank_index(), mx.size() - 1)])


func type_count(t: String) -> int:
	return of_type(t).size()


func size_of(t: String) -> Vector2i:
	var s: Array = G.BUILD[t]["size"]
	return Vector2i(int(s[0]), int(s[1]))


func terrain_at(c: Vector2i) -> String:
	if c.x < 0 or c.y < 0 or c.x >= G.GRID.x or c.y >= G.GRID.y:
		return "t"
	var k := "%d,%d" % [c.x, c.y]
	if terrain_mods.has(k):
		return terrain_mods[k]
	return G.TERRAIN[c.y][c.x]


func terrain_orig(c: Vector2i) -> String:
	return G.TERRAIN[c.y][c.x]


func in_grid(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < G.GRID.x and c.y < G.GRID.y


# ================= Будівлі =================


func building_rate(b: String) -> float:
	var bd: Dictionary = G.buildings[b]
	if bd["level"] <= 0 or not (B(b).has("produces") or B(b).has("converts")):
		return 0.0
	var base: float = B(b)["rate"]
	var r := 0.0
	for p in G.liudy.workers(b):
		r += base * G.liudy.work_mult(p, b)
	var fm := forest_mult(b) if B(b).get("terrain", "") == "near_forest" else 1.0
	var hm := G.lykho.honey_mult() if B(b).get("produces", "") == "honey" else 1.0
	return r * LEVEL_MULT[bd["level"] - 1] * G.liudy.lad_mult() * G.sezony.season_mult(b) * G.liudy.diet_mult() * fm * hm


func ready_cap(b: String) -> float:
	return maxf(10.0, building_rate(b) * READY_CAP_HOURS)


## Яке добро вже заповнило комору (для попередження вгорі).
func full_goods() -> Array[String]:
	var out: Array[String] = []
	var cap := storage()
	for r in ["wood", "fish", "grain", "honey", "wool", "powder", "salt", "pryp"]:
		if G.res[r] >= cap - 0.5:
			out.append(G.RES[r]["name"].to_lower())
	return out


func defense() -> float:
	var d := 0.0
	for p in workers_of_type("varta"):
		var m := 1.0
		for t in p["traits"]:
			m *= float(G.TRAITS[t].get("defense", 1.0))
		d += float(G.BUILD["varta"]["defense"]) * m
	return d + minf(G.res["powder"], 10.0)


func collect(b: String) -> int:
	var bd: Dictionary = G.buildings[b]
	var r: String = B(b).get("produces", "")
	if r == "":
		return 0
	var room := maxf(0.0, storage() - G.res[r])
	var amount := floorf(minf(bd["ready"], room))
	if amount <= 0.0:
		return 0
	bd["ready"] -= amount
	G.res[r] += amount
	G.stats["collected"][r] = G.stats["collected"].get(r, 0) + int(amount)
	G.sfx.emit("collect")
	G.changed.emit()
	return int(amount)


func build_cost(b: String) -> int:
	var lvl: int = G.buildings[b]["level"]
	if lvl >= 3:
		return -1
	return int(B(b)["cost"][lvl])


func build_wood(b: String) -> int:
	var lvl: int = G.buildings[b]["level"]
	if lvl >= 3 or not B(b).has("wood"):
		return 0
	return int(B(b)["wood"][lvl])


## Чи є все, що потрібно цій будівлі (наприклад, кухні — ставок як джерело їжі).
func needs_reason(t: String) -> String:
	var nd: Dictionary = G.BUILD[t].get("needs", {})
	for need in nd:
		if max_level(need) < int(nd[need]):
			if t == "kukhnia":
				return "Спершу потрібне джерело їжі: відбудуй ставок"
			return "Спершу потрібна будівля: %s" % G.BUILD[need]["name"].to_lower()
	return ""


func new_wood(t: String) -> int:
	return int(G.BUILD[t]["wood"][0]) if G.BUILD[t].has("wood") else 0


func build_time(b: String) -> float:
	var lvl: int = G.buildings[b]["level"]
	return float(B(b)["time_min"][mini(lvl, 2)]) * 60.0


func build_block_reason(b: String) -> String:
	var bd: Dictionary = G.buildings[b]
	if bd["build_until"] > 0.0:
		return "Уже будується"
	if bd["level"] >= 3:
		return "Найвищий рівень"
	if bd["level"] == 0 and G.rank_index() < type_rank(T(b)):
		return "Потрібне звання: %s" % G.RANKS[type_rank(T(b))]["name"]
	if G.buildings[b]["level"] == 0 and needs_reason(T(b)) != "":
		return needs_reason(T(b))
	if G.talers < build_cost(b):
		return "Бракує талерів"
	if G.res["wood"] < build_wood(b):
		return "Бракує дерева: треба %d, є %d" % [build_wood(b), int(G.res["wood"])]
	return ""


func start_build(b: String) -> void:
	if build_block_reason(b) != "":
		return
	var bd: Dictionary = G.buildings[b]
	G.talers -= build_cost(b)
	G.res["wood"] -= build_wood(b)
	bd["build_to"] = bd["level"] + 1
	bd["build_until"] = G.clock + build_time(b)
	G.log_msg("Почали будувати: %s." % B(b)["name"])
	G.sfx.emit("build")
	G.changed.emit()
# ================= Наповнити одразу (за червінці) =================


func fill_cost(b: String) -> int:
	var rate := building_rate(b)
	if rate <= 0.0:
		return -1
	var missing: float = ready_cap(b) - float(G.buildings[b]["ready"])
	if missing < 1.0:
		return 0
	return maxi(1, int(ceil(missing / rate * FILL_CHERV_PER_H)))


func fill_reason(b: String) -> String:
	var bd: Dictionary = G.buildings[b]
	if bd["level"] <= 0 or not B(b).has("produces"):
		return "Ця будівля нічого не виробляє"
	if bd["build_until"] > 0.0:
		return "Будується"
	if building_rate(b) <= 0.0:
		return "Нікому працювати: постав людей"
	if fill_cost(b) == 0:
		return "Уже повно, збирай"
	if G.chervintsi < fill_cost(b):
		return "Треба %d червінців" % fill_cost(b)
	return ""


func fill_now(b: String) -> void:
	if fill_reason(b) != "":
		return
	G.chervintsi -= fill_cost(b)
	G.buildings[b]["ready"] = ready_cap(b)
	G.sfx.emit("coin")
	G.changed.emit()


func skip_cost(b: String) -> int:
	var rem: float = G.buildings[b]["build_until"] - G.clock
	return maxi(1, int(ceil(rem / 60.0 / SKIP_MIN_PER_CHERVINETS)))
# ================= Лад, гуляння =================


func feast_reason() -> String:
	if G.clock < feast_ready_at:
		return "Ще не відгуляли минуле (%s)" % G.fmt_time(feast_ready_at - G.clock)
	if G.talers < FEAST_COST_TALERS or G.res["honey"] < FEAST_COST_HONEY:
		return "Потрібно %d тал. і %d меду" % [FEAST_COST_TALERS, FEAST_COST_HONEY]
	return ""


func feast() -> void:
	if feast_reason() != "":
		return
	G.talers -= FEAST_COST_TALERS
	G.res["honey"] -= FEAST_COST_HONEY
	G.lad = minf(100.0, G.lad + FEAST_LAD)
	G._note_lad("Гуляння", FEAST_LAD)
	feast_ready_at = G.clock + FEAST_COOLDOWN_H * 3600.0
	G.log_msg("Хутір гуляв до ранку. Лад піднявся.")
	G.sfx.emit("wedding")
	G.changed.emit()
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
	if terraform_reason(c, to) != "" or G.chervintsi < khar_cost():
		return false
	G.chervintsi -= khar_cost()
	khar_used += 1
	var from := terrain_at(c)
	terrain_mods["%d,%d" % [c.x, c.y]] = to
	if from == "t":
		G.res["wood"] += minf(float(KHAR_CLEAR_WOOD), maxf(0.0, storage() - G.res["wood"]))
	var lines := {
		".": "Зранку на місці лісу — рівна трава, навіть пнів нема. Хто корчував, ніхто не бачив.",
		"p": "Земля за ніч переорана, скиби ще парують. Волів у характерника нема.",
		"w": "Вранці там стоїть вода, чиста й холодна. Звідки взялася — характерник не каже.",
		"t": "Де вчора була трава, зранку шумлять дуби. Старі, наче століття тут росли.",
	}
	if from == "w":
		lines["."] = "Вода пішла в землю, лишилася тверда трава. Риба кудись поділася."
	G.log_msg(lines[to])
	G.popups.append({"type": "result", "title": "Характерник зробив своє", "text": lines[to]})
	G.popup_ready.emit()
	G.sfx.emit("event")
	G.changed.emit()
	return true


func clear_reason(c: Vector2i) -> String:
	if terrain_at(c) != "t":
		return "Корчувати можна лише ліс"
	var r := terraform_reason(c, ".")
	if r != "":
		return r
	if clearing.size() >= CLEAR_MAX:
		return "Уже корчують %d ділянки, більше рук нема" % CLEAR_MAX
	if G.talers < CLEAR_COST:
		return "Треба %d тал." % CLEAR_COST
	return ""


func start_clearing(c: Vector2i) -> void:
	if clear_reason(c) != "":
		return
	G.talers -= CLEAR_COST
	clearing.append({"cell": [c.x, c.y], "until": G.clock + CLEAR_H * 3600.0})
	G.log_msg("Почали корчувати ліс. Буде готово за добу.")
	G.sfx.emit("build")
	G.changed.emit()


func tick_clearing() -> void:
	for cl in clearing.duplicate():
		if G.clock >= float(cl["until"]):
			clearing.erase(cl)
			terrain_mods["%d,%d" % [int(cl["cell"][0]), int(cl["cell"][1])]] = "."
			var got := minf(float(CLEAR_WOOD), maxf(0.0, storage() - G.res["wood"]))
			G.res["wood"] += got
			G.log_msg("Ліс розкорчували: є нова ділянка під забудову і %d дерева." % int(got))
			G.changed.emit()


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
	var cl: Array = G.buildings[b]["cell"]
	var n := forest_around(Vector2i(int(cl[0]), int(cl[1])), size_of(T(b)))
	if n <= 0:
		return 0.0
	return 0.4 + 0.6 * minf(1.0, float(n) / float(FOREST_FULL))


func occupied_by(c: Vector2i, ignore: String = "") -> String:
	for b in G.buildings:
		if b == ignore:
			continue
		var cl: Array = G.buildings[b]["cell"]
		var sz := size_of(T(b))
		if c.x >= int(cl[0]) and c.x < int(cl[0]) + sz.x and c.y >= int(cl[1]) and c.y < int(cl[1]) + sz.y:
			return b
	return ""


## Чому тут не можна поставити будівлю (порожньо — можна).
func place_reason(t: String, cell: Vector2i) -> String:
	var sz := size_of(t)
	var need: String = G.BUILD[t].get("terrain", "")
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
	if G.rank_index() < type_rank(t):
		return "Потрібне звання «%s»" % G.RANKS[type_rank(t)]["name"]
	if type_count(t) >= type_limit(t):
		var nxt := ""
		var mx: Array = G.BUILD[t]["max"]
		for i in range(G.rank_index() + 1, mx.size()):
			if int(mx[i]) > type_count(t):
				nxt = " (більше — зі званням «%s»)" % G.RANKS[i]["name"]
				break
		return "Ліміт: %d з %d%s" % [type_count(t), type_limit(t), nxt]
	if needs_reason(t) != "":
		return needs_reason(t)
	if G.talers < int(G.BUILD[t]["cost"][0]):
		return "Бракує талерів"
	if G.res["wood"] < new_wood(t):
		return "Бракує дерева: треба %d, є %d" % [new_wood(t), int(G.res["wood"])]
	return ""


func place_building(t: String, cell: Vector2i) -> String:
	if new_build_reason(t) != "" or place_reason(t, cell) != "":
		return ""
	G.talers -= int(G.BUILD[t]["cost"][0])
	G.res["wood"] -= new_wood(t)
	var id := _new_building(t, [cell.x, cell.y], 0)
	G.buildings[id]["build_to"] = 1
	G.buildings[id]["build_until"] = G.clock + float(G.BUILD[t]["time_min"][0]) * 60.0
	G.log_msg("Почали будувати: %s." % G.BUILD[t]["name"])
	G.sfx.emit("build")
	G.changed.emit()
	return id


## Старий сейв (будівлі за типами) → екземпляри на сітці.
func _migrate_buildings() -> void:
	if G.buildings.is_empty():
		return
	var any: Dictionary = G.buildings.values()[0]
	if any.has("type"):
		return
	var old := G.buildings
	G.buildings = {}
	var spots := {"hata": [7, 8], "komora": [10, 9], "kukhnia": [4, 9], "stavok": [5, 15], "pole": [11, 3],
		"pasika": [2, 4], "koshara": [10, 13], "kuznia": [7, 12], "varta": [8, 17], "zahotivlia": [12, 16]}
	var idmap := {}
	for t in old:
		if not G.BUILD.has(t):
			continue
		var o: Dictionary = old[t]
		if int(o["level"]) <= 0 and float(o["build_until"]) <= 0.0 and t != "stavok":
			continue
		var id := _new_building(t, spots[t], int(o["level"]))
		G.buildings[id]["ready"] = o.get("ready", 0.0)
		G.buildings[id]["build_until"] = o.get("build_until", 0.0)
		G.buildings[id]["build_to"] = int(o.get("build_to", 0))
		idmap[t] = id
	for t in ["hata", "komora", "kukhnia"]:
		if not idmap.has(t):
			idmap[t] = _new_building(t, spots[t], 1)
	for p in G.people:
		p["job"] = idmap.get(p.get("job", ""), "")
		p["last_job"] = idmap.get(p.get("last_job", ""), "")
		if p["job"] == "":
			p["slot"] = ""


func skip_build(b: String) -> void:
	var bd: Dictionary = G.buildings[b]
	if bd["build_until"] <= 0.0:
		return
	var c := skip_cost(b)
	if G.chervintsi < c:
		return
	G.chervintsi -= c
	bd["build_until"] = G.clock
	G.chas.sim(0.001)
	G.changed.emit()
