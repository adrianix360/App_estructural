# perfil.py - Botones y dedo de las apps de dibujo (Pórticos, Modal 3D).
import lua_rt as L
import nspire as N

E = N.E
D, W, H, Z = L.pide("ui.dialogo"), L.pide("ui.visor"), L.pide("ui.herramientas"), L.pide("ui.lienzo")
try:
    C = L.pide("ui.camara")                  # solo Modal 3D
except ImportError:
    C = None


def numeros():
    return False


def escribiendo():
    return False


def botones():
    return ("Esc", "Menú", "Tab", "Guía", "Salir", "Modelar" if Z.get("r") else "Calcular")


def toca(b):
    if b == "Menú":
        N.on["contextMenu"]()
    elif b == "Modelar":
        H["modelar"]()
    elif b == "Calcular" and E.periodo is None:
        N.on["charIn"]("r")


def guia():
    N.on["charIn"]("h")


def _mueve():
    return H.get("menu") is None and (H["tool"] == "sel" or bool(Z.get("r")))


def empieza(x, y):
    """Comienza un arrastre: con una herramienta de dibujo, ahí va el primer punto."""
    if not L.t(W["activo"]()) and H.get("menu") is None and not _mueve() and H["tool"] in ("barra", "vent") and L.n(H["pts"]) == 0:
        N.on["mouseDown"](x, y)


def arrastra(x, y, u, v):
    """El dedo pasó de (u, v) a (x, y). False: que se mueva como lista."""
    if L.t(W["activo"]()):
        return False
    if not _mueve():
        N.on["mouseMove"](x, y)
    elif C is None:
        Z["mover"](x - u, y - v)
    elif C["modo"] == "3D":
        C["girar"](u - x, y - v)
    else:
        C["mover"](x - u, y - v)
    return True


def suelta():
    """¿Al levantar el dedo se toca donde quedó? (el trazo de una barra)"""
    return not L.t(W["activo"]()) and not _mueve()
