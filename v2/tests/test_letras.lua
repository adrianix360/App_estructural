-- tests/test_letras.lua: "Resultados en letras" (src/metodos/letras.lua, docs/interfaz.md §5).
-- Las formulas se leen del TEXTO escrito y se evaluan aparte contra el motor.
-- Desde la raiz, tras `python3 -I tools/build.py --no-tns` (lo hace tools/run_tests.sh).
local S = require("core.solver")
local E = require("core.esfuerzos")
local C = require("core.calculo")
local P = require("core.poly")
local R = require("metodos.letras")
local abs, max = math.abs, math.max

local total, fallos = 0, 0
local function cierto(nombre, cond, detalle)
  total = total + 1
  if not cond then
    fallos = fallos + 1
    if fallos <= 40 then print("  FALLA " .. nombre .. (detalle and (" (" .. tostring(detalle) .. ")") or "")) end
  end
end

local U = { F = 1, uF = "kN", uM = "kN·m", E = 1e-6, uE = "GPa", A = 1e4, uA = "cm²", I = 1e8, uI = "cm4",
  D = 1000, uD = "mm" }
local EI = 2e8 * 1e-4

---------------------------------------------------------------------- modelos
local EMP = { ux = true, uy = true, rz = true }
local ART = { ux = true, uy = true }
local ROD = { uy = true }
local function w(L, v, v2, a) return { t = "w", a = a or 0, b = L, w1 = v, w2 = v2 or v, dir = "GY" } end
local function Pt(p, a, dir) return { t = "P", a = a, p = p, dir = dir or "GY" } end
local function Mo(m, a) return { t = "M", a = a, m = m } end
local function bar(i, j, c, mas)
  local b = { ni = i, nj = j, tipo = "portico", E = 2e8, A = 0.01, I = 1e-4, cargas = c or {} }
  for k, v in pairs(mas or {}) do b[k] = v end
  return b
end
-- viga horizontal: xs, apoyos por nodo, cargas por barra
local function viga(xs, ap, cargas, nod)
  local m = { nodos = {}, barras = {} }
  for i, x in ipairs(xs) do m.nodos[i] = { x = x, y = 0, apoyo = ap[i], carga = nod and nod[i] } end
  for i = 1, #xs - 1 do m.barras[i] = bar(i, i + 1, cargas[i]) end
  return m
end
local function marco(nodos, barras)
  local m = { nodos = {}, barras = barras }
  for i, n in ipairs(nodos) do m.nodos[i] = { x = n[1], y = n[2], apoyo = n[3], carga = n[4] } end
  return m
end

