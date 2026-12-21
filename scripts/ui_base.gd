extends Control
## Основа інтерфейсу: розміри, кольори, тема, портрети, хелпери (кнопки, підписи), діалоги, тост, спливне вікно.
## Інтерфейс зібраний ланцюжком: ui_base → ui_map → ui_khutir → ui_people → ui_rada → ui_goals →
## ui_battle → ui_dev → main (корінь scenes/main.tscn). Кожен наступний файл бачить усе з попередніх.
## Див. docs/architecture.md.

## Головний екран (горизонтальний 1280x720): верхня панель, хутір чи мапа ліворуч, контекстна панель
## праворуч, вкладки знизу; «Люди» й «Завдання» — аркуші на весь екран; діалоги подій посередині.
## Структура перебудовується лише на G.changed; живі числа (таймери, готове добро) оновлює _tick_live().

const KhutirView := preload("res://scripts/khutir_view.gd")
const MapView := preload("res://scripts/map_view.gd")
const W := 1280.0
const H := 720.0
const TOP_H := 72.0
const NAV_H := 60.0
const PANEL_W := 470.0               # бічна панель праворуч
const VIEW_W := W                    # хутір і мапа — на весь екран
const POP_W := 440.0                  # спливне вікно праворуч (лише коли щось вибрано)
const AREA_H := H - TOP_H - NAV_H

## Збірка для тестерів (позначка «tester» в експорті): без кнопок прискорення часу й тестових кнопок.
var DEBUG_UI := not OS.has_feature("tester")

const C_BG := Color("#231b13")
const C_PANEL := Color("#2f251a")
const C_LINE := Color("#5c4a33")
const C_PAPER := Color("#ecdfc0")
const C_GOLD := Color("#e0b25a")
const C_TEXT := Color("#eadcbc")
const C_MUTED := Color("#b3a17e")
const C_BAD := Color("#e88b6c")
const C_GOOD := Color("#a9d08e")
const C_INK := Color("#3a2914")
const SPEEDS := [1.0, 10.0, 60.0, 600.0]

var serif: Font
var serif_bold: Font
var top_bar: RichTextLabel
var speed_btn: Button
var view: KhutirView
var view_clip: Control
var map_view: MapView
var map_clip: Control
var _map_centered := false
var panel: PanelContainer
var panel_box: VBoxContainer
var chip: Button
var build_fab: Button
var _pan_tween: Tween
var sheet: PanelContainer
var sheet_box: VBoxContainer
var nav_buttons := {}
var tab := "khutir"
var dim: ColorRect
var dlg: PanelContainer
var dlg_title: Label
var dlg_text: RichTextLabel
var dlg_buttons: VBoxContainer
var dlg_scroll: ScrollContainer
var dlg_inner: VBoxContainer
var dlg_close: Button
var _dlg_dismissable := false
var _battle_ui: Control = null
var _battle_view = null
var _battle_eid := -1
var _battle_btns := {}
var _battle_status: Label
var _battle_log: Label
var _battle_cards := {}
var _battle_hint: Label
var _battle_start: Button

var _scrolls: Array = []          # прокрутки, які можна тягнути мишею
var _drag_scroll: ScrollContainer
var _drag_from := Vector2.ZERO
var _drag_active := false
var _drag_start_scroll := 0

var live: Array = []
var toast: PanelContainer
var toast_text: RichTextLabel
var _toast_t := 0.0           # [node, text_fn, disabled_fn]
var trade_n := 2
var war_n := 3
var _refresh_queued := false
var _live_acc := 0.0


# ================= Тема =================

# ================= Портрети й типи жителів =================

const TYPE_COL := {"hero": Color("#d4a640"), "kozak": Color("#b8433a"), "naimyt": Color("#9a7448"),
	"rodyna": Color("#5e9a55"), "vorozhka": Color("#8a5aaa")}
const TYPE_NAME := {"hero": "ти", "kozak": "козаки", "naimyt": "наймити й наймички", "rodyna": "родина", "vorozhka": "ворожка"}



# ================= Гачки, які реалізує main.gd =================
# Екрани нижче в ланцюжку кличуть їх, а справжній код — нагорі, в main.gd (він бачить усі екрани).

## Перебудувати видимий екран за станом гри.
func _refresh() -> void:
	pass


## Оновити верхню панель (звання, сезон, гроші).
func _refresh_top() -> void:
	pass


## Перейти на вкладку: khutir / people / map / goals.
func _set_tab(_t: String) -> void:
	pass


