# lua_rt.py - Lo que Lua hace distinto a Python, para el código que escribe traductor.py.
# Pensado para MicroPython 1.9.4 (HP Prime): sin f-strings, sin módulos aparte de math.
import math

huge = float("inf")
nan = huge - huge
math_huge, math_pi = huge, math.pi
MATH = {}                                    # "math" como tabla: sin math.evalStr (en la Prime no hay CAS desde Python)
math_evalStr = math_getEvalSettings = math_setEvalSettings = None


class Error(Exception):
    """error(valor): el valor puede ser una tabla."""
    def __init__(self, v):
        self.v = v


class Cancelado(BaseException):
    """ESC durante un cálculo: corta la corrutina."""


# ---------------------------------------------------------------- módulos
def pide(nom):
    return __import__(nom.replace(".", "_")).MODULO


# ---------------------------------------------------------------- valores
def nada(*_):
    return None


def t(v):
    return v is not None and v is not False


def y(a, b):
    return a if a is None or a is False else b


def yf(a, b):
    return a if a is None or a is False else b()


def o(a, b):
    return b if a is None or a is False else a


def of(a, b):
    return b() if a is None or a is False else a


def ig(a, b):
    if a is b:
        return a == a if type(a) is float else True
    return type(a) is not dict and type(b) is not dict and a == b


# ---------------------------------------------------------------- varios valores (tuple)
def uno(x):
    if type(x) is tuple:
        return x[0] if x else None
    return x


def v(x):
    return x if type(x) is tuple else (x,)


def rv(x):
    return x[0] if len(x) == 1 else x


def r2(x):
    if type(x) is tuple:
        n_ = len(x)
        return x if n_ == 2 else x[:2] if n_ > 2 else (x + (None, None))[:2]
    return (x, None)


def rn(x, n_):
    x = v(x)
    return x[:n_] if len(x) >= n_ else x + (None,) * (n_ - len(x))


def r3(x):
    return rn(x, 3)


def r4(x):
    return rn(x, 4)


def pri(n_, *x):
    return x[:n_]


def elige(i, *a):
    if i == "#":
        return len(a)
    return rv(a[i - 1:])


# ---------------------------------------------------------------- tablas
def n(x):
    """#x"""
    k = len(x)
    if type(x) is str:
        return k
    while k and x.get(k) is None:
        k -= 1
    return k


def mas(t_, i, x):
    """{ ..., f() }: agrega todos los valores desde la posición i"""
    for q in v(x):
        t_[i] = q
        i += 1
    return t_


def ip(x):
    i = 1
    q = x.get(1)
    while q is not None:
        yield i, q
        i += 1
        q = x.get(i)


def iv(x):
    i = 1
    q = x.get(1)
    while q is not None:
        yield q
        i += 1
        q = x.get(i)


def ii(x):
    i = 1
    while x.get(i) is not None:
        yield i
        i += 1


def siguiente(x, k=None):
    """next(t [, k])"""
    ya = k is None
    for q in x:
        if ya and x[q] is not None and q != "__mt":
            return q, x[q]
        if q == k:
            ya = True
    return None


def pk(x):
    nu, ot = [], []
    for k in x:
        if x[k] is not None and k != "__mt":
            (nu if type(k) is int else ot).append(k)
    nu.sort()
    return nu + ot


def pa(x):
    return [(k, x[k]) for k in pk(x)]


def fr(a, b, p=1):
    """for i = a, b, p"""
    if type(a) is float and a == a and abs(a) < 1e15 and a == int(a):
        a = int(a)
    if type(a) is int and type(p) is int:
        if type(b) is int:
            return range(a, b + (1 if p > 0 else -1), p)
        if b != b:
            return ()
        if abs(b) < 1e15:
            return range(a, (math.floor(b) + 1) if p > 0 else (math.ceil(b) - 1), p)
    return _fr(a, b, p)


def _fr(a, b, p):
    while (a <= b) if p > 0 else (a >= b):
        yield a
        a += p


def table_insert(x, i, q=None):
    k = n(x)
    if q is None:
        x[k + 1] = i
        return
    while k >= i:
        x[k + 1] = x[k]
        k -= 1
    x[i] = q