local function doc(m, op)
  local res = assert(S.resolver(m))
  local si, por = R.aplica(m, res)
  if not si then return nil, por end
  local d = R.generar(m, res, U, op)
  local caps, todo = {}, {}
  for _, c in ipairs(d.caps) do
    local B = c.bloques()
    caps[c.titulo] = B
    for _, b in ipairs(B) do
      if b.s then todo[#todo + 1] = b.s end
      for _, f in ipairs(b.filas or {}) do todo[#todo + 1] = table.concat(f, "|") end
      cierto("sin bloque mal", b.t ~= "mal", b.s)
    end
  end
  return { caps = caps, txt = "\n" .. table.concat(todo, "\n") .. "\n", res = res, d = d }
end

local function tiene(nombre, d, ...)
  for _, s in ipairs({ ... }) do
    cierto(nombre .. ": " .. s, d and d.txt:find("\n" .. s .. "\n", 1, true), d and d.txt)
  end
end

---------------------------------------------------------------------- formulas de tablas
print("-- formulas clasicas, texto exacto")
local L = 6
local d = doc(viga({ 0, L }, { ART, ROD }, { { w(L, -10) } }))
tiene("simple w", d, "Ry = wL/2", "M máx = wL²/8 en x = L/2", "v = −5wL⁴/384EI en x = L/2",
  "θ = −wL³/24EI", "θ = wL³/24EI", "V(x) = wL/2 − wx", "M(x) = wLx/2 − wx²/2")
d = doc(viga({ 0, L }, { ART, ROD }, { { Pt(-12, 3) } }))
tiene("simple P centro", d, "Ry = P/2", "M máx = PL/4 en x = L/2", "v = −PL³/48EI en x = L/2", "M(x) = PL/2 − Px/2")
d = doc(viga({ 0, L }, { ART, ROD }, { { Pt(-12, 2) } }))
tiene("simple P a L/3", d, "Ry = 2P/3", "Ry = P/3", "M máx = 2PL/9 en x = L/3")
d = doc(viga({ 0, L }, { EMP }, { { w(L, -10) } }))
tiene("voladizo w", d, "Ry = wL", "M = wL²/2", "v = −wL⁴/8EI en x = L", "θ = −wL³/6EI", "M mín = −wL²/2 en x = 0")
d = doc(viga({ 0, L }, { EMP }, {}, { [2] = { fx = 0, fy = -7, mz = 0 } }))
tiene("voladizo P", d, "Ry = P", "M = PL", "v = −PL³/3EI en x = L", "θ = −PL²/2EI", "uy = −PL³/3EI")
d = doc(viga({ 0, L }, { EMP, ROD }, { { w(L, -10) } }))
tiene("empotrada-articulada", d, "Ry = 5wL/8", "Ry = 3wL/8", "M = wL²/8",
  "M máx = 9wL²/128 en x = 5L/8", "M mín = −wL²/8 en x = 0")
d = doc(viga({ 0, L }, { ART, EMP }, { { w(L, -10) } }))
tiene("articulada-empotrada", d, "Ry = 3wL/8", "M máx = 9wL²/128 en x = 3L/8")
d = doc(viga({ 0, L }, { EMP, EMP }, { { w(L, -10) } }))
tiene("biempotrada w", d, "Ry = wL/2", "M = wL²/12", "M = −wL²/12", "M máx = wL²/24 en x = L/2",
  "M mín = −wL²/12 en x = 0 y L", "v = −wL⁴/384EI en x = L/2")
d = doc(viga({ 0, L }, { EMP, EMP }, { { Pt(-12, 3) } }))
tiene("biempotrada P", d, "Ry = P/2", "M = PL/8", "M máx = PL/8 en x = L/2", "v = −PL³/192EI en x = L/2")
d = doc(viga({ 0, L, 2 * L }, { ART, ROD, ROD }, { { w(L, -10) }, { w(L, -10) } }))
tiene("dos vanos", d, "Ry = 3wL/8", "Ry = 5wL/4", "M mín = −wL²/8 en x = L")
d = doc(viga({ 0, L, 2 * L, 3 * L }, { ART, ROD, ROD, ROD },
  { { w(L, -10) }, { w(L, -10) }, { w(L, -10) } }))
tiene("tres vanos", d, "Ry = 2wL/5", "Ry = 11wL/10", "M máx = 2wL²/25 en x = 2L/5")
d = doc(viga({ 0, L }, { ART, ROD }, { { w(L, 0, -9) } }))
tiene("triangular", d, "Ry = wL/6", "Ry = wL/3", "M máx ≈ 0.06415wL² en x ≈ 0.5774L",
  "M(x) = wLx/6 − wx³/6L")
d = doc(viga({ 0, L }, { ART, ROD }, {}, { [2] = { fx = 0, fy = 0, mz = 18 } }))
tiene("momento en extremo", d, "Ry = M0/L", "Ry = −M0/L", "θ = −M0L/6EI", "θ = M0L/3EI", "M(x) = M0x/L")
d = doc(viga({ 0, L }, { ART, ROD }, { { Pt(-10, 2), Pt(-20, 4) } }))
tiene("2P", d, "puntual −P en Y, a = L/3", "puntual −2P en Y, a = 2L/3", "Ry = 4P/3", "Ry = 5P/3")
d = doc(viga({ 0, L }, { ART, ROD }, { { Pt(-10, 2), Pt(-13, 4) } }))
tiene("P1 y P2", d, "Ry = 2P1/3 + P2/3", "Ry = P1/3 + 2P2/3")
cierto("varias letras: se dice", d.txt:find("dependen de los valores", 1, true))
d = doc(viga({ 0, L }, { ART, ROD }, { { w(L, -10), Pt(8, 3) } }))
tiene("signo contrario", d, "Ry = wL/2 − P/2")
cierto("sin signos dobles", not d.txt:find("+ −", 1, true) and not d.txt:find("%f[%w]1[wPML]"))
d = doc(viga({ 0, L }, { ART, ROD }, { { Pt(-12, 6 * 0.123456789) } }))
cierto("posicion no sencilla: decimales y se dice",
  d.txt:find("a ≈ 0.1235L", 1, true) and d.txt:find("fracción sencilla", 1, true) and d.txt:find("≈ 0.8765P", 1, true), d.txt)
-- luz de referencia elegible
local m2 = viga({ 0, 4, 10 }, { ART, ROD, ROD }, { { w(4, -10) }, { w(6, -10) } })
tiene("L = barra mayor", doc(m2), "Barra 1 (nodos 1-2): largo 2L/3.")
tiene("L elegida", doc(m2, { L = { 1 } }), "Barra 2 (nodos 2-3): largo 3L/2.")
local op = R.opciones(m2, S.resolver(m2))
cierto("opcion L", op[1] and op[1].id == "L" and #op[1].items == 2 and op[1].sel[1] == 2)

---------------------------------------------------------------------- sustitucion contra el motor
print("-- el texto de las formulas, sustituido, contra el motor")
local SUP = { ["²"] = 2, ["³"] = 3, ["⁴"] = 4 }
local function potencia(s)
  for k, v in pairs(SUP) do
    if s:sub(1, #k) == k then return v, s:sub(#k + 1) end
  end
  return 1, s
end
-- "5wL⁴/384EI" -> valor
local function termino(s, val, x)
  local n, den = s:match("^([^/]+)/?(.*)$")
  local c = n:match("^[%d%.]+")
  -- el numero es coeficiente: las letras empiezan con w, P o M
  local v = c and tonumber(c) or 1
  n = n:sub(c and #c + 1 or 1)
  for _, nombre in ipairs(val.orden) do
    if n:sub(1, #nombre) == nombre then v = v * val[nombre]; n = n:sub(#nombre + 1); break end
  end
  while n ~= "" do
    local ch = n:sub(1, 1)
    assert(ch == "L" or ch == "x", "termino no entendido: " .. s)
    local e; e, n = potencia(n:sub(2))
    v = v * (ch == "L" and val.L or x) ^ e
  end
  if den ~= "" then
    local q = den:match("^[%d%.]+")
    if q then v = v / tonumber(q); den = den:sub(#q + 1) end
    if den:sub(1, 1) == "L" then local e; e, den = potencia(den:sub(2)); v = v / val.L ^ e end
    if den == "EI" then v = v / val.EI; den = "" end
    assert(den == "", "denominador no entendido: " .. s)
  end
  return v
end
local function evaluar(s, val, x)
  s = s:gsub("^−", "- "):gsub("−", "-")
  if s:sub(1, 1) ~= "-" then s = "+ " .. s end
  local total_, n = 0, 0
  for signo, t in s:gmatch("([%+%-]) ([^ ]+)") do
    total_ = total_ + (signo == "-" and -1 or 1) * (t == "0" and 0 or termino(t, val, x))
    n = n + 1
  end
  assert(n > 0, "formula vacia: " .. s)
  return total_
end
local function largo(m, b)
  local a, z = m.nodos[b.ni], m.nodos[b.nj]
  return math.sqrt((z.x - a.x) ^ 2 + (z.y - a.y) ^ 2)
end

local formulas = 0
local function contra_motor(nombre, m, op)
  local D, por = doc(m, op)
  if not D then return cierto(nombre .. ": aplica", false, por) end
  local mc = C.traducir(m)
  local y0, horizontal = m.nodos[1].y, true
  for _, n in ipairs(m.nodos) do horizontal = horizontal and n.y == y0 end
  local ref = D.res
  if not horizontal then
    local q = { nodos = m.nodos, barras = {} }
    for e, b in ipairs(m.barras) do
      local c = {}
      for k, v in pairs(b) do c[k] = v end
      c.A = b.A * 1e4
      q.barras[e] = c
    end
    ref = assert(S.resolver(q))
  end
  local val = { orden = {}, EI = EI }
  for _, f in ipairs(D.caps["Datos y letras"][3].filas) do
    if f[1] ~= "EI" then
      val[f[1]] = tonumber((f[2]:match("^%S+")))
      if f[1] ~= "L" then val.orden[#val.orden + 1] = f[1] end
    end
  end
  table.sort(val.orden, function(a, b) return #a > #b end)
  local escF, escM, escD = 0, 0, 0
  local Lm = val.L
  for _, k in ipairs(val.orden) do
    local v = val[k]
    local f = k:sub(1, 1) == "w" and v * Lm or (k:sub(1, 1) == "M" and v / Lm or v)
    escF, escM, escD = max(escF, f), max(escM, f * Lm), max(escD, f * Lm ^ 3 / EI)
  end
  local function comp(etq, texto, x, ref_v, esc, aprox)
    formulas = formulas + 1
    local v = evaluar(texto, val, x)
    cierto(nombre .. " " .. etq, abs(v - ref_v) <= (aprox and 2e-3 or 2e-6) * esc,
      texto .. " = " .. v .. " motor " .. ref_v)
  end
  -- reacciones
  local nodo
  for _, b in ipairs(D.caps["Reacciones"]) do
    if b.t == "h" then nodo = tonumber(b.s:match("%d+")) end
    if b.t == "ec" then
      local k, signo, f = b.s:match("^(%a+) (%S+) (.*)$")
      local campo = ({ Rx = "rx", Ry = "ry", M = "mz" })[k]
      comp("reaccion " .. k .. nodo, f, 0, ref.reac[nodo][campo], k == "M" and escM or escF, signo == "≈")
    end
  end
  -- V(x) y M(x)
  local e, x0, x1
  local function enL(s)
    if s == "0" then return 0 end
    local n, den = s:match("^([%d%.]*)L/?(%d*)$")
    return (tonumber(n) or 1) * val.L / (tonumber(den) or 1)
  end
  for _, b in ipairs(D.caps["V(x) y M(x)"]) do
    if b.t == "h" then e = tonumber(b.s:match("^Barra (%d+)")) end
    local a, z = (b.s or ""):match("^x de (%S+) a (%S+):$")
    if a then x0, x1 = enL(a), enL(z) end
    if b.t == "ec" then
      local campo, signo, f = b.s:match("^(%a)%(x%) (%S+) (.*)$")
      for _, t in ipairs({ 0.17, 0.5, 0.83 }) do
        local x = x0 + t * (x1 - x0)
        local _, V, M = E.eval(ref, e, x)
        comp(campo .. " barra " .. e, f, x, campo == "V" and V or M, campo == "V" and escF or escM, signo == "≈")
      end
    end
  end
  -- nodos
  local nd
  for _, b in ipairs(D.caps["Flechas y giros"]) do
    local k = (b.s or ""):match("^Nodo (%d+)")
    if k then nd = tonumber(k) end
    if b.t == "ec" and nd then
      local q, signo, f = b.s:match("^(u[xy]) (%S+) (.*)$")
      if not q then q, signo, f = b.s:match("^(θ) (%S+) (.*)$") end
      if q then
        local v = ref.d[nd][q == "θ" and "rz" or q]
        comp(q .. " nodo " .. nd, f, 0, v, q == "θ" and escD / Lm or escD, signo == "≈")
      end
    end
  end
  -- equilibrio y comprobacion del propio metodo
  cierto(nombre .. ": ok", D.txt:find("Las fórmulas dan los resultados del motor", 1, true), D.txt)
  cierto(nombre .. ": equilibrio", not D.txt:find("≠", 1, true))
  return D
end

math.randomseed(7)
local function azar(t) return t[math.random(#t)] end
local function cargas_azar(Lb)
  local c = {}
  for _ = 1, math.random(1, 2) do
    local k = math.random(4)
    local v = azar({ -10, -10, -20, -5, 15, -13 })
    if k == 1 then c[#c + 1] = w(Lb, v)
    elseif k == 2 then c[#c + 1] = Pt(v, Lb * azar({ 0.25, 0.5, 1 / 3, 0.75, 0.4 }))
    elseif k == 3 then c[#c + 1] = w(Lb, 0, v, Lb * azar({ 0, 0.5, 0.25 }))
    else c[#c + 1] = Mo(v, Lb * azar({ 0.5, 0.2, 1 })) end
  end
  return c
end
local hechos = 0
for caso = 1, 120 do
  local nb = math.random(1, 4)
  local xs, ap, cg = { 0 }, {}, {}
  for i = 1, nb do
    local Lb = azar({ 4, 6, 3, 5 })
    xs[i + 1] = xs[i] + Lb
    cg[i] = cargas_azar(Lb)
  end
  for i = 1, nb + 1 do ap[i] = ROD end
  ap[1] = azar({ EMP, ART })
  if nb == 1 then ap[2] = azar({ ROD, EMP }); if ap[1] == EMP then ap[2] = azar({ ROD, EMP, false }) or nil end end
  local m = viga(xs, ap, cg)
  local res = S.resolver(m)
  if res and R.aplica(m, res) then
    hechos = hechos + 1
    contra_motor("viga " .. caso, m)
  end
end
cierto("muchas vigas", hechos >= 60, hechos)
-- rotula interna (Gerber), barra al reves, fuerzas axiales
local g = viga({ 0, 6, 8, 12 }, { ART, ROD, nil, ROD }, { { w(6, -10) }, {}, { Pt(-12, 2) } })
g.barras[2].rot_j = true
contra_motor("gerber", g)
local rv = viga({ 0, 6 }, { EMP, ROD }, {})
rv.barras[1] = bar(2, 1, { w(6, -10) })
contra_motor("barra al reves", rv)
contra_motor("axial en viga", viga({ 0, 6, 12 }, { ART, ART, ROD }, { { Pt(9, 2, "GX") }, {} }))
contra_motor("seis barras", viga({ 0, 4, 8, 12, 16, 20, 24 }, { ART, ROD, ROD, ROD, ROD, ROD, ROD },
  { { w(4, -10) }, {}, { w(4, -10) }, {}, { w(4, -10) }, {} }))
-- porticos
local function portico(base1, base2, H, B, c1, c2, c3, n2)
  return marco({ { 0, 0, base1 }, { 0, H, nil, n2 }, { B, H }, { B, 0, base2 } },
    { bar(1, 2, c1), bar(2, 3, c2), bar(3, 4, c3) })
end
contra_motor("portico w", portico(EMP, EMP, 3, 6, {}, { w(6, -10) }, {}))
contra_motor("portico w y H", portico(EMP, ART, 3, 6, {}, { w(6, -10) }, {}, { fx = 20, fy = 0, mz = 0 }))
contra_motor("portico articulado", portico(ART, ART, 4, 6, {}, { Pt(-30, 2) }, {}))
contra_motor("portico isostatico", portico(ART, ROD, 4, 6, {}, { w(6, -10) }, {}, { fx = 5, fy = 0, mz = 0 }))
contra_motor("portico viento", portico(EMP, EMP, 4, 4, { { t = "w", a = 0, b = 4, w1 = 5, w2 = 5, dir = "GX" } }, {}, {}))
contra_motor("ele", marco({ { 0, 0, EMP }, { 0, 3 }, { 4, 3 } }, { bar(1, 2), bar(2, 3, { w(4, -10) }) }))
cierto("formulas evaluadas", formulas > 900, formulas)

---------------------------------------------------------------------- no aplica
print("-- casos que no aplican, con motivo")
local function no(nombre, m, trozo)
  m = C.traducir(m)
  local res = assert(S.resolver(m))
  local si, por = R.aplica(m, res)
  cierto(nombre, si == false and por:find(trozo, 1, true), tostring(si) .. " " .. tostring(por))
  cierto(nombre .. ": sin opciones", #R.opciones(m, res) == 0)
end
local function simple(c, mas)
  local m = viga({ 0, 6 }, { ART, ROD }, { c or { w(6, -10) } })
  for k, v in pairs(mas or {}) do m.barras[1][k] = v end
  return m
end
no("temperatura", simple({ { t = "T", du = 20 } }), "temperatura")
no("error de fabricacion", simple({ { t = "err", d = 0.001 } }), "error de fabricación")
no("momento repartido", simple({ { t = "m", a = 0, b = 6, m = 3 } }), "momento repartido")
no("sin cargas", simple({}), "No hay cargas")
no("asiento", viga({ 0, 6 }, { EMP, { uy = true, dy = -0.01 } }, { { w(6, -10) } }), "asentamientos")
no("resorte", viga({ 0, 6 }, { EMP, { uy = false, ky = 500 } }, { { w(6, -10) } }), "resortes")
local s2 = viga({ 0, 6, 12 }, { ART, ROD, ROD }, { { w(6, -10) }, {} })
s2.barras[2].I = 3e-4
no("secciones distintas", s2, "secciones distintas")
local v = simple(); v.cortante = true
no("cortante", v, "Timoshenko")
no("seis letras", simple({ Pt(-10, 1), Pt(-11, 2), Pt(-13, 3), Pt(-17, 4), Pt(-19, 5), Pt(-23, 5.5) }), "letras")
no("siete barras", viga({ 0, 1, 2, 3, 4, 5, 6, 7 }, { EMP }, { { w(1, -1) } }), "6 barras")
no("rodillo inclinado", viga({ 0, 6 }, { ART, { ang = 30 } }, { { w(6, -10) } }), "inclinados")
no("cercha", marco({ { 0, 0, ART }, { 4, 0, ROD }, { 2, 2, nil, { fx = 0, fy = -10, mz = 0 } } },
  { bar(1, 2, {}, { tipo = "cercha" }), bar(1, 3, {}, { tipo = "cercha" }), bar(2, 3, {}, { tipo = "cercha" }) }), "cercha")
no("viga inclinada", marco({ { 0, 0, ART }, { 5, 2, ROD } }, { bar(1, 2, { w(math.sqrt(29), -10) }) }), "inclinadas")
-- EI relativo igual en todas: aplica
local rel = viga({ 0, 6 }, { ART, ROD }, { { w(6, -10) } })
rel.barras[1].rel, rel.barras[1].EI = true, 2
local mr = C.traducir(rel)
cierto("EI relativo aplica", R.aplica(mr, S.resolver(mr)))

---------------------------------------------------------------------- en la app
print("-- en la app: menu, ejemplos, 4 sistemas, anchos, CAS y fotos")
local mock = dofile("tests/mock_nspire.lua")
local env = mock.load_app("build/app.lua")
local ED, H = env.require("ui.modelo_ed"), env.require("ui.herramientas")
local Res, Un = env.require("ui.resultados"), env.require("ui.unidades")
local M, Dg, T = env.require("ui.memoria"), env.require("ui.dialogo"), env.require("ui.tema")
local function key(k) mock.key(k) end
local function cerrar() for _ = 1, 6 do if Dg.activo() then key("escape") end end end
local nfoto = 0
local function foto(nombre)
  nfoto = nfoto + 1
  local n = string.format("let_%02d_%s", nfoto, nombre)
  mock.paint()
  mock.dump_ops("build/png/" .. n .. ".json")
  mock.render_png(n)
end
local function dentro(label)
  mock.paint()
  for _, a in ipairs(mock.screen_text()) do
    cierto(label .. ": fuera de pantalla", a.x >= 0 and a.x + a.w <= mock.W and a.y + a.h <= mock.H + 1,
      a.text .. " x=" .. a.x .. " w=" .. a.w)
  end
end
local function cargar(m)
  cerrar(); H.nuevo(); ED.reemplazar(ED.deserializar(ED.copiar(m))); H.encuadrar()
end
local function recorrer(label, fotos)
  H.resolver(); Res.set_vista("mem")
  cierto(label .. ": metodo", M.fijar_metodo("letras"))
  local d_ = M.documento()
  cierto(label .. ": documento", d_ and #d_.caps >= 1)
  for c = 1, #d_.caps do
    M.ir_cap(c)
    local ok, B = pcall(d_.caps[c].bloques)
    cierto(label .. " cap " .. c, ok, B)
    for _, b in ipairs(ok and B or {}) do
      cierto(label .. ": sin mal", b.t ~= "mal", b.s)
      cierto(label .. ": sin nan", not (b.s and (b.s:find("%f[%a]nan%f[%A]") or b.s:find("%f[%a]inf%f[%A]"))), b.s)
    end
    for s = 1, 8 do
      dentro(label .. " cap" .. c)
      cierto(label .. ": compone", not mock.has_text("Error al componer"))
      if fotos and fotos[c] and s == 1 then foto(fotos[c]) end
      if fotos and fotos[c] == "max" and s == 1 then end
      for _ = 1, 9 do key("down") end
    end
  end
  return d_
end

key("escape")
cierto("esta en el menu", M.METODOS[#M.METODOS] == "metodos.letras")
H.ejemplo("Viga apoyada"); H.resolver(); Res.set_vista("mem")
M.menu_metodo()
cierto("menu: extra", (function()
  for _, s in ipairs(Dg.activo().items) do if s == "Extra: Resultados en letras" then return true end end
end)())
key("up")
foto("menu"); cerrar()

for _, sis in ipairs({ "kN-m", "N-mm", "kip-ft", "kgf-cm" }) do
  cerrar(); H.set_unidades(sis)
  for _, ej in ipairs(ED.ejemplos) do
    cerrar(); H.ejemplo(ej)
    recorrer(sis .. " " .. ej)
  end
end
H.set_unidades("kN-m")
local mapoyada = viga({ 0, 6 }, { EMP, ROD }, { { w(6, -10) } })
cargar(mapoyada)
recorrer("propped", { "datos", "reacciones", "vm", "maximos", "flechas", "comprobacion" })
M.ir_cap(6); for _ = 1, 40 do key("down") end; foto("equilibrio")
-- tecla x: el CAS simulado evalua la suma con valores cualesquiera
math.evalStr = function(ex)
  local s = ex:match("^expand%((.*)%)$")
  local f = loadstring("return " .. s)
  setfenv(f, { w = 3.7, P = 2.9, l = 5.3, M0 = 1.7 })
  local v = f()
  return abs(v) < 1e-9 and "0" or tostring(v)
end
local ok, msg = M.comprobar()
cierto("CAS coincide", ok, msg)
foto("cas")
math.evalStr = function() return "w*l/8" end
ok, msg = M.comprobar()
cierto("CAS distinto se dice", not ok and msg == "CAS: NO coincide", msg)
math.evalStr = nil

cargar(portico(EMP, EMP, 3, 6, {}, { w(6, -10) }, {}, { fx = 20, fy = 0, mz = 0 }))
recorrer("portico", { "p_datos", "p_reac", "p_vm", "p_max", "p_flechas", "p_comprob" })
cargar(viga({ 0, 6 }, { ART, ROD }, { { w(6, 0, -9) } }))
recorrer("triangular", { [4] = "triangular" })
cargar(viga({ 0, 6, 12, 18 }, { ART, ROD, ROD, ROD }, { { w(6, -10) }, { w(6, -10) }, { w(6, -10) } }))
recorrer("tres vanos", { [2] = "tres_vanos" })
T.poner(true)
recorrer("oscuro", { [3] = "oscuro" })
T.poner(false)
H.set_unidades("kip-ft")
recorrer("kip-ft", { [1] = "kip_ft" })
H.set_unidades("kN-m")
local nap = viga({ 0, 6 }, { EMP, { uy = false, ky = 500 } }, { { w(6, -10) } })
cargar(nap); recorrer("no aplica", { "no_aplica" })

print(string.format("test_letras: %d comprobaciones, %d fallos (%d formulas)", total, fallos, formulas))
os.exit(fallos == 0 and 0 or 1)
