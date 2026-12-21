extends "res://scripts/ui_map.gd"
## Хутір: панель будівлі, клітинка землі, будівництво й розміщення, комора, камера.

## Нижній аркуш: вищий, коли вибрано будівлю чи розміщуємо нову; камера показує вибране над аркушем.


func _layout_panel() -> void:
	if tab == "map":
		_layout_map_panel()
		return
	build_fab.position = Vector2(VIEW_W - 224, TOP_H + AREA_H - 84)
	build_fab.visible = view.placing == "" and view.selected == "" and view.sel_cell.x < 0 and tab == "khutir"
	view.fill_size = Vector2(VIEW_W, AREA_H)
	view.clip_size = Vector2(VIEW_W - (POP_W + 24.0 if panel.visible else 0.0), AREA_H)
	var visible_h := AREA_H
	var focus := view.selected if view.selected != "" else ("ghost:%s" % str(view.ghost) if view.placing != "" else ("cell:%s" % str(view.sel_cell) if view.sel_cell.x >= 0 else ""))
	if focus != _last_focus:
		_last_focus = focus
		if view.selected != "":
			view.center_on(view.rect_of(view.selected).get_center(), visible_h)
		elif view.placing != "" and view.ghost.x >= 0:
			view.center_on((Vector2(view.ghost) + Vector2(G.size_of(view.placing)) / 2.0) * G.CELL, visible_h)
		elif view.sel_cell.x >= 0:
			view.center_on((Vector2(view.sel_cell) + Vector2(0.5, 0.5)) * G.CELL, visible_h)


func _start_camera() -> void:
	view.clip_size = Vector2(VIEW_W, AREA_H)
	view.fill_size = Vector2(VIEW_W, AREA_H)
	var hata := G.first_of("hata")
	var pt: Vector2 = view.rect_of(hata).get_center() if hata != "" else view.land_size() / 2.0
	view.center_on(pt, AREA_H, false)


const STORAGE_HINT := {"wood": "лісопилка → будівництво", "fish": "ставок → кухня, заготівля, ярмарок",
	"grain": "поле → кухня, заготівля", "honey": "пасіка → страви, гуляння, шляхи", "wool": "кошара → шляхи, ярмарок",
	"powder": "кузня → походи, варта", "salt": "чумаки → тараня", "kharch": "кухня → їжа хутора", "pryp": "заготівля → валки й походи"}


## Повний перелік запасів. light — для світлого діалогу (темне чорнило замість світлого тексту).
func _storage_text(light := false) -> String:
	var cap := G.storage()
	var txt := "#3d2b19" if light else _hex(C_TEXT)
	var mut := "#7a6448" if light else _hex(C_MUTED)
	var lines: Array[String] = ["[b]Усе в коморі[/b] — місця на %d кожного добра" % cap]
	for r in ["wood", "fish", "grain", "honey", "wool", "powder", "salt", "kharch", "pryp"]:
		var v: float = G.res[r]
		var col := "#a8321f" if v >= cap - 0.5 else ("#9a6a12" if v >= cap * 0.8 else txt)
		lines.append("[color=%s][b]%s[/b] %d[/color][color=%s] / %d · %s[/color]" % [col, G.RES[r]["name"], int(v), mut, cap, STORAGE_HINT.get(r, "")])
	return "\n".join(lines)


func _show_storage() -> void:
	show_dialog("Комора", _storage_text(true), [{"text": "Добре", "cb": func(): pass}], true)


# ================= Панель будівлі =================

