"""Traductor de Lua 5.1 a Python para la HP Prime (MicroPython 1.9.4).

Lee los módulos Lua de una app de la TI-Nspire y escribe un .py por módulo. El código
generado se apoya en base/lua_rt.py, que imita lo que Lua hace distinto a Python.

Cómo se representa cada cosa:
  tabla            dict (las listas usan las llaves 1, 2, 3...); una llave con None vale como ausente
  nil              None
  varios valores   tuple (una tabla nunca es tuple, así que se reconocen al llegar)
  módulo           archivo ui_tema.py con la variable MODULO (lo que devuelve el módulo Lua)
"""
import re

# ------------------------------------------------------------------ léxico
CLAVES = set("and break do else elseif end false for function if in local nil not or repeat return then true until while".split())
FICHA = re.compile(r"""
  (?P<esp>\s+|--\[\[.*?\]\]|--[^\n]*)
 |(?P<num>0[xX][0-9a-fA-F]+|(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?)
 |(?P<nom>[A-Za-z_]\w*)
 |(?P<cad>"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|\[\[.*?\]\])
 |(?P<op>\.\.\.|\.\.|==|~=|<=|>=|[-+*/%^\#<>=(){}\[\];:,.])
""", re.X | re.S)
ESC = {"n": 10, "t": 9, "r": 13, "a": 7, "b": 8, "f": 12, "v": 11, "\\": 92, '"': 34, "'": 39, "\n": 10}


class ErrorLua(Exception):
    pass


def descifrar(s):
    """Texto de una cadena Lua. Los bytes escritos como \\226\\136\\146 se leen como UTF-8."""
    if s.startswith("[["):
        return s[3:-2] if s[2] == "\n" else s[2:-2]
    s = s[1:-1]
    out, i = bytearray(), 0
    while i < len(s):
        c = s[i]
        if c != "\\":
            out += c.encode("utf-8"); i += 1; continue
        m = re.match(r"\d{1,3}", s[i + 1:])
        if m:
            out.append(int(m.group())); i += 1 + m.end()
        elif s[i + 1] in ESC:
            out.append(ESC[s[i + 1]]); i += 2
        else:
            out += s[i + 1].encode("utf-8"); i += 2
    try:
        return out.decode("utf-8")
    except UnicodeDecodeError:
        return "\0bytes:" + out.decode("latin-1")     # patrón sobre bytes sueltos: ver PATRONES


def fichas(src, nombre):
    out, i, lin = [], 0, 1
    while i < len(src):
        m = FICHA.match(src, i)
        if not m:
            raise ErrorLua("%s:%d: no se entiende %r" % (nombre, lin, src[i:i + 20]))
        t, v = m.lastgroup, m.group()
        if t == "nom" and v in CLAVES:
            t = "op"
        if t != "esp":
            out.append((t, v, lin))
        lin += v.count("\n")
        i = m.end()
    out.append(("fin", "", lin))
    return out


# ------------------------------------------------------------------ árbol
class N:
    """Nodo: k = clase; los demás campos dependen de la clase."""
    def __init__(self, k, lin=0, **c):
        self.k, self.lin = k, lin
        self.__dict__.update(c)


class Var:
    def __init__(self, nom, fun, lazo):
        self.nom, self.fun, self.lazo = nom, fun, lazo
        self.py = None
        self.asig = []          # expresiones asignadas (None = desconocida)
        self.capt = False       # usada dentro de otra función
        self.pos = []           # posiciones en que se vuelve a asignar
        self.asig_capt = False  # se asigna desde otra función
        self.esfun = False      # es "local function" o recibe una función literal
        self.tipo_ = 0
        self.usos = self.llamadas = 0


PREC = {"or": (1, 1), "and": (2, 2), "<": (3, 3), ">": (3, 3), "<=": (3, 3), ">=": (3, 3), "~=": (3, 3), "==": (3, 3),
        "..": (5, 4), "+": (6, 6), "-": (6, 6), "*": (7, 7), "/": (7, 7), "%": (7, 7), "^": (10, 9)}


