extends Control
## Головна сцена: збирає UI кодом, керує подорожжю і діалогами.

const MapView := preload("res://scripts/map_view.gd")
const DAYS_PER_SEC := 4.0
const MAP_SIZE := Vector2(900, 680)

# Палітра: темне дерево + пергамент, м'який контраст
const C_BG := Color("#231b13")
const C_PANEL := Color("#2f251a")
const C_PANEL_2 := Color("#3a2e21")
const C_LINE := Color("#5c4a33")
const C_PAPER := Color("#ecdfc0")
const C_GOLD := Color("#e0b25a")
const C_TEXT := Color("#eadcbc")
const C_MUTED := Color("#b3a17e")
const C_BAD := Color("#e88b6c")
const C_GOOD := Color("#a9d08e")
const C_INK := Color("#3a2914")

var serif: Font
var serif_bold: Font

var map_view: Control
var top_bar: RichTextLabel
var side: VBoxContainer
var log_box: RichTextLabel
var dim: ColorRect
var dlg: PanelContainer
var dlg_title: Label
var dlg_text: RichTextLabel
var dlg_buttons: VBoxContainer

var traveling := false
var paused := false
var travel_target := ""
var travel_from := Vector2.ZERO
var travel_to := Vector2.ZERO
var travel_total := 1
var travel_progress := 0.0
var travel_days_done := 0
var trade_qty := 1
var _refresh_queued := false


func _ready() -> void:
	serif = load("res://fonts/Lora-Variable.ttf")
	var fv := FontVariation.new()
	fv.base_font = serif
	fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 700}
	serif_bold = fv
	theme = _make_theme()
	_build_ui()
	GS.changed.connect(_queue_refresh)
	GS.log_added.connect(_on_log)
	map_view.player_pos = GS.town_pos(GS.current_town)
	_refresh()
	_show_intro()


# ================= Тема =================

