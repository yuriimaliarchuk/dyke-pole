extends Control
## Хутір згори на сітці клітинок. Тягни пальцем, щоб прокрутити; коліщатко чи щипок наближають.
## Тап по бульбашці збирає добро, тап по будівлі вибирає її. У режимі будівництва тап ставить «привид» будівлі.

signal building_tapped(id: String)
signal cell_tapped(cell: Vector2i)

const INK := Color("#3d2b19")
const HALO := Color(0.96, 0.92, 0.80, 0.95)
const ZOOM_MIN := 0.55
const ZOOM_MAX := 1.4
const DRAG_START := 12.0
const RES_COL := {"fish": Color("#b9c7cc"), "grain": Color("#e8c25a"), "honey": Color("#e09a2a"),
	"wool": Color("#f4efe4"), "powder": Color("#4a4642")}

var selected := ""
var placing := ""                  # тип будівлі, яку зараз розміщуємо
var ghost := Vector2i(-1, -1)      # ліва верхня клітинка «привида»
var sel_cell := Vector2i(-1, -1)   # вибрана порожня клітинка (для характерника)
var _tile_src := {}                # місцевість -> клітинка-зразок на підкладці
var font: Font
var zoom := 1.0
var fill_size := Vector2.ZERO    # увесь екран поля (задає main.gd); clip_size — та частина, що не під спливним вікном
var clip_size := Vector2(720, 1026)  # видима область (задає main.gd)

var _ground: Texture2D
var _icons := {}
var _floaters: Array = []
var _particles: Array = []
var _bounce := {}
var _press := false
var _dragging := false
var _press_gp := Vector2.ZERO
var _last_gp := Vector2.ZERO
var _pan_tween: Tween
var _walkers := {}                 # id людини -> {pos, target, wait, mode, phase, anchor}
var _smoke: Array = []
var _smoke_acc := 0.0
const WALK_SPEED := 46.0
const CLOTH := [Color("#a8241e"), Color("#2f4f86"), Color("#36693f"), Color("#733462")]
const SKIRT := [Color("#b0342a"), Color("#2f6b45"), Color("#34508a"), Color("#7a3a66")]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	size = land_size()
	_ground = load("res://assets/khutir/ground.png")
	for k in ["hata", "komora", "stavok", "pole", "pasika", "koshara", "kuznia", "varta", "kukhnia", "zahotivlia", "lisopylka", "kaplytsia", "ruin", "empty"]:
		_icons[k] = load("res://assets/khutir/b_%s.png" % k)
	if font == null:
		font = get_theme_default_font()
	_find_tile_sources()


## Для змінених клітинок беремо шматок підкладки з клітинки того ж типу, оточеної такими ж.
func _find_tile_sources() -> void:
	for want in ["." , "w", "p", "t"]:
		var best := Vector2i(-1, -1)
		var best_score := -1
		for y in G.GRID.y:
			for x in G.GRID.x:
				var c := Vector2i(x, y)
				if G.khutir.terrain_orig(c) != want:
					continue
				var sc := 0
				for dy in [-1, 0, 1]:
					for dx in [-1, 0, 1]:
						var n := c + Vector2i(dx, dy)
						if G.khutir.in_grid(n) and G.khutir.terrain_orig(n) == want:
							sc += 1
				if sc > best_score:
					best_score = sc
					best = c
		_tile_src[want] = best


func land_size() -> Vector2:
	return Vector2(G.GRID) * float(G.CELL)


# ================= Геометрія =================

func rect_of(b: String) -> Rect2:
	var cl: Array = G.buildings[b]["cell"]
	var sz := G.khutir.size_of(G.khutir.T(b))
	return Rect2(Vector2(int(cl[0]), int(cl[1])) * G.CELL, Vector2(sz) * G.CELL)


func icon_rect(b: String) -> Rect2:
	var r := rect_of(b)
	var side := r.size.x * 1.02
	return Rect2(Vector2(r.position.x + (r.size.x - side) / 2.0, r.end.y + 4 - side), Vector2(side, side))


func bubble_pos(b: String) -> Vector2:
	var ir := icon_rect(b)
	return Vector2(ir.get_center().x, ir.position.y + 6)


