extends "res://scripts/battle_view_core.gd"
## 2D-поле бою: малювання землі, наказів, бійців і корогв. Камера й керування — у battle_view_core.gd.

# ---------- Малювання ----------

func _draw() -> void:
	if sim == null:
		return
	var fs := clampf(zoom / 2.2, 0.35, 2.4)    # розмір фігурки
	_draw_ground(fs)
	_draw_orders()
	_draw_units(fs)
	_draw_top(fs)


## Земля, пагорби, трава, полеглі.
func _draw_ground(fs: float) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#bda86e"))
	var F: float = sim.FIELD
	draw_colored_polygon(PackedVector2Array([iso(Vector2(0, 0)), iso(Vector2(F, 0)), iso(Vector2(F, F)), iso(Vector2(0, F))]), Color("#c9b57c"))
	_draw_hills()
	for f in sim.forests:
		var pts := PackedVector2Array()
		for i in 24:
			var a := TAU * i / 24.0
			pts.append(iso(Vector2(f["c"]) + Vector2(cos(a), sin(a)) * float(f["r"])))
		draw_colored_polygon(pts, Color(0.3, 0.42, 0.22, 0.75))
	if not sim.river.is_empty():
		draw_line(iso(sim.river["a"]), iso(sim.river["b"]), Color(0.35, 0.5, 0.62, 0.85), float(sim.river["w"]) * 2.0 * zoom)
		for fd in sim.river["fords"]:
			draw_circle(iso(fd), 22.0 * zoom, Color("#c9b57c"))
	var tl := minf(4.0, 2.0 * zoom)
	for t in _tufts:
		var s := iso(t)
		if s.x < -10 or s.y < -10 or s.x > size.x + 10 or s.y > size.y + 10:
			continue
		draw_line(s, s + Vector2(-1, -2) * tl, Color("#8b7a3e"), 1.0)
		draw_line(s, s + Vector2(0.5, -2.5) * tl, Color("#8b7a3e"), 1.0)
		draw_line(s, s + Vector2(1.5, -1.5) * tl, Color("#8b7a3e"), 1.0)
	for sq in sim.squads:
		for m in sq["men"]:
			if m["down"]:
				_draw_fallen(sq, m, fs)


## Зона розстановки (поки бій не почався).
func _draw_zone() -> void:
	if not sim.deploying:
		return
	var cs: Array = sim.zone_corners()
	var pts := PackedVector2Array()
	for i in 4:
		var a: Vector2 = cs[i]
		var b: Vector2 = cs[(i + 1) % 4]
		for k in 16:
			pts.append(iso(a.lerp(b, k / 16.0)))
	pts.append(pts[0])
	draw_polyline(pts, Color(0.45, 0.85, 0.4, 0.9), 2.5, true)


## Дощ: косі струмені поверх усього.
func _draw_weather() -> void:
	if sim.weather != "rain":
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for i in 260:
		var x := fmod(rng.randf() * size.x + _rain_t * 120.0, size.x)
		var y := fmod(rng.randf() * size.y + _rain_t * (520.0 + rng.randf() * 120.0), size.y)
		draw_line(Vector2(x, y), Vector2(x - 4, y + 14), Color(0.8, 0.85, 0.9, 0.35), 1.0)


## Під ногами: контури вибраних, лінії наказів, позначки, рамка вибору, лінія шикування.
func _draw_orders() -> void:
	_draw_zone()
	var all := show_all_orders()
	for sq in sim.our_squads():
		if not sim.active(sq):
			continue
		var sel: bool = int(sq["id"]) in selected
		if not sel and not all:
			continue
		var col := Color(1, 0.95, 0.6, 0.85) if sel else Color(squad_color(sq).lightened(0.35), 0.85)
		_draw_footprint(sq, col)
		if sq["order"] == "move":
			_dash(iso(sq["center"]), iso(sq["dest"]), Color(col, 0.75))
			var d := dest_of(sq)
			_draw_dots(formation_dots(sq, d["center"], d["face"], d["cols"]), Color(col, 0.9), d["center"], d["face"], sq)
		elif sq["order"] == "attack":
			var tg = sim.squad_by_id(int(sq["target"]))
			if tg != null and sim.active(tg):
				_dash(iso(sq["center"]), iso(tg["center"]), Color(0.9, 0.3, 0.2, 0.8))
	# тягнемо праву кнопку: крапки бійців там, де стануть
	if _drag_from != Vector2.INF and _drag_from.distance_to(_drag_to) >= DRAG_MIN and not selected.is_empty():
		for p in plan_line(world(_drag_from), world(_drag_to)):
			var sq = sim.squad_by_id(p["id"])
			_draw_dots(formation_dots(sq, p["center"], p["face"], p["cols"]), Color(1, 0.97, 0.75, 0.95), p["center"], p["face"], sq)
	for mk in _marks:
		var r: float = 6.0 + float(mk["t"]) * 18.0
		var pts := PackedVector2Array()
		for i in 25:
			var a := TAU * i / 24.0
			pts.append(iso(Vector2(mk["pos"]) + Vector2(cos(a), sin(a)) * r))
		draw_polyline(pts, Color(mk["col"], 1.0 - float(mk["t"]) / 0.8), 2.0, true)
	if _box_from != Vector2.INF and _box_from.distance_to(_box_to) >= DRAG_MIN:
		var br := Rect2(_box_from, Vector2.ZERO).expand(_box_to)
		draw_rect(br, Color(1, 0.95, 0.6, 0.12))
		draw_rect(br, Color(1, 0.95, 0.6, 0.9), false, 1.5)


