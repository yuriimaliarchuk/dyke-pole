extends "res://scripts/ui_battle.gd"
## Меню «Тест» (лише в редакторі й тестових збірках).

# ================= Меню «Тест» =================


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
	sp.append(_dev_btn("+1 год", func(): G.chas.advance(3600.0)))
	sp.append(_dev_btn("+1 доба", func(): G.chas.advance(24 * 3600.0)))
	sec.call("Час", sp)
	sec.call("Гроші й вплив", [
		_dev_btn("+100 тал.", func(): G.dev.dev_add("talers", 100)),
		_dev_btn("+1000 тал.", func(): G.dev.dev_add("talers", 1000)),
		_dev_btn("+10 червінців", func(): G.dev.dev_add("chervintsi", 10)),
		_dev_btn("+100 червінців", func(): G.dev.dev_add("chervintsi", 100)),
		_dev_btn("+50 впливу", func(): G.dev.dev_add("vplyv", 50)),
		_dev_btn("+500 впливу", func(): G.dev.dev_add("vplyv", 500)),
	])
	sec.call("Ресурси й люди", [
		_dev_btn("Повна комора", func(): G.dev.dev_fill_storage()),
		_dev_btn("+100 дерева", func(): G.dev.dev_add("wood", 100)),
		_dev_btn("+50 пороху", func(): G.dev.dev_add("powder", 50)),
		_dev_btn("+200 припасів", func(): G.dev.dev_add("pryp", 200)),
		_dev_btn("+козак", func(): G.dev.dev_add_person("kozak"), G.liudy.free_housing() <= 0),
		_dev_btn("Вилікувати всіх", func(): G.dev.dev_heal()),
	])
	sec.call("Лад і лихо  (лад %d, лихо %d)" % [int(G.lad), int(G.lykho.lyho)], [
		_dev_btn("Лад +20", func(): G.dev.dev_add("lad", 20)),
		_dev_btn("Лад −20", func(): G.dev.dev_add("lad", -20)),
		_dev_btn("Лихо +20", func(): G.dev.dev_add("lyho", 20)),
		_dev_btn("Лихо скинути", func(): G.dev.dev_add("lyho", -100)),
	])
	var wexp = G.dev.dev_war_expedition()
	sec.call("Бої (тренувальний бій — люди з хутора, без наслідків)", [
		# _dev_go("Бій: роз'їзд", func(): _show_battle_choice(-1, "rozizd"), G.dev_battle_party().is_empty()),
		_dev_go("Тренувальний бій…", func(): _test_setup_open()),
		_dev_btn("Вигляд бою: " + ("2D" if G.chas.flags.get("battle_2d", false) else "3D"), func(): G.chas.flags["battle_2d"] = not G.chas.flags.get("battle_2d", false)),
		# _dev_go("Бій: чамбул", func(): _show_battle_choice(-1, "chambul"), G.dev_battle_party().is_empty()),
		_dev_go("Бій у поході зараз", func(): G.dev.dev_battle_now(), wexp == null),
		_dev_go("Завершити походи", func(): G.dev.dev_finish_expeditions(), G.pokhody.expeditions.is_empty()),
	])
	sec.call("Події", [
		_dev_go("Подія на хуторі", func(): G.dev.force_event()),
		_dev_go("Подія ради", func(): G.dev.dev_pevent(), G.rada.pevent_pool().is_empty()),
		_dev_go("Висування", func():
			G.rada.election_at = G.clock + G.rada.CAMPAIGN_H * 3600.0
			G.rada.nominate()),
		_dev_go("Рада зараз", func(): G.rada.hold_election()),
	])
