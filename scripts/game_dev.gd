extends "res://scripts/game_time.gd"
## Тестові інструменти (меню «Тест»): ресурси, люди, тренувальний бій.

## Тестова кнопка: подія на хуторі просто зараз (якщо жодна не чекає).
# ================= Для тестів (меню «Тест») =================

func dev_add(what: String, n: float) -> void:
	match what:
		"talers": talers += int(n)
		"chervintsi": chervintsi += int(n)
		"vplyv": vplyv += int(n)
		"lyho": add_lyho(n)
		"lad": lad = clampf(lad + n, 0.0, 100.0)
		_:
			if res.has(what):
				res[what] = maxf(0.0, float(res[what]) + n)
	changed.emit()


func dev_fill_storage() -> void:
	for r in res:
		res[r] = maxf(float(res[r]), float(storage()))
	changed.emit()


func dev_add_person(kind: String) -> void:
	var p := _add_person(make_person(kind))
	log_msg("Для тесту прийшов %s." % p["name"])
	changed.emit()


func dev_heal() -> void:
	for p in people:
		p["sick_until"] = 0.0
	changed.emit()


func dev_pevent() -> void:
	var pool := pevent_pool()
	if not pool.is_empty():
		popups.append({"type": "pevent", "id": pool[randi() % pool.size()]})
		popup_ready.emit()


## Похід, у якому бій ще попереду.
func dev_war_expedition() -> Variant:
	for e in expeditions:
		if e["kind"] == "war" and not e.get("battle_done", true):
			return e
	return null


func dev_battle_now() -> void:
	var e = dev_war_expedition()
	if e != null:
		e["battle_at"] = clock


func dev_finish_expeditions() -> void:
	for e in expeditions:
		if not e["waiting"]:
			e["end"] = clock
	advance(1.0)


## Тренувальний бій: чоловіки з хутора (до 5), без пороху й наслідків.
func dev_battle_party() -> Array:
	var out: Array = []
	for p in people:
		if p.get("sex", "m") != "f" and not p.get("away", false) and p["kind"] in ["hero", "kozak", "naimyt"]:
			out.append(p)
	out.sort_custom(func(a, b): return a["kind"] == "hero" and b["kind"] != "hero")
	return out.slice(0, 5)


## Набір для тренувального бою: [{"kind", "trait"}] і кількість ворожих ватаг. Порожній — люди з хутора.

const DEV_UNITS := [
	["hero", "", "Господар"], ["kozak", "", "Козак"], ["kozak", "voiak", "Козак-вояк"],
	["kozak", "buvalyi", "Козак бувалий"], ["kozak", "spivak", "Козак-співак"], ["naimyt", "", "Наймит"],
]


func dev_party() -> Array:
	var out: Array = []
	var i := 0
	for u in dev_setup["units"]:
		var p := make_person(u["kind"], "m")
		p["traits"] = [] if u["trait"] == "" else [u["trait"]]
		p["id"] = -100 - i
		if u["kind"] == "hero":
			p["name"] = "Ти"
		out.append(p)
		i += 1
	return out


func dev_battle(enemy: String, tac: String) -> Variant:
	var b = BattleSim.new()
	if dev_setup["units"].is_empty():
		b.setup(dev_battle_party(), enemy, tac, war_death_mult() < 1.0)
	else:
		b.setup(dev_party(), String(dev_setup.get("enemy", enemy)), tac, bool(dev_setup["osavul"]), int(dev_setup["enemy_n"]),
			{"weather": dev_setup.get("weather", "auto"), "deploy": true,
			"unlocks": {"strilci": true, "kinnota": true, "harmata": bool(dev_setup.get("cannon", true))}})
	return b


func force_event() -> void:
	for p in popups:
		if p["type"] == "event":
			return
	var ev := pick_event("khutir")
	if not ev.is_empty():
		popups.append({"type": "event", "event": ev["id"]})
		popup_ready.emit()
