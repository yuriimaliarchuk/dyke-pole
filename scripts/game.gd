extends "res://scripts/game_dev.gd"
const SaveMigrations = preload("res://scripts/save_migrations.gd")
## Автозавантаження G: старт, нова гра, сейви, офлайн-прогрес.

func _ready() -> void:
	randomize()
	RES = _load_json("res://data/resources.json")
	BUILD = _load_json("res://data/buildings.json")
	TRAITS = _load_json("res://data/traits.json")
	NAMES = _load_json("res://data/names.json")
	PLACES = _load_json("res://data/places.json")
	ROUTES = _load_json("res://data/routes.json")
	MAP = _load_json("res://data/map.json")
	SICH = _load_json("res://data/sich.json")
	RANKS = _load_json("res://data/ranks.json")
	EVENTS = _load_json("res://data/events.json")
	GOALS = _load_json("res://data/goals.json")
	MOODS = _load_json("res://data/moods.json")
	DEEDS = _load_json("res://data/deeds.json")
	RECIPES = _load_json("res://data/recipes.json")
	load_balance()
	BattleSim.load_data(_load_json("res://data/battle.json"))
	var t: Dictionary = _load_json("res://data/terrain.json")
	TERRAIN = t["rows"]
	CELL = int(t["cell"])
	GRID = Vector2i(TERRAIN[0].length(), TERRAIN.size())
	if not load_game():
		# сейв є, але прочитати не вдалося (зіпсований чи з новішої версії) — не затираємо, а відкладаємо
		if FileAccess.file_exists(SAVE_PATH):
			DirAccess.rename_absolute(ProjectSettings.globalize_path(SAVE_PATH), ProjectSettings.globalize_path(SAVE_PATH.replace(".json", "_unreadable.json")))
		new_game()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		save_game()


# ================= Нова гра, сейви =================

func new_game() -> void:
	clock = 0.0
	talers = START_TALERS
	chervintsi = START_CHERVINTSI
	vplyv = 0
	lad = LAD_BASE
	res = {}
	for r in RES:
		res[r] = float(START_RES.get(r, 0))
	buildings = {}
	next_id = 1
	for t in START_LAYOUT:
		_new_building(t, START_LAYOUT[t], 0 if t in ["stavok", "kukhnia"] else 1)
	kitchen_recipe = "yushka"
	diet = ""
	terrain_mods = {}
	khar_used = 0
	clearing = []
	flags = {}
	_reset_sich()
	zahot_mode = "off"
	people = []
	_add_person({"name": "Ти", "kind": "hero", "traits": ["pratsovytyi"]})
	_add_person({"name": "Остап Щука", "kind": "kozak", "traits": ["ribalka"]})
	_add_person({"name": "Петро Безштанько", "kind": "naimyt", "traits": ["pyiak"]})
	var odarka := _add_person({"name": "Одарка Щука", "kind": "druzhyna", "sex": "f", "traits": ["hospodynia"]})
	people[1]["spouse"] = odarka["id"]
	odarka["spouse"] = people[1]["id"]
	expeditions = []
	goal_index = 0
	stats = {"collected": {}, "earned": 0, "expeditions": {"trade": 0, "war": 0}}
	market = {"candidates": [], "refresh_at": 0.0}
	_refresh_market()
	feast_ready_at = 0.0
	events_seen = {}
	shift_end = clock + SHIFT_H * 3600.0
	shift_no = 1
	deeds_claimed = {}
	event_timer = FIRST_EVENT_MIN * 60.0
	season_idx = 0
	season_end = clock + SEASON_H * 3600.0
	season_yield = "normal"
	season_forecast = "normal"   # перший сезон: старі люди кажуть, рік буде звичайний
	lyho = 0.0
	popups = []
	popups.append({"type": "intro"})
	changed.emit()
	popup_ready.emit()


func save_game() -> void:
	var data := {
		"version": SaveMigrations.VERSION, "saved_real": Time.get_unix_time_from_system(),
		"clock": clock, "speed": speed, "talers": talers, "chervintsi": chervintsi, "vplyv": vplyv, "lad": lad,
		"res": res, "buildings": buildings, "people": people, "expeditions": expeditions,
		"goal_index": goal_index, "stats": stats, "market": market, "feast_ready_at": feast_ready_at,
		"events_seen": events_seen, "next_id": next_id,
		"shift_end": shift_end, "shift_no": shift_no, "deeds_claimed": deeds_claimed, "event_timer": event_timer,
		"season_idx": season_idx, "season_end": season_end, "season_yield": season_yield,
		"season_forecast": season_forecast, "lyho": lyho,
		"terrain_mods": terrain_mods, "khar_used": khar_used, "clearing": clearing, "flags": flags,
		"rada": {"kurens": kurens, "npcs": npcs, "posts": posts, "candidates": candidates, "stance": stance, "honor": honor,
			"my_party": my_party, "kosh_party": kosh_party, "election_at": election_at, "election_warned": election_warned,
			"nominated": nominated, "decree": decree, "duty_free_until": duty_free_until, "pending_appoint": pending_appoint,
			"envoy_acc": _envoy_acc},
		"kitchen_recipe": kitchen_recipe, "zahot_mode": zahot_mode,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))