func cell_at(local: Vector2) -> Vector2i:
	return Vector2i(int(floor(local.x / G.CELL)), int(floor(local.y / G.CELL)))


# ================= Камера =================

## Найменше наближення, за якого земля заповнює весь екран (без темних смуг по боках).
func min_zoom() -> float:
	var ls := land_size()
	var fs := fill_size if fill_size != Vector2.ZERO else clip_size
	return maxf(ZOOM_MIN, maxf(fs.x / maxf(1.0, ls.x), fs.y / maxf(1.0, ls.y)))


func _clamp_pos() -> void:
	var mz := min_zoom()
	if zoom < mz:
		zoom = mz
		scale = Vector2(zoom, zoom)
	# межі руху — за всім екраном (спливне вікно лише накриває частину, а не обрізає поле)
	var fs := fill_size if fill_size != Vector2.ZERO else clip_size
	var ls := land_size() * zoom
	var lo := fs - ls
	position.x = clampf(position.x, minf(lo.x, 0.0), 0.0) if ls.x >= fs.x else (fs.x - ls.x) / 2.0
	position.y = clampf(position.y, minf(lo.y, 0.0), 0.0) if ls.y >= fs.y else (fs.y - ls.y) / 2.0


func pan(d: Vector2) -> void:
	if _pan_tween:
		_pan_tween.kill()
	position += d
	_clamp_pos()


func zoom_at(factor: float, local: Vector2) -> void:
	var g := position + local * zoom
	zoom = clampf(zoom * factor, min_zoom(), maxf(ZOOM_MAX, min_zoom()))
	scale = Vector2(zoom, zoom)
	position = g - local * zoom
	_clamp_pos()


## Плавно показати точку землі в центрі видимої частини (visible_h — висота над нижньою панеллю).
func center_on(point: Vector2, visible_h: float, animate := true) -> void:
	var saved := position
	position = Vector2(clip_size.x / 2.0, visible_h / 2.0) - point * zoom
	_clamp_pos()
	var target := position
	if not animate:
		return
	position = saved
	if _pan_tween:
		_pan_tween.kill()
	_pan_tween = create_tween()
	_pan_tween.tween_property(self, "position", target, 0.3).set_trans(Tween.TRANS_SINE)


# ================= Ефекти =================

# ================= Життя на хуторі: люди й дим =================

func _home_spot() -> Vector2:
	var h := G.khutir.first_of("hata")
	if h == "":
		return land_size() / 2.0
	var r := rect_of(h)
	return Vector2(randf_range(r.position.x + 12, r.end.x - 12), r.end.y + randf_range(8, 18))


func _work_spot(b: String) -> Vector2:
	var r := rect_of(b)
	return Vector2(randf_range(r.position.x + 12, r.end.x - 12), r.end.y + randf_range(8, 18))


func _wander_spot() -> Vector2:
	var c := _home_spot()
	for i in 12:
		var p := (c + Vector2(randf_range(-170, 170), randf_range(-60, 120))).clamp(Vector2(20, 20), land_size() - Vector2(20, 20))
		if _blocker_at(p) == "" and G.khutir.terrain_at(cell_at(p)) != "w":
			return p
	return c


## Будівля разом з іконкою (дахом) — перешкода для ходи.
func _obstacle(b: String) -> Rect2:
	return rect_of(b).merge(icon_rect(b)).grow(4)


func _blocker_at(p: Vector2) -> String:
	for b in G.buildings:
		if _obstacle(b).has_point(p):
			return b
	return ""


## Маршрут з обходом будівель: якщо пряма лінія перетинає будівлю, йдемо через її нижній кут.
func _plan(from: Vector2, to: Vector2) -> Array:
	var path: Array = [to]
	var skip := {}
	var a := _blocker_at(from)
	var z := _blocker_at(to)
	if a != "": skip[a] = true
	if z != "": skip[z] = true
	var cur := from
	for it in 5:
		var nxt: Vector2 = path[0]
		var hit := ""
		var steps := int(cur.distance_to(nxt) / 6.0)
		for k in range(1, steps):
			var q := cur.lerp(nxt, float(k) / steps)
			var b := _blocker_at(q)
			if b != "" and not skip.has(b):
				hit = b
				break
		if hit == "":
			break
		skip[hit] = true
		var r := _obstacle(hit)
		var c1 := Vector2(r.position.x - 10, r.end.y + 10)
		var c2 := Vector2(r.end.x + 10, r.end.y + 10)
		var c := c1 if cur.distance_to(c1) + c1.distance_to(nxt) < cur.distance_to(c2) + c2.distance_to(nxt) else c2
		path.push_front(c)
	return path


