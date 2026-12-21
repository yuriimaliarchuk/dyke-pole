extends Control
## Ізометричне поле бою: дрібні фігурки ватаг, вози табору, постріли, вибір і накази.
## Права кнопка — вибрати свою ватагу. Ліва: по землі — іти туди, по ворогу — атакувати,
## по своїй ватазі — теж вибрати (на телефоні правої кнопки нема).

signal finished
signal selection_changed

const INK := Color("#2a1d12")
const CLOTH := [Color("#3f5f8a"), Color("#6e3b2a"), Color("#4f6b3a"), Color("#7a5a8a"), Color("#8a6a2a"), Color("#2f6a6a")]
const BANNER := [Color("#c0392b"), Color("#2f5fa8"), Color("#d4a017"), Color("#3f8a3a"), Color("#8a3f8a"), Color("#d46a17")]

var sim
var paused := false
var selected: Array = []        # id ватаг
var _tufts: Array = []
var _stones: Array = []
var _wagons: Array = []
var _puffs: Array = []
var _marks: Array = []          # {pos, t, col}
var _ended := false
var _end_t := 0.0
var _seen_shots := 0
var _seen_hits := 0


func start(b) -> void:
	sim = b
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	_tufts.clear()
	for i in 420:
		_tufts.append(Vector2(rng.randf_range(-80, 680), rng.randf_range(-80, 680)))
	_stones.clear()
	for i in 6:
		_stones.append({"pos": Vector2(rng.randf_range(60, 540), rng.randf_range(60, 540)), "r": rng.randf_range(14, 30)})
	_ended = false
	_end_t = 0.0
	_seen_shots = 0
	_seen_hits = 0
	selected = []
	for sq in sim.our_squads():
		selected.append(int(sq["id"]))
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process(true)


# ---------- Ізометрія ----------

func _k() -> float:
	return minf(size.x / 900.0, size.y / 430.0)


func iso(p: Vector2) -> Vector2:
	var k := _k()
	return size / 2.0 + Vector2((p.x - p.y), (p.x + p.y - 600.0) * 0.5) * k


func world(s: Vector2) -> Vector2:
	var k := _k()
	var a := (s.x - size.x / 2.0) / k                 # x - y
	var b := (s.y - size.y / 2.0) / k * 2.0 + 600.0   # x + y
	return Vector2((a + b) / 2.0, (b - a) / 2.0)


func squad_color(sq: Dictionary) -> Color:
	if sq["side"] == 1:
		return Color("#8a1f1f") if sq["kind"] != "janissary" else Color("#2f4f8a")
	return BANNER[int(sq["id"]) % BANNER.size()]


# ---------- Цикл ----------

func _process(delta: float) -> void:
	if sim == null:
		return
	if not sim.done and not paused:
		var left := delta
		while left > 0.0:
			var dt := minf(0.05, left)
			sim.step(dt)
			left -= dt
	var fresh: int = mini(sim.shot_count - _seen_shots, sim.shots.size())
	_seen_shots = sim.shot_count
	if fresh > 0:
		for i in range(sim.shots.size() - fresh, sim.shots.size()):
			_puffs.append({"pos": sim.shots[i]["a"], "t": 0.0})
		Snd.play("shot")
	if sim.melee_hits > _seen_hits:
		Snd.play("clash")
	_seen_hits = sim.melee_hits
	for p in _puffs:
		p["t"] += delta
	_puffs = _puffs.filter(func(p): return p["t"] < 1.4)
	for m in _marks:
		m["t"] += delta
	_marks = _marks.filter(func(m): return m["t"] < 0.8)
	var n0 := selected.size()
	selected = selected.filter(func(id): return sim.active(sim.squad_by_id(id)))
	if selected.size() != n0:
		selection_changed.emit()
	if sim.done and not _ended:
		_end_t += delta
		if _end_t > 1.6:
			_ended = true
			finished.emit()
	queue_redraw()


# ---------- Керування ----------

func select_only(id: int) -> void:
	selected = [id]
	selection_changed.emit()


func select_all() -> void:
	selected = []
	for sq in sim.our_squads():
		if sim.active(sq):
			selected.append(int(sq["id"]))
	selection_changed.emit()


func _squad_at(w: Vector2) -> Variant:
	var best = null
	var bd := 24.0
	for sq in sim.squads:
		if not sim.active(sq):
			continue
		for m in sim.live_men(sq):
			var d: float = w.distance_to(m["pos"])
			if d < bd:
				bd = d
				best = sq
	return best


