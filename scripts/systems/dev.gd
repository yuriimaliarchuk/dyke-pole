extends RefCounted
## Тестові інструменти (меню «Тест»): ресурси, люди, тренувальний бій.
## Спільний стан (гроші, ресурси, люди, будівлі, час) — у G; інші системи — через G.<система>.
## Свій стан система зберігає й відновлює сама: save_state() / load_state().

const BattleSim = preload("res://scripts/battle.gd")
var dev_setup := {"units": [{"kind": "hero", "trait": ""}, {"kind": "kozak", "trait": ""}, {"kind": "kozak", "trait": "voiak"}, {"kind": "naimyt", "trait": ""}],
	"enemy_n": 4, "osavul": false, "enemy": "zaloha", "weather": "auto", "cannon": true}
const DEV_UNITS := [
	["hero", "", "Господар"], ["kozak", "", "Козак"], ["kozak", "voiak", "Козак-вояк"],
	["kozak", "buvalyi", "Козак бувалий"], ["kozak", "spivak", "Козак-співак"], ["naimyt", "", "Наймит"],
]


## Тестова кнопка: подія на хуторі просто зараз (якщо жодна не чекає).

# ================= Стан системи: нова гра, сейв =================

## Тестовий набір не зберігається між запусками.
func reset() -> void:
	pass


func save_state() -> Dictionary:
	return {}


func load_state(_d: Dictionary) -> void:
	pass

# ================= Для тестів (меню «Тест») =================


func dev_add(what: String, n: float) -> void:
	match what:
		"talers": G.talers += int(n)
		"chervintsi": G.chervintsi += int(n)
		"vplyv": G.vplyv += int(n)
		"lyho": G.lykho.add_lyho(n)
		"lad": G.lad = clampf(G.lad + n, 0.0, 100.0)
		_:
			if G.res.has(what):
				G.res[what] = maxf(0.0, float(G.res[what]) + n)
	G.changed.emit()


func dev_fill_storage() -> void:
	for r in G.res:
		G.res[r] = maxf(float(G.res[r]), float(G.khutir.storage()))
	G.changed.emit()


func dev_add_person(kind: String) -> void:
	var p := G.liudy.add_person(G.liudy.make_person(kind))
	G.log_msg("Для тесту прийшов %s." % p["name"])
	G.changed.emit()


func dev_heal() -> void:
	for p in G.people:
		p["sick_until"] = 0.0
	G.changed.emit()


func dev_pevent() -> void:
	var pool := G.rada.pevent_pool()
	if not pool.is_empty():
		G.popups.append({"type": "pevent", "id": pool[randi() % pool.size()]})
		G.popup_ready.emit()


## Похід, у якому бій ще попереду.
func dev_war_expedition() -> Variant:
	for e in G.pokhody.expeditions:
		if e["kind"] == "war" and not e.get("battle_done", true):
			return e
	return null


func dev_battle_now() -> void:
	var e = dev_war_expedition()
	if e != null:
		e["battle_at"] = G.clock


func dev_finish_expeditions() -> void:
	for e in G.pokhody.expeditions:
		if not e["waiting"]:
			e["end"] = G.clock
	G.chas.advance(1.0)


## Тренувальний бій: чоловіки з хутора (до 5), без пороху й наслідків.
func dev_battle_party() -> Array:
	var out: Array = []
	for p in G.people:
		if p.get("sex", "m") != "f" and not p.get("away", false) and p["kind"] in ["hero", "kozak", "naimyt"]:
			out.append(p)
	out.sort_custom(func(a, b): return a["kind"] == "hero" and b["kind"] != "hero")
	return out.slice(0, 5)
## Набір для тренувального бою: [{"kind", "trait"}] і кількість ворожих ватаг. Порожній — люди з хутора.


func dev_party() -> Array:
	var out: Array = []
	var i := 0
	for u in dev_setup["units"]:
		var p := G.liudy.make_person(u["kind"], "m")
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
		var party := dev_battle_party()
		b.setup(party, enemy, tac, G.rada.war_death_mult() < 1.0, -1,
			{"deploy": true, "unlocks": G.pokhody.battle_unlocks(), "gear": G.sporiad.battle_gear(party)})
	else:
		b.setup(dev_party(), String(dev_setup.get("enemy", enemy)), tac, bool(dev_setup["osavul"]), int(dev_setup["enemy_n"]),
			{"weather": dev_setup.get("weather", "auto"), "deploy": true,
			"unlocks": {"strilci": true, "kinnota": true, "harmata": bool(dev_setup.get("cannon", true))}})
	return b


func force_event() -> void:
	for p in G.popups:
		if p["type"] == "event":
			return
	var ev := G.podii.pick_event("khutir")
	if not ev.is_empty():
		G.popups.append({"type": "event", "event": ev["id"]})
		G.popup_ready.emit()
