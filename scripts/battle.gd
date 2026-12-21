extends RefCounted
## Бій ватагами. Кожна людина з загону — отаман своєї ватаги дрібних бійців.
## Ватагам дають накази: іти, атакувати, стояти, залп. Ворожі ватаги мають простий розум.
## Рядові бійці на полі гинуть; люди з хутора (отамани) після бою лише поранені.
## Без графіки: її малює battle_view.gd, а run_auto() рахує бій миттєво.

const FIELD := 600.0
const REACH := 2.5            # шабля дістає на стільки далі, ніж торкаються тіла
const ENGAGE := 40.0          # ватаги ближче за це — рукопашна
const ROUT := 0.6             # ватага тікає, втративши 60% (зі співаком — 75%)
const SP := 8.0               # відстань між бійцями у строю
const R_FOOT := 3.2           # «тіло» пішого для зіткнень
const R_HORSE := 5.0          # «тіло» вершника
const MELEE_CD := 2.4         # секунд між ударами
const VOLLEY_CD := 18.0
const AUTO_FIRE := 1.0        # ватага без наказу стріляє по тих, хто в досяжності

const ENEMIES := {
	# Кінноту поки відклали: бої лише піхота проти піхоти. Щоб повернути — розкоментувати
	# ці рядки, вершників у UNIT нижче й у game.gd ENEMY_KINDS, а також кнопки в меню «Тест».
	# "rozizd": {"name": "Татарський роз'їзд", "desc": "Швидка кіннота з шаблями. Налітає й тисне.", "unit": "rider", "per": 1.9, "squad": 8},
	"zaloha": {"name": "Турецька залога", "desc": "Піхота з рушницями. Б'є здалеку, повільна.", "unit": "janissary", "per": 1.5, "squad": 10},
	# "chambul": {"name": "Ногайський чамбул", "desc": "Багато легких вершників. Поодинці слабкі, разом — хмара.", "unit": "nogai", "per": 3.0, "squad": 12},
}
const UNIT := {
	# "rider":     {"hp": 30.0, "atk": 3.0, "def": 0.5, "speed": 28.0, "range": 0.0, "ammo": 0},
	"janissary": {"hp": 33.0, "atk": 2.6, "def": 1.0, "speed": 11.0, "range": 135.0, "ammo": 6},
	# "nogai":     {"hp": 18.0, "atk": 2.4, "def": 0.2, "speed": 31.0, "range": 0.0, "ammo": 0},
}
const TACTICS := {
	"zasidka": {"name": "Засідка", "desc": "Вдарити першими з укриття. Якщо вдасться — ворог розбитий ще до бою. Бувалий допомагає."},
	"lob": {"name": "Удар у лоб", "desc": "Шаблі наголо й уперед. Найсильніша атака, але й найбільші втрати."},
	"vohon": {"name": "Вогонь з рушниць", "desc": "Стріляти, поки є порох (бере ще по 2 пороху на кожного). Удвічі більше зарядів, постріл сильніший."},
}
const SQUAD_SIZE := {"hero": 10, "kozak": 10, "naimyt": 7}

var squads: Array = []
var shots: Array = []       # {a, b, t}
var t := 0.0
var done := false
var won := false
var retreated := false
var tactic := "lob"
var enemy := "zaloha"
var ambush_ok := false
var osavul := false
var auto_ours := false
var log: Array[String] = []
var melee_hits := 0
var shot_count := 0
var _next := 0


func _soldier(sq: Dictionary, hp: float, atk: float, df: float, ammo: int, pid: int) -> Dictionary:
	var horse: bool = sq["kind"] in ["rider", "nogai"]
	return {"pos": sq["center"], "hp": hp, "max_hp": hp, "atk": atk, "def": df, "ammo": ammo, "cd": randf() * 2.0,
		"down": false, "fled": false, "flash": 0.0, "pid": pid, "foe": null, "ph": randf() * TAU, "sq": int(sq["id"]),
		"r": R_HORSE if horse else R_FOOT, "moving": false, "charge": horse}


