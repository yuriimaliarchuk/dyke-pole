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

W, H, S = 720, 800, 2
PW, PH = W * S, H * S
INK = (0.24, 0.17, 0.10)
INK_BLUE = (0.22, 0.32, 0.38)
PLOTS = {"hata": (360, 260), "komora": (550, 330), "stavok": (165, 590), "pole": (545, 120),
         "pasika": (160, 140), "koshara": (565, 665), "kuznia": (360, 470), "varta": (360, 700),
         "kukhnia": (175, 355), "zahotivlia": (550, 490)}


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


# ---------------- земля ----------------
rng = np.random.default_rng(7)
n1, n2 = fbm(PH, PW, 6, 4, 1), fbm(PH, PW, 3, 30, 2)
grain = rng.normal(0, 1, (PH, PW)).astype(np.float32)
img = np.empty((PH, PW, 3), np.float32)
base = np.array([206, 196, 146]) / 255  # трохи зеленіший пергамент: трава
for i in range(3):
    img[..., i] = base[i] + n1 * 0.09 + n2 * 0.03 + grain * 0.01

s, c = surface(PW, PH, S)
# стежка від воріт
c.set_source_rgba(0.62, 0.50, 0.33, 0.45)
c.set_line_width(26)
c.move_to(360, 820); c.curve_to(350, 700, 380, 620, 360, 380); c.stroke()
c.move_to(360, 430); c.curve_to(300, 470, 220, 520, 175, 560); c.stroke()
c.move_to(365, 420); c.curve_to(430, 460, 500, 520, 550, 560); c.stroke()
# ставок
c.save(); c.translate(150, 590); c.scale(1.35, 0.8)
c.arc(0, 0, 95, 0, 2 * math.pi); c.restore()
c.set_source_rgba(0.45, 0.58, 0.58, 0.9); c.fill_preserve()
c.set_source_rgba(*INK_BLUE, 0.8); c.set_line_width(2); c.stroke()
for k in range(3):
    c.save(); c.translate(150, 590); c.scale(1.35, 0.8)
    c.arc(0, 0, 80 - k * 18, 3.6, 5.6); c.restore()
    c.set_source_rgba(*INK_BLUE, 0.35); c.set_line_width(1); c.stroke()
# очерет
for x in range(40, 270, 9):
    y = 540 + 30 * math.sin(x / 30)
    if 70 < x < 230 and y > 520:
        continue
    c.set_source_rgba(*INK, 0.5); c.set_line_width(1)
    c.move_to(x, 655 - (x % 5)); c.line_to(x + 3, 630 - (x % 7)); c.stroke()
# поле (борозни)
c.set_source_rgba(0.72, 0.60, 0.36, 0.55)
c.rectangle(440, 40, 250, 170); c.fill()
c.set_source_rgba(*INK, 0.30); c.set_line_width(1.2)
for y in range(50, 205, 9):
    c.move_to(448, y); c.line_to(682, y + 4); c.stroke()
# тин навколо садиби
c.set_source_rgba(*INK, 0.55); c.set_line_width(2.2)
c.save(); c.translate(360, 420); c.scale(1.0, 0.92)
c.arc(0, 0, 330, math.radians(-80), math.radians(255)); c.restore(); c.stroke()
c.set_line_width(1.2)
for a in range(-80, 255, 6):
    x = 360 + 330 * math.cos(math.radians(a)); y = 420 + 330 * 0.92 * math.sin(math.radians(a))
    c.move_to(x, y - 6); c.line_to(x, y + 6); c.stroke()
# дерева по краях
rr = np.random.default_rng(3)
for _ in range(80):
    x, y = rr.uniform(10, 710), rr.uniform(10, 790)
    if 40 < x < 680 and 60 < y < 780 and math.hypot((x - 360) / 1.0, (y - 420) / 0.92) < 345:
        continue
    if 430 < x < 700 and 30 < y < 220:
        continue
    r0 = rr.uniform(9, 15)
    c.set_source_rgba(0.38, 0.42, 0.24, 0.6); c.arc(x, y, r0, 0, 2 * math.pi); c.fill()
    c.set_source_rgba(*INK, 0.6); c.set_line_width(1); c.arc(x, y, r0, 3.0, 6.4); c.stroke()
# трава
for _ in range(500):
    x, y = rr.uniform(10, 710), rr.uniform(10, 790)
    if math.hypot(x - 150, (y - 590) / 0.6) < 135:
        continue
    if 440 < x < 690 and 40 < y < 210:
        continue
    c.set_source_rgba(*INK, 0.22); c.set_line_width(0.7)
    for dx, hh in ((-1.5, 3), (0, 5), (1.5, 3)):
        c.move_to(x, y); c.line_to(x + dx, y - hh)
    c.stroke()
# місця під будівлі: світлі витоптані плями
for k, (x, y) in PLOTS.items():
    c.save(); c.translate(x, y + 30); c.scale(1.0, 0.45)
    c.arc(0, 0, 78, 0, 2 * math.pi); c.restore()
    c.set_source_rgba(0.80, 0.72, 0.52, 0.55); c.fill()

ov, a = to_rgba(s)
img = img * (1 - a[..., None]) + ov
xx = np.linspace(-1, 1, PW)[None, :]; yy = np.linspace(-1, 1, PH)[:, None]
vig = np.clip(xx ** 2 * 0.6 + yy ** 2 * 0.6 - 0.3, 0, 1) ** 1.4
img = img * (1 - 0.5 * vig[..., None]) + np.array([0.3, 0.22, 0.1]) * 0.5 * vig[..., None]
Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, "ground.png"))
print("ground.png")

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


for n, f in (("kukhnia", kukhnia), ("zahotivlia", zahotivlia), ("hata", hata), ("komora", komora), ("stavok", stavok), ("pole", pole), ("pasika", pasika),
             ("koshara", koshara), ("kuznia", kuznia), ("varta", varta), ("ruin", ruin), ("empty", empty)):
    icon(n, f)
