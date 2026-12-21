extends Control
## Поле бою: степ, фігурки загону й ворога, постріли, вози табору. Крокує симуляцію в реальному часі.

signal finished

const INK := Color("#2a1d12")
const CLOTH := [Color("#3f5f8a"), Color("#6e3b2a"), Color("#4f6b3a"), Color("#7a5a8a"), Color("#8a6a2a")]
const FIG := 2.0          # у скільки разів фігурки більші, ніж на хуторі

var sim                    # BattleSim
var speed := 1.0
var _phase := 0.0
var _tufts: Array = []
var _hills: Array = []
var _wagons: Array = []
var _puffs: Array = []      # {pos, t}
var _ended := false
var _seen_shots := 0
var _seen_hits := 0
var _end_t := 0.0


func start(b) -> void:
	sim = b
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	_tufts.clear()
	for i in 140:
		_tufts.append(Vector2(rng.randf_range(0, 900), rng.randf_range(0, 500)))
	_hills = [Vector2(120, 30), Vector2(520, 18), Vector2(800, 40)]
	_wagons.clear()
	if sim.tabor_r > 0.0:
		var n := int(TAU * sim.tabor_r / 30.0)
		for i in n:
			var a := TAU * i / n
			_wagons.append({"pos": sim.tabor_c + Vector2(cos(a), sin(a)) * sim.tabor_r, "rot": a + PI / 2})
	_ended = false
	_end_t = 0.0
	_seen_shots = 0
	_seen_hits = 0
	set_process(true)


func _k() -> float:
	return minf(size.x / 900.0, size.y / 500.0)


func _off() -> Vector2:
	return (size - Vector2(900, 500) * _k()) / 2.0


func to_screen(p: Vector2) -> Vector2:
	return _off() + p * _k()


func _process(delta: float) -> void:
	if sim == null:
		return
	_phase += delta * 9.0
	if not sim.done:
		var left := delta * speed
		while left > 0.0:
			var dt := minf(0.05, left)
			sim.step(dt)
			left -= dt
	var fresh: int = mini(sim.shot_count - _seen_shots, sim.shots.size())
	_seen_shots = sim.shot_count
	if fresh > 0:
		for i in range(sim.shots.size() - fresh, sim.shots.size()):
			_puffs.append({"pos": sim.shots[i]["a"] + Vector2(10, -16), "t": 0.0})
		Snd.play("shot")
	if sim.melee_hits > _seen_hits:
		Snd.play("clash")
	_seen_hits = sim.melee_hits
	for p in _puffs:
		p["t"] += delta
	_puffs = _puffs.filter(func(p): return p["t"] < 1.2)
	if sim.done and not _ended:
		_end_t += delta
		if _end_t > 1.6:
			_ended = true
			finished.emit()
	queue_redraw()


