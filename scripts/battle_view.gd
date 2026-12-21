extends Control
## Ізометричне поле бою в дусі Total War.
## Як у Total War: ліва вибирає (клік, Shift — додати, рамка), права наказує (по землі — іти, по ворогу —
## атакувати, подвійний клік — бігом, протягнути — вишикувати лінію). На телефоні все робить тап.
## Камера: колесо / щипок на трекпаді — наближення; середня кнопка, два пальці на трекпаді, WASD чи стрілки — рух.

signal finished
signal selection_changed

const INK := Color("#2a1d12")
const CLOTH := [Color("#3f5f8a"), Color("#6e3b2a"), Color("#4f6b3a"), Color("#7a5a8a"), Color("#8a6a2a"), Color("#2f6a6a")]
const BANNER := [Color("#c0392b"), Color("#2f5fa8"), Color("#d4a017"), Color("#3f8a3a"), Color("#8a3f8a"), Color("#d46a17")]
const DRAG_MIN := 14.0

var sim
var paused := false
var selected: Array = []
var cam := Vector2(450, 450)    # точка поля в центрі екрана
var zoom := 1.0
var _tufts: Array = []
var _stones: Array = []
var _puffs: Array = []
var _marks: Array = []
var _ended := false
var _end_t := 0.0
var _seen_shots := 0
var _seen_hits := 0
var _drag_from := Vector2.INF   # де затиснули кнопку наказу (протягування лінії)
var _drag_to := Vector2.INF
var _box_from := Vector2.INF    # де затиснули кнопку вибору (рамка)
var _box_to := Vector2.INF
var _run_next := false
var _pan_from := Vector2.INF
var _touches := {}
var _seen_cannon := 0
var _rain_t := 0.0
var _mid_shift := false


## Середня кнопка: тут рухає поле (у 3D — обертає камеру).
func _middle_drag(d: Vector2) -> void:
	_pan_screen(d)


func start(b) -> void:
	sim = b
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	_tufts.clear()
	for i in 900:
		_tufts.append(Vector2(rng.randf_range(-100, 1000), rng.randf_range(-100, 1000)))
	_stones.clear()
	for i in 10:
		_stones.append({"pos": Vector2(rng.randf_range(80, 820), rng.randf_range(80, 820)), "r": rng.randf_range(14, 34)})
	_ended = false
	_end_t = 0.0
	_seen_shots = 0
	_seen_hits = 0
	selected = []
	for sq in sim.our_squads():
		selected.append(int(sq["id"]))
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process(true)
	call_deferred("fit_camera")


## Камера так, щоб видно було обидва війська.
func fit_camera() -> void:
	if sim == null or size.x < 10:
		return
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for sq in sim.squads:
		var r := _raw(sq["center"])
		lo = lo.min(r)
		hi = hi.max(r)
	var span := (hi - lo) + Vector2(160, 120)
	zoom = clampf(minf(size.x / span.x, size.y / span.y), 0.8, 4.0)
	var mid := (lo + hi) / 2.0
	# точка поля, сира проекція якої — mid
	cam = Vector2(mid.y + mid.x / 2.0, mid.y - mid.x / 2.0)


# ---------- Ізометрія й камера ----------

func _raw(p: Vector2) -> Vector2:
	return Vector2(p.x - p.y, (p.x + p.y) * 0.5)


const HZ := 0.9     # наскільки висота підіймає точку на екрані


## Точка поля на екрані (з урахуванням висоти пагорбів).
func iso(p: Vector2) -> Vector2:
	return size / 2.0 + (_raw(p) - _raw(cam)) * zoom - Vector2(0, sim.height(p) * HZ * zoom)


func _world_flat(s: Vector2) -> Vector2:
	var r := (s - size / 2.0) / zoom + _raw(cam)
	# r.x = x - y, r.y = (x + y) / 2
	return Vector2(r.y + r.x / 2.0, r.y - r.x / 2.0)


