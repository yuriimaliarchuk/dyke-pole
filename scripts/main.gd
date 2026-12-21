extends Control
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


func _ready() -> void:
	serif = load("res://fonts/Lora-Variable.ttf")
	var fv := FontVariation.new()
	fv.base_font = serif
	fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 700}
	serif_bold = fv
	theme = _make_theme()
	_build()
	G.changed.connect(_queue_refresh)
	G.popup_ready.connect(_next_popup)
	G.log_added.connect(_show_toast)
	_refresh()
	_start_camera()
	_next_popup()


## Прокрутка списків перетягуванням (миша на ПК так само, як палець на телефоні).
## Короткий тап і далі натискає кнопки; потяг більше ніж на 14 пікселів — прокручує й не натискає.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_drag_scroll = null
			_drag_active = false
			for sc in _scrolls:
				var scc: ScrollContainer = sc
				if scc.is_visible_in_tree() and scc.get_global_rect().has_point(event.position) and (not dlg.visible or scc == dlg_scroll):
					_drag_scroll = scc
					_drag_from = event.position
					_drag_start_scroll = scc.scroll_vertical
		else:
			if _drag_active:
				get_viewport().set_input_as_handled()
			_drag_scroll = null
			_drag_active = false
	elif event is InputEventMouseMotion and _drag_scroll != null:
		if not _drag_active and absf(event.position.y - _drag_from.y) > 14.0:
			_drag_active = true
		if _drag_active:
			_drag_scroll.scroll_vertical = _drag_start_scroll - int(event.position.y - _drag_from.y)
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_update_battle_ui()
	if _toast_t > 0.0:
		_toast_t -= delta
		toast.modulate.a = clampf(_toast_t / 0.4, 0.0, 1.0)
		toast.visible = _toast_t > 0.0
	_live_acc += delta
	if _live_acc >= 0.25:
		_live_acc = 0.0
		_tick_live()


# ================= Тема =================

# ================= Портрети й типи жителів =================

const TYPE_COL := {"hero": Color("#d4a640"), "kozak": Color("#b8433a"), "naimyt": Color("#9a7448"),
	"rodyna": Color("#5e9a55"), "vorozhka": Color("#8a5aaa")}
const TYPE_NAME := {"hero": "ти", "kozak": "козаки", "naimyt": "наймити й наймички", "rodyna": "родина", "vorozhka": "ворожка"}
var _portraits := {}


func _portrait(p: Dictionary, side := 96) -> Control:
	var key := G.portrait_key(p)
	if not _portraits.has(key):
		_portraits[key] = load("res://assets/portraits/%s.png" % key)
	var frame := PanelContainer.new()
	var st := _style(Color("#1c150e"), TYPE_COL[G.person_type(p)], 12, 3, 3, 4)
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


# ================= Збирання UI =================

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = C_BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# Верхня панель
	var top := PanelContainer.new()
	top.position = Vector2.ZERO
	top.size = Vector2(W, TOP_H)
	var ts := _style(Color("#1c150e"), Color.TRANSPARENT, 0, 18, 8)
	ts.content_margin_right = 220
	ts.border_width_bottom = 2
	ts.border_color = C_LINE
	top.add_theme_stylebox_override("panel", ts)
	add_child(top)
	top_bar = RichTextLabel.new()
	top_bar.bbcode_enabled = true
	top_bar.scroll_active = false
	top_bar.add_theme_font_size_override("normal_font_size", 19)
	top_bar.add_theme_font_size_override("bold_font_size", 22)
	top_bar.add_theme_font_override("bold_font", serif_bold)
	top.add_child(top_bar)
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.mouse_filter = Control.MOUSE_FILTER_STOP
	top.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and not ev.pressed and not dlg.visible:
			_show_storage())
	speed_btn = _button("Тест", _toggle_dev)
	speed_btn.position = Vector2(W - 150, 14)
	speed_btn.size = Vector2(126, 44)
	speed_btn.custom_minimum_size = Vector2(126, 44)
	speed_btn.add_theme_font_size_override("font_size", 18)
	speed_btn.tooltip_text = "Меню для тестів: швидкість, гроші, бої, події"
	add_child(speed_btn)
	speed_btn.visible = DEBUG_UI

	# Хутір
	view_clip = Control.new()
	view_clip.position = Vector2(0, TOP_H)
	view_clip.size = Vector2(VIEW_W, AREA_H)
	view_clip.clip_contents = true
	add_child(view_clip)
	view = KhutirView.new()
	view.font = serif_bold
	view.position = Vector2.ZERO
	view_clip.add_child(view)
	view.building_tapped.connect(func(_id): _queue_refresh())
	view.cell_tapped.connect(func(_c): _queue_refresh())

	# Мапа Запоріжжя
	map_clip = Control.new()
	map_clip.position = Vector2(0, TOP_H)
	map_clip.size = Vector2(VIEW_W, AREA_H)
	map_clip.clip_contents = true
	map_clip.visible = false
	add_child(map_clip)
	map_view = MapView.new()
	map_view.font = serif_bold
	map_clip.add_child(map_view)
	map_view.place_tapped.connect(func(_id): _queue_refresh())

	# Спливне вікно праворуч: з'являється лише коли вибрано будівлю, клітинку, місце на мапі чи будуємо
	var pnl := PanelContainer.new()
	panel = pnl
	pnl.position = Vector2(W - POP_W - 12, TOP_H + 12)
	pnl.size = Vector2(POP_W, 200)
	var ps := _style(Color(C_PANEL, 0.96), C_LINE, 14, 18, 14, 2)
	ps.shadow_color = Color(0, 0, 0, 0.45)
	ps.shadow_size = 10
	pnl.add_theme_stylebox_override("panel", ps)
	add_child(pnl)
	var pscroll := ScrollContainer.new()
	pscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scrolls.append(pscroll)
	pnl.add_child(pscroll)
	panel_box = VBoxContainer.new()
	panel_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel_box.add_theme_constant_override("separation", 10)
	pscroll.add_child(panel_box)

	# Плашка поточного завдання (хутір) і звання (мапа) — внизу ліворуч, не закриває поле
	chip = _button("", _on_chip)
	chip.add_theme_font_size_override("font_size", 18)
	chip.add_theme_stylebox_override("normal", _style(Color(C_PANEL, 0.88), C_LINE, 22, 16, 8, 2))
	chip.add_theme_stylebox_override("hover", _style(Color(C_PANEL, 0.96), C_GOLD, 22, 16, 8, 2))
	chip.add_theme_stylebox_override("pressed", _style(Color(C_PANEL, 0.96), C_GOLD, 22, 16, 8, 2))
	chip.clip_text = true
	add_child(chip)

	# Плаваюча кнопка «Будувати» над хутором
	build_fab = _button("+ Будувати", _open_build_menu)
	build_fab.custom_minimum_size = Vector2(200, 64)
	build_fab.size = Vector2(200, 64)
	build_fab.add_theme_font_override("font", serif_bold)
	build_fab.add_theme_font_size_override("font_size", 24)
	build_fab.add_theme_stylebox_override("normal", _style(Color("#6e4a22"), C_GOLD, 32, 18, 10, 3))
	build_fab.add_theme_stylebox_override("hover", _style(Color("#80582a"), C_GOLD, 32, 18, 10, 3))
	build_fab.add_theme_stylebox_override("pressed", _style(Color("#5a3c1a"), C_GOLD, 32, 18, 10, 3))
	add_child(build_fab)

	# Аркуш вкладок (поверх хутора і панелі)
	sheet = PanelContainer.new()
	sheet.position = Vector2(0, TOP_H)
	sheet.size = Vector2(W, AREA_H)
	sheet.add_theme_stylebox_override("panel", _style(C_PANEL, Color.TRANSPARENT, 0, 24, 18))
	sheet.visible = false
	add_child(sheet)
	var sscroll := ScrollContainer.new()
	sscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scrolls.append(sscroll)
	sheet.add_child(sscroll)
	sheet_box = VBoxContainer.new()
	sheet_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet_box.add_theme_constant_override("separation", 12)
	sscroll.add_child(sheet_box)

	# Навігація
	var nav := HBoxContainer.new()
	nav.position = Vector2(0, H - NAV_H)
	nav.size = Vector2(W, NAV_H)
	nav.add_theme_constant_override("separation", 0)
	add_child(nav)
	for t in [["khutir", "Хутір"], ["people", "Люди"], ["map", "Мапа"], ["goals", "Завдання"]]:
		var tid: String = t[0]
		var b := _button(t[1], func(): _set_tab(tid))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, NAV_H)
		b.add_theme_font_override("font", serif_bold)
		b.add_theme_font_size_override("font_size", 22)
		for st in ["normal", "hover", "pressed", "hover_pressed"]:
			var s := _style(Color("#1c150e") if st == "normal" else Color("#2a2016"), Color.TRANSPARENT, 0, 4, 4)
			s.border_width_top = 2
			s.border_color = C_LINE
			b.add_theme_stylebox_override(st, s)
		nav.add_child(b)
		nav_buttons[tid] = b

	# Тост: короткі повідомлення поверх хутора
	toast = PanelContainer.new()
	toast.add_theme_stylebox_override("panel", _style(Color(0.12, 0.09, 0.05, 0.9), C_LINE, 12, 18, 10))
	toast.position = Vector2(20, TOP_H + 12)
	toast.custom_minimum_size = Vector2(VIEW_W - 40, 0)
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.visible = false
	add_child(toast)
	toast_text = RichTextLabel.new()
	toast_text.bbcode_enabled = true
	toast_text.fit_content = true
	toast_text.scroll_active = false
	toast_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_text.add_theme_font_size_override("normal_font_size", 22)
	toast_text.custom_minimum_size = Vector2(VIEW_W - 76, 0)
	toast.add_child(toast_text)

	# Діалог
	dim = ColorRect.new()
	dim.color = Color(0.05, 0.03, 0.01, 0.65)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.visible = false
	dim.gui_input.connect(func(ev):
		if _dlg_dismissable and ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_hide_dialog()
			_next_popup())
	add_child(dim)
	dlg = PanelContainer.new()
	var ds := _style(C_PAPER, Color("#7a5a30"), 14, 34, 30, 3)
	ds.shadow_color = Color(0, 0, 0, 0.5)
	ds.shadow_size = 24
	dlg.add_theme_stylebox_override("panel", ds)
	dlg.custom_minimum_size = Vector2(640, 0)
	dlg.visible = false
	add_child(dlg)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 14)
	dlg.add_child(dv)
	var head := HBoxContainer.new()
	dv.add_child(head)
	dlg_title = Label.new()
	dlg_title.add_theme_font_override("font", serif_bold)
	dlg_title.add_theme_font_size_override("font_size", 34)
	dlg_title.add_theme_color_override("font_color", Color("#4a2e12"))
	dlg_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dlg_title.custom_minimum_size = Vector2(500, 0)
	dlg_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(dlg_title)
	dlg_close = _button("×", func():
		_hide_dialog()
		_next_popup())
	dlg_close.custom_minimum_size = Vector2(60, 56)
	dlg_close.add_theme_font_size_override("font_size", 28)
	dlg_close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	head.add_child(dlg_close)
	dlg_scroll = ScrollContainer.new()
	dlg_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scrolls.append(dlg_scroll)
	dv.add_child(dlg_scroll)
	dlg_inner = VBoxContainer.new()
	dlg_inner.add_theme_constant_override("separation", 16)
	dlg_scroll.add_child(dlg_inner)
	dlg_text = RichTextLabel.new()
	dlg_text.bbcode_enabled = true
	dlg_text.fit_content = true
	dlg_text.custom_minimum_size = Vector2(572, 0)
	dlg_text.add_theme_color_override("default_color", Color("#2e2112"))
	dlg_text.add_theme_font_override("normal_font", serif)
	dlg_text.add_theme_font_override("bold_font", serif_bold)
	dlg_text.add_theme_font_override("italics_font", serif)
	dlg_text.add_theme_font_override("bold_italics_font", serif_bold)
	dlg_text.add_theme_font_size_override("normal_font_size", 24)
	dlg_text.add_theme_font_size_override("bold_font_size", 24)
	dlg_text.add_theme_font_size_override("italics_font_size", 24)
	dlg_inner.add_child(dlg_text)
	dlg_buttons = VBoxContainer.new()
	dlg_buttons.add_theme_constant_override("separation", 10)
	dlg_inner.add_child(dlg_buttons)
	move_child(speed_btn, get_child_count() - 1)   # кнопка швидкості завжди зверху, навіть над діалогом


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
	var claim := G.goal_done() or G.deeds_ready() > 0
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


# ================= Оновлення =================

func _queue_refresh() -> void:
	if not _refresh_queued:
		_refresh_queued = true
		call_deferred("_refresh")


func _refresh() -> void:
	_refresh_queued = false
	live = []
	_refresh_top()
	speed_btn.text = "Тест ×%d" % int(G.speed) if G.speed > 1.0 else "Тест ▾"
	for t in nav_buttons:
		nav_buttons[t].add_theme_color_override("font_color", C_GOLD if t == tab or (t == "map" and tab == "rada") else C_MUTED)
	_clear(panel_box)
	mbox = panel_box
	view_clip.visible = tab == "khutir"
	map_clip.visible = tab == "map"
	var popup := false
	if tab == "map":
		if map_view.selected != "":
			_map_panel()
			popup = true
	elif tab == "khutir":
		popup = true
		if view.placing != "":
			_placement_panel()
		elif view.selected != "":
			_building_panel(view.selected)
		elif view.sel_cell.x >= 0:
			_cell_panel(view.sel_cell)
		else:
			popup = false
	panel.visible = popup
	_wrap_buttons(panel_box)
	_refresh_chip()
	if popup:
		call_deferred("_fit_popup")
	_layout_panel()
	sheet.visible = tab == "people" or tab == "goals" or tab == "rada"
	var sst := _style(C_PANEL, Color.TRANSPARENT, 0, 200 if tab == "goals" else 24, 18)
	sheet.add_theme_stylebox_override("panel", sst)
	if sheet.visible:
		_clear(sheet_box)
		match tab:
			"people": _people_sheet()
			"goals": _goals_sheet()
			"rada": _rada_sheet()
		_wrap_buttons(sheet_box)


