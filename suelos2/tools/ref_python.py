#!/usr/bin/env python3
"""Valores de referencia calculados aparte (integración y diferencias finitas), sin usar el código Lua.

Uso: python3 -I tools/ref_python.py > tests/ref/ref.lua   (requiere numpy)
"""
import math
import numpy as np

out = {}


# ---- incremento de esfuerzos: suma de cargas puntuales en una malla fina
def suma(pts, w, x, y, z, west=False):
    r2 = (pts[:, 0] - x) ** 2 + (pts[:, 1] - y) ** 2
    if west:
        return float(np.sum(w / (math.pi * z * z) / (1 + 2 * r2 / z**2) ** 1.5))
    return float(np.sum(3 * w * z**3 / (2 * math.pi) / (r2 + z * z) ** 2.5))


def malla(x0, x1, y0, y1, n, q=lambda x, y: 1.0, dentro=lambda x, y: True):
    hx, hy = (x1 - x0) / n, (y1 - y0) / n
    X, Y = np.meshgrid(x0 + hx * (np.arange(n) + 0.5), y0 + hy * (np.arange(n) + 0.5))
    W = np.vectorize(lambda a, b: q(a, b) if dentro(a, b) else 0.0)(X, Y) * hx * hy
    return np.column_stack([X.ravel(), Y.ravel()]), W.ravel()


p, w = malla(-1, 1, -1.5, 1.5, 400)
out["rect_b"] = suma(p, 100 * w, 0.7, 2.0, 1.5)
out["rect_w"] = suma(p, 100 * w, 0.7, 2.0, 1.5, True)
p, w = malla(-2, 2, -2, 2, 900, dentro=lambda a, b: 1 <= a * a + b * b <= 4)
out["anillo_b"] = suma(p, 100 * w, 1.5, 0, 2.0)
out["anillo_w"] = suma(p, 100 * w, 1.5, 0, 2.0, True)
ele = lambda a, b: (b <= 2) or (a <= 2)
p, w = malla(0, 4, 0, 4, 600, dentro=ele)
out["poli_b"] = suma(p, 100 * w, 1.0, 5.0, 1.2)
out["poli_w"] = suma(p, 100 * w, 1.0, 1.0, 1.2, True)
# terraplén: corona 4, talud 3, q = 80; carga lineal repartida
xs = np.linspace(-5, 5, 200001)
q = 80 * np.clip((5 - np.abs(xs)) / 3, 0, 1)
out["terr_b"] = float(np.trapezoid(2 * q * 2.5**3 / (math.pi * ((xs - 3) ** 2 + 2.5**2) ** 2), xs))
eta = math.sqrt(0.5)
out["terr_w"] = float(np.trapezoid(q * eta * 2.5 / (math.pi * (eta**2 * 2.5**2 + (xs - 3) ** 2)), xs))

# ---- consolidación: diferencias finitas, drenaje simple, u0 de 100 a 40, y doble 0 a 100 en un punto
def dif(a, b, doble, Tv, z):
    n = 400
    u = np.linspace(a, b, n + 1)
    H = 0.5 if doble else 1.0
    dz = 1 / n
    A0 = np.trapezoid(u, dx=dz)
    dt = 0.4 * dz * dz
    N = int(round(Tv * H * H / dt))
    dt = Tv * H * H / N
    u[0] = 0
    if doble:
        u[-1] = 0
    for _ in range(N):
        v = u.copy()
        u[1:-1] = v[1:-1] + dt / dz**2 * (v[2:] - 2 * v[1:-1] + v[:-2])
        if not doble:
            u[-1] = v[-1] + dt / dz**2 * 2 * (v[-2] - v[-1])
    return 1 - np.trapezoid(u, dx=dz) / A0, float(np.interp(z, np.linspace(0, 1, n + 1), u))


out["cs_U"], out["cs_u"] = dif(100, 40, False, 0.3, 0.6)
out["cd_U"], out["cd_u"] = dif(0, 100, True, 0.15, 0.7)


# ---- dovelas: talud 2:1, H 10, dos estratos con contacto inclinado, agua, sismo; círculo dado; 4000 dovelas
def dovelas(xc, yc, R, kh, met):
    X, Y = [-25, 0, 20, 45], [0, 0, 10, 10]
    ys = lambda x: np.interp(x, X, Y)
    base = lambda x: 1 + (4 - 1) * (x + 25) / 70
    agua = lambda x: np.minimum(np.interp(x, [-25, 0, 12, 45], [0, 0, 4, 7]), ys(x))
    arc = lambda x: yc - np.sqrt(np.maximum(0, R * R - (x - xc) ** 2))
    g = np.linspace(xc - R, xc + R, 2000001)
    d = (arc(g) < ys(g)) & (g > -25) & (g < 45)
    a, b = g[d][0], g[d][-1]
    n = 4000
    w = (b - a) / n
    x = a + w * (np.arange(n) + 0.5)
    yt, yb, yw, yi = ys(x), arc(x), agua(x), base(x)
    c1 = np.minimum(np.maximum(yi, yb), yt)
    W = My = 0
    for top, bot, gh, gs in ((yt, c1, 18, 19.5), (c1, yb, 18.5, 20)):
        m = np.clip(yw, bot, top)
        p = (top - m) * gh + (m - bot) * gs
        W = W + p
        My = My + p * (top + bot) / 2
    yg = My / W
    W = W * w
    en1 = yb >= yi
    c = np.where(en1, 5.0, 15.0)
    t = np.tan(np.radians(np.where(en1, 28.0, 22.0)))
    u = np.maximum(0, yw - yb) * 9.81
    s = (x - xc) / R
    k = np.sqrt(1 - s * s)
    D = np.sum(W * s) + kh * np.sum(W * (yc - yg)) / R
    if met == 2:
        return float(np.sum(c * w / k + np.maximum(0, W * k - u * w / k - kh * W * s) * t) / D)
    F = 1.0
    for _ in range(200):
        r = (c * w + (W - u * w) * t) / (k + s * t / F)
        F = float(np.sum(r) / D) if met == 1 else float(np.sum(r / k) / (np.sum(W * s / k) + kh * np.sum(W)))
    return F


out["dov_bis"] = dovelas(5, 18, 19, 0.1, 1)
out["dov_fel"] = dovelas(5, 18, 19, 0.1, 2)
out["dov_jan"] = dovelas(5, 18, 19, 0.1, 3)

# ---- Coulomb y Mononobe-Okabe: máximo de la cuña de prueba (sismo como peso inclinado)
def cuna(f, de, th, al, kh, kv):
    f, de, th, al = map(math.radians, (f, de, th, al))
    ro = np.linspace(al + 0.001, 1.5, 400001)
    xt = -math.tan(th)
    x = (1 - xt * math.tan(al)) / (np.tan(ro) - math.tan(al))
    y = x * np.tan(ro)
    W = np.abs(xt * y - x) / 2
    P = (W * (1 - kv) * np.sin(ro - f) + W * kh * np.cos(ro - f)) / np.cos(de + th - ro + f)
    return float(2 * np.max(P))


out["ka_cou"] = cuna(30, 20, 10, 8, 0, 0)
out["kae"] = cuna(35, 17.5, 5, 5, 0.2, 0.1)

print("-- GENERADO por tools/ref_python.py: no editar.")
print("return {")
for k, v in out.items():
    print("  %s = %.10g," % (k, v))
print("}")
