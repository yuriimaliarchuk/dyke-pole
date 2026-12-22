extends "res://scripts/game_state.gd"
## Автозавантаження G: старт, нова гра, сейви, офлайн-прогрес, хід часу кожен кадр.
## Нова гра й сейви не знають подробиць систем: кожна система сама скидає, зберігає й відновлює свій стан
## (reset / save_state / load_state). Додаєш систему — додай її в systems() у game_state.gd.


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
	kukhnia.RECIPES = _load_json("res://data/recipes.json")
	sporiad.GEAR = _load_json("res://data/gear.json")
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


func _process(delta: float) -> void:
	chas.advance(delta * speed)
	chas.tick_events(delta)
	_save_acc += delta
	if _save_acc > 15.0:
		_save_acc = 0.0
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
	people = []
	next_id = 1
	stats = {"collected": {}, "earned": 0, "expeditions": {"trade": 0, "war": 0}}
	popups = []
	for s in systems().values():
		s.reset()
	khutir.place_start_layout()
	liudy.add_start_people()
	yarmarok.refresh_market()
	popups.append({"type": "intro"})
	changed.emit()
	popup_ready.emit()


## Сейв: спільний стан у "core", кожна система — у своєму розділі "systems".
func save_game() -> void:
	var sys := {}
	for k in systems():
		sys[k] = systems()[k].save_state()
	var data := {
		"version": SaveMigrations.VERSION, "saved_real": Time.get_unix_time_from_system(),
		"core": {"clock": clock, "speed": speed, "talers": talers, "chervintsi": chervintsi, "vplyv": vplyv, "lad": lad,
			"res": res, "buildings": buildings, "people": people, "stats": stats, "next_id": next_id},
		"systems": sys,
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
	var c: Dictionary = d["core"]
	clock = float(c["clock"]); speed = float(c["speed"])
	if OS.has_feature("tester"):
		speed = 1.0   # у збірці для тестерів час іде лише реальний
	talers = int(c["talers"]); chervintsi = int(c["chervintsi"]); vplyv = int(c["vplyv"]); lad = float(c["lad"])
	res = c["res"]; buildings = c["buildings"]; people = c["people"]; stats = c["stats"]; next_id = int(c["next_id"])
	for r in RES:
		if not res.has(r):
			res[r] = float(START_RES.get(r, 0))
	popups = []
	var sys: Dictionary = d["systems"]
	for k in systems():
		if sys.has(k):
			systems()[k].load_state(sys[k])
		else:
			systems()[k].reset()   # система з'явилася після цього сейву — починає з нуля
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
	chas.advance(seconds)
	_offline = false
	var n_ev := 0
	if seconds >= 1800.0: n_ev = 1
	if seconds >= 6.0 * 3600.0: n_ev = 2
	for i in n_ev:
		var ev := podii.pick_event("khutir")
		if not ev.is_empty():
			popups.append({"type": "event", "event": ev["id"]})
	var ready_after := 0.0
	for b in buildings:
		ready_after += buildings[b]["ready"]
	popups.push_front({"type": "summary", "hours": seconds / 3600.0,
		"fish_d": res["fish"] - before["fish"], "grain_d": res["grain"] - before["grain"],
		"ready": int(ready_after - ready_before)})
	popup_ready.emit()
