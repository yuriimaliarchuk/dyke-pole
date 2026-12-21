extends "res://scripts/game_khutir.gd"
## Походи: загони, торгівля, митниці, бої й їхні наслідки.

# ================= Походи =================

func free_people() -> Array:
	var out: Array = []
	for p in people:
		if not p["away"]:
			out.append(p)
	return out


## Хто піде в похід: спершу ті, хто без роботи, потім решта.
func pick_party(n: int, kind: String) -> Array:
	var cand := free_people().filter(func(p): return can_go_kind(p, kind))
	cand.sort_custom(func(a, b):
		var sa := _party_score(a, kind)
		var sb := _party_score(b, kind)
		return sa > sb)
	return cand.slice(0, n)


func _party_score(p: Dictionary, kind: String) -> float:
	var s := 0.0 if p["job"] != "" else 10.0
	if kind == "war" and "voiak" in p["traits"]:
		s += 5.0
	if kind == "trade" and "pyiak" in p["traits"]:
		s += 3.0
	if "buvalyi" in p["traits"]:
		s += 2.0
	return s


## Що візьме валка: найдорожче добро зі списку шляху, поки є місце на возах.
func trade_cargo(n: int, route: String = "solonyi") -> Dictionary:
	var rt: Dictionary = ROUTES[route]
	var cap: int = int(rt["carry"]) * n
	var goods: Array = rt["goods"].duplicate()
	goods.sort_custom(func(a, b): return float(RES[a]["crimea"]) > float(RES[b]["crimea"]))
	var cargo := {}
	for r in goods:
		var keep := 0
		if r == "fish" or r == "grain":
			keep = 20      # трохи риби й зерна лишаємо кухні
		var take := mini(int(res[r]) - keep, cap)
		if take > 0:
			cargo[r] = take
			cap -= take
	return cargo


func trade_value(cargo: Dictionary, route: String = "solonyi") -> int:
	var v := 0.0
	for r in cargo:
		v += cargo[r] * float(RES[r]["crimea"])
	return int(v * float(ROUTES[route]["price"]))


func route_reason(route: String) -> String:
	var rk: int = int(ROUTES[route]["rank"])
	if rank_index() < rk:
		return "Шлях відкривається зі званням «%s»" % RANKS[rk]["name"]
	return ""


func expedition_reason(kind: String, n: int, route: String = "solonyi") -> String:
	var place: Dictionary = _place(kind, route)
	if kind == "war" and kosh_party == "porta":
		return "Кошовий у мирі з Портою: походи заборонені до нових виборів"
	if kind == "trade" and route_reason(route) != "":
		return route_reason(route)
	if n < int(place["min_people"]):
		return "Потрібно щонайменше %d людей" % int(place["min_people"])
	if free_people().filter(func(p): return can_go_kind(p, kind)).size() < n:
		return "Стільки людей без роботи чи з додаткових місць немає" + (" (жінки на війну не йдуть)" if kind == "war" else "")
	if res["pryp"] < supplies_need(kind, n, route):
		return "Бракує припасів: треба %d, є %d" % [supplies_need(kind, n, route), int(res["pryp"])]
	if kind == "trade" and trade_cargo(n, route).is_empty():
		var names: Array[String] = []
		for r in ROUTES[route]["goods"]:
			names.append(RES[r]["name"].to_lower())
		return "Нема чого везти: на цьому шляху беруть %s" % ", ".join(names)
	if kind == "war":
		if rank_index() < 1:
			return "Товариство кличе лише господарів"
		if res["powder"] < n * int(place["powder_per"]):
			return "Потрібно пороху: %d" % (n * int(place["powder_per"]))
	return ""


