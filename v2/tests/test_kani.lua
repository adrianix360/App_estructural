-- tests/test_kani.lua: memoria de Kani (src/metodos/kani.lua, contrato §8 y §10).
-- Desde la raiz:  LUA_PATH="./?.lua;./tests/?.lua;./src/?.lua" lua5.1 tests/test_kani.lua
local S = require("core.solver")
local N = require("metodos.nudos")
local PD = require("metodos.pendiente")
local R = require("metodos.kani")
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
local function capitulo(doc, titulo)
  for _, c in ipairs(doc.caps) do if c.titulo == titulo then return c.bloques() end end
end

local function tabla_mij(Bl)
  for _, b in ipairs(Bl) do if b.t == "tab" and b.cab[3] == "Mij" then return b end end
end

-- Valores por columna de las tablas de iteracion, por etiqueta de fila; y ultimo ciclo mostrado.
local function iteracion(Bl)
  local t, ult = {}, 0
  for _, b in ipairs(Bl) do
    if b.t == "tab" then
      for _, f in ipairs(b.filas) do
        t[f[1]] = t[f[1]] or {}
        for j = 2, #f do t[f[1]][b.cab[j]] = f[j] end
        ult = max(ult, tonumber(f[1]) or 0)
      end
    end
  end
  return t, ult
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
  local caps, titulos = {}, {}
  for _, c in ipairs(doc.caps) do
    cierto(nombre .. ": titulo unico", not titulos[c.titulo], c.titulo)
    titulos[c.titulo] = true
    local okc, Bl = pcall(c.bloques)
    if not okc then return cierto(nombre .. ": " .. c.titulo, false, Bl) end
    caps[c.titulo] = Bl
    esquema(nombre .. "/" .. c.titulo, Bl)
    for _, b in ipairs(Bl) do
      cierto(nombre .. "/" .. c.titulo .. ": sin mal", b.t ~= "mal", b.s)
      for _, s in ipairs({ b.s or "", table.concat(b.cab or {}, " ") }) do
        cierto(nombre .. ": sin combinados", not s:find("\204[\128-\191]") and not s:find("\205[\128-\175]"), s)
      end
    end
  end
  for _, t in ipairs({ "Datos", "Empotramiento", "Factores", "Iteración", "Momentos", "Momentos y cortantes",
    "Comprobación" }) do cierto(nombre .. ": capitulo " .. t, caps[t] ~= nil) end
  cierto(nombre .. ": capitulo de voladizos", (caps.Voladizos ~= nil) == (#P.info.quitadas > 0))
  cierto(nombre .. ": sin sistema", doc.sistema == nil)
  for _, b in ipairs(caps["Iteración"]) do
    local n = (b.s or ""):match("Converge en (%d+)")
    if n then maxciclos = max(maxciclos, tonumber(n)) end
  end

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

  -- Σμ = −1/2 sin resorte de giro (−1/2 < Σμ < 0 con el)
  local suma = {}
  for _, b in ipairs(caps.Factores) do
    if b.t == "tab" and b.cab[4] == "μ" then
      for _, f in ipairs(b.filas) do suma[f[1]] = (suma[f[1]] or 0) + tonumber(f[4]) end
    end
  end
  local nn = 0
  for _, nd in ipairs(P.nudos) do
    local i = tostring(P.R.nodo[nd.i])
    local esperado = -0.5 * (nd.suma - nd.kr) / nd.suma
    if suma[i] then nn = nn + 1 end
    cerca(nombre .. ": Σμ nudo " .. i, suma[i], nd.kr > 0 and esperado or -0.5, 2e-4)
  end
  cierto(nombre .. ": un grupo de μ por nudo", nn == #P.nudos, nn .. "/" .. #P.nudos)

  -- la ultima fila de la iteracion reproduce los momentos mostrados
  local it, ult = iteracion(caps["Iteración"])
  local fila = it[tostring(ult)] or {}
  local C = {}
  for _, b in ipairs(caps.Factores) do
    if b.t == "tab" and b.cab[2] == "C" then for _, f in ipairs(b.filas) do C[f[1]] = tonumber(f[2]) end end
  end
  for e2, e in ipairs(P.info.mapa) do
    local el = P.el[e2]
    local nom = { PD.base.nom_m(P.R, el.ni, el.nj):sub(2), PD.base.nom_m(P.R, el.nj, el.ni):sub(2) }
    for x = 1, 2 do
      local rot = (x == 1 and el.ri) or (x == 2 and el.rj)
      if not rot and not (el.simple and el.simple[x]) then
        local t = el.c ~= 0 and 2 * el.c / el.a[3 - x] or 0
        local m1 = tonumber(fila["M'" .. nom[x]]) or 0
        local far = tonumber(fila["M'" .. nom[3 - x]]) or 0
        local m2 = fila["M''" .. nom[x]]
        if not m2 then
          -- columna comun de la barra: rotulada con el primer extremo
          local igual = x == 2
          for k = 1, P.m do igual = igual and abs(el.s[1][k] - el.s[2][k]) <= 1e-9 * abs(el.s[1][k]) end
          m2 = igual and fila["M''" .. nom[1]] or nil
        end
        local hay = false
        for k = 1, P.m do hay = hay or el.s[x][k] ~= 0 end
        cierto(nombre .. ": columna M'' " .. nom[x], (m2 ~= nil) == hay)
        local v = C[nom[x]] + 2 * m1 + t * far + (tonumber(m2) or 0)
        cerca(nombre .. ": ultimo ciclo M" .. nom[x], v, tonumber(tm.filas[e][x + 2]), (tol + 3e-4) * ref)
      end
    end
  end
  -- y las sustituciones del capitulo Momentos suman lo que dicen
  for _, b in ipairs(caps.Momentos) do
    local izq, fin = (b.s or ""):match("^M[%d%-]+ = (.- %+ 2·.-) = ([^=]+)$")
    if b.t == "ec" and izq then
      local v, mag = 0, 1e-9
      for t in (izq .. " + "):gmatch("(.-) %+ ") do
        local f = 1
        if t:find("^2·") then f, t = 2, t:sub(#"2·" + 1) end
        local w = f * tonumber((t:gsub("[()]", "")))
        v, mag = v + w, mag + abs(w)
      end
      cerca(nombre .. ": suma " .. b.s, v, tonumber(fin), 2e-4 * mag)
    end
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
do
  -- A empotrado, B rodillo, C empotrado; w = 10 en AB (6 m), BC de 4 m sin carga. C = ±30.
  -- Nudo B: K21 = 4EI/6, K23 = EI, μ21 = −0.2, μ23 = −0.3; R = −30: M'21 = 6, M'23 = 9.
  -- MAB = 30 + 6 = 36, MBA = −30 + 12 = −18, MBC = 18, MCB = 9.
  local m = T.M({ T.N(0, 0, T.FIJO), T.N(6, 0, T.ROD), T.N(10, 0, T.FIJO) },
    { T.B(1, 2, { cargas = { T.W(6, -10) } }), T.B(2, 3) })
  local doc = R.generar(m, assert(S.resolver(m)), T.U1)
  local t = iteracion(capitulo(doc, "Iteración"))
  cierto("libro viga mu", t["μ"]["M'21"] == "-0.2" and t["μ"]["M'23"] == "-0.3")
  cierto("libro viga ciclo 1", t["1"]["M'21"] == "6" and t["1"]["M'23"] == "9")
  local f = tabla_mij(capitulo(doc, "Momentos y cortantes")).filas
  cierto("libro viga momentos", f[1][3] == "36" and f[1][4] == "-18" and f[2][3] == "18" and f[2][4] == "9")
  local hay = {}
  for _, b in ipairs(capitulo(doc, "Iteración")) do hay[b.s or ""] = true end
  cierto("sustitucion del ciclo 1", hay["M'21 = μ·R = (-0.2)·(-30) = 6"])
end
do
  -- portico empotrado, columnas 4 m, viga 6 m, EI = 20000, H = 20: base = 24, cabeza = 16.
  -- Columnas: ψ = −Δ/4, s = 6EI/L² = 7500, kΔ = 2·(2·7500)/4 = 7500, ν = −7500/7500 = −1.
  -- Ciclo 1: M' = 0 (sin C); V = −20, M'' = 20.
  local m = casos.portal_emp_lat
  local doc = R.generar(m, assert(S.resolver(m)), T.U1, { prec = { 3 } })
  local f = tabla_mij(capitulo(doc, "Momentos y cortantes")).filas
  cerca("libro portico base", abs(tonumber(f[1][3])), 24, 0.01)
  cerca("libro portico cabeza", abs(tonumber(f[1][4])), 16, 0.01)
  cerca("libro portico base 2", abs(tonumber(f[3][3])), 24, 0.01)
  local t = iteracion(capitulo(doc, "Iteración"))
  cerca("libro portico nu", tonumber(t["ν"]["M''12"]), -1, 1e-4)
  cerca("libro portico M'' ciclo 1", tonumber(t["1"]["M''12"]), 20, 1e-3)
end
do
  local m = casos.continua2
  local o = R.opciones(m, nil, nil)
  cierto("opcion de precision", o[1].id == "prec" and o[1].sel[1] == 2)
  cierto("sin res no aplica", R.aplica(m, nil) == false)
end

print(string.format("== test_kani: %d comprobaciones, %d fallos; peor dif/(tol·ref) %.2f; max ciclos %d",
  total, fallos, peor, maxciclos))
os.exit(fallos == 0 and 0 or 1)