def table_remove(x, i=None):
    k = n(x)
    if k == 0:
        return None
    if i is None:
        return x.pop(k)
    q = x.get(i)
    while i < k:
        x[i] = x[i + 1]
        i += 1
    x.pop(k, None)
    return q


def table_concat(x, sep="", i=1, j=None):
    return sep.join([s(x[k]) for k in range(i, (n(x) if j is None else j) + 1)])


def table_sort(x, menor=None):
    k = n(x)
    a = [x[i] for i in range(1, k + 1)]
    if menor is None:
        a.sort()
    else:
        a = _ordena(a, menor)
    for i in range(k):
        x[i + 1] = a[i]


def _ordena(a, menor):
    if len(a) < 2:
        return a
    m = len(a) // 2
    p, q = _ordena(a[:m], menor), _ordena(a[m:], menor)
    r, i, j = [], 0, 0
    while i < len(p) and j < len(q):
        if t(uno(menor(q[j], p[i]))):
            r.append(q[j])
            j += 1
        else:
            r.append(p[i])
            i += 1
    return r + p[i:] + q[j:]


def unpack(x, i=1, j=None):
    return rv(tuple([x.get(k) for k in range(i, (n(x) if j is None else j) + 1)]))


def setmetatable(x, m):
    b = m.get("__index")
    if b is not None and b is not m:         # un solo objeto que hereda de b: lo suyo tapa lo heredado
        m = dict(b)
        for k in x:
            if type(k) is str:
                m[k] = x[k]
    x["__mt"] = m
    return x


def mt(ob, m, *a):
    """ob:m(...) cuando no se sabe qué es ob"""
    if type(ob) is dict:
        f = ob.get(m)
        if f is None:
            f = ob["__mt"][m]
        return f(ob, *a)
    return getattr(ob, m)(*a)


# ---------------------------------------------------------------- números
def dv(a, b):
    try:
        return a / b
    except ZeroDivisionError:
        return nan if a == 0 or a != a else huge if a > 0 else -huge


def md(a, b):
    try:
        return a % b
    except ZeroDivisionError:
        return nan


def pw(a, b):
    try:
        if type(b) is float and a < 0 and b != math.floor(b):
            return nan
        return math.pow(a, b)
    except ZeroDivisionError:
        return huge
    except ValueError:
        return huge if a == 0 else nan
    except OverflowError:
        return -huge if a < 0 and b % 2 else huge


def math_floor(x):
    if type(x) is int:
        return x
    try:
        return math.floor(x)
    except (OverflowError, ValueError):
        return x


def math_ceil(x):
    if type(x) is int:
        return x
    try:
        return math.ceil(x)
    except (OverflowError, ValueError):
        return x


def math_rad(x):
    return x * (math.pi / 180)


def math_deg(x):
    return x * (180 / math.pi)


def math_sqrt(x):
    return math.sqrt(x) if x >= 0 else nan


def math_log(x):
    return math.log(x) if x > 0 else -huge if x == 0 else nan


def math_log10(x):
    if x > 0:
        r = math.log10(x)
        q = round(r)
        return float(q) if abs(r - q) < 1e-15 else r
    return -huge if x == 0 else nan


def math_exp(x):
    try:
        return math.exp(x)
    except OverflowError:
        return huge


def _seg(f):
    def g(x, *_):
        try:
            return f(x)
        except (ValueError, OverflowError):
            return nan
    return g


math_sin, math_cos, math_tan = _seg(math.sin), _seg(math.cos), _seg(math.tan)
math_asin, math_acos, math_atan = _seg(math.asin), _seg(math.acos), math.atan
math_abs, math_max, math_min, math_atan2, math_fmod = abs, max, min, math.atan2, math.fmod


def _segh(f, g):
    def h(x):
        try:
            return f(x)
        except (ValueError, OverflowError):
            return g(x)
    return h


def _exp(x):
    return math_exp(x)


def math_sinh(x):
    return (math_exp(x) - math_exp(-x)) / 2


def math_cosh(x):
    return (math_exp(x) + math_exp(-x)) / 2


def math_tanh(x):
    return 1.0 if x > 20 else -1.0 if x < -20 else (math_exp(x) - math_exp(-x)) / (math_exp(x) + math_exp(-x))