## Бійці з глибиною (у 3D їх малює сцена).
func _draw_units(fs: float) -> void:
	var items: Array = []
	for sq in sim.squads:
		for m in sim.live_men(sq):
			items.append([m["pos"].x + m["pos"].y, m, sq])
	items.sort_custom(func(a, b): return a[0] < b[0])
	for it in items:
		_draw_man(it[2], it[1], fs)


## Над усім: корогви, постріли, дим, пауза.
func _draw_top(fs: float) -> void:
	for sq in sim.squads:
		if sim.active(sq):
			_draw_banner(sq, fs)
	for p in _puffs:
		var a := 1.0 - float(p["t"]) / puff_life(p)
		if p.get("dust", false):
			draw_circle(iso(p["pos"]) + Vector2(0, -2 - p["t"] * 6.0) * fs, (1.5 + p["t"] * 4.0) * fs, Color(0.62, 0.53, 0.38, 0.5 * a))
		else:
			draw_circle(iso(p["pos"]) + Vector2(4, -8 - p["t"] * 6.0) * fs, (2.0 + p["t"] * 4.0) * fs, Color(0.93, 0.91, 0.87, 0.45 * a * a))
	for s in sim.shots:
		var k := shot_k(s)
		var head := shot_at(s, k)
		var tail := shot_at(s, k - 0.18)
		var hp: Vector2 = iso(head[0]) - Vector2(0, float(head[1]) * 5.0) * fs
		var tp: Vector2 = iso(tail[0]) - Vector2(0, float(tail[1]) * 5.0) * fs
		if s.get("big", false):
			draw_circle(hp, 2.5 * fs, Color(0.13, 0.12, 0.11))
		else:
			draw_line(tp, hp, Color(1.0, 0.92, 0.7, 0.9), 1.5)
	_draw_weather()
	if paused and not sim.done:
		draw_string(get_theme_default_font(), Vector2(size.x / 2.0 - 80, 44), "ПАУЗА", HORIZONTAL_ALIGNMENT_CENTER, 160, 30, Color(0.25, 0.15, 0.05, 0.85))


## Пагорби: шари-горизонталі, що світлішають до вершини, з тінню на дальньому схилі.
func _draw_hills() -> void:
	var base := Color("#c9b57c")
	for h in sim.hills:
		var hh: float = h["h"]
		var levels := 6
		for k in range(levels):
			var lvl := hh * (k + 0.5) / levels
			var d := sqrt(log(hh / lvl) / 1.3) * float(h["r"])
			var pts := PackedVector2Array()
			for i in 36:
				var a := TAU * i / 36.0
				pts.append(iso(Vector2(h["c"]) + Vector2(cos(a), sin(a)) * d))
			var col := base.lerp(Color("#e2d39c"), float(k + 1) / levels * 0.8)
			draw_colored_polygon(pts, col)
			pts.append(pts[0])
			draw_polyline(pts, Color(0.45, 0.36, 0.18, 0.22), 1.0, true)
		# тінь на схилі, повернутому від глядача-сонця (праворуч-вниз на екрані)
		var sh := PackedVector2Array()
		var r0: float = float(h["r"]) * 0.9
		for i in 19:
			var a := -PI * 0.15 + PI * 0.9 * i / 18.0
			sh.append(iso(Vector2(h["c"]) + Vector2(cos(a), sin(a)) * r0))
		for i in range(18, -1, -1):
			var a := -PI * 0.15 + PI * 0.9 * i / 18.0
			sh.append(iso(Vector2(h["c"]) + Vector2(cos(a), sin(a)) * r0 * 0.45))
		draw_colored_polygon(sh, Color(0.35, 0.27, 0.12, 0.12))


func _rect_pts(c: Vector2, face: Vector2, hw: float, hd: float) -> PackedVector2Array:
	var r := face.rotated(PI / 2)
	return PackedVector2Array([iso(c + face * hd + r * hw), iso(c + face * hd - r * hw), iso(c - face * hd - r * hw), iso(c - face * hd + r * hw)])


