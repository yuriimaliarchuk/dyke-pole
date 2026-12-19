extends Node
## Швидкий прогін логіки: усі події, набіги, подорож, рада. Запуск: відкрити test_runner.tscn і F6.

func _ready() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	await get_tree().process_frame
	print("intro: ", main.dlg_title.text)
	main._hide_dialog()
	GS.buy("sich", "fish", 20)
	print("buy fish -> gold=", GS.gold, " fish=", GS.cargo["fish"], " price now=", GS.buy_price("sich", "fish"))
	print("forecast sich->kafa: ", GS.trip_forecast(GS.travel_days("sich", "kafa"), "kafa"))
	var n := 0
	for ev in GS.events:
		for ch in ev["choices"]:
			GS.gold = 500; GS.cossacks = 30
			for g in GS.cargo: GS.cargo[g] = 5
			GS.resolve_choice(ev, ch)
			n += 1
	print("resolved choices: ", n)
	for nw in GS.news_pool:
		GS.add_news(nw)
	print("news active: ", GS.active_news.size(), " kafa silk mult=", GS.news_mult("kafa", "silk"))
	GS.active_news.clear()
	for t in ["ochakiv", "kafa", "akkerman", "perekop"]:
		GS.cossacks = 40; GS.cargo["powder"] = 20; GS.morale = 70
		print(t, " power=", int(GS.raid_power()), " storm=", snappedf(GS.raid_chance(t, "storm"), 0.01))
		GS.do_raid(t, "storm")
		print("  powder left=", GS.cargo["powder"])
	GS.cargo["silk"] = 3
	GS.gift("kafa"); GS.gift("sich")
	print("rep after gifts: ", GS.rep, " rada_support=", GS.rada_support)
	# подорож взимку без кожухів і солі
	GS.game_over = false
	GS.day = 250
	GS.cossacks = 30; GS.gold = 1000; GS.current_town = "sich"
	GS.cargo["fish"] = 60; GS.cargo["salt"] = 0; GS.cargo["fur"] = 0
	print("season: ", GS.season())
	main._start_travel("kyiv")
	Engine.time_scale = 10.0
	var tries := 0
	while main.traveling and tries < 3000:
		if main.dlg.visible:
			for b in main.dlg_buttons.get_children():
				if not b.disabled:
					b.pressed.emit(); break
		await get_tree().process_frame
		tries += 1
	print("arrived ", GS.current_town, " trip=", GS.trip, " cossacks=", GS.cossacks, " fish=", GS.cargo["fish"])
	await get_tree().process_frame
	GS.slava = 150; GS.gold = 500; GS.current_town = "sich"
	print("rada chance ", GS.rada_chance())
	print(GS.rada())
	get_tree().quit()
