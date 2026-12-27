# Añade a lua_rt lo que solo usan las pruebas (print, os) y corre la prueba traducida.
import sys
import lua_rt as L


def _sale(c=0, *_):
    m = sys.modules.get("mock_nspire")
    if m and m.reg:
        m.reg.close()
    sys.exit(c)


L.print = lambda *a: print(*[L.s(x) for x in a])
L.os_exit = _sale
L.os_getenv = L.nada


def _carga(s):
    s = s.replace("return ", "").replace("^", "**").replace("math.", "L.math_")
    return lambda *_: eval(s, {"L": L})


L.p_loadstring = _carga


class _Archivo:
    def __init__(self, p):
        self.f = open(p)

    def read(self, *_):
        return self.f.read()

    def close(self, *_):
        self.f.close()


L.p_io = {"open": lambda p, *_: _Archivo(p)}
__import__(sys.argv[1])