func _draw() -> void:
	if sim == null:
		return
	var k := _k()
	var o := _off()
	# небо й степ
	draw_rect(Rect2(Vector2.ZERO, size), Color("#c9b57c"))
	for h in _hills:
		draw_set_transform(o + h * k, 0.0, Vector2(k * 2.6, k * 0.7))
		draw_circle(Vector2.ZERO, 30.0, Color("#b9a46a"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for t in _tufts:
		var s: Vector2 = o + t * k
		draw_line(s, s + Vector2(-3, -6) * k, Color("#8b7a3e"), 1.4)
		draw_line(s, s + Vector2(1, -8) * k, Color("#8b7a3e"), 1.4)
		draw_line(s, s + Vector2(4, -5) * k, Color("#8b7a3e"), 1.4)
	for w in _wagons:
		_draw_wagon(o + w["pos"] * k, float(w["rot"]), k)
	# фігурки з глибиною: дальші (вищі) малюємо раніше
	var order: Array = sim.units.duplicate()
	order.sort_custom(func(a, b): return (a["pos"].y - (100.0 if a["down"] else 0.0)) < (b["pos"].y - (100.0 if b["down"] else 0.0)))
	for u in order:
		_draw_unit(u, k)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for s in sim.shots:
		draw_line(o + (s["a"] + Vector2(10, -16)) * k, o + (s["b"] + Vector2(0, -16)) * k, Color(1.0, 0.85, 0.4, 0.8), 1.6)
	for p in _puffs:
		var a := 1.0 - float(p["t"]) / 1.2
		draw_circle(o + (p["pos"] + Vector2(0, -p["t"] * 14.0)) * k, (5.0 + p["t"] * 9.0) * k, Color(0.92, 0.9, 0.86, 0.6 * a))


func _draw_wagon(c: Vector2, rot: float, k: float) -> void:
	draw_set_transform(c, rot, Vector2(k, k))
	draw_rect(Rect2(-13, -6, 26, 12), Color("#7a5530"))
	draw_rect(Rect2(-13, -6, 26, 12), INK, false, 1.4)
	draw_line(Vector2(-13, 0), Vector2(13, 0), Color("#5a3d20"), 1.2)
	draw_circle(Vector2(-9, 7), 3.5, Color("#4a3420"))
	draw_circle(Vector2(9, 7), 3.5, Color("#4a3420"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_unit(u: Dictionary, k: float) -> void:
	var pos: Vector2 = to_screen(u["pos"])
	var s := k * FIG
	var face := 1.0 if u["side"] == 0 else -1.0
	if u["down"]:
		draw_set_transform(pos, -PI / 2 * face, Vector2(s * 0.9, s * 0.9))
	else:
		draw_set_transform(pos, 0.0, Vector2(s * face, s))
	var moving: bool = not u["down"] and not sim.done
	var ph := _phase + float(hash(u["pid"]) % 7) + float(int(u["pos"].x) % 5)
	match u["kind"]:
		"rider", "nogai":
			_draw_rider(u, ph, moving)
		"janissary":
			_draw_janissary(u, ph, moving)
		_:
			_draw_kozak(u, ph, moving)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if not u["down"]:
		var frac := clampf(float(u["hp"]) / float(u["max_hp"]), 0.0, 1.0)
		var top := pos + Vector2(-10, -30 if u["kind"] in ["rider", "nogai"] else -26) * s / 1.0 * 0.95
		draw_rect(Rect2(top, Vector2(20 * s / 2.3, 3)), Color(0, 0, 0, 0.35))
		draw_rect(Rect2(top, Vector2(20 * s / 2.3 * frac, 3)), Color("#3c8a3a") if u["side"] == 0 else Color("#a8341e"))


func _tint(c: Color, u: Dictionary) -> Color:
	if u["down"]:
		return c.lerp(Color("#8a8070"), 0.55)
	if float(u["flash"]) > 0.0:
		return c.lerp(Color.WHITE, 0.6)
	return c


func _draw_kozak(u: Dictionary, ph: float, moving: bool) -> void:
	var sw := sin(ph) * 3.0 if moving else 0.0
	var vid := int(u["pid"])
	var kind: String = u["kind"]
	var body := Color("#f1ead8")
	if kind == "hero":
		body = Color("#a8241e")
	elif kind == "kozak":
		body = CLOTH[absi(vid) % CLOTH.size()]
	var hip := Vector2(0, -7)
	var legs := Color("#3a2a1e") if kind != "hero" else Color("#2f3f6e")
	draw_line(hip, Vector2(-2 + sw, 0), _tint(legs, u), 2.4, true)
	draw_line(hip, Vector2(2 - sw, 0), _tint(legs, u), 2.4, true)
	var torso := Rect2(hip + Vector2(-3.5, -9), Vector2(7, 9))
	draw_rect(torso, _tint(body, u), true)
	draw_rect(torso, INK, false, 1.0)
	if kind == "hero":
		draw_line(hip + Vector2(-3.5, -3), hip + Vector2(3.5, -3), Color("#e0b440"), 1.6)
	var head := hip + Vector2(0, -12.5)
	draw_circle(head, 3.4, _tint(Color("#e8c4a0"), u))
	draw_arc(head, 3.4, 0, TAU, 12, INK, 1.0, true)
	if kind == "naimyt":
		draw_line(head + Vector2(-5, -2.4), head + Vector2(5, -2.4), Color("#d9b86a"), 2.2, true)
		draw_rect(Rect2(head + Vector2(-2.6, -5.4), Vector2(5.2, 3)), Color("#d9b86a"), true)
	else:
		draw_line(head + Vector2(0, -3.4), head + Vector2(2.6, -5.4), INK, 1.6, true)
	if u["down"]:
		return
	# зброя: рушниця за спиною, шабля в руці, що махає в бою
	var hand := hip + Vector2(3.5, -6)
	if int(u["ammo"]) > 0 and float(u["cd"]) > 1.0:
		draw_line(hand, hand + Vector2(11, -2), Color("#3a2a1e"), 1.6)
	else:
		var a := -0.9 + (sin(ph * 1.6) * 0.8 if moving else 0.0)
		draw_line(hand, hand + Vector2(cos(a), sin(a)) * 10.0, Color("#c9c9c9"), 1.4)


func _draw_rider(u: Dictionary, ph: float, moving: bool) -> void:
	var nogai: bool = u["kind"] == "nogai"
	var gallop := sin(ph * 1.3) * 3.5 if moving else 0.0
	var horse := _tint(Color("#8a6a48") if nogai else Color("#5a3a22"), u)
	var bob := absf(sin(ph * 1.3)) * 1.2 if moving else 0.0
	var sc := 0.85 if nogai else 1.0
	var b := Vector2(0, -8 - bob) * sc
	# ноги коня
	for x in [-7.0, -4.0, 5.0, 8.0]:
		var sgn := 1.0 if int(x) % 2 == 0 else -1.0
		draw_line(b + Vector2(x, 2) * sc, Vector2(x + gallop * sgn, 0) * sc, INK, 1.6, true)
	# тулуб коня (еліпс), шия й голова — дивиться вперед (вліво для ворога завдяки дзеркалу)
	var pts := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16
		pts.append(b + Vector2(cos(a) * 10, sin(a) * 4.2) * sc)
	draw_colored_polygon(pts, horse)
	pts.append(pts[0])
	draw_polyline(pts, INK, 1.0, true)
	draw_line(b + Vector2(8, -1) * sc, b + Vector2(12, -8) * sc, horse, 3.4, true)
	draw_circle(b + Vector2(13, -8) * sc, 2.4 * sc, horse)
	draw_line(b + Vector2(-10, 0) * sc, b + Vector2(-13, 4) * sc, INK, 1.4, true)
	# вершник
	var seat := b + Vector2(0, -3) * sc
	var coat := _tint(Color("#3f6a4a") if nogai else Color("#9a2a2a"), u)
	draw_rect(Rect2(seat + Vector2(-3, -9), Vector2(6, 9)), coat, true)
	draw_rect(Rect2(seat + Vector2(-3, -9), Vector2(6, 9)), INK, false, 1.0)
	var head := seat + Vector2(0, -12)
	draw_circle(head, 3.0, _tint(Color("#d9b08a"), u))
	draw_arc(head, 3.0, 0, TAU, 10, INK, 1.0, true)
	# гостра шапка з хутряним околом
	draw_colored_polygon(PackedVector2Array([head + Vector2(-3.4, -1.5), head + Vector2(3.4, -1.5), head + Vector2(0.5, -8)]), _tint(Color("#6a2a2a") if not nogai else Color("#5a5030"), u))
	draw_line(head + Vector2(-3.6, -1.6), head + Vector2(3.6, -1.6), Color("#4a3a2a"), 2.0)
	if u["down"]:
		return
	var a := -1.1 + (sin(ph * 1.7) * 0.9 if moving else 0.0)
	draw_line(seat + Vector2(3, -6), seat + Vector2(3, -6) + Vector2(cos(a), sin(a)) * 10.0, Color("#d8d8d8"), 1.4, true)


func _draw_janissary(u: Dictionary, ph: float, moving: bool) -> void:
	var sw := sin(ph * 0.8) * 2.4 if moving else 0.0
	var hip := Vector2(0, -7)
	draw_line(hip, Vector2(-2 + sw, 0), INK, 2.4, true)
	draw_line(hip, Vector2(2 - sw, 0), INK, 2.4, true)
	# довгий синій каптан
	draw_colored_polygon(PackedVector2Array([hip + Vector2(-3.5, -9), hip + Vector2(3.5, -9), hip + Vector2(5, 4), hip + Vector2(-5, 4)]), _tint(Color("#2f4f8a"), u))
	draw_polyline(PackedVector2Array([hip + Vector2(-3.5, -9), hip + Vector2(-5, 4), hip + Vector2(5, 4), hip + Vector2(3.5, -9), hip + Vector2(-3.5, -9)]), INK, 1.0, true)
	draw_line(hip + Vector2(-3.5, -3), hip + Vector2(3.5, -3), _tint(Color("#c8a040"), u), 1.6)
	var head := hip + Vector2(0, -12.5)
	draw_circle(head, 3.2, _tint(Color("#d9b08a"), u))
	draw_arc(head, 3.2, 0, TAU, 10, INK, 1.0, true)
	draw_line(head + Vector2(-2, 1.2), head + Vector2(2, 1.2), INK, 1.0)
	# високий білий берк, що звисає назад
	var berk := PackedVector2Array([head + Vector2(-3, -2), head + Vector2(3, -2), head + Vector2(2, -7), head + Vector2(-1, -8), head + Vector2(-5, -5)])
	draw_colored_polygon(berk, _tint(Color("#f2eee4"), u))
	berk.append(berk[0])
	draw_polyline(berk, INK, 1.0, true)
	if u["down"]:
		return
	draw_line(hip + Vector2(2, -6), hip + Vector2(14, -8), Color("#3a2a1e"), 1.8, true)
