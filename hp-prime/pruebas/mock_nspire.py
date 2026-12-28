# Calculadora simulada: la misma de fluidos2/tests/mock_nspire.lua, para correr las pruebas traducidas.
# Con REGISTRO (sys.argv[2]) escribe todo lo dibujado, para compararlo con la versión Lua.
import sys
import nspire as N
import lua_rt as L

W, H = 318, 212
MODS = open("modulos.txt").read().split(",")
ANCHO = {}


def ancho(s, estilo, tam):
    k = (2 / 3) * tam
    if estilo == "b":
        k *= 1.08
    return L.math_ceil(len(s) * k)


class GC:
    def __init__(self, ops):
        self.ops, self.f, self.c = ops, ("sansserif", "r", 11), (0, 0, 0)

    def r(self, *a):
        self.ops.append((a, self.c, self.f))

    def ent(self, *a):
        for x in a:
            if type(x) is not int and not (type(x) is float and x == int(x)):
                raise L.Error("debe ser entero: " + str(a))

    def setFont(self, a, b, c):
        if c not in (7, 9, 10, 11, 12, 16, 24) or b not in ("r", "b", "i", "bi"):
            raise L.Error("letra no permitida")
        self.f = (a, b, c)
        self.r("setFont", a, b, c)

    def setColorRGB(self, a, b, c):
        self.ent(a, b, c)
        if not (0 <= a <= 255 and 0 <= b <= 255 and 0 <= c <= 255):
            raise L.Error("color fuera de 0..255")
        self.c = (a, b, c)
        self.r("setColorRGB", a, b, c)

    def setPen(self, a, b):
        self.r("setPen", a, b)

    def getStringWidth(self, s):
        return ancho(s, self.f[1], self.f[2])

    def drawString(self, s, x, y, b=None):
        if type(s) is not str or b != "top":
            raise L.Error("drawString: " + str(s))
        self.ent(x, y)
        self.r("drawString", s, x, y, b)

    def _4(nom):
        def f(self, a, b, c, d):
            self.ent(a, b, c, d)
            self.r(nom, a, b, c, d)
        return f
    fillRect, drawRect, drawLine = _4("fillRect"), _4("drawRect"), _4("drawLine")

    def drawPolyLine(self, t):
        p = [t[i + 1] for i in range(L.n(t))]
        self.ent(*p)
        self.r("drawPolyLine", p)

    def fillPolygon(self, t):
        p = [t[i + 1] for i in range(L.n(t))]
        self.ent(*p)
        self.r("fillPolygon", p)

    def drawArc(self, *a):
        self.r("drawArc", *a)

    def fillArc(self, *a):
        self.r("fillArc", *a)

    def clipRect(self, m, *a):
        self.r("clipRect", m, *a)


mock = MODULO = {"W": W, "H": H, "timer_running": False}
ops = []
reg = open(sys.argv[2], "w") if len(sys.argv) > 2 else None


def _t(x):
    if type(x) is str:
        return x
    if type(x) is list:
        return "[" + ",".join([_t(q) for q in x]) + "]"
    if x == 0:
        return "0"
    return "%.6g" % x


def anota(s):
    if reg:
        reg.write(s + "\n")


def _inicia(p):
    mock["timer_running"], mock["timer_period"] = True, p


def _marca():
    mock["marked_changed"] += 1


def _para():
    mock["timer_running"] = False


def load_app(ruta=None, op=None):
    for m in list(sys.modules):
        if m in MODS:
            del sys.modules[m]
    N.on.clear()
    N.E.ancho, N.E.alto = W, H
    N.timer["start"], N.timer["stop"] = _inicia, _para
    N.document["markChanged"] = _marca
    _para()
    __import__("main_app")
    f = N.on
    f["construction"]()
    f["resize"](W, H)
    mock["toolpalette_menu"] = N.E.menu
    if not (op and op.get("inicio")):
        f["escapeKey"]()
    mock["env"] = {"on": f, "require": L.pide, "collectgarbage": lambda *_: 0, "var": N.var, "document": N.document,
                   "toolpalette": N.toolpalette, "timer": N.timer, "platform": N.platform}
    return mock["env"]


TEC = {"enter": "enterKey", "esc": "escapeKey", "backspace": "backspaceKey", "delete": "deleteKey", "escape": "escapeKey", "return": "returnKey", "tab": "tabKey", "menu": "contextMenu"}


def key(k):
    if k in ("up", "down", "left", "right"):
        N.on["arrowKey"](k)
    elif k in TEC:
        if TEC[k] in N.on:
            N.on[TEC[k]]()
    else:
        if len(k) != 1:
            raise L.Error("tecla desconocida " + k)
        N.on["charIn"](k)


