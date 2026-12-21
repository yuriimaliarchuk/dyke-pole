extends RefCounted
## Бій ватагами в дусі Total War. Кожна людина з загону — отаман своєї ватаги (30–40 бійців).
## Ватага — щільний стрій у кілька рядів. У рукопашній стрій б'ється фронтом: гинуть передні,
## задні заступають їхні місця. Удар у фланг чи тил сильніший і ламає дух. Коли дух упав — ватага тікає.
## Рядові на полі гинуть; люди з хутора (отамани) після бою лише поранені.
## Без графіки: її малює battle_view.gd, а run_auto() рахує бій миттєво.

const FIELD := 900.0
const SP := 5.0               # відстань між бійцями у строю
const CONTACT := 6.0          # стрій ближче за це до ворожого — рукопашна
const KR := 0.022             # темп рукопашної: убитих за секунду на бійця фронту на одиницю сили
const RELOAD := 6.0           # секунд на перезарядку рушниці
const VOLLEY_CD := 18.0
const LOSS_MORALE := 55.0     # скільки духу забирає втрата всієї ватаги (ділиться на бійців)
const FLANK_MULT := 2.0
const REAR_MULT := 3.0

# Кінноту поки відклали: бої лише піхота проти піхоти.
const ENEMIES := {
	"zaloha": {"name": "Турецька залога", "desc": "Яничари з рушницями. Б'ють здалеку, у рукопашній тримаються міцно.", "unit": "janissary", "per": 1.3, "squad": 40},
}
const UNIT := {
	"janissary": {"atk": 3.2, "def": 1.2, "speed": 12.0, "range": 120.0, "ammo": 4, "acc": 0.10, "morale": 65.0},
}
const TACTICS := {
	"zasidka": {"name": "Засідка", "desc": "Вдарити першими з укриття. Якщо вдасться — ворог розгублений і втратив людей ще до бою. Бувалий допомагає."},
	"lob": {"name": "Удар у лоб", "desc": "Шаблі наголо й уперед. Швидший крок, страшний перший удар, але й втрати більші."},
	"vohon": {"name": "Вогонь з рушниць", "desc": "Стріляти, поки є порох (бере ще по 2 пороху на кожного). Удвічі більше зарядів, влучніше."},
}
const SQUAD_SIZE := {"hero": 40, "kozak": 40, "naimyt": 30}

var squads: Array = []
var shots: Array = []       # {a, b, t} — лише для малювання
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
var contacts: Array = []    # пари [a, b] у рукопашній (для малювання й звуку)
var _next := 0
var _cas := {}


func _squad(side: int, name: String, kind: String, center: Vector2, face: Vector2, n: int) -> Dictionary:
	var sq := {"id": _next, "side": side, "name": name, "kind": kind, "men": [], "center": center, "face": face.normalized(),
		"cols": maxi(4, int(ceil(n / 3.0))), "order": "idle", "target": -1, "dest": center, "dest_face": Vector2.ZERO,
		"speed": 14.0, "range": 115.0, "acc": 0.12, "atk": 3.0, "def": 1.0, "morale": 70.0, "n0": n,
		"routed": false, "volley_cd": 0.0, "spivak": false, "hold_bonus": false, "pid": -1, "kill_acc": 0.0,
		"charge_t": 0.0, "moved": 0.0, "run": false, "engaged": false, "flanked": 0, "leader": center, "shot_at": 0.0}
	_next += 1
	squads.append(sq)
	for i in n:
		sq["men"].append({"pos": center, "down": false, "fled": false, "ph": randf() * TAU, "flash": 0.0,
			"ammo": 0, "fire_cd": randf() * 2.0, "moving": false})
	_refresh(sq)
	_place(sq)
	return sq