func _draw_footprint(sq: Dictionary, col: Color) -> void:
	var pts := _rect_pts(sq["center"], sq["face"], sim.half_w(sq) + 3.0, sim.half_d(sq) + 3.0)
	draw_colored_polygon(pts, Color(col, 0.12))
	pts.append(pts[0])
	draw_polyline(pts, col, 1.5, true)
	# стрілка — куди дивиться
	var f := iso(sq["center"] + Vector2(sq["face"]) * (sim.half_d(sq) + 6.0))
	var b := iso(sq["center"] + Vector2(sq["face"]) * (sim.half_d(sq) + 1.0))
	draw_line(b, f, col, 2.0, true)


## Крапки бійців на місці, куди ватага стане, і стрілка — куди дивитиметься (як у Total War).
func _draw_dots(pts: PackedVector2Array, col: Color, center: Vector2, face: Vector2, sq: Dictionary) -> void:
	for p in pts:
		var s := iso(p)
		draw_circle(s, 2.6, Color(0, 0, 0, 0.35 * col.a))
		draw_circle(s, 1.8, col)
	var f := face.normalized()
	var hd: float = sim.half_d(sq)
	var front: Vector2 = center + f * (hd + 6.0)
	var tip: Vector2 = center + f * (hd + 13.0)
	draw_line(iso(front), iso(tip), col, 2.0, true)
	draw_line(iso(tip), iso(tip - f * 4.0 + f.rotated(PI / 2) * 3.0), col, 2.0, true)
	draw_line(iso(tip), iso(tip - f * 4.0 - f.rotated(PI / 2) * 3.0), col, 2.0, true)


## Де ватага стане (контур у кінці маршу).
func _draw_ghost(sq: Dictionary) -> void:
	var face: Vector2 = sq["dest_face"] if Vector2(sq["dest_face"]) != Vector2.ZERO else Vector2(sq["face"])
	var pts := _rect_pts(sq["dest"], face, sim.half_w(sq), sim.half_d(sq))
	pts.append(pts[0])
	draw_polyline(pts, Color(1, 0.95, 0.7, 0.5), 1.2, true)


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


func _tint(c: Color, m: Dictionary) -> Color:
	return c.lerp(Color.WHITE, 0.6) if float(m["flash"]) > 0.0 else c