func _style(bg: Color, border := Color.TRANSPARENT, radius := 4, pad_h := 10, pad_v := 10, bw := 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_h
	s.content_margin_right = pad_h
	s.content_margin_top = pad_v
	s.content_margin_bottom = pad_v
	if border.a > 0.0:
		s.set_border_width_all(bw)
		s.border_color = border
	return s


func _make_theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = 16
	# Кнопки
	th.set_stylebox("normal", "Button", _style(Color("#4a3a28"), Color("#7a6142"), 4, 10, 5))
	th.set_stylebox("hover", "Button", _style(Color("#5d4930"), Color("#a07e4c"), 4, 10, 5))
	th.set_stylebox("pressed", "Button", _style(Color("#6e5536"), C_GOLD, 4, 10, 5))
	th.set_stylebox("hover_pressed", "Button", _style(Color("#6e5536"), C_GOLD, 4, 10, 5))
	th.set_stylebox("disabled", "Button", _style(Color("#2c2319"), Color("#3e3224"), 4, 10, 5))
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	th.set_color("font_color", "Button", C_TEXT)
	th.set_color("font_hover_color", "Button", Color("#fff3d6"))
	th.set_color("font_pressed_color", "Button", Color("#fff3d6"))
	th.set_color("font_hover_pressed_color", "Button", Color("#fff3d6"))
	th.set_color("font_disabled_color", "Button", Color("#6f6250"))
	th.set_font_size("font_size", "Button", 15)
	# Текст
	th.set_color("font_color", "Label", C_TEXT)
	th.set_color("default_color", "RichTextLabel", C_TEXT)
	# Підказки
	th.set_stylebox("panel", "TooltipPanel", _style(C_PAPER, Color("#6b4f2a"), 4, 10, 8))
	th.set_color("font_color", "TooltipLabel", C_INK)
	th.set_font_size("font_size", "TooltipLabel", 14)
	# Розділювачі, смуги
	var sep := StyleBoxLine.new()
	sep.color = C_LINE
	sep.thickness = 1
	th.set_stylebox("separator", "HSeparator", sep)
	th.set_constant("separation", "HSeparator", 10)
	th.set_stylebox("background", "ProgressBar", _style(Color("#1e1710"), C_LINE, 3, 0, 0))
	th.set_stylebox("fill", "ProgressBar", _style(Color("#a8843e"), Color.TRANSPARENT, 3, 0, 0))
	th.set_stylebox("scroll", "VScrollBar", _style(Color("#251d14"), Color.TRANSPARENT, 3, 3, 3))
	th.set_stylebox("grabber", "VScrollBar", _style(Color("#5c4a33"), Color.TRANSPARENT, 3, 3, 3))
	th.set_stylebox("grabber_highlight", "VScrollBar", _style(Color("#7a6142"), Color.TRANSPARENT, 3, 3, 3))
	th.set_stylebox("grabber_pressed", "VScrollBar", _style(Color("#8f7350"), Color.TRANSPARENT, 3, 3, 3))
	return th


# ================= UI =================

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = C_BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# --- Верхня панель ---
	var top := PanelContainer.new()
	top.position = Vector2.ZERO
	top.size = Vector2(1280, 40)
	var ts := _style(Color("#1c150e"), Color.TRANSPARENT, 0, 14, 8)
	ts.border_width_bottom = 1
	ts.border_color = C_LINE
	top.add_theme_stylebox_override("panel", ts)
	add_child(top)
	top_bar = RichTextLabel.new()
	top_bar.bbcode_enabled = true
	top_bar.scroll_active = false
	top_bar.autowrap_mode = TextServer.AUTOWRAP_OFF
	top_bar.add_theme_font_size_override("normal_font_size", 15)
	top.add_child(top_bar)

	# --- Мапа ---
	map_view = MapView.new()
	map_view.label_font = serif_bold
	map_view.position = Vector2(0, 40)
	map_view.size = MAP_SIZE
	map_view.clip_contents = true
	add_child(map_view)
	map_view.town_clicked.connect(_on_town_clicked)

	# --- Права панель ---
	var right := PanelContainer.new()
	right.position = Vector2(900, 40)
	right.size = Vector2(380, 680)
	var rs := _style(C_PANEL, Color.TRANSPARENT, 0, 14, 12)
	rs.border_width_left = 1
	rs.border_color = C_LINE
	right.add_theme_stylebox_override("panel", rs)
	add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 6)
	right.add_child(rv)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rv.add_child(scroll)
	side = VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 7)
	scroll.add_child(side)
	var log_panel := PanelContainer.new()
	log_panel.add_theme_stylebox_override("panel", _style(Color("#251d14"), C_LINE, 4, 8, 6))
	rv.add_child(log_panel)
	log_box = RichTextLabel.new()
	log_box.bbcode_enabled = true
	log_box.scroll_following = true
	log_box.custom_minimum_size = Vector2(0, 110)
	log_box.add_theme_font_size_override("normal_font_size", 13)
	log_box.add_theme_color_override("default_color", C_MUTED)
	log_panel.add_child(log_box)

	# --- Діалог ---
	dim = ColorRect.new()
	dim.color = Color(0.05, 0.03, 0.01, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.visible = false
	add_child(dim)
	dlg = PanelContainer.new()
	var ds := _style(C_PAPER, Color("#7a5a30"), 6, 26, 22, 2)
	ds.shadow_color = Color(0, 0, 0, 0.45)
	ds.shadow_size = 18
	dlg.add_theme_stylebox_override("panel", ds)
	dlg.custom_minimum_size = Vector2(540, 0)
	dlg.visible = false
	add_child(dlg)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 12)
	dlg.add_child(dv)
	dlg_title = Label.new()
	dlg_title.add_theme_font_override("font", serif_bold)
	dlg_title.add_theme_font_size_override("font_size", 26)
	dlg_title.add_theme_color_override("font_color", Color("#4a2e12"))
	dv.add_child(dlg_title)
	dlg_text = RichTextLabel.new()
	dlg_text.bbcode_enabled = true
	dlg_text.fit_content = true
	dlg_text.custom_minimum_size = Vector2(488, 0)
	dlg_text.add_theme_color_override("default_color", Color("#2e2112"))
	dlg_text.add_theme_font_override("normal_font", serif)
	dlg_text.add_theme_font_override("bold_font", serif_bold)
	dlg_text.add_theme_font_size_override("normal_font_size", 17)
	dlg_text.add_theme_font_size_override("bold_font_size", 17)
	dv.add_child(dlg_text)
	dlg_buttons = VBoxContainer.new()
	dlg_buttons.add_theme_constant_override("separation", 7)
	dv.add_child(dlg_buttons)


