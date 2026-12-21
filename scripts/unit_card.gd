extends Button
## Картка ватаги внизу екрана бою, як у Shogun: портрет у кольорах ватаги, номер, ім'я отамана,
## скільки бійців, смужка духу, патрони й значки режимів (рукопашна, стрільба вимкнена, стоїть).

const CARDS := preload("res://assets/battle/cards.png")
const TINT_SHADER := """
shader_type canvas_item;
uniform vec4 tint : source_color;
void fragment() {
	vec4 t = texture(TEXTURE, UV) * COLOR;
	if (t.g < 0.12 && abs(t.r - t.b) < 0.12 && t.r > 0.25) t.rgb = tint.rgb * (t.r + 0.2);
	COLOR = t;
}
"""

var sim
var view
var sq_id := -1
var number := 1
var _portrait: TextureRect
var _deco: Control


func setup(b, v, id: int, num: int, tint: Color) -> void:
	sim = b
	view = v
	sq_id = id
	number = num
	flat = true
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(96, 112)
	clip_contents = true
	_portrait = TextureRect.new()
	var at := AtlasTexture.new()
	at.atlas = CARDS
	var sq = sim.squad_by_id(id)
	var col := 2 if sq["kind"] == "hero" else (1 if sq["kind"] == "naimyt" else 0)
	at.region = Rect2(col * 96, 0, 96, 96)
	_portrait.texture = at
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_portrait.set_anchors_preset(Control.PRESET_FULL_RECT)
	_portrait.offset_top = 16
	_portrait.offset_bottom = -30
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = TINT_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("tint", tint)
	_portrait.material = m
	add_child(_portrait)
	_deco = Control.new()
	_deco.set_anchors_preset(Control.PRESET_FULL_RECT)
	_deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_deco.draw.connect(_draw_deco)
	add_child(_deco)


func refresh() -> void:
	queue_redraw()
	if _deco != null:
		_deco.queue_redraw()
	var sq = sim.squad_by_id(sq_id)
	modulate = Color(1, 1, 1) if sim.active(sq) else Color(0.55, 0.5, 0.45)


func _draw() -> void:
	if sim == null:
		return
	var sq = sim.squad_by_id(sq_id)
	var sel: bool = sq_id in view.selected
	var banner: Color = view.squad_color(sq)
	draw_rect(Rect2(Vector2.ZERO, size), Color("#2a2016"))
	# фон портрета — колір корогви, приглушений
	draw_rect(Rect2(Vector2(0, 16), Vector2(size.x, size.y - 46)), banner.darkened(0.55))
	draw_rect(Rect2(Vector2.ZERO, size), Color("#e0b25a") if sel else banner.darkened(0.2), false, 3.0 if sel else 1.5)


