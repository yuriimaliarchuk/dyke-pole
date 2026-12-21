extends Control
## Мапа Запоріжжя й Криму. Тягни, щоб прокрутити; коліщатко чи щипок наближають.
## Живі місця (ярмарок, Січ, шляхи, митниці) працюють; бліді з позначкою «на паузі» — заглушки повної мапи.

signal place_tapped(id: String)

const INK := Color("#3d2b19")
const HALO := Color(0.96, 0.92, 0.80, 0.95)
const ROUTE_COL := {"solonyi": Color("#8a4b1f"), "kuchmanskyi": Color("#2f5a6e"), "chornyi": Color("#3a2a20"), "war": Color("#8a2f1f")}
const MS := 2.0                      # логічна одиниця мапи → пікселі (піксель у піксель з map_bg.png)
const ZOOM_MIN := 0.45
const ZOOM_MAX := 1.4
const DRAG_START := 12.0

var font: Font
var selected := ""
var zoom := 1.0
var fill_size := Vector2.ZERO    # увесь екран поля (задає main.gd); clip_size — та частина, що не під спливним вікном
var clip_size := Vector2(720, 1004)
var data: Dictionary = {}

var _bg: Texture2D
var _icons := {}
var _press := false
var _dragging := false
var _press_gp := Vector2.ZERO
var _last_gp := Vector2.ZERO
var _pan_tween: Tween
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	data = G.MAP
	size = land_size()
	_bg = load("res://assets/map/map_bg.png")
	for k in ["city", "fortress", "sich"]:
		_icons[k] = load("res://assets/map/icon_%s.png" % k)
	_icons["khutir"] = load("res://assets/khutir/b_hata.png")
	if font == null:
		font = get_theme_default_font()


func land_size() -> Vector2:
	return Vector2(900, 680) * MS


func P(a) -> Vector2:
	return Vector2(float(a[0]), float(a[1])) * MS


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


func place_pos(id: String) -> Vector2:
	if data["places"].has(id):
		return P(data["places"][id]["pos"])
	return P(data["paused"][id]["pos"])


# ================= Малювання =================

func _process(delta: float) -> void:
	_t += delta
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	draw_texture_rect(_bg, Rect2(Vector2.ZERO, land_size()), false)
	_draw_samara()
	_draw_paused_regions()
	for r in data["routes"]:
		_draw_route(r)
	for name in data["customs"]:
		_draw_customs(P(data["customs"][name]))
	_draw_paused_points()
	for id in data["places"]:
		_draw_place(id)
	_draw_ambient()
	for e in G.pokhody.expeditions:
		_draw_expedition(e)


func _draw_samara() -> void:
	var pts := PackedVector2Array()
	for a in data["samara"]:
		pts.append(P(a))
	draw_polyline(pts, Color("#3f6576"), 4.0, true)
	_label("Самара", P([772, 236]), 18, Color(0.25, 0.38, 0.45, 0.85), true)


func _draw_paused_regions() -> void:
	for id in data["paused"]:
		var p: Dictionary = data["paused"][id]
		if p["kind"] != "palanka":
			continue
		var c := P(p["pos"])
		var r := Vector2(float(p["r"][0]), float(p["r"][1])) * MS
		var pts := PackedVector2Array()
		for i in 49:
			var a := TAU * i / 48.0
			pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
		var col := Color(INK, 0.35 if id != selected else 0.8)
		for i in range(0, 48, 2):
			draw_line(pts[i], pts[i + 1], col, 2.0, true)
		_label(p["name"], c + Vector2(0, -6), 20, Color(INK, 0.5), true)
		_label("на паузі", c + Vector2(0, 18), 16, Color(0.45, 0.32, 0.2, 0.6), true)


