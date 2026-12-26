-- tests/test_cross.lua: memoria de Hardy Cross (src/metodos/cross.lua, contrato §8 y §9).
-- Desde la raiz:  LUA_PATH="./?.lua;./tests/?.lua;./src/?.lua" lua5.1 tests/test_cross.lua
local S = require("core.solver")
local N = require("metodos.nudos")
local PD = require("metodos.pendiente")
local R = require("metodos.cross")
local LA = require("core.linalg")
local T = require("casos_nudos")
local abs, max = math.abs, math.max

local total, fallos, peor, maxciclos = 0, 0, 0, 0
local function cierto(nombre, cond, detalle)
  total = total + 1
  if not cond then
    fallos = fallos + 1
    if fallos <= 40 then print("  FALLA " .. nombre .. (detalle and (" (" .. tostring(detalle) .. ")") or "")) end
  end
end
local function cerca(nombre, v, e, tol)
  cierto(nombre, type(v) == "number" and abs(v - e) <= tol,
    "obtenido " .. tostring(v) .. " esperado " .. tostring(e) .. " tol " .. tostring(tol))
end

local casos = T.casos
casos.voladizos = T.M({ T.N(0, 0, T.FIJO), T.N(0, 4, nil, { fx = 9 }), T.N(5, 4), T.N(5, 0, T.FIJO),
    T.N(6.5, 5, nil, { fx = 2 }), T.N(7.5, 5, nil, { fy = -6, mz = 3 }), T.N(-2, 4, nil, { fy = -3 }) },
  { T.B(1, 2), T.B(7, 2, { cargas = { T.W(2, -3) } }), T.B(2, 3, { cargas = { T.W(5, -10) } }), T.B(4, 3),
    T.B(3, 5, { cargas = { T.W(math.sqrt(3.25), -4, "L"), { t = "T", du = 20 } } }),
    T.B(5, 6, { cargas = { T.W(1, -7) } }) })
casos.voladizos_viga = T.M({ T.N(-2, 0, nil, { fy = -8 }), T.N(0, 0, T.ART), T.N(6, 0, T.ROD), T.N(11, 0, T.ROD),
    T.N(12.5, 0, nil, { mz = 4 }) },
  { T.B(1, 2), T.B(2, 3, { cargas = { T.W(6, -10) } }), T.B(3, 4, { cargas = { T.P(2, -20) } }),
    T.B(4, 5, { cargas = { T.W(1.5, -6) } }) })

