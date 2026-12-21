extends "res://scripts/ui_dev.gd"
## Головний екран: збирання UI, вкладки, оновлення, черга спливних подій.

func _ready() -> void:
	serif = load("res://fonts/Lora-Variable.ttf")
	serif_bold = load("res://ui/serif_bold.tres")
	_bind()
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

## Каркас екрана — у scenes/main.tscn (вузли з %-іменами), вигляд — у ui/theme.tres.
## Тут лише знаходимо вузли й під'єднуємо до них дії.
func _bind() -> void:
	top_bar = %TopText
	speed_btn = %TestButton
	view_clip = %ViewClip
	view = %KhutirView
	map_clip = %MapClip
	map_view = %MapView
	panel = %Popup
	panel_box = %PopupBox
	chip = %Chip
	build_fab = %BuildFab
	sheet = %Sheet
	sheet_box = %SheetBox
	toast = %Toast
	toast_text = %ToastText
	dim = %Dim
	dlg = %Dialog
	dlg_title = %DialogTitle
	dlg_close = %DialogClose
	dlg_scroll = %DialogScroll
	dlg_inner = %DialogInner
	dlg_text = %DialogText
	dlg_buttons = %DialogButtons
	_scrolls.append_array([%PopupScroll, %SheetScroll, dlg_scroll])

	%TopBar.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and not ev.pressed and not dlg.visible:
			_show_storage())
	speed_btn.visible = DEBUG_UI
	_hook(speed_btn, _toggle_dev)
	view.font = serif_bold
	view.building_tapped.connect(func(_id): _queue_refresh())
	view.cell_tapped.connect(func(_c): _queue_refresh())
	map_view.font = serif_bold
	map_view.place_tapped.connect(func(_id): _queue_refresh())
	_hook(chip, _on_chip)
	_hook(build_fab, _open_build_menu)
	for b in %Nav.get_children():
		var tid := String(b.name)
		nav_buttons[tid] = b
		_hook(b, func(): _set_tab(tid))
	dim.gui_input.connect(func(ev):
		if _dlg_dismissable and ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_hide_dialog()
			_next_popup())
	_hook(dlg_close, func():
		_hide_dialog()
		_next_popup())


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