func _go(w: Dictionary, to: Vector2) -> void:
	w["path"] = _plan(w["pos"], to)
	w["target"] = w["path"][0]


func _update_walkers(delta: float) -> void:
	var seen := {}
	for p in G.people:
		if p["away"]:
			continue
		var id: int = int(p["id"])
		seen[id] = true
		var job: String = p["job"]
		var anchor: String = job if job != "" and G.buildings.has(job) and G.buildings[job]["level"] > 0 else ""
		if not _walkers.has(id):
			var hp := _home_spot()
			_walkers[id] = {"pos": hp, "target": hp, "wait": randf_range(0.0, 2.0), "mode": "home", "phase": randf() * TAU, "anchor": anchor}
		var w: Dictionary = _walkers[id]
		if w["anchor"] != anchor:
			w["anchor"] = anchor
			_go(w, _work_spot(anchor) if anchor != "" else _wander_spot())
			w["mode"] = "work" if anchor != "" else "wander"
			w["wait"] = 0.0
		var pos: Vector2 = w["pos"]
		var tgt: Vector2 = w["target"]
		if pos.distance_to(tgt) > 2.0:
			w["pos"] = pos.move_toward(tgt, WALK_SPEED * delta)
			w["phase"] = float(w["phase"]) + delta * 11.0
			continue
		var path: Array = w.get("path", [])
		if path.size() > 1:
			path.pop_front()
			w["target"] = path[0]
			continue
		w["wait"] = float(w["wait"]) - delta
		if float(w["wait"]) > 0.0:
			continue
		if anchor != "":
			if w["mode"] == "home" or randf() < 0.85:
				w["mode"] = "work"
				_go(w, _work_spot(anchor))
				w["wait"] = randf_range(3.0, 9.0)
			else:
				w["mode"] = "home"
				_go(w, _home_spot())
				w["wait"] = randf_range(2.0, 4.0)
		else:
			w["mode"] = "wander"
			_go(w, _wander_spot())
			w["wait"] = randf_range(2.0, 6.0)
	for id in _walkers.keys():
		if not seen.has(id):
			_walkers.erase(id)


func _update_smoke(delta: float) -> void:
	_smoke_acc += delta
	if _smoke_acc > 0.45:
		_smoke_acc = 0.0
		for b in G.buildings:
			var t := G.khutir.T(b)
			if G.buildings[b]["level"] <= 0 or not (t == "hata" or t == "kukhnia"):
				continue
			var ir := icon_rect(b)
			var at := ir.position + (Vector2(0.66, 0.16) if t == "hata" else Vector2(0.51, 0.36)) * ir.size
			_smoke.append({"pos": at + Vector2(randf_range(-3, 3), 0), "t": 0.0, "drift": randf_range(6, 16)})
	for p in _smoke:
		p["t"] += delta
		p["pos"] += Vector2(p["drift"], -22.0) * delta
	_smoke = _smoke.filter(func(p): return p["t"] < 2.6)


## Знаки лиха: вороння над хатою, туман над хутором. Без підписів — гравець сам має помітити.
func _draw_omens() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	if G.lykho.lyho >= G.lykho.LYHO_SIGNS[0]:
		var h := G.khutir.first_of("hata")
		if h != "":
			var c := icon_rect(h).position + Vector2(icon_rect(h).size.x * 0.5, -20)
			for i in 5:
				var a := t * (0.6 + i * 0.07) + i * 1.3
				var p := c + Vector2(cos(a) * (46 + i * 6), sin(a) * (16 + i * 2))
				var fl := sin(t * 7.0 + i) * 3.0
				draw_polyline(PackedVector2Array([p + Vector2(-7, -fl), p, p + Vector2(7, -fl)]), Color(0.08, 0.06, 0.06, 0.85), 2.4, true)
	if G.lykho.lyho >= G.lykho.LYHO_SIGNS[2]:
		var ls := land_size()
		for i in 7:
			var x := fmod(t * (8.0 + i * 2.0) + i * 260.0, ls.x + 400.0) - 200.0
			var y := ls.y * (0.15 + 0.12 * i) + sin(t * 0.3 + i) * 30.0
			draw_set_transform(Vector2(x, y), 0.0, Vector2(1.0, 0.35))
			draw_circle(Vector2.ZERO, 180.0, Color(0.92, 0.92, 0.90, 0.18))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_smoke() -> void:
	for p in _smoke:
		var k: float = p["t"] / 2.6
		draw_circle(p["pos"], 5.0 + 11.0 * k, Color(0.88, 0.86, 0.82, 0.45 * (1.0 - k)))


