extends Control
## Мапа Дикого поля: пергаментна підкладка (assets/map_bg.png), іконки міст, маркер ватаги.

signal town_clicked(id: String)

const ICON_SIZE := 46.0
const HIT_RADIUS := 26.0
const INK := Color("#3d2b19")
const HALO := Color(0.95, 0.90, 0.77, 0.92)

var player_pos := Vector2.ZERO
var route_target := ""        # куди йдемо (для пунктиру)
var hover_town := ""
var label_font: Font

var _bg: Texture2D
var _icons := {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_bg = load("res://assets/map_bg.png")
	_icons = {
		"city": load("res://assets/icon_city.png"),
		"fortress": load("res://assets/icon_fortress.png"),
		"sich": load("res://assets/icon_sich.png"),
	}
	if label_font == null:
		label_font = get_theme_default_font()


func _icon_for(t: String) -> Texture2D:
	if GS.towns[t].get("recruit", false):
		return _icons["sich"]
	if GS.towns[t].has("raid"):
		return _icons["fortress"]
	return _icons["city"]


func _draw() -> void:
	draw_texture_rect(_bg, Rect2(Vector2.ZERO, size), false)

	# маршрут крапками
	var target := route_target
	var alpha := 0.85
	if target == "" and hover_town != "" and hover_town != GS.current_town:
		target = hover_town
		alpha = 0.45
	if target != "":
		var a := player_pos
		var b := GS.town_pos(target)
		var steps := int(a.distance_to(b) / 9.0)
		for i in range(1, steps):
			draw_circle(a.lerp(b, float(i) / steps), 1.8, Color(INK, alpha))

	# міста
	for t in GS.towns:
		var pos := GS.town_pos(t)
		if t == hover_town:
			draw_circle(pos + Vector2(0, -6), 30.0, Color(1.0, 0.93, 0.7, 0.35))
		if t == GS.current_town and route_target == "":
			draw_arc(pos + Vector2(0, -6), 28.0, 0, TAU, 48, Color("#b8862a"), 2.0, true)
		var s := ICON_SIZE * (1.12 if t == hover_town else 1.0)
		draw_texture_rect(_icon_for(t), Rect2(pos - Vector2(s / 2.0, s * 0.72), Vector2(s, s)), false)
		_town_label(t, pos + Vector2(0, 24))

	_draw_banner(player_pos + (Vector2(20, -2) if route_target == "" else Vector2.ZERO))


func _town_label(t: String, pos: Vector2) -> void:
	var text: String = GS.towns[t]["name"]
	var fsize := 15
	var w := label_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
	var p := Vector2(pos.x - w / 2.0 + 6.0, pos.y + 4)
	draw_string_outline(label_font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, 7, HALO)
	draw_string(label_font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, INK)
	# кольорова печатка фракції
	var dot := Vector2(p.x - 9, p.y - 5)
	var col := Color(GS.factions[GS.faction_of(t)]["color"])
	draw_circle(dot, 5.5, HALO)
	draw_circle(dot, 4.0, col)
	draw_arc(dot, 4.0, 0, TAU, 16, INK, 1.0, true)


func _draw_banner(base: Vector2) -> void:
	draw_set_transform(base, 0.0, Vector2(1.0, 0.35))
	draw_circle(Vector2.ZERO, 8.0, Color(0.2, 0.12, 0.05, 0.35))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var top := base + Vector2(0, -32)
	draw_line(base, top, INK, 2.5, true)
	var flag := PackedVector2Array([top + Vector2(1, 1), top + Vector2(20, 5), top + Vector2(15, 10), top + Vector2(20, 15), top + Vector2(1, 14)])
	draw_colored_polygon(flag, Color("#a8302a"))
	draw_polyline(flag + PackedVector2Array([flag[0]]), INK, 1.2, true)
	draw_circle(top, 2.8, Color("#d4a52a"))
	draw_arc(top, 2.8, 0, TAU, 12, INK, 1.0, true)


func _town_at(p: Vector2) -> String:
	for t in GS.towns:
		if (GS.town_pos(t) + Vector2(0, -8)).distance_to(p) <= HIT_RADIUS:
			return t
	return ""


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var h := _town_at(event.position)
		if h != hover_town:
			hover_town = h
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h != "" else Control.CURSOR_ARROW
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var t := _town_at(event.position)
		if t != "":
			town_clicked.emit(t)