## party: люди загону (кожен — отаман ватаги).
## enemy_n ≥ 0 — точна кількість ворожих ватаг (для тренувального бою), інакше — за силою загону.
func setup(party: Array, enemy_kind: String, tac: String, has_osavul: bool, enemy_n := -1) -> void:
	enemy = enemy_kind if ENEMIES.has(enemy_kind) else "zaloha"
	tactic = tac if TACTICS.has(tac) else "lob"
	osavul = has_osavul
	var buvalyi := false
	var n := party.size()
	var our_face := Vector2(1, -1).normalized()
	var line_dir := Vector2(1, 1).normalized()
	var base := Vector2(300, 600)
	var our_men := 0
	var names := {}
	for p in party:
		var nm := String(p.get("name", "")).get_slice(" ", 0)
		names[nm] = int(names.get(nm, 0)) + 1
	for i in n:
		var p: Dictionary = party[i]
		var kind: String = p.get("kind", "naimyt")
		var size: int = SQUAD_SIZE.get(kind, 30)
		var full := String(p.get("name", ""))
		var name: String = "Ти" if kind == "hero" else full.get_slice(" ", 0)
		if kind != "hero" and int(names.get(name, 0)) > 1 and full.get_slice_count(" ") > 1:
			name += " " + full.get_slice(" ", 1).left(1) + "."
		var c := base + line_dir * (i - (n - 1) / 2.0) * 90.0
		var sq := _squad(0, name, kind, c, our_face, size)
		sq["pid"] = int(p.get("id", -1))
		var tr: Array = p.get("traits", [])
		match kind:
			"kozak": sq["atk"] = 4.0; sq["def"] = 1.2
			"hero": sq["atk"] = 4.0; sq["def"] = 1.3; sq["morale"] = 80.0
			"naimyt": sq["atk"] = 2.6; sq["def"] = 0.9; sq["morale"] = 60.0
		if "voiak" in tr:
			sq["atk"] = float(sq["atk"]) * 1.4
		if "buvalyi" in tr:
			sq["def"] = float(sq["def"]) + 0.4
			buvalyi = true
		if "spivak" in tr:
			sq["spivak"] = true
			sq["morale"] = float(sq["morale"]) + 10.0
		match tactic:
			"lob":
				sq["atk"] = float(sq["atk"]) * 1.25
				sq["def"] = float(sq["def"]) * 0.85
				sq["speed"] = 17.0
			"vohon":
				sq["acc"] = 0.17
		for m in sq["men"]:
			m["ammo"] = 4 if tactic == "vohon" else 2
		our_men += size
	var e: Dictionary = ENEMIES[enemy]
	var ud: Dictionary = UNIT[e["unit"]]
	var tot := int(round(our_men * float(e["per"])))
	if enemy_n > 0:
		tot = enemy_n * int(e["squad"])
	var ns := maxi(1, int(round(float(tot) / int(e["squad"]))))
	var ebase := Vector2(600, 300)
	for i in ns:
		var cnt := tot / ns + (1 if i < tot % ns else 0)
		var c := ebase + line_dir * (i - (ns - 1) / 2.0) * 90.0
		var sq := _squad(1, e["name"], e["unit"], c, -our_face, cnt)
		sq["speed"] = ud["speed"]
		sq["range"] = ud["range"]
		sq["acc"] = ud["acc"]
		sq["atk"] = ud["atk"]
		sq["def"] = ud["def"]
		sq["morale"] = ud["morale"]
		for m in sq["men"]:
			m["ammo"] = ud["ammo"]
	for sq in squads:
		sq["morale0"] = sq["morale"]
	if tactic == "zasidka":
		ambush_ok = randf() < (0.6 + (0.25 if buvalyi else 0.0))
		if ambush_ok:
			for sq in enemy_squads():
				sq["morale"] = float(sq["morale"]) - 25.0
				for m in sq["men"]:
					if randf() < 0.12:
						m["down"] = true
				_refresh(sq)
				_place(sq)
			log.append("Засідка вдалася: ворог отямився, коли вже було пізно.")
		else:
			for sq in our_squads():
				sq["morale"] = float(sq["morale"]) - 15.0
			log.append("Засідку помітили. Довелося битися з незручного місця.")


# ---------- Стрій ----------

func live_men(sq: Dictionary) -> Array:
	return sq["lm"]


## Перелічити живих (після смертей і втеч).
func _refresh(sq: Dictionary) -> void:
	sq["lm"] = sq["men"].filter(func(m): return not m["down"] and not m["fled"])


func cols_eff(sq: Dictionary, n := -1) -> int:
	if n < 0:
		n = live_men(sq).size()
	return maxi(1, mini(int(sq["cols"]), n))


