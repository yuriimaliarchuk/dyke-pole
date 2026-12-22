extends RefCounted
## Походи: загони, торгівля, митниці, бої та їхні наслідки.
## Спільний стан (гроші, ресурси, люди, будівлі, час) — у G; інші системи — через G.<система>.
## Свій стан система зберігає й відновлює сама: save_state() / load_state().

const BattleSim = preload("res://scripts/battle.gd")
var BRIBE_SHARE := 0.06           # хабар: частка вартості товару, талерами одразу
var BRIBE_CAUGHT := 0.3
var DETOUR_EXTRA := 0.25          # обхід: на скільки довша дорога
var DETOUR_BANDITS := 0.3
var WAR_TALERS_PER := 150
var WAR_VPLYV_PER := 6
var expeditions: Array = []
const ENEMY_KINDS := ["zaloha", "zaloha", "rozizd", "chambul"]   # залога трапляється найчастіше
var CANNON_POWDER := 20
var VOHON_POWDER := 2          # додатковий порох на кожного для «вогню з рушниць»
var WOUND_H := 24.0
var WIN_MULT := 1.4
var LOSE_MULT := 0.35
var RETREAT_MULT := 0.5
var WIN_VPLYV := 10

# ================= Стан системи: нова гра, сейв =================

func reset() -> void:
	expeditions = []


func save_state() -> Dictionary:
	return {"expeditions": expeditions}


func load_state(d: Dictionary) -> void:
	expeditions = d["expeditions"]
	# гонець чекав відповіді, коли гру закрили: бій повертаємо, решту відпускаємо далі
	for e in expeditions:
		if e.get("waiting", false):
			if e["kind"] == "war" and e.get("battle_done", false) and not e.get("fought", false):
				G.popups.append({"type": "battle", "exp": int(e["id"]), "enemy": e.get("enemy", "zaloha")})
			else:
				e["waiting"] = false

func place_of(kind: String, route: String) -> Dictionary:
	return G.ROUTES[route] if kind == "trade" else G.PLACES["pokhid"]


# ================= Походи =================


func free_people() -> Array:
	var out: Array = []
	for p in G.people:
		if not p["away"]:
			out.append(p)
	return out


## Хто піде в похід: спершу ті, хто без роботи, потім решта.
func pick_party(n: int, kind: String) -> Array:
	var cand := free_people().filter(func(p): return G.liudy.can_go_kind(p, kind))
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
	var rt: Dictionary = G.ROUTES[route]
	var cap: int = int(rt["carry"]) * n
	var goods: Array = rt["goods"].duplicate()
	goods.sort_custom(func(a, b): return float(G.RES[a]["crimea"]) > float(G.RES[b]["crimea"]))
	var cargo := {}
	for r in goods:
		var keep := 0
		if r == "fish" or r == "grain":
			keep = 20      # трохи риби й зерна лишаємо кухні
		var take := mini(int(G.res[r]) - keep, cap)
		if take > 0:
			cargo[r] = take
			cap -= take
	return cargo


func trade_value(cargo: Dictionary, route: String = "solonyi") -> int:
	var v := 0.0
	for r in cargo:
		v += cargo[r] * float(G.RES[r]["crimea"])
	return int(v * float(G.ROUTES[route]["price"]))


func route_reason(route: String) -> String:
	var rk: int = int(G.ROUTES[route]["rank"])
	if G.rank_index() < rk:
		return "Шлях відкривається зі званням «%s»" % G.RANKS[rk]["name"]
	return ""


func expedition_reason(kind: String, n: int, route: String = "solonyi") -> String:
	var place: Dictionary = place_of(kind, route)
	if kind == "war" and G.rada.kosh_party == "porta":
		return "Кошовий у мирі з Портою: походи заборонені до нових виборів"
	if kind == "trade" and route_reason(route) != "":
		return route_reason(route)
	if n < int(place["min_people"]):
		return "Потрібно щонайменше %d людей" % int(place["min_people"])
	if free_people().filter(func(p): return G.liudy.can_go_kind(p, kind)).size() < n:
		return "Стільки людей без роботи чи з додаткових місць немає" + (" (жінки на війну не йдуть)" if kind == "war" else "")
	if G.res["pryp"] < G.sezony.supplies_need(kind, n, route):
		return "Бракує припасів: треба %d, є %d" % [G.sezony.supplies_need(kind, n, route), int(G.res["pryp"])]
	if kind == "trade" and trade_cargo(n, route).is_empty():
		var names: Array[String] = []
		for r in G.ROUTES[route]["goods"]:
			names.append(G.RES[r]["name"].to_lower())
		return "Нема чого везти: на цьому шляху беруть %s" % ", ".join(names)
	if kind == "war":
		if G.rank_index() < 1:
			return "Товариство кличе лише господарів"
		if G.res["powder"] < n * int(place["powder_per"]):
			return "Потрібно пороху: %d" % (n * int(place["powder_per"]))
	return ""


