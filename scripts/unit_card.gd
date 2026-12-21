extends Button
## Картка ватаги внизу екрана бою, як у Shogun: портрет у кольорах ватаги, номер, ім'я отамана,
## скільки бійців, смужка духу, патрони й значки режимів (рукопашна, стрільба вимкнена, стоїть).

const BattleSim = preload("res://scripts/battle.gd")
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
	custom_minimum_size = Vector2(58, 74)
	clip_contents = true
	var empty := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		add_theme_stylebox_override(st, empty)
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
	_portrait.offset_left = 2
	_portrait.offset_right = -2
	_portrait.offset_top = 2
	_portrait.offset_bottom = -14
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
	modulate = Color(1, 1, 1) if sim.active(sq) else Color(0.55, 0.5, 0.45, 0.8)
	var ut: String = "Гармата" if sq["gun"] else String(BattleSim.UTYPES.get(sq["utype"], {"name": ""})["name"])
	var fl: String = sim.fatigue_label(sq)
	tooltip_text = "%d · %s — %s\nБійців %d/%d, зарядів %d, дух %d%s" % [number, sq["name"], ut, sim.live_men(sq).size(),
		sq["men"].size(), sim.ammo(sq), maxi(0, int(sq["morale"])), (", " + fl) if fl != "" else ""]


func _draw() -> void:
	if sim == null:
		return
	var sq = sim.squad_by_id(sq_id)
	var sel: bool = sq_id in view.selected
	var banner: Color = view.squad_color(sq)
	draw_rect(Rect2(Vector2(2, 2), size - Vector2(4, 16)), banner.darkened(0.45))
	draw_rect(Rect2(Vector2(1, 1), size - Vector2(2, 2)), Color("#f0c24a") if sel else Color(0, 0, 0, 0.7), false, 2.5 if sel else 1.5)


func _draw_deco() -> void:
	var sq = sim.squad_by_id(sq_id)
	var font := get_theme_default_font()
	var w := size.x
	var h := size.y
	var outline := Color(0, 0, 0, 0.85)
	# номер угорі ліворуч
	_deco.draw_string_outline(font, Vector2(4, 13), str(number), HORIZONTAL_ALIGNMENT_LEFT, 14, 12, 3, outline)
	_deco.draw_string(font, Vector2(4, 13), str(number), HORIZONTAL_ALIGNMENT_LEFT, 14, 12, Color("#fff4cc"))
	# тип — крихітний ярлик угорі праворуч
	var tag := "ГАР" if sq["gun"] else String(BattleSim.UTYPES.get(sq["utype"], {"short": ""})["short"])
	_deco.draw_string_outline(font, Vector2(w - 30, 12), tag, HORIZONTAL_ALIGNMENT_RIGHT, 27, 9, 3, outline)
	_deco.draw_string(font, Vector2(w - 30, 12), tag, HORIZONTAL_ALIGNMENT_RIGHT, 27, 9, Color("#f2e6b0"))
	# низ: бійці, дух, втома
	var live: int = sim.live_men(sq).size()
	var y := h - 14
	_deco.draw_rect(Rect2(0, y, w, 14), Color(0.06, 0.04, 0.02, 0.9))
	_deco.draw_string(font, Vector2(3, y + 9), str(live), HORIZONTAL_ALIGNMENT_LEFT, 24, 9, Color("#eadcbc"))
	var am: int = sim.ammo(sq)
	if am > 0:
		_deco.draw_string(font, Vector2(w - 28, y + 9), "⁍%d" % am, HORIZONTAL_ALIGNMENT_RIGHT, 26, 9, Color("#f2c94c"))
	var mo := clampf(float(sq["morale"]) / 100.0, 0.0, 1.0)
	_deco.draw_rect(Rect2(2, y + 10, (w - 4) * mo, 2), Color("#c0392b").lerp(Color("#5fb84a"), clampf(mo * 1.4, 0.0, 1.0)))
	var fa := clampf(float(sq["fatigue"]) / 100.0, 0.0, 1.0)
	if fa > 0.02:
		_deco.draw_rect(Rect2(2, y + 12, (w - 4) * fa, 2), Color("#e8a33a") if fa < 0.75 else Color("#e05a2a"))
	# режими — маленькі значки знизу портрета
	var ix := w - 9.0
	var iy := h - 22.0
	if sq["melee_mode"]:
		_icon_sabres(Vector2(ix, iy))
		ix -= 13.0
	if not sq["fire_at_will"]:
		_icon_nofire(Vector2(ix, iy))
		ix -= 13.0
	if sq["order"] == "hold":
		_icon_shield(Vector2(ix, iy))
	if sq["routed"]:
		_deco.draw_rect(Rect2(2, 26, w - 4, 14), Color(0.5, 0.08, 0.05, 0.85))
		_deco.draw_string(font, Vector2(0, 37), "ТІКАЄ" if live > 0 else "РОЗБИТА", HORIZONTAL_ALIGNMENT_CENTER, w, 10, Color.WHITE)
	elif sq["engaged"]:
		_deco.draw_circle(Vector2(6, 22), 3, Color("#e04a2a"))


func _icon_sabres(c: Vector2) -> void:
	_deco.draw_circle(c, 6, Color(0, 0, 0, 0.6))
	_deco.draw_line(c + Vector2(-4, 4), c + Vector2(4, -4), Color("#e6e6e6"), 1.5, true)
	_deco.draw_line(c + Vector2(4, 4), c + Vector2(-4, -4), Color("#e6e6e6"), 1.5, true)


func _icon_nofire(c: Vector2) -> void:
	_deco.draw_circle(c, 6, Color(0, 0, 0, 0.6))
	_deco.draw_line(c + Vector2(-4, 1), c + Vector2(4, -1), Color("#c9a060"), 1.8, true)
	_deco.draw_line(c + Vector2(-4, -4), c + Vector2(4, 4), Color("#e04a2a"), 1.5, true)


func _icon_shield(c: Vector2) -> void:
	_deco.draw_circle(c, 6, Color(0, 0, 0, 0.6))
	_deco.draw_colored_polygon(PackedVector2Array([c + Vector2(-3.5, -3.5), c + Vector2(3.5, -3.5), c + Vector2(3, 1.5), c + Vector2(0, 4.5), c + Vector2(-3, 1.5)]), Color("#8fb4d6"))
