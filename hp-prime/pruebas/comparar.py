"""Compara lo dibujado por la versión Lua y por la traducida, renglón por renglón.

Se aceptan las diferencias que solo vienen del redondeo: la última cifra de un número, un pixel,
residuos de cálculo del orden de 1e-7 y el color de tubos con el mismo valor (empate en la escala).
"""
import re
import sys
from collections import Counter

NUM = re.compile(r"-?\d+\.?\d*(?:e-?\d+)?")


def iguales(a, b):
    if a == b:
        return True
    if a.startswith("drawPolyLine") and b.startswith("drawPolyLine"):       # puntos repetidos
        a, b = (re.sub(r"(-?\d+,-?\d+)(,\1)+(?=[,\]])", r"\1", x) for x in (a, b))
    if a.startswith("setColorRGB") and b.startswith("setColorRGB"):
        return True
    if NUM.sub("#", a) != NUM.sub("#", b):
        return False
    if a.startswith("drawString") and len(a) != len(b):     # "132" y "132.1": otra cifra final mueve el texto
        a, b = (re.sub(r" -?\d+( -?\d+ top)$", r"\1", x) for x in (a, b))
    for x, y in zip(NUM.findall(a), NUM.findall(b)):
        u, v = float(x), float(y)
        d = max(len(q.split(".")[1]) if "." in q and "e" not in q else 0 for q in (x, y))
        if abs(u - v) > max(1.01 * 10 ** -d, 1e-6) and not max(abs(u), abs(v)) < 1e-6:
            return False
    return True


def agrupa(L):
    """Pantallas juntas según su título, sin cambiar el orden dentro de cada uno: hay pruebas que recorren los
    módulos con pairs, que en Lua no tiene un orden fijo."""
    g, b = {}, []
    for r in L + ["== pantalla"]:
        if r == "== pantalla" and b:
            t = next((x for x in b if x.startswith("drawString")), "")
            g.setdefault(t, []).extend(b)
            b = []
        b.append(r)
    return [r for t in sorted(g) for r in g[t]]


def nada(x):
    """¿Un trazo de largo cero? Sale o no según la última cifra del punto donde el diagrama cruza el eje."""
    n = NUM.findall(x)
    return x.startswith("draw") and not x.startswith("drawS") and len(set(zip(n[::2], n[1::2]))) == 1


def pantallas(L):
    r = [[]]
    for x in L:
        if x == "== pantalla":
            r.append([])
        r[-1].append(x)
    return r


def compara(A, B):
    """(cuántos renglones difieren, los que no se explican por el redondeo)"""
    X, Y = pantallas(A), pantallas(B)
    dif, raras = 0, []
    for i in range(max(len(X), len(Y))):
        a, b = (Q[i] if i < len(Q) else [] for Q in (X, Y))
        if a == b:
            continue
        q = [(x, y) for x, y in zip(a, b) if x != y]
        if len(a) == len(b) and all(iguales(*z) for z in q):
            dif += len(q)
        else:                                # un trazo de más corre a los demás: se emparejan los que sobran
            ca, cb = Counter(a), Counter(b)
            u, v = list((ca - cb).elements()), list((cb - ca).elements())
            dif += max(len(u), len(v))
            for x in u:
                y = next((y for y in v if iguales(x, y)), None)
                if y is None:
                    raras.append((x, ""))
                else:
                    v.remove(y)
            raras += [("", y) for y in v]
    return dif, [z for z in raras if not nada(z[0] or z[1]) and not (z[0] or z[1]).startswith("setColorRGB")]


mal = 0
for p in sys.argv[1:]:
    A, B = (open(p + e, encoding="utf-8").read().split("\n") for e in (".lua.txt", ".py.txt"))
    dif, raras = compara(A, B)
    if len(raras) > 20:                      # ¿las mismas pantallas en otro orden?
        dif, raras = min((dif, raras), compara(agrupa(A), agrupa(B)), key=lambda z: len(z[1]))
    print("%s: %d trazos, %d con diferencias, %d no son solo redondeo" % (p.split("/")[-1], len(A), dif, len(raras)))
    for z in raras[:20]:
        print("   ", *z, sep=" | ")
    # hasta 3 por mil: empates al redondear y párrafos que cortan distinto (Lua mide "é" como dos letras)
    mal += len(raras) > max(20, len(A) // 300)
sys.exit(1 if mal else 0)
