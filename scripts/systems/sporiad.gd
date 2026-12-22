extends RefCounted
## Спорядження отаманів: зброя (вона ж тип ватаги в бою), шапка, колір жупана.
## Речі відкриваються раз і назавжди: кують і шиють на хуторі, купують на ярмарку чи за червінці, беруть трофеями.
## Що на кому — у полі людини p["gear"] = {"weapon", "hat", "zhupan"}. Опис речей — data/gear.json.
## Спільний стан (гроші, ресурси, люди, будівлі) — у G; інші системи — через G.<система>.

const SLOTS := ["weapon", "hat", "zhupan"]
const SLOT_NAMES := {"weapon": "Зброя", "hat": "Шапка", "zhupan": "Жупан"}
const DEFAULT := {"weapon": "kozacka", "hat": "shapka", "zhupan": "synii"}
## Назви змін сили для гравця
const MOD_TEXT := {"atk": "рукопашна", "def": "захист", "morale": "дух", "speed": "швидкість", "acc": "влучність",
	"hide": "влучність ворога по вас", "fear": "ворог втрачає духу", "fatigue": "утома"}

var MARKET_GEAR_N := 2
var TROPHY_CHANCE := 0.35
var GEAR: Dictionary = {}       # data/gear.json: слот -> id -> опис

var unlocked: Dictionary = {}   # id -> true
var offers: Array = []          # речі на ярмарку: [id]


# ================= Стан системи: нова гра, сейв =================

func reset() -> void:
	unlocked = {}
	for slot in SLOTS:
		for id in items(slot):
			if bool(item(id).get("get", {}).get("default", false)):
				unlocked[id] = true
	offers = []


func save_state() -> Dictionary:
	return {"unlocked": unlocked, "offers": offers}


func load_state(d: Dictionary) -> void:
	unlocked = d["unlocked"]
	offers = d["offers"]
	for id in DEFAULT.values():
		unlocked[id] = true


# ================= Речі =================

func items(slot: String) -> Array:
	return GEAR.get(slot, {}).keys()


func slot_of(id: String) -> String:
	for slot in SLOTS:
		if GEAR.get(slot, {}).has(id):
			return slot
	return ""


func item(id: String) -> Dictionary:
	var slot := slot_of(id)
	return GEAR[slot][id] if slot != "" else {}


func is_unlocked(id: String) -> bool:
	return unlocked.has(id)


## Чи може ця людина взяти річ (кінь — лише козакам і тобі).
func fits(p: Dictionary, id: String) -> bool:
	var kinds: Array = item(id).get("kinds", [])
	return kinds.is_empty() or p.get("kind", "") in kinds


## Хто може бути отаманом ватаги (кого вдягаємо).
func can_lead(p: Dictionary) -> bool:
	return p.get("kind", "") in ["hero", "kozak", "naimyt"] and p.get("sex", "m") != "f"


func gear_of(p: Dictionary) -> Dictionary:
	var g: Dictionary = p.get("gear", {})
	var out := {}
	for slot in SLOTS:
		var id: String = g.get(slot, DEFAULT[slot])
		out[slot] = id if is_unlocked(id) and fits(p, id) and slot_of(id) == slot else DEFAULT[slot]
	return out


## Причина, чому не можна вдягнути ("" — можна).
func equip_reason(p: Dictionary, id: String) -> String:
	if slot_of(id) == "":
		return "Нема такої речі"
	if not is_unlocked(id):
		return "Ще не маєте"
	if not fits(p, id):
		return "Лише для козаків і тебе"
	return ""


func equip(p: Dictionary, id: String) -> bool:
	if equip_reason(p, id) != "":
		return false
	if not p.has("gear"):
		p["gear"] = DEFAULT.duplicate()
	p["gear"][slot_of(id)] = id
	G.changed.emit()
	return true


## Сумарні зміни сили від шапки й жупана (зброя дає свої — окремо, бо залежить від типу в бою).
func look_mods(p: Dictionary) -> Dictionary:
	var g := gear_of(p)
	return merge_mods([item(g["hat"]).get("mods", {}), item(g["zhupan"]).get("mods", {})])


static func merge_mods(list: Array) -> Dictionary:
	var out := {}
	for mods in list:
		for k in mods:
			if k in ["atk", "acc", "hide", "fear", "fatigue"]:
				out[k] = float(out.get(k, 1.0)) * float(mods[k])
			else:
				out[k] = float(out.get(k, 0.0)) + float(mods[k])
	return out


## «дух +8, швидкість −1.5» — для підказок.
func mods_text(mods: Dictionary) -> String:
	var parts: Array[String] = []
	for k in mods:
		var v := float(mods[k])
		var t: String = MOD_TEXT.get(k, k)
		if k in ["atk", "acc", "fear", "fatigue", "hide"]:
			var pct := int(round((v - 1.0) * 100.0))
			parts.append("%s %s%d%%" % [t, "+" if pct > 0 else "−", absi(pct)])
		else:
			parts.append("%s %s%s" % [t, "+" if v > 0 else "−", str(snappedf(absf(v), 0.1)).trim_suffix(".0")])
	return ", ".join(parts)


