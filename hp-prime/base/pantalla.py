# pantalla.py - El "gc" de la TI sobre la pantalla de la HP Prime. Se dibuja en G1 y luego se copia a la vista.
import hpprime as hp
from math import sin, cos, pi, ceil

G = 1
ANCHO, ALTO = 320, 240
TAM = {7: 1, 9: 2, 10: 2, 11: 3, 12: 3, 16: 5, 24: 7}      # tamaño de letra de la TI -> de la HP
ALTURA = {1: 10, 2: 12, 3: 14, 5: 18, 7: 22}
_medidas = {1: {}, 2: {}, 3: {}, 5: {}, 7: {}}


def _esc(s):
    if "\\" in s:
        s = s.replace("\\", "\\\\")
    if '"' in s:
        s = s.replace('"', '\\"')
    return s


def _mide(c, f):
    """Ancho de una letra: se mide repetida 8 veces una sola vez y se guarda."""
    try:
        r = hp.eval('TEXTSIZE("' + _esc(c * 8) + '",' + str(f) + ')')
        w = float(r[0]) / 8
        if not 0 < w < 40:
            w = ALTURA[f] * 0.55
    except Exception:
        w = ALTURA[f] * 0.55
    _medidas[f][c] = w
    return w


def ancho(s, f):
    t, m = 0, _medidas[f]
    for c in s:
        w = m.get(c)
        t += _mide(c, f) if w is None else w
    return int(ceil(t))


def texto(s, x, y, f, c, w=320):
    hp.eval('TEXTOUT_P("' + _esc(s) + '",G1,' + str(x) + ',' + str(y) + ',' + str(f) + ',RGB(' + str(c >> 16) + ',' + str((c >> 8) & 255) + ',' + str(c & 255) + '),' + str(w) + ')')


def _copia(d, x, y, sx, o, sy, sy2, w):
    """Copia un rectángulo de ancho w del dibujo o al d."""
    try:
        hp.eval("BLIT_P(G%d,%d,%d,%d,%d,G%d,%d,%d,%d,%d)" % (d, x, y, x + w, y + sy2 - sy, o, sx, sy, sx + w, sy2))
    except Exception:
        pass                                 # sin esto solo se ve una letra asomada


