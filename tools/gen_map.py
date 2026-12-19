"""Генерує пергаментну мапу й іконки міст для прототипу «Дике Поле».

Запуск: python3 tools/gen_map.py   (потрібні numpy, pillow, cairocffi і шрифт Lora у системі)
Результат: assets/map_bg.png (1800x1360, показується як 900x680) та assets/icon_*.png
Координати в коді — у логічних одиницях мапи 900x680, як у towns.json.
"""
import math
import os
import numpy as np
import cairocffi as cairo
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets")
os.makedirs(OUT, exist_ok=True)

W, H, S = 900, 680, 2
PW, PH = W * S, H * S
rng = np.random.default_rng(1620)

INK = (0.24, 0.17, 0.10)
INK_BLUE = (0.22, 0.32, 0.38)

# ---------------- геометрія ----------------
MAINLAND_COAST = [(0, 618), (60, 606), (100, 603), (140, 610), (180, 612), (225, 596), (260, 582),
                  (300, 566), (330, 574), (360, 582), (410, 592), (450, 596), (500, 590), (540, 582),
                  (575, 572), (600, 566), (622, 560), (640, 556), (670, 548), (700, 546), (750, 550),
                  (800, 556), (850, 548), (900, 540)]
CRIMEA = [(610, 562), (628, 552), (640, 548), (655, 552), (672, 562), (700, 576), (720, 586), (760, 590),
          (800, 592), (840, 596), (870, 602), (900, 612), (900, 642), (875, 648), (850, 654),
          (815, 662), (780, 668), (740, 672), (700, 674), (665, 664), (640, 650), (618, 632),
          (600, 612), (592, 594), (596, 576)]
DNIPRO = [(170, -5), (182, 40), (195, 80), (205, 110), (222, 132), (250, 152), (275, 170), (312, 192),
          (350, 215), (378, 236), (400, 252), (428, 272), (455, 290), (492, 310), (530, 330),
          (556, 350), (575, 372), (574, 392), (568, 410), (548, 428), (520, 445), (475, 472),
          (430, 500), (395, 518), (360, 535), (335, 550), (318, 566)]
DNISTER = [(-5, 320), (20, 370), (40, 410), (52, 445), (70, 480), (84, 515), (95, 545), (106, 575), (114, 606)]
BUH = [(150, 250), (170, 300), (200, 360), (226, 405), (250, 450), (268, 488), (285, 520), (296, 550), (302, 568)]
TOWNS = {"sich": (560, 390), "kyiv": (200, 110), "chyhyryn": (370, 240), "perekop": (645, 532),
         "ochakiv": (310, 540), "akkerman": (105, 588), "kafa": (830, 625)}


def catmull(points, steps=8, closed=False):
    pts = list(points)
    if closed:
        pts = [pts[-1]] + pts + [pts[0], pts[1]]
    else:
        pts = [pts[0]] + pts + [pts[-1]]
    out = []
    for i in range(1, len(pts) - 2):
        p0, p1, p2, p3 = map(np.array, (pts[i - 1], pts[i], pts[i + 1], pts[i + 2]))
        for s in range(steps):
            t = s / steps
            t2, t3 = t * t, t * t * t
            p = 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
            out.append(p)
    if not closed:
        out.append(np.array(pts[-2]))
    return np.array(out, dtype=float)


def roughen(arr, amp=2.0, seed=0, closed=False):
    """Природна нерівність берега: зсув по нормалі сумою синусів."""
    n = len(arr)
    out = arr.copy()
    for i in range(n):
        a = arr[max(0, i - 1)] if not closed else arr[(i - 1) % n]
        b = arr[min(n - 1, i + 1)] if not closed else arr[(i + 1) % n]
        d = b - a
        nl = np.array([-d[1], d[0]]) / (np.linalg.norm(d) + 1e-6)
        k = i / n * 40
        off = amp * (math.sin(k * 1.7 + seed) * 0.6 + math.sin(k * 4.3 + seed * 2) * 0.3 + math.sin(k * 9.1 + seed * 3) * 0.15)
        out[i] = arr[i] + nl * off
    return out


def offset(arr, dist, closed=False):
    n = len(arr)
    out = []
    for i in range(n):
        a = arr[(i - 1) % n] if closed else arr[max(0, i - 1)]
        b = arr[(i + 1) % n] if closed else arr[min(n - 1, i + 1)]
        d = b - a
        nl = np.array([-d[1], d[0]]) / (np.linalg.norm(d) + 1e-6)
        out.append(arr[i] + nl * dist)
    return np.array(out)