func _squad(side: int, name: String, kind: String, center: Vector2, face: Vector2) -> Dictionary:
	var sq := {"id": _next, "side": side, "name": name, "kind": kind, "men": [], "center": center, "face": face.normalized(),
		"order": "idle", "target": -1, "dest": center, "speed": 14.0, "range": 0.0, "routed": false, "volley_cd": 0.0,
		"spivak": false, "hold_bonus": false, "pid": -1}
	_next += 1
	squads.append(sq)
	return sq


## party: люди загону (кожен — отаман ватаги).
func setup(party: Array, enemy_kind: String, tac: String, has_osavul: bool) -> void:
	enemy = enemy_kind if ENEMIES.has(enemy_kind) else "zaloha"
	tactic = tac if TACTICS.has(tac) else "lob"
	osavul = has_osavul
	var buvalyi := false
	var n := party.size()
	var our_face := Vector2(1, -1).normalized()
	var line_dir := Vector2(1, 1).normalized()     # на екрані — вертикаль
	var base := Vector2(190, 410)
	var our_men := 0
	for i in n:
		var p: Dictionary = party[i]
		var kind: String = p.get("kind", "naimyt")
		var hp := 36.0
		var atk := 3.0
		var df := 1.0
		match kind:
			"kozak": hp = 42.0; atk = 4.0
			"hero": hp = 42.0; atk = 3.8
			"naimyt": hp = 30.0; atk = 2.5
		var tr: Array = p.get("traits", [])
		if "voiak" in tr:
			atk *= 1.5; hp += 12.0
		if "buvalyi" in tr:
			df += 1.0; buvalyi = true
		var am := 4 if tactic == "vohon" else 2
		if tactic == "lob":
			atk *= 1.35; df *= 0.8
		var c := base + line_dir * (i - (n - 1) / 2.0) * 64.0
		var full := String(p.get("name", ""))
		var name: String = "Ти" if kind == "hero" else full.get_slice(" ", 0)
		var same := party.filter(func(q): return q.get("kind", "") != "hero" and String(q.get("name", "")).get_slice(" ", 0) == name)
		if kind != "hero" and same.size() > 1 and full.get_slice_count(" ") > 1:
			name += " " + full.get_slice(" ", 1).left(1) + "."
		var sq := _squad(0, name, kind, c, our_face)
		sq["pid"] = int(p.get("id", -1))
		sq["speed"] = 16.0 if tactic == "lob" else 14.0
		sq["range"] = 125.0
		sq["spivak"] = "spivak" in tr
		var size: int = SQUAD_SIZE.get(kind, 7)
		for k in size:
			# отаман міцніший за своїх
			sq["men"].append(_soldier(sq, hp * (1.4 if k == 0 else 1.0), atk, df, am, sq["pid"] if k == 0 else -1))
		our_men += size
		_place(sq)
	var e: Dictionary = ENEMIES[enemy]
	var ud: Dictionary = UNIT[e["unit"]]
	var tot := int(round(our_men * float(e["per"])))
	var per_sq: int = e["squad"]
	var ns := maxi(1, int(ceil(float(tot) / per_sq)))
	var ebase := Vector2(410, 190)
	for i in ns:
		var cnt := tot / ns + (1 if i < tot % ns else 0)
		var c := ebase + line_dir * (i - (ns - 1) / 2.0) * 58.0
		var sq := _squad(1, e["name"], e["unit"], c, -our_face)
		sq["speed"] = ud["speed"]
		sq["range"] = ud["range"]
		for k in cnt:
			sq["men"].append(_soldier(sq, ud["hp"], ud["atk"], ud["def"], ud["ammo"], -1))
		_place(sq)
	if tactic == "zasidka":
		ambush_ok = randf() < (0.6 + (0.25 if buvalyi else 0.0))
		if ambush_ok:
			for sq in enemy_squads():
				for m in sq["men"]:
					m["hp"] = float(m["hp"]) * randf_range(0.4, 0.8)
					if randf() < 0.2:
						m["hp"] = 0.0
						m["down"] = true
			log.append("Засідка вдалася: ворог отямився, коли вже було пізно.")
		else:
			for sq in our_squads():
				for m in sq["men"]:
					m["def"] = float(m["def"]) * 0.8
			log.append("Засідку помітили. Довелося битися з незручного місця.")