## Точка поля під екранною точкою: кілька уточнень, щоб клік на схилі влучав.
func world(s: Vector2) -> Vector2:
	var w := _world_flat(s)
	for i in 3:
		w = _world_flat(s + Vector2(0, sim.height(w) * HZ * zoom))
	return w


func _zoom_at(screen: Vector2, f: float) -> void:
	var before := world(screen)
	zoom = clampf(zoom * f, 0.6, 6.0)
	var after := world(screen)
	cam += before - after
	_clamp_cam()


func _pan_screen(d: Vector2) -> void:
	var a := world(size / 2.0)
	var b := world(size / 2.0 - d)
	cam += b - a
	_clamp_cam()


func _clamp_cam() -> void:
	cam = cam.clamp(Vector2(0, 0), Vector2(sim.FIELD, sim.FIELD))


func squad_color(sq: Dictionary) -> Color:
	if sq["side"] == 1:
		return Color("#2f4f8a")
	return BANNER[int(sq["id"]) % BANNER.size()]


# ---------- Цикл ----------

func _process(delta: float) -> void:
	if sim == null:
		return
	var kp := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): kp.x += 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): kp.x -= 1
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): kp.y += 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): kp.y -= 1
	if kp != Vector2.ZERO:
		_pan_screen(kp * 500.0 * delta)
	if not sim.done and not paused:
		var left := delta
		while left > 0.0:
			var dt := minf(0.05, left)
			sim.step(dt)
			left -= dt
	var fresh: int = mini(sim.shot_count - _seen_shots, 40)
	if fresh > 0:
		Snd.play("shot")
		for s in sim.shots.slice(maxi(0, sim.shots.size() - fresh)):
			_puffs.append({"pos": s["a"], "t": 0.0, "big": s.get("big", false)})
	_seen_shots = sim.shot_count
	if sim.melee_hits > _seen_hits and randf() < 0.15:
		Snd.play("clash")
	_seen_hits = sim.melee_hits
	for p in _puffs:
		p["t"] += delta
	_puffs = _puffs.filter(func(p): return p["t"] < (3.0 if p.get("big", false) else 1.6))
	if sim.cannon_hits > _seen_cannon:
		Snd.play("cannon")
	_seen_cannon = sim.cannon_hits
	_rain_t += delta
	for m in _marks:
		m["t"] += delta
	_marks = _marks.filter(func(m): return m["t"] < 0.8)
	var n0 := selected.size()
	selected = selected.filter(func(id): return sim.active(sim.squad_by_id(id)))
	if selected.size() != n0:
		selection_changed.emit()
	if sim.done and not _ended:
		_end_t += delta
		if _end_t > 1.8:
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


## Ватага під точкою поля: всередині її строю (з запасом).
func _squad_at(w: Vector2) -> Variant:
	var best = null
	var bd := INF
	for sq in sim.squads:
		if not sim.active(sq):
			continue
		var d: Vector2 = w - sq["center"]
		var fx: float = absf(d.dot(Vector2(sq["face"]))) - sim.half_d(sq)
		var sx: float = absf(d.dot(sim.right_of(sq))) - sim.half_w(sq)
		var out := maxf(fx, sx)
		if out < 8.0 and out < bd:
			bd = out
			best = sq
	return best