local orden = {}
for k in pairs(casos) do orden[#orden + 1] = k end
table.sort(orden)

local function texto_ok(nombre, s)
  cierto(nombre .. ": texto valido", type(s) == "string" and s ~= "" and not s:find("%?"), s)
end

local function esquema(nombre, Bl)
  cierto(nombre .. ": hay bloques", type(Bl) == "table" and #Bl > 0)
  for _, b in ipairs(Bl) do
    if b.t == "h" or b.t == "p" or b.t == "ec" or b.t == "ok" or b.t == "mal" then
      texto_ok(nombre, b.s)
      local l = " " .. tostring(b.s):lower() .. " "
      cierto(nombre .. ": texto limpio", not (l:find("[^%a]nan[^%a]") or l:find("[^%a]inf[^%a]")
        or l:find("%-0[^%.%d]") or l:find("−0[^%.%d]") or l:find("e%-1%d")), b.s)
    elseif b.t == "tab" then
      cierto(nombre .. ": columnas", #b.cab >= 2 and #b.cab <= 6, #b.cab)
      for _, f in ipairs(b.filas) do
        cierto(nombre .. ": largo de fila", #f == #b.cab)
        for _, c in ipairs(f) do
          cierto(nombre .. ": celda", type(c) == "string" and c ~= "" and c ~= "-0" and not c:find("nan")
            and not c:find("inf") and not c:find("e%-1%d"), c)
        end
      end
    else
      cierto(nombre .. ": tipo de bloque", false, b.t)
    end
  end
end

local function decimales(s) local d = s:match("%.(%d+)"); return d and #d or 0 end

-- Cada tabla con fila final 'etq' suma, columna a columna, sus filas (sin la de FD).
local function sumas(nombre, Bl, etq)
  local n = 0
  for _, b in ipairs(Bl) do
    if b.t == "tab" and b.filas[#b.filas][1] == etq then
      n = n + 1
      local dec = 0
      for _, f in ipairs(b.filas) do
        if f[1] ~= "FD" then for j = 2, #f do dec = max(dec, decimales(f[j])) end end
      end
      for j = 2, #b.cab do
        local s, k = 0, 0
        for r = 1, #b.filas - 1 do
          local f = b.filas[r]
          if f[1] ~= "FD" then s, k = s + tonumber(f[j]), k + 1 end
        end
        cerca(nombre .. ": suma " .. b.cab[j], tonumber(b.filas[#b.filas][j]), s, (k + 1) * 0.5 * 10 ^ -dec + 1e-9)
      end
    end
  end
  return n
end

local function capitulo(doc, titulo)
  for _, c in ipairs(doc.caps) do if c.titulo == titulo then return c.bloques() end end
end

local function tabla_mij(Bl)
  for _, b in ipairs(Bl) do if b.t == "tab" and b.cab[3] == "Mij" then return b end end
end

local function revisar(nombre, m, u, prec)
  local res = assert(S.resolver(m))
  local ok, motivo = R.aplica(m, res)
  if not ok then
    cierto(nombre .. ": solo no aplica si nada gira", motivo:find("Ningún nudo", 1, true), motivo)
    return
  end
  local op = prec and { prec = { prec } } or nil
  local tol = N.PRECISION[N.precision(op)]
  local doc = R.generar(m, res, u, op)
  nombre = nombre .. " " .. u.uF .. " p" .. N.precision(op)
  local P = N.preparar(m, u)
  local caps = {}
  local titulos = {}
  for _, c in ipairs(doc.caps) do
    cierto(nombre .. ": titulo unico", not titulos[c.titulo], c.titulo)
    titulos[c.titulo] = true
    local okc, Bl = pcall(c.bloques)
    if not okc then return cierto(nombre .. ": " .. c.titulo, false, Bl) end
    caps[c.titulo] = Bl
    esquema(nombre .. "/" .. c.titulo, Bl)
    for _, b in ipairs(Bl) do cierto(nombre .. "/" .. c.titulo .. ": sin mal", b.t ~= "mal", b.s) end
    for _, b in ipairs(Bl) do
      local n = (b.s or ""):match("Se termina al distribuir, en (%d+)")
      if n then maxciclos = max(maxciclos, tonumber(n)) end
    end
  end
  cierto(nombre .. ": capitulo de voladizos", (caps.Voladizos ~= nil) == (#P.info.quitadas > 0))
  cierto(nombre .. ": sistema solo con Δ", (doc.sistema ~= nil) == (P.m > 0))

  -- momentos finales = pendiente-deflexion
  local exacto = PD.generar(m, res, u)
  local te
  for _, c in ipairs(exacto.caps) do if c.titulo == "Momentos y cortantes" then te = tabla_mij(c.bloques()) end end
  local tm = tabla_mij(caps["Momentos y cortantes"])
  local ref = N.escala(P) * u.F
  for _, f in ipairs(te.filas) do ref = max(ref, abs(tonumber(f[3])), abs(tonumber(f[4]))) end
  for e, f in ipairs(te.filas) do
    for c = 3, 4 do
      local d = abs(tonumber(tm.filas[e][c]) - tonumber(f[c]))
      peor = max(peor, d / ref / tol)
      cerca(nombre .. ": M barra " .. e, tonumber(tm.filas[e][c]), tonumber(f[c]), (5 * tol + 1e-4) * ref)
    end
  end

  -- factores: ΣFD = 1 por nudo (con el resorte)
  local suma = {}
  for _, b in ipairs(caps["Factores de distribución"]) do
    if b.t == "tab" then
      for _, f in ipairs(b.filas) do suma[f[1]] = (suma[f[1]] or 0) + tonumber(f[4]) end
    end
  end
  local nn = 0
  for i, s in pairs(suma) do nn = nn + 1; cerca(nombre .. ": ΣFD nudo " .. i, s, 1, 2e-4) end
  cierto(nombre .. ": un grupo de FD por nudo", nn == #P.nudos, nn .. "/" .. #P.nudos)

  -- tablas de distribucion y superposicion
  for titulo, Bl in pairs(caps) do
    if titulo:find("^Distribución") or titulo:find("^Desplazamiento") then
      local n = sumas(nombre .. "/" .. titulo, Bl, "Suma")
      if #P.nudos > 0 then cierto(nombre .. "/" .. titulo .. ": hay tabla", n > 0) end
    end
  end

  if P.m == 0 then return doc, caps end
  local Bl = caps["Corrección por desplazamiento"]
  cierto(nombre .. ": superposicion", sumas(nombre .. "/superposicion", Bl, "M") > 0 or #P.nudos == 0)
  -- ecuaciones de cortante mostradas, resueltas con los x mostrados
  local x, D, ecs = {}, {}, {}
  for _, b in ipairs(Bl) do
    local k, v = (b.s or ""):match("^x(%d+) = (.-)$")
    if k then x[tonumber(k)] = tonumber(v) end
    local kd, dm = (b.s or ""):match("^Δ(%d+) = x.- = ([^ ]+) m = ")
    if kd then D[tonumber(kd)] = tonumber(dm:match("([^= ]+)$")) end
    if (b.s or ""):match(" = 0$") and b.s:find("·x1") then ecs[#ecs + 1] = b.s end
  end
  cierto(nombre .. ": x y Δ por cada desplazamiento", #x == P.m and #D == P.m, #x .. "/" .. #D .. "/" .. P.m)
  cierto(nombre .. ": una ecuacion por Δ", #ecs == P.m, #ecs)
  for d, s in ipairs(ecs) do
    local izq = s:match("^(.*) = 0$"):gsub(" − ", " + -")
    local v, mag, primero = 0, 1e-9, true
    for t in (izq .. " + "):gmatch("(.-) %+ ") do
      local c, k = t:match("^(.-)·x(%d+)$")
      local w = k and tonumber(c) * x[tonumber(k)] or tonumber(t)
      v, mag, primero = v + w, mag + abs(w), false
    end
    cerca(nombre .. ": cortante mostrada " .. d, v, 0, 2e-4 * mag + 1e-6 * u.F)
  end
  -- y con los momentos finales y Δ mostrados
  local M = {}
  for e2, e in ipairs(P.info.mapa) do
    M[e2] = { tonumber(tm.filas[e][3]) / u.F, tonumber(tm.filas[e][4]) / u.F }
  end
  for d = 1, P.m do
    local psi = 0
    for _, el in ipairs(P.el) do psi = max(psi, abs(el.psi[d])) end
    local r = N.cortante(P, d, M, D, true)
    cerca(nombre .. ": equilibrio de cortante Δ" .. d, r, 0, (20 * tol + 5e-4) * ref / u.F * max(psi, 1e-3))
  end
  local sol = doc.sistema()
  local A, b = {}, {}
  for i = 1, P.m do
    b[i], A[i] = sol.b[i], {}
    for j = 1, P.m do A[i][j] = sol.A[i][j] end
  end
  local y = LA.solve(A, b, P.m, false)
  for i = 1, P.m do
    cerca(nombre .. ": sistema x" .. i, y[i], sol.x[i], 1e-8 * max(1, abs(sol.x[i])))
    cerca(nombre .. ": x mostrada " .. i, x[i], sol.x[i], 1e-4 * max(1e-3, abs(sol.x[i])))
  end
  return doc, caps
end

local n = 0
for _, nombre in ipairs(orden) do
  for _, u in ipairs({ T.U1, T.UN }) do
    revisar(nombre, casos[nombre], u)
    revisar(nombre, casos[nombre], u, 3)
  end
  n = n + 1
end
cierto("cantidad de casos", n >= 26, n)

---------------------------------------------------------------------- casos de libro (a mano)
local function filas(Bl)
  local t = {}
  for _, b in ipairs(Bl) do
    if b.t == "tab" then
      for _, f in ipairs(b.filas) do
        t[f[1]] = t[f[1]] or {}
        for j = 2, #f do t[f[1]][b.cab[j]] = f[j] end
      end
    end
  end
  return t
end
do
  -- A empotrado, B rodillo, C empotrado; w = 10 en AB (6 m), BC de 4 m sin carga.
  -- FEM = ±30, FD_BA = 0.4, FD_BC = 0.6; una sola distribucion: MAB = 36, MBA = -18, MBC = 18, MCB = 9.
  local m = T.M({ T.N(0, 0, T.FIJO), T.N(6, 0, T.ROD), T.N(10, 0, T.FIJO) },
    { T.B(1, 2, { cargas = { T.W(6, -10) } }), T.B(2, 3) })
  local doc = R.generar(m, assert(S.resolver(m)), T.U1)
  local t = filas(capitulo(doc, "Distribución"))
  local function fila(etq, v)
    for j, nom in ipairs({ "M12", "M21", "M23", "M32" }) do
      cierto("libro viga " .. etq .. " " .. nom, t[etq] and t[etq][nom] == v[j], t[etq] and t[etq][nom])
    end
  end
  fila("FD", { "0", "0.4", "0.6", "0" })
  fila("FEM", { "30", "-30", "0", "0" })
  fila("D1", { "0", "12", "18", "0" })
  fila("T1", { "6", "0", "0", "9" })
  fila("Suma", { "36", "-18", "18", "9" })
  local hay = false
  for _, b in ipairs(capitulo(doc, "Factores de distribución")) do
    if b.s == "K21 = 4EI/L = 4·20000/6 = 13333" then hay = true end
  end
  cierto("sustitucion de K", hay)
end
do
  -- portico empotrado, columnas 4 m, viga 6 m, EI igual, H = 20: k = 2/3,
  -- base = (Ph/2)(3k+1)/(6k+1) = 24, cabeza = (Ph/2)(3k)/(6k+1) = 16.
  local m = casos.portal_emp_lat
  local doc = R.generar(m, assert(S.resolver(m)), T.U1, { prec = { 3 } })
  local f = tabla_mij(capitulo(doc, "Momentos y cortantes")).filas
  cerca("libro portico base", abs(tonumber(f[1][3])), 24, 0.01)
  cerca("libro portico cabeza", abs(tonumber(f[1][4])), 16, 0.01)
  cerca("libro portico base 2", abs(tonumber(f[3][3])), 24, 0.01)
end
do
  local m = casos.continua2
  local o = R.opciones(m, nil, nil)
  cierto("opcion de precision", o[1].id == "prec" and o[1].sel[1] == 2)
  cierto("sin res no aplica", R.aplica(m, nil) == false)
end

print(string.format("== test_cross: %d comprobaciones, %d fallos; peor dif/(tol·ref) %.2f; max ciclos %d",
  total, fallos, peor, maxciclos))
os.exit(fallos == 0 and 0 or 1)
