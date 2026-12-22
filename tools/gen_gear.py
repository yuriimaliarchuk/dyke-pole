"""Лялька для вікна спорядження: тіло козака й окремі шари шапок і зброї на одному полотні 160×240.

assets/gear/doll_body.png        — тіло без шапки; жупан пофарбований «ключем» (пурпур) — шейдер фарбує його кольором жупана.
assets/gear/hat_<id>.png         — шапка (той самий розмір полотна, лягає на голову).
assets/gear/weapon_<id>.png      — зброя (той самий розмір полотна).
assets/gear/coat.png             — маленький жупан для плиток (теж «ключ»).

Свої малюнки можна покласти замість цих файлів: та сама назва, той самий розмір і розташування.
"""
import math
import os

import cairocffi as cairo

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "gear")
W, H = 160, 240
INK = (0.16, 0.11, 0.07)
SKIN = (0.89, 0.73, 0.58)
KEY = (0.75, 0.0, 0.75)
KEY_D = (0.55, 0.0, 0.55)


def rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))


def surf():
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, W, H)
    c = cairo.Context(s)
    c.set_line_join(cairo.LINE_JOIN_ROUND)
    return s, c


def path(c, pts, closed=True):
    c.move_to(*pts[0])
    for p in pts[1:]:
        if len(p) == 6:
            c.curve_to(*p)
        else:
            c.line_to(*p)
    if closed:
        c.close_path()


def shape(c, pts, fill, line=INK, w=2.0):
    path(c, pts)
    c.set_source_rgb(*fill)
    c.fill_preserve()
    c.set_source_rgb(*line)
    c.set_line_width(w)
    c.stroke()


def seg(c, a, b, col, w, cap=cairo.LINE_CAP_ROUND):
    c.move_to(*a)
    c.line_to(*b)
    c.set_source_rgb(*col)
    c.set_line_width(w)
    c.set_line_cap(cap)
    c.stroke()


def oval(c, x, y, rx, ry, fill, line=INK, w=2.0):
    c.save()
    c.translate(x, y)
    c.scale(rx, ry)
    c.arc(0, 0, 1, 0, math.tau)
    c.restore()
    c.set_source_rgb(*fill)
    c.fill_preserve()
    c.set_source_rgb(*line)
    c.set_line_width(w)
    c.stroke()


def save(s, name):
    s.write_to_png(os.path.join(OUT, name))


# ---------- тіло ----------

def body():
    s, c = surf()
    trousers = rgb("#8a2a22")
    boots = rgb("#3a2618")
    # шаровари
    shape(c, [(58, 150), (102, 150), (110, 196), (94, 200), (80, 168), (66, 200), (50, 196)], trousers)
    # чоботи
    shape(c, [(50, 194), (68, 196), (68, 222), (44, 224), (42, 216), (50, 212)], boots)
    shape(c, [(92, 196), (110, 194), (110, 212), (118, 216), (116, 224), (92, 222)], boots)
    # жупан (ключ): довгий, до колін, розріз спереду
    shape(c, [(60, 84), (100, 84), (112, 110), (116, 168), (84, 172), (80, 120), (76, 172), (44, 168), (48, 110)], KEY)
    seg(c, (80, 92), (80, 170), KEY_D, 2.5)
    # рукави
    shape(c, [(60, 86), (48, 110), (40, 142), (50, 146), (58, 118)], KEY)
    shape(c, [(100, 86), (112, 110), (120, 142), (110, 146), (102, 118)], KEY)
    # кисті
    oval(c, 45, 148, 6, 6, SKIN)
    oval(c, 115, 148, 6, 6, SKIN)
    # пояс
    shape(c, [(50, 118), (110, 118), (111, 128), (49, 128)], rgb("#c9a227"))
    seg(c, (96, 128), (100, 146), rgb("#c9a227"), 4)
    # шия й голова
    shape(c, [(72, 74), (88, 74), (88, 88), (72, 88)], SKIN)
    oval(c, 80, 60, 17, 20, SKIN)
    # вуса
    c.set_source_rgb(*rgb("#4a3424"))
    path(c, [(80, 68), (72, 66, 64, 70, 60, 78), (68, 72, 74, 72, 80, 71), (86, 72, 92, 72, 100, 78), (96, 70, 88, 66, 80, 68)])
    c.fill()
    # очі й брови
    for x in (73, 87):
        oval(c, x, 57, 1.8, 2.2, INK, INK, 1)
        seg(c, (x - 5, 51), (x + 4, 50), rgb("#4a3424"), 2)
    save(s, "doll_body.png")


