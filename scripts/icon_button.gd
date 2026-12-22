@tool
extends Button
## Кнопка-піктограма без підкладки (як у мінімалістичній панелі Total War).
## Значок малюється лініями зі світлою заливкою й темною обводкою, щоб читався на будь-якій землі.
## active — перемикач увімкнений (золотий значок).

## Який значок малювати: all, volley, type, fire, melee, hold, charge, pause, play, retreat, skip.
@export var kind := "":
	set(v):
		kind = v
		queue_redraw()
var active := false
var speed_label := 1.0   # для kind = "speed"
const LIGHT := Color("#f2e6c8")
const GOLD := Color("#f0c24a")
const DARK := Color(0.08, 0.05, 0.02, 0.85)


func _ready() -> void:
	flat = true
	focus_mode = Control.FOCUS_NONE
	text = ""
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(40, 40)
	var empty := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		add_theme_stylebox_override(st, empty)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)


## Для кнопок, створених кодом (у сценах kind і підказку задають в інспекторі).
func setup(k: String, tip: String) -> void:
	kind = k
	tooltip_text = tip


func set_active(on: bool) -> void:
	if on != active:
		active = on
		queue_redraw()


func _ln(a: Vector2, b: Vector2, col: Color, w := 2.4) -> void:
	draw_line(a, b, DARK, w + 2.6, true)
	draw_line(a, b, col, w, true)


func _poly(pts: PackedVector2Array, col: Color) -> void:
	var o := pts.duplicate()
	o.append(pts[0])
	draw_polyline(o, DARK, 4.0, true)
	draw_colored_polygon(pts, col)


func _circ(c: Vector2, r: float, col: Color) -> void:
	draw_circle(c, r + 1.4, DARK)
	draw_circle(c, r, col)


func _draw() -> void:
	var c := size / 2.0
	if is_hovered() and not disabled:
		draw_circle(c, 19, Color(0, 0, 0, 0.28))
	var col := GOLD if active else LIGHT
	if disabled:
		col = Color(0.6, 0.56, 0.48, 0.45)
	var o := c
	match kind:
		"volley":    # три рушниці з вогником
			for i in 3:
				var y := -7.0 + i * 7.0
				_ln(o + Vector2(-12, y + 3), o + Vector2(6, y - 1), col, 2.2)
			_circ(o + Vector2(10, -3), 3.4, Color("#ffb347") if not disabled else col)
		"fire":      # мушка прицілу
			draw_arc(o, 10, 0, TAU, 24, DARK, 5.0, true)
			draw_arc(o, 10, 0, TAU, 24, col, 2.4, true)
			_ln(o + Vector2(-15, 0), o + Vector2(-5, 0), col)
			_ln(o + Vector2(5, 0), o + Vector2(15, 0), col)
			_ln(o + Vector2(0, -15), o + Vector2(0, -5), col)
			_ln(o + Vector2(0, 5), o + Vector2(0, 15), col)
		"melee":     # схрещені шаблі
			_ln(o + Vector2(-11, 11), o + Vector2(11, -11), col, 2.6)
			_ln(o + Vector2(11, 11), o + Vector2(-11, -11), col, 2.6)
			_ln(o + Vector2(-13, 5), o + Vector2(-5, 13), col, 2.2)
			_ln(o + Vector2(13, 5), o + Vector2(5, 13), col, 2.2)
		"hold":      # щит
			_poly(PackedVector2Array([o + Vector2(-10, -11), o + Vector2(10, -11), o + Vector2(9, 3), o + Vector2(0, 12), o + Vector2(-9, 3)]), col)
		"charge":    # стрілка вперед із рисками руху
			_poly(PackedVector2Array([o + Vector2(-4, -11), o + Vector2(12, 0), o + Vector2(-4, 11), o + Vector2(-4, 5), o + Vector2(-13, 5), o + Vector2(-13, -5), o + Vector2(-4, -5)]), col)
		"pause":
			_poly(PackedVector2Array([o + Vector2(-9, -11), o + Vector2(-3, -11), o + Vector2(-3, 11), o + Vector2(-9, 11)]), col)
			_poly(PackedVector2Array([o + Vector2(3, -11), o + Vector2(9, -11), o + Vector2(9, 11), o + Vector2(3, 11)]), col)
		"play":
			_poly(PackedVector2Array([o + Vector2(-8, -12), o + Vector2(11, 0), o + Vector2(-8, 12)]), col)
		"retreat":   # білий прапор
			_ln(o + Vector2(-9, 13), o + Vector2(-9, -13), col, 2.4)
			_poly(PackedVector2Array([o + Vector2(-8, -12), o + Vector2(11, -9), o + Vector2(7, -3), o + Vector2(11, 3), o + Vector2(-8, 0)]), Color("#f4f1ea") if not disabled else col)
		"skip":      # перемотка
			_poly(PackedVector2Array([o + Vector2(-13, -10), o + Vector2(0, 0), o + Vector2(-13, 10)]), col)
			_poly(PackedVector2Array([o + Vector2(0, -10), o + Vector2(13, 0), o + Vector2(0, 10)]), col)
		"type":      # дві стрілки по колу — змінити тип
			draw_arc(o, 10, PI * 0.15, PI * 0.95, 16, DARK, 5.0, true)
			draw_arc(o, 10, PI * 0.15, PI * 0.95, 16, col, 2.4, true)
			draw_arc(o, 10, PI * 1.15, PI * 1.95, 16, DARK, 5.0, true)
			draw_arc(o, 10, PI * 1.15, PI * 1.95, 16, col, 2.4, true)
			_poly(PackedVector2Array([o + Vector2(-14, -1), o + Vector2(-6, -1), o + Vector2(-10, 6)]), col)
			_poly(PackedVector2Array([o + Vector2(14, 1), o + Vector2(6, 1), o + Vector2(10, -6)]), col)
		"run":       # бігун
			_circ(o + Vector2(3, -11), 3.2, col)
			_ln(o + Vector2(1, -6), o + Vector2(-3, 3), col, 2.6)          # тулуб
			_ln(o + Vector2(-3, 3), o + Vector2(4, 7), col, 2.4)           # стегно вперед
			_ln(o + Vector2(4, 7), o + Vector2(2, 13), col, 2.4)
			_ln(o + Vector2(-3, 3), o + Vector2(-8, 8), col, 2.4)          # нога назад
			_ln(o + Vector2(-8, 8), o + Vector2(-13, 7), col, 2.4)
			_ln(o + Vector2(0, -4), o + Vector2(7, -1), col, 2.2)          # рука
			_ln(o + Vector2(0, -4), o + Vector2(-7, -3), col, 2.2)
		"speed":     # швидкість гри: ×1 / ×2 / ×3
			var f := get_theme_default_font()
			var t := "×%d" % int(speed_label)
			draw_string_outline(f, o + Vector2(-13, 7), t, HORIZONTAL_ALIGNMENT_CENTER, 26, 19, 5, DARK)
			draw_string(f, o + Vector2(-13, 7), t, HORIZONTAL_ALIGNMENT_CENTER, 26, 19, col)
		"all":       # три фігурки — усі ватаги
			for i in 3:
				var x := -10.0 + i * 10.0
				_circ(o + Vector2(x, -6), 3.2, col)
				_poly(PackedVector2Array([o + Vector2(x - 4, -1), o + Vector2(x + 4, -1), o + Vector2(x + 4, 10), o + Vector2(x - 4, 10)]), col)
