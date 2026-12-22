"""Спрайти для 3D-бою (як у першому Shogun: пласкі фігури, повернуті до камери).

assets/battle/units.png   — атлас 6×3 кадрів 64×112: рядки — козак, наймит, яничар;
                            кадри — стоїть, крок 1, крок 2, удар, присів і заряджає, цілиться. Одяг пофарбований «ключем»
                            (пурпур (v,0,v)) — шейдер замінює його кольором ватаги.
assets/battle/corpses.png — 3 полеглі (по рядку), 112×64 кожен.
assets/battle/tuft.png    — пучок трави, assets/battle/blob.png — тінь під ногами.
"""
import math
import os

import cairocffi as cairo

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "battle")
FW, FH = 64, 112
INK = (0.16, 0.11, 0.07)
SKIN = (0.89, 0.73, 0.58)


def key(v=0.75):
    return (v, 0.0, v)


def rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))


def poly(c, pts, fill, line=INK, w=1.6):
    c.move_to(*pts[0])
    for p in pts[1:]:
        c.line_to(*p)
    c.close_path()
    c.set_source_rgb(*fill)
    c.fill_preserve()
    c.set_source_rgb(*line)
    c.set_line_width(w)
    c.stroke()


def line(c, a, b, col, w):
    c.move_to(*a)
    c.line_to(*b)
    c.set_source_rgb(*col)
    c.set_line_width(w)
    c.set_line_cap(cairo.LINE_CAP_ROUND)
    c.stroke()


def circle(c, x, y, r, fill, stroke=INK, w=1.4):
    c.arc(x, y, r, 0, math.tau)
    c.set_source_rgb(*fill)
    c.fill_preserve()
    c.set_source_rgb(*stroke)
    c.set_line_width(w)
    c.stroke()


def legs(c, frame, trousers, boots, wide=True):
    # стегна від пояса, ступні — залежно від кадру
    hip = (32, 74)
    if frame == 1:
        fa, fb = (22, 108), (42, 106)
    elif frame == 2:
        fa, fb = (40, 108), (25, 106)
    elif frame == 3:
        fa, fb = (21, 108), (44, 108)
    else:
        fa, fb = (27, 108), (37, 108)
    for f in (fb, fa):
        knee = ((hip[0] + f[0]) / 2 + (3 if wide else 1), (hip[1] + f[1]) / 2)
        if wide:
            poly(c, [(hip[0] - 7, hip[1]), (hip[0] + 7, hip[1]), (knee[0] + 7, knee[1]), (f[0] + 4, f[1] - 9),
                     (f[0] - 4, f[1] - 9), (knee[0] - 7, knee[1])], trousers)
        else:
            line(c, hip, knee, trousers, 7)
            line(c, knee, (f[0], f[1] - 6), trousers, 6)
        poly(c, [(f[0] - 4, f[1] - 10), (f[0] + 3, f[1] - 10), (f[0] + 8, f[1]), (f[0] - 5, f[1])], boots)


KNEEL, AIM = 4, 5
KNEEL_DROP = 24      # на скільки опускається тулуб, коли боєць присідає


def kneel_legs(c, trousers, boots):
    # права нога — коліно на землі, ліва — зігнута вперед
    hip = (32, 74 + KNEEL_DROP)
    poly(c, [(hip[0] - 7, hip[1] - 3), (hip[0] + 2, hip[1] - 3), (20, 104), (12, 108), (8, 103)], trousers)
    poly(c, [(8, 101), (14, 100), (13, 109), (3, 109)], boots)
    poly(c, [(hip[0] - 2, hip[1] - 3), (hip[0] + 8, hip[1] - 3), (46, 96), (46, 106), (38, 106), (38, 98)], trousers)
    poly(c, [(37, 99), (46, 99), (50, 109), (36, 109)], boots)


def musket_upright(c):
    # рушниця стоїть прикладом на землі, боєць забиває шомпол
    line(c, (44, 109), (46, 52), (0.33, 0.22, 0.12), 3.2)
    line(c, (46, 56), (47, 44), (0.45, 0.45, 0.48), 2.0)
    line(c, (49, 40), (49, 60), (0.7, 0.7, 0.72), 1.0)


