extends RefCounted
## Симуляція бою загону з ворогом. Без графіки: її показує battle_view.gd або проганяє run_auto().
## Сили беруться з людей хутора: тип (козак, наймит, господар), риси (вояк, бувалий, співак), порох.

const FIELD := Vector2(900, 500)
const MELEE_RANGE := 34.0
const SHOT_RANGE := 230.0
const ENEMY_ROUT := 0.6       # ворог тікає, втративши 60%
const OUR_ROUT := 0.7         # наші не витримують, втративши 70% (зі співаком — 80%)
const BASE_DEATH := 0.25      # частка впалих, що гинуть

const ENEMIES := {
	"rozizd": {"name": "Татарський роз'їзд", "desc": "Швидка кіннота з шаблями й луками. Налітає й тисне.", "unit": "rider", "per": 1.35, "plus": 1},
	"zaloha": {"name": "Турецька залога", "desc": "Піхота з рушницями за частоколом. Б'є здалеку, повільна.", "unit": "janissary", "per": 1.3, "plus": 1},
	"chambul": {"name": "Ногайський чамбул", "desc": "Багато легких вершників. Поодинці слабкі, разом — хмара.", "unit": "nogai", "per": 2.2, "plus": 1},
}
const UNIT := {
	"rider":     {"hp": 30.0, "atk": 3.0, "def": 0.5, "speed": 95.0, "range": 0.0, "ammo": 0},
	"janissary": {"hp": 33.0, "atk": 2.6, "def": 1.0, "speed": 38.0, "range": 240.0, "ammo": 6},
	"nogai":     {"hp": 18.0,  "atk": 2.4, "def": 0.2, "speed": 100.0, "range": 0.0, "ammo": 0},
}
const TACTICS := {
	"tabor": {"name": "Табір з возів", "desc": "Стати колом за возами. Міцна оборона, кіннота ламає зуби. Самі не нападаєте."},
	"zasidka": {"name": "Засідка", "desc": "Вдарити першими з укриття. Якщо вдасться — ворог розбитий ще до бою. Бувалий допомагає."},
	"lob": {"name": "Удар у лоб", "desc": "Шаблі наголо й уперед. Найсильніша атака, але й найбільші втрати."},
	"vohon": {"name": "Вогонь з рушниць", "desc": "Стріляти, поки є порох (бере ще по 2 пороху на кожного). Сильно, поки не скінчаться заряди."},
}

var units: Array = []           # {side, pid, kind, female, pos, hp, max_hp, atk, def, speed, range, ammo, cd, down, flash}
var shots: Array = []           # {a, b, t}
var t := 0.0
var done := false
var won := false
var retreated := false
var tactic := "lob"
var enemy := "rozizd"
var ambush_ok := false
var hold_until := 0.0
var volley_cd := 0.0
var hold_cd := 0.0
var osavul := false
var singer := false
var log: Array[String] = []
var melee_hits := 0
var tabor_c := Vector2.ZERO
var tabor_r := 0.0
var shot_count := 0