def _flota(x):
    """float(x) exacto: MicroPython calcula 1.35 como 135 * 10**-2, que falla en la última cifra; 135 / 100 no."""
    r = float(x)
    k = x.find(".")
    if k < 0 or "e" in x or "E" in x:
        return r
    n_, d = x[:k] + x[k + 1:], len(x) - k - 1
    if len(n_) > 16 or not 0 < d < 16:
        return r
    n_ = int(n_ if n_[-1:].isdigit() else n_ + "0")
    q = n_ / 10 ** d
    return -q if n_ == 0 and x[0] == "-" else q


def num(x, base=None):
    """tonumber"""
    q = type(x)
    if q is int or q is float:
        return x
    if q is not str:
        return None
    x = x.strip()
    if x.isdigit():
        return int(x)
    c = x[1:] if x[:1] in ("-", "+") else x
    if not c or not (c[0].isdigit() or c[0] == "."):
        return None
    try:
        r = _flota(x)
    except ValueError:
        return None
    return int(r) if abs(r) < 1e15 and r == int(r) else r


def s(x):
    """tostring"""
    q = type(x)
    if q is str:
        return x
    if q is int:
        return str(x)
    if q is float:
        if x != x:
            return "nan"
        if x == huge:
            return "inf"
        if x == -huge:
            return "-inf"
        if abs(x) < 1e14 and x == int(x):
            return str(int(x))
        return "%.14g" % x
    if x is None:
        return "nil"
    if x is True:
        return "true"
    if x is False:
        return "false"
    return "table" if q is dict else str(x)


def tipo(x):
    q = type(x)
    if q is int or q is float:
        return "number"
    if q is str:
        return "string"
    if q is dict:
        return "table"
    if x is None:
        return "nil"
    if q is bool:
        return "boolean"
    return "function"


# ---------------------------------------------------------------- errores
def error(x=None, nivel=1):
    raise Error(x)


def _assert(c, m="assertion failed!", *_):
    if c is None or c is False:
        raise Error(m)
    return c


def pcall(f, *a):
    try:
        return (True,) + v(f(*a))
    except Error as e:
        return (False, e.v)
    except Exception as e:
        return (False, _texto(e))


def _texto(e):
    return type(e).__name__ + ": " + str(e)


# ---------------------------------------------------------------- textos
def string_char(*a):
    return "".join([chr(i) for i in a])


def s_len(x):
    return len(x)


def string_rep(x, k):
    return x * int(k)


s_rep = string_rep


def s_sub(x, i, j=-1):
    k = len(x)
    if i < 0:
        i = max(k + i + 1, 1)
    elif i == 0:
        i = 1
    if j < 0:
        j = k + j + 1
    return x[i - 1:j] if j >= i else ""


string_sub = s_sub


def s_byte(x, i=1):
    return ord(x[i - 1]) if 0 < i <= len(x) else None


def string_format(f, *a):
    try:
        for q in a:
            if q is None or q is True or q is False:
                break
        else:
            if "%d" not in f and "%i" not in f and "%s" not in f:
                for q in a:
                    if type(q) is float and (q != q or q in (huge, -huge)):
                        break
                else:
                    return f % a
    except TypeError:
        pass
    r, i, k = [], 0, 0
    while i < len(f):
        c = f[i]
        if c != "%":
            r.append(c)
            i += 1
            continue
        j = i + 1
        while f[j] in "-+ #0123456789.":
            j += 1
        e, c = f[i:j], f[j]
        i = j + 1
        if c == "%":
            r.append("%")
            continue
        q = a[k]
        k += 1
        if c in "di":
            r.append((e + "d") % int(q))
        elif c == "s":
            r.append((e + "s") % s(q))
        elif q != q or q in (huge, -huge):
            r.append((e.split(".")[0].replace("0", "") + "s") % s(q))
        else:
            r.append((e + c) % q)
    return "".join(r)


s_format = string_format


def letras(x):
    return x


def quita_ultima(x):
    return x[:-1]


def quita_primera(x):
    return x[1:]


# Patrones de Lua: los más usados van directos; los demás, por el comparador general.
_RAP = {
    "0+$": lambda x: x.rstrip("0"),
    "%.$": lambda x: x[:-1] if x[-1:] == "." else x,
    "%s": lambda x: "".join(x.split()),
}