## Спливне вікно — висотою за вмістом (але не вище за поле), праворуч угорі.
func _fit_popup() -> void:
	if not panel.visible:
		return
	var h: float = panel_box.get_combined_minimum_size().y + 40.0
	panel.size = Vector2(POP_W, clampf(h, 120.0, AREA_H - 24.0))
	panel.position = Vector2(W - POP_W - 12, TOP_H + 12)


## Плашка внизу ліворуч: на хуторі — поточне завдання (або «Забрати нагороду»), на мапі — звання.
func _refresh_chip() -> void:
	chip.visible = tab == "khutir" or tab == "map"
	if not chip.visible:
		return
	var t := ""
	if tab == "map":
		var nr = G.next_rank()
		t = "%s · вплив %d%s   ·  ?" % [G.rank_name(), G.vplyv, (" / %d" % int(nr["vplyv"])) if nr != null else ""]
	else:
		var g = G.current_goal()
		if g == null:
			t = "Усі завдання виконано"
		elif G.goal_done():
			t = "✓ %s — забрати нагороду" % g["title"]
		else:
			var pr := G.goal_progress(g)
			t = "Завдання: %s · %d/%d" % [g["title"], pr[0], pr[1]]
	chip.text = t
	chip.add_theme_color_override("font_color", C_GOLD if tab == "khutir" and G.current_goal() != null and G.goal_done() else C_TEXT)
	var w := minf(chip.get_theme_font("font").get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 44.0, 560.0)
	chip.size = Vector2(w, 46)
	chip.position = Vector2(16, TOP_H + AREA_H - 62)


func _on_chip() -> void:
	if tab == "map":
		_show_map_legend()
	elif G.current_goal() != null and G.goal_done():
		G.claim_goal()
	else:
		_set_tab("goals")


## Нижній аркуш: вищий, коли вибрано будівлю чи розміщуємо нову; камера показує вибране над аркушем.
var _last_focus := ""


func _layout_panel() -> void:
	if tab == "map":
		_layout_map_panel()
		return
	build_fab.position = Vector2(VIEW_W - 224, TOP_H + AREA_H - 84)
	build_fab.visible = view.placing == "" and view.selected == "" and view.sel_cell.x < 0 and tab == "khutir"
	view.fill_size = Vector2(VIEW_W, AREA_H)
	view.clip_size = Vector2(VIEW_W - (POP_W + 24.0 if panel.visible else 0.0), AREA_H)
	var visible_h := AREA_H
	var focus := view.selected if view.selected != "" else ("ghost:%s" % str(view.ghost) if view.placing != "" else ("cell:%s" % str(view.sel_cell) if view.sel_cell.x >= 0 else ""))
	if focus != _last_focus:
		_last_focus = focus
		if view.selected != "":
			view.center_on(view.rect_of(view.selected).get_center(), visible_h)
		elif view.placing != "" and view.ghost.x >= 0:
			view.center_on((Vector2(view.ghost) + Vector2(G.size_of(view.placing)) / 2.0) * G.CELL, visible_h)
		elif view.sel_cell.x >= 0:
			view.center_on((Vector2(view.sel_cell) + Vector2(0.5, 0.5)) * G.CELL, visible_h)


var _last_map_focus := ""


func _layout_map_panel() -> void:
	build_fab.visible = false
	var visible_h := AREA_H
	map_clip.size = Vector2(VIEW_W, AREA_H)
	map_view.fill_size = Vector2(VIEW_W, AREA_H)
	map_view.clip_size = Vector2(VIEW_W - (POP_W + 24.0 if panel.visible else 0.0), AREA_H)
	map_view.pan(Vector2.ZERO)
	if not _map_centered:
		_map_centered = true
		map_view.zoom_at(0.75, Vector2.ZERO)
		map_view.center_on(map_view.place_pos("khutir"), visible_h, false)
	var sel := map_view.selected
	if sel != _last_map_focus:
		_last_map_focus = sel
		if sel.begins_with("exp:"):
			var e = G.expedition_by_id(int(sel.substr(4)))
			if e != null:
				map_view.center_on(map_view.expedition_pos(e), visible_h)
		elif sel != "":
			map_view.center_on(map_view.place_pos(sel), visible_h)


## Панель під мапою: загальне, вибране місце, валка чи заглушка повної мапи.
func _map_panel() -> void:
	var sel := map_view.selected
	if sel == "":
		panel_box.add_child(_title("Мапа Запоріжжя", 32))
		var nr = G.next_rank()
		panel_box.add_child(_rich("Твоє звання: [b]%s[/b]. Вплив %d%s." % [G.rank_name(), G.vplyv,
			(", до звання «%s» треба %d" % [nr["name"], int(nr["vplyv"])]) if nr != null else ""], 21))
		panel_box.add_child(_label("Тапни місце чи шлях на мапі. Бліді місця з позначкою «на паузі» — заготовки повної мапи.", 19, C_MUTED))
		_map_road()
		panel_box.add_child(_button("Що вже працює, а що на паузі", _show_map_legend))
		return
	var close := _button("×", func():
		map_view.selected = ""
		_refresh())
	close.custom_minimum_size = Vector2(60, 50)
	if sel.begins_with("exp:"):
		var eid := int(sel.substr(4))
		var e = G.expedition_by_id(eid)
		var head := _title("Повернулися" if e == null else (G.ROUTES[e.get("route", "solonyi")]["name"] if e["kind"] == "trade" else G.PLACES["pokhid"]["name"]), 28)
		head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel_box.add_child(_row([head, close]))
		if e != null:
			var names: Array[String] = []
			for pid in e["people"]:
				var pp = G.person_by_id(int(pid))
				if pp != null:
					names.append("ти" if pp["kind"] == "hero" else pp["name"])
			panel_box.add_child(_label("У дорозі: " + ", ".join(names), 20))
			if not e["cargo"].is_empty():
				var parts: Array[String] = []
				for r in e["cargo"]:
					parts.append("%s ×%d" % [G.RES[r]["name"].to_lower(), int(e["cargo"][r])])
				panel_box.add_child(_label("Везуть: " + ", ".join(parts), 20))
			panel_box.add_child(_live(_label("", 22, C_GOLD), func():
				var ex = G.expedition_by_id(eid)
				if ex == null:
					return "Повернулися."
				if ex["waiting"]:
					return "Гонець чекає твого рішення!"
				return "Повернуться за %s" % G.fmt_time(float(ex["end"]) - G.clock)))
			for l in e.get("log", []):
				panel_box.add_child(_label("• " + l, 19, C_MUTED))
		return
	if G.MAP["paused"].has(sel):
		var pz: Dictionary = G.MAP["paused"][sel]
		var head := _title(pz["name"], 28)
		head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel_box.add_child(_row([head, close]))
		panel_box.add_child(_rich("[color=%s][b]НА ПАУЗІ[/b][/color] · заготовка повної мапи" % _hex(C_GOLD), 20))
		panel_box.add_child(_label(pz["desc"], 21))
		panel_box.add_child(_button("Що вже працює, а що на паузі", _show_map_legend))
		return
	var pl: Dictionary = G.MAP["places"][sel]
	var head := _title(pl["name"], 28)
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel_box.add_child(_row([head, close]))
	match sel:
		"khutir":
			panel_box.add_child(_label(pl["desc"], 20, C_MUTED))
			panel_box.add_child(_button("Перейти на хутір", func(): _set_tab("khutir")))
			_map_road()
		"yarmarok":
			_map_yarmarok()
		"sich":
			_map_sich()
			mbox.add_child(HSeparator.new())
			_expedition_block("war")
		"vorozhka":
			_map_vorozhka()
		_:
			if pl.has("desc"):
				panel_box.add_child(_label(pl["desc"], 20, C_MUTED))
			if pl.has("route"):
				_routes_block(pl["route"])


func _show_map_legend() -> void:
	var lines: Array[String] = ["[b]Уже працює[/b]"]
	for x in G.MAP["live_systems"]:
		lines.append("• %s — %s" % [x[0], x[1]])
	lines.append("\n[b][color=#8a5a1f]На паузі[/color][/b] (бліді місця на мапі)")
	for x in G.MAP["paused_systems"]:
		lines.append("• %s — %s" % [x[0], x[1]])
	show_dialog("Мапа: що є, а що буде", "\n".join(lines), [{"text": "Зрозуміло", "cb": func(): pass}], true)


func _start_camera() -> void:
	view.clip_size = Vector2(VIEW_W, AREA_H)
	view.fill_size = Vector2(VIEW_W, AREA_H)
	var hata := G.first_of("hata")
	var pt: Vector2 = view.rect_of(hata).get_center() if hata != "" else view.land_size() / 2.0
	view.center_on(pt, AREA_H, false)


func _clear(box: Control) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _refresh_top() -> void:
	var m := _hex(C_MUTED)
	var nr = G.next_rank()
	var rank_line := "[b][color=%s]%s[/color][/b]   [color=%s]вплив %d%s[/color]" % [_hex(C_GOLD), G.rank_name(), m, G.vplyv,
		(" / %d" % int(nr["vplyv"])) if nr != null else ""]
	var falling := G.starving or G.eating_raw or G.unpaid
	var lad_col := _hex(C_BAD) if G.lad < 35 or falling else (_hex(C_GOOD) if G.lad >= 60 else _hex(C_TEXT))
	var kh_col := _hex(C_BAD) if G.eating_raw or G.res["kharch"] < 1.0 else _hex(C_TEXT)
	var res_line := "[color=%s]Талери[/color] %d  [color=%s]Червінці[/color] %d  [color=%s]Люди[/color] %d/%d  [color=%s]Лад[/color] [color=%s]%d%s[/color]  [color=%s]Харч[/color] [color=%s]%s[/color]" % [
		m, G.talers, m, G.chervintsi, m, G.people.size(), G.housing(), m, lad_col, int(G.lad), "↓" if falling else "", m, kh_col, _num(G.res["kharch"])]
	var full := G.full_goods()
	rank_line += "   [color=%s]зміна: ще %s[/color]" % [m, G.fmt_time(G.shift_end - G.clock)]
	var season_line := "[color=%s]%s[/color]   [color=%s]ще %s[/color]" % [_hex(C_GOLD) if G.yield_known() else _hex(C_TEXT), G.season_text(), m, G.fmt_time(G.season_end - G.clock)]
	res_line += ("     [color=%s]Комора повна ▸[/color]" % _hex(C_BAD)) if not full.is_empty() else ("     [color=%s]Комора ▸[/color]" % m)
	var t := "%s     %s\n%s" % [rank_line, season_line, res_line]
	if top_bar.text != t:
		top_bar.text = t


## Рядок «У коморі: …» для потрібних механіці ресурсів; повне — червоним.
func _stock_line(keys: Array) -> String:
	var parts: Array[String] = []
	var cap := G.storage()
	for r in keys:
		var v: float = G.res[r]
		var col := _hex(C_BAD) if v >= cap - 0.5 else _hex(C_TEXT)
		parts.append("%s [color=%s][b]%d[/b][/color]" % [G.RES[r]["name"].to_lower(), col, int(v)])
	return "[color=%s]У коморі:[/color] %s  [color=%s](місця на %d)[/color]" % [_hex(C_MUTED), ", ".join(parts), _hex(C_MUTED), cap]


const STORAGE_HINT := {"wood": "лісопилка → будівництво", "fish": "ставок → кухня, заготівля, ярмарок",
	"grain": "поле → кухня, заготівля", "honey": "пасіка → страви, гуляння, шляхи", "wool": "кошара → шляхи, ярмарок",
	"powder": "кузня → походи, варта", "salt": "чумаки → тараня", "kharch": "кухня → їжа хутора", "pryp": "заготівля → валки й походи"}


## Повний перелік запасів. light — для світлого діалогу (темне чорнило замість світлого тексту).
func _storage_text(light := false) -> String:
	var cap := G.storage()
	var txt := "#3d2b19" if light else _hex(C_TEXT)
	var mut := "#7a6448" if light else _hex(C_MUTED)
	var lines: Array[String] = ["[b]Усе в коморі[/b] — місця на %d кожного добра" % cap]
	for r in ["wood", "fish", "grain", "honey", "wool", "powder", "salt", "kharch", "pryp"]:
		var v: float = G.res[r]
		var col := "#a8321f" if v >= cap - 0.5 else ("#9a6a12" if v >= cap * 0.8 else txt)
		lines.append("[color=%s][b]%s[/b] %d[/color][color=%s] / %d · %s[/color]" % [col, G.RES[r]["name"], int(v), mut, cap, STORAGE_HINT.get(r, "")])
	return "\n".join(lines)


func _show_storage() -> void:
	show_dialog("Комора", _storage_text(true), [{"text": "Добре", "cb": func(): pass}], true)


func _set_tab(t: String) -> void:
	tab = t
	_refresh()


# ================= Набір для тренувального бою =================

var _test_ui: Control = null
var _test_tac := "lob"


