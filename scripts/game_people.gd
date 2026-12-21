extends "res://scripts/game_lykho.gd"
## Люди: імена, риси, пари й весілля, житло, зміни, настрій, робота.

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