class Analizador:
    def __init__(self, src, nombre):
        self.f, self.i, self.nombre = fichas(src, nombre), 0, nombre
        self.fun, self.amb, self.lazo, self.cuenta = None, None, None, 0

    # fichas
    def ve(self, v): t = self.f[self.i]; return t[0] == "op" and t[1] == v
    def come(self, v):
        if self.ve(v):
            self.i += 1; return True
        return False
    def pide(self, v):
        if not self.come(v):
            t = self.f[self.i]
            raise ErrorLua("%s:%d: se esperaba %r y hay %r" % (self.nombre, t[2], v, t[1]))
    def nom(self):
        t = self.f[self.i]
        if t[0] != "nom":
            raise ErrorLua("%s:%d: se esperaba un nombre y hay %r" % (self.nombre, t[2], t[1]))
        self.i += 1
        return t[1]
    def lin(self): return self.f[self.i][2]
    def pos(self): self.cuenta += 1; return self.cuenta

    # ámbitos
    def declara(self, nom):
        v = Var(nom, self.fun, self.lazo)
        self.amb[0][nom] = v
        self.fun.vars.append(v)
        return v
    def busca(self, nom):
        a = self.amb
        while a:
            if nom in a[0]:
                v = a[0][nom]
                f = self.fun
                while f is not v.fun:
                    f.libres.add(v); v.capt = True; f = f.padre
                return v
            a = a[1]
        return None

    def programa(self):
        f = N("func", 0, params=[], vararg=True, padre=None, vars=[], libres=set(), usa_va=False, nombre=None, pos=0, lazo=None, metodo=False)
        self.fun, self.amb = f, ({}, None)
        f.cuerpo = self.bloque(False)
        if self.f[self.i][0] != "fin":
            raise ErrorLua("%s:%d: sobra %r" % (self.nombre, self.lin(), self.f[self.i][1]))
        return f

    def bloque(self, nuevo=True):
        if nuevo:
            self.amb = ({}, self.amb)
        L = []
        while not (self.f[self.i][0] == "fin" or self.f[self.i][0] == "op" and self.f[self.i][1] in ("end", "else", "elseif", "until")):
            if self.come(";"):
                continue
            s = self.sentencia()
            L.append(s)
            if s.k in ("return", "break"):
                self.come(";"); break
        if nuevo:
            self.amb = self.amb[1]
        return L

    def en_lazo(self, f):
        ant, self.lazo = self.lazo, N("lazo", padre=self.lazo)
        r = f()
        self.lazo = ant
        return r

    def sentencia(self):
        l = self.lin()
        if self.come("if"):
            ramas, sino = [], None
            c = self.expr(); self.pide("then"); ramas.append((c, self.bloque()))
            while True:
                if self.come("elseif"):
                    c = self.expr(); self.pide("then"); ramas.append((c, self.bloque()))
                elif self.come("else"):
                    sino = self.bloque(); self.pide("end"); break
                else:
                    self.pide("end"); break
            return N("if", l, ramas=ramas, sino=sino)
        if self.come("while"):
            c = self.expr(); self.pide("do")
            b = self.en_lazo(self.bloque); self.pide("end")
            return N("while", l, c=c, b=b)
        if self.come("do"):
            b = self.bloque(); self.pide("end")
            return N("do", l, b=b)
        if self.come("repeat"):
            def cuerpo():
                self.amb = ({}, self.amb)
                b = self.bloque(False); self.pide("until")
                c = self.expr()
                self.amb = self.amb[1]
                return b, c
            b, c = self.en_lazo(cuerpo)
            return N("repeat", l, b=b, c=c)
        if self.come("for"):
            noms = [self.nom()]
            if self.come("="):
                a = self.expr(); self.pide(","); b = self.expr()
                p = self.expr() if self.come(",") else None
                self.pide("do")
                def cuerpo():
                    self.amb = ({}, self.amb)
                    v = self.declara(noms[0]); v.asig.append(N("num", l, v="0"))
                    r = self.bloque(); self.amb = self.amb[1]
                    return v, r
                v, r = self.en_lazo(cuerpo); self.pide("end")
                return N("fornum", l, v=v, a=a, b=b, p=p, cuerpo=r)
            while self.come(","):
                noms.append(self.nom())
            self.pide("in"); es = self.exprs(); self.pide("do")
            def cuerpo():
                self.amb = ({}, self.amb)
                vs = [self.declara(n) for n in noms]
                for v in vs: v.asig.append(None)
                r = self.bloque(); self.amb = self.amb[1]
                return vs, r
            vs, r = self.en_lazo(cuerpo); self.pide("end")
            return N("forin", l, vs=vs, es=es, cuerpo=r)
        if self.come("function"):
            t = self.nombre_var(self.nom(), l)
            metodo = False
            while self.ve(".") or self.ve(":"):
                metodo = self.ve(":"); self.i += 1
                t = N("indice", l, o=t, i=N("cad", l, v=self.nom()))
                if metodo: break
            f = self.funcion(metodo, t.i.v if t.k == "indice" else t.nom)
            self.marca(t, f)
            return N("asig", l, ts=[t], es=[f])
        if self.come("local"):
            if self.come("function"):
                v = self.declara(self.nom()); v.esfun = True
                f = self.funcion(False, v.nom); v.asig.append(f)
                return N("local", l, vs=[v], es=[f], fun=True)
            noms = [self.nom()]
            while self.come(","): noms.append(self.nom())
            es = self.exprs() if self.come("=") else []
            vs = [self.declara(n) for n in noms]
            for i, v in enumerate(vs):
                multi = i >= len(es) - 1 and es and es[-1].k in ("llama", "metodo", "va") and (i > len(es) - 1 or len(vs) > len(es))
                v.asig.append(None if multi else es[i] if i < len(es) else N("nil", l))
            return N("local", l, vs=vs, es=es, fun=False)
        if self.come("return"):
            fin = self.f[self.i][0] == "fin" or self.f[self.i][0] == "op" and self.f[self.i][1] in ("end", "else", "elseif", "until", ";")
            es = [] if fin else self.exprs()
            s = N("return", l, es=es); self.fun.__dict__.setdefault("rets", []).append(s)
            return s
        if self.come("break"):
            return N("break", l)
        e = self.sufijos()
        if self.ve("=") or self.ve(","):
            ts = [e]
            while self.come(","): ts.append(self.sufijos())
            self.pide("="); es = self.exprs()
            for i, t in enumerate(ts):
                multi = i >= len(es) - 1 and es[-1].k in ("llama", "metodo", "va") and len(ts) > len(es)
                self.marca(t, None if multi else es[i] if i < len(es) else N("nil", l))
            return N("asig", l, ts=ts, es=es)
        if e.k not in ("llama", "metodo"):
            raise ErrorLua("%s:%d: sentencia no válida" % (self.nombre, l))
        return N("expr", l, e=e)

    def marca(self, t, e):
        if t.k == "var":
            t.v.asig.append(e); t.v.pos.append(self.pos())
            if t.v.fun is not self.fun: t.v.asig_capt = True

    def nombre_var(self, n, l):
        v = self.busca(n)
        return N("var", l, v=v, nom=n) if v else N("global", l, nom=n)

    def funcion(self, metodo, nombre=None):
        f = N("func", self.lin(), params=[], vararg=False, padre=self.fun, vars=[], libres=set(), usa_va=False, nombre=nombre, pos=self.pos(), lazo=self.lazo, metodo=metodo, rets=[])
        ant = (self.fun, self.amb, self.lazo)
        self.fun, self.amb, self.lazo = f, ({}, self.amb), None
        noms = ["self"] if metodo else []
        self.pide("(")
        while not self.come(")"):
            if self.come("..."): f.vararg = True
            else: noms.append(self.nom())
            self.come(",")
        for n in noms:
            v = self.declara(n); v.asig.append(None); f.params.append(v)
        f.cuerpo = self.bloque(); self.pide("end")
        self.fun, self.amb, self.lazo = ant
        return f

    def exprs(self):
        L = [self.expr()]
        while self.come(","): L.append(self.expr())
        return L

    def expr(self, lim=0):
        l = self.lin()
        if self.come("not"): e = N("no", l, e=self.expr(8))
        elif self.come("-"):
            e = self.expr(8)
            e = N("num", l, v="-" + e.v) if e.k == "num" and e.v[0] != "-" else N("neg", l, e=e)
        elif self.come("#"): e = N("largo", l, e=self.expr(8))
        else: e = self.simple()
        while True:
            t = self.f[self.i]
            if t[0] != "op" or t[1] not in PREC or PREC[t[1]][0] <= lim: return e
            self.i += 1
            e = N("bin", t[2], op=t[1], a=e, b=self.expr(PREC[t[1]][1]))

    def simple(self):
        t, v, l = self.f[self.i]
        if t == "num": self.i += 1; return N("num", l, v=v)
        if t == "cad": self.i += 1; return N("cad", l, v=descifrar(v))
        if self.come("nil"): return N("nil", l)
        if self.come("true"): return N("bool", l, v=True)
        if self.come("false"): return N("bool", l, v=False)
        if self.come("..."): self.fun.usa_va = True; return N("va", l)
        if self.come("function"): return self.funcion(False)
        if self.ve("{"): return self.tabla()
        return self.sufijos()

    def tabla(self):
        l = self.lin(); self.pide("{")
        lista, pares, orden = [], [], []
        while not self.come("}"):
            if self.come("["):
                k = self.expr(); self.pide("]"); self.pide("="); pares.append((k, self.expr()))
            elif self.f[self.i][0] == "nom" and self.f[self.i + 1][:2] == ("op", "="):
                k = N("cad", l, v=self.nom()); self.pide("="); pares.append((k, self.expr()))
            else: lista.append(self.expr())
            if not (self.come(",") or self.come(";")) and not self.ve("}"): self.pide("}")
        return N("tabla", l, lista=lista, pares=pares)

    def args(self):
        t = self.f[self.i]
        if t[0] == "cad": self.i += 1; return [N("cad", t[2], v=descifrar(t[1]))]
        if self.ve("{"): return [self.tabla()]
        self.pide("(")
        if self.come(")"): return []
        L = self.exprs(); self.pide(")")
        return L

    def sufijos(self):
        l = self.lin()
        if self.come("("):
            e = self.expr(); self.pide(")")
            if e.k in ("llama", "metodo", "va"): e = N("uno", l, e=e)
        else: e = self.nombre_var(self.nom(), l)
        while True:
            l = self.lin()
            if self.come("."): e = N("indice", l, o=e, i=N("cad", l, v=self.nom()))
            elif self.come("["): i = self.expr(); self.pide("]"); e = N("indice", l, o=e, i=i)
            elif self.come(":"): n = self.nom(); e = N("metodo", l, o=e, m=n, a=self.args())
            elif self.ve("(") or self.ve("{") or self.f[self.i][0] == "cad": e = N("llama", l, f=e, a=self.args())
            else: return e