func _draw_route(rid: String) -> void:
	var pts: Array = data["routes"][rid]
	var col: Color = ROUTE_COL.get(rid, INK)
	var locked: bool = rid != "war" and G.pokhody.route_reason(rid) != ""
	if locked:
		col = Color(col, 0.35)
	var dash := 14.0
	for i in pts.size() - 1:
		var a := P(pts[i])
		var b := P(pts[i + 1])
		var n := int(a.distance_to(b) / dash)
		for k in range(0, n, 2):
			draw_line(a.lerp(b, float(k) / n), a.lerp(b, float(k + 1) / n), col, 4.0 if rid != "war" else 3.0, true)
	if rid != "war":
		var mid: Vector2 = P(data["route_labels"][rid]) if data.has("route_labels") and data["route_labels"].has(rid) else P(pts[pts.size() / 2]).lerp(P(pts[pts.size() / 2 - 1]), 0.5)
		var rn: String = G.ROUTES[rid]["name"]
		_label(rn + (" (закрито)" if locked else ""), mid + Vector2(0, -14), 19, Color(col, 1.0 if not locked else 0.6), true)


func _draw_customs(c: Vector2) -> void:
	draw_rect(Rect2(c + Vector2(-22, -30), Vector2(44, 8)), Color("#c9a23a"), true)
	draw_rect(Rect2(c + Vector2(-22, -30), Vector2(44, 8)), INK, false, 2.0)
	for k in 3:
		draw_rect(Rect2(c + Vector2(-20 + k * 16, -30), Vector2(8, 8)), Color("#8a2f1f"), true)


func _draw_place(id: String) -> void:
	var p: Dictionary = data["places"][id]
	var c := P(p["pos"])
	var ic: String = p["icon"]
	if id == selected:
		draw_circle(c, 46, Color(1, 0.85, 0.4, 0.35))
		draw_arc(c, 46, 0, TAU, 48, Color("#b8862a"), 4.0, true)
	if ic == "witch":
		draw_circle(c, 20, Color("#3d2b19"))
		draw_circle(c + Vector2(6, -4), 15, Color("#e9dcc0"))
	elif _icons.has(ic):
		var s := 72.0 if ic != "khutir" else 84.0
		draw_texture_rect(_icons[ic], Rect2(c - Vector2(s / 2, s * 0.62), Vector2(s, s)), false)
	_label(p["name"], c + Vector2(0, 46), 21, INK, false)


func _draw_paused_points() -> void:
	for id in data["paused"]:
		var p: Dictionary = data["paused"][id]
		if p["kind"] == "palanka":
			continue
		var c := P(p["pos"])
		var col := Color(INK, 0.45)
		if p["kind"] == "evil":
			col = Color("#5a0f0a")
			draw_circle(c, 30, Color(0.25, 0.03, 0.02, 0.18 + 0.06 * sin(_t * 1.5)))
		if p["kind"] == "khutir":
			draw_texture_rect(_icons["khutir"], Rect2(c - Vector2(30, 40), Vector2(60, 60)), false, Color(1, 1, 1, 0.35))
		else:
			draw_arc(c, 14, 0, TAU, 32, col, 3.0, true)
		if id == selected:
			draw_arc(c, 40, 0, TAU, 48, Color("#b8862a"), 3.0, true)
		_label(p["name"], c + Vector2(0, 40), 20 if p["kind"] != "evil" else 24, Color(col, 0.85), true)
		_label("на паузі", c + Vector2(0, 62), 15, Color(0.45, 0.32, 0.2, 0.6), true)


## Валка чи загін на шляху: туди першу половину часу, назад — другу.
func expedition_pos(e: Dictionary) -> Vector2:
	var rid: String = e.get("route", "solonyi") if e["kind"] == "trade" else "war"
	var dur := maxf(1.0, float(e["end"]) - float(e["start"]))
	var p := clampf((G.clock - float(e["start"])) / dur, 0.0, 1.0)
	var f := p * 2.0 if p < 0.5 else (1.0 - p) * 2.0
	return along(data["routes"][rid], f)


func along(pts: Array, f: float) -> Vector2:
	var total := 0.0
	for i in pts.size() - 1:
		total += P(pts[i]).distance_to(P(pts[i + 1]))
	var want := total * f
	for i in pts.size() - 1:
		var seg := P(pts[i]).distance_to(P(pts[i + 1]))
		if want <= seg or i == pts.size() - 2:
			return P(pts[i]).lerp(P(pts[i + 1]), clampf(want / maxf(seg, 0.001), 0.0, 1.0))
		want -= seg
	return P(pts[0])


# ================= Життя на мапі =================

