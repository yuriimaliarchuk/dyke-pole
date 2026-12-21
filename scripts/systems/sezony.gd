extends RefCounted
## Сезони: весна-літо-осінь-зима, врожайність, ворожка.
## Спільний стан (гроші, ресурси, люди, будівлі, час) — у G; інші системи — через G.<система>.
## Свій стан система зберігає й відновлює сама: save_state() / load_state().

var SEASON_H := 168.0             # сезон = тиждень реального часу
const SEASON_NAMES := ["Весна", "Літо", "Осінь", "Зима"]
var YIELD := {"good": {"name": "врожайний", "mult": 1.3, "w": 1.0},
	"normal": {"name": "звичайний", "mult": 1.0, "w": 2.0},
	"bad": {"name": "неврожайний", "mult": 0.7, "w": 1.0}}
var WINTER_MULT := 0.6            # взимку поле, пасіка й кошара дають менше, і це відомо наперед
var REVEAL_H := 24.0              # без ворожки врожайність видно після першої доби сезону
var season_idx := 0
var season_end := 0.0
var season_yield := "normal"
var season_forecast := ""        # що сказала ворожка ("" — не ворожила)

# ================= Стан системи: нова гра, сейв =================

func reset() -> void:
	season_idx = 0
	season_end = G.clock + SEASON_H * 3600.0
	season_yield = "normal"
	season_forecast = "normal"   # перший сезон: старі люди кажуть, рік буде звичайний


func save_state() -> Dictionary:
	return {"season_idx": season_idx, "season_end": season_end, "season_yield": season_yield, "season_forecast": season_forecast}


func load_state(d: Dictionary) -> void:
	season_idx = int(d["season_idx"]); season_end = float(d["season_end"])
	season_yield = d["season_yield"]; season_forecast = d["season_forecast"]

# ================= Сезони =================


func supplies_need(kind: String, n: int, route: String = "solonyi") -> int:
	var pl: Dictionary = G.pokhody.place_of(kind, route)
	return int(ceil(n * float(pl["hours"]) * G.FOOD_PER_PERSON_H * G.rada.supplies_mult()))


func season_name() -> String:
	return SEASON_NAMES[season_idx % 4]


func is_winter() -> bool:
	return season_idx % 4 == 3


func season_start() -> float:
	return season_end - SEASON_H * 3600.0


func yield_known() -> bool:
	return season_idx == 0 or is_winter() or G.clock - season_start() >= REVEAL_H * 3600.0


func season_mult(b: String) -> float:
	var bd: Dictionary = G.khutir.B(b) if G.buildings.has(b) else G.BUILD.get(b, {})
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
	for p in G.people:
		if p["kind"] == "vorozhka":
			return true
	return false


func new_season() -> void:
	season_idx += 1
	season_yield = "normal" if is_winter() else _roll_yield()
	season_forecast = ""
	var text := ""
	if is_winter():
		text = "Прийшла зима. Поле, пасіка й кошара дають менше. Хто має запаси, той і зимує."
	elif has_vorozhka():
		var acc: float = G.PLACES["vorozhka"]["accuracy"]
		if randf() < acc:
			season_forecast = season_yield
		else:
			var others := YIELD.keys().filter(func(k): return k != season_yield)
			season_forecast = others[randi() % others.size()]
		text = "Настала %s. Ворожка довго дивилась на воду, а тоді сказала: «Рік буде %s»." % [season_name().to_lower(), YIELD[season_forecast]["name"]]
	else:
		text = "Настала %s. Яким буде врожай, покажуть перші збори." % season_name().to_lower()
	G.log_msg("Новий сезон: %s." % season_name())
	G.popups.append({"type": "result", "title": season_name(), "text": text})
	G.popup_ready.emit()
	G.changed.emit()


func buy_vorozhka() -> void:
	var cost: int = G.PLACES["vorozhka"]["cost"]
	if G.chervintsi < cost or G.liudy.free_housing() <= 0 or has_vorozhka():
		return
	G.chervintsi -= cost
	G.liudy.add_person({"name": "Ворожка Мотря", "kind": "vorozhka", "traits": []})
	G.lykho.add_lyho(25.0)
	if not is_winter() and not yield_known() and season_forecast == "":
		season_forecast = season_yield if randf() < float(G.PLACES["vorozhka"]["accuracy"]) else "normal"
	G.log_msg("На хуторі оселилась ворожка.")
	G.changed.emit()
