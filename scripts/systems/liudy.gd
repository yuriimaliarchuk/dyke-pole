extends RefCounted
## Люди: імена, риси, пари й весілля, житло, зміни, настрій, робота.
## Спільний стан (гроші, ресурси, люди, будівлі, час) — у G; інші системи — через G.<система>.
## Свій стан система зберігає й відновлює сама: save_state() / load_state().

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
var FATIGUE := [1.0, 1.0, 1.0, 0.9, 0.8, 0.7]   # за кількістю змін поспіль на одній роботі
var shift_no := 1

# ================= Стан системи: нова гра, сейв =================

func reset() -> void:
	shift_no = 1


## Стартові жителі нового хутора.
func add_start_people() -> void:
	add_person({"name": "Ти", "kind": "hero", "traits": ["pratsovytyi"]})
	var ostap := add_person({"name": "Остап Щука", "kind": "kozak", "traits": ["ribalka"]})
	add_person({"name": "Петро Безштанько", "kind": "naimyt", "traits": ["pyiak"]})
	var odarka := add_person({"name": "Одарка Щука", "kind": "druzhyna", "sex": "f", "traits": ["hospodynia"]})
	ostap["spouse"] = odarka["id"]
	odarka["spouse"] = ostap["id"]


func save_state() -> Dictionary:
	return {"shift_no": shift_no}


## Люди лежать у спільному G.people, але їхні поля й робота — справа цієї системи.
func load_state(d: Dictionary) -> void:
	shift_no = int(d["shift_no"])
	for p in G.people:
		p["streak"] = int(p["streak"]); p["spouse"] = int(p["spouse"]); p["grief_until"] = float(p["grief_until"])
	# Якщо місць стало менше (баланс змінився) — зайвих людей знімаємо з роботи
	for b in G.buildings:
		var ws := workers(b)
		var over := ws.size() - slots(b)
		for p in ws:
			if over <= 0:
				break
			if p.get("slot", "") == "extra" or slots(b) == 0:
				p["job"] = ""
				p["slot"] = ""
				over -= 1
	for b in G.buildings:
		normalize_slots(b)

func has_healer() -> bool:
	for p in G.people:
		if "znakharka" in p["traits"] and not p["away"]:
			return true
	return false


func workers(b: String) -> Array:
	var out: Array = []
	for p in G.people:
		if p["job"] == b and not p["away"]:
			out.append(p)
	return out


# ================= Люди =================


func add_person(p: Dictionary) -> Dictionary:
	var sex: String = p.get("sex", "m")
	var person := {"id": G.next_id, "name": p.get("name", _random_name(sex)), "traits": p.get("traits", []),
		"kind": p.get("kind", "naimyt"), "job": "", "away": false, "mood": "normal", "streak": 0, "last_job": "",
		"sex": sex, "spouse": -1, "grief_until": 0.0}
	if p.has("face"):
		person["face"] = int(p["face"])
	G.next_id += 1
	G.people.append(person)
	return person


func _random_name(sex: String = "m") -> String:
	var f: Array = G.NAMES["first_f"] if sex == "f" else G.NAMES["first"]
	var l: Array = G.NAMES["last"]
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
	if p.get("sex", "m") == "f" and G.TRAITS[t].has("name_f"):
		return G.TRAITS[t]["name_f"]
	return G.TRAITS[t]["name"]
# ================= Пари =================


func spouse_of(p: Dictionary) -> Variant:
	if int(p.get("spouse", -1)) < 0:
		return null
	return person_by_id(int(p["spouse"]))


func is_single(p: Dictionary) -> bool:
	return int(p.get("spouse", -1)) < 0 and p["kind"] != "vorozhka"


func couples_home() -> int:
	var n := 0
	for p in G.people:
		var s = spouse_of(p)
		if s != null and p.get("sex", "m") == "m" and not p["away"] and not s["away"]:
			n += 1
	return n


## З ким ця людина може побратися: вільні вдома, протилежної статі.
func match_candidates(p: Dictionary) -> Array:
	var out: Array = []
	for q in G.people:
		if q != p and is_single(q) and not q["away"] and q.get("sex", "m") != p.get("sex", "m"):
			out.append(q)
	return out


