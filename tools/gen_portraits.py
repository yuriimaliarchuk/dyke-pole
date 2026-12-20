"""Портрети жителів хутора тим самим чорнильним стилем, що й будівлі.

Запуск: python3 tools/gen_portraits.py  → assets/portraits/*.png (160x160)
Козаки (оселедець, вуса, жупан), наймити (бриль, сорочка), жінки (вінок — неодружені,
очіпок з хусткою — заміжні), герой, ворожка. Варіанти — за кольором шкіри, волосся, одягу.
"""
import math
import os
import random
import cairocffi as cairo

S = 160
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "portraits")
INK = (0.24, 0.17, 0.10)
LW = 3.0

SKINS = [(0.94, 0.80, 0.66), (0.89, 0.72, 0.57), (0.82, 0.64, 0.49), (0.95, 0.84, 0.73)]
HAIRS = [(0.16, 0.12, 0.09), (0.36, 0.23, 0.13), (0.60, 0.46, 0.27), (0.52, 0.27, 0.13), (0.55, 0.53, 0.50)]
ZHUPANS = [(0.62, 0.16, 0.12), (0.20, 0.30, 0.52), (0.22, 0.42, 0.26), (0.45, 0.20, 0.38), (0.55, 0.38, 0.16)]
KERSETKY = [(0.60, 0.13, 0.12), (0.17, 0.36, 0.25), (0.20, 0.27, 0.48), (0.42, 0.18, 0.30), (0.12, 0.12, 0.14)]
SCARVES = [(0.70, 0.18, 0.14), (0.85, 0.62, 0.18), (0.25, 0.42, 0.55), (0.52, 0.22, 0.40), (0.30, 0.48, 0.28)]
SHIRT = (0.95, 0.92, 0.84)
EMB = (0.72, 0.12, 0.10)


def surf():
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, S, S)
    c = cairo.Context(s)
    c.set_line_join(cairo.LINE_JOIN_ROUND)
    c.set_line_cap(cairo.LINE_CAP_ROUND)
    # тло: пергамент з легким віньєтуванням
    g = cairo.RadialGradient(80, 70, 20, 80, 80, 110)
    g.add_color_stop_rgb(0, 0.95, 0.89, 0.75)
    g.add_color_stop_rgb(1, 0.82, 0.72, 0.53)
    c.set_source(g)
    c.rectangle(0, 0, S, S)
    c.fill()
    return s, c


def fill_stroke(c, rgb, lw=LW):
    c.set_source_rgb(*rgb)
    c.fill_preserve()
    c.set_source_rgb(*INK)
    c.set_line_width(lw)
    c.stroke()


def ellipse(c, x, y, rx, ry):
    c.save()
    c.translate(x, y)
    c.scale(rx, ry)
    c.arc(0, 0, 1, 0, 2 * math.pi)
    c.restore()


def body(c, cloth, collar=None, shirt_v=False):
    c.move_to(14, 162)
    c.curve_to(18, 132, 40, 120, 60, 116)
    c.line_to(100, 116)
    c.curve_to(120, 120, 142, 132, 146, 162)
    c.close_path()
    fill_stroke(c, cloth)
    if shirt_v:
        c.move_to(66, 116); c.line_to(80, 140); c.line_to(94, 116); c.close_path()
        fill_stroke(c, SHIRT, 2.2)
    if collar:
        c.move_to(62, 117); c.curve_to(68, 128, 92, 128, 98, 117)
        c.set_source_rgb(*collar); c.set_line_width(6); c.stroke()


def neck(c, skin):
    c.rectangle(70, 100, 20, 20)
    fill_stroke(c, skin, 2.4)


def head(c, skin, female=False):
    ellipse(c, 80, 74, 27 if female else 29, 33 if female else 35)
    fill_stroke(c, skin)
    # вуха
    for x in (51 if not female else 53, 109 if not female else 107):
        ellipse(c, x, 78, 5, 8)
        fill_stroke(c, skin, 2.0)
    ellipse(c, 80, 74, 27 if female else 29, 33 if female else 35)
    c.set_source_rgb(*skin); c.fill()


def face(c, brow=(0.2, 0.14, 0.1), age=0, female=False, mouth="calm"):
    c.set_source_rgb(*INK)
    for x in (69, 91):
        ellipse(c, x, 76, 2.6, 3.2); c.fill()
    c.set_line_width(2.4); c.set_source_rgb(*brow)
    c.move_to(62, 68); c.line_to(74, 66); c.stroke()
    c.move_to(86, 66); c.line_to(98, 68); c.stroke()
    c.set_source_rgb(*INK); c.set_line_width(2.0)
    c.move_to(80, 78); c.line_to(77, 90); c.line_to(82, 91); c.stroke()
    if female:
        c.set_source_rgba(0.85, 0.35, 0.3, 0.35)
        for x in (66, 94):
            ellipse(c, x, 88, 6, 4); c.fill()
    c.set_source_rgb(*INK); c.set_line_width(2.0)
    if mouth == "smile":
        c.arc(80, 94, 7, 0.25 * math.pi, 0.75 * math.pi); c.stroke()
    else:
        c.move_to(74, 99); c.line_to(86, 99); c.stroke()
    if age:
        c.set_line_width(1.2); c.set_source_rgba(*INK, 0.6)
        c.move_to(64, 82); c.line_to(60, 86); c.move_to(96, 82); c.line_to(100, 86)
        c.move_to(70, 58); c.line_to(90, 58); c.stroke()


