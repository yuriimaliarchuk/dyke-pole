extends RefCounted
## Ярмарок, найм, внески до Січі.
## Спільний стан (гроші, ресурси, люди, будівлі, час) — у G; інші системи — через G.<система>.
## Свій стан система зберігає й відновлює сама: save_state() / load_state().

var HIRE_COST := 20
var KOZAK_COST := 60
var MARKET_REFRESH_H := 6.0
var REROLL_COST := 2               # покликати на ярмарку інших охочих       # наповнити будівлю одразу: червінці за годину виробництва
var DONATE := {"talers": [50, 5], "powder": [5, 4], "honey": [5, 3]}   # [кількість, вплив]
var market: Dictionary = {}      # {candidates: [], refresh_at}

# ================= Стан системи: нова гра, сейв =================

func reset() -> void:
	market = {"candidates": [], "refresh_at": 0.0}


func save_state() -> Dictionary:
	return {"market": market}


func load_state(d: Dictionary) -> void:
	market = d["market"]

# ================= Ярмарок і Січ =================


func sell_price(r: String) -> float:
	return float(G.RES[r]["sell"])


func buy_price(r: String) -> int:
	return maxi(1, int(round(float(G.RES[r]["buy"]) * G.rada.buy_mult())))


func sell(r: String, qty: int) -> void:
	var n := mini(qty, int(G.res[r]))
	if n <= 0:
		return
	var got := int(round(n * sell_price(r)))
	G.res[r] -= n
	G.talers += got
	G.stats["earned"] = int(G.stats["earned"]) + got
	G.log_msg("Продано: %s ×%d за %d тал." % [G.RES[r]["name"], n, got])
	G.sfx.emit("coin")
	G.changed.emit()


func buy(r: String, qty: int) -> void:
	var n := 0
	while n < qty and G.talers >= buy_price(r) and G.res[r] < G.khutir.storage():
		G.talers -= buy_price(r)
		G.res[r] += 1
		n += 1
	if n > 0:
		G.log_msg("Куплено: %s ×%d." % [G.RES[r]["name"], n])
	G.sfx.emit("coin")
	G.changed.emit()


func refresh_market() -> void:
	var c: Array = []
	for i in 3:
		c.append(G.liudy.make_person("naimyt"))
	market["candidates"] = c
	market["refresh_at"] = G.clock + MARKET_REFRESH_H * 3600.0
	G.sporiad.refresh_offers()


func reroll_market() -> void:
	if G.chervintsi < REROLL_COST:
		return
	G.chervintsi -= REROLL_COST
	refresh_market()
	G.changed.emit()


func hire(i: int) -> void:
	var c: Array = market["candidates"]
	if i >= c.size() or G.talers < HIRE_COST or G.liudy.free_housing() <= 0:
		return
	G.talers -= HIRE_COST
	var p := G.liudy.add_person(c[i])
	c.remove_at(i)
	G.log_msg("На хутір прийшов %s." % p["name"])
	G.sfx.emit("coin")
	G.changed.emit()


func call_kozak() -> void:
	if G.talers < KOZAK_COST or G.liudy.free_housing() <= 0 or G.rank_index() < 1:
		return
	G.talers -= KOZAK_COST
	var p := G.liudy.add_person(G.liudy.make_person("kozak"))
	G.log_msg("Із Січі прийшов козак %s." % p["name"])
	G.changed.emit()


func donate(what: String) -> void:
	var amount: int = DONATE[what][0]
	var gain: int = DONATE[what][1]
	if what == "talers":
		if G.talers < amount:
			return
		G.talers -= amount
	else:
		if G.res[what] < amount:
			return
		G.res[what] -= amount
	gain = int(round(gain * G.rada.donate_mult()))
	G.vplyv += gain
	G.log_msg("Внесок до Коша: вплив +%d." % gain)
	G.changed.emit()


func rank_name() -> String:
	return G.RANKS[G.rank_index()]["name"]


func next_rank() -> Variant:
	var i := G.rank_index() + 1
	return G.RANKS[i] if i < G.RANKS.size() else null
