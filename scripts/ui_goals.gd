extends "res://scripts/ui_rada.gd"
## Вкладка «Завдання» і плашка поточного завдання.

## Плашка внизу ліворуч: на хуторі — поточне завдання (або «Забрати нагороду»), на мапі — звання.
func _refresh_chip() -> void:
	chip.visible = tab == "khutir" or tab == "map"
	if not chip.visible:
		return
	var t := ""
	if tab == "map":
		var nr = G.yarmarok.next_rank()
		t = "%s · вплив %d%s   ·  ?" % [G.yarmarok.rank_name(), G.vplyv, (" / %d" % int(nr["vplyv"])) if nr != null else ""]
	else:
		var g = G.podii.current_goal()
		if g == null:
			t = "Усі завдання виконано"
		elif G.podii.goal_done():
			t = "✓ %s — забрати нагороду" % g["title"]
		else:
			var pr := G.podii.goal_progress(g)
			t = "Завдання: %s · %d/%d" % [g["title"], pr[0], pr[1]]
	chip.text = t
	chip.add_theme_color_override("font_color", C_GOLD if tab == "khutir" and G.podii.current_goal() != null and G.podii.goal_done() else C_TEXT)
	var w := minf(chip.get_theme_font("font").get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 44.0, 560.0)
	chip.size = Vector2(w, 46)
	chip.position = Vector2(16, TOP_H + AREA_H - 62)


func _on_chip() -> void:
	if tab == "map":
		_show_map_legend()
	elif G.podii.current_goal() != null and G.podii.goal_done():
		G.podii.claim_goal()
	else:
		_set_tab("goals")


# ================= Завдання =================

func _goal_card(box: VBoxContainer, compact: bool) -> void:
	var g = G.podii.current_goal()
	if g == null:
		box.add_child(_title("Усі завдання виконано", 28))
		box.add_child(_label("Далі хутір і товариство — у твоїх руках.", 22, C_MUTED))
		return
	box.add_child(_label("ЗАВДАННЯ", 18, C_MUTED, false))
	box.add_child(_title(g["title"], 28))
	var q := _label("«%s»  — старий Сірко" % g["sirko"], 21, Color("#d9c189"))
	q.add_theme_font_override("font", serif)
	box.add_child(q)
	var rw: Dictionary = g.get("reward", {})
	var parts: Array[String] = []
	if rw.has("talers"): parts.append("%d тал." % int(rw["talers"]))
	if rw.has("chervintsi"): parts.append("%d червінців" % int(rw["chervintsi"]))
	if rw.has("vplyv"): parts.append("вплив +%d" % int(rw["vplyv"]))
	box.add_child(_live(_label("", 22), func():
		var pr := G.podii.goal_progress(g)
		return "Виконано %d / %d    ·    нагорода: %s" % [pr[0], pr[1], ", ".join(parts)]))
	box.add_child(_live(_button("Забрати нагороду", func(): G.podii.claim_goal()), Callable(), func(): return not G.podii.goal_done()))
	if compact:
		box.add_child(_live(_label("", 19, C_MUTED), func():
			if not G.liudy.any_on_shift():
				return "Торкнись будівлі, щоб керувати нею."
			return "Нова зміна через %s: на додаткових місцях зміниться настрій." % G.fmt_time(G.chas.shift_end - G.clock)))


## Усі точки, де витрачаються червінці (цифри беруться з гри, щоб не розійтися з балансом).
func _chervintsi_uses() -> String:
	var k: Array = G.khutir.KHAR_COSTS
	var lines: Array[String] = [
		"• пришвидшити будову — по червінцю за кожні %d хвилин;" % int(G.khutir.SKIP_MIN_PER_CHERVINETS),
		"• наповнити ставок, поле чи пасіку одразу — по %d за годину роботи;" % int(G.khutir.FILL_CHERV_PER_H),
		"• покликати характерника, щоб переробив землю, — уперше %d, далі %d, %d і дорожче;" % [int(k[0]), int(k[1]), int(k[2])],
		"• покликати на ярмарку інших охочих до роботи — %d;" % G.yarmarok.REROLL_COST,
		"• прийняти ворожку з-за Дніпра — %d, та вона не до кожного йде." % int(G.PLACES["vorozhka"]["cost"]),
	]
	return "\n".join(lines)


