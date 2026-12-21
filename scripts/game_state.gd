extends Node
## Стан гри: сигнали, баланс, дані з data/*.json, усі змінні стану й спільні дрібні запити (сітка, звання, лад).
## Гра зібрана ланцюжком: game_state → game_lykho → game_people → game_rada → game_vybory →
## game_yarmarok → game_khutir → game_pokhody → game_events → game_time → game_dev → game (автозавантаження G).
## Кожен наступний файл бачить усе з попередніх. Див. docs/architecture.md.

const DataUtil = preload("res://scripts/data_util.gd")

## Глобальний стан хутора (autoload "G").
## Реальний час: виробництво, їжа, будівництво й походи йдуть, навіть коли гра закрита
## (офлайн-прогрес до OFFLINE_CAP_H годин). Уся логіка й баланс тут; UI лише читає стан.

signal changed
signal log_added(text: String)
signal sfx(name: String)  # звук для autoload Snd
signal popup_ready          # з'явилась подія чи підсумок, який треба показати

# --- Баланс ---
var START_TALERS := 60
var START_CHERVINTSI := 20
var START_RES := {"wood": 30, "fish": 20, "grain": 10, "honey": 0, "wool": 0, "powder": 0, "salt": 0, "kharch": 40, "pryp": 0}
var DUTY := 0.15                  # мито на митниці: частка товару (кошовий може змінити, див. duty())
# Рада й вибори кошового
var YEAR_H := 4 * 168.0           # рік гри = 4 сезони = 4 тижні
var ELECTION_WARN_H := 168.0      # попередження за тиждень
var CAMPAIGN_H := 14 * 24.0       # висування й кампанія — останні два тижні циклу
var AGITATE_VPLYV := 5
var AGITATE_SHIFT := 15
var TREAT_TALERS := 40
var TREAT_HONEY := 5
var TREAT_SHIFT := 25
var BRIBE_TALERS := 120
var BRIBE_SHIFT := 45
var BRIBE_RISK := 0.25
var PROMISE_SHIFT := 35
var KUREN_COOLDOWN_H := 24.0
var ENVOY_SHIFT := 12
var NPC_SPEND := 20               # кандидат витрачає на день, щоб схилити курінь
var NPC_SHIFT := 10
var ENDORSE_VPLYV := 10
var DEAL_MIN_HONOR := 25.0
var CANDIDATE_RANK := 2           # «Знатний товариш»
var KOSH_VPLYV := 40
var TREASURY_TAKE := 150
var TREASURY_RISK := 0.35
const POSTS := ["kosh", "suddia", "pysar", "osavul", "skarb", "oboz"]
var BRIBE_SHARE := 0.06           # хабар: частка вартості товару, талерами одразу
var BRIBE_CAUGHT := 0.3
var DETOUR_EXTRA := 0.25          # обхід: на скільки довша дорога
var DETOUR_BANDITS := 0.3
var SALT_PER_TARANYA := 0.25
# Пари
var WEDDING_TALERS := 30
var WEDDING_HONEY := 10
var WEDDING_LAD := 15.0
var SVATY_TALERS := 60            # посватати дівчину з округи: вона приходить на хутір
var COUPLE_LAD := 2.0             # кожна пара вдома піднімає звичний лад
var COUPLE_LAD_MAX := 8.0
var MISSING_MULT := 0.9           # чекає чоловіка чи дружину з дороги
var GRIEF_H := 48.0
var GRIEF_MULT := 0.6
var GRIEF_LAD := 8.0
var FEMALE_HIRE_CHANCE := 0.4      # тараня з сіллю: на кожну рибу чверть солі — і вдвічі більше припасів
## Раціон: кухня з кухарем годує всіх, скільки б людей не було. Рецепт вирішує, що з комори
## йде в казан і який бонус дає ситий хутір. Кращі страви відкриває рівень кухні.
var RECIPES: Dictionary = {}   # data/recipes.json
var KITCHEN_BUFFER_H := 6.0
# Характерник: міняє клітинку землі за ніч. Ціна росте плавно з кожним разом.
var KHAR_COSTS := [5, 15, 30, 50, 80, 120]
var KHAR_STEP_AFTER := 50
var CLEAR_COST := 40              # корчувати ліс своїми силами: талери й доба часу
var CLEAR_H := 24.0
var CLEAR_MAX := 2                # скільки ділянок корчують одночасно
const TERRAIN_NAMES := {".": "трава", "w": "вода", "p": "рілля", "t": "ліс"}
const TERRAFORM := {"t": ["."], ".": ["p", "w", "t"], "p": [".", "w"], "w": ["."]}
const TERRAFORM_VERB := {".": "Розчистити під траву", "p": "Розорати на ріллю", "w": "Викопати ставок", "t": "Виростити ліс"}
var CLEAR_WOOD := 15              # корчування дає дерево
var KHAR_CLEAR_WOOD := 10
var FOREST_FULL := 6              # стільки клітинок лісу навколо лісопилки — повна швидкість       # кухня тримає харчу на стільки годин наперед, не більше
const ZAHOT_MODES := {"off": "Не сушити", "taranya": "Тараня (з риби)", "sukhari": "Сухарі (із зерна)", "both": "Тараня й сухарі"}
var RAW_EAT_LAD_H := 1.0          # якщо харчу нема, їдять сировину сухом'ятку: лад падає, але повільно
var LEVEL_MULT := [1.0, 1.3, 1.7]
var READY_CAP_HOURS := 4.0        # скільки годин виробництва вміщає будівля, поки не зберуть
var FOOD_PER_PERSON_H := 1.0
var WAGE_PER_DAY := 2.0           # платня наймита
var LAD_BASE := 60.0
var LAD_RECOVERY_H := 0.5
var HUNGER_LAD_H := 3.0
var UNPAID_LAD_H := 1.0
var OFFLINE_CAP_H := 12.0
var HIRE_COST := 20
var KOZAK_COST := 60
var MARKET_REFRESH_H := 6.0
var SKIP_MIN_PER_CHERVINETS := 10.0
var FILL_CHERV_PER_H := 2.0
var REROLL_COST := 2               # покликати на ярмарку інших охочих       # наповнити будівлю одразу: червінці за годину виробництва
var FEAST_COST_TALERS := 30
var FEAST_COST_HONEY := 10
var FEAST_LAD := 20.0
var FEAST_COOLDOWN_H := 12.0
var DONATE := {"talers": [50, 5], "powder": [5, 4], "honey": [5, 3]}   # [кількість, вплив]
const SAVE_PATH := "user://khutir_save.json"
var SHIFT_H := 4.0                # довжина зміни (повинності)
var FATIGUE := [1.0, 1.0, 1.0, 0.9, 0.8, 0.7]   # за кількістю змін поспіль на одній роботі
var EVENT_ONLINE_MIN := [20.0, 40.0]  # хвилини РЕАЛЬНОГО часу між подіями під час гри
var FIRST_EVENT_MIN := 6.0
var SEASON_H := 168.0             # сезон = тиждень реального часу
const SEASON_NAMES := ["Весна", "Літо", "Осінь", "Зима"]
var YIELD := {"good": {"name": "врожайний", "mult": 1.3, "w": 1.0},
	"normal": {"name": "звичайний", "mult": 1.0, "w": 2.0},
	"bad": {"name": "неврожайний", "mult": 0.7, "w": 1.0}}