# ---------- шапки (на голову: центр ~(80, 46)) ----------

def hat_shapka():
    s, c = surf()
    shape(c, [(60, 48), (64, 30), (96, 30), (100, 48)], rgb("#3a2a1e"))          # смушевий окіл
    shape(c, [(66, 32), (78, 16), (100, 22), (96, 32)], rgb("#a8342a"))          # шлик
    oval(c, 100, 24, 3, 3, rgb("#c9a227"))
    save(s, "hat_shapka.png")


def hat_kuchma():
    s, c = surf()
    shape(c, [(58, 50), (60, 18), (68, 8, 92, 8, 100, 18), (102, 50)], rgb("#2a1f17"))
    for x in range(62, 100, 6):
        seg(c, (x, 16), (x + 2, 48), rgb("#3e2f24"), 2)
    shape(c, [(70, 12), (84, 2), (98, 10), (92, 16)], rgb("#a8342a"), w=1.6)
    save(s, "hat_kuchma.png")


def hat_misiurka():
    s, c = surf()
    # кольчужна бармиця
    shape(c, [(58, 44), (102, 44), (104, 76), (94, 82), (66, 82), (56, 76)], rgb("#8a8d92"))
    for y in range(50, 80, 6):
        seg(c, (60, y), (100, y), rgb("#6e7176"), 1.4)
    # залізна шапочка
    shape(c, [(60, 46), (62, 34), (70, 22, 90, 22, 98, 34), (100, 46)], rgb("#a7abb0"))
    seg(c, (80, 22), (80, 14), rgb("#6e7176"), 3)
    # обличчя відкрите — виріз
    c.set_operator(cairo.OPERATOR_CLEAR)
    oval(c, 80, 62, 13, 16, (0, 0, 0), (0, 0, 0), 0.1)
    c.set_operator(cairo.OPERATOR_OVER)
    save(s, "hat_misiurka.png")


def hat_pero():
    s, c = surf()
    shape(c, [(60, 48), (64, 30), (96, 30), (100, 48)], rgb("#4a3424"))
    shape(c, [(64, 34), (96, 34), (97, 40), (63, 40)], rgb("#c9a227"), w=1.2)
    # перо
    shape(c, [(90, 32), (110, 0), (114, 4), (96, 34)], rgb("#e9e0c8"), w=1.4)
    seg(c, (93, 33), (112, 2), rgb("#b3a17e"), 1.2)
    save(s, "hat_pero.png")


def hat_bork():
    s, c = surf()
    # високий білий ковпак яничара з «рукавом» назад
    shape(c, [(62, 48), (64, 10), (96, 10), (98, 48)], rgb("#e9e0c8"))
    shape(c, [(94, 14), (120, 30), (118, 60), (104, 40)], rgb("#e9e0c8"), w=1.6)
    shape(c, [(60, 42), (100, 42), (100, 50), (60, 50)], rgb("#c9a227"))
    oval(c, 80, 26, 5, 7, rgb("#c9a227"), w=1.2)
    save(s, "hat_bork.png")


def hat_zolotyi_shlyk():
    s, c = surf()
    shape(c, [(60, 48), (64, 30), (96, 30), (100, 48)], rgb("#2a1f17"))
    shape(c, [(66, 32), (78, 12), (104, 20), (96, 32)], rgb("#d8aa2a"))
    for t in range(3):
        oval(c, 104 - t * 2, 21 + t * 6, 2.5, 2.5, rgb("#fff0a0"), w=1)
    save(s, "hat_zolotyi_shlyk.png")


