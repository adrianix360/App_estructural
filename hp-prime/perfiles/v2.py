# perfil.py - Botones y dedo de la App Estructural.
import lua_rt as L
import nspire as N

D, H, R, V = L.pide("ui.dialogo"), L.pide("ui.herramientas"), L.pide("ui.resultados"), L.pide("ui.vista")


class _S:
    traza = False


def numeros():
    return False


def escribiendo():
    return False


def botones():
    return ("Esc", "Menú", "Método" if R.get("modo") == "mem" else "Tab", "Guía", "Salir", "Modelar" if R.get("modo") else "Resolver")


def toca(b):
    if b == "Método":
        N.on["tabKey"]()
    elif b == "Modelar":
        N.on["charIn"]("1")
    elif b == "Resolver":
        N.on["charIn"]("r")


def guia():
    H["ayuda"]()


def empieza(x, y):
    """El dedo hace de botón del ratón: mueve la vista o el nodo que agarró."""
    r = V["rect"]
    if R.get("modo") != "mem" and r["y"] <= y < r["y"] + r["h"]:
        _S.traza = True
        N.on["mouseMove"](x, y)
        N.on["mouseDown"](x, y)


def arrastra(x, y, u, v):
    """El dedo pasó de (u, v) a (x, y). False: que se mueva como lista."""
    if not _S.traza:
        return R.get("modo") != "mem"
    N.on["mouseMove"](x, y)
    _S.xy = x, y
    return True


def suelta():
    if _S.traza:
        _S.traza = False
        N.on["mouseUp"](*_S.xy)
    return False
