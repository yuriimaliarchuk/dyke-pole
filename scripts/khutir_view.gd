extends Control
## Вид хутора згори: підкладка, будівлі, бульбашки з готовим добром, таймери будівництва.
## Тап по бульбашці збирає добро; тап по будівлі вибирає її.

signal building_tapped(id: String)

const PLOTS := {"hata": Vector2(360, 260), "komora": Vector2(550, 330), "stavok": Vector2(165, 590),
	"pole": Vector2(545, 120), "pasika": Vector2(160, 140), "koshara": Vector2(565, 665),
	"kuznia": Vector2(360, 470), "varta": Vector2(360, 700), "kukhnia": Vector2(175, 355),
	"zahotivlia": Vector2(550, 490)}
const ICON := 140.0
const INK := Color("#3d2b19")
const HALO := Color(0.96, 0.92, 0.80, 0.95)

var selected := ""
var font: Font
var _ground: Texture2D
var _icons := {}
var _floaters: Array = []   # {pos, text, t}
var _particles: Array = []  # {pos, vel, col, t}
var _bounce := {}           # id -> час від тапу
const RES_COL := {"fish": Color("#b9c7cc"), "grain": Color("#e8c25a"), "honey": Color("#e09a2a"),
	"wool": Color("#f4efe4"), "powder": Color("#4a4642")}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_ground = load("res://assets/khutir/ground.png")
	for k in ["hata", "komora", "stavok", "pole", "pasika", "koshara", "kuznia", "varta", "kukhnia", "zahotivlia", "ruin", "empty"]:
		_icons[k] = load("res://assets/khutir/b_%s.png" % k)
	if font == null:
		font = get_theme_default_font()


func _process(delta: float) -> void:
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


## Ефект збору: число, що злітає, бризки добра, підскок будівлі, вібрація на телефоні.
func collect_fx(id: String, n: int) -> void:
	if n <= 0:
		float_text(id, "Комора повна!")
		Input.vibrate_handheld(120)
		return
	var r: String = G.BUILD[id]["produces"]
	float_text(id, "+%d %s" % [n, G.RES[r]["name"].to_lower()])
	_bounce[id] = 0.0
	var origin: Vector2 = PLOTS[id] + Vector2(0, -92)
	for i in mini(14, 4 + n / 4):
		var a := randf_range(-PI * 0.9, -PI * 0.1)
		_particles.append({"pos": origin, "vel": Vector2(cos(a), sin(a)) * randf_range(220, 420), "col": RES_COL.get(r, Color.WHITE), "t": 0.0})
	Input.vibrate_handheld(35)


func float_text(id: String, text: String) -> void:
	_floaters.append({"pos": PLOTS[id] + Vector2(0, -90), "text": text, "t": 0.0})


func _icon_for(id: String) -> Texture2D:
	var bd: Dictionary = G.buildings[id]
	if bd["level"] > 0:
		return _icons[id]
	if bd["build_until"] > 0.0:
		return _icons["empty"]
	return _icons["ruin"] if id == "stavok" else _icons["empty"]


func _draw() -> void:
	draw_texture_rect(_ground, Rect2(Vector2.ZERO, size), false)
	for id in PLOTS:
		var p: Vector2 = PLOTS[id]
		var bd: Dictionary = G.buildings[id]
		var locked: bool = bd["level"] == 0 and G.rank_index() < int(G.BUILD[id]["rank"])
		if id == selected:
			draw_set_transform(p + Vector2(0, 30), 0.0, Vector2(1.0, 0.45))
			draw_arc(Vector2.ZERO, 84.0, 0, TAU, 64, Color("#b8862a"), 5.0, true)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var mod := Color(1, 1, 1, 0.45) if locked else Color.WHITE
		var sc := 1.0
		if _bounce.has(id):
			sc = 1.0 + 0.12 * sin(_bounce[id] / 0.4 * PI)
		var isz := Vector2(ICON, ICON) * Vector2(1.0 / sc, sc)
		draw_texture_rect(_icons_for_draw(id), Rect2(p + Vector2(-isz.x / 2, ICON * 0.37 - isz.y), isz), false, mod)

		# підпис
		var bname: String = G.BUILD[id]["name"]
		var lvl_txt := ""
		if bd["level"] > 0:
			lvl_txt = " · %d" % bd["level"]
		_label(bname + lvl_txt, p + Vector2(0, 56), 22, INK)

		# стан
		if bd["build_until"] > 0.0:
			_badge(p + Vector2(0, -78), "Будується: %s" % G.fmt_time(bd["build_until"] - G.clock), Color("#5a4630"), Color("#f3e6c4"))
		elif locked:
			if id == selected:
				_badge(p + Vector2(0, -10), "Потрібне звання «%s»" % G.RANKS[int(G.BUILD[id]["rank"])]["name"], Color(0.3, 0.22, 0.12, 0.85), Color("#f3e6c4"))
		elif bd["level"] == 0:
			_badge(p + Vector2(0, -10), "Відбудувати · %d тал." % G.build_cost(id), Color("#7a4a22"), Color("#fff1d2"))
		elif G.BUILD[id].has("produces"):
			var ready := int(bd["ready"])
			var w := G.workers(id).size()
			if ready >= 1:
				var full: bool = bd["ready"] >= G.ready_cap(id) - 0.01
				var rname: String = G.RES[G.BUILD[id]["produces"]]["name"]
				_bubble(p + Vector2(0, -92), "%s +%d" % [rname, ready], full)
			elif w == 0:
				_badge(p + Vector2(0, -78), "нікого на роботі", Color("#7a3b2a"), Color("#fff1d2"))
		elif G.BUILD[id].has("converts"):
			if G.workers(id).size() == 0:
				_badge(p + Vector2(0, -78), "нікого на роботі", Color("#7a3b2a"), Color("#fff1d2"))
			elif id == "kukhnia":
				_badge(p + Vector2(0, -78), "варить: %s" % G.RECIPES[G.kitchen_recipe]["name"].to_lower(), Color(0.3, 0.22, 0.12, 0.85), Color("#f3e6c4"))
			elif id == "zahotivlia":
				var txt := "не сушить" if G.zahot_mode == "off" else "сушить припаси"
				_badge(p + Vector2(0, -78), txt, Color(0.3, 0.22, 0.12, 0.85), Color("#f3e6c4"))

	for pt in _particles:
		var pa: float = 1.0 - pt["t"] / 0.9
		draw_circle(pt["pos"], 7.0, Color(INK, pa))
		draw_circle(pt["pos"], 5.5, Color(pt["col"], pa))
	for f in _floaters:
		var a: float = 1.0 - f["t"] / 1.2
		_label(f["text"], f["pos"] - Vector2(0, f["t"] * 60.0), 28, Color(0.15, 0.35, 0.12, a))


func _icons_for_draw(id: String) -> Texture2D:
	return _icon_for(id)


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


func _gui_input(event: InputEvent) -> void:
	var pressed := false
	var pos := Vector2.ZERO
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed = true
		pos = event.position
	if not pressed:
		return
	# спершу бульбашки (вони над будівлями)
	for id in PLOTS:
		if (PLOTS[id] + Vector2(0, -92)).distance_to(pos) < 50 and G.buildings[id]["ready"] >= 1.0:
			collect_fx(id, G.collect(id))   # лише збір: панель знизу не відкриваємо
			return
	var best := ""
	var best_d := 95.0
	for id in PLOTS:
		var d: float = (PLOTS[id] + Vector2(0, -20)).distance_to(pos)
		if d < best_d:
			best_d = d
			best = id
	selected = best
	building_tapped.emit(best)
