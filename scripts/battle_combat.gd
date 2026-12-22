extends "res://scripts/battle_ai.gd"
## Сутичка: стрільба, гармата, рукопашна, втрати, дух і втеча, кінець бою.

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
		att["charge_t"] = 3.5 if att["run"] or att["cav"] else 2.5
	if att["hidden"]:
		vict["morale"] = float(vict["morale"]) - 12.0
		_say(vict, "засідка!")
	if att["cav"] and float(att["charge_t"]) > 0.0:
		vict["morale"] = float(vict["morale"]) - 5.0     # удар кінноти з розгону лякає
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


## Рукопашна: att б'є vict. Гинуть передні ряди vict, задні заступають.
func _melee(att: Dictionary, vict: Dictionary, dt: float) -> void:
	if not active(att) or not active(vict):
		return
	var mult := 1.0
	match side_hit(vict, att):
		"flank": mult = FLANK_MULT
		"rear": mult = REAR_MULT
	if float(att["charge_t"]) > 0.0:
		mult *= 2.0 if att["cav"] else 1.6
	elif att["cav"]:
		mult *= 0.8                                            # кіннота в тисняві слабша, ніж з розгону
	mult *= height_bonus(att["center"], vict["center"])     # згори вниз б'ють сильніше
	mult *= fat_mult(att)
	att["fatigue"] = minf(100.0, float(att["fatigue"]) + dt * FATIGUE_RATE * 0.9 * float(att.get("gmods", {}).get("fatigue", 1.0)))
	var df := float(vict["def"]) * (1.3 if vict["hold_bonus"] else 1.0)
	if in_forest(vict["center"]):
		df *= 1.2
	elif in_water(vict["center"]):
		df *= 0.75
	var morale_f := clampf(float(att["morale"]) / 60.0, 0.6, 1.2)
	vict["kill_acc"] = float(vict["kill_acc"]) + dt * _fighters(att, vict) * float(att["atk"]) * KR * mult * morale_f / df
	melee_hits += 1
	while float(vict["kill_acc"]) >= 1.0 and active(vict):
		vict["kill_acc"] = float(vict["kill_acc"]) - 1.0
		_kill(vict, att["center"], (1.0 + (mult - 1.0) * 0.5) * float(att.get("gmods", {}).get("fear", 1.0)))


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


## Ціль для стрільби: наказана (якщо в полі зору), інакше — найближча в полі зору, коли «за готовністю».
func fire_target(sq: Dictionary) -> Variant:
	var tg = squad_by_id(int(sq["target"]))
	if tg != null and active(tg) and in_sight(sq, tg) and sq["order"] == "attack":
		return tg
	if not sq["fire_at_will"]:
		return null
	var best = null
	var bd := INF
	for o in squads:
		if o["side"] == sq["side"] or not active(o) or not in_sight(sq, o):
			continue
		var d: float = sq["center"].distance_to(o["center"])
		if d < bd:
			bd = d
			best = o
	return best


func _shoot(sq: Dictionary, dt: float) -> void:
	if not active(sq) or sq["engaged"] or float(sq["range"]) <= 0.0:
		return
	if sq["order"] == "move" or (sq["melee_mode"] and sq["order"] == "attack"):
		return
	if sq["gun"]:
		sq["gun_cd"] = float(sq["gun_cd"]) - dt
		if float(sq["gun_cd"]) <= 0.0 and int(sq["gun_shots"]) > 0:
			var gt = fire_target(sq)
			if gt != null:
				_cannon(sq, gt)
		return
	var tg = fire_target(sq)
	if tg == null:
		return
	if sq.get("rank_fire", false):
		_rank_fire(sq, tg, dt)
		return
	for m in _shooters(sq):
		m["fire_cd"] = float(m["fire_cd"]) - dt
		if float(m["fire_cd"]) <= 0.0:
			_fire(sq, m, tg, 1.0)


## Стрільба шеренгами: шеренга дає залп разом і заряджає, тим часом стріляє наступна — і так по колу.
## Перезарядка кожної шеренги — та сама (RELOAD), але вогонь іде безперервно, бо шеренг кілька.
func _rank_fire(sq: Dictionary, tg: Dictionary, dt: float) -> void:
	sq["rank_cd"] = float(sq.get("rank_cd", 0.0)) - dt
	if float(sq["rank_cd"]) > 0.0:
		return
	var rk := maxi(1, ranks(sq))
	var r0 := int(sq.get("rank_turn", 0)) % rk
	for i in rk:                      # шеренгу без зарядів пропускаємо
		sq["rank_turn"] = (r0 + i) % rk
		var men := _shooters(sq)
		if men.is_empty():
			continue
		for m in men:
			_fire(sq, m, tg, 1.0)
			m["kneel"] = RELOAD * float(sq.get("reload", 1.0)) * 0.85   # присідає заряджати, задні стріляють понад головами
		break
	sq["rank_turn"] = (int(sq["rank_turn"]) + 1) % rk
	sq["rank_cd"] = RELOAD * float(sq.get("reload", 1.0)) / float(rk) * randf_range(0.9, 1.1)