class GC:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.reinicia()

    def reinicia(self):
        self.c, self.f, self.negrita, self.grueso, self.trazos = 0, 2, False, False, False
        self.x0, self.y0, self.x1, self.y1 = 0, 0, self.w, self.h      # recorte: x0 <= x < x1

    def clipRect(self, modo, x=0, y=0, w=0, h=0):
        if modo == "set":
            self.x0, self.y0 = max(0, int(x)), max(0, int(y))
            self.x1, self.y1 = min(self.w, int(x + w)), min(self.h, int(y + h))
        else:
            self.x0, self.y0, self.x1, self.y1 = 0, 0, self.w, self.h

    def setColorRGB(self, r, g, b):
        self.c = (int(r) << 16) | (int(g) << 8) | int(b)

    def setFont(self, fam, est, tam):
        self.f, self.negrita = TAM.get(tam, 2), est == "b" and tam > 11

    def setPen(self, g, e):
        self.grueso, self.trazos = g != "thin", e != "smooth"

    def getStringWidth(self, s):
        return ancho(s, self.f) + (1 if self.negrita else 0)

    def getStringHeight(self, s):
        return ALTURA[self.f]

    def drawString(self, s, x, y, base=None):
        x, y, f = int(x), int(y), self.f
        if not s or x >= self.x1 or y >= self.y1 or y + ALTURA[f] <= self.y0:
            return
        if x < self.x0:                          # se quitan las letras que quedan fuera por la izquierda
            while s and x < self.x0:
                x += int(ceil(ancho(s[0], f)))
                s = s[1:]
            if not s:
                return
        w = self.x1 - x
        # la letra que se asoma del recorte: se guarda esa franja y se repone encima
        z = y + ALTURA[f] + 3
        a = (y, self.y0, 0) if y < self.y0 else None
        b = (self.y1, z, 24) if z > self.y1 and self.y1 < self.h else None
        if a or b:
            w = min(w, ancho(s, f) + 2)
            for q in (a, b):
                q and _copia(2, 0, q[2], x, G, max(0, q[0]), q[1], w)
        texto(s, x, y, f, self.c, w)
        if self.negrita and w > 1:
            texto(s, x + 1, y, f, self.c, w - 1)
        for q in (a, b):
            q and _copia(G, x, max(0, q[0]), 0, 2, q[2], q[2] + q[1] - max(0, q[0]), w)

    def fillRect(self, x, y, w, h):
        x, y = int(x), int(y)
        a, b = min(x + int(w), self.x1), min(y + int(h), self.y1)
        if x < self.x0:
            x = self.x0
        if y < self.y0:
            y = self.y0
        if a > x and b > y:
            hp.fillrect(G, x, y, a - x, b - y, self.c, self.c)

    def drawRect(self, x, y, w, h):
        x, y, w, h = int(x), int(y), int(w), int(h)
        f = self.fillRect
        f(x, y, w + 1, 1)
        f(x, y + h, w + 1, 1)
        f(x, y, 1, h + 1)
        f(x + w, y, 1, h + 1)

    def drawLine(self, x1, y1, x2, y2):
        x1, y1, x2, y2 = int(x1), int(y1), int(x2), int(y2)
        if self.trazos:
            n = int((abs(x2 - x1) + abs(y2 - y1)) // 7)
            if n > 60:
                p = self._corta(x1, y1, x2, y2)       # muy larga: solo lo que se ve
                if p is None:
                    return
                x1, y1, x2, y2 = p
                n = int((abs(x2 - x1) + abs(y2 - y1)) // 7)
            if n > 0:
                dx, dy = (x2 - x1) / n, (y2 - y1) / n
                for i in range(n):
                    self._linea(int(x1 + dx * i), int(y1 + dy * i), int(x1 + dx * (i + 0.55)), int(y1 + dy * (i + 0.55)))
                return
        self._linea(x1, y1, x2, y2)

    def _linea(self, x1, y1, x2, y2):
        if not (self.x0 <= x1 < self.x1 and self.x0 <= x2 < self.x1 and self.y0 <= y1 < self.y1 and self.y0 <= y2 < self.y1):
            p = self._corta(x1, y1, x2, y2)
            if p is None:
                return
            x1, y1, x2, y2 = p
        hp.line(G, x1, y1, x2, y2, self.c)
        if self.grueso:
            if abs(x2 - x1) > abs(y2 - y1):
                if y1 + 1 < self.y1 and y2 + 1 < self.y1:
                    hp.line(G, x1, y1 + 1, x2, y2 + 1, self.c)
            elif x1 + 1 < self.x1 and x2 + 1 < self.x1:
                hp.line(G, x1 + 1, y1, x2 + 1, y2, self.c)

    def _corta(self, x1, y1, x2, y2):
        """Parte visible de la línea (Liang-Barsky) o None"""
        a, b, dx, dy = 0.0, 1.0, x2 - x1, y2 - y1
        for p, q in ((-dx, x1 - self.x0), (dx, self.x1 - 1 - x1), (-dy, y1 - self.y0), (dy, self.y1 - 1 - y1)):
            if p == 0:
                if q < 0:
                    return None
            elif p < 0:
                a = max(a, q / p)
            else:
                b = min(b, q / p)
        if a > b:
            return None
        return int(x1 + a * dx + 0.5), int(y1 + a * dy + 0.5), int(x1 + b * dx + 0.5), int(y1 + b * dy + 0.5)

    def drawPolyLine(self, t):
        n = len(t)
        f = self.drawLine if self.trazos else self._linea
        x, y = int(t[1]), int(t[2])
        for i in range(3, n, 2):
            u, v = t.get(i), t.get(i + 1)
            if u is None or v is None:
                break
            u, v = int(u), int(v)
            f(x, y, u, v)
            x, y = u, v

    def fillPolygon(self, t):
        n = len(t) // 2
        P = [(t[2 * i + 1], t[2 * i + 2]) for i in range(n)]
        a = max(self.y0, int(min([p[1] for p in P])))
        b = min(self.y1 - 1, int(max([p[1] for p in P])))
        lados = []
        for i in range(n):
            (x1, y1), (x2, y2) = P[i - 1], P[i]
            if y1 != y2:
                if y1 > y2:
                    x1, y1, x2, y2 = x2, y2, x1, y1
                lados.append((y1, y2, x1, (x2 - x1) / (y2 - y1)))
        x0, x1, c = self.x0, self.x1, self.c
        # renglones seguidos con los mismos extremos salen como un solo rectángulo
        py = a
        ant = []
        for y in range(a, b + 2):
            X = []
            if y <= b:
                q = y + 0.5 if y < b else y - 0.01
                for l in lados:
                    if l[0] <= q < l[1]:
                        X.append(l[2] + (q - l[0]) * l[3])
                X.sort()
                X = [(max(x0, int(X[i] + 0.5)), min(x1, max(int(X[i] + 0.5), int(X[i + 1] - 0.5)) + 1)) for i in range(0, len(X) - 1, 2)]
            if X != ant:
                for u, v in ant:
                    if v > u:
                        hp.fillrect(G, u, py, v - u, y - py, c, c)
                ant, py = X, y

    def drawArc(self, x, y, w, h, a=0, da=360):
        rx, ry = w / 2, h / 2
        cx, cy = x + rx, y + ry
        n = max(4, int(min(48, 6 + (rx + ry) / 1.5) * abs(da) / 360))
        a, da = a * pi / 180, da * pi / 180 / n
        px, py = int(cx + rx * cos(a) + 0.5), int(cy - ry * sin(a) + 0.5)
        for i in range(1, n + 1):
            u, v = int(cx + rx * cos(a + da * i) + 0.5), int(cy - ry * sin(a + da * i) + 0.5)
            self._linea(px, py, u, v)
            px, py = u, v

    def fillArc(self, x, y, w, h, a=0, da=360):
        rx, ry = w / 2, h / 2
        cx, cy = x + rx, y + ry
        if abs(da) < 360:
            n = max(3, int(24 * abs(da) / 360))
            t = {1: int(cx), 2: int(cy)}
            for i in range(n + 1):
                q = (a + da * i / n) * pi / 180
                t[2 * i + 3], t[2 * i + 4] = int(cx + rx * cos(q) + 0.5), int(cy - ry * sin(q) + 0.5)
            return self.fillPolygon(t)
        for y in range(int(y), int(y + h) + 1):
            q = 1 - ((y - cy) / ry) ** 2 if ry else 0
            if q >= 0:
                d = rx * q ** 0.5
                u = int(cx - d + 0.5)
                self.fillRect(u, y, int(cx + d + 0.5) - u + 1, 1)


def prepara():
    hp.dimgrob(G, ANCHO, ALTO, 0xFFFFFF)
    hp.dimgrob(2, ANCHO, 48, 0xFFFFFF)


def muestra():
    hp.blit(0, 0, 0, G)