func wedding_reason(p: Dictionary) -> String:
	if not is_single(p):
		return "Уже в парі"
	if p["away"]:
		return "Зараз у дорозі"
	if G.talers < WEDDING_TALERS:
		return "На весілля треба %d тал." % WEDDING_TALERS
	if G.res["honey"] < WEDDING_HONEY:
		return "На весілля треба %d меду" % WEDDING_HONEY
	return ""


func marry(a_id: int, b_id: int) -> bool:
	var a = person_by_id(a_id)
	var b = person_by_id(b_id)
	if a == null or b == null or a == b or a.get("sex", "m") == b.get("sex", "m"):
		return false
	if wedding_reason(a) != "" or wedding_reason(b) != "":
		return false
	G.talers -= WEDDING_TALERS
	G.res["honey"] -= WEDDING_HONEY
	_pair(a, b)
	G.lad = minf(100.0, G.lad + WEDDING_LAD)
	G._note_lad("весілля", WEDDING_LAD)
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
	if G.talers < SVATY_TALERS + WEDDING_TALERS:
		return "Сватам і на весілля треба %d тал." % (SVATY_TALERS + WEDDING_TALERS)
	if free_housing() <= 0:
		return "У хаті нема місця для молодої"
	return ""


## Посватати дівчину з округи: вона приходить на хутір дружиною.
func send_svaty(pid: int) -> bool:
	var p = person_by_id(pid)
	if p == null or svaty_reason(p) != "":
		return false
	G.talers -= SVATY_TALERS + WEDDING_TALERS
	G.res["honey"] -= WEDDING_HONEY
	var bride := add_person(make_person("druzhyna", "f"))
	_pair(p, bride)
	G.lad = minf(100.0, G.lad + WEDDING_LAD)
	G._note_lad("весілля", WEDDING_LAD)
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
	G.log_msg("Весілля: %s і %s." % [groom["name"], bride["name"]])
	G.popups.append({"type": "result", "title": "Весілля на хуторі", "text": txt})
	G.popup_ready.emit()
	G.sfx.emit("wedding")
	G.changed.emit()


## Людина пішла з хутора назавжди. died — загинула; інакше пішла сама.
func person_gone(p: Dictionary, died: bool) -> void:
	var s = spouse_of(p)
	if s == null:
		return
	s["spouse"] = -1
	if died:
		s["grief_until"] = G.clock + GRIEF_H * 3600.0
		G.lad -= GRIEF_LAD
		G._note_lad("горе в родині", -GRIEF_LAD)
		G.sfx.emit("sad")
		G.log_msg("[color=#e88b6c]%s у жалобі.[/color]" % s["name"])


func grieving(p: Dictionary) -> bool:
	return G.clock < float(p.get("grief_until", 0.0))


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


func person_by_id(pid: int) -> Variant:
	for p in G.people:
		if int(p["id"]) == pid:
			return p
	return null


func home_count() -> int:
	var n := 0
	for p in G.people:
		if not p["away"]:
			n += 1
	return n


func naimyt_count() -> int:
	var n := 0
	for p in G.people:
		if p["kind"] == "naimyt":
			n += 1
	return n


func housing() -> int:
	var n := 0
	for b in G.khutir.of_type("hata", 1):
		n += int(G.BUILD["hata"]["housing"][G.buildings[b]["level"] - 1])
	return n


func free_housing() -> int:
	return housing() - G.people.size()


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
	var ty := G.khutir.T(b) if G.buildings.has(b) else b
	var m := 1.0
	for t in p["traits"]:
		var w: Dictionary = G.TRAITS[t].get("work", {})
		m *= float(w.get(ty, 1.0)) * float(w.get("all", 1.0))
	return m


func mood_mult(p: Dictionary) -> float:
	return float(G.MOODS[p.get("mood", "normal")]["mult"])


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
	if G.lykho.is_sick(p):
		return 0.0
	if slot_for(p, b) == "base":
		return trait_mult(p, b) * family_mult(p)
	return trait_mult(p, b) * mood_mult(p) * fatigue_mult(p, b) * family_mult(p)