# ------------------------------------------------------------------ qué funciones devuelven varios valores
S_MULTI = {"gsub", "find", "match", "byte"}
G_MULTI = {"pcall", "select", "unpack", "next"}
S_METODOS = {"gsub", "find", "match", "gmatch", "sub", "byte", "format", "rep", "lower", "upper", "len"}


def recorre(n, f):
    """Visita todos los nodos."""
    if isinstance(n, N):
        f(n)
        for k, v in n.__dict__.items():
            if k not in ("padre", "vars", "libres", "params", "rets", "lazo", "v", "vs"): recorre(v, f)
    elif isinstance(n, (list, tuple)):
        for x in n: recorre(x, f)


class Proyecto:
    """Análisis de todos los módulos juntos."""
    def __init__(self, arboles, pruebas=()):
        self.pruebas = pruebas
        self.campos, self.raros, self.clases, self.heredadas = {}, set(), {}, {}
        self.multi = {}
        metas = []
        def ve(n):
            if n.k == "var": n.v.usos += 1
            elif n.k == "llama" and n.f.k == "var": n.f.v.llamadas += 1
            if n.k == "asig":
                for i, t in enumerate(n.ts):
                    if t.k == "indice" and t.i.k == "cad": self.campo(t.i.v, n.es[i] if i < len(n.es) else None)
            elif n.k == "tabla":
                for k, v in n.pares:
                    if k.k == "cad": self.campo(k.v, v)
        for a in arboles.values():
            recorre(a, ve)
            for s in a.cuerpo:                       # clases: C.__index = C
                if s.k == "asig" and s.ts[0].k == "indice" and s.ts[0].i.k == "cad" and s.ts[0].i.v == "__index": metas.append((a, s.ts[0].o.v))
        for a, c in metas:
            for s in a.cuerpo:
                if s.k == "asig" and s.ts[0].k == "indice" and s.ts[0].o.k == "var" and s.ts[0].o.v is c and s.es[0].k == "func":
                    (self.clases if s.es[0].metodo else self.heredadas)[s.ts[0].i.v] = c

    def campo(self, nom, e):
        if e is None: self.raros.add(nom)
        elif e.k in ("func", "var", "indice", "global"): self.campos.setdefault(nom, []).append(e)
        elif e.k in ("llama", "metodo", "va", "uno"): self.raros.add(nom)
        elif e.k == "bin" and e.op in ("and", "or"): self.campo(nom, e.b); e.op == "or" and self.campo(nom, e.a)

    def f_multi(self, f):
        if f in self.multi: return self.multi[f]
        self.multi[f] = False
        for r in f.rets:
            if len(r.es) > 1 or len(r.es) == 1 and self.e_multi(r.es[0]):
                self.multi[f] = True
                break
        r = self.multi[f]
        if not r: del self.multi[f]                  # puede cambiar si depende de otra en estudio
        return r

    def valor_multi(self, e, vistos=()):
        """¿La función que hay en la expresión e puede devolver varios valores?"""
        if e.k == "func": return self.f_multi(e)
        if e.k == "var":
            v = e.v
            if v in vistos: return False
            if any(x is None for x in v.asig): return True
            return any(self.valor_multi(x, vistos + (v,)) for x in v.asig if x.k != "nil")
        if e.k == "indice":
            if e.o.k == "global" and e.o.nom in ("math", "table", "timer", "document", "platform", "toolpalette"): return False
            if e.o.k == "global" and e.o.nom == "string": return e.i.v in S_MULTI
            if e.i.k != "cad": return True
            n = e.i.v
            if n in vistos: return False
            if n in self.raros or n not in self.campos: return True
            return any(self.valor_multi(x, vistos + (n,)) for x in self.campos[n])
        if e.k == "global": return e.nom in G_MULTI
        if e.k == "bin": return self.valor_multi(e.a, vistos) or self.valor_multi(e.b, vistos)
        return True

    def e_multi(self, e):
        if e.k == "va": return True
        if e.k == "llama": return self.valor_multi(e.f)
        if e.k == "metodo":
            if e.m in NATIVOS: return False
            if e.m in S_METODOS: return e.m in S_MULTI and not (e.m == "match" and self.capturas(e) < 2) and e.m != "byte"
            return self.valor_multi(N("indice", o=N("nil"), i=N("cad", v=e.m)))
        return False

    @staticmethod
    def capturas(e):
        p = e.a[0]
        return len(re.findall(r"(?<!%)\(", p.v)) if p.k == "cad" else 9


