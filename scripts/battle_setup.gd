extends "res://scripts/battle_field.gd"
## Підготовка бою: наші й ворожі ватаги, типи ватаг, розстановка, ролі ворожого розуму.

## party: люди загону (кожен — отаман ватаги).
## enemy_n ≥ 0 — точна кількість ворожих ватаг (для тренувального бою), інакше — за силою загону.
## opts: weather ("auto"/"clear"/"rain"), unlocks {strilci, kinnota, harmata}, deploy (розстановка перед боєм).
func setup(party: Array, enemy_kind: String, tac: String, has_osavul: bool, enemy_n := -1, opts := {}) -> void:
	enemy = enemy_kind if ENEMIES.has(enemy_kind) else "zaloha"
	tactic = tac
	osavul = has_osavul
	unlocks = opts.get("unlocks", {"strilci": true, "kinnota": true, "harmata": false})
	var wt: String = opts.get("weather", "clear")
	weather = ("rain" if randf() < 0.25 else "clear") if wt == "auto" else wt
	deploying = bool(opts.get("deploy", false))
	var buvalyi := false
	var n := party.size()
	var our_face := Vector2(1, -1).normalized()
	var line_dir := Vector2(1, 1).normalized()
	var base := Vector2(300, 600)
	var our_men := 0
	var names := {}
	for p in party:
		var nm := String(p.get("name", "")).get_slice(" ", 0)
		names[nm] = int(names.get(nm, 0)) + 1
	for i in n:
		var p: Dictionary = party[i]
		var kind: String = p.get("kind", "naimyt")
		var size: int = SQUAD_SIZE.get(kind, 30)
		var full := String(p.get("name", ""))
		var name: String = "Ти" if kind == "hero" else full.get_slice(" ", 0)
		if kind != "hero" and int(names.get(name, 0)) > 1 and full.get_slice_count(" ") > 1:
			name += " " + full.get_slice(" ", 1).left(1) + "."
		var c := base + line_dir * (i - (n - 1) / 2.0) * 90.0
		var sq := _squad(0, name, kind, c, our_face, size)
		sq["pid"] = int(p.get("id", -1))
		var tr: Array = p.get("traits", [])
		match kind:
			"kozak": sq["atk"] = 4.0; sq["def"] = 1.2
			"hero": sq["atk"] = 4.0; sq["def"] = 1.3; sq["morale"] = 80.0
			"naimyt": sq["atk"] = 2.6; sq["def"] = 0.9; sq["morale"] = 60.0
		if "voiak" in tr:
			sq["atk"] = float(sq["atk"]) * 1.4
		if "buvalyi" in tr:
			sq["def"] = float(sq["def"]) + 0.4
			buvalyi = true
		if "spivak" in tr:
			sq["spivak"] = true
			sq["morale"] = float(sq["morale"]) + 10.0
		# спорядження отамана (scripts/systems/sporiad.gd): тип зі зброї, шапка й жупан міняють силу
		var gear: Dictionary = opts.get("gear", {}).get(sq["pid"], {})
		var mods: Dictionary = gear.get("mods", {})
		sq["atk"] = float(sq["atk"]) * float(mods.get("atk", 1.0))
		sq["def"] = float(sq["def"]) + float(mods.get("def", 0.0))
		sq["morale"] = float(sq["morale"]) + float(mods.get("morale", 0.0))
		sq["gmods"] = mods
		sq["wmods"] = gear.get("wmods", {})
		sq["wtype"] = gear.get("utype", "kozaky")
		if String(gear.get("cloth", "")) != "":
			sq["cloth"] = gear["cloth"]
		sq["base"] = {"atk": sq["atk"], "def": sq["def"]}
		apply_type(sq, sq["wtype"] if type_ok(sq, sq["wtype"]) else "kozaky")
		our_men += size
	if unlocks.get("harmata", false):
		var g := _squad(0, "Гармата", "harmata", base - OUR_FACE * 45.0, our_face, CANNON_CREW)
		g["gun"] = true
		g["gun_shots"] = CANNON_SHOTS
		g["range"] = CANNON_RANGE
		g["speed"] = 6.0
		g["atk"] = 1.5
		g["def"] = 0.6
		g["morale"] = 60.0
		g["cols"] = 6
		g["utype"] = "harmata"
		_place(g)
	var e: Dictionary = ENEMIES[enemy]
	var ud: Dictionary = UNIT[e["unit"]]
	var tot := int(round(our_men * float(e["per"])))
	if enemy_n > 0:
		tot = enemy_n * int(e["squad"])
	var ns := maxi(1, int(round(float(tot) / int(e["squad"]))))
	var wing: bool = e.get("wing", false) and ns >= 5
	if wing:
		tot -= 16          # крило замінює частину піхоти, а не додається зверху
	var ebase := Vector2(600, 300)
	for i in ns:
		var cnt := tot / ns + (1 if i < tot % ns else 0)
		var c := ebase + line_dir * (i - (ns - 1) / 2.0) * 90.0
		_enemy_squad(e["name"], e["unit"], c, -our_face, cnt)
	# у залоги на крилі — татарська кіннота
	if wing:
		_enemy_squad("Татарська кіннота", "rider", ebase + line_dir * ((ns + 1) / 2.0) * 90.0, -our_face, 16)
	for sq in squads:
		sq["morale0"] = sq["morale"]
	_make_terrain()
	_assign_roles(line_dir)
	if weather == "rain":
		log.append("Дощ: порох мокне, рушниці осікаються.")


