extends "res://scripts/ui_goals.gd"
## Бій: вибір перед боєм, поле, значки ватаг, кнопки; набір для тренувального бою.

# ================= Набір для тренувального бою =================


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
	var setup: Dictionary = G.dev.dev_setup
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
	for d in G.dev.DEV_UNITS:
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
	var e = G.pokhody.expedition_by_id(eid)
	if e == null and test_enemy == "":
		return
	var enemy: String = test_enemy if test_enemy != "" else e["enemy"]
	Snd.play("battle")
	if not BattleSim.ENEMIES.has(enemy):
		enemy = "zaloha"
	var en: Dictionary = BattleSim.ENEMIES[enemy]
	var party: Array = G.pokhody.battle_party(eid) if eid >= 0 else G.dev.dev_battle_party()
	var names: Array[String] = []
	for p in party:
		names.append("ти сам" if p["kind"] == "hero" else p["name"])
	var text := "[color=#6b4a2a]Гонець від загону:[/color]\n\n%s\n\n[b]%s.[/b] %s\n\nНаших %d: %s." % [
		ENEMY_INTRO[enemy], en["name"], en["desc"], party.size(), ", ".join(names)]
	if eid >= 0:
		var un := G.pokhody.battle_unlocks()
		text += "\n\n[color=#6b4a2a]З хутора:[/color] стрільці %s (кузня 2-го рівня), кіннота %s (варта 2-го рівня), гармата %s (кузня 3-го рівня і %d пороху)." % [
			"✓" if un["strilci"] else "✗", "✓" if un["kinnota"] else "✗", "✓" if un["harmata"] else "✗", G.pokhody.CANNON_POWDER]
	var choices: Array = [{"text": "До бою! (розставиш і командуєш сам)", "cb": func(): _open_battle(eid, "", enemy)}]
	if eid >= 0:
		choices.append({"text": "Бій без мене (одразу результат)", "cb": func():
			var res := G.pokhody.auto_battle(eid, "")
			show_dialog("Бій", res, [{"text": "Далі", "cb": func(): pass}])})
	show_dialog("Тренувальний бій" if eid < 0 else "Бій!", text, choices)


func _open_battle(eid: int, tac: String, test_enemy := "zaloha") -> void:
	var b = G.pokhody.new_battle(eid, tac) if eid >= 0 else G.dev.dev_battle(test_enemy, tac)
	if b == null:
		return
	_battle_eid = eid
	_battle_ui = Control.new()
	_battle_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_battle_ui.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_battle_ui)
	# поле — на весь екран; усе інше — легкі накладки поверх
	_battle_view = BattleView.new() if G.chas.flags.get("battle_2d", false) else BattleView3D.new()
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
		text = G.pokhody.finish_battle(eid, b)
	else:
		var cas: Dictionary = b.casualties()
		text = "Тренувальний бій, наслідків нема.\nВорогів упало: %d з %d, наших: %d з %d. Отаманів упало б: %d, з них загинули б: %d." % [
			int(cas["enemy_down"]), int(cas["enemy_total"]), int(cas["our_down"]), int(cas["our_total"]), cas["wounded"].size() + cas["dead"].size(), cas["dead"].size()]
	show_dialog("Перемога!" if b.won else ("Відступ" if b.retreated else "Поразка"), text, [{"text": "Далі", "cb": func(): pass}])
