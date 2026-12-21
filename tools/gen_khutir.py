"""Генерує підкладку хутора й іконки будівель (стиль пергаменту, як у мапі v2).

Запуск: python3 tools/gen_khutir.py  (numpy, pillow, cairocffi, шрифт Lora)
Результат: assets/khutir/ground.png (1440x1600, показується як 720x800), assets/khutir/b_*.png (192x192)
Позиції ділянок мають збігатися з PLOTS у scripts/khutir_view.gd.
"""
import math
import os
import numpy as np
import cairocffi as cairo
from PIL import Image, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "khutir")
os.makedirs(OUT, exist_ok=True)

INK = (0.24, 0.17, 0.10)
INK_BLUE = (0.22, 0.32, 0.38)


def fbm(h, w, octaves, base, seed):
    r = np.random.default_rng(seed)
    acc = np.zeros((h, w), np.float32)
    amp = tot = 0.0
    amp = 1.0
    for o in range(octaves):
        gh, gw = base * 2 ** o, int(base * 2 ** o * w / h) + 1
        g = r.random((gh, gw)).astype(np.float32)
        img = Image.fromarray((g * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
        acc += amp * (np.asarray(img, np.float32) / 255.0 - 0.5)
        tot += amp
        amp *= 0.5
    return acc / tot


def surface(w, h, scale=1.0):
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, w, h)
    c = cairo.Context(s)
    c.scale(scale, scale)
    c.set_line_cap(cairo.LINE_CAP_ROUND)
    c.set_line_join(cairo.LINE_JOIN_ROUND)
    return s, c


def to_rgba(s):
    s.flush()
    b = np.frombuffer(s.get_data(), np.uint8).reshape(s.get_height(), s.get_width(), 4)
    return np.stack([b[..., 2], b[..., 1], b[..., 0]], -1).astype(np.float32) / 255, b[..., 3].astype(np.float32) / 255


# ---------------- земля (за сіткою data/terrain.json) ----------------
import json
T = json.load(open(os.path.join(ROOT, "data", "terrain.json")))
ROWS = T["rows"]
CELL = T["cell"]
GW, GH = len(ROWS[0]), len(ROWS)
LW, LH = GW * CELL, GH * CELL          # логічний розмір землі
S = 1.5
PW, PH = int(LW * S), int(LH * S)
rng = np.random.default_rng(7)


def cell_mask(ch, blur):
    m = np.zeros((GH, GW), np.uint8)
    for r in range(GH):
        for c in range(GW):
            if ROWS[r][c] == ch:
                m[r, c] = 255
    img = Image.fromarray(m).resize((PW, PH), Image.NEAREST).filter(ImageFilter.GaussianBlur(blur))
    a = np.asarray(img, np.float32) / 255.0
    return a


n1, n2 = fbm(PH, PW, 6, 4, 1), fbm(PH, PW, 3, 30, 2)
grain = rng.normal(0, 1, (PH, PW)).astype(np.float32)
img = np.empty((PH, PW, 3), np.float32)
base = np.array([206, 196, 146]) / 255
for i in range(3):
    img[..., i] = base[i] + n1 * 0.09 + n2 * 0.03 + grain * 0.01

# рілля
plough = np.clip((cell_mask("p", CELL * S * 0.35) - 0.4) * 3.0, 0, 1)[..., None]
furrow = (np.sin(np.arange(PH)[:, None] / (9 * S) * 2 * np.pi) * 0.5 + 0.5).astype(np.float32)
pl_col = np.array([0.70, 0.58, 0.36]) - furrow[..., None] * 0.06
img = img * (1 - plough * 0.85) + pl_col * plough * 0.85

# вода: м'які береги
water = np.clip((cell_mask("w", CELL * S * 0.7) - 0.42) * 3.5, 0, 1)
wcol = np.array([0.42, 0.56, 0.57])
img = img * (1 - water[..., None]) + (wcol + n2[..., None] * 0.05) * water[..., None]

s_, c = surface(PW, PH, S)
# берегова лінія і брижі
edge = (water > 0.05) & (water < 0.6)
# малюємо брижі хвилястими штрихами у воді
for _ in range(60):
    r, cc = rng.integers(0, GH), rng.integers(0, GW)
    if ROWS[r][cc] != "w":
        continue
    x, y = cc * CELL + rng.uniform(8, 50), r * CELL + rng.uniform(8, 56)
    c.set_source_rgba(*INK_BLUE, 0.35); c.set_line_width(1.1)
    c.move_to(x, y); c.curve_to(x + 4, y - 3, x + 7, y - 3, x + 11, y); c.curve_to(x + 15, y + 3, x + 18, y + 3, x + 22, y); c.stroke()
# очерет по краю води
for r in range(GH):
    for cc in range(GW):
        if ROWS[r][cc] != "w":
            continue
        for dr, dc in ((0, 1), (-1, 0), (1, 0)):
            rr, c2 = r + dr, cc + dc
            if 0 <= rr < GH and 0 <= c2 < GW and ROWS[rr][c2] == ".":
                for k in range(4):
                    x = c2 * CELL + rng.uniform(2, 20) if dc == 1 else cc * CELL + rng.uniform(4, 60)
                    y = rr * CELL + rng.uniform(4, 60) if dc == 1 else (rr * CELL + (4 if dr == 1 else 60))
                    c.set_source_rgba(*INK, 0.5); c.set_line_width(1.2)
                    c.move_to(x, y + 8); c.line_to(x + 2, y - 10); c.stroke()
# дерева на клітинках лісу (густо), трохи й поза ними
for r in range(GH):
    for cc in range(GW):
        if ROWS[r][cc] != "t":
            continue
        for k in range(3):
            x, y = cc * CELL + rng.uniform(8, 56), r * CELL + rng.uniform(14, 60)
            r0 = rng.uniform(12, 20)
            c.set_source_rgba(0.36, 0.40, 0.23, 0.85); c.arc(x, y - r0, r0, 0, 2 * math.pi); c.fill()
            c.set_source_rgba(*INK, 0.7); c.set_line_width(1.2); c.arc(x, y - r0, r0, 3.0, 6.4); c.stroke()
            c.move_to(x, y - 4); c.line_to(x, y + 4); c.stroke()
# трава
for _ in range(1400):
    x, y = rng.uniform(0, LW), rng.uniform(0, LH)
    if ROWS[int(y // CELL)][int(x // CELL)] != ".":
        continue
    c.set_source_rgba(*INK, 0.22); c.set_line_width(0.8)
    for dx, hh in ((-1.5, 3), (0, 5), (1.5, 3)):
        c.move_to(x, y); c.line_to(x + dx, y - hh)
    c.stroke()
# стежка від воріт (низ) до хати
c.set_source_rgba(0.62, 0.50, 0.33, 0.35); c.set_line_width(28)
c.move_to(LW / 2, LH); c.curve_to(LW / 2 - 20, LH - 300, LW / 2 + 30, LH - 600, LW / 2 - 40, LH / 2 - 120); c.stroke()

ov, a = to_rgba(s_)
img = img * (1 - a[..., None]) + ov
xx = np.linspace(-1, 1, PW)[None, :]; yy = np.linspace(-1, 1, PH)[:, None]
vig = np.clip(xx ** 2 * 0.5 + yy ** 2 * 0.5 - 0.45, 0, 1) ** 1.4
img = img * (1 - 0.5 * vig[..., None]) + np.array([0.3, 0.22, 0.1]) * 0.5 * vig[..., None]
Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, "ground.png"))
print("ground.png", PW, PH)

# ---------------- іконки ----------------
WALL = (0.95, 0.92, 0.84)
THATCH = (0.78, 0.62, 0.32)
WOOD = (0.62, 0.45, 0.28)
WOOD_D = (0.48, 0.33, 0.20)
LW = 3.2


def shape(c, pts, fill, lw=LW, close=True):
    c.move_to(*pts[0])
    for p in pts[1:]:
        c.line_to(*p)
    if close:
        c.close_path()
    if fill:
        c.set_source_rgb(*fill); c.fill_preserve()
    c.set_source_rgb(*INK); c.set_line_width(lw); c.stroke()


def shadow(c, w=70):
    c.save(); c.translate(96, 170); c.scale(1, 0.25)
    c.set_source_rgba(0.25, 0.17, 0.08, 0.3); c.arc(0, 0, w, 0, 2 * math.pi); c.fill(); c.restore()


def icon(name, draw):
    s, c = surface(192, 192)
    shadow(c)
    draw(c)
    s.write_to_png(os.path.join(OUT, f"b_{name}.png"))
    print(name)


def hata(c):
    shape(c, [(40, 168), (40, 100), (152, 100), (152, 168)], WALL)
    shape(c, [(26, 104), (60, 46), (132, 46), (166, 104)], THATCH)
    c.set_source_rgba(*INK, 0.5); c.set_line_width(1.2)
    for x in range(58, 140, 10):
        c.move_to(x, 52); c.line_to(x - 14, 100); c.stroke()
    shape(c, [(60, 168), (60, 124), (82, 124), (82, 168)], WOOD, 2.4)
    shape(c, [(104, 116), (134, 116), (134, 142), (104, 142)], (0.55, 0.68, 0.72), 2.4)
    c.move_to(119, 116); c.line_to(119, 142); c.move_to(104, 129); c.line_to(134, 129); c.stroke()
    shape(c, [(122, 46), (122, 28), (134, 28), (134, 52)], WALL, 2.4)


def komora(c):
    for x in (46, 76, 116, 146):
        shape(c, [(x - 4, 170), (x - 4, 140), (x + 4, 140), (x + 4, 170)], WOOD_D, 2)
    shape(c, [(36, 142), (36, 84), (156, 84), (156, 142)], WOOD)
    c.set_source_rgb(*INK); c.set_line_width(1.6)
    for y in range(96, 142, 11):
        c.move_to(36, y); c.line_to(156, y); c.stroke()
    shape(c, [(26, 88), (96, 40), (166, 88)], THATCH)
    shape(c, [(84, 142), (84, 104), (108, 104), (108, 142)], WOOD_D, 2.4)


def stavok(c):
    c.save(); c.translate(96, 138); c.scale(1.3, 0.5)
    c.arc(0, 0, 56, 0, 2 * math.pi); c.restore()
    c.set_source_rgb(0.47, 0.62, 0.64); c.fill_preserve()
    c.set_source_rgb(*INK_BLUE); c.set_line_width(2.4); c.stroke()
    # човен
    shape(c, [(54, 132), (110, 132), (100, 146), (64, 146)], WOOD, 2.4)
    c.set_source_rgb(*INK); c.set_line_width(2.4)
    c.move_to(100, 132); c.line_to(126, 104); c.stroke()
    # тоня: кілки й сітка
    for x in (128, 144, 160):
        c.move_to(x, 150); c.line_to(x, 96); c.stroke()
    c.set_line_width(1.1)
    for y in range(100, 146, 8):
        c.move_to(128, y); c.line_to(160, y + 2); c.stroke()
    for x in range(132, 160, 7):
        c.move_to(x, 98); c.line_to(x, 146); c.stroke()
    # риба
    c.set_source_rgb(0.75, 0.78, 0.80)
    c.save(); c.translate(60, 98); c.scale(1.6, 0.7); c.arc(0, 0, 10, 0, 2 * math.pi); c.restore(); c.fill_preserve()
    c.set_source_rgb(*INK); c.set_line_width(2); c.stroke()
    shape(c, [(74, 98), (86, 90), (86, 106)], (0.75, 0.78, 0.80), 2)


def pole(c):
    shape(c, [(20, 168), (44, 120), (150, 120), (174, 168)], (0.80, 0.66, 0.36), 2.4)
    c.set_source_rgb(*INK); c.set_line_width(1.2)
    for k in range(6):
        y = 128 + k * 7
        c.move_to(36 - k * 3, y); c.line_to(156 + k * 3, y); c.stroke()
    for cx in (62, 98, 134):
        shape(c, [(cx - 16, 124), (cx - 8, 60), (cx + 8, 60), (cx + 16, 124)], (0.90, 0.74, 0.38), 2.4)
        c.set_line_width(2.4); c.move_to(cx - 12, 92); c.line_to(cx + 12, 92); c.stroke()
        c.set_line_width(1)
        for dx in (-6, 0, 6):
            c.move_to(cx + dx, 62); c.line_to(cx + dx * 1.6, 48); c.stroke()


def pasika(c):
    for (x, y) in ((50, 120), (96, 108), (142, 120)):
        shape(c, [(x - 20, y + 48), (x - 20, y), (x + 20, y), (x + 20, y + 48)], WOOD, 2.6)
        c.set_source_rgb(*INK); c.set_line_width(1.4)
        for yy in (y + 14, y + 28):
            c.move_to(x - 20, yy); c.line_to(x + 20, yy); c.stroke()
        shape(c, [(x - 26, y + 2), (x, y - 16), (x + 26, y + 2)], THATCH, 2.4)
        c.arc(x, y + 38, 3.5, 0, 2 * math.pi); c.fill()
    c.set_source_rgb(0.86, 0.66, 0.18)
    for (bx, by) in ((70, 64), (118, 56), (150, 76), (40, 80)):
        c.arc(bx, by, 4, 0, 2 * math.pi); c.fill()
    c.set_source_rgb(*INK); c.set_line_width(1)
    for (bx, by) in ((70, 64), (118, 56), (150, 76), (40, 80)):
        c.arc(bx, by, 4, 0, 2 * math.pi); c.stroke()


def koshara(c):
    shape(c, [(28, 150), (28, 70), (100, 70), (100, 150)], WOOD, 2.6)
    shape(c, [(18, 74), (64, 36), (110, 74)], THATCH)
    c.set_source_rgb(*INK); c.set_line_width(2.2)
    for x in range(100, 176, 14):
        c.move_to(x, 170); c.line_to(x, 118); c.stroke()
    c.move_to(96, 130); c.line_to(176, 130); c.move_to(96, 152); c.line_to(176, 152); c.stroke()
    for (x, y) in ((124, 158), (154, 150)):
        c.set_source_rgb(0.97, 0.95, 0.90)
        for dx, dy in ((-8, 0), (0, -5), (8, 0), (0, 4)):
            c.arc(x + dx, y + dy, 9, 0, 2 * math.pi); c.fill()
        c.set_source_rgb(*INK); c.set_line_width(1.6)
        c.arc(x, y - 2, 15, 0, 2 * math.pi); c.stroke()
        c.arc(x + 15, y - 6, 4.5, 0, 2 * math.pi); c.fill()


def kuznia(c):
    shape(c, [(30, 168), (30, 92), (140, 92), (140, 168)], (0.70, 0.62, 0.52))
    shape(c, [(20, 96), (70, 56), (150, 56), (152, 96)], THATCH)
    shape(c, [(116, 64), (116, 30), (136, 30), (136, 70)], (0.6, 0.55, 0.5), 2.6)
    c.set_source_rgba(0.45, 0.42, 0.40, 0.55)
    for k, (dx, dy, r) in enumerate(((128, 22, 7), (138, 14, 8), (150, 8, 9))):
        c.arc(dx, dy, r, 0, 2 * math.pi); c.fill()
    # горн
    shape(c, [(50, 168), (50, 118), (96, 118), (96, 168)], (0.20, 0.14, 0.10), 2.6)
    c.set_source_rgb(0.95, 0.55, 0.18)
    c.move_to(58, 160); c.curve_to(62, 140, 70, 150, 73, 128); c.curve_to(78, 150, 86, 140, 88, 160); c.close_path(); c.fill()
    # ковадло
    shape(c, [(146, 170), (152, 150), (142, 150), (142, 140), (184, 140), (176, 150), (166, 150), (172, 170)], (0.35, 0.35, 0.38), 2.4)


def varta(c):
    for x in (56, 136):
        c.set_source_rgb(*INK); c.set_line_width(5)
        c.move_to(x, 172); c.line_to(x + (14 if x < 96 else -14), 70); c.stroke()
    c.set_line_width(2.4)
    c.move_to(62, 140); c.line_to(130, 110); c.move_to(130, 140); c.line_to(62, 110); c.stroke()
    shape(c, [(54, 70), (54, 48), (138, 48), (138, 70)], WOOD)
    shape(c, [(46, 50), (96, 18), (146, 50)], THATCH)
    c.set_line_width(2.6); c.move_to(96, 18); c.line_to(96, 0); c.stroke()
    shape(c, [(96, 1), (120, 6), (96, 13)], (0.66, 0.19, 0.17), 2)
    # фігура вартового
    c.set_source_rgb(*INK); c.arc(80, 40, 6, 0, 2 * math.pi); c.fill()


def kukhnia(c):
    # літня кухня: навіс, глиняна піч, казан
    for x in (34, 158):
        c.set_source_rgb(*INK); c.set_line_width(4)
        c.move_to(x, 170); c.line_to(x, 74); c.stroke()
    shape(c, [(20, 80), (96, 36), (172, 80)], THATCH)
    # піч
    shape(c, [(50, 170), (50, 120), (60, 100), (110, 100), (120, 120), (120, 170)], (0.86, 0.74, 0.58))
    shape(c, [(70, 170), (70, 140), (100, 140), (100, 170)], (0.20, 0.14, 0.10), 2.4)
    c.set_source_rgb(0.95, 0.55, 0.18)
    c.move_to(76, 168); c.curve_to(80, 150, 86, 158, 85, 146); c.curve_to(90, 158, 94, 150, 94, 168); c.close_path(); c.fill()
    shape(c, [(92, 100), (92, 70), (104, 70), (104, 100)], (0.7, 0.6, 0.5), 2.2)
    # казан на триніжку
    c.set_source_rgb(*INK); c.set_line_width(2.4)
    c.move_to(132, 170); c.line_to(146, 128); c.move_to(160, 170); c.line_to(146, 128); c.stroke()
    c.set_source_rgb(0.25, 0.22, 0.20)
    c.save(); c.translate(146, 146); c.scale(1.2, 0.8); c.arc(0, 0, 14, 0, math.pi); c.restore(); c.fill_preserve()
    c.set_source_rgb(*INK); c.stroke()
    c.set_source_rgba(0.9, 0.9, 0.9, 0.6)
    for k, (dx, dy) in enumerate(((140, 122), (150, 112), (144, 102))):
        c.arc(dx, dy, 5 + k, 0, 2 * math.pi); c.fill()


def zahotivlia(c):
    # сушарня: жердини з таранею, мішки сухарів
    for x in (30, 162):
        c.set_source_rgb(*INK); c.set_line_width(4)
        c.move_to(x, 170); c.line_to(x, 52); c.stroke()
    c.set_line_width(3)
    for y in (58, 98):
        c.move_to(24, y); c.line_to(168, y); c.stroke()
    for y in (58, 98):
        for x in range(44, 160, 18):
            c.set_line_width(1.2); c.move_to(x, y); c.line_to(x, y + 8); c.stroke()
            c.set_source_rgb(0.72, 0.60, 0.40)
            c.save(); c.translate(x, y + 22); c.scale(0.55, 1.6); c.arc(0, 0, 9, 0, 2 * math.pi); c.restore(); c.fill_preserve()
            c.set_source_rgb(*INK); c.set_line_width(1.6); c.stroke()
            shape(c, [(x, y + 36), (x - 6, y + 44), (x + 6, y + 44)], (0.72, 0.60, 0.40), 1.4)
    for (x, w) in ((60, 38), (104, 42)):
        shape(c, [(x - w / 2, 172), (x - w / 2 + 4, 140), (x, 132), (x + w / 2 - 4, 140), (x + w / 2, 172)], (0.85, 0.78, 0.60), 2.4)
        c.set_line_width(1.6); c.move_to(x - 8, 138); c.line_to(x + 8, 138); c.stroke()


def lisopylka(c):
    # лісопилка: штабель колод, козли з колодою й пилкою, пень із сокирою
    LOG = (0.66, 0.48, 0.30)
    END = (0.86, 0.72, 0.50)
    # штабель колод зліва
    for row, n in ((0, 3), (1, 2), (2, 1)):
        for i in range(n):
            x = 34 + i * 26 + row * 13
            y = 162 - row * 22
            c.set_source_rgb(*END); c.arc(x, y, 12, 0, 2 * math.pi); c.fill_preserve()
            c.set_source_rgb(*INK); c.set_line_width(2.4); c.stroke()
            c.set_line_width(1.0); c.arc(x, y, 6, 0, 2 * math.pi); c.stroke()
    # козли
    c.set_source_rgb(*INK); c.set_line_width(4)
    for x in (112, 158):
        c.move_to(x - 12, 172); c.line_to(x + 8, 120); c.move_to(x + 12, 172); c.line_to(x - 8, 120); c.stroke()
    # колода на козлах
    shape(c, [(96, 116), (174, 116), (174, 134), (96, 134)], LOG, 2.6)
    c.set_source_rgb(*END); c.arc(174, 125, 9, 0, 2 * math.pi); c.fill_preserve()
    c.set_source_rgb(*INK); c.set_line_width(2.2); c.stroke()
    # пилка
    shape(c, [(128, 70), (140, 70), (140, 118), (128, 118)], (0.78, 0.80, 0.82), 2.2)
    c.set_line_width(1.2)
    for y in range(74, 118, 6):
        c.move_to(128, y); c.line_to(124, y + 3); c.line_to(128, y + 6); c.stroke()
    shape(c, [(124, 58), (144, 58), (144, 70), (124, 70)], WOOD_D, 2.2)
    # тирса
    c.set_source_rgba(0.90, 0.80, 0.55, 0.9)
    for (dx, dy) in ((120, 150), (132, 160), (146, 152), (138, 168), (126, 166)):
        c.arc(dx, dy, 3, 0, 2 * math.pi); c.fill()


def kaplytsia(c):
    # білена каплиця: стіни, двосхилий дах, маківка з хрестом
    WALLW = (0.95, 0.93, 0.86)
    ROOFD = (0.36, 0.30, 0.26)
    DOME = (0.42, 0.55, 0.45)
    # тінь
    c.set_source_rgba(0.2, 0.13, 0.06, 0.25); c.save(); c.translate(96, 176); c.scale(70, 12); c.arc(0, 0, 1, 0, 2 * math.pi); c.restore(); c.fill()
    shape(c, [(46, 172), (146, 172), (146, 104), (46, 104)], WALLW, 3)
    shape(c, [(36, 108), (96, 66), (156, 108)], ROOFD, 3)
    # барабан і маківка
    shape(c, [(84, 70), (108, 70), (108, 52), (84, 52)], WALLW, 2.6)
    c.move_to(80, 54); c.curve_to(78, 30, 96, 22, 96, 18); c.curve_to(96, 22, 114, 30, 112, 54); c.close_path()
    c.set_source_rgb(*DOME); c.fill_preserve(); c.set_source_rgb(*INK); c.set_line_width(2.6); c.stroke()
    # хрест
    c.set_source_rgb(0.80, 0.66, 0.25); c.set_line_width(3.2)
    c.move_to(96, 18); c.line_to(96, 0); c.stroke()
    c.move_to(88, 7); c.line_to(104, 7); c.stroke()
    # двері й віконце
    shape(c, [(84, 172), (108, 172), (108, 134), (84, 134)], WOOD_D, 2.4)
    c.arc(96, 134, 12, math.pi, 2 * math.pi); c.set_source_rgb(*WOOD_D); c.fill_preserve(); c.set_source_rgb(*INK); c.set_line_width(2.4); c.stroke()
    c.arc(66, 126, 7, 0, 2 * math.pi); c.set_source_rgb(0.55, 0.70, 0.78); c.fill_preserve(); c.set_source_rgb(*INK); c.set_line_width(2); c.stroke()
    c.arc(126, 126, 7, 0, 2 * math.pi); c.set_source_rgb(0.55, 0.70, 0.78); c.fill_preserve(); c.set_source_rgb(*INK); c.set_line_width(2); c.stroke()


def ruin(c):
    for (x, y, w, h, a) in ((40, 140, 60, 12, -0.2), (90, 150, 70, 12, 0.15), (60, 120, 50, 10, 0.5), (110, 122, 46, 10, -0.6)):
        c.save(); c.translate(x + w / 2, y); c.rotate(a)
        shape(c, [(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)], (0.30, 0.24, 0.18), 2.2)
        c.restore()
    for (x, y) in ((50, 160), (132, 162), (96, 166), (150, 150)):
        c.set_source_rgb(0.72, 0.68, 0.60); c.arc(x, y, 9, 0, 2 * math.pi); c.fill_preserve()
        c.set_source_rgb(*INK); c.set_line_width(2); c.stroke()


def empty(c):
    c.set_source_rgba(*INK, 0.8); c.set_line_width(2.4)
    pts = [(48, 150), (144, 150), (156, 118), (60, 118)]
    for (x, y) in pts:
        c.move_to(x, y + 8); c.line_to(x, y - 16); c.stroke()
    c.set_dash([5, 5]); c.set_line_width(1.6)
    c.move_to(*pts[0]); [c.line_to(*p) for p in pts[1:]]; c.close_path(); c.stroke()
    c.set_dash([])


for n, f in (("kaplytsia", kaplytsia), ("lisopylka", lisopylka), ("kukhnia", kukhnia), ("zahotivlia", zahotivlia), ("hata", hata), ("komora", komora), ("stavok", stavok), ("pole", pole), ("pasika", pasika),
             ("koshara", koshara), ("kuznia", kuznia), ("varta", varta), ("ruin", ruin), ("empty", empty)):
    icon(n, f)
