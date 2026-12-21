extends "res://scripts/battle_setup.gd"
## Розум ворога (і наших у бою без гравця): лінія, фланг, резерв, атака.

func _centroid(list: Array) -> Vector2:
	var c := Vector2.ZERO
	for sq in list:
		c += sq["center"]
	return c / maxf(1.0, list.size())


func _ai_move(sq: Dictionary, dest: Vector2, face: Vector2, run := false) -> void:
	sq["melee_mode"] = false
	sq["order"] = "move"
	sq["dest"] = _clamp(dest)
	sq["dest_face"] = face.normalized()
	sq["target"] = -1
	sq["run"] = run


func _ai_attack(sq: Dictionary, tg: Dictionary, run := false, melee := true) -> void:
	sq["order"] = "attack"
	sq["target"] = tg["id"]
	sq["run"] = run
	sq["melee_mode"] = melee


## Раз на пів секунди ворожий «отаман» роздає накази.
func _ai(dt: float) -> void:
	_ai_t -= dt
	if _ai_t > 0.0:
		return
	_ai_t = 0.5
	var ens := enemy_squads().filter(func(x): return active(x))
	var ours := our_squads().filter(func(x): return active(x))
	if ens.is_empty() or ours.is_empty():
		return
	var our_c := _centroid(ours)
	var en_c := _centroid(ens)
	var front := (our_c - en_c).normalized()
	var along := front.rotated(PI / 2)
	var busy := ens.filter(func(x): return x["engaged"])
	for sq in ens:
		if sq["engaged"]:
			continue
		var near = _nearest_squad(sq)
		if near == null:
			continue
		var d: float = sq["center"].distance_to(near["center"])
		var shoot: bool = has_ranged(sq)
		if sq["cav"]:
			# кіннота: крайня — в обхід, решта — з розгону на найближчих
			if String(sq.get("role", "line")) == "flank" and not sq["flank_go"] and t > 3.0:
				var srt2 := ours.duplicate()
				srt2.sort_custom(func(a, b): return Vector2(a["center"]).dot(along) < Vector2(b["center"]).dot(along))
				var end2: Dictionary = srt2[0] if float(sq["flank_side"]) < 0.0 else srt2[srt2.size() - 1]
				var pt2: Vector2 = _clamp(Vector2(end2["center"]) + along * float(sq["flank_side"]) * (half_w(end2) + 60.0) - front * 30.0)
				if sq["center"].distance_to(pt2) < 30.0 or t > 35.0:
					sq["flank_go"] = true
				else:
					_ai_move(sq, pt2, end2["center"] - pt2, true)
					continue
				_ai_attack(sq, end2, true)
			elif float(sq["fatigue"]) > 80.0 and d > 60.0:
				_ai_move(sq, sq["center"], front)        # перепочити
			else:
				_ai_attack(sq, near, true)
			continue
		# хто без набоїв або впритул до ворога — у шаблі
		if not shoot or d < 45.0:
			_ai_attack(sq, near, d < 120.0)
			continue
		match String(sq.get("role", "line")):
			"flank":
				if t < 5.0:
					_ai_line(sq, near, d, front, our_c)
					continue
				var side := float(sq["flank_side"])
				var srt := ours.duplicate()
				srt.sort_custom(func(a, b): return Vector2(a["center"]).dot(along) < Vector2(b["center"]).dot(along))
				var end: Dictionary = srt[0] if side < 0.0 else srt[srt.size() - 1]
				if sq["flank_go"]:
					_ai_attack(sq, end, true)
					continue
				# точка збоку від крайньої нашої ватаги, на одній глибині з нею
				var pt: Vector2 = _clamp(Vector2(end["center"]) + along * side * (half_w(end) + 70.0))
				if sq["center"].distance_to(pt) < 30.0 or t > 40.0:
					sq["flank_go"] = true
					_ai_attack(sq, end, true)
				else:
					_ai_move(sq, pt, end["center"] - pt, sq["center"].distance_to(pt) > 80.0)
			"reserve":
				if not busy.is_empty() or d < 150.0:
					var help: Dictionary = busy[0] if not busy.is_empty() else near
					var tgt = _nearest_squad(help)
					if tgt != null:
						_ai_attack(sq, tgt, true)
				else:
					_ai_move(sq, en_c - front * 70.0, front)
			_:
				_ai_line(sq, near, d, front, our_c)


## Лінія: усі ватаги наступають разом фронтом до нашого війська, стають на постріл і стріляють.
func _ai_line(sq: Dictionary, near: Dictionary, d: float, front: Vector2, our_c: Vector2) -> void:
	var rng := float(sq["range"]) + height(sq["center"])
	var depth := (our_c - Vector2(sq["center"])).dot(front)     # відстань до нашої лінії вздовж фронту
	if d > rng - 8.0 and depth > rng - 25.0:
		_ai_move(sq, Vector2(sq["center"]) + front * minf(d - (rng - 18.0), depth - (rng - 30.0)), front)
	else:
		sq["order"] = "idle"
		sq["melee_mode"] = false
		sq["target"] = near["id"]
		sq["dest_face"] = (Vector2(near["center"]) - Vector2(sq["center"])).normalized().lerp(front, 0.5).normalized()
		sq["dest"] = sq["center"]
