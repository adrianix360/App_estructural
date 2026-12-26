#!/usr/bin/env python3
"""Cálculo independiente (numpy/scipy) para comparar con la app. Escribe tests/ref/ref.lua.

Las secciones se integran como polígonos finos y los perfiles como ecuaciones diferenciales: no usa las
fórmulas cerradas de la app.  Uso: python3 -I tools/ref_python.py
"""
import os
import numpy as np
from scipy.integrate import solve_ivp, quad
from scipy.optimize import brentq

g = 9.81
R = {}


def arco(xc, zc, r, a1, a2, n=40000):
    a = np.linspace(a1, a2, n)
    return np.c_[xc + r * np.cos(a), zc + r * np.sin(a)]


def prop(p, y):
    """A, P, T, I del polígono abierto p (orilla izquierda a derecha) con agua a la cota y."""
    A = P = T = I = 0.0
    a, b = p[:-1], p[1:]
    da, db = y - a[:, 1], y - b[:, 1]
    dx = b[:, 0] - a[:, 0]
    L = np.hypot(dx, b[:, 1] - a[:, 1])
    den = np.where(da != db, da - db, 1)
    t0 = np.where(da < 0, np.clip(da / den, 0, 1), 0.0)
    t1 = np.where(db < 0, np.clip(da / den, 0, 1), 1.0)
    w = np.where((da <= 0) & (db <= 0), 0, t1 - t0)
    ha, hb = np.maximum(da, 0), np.maximum(db, 0)
    A = np.sum(dx * w * (ha + hb) / 2)
    P = np.sum(L * w)
    T = np.sum(dx * w)
    I = np.sum(dx * w * (ha**2 + ha * hb + hb**2) / 6)
    return A, P, T, I


pi = np.pi
D = 2.0
zi = brentq(lambda z: (np.sqrt(D**2 - (z - D / 2) ** 2) - D / 2) - np.sqrt(D**2 - (z - D) ** 2), 1e-6, D / 2)
xi = np.sqrt(D**2 - (zi - D) ** 2)
sec = {}
sec["herradura"] = np.vstack([arco(0, 1, 1, pi / 2, pi), arco(1, 1, 2, pi, pi + np.arcsin((1 - zi) / D)),
                              arco(0, 2, 2, 1.5 * pi - np.arcsin(xi / D), 1.5 * pi + np.arcsin(xi / D)),
                              arco(-1, 1, 2, 2 * pi - np.arcsin((1 - zi) / D), 2 * pi), arco(0, 1, 1, 2 * pi, 2.5 * pi)])
al = np.arctan2(1.5, 2.0)
sec["ovoide"] = np.vstack([arco(0, 2, 1, pi / 2, pi), arco(2, 2, 3, pi, pi + al), arco(0, .5, .5, pi + al, 2 * pi - al),
                           arco(-2, 2, 3, 2 * pi - al, 2 * pi), arco(0, 2, 1, 2 * pi, 2.5 * pi)])
sec["circular"] = arco(0, 1, 1, pi / 2, 2.5 * pi)
t = np.linspace(pi / 2, 2.5 * pi, 80000)
sec["elipse"] = np.c_[1.5 * np.cos(t), 1 + np.sin(t)]
x = np.linspace(-1.6, 1.6, 80001)
sec["parabola"] = np.c_[x, x**2]
for k, ys in {"herradura": (.1, .9, 1.7), "ovoide": (.2, 1.5, 2.7), "circular": (.3, 1.5), "elipse": (.4, 1.6), "parabola": (.5, 2.0)}.items():
    R["g_" + k] = [[y, *prop(sec[k], y)] for y in ys]

# natural con llanuras (ejemplo de la app): conductancia por subsecciones y yc con alfa(y), beta(y)
P = np.array([[0, 3], [2, 1.8], [12, 1.6], [14, 0], [20, 0], [22, 1.6], [34, 1.8], [36, 3]], float)
nn = [.05, .05, .05, .03, .03, .05, .05]


def cauce(y):
    K, A, a, b = 0, 0, 0, 0
    for i0, i1 in ((0, 2), (2, 5), (5, 7)):
        Ak = Pk = s = 0
        for i in range(i0, i1):
            q = prop(P[i:i + 2], y)
            Ak += q[0]; Pk += q[1]; s += q[1] * nn[i] ** 1.5
        if Ak > 0:
            n = (s / Pk) ** (2 / 3)
            k = Ak * (Ak / Pk) ** (2 / 3) / n
            K += k; A += Ak; a += k**3 / Ak**2; b += k**2 / Ak
    return K, A, a * A**2 / K**3, b * A / K**2


R["nat_yn"] = brentq(lambda y: cauce(y)[0] * np.sqrt(.001) - 60, .1, 2.99)
R["nat_K2"] = list(cauce(2.4))
ys = np.linspace(.3, 2.99, 270001)