## Ставить бійців ватаги в стрій довкола її центру.
func _place(sq: Dictionary) -> void:
	var live: Array = sq["men"].filter(func(m): return not m["down"])
	for i in live.size():
		live[i]["pos"] = slot(sq, i, live.size())


func slot(sq: Dictionary, i: int, n: int) -> Vector2:
	var cols := maxi(1, int(ceil(sqrt(n * 2.0))))
	var r := i / cols
	var c := i % cols
	var face: Vector2 = sq["face"]
	var right := face.rotated(PI / 2)
	var row_n := mini(cols, n - r * cols)
	var sp := SP * (1.4 if sq["kind"] in ["rider", "nogai"] else 1.0)
	return sq["center"] + right * (c - (row_n - 1) / 2.0) * sp - face * r * sp


# ---------- Запити ----------

func our_squads() -> Array:
	return squads.filter(func(s): return s["side"] == 0)


func enemy_squads() -> Array:
	return squads.filter(func(s): return s["side"] == 1)


func squad_by_id(id: int) -> Variant:
	if id >= 0 and id < squads.size():
		return squads[id]
	return null


func live_men(sq: Dictionary) -> Array:
	return sq["men"].filter(func(m): return not m["down"] and not m["fled"])


func active(sq: Dictionary) -> bool:
	return not sq["routed"] and not live_men(sq).is_empty()


func alive(side: int) -> Array:
	var out: Array = []
	for sq in squads:
		if sq["side"] == side and not sq["routed"]:
			out.append_array(live_men(sq))
	return out


func total(side: int) -> int:
	var n := 0
	for sq in squads:
		if sq["side"] == side:
			n += sq["men"].size()
	return n


func ammo(sq: Dictionary) -> int:
	var a := 0
	for m in live_men(sq):
		a += int(m["ammo"])
	return a


func _nearest_squad(sq: Dictionary, max_d := INF) -> Variant:
	var best = null
	var bd := max_d
	for o in squads:
		if o["side"] == sq["side"] or not active(o):
			continue
		var d: float = sq["center"].distance_to(o["center"])
		if d < bd:
			bd = d
			best = o
	return best


# ---------- Накази ----------

func order_move(id: int, dest: Vector2) -> void:
	var sq = squad_by_id(id)
	if sq == null or not active(sq) or sq["side"] != 0:
		return
	sq["order"] = "move"
	sq["dest"] = _clamp(dest)
	sq["target"] = -1
	sq["hold_bonus"] = false


func order_attack(id: int, target_id: int) -> void:
	var sq = squad_by_id(id)
	if sq == null or not active(sq) or sq["side"] != 0:
		return
	sq["order"] = "attack"
	sq["target"] = target_id
	sq["hold_bonus"] = false


## «Стояти»: ватага зупиняється й тримає стрій (оборона ×1.4), стріляє по тих, хто в досяжності.
func order_hold(id: int) -> void:
	var sq = squad_by_id(id)
	if sq == null or not active(sq):
		return
	sq["order"] = "hold"
	sq["target"] = -1
	sq["dest"] = sq["center"]
	sq["hold_bonus"] = true


func attack_all() -> void:
	for sq in our_squads():
		if active(sq):
			var tg = _nearest_squad(sq)
			if tg != null:
				order_attack(sq["id"], tg["id"])


func _shoot_target(sq: Dictionary, extra := 0.0) -> Variant:
	var tg = squad_by_id(int(sq["target"]))
	if tg != null and active(tg) and sq["center"].distance_to(tg["center"]) <= float(sq["range"]) + extra:
		return tg
	return _nearest_squad(sq, float(sq["range"]) + extra)


func can_volley(id: int) -> bool:
	var sq = squad_by_id(id)
	return sq != null and active(sq) and float(sq["volley_cd"]) <= 0.0 and ammo(sq) > 0 and not done \
		and float(sq["range"]) > 0.0 and _shoot_target(sq, 40.0) != null


## «Залп!»: усі в ватазі, в кого є заряд, стріляють разом.
func volley(id: int) -> void:
	if not can_volley(id):
		return
	var sq = squad_by_id(id)
	var foes := live_men(_shoot_target(sq, 40.0))
	for m in live_men(sq):
		if int(m["ammo"]) > 0 and not foes.is_empty():
			_fire(sq, m, foes.pick_random(), 1.5)
	sq["volley_cd"] = VOLLEY_CD
	log.append("Залп! (%s)" % sq["name"])
	_check_end()


