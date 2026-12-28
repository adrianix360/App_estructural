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
    "porticos": ("porticos", TALLER, "taller", "Pórticos"),
    "modal3d": ("modal3d", TALLER + ["ui/camara"], "taller", "Modal 3D"),
    "estructural": ("v2", ["ui/unidades", "ui/modelo_ed", "ui/memoria"], "estructural", "Estructural"),
}
# módulos propios de la web (fuente/<nombre>.lua), cargados antes del puente
EXTRAS = {"modal3d": ["modal3d-diseno"]}
# cambios mínimos en archivos de dibujo: (archivo, antes, después)
AJUSTES = {
    **{(a, "ui/graf"): [("return floor(max(-LIM, min(LIM, v)) + 0.5)", "return max(-LIM, min(LIM, v))")] for a in ("canales", "suelos2", "fluidos2", "redes")},  # sin redondear a pixeles
    ("fluidos1", "ui/figura"): [("return max(-3000, min(3000, floor(v + 0.5)))", "return max(-3000, min(3000, v))")],
    ("irrigaciones", "ui/grafico"): [("local function lim(v) return max(-3000, min(3000, floor(v + 0.5))) end", "local function lim(v) return max(-3000, min(3000, v)) end")],
    **{(a, "ui/lienzo"): [("local function rd(v) return floor(v + 0.5) end", "local function rd(v) return v end")] for a in ("porticos", "redes")},
    ("porticos", "ui/herramientas"): [("local function titulo()", "local titulo\nfunction H.titulo() return titulo() end\nfunction titulo()")],
    **{(a, "ui/unidades"): [("sig = sig or %d" % n, "sig = U.cifras or sig or %d" % n)] for a, n in (("canales", 5), ("suelos2", 4), ("fluidos2", 4), ("redes", 4))},  # más cifras al exportar
    **{(a, "core/unid"): [("s = s or 5", "s = U.cifras or s or 5"), ("math.min(s, 4)", "math.min(s, U.cifras or 4)")] + ([("math.min(7, math.max", "math.min(U.cifras and 15 or 7, math.max")] if a == "irrigaciones" else []) for a in ("suelos", "fluidos1", "irrigaciones")},
    ("porticos", "ui/paneles"): [("floor(318 * 0.56)", "floor(Pn.wd * 0.56)")],
    ("redes", "ui/paneles"): [("p.pinta = function(gc, x, y, w, h) local g = G.nuevo", "p.web = fn\n  p.pinta = function(gc, x, y, w, h) local g = G.nuevo")],
    ("modal3d", "ui/herramientas"): [("local function titulo_res()", "local titulo_res\nfunction H.titulo() return titulo_res() end\nfunction titulo_res()"), ("local function nombre_vista()", "local nombre_vista\nfunction H.nombre_vista() return nombre_vista() end\nfunction nombre_vista()")],
    ("modal3d", "ui/camara"): [("return floor(C.ox + r * k + 0.5), floor(C.oy - up * k + 0.5), d", "return C.ox + r * k, C.oy - up * k, d")],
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
    if os.path.exists(previo):
        out.append(leer(previo))
    for m in mods:
        t = leer(os.path.join(src, m + ".lua"))
        for a, b in AJUSTES.get((app, m), []):
            assert t.count(a) == 1, (app, m, a)
            t = t.replace(a, b)
        out.append('package.preload["%s"] = function(...)\n%s\nend' % (m.replace("/", "."), t))
    out.append('APP = { id = "%s", nom = "%s" }' % (app, nombre))
    for m in EXTRAS.get(app, []):
        out.append('package.preload["web.%s"] = function(...)\n%s\nend\nrequire("web.%s")' % (m, leer(os.path.join(AQUI, m + ".lua")), m))
    out.append("do\n" + leer(os.path.join(AQUI, "puente-" + puente + ".lua")) + "\nend")
    if puente == "taller":
        out.append("do\n" + leer(os.path.join(AQUI, "puente-exportar.lua")) + "\nend")
    with open(os.path.join(WEB, app, "motor.json"), "w", encoding="utf-8") as f:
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
