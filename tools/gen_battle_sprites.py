"""Спрайти для 3D-бою (як у першому Shogun: пласкі фігури, повернуті до камери).

assets/battle/units.png   — атлас 4×3 кадрів 64×112: рядки — козак, наймит, яничар;
                            кадри — стоїть, крок 1, крок 2, удар. Одяг пофарбований «ключем»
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


def musket_shoulder(c):
    line(c, (22, 76), (48, 18), (0.33, 0.22, 0.12), 3.2)
    line(c, (44, 26), (50, 12), (0.45, 0.45, 0.48), 2.0)


def sabre_up(c, x, y):
    line(c, (x, y), (x + 14, y - 26), (0.85, 0.86, 0.88), 2.4)
    line(c, (x - 3, y + 2), (x + 4, y - 3), (0.55, 0.42, 0.18), 3)


def kozak(c, frame):
    legs(c, frame, rgb("#33407a"), rgb("#7a3a1e"))
    if frame != 3:
        musket_shoulder(c)
    # жупан (ключ), трохи розкльошений
    poly(c, [(24, 38), (40, 38), (45, 80), (19, 80)], key(0.8))
    line(c, (32, 40), (32, 78), key(0.55), 1.4)
    poly(c, [(21, 56), (43, 56), (43, 61), (21, 61)], rgb("#b02a2a"), w=1.0)
    # руки
    if frame == 3:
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
    legs(c, frame, rgb("#a8a090"), rgb("#5a4028"), wide=False)
    if frame != 3:
        musket_shoulder(c)
    poly(c, [(24, 38), (40, 38), (43, 72), (21, 72)], key(0.9))
    poly(c, [(21, 64), (43, 64), (43, 68), (21, 68)], rgb("#6a5a3a"), w=1.0)
    if frame == 3:
        line(c, (38, 44), (48, 34), key(0.8), 5)
        sabre_up(c, 48, 33)
    else:
        line(c, (38, 44), (40, 62), key(0.8), 5)
    line(c, (26, 44), (24, 62), key(0.8), 5)
    circle(c, 33, 28, 8.5, SKIN)
    # бриль
    poly(c, [(19, 23), (47, 23), (44, 20), (22, 20)], rgb("#d9b86a"), w=1.2)
    poly(c, [(26, 20), (40, 20), (38, 13), (28, 13)], rgb("#d9b86a"), w=1.2)
    line(c, (36, 31), (41, 34), (0.3, 0.2, 0.12), 1.8)


def janissary(c, frame):
    legs(c, frame, rgb("#6a2a2a"), rgb("#c8a040"), wide=False)
    if frame != 3:
        musket_shoulder(c)
    # довгий каптан (ключ)
    poly(c, [(24, 38), (40, 38), (46, 96), (18, 96)], key(0.8))
    line(c, (32, 40), (32, 94), key(0.55), 1.4)
    poly(c, [(22, 56), (42, 56), (42, 61), (22, 61)], rgb("#d4a017"), w=1.0)
    if frame == 3:
        line(c, (38, 44), (48, 34), key(0.7), 5)
        sabre_up(c, 48, 33)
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
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, FW * 4, FH * 3)
    for row, fn in enumerate(DRAW):
        for f in range(4):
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


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    units()
    corpses()
    tuft()
    blob()
    cards()
    print("ok")