func _building_panel(id: String) -> void:
	var b: Dictionary = G.B(id)
	var bd: Dictionary = G.buildings[id]
	var ty := G.T(id)
	var head := _title(b["name"] + ("" if bd["level"] == 0 else "  · рівень %d" % bd["level"]), 30)
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.custom_minimum_size = Vector2(0, 0)
	var close := _button("×", func():
		view.selected = ""
		_refresh())
	close.custom_minimum_size = Vector2(60, 50)
	panel_box.add_child(_row([head, close]))
	panel_box.add_child(_label(b["desc"], 20, C_MUTED))

	if bd["build_until"] > 0.0:
		panel_box.add_child(_live(_label("", 24, C_GOLD), func(): return "Будується: ще %s" % G.fmt_time(G.buildings[id]["build_until"] - G.clock)))
		panel_box.add_child(_live(_button("", func(): G.skip_build(id)),
			func(): return "Пришвидшити · %d червінців" % G.skip_cost(id) if G.buildings[id]["build_until"] > 0.0 else "Готово",
			func(): return G.buildings[id]["build_until"] <= 0.0 or G.chervintsi < G.skip_cost(id)))
		return

	if bd["level"] == 0:
		_build_button(id, "Відбудувати" if ty == "stavok" else "Збудувати")
		return

	if b.has("produces"):
		var rname: String = G.RES[b["produces"]]["name"].to_lower()
		panel_box.add_child(_live(_rich(""), func():
			return "Виробляє [b]%.1f %s/год[/b]   ·   готово %d з %d" % [G.building_rate(id), rname, int(G.buildings[id]["ready"]), int(G.ready_cap(id))]))
		var pr: String = b["produces"]
		panel_box.add_child(_live(_rich("", 20), func(): return _stock_line([pr])))
		panel_box.add_child(_live(_button("Зібрати", func(): view.collect_fx(id, G.collect(id))),
			func(): return "Зібрати", func(): return G.buildings[id]["ready"] < 1.0))
		panel_box.add_child(_live(_button("", func(): G.fill_now(id)),
			func():
				var c := G.fill_cost(id)
				if c <= 0:
					return "Наповнити одразу"
				return "Наповнити одразу (+%d) · %d червінців" % [int(G.ready_cap(id) - G.buildings[id]["ready"]), c],
			func(): return G.fill_reason(id) != ""))
	if ty == "hata":
		panel_box.add_child(_label("Ця хата: %d місць. Усього на хуторі: %d людей з %d" % [int(b["housing"][bd["level"] - 1]), G.people.size(), G.housing()], 22))
	if ty == "komora":
		panel_box.add_child(_label("Ця комора: +%d місця для кожного добра. Усього: %d" % [int(b["storage"][bd["level"] - 1]), G.storage()], 22))
		panel_box.add_child(_live(_rich("", 21), _storage_text))
	if ty == "varta":
		panel_box.add_child(_live(_label("", 22), func(): return "Оборона хутора: %d (варта + порох до 10)" % int(G.defense())))

	if ty == "lisopylka":
		panel_box.add_child(_live(_label("", 20), func():
			var cl: Array = G.buildings[id]["cell"]
			var n := G.forest_around(Vector2i(int(cl[0]), int(cl[1])), G.size_of(ty))
			return "Ліс поруч: %d клітинок, швидкість ×%.2f (повна від %d). Корчування поруч зменшить швидкість." % [n, G.forest_mult(id), G.FOREST_FULL]))
	if ty == "kukhnia":
		panel_box.add_child(_live(_rich("", 20), func():
			var f := G.kitchen_flow()
			var parts: Array[String] = []
			for r in f[1]:
				parts.append("%.1f %s" % [f[1][r], G.RES[r]["name"].to_lower()])
			var eat := G.home_count() * G.FOOD_PER_PERSON_H
			var txt := ""
			if G.workers_of_type("kukhnia").is_empty():
				txt = "[color=%s]На кухні нікого: хутір їсть сировину сухом'ятку, лад падає.[/color]" % _hex(C_BAD)
			elif not G.kitchen_has_raw():
				txt = "[color=%s]Нема з чого варити «%s»: бракує %s. Обери іншу страву або збери сировину.[/color]" % [_hex(C_BAD), G.RECIPES[G.kitchen_recipe]["name"], G.kitchen_missing()]
			else:
				txt = "[color=%s]Годує всіх: %d їдців, %.1f харчу/год[/color], бере %s/год" % [_hex(C_GOOD), G.home_count(), eat, " + ".join(parts)]
			var rec: Dictionary = G.RECIPES[G.kitchen_recipe]
			if G.diet != "" and (float(rec["work"]) > 0.0 or int(rec["lad"]) > 0):
				txt += "\n[b]Раціон діє:[/b] %s" % rec["desc"].substr(rec["desc"].find(".") + 2)
			return txt))
		panel_box.add_child(_live(_rich("", 20), func(): return _stock_line(["fish", "grain", "honey", "kharch"])))
		panel_box.add_child(_label("Що варимо:", 20, C_MUTED))
		var rh := HFlowContainer.new()
		rh.add_theme_constant_override("h_separation", 8)
		rh.add_theme_constant_override("v_separation", 8)
		for rk in G.RECIPES:
			var rid: String = rk
			var locked: bool = G.recipe_locked(rk)
			var label: String = G.RECIPES[rk]["name"]
			if locked:
				label += " · " + G.recipe_reason(rk)
			var rb := _button(label, func(): G.set_recipe(rid))
			rb.toggle_mode = true
			rb.button_pressed = G.kitchen_recipe == rk
			rb.disabled = locked
			rb.tooltip_text = G.RECIPES[rk]["desc"]
			rh.add_child(rb)
		panel_box.add_child(rh)
		panel_box.add_child(_label("%s: %s" % [G.RECIPES[G.kitchen_recipe]["name"], G.RECIPES[G.kitchen_recipe]["desc"]], 19, C_MUTED))
	if ty == "zahotivlia" and bd["level"] > 0:
		panel_box.add_child(_live(_rich("", 20), func(): return _stock_line(["fish", "grain", "salt", "pryp"])))
		panel_box.add_child(_live(_rich("", 20), func():
			var r := G.type_rate("zahotivlia")
			var st := "не сушить" if G.zahot_mode == "off" else "сушить [b]%.1f/год[/b]" % r
			var salt_txt := "\nСіль: %d. Тараня із сіллю дає вдвічі більше припасів (чверть солі на рибину)." % int(G.res["salt"]) if G.res["salt"] >= 1.0 else "\nЗ сіллю тараня дає вдвічі більше припасів. Сіль везуть чумаки."
			return "Припасів: [b]%d[/b] · %s. Бере лише з комори.%s" % [int(G.res["pryp"]), st, salt_txt]))
		var zh := HFlowContainer.new()
		zh.add_theme_constant_override("h_separation", 8)
		zh.add_theme_constant_override("v_separation", 8)
		for mk in G.ZAHOT_MODES:
			var mid: String = mk
			var zb := _button(G.ZAHOT_MODES[mk], func(): G.set_zahot_mode(mid))
			zb.toggle_mode = true
			zb.button_pressed = G.zahot_mode == mk
			zb.add_theme_font_size_override("font_size", 19)
			zh.add_child(zb)
		panel_box.add_child(zh)
	if b.get("seasonal", false):
		var sm := G.season_mult(id)
		var stxt := "Сезон: ×%.1f" % sm if G.yield_known() else "Сезон: врожай ще невідомий"
		panel_box.add_child(_label(stxt, 20, C_GOOD if sm > 1.0 and G.yield_known() else (C_BAD if sm < 1.0 and G.yield_known() else C_MUTED)))
	if G.slots(id) > 0:
		var ws: Array = G.workers(id)
		for slot in ["base", "extra"]:
			var cap := G.base_slots(id) if slot == "base" else G.extra_slots(id)
			if cap <= 0:
				continue
			var in_slot: Array = G.workers_in(id, slot)
			var hdr := "Основні місця %d з %d · постійні, без настрою й утоми" % [in_slot.size(), cap] if slot == "base" else "Додаткові місця %d з %d · повинність змінами, звідси йдуть у похід" % [in_slot.size(), cap]
			panel_box.add_child(_label(hdr, 20, C_MUTED))
			panel_box.add_child(_worker_flow(id, in_slot, slot == "extra" or G.extra_slots(id) == 0))
			if slot == "extra":
				panel_box.add_child(_button("Розставити на зміну (найкращі зараз)", func(): G.auto_shift(id)))
		var notes: Array[String] = []
		for p in ws:
			if not G.on_shift(p):
				continue
			var bits: Array[String] = []
			if p["mood"] != "normal":
				bits.append(G.mood_name(p).to_lower())
			if G.fatigue_mult(p, id) < 1.0:
				bits.append("утома ×%.1f" % G.fatigue_mult(p, id))
			if not bits.is_empty():
				notes.append("%s: %s" % [p["name"].get_slice(" ", 0), ", ".join(bits)])
		if not notes.is_empty():
			panel_box.add_child(_label("; ".join(notes), 19, C_MUTED))

	if bd["level"] < 3:
		_build_button(id, "Покращити до %d" % (bd["level"] + 1))