## party: люди загону; extra_powder — чи взяли додатковий порох для «вогню».
func setup(party: Array, enemy_kind: String, tac: String, has_osavul: bool) -> void:
	enemy = enemy_kind
	tactic = tac
	osavul = has_osavul
	var buvalyi := false
	var n := party.size()
	for i in n:
		var p: Dictionary = party[i]
		var hp := 36.0
		var atk := 3.0
		var df := 1.0
		match p.get("kind", "naimyt"):
			"kozak": hp = 42.0; atk = 4.0
			"hero": hp = 42.0; atk = 3.8
			"naimyt": hp = 30.0; atk = 2.5
		var tr: Array = p.get("traits", [])
		if "voiak" in tr:
			atk *= 1.5; hp += 12.0
		if "buvalyi" in tr:
			df += 1.0; buvalyi = true
		if "spivak" in tr:
			singer = true
		var ammo := 2
		if tactic == "vohon":
			ammo = 4
		var u := {"side": 0, "pid": int(p.get("id", -1)), "kind": p.get("kind", "naimyt"), "name": p.get("name", ""),
			"pos": Vector2(250 - (i % 3) * 40 - (i / 3) * 14, 250 - ceili(n / 3.0) * 30 + (i / 3) * 60 + (i % 3) * 22), "hp": hp, "max_hp": hp,
			"atk": atk, "def": df, "speed": 55.0, "range": SHOT_RANGE, "ammo": ammo, "cd": randf() * 1.0, "down": false, "flash": 0.0}
		match tactic:
			"tabor": u["def"] = df * 1.5; u["range"] = 260.0   # з возів б'ють гаківниці — далі
			"lob": u["atk"] = atk * 1.35; u["def"] = df * 0.8; u["speed"] = 66.0
		units.append(u)
	var e: Dictionary = ENEMIES[enemy]
	var cnt := int(round(n * float(e["per"]))) + int(e["plus"])
	var ud: Dictionary = UNIT[e["unit"]]
	for i in cnt:
		var u := {"side": 1, "pid": -1, "kind": e["unit"], "name": "",
			"pos": Vector2(FIELD.x - 230 + (i % 3) * 40 + (i / 3) * 12, 250 - ceili(cnt / 3.0) * 26 + (i / 3) * 52 + (i % 3) * 18), "hp": ud["hp"], "max_hp": ud["hp"],
			"atk": ud["atk"], "def": ud["def"], "speed": ud["speed"], "range": ud["range"], "ammo": ud["ammo"], "cd": randf() * 1.5,
			"down": false, "flash": 0.0}
		if tactic == "tabor" and u["kind"] != "janissary":
			u["atk"] = float(u["atk"]) * 0.8    # кіннота не проламує вози
		units.append(u)
	if tactic == "tabor":
		var ours: Array = units.filter(func(u): return u["side"] == 0)
		for u in ours:
			tabor_c += u["pos"]
		tabor_c /= maxf(1.0, ours.size())
		tabor_r = 60.0 + ours.size() * 9.0
		for u in ours:
			u["pos"] = tabor_c + (u["pos"] - tabor_c) * 0.7
	if tactic == "zasidka":
		ambush_ok = randf() < (0.6 + (0.25 if buvalyi else 0.0))
		if ambush_ok:
			for u in units:
				if u["side"] == 1:
					u["hp"] = float(u["hp"]) * randf_range(0.4, 0.8)
					if randf() < 0.2:
						u["hp"] = 0.0
						u["down"] = true
			log.append("Засідка вдалася: ворог отямився, коли вже було пізно.")
		else:
			for u in units:
				if u["side"] == 0:
					u["def"] = float(u["def"]) * 0.8
			log.append("Засідку помітили. Довелося битися з незручного місця.")


func alive(side: int) -> Array:
	return units.filter(func(u): return u["side"] == side and not u["down"])


func total(side: int) -> int:
	return units.filter(func(u): return u["side"] == side).size()


func _nearest(u: Dictionary) -> Variant:
	var best = null
	var bd := INF
	for o in units:
		if o["side"] == u["side"] or o["down"]:
			continue
		var d: float = u["pos"].distance_to(o["pos"])
		if d < bd:
			bd = d
			best = o
	return best


func _hit(target: Dictionary, dmg: float) -> void:
	var df := float(target["def"])
	if target["side"] == 0 and t < hold_until:
		df *= 1.5
	var real := maxf(0.5, dmg - df * 0.5)
	target["hp"] = float(target["hp"]) - real
	target["flash"] = 0.25
	if float(target["hp"]) <= 0.0:
		target["down"] = true


func step(dt: float) -> void:
	if done:
		return
	t += dt
	volley_cd = maxf(0.0, volley_cd - dt)
	hold_cd = maxf(0.0, hold_cd - dt)
	for s in shots:
		s["t"] = float(s["t"]) - dt
	shots = shots.filter(func(s): return float(s["t"]) > 0.0)
	for u in units:
		u["flash"] = maxf(0.0, float(u["flash"]) - dt)
		if u["down"]:
			continue
		var tg = _nearest(u)
		if tg == null:
			continue
		var d: float = u["pos"].distance_to(tg["pos"])
		u["cd"] = float(u["cd"]) - dt
		var ranged: bool = int(u["ammo"]) > 0 and float(u["range"]) > 0.0
		if ranged and d <= float(u["range"]) and d > MELEE_RANGE * 2.0:
			if float(u["cd"]) <= 0.0:
				_fire(u, tg, 1.0)
			continue
		if d > MELEE_RANGE:
			# табір з возів: свої не виходять за вози (див. _separate), б'ються через них
			var dir: Vector2 = (tg["pos"] - u["pos"]).normalized()
			u["pos"] = u["pos"] + dir * float(u["speed"]) * dt
		elif float(u["cd"]) <= 0.0:
			u["cd"] = 1.6
			melee_hits += 1
			if randf() < 0.75:
				var dmg := float(u["atk"]) * randf_range(0.6, 1.4)
				if u["side"] == 0 and tactic == "zasidka" and ambush_ok and t < 6.0:
					dmg *= 2.0
				_hit(tg, dmg)
	_separate()
	_check_end()