func start_expedition(kind: String, n: int, route: String = "solonyi") -> void:
	if expedition_reason(kind, n, route) != "":
		return
	var place: Dictionary = _place(kind, route)
	var party := pick_party(n, kind)
	var ids: Array = []
	var jobs := {}
	for p in party:
		jobs[p["job"]] = true
		p["away"] = true
		p["job"] = ""
		p["slot"] = ""
		ids.append(p["id"])
	for b in jobs:
		if b != "":
			_normalize_slots(b)
	res["pryp"] -= float(supplies_need(kind, n, route))
	var cargo := {}
	if kind == "trade":
		cargo = trade_cargo(n, route)
		for r in cargo:
			res[r] -= cargo[r]
	else:
		res["powder"] -= n * int(place["powder_per"])
	var dur := float(place["hours"]) * 3600.0 * (expedition_speed() if kind == "trade" else 1.0)
	var danger := float(place.get("danger", 0.25))
	var e := {"id": next_id, "kind": kind, "route": route, "people": ids, "cargo": cargo, "start": clock, "end": clock + dur,
		"event_at": clock + dur * randf_range(0.35, 0.7), "event_done": randf() > danger,
		"waiting": false, "mult": 1.0, "deaths": 0, "events": [], "customs": [], "log": []}
	if kind == "war":
		e["event_done"] = true
		e["battle_at"] = clock + dur * randf_range(0.3, 0.6)
		e["battle_done"] = false
		e["enemy"] = ENEMY_KINDS.pick_random()
	if kind == "trade":
		var cs: Array = place["customs"]
		for i in cs.size():
			e["customs"].append({"name": cs[i], "at": clock + dur * float(i + 1) / float(cs.size() + 1) * 0.9, "done": false})
	next_id += 1
	expeditions.append(e)
	log_msg("%s: вирушило %d людей." % [place["name"], n] if kind == "war" else "Валка рушила: %s, %d людей." % [place["name"], n])
	changed.emit()


# ================= Митниці =================

func bribe_cost(e: Dictionary) -> int:
	return maxi(5, int(trade_value(e["cargo"], e.get("route", "solonyi")) * BRIBE_SHARE))


func _has_trait(e: Dictionary, t: String) -> bool:
	for pid in e["people"]:
		var p = person_by_id(int(pid))
		if p != null and t in p["traits"]:
			return true
	return false


## Рішення на митниці: "pay" — мито, "bribe" — хабар, "detour" — обхід манівцями.
func resolve_customs(eid: int, idx: int, choice: String) -> String:
	var e = expedition_by_id(eid)
	if e == null:
		return ""
	var cname: String = e["customs"][idx]["name"]
	var txt := ""
	match choice:
		"pay":
			e["mult"] = float(e["mult"]) * (1.0 - duty())
			txt = "Митник перелічив вози й узяв своє, %d%% товару. Валка йде далі." % int(round(duty() * 100))
			e["log"].append("%s: заплатили мито." % cname)
		"bribe":
			var cost := bribe_cost(e)
			if talers < cost:
				return resolve_customs(eid, idx, "pay")
			talers -= cost
			if randf() < BRIBE_CAUGHT:
				e["mult"] = float(e["mult"]) * 0.7
				txt = "Митник гроші взяв, а тоді покликав старшого. Хабар пропав, і третину товару забрали «в казну»."
				e["log"].append("%s: на хабарі попалися, втратили третину товару." % cname)
			else:
				txt = "Митник подивився в інший бік. Валка пройшла, ніхто й воза не відкрив."
				e["log"].append("%s: пройшли за хабар." % cname)
		"detour":
			var dur := float(e["end"]) - float(e["start"])
			e["end"] = float(e["end"]) + dur * DETOUR_EXTRA
			var risk := DETOUR_BANDITS * (0.5 if _has_trait(e, "buvalyi") else 1.0)
			if randf() < risk:
				e["mult"] = float(e["mult"]) * 0.75
				txt = "Манівцями йшли довго, а в балці чекали розбійники. Відбилися, та чверть товару лишили в степу."
				e["log"].append("%s: обійшли манівцями, але втратили чверть товару на розбійниках." % cname)
			else:
				txt = "Степом, балками, без доріг. Довше, зате мита ніхто не взяв."
				e["log"].append("%s: обійшли манівцями без мита." % cname)
	e["waiting"] = false
	changed.emit()
	return txt


func expedition_by_id(eid: int) -> Variant:
	for e in expeditions:
		if int(e["id"]) == eid:
			return e
	return null


# ================= Бої =================

