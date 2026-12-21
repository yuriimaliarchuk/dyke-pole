extends RefCounted
## Події хутора, завдання й великі справи.
## Спільний стан (гроші, ресурси, люди, будівлі, час) — у G; інші системи — через G.<система>.
## Свій стан система зберігає й відновлює сама: save_state() / load_state().

var goal_index := 0
var events_seen: Dictionary = {}
var deeds_claimed: Dictionary = {}
var _current_event_title := ""

# ================= Стан системи: нова гра, сейв =================

func reset() -> void:
	goal_index = 0
	events_seen = {}
	deeds_claimed = {}


func save_state() -> Dictionary:
	return {"goal_index": goal_index, "events_seen": events_seen, "deeds_claimed": deeds_claimed}


func load_state(d: Dictionary) -> void:
	goal_index = int(d["goal_index"]); events_seen = d["events_seen"]; deeds_claimed = d["deeds_claimed"]

# ================= Події =================


func pick_event(where: String) -> Dictionary:
	var pool: Array = []
	var total := 0.0
	for ev in G.EVENTS:
		if ev["where"] != where:
			continue
		if ev.get("once", false) and events_seen.has(ev["id"]):
			continue
		if ev.has("building") and G.khutir.of_type(ev["building"], 1).is_empty():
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
	for ev in G.EVENTS:
		if ev["id"] == id:
			return ev
	return {}


func choice_available(ch: Dictionary) -> bool:
	var req: Dictionary = ch.get("requires", {})
	if G.talers < int(req.get("talers", 0)):
		return false
	if G.liudy.free_housing() < int(req.get("housing", 0)):
		return false
	for r in req.get("res", {}):
		if G.res[r] < float(req["res"][r]):
			return false
	return true


func choice_chance(ch: Dictionary, exp_id: int = -1) -> float:
	return minf(0.95, _base_chance(ch, exp_id) + (G.rada.event_bonus() if (ch.has("chance") or ch.has("vs_defense") or ch.has("vs_war")) else 0.0))


func _base_chance(ch: Dictionary, exp_id: int = -1) -> float:
	if ch.has("chance"):
		return float(ch["chance"])
	if ch.has("vs_defense"):
		var d := G.khutir.defense()
		return clampf(d / (d + float(ch["vs_defense"])), 0.05, 0.95)
	if ch.has("vs_war"):
		var e = G.pokhody.expedition_by_id(exp_id)
		var pw := G.pokhody.party_power(e) * 3.0 if e != null else 3.0
		return clampf(pw / (pw + float(ch["vs_war"])), 0.05, 0.95)
	return 1.0


## Пояснення для гравця: що зараз тягне лад угору чи вниз (за годину).
func lad_explain() -> Array:
	var out: Array = []   # [текст, добре?]
	for sg in G.lykho.lyho_signs():
		out.append([sg, false])
	var sick := G.people.filter(func(p): return G.lykho.is_sick(p))
	if not sick.is_empty():
		out.append(["хворіють: %s" % ", ".join(sick.map(func(p): return p["name"])), false])
	if G.chas.starving:
		out.append(["голод: нема ні харчу, ні сировини (−%d/год)" % int(G.HUNGER_LAD_H), false])
	elif G.chas.eating_raw:
		out.append(["харчу нема, їдять сировину сухом'ятку (−%d/год). Перевір кухню" % int(G.RAW_EAT_LAD_H), false])
	if not G.kukhnia.kitchen_has_raw() and G.khutir.workers_of_type("kukhnia").size() > 0:
		out.append(["кухні нема з чого варити %s: бракує %s" % [G.kukhnia.RECIPES[G.kukhnia.kitchen_recipe]["name"].to_lower(), G.kukhnia.kitchen_missing()], false])
	elif G.khutir.workers_of_type("kukhnia").is_empty():
		out.append(["на кухні нікого: харч ніхто не варить", false])
	if G.chas.unpaid:
		out.append(["наймитам нема чим платити (−1 за кожен талер боргу)", false])
	if not G.chas.starving and not G.chas.eating_raw:
		var t := G.liudy.lad_target()
		if G.lad < t - 0.5:
			out.append(["усі ситі: лад повертається до %d (+%.1f/год)" % [int(t), G.LAD_RECOVERY_H], true])
		elif G.lad > t + 0.5:
			out.append(["після свята лад поволі спадає до %d" % int(t), true])
		else:
			out.append(["лад стоїть на звичному рівні %d" % int(t), true])
	if G.kukhnia.diet != "" and int(G.kukhnia.RECIPES[G.kukhnia.diet]["lad"]) > 0:
		out.append(["%s на кухні: +%d до звичного рівня" % [G.kukhnia.RECIPES[G.kukhnia.diet]["name"].to_lower(), int(G.kukhnia.RECIPES[G.kukhnia.diet]["lad"])], true])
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
	var e = G.pokhody.expedition_by_id(exp_id)
	if e != null:
		e["waiting"] = false
	G.changed.emit()
	if summary != "":
		text += "\n\n[color=#6b4a2a]" + summary + "[/color]"
	return text