func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY or not SaveMigrations.migrate(d, self):
		return false
	# Далі сейв завжди в поточному форматі (див. save_migrations.gd); JSON робить числа дробовими — приводимо.
	clock = float(d["clock"]); speed = float(d["speed"])
	if OS.has_feature("tester"):
		speed = 1.0   # у збірці для тестерів час іде лише реальний
	talers = int(d["talers"]); chervintsi = int(d["chervintsi"]); vplyv = int(d["vplyv"]); lad = float(d["lad"])
	res = d["res"]; buildings = d["buildings"]; people = d["people"]; expeditions = d["expeditions"]
	goal_index = int(d["goal_index"]); stats = d["stats"]; market = d["market"]
	feast_ready_at = float(d["feast_ready_at"]); events_seen = d["events_seen"]; next_id = int(d["next_id"])
	shift_end = float(d["shift_end"]); shift_no = int(d["shift_no"])
	deeds_claimed = d["deeds_claimed"]; event_timer = float(d["event_timer"])
	for p in people:
		p["streak"] = int(p["streak"]); p["spouse"] = int(p["spouse"]); p["grief_until"] = float(p["grief_until"])
	season_idx = int(d["season_idx"]); season_end = float(d["season_end"])
	season_yield = d["season_yield"]; season_forecast = d["season_forecast"]
	lyho = float(d["lyho"])
	terrain_mods = d["terrain_mods"]; khar_used = int(d["khar_used"]); clearing = d["clearing"]
	flags = d["flags"]
	if d.has("rada"):
		var rd: Dictionary = d["rada"]
		kurens = rd["kurens"]
		for k in kurens:
			k["kozaks"] = int(k["kozaks"]); k["strength"] = int(k["strength"])
		npcs = rd["npcs"]
		for n in npcs:
			n["rel"] = int(n["rel"]); n["funds"] = int(n["funds"])
		posts = rd["posts"]; candidates = rd["candidates"]; stance = rd["stance"]; honor = float(rd["honor"])
		stance["paid"] = int(stance["paid"])
		my_party = rd["my_party"]; kosh_party = rd["kosh_party"]; election_at = float(rd["election_at"])
		election_warned = bool(rd["election_warned"]); nominated = bool(rd["nominated"]); decree = rd["decree"]
		decree["season"] = int(decree["season"])
		duty_free_until = float(rd["duty_free_until"]); pending_appoint = rd["pending_appoint"]
		_envoy_acc = float(rd["envoy_acc"])
		_sync_flags()
	else:
		_reset_sich()   # сейв із часів до ради: Січ починається з нуля
	kitchen_recipe = d["kitchen_recipe"]; zahot_mode = d["zahot_mode"]
	if not RECIPES.has(kitchen_recipe):
		kitchen_recipe = "yushka"
	for r in RES:
		if not res.has(r):
			res[r] = float(START_RES.get(r, 0))
	_migrate_buildings()
	for b in buildings:
		buildings[b]["level"] = int(buildings[b]["level"])
		buildings[b]["build_to"] = int(buildings[b]["build_to"])
		var cl: Array = buildings[b]["cell"]
		buildings[b]["cell"] = [int(cl[0]), int(cl[1])]
	# Якщо місць стало менше (баланс змінився) — зайвих людей знімаємо з роботи
	for b in buildings:
		var ws := workers(b)
		var over := ws.size() - slots(b)
		for p in ws:
			if over <= 0:
				break
			if p.get("slot", "") == "extra" or slots(b) == 0:
				p["job"] = ""
				p["slot"] = ""
				over -= 1
	for b in buildings:
		_normalize_slots(b)
	popups = []
	# гонець чекав відповіді, коли гру закрили: бій повертаємо, решту відпускаємо далі
	for e in expeditions:
		if e.get("waiting", false):
			if e["kind"] == "war" and e.get("battle_done", false) and not e.get("fought", false):
				popups.append({"type": "battle", "exp": int(e["id"]), "enemy": e.get("enemy", "zaloha")})
			else:
				e["waiting"] = false
	# Офлайн-прогрес
	var away := Time.get_unix_time_from_system() - float(d["saved_real"])
	if away > 60.0:
		catch_up(minf(away, OFFLINE_CAP_H * 3600.0))
	changed.emit()
	return true


func reset_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	new_game()


## Прокрутити час, поки гравця не було, і показати підсумок.
func catch_up(seconds: float) -> void:
	var before := {}
	for r in res:
		before[r] = res[r]
	var ready_before := 0.0
	for b in buildings:
		ready_before += buildings[b]["ready"]
	_offline = true
	_offline_events = 0
	advance(seconds)
	_offline = false
	var n_ev := 0
	if seconds >= 1800.0: n_ev = 1
	if seconds >= 6.0 * 3600.0: n_ev = 2
	for i in n_ev:
		var ev := pick_event("khutir")
		if not ev.is_empty():
			popups.append({"type": "event", "event": ev["id"]})
	var ready_after := 0.0
	for b in buildings:
		ready_after += buildings[b]["ready"]
	popups.push_front({"type": "summary", "hours": seconds / 3600.0,
		"fish_d": res["fish"] - before["fish"], "grain_d": res["grain"] - before["grain"],
		"ready": int(ready_after - ready_before)})
	popup_ready.emit()


# ================= Час =================

func _process(delta: float) -> void:
	advance(delta * speed)
	tick_events(delta)
	_save_acc += delta
	if _save_acc > 15.0:
		_save_acc = 0.0
		save_game()