func _test_setup_open() -> void:
	if _test_ui != null:
		_test_ui.queue_free()
	_test_ui = Control.new()
	_test_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_test_ui.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_test_ui)
	var shade := ColorRect.new()
	shade.color = Color(0.05, 0.03, 0.01, 0.7)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_test_ui.add_child(shade)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(C_PANEL, C_GOLD, 12, 26, 18, 2))
	panel.position = Vector2(140, 40)
	panel.custom_minimum_size = Vector2(1000, 0)
	_test_ui.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	v.add_child(_title("Тренувальний бій — набір", 26))
	var setup: Dictionary = G.dev_setup
	var units: Array = setup["units"]
	var cnt := {}
	var men := 0
	for u in units:
		var key: String = u["kind"] + "/" + u["trait"]
		cnt[key] = int(cnt.get(key, 0)) + 1
		men += BattleSim.SQUAD_SIZE.get(u["kind"], 30)
	v.add_child(_label("Наші ватаги: %d, бійців: %d (господар і козак — по 40, наймит — 30). Додай або прибери:" % [units.size(), men], 18, C_MUTED))
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 8)
	v.add_child(g)
	for d in G.DEV_UNITS:
		var kind: String = d[0]
		var tr: String = d[1]
		var key: String = kind + "/" + tr
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var minus := _button("−", func():
			for i in range(units.size() - 1, -1, -1):
				if units[i]["kind"] == kind and units[i]["trait"] == tr:
					units.remove_at(i)
					break
			_test_setup_open(), int(cnt.get(key, 0)) == 0)
		minus.custom_minimum_size = Vector2(44, 44)
		row.add_child(minus)
		var lb := _label("%s: %d" % [d[2], int(cnt.get(key, 0))], 18, C_TEXT, false)
		lb.custom_minimum_size = Vector2(200, 0)
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(lb)
		var full: bool = units.size() >= 9 or (kind == "hero" and int(cnt.get(key, 0)) >= 1)
		var plus := _button("+", func():
			units.append({"kind": kind, "trait": tr})
			_test_setup_open(), full)
		plus.custom_minimum_size = Vector2(44, 44)
		row.add_child(plus)
		g.add_child(row)
	var en := HBoxContainer.new()
	en.add_theme_constant_override("separation", 8)
	en.add_child(_label("Ворожих ватаг:", 18, C_MUTED, false))
	var em := _button("−", func():
		setup["enemy_n"] = maxi(1, int(setup["enemy_n"]) - 1)
		_test_setup_open(), int(setup["enemy_n"]) <= 1)
	em.custom_minimum_size = Vector2(44, 44)
	en.add_child(em)
	en.add_child(_label("%d  (%d бійців)" % [int(setup["enemy_n"]), int(setup["enemy_n"]) * int(BattleSim.ENEMIES[setup.get("enemy", "zaloha")]["squad"])], 20, C_TEXT, false))
	var ep := _button("+", func():
		setup["enemy_n"] = mini(12, int(setup["enemy_n"]) + 1)
		_test_setup_open(), int(setup["enemy_n"]) >= 12)
	ep.custom_minimum_size = Vector2(44, 44)
	en.add_child(ep)
	v.add_child(en)
	var ek := HBoxContainer.new()
	ek.add_theme_constant_override("separation", 8)
	ek.add_child(_label("Ворог:", 18, C_MUTED, false))
	for k in BattleSim.ENEMIES:
		var kk: String = k
		var eb := _button(("✓ " if setup.get("enemy", "zaloha") == k else "") + String(BattleSim.ENEMIES[k]["name"]), func():
			setup["enemy"] = kk
			_test_setup_open())
		eb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ek.add_child(eb)
	v.add_child(ek)
	var wk := HBoxContainer.new()
	wk.add_theme_constant_override("separation", 8)
	wk.add_child(_label("Погода:", 18, C_MUTED, false))
	for w in [["auto", "Як випаде"], ["clear", "Ясно"], ["rain", "Дощ"]]:
		var ww: String = w[0]
		var wb := _button(("✓ " if setup.get("weather", "auto") == ww else "") + String(w[1]), func():
			setup["weather"] = ww
			_test_setup_open())
		wb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wk.add_child(wb)
	var cb := _button(("✓ " if setup.get("cannon", true) else "") + "Гармата", func():
		setup["cannon"] = not setup.get("cannon", true)
		_test_setup_open())
	cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wk.add_child(cb)
	v.add_child(wk)
	var tr_row := HBoxContainer.new()
	tr_row.add_theme_constant_override("separation", 8)
	var os := _button(("✓ " if setup["osavul"] else "") + "Осавул (менше поранених)", func():
		setup["osavul"] = not setup["osavul"]
		_test_setup_open())
	os.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tr_row.add_child(os)
	v.add_child(tr_row)
	var go := HBoxContainer.new()
	go.add_theme_constant_override("separation", 12)
	var cancel := _button("Скасувати", func():
		_test_ui.queue_free()
		_test_ui = null
		_next_popup())
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go.add_child(cancel)
	var start := _button("До бою!", func():
		_test_ui.queue_free()
		_test_ui = null
		_open_battle(-1, "", String(setup.get("enemy", "zaloha"))), units.is_empty())
	start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	start.add_theme_color_override("font_color", C_GOLD)
	go.add_child(start)
	v.add_child(go)


# ================= Меню «Тест» =================

var _dev: Control = null


func _toggle_dev() -> void:
	if _dev != null:
		_close_dev()
	else:
		_open_dev()


func _close_dev() -> void:
	if _dev != null:
		_dev.queue_free()
		_dev = null
	_next_popup()


func _dev_btn(text: String, cb: Callable, disabled := false, hot := false) -> Button:
	var b := _button(text, func():
		cb.call()
		_refresh()
		if _dev != null:
			_open_dev(), disabled)
	b.custom_minimum_size = Vector2(0, 48)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 18)
	if hot:
		b.add_theme_color_override("font_color", C_GOLD)
	return b


## Дія, після якої меню зачиняється (щоб побачити попап або бій).
func _dev_go(text: String, cb: Callable, disabled := false) -> Button:
	var b := _button(text, func():
		_close_dev()
		cb.call(), disabled)
	b.custom_minimum_size = Vector2(0, 48)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 18)
	return b


func _open_dev() -> void:
	if _dev != null:
		_dev.queue_free()
	_dev = Control.new()
	_dev.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dev.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dev)
	move_child(speed_btn, get_child_count() - 1)
	var shade := ColorRect.new()
	shade.color = Color(0.05, 0.03, 0.01, 0.6)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_close_dev())
	_dev.add_child(shade)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(C_PANEL, C_GOLD, 12, 22, 16, 2))
	panel.position = Vector2(W - 1000, 66)
	panel.custom_minimum_size = Vector2(976, 0)
	_dev.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)
	var head := HBoxContainer.new()
	var t := _title("Для тестів", 24)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var cl := _button("✕", _close_dev)
	cl.custom_minimum_size = Vector2(48, 40)
	head.add_child(cl)
	v.add_child(head)
	var sec := func(name: String, btns: Array):
		v.add_child(_label(name, 17, C_MUTED, false))
		var g := GridContainer.new()
		g.columns = 6
		g.add_theme_constant_override("h_separation", 8)
		g.add_theme_constant_override("v_separation", 8)
		for b in btns:
			g.add_child(b)
		v.add_child(g)
	var sp: Array = []
	for x in SPEEDS:
		var xx: float = x
		sp.append(_dev_btn("×%d" % int(x), func(): G.speed = xx, false, G.speed == x))
	sp.append(_dev_btn("+1 год", func(): G.advance(3600.0)))
	sp.append(_dev_btn("+1 доба", func(): G.advance(24 * 3600.0)))
	sec.call("Час", sp)
	sec.call("Гроші й вплив", [
		_dev_btn("+100 тал.", func(): G.dev_add("talers", 100)),
		_dev_btn("+1000 тал.", func(): G.dev_add("talers", 1000)),
		_dev_btn("+10 червінців", func(): G.dev_add("chervintsi", 10)),
		_dev_btn("+100 червінців", func(): G.dev_add("chervintsi", 100)),
		_dev_btn("+50 впливу", func(): G.dev_add("vplyv", 50)),
		_dev_btn("+500 впливу", func(): G.dev_add("vplyv", 500)),
	])
	sec.call("Ресурси й люди", [
		_dev_btn("Повна комора", func(): G.dev_fill_storage()),
		_dev_btn("+100 дерева", func(): G.dev_add("wood", 100)),
		_dev_btn("+50 пороху", func(): G.dev_add("powder", 50)),
		_dev_btn("+200 припасів", func(): G.dev_add("pryp", 200)),
		_dev_btn("+козак", func(): G.dev_add_person("kozak"), G.free_housing() <= 0),
		_dev_btn("Вилікувати всіх", func(): G.dev_heal()),
	])
	sec.call("Лад і лихо  (лад %d, лихо %d)" % [int(G.lad), int(G.lyho)], [
		_dev_btn("Лад +20", func(): G.dev_add("lad", 20)),
		_dev_btn("Лад −20", func(): G.dev_add("lad", -20)),
		_dev_btn("Лихо +20", func(): G.dev_add("lyho", 20)),
		_dev_btn("Лихо скинути", func(): G.dev_add("lyho", -100)),
	])
	var wexp = G.dev_war_expedition()
	sec.call("Бої (тренувальний бій — люди з хутора, без наслідків)", [
		# _dev_go("Бій: роз'їзд", func(): _show_battle_choice(-1, "rozizd"), G.dev_battle_party().is_empty()),
		_dev_go("Тренувальний бій…", func(): _test_setup_open()),
		_dev_btn("Вигляд бою: " + ("2D" if G.flags.get("battle_2d", false) else "3D"), func(): G.flags["battle_2d"] = not G.flags.get("battle_2d", false)),
		# _dev_go("Бій: чамбул", func(): _show_battle_choice(-1, "chambul"), G.dev_battle_party().is_empty()),
		_dev_go("Бій у поході зараз", func(): G.dev_battle_now(), wexp == null),
		_dev_go("Завершити походи", func(): G.dev_finish_expeditions(), G.expeditions.is_empty()),
	])
	sec.call("Події", [
		_dev_go("Подія на хуторі", func(): G.force_event()),
		_dev_go("Подія ради", func(): G.dev_pevent(), G.pevent_pool().is_empty()),
		_dev_go("Висування", func():
			G.election_at = G.clock + G.CAMPAIGN_H * 3600.0
			G.nominate()),
		_dev_go("Рада зараз", func(): G.hold_election()),
	])


# ================= Панель будівлі =================

func _building_panel(id: String) -> void:
	var b: Dictionary = G.B(id)
	var bd: Dictionary = G.buildings[id]
	var ty := G.T(id)
	var head := _title(b["name"] + ("" if bd["level"] == 0 else "  · рівень %d" % bd["level"]), 30)
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.custom_minimum_size = Vector2(0, 0)
	var close := _button("×", func():
		view.selected = ""
		_refresh())
	close.custom_minimum_size = Vector2(60, 50)
	panel_box.add_child(_row([head, close]))
	panel_box.add_child(_label(b["desc"], 20, C_MUTED))

	if bd["build_until"] > 0.0:
		panel_box.add_child(_live(_label("", 24, C_GOLD), func(): return "Будується: ще %s" % G.fmt_time(G.buildings[id]["build_until"] - G.clock)))
		panel_box.add_child(_live(_button("", func(): G.skip_build(id)),
			func(): return "Пришвидшити · %d червінців" % G.skip_cost(id) if G.buildings[id]["build_until"] > 0.0 else "Готово",
			func(): return G.buildings[id]["build_until"] <= 0.0 or G.chervintsi < G.skip_cost(id)))
		return

	if bd["level"] == 0:
		_build_button(id, "Відбудувати" if ty == "stavok" else "Збудувати")
		return

	if b.has("produces"):
		var rname: String = G.RES[b["produces"]]["name"].to_lower()
		panel_box.add_child(_live(_rich(""), func():
			return "Виробляє [b]%.1f %s/год[/b]   ·   готово %d з %d" % [G.building_rate(id), rname, int(G.buildings[id]["ready"]), int(G.ready_cap(id))]))
		var pr: String = b["produces"]
		panel_box.add_child(_live(_rich("", 20), func(): return _stock_line([pr])))
		panel_box.add_child(_live(_button("Зібрати", func(): view.collect_fx(id, G.collect(id))),
			func(): return "Зібрати", func(): return G.buildings[id]["ready"] < 1.0))
		panel_box.add_child(_live(_button("", func(): G.fill_now(id)),
			func():
				var c := G.fill_cost(id)
				if c <= 0:
					return "Наповнити одразу"
				return "Наповнити одразу (+%d) · %d червінців" % [int(G.ready_cap(id) - G.buildings[id]["ready"]), c],
			func(): return G.fill_reason(id) != ""))
	if ty == "hata":
		panel_box.add_child(_label("Ця хата: %d місць. Усього на хуторі: %d людей з %d" % [int(b["housing"][bd["level"] - 1]), G.people.size(), G.housing()], 22))
	if ty == "komora":
		panel_box.add_child(_label("Ця комора: +%d місця для кожного добра. Усього: %d" % [int(b["storage"][bd["level"] - 1]), G.storage()], 22))
		panel_box.add_child(_live(_rich("", 21), _storage_text))
	if ty == "varta":
		panel_box.add_child(_live(_label("", 22), func(): return "Оборона хутора: %d (варта + порох до 10)" % int(G.defense())))

	if ty == "lisopylka":
		panel_box.add_child(_live(_label("", 20), func():
			var cl: Array = G.buildings[id]["cell"]
			var n := G.forest_around(Vector2i(int(cl[0]), int(cl[1])), G.size_of(ty))
			return "Ліс поруч: %d клітинок, швидкість ×%.2f (повна від %d). Корчування поруч зменшить швидкість." % [n, G.forest_mult(id), G.FOREST_FULL]))
	if ty == "kukhnia":
		panel_box.add_child(_live(_rich("", 20), func():
			var f := G.kitchen_flow()
			var parts: Array[String] = []
			for r in f[1]:
				parts.append("%.1f %s" % [f[1][r], G.RES[r]["name"].to_lower()])
			var eat := G.home_count() * G.FOOD_PER_PERSON_H
			var txt := ""
			if G.workers_of_type("kukhnia").is_empty():
				txt = "[color=%s]На кухні нікого: хутір їсть сировину сухом'ятку, лад падає.[/color]" % _hex(C_BAD)
			elif not G.kitchen_has_raw():
				txt = "[color=%s]Нема з чого варити «%s»: бракує %s. Обери іншу страву або збери сировину.[/color]" % [_hex(C_BAD), G.RECIPES[G.kitchen_recipe]["name"], G.kitchen_missing()]
			else:
				txt = "[color=%s]Годує всіх: %d їдців, %.1f харчу/год[/color], бере %s/год" % [_hex(C_GOOD), G.home_count(), eat, " + ".join(parts)]
			var rec: Dictionary = G.RECIPES[G.kitchen_recipe]
			if G.diet != "" and (float(rec["work"]) > 0.0 or int(rec["lad"]) > 0):
				txt += "\n[b]Раціон діє:[/b] %s" % rec["desc"].substr(rec["desc"].find(".") + 2)
			return txt))
		panel_box.add_child(_live(_rich("", 20), func(): return _stock_line(["fish", "grain", "honey", "kharch"])))
		panel_box.add_child(_label("Що варимо:", 20, C_MUTED))
		var rh := HFlowContainer.new()
		rh.add_theme_constant_override("h_separation", 8)
		rh.add_theme_constant_override("v_separation", 8)
		for rk in G.RECIPES:
			var rid: String = rk
			var locked: bool = G.recipe_locked(rk)
			var label: String = G.RECIPES[rk]["name"]
			if locked:
				label += " · " + G.recipe_reason(rk)
			var rb := _button(label, func(): G.set_recipe(rid))
			rb.toggle_mode = true
			rb.button_pressed = G.kitchen_recipe == rk
			rb.disabled = locked
			rb.tooltip_text = G.RECIPES[rk]["desc"]
			rh.add_child(rb)
		panel_box.add_child(rh)
		panel_box.add_child(_label("%s: %s" % [G.RECIPES[G.kitchen_recipe]["name"], G.RECIPES[G.kitchen_recipe]["desc"]], 19, C_MUTED))
	if ty == "zahotivlia" and bd["level"] > 0:
		panel_box.add_child(_live(_rich("", 20), func(): return _stock_line(["fish", "grain", "salt", "pryp"])))
		panel_box.add_child(_live(_rich("", 20), func():
			var r := G.type_rate("zahotivlia")
			var st := "не сушить" if G.zahot_mode == "off" else "сушить [b]%.1f/год[/b]" % r
			var salt_txt := "\nСіль: %d. Тараня із сіллю дає вдвічі більше припасів (чверть солі на рибину)." % int(G.res["salt"]) if G.res["salt"] >= 1.0 else "\nЗ сіллю тараня дає вдвічі більше припасів. Сіль везуть чумаки."
			return "Припасів: [b]%d[/b] · %s. Бере лише з комори.%s" % [int(G.res["pryp"]), st, salt_txt]))
		var zh := HFlowContainer.new()
		zh.add_theme_constant_override("h_separation", 8)
		zh.add_theme_constant_override("v_separation", 8)
		for mk in G.ZAHOT_MODES:
			var mid: String = mk
			var zb := _button(G.ZAHOT_MODES[mk], func(): G.set_zahot_mode(mid))
			zb.toggle_mode = true
			zb.button_pressed = G.zahot_mode == mk
			zb.add_theme_font_size_override("font_size", 19)
			zh.add_child(zb)
		panel_box.add_child(zh)
	if b.get("seasonal", false):
		var sm := G.season_mult(id)
		var stxt := "Сезон: ×%.1f" % sm if G.yield_known() else "Сезон: врожай ще невідомий"
		panel_box.add_child(_label(stxt, 20, C_GOOD if sm > 1.0 and G.yield_known() else (C_BAD if sm < 1.0 and G.yield_known() else C_MUTED)))
	if G.slots(id) > 0:
		var ws: Array = G.workers(id)
		for slot in ["base", "extra"]:
			var cap := G.base_slots(id) if slot == "base" else G.extra_slots(id)
			if cap <= 0:
				continue
			var in_slot: Array = G.workers_in(id, slot)
			var hdr := "Основні місця %d з %d · постійні, без настрою й утоми" % [in_slot.size(), cap] if slot == "base" else "Додаткові місця %d з %d · повинність змінами, звідси йдуть у похід" % [in_slot.size(), cap]
			panel_box.add_child(_label(hdr, 20, C_MUTED))
			panel_box.add_child(_worker_flow(id, in_slot, slot == "extra" or G.extra_slots(id) == 0))
			if slot == "extra":
				panel_box.add_child(_button("Розставити на зміну (найкращі зараз)", func(): G.auto_shift(id)))
		var notes: Array[String] = []
		for p in ws:
			if not G.on_shift(p):
				continue
			var bits: Array[String] = []
			if p["mood"] != "normal":
				bits.append(G.mood_name(p).to_lower())
			if G.fatigue_mult(p, id) < 1.0:
				bits.append("утома ×%.1f" % G.fatigue_mult(p, id))
			if not bits.is_empty():
				notes.append("%s: %s" % [p["name"].get_slice(" ", 0), ", ".join(bits)])
		if not notes.is_empty():
			panel_box.add_child(_label("; ".join(notes), 19, C_MUTED))

	if bd["level"] < 3:
		_build_button(id, "Покращити до %d" % (bd["level"] + 1))


