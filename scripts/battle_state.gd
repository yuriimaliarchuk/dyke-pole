extends RefCounted
## Стан бою: баланс (з data/battle.json), змінні поля, ватага, стрій, запити, геометрія строю.
## Бій зібраний ланцюжком: battle_state → battle_field → battle_setup → battle_ai → battle_combat →
## battle_orders → battle (його й створюють: preload("res://scripts/battle.gd").new()).
## Див. docs/architecture.md.

## Бій ватагами в дусі Total War. Кожна людина з загону — отаман своєї ватаги (30–40 бійців).
## Ватага — щільний стрій у кілька рядів. У рукопашній стрій б'ється фронтом: гинуть передні,
## задні заступають їхні місця. Удар у фланг чи тил сильніший і ламає дух. Коли дух упав — ватага тікає.
## Рядові на полі гинуть; люди з хутора (отамани) після бою лише поранені.
## Без графіки: її малює battle_view.gd, а run_auto() рахує бій миттєво.

const FIELD := 900.0
const SP := 5.0               # відстань між бійцями у строю
const CONTACT := 6.0          # стрій ближче за це до ворожого — рукопашна
static var KR := 0.009             # темп рукопашної: убитих за секунду на бійця фронту на одиницю сили
static var RELOAD := 12.0          # секунд на перезарядку рушниці
static var VOLLEY_CD := 16.0
static var LOSS_MORALE := 55.0     # скільки духу забирає втрата всієї ватаги (ділиться на бійців)
static var FLANK_MULT := 2.0
static var REAR_MULT := 3.0

static var ENEMIES := {
	"zaloha": {"name": "Турецька залога", "desc": "Яничари з рушницями, на крилі — татарська кіннота. Б'ють здалеку, у рукопашній тримаються міцно.", "unit": "janissary", "per": 1.15, "squad": 40, "wing": true},
	"rozizd": {"name": "Татарський роз'їзд", "desc": "Кіннота з шаблями. Налітає з розгону й обходить з флангів.", "unit": "rider", "per": 0.85, "squad": 30},
	"chambul": {"name": "Ногайський чамбул", "desc": "Багато легких вершників. Поодинці слабкі, разом — хмара.", "unit": "nogai", "per": 1.3, "squad": 36},
}
static var UNIT := {
	"janissary": {"atk": 3.2, "def": 1.2, "speed": 12.0, "range": 120.0, "ammo": 4, "acc": 0.10, "morale": 65.0},
	"rider": {"atk": 3.4, "def": 0.8, "speed": 30.0, "range": 0.0, "ammo": 0, "acc": 0.0, "morale": 60.0},
	"nogai": {"atk": 2.5, "def": 0.5, "speed": 33.0, "range": 0.0, "ammo": 0, "acc": 0.0, "morale": 50.0},
}
const CAV_KINDS := ["rider", "nogai"]
## Типи наших ватаг (обираються на розстановці; деякі — лише коли є будівлі на хуторі).
## Сили типів (range, acc, ammo, reload, atk, def, speed, cav) — у data/battle.json; тут запасні значення.
static var UTYPES := {
	"kozaky": {"name": "Козаки", "short": "КОЗ", "desc": "Рушниця й шабля: 3 заряди, міцні в рукопашній.",
		"range": 115, "acc": 0.14, "ammo": 3, "reload": 1.0, "atk": 1.0, "def": 1.0, "speed": 7.5},
	"strilci": {"name": "Стрільці", "short": "СТР", "desc": "Довгі рушниці: 5 зарядів, влучніші й далі, стріляють шеренгами по черзі, але слабші в шаблях.",
		"range": 135, "acc": 0.19, "ammo": 5, "reload": 1.0, "atk": 0.8, "def": 0.9, "speed": 7.5, "rank_fire": true},
	"rubaky": {"name": "Рубаки", "short": "РУБ", "desc": "Без рушниць, зате найсильніші в рукопашній і швидші.",
		"range": 0, "acc": 0.0, "ammo": 0, "reload": 1.0, "atk": 1.3, "def": 1.15, "speed": 8.5},
	"kinnota": {"name": "Кіннота", "short": "КІН", "desc": "На конях: швидкі, страшний удар з розгону, добивають утікачів. Лише козаки й господар.",
		"range": 0, "acc": 0.0, "ammo": 0, "reload": 1.0, "atk": 1.1, "def": 0.9, "speed": 17.0, "cav": true},
}
const UTYPE_ORDER := ["kozaky", "strilci", "rubaky", "kinnota"]
static var CANNON_CREW := 12
static var CANNON_RANGE := 270.0
static var CANNON_RELOAD := 30.0
static var CANNON_SHOTS := 12
const OUR_FACE := Vector2(0.70710678, -0.70710678)
const LINE_DIR := Vector2(0.70710678, 0.70710678)
const DEPLOY_BASE := Vector2(300, 600)
static var RAIN_MISFIRE := 0.4
static var AMMO := 3              # зарядів на бійця (запасне; у бою — ammo типу з UTYPES)
static var RUN_MULT := 2.2        # біг піхоти — у стільки разів швидше за ходу
static var CAV_RUN_MULT := 1.8    # кіннота з розгону
static var FATIGUE_RATE := 0.45   # як швидко накопичується й спадає втома (1 — швидкий аркадний темп)
static var MORALE_RATE := 0.45    # як швидко дух падає під обстрілом і вертається
static var BULLET_SPEED := 420.0  # куля летить, а не влучає миттєво (одиниць поля за секунду)
static var BALL_SPEED := 240.0    # гарматне ядро
static var FIRE_ARC := 0.34       # cos кута поля зору стрільців (~70° в обидва боки від фронту)
static var SQUAD_SIZE := {"hero": 40, "kozak": 40, "naimyt": 30}