const BattleSim = preload("res://scripts/battle.gd")
const ENEMY_KINDS := ["zaloha", "zaloha", "rozizd", "chambul"]   # залога трапляється найчастіше
var CANNON_POWDER := 20
var VOHON_POWDER := 2          # додатковий порох на кожного для «вогню з рушниць»
var WOUND_H := 24.0
var WIN_MULT := 1.4
var LOSE_MULT := 0.35
var RETREAT_MULT := 0.5
var WIN_VPLYV := 10


func battle_party(eid: int) -> Array:
	var e = expedition_by_id(eid)
	var out: Array = []
	if e == null:
		return out
	for pid in e["people"]:
		var p = person_by_id(int(pid))
		if p != null:
			out.append(p)
	return out


func tactic_reason(_eid: int, _tac: String) -> String:
	return ""     # тактик до бою більше нема


## Створює бій для походу. Порох за «вогонь» береться одразу.
## Що з хутора доступне в бою: стрільці (кузня 2), кіннота (варта 2), гармата (кузня 3 і порох).
func battle_unlocks() -> Dictionary:
	return {
		"strilci": max_level("kuznia") >= 2,
		"kinnota": max_level("varta") >= 2,
		"harmata": max_level("kuznia") >= 3 and float(res["powder"]) >= CANNON_POWDER,
	}


func new_battle(eid: int, tac: String, deploy := true) -> Variant:
	var e = expedition_by_id(eid)
	if e == null or tactic_reason(eid, tac) != "":
		return null
	var un := battle_unlocks()
	if un["harmata"]:
		res["powder"] = float(res["powder"]) - CANNON_POWDER     # заряди для гармати
	var b = BattleSim.new()
	b.setup(battle_party(eid), e.get("enemy", "zaloha"), tac, war_death_mult() < 1.0, -1,
		{"weather": "auto", "unlocks": un, "deploy": deploy})
	return b


## Бій без глядача: той самий розрахунок миттєво.
func auto_battle(eid: int, tac: String) -> String:
	var b = new_battle(eid, tac, false)
	if b == null:
		return ""
	b.run_auto()
	return finish_battle(eid, b)


## Наслідки бою: поранені лежать добу після повернення, загиблі не повертаються.
func finish_battle(eid: int, b) -> String:
	var e = expedition_by_id(eid)
	if e == null:
		return ""
	var cas: Dictionary = b.casualties()
	var en_name: String = BattleSim.ENEMIES[b.enemy]["name"]
	var lines: Array[String] = []
	var wounded: Array[String] = []
	var dead: Array[String] = []
	for pid in cas["wounded"]:
		var p = person_by_id(int(pid))
		if p != null:
			p["sick_until"] = float(e["end"]) + WOUND_H * 3600.0
			wounded.append("ти сам" if p["kind"] == "hero" else p["name"])
	for pid in cas["dead"]:
		var p = person_by_id(int(pid))
		if p != null:
			dead.append(p["name"])
			e["people"].erase(p["id"])
			_person_gone(p, true)
			people.erase(p)
	e["deaths"] = 0
	e["fought"] = true
	if b.won:
		e["mult"] = float(e["mult"]) * WIN_MULT
		vplyv += WIN_VPLYV
		lines.append("Перемога над ворогом: %s. Здобич буде більша, вплив +%d." % [en_name.to_lower(), WIN_VPLYV])
	elif b.retreated:
		e["mult"] = float(e["mult"]) * RETREAT_MULT
		lines.append("Відступили від ворога (%s). Здобичі буде мало." % en_name.to_lower())
	else:
		e["mult"] = float(e["mult"]) * LOSE_MULT
		lines.append("Бій програно (%s). Повертаються майже ні з чим." % en_name.to_lower())
	lines.append("Ворогів упало: %d з %d. У наших ватагах упало: %d з %d." % [int(cas["enemy_down"]), int(cas["enemy_total"]), int(cas["our_down"]), int(cas["our_total"])])
	if not wounded.is_empty():
		lines.append("Отамани поранені, добу після повернення не працюватимуть: %s." % ", ".join(wounded))
	if not dead.is_empty():
		lines.append("[color=#8a2f1f]Полягли: %s. Вічна пам'ять.[/color]" % ", ".join(dead))
	elif wounded.is_empty():
		lines.append("Отамани всі цілі.")
	e["log"].append(lines[0])
	if not dead.is_empty():
		e["log"].append("[color=#8a2f1f]Полягли в бою: %s.[/color]" % ", ".join(dead))
	stats["battles"] = int(stats.get("battles", 0)) + 1
	if b.won:
		stats["battles_won"] = int(stats.get("battles_won", 0)) + 1
	e["waiting"] = false
	sfx.emit("built" if b.won else "sad")
	changed.emit()
	return "\n".join(lines)