func ranks(sq: Dictionary, n := -1) -> int:
	if n < 0:
		n = live_men(sq).size()
	return maxi(1, int(ceil(float(n) / cols_eff(sq, n))))


func right_of(sq: Dictionary) -> Vector2:
	return Vector2(sq["face"]).rotated(PI / 2)


## Місце i-го бійця: ряд 0 — передній.
func slot(sq: Dictionary, i: int, n: int) -> Vector2:
	var ce := cols_eff(sq, n)
	var rk := ranks(sq, n)
	var r := i / ce
	var c := i % ce
	var row_n := mini(ce, n - r * ce)
	return sq["center"] + right_of(sq) * (c - (row_n - 1) / 2.0) * SP + Vector2(sq["face"]) * ((rk - 1) / 2.0 - r) * SP


func _place(sq: Dictionary) -> void:
	var lm := live_men(sq)
	for i in lm.size():
		lm[i]["pos"] = slot(sq, i, lm.size())
	sq["leader"] = sq["center"] - Vector2(sq["face"]) * (ranks(sq) / 2.0 + 1.5) * SP


func half_w(sq: Dictionary) -> float:
	return cols_eff(sq) * SP / 2.0


func half_d(sq: Dictionary) -> float:
	return ranks(sq) * SP / 2.0


# ---------- Запити ----------

func our_squads() -> Array:
	return squads.filter(func(s): return s["side"] == 0)


func enemy_squads() -> Array:
	return squads.filter(func(s): return s["side"] == 1)


func squad_by_id(id: int) -> Variant:
	if id >= 0 and id < squads.size():
		return squads[id]
	return null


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


func enemy_centroid(side: int) -> Vector2:
	var c := Vector2.ZERO
	var n := 0
	for sq in squads:
		if sq["side"] != side and active(sq):
			c += sq["center"]
			n += 1
	return c / n if n > 0 else Vector2(FIELD / 2.0, FIELD / 2.0)


# ---------- Накази ----------

func order_move(id: int, dest: Vector2) -> void:
	var sq = squad_by_id(id)
	if sq == null or not active(sq) or sq["side"] != 0:
		return
	sq["order"] = "move"
	sq["dest"] = _clamp(dest)
	sq["dest_face"] = Vector2.ZERO
	sq["target"] = -1
	sq["hold_bonus"] = false
	sq["run"] = false


## Шикування: стати лінією з центром dest, обличчям у face, шириною cols бійців.
func order_form(id: int, dest: Vector2, face: Vector2, cols: int) -> void:
	var sq = squad_by_id(id)
	if sq == null or not active(sq) or sq["side"] != 0:
		return
	order_move(id, dest)
	sq["dest_face"] = face.normalized()
	sq["cols"] = clampi(cols, 3, live_men(sq).size())


func order_attack(id: int, target_id: int) -> void:
	var sq = squad_by_id(id)
	if sq == null or not active(sq) or sq["side"] != 0:
		return
	sq["order"] = "attack"
	sq["target"] = target_id
	sq["hold_bonus"] = false
	sq["run"] = false


## «Стояти»: ватага зупиняється й тримає стрій (оборона ×1.3), стріляє по тих, хто в досяжності.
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


func _shooters(sq: Dictionary) -> Array:
	# стріляють два передні ряди
	var lm := live_men(sq)
	return lm.slice(0, mini(lm.size(), cols_eff(sq) * 2)).filter(func(m): return int(m["ammo"]) > 0)


func can_volley(id: int) -> bool:
	var sq = squad_by_id(id)
	return sq != null and active(sq) and float(sq["volley_cd"]) <= 0.0 and not sq["engaged"] and not done \
		and not _shooters(sq).is_empty() and _shoot_target(sq, 30.0) != null


## «Залп!»: два передні ряди стріляють разом, влучніше.
func volley(id: int) -> void:
	if not can_volley(id):
		return
	var sq = squad_by_id(id)
	var tg = _shoot_target(sq, 30.0)
	for m in _shooters(sq):
		_fire(sq, m, tg, 1.5)
	sq["volley_cd"] = VOLLEY_CD
	log.append("Залп! (%s)" % sq["name"])
	_check_end()


func retreat() -> void:
	if done:
		return
	retreated = true
	for sq in our_squads():
		sq["routed"] = true
	log.append("Наказ відступати. Винесли поранених, кого змогли.")
	_finish(false)


