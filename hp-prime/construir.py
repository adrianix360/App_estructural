"""Traduce la app Fluidos II a Python y arma el paquete para la HP Prime.

  python3 construir.py            traduce a build/app
  python3 construir.py pruebas    además traduce las pruebas de fluidos2 a build/pruebas
"""
import os
import shutil
import sys

AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, AQUI)
from traductor import traducir  # noqa: E402

APP = os.path.join(AQUI, "..", "fluidos2")
# Cambios al código Lua antes de traducir: (módulo, texto, reemplazo). Cada texto debe aparecer una vez.
AJUSTES = [
    # una letra de varios bytes (π, √) mide 1 en Python: se reconoce por su código
    ("ui.app", '(#c > 1 or c:find("[%d%.,', '(c:byte() > 127 or c:find("[%d%.,'),
    ("ui.dialogo", "(#c > 1 or c:byte() >= 32)", "(c:byte() >= 32)"),
]


def lee(p):
    with open(p, encoding="utf-8") as f:
        return f.read()


def fuentes(src):
    F = {}
    for d, _, fs in os.walk(src):
        for f in fs:
            if f.endswith(".lua"):
                p = os.path.join(d, f)
                F[os.path.relpath(p, src)[:-4].replace(os.sep, ".")] = lee(p)
    F["main_app"] = F.pop("main") + "\nreturn true\n"
    for m, a, b in AJUSTES:
        if F[m].count(a) != 1:
            sys.exit("ajuste que ya no calza en %s: %s" % (m, a))
        F[m] = F[m].replace(a, b)
    return F


def escribe(d, P):
    shutil.rmtree(d, ignore_errors=True)
    os.makedirs(d)
    for n, s in P.items():
        with open(os.path.join(d, n + ".py"), "w", encoding="utf-8") as f:
            f.write(s)


def main():
    F = fuentes(os.path.join(APP, "src"))
    P = traducir(F)
    app = os.path.join(AQUI, "build", "app")
    escribe(app, P)
    for f in os.listdir(os.path.join(AQUI, "base")):
        if f.endswith(".py"):
            shutil.copy(os.path.join(AQUI, "base", f), app)
    print("traducidos %d módulos, %d KB" % (len(P), sum(len(s.encode()) for s in P.values()) // 1024))
    if "pruebas" in sys.argv[1:]:
        T = {n: lee(os.path.join(APP, "tests", n + ".lua")) + "\nreturn true\n" for n in ("test_red", "test_calculo", "test_ui", "test_inicio")}
        T["util"] = lee(os.path.join(APP, "tests", "util.lua"))
        T["epanet"] = lee(os.path.join(APP, "tests", "ref", "epanet.lua"))
        F2 = dict(F); F2.update(T)
        P = traducir(F2)
        d = os.path.join(AQUI, "build", "pruebas")
        escribe(d, {n: P[n] for n in T})
        for f in ("mock_nspire.py", "rt_pruebas.py"):
            shutil.copy(os.path.join(AQUI, "pruebas", f), d)
        with open(os.path.join(d, "modulos.txt"), "w") as f:
            f.write(",".join(n.replace(".", "_") for n in F))


if __name__ == "__main__":
    main()
