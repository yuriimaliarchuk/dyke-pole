extends "res://scripts/game_vybory.gd"
## Ярмарок, найм, внески до Січі.

# ================= Ярмарок і Січ =================

func sell_price(r: String) -> float:
	return float(RES[r]["sell"])


func buy_price(r: String) -> int:
	return maxi(1, int(round(float(RES[r]["buy"]) * buy_mult())))


func sell(r: String, qty: int) -> void:
	var n := mini(qty, int(res[r]))
	if n <= 0:
		return
	var got := int(round(n * sell_price(r)))
	res[r] -= n
	talers += got
	stats["earned"] = int(stats["earned"]) + got
	log_msg("Продано: %s ×%d за %d тал." % [RES[r]["name"], n, got])
	sfx.emit("coin")
	changed.emit()


func buy(r: String, qty: int) -> void:
	var n := 0
	while n < qty and talers >= buy_price(r) and res[r] < storage():
		talers -= buy_price(r)
		res[r] += 1
		n += 1
	if n > 0:
		log_msg("Куплено: %s ×%d." % [RES[r]["name"], n])
	sfx.emit("coin")
	changed.emit()


func _refresh_market() -> void:
	var c: Array = []
	for i in 3:
		c.append(make_person("naimyt"))
	market["candidates"] = c
	market["refresh_at"] = clock + MARKET_REFRESH_H * 3600.0


func reroll_market() -> void:
	if chervintsi < REROLL_COST:
		return
	chervintsi -= REROLL_COST
	_refresh_market()
	changed.emit()


func hire(i: int) -> void:
	var c: Array = market["candidates"]
	if i >= c.size() or talers < HIRE_COST or free_housing() <= 0:
		return
	talers -= HIRE_COST
	var p := _add_person(c[i])
	c.remove_at(i)
	log_msg("На хутір прийшов %s." % p["name"])
	sfx.emit("coin")
	changed.emit()


func call_kozak() -> void:
	if talers < KOZAK_COST or free_housing() <= 0 or rank_index() < 1:
		return
	talers -= KOZAK_COST
	var p := _add_person(make_person("kozak"))
	log_msg("Із Січі прийшов козак %s." % p["name"])
	changed.emit()


func donate(what: String) -> void:
	var amount: int = DONATE[what][0]
	var gain: int = DONATE[what][1]
	if what == "talers":
		if talers < amount:
			return
		talers -= amount
	else:
		if res[what] < amount:
			return
		res[what] -= amount
	gain = int(round(gain * donate_mult()))
	vplyv += gain
	log_msg("Внесок до Коша: вплив +%d." % gain)
	changed.emit()


func rank_name() -> String:
	return RANKS[rank_index()]["name"]


func next_rank() -> Variant:
	var i := rank_index() + 1
	return RANKS[i] if i < RANKS.size() else null
