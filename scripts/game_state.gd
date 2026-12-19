extends Node
## Глобальний стан гри (autoload "GS").
## Уся логіка й числа балансу тут, UI лише читає стан і викликає методи.

signal changed
signal log_added(text: String)

# --- Баланс (тюнінг тут) ---
const START_GOLD := 250
const START_COSSACKS := 20
const START_MORALE := 70
const START_CARGO := {"fish": 30, "salt": 6, "powder": 8, "fur": 0, "silk": 0}
const SPEED_PX_PER_DAY := 45.0
const WINTER_SPEED_MULT := 0.6
const CARGO_PER_COSSACK := 4
const RECRUIT_PRICE := 15
const BUY_SPREAD := 1.1
const SELL_SPREAD := 0.9
const PRICE_RECOVERY := 0.04      # швидкість повернення ціни до норми щодня
const PRODUCES_MULT := 0.6
const DEMANDS_MULT := 1.6
const WINTER_FUR_MULT := 1.4
const TRADE_MIN_REP := -30
const RADA_SLAVA := 100
const RADA_COST := 200
const ROAD_EVENT_CHANCE := 0.06   # шанс події за день у дорозі
const TOWN_EVENT_CHANCE := 0.4    # шанс події при прибутті в місто
const NEWS_CHANCE := 0.035        # шанс новини щодня

# Функції товарів
const FISH_PER_COSSACKS := 5      # 1 риба на стільки козаків на день
const SALT_PRESERVES := 5         # 1 сіль зберігає стільки риби
const SPOIL_RATE := 0.15          # частка несоленої риби, що псується за день у дорозі
const FUR_CLOTHES := 2            # 1 хутро одягає стільки козаків
const FREEZE_RATE := 0.02         # шанс смерті роздягненого козака за зимовий день у дорозі
const POWDER_MIN_MULT := 0.6      # сила без пороху
const POWDER_MAX_MULT := 1.4      # сила з порохом на кожного
const SILK_RADA_BONUS := 0.03     # дарунок шовку старшині: + до шансу на раді

const TACTICS := {
	"storm":     {"name": "Штурм",               "chance_mult": 1.0,  "chance_add": 0.0,  "loot": 1.0,  "loss": 1.0,  "rep": 1.0, "slava": 1.0, "powder": 1.0},
	"night":     {"name": "Нічний напад",        "chance_mult": 1.15, "chance_add": 0.03, "loot": 0.6,  "loss": 0.6,  "rep": 0.8, "slava": 0.7, "powder": 0.5},
	"outskirts": {"name": "Пограбувати околиці", "chance_mult": 1.4,  "chance_add": 0.2,  "loot": 0.25, "loss": 0.35, "rep": 0.5, "slava": 0.3, "powder": 0.2},
}

const MONTHS := ["січня", "лютого", "березня", "квітня", "травня", "червня",
	"липня", "серпня", "вересня", "жовтня", "листопада", "грудня"]