func _goals_sheet() -> void:
	sheet_box.add_child(_title("Завдання", 36))
	_goal_card(sheet_box, false)
	sheet_box.add_child(HSeparator.new())
	sheet_box.add_child(_title("Великі справи", 30))
	for d in G.DEEDS:
		var did: String = d["id"]
		var dd: Dictionary = d
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _style(Color("#3a2e21"), C_LINE, 10, 18, 14))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		card.add_child(v)
		v.add_child(_title(d["title"], 24, C_TEXT))
		v.add_child(_label(d["desc"], 20, C_MUTED))
		var rw: Dictionary = d.get("reward", {})
		var rp: Array[String] = []
		if rw.has("talers"): rp.append("%d тал." % int(rw["talers"]))
		if rw.has("chervintsi"): rp.append("%d червінців" % int(rw["chervintsi"]))
		if rw.has("vplyv"): rp.append("вплив +%d" % int(rw["vplyv"]))
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 14)
		bar.add_theme_stylebox_override("background", _style(Color("#1e1710"), C_LINE, 6, 0, 0))
		bar.add_theme_stylebox_override("fill", _style(Color("#a8843e"), Color.TRANSPARENT, 6, 0, 0))
		v.add_child(_live(bar, Callable()))
		v.add_child(_live(_label("", 20), func():
			var pr := G.podii.deed_progress(dd)
			bar.max_value = pr[1]
			bar.value = pr[0]
			if G.podii.deeds_claimed.has(did):
				return "Звершено"
			return "%d / %d   ·   нагорода: %s" % [pr[0], pr[1], ", ".join(rp)]))
		if not G.podii.deeds_claimed.has(did):
			v.add_child(_live(_button("Забрати нагороду", func(): G.podii.claim_deed(did)), Callable(), func(): return not G.podii.deed_done(dd)))
		sheet_box.add_child(card)
	sheet_box.add_child(HSeparator.new())
	sheet_box.add_child(_title("Виконано", 26))
	for i in G.podii.goal_index:
		sheet_box.add_child(_label("•  " + G.GOALS[i]["title"], 22, C_MUTED))
	if G.podii.goal_index == 0:
		sheet_box.add_child(_label("Поки нічого.", 22, C_MUTED))
	sheet_box.add_child(HSeparator.new())
	sheet_box.add_child(_title("На що йдуть червінці", 28))
	sheet_box.add_child(_live(_label("", 22), func(): return "Зараз у скрині: %d червінців" % G.chervintsi))
	sheet_box.add_child(_label(_chervintsi_uses(), 20))
	sheet_box.add_child(_label("Нові червінці дають завдання Сірка, великі справи й деякі події.", 19, C_MUTED))
	sheet_box.add_child(HSeparator.new())
	var mus := _button("Музика: " + ("грає" if Snd.music_on else "вимкнена"), func():
		Snd.set_music(not Snd.music_on)
		_refresh())
	var snd := _button("Звуки: " + ("увімкнені" if Snd.sfx_on else "вимкнені"), func():
		Snd.set_sfx(not Snd.sfx_on)
		_refresh())
	mus.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	snd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet_box.add_child(_row([mus, snd]))
	if DEBUG_UI: sheet_box.add_child(_label("Для тестів: кнопка «Тест» угорі праворуч відкриває меню — швидкість часу, гроші, червінці, ресурси, люди, події й бої.", 19, C_MUTED))
	sheet_box.add_child(_button("Почати гру спочатку", func():
		show_dialog("Почати спочатку?", "Увесь поступ хутора буде втрачено.", [
			{"text": "Так, спочатку", "cb": func():
				G.reset_save()
				view.selected = ""
				view.placing = ""
				tab = "khutir"
				_refresh()},
			{"text": "Ні", "cb": func(): pass}], true)))