# ---------- Геометрія строю ----------

## Проникнення двох строїв (прямокутників). margin — запас для «дотику».
func _overlap(a: Dictionary, b: Dictionary, margin := 0.0) -> Dictionary:
	var axes := [Vector2(a["face"]), right_of(a), Vector2(b["face"]), right_of(b)]
	var best := INF
	var best_ax := Vector2.ZERO
	var d: Vector2 = b["center"] - a["center"]
	var haw := half_w(a)
	var had := half_d(a)
	var hbw := half_w(b)
	var hbd := half_d(b)
	for ax in axes:
		var ra := haw * absf(right_of(a).dot(ax)) + had * absf(Vector2(a["face"]).dot(ax))
		var rb := hbw * absf(right_of(b).dot(ax)) + hbd * absf(Vector2(b["face"]).dot(ax))
		var dist := absf(d.dot(ax))
		var o := ra + rb + margin - dist
		if o <= 0.0:
			return {"pen": 0.0, "axis": Vector2.ZERO}
		if o < best:
			best = o
			best_ax = ax if d.dot(ax) >= 0.0 else -ax
	return {"pen": best, "axis": best_ax}


## З якого боку a б'є по b: "front", "flank" або "rear".
func side_hit(b: Dictionary, a: Dictionary) -> String:
	var d: Vector2 = a["center"] - b["center"]
	var fwd := d.dot(Vector2(b["face"])) / maxf(1.0, half_d(b) + 4.0)
	var sd := absf(d.dot(right_of(b))) / maxf(1.0, half_w(b) + 4.0)
	if fwd >= sd:
		return "front"
	if -fwd >= sd:
		return "rear"
	return "flank"


# ---------- Крок симуляції ----------

func step(dt: float) -> void:
	if done:
		return
	t += dt
	for s in shots:
		s["t"] = float(s["t"]) - dt
	shots = shots.filter(func(s): return float(s["t"]) > 0.0)
	_find_contacts()
	for sq in squads:
		sq["volley_cd"] = maxf(0.0, float(sq["volley_cd"]) - dt)
		sq["charge_t"] = maxf(0.0, float(sq["charge_t"]) - dt)
		sq["shot_at"] = maxf(0.0, float(sq["shot_at"]) - dt)
		_think(sq)
	for sq in squads:
		_move_squad(sq, dt)
	_push_apart()
	for c in contacts:
		_melee(c[0], c[1], dt)
		_melee(c[1], c[0], dt)
	for sq in squads:
		_shoot(sq, dt)
		_morale(sq, dt)
		_men(sq, dt)
	_check_end()


func _find_contacts() -> void:
	var was := {}
	for c in contacts:
		was[Vector2i(c[0]["id"], c[1]["id"])] = true
	contacts = []
	for sq in squads:
		sq["engaged"] = false
		sq["flanked"] = 0
	for a in our_squads():
		if not active(a):
			continue
		for b in enemy_squads():
			if not active(b):
				continue
			if float(_overlap(a, b, CONTACT)["pen"]) > 0.0:
				contacts.append([a, b])
				a["engaged"] = true
				b["engaged"] = true
				if not was.has(Vector2i(a["id"], b["id"])):
					_on_clash(a, b)
					_on_clash(b, a)
	for c in contacts:
		for k in 2:
			var vict: Dictionary = c[k]
			var att: Dictionary = c[1 - k]
			var sh := side_hit(vict, att)
			if sh == "flank":
				vict["flanked"] = maxi(int(vict["flanked"]), 1)
			elif sh == "rear":
				vict["flanked"] = 2


## Перша мить зіткнення: хто біг — б'є з розгону; удар у бік чи спину лякає.
func _on_clash(att: Dictionary, vict: Dictionary) -> void:
	if float(att["moved"]) > 1.5:
		att["charge_t"] = 4.0 if tactic == "lob" and att["side"] == 0 else 2.5
	var sh := side_hit(vict, att)
	if sh == "flank":
		vict["morale"] = float(vict["morale"]) - 12.0
		_say(vict, "вдарили у фланг!")
	elif sh == "rear":
		vict["morale"] = float(vict["morale"]) - 22.0
		_say(vict, "вдарили в тил!")
	elif float(att["charge_t"]) > 0.0:
		vict["morale"] = float(vict["morale"]) - 6.0