func _enemy_squad(name: String, unit: String, c: Vector2, face: Vector2, cnt: int) -> Dictionary:
	var ud: Dictionary = UNIT[unit]
	var sq := _squad(1, name, unit, c, face, cnt)
	sq["speed"] = ud["speed"]
	sq["range"] = ud["range"]
	sq["acc"] = ud["acc"]
	sq["reload"] = float(ud.get("reload", 1.0))
	sq["rank_fire"] = bool(ud.get("rank_fire", false))
	sq["atk"] = ud["atk"]
	sq["def"] = ud["def"]
	sq["morale"] = ud["morale"]
	if unit in CAV_KINDS:
		sq["cav"] = true
		sq["sp"] = 7.0
		sq["cols"] = maxi(4, int(ceil(cnt / 2.0)))
	for m in sq["men"]:
		m["ammo"] = ud["ammo"]
	_place(sq)
	return sq


# ---------- Типи ватаг ----------

## Чи можна цій ватазі бути таким типом.
func type_ok(sq: Dictionary, ut: String) -> bool:
	if sq["side"] != 0 or sq["gun"]:
		return false
	match ut:
		"strilci": return bool(unlocks.get("strilci", false))
		"kinnota": return bool(unlocks.get("kinnota", false)) and sq["kind"] in ["kozak", "hero"]
	return UTYPES.has(ut)


func types_for(sq: Dictionary) -> Array:
	return UTYPE_ORDER.filter(func(u): return type_ok(sq, u))


func apply_type(sq: Dictionary, ut: String) -> void:
	var b: Dictionary = sq["base"]
	sq["utype"] = ut
	sq["atk"] = b["atk"]
	sq["def"] = b["def"]
	# сили типу — з data/battle.json (Наші ватаги → UTYPES)
	var u: Dictionary = UTYPES.get(ut, UTYPES["kozaky"])
	sq["atk"] = float(b["atk"]) * float(u.get("atk", 1.0))
	sq["def"] = float(b["def"]) * float(u.get("def", 1.0))
	sq["speed"] = float(u.get("speed", 14.0))
	sq["range"] = float(u.get("range", 115.0))
	sq["acc"] = float(u.get("acc", 0.14))
	sq["reload"] = float(u.get("reload", 1.0))
	sq["cav"] = bool(u.get("cav", false))
	sq["rank_fire"] = bool(u.get("rank_fire", false))
	sq["rank_turn"] = 0
	sq["sp"] = 7.0 if sq["cav"] else SP
	var am := int(u.get("ammo", AMMO))
	var n: int = sq["men"].size()
	sq["cols"] = maxi(4, int(ceil(n / (2.0 if sq["cav"] else 3.0))))
	# зміни від спорядження поверх типу: швидкість і влучність шапки/жупана; сила трофейної зброї — лише з її типом
	var gm: Dictionary = sq.get("gmods", {})
	sq["speed"] = maxf(4.0, float(sq["speed"]) + float(gm.get("speed", 0.0)))
	sq["acc"] = float(sq["acc"]) * float(gm.get("acc", 1.0))
	if ut == sq.get("wtype", "") and not sq.get("wmods", {}).is_empty():
		var wm: Dictionary = sq["wmods"]
		sq["atk"] = float(sq["atk"]) * float(wm.get("atk", 1.0))
		sq["acc"] = float(sq["acc"]) * float(wm.get("acc", 1.0))
	for m in sq["men"]:
		m["ammo"] = am
	_place(sq)


## Змінити тип ватаги (лише на розстановці).
func set_type(id: int, ut: String) -> bool:
	var sq = squad_by_id(id)
	if sq == null or not deploying or not type_ok(sq, ut):
		return false
	apply_type(sq, ut)
	return true


func next_type(id: int) -> void:
	var sq = squad_by_id(id)
	if sq == null:
		return
	var list := types_for(sq)
	if list.size() < 2:
		return
	set_type(id, list[(list.find(sq["utype"]) + 1) % list.size()])


# ---------- Розстановка ----------

func zone_clamp(p: Vector2) -> Vector2:
	var r := p - DEPLOY_BASE
	return DEPLOY_BASE + OUR_FACE * clampf(r.dot(OUR_FACE), -170.0, 80.0) + LINE_DIR * clampf(r.dot(LINE_DIR), -320.0, 320.0)


func in_zone(p: Vector2) -> bool:
	return zone_clamp(p).distance_to(p) < 0.5


func zone_corners() -> Array:
	var out: Array = []
	for fa in [[-170.0, -320.0], [80.0, -320.0], [80.0, 320.0], [-170.0, 320.0]]:
		out.append(DEPLOY_BASE + OUR_FACE * fa[0] + LINE_DIR * fa[1])
	return out


## «До бою!» — кінець розстановки.
func begin() -> void:
	if deploying:
		deploying = false
		log.append("До бою!")


# ---------- Розум ворога ----------

## Ролі ворожих ватаг: лінія, крайні — у фланг (коли їх хоча б 3), середня позаду — резерв (коли 5+).
func _assign_roles(line_dir: Vector2) -> void:
	var ens := enemy_squads()
	ens.sort_custom(func(a, b): return Vector2(a["center"]).dot(line_dir) < Vector2(b["center"]).dot(line_dir))
	for sq in squads:
		sq["role"] = "line"
		sq["flank_go"] = false
	var n := ens.size()
	if n >= 3:
		ens[0]["role"] = "flank"
		ens[0]["flank_side"] = -1.0
	if n >= 4:
		ens[n - 1]["role"] = "flank"
		ens[n - 1]["flank_side"] = 1.0
	if n >= 5:
		var mid: Dictionary = ens[n / 2]
		mid["role"] = "reserve"
		mid["center"] = Vector2(mid["center"]) - Vector2(mid["face"]) * 50.0
		_place(mid)
