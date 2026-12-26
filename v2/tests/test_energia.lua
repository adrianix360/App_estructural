-- tests/test_energia.lua: memoria de la energia de deformacion (src/metodos/energia.lua).
-- Desde la raiz:  LUA_PATH="./?.lua;./tests/?.lua;./src/?.lua" lua5.1 tests/test_energia.lua
local json = require("json")
local S = require("core.solver")
local E = require("core.esfuerzos")
local Pt = require("metodos.punto")
local R = require("metodos.energia")
local abs, max, sqrt = math.abs, math.max, math.sqrt
local total, fallos = 0, 0
local function cierto(nombre, cond, detalle)
  total = total + 1
  if not cond then
    fallos = fallos + 1
    print("  FALLA " .. nombre .. (detalle and (" (" .. tostring(detalle) .. ")") or ""))
  end
end
local function cerca(nombre, v, e, tol, esc)
  if type(v) ~= "number" then return cierto(nombre, false, "no es numero: " .. tostring(v)) end
  local den = max(abs(e), esc or 0, 1e-12)
  cierto(nombre, abs(v - e) <= (tol or 1e-6) * den, "obtenido " .. v .. " esperado " .. e)
end

local U1 = { F = 1, uF = "kN", uM = "kN·m", E = 1e-6, uE = "GPa", A = 1e4, uA = "cm²", I = 1e8, uI = "cm4",
  D = 1000, uD = "mm" }
local UN = { F = 1000, uF = "N", uM = "N·m", E = 1000, uE = "Pa", A = 1, uA = "m²", I = 1, uI = "m4",
  D = 1, uD = "m" }

