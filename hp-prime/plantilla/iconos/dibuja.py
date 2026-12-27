"""Dibuja los íconos de las apps (73 x 74, a 8 veces y reducidos): python3 dibuja.py. El de Fluidos II ya estaba hecho."""
import math
import os

from PIL import Image, ImageDraw, ImageFont

K = 8
FONDO, AGUA, NAR, BL, TIERRA, VERDE, GRIS = "#0A4A8C", "#5DB7F0", "#F5A623", "#FFFFFF", "#B98550", "#6CBF5A", "#C9D3E0"
NEGRITA = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"


class D:
    def __init__(self):
        self.im = Image.new("RGBA", (73 * K, 74 * K), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.im)
        self.d.rounded_rectangle([0, 0, 73 * K - 1, 74 * K - 1], 12 * K, fill=FONDO)

    def l(self, p, c=BL, w=2.4):
        p = [(x * K, y * K) for x, y in p]
        self.d.line(p, fill=c, width=int(w * K), joint="curve")
        r = w * K / 2
        for x, y in p:
            self.d.ellipse([x - r, y - r, x + r, y + r], fill=c)

    def p(self, p, c):
        self.d.polygon([(x * K, y * K) for x, y in p], fill=c)

    def o(self, x, y, r, c):
        self.d.ellipse([(x - r) * K, (y - r) * K, (x + r) * K, (y + r) * K], fill=c)

    def nombre(self, s):
        t = 10.5
        while True:
            f = ImageFont.truetype(NEGRITA, int(t * K))
            w = f.getlength(s)
            if w <= 65 * K:
                break
            t -= 0.25
        self.d.text((73 * K / 2, 62 * K), s, font=f, fill=BL, anchor="mm")

    def num(self, s):
        self.d.text((66 * K, 12 * K), s, font=ImageFont.truetype(NEGRITA, 11 * K), fill=BL, anchor="rm")


def suelos(g):
    g.p([(8, 24), (65, 24), (65, 34), (8, 34)], TIERRA)
    g.p([(8, 34), (65, 34), (65, 43), (8, 43)], NAR)
    g.p([(8, 43), (65, 43), (65, 51), (8, 51)], GRIS)
    for x in (13, 25, 37, 49, 61):
        g.l([(x, 23), (x - 2, 17)], VERDE, 1.6), g.l([(x, 23), (x + 2, 17)], VERDE, 1.6)
    for i, (x, y) in enumerate([(15, 29), (29, 30), (44, 28), (57, 30), (20, 39), (36, 38), (52, 39), (14, 47), (31, 48), (47, 46), (60, 48)]):
        g.o(x, y, 1.4, FONDO)


def suelos2(g):
    g.num("II")
    g.p([(33, 18), (52, 18), (65, 30), (65, 50), (33, 50)], TIERRA)
    g.p([(26, 14), (33, 14), (33, 50), (22, 50)], GRIS)
    g.p([(14, 46), (48, 46), (48, 51), (14, 51)], GRIS)
    g.l([(8, 30), (19, 30)], NAR), g.l([(15, 26), (19, 30), (15, 34)], NAR)


def fluidos1(g):
    g.num("I")
    g.p([(12, 24), (52, 24), (52, 50), (12, 50)], AGUA)
    g.l([(12, 14), (12, 50), (52, 50), (52, 14)])
    for y, w in ((31, 5), (38, 9), (45, 13)):
        g.l([(52 - w, y), (52, y)], NAR, 2), g.p([(52, y - 2.5), (52, y + 2.5), (56, y)], NAR)


def canales(g):
    g.p([(16, 27), (57, 27), (47, 48), (26, 48)], AGUA)
    g.l([(8, 15), (12, 19), (26, 48), (47, 48), (61, 19), (65, 15)])
    g.l([(31, 22), (42, 22), (36.5, 26), (31, 22)], BL, 1.4)


def irrigaciones(g):
    g.p([(8, 46), (65, 46), (65, 52), (8, 52)], TIERRA)
    g.l([(36.5, 46), (36.5, 26)], GRIS)
    for s in (-1, 1):
        for r in (12, 24):
            g.l([(36.5 + s * r * t / 10, 24 - 11 * math.sin(math.pi * t / 14) + t * t * 0.09) for t in range(11)], AGUA, 1.8)
    for x in (13, 24, 49, 60):
        g.l([(x, 46), (x, 40)], VERDE), g.l([(x, 42), (x + 3, 38)], VERDE, 1.8), g.l([(x, 42), (x - 3, 38)], VERDE, 1.8)


def porticos(g):
    for y in (17, 32):
        g.l([(16, y), (57, y)], GRIS, 3.4)
    for x in (16, 36.5, 57):
        g.l([(x, 17), (x, 47)], GRIS, 3.4), g.p([(x, 46), (x - 5, 52), (x + 5, 52)], NAR)
    g.l([(6, 17), (12, 17)], NAR), g.l([(6, 32), (12, 32)], NAR)


def modal3d(g):
    a = lambda x, y: (20 + x * 22 + y * 12, 48 - y * 8)
    for h in (0, 14, 27):
        g.l([(p[0] + h * 0.18, p[1] - h) for p in (a(0, 0), a(1, 0), a(1, 1), a(0, 1), a(0, 0))], AGUA if h else GRIS, 2)
    for x, y in ((0, 0), (1, 0), (1, 1), (0, 1)):
        p = a(x, y)
        g.l([p, (p[0] + 4.9, p[1] - 27)], BL, 2.2)


def v2(g):
    g.l([(10, 44), (63, 44)], GRIS, 3.4)
    g.p([(10, 45), (5, 52), (15, 52)], NAR), g.o(63, 49, 3.6, NAR)
    g.p([(10, 40)] + [(10 + 53 * t / 20, 40 - 22 * math.sin(math.pi * t / 20)) for t in range(21)] + [(63, 40)], AGUA)
    g.l([(36.5, 8), (36.5, 15)], NAR), g.l([(33, 12), (36.5, 16), (40, 12)], NAR)


for f, n in ((suelos, "SUELOS"), (suelos2, "SUELOS"), (fluidos1, "FLUIDOS"), (canales, "CANALES"), (irrigaciones, "IRRIGACIÓN"), (porticos, "PÓRTICOS"),
             (modal3d, "MODAL 3D"), (v2, "ESTRUCTURAL")):
    g = D()
    f(g)
    g.nombre(n)
    g.im.resize((73, 74), Image.LANCZOS).save(os.path.join(os.path.dirname(os.path.abspath(__file__)), f.__name__ + ".png"))