## Постріл гармати: ядро проорює стрій — кілька загиблих, страх у ватазі.
func _cannon(sq: Dictionary, tg: Dictionary) -> void:
	sq["gun_shots"] = int(sq["gun_shots"]) - 1
	sq["gun_cd"] = CANNON_RELOAD * (1.3 if fat_mult(sq) < 0.9 else 1.0)
	shot_count += 1
	cannon_hits += 1
	var lm := live_men(tg)
	if lm.is_empty():
		return
	var hit: Vector2 = lm[randi() % mini(lm.size(), cols_eff(tg) * 2)]["pos"]
	var a: Vector2 = Vector2(sq["center"]) + Vector2(sq["face"]) * 6.0
	var fly := a.distance_to(hit) / BALL_SPEED
	if weather == "rain" and randf() < 0.5:
		shots.append({"a": a, "b": hit, "t": fly, "d": fly, "big": true, "miss": true})
		return
	var lands := randf() <= 0.75 * height_bonus(sq["center"], tg["center"], 0.85, 1.3) * (0.6 if in_forest(tg["center"]) else 1.0)
	shots.append({"a": a, "b": hit, "t": fly, "d": fly, "big": true, "miss": not lands})
	if lands:
		pending.append({"at": t + fly, "kind": "ball", "sq": tg["id"], "hit": hit})


## Ядро долетіло: проорює стрій — кілька загиблих, страх у ватазі.
func _ball_lands(tg: Dictionary, hit: Vector2) -> void:
	var lm := live_men(tg)
	if lm.is_empty():
		return
	var k := randi_range(2, 5)
	var near := lm.duplicate()
	near.sort_custom(func(a, b): return a["pos"].distance_squared_to(hit) < b["pos"].distance_squared_to(hit))
	for i in mini(k, near.size()):
		near[i]["down"] = true
		tg["lm"].erase(near[i])
		tg["morale"] = float(tg["morale"]) - LOSS_MORALE / float(tg["n0"]) * 1.4
	tg["morale"] = float(tg["morale"]) - 6.0
	tg["shot_at"] = 2.0


func _fire(sq: Dictionary, m: Dictionary, tg: Dictionary, mult: float) -> void:
	m["ammo"] = int(m["ammo"]) - 1
	m["fire_cd"] = RELOAD * float(sq.get("reload", 1.0)) * randf_range(0.8, 1.25)
	m["flash"] = 0.2
	shot_count += 1
	if weather == "rain" and randf() < RAIN_MISFIRE:
		return      # осічка: мокрий порох
	var lm := live_men(tg)
	if lm.is_empty():
		return
	var aim: Vector2 = lm[randi() % mini(lm.size(), cols_eff(tg) * 2)]["pos"]
	var fly: float = Vector2(m["pos"]).distance_to(aim) / BULLET_SPEED
	tg["shot_at"] = 1.5
	var acc := float(sq["acc"]) * mult * height_bonus(sq["center"], tg["center"], 0.85, 1.3)
	if side_hit(tg, sq) != "front":
		acc *= 1.3
	if in_forest(tg["center"]):
		acc *= 0.5         # дерева приймають кулі
	if weather == "rain":
		acc *= 0.7
	acc *= float(tg.get("gmods", {}).get("hide", 1.0))   # темний жупан: важче вцілити
	var hits := randf() < acc
	if randf() < 0.35 or hits:
		shots.append({"a": m["pos"], "b": aim, "t": fly, "d": fly, "miss": not hits})
	if hits:
		pending.append({"at": t + fly, "kind": "bullet", "sq": tg["id"], "from": m["pos"]})   # падає, коли куля долетить


## Кулі й ядра, що долетіли.
func _land_pending() -> void:
	if pending.is_empty():
		return
	var still: Array = []
	for p in pending:
		if float(p["at"]) > t:
			still.append(p)
			continue
		var tg = squad_by_id(int(p["sq"]))
		if tg == null:
			continue
		if p["kind"] == "ball":
			_ball_lands(tg, p["hit"])
		else:
			_kill(tg, p["from"], 1.2)
	pending = still


func _morale(sq: Dictionary, dt: float) -> void:
	if not active(sq):
		return
	var mo := float(sq["morale"])
	match int(sq["flanked"]):
		1: mo -= 1.5 * MORALE_RATE * dt
		2: mo -= 3.5 * MORALE_RATE * dt
	if not sq["engaged"] and float(sq["shot_at"]) <= 0.0:
		mo = minf(float(sq["morale0"]), mo + 0.6 * MORALE_RATE * dt)
	if not sq["engaged"] and float(sq["moved"]) < 0.3:
		sq["fatigue"] = maxf(0.0, float(sq["fatigue"]) - 1.3 * FATIGUE_RATE * dt)
	if float(sq["fatigue"]) >= 75.0:
		mo -= 0.4 * MORALE_RATE * dt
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
