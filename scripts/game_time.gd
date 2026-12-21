extends "res://scripts/game_events.gd"
## Час: хід симуляції (_sim), щогодинне й щоденне, події під час гри.

## Події під час гри рахуються в РЕАЛЬНОМУ часі, тож прискорення не засипає подіями.
## Нова подія не з'являється, поки попередня ще чекає в черзі.
func tick_events(real_sec: float) -> void:
	event_timer -= real_sec
	if event_timer > 0.0:
		return
	event_timer = randf_range(EVENT_ONLINE_MIN[0], EVENT_ONLINE_MIN[1]) * 60.0
	for p in popups:
		if p["type"] == "event":
			return
	var ev := pick_event("khutir")
	if not ev.is_empty():
		popups.append({"type": "event", "event": ev["id"]})
		popup_ready.emit()


func advance(seconds: float) -> void:
	while seconds > 0.0:
		var step := minf(seconds, 60.0)
		_sim(step)
		seconds -= step


func _sim(sec: float) -> void:
	clock += sec
	var h := sec / 3600.0

	# Виробництво
	for b in buildings:
		var bd: Dictionary = buildings[b]
		if bd["level"] > 0 and B(b).has("produces"):
			var rate := building_rate(b)
			bd["ready"] = minf(bd["ready"] + rate * h, ready_cap(b))
		# Будівництво
		if bd["build_until"] > 0.0 and clock >= bd["build_until"]:
			bd["level"] = bd["build_to"]
			bd["build_until"] = 0.0
			_normalize_slots(b)
			log_msg("Збудовано: %s (рівень %d)." % [B(b)["name"], bd["level"]])
			sfx.emit("built")
			if T(b) == "kukhnia" and not flags.get("kitchen_intro", false):
				flags["kitchen_intro"] = true
				popups.append({"type": "result", "title": "Кухня ожила",
					"text": "Тепер хутір їстиме гаряче.\n\n• Постав на кухню кухаря — без нього піч холодна.\n• Кухар бере сировину з комори (рибу, а згодом зерно й мед) і варить харч для всіх, скільки б людей не було.\n• Що варити, вирішуєш ти. Юшка просто ситна, а хліб, куліш і медові страви ще й дають бонус до роботи й ладу.\n• Страва, для якої нема звідки брати сировину, недоступна: хліб — поки нема поля, коржі — поки нема пасіки.\n• Якщо харчу нема, люди їдять сире просто з комори, і лад падає."})
				popup_ready.emit()
			changed.emit()

	# Кухня й заготівля
	_run_kitchen(h)
	_run_zahotivlia(h)

	# Їжа: спершу харч; якщо нема — сировина сухом'ятку (лад повільно падає); якщо й її нема — голод
	var need_total := home_count() * FOOD_PER_PERSON_H * h
	var need := need_total
	var got := minf(res["kharch"], need)
	res["kharch"] -= got
	need -= got
	var raw := 0.0
	if need > 0.000001:
		raw = _take_raw(need)
		need -= raw
	eating_raw = raw > 0.000001
	starving = need > 0.000001
	diet = kitchen_recipe if (not eating_raw and not starving and kitchen_ok()) else ""
	if eating_raw and not flags.get("raw_notice", false):
		flags["raw_notice"] = true
		popups.append({"type": "result", "title": "Харч скінчився",
			"text": "Готового харчу більше нема, тож люди їдять сиру рибу й зерно просто з комори. Тому добро в коморі тане, а лад потроху падає.\n\nЩоб годувати всіх як слід, потрібна кухня з кухарем." + ("" if max_level("kukhnia") >= 1 else " Відбудуй її — вона стоїть руїною біля хати.")})
		popup_ready.emit()
	if need_total > 0.0:
		if need > 0.000001:
			lad -= HUNGER_LAD_H * h * (need / need_total) * (0.5 if has_healer() else 1.0)
		if raw > 0.000001:
			lad -= RAW_EAT_LAD_H * h * (raw / need_total)
		if need <= 0.000001 and raw <= 0.000001:
			lad = move_toward(lad, lad_target(), LAD_RECOVERY_H * h)
	# Платня наймитам
	var wage := naimyt_count() * WAGE_PER_DAY / 24.0 * h
	if wage > 0.0:
		_wage_acc += wage
		if _wage_acc >= 1.0:
			var pay := int(_wage_acc)
			if talers >= pay:
				talers -= pay
				unpaid = false
			else:
				lad -= UNPAID_LAD_H * pay
				unpaid = true
			_wage_acc -= pay
	lad = clampf(lad, 0.0, 100.0)

	# Походи
	for e in expeditions:
		if e["waiting"]:
			e["end"] += sec
			continue
		if e["kind"] == "war" and not e.get("battle_done", true) and clock >= float(e["battle_at"]):
			e["battle_done"] = true
			e["waiting"] = true
			popups.append({"type": "battle", "exp": e["id"], "enemy": e["enemy"]})
			popup_ready.emit()
			continue
		if not e["event_done"] and clock >= e["event_at"]:
			e["event_done"] = true
			var ev := pick_event(e["kind"])
			if not ev.is_empty():
				e["waiting"] = true
				popups.append({"type": "event", "event": ev["id"], "exp": e["id"]})
				popup_ready.emit()
	for e in expeditions:
		if e["waiting"]:
			continue
		for i in e.get("customs", []).size():
			var c: Dictionary = e["customs"][i]
			if not c["done"] and clock >= float(c["at"]):
				c["done"] = true
				e["waiting"] = true
				popups.append({"type": "customs", "exp": e["id"], "idx": i})
				popup_ready.emit()
				break
	for e in expeditions.duplicate():
		if not e["waiting"] and clock >= e["end"]:
			_finish_expedition(e)

	_tick_clearing()
	_tick_politics(h)

	# Сезон
	while clock >= season_end:
		season_end += SEASON_H * 3600.0
		_new_season()

	# Зміна
	while clock >= shift_end:
		shift_end += SHIFT_H * 3600.0
		_new_shift()


	# Щогодинні речі
	_event_acc += h
	while _event_acc >= 1.0:
		_event_acc -= 1.0
		_hourly()


func _hourly() -> void:
	if lad < 20.0 and randf() < 0.05:
		var leaver = _pick_leaver()
		if leaver != null:
			var sp = spouse_of(leaver)
			if sp != null and sp["kind"] != "hero" and not sp["away"]:
				log_msg("[color=#e88b6c]%s і %s покинули хутір разом: лад зовсім поганий.[/color]" % [leaver["name"], sp["name"]])
				people.erase(sp)
			else:
				log_msg("[color=#e88b6c]%s покинув хутір: лад зовсім поганий.[/color]" % leaver["name"])
				_person_gone(leaver, false)
			people.erase(leaver)
			changed.emit()
	if clock >= market["refresh_at"]:
		_refresh_market()
		changed.emit()


func _pick_leaver() -> Variant:
	for p in people:
		if p["kind"] == "naimyt" and not p["away"]:
			return p
	for p in people:
		if p["kind"] == "kozak" and not p["away"]:
			return p
	return null


func skip_build(b: String) -> void:
	var bd: Dictionary = buildings[b]
	if bd["build_until"] <= 0.0:
		return
	var c := skip_cost(b)
	if chervintsi < c:
		return
	chervintsi -= c
	bd["build_until"] = clock
	_sim(0.001)
	changed.emit()