func _gui_input(ev: InputEvent) -> void:
	if sim == null or sim.done:
		return
	if ev is InputEventMouseButton and ev.pressed:
		if ev.button_index == MOUSE_BUTTON_LEFT:
			tap(ev.position)
			accept_event()
		elif ev.button_index == MOUSE_BUTTON_RIGHT:
			var sq = _squad_at(world(ev.position))
			if sq != null and sq["side"] == 0:
				if ev.shift_pressed and not int(sq["id"]) in selected:
					selected.append(int(sq["id"]))
					selection_changed.emit()
				else:
					select_only(int(sq["id"]))
			accept_event()


## Ліва кнопка або тап.
func tap(screen: Vector2) -> void:
	var w := world(screen)
	var sq = _squad_at(w)
	if sq != null and sq["side"] == 0:
		select_only(int(sq["id"]))
	elif sq != null and sq["side"] == 1:
		for id in selected:
			sim.order_attack(id, int(sq["id"]))
		_marks.append({"pos": sq["center"], "t": 0.0, "col": Color("#e04a2a")})
	elif not selected.is_empty():
		var n := selected.size()
		for i in n:
			# кілька ватаг стають рядком, а не в одну купу
			var off := Vector2(1, 1).normalized() * (i - (n - 1) / 2.0) * 46.0
			sim.order_move(selected[i], w + off)
		_marks.append({"pos": w, "t": 0.0, "col": Color("#f2e6b0")})


# ---------- Малювання ----------

