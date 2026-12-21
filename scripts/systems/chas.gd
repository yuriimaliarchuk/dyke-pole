extends RefCounted
## Хід часу: симуляція (sim), щогодинне й щоденне, зміни, події під час гри.
## Спільний стан (гроші, ресурси, люди, будівлі, час) — у G; інші системи — через G.<система>.
## Свій стан система зберігає й відновлює сама: save_state() / load_state().

var WAGE_PER_DAY := 2.0           # платня наймита
var UNPAID_LAD_H := 1.0
var SHIFT_H := 4.0                # довжина зміни (повинності)
var EVENT_ONLINE_MIN := [20.0, 40.0]  # хвилини РЕАЛЬНОГО часу між подіями під час гри
var shift_end := 0.0
var event_timer := 0.0
var flags := {}                     # одноразові пояснення: raw_notice, kitchen_intro
var eating_raw := false          # для UI: люди їдять сировину, бо харчу нема
var starving := false            # для UI: нема ні харчу, ні сировини
var unpaid := false              # для UI: наймитам не заплатили
var _event_acc := 0.0
var _wage_acc := 0.0


## Події під час гри рахуються в РЕАЛЬНОМУ часі, тож прискорення не засипає подіями.
## Нова подія не з'являється, поки попередня ще чекає в черзі.

# ================= Стан системи: нова гра, сейв =================

func reset() -> void:
	flags = {}
	shift_end = G.clock + SHIFT_H * 3600.0
	event_timer = G.FIRST_EVENT_MIN * 60.0


func save_state() -> Dictionary:
	return {"shift_end": shift_end, "event_timer": event_timer, "flags": flags}


func load_state(d: Dictionary) -> void:
	shift_end = float(d["shift_end"]); event_timer = float(d["event_timer"]); flags = d["flags"]

func tick_events(real_sec: float) -> void:
	event_timer -= real_sec
	if event_timer > 0.0:
		return
	event_timer = randf_range(EVENT_ONLINE_MIN[0], EVENT_ONLINE_MIN[1]) * 60.0
	for p in G.popups:
		if p["type"] == "event":
			return
	var ev := G.podii.pick_event("khutir")
	if not ev.is_empty():
		G.popups.append({"type": "event", "event": ev["id"]})
		G.popup_ready.emit()


func advance(seconds: float) -> void:
	while seconds > 0.0:
		var step := minf(seconds, 60.0)
		sim(step)
		seconds -= step