func _worker_flow(id: String, ws: Array, with_add: bool) -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	for p in ws:
		var pid: int = int(p["id"])
		var chip := _button("%s · ×%.1f  ×" % [p["name"].get_slice(" ", 0), G.work_mult(p, id)], func(): G.assign(pid, ""))
		if G.on_shift(p):
			chip.tooltip_text = "%s, змін поспіль: %d. Натисни, щоб зняти з роботи" % [G.mood_name(p), G.streak_for(p, id)]
		else:
			chip.tooltip_text = "Постійний працівник. Натисни, щоб зняти з роботи"
		flow.add_child(chip)
	if with_add and G.workers(id).size() < G.slots(id):
		flow.add_child(_button("+ Поставити людину", func(): _pick_worker(id)))
	return flow


func _build_button(id: String, verb: String) -> void:
	var cost := G.build_cost(id)
	var t := G.fmt_time(G.build_time(id))
	panel_box.add_child(_live(_button("", func(): G.start_build(id)),
		func(): return "%s · %d тал.%s · %s" % [verb, cost, (" · %d дерева" % G.build_wood(id)) if G.build_wood(id) > 0 else "", t],
		func(): return G.build_block_reason(id) != ""))
	panel_box.add_child(_live(_label("", 20, C_BAD), func(): return G.build_block_reason(id)))
	panel_box.add_child(_live(_rich("", 19), func(): return "У тебе: [b]%d[/b] тал., [b]%d[/b] дерева" % [G.talers, int(G.res["wood"])]))