def musket_aim(c):
    # рушниця при плечі, дуло вперед і трохи вгору
    line(c, (30, 50), (58, 38), (0.33, 0.22, 0.12), 3.4)
    line(c, (54, 40), (63, 36), (0.45, 0.45, 0.48), 2.0)


def arms_alt(c, arms, k):
    """Руки для нових поз. Повертає True, якщо намалював."""
    if arms == "aim":
        line(c, (38, 44), (44, 46), key(k), 5)
        line(c, (26, 44), (36, 48), key(k), 5)
        return True
    if arms == "reload":
        line(c, (38, 44), (44, 38), key(k), 5)
        line(c, (26, 44), (40, 50), key(k), 5)
        return True
    return False


def musket_shoulder(c):
    line(c, (22, 76), (48, 18), (0.33, 0.22, 0.12), 3.2)
    line(c, (44, 26), (50, 12), (0.45, 0.45, 0.48), 2.0)


def sabre_up(c, x, y):
    line(c, (x, y), (x + 14, y - 26), (0.85, 0.86, 0.88), 2.4)
    line(c, (x - 3, y + 2), (x + 4, y - 3), (0.55, 0.42, 0.18), 3)


def kozak(c, frame):
    if frame == KNEEL:
        kneel_legs(c, rgb("#33407a"), rgb("#7a3a1e"))
        c.save()
        c.translate(0, KNEEL_DROP)
        kozak_upper(c, 0, "reload")
        c.restore()
        musket_upright(c)
        return
    legs(c, 0 if frame == AIM else frame, rgb("#33407a"), rgb("#7a3a1e"))
    if frame == AIM:
        kozak_upper(c, 0, "aim")
        musket_aim(c)
        return
    if frame != 3:
        musket_shoulder(c)
    kozak_upper(c, frame)


def kozak_upper(c, frame, arms=""):
    # жупан (ключ), трохи розкльошений
    poly(c, [(24, 38), (40, 38), (45, 80), (19, 80)], key(0.8))
    line(c, (32, 40), (32, 78), key(0.55), 1.4)
    poly(c, [(21, 56), (43, 56), (43, 61), (21, 61)], rgb("#b02a2a"), w=1.0)
    # руки
    if arms_alt(c, arms, 0.7):
        pass
    elif frame == 3:
        line(c, (38, 44), (48, 34), key(0.7), 5)
        sabre_up(c, 48, 33)
        line(c, (26, 44), (22, 60), key(0.7), 5)
    else:
        line(c, (38, 44), (40, 62), key(0.7), 5)
        line(c, (26, 44), (24, 62), key(0.7), 5)
    # голова: чуб-оселедець, вуса
    circle(c, 33, 28, 8.5, SKIN)
    c.move_to(31, 19)
    c.curve_to(26, 12, 20, 16, 22, 24)
    c.set_source_rgb(0.18, 0.12, 0.08)
    c.set_line_width(2.6)
    c.stroke()
    line(c, (36, 31), (42, 38), (0.25, 0.17, 0.1), 2.2)
    line(c, (35, 31), (29, 38), (0.25, 0.17, 0.1), 2.0)
    circle(c, 37, 26, 1.1, INK, INK, 0.5)


def naimyt(c, frame):
    if frame == KNEEL:
        kneel_legs(c, rgb("#a8a090"), rgb("#5a4028"))
        c.save()
        c.translate(0, KNEEL_DROP)
        naimyt_upper(c, 0, "reload")
        c.restore()
        musket_upright(c)
        return
    legs(c, 0 if frame == AIM else frame, rgb("#a8a090"), rgb("#5a4028"), wide=False)
    if frame == AIM:
        naimyt_upper(c, 0, "aim")
        musket_aim(c)
        return
    if frame != 3:
        musket_shoulder(c)
    naimyt_upper(c, frame)