func _gui_input(ev: InputEvent) -> void:
	if sim == null:
		return
	if ev is InputEventMouseButton:
		var touch: bool = ev.device == InputEvent.DEVICE_ID_EMULATION
		match ev.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if ev.pressed: _zoom_at(ev.position, 1.12)
			MOUSE_BUTTON_WHEEL_DOWN:
				if ev.pressed: _zoom_at(ev.position, 1.0 / 1.12)
			MOUSE_BUTTON_MIDDLE:
				_pan_from = ev.position if ev.pressed else Vector2.INF
				_mid_shift = ev.shift_pressed
			_:
				if sim.done or _touches.size() >= 2:
					pass
				elif touch and ev.button_index == MOUSE_BUTTON_LEFT:
					# телефон: тап по своїй — вибрати, по ворогу — атакувати, по землі — іти; протягнути — лінія
					if ev.pressed:
						_drag_from = ev.position
						_drag_to = ev.position
					elif _drag_from != Vector2.INF:
						if _drag_from.distance_to(ev.position) >= DRAG_MIN and not selected.is_empty():
							form_line(world(_drag_from), world(ev.position))
						else:
							tap(ev.position)
						_drag_from = Vector2.INF
				elif ev.button_index == MOUSE_BUTTON_LEFT:
					# вибір: клік або рамка
					if ev.pressed:
						_box_from = ev.position
						_box_to = ev.position
					elif _box_from != Vector2.INF:
						if _box_from.distance_to(ev.position) >= DRAG_MIN:
							_box_select(Rect2(_box_from, Vector2.ZERO).expand(ev.position), ev.shift_pressed or ev.ctrl_pressed or ev.meta_pressed)
						else:
							_click_select(ev.position, ev.shift_pressed or ev.ctrl_pressed or ev.meta_pressed)
						_box_from = Vector2.INF
				elif ev.button_index == MOUSE_BUTTON_RIGHT:
					# наказ: клік — іти/атакувати (подвійний — бігом), протягнути — вишикувати лінію
					if ev.pressed:
						_drag_from = ev.position
						_drag_to = ev.position
						_run_next = ev.double_click
					elif _drag_from != Vector2.INF:
						if _drag_from.distance_to(ev.position) >= DRAG_MIN and not selected.is_empty():
							form_line(world(_drag_from), world(ev.position))
						else:
							order_at(ev.position, _run_next)
						_drag_from = Vector2.INF
		accept_event()
	elif ev is InputEventMouseMotion:
		if _pan_from != Vector2.INF:
			_middle_drag(ev.position - _pan_from)
			_pan_from = ev.position
		elif _drag_from != Vector2.INF:
			_drag_to = ev.position
		elif _box_from != Vector2.INF:
			_box_to = ev.position
	elif ev is InputEventMagnifyGesture:
		_zoom_at(ev.position, ev.factor)
	elif ev is InputEventPanGesture:
		_pan_screen(-ev.delta * 12.0)
	elif ev is InputEventScreenTouch:
		if ev.pressed:
			_touches[ev.index] = ev.position
		else:
			_touches.erase(ev.index)
		if _touches.size() >= 2:
			_drag_from = Vector2.INF
	elif ev is InputEventScreenDrag and _touches.size() >= 2:
		var keys := _touches.keys()
		var a: Vector2 = _touches[keys[0]]
		var bb: Vector2 = _touches[keys[1]]
		var old_mid := (a + bb) / 2.0
		var old_d := a.distance_to(bb)
		_touches[ev.index] = ev.position
		a = _touches[keys[0]]
		bb = _touches[keys[1]]
		_pan_screen((a + bb) / 2.0 - old_mid)
		if old_d > 10.0:
			_zoom_at((a + bb) / 2.0, a.distance_to(bb) / old_d)


