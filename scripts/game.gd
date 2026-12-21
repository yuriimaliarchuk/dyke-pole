extends Node
## Глобальний стан хутора (autoload "G").
## Реальний час: виробництво, їжа, будівництво й походи йдуть, навіть коли гра закрита
## (офлайн-прогрес до OFFLINE_CAP_H годин). Уся логіка й баланс тут; UI лише читає стан.

signal changed
signal log_added(text: String)
signal sfx(name: String)  # звук для autoload Snd
signal popup_ready          # з'явилась подія чи підсумок, який треба показати

# --- Баланс ---
const START_TALERS := 60
const START_CHERVINTSI := 20
const START_RES := {"wood": 30, "fish": 20, "grain": 10, "honey": 0, "wool": 0, "powder": 0, "salt": 0, "kharch": 40, "pryp": 0}
const DUTY := 0.15                  # мито на митниці: частка товару (кошовий може змінити, див. duty())
# Рада й вибори кошового
const YEAR_H := 4 * 168.0           # рік гри = 4 сезони = 4 тижні
const ELECTION_WARN_H := 168.0      # попередження за тиждень
const CAMPAIGN_H := 14 * 24.0       # висування й кампанія — останні два тижні циклу
const AGITATE_VPLYV := 5
const AGITATE_SHIFT := 15
const TREAT_TALERS := 40
const TREAT_HONEY := 5
const TREAT_SHIFT := 25
const BRIBE_TALERS := 120
const BRIBE_SHIFT := 45
const BRIBE_RISK := 0.25
const PROMISE_SHIFT := 35
const KUREN_COOLDOWN_H := 24.0
const ENVOY_SHIFT := 12
const NPC_SPEND := 20               # кандидат витрачає на день, щоб схилити курінь
const NPC_SHIFT := 10
const ENDORSE_VPLYV := 10
const DEAL_MIN_HONOR := 25.0
const CANDIDATE_RANK := 2           # «Знатний товариш»
const KOSH_VPLYV := 40
const TREASURY_TAKE := 150
const TREASURY_RISK := 0.35
const POSTS := ["kosh", "suddia", "pysar", "osavul", "skarb", "oboz"]
const BRIBE_SHARE := 0.06           # хабар: частка вартості товару, талерами одразу
const BRIBE_CAUGHT := 0.3
const DETOUR_EXTRA := 0.25          # обхід: на скільки довша дорога
const DETOUR_BANDITS := 0.3
const SALT_PER_TARANYA := 0.25
# Пари
const WEDDING_TALERS := 30
const WEDDING_HONEY := 10
const WEDDING_LAD := 15.0
const SVATY_TALERS := 60            # посватати дівчину з округи: вона приходить на хутір
const COUPLE_LAD := 2.0             # кожна пара вдома піднімає звичний лад
const COUPLE_LAD_MAX := 8.0
const MISSING_MULT := 0.9           # чекає чоловіка чи дружину з дороги
const GRIEF_H := 48.0
const GRIEF_MULT := 0.6
const GRIEF_LAD := 8.0
const FEMALE_HIRE_CHANCE := 0.4      # тараня з сіллю: на кожну рибу чверть солі — і вдвічі більше припасів
## Раціон: кухня з кухарем годує всіх, скільки б людей не було. Рецепт вирішує, що з комори
## йде в казан і який бонус дає ситий хутір. Кращі страви відкриває рівень кухні.
const RECIPES := {
	"yushka":   {"name": "Юшка", "in": {"fish": 1.0}, "out": 1.0, "work": 0.0, "lad": 0, "level": 1, "desc": "риба. Ситно, без бонусу"},
	"khlib":    {"name": "Хліб", "in": {"grain": 1.0}, "out": 1.25, "work": 0.05, "lad": 0, "level": 1, "desc": "зерно. Робота +5%"},
	"kulish":   {"name": "Куліш", "in": {"fish": 0.5, "grain": 0.5}, "out": 1.4, "work": 0.10, "lad": 5, "level": 1, "desc": "риба й зерно. Робота +10%, лад +5"},
	"korzhi":   {"name": "Медові коржі", "in": {"grain": 0.6, "honey": 0.4}, "out": 1.5, "work": 0.15, "lad": 8, "level": 2, "desc": "зерно й мед. Робота +15%, лад +8"},
	"vecheria": {"name": "Святкова вечеря", "in": {"fish": 0.4, "grain": 0.4, "honey": 0.3}, "out": 1.6, "work": 0.20, "lad": 12, "level": 3, "desc": "риба, зерно й мед. Робота +20%, лад +12"},
}
const KITCHEN_BUFFER_H := 6.0
# Характерник: міняє клітинку землі за ніч. Ціна росте плавно з кожним разом.
const KHAR_COSTS := [5, 15, 30, 50, 80, 120]
const KHAR_STEP_AFTER := 50
const CLEAR_COST := 40              # корчувати ліс своїми силами: талери й доба часу
const CLEAR_H := 24.0
const CLEAR_MAX := 2                # скільки ділянок корчують одночасно
const TERRAIN_NAMES := {".": "трава", "w": "вода", "p": "рілля", "t": "ліс"}
const TERRAFORM := {"t": ["."], ".": ["p", "w", "t"], "p": [".", "w"], "w": ["."]}
const TERRAFORM_VERB := {".": "Розчистити під траву", "p": "Розорати на ріллю", "w": "Викопати ставок", "t": "Виростити ліс"}
const CLEAR_WOOD := 15              # корчування дає дерево
const KHAR_CLEAR_WOOD := 10
const FOREST_FULL := 6              # стільки клітинок лісу навколо лісопилки — повна швидкість       # кухня тримає харчу на стільки годин наперед, не більше
const ZAHOT_MODES := {"off": "Не сушити", "taranya": "Тараня (з риби)", "sukhari": "Сухарі (із зерна)", "both": "Тараня й сухарі"}
const RAW_EAT_LAD_H := 1.0          # якщо харчу нема, їдять сировину сухом'ятку: лад падає, але повільно
const LEVEL_MULT := [1.0, 1.3, 1.7]
const READY_CAP_HOURS := 4.0        # скільки годин виробництва вміщає будівля, поки не зберуть
const FOOD_PER_PERSON_H := 1.0
const WAGE_PER_DAY := 2.0           # платня наймита
const LAD_BASE := 60.0
const LAD_RECOVERY_H := 0.5
const HUNGER_LAD_H := 3.0
const UNPAID_LAD_H := 1.0
const OFFLINE_CAP_H := 12.0
const HIRE_COST := 20
const KOZAK_COST := 60
const MARKET_REFRESH_H := 6.0
const SKIP_MIN_PER_CHERVINETS := 10.0
const FILL_CHERV_PER_H := 2.0
const REROLL_COST := 2               # покликати на ярмарку інших охочих       # наповнити будівлю одразу: червінці за годину виробництва
const FEAST_COST_TALERS := 30
const FEAST_COST_HONEY := 10
const FEAST_LAD := 20.0
const FEAST_COOLDOWN_H := 12.0
const DONATE := {"talers": [50, 5], "powder": [5, 4], "honey": [5, 3]}   # [кількість, вплив]
const SAVE_PATH := "user://khutir_save.json"
const SHIFT_H := 4.0                # довжина зміни (повинності)
const FATIGUE := [1.0, 1.0, 1.0, 0.9, 0.8, 0.7]   # за кількістю змін поспіль на одній роботі
const EVENT_ONLINE_MIN := [20.0, 40.0]  # хвилини РЕАЛЬНОГО часу між подіями під час гри
const FIRST_EVENT_MIN := 6.0
const SEASON_H := 168.0             # сезон = тиждень реального часу
const SEASON_NAMES := ["Весна", "Літо", "Осінь", "Зима"]
const YIELD := {"good": {"name": "врожайний", "mult": 1.3, "w": 1.0},
	"normal": {"name": "звичайний", "mult": 1.0, "w": 2.0},
	"bad": {"name": "неврожайний", "mult": 0.7, "w": 1.0}}
const WINTER_MULT := 0.6            # взимку поле, пасіка й кошара дають менше, і це відомо наперед
const REVEAL_H := 24.0              # без ворожки врожайність видно після першої доби сезону
const WAR_TALERS_PER := 150
const WAR_VPLYV_PER := 6

# --- Дані ---
var RES: Dictionary = {}
var BUILD: Dictionary = {}
var TRAITS: Dictionary = {}
var NAMES: Dictionary = {}
var PLACES: Dictionary = {}
var ROUTES: Dictionary = {}
var MAP: Dictionary = {}
var SICH: Dictionary = {}
var RANKS: Array = []
var EVENTS: Array = []
var GOALS: Array = []
var MOODS: Dictionary = {}
var DEEDS: Array = []
var TERRAIN: Array = []          # рядки сітки: . трава, w вода, p рілля, t ліс
var CELL := 64
var GRID := Vector2i(18, 22)

# --- Стан ---
var clock := 0.0                 # ігровий час, секунди
var speed := 1.0                 # множник швидкості для тестів
var talers := 0
var chervintsi := 0
var vplyv := 0
var lad := LAD_BASE
var res: Dictionary = {}
var buildings: Dictionary = {}   # id -> {level, ready, build_until, build_to}
var people: Array = []           # {id, name, traits, kind, job, away}
var expeditions: Array = []
var goal_index := 0
var stats: Dictionary = {}
var market: Dictionary = {}      # {candidates: [], refresh_at}
var feast_ready_at := 0.0
var events_seen: Dictionary = {}
var popups: Array = []           # черга: {type: "event"/"summary"/"expedition_done", ...}
var next_id := 1
var shift_end := 0.0
var shift_no := 1
var deeds_claimed: Dictionary = {}
var event_timer := 0.0
var season_idx := 0
var season_end := 0.0
var season_yield := "normal"
var season_forecast := ""        # що сказала ворожка ("" — не ворожила)
var lyho := 0.0                  # приховане лихо (для знаків, наступний крок)
var kitchen_recipe := "yushka"
var zahot_mode := "off"
var diet := ""
var terrain_mods := {}              # "x,y" -> нова місцевість
var khar_used := 0
var clearing: Array = []
var flags := {}                     # одноразові пояснення: raw_notice, kitchen_intro
var kurens: Array = []              # [{id, name, kozaks, party, strength, cand, cool_until, promise, grudge}]
var npcs: Array = []                # старшини: [{id, name, party, trait, rel, funds}]
var posts := {}                     # посада -> "player" / id старшини / "otaman:<курінь>" / ""
var candidates: Array = []          # id кандидатів цього циклу ("player" — ти)
var stance := {"kind": "none", "cand": "", "deal": "", "paid": 0}   # роль гравця в циклі
var honor := 50.0                   # честь
var my_party := ""                  # твоя партія, якщо балотуєшся сам
var kosh_party := "volia"           # партія чинного кошового
var election_at := 0.0
var election_warned := false
var nominated := false              # чи вже висунули кандидатів цього циклу
var decree := {"id": "", "until": 0.0, "season": -1}
var duty_free_until := 0.0
var pending_appoint: Array = []     # посади, які гравець-кошовий ще має роздати
var _envoy_acc := 0.0
var candidate := false              # чи балотується гравець (похідне від candidates)
var is_kosh := false            # [{cell: [x,y], until: clock}] — корчування своїми силами                      # що їсть хутір зараз (рецепт), "" — без бонусу
var eating_raw := false          # для UI: люди їдять сировину, бо харчу нема
var starving := false            # для UI: нема ні харчу, ні сировини
var unpaid := false              # для UI: наймитам не заплатили
var lad_history: Array = []      # останні стрибки ладу: [назва, зміна]

var _event_acc := 0.0
var _save_acc := 0.0
var _offline := false
var _offline_events := 0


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
	var t: Dictionary = _load_json("res://data/terrain.json")
	TERRAIN = t["rows"]
	CELL = int(t["cell"])
	GRID = Vector2i(TERRAIN[0].length(), TERRAIN.size())
	if not load_game():
		new_game()


