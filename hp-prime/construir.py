"""Traduce las apps a Python y arma los paquetes para la HP Prime.

  python3 construir.py                     todas las apps de apps.py
  python3 construir.py suelos canales      solo esas
  python3 construir.py pruebas suelos      además traduce las pruebas a build/suelos/pruebas
Cada una queda en build/<app>/app y su paquete en build/<Nombre>_HP_Prime.zip.
"""
import os
import re
import shutil
import struct
import sys
import zipfile

AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, AQUI)
from apps import APPS  # noqa: E402
from traductor import traducir  # noqa: E402

HEAP, PILA = 4096, 80000


def lee(p):
    with open(p, encoding="utf-8") as f:
        return f.read()


def fuentes(app, textos):
    src, C, F = os.path.join(AQUI, "..", app, "src"), APPS[app], {}
    for d, _, fs in os.walk(src):
        for f in fs:
            if f.endswith(".lua"):
                p = os.path.join(d, f)
                F[os.path.relpath(p, src)[:-4].replace(os.sep, ".")] = lee(p)
    F["main_app"] = F.pop("main") + "\nreturn true\n"
    for m, a, b in C["ajustes"] + (C["textos"] if textos else ()):
        if F[m].count(a) != 1:
            sys.exit("%s: ajuste que ya no calza en %s: %s" % (app, m, a))
        F[m] = F[m].replace(a, b)
    return F


def escribe(d, P):
    shutil.rmtree(d, ignore_errors=True)
    os.makedirs(d)
    for n, s in P.items():
        with open(os.path.join(d, n + ".py"), "w", encoding="utf-8") as f:
            f.write(s)


def orden(F):
    """Módulos en el orden en que se cargan (los que se piden al abrir la app)."""
    r = []

    def ve(n):
        if n in r or n not in F:
            return
        for x in re.findall(r'^local [^\n]*?require\("([\w.]+)"\)[^\n]*', F[n], re.M):
            if x != n:
                ve(x)
        r.append(n)
    ve("main_app")
    return [n.replace(".", "_") for n in r if n != "main_app"]


def carpeta(C):
    """Nombre de la carpeta en la calculadora: sin tildes, por si el Connectivity Kit no las acepta."""
    return C["nombre"].replace("ó", "o")


def leame(C):
    """El LEAME.txt del paquete: la parte común con la descripción, el uso y las pruebas de la app."""
    P = lee(os.path.join(AQUI, "leame", C["icono"] + ".txt")).split("\n---\n")
    s = lee(os.path.join(AQUI, "leame", "comun.txt"))
    for k, v in (("INTRO", P[0]), ("USAR", P[1]), ("PROBAR", P[2].rstrip()), ("MAYUS", C["nombre"].upper()), ("APP", carpeta(C))):
        s = s.replace("{%s}" % k, v)
    return s