func _radius(u: Dictionary) -> float:
	return 17.0 if u["kind"] in ["rider", "nogai"] else 12.0


## Бійці не стоять один в одному, а вози табору не пускають ворога всередину.
func _separate() -> void:
	var live: Array = units.filter(func(u): return not u["down"])
	for i in live.size():
		var a: Dictionary = live[i]
		for j in range(i + 1, live.size()):
			var b: Dictionary = live[j]
			var d: Vector2 = b["pos"] - a["pos"]
			var need := _radius(a) + _radius(b)
			var l := d.length()
			if l < need:
				var push := (d / l if l > 0.01 else Vector2.RIGHT.rotated(randf() * TAU)) * (need - l) * 0.5
				a["pos"] -= push
				b["pos"] += push
	for u in live:
		if tabor_r > 0.0:
			var off: Vector2 = u["pos"] - tabor_c
			var l := maxf(0.01, off.length())
			if u["side"] == 1 and l < tabor_r + 8.0:
				u["pos"] = tabor_c + off / l * (tabor_r + 8.0)
			elif u["side"] == 0 and l > tabor_r - 8.0:
				u["pos"] = tabor_c + off / l * (tabor_r - 8.0)
		u["pos"] = u["pos"].clamp(Vector2(20, 30), FIELD - Vector2(20, 10))


func _fire(u: Dictionary, tg: Dictionary, mult: float) -> void:
	u["ammo"] = int(u["ammo"]) - 1
	u["cd"] = (1.6 if tactic == "vohon" else 2.0) if (u["side"] == 0 and tactic in ["vohon", "tabor"]) else 3.5
	shots.append({"a": u["pos"], "b": tg["pos"], "t": 0.25})
	shot_count += 1
	if randf() < 0.7:
		var dmg := (5.0 if u["side"] == 0 else 4.5) * randf_range(0.7, 1.3) * mult
		if u["side"] == 0 and tactic == "vohon":
			dmg *= 1.6
		_hit(tg, dmg)


func _check_end() -> void:
	var en_lost := 1.0 - float(alive(1).size()) / maxf(1.0, float(total(1)))
	var our_lost := 1.0 - float(alive(0).size()) / maxf(1.0, float(total(0)))
	if en_lost >= ENEMY_ROUT:
		done = true
		won = true
		log.append("Ворог не витримав і втік у степ.")
	elif our_lost >= (0.8 if singer else OUR_ROUT):
		done = true
		won = false
		log.append("Наші не витримали й відступили.")
	elif t > 240.0:
		done = true
		won = en_lost > our_lost
		log.append("Бились до темряви й розійшлися.")


# ---------- Втручання ----------

func can_volley() -> bool:
	return volley_cd <= 0.0 and alive(0).any(func(u): return int(u["ammo"]) > 0)


## «Залп!»: усі, в кого є заряд, стріляють разом і сильніше.
func volley() -> void:
	if not can_volley() or done:
		return
	for u in alive(0):
		if int(u["ammo"]) <= 0:
			continue
		var tg = _nearest(u)
		if tg != null:
			_fire(u, tg, 1.5)
	volley_cd = 12.0
	log.append("Залп!")
	_check_end()


func can_hold() -> bool:
	return hold_cd <= 0.0


## «Тримати стрій»: на 8 секунд оборона в півтора раза міцніша.
func hold() -> void:
	if not can_hold() or done:
		return
	hold_until = t + 8.0
	hold_cd = 20.0
	log.append("Тримати стрій!")


## «Відступ»: бій програно, але менше загиблих.
func retreat() -> void:
	if done:
		return
	done = true
	won = false
	retreated = true
	log.append("Наказ відступати. Винесли поранених, кого змогли.")


func run_auto(max_t := 300.0) -> void:
	while not done and t < max_t:
		step(0.1)
	if not done:
		done = true
		won = false


## Хто з наших упав і хто з них загинув. Господар не гине — лише поранений.
func casualties() -> Dictionary:
	var down: Array = []
	var dead: Array = []
	var p := BASE_DEATH * (0.5 if osavul else 1.0) * (0.5 if retreated else 1.0)
	for u in units:
		if u["side"] != 0 or not u["down"]:
			continue
		if u["kind"] != "hero" and randf() < p:
			dead.append(u["pid"])
		else:
			down.append(u["pid"])
	return {"wounded": down, "dead": dead, "enemy_down": total(1) - alive(1).size(), "enemy_total": total(1)}
