-- tests/test_pendiente.lua: memoria de pendiente-deflexion (src/metodos/pendiente.lua).
-- Desde la raiz:  LUA_PATH="./?.lua;./tests/?.lua;./src/?.lua" lua5.1 tests/test_pendiente.lua
local S = require("core.solver")
local E = require("core.esfuerzos")
local LA = require("core.linalg")
local R = require("metodos.pendiente")
local abs, max = math.abs, math.max

local FACTOR = 1e5    -- area por FACTOR: rigidez tiende a barras inextensibles
local TOL = 1e-4

local total, fallos = 0, 0
local peor = 0
local function cierto(nombre, cond, detalle)
  total = total + 1
  if not cond then
    fallos = fallos + 1
    print("  FALLA " .. nombre .. (detalle and (" (" .. tostring(detalle) .. ")") or ""))
  end
end
local function cerca(nombre, v, e, tol, esc)
  if type(v) ~= "number" then return cierto(nombre, false, "no es numero: " .. tostring(v)) end
  local den = max(abs(e), esc or 0, 1e-9)
  cierto(nombre, abs(v - e) <= (tol or 1e-6) * den, "obtenido " .. v .. " esperado " .. e)
end

local U1 = { F = 1, uF = "kN", uM = "kN·m", E = 1e-6, uE = "GPa", A = 1e4, uA = "cm²", I = 1e8, uI = "cm4",
  D = 1000, uD = "mm" }
local UN = { F = 1000, uF = "N", uM = "N·m", E = 1000, uE = "Pa", A = 1, uA = "m²", I = 1, uI = "m4",
  D = 1, uD = "m" }

---------------------------------------------------------------------- modelos
local Em, Am, Im = 2e8, 0.01, 1e-4   -- kN/m², m², m4  (EI = 20000)
local function N(x, y, apoyo, carga) return { x = x, y = y, apoyo = apoyo, carga = carga } end
local function B(i, j, extra)
  local b = { ni = i, nj = j, E = Em, A = Am, I = Im, cargas = {} }
  for k, v in pairs(extra or {}) do b[k] = v end
  return b
end
local function w(v, dir) return { t = "w", a = 0, w1 = v, w2 = v, dir = dir } end
local function W(L, v, dir) local q = w(v, dir); q.b = L; return q end
local function P(a, p, dir) return { t = "P", a = a, p = p, dir = dir } end
local FIJO = { ux = true, uy = true, rz = true }
local ART = { ux = true, uy = true }
local ROD = { uy = true }

local function M(nodos, barras) return { nodos = nodos, barras = barras } end

local function portal(apoyo, carga2, viga, col, h2)
  return M({ N(0, 0, apoyo), N(0, 4, nil, carga2), N(6, h2 or 4), N(6, 0, apoyo) },
    { B(1, 2, col), B(2, 3, viga), B(4, 3) })
end

