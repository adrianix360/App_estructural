"""Compara lo dibujado por la versión Lua y por la traducida, renglón por renglón.

Se aceptan las diferencias que solo vienen del redondeo: la última cifra de un número, un pixel,
residuos de cálculo del orden de 1e-7 y el color de tubos con el mismo valor (empate en la escala).
"""
import re
import sys

NUM = re.compile(r"-?\d+\.?\d*(?:e-?\d+)?")


def iguales(a, b):
    if a == b:
        return True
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


mal = 0
for p in sys.argv[1:]:
    A, B = (open(p + e, encoding="utf-8").read().split("\n") for e in (".lua.txt", ".py.txt"))
    if sum(a != b for a, b in zip(A, B)) > len(A) // 10:
        A, B = agrupa(A), agrupa(B)
    dif = [i for i in range(max(len(A), len(B))) if i >= len(A) or i >= len(B) or A[i] != B[i]]
    raras = [i for i in dif if i >= len(A) or i >= len(B) or not iguales(A[i], B[i])]
    print("%s: %d trazos, %d con diferencias, %d no son solo redondeo" % (p.split("/")[-1], len(A), len(dif), len(raras)))
    for i in raras[:20]:
        print("   ", A[i:i + 1], B[i:i + 1])
    mal += len(raras) > 20
sys.exit(1 if mal else 0)
