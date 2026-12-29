#!/usr/bin/env python3
"""Arma los motores de la versión web a partir del código Lua de las apps, que no se modifica.

Uso: python3 -I web/fuente/construir.py [carpeta con node_modules/wasmoon-lua5.1 y esbuild]
Sin la carpeta solo rehace los motor.json; con ella rehace también comun/lua51.js (intérprete de Lua, licencia MIT)."""
import base64, json, os, shutil, subprocess, sys

AQUI = os.path.dirname(os.path.abspath(__file__))
WEB = os.path.dirname(AQUI)
REPO = os.path.dirname(WEB)
# app web -> carpeta de la app, módulos de pantalla que también hacen falta, puente y nombre
REG = ["ui/unidades", "ui/graf", "ui/tema"]
TALLER = ["ui/" + m for m in ("unidades", "tema", "dialogo", "visor", "estado", "lienzo", "paneles", "herramientas")]
APPS = {
    "canales": ("canales", REG + ["ui/vistas", "ui/dialogo"], "reg", "Canales"),
    "suelos2": ("suelos2", REG, "reg", "Suelos II"),
    "suelos": ("suelos", [], "res", "Suelos"),
    "fluidos1": ("fluidos1", ["ui/tema", "ui/figura"], "res", "Fluidos I"),
    "irrigaciones": ("irrigaciones", ["ui/tema", "ui/grafico"], "res", "Irrigaciones"),
    "fluidos2": ("fluidos2", REG, "reg", "Fluidos II"),
    "redes": ("fluidos2", TALLER + ["ui/graf", "ui/hoja", "ui/app"], "taller", "Redes de tuberías"),
    "porticos": ("porticos", TALLER, "taller", "Estructural"),  # dibujo y resultados de Estructural
    "modal3d": ("modal3d", TALLER + ["ui/camara"], "taller", "Modal 3D"),
    "estructural": ("v2", ["ui/unidades", "ui/modelo_ed", "ui/memoria"], "estructural", "Estructural"),  # sus métodos paso a paso
}
# Fluidos reúne los motores de Fluidos I y Fluidos II en una sola página.
# Estructural usa dos motores: el de Pórticos para dibujar y calcular, y el de v2 para los métodos (se abre al pedirlos)
SALIDA = {"porticos": "estructural/motor.json", "estructural": "estructural/metodos.json", "fluidos1": "fluidos/fluidos1.json", "fluidos2": "fluidos/fluidos2.json"}
# archivos de otra app que también necesita: (carpeta, módulos)
PRESTA = {"porticos": ("v2", ["core/plantillas", "core/solver", "core/linalg", "core/elemento", "core/esfuerzos", "core/largo"])}
# módulos propios de la web (fuente/<nombre>.lua), cargados antes del puente
EXTRAS = {"modal3d": ["modal3d-diseno", "modal3d-tablas", "modal3d-vistas", "modal3d-mesa"]}
SIN_REDONDEO = ("local function rd(v) return floor(v + 0.5) end", "local function rd(v) return v end")
# cambios mínimos en archivos de dibujo: (archivo, antes, después)
AJUSTES = {
    **{(a, "ui/graf"): [("return floor(max(-LIM, min(LIM, v)) + 0.5)", "return max(-LIM, min(LIM, v))")] for a in ("canales", "suelos2", "fluidos2", "redes")},  # sin redondear a pixeles
    ("fluidos1", "ui/figura"): [("return max(-3000, min(3000, floor(v + 0.5)))", "return max(-3000, min(3000, v))")],
    ("irrigaciones", "ui/grafico"): [("local function lim(v) return max(-3000, min(3000, floor(v + 0.5))) end", "local function lim(v) return max(-3000, min(3000, v)) end")],
    ("redes", "ui/lienzo"): [SIN_REDONDEO],
    # en la app Fluidos, Venturi y Pitot son los de Fluidos I: aquí quedan la tobera y el orificio (y lo que ya estaba guardado)
    ("fluidos2", "mod/me1"): [('{ "Venturi", "Tobera", "Orificio", "Pitot" }, 1 }', '{ "Venturi", "Tobera", "Orificio", "Pitot" }, 2, no = { true, false, false, true } }')],
    # diagramas al estilo de SAP2000: relleno por signo, valores, forma original y escala fija (fuente/diagramas.lua)
    ("porticos", "ui/lienzo"): [
        SIN_REDONDEO,
        # estructuras de menos de un metro (puentes a escala): que llenen la pantalla
        ("(h - ar - ab) / dy, 400)", "(h - ar - ab) / dy, 6000)"),
        ("max(0.5, min(2000, Z.cam.s * k))", "max(0.5, min(20000, Z.cam.s * k))"),
        # puente de cartón: los tubos se distinguen de las tiras
        ('else col(gc, 20, 20, 32) end; gc:setPen(b.biela and "thin" or "medium", "smooth") end', 'else col(gc, 20, 20, 32) end; gc:setPen(b.biela and "thin" or "medium", "smooth"); local q = m.secs[b.s].carton; if q and q.t ~= "tiras" then col(gc, 40, 60, 140); gc:setPen("thick", "smooth") end end'),
        # letra más grande que en la calculadora: las etiquetas guardan más distancia; en las bielas, tres cifras
        ("local w, h = gc:getStringWidth(s), 9\n  x, y = rd(x), rd(y)\n  for _, d in ipairs({ { 0, 0 }, { 0, -9 }, { 0, 9 }, { -w - 6, 0 }, { 8, -9 }, { -w - 6, 9 } }) do",
         "local w, h = gc:getStringWidth(s), 11\n  x, y = rd(x), rd(y)\n  for _, d in ipairs({ { 0, 0 }, { 0, -11 }, { 0, 11 }, { -w - 6, 0 }, { 8, -11 }, { -w - 6, 11 } }) do"),
        ("if a < o[1] + o[3] and a + w > o[1] and b", "if a < o[1] + o[3] + 2 and a + w + 2 > o[1] and b"),
        ('local t = val("fuerza", v); texto(gc, t, (x1 + x2 - gc:getStringWidth(t)) / 2, (y1 + y2) / 2 - 10)', 'sobre_barra(gc, U.num(U.de_interna("fuerza", v), 3), x1, y1, x2, y2)'),
        ("local function punta(gc, x, y, dx, dy, l)", """local function sobre_barra(gc, s, x1, y1, x2, y2)  -- el valor de una biela va sobre ella misma; si no cabe, sale al acercar
  local w, h = gc:getStringWidth(s), 11
  if (x2 - x1) ^ 2 + (y2 - y1) ^ 2 < (w + 6) ^ 2 then return end
  for _, t in ipairs({ 0.5, 0.36, 0.64, 0.25, 0.75 }) do
    local a, b, ok = x1 + (x2 - x1) * t - w / 2, y1 + (y2 - y1) * t - 10, true
    for _, o in ipairs(ocupado) do if a < o[1] + o[3] + 2 and a + w + 2 > o[1] and b < o[2] + h and b + h > o[2] then ok = false; break end end
    if ok then if #ocupado < 150 then ocupado[#ocupado + 1] = { a, b, w } end; gc:drawString(s, a, b, "top"); return end
  end
end
local function punta(gc, x, y, dx, dy, l)"""),
        ("  if ray then\n", """  if ray and WEBD.forma == "relleno" then
    WEBD.rellena(gc, #pts, function(i) return q(pts[i][1], 0) end, function(i) return q(pts[i][1], pts[i][2]) end, function(i) return pts[i][2] * (g or 1) end)
  elseif ray and WEBD.forma == "rayado" then
"""),
        ("local esc, sg = 26 * f / mx,", 'local esc, sg = op == Z.v and WEBD.escala(que, Z.r, 26 * f / mx, cam.s) or 26 * f / mx,'),
        ("local esc, sg = 28 * (r.f or 1) / mx,", "local esc, sg = WEBD.escala(que, r, 28 * (r.f or 1) / mx, cam.s),"),
        ("local esc = 24 * f / e.max", 'local esc = op == Z.v and WEBD.escala("def", Z.r, 24 * f / e.max, cam.s, Z.r.fase) or 24 * f / e.max'),
        ("""    gc:drawLine(x1, y1, x2, y2)
    gc:setPen("thin", "smooth")
    local L = sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
    if L > 1 then""", """    local ver = not op.tenue or WEBD.sombra
    if ver then gc:drawLine(x1, y1, x2, y2) end
    gc:setPen("thin", "smooth")
    local L = sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
    if ver and L > 1 then"""),
    ],
    ("modal3d", "ui/lienzo"): [
        # letra más grande que en la calculadora: las etiquetas guardan más distancia y esquivan también los nombres de los ejes
        ("for _, d in ipairs({ { 0, 0 }, { 0, -9 }, { 0, 9 }, { -w - 6, 0 } }) do", "for _, d in ipairs({ { 0, 0 }, { 0, -12 }, { 0, 12 }, { -w - 8, 0 } }) do"),
        ("local a, b, ok = x + d[1], y + d[2], true", "local a, b = x + d[1], y + d[2]; local ok = a >= 1 and a + w <= C.w - 1"),
        ("if a < o[1] + o[3] and a + w > o[1] and b < o[2] + 9 and b + 9 > o[2] then ok = false; break end", "if a < o[1] + o[3] + 2 and a + w + 2 > o[1] and b < o[2] + 12 and b + 12 > o[2] then ok = false; break end"),
        ("""gc:drawString(i == 1 and "Base" or "P" .. (i - 1), x + 5, y - 5, "top")""", """local t = i == 1 and "Base" or "P" .. (i - 1); gc:drawString(t, x + 5, y - 5, "top"); ocupado[#ocupado + 1] = { x + 5, y - 5, gc:getStringWidth(t) }"""),
        ("if #ocupado < 120 then", "if #ocupado < 400 then"),
        ("gc:drawArc(px - 6, py - 6, 12, 12, 0, 360)", "gc:drawArc(px - 6, py - 6, 12, 12, 0, 360); ocupado[#ocupado + 1] = { px - 6, py - 6, 12 }"),
        ("local esc = 0.11 * diagonal() * r.f / d.abs", "local esc = WEBD.escala(r.que, r, 0.11 * diagonal() * r.f / d.abs, 1)"),
        ("local function escala_def(d, r)", "local function escala_auto(d, r)"),
        ("Z.escala_def = escala_def", 'local function escala_def(d, r) return WEBD.escala("def", r, escala_auto(d, r), 1) end\nZ.escala_def = escala_def'),
        ("      gc:drawLine(x1, y1, x2, y2)\n      gc:setPen(\"thin\", \"smooth\")\n      local dx", "      if WEBD.sombra or not Z.r or Z.r.que ~= \"def\" then gc:drawLine(x1, y1, x2, y2) end\n      gc:setPen(\"thin\", \"smooth\")\n      local dx"),
        ("local lleno = #vis <= 90", "local lleno = false"),
        ("""    col(gc, c[1], c[2], c[3])
    gc:drawPolyLine(pl)
    gc:drawLine(base[1], base[2], pl[1], pl[2])
    gc:drawLine(base[#base - 1], base[#base], pl[#pl - 1], pl[#pl])
""", """    WEBD.traza(gc, base, pl, t.v)
    if t.v2 then                                -- envolventes: la curva de mínimos, con la misma escala
      local p2, k2 = {}, 1
      for s = 1, #t.v2 do
        local x, v = b.bi + t.x[s], t.v2[s] * esc * sg
        p2[2 * s - 1], p2[2 * s] = C.p(o[1] + R[1][1] * x + a[1] * v, o[2] + R[1][2] * x + a[2] * v, o[3] + R[1][3] * x + a[3] * v)
        if t.v2[s] < t.v2[k2] then k2 = s end
      end
      WEBD.traza(gc, base, p2, t.v2)
      for _, s in ipairs({ 1, k2, #t.v2 }) do if abs(t.v2[s]) > 0.03 * d.abs then et[#et + 1] = { abs(t.v2[s]), t.v2[s], p2[2 * s - 1], p2[2 * s] } end end
    end
"""),
        ("for i = 1, #et do", "for i = 1, WEBD.val and #et or 0 do"),
        ("if k >= (#vis > 25 and 4 or 16) then break end", "if k >= (#vis > 60 and 12 or 40) then break end"),
    ],
    ("porticos", "ui/herramientas"): [("local function titulo()", "local titulo\nfunction H.titulo() return titulo() end\nfunction titulo()")],
    **{(a, "ui/unidades"): [("sig = sig or %d" % n, "sig = U.cifras or sig or %d" % n)] for a, n in (("canales", 5), ("suelos2", 4), ("fluidos2", 4), ("redes", 4))},  # más cifras al exportar
    **{(a, "core/unid"): [("s = s or 5", "s = U.cifras or s or 5"), ("math.min(s, 4)", "math.min(s, U.cifras or 4)")] + ([("math.min(7, math.max", "math.min(U.cifras and 15 or 7, math.max")] if a == "irrigaciones" else []) for a in ("suelos", "fluidos1", "irrigaciones")},
    ("porticos", "ui/paneles"): [("floor(318 * 0.56)", "floor(Pn.wd * 0.56)")],
    ("redes", "ui/paneles"): [("p.pinta = function(gc, x, y, w, h) local g = G.nuevo", "p.web = fn\n  p.pinta = function(gc, x, y, w, h) local g = G.nuevo")],
    ("modal3d", "ui/herramientas"): [('return s .. string.format(" - t = %.2f s", (r.i - 1) * E.th.dt)', 'return s .. " - Sismo en el tiempo"'), ("local function titulo_res()", "local titulo_res\nfunction H.titulo() return titulo_res() end\nfunction titulo_res()"), ("local function nombre_vista()", "local nombre_vista\nfunction H.nombre_vista() return nombre_vista() end\nfunction nombre_vista()")],
    ("modal3d", "ui/camara"): [
        # edificios a escala de mesa vibratoria: que llenen la pantalla
        ("math.min(C.s * for_, 400)", "math.min(C.s * for_, 6000)"), ("math.min(C.s * f, 800)", "math.min(C.s * f, 20000)"),
        ("return floor(C.ox + r * k + 0.5), floor(C.oy - up * k + 0.5), d", "return C.ox + r * k, C.oy - up * k, d")],
    # si la cara de abajo se calienta más, la barra se curva hacia abajo: κ = +α·Δg/h. La calculadora (v2/) lo tiene al revés.
    ("estructural", "core/elemento"): [("kap = -alfa * dg / q.h", "kap = alfa * dg / q.h")],
    ("estructural", "ui/memoria"): [("\nreturn M\n", """
-- acceso para la página web
M.web = {
  metodo = function(i) local met = cargar(M.METODOS[i]); local si, por = aplica(met); return met, si, por end,
  opciones = lista_opciones,
  fijar = function(id, v)
    local o
    for _, q in ipairs(lista_opciones()) do if q.id == id then o = q end end
    if v and o and o.tipo == "num" then v = { (o.factor and v / o.factor or v) / LG.f, largo = true } end
    fijar_opcion(id, v)
  end,
}
return M
""")],
}


