extends "res://scripts/ui_khutir.gd"
## Вікно спорядження отамана: зброя (тип ватаги в бою), шапка, жупан.
## Вигляд — scenes/ui/gear_window.tscn і плитка scenes/ui/gear_item.tscn, логіка — G.sporiad.
## Лялька складається з шарів assets/gear: тіло (жупан фарбується шейдером), зброя, шапка.

const GearWindow = preload("res://scenes/ui/gear_window.tscn")
const GearItem = preload("res://scenes/ui/gear_item.tscn")
const GEAR_DIR := "res://assets/gear/"
const Battle = preload("res://scripts/battle.gd")
## Шапки лежать на полотні ляльки 160×240 — для плитки беремо лише голову.
const HAT_REGION := Rect2(36, 0, 96, 92)

var _gear_win: Control
var _gear_p: Dictionary = {}
var _gear_sel := ""


func _open_gear(p: Dictionary) -> void:
	_close_gear()
	_gear_p = p
	_gear_sel = G.sporiad.gear_of(p)["weapon"]
	_gear_win = GearWindow.instantiate()
	add_child(_gear_win)
	_hook(_gear_win.get_node("%Close"), _close_gear)
	_gear_win.get_node("Dim").gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_close_gear())
	_gear_fill()


func _close_gear() -> void:
	if is_instance_valid(_gear_win):
		_gear_win.queue_free()
	_gear_win = null
	_refresh()


func _gear_tex(id: String) -> Texture2D:
	match G.sporiad.slot_of(id):
		"weapon":
			# зброя лежить на полотні ляльки — для плитки обрізаємо до самої зброї
			var tex: Texture2D = load(GEAR_DIR + "weapon_%s.png" % id)
			var at := AtlasTexture.new()
			at.atlas = tex
			at.region = Rect2(tex.get_image().get_used_rect().grow(4))
			return at
		"hat":
			var at := AtlasTexture.new()
			at.atlas = load(GEAR_DIR + "hat_%s.png" % id)
			at.region = HAT_REGION
			return at
	return load(GEAR_DIR + "coat.png")


func _gear_fill() -> void:
	if not is_instance_valid(_gear_win):
		return
	var p := _gear_p
	var g: Dictionary = G.sporiad.gear_of(p)
	var w: Dictionary = G.sporiad.item(g["weapon"])
	_gear_win.get_node("%Title").text = "Спорядження: %s" % ("ти" if p["kind"] == "hero" else p["name"])
	# лялька
	(_gear_win.get_node("%Body").material as ShaderMaterial).set_shader_parameter("tint", Color(G.sporiad.item(g["zhupan"])["color"]))
	_gear_win.get_node("%Weapon").texture = load(GEAR_DIR + "weapon_%s.png" % g["weapon"])
	_gear_win.get_node("%Hat").texture = load(GEAR_DIR + "hat_%s.png" % g["hat"])
	# підсумок
	var ut: String = w.get("utype", "kozaky")
	var lines: Array[String] = ["Ватага в бою: [b]%s[/b]" % String(Battle.UTYPES[ut]["name"]).to_lower(),
		"[color=%s]%s[/color]" % [_hex(C_MUTED), Battle.UTYPES[ut].get("desc", "")]]
	var mods: Dictionary = G.sporiad.merge_mods([w.get("mods", {}), G.sporiad.look_mods(p)])
	lines.append("Спорядження дає: " + (G.sporiad.mods_text(mods) if not mods.is_empty() else "нічого понад звичне"))
	_gear_win.get_node("%Stats").text = "\n".join(lines)
	# плитки
	for slot in G.sporiad.SLOTS:
		var grid: GridContainer = _gear_win.get_node("%" + {"weapon": "WeaponGrid", "hat": "HatGrid", "zhupan": "ZhupanGrid"}[slot])
		for ch in grid.get_children():
			ch.queue_free()
		for id in G.sporiad.items(slot):
			grid.add_child(_gear_tile(p, id, g[slot] == id))
	_gear_detail()


func _gear_tile(p: Dictionary, id: String, on: bool) -> Control:
	var t: Button = GearItem.instantiate()
	var it: Dictionary = G.sporiad.item(id)
	var icon: TextureRect = t.get_node("%Icon")
	icon.texture = _gear_tex(id)
	if G.sporiad.slot_of(id) == "zhupan":
		(icon.material as ShaderMaterial).set_shader_parameter("tint", Color(it["color"]))
	else:
		icon.material = null
	t.get_node("%Name").text = it["name"]
	var info := ""
	if on:
		info = "вдягнуто"
		t.theme_type_variation = "GearItemOn"
	elif not G.sporiad.is_unlocked(id):
		info = "немає"
		t.theme_type_variation = "GearItemLocked"
		t.modulate = Color(1, 1, 1, 0.75)
	elif not G.sporiad.fits(p, id):
		info = "лише козакам"
		t.theme_type_variation = "GearItemLocked"
	else:
		info = "є — вдягнути"
	if id == _gear_sel and not on:
		t.theme_type_variation = "GearItemOn" if G.sporiad.is_unlocked(id) else "GearItem"
	t.get_node("%Info").text = info
	t.tooltip_text = it.get("desc", "")
	_hook(t, func():
		_gear_sel = id
		if G.sporiad.equip_reason(p, id) == "":
			G.sporiad.equip(p, id)
		_gear_fill())
	return t


## Нижня смуга: що вибрана річ дає і як її дістати.
func _gear_detail() -> void:
	var id := _gear_sel
	var it: Dictionary = G.sporiad.item(id)
	var txt := "[b]%s[/b] — %s" % [it.get("name", ""), it.get("desc", "")]
	var mods: Dictionary = it.get("mods", {})
	if not mods.is_empty():
		txt += "\n[color=%s]%s[/color]" % [_hex(C_GOOD), G.sporiad.mods_text(mods)]
	if not G.sporiad.is_unlocked(id):
		txt += "\n[color=%s]Як дістати: %s[/color]" % [_hex(C_MUTED), G.sporiad.cost_text(id)]
	_gear_win.get_node("%DetailText").text = txt
	var row: HBoxContainer = _gear_win.get_node("%DetailButtons")
	for ch in row.get_children():
		ch.queue_free()
	if G.sporiad.is_unlocked(id):
		return
	var g: Dictionary = it.get("get", {})
	if g.has("craft"):
		var why: String = G.sporiad.craft_reason(id)
		var verb := "Скувати" if g["craft"]["building"] == "kuznia" else ("Пошити" if G.sporiad.slot_of(id) != "weapon" else "Придбати")
		var b := _button(verb if why == "" else why, func():
			if G.sporiad.craft(id):
				G.sporiad.equip(_gear_p, id)
			_gear_fill(), why != "")
		row.add_child(b)
	if g.has("cherv"):
		var price: int = G.sporiad.cherv_price(id)
		row.add_child(_button("Купити · %d червінців" % price, func():
			if G.sporiad.buy_cherv(id):
				G.sporiad.equip(_gear_p, id)
			_gear_fill(), G.chervintsi < price))
	if g.has("market"):
		if id in G.sporiad.offers:
			var mp: int = G.sporiad.market_price(id)
			row.add_child(_button("Є на ярмарку · %d тал." % mp, func():
				if G.sporiad.buy_market(id):
					G.sporiad.equip(_gear_p, id)
				_gear_fill(), G.talers < mp))
		elif not g.has("craft") and not g.has("cherv"):
			row.add_child(_label("Зараз на ярмарку нема — заглядай.", 18, C_MUTED))