## Показати наступну подію чи підсумок з черги G.popups.
func _next_popup() -> void:
	pass


func _portrait(p: Dictionary, side := 96) -> Control:
	var key := G.liudy.portrait_key(p)
	if not _portraits.has(key):
		_portraits[key] = load("res://assets/portraits/%s.png" % key)
	var frame := PanelContainer.new()
	var st := _style(Color("#1c150e"), TYPE_COL[G.liudy.person_type(p)], 12, 3, 3, 4)
	frame.add_theme_stylebox_override("panel", st)
	var tr := TextureRect.new()
	tr.texture = _portraits[key]
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(side, side)
	frame.add_child(tr)
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	return frame


## Мітки з переносом мають мінімальну ширину на весь екран; у картці з портретом її знімаємо.
func _unwrap_width(box: Control) -> void:
	for ch in box.get_children():
		if ch is Label or ch is RichTextLabel:
			ch.custom_minimum_size.x = 0
		elif ch is Container:
			_unwrap_width(ch)


## Кнопки, що стоять стовпчиком на всю ширину, переносять довгий текст, щоб не розпирати бічну панель.
## Кнопки в рядах і сітках лишаються в один рядок (інакше вони стискаються у смужки).
func _wrap_buttons(n: Node) -> void:
	for ch in n.get_children():
		if ch is Button and n is VBoxContainer:
			ch.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if ch is Container:
			_wrap_buttons(ch)


func _type_legend() -> Control:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 14)
	flow.add_theme_constant_override("v_separation", 6)
	for t in ["hero", "kozak", "naimyt", "rodyna", "vorozhka"]:
		var sw := ColorRect.new()
		sw.color = TYPE_COL[t]
		sw.custom_minimum_size = Vector2(18, 18)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var l := _label(TYPE_NAME[t], 18, C_MUTED, false)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		h.add_child(sw)
		h.add_child(l)
		flow.add_child(h)
	return flow


func _style(bg: Color, border := Color.TRANSPARENT, radius := 10, ph := 16, pv := 12, bw := 2) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.content_margin_left = ph
	s.content_margin_right = ph
	s.content_margin_top = pv
	s.content_margin_bottom = pv
	if border.a > 0.0:
		s.set_border_width_all(bw)
		s.border_color = border
	return s


func _make_theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = 24
	th.set_stylebox("normal", "Button", _style(Color("#4a3a28"), Color("#7a6142")))
	th.set_stylebox("hover", "Button", _style(Color("#5d4930"), Color("#a07e4c")))
	th.set_stylebox("pressed", "Button", _style(Color("#6e5536"), C_GOLD))
	th.set_stylebox("hover_pressed", "Button", _style(Color("#6e5536"), C_GOLD))
	th.set_stylebox("disabled", "Button", _style(Color("#2c2319"), Color("#3e3224")))
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	th.set_color("font_color", "Button", C_TEXT)
	th.set_color("font_hover_color", "Button", Color("#fff3d6"))
	th.set_color("font_pressed_color", "Button", Color("#fff3d6"))
	th.set_color("font_disabled_color", "Button", Color("#6f6250"))
	th.set_font_size("font_size", "Button", 23)
	th.set_color("font_color", "Label", C_TEXT)
	th.set_color("default_color", "RichTextLabel", C_TEXT)
	var sep := StyleBoxLine.new()
	sep.color = C_LINE
	sep.thickness = 2
	th.set_stylebox("separator", "HSeparator", sep)
	th.set_constant("separation", "HSeparator", 18)
	th.set_stylebox("scroll", "VScrollBar", _style(Color("#251d14"), Color.TRANSPARENT, 4, 4, 4))
	th.set_stylebox("grabber", "VScrollBar", _style(Color("#5c4a33"), Color.TRANSPARENT, 4, 4, 4))
	th.set_stylebox("grabber_highlight", "VScrollBar", _style(Color("#7a6142"), Color.TRANSPARENT, 4, 4, 4))
	th.set_stylebox("grabber_pressed", "VScrollBar", _style(Color("#8f7350"), Color.TRANSPARENT, 4, 4, 4))
	return th


# ================= Хелпери =================

func _button(text: String, cb: Callable, disabled := false) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = disabled
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 60)
	b.pressed.connect(func(): Snd.play("click"))
	b.pressed.connect(cb)
	return b