## Баланс бою з data/battle.json поверх запасних значень вище (викликає G під час запуску).
## Повертає назви, яких бій не знає (друкарські помилки) — їх ловить тест.
static func load_data(d: Variant) -> Array:
	var U = preload("res://scripts/data_util.gd")
	var f: Dictionary = U.flatten(d)
	var unknown: Array = []
	for k in f:
		match k:
			"KR": KR = U.like(KR, f[k])
			"RELOAD": RELOAD = U.like(RELOAD, f[k])
			"VOLLEY_CD": VOLLEY_CD = U.like(VOLLEY_CD, f[k])
			"LOSS_MORALE": LOSS_MORALE = U.like(LOSS_MORALE, f[k])
			"FLANK_MULT": FLANK_MULT = U.like(FLANK_MULT, f[k])
			"REAR_MULT": REAR_MULT = U.like(REAR_MULT, f[k])
			"ENEMIES": ENEMIES = U.like(ENEMIES, f[k])
			"UNIT": UNIT = U.like(UNIT, f[k])
			"UTYPES": UTYPES = U.like(UTYPES, f[k])
			"CANNON_CREW": CANNON_CREW = U.like(CANNON_CREW, f[k])
			"CANNON_RANGE": CANNON_RANGE = U.like(CANNON_RANGE, f[k])
			"CANNON_RELOAD": CANNON_RELOAD = U.like(CANNON_RELOAD, f[k])
			"CANNON_SHOTS": CANNON_SHOTS = U.like(CANNON_SHOTS, f[k])
			"RAIN_MISFIRE": RAIN_MISFIRE = U.like(RAIN_MISFIRE, f[k])
			"AMMO": AMMO = U.like(AMMO, f[k])
			"BULLET_SPEED": BULLET_SPEED = U.like(BULLET_SPEED, f[k])
			"RUN_MULT": RUN_MULT = U.like(RUN_MULT, f[k])
			"CAV_RUN_MULT": CAV_RUN_MULT = U.like(CAV_RUN_MULT, f[k])
			"FATIGUE_RATE": FATIGUE_RATE = U.like(FATIGUE_RATE, f[k])
			"MORALE_RATE": MORALE_RATE = U.like(MORALE_RATE, f[k])
			"BALL_SPEED": BALL_SPEED = U.like(BALL_SPEED, f[k])
			"FIRE_ARC": FIRE_ARC = U.like(FIRE_ARC, f[k])
			"SQUAD_SIZE": SQUAD_SIZE = U.like(SQUAD_SIZE, f[k])
			_: unknown.append(k)
	return unknown


