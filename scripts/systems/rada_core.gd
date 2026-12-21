extends RefCounted
## Січова рада, основа: курені, старшини, політика партій, накази, вибори, посади.
## Спільний стан (гроші, ресурси, люди, будівлі, час) — у G; інші системи — через G.<система>.

var DUTY := 0.15                  # мито на митниці: частка товару (кошовий може змінити, див. duty())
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

# ================= Стан системи: нова гра, сейв =================

func reset() -> void:
	_reset_sich()


func save_state() -> Dictionary:
	return {"kurens": kurens, "npcs": npcs, "posts": posts, "candidates": candidates, "stance": stance, "honor": honor,
		"my_party": my_party, "kosh_party": kosh_party, "election_at": election_at, "election_warned": election_warned,
		"nominated": nominated, "decree": decree, "duty_free_until": duty_free_until, "pending_appoint": pending_appoint,
		"envoy_acc": _envoy_acc}


func load_state(rd: Dictionary) -> void:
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

func has_post(p: String) -> bool:
	return posts.get(p, "") == "player"


func _season_decree(id: String) -> bool:
	return decree["id"] == id and G.clock < float(decree["until"])


func politics_lad() -> float:
	var t := 0.0
	if has_post("suddia"):
		t += 5.0
	if _season_decree("mir"):
		t += 8.0
	return t


# ================= Рада й вибори кошового =================
# Цикл — рік гри (4 тижні). Тижні 1–2: посади працюють, кошовий видає накази.
# Тижні 3–4: висування кандидатів, угоди й кампанія. Потім рада.


func _reset_sich() -> void:
	kurens = []
	for k in G.SICH.get("kurens", []):
		var kk: Dictionary = k.duplicate(true)
		kk["cool_until"] = 0.0
		kk["cand"] = ""
		kk["promise"] = false
		kk["grudge"] = false
		kurens.append(kk)
	npcs = []
	var names: Array = G.SICH.get("npc_names", []).duplicate()
	names.shuffle()
	var plist := ["volia", "volia", "volia", "korona", "korona", "porta", "porta", "moskva", "moskva", "volia", "korona", "porta"]
	var tlist: Array = G.SICH.get("traits", {}).keys()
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
	election_at = G.clock + YEAR_H * 3600.0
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
	return G.SICH["parties"][p]["name"]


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


func player_posts() -> Array:
	var out: Array = []
	for p in POSTS:
		if has_post(p):
			out.append(p)
	return out


func phase() -> String:
	return "campaign" if G.clock >= election_at - CAMPAIGN_H * 3600.0 else "between"


## Сила агітації залежить від честі: 50 — звичайна, 100 — у 1.4 раза сильніша, 0 — у 0.6.
func honor_mult() -> float:
	return 0.6 + honor / 125.0


func _honor(d: float, why: String) -> void:
	honor = clampf(honor + d, 0.0, 100.0)
	G.log_msg("Честь %+d: %s." % [int(d), why])


func duty() -> float:
	if G.clock < duty_free_until:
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


func _envoy_visit() -> void:
	var w: Dictionary = G.SICH["envoys"]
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
	G.log_msg(G.SICH["envoy_lines"][party] % k["name"])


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
		lines.append("• %s — %s, %s" % [n["name"], party_name(n["party"]).to_lower(), G.SICH["traits"][n["trait"]]["name"]])
	lines.append("\nДо ради два тижні. Можна фінансувати кандидата, підтримати фаворита або, якщо маєш звання, висунутися самому.")
	G.popups.append({"type": "result", "title": "Висування кандидатів", "text": "\n".join(lines)})
	G.popup_ready.emit()
	_sync_flags()
	G.changed.emit()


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
	for p in G.SICH["parties"]:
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
		lines.append("%s (%s) — %d козаків" % [holder_name(c).capitalize() if c == "player" else holder_name(c), G.SICH["parties"][cand_party(c)]["short"], int(votes[c])])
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
		G.vplyv += KOSH_VPLYV
		G.chervintsi += 20
		pending_appoint = POSTS.slice(1)
	else:
		var wn: Dictionary = npc_by_id(win)
		lines.append("[b]Кошовий — %s[/b] (%s, %s)." % [wn["name"], party_name(wn["party"]).to_lower(), G.SICH["traits"][wn["trait"]]["name"]])
		lines.append(G.SICH["parties"][wn["party"]]["policy"])
		_npc_appoint(win, lines)
	if kosh_party == "moskva":
		lines.append("\nНа Січі запахло чужим. Багато хто цього не забуде.")
	# що було обіцяно куреням, але не дано — запам'ятають
	election_at = G.clock + YEAR_H * 3600.0
	election_warned = false
	nominated = false
	candidates = []
	_sync_flags()
	G.log_msg("Рада обрала кошового: %s." % holder_name(win))
	G.sfx.emit("event")
	G.popups.append({"type": "result", "title": "Рада обрала кошового", "text": "\n".join(lines)})
	G.popup_ready.emit()
	if win == "player":
		G.popups.append({"type": "appoint"})
		G.popup_ready.emit()
	else:
		_break_promises()
		stance = {"kind": "none", "cand": "", "deal": "", "paid": 0}
	G.changed.emit()