func _draw_people() -> void:
	var order: Array = _walkers.keys()
	order.sort_custom(func(a, b): return _walkers[a]["pos"].y < _walkers[b]["pos"].y)
	for id in order:
		var p = G.liudy.person_by_id(int(id))
		if p == null:
			continue
		_draw_person(p, _walkers[id])


func _draw_person(p: Dictionary, w: Dictionary) -> void:
	var f: Vector2 = w["pos"]
	var moving: bool = f.distance_to(w["target"]) > 2.0
	var sw := sin(float(w["phase"])) * 3.2 if moving else 0.0
	var bob := absf(sin(float(w["phase"]))) * 1.2 if moving else 0.0
	var kind: String = p["kind"]
	var female: bool = p.get("sex", "m") == "f"
	var vid: int = int(p["id"])
	var skin := Color("#e8c4a0")
	var body := Color("#f1ead8")
	if kind == "hero":
		body = Color("#a8241e")
	elif kind == "kozak":
		body = CLOTH[vid % CLOTH.size()]
	elif kind == "vorozhka":
		body = Color("#2a1f2a")
	# тінь
	draw_set_transform(f, 0.0, Vector2(1.0, 0.35))
	draw_circle(Vector2.ZERO, 7.0, Color(0.2, 0.13, 0.06, 0.28))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var hip := f + Vector2(0, -7 - bob)
	if female or kind == "vorozhka":
		var skirt: Color = SKIRT[vid % SKIRT.size()] if kind != "vorozhka" else body
		draw_colored_polygon(PackedVector2Array([hip + Vector2(-3, -2), hip + Vector2(3, -2), hip + Vector2(6 + sw * 0.3, 7), hip + Vector2(-6 + sw * 0.3, 7)]), skirt)
		draw_polyline(PackedVector2Array([hip + Vector2(-3, -2), hip + Vector2(-6 + sw * 0.3, 7), hip + Vector2(6 + sw * 0.3, 7), hip + Vector2(3, -2)]), INK, 1.2, true)
	else:
		var legs := Color("#3a2a1e") if kind != "hero" else Color("#2f3f6e")
		draw_line(hip, f + Vector2(-2 + sw, 0), legs, 2.4, true)
		draw_line(hip, f + Vector2(2 - sw, 0), legs, 2.4, true)
	var torso := Rect2(hip + Vector2(-3.5, -9), Vector2(7, 9))
	draw_rect(torso, body if not female else Color("#f1ead8"), true)
	draw_rect(torso, INK, false, 1.2)
	if kind == "hero":
		draw_line(hip + Vector2(-3.5, -3), hip + Vector2(3.5, -3), Color("#e0b440"), 1.6)
	var head := hip + Vector2(0, -12.5)
	draw_circle(head, 3.4, skin)
	draw_arc(head, 3.4, 0, TAU, 12, INK, 1.1, true)
	if female and int(p.get("spouse", -1)) >= 0:
		draw_arc(head, 3.6, PI, TAU, 10, SKIRT[(vid + 1) % SKIRT.size()], 2.4, true)
	elif female:
		draw_arc(head, 3.6, PI * 1.1, PI * 1.9, 8, Color("#d0342a"), 1.8, true)
	elif kind == "naimyt":
		draw_line(head + Vector2(-5.5, -2.4), head + Vector2(5.5, -2.4), Color("#d9b86a"), 2.4, true)
		draw_rect(Rect2(head + Vector2(-2.6, -5.4), Vector2(5.2, 3)), Color("#d9b86a"), true)
	elif kind == "kozak" or kind == "hero":
		draw_line(head + Vector2(0, -3.4), head + Vector2(2.6, -5.4), Color("#2a1d12"), 1.6, true)