## Гарячі клавіші: пробіл — пауза, Ctrl/Cmd+A — усі, 1–9 — ватага за номером.
func _input(ev: InputEvent) -> void:
	if sim == null or not is_visible_in_tree() or sim.done:
		return
	if ev is InputEventKey and ev.pressed and not ev.echo:
		if sim.deploying and ev.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			sim.begin()
			get_viewport().set_input_as_handled()
		elif sim.deploying and ev.keycode == KEY_T:
			for id in selected:
				sim.next_type(id)
			get_viewport().set_input_as_handled()
		elif ev.keycode == KEY_SPACE:
			paused = not paused
			get_viewport().set_input_as_handled()
		elif ev.keycode == KEY_A and (ev.ctrl_pressed or ev.meta_pressed):
			select_all()
			get_viewport().set_input_as_handled()
		elif ev.keycode in [KEY_F, KEY_R, KEY_V, KEY_H] and not selected.is_empty():
			var key := "fire_at_will" if ev.keycode == KEY_F else "melee_mode"
			var all_on := selected.all(func(id): return sim.squad_by_id(id)[key])
			for id in selected:
				match ev.keycode:
					KEY_F: sim.set_fire_at_will(id, not all_on)
					KEY_R: sim.set_melee(id, not all_on)
					KEY_V: sim.volley(id)
					KEY_H: sim.order_hold(id)
			get_viewport().set_input_as_handled()
		elif ev.keycode >= KEY_1 and ev.keycode <= KEY_9:
			var ours: Array = sim.our_squads()
			var i: int = ev.keycode - KEY_1
			if i < ours.size() and sim.active(ours[i]):
				if ev.shift_pressed:
					if not int(ours[i]["id"]) in selected:
						selected.append(int(ours[i]["id"]))
						selection_changed.emit()
				else:
					select_only(int(ours[i]["id"]))
			get_viewport().set_input_as_handled()


func _click_select(screen: Vector2, add: bool) -> void:
	var sq = _squad_at(world(screen))
	if sq != null and sq["side"] == 0:
		var id := int(sq["id"])
		if add:
			if id in selected:
				selected.erase(id)
			else:
				selected.append(id)
			selection_changed.emit()
		else:
			select_only(id)
	elif not add:
		selected = []
		selection_changed.emit()


func _box_select(r: Rect2, add: bool) -> void:
	if not add:
		selected = []
	for sq in sim.our_squads():
		if not sim.active(sq):
			continue
		var hit := r.has_point(iso(sq["center"]))
		if not hit:
			for m in sim.live_men(sq):
				if r.has_point(iso(m["pos"])):
					hit = true
					break
		if hit and not int(sq["id"]) in selected:
			selected.append(int(sq["id"]))
	selection_changed.emit()


## Наказ кліком: по ворогу — атакувати, по землі — іти. run — бігом (подвійний клік).
func order_at(screen: Vector2, run := false) -> void:
	if sim.done or selected.is_empty():
		return
	var w := world(screen)
	var sq = _squad_at(w)
	if sq != null and sq["side"] == 1:
		for id in selected:
			sim.order_attack(id, int(sq["id"]))
			sim.squad_by_id(id)["run"] = run
		_marks.append({"pos": sq["center"], "t": 0.0, "col": Color("#e04a2a")})
	else:
		_move_group(w)
		for id in selected:
			sim.squad_by_id(id)["run"] = run


## Клік лівою або тап.
func tap(screen: Vector2) -> void:
	if sim.done:
		return
	var w := world(screen)
	var sq = _squad_at(w)
	if sq != null and sq["side"] == 0:
		select_only(int(sq["id"]))
	elif sq != null and sq["side"] == 1:
		for id in selected:
			sim.order_attack(id, int(sq["id"]))
		_marks.append({"pos": sq["center"], "t": 0.0, "col": Color("#e04a2a")})
	elif not selected.is_empty():
		_move_group(w)


## Кілька ватаг стають рядком довкола точки w, зберігаючи свій порядок.
func _move_group(w: Vector2) -> void:
	var n := selected.size()
	var mid := Vector2.ZERO
	for id in selected:
		mid += sim.squad_by_id(id)["center"]
	mid /= n
	var dir := (w - mid).normalized() if w.distance_to(mid) > 1.0 else Vector2(1, -1).normalized()
	var right := dir.rotated(PI / 2)
	var ids := _sorted_along(right)
	var off := 0.0
	var widths: Array = []
	for id in ids:
		widths.append(sim.half_w(sim.squad_by_id(id)) * 2.0 + 14.0)
	var total := 0.0
	for wd in widths:
		total += wd
	off = -total / 2.0
	for i in ids.size():
		var c: Vector2 = w + right * (off + float(widths[i]) / 2.0)
		sim.order_move(ids[i], c)
		sim.squad_by_id(ids[i])["dest_face"] = dir
		off += float(widths[i])
	_marks.append({"pos": w, "t": 0.0, "col": Color("#f2e6b0")})