func _pick_worker(id: String) -> void:
	var choices: Array = []
	for p in G.people:
		if p["away"] or p["job"] == id or p["kind"] == "vorozhka":
			continue
		var pid: int = int(p["id"])
		var m := G.work_mult(p, id)
		var where: String = "без роботи" if p["job"] == "" else "зараз: " + G.B(p["job"])["name"].to_lower()
		var parts: Array[String] = []
		var to_base := G.slot_for(p, id) == "base"
		parts.append("на основне" if to_base else "на додаткове")
		if G.trait_mult(p, id) != 1.0:
			parts.append("риси ×%.2f" % G.trait_mult(p, id))
		if not to_base:
			parts.append("%s ×%.2f" % [G.mood_name(p).to_lower(), G.mood_mult(p)])
			if G.fatigue_mult(p, id) < 1.0:
				parts.append("утома ×%.1f" % G.fatigue_mult(p, id))
		if G.family_mult(p) < 1.0:
			parts.append("%s ×%.1f" % ["жалоба" if G.grieving(p) else "чекає своїх", G.family_mult(p)])
		choices.append({"text": "%s · разом ×%.1f\n%s · %s" % [p["name"], m, ", ".join(parts), where], "cb": func(): G.assign(pid, id)})
	choices.append({"text": "Скасувати", "cb": func(): pass})
	show_dialog("Хто піде: %s" % G.B(id)["name"].to_lower(),
		"На основному місці важать лише риси. На додатковому ще й настрій зміни та утома: хто кілька змін поспіль на одній роботі, той утомлюється.", choices, true)


# ================= Будівництво нових будівель =================

func _open_build_menu() -> void:
	var choices: Array = []
	for t in G.BUILD:
		var tt: String = t
		var reason := G.new_build_reason(t)
		var bd: Dictionary = G.BUILD[t]
		var where := ""
		match bd.get("terrain", ""):
			"near_water": where = " · біля води"
			"near_forest": where = " · біля лісу"
			"plough": where = " · на ріллі"
		var wtxt := (" · %d дерева" % G.new_wood(t)) if G.new_wood(t) > 0 else ""
		var txt := "%s · %d тал.%s · є %d з %d%s" % [bd["name"], int(bd["cost"][0]), wtxt, G.type_count(t), G.type_limit(t), where]
		if reason != "":
			txt += "\n" + reason
		choices.append({"text": txt, "disabled": reason != "", "cb": func(): _start_placing(tt)})
	show_dialog("Що будуємо?", "Обери будівлю, а тоді місце на землі.\nУ тебе: [b]%d[/b] тал., [b]%d[/b] дерева." % [G.talers, int(G.res["wood"])], choices, true)


func _start_placing(t: String) -> void:
	view.selected = ""
	view.sel_cell = Vector2i(-1, -1)
	view.placing = t
	view.ghost = _suggest_cell(t)
	_refresh()


## Перша вільна клітинка, найближча до центру видимої частини.
func _suggest_cell(t: String) -> Vector2i:
	var center := (Vector2(view.clip_size.x, AREA_H) / 2.0 - view.position) / view.zoom
	var cc := view.cell_at(center)
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	for y in G.GRID.y:
		for x in G.GRID.x:
			var c := Vector2i(x, y)
			if G.place_reason(t, c) == "":
				var d := Vector2(c - cc).length()
				if d < best_d:
					best_d = d
					best = c
	return best if best.x >= 0 else cc