func start_expedition(kind: String, n: int, route: String = "solonyi") -> void:
	if expedition_reason(kind, n, route) != "":
		return
	var place: Dictionary = place_of(kind, route)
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
			G.liudy.normalize_slots(b)
	G.res["pryp"] -= float(G.sezony.supplies_need(kind, n, route))
	var cargo := {}
	if kind == "trade":
		cargo = trade_cargo(n, route)
		for r in cargo:
			G.res[r] -= cargo[r]
	else:
		G.res["powder"] -= n * int(place["powder_per"])
	var dur := float(place["hours"]) * 3600.0 * (G.rada.expedition_speed() if kind == "trade" else 1.0)
	var danger := float(place.get("danger", 0.25))
	var e := {"id": G.next_id, "kind": kind, "route": route, "people": ids, "cargo": cargo, "start": G.clock, "end": G.clock + dur,
		"event_at": G.clock + dur * randf_range(0.35, 0.7), "event_done": randf() > danger,
		"waiting": false, "mult": 1.0, "deaths": 0, "events": [], "customs": [], "log": []}
	if kind == "war":
		e["event_done"] = true
		e["battle_at"] = G.clock + dur * randf_range(0.3, 0.6)
		e["battle_done"] = false
		e["enemy"] = ENEMY_KINDS.pick_random()
	if kind == "trade":
		var cs: Array = place["customs"]
		for i in cs.size():
			e["customs"].append({"name": cs[i], "at": G.clock + dur * float(i + 1) / float(cs.size() + 1) * 0.9, "done": false})
	G.next_id += 1
	expeditions.append(e)
	G.log_msg("%s: вирушило %d людей." % [place["name"], n] if kind == "war" else "Валка рушила: %s, %d людей." % [place["name"], n])
	G.changed.emit()
# ================= Митниці =================


func bribe_cost(e: Dictionary) -> int:
	return maxi(5, int(trade_value(e["cargo"], e.get("route", "solonyi")) * BRIBE_SHARE))


func _has_trait(e: Dictionary, t: String) -> bool:
	for pid in e["people"]:
		var p = G.liudy.person_by_id(int(pid))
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
			e["mult"] = float(e["mult"]) * (1.0 - G.rada.duty())
			txt = "Митник перелічив вози й узяв своє, %d%% товару. Валка йде далі." % int(round(G.rada.duty() * 100))
			e["log"].append("%s: заплатили мито." % cname)
		"bribe":
			var cost := bribe_cost(e)
			if G.talers < cost:
				return resolve_customs(eid, idx, "pay")
			G.talers -= cost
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
	G.changed.emit()
	return txt


func expedition_by_id(eid: int) -> Variant:
	for e in expeditions:
		if int(e["id"]) == eid:
			return e
	return null
# ================= Бої =================


func battle_party(eid: int) -> Array:
	var e = expedition_by_id(eid)
	var out: Array = []
	if e == null:
		return out
	for pid in e["people"]:
		var p = G.liudy.person_by_id(int(pid))
		if p != null:
			out.append(p)
	return out


func tactic_reason(_eid: int, _tac: String) -> String:
	return ""     # тактик до бою більше нема


## Створює бій для походу. Порох за «вогонь» береться одразу.
## Що з хутора доступне в бою: стрільці (кузня 2), кіннота (варта 2), гармата (кузня 3 і порох).
func battle_unlocks() -> Dictionary:
	var out := G.sporiad.battle_unlocks()   # стрільці й кіннота — якщо є така зброя
	out["harmata"] = G.khutir.max_level("kuznia") >= 3 and float(G.res["powder"]) >= CANNON_POWDER
	return out