func _say(sq: Dictionary, what: String) -> void:
	if sq["side"] == 0:
		log.append("«%s»: %s" % [sq["name"], what])
	else:
		log.append("Ворогові %s" % what)


## Розум: ворожі ватаги — завжди; свої — лише коли «Бій без мене».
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
		if sq["order"] == "hold" or sq["order"] == "move":
			return
		if tg == null:
			var n = _nearest_squad(sq)
			if n != null:
				sq["target"] = n["id"]
				sq["order"] = "attack"


func _turn(sq: Dictionary, want: Vector2, dt: float, rate := 0.9) -> void:
	if want == Vector2.ZERO:
		return
	var f: Vector2 = sq["face"]
	var ang := f.angle_to(want.normalized())
	var stepa := clampf(ang, -rate * dt, rate * dt)
	sq["face"] = f.rotated(stepa).normalized()


func _move_squad(sq: Dictionary, dt: float) -> void:
	sq["moved"] = maxf(0.0, float(sq["moved"]) - dt * 0.5)
	if not active(sq):
		return
	if sq["engaged"]:
		# у рукопашній: стоїмо; якщо б'ють збоку, а спереду нікого — повертаємось до нападника
		var front_busy := false
		var attacker = null
		for c in contacts:
			var other = c[1] if is_same(c[0], sq) else (c[0] if is_same(c[1], sq) else null)
			if other == null:
				continue
			if side_hit(sq, other) == "front":
				front_busy = true
			else:
				attacker = other
		if not front_busy and attacker != null and sq["order"] != "hold":
			_turn(sq, attacker["center"] - sq["center"], dt, 0.35)
		if sq["order"] != "move":
			return
	var to := Vector2.INF
	match sq["order"]:
		"move":
			to = sq["dest"]
		"attack":
			var tg = squad_by_id(int(sq["target"]))
			if tg != null:
				var d: float = sq["center"].distance_to(tg["center"])
				var can_shoot: bool = float(sq["range"]) > 0.0 and not _shooters(sq).is_empty()
				var want_shoot: bool = can_shoot and (sq["side"] == 1 or tactic == "vohon")
				if want_shoot and d <= float(sq["range"]) - 10.0:
					_turn(sq, tg["center"] - sq["center"], dt)
					return
				to = tg["center"]
	if to == Vector2.INF:
		if Vector2(sq["dest_face"]) != Vector2.ZERO:
			_turn(sq, sq["dest_face"], dt)
		return
	var dv: Vector2 = to - sq["center"]
	var l := dv.length()
	if l > 1.5:
		_turn(sq, dv, dt, 1.4)
		# іде лише туди, куди дивиться (поки розвертається — повільно)
		var align := maxf(0.25, Vector2(sq["face"]).dot(dv / l))
		var stepv := minf(l, float(sq["speed"]) * (1.7 if sq["run"] else 1.0) * align * dt)
		sq["center"] += dv / l * stepv
		sq["moved"] = minf(3.0, float(sq["moved"]) + dt * 1.5)
	else:
		if sq["order"] == "move":
			sq["order"] = "idle"
		if Vector2(sq["dest_face"]) != Vector2.ZERO:
			_turn(sq, sq["dest_face"], dt)
	sq["center"] = _clamp(sq["center"])


func _clamp(p: Vector2) -> Vector2:
	return p.clamp(Vector2(20, 20), Vector2(FIELD - 20, FIELD - 20))


## Строї не налазять один на одного: свої розходяться, ворожі впираються щитом у щит.
func _push_apart() -> void:
	for i in squads.size():
		var a: Dictionary = squads[i]
		if not active(a):
			continue
		for j in range(i + 1, squads.size()):
			var b: Dictionary = squads[j]
			if not active(b):
				continue
			var o := _overlap(a, b, 0.0 if a["side"] != b["side"] else 3.0)
			var pen: float = o["pen"]
			if pen <= 0.0:
				continue
			var ax: Vector2 = o["axis"]
			# хто йде — той поступається
			var wa := 0.5
			var ma: bool = a["order"] in ["move", "attack"] and not a["engaged"]
			var mb: bool = b["order"] in ["move", "attack"] and not b["engaged"]
			if ma and not mb:
				wa = 0.85
			elif mb and not ma:
				wa = 0.15
			a["center"] -= ax * pen * wa
			b["center"] += ax * pen * (1.0 - wa)