def naimyt_upper(c, frame, arms=""):
    poly(c, [(24, 38), (40, 38), (43, 72), (21, 72)], key(0.9))
    poly(c, [(21, 64), (43, 64), (43, 68), (21, 68)], rgb("#6a5a3a"), w=1.0)
    if arms_alt(c, arms, 0.8):
        pass
    elif frame == 3:
        line(c, (38, 44), (48, 34), key(0.8), 5)
        sabre_up(c, 48, 33)
        line(c, (26, 44), (24, 62), key(0.8), 5)
    else:
        line(c, (38, 44), (40, 62), key(0.8), 5)
        line(c, (26, 44), (24, 62), key(0.8), 5)
    circle(c, 33, 28, 8.5, SKIN)
    # бриль
    poly(c, [(19, 23), (47, 23), (44, 20), (22, 20)], rgb("#d9b86a"), w=1.2)
    poly(c, [(26, 20), (40, 20), (38, 13), (28, 13)], rgb("#d9b86a"), w=1.2)
    line(c, (36, 31), (41, 34), (0.3, 0.2, 0.12), 1.8)


def janissary(c, frame):
    if frame == KNEEL:
        kneel_legs(c, rgb("#6a2a2a"), rgb("#c8a040"))
        c.save()
        c.translate(0, KNEEL_DROP)
        janissary_upper(c, 0, "reload")
        c.restore()
        musket_upright(c)
        return
    legs(c, 0 if frame == AIM else frame, rgb("#6a2a2a"), rgb("#c8a040"), wide=False)
    if frame == AIM:
        janissary_upper(c, 0, "aim")
        musket_aim(c)
        return
    if frame != 3:
        musket_shoulder(c)
    janissary_upper(c, frame)


def janissary_upper(c, frame, arms=""):
    # довгий каптан (ключ)
    poly(c, [(24, 38), (40, 38), (46, 96), (18, 96)], key(0.8))
    line(c, (32, 40), (32, 94), key(0.55), 1.4)
    poly(c, [(22, 56), (42, 56), (42, 61), (22, 61)], rgb("#d4a017"), w=1.0)
    if arms_alt(c, arms, 0.7):
        pass
    elif frame == 3:
        line(c, (38, 44), (48, 34), key(0.7), 5)
        sabre_up(c, 48, 33)
        line(c, (26, 44), (24, 62), key(0.7), 5)
    else:
        line(c, (38, 44), (40, 62), key(0.7), 5)
        line(c, (26, 44), (24, 62), key(0.7), 5)
    circle(c, 33, 29, 8.0, rgb("#d6ab84"))
    line(c, (36, 32), (42, 36), (0.2, 0.14, 0.08), 2.0)
    # високий білий берк, що звисає назад
    poly(c, [(25, 24), (41, 24), (38, 6), (31, 2), (14, 22), (20, 26)], rgb("#f2eee4"), w=1.4)
    poly(c, [(25, 24), (41, 24), (41, 27), (25, 27)], rgb("#d4a017"), w=1.0)


DRAW = [kozak, naimyt, janissary]


def units():
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, FW * 6, FH * 3)
    for row, fn in enumerate(DRAW):
        for f in range(6):
            c = cairo.Context(surf)
            c.translate(f * FW, row * FH)
            c.rectangle(0, 0, FW, FH)
            c.clip()
            fn(c, f)
    surf.write_to_png(os.path.join(OUT, "units.png"))


def corpses():
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, FH, FW * 3)
    for row, fn in enumerate(DRAW):
        c = cairo.Context(surf)
        c.translate(0, row * FW)
        c.rectangle(0, 0, FH, FW)
        c.clip()
        # лежить: поворот на 90°, ноги ліворуч
        c.translate(FH, 0)
        c.rotate(math.pi / 2)
        fn(c, 0)
    surf.write_to_png(os.path.join(OUT, "corpses.png"))


def tuft():
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, 32, 32)
    c = cairo.Context(surf)
    for i, (x, h, lean) in enumerate([(10, 18, -5), (14, 26, -2), (16, 22, 3), (19, 28, 5), (23, 16, 7), (12, 14, -8)]):
        c.move_to(x, 32)
        c.curve_to(x, 32 - h * 0.5, x + lean * 0.5, 32 - h * 0.8, x + lean, 32 - h)
        c.set_source_rgb(0.52 + i * 0.03, 0.47 + i * 0.02, 0.24)
        c.set_line_width(1.8)
        c.stroke()
    surf.write_to_png(os.path.join(OUT, "tuft.png"))