var squads: Array = []
var shots: Array = []       # {a, b, t, d, big} — летять кулі й ядра (для малювання: d — час польоту, t — скільки лишилось)
var pending: Array = []     # влучання, що станеться, коли куля чи ядро долетить
var t := 0.0
var done := false
var won := false
var retreated := false
var tactic := ""           # тактики до бою прибрано; лишено для сумісності
var enemy := "zaloha"
var ambush_ok := false
var osavul := false
var auto_ours := false
var log: Array[String] = []
var melee_hits := 0
var shot_count := 0
var contacts: Array = []    # пари [a, b] у рукопашній (для малювання й звуку)
var _next := 0
var _cas := {}
var hills: Array = []       # {c, r, h} — пагорби поля
var forests: Array = []     # {c, r} — гаї: укриття від куль, ховають, гальмують
var ravine := {}            # {a, b, w, d} — балка: ховає, звідти засідка
var river := {}             # {a, b, w, fords: [точки]} — річка: брести повільно й незахищено, брід — нормально
var weather := "clear"      # "clear" або "rain" (порох мокне)
var deploying := false      # розстановка перед боєм
var unlocks := {}           # які типи ватаг доступні: strilci, kinnota, harmata
var cannon_hits := 0
var _ai_t := 0.0


func _squad(side: int, name: String, kind: String, center: Vector2, face: Vector2, n: int) -> Dictionary:
	var sq := {"id": _next, "side": side, "name": name, "kind": kind, "men": [], "center": center, "face": face.normalized(),
		"cols": maxi(4, int(ceil(n / 3.0))), "order": "idle", "target": -1, "dest": center, "dest_face": Vector2.ZERO,
		"speed": 14.0, "range": 115.0, "acc": 0.12, "atk": 3.0, "def": 1.0, "morale": 70.0, "n0": n,
		"routed": false, "volley_cd": 0.0, "spivak": false, "hold_bonus": false, "pid": -1, "kill_acc": 0.0,
		"charge_t": 0.0, "moved": 0.0, "run": false, "fire_at_will": true, "melee_mode": false, "engaged": false, "flanked": 0, "leader": center, "shot_at": 0.0,
		"fatigue": 0.0, "utype": "", "cav": false, "sp": SP, "gun": false, "gun_cd": 0.0, "gun_shots": 0, "hidden": false, "base": {}}
	_next += 1
	squads.append(sq)
	for i in n:
		sq["men"].append({"pos": center, "down": false, "fled": false, "ph": randf() * TAU, "flash": 0.0,
			"ammo": 0, "fire_cd": randf() * 2.0, "moving": false,
			"vel": Vector2.ZERO, "pace": randf_range(0.88, 1.12), "kneel": 0.0})   # pace — свій крок: хто швидший, хто повільніший
	_refresh(sq)
	_place(sq)
	return sq


# ---------- Стрій ----------

func live_men(sq: Dictionary) -> Array:
	return sq["lm"]


## Перелічити живих (після смертей і втеч) і розставити їх по місцях:
## кожен іде до найближчого вільного місця, а не до «свого номера» — тоді, коли хтось падає,
## на його місце крокує той, хто стоїть позаду, а не зсувається вся шеренга.
func _refresh(sq: Dictionary) -> void:
	sq["lm"] = sq["men"].filter(func(m): return not m["down"] and not m["fled"])
	if sq.get("_placed", false) and not sq["routed"]:
		_assign_slots(sq)