def _clase(c, p):
    """¿La letra c cumple la clase %p?"""
    b = p.lower()
    if b == "d":
        r = "0" <= c <= "9"
    elif b == "s":
        r = c in " \t\n\r\f\v"
    elif b == "a":
        r = "a" <= c <= "z" or "A" <= c <= "Z"
    elif b == "w":
        r = "a" <= c <= "z" or "A" <= c <= "Z" or "0" <= c <= "9"
    elif b == "l":
        r = "a" <= c <= "z"
    elif b == "u":
        return ("A" <= c <= "Z") == (p == "u") if p == "u" else not ("A" <= c <= "Z")
    elif b == "p":
        r = c in "!\"#$%&'()*+,-./:;<=>?@[\\]^_`{|}~"
    elif b == "c":
        r = c < " "
    else:
        return c == p
    return r if p == b else not r


def _fin(p, i):
    """Dónde termina el elemento del patrón que empieza en i."""
    c = p[i]
    if c == "%":
        return i + 2
    if c == "[":
        i += 1
        if p[i] == "^":
            i += 1
        while True:
            c = p[i]
            i += 2 if c == "%" else 1
            if p[i] == "]":
                return i + 1
    return i + 1


def _cumple(c, p, i, f):
    q = p[i]
    if q == ".":
        return True
    if q == "%":
        return _clase(c, p[i + 1])
    if q != "[":
        return c == q
    i += 1
    si = True
    if p[i] == "^":
        si = False
        i += 1
    f -= 1
    while i < f:
        if p[i] == "%":
            if _clase(c, p[i + 1]):
                return si
            i += 2
        elif i + 2 < f and p[i + 1] == "-":
            if p[i] <= c <= p[i + 2]:
                return si
            i += 3
        else:
            if p[i] == c:
                return si
            i += 1
    return not si


_prog = {}                                   # patrón -> partes, para no volver a leerlo


def _compila(p):
    """Partes del patrón: (qué, letras ya vistas, texto): qué es "(", ")", "$", "f" o la repetición: "", "?", "*", "+", "-"."""
    r, j, np = [], 1 if p[:1] == "^" else 0, len(p)
    while j < np:
        c = p[j]
        if c == "(" or c == ")" or c == "$" and j + 1 == np:
            r.append((c, None, None))
            j += 1
        elif c == "%" and p[j + 1] == "f":
            f = _fin(p, j + 2)
            r.append(("f", {}, p[j + 2:f]))
            j = f
        else:
            f = _fin(p, j)
            m = p[f] if f < np and p[f] in "?*+-" else ""
            r.append((m, {}, p[j:f]))
            j = f + len(m)
    if len(_prog) > 60:
        _prog.clear()
    _prog[p] = r
    return r


def _va(x, i, P, j, cap):
    """Compara x desde i con las partes P desde j. Devuelve dónde termina o None."""
    np, nx = len(P), len(x)
    while j < np:
        m, v_, q = P[j]
        j += 1
        if m == "":
            if i >= nx:
                return None
            c = x[i]
            r = v_.get(c)
            if r is None:
                r = v_[c] = _cumple(c, q, 0, len(q))
            if not r:
                return None
            i += 1
        elif m == "(":
            cap.append([i, None])
            r = _va(x, i, P, j, cap)
            if r is None:
                cap.pop()
            return r
        elif m == ")":
            for q in reversed(cap):
                if q[1] is None:
                    break
            q[1] = i
            r = _va(x, i, P, j, cap)
            if r is None:
                q[1] = None
            return r
        elif m == "$":
            return i if i == nx else None
        elif m == "f":                       # frontera: la letra de antes no cumple y la siguiente sí
            a, b = x[i - 1] if i else "\0", x[i] if i < nx else "\0"
            if _cumple(a, q, 0, len(q)) or not _cumple(b, q, 0, len(q)):
                return None
        else:
            k, t_ = i, 1 if m == "?" else nx
            while k < nx and (m != "-" or k == i):
                if k - i >= t_:
                    break
                c = x[k]
                r = v_.get(c)
                if r is None:
                    r = v_[c] = _cumple(c, q, 0, len(q))
                if not r:
                    break
                k += 1
            if m == "-":
                while True:
                    r = _va(x, i, P, j, cap)
                    if r is not None:
                        return r
                    if i < nx and _cumple(x[i], q, 0, len(q)):
                        i += 1
                    else:
                        return None
            a = i + 1 if m == "+" else i
            while k >= a:
                r = _va(x, k, P, j, cap)
                if r is not None:
                    return r
                k -= 1
            return None
    return i