func _draw() -> void:
	if sim == null:
		return
	var k := _k()
	draw_rect(Rect2(Vector2.ZERO, size), Color("#bda86e"))
	var corners := PackedVector2Array([iso(Vector2(0, 0)), iso(Vector2(600, 0)), iso(Vector2(600, 600)), iso(Vector2(0, 600))])
	draw_colored_polygon(corners, Color("#c9b57c"))
	for st in _stones:
		draw_set_transform(iso(st["pos"]), 0.0, Vector2(1.0, 0.5))
		draw_circle(Vector2.ZERO, float(st["r"]) * k * 1.4, Color("#b8a36a"))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for t in _tufts:
		var s := iso(t)
		if s.x < -10 or s.y < -10 or s.x > size.x + 10 or s.y > size.y + 10:
			continue
		draw_line(s, s + Vector2(-2, -4), Color("#8b7a3e"), 1.0)
		draw_line(s, s + Vector2(1, -5), Color("#8b7a3e"), 1.0)
		draw_line(s, s + Vector2(3, -3), Color("#8b7a3e"), 1.0)
	# полеглі лежать під ногами живих
	for sq in sim.squads:
		for m in sq["men"]:
			if m["down"]:
				_draw_fallen(sq, m)
	# кола вибору й лінії наказів
	for id in selected:
		var sq = sim.squad_by_id(id)
		for m in sim.live_men(sq):
			draw_set_transform(iso(m["pos"]), 0.0, Vector2(1.0, 0.5))
			draw_arc(Vector2.ZERO, 5.5, 0, TAU, 12, Color(1, 0.95, 0.6, 0.9), 1.3, true)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if sq["order"] == "move":
			_dash(iso(sq["center"]), iso(sq["dest"]), Color(1, 0.95, 0.7, 0.75))
		elif sq["order"] == "attack":
			var tg = sim.squad_by_id(int(sq["target"]))
			if tg != null and sim.active(tg):
				_dash(iso(sq["center"]), iso(tg["center"]), Color(0.9, 0.3, 0.2, 0.75))
	for mk in _marks:
		var r: float = 6.0 + float(mk["t"]) * 18.0
		draw_set_transform(iso(mk["pos"]), 0.0, Vector2(1.0, 0.5))
		draw_arc(Vector2.ZERO, r, 0, TAU, 20, Color(mk["col"], 1.0 - mk["t"] / 0.8), 2.0, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# вози й бійці з глибиною: менше x+y — далі від глядача
	var items: Array = []
	for w in _wagons:
		items.append({"d": w["pos"].x + w["pos"].y, "w": w})
	for sq in sim.squads:
		for m in sim.live_men(sq):
			items.append({"d": m["pos"].x + m["pos"].y, "m": m, "sq": sq})
	items.sort_custom(func(a, b): return a["d"] < b["d"])
	for it in items:
		if it.has("w"):
			_draw_wagon(it["w"])
		else:
			_draw_man(it["sq"], it["m"])
	for sq in sim.squads:
		if sim.active(sq):
			_draw_banner(sq)
	# патрони кожного бійця вибраних ватаг — жовті цятки над головою
	for id in selected:
		var sq = sim.squad_by_id(id)
		for m in sim.live_men(sq):
			var a := int(m["ammo"])
			var p := iso(m["pos"]) + Vector2(-(a - 1) * 1.5, -17)
			for j in mini(a, 6):
				draw_circle(p + Vector2(j * 3.0, 0), 1.1, Color("#f2c94c"))
	for s in sim.shots:
		draw_line(iso(s["a"]) + Vector2(3, -7), iso(s["b"]) + Vector2(0, -6), Color(1.0, 0.85, 0.4, 0.85), 1.2)
	for p in _puffs:
		var a := 1.0 - float(p["t"]) / 1.4
		draw_circle(iso(p["pos"]) + Vector2(4, -8 - p["t"] * 10.0), 2.5 + p["t"] * 6.0, Color(0.93, 0.91, 0.87, 0.55 * a))
	if paused and not sim.done:
		draw_string(get_theme_default_font(), Vector2(size.x / 2.0 - 80, 44), "ПАУЗА", HORIZONTAL_ALIGNMENT_CENTER, 160, 30, Color(0.25, 0.15, 0.05, 0.85))


func _dash(a: Vector2, b: Vector2, col: Color) -> void:
	var l := a.distance_to(b)
	if l < 4.0:
		return
	var d := (b - a) / l
	var x := 0.0
	while x < l:
		draw_line(a + d * x, a + d * minf(x + 6.0, l), col, 1.6, true)
		x += 11.0
	draw_circle(b, 3.0, col)


func _draw_wagon(w: Dictionary) -> void:
	var c := iso(w["pos"])
	var tdir := Vector2(-sin(float(w["a"])), cos(float(w["a"])))
	var s := iso(w["pos"] + tdir * 7.0) - c
	draw_colored_polygon(PackedVector2Array([c - s + Vector2(0, -6), c + s + Vector2(0, -6), c + s, c - s]), Color("#7a5530"))
	draw_polyline(PackedVector2Array([c - s + Vector2(0, -6), c + s + Vector2(0, -6), c + s, c - s, c - s + Vector2(0, -6)]), INK, 1.0, true)
	draw_circle(c - s * 0.7 + Vector2(0, 1), 2.2, Color("#3a2614"))
	draw_circle(c + s * 0.7 + Vector2(0, 1), 2.2, Color("#3a2614"))


func _tint(c: Color, m: Dictionary) -> Color:
	return c.lerp(Color.WHITE, 0.6) if float(m["flash"]) > 0.0 else c


func _draw_man(sq: Dictionary, m: Dictionary) -> void:
	var f := iso(m["pos"])
	var ph := float(m["ph"])
	var sw := sin(ph) * 1.6 if m.get("moving", false) else 0.0
	var dir := 1.0 if (iso(m["pos"] + sq["face"]) - f).x >= 0.0 else -1.0
	var mounted: bool = sq["kind"] in ["rider", "nogai"]
	draw_set_transform(f, 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, 6.0 if mounted else 3.6, Color(0.2, 0.13, 0.06, 0.3))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	match sq["kind"]:
		"rider", "nogai":
			var horse := _tint(Color("#8a6a48") if sq["kind"] == "nogai" else Color("#5a3a22"), m)
			var b := f + Vector2(0, -5)
			draw_line(b + Vector2(-3, 1), f + Vector2(-3 + sw, 0), INK, 1.0)
			draw_line(b + Vector2(3, 1), f + Vector2(3 - sw, 0), INK, 1.0)
			draw_set_transform(b, 0.0, Vector2(1.0, 0.55))
			draw_circle(Vector2.ZERO, 5.0, horse)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			draw_line(b + Vector2(4 * dir, -1), b + Vector2(6 * dir, -4), horse, 2.0)
			var coat := _tint(Color("#3f6a4a") if sq["kind"] == "nogai" else Color("#9a2a2a"), m)
			draw_rect(Rect2(b + Vector2(-1.5, -7), Vector2(3, 4)), coat)
			draw_circle(b + Vector2(0, -8.5), 1.6, Color("#d9b08a"))
			draw_colored_polygon(PackedVector2Array([b + Vector2(-1.8, -9), b + Vector2(1.8, -9), b + Vector2(0, -12.5)]), Color("#5a2a1a"))
			draw_line(b + Vector2(1.5 * dir, -6), b + Vector2(1.5 * dir, -6) + Vector2(4 * dir, -3 + sin(ph * 1.6) * 2.0), Color("#dedede"), 1.0)
		"janissary":
			draw_line(f + Vector2(0, -4), f + Vector2(-1 + sw * 0.6, 0), INK, 1.2)
			draw_line(f + Vector2(0, -4), f + Vector2(1 - sw * 0.6, 0), INK, 1.2)
			draw_colored_polygon(PackedVector2Array([f + Vector2(-1.8, -9), f + Vector2(1.8, -9), f + Vector2(2.6, -3), f + Vector2(-2.6, -3)]), _tint(Color("#2f4f8a"), m))
			draw_circle(f + Vector2(0, -10.5), 1.6, Color("#d9b08a"))
			draw_colored_polygon(PackedVector2Array([f + Vector2(-1.6, -11.5), f + Vector2(1.6, -11.5), f + Vector2(-0.5 * dir, -15), f + Vector2(-3 * dir, -12.5)]), Color("#f2eee4"))
			draw_line(f + Vector2(1 * dir, -7), f + Vector2(6 * dir, -8), Color("#3a2a1e"), 1.0)
		_:
			var body: Color = CLOTH[int(sq["id"]) % CLOTH.size()]
			var legs := Color("#3a2a1e")
			if sq["kind"] == "naimyt":
				body = Color("#e9e0c8")
			if int(m["pid"]) >= 0:
				# отаман ватаги: господар у червоному, інші — темніший жупан і сині шаровари
				body = Color("#a8241e") if sq["kind"] == "hero" else body.darkened(0.2)
				legs = Color("#2f3f6e")
			draw_line(f + Vector2(0, -4), f + Vector2(-1 + sw, 0), legs, 1.3)
			draw_line(f + Vector2(0, -4), f + Vector2(1 - sw, 0), legs, 1.3)
			draw_rect(Rect2(f + Vector2(-1.8, -9), Vector2(3.6, 5)), _tint(body, m))
			draw_circle(f + Vector2(0, -10.5), 1.7, Color("#e8c4a0"))
			if sq["kind"] == "naimyt":
				draw_line(f + Vector2(-2.6, -11.8), f + Vector2(2.6, -11.8), Color("#d9b86a"), 1.2)
			else:
				draw_rect(Rect2(f + Vector2(-1.8, -13), Vector2(3.6, 1.8)), Color("#3a2a1e"))
			if int(m["ammo"]) > 0 and float(m["cd"]) > 1.0:
				draw_line(f + Vector2(1 * dir, -7), f + Vector2(6 * dir, -8), Color("#3a2a1e"), 1.0)
			else:
				var a := -0.9 + sin(ph * 1.6) * 0.7
				draw_line(f + Vector2(1.5 * dir, -7), f + Vector2(1.5 * dir, -7) + Vector2(cos(a) * dir, sin(a)) * 4.5, Color("#d0d0d0"), 1.0)


func _draw_fallen(sq: Dictionary, m: Dictionary) -> void:
	var f := iso(m["pos"])
	var col: Color
	match sq["kind"]:
		"rider": col = Color("#7a3a2a")
		"nogai": col = Color("#5a6a4a")
		"janissary": col = Color("#4a5a7a")
		"naimyt": col = Color("#a89c80")
		_: col = Color("#5a4a3a")
	if sq["kind"] in ["rider", "nogai"]:
		draw_set_transform(f + Vector2(-4, 1), 0.0, Vector2(1.0, 0.45))
		draw_circle(Vector2.ZERO, 4.5, Color("#5a4a3a"))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_line(f + Vector2(-3, 0), f + Vector2(3, -1), col, 2.0)
	draw_circle(f + Vector2(4, -1), 1.3, Color("#b89a7a"))


func _draw_banner(sq: Dictionary) -> void:
	# корогва над ватагою: свої — кольорові з ім'ям отамана, ворожі — темні
	var lm: Array = sim.live_men(sq)
	var top := INF
	var c := Vector2.ZERO
	for m in lm:
		var p := iso(m["pos"])
		c += p
		top = minf(top, p.y)
	c /= lm.size()
	var base := Vector2(c.x, top - 16)
	var col := squad_color(sq)
	draw_line(base, base + Vector2(0, -14), INK, 1.2)
	draw_colored_polygon(PackedVector2Array([base + Vector2(0, -14), base + Vector2(10, -11), base + Vector2(0, -8)]), col)
	var am: int = sim.ammo(sq)
	var txt: String = sq["name"] if sq["side"] == 0 else ""
	if float(sq["range"]) > 0.0:
		txt += (" " if txt != "" else "") + "⁍%d" % am
	if txt != "":
		var sel: bool = int(sq["id"]) in selected
		draw_string(get_theme_default_font(), base + Vector2(-60, -17), txt, HORIZONTAL_ALIGNMENT_CENTER, 120, 14,
			Color("#fff4cc") if sel else Color("#3a2914"))
