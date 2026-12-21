extends "res://scripts/game_pokhody.gd"
## Події хутора, завдання й великі справи.

# ================= Події =================

func pick_event(where: String) -> Dictionary:
	var pool: Array = []
	var total := 0.0
	for ev in EVENTS:
		if ev["where"] != where:
			continue
		if ev.get("once", false) and events_seen.has(ev["id"]):
			continue
		if ev.has("building") and of_type(ev["building"], 1).is_empty():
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
	for ev in EVENTS:
		if ev["id"] == id:
			return ev
	return {}


func choice_available(ch: Dictionary) -> bool:
	var req: Dictionary = ch.get("requires", {})
	if talers < int(req.get("talers", 0)):
		return false
	if free_housing() < int(req.get("housing", 0)):
		return false
	for r in req.get("res", {}):
		if res[r] < float(req["res"][r]):
			return false
	return true


func choice_chance(ch: Dictionary, exp_id: int = -1) -> float:
	return minf(0.95, _base_chance(ch, exp_id) + (event_bonus() if (ch.has("chance") or ch.has("vs_defense") or ch.has("vs_war")) else 0.0))


func _base_chance(ch: Dictionary, exp_id: int = -1) -> float:
	if ch.has("chance"):
		return float(ch["chance"])
	if ch.has("vs_defense"):
		var d := defense()
		return clampf(d / (d + float(ch["vs_defense"])), 0.05, 0.95)
	if ch.has("vs_war"):
		var e = expedition_by_id(exp_id)
		var pw := party_power(e) * 3.0 if e != null else 3.0
		return clampf(pw / (pw + float(ch["vs_war"])), 0.05, 0.95)
	return 1.0


## Пояснення для гравця: що зараз тягне лад угору чи вниз (за годину).
func lad_explain() -> Array:
	var out: Array = []   # [текст, добре?]
	for sg in lyho_signs():
		out.append([sg, false])
	var sick := people.filter(func(p): return is_sick(p))
	if not sick.is_empty():
		out.append(["хворіють: %s" % ", ".join(sick.map(func(p): return p["name"])), false])
	if starving:
		out.append(["голод: нема ні харчу, ні сировини (−%d/год)" % int(HUNGER_LAD_H), false])
	elif eating_raw:
		out.append(["харчу нема, їдять сировину сухом'ятку (−%d/год). Перевір кухню" % int(RAW_EAT_LAD_H), false])
	if not kitchen_has_raw() and workers_of_type("kukhnia").size() > 0:
		out.append(["кухні нема з чого варити %s: бракує %s" % [RECIPES[kitchen_recipe]["name"].to_lower(), kitchen_missing()], false])
	elif workers_of_type("kukhnia").is_empty():
		out.append(["на кухні нікого: харч ніхто не варить", false])
	if unpaid:
		out.append(["наймитам нема чим платити (−1 за кожен талер боргу)", false])
	if not starving and not eating_raw:
		var t := lad_target()
		if lad < t - 0.5:
			out.append(["усі ситі: лад повертається до %d (+%.1f/год)" % [int(t), LAD_RECOVERY_H], true])
		elif lad > t + 0.5:
			out.append(["після свята лад поволі спадає до %d" % int(t), true])
		else:
			out.append(["лад стоїть на звичному рівні %d" % int(t), true])
	if diet != "" and int(RECIPES[diet]["lad"]) > 0:
		out.append(["%s на кухні: +%d до звичного рівня" % [RECIPES[diet]["name"].to_lower(), int(RECIPES[diet]["lad"])], true])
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
	var e = expedition_by_id(exp_id)
	if e != null:
		e["waiting"] = false
	changed.emit()
	if summary != "":
		text += "\n\n[color=#6b4a2a]" + summary + "[/color]"
	return text


