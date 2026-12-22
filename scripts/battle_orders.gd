extends "res://scripts/battle_combat.gd"
## Накази гравця: рух, стрій, атака, стояти, залп, вогонь за готовністю, рукопашна, відступ.

# ---------- Накази ----------

func order_move(id: int, dest: Vector2) -> void:
	var sq = squad_by_id(id)
	if sq == null or not active(sq) or sq["side"] != 0:
		return
	if deploying:
		# на розстановці ватага одразу стає на місце (у своїй зоні)
		sq["center"] = zone_clamp(dest)
		sq["dest"] = sq["center"]
		sq["dest_face"] = Vector2.ZERO
		sq["order"] = "idle"
		_place(sq)
		return
	sq["order"] = "move"
	sq["dest"] = _clamp(dest)
	sq["dest_face"] = Vector2.ZERO
	sq["target"] = -1
	sq["hold_bonus"] = false
	sq["run"] = bool(sq.get("run_mode", false))


## Шикування: стати лінією з центром dest, обличчям у face, шириною cols бійців.
func order_form(id: int, dest: Vector2, face: Vector2, cols: int) -> void:
	var sq = squad_by_id(id)
	if sq == null or not active(sq) or sq["side"] != 0:
		return
	sq["cols"] = clampi(cols, 3, live_men(sq).size())
	order_move(id, dest)
	sq["dest_face"] = face.normalized()
	if deploying:
		sq["face"] = face.normalized()
		sq["dest_face"] = Vector2.ZERO
		_place(sq)


func order_attack(id: int, target_id: int) -> void:
	var sq = squad_by_id(id)
	if sq == null or not active(sq) or sq["side"] != 0 or deploying:
		return
	sq["order"] = "attack"
	sq["target"] = target_id
	sq["hold_bonus"] = false
	sq["run"] = bool(sq.get("run_mode", false))


## «Стояти»: ватага зупиняється й тримає стрій (оборона ×1.3), стріляє по тих, хто в досяжності.
func order_hold(id: int) -> void:
	var sq = squad_by_id(id)
	if sq == null or not active(sq):
		return
	sq["order"] = "hold"
	sq["target"] = -1
	sq["dest"] = sq["center"]
	sq["hold_bonus"] = true


## Перемикачі як в Empire: стрільба за готовністю і рукопашна.
func set_fire_at_will(id: int, on: bool) -> void:
	var sq = squad_by_id(id)
	if sq != null:
		sq["fire_at_will"] = on


func set_melee(id: int, on: bool) -> void:
	var sq = squad_by_id(id)
	if sq != null:
		sq["melee_mode"] = on
		if on and sq["order"] == "attack":
			sq["run"] = true


func attack_all() -> void:
	if deploying:
		return
	for sq in our_squads():
		if active(sq) and not sq["gun"]:
			var tg = _nearest_squad(sq)
			if tg != null:
				order_attack(sq["id"], tg["id"])


func _shoot_target(sq: Dictionary, extra := 0.0) -> Variant:
	var tg = squad_by_id(int(sq["target"]))
	var rng := float(sq["range"]) + height(sq["center"]) + extra     # з пагорба видно й б'ється далі
	if tg != null and active(tg) and sq["center"].distance_to(tg["center"]) <= rng:
		return tg
	return _nearest_squad(sq, rng)


func _volley_target(sq: Dictionary) -> Variant:
	var tg = squad_by_id(int(sq["target"]))
	if tg != null and active(tg) and in_sight(sq, tg, 30.0):
		return tg
	var best = null
	var bd := INF
	for o in squads:
		if o["side"] != sq["side"] and active(o) and in_sight(sq, o, 30.0):
			var d: float = sq["center"].distance_to(o["center"])
			if d < bd:
				bd = d
				best = o
	return best


func can_volley(id: int) -> bool:
	var sq = squad_by_id(id)
	return sq != null and active(sq) and float(sq["volley_cd"]) <= 0.0 and not sq["engaged"] and not done \
		and not _volley_men(sq).is_empty() and _volley_target(sq) != null


## Хто стріляє на «Залп!»: звичайні — перша шеренга; ватага, що стріляє шеренгами, — уся разом.
func _volley_men(sq: Dictionary) -> Array:
	return _armed(sq) if sq.get("rank_fire", false) else _shooters(sq)


## «Залп!»: перша шеренга (а ватага, що стріляє шеренгами, — уся) стріляє разом, влучніше.
func volley(id: int) -> void:
	if not can_volley(id):
		return
	var sq = squad_by_id(id)
	var tg = _volley_target(sq)
	for m in _volley_men(sq):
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


## Режим бігу (R, як у Total War): ватага бігає на всі наступні накази, доки не вимкнути.
func set_run_mode(id: int, on: bool) -> void:
	var sq = squad_by_id(id)
	if sq == null or sq["side"] != 0:
		return
	sq["run_mode"] = on
	if sq["order"] in ["move", "attack"]:
		sq["run"] = on