func _process(delta: float) -> void:
	_update_walkers(delta)
	_update_smoke(delta)
	for f in _floaters:
		f["t"] += delta
	_floaters = _floaters.filter(func(f): return f["t"] < 1.2)
	for p in _particles:
		p["t"] += delta
		p["vel"] += Vector2(0, 900) * delta
		p["pos"] += p["vel"] * delta
	_particles = _particles.filter(func(p): return p["t"] < 0.9)
	for k in _bounce.keys():
		_bounce[k] += delta
		if _bounce[k] > 0.4:
			_bounce.erase(k)
	queue_redraw()


func float_text(b: String, text: String) -> void:
	_floaters.append({"pos": bubble_pos(b) + Vector2(0, -10), "text": text, "t": 0.0})


func collect_fx(b: String, n: int) -> void:
	if n <= 0:
		float_text(b, "Комора повна!")
		Input.vibrate_handheld(120)
		return
	var r: String = G.khutir.B(b)["produces"]
	float_text(b, "+%d %s" % [n, G.RES[r]["name"].to_lower()])
	_bounce[b] = 0.0
	var origin := bubble_pos(b)
	for i in mini(14, 4 + n / 4):
		var a := randf_range(-PI * 0.9, -PI * 0.1)
		_particles.append({"pos": origin, "vel": Vector2(cos(a), sin(a)) * randf_range(220, 420), "col": RES_COL.get(r, Color.WHITE), "t": 0.0})
	Input.vibrate_handheld(35)


# ================= Малювання =================

func _icon_for(b: String) -> Texture2D:
	var bd: Dictionary = G.buildings[b]
	if bd["level"] > 0:
		return _icons[G.khutir.T(b)]
	if bd["build_until"] > 0.0:
		return _icons["empty"]
	return _icons["ruin"]


func _draw() -> void:
	draw_texture_rect(_ground, Rect2(Vector2.ZERO, land_size()), false)
	_draw_terrain_mods()
	if placing != "":
		_draw_grid()
	if sel_cell.x >= 0 and placing == "":
		var sr := Rect2(Vector2(sel_cell) * G.CELL, Vector2(G.CELL, G.CELL))
		draw_rect(sr, Color(1, 0.95, 0.7, 0.25), true)
		draw_rect(sr, Color("#b8862a"), false, 4.0)
	var order: Array = G.buildings.keys()
	order.sort_custom(func(a, c): return rect_of(a).end.y < rect_of(c).end.y)
	# будівлі й люди разом, за глибиною: хто вище на екрані, той позаду
	var items: Array = []
	for b in order:
		items.append([rect_of(b).end.y, b])
	if placing == "":
		for id in _walkers:
			items.append([float(_walkers[id]["pos"].y), id])
	items.sort_custom(func(x, y): return x[0] < y[0])
	for it in items:
		if it[1] is String:
			_draw_building(it[1])
		else:
			var p = G.liudy.person_by_id(int(it[1]))
			if p != null:
				_draw_person(p, _walkers[it[1]])
	_draw_smoke()
	_draw_omens()
	if placing != "" and ghost.x >= 0:
		_draw_ghost()
	for pt in _particles:
		var pa: float = 1.0 - pt["t"] / 0.9
		draw_circle(pt["pos"], 7.0, Color(INK, pa))
		draw_circle(pt["pos"], 5.5, Color(pt["col"], pa))
	for f in _floaters:
		var a: float = 1.0 - f["t"] / 1.2
		_label(f["text"], f["pos"] - Vector2(0, f["t"] * 60.0), 28, Color(0.15, 0.35, 0.12, a))