func _worker_flow(id: String, ws: Array, with_add: bool) -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	for p in ws:
		var pid: int = int(p["id"])
		var chip := _button("%s · ×%.1f  ×" % [p["name"].get_slice(" ", 0), G.work_mult(p, id)], func(): G.assign(pid, ""))
		if G.on_shift(p):
			chip.tooltip_text = "%s, змін поспіль: %d. Натисни, щоб зняти з роботи" % [G.mood_name(p), G.streak_for(p, id)]
		else:
			chip.tooltip_text = "Постійний працівник. Натисни, щоб зняти з роботи"
		flow.add_child(chip)
	if with_add and G.workers(id).size() < G.slots(id):
		flow.add_child(_button("+ Поставити людину", func(): _pick_worker(id)))
	return flow


func _build_button(id: String, verb: String) -> void:
	var cost := G.build_cost(id)
	var t := G.fmt_time(G.build_time(id))
	panel_box.add_child(_live(_button("", func(): G.start_build(id)),
		func(): return "%s · %d тал.%s · %s" % [verb, cost, (" · %d дерева" % G.build_wood(id)) if G.build_wood(id) > 0 else "", t],
		func(): return G.build_block_reason(id) != ""))
	panel_box.add_child(_live(_label("", 20, C_BAD), func(): return G.build_block_reason(id)))
	panel_box.add_child(_live(_rich("", 19), func(): return "У тебе: [b]%d[/b] тал., [b]%d[/b] дерева" % [G.talers, int(G.res["wood"])]))


func _pick_worker(id: String) -> void:
	var choices: Array = []
	for p in G.people:
		if p["away"] or p["job"] == id or p["kind"] == "vorozhka":
			continue
		var pid: int = int(p["id"])
		var m := G.work_mult(p, id)
		var where: String = "без роботи" if p["job"] == "" else "зараз: " + G.B(p["job"])["name"].to_lower()
		var parts: Array[String] = []
		var to_base := G.slot_for(p, id) == "base"
		parts.append("на основне" if to_base else "на додаткове")
		if G.trait_mult(p, id) != 1.0:
			parts.append("риси ×%.2f" % G.trait_mult(p, id))
		if not to_base:
			parts.append("%s ×%.2f" % [G.mood_name(p).to_lower(), G.mood_mult(p)])
			if G.fatigue_mult(p, id) < 1.0:
				parts.append("утома ×%.1f" % G.fatigue_mult(p, id))
		if G.family_mult(p) < 1.0:
			parts.append("%s ×%.1f" % ["жалоба" if G.grieving(p) else "чекає своїх", G.family_mult(p)])
		choices.append({"text": "%s · разом ×%.1f\n%s · %s" % [p["name"], m, ", ".join(parts), where], "cb": func(): G.assign(pid, id)})
	choices.append({"text": "Скасувати", "cb": func(): pass})
	show_dialog("Хто піде: %s" % G.B(id)["name"].to_lower(),
		"На основному місці важать лише риси. На додатковому ще й настрій зміни та утома: хто кілька змін поспіль на одній роботі, той утомлюється.", choices, true)


# ================= Завдання =================

func _goal_card(box: VBoxContainer, compact: bool) -> void:
	var g = G.current_goal()
	if g == null:
		box.add_child(_title("Усі завдання виконано", 28))
		box.add_child(_label("Далі хутір і товариство — у твоїх руках.", 22, C_MUTED))
		return
	box.add_child(_label("ЗАВДАННЯ", 18, C_MUTED, false))
	box.add_child(_title(g["title"], 28))
	var q := _label("«%s»  — старий Сірко" % g["sirko"], 21, Color("#d9c189"))
	q.add_theme_font_override("font", serif)
	box.add_child(q)
	var rw: Dictionary = g.get("reward", {})
	var parts: Array[String] = []
	if rw.has("talers"): parts.append("%d тал." % int(rw["talers"]))
	if rw.has("chervintsi"): parts.append("%d червінців" % int(rw["chervintsi"]))
	if rw.has("vplyv"): parts.append("вплив +%d" % int(rw["vplyv"]))
	box.add_child(_live(_label("", 22), func():
		var pr := G.goal_progress(g)
		return "Виконано %d / %d    ·    нагорода: %s" % [pr[0], pr[1], ", ".join(parts)]))
	box.add_child(_live(_button("Забрати нагороду", func(): G.claim_goal()), Callable(), func(): return not G.goal_done()))
	if compact:
		box.add_child(_live(_label("", 19, C_MUTED), func():
			if not G.any_on_shift():
				return "Торкнись будівлі, щоб керувати нею."
			return "Нова зміна через %s: на додаткових місцях зміниться настрій." % G.fmt_time(G.shift_end - G.clock)))


## Усі точки, де витрачаються червінці (цифри беруться з гри, щоб не розійтися з балансом).
func _chervintsi_uses() -> String:
	var k: Array = G.KHAR_COSTS
	var lines: Array[String] = [
		"• пришвидшити будову — по червінцю за кожні %d хвилин;" % int(G.SKIP_MIN_PER_CHERVINETS),
		"• наповнити ставок, поле чи пасіку одразу — по %d за годину роботи;" % int(G.FILL_CHERV_PER_H),
		"• покликати характерника, щоб переробив землю, — уперше %d, далі %d, %d і дорожче;" % [int(k[0]), int(k[1]), int(k[2])],
		"• покликати на ярмарку інших охочих до роботи — %d;" % G.REROLL_COST,
		"• прийняти ворожку з-за Дніпра — %d, та вона не до кожного йде." % int(G.PLACES["vorozhka"]["cost"]),
	]
	return "\n".join(lines)


func _goals_sheet() -> void:
	sheet_box.add_child(_title("Завдання", 36))
	_goal_card(sheet_box, false)
	sheet_box.add_child(HSeparator.new())
	sheet_box.add_child(_title("Великі справи", 30))
	for d in G.DEEDS:
		var did: String = d["id"]
		var dd: Dictionary = d
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _style(Color("#3a2e21"), C_LINE, 10, 18, 14))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		card.add_child(v)
		v.add_child(_title(d["title"], 24, C_TEXT))
		v.add_child(_label(d["desc"], 20, C_MUTED))
		var rw: Dictionary = d.get("reward", {})
		var rp: Array[String] = []
		if rw.has("talers"): rp.append("%d тал." % int(rw["talers"]))
		if rw.has("chervintsi"): rp.append("%d червінців" % int(rw["chervintsi"]))
		if rw.has("vplyv"): rp.append("вплив +%d" % int(rw["vplyv"]))
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 14)
		bar.add_theme_stylebox_override("background", _style(Color("#1e1710"), C_LINE, 6, 0, 0))
		bar.add_theme_stylebox_override("fill", _style(Color("#a8843e"), Color.TRANSPARENT, 6, 0, 0))
		v.add_child(_live(bar, Callable()))
		v.add_child(_live(_label("", 20), func():
			var pr := G.deed_progress(dd)
			bar.max_value = pr[1]
			bar.value = pr[0]
			if G.deeds_claimed.has(did):
				return "Звершено"
			return "%d / %d   ·   нагорода: %s" % [pr[0], pr[1], ", ".join(rp)]))
		if not G.deeds_claimed.has(did):
			v.add_child(_live(_button("Забрати нагороду", func(): G.claim_deed(did)), Callable(), func(): return not G.deed_done(dd)))
		sheet_box.add_child(card)
	sheet_box.add_child(HSeparator.new())
	sheet_box.add_child(_title("Виконано", 26))
	for i in G.goal_index:
		sheet_box.add_child(_label("•  " + G.GOALS[i]["title"], 22, C_MUTED))
	if G.goal_index == 0:
		sheet_box.add_child(_label("Поки нічого.", 22, C_MUTED))
	sheet_box.add_child(HSeparator.new())
	sheet_box.add_child(_title("На що йдуть червінці", 28))
	sheet_box.add_child(_live(_label("", 22), func(): return "Зараз у скрині: %d червінців" % G.chervintsi))
	sheet_box.add_child(_label(_chervintsi_uses(), 20))
	sheet_box.add_child(_label("Нові червінці дають завдання Сірка, великі справи й деякі події.", 19, C_MUTED))
	sheet_box.add_child(HSeparator.new())
	var mus := _button("Музика: " + ("грає" if Snd.music_on else "вимкнена"), func():
		Snd.set_music(not Snd.music_on)
		_refresh())
	var snd := _button("Звуки: " + ("увімкнені" if Snd.sfx_on else "вимкнені"), func():
		Snd.set_sfx(not Snd.sfx_on)
		_refresh())
	mus.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	snd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet_box.add_child(_row([mus, snd]))
	if DEBUG_UI: sheet_box.add_child(_label("Для тестів: кнопка «Тест» угорі праворуч відкриває меню — швидкість часу, гроші, червінці, ресурси, люди, події й бої.", 19, C_MUTED))
	sheet_box.add_child(_button("Почати гру спочатку", func():
		show_dialog("Почати спочатку?", "Увесь поступ хутора буде втрачено.", [
			{"text": "Так, спочатку", "cb": func():
				G.reset_save()
				view.selected = ""
				view.placing = ""
				tab = "khutir"
				_refresh()},
			{"text": "Ні", "cb": func(): pass}], true)))


# ================= Люди =================

