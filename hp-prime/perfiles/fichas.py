# perfil.py - Botones y dedo de las apps por módulos con pestañas (Suelos, Fluidos I, Irrigaciones).
import hpprime as hp
import lua_rt as L
import nspire as N

E = N.E
D, A, M = L.pide("ui.dialogo"), L.pide("ui.app"), L.pide("core.modulos")
_calcula = M["calcular"]


def _avisa(i, *a):
    """Buscar una incógnita repite el módulo muchas veces: se avisa en la pantalla antes de empezar."""
    if (M["d"](i)["c"].get("_inc") or 1) > 1:
        hp.fillrect(0, 90, 100, 140, 24, 0x0A5AA8, 0xFFFFFF)
        hp.eval('TEXTOUT_P("Calculando...",G0,118,105,2,RGB(20,20,20),110)')
    return _calcula(i, *a)


M["calcular"] = _avisa


def _mod():
    return A["pant"] == "modulo"


def numeros():
    """¿La pantalla (sin diálogo) espera números?"""
    return _mod() and A["pe"] == 1


def escribiendo():
    return bool(A.get("buf"))


def botones():
    if _mod():
        return ("Esc", "Menú", "Tab", "Ejemplo" if A["pe"] == 1 else "Guía", "Salir", "Resolver" if A["pe"] == 1 else "Datos")
    return ("Esc", "Menú", "Tab", "Guía", "Salir", "Abrir")


def toca(b):
    if b == "Ejemplo":
        A["ejemplo"]()
    elif b == "Abrir":
        N.on["enterKey"]()
    elif b == "Resolver":
        A["pestana"](2)
    elif b == "Datos":
        A["pestana"](1)


def guia():
    A["ayuda"]()


def arrastra(x, y, u, v):
    """El dedo pasó de (u, v) a (x, y). False: que se mueva como lista."""
    if _mod() and A["pe"] == 3:
        N.on["mouseDown"](x, max(y, 40))     # el lector de la curva sigue al dedo
        return True
    return False


def empieza(x, y):
    pass


def suelta():
    return False
