"""Traduce la app Fluidos II a Python y arma el paquete para la HP Prime.

  python3 construir.py            traduce a build/app y arma build/Fluidos_II_HP_Prime.zip
  python3 construir.py pruebas    además traduce las pruebas de fluidos2 a build/pruebas
"""
import os
import shutil
import struct
import sys
import zipfile

AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, AQUI)
from traductor import traducir  # noqa: E402

APP = os.path.join(AQUI, "..", "fluidos2")
NOMBRE = "Fluidos II"
HEAP, PILA = 4096, 80000
# Cambios al código Lua antes de traducir: (módulo, texto, reemplazo). Cada texto debe aparecer una vez.
AJUSTES = [
    # una letra de varios bytes (π, √) mide 1 en Python: se reconoce por su código
    ("ui.app", '(#c > 1 or c:find("[%d%.,', '(c:byte() > 127 or c:find("[%d%.,'),
    ("ui.dialogo", "(#c > 1 or c:byte() >= 32)", "(c:byte() >= 32)"),
]
# Textos propios de la TI. Se dejan como están al traducir para las pruebas, que comparan con la original.
TEXTOS = [
    ("ui.herramientas", "Sistema guardado. Guarde el documento (ctrl S) para conservarlo.", "Sistema guardado en la biblioteca."),
    ("ui.app", "Caso guardado. Guarde el documento (ctrl S) para conservarlo.", "Caso guardado."),
    ("ui.app", "App Fluidos II v1.0. Hidráulica de tuberías y canales para TI-Nspire CX II CAS.", "App Fluidos II, versión de prueba para HP Prime. Hidráulica de tuberías y canales."),
    ("ui.herramientas", '"1. Dibuje: B tubo,', '"Letras: pulse ALPHA y luego la tecla que", "   la lleva impresa. También puede tocar", "   los botones de la pantalla.", "1. Dibuje: B tubo,'),
]


def lee(p):
    with open(p, encoding="utf-8") as f:
        return f.read()


def fuentes(src, textos):
    F = {}
    for d, _, fs in os.walk(src):
        for f in fs:
            if f.endswith(".lua"):
                p = os.path.join(d, f)
                F[os.path.relpath(p, src)[:-4].replace(os.sep, ".")] = lee(p)
    F["main_app"] = F.pop("main") + "\nreturn true\n"
    for m, a, b in AJUSTES + (TEXTOS if textos else []):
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


def empaca(app):
    """Carpeta .hpappdir en un .zip. La plantilla sale de hp-prime-kit (ver plantilla/)."""
    pl = os.path.join(AQUI, "plantilla")
    with open(os.path.join(pl, "python.hpapp"), "rb") as f:
        b = f.read()
    # memoria y pila que la calculadora reserva para Python (se ven en Shift + Plot)
    viejo = struct.pack("<5I", 0x00890686, 1024, 0, 40000, 0)
    if b.count(viejo) != 1:
        sys.exit("la plantilla python.hpapp cambió")
    b = b.replace(viejo, struct.pack("<5I", 0x00890686, HEAP, 0, PILA, 0))
    d = NOMBRE + ".hpappdir/"
    z = zipfile.ZipFile(os.path.join(AQUI, "build", "Fluidos_II_HP_Prime.zip"), "w", zipfile.ZIP_DEFLATED)

    def pon(n, datos):
        i = zipfile.ZipInfo(n, (2026, 1, 1, 0, 0, 0))          # misma fecha siempre: el .zip solo cambia si cambia la app
        i.compress_type, i.external_attr = zipfile.ZIP_DEFLATED, 0o644 << 16
        z.writestr(i, datos)

    def lee_b(p):
        with open(p, "rb") as f:
            return f.read()
    pon("LEAME.txt", lee(os.path.join(AQUI, "LEAME.txt")).replace("\n", "\r\n").encode("utf-8-sig"))
    pon(d + NOMBRE + ".hpapp", b)
    pon(d + NOMBRE + ".hpappnote", lee_b(os.path.join(pl, "note.hpappnote")))
    pon(d + NOMBRE + ".hpappprgm", lee_b(os.path.join(pl, "program.hpappprgm")))
    pon(d + "icon.png", lee_b(os.path.join(pl, "icon.png")))
    for f in sorted(os.listdir(app)):
        pon(d + f, lee_b(os.path.join(app, f)))
    z.close()
    print("build/Fluidos_II_HP_Prime.zip: %d KB" % (os.path.getsize(z.filename) // 1024))


def main():
    F = fuentes(os.path.join(APP, "src"), True)
    P = traducir(F)
    app = os.path.join(AQUI, "build", "app")
    escribe(app, P)
    for f in os.listdir(os.path.join(AQUI, "base")):
        if f.endswith(".py"):
            shutil.copy(os.path.join(AQUI, "base", f), app)
    print("traducidos %d módulos, %d KB" % (len(P), sum(len(s.encode()) for s in P.values()) // 1024))
    empaca(app)
    if "pruebas" in sys.argv[1:]:
        T = {n: lee(os.path.join(APP, "tests", n + ".lua")) + "\nreturn true\n" for n in ("test_red", "test_calculo", "test_ui", "test_inicio")}
        T["util"] = lee(os.path.join(APP, "tests", "util.lua"))
        T["epanet"] = lee(os.path.join(APP, "tests", "ref", "epanet.lua"))
        F2 = fuentes(os.path.join(APP, "src"), False)
        F2.update(T)
        P = traducir(F2)
        d = os.path.join(AQUI, "build", "pruebas")
        escribe(d, P)
        for f in ("lua_rt.py", "nspire.py"):
            shutil.copy(os.path.join(AQUI, "base", f), d)
        for f in ("mock_nspire.py", "rt_pruebas.py"):
            shutil.copy(os.path.join(AQUI, "pruebas", f), d)
        with open(os.path.join(d, "modulos.txt"), "w") as f:
            f.write(",".join(n.replace(".", "_") for n in F))


if __name__ == "__main__":
    main()
