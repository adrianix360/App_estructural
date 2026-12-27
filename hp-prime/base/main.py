# App Fluidos II para HP Prime. Autor: Adrián Castro Ramírez.
# Traducida de la versión para TI-Nspire (carpeta hp-prime del repositorio).
import gc
import hpprime as hp


def _ev(s, d=None):
    try:
        return hp.eval(s)
    except Exception:
        return d


_sep, _dim = _ev("HSeparator"), _ev("TDim")
_ev("HSeparator:=0")                         # punto decimal: sin esto fallan las llamadas con comas


def _avance(i, n):
    hp.fillrect(0, 60, 150, 200, 8, 0x0A5AA8, 0xFFFFFF)
    hp.fillrect(0, 60, 150, 200 * i // n, 8, 0x0A5AA8, 0x0A5AA8)


def _arranca():
    hp.fillrect(0, 0, 0, 320, 240, 0xFFFFFF, 0xFFFFFF)
    _ev('TEXTOUT_P("App Fluidos II",G0,96,96,4,RGB(20,20,20),200)')
    _ev('TEXTOUT_P("Cargando...",G0,128,126,2,RGB(90,90,110),200)')
    L = ("lua_rt", "nspire", "pantalla", "core_modulos", "core_red", "core_metodo", "core_diseno", "ui_graf",
         "ui_dialogo", "ui_paneles", "ui_herramientas", "ui_app")
    for i in range(len(L)):
        _avance(i, len(L))
        __import__(L[i])
        gc.collect()
    import consola
    import pantalla
    pantalla.prepara()
    consola.abre()
    gc.collect()
    consola.corre()


def _error(e):
    """Deja el error a la vista y en error.txt."""
    import sys
    try:
        with open("error.txt", "w") as f:
            sys.print_exception(e, f)
    except Exception:
        pass
    hp.fillrect(0, 0, 0, 320, 240, 0xFFFFFF, 0xFFFFFF)
    s = type(e).__name__ + ": " + str(e)
    y = 60
    for t in ["La app no pudo abrir. Anote este mensaje:"] + [s[i:i + 44] for i in range(0, len(s), 44)][:6] + ["Toque ESC para salir."]:
        _ev('TEXTOUT_P("' + t.replace("\\", "/").replace('"', "'") + '",G0,8,%d,2,RGB(160,0,0),310)' % y)
        y += 18
    while _ev("GETKEY", 4) != 4:
        _ev("WAIT(0.05)")


try:
    _arranca()
except KeyboardInterrupt:
    pass
except BaseException as e:
    _error(e)
finally:
    for _g in range(1, 3):
        try:
            hp.dimgrob(_g, 0, 0, 0)
        except Exception:
            pass
    if _sep is not None:
        _ev("HSeparator:=%d" % int(_sep))
    hp.fillrect(0, 0, 0, 320, 240, 0xFFFFFF, 0xFFFFFF)
    _ev('TEXTOUT_P("App Fluidos II cerrada.",G0,90,100,2,RGB(20,20,20),270)')
    _ev('TEXTOUT_P("Pulse Apps para volver a la lista de aplicaciones.",G0,16,120,2,RGB(90,90,110),300)')
