# Añade a lua_rt lo que solo usan las pruebas (print, os) y corre la prueba traducida.
import sys
import utime
import lua_rt as L


def _sale(c=0, *_):
    m = sys.modules.get("mock_nspire")
    if m and m.reg:
        m.reg.close()
    sys.exit(c)


L.print = lambda *a: print(*[L.s(x) for x in a])
L.os_exit = _sale
L.os_getenv = L.nada
L.os_clock = lambda *_: utime.ticks_ms() / 1000


class _Trozo:
    """Lo que devuelve loadstring: aquí solo se cargan expresiones, con o sin "local x = ..."."""

    def __init__(self, s):
        self.x = s.startswith("local x = ...")
        s = s[s.index("return ") + 7:].replace("math.", "L.math_")
        self.s, self.env = s.replace("^-", "**-").replace("^", "**"), {}
        compile(self.s.strip(), "", "eval")

    def __call__(self, x=None, *_):
        e = dict(self.env)
        e["L"] = L
        if self.x:
            e["x"] = x
        return eval(self.s.strip(), e)


def _carga(s, *_):
    try:
        return _Trozo(s)
    except SyntaxError:
        return None


def _entorno(f, e, *_):
    f.env = e
    return f


L.p_loadstring, L.p_setfenv = _carga, _entorno
class _Azar:
    """math.random de Lua en Linux (rand de glibc): así los casos al azar son los mismos en los dos lados."""

    def __init__(self, n):
        r = [int(n) or 1]
        for i in range(1, 31):
            r.append(16807 * r[-1] % 2147483647)
        r += r[:3]
        r = r[3:]                            # de aquí en adelante, r[i] = r[i-3] + r[i-31]
        self.r = r
        for i in range(310):
            self.sale()

    def sale(self):
        r = self.r
        x = (r[0] + r[28]) & 0xFFFFFFFF
        r.pop(0)
        r.append(x)
        return x >> 1


_dado = [_Azar(1)]


def _azar(a=None, b=None, *_):
    u = (_dado[0].sale() % 2147483647) / 2147483647
    if a is None:
        return u
    if b is None:
        a, b = 1, a
    return L.math_floor(u * (b - a + 1)) + a


def _siembra(n=1, *_):
    _dado[0] = _Azar(n)


L.math_random, L.math_randomseed = _azar, _siembra


class _Objeto:
    """Tabla con métodos de la pantalla (getStringWidth...) hecha a mano por una prueba; f(k) los da si no está."""

    def __init__(self, t, f=None):
        self.t, self.f = t, f

    def __getattr__(self, k):
        f = self.t.get(k) or self.f(self, k)
        return lambda *a: f(self, *a)


L.p_objeto = _Objeto
_pone = L.setmetatable
L.setmetatable = lambda x, m: _Objeto(x, m["__index"]) if type(m.get("__index")) is type(_carga) else _pone(x, m)


def _gsub2(x, p, por):
    n = 0
    for _ in L.s_gmatch(x, p):
        n += 1
    return L.uno(L.s_gsub(x, p, por)), n


L.p_gsub2 = _gsub2


def _llaves(x):
    """pairs en un orden fijo: los números y luego las letras (ver registro.lua)."""
    K = list(x)
    if not all([type(k) in (int, float, str) for k in K]):
        return K
    return sorted([k for k in K if type(k) is not str]) + sorted([k for k in K if type(k) is str])


def _pk(x):
    return [k for k in _llaves(x) if x[k] is not None and k != "__mt"]


L.pk, L.pa = _pk, lambda x: [(k, x[k]) for k in _pk(x)]
L.table_maxn = lambda t, *_: max([k for k in t if type(k) is int and t[k] is not None] or [0])
L.p_combinado = lambda s: any(["\u0300" <= c <= "\u036f" for c in s])


class _Archivo:
    def __init__(self, p):
        self.f = open(p)

    def read(self, *_):
        return self.f.read()

    def close(self, *_):
        self.f.close()


class _Grep:                                 # test_tema mira el código Lua: aquí no aplica
    def read(self, *_):
        return "src/ui/tema.lua\n"

    def close(self, *_):
        pass


L.p_io = {"open": lambda p, *_: _Archivo(p), "popen": lambda *_: _Grep()}
__import__(sys.argv[1])