func _button(text: String, cb: Callable, disabled := false, tooltip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = disabled
	b.tooltip_text = tooltip
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b


func _label(text: String, fsize := 15, col := C_TEXT, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", fsize)
	l.add_theme_color_override("font_color", col)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(340, 0)
	return l


func _rich(bb: String, fsize := 14) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.custom_minimum_size = Vector2(340, 0)
	r.add_theme_font_size_override("normal_font_size", fsize)
	r.add_theme_font_size_override("bold_font_size", fsize)
	r.text = bb
	return r


func _header(text: String) -> void:
	side.add_child(HSeparator.new())
	var l := _label(text, 18, C_GOLD)
	l.add_theme_font_override("font", serif_bold)
	side.add_child(l)


func _hex(c: Color) -> String:
	return "#" + c.to_html(false)


# ================= Діалоги =================

## choices: масив словників {text, cb: Callable, disabled: bool}
func show_dialog(title: String, text: String, choices: Array) -> void:
	dlg_title.text = title
	dlg_text.text = text
	for c in dlg_buttons.get_children():
		dlg_buttons.remove_child(c)
		c.queue_free()
	for ch in choices:
		var cb: Callable = ch["cb"]
		var b := _button(ch["text"], func():
			_hide_dialog()
			cb.call(), ch.get("disabled", false), ch.get("tooltip", ""))
		b.add_theme_font_size_override("font_size", 16)
		b.custom_minimum_size = Vector2(0, 36)
		dlg_buttons.add_child(b)
	dim.visible = true
	dlg.visible = true
	dlg.reset_size()
	await get_tree().process_frame
	dlg.reset_size()
	dlg.position = ((Vector2(1280, 720) - dlg.size) / 2.0).round()


func _hide_dialog() -> void:
	dim.visible = false
	dlg.visible = false


func _show_intro() -> void:
	show_dialog("Дике Поле, весна 1620 року",
		"Ви отаман ватаги з [b]%d козаків[/b]. У скарбниці %d талерів, у возах риба, трохи солі й пороху.\n\n" % [GS.cossacks, GS.gold] +
		"Кожен товар має своє призначення. [b]Риба[/b] годує ватагу, [b]сіль[/b] не дає їй зіпсуватися в дорозі, [b]порох[/b] вирішує набіги, [b]хутро[/b] рятує взимку, а [b]шовк[/b] купує прихильність.\n\n" +
		"[b]Мета:[/b] набрати [b]%d слави[/b] і стати [b]кошовим отаманом[/b] на козацькій раді.\n\n" % GS.RADA_SLAVA +
		"[color=#6b5a3a]Клацніть місто на мапі, щоб вирушити. Наведіть курсор на товар, щоб дізнатися, навіщо він.[/color]",
		[{"text": "До діла!", "cb": func(): pass}])


func _show_event(ev: Dictionary, on_done: Callable) -> void:
	var choices: Array = []
	for ch in ev["choices"]:
		var t: String = ch["text"]
		var req: Dictionary = ch.get("requires", {})
		var req_parts: Array[String] = []
		if req.has("gold"):
			req_parts.append("%d тал." % int(req["gold"]))
		for g in req.get("cargo", {}):
			req_parts.append("%s ×%d" % [GS.goods[g]["name"].to_lower(), int(req["cargo"][g])])
		if not req_parts.is_empty():
			t += "  [%s]" % ", ".join(req_parts)
		if ch.has("chance") or ch.has("vs"):
			t += "  (шанс ~%d%%)" % int(round(GS.choice_chance(ch) * 100))
		var chd: Dictionary = ch
		choices.append({
			"text": t,
			"disabled": not GS.choice_available(ch),
			"cb": func():
				var res := GS.resolve_choice(ev, chd)
				show_dialog(ev["title"], res, [{"text": "Далі", "cb": func(): _after_event(on_done)}])
		})
	show_dialog(ev["title"], ev["text"], choices)


func _after_event(on_done: Callable) -> void:
	if GS.game_over:
		_end_dialog()
		return
	on_done.call()


func _end_dialog() -> void:
	traveling = false
	map_view.route_target = ""
	if GS.victory:
		show_dialog("Кошовий отаман!",
			"За %d днів ви пройшли шлях від ватажка до кошового. Слава: %d, скарбниця: %d талерів.\n\nКінець прототипу. Дякуємо за гру!" % [GS.day, GS.slava, GS.gold],
			[{"text": "Нова гра", "cb": _restart}])
	else:
		show_dialog("Кінець",
			"Ваша ватага розвіялась по степу. Минуло %d днів." % GS.day,
			[{"text": "Спробувати ще раз", "cb": _restart}])


func _restart() -> void:
	GS.new_game()
	log_box.clear()
	map_view.player_pos = GS.town_pos(GS.current_town)
	map_view.queue_redraw()
	_show_intro()


# ================= Подорож =================

func _on_town_clicked(t: String) -> void:
	if traveling or dlg.visible or GS.game_over or t == GS.current_town:
		return
	var days := GS.travel_days(GS.current_town, t)
	var lines: Array[String] = ["Дорога займе близько [b]%d днів[/b]." % days]
	if GS.season() == "winter":
		lines.append("[color=#7a3b2a]Зима: дорога повільніша, без кожухів люди мерзнуть.[/color]")
	lines.append("")
	for f in GS.trip_forecast(days, t):
		var col := "#8a2f1f" if f[1] else "#3f5a26"
		lines.append("[color=%s]• %s[/color]" % [col, f[0]])
	show_dialog("Вирушити до %s?" % GS.towns[t]["name_gen"], "\n".join(lines),
		[{"text": "Рушати", "cb": func(): _start_travel(t)},
		 {"text": "Лишитися й докупити", "cb": func(): pass}])


func _start_travel(t: String) -> void:
	traveling = true
	paused = false
	travel_target = t
	travel_from = GS.town_pos(GS.current_town)
	travel_to = GS.town_pos(t)
	travel_total = GS.travel_days(GS.current_town, t)
	travel_progress = 0.0
	travel_days_done = 0
	map_view.route_target = t
	GS.reset_trip()
	GS.log_msg("Вирушаємо до %s." % GS.towns[t]["name_gen"])
	_queue_refresh()


func _process(delta: float) -> void:
	if not traveling or paused or dlg.visible:
		return
	travel_progress = minf(travel_progress + delta * DAYS_PER_SEC, float(travel_days_done + 1))
	map_view.player_pos = travel_from.lerp(travel_to, travel_progress / float(travel_total))
	map_view.queue_redraw()
	if travel_progress >= travel_days_done + 1:
		travel_days_done += 1
		GS.pass_day(true)
		if GS.game_over:
			_end_dialog()
			return
		if travel_days_done >= travel_total:
			_arrive()
		elif randf() < GS.ROAD_EVENT_CHANCE:
			var ev := GS.pick_event(["road"])
			if not ev.is_empty():
				paused = true
				_show_event(ev, func(): paused = false)


func _arrive() -> void:
	traveling = false
	map_view.route_target = ""
	GS.current_town = travel_target
	map_view.player_pos = travel_to
	map_view.queue_redraw()
	var tr: Dictionary = GS.trip
	var parts: Array[String] = ["з'їдено риби: %d" % tr["eaten"]]
	if tr["spoiled"] > 0:
		parts.append("[color=#e88b6c]зіпсувалося без солі: %d[/color]" % tr["spoiled"])
	if tr["frozen"] > 0:
		parts.append("[color=#e88b6c]замерзло козаків: %d[/color]" % tr["frozen"])
	if tr["hungry"] > 0:
		parts.append("[color=#e88b6c]днів голоду: %d[/color]" % tr["hungry"])
	GS.log_msg("Прибули до %s. %s." % [GS.towns[travel_target]["name_gen"], ", ".join(parts)])
	_queue_refresh()
	if randf() < GS.TOWN_EVENT_CHANCE:
		var ev := GS.pick_event(GS.where_tags_for_town(travel_target))
		if not ev.is_empty():
			_show_event(ev, func(): pass)


# ================= Права панель =================

func _queue_refresh() -> void:
	if not _refresh_queued:
		_refresh_queued = true
		call_deferred("_refresh")


func _refresh() -> void:
	_refresh_queued = false
	_refresh_top()
	map_view.queue_redraw()
	for c in side.get_children():
		side.remove_child(c)
		c.queue_free()

	if traveling:
		var h := _label("У дорозі", 26, C_GOLD)
		h.add_theme_font_override("font", serif_bold)
		side.add_child(h)
		side.add_child(_label("До %s · день %d з %d" % [GS.towns[travel_target]["name_gen"], travel_days_done, travel_total], 15, C_MUTED))
		_add_supplies()
		_add_news()
		return

	var t := GS.current_town
	var town: Dictionary = GS.towns[t]
	var f := GS.faction_of(t)
	var title := _label(town["name"], 26, C_GOLD)
	title.add_theme_font_override("font", serif_bold)
	side.add_child(title)
	side.add_child(_label("%s · до вас %s (%d)" % [GS.factions[f]["name"], GS.rep_word(GS.rep[f]), GS.rep[f]], 14, Color(GS.factions[f]["color"]).lightened(0.45)))
	var desc := _label(town["desc"], 14, C_MUTED, true)
	desc.add_theme_font_override("font", serif)
	side.add_child(desc)

	if GS.game_over:
		return

	_add_supplies()
	_add_trade(t)
	_add_actions(t)
	_add_news()
	_add_reputation()


func _refresh_top() -> void:
	var m := _hex(C_MUTED)
	var parts := [
		"[color=%s]%s[/color]" % [_hex(C_GOLD), GS.date_text() + " · " + GS.season_name()],
		"[color=%s]Талери[/color] %d" % [m, GS.gold],
		"[color=%s]Козаки[/color] %d" % [m, GS.cossacks],
		"[color=%s]Дух[/color] %s" % [m, _warn_num(GS.morale, GS.morale < 35)],
		"[color=%s]Слава[/color] %d/%d" % [m, GS.slava, GS.RADA_SLAVA],
		"[color=%s]Сила[/color] %d" % [m, int(GS.raid_power())],
		"[color=%s]Вантаж[/color] %d/%d" % [m, GS.cargo_total(), GS.capacity()],
	]
	top_bar.text = "      ".join(parts)


func _warn_num(v: int, bad: bool) -> String:
	return "[color=%s]%d[/color]" % [_hex(C_BAD), v] if bad else str(v)


func _add_supplies() -> void:
	_header("Ватага й запаси")
	var bad := _hex(C_BAD)
	var ok := _hex(C_GOOD)
	var m := _hex(C_MUTED)
	var c: Dictionary = GS.cargo
	var lines: Array[String] = []
	var fd := GS.food_days()
	lines.append("[b]Риба[/b] %d  [color=%s]вистачить на %d дн.[/color]" % [c["fish"], bad if fd < 6 else ok, fd])
	var raw := GS.unsalted_fish()
	if raw > 0:
		lines.append("[b]Сіль[/b] %d  [color=%s]несолоної риби %d, зіпсується в дорозі[/color]" % [c["salt"], bad, raw])
	else:
		lines.append("[b]Сіль[/b] %d  [color=%s]уся риба засолена[/color]" % [c["salt"], ok])
	lines.append("[b]Порох[/b] %d  [color=%s]озброєно %d з %d, сила ×%.1f[/color]" % [c["powder"], bad if GS.armed() < GS.cossacks / 2 else ok, GS.armed(), GS.cossacks, GS.powder_mult()])
	var naked := GS.unclothed()
	var fur_col := m
	if naked > 0 and GS.season() in ["winter", "autumn"]:
		fur_col = bad
	elif naked == 0:
		fur_col = ok
	lines.append("[b]Хутро[/b] %d  [color=%s]кожухи на %d з %d[/color]" % [c["fur"], fur_col, GS.cossacks - naked, GS.cossacks])
	var silk_note := "для дарунків і хабарів"
	if GS.rada_support > 0.0:
		silk_note += ", на раді +%d%%" % int(GS.rada_support * 100)
	lines.append("[b]Шовк[/b] %d  [color=%s]%s[/color]" % [c["silk"], m, silk_note])
	side.add_child(_rich("\n".join(lines), 14))


func _add_trade(t: String) -> void:
	_header("Торгівля")
	if not GS.can_trade(t):
		side.add_child(_label("Вас не пускають на торг: надто погана репутація. Дарунок шовком може відчинити ворота.", 14, C_BAD, true))
		return
	var qh := HBoxContainer.new()
	qh.add_theme_constant_override("separation", 6)
	qh.add_child(_label("По:", 14, C_MUTED))
	for q in [1, 5, 10]:
		var b := _button("×%d" % q, func():
			trade_qty = q
			_queue_refresh())
		b.toggle_mode = true
		b.button_pressed = (q == trade_qty)
		b.custom_minimum_size = Vector2(44, 0)
		qh.add_child(b)
	side.add_child(qh)

	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 4)
	for h in ["Товар", "Куп.", "Прод.", "Є", ""]:
		grid.add_child(_label(h, 13, C_MUTED))
	for g in GS.goods:
		var gname: String = GS.goods[g]["name"]
		var tag := ""
		if g in GS.towns[t].get("produces", []):
			tag = " ↓"
		elif g in GS.towns[t].get("demands", []):
			tag = " ↑"
		var nl := _label(gname + tag, 15)
		nl.tooltip_text = GS.goods[g]["role"]
		nl.mouse_filter = Control.MOUSE_FILTER_STOP
		grid.add_child(nl)
		var nm := GS.news_mult(t, g)
		var news_col := C_BAD if nm > 1.05 else (Color("#8fc4d6") if nm < 0.95 else Color())
		var bl := _label(str(GS.buy_price(t, g)), 15, news_col if news_col != Color() else Color("#e8c86a"))
		var sl := _label(str(GS.sell_price(t, g)), 15, news_col if news_col != Color() else C_GOOD)
		if news_col != Color():
			bl.tooltip_text = "Ціну змінили вісті (×%.1f)" % nm
			sl.tooltip_text = bl.tooltip_text
			bl.mouse_filter = Control.MOUSE_FILTER_STOP
			sl.mouse_filter = Control.MOUSE_FILTER_STOP
		grid.add_child(bl)
		grid.add_child(sl)
		grid.add_child(_label(str(GS.cargo[g]), 15))
		var bh := HBoxContainer.new()
		bh.add_theme_constant_override("separation", 4)
		var gid: String = g
		var bb := _button("Купити", func(): GS.buy(t, gid, trade_qty),
			GS.gold < GS.buy_price(t, g) or GS.cargo_total() >= GS.capacity())
		var sb := _button("Продати", func(): GS.sell(t, gid, trade_qty), GS.cargo[g] <= 0)
		for b in [bb, sb]:
			b.add_theme_font_size_override("font_size", 13)
			b.add_theme_stylebox_override("normal", _style(Color("#4a3a28"), Color("#7a6142"), 3, 6, 2))
			b.add_theme_stylebox_override("hover", _style(Color("#5d4930"), Color("#a07e4c"), 3, 6, 2))
			b.add_theme_stylebox_override("pressed", _style(Color("#6e5536"), C_GOLD, 3, 6, 2))
			b.add_theme_stylebox_override("disabled", _style(Color("#2c2319"), Color("#3e3224"), 3, 6, 2))
		bh.add_child(bb)
		bh.add_child(sb)
		grid.add_child(bh)
	side.add_child(grid)
	side.add_child(_label("↓ місто виробляє (дешево) · ↑ місто потребує (дорого)\nКольорові ціни змінили вісті. Наведіть на товар, щоб дізнатися, навіщо він.", 12, C_MUTED, true))


func _add_actions(t: String) -> void:
	_header("Дії")
	var town: Dictionary = GS.towns[t]
	var f := GS.faction_of(t)

	if town.get("recruit", false):
		side.add_child(_label("Охочих до ватаги: %d (по %d тал.)" % [GS.recruits, GS.RECRUIT_PRICE], 14, C_MUTED))
		var rh := HBoxContainer.new()
		rh.add_theme_constant_override("separation", 6)
		for n in [1, 5, 10]:
			rh.add_child(_button("Набрати %d" % n, func(): GS.recruit(n),
				GS.recruits <= 0 or GS.gold < GS.RECRUIT_PRICE or GS.rep["sich"] < -10))
		side.add_child(rh)
		side.add_child(_button("Гуляти 5 днів (дух +25) · %d тал." % GS.feast_cost(),
			func(): GS.feast(), GS.gold < GS.feast_cost()))
		side.add_child(_button("Шовк старшині (+%d%% на раді)" % int(GS.SILK_RADA_BONUS * 100),
			func(): GS.gift(t), GS.cargo["silk"] <= 0, "Кожен сувій додає голосів на раді (до +30%)"))
		var reason := GS.rada_reason()
		var rada_text := "Виставити кандидатуру на раду"
		if reason == "":
			rada_text += " (шанс ~%d%%)" % int(GS.rada_chance() * 100)
		side.add_child(_button(rada_text, _on_rada, reason != "", reason))
		if reason != "":
			side.add_child(_label(reason, 13, C_MUTED))
	else:
		side.add_child(_button("Піднести шовк (%s +%d)" % [GS.factions[f]["name"], GS.gift_gain(t)],
			func(): GS.gift(t), GS.cargo["silk"] <= 0, "Дарунок покращує ставлення фракції"))

	if town.has("raid"):
		var reason := GS.raid_reason(t)
		var kind := "Морський похід на чайках" if town["raid"] == "sea" else "Кінний набіг"
		side.add_child(_label("%s · оборона ~%d" % [kind, int(GS.raid_defense(t))], 14, C_MUTED))
		var rb := _button("Набіг на %s" % town["name_acc"], func(): _on_raid(t), reason != "", reason)
		rb.add_theme_color_override("font_color", Color("#ffd9a0"))
		side.add_child(rb)
		if reason != "":
			side.add_child(_label(reason, 13, C_BAD))

	if not town.get("recruit", false) and not town.has("raid"):
		side.add_child(_button("Перепочити 3 дні (дух +8)", func():
			GS.pass_days(3)
			GS.morale = mini(100, GS.morale + 8)
			GS.log_msg("Ватага перепочила.")
			GS.changed.emit()))


func _add_news() -> void:
	if GS.active_news.is_empty():
		return
	_header("Вісті")
	for n in GS.active_news:
		var l := _label("%s  (ще %d дн.)" % [n["text"], n["days_left"]], 13, Color("#d9c189"), true)
		side.add_child(l)


func _add_reputation() -> void:
	_header("Репутація")
	for f in GS.factions:
		var v: int = GS.rep[f]
		var h := HBoxContainer.new()
		var name_l := _label(GS.factions[f]["name"], 14, Color(GS.factions[f]["color"]).lightened(0.45))
		name_l.custom_minimum_size = Vector2(135, 0)
		h.add_child(name_l)
		var bar := ProgressBar.new()
		bar.min_value = -100
		bar.max_value = 100
		bar.value = v
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(80, 10)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(bar)
		h.add_child(_label(" %d · %s" % [v, GS.rep_word(v)], 13, C_MUTED))
		side.add_child(h)


func _on_raid(t: String) -> void:
	var town: Dictionary = GS.towns[t]
	var choices: Array = []
	for tac in GS.TACTICS:
		var tc: String = tac
		choices.append({
			"text": "%s · шанс %d%%" % [GS.TACTICS[tac]["name"], int(GS.raid_chance(t, tac) * 100)],
			"cb": func():
				var res := GS.do_raid(t, tc)
				show_dialog("Набіг на %s" % town["name_acc"], res, [{"text": "Далі", "cb": func(): _after_event(func(): pass)}])
		})
	choices.append({"text": "Передумати", "cb": func(): pass})
	var powder_note := ""
	if GS.armed() < GS.cossacks:
		powder_note = "\n[color=#8a2f1f]Пороху лише на %d з %d козаків. Повний запас дав би силу ×%.1f.[/color]" % [GS.armed(), GS.cossacks, GS.POWDER_MAX_MULT]
	show_dialog("Набіг на %s" % town["name_acc"],
		"Ваша сила: [b]%d[/b] (козаки × дух × порох ×%.1f). Оборона: [b]%d[/b].%s\n\n" % [int(GS.raid_power()), GS.powder_mult(), int(GS.raid_defense(t)), powder_note] +
		"[b]Штурм:[/b] уся здобич і слава, великі втрати, увесь порох.\n[b]Нічний напад:[/b] менше ризику й здобичі, половина пороху.\n[b]Околиці:[/b] майже напевно, але дрібно.\n\n" +
		"[color=#6b4a2a]Після вдалого набігу фортеця посилить варту, а її товари подорожчають по всьому краю.[/color]",
		choices)


func _on_rada() -> void:
	var res := GS.rada()
	show_dialog("Козацька рада", res, [{"text": "Далі", "cb": func(): _after_event(func(): pass)}])


func _on_log(text: String) -> void:
	log_box.append_text(text + "\n")