func sim(sec: float) -> void:
	G.clock += sec
	var h := sec / 3600.0

	# Виробництво
	for b in G.buildings:
		var bd: Dictionary = G.buildings[b]
		if bd["level"] > 0 and G.khutir.B(b).has("produces"):
			var rate := G.khutir.building_rate(b)
			bd["ready"] = minf(bd["ready"] + rate * h, G.khutir.ready_cap(b))
		# Будівництво
		if bd["build_until"] > 0.0 and G.clock >= bd["build_until"]:
			bd["level"] = bd["build_to"]
			bd["build_until"] = 0.0
			G.liudy.normalize_slots(b)
			G.log_msg("Збудовано: %s (рівень %d)." % [G.khutir.B(b)["name"], bd["level"]])
			G.sfx.emit("built")
			if G.khutir.T(b) == "kukhnia" and not flags.get("kitchen_intro", false):
				flags["kitchen_intro"] = true
				G.popups.append({"type": "result", "title": "Кухня ожила",
					"text": "Тепер хутір їстиме гаряче.\n\n• Постав на кухню кухаря — без нього піч холодна.\n• Кухар бере сировину з комори (рибу, а згодом зерно й мед) і варить харч для всіх, скільки б людей не було.\n• Що варити, вирішуєш ти. Юшка просто ситна, а хліб, куліш і медові страви ще й дають бонус до роботи й ладу.\n• Страва, для якої нема звідки брати сировину, недоступна: хліб — поки нема поля, коржі — поки нема пасіки.\n• Якщо харчу нема, люди їдять сире просто з комори, і лад падає."})
				G.popup_ready.emit()
			G.changed.emit()

	# Кухня й заготівля
	G.kukhnia.run_kitchen(h)
	G.kukhnia.run_zahotivlia(h)

	# Їжа: спершу харч; якщо нема — сировина сухом'ятку (лад повільно падає); якщо й її нема — голод
	var need_total := G.liudy.home_count() * G.FOOD_PER_PERSON_H * h
	var need := need_total
	var got := minf(G.res["kharch"], need)
	G.res["kharch"] -= got
	need -= got
	var raw := 0.0
	if need > 0.000001:
		raw = G.kukhnia.take_raw(need)
		need -= raw
	eating_raw = raw > 0.000001
	starving = need > 0.000001
	G.kukhnia.diet = G.kukhnia.kitchen_recipe if (not eating_raw and not starving and G.kukhnia.kitchen_ok()) else ""
	if eating_raw and not flags.get("raw_notice", false):
		flags["raw_notice"] = true
		G.popups.append({"type": "result", "title": "Харч скінчився",
			"text": "Готового харчу більше нема, тож люди їдять сиру рибу й зерно просто з комори. Тому добро в коморі тане, а лад потроху падає.\n\nЩоб годувати всіх як слід, потрібна кухня з кухарем." + ("" if G.khutir.max_level("kukhnia") >= 1 else " Відбудуй її — вона стоїть руїною біля хати.")})
		G.popup_ready.emit()
	if need_total > 0.0:
		if need > 0.000001:
			G.lad -= G.HUNGER_LAD_H * h * (need / need_total) * (0.5 if G.liudy.has_healer() else 1.0)
		if raw > 0.000001:
			G.lad -= G.RAW_EAT_LAD_H * h * (raw / need_total)
		if need <= 0.000001 and raw <= 0.000001:
			G.lad = move_toward(G.lad, G.liudy.lad_target(), G.LAD_RECOVERY_H * h)
	# Платня наймитам
	var wage := G.liudy.naimyt_count() * WAGE_PER_DAY / 24.0 * h
	if wage > 0.0:
		_wage_acc += wage
		if _wage_acc >= 1.0:
			var pay := int(_wage_acc)
			if G.talers >= pay:
				G.talers -= pay
				unpaid = false
			else:
				G.lad -= UNPAID_LAD_H * pay
				unpaid = true
			_wage_acc -= pay
	G.lad = clampf(G.lad, 0.0, 100.0)

	# Походи
	for e in G.pokhody.expeditions:
		if e["waiting"]:
			e["end"] += sec
			continue
		if e["kind"] == "war" and not e.get("battle_done", true) and G.clock >= float(e["battle_at"]):
			e["battle_done"] = true
			e["waiting"] = true
			G.popups.append({"type": "battle", "exp": e["id"], "enemy": e["enemy"]})
			G.popup_ready.emit()
			continue
		if not e["event_done"] and G.clock >= e["event_at"]:
			e["event_done"] = true
			var ev := G.podii.pick_event(e["kind"])
			if not ev.is_empty():
				e["waiting"] = true
				G.popups.append({"type": "event", "event": ev["id"], "exp": e["id"]})
				G.popup_ready.emit()
	for e in G.pokhody.expeditions:
		if e["waiting"]:
			continue
		for i in e.get("customs", []).size():
			var c: Dictionary = e["customs"][i]
			if not c["done"] and G.clock >= float(c["at"]):
				c["done"] = true
				e["waiting"] = true
				G.popups.append({"type": "customs", "exp": e["id"], "idx": i})
				G.popup_ready.emit()
				break
	for e in G.pokhody.expeditions.duplicate():
		if not e["waiting"] and G.clock >= e["end"]:
			G.pokhody.finish_expedition(e)

	G.khutir.tick_clearing()
	G.rada.tick_politics(h)

	# Сезон
	while G.clock >= G.sezony.season_end:
		G.sezony.season_end += G.sezony.SEASON_H * 3600.0
		G.sezony.new_season()

	# Зміна
	while G.clock >= shift_end:
		shift_end += SHIFT_H * 3600.0
		G.liudy.new_shift()


	# Щогодинні речі
	_event_acc += h
	while _event_acc >= 1.0:
		_event_acc -= 1.0
		_hourly()


func _hourly() -> void:
	if G.lad < 20.0 and randf() < 0.05:
		var leaver = _pick_leaver()
		if leaver != null:
			var sp = G.liudy.spouse_of(leaver)
			if sp != null and sp["kind"] != "hero" and not sp["away"]:
				G.log_msg("[color=#e88b6c]%s і %s покинули хутір разом: лад зовсім поганий.[/color]" % [leaver["name"], sp["name"]])
				G.people.erase(sp)
			else:
				G.log_msg("[color=#e88b6c]%s покинув хутір: лад зовсім поганий.[/color]" % leaver["name"])
				G.liudy.person_gone(leaver, false)
			G.people.erase(leaver)
			G.changed.emit()
	if G.clock >= G.yarmarok.market["refresh_at"]:
		G.yarmarok.refresh_market()
		G.changed.emit()


func _pick_leaver() -> Variant:
	for p in G.people:
		if p["kind"] == "naimyt" and not p["away"]:
			return p
	for p in G.people:
		if p["kind"] == "kozak" and not p["away"]:
			return p
	return null