def oseledets(c, hair, side=1):
    c.move_to(76, 40)
    c.curve_to(78, 30, 86, 32, 86, 40)
    c.curve_to(86 + side * 12, 48, 80 + side * 30, 60, 80 + side * 30, 74)
    c.curve_to(80 + side * 26, 62, 80 + side * 8, 50, 76, 40)
    c.close_path()
    fill_stroke(c, hair, 2.2)


def mustache(c, hair, length=1.0, thick=1.0):
    L = 18 * length
    c.move_to(80, 92)
    c.curve_to(72, 90, 64, 92, 80 - L, 100 + L * 0.6)
    c.curve_to(66, 98 + 3 * thick, 74, 96 + 3 * thick, 80, 96)
    c.curve_to(86, 96 + 3 * thick, 94, 98 + 3 * thick, 80 + L, 100 + L * 0.6)
    c.curve_to(96, 92, 88, 90, 80, 92)
    c.close_path()
    fill_stroke(c, hair, 2.0)


def bryl(c, straw=(0.86, 0.72, 0.42)):
    ellipse(c, 80, 48, 50, 11)
    fill_stroke(c, straw)
    c.move_to(54, 48); c.curve_to(56, 22, 104, 22, 106, 48); c.close_path()
    fill_stroke(c, straw)
    c.move_to(56, 42); c.curve_to(70, 46, 90, 46, 104, 42)
    c.set_source_rgb(*EMB); c.set_line_width(4); c.stroke()


def short_hair_sides(c, hair):
    for sx in (-1, 1):
        c.move_to(80 + sx * 28, 54); c.curve_to(80 + sx * 31, 64, 80 + sx * 30, 72, 80 + sx * 28, 78)
        c.line_to(80 + sx * 24, 60); c.close_path()
        fill_stroke(c, hair, 1.8)


def namysto(c):
    for i, x in enumerate(range(64, 100, 6)):
        y = 118 + 4 * math.sin((x - 64) / 36 * math.pi)
        c.arc(x, y, 3.4, 0, 2 * math.pi)
        c.set_source_rgb(*((0.78, 0.12, 0.10) if i % 2 == 0 else (0.90, 0.70, 0.20))); c.fill_preserve()
        c.set_source_rgb(*INK); c.set_line_width(1.0); c.stroke()


def female_body(c, kersetka):
    body(c, SHIRT)
    # корсетка
    c.move_to(30, 162); c.curve_to(34, 140, 46, 128, 58, 124); c.line_to(70, 162); c.close_path()
    fill_stroke(c, kersetka, 2.4)
    c.move_to(130, 162); c.curve_to(126, 140, 114, 128, 102, 124); c.line_to(90, 162); c.close_path()
    fill_stroke(c, kersetka, 2.4)
    # вишиті рукави
    c.set_source_rgb(*EMB); c.set_line_width(3)
    for x in (22, 138):
        c.move_to(x - 4, 150); c.line_to(x + 4, 146); c.stroke()


def hair_front(c, hair):
    c.move_to(53, 70); c.curve_to(52, 40, 108, 40, 107, 70)
    c.curve_to(98, 52, 86, 48, 80, 52); c.curve_to(74, 48, 62, 52, 53, 70); c.close_path()
    fill_stroke(c, hair, 2.0)


VINOK_COLS = [(0.82, 0.14, 0.12), (0.95, 0.75, 0.18), (0.25, 0.42, 0.70), (0.92, 0.92, 0.90)]


def ribbons(c):
    # стрічки вінка спадають за плечима — малюємо до голови й тіла
    for i, x in enumerate((48, 56, 104, 112)):
        c.move_to(x, 62); c.line_to(x + (-10 if x < 80 else 10), 150)
        c.set_source_rgb(*VINOK_COLS[i % 3]); c.set_line_width(7); c.stroke()


def vinok(c, rng):
    cols = VINOK_COLS
    for k in range(9):
        a = math.pi * (1.05 + k * 0.11)
        x = 80 + 32 * math.cos(a)
        y = 58 + 20 * math.sin(a)
        c.arc(x, y, 7, 0, 2 * math.pi)
        c.set_source_rgb(*cols[(k + rng.randint(0, 3)) % 4]); c.fill_preserve()
        c.set_source_rgb(*INK); c.set_line_width(1.6); c.stroke()
        c.arc(x, y, 2, 0, 2 * math.pi); c.set_source_rgb(0.95, 0.8, 0.2); c.fill()