## Кошовий-старшина роздає посади: угоду з гравцем виконує залежно від риси, решту — своїм.
func _npc_appoint(win: String, lines: Array[String]) -> void:
	var wn: Dictionary = npc_by_id(win)
	var tr: Dictionary = G.SICH["traits"][wn["trait"]]
	var me_post := ""
	if stance["kind"] == "sponsor" and stance["cand"] == win:
		var keep := float(tr["keep"]) * (1.0 if honor >= DEAL_MIN_HONOR else 0.5)
		if randf() < keep:
			match stance["deal"]:
				"post":
					me_post = "pending"
					lines.append("\n%s дотримав слова: обирай посаду на Коші." % wn["name"])
				"duty":
					duty_free_until = G.clock + YEAR_H * 3600.0
					lines.append("\n%s дотримав слова: рік твої валки минають митниці без мита." % wn["name"])
				"vplyv":
					G.vplyv += 30
					lines.append("\n%s дотримав слова: вплив +30." % wn["name"])
			wn["rel"] = int(wn["rel"]) + 10
		else:
			lines.append("\n%s узяв твої гроші й забув про угоду. Таких на Січі називають по-різному." % wn["name"])
			wn["rel"] = int(wn["rel"]) - 20
	elif stance["kind"] == "endorse" and stance["cand"] == win:
		G.vplyv += 15
		lines.append("\nТвій кандидат переміг: вплив +15.")
		if randf() < 0.5:
			posts["oboz"] = "player"
			lines.append("%s пам'ятає підтримку й робить тебе обозним." % wn["name"])
	elif stance["kind"] == "self":
		G.vplyv = maxi(0, G.vplyv - 10)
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
		G.popups.append({"type": "choose_post"})
		G.popup_ready.emit()


## Гравець обрав посаду за угодою: старшина з неї йде.
func take_post(p: String) -> void:
	if not p in POSTS or p == "kosh":
		return
	posts[p] = "player"
	G.log_msg("Ти тепер — %s." % G.SICH["posts"][p]["name"].to_lower())
	G.changed.emit()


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
	G.changed.emit()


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
			G.log_msg("[color=#e88b6c]%s курінь пам'ятає порушену обіцянку.[/color]" % k["name"])
# ---------- Влада посад ----------


func buy_post_price(p: String) -> int:
	var price := int(G.SICH["posts"][p]["price"])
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
	if G.talers < buy_post_price(p):
		return "Треба %d тал." % buy_post_price(p)
	return ""


func buy_post(p: String) -> void:
	if buy_post_reason(p) != "":
		return
	G.talers -= buy_post_price(p)
	posts[p] = "player"
	_honor(-5, "купив посаду")
	G.sfx.emit("coin")
	G.changed.emit()


func take_treasury() -> void:
	if not has_post("skarb"):
		return
	G.talers += TREASURY_TAKE
	if randf() < TREASURY_RISK:
		_honor(-20, "спіймали на крадіжці з казни")
		posts["skarb"] = _npc_of_party(kosh_party, posts.values())
		G.popups.append({"type": "result", "title": "Злодій у скарбниці",
			"text": "Писар перерахував казну й не дорахувався. Тебе прогнали з посади скарбничого. Гроші лишилися в тебе, а от честь — ні."})
		G.popup_ready.emit()
	else:
		G.log_msg("Ти взяв з казни %d тал. Ніхто не помітив. Поки що." % TREASURY_TAKE)
	G.sfx.emit("coin")
	G.changed.emit()


func decree_reason() -> String:
	if not is_kosh:
		return "Накази видає кошовий"
	if int(decree.get("season", -1)) == G.sezony.season_idx:
		return "Цього сезону наказ уже був"
	return ""


func issue_decree(id: String) -> void:
	if decree_reason() != "" or not G.SICH["decrees"].has(id):
		return
	decree = {"id": id, "until": G.sezony.season_end, "season": G.sezony.season_idx}
	match id:
		"podatok":
			G.talers += 150
			_honor(-5, "податок з куренів")
		"mir":
			for k in kurens:
				if k["party"] == my_party:
					k["strength"] = mini(100, int(k["strength"]) + 5)
	G.log_msg("Наказ кошового: %s." % G.SICH["decrees"][id]["name"])
	G.changed.emit()
