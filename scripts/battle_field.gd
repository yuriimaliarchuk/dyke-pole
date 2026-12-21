extends "res://scripts/battle_state.gd"
## Поле: рельєф, пагорби, гаї, балка, річка й броди, видимість.

# ---------- Рельєф ----------

func _make_terrain() -> void:
	_make_hills()
	forests = []
	ravine = {}
	river = {}
	var far_from_troops := func(c: Vector2, r: float) -> bool:
		for sq in squads:
			if c.distance_to(sq["center"]) < r + 70.0:
				return false
		return true
	for i in randi_range(0, 2):
		for tries in 30:
			var c := Vector2(randf_range(150, 750), randf_range(150, 750))
			var r := randf_range(45, 75)
			if far_from_troops.call(c, r) and forests.all(func(f): return c.distance_to(f["c"]) > 160.0):
				forests.append({"c": c, "r": r})
				break
	if randf() < 0.35:
		for tries in 30:
			var c := Vector2(randf_range(250, 650), randf_range(250, 650))
			var dir := Vector2.RIGHT.rotated(randf() * TAU)
			var a := c - dir * 110.0
			var b := c + dir * 110.0
			var ok := true
			for sq in squads:
				if _seg_dist(sq["center"], a, b) < 60.0:
					ok = false
			if ok:
				ravine = {"a": a, "b": b, "w": 22.0, "d": 10.0}
				break
	if randf() < 0.3:
		var mid := Vector2(450, 450) + OUR_FACE * randf_range(-30, 30)
		river = {"a": mid - LINE_DIR * 800.0, "b": mid + LINE_DIR * 800.0, "w": 16.0,
			"fords": [mid + LINE_DIR * randf_range(-240, -70), mid + LINE_DIR * randf_range(70, 240)]}


func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var tt := clampf((p - a).dot(ab) / maxf(0.001, ab.length_squared()), 0.0, 1.0)
	return p.distance_to(a + ab * tt)


func in_forest(p: Vector2) -> bool:
	for f in forests:
		if p.distance_to(f["c"]) < float(f["r"]):
			return true
	return false


func near_ford(p: Vector2) -> bool:
	if river.is_empty():
		return false
	for f in river["fords"]:
		if p.distance_to(f) < 26.0:
			return true
	return false


func in_water(p: Vector2) -> bool:
	return not river.is_empty() and _seg_dist(p, river["a"], river["b"]) < float(river["w"]) and not near_ford(p)


func in_ravine(p: Vector2) -> bool:
	return not ravine.is_empty() and _seg_dist(p, ravine["a"], ravine["b"]) < float(ravine["w"]) * 0.8


## Наскільки місцевість гальмує: гай, вода, брід.
func terrain_speed(p: Vector2) -> float:
	if in_water(p):
		return 0.35
	if in_forest(p):
		return 0.65
	if near_ford(p) and _seg_dist(p, river["a"], river["b"]) < float(river["w"]):
		return 0.85
	return 1.0


func _make_hills() -> void:
	hills = []
	var n := randi_range(1, 3)
	var tries := 0
	while hills.size() < n and tries < 50:
		tries += 1
		var c := Vector2(randf_range(220, 680), randf_range(220, 680))
		var ok := true
		for h in hills:
			if c.distance_to(h["c"]) < 160.0:
				ok = false
		if ok:
			hills.append({"c": c, "r": randf_range(60, 110), "h": randf_range(14, 26)})


## Висота точки поля (пагорби — пологі «горби»).
func height(p: Vector2) -> float:
	var z := 0.0
	for h in hills:
		var d: float = p.distance_to(h["c"]) / float(h["r"])
		if d < 2.2:
			z += float(h["h"]) * exp(-d * d * 1.3)
	if not ravine.is_empty():
		var rd: float = _seg_dist(p, ravine["a"], ravine["b"]) / float(ravine["w"])
		if rd < 2.5:
			z -= float(ravine["d"]) * exp(-rd * rd * 1.5)
	if not river.is_empty():
		var wd: float = _seg_dist(p, river["a"], river["b"]) / float(river["w"])
		if wd < 2.5:
			z -= (0.8 if near_ford(p) else 3.0) * exp(-wd * wd * 1.2)
	return z


## Перевага висоти: +25% на кожні 20 одиниць, у межах.
func height_bonus(from: Vector2, to: Vector2, lo := 0.8, hi := 1.3) -> float:
	return clampf(1.0 + (height(from) - height(to)) / 20.0 * 0.25, lo, hi)


## Хто в полі зору стрільців: перед фронтом (±70°) і в досяжності.
func in_sight(sq: Dictionary, tg: Dictionary, extra := 0.0) -> bool:
	var d: Vector2 = Vector2(tg["center"]) - Vector2(sq["center"])
	var l := d.length()
	if l > float(sq["range"]) + height(sq["center"]) + extra:
		return false
	if tg["hidden"] and l > 60.0:
		return false       # у гаю чи балці не видно
	return l < 1.0 or Vector2(sq["face"]).dot(d / l) >= FIRE_ARC
