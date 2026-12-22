extends Control
## Основа поля бою: камера й ізометрія, цикл, керування мишею, дотиком і клавішами.
## Малювання — у battle_view.gd (2D) і battle_view_3d.gd (3D), що успадковують цей файл.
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
	if not Input.is_key_pressed(KEY_CTRL) and not Input.is_key_pressed(KEY_META):
		if Input.is_key_pressed(KEY_Z):
			_zoom_at(size / 2.0, 1.0 + 1.6 * delta)
		if Input.is_key_pressed(KEY_X):
			_zoom_at(size / 2.0, 1.0 / (1.0 + 1.6 * delta))
		if Input.is_key_pressed(KEY_C):
			_tilt(-1.0 * delta)
		if Input.is_key_pressed(KEY_V) and not Input.is_key_pressed(KEY_SHIFT):
			_tilt(1.0 * delta)
	if not sim.done and not paused:
		var left := delta * time_scale
		while left > 0.0:
			var dt := minf(0.05, left)
			sim.step(dt)
			left -= dt
	var fresh: int = mini(sim.shot_count - _seen_shots, 40)
	if fresh > 0:
		Snd.play("shot")
		for s in sim.shots.slice(maxi(0, sim.shots.size() - fresh)):
			_puffs.append({"pos": s["a"], "t": 0.0, "big": s.get("big", false), "drift": Vector2(randf_range(-1, 1), randf_range(-1, 1))})
	_seen_shots = sim.shot_count
	# куля чи ядро долетіли: пил із землі там, де впали
	for s in sim.shots:
		if not s.has("_landed") and float(s["t"]) <= delta * 1.5:
			s["_landed"] = true
			if s.get("big", false) or s.get("miss", false):
				_puffs.append({"pos": s["b"], "t": 0.0, "big": s.get("big", false), "dust": true, "drift": Vector2.ZERO})
	if sim.melee_hits > _seen_hits and randf() < 0.15:
		Snd.play("clash")
	_seen_hits = sim.melee_hits
	for p in _puffs:
		p["t"] += delta
	_puffs = _puffs.filter(func(p): return p["t"] < puff_life(p))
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


## Гарячі клавіші, як у Total War (Shogun 2 і новіші):
## R — біг, F — рукопашна, Shift+2 — стрільба за готовністю, Backspace — стояти, Shift+V — залп,
## P — пауза, Ctrl+T — швидкість гри, затиснутий пробіл — накази всіх ватаг, Ctrl/Cmd+A — усі, 1–9 — ватага за номером.
## Камера: WASD — рух, Q/E — оберт, Z/X — ближче/далі, C/V — нахил (3D).
func _input(ev: InputEvent) -> void:
	if sim == null or not is_visible_in_tree() or sim.done:
		return
	if ev is InputEventKey and ev.pressed and not ev.echo:
		if sim.deploying and ev.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			sim.begin()
			get_viewport().set_input_as_handled()
		elif sim.deploying and ev.keycode == KEY_T:
			for id in selected:
				sim.next_type(id)
			get_viewport().set_input_as_handled()
		elif ev.keycode in [KEY_P, KEY_PAUSE]:
			paused = not paused
			get_viewport().set_input_as_handled()
		elif ev.keycode == KEY_T and (ev.ctrl_pressed or ev.meta_pressed):
			cycle_speed()
			get_viewport().set_input_as_handled()
		elif ev.keycode == KEY_SPACE:
			get_viewport().set_input_as_handled()   # затиснутий пробіл показує накази (див. show_all_orders)
		elif ev.keycode == KEY_A and (ev.ctrl_pressed or ev.meta_pressed):
			select_all()
			get_viewport().set_input_as_handled()
		elif not selected.is_empty() and _unit_key(ev):
			get_viewport().set_input_as_handled()
		elif ev.keycode >= KEY_1 and ev.keycode <= KEY_9 and not ev.shift_pressed:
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
		var melee := Input.is_key_pressed(KEY_ALT)   # Alt + права кнопка по ворогу — у шаблі, як у Total War
		for id in selected:
			if melee:
				sim.set_melee(id, true)
			sim.order_attack(id, int(sq["id"]))
			sim.squad_by_id(id)["run"] = run or bool(sim.squad_by_id(id).get("run_mode", false))
		_marks.append({"pos": sq["center"], "t": 0.0, "col": Color("#e04a2a")})
	else:
		_move_group(w)
		for id in selected:
			sim.squad_by_id(id)["run"] = run or bool(sim.squad_by_id(id).get("run_mode", false))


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
	var plan := plan_line(a, b)
	for p in plan:
		sim.order_form(p["id"], p["center"], p["face"], p["cols"])
	if not plan.is_empty():
		_marks.append({"pos": (a + b) / 2.0, "t": 0.0, "col": Color("#f2e6b0")})