# ================= Як дістати =================

## Що треба, щоб скувати чи пошити ("" — можна).
func craft_reason(id: String) -> String:
	var c: Dictionary = item(id).get("get", {}).get("craft", {})
	if c.is_empty():
		return "Цього не зробиш на хуторі"
	if is_unlocked(id):
		return "Уже маєте"
	var bt: String = c["building"]
	if G.khutir.max_level(bt) < int(c["level"]):
		return "Треба: %s %d рівня" % [G.BUILD[bt]["name"], int(c["level"])]
	for r in c["cost"]:
		var have: float = float(G.talers) if r == "talers" else float(G.res.get(r, 0))
		if have < float(c["cost"][r]):
			return "Бракує: %s" % (("талерів" if r == "talers" else G.RES[r]["name"].to_lower()))
	return ""


func craft(id: String) -> bool:
	if craft_reason(id) != "":
		return false
	var c: Dictionary = item(id)["get"]["craft"]
	for r in c["cost"]:
		if r == "talers":
			G.talers -= int(c["cost"][r])
		else:
			G.res[r] = float(G.res[r]) - float(c["cost"][r])
	_unlock(id, "Зроблено на хуторі")
	return true


func cost_text(id: String) -> String:
	var g: Dictionary = item(id).get("get", {})
	var parts: Array[String] = []
	if g.has("craft"):
		var c: Dictionary = g["craft"]
		var cost: Array[String] = []
		for r in c["cost"]:
			cost.append("%d %s" % [int(c["cost"][r]), "тал." if r == "talers" else G.RES[r]["name"].to_lower()])
		parts.append("%s: %s" % [G.BUILD[c["building"]]["name"], ", ".join(cost)])
	if g.has("market"):
		parts.append("ярмарок ~%d тал." % int(g["market"]))
	if g.has("cherv"):
		parts.append("%d червінців" % int(g["cherv"]))
	if g.has("trophy"):
		parts.append("трофей із бою")
	return " · ".join(parts)


func cherv_price(id: String) -> int:
	return int(item(id).get("get", {}).get("cherv", 0))


func buy_cherv(id: String) -> bool:
	var price := cherv_price(id)
	if price <= 0 or is_unlocked(id) or G.chervintsi < price:
		return false
	G.chervintsi -= price
	_unlock(id, "Куплено")
	return true


## Ярмарок: кілька речей, що оновлюються разом із охочими до найму.
func refresh_offers() -> void:
	var pool: Array = []
	for slot in SLOTS:
		for id in items(slot):
			if item(id).get("get", {}).has("market") and not is_unlocked(id):
				pool.append(id)
	pool.shuffle()
	offers = pool.slice(0, MARKET_GEAR_N)


func market_price(id: String) -> int:
	return int(round(int(item(id).get("get", {}).get("market", 0)) * G.rada.buy_mult()))


func buy_market(id: String) -> bool:
	if not id in offers or is_unlocked(id) or G.talers < market_price(id):
		return false
	G.talers -= market_price(id)
	offers.erase(id)
	_unlock(id, "Куплено на ярмарку")
	return true


## Після перемоги: інколи лишається ворожа річ. Повертає id або "".
func roll_trophy(enemy: String) -> String:
	if randf() >= TROPHY_CHANCE:
		return ""
	var pool: Array = []
	for slot in SLOTS:
		for id in items(slot):
			if enemy in item(id).get("get", {}).get("trophy", []) and not is_unlocked(id):
				pool.append(id)
	if pool.is_empty():
		return ""
	var id: String = pool[randi() % pool.size()]
	_unlock(id, "Трофей")
	return id


func _unlock(id: String, how: String) -> void:
	unlocked[id] = true
	G.log_msg("%s: %s — %s." % [how, SLOT_NAMES[slot_of(id)].to_lower(), item(id)["name"]])
	G.sfx.emit("coins")
	G.changed.emit()


# ================= Для бою =================

## Які типи ватаг відкриті (зброя = тип).
func battle_unlocks() -> Dictionary:
	var out := {"strilci": false, "kinnota": false}
	for id in unlocked:
		var ut: String = item(id).get("utype", "")
		if out.has(ut):
			out[ut] = true
	return out


## Що бій має знати про кожного отамана: тип зі зброї, зміни сили, колір жупана.
func battle_gear(party: Array) -> Dictionary:
	var out := {}
	for p in party:
		var g := gear_of(p)
		var w := item(g["weapon"])
		out[int(p.get("id", -1))] = {"utype": w.get("utype", "kozaky"), "wmods": w.get("mods", {}), "mods": look_mods(p),
			"cloth": item(g["zhupan"]).get("color", "")}
	return out
