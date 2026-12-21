extends "res://scripts/systems/rada_core.gd"
## Січова рада: щоденний хід кампанії, гравець у виборах (кандидат, спонсор, угоди, агітація), події ради.
## Це одна система G.rada, розкладена на два файли: rada_core.gd (основа) і цей.
## Спільний стан (гроші, ресурси, люди, будівлі, час) — у G; інші системи — через G.<система>.
## Свій стан система зберігає й відновлює сама: save_state() / load_state().

const SWAY := {"talk": "Агітувати", "treat": "Пригостити", "bribe": "Підкупити отамана", "promise": "Пообіцяти посаду"}
var PEVENT_CHANCE_DAY := 0.3


# ---------- Фази й щоденне ----------


func tick_politics(h: float) -> void:
	_envoy_acc += h
	while _envoy_acc >= 24.0:
		_envoy_acc -= 24.0
		_daily_politics()
	if not nominated and phase() == "campaign":
		nominate()
	if not election_warned and G.clock >= election_at - ELECTION_WARN_H * 3600.0:
		election_warned = true
		G.popups.append({"type": "result", "title": "Скликають раду",
			"text": "За тиждень на Січі вибиратимуть кошового. Курені шумлять, кандидати сиплють грішми.\n\nЧас вирішити, з ким ти."})
		G.popup_ready.emit()
	if G.clock >= election_at:
		hold_election()


func _daily_politics() -> void:
	G.lykho.daily_lyho()
	_maybe_pevent()
	if kosh_party == "moskva":
		G.lykho.add_lyho(1.0)
	if has_post("skarb"):
		G.talers += 20
	if has_post("pysar"):
		G.vplyv += 3
	_envoy_visit()
	if phase() == "campaign" and nominated:
		_npc_campaign()
# ---------- Роль гравця ----------


func set_my_party(p: String) -> void:
	if not G.SICH["parties"].has(p) or not G.SICH["parties"][p]["player"] or candidate:
		return
	my_party = p
	G.changed.emit()


func candidate_reason() -> String:
	if phase() != "campaign" or not nominated:
		return "Висування — за два тижні до ради"
	if candidate:
		return "Ти вже кандидат"
	if stance["kind"] != "none":
		return "Ти вже обрав роль у цих виборах"
	if my_party == "":
		return "Спершу обери свою партію"
	if G.rank_index() < CANDIDATE_RANK:
		return "Балотуються зі званням «%s»" % G.RANKS[CANDIDATE_RANK]["name"]
	return ""


func become_candidate() -> void:
	if candidate_reason() != "":
		return
	candidates.append("player")
	stance = {"kind": "self", "cand": "player", "deal": "", "paid": 0}
	_sync_flags()
	G.log_msg("Ти висунувся в кошові від партії «%s»." % party_name(my_party))
	G.changed.emit()


func sponsor_reason(cand: String, amount: int) -> String:
	if phase() != "campaign" or not nominated:
		return "Кандидатів ще не висунули"
	if not cand in candidates or cand == "player":
		return "Такого кандидата нема"
	if stance["kind"] != "none" and not (stance["kind"] == "sponsor" and stance["cand"] == cand):
		return "Ти вже обрав роль у цих виборах"
	if G.talers < amount:
		return "Треба %d тал." % amount
	if honor < DEAL_MIN_HONOR:
		return "З тобою не домовляються: честі замало"
	return ""


## Фінансувати кандидата: гроші йдуть йому на кампанію, угода — що отримаєш після перемоги.
func sponsor(cand: String, amount: int, deal: String) -> void:
	if sponsor_reason(cand, amount) != "":
		return
	G.talers -= amount
	var n: Dictionary = npc_by_id(cand)
	n["funds"] = int(n["funds"]) + amount
	n["rel"] = int(n["rel"]) + amount / 10
	stance = {"kind": "sponsor", "cand": cand, "deal": deal if stance["kind"] != "sponsor" else stance["deal"],
		"paid": int(stance.get("paid", 0)) + amount}
	G.log_msg("Ти дав %s %d тал. на кампанію. Угода: %s." % [n["name"], amount, G.SICH["deals"][stance["deal"]]["name"]])
	G.sfx.emit("coin")
	G.changed.emit()


func endorse_reason(cand: String) -> String:
	if phase() != "campaign" or not nominated:
		return "Кандидатів ще не висунули"
	if stance["kind"] != "none":
		return "Ти вже обрав роль у цих виборах"
	if G.vplyv < ENDORSE_VPLYV:
		return "Треба %d впливу" % ENDORSE_VPLYV
	return ""


