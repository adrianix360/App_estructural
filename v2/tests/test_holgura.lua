-- tests/test_holgura.lua: cierre de holgura (metodos/holgura.lua, docs/memoria.md §25).
-- Desde la raiz:  LUA_PATH="./?.lua;./tests/?.lua;./src/?.lua" lua5.1 tests/test_holgura.lua
local S = require("core.solver")
local R = require("metodos.holgura")
local CC = require("casos_cercha")
local abs, max = math.abs, math.max
local total, fallos = 0, 0
local function cierto(nombre, cond, detalle)
  total = total + 1
  if not cond then
    fallos = fallos + 1
    if fallos <= 60 then print("  FALLA " .. nombre .. (detalle and (" (" .. tostring(detalle) .. ")") or "")) end
  end
end
local function igual(nombre, v, e) cierto(nombre, v == e, "obtenido " .. tostring(v) .. " esperado " .. tostring(e)) end
local function cerca(nombre, v, e, tol)
  cierto(nombre, type(v) == "number" and abs(v - e) <= (tol or 1e-7) * max(1, abs(e)),
    "obtenido " .. tostring(v) .. " esperado " .. tostring(e))
end

local U1 = { F = 1, uF = "kN", uM = "kN·m", E = 1e-6, uE = "GPa", A = 1e4, uA = "cm²", I = 1e8, uI = "cm4",
  D = 1000, uD = "mm" }
local UN = { F = 1000, uF = "N", uM = "N·m", E = 1000, uE = "Pa", A = 1, uA = "m²", I = 1, uI = "m4",
  D = 1, uD = "m" }

---------------------------------------------------------------------- modelos
local Em, Am, Im = 2e8, 0.006, 8e-5
local PIN, ROD, EMP = { ux = true, uy = true }, { uy = true }, { ux = true, uy = true, rz = true }
local function modelo(nodos, barras)
  local m = { ver = 1, nodos = {}, barras = {} }
  for i, n in ipairs(nodos) do m.nodos[i] = { x = n[1], y = n[2], apoyo = n[3], carga = n[4] } end
  for i, b in ipairs(barras) do
    local t = { ni = b[1], nj = b[2], tipo = "marco", E = Em, A = Am, I = Im, cargas = {} }
    for k, v in pairs(b[3] or {}) do t[k] = v end
    m.barras[i] = t
  end
  return m
end
local function F(fy, fx) return { fx = fx or 0, fy = fy, mz = 0 } end
local function w(v, a, b) return { t = "w", a = a, b = b, w1 = v, w2 = v } end

local L, P, EI = 8, 40, Em * Im
local casos = {
  -- viga simple con la carga y el tope al centro
  simple = modelo({ { 0, 0, PIN }, { 4, 0, nil, F(-P) }, { 8, 0, ROD } }, { { 1, 2 }, { 2, 3 } }),
  voladizo = modelo({ { 0, 0, EMP }, { 3, 0, nil, F(-12) } }, { { 1, 2 } }),
  portico = modelo({ { 0, 0, EMP }, { 0, 4, nil, F(0, 25) }, { 6, 4 }, { 6, 0, EMP } },
    { { 1, 2 }, { 2, 3, { cargas = { w(-10, 0, 6) } } }, { 4, 3 } }),
  resortes = modelo({ { 0, 0, { ux = true, ky = 4000, kr = 3000 } }, { 5, 0 }, { 11, 0, { ky = 2000 } } },
    { { 1, 2, { cargas = { w(-8, 0, 5) } } }, { 2, 3, { cargas = { w(-5, 0, 6) } } } }),
  temperatura = modelo({ { 0, 0, EMP }, { 5, 0 } },
    { { 1, 2, { cargas = { { t = "T", du = 25, dg = -20, h = 0.3 } } } } }),
  asentamiento = modelo({ { 0, 0, PIN }, { 4, 0 }, { 8, 0, { uy = true, dy = -0.012 } } },
    { { 1, 2 }, { 2, 3 } }),
  cercha = CC.casos.pratt,
  ["cercha cargas"] = CC.casos["cargas en barras"],
}
local orden = { "simple", "voladizo", "portico", "resortes", "temperatura", "asentamiento", "cercha",
  "cercha cargas" }