## Вибрані ватаги впорядковані вздовж напряму (щоб не перехрещувались).
func _sorted_along(axis: Vector2) -> Array:
	var ids := selected.duplicate()
	ids.sort_custom(func(a, b): return Vector2(sim.squad_by_id(a)["center"]).dot(axis) < Vector2(sim.squad_by_id(b)["center"]).dot(axis))
	return ids


## Протягнули лінію від a до b: вибрані ватаги стають на неї, ширина — за довжиною, обличчям до ворога.
func form_line(a: Vector2, b: Vector2) -> void:
	var line := b - a
	var L := line.length()
	if L < 4.0:
		return
	var along := line / L
	var face := along.rotated(-PI / 2)
	var foe: Vector2 = sim.enemy_centroid(0)
	if face.dot(foe - (a + b) / 2.0) < 0.0:
		face = -face
	var ids := _sorted_along(along)
	var men := 0
	for id in ids:
		men += sim.live_men(sim.squad_by_id(id)).size()
	var gap := 8.0
	var usable := maxf(L - gap * (ids.size() - 1), ids.size() * 3 * sim.SP)
	var pos := 0.0
	for id in ids:
		var sq = sim.squad_by_id(id)
		var share: float = usable * sim.live_men(sq).size() / float(maxi(1, men))
		var cols := maxi(3, int(round(share / sim.SP)))
		var c: Vector2 = a + along * (pos + share / 2.0)
		sim.order_form(id, c, face, cols)
		pos += share + gap
	_marks.append({"pos": (a + b) / 2.0, "t": 0.0, "col": Color("#f2e6b0")})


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
	for id in selected:
		var sq = sim.squad_by_id(id)
		_draw_footprint(sq, Color(1, 0.95, 0.6, 0.85))
		if sq["order"] == "move":
			_dash(iso(sq["center"]), iso(sq["dest"]), Color(1, 0.95, 0.7, 0.8))
			_draw_ghost(sq)
		elif sq["order"] == "attack":
			var tg = sim.squad_by_id(int(sq["target"]))
			if tg != null and sim.active(tg):
				_dash(iso(sq["center"]), iso(tg["center"]), Color(0.9, 0.3, 0.2, 0.8))
	for mk in _marks:
		var r: float = 6.0 + float(mk["t"]) * 18.0
		var pts := PackedVector2Array()
		for i in 25:
			var a := TAU * i / 24.0
			pts.append(iso(Vector2(mk["pos"]) + Vector2(cos(a), sin(a)) * r))
		draw_polyline(pts, Color(mk["col"], 1.0 - float(mk["t"]) / 0.8), 2.0, true)
	if _drag_from != Vector2.INF and _drag_from.distance_to(_drag_to) >= DRAG_MIN and not selected.is_empty():
		draw_line(_drag_from, _drag_to, Color(1, 0.95, 0.6, 0.9), 3.0, true)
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
	for s in sim.shots:
		draw_line(iso(s["a"]) + Vector2(3, -7) * fs, iso(s["b"]) + Vector2(0, -6) * fs, Color(1.0, 0.85, 0.4, 0.8), 1.0)
	for p in _puffs:
		var a := 1.0 - float(p["t"]) / 1.6
		draw_circle(iso(p["pos"]) + Vector2(4, -8 - p["t"] * 8.0) * fs, (2.0 + p["t"] * 5.0) * fs, Color(0.93, 0.91, 0.87, 0.5 * a))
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
	draw_set_transform(f, 0.0, Vector2(fs, fs))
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