## Де стане кожна вибрана ватага, якщо протягнути лінію від a до b: [{id, center, face, cols}].
## Те саме бачить гравець, поки тягне (крапки бійців), і те саме отримує ватага як наказ.
func plan_line(a: Vector2, b: Vector2) -> Array:
	var out: Array = []
	var line := b - a
	var L := line.length()
	if L < 4.0 or selected.is_empty():
		return out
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
		var cols := clampi(int(round(share / float(sq["sp"]))), 3, maxi(3, sim.live_men(sq).size()))
		out.append({"id": id, "center": a + along * (pos + share / 2.0), "face": face, "cols": cols})
		pos += share + gap
	return out


## Крапки бійців ватаги, якщо вона стане в center обличчям у face шириною cols (точки поля).
func formation_dots(sq: Dictionary, center: Vector2, face: Vector2, cols: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n: int = sim.live_men(sq).size()
	if n == 0:
		return pts
	var ce := clampi(cols, 1, n)
	var rk := int(ceil(float(n) / ce))
	var sp := float(sq["sp"])
	var f := face.normalized()
	var right := f.rotated(PI / 2)
	for i in n:
		var r := i / ce
		var c := i % ce
		var row_n := mini(ce, n - r * ce)
		pts.append(center + right * (c - (row_n - 1) / 2.0) * sp + f * ((rk - 1) / 2.0 - r) * sp)
	return pts


## Куди йде ватага зараз (для крапок): ціль маршу, обличчя й ширина.
func dest_of(sq: Dictionary) -> Dictionary:
	var face: Vector2 = sq["dest_face"] if Vector2(sq["dest_face"]) != Vector2.ZERO else Vector2(sq["face"])
	return {"center": sq["dest"], "face": face, "cols": int(sq["cols"])}


## Пробіл затиснуто: як у Total War — підсвічені всі наші ватаги й місця, куди вони йдуть.
func show_all_orders() -> bool:
	return Input.is_key_pressed(KEY_SPACE) and is_visible_in_tree() and not sim.done


## Скільки живе хмарка: дим пострілу тримається довго, як у Empire; пил від кулі — мить.
func puff_life(p: Dictionary) -> float:
	if p.get("dust", false):
		return 1.4 if p.get("big", false) else 0.5
	return 4.5 if p.get("big", false) else 2.8


## Де летить куля чи ядро зараз: точка на полі (2D) і висота над землею.
## Куля летить майже прямо, ядро — дугою; k — частка шляху (0 — постріл, 1 — влучання).
func shot_at(s: Dictionary, k: float) -> Array:
	k = clampf(k, 0.0, 1.0)
	var p: Vector2 = Vector2(s["a"]).lerp(Vector2(s["b"]), k)
	var big: bool = s.get("big", false)
	var dist: float = Vector2(s["a"]).distance_to(Vector2(s["b"]))
	var arc := (dist * 0.04 if big else dist * 0.004) * 4.0 * k * (1.0 - k)
	var h := lerpf(1.0 if big else 1.4, 0.4 if big else 1.1, k) + arc
	return [p, h]


func shot_k(s: Dictionary) -> float:
	var d := maxf(0.001, float(s.get("d", 0.2)))
	return 1.0 - float(s["t"]) / d


## Накази вибраним ватагам з клавіатури. Повертає true, якщо клавіша — наказ.
func _unit_key(ev: InputEventKey) -> bool:
	var toggle := func(field: String, setter: Callable) -> void:
		var all_on := selected.all(func(id): return bool(sim.squad_by_id(id).get(field, false)))
		for id in selected:
			setter.call(id, not all_on)
	match ev.keycode:
		KEY_R:
			toggle.call("run_mode", sim.set_run_mode)
		KEY_F:
			toggle.call("melee_mode", sim.set_melee)
		KEY_2:
			if not ev.shift_pressed:
				return false
			toggle.call("fire_at_will", sim.set_fire_at_will)
		KEY_V:
			if not ev.shift_pressed:
				return false
			for id in selected:
				sim.volley(id)
		KEY_BACKSPACE:
			for id in selected:
				sim.order_hold(id)
		_:
			return false
	return true


## Швидкість гри: ×1 → ×2 → ×3 → ×1 (Ctrl+T, як у Total War).
var time_scale := 1.0


func cycle_speed() -> void:
	time_scale = 2.0 if time_scale == 1.0 else (3.0 if time_scale == 2.0 else 1.0)


## Нахил камери (C/V). У 2D нахилу нема.
func _tilt(_d: float) -> void:
	pass
