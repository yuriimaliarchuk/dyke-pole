"""Перевірка правил коду (docs/architecture.md). Запуск: python3 tools/check_code.py

1. Файли не довші за межу.
2. Числа балансу в логіці — змінні (їх перекриває data/*.json), а не константи.
3. Звертання між системами: кожне G.<система>.<член> і G.<член> має існувати.
   Godot перевіряє такі звертання лише під час гри, тому друкарську помилку ловимо тут.
4. Межі систем: чуже «_приватне» (G.<система>._щось) чіпати не можна — лише відкриті функції й стан.
   Тестам можна.
"""
import glob, os, re, sys

LIMIT = 700
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.chdir(root)
bad = 0


def say(msg):
	global bad
	print(msg)
	bad += 1


def strip(code):
	code = re.sub(r'"(?:[^"\\\n]|\\.)*"', '""', code)
	code = re.sub(r"'(?:[^'\\\n]|\\.)*'", "''", code)
	return re.sub(r'#.*', '', code)


def members(paths):
	out = set()
	for p in paths:
		for line in open(p, encoding="utf-8"):
			m = re.match(r'^(?:static )?(?:func|var|const|signal|enum) (\w+)', line)
			if m:
				out.add(m.group(1))
	return out


# --- розміри й константи ---
for p in sorted(glob.glob("scripts/*.gd") + glob.glob("scripts/systems/*.gd")):
	n = sum(1 for _ in open(p, encoding="utf-8"))
	if n > LIMIT:
		say(f"ЗАВЕЛИКИЙ  {p}: {n} рядків (межа {LIMIT})")
	if "systems/" in p or os.path.basename(p).startswith("game"):
		for i, line in enumerate(open(p, encoding="utf-8"), 1):
			if re.match(r"^const [A-Z_]+ := -?[0-9]", line):
				say(f"КОНСТАНТА  {p}:{i}: {line.strip()[:70]} — число балансу? винеси в data/balance.json")

# --- звертання між системами ---
core = members(["scripts/game_state.gd", "scripts/game.gd"]) | {"get_tree", "set", "get", "has_method", "call", "emit_signal", "is_inside_tree", "speed"}
systems = {}
for line in open("scripts/game_state.gd", encoding="utf-8"):
	m = re.match(r'^var (\w+) := preload\("res://scripts/systems/(\w+)\.gd"\)\.new\(\)', line)
	if m:
		files = ["scripts/systems/%s.gd" % m.group(2)]
		ext = open(files[0], encoding="utf-8").readline()
		e = re.match(r'extends "res://(scripts/systems/\w+\.gd)"', ext)
		if e:
			files.append(e.group(1))
		systems[m.group(1)] = members(files)
code_files = glob.glob("scripts/*.gd") + glob.glob("scripts/systems/*.gd") + glob.glob("tests/*.gd")
for p in sorted(code_files):
	if os.path.basename(p).startswith("_"):
		continue
	src = strip(open(p, encoding="utf-8").read())
	in_core = p in ("scripts/game_state.gd", "scripts/game.gd")
	for ln, line in enumerate(src.split("\n"), 1):
		for m in re.finditer(r'(?<![\w.])G\.(\w+)(?:\.(\w+))?', line):
			a, b = m.group(1), m.group(2)
			if a in systems:
				if b and b not in systems[a]:
					say(f"НЕМАЄ      {p}:{ln}: G.{a}.{b} — у системі {a} такого нема")
				elif b and b.startswith("_") and not p.startswith("tests/") and not p.endswith("/%s.gd" % a):
					say(f"ПРИВАТНЕ   {p}:{ln}: G.{a}.{b} — це внутрішнє системи {a}; зроби відкриту функцію")
			elif a not in core:
				say(f"НЕМАЄ      {p}:{ln}: G.{a} — у ядрі такого нема (може, це член системи?)")
		if in_core:
			for m in re.finditer(r'(?<![\w.])(\w+)\.(\w+)', line):
				a, b = m.group(1), m.group(2)
				if a in systems and b not in systems[a]:
					say(f"НЕМАЄ      {p}:{ln}: {a}.{b} — у системі {a} такого нема")
				elif a in systems and b.startswith("_"):
					say(f"ПРИВАТНЕ   {p}:{ln}: {a}.{b} — це внутрішнє системи {a}; зроби відкриту функцію")
print("усе гаразд" if bad == 0 else f"зауважень: {bad}")
sys.exit(1 if bad else 0)