func _draw_terrain_mods() -> void:
	var k := Vector2(_ground.get_size()) / land_size()
	for key in G.khutir.terrain_mods:
		var parts: PackedStringArray = key.split(",")
		var c := Vector2i(int(parts[0]), int(parts[1]))
		var src: Vector2i = _tile_src.get(G.khutir.terrain_mods[key], Vector2i(-1, -1))
		if src.x < 0:
			continue
		var dst := Rect2(Vector2(c) * G.CELL, Vector2(G.CELL, G.CELL))
		var reg := Rect2(Vector2(src) * G.CELL * k, Vector2(G.CELL, G.CELL) * k)
		draw_texture_rect_region(_ground, dst, reg)
	for cl in G.khutir.clearing:
		var c := Vector2i(int(cl["cell"][0]), int(cl["cell"][1]))
		var r := Rect2(Vector2(c) * G.CELL, Vector2(G.CELL, G.CELL))
		draw_rect(r, Color(0.55, 0.4, 0.2, 0.35), true)
		_label("корчують", r.get_center() + Vector2(0, -6), 17, INK)
		_label(G.fmt_time(float(cl["until"]) - G.clock), r.get_center() + Vector2(0, 16), 17, INK)


func _draw_grid() -> void:
	var c := Color(INK, 0.14)
	var ls := land_size()
	for x in range(0, G.GRID.x + 1):
		draw_line(Vector2(x * G.CELL, 0), Vector2(x * G.CELL, ls.y), c, 1.0)
	for y in range(0, G.GRID.y + 1):
		draw_line(Vector2(0, y * G.CELL), Vector2(ls.x, y * G.CELL), c, 1.0)


func _draw_ghost() -> void:
	var sz := G.khutir.size_of(placing)
	var r := Rect2(Vector2(ghost) * G.CELL, Vector2(sz) * G.CELL)
	var ok := G.khutir.place_reason(placing, ghost) == ""
	var col := Color(0.35, 0.75, 0.3, 0.35) if ok else Color(0.85, 0.25, 0.2, 0.35)
	draw_rect(r, col, true)
	draw_rect(r, Color(col, 0.9), false, 3.0)
	var side := r.size.x * 1.02
	draw_texture_rect(_icons[placing], Rect2(Vector2(r.position.x + (r.size.x - side) / 2.0, r.end.y + 4 - side), Vector2(side, side)), false, Color(1, 1, 1, 0.75))


func _draw_building(b: String) -> void:
	var bd: Dictionary = G.buildings[b]
	var r := rect_of(b)
	var ir := icon_rect(b)
	var t := G.khutir.T(b)
	if b == selected:
		draw_set_transform(Vector2(r.get_center().x, r.end.y - 8), 0.0, Vector2(1.0, 0.4))
		draw_arc(Vector2.ZERO, r.size.x * 0.55, 0, TAU, 64, Color("#b8862a"), 6.0, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var sc := 1.0
	if _bounce.has(b):
		sc = 1.0 + 0.12 * sin(_bounce[b] / 0.4 * PI)
	var isz := ir.size * Vector2(1.0 / sc, sc)
	draw_texture_rect(_icon_for(b), Rect2(Vector2(ir.get_center().x - isz.x / 2.0, ir.end.y - isz.y), isz), false)

	var lvl_txt := "" if bd["level"] == 0 else " · %d" % bd["level"]
	_label(G.BUILD[t]["name"] + lvl_txt, Vector2(r.get_center().x, r.end.y + 24), 21, INK)

	var top := Vector2(ir.get_center().x, ir.position.y + 22)
	if bd["build_until"] > 0.0:
		_badge(top, "Будується: %s" % G.fmt_time(bd["build_until"] - G.clock), Color("#5a4630"), Color("#f3e6c4"))
	elif bd["level"] == 0:
		if G.khutir.needs_reason(G.khutir.T(b)) != "":
			_badge(top, "спершу ставок" if G.khutir.T(b) == "kukhnia" else "поки не можна", Color("#4a3a2a"), Color("#d9c8a8"))
		else:
			_badge(top, "Відбудувати · %d тал." % G.khutir.build_cost(b), Color("#7a4a22"), Color("#fff1d2"))
	elif G.khutir.B(b).has("produces"):
		var ready := int(bd["ready"])
		if ready >= 1:
			var full: bool = bd["ready"] >= G.khutir.ready_cap(b) - 0.01
			_bubble(bubble_pos(b), "%s +%d" % [G.RES[G.khutir.B(b)["produces"]]["name"], ready], full)
		elif G.liudy.workers(b).size() == 0:
			_badge(top, "нікого на роботі", Color("#7a3b2a"), Color("#fff1d2"))
	elif G.khutir.B(b).has("converts"):
		if G.liudy.workers(b).size() == 0:
			_badge(top, "нікого на роботі", Color("#7a3b2a"), Color("#fff1d2"))
		elif t == "kukhnia":
			_badge(top, "варить: %s" % G.kukhnia.RECIPES[G.kukhnia.kitchen_recipe]["name"].to_lower(), Color(0.3, 0.22, 0.12, 0.85), Color("#f3e6c4"))
		elif t == "zahotivlia":
			_badge(top, "не сушить" if G.kukhnia.zahot_mode == "off" else "сушить припаси", Color(0.3, 0.22, 0.12, 0.85), Color("#f3e6c4"))


func _label(text: String, pos: Vector2, fsize: int, col: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
	var p := Vector2(pos.x - w / 2.0, pos.y)
	draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, 8, Color(HALO, col.a * 0.95))
	draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)