## Точка на шляху, що ходить туди й назад за period секунд.
func _shuttle(pts: Array, period: float, offset: float) -> Array:
	var u := fmod(_t / period + offset, 1.0)
	var f := u * 2.0 if u < 0.5 else (1.0 - u) * 2.0
	var a := along(pts, f)
	var b := along(pts, clampf(f + (0.01 if u < 0.5 else -0.01), 0.0, 1.0))
	return [a, signf(b.x - a.x) if absf(b.x - a.x) > 0.01 else 1.0]


func _draw_ambient() -> void:
	# чужі чумацькі вози на шляхах
	var k := 0
	for rid in ["solonyi", "kuchmanskyi", "chornyi"]:
		var sh := _shuttle(data["routes"][rid], 150.0 + k * 40.0, 0.31 * k + 0.17)
		_draw_cart(sh[0], sh[1], 0.55, 0.9)
		k += 1
	# козацькі чайки на Дніпрі
	for i in 2:
		var sh := _shuttle(data["dnipro"], 70.0 + i * 25.0, 0.5 * i)
		_draw_boat(sh[0], sh[1], 0.75, 0.8)
	# кораблі в морі
	for i in 2:
		var x := 300.0 + 220.0 * sin(_t / (60.0 + i * 17.0) + i * 2.0)
		var dx := cos(_t / (60.0 + i * 17.0) + i * 2.0)
		_draw_boat(P([x, 640 + i * 16]), signf(dx), 0.7, 1.4)
	# татарський роз'їзд у степу біля Перекопу
	var a := _t * 0.25
	var rc := P([700, 500]) + Vector2(cos(a) * 70.0, sin(a) * 22.0)
	_draw_riders(rc, -signf(sin(a)), 3, Color("#5a3a20"), 0.55)
	# птахи над степом
	for i in 4:
		var bx := fmod(_t * (14.0 + i * 3.0) + i * 230.0, 1900.0) - 50.0
		var by := 300.0 + i * 140.0 + sin(_t * 0.7 + i) * 20.0
		_draw_bird(Vector2(bx, by), i)