## Скільки бійців att дістає до vict: обмежує і бік att, повернутий до ворога,
## і бік vict, по якому б'ють (короткий бік нападник охоплює з кутів).
func _side_len(sq: Dictionary, other: Dictionary) -> int:
	return cols_eff(sq) if side_hit(sq, other) != "flank" else ranks(sq)


func _fighters(att: Dictionary, vict: Dictionary) -> int:
	return mini(_side_len(att, vict), _side_len(vict, att) * 2 + 4)


## Рукопашна: att б'є vict. Гинуть передні ряди vict, задні заступають.
func _melee(att: Dictionary, vict: Dictionary, dt: float) -> void:
	if not active(att) or not active(vict):
		return
	var mult := 1.0
	match side_hit(vict, att):
		"flank": mult = FLANK_MULT
		"rear": mult = REAR_MULT
	if float(att["charge_t"]) > 0.0:
		mult *= 1.7 if tactic == "lob" and att["side"] == 0 else 1.4
	var df := float(vict["def"]) * (1.3 if vict["hold_bonus"] else 1.0)
	var morale_f := clampf(float(att["morale"]) / 60.0, 0.6, 1.2)
	vict["kill_acc"] = float(vict["kill_acc"]) + dt * _fighters(att, vict) * float(att["atk"]) * KR * mult * morale_f / df
	melee_hits += 1
	while float(vict["kill_acc"]) >= 1.0 and active(vict):
		vict["kill_acc"] = float(vict["kill_acc"]) - 1.0
		_kill(vict, att["center"], 1.0 + (mult - 1.0) * 0.5)


## Убити одного бійця з переднього краю, найближчого до точки from.
func _kill(sq: Dictionary, from: Vector2, fear := 1.0) -> void:
	var lm := live_men(sq)
	if lm.is_empty():
		return
	var pool := lm.slice(0, mini(lm.size(), cols_eff(sq) * 2))
	var best = pool[0]
	var bd := INF
	for m in pool:
		var d: float = m["pos"].distance_squared_to(from) + randf() * 40.0
		if d < bd:
			bd = d
			best = m
	best["down"] = true
	sq["lm"].erase(best)
	sq["morale"] = float(sq["morale"]) - LOSS_MORALE / float(sq["n0"]) * fear


func _shoot(sq: Dictionary, dt: float) -> void:
	if not active(sq) or sq["engaged"] or float(sq["range"]) <= 0.0:
		return
	if sq["order"] == "move":
		return
	var tg = _shoot_target(sq)
	if tg == null:
		return
	for m in _shooters(sq):
		m["fire_cd"] = float(m["fire_cd"]) - dt
		if float(m["fire_cd"]) <= 0.0:
			_fire(sq, m, tg, 1.0)


func _fire(sq: Dictionary, m: Dictionary, tg: Dictionary, mult: float) -> void:
	m["ammo"] = int(m["ammo"]) - 1
	m["fire_cd"] = RELOAD * randf_range(0.8, 1.25)
	m["flash"] = 0.2
	shot_count += 1
	var lm := live_men(tg)
	if lm.is_empty():
		return
	if randf() < 0.35:
		shots.append({"a": m["pos"], "b": lm[randi() % mini(lm.size(), cols_eff(tg) * 2)]["pos"], "t": 0.2})
	tg["shot_at"] = 1.5
	var acc := float(sq["acc"]) * mult
	if side_hit(tg, sq) != "front":
		acc *= 1.3
	if randf() < acc:
		_kill(tg, m["pos"], 1.2)


func _morale(sq: Dictionary, dt: float) -> void:
	if not active(sq):
		return
	var mo := float(sq["morale"])
	match int(sq["flanked"]):
		1: mo -= 1.5 * dt
		2: mo -= 3.5 * dt
	if not sq["engaged"] and float(sq["shot_at"]) <= 0.0:
		mo = minf(float(sq["morale0"]), mo + 0.6 * dt)
	sq["morale"] = mo
	var left := live_men(sq).size()
	if mo <= 0.0 or left < int(sq["n0"]) * 0.2:
		_rout(sq)


