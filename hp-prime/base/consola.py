# consola.py - Teclado, pantalla táctil, barra de abajo, guardado y ciclo principal en la HP Prime.
import gc
import hpprime as hp
import lua_rt as L
import nspire as N
import pantalla as P

E = N.E
BARRA = 20                                   # alto de la barra táctil de abajo
E.ancho, E.alto = 320, 240 - BARRA

# ---------------------------------------------------------------- teclado
# código de tecla -> letra impresa en la tecla (con ALPHA)
LETRAS = {14: "a", 15: "b", 16: "c", 17: "d", 18: "e", 20: "f", 21: "g", 22: "h", 23: "i", 24: "j", 25: "k", 26: "l",
          27: "m", 28: "n", 29: "o", 31: "p", 32: "q", 33: "r", 34: "s", 35: "t", 37: "u", 38: "v", 39: "w", 40: "x",
          42: "y", 43: "z", 49: " "}
CIFRAS = {32: "7", 33: "8", 34: "9", 35: "/", 37: "4", 38: "5", 39: "6", 40: "*", 42: "1", 43: "2", 44: "3", 45: "-",
          47: "0", 48: ".", 49: " ", 50: "+"}
CUENTAS = {20: "^", 26: "\u00b2", 27: "-", 29: ",", 31: "e"}       # solo donde se escriben números
SHIFT = {26: "\u221a(", 44: "\u03c0", 28: ")"}
FLECHA = {2: "up", 12: "down", 7: "left", 8: "right"}
ESC, ENTER, DEL, ALPHA, MAYUS, MENU = 4, 30, 19, 36, 41, 13
SALIR = (0, 5, 10)                           # Apps, Home, CAS
REPITE = (2, 12, 7, 8, 19)

D = I = F = None                             # diálogos e inicio de la app; F: perfil.py, lo propio de cada app


class S:                                     # estado del teclado y del dedo
    alpha = shift = False
    antes = 0
    visto = {}
    rep, t_rep = -1, 0
    dedo = None                              # (x, y) al tocar
    ult = None
    movio = False
    paren = 0
    t_cambio = 0
    fin = False
    gc = None
    t_pinta = 0


def _gk():
    try:
        return int(hp.eval("GETKEY"))
    except Exception:
        return -1


def teclas():
    """Códigos de las teclas pulsadas desde la última vez, con repetición de flechas y borrar."""
    r, t = [], N.ticks()
    v = S.visto
    k = _gk()
    while k >= 0 and len(r) < 12:
        if t - v.get(k, -1000) > 160 or v.get(-1 - k) == 1:     # la misma pulsación no se cuenta por las dos vías
            r.append(k)
            v[k], v[-1 - k] = t, 1
        k = _gk()
    m = hp.keyboard()
    n = m & ~S.antes
    S.antes = m
    k = 0
    while n:
        if n & 1:
            if k not in r and (t - v.get(k, -1000) > 160 or v.get(-1 - k) == 2):
                r.append(k)
                v[k], v[-1 - k] = t, 2
            if k in REPITE:
                S.rep, S.t_rep = k, t + 400
        n >>= 1
        k += 1
    if S.rep >= 0:
        if not m & (1 << S.rep):
            S.rep = -1
        elif t >= S.t_rep:
            r.append(S.rep)
            S.t_rep = t + 90
    return r


def dedo():
    """(x, y) si se está tocando la pantalla, o None"""
    try:
        m = hp.eval("MOUSE")
        f = m[0]
        if type(f) is not list:
            f = m
        if len(f) >= 2 and f[0] >= 0 and f[1] >= 0:
            return int(f[0]), int(f[1])
    except Exception:
        pass
    return None


# ---------------------------------------------------------------- qué hay en pantalla
def numeros():
    """¿Se escriben números? (campo de un diálogo o datos de una herramienta)"""
    d = D["activo"]()
    if d is not None:
        if d["kind"] != "form":
            return False
        return d["campos"][d["idx"]].get("tipo") != "texto"
    return F.numeros()


def pulsa(k):
    on = N.on
    if I.get("activa"):
        on["escapeKey"]()
        return
    if k == ALPHA:
        S.alpha = not S.alpha
        return
    if k == MAYUS:
        S.shift = not S.shift
        return
    al, sh = S.alpha, S.shift
    S.alpha = S.shift = False
    if k == ESC:
        S.paren = 0
        on["escapeKey"]()
    elif k == ENTER:
        S.paren = 0
        on["enterKey"]()
    elif k in FLECHA:
        on["arrowKey"](FLECHA[k])
    elif k == DEL:
        on["backspaceKey"]()
    elif k == MENU:
        _menu()
    elif k in SALIR:
        S.fin = True
    elif k == 11 or k == 9:                  # Num, View
        on["tabKey"]()
    elif k == 3:                             # Help
        _guia()
    else:
        c = None
        if al:
            c = LETRAS.get(k)
        elif sh:
            c = SHIFT.get(k)
        elif numeros():
            if k == 28:                      # la tecla ( ) abre o cierra según lo que falte
                c = ")" if S.paren > 0 else "("
            else:
                c = CUENTAS.get(k) or CIFRAS.get(k)
                if k == 31 and D["activo"]() is None and not F.escribiendo():
                    return                   # la E de un número va después de una cifra; sola sería el atajo "ejemplo"
        else:
            c = CIFRAS.get(k)
        if c is None:
            c = LETRAS.get(k)
        if c:
            if c[-1] == "(":
                S.paren += 1
            elif c == ")":
                S.paren = max(0, S.paren - 1)
            d = D["activo"]()
            if al and d is not None and d["kind"] == "form" and not numeros():
                c = c.upper()                # nombres
            for q in c:                      # "\u221a(" son dos letras
                on["charIn"](q)