def blob():
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, 32, 32)
    c = cairo.Context(surf)
    g = cairo.RadialGradient(16, 16, 0, 16, 16, 16)
    g.add_color_stop_rgba(0, 0.1, 0.07, 0.03, 0.55)
    g.add_color_stop_rgba(1, 0.1, 0.07, 0.03, 0.0)
    c.set_source(g)
    c.paint()
    surf.write_to_png(os.path.join(OUT, "blob.png"))


def hero(c, frame):
    kozak(c, frame)
    # кучма з червоним шликом і пером — господар
    poly(c, [(23, 23), (43, 23), (42, 12), (24, 12)], rgb("#3a2a1e"), w=1.4)
    poly(c, [(24, 13), (42, 13), (47, 8), (30, 6)], rgb("#b02a2a"), w=1.2)
    line(c, (40, 12), (50, 0), rgb("#f2eee4"), 2.2)


def cards():
    """Портрети для карток ватаг: козак, наймит, господар (по 96×96)."""
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, 96 * 3, 96)
    for i, fn in enumerate([kozak, naimyt, hero]):
        c = cairo.Context(surf)
        c.translate(i * 96, 0)
        c.rectangle(0, 0, 96, 96)
        c.clip()
        c.translate(48 - 33 * 2.0, 52 - 28 * 2.0)
        c.scale(2.0, 2.0)
        fn(c, 0)
    surf.write_to_png(os.path.join(OUT, "cards.png"))


# ---------- вершники ----------
RW, RH = 128, 128


def horse(c, frame, coat, mane):
    # кінь у профіль, голова праворуч; ноги за кадром
    body = [(30, 70), (88, 66), (96, 74), (92, 88), (34, 90), (26, 82)]
    gal = {0: [(-2, 0), (2, 0), (-2, 0), (2, 0)], 1: [(-10, -4), (6, 2), (-6, 2), (10, -4)],
           2: [(6, 2), (-10, -4), (10, -4), (-6, 2)], 3: [(-4, -8), (4, -2), (-2, 0), (8, -10)]}[frame]
    for i, (lx, top) in enumerate([(36, 86), (46, 88), (80, 86), (88, 84)]):
        dx, dy = gal[i]
        line(c, (lx, top), (lx + dx, 118 + dy), INK, 5.2)
        line(c, (lx, top), (lx + dx, 117 + dy), coat, 3.6)
    poly(c, body, coat)
    # шия й голова
    head_up = -6 if frame == 3 else 0
    poly(c, [(84, 70), (96, 46 + head_up), (106, 44 + head_up), (114, 56 + head_up), (108, 60 + head_up), (98, 58 + head_up), (94, 76)], coat)
    line(c, (86, 66), (98, 46 + head_up), mane, 3.0)
    # хвіст
    line(c, (28, 72), (16, 92 - (6 if frame in (1, 2) else 0)), mane, 4.0)
    circle(c, 106, 50 + head_up, 1.2, INK, INK, 0.5)


def rider_kozak(c, frame):
    horse(c, frame, rgb("#6a4a2e"), rgb("#2a1a10"))
    # вершник: жупан (ключ), шаровари, чоботи
    poly(c, [(54, 70), (64, 70), (66, 86), (58, 94), (52, 86)], rgb("#33407a"))
    poly(c, [(50, 40), (66, 40), (68, 70), (48, 70)], key(0.8))
    poly(c, [(48, 58), (68, 58), (68, 62), (48, 62)], rgb("#b02a2a"), w=1.0)
    if frame == 3:
        line(c, (64, 46), (76, 34), key(0.7), 5)
        line(c, (76, 34), (92, 14), (0.85, 0.86, 0.88), 2.6)
    else:
        line(c, (64, 46), (74, 60), key(0.7), 5)
        line(c, (74, 60), (82, 40), (0.85, 0.86, 0.88), 2.2)
    circle(c, 58, 30, 8, SKIN)
    c.move_to(56, 21)
    c.curve_to(51, 14, 45, 18, 47, 26)
    c.set_source_rgb(0.18, 0.12, 0.08)
    c.set_line_width(2.4)
    c.stroke()
    line(c, (61, 33), (66, 39), (0.25, 0.17, 0.1), 2.0)