def leer(p):
    with open(p, encoding="utf-8") as f:
        return f.read()


def motor(app):
    carpeta, ui, puente, nombre = APPS[app]
    src = os.path.join(REPO, carpeta, "src")
    mods = list(ui)
    for d in sorted(os.listdir(src)):
        if d != "ui" and os.path.isdir(os.path.join(src, d)):
            mods += sorted(d + "/" + f[:-4] for f in os.listdir(os.path.join(src, d)) if f.endswith(".lua"))
    out = [leer(os.path.join(AQUI, "comun.lua"))]
    previo = os.path.join(AQUI, "previo-" + app + ".lua")
    if app in ("porticos", "modal3d"):
        out.append(leer(os.path.join(AQUI, "diagramas.lua")))
    if os.path.exists(previo):
        out.append(leer(previo))
    for m in mods:
        t = leer(os.path.join(src, m + ".lua"))
        for a, b in AJUSTES.get((app, m), []):
            assert t.count(a) == 1, (app, m, a)
            t = t.replace(a, b)
        if app == "estructural":                    # signo de la diferencia de temperatura entre caras; ver AJUSTES
            t = t.replace("κ = −α·Δg/h", "κ = α·Δg/h")
        out.append('package.preload["%s"] = function(...)\n%s\nend' % (m.replace("/", "."), t))
    otra, prestados = PRESTA.get(app, ("", []))
    for m in prestados:
        assert m not in mods, m
        out.append('package.preload["%s"] = function(...)\n%s\nend' % (m.replace("/", "."), leer(os.path.join(REPO, otra, "src", m + ".lua"))))
    out.append('APP = { id = "%s", nom = "%s" }' % (app, nombre))
    for m in EXTRAS.get(app, []):
        out.append('package.preload["web.%s"] = function(...)\n%s\nend\nrequire("web.%s")' % (m, leer(os.path.join(AQUI, m + ".lua")), m))
    out.append("do\n" + leer(os.path.join(AQUI, "puente-" + puente + ".lua")) + "\nend")
    if app == "porticos":
        out.append("do\n" + leer(os.path.join(AQUI, "union.lua")) + "\nend")
        out.append("do\n" + leer(os.path.join(AQUI, "carton.lua")) + "\nend")
        out.append("do\n" + leer(os.path.join(AQUI, "solidos2.lua")) + "\nend")
    if puente == "taller":
        out.append("do\n" + leer(os.path.join(AQUI, "puente-exportar.lua")) + "\nend")
    with open(os.path.join(WEB, *SALIDA.get(app, app + "/motor.json").split("/")), "w", encoding="utf-8") as f:
        json.dump({"lua": "\n".join(out)}, f, ensure_ascii=False)
    print(app, len(mods), "módulos")


