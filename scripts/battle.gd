extends "res://scripts/battle_orders.gd"
## Бій ватагами в дусі Total War (без графіки; малює battle_view*.gd). Тут — крок симуляції й рух.

# ---------- Крок симуляції ----------

func step(dt: float) -> void:
	if done:
		return
	if deploying:
		# розстановка: час стоїть, бійці лише стають на свої місця
		for sq in squads:
			if Vector2(sq["dest_face"]) != Vector2.ZERO and sq["side"] == 0:
				sq["face"] = Vector2(sq["dest_face"]).normalized()
				sq["dest_face"] = Vector2.ZERO
				_place(sq)
			_men(sq, dt)
		return
	t += dt
	for sq in squads:
		sq["hidden"] = in_forest(sq["center"]) or in_ravine(sq["center"])
	for s in shots:
		s["t"] = float(s["t"]) - dt
	shots = shots.filter(func(s): return float(s["t"]) > 0.0)
	_land_pending()
	_find_contacts()
	for sq in squads:
		sq["volley_cd"] = maxf(0.0, float(sq["volley_cd"]) - dt)
		sq["charge_t"] = maxf(0.0, float(sq["charge_t"]) - dt)
		sq["shot_at"] = maxf(0.0, float(sq["shot_at"]) - dt)
		_think(sq)
	_ai(dt)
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
	if sq["side"] == 1:
		return
	if auto_ours:
		if sq["order"] == "hold" or sq["order"] == "move" or sq["gun"]:
			return
		# ворожа кіннота поряд — зустріти її фронтом, а не підставити бік
		for o in squads:
			if o["side"] == 1 and o["cav"] and active(o) and not o["engaged"] and sq["center"].distance_to(o["center"]) < 90.0:
				if tg == null or not tg["cav"]:
					sq["target"] = o["id"]
					sq["order"] = "attack"
					tg = o
				break
		if tg == null:
			var n = _nearest_squad(sq)
			if n != null:
				sq["target"] = n["id"]
				sq["order"] = "attack"
				tg = n
		if tg != null:
			# «Бій без мене»: проти рушничної лінії найкраще одразу в шаблі, бігом на останніх кроках
			sq["melee_mode"] = true
			sq["run"] = sq.get("run_mode", false) or sq["center"].distance_to(tg["center"]) < 110.0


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
				var can_shoot: bool = has_ranged(sq)
				var want_shoot: bool = can_shoot and not sq["melee_mode"]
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
		var slope := (height(Vector2(sq["center"]) + dv / l * 6.0) - height(sq["center"])) / 6.0
		var running: bool = sq["run"] and float(sq["fatigue"]) < 85.0
		var stepv := minf(l, float(sq["speed"]) * (run_mult(sq) if running else 1.0) * align * clampf(1.0 - slope * 1.2, 0.6, 1.15) \
			* fat_mult(sq) * terrain_speed(sq["center"]) * (0.9 if weather == "rain" else 1.0) * dt)
		sq["center"] += dv / l * stepv
		sq["moved"] = minf(3.0, float(sq["moved"]) + dt * 1.5)
		sq["fatigue"] = minf(100.0, float(sq["fatigue"]) + dt * FATIGUE_RATE * ((1.8 if sq["cav"] else 2.2) if running else 0.35) * float(sq.get("gmods", {}).get("fatigue", 1.0)))
	else:
		if sq["order"] == "move":
			sq["order"] = "idle"
		if Vector2(sq["dest_face"]) != Vector2.ZERO:
			_turn(sq, sq["dest_face"], dt)
	sq["center"] = _clamp(sq["center"])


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


## Бійці йдуть до своїх місць у строю; ті, що тікають, — розбігаються.
func _men(sq: Dictionary, dt: float) -> void:
	var lm := live_men(sq)
	if lm.is_empty():
		return
	for m in lm:
		m["flash"] = maxf(0.0, float(m["flash"]) - dt)
	if sq["routed"]:
		var away := Vector2(-1, 1).normalized() if sq["side"] == 0 else Vector2(1, -1).normalized()
		# ворожа кіннота добиває утікачів
		var hunters: Array = squads.filter(func(o): return o["side"] != sq["side"] and o["cav"] and active(o) and not o["engaged"])
		for m in lm:
			for h in hunters:
				if m["pos"].distance_to(h["center"]) < 35.0 and randf() < dt * 1.0:
					m["down"] = true
					break
			if m["down"]:
				continue
			m["pos"] += (away + Vector2(randf() - 0.5, randf() - 0.5) * 0.6) * float(sq["speed"]) * 1.5 * dt
			m["ph"] = float(m["ph"]) + dt * 10.0
			m["moving"] = true
			if m["pos"].x < 0 or m["pos"].y > FIELD or m["pos"].x > FIELD or m["pos"].y < 0:
				m["fled"] = true
		_refresh(sq)
		return
	var spd := (float(sq["speed"]) * (run_mult(sq) if sq["run"] else 1.0) * 1.6 + 6.0) * fat_mult(sq) * terrain_speed(sq["center"])
	# стрій розвернувся помітно — бійці заново шукають найближчі місця (повертаються на місці, а не обходять одне одного)
	if Vector2(sq.get("_assign_face", sq["face"])).dot(sq["face"]) < 0.8:
		_assign_slots(sq)
		lm = live_men(sq)
	var n := lm.size()
	var ce := cols_eff(sq, n)
	var marching: bool = sq["order"] in ["move", "attack"]
	for i in n:
		var m: Dictionary = lm[i]
		var goal := slot(sq, i, n)
		if sq["engaged"] and i < ce:
			goal += Vector2(sq["face"]) * (1.2 + sin(float(m["ph"]) * 0.7) * 1.0)    # передні рубаються
			m["ph"] = float(m["ph"]) + dt * 6.0
		# присів після пострілу шеренгою — заряджає; встає, коли рушають чи б'ються
		if float(m.get("kneel", 0.0)) > 0.0:
			m["kneel"] = 0.0 if (marching or sq["engaged"]) else float(m["kneel"]) - dt
		var dv: Vector2 = goal - m["pos"]
		var l := dv.length()
		# кожен іде своїм кроком, розганяється й гальмує біля місця (без ривків)
		var vmax := spd * float(m.get("pace", 1.0))
		var want := dv / l * minf(vmax, l * 2.2) if l > 0.05 else Vector2.ZERO
		var v: Vector2 = m.get("vel", Vector2.ZERO)
		v = v.lerp(want, clampf(dt * 5.0, 0.0, 1.0))
		m["vel"] = v
		m["pos"] += v * dt
		m["moving"] = v.length() > 1.2
		if m["moving"]:
			m["ph"] = float(m["ph"]) + dt * 9.0 * clampf(v.length() / maxf(1.0, vmax), 0.5, 1.4)
	sq["leader"] = sq["center"] - Vector2(sq["face"]) * (ranks(sq, n) / 2.0 + 1.5) * float(sq["sp"])


func run_auto(max_t := 1500.0) -> void:
	begin()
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