def rider_tatar(c, frame, coat_col, horse_col, light=False):
    horse(c, frame, horse_col, rgb("#1e140c"))
    poly(c, [(54, 70), (64, 70), (66, 86), (58, 94), (52, 86)], rgb("#5a4a2a"))
    poly(c, [(50, 40), (66, 40), (68, 70), (48, 70)], coat_col)
    if frame == 3:
        line(c, (64, 46), (76, 34), coat_col, 5)
        c.move_to(76, 34)
        c.curve_to(84, 24, 90, 22, 96, 18)
        c.set_source_rgb(0.85, 0.86, 0.88)
        c.set_line_width(2.6)
        c.stroke()
    else:
        line(c, (64, 46), (74, 58), coat_col, 5)
        if light:
            # лук за спиною
            c.arc(48, 52, 12, -1.9, 1.2)
            c.set_source_rgb(0.4, 0.28, 0.14)
            c.set_line_width(2.2)
            c.stroke()
    circle(c, 58, 31, 7.5, rgb("#d6ab84"))
    # гостра шапка з хутряним околом
    poly(c, [(50, 27), (66, 27), (60, 10)], rgb("#7a2a1e") if not light else rgb("#5a5030"), w=1.2)
    poly(c, [(49, 25), (67, 25), (67, 29), (49, 29)], rgb("#4a3a2a"), w=1.0)
    line(c, (61, 34), (65, 38), (0.2, 0.14, 0.08), 1.8)


RIDERS = [rider_kozak,
          lambda c, f: rider_tatar(c, f, rgb("#9a2a2a"), rgb("#5a3a22")),
          lambda c, f: rider_tatar(c, f, rgb("#4f6b3a"), rgb("#8a6a48"), True)]


def riders():
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, RW * 4, RH * 3)
    for row, fn in enumerate(RIDERS):
        for f in range(4):
            c = cairo.Context(surf)
            c.translate(f * RW, row * RH)
            c.rectangle(0, 0, RW, RH)
            c.clip()
            fn(c, f)
    surf.write_to_png(os.path.join(OUT, "riders.png"))
    # полеглі: кінь і вершник на боці (кадр 128×64)
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, RW, 64 * 3)
    for row, fn in enumerate(RIDERS):
        c = cairo.Context(surf)
        c.translate(0, row * 64)
        c.rectangle(0, 0, RW, 64)
        c.clip()
        # кінь на боці: ноги витягнуті вбік (у кадрі — догори), без вершника
        cols = [(rgb("#6a4a2e"), rgb("#2a1a10")), (rgb("#5a3a22"), rgb("#1e140c")), (rgb("#8a6a48"), rgb("#1e140c"))][row]
        c.save()
        c.translate(0, 66)
        c.scale(0.92, -0.5)
        horse(c, 1, cols[0], cols[1])
        c.restore()
        # вершник лежить поруч
        cloth = [key(0.8), rgb("#9a2a2a"), rgb("#4f6b3a")][row]
        poly(c, [(70, 46), (100, 44), (102, 54), (70, 56)], cloth)
        circle(c, 108, 50, 5, SKIN)
    surf.write_to_png(os.path.join(OUT, "riders_dead.png"))


def trees():
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, 128, 128)
    for i in range(2):
        c = cairo.Context(surf)
        c.translate(i * 64, 0)
        line(c, (32, 126), (32, 70), rgb("#4a3420"), 6)
        greens = [rgb("#3f5a2a"), rgb("#4f6b33"), rgb("#5e7a3a")]
        blobs = [(32, 58, 22), (20, 70, 15), (44, 70, 15), (32, 36, 18)] if i == 0 else [(32, 50, 24), (32, 28, 16), (22, 66, 14), (42, 64, 14)]
        for k, (x, y, r) in enumerate(blobs):
            circle(c, x, y, r, greens[k % 3], rgb("#2a3a1a"), 1.6)
    surf.write_to_png(os.path.join(OUT, "trees.png"))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    units()
    corpses()
    tuft()
    blob()
    cards()
    riders()
    trees()
    print("ok")