local casos = {
  voladizo_apoyado = M({ N(0, 0, FIJO), N(6, 0, ROD) }, { B(1, 2, { cargas = { W(6, -10) } }) }),
  continua2 = M({ N(0, 0, ART), N(6, 0, ROD), N(12, 0, ROD) },
    { B(1, 2, { cargas = { W(6, -10) } }), B(2, 3, { cargas = { W(6, -10) } }) }),
  continua3 = M({ N(0, 0, FIJO), N(5, 0, ROD), N(11, 0, ROD), N(15, 0, ART) },
    { B(1, 2, { cargas = { W(5, -12) } }), B(2, 3, { cargas = { P(2, -30) }, I = 2e-4 }),
      B(3, 4, { cargas = { W(4, -8) } }) }),
  volado = M({ N(0, 0, ART), N(6, 0, ROD), N(8, 0) },
    { B(1, 2, { cargas = { W(6, -10) } }), B(2, 3, { cargas = { W(2, -10), P(2, -15) } }) }),
  portal_emp_lat = portal(FIJO, { fx = 20 }),
  portal_art_lat = portal(ART, { fx = 20 }),
  portal_emp_grav = portal(FIJO, nil, { cargas = { P(2, -40) } }),
  portal_art_grav = portal(ART, nil, { cargas = { P(2, -40), W(6, -5) } }),
  dos_pisos = M({ N(0, 0, FIJO), N(0, 3, nil, { fx = 15 }), N(0, 6, nil, { fx = 10 }), N(5, 6), N(5, 3), N(5, 0, FIJO) },
    { B(1, 2), B(2, 3), B(3, 4, { cargas = { W(5, -10) } }), B(5, 4), B(6, 5), B(2, 5, { cargas = { W(5, -20) } }) }),
  columna_inclinada = M({ N(0, 0, FIJO), N(2, 4, nil, { fx = 25, fy = -10 }), N(7, 4), N(7, 0, FIJO) },
    { B(1, 2, { cargas = { W(4.4721359549995796, -6) } }), B(2, 3, { cargas = { W(5, -15) } }), B(4, 3) }),
  dos_aguas = M({ N(0, 0, FIJO), N(0, 4, nil, { fx = 8 }), N(5, 6), N(10, 4), N(10, 0, FIJO) },
    { B(1, 2), B(2, 3, { cargas = { W(5.385164807134504, -7) } }),
      B(3, 4, { cargas = { W(5.385164807134504, -7, "L") } }), B(5, 4) }),
  dos_aguas_art = M({ N(0, 0, ART), N(0, 4), N(5, 6, nil, { fy = -30 }), N(10, 4), N(10, 0, ART) },
    { B(1, 2), B(2, 3, { cargas = { W(5.385164807134504, -7, "GX") } }), B(3, 4), B(5, 4) }),
  rotula_extremo = portal(FIJO, { fx = 20 }, { rot_j = true, cargas = { W(6, -10) } }),
  rotula_i_punt = portal(FIJO, { fx = 20 }, { rot_i = true, cargas = { P(2, -30) } }),
  cercha_arriostra = M({ N(0, 0, FIJO), N(0, 4, nil, { fx = 20 }), N(6, 4), N(6, 0, FIJO) },
    { B(1, 2, { cargas = { W(4, -5, "GX") } }), B(2, 3, { cargas = { W(6, -10) } }), B(4, 3),
      B(1, 3, { tipo = "cercha", cargas = { W(7.211102550927978, -2) } }) }),
  resortes = M({ N(0, 0, { ux = true, uy = true, kr = 8000 }), N(5, 0, { ky = 3000 }), N(9, 0, ROD) },
    { B(1, 2, { cargas = { W(5, -10) } }), B(2, 3, { cargas = { W(4, -10) } }) }),
  resorte_lateral = M({ N(0, 0, FIJO), N(0, 4, nil, { fx = 20 }), N(6, 4, { kx = 2000 }), N(6, 0, ART) },
    { B(1, 2), B(2, 3, { cargas = { W(6, -10) } }), B(4, 3) }),
  asentamiento = M({ N(0, 0, FIJO), N(5, 0, { uy = true, dy = -0.01 }), N(10, 0, { uy = true, rz = false }) },
    { B(1, 2), B(2, 3) }),
  asentamiento_portal = M({ N(0, 0, FIJO), N(0, 4), N(6, 4), N(6, 0, { ux = true, uy = true, rz = true,
    dx = 0.008, dy = -0.012, drz = 0.002 }) }, { B(1, 2), B(2, 3), B(4, 3) }),
  gradiente = M({ N(0, 0, FIJO), N(5, 0, ROD), N(9, 0, ROD) },
    { B(1, 2, { cargas = { { t = "T", dg = 20, h = 0.4 } } }), B(2, 3) }),
  du_libre = M({ N(0, 0, FIJO), N(0, 4), N(6, 4), N(6, 0, ART) },
    { B(1, 2), B(2, 3, { cargas = { { t = "T", du = 30 }, W(6, -10) } }), B(4, 3) }),
  momento_nodal = portal(FIJO, { mz = 25, fx = 5 }),
  trapecio = M({ N(0, 0, FIJO), N(6, 0, ROD), N(10, 0, FIJO) },
    { B(1, 2, { cargas = { { t = "w", a = 1, b = 4.5, w1 = -5, w2 = -18 }, { t = "M", a = 2, m = 12 } } }),
      B(2, 3, { cargas = { { t = "w", a = 0, b = 2, w1 = -10, w2 = 0 } } }) }),
  cargas_en_extremos = M({ N(0, 0, FIJO), N(0, 4, nil, { fx = 5 }), N(6, 4), N(6, 0, FIJO) },
    { B(1, 2), B(2, 3, { cargas = { P(0, -10), P(6, -7), P(6, 4, "GX"), { t = "M", a = 0, m = 9 },
      { t = "M", a = 6, m = -6 }, W(6, -5) } }), B(4, 3) }),
  biempotrada = M({ N(0, 0, FIJO), N(6, 0, FIJO) }, { B(1, 2, { cargas = { W(6, -10) } }) }),
  biempotrada_axial = M({ N(0, 0, FIJO), N(6, 0, FIJO) }, { B(1, 2, { cargas = { P(2, -30), P(3, 8, "GX") } }) }),
  momento_apoyo = M({ N(0, 0, FIJO, { mz = 7, fy = -3 }), N(6, 0, ROD) }, { B(1, 2, { cargas = { W(6, -10) } }) }),
}