func apply_effects(eff: Dictionary, exp_id: int = -1) -> String:
	var parts: Array[String] = []
	if eff.has("talers"):
		var v := int(eff["talers"])
		G.talers = maxi(0, G.talers + v)
		parts.append("%+d тал." % v)
	if eff.has("chervintsi"):
		var v := int(eff["chervintsi"])
		G.chervintsi += v
		parts.append("%+d червінців" % v)
	if eff.has("vplyv"):
		var v := int(eff["vplyv"])
		G.vplyv = maxi(0, G.vplyv + v)
		parts.append("вплив %+d" % v)
	if eff.has("lyho"):
		G.lykho.add_lyho(float(eff["lyho"]))   # приховано: у тексті наслідків не показуємо
	if eff.has("lad"):
		var v := float(eff["lad"])
		G.lad = clampf(G.lad + v, 0.0, 100.0)
		parts.append("лад %+d" % int(v))
		G._note_lad(_current_event_title, v)
	for r in eff.get("res", {}):
		var v := float(eff["res"][r])
		G.res[r] = clampf(G.res[r] + v, 0.0, float(G.khutir.storage()))
		parts.append("%s %+d" % [G.RES[r]["name"], int(v)])
	for r in eff.get("res_pct", {}):
		var lost := floorf(G.res[r] * float(eff["res_pct"][r]))
		G.res[r] -= lost
		if lost > 0:
			parts.append("%s −%d" % [G.RES[r]["name"], int(lost)])
	if eff.has("person"):
		if G.liudy.free_housing() > 0:
			var p := G.liudy.add_person(G.liudy.make_person(eff["person"].get("kind", "kozak")))
			var e0 = G.pokhody.expedition_by_id(exp_id)
			if e0 != null:
				p["away"] = true
				e0["people"].append(p["id"])
			parts.append("на хуторі новий %s: %s (%s)" % [G.liudy.kind_name(p["kind"]), p["name"], G.liudy.trait_names(p)])
		else:
			parts.append("[хата повна, людина не залишилась]")
	var e = G.pokhody.expedition_by_id(exp_id)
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
	return G.GOALS[goal_index] if goal_index < G.GOALS.size() else null


func goal_progress(g: Dictionary) -> Array:
	match g["type"]:
		"build":
			return [mini(G.khutir.max_level(g["building"]), int(g["level"])), int(g["level"])]
		"assign":
			return [mini(G.khutir.workers_of_type(g["building"]).size(), int(g["count"])), int(g["count"])]
		"collect":
			return [mini(int(G.stats["collected"].get(g["res"], 0)), int(g["amount"])), int(g["amount"])]
		"earn":
			return [mini(int(G.stats["earned"]), int(g["amount"])), int(g["amount"])]
		"people":
			return [mini(G.people.size(), int(g["count"])), int(g["count"])]
		"vplyv":
			return [mini(G.vplyv, int(g["amount"])), int(g["amount"])]
		"have":
			return [mini(int(G.res[g["res"]]), int(g["amount"])), int(g["amount"])]
		"expedition":
			return [mini(int(G.stats["expeditions"].get(g["kind"], 0)), int(g["count"])), int(g["count"])]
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
	G.talers += int(rw.get("talers", 0))
	G.chervintsi += int(rw.get("chervintsi", 0))
	G.vplyv += int(rw.get("vplyv", 0))
	goal_index += 1
	G.log_msg("Завдання виконано: %s." % g["title"])
	G.sfx.emit("coin")
	G.changed.emit()
# ================= Великі справи =================


func deed_progress(d: Dictionary) -> Array:
	if d["type"] == "built_count":
		var n := 0
		for t in G.BUILD:
			if G.khutir.max_level(t) >= int(d["level"]):
				n += 1
		return [mini(n, int(d["count"])), int(d["count"])]
	return goal_progress(d)


func deed_done(d: Dictionary) -> bool:
	var pr := deed_progress(d)
	return pr[0] >= pr[1]


func claim_deed(id: String) -> void:
	for d in G.DEEDS:
		if d["id"] == id and deed_done(d) and not deeds_claimed.has(id):
			deeds_claimed[id] = true
			var rw: Dictionary = d.get("reward", {})
			G.talers += int(rw.get("talers", 0))
			G.chervintsi += int(rw.get("chervintsi", 0))
			G.vplyv += int(rw.get("vplyv", 0))
			G.log_msg("Велику справу звершено: %s!" % d["title"])
			G.popups.append({"type": "result", "title": "Велику справу звершено", "text": "[b]%s[/b]\n\n%s" % [d["title"], d["desc"]]})
			G.popup_ready.emit()
			G.changed.emit()


func deeds_ready() -> int:
	var n := 0
	for d in G.DEEDS:
		if deed_done(d) and not deeds_claimed.has(d["id"]):
			n += 1
	return n