func _load_json(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Не вдалося відкрити " + path)
		return {}
	return JSON.parse_string(f.get_as_text())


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
		"version": 1, "saved_real": Time.get_unix_time_from_system(),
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
	if typeof(d) != TYPE_DICTIONARY or int(d.get("version", 0)) != 1:
		return false
	clock = d["clock"]; speed = d.get("speed", 1.0)
	if OS.has_feature("tester"):
		speed = 1.0   # у збірці для тестерів час іде лише реальний
	talers = int(d["talers"]); chervintsi = int(d["chervintsi"]); vplyv = int(d["vplyv"]); lad = d["lad"]
	res = d["res"]; buildings = d["buildings"]; people = d["people"]; expeditions = d["expeditions"]
	goal_index = int(d["goal_index"]); stats = d["stats"]; market = d["market"]
	feast_ready_at = d["feast_ready_at"]; events_seen = d["events_seen"]; next_id = int(d["next_id"])
	shift_end = d.get("shift_end", clock + SHIFT_H * 3600.0); shift_no = int(d.get("shift_no", 1))
	deeds_claimed = d.get("deeds_claimed", {}); event_timer = d.get("event_timer", FIRST_EVENT_MIN * 60.0)
	for p in people:
		for k in ["mood", "last_job"]:
			if not p.has(k): p[k] = "normal" if k == "mood" else ""
		p["streak"] = int(p.get("streak", 0))
		if not p.has("sex"): p["sex"] = "m"
		p["spouse"] = int(p.get("spouse", -1)); p["grief_until"] = float(p.get("grief_until", 0.0))
	season_idx = int(d.get("season_idx", 0)); season_end = d.get("season_end", clock + SEASON_H * 3600.0)
	season_yield = d.get("season_yield", "normal"); season_forecast = d.get("season_forecast", "normal")
	lyho = d.get("lyho", 0.0)
	terrain_mods = d.get("terrain_mods", {}); khar_used = int(d.get("khar_used", 0)); clearing = d.get("clearing", [])
	flags = d.get("flags", {})
	if d.has("rada"):
		var rd: Dictionary = d["rada"]
		kurens = rd["kurens"]
		for k in kurens:
			k["kozaks"] = int(k["kozaks"]); k["strength"] = int(k["strength"])
		npcs = rd["npcs"]
		for n in npcs:
			n["rel"] = int(n["rel"]); n["funds"] = int(n["funds"])
		posts = rd["posts"]; candidates = rd["candidates"]; stance = rd["stance"]; honor = float(rd["honor"])
		stance["paid"] = int(stance.get("paid", 0))
		my_party = rd["my_party"]; kosh_party = rd["kosh_party"]; election_at = float(rd["election_at"])
		election_warned = bool(rd["election_warned"]); nominated = bool(rd["nominated"]); decree = rd["decree"]
		decree["season"] = int(decree.get("season", -1))
		duty_free_until = float(rd["duty_free_until"]); pending_appoint = rd.get("pending_appoint", [])
		_envoy_acc = float(rd.get("envoy_acc", 0.0))
		_sync_flags()
	else:
		_reset_sich()
	kitchen_recipe = d.get("kitchen_recipe", "yushka"); zahot_mode = d.get("zahot_mode", "off")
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


## Тестова кнопка: подія на хуторі просто зараз (якщо жодна не чекає).
# ================= Для тестів (меню «Тест») =================

func dev_add(what: String, n: float) -> void:
	match what:
		"talers": talers += int(n)
		"chervintsi": chervintsi += int(n)
		"vplyv": vplyv += int(n)
		"lyho": add_lyho(n)
		"lad": lad = clampf(lad + n, 0.0, 100.0)
		_:
			if res.has(what):
				res[what] = maxf(0.0, float(res[what]) + n)
	changed.emit()


func dev_fill_storage() -> void:
	for r in res:
		res[r] = maxf(float(res[r]), float(storage()))
	changed.emit()


func dev_add_person(kind: String) -> void:
	var p := _add_person(make_person(kind))
	log_msg("Для тесту прийшов %s." % p["name"])
	changed.emit()


func dev_heal() -> void:
	for p in people:
		p["sick_until"] = 0.0
	changed.emit()


func dev_pevent() -> void:
	var pool := pevent_pool()
	if not pool.is_empty():
		popups.append({"type": "pevent", "id": pool[randi() % pool.size()]})
		popup_ready.emit()


## Похід, у якому бій ще попереду.
func dev_war_expedition() -> Variant:
	for e in expeditions:
		if e["kind"] == "war" and not e.get("battle_done", true):
			return e
	return null


func dev_battle_now() -> void:
	var e = dev_war_expedition()
	if e != null:
		e["battle_at"] = clock


func dev_finish_expeditions() -> void:
	for e in expeditions:
		if not e["waiting"]:
			e["end"] = clock
	advance(1.0)


## Тренувальний бій: чоловіки з хутора (до 5), без пороху й наслідків.
func dev_battle_party() -> Array:
	var out: Array = []
	for p in people:
		if p.get("sex", "m") != "f" and not p.get("away", false) and p["kind"] in ["hero", "kozak", "naimyt"]:
			out.append(p)
	out.sort_custom(func(a, b): return a["kind"] == "hero" and b["kind"] != "hero")
	return out.slice(0, 5)


## Набір для тренувального бою: [{"kind", "trait"}] і кількість ворожих ватаг. Порожній — люди з хутора.
var dev_setup := {"units": [{"kind": "hero", "trait": ""}, {"kind": "kozak", "trait": ""}, {"kind": "kozak", "trait": "voiak"}, {"kind": "naimyt", "trait": ""}],
	"enemy_n": 4, "osavul": false, "enemy": "zaloha", "weather": "auto", "cannon": true}

const DEV_UNITS := [
	["hero", "", "Господар"], ["kozak", "", "Козак"], ["kozak", "voiak", "Козак-вояк"],
	["kozak", "buvalyi", "Козак бувалий"], ["kozak", "spivak", "Козак-співак"], ["naimyt", "", "Наймит"],
]


func dev_party() -> Array:
	var out: Array = []
	var i := 0
	for u in dev_setup["units"]:
		var p := make_person(u["kind"], "m")
		p["traits"] = [] if u["trait"] == "" else [u["trait"]]
		p["id"] = -100 - i
		if u["kind"] == "hero":
			p["name"] = "Ти"
		out.append(p)
		i += 1
	return out


func dev_battle(enemy: String, tac: String) -> Variant:
	var b = BattleSim.new()
	if dev_setup["units"].is_empty():
		b.setup(dev_battle_party(), enemy, tac, war_death_mult() < 1.0)
	else:
		b.setup(dev_party(), String(dev_setup.get("enemy", enemy)), tac, bool(dev_setup["osavul"]), int(dev_setup["enemy_n"]),
			{"weather": dev_setup.get("weather", "auto"), "deploy": true,
			"unlocks": {"strilci": true, "kinnota": true, "harmata": bool(dev_setup.get("cannon", true))}})
	return b


func force_event() -> void:
	for p in popups:
		if p["type"] == "event":
			return
	var ev := pick_event("khutir")
	if not ev.is_empty():
		popups.append({"type": "event", "event": ev["id"]})
		popup_ready.emit()


## Події під час гри рахуються в РЕАЛЬНОМУ часі, тож прискорення не засипає подіями.
## Нова подія не з'являється, поки попередня ще чекає в черзі.
func tick_events(real_sec: float) -> void:
	event_timer -= real_sec
	if event_timer > 0.0:
		return
	event_timer = randf_range(EVENT_ONLINE_MIN[0], EVENT_ONLINE_MIN[1]) * 60.0
	for p in popups:
		if p["type"] == "event":
			return
	var ev := pick_event("khutir")
	if not ev.is_empty():
		popups.append({"type": "event", "event": ev["id"]})
		popup_ready.emit()


func advance(seconds: float) -> void:
	while seconds > 0.0:
		var step := minf(seconds, 60.0)
		_sim(step)
		seconds -= step


func _sim(sec: float) -> void:
	clock += sec
	var h := sec / 3600.0

	# Виробництво
	for b in buildings:
		var bd: Dictionary = buildings[b]
		if bd["level"] > 0 and B(b).has("produces"):
			var rate := building_rate(b)
			bd["ready"] = minf(bd["ready"] + rate * h, ready_cap(b))
		# Будівництво
		if bd["build_until"] > 0.0 and clock >= bd["build_until"]:
			bd["level"] = bd["build_to"]
			bd["build_until"] = 0.0
			_normalize_slots(b)
			log_msg("Збудовано: %s (рівень %d)." % [B(b)["name"], bd["level"]])
			sfx.emit("built")
			if T(b) == "kukhnia" and not flags.get("kitchen_intro", false):
				flags["kitchen_intro"] = true
				popups.append({"type": "result", "title": "Кухня ожила",
					"text": "Тепер хутір їстиме гаряче.\n\n• Постав на кухню кухаря — без нього піч холодна.\n• Кухар бере сировину з комори (рибу, а згодом зерно й мед) і варить харч для всіх, скільки б людей не було.\n• Що варити, вирішуєш ти. Юшка просто ситна, а хліб, куліш і медові страви ще й дають бонус до роботи й ладу.\n• Страва, для якої нема звідки брати сировину, недоступна: хліб — поки нема поля, коржі — поки нема пасіки.\n• Якщо харчу нема, люди їдять сире просто з комори, і лад падає."})
				popup_ready.emit()
			changed.emit()

	# Кухня й заготівля
	_run_kitchen(h)
	_run_zahotivlia(h)

	# Їжа: спершу харч; якщо нема — сировина сухом'ятку (лад повільно падає); якщо й її нема — голод
	var need_total := home_count() * FOOD_PER_PERSON_H * h
	var need := need_total
	var got := minf(res["kharch"], need)
	res["kharch"] -= got
	need -= got
	var raw := 0.0
	if need > 0.000001:
		raw = _take_raw(need)
		need -= raw
	eating_raw = raw > 0.000001
	starving = need > 0.000001
	diet = kitchen_recipe if (not eating_raw and not starving and kitchen_ok()) else ""
	if eating_raw and not flags.get("raw_notice", false):
		flags["raw_notice"] = true
		popups.append({"type": "result", "title": "Харч скінчився",
			"text": "Готового харчу більше нема, тож люди їдять сиру рибу й зерно просто з комори. Тому добро в коморі тане, а лад потроху падає.\n\nЩоб годувати всіх як слід, потрібна кухня з кухарем." + ("" if max_level("kukhnia") >= 1 else " Відбудуй її — вона стоїть руїною біля хати.")})
		popup_ready.emit()
	if need_total > 0.0:
		if need > 0.000001:
			lad -= HUNGER_LAD_H * h * (need / need_total) * (0.5 if has_healer() else 1.0)
		if raw > 0.000001:
			lad -= RAW_EAT_LAD_H * h * (raw / need_total)
		if need <= 0.000001 and raw <= 0.000001:
			lad = move_toward(lad, lad_target(), LAD_RECOVERY_H * h)
	# Платня наймитам
	var wage := naimyt_count() * WAGE_PER_DAY / 24.0 * h
	if wage > 0.0:
		_wage_acc += wage
		if _wage_acc >= 1.0:
			var pay := int(_wage_acc)
			if talers >= pay:
				talers -= pay
				unpaid = false
			else:
				lad -= UNPAID_LAD_H * pay
				unpaid = true
			_wage_acc -= pay
	lad = clampf(lad, 0.0, 100.0)

	# Походи
	for e in expeditions:
		if e["waiting"]:
			e["end"] += sec
			continue
		if e["kind"] == "war" and not e.get("battle_done", true) and clock >= float(e["battle_at"]):
			e["battle_done"] = true
			e["waiting"] = true
			popups.append({"type": "battle", "exp": e["id"], "enemy": e["enemy"]})
			popup_ready.emit()
			continue
		if not e["event_done"] and clock >= e["event_at"]:
			e["event_done"] = true
			var ev := pick_event(e["kind"])
			if not ev.is_empty():
				e["waiting"] = true
				popups.append({"type": "event", "event": ev["id"], "exp": e["id"]})
				popup_ready.emit()
	for e in expeditions:
		if e["waiting"]:
			continue
		for i in e.get("customs", []).size():
			var c: Dictionary = e["customs"][i]
			if not c["done"] and clock >= float(c["at"]):
				c["done"] = true
				e["waiting"] = true
				popups.append({"type": "customs", "exp": e["id"], "idx": i})
				popup_ready.emit()
				break
	for e in expeditions.duplicate():
		if not e["waiting"] and clock >= e["end"]:
			_finish_expedition(e)

	_tick_clearing()
	_tick_politics(h)

	# Сезон
	while clock >= season_end:
		season_end += SEASON_H * 3600.0
		_new_season()

	# Зміна
	while clock >= shift_end:
		shift_end += SHIFT_H * 3600.0
		_new_shift()


	# Щогодинні речі
	_event_acc += h
	while _event_acc >= 1.0:
		_event_acc -= 1.0
		_hourly()


var _wage_acc := 0.0


func _hourly() -> void:
	if lad < 20.0 and randf() < 0.05:
		var leaver = _pick_leaver()
		if leaver != null:
			var sp = spouse_of(leaver)
			if sp != null and sp["kind"] != "hero" and not sp["away"]:
				log_msg("[color=#e88b6c]%s і %s покинули хутір разом: лад зовсім поганий.[/color]" % [leaver["name"], sp["name"]])
				people.erase(sp)
			else:
				log_msg("[color=#e88b6c]%s покинув хутір: лад зовсім поганий.[/color]" % leaver["name"])
				_person_gone(leaver, false)
			people.erase(leaver)
			changed.emit()
	if clock >= market["refresh_at"]:
		_refresh_market()
		changed.emit()


func _pick_leaver() -> Variant:
	for p in people:
		if p["kind"] == "naimyt" and not p["away"]:
			return p
	for p in people:
		if p["kind"] == "kozak" and not p["away"]:
			return p
	return null


func log_msg(text: String) -> void:
	log_added.emit(text)


static func fmt_time(sec: float) -> String:
	sec = maxf(0.0, sec)
	var m := int(ceil(sec / 60.0))
	if m < 60:
		return "%d хв" % m
	if m < 48 * 60:
		return "%d год %02d хв" % [m / 60, m % 60]
	return "%d д %d год" % [m / 1440, (m % 1440) / 60]


# ================= Люди =================

func _add_person(p: Dictionary) -> Dictionary:
	var sex: String = p.get("sex", "m")
	var person := {"id": next_id, "name": p.get("name", _random_name(sex)), "traits": p.get("traits", []),
		"kind": p.get("kind", "naimyt"), "job": "", "away": false, "mood": "normal", "streak": 0, "last_job": "",
		"sex": sex, "spouse": -1, "grief_until": 0.0}
	if p.has("face"):
		person["face"] = int(p["face"])
	next_id += 1
	people.append(person)
	return person


func _random_name(sex: String = "m") -> String:
	var f: Array = NAMES["first_f"] if sex == "f" else NAMES["first"]
	var l: Array = NAMES["last"]
	var last: String = l[randi() % l.size()]
	if sex == "f":
		last = female_surname(last)
	return "%s %s" % [f[randi() % f.size()], last]


func female_surname(last: String) -> String:
	if last.ends_with("ський") or last.ends_with("цький"):
		return last.substr(0, last.length() - 2) + "а"
	if last.ends_with("ий"):
		return last.substr(0, last.length() - 2) + "а"
	return last


func _random_traits(kind: String, sex: String = "m") -> Array:
	var good := ["ribalka", "khliborob", "pasichnyk", "chaban", "koval", "lisorub", "pratsovytyi", "spivak", "buvalyi"]
	var bad := ["lidachyi", "pyiak"]
	if sex == "f":
		good = ["ribalka", "khliborob", "pasichnyk", "pratsovytyi", "spivak", "buvalyi", "hospodynia", "pryalia", "znakharka", "zillia", "hospodynia", "pryalia"]
	if kind == "kozak":
		good.append("voiak")
		good.append("voiak")
	var t: Array = [good[randi() % good.size()]]
	var r := randf()
	if r < 0.3:
		t.append(bad[randi() % bad.size()])
	elif r < 0.5:
		var g2: String = good[randi() % good.size()]
		if not g2 in t:
			t.append(g2)
	return t


func make_person(kind: String, sex: String = "") -> Dictionary:
	if sex == "":
		sex = "f" if kind == "naimyt" and randf() < FEMALE_HIRE_CHANCE else "m"
	return {"name": _random_name(sex), "kind": kind, "sex": sex, "traits": _random_traits(kind, sex), "face": randi() % 1000}


## Тип жителя для рамки й легенди: hero, kozak, naimyt, rodyna, vorozhka.
func person_type(p: Dictionary) -> String:
	match p.get("kind", "naimyt"):
		"hero": return "hero"
		"vorozhka": return "vorozhka"
		"druzhyna": return "rodyna"
		"kozak": return "kozak"
	return "naimyt"


## Назва файла портрета: варіант обличчя стабільний для людини; у жінок вінок змінюється на очіпок після весілля.
func portrait_key(p: Dictionary) -> String:
	var t := person_type(p)
	if t == "hero" or t == "vorozhka":
		return t
	var seed: int = int(p["face"]) if p.has("face") else (int(p["id"]) * 7 + 3 if p.has("id") else absi(String(p.get("name", "")).hash()))
	if p.get("sex", "m") == "f":
		return "f%d_%s" % [seed % 6, "m" if int(p.get("spouse", -1)) >= 0 else "s"]
	if t == "naimyt":
		return "naimyt%d" % (seed % 5)
	return "kozak%d" % (seed % 6)


func trait_name(t: String, p: Dictionary) -> String:
	if p.get("sex", "m") == "f" and TRAITS[t].has("name_f"):
		return TRAITS[t]["name_f"]
	return TRAITS[t]["name"]


# ================= Пари =================

func spouse_of(p: Dictionary) -> Variant:
	if int(p.get("spouse", -1)) < 0:
		return null
	return person_by_id(int(p["spouse"]))


func is_single(p: Dictionary) -> bool:
	return int(p.get("spouse", -1)) < 0 and p["kind"] != "vorozhka"


func couples_home() -> int:
	var n := 0
	for p in people:
		var s = spouse_of(p)
		if s != null and p.get("sex", "m") == "m" and not p["away"] and not s["away"]:
			n += 1
	return n


## З ким ця людина може побратися: вільні вдома, протилежної статі.
func match_candidates(p: Dictionary) -> Array:
	var out: Array = []
	for q in people:
		if q != p and is_single(q) and not q["away"] and q.get("sex", "m") != p.get("sex", "m"):
			out.append(q)
	return out


func wedding_reason(p: Dictionary) -> String:
	if not is_single(p):
		return "Уже в парі"
	if p["away"]:
		return "Зараз у дорозі"
	if talers < WEDDING_TALERS:
		return "На весілля треба %d тал." % WEDDING_TALERS
	if res["honey"] < WEDDING_HONEY:
		return "На весілля треба %d меду" % WEDDING_HONEY
	return ""


func marry(a_id: int, b_id: int) -> bool:
	var a = person_by_id(a_id)
	var b = person_by_id(b_id)
	if a == null or b == null or a == b or a.get("sex", "m") == b.get("sex", "m"):
		return false
	if wedding_reason(a) != "" or wedding_reason(b) != "":
		return false
	talers -= WEDDING_TALERS
	res["honey"] -= WEDDING_HONEY
	_pair(a, b)
	lad = minf(100.0, lad + WEDDING_LAD)
	_note_lad("весілля", WEDDING_LAD)
	var groom: Dictionary = a if a.get("sex", "m") == "m" else b
	var bride: Dictionary = b if groom == a else a
	_wedding_popup(groom, bride, "Гуляли до ранку, аж музики охрипли.")
	return true


func svaty_reason(p: Dictionary) -> String:
	if p.get("sex", "m") != "m":
		return "Сватів посилає козак"
	var r := wedding_reason(p)
	if r != "":
		return r
	if talers < SVATY_TALERS + WEDDING_TALERS:
		return "Сватам і на весілля треба %d тал." % (SVATY_TALERS + WEDDING_TALERS)
	if free_housing() <= 0:
		return "У хаті нема місця для молодої"
	return ""


## Посватати дівчину з округи: вона приходить на хутір дружиною.
func send_svaty(pid: int) -> bool:
	var p = person_by_id(pid)
	if p == null or svaty_reason(p) != "":
		return false
	talers -= SVATY_TALERS + WEDDING_TALERS
	res["honey"] -= WEDDING_HONEY
	var bride := _add_person(make_person("druzhyna", "f"))
	_pair(p, bride)
	lad = minf(100.0, lad + WEDDING_LAD)
	_note_lad("весілля", WEDDING_LAD)
	_wedding_popup(p, bride, "Свати повернулися з рушниками, а за ними й молода зі скринею.")
	return true


func _pair(a: Dictionary, b: Dictionary) -> void:
	a["spouse"] = b["id"]
	b["spouse"] = a["id"]


func _wedding_popup(groom: Dictionary, bride: Dictionary, line: String) -> void:
	var pair_txt := "Ти і %s тепер пара" % bride["name"] if groom["kind"] == "hero" else "%s і %s тепер пара" % [groom["name"], bride["name"]]
	var tr: Array[String] = []
	for t in bride["traits"]:
		tr.append(trait_name(t, bride))
	var txt := "%s %s. Лад +%d.\n\n%s: %s." % [line, pair_txt, int(WEDDING_LAD), bride["name"], ", ".join(tr)]
	log_msg("Весілля: %s і %s." % [groom["name"], bride["name"]])
	popups.append({"type": "result", "title": "Весілля на хуторі", "text": txt})
	popup_ready.emit()
	sfx.emit("wedding")
	changed.emit()


## Людина пішла з хутора назавжди. died — загинула; інакше пішла сама.
func _person_gone(p: Dictionary, died: bool) -> void:
	var s = spouse_of(p)
	if s == null:
		return
	s["spouse"] = -1
	if died:
		s["grief_until"] = clock + GRIEF_H * 3600.0
		lad -= GRIEF_LAD
		_note_lad("горе в родині", -GRIEF_LAD)
		sfx.emit("sad")
		log_msg("[color=#e88b6c]%s у жалобі.[/color]" % s["name"])


func grieving(p: Dictionary) -> bool:
	return clock < float(p.get("grief_until", 0.0))


func spouse_away(p: Dictionary) -> bool:
	var s = spouse_of(p)
	return s != null and s["away"] and not p["away"]


## Як родинні справи впливають на роботу людини.
func family_mult(p: Dictionary) -> float:
	if grieving(p):
		return GRIEF_MULT
	if spouse_away(p):
		return MISSING_MULT
	return 1.0


func can_go_kind(p: Dictionary, kind: String) -> bool:
	if not can_go(p):
		return false
	return not (kind == "war" and p.get("sex", "m") == "f")


func has_healer() -> bool:
	for p in people:
		if "znakharka" in p["traits"] and not p["away"]:
			return true
	return false


func person_by_id(pid: int) -> Variant:
	for p in people:
		if int(p["id"]) == pid:
			return p
	return null


func home_count() -> int:
	var n := 0
	for p in people:
		if not p["away"]:
			n += 1
	return n


func naimyt_count() -> int:
	var n := 0
	for p in people:
		if p["kind"] == "naimyt":
			n += 1
	return n


func housing() -> int:
	var n := 0
	for b in of_type("hata", 1):
		n += int(BUILD["hata"]["housing"][buildings[b]["level"] - 1])
	return n


func free_housing() -> int:
	return housing() - people.size()


func trait_names(p: Dictionary) -> String:
	var out: Array[String] = []
	for t in p["traits"]:
		out.append(trait_name(t, p))
	return ", ".join(out)


func kind_name(k: String, sex: String = "m") -> String:
	if sex == "f":
		return {"naimyt": "наймичка", "druzhyna": "з родини", "kozak": "козачка"}.get(k, k)
	return {"hero": "господар", "kozak": "козак", "naimyt": "наймит", "vorozhka": "ворожка", "druzhyna": "з родини"}.get(k, k)


func trait_mult(p: Dictionary, b: String) -> float:
	var ty := T(b) if buildings.has(b) else b
	var m := 1.0
	for t in p["traits"]:
		var w: Dictionary = TRAITS[t].get("work", {})
		m *= float(w.get(ty, 1.0)) * float(w.get("all", 1.0))
	return m


func mood_mult(p: Dictionary) -> float:
	return float(MOODS[p.get("mood", "normal")]["mult"])


## Скільки змін поспіль людина відпрацює на цій роботі, якщо поставити її туди зараз.
func streak_for(p: Dictionary, b: String) -> int:
	if b == "":
		return 0
	return int(p.get("streak", 0)) + 1 if b == p.get("last_job", "") else 1


func fatigue_mult(p: Dictionary, b: String) -> float:
	return float(FATIGUE[mini(streak_for(p, b), FATIGUE.size() - 1)])


## На яке місце потрапить людина в будівлі b: де вже стоїть, або куди її поставить assign().
func slot_for(p: Dictionary, b: String) -> String:
	if p["job"] == b and p.get("slot", "") != "":
		return p["slot"]
	var bases := workers_in(b, "base")
	if bases.size() < base_slots(b):
		return "base"
	for x in bases:
		if trait_mult(p, b) > trait_mult(x, b):
			return "base"
	return "extra"


## Основні місця — постійні працівники: лише риси. Додаткові — повинність: риси × настрій × утома.
func work_mult(p: Dictionary, b: String) -> float:
	if is_sick(p):
		return 0.0
	if slot_for(p, b) == "base":
		return trait_mult(p, b) * family_mult(p)
	return trait_mult(p, b) * mood_mult(p) * fatigue_mult(p, b) * family_mult(p)


func on_shift(p: Dictionary) -> bool:
	return p["job"] != "" and p.get("slot", "") == "extra"


func any_on_shift() -> bool:
	for p in people:
		if on_shift(p) and not p["away"]:
			return true
	return false


## «Розставити на зміну»: на додаткові місця будівлі ставимо тих, у кого зараз найкращий множник.
## Беремо людей без роботи та тих, хто вже стоїть на додаткових місцях цієї будівлі.
func auto_shift(b: String) -> void:
	if extra_slots(b) <= 0:
		return
	for p in workers_in(b, "extra"):
		p["job"] = ""
		p["slot"] = ""
	var cand: Array = people.filter(func(p): return not p["away"] and p["kind"] != "vorozhka" and p["job"] == "")
	cand.sort_custom(func(a, c):
		return trait_mult(a, b) * mood_mult(a) * fatigue_mult(a, b) > trait_mult(c, b) * mood_mult(c) * fatigue_mult(c, b))
	var free_n := extra_slots(b)
	for p in cand:
		if free_n <= 0:
			break
		if float(MOODS[p["mood"]]["mult"]) <= 0.0:
			continue
		p["job"] = b
		p["slot"] = "extra"
		free_n -= 1
	_normalize_slots(b)
	log_msg("%s: розставили на зміну." % B(b)["name"])
	changed.emit()


func _new_shift() -> void:
	shift_no += 1
	var spivak := false
	for p in people:
		if "spivak" in p["traits"] and not p["away"]:
			spivak = true
	for p in people:
		if p["away"]:
			continue
		var rested: bool = p["job"] == ""
		if rested or p.get("slot", "") == "base":
			# постійні працівники не втомлюються й не мають настрою дня
			p["streak"] = 0
			p["last_job"] = ""
		else:
			p["streak"] = streak_for(p, p["job"])
			p["last_job"] = p["job"]
		p["mood"] = "normal" if p.get("slot", "") == "base" and not rested else _roll_mood(p, rested, spivak)
	if any_on_shift():
		log_msg("Нова зміна: у людей на додаткових місцях новий настрій.")
	changed.emit()


func _roll_mood(p: Dictionary, rested: bool, spivak: bool) -> String:
	if rested and randf() < 0.6:
		return "rested"
	var total := 0.0
	var w := {}
	for m in MOODS:
		var x := float(MOODS[m]["weight"])
		if m == "hangover" and "pyiak" in p["traits"]:
			x += 4.0
		if m == "inspired" and spivak:
			x += 2.0
		if m == "homesick" and "spivak" in p["traits"]:
			x = 0.0
		if m == "sick" and has_healer():
			x = 0.0
		w[m] = x
		total += x
	var r := randf() * total
	for m in w:
		r -= w[m]
		if r <= 0.0:
			return m
	return "normal"


func mood_name(p: Dictionary) -> String:
	return MOODS[p.get("mood", "normal")]["name"]


func lad_target() -> float:
	var t := LAD_BASE
	for p in people:
		if "spivak" in p["traits"] and not p["away"]:
			t += 5.0
	if diet != "":
		t += float(RECIPES[diet]["lad"])
	t += minf(COUPLE_LAD * couples_home(), COUPLE_LAD_MAX)
	t += politics_lad()
	t += lyho_lad()
	return minf(t, 95.0)


## Бонус раціону до всієї роботи.
func diet_mult() -> float:
	if diet == "":
		return 1.0
	var m := 1.0 + float(RECIPES[diet]["work"])
	for p in workers_of_type("kukhnia"):
		if "hospodynia" in p["traits"]:
			m += float(TRAITS["hospodynia"]["diet"])
			break
	return m


func lad_mult() -> float:
	return 0.7 + lad / 100.0 * 0.6


func workers(b: String) -> Array:
	var out: Array = []
	for p in people:
		if p["job"] == b and not p["away"]:
			out.append(p)
	return out


func base_slots(b: String) -> int:
	var lvl: int = buildings[b]["level"]
	if lvl <= 0 or not B(b).has("base"):
		return 0
	return int(B(b)["base"][lvl - 1])


func extra_slots(b: String) -> int:
	var lvl: int = buildings[b]["level"]
	if lvl <= 0 or not B(b).has("extra"):
		return 0
	return int(B(b)["extra"][lvl - 1])


func slots(b: String) -> int:
	return base_slots(b) + extra_slots(b)


func workers_in(b: String, slot: String) -> Array:
	return workers(b).filter(func(p): return p.get("slot", "base") == slot)


## Основні місця займають найвправніші за рисами; решта — на додаткових (повинність змінами).
func _normalize_slots(b: String) -> void:
	var ws := workers(b)
	ws.sort_custom(func(x, y): return trait_mult(x, b) > trait_mult(y, b))
	var nb := base_slots(b)
	for i in ws.size():
		var p: Dictionary = ws[i]
		var new_slot := "base" if i < nb else "extra"
		if p.get("slot", "") != new_slot:
			p["slot"] = new_slot
			if new_slot == "base":
				p["streak"] = 0
				p["mood"] = "normal"


func assign(pid: int, b: String) -> void:
	var p = person_by_id(pid)
	if p == null or p["away"] or p["kind"] == "vorozhka":
		return
	if b != "" and (not buildings.has(b) or buildings[b]["level"] <= 0):
		return
	if b != "" and workers(b).size() >= slots(b):
		return
	var old: String = p["job"]
	p["job"] = b
	p["slot"] = ""
	if b != "":
		p["slot"] = "extra"
		_normalize_slots(b)
	if old != "" and old != b:
		_normalize_slots(old)
	changed.emit()


## Хто може піти в похід: без роботи або з додаткового місця.
func can_go(p: Dictionary) -> bool:
	if p["away"] or p["kind"] == "vorozhka":
		return false
	return p["job"] == "" or p.get("slot", "") == "extra"


# ================= Будівлі =================

func building_rate(b: String) -> float:
	var bd: Dictionary = buildings[b]
	if bd["level"] <= 0 or not (B(b).has("produces") or B(b).has("converts")):
		return 0.0
	var base: float = B(b)["rate"]
	var r := 0.0
	for p in workers(b):
		r += base * work_mult(p, b)
	var fm := forest_mult(b) if B(b).get("terrain", "") == "near_forest" else 1.0
	var hm := honey_mult() if B(b).get("produces", "") == "honey" else 1.0
	return r * LEVEL_MULT[bd["level"] - 1] * lad_mult() * season_mult(b) * diet_mult() * fm * hm


func ready_cap(b: String) -> float:
	return maxf(10.0, building_rate(b) * READY_CAP_HOURS)


## Яке добро вже заповнило комору (для попередження вгорі).
func full_goods() -> Array[String]:
	var out: Array[String] = []
	var cap := storage()
	for r in ["wood", "fish", "grain", "honey", "wool", "powder", "salt", "pryp"]:
		if res[r] >= cap - 0.5:
			out.append(RES[r]["name"].to_lower())
	return out


func storage() -> int:
	var n := 0
	for b in of_type("komora", 1):
		n += int(BUILD["komora"]["storage"][buildings[b]["level"] - 1])
	return maxi(n, 40)


func defense() -> float:
	var d := 0.0
	for p in workers_of_type("varta"):
		var m := 1.0
		for t in p["traits"]:
			m *= float(TRAITS[t].get("defense", 1.0))
		d += float(BUILD["varta"]["defense"]) * m
	return d + minf(res["powder"], 10.0)


func collect(b: String) -> int:
	var bd: Dictionary = buildings[b]
	var r: String = B(b).get("produces", "")
	if r == "":
		return 0
	var room := maxf(0.0, storage() - res[r])
	var amount := floorf(minf(bd["ready"], room))
	if amount <= 0.0:
		return 0
	bd["ready"] -= amount
	res[r] += amount
	stats["collected"][r] = stats["collected"].get(r, 0) + int(amount)
	sfx.emit("collect")
	changed.emit()
	return int(amount)


func build_cost(b: String) -> int:
	var lvl: int = buildings[b]["level"]
	if lvl >= 3:
		return -1
	return int(B(b)["cost"][lvl])


func build_wood(b: String) -> int:
	var lvl: int = buildings[b]["level"]
	if lvl >= 3 or not B(b).has("wood"):
		return 0
	return int(B(b)["wood"][lvl])


## Чи є все, що потрібно цій будівлі (наприклад, кухні — ставок як джерело їжі).
func needs_reason(t: String) -> String:
	var nd: Dictionary = BUILD[t].get("needs", {})
	for need in nd:
		if max_level(need) < int(nd[need]):
			if t == "kukhnia":
				return "Спершу потрібне джерело їжі: відбудуй ставок"
			return "Спершу потрібна будівля: %s" % BUILD[need]["name"].to_lower()
	return ""


func new_wood(t: String) -> int:
	return int(BUILD[t]["wood"][0]) if BUILD[t].has("wood") else 0


func build_time(b: String) -> float:
	var lvl: int = buildings[b]["level"]
	return float(B(b)["time_min"][mini(lvl, 2)]) * 60.0


func build_block_reason(b: String) -> String:
	var bd: Dictionary = buildings[b]
	if bd["build_until"] > 0.0:
		return "Уже будується"
	if bd["level"] >= 3:
		return "Найвищий рівень"
	if bd["level"] == 0 and rank_index() < type_rank(T(b)):
		return "Потрібне звання: %s" % RANKS[type_rank(T(b))]["name"]
	if buildings[b]["level"] == 0 and needs_reason(T(b)) != "":
		return needs_reason(T(b))
	if talers < build_cost(b):
		return "Бракує талерів"
	if res["wood"] < build_wood(b):
		return "Бракує дерева: треба %d, є %d" % [build_wood(b), int(res["wood"])]
	return ""


func start_build(b: String) -> void:
	if build_block_reason(b) != "":
		return
	var bd: Dictionary = buildings[b]
	talers -= build_cost(b)
	res["wood"] -= build_wood(b)
	bd["build_to"] = bd["level"] + 1
	bd["build_until"] = clock + build_time(b)
	log_msg("Почали будувати: %s." % B(b)["name"])
	sfx.emit("build")
	changed.emit()


# ================= Наповнити одразу (за червінці) =================

func fill_cost(b: String) -> int:
	var rate := building_rate(b)
	if rate <= 0.0:
		return -1
	var missing: float = ready_cap(b) - float(buildings[b]["ready"])
	if missing < 1.0:
		return 0
	return maxi(1, int(ceil(missing / rate * FILL_CHERV_PER_H)))


func fill_reason(b: String) -> String:
	var bd: Dictionary = buildings[b]
	if bd["level"] <= 0 or not B(b).has("produces"):
		return "Ця будівля нічого не виробляє"
	if bd["build_until"] > 0.0:
		return "Будується"
	if building_rate(b) <= 0.0:
		return "Нікому працювати: постав людей"
	if fill_cost(b) == 0:
		return "Уже повно, збирай"
	if chervintsi < fill_cost(b):
		return "Треба %d червінців" % fill_cost(b)
	return ""


func fill_now(b: String) -> void:
	if fill_reason(b) != "":
		return
	chervintsi -= fill_cost(b)
	buildings[b]["ready"] = ready_cap(b)
	sfx.emit("coin")
	changed.emit()


func skip_cost(b: String) -> int:
	var rem: float = buildings[b]["build_until"] - clock
	return maxi(1, int(ceil(rem / 60.0 / SKIP_MIN_PER_CHERVINETS)))


func skip_build(b: String) -> void:
	var bd: Dictionary = buildings[b]
	if bd["build_until"] <= 0.0:
		return
	var c := skip_cost(b)
	if chervintsi < c:
		return
	chervintsi -= c
	bd["build_until"] = clock
	_sim(0.001)
	changed.emit()


# ================= Лад, гуляння =================

func feast_reason() -> String:
	if clock < feast_ready_at:
		return "Ще не відгуляли минуле (%s)" % fmt_time(feast_ready_at - clock)
	if talers < FEAST_COST_TALERS or res["honey"] < FEAST_COST_HONEY:
		return "Потрібно %d тал. і %d меду" % [FEAST_COST_TALERS, FEAST_COST_HONEY]
	return ""


func feast() -> void:
	if feast_reason() != "":
		return
	talers -= FEAST_COST_TALERS
	res["honey"] -= FEAST_COST_HONEY
	lad = minf(100.0, lad + FEAST_LAD)
	_note_lad("Гуляння", FEAST_LAD)
	feast_ready_at = clock + FEAST_COOLDOWN_H * 3600.0
	log_msg("Хутір гуляв до ранку. Лад піднявся.")
	sfx.emit("wedding")
	changed.emit()


# ================= Ярмарок і Січ =================

func sell_price(r: String) -> float:
	return float(RES[r]["sell"])


func buy_price(r: String) -> int:
	return maxi(1, int(round(float(RES[r]["buy"]) * buy_mult())))


func sell(r: String, qty: int) -> void:
	var n := mini(qty, int(res[r]))
	if n <= 0:
		return
	var got := int(round(n * sell_price(r)))
	res[r] -= n
	talers += got
	stats["earned"] = int(stats["earned"]) + got
	log_msg("Продано: %s ×%d за %d тал." % [RES[r]["name"], n, got])
	sfx.emit("coin")
	changed.emit()


func buy(r: String, qty: int) -> void:
	var n := 0
	while n < qty and talers >= buy_price(r) and res[r] < storage():
		talers -= buy_price(r)
		res[r] += 1
		n += 1
	if n > 0:
		log_msg("Куплено: %s ×%d." % [RES[r]["name"], n])
	sfx.emit("coin")
	changed.emit()


func _refresh_market() -> void:
	var c: Array = []
	for i in 3:
		c.append(make_person("naimyt"))
	market["candidates"] = c
	market["refresh_at"] = clock + MARKET_REFRESH_H * 3600.0


func reroll_market() -> void:
	if chervintsi < REROLL_COST:
		return
	chervintsi -= REROLL_COST
	_refresh_market()
	changed.emit()


func hire(i: int) -> void:
	var c: Array = market["candidates"]
	if i >= c.size() or talers < HIRE_COST or free_housing() <= 0:
		return
	talers -= HIRE_COST
	var p := _add_person(c[i])
	c.remove_at(i)
	log_msg("На хутір прийшов %s." % p["name"])
	sfx.emit("coin")
	changed.emit()


func call_kozak() -> void:
	if talers < KOZAK_COST or free_housing() <= 0 or rank_index() < 1:
		return
	talers -= KOZAK_COST
	var p := _add_person(make_person("kozak"))
	log_msg("Із Січі прийшов козак %s." % p["name"])
	changed.emit()


func donate(what: String) -> void:
	var amount: int = DONATE[what][0]
	var gain: int = DONATE[what][1]
	if what == "talers":
		if talers < amount:
			return
		talers -= amount
	else:
		if res[what] < amount:
			return
		res[what] -= amount
	gain = int(round(gain * donate_mult()))
	vplyv += gain
	log_msg("Внесок до Коша: вплив +%d." % gain)
	changed.emit()


# ================= Рада й вибори кошового =================
# Цикл — рік гри (4 тижні). Тижні 1–2: посади працюють, кошовий видає накази.
# Тижні 3–4: висування кандидатів, угоди й кампанія. Потім рада.

func _reset_sich() -> void:
	kurens = []
	for k in SICH.get("kurens", []):
		var kk: Dictionary = k.duplicate(true)
		kk["cool_until"] = 0.0
		kk["cand"] = ""
		kk["promise"] = false
		kk["grudge"] = false
		kurens.append(kk)
	npcs = []
	var names: Array = SICH.get("npc_names", []).duplicate()
	names.shuffle()
	var plist := ["volia", "volia", "volia", "korona", "korona", "porta", "porta", "moskva", "moskva", "volia", "korona", "porta"]
	var tlist: Array = SICH.get("traits", {}).keys()
	for i in mini(12, names.size()):
		npcs.append({"id": "npc%d" % i, "name": names[i], "party": plist[i], "trait": tlist[i % tlist.size()],
			"rel": 0, "funds": 60})
	posts = {}
	# стартова старшина: кошовий від волі, решта — хто з ким
	posts["kosh"] = _npc_of_party("volia", [])
	var used: Array = [posts["kosh"]]
	for p in POSTS:
		if p == "kosh":
			continue
		var pick: String = npcs[randi() % npcs.size()]["id"]
		while pick in used:
			pick = npcs[randi() % npcs.size()]["id"]
		posts[p] = pick
		used.append(pick)
	candidates = []
	stance = {"kind": "none", "cand": "", "deal": "", "paid": 0}
	honor = 50.0
	my_party = ""
	kosh_party = "volia"
	election_at = clock + YEAR_H * 3600.0
	election_warned = false
	nominated = false
	decree = {"id": "", "until": 0.0, "season": -1}
	duty_free_until = 0.0
	pending_appoint = []
	_envoy_acc = 0.0
	_sync_flags()


func _sync_flags() -> void:
	candidate = "player" in candidates
	is_kosh = posts.get("kosh", "") == "player"


func _npc_of_party(party: String, exclude: Array) -> String:
	for n in npcs:
		if n["party"] == party and not n["id"] in exclude:
			return n["id"]
	for n in npcs:
		if not n["id"] in exclude:
			return n["id"]
	return ""


func npc_by_id(id: String) -> Variant:
	for n in npcs:
		if n["id"] == id:
			return n
	return null


func party_name(p: String) -> String:
	return SICH["parties"][p]["name"]


func kuren_by_id(id: String) -> Variant:
	for k in kurens:
		if k["id"] == id:
			return k
	return null


## Ім'я того, хто обіймає посаду чи балотується: «ти», старшина чи отаман куреня.
func holder_name(id: String) -> String:
	if id == "player":
		return "ти"
	if id.begins_with("otaman:"):
		var k = kuren_by_id(id.substr(7))
		return "отаман (%s курінь)" % k["name"] if k != null else "отаман"
	var n = npc_by_id(id)
	return n["name"] if n != null else "—"


func cand_party(id: String) -> String:
	if id == "player":
		return my_party
	var n = npc_by_id(id)
	return n["party"] if n != null else "none"


func has_post(p: String) -> bool:
	return posts.get(p, "") == "player"


func player_posts() -> Array:
	var out: Array = []
	for p in POSTS:
		if has_post(p):
			out.append(p)
	return out


func phase() -> String:
	return "campaign" if clock >= election_at - CAMPAIGN_H * 3600.0 else "between"


## Сила агітації залежить від честі: 50 — звичайна, 100 — у 1.4 раза сильніша, 0 — у 0.6.
func honor_mult() -> float:
	return 0.6 + honor / 125.0


func _honor(d: float, why: String) -> void:
	honor = clampf(honor + d, 0.0, 100.0)
	log_msg("Честь %+d: %s." % [int(d), why])


# ---------- Політика ----------

func _season_decree(id: String) -> bool:
	return decree["id"] == id and clock < float(decree["until"])


func duty() -> float:
	if clock < duty_free_until:
		return 0.0
	match kosh_party:
		"porta": return 0.05
		"moskva": return 0.25
	return DUTY


func war_mult() -> float:
	var m := 1.0
	match kosh_party:
		"volia": m = 1.25
		"korona": m = 0.8
	if has_post("osavul"):
		m *= 1.2
	if _season_decree("pokhid"):
		m *= 1.5
	return m


func donate_mult() -> float:
	match kosh_party:
		"volia": return 1.2
		"moskva": return 0.7
	return 1.0


func buy_mult() -> float:
	var m := 0.85 if kosh_party == "korona" else 1.0
	if _season_decree("yarmarok"):
		m *= 0.8
	return m


func expedition_speed() -> float:
	return 0.75 if has_post("oboz") else 1.0


func supplies_mult() -> float:
	return 0.75 if has_post("oboz") else 1.0


func war_death_mult() -> float:
	return 0.5 if has_post("osavul") else 1.0


func event_bonus() -> float:
	return 0.15 if has_post("suddia") else 0.0


func politics_lad() -> float:
	var t := 0.0
	if has_post("suddia"):
		t += 5.0
	if _season_decree("mir"):
		t += 8.0
	return t


# ---------- Фази й щоденне ----------

func _tick_politics(h: float) -> void:
	_envoy_acc += h
	while _envoy_acc >= 24.0:
		_envoy_acc -= 24.0
		_daily_politics()
	if not nominated and phase() == "campaign":
		nominate()
	if not election_warned and clock >= election_at - ELECTION_WARN_H * 3600.0:
		election_warned = true
		popups.append({"type": "result", "title": "Скликають раду",
			"text": "За тиждень на Січі вибиратимуть кошового. Курені шумлять, кандидати сиплють грішми.\n\nЧас вирішити, з ким ти."})
		popup_ready.emit()
	if clock >= election_at:
		hold_election()


func _daily_politics() -> void:
	_daily_lyho()
	_maybe_pevent()
	if kosh_party == "moskva":
		add_lyho(1.0)
	if has_post("skarb"):
		talers += 20
	if has_post("pysar"):
		vplyv += 3
	_envoy_visit()
	if phase() == "campaign" and nominated:
		_npc_campaign()


func _envoy_visit() -> void:
	var w: Dictionary = SICH["envoys"]
	var r := randf()
	var acc := 0.0
	var party := "moskva"
	for p in w:
		acc += float(w[p])
		if r <= acc:
			party = p
			break
	if phase() == "campaign" and nominated:
		# у кампанію посланці фінансують «свого» кандидата
		for c in candidates:
			if c != "player" and cand_party(c) == party:
				npc_by_id(c)["funds"] = int(npc_by_id(c)["funds"]) + 25
				return
	var k: Dictionary = kurens[randi() % kurens.size()]
	_shift_party(k, party, ENVOY_SHIFT)
	log_msg(SICH["envoy_lines"][party] % k["name"])


## Схильність куреня до партії (між виборами).
func _shift_party(k: Dictionary, party: String, amt: int) -> void:
	if k["party"] == party:
		k["strength"] = mini(100, int(k["strength"]) + amt)
	elif k["party"] == "none":
		k["party"] = party
		k["strength"] = amt
	else:
		k["strength"] = int(k["strength"]) - amt
		if int(k["strength"]) < 0:
			k["party"] = "none"
			k["strength"] = 0


## Підтримка куреня в кампанії: за кандидата.
func _shift_cand(k: Dictionary, cand: String, amt: int) -> void:
	if k["cand"] == cand:
		k["strength"] = mini(100, int(k["strength"]) + amt)
	elif k["cand"] == "":
		k["cand"] = cand
		k["strength"] = amt
	else:
		k["strength"] = int(k["strength"]) - amt
		if int(k["strength"]) < 0:
			k["cand"] = ""
			k["strength"] = 0


func _npc_campaign() -> void:
	for c in candidates:
		if c == "player":
			continue
		var n: Dictionary = npc_by_id(c)
		n["funds"] = int(n["funds"]) + 10
		var spend := NPC_SPEND
		var times := 2 if n["trait"] == "shchedryi" else 1
		for t in times:
			if int(n["funds"]) < spend:
				break
			# найслабший чужий чи невизначений курінь
			var best = null
			for k in kurens:
				if k["cand"] == c:
					continue
				if best == null or int(k["strength"]) < int(best["strength"]):
					best = k
			if best == null:
				break
			n["funds"] = int(n["funds"]) - spend
			_shift_cand(best, c, NPC_SHIFT)


## Висування: 3–4 кандидати, курені стають за кандидата своєї партії.
func nominate() -> void:
	nominated = true
	candidates = []
	var incumbent: String = posts.get("kosh", "")
	if incumbent != "" and incumbent != "player":
		candidates.append(incumbent)
	for party in ["volia", "korona", "porta", "moskva"]:
		var has := false
		for c in candidates:
			if cand_party(c) == party:
				has = true
		if has:
			continue
		if party in ["korona", "porta"] and randf() < 0.35:
			continue
		var pick := _npc_of_party(party, candidates)
		if pick != "" and cand_party(pick) == party:
			candidates.append(pick)
	# щонайменше троє: якщо Корона й Порта обидві промовчали — висувається одна з них
	if candidates.size() < 3:
		for party in ["korona", "porta"].duplicate():
			var pick := _npc_of_party(party, candidates)
			if candidates.size() < 3 and pick != "" and cand_party(pick) == party and not pick in candidates:
				candidates.append(pick)
	stance = {"kind": "none", "cand": "", "deal": "", "paid": 0}
	for k in kurens:
		k["cand"] = ""
		k["promise"] = false
		k["cool_until"] = 0.0
		for c in candidates:
			if cand_party(c) == k["party"]:
				k["cand"] = c
		if k["cand"] == "":
			k["strength"] = 0
		if k.get("grudge", false):
			k["strength"] = int(k["strength"]) / 2
			k["grudge"] = false
	var lines: Array[String] = ["На Січі висунули кандидатів у кошові:"]
	for c in candidates:
		var n: Dictionary = npc_by_id(c)
		lines.append("• %s — %s, %s" % [n["name"], party_name(n["party"]).to_lower(), SICH["traits"][n["trait"]]["name"]])
	lines.append("\nДо ради два тижні. Можна фінансувати кандидата, підтримати фаворита або, якщо маєш звання, висунутися самому.")
	popups.append({"type": "result", "title": "Висування кандидатів", "text": "\n".join(lines)})
	popup_ready.emit()
	_sync_flags()
	changed.emit()


# ---------- Роль гравця ----------

func set_my_party(p: String) -> void:
	if not SICH["parties"].has(p) or not SICH["parties"][p]["player"] or candidate:
		return
	my_party = p
	changed.emit()


func candidate_reason() -> String:
	if phase() != "campaign" or not nominated:
		return "Висування — за два тижні до ради"
	if candidate:
		return "Ти вже кандидат"
	if stance["kind"] != "none":
		return "Ти вже обрав роль у цих виборах"
	if my_party == "":
		return "Спершу обери свою партію"
	if rank_index() < CANDIDATE_RANK:
		return "Балотуються зі званням «%s»" % RANKS[CANDIDATE_RANK]["name"]
	return ""


func become_candidate() -> void:
	if candidate_reason() != "":
		return
	candidates.append("player")
	stance = {"kind": "self", "cand": "player", "deal": "", "paid": 0}
	_sync_flags()
	log_msg("Ти висунувся в кошові від партії «%s»." % party_name(my_party))
	changed.emit()


func sponsor_reason(cand: String, amount: int) -> String:
	if phase() != "campaign" or not nominated:
		return "Кандидатів ще не висунули"
	if not cand in candidates or cand == "player":
		return "Такого кандидата нема"
	if stance["kind"] != "none" and not (stance["kind"] == "sponsor" and stance["cand"] == cand):
		return "Ти вже обрав роль у цих виборах"
	if talers < amount:
		return "Треба %d тал." % amount
	if honor < DEAL_MIN_HONOR:
		return "З тобою не домовляються: честі замало"
	return ""


## Фінансувати кандидата: гроші йдуть йому на кампанію, угода — що отримаєш після перемоги.
func sponsor(cand: String, amount: int, deal: String) -> void:
	if sponsor_reason(cand, amount) != "":
		return
	talers -= amount
	var n: Dictionary = npc_by_id(cand)
	n["funds"] = int(n["funds"]) + amount
	n["rel"] = int(n["rel"]) + amount / 10
	stance = {"kind": "sponsor", "cand": cand, "deal": deal if stance["kind"] != "sponsor" else stance["deal"],
		"paid": int(stance.get("paid", 0)) + amount}
	log_msg("Ти дав %s %d тал. на кампанію. Угода: %s." % [n["name"], amount, SICH["deals"][stance["deal"]]["name"]])
	sfx.emit("coin")
	changed.emit()


func endorse_reason(cand: String) -> String:
	if phase() != "campaign" or not nominated:
		return "Кандидатів ще не висунули"
	if stance["kind"] != "none":
		return "Ти вже обрав роль у цих виборах"
	if vplyv < ENDORSE_VPLYV:
		return "Треба %d впливу" % ENDORSE_VPLYV
	return ""


## Підтримати кандидата своїм іменем: дешево, кілька куренів схиляються до нього.
func endorse(cand: String) -> void:
	if endorse_reason(cand) != "":
		return
	vplyv -= ENDORSE_VPLYV
	stance = {"kind": "endorse", "cand": cand, "deal": "", "paid": 0}
	var n: Dictionary = npc_by_id(cand)
	n["rel"] = int(n["rel"]) + 10
	var ks := kurens.duplicate()
	ks.shuffle()
	for i in 2:
		_shift_cand(ks[i], cand, int(10 * honor_mult()))
	log_msg("Ти публічно підтримав %s." % n["name"])
	changed.emit()


func ally() -> String:
	return stance["cand"] if stance["kind"] != "none" else ""


const SWAY := {"talk": "Агітувати", "treat": "Пригостити", "bribe": "Підкупити отамана", "promise": "Пообіцяти посаду"}


func promises_made() -> int:
	var n := 0
	for k in kurens:
		if k.get("promise", false):
			n += 1
	return n


func sway_reason(kid: String, mode: String) -> String:
	var k = kuren_by_id(kid)
	if k == null:
		return "Нема такого куреня"
	if phase() != "campaign" or not nominated:
		return "Кампанія — за два тижні до ради"
	if ally() == "":
		return "Спершу обери, за кого ти"
	if clock < float(k.get("cool_until", 0.0)):
		return "Курінь ще пам'ятає твій прихід: %s" % fmt_time(float(k["cool_until"]) - clock)
	if k["cand"] == ally() and int(k["strength"]) >= 100:
		return "Курінь і так твердо за вашого"
	match mode:
		"talk":
			if vplyv < AGITATE_VPLYV:
				return "Треба %d впливу" % AGITATE_VPLYV
		"treat":
			if talers < TREAT_TALERS or res["honey"] < TREAT_HONEY:
				return "Треба %d тал. і %d меду" % [TREAT_TALERS, TREAT_HONEY]
		"bribe":
			if talers < BRIBE_TALERS:
				return "Треба %d тал." % BRIBE_TALERS
		"promise":
			if stance["kind"] != "self":
				return "Посади обіцяє лише сам кандидат"
			if k.get("promise", false):
				return "Цьому куреню вже обіцяно"
			if promises_made() >= POSTS.size() - 1:
				return "Посад більше нема кому обіцяти"
	return ""


## Схилити курінь на бік свого кандидата (себе, спонсорованого чи підтриманого).
func sway(kid: String, mode: String) -> String:
	if sway_reason(kid, mode) != "":
		return ""
	var k: Dictionary = kuren_by_id(kid)
	var who := ally()
	var amt := 0
	var txt := ""
	match mode:
		"talk":
			vplyv -= AGITATE_VPLYV
			amt = AGITATE_SHIFT
			txt = "Поговорили з отаманом."
		"treat":
			talers -= TREAT_TALERS
			res["honey"] -= TREAT_HONEY
			amt = TREAT_SHIFT
			txt = "Пригостили курінь медом."
		"bribe":
			talers -= BRIBE_TALERS
			amt = BRIBE_SHIFT
			var risk := BRIBE_RISK * (0.5 if has_post("pysar") else 1.0)
			if randf() < risk:
				if k["cand"] == who:
					k["strength"] = maxi(0, int(k["strength"]) - 30)
				_honor(-15, "викрили підкуп отамана (%s курінь)" % k["name"])
				var ks := kurens.duplicate()
				ks.shuffle()
				for i in 2:
					if ks[i]["cand"] == who:
						ks[i]["strength"] = maxi(0, int(ks[i]["strength"]) - 10)
				k["cool_until"] = clock + KUREN_COOLDOWN_H * 3600.0
				var msg := "%s курінь: підкуп викрили! Отаман кричав на всю Січ, що його хотіли купити. Гроші пропали, честь −15, кілька куренів відвернулися." % k["name"]
				popups.append({"type": "result", "title": "Скандал на Січі", "text": msg})
				popup_ready.emit()
				log_msg("[color=#e88b6c]%s[/color]" % msg)
				changed.emit()
				return msg
			txt = "Отаман узяв гроші й мовчки кивнув."
		"promise":
			k["promise"] = true
			amt = PROMISE_SHIFT
			txt = "Отаманові пообіцяли посаду на Коші. Якщо переможеш — мусиш дати."
	_shift_cand(k, who, int(round(amt * honor_mult())))
	k["cool_until"] = clock + KUREN_COOLDOWN_H * 3600.0
	log_msg("%s курінь: %s" % [k["name"], txt])
	sfx.emit("coin" if mode in ["treat", "bribe"] else "click")
	changed.emit()
	return txt


## Голоси за кандидатів, якби рада була сьогодні.
func tally() -> Dictionary:
	var t := {"": 0}
	for c in candidates:
		t[c] = 0
	for k in kurens:
		var c: String = k["cand"] if t.has(k["cand"]) else ""
		t[c] = int(t[c]) + int(k["kozaks"])
	return t


## Схильність куреня між виборами (за партіями).
func party_tally() -> Dictionary:
	var t := {}
	for p in SICH["parties"]:
		t[p] = 0
	for k in kurens:
		t[k["party"]] = int(t[k["party"]]) + int(k["kozaks"])
	return t


# ---------- Рада ----------

func hold_election() -> void:
	if not nominated:
		nominate()
	var votes := tally()
	# невизначені курені голосують навмання, більше — за багатших
	for k in kurens:
		if k["cand"] == "" or not votes.has(k["cand"]):
			var wsum := 0.0
			for c in candidates:
				wsum += 50.0 + (float(npc_by_id(c)["funds"]) if c != "player" else 50.0)
			var r := randf() * wsum
			for c in candidates:
				r -= 50.0 + (float(npc_by_id(c)["funds"]) if c != "player" else 50.0)
				if r <= 0.0:
					votes[c] = int(votes[c]) + int(k["kozaks"])
					break
	votes.erase("")
	var win: String = candidates[0]
	for c in candidates:
		if int(votes[c]) > int(votes[win]):
			win = c
	var lines: Array[String] = ["Курені кидали шапки, кричали й сперечалися до ночі."]
	for c in candidates:
		lines.append("%s (%s) — %d козаків" % [holder_name(c).capitalize() if c == "player" else holder_name(c), SICH["parties"][cand_party(c)]["short"], int(votes[c])])
	lines.append("")
	kosh_party = cand_party(win)
	var old_posts := posts.duplicate()
	posts = {"kosh": win}
	for p in POSTS:
		if p != "kosh":
			posts[p] = ""
	if win == "player":
		lines.append("[b]Тебе обрали кошовим отаманом![/b] Вплив +%d, Кіш дарує 20 червінців." % KOSH_VPLYV)
		lines.append("Тепер роздай посади старшині — і пам'ятай, кому що обіцяв.")
		vplyv += KOSH_VPLYV
		chervintsi += 20
		pending_appoint = POSTS.slice(1)
	else:
		var wn: Dictionary = npc_by_id(win)
		lines.append("[b]Кошовий — %s[/b] (%s, %s)." % [wn["name"], party_name(wn["party"]).to_lower(), SICH["traits"][wn["trait"]]["name"]])
		lines.append(SICH["parties"][wn["party"]]["policy"])
		_npc_appoint(win, lines)
	if kosh_party == "moskva":
		lines.append("\nНа Січі запахло чужим. Багато хто цього не забуде.")
	# що було обіцяно куреням, але не дано — запам'ятають
	election_at = clock + YEAR_H * 3600.0
	election_warned = false
	nominated = false
	candidates = []
	_sync_flags()
	log_msg("Рада обрала кошового: %s." % holder_name(win))
	sfx.emit("event")
	popups.append({"type": "result", "title": "Рада обрала кошового", "text": "\n".join(lines)})
	popup_ready.emit()
	if win == "player":
		popups.append({"type": "appoint"})
		popup_ready.emit()
	else:
		_break_promises()
		stance = {"kind": "none", "cand": "", "deal": "", "paid": 0}
	changed.emit()


## Кошовий-старшина роздає посади: угоду з гравцем виконує залежно від риси, решту — своїм.
func _npc_appoint(win: String, lines: Array[String]) -> void:
	var wn: Dictionary = npc_by_id(win)
	var tr: Dictionary = SICH["traits"][wn["trait"]]
	var me_post := ""
	if stance["kind"] == "sponsor" and stance["cand"] == win:
		var keep := float(tr["keep"]) * (1.0 if honor >= DEAL_MIN_HONOR else 0.5)
		if randf() < keep:
			match stance["deal"]:
				"post":
					me_post = "pending"
					lines.append("\n%s дотримав слова: обирай посаду на Коші." % wn["name"])
				"duty":
					duty_free_until = clock + YEAR_H * 3600.0
					lines.append("\n%s дотримав слова: рік твої валки минають митниці без мита." % wn["name"])
				"vplyv":
					vplyv += 30
					lines.append("\n%s дотримав слова: вплив +30." % wn["name"])
			wn["rel"] = int(wn["rel"]) + 10
		else:
			lines.append("\n%s узяв твої гроші й забув про угоду. Таких на Січі називають по-різному." % wn["name"])
			wn["rel"] = int(wn["rel"]) - 20
	elif stance["kind"] == "endorse" and stance["cand"] == win:
		vplyv += 15
		lines.append("\nТвій кандидат переміг: вплив +15.")
		if randf() < 0.5:
			posts["oboz"] = "player"
			lines.append("%s пам'ятає підтримку й робить тебе обозним." % wn["name"])
	elif stance["kind"] == "self":
		vplyv = maxi(0, vplyv - 10)
		lines.append("\nТебе не обрали: вплив −10.")
	elif stance["kind"] == "sponsor" and stance["cand"] != win:
		if wn["trait"] == "mstyvyi":
			wn["rel"] = int(wn["rel"]) - 40
			lines.append("\n%s мстивий і пам'ятає, чиї гроші пішли супернику. Посад тобі не бачити." % wn["name"])
		else:
			wn["rel"] = int(wn["rel"]) - 10
	# решта посад — старшині, своїм першими
	var used: Array = [win]
	for p in POSTS:
		if p == "kosh" or posts[p] == "player":
			continue
		var pick := _npc_of_party(wn["party"], used)
		posts[p] = pick
		used.append(pick)
	if me_post == "pending":
		popups.append({"type": "choose_post"})
		popup_ready.emit()


## Гравець обрав посаду за угодою: старшина з неї йде.
func take_post(p: String) -> void:
	if not p in POSTS or p == "kosh":
		return
	posts[p] = "player"
	log_msg("Ти тепер — %s." % SICH["posts"][p]["name"].to_lower())
	changed.emit()


## Гравець-кошовий призначає на посаду: старшину, отамана, якому обіцяв, або себе не може.
func appoint(p: String, who: String) -> void:
	if not p in pending_appoint:
		return
	posts[p] = who
	pending_appoint.erase(p)
	if who.begins_with("otaman:"):
		var k = kuren_by_id(who.substr(7))
		if k != null and k.get("promise", false):
			k["promise"] = false
			_honor(5, "дотримав слова (%s курінь)" % k["name"])
	if pending_appoint.is_empty():
		_break_promises()
		stance = {"kind": "none", "cand": "", "deal": "", "paid": 0}
	changed.emit()


func appoint_options() -> Array:
	var out: Array = []
	for k in kurens:
		if k.get("promise", false):
			out.append("otaman:" + k["id"])
	for n in npcs:
		if not n["id"] in posts.values():
			out.append(n["id"])
	return out


func _break_promises() -> void:
	for k in kurens:
		if k.get("promise", false):
			k["promise"] = false
			k["grudge"] = true
			_honor(-10, "не дав обіцяної посади (%s курінь)" % k["name"])
			log_msg("[color=#e88b6c]%s курінь пам'ятає порушену обіцянку.[/color]" % k["name"])


# ---------- Влада посад ----------

func buy_post_price(p: String) -> int:
	var price := int(SICH["posts"][p]["price"])
	var k = npc_by_id(posts.get("kosh", ""))
	if k != null and k["trait"] == "zhadibnyi":
		price = int(price * 0.7)
	return price


func buy_post_reason(p: String) -> String:
	if p == "kosh" or not p in POSTS:
		return "Цю посаду не купиш"
	if has_post(p):
		return "Ти вже на цій посаді"
	if is_kosh:
		return "Ти кошовий: призначаєш сам"
	var k = npc_by_id(posts.get("kosh", ""))
	if k == null:
		return "Кошового нема"
	if k["trait"] == "chesnyi":
		return "%s посадами не торгує" % k["name"]
	if int(k["rel"]) < -10:
		return "%s і слухати тебе не хоче" % k["name"]
	if talers < buy_post_price(p):
		return "Треба %d тал." % buy_post_price(p)
	return ""


func buy_post(p: String) -> void:
	if buy_post_reason(p) != "":
		return
	talers -= buy_post_price(p)
	posts[p] = "player"
	_honor(-5, "купив посаду")
	sfx.emit("coin")
	changed.emit()


func take_treasury() -> void:
	if not has_post("skarb"):
		return
	talers += TREASURY_TAKE
	if randf() < TREASURY_RISK:
		_honor(-20, "спіймали на крадіжці з казни")
		posts["skarb"] = _npc_of_party(kosh_party, posts.values())
		popups.append({"type": "result", "title": "Злодій у скарбниці",
			"text": "Писар перерахував казну й не дорахувався. Тебе прогнали з посади скарбничого. Гроші лишилися в тебе, а от честь — ні."})
		popup_ready.emit()
	else:
		log_msg("Ти взяв з казни %d тал. Ніхто не помітив. Поки що." % TREASURY_TAKE)
	sfx.emit("coin")
	changed.emit()


func decree_reason() -> String:
	if not is_kosh:
		return "Накази видає кошовий"
	if int(decree.get("season", -1)) == season_idx:
		return "Цього сезону наказ уже був"
	return ""


func issue_decree(id: String) -> void:
	if decree_reason() != "" or not SICH["decrees"].has(id):
		return
	decree = {"id": id, "until": season_end, "season": season_idx}
	match id:
		"podatok":
			talers += 150
			_honor(-5, "податок з куренів")
		"mir":
			for k in kurens:
				if k["party"] == my_party:
					k["strength"] = mini(100, int(k["strength"]) + 5)
	log_msg("Наказ кошового: %s." % SICH["decrees"][id]["name"])
	changed.emit()


# ================= Лихо: знаки, біди, каплиця =================
# Лихо — приховане число. Гра ніколи не називає його прямо: гравець бачить лише знаки.

const LYHO_DECAY_DAY := 0.5          # само поволі розвіюється
const KAPLYTSIA_DECAY_DAY := 2.0     # за кожен рівень каплиці
const LYHO_SIGNS := [20.0, 40.0, 60.0]
const MISFORTUNE_DROP := 15.0
const SICK_H := 24.0


func lyho_level() -> int:
	var n := 0
	for t in LYHO_SIGNS:
		if lyho >= t:
			n += 1
	return n


func add_lyho(v: float) -> void:
	lyho = clampf(lyho + v, 0.0, 100.0)


## Що гравець помічає на хуторі (двозначно, без слова «лихо»).
func lyho_signs() -> Array[String]:
	var out: Array[String] = []
	if lyho >= LYHO_SIGNS[0]:
		out.append("над хатою кружляє вороння")
	if lyho >= LYHO_SIGNS[1]:
		out.append("ночами виють собаки, а мед гірчить")
	if lyho >= LYHO_SIGNS[2]:
		out.append("над хутором стелиться туман, люди погано сплять")
	return out


func honey_mult() -> float:
	return 0.85 if lyho >= LYHO_SIGNS[1] else 1.0


func lyho_lad() -> float:
	return -4.0 if lyho >= LYHO_SIGNS[2] else 0.0


func is_sick(p: Dictionary) -> bool:
	return clock < float(p.get("sick_until", 0.0))


func _daily_lyho() -> void:
	var kap := max_level("kaplytsia")
	add_lyho(-(LYHO_DECAY_DAY + KAPLYTSIA_DECAY_DAY * kap))
	if lyho >= LYHO_SIGNS[1] and randf() < 0.5:
		log_msg("[color=#9a8a7a]Уночі знову вили собаки.[/color]")
	# біда: що більше лиха, то частіше
	if randf() < lyho / 300.0:
		_misfortune()


const MISFORTUNES := ["fire", "sick", "hail", "murrain", "theft"]


func _misfortune() -> void:
	var pool: Array = MISFORTUNES.duplicate()
	if max_level("koshara") < 1:
		pool.erase("murrain")
	if max_level("pole") < 1:
		pool.erase("hail")
	var kind: String = pool[randi() % pool.size()]
	var title := ""
	var text := ""
	match kind:
		"fire":
			var lost := floorf(res["wood"] * 0.4)
			res["wood"] -= lost
			title = "Пожежа"
			text = "Серед ночі зайнялася клуня. Погасили, та дерева згоріло %d. Звідки взявся вогонь — ніхто не знає." % int(lost)
		"sick":
			var home := people.filter(func(p): return not p["away"])
			if home.is_empty():
				return
			var p: Dictionary = home[randi() % home.size()]
			var h := SICK_H * (0.5 if has_healer() else 1.0)
			p["sick_until"] = clock + h * 3600.0
			title = "Хвороба"
			text = "%s злягла: жар, марить уві сні. Добу-дві не працюватиме.%s" % [p["name"], " Знахарка вже поралася біля неї." if has_healer() else ""]
		"hail":
			var lost2 := floorf(res["grain"] * 0.5)
			res["grain"] -= lost2
			title = "Град"
			text = "Посеред ясного дня вдарив град завбільшки з горіх. Зерна пропало %d." % int(lost2)
		"murrain":
			var lost3 := floorf(res["wool"] * 0.5)
			res["wool"] -= lost3
			title = "Падіж"
			text = "Вівці в кошарі стали як неживі. Кількох не вберегли. Вовни менше на %d." % int(lost3)
		"theft":
			var lost4 := mini(talers, 20 + randi() % 40)
			talers -= lost4
			title = "Пропажа"
			text = "Зранку скриня відчинена, а %d талерів нема. Замок цілий." % lost4
	add_lyho(-MISFORTUNE_DROP)
	log_msg("[color=#e88b6c]%s.[/color]" % title)
	sfx.emit("sad")
	popups.append({"type": "result", "title": title, "text": text})
	popup_ready.emit()
	changed.emit()


## Ворожка (якщо прийнята) натякає, але прямо не каже.
func lyho_hint() -> String:
	if lyho >= 60.0:
		return "Ворожка довго мовчить, а тоді шепоче: «Над твоїм хутором чорна хмара. Не я її кликала»."
	if lyho >= 30.0:
		return "Ворожка хмуриться: «Щось важке ходить довкола твоєї хати»."
	if lyho >= 10.0:
		return "Ворожка знизує плечима: «Тихо поки. Та й тиша буває різна»."
	return "Ворожка усміхається: «Чисто в тебе. Бережи»."


# ================= Події ради між виборами =================

const PEVENT_CHANCE_DAY := 0.3


func _maybe_pevent() -> void:
	if randf() > PEVENT_CHANCE_DAY:
		return
	for p in popups:
		if p["type"] == "pevent":
			return
	var pool := pevent_pool()
	if pool.is_empty():
		return
	popups.append({"type": "pevent", "id": pool[randi() % pool.size()]})
	popup_ready.emit()


## Які події ради можливі зараз — залежить від кошового, посад і ставлення старшин.
func pevent_pool() -> Array:
	var out: Array = []
	var kosh = npc_by_id(posts.get("kosh", ""))
	if kosh_party == "moskva":
		out.append("garnizon")
	if kosh_party == "korona" or randf() < 0.3:
		out.append("posolstvo")
	if kosh_party == "porta" or randf() < 0.3:
		out.append("khan")
	var pysar = npc_by_id(posts.get("pysar", ""))
	if pysar != null:
		out.append("donos")
	var suddia = npc_by_id(posts.get("suddia", ""))
	if suddia != null and int(suddia["rel"]) <= -20:
		out.append("sud")
	for k in kurens:
		if k.get("grudge", false):
			out.append("skarga")
			break
	if not player_posts().is_empty() and kosh != null:
		out.append("rada_starshyn")
	return out


func pevent_text(id: String) -> Dictionary:
	var kosh = npc_by_id(posts.get("kosh", ""))
	var kn: String = kosh["name"] if kosh != null else "кошовий"
	match id:
		"garnizon":
			return {"title": "Московський гарнізон", "text": "Кошовий пустив на Січ московських стрільців «для охорони». Тепер вони ходять по хуторах і просять постою. До тебе теж прийшли.",
				"choices": [["Пустити на постій (−60 тал.)", "a"], ["Не пустити", "b"]]}
		"posolstvo":
			return {"title": "Коронне посольство", "text": "Через твої землі їде коронне посольство. Просять меду й ночівлі, обіцяють заплатити сріблом.",
				"choices": [["Прийняти (−10 меду)", "a"], ["Відмовити", "b"]]}
		"khan":
			return {"title": "Ханські дарунки", "text": "Ханські люди привезли тобі дарунки: шовк і срібло. Кажуть, хан любить мати друзів серед козаків.",
				"choices": [["Прийняти", "a"], ["Повернути з поклоном", "b"]]}
		"donos":
			var pysar: Dictionary = npc_by_id(posts["pysar"])
			return {"title": "Донос на писаря", "text": "Хтось підкинув тобі папір: писар %s нібито листується з чужими. Правда це чи ні — не знати." % pysar["name"],
				"choices": [["Передати кошовому", "a"], ["Спалити", "b"]]}
		"sud":
			var sud: Dictionary = npc_by_id(posts["suddia"])
			return {"title": "Суддя проти тебе", "text": "Військовий суддя %s не любить тебе й прислав виклик: сусіди нібито скаржаться на твої межі." % sud["name"],
				"choices": [["Заплатити й забути (−50 тал.)", "a"], ["Судитися", "b"]]}
		"skarga":
			return {"title": "Скарга куреня", "text": "Отаман куреня, якому ти обіцяв посаду, ходить по Січі й розповідає всім, чого варте твоє слово.",
				"choices": [["Перепросити й обдарувати (−60 тал.)", "a"], ["Не зважати", "b"]]}
		"rada_starshyn":
			return {"title": "Рада старшин", "text": "%s скликав старшину й хоче нового податку з куренів. Ти на посаді, тож твоє слово важить." % kn,
				"choices": [["Підтримати кошового", "a"], ["Виступити проти", "b"]]}
	return {"title": "", "text": "", "choices": []}


func resolve_pevent(id: String, ch: String) -> String:
	var kosh = npc_by_id(posts.get("kosh", ""))
	var out := ""
	match id + ch:
		"garnizona":
			talers = maxi(0, talers - 60)
			add_lyho(5)
			out = "Стрільці пожили, поїли, попили й пішли. Після них у хаті щось не так, наче чужий дух лишився."
		"garnizonb":
			_honor(5, "не пустив московських стрільців")
			vplyv = maxi(0, vplyv - 10)
			if kosh != null:
				kosh["rel"] = int(kosh["rel"]) - 20
			out = "Стрільці погрозили й поїхали. Кошовий цього не забуде, а товариство — тим паче."
		"posolstvoa":
			res["honey"] = maxf(0.0, res["honey"] - 10)
			talers += 80
			for k in kurens:
				if k["party"] == "korona":
					k["strength"] = mini(100, int(k["strength"]) + 5)
			out = "Посли розплатилися щедро: 80 талерів. Прокоронні курені про це вже знають."
		"posolstvob":
			out = "Посольство поїхало далі. Ніхто нічого не втратив, ніхто нічого не здобув."
		"khana":
			talers += 60
			_honor(-5, "узяв ханські дарунки")
			for k in kurens:
				if k["party"] == "porta":
					k["strength"] = mini(100, int(k["strength"]) + 5)
			out = "Срібло лягло в скриню. Дехто на Січі косо дивиться: козак, що бере від хана."
		"khanb":
			_honor(5, "повернув ханські дарунки")
			out = "Ханські люди поїхали ображені. Товариство тебе поважає."
		"donosa":
			var pysar: Dictionary = npc_by_id(posts["pysar"])
			pysar["rel"] = int(pysar["rel"]) - 30
			if kosh != null:
				kosh["rel"] = int(kosh["rel"]) + 10
			if randf() < 0.5:
				posts["pysar"] = _npc_of_party(kosh_party, posts.values())
				out = "Кошовий перевірив — і прогнав %s з посади. Новий писар уже на місці. А старий тобі цього не подарує." % pysar["name"]
			else:
				out = "Кошовий перевірив і нічого не знайшов. %s дізнався, хто приніс папір." % pysar["name"]
		"donosb":
			var pysar2: Dictionary = npc_by_id(posts["pysar"])
			pysar2["rel"] = int(pysar2["rel"]) + 20
			out = "Ти спалив папір. Писар якимось чином дізнався — і тепер у тебе на Коші є друг."
		"suda":
			talers = maxi(0, talers - 50)
			out = "Заплатив — і справа «загубилась». Суддя задоволений."
		"sudb":
			var sud: Dictionary = npc_by_id(posts["suddia"])
			if randf() < 0.5 + honor / 200.0:
				_honor(5, "виграв суд")
				sud["rel"] = int(sud["rel"]) - 10
				out = "Свідки стали за тебе, і рада присудила твою правду. Суддя скреготав зубами."
			else:
				talers = maxi(0, talers - 100)
				out = "Суддя є суддя: присудив штраф 100 талерів. На Січі кажуть, що правда буває дорога."
		"skargaa":
			talers = maxi(0, talers - 60)
			for k in kurens:
				if k.get("grudge", false):
					k["grudge"] = false
					break
			_honor(5, "перепросив курінь")
			out = "Отаман узяв дарунок і при всіх потиснув тобі руку. Образу забуто."
		"skargab":
			_honor(-5, "проігнорував скаргу куреня")
			out = "Розмови про твоє слово гуляють Січчю."
		"rada_starshyna":
			if kosh != null:
				kosh["rel"] = int(kosh["rel"]) + 15
			vplyv += 5
			for k in kurens:
				k["strength"] = maxi(0, int(k["strength"]) - 3)
			out = "Податок ухвалили. Кошовий тобі вдячний, а курені бурчать."
		"rada_starshynb":
			if kosh != null:
				kosh["rel"] = int(kosh["rel"]) - 15
			_honor(5, "став за курені на раді старшин")
			if my_party != "":
				for k in kurens:
					if k["party"] == my_party:
						k["strength"] = mini(100, int(k["strength"]) + 10)
			out = "Податок провалили. Кошовий надувся, а курені пам'ятатимуть, хто за них стояв."
	changed.emit()
	return out


# ================= Звання =================

func rank_index() -> int:
	var idx := 0
	for i in RANKS.size():
		if vplyv >= int(RANKS[i]["vplyv"]):
			idx = i
	return idx


func rank_name() -> String:
	return RANKS[rank_index()]["name"]


func next_rank() -> Variant:
	var i := rank_index() + 1
	return RANKS[i] if i < RANKS.size() else null


# ================= Походи =================

func free_people() -> Array:
	var out: Array = []
	for p in people:
		if not p["away"]:
			out.append(p)
	return out


## Хто піде в похід: спершу ті, хто без роботи, потім решта.
func pick_party(n: int, kind: String) -> Array:
	var cand := free_people().filter(func(p): return can_go_kind(p, kind))
	cand.sort_custom(func(a, b):
		var sa := _party_score(a, kind)
		var sb := _party_score(b, kind)
		return sa > sb)
	return cand.slice(0, n)


func _party_score(p: Dictionary, kind: String) -> float:
	var s := 0.0 if p["job"] != "" else 10.0
	if kind == "war" and "voiak" in p["traits"]:
		s += 5.0
	if kind == "trade" and "pyiak" in p["traits"]:
		s += 3.0
	if "buvalyi" in p["traits"]:
		s += 2.0
	return s


## Що візьме валка: найдорожче добро зі списку шляху, поки є місце на возах.
func trade_cargo(n: int, route: String = "solonyi") -> Dictionary:
	var rt: Dictionary = ROUTES[route]
	var cap: int = int(rt["carry"]) * n
	var goods: Array = rt["goods"].duplicate()
	goods.sort_custom(func(a, b): return float(RES[a]["crimea"]) > float(RES[b]["crimea"]))
	var cargo := {}
	for r in goods:
		var keep := 0
		if r == "fish" or r == "grain":
			keep = 20      # трохи риби й зерна лишаємо кухні
		var take := mini(int(res[r]) - keep, cap)
		if take > 0:
			cargo[r] = take
			cap -= take
	return cargo


func trade_value(cargo: Dictionary, route: String = "solonyi") -> int:
	var v := 0.0
	for r in cargo:
		v += cargo[r] * float(RES[r]["crimea"])
	return int(v * float(ROUTES[route]["price"]))


func route_reason(route: String) -> String:
	var rk: int = int(ROUTES[route]["rank"])
	if rank_index() < rk:
		return "Шлях відкривається зі званням «%s»" % RANKS[rk]["name"]
	return ""


func _place(kind: String, route: String) -> Dictionary:
	return ROUTES[route] if kind == "trade" else PLACES["pokhid"]


func expedition_reason(kind: String, n: int, route: String = "solonyi") -> String:
	var place: Dictionary = _place(kind, route)
	if kind == "war" and kosh_party == "porta":
		return "Кошовий у мирі з Портою: походи заборонені до нових виборів"
	if kind == "trade" and route_reason(route) != "":
		return route_reason(route)
	if n < int(place["min_people"]):
		return "Потрібно щонайменше %d людей" % int(place["min_people"])
	if free_people().filter(func(p): return can_go_kind(p, kind)).size() < n:
		return "Стільки людей без роботи чи з додаткових місць немає" + (" (жінки на війну не йдуть)" if kind == "war" else "")
	if res["pryp"] < supplies_need(kind, n, route):
		return "Бракує припасів: треба %d, є %d" % [supplies_need(kind, n, route), int(res["pryp"])]
	if kind == "trade" and trade_cargo(n, route).is_empty():
		var names: Array[String] = []
		for r in ROUTES[route]["goods"]:
			names.append(RES[r]["name"].to_lower())
		return "Нема чого везти: на цьому шляху беруть %s" % ", ".join(names)
	if kind == "war":
		if rank_index() < 1:
			return "Товариство кличе лише господарів"
		if res["powder"] < n * int(place["powder_per"]):
			return "Потрібно пороху: %d" % (n * int(place["powder_per"]))
	return ""


func start_expedition(kind: String, n: int, route: String = "solonyi") -> void:
	if expedition_reason(kind, n, route) != "":
		return
	var place: Dictionary = _place(kind, route)
	var party := pick_party(n, kind)
	var ids: Array = []
	var jobs := {}
	for p in party:
		jobs[p["job"]] = true
		p["away"] = true
		p["job"] = ""
		p["slot"] = ""
		ids.append(p["id"])
	for b in jobs:
		if b != "":
			_normalize_slots(b)
	res["pryp"] -= float(supplies_need(kind, n, route))
	var cargo := {}
	if kind == "trade":
		cargo = trade_cargo(n, route)
		for r in cargo:
			res[r] -= cargo[r]
	else:
		res["powder"] -= n * int(place["powder_per"])
	var dur := float(place["hours"]) * 3600.0 * (expedition_speed() if kind == "trade" else 1.0)
	var danger := float(place.get("danger", 0.25))
	var e := {"id": next_id, "kind": kind, "route": route, "people": ids, "cargo": cargo, "start": clock, "end": clock + dur,
		"event_at": clock + dur * randf_range(0.35, 0.7), "event_done": randf() > danger,
		"waiting": false, "mult": 1.0, "deaths": 0, "events": [], "customs": [], "log": []}
	if kind == "war":
		e["event_done"] = true
		e["battle_at"] = clock + dur * randf_range(0.3, 0.6)
		e["battle_done"] = false
		e["enemy"] = ENEMY_KINDS.pick_random()
	if kind == "trade":
		var cs: Array = place["customs"]
		for i in cs.size():
			e["customs"].append({"name": cs[i], "at": clock + dur * float(i + 1) / float(cs.size() + 1) * 0.9, "done": false})
	next_id += 1
	expeditions.append(e)
	log_msg("%s: вирушило %d людей." % [place["name"], n] if kind == "war" else "Валка рушила: %s, %d людей." % [place["name"], n])
	changed.emit()


# ================= Митниці =================

func bribe_cost(e: Dictionary) -> int:
	return maxi(5, int(trade_value(e["cargo"], e.get("route", "solonyi")) * BRIBE_SHARE))


func _has_trait(e: Dictionary, t: String) -> bool:
	for pid in e["people"]:
		var p = person_by_id(int(pid))
		if p != null and t in p["traits"]:
			return true
	return false


## Рішення на митниці: "pay" — мито, "bribe" — хабар, "detour" — обхід манівцями.
func resolve_customs(eid: int, idx: int, choice: String) -> String:
	var e = expedition_by_id(eid)
	if e == null:
		return ""
	var cname: String = e["customs"][idx]["name"]
	var txt := ""
	match choice:
		"pay":
			e["mult"] = float(e["mult"]) * (1.0 - duty())
			txt = "Митник перелічив вози й узяв своє, %d%% товару. Валка йде далі." % int(round(duty() * 100))
			e["log"].append("%s: заплатили мито." % cname)
		"bribe":
			var cost := bribe_cost(e)
			if talers < cost:
				return resolve_customs(eid, idx, "pay")
			talers -= cost
			if randf() < BRIBE_CAUGHT:
				e["mult"] = float(e["mult"]) * 0.7
				txt = "Митник гроші взяв, а тоді покликав старшого. Хабар пропав, і третину товару забрали «в казну»."
				e["log"].append("%s: на хабарі попалися, втратили третину товару." % cname)
			else:
				txt = "Митник подивився в інший бік. Валка пройшла, ніхто й воза не відкрив."
				e["log"].append("%s: пройшли за хабар." % cname)
		"detour":
			var dur := float(e["end"]) - float(e["start"])
			e["end"] = float(e["end"]) + dur * DETOUR_EXTRA
			var risk := DETOUR_BANDITS * (0.5 if _has_trait(e, "buvalyi") else 1.0)
			if randf() < risk:
				e["mult"] = float(e["mult"]) * 0.75
				txt = "Манівцями йшли довго, а в балці чекали розбійники. Відбилися, та чверть товару лишили в степу."
				e["log"].append("%s: обійшли манівцями, але втратили чверть товару на розбійниках." % cname)
			else:
				txt = "Степом, балками, без доріг. Довше, зате мита ніхто не взяв."
				e["log"].append("%s: обійшли манівцями без мита." % cname)
	e["waiting"] = false
	changed.emit()
	return txt


func expedition_by_id(eid: int) -> Variant:
	for e in expeditions:
		if int(e["id"]) == eid:
			return e
	return null


# ================= Бої =================

const BattleSim = preload("res://scripts/battle.gd")
const ENEMY_KINDS := ["zaloha", "zaloha", "rozizd", "chambul"]   # залога трапляється найчастіше
const CANNON_POWDER := 20
const VOHON_POWDER := 2          # додатковий порох на кожного для «вогню з рушниць»
const WOUND_H := 24.0
const WIN_MULT := 1.4
const LOSE_MULT := 0.35
const RETREAT_MULT := 0.5
const WIN_VPLYV := 10


func battle_party(eid: int) -> Array:
	var e = expedition_by_id(eid)
	var out: Array = []
	if e == null:
		return out
	for pid in e["people"]:
		var p = person_by_id(int(pid))
		if p != null:
			out.append(p)
	return out


func tactic_reason(_eid: int, _tac: String) -> String:
	return ""     # тактик до бою більше нема


## Створює бій для походу. Порох за «вогонь» береться одразу.
## Що з хутора доступне в бою: стрільці (кузня 2), кіннота (варта 2), гармата (кузня 3 і порох).
func battle_unlocks() -> Dictionary:
	return {
		"strilci": max_level("kuznia") >= 2,
		"kinnota": max_level("varta") >= 2,
		"harmata": max_level("kuznia") >= 3 and float(res["powder"]) >= CANNON_POWDER,
	}


func new_battle(eid: int, tac: String, deploy := true) -> Variant:
	var e = expedition_by_id(eid)
	if e == null or tactic_reason(eid, tac) != "":
		return null
	var un := battle_unlocks()
	if un["harmata"]:
		res["powder"] = float(res["powder"]) - CANNON_POWDER     # заряди для гармати
	var b = BattleSim.new()
	b.setup(battle_party(eid), e.get("enemy", "zaloha"), tac, war_death_mult() < 1.0, -1,
		{"weather": "auto", "unlocks": un, "deploy": deploy})
	return b


## Бій без глядача: той самий розрахунок миттєво.
func auto_battle(eid: int, tac: String) -> String:
	var b = new_battle(eid, tac, false)
	if b == null:
		return ""
	b.run_auto()
	return finish_battle(eid, b)


## Наслідки бою: поранені лежать добу після повернення, загиблі не повертаються.
func finish_battle(eid: int, b) -> String:
	var e = expedition_by_id(eid)
	if e == null:
		return ""
	var cas: Dictionary = b.casualties()
	var en_name: String = BattleSim.ENEMIES[b.enemy]["name"]
	var lines: Array[String] = []
	var wounded: Array[String] = []
	var dead: Array[String] = []
	for pid in cas["wounded"]:
		var p = person_by_id(int(pid))
		if p != null:
			p["sick_until"] = float(e["end"]) + WOUND_H * 3600.0
			wounded.append("ти сам" if p["kind"] == "hero" else p["name"])
	for pid in cas["dead"]:
		var p = person_by_id(int(pid))
		if p != null:
			dead.append(p["name"])
			e["people"].erase(p["id"])
			_person_gone(p, true)
			people.erase(p)
	e["deaths"] = 0
	e["fought"] = true
	if b.won:
		e["mult"] = float(e["mult"]) * WIN_MULT
		vplyv += WIN_VPLYV
		lines.append("Перемога над ворогом: %s. Здобич буде більша, вплив +%d." % [en_name.to_lower(), WIN_VPLYV])
	elif b.retreated:
		e["mult"] = float(e["mult"]) * RETREAT_MULT
		lines.append("Відступили від ворога (%s). Здобичі буде мало." % en_name.to_lower())
	else:
		e["mult"] = float(e["mult"]) * LOSE_MULT
		lines.append("Бій програно (%s). Повертаються майже ні з чим." % en_name.to_lower())
	lines.append("Ворогів упало: %d з %d. У наших ватагах упало: %d з %d." % [int(cas["enemy_down"]), int(cas["enemy_total"]), int(cas["our_down"]), int(cas["our_total"])])
	if not wounded.is_empty():
		lines.append("Отамани поранені, добу після повернення не працюватимуть: %s." % ", ".join(wounded))
	if not dead.is_empty():
		lines.append("[color=#8a2f1f]Полягли: %s. Вічна пам'ять.[/color]" % ", ".join(dead))
	elif wounded.is_empty():
		lines.append("Отамани всі цілі.")
	e["log"].append(lines[0])
	if not dead.is_empty():
		e["log"].append("[color=#8a2f1f]Полягли в бою: %s.[/color]" % ", ".join(dead))
	stats["battles"] = int(stats.get("battles", 0)) + 1
	if b.won:
		stats["battles_won"] = int(stats.get("battles_won", 0)) + 1
	e["waiting"] = false
	sfx.emit("built" if b.won else "sad")
	changed.emit()
	return "\n".join(lines)


func party_power(e: Dictionary) -> float:
	var pw := 0.0
	for pid in e["people"]:
		var p = person_by_id(int(pid))
		if p == null:
			continue
		var m := 1.0
		for t in p["traits"]:
			m *= float(TRAITS[t].get("war", 1.0))
		pw += m
	return pw


func _finish_expedition(e: Dictionary) -> void:
	expeditions.erase(e)
	var lines: Array[String] = []
	var party: Array = []
	for pid in e["people"]:
		var p = person_by_id(int(pid))
		if p != null:
			party.append(p)
	var title := ""
	if e["kind"] == "trade":
		var route: String = e.get("route", "solonyi")
		var rt: Dictionary = ROUTES[route]
		title = "Валка повернулася: %s" % rt["name"]
		var bonus := 1.0
		for p in party:
			if "pyiak" in p["traits"]:
				bonus = float(TRAITS["pyiak"]["trade"])
		var got := int(trade_value(e["cargo"], route) * float(e["mult"]) * bonus)
		talers += got
		stats["earned"] = int(stats["earned"]) + got
		var parts: Array[String] = []
		for r in e["cargo"]:
			parts.append("%s ×%d" % [RES[r]["name"].to_lower(), int(e["cargo"][r])])
		for l in e.get("log", []):
			lines.append(l)
		lines.append("Продали %s." % ", ".join(parts))
		lines.append("Виторг: [b]%d талерів[/b]." % got)
		var salt := int(round(float(rt["salt_per"]) * party.size() * clampf(float(e["mult"]), 0.5, 1.0)))
		salt = mini(salt, maxi(0, storage() - int(res["salt"])))
		if salt > 0:
			res["salt"] += salt
			lines.append("Привезли солі: [b]%d[/b]." % salt)
		if bonus > 1.0:
			lines.append("Пияк у валці знав усіх корчмарів: +20%.")
	else:
		title = "Загін повернувся з походу"
		var safety := 1.0
		for p in party:
			if "buvalyi" in p["traits"]:
				safety = 0.5
		var deaths := int(e["deaths"])
		if not e.get("fought", false):
			for p in party:
				if p["kind"] != "hero" and randf() < 0.1 * safety * war_death_mult():
					deaths += 1
		deaths = mini(deaths, maxi(0, party.size() - 1))
		var dead_names: Array[String] = []
		var victims := party.filter(func(p): return p["kind"] != "hero")
		victims.shuffle()
		for i in mini(deaths, victims.size()):
			dead_names.append(victims[i]["name"])
			_person_gone(victims[i], true)
			people.erase(victims[i])
			party.erase(victims[i])
		var got := int(WAR_TALERS_PER * e["people"].size() * randf_range(0.7, 1.3) * float(e["mult"]) * war_mult())
		var vp: int = WAR_VPLYV_PER * e["people"].size()
		talers += got
		vplyv += vp
		for l in e.get("log", []):
			lines.append(l)
		lines.append("Здобич: [b]%d талерів[/b], вплив +%d." % [got, vp])
		if e.get("fought", false) and dead_names.is_empty():
			pass
		elif dead_names.is_empty():
			lines.append("Усі повернулися живими.")
		else:
			lines.append("[color=#8a2f1f]Не повернулися: %s. Вічна пам'ять.[/color]" % ", ".join(dead_names))
	for p in party:
		p["away"] = false
	stats["expeditions"][e["kind"]] = int(stats["expeditions"].get(e["kind"], 0)) + 1
	log_msg(title + ".")
	popups.append({"type": "result", "title": title, "text": "\n".join(lines)})
	sfx.emit("built")
	popup_ready.emit()
	changed.emit()


# ================= Події =================

func pick_event(where: String) -> Dictionary:
	var pool: Array = []
	var total := 0.0
	for ev in EVENTS:
		if ev["where"] != where:
			continue
		if ev.get("once", false) and events_seen.has(ev["id"]):
			continue
		if ev.has("building") and of_type(ev["building"], 1).is_empty():
			continue
		pool.append(ev)
		total += float(ev.get("weight", 1))
	if pool.is_empty():
		return {}
	var r := randf() * total
	for ev in pool:
		r -= float(ev.get("weight", 1))
		if r <= 0.0:
			return ev
	return pool.back()


func event_by_id(id: String) -> Dictionary:
	for ev in EVENTS:
		if ev["id"] == id:
			return ev
	return {}


func choice_available(ch: Dictionary) -> bool:
	var req: Dictionary = ch.get("requires", {})
	if talers < int(req.get("talers", 0)):
		return false
	if free_housing() < int(req.get("housing", 0)):
		return false
	for r in req.get("res", {}):
		if res[r] < float(req["res"][r]):
			return false
	return true


func choice_chance(ch: Dictionary, exp_id: int = -1) -> float:
	return minf(0.95, _base_chance(ch, exp_id) + (event_bonus() if (ch.has("chance") or ch.has("vs_defense") or ch.has("vs_war")) else 0.0))


func _base_chance(ch: Dictionary, exp_id: int = -1) -> float:
	if ch.has("chance"):
		return float(ch["chance"])
	if ch.has("vs_defense"):
		var d := defense()
		return clampf(d / (d + float(ch["vs_defense"])), 0.05, 0.95)
	if ch.has("vs_war"):
		var e = expedition_by_id(exp_id)
		var pw := party_power(e) * 3.0 if e != null else 3.0
		return clampf(pw / (pw + float(ch["vs_war"])), 0.05, 0.95)
	return 1.0


var _current_event_title := ""


func _note_lad(title: String, v: float) -> void:
	lad_history.push_front([title, v])
	if lad_history.size() > 4:
		lad_history.resize(4)


## Пояснення для гравця: що зараз тягне лад угору чи вниз (за годину).
func lad_explain() -> Array:
	var out: Array = []   # [текст, добре?]
	for sg in lyho_signs():
		out.append([sg, false])
	var sick := people.filter(func(p): return is_sick(p))
	if not sick.is_empty():
		out.append(["хворіють: %s" % ", ".join(sick.map(func(p): return p["name"])), false])
	if starving:
		out.append(["голод: нема ні харчу, ні сировини (−%d/год)" % int(HUNGER_LAD_H), false])
	elif eating_raw:
		out.append(["харчу нема, їдять сировину сухом'ятку (−%d/год). Перевір кухню" % int(RAW_EAT_LAD_H), false])
	if not kitchen_has_raw() and workers_of_type("kukhnia").size() > 0:
		out.append(["кухні нема з чого варити %s: бракує %s" % [RECIPES[kitchen_recipe]["name"].to_lower(), kitchen_missing()], false])
	elif workers_of_type("kukhnia").is_empty():
		out.append(["на кухні нікого: харч ніхто не варить", false])
	if unpaid:
		out.append(["наймитам нема чим платити (−1 за кожен талер боргу)", false])
	if not starving and not eating_raw:
		var t := lad_target()
		if lad < t - 0.5:
			out.append(["усі ситі: лад повертається до %d (+%.1f/год)" % [int(t), LAD_RECOVERY_H], true])
		elif lad > t + 0.5:
			out.append(["після свята лад поволі спадає до %d" % int(t), true])
		else:
			out.append(["лад стоїть на звичному рівні %d" % int(t), true])
	if diet != "" and int(RECIPES[diet]["lad"]) > 0:
		out.append(["%s на кухні: +%d до звичного рівня" % [RECIPES[diet]["name"].to_lower(), int(RECIPES[diet]["lad"])], true])
	return out


func resolve(event_id: String, choice_i: int, exp_id: int = -1) -> String:
	var ev := event_by_id(event_id)
	_current_event_title = ev.get("title", "")
	var ch: Dictionary = ev["choices"][choice_i]
	events_seen[event_id] = true
	var text := ""
	var eff: Dictionary = {}
	if ch.has("chance") or ch.has("vs_defense") or ch.has("vs_war"):
		var out: Dictionary = ch["success"] if randf() < choice_chance(ch, exp_id) else ch["fail"]
		text = out.get("text", "")
		eff = out.get("effects", {})
	else:
		text = ch.get("result", "")
		eff = ch.get("effects", {})
	var summary := apply_effects(eff, exp_id)
	var e = expedition_by_id(exp_id)
	if e != null:
		e["waiting"] = false
	changed.emit()
	if summary != "":
		text += "\n\n[color=#6b4a2a]" + summary + "[/color]"
	return text


func apply_effects(eff: Dictionary, exp_id: int = -1) -> String:
	var parts: Array[String] = []
	if eff.has("talers"):
		var v := int(eff["talers"])
		talers = maxi(0, talers + v)
		parts.append("%+d тал." % v)
	if eff.has("chervintsi"):
		var v := int(eff["chervintsi"])
		chervintsi += v
		parts.append("%+d червінців" % v)
	if eff.has("vplyv"):
		var v := int(eff["vplyv"])
		vplyv = maxi(0, vplyv + v)
		parts.append("вплив %+d" % v)
	if eff.has("lyho"):
		add_lyho(float(eff["lyho"]))   # приховано: у тексті наслідків не показуємо
	if eff.has("lad"):
		var v := float(eff["lad"])
		lad = clampf(lad + v, 0.0, 100.0)
		parts.append("лад %+d" % int(v))
		_note_lad(_current_event_title, v)
	for r in eff.get("res", {}):
		var v := float(eff["res"][r])
		res[r] = clampf(res[r] + v, 0.0, float(storage()))
		parts.append("%s %+d" % [RES[r]["name"], int(v)])
	for r in eff.get("res_pct", {}):
		var lost := floorf(res[r] * float(eff["res_pct"][r]))
		res[r] -= lost
		if lost > 0:
			parts.append("%s −%d" % [RES[r]["name"], int(lost)])
	if eff.has("person"):
		if free_housing() > 0:
			var p := _add_person(make_person(eff["person"].get("kind", "kozak")))
			var e0 = expedition_by_id(exp_id)
			if e0 != null:
				p["away"] = true
				e0["people"].append(p["id"])
			parts.append("на хуторі новий %s: %s (%s)" % [kind_name(p["kind"]), p["name"], trait_names(p)])
		else:
			parts.append("[хата повна, людина не залишилась]")
	var e = expedition_by_id(exp_id)
	if e != null:
		if eff.has("exp_mult"):
			e["mult"] = float(e["mult"]) * float(eff["exp_mult"])
			parts.append("здобич ×%.2f" % float(eff["exp_mult"]))
		if eff.has("exp_hours"):
			e["end"] = float(e["end"]) + float(eff["exp_hours"]) * 3600.0
			parts.append("дорога %+d год" % int(eff["exp_hours"]))
		if eff.has("exp_deaths"):
			e["deaths"] = int(e["deaths"]) + int(eff["exp_deaths"])
			parts.append("[color=#8a2f1f]втрати в загоні[/color]")
	return ", ".join(parts)


# ================= Завдання =================

func current_goal() -> Variant:
	return GOALS[goal_index] if goal_index < GOALS.size() else null


func goal_progress(g: Dictionary) -> Array:
	match g["type"]:
		"build":
			return [mini(max_level(g["building"]), int(g["level"])), int(g["level"])]
		"assign":
			return [mini(workers_of_type(g["building"]).size(), int(g["count"])), int(g["count"])]
		"collect":
			return [mini(int(stats["collected"].get(g["res"], 0)), int(g["amount"])), int(g["amount"])]
		"earn":
			return [mini(int(stats["earned"]), int(g["amount"])), int(g["amount"])]
		"people":
			return [mini(people.size(), int(g["count"])), int(g["count"])]
		"vplyv":
			return [mini(vplyv, int(g["amount"])), int(g["amount"])]
		"have":
			return [mini(int(res[g["res"]]), int(g["amount"])), int(g["amount"])]
		"expedition":
			return [mini(int(stats["expeditions"].get(g["kind"], 0)), int(g["count"])), int(g["count"])]
	return [0, 1]


func goal_done() -> bool:
	var g = current_goal()
	if g == null:
		return false
	var pr := goal_progress(g)
	return pr[0] >= pr[1]


func claim_goal() -> void:
	if not goal_done():
		return
	var g: Dictionary = current_goal()
	var rw: Dictionary = g.get("reward", {})
	talers += int(rw.get("talers", 0))
	chervintsi += int(rw.get("chervintsi", 0))
	vplyv += int(rw.get("vplyv", 0))
	goal_index += 1
	log_msg("Завдання виконано: %s." % g["title"])
	sfx.emit("coin")
	changed.emit()


# ================= Великі справи =================

func deed_progress(d: Dictionary) -> Array:
	if d["type"] == "built_count":
		var n := 0
		for t in BUILD:
			if max_level(t) >= int(d["level"]):
				n += 1
		return [mini(n, int(d["count"])), int(d["count"])]
	return goal_progress(d)


func deed_done(d: Dictionary) -> bool:
	var pr := deed_progress(d)
	return pr[0] >= pr[1]


func claim_deed(id: String) -> void:
	for d in DEEDS:
		if d["id"] == id and deed_done(d) and not deeds_claimed.has(id):
			deeds_claimed[id] = true
			var rw: Dictionary = d.get("reward", {})
			talers += int(rw.get("talers", 0))
			chervintsi += int(rw.get("chervintsi", 0))
			vplyv += int(rw.get("vplyv", 0))
			log_msg("Велику справу звершено: %s!" % d["title"])
			popups.append({"type": "result", "title": "Велику справу звершено", "text": "[b]%s[/b]\n\n%s" % [d["title"], d["desc"]]})
			popup_ready.emit()
			changed.emit()


func deeds_ready() -> int:
	var n := 0
	for d in DEEDS:
		if deed_done(d) and not deeds_claimed.has(d["id"]):
			n += 1
	return n


# ================= Сезони =================

func supplies_need(kind: String, n: int, route: String = "solonyi") -> int:
	var pl: Dictionary = _place(kind, route)
	return int(ceil(n * float(pl["hours"]) * FOOD_PER_PERSON_H * supplies_mult()))


func season_name() -> String:
	return SEASON_NAMES[season_idx % 4]


func is_winter() -> bool:
	return season_idx % 4 == 3


func season_start() -> float:
	return season_end - SEASON_H * 3600.0


func yield_known() -> bool:
	return season_idx == 0 or is_winter() or clock - season_start() >= REVEAL_H * 3600.0


func season_mult(b: String) -> float:
	var bd: Dictionary = B(b) if buildings.has(b) else BUILD.get(b, {})
	if not bd.get("seasonal", false):
		return 1.0
	if is_winter():
		return WINTER_MULT
	return float(YIELD[season_yield]["mult"])


func season_text() -> String:
	if is_winter():
		return "%s · зимівля (поле, пасіка, кошара ×%.1f)" % [season_name(), WINTER_MULT]
	if yield_known():
		return "%s · рік %s" % [season_name(), YIELD[season_yield]["name"]]
	if season_forecast != "":
		return "%s · ворожка каже: %s" % [season_name(), YIELD[season_forecast]["name"]]
	return "%s · врожай ще невідомий" % season_name()


func _roll_yield() -> String:
	var total := 0.0
	for k in YIELD:
		total += float(YIELD[k]["w"])
	var r := randf() * total
	for k in YIELD:
		r -= float(YIELD[k]["w"])
		if r <= 0.0:
			return k
	return "normal"


func has_vorozhka() -> bool:
	for p in people:
		if p["kind"] == "vorozhka":
			return true
	return false


func _new_season() -> void:
	season_idx += 1
	season_yield = "normal" if is_winter() else _roll_yield()
	season_forecast = ""
	var text := ""
	if is_winter():
		text = "Прийшла зима. Поле, пасіка й кошара дають менше. Хто має запаси, той і зимує."
	elif has_vorozhka():
		var acc: float = PLACES["vorozhka"]["accuracy"]
		if randf() < acc:
			season_forecast = season_yield
		else:
			var others := YIELD.keys().filter(func(k): return k != season_yield)
			season_forecast = others[randi() % others.size()]
		text = "Настала %s. Ворожка довго дивилась на воду, а тоді сказала: «Рік буде %s»." % [season_name().to_lower(), YIELD[season_forecast]["name"]]
	else:
		text = "Настала %s. Яким буде врожай, покажуть перші збори." % season_name().to_lower()
	log_msg("Новий сезон: %s." % season_name())
	popups.append({"type": "result", "title": season_name(), "text": text})
	popup_ready.emit()
	changed.emit()


func buy_vorozhka() -> void:
	var cost: int = PLACES["vorozhka"]["cost"]
	if chervintsi < cost or free_housing() <= 0 or has_vorozhka():
		return
	chervintsi -= cost
	_add_person({"name": "Ворожка Мотря", "kind": "vorozhka", "traits": []})
	add_lyho(25.0)
	if not is_winter() and not yield_known() and season_forecast == "":
		season_forecast = season_yield if randf() < float(PLACES["vorozhka"]["accuracy"]) else "normal"
	log_msg("На хуторі оселилась ворожка.")
	changed.emit()


# ================= Кухня й заготівля =================

func _ready_of(r: String) -> float:
	var t := 0.0
	for b in buildings:
		if B(b).get("produces", "") == r and r in ["fish", "grain"]:
			t += buildings[b]["ready"]
	return t


## Взяти сировину: спершу з комори, потім просто з тоні чи поля.
func _take(r: String, amount: float) -> float:
	var a := minf(res[r], amount)
	res[r] -= a
	var rest := amount - a
	if rest > 0.0 and (r == "fish" or r == "grain"):
		for b in buildings:
			if rest <= 0.0:
				break
			if B(b).get("produces", "") == r:
				var t := minf(buildings[b]["ready"], rest)
				buildings[b]["ready"] -= t
				a += t
				rest -= t
	return a


## Сировина сухом'ятку, коли харчу нема: порівну з риби й зерна, скільки є.
func _take_raw(amount: float) -> float:
	var avail_f: float = res["fish"] + _ready_of("fish")
	var avail_g: float = res["grain"] + _ready_of("grain")
	var total: float = avail_f + avail_g
	if total <= 0.0:
		return 0.0
	var take := minf(amount, total)
	var tf: float = take * avail_f / total
	return _take("fish", tf) + _take("grain", take - tf)


## Кухня з кухарем варить стільки, скільки з'їдять, і тримає запас на KITCHEN_BUFFER_H годин.
func _run_kitchen(h: float) -> void:
	if workers_of_type("kukhnia").is_empty():
		return
	if recipe_locked(kitchen_recipe):
		kitchen_recipe = "yushka"
	var rec: Dictionary = RECIPES[kitchen_recipe]
	var out: float = rec["out"]
	var eat := home_count() * FOOD_PER_PERSON_H
	var want: float = eat * h + eat * KITCHEN_BUFFER_H - float(res["kharch"])
	want = minf(want, maxf(0.0, storage() - res["kharch"]))
	var units: float = want / out
	for r in rec["in"]:
		units = minf(units, (res[r] + _ready_of(r)) / float(rec["in"][r]))
	if units <= 0.0:
		return
	for r in rec["in"]:
		_take(r, units * float(rec["in"][r]))
	res["kharch"] += units * out


func _run_zahotivlia(h: float) -> void:
	if zahot_mode == "off":
		return
	var units := type_rate("zahotivlia") * h
	if units <= 0.0:
		return
	units = minf(units, maxf(0.0, storage() - res["pryp"]))
	var src := "fish"
	if zahot_mode == "sukhari":
		src = "grain"
	elif zahot_mode == "both":
		src = "fish" if res["fish"] >= res["grain"] else "grain"
	units = minf(units, res[src])   # лише з комори: заготівля — свідоме рішення
	if units <= 0.0:
		return
	res[src] -= units
	var bonus := 0.0
	if src == "fish" and res["salt"] > 0.0:
		bonus = minf(units, res["salt"] / SALT_PER_TARANYA)
		bonus = minf(bonus, maxf(0.0, storage() - res["pryp"] - units))
		res["salt"] -= bonus * SALT_PER_TARANYA
	res["pryp"] += units + bonus


## Для UI: [харчу на год, {сировина: на год}]
func kitchen_has_raw() -> bool:
	for r in RECIPES[kitchen_recipe]["in"]:
		if res[r] + _ready_of(r) < 0.5:
			return false
	return true


## Кухня справна: є кухар і є з чого варити.
func kitchen_ok() -> bool:
	return not workers_of_type("kukhnia").is_empty() and kitchen_has_raw()


func kitchen_missing() -> String:
	var miss: Array[String] = []
	for r in RECIPES[kitchen_recipe]["in"]:
		if res[r] + _ready_of(r) < 0.5:
			miss.append(RES[r]["name"].to_lower())
	return ", ".join(miss)


## Для UI: [харчу на год, {сировина: на год}] — кухня варить рівно стільки, скільки їдять.
func kitchen_flow() -> Array:
	var rec: Dictionary = RECIPES[kitchen_recipe]
	var eat := home_count() * FOOD_PER_PERSON_H if kitchen_ok() else 0.0
	var ins := {}
	for r in rec["in"]:
		ins[r] = eat / float(rec["out"]) * float(rec["in"][r])
	return [eat, ins]


const RES_SOURCE := {"fish": "stavok", "grain": "pole", "honey": "pasika"}


func recipe_locked(r: String) -> bool:
	return recipe_reason(r) != ""


## Чому страва недоступна: рівень кухні або нема звідки брати сировину.
func recipe_reason(r: String) -> String:
	if max_level("kukhnia") < int(RECIPES[r]["level"]):
		return "з %d рів." % int(RECIPES[r]["level"])
	for ing in RECIPES[r]["in"]:
		var src: String = RES_SOURCE.get(ing, "")
		if src != "" and max_level(src) < 1:
			return "нема %s" % {"stavok": "ставка", "pole": "поля", "pasika": "пасіки"}[src]
	return ""


func set_recipe(r: String) -> void:
	if not RECIPES.has(r) or recipe_locked(r):
		return
	kitchen_recipe = r
	changed.emit()


func set_zahot_mode(m: String) -> void:
	zahot_mode = m
	changed.emit()


# ================= Будівлі як екземпляри на сітці =================

const START_LAYOUT := {"hata": [7, 8], "komora": [10, 9], "kukhnia": [4, 9], "stavok": [5, 15]}


func T(b: String) -> String:
	return buildings[b]["type"]


func B(b: String) -> Dictionary:
	return BUILD[buildings[b]["type"]]


func _new_building(t: String, cell: Array, level: int) -> String:
	var id := "b%d" % next_id
	next_id += 1
	buildings[id] = {"type": t, "cell": [int(cell[0]), int(cell[1])], "level": level, "ready": 0.0, "build_until": 0.0, "build_to": 0}
	return id


func of_type(t: String, min_level: int = 0) -> Array:
	var out: Array = []
	for b in buildings:
		if buildings[b]["type"] == t and (int(buildings[b]["level"]) >= min_level or (min_level == 0)):
			out.append(b)
	return out


func first_of(t: String) -> String:
	var l := of_type(t)
	return l[0] if not l.is_empty() else ""


func max_level(t: String) -> int:
	var m := 0
	for b in of_type(t):
		m = maxi(m, int(buildings[b]["level"]))
	return m


func workers_of_type(t: String) -> Array:
	var out: Array = []
	for b in of_type(t, 1):
		out.append_array(workers(b))
	return out


func type_rate(t: String) -> float:
	var r := 0.0
	for b in of_type(t, 1):
		r += building_rate(b)
	return r


## Мінімальне звання, з якого будівлю цього типу взагалі можна ставити.
func type_rank(t: String) -> int:
	var mx: Array = BUILD[t]["max"]
	for i in mx.size():
		if int(mx[i]) > 0:
			return i
	return mx.size() - 1


func type_limit(t: String) -> int:
	var mx: Array = BUILD[t]["max"]
	return int(mx[mini(rank_index(), mx.size() - 1)])


func type_count(t: String) -> int:
	return of_type(t).size()


func size_of(t: String) -> Vector2i:
	var s: Array = BUILD[t]["size"]
	return Vector2i(int(s[0]), int(s[1]))


func terrain_at(c: Vector2i) -> String:
	if c.x < 0 or c.y < 0 or c.x >= GRID.x or c.y >= GRID.y:
		return "t"
	var k := "%d,%d" % [c.x, c.y]
	if terrain_mods.has(k):
		return terrain_mods[k]
	return TERRAIN[c.y][c.x]


func terrain_orig(c: Vector2i) -> String:
	return TERRAIN[c.y][c.x]


func in_grid(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < GRID.x and c.y < GRID.y


# ================= Характерник і корчування =================

func khar_cost() -> int:
	if khar_used < KHAR_COSTS.size():
		return int(KHAR_COSTS[khar_used])
	return int(KHAR_COSTS[-1]) + KHAR_STEP_AFTER * (khar_used - KHAR_COSTS.size() + 1)


func clearing_at(c: Vector2i) -> Variant:
	for cl in clearing:
		if int(cl["cell"][0]) == c.x and int(cl["cell"][1]) == c.y:
			return cl
	return null


## Чому цю клітинку не можна змінити (порожньо — можна).
func terraform_reason(c: Vector2i, to: String) -> String:
	if not in_grid(c):
		return "Це вже не твоя земля"
	if occupied_by(c) != "":
		return "Тут стоїть будівля"
	if clearing_at(c) != null:
		return "Тут уже корчують"
	if not to in TERRAFORM.get(terrain_at(c), []):
		return "Так цю землю не переробиш"
	return ""


func terraform(c: Vector2i, to: String) -> bool:
	if terraform_reason(c, to) != "" or chervintsi < khar_cost():
		return false
	chervintsi -= khar_cost()
	khar_used += 1
	var from := terrain_at(c)
	terrain_mods["%d,%d" % [c.x, c.y]] = to
	if from == "t":
		res["wood"] += minf(float(KHAR_CLEAR_WOOD), maxf(0.0, storage() - res["wood"]))
	var lines := {
		".": "Зранку на місці лісу — рівна трава, навіть пнів нема. Хто корчував, ніхто не бачив.",
		"p": "Земля за ніч переорана, скиби ще парують. Волів у характерника нема.",
		"w": "Вранці там стоїть вода, чиста й холодна. Звідки взялася — характерник не каже.",
		"t": "Де вчора була трава, зранку шумлять дуби. Старі, наче століття тут росли.",
	}
	if from == "w":
		lines["."] = "Вода пішла в землю, лишилася тверда трава. Риба кудись поділася."
	log_msg(lines[to])
	popups.append({"type": "result", "title": "Характерник зробив своє", "text": lines[to]})
	popup_ready.emit()
	sfx.emit("event")
	changed.emit()
	return true


func clear_reason(c: Vector2i) -> String:
	if terrain_at(c) != "t":
		return "Корчувати можна лише ліс"
	var r := terraform_reason(c, ".")
	if r != "":
		return r
	if clearing.size() >= CLEAR_MAX:
		return "Уже корчують %d ділянки, більше рук нема" % CLEAR_MAX
	if talers < CLEAR_COST:
		return "Треба %d тал." % CLEAR_COST
	return ""


func start_clearing(c: Vector2i) -> void:
	if clear_reason(c) != "":
		return
	talers -= CLEAR_COST
	clearing.append({"cell": [c.x, c.y], "until": clock + CLEAR_H * 3600.0})
	log_msg("Почали корчувати ліс. Буде готово за добу.")
	sfx.emit("build")
	changed.emit()


func _tick_clearing() -> void:
	for cl in clearing.duplicate():
		if clock >= float(cl["until"]):
			clearing.erase(cl)
			terrain_mods["%d,%d" % [int(cl["cell"][0]), int(cl["cell"][1])]] = "."
			var got := minf(float(CLEAR_WOOD), maxf(0.0, storage() - res["wood"]))
			res["wood"] += got
			log_msg("Ліс розкорчували: є нова ділянка під забудову і %d дерева." % int(got))
			changed.emit()


## Скільки клітинок лісу в кільці навколо прямокутника (краї землі не рахуються).
func forest_around(cell: Vector2i, sz: Vector2i) -> int:
	var n := 0
	for dy in range(-1, sz.y + 1):
		for dx in range(-1, sz.x + 1):
			if dx >= 0 and dx < sz.x and dy >= 0 and dy < sz.y:
				continue
			var c := cell + Vector2i(dx, dy)
			if in_grid(c) and terrain_at(c) == "t":
				n += 1
	return n


## Множник лісопилки від лісу навколо: 0.4 при одній клітинці, 1.0 від FOREST_FULL.
func forest_mult(b: String) -> float:
	var cl: Array = buildings[b]["cell"]
	var n := forest_around(Vector2i(int(cl[0]), int(cl[1])), size_of(T(b)))
	if n <= 0:
		return 0.0
	return 0.4 + 0.6 * minf(1.0, float(n) / float(FOREST_FULL))


func occupied_by(c: Vector2i, ignore: String = "") -> String:
	for b in buildings:
		if b == ignore:
			continue
		var cl: Array = buildings[b]["cell"]
		var sz := size_of(T(b))
		if c.x >= int(cl[0]) and c.x < int(cl[0]) + sz.x and c.y >= int(cl[1]) and c.y < int(cl[1]) + sz.y:
			return b
	return ""


## Чому тут не можна поставити будівлю (порожньо — можна).
func place_reason(t: String, cell: Vector2i) -> String:
	var sz := size_of(t)
	var need: String = BUILD[t].get("terrain", "")
	var near_water := false
	for dy in sz.y:
		for dx in sz.x:
			var c := cell + Vector2i(dx, dy)
			var ter := terrain_at(c)
			if ter == "t":
				return "Тут ліс або край землі"
			if ter == "w":
				return "Не можна будувати на воді"
			if occupied_by(c) != "":
				return "Місце зайняте"
			if need == "plough" and ter != "p":
				return "Поле можна засіяти лише на ріллі"
			if need != "plough" and ter == "p" :
				return "Рілля лише під поле"
	if need == "near_forest":
		if forest_around(cell, sz) == 0:
			return "Лісопилку треба ставити біля лісу"
	if need == "near_water":
		for dy in range(-1, sz.y + 1):
			for dx in range(-1, sz.x + 1):
				if terrain_at(cell + Vector2i(dx, dy)) == "w":
					near_water = true
		if not near_water:
			return "Ставок треба ставити біля води"
	return ""


func new_build_reason(t: String) -> String:
	if rank_index() < type_rank(t):
		return "Потрібне звання «%s»" % RANKS[type_rank(t)]["name"]
	if type_count(t) >= type_limit(t):
		var nxt := ""
		var mx: Array = BUILD[t]["max"]
		for i in range(rank_index() + 1, mx.size()):
			if int(mx[i]) > type_count(t):
				nxt = " (більше — зі званням «%s»)" % RANKS[i]["name"]
				break
		return "Ліміт: %d з %d%s" % [type_count(t), type_limit(t), nxt]
	if needs_reason(t) != "":
		return needs_reason(t)
	if talers < int(BUILD[t]["cost"][0]):
		return "Бракує талерів"
	if res["wood"] < new_wood(t):
		return "Бракує дерева: треба %d, є %d" % [new_wood(t), int(res["wood"])]
	return ""


func place_building(t: String, cell: Vector2i) -> String:
	if new_build_reason(t) != "" or place_reason(t, cell) != "":
		return ""
	talers -= int(BUILD[t]["cost"][0])
	res["wood"] -= new_wood(t)
	var id := _new_building(t, [cell.x, cell.y], 0)
	buildings[id]["build_to"] = 1
	buildings[id]["build_until"] = clock + float(BUILD[t]["time_min"][0]) * 60.0
	log_msg("Почали будувати: %s." % BUILD[t]["name"])
	sfx.emit("build")
	changed.emit()
	return id


## Старий сейв (будівлі за типами) → екземпляри на сітці.
func _migrate_buildings() -> void:
	if buildings.is_empty():
		return
	var any: Dictionary = buildings.values()[0]
	if any.has("type"):
		return
	var old := buildings
	buildings = {}
	var spots := {"hata": [7, 8], "komora": [10, 9], "kukhnia": [4, 9], "stavok": [5, 15], "pole": [11, 3],
		"pasika": [2, 4], "koshara": [10, 13], "kuznia": [7, 12], "varta": [8, 17], "zahotivlia": [12, 16]}
	var idmap := {}
	for t in old:
		if not BUILD.has(t):
			continue
		var o: Dictionary = old[t]
		if int(o["level"]) <= 0 and float(o["build_until"]) <= 0.0 and t != "stavok":
			continue
		var id := _new_building(t, spots[t], int(o["level"]))
		buildings[id]["ready"] = o.get("ready", 0.0)
		buildings[id]["build_until"] = o.get("build_until", 0.0)
		buildings[id]["build_to"] = int(o.get("build_to", 0))
		idmap[t] = id
	for t in ["hata", "komora", "kukhnia"]:
		if not idmap.has(t):
			idmap[t] = _new_building(t, spots[t], 1)
	for p in people:
		p["job"] = idmap.get(p.get("job", ""), "")
		p["last_job"] = idmap.get(p.get("last_job", ""), "")
		if p["job"] == "":
			p["slot"] = ""