## Місця строю → найближчі бійці. Спершу передня шеренга (від центру до країв), потім задні.
## Відстань убік рахуємо дорожчою, ніж уперед: на місце полеглого краще стати задньому, ніж сусіду збоку.
func _assign_slots(sq: Dictionary) -> void:
	var lm: Array = sq["lm"]
	var n := lm.size()
	if n < 2:
		return
	var right := right_of(sq)
	var face: Vector2 = sq["face"]
	var ce := cols_eff(sq, n)
	var order: Array = []
	for i in n:
		order.append(i)
	order.sort_custom(func(a, b):
		var ra: int = a / ce
		var rb: int = b / ce
		if ra != rb:
			return ra < rb
		return absf((a % ce) - (ce - 1) / 2.0) < absf((b % ce) - (ce - 1) / 2.0))
	var free := lm.duplicate()
	var out: Array = []
	out.resize(n)
	for i in order:
		var goal := slot(sq, i, n)
		var best := 0
		var bd := INF
		for j in free.size():
			var d: Vector2 = free[j]["pos"] - goal
			var du := d.dot(right) * 1.6
			var dv := d.dot(face)
			var cost := du * du + dv * dv
			if cost < bd:
				bd = cost
				best = j
		out[i] = free[best]
		free.remove_at(best)
	sq["lm"] = out
	# порядок у men — той самий (живі за місцями, потім полеглі), щоб наступний _refresh його зберіг
	var rest: Array = sq["men"].filter(func(m): return m["down"] or m["fled"])
	sq["men"] = out + rest
	sq["_assign_face"] = face


func cols_eff(sq: Dictionary, n := -1) -> int:
	if n < 0:
		n = live_men(sq).size()
	return maxi(1, mini(int(sq["cols"]), n))


func ranks(sq: Dictionary, n := -1) -> int:
	if n < 0:
		n = live_men(sq).size()
	return maxi(1, int(ceil(float(n) / cols_eff(sq, n))))


func right_of(sq: Dictionary) -> Vector2:
	return Vector2(sq["face"]).rotated(PI / 2)


## Місце i-го бійця: ряд 0 — передній.
func slot(sq: Dictionary, i: int, n: int) -> Vector2:
	var ce := cols_eff(sq, n)
	var rk := ranks(sq, n)
	var r := i / ce
	var c := i % ce
	var row_n := mini(ce, n - r * ce)
	var sp := float(sq["sp"])
	return sq["center"] + right_of(sq) * (c - (row_n - 1) / 2.0) * sp + Vector2(sq["face"]) * ((rk - 1) / 2.0 - r) * sp


func _place(sq: Dictionary) -> void:
	var lm := live_men(sq)
	for i in lm.size():
		lm[i]["pos"] = slot(sq, i, lm.size())
		lm[i]["vel"] = Vector2.ZERO
	sq["_placed"] = true
	sq["_assign_face"] = sq["face"]
	sq["leader"] = sq["center"] - Vector2(sq["face"]) * (ranks(sq) / 2.0 + 1.5) * float(sq["sp"])


func half_w(sq: Dictionary) -> float:
	return cols_eff(sq) * float(sq["sp"]) / 2.0


func half_d(sq: Dictionary) -> float:
	return ranks(sq) * float(sq["sp"]) / 2.0


# ---------- Запити ----------

func our_squads() -> Array:
	return squads.filter(func(s): return s["side"] == 0)


func enemy_squads() -> Array:
	return squads.filter(func(s): return s["side"] == 1)


func squad_by_id(id: int) -> Variant:
	if id >= 0 and id < squads.size():
		return squads[id]
	return null


func active(sq: Dictionary) -> bool:
	return not sq["routed"] and not live_men(sq).is_empty()


func alive(side: int) -> Array:
	var out: Array = []
	for sq in squads:
		if sq["side"] == side and not sq["routed"]:
			out.append_array(live_men(sq))
	return out


func total(side: int) -> int:
	var n := 0
	for sq in squads:
		if sq["side"] == side:
			n += sq["men"].size()
	return n


func ammo(sq: Dictionary) -> int:
	if sq["gun"]:
		return int(sq["gun_shots"])
	var a := 0
	for m in live_men(sq):
		a += int(m["ammo"])
	return a


func _nearest_squad(sq: Dictionary, max_d := INF) -> Variant:
	var best = null
	var bd := max_d
	for o in squads:
		if o["side"] == sq["side"] or not active(o):
			continue
		var d: float = sq["center"].distance_to(o["center"])
		if d < bd:
			bd = d
			best = o
	return best


func enemy_centroid(side: int) -> Vector2:
	var c := Vector2.ZERO
	var n := 0
	for sq in squads:
		if sq["side"] != side and active(sq):
			c += sq["center"]
			n += 1
	return c / n if n > 0 else Vector2(FIELD / 2.0, FIELD / 2.0)


