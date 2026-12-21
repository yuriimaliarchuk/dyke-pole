"""Пише JSON даних гри читабельно: короткі списки й словники — в один рядок."""
import json, sys


def fmt(v, ind=0):
	one = json.dumps(v, ensure_ascii=False)
	if not isinstance(v, (dict, list)) or (len(one) <= 90 and "\n" not in one and not any(isinstance(x, dict) and len(x) > 4 for x in (v.values() if isinstance(v, dict) else v))):
		return one
	pad = "\t" * (ind + 1)
	if isinstance(v, list):
		return "[\n" + ",\n".join(pad + fmt(x, ind + 1) for x in v) + "\n" + "\t" * ind + "]"
	return "{\n" + ",\n".join(pad + json.dumps(k, ensure_ascii=False) + ": " + fmt(x, ind + 1) for k, x in v.items()) + "\n" + "\t" * ind + "}"


def write(path, v):
	open(path, "w").write(fmt(v) + "\n")


if __name__ == "__main__":
	for p in sys.argv[1:]:
		write(p, json.load(open(p)))