var WINTER_MULT := 0.6            # взимку поле, пасіка й кошара дають менше, і це відомо наперед
var REVEAL_H := 24.0              # без ворожки врожайність видно після першої доби сезону
var WAR_TALERS_PER := 150
var WAR_VPLYV_PER := 6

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


func _load_json(path: String) -> Variant:
	return DataUtil.load_json(path)


## Числа балансу з data/balance.json поверх запасних значень у коді.
## Повертає назви, яких гра не знає (друкарські помилки в JSON) — їх ловить тест.
func load_balance(path := "res://data/balance.json") -> Array:
	var unknown: Array = []
	var flat := DataUtil.flatten(_load_json(path))
	for k in flat:
		if k in self:
			set(k, DataUtil.like(get(k), flat[k]))
		else:
			unknown.append(k)
	return unknown


# ================= Спільні запити (їх кличуть кілька систем) =================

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


func has_healer() -> bool:
	for p in people:
		if "znakharka" in p["traits"] and not p["away"]:
			return true
	return false


func workers(b: String) -> Array:
	var out: Array = []
	for p in people:
		if p["job"] == b and not p["away"]:
			out.append(p)
	return out


func storage() -> int:
	var n := 0
	for b in of_type("komora", 1):
		n += int(BUILD["komora"]["storage"][buildings[b]["level"] - 1])
	return maxi(n, 40)


func has_post(p: String) -> bool:
	return posts.get(p, "") == "player"


func _season_decree(id: String) -> bool:
	return decree["id"] == id and clock < float(decree["until"])


func politics_lad() -> float:
	var t := 0.0
	if has_post("suddia"):
		t += 5.0
	if _season_decree("mir"):
		t += 8.0
	return t


func rank_index() -> int:
	var idx := 0
	for i in RANKS.size():
		if vplyv >= int(RANKS[i]["vplyv"]):
			idx = i
	return idx


func _place(kind: String, route: String) -> Dictionary:
	return ROUTES[route] if kind == "trade" else PLACES["pokhid"]


func _note_lad(title: String, v: float) -> void:
	lad_history.push_front([title, v])
	if lad_history.size() > 4:
		lad_history.resize(4)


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


# --- Стан, який раніше лежав біля своїх систем ---
var dev_setup := {"units": [{"kind": "hero", "trait": ""}, {"kind": "kozak", "trait": ""}, {"kind": "kozak", "trait": "voiak"}, {"kind": "naimyt", "trait": ""}],
	"enemy_n": 4, "osavul": false, "enemy": "zaloha", "weather": "auto", "cannon": true}
var _wage_acc := 0.0
var _current_event_title := ""