coast = roughen(catmull(MAINLAND_COAST, 10), 1.6, 1.0)
crimea = roughen(catmull(CRIMEA, 10, closed=True), 1.6, 2.0, closed=True)
dnipro = roughen(catmull(DNIPRO, 8), 1.4, 3.0)
dnister = roughen(catmull(DNISTER, 8), 1.2, 4.0)
buh = roughen(catmull(BUH, 8), 1.2, 5.0)


# ---------------- растрова основа ----------------
def fbm(h, w, octaves=5, base=6, seed=0):
    r = np.random.default_rng(seed)
    acc = np.zeros((h, w), np.float32)
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        gh, gw = base * 2 ** o, int(base * 2 ** o * w / h) + 1
        g = r.random((gh, gw)).astype(np.float32)
        img = Image.fromarray((g * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
        acc += amp * (np.asarray(img, np.float32) / 255.0 - 0.5)
        tot += amp
        amp *= 0.5
    return acc / tot


def path_poly(ctx, arr, close=True):
    ctx.move_to(*arr[0])
    for p in arr[1:]:
        ctx.line_to(*p)
    if close:
        ctx.close_path()


def new_surface(w=PW, h=PH):
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, w, h)
    ctx = cairo.Context(surf)
    ctx.scale(S, S)
    ctx.set_line_cap(cairo.LINE_CAP_ROUND)
    ctx.set_line_join(cairo.LINE_JOIN_ROUND)
    return surf, ctx


def surf_rgba(surf):
    surf.flush()
    buf = np.frombuffer(surf.get_data(), np.uint8).reshape(surf.get_height(), surf.get_width(), 4)
    b, g, r, a = [buf[..., i].astype(np.float32) / 255.0 for i in range(4)]
    return np.stack([r, g, b], -1), a  # premultiplied rgb, alpha


# маска моря
ms, mc = new_surface()
mc.set_source_rgb(1, 1, 1)
path_poly(mc, np.vstack([coast, [[W + 5, H + 5], [-5, H + 5]]]))
mc.fill()
mc.set_operator(cairo.OPERATOR_CLEAR)
path_poly(mc, crimea)
mc.fill()
_, sea_mask = surf_rgba(ms)
sea_mask = np.asarray(Image.fromarray((sea_mask * 255).astype(np.uint8)).filter(
    __import__("PIL.ImageFilter", fromlist=["GaussianBlur"]).GaussianBlur(1.2)), np.float32) / 255.0

n1 = fbm(PH, PW, 6, 4, 11)
n2 = fbm(PH, PW, 3, 30, 12)
stains = fbm(PH, PW, 3, 3, 13)
grain = rng.normal(0, 1, (PH, PW)).astype(np.float32)

land = np.empty((PH, PW, 3), np.float32)
land_base = np.array([214, 196, 150], np.float32) / 255
for i in range(3):
    land[..., i] = land_base[i] + n1 * 0.10 + n2 * 0.035 + grain * 0.012
# плями старості
stain = np.clip(stains * 3.0 - 0.35, 0, 1)[..., None]
land = land * (1 - 0.18 * stain) + np.array([0.55, 0.42, 0.25]) * 0.18 * stain

sea = np.empty_like(land)
sea_base = np.array([150, 168, 156], np.float32) / 255
for i in range(3):
    sea[..., i] = sea_base[i] + n1 * 0.07 + n2 * 0.025 + grain * 0.01

# глибина моря — темніше далі від берега
yy = np.linspace(0, 1, PH, dtype=np.float32)[:, None]
sea *= (1.0 - 0.12 * np.clip((yy - 0.82) * 6, 0, 1))[..., None]

img = land * (1 - sea_mask[..., None]) + sea * sea_mask[..., None]

# віньєтка
xx = np.linspace(-1, 1, PW, dtype=np.float32)[None, :]
yv = np.linspace(-1, 1, PH, dtype=np.float32)[:, None]
vig = np.clip((xx ** 2 * 0.7 + yv ** 2 * 0.9) - 0.35, 0, 1) ** 1.3
img = img * (1 - 0.45 * vig[..., None]) + np.array([0.33, 0.22, 0.12]) * 0.45 * vig[..., None]

# ---------------- векторні шари (чорнило) ----------------
surf, ctx = new_surface()


def stroke_path(arr, width, rgb, alpha, close=False):
    ctx.set_source_rgba(*rgb, alpha)
    ctx.set_line_width(width)
    path_poly(ctx, arr, close)
    ctx.stroke()


# брижі вздовж узбережжя (лише в морі)
ctx.save()
ctx.set_fill_rule(cairo.FILL_RULE_EVEN_ODD)
path_poly(ctx, np.vstack([coast, [[W + 5, H + 5], [-5, H + 5]]]))
path_poly(ctx, crimea)
ctx.clip()
_probe = offset(coast, 5)[len(coast) // 2]
_sgn = 1 if _probe[1] > coast[len(coast) // 2][1] else -1
_cprobe = offset(crimea, 5)[0]
_csgn = 1 if np.hypot(*(_cprobe - crimea.mean(0))) > np.hypot(*(crimea[0] - crimea.mean(0))) else -1
for k, (d, a) in enumerate([(5, 0.45), (10, 0.30), (16, 0.20), (23, 0.12)]):
    stroke_path(offset(coast, _sgn * d), 0.8, INK_BLUE, a)
    stroke_path(offset(crimea, _csgn * d), 0.8, INK_BLUE, a, close=True)
ctx.restore()

# хвильки у відкритому морі
r2 = np.random.default_rng(7)
for _ in range(70):
    x, y = r2.uniform(20, 880), r2.uniform(600, 672)
    # лише там, де море і не біля Криму
    if sea_mask[min(PH - 1, int(y * S)), min(PW - 1, int(x * S))] < 0.99:
        continue
    if 585 < x < 905 and y > 585:
        continue
    ctx.set_source_rgba(*INK_BLUE, 0.35)
    ctx.set_line_width(0.8)
    ctx.move_to(x, y)
    ctx.curve_to(x + 3, y - 2.5, x + 5, y - 2.5, x + 8, y)
    ctx.curve_to(x + 11, y + 2.5, x + 13, y + 2.5, x + 16, y)
    ctx.stroke()

# берегова лінія
stroke_path(coast, 1.8, INK, 0.85)
stroke_path(crimea, 1.8, INK, 0.85, close=True)


# ріки: товщають до гирла
def river(arr, w0, w1):
    n = len(arr)
    for i in range(n - 1):
        t = i / (n - 1)
        ctx.set_source_rgba(*INK_BLUE, 0.85)
        ctx.set_line_width(w0 + (w1 - w0) * t)
        ctx.move_to(*arr[i])
        ctx.line_to(*arr[i + 1])
        ctx.stroke()


river(dnipro, 1.6, 4.2)
river(dnister, 1.2, 3.0)
river(buh, 1.0, 2.6)


def near_town(x, y, r=38):
    return any(math.hypot(x - tx, y - ty) < r for tx, ty in TOWNS.values())


def near_river(x, y, r=10):
    for arr in (dnipro, dnister, buh):
        if np.min(np.hypot(arr[:, 0] - x, arr[:, 1] - y)) < r:
            return True
    return False


def on_land(x, y):
    xi, yi = int(np.clip(x * S, 0, PW - 1)), int(np.clip(y * S, 0, PH - 1))
    return sea_mask[yi, xi] < 0.05


# ліси на півночі
r3 = np.random.default_rng(21)
trees = []
for _ in range(900):
    x, y = r3.uniform(15, 885), r3.uniform(15, 300)
    lim = 120 + 120 * (1 - x / 900) + 40 * math.sin(x / 70)
    if y > lim or near_town(x, y, 40) or near_river(x, y, 9):
        continue
    if 760 < x and y < 140:  # місце під компас
        continue
    if (280 < x < 390 and 40 < y < 72) or (40 < x < 140 and 240 < y < 272):  # написи
        continue
    if r3.random() < 0.55:
        trees.append((x, y))
trees.sort(key=lambda p: p[1])
for x, y in trees:
    s = r3.uniform(4.0, 6.0)
    ctx.set_source_rgba(0.38, 0.40, 0.24, 0.55)
    ctx.arc(x, y - s, s * 0.85, 0, 2 * math.pi)
    ctx.fill()
    ctx.set_source_rgba(*INK, 0.7)
    ctx.set_line_width(0.7)
    ctx.arc(x, y - s, s * 0.85, math.pi * 0.95, math.pi * 2.05)
    ctx.stroke()
    ctx.move_to(x, y - s * 0.3)
    ctx.line_to(x, y + 1.5)
    ctx.stroke()

# трава степу
r4 = np.random.default_rng(31)
for _ in range(650):
    x, y = r4.uniform(10, 890), r4.uniform(150, 600)
    if not on_land(x, y + 6) or near_town(x, y, 30) or near_river(x, y, 6):
        continue
    if any(abs(x - tx) < 3 and abs(y - ty) < 3 for tx, ty in trees):
        continue
    ctx.set_source_rgba(*INK, 0.30)
    ctx.set_line_width(0.6)
    for dx, h in ((-1.6, 3.2), (0, 4.5), (1.6, 3.0)):
        ctx.move_to(x + dx * 0.3, y)
        ctx.line_to(x + dx, y - h)
    ctx.stroke()

# кургани
r5 = np.random.default_rng(41)
for _ in range(22):
    x, y = r5.uniform(260, 860), r5.uniform(280, 520)
    if not on_land(x, y + 8) or near_town(x, y, 45) or near_river(x, y, 12):
        continue
    ctx.set_source_rgba(0.45, 0.35, 0.20, 0.30)
    ctx.arc(x, y, 5.5, math.pi, 2 * math.pi)
    ctx.close_path()
    ctx.fill()
    ctx.set_source_rgba(*INK, 0.6)
    ctx.set_line_width(0.8)
    ctx.arc(x, y, 5.5, math.pi, 2 * math.pi)
    ctx.stroke()
    for k in range(3):
        ctx.move_to(x + 1 + k * 1.4, y - 3.5 + k * 1.1)
        ctx.line_to(x + 1 + k * 1.4, y)
    ctx.stroke()

# Кримські гори
for i in range(9):
    x = 670 + i * 22 + (i % 2) * 6
    y = 660 - (i % 3) * 3 - (4 if 2 < i < 7 else 0)
    h = 10 + (i % 3) * 3
    ctx.set_source_rgba(0.45, 0.36, 0.22, 0.35)
    ctx.move_to(x - 9, y)
    ctx.line_to(x, y - h)
    ctx.line_to(x + 9, y)
    ctx.close_path()
    ctx.fill()
    ctx.set_source_rgba(*INK, 0.7)
    ctx.set_line_width(0.9)
    ctx.move_to(x - 9, y)
    ctx.line_to(x, y - h)
    ctx.line_to(x + 9, y)
    ctx.stroke()
    ctx.set_line_width(0.5)
    for k in range(3):
        ctx.move_to(x + 1.5 + k * 2, y - h + 3 + k * 2.4)
        ctx.line_to(x + 1.5 + k * 2, y)
    ctx.stroke()


# написи
def text(s, x, y, size, alpha=0.6, italic=True, spacing=0.0, rgb=INK, angle=0.0, bold=False):
    ctx.save()
    ctx.select_font_face("Lora", cairo.FONT_SLANT_ITALIC if italic else cairo.FONT_SLANT_NORMAL,
                         cairo.FONT_WEIGHT_BOLD if bold else cairo.FONT_WEIGHT_NORMAL)
    ctx.set_font_size(size)
    ctx.translate(x, y)
    ctx.rotate(angle)
    widths = [ctx.text_extents(ch)[4] for ch in s]
    total = sum(widths) + spacing * (len(s) - 1)
    cx = -total / 2
    ctx.set_source_rgba(*rgb, alpha)
    for ch, w in zip(s, widths):
        ctx.move_to(cx, 0)
        ctx.show_text(ch)
        cx += w + spacing
    ctx.restore()


text("ДИКЕ ПОЛЕ", 420, 440, 34, 0.30, spacing=9)
text("Чорне море", 420, 652, 20, 0.55, rgb=INK_BLUE, spacing=4)
text("Азовське море", 810, 571, 10, 0.5, rgb=INK_BLUE, spacing=1.5)
text("Крим", 745, 628, 15, 0.45, spacing=3)
text("Дніпро", 478, 290, 12, 0.7, rgb=INK_BLUE, angle=0.45)
text("Дністер", 52, 470, 11, 0.7, rgb=INK_BLUE, angle=1.15)
text("Бог", 222, 420, 11, 0.7, rgb=INK_BLUE, angle=1.05)
text("Поділля", 90, 262, 13, 0.35, spacing=3)
text("Полісся", 335, 62, 13, 0.35, spacing=3)

# компас
ctx.new_path()
cx0, cy0, R = 842, 78, 30
ctx.set_source_rgba(*INK, 0.55)
ctx.set_line_width(0.8)
ctx.arc(cx0, cy0, R * 0.62, 0, 2 * math.pi)
ctx.stroke()
ctx.arc(cx0, cy0, R * 0.68, 0, 2 * math.pi)
ctx.stroke()
for k in range(8):
    a = k * math.pi / 4 - math.pi / 2
    l = R if k % 2 == 0 else R * 0.55
    w = 5 if k % 2 == 0 else 3
    tip = (cx0 + math.cos(a) * l, cy0 + math.sin(a) * l)
    left = (cx0 + math.cos(a - math.pi / 2) * w, cy0 + math.sin(a - math.pi / 2) * w)
    right = (cx0 + math.cos(a + math.pi / 2) * w, cy0 + math.sin(a + math.pi / 2) * w)
    ctx.set_source_rgba(0.62, 0.20, 0.15, 0.75) if k == 0 else ctx.set_source_rgba(*INK, 0.55)
    ctx.move_to(*tip); ctx.line_to(*left); ctx.line_to(cx0, cy0); ctx.close_path(); ctx.fill()
    ctx.set_source_rgba(0.85, 0.78, 0.6, 0.8)
    ctx.move_to(*tip); ctx.line_to(*right); ctx.line_to(cx0, cy0); ctx.close_path(); ctx.fill()
    ctx.set_source_rgba(*INK, 0.7)
    ctx.move_to(*left); ctx.line_to(*tip); ctx.line_to(*right); ctx.stroke()
text("Пн", cx0, cy0 - R - 5, 10, 0.7, italic=False, bold=True)

# рамка
ctx.set_source_rgba(*INK, 0.75)
ctx.set_line_width(2.2)
ctx.rectangle(5, 5, W - 10, H - 10)
ctx.stroke()
ctx.set_line_width(0.8)
ctx.rectangle(10, 10, W - 20, H - 20)
ctx.stroke()

ov_rgb, ov_a = surf_rgba(surf)
img = img * (1 - ov_a[..., None]) + ov_rgb
img = np.clip(img, 0, 1)
Image.fromarray((img * 255).astype(np.uint8)).save(os.path.join(OUT, "map_bg.png"))
print("map_bg.png")


# ---------------- іконки міст ----------------
def icon(name, draw):
    sz = 128
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, sz, sz)
    c = cairo.Context(s)
    c.set_line_join(cairo.LINE_JOIN_ROUND)
    c.set_line_cap(cairo.LINE_CAP_ROUND)
    # тінь-пляма під іконкою
    c.save()
    c.translate(64, 108)
    c.scale(1, 0.28)
    c.set_source_rgba(0.25, 0.17, 0.08, 0.28)
    c.arc(0, 0, 50, 0, 2 * math.pi)
    c.fill()
    c.restore()
    draw(c)
    s.write_to_png(os.path.join(OUT, f"icon_{name}.png"))
    print(f"icon_{name}.png")


WALL = (0.90, 0.84, 0.70)
WALL_SH = (0.74, 0.65, 0.48)
ROOF = (0.55, 0.28, 0.20)
DOME = (0.82, 0.64, 0.25)
LW = 3.0


def shape(c, pts, fill, lw=LW):
    c.move_to(*pts[0])
    for p in pts[1:]:
        c.line_to(*p)
    c.close_path()
    c.set_source_rgb(*fill)
    c.fill_preserve()
    c.set_source_rgb(*INK)
    c.set_line_width(lw)
    c.stroke()


def crenel_wall(c, x0, x1, y_top, y_bot, merlon=10):
    pts = [(x0, y_bot), (x0, y_top)]
    x = x0
    up = True
    while x < x1 - 1:
        nx = min(x1, x + merlon)
        if up:
            pts += [(x, y_top - 7), (nx, y_top - 7)]
        else:
            pts += [(x, y_top), (nx, y_top)]
        up = not up
        x = nx
    pts += [(x1, y_top), (x1, y_bot)]
    shape(c, pts, WALL)
    c.set_source_rgba(*WALL_SH, 0.9)
    c.rectangle(x0 + 2, y_bot - 9, x1 - x0 - 4, 7)
    c.fill()


def draw_city(c):
    # дві церкви з банями + мур
    for x, h, w in ((40, 46, 22), (82, 56, 24)):
        shape(c, [(x - w / 2, 96), (x - w / 2, 96 - h), (x + w / 2, 96 - h), (x + w / 2, 96)], WALL)
        # баня
        c.move_to(x - w / 2 - 2, 96 - h)
        c.curve_to(x - w / 2 - 4, 96 - h - 16, x - 2, 96 - h - 18, x, 96 - h - 28)
        c.curve_to(x + 2, 96 - h - 18, x + w / 2 + 4, 96 - h - 16, x + w / 2 + 2, 96 - h)
        c.close_path()
        c.set_source_rgb(*DOME)
        c.fill_preserve()
        c.set_source_rgb(*INK)
        c.set_line_width(LW)
        c.stroke()
        c.move_to(x, 96 - h - 28); c.line_to(x, 96 - h - 38)
        c.move_to(x - 5, 96 - h - 34); c.line_to(x + 5, 96 - h - 34)
        c.stroke()
        c.set_source_rgb(*INK)
        c.rectangle(x - 3, 96 - h + 10, 6, 10)
        c.fill()
    crenel_wall(c, 16, 112, 78, 106)
    c.set_source_rgb(*INK)
    c.move_to(56, 106); c.line_to(56, 92); c.arc(64, 92, 8, math.pi, 2 * math.pi); c.line_to(72, 106)
    c.close_path(); c.fill()


def draw_fortress(c):
    # мінарет
    shape(c, [(86, 100), (86, 34), (98, 34), (98, 100)], WALL)
    shape(c, [(82, 34), (92, 12), (102, 34)], ROOF)
    shape(c, [(83, 52), (101, 52), (101, 58), (83, 58)], WALL_SH, 2.2)
    # півмісяць
    c.set_source_rgb(*DOME)
    c.arc(92, 6, 6, 0, 2 * math.pi)
    c.fill()
    c.set_source_rgba(0, 0, 0, 0)
    c.set_operator(cairo.OPERATOR_CLEAR)
    c.arc(95, 4.5, 5, 0, 2 * math.pi)
    c.fill()
    c.set_operator(cairo.OPERATOR_OVER)
    # головна вежа
    shape(c, [(26, 104), (26, 46), (64, 46), (64, 104)], WALL)
    crenel_wall(c, 22, 68, 46, 54, 8)
    c.set_source_rgb(*INK)
    for x in (36, 50):
        c.rectangle(x, 62, 5, 11)
    c.fill()
    crenel_wall(c, 10, 118, 84, 108, 9)
    c.set_source_rgb(*INK)
    c.move_to(48, 108); c.line_to(48, 98); c.arc(56, 98, 8, math.pi, 2 * math.pi); c.line_to(64, 108)
    c.close_path(); c.fill()


def draw_sich(c):
    # церква всередині
    shape(c, [(52, 72), (52, 46), (76, 46), (76, 72)], WALL)
    c.move_to(50, 46)
    c.curve_to(48, 32, 62, 30, 64, 20)
    c.curve_to(66, 30, 80, 32, 78, 46)
    c.close_path()
    c.set_source_rgb(*DOME); c.fill_preserve()
    c.set_source_rgb(*INK); c.set_line_width(LW); c.stroke()
    c.move_to(64, 20); c.line_to(64, 10); c.move_to(59, 14); c.line_to(69, 14); c.stroke()
    # прапор
    c.set_line_width(2.5)
    c.move_to(98, 70); c.line_to(98, 22); c.stroke()
    shape(c, [(98, 22), (122, 28), (98, 36)], (0.70, 0.20, 0.18), 2.0)
    # частокіл
    for i, x in enumerate(range(10, 120, 9)):
        top = 66 + (3 if i % 2 else 0)
        shape(c, [(x, 106), (x, top + 6), (x + 4, top), (x + 8, top + 6), (x + 8, 106)],
              (0.66, 0.50, 0.32) if i % 2 else (0.74, 0.58, 0.38), 2.2)
    c.set_source_rgb(*INK)
    c.set_line_width(2.5)
    c.move_to(8, 86); c.line_to(120, 86); c.stroke()
    c.rectangle(54, 90, 20, 16)
    c.fill()


icon("city", draw_city)
icon("fortress", draw_fortress)
icon("sich", draw_sich)