---------------------------------------------------------------------- esquema
local function texto_ok(nombre, s)
  local bien = type(s) == "string" and s ~= ""
  if bien and s ~= "-" then
    local l = " " .. s:lower() .. " "
    bien = not (l:find("[^%a]nan[^%a]") or l:find("[^%a]inf[^%a]") or l:find("%-0[^%.%de]")
      or l:find("%-0$") or l:find("−0[^%.%d]"))
  end
  cierto(nombre .. ": texto valido", bien, s)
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
        cierto(nombre .. ": largo de fila", #f == #b.cab, #f .. "/" .. #b.cab)
        for _, c in ipairs(f) do texto_ok(nombre, c) end
      end
    elseif b.t == "mat" then
      texto_ok(nombre, b.s); texto_ok(nombre, b.u)
      cierto(nombre .. ": filas de " .. b.s, #b.m == #b.fil)
      for _, f in ipairs(b.m) do
        cierto(nombre .. ": columnas de " .. b.s, #f == #b.col, #f .. "/" .. #b.col)
        for _, v in ipairs(f) do
          cierto(nombre .. ": numero en " .. b.s, type(v) == "number" and v == v and abs(v) < math.huge
            and not (v == 0 and 1 / v < 0), v)
        end
      end
    else
      cierto(nombre .. ": tipo de bloque", false, b.t)
    end
  end
end

---------------------------------------------------------------------- lectura
local function texto(B)
  local t = {}
  for _, b in ipairs(B) do
    if b.s then t[#t + 1] = b.s end
    if b.t == "tab" then for _, f in ipairs(b.filas) do t[#t + 1] = table.concat(f, " | ") end end
  end
  return table.concat(t, "\n")
end
local function tabla(B, cab1)
  for _, b in ipairs(B) do if b.t == "tab" and b.cab[1] == cab1 then return b end end
end
local function tiene(B, s) return texto(B):find(s, 1, true) ~= nil end
local function hay(B, tipo) for _, b in ipairs(B) do if b.t == tipo then return b.s end end end

local TITULOS = { "Datos", "Fórmulas", "Energía por barra", "Resumen", "Trabajo externo",
  "Comprobación" }

local function capitulos(nombre, m, res, u)
  local ok, doc = pcall(R.generar, m, res, u)
  if not ok then cierto(nombre .. ": generar", false, doc) return end
  cierto(nombre .. ": capitulos", doc.metodo == "Energía de deformación" and #doc.caps == #TITULOS)
  cierto(nombre .. ": sin sistema", doc.sistema == nil)
  local caps = {}
  for i, c in ipairs(doc.caps) do
    cierto(nombre .. ": titulo", c.titulo == TITULOS[i] and type(c.bloques) == "function")
    local okc, B = pcall(c.bloques)
    if not okc then cierto(nombre .. ": " .. c.titulo, false, B) return end
    esquema(nombre .. "/" .. c.titulo, B)
    for _, b in ipairs(B) do
      local s = b.s or ""
      cierto(nombre .. ": sin combinados", not s:find("\204[\128-\191]") and not s:find("\205[\128-\175]"), s)
      cierto(nombre .. ": sin mal", b.t ~= "mal", s)
      if b.t == "ec" then
        local _, n = s:gsub("=", "")
        cierto(nombre .. ": una igualdad", n <= 1 or s:find("en x = ", 1, true), s)
      end
    end
    caps[i] = B
  end
  return caps
end

-- U por integracion numerica (Simpson) de los diagramas de res, mas los resortes.
local KR, CD, RC = { "kx", "ky", "kr" }, { "ux", "uy", "rz" }, { "rx", "ry", "mz" }
local function numerica(m, res)
  local U = 0
  local partes = {}
  for e, b in ipairs(m.barras) do
    local rb = res.barras[e]
    local I = (b.I and b.I > 0) and b.I or b.A * rb.L ^ 2 * 1e-3
    local um, un = 0, 0
    for _, tr in ipairs(rb.tramos) do
      local n, h = 40, (tr.x1 - tr.x0) / 40
      for i = 0, n do
        local x = tr.x0 + h * i
        local c = (i == 0 or i == n) and 1 or (i % 2 == 1 and 4 or 2)
        local N, M = 0, 0
        for k = #tr.N, 1, -1 do N = N * x + tr.N[k] end
        for k = #tr.M, 1, -1 do M = M * x + tr.M[k] end
        um = um + c * h / 3 * M * M / (2 * b.E * I)
        un = un + c * h / 3 * N * N / (2 * b.E * b.A)
      end
    end
    partes[e] = { um, un }
    U = U + um + un
  end
  for i, n in ipairs(m.nodos) do
    local ap = n.apoyo or {}
    for d = 1, 3 do
      if not ap[CD[d]] and (ap[KR[d]] or 0) > 0 then
        U = U + res.reac[i][RC[d]] ^ 2 / (2 * ap[KR[d]])
      end
    end
  end
  return U, partes
end

local function valor(B, ini)
  local r
  for _, b in ipairs(B) do
    local v = b.t == "ec" and b.s:match("^" .. ini .. " = (%S+)")
    if v then r = tonumber(v) end
  end
  return r
end

local revisados, ceros = 0, 0
local function revisar(nombre, m, u)
  u = u or U1
  local res, err = S.resolver(m)
  if not res then cierto(nombre .. ": resolver", false, err and err.msg) return end
  cierto(nombre .. ": aplica", R.aplica(m, res) == true)
  local caps = capitulos(nombre, m, res, u)
  if not caps then return end
  revisados = revisados + 1
  local Un, partes = numerica(m, res)
  Un = Un * u.F
  local porbarra, resumen, trab, comp = caps[3], caps[4], caps[5], caps[6]
  local U, W = valor(comp, "U"), valor(comp, "W")
  cierto(nombre .. ": hay U y W", U ~= nil and W ~= nil)
  if not (U and W) then return end
  cierto(nombre .. ": ok", hay(comp, "ok") ~= nil)
  -- magnitud de los aportes a W (pueden cancelarse)
  local t = tabla(trab, "Aporte")
  local suma, mag = 0, 0
  for _, f in ipairs(t and t.filas or {}) do
    local x = tonumber(f[2])
    suma, mag = suma + x, mag + abs(x)
  end
  local esc = max(mag, abs(U))
  local piso = 1e-9 * u.F
  if U == 0 then ceros = ceros + 1 end
  cerca(nombre .. ": U = W", W, U, 2e-4, esc * 1e-2 + piso)
  cerca(nombre .. ": U contra integracion numerica", U, Un, 1e-4, piso + esc * 1e-6)
  cerca(nombre .. ": los aportes suman W", suma, W, 2e-4, esc + piso)
  cerca(nombre .. ": U del resumen", valor(resumen, "U"), U, 1e-9, 1e-12)
  cerca(nombre .. ": W del trabajo", valor(trab, "W"), W, 1e-9, 1e-12)
  -- cada aporte: la sustitucion da el valor
  local sust = 0
  for i, b in ipairs(trab) do
    local s = b.t == "ec" and b.s:match("^W = (.+)$")
    if s and s:find("0.5·", 1, true) then
      local p = 1
      if s:sub(1, #"−") == "−" then p, s = -1, s:sub(#"−" + 1) end
      for x in (s:gsub("·", " ")):gmatch("%S+") do p = p * tonumber((x:gsub("[%(%)]", ""))) end
      local v = tonumber(trab[i + 1].s:match("^W = (%S+)"))
      cerca(nombre .. ": sustitucion W", p, v, 5e-4, esc * 1e-3 + piso)
      sust = sust + 1
    end
  end
  cierto(nombre .. ": cada aporte con sustitucion", sust == (t and #t.filas or 0), sust)
  -- resumen: filas y total
  local r = tabla(resumen, "Barra")
  cierto(nombre .. ": una fila por barra", r and #r.filas == #m.barras)
  local sb, pct = 0, 0
  for e, f in ipairs(r.filas) do
    local um, un, tot = tonumber(f[2]), tonumber(f[3]), tonumber(f[4])
    cerca(nombre .. ": U(M) " .. e, um, partes[e][1] * u.F, 2e-4, esc * 1e-6 + piso)
    cerca(nombre .. ": U(N) " .. e, un, partes[e][2] * u.F, 2e-4, esc * 1e-6 + piso)
    cerca(nombre .. ": fila suma " .. e, um + un, tot, 2e-4, esc * 1e-6 + piso)
    sb, pct = sb + tot, pct + tonumber(f[5])
  end
  local sr = valor(resumen, "U resortes") or 0
  cerca(nombre .. ": barras + resortes", sb + sr, U, 2e-4, piso)
  if sr ~= 0 then pct = pct + tonumber(texto(resumen):match("U resortes = [^\n]-%((%S+) %%%)")) end
  if U ~= 0 then cerca(nombre .. ": 100 %", pct, 100, 0.01) end

  -- detalle por barra: cociente = U(M), U(N) y coincide con el resumen
  local e, coc
  for _, b in ipairs(porbarra) do
    if b.t == "h" then e = tonumber(b.s:match("^Barra (%d+) "))
    elseif b.t == "ec" and e then
      local t2, a, d = b.s:match("^U%(([MN])%) = (%S+)/%(2·(%S+)%)$")
      if t2 then
        local x, y = a:match("^(.-)²·(.+)$")
        if x then a = tonumber((x:gsub("[%(%)]", ""))) ^ 2 * tonumber(y) else a = tonumber(a) end
        coc = a / (2 * tonumber(d))
      else
        local t3, v = b.s:match("^U%(([MN])%) = (%S+) %S+$")
        if t3 then
          cerca(nombre .. ": cociente U " .. e, coc, tonumber(v), 5e-4, esc * 1e-6 + piso)
          cerca(nombre .. ": detalle = resumen " .. e, tonumber(v), tonumber(r.filas[e][t3 == "M" and 2 or 3]),
            1e-9, 1e-12)
        end
      end
    elseif b.t == "tab" and b.cab[2] and b.cab[2]:find("^N %[") then
      for _, f in ipairs(b.filas) do
        local N, L, EA, x = tonumber(f[2]), tonumber(f[3]), tonumber(f[4]), tonumber(f[5])
        cerca(nombre .. ": N²L/2EA " .. f[1], N * N * L / (2 * EA), x, 5e-4, esc * 1e-6 + piso)
        cerca(nombre .. ": cercha = resumen " .. f[1], x, tonumber(r.filas[tonumber(f[1])][4]), 1e-9, 1e-12)
      end
    end
  end
  return U, res, caps
end

local function copia(t)
  if type(t) ~= "table" then return t end
  local r = {}
  for k, v in pairs(t) do r[k] = copia(v) end
  return r
end

-- El mismo modelo con todas las barras dibujadas al reves.
local function al_reves(m)
  local r = copia(m)
  for _, b in ipairs(r.barras) do
    local a, c = r.nodos[b.ni], r.nodos[b.nj]
    local L = sqrt((c.x - a.x) ^ 2 + (c.y - a.y) ^ 2)
    b.ni, b.nj = b.nj, b.ni
    b.rot_i, b.rot_j = b.rot_j, b.rot_i
    for _, q in ipairs(b.cargas or {}) do
      local s = (q.dir == "L" or q.dir == "LX") and -1 or 1
      if q.t == "P" then q.a, q.p = L - q.a, q.p * s
      elseif q.t == "M" then q.a = L - q.a
      elseif q.t == "T" then q.dg = q.dg and -q.dg
      else
        local a1, b1 = q.a or 0, q.b or L
        q.a, q.b = L - b1, L - a1
        q.w1, q.w2 = (q.w2 or q.w1) * s, q.w1 * s
      end
    end
  end
  return r
end

local function completo(nombre, m)
  local U, res, caps = revisar(nombre, m, U1)
  local N = revisar(nombre .. " (N)", m, UN)
  local r = revisar(nombre .. " (al reves)", al_reves(m), U1)
  if U then
    if N then cerca(nombre .. ": N·m", N, U * 1000, 2e-4, 1e-9) end
    if r then cerca(nombre .. ": al reves", r, U, 2e-4, 1e-9) end
  end
  return U, res, caps
end

print("== casos de tests/casos")
for _, nombre in ipairs(json.decode_file("tests/ref/indice.json")) do
  completo(nombre, json.decode_file("tests/casos/" .. nombre .. ".json"))
end

print("== casos de nudos")
local CN = require("casos_nudos")
local orden = {}
for k in pairs(CN.casos) do orden[#orden + 1] = k end
table.sort(orden)
for _, k in ipairs(orden) do completo(k, CN.casos[k]) end

print("== casos a mano")
local EMP = { ux = true, uy = true, rz = true }
local PIN = { ux = true, uy = true }
local ROD = { uy = true }
local Em, Am, Im = 2e8, 0.01, 1e-4
local EI, EA = Em * Im, Em * Am
local function modelo(nodos, barras)
  local m = { ver = 1, nodos = {}, barras = {} }
  for i, n in ipairs(nodos) do m.nodos[i] = { x = n[1], y = n[2], apoyo = n[3], carga = n[4] } end
  for i, b in ipairs(barras) do
    local t = { ni = b[1], nj = b[2], tipo = "portico", E = Em, A = Am, I = Im, cargas = {} }
    for k, v in pairs(b[3] or {}) do t[k] = v end
    m.barras[i] = t
  end
  return m
end
local function w(v, a, b, v2, dir) return { t = "w", a = a, b = b, w1 = v, w2 = v2 or v, dir = dir } end
local C = { tipo = "cercha" }

do -- libro: voladizo con carga en la punta: U = P²L³/6EI
  local m = modelo({ { 0, 0, EMP }, { 4, 0, nil, { fy = -10 } } }, { { 1, 2 } })
  local U, res, c = completo("voladizo P", m)
  cerca("P²L³/6EI", U, 100 * 64 / (6 * EI), 1e-4)
  cierto("integral de libro", tiene(c[3], "∫M² dx = 2133.3"), texto(c[3]))
  cierto("sin avisos de temperatura", not tiene(c[2], "no vale") and not tiene(c[5], "no vale"))
end

do -- libro: viga simple con carga uniforme: U = w²L⁵/240EI
  local m = modelo({ { 0, 0, PIN }, { 6, 0, ROD } }, { { 1, 2, { cargas = { w(-8, 0, 6) } } } })
  local U, res, c = completo("viga simple w", m)
  cerca("w²L⁵/240EI", U, 64 * 6 ^ 5 / (240 * EI), 1e-4)
  cierto("trabajo de w", tiene(c[5], "½∫w·v dx"))
end

do -- libro: barra a traccion, carga en nodo: U = P²L/2EA
  local m = modelo({ { 0, 0, EMP }, { 5, 0, nil, { fx = 40 } } }, { { 1, 2 } })
  local U = completo("traccion", m)
  cerca("P²L/2EA", U, 1600 * 5 / (2 * EA), 1e-4)
  local a = modelo({ { 0, 0, EMP }, { 5, 0 } }, { { 1, 2, { cargas = { w(6, 0, 5, 6, "LX") } } } })
  local Ua, _, c = completo("axial repartida", a)
  cerca("w²L³/6EA", Ua, 36 * 125 / (6 * EA), 1e-4)
  cierto("trabajo con u", tiene(c[5], "½∫w·u dx") and tiene(c[3], "∫N² dx"), texto(c[5]))
end

do -- libro: cercha de dos barras
  local m = modelo({ { 0, 0, PIN }, { 8, 0, PIN }, { 4, 3, nil, { fy = -60 } } }, { { 1, 3, C }, { 2, 3, C } })
  local U, res, c = completo("cercha simple", m)
  cerca("ΣN²L/2EA", U, 2 * 2500 * 5 / (2 * EA), 1e-4)
  cierto("tabla de cercha", tabla(c[3], "Barra") ~= nil and #tabla(c[3], "Barra").cab == 5)
  local n = capitulos("cercha N", m, res, UN)
  cierto("cercha en N", tabla(n[3], "Barra").cab[2] == "N [N]" and tiene(n[6], "N·m"))
end

do -- cercha hiperestatica con temperatura y carga axial repartida
  local nodos = { { 0, 0, PIN }, { 4, 0, PIN }, { 4, 3, nil, { fx = 25, fy = -10 } }, { 0, 3, nil, { fy = -15 } } }
  local m = modelo(nodos, { { 1, 2, C }, { 2, 3, { tipo = "cercha", cargas = { w(-2, 0, 3) } } }, { 3, 4, C },
    { 4, 1, C }, { 1, 3, { tipo = "cercha", cargas = { { t = "T", du = 30 } } } }, { 2, 4, C } })
  local _, _, c = completo("cercha hiperestatica", m)
  cierto("aviso de temperatura", tiene(c[2], "Clapeyron no vale") and tiene(c[5], "B5 (Δu)"))
end

do -- portico hiperestatico
  local m = modelo({ { 0, 0, EMP }, { 0, 4, nil, { fx = 15, mz = 6 } }, { 6, 4 }, { 6, 0, EMP } },
    { { 1, 2 }, { 2, 3, { cargas = { w(-12, 0, 6) } } }, { 3, 4 } })
  local _, _, c = completo("portico g3", m)
  cierto("M·θ en nodo", tiene(c[5], "N2 M·θ") and tiene(c[5], "N2 Fx·u"))
end

do -- resortes (traslacion y giro)
  local m = modelo({ { 0, 0, EMP }, { 4, 0, { ky = 3000 } }, { 8, 0, { uy = true, kr = 900 } } },
    { { 1, 2, { cargas = { w(-9, 0, 4) } } }, { 2, 3, { cargas = { { t = "P", a = 1, p = -12 } } } } })
  local _, _, c = completo("resortes", m)
  cierto("resortes en resumen", tiene(c[4], "Resorte v del nodo 2") and tiene(c[4], "Resorte θ del nodo 3"))
  local s = modelo({ { 0, 0, { ux = true, uy = true, kr = 500 } }, { 3, 0, nil, { fy = -4 } } }, { { 1, 2 } })
  local U = completo("resorte de giro isostatico", s)
  cerca("P²L³/6EI + (PL)²/2k", U, 16 * 27 / (6 * EI) + 144 / (2 * 500), 1e-4)
end

do -- asentamientos, isostatica e hiperestatica
  local m = modelo({ { 0, 0, { ux = true, uy = true, rz = true, dy = -0.004, drz = 0.001 } },
      { 4, 0, { uy = true, dy = -0.01 } }, { 9, 0, { uy = true, dy = -0.002 } } },
    { { 1, 2, { cargas = { w(-5, 0, 4) } } }, { 2, 3 } })
  local _, _, c = completo("asentamientos", m)
  cierto("aviso de asentamientos", tiene(c[2], "Clapeyron no vale") and tiene(c[5], "½·R·Δapoyo"))
  local solo = modelo({ { 0, 0, EMP }, { 4, 0, { uy = true, dy = -0.01 } } }, { { 1, 2 } })
  local U = completo("solo asentamiento", solo)
  cerca("3EI·D²/2L³", U, 3 * EI * 1e-4 / (2 * 64), 1e-4)
  local iso = modelo({ { 0, 0, PIN }, { 4, 0 }, { 8, 0, { uy = true, dy = -0.02 } } }, { { 1, 2 }, { 2, 3 } })
  local U0, _, c0 = completo("asentamiento isostatico", iso)
  cierto("sin energia", U0 == 0 and tiene(c0[6], "no almacena"), U0)
end

do -- temperatura du y dg
  local m = modelo({ { 0, 0, EMP }, { 0, 4 }, { 6, 4, PIN } },
    { { 1, 2, { cargas = { { t = "T", du = 20, dg = -10, h = 0.3 } } } }, { 2, 3, { cargas = { { t = "T", du = -25 } } } } })
  completo("termica portico", m)
  local vol = modelo({ { 0, 0, EMP }, { 5, 0 } }, { { 1, 2, { cargas = { { t = "T", du = 30, dg = 12, h = 0.4 } } } } })
  local U, _, c = completo("termica voladizo", vol)
  cierto("dilatacion libre", U == 0 and tiene(c[6], "no almacena"), U)
  local bi = modelo({ { 0, 0, EMP }, { 5, 0, EMP } }, { { 1, 2, { cargas = { { t = "T", du = 30, dg = 12, h = 0.4 } } } } })
  local Ub = completo("termica biempotrada", bi)
  local eps, kap = 1.2e-5 * 30, 1.2e-5 * 12 / 0.4
  cerca("EA·ε²L/2 + EI·κ²L/2", Ub, (EA * eps ^ 2 + EI * kap ^ 2) * 5 / 2, 1e-4)
end

do -- rotulas, inclinadas y cargas parciales
  local cargas = {
    { t = "P", a = 1, p = -10, dir = "GY" }, { t = "P", a = 2, p = 4, dir = "GX" },
    { t = "P", a = 3, p = -5, dir = "L" }, { t = "P", a = 4, p = 6, dir = "LX" },
    { t = "M", a = 2.5, m = 8 }, w(-4, 1, 4, -9), w(2, 0.5, 4.5, 0, "GX"), w(-3, 0, 5, 3, "L"),
    w(5, 1, 3, 2, "LX"),
  }
  local m = modelo({ { 0, 0, EMP }, { 3, 4, nil, { fx = 5, fy = -2, mz = 1 } }, { 8, 4, PIN } },
    { { 1, 2, { cargas = cargas } }, { 2, 3, { cargas = { w(-6, 1, 3, -2) } } } })
  completo("inclinada", m)
  m.barras[1].rot_j = true
  m.nodos[2].carga = { fx = 5, fy = -2 }
  m.nodos[3].apoyo = EMP
  completo("con rotula", m)
  completo("momentos en extremos", modelo({ { 0, 0, PIN }, { 5, 0, ROD } },
    { { 1, 2, { cargas = { { t = "M", a = 0, m = 7 }, { t = "M", a = 5, m = -3 }, { t = "P", a = 5, p = -4 } } } } }))
  completo("rotula central", modelo({ { 0, 0, EMP }, { 4, 0 }, { 8, 0, EMP } },
    { { 1, 2, { rot_j = true, cargas = { w(-8, 0, 4) } } }, { 2, 3, { cargas = { { t = "P", a = 1, p = -20 } } } } }))
  completo("gerber", modelo({ { 0, 0, EMP }, { 4, 0 }, { 8, 0, ROD } },
    { { 1, 2, { rot_j = true, cargas = { w(-8, 0, 4) } } }, { 2, 3, { cargas = { w(-8, 0, 4) } } } }))
  completo("biarticulada", modelo({ { 0, 0, EMP }, { 4, 0, nil, { fy = -10 } }, { 4, 3, PIN } },
    { { 1, 2 }, { 2, 3, { rot_i = true, rot_j = true, cargas = { w(-4, 0, 3), { t = "T", dg = 9, h = 0.3 } } } } }))
  local fijo = modelo({ { 0, 0, EMP }, { 4, 0, EMP } }, { { 1, 2, { cargas = { w(-5, 0, 4) } } } })
  local U = completo("todo empotrado", fijo)
  cerca("w²L⁵/1440EI", U, 25 * 4 ^ 5 / (1440 * EI), 1e-4)
  completo("sin cargas", modelo({ { 0, 0, EMP }, { 4, 0 } }, { { 1, 2 } }))
end

do -- mas de 8 barras: tabla y detalle solo de la de mayor energia
  local nodos, barras = { { 0, 0, EMP } }, {}
  for i = 1, 10 do
    nodos[i + 1] = { i, 0 }
    barras[i] = { i, i + 1 }
  end
  nodos[11][4] = { fy = -5 }
  local m = modelo(nodos, barras)
  local U, res, c = completo("diez barras", m)
  cerca("P²L³/6EI de diez", U, 25 * 1000 / (6 * EI), 1e-4)
  cierto("tabla y un detalle", tabla(c[3], "Barra").cab[2] == "∫M² dx" and tiene(c[3], "Barra 1 (1-2)")
    and not tiene(c[3], "Barra 2 (2-3)"))
end

---------------------------------------------------------------------- pereza, aplica
print("== pereza")
do
  local m = modelo({ { 0, 0, EMP }, { 4, 0, nil, { fy = -10 } } }, { { 1, 2 } })
  local res = S.resolver(m)
  local v0, llamadas = Pt.reales, 0
  Pt.reales = function(...) llamadas = llamadas + 1; return v0(...) end
  local doc = R.generar(m, res, U1)
  cierto("perezoso", llamadas == 0)
  for _, cp in ipairs(doc.caps) do cp.bloques() end
  cierto("una vez", llamadas == 1, llamadas)
  Pt.reales = v0
  local r2 = S.resolver(m)
  r2.barras[1].tramos = nil
  cierto("sin tramos: ok", hay(capitulos("sin tramos", m, r2, U1)[6], "ok") ~= nil)
  local ok, msg = R.aplica(m, nil)
  cierto("aplica sin res", ok == false and type(msg) == "string")
  cierto("sin opciones", R.opciones == nil)
end

cierto("muchos modelos", revisados > 100, revisados)
print("modelos revisados: " .. revisados .. ", sin energia: " .. ceros)
print(string.format("== test_energia: %d comprobaciones, %d fallos", total, fallos))
if fallos > 0 then os.exit(1) end