def empaca(app, C):
    """Carpeta .hpappdir en un .zip. La plantilla sale de hp-prime-kit (ver plantilla/)."""
    pl = os.path.join(AQUI, "plantilla")
    with open(os.path.join(pl, "python.hpapp"), "rb") as f:
        b = f.read()
    # memoria y pila que la calculadora reserva para Python (se ven en Shift + Plot)
    viejo = struct.pack("<5I", 0x00890686, 1024, 0, 40000, 0)
    if b.count(viejo) != 1:
        sys.exit("la plantilla python.hpapp cambió")
    b = b.replace(viejo, struct.pack("<5I", 0x00890686, HEAP, 0, PILA, 0))
    NOMBRE = carpeta(C)
    paquete = NOMBRE.replace(" ", "_") + "_HP_Prime.zip"
    d = NOMBRE + ".hpappdir/"
    z = zipfile.ZipFile(os.path.join(AQUI, "build", paquete), "w", zipfile.ZIP_DEFLATED)

    def pon(n, datos):
        i = zipfile.ZipInfo(n, (2026, 1, 1, 0, 0, 0))          # misma fecha siempre: el .zip solo cambia si cambia la app
        i.compress_type, i.external_attr = zipfile.ZIP_DEFLATED, 0o644 << 16
        z.writestr(i, datos)

    def lee_b(p):
        with open(p, "rb") as f:
            return f.read()
    pon("LEAME.txt", leame(C).replace("\n", "\r\n").encode("utf-8-sig"))
    pon(d + NOMBRE + ".hpapp", b)
    pon(d + NOMBRE + ".hpappnote", lee_b(os.path.join(pl, "note.hpappnote")))
    pon(d + NOMBRE + ".hpappprgm", lee_b(os.path.join(pl, "program.hpappprgm")))
    pon(d + "icon.png", lee_b(os.path.join(pl, "iconos", C["icono"] + ".png")))
    for f in sorted(os.listdir(app)):
        pon(d + f, lee_b(os.path.join(app, f)))
    z.close()
    print("build/%s: %d KB" % (paquete, os.path.getsize(z.filename) // 1024))


def entero(d, s):
    """Los casos que son el comienzo de otra prueba (casos_nudos.lua la carga con loadstring) se escriben completos."""
    m = re.search(r'io\.open\("tests/([\w.]+)".*?src:find\("([^"]+)".*?\\n(return [^"]*)"', s, re.S)
    if not m:
        return s
    s = lee(os.path.join(d, m.group(1))).split(m.group(2))[0]
    return s + "\n" + re.sub(r"(\w+) = \1(, )?", lambda q: q.group() if re.search(r"local [^=\n]*\b" + q.group(1), s) else "", m.group(3))


def arma(n, pruebas):
    C = dict(APPS[n], icono=n)
    F = fuentes(n, True)
    P = traducir(F, C.get("lazos"))
    app = os.path.join(AQUI, "build", n, "app")
    escribe(app, P)
    for f in os.listdir(os.path.join(AQUI, "base")):
        if f.endswith(".py"):
            shutil.copy(os.path.join(AQUI, "base", f), app)
    shutil.copy(os.path.join(AQUI, "perfiles", C["perfil"] + ".py"), os.path.join(app, "perfil.py"))
    with open(os.path.join(app, "info.py"), "w", encoding="utf-8") as f:
        f.write('NOMBRE = "App %s"\nPRECARGA = %r\n' % (C["nombre"], tuple(orden(F))))
    print("%s: %d módulos, %d KB" % (C["nombre"], len(P), sum(len(s.encode()) for s in P.values()) // 1024))
    empaca(app, C)
    if pruebas:
        d = os.path.join(AQUI, "..", n, "tests")
        F = fuentes(n, False)
        for t in C["pruebas"]:
            F[t] = lee(os.path.join(d, t + ".lua")) + "\nreturn true\n"
            for p, a, b in C.get("en_pruebas", ()):
                F[t] = F[t].replace(a, b) if p == t else F[t]
        for t in C["apoyo"]:
            F[t.split("/")[-1]] = entero(d, lee(os.path.join(d, t + ".lua")))
        P = traducir(F, C.get("lazos"), [t.split("/")[-1] for t in C["pruebas"] + C["apoyo"]])
        d = os.path.join(AQUI, "build", n, "pruebas")
        escribe(d, P)
        for f in ("lua_rt.py", "nspire.py"):
            shutil.copy(os.path.join(AQUI, "base", f), d)
        for f in ("mock_nspire.py", "rt_pruebas.py", "json.py"):
            shutil.copy(os.path.join(AQUI, "pruebas", f), d)
        for f in ("ref", "casos"):
            ref = os.path.join(AQUI, "..", n, "tests", f)
            if os.path.isdir(ref):
                shutil.copytree(ref, os.path.join(d, "tests", f))
        with open(os.path.join(d, "modulos.txt"), "w") as f:
            f.write(",".join(n.replace(".", "_") for n in F))


def main():
    a = sys.argv[1:]
    for n in [x for x in a if x != "pruebas"] or APPS:
        arma(n, "pruebas" in a)


if __name__ == "__main__":
    main()