## «Відступ»: бій програно.
func retreat() -> void:
	if done:
		return
	done = true
	won = false
	retreated = true
	for sq in our_squads():
		sq["routed"] = true
	log.append("Наказ відступати. Винесли поранених, кого змогли.")


# ---------- Крок симуляції ----------

func step(dt: float) -> void:
	if done:
		return
	t += dt
	for s in shots:
		s["t"] = float(s["t"]) - dt
	shots = shots.filter(func(s): return float(s["t"]) > 0.0)
	for sq in squads:
		sq["volley_cd"] = maxf(0.0, float(sq["volley_cd"]) - dt)
		_think(sq)
	for sq in squads:
		_move_squad(sq, dt)
	_spread_squads()
	for sq in squads:
		_act_men(sq, dt)
	_collide()
	_check_end()


## Розум ватаги: ворожі — завжди, свої — коли без наказу або коли бій без тебе.
func _think(sq: Dictionary) -> void:
	if not active(sq):
		return
	var tg = squad_by_id(int(sq["target"]))
	if tg != null and not active(tg):
		sq["target"] = -1
		if sq["order"] == "attack":
			sq["order"] = "idle"
		tg = null
	if sq["side"] == 1 or auto_ours:
		if tg == null and sq["order"] != "hold":
			var n = _nearest_squad(sq)
			if n != null:
				sq["target"] = n["id"]
				sq["order"] = "attack"
	elif sq["order"] == "idle":
		# без наказу ватага сама кидається на тих, хто підійшов упритул
		var n = _nearest_squad(sq, 70.0)
		if n != null:
			sq["target"] = n["id"]
			sq["order"] = "attack"


func _engaged_foes(sq: Dictionary) -> Array:
	var out: Array = []
	for o in squads:
		if o["side"] != sq["side"] and active(o) and sq["center"].distance_to(o["center"]) < ENGAGE:
			out.append(o)
	return out


func _move_squad(sq: Dictionary, dt: float) -> void:
	if sq["routed"]:
		return
	var lm := live_men(sq)
	if lm.is_empty():
		return
	if sq["order"] != "move" and not _engaged_foes(sq).is_empty():
		# у рукопашній центр іде за бійцями
		var c := Vector2.ZERO
		for m in lm:
			c += m["pos"]
		sq["center"] = c / lm.size()
		return
	var to := Vector2.INF
	match sq["order"]:
		"move":
			to = sq["dest"]
		"attack":
			var tg = squad_by_id(int(sq["target"]))
			if tg != null:
				var d: float = sq["center"].distance_to(tg["center"])
				var shooting: bool = float(sq["range"]) > 0.0 and ammo(sq) > 0 and d <= float(sq["range"]) - 10.0
				if not shooting:
					to = tg["center"]
				sq["face"] = (tg["center"] - sq["center"]).normalized()
	if to != Vector2.INF:
		var dv: Vector2 = to - sq["center"]
		if dv.length() > 2.0:
			sq["face"] = dv.normalized()
			sq["center"] += dv.normalized() * minf(dv.length(), float(sq["speed"]) * dt)
		elif sq["order"] == "move":
			sq["order"] = "idle"
	sq["center"] = _clamp(sq["center"])


## Свої ватаги не зливаються в одну: центри розходяться.
func _spread_squads() -> void:
	for i in squads.size():
		var a: Dictionary = squads[i]
		if not active(a):
			continue
		for j in range(i + 1, squads.size()):
			var b: Dictionary = squads[j]
			if b["side"] != a["side"] or not active(b):
				continue
			var d: Vector2 = b["center"] - a["center"]
			var l := d.length()
			if l < 36.0:
				var push := (d / l if l > 0.01 else Vector2(1, 1).normalized()) * (36.0 - l) * 0.5
				if a["order"] != "move":
					a["center"] -= push
				if b["order"] != "move":
					b["center"] += push