const MONTH_DAYS := [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
const SEASON_NAMES := {"spring": "весна", "summer": "літо", "autumn": "осінь", "winter": "зима"}
const START_YEAR := 1620

# --- Дані ---
var towns: Dictionary = {}
var goods: Dictionary = {}
var factions: Dictionary = {}
var events: Array = []
var news_pool: Array = []

# --- Стан ---
var gold := 0
var cossacks := 0
var morale := 0
var slava := 0
var day := 0
var current_town := "sich"
var cargo: Dictionary = {}
var rep: Dictionary = {}
var prices: Dictionary = {}
var town_alert: Dictionary = {}
var recruits := 0
var events_seen: Dictionary = {}
var rada_cooldown_until := 0
var rada_support := 0.0
var hungry_days := 0
var active_news: Array = []       # [{text, mods, days_left}]
var trip: Dictionary = {}          # підсумки поточної подорожі
var game_over := false
var victory := false


func _ready() -> void:
	randomize()
	towns = _load_json("res://data/towns.json")
	goods = _load_json("res://data/goods.json")
	factions = _load_json("res://data/factions.json")
	events = _load_json("res://data/events.json")
	news_pool = _load_json("res://data/news.json")
	new_game()


func _load_json(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Не вдалося відкрити " + path)
		return {}
	return JSON.parse_string(f.get_as_text())


func new_game() -> void:
	gold = START_GOLD
	cossacks = START_COSSACKS
	morale = START_MORALE
	slava = 0
	day = 0
	current_town = "sich"
	cargo = {}
	for g in goods:
		cargo[g] = int(START_CARGO.get(g, 0))
	rep = {"sich": 20, "rp": 0, "crimea": -20, "ottoman": -20}
	active_news = []
	prices = {}
	town_alert = {}
	for t in towns:
		prices[t] = {}
		for g in goods:
			prices[t][g] = target_price(t, g) * randf_range(0.9, 1.1)
		town_alert[t] = 0.0
	recruits = 12
	events_seen = {}
	rada_cooldown_until = 0
	rada_support = 0.0
	hungry_days = 0
	reset_trip()
	game_over = false
	victory = false
	changed.emit()


func log_msg(text: String) -> void:
	log_added.emit("[color=#9a8660]%s[/color]  %s" % [short_date(), text])


# ---------- Час ----------

func date_parts() -> Array:
	var y := START_YEAR
	var m := 3  # старт: 1 квітня
	var d := day
	while d >= MONTH_DAYS[m]:
		d -= MONTH_DAYS[m]
		m += 1
		if m >= 12:
			m = 0
			y += 1
	return [d + 1, m, y]


func date_text() -> String:
	var p := date_parts()
	return "%d %s %d р." % [p[0], MONTHS[p[1]], p[2]]


func short_date() -> String:
	var p := date_parts()
	return "%02d.%02d" % [p[0], p[1] + 1]


func season() -> String:
	var m: int = date_parts()[1]
	if m in [11, 0, 1]:
		return "winter"
	if m in [2, 3, 4]:
		return "spring"
	if m in [5, 6, 7]:
		return "summer"
	return "autumn"


func season_name() -> String:
	return SEASON_NAMES[season()]


# ---------- Запаси ватаги ----------

func food_per_day() -> int:
	return int(ceil(float(cossacks) / FISH_PER_COSSACKS))


func food_days() -> int:
	if food_per_day() == 0:
		return 999
	return int(cargo["fish"] / food_per_day())


func unsalted_fish() -> int:
	return maxi(0, cargo["fish"] - cargo["salt"] * SALT_PRESERVES)


func unclothed() -> int:
	return maxi(0, cossacks - cargo["fur"] * FUR_CLOTHES)


func armed() -> int:
	return mini(cargo["powder"], cossacks)


func powder_mult() -> float:
	var ratio := float(armed()) / maxf(1.0, cossacks)
	return lerpf(POWDER_MIN_MULT, POWDER_MAX_MULT, ratio)


func reset_trip() -> void:
	trip = {"eaten": 0, "spoiled": 0, "frozen": 0, "hungry": 0}


## Один день. on_road: у дорозі псується риба й мерзнуть люди.
func pass_day(on_road := false) -> void:
	if game_over:
		return
	day += 1

	# Їжа
	var need := food_per_day()
	if cargo["fish"] >= need:
		cargo["fish"] -= need
		trip["eaten"] += need
		hungry_days = 0
	else:
		trip["eaten"] += cargo["fish"]
		cargo["fish"] = 0
		hungry_days += 1
		trip["hungry"] += 1
		morale -= 8
		if hungry_days == 1:
			log_msg("[color=#e07a60]Риба скінчилася: ватага голодує.[/color]")
		if hungry_days > 2 and randf() < 0.4:
			var leave := maxi(1, int(cossacks * 0.1))
			cossacks -= leave
			log_msg("[color=#e07a60]%d голодних козаків покинули ватагу.[/color]" % leave)

	if on_road:
		# Псування несоленої риби
		var raw := unsalted_fish()
		if raw > 0:
			var spoil := maxi(1, int(round(raw * SPOIL_RATE)))
			cargo["fish"] -= spoil
			trip["spoiled"] += spoil
		# Мороз
		if season() == "winter":
			var naked := unclothed()
			if naked > 0:
				var expected := naked * FREEZE_RATE
				var deaths := int(expected) + (1 if randf() < expected - int(expected) else 0)
				if deaths > 0:
					cossacks -= deaths
					trip["frozen"] += deaths
				morale -= 2

	if morale < 25 and randf() < 0.25:
		var gone := maxi(1, int(cossacks * 0.08))
		cossacks -= gone
		log_msg("[color=#e07a60]%d козаків пішли через низький дух.[/color]" % gone)
	morale = clampi(morale, 0, 100)

	# Світ: новини, ціни, тривога
	_tick_news()
	for t in prices:
		for g in prices[t]:
			prices[t][g] = lerpf(prices[t][g], target_price(t, g), PRICE_RECOVERY) * randf_range(0.99, 1.01)
	for t in town_alert:
		town_alert[t] = town_alert[t] * 0.985
	if day % 2 == 0 and recruits < recruit_cap():
		recruits += 1
	_check_death()
	changed.emit()


func pass_days(n: int) -> void:
	for i in n:
		pass_day()


func _check_death() -> void:
	if cossacks <= 0 and not game_over:
		cossacks = 0
		game_over = true
		log_msg("[color=#e07a60]Ватага загинула. Степ мовчить.[/color]")


# ---------- Вісті світу ----------

func _tick_news() -> void:
	for n in active_news:
		n["days_left"] -= 1
	active_news = active_news.filter(func(n): return n["days_left"] > 0)
	if randf() < NEWS_CHANCE:
		var fresh: Array = news_pool.filter(func(n):
			for a in active_news:
				if a["text"] == n["text"]:
					return false
			return true)
		if not fresh.is_empty():
			add_news(fresh[randi() % fresh.size()])


func add_news(n: Dictionary) -> void:
	active_news.append({"text": n["text"], "mods": n["mods"], "days_left": int(n["days"])})
	log_msg("[color=#e8c86a]Вісті: %s[/color]" % n["text"])


func _where_matches(where: String, t: String) -> bool:
	return where == "*" or where == t or where == "faction:" + faction_of(t)


func news_mult(t: String, g: String) -> float:
	var m := 1.0
	for n in active_news:
		for mod in n["mods"]:
			if mod["good"] == g and _where_matches(mod["where"], t):
				m *= float(mod["mult"])
	return m


# ---------- Подорожі ----------

func town_pos(t: String) -> Vector2:
	var p: Array = towns[t]["pos"]
	return Vector2(p[0], p[1])


func travel_days(from_t: String, to_t: String) -> int:
	var dist := town_pos(from_t).distance_to(town_pos(to_t))
	var speed := SPEED_PX_PER_DAY
	if season() == "winter":
		speed *= WINTER_SPEED_MULT
	return maxi(1, int(ceil(dist / speed)))


## Прогноз запасів на похід: список [текст, тривога?]
func trip_forecast(days: int, to_t: String) -> Array:
	var out: Array = []
	var need := days * food_per_day()
	var fish: int = cargo["fish"]
	# грубо оцінюємо псування
	var raw := unsalted_fish()
	var spoil := 0
	var r := float(raw)
	for i in days:
		spoil += int(round(r * SPOIL_RATE))
		r *= (1.0 - SPOIL_RATE)
	out.append(["Риба: %d, на дорогу треба ~%d" % [fish, need], fish - spoil < need])
	if raw > 0:
		out.append(["Без солі %d риби, зіпсується ~%d" % [raw, spoil], spoil > 0])
	if season() == "winter":
		out.append(["Кожухів на %d з %d козаків" % [mini(cossacks, cargo["fur"] * FUR_CLOTHES), cossacks], unclothed() > 0])
	if towns[to_t].has("raid"):
		out.append(["Порох: %d на %d козаків (сила ×%.1f)" % [cargo["powder"], cossacks, powder_mult()], armed() < cossacks / 2])
	return out


# ---------- Торгівля ----------

func target_price(t: String, g: String) -> float:
	var p: float = goods[g]["base"]
	if g in towns[t].get("produces", []):
		p *= PRODUCES_MULT
	if g in towns[t].get("demands", []):
		p *= DEMANDS_MULT
	if g == "fur" and season() == "winter":
		p *= WINTER_FUR_MULT
	return p * news_mult(t, g)


func buy_price(t: String, g: String) -> int:
	return maxi(1, int(round(prices[t][g] * BUY_SPREAD)))


func sell_price(t: String, g: String) -> int:
	return maxi(1, int(round(prices[t][g] * SELL_SPREAD)))


func capacity() -> int:
	return cossacks * CARGO_PER_COSSACK


func cargo_total() -> int:
	var s := 0
	for g in cargo:
		s += cargo[g]
	return s


func faction_of(t: String) -> String:
	return towns[t]["faction"]


func can_trade(t: String) -> bool:
	return rep[faction_of(t)] >= TRADE_MIN_REP


func buy(t: String, g: String, qty: int) -> void:
	var n := 0
	var spent := 0
	var impact: float = goods[g].get("impact", 0.02)
	for i in qty:
		var p := buy_price(t, g)
		if gold < p or cargo_total() >= capacity():
			break
		gold -= p
		spent += p
		cargo[g] += 1
		prices[t][g] *= (1.0 + impact)
		n += 1
	if n > 0:
		log_msg("Куплено: %s ×%d за %d тал." % [goods[g]["name"], n, spent])
	changed.emit()


func sell(t: String, g: String, qty: int) -> void:
	var n := 0
	var got := 0
	var impact: float = goods[g].get("impact", 0.02)
	for i in qty:
		if cargo[g] <= 0:
			break
		var p := sell_price(t, g)
		gold += p
		got += p
		cargo[g] -= 1
		prices[t][g] *= (1.0 - impact)
		n += 1
	if n > 0:
		log_msg("Продано: %s ×%d за %d тал." % [goods[g]["name"], n, got])
	changed.emit()


# ---------- Дарунки шовком ----------

func gift_gain(t: String) -> int:
	var f := faction_of(t)
	return maxi(2, 8 - int((rep[f] + 100) / 40))


func gift(t: String) -> void:
	if cargo["silk"] <= 0:
		return
	cargo["silk"] -= 1
	var f := faction_of(t)
	if f == "sich":
		rada_support = minf(0.3, rada_support + SILK_RADA_BONUS)
		rep["sich"] = mini(100, rep["sich"] + 2)
		log_msg("Шовк старшині: на раді за вас більше голосів.")
	else:
		var g := gift_gain(t)
		rep[f] = mini(100, rep[f] + g)
		log_msg("Дарунок у %s: %s +%d." % [towns[t]["name_acc"], factions[f]["name"], g])
	changed.emit()


# ---------- Січ: набір, відпочинок, рада ----------

func recruit_cap() -> int:
	return 20 + slava / 5


func recruit(n: int) -> void:
	var k := 0
	for i in n:
		if recruits <= 0 or gold < RECRUIT_PRICE:
			break
		gold -= RECRUIT_PRICE
		recruits -= 1
		cossacks += 1
		k += 1
	if k > 0:
		log_msg("До ватаги пристало %d козаків." % k)
	changed.emit()


func feast_cost() -> int:
	return cossacks * 3


func feast() -> void:
	var cost := feast_cost()
	if gold < cost:
		return
	gold -= cost
	pass_days(5)
	morale = mini(100, morale + 25)
	rep["sich"] = mini(100, rep["sich"] + 2)
	log_msg("Ватага гуляла п'ять днів. Дух піднявся.")
	changed.emit()


func rada_reason() -> String:
	if slava < RADA_SLAVA:
		return "Потрібно %d слави (зараз %d)" % [RADA_SLAVA, slava]
	if gold < RADA_COST:
		return "Потрібно %d талерів на частування" % RADA_COST
	if day < rada_cooldown_until:
		return "Товариство ще пам'ятає минулу раду (%d дн.)" % (rada_cooldown_until - day)
	return ""


func rada_chance() -> float:
	return clampf(0.3 + (slava - RADA_SLAVA) / 200.0 + rep["sich"] / 200.0 + rada_support, 0.1, 0.95)


func rada() -> String:
	gold -= RADA_COST
	if randf() < rada_chance():
		victory = true
		game_over = true
		log_msg("[color=#e8c86a]Вас обрано кошовим отаманом![/color]")
		changed.emit()
		return "Шапки летять угору! Товариство вигукує ваше ім'я, і старшина подає булаву. Ви кошовий отаман Війська Запорозького."
	slava = maxi(0, slava - 25)
	rep["sich"] -= 5
	rada_support = 0.0
	rada_cooldown_until = day + 60
	log_msg("Рада обрала іншого.")
	changed.emit()
	return "Товариство випило вашу горілку, але гукнуло інше ім'я. Слава похитнулася, а куплені голоси розійшлися."


# ---------- Набіги ----------

func raid_reason(t: String) -> String:
	if not towns[t].has("raid"):
		return "Це місто не можна атакувати"
	if towns[t]["raid"] == "sea" and season() == "winter":
		return "Взимку чайки не виходять у море"
	if cossacks < 10:
		return "Замало козаків (треба хоча б 10)"
	return ""


func raid_power() -> float:
	return cossacks * (0.5 + morale / 100.0) * powder_mult()


func raid_defense(t: String) -> float:
	return float(towns[t]["defense"]) * (1.0 + town_alert[t])


func raid_chance(t: String, tactic: String) -> float:
	var p := raid_power()
	var d := raid_defense(t)
	var tac: Dictionary = TACTICS[tactic]
	return clampf(p / (p + d) * tac["chance_mult"] + tac["chance_add"], 0.05, 0.95)


func do_raid(t: String, tactic: String) -> String:
	var tac: Dictionary = TACTICS[tactic]
	var town: Dictionary = towns[t]
	var f := faction_of(t)
	var lines: Array[String] = []
	var success := randf() < raid_chance(t, tactic)
	var powder_used := int(ceil(armed() * float(tac["powder"])))
	cargo["powder"] -= powder_used
	if success:
		var loot := int(town["wealth"] * tac["loot"] * randf_range(0.7, 1.3))
		var losses := int(round(cossacks * randf_range(0.03, 0.12) * tac["loss"]))
		var freed := int(round(randi_range(1, 6) * tac["loot"]))
		var sl := int(round(town["slava"] * tac["slava"]))
		gold += loot
		cossacks += freed - losses
		slava += sl
		morale = mini(100, morale + 15)
		var goods_txt := ""
		var prod: Array = town.get("produces", [])
		if not prod.is_empty():
			var g: String = prod[randi() % prod.size()]
			var amount := mini(int(randf_range(4, 10) * tac["loot"] + 1), maxi(0, capacity() - cargo_total()))
			if amount > 0:
				cargo[g] += amount
				goods_txt = ", %s ×%d" % [goods[g]["name"], amount]
		rep[f] = maxi(-100, rep[f] - int(25 * tac["rep"]))
		rep["sich"] = mini(100, rep["sich"] + int(10 * tac["slava"]))
		rep["rp"] = maxi(-100, rep["rp"] - int(5 * tac["rep"]))
		town_alert[t] += 1.0 * tac["rep"]
		lines.append("[b][color=#3f7a2a]Успіх![/color][/b] %s: %s." % [tac["name"], town["name"]])
		lines.append("Здобич: %d талерів%s." % [loot, goods_txt])
		if freed > 0:
			lines.append("Визволені бранці пристали до ватаги: +%d." % freed)
		lines.append("Втрати: %d. Слава +%d. Порох витрачено: %d." % [losses, sl, powder_used])
		log_msg("[color=#9fd08a]Набіг на %s вдався: +%d тал.[/color]" % [town["name_acc"], loot])
		# Набіг б'є по торгівлі: товари міста дорожчають скрізь
		if tac["loot"] >= 0.6:
			for g in prod:
				add_news({"text": "Після набігу на %s %s дорожчає по всьому краю." % [town["name_acc"], goods[g]["name"].to_lower()],
					"days": 30, "mods": [{"where": "*", "good": g, "mult": 1.5}]})
	else:
		var losses := int(round(cossacks * randf_range(0.15, 0.35) * tac["loss"]))
		cossacks -= losses
		morale = maxi(0, morale - 20)
		rep[f] = maxi(-100, rep[f] - int(10 * tac["rep"]))
		town_alert[t] += 0.5 * tac["rep"]
		lines.append("[b][color=#a03020]Невдача.[/color][/b] Залога %s відбилася." % town["name_gen"])
		lines.append("Втрати: %d козаків. Дух ватаги впав. Порох витрачено: %d." % [losses, powder_used])
		log_msg("[color=#e07a60]Набіг на %s провалився: −%d козаків.[/color]" % [town["name_acc"], losses])
	lines.append("\n[color=#6b5a3a]Січ радіє, турки й татари лютують, а Варшава невдоволена.[/color]")
	pass_day()
	_check_death()
	changed.emit()
	return "\n".join(lines)


# ---------- Події ----------

func where_tags_for_town(t: String) -> Array:
	return ["town", t, "faction:" + faction_of(t)]


func pick_event(tags: Array) -> Dictionary:
	var pool: Array = []
	var total := 0.0
	for ev in events:
		if _event_ok(ev, tags):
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


func _event_ok(ev: Dictionary, tags: Array) -> bool:
	var matched := false
	for w in ev.get("where", ["road"]):
		if w in tags:
			matched = true
	if not matched:
		return false
	if ev.get("once", false) and events_seen.has(ev["id"]):
		return false
	if ev.has("season") and not (season() in ev["season"]):
		return false
	if slava < int(ev.get("min_slava", -9999)):
		return false
	for f in ev.get("min_rep", {}):
		if rep[f] < int(ev["min_rep"][f]):
			return false
	for f in ev.get("max_rep", {}):
		if rep[f] > int(ev["max_rep"][f]):
			return false
	for g in ev.get("min_cargo", {}):
		if cargo[g] < int(ev["min_cargo"][g]):
			return false
	return true


func choice_available(ch: Dictionary) -> bool:
	var req: Dictionary = ch.get("requires", {})
	if gold < int(req.get("gold", 0)):
		return false
	if cossacks < int(req.get("cossacks", 0)):
		return false
	for g in req.get("cargo", {}):
		if cargo[g] < int(req["cargo"][g]):
			return false
	return true


func choice_chance(ch: Dictionary) -> float:
	if ch.has("chance"):
		return float(ch["chance"])
	if ch.has("vs"):
		var p := raid_power()
		return clampf(p / (p + float(ch["vs"])), 0.05, 0.95)
	return 1.0


func resolve_choice(ev: Dictionary, ch: Dictionary) -> String:
	events_seen[ev["id"]] = true
	var text := ""
	var eff: Dictionary = {}
	if ch.has("chance") or ch.has("vs"):
		var out: Dictionary = ch["success"] if randf() < choice_chance(ch) else ch["fail"]
		text = out.get("text", "")
		eff = out.get("effects", {})
	else:
		text = ch.get("result", "")
		eff = ch.get("effects", {})
	var summary := apply_effects(eff)
	_check_death()
	changed.emit()
	if summary != "":
		text += "\n\n[color=#6b4a2a]" + summary + "[/color]"
	return text


func apply_effects(eff: Dictionary) -> String:
	var parts: Array[String] = []
	if eff.has("gold"):
		var v := int(eff["gold"])
		gold = maxi(0, gold + v)
		parts.append("%+d тал." % v)
	if eff.has("cossacks"):
		var v := int(eff["cossacks"])
		cossacks = maxi(0, cossacks + v)
		parts.append("%+d козаків" % v)
	if eff.has("morale"):
		var v := int(eff["morale"])
		morale = clampi(morale + v, 0, 100)
		parts.append("%+d духу" % v)
	if eff.has("slava"):
		var v := int(eff["slava"])
		slava = maxi(0, slava + v)
		parts.append("%+d слави" % v)
	for f in eff.get("rep", {}):
		var v := int(eff["rep"][f])
		rep[f] = clampi(rep[f] + v, -100, 100)
		parts.append("%s %+d" % [factions[f]["name"], v])
	for g in eff.get("cargo", {}):
		var v := int(eff["cargo"][g])
		if v > 0:
			v = mini(v, maxi(0, capacity() - cargo_total()))
		cargo[g] = maxi(0, cargo[g] + v)
		if v != 0:
			parts.append("%s %+d" % [goods[g]["name"], v])
	for g in eff.get("cargo_pct", {}):
		var l := int(cargo[g] * float(eff["cargo_pct"][g]))
		cargo[g] -= l
		if l > 0:
			parts.append("%s −%d" % [goods[g]["name"], l])
	if eff.has("cargo_loss"):
		var lost := 0
		for g in cargo:
			var l := int(cargo[g] * float(eff["cargo_loss"]))
			cargo[g] -= l
			lost += l
		if lost > 0:
			parts.append("втрачено %d од. вантажу" % lost)
	for t in eff.get("alert", {}):
		town_alert[t] = maxf(-0.5, town_alert[t] + float(eff["alert"][t]))
		parts.append("оборона %s послаблена" % towns[t]["name_gen"])
	if eff.has("rada"):
		rada_support = minf(0.3, rada_support + float(eff["rada"]))
		parts.append("підтримка на раді +%d%%" % int(float(eff["rada"]) * 100))
	if eff.has("days"):
		var d := int(eff["days"])
		for i in d:
			pass_day(true)
		parts.append("минуло днів: %d" % d)
	return ", ".join(parts)


# ---------- Репутація: текстові описи ----------

func rep_word(v: int) -> String:
	if v >= 60: return "шанують"
	if v >= 25: return "приязні"
	if v > -10: return "байдужі"
	if v > -30: return "насторожені"
	if v > -60: return "ворожі"
	return "ненавидять"