func new_battle(eid: int, tac: String, deploy := true) -> Variant:
	var e = expedition_by_id(eid)
	if e == null or tactic_reason(eid, tac) != "":
		return null
	var un := battle_unlocks()
	if un["harmata"]:
		G.res["powder"] = float(G.res["powder"]) - CANNON_POWDER     # заряди для гармати
	var b = BattleSim.new()
	var party := battle_party(eid)
	b.setup(party, e.get("enemy", "zaloha"), tac, G.rada.war_death_mult() < 1.0, -1,
		{"weather": "auto", "unlocks": un, "deploy": deploy, "gear": G.sporiad.battle_gear(party)})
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
		var p = G.liudy.person_by_id(int(pid))
		if p != null:
			p["sick_until"] = float(e["end"]) + WOUND_H * 3600.0
			wounded.append("ти сам" if p["kind"] == "hero" else p["name"])
	for pid in cas["dead"]:
		var p = G.liudy.person_by_id(int(pid))
		if p != null:
			dead.append(p["name"])
			e["people"].erase(p["id"])
			G.liudy.person_gone(p, true)
			G.people.erase(p)
	e["deaths"] = 0
	e["fought"] = true
	if b.won:
		e["mult"] = float(e["mult"]) * WIN_MULT
		G.vplyv += WIN_VPLYV
		lines.append("Перемога над ворогом: %s. Здобич буде більша, вплив +%d." % [en_name.to_lower(), WIN_VPLYV])
		var tr := G.sporiad.roll_trophy(b.enemy)
		if tr != "":
			lines.append("[color=#8a5a10]Трофей: %s! Тепер його можна вдягнути у вікні спорядження.[/color]" % G.sporiad.item(tr)["name"].to_lower())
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
	G.stats["battles"] = int(G.stats.get("battles", 0)) + 1
	if b.won:
		G.stats["battles_won"] = int(G.stats.get("battles_won", 0)) + 1
	e["waiting"] = false
	G.sfx.emit("built" if b.won else "sad")
	G.changed.emit()
	return "\n".join(lines)


func party_power(e: Dictionary) -> float:
	var pw := 0.0
	for pid in e["people"]:
		var p = G.liudy.person_by_id(int(pid))
		if p == null:
			continue
		var m := 1.0
		for t in p["traits"]:
			m *= float(G.TRAITS[t].get("war", 1.0))
		pw += m
	return pw


func finish_expedition(e: Dictionary) -> void:
	expeditions.erase(e)
	var lines: Array[String] = []
	var party: Array = []
	for pid in e["people"]:
		var p = G.liudy.person_by_id(int(pid))
		if p != null:
			party.append(p)
	var title := ""
	if e["kind"] == "trade":
		var route: String = e.get("route", "solonyi")
		var rt: Dictionary = G.ROUTES[route]
		title = "Валка повернулася: %s" % rt["name"]
		var bonus := 1.0
		for p in party:
			if "pyiak" in p["traits"]:
				bonus = float(G.TRAITS["pyiak"]["trade"])
		var got := int(trade_value(e["cargo"], route) * float(e["mult"]) * bonus)
		G.talers += got
		G.stats["earned"] = int(G.stats["earned"]) + got
		var parts: Array[String] = []
		for r in e["cargo"]:
			parts.append("%s ×%d" % [G.RES[r]["name"].to_lower(), int(e["cargo"][r])])
		for l in e.get("log", []):
			lines.append(l)
		lines.append("Продали %s." % ", ".join(parts))
		lines.append("Виторг: [b]%d талерів[/b]." % got)
		var salt := int(round(float(rt["salt_per"]) * party.size() * clampf(float(e["mult"]), 0.5, 1.0)))
		salt = mini(salt, maxi(0, G.khutir.storage() - int(G.res["salt"])))
		if salt > 0:
			G.res["salt"] += salt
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
				if p["kind"] != "hero" and randf() < 0.1 * safety * G.rada.war_death_mult():
					deaths += 1
		deaths = mini(deaths, maxi(0, party.size() - 1))
		var dead_names: Array[String] = []
		var victims := party.filter(func(p): return p["kind"] != "hero")
		victims.shuffle()
		for i in mini(deaths, victims.size()):
			dead_names.append(victims[i]["name"])
			G.liudy.person_gone(victims[i], true)
			G.people.erase(victims[i])
			party.erase(victims[i])
		var got := int(WAR_TALERS_PER * e["people"].size() * randf_range(0.7, 1.3) * float(e["mult"]) * G.rada.war_mult())
		var vp: int = WAR_VPLYV_PER * e["people"].size()
		G.talers += got
		G.vplyv += vp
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
	G.stats["expeditions"][e["kind"]] = int(G.stats["expeditions"].get(e["kind"], 0)) + 1
	G.log_msg(title + ".")
	G.popups.append({"type": "result", "title": title, "text": "\n".join(lines)})
	G.sfx.emit("built")
	G.popup_ready.emit()
	G.changed.emit()
