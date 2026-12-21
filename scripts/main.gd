extends "res://scripts/ui_dev.gd"
## Головний екран: збирання UI, вкладки, оновлення, черга спливних подій.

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


func _refresh_top() -> void:
	var m := _hex(C_MUTED)
	var nr = G.yarmarok.next_rank()
	var rank_line := "[b][color=%s]%s[/color][/b]   [color=%s]вплив %d%s[/color]" % [_hex(C_GOLD), G.yarmarok.rank_name(), m, G.vplyv,
		(" / %d" % int(nr["vplyv"])) if nr != null else ""]
	var falling := G.chas.starving or G.chas.eating_raw or G.chas.unpaid
	var lad_col := _hex(C_BAD) if G.lad < 35 or falling else (_hex(C_GOOD) if G.lad >= 60 else _hex(C_TEXT))
	var kh_col := _hex(C_BAD) if G.chas.eating_raw or G.res["kharch"] < 1.0 else _hex(C_TEXT)
	var res_line := "[color=%s]Талери[/color] %d  [color=%s]Червінці[/color] %d  [color=%s]Люди[/color] %d/%d  [color=%s]Лад[/color] [color=%s]%d%s[/color]  [color=%s]Харч[/color] [color=%s]%s[/color]" % [
		m, G.talers, m, G.chervintsi, m, G.people.size(), G.liudy.housing(), m, lad_col, int(G.lad), "↓" if falling else "", m, kh_col, _num(G.res["kharch"])]
	var full := G.khutir.full_goods()
	rank_line += "   [color=%s]зміна: ще %s[/color]" % [m, G.fmt_time(G.chas.shift_end - G.clock)]
	var season_line := "[color=%s]%s[/color]   [color=%s]ще %s[/color]" % [_hex(C_GOLD) if G.sezony.yield_known() else _hex(C_TEXT), G.sezony.season_text(), m, G.fmt_time(G.sezony.season_end - G.clock)]
	res_line += ("     [color=%s]Комора повна ▸[/color]" % _hex(C_BAD)) if not full.is_empty() else ("     [color=%s]Комора ▸[/color]" % m)
	var t := "%s     %s\n%s" % [rank_line, season_line, res_line]
	if top_bar.text != t:
		top_bar.text = t


func _set_tab(t: String) -> void:
	tab = t
	_refresh()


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


func _show_event(event_id: String, exp_id: int) -> void:
	var ev := G.podii.event_by_id(event_id)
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
			t += "  (шанс ~%d%%)" % int(round(G.podii.choice_chance(ch, exp_id) * 100))
		choices.append({"text": t, "disabled": not G.podii.choice_available(ch), "cb": func():
			var res := G.podii.resolve(event_id, ci, exp_id)
			show_dialog(ev["title"], res, [{"text": "Далі", "cb": func(): pass}])})
	if choices.all(func(c): return c["disabled"]):
		choices.append({"text": "Нічого не вдієш", "disabled": false, "cb": func():
			G.podii.events_seen[event_id] = true
			var e = G.pokhody.expedition_by_id(exp_id)
			if e != null:
				e["waiting"] = false})
	var prefix := ""
	if exp_id >= 0:
		prefix = "[color=#6b4a2a]Гонець від загону:[/color]\n\n"
	show_dialog(ev["title"], prefix + ev["text"], choices)