func _people_sheet() -> void:
	sheet_box.add_child(_title("Люди хутора: %d з %d" % [G.people.size(), G.housing()], 34))
	sheet_box.add_child(_live(_rich("", 22), func():
		var eat := G.home_count() * G.FOOD_PER_PERSON_H
		var prod: float = G.kitchen_flow()[0]
		var col := _hex(C_GOOD) if prod >= eat else _hex(C_BAD)
		var lines: Array[String] = ["Лад: [b]%d[/b] (робота ×%.2f)" % [int(G.lad), G.lad_mult()]]
		for e in G.lad_explain():
			lines.append("[color=%s]• %s[/color]" % [_hex(C_GOOD) if e[1] else _hex(C_BAD), e[0]])
		if not G.lad_history.is_empty():
			var hist: Array[String] = []
			for hh in G.lad_history:
				hist.append("%s %+d" % [hh[0], int(hh[1])])
			lines.append("[color=%s]Нещодавно: %s[/color]" % [_hex(C_MUTED), ", ".join(hist)])
		lines.append("Харч: їдять [b]%.1f/год[/b], кухня варить [color=%s][b]%.1f/год[/b][/color]" % [eat, col, prod])
		lines.append("Наймитів: %d, платня %d тал. на добу" % [G.naimyt_count(), int(G.naimyt_count() * G.WAGE_PER_DAY)])
		return "\n".join(lines)))
	sheet_box.add_child(_live(_rich("", 20), func(): return _stock_line(["honey"])))
	sheet_box.add_child(_live(_button("", func(): G.feast()),
		func(): return "Влаштувати гуляння (лад +%d) · %d тал., %d меду" % [int(G.FEAST_LAD), G.FEAST_COST_TALERS, G.FEAST_COST_HONEY],
		func(): return G.feast_reason() != ""))
	sheet_box.add_child(_live(_label("", 19, C_MUTED), func(): return G.feast_reason()))
	sheet_box.add_child(HSeparator.new())
	sheet_box.add_child(_title("Найняти людей", 28))
	_hire_block(sheet_box, 3)
	sheet_box.add_child(_label("Ще люди: козак із Січі (мапа → Січ, зі звання «Господар»), свати в округу (кнопка «Весілля…» у картці), а інколи хтось приходить сам.", 18, C_MUTED))
	sheet_box.add_child(HSeparator.new())
	sheet_box.add_child(_type_legend())
	var pgrid := GridContainer.new()
	pgrid.columns = 2
	pgrid.add_theme_constant_override("h_separation", 14)
	pgrid.add_theme_constant_override("v_separation", 14)
	pgrid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet_box.add_child(pgrid)
	for p in G.people:
		var card := PanelContainer.new()
		var tcol: Color = TYPE_COL[G.person_type(p)]
		var cst := _style(Color("#3a2e21"), tcol, 10, 14, 12, 2)
		cst.border_width_left = 8
		card.add_theme_stylebox_override("panel", cst)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 14)
		card.add_child(hb)
		hb.add_child(_portrait(p, 104))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(v)
		var name_l := _title(p["name"], 26, C_TEXT)
		v.add_child(name_l)
		var status: String = "у поході" if p["away"] else ("робота: " + G.B(p["job"])["name"].to_lower() if p["job"] != "" else "без роботи")
		if G.is_sick(p):
			status += " · [хворіє ще %s]" % G.fmt_time(float(p["sick_until"]) - G.clock)
		if p["kind"] == "vorozhka":
			v.add_child(_label("ворожка · не працює", 20, C_MUTED))
			var vd := _label(G.PLACES["vorozhka"]["desc"], 20, Color("#d9c189"))
			vd.add_theme_font_override("font", serif)
			v.add_child(vd)
			var vh := _label(G.lyho_hint(), 19, Color("#d9c189"))
			vh.add_theme_font_override("font", serif)
			v.add_child(vh)
			_unwrap_width(v)
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pgrid.add_child(card)
			continue
		v.add_child(_label("%s · %s" % [G.kind_name(p["kind"], p.get("sex", "m")), status], 20, C_MUTED))
		var sp = G.spouse_of(p)
		if sp != null:
			var who := "Дружина" if p.get("sex", "m") == "m" else "Чоловік"
			var fam := "%s: %s" % [who, "ти" if sp["kind"] == "hero" else sp["name"]]
			if G.spouse_away(p):
				fam += " · [color=%s]чекає з дороги, робота ×%.1f[/color]" % [_hex(C_BAD), G.MISSING_MULT]
			v.add_child(_rich(fam, 20))
		if G.grieving(p):
			v.add_child(_rich("[color=%s]У жалобі ще %s: робота ×%.1f[/color]" % [_hex(C_BAD), G.fmt_time(float(p["grief_until"]) - G.clock), G.GRIEF_MULT], 20))
		if not p["away"] and p["job"] != "" and not G.on_shift(p):
			v.add_child(_label("Постійний працівник: без настрою дня й утоми", 20, C_MUTED))
		if not p["away"] and (p["job"] == "" or G.on_shift(p)):
			var md: Dictionary = G.MOODS[p["mood"]]
			var mood_col := _hex(C_GOOD) if float(md["mult"]) > 1.0 else (_hex(C_BAD) if float(md["mult"]) < 1.0 else _hex(C_TEXT))
			var line := "Цієї зміни: [color=%s][b]%s[/b][/color]" % [mood_col, md["name"]]
			if md["desc"] != "":
				line += " — " + md["desc"]
			if p["job"] != "" and G.fatigue_mult(p, p["job"]) < 1.0:
				line += "\n[color=%s]Утома: %d-та зміна поспіль на цій роботі (×%.1f)[/color]" % [_hex(C_BAD), G.streak_for(p, p["job"]), G.fatigue_mult(p, p["job"])]
			v.add_child(_rich(line, 20))
		for t in p["traits"]:
			v.add_child(_rich("[b]%s[/b] — %s" % [G.trait_name(t, p), G.TRAITS[t]["desc"]], 20))
		var pid: int = int(p["id"])
		var btns: Array = []
		if p["job"] != "" and not p["away"]:
			btns.append(_button("Зняти з роботи", func(): G.assign(pid, "")))
		if G.is_single(p) and not p["away"]:
			btns.append(_button("Весілля…", func(): _open_wedding(pid)))
		if not btns.is_empty():
			v.add_child(_row(btns))
		_unwrap_width(v)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pgrid.add_child(card)


# ================= Мапа =================

## Вкладка «Мапа»: панель під мапою показує вибране місце. Блоки пишуть у mbox (= panel_box).
var mbox: VBoxContainer


func _map_road() -> void:
	# Походи в дорозі
	if not G.expeditions.is_empty():
		mbox.add_child(HSeparator.new())
		mbox.add_child(_title("У дорозі", 28))
		for e in G.expeditions:
			var eid: int = int(e["id"])
			mbox.add_child(_live(_label("", 22), func():
				var ex = G.expedition_by_id(eid)
				if ex == null:
					return "Повернулися."
				var nm: String = G.ROUTES[ex.get("route", "solonyi")]["name"] if ex["kind"] == "trade" else G.PLACES["pokhid"]["name"]
				if ex["waiting"]:
					return "%s: гонець чекає твого рішення!" % nm
				return "%s: повернуться за %s" % [nm, G.fmt_time(ex["end"] - G.clock)]))



func _map_yarmarok() -> void:
	# Ярмарок
	mbox.add_child(_label(G.PLACES["yarmarok"]["desc"], 20, C_MUTED))
	# по рядку на добро: назва й запас ліворуч, «−10» і «+10» праворуч (вміщається в бічну панель)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	for r in G.RES:
		if not G.RES[r].get("trade", true):
			continue
		var rid: String = r
		var info := _live(_rich("", 19), func(): return "[b]%s[/b]\n[color=%s]є %d · по %s[/color]" % [G.RES[rid]["name"], _hex(C_MUTED), int(G.res[rid]), str(G.sell_price(rid))])
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(info)
		var sb := _button("Продати 10", func(): G.sell(rid, 10))
		var bb := _button("Купити 10 · %d" % (G.buy_price(rid) * 10), func(): G.buy(rid, 10))
		for x in [sb, bb]:
			x.add_theme_font_size_override("font_size", 17)
			x.custom_minimum_size = Vector2(0, 46)
		grid.add_child(_live(sb, Callable(), func(): return G.res[rid] < 1.0))
		grid.add_child(_live(bb, Callable(), func(): return G.talers < G.buy_price(rid) or G.res[rid] >= G.storage()))
	mbox.add_child(grid)
	mbox.add_child(_live(_button("Купити 10 припасів · %d тал." % (G.buy_price("pryp") * 10), func(): G.buy("pryp", 10)), Callable(),
		func(): return G.talers < G.buy_price("pryp") or G.res["pryp"] >= G.storage()))
	_hire_block(mbox, 1)



## Охочі до роботи: на ярмарку стовпчиком, у «Людях» — по кілька в ряд.
func _hire_block(box: VBoxContainer, columns: int) -> void:
	box.add_child(_live(_rich("", 21), func():
		var free := G.free_housing()
		return "Охочі до роботи · наймит бере %d тал. на добу · вільних місць у хаті: [color=%s][b]%d[/b][/color]" % [
			int(G.WAGE_PER_DAY), _hex(C_GOOD) if free > 0 else _hex(C_BAD), free]))
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cands: Array = G.market["candidates"]
	for i in cands.size():
		var c: Dictionary = cands[i]
		var ci: int = i
		var tr: Array[String] = []
		for t in c["traits"]:
			tr.append("%s (%s)" % [G.trait_name(t, c), G.TRAITS[t]["desc"]])
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ch := HBoxContainer.new()
		ch.add_theme_constant_override("separation", 12)
		ch.add_child(_portrait(c, 72))
		var ctext := _rich("[b]%s[/b] · %s\n%s" % [c["name"], G.kind_name("naimyt", c.get("sex", "m")), "; ".join(tr)], 19)
		ctext.custom_minimum_size.x = 0
		ctext.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ch.add_child(ctext)
		v.add_child(ch)
		v.add_child(_live(_button("Найняти · %d тал." % G.HIRE_COST, func(): G.hire(ci)), Callable(),
			func(): return G.talers < G.HIRE_COST or G.free_housing() <= 0))
		grid.add_child(v)
	box.add_child(grid)
	if cands.is_empty():
		box.add_child(_label("Сьогодні охочих нема. Нові прийдуть завтра.", 19, C_MUTED))
	if G.free_housing() <= 0:
		box.add_child(_label("У хаті немає місця. Розбудуй хату або постав ще одну.", 19, C_BAD))
	box.add_child(_live(_button("Покликати інших · %d червінці" % G.REROLL_COST, func(): G.reroll_market()), Callable(), func(): return G.chervintsi < G.REROLL_COST))


func _map_vorozhka() -> void:
	# Ворожка
	var vz: Dictionary = G.PLACES["vorozhka"]
	var vdesc := _label(vz["desc"], 20, Color("#d9c189"))
	vdesc.add_theme_font_override("font", serif)
	mbox.add_child(vdesc)
	mbox.add_child(_label("Не працює, але на початку кожного сезону передбачає врожай. Займає місце в хаті.", 20, C_MUTED))
	if G.has_vorozhka():
		mbox.add_child(_label("Вона вже живе на твоєму хуторі.", 20, C_MUTED))
		var hint := _label(G.lyho_hint(), 20, Color("#d9c189"))
		hint.add_theme_font_override("font", serif)
		mbox.add_child(hint)
	else:
		mbox.add_child(_live(_button("Прийняти ворожку · %d червінців" % int(vz["cost"]), func(): G.buy_vorozhka()), Callable(),
			func(): return G.chervintsi < int(vz["cost"]) or G.free_housing() <= 0))



func _map_sich() -> void:
	# Січ
	mbox.add_child(_label(G.PLACES["sich"]["desc"], 20, C_MUTED))
	mbox.add_child(_live(_rich("", 20), func(): return "Є: [b]%d[/b] тал., " % G.talers + _stock_line(["powder", "honey"]).replace("[color=%s]У коморі:[/color] " % _hex(C_MUTED), "")))
	for what in G.DONATE:
		var w: String = what
		var amount: int = G.DONATE[w][0]
		var gain: int = G.DONATE[w][1]
		var label := ("%d талерів" % amount) if w == "talers" else ("%d %s" % [amount, G.RES[w]["name"].to_lower()])
		mbox.add_child(_live(_button("Внести %s → вплив +%d" % [label, gain], func(): G.donate(w)), Callable(),
			func(): return (G.talers < amount) if w == "talers" else (G.res[w] < amount)))
	mbox.add_child(_live(_button("Покликати козака на хутір · %d тал." % G.KOZAK_COST, func(): G.call_kozak()), Callable(),
		func(): return G.talers < G.KOZAK_COST or G.free_housing() <= 0 or G.rank_index() < 1))
	if G.rank_index() < 1:
		mbox.add_child(_label("Козаки йдуть лише до господарів (вплив 30).", 20, C_MUTED))
	mbox.add_child(HSeparator.new())
	_map_rada()


## Коротко про раду в панелі Січі на мапі; повний екран — кнопкою.
func _map_rada() -> void:
	var P: Dictionary = G.SICH["parties"]
	mbox.add_child(_title("Рада й вибори кошового", 28))
	var kid: String = G.posts.get("kosh", "")
	mbox.add_child(_rich("Кошовий: [b]%s[/b] · [color=%s]%s[/color]" % [G.holder_name(kid).capitalize() if kid == "player" else G.holder_name(kid),
		P[G.kosh_party]["color"], P[G.kosh_party]["short"]], 20))
	mbox.add_child(_live(_rich("", 20), func():
		if G.phase() == "campaign":
			return "[color=%s]Кампанія![/color] Рада через [b]%s[/b]" % [_hex(C_GOLD), G.fmt_time(G.election_at - G.clock)]
		return "Висування через [b]%s[/b]" % G.fmt_time(G.election_at - G.CAMPAIGN_H * 3600.0 - G.clock)))
	var mine := G.player_posts()
	if not mine.is_empty():
		var names: Array[String] = []
		for p in mine:
			names.append(G.SICH["posts"][p]["name"].to_lower())
		mbox.add_child(_rich("[color=%s]Твої посади: %s[/color]" % [_hex(C_GOOD), ", ".join(names)], 20))
	mbox.add_child(_rich("Честь: [b]%d[/b]" % int(G.honor), 20))
	mbox.add_child(_button("Відкрити раду", func(): _set_tab("rada")))


# ================= Екран ради =================