func _rout(sq: Dictionary) -> void:
	if sq["routed"]:
		return
	sq["routed"] = true
	_say(sq, "не витримали й тікають!" if sq["side"] == 0 else "ватага тікає!")
	# сусіди бачать утечу — і їм лячно
	for o in squads:
		if o["side"] == sq["side"] and active(o) and o["center"].distance_to(sq["center"]) < 140.0:
			o["morale"] = float(o["morale"]) - 10.0


## Бійці йдуть до своїх місць у строю; ті, що тікають, — розбігаються.
func _men(sq: Dictionary, dt: float) -> void:
	var lm := live_men(sq)
	if lm.is_empty():
		return
	for m in lm:
		m["flash"] = maxf(0.0, float(m["flash"]) - dt)
	if sq["routed"]:
		var away := Vector2(-1, 1).normalized() if sq["side"] == 0 else Vector2(1, -1).normalized()
		for m in lm:
			m["pos"] += (away + Vector2(randf() - 0.5, randf() - 0.5) * 0.6) * float(sq["speed"]) * 1.5 * dt
			m["ph"] = float(m["ph"]) + dt * 10.0
			m["moving"] = true
			if m["pos"].x < 0 or m["pos"].y > FIELD or m["pos"].x > FIELD or m["pos"].y < 0:
				m["fled"] = true
		_refresh(sq)
		return
	var spd := float(sq["speed"]) * (1.7 if sq["run"] else 1.0) * 1.6 + 6.0
	var n := lm.size()
	var ce := cols_eff(sq, n)
	for i in n:
		var m: Dictionary = lm[i]
		var goal := slot(sq, i, n)
		if sq["engaged"] and i < ce:
			goal += Vector2(sq["face"]) * (1.2 + sin(float(m["ph"]) * 0.7) * 1.0)    # передні рубаються
			m["ph"] = float(m["ph"]) + dt * 6.0
		var dv: Vector2 = goal - m["pos"]
		var l := dv.length()
		m["moving"] = l > 0.8
		if l > 0.2:
			m["pos"] += dv / l * minf(l, spd * dt)
			if l > 0.8:
				m["ph"] = float(m["ph"]) + dt * 9.0
	sq["leader"] = sq["center"] - Vector2(sq["face"]) * (ranks(sq, n) / 2.0 + 1.5) * SP


func _check_end() -> void:
	if done:
		return
	var ours_on := our_squads().any(func(s): return active(s))
	var en_on := enemy_squads().any(func(s): return active(s))
	if not en_on:
		log.append("Ворог не витримав і втік у степ.")
		_finish(true)
	elif not ours_on:
		log.append("Наші не витримали й відступили.")
		_finish(false)
	elif t > 420.0:
		log.append("Бились до темряви й розійшлися.")
		_finish(float(alive(1).size()) / total(1) < float(alive(0).size()) / total(0))


func _finish(win: bool) -> void:
	done = true
	won = win
	# доля отаманів вирішується раз: що більше ватага втратила, то вірогідніше отаман упав (поранений)
	var down: Array = []
	for sq in our_squads():
		var lost := 1.0 - float(live_men(sq).size()) / float(sq["n0"])
		var p := lost * 0.8 * (0.5 if osavul else 1.0) * (0.6 if retreated else 1.0)
		if live_men(sq).is_empty() or randf() < p:
			down.append(sq["pid"])
	_cas["wounded"] = down


func run_auto(max_t := 460.0) -> void:
	auto_ours = true
	while not done and t < max_t:
		step(0.2)
	if not done:
		_finish(false)


## Що сталося з людьми загону. Ніхто з хутора в бою не гине: отаман, що впав, — поранений.
func casualties() -> Dictionary:
	var en_down := 0
	var our_down := 0
	for sq in squads:
		for m in sq["men"]:
			if m["down"]:
				if sq["side"] == 1:
					en_down += 1
				else:
					our_down += 1
	return {"wounded": _cas.get("wounded", []), "dead": [], "enemy_down": en_down, "enemy_total": total(1),
		"our_down": our_down, "our_total": total(0)}