def minimos(f):
    v = np.array([f(y) for y in ys[::10]])
    k = [i for i in range(1, len(v) - 1) if v[i] < v[i - 1] and v[i] <= v[i + 1]]
    return [float(ys[::10][i]) for i in k]


def E(y):
    K, A, a, b = cauce(y); return y + a * 95**2 / (2 * g * A * A)


def Mo(y):
    K, A, a, b = cauce(y); return b * 95**2 / (g * A) + prop(P, y)[3]


R["nat_yca"], R["nat_ycb"] = minimos(E), minimos(Mo)

# perfiles: trapecio b = 3, z = 1.5, Q = 12, n = 0.025, S0 = 0.0008, integrando dy/dx
b, z, Q, n = 3, 1.5, 12, .025


def dydx(S0, b=b, z=z, Q=Q, n=n):
    def f(x, y):
        y = y[0]
        A = (b + z * y) * y; Pm = b + 2 * y * np.sqrt(1 + z * z); T = b + 2 * z * y
        return [(S0 - (Q * n / A) ** 2 * (Pm / A) ** (4 / 3)) / (1 - Q * Q * T / g / A**3)]
    return f


def ode(f, y0, L):
    return float(solve_ivp(f, (0, L), [y0], rtol=1e-11, atol=1e-12, method="DOP853").y[0, -1])


R["m1_2000"] = ode(dydx(.0008), 3, -2000)
R["m3_40"] = ode(dydx(.0008), .35, 40)
f = lambda y, S0, b, z, Q, n: 1 / dydx(S0, b, z, Q, n)(0, [y])[0]
R["x_3_2"] = quad(lambda y: f(y, .0008, 3, 1.5, 12, .025), 3, 2.6, epsabs=1e-10)[0]
R["x_rect"] = quad(lambda y: f(y, .001, 4, 0, 10, .025), 3, 2.5, epsabs=1e-10)[0]
# ancho, Chézy: q = 2.0, C = 45, S0 = 0.0008, de 3 a 2.2
R["x_bresse"] = quad(lambda y: (1 - 4 / g / y**3) / (.0008 - 4 / 45**2 / y**3), 3, 2.2, epsabs=1e-10)[0]
# rápida: b = 2, Q = 4, n = 0.014, tan = 0.25, desde d = 0.6 en 30 m
th = np.arctan(.25)


def rap(s, y):
    y = y[0]; A = 2 * y
    return [(np.sin(th) - (4 * .014 / A) ** 2 * ((2 + 2 * y) / A) ** (4 / 3)) / (np.cos(th) - 16 * 2 / g / A**3)]


R["rapida"] = ode(rap, .6, 30)
# resalto entre controles: b = 3, Q = 6, n = 0.015, S0 = 0.001, L = 60, 0.3 arriba y 1.2 abajo
fr = dydx(.001, 3, 0, 6, .015)
s1 = solve_ivp(fr, (0, 40), [.3], rtol=1e-10, atol=1e-12, dense_output=True).sol
s2 = solve_ivp(fr, (60, 0), [1.2], rtol=1e-10, atol=1e-12, dense_output=True).sol
Mm = lambda y: 36 / g / (3 * y) + 1.5 * y * y
R["x_resalto"] = brentq(lambda x: Mm(s1(x)[0]) - Mm(s2(x)[0]), 0, 40)
# compuerta ahogada b = 3, a = 0.5, Cc = 0.62, y1 = 2, y3 = 1.7: dos ecuaciones
from scipy.optimize import fsolve
q, y = fsolve(lambda v: [v[1]**2 / 2 + v[0]**2 / g / .31 - 1.7**2 / 2 - v[0]**2 / g / 1.7,
                         2 + v[0]**2 / 8 / g - v[1] - v[0]**2 / 2 / g / .31**2], [1.0, 1.5])
R["ahogada"] = [3 * q, y]
# conducción D = 0.5, L = 100, eps = 0.3 mm, K = 2.5, dH = 2
def dh(Q):
    v = 4 * Q / pi / .25; Re = v * .5 / 1.004e-6
    x = brentq(lambda x: x + 2 * np.log10(.0006 / 3.7 + 2.51 * x / Re), 1, 20)
    return (1 / x**2 * 200 + 2.5) * v * v / 2 / g
R["conduccion"] = brentq(lambda Q: dh(Q) - 2, .1, 2)


def lua(v):
    return "{ " + ", ".join(lua(x) for x in v) + " }" if isinstance(v, (list, tuple)) else "%.12g" % float(v)


ruta = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "tests", "ref", "ref.lua")
os.makedirs(os.path.dirname(ruta), exist_ok=True)
with open(ruta, "w") as fh:
    fh.write("-- Generado por tools/ref_python.py\nreturn {\n" + "".join("  %s = %s,\n" % (k, lua(v)) for k, v in R.items()) + "}\n")