func _rada_col(title: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.custom_minimum_size = Vector2(380, 0)
	v.add_child(_title(title, 28))
	return v


func _party_tag(party: String) -> String:
	var P: Dictionary = G.SICH["parties"]
	return "[color=%s]%s[/color]" % [P[party]["color"], P[party]["short"]]


func _rada_sheet() -> void:
	var P: Dictionary = G.SICH["parties"]
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	var ttl := _title("Рада Війська Запорозького", 32)
	ttl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(ttl)
	head.add_child(_button("← До мапи", func(): _set_tab("map")))
	sheet_box.add_child(head)
	sheet_box.add_child(_live(_rich("", 21), func():
		var ph := ""
		if G.phase() == "campaign":
			ph = "[color=%s][b]Кампанія[/b][/color] · рада через %s" % [_hex(C_GOLD), G.fmt_time(G.election_at - G.clock)]
		else:
			ph = "Між виборами · висування через %s" % G.fmt_time(G.election_at - G.CAMPAIGN_H * 3600.0 - G.clock)
		var role := ""
		match G.stance["kind"]:
			"self": role = "ти кандидат від «%s»" % G.party_name(G.my_party)
			"sponsor": role = "фінансуєш %s (%d тал., угода: %s)" % [G.holder_name(G.stance["cand"]), int(G.stance["paid"]), G.SICH["deals"][G.stance["deal"]]["name"]]
			"endorse": role = "підтримуєш %s" % G.holder_name(G.stance["cand"])
			_: role = "ще не обрав роль" if G.nominated else "—"
		return "%s    Честь: [b]%d[/b] (агітація ×%.2f)    Твоя роль: %s" % [ph, int(G.honor), G.honor_mult(), role]))
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 22)
	sheet_box.add_child(cols)
	var c1 := _rada_col("Старшина")
	var c2 := _rada_col("Кандидати")
	var c3 := _rada_col("Курені")
	cols.add_child(c1)
	cols.add_child(c2)
	cols.add_child(c3)
	_rada_posts(c1)
	_rada_candidates(c2)
	_rada_kurens(c3)
	var dbg := _row([_button("Висування зараз (тест)", func():
		G.election_at = G.clock + G.CAMPAIGN_H * 3600.0
		G.nominate()), _button("Рада зараз (тест)", func(): G.hold_election())])
	if DEBUG_UI:
		sheet_box.add_child(dbg)


func _rada_posts(col: VBoxContainer) -> void:
	for p in G.POSTS:
		var pid: String = p
		var info: Dictionary = G.SICH["posts"][p]
		var holder: String = G.posts.get(p, "")
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 3)
		var who := G.holder_name(holder) if holder != "" else "—"
		var tag := ""
		var n = G.npc_by_id(holder)
		if n != null:
			tag = " · " + _party_tag(n["party"]) + " · " + G.SICH["traits"][n["trait"]]["name"]
		var mine: bool = holder == "player"
		box.add_child(_rich("[b]%s[/b]: %s%s" % [info["name"], ("[color=%s]ти[/color]" % _hex(C_GOOD)) if mine else who, tag], 19))
		box.add_child(_label(info["power"], 16, C_MUTED))
		if mine and p == "skarb":
			box.add_child(_button("Взяти з казни %d тал. (ризик)" % G.TREASURY_TAKE, func(): G.take_treasury()))
		elif not mine and p != "kosh" and not G.is_kosh:
			box.add_child(_live(_button("Купити посаду · %d тал." % G.buy_post_price(p), func(): G.buy_post(pid)), Callable(),
				func(): return G.buy_post_reason(pid) != ""))
			box.add_child(_live(_label("", 15, C_MUTED), func():
				var r := G.buy_post_reason(pid)
				return r if not r.begins_with("Треба") else ""))
		col.add_child(box)
	if G.is_kosh:
		col.add_child(HSeparator.new())
		col.add_child(_title("Наказ кошового", 24))
		col.add_child(_live(_label("", 17, C_MUTED), func():
			var r := G.decree_reason()
			if G.decree["id"] != "" and G.clock < float(G.decree["until"]):
				return "Діє: %s" % G.SICH["decrees"][G.decree["id"]]["name"]
			return r if r != "" else "Раз на сезон можна видати наказ."))
		for d in G.SICH["decrees"]:
			var did: String = d
			col.add_child(_live(_button("%s — %s" % [G.SICH["decrees"][d]["name"], G.SICH["decrees"][d]["desc"]], func(): G.issue_decree(did)),
				Callable(), func(): return G.decree_reason() != ""))


func _rada_candidates(col: VBoxContainer) -> void:
	var P: Dictionary = G.SICH["parties"]
	var pysar := G.has_post("pysar")
	if not G.nominated:
		col.add_child(_label("Кандидатів висувають за два тижні до ради. Поки що курені схиляються до партій:", 18, C_MUTED))
		var t := G.party_tally()
		var lines: Array[String] = []
		for p in ["volia", "korona", "porta", "moskva", "none"]:
			if int(t[p]) > 0:
				lines.append("%s — %d козаків" % [_party_tag(p), int(t[p])])
		col.add_child(_rich("\n".join(lines), 19))
		col.add_child(_label("Якщо хочеш балотуватися сам — обери свою партію заздалегідь:", 18, C_MUTED))
	else:
		var t := G.tally()
		var bar := HBoxContainer.new()
		bar.add_theme_constant_override("separation", 2)
		bar.custom_minimum_size = Vector2(0, 16)
		for c in G.candidates + [""]:
			if int(t.get(c, 0)) <= 0:
				continue
			var seg := ColorRect.new()
			seg.color = Color(P[G.cand_party(c)]["color"]) if c != "" else Color(P["none"]["color"])
			seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			seg.size_flags_stretch_ratio = float(t[c])
			bar.add_child(seg)
		col.add_child(_label("Якби рада була сьогодні:", 17, C_MUTED))
		col.add_child(bar)
		for c in G.candidates:
			var cid: String = c
			var card := VBoxContainer.new()
			card.add_theme_constant_override("separation", 4)
			var mark := " ← твій" if G.ally() == c else ""
			if c == "player":
				card.add_child(_rich("[b]Ти[/b] · %s · %d козаків%s" % [_party_tag(G.my_party), int(t.get(c, 0)), mark], 19))
			else:
				var n: Dictionary = G.npc_by_id(c)
				var funds := (" · каса %d" % int(n["funds"])) if pysar else ""
				card.add_child(_rich("[b]%s[/b] · %s · %s · %d козаків%s%s" % [n["name"], _party_tag(n["party"]), G.SICH["traits"][n["trait"]]["name"],
					int(t.get(c, 0)), funds, mark], 19))
				card.add_child(_label(G.SICH["traits"][n["trait"]]["desc"] + ("  Ставлення до тебе: %d." % int(n["rel"])), 15, C_MUTED))
				if G.stance["kind"] == "none" or (G.stance["kind"] == "sponsor" and G.stance["cand"] == c):
					var row: Array = []
					for amt in [50, 150]:
						var a: int = amt
						var b := _button("Фінансувати %d" % a, func(): _sponsor_dialog(cid, a))
						b.add_theme_font_size_override("font_size", 15)
						b.custom_minimum_size = Vector2(0, 42)
						b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
						row.append(_live(b, Callable(), func(): return G.sponsor_reason(cid, a) != ""))
					if G.stance["kind"] == "none":
						var e := _button("Підтримати · %d вп." % G.ENDORSE_VPLYV, func(): G.endorse(cid))
						e.add_theme_font_size_override("font_size", 15)
						e.custom_minimum_size = Vector2(0, 42)
						e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
						row.append(_live(e, Callable(), func(): return G.endorse_reason(cid) != ""))
					card.add_child(_row(row))
			col.add_child(card)
	# власне висування
	var sides: Array = []
	for p in ["volia", "korona", "porta"]:
		var pid: String = p
		var b := _button(P[p]["short"], func(): G.set_my_party(pid))
		b.toggle_mode = true
		b.button_pressed = G.my_party == p
		b.disabled = G.candidate
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sides.append(b)
	col.add_child(_row(sides))
	if not G.candidate:
		col.add_child(_live(_button("Висунутися в кошові самому", func(): G.become_candidate()), Callable(), func(): return G.candidate_reason() != ""))
		col.add_child(_live(_label("", 16, C_MUTED), func(): return G.candidate_reason()))


func _sponsor_dialog(cid: String, amount: int) -> void:
	var n: Dictionary = G.npc_by_id(cid)
	if G.stance["kind"] == "sponsor":
		G.sponsor(cid, amount, G.stance["deal"])
		return
	var choices: Array = []
	for d in G.SICH["deals"]:
		var did: String = d
		var dn: String = G.SICH["deals"][d]["name"]
		choices.append({"text": "%s — %s" % [dn.left(1).to_upper() + dn.substr(1), G.SICH["deals"][d]["desc"]], "cb": func(): G.sponsor(cid, amount, did)})
	show_dialog("Угода: %s" % n["name"], "Ти даєш %d тал. на кампанію. Що він пообіцяє натомість, якщо переможе?\n\n[i]%s[/i]" % [amount, G.SICH["traits"][n["trait"]]["desc"]], choices, true)


func _rada_kurens(col: VBoxContainer) -> void:
	var P: Dictionary = G.SICH["parties"]
	var pysar := G.has_post("pysar")
	col.add_child(_label("Агітувати — %d впливу (+%d). Пригостити — %d тал. і %d меду (+%d). Підкупити отамана — %d тал. (+%d, ризик %d%%). Пообіцяти посаду (+%d) — лише кандидат. Раз на добу на курінь; сила × честь." % [
		G.AGITATE_VPLYV, G.AGITATE_SHIFT, G.TREAT_TALERS, G.TREAT_HONEY, G.TREAT_SHIFT, G.BRIBE_TALERS, G.BRIBE_SHIFT,
		int(G.BRIBE_RISK * (50 if pysar else 100)), G.PROMISE_SHIFT], 15, C_MUTED))
	for k in G.kurens:
		var kid: String = k["id"]
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 3)
		box.add_child(_live(_rich("", 18), func():
			var kk = G.kuren_by_id(kid)
			var side := ""
			if G.nominated:
				side = "→ %s" % G.holder_name(kk["cand"]) if kk["cand"] != "" else "вагається"
				if kk["cand"] != "":
					side = "[color=%s]%s[/color]" % [P[G.cand_party(kk["cand"])]["color"], side]
			else:
				side = _party_tag(kk["party"])
			var st := ""
			if pysar:
				st = " (%d)" % int(kk["strength"])
			elif int(kk["strength"]) > 0:
				st = " · " + ("твердо" if int(kk["strength"]) >= 60 else ("помірно" if int(kk["strength"]) >= 30 else "хитко"))
			var pr := " · [color=%s]обіцяно посаду[/color]" % _hex(C_GOLD) if kk.get("promise", false) else ""
			return "[b]%s[/b] · %d коз. · %s%s%s" % [kk["name"], int(kk["kozaks"]), side, st, pr]))
		if G.nominated:
			var grid := GridContainer.new()
			grid.columns = 4
			grid.add_theme_constant_override("h_separation", 4)
			for m in ["talk", "treat", "bribe", "promise"]:
				var mode: String = m
				var b := _button({"talk": "Агіт.", "treat": "Пригост.", "bribe": "Підкуп", "promise": "Обіцянка"}[m], func():
					var r := G.sway(kid, mode)
					if r != "" and mode != "bribe":
						_show_toast(r))
				b.add_theme_font_size_override("font_size", 14)
				b.custom_minimum_size = Vector2(0, 38)
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				b.tooltip_text = G.SWAY[m]
				grid.add_child(_live(b, Callable(), func(): return G.sway_reason(kid, mode) != ""))
			grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			box.add_child(grid)
			box.add_child(_live(_label("", 14, C_MUTED), func():
				var r := G.sway_reason(kid, "talk")
				return r if r.begins_with("Курінь") or r.begins_with("Спершу") else ""))
		col.add_child(box)


func _appoint_next() -> void:
	if G.pending_appoint.is_empty():
		return
	var p: String = G.pending_appoint[0]
	var choices: Array = []
	for who in G.appoint_options():
		var w: String = who
		var label := G.holder_name(w)
		if w.begins_with("otaman:"):
			label += " — обіцяно!"
		else:
			var n: Dictionary = G.npc_by_id(w)
			label += " · %s · %s" % [G.SICH["parties"][n["party"]]["short"], G.SICH["traits"][n["trait"]]["name"]]
		choices.append({"text": label, "cb": func():
			G.appoint(p, w)
			_appoint_next()})
	var promised := 0
	for k in G.kurens:
		if k.get("promise", false):
			promised += 1
	show_dialog("Призначити: %s" % G.SICH["posts"][p]["name"].to_lower(),
		"%s\n\nЛишилось роздати посад: %d. Обіцяно отаманам: %d — хто не отримає, той запам'ятає." % [G.SICH["posts"][p]["power"], G.pending_appoint.size(), promised], choices)


func _show_pevent(id: String) -> void:
	var ev := G.pevent_text(id)
	if ev["choices"].is_empty():
		return
	Snd.play("event")
	var choices: Array = []
	for c in ev["choices"]:
		var cid: String = c[1]
		choices.append({"text": c[0], "cb": func():
			var r := G.resolve_pevent(id, cid)
			show_dialog(ev["title"], r, [{"text": "Далі", "cb": func(): pass}])})
	show_dialog(ev["title"], ev["text"], choices)


func _choose_post() -> void:
	var choices: Array = []
	for p in G.POSTS:
		if p == "kosh":
			continue
		var pid: String = p
		choices.append({"text": "%s — %s" % [G.SICH["posts"][p]["name"], G.SICH["posts"][p]["power"]], "cb": func(): G.take_post(pid)})
	show_dialog("Обери посаду", "Кошовий дотримав слова. Яку посаду береш?", choices)