func party_power(e: Dictionary) -> float:
	var pw := 0.0
	for pid in e["people"]:
		var p = person_by_id(int(pid))
		if p == null:
			continue
		var m := 1.0
		for t in p["traits"]:
			m *= float(TRAITS[t].get("war", 1.0))
		pw += m
	return pw


func _finish_expedition(e: Dictionary) -> void:
	expeditions.erase(e)
	var lines: Array[String] = []
	var party: Array = []
	for pid in e["people"]:
		var p = person_by_id(int(pid))
		if p != null:
			party.append(p)
	var title := ""
	if e["kind"] == "trade":
		var route: String = e.get("route", "solonyi")
		var rt: Dictionary = ROUTES[route]
		title = "Валка повернулася: %s" % rt["name"]
		var bonus := 1.0
		for p in party:
			if "pyiak" in p["traits"]:
				bonus = float(TRAITS["pyiak"]["trade"])
		var got := int(trade_value(e["cargo"], route) * float(e["mult"]) * bonus)
		talers += got
		stats["earned"] = int(stats["earned"]) + got
		var parts: Array[String] = []
		for r in e["cargo"]:
			parts.append("%s ×%d" % [RES[r]["name"].to_lower(), int(e["cargo"][r])])
		for l in e.get("log", []):
			lines.append(l)
		lines.append("Продали %s." % ", ".join(parts))
		lines.append("Виторг: [b]%d талерів[/b]." % got)
		var salt := int(round(float(rt["salt_per"]) * party.size() * clampf(float(e["mult"]), 0.5, 1.0)))
		salt = mini(salt, maxi(0, storage() - int(res["salt"])))
		if salt > 0:
			res["salt"] += salt
			lines.append("Привезли солі: [b]%d[/b]." % salt)
		if bonus > 1.0:
			lines.append("Пияк у валці знав усіх корчмарів: +20%.")
	else:
		title = "Загін повернувся з походу"
		var safety := 1.0
		for p in party:
			if "buvalyi" in p["traits"]:
				safety = 0.5
		var deaths := int(e["deaths"])
		if not e.get("fought", false):
			for p in party:
				if p["kind"] != "hero" and randf() < 0.1 * safety * war_death_mult():
					deaths += 1
		deaths = mini(deaths, maxi(0, party.size() - 1))
		var dead_names: Array[String] = []
		var victims := party.filter(func(p): return p["kind"] != "hero")
		victims.shuffle()
		for i in mini(deaths, victims.size()):
			dead_names.append(victims[i]["name"])
			_person_gone(victims[i], true)
			people.erase(victims[i])
			party.erase(victims[i])
		var got := int(WAR_TALERS_PER * e["people"].size() * randf_range(0.7, 1.3) * float(e["mult"]) * war_mult())
		var vp: int = WAR_VPLYV_PER * e["people"].size()
		talers += got
		vplyv += vp
		for l in e.get("log", []):
			lines.append(l)
		lines.append("Здобич: [b]%d талерів[/b], вплив +%d." % [got, vp])
		if e.get("fought", false) and dead_names.is_empty():
			pass
		elif dead_names.is_empty():
			lines.append("Усі повернулися живими.")
		else:
			lines.append("[color=#8a2f1f]Не повернулися: %s. Вічна пам'ять.[/color]" % ", ".join(dead_names))
	for p in party:
		p["away"] = false
	stats["expeditions"][e["kind"]] = int(stats["expeditions"].get(e["kind"], 0)) + 1
	log_msg(title + ".")
	popups.append({"type": "result", "title": title, "text": "\n".join(lines)})
	sfx.emit("built")
	popup_ready.emit()
	changed.emit()
