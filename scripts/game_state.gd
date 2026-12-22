extends Node
## Ядро гри (автозавантаження G, разом із game.gd).
## Тут лише те, чим користуються всі: сигнали, дані з data/*.json, спільний стан (час, гроші, ресурси,
## люди, будівлі, черга подій) і самі системи. Усе інше живе в системах (scripts/systems/*.gd).
## Реальний час: виробництво, їжа, будівництво й походи йдуть, навіть коли гра закрита
## (офлайн-прогрес до OFFLINE_CAP_H годин). UI лише читає стан і кличе дії. Див. docs/architecture.md.

const BattleSim = preload("res://scripts/battle.gd")
const DataUtil = preload("res://scripts/data_util.gd")
const SaveMigrations = preload("res://scripts/save_migrations.gd")
const SAVE_PATH := "user://khutir_save.json"

signal changed
signal log_added(text: String)
signal sfx(name: String)  # звук для autoload Snd
signal popup_ready          # з'явилась подія чи підсумок, який треба показати

# --- Системи гри. Кожна тримає свій стан; звертання: G.<система>.<що> ---
var lykho := preload("res://scripts/systems/lykho.gd").new()
var liudy := preload("res://scripts/systems/liudy.gd").new()
var rada := preload("res://scripts/systems/rada.gd").new()
var yarmarok := preload("res://scripts/systems/yarmarok.gd").new()
var khutir := preload("res://scripts/systems/khutir.gd").new()
var sezony := preload("res://scripts/systems/sezony.gd").new()
var kukhnia := preload("res://scripts/systems/kukhnia.gd").new()
var pokhody := preload("res://scripts/systems/pokhody.gd").new()
var podii := preload("res://scripts/systems/podii.gd").new()
var chas := preload("res://scripts/systems/chas.gd").new()
var sporiad := preload("res://scripts/systems/sporiad.gd").new()
var dev := preload("res://scripts/systems/dev.gd").new()

# --- Баланс, спільний для кількох систем (перекривається data/balance.json) ---
var START_TALERS := 60
var START_CHERVINTSI := 20
var START_RES := {"wood": 30, "fish": 20, "grain": 10, "honey": 0, "wool": 0, "powder": 0, "salt": 0, "kharch": 40, "pryp": 0}
var RAW_EAT_LAD_H := 1.0          # якщо харчу нема, їдять сировину сухом'ятку: лад падає, але повільно
var FOOD_PER_PERSON_H := 1.0
var LAD_BASE := 60.0
var LAD_RECOVERY_H := 0.5
var HUNGER_LAD_H := 3.0
var OFFLINE_CAP_H := 12.0
var FIRST_EVENT_MIN := 6.0

# --- Дані з data/*.json ---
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

# --- Спільний стан (його читають і міняють кілька систем) ---
var clock := 0.0                 # ігровий час, секунди
var speed := 1.0                 # множник швидкості для тестів
var talers := 0
var chervintsi := 0
var vplyv := 0
var lad := LAD_BASE
var res: Dictionary = {}
var buildings: Dictionary = {}   # id -> {type, cell, level, ready, build_until, build_to}; формат — справа G.khutir
var people: Array = []           # {id, name, traits, kind, job, away...}; поля — справа G.liudy
var stats: Dictionary = {}
var popups: Array = []           # черга: {type: "event"/"summary"/"expedition_done", ...}
var next_id := 1
var lad_history: Array = []      # останні стрибки ладу: [назва, зміна]
var _save_acc := 0.0
var _offline := false
var _offline_events := 0


func _load_json(path: String) -> Variant:
	return DataUtil.load_json(path)


## Числа балансу з data/balance.json поверх запасних значень у коді (у ядрі й системах).
## Повертає назви, яких гра не знає (друкарські помилки в JSON) — їх ловить тест.
func load_balance(path := "res://data/balance.json") -> Array:
	var unknown: Array = []
	var flat := DataUtil.flatten(_load_json(path))
	var owners: Array = [self] + systems().values()
	for k in flat:
		var found := false
		for o in owners:
			if k in o:
				o.set(k, DataUtil.like(o.get(k), flat[k]))
				found = true
				break
		if not found:
			unknown.append(k)
	return unknown


## Системи, чий стан іде в сейв, у порядку скидання й завантаження. Хутір — першим (він лагодить формат
## будівель, які читають інші). Порядок решти тримаємо сталим: від нього залежить жереб нової гри.
## Нова система: додай сюди і дай їй reset() / save_state() / load_state().
func systems() -> Dictionary:
	return {"khutir": khutir, "kukhnia": kukhnia, "chas": chas, "rada": rada, "liudy": liudy, "pokhody": pokhody,
		"podii": podii, "yarmarok": yarmarok, "sezony": sezony, "lykho": lykho, "sporiad": sporiad}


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


func rank_index() -> int:
	var idx := 0
	for i in RANKS.size():
		if vplyv >= int(RANKS[i]["vplyv"]):
			idx = i
	return idx


func _note_lad(title: String, v: float) -> void:
	lad_history.push_front([title, v])
	if lad_history.size() > 4:
		lad_history.resize(4)