# métodos de los objetos de la calculadora (los pone base/nspire.py)
NATIVOS = {"clipRect", "drawArc", "drawLine", "drawPolyLine", "drawRect", "drawString", "fillArc", "fillPolygon", "fillRect",
           "getStringWidth", "getStringHeight", "setColorRGB", "setFont", "setPen", "invalidate", "width", "height"}
# patrones escritos sobre bytes UTF-8, que aquí se vuelven operaciones sobre letras
PATRONES = {
    "[^\x80-\xbf][\x80-\xbf]*$": "quita_ultima", "[%z\x01-\x7f\xc2-\xf4][\x80-\xbf]*$": "quita_ultima",
    "^.[\x80-\xbf]*": "quita_primera", "^[%z\x01-\x7f\xc2-\xf4][\x80-\xbf]*": "quita_primera", "[^\x80-\xbf]": "letras", "[%z\x01-\x7f\xc2-\xf4][\x80-\xbf]*": "letras",
    "\xcc[\x80-\xbf]": "p_combinado", "\xcd[\x80-\xaf]": "p_combinado",        # solo en las pruebas
}
RESERVADAS = set("""False None True and as assert async await break class continue def del elif else except finally for from global
 if import in is lambda nonlocal not or pass raise return try while with print exec
 range len type str int float dict list tuple min max abs L N MODULO""".split())


def hojas(e):
    """Todos los nodos de una expresión."""
    yield e
    for q in vars(e).values():
        for x in q if isinstance(q, list) else [q]:
            if isinstance(x, N): yield from hojas(x)


def exacto(v):
    """El número escrito de modo que MicroPython 1.9.4 lo lea sin error: lee 1.35 como 135 * 10**-2, y la última cifra
    puede quedar mal; en esos casos se escribe 135/1e2."""
    m = re.match(r"^(-?)(\d*)\.?(\d*)(?:[eE]([+-]?\d+))?$", v)
    if not m or not (m.group(3) or m.group(4)): return v
    n, x = int((m.group(2) + m.group(3)) or "0"), int(m.group(4) or 0) - len(m.group(3))
    if n == 0 or n * 10.0 ** x == abs(float(v)) or not -22 <= x < 0: return v
    return "%s%d/1e%d" % (m.group(1), n, -x) if n / float("1e%d" % -x) == abs(float(v)) else v


