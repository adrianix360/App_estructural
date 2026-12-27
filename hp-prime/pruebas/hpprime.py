# Doble de prueba del módulo hpprime: ejecuta un guion de toques y teclas y anota lo dibujado.
# Lo usa pruebas/simula.py, que convierte lo anotado en imágenes.
import gc
import sys
import utime
import lua_rt
from anchos import ANCHOS
from guion import GUION

ticks = utime.ticks_ms
_e = eval
sal = open("dibujos.txt", "w")
ops = {0: [], 1: [], 2: []}
cola, boton, paso = [], [None], [0]
cuenta = {"n": 0, "texto": 0}


def _a(g, *x):
    cuenta["n"] += 1
    ops[g].append(x)


def dimgrob(g, w, h, c=0):
    ops[g] = []


def fillrect(g, x, y, w, h, b, f):
    assert all([type(q) is int for q in (x, y, w, h, b, f)]) and w >= 0 and h >= 0, "fillrect"
    if x == 0 and y == 0 and w == 320 and h >= 220:
        ops[g] = []
    _a(g, "r", x, y, w, h, b, f)


def line(g, a, b, c, d, col):
    assert all([type(q) is int for q in (a, b, c, d, col)]) and 0 <= a < 320 and 0 <= c < 320 and 0 <= b < 240 and 0 <= d < 240, "line"
    _a(g, "l", a, b, c, d, col)


def blit(d, x, y, o):
    ops[d], ops[o] = ops[o], []             # la app redibuja todo en cada pasada


def keyboard():
    return 0


def _w(s, f):
    m = ANCHOS[f]
    return int(sum([m.get(c, 99 if ord(c) > 126 else 6) for c in s]) + 0.999)


faltan = set()
vacias = [0]


def eval(s):
    if s.startswith("TEXTOUT_P("):
        i = 11
        t = ""
        while s[i] != '"':
            if s[i] == "\\":
                i += 1
            t += s[i]
            i += 1
        g, x, y, r = s[i + 2:-1].split(",", 3)
        f, r = r.split(",RGB(")
        r, w = r.split("),")
        r = [int(q) for q in r.split(",")]
        cuenta["texto"] += 1
        if "Error interno" in t or " nil " in " " + t + " " or "None" in t:
            print("MAL:", t)
        for c in t:
            if c not in ANCHOS[2]:
                faltan.add(c)
        _a(int(g[1]), "t", t, int(x), int(y), int(f), r[0] * 65536 + r[1] * 256 + r[2], int(w))
        return 0
    if s.startswith("BLIT_P("):              # solo guardar una franja de G1 en G2 y reponerla
        q = s[7:-1].split(",")
        d, o = q[0], q[5]
        q = [int(i) for i in q[1:5] + q[6:]]
        assert (d, o) in (("G1", "G2"), ("G2", "G1")) and q[0] < q[2] <= 320 and 0 <= q[1] < q[3] <= (240 if d == "G1" else 48) and q[2] - q[0] == q[6] - q[4] and q[3] - q[1] == q[7] - q[5], s
        _a(1, "g" if d == "G2" else "p", *q)
        return 0
    if s.startswith("TEXTSIZE("):
        t, f = s[10:-1].rsplit('",', 1)
        return [_w(t.replace('\\"', '"').replace("\\\\", "\\"), int(f)), 12]
    if s == "GETKEY":
        vacias[0] = 0 if cola else vacias[0] + 1
        if vacias[0] > 40:                   # con una animación la app no descansa: el guion sigue igual
            vacias[0] = 0
            if not _ocupada():
                _sigue()
        return cola.pop(0) if cola else -1
    if s == "MOUSE":
        b = boton[0]
        if b:
            p = b.pop(0)
            return [[p[0], p[1], p[0], p[1], 0], []]
        return [[], []]
    if s.startswith("WAIT"):
        _sigue()
        return 0
    if s in ("HSeparator", "TDim"):
        return 0
    return 0


def _ocupada():
    """La app está en un cálculo largo: el guion espera a que termine."""
    m = sys.modules.get("ui_estado")
    return m is not None and lua_rt.pide("ui.estado").get("tarea") is not None


def _fin():
    if True:
        sal.write("('fin', %r)\n" % (cuenta,))
        sal.close()
        print("letras sin medida:", faltan)
        raise KeyboardInterrupt


def _sigue():
    if boton[0]:
        return
    if paso[0] >= len(GUION):
        _fin()
    g = GUION[paso[0]]
    paso[0] += 1
    if g[0] == "tecla":
        cola.extend(g[1:])
    elif g[0] == "toque":
        boton[0] = [(g[1], g[2])] * 2
    elif g[0] == "arrastre":
        a, b, c, d = g[1:]
        boton[0] = [(a + (c - a) * i // 6, b + (d - b) * i // 6) for i in range(7)]
    elif g[0] == "ve":
        t = [o[1] for o in ops[0] if o[0] == "t"]
        if not any([g[1] in q for q in t]):
            print("MAL: no se ve", g[1], "en el paso", paso[0], t[:40])
    elif g[0] == "espera":
        utime.sleep_ms(g[1])
        GUION.insert(paso[0], ("nada",))
    elif g[0] == "foto":
        gc.collect()
        print("foto", g[1], gc.mem_alloc() // 1024, "KB", len(ops[0]), len(ops[1]), cuenta["n"])
        sal.write("(%r, [" % g[1])
        for o in ops[0]:
            sal.write("%r," % (o,))
        sal.write("])\n")
