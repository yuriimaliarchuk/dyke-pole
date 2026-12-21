extends RefCounted
## Лихо: приховане число, знаки, біди, каплиця.
## Спільний стан (гроші, ресурси, люди, будівлі, час) — у G; інші системи — через G.<система>.
## Свій стан система зберігає й відновлює сама: save_state() / load_state().

var lyho := 0.0                  # приховане лихо (для знаків, наступний крок)
var LYHO_DECAY_DAY := 0.5          # само поволі розвіюється
var KAPLYTSIA_DECAY_DAY := 2.0     # за кожен рівень каплиці
var LYHO_SIGNS := [20.0, 40.0, 60.0]
var MISFORTUNE_DROP := 15.0
var SICK_H := 24.0
const MISFORTUNES := ["fire", "sick", "hail", "murrain", "theft"]

# ================= Стан системи: нова гра, сейв =================

func reset() -> void:
	lyho = 0.0


func save_state() -> Dictionary:
	return {"lyho": lyho}


func load_state(d: Dictionary) -> void:
	lyho = float(d["lyho"])

# ================= Лихо: знаки, біди, каплиця =================
# Лихо — приховане число. Гра ніколи не називає його прямо: гравець бачить лише знаки.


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
	return G.clock < float(p.get("sick_until", 0.0))


func daily_lyho() -> void:
	var kap := G.khutir.max_level("kaplytsia")
	add_lyho(-(LYHO_DECAY_DAY + KAPLYTSIA_DECAY_DAY * kap))
	if lyho >= LYHO_SIGNS[1] and randf() < 0.5:
		G.log_msg("[color=#9a8a7a]Уночі знову вили собаки.[/color]")
	# біда: що більше лиха, то частіше
	if randf() < lyho / 300.0:
		_misfortune()


func _misfortune() -> void:
	var pool: Array = MISFORTUNES.duplicate()
	if G.khutir.max_level("koshara") < 1:
		pool.erase("murrain")
	if G.khutir.max_level("pole") < 1:
		pool.erase("hail")
	var kind: String = pool[randi() % pool.size()]
	var title := ""
	var text := ""
	match kind:
		"fire":
			var lost := floorf(G.res["wood"] * 0.4)
			G.res["wood"] -= lost
			title = "Пожежа"
			text = "Серед ночі зайнялася клуня. Погасили, та дерева згоріло %d. Звідки взявся вогонь — ніхто не знає." % int(lost)
		"sick":
			var home := G.people.filter(func(p): return not p["away"])
			if home.is_empty():
				return
			var p: Dictionary = home[randi() % home.size()]
			var h := SICK_H * (0.5 if G.liudy.has_healer() else 1.0)
			p["sick_until"] = G.clock + h * 3600.0
			title = "Хвороба"
			text = "%s злягла: жар, марить уві сні. Добу-дві не працюватиме.%s" % [p["name"], " Знахарка вже поралася біля неї." if G.liudy.has_healer() else ""]
		"hail":
			var lost2 := floorf(G.res["grain"] * 0.5)
			G.res["grain"] -= lost2
			title = "Град"
			text = "Посеред ясного дня вдарив град завбільшки з горіх. Зерна пропало %d." % int(lost2)
		"murrain":
			var lost3 := floorf(G.res["wool"] * 0.5)
			G.res["wool"] -= lost3
			title = "Падіж"
			text = "Вівці в кошарі стали як неживі. Кількох не вберегли. Вовни менше на %d." % int(lost3)
		"theft":
			var lost4 := mini(G.talers, 20 + randi() % 40)
			G.talers -= lost4
			title = "Пропажа"
			text = "Зранку скриня відчинена, а %d талерів нема. Замок цілий." % lost4
	add_lyho(-MISFORTUNE_DROP)
	G.log_msg("[color=#e88b6c]%s.[/color]" % title)
	G.sfx.emit("sad")
	G.popups.append({"type": "result", "title": title, "text": text})
	G.popup_ready.emit()
	G.changed.emit()


## Ворожка (якщо прийнята) натякає, але прямо не каже.
func lyho_hint() -> String:
	if lyho >= 60.0:
		return "Ворожка довго мовчить, а тоді шепоче: «Над твоїм хутором чорна хмара. Не я її кликала»."
	if lyho >= 30.0:
		return "Ворожка хмуриться: «Щось важке ходить довкола твоєї хати»."
	if lyho >= 10.0:
		return "Ворожка знизує плечима: «Тихо поки. Та й тиша буває різна»."
	return "Ворожка усміхається: «Чисто в тебе. Бережи»."
