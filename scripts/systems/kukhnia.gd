extends RefCounted
## Кухня й заготівля: рецепти, харч, тараня й сухарі.
## Спільний стан (гроші, ресурси, люди, будівлі, час) — у G; інші системи — через G.<система>.
## Свій стан система зберігає й відновлює сама: save_state() / load_state().

var SALT_PER_TARANYA := 0.25
## Раціон: кухня з кухарем годує всіх, скільки б людей не було. Рецепт вирішує, що з комори
## йде в казан і який бонус дає ситий хутір. Кращі страви відкриває рівень кухні.
var RECIPES: Dictionary = {}   # data/recipes.json
var KITCHEN_BUFFER_H := 6.0
const ZAHOT_MODES := {"off": "Не сушити", "taranya": "Тараня (з риби)", "sukhari": "Сухарі (із зерна)", "both": "Тараня й сухарі"}
var kitchen_recipe := "yushka"
var zahot_mode := "off"
var diet := ""
const RES_SOURCE := {"fish": "stavok", "grain": "pole", "honey": "pasika"}

# ================= Стан системи: нова гра, сейв =================

func reset() -> void:
	kitchen_recipe = "yushka"
	zahot_mode = "off"
	diet = ""


func save_state() -> Dictionary:
	return {"kitchen_recipe": kitchen_recipe, "zahot_mode": zahot_mode}


func load_state(d: Dictionary) -> void:
	kitchen_recipe = d["kitchen_recipe"]; zahot_mode = d["zahot_mode"]
	if not RECIPES.has(kitchen_recipe):
		kitchen_recipe = "yushka"

# ================= Кухня й заготівля =================


func _ready_of(r: String) -> float:
	var t := 0.0
	for b in G.buildings:
		if G.khutir.B(b).get("produces", "") == r and r in ["fish", "grain"]:
			t += G.buildings[b]["ready"]
	return t


## Взяти сировину: спершу з комори, потім просто з тоні чи поля.
func _take(r: String, amount: float) -> float:
	var a := minf(G.res[r], amount)
	G.res[r] -= a
	var rest := amount - a
	if rest > 0.0 and (r == "fish" or r == "grain"):
		for b in G.buildings:
			if rest <= 0.0:
				break
			if G.khutir.B(b).get("produces", "") == r:
				var t := minf(G.buildings[b]["ready"], rest)
				G.buildings[b]["ready"] -= t
				a += t
				rest -= t
	return a


## Сировина сухом'ятку, коли харчу нема: порівну з риби й зерна, скільки є.
func take_raw(amount: float) -> float:
	var avail_f: float = G.res["fish"] + _ready_of("fish")
	var avail_g: float = G.res["grain"] + _ready_of("grain")
	var total: float = avail_f + avail_g
	if total <= 0.0:
		return 0.0
	var take := minf(amount, total)
	var tf: float = take * avail_f / total
	return _take("fish", tf) + _take("grain", take - tf)


## Кухня з кухарем варить стільки, скільки з'їдять, і тримає запас на KITCHEN_BUFFER_H годин.
func run_kitchen(h: float) -> void:
	if G.khutir.workers_of_type("kukhnia").is_empty():
		return
	if recipe_locked(kitchen_recipe):
		kitchen_recipe = "yushka"
	var rec: Dictionary = RECIPES[kitchen_recipe]
	var out: float = rec["out"]
	var eat := G.liudy.home_count() * G.FOOD_PER_PERSON_H
	var want: float = eat * h + eat * KITCHEN_BUFFER_H - float(G.res["kharch"])
	want = minf(want, maxf(0.0, G.khutir.storage() - G.res["kharch"]))
	var units: float = want / out
	for r in rec["in"]:
		units = minf(units, (G.res[r] + _ready_of(r)) / float(rec["in"][r]))
	if units <= 0.0:
		return
	for r in rec["in"]:
		_take(r, units * float(rec["in"][r]))
	G.res["kharch"] += units * out


func run_zahotivlia(h: float) -> void:
	if zahot_mode == "off":
		return
	var units := type_rate("zahotivlia") * h
	if units <= 0.0:
		return
	units = minf(units, maxf(0.0, G.khutir.storage() - G.res["pryp"]))
	var src := "fish"
	if zahot_mode == "sukhari":
		src = "grain"
	elif zahot_mode == "both":
		src = "fish" if G.res["fish"] >= G.res["grain"] else "grain"
	units = minf(units, G.res[src])   # лише з комори: заготівля — свідоме рішення
	if units <= 0.0:
		return
	G.res[src] -= units
	var bonus := 0.0
	if src == "fish" and G.res["salt"] > 0.0:
		bonus = minf(units, G.res["salt"] / SALT_PER_TARANYA)
		bonus = minf(bonus, maxf(0.0, G.khutir.storage() - G.res["pryp"] - units))
		G.res["salt"] -= bonus * SALT_PER_TARANYA
	G.res["pryp"] += units + bonus


## Для UI: [харчу на год, {сировина: на год}]
func kitchen_has_raw() -> bool:
	for r in RECIPES[kitchen_recipe]["in"]:
		if G.res[r] + _ready_of(r) < 0.5:
			return false
	return true


## Кухня справна: є кухар і є з чого варити.
func kitchen_ok() -> bool:
	return not G.khutir.workers_of_type("kukhnia").is_empty() and kitchen_has_raw()


func kitchen_missing() -> String:
	var miss: Array[String] = []
	for r in RECIPES[kitchen_recipe]["in"]:
		if G.res[r] + _ready_of(r) < 0.5:
			miss.append(G.RES[r]["name"].to_lower())
	return ", ".join(miss)


## Для UI: [харчу на год, {сировина: на год}] — кухня варить рівно стільки, скільки їдять.
func kitchen_flow() -> Array:
	var rec: Dictionary = RECIPES[kitchen_recipe]
	var eat := G.liudy.home_count() * G.FOOD_PER_PERSON_H if kitchen_ok() else 0.0
	var ins := {}
	for r in rec["in"]:
		ins[r] = eat / float(rec["out"]) * float(rec["in"][r])
	return [eat, ins]


func recipe_locked(r: String) -> bool:
	return recipe_reason(r) != ""


## Чому страва недоступна: рівень кухні або нема звідки брати сировину.
func recipe_reason(r: String) -> String:
	if G.khutir.max_level("kukhnia") < int(RECIPES[r]["level"]):
		return "з %d рів." % int(RECIPES[r]["level"])
	for ing in RECIPES[r]["in"]:
		var src: String = RES_SOURCE.get(ing, "")
		if src != "" and G.khutir.max_level(src) < 1:
			return "нема %s" % {"stavok": "ставка", "pole": "поля", "pasika": "пасіки"}[src]
	return ""


func set_recipe(r: String) -> void:
	if not RECIPES.has(r) or recipe_locked(r):
		return
	kitchen_recipe = r
	G.changed.emit()


func set_zahot_mode(m: String) -> void:
	zahot_mode = m
	G.changed.emit()


func type_rate(t: String) -> float:
	var r := 0.0
	for b in G.khutir.of_type(t, 1):
		r += G.khutir.building_rate(b)
	return r