func _label(text: String, fsize := 22, col := C_TEXT, wrap := true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", fsize)
	l.add_theme_color_override("font_color", col)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _title(text: String, fsize := 32, col := C_GOLD) -> Label:
	var l := _label(text, fsize, col)
	l.add_theme_font_override("font", serif_bold)
	return l


func _rich(bb: String, fsize := 22) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_theme_font_size_override("normal_font_size", fsize)
	r.add_theme_font_size_override("bold_font_size", fsize)
	r.add_theme_font_override("bold_font", serif_bold)
	r.text = bb
	return r


func _row(children: Array) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	for c in children:
		h.add_child(c)
	return h


## Живий елемент: текст і/або стан кнопки оновлюються 4 рази на секунду.
func _live(node: Control, text_fn: Callable, disabled_fn: Callable = Callable()) -> Control:
	live.append([node, text_fn, disabled_fn])
	_apply_live([node, text_fn, disabled_fn])
	return node


func _apply_live(l: Array) -> void:
	var node: Control = l[0]
	if not is_instance_valid(node):
		return
	var tf: Callable = l[1]
	var df: Callable = l[2]
	if tf.is_valid():
		var t: String = tf.call()
		if node is RichTextLabel:
			if node.text != t:
				node.text = t
		elif node.get("text") != t:
			node.set("text", t)
	if df.is_valid() and node is Button:
		node.disabled = df.call()


func _tick_live() -> void:
	_refresh_top()
	var claim := G.podii.goal_done() or G.podii.deeds_ready() > 0
	nav_buttons["goals"].text = "Завдання •" if claim else "Завдання"
	for l in live:
		_apply_live(l)


func _show_toast(t: String) -> void:
	toast_text.text = t
	toast.reset_size()
	_toast_t = 3.0
	toast.visible = true
	toast.modulate.a = 1.0


func _hex(c: Color) -> String:
	return "#" + c.to_html(false)


func _num(v: float) -> String:
	return str(int(floor(v)))


## Спливне вікно — висотою за вмістом (але не вище за поле), праворуч угорі.
func _fit_popup() -> void:
	if not panel.visible:
		return
	var h: float = panel_box.get_combined_minimum_size().y + 40.0
	panel.size = Vector2(POP_W, clampf(h, 120.0, AREA_H - 24.0))
	panel.position = Vector2(W - POP_W - 12, TOP_H + 12)


func _clear(box: Control) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


## Рядок «У коморі: …» для потрібних механіці ресурсів; повне — червоним.
func _stock_line(keys: Array) -> String:
	var parts: Array[String] = []
	var cap := G.khutir.storage()
	for r in keys:
		var v: float = G.res[r]
		var col := _hex(C_BAD) if v >= cap - 0.5 else _hex(C_TEXT)
		parts.append("%s [color=%s][b]%d[/b][/color]" % [G.RES[r]["name"].to_lower(), col, int(v)])
	return "[color=%s]У коморі:[/color] %s  [color=%s](місця на %d)[/color]" % [_hex(C_MUTED), ", ".join(parts), _hex(C_MUTED), cap]


# ================= Діалоги =================

## dismissable: діалог можна закрити хрестиком чи тапом поза ним (меню, вибір); події — ні.
func show_dialog(title: String, text: String, choices: Array, dismissable := false) -> void:
	_dlg_dismissable = dismissable
	dlg_close.visible = dismissable
	dlg_title.text = title
	dlg_text.text = text
	_clear(dlg_buttons)
	for ch in choices:
		var cb: Callable = ch["cb"]
		var b := _button(ch["text"], func():
			_hide_dialog()
			cb.call()
			_next_popup(), ch.get("disabled", false))
		b.custom_minimum_size = Vector2(572, 68)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dlg_buttons.add_child(b)
	dim.visible = true
	dlg.visible = true
	dlg_scroll.scroll_vertical = 0
	await get_tree().process_frame
	# вміст вищий за екран — обмежуємо висоту й даємо прокрутку
	var inner_h := dlg_inner.get_combined_minimum_size().y
	dlg_scroll.custom_minimum_size = Vector2(572, minf(inner_h, H - 210.0))
	dlg.reset_size()
	await get_tree().process_frame
	dlg.reset_size()
	dlg.position = ((Vector2(W, H) - dlg.size) / 2.0).round()


func _hide_dialog() -> void:
	dim.visible = false
	dlg.visible = false


# --- Стан екранів, який раніше лежав біля своїх розділів ---
var _portraits := {}
var _last_focus := ""
var _last_map_focus := ""
var _test_ui: Control = null
var _test_tac := "lob"
var _dev: Control = null
var mbox: VBoxContainer
