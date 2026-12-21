"""Перевірка правил коду (docs/architecture.md). Запуск: python3 tools/check_code.py
Попереджає про файли, довші за ліміт, і про зашиті в код числа балансу там, де є data/*.json."""
import glob, os, re, sys

LIMIT = 700          # м'яка межа: вище — пора різати файл за системами
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
bad = 0
for p in sorted(glob.glob(os.path.join(root, "scripts", "*.gd"))):
	n = sum(1 for _ in open(p, encoding="utf-8"))
	name = os.path.relpath(p, root)
	if n > LIMIT:
		print(f"ЗАВЕЛИКИЙ  {name}: {n} рядків (межа {LIMIT})")
		bad += 1
	# у файлах логіки гри баланс має бути змінною (її перекриває data/balance.json), а не константою
	if os.path.basename(p).startswith("game"):
		for i, line in enumerate(open(p, encoding="utf-8"), 1):
			if re.match(r"^const [A-Z_]+ := -?[0-9]", line):
				print(f"КОНСТАНТА  {name}:{i}: {line.strip()[:70]} — число балансу? винеси в data/balance.json")
				bad += 1
print("усе гаразд" if bad == 0 else f"зауважень: {bad}")
sys.exit(1 if bad else 0)