## Панель порожньої клітинки: що тут за земля і що з нею можна зробити.
func _cell_panel(c: Vector2i) -> void:
	var ter := G.terrain_at(c)
	var head := _title("Земля: %s" % G.TERRAIN_NAMES.get(ter, "?"), 30)
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var close := _button("×", func():
		view.sel_cell = Vector2i(-1, -1)
		view.queue_redraw()
		_refresh())
	close.custom_minimum_size = Vector2(60, 50)
	panel_box.add_child(_row([head, close]))
	var hint := {".": "Тут можна ставити будь-що, крім поля.", "p": "На ріллі ставлять лише поле.",
		"w": "Біля води ставлять ставок. На воді будувати не можна.", "t": "У лісі будувати не можна."}
	panel_box.add_child(_label(hint.get(ter, ""), 20, C_MUTED))
	var cl = G.clearing_at(c)
	if cl != null:
		panel_box.add_child(_live(_label("", 22, C_GOLD), func():
			var x = G.clearing_at(c)
			return "Корчують: ще %s" % G.fmt_time(float(x["until"]) - G.clock) if x != null else "Розкорчували"))
		return
	if G.occupied_by(c) != "":
		return
	# Своїми силами
	if ter == "t":
		panel_box.add_child(_live(_button("Корчувати своїми силами · %d тал. · доба" % G.CLEAR_COST, func(): G.start_clearing(c); _refresh()),
			Callable(), func(): return G.clear_reason(c) != ""))
		panel_box.add_child(_live(_label("", 19, C_BAD), func(): return G.clear_reason(c)))
	# Характерник
	var kz := _label("Характерник", 26, Color("#d9c189"))
	kz.add_theme_font_override("font", serif)
	panel_box.add_child(kz)
	panel_box.add_child(_label("Приходить уночі й до ранку робить із землею, що попросиш. Як — не питай.", 19, C_MUTED))
	for to in G.TERRAFORM.get(ter, []):
		var tt: String = to
		panel_box.add_child(_live(_button("", func():
			if G.terraform(c, tt):
				view.queue_redraw()
				_refresh()),
			func(): return "%s · %d червінців" % [G.TERRAFORM_VERB[tt], G.khar_cost()],
			func(): return G.chervintsi < G.khar_cost() or G.terraform_reason(c, tt) != ""))
	panel_box.add_child(_live(_label("", 18, C_MUTED), func():
		return "Кожен наступний раз дорожчий: зараз %d, далі %d червінців." % [G.khar_cost(), _next_khar()]))


func _next_khar() -> int:
	G.khar_used += 1
	var v := G.khar_cost()
	G.khar_used -= 1
	return v


func _placement_panel() -> void:
	var t := view.placing
	var bd: Dictionary = G.BUILD[t]
	panel_box.add_child(_title("Де поставити: %s" % bd["name"], 28))
	panel_box.add_child(_label("Тягни землю, щоб роздивитися, і тапни, куди поставити. Зелене — можна, червоне — ні.", 20, C_MUTED))
	panel_box.add_child(_live(_label("", 21, C_BAD), func(): return G.place_reason(t, view.ghost) if view.ghost.x >= 0 else "Обери місце"))
	if bd.get("terrain", "") == "near_forest":
		panel_box.add_child(_live(_label("", 20, C_MUTED), func():
			if view.ghost.x < 0:
				return ""
			var n := G.forest_around(view.ghost, G.size_of(t))
			return "Лісу поруч: %d клітинок → швидкість ×%.2f" % [n, 0.0 if n == 0 else 0.4 + 0.6 * minf(1.0, float(n) / G.FOREST_FULL)]))
	var ok_btn := _live(_button("", func():
		var id := G.place_building(t, view.ghost)
		if id != "":
			view.placing = ""
			view.selected = id
			_refresh()),
		func(): return "Поставити тут · %d тал.%s · %s" % [int(bd["cost"][0]), (" · %d дерева" % G.new_wood(t)) if G.new_wood(t) > 0 else "", G.fmt_time(float(bd["time_min"][0]) * 60.0)],
		func(): return view.ghost.x < 0 or G.place_reason(t, view.ghost) != "" or G.new_build_reason(t) != "")
	panel_box.add_child(ok_btn)
	panel_box.add_child(_button("Скасувати", func():
		view.placing = ""
		_refresh()))