func _clamp(p: Vector2) -> Vector2:
	p = p.clamp(Vector2(6, 6), Vector2(FIELD - 6, FIELD - 6))
	# не далі краю, який видно на екрані (верхній і нижній кути ромба)
	var sum := p.x + p.y
	if sum < 320.0:
		p += Vector2(1, 1) * (320.0 - sum) / 2.0
	elif sum > 880.0:
		p -= Vector2(1, 1) * (sum - 880.0) / 2.0
	return p


func _reach(a: Dictionary, b: Dictionary) -> float:
	return float(a["r"]) + float(b["r"]) + REACH


func _act_men(sq: Dictionary, dt: float) -> void:
	var lm := live_men(sq)
	if lm.is_empty():
		return
	for m in lm:
		m["flash"] = maxf(0.0, float(m["flash"]) - dt)
		m["cd"] = float(m["cd"]) - dt
	if sq["routed"]:
		var away := Vector2(-1, 1).normalized() if sq["side"] == 0 else Vector2(1, -1).normalized()
		for m in lm:
			m["pos"] += away * float(sq["speed"]) * 1.3 * dt
			m["moving"] = true
			m["ph"] = float(m["ph"]) + dt * 9.0
			if m["pos"].x < 0 or m["pos"].y > FIELD or m["pos"].x > FIELD or m["pos"].y < 0:
				m["fled"] = true
		return
	var foe_men: Array = []
	for o in _engaged_foes(sq):
		foe_men.append_array(live_men(o))
	var shoot_at: Array = []
	if foe_men.is_empty() and float(sq["range"]) > 0.0 and sq["order"] != "move":
		var st = _shoot_target(sq)
		if st != null:
			shoot_at = live_men(st)
	var holding: bool = sq["order"] == "hold"
	var spd := float(sq["speed"]) * 1.3
	for i in lm.size():
		var m: Dictionary = lm[i]
		var home := slot(sq, i, lm.size())
		var goal := home
		if not foe_men.is_empty():
			var f = m["foe"]
			if f == null or f["down"] or f["fled"] or m["pos"].distance_to(f["pos"]) > 40.0:
				f = _nearest_man(m["pos"], foe_men)
				m["foe"] = f
			if f != null:
				var d: float = m["pos"].distance_to(f["pos"])
				var reach := _reach(m, f)
				if holding and f["pos"].distance_to(home) > 18.0:
					goal = home
				elif d > reach:
					goal = f["pos"] + (m["pos"] - f["pos"]).normalized() * (reach - 1.0)
				else:
					goal = m["pos"]
					if float(m["cd"]) <= 0.0:
						_melee(sq, m, f)
		elif float(m["r"]) == R_HORSE:
			m["charge"] = true        # відірвався від бою — знову може вдарити з розгону
		if foe_men.is_empty() and not shoot_at.is_empty() and int(m["ammo"]) > 0 and float(m["cd"]) <= 0.0:
			_fire(sq, m, shoot_at.pick_random(), 1.0)
		var dv: Vector2 = goal - m["pos"]
		var l := dv.length()
		m["moving"] = l > 1.0
		if l > 0.4:
			m["pos"] += dv / l * minf(l, spd * dt)
			m["ph"] = float(m["ph"]) + dt * 9.0


## Зіткнення: ніхто не стоїть ні в кому. Просторова сітка, дві ітерації, полеглі не заважають.
func _collide() -> void:
	var cell := 12.0
	var men: Array = []
	for sq in squads:
		if not sq["routed"]:
			men.append_array(live_men(sq))
	for it in 2:
		var grid := {}
		for m in men:
			var key := Vector2i(int(floor(m["pos"].x / cell)), int(floor(m["pos"].y / cell)))
			if not grid.has(key):
				grid[key] = []
			grid[key].append(m)
		for key in grid:
			var here: Array = grid[key]
			for a in here:
				for dx in [-1, 0, 1]:
					for dy in [-1, 0, 1]:
						var k2: Vector2i = key + Vector2i(dx, dy)
						if not grid.has(k2):
							continue
						for b in grid[k2]:
							if is_same(a, b) or a["pos"].x > b["pos"].x:
								continue
							var d: Vector2 = b["pos"] - a["pos"]
							var need: float = float(a["r"]) + float(b["r"])
							var l := d.length()
							if l < need:
								var n := d / l if l > 0.001 else Vector2.RIGHT.rotated(randf() * TAU)
								# хто стоїть — той твердіший, хто йде — обходить
								var wa := 0.5
								if a["moving"] and not b["moving"]:
									wa = 0.8
								elif b["moving"] and not a["moving"]:
									wa = 0.2
								a["pos"] -= n * (need - l) * wa
								b["pos"] += n * (need - l) * (1.0 - wa)
	for m in men:
		m["pos"] = _clamp(m["pos"])