# ---------- зброя ----------

def weapon_kozacka():
    s, c = surf()
    # рушниця за правим плечем
    seg(c, (118, 70), (106, 200), rgb("#5a3a22"), 7)
    seg(c, (119, 70), (122, 30), rgb("#5c5f64"), 4)
    # шабля при лівому боці
    seg(c, (50, 126), (30, 196), rgb("#c3c6cb"), 4)
    seg(c, (46, 120), (56, 132), rgb("#c9a227"), 4)
    save(s, "weapon_kozacka.png")


def weapon_shablia():
    s, c = surf()
    # шабля в правій руці
    c.set_source_rgb(*rgb("#c3c6cb"))
    path(c, [(115, 146), (124, 110, 128, 80, 126, 50), (132, 78, 130, 112, 120, 148)])
    c.fill_preserve()
    c.set_source_rgb(*INK)
    c.set_line_width(1.6)
    c.stroke()
    seg(c, (108, 146), (124, 150), rgb("#c9a227"), 4)
    # пістоль за поясом
    shape(c, [(56, 116), (74, 114), (76, 120), (62, 124), (58, 132), (52, 130)], rgb("#5a3a22"), w=1.4)
    save(s, "weapon_shablia.png")


def weapon_mushket():
    s, c = surf()
    # довга рушниця в руках
    seg(c, (52, 160), (124, 40), rgb("#5a3a22"), 7)
    seg(c, (124, 40), (140, 12), rgb("#5c5f64"), 4)
    seg(c, (64, 140), (72, 128), rgb("#c9a227"), 5)
    # порохівниця
    oval(c, 104, 134, 6, 9, rgb("#b3a17e"))
    save(s, "weapon_mushket.png")


def weapon_kin():
    s, c = surf()
    # спис із прапорцем
    seg(c, (118, 228), (124, 8), rgb("#6a4a2e"), 4)
    shape(c, [(122, 8), (126, -4), (130, 8), (126, 16)], rgb("#c3c6cb"), w=1.2)
    shape(c, [(124, 18), (150, 24), (124, 32)], rgb("#a8342a"), w=1.2)
    # голова коня біля ніг
    shape(c, [(10, 236), (14, 190), (30, 168), (44, 174), (40, 186), (30, 196), (34, 236)], rgb("#6b4a30"))
    oval(c, 34, 176, 2, 2, INK, INK, 1)
    seg(c, (16, 186), (12, 176), rgb("#2a1f17"), 4)
    save(s, "weapon_kin.png")


def weapon_yatagan():
    s, c = surf()
    c.set_source_rgb(*rgb("#d0d3d8"))
    path(c, [(116, 146), (112, 110, 128, 90, 122, 52), (134, 84, 120, 112, 122, 148)])
    c.fill_preserve()
    c.set_source_rgb(*INK)
    c.set_line_width(1.6)
    c.stroke()
    seg(c, (116, 146), (122, 160), rgb("#e9e0c8"), 5)
    shape(c, [(118, 160), (124, 160), (126, 166), (116, 166)], rgb("#c9a227"), w=1)
    save(s, "weapon_yatagan.png")


def coat():
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, 96, 96)
    c = cairo.Context(s)
    c.set_line_join(cairo.LINE_JOIN_ROUND)
    shape(c, [(34, 14), (62, 14), (76, 34), (88, 66), (78, 70), (70, 46), (72, 86), (24, 86), (26, 46), (18, 70), (8, 66), (20, 34)], KEY)
    seg(c, (48, 18), (48, 86), KEY_D, 2)
    shape(c, [(26, 50), (70, 50), (70, 56), (26, 56)], rgb("#c9a227"), w=1.4)
    s.write_to_png(os.path.join(OUT, "coat.png"))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    body()
    for f in [hat_shapka, hat_kuchma, hat_misiurka, hat_pero, hat_bork, hat_zolotyi_shlyk,
              weapon_kozacka, weapon_shablia, weapon_mushket, weapon_kin, weapon_yatagan, coat]:
        f()
    print("готово:", OUT)