func _draw_deco() -> void:
	var sq = sim.squad_by_id(sq_id)
	var font := get_theme_default_font()
	var w := size.x
	var banner: Color = view.squad_color(sq)
	# верх: номер і ім'я
	_deco.draw_rect(Rect2(0, 0, w, 16), banner.darkened(0.25))
	_deco.draw_string(font, Vector2(4, 13), str(number), HORIZONTAL_ALIGNMENT_LEFT, 14, 12, Color("#fff4cc"))
	_deco.draw_string(font, Vector2(16, 13), sq["name"], HORIZONTAL_ALIGNMENT_LEFT, w - 18, 12, Color("#fff4cc"))
	# низ: бійці, дух, патрони
	var live: int = sim.live_men(sq).size()
	var y := size.y - 30
	_deco.draw_rect(Rect2(0, y, w, 30), Color(0.1, 0.07, 0.04, 0.92))
	_deco.draw_string(font, Vector2(4, y + 13), "%d/%d" % [live, sq["men"].size()], HORIZONTAL_ALIGNMENT_LEFT, 50, 12, Color("#eadcbc"))
	var am: int = sim.ammo(sq)
	_deco.draw_string(font, Vector2(w - 46, y + 13), "⁍%d" % am, HORIZONTAL_ALIGNMENT_RIGHT, 42, 12, Color("#f2c94c") if am > 0 else Color("#8a7a5a"))
	var mo := clampf(float(sq["morale"]) / 100.0, 0.0, 1.0)
	_deco.draw_rect(Rect2(4, y + 17, w - 8, 6), Color(0, 0, 0, 0.6))
	_deco.draw_rect(Rect2(4, y + 17, (w - 8) * mo, 6), Color("#c0392b").lerp(Color("#5fb84a"), clampf(mo * 1.4, 0.0, 1.0)))
	# втома — тонка смужка під духом (порожня — свіжі)
	var fa := clampf(float(sq["fatigue"]) / 100.0, 0.0, 1.0)
	if fa > 0.02:
		_deco.draw_rect(Rect2(4, y + 25, (w - 8) * fa, 3), Color("#e8a33a") if fa < 0.75 else Color("#e05a2a"))
	# тип ватаги — ярлик у куті портрета
	var tag := "ГАР" if sq["gun"] else String(sim.UTYPES.get(sq["utype"], {"short": ""})["short"])
	if tag != "":
		_deco.draw_rect(Rect2(2, size.y - 48, 32, 15), Color(0.08, 0.06, 0.03, 0.85))
		_deco.draw_string(font, Vector2(4, size.y - 36), tag, HORIZONTAL_ALIGNMENT_LEFT, 30, 11, Color("#f2e6b0"))
	var fl: String = sim.fatigue_label(sq)
	if fl != "" and not sq["routed"]:
		_deco.draw_string(font, Vector2(w - 70, size.y - 36), fl, HORIZONTAL_ALIGNMENT_RIGHT, 66, 11, Color("#f0b060"))
	# значки режимів (у верхньому правому куті портрета)
	var ix := w - 16.0
	var iy := 22.0
	if sq["melee_mode"]:
		_icon_sabres(Vector2(ix, iy))
		ix -= 18.0
	if not sq["fire_at_will"]:
		_icon_nofire(Vector2(ix, iy))
		ix -= 18.0
	if sq["order"] == "hold":
		_icon_shield(Vector2(ix, iy))
	if sq["routed"]:
		_deco.draw_rect(Rect2(0, 40, w, 20), Color(0.5, 0.08, 0.05, 0.85))
		_deco.draw_string(font, Vector2(0, 55), "ТІКАЄ" if live > 0 else "РОЗБИТА", HORIZONTAL_ALIGNMENT_CENTER, w, 13, Color.WHITE)
	elif sq["engaged"]:
		_deco.draw_rect(Rect2(2, 18, 6, 6), Color("#e04a2a"))


func _icon_sabres(c: Vector2) -> void:
	_deco.draw_circle(c, 8, Color(0, 0, 0, 0.55))
	_deco.draw_line(c + Vector2(-5, 5), c + Vector2(5, -5), Color("#e6e6e6"), 2.0, true)
	_deco.draw_line(c + Vector2(5, 5), c + Vector2(-5, -5), Color("#e6e6e6"), 2.0, true)


func _icon_nofire(c: Vector2) -> void:
	_deco.draw_circle(c, 8, Color(0, 0, 0, 0.55))
	_deco.draw_line(c + Vector2(-5, 2), c + Vector2(5, -2), Color("#c9a060"), 2.4, true)
	_deco.draw_line(c + Vector2(-6, -6), c + Vector2(6, 6), Color("#e04a2a"), 2.0, true)


func _icon_shield(c: Vector2) -> void:
	_deco.draw_circle(c, 8, Color(0, 0, 0, 0.55))
	_deco.draw_colored_polygon(PackedVector2Array([c + Vector2(-5, -5), c + Vector2(5, -5), c + Vector2(4, 2), c + Vector2(0, 6), c + Vector2(-4, 2)]), Color("#8fb4d6"))
