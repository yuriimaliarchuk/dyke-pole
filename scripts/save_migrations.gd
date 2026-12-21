extends RefCounted
## Версії сейвів. Сейв зберігає свою версію; під час завантаження старий сейв проходить ланцюжок
## міграцій _to_2, _to_3… до поточної VERSION, і лише тоді гра його читає.
##
## Як додати нове поле в сейв:
##   1) підняти VERSION на 1;
##   2) дописати static func _to_N(d, g), яка ставить полю значення за замовчуванням;
##   3) додати рядок у match нижче й тест у tests/test_runner.gd (_save_tests).
## Нова система окремої міграції не потребує: якщо її розділу в сейві нема, гра викличе її reset().
## Так у load_game() не треба розкидати перевірок «а раптом поля нема» — там завжди поточний формат.

const VERSION := 3


## Підтягує сейв до поточної версії. Повертає false, якщо сейв зіпсований або з новішої гри.
static func migrate(d: Dictionary, g: Object) -> bool:
	var v := int(d.get("version", 0))
	if v < 1 or v > VERSION:
		return false
	while v < VERSION:
		match v:
			1: _to_2(d, g)
			2: _to_3(d)
		v += 1
		d["version"] = v
	return true


## 1 → 2: поля, які з'являлися поступово у версії 1 (зміни, сезони, лихо, земля, кухня, родини).
static func _to_2(d: Dictionary, g: Object) -> void:
	var clock := float(d.get("clock", 0.0))
	var defaults := {
		"speed": 1.0, "shift_end": clock + float(g.chas.SHIFT_H) * 3600.0, "shift_no": 1, "deeds_claimed": {},
		"event_timer": float(g.FIRST_EVENT_MIN) * 60.0, "season_idx": 0, "season_end": clock + float(g.sezony.SEASON_H) * 3600.0,
		"season_yield": "normal", "season_forecast": "normal", "lyho": 0.0, "terrain_mods": {}, "khar_used": 0,
		"clearing": [], "flags": {}, "kitchen_recipe": "yushka", "zahot_mode": "off",
	}
	for k in defaults:
		if not d.has(k):
			d[k] = defaults[k]
	for p in d.get("people", []):
		var pd := {"mood": "normal", "last_job": "", "streak": 0, "sex": "m", "spouse": -1, "grief_until": 0.0}
		for k in pd:
			if not p.has(k):
				p[k] = pd[k]
	if d.has("rada"):
		var rd: Dictionary = d["rada"]
		for k in [["pending_appoint", []], ["envoy_acc", 0.0]]:
			if not rd.has(k[0]):
				rd[k[0]] = k[1]
		rd["stance"]["paid"] = rd["stance"].get("paid", 0)
		rd["decree"]["season"] = rd["decree"].get("season", -1)


## 2 → 3: системи стали окремими об'єктами. Спільний стан — у "core", стан кожної системи — у "systems".
const V3_SYSTEMS := {
	"khutir": ["feast_ready_at", "terrain_mods", "khar_used", "clearing"],
	"kukhnia": ["kitchen_recipe", "zahot_mode"],
	"chas": ["shift_end", "event_timer", "flags"],
	"liudy": ["shift_no"],
	"pokhody": ["expeditions"],
	"podii": ["goal_index", "events_seen", "deeds_claimed"],
	"yarmarok": ["market"],
	"sezony": ["season_idx", "season_end", "season_yield", "season_forecast"],
	"lykho": ["lyho"],
}
const V3_CORE := ["clock", "speed", "talers", "chervintsi", "vplyv", "lad", "res", "buildings", "people", "stats", "next_id"]


static func _to_3(d: Dictionary) -> void:
	var core := {}
	for k in V3_CORE:
		core[k] = d[k]
		d.erase(k)
	var sys := {}
	for s in V3_SYSTEMS:
		sys[s] = {}
		for k in V3_SYSTEMS[s]:
			sys[s][k] = d[k]
			d.erase(k)
	if d.has("rada"):   # сейв з часів до ради: розділу нема — рада почне з нуля
		sys["rada"] = d["rada"]
		d.erase("rada")
	d["core"] = core
	d["systems"] = sys