def _guia():
    if D["activo"]() is None:
        F.guia()
        E.pintar = True


def _menu():
    """La tecla menu de la TI: el menú propio de la app o, si no tiene, el del documento en dos listas."""
    if "contextMenu" in N.on:
        N.on["contextMenu"]()
        return
    if D["activo"]() is not None or not E.menu:
        return
    M = [E.menu[i] for i in range(1, L.n(E.menu) + 1)]
    if len(M) == 1:
        _submenu(M[0])
    else:
        D["menu"]({"titulo": "Menú", "items": _tabla([m[1] for m in M]), "ancho": 250, "elegir": lambda i, *_: _submenu(M[i - 1])})
    E.pintar = True


def _tabla(a):
    return {i + 1: a[i] for i in range(len(a))}


def _submenu(m):
    P = [m[i] for i in range(2, L.n(m) + 1) if type(m[i]) is dict]
    D["menu"]({"titulo": m[1], "items": _tabla([p[1] for p in P]), "ancho": 300, "elegir": lambda i, *_: P[i - 1][2]()})
    E.pintar = True


# ---------------------------------------------------------------- barra de abajo
def botones():
    if D["activo"]() is not None:
        return ("Esc", "", "Campo", "", "", "Enter")
    return F.botones()


def toca_barra(x):
    b = botones()[min(5, x * 6 // 320)]
    on = N.on
    if b == "Esc":
        pulsa(ESC)
    elif b == "Menú":
        _menu()
    elif b == "Tab" or b == "Campo":
        on["tabKey"]()
    elif b == "Enter":
        on["enterKey"]()
    elif b == "Guía":
        _guia()
    elif b == "Salir":
        S.fin = True
    else:
        F.toca(b)
    E.pintar = True


def pinta_barra():
    y = 240 - BARRA
    hp.fillrect(P.G, 0, y, 320, BARRA, 0x1E2430, 0x1E2430)
    B = botones()
    if S.alpha or S.shift:
        B = (("ALPHA" if S.alpha else "SHIFT"),) + B[1:]
    for i in range(6):
        s = B[i]
        x = i * 320 // 6
        if s:
            c = 0xE07A00 if i == 0 and (S.alpha or S.shift) else 0x0A5AA8 if i == 5 else 0x3A4456
            hp.fillrect(P.G, x + 1, y + 1, 51, BARRA - 2, c, c)
            P.texto(s, x + 1 + max(1, (51 - P.ancho(s, 1)) // 2), y + 5, 1, 0xFFFFFF, 50)


# ---------------------------------------------------------------- pintar
def pinta():
    E.pintar = False
    g = S.gc
    g.reinicia()
    N.on["paint"](g)
    pinta_barra()
    P.muestra()
    S.t_pinta = N.ticks()


def aliento():
    """Durante un cálculo largo: muestra el avance y atiende ESC."""
    esc = False
    for k in teclas():
        if k == ESC:
            esc = True
    d = dedo()
    if d and d[1] >= 240 - BARRA and d[0] < 54:
        esc = True
    if esc:
        N.on["escapeKey"]()
        raise L.Cancelado()
    if N.ticks() - S.t_pinta > 700:
        pinta()


# ---------------------------------------------------------------- dedo
def _arrastra(x, y):
    """Mueve el dibujo o la lista mientras el dedo se arrastra."""
    u, v = S.ult
    if I.get("activa"):
        return
    if D["activo"]() is None and F.arrastra(x, y, u, v):
        S.ult = (x, y)
        E.pintar = True
        return
    if abs(y - v) >= 14:
        N.on["arrowKey"]("up" if y > v else "down")
        S.ult = (x, y)


def toque():
    d = dedo()
    if d is None:
        if S.dedo is not None:
            x, y = S.ult if S.movio else S.dedo
            tocar = not S.movio
            if S.movio and S.dedo[1] < 240 - BARRA and not I.get("activa") and D["activo"]() is None and F.suelta():
                tocar = True                 # el trazo termina donde se levanta el dedo
            S.dedo = None
            if tocar:
                if I.get("activa"):
                    N.on["escapeKey"]()
                elif y >= 240 - BARRA:
                    toca_barra(x)
                else:
                    N.on["mouseMove"](x, y)
                    N.on["mouseDown"](x, y)
                    if "mouseUp" in N.on:
                        N.on["mouseUp"](x, y)
        return False
    if S.dedo is None:
        S.dedo = S.ult = d
        S.movio = False
    elif S.movio or abs(d[0] - S.dedo[0]) + abs(d[1] - S.dedo[1]) > 9:
        if not S.movio and S.dedo[1] < 240 - BARRA and not I.get("activa") and D["activo"]() is None:
            F.empieza(S.dedo[0], S.dedo[1])
        S.movio = True
        if S.dedo[1] < 240 - BARRA:
            _arrastra(min(d[0], 319), min(d[1], E.alto - 1))
    return True


# ---------------------------------------------------------------- guardado
# Dos archivos por turno: si la calculadora se apaga a medio guardar, queda el anterior.
def _cifras(x):
    """El número con las cifras que al leerlo dan el mismo valor (ver L._flota)."""
    s = "%.15g" % x
    if "." in s and "e" not in s and L._flota(s) == x:
        k = s.find(".")
        return "%d/%d" % (int(s[:k] + s[k + 1:]), 10 ** (len(s) - k - 1))
    return "%.17g" % x


def _txt(x, f):
    q = type(x)
    if q is dict:
        f.write("{")
        for k in x:
            if x[k] is not None:
                _txt(k, f)
                f.write(":")
                _txt(x[k], f)
                f.write(",")
        f.write("}")
    elif q is float:
        f.write("H" if x == L.huge else "-H" if x == -L.huge else "None" if x != x else _cifras(x))
    elif q is str:
        f.write('"' + x.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"')
    else:
        f.write(str(x))


def _lee(i):
    try:
        with open("datos%d.txt" % i, "r") as f:
            s = f.read()
        if not s.endswith("#fin"):
            return None
        return eval(s[:-4], {"H": L.huge})
    except Exception:
        return None


class _G:
    n = 0


def guarda():
    E.cambios = False
    try:
        x = N.on["save"]()
        with open("datos%d.txt" % (_G.n % 2), "w") as f:
            _txt({"n": _G.n, "d": x}, f)
            f.write("#fin")
        _G.n += 1
        return True
    except Exception as e:
        print("No se pudo guardar:", e)
        return False


def recupera():
    a = [x for x in (_lee(0), _lee(1)) if x]
    if not a:
        return
    x = a[0] if len(a) == 1 or a[0]["n"] > a[1]["n"] else a[1]
    _G.n = x["n"] + 1
    try:
        N.on["restore"](x["d"])
    except Exception as e:
        print("No se pudo leer lo guardado:", e)


# ---------------------------------------------------------------- ciclo principal
def fallo(e):
    """Un error de la app no la cierra: se avisa y se sigue."""
    try:
        import sys
        with open("error.txt", "w") as f:
            sys.print_exception(e, f)
    except Exception:
        pass
    try:
        D["aviso"]("Error interno: " + str(e) + ". Anote qué estaba haciendo.", "Aviso")
        E.pintar = True
    except Exception:
        pass


def paso():
    """Una vuelta: teclas, dedo, temporizador y dibujo. Devuelve si hubo actividad."""
    act = False
    for k in teclas():
        act = True
        E.pintar = True
        pulsa(k)
        if S.fin:
            return True
    if toque():
        act = True
    if S.fin:
        return True
    if E.pintar:
        pinta()
        act = True
    if E.periodo is not None and N.ticks() >= E.proximo:
        E.proximo = N.ticks() + int(E.periodo * 1000)
        N.on["timer"]()
        if E.pintar:
            pinta()
        act = True
    return act


def _parte(texto):
    """Los renglones de las guías se escribieron para la letra de la TI: los que aquí no caben se parten."""
    def g(tit=None, lineas=None, *_):
        r = {}
        for s in L.iv(lineas):
            while P.ancho(s, 2) > 266:
                i = len(s) - 1
                while i > 8 and (s[i] != " " or P.ancho(s[:i], 2) > 266):
                    i -= 1
                if i <= 8:
                    break
                r[len(r) + 1] = s[:i]
                s = "   " + s[i:].strip()
            r[len(r) + 1] = s
        return texto(tit, r)
    return g


def abre():
    global D, I, F
    import main_app                          # conecta los eventos
    import perfil
    D, I, F = L.pide("ui.dialogo"), L.pide("ui.inicio"), perfil
    D["texto"] = _parte(D["texto"])
    L.aliento = aliento
    S.gc = P.GC(E.ancho, E.alto)
    N.on["construction"]()
    recupera()
    E.cambios = False


def corre():
    ocio = N.ticks()
    try:                                     # limpia seguido: si no, la memoria queda en pedazos pequeños
        gc.threshold(400000)
    except Exception:
        pass
    while not S.fin:
        try:
            if paso():
                ocio = N.ticks()
            else:
                t = N.ticks() - ocio
                if E.cambios and t > 4000:
                    guarda()
                    gc.collect()
                hp.eval("WAIT(0.05)" if t > 1500 else "WAIT(0.02)")
        except KeyboardInterrupt:            # tecla ON
            S.fin = True
        except Exception as e:
            fallo(e)
    guarda()