## Хто стріляє зараз. Звичайні — лише перша шеренга, кожен за своєю готовністю.
## Ватаги з rank_fire (стрільба шеренгами) — та шеренга, чия черга.
func _shooters(sq: Dictionary) -> Array:
	var lm := live_men(sq)
	var ce := cols_eff(sq)
	var r := int(sq.get("rank_turn", 0)) if sq.get("rank_fire", false) else 0
	return lm.slice(mini(lm.size(), r * ce), mini(lm.size(), (r + 1) * ce)).filter(func(m): return int(m["ammo"]) > 0)


## Усі, в кого ще є заряди (для «Залп!» ватаги, що стріляє шеренгами, і для перевірок).
func _armed(sq: Dictionary) -> Array:
	return live_men(sq).filter(func(m): return int(m["ammo"]) > 0)


# ---------- Геометрія строю ----------

## Проникнення двох строїв (прямокутників). margin — запас для «дотику».
func _overlap(a: Dictionary, b: Dictionary, margin := 0.0) -> Dictionary:
	var axes := [Vector2(a["face"]), right_of(a), Vector2(b["face"]), right_of(b)]
	var best := INF
	var best_ax := Vector2.ZERO
	var d: Vector2 = b["center"] - a["center"]
	var haw := half_w(a)
	var had := half_d(a)
	var hbw := half_w(b)
	var hbd := half_d(b)
	for ax in axes:
		var ra := haw * absf(right_of(a).dot(ax)) + had * absf(Vector2(a["face"]).dot(ax))
		var rb := hbw * absf(right_of(b).dot(ax)) + hbd * absf(Vector2(b["face"]).dot(ax))
		var dist := absf(d.dot(ax))
		var o := ra + rb + margin - dist
		if o <= 0.0:
			return {"pen": 0.0, "axis": Vector2.ZERO}
		if o < best:
			best = o
			best_ax = ax if d.dot(ax) >= 0.0 else -ax
	return {"pen": best, "axis": best_ax}


## З якого боку a б'є по b: "front", "flank" або "rear".
func side_hit(b: Dictionary, a: Dictionary) -> String:
	var d: Vector2 = a["center"] - b["center"]
	var fwd := d.dot(Vector2(b["face"])) / maxf(1.0, half_d(b) + 4.0)
	var sd := absf(d.dot(right_of(b))) / maxf(1.0, half_w(b) + 4.0)
	if fwd >= sd:
		return "front"
	if -fwd >= sd:
		return "rear"
	return "flank"


## Втома: до 35 — нічого; далі сили, крок і удар слабшають (до ×0.65 на 100).
## Біг: у стільки разів швидше за ходу (піхота й кіннота різні).
func run_mult(sq: Dictionary) -> float:
	return CAV_RUN_MULT if sq["cav"] else RUN_MULT


func fat_mult(sq: Dictionary) -> float:
	return 1.0 - maxf(0.0, float(sq["fatigue"]) - 35.0) / 65.0 * 0.35


func fatigue_label(sq: Dictionary) -> String:
	var f := float(sq["fatigue"])
	if f >= 75.0:
		return "виснажені"
	if f >= 40.0:
		return "втомлені"
	return ""


## Є чим стріляти: рушниці з зарядами або гармата з ядрами.
func has_ranged(sq: Dictionary) -> bool:
	if sq["gun"]:
		return int(sq["gun_shots"]) > 0
	return float(sq["range"]) > 0.0 and not (_armed(sq) if sq.get("rank_fire", false) else _shooters(sq)).is_empty()


func _clamp(p: Vector2) -> Vector2:
	return p.clamp(Vector2(20, 20), Vector2(FIELD - 20, FIELD - 20))


## Скільки бійців att дістає до vict: обмежує і бік att, повернутий до ворога,
## і бік vict, по якому б'ють (короткий бік нападник охоплює з кутів).
func _side_len(sq: Dictionary, other: Dictionary) -> int:
	return cols_eff(sq) if side_hit(sq, other) != "flank" else ranks(sq)


func _fighters(att: Dictionary, vict: Dictionary) -> int:
	return mini(_side_len(att, vict), _side_len(vict, att) * 2 + 4)