func apply_effects(eff: Dictionary, exp_id: int = -1) -> String:
	var parts: Array[String] = []
	if eff.has("talers"):
		var v := int(eff["talers"])
		talers = maxi(0, talers + v)
		parts.append("%+d тал." % v)
	if eff.has("chervintsi"):
		var v := int(eff["chervintsi"])
		chervintsi += v
		parts.append("%+d червінців" % v)
	if eff.has("vplyv"):
		var v := int(eff["vplyv"])
		vplyv = maxi(0, vplyv + v)
		parts.append("вплив %+d" % v)
	if eff.has("lyho"):
		add_lyho(float(eff["lyho"]))   # приховано: у тексті наслідків не показуємо
	if eff.has("lad"):
		var v := float(eff["lad"])
		lad = clampf(lad + v, 0.0, 100.0)
		parts.append("лад %+d" % int(v))
		_note_lad(_current_event_title, v)
	for r in eff.get("res", {}):
		var v := float(eff["res"][r])
		res[r] = clampf(res[r] + v, 0.0, float(storage()))
		parts.append("%s %+d" % [RES[r]["name"], int(v)])
	for r in eff.get("res_pct", {}):
		var lost := floorf(res[r] * float(eff["res_pct"][r]))
		res[r] -= lost
		if lost > 0:
			parts.append("%s −%d" % [RES[r]["name"], int(lost)])
	if eff.has("person"):
		if free_housing() > 0:
			var p := _add_person(make_person(eff["person"].get("kind", "kozak")))
			var e0 = expedition_by_id(exp_id)
			if e0 != null:
				p["away"] = true
				e0["people"].append(p["id"])
			parts.append("на хуторі новий %s: %s (%s)" % [kind_name(p["kind"]), p["name"], trait_names(p)])
		else:
			parts.append("[хата повна, людина не залишилась]")
	var e = expedition_by_id(exp_id)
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
	return GOALS[goal_index] if goal_index < GOALS.size() else null


func goal_progress(g: Dictionary) -> Array:
	match g["type"]:
		"build":
			return [mini(max_level(g["building"]), int(g["level"])), int(g["level"])]
		"assign":
			return [mini(workers_of_type(g["building"]).size(), int(g["count"])), int(g["count"])]
		"collect":
			return [mini(int(stats["collected"].get(g["res"], 0)), int(g["amount"])), int(g["amount"])]
		"earn":
			return [mini(int(stats["earned"]), int(g["amount"])), int(g["amount"])]
		"people":
			return [mini(people.size(), int(g["count"])), int(g["count"])]
		"vplyv":
			return [mini(vplyv, int(g["amount"])), int(g["amount"])]
		"have":
			return [mini(int(res[g["res"]]), int(g["amount"])), int(g["amount"])]
		"expedition":
			return [mini(int(stats["expeditions"].get(g["kind"], 0)), int(g["count"])), int(g["count"])]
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
	talers += int(rw.get("talers", 0))
	chervintsi += int(rw.get("chervintsi", 0))
	vplyv += int(rw.get("vplyv", 0))
	goal_index += 1
	log_msg("Завдання виконано: %s." % g["title"])
	sfx.emit("coin")
	changed.emit()


# ================= Великі справи =================

func deed_progress(d: Dictionary) -> Array:
	if d["type"] == "built_count":
		var n := 0
		for t in BUILD:
			if max_level(t) >= int(d["level"]):
				n += 1
		return [mini(n, int(d["count"])), int(d["count"])]
	return goal_progress(d)


func deed_done(d: Dictionary) -> bool:
	var pr := deed_progress(d)
	return pr[0] >= pr[1]


func claim_deed(id: String) -> void:
	for d in DEEDS:
		if d["id"] == id and deed_done(d) and not deeds_claimed.has(id):
			deeds_claimed[id] = true
			var rw: Dictionary = d.get("reward", {})
			talers += int(rw.get("talers", 0))
			chervintsi += int(rw.get("chervintsi", 0))
			vplyv += int(rw.get("vplyv", 0))
			log_msg("Велику справу звершено: %s!" % d["title"])
			popups.append({"type": "result", "title": "Велику справу звершено", "text": "[b]%s[/b]\n\n%s" % [d["title"], d["desc"]]})
			popup_ready.emit()
			changed.emit()


func deeds_ready() -> int:
	var n := 0
	for d in DEEDS:
		if deed_done(d) and not deeds_claimed.has(d["id"]):
			n += 1
	return n