local orden = {}
for k in pairs(casos) do orden[#orden + 1] = k end
table.sort(orden)

---------------------------------------------------------------------- esquema
local function texto_ok(nombre, s)
  local bien = type(s) == "string" and s ~= ""
  if bien then
    local l = " " .. s:lower() .. " "
    bien = not (l:find("[^%a]nan[^%a]") or l:find("[^%a]inf[^%a]") or l:find("%-0[^%.%d]")
      or l:find("−0[^%.%d]") or l:find("%?"))
  end
  cierto(nombre .. ": texto valido", bien, s)
end

local function esquema(nombre, Bl)
  cierto(nombre .. ": hay bloques", type(Bl) == "table" and #Bl > 0)
  for _, b in ipairs(Bl) do
    if b.t == "h" or b.t == "p" or b.t == "ec" or b.t == "ok" or b.t == "mal" then
      texto_ok(nombre, b.s)
    elseif b.t == "tab" then
      cierto(nombre .. ": columnas", #b.cab >= 1 and #b.cab <= 6)
      for _, c in ipairs(b.cab) do texto_ok(nombre, c) end
      for _, f in ipairs(b.filas) do
        cierto(nombre .. ": largo de fila", #f == #b.cab)
        for _, c in ipairs(f) do texto_ok(nombre, c) end
      end
    elseif b.t == "mat" then
      texto_ok(nombre, b.s); texto_ok(nombre, b.u)
      cierto(nombre .. ": filas de " .. b.s, #b.m == #b.fil)
      for _, f in ipairs(b.m) do
        cierto(nombre .. ": columnas de " .. b.s, #f == #b.col)
        for _, v in ipairs(f) do
          cierto(nombre .. ": numero", type(v) == "number" and v == v and abs(v) < math.huge
            and not (v == 0 and 1 / v < 0), v)
        end
      end
    else
      cierto(nombre .. ": tipo de bloque", false, b.t)
    end
  end
end

---------------------------------------------------------------------- lectura de ecuaciones
-- "−30 + 5·θ2 − 2·Δ1" -> const, { ["θ2"] = 5, ["Δ1"] = -2 }
local function leer(s)
  s = s:gsub(" − ", " + -"):gsub("^−", "-")
  local c, coef = 0, {}
  for t in (s .. " + "):gmatch("(.-) %+ ") do
    local v, et = t:match("^(.-)·(.+)$")
    if v then coef[et] = (coef[et] or 0) + assert(tonumber(v), s)
    elseif tonumber(t) then c = c + tonumber(t)
    else
      local sg, et2 = t:match("^(%-?)([θΔ].*)$")
      et2 = assert(et2, "no se lee: " .. s)
      coef[et2] = (coef[et2] or 0) + (sg == "-" and -1 or 1)
    end
  end
  return c, coef
end

local function copia(m, f)
  local n = { nodos = m.nodos, barras = {} }
  for e, b in ipairs(m.barras) do
    local c = {}
    for k, v in pairs(b) do c[k] = v end
    c.A = b.A * f
    n.barras[e] = c
  end
  return n
end

local function tabla(Bl, c1, c3)
  for _, b in ipairs(Bl) do
    if b.t == "tab" and b.cab[1] == c1 and (not c3 or b.cab[3] == c3) then return b end
  end
end

---------------------------------------------------------------------- revision completa
local function revisar(nombre, m, u)
  local res, err = S.resolver(m)
  if not res then return cierto(nombre .. ": resolver", false, err and err.msg) end
  local ok, motivo = R.aplica(m, res)
  if not ok then return cierto(nombre .. ": aplica", false, motivo) end
  local doc = R.generar(m, res, u)
  cierto(nombre .. ": capitulos", doc.metodo == "Pendiente-deflexión" and #doc.caps == 8)
  local caps = {}
  for i, c in ipairs(doc.caps) do
    cierto(nombre .. ": titulo perezoso", type(c.titulo) == "string" and type(c.bloques) == "function")
    local okc, Bl = pcall(c.bloques)
    if not okc then return cierto(nombre .. ": " .. c.titulo, false, Bl) end
    esquema(nombre .. "/" .. c.titulo, Bl)
    caps[i] = Bl
    for _, b in ipairs(Bl) do
      cierto(nombre .. ": sin mal", b.t ~= "mal", b.s)
    end
  end
  local sol = doc.sistema()
  local n = #sol.x
  cierto(nombre .. ": n <= 12", n <= 12 and #sol.A == n and #sol.b == n and #sol.etq == n and #sol.clase == n)

  -- prueba fuerte: rigidez con areas enormes
  local rr = assert(S.resolver(copia(m, FACTOR)))
  local escM, escQ = 1e-3, 1e-6
  for e = 1, #m.barras do
    escM = max(escM, abs(rr.barras[e].fl[3]), abs(rr.barras[e].fl[6]))
  end
  local ref = {}
  local et2x = {}
  for k = 1, n do
    local tipo, num_ = sol.etq[k]:match("^(.-)(%d+)$")
    if tipo == "θ" then ref[k] = rr.d[tonumber(num_)].rz end
    et2x[sol.etq[k]] = sol.x[k]
  end
  -- Δk: se identifica en el capitulo de incognitas
  for _, b in ipairs(caps[2]) do
    local k, c, nodo = (b.s or ""):match("^Δ(%d+) = ([uv])(%d+)$")
    if k then
      local d = rr.d[tonumber(nodo)]
      for i = 1, n do if sol.etq[i] == "Δ" .. k then ref[i] = c == "u" and d.ux or d.uy end end
    end
  end
  for k = 1, n do escQ = max(escQ, abs(ref[k] or 0)) end
  for k = 1, n do
    cerca(nombre .. ": " .. sol.etq[k], sol.x[k], ref[k], TOL, escQ)
    if ref[k] then peor = max(peor, abs(sol.x[k] - ref[k]) / escQ) end
  end

  -- momentos, cortantes, N y reacciones mostrados
  local ext = caps[7]
  local tm, tv, tn = tabla(ext, "Barra", "Mij"), tabla(ext, "Barra", "V en i"), tabla(ext, "Barra", "N en i")
  local tr = tabla(ext, "Nodo")
  local F = u.F
  local esc = escM
  for e = 1, #m.barras do
    for a = 1, 6 do esc = max(esc, abs(rr.barras[e].fl[a])) end
  end
  esc = esc * F
  local M5 = 2e-4
  for e, b in ipairs(m.barras) do
    local fl = rr.barras[e].fl
    local _, Vi, Mi = E.eval(rr, e, 0)
    local _, Vj, Mj = E.eval(rr, e, rr.barras[e].L)
    local f = tm.filas[e]
    cerca(nombre .. ": Mij " .. e, tonumber(f[3]), fl[3] * F, M5, escM * F)
    cerca(nombre .. ": Mji " .. e, tonumber(f[4]), fl[6] * F, M5, escM * F)
    peor = max(peor, abs(tonumber(f[3]) - fl[3] * F) / (escM * F) > 1e-4 and 1 or 0)
    cerca(nombre .. ": M(i) " .. e, tonumber(f[5]), Mi * F, M5, escM * F)
    cerca(nombre .. ": M(j) " .. e, tonumber(f[6]), Mj * F, M5, escM * F)
    cerca(nombre .. ": Vi " .. e, tonumber(tv.filas[e][3]), Vi * F, M5, esc)
    cerca(nombre .. ": Vj " .. e, tonumber(tv.filas[e][4]), Vj * F, M5, esc)
    if tn.filas[e][3] ~= "*" then
      local Ni = E.eval(rr, e, 0)
      local Nj = E.eval(rr, e, rr.barras[e].L)
      -- con areas enormes N pierde precision en rigidez
      cerca(nombre .. ": Ni " .. e, tonumber(tn.filas[e][3]), Ni * F, 1e-3, esc)
      cerca(nombre .. ": Nj " .. e, tonumber(tn.filas[e][4]), Nj * F, 1e-3, esc)
    end
  end
  for _, f in ipairs(tr.filas) do
    local r = rr.reac[tonumber(f[1])]
    for c, v in ipairs({ r.rx, r.ry, r.mz }) do
      local s = f[c + 1]
      if s ~= "*" and s ~= "-" then cerca(nombre .. ": R" .. f[1] .. "," .. c, tonumber(s), v * F, 1e-3, esc) end
    end
  end

  -- ecuaciones mostradas: barras
  local mval = {}
  for _, b in ipairs(caps[4]) do
    local lab, expr = (b.s or ""):match("^(M[%d%-]+) = (.*)$")
    if lab and b.t == "ec" then
      local c, coef = leer(expr)
      local v, mag = c, abs(c)
      for et, a in pairs(coef) do
        local x = et2x[et]
        cierto(nombre .. ": incognita " .. et, x ~= nil)
        v, mag = v + a * (x or 0), mag + abs(a * (x or 0))
      end
      mval[lab] = { v, mag }
    end
  end
  for e, b in ipairs(m.barras) do
    local a, c = mval["M" .. b.ni .. b.nj], mval["M" .. b.nj .. b.ni]
    if a then cerca(nombre .. ": ec M ij " .. e, a[1], tonumber(tm.filas[e][3]), 2e-4, max(a[2], escM * F)) end
    if c then cerca(nombre .. ": ec M ji " .. e, c[1], tonumber(tm.filas[e][4]), 2e-4, max(c[2], escM * F)) end
  end

  -- sistema reconstruido con las lineas "Suma:" mostradas
  local A, bb, k = {}, {}, 0
  for _, b in ipairs(caps[5]) do
    local izq, der = (b.s or ""):match("^Suma: (.*) = (.-)$")
    if izq then
      k = k + 1
      local _, coef = leer(izq)
      A[k] = {}
      for j = 1, n do A[k][j] = coef[sol.etq[j]] or 0 end
      bb[k] = tonumber(der)
    end
  end
  cierto(nombre .. ": una suma por incognita", k == n, k .. "/" .. n)
  if k == n and n > 0 then
    local x = LA.solve(A, bb, n)
    cierto(nombre .. ": sistema mostrado regular", x ~= nil)
    for j = 1, n do cerca(nombre .. ": x mostrada " .. j, x[j], sol.x[j], 2e-3, escQ) end
    for i = 1, n do
      for j = 1, n do
        cerca(nombre .. ": A mostrada", A[i][j], sol.A[i][j] * F, 1e-4, sol.A[i][i] * F * 1e-3)
      end
      cerca(nombre .. ": simetrica", sol.A[i][1], sol.A[1][i], 1e-8, sol.A[i][i])
    end
  end

  -- terminos de cada ecuacion suman la linea "Suma:"
  local ac
  for _, b in ipairs(caps[5]) do
    if b.t == "h" then ac = { c = 0, coef = {}, mag = 0 }
    elseif b.t == "ec" and ac then
      local izq, der = b.s:match("^Suma: (.*) = (.-)$")
      if izq then
        local _, coef = leer(izq)
        for _, et in ipairs(sol.etq) do
          cerca(nombre .. ": suma " .. et, ac.coef[et] or 0, coef[et] or 0, 2e-4, ac.mag)
        end
      else
        local expr = b.s:match("^M[%d%-]+ = (.*)$") or b.s:match("^kr·θ%d+ = (.*)$")
          or b.s:match("^−%(.-%)·%(?[^ ]- = (.*)$") or b.s:match("^Resorte .- = (.*)$")
        -- las lineas de cargas solo aportan constante
        if expr and not expr:match("^M") then
          local _, coef = leer(expr)
          for et, a in pairs(coef) do ac.coef[et] = (ac.coef[et] or 0) + a; ac.mag = max(ac.mag, abs(a)) end
        end
      end
    end
  end
  return doc, caps, sol, res
end

for _, nombre in ipairs(orden) do revisar(nombre, casos[nombre], U1) end

---------------------------------------------------------------------- valores de libro
do
  local function momentos(nombre)
    local m = casos[nombre]
    local doc = R.generar(m, assert(S.resolver(m)), U1)
    return tabla(doc.caps[7].bloques(), "Barra", "Mij").filas, doc
  end
  local f = momentos("voladizo_apoyado")
  cerca("libro voladizo wL²/8", tonumber(f[1][3]), 45)
  cerca("libro voladizo M apoyo simple", tonumber(f[1][4]), 0, 1e-6, 45)
  local g = momentos("continua2")
  cerca("libro dos vanos -wL²/8", tonumber(g[1][6]), -45)
  cerca("libro dos vanos -wL²/8 b", tonumber(g[2][5]), -45)
  local h, doc = momentos("biempotrada")
  cerca("libro biempotrada", tonumber(h[1][3]), 30)
  cierto("biempotrada: 0 incognitas", #doc.sistema().x == 0)
  local bl = doc.caps[3].bloques()
  local hay = false
  for _, b in ipairs(bl) do if b.s == "FEM12 = +wL²/12 = +10·6²/12 = 30" then hay = true end end
  cierto("formula wL²/12", hay)
  local m = casos.portal_emp_grav
  bl = R.generar(m, assert(S.resolver(m)), U1).caps[3].bloques()
  hay = false
  for _, b in ipairs(bl) do if (b.s or ""):find("^FEM23 = %+Pab²/L²") then hay = true end end
  cierto("formula Pab²/L²", hay)
  -- cercha arriostrando: sin desplazamiento lateral
  m = casos.cercha_arriostra
  local d2 = R.generar(m, assert(S.resolver(m)), U1)
  for _, et in ipairs(d2.sistema().etq) do cierto("arriostrada sin Δ", not et:find("Δ")) end
  m = casos.dos_pisos
  local nd = 0
  for _, et in ipairs(R.generar(m, assert(S.resolver(m)), U1).sistema().etq) do
    if et:find("Δ") then nd = nd + 1 end
  end
  cierto("dos pisos: dos Δ", nd == 2, nd)
end

---------------------------------------------------------------------- no aplica
do
  local function no(nombre, m, patron)
    local res = S.resolver(m)
    cierto(nombre .. ": resuelve", res ~= nil)
    local ok, motivo = R.aplica(m, res)
    cierto(nombre .. ": no aplica", ok == false and type(motivo) == "string" and motivo:find(patron), motivo)
  end
  cierto("sin res", R.aplica(casos.biempotrada, nil) == false)
  no("cercha pura", M({ N(0, 0, ART), N(4, 0, ROD), N(2, 3, nil, { fy = -10 }) },
    { B(1, 2, { tipo = "cercha" }), B(2, 3, { tipo = "cercha" }), B(1, 3, { tipo = "cercha" }) }), "cercha")
  no("du impedido", M({ N(0, 0, FIJO), N(6, 0, FIJO) }, { B(1, 2, { cargas = { { t = "T", du = 20 } } }) }),
    "Δu.*barra 1")
  no("asentamiento incompatible", M({ N(0, 0, FIJO), N(6, 0, { ux = true, dx = 0.01, uy = true }) },
    { B(1, 2) }), "asentamientos.*barra 1")
  local nodos, barras = { N(0, 0, FIJO) }, {}
  for i = 1, 13 do
    nodos[i + 1] = N(3 * i, 0, ROD)
    barras[i] = B(i, i + 1, { cargas = { W(3, -1) } })
  end
  no("demasiadas", M(nodos, barras), "13 incógnitas")
  nodos[14], barras[13] = nil, nil
  local m = M(nodos, barras)
  cierto("12 incognitas aplica", R.aplica(m, S.resolver(m)) == true)
  revisar("doce_vanos", m, U1)
end

---------------------------------------------------------------------- unidades
do
  for _, nombre in ipairs({ "portal_emp_lat", "resortes", "asentamiento_portal", "rotula_i_punt" }) do
    local _, c1, s1 = revisar(nombre .. " kN", casos[nombre], U1)
    local _, c2, s2 = revisar(nombre .. " N", casos[nombre], UN)
    for i = 1, #s1.x do cerca(nombre .. ": x internas", s2.x[i], s1.x[i]) end
    local a, b = tabla(c1[7], "Barra", "Mij"), tabla(c2[7], "Barra", "Mij")
    for e, f in ipairs(a.filas) do
      cerca(nombre .. ": escala M", tonumber(b.filas[e][3]), 1000 * tonumber(f[3]), 2e-4, 1000)
    end
  end
end

print(string.format("test_pendiente: %d comprobaciones, %d fallos; peor error relativo de θ/Δ %.1e", total, fallos, peor))
os.exit(fallos == 0 and 0 or 1)