func on_shift(p: Dictionary) -> bool:
	return p["job"] != "" and p.get("slot", "") == "extra"


func any_on_shift() -> bool:
	for p in G.people:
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
	var cand: Array = G.people.filter(func(p): return not p["away"] and p["kind"] != "vorozhka" and p["job"] == "")
	cand.sort_custom(func(a, c):
		return trait_mult(a, b) * mood_mult(a) * fatigue_mult(a, b) > trait_mult(c, b) * mood_mult(c) * fatigue_mult(c, b))
	var free_n := extra_slots(b)
	for p in cand:
		if free_n <= 0:
			break
		if float(G.MOODS[p["mood"]]["mult"]) <= 0.0:
			continue
		p["job"] = b
		p["slot"] = "extra"
		free_n -= 1
	normalize_slots(b)
	G.log_msg("%s: розставили на зміну." % G.khutir.B(b)["name"])
	G.changed.emit()


func new_shift() -> void:
	shift_no += 1
	var spivak := false
	for p in G.people:
		if "spivak" in p["traits"] and not p["away"]:
			spivak = true
	for p in G.people:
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
		G.log_msg("Нова зміна: у людей на додаткових місцях новий настрій.")
	G.changed.emit()


func _roll_mood(p: Dictionary, rested: bool, spivak: bool) -> String:
	if rested and randf() < 0.6:
		return "rested"
	var total := 0.0
	var w := {}
	for m in G.MOODS:
		var x := float(G.MOODS[m]["weight"])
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
	return G.MOODS[p.get("mood", "normal")]["name"]


func lad_target() -> float:
	var t := G.LAD_BASE
	for p in G.people:
		if "spivak" in p["traits"] and not p["away"]:
			t += 5.0
	if G.kukhnia.diet != "":
		t += float(G.kukhnia.RECIPES[G.kukhnia.diet]["lad"])
	t += minf(COUPLE_LAD * couples_home(), COUPLE_LAD_MAX)
	t += G.rada.politics_lad()
	t += G.lykho.lyho_lad()
	return minf(t, 95.0)


## Бонус раціону до всієї роботи.
func diet_mult() -> float:
	if G.kukhnia.diet == "":
		return 1.0
	var m := 1.0 + float(G.kukhnia.RECIPES[G.kukhnia.diet]["work"])
	for p in G.khutir.workers_of_type("kukhnia"):
		if "hospodynia" in p["traits"]:
			m += float(G.TRAITS["hospodynia"]["diet"])
			break
	return m


func lad_mult() -> float:
	return 0.7 + G.lad / 100.0 * 0.6


func base_slots(b: String) -> int:
	var lvl: int = G.buildings[b]["level"]
	if lvl <= 0 or not G.khutir.B(b).has("base"):
		return 0
	return int(G.khutir.B(b)["base"][lvl - 1])


func extra_slots(b: String) -> int:
	var lvl: int = G.buildings[b]["level"]
	if lvl <= 0 or not G.khutir.B(b).has("extra"):
		return 0
	return int(G.khutir.B(b)["extra"][lvl - 1])


func slots(b: String) -> int:
	return base_slots(b) + extra_slots(b)


func workers_in(b: String, slot: String) -> Array:
	return workers(b).filter(func(p): return p.get("slot", "base") == slot)


## Основні місця займають найвправніші за рисами; решта — на додаткових (повинність змінами).
func normalize_slots(b: String) -> void:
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
	if b != "" and (not G.buildings.has(b) or G.buildings[b]["level"] <= 0):
		return
	if b != "" and workers(b).size() >= slots(b):
		return
	var old: String = p["job"]
	p["job"] = b
	p["slot"] = ""
	if b != "":
		p["slot"] = "extra"
		normalize_slots(b)
	if old != "" and old != b:
		normalize_slots(old)
	G.changed.emit()


## Хто може піти в похід: без роботи або з додаткового місця.
func can_go(p: Dictionary) -> bool:
	if p["away"] or p["kind"] == "vorozhka":
		return false
	return p["job"] == "" or p.get("slot", "") == "extra"