func _draw_man(sq: Dictionary, m: Dictionary, fs: float) -> void:
	var f := iso(m["pos"])
	if f.x < -20 or f.y < -30 or f.x > size.x + 20 or f.y > size.y + 30:
		return
	var ph := float(m["ph"])
	var sw := sin(ph) * 1.6 if m.get("moving", false) else 0.0
	var dir := 1.0 if (iso(m["pos"] + Vector2(sq["face"])) - f).x >= 0.0 else -1.0
	draw_set_transform(f, 0.0, Vector2(fs, fs))
	draw_set_transform(f, 0.0, Vector2(fs, fs * 0.4))
	draw_circle(Vector2.ZERO, 3.4, Color(0.2, 0.13, 0.06, 0.28))
	# присів заряджати після пострілу шеренгою — нижчий силует
	var ky := 0.68 if float(m.get("kneel", 0.0)) > 0.0 and not m.get("moving", false) else 1.0
	draw_set_transform(f, 0.0, Vector2(fs, fs * ky))
	var o := Vector2.ZERO
	if sq["kind"] == "janissary":
		draw_line(o + Vector2(0, -4), o + Vector2(-1 + sw * 0.6, 0), INK, 1.2)
		draw_line(o + Vector2(0, -4), o + Vector2(1 - sw * 0.6, 0), INK, 1.2)
		draw_colored_polygon(PackedVector2Array([o + Vector2(-1.8, -9), o + Vector2(1.8, -9), o + Vector2(2.6, -3), o + Vector2(-2.6, -3)]), _tint(Color("#2f4f8a"), m))
		draw_circle(o + Vector2(0, -10.5), 1.6, Color("#d9b08a"))
		draw_colored_polygon(PackedVector2Array([o + Vector2(-1.6 * dir, -11.5), o + Vector2(1.6 * dir, -11.5), o + Vector2(-0.5 * dir, -15), o + Vector2(-3 * dir, -12.5)]), Color("#f2eee4"))
		if sq["engaged"]:
			var a := -0.9 + sin(ph * 1.3) * 0.7
			draw_line(o + Vector2(1.5 * dir, -7), o + Vector2(1.5 * dir, -7) + Vector2(cos(a) * dir, sin(a)) * 4.5, Color("#d0d0d0"), 1.0)
		else:
			draw_line(o + Vector2(1 * dir, -7), o + Vector2(6 * dir, -8), Color("#3a2a1e"), 1.0)
	else:
		var body: Color = CLOTH[int(sq["id"]) % CLOTH.size()]
		if sq["kind"] == "naimyt":
			body = Color("#e9e0c8")
		elif sq["kind"] == "hero":
			body = Color("#a8241e")
		draw_line(o + Vector2(0, -4), o + Vector2(-1 + sw, 0), Color("#3a2a1e"), 1.3)
		draw_line(o + Vector2(0, -4), o + Vector2(1 - sw, 0), Color("#3a2a1e"), 1.3)
		draw_rect(Rect2(o + Vector2(-1.8, -9), Vector2(3.6, 5)), _tint(body, m))
		draw_circle(o + Vector2(0, -10.5), 1.7, Color("#e8c4a0"))
		if sq["kind"] == "naimyt":
			draw_line(o + Vector2(-2.6, -11.8), o + Vector2(2.6, -11.8), Color("#d9b86a"), 1.2)
		else:
			draw_rect(Rect2(o + Vector2(-1.8, -13), Vector2(3.6, 1.8)), Color("#3a2a1e"))
		if sq["engaged"]:
			var a := -0.9 + sin(ph * 1.6) * 0.7
			draw_line(o + Vector2(1.5 * dir, -7), o + Vector2(1.5 * dir, -7) + Vector2(cos(a) * dir, sin(a)) * 4.5, Color("#d0d0d0"), 1.0)
		elif int(m["ammo"]) > 0:
			draw_line(o + Vector2(1 * dir, -7), o + Vector2(6 * dir, -8), Color("#3a2a1e"), 1.0)
		else:
			draw_line(o + Vector2(1.5 * dir, -6), o + Vector2(4 * dir, -9), Color("#d0d0d0"), 1.0)
	if float(m["flash"]) > 0.0 and int(m["ammo"]) >= 0 and not sq["engaged"]:
		draw_circle(o + Vector2(7 * dir, -8), 1.6, Color(1, 0.85, 0.4, 0.9))
	# патрони — жовті цятки над головою (лише у вибраних ватаг, щоб не рябіло)
	if int(sq["id"]) in selected:
		var am := mini(int(m["ammo"]), 6)
		for j in am:
			draw_circle(o + Vector2((j - (am - 1) / 2.0) * 2.4, -17), 0.9, Color("#f2c94c"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_fallen(sq: Dictionary, m: Dictionary, fs: float) -> void:
	var f := iso(m["pos"])
	if f.x < -20 or f.y < -20 or f.x > size.x + 20 or f.y > size.y + 20:
		return
	var col := Color("#4a5a7a") if sq["kind"] == "janissary" else (Color("#a89c80") if sq["kind"] == "naimyt" else Color("#5a4a3a"))
	draw_set_transform(f, 0.0, Vector2(fs, fs))
	draw_line(Vector2(-3, 0), Vector2(3, -1), col, 2.0)
	draw_circle(Vector2(4, -1), 1.3, Color("#b89a7a"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Де стоїть корогва ватаги на екрані.
func _banner_base(sq: Dictionary, fs: float) -> Vector2:
	var lp := iso(sq["leader"])
	var top := lp.y
	for m in sim.live_men(sq):
		top = minf(top, iso(m["pos"]).y)
	return Vector2(lp.x, top - 14 * fs)


func _draw_banner(sq: Dictionary, fs: float) -> void:
	var base := _banner_base(sq, fs)
	var col := squad_color(sq)
	draw_line(base + Vector2(0, 10 * fs), base + Vector2(0, -14), INK, 1.4)
	draw_colored_polygon(PackedVector2Array([base + Vector2(0, -14), base + Vector2(12, -10.5), base + Vector2(0, -7)]), col)
	# смужка духу
	var mo := clampf(float(sq["morale"]) / 100.0, 0.0, 1.0)
	var bar := Rect2(base + Vector2(-16, -20), Vector2(32, 4))
	draw_rect(bar, Color(0, 0, 0, 0.45))
	draw_rect(Rect2(bar.position, Vector2(32 * mo, 4)), Color("#c0392b").lerp(Color("#5fb84a"), clampf(mo * 1.4, 0.0, 1.0)))
	var am: int = sim.ammo(sq)
	var txt: String = (sq["name"] + " ") if sq["side"] == 0 else ""
	txt += "%d" % sim.live_men(sq).size()
	if am > 0:
		txt += " ⁍%d" % am
	var sel: bool = int(sq["id"]) in selected
	draw_string(get_theme_default_font(), base + Vector2(-60, -24), txt, HORIZONTAL_ALIGNMENT_CENTER, 120, 13,
		Color("#fff4cc") if sel else Color("#2e2112"))