func _routes_block(only: String = "") -> void:
	mbox.add_child(_title("Чумацькі шляхи", 30))
	mbox.add_child(_label("Валка везе добро далеко, де за нього дають більше, і вертається із сіллю. Беруть людей без роботи чи з додаткових місць і припаси в дорогу. На митницях вирішуєш ти: платити, дати хабар чи йти манівцями.", 20, C_MUTED))
	var n_lbl := _live(_label("", 24, C_TEXT, false), func(): return "У валці людей: %d" % trade_n)
	var minus := _button("−", func():
		trade_n = maxi(1, trade_n - 1)
		_tick_live())
	var plus := _button("+", func():
		trade_n = mini(G.people.size(), trade_n + 1)
		_tick_live())
	minus.custom_minimum_size = Vector2(70, 60)
	plus.custom_minimum_size = Vector2(70, 60)
	mbox.add_child(_row([minus, n_lbl, plus]))
	mbox.add_child(_live(_rich("", 21), func():
		var can := G.free_people().filter(func(p): return G.can_go(p)).size()
		return "Можуть піти: [b]%d[/b] · припасів є [b]%d[/b] · солі в коморі %d" % [can, int(G.res["pryp"]), int(G.res["salt"])]))
	for rk in G.ROUTES:
		if only != "" and rk != only:
			continue
		var route: String = rk
		var rt: Dictionary = G.ROUTES[rk]
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 6)
		box.add_child(_rich("[b]%s[/b] · %s · %d год · митниць: %d" % [rt["name"], rt["to"], int(rt["hours"]), rt["customs"].size()], 23))
		box.add_child(_label(rt["desc"], 19, C_MUTED))
		box.add_child(_live(_rich("", 20), func():
			var rr := G.route_reason(route)
			if rr != "":
				return "[color=%s]%s[/color]" % [_hex(C_BAD), rr]
			var cargo := G.trade_cargo(trade_n, route)
			var need := G.supplies_need("trade", trade_n, route)
			var sup := "Припаси: [color=%s]%d[/color]" % [_hex(C_GOOD) if G.res["pryp"] >= need else _hex(C_BAD), need]
			if cargo.is_empty():
				return "%s · везти нічого" % sup
			var parts: Array[String] = []
			for r in cargo:
				parts.append("%s ×%d" % [G.RES[r]["name"].to_lower(), int(cargo[r])])
			return "%s · візьмуть %s\nДадуть близько [b]%d тал.[/b] (на ярмарку ~%d) і ~%d солі, якщо без утрат" % [
				sup, ", ".join(parts), G.trade_value(cargo, route), _local_value(cargo), int(rt["salt_per"]) * trade_n]))
		box.add_child(_live(_button("", func(): G.start_expedition("trade", trade_n, route)),
			func(): return "Рушати · %d год" % int(rt["hours"]),
			func(): return G.expedition_reason("trade", trade_n, route) != ""))
		box.add_child(_live(_label("", 19, C_BAD), func():
			var r := G.expedition_reason("trade", trade_n, route)
			return "" if r == G.route_reason(route) else r))
		mbox.add_child(box)


func _expedition_block(kind: String) -> void:
	var pl: Dictionary = G.PLACES["pokhid"]
	mbox.add_child(_title(pl["name"], 28))
	mbox.add_child(_label(pl["desc"], 20, C_MUTED))
	var n_lbl := _live(_label("", 24, C_TEXT, false), func(): return "Людей: %d" % (trade_n if kind == "trade" else war_n))
	var minus := _button("−", func():
		if kind == "trade": trade_n = maxi(1, trade_n - 1)
		else: war_n = maxi(1, war_n - 1)
		_tick_live())
	var plus := _button("+", func():
		if kind == "trade": trade_n = mini(G.people.size(), trade_n + 1)
		else: war_n = mini(G.people.size(), war_n + 1)
		_tick_live())
	minus.custom_minimum_size = Vector2(70, 60)
	plus.custom_minimum_size = Vector2(70, 60)
	mbox.add_child(_row([minus, n_lbl, plus]))
	mbox.add_child(_live(_rich("", 21), func():
		var n := trade_n if kind == "trade" else war_n
		var can := G.free_people().filter(func(p): return G.can_go_kind(p, kind)).size()
		var need := G.supplies_need(kind, n)
		var have := int(G.res["pryp"])
		return "Можуть піти (без роботи чи з додаткових місць): [b]%d[/b]\nПрипаси в дорогу: [b]%d[/b], є [color=%s]%d[/color] (заготівля або ярмарок)" % [
			can, need, _hex(C_GOOD) if have >= need else _hex(C_BAD), have]))
	if kind == "trade":
		mbox.add_child(_live(_rich("", 21), func():
			var cargo := G.trade_cargo(trade_n)
			if cargo.is_empty():
				return "Везти нічого: потрібні мед або вовна."
			var parts: Array[String] = []
			for r in cargo:
				parts.append("%s ×%d" % [G.RES[r]["name"].to_lower(), int(cargo[r])])
			return "Візьмуть: %s (по %d на людину)\nУ Криму дадуть близько [b]%d тал.[/b] (на ярмарку ~%d)" % [
				", ".join(parts), int(pl["carry"]), G.trade_value(cargo), _local_value(cargo)]))
	else:
		mbox.add_child(_live(_rich("", 21), func():
			return "Порох: потрібно [b]%d[/b], є %d. Здобич близько [b]%d тал.[/b] і вплив +%d.\nБез бувалого в загоні гинуть частіше." % [
				war_n * int(pl["powder_per"]), int(G.res["powder"]), G.WAR_TALERS_PER * war_n, G.WAR_VPLYV_PER * war_n]))
	mbox.add_child(_live(_button("", func(): G.start_expedition(kind, trade_n if kind == "trade" else war_n)),
		func(): return "Вирушати · %d год" % int(pl["hours"]),
		func(): return G.expedition_reason(kind, trade_n if kind == "trade" else war_n) != ""))
	mbox.add_child(_live(_label("", 20, C_BAD), func(): return G.expedition_reason(kind, trade_n if kind == "trade" else war_n)))


func _open_wedding(pid: int) -> void:
	var p = G.person_by_id(pid)
	if p == null:
		return
	var choices: Array = []
	var cost := "%d тал., %d меду" % [G.WEDDING_TALERS, G.WEDDING_HONEY]
	for q in G.match_candidates(p):
		var qid: int = int(q["id"])
		var tr: Array[String] = []
		for t in q["traits"]:
			tr.append(G.trait_name(t, q))
		var qn: String = "тобою" if q["kind"] == "hero" else q["name"]
		choices.append({"text": "Побратися з %s · %s\n%s" % [qn, cost, ", ".join(tr)], "disabled": G.wedding_reason(p) != "",
			"cb": func(): G.marry(pid, qid)})
	if p.get("sex", "m") == "m":
		var r := G.svaty_reason(p)
		choices.append({"text": "Послати сватів в округу · %d тал., %d меду\n%s" % [G.SVATY_TALERS + G.WEDDING_TALERS, G.WEDDING_HONEY,
			r if r != "" else "Молода прийде на хутір і займе місце в хаті"], "disabled": r != "", "cb": func(): G.send_svaty(pid)})
	var who: String = "Тобі" if p["kind"] == "hero" else p["name"]
	var txt := "%s час подумати про пару. Подружжя вдома піднімає лад, а весілля — свято на весь хутір (лад +%d).\n\nАле пам'ятай: коли один у дорозі, другий сумує, а якщо не повернеться — горе." % [who, int(G.WEDDING_LAD)]
	if choices.is_empty():
		txt += "\n\nВільних наречених на хуторі нема. Найми когось на ярмарку."
	show_dialog("Весілля", txt, choices, true)


func _local_value(cargo: Dictionary) -> int:
	var v := 0.0
	for r in cargo:
		v += cargo[r] * G.sell_price(r)
	return int(v)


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


func _next_popup() -> void:
	if dlg.visible or G.popups.is_empty() or _battle_ui != null or _dev != null or _test_ui != null:
		return
	var p: Dictionary = G.popups.pop_front()
	match p["type"]:
		"intro":
			show_dialog("Лист від старого Сірка",
				"[i]Сину, коли читатимеш це, мене вже не буде. Зимівник над Самарою тепер твій. Хата ще стоїть, комора теж, а ставок занедбав я на старість, кухня завалилась, та й поле заросло.\n\nЗі мною лишилися Остап — рибалка від Бога, його Одарка, що варить так, як ніхто на Самарі, і Петро — наймит, ледачий, але незлий. Бережи їх.\n\nА сам не барися з жінкою. Хутір без господині — то не хутір, а курінь.\n\nУ скрині під лавою лежить мій спадок тобі — [b]%d червінців[/b]. Гроші це особливі, на базарі за них хліба не купують. За них можна:\n%s\n\nВитрачай з розумом: нові червінці товариство дає лише за великі справи.\n\nВідбудуй хутір, і тебе шануватиме товариство. А що далі — сам побачиш.[/i]\n\n— Сірко" % [G.START_CHERVINTSI, _chervintsi_uses()],
				[{"text": "Взятися до роботи", "cb": func(): pass}])
		"summary":
			var lines: Array[String] = []
			lines.append("Минуло [b]%.1f год[/b]." % float(p["hours"]))
			lines.append("Риба: %+d, зерно: %+d." % [int(p["fish_d"]), int(p["grain_d"])])
			if int(p["ready"]) > 0:
				lines.append("Будівлі виробили [b]%d[/b] добра. Збери його!" % int(p["ready"]))
			show_dialog("Поки тебе не було", "\n".join(lines), [{"text": "Добре", "cb": func(): pass}])
		"result":
			show_dialog(p["title"], p["text"], [{"text": "Добре", "cb": func(): pass}])
		"event":
			_show_event(p["event"], int(p.get("exp", -1)))
		"customs":
			_show_customs(int(p["exp"]), int(p["idx"]))
		"battle":
			_show_battle_choice(int(p["exp"]))
		"appoint":
			_appoint_next()
		"pevent":
			_show_pevent(String(p["id"]))
		"choose_post":
			_choose_post()


# ================= Бій =================

const BattleSim = preload("res://scripts/battle.gd")
const BattleView = preload("res://scripts/battle_view.gd")
const BattleView3D = preload("res://scripts/battle_view_3d.gd")
const UnitCard = preload("res://scripts/unit_card.gd")
const IconButton = preload("res://scripts/icon_button.gd")
const ENEMY_INTRO := {
	"rozizd": "Загін наздогнав татарський роз'їзд! Вершники кружляють довкола, вже беруться за луки.",
	"zaloha": "На шляху турецька залога. Яничари стали в ряд, рушниці напоготові.",
	"chambul": "Із-за кургану вилетів ногайський чамбул. Їх багато, як гав, і всі на конях.",
}


func _show_battle_choice(eid: int, test_enemy := "") -> void:
	var e = G.expedition_by_id(eid)
	if e == null and test_enemy == "":
		return
	var enemy: String = test_enemy if test_enemy != "" else e["enemy"]
	Snd.play("battle")
	if not BattleSim.ENEMIES.has(enemy):
		enemy = "zaloha"
	var en: Dictionary = BattleSim.ENEMIES[enemy]
	var party: Array = G.battle_party(eid) if eid >= 0 else G.dev_battle_party()
	var names: Array[String] = []
	for p in party:
		names.append("ти сам" if p["kind"] == "hero" else p["name"])
	var text := "[color=#6b4a2a]Гонець від загону:[/color]\n\n%s\n\n[b]%s.[/b] %s\n\nНаших %d: %s." % [
		ENEMY_INTRO[enemy], en["name"], en["desc"], party.size(), ", ".join(names)]
	if eid >= 0:
		var un := G.battle_unlocks()
		text += "\n\n[color=#6b4a2a]З хутора:[/color] стрільці %s (кузня 2-го рівня), кіннота %s (варта 2-го рівня), гармата %s (кузня 3-го рівня і %d пороху)." % [
			"✓" if un["strilci"] else "✗", "✓" if un["kinnota"] else "✗", "✓" if un["harmata"] else "✗", G.CANNON_POWDER]
	var choices: Array = [{"text": "До бою! (розставиш і командуєш сам)", "cb": func(): _open_battle(eid, "", enemy)}]
	if eid >= 0:
		choices.append({"text": "Бій без мене (одразу результат)", "cb": func():
			var res := G.auto_battle(eid, "")
			show_dialog("Бій", res, [{"text": "Далі", "cb": func(): pass}])})
	show_dialog("Тренувальний бій" if eid < 0 else "Бій!", text, choices)


func _open_battle(eid: int, tac: String, test_enemy := "zaloha") -> void:
	var b = G.new_battle(eid, tac) if eid >= 0 else G.dev_battle(test_enemy, tac)
	if b == null:
		return
	_battle_eid = eid
	_battle_ui = Control.new()
	_battle_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_battle_ui.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_battle_ui)
	# поле — на весь екран; усе інше — легкі накладки поверх
	_battle_view = BattleView.new() if G.flags.get("battle_2d", false) else BattleView3D.new()
	_battle_view.position = Vector2.ZERO
	_battle_view.size = Vector2(W, H)
	_battle_ui.add_child(_battle_view)
	_battle_view.start(b)
	_battle_view.finished.connect(_close_battle)
	# угорі ліворуч: що за бій і що щойно сталося
	var tl := VBoxContainer.new()
	tl.position = Vector2(16, 8)
	tl.add_theme_constant_override("separation", 0)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_battle_ui.add_child(tl)
	var ttl := _shadow_label(String(BattleSim.ENEMIES[b.enemy]["name"]), 20, C_GOLD)
	tl.add_child(ttl)
	_battle_log = _shadow_label("", 15, Color("#f2e6c8"))
	_battle_log.custom_minimum_size = Vector2(620, 0)
	_battle_log.clip_text = true
	tl.add_child(_battle_log)
	# угорі праворуч: сили
	_battle_status = _shadow_label("", 17, Color("#f2e6c8"))
	_battle_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_battle_status.position = Vector2(W - 420, 10)
	_battle_status.size = Vector2(404, 24)
	_battle_ui.add_child(_battle_status)
	# угорі по центру: «До бою!» на розстановці
	_battle_start = _button("До бою!", func():
		b.begin()
		Snd.play("battle"))
	_battle_start.custom_minimum_size = Vector2(200, 46)
	_battle_start.position = Vector2(W / 2.0 - 100, 10)
	_battle_start.add_theme_font_size_override("font_size", 20)
	_battle_start.add_theme_color_override("font_color", C_GOLD)
	_battle_ui.add_child(_battle_start)
	# унизу по центру: компактні значки ватаг
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 4)
	cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_battle_ui.add_child(cards)
	_battle_cards = {}
	var ours: Array = b.our_squads()
	for i in ours.size():
		var sq: Dictionary = ours[i]
		var id: int = sq["id"]
		var c = UnitCard.new()
		var tint: Color = _battle_view._cloth(sq) if _battle_view.has_method("_cloth") else _battle_view.squad_color(sq)
		c.setup(b, _battle_view, id, i + 1, tint)
		c.custom_minimum_size = Vector2(58, 74)
		c.pressed.connect(func():
			Snd.play("click")
			if Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META):
				if id in _battle_view.selected:
					_battle_view.selected.erase(id)
				else:
					_battle_view.selected.append(id)
			else:
				_battle_view.select_only(id))
		cards.add_child(c)
		_battle_cards[id] = c
	var cw := ours.size() * 62
	cards.position = Vector2(W / 2.0 - cw / 2.0, H - 82)
	# унизу праворуч: піктограми наказів
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	_battle_ui.add_child(row)
	var sel_ids := func() -> Array: return _battle_view.selected
	var mk := func(k: String, tip: String, cb: Callable) -> Button:
		var bt = IconButton.new()
		bt.setup(k, tip)
		bt.pressed.connect(func():
			Snd.play("click")
			cb.call())
		row.add_child(bt)
		return bt
	_battle_btns = {
		"all": mk.call("all", "Вибрати всі ватаги (Ctrl+A)", func(): _battle_view.select_all()),
		"volley": mk.call("volley", "Залп! (V)", func():
			for id in sel_ids.call():
				if b.deploying:
					b.next_type(id)
				else:
					b.volley(id)),
		"fire": mk.call("fire", "Стрільба за готовністю (F)", func():
			var on: bool = not _all_selected(b, "fire_at_will")
			for id in sel_ids.call():
				b.set_fire_at_will(id, on)),
		"melee": mk.call("melee", "Рукопашна (R)", func():
			var on: bool = not _all_selected(b, "melee_mode")
			for id in sel_ids.call():
				b.set_melee(id, on)),
		"hold": mk.call("hold", "Стояти (H)", func():
			for id in sel_ids.call():
				b.order_hold(id)),
		"charge": mk.call("charge", "Усі в атаку", func(): b.attack_all()),
		"pause": mk.call("pause", "Пауза (пробіл)", func(): _battle_view.paused = not _battle_view.paused),
		"retreat": mk.call("retreat", "Відступ", func(): b.retreat()),
		"skip": mk.call("skip", "Бій без мене — одразу результат", func():
			b.run_auto()
			_close_battle()),
	}
	row.position = Vector2(W - _battle_btns.size() * 42 - 12, H - 52)
	_update_battle_ui()