func _draw_cart(c: Vector2, dir: float, alpha: float, sc: float) -> void:
	var bob := sin(_t * 6.0 + c.x) * 0.8
	draw_set_transform(c + Vector2(0, bob), 0.0, Vector2(dir * sc, sc))
	var ink := Color(INK, alpha)
	# віл попереду
	draw_set_transform(c + Vector2(0, bob), 0.0, Vector2(dir * sc, sc * 0.7))
	draw_circle(Vector2(16, -6), 7.0, Color(0.55, 0.45, 0.35, alpha))
	draw_set_transform(c + Vector2(0, bob), 0.0, Vector2(dir * sc, sc))
	draw_circle(Vector2(24, -8), 3.4, Color(0.50, 0.40, 0.30, alpha))
	draw_line(Vector2(24, -11), Vector2(28, -14), ink, 1.4)
	draw_line(Vector2(12, -2), Vector2(12, 2), ink, 1.6)
	draw_line(Vector2(20, -2), Vector2(20, 2), ink, 1.6)
	# віз із поклажею
	draw_rect(Rect2(Vector2(-14, -12), Vector2(20, 9)), Color(0.62, 0.45, 0.28, alpha), true)
	draw_rect(Rect2(Vector2(-14, -12), Vector2(20, 9)), ink, false, 1.4)
	draw_circle(Vector2(-4, -15), 6.0, Color(0.90, 0.86, 0.74, alpha))
	draw_line(Vector2(6, -6), Vector2(12, -6), ink, 1.4)
	for wx in [-10.0, 2.0]:
		draw_circle(Vector2(wx, -2), 4.2, Color(0.35, 0.25, 0.15, alpha))
		draw_arc(Vector2(wx, -2), 4.2, 0, TAU, 12, ink, 1.2, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_boat(c: Vector2, dir: float, alpha: float, sc: float) -> void:
	var bob := sin(_t * 2.0 + c.x * 0.01) * 1.5
	draw_set_transform(c + Vector2(0, bob), 0.0, Vector2(dir * sc, sc))
	var hull := PackedVector2Array([Vector2(-14, -3), Vector2(14, -3), Vector2(10, 3), Vector2(-10, 3)])
	draw_colored_polygon(hull, Color(0.45, 0.30, 0.18, alpha))
	draw_line(Vector2(0, -3), Vector2(0, -20), Color(INK, alpha), 1.4)
	draw_colored_polygon(PackedVector2Array([Vector2(1, -19), Vector2(12, -6), Vector2(1, -6)]), Color(0.95, 0.92, 0.84, alpha))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_riders(c: Vector2, dir: float, n: int, col: Color, alpha: float) -> void:
	for i in n:
		var o := Vector2(-i * 16.0 * dir, sin(_t * 9.0 + i) * 1.5)
		var p := c + o
		draw_set_transform(p, 0.0, Vector2(dir, 1.0) * 0.5)
		draw_circle(Vector2.ZERO, 7.0, Color(col, alpha))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		draw_circle(p + Vector2(4 * dir, -4), 2.4, Color(col.darkened(0.2), alpha))
		draw_circle(p + Vector2(0, -9), 2.6, Color(INK, alpha))
		draw_line(p + Vector2(0, -9), p + Vector2(8 * dir, -20), Color(INK, alpha * 0.9), 1.2)


func _draw_bird(c: Vector2, i: int) -> void:
	var fl := sin(_t * 6.0 + i) * 3.0
	var col := Color(INK, 0.5)
	for j in 3:
		var p := c + Vector2(j * 14.0 - (j % 2) * 4.0, j * 6.0)
		draw_polyline(PackedVector2Array([p + Vector2(-6, -fl), p, p + Vector2(6, -fl)]), col, 1.6, true)


func _draw_expedition(e: Dictionary) -> void:
	var c := expedition_pos(e)
	if e["waiting"]:
		for cs in e.get("customs", []):
			if cs["done"] and data["customs"].has(cs["name"]):
				c = P(data["customs"][cs["name"]])
	var war: bool = e["kind"] == "war"
	var col := Color("#8a2f1f") if war else Color("#6e4a22")
	draw_circle(c + Vector2(0, -8), 28, Color(HALO, 0.55))
	var rid: String = e.get("route", "solonyi") if not war else "war"
	var nxt: Vector2 = expedition_pos({"kind": e["kind"], "route": rid, "start": float(e["start"]) - 60.0, "end": float(e["end"]) - 60.0})
	var dir := signf(nxt.x - c.x) if absf(nxt.x - c.x) > 0.01 else 1.0
	if e["waiting"]:
		dir = 1.0
	if war:
		_draw_riders(c + Vector2(8, 0), dir, 3, Color("#7a2a1a"), 1.0)
	else:
		_draw_cart(c, dir, 1.0, 1.3)
	_label("загін" if war else "валка", c + Vector2(0, -34), 18, col, false)
	if e["waiting"]:
		var pulse := 1.0 + 0.15 * sin(_t * 6.0)
		draw_circle(c + Vector2(22, -22), 14 * pulse, Color("#c9a23a"))
		_label("!", c + Vector2(22, -14), 22, INK, false)


func _label(text: String, pos: Vector2, fsize: int, col: Color, italic: bool) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
	var p := Vector2(pos.x - w / 2.0, pos.y)
	draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, 7, Color(HALO, col.a * 0.85))
	draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)


# ================= Дотики =================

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
	# валки й загони — першими
	for e in G.pokhody.expeditions:
		if expedition_pos(e).distance_to(pos) < 34:
			selected = "exp:%d" % int(e["id"])
			place_tapped.emit(selected)
			return
	var best := ""
	var best_d := 60.0
	for id in data["places"]:
		var d := P(data["places"][id]["pos"]).distance_to(pos)
		if d < best_d:
			best_d = d
			best = id
	if best == "":
		for id in data["paused"]:
			var p: Dictionary = data["paused"][id]
			var c := P(p["pos"])
			if p["kind"] == "palanka":
				var r := Vector2(float(p["r"][0]), float(p["r"][1])) * MS
				var q := (pos - c) / r
				if q.length() < 1.0 and (best == "" or q.length() < best_d / 100.0):
					best = id
					best_d = q.length() * 100.0
			elif c.distance_to(pos) < 56:
				best = id
				best_d = 0.0
	selected = "" if best == selected else best
	place_tapped.emit(selected)
