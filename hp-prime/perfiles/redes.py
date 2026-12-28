# perfil.py - Botones y dedo de App Fluidos II: lienzo de la red y herramientas por datos.
import lua_rt as L
import nspire as N

E = N.E
D, W, H = L.pide("ui.dialogo"), L.pide("ui.visor"), L.pide("ui.herramientas")
A, Z = L.pide("ui.app"), L.pide("ui.lienzo")


def _her():
    return H["modo"] == "herr"


def numeros():
    """¿La pantalla (sin diálogo) espera números?"""
    return _her() and A.get("mod") is not None and A.get("tab") == 1


def escribiendo():
    return A.get("ed") is not None


def botones():
    if _her():
        return ("Esc", "Red", "Tab", "Fila +" if A.get("tb") else "Guía", "Salir", "Calcular" if A.get("mod") is not None else "Abrir")
    return ("Esc", "Menú", "Tab", "Herram.", "Salir", "Calcular")


def toca(b):
    if b == "Menú":
        N.on["contextMenu"]()
    elif b == "Herram.":
        H["modulos"]()
    elif b == "Red":
        A["cerrar"]()
    elif b == "Fila +":
        A["agregar"]()
    elif b == "Abrir":
        N.on["enterKey"]()
    elif b == "Calcular":
        if _her():
            A["calcular"](2)
        elif E.periodo is None:
            H["calcular"]()


def guia():
    (A if _her() else H)["guia"]()


def arrastra(x, y, u, v):
    """El dedo pasó de (u, v) a (x, y). False: que se mueva como lista."""
    if not _her():
        if L.t(W["activo"]()):
            return False
        if H.get("menu") is None and (H["tool"] == "sel" or Z.get("r")):
            Z["mover"](x - u, y - v)
        else:
            N.on["mouseMove"](x, y)
        return True
    if A.get("mod") is not None and A.get("tab") == 3:
        z = A["est"][A["mod"]["id"]]["z"]
        z["dx"], z["dy"] = z["dx"] + x - u, z["dy"] + y - v
        return True
    return False


def empieza(x, y):
    pass


def suelta():
    """¿Al levantar el dedo se toca donde quedó? (el trazo de un tubo)"""
    return not _her() and H["tool"] != "sel" and not Z.get("r")