def ochipok(c, scarf):
    # хустка, зав'язана на потилиці: накриває волосся
    c.move_to(50, 76); c.curve_to(46, 30, 114, 30, 110, 76)
    c.curve_to(104, 58, 96, 50, 80, 50); c.curve_to(64, 50, 56, 58, 50, 76); c.close_path()
    fill_stroke(c, scarf)
    c.set_source_rgba(0.98, 0.92, 0.7, 0.8)
    for (x, y) in ((66, 40), (80, 36), (94, 40), (60, 54), (100, 54)):
        c.arc(x, y, 2.4, 0, 2 * math.pi); c.fill()
    # кінці хустки збоку
    c.move_to(108, 74); c.line_to(122, 96); c.line_to(112, 98); c.close_path()
    fill_stroke(c, scarf, 2.0)


def save(s, name):
    os.makedirs(OUT, exist_ok=True)
    s.write_to_png(os.path.join(OUT, name + ".png"))


def kozak(i, rng):
    s, c = surf()
    skin = SKINS[i % len(SKINS)]
    hair = HAIRS[(i * 2) % len(HAIRS)]
    body(c, ZHUPANS[i % len(ZHUPANS)], collar=(0.85, 0.70, 0.30) if i % 2 else None, shirt_v=True)
    neck(c, skin)
    head(c, skin)
    oseledets(c, hair, side=1 if i % 2 == 0 else -1)
    face(c, brow=hair, age=1 if i in (3, 5) else 0)
    mustache(c, hair, length=1.0 + 0.25 * (i % 3), thick=0.8 + 0.2 * (i % 2))
    save(s, "kozak%d" % i)


def naimyt(i, rng):
    s, c = surf()
    skin = SKINS[(i + 1) % len(SKINS)]
    hair = HAIRS[(i + 1) % len(HAIRS)]
    body(c, SHIRT, collar=EMB)
    neck(c, skin)
    head(c, skin)
    short_hair_sides(c, hair)
    face(c, brow=hair, mouth="smile" if i % 2 else "calm", age=1 if i == 4 else 0)
    if i % 3 != 2:
        mustache(c, hair, length=0.55, thick=0.7)
    bryl(c)
    save(s, "naimyt%d" % i)


def woman(i, rng, married):
    s, c = surf()
    skin = SKINS[(i + 2) % len(SKINS)]
    hair = HAIRS[i % 4]
    if not married:
        ribbons(c)
        # коса за спиною видна збоку
        c.move_to(104, 70); c.curve_to(118, 100, 116, 128, 110, 150)
        c.set_source_rgb(*hair); c.set_line_width(10); c.stroke()
    female_body(c, KERSETKY[i % len(KERSETKY)])
    namysto(c)
    neck(c, skin)
    head(c, skin, female=True)
    if married:
        ochipok(c, SCARVES[i % len(SCARVES)])
    else:
        hair_front(c, hair)
    face(c, brow=hair, female=True, mouth="smile" if i % 2 == 0 else "calm")
    if married:
        namysto(c)
    else:
        vinok(c, rng)
    save(s, "f%d_%s" % (i, "m" if married else "s"))


def hero(rng):
    s, c = surf()
    skin = SKINS[0]
    hair = HAIRS[1]
    body(c, (0.66, 0.14, 0.12), collar=(0.90, 0.74, 0.30), shirt_v=True)
    neck(c, skin)
    head(c, skin)
    oseledets(c, hair, side=1)
    face(c, brow=hair, mouth="smile")
    mustache(c, hair, length=0.6, thick=0.7)
    save(s, "hero")


def vorozhka(rng):
    s, c = surf()
    skin = (0.86, 0.74, 0.62)
    dark = (0.16, 0.12, 0.16)
    body(c, dark)
    namysto(c)
    neck(c, skin)
    head(c, skin, female=True)
    face(c, brow=(0.3, 0.3, 0.3), age=1, female=False)
    # темна хустка низько на чоло, падає на плечі
    c.move_to(44, 120); c.curve_to(36, 40, 124, 40, 116, 120)
    c.line_to(106, 118); c.curve_to(110, 76, 100, 58, 80, 58); c.curve_to(60, 58, 50, 76, 54, 118); c.close_path()
    fill_stroke(c, dark)
    # напівтінь на обличчі
    c.move_to(80, 58); c.curve_to(100, 58, 110, 80, 106, 108); c.curve_to(96, 104, 86, 90, 80, 58); c.close_path()
    c.set_source_rgba(0.1, 0.06, 0.1, 0.35); c.fill()
    save(s, "vorozhka")


if __name__ == "__main__":
    rng = random.Random(1709)
    for i in range(6):
        kozak(i, rng)
    for i in range(5):
        naimyt(i, rng)
    for i in range(6):
        woman(i, rng, False)
        woman(i, rng, True)
    hero(rng)
    vorozhka(rng)
    print("портрети:", len(os.listdir(OUT)))