## Напис із тінню — читається поверх поля без підкладки.
func _shadow_label(t: String, sz: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.add_theme_constant_override("shadow_outline_size", 3)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _update_battle_ui() -> void:
	if _battle_ui == null or _battle_view == null:
		return
	var b = _battle_view.sim
	_battle_status.text = "Наші %d/%d   Вороги %d/%d" % [b.alive(0).size(), b.total(0), b.alive(1).size(), b.total(1)]
	if b.deploying:
		_battle_log.text = "Розстановка" + ("  ·  дощ, порох мокне" if b.weather == "rain" else "")
	else:
		_battle_log.text = ("Дощ · " if b.weather == "rain" else "") + (b.log[-1] if not b.log.is_empty() else "")
	_battle_start.visible = b.deploying
	for id in _battle_cards:
		_battle_cards[id].refresh()
		_battle_cards[id].disabled = not b.active(b.squad_by_id(id)) or b.done
	var none: bool = _battle_view.selected.is_empty()
	var can_v := false
	for id in _battle_view.selected:
		if b.can_volley(id):
			can_v = true
	var vb = _battle_btns["volley"]
	if b.deploying:
		var multi := false
		for id in _battle_view.selected:
			if b.types_for(b.squad_by_id(id)).size() > 1:
				multi = true
		vb.kind = "type"
		vb.disabled = not multi
		var tip := "Змінити тип ватаги (T)"
		if _battle_view.selected.size() == 1:
			var sq0 = b.squad_by_id(_battle_view.selected[0])
			var ut: Dictionary = BattleSim.UTYPES.get(sq0["utype"], {"name": "Гармата", "desc": ""})
			tip = "Тип: %s — %s\nЗмінити (T)" % [ut["name"], ut["desc"]]
		vb.tooltip_text = tip
	else:
		vb.kind = "volley"
		vb.disabled = b.done or not can_v
		vb.tooltip_text = "Залп! (V)"
	vb.queue_redraw()
	_battle_btns["fire"].disabled = b.done or none
	_battle_btns["fire"].set_active(_all_selected(b, "fire_at_will"))
	_battle_btns["melee"].disabled = b.done or none
	_battle_btns["melee"].set_active(_all_selected(b, "melee_mode"))
	_battle_btns["hold"].disabled = b.done or none or b.deploying
	_battle_btns["charge"].disabled = b.done or b.deploying
	var pb = _battle_btns["pause"]
	pb.kind = "play" if _battle_view.paused else "pause"
	pb.disabled = b.done or b.deploying
	pb.queue_redraw()
	_battle_btns["retreat"].disabled = b.done
	_battle_btns["skip"].disabled = b.done
	for k in _battle_btns:
		_battle_btns[k].queue_redraw()


## Чи в усіх вибраних ватаг увімкнений режим key.
func _all_selected(b, key: String) -> bool:
	if _battle_view.selected.is_empty():
		return false
	for id in _battle_view.selected:
		if not b.squad_by_id(id)[key]:
			return false
	return true


func _close_battle() -> void:
	if _battle_ui == null:
		return
	var b = _battle_view.sim
	var eid := _battle_eid
	_battle_ui.queue_free()
	_battle_ui = null
	_battle_view = null
	var text := ""
	if eid >= 0:
		text = G.finish_battle(eid, b)
	else:
		var cas: Dictionary = b.casualties()
		text = "Тренувальний бій, наслідків нема.\nВорогів упало: %d з %d, наших: %d з %d. Отаманів упало б: %d, з них загинули б: %d." % [
			int(cas["enemy_down"]), int(cas["enemy_total"]), int(cas["our_down"]), int(cas["our_total"]), cas["wounded"].size() + cas["dead"].size(), cas["dead"].size()]
	show_dialog("Перемога!" if b.won else ("Відступ" if b.retreated else "Поразка"), text, [{"text": "Далі", "cb": func(): pass}])


func _show_customs(eid: int, idx: int) -> void:
	var e = G.expedition_by_id(eid)
	if e == null:
		return
	Snd.play("event")
	var cname: String = e["customs"][idx]["name"]
	var bribe := G.bribe_cost(e)
	var text := "[color=#6b4a2a]Гонець від валки:[/color]\n\nДорогу перегородив шлагбаум: %s. Митник ходить між возами й рахує мішки.\n\nМито — %d%% товару. Можна сунути йому в руку, а можна звернути з дороги й піти степом, та там неспокійно." % [cname, int(G.DUTY * 100)]
	var done := func(res_text: String): show_dialog(cname, res_text, [{"text": "Далі", "cb": func(): pass}])
	show_dialog(cname, text, [
		{"text": "Заплатити мито (−%d%% товару)" % int(G.DUTY * 100), "cb": func(): done.call(G.resolve_customs(eid, idx, "pay"))},
		{"text": "Дати хабар · %d тал.  (шанс ~%d%%)" % [bribe, int((1.0 - G.BRIBE_CAUGHT) * 100)], "disabled": G.talers < bribe,
			"cb": func(): done.call(G.resolve_customs(eid, idx, "bribe"))},
		{"text": "Обійти манівцями (довше, можуть бути розбійники)", "cb": func(): done.call(G.resolve_customs(eid, idx, "detour"))},
	])


func _show_event(event_id: String, exp_id: int) -> void:
	var ev := G.event_by_id(event_id)
	Snd.play("event")
	var choices: Array = []
	for i in ev["choices"].size():
		var ch: Dictionary = ev["choices"][i]
		var ci: int = i
		var t: String = ch["text"]
		var req: Dictionary = ch.get("requires", {})
		var rp: Array[String] = []
		if req.has("talers"): rp.append("%d тал." % int(req["talers"]))
		for r in req.get("res", {}): rp.append("%s ×%d" % [G.RES[r]["name"].to_lower(), int(req["res"][r])])
		if req.has("housing"): rp.append("місце в хаті")
		if not rp.is_empty():
			t += "  [%s]" % ", ".join(rp)
		if ch.has("chance") or ch.has("vs_defense") or ch.has("vs_war"):
			t += "  (шанс ~%d%%)" % int(round(G.choice_chance(ch, exp_id) * 100))
		choices.append({"text": t, "disabled": not G.choice_available(ch), "cb": func():
			var res := G.resolve(event_id, ci, exp_id)
			show_dialog(ev["title"], res, [{"text": "Далі", "cb": func(): pass}])})
	if choices.all(func(c): return c["disabled"]):
		choices.append({"text": "Нічого не вдієш", "disabled": false, "cb": func():
			G.events_seen[event_id] = true
			var e = G.expedition_by_id(exp_id)
			if e != null:
				e["waiting"] = false})
	var prefix := ""
	if exp_id >= 0:
		prefix = "[color=#6b4a2a]Гонець від загону:[/color]\n\n"
	show_dialog(ev["title"], prefix + ev["text"], choices)


# ================= Будівництво нових будівель =================

func _open_build_menu() -> void:
	var choices: Array = []
	for t in G.BUILD:
		var tt: String = t
		var reason := G.new_build_reason(t)
		var bd: Dictionary = G.BUILD[t]
		var where := ""
		match bd.get("terrain", ""):
			"near_water": where = " · біля води"
			"near_forest": where = " · біля лісу"
			"plough": where = " · на ріллі"
		var wtxt := (" · %d дерева" % G.new_wood(t)) if G.new_wood(t) > 0 else ""
		var txt := "%s · %d тал.%s · є %d з %d%s" % [bd["name"], int(bd["cost"][0]), wtxt, G.type_count(t), G.type_limit(t), where]
		if reason != "":
			txt += "\n" + reason
		choices.append({"text": txt, "disabled": reason != "", "cb": func(): _start_placing(tt)})
	show_dialog("Що будуємо?", "Обери будівлю, а тоді місце на землі.\nУ тебе: [b]%d[/b] тал., [b]%d[/b] дерева." % [G.talers, int(G.res["wood"])], choices, true)


func _start_placing(t: String) -> void:
	view.selected = ""
	view.sel_cell = Vector2i(-1, -1)
	view.placing = t
	view.ghost = _suggest_cell(t)
	_refresh()


## Перша вільна клітинка, найближча до центру видимої частини.
func _suggest_cell(t: String) -> Vector2i:
	var center := (Vector2(view.clip_size.x, AREA_H) / 2.0 - view.position) / view.zoom
	var cc := view.cell_at(center)
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	for y in G.GRID.y:
		for x in G.GRID.x:
			var c := Vector2i(x, y)
			if G.place_reason(t, c) == "":
				var d := Vector2(c - cc).length()
				if d < best_d:
					best_d = d
					best = c
	return best if best.x >= 0 else cc


## Панель порожньої клітинки: що тут за земля і що з нею можна зробити.
func _cell_panel(c: Vector2i) -> void:
	var ter := G.terrain_at(c)
	var head := _title("Земля: %s" % G.TERRAIN_NAMES.get(ter, "?"), 30)
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var close := _button("×", func():
		view.sel_cell = Vector2i(-1, -1)
		view.queue_redraw()
		_refresh())
	close.custom_minimum_size = Vector2(60, 50)
	panel_box.add_child(_row([head, close]))
	var hint := {".": "Тут можна ставити будь-що, крім поля.", "p": "На ріллі ставлять лише поле.",
		"w": "Біля води ставлять ставок. На воді будувати не можна.", "t": "У лісі будувати не можна."}
	panel_box.add_child(_label(hint.get(ter, ""), 20, C_MUTED))
	var cl = G.clearing_at(c)
	if cl != null:
		panel_box.add_child(_live(_label("", 22, C_GOLD), func():
			var x = G.clearing_at(c)
			return "Корчують: ще %s" % G.fmt_time(float(x["until"]) - G.clock) if x != null else "Розкорчували"))
		return
	if G.occupied_by(c) != "":
		return
	# Своїми силами
	if ter == "t":
		panel_box.add_child(_live(_button("Корчувати своїми силами · %d тал. · доба" % G.CLEAR_COST, func(): G.start_clearing(c); _refresh()),
			Callable(), func(): return G.clear_reason(c) != ""))
		panel_box.add_child(_live(_label("", 19, C_BAD), func(): return G.clear_reason(c)))
	# Характерник
	var kz := _label("Характерник", 26, Color("#d9c189"))
	kz.add_theme_font_override("font", serif)
	panel_box.add_child(kz)
	panel_box.add_child(_label("Приходить уночі й до ранку робить із землею, що попросиш. Як — не питай.", 19, C_MUTED))
	for to in G.TERRAFORM.get(ter, []):
		var tt: String = to
		panel_box.add_child(_live(_button("", func():
			if G.terraform(c, tt):
				view.queue_redraw()
				_refresh()),
			func(): return "%s · %d червінців" % [G.TERRAFORM_VERB[tt], G.khar_cost()],
			func(): return G.chervintsi < G.khar_cost() or G.terraform_reason(c, tt) != ""))
	panel_box.add_child(_live(_label("", 18, C_MUTED), func():
		return "Кожен наступний раз дорожчий: зараз %d, далі %d червінців." % [G.khar_cost(), _next_khar()]))


func _next_khar() -> int:
	G.khar_used += 1
	var v := G.khar_cost()
	G.khar_used -= 1
	return v


func _placement_panel() -> void:
	var t := view.placing
	var bd: Dictionary = G.BUILD[t]
	panel_box.add_child(_title("Де поставити: %s" % bd["name"], 28))
	panel_box.add_child(_label("Тягни землю, щоб роздивитися, і тапни, куди поставити. Зелене — можна, червоне — ні.", 20, C_MUTED))
	panel_box.add_child(_live(_label("", 21, C_BAD), func(): return G.place_reason(t, view.ghost) if view.ghost.x >= 0 else "Обери місце"))
	if bd.get("terrain", "") == "near_forest":
		panel_box.add_child(_live(_label("", 20, C_MUTED), func():
			if view.ghost.x < 0:
				return ""
			var n := G.forest_around(view.ghost, G.size_of(t))
			return "Лісу поруч: %d клітинок → швидкість ×%.2f" % [n, 0.0 if n == 0 else 0.4 + 0.6 * minf(1.0, float(n) / G.FOREST_FULL)]))
	var ok_btn := _live(_button("", func():
		var id := G.place_building(t, view.ghost)
		if id != "":
			view.placing = ""
			view.selected = id
			_refresh()),
		func(): return "Поставити тут · %d тал.%s · %s" % [int(bd["cost"][0]), (" · %d дерева" % G.new_wood(t)) if G.new_wood(t) > 0 else "", G.fmt_time(float(bd["time_min"][0]) * 60.0)],
		func(): return view.ghost.x < 0 or G.place_reason(t, view.ghost) != "" or G.new_build_reason(t) != "")
	panel_box.add_child(ok_btn)
	panel_box.add_child(_button("Скасувати", func():
		view.placing = ""
		_refresh()))