func _badge(center: Vector2, text: String, bg: Color, fg: Color) -> void:
	var fs := 19
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 24
	var r := Rect2(center - Vector2(w / 2, 17), Vector2(w, 34))
	draw_style_box(_box(bg), r)
	draw_string(font, Vector2(r.position.x + 12, r.position.y + 24), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, fg)


func _bubble(center: Vector2, text: String, full: bool) -> void:
	var fs := 22
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 30
	var pulse := 1.0 + (0.06 * sin(Time.get_ticks_msec() / 180.0) if full else 0.0)
	var sz := Vector2(w, 42) * pulse
	var r := Rect2(center - sz / 2, sz)
	var bg := Color("#f6e7b8") if not full else Color("#ffd772")
	var sb := _box(bg)
	sb.border_color = INK
	sb.set_border_width_all(2)
	draw_style_box(sb, r)
	draw_colored_polygon(PackedVector2Array([center + Vector2(-9, sz.y / 2 - 1), center + Vector2(9, sz.y / 2 - 1), center + Vector2(0, sz.y / 2 + 12)]), bg)
	draw_string(font, Vector2(r.position.x + 15, r.position.y + 29 * pulse), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, INK)


func _box(bg: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(17)
	return s


# ================= Ввід =================

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_press = true
				_dragging = false
				_press_gp = get_viewport().get_mouse_position()
				_last_gp = _press_gp
			else:
				if _press and not _dragging:
					_tap(event.position)
				_press = false
				_dragging = false
			accept_event()
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_at(1.1, event.position)
			accept_event()
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_at(1.0 / 1.1, event.position)
			accept_event()
	elif event is InputEventMouseMotion and _press:
		var gp := get_viewport().get_mouse_position()
		if not _dragging and gp.distance_to(_press_gp) > DRAG_START:
			_dragging = true
		if _dragging:
			pan(gp - _last_gp)
		_last_gp = gp
		accept_event()
	elif event is InputEventMagnifyGesture:
		zoom_at(event.factor, event.position)
		accept_event()
	elif event is InputEventPanGesture:
		pan(-event.delta * 12.0)
		accept_event()


func _tap(pos: Vector2) -> void:
	if placing != "":
		var sz := G.khutir.size_of(placing)
		var c := cell_at(pos) - Vector2i((sz.x - 1) / 2, (sz.y - 1) / 2)
		ghost = c
		cell_tapped.emit(c)
		return
	for b in G.buildings:
		if G.buildings[b]["ready"] >= 1.0 and bubble_pos(b).distance_to(pos) < 48:
			collect_fx(b, G.khutir.collect(b))   # лише збір: панель знизу не відкриваємо
			return
	var best := ""
	for b in G.buildings:
		if rect_of(b).grow(6).has_point(pos) or icon_rect(b).has_point(pos):
			if best == "" or rect_of(b).end.y > rect_of(best).end.y:
				best = b
	if best == "":
		# Тап по порожній землі: якщо щось було відкрито — закриваємо, інакше вибираємо клітинку
		if selected != "" or sel_cell.x >= 0:
			selected = ""
			sel_cell = Vector2i(-1, -1)
		else:
			sel_cell = cell_at(pos)
		building_tapped.emit("")
		queue_redraw()
		return
	sel_cell = Vector2i(-1, -1)
	selected = best
	building_tapped.emit(best)