def click(x, y):
    N.on["mouseDown"](x, y)
    if "mouseUp" in N.on:
        N.on["mouseUp"](x, y)


def grab():
    if "grabDown" in N.on:
        N.on["grabDown"](0, 0)


def paint(*_):
    global ops
    ops = []
    N.on["paint"](GC(ops))
    if reg:
        anota("== pantalla")
        for a, c, f in ops:
            anota(" ".join([_t(q) for q in a]))
    mock["last_ops"] = {}
    for i, (a, c, f) in enumerate(ops):
        d = {j + 1: {n + 1: z for n, z in enumerate(q)} if type(q) is list else q for j, q in enumerate(a)}
        d["color"], d["font"] = {1: c[0], 2: c[1], 3: c[2]}, {1: f[0], 2: f[1], 3: f[2]}
        mock["last_ops"][i + 1] = d
    return mock["last_ops"]


def screen_text(*_):
    r = {}
    for a, c, f in ops:
        if a[0] == "drawString":
            r[len(r) + 1] = {"text": a[1], "x": a[2], "y": a[3], "size": f[2], "style": f[1], "w": ancho(a[1], f[1], f[2]), "h": L.math_ceil(f[2] * 4 / 3), "color": {1: c[0], 2: c[1], 3: c[2]}}
    return r


def has_text(s, *_):
    for t in screen_text().values():
        if s in t["text"]:
            return True, t
    return False


def down(x, y):
    N.on["mouseDown"](x, y)


def up(x, y):
    N.on["mouseUp"](x, y)


def drag(a, b, c, d, n=4):
    down(a, b)
    for i in range(1, n + 1):
        N.on["mouseMove"](L.math_floor(a + (c - a) * i / n + 0.5), L.math_floor(b + (d - b) * i / n + 0.5))
    up(c, d)


# math.evalStr simulado, como en v2/tests/mock_nspire.lua
def _simult(e):
    e = e.replace("approx(simult(", "simult(")
    k = e[e.index("[[") + 2:]
    ks, fs = k.split("]],[[")[:2]
    num = lambda s: float(s.replace("*10^(", "e").replace("(", "").replace(")", ""))
    A = [[num(x) for x in f.split(",")] for f in ks.split("][")]
    for i, x in enumerate(fs[:fs.index("]]")].split("][")):
        A[i].append(num(x))
    n = len(A)
    for k in range(n):
        p = max(range(k, n), key=lambda r: abs(A[r][k]))
        A[k], A[p] = A[p], A[k]
        for r in range(n):
            if r != k:
                f = A[r][k] / A[k][k]
                A[r] = [x - f * y for x, y in zip(A[r], A[k])]
    return "[" + "".join(["[" + ("%.14g" % (A[k][n] / A[k][k])).replace("-", "\u2212") + "]" for k in range(n)]) + "]"


def set_cas(modo=None, *_):
    mock["cas_llamadas"] = 0
    if not modo or modo == "off":
        L.math_evalStr = L.MATH["evalStr"] = None
        return

    def f(e, *_):
        mock["cas_llamadas"] += 1
        mock["cas_ultima"] = e
        if modo == "simult" and "simult(" in e:
            return _simult(e)
        if modo in ("eco", "nil"):
            return e if modo == "eco" else None
        if modo == "error":
            raise L.Error("CAS simulado: fallo")
        if e.startswith("expand("):
            return e[7:-1]
        if e.startswith("(") and ")|x=" in e:
            c, v = e[1:].split(")|x=")
            try:
                return "%.12g" % L.p_loadstring("return " + c.replace("x", "(" + v + ")"))()
            except Exception:
                return None
        return None
    L.math_evalStr = L.MATH["evalStr"] = f


def copia(x):
    if type(x) is dict:
        return {k: copia(q) for k, q in x.items() if q is not None}
    if not (x is None or type(x) in (int, float, str, bool)):
        raise L.Error("save devolvió algo que no se puede guardar")
    return x


mock.update({
    "load_app": load_app, "key": key, "click": click, "move": lambda x, y: N.on["mouseMove"](x, y), "grab": grab,
    "tick": lambda *_: N.on["timer"](), "paint": paint, "screen_text": screen_text, "has_text": has_text,
    "save": lambda *_: copia(N.on["save"]()), "restore": lambda t: N.on["restore"](copia(t)), "dump_ops": lambda *_: None,
    "render_png": lambda *_: 0, "down": down, "up": up, "drag": drag, "set_cas": set_cas, "cas_llamadas": 0, "log": {}, "vars": {},
    "string_width": ancho, "string_height": lambda t, *_: L.math_ceil(t * 4 / 3), "cursor_shape": "default", "invalidated": 0,
    "marked_changed": 0, "strict": True, "toolpalette_enabled": {},
})