local function resolver(nombre, m)
  local res, err = S.resolver(m)
  cierto(nombre .. ": resuelve", res ~= nil, err and err.msg)
  return res
end
local function foto(v)
  if type(v) ~= "table" then return type(v) .. ":" .. tostring(v) end
  local ks = {}
  for k in pairs(v) do ks[#ks + 1] = k end
  table.sort(ks, function(a, b) return tostring(a) < tostring(b) end)
  local t = {}
  for i, k in ipairs(ks) do t[i] = tostring(k) .. "=" .. foto(v[k]) end
  return "{" .. table.concat(t, ",") .. "}"
end

---------------------------------------------------------------------- esquema
local function texto_ok(nombre, s)
  local bien = type(s) == "string" and s ~= ""
  if bien and s ~= "-" then
    local l = " " .. s:lower() .. " "
    bien = not (l:find("[^%a]nan[^%a]") or l:find("[^%a]inf[^%a]") or l:find("%-0[^%.%de]")
      or l:find("%-0$") or l:find("−0[^%.%d]") or l:find("?", 1, true) and not l:find("¿"))
  end
  cierto(nombre .. ": texto valido", bien, s)
  cierto(nombre .. ": sin combinados", not tostring(s):find("\204[\128-\191]")
    and not tostring(s):find("\205[\128-\175]"), s)
end
local function esquema(nombre, B)
  cierto(nombre .. ": hay bloques", type(B) == "table" and #B > 0)
  for _, b in ipairs(B) do
    if b.t == "h" or b.t == "p" or b.t == "ec" or b.t == "ok" or b.t == "mal" then
      texto_ok(nombre, b.s)
    elseif b.t == "tab" then
      cierto(nombre .. ": columnas", #b.cab >= 1 and #b.cab <= 6)
      for _, c in ipairs(b.cab) do texto_ok(nombre, c) end
      for _, f in ipairs(b.filas) do
        igual(nombre .. ": largo de fila", #f, #b.cab)
        for _, c in ipairs(f) do texto_ok(nombre, c) end
      end
    elseif b.t == "mat" then
      cierto(nombre .. ": mat", #b.m > 0)
    else
      cierto(nombre .. ": tipo de bloque", false, b.t)
    end
  end
end
local function documento(nombre, m, res, u, op)
  local d = R.generar(m, res, u or U1, op)
  local t = {}
  for _, c in ipairs(d.caps) do
    local ok, B = pcall(c.bloques)
    cierto(nombre .. " " .. c.titulo .. ": se compone", ok, B)
    if ok then
      esquema(nombre .. " " .. c.titulo, B)
      t[c.titulo] = B
    end
  end
  return t, d
end
local function texto(B)
  local t = {}
  for _, b in ipairs(B) do
    if b.s then t[#t + 1] = b.s end
    if b.t == "tab" then for _, f in ipairs(b.filas) do t[#t + 1] = table.concat(f, " | ") end end
  end
  return table.concat(t, "\n")
end
local function hay(B, tipo) for _, b in ipairs(B) do if b.t == tipo then return b end end end
local function opcion(l, id) for _, o in ipairs(l) do if o.id == id then return o end end end

---------------------------------------------------------------------- referencia propia
local CAMPO, ASENT, COMP = { "ux", "uy" }, { "dx", "dy" }, { "rx", "ry", "mz" }
local function copia(v)
  if type(v) ~= "table" then return v end
  local t = {}
  for k, x in pairs(v) do t[k] = copia(x) end
  return t
end
local function con_apoyo(m, nodo, k, d)
  local t = copia(m)
  local ap = t.nodos[nodo].apoyo or {}
  ap[CAMPO[k]], ap[ASENT[k]] = true, d
  t.nodos[nodo].apoyo = ap
  return assert(S.resolver(t))
end

-- todas las respuestas por etapas contra el apoyo agregado
local function contraste(nombre, m, res, C)
  R.base.resolver_tope(C)
  local ref = C.cierra and con_apoyo(m, C.nodo, C.k, C.s * C.h) or res
  local rs = R.base.reacciones(C)
  local M, N = R.base.extremos(C)
  for _, r in ipairs(rs) do
    local v = ref.reac[r.nodo] and ref.reac[r.nodo][COMP[r.k]] or 0
    cerca(nombre .. " reac " .. r.nodo .. "/" .. r.k, r.c, v, 1e-6)
  end
  for _, l in ipairs({ M, N }) do
    for _, x in ipairs(l) do cerca(nombre .. " fl b" .. x.e .. "/" .. x.comp, x.c, ref.barras[x.e].fl[x.comp], 1e-6) end
  end
  cerca(nombre .. " desplazamiento", C.d0 + C.F * C.f, ref.d[C.nodo][CAMPO[C.k]], 1e-9)
  cierto(nombre .. ": R no tira", C.R >= 0)
end

---------------------------------------------------------------------- todo contra el apoyo agregado
local probados = 0
for _, nombre in ipairs(orden) do
  local m = casos[nombre]
  local antes = foto(m)
  local res = resolver(nombre, m)
  cierto(nombre .. ": aplica", R.aplica(m, res))
  local l = R.opciones(m, res, nil, U1)
  local pts = opcion(l, "punto").items
  for ip = 1, #pts do
    local base = R.base.calcular(m, res, U1, { punto = { ip } })
    local d = abs(base.d0)
    for is = 1, 2 do
      -- cierra, justo, no cierra y h = 0
      for _, h in ipairs({ 0, 0.3 * d, d, 1.5 * d + 0.001 }) do
        local op = { punto = { ip }, sentido = { is }, h = { h } }
        local C = R.base.calcular(m, res, U1, op)
        local n = nombre .. " " .. pts[ip] .. " s" .. is .. " h=" .. h
        igual(n .. ": sin avisos", #C.avisos, 0)
        local mismo = base.d0 ~= 0 and (base.d0 > 0) == (is == 1)
        igual(n .. ": cierra", C.cierra, mismo and h <= d or false)
        contraste(n, m, res, C)
        if C.limite then igual(n .. ": R = 0 al limite", C.R, 0) end
        probados = probados + 1
        if ip % 4 == 1 then
          local t, doc = documento(n, m, res, U1, op)
          igual(n .. ": capitulos", #doc.caps, C.cierra and 7 or 3)
          if C.cierra then
            cierto(n .. ": comprobacion ok", hay(t["Comprobación"], "ok") and not hay(t["Comprobación"], "mal"))
            local s = doc.sistema()
            cerca(n .. " sistema", s.A[1][1] * s.x[1], s.b[1])
          else
            igual(n .. ": sin sistema", doc.sistema, nil)
            cierto(n .. ": R = 0", texto(t["¿Cierra?"]):find("R = 0", 1, true))
          end
        end
      end
    end
  end
  documento(nombre .. " auto", m, res, U1)
  documento(nombre .. " auto N", m, res, UN)
  igual(nombre .. ": modelo intacto", foto(m), antes)
end
print("   estados contrastados: " .. probados)

---------------------------------------------------------------------- casos de libro
do -- viga simple con tope al centro: R = (δ0 − h)/f, f = L³/48EI
  local m = casos.simple
  local res = resolver("libro", m)
  local d0, f = P * L ^ 3 / (48 * EI), L ^ 3 / (48 * EI)
  local C = R.base.calcular(m, res, U1, { h = { 0.010 } })
  igual("punto automatico: centro", C.p.etq, "v de nodo 2")
  igual("sentido automatico: abajo", C.s, -1)
  cerca("δ0", C.delta, d0, 1e-9)
  R.base.resolver_tope(C)
  cerca("f = L³/48EI", C.f, f, 1e-9)
  cerca("R de libro", C.R, (d0 - 0.010) / f, 1e-9)
  local rs = R.base.reacciones(C)
  for _, r in ipairs(rs) do
    if r.tope then cerca("el tope empuja arriba", r.c, (d0 - 0.010) / f, 1e-9)
    elseif r.k == 2 then cerca("apoyos", r.c, P / 2 - (d0 - 0.010) / f / 2, 1e-9) end
  end
  -- h automatica: la mitad del avance a una cifra (δ0 = 26.67 mm -> 10 mm)
  C = R.base.calcular(m, res, U1)
  cerca("h automatica", C.h, 0.010, 1e-12)
  C = R.base.calcular(m, res, UN)
  cerca("h automatica en m", C.h, 0.010, 1e-12)
  -- h = 0: como un apoyo rigido
  C = R.base.calcular(m, res, U1, { h = { 0 } })
  R.base.resolver_tope(C)
  cerca("h = 0: R = rigido", C.R, con_apoyo(m, 2, 2, 0).reac[2].ry, 1e-9)
  cerca("h = 0: R = P", C.R, P, 1e-9)
  local t = documento("h0", m, res, U1, { h = { 0 } })
  cierto("h = 0: texto", texto(t["¿Cierra?"]):find("apoyo rígido", 1, true))
  -- justo en el limite
  C = R.base.calcular(m, res, U1, { h = { -res.d[2].uy } })
  cierto("limite: cierra", C.cierra and C.limite)
  t = documento("limite", m, res, U1, { h = { -res.d[2].uy } })
  cierto("limite: texto", texto(t["¿Cierra?"]):find("Cierra justo", 1, true))
  cierto("limite: comprobacion", hay(t["Comprobación"], "ok"))
  -- sentido contrario
  t = documento("contrario", m, res, U1, { sentido = { 1 } })
  cierto("contrario: explica", texto(t["¿Cierra?"]):find("se aleja", 1, true))
  -- holgura grande
  t = documento("grande", m, res, U1, { h = { 0.05 } })
  cierto("grande: faltan", texto(t["¿Cierra?"]):find("faltan", 1, true))
  cierto("sin temperatura: sin nota", not texto(t["¿Cierra?"]):find("temperatura", 1, true))
end

do -- voladizo con tope en la punta: f = L³/3EI
  local m = casos.voladizo
  local res = resolver("vol", m)
  local C = R.base.calcular(m, res, U1, { h = { 0.002 } })
  R.base.resolver_tope(C)
  local d0, f = 12 * 27 / (3 * EI), 27 / (3 * EI)
  cerca("voladizo δ0", C.delta, d0, 1e-9)
  cerca("voladizo f", C.f, f, 1e-9)
  cerca("voladizo R", C.R, (d0 - 0.002) / f, 1e-9)
  local M = R.base.extremos(C)
  cerca("voladizo M empotramiento", M[1].c, 12 * 3 - C.R * 3, 1e-9)
end

do -- portico con tope lateral en el nodo 3
  local m = casos.portico
  local res = resolver("portico", m)
  local l = R.opciones(m, res, nil, U1)
  local items = opcion(l, "punto").items
  local ip
  for i, s in ipairs(items) do if s == "u de nodo 3" then ip = i end end
  local op = { punto = { ip }, h = { 0.001 } }
  local C = R.base.calcular(m, res, U1, op)
  cierto("portico: cierra lateral", C.cierra and C.s == 1)
  contraste("portico lateral", m, res, C)
  local l2 = R.opciones(m, res, op, U1)
  igual("sentido lateral", opcion(l2, "sentido").items[1], "A la derecha")
  cierto("sin giros en la lista", not table.concat(items, " "):find("θ", 1, true))
end

do -- resortes: el nodo con resorte no es punto de tope
  local m = casos.resortes
  local res = resolver("res", m)
  local items = table.concat(opcion(R.opciones(m, res, nil, U1), "punto").items, "; ")
  cierto("resorte excluido", not items:find("v de nodo 1", 1, true) and not items:find("v de nodo 3", 1, true))
  cierto("nodo 2 incluido", items:find("v de nodo 2", 1, true))
end

do -- temperatura y asentamiento: se avisa que λ supone proporcionalidad
  for _, n in ipairs({ "temperatura", "asentamiento" }) do
    local t = documento(n, casos[n], resolver(n, casos[n]), U1)
    cierto(n .. ": nota de proporcion", texto(t["¿Cierra?"]):find("misma proporción", 1, true))
  end
end

---------------------------------------------------------------------- opciones, avisos, unidades
do
  local m = casos.simple
  local res = resolver("op", m)
  local l = R.opciones(m, res, nil, U1)
  local o = opcion(l, "h")
  igual("h numerica", o.tipo, "num")
  igual("h unidad", o.unidad, "mm")
  cerca("h valor mm", o.valor, 10)
  igual("h min", o.min, 0)
  igual("h factor", o.factor, 1000)
  igual("h en N: unidad", opcion(R.opciones(m, res, nil, UN), "h").unidad, "m")
  cerca("h en N: valor", opcion(R.opciones(m, res, nil, UN), "h").valor, 0.01)
  igual("sin u: mm", opcion(R.opciones(m, res), "h").unidad, "mm")
  igual("sentido vigente", opcion(l, "sentido").sel[1], 2)
  for _, caso in ipairs({ { punto = { 99 } }, { punto = { 1, 2 } }, { sentido = { 3 } }, { sentido = { 1.5 } },
      { h = { -0.01 } }, { h = { "a" } }, { h = { 1, 2 } }, { h = { 0 / 0 } }, { h = { 1 / 0 } } }) do
    local C = R.base.calcular(m, res, U1, caso)
    igual("invalido: un aviso", #C.avisos, 1)
    cerca("invalido: h automatica", C.h, 0.010, 1e-12)
    igual("invalido: punto automatico", C.p.etq, "v de nodo 2")
    local t = documento("invalido", m, res, U1, caso)
    cierto("invalido: bloque mal", hay(t["Datos"], "mal"))
  end

  -- perezoso: generar no resuelve; una fuerza unitaria para todo y una comprobacion
  local previo, llamadas = S.resolver, 0
  S.resolver = function(...) llamadas = llamadas + 1; return previo(...) end
  local d = R.generar(m, res, U1)
  igual("generar no resuelve", llamadas, 0)
  for _, c in ipairs(d.caps) do c.bloques() end
  igual("dos soluciones en total", llamadas, 2)
  S.resolver = previo

  -- kN y N
  local a = documento("kN", m, res, U1, { h = { 0.010 } })
  local b = documento("N", m, res, UN, { h = { 0.010 } })
  cierto("kN: R", texto(a["Reacción"]):find("R = 25 kN", 1, true), texto(a["Reacción"]))
  cierto("N: R", texto(b["Reacción"]):find("R = 25000 N", 1, true), texto(b["Reacción"]))
  cierto("kN: h", texto(a["Datos"]):find("h = 10 mm", 1, true))
  cierto("N: h", texto(b["Datos"]):find("h = 0.01 m", 1, true))
  cierto("N: flexibilidad", texto(b["Flexibilidad"]):find("m/N", 1, true))
  cierto("kN: momentos", texto(a["Etapa final"]):find("kN·m", 1, true))
end

do -- no aplica
  local m = modelo({ { 0, 0, PIN }, { 8, 0, ROD } }, { { 1, 2 } })
  local res = resolver("sin cargas", m)
  local si, por = R.aplica(m, res)
  cierto("sin desplazamientos no aplica", si == false and por ~= nil)
  igual("sin opciones", #R.opciones(m, res, nil, U1), 0)
  cierto("sin res no aplica", R.aplica(casos.simple, nil) == false)
  -- solo giros (sin traslacion libre)
  m = modelo({ { 0, 0, PIN }, { 8, 0, PIN } }, { { 1, 2, { cargas = { w(-5, 0, 8) } } } })
  cierto("solo giros no aplica", R.aplica(m, resolver("giros", m)) == false)
end

print(string.format("== test_holgura: %d comprobaciones, %d fallo(s)", total, fallos))
os.exit(fallos == 0 and 0 or 1)
