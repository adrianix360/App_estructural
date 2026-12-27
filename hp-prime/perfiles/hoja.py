# perfil.py - Botones y dedo de las apps por módulos con hoja de datos (Canales, Suelos II).
import lua_rt as L
import nspire as N

E = N.E
D, A = L.pide("ui.dialogo"), L.pide("ui.app")


def numeros():
    """¿La pantalla (sin diálogo) espera números?"""
    return A.get("mod") is not None and A.get("tab") == 1 and not A.get("gal")


def escribiendo():
    return A.get("ed") is not None


def botones():
    m = A.get("mod") is not None
    return ("Esc", "Menú", "Tab", "Fila +" if m and A.get("tb") else "Guía", "Salir", "Calcular" if m and not A.get("gal") else "Abrir")


def toca(b):
    if b == "Fila +":
        A["agregar"]()
    elif b == "Abrir":
        N.on["enterKey"]()
    elif b == "Calcular" and E.periodo is None:
        A["calcular"](2)


def guia():
    A["guia"]()


def arrastra(x, y, u, v):
    """El dedo pasó de (u, v) a (x, y). False: que se mueva como lista."""
    if A.get("mod") is not None and A.get("tab") == 3:
        z = A["est"][A["mod"]["id"]]["z"]
        z["dx"], z["dy"] = z["dx"] + x - u, z["dy"] + y - v
        return True
    return False


def empieza(x, y):
    pass


def suelta():
    return False