func _nearest_man(p: Vector2, men: Array) -> Variant:
	var best = null
	var bd := INF
	for o in men:
		var d: float = p.distance_squared_to(o["pos"])
		if d < bd:
			bd = d
			best = o
	return best


func _hit(target: Dictionary, dmg: float) -> void:
	var df := float(target["def"])
	if squads[int(target["sq"])]["hold_bonus"]:
		df *= 1.4
	var real := maxf(0.5, dmg - df * 0.5)
	target["hp"] = float(target["hp"]) - real
	target["flash"] = 0.25
	if float(target["hp"]) <= 0.0:
		target["down"] = true


func _melee(sq: Dictionary, m: Dictionary, f: Dictionary) -> void:
	m["cd"] = MELEE_CD * randf_range(0.85, 1.15)
	var charged: bool = m["charge"]
	m["charge"] = false
	melee_hits += 1
	if randf() < 0.75:
		var dmg := float(m["atk"]) * randf_range(0.6, 1.4)
		if charged:
			dmg *= 2.5          # удар з розгону — перший, найстрашніший
		if sq["side"] == 0 and tactic == "zasidka" and ambush_ok and t < 10.0:
			dmg *= 2.0
		_hit(f, dmg)


func _fire(sq: Dictionary, m: Dictionary, f: Dictionary, mult: float) -> void:
	m["ammo"] = int(m["ammo"]) - 1
	var ours: bool = sq["side"] == 0
	m["cd"] = (3.0 if tactic == "vohon" else 4.0) if ours else 5.0
	m["cd"] = float(m["cd"]) * randf_range(0.85, 1.15)
	shots.append({"a": m["pos"], "b": f["pos"], "t": 0.25})
	shot_count += 1
	if randf() < 0.7:
		var dmg := (5.0 if ours else 4.5) * randf_range(0.7, 1.3) * mult
		if ours and tactic == "vohon":
			dmg *= 1.6
		_hit(f, dmg)


func _check_end() -> void:
	for sq in squads:
		if sq["routed"] or sq["men"].is_empty():
			continue
		var left := live_men(sq).size()
		var lim := 0.75 if sq["spivak"] else ROUT
		if left == 0 or 1.0 - float(left) / sq["men"].size() >= lim:
			sq["routed"] = true
			if left > 0:
				log.append(("Ватага «%s» не витримала й тікає." % sq["name"]) if sq["side"] == 0 else "Ворожа ватага тікає!")
	var ours_on := our_squads().any(func(s): return active(s))
	var en_on := enemy_squads().any(func(s): return active(s))
	if not en_on:
		done = true
		won = true
		log.append("Ворог не витримав і втік у степ.")
	elif not ours_on:
		done = true
		won = false
		log.append("Наші не витримали й відступили.")
	elif t > 360.0:
		done = true
		won = float(alive(1).size()) / total(1) < float(alive(0).size()) / total(0)
		log.append("Бились до темряви й розійшлися.")


func run_auto(max_t := 400.0) -> void:
	auto_ours = true
	while not done and t < max_t:
		step(0.15)
	if not done:
		done = true
		won = false


## Що сталося з людьми загону. Ніхто з хутора в бою не гине: отаман, що впав, — поранений.
## Ключ "dead" лишається порожнім, щоб решта гри працювала без змін.
func casualties() -> Dictionary:
	var down: Array = []
	var en_down := 0
	var our_down := 0
	for sq in squads:
		for m in sq["men"]:
			if m["down"]:
				if sq["side"] == 1:
					en_down += 1
				else:
					our_down += 1
		if sq["side"] == 0 and sq["men"][0]["down"]:
			down.append(sq["pid"])
	return {"wounded": down, "dead": [], "enemy_down": en_down, "enemy_total": total(1), "our_down": our_down, "our_total": total(0)}