## Підтримати кандидата своїм іменем: дешево, кілька куренів схиляються до нього.
func endorse(cand: String) -> void:
	if endorse_reason(cand) != "":
		return
	G.vplyv -= ENDORSE_VPLYV
	stance = {"kind": "endorse", "cand": cand, "deal": "", "paid": 0}
	var n: Dictionary = npc_by_id(cand)
	n["rel"] = int(n["rel"]) + 10
	var ks := kurens.duplicate()
	ks.shuffle()
	for i in 2:
		_shift_cand(ks[i], cand, int(10 * honor_mult()))
	G.log_msg("Ти публічно підтримав %s." % n["name"])
	G.changed.emit()


func ally() -> String:
	return stance["cand"] if stance["kind"] != "none" else ""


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
	if G.clock < float(k.get("cool_until", 0.0)):
		return "Курінь ще пам'ятає твій прихід: %s" % G.fmt_time(float(k["cool_until"]) - G.clock)
	if k["cand"] == ally() and int(k["strength"]) >= 100:
		return "Курінь і так твердо за вашого"
	match mode:
		"talk":
			if G.vplyv < AGITATE_VPLYV:
				return "Треба %d впливу" % AGITATE_VPLYV
		"treat":
			if G.talers < TREAT_TALERS or G.res["honey"] < TREAT_HONEY:
				return "Треба %d тал. і %d меду" % [TREAT_TALERS, TREAT_HONEY]
		"bribe":
			if G.talers < BRIBE_TALERS:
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
			G.vplyv -= AGITATE_VPLYV
			amt = AGITATE_SHIFT
			txt = "Поговорили з отаманом."
		"treat":
			G.talers -= TREAT_TALERS
			G.res["honey"] -= TREAT_HONEY
			amt = TREAT_SHIFT
			txt = "Пригостили курінь медом."
		"bribe":
			G.talers -= BRIBE_TALERS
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
				k["cool_until"] = G.clock + KUREN_COOLDOWN_H * 3600.0
				var msg := "%s курінь: підкуп викрили! Отаман кричав на всю Січ, що його хотіли купити. Гроші пропали, честь −15, кілька куренів відвернулися." % k["name"]
				G.popups.append({"type": "result", "title": "Скандал на Січі", "text": msg})
				G.popup_ready.emit()
				G.log_msg("[color=#e88b6c]%s[/color]" % msg)
				G.changed.emit()
				return msg
			txt = "Отаман узяв гроші й мовчки кивнув."
		"promise":
			k["promise"] = true
			amt = PROMISE_SHIFT
			txt = "Отаманові пообіцяли посаду на Коші. Якщо переможеш — мусиш дати."
	_shift_cand(k, who, int(round(amt * honor_mult())))
	k["cool_until"] = G.clock + KUREN_COOLDOWN_H * 3600.0
	G.log_msg("%s курінь: %s" % [k["name"], txt])
	G.sfx.emit("coin" if mode in ["treat", "bribe"] else "click")
	G.changed.emit()
	return txt
# ================= Події ради між виборами =================


func _maybe_pevent() -> void:
	if randf() > PEVENT_CHANCE_DAY:
		return
	for p in G.popups:
		if p["type"] == "pevent":
			return
	var pool := pevent_pool()
	if pool.is_empty():
		return
	G.popups.append({"type": "pevent", "id": pool[randi() % pool.size()]})
	G.popup_ready.emit()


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
			G.talers = maxi(0, G.talers - 60)
			G.lykho.add_lyho(5)
			out = "Стрільці пожили, поїли, попили й пішли. Після них у хаті щось не так, наче чужий дух лишився."
		"garnizonb":
			_honor(5, "не пустив московських стрільців")
			G.vplyv = maxi(0, G.vplyv - 10)
			if kosh != null:
				kosh["rel"] = int(kosh["rel"]) - 20
			out = "Стрільці погрозили й поїхали. Кошовий цього не забуде, а товариство — тим паче."
		"posolstvoa":
			G.res["honey"] = maxf(0.0, G.res["honey"] - 10)
			G.talers += 80
			for k in kurens:
				if k["party"] == "korona":
					k["strength"] = mini(100, int(k["strength"]) + 5)
			out = "Посли розплатилися щедро: 80 талерів. Прокоронні курені про це вже знають."
		"posolstvob":
			out = "Посольство поїхало далі. Ніхто нічого не втратив, ніхто нічого не здобув."
		"khana":
			G.talers += 60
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
			G.talers = maxi(0, G.talers - 50)
			out = "Заплатив — і справа «загубилась». Суддя задоволений."
		"sudb":
			var sud: Dictionary = npc_by_id(posts["suddia"])
			if randf() < 0.5 + honor / 200.0:
				_honor(5, "виграв суд")
				sud["rel"] = int(sud["rel"]) - 10
				out = "Свідки стали за тебе, і рада присудила твою правду. Суддя скреготав зубами."
			else:
				G.talers = maxi(0, G.talers - 100)
				out = "Суддя є суддя: присудив штраф 100 талерів. На Січі кажуть, що правда буває дорога."
		"skargaa":
			G.talers = maxi(0, G.talers - 60)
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
			G.vplyv += 5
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
	G.changed.emit()
	return out