def interprete(npm):
    pk = os.path.join(npm, "node_modules", "wasmoon-lua5.1")
    js = leer(os.path.join(pk, "dist", "index.mjs"))
    clave = "b = await La(b);"
    assert js.count(clave) == 1
    js = js.replace(clave, "b = await WebAssembly.instantiate(WASM, b);")  # el .wasm va dentro del .js
    with open(os.path.join(pk, "dist", "liblua5.1.wasm"), "rb") as f:
        b64 = base64.b64encode(f.read()).decode()
    tmp = os.path.join(npm, "lua_web.mjs")
    with open(tmp, "w", encoding="utf-8") as f:
        f.write('const WASM = Uint8Array.from(atob("' + b64 + '"), (c) => c.charCodeAt(0));\n' + js)
    subprocess.run([os.path.join(npm, "node_modules", ".bin", "esbuild"), tmp, "--bundle", "--format=esm", "--minify", "--target=es2020", "--log-level=error",
                    "--external:module", "--external:node:*", "--outfile=" + os.path.join(WEB, "comun", "lua51.js")], check=True)
    shutil.copy(os.path.join(pk, "LICENSE"), os.path.join(WEB, "comun", "LICENCIA-wasmoon.txt"))


if __name__ == "__main__":
    for a in APPS:
        motor(a)
    if len(sys.argv) > 1:
        interprete(os.path.abspath(sys.argv[1]))