# ------------------------------------------------------------------ generador
class Generador:
    def __init__(self, arbol, proy, nombre, lazos=None):
        self.lazos = lazos or {}                     # {(módulo, variable): "guarda" o "libre"}, revisado a mano
        self.p, self.nombre, self.arbol = proy, nombre, arbol
        self.sal, self.sang, self.pre = [], 0, []
        self.cuenta = 0
        self.usados = {arbol: set()}
        self.fun = arbol

    def aviso(self, n, s): raise ErrorLua("%s:%d: %s" % (self.nombre, n.lin, s))

    # nombres
    def bautiza(self, v):
        """Nombre Python sin choques con ninguna función que la contenga."""
        n = v.nom
        if n in RESERVADAS or n.startswith("_"): n = n + "_"
        f, prohibidos = v.fun, set()
        while f: prohibidos |= self.usados.setdefault(f, set()); f = f.padre
        base, i = n, 1
        while n in prohibidos: i += 1; n = "%s_%d" % (base, i)
        self.usados.setdefault(v.fun, set()).add(n)
        v.py = n
        return n

    def nuevo(self, p):
        self.cuenta += 1
        return "%s%d" % (p, self.cuenta)

    def pon(self, s): self.sal.append("    " * self.sang + s)

    # tipos: num, str, bool, tabla, func, nil o None
    def tipo(self, e):
        k = e.k
        if k == "num": return "num"
        if k == "cad": return "str"
        if k in ("bool", "no"): return "bool"
        if k in ("tabla", "func", "nil"): return k
        if k in ("neg", "largo"): return "num"
        if k == "bin":
            if e.op in ("+", "-", "*", "/", "%", "^"): return "num"
            if e.op == "..": return "str"
            if e.op not in ("and", "or"): return "bool"
            a, b = self.tipo(e.a), self.tipo(e.b)
            if a and a == b: return a
            if e.op == "or" and e.a.k == "bin" and e.a.op == "and" and b and self.tipo(e.a.a) == "bool" and self.tipo(e.a.b) == b: return b
            return None
        if k == "var":
            v = e.v
            if v.tipo_ == 0:
                v.tipo_ = None
                ts = {self.tipo(x) if x is not None else None for x in v.asig}
                v.tipo_ = ts.pop() if len(ts) == 1 else None
            return v.tipo_
        if k == "llama" and e.f.k == "indice" and e.f.o.k == "global":
            if e.f.o.nom == "math": return "num"
            if e.f.o.nom == "string": return "str" if e.f.i.v in ("format", "rep", "char", "sub") else None
        if k == "llama" and e.f.k == "global" and e.f.nom in ("tostring", "type"): return "str"
        if k == "llama" and e.f.k == "var" and len(e.f.v.asig) == 1:
            x = e.f.v.asig[0]
            if x is not None and x.k == "indice" and x.o.k == "global" and x.o.nom == "math": return "num"
        if k == "metodo":
            if e.m in ("getStringWidth", "width", "height"): return "num"
            if e.m in ("gsub", "sub", "format", "rep", "lower", "upper"): return "str"
        return None

    def pura(self, e):
        """Se puede evaluar antes de tiempo sin efectos ni errores."""
        return e.k in ("num", "cad", "bool", "nil", "var", "tabla") and not (e.k == "tabla" and (e.lista or e.pares))

    # ---- condiciones (dan True o False de Python)
    def cond(self, e):
        k = e.k
        if k == "no":
            if e.e.k == "var" and self.tipo(e.e) is None:
                n = self.var(e.e); return "(%s is None or %s is False)" % (n, n)
            return "(not %s)" % self.cond(e.e)
        if k == "bin" and e.op in ("and", "or"): return "(%s %s %s)" % (self.cond(e.a), e.op, self.cond(e.b))
        t = self.tipo(e)
        if t == "bool": return self.e(e)
        if t in ("num", "str", "tabla", "func"): return "(%s, True)[1]" % self.e(e) if k not in ("num", "cad") else "True"
        if k == "nil": return "False"
        if k == "var":
            n = self.var(e); return "(%s is not None and %s is not False)" % (n, n)
        return "L.t(%s)" % self.e(e)

    # ---- expresión con un solo valor
    def e(self, e):
        s = self.crudo(e)
        if e.k in ("llama", "metodo") and self.p.e_multi(e): return "L.uno(%s)" % s
        if e.k == "va": return "L.uno(%s)" % s
        return s

    def crudo(self, e):
        return getattr(self, "x_" + e.k)(e)

    def x_num(self, e):
        s = exacto(e.v)
        return "(%s)" % s if s[0] == "-" or "/" in s else s
    def x_cad(self, e):
        if e.v.startswith("\0bytes:"): self.aviso(e, "patrón de bytes sin traducción: %r" % e.v)
        return cadena(e.v)
    def x_nil(self, e): return "None"
    def x_bool(self, e): return str(e.v)
    def x_va(self, e): return "_va"
    def x_uno(self, e): return self.e(e.e)
    def x_neg(self, e): return "(-%s)" % self.e(e.e)
    def x_no(self, e): return self.cond(e)
    def x_largo(self, e): return "L.n(%s)" % self.e(e.e)
    def x_var(self, e): return self.var(e)
    def var(self, e):
        if e.v.py is None: self.aviso(e, "variable sin nombre: " + e.nom)
        return e.v.py
    def x_global(self, e):
        n = e.nom
        if n in ("tostring", "tonumber", "type", "pcall", "error", "select", "unpack", "setmetatable", "assert", "print", "next"): return "L." + {"next": "siguiente", "assert": "_assert", "type": "tipo", "tostring": "s", "tonumber": "num", "select": "elige"}.get(n, n)
        if n in ("platform", "timer", "document", "toolpalette", "on", "cursor", "clipboard", "var"): return "N." + n
        if n == "require": return "L.pide"
        if n == "math": return "L.MATH"
        if n in ("loadstring", "setfenv", "io", "arg", "package") and self.nombre in self.p.pruebas: return "L.p_" + n     # en rt_pruebas.py
        self.aviso(e, "global desconocido: " + n)

    def x_indice(self, e):
        if e.o.k == "global" and e.o.nom in ("math", "string", "table", "coroutine", "os"):
            return "L.%s_%s" % (e.o.nom, e.i.v)
        o = self.e(e.o)
        return "%s.get(%s)" % (o, self.e(e.i))

    def x_tabla(self, e):
        P = []
        n = len(e.lista)
        multi = n and self.p.e_multi(e.lista[-1]) or n and e.lista[-1].k == "va"
        for i, v in enumerate(e.lista[:-1] if multi else e.lista): P.append("%d: %s" % (i + 1, self.e(v)))
        for k, v in e.pares: P.append("%s: %s" % (self.e(k), self.e(v)))
        s = "{%s}" % ", ".join(P)
        if multi: return "L.mas(%s, %d, %s)" % (s, n, self.crudo(e.lista[-1]))
        if self.nombre in self.p.pruebas and any(k.k == "cad" and k.v in NATIVOS for k, _ in e.pares): return "L.p_objeto(%s)" % s
        return s

    ARIT = {"+": "+", "-": "-", "*": "*"}
    COMP = {"<": "<", ">": ">", "<=": "<=", ">=": ">="}
    def x_bin(self, e):
        op, a, b = e.op, e.a, e.b
        if op in self.ARIT or op in self.COMP: return "(%s %s %s)" % (self.e(a), op, self.e(b))
        if op == "/":
            if b.k == "num" and float(int(b.v, 16) if b.v[:2] == "0x" else b.v) != 0: return "(%s / %s)" % (self.e(a), self.e(b))
            return "L.dv(%s, %s)" % (self.e(a), self.e(b))
        if op == "%":
            if b.k == "num" and float(b.v) != 0: return "(%s %% %s)" % (self.e(a), self.e(b))
            return "L.md(%s, %s)" % (self.e(a), self.e(b))
        if op == "^":
            if b.k == "num" and b.v == "2" and a.k == "var": n = self.var(a); return "(%s * %s)" % (n, n)
            return "L.pw(%s, %s)" % (self.e(a), self.e(b))
        if op == "..":
            P = []
            def junta(x):
                if x.k == "bin" and x.op == "..": junta(x.a); junta(x.b)
                else: P.append(self.e(x) if self.tipo(x) == "str" else "L.s(%s)" % self.e(x))
            junta(e)
            return "(%s)" % " + ".join(P)
        if op in ("==", "~="):
            si = op == "=="
            for x, y in ((a, b), (b, a)):
                if y.k == "nil": return "(%s %s None)" % (self.e(x), "is" if si else "is not")
                if y.k == "bool": return "(%s %s %s)" % (self.e(x), "is" if si else "is not", y.v)
            ta, tb = self.tipo(a), self.tipo(b)
            A, B = self.e(a), self.e(b)
            if A == B or ta in ("num", "str", "bool") or tb in ("num", "str", "bool"): return "(%s %s %s)" % (A, "==" if si else "!=", B)
            return ("L.ig(%s, %s)" if si else "(not L.ig(%s, %s))") % (A, B)
        # and / or con el valor que dan en Lua
        ta, tb = self.tipo(a), self.tipo(b)
        if op == "and":
            if ta == "bool": return "(%s and %s)" % (self.e(a), self.e(b))
            if a.k == "var" and ta is None: n = self.var(a); return "(%s if %s is None or %s is False else %s)" % (n, n, n, self.e(b))
            if ta in ("num", "str", "tabla", "func"): return self.e(b)
            if self.pura(b): return "L.y(%s, %s)" % (self.e(a), self.e(b))
            return "L.yf(%s, lambda: %s)" % (self.e(a), self.e(b))
        if a.k == "bin" and a.op == "and":                # a and b or c
            tm = self.tipo(a.b)
            if tm in ("num", "str", "tabla", "func") or a.b.k == "bool" and a.b.v: return "(%s if %s else %s)" % (self.e(a.b), self.cond(a.a), self.e(b))
            if tb == "bool" and tm == "bool": return "(%s or %s)" % (self.e(a), self.e(b)) if self.tipo(a.a) == "bool" else "(%s or %s)" % (self.cond(a), self.e(b))
            if a.b.k == "nil": return self.e(b)
            if self.pura(b): return "(L.o(%s, %s) if %s else %s)" % (self.e(a.b), self.e(b), self.cond(a.a), self.e(b))
        if ta == "bool": return "(%s or %s)" % (self.e(a), self.e(b))
        if a.k == "var" and ta is None: n = self.var(a); return "(%s if %s is None or %s is False else %s)" % (self.e(b), n, n, n)
        if ta in ("num", "str", "tabla", "func"): return self.e(a)
        if self.pura(b): return "L.o(%s, %s)" % (self.e(a), self.e(b))
        return "L.of(%s, lambda: %s)" % (self.e(a), self.e(b))

    # ---- llamadas
    def arg(self, L):
        P = [self.e(x) for x in L]
        if L and (L[-1].k == "va"): P[-1] = "*_va"
        elif L and self.p.e_multi(L[-1]): P[-1] = "*L.v(%s)" % self.crudo(L[-1])
        return P

    @staticmethod
    def una(f):
        """¿Función de math de un solo número? Python no acepta los valores que sobran."""
        if f.k == "var" and len(f.v.asig) == 1 and f.v.asig[0] is not None: f = f.v.asig[0]
        return f.k == "indice" and f.o.k == "global" and f.o.nom == "math" and f.i.v not in ("max", "min", "fmod", "atan2", "pow", "random")

    def x_llama(self, e):
        f = e.f
        if f.k == "global":
            if f.nom == "require": return "L.pide(%s)" % self.e(e.a[0])
            if f.nom == "dofile": return 'L.pide("%s")' % re.split(r"[/.]", e.a[0].v)[-2]     # solo en las pruebas
            if f.nom == "tostring": return "L.s(%s)" % self.e(e.a[0])
            if f.nom == "clave": return "id(%s)" % self.e(e.a[0])          # la ponen los ajustes de apps.py
        A = self.e(e.a[0]) if e.a and self.una(f) else ", ".join(self.arg(e.a))
        if f.k == "indice" and f.o.k != "global" or f.k == "indice" and f.o.nom not in ("math", "string", "table", "coroutine", "os"):
            c = self.p.heredadas.get(f.i.v) if f.i.k == "cad" and f.o.k == "var" else None
            if c and f.o.v is not c and f.o.v.fun is not self.arbol:          # función de la clase llamada con un punto
                return '%s["__mt"]["%s"](%s)' % (self.var(f.o), f.i.v, A)
            return "%s[%s](%s)" % (self.e(f.o), self.e(f.i), A)
        if f.k == "func": return "(%s)(%s)" % (self.e(f), A)
        return "%s(%s)" % (self.e(f), A)

    def x_metodo(self, e, uno=False):
        m = e.m
        if m in NATIVOS: return "%s.%s(%s)" % (self.e(e.o), m, ", ".join(self.arg(e.a)))
        if m in S_METODOS:
            o = self.e(e.o)
            if m in ("lower", "upper"): return "%s.%s()" % (o, m)
            if e.a and e.a[0].k == "cad" and e.a[0].v.startswith("\0bytes:"):
                p = PATRONES.get(e.a[0].v[7:])
                if not p: self.aviso(e, "patrón de bytes sin traducción: %r" % e.a[0].v)
                if m == "gsub" and not (e.a[1].k == "cad" and e.a[1].v == ""): self.aviso(e, "reemplazo de bytes no previsto")
                return "L.%s(%s)" % (p, o)
            return "L.s_%s(%s)" % (m, ", ".join([o] + self.arg(e.a)))
        c = self.p.clases.get(m)
        if c and e.o.k == "var":
            o = self.var(e.o)
            return '%s["__mt"]["%s"](%s)' % (o, m, ", ".join([o] + self.arg(e.a)))
        return "L.mt(%s)" % ", ".join([self.e(e.o), '"%s"' % m] + self.arg(e.a))

    # ---- funciones
    def firma(self, f):
        P = ["%s=None" % self.bautiza(v) for v in f.params]
        P.append("*_va" if f.vararg else "*_")
        return ", ".join(P)

    def de_lazo(self, f, propio=None):
        """Variables del lazo que la función debe guardar con su valor de esta vuelta."""
        if not f.lazo or propio and propio.usos == propio.llamadas: return []     # si solo se llama ahí mismo, no hace falta
        r = []
        for v in sorted(f.libres, key=lambda v: v.nom):
            if v.fun is self.fun and v.lazo and v is not propio:
                q = self.lazos.get((self.nombre, v.nom))
                if q == "libre": continue             # la función no sobrevive a la vuelta: comparte la variable
                if not q and (v.asig_capt or any(p > f.pos for p in v.pos)): self.aviso(f, "una función del lazo comparte la variable '%s', que cambia después" % v.nom)
                r.append(v)
        return r

    def x_func(self, f):
        c = f.cuerpo
        guarda = self.de_lazo(f)
        g = "(lambda %s: %%s)(%s)" % (", ".join(v.py for v in guarda), ", ".join(v.py for v in guarda)) if guarda else "%s"
        if not c: return "L.nada"
        if len(c) == 1 and c[0].k in ("return", "expr") and not self.con_funciones(c[0]):
            ant, self.fun = self.fun, f
            self.usados.setdefault(f, set())
            fir = self.firma(f)
            b = self.retorno(c[0].es) if c[0].k == "return" else "L.nada(%s)" % self.crudo(c[0].e)
            self.fun = ant
            return g % ("(lambda %s: %s)" % (fir, b or "None"))
        n = self.nuevo("f")
        self.define(f, n, guarda)
        return n

    def con_funciones(self, n):
        r = []
        recorre(n, lambda x: r.append(x) if x.k == "func" else None)
        return bool(r)

    def define(self, f, n, guarda=()):
        """Escribe la función antes de la sentencia actual."""
        sal, self.sal = self.sal, []
        ant, self.fun = self.fun, f
        sang = self.sang
        self.usados.setdefault(f, set())
        if guarda:
            m = self.nuevo("k")
            self.pon("def %s(%s):" % (m, ", ".join(v.py for v in guarda))); self.sang += 1
        self.pon("def %s(%s):" % (n, self.firma(f)))
        self.sang += 1
        donde = len(self.sal)
        self.cuerpo(f.cuerpo)
        # variables de afuera que esta función cambia
        gl, nl = set(), set()
        def ve(x):
            if x.k == "asig":
                for t in x.ts:
                    if t.k == "var" and t.v.fun is not f and t.v in f.libres: (gl if t.v.fun is self.arbol else nl).add(t.v.py)
        def sin_hijas(x):
            if isinstance(x, N):
                if x.k == "func": return
                ve(x)
                for k, v in x.__dict__.items():
                    if k not in ("padre", "vars", "libres", "params", "rets", "lazo", "v", "vs"): sin_hijas(v)
            elif isinstance(x, (list, tuple)):
                for y in x: sin_hijas(y)
        sin_hijas(f.cuerpo)
        ind = "    " * self.sang
        if nl: self.sal.insert(donde, ind + "nonlocal " + ", ".join(sorted(nl)))
        if gl: self.sal.insert(donde, ind + "global " + ", ".join(sorted(gl)))
        self.sang = sang
        if guarda:
            self.sang += 1; self.pon("return " + n); self.sang -= 1
            self.pon("%s = %s(%s)" % (n, m, ", ".join(v.py for v in guarda)))
        self.fun = ant
        lineas, self.sal = self.sal, sal
        self.pre.extend(lineas)

    # ---- sentencias
    def cuerpo(self, L):
        if not L: self.pon("pass")
        for s in L: self.sentencia(s)

    def suelta(self, s):
        """Escribe primero las funciones que la sentencia necesita y luego la sentencia."""
        self.sal.extend(self.pre); self.pre = []
        self.pon(s)

    def sentencia(self, s):
        ant, self.pre = self.pre, []
        getattr(self, "s_" + s.k)(s)
        assert not self.pre
        self.pre = ant

    def valores(self, es, n):
        """Lista de n expresiones Python, o una sola que da un tuple de n."""
        if len(es) < n and es and (es[-1].k == "va" or self.p.e_multi(es[-1])):
            if len(es) == 1 and es[0].k == "metodo" and es[0].m == "gsub" and n == 2:      # con la cuenta de cambios
                if self.nombre not in self.p.pruebas: self.aviso(es[0], "la cuenta de gsub solo está en las pruebas")
                return "L.p_gsub2(%s)" % ", ".join(self.e(x) for x in [es[0].o] + es[0].a)
            if len(es) == 1: return "L.r%s" % ("%d(%s)" % (n, self.crudo(es[0])) if n < 5 else "n(%s, %d)" % (self.crudo(es[0]), n))
            return "(%s,) + L.rn(%s, %d)" % (", ".join(self.e(x) for x in es[:-1]), self.crudo(es[-1]), n - len(es) + 1)
        P = [self.e(x) for x in es]
        while len(P) < n: P.append("None")
        return pelar(P[0]) if n == 1 else ", ".join(P[:n]) if len(P) <= n else "L.pri(%d, %s)" % (n, ", ".join(P))

    def s_local(self, s):
        if len(s.vs) == 1 and len(s.es) == 1 and s.es[0].k == "func":
            v, f = s.vs[0], s.es[0]
            if s.fun: self.bautiza(v)
            guarda = self.de_lazo(f, v)
            if not s.fun: self.bautiza(v)
            self.define(f, v.py, guarda)
            self.sal.extend(self.pre); self.pre = []
            return
        if s.es:
            r = self.valores(s.es, len(s.vs))
        else: r = " = ".join([]) or None
        for v in s.vs: self.bautiza(v)
        if r is None: self.suelta("%s = None" % " = ".join(v.py for v in s.vs))
        else: self.suelta("%s = %s" % (", ".join(v.py for v in s.vs), r))

    def destino(self, t):
        if t.k == "var": return self.var(t)
        if t.k == "indice": return "%s[%s]" % (self.e(t.o), self.e(t.i))
        if t.k == "global" and t.nom == "_": return "_"            # valor que no interesa
        self.aviso(t, "no se puede asignar a " + t.k)

    def s_asig(self, s):
        if len(s.ts) == 1 and len(s.es) == 1:
            t, x = s.ts[0], s.es[0]
            if t.k == "indice" and t.o.k == "global" and t.o.nom == "math" and self.nombre in self.p.pruebas:   # un CAS simulado
                self.suelta("L.math_%s = %s" % (t.i.v, self.e(x))); return
            if x.k == "func" and x.cuerpo:
                guarda = self.de_lazo(x)
                if t.k == "var" and not guarda:
                    self.define(x, self.var(t)); self.sal.extend(self.pre); self.pre = []; return
                if not guarda and t.k == "indice" and t.i.k == "cad" and t.o.k == "var" and re.match(r"^\w+$", t.i.v):
                    n = "%s_%s" % (t.o.v.py, t.i.v)
                    while n in self.usados[self.arbol] or n in self.usados.setdefault(self.fun, set()): n += "_"
                    self.usados[self.fun].add(n)
                    self.define(x, n); self.suelta("%s = %s" % (self.destino(t), n)); return
            if x.k == "nil" and t.k == "indice": self.suelta("%s.pop(%s, None)" % (self.e(t.o), self.e(t.i))); return
            if x.k == "bin" and x.op in self.ARIT and t.k == "var" and x.a.k == "var" and x.a.v is t.v:
                self.suelta("%s %s= %s" % (self.var(t), x.op, pelar(self.e(x.b)))); return
        r = self.valores(s.es, len(s.ts))
        D = [self.destino(t) for t in s.ts]
        # Lua calcula todos los índices antes de asignar; Python, uno por uno: p[#p + 1], p[#p + 2] = a, b
        for k in range(1, len(D)):
            t = s.ts[k]
            if t.k != "indice": continue
            antes = {x.v for x in s.ts[:k] if x.k == "var"}
            def cambia(e):
                return e.k == "var" and e.v in antes or e.k in ("largo", "indice", "llama", "metodo") or any(
                    cambia(q) for q in vars(e).values() if isinstance(q, N))
            if t.o.k == "var" and t.o.v in antes or t.o.k != "var" and any(x.k == "var" and x.v in antes for x in hojas(t.o)):
                self.aviso(t, "asignación múltiple sobre una tabla que cambia en la misma línea")
            if cambia(t.i):
                self.cuenta += 1
                self.suelta("_i%d = %s" % (self.cuenta, pelar(self.e(t.i))))
                D[k] = "%s[_i%d]" % (self.e(t.o), self.cuenta)
        self.suelta("%s = %s" % (", ".join(D), r))

    def s_expr(self, s): self.suelta(self.crudo(s.e))
    def s_break(self, s): self.pon("break")

    def retorno(self, es):
        if not es: return ""
        if len(es) == 1:
            if es[0].k == "va": return "L.rv(_va)"
            return pelar(self.crudo(es[0]))
        if es[-1].k == "va" or self.p.e_multi(es[-1]): return "(%s,) + L.v(%s)" % (", ".join(self.e(x) for x in es[:-1]), self.crudo(es[-1]))
        return "(%s)" % ", ".join(self.e(x) for x in es)

    def s_return(self, s):
        if self.fun is self.arbol: self.suelta("MODULO = " + self.e(s.es[0])); return
        self.suelta(("return " + self.retorno(s.es)).rstrip())

    def bloque(self, L):
        self.sang += 1; self.cuerpo(L); self.sang -= 1

    def s_do(self, s):
        for x in s.b: self.sentencia(x)

    def s_if(self, s):
        cs = [pelar(self.cond(c)) for c, _ in s.ramas]
        for i, (c, b) in enumerate(s.ramas):
            if i == 0: self.suelta("if %s:" % cs[i])
            else: self.pon("elif %s:" % cs[i])
            self.bloque(b)
        if s.sino: self.pon("else:"); self.bloque(s.sino)

    def s_while(self, s):
        self.suelta("while %s:" % pelar(self.cond(s.c))); self.bloque(s.b)

    def s_repeat(self, s):
        self.suelta("while True:"); self.sang += 1
        for x in s.b: self.sentencia(x)
        self.suelta("if %s: break" % pelar(self.cond(s.c)))
        self.sang -= 1

    @staticmethod
    def entero(e): return e.k == "num" and re.match(r"^-?\d+$", e.v) is not None

    def s_fornum(self, s):
        a, b = pelar(self.e(s.a)), self.e(s.b)
        n = 1 if s.p is None else int(s.p.v) if self.entero(s.p) else None
        def ent(e): return self.entero(e) or e.k == "largo" or e.k == "bin" and e.op in "+-*" and ent(e.a) and ent(e.b)
        if n and ent(s.a) and ent(s.b):
            fin = str(int(s.b.v) + (1 if n > 0 else -1)) if self.entero(s.b) else "%s %s 1" % (b, "+" if n > 0 else "-")
            r = "range(%s, %s%s)" % (a, fin, "" if n == 1 else ", %d" % n)
        else: r = "L.fr(%s, %s%s)" % (a, pelar(b), "" if s.p is None else ", " + pelar(self.e(s.p)))
        self.bautiza(s.v)
        self.suelta("for %s in %s:" % (s.v.py, r)); self.bloque(s.cuerpo)

    def s_forin(self, s):
        e, vs = s.es[0], s.vs
        if len(s.es) == 1 and e.k == "llama" and e.f.k == "global" and e.f.nom in ("ipairs", "pairs"):
            t = pelar(self.e(e.a[0]))
            i = e.f.nom == "ipairs"
            for v in vs: self.bautiza(v)
            if len(vs) == 1: c = "for %s in L.%s(%s):" % (vs[0].py, "ii" if i else "pk", t)
            elif i and vs[0].nom == "_": c = "for %s in L.iv(%s):" % (vs[1].py, t)
            else: c = "for %s, %s in L.%s(%s):" % (vs[0].py, vs[1].py, "ip" if i else "pa", t)
        elif len(s.es) == 1 and e.k == "metodo" and e.m == "gmatch" and len(vs) == max(1, self.p.capturas(e)):
            r = self.crudo(e)
            for v in vs: self.bautiza(v)
            c = "for %s in %s:" % (", ".join(v.py for v in vs), r)
        else: self.aviso(s, "for con un iterador no previsto")
        self.suelta(c); self.bloque(s.cuerpo)

    def todo(self):
        self.pon("import lua_rt as L")
        self.pon("import nspire as N")
        for s in self.arbol.cuerpo: self.sentencia(s)
        return "\n".join(self.sal) + "\n"


def pelar(s):
    """Quita el paréntesis de afuera si abraza toda la expresión."""
    if not (s.startswith("(") and s.endswith(")")): return s
    n, cad, i = 0, None, 0
    while i < len(s):
        c = s[i]
        if cad:
            if c == "\\": i += 1
            elif c == cad: cad = None
        elif c in "\"'": cad = c
        elif c == "(": n += 1
        elif c == ")":
            n -= 1
            if n == 0 and i < len(s) - 1: return s
        elif c == "," and n == 1: return s
        i += 1
    return s[1:-1]


def cadena(s):
    out = ['"']
    for c in s:
        if c in '"\\': out.append("\\" + c)
        elif c == "\n": out.append("\\n")
        elif ord(c) < 32: out.append("\\x%02x" % ord(c))
        else: out.append(c)
    return "".join(out) + '"'


def traducir(fuentes, lazos=None, pruebas=()):
    """fuentes: {nombre con puntos: código Lua}. Devuelve {nombre de archivo sin .py: código Python}."""
    arb = {n: Analizador(s, n).programa() for n, s in fuentes.items()}
    p = Proyecto(arb, pruebas)
    return {n.replace(".", "_"): Generador(a, p, n, lazos).todo() for n, a in arb.items()}