# patrones que solo pueden aparecer si el texto tiene esto
_PIDE = {"%s%s+": "  ", "%s%s+%(": "  ", "([;,:])%s%s+": "  ", "%.$": ".", "%s*@%s*": "@", "%*": "*"}


def _busca(x, p, i):
    """(inicio, fin, capturas) de la primera coincidencia desde i, o None"""
    q = _PIDE.get(p)
    if q and q not in x:
        return None
    P = _prog.get(p) or _compila(p)
    if p[:1] == "^":
        cap = []
        f = _va(x, i, P, 0, cap)
        return None if f is None else (i, f, [x[a:b] for a, b in cap])
    m, v_, q = P[0] if P else ("$", None, None)
    nx = len(x)
    while i <= nx:
        if m == "" or m == "+":              # la primera letra decide si vale la pena comparar
            while i < nx:
                c = x[i]
                r = v_.get(c)
                if r is None:
                    r = v_[c] = _cumple(c, q, 0, len(q))
                if r:
                    break
                i += 1
            if i >= nx:
                return None
        cap = []
        f = _va(x, i, P, 0, cap)
        if f is not None:
            return i, f, [x[a:b] for a, b in cap]
        i += 1
    return None


def s_find(x, p, i=1, simple=None):
    if i < 0:
        i = max(1, len(x) + i + 1)
    if simple:
        k = x.find(p, i - 1)
        return None if k < 0 else (k + 1, k + len(p))
    r = _busca(x, p, i - 1)
    return None if r is None else (r[0] + 1, r[1]) + tuple(r[2])


def s_match(x, p, i=1):
    if p == "^%d$":
        return x if len(x) == 1 and "0" <= x <= "9" else None
    r = _busca(x, p, i - 1)
    if r is None:
        return None
    return rv(tuple(r[2])) if r[2] else x[r[0]:r[1]]


def s_gmatch(x, p):
    i = 0
    while True:
        r = _busca(x, p, i)
        if r is None:
            return
        yield rv(tuple(r[2])) if r[2] else x[r[0]:r[1]]
        i = r[1] if r[1] > r[0] else r[1] + 1


def s_gsub(x, p, por, veces=None):
    if por == "":
        f = _RAP.get(p)
        if f:
            return f(x)
    r = _PIDE.get(p)
    if r and r not in x:
        return x
    r, i, k = [], 0, 0
    while i <= len(x) and (veces is None or k < veces):
        q = _busca(x, p, i)
        if q is None:
            break
        a, b, cap = q
        r.append(x[i:a])
        z = x[a:b]
        w = por
        if type(por) is dict:
            w = por.get(cap[0] if cap else z)
        elif type(por) is not str:
            w = uno(por(*(cap or (z,))))
        elif "%" in por:
            w = por.replace("%0", z)
            for c in range(len(cap)):
                w = w.replace("%" + str(c + 1), cap[c])
        r.append(z if w is None or w is False else s(w))
        k += 1
        if b > a:
            i = b
        else:
            r.append(x[a:a + 1])
            i = a + 1
        if p[:1] == "^":
            break
    r.append(x[i:])
    return "".join(r)


string_find, string_match, string_gsub = s_find, s_match, s_gsub


# ---------------------------------------------------------------- corrutinas
# Los cálculos por partes corren de una vez. En cada yield se llama a "aliento", que refresca
# la pantalla de avance y lee ESC; si se cancela, lanza Cancelado.
aliento = None
_corre = None


def coroutine_create(f):
    return {"f": f, "e": "suspended"}


def coroutine_status(c):
    return c["e"]


def coroutine_running():
    return _corre


def coroutine_yield(*_):
    if aliento:
        aliento()


def coroutine_resume(c, *a):
    global _corre
    ant, _corre = _corre, c
    c["e"] = "dead"
    try:
        return (True,) + v(c["f"](*a))
    except Error as e:
        return (False, e.v)
    except Cancelado:
        return (False, "cancelado")
    except MemoryError:
        return (False, "memoria insuficiente (suba Heap en Shift+Plot)")
    except Exception as e:
        return (False, _texto(e))
    finally:
        _corre = ant
