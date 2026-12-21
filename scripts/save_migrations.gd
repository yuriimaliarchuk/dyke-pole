extends RefCounted
## Версії сейвів. Сейв зберігає свою версію; під час завантаження старий сейв проходить ланцюжок
## міграцій _to_2, _to_3… до поточної VERSION, і лише тоді гра його читає.
##
## Як додати нове поле в сейв:
##   1) підняти VERSION на 1;
##   2) дописати static func _to_N(d, g), яка ставить полю значення за замовчуванням;
##   3) додати рядок у match нижче й тест у tests/test_runner.gd (_save_tests).
## Так у load_game() не треба розкидати перевірок «а раптом поля нема» — там завжди поточний формат.

const VERSION := 2


## Підтягує сейв до поточної версії. Повертає false, якщо сейв зіпсований або з новішої гри.
static func migrate(d: Dictionary, g: Object) -> bool:
	var v := int(d.get("version", 0))
	if v < 1 or v > VERSION:
		return false
	while v < VERSION:
		match v:
			1: _to_2(d, g)
		v += 1
		d["version"] = v
	return true


## 1 → 2: поля, які з'являлися поступово у версії 1 (зміни, сезони, лихо, земля, кухня, родини).
static func _to_2(d: Dictionary, g: Object) -> void:
	var clock := float(d.get("clock", 0.0))
	var defaults := {
		"speed": 1.0, "shift_end": clock + float(g.SHIFT_H) * 3600.0, "shift_no": 1, "deeds_claimed": {},
		"event_timer": float(g.FIRST_EVENT_MIN) * 60.0, "season_idx": 0, "season_end": clock + float(g.SEASON_H) * 3600.0,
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
