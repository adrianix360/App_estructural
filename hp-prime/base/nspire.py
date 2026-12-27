# nspire.py - Lo que la calculadora TI le ofrece a la app: ventana, temporizador, documento y eventos.
# La pantalla y el teclado los pone consola.py; aquí solo está el estado.
try:
    from hpprime import ticks
except ImportError:
    try:
        from utime import ticks_ms as ticks
    except ImportError:
        from time import monotonic as _m

        def ticks():
            return int(_m() * 1000)


class Estado:
    ancho, alto = 320, 240
    pintar = True               # hay que redibujar
    periodo = None              # temporizador en segundos (None = apagado)
    proximo = 0                 # cuándo toca el siguiente aviso
    cambios = False             # hay algo sin guardar
    menu = None


E = Estado


class Ventana:
    def width(self):
        return E.ancho

    def height(self):
        return E.alto

    def invalidate(self):
        E.pintar = True


def _inicia(seg):
    E.periodo = seg
    E.proximo = ticks() + int(seg * 1000)


def _para():
    E.periodo = None


def _cambio():
    E.cambios = True


def _menu(m):
    E.menu = m


def _lista(nom):
    """var.recall: las listas t, sa y ag de la TI son aquí L1, L2 y L1 de la calculadora."""
    import hpprime
    x = hpprime.eval({"t": "L1", "sa": "L2", "ag": "L1"}[nom])
    return {i + 1: x[i] for i in range(len(x))}


on = {}
var = {"recall": _lista}
platform = {"window": Ventana()}
timer = {"start": _inicia, "stop": _para, "getMilliSecCounter": ticks}
document = {"markChanged": _cambio}
toolpalette = {"register": _menu}
cursor = clipboard = None
