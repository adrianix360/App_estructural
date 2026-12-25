-- tests/test_takabeya.lua: memoria de Takabeya (src/metodos/takabeya.lua, contrato §8 y §10).
-- Desde la raiz:  LUA_PATH="./?.lua;./tests/?.lua;./src/?.lua" lua5.1 tests/test_takabeya.lua
local S = require("core.solver")
local N = require("metodos.nudos")
local PD = require("metodos.pendiente")
local R = require("metodos.takabeya")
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

-- Evalua una expresion mostrada; devuelve el valor y la suma de magnitudes de sus numeros.
local function evaluar(s, amb)
  local mag = 0
  local e = s:gsub("·", "*"):gsub("−", "-")
  e = e:gsub("ψ'(%d+)", function(d) return "(" .. tostring(amb["ψ'" .. d]) .. ")" end)
  e = e:gsub("φ(%d+)", function(d) return "(" .. tostring(amb["φ" .. d] or 0) .. ")" end)
  e = e:gsub("Δ(%d+)", function(d) return "(" .. tostring(amb["Δ" .. d]) .. ")" end)
  for t in e:gmatch("%d+%.?%d*") do mag = mag + tonumber(t) end
  local f = loadstring("return " .. e)
  if not f then return 0 / 0, mag end
  return f(), mag
end

local function PK0(P)
  local m
  for _, el in ipairs(P.el) do
    if not (el.ri and el.rj) then m = math.min(m or 1e300, el.EI / el.L) end
  end
  return m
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
    "Giros y desplazamientos", "Comprobación" }) do cierto(nombre .. ": capitulo " .. t, caps[t] ~= nil) end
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

  -- k de cada barra, C y K0 mostrados
  local k, C, K0 = {}, {}, nil
  local suma = {}
  for _, b in ipairs(caps.Factores) do
    if b.t == "tab" and b.cab[4] == "k" then
      for _, f in ipairs(b.filas) do
        k[f[2]] = tonumber(f[4])
        if f[4] == "1" then K0 = K0 or tonumber(f[3]) / u.F end
      end
    elseif b.t == "tab" and b.cab[4] == "γ" then
      for _, f in ipairs(b.filas) do suma[f[1]] = (suma[f[1]] or 0) + tonumber(f[4]) end
    elseif b.t == "tab" and b.cab[2] == "C" then
      for _, f in ipairs(b.filas) do C[f[1]] = tonumber(f[2]) end
    end
  end
  cierto(nombre .. ": hay K0", K0 ~= nil)

  -- Σγ = 1/2 en nudos sin barras articuladas ni resortes; si no, Σ(coef·γ) + kr = 1
  for j, nd in ipairs(P.nudos) do
    local i = tostring(P.R.nodo[nd.i])
    local normal = nd.kr == 0
    for _, x in ipairs(nd.barras) do normal = normal and P.el[x.e].c ~= 0 end
    if normal then
      cerca(nombre .. ": Σγ nudo " .. i, suma[i], 0.5, 2e-4)
    else
      local rho = nd.suma / (2 * PK0(P))
      local esperado = 0
      for _, x in ipairs(nd.barras) do
        if x.a > 0 then esperado = esperado + P.el[x.e].EI / P.el[x.e].L / PK0(P) / rho end
      end
      cerca(nombre .. ": Σγ (art.) nudo " .. i, suma[i] or 0, esperado, 2e-4)
    end
  end

  -- la ultima fila de la iteracion, con las ψ' de cada barra, reproduce los momentos mostrados
  local it, ult = iteracion(caps["Iteración"])
  local fila = it[tostring(ult)] or {}
  local amb = {}
  for col, v in pairs(fila) do amb[col] = tonumber(v) end
  local razon, despeje = {}, {}
  for _, b in ipairs(caps.Factores) do
    local bar, ex = (b.s or ""):match("^ψ'([%d%-]+) = (.+)$")
    if b.t == "ec" and bar and ex:find("ψ'") then razon[bar] = ex end
    local y, ex2 = (b.s or ""):match("^(ψ'%d+) = (.+)$")
    if not y then y, ex2 = (b.s or ""):match("^(Δ%d+) = (.+)$") end
    if b.t == "ec" and y and not ex2:find("=") and not ex2:find("·Δ") and not ex2:find("ψ'") then despeje[y] = ex2 end
  end
  for y, ex in pairs(despeje) do
    local v, mag = evaluar(ex, amb)
    cerca(nombre .. ": ecuacion " .. y .. " = " .. ex, v, amb[y], 3e-4 * mag + 5 * tol * ref + 1e-9)
  end
  local nd_eq = 0
  for _ in pairs(despeje) do nd_eq = nd_eq + 1 end
  cierto(nombre .. ": una ecuacion despejada por Δ", nd_eq == P.m, nd_eq .. "/" .. P.m)

  for e2, e in ipairs(P.info.mapa) do
    local el = P.el[e2]
    local nom = { PD.base.nom_m(P.R, el.ni, el.nj):sub(2), PD.base.nom_m(P.R, el.nj, el.ni):sub(2) }
    local psi = 0
    if razon[nom[1]] then psi = evaluar(razon[nom[1]], amb) end
    for x = 1, 2 do
      local rot = (x == 1 and el.ri) or (x == 2 and el.rj)
      if not rot and not (el.simple and el.simple[x]) then
        local ni, nj = P.R.nodo[x == 1 and el.ni or el.nj], P.R.nodo[x == 1 and el.nj or el.ni]
        local fi, fj = amb["φ" .. ni] or 0, amb["φ" .. nj] or 0
        -- coeficientes reales de la barra
        local kk = k[nom[1]]
        local al, be = el.a[x] / (2 * K0 * kk), el.c / (2 * K0 * kk)
        local de = (el.a[x] + el.c) * el.L / (6 * el.EI)
        cierto(nombre .. ": coeficientes " .. nom[x], (abs(al - 2) < 1e-3 and abs(be - 1) < 1e-3
          and abs(de - 1) < 1e-6) or (abs(al - 1.5) < 1e-3 and be == 0 and abs(de - 0.5) < 1e-6)
          or (al == 0 and be == 0 and de == 0), al .. " " .. be .. " " .. de)
        local v = C[nom[x]] + kk * (al * fi + be * fj + de * psi)
        local mag = abs(C[nom[x]]) + kk * (2 * abs(fi) + abs(fj) + abs(psi))
        cerca(nombre .. ": ultimo ciclo M" .. nom[x], v, tonumber(tm.filas[e][x + 2]), 3e-4 * mag + tol * ref)
      end
    end
  end

  -- las sustituciones de momentos y de φ suman lo que dicen
  local nsub = 0
  for _, cap in ipairs({ "Momentos", "Iteración" }) do
    for _, b in ipairs(caps[cap]) do
      local izq, fin = (b.s or ""):match("^[Mφ][%d%-]+ = (.-) = ([^=]+)$")
      if b.t == "ec" and izq and izq:find("%(") then
        local v, mag = evaluar(izq, {})
        nsub = nsub + 1
        cerca(nombre .. ": suma " .. b.s, v, tonumber(fin), 4e-4 * mag + 1e-9)
      end
    end
  end

  -- θ y Δ mostrados contra los exactos (con la misma hipotesis)
  local X = P.C
  local thref, dref = 1e-12, 1e-12
  for j = 1, X.K.n do
    if j <= X.K.nth then thref = max(thref, abs(X.q[j])) else dref = max(dref, abs(X.q[j])) end
  end
  thref = max(thref, dref / 4, 1e-6)
  local nth, nD = 0, 0
  for _, b in ipairs(caps["Giros y desplazamientos"]) do
    local s = b.s or ""
    local i = s:match("^θ(%d+) = ")
    if b.t == "ec" and i and s:find("rad") then
      i = tonumber(i)
      local v = tonumber(s:match("= ([^=]-) rad"))
      local e = X.K.idth[i] and X.q[X.K.idth[i]] or X.sis.presc[3 * i]
      nth = nth + 1
      cerca(nombre .. ": θ" .. i, v, e, (10 * tol + 1e-4) * thref)
    end
    local c, i2, v = s:match("^Δ%d+ %(([uv])(%d+)%) = .-([^ =]+) m = ")
    if b.t == "ec" and c then
      local g = 3 * (tonumber(i2) - 1) + (c == "u" and 1 or 2)
      nD = nD + 1
      cerca(nombre .. ": Δ " .. c .. i2, tonumber(v), PD.base.valor(X.tras(g), X.q), (10 * tol + 1e-4) * dref)
    end
  end
  cierto(nombre .. ": todos los Δ", nD == P.m, nD .. "/" .. P.m)
  local esperados = 0
  for i = 1, P.R.sis.nn do
    if P.R.K.idth[i] or P.R.sis.tg[3 * i] == 2 then esperados = esperados + 1 end
  end
  cierto(nombre .. ": todos los θ", nth == esperados, nth .. "/" .. esperados)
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
local function textos(Bl)
  local h = {}
  for _, b in ipairs(Bl) do h[b.s or ""] = true end
  return h
end
do
  -- A empotrado, B rodillo, C empotrado; w = 10 en AB (6 m), BC de 4 m sin carga. C = ±30.
  -- EI/L: AB = EI/6 (k = 1), BC = EI/4 (k = 1.5). ρ2 = 5, γ21 = 0.2, γ23 = 0.3, φ⁰2 = 30/5 = 6.
  -- MAB = 6 + 30 = 36, MBA = 12 − 30 = −18, MBC = 1.5·12 = 18, MCB = 9.
  local m = T.M({ T.N(0, 0, T.FIJO), T.N(6, 0, T.ROD), T.N(10, 0, T.FIJO) },
    { T.B(1, 2, { cargas = { T.W(6, -10) } }), T.B(2, 3) })
  local doc = R.generar(m, assert(S.resolver(m)), T.U1)
  local t = iteracion(capitulo(doc, "Iteración"))
  cierto("libro viga ciclo 1", t["φ⁰"]["φ2"] == "6" and t["1"]["φ2"] == "6")
  local f = tabla_mij(capitulo(doc, "Momentos y cortantes")).filas
  cierto("libro viga momentos", f[1][3] == "36" and f[1][4] == "-18" and f[2][3] == "18" and f[2][4] == "9")
  local h = textos(capitulo(doc, "Factores"))
  cierto("libro viga factores", h["ρ2 = 2·1 + 2·1.5 = 5"] and h["γ21 = 1/5 = 0.2"] and h["γ23 = 1.5/5 = 0.3"])
  cierto("libro viga sustitucion", textos(capitulo(doc, "Iteración"))["φ2 = 6 − 0.2·(0) − 0.3·(0) = 6"])
  cierto("libro viga M21", textos(capitulo(doc, "Momentos"))["M21 = 1·(2·6 + 0) + (-30) = -18"])
end
do
  -- portico empotrado, columnas 4 m (k = 1.5), viga 6 m (k = 1), EI = 20000, H = 20.
  -- Antisimetria: 6φ + 1.5ψ' = 0 y 1.5(3φ + 2ψ') = 40 → ψ' = 64/3, φ = −16/3.
  -- Base = 24, cabeza = 16, Δ = ψ'·4/(6·EI/6) = 0.0042667 m.
  local m = casos.portal_emp_lat
  local doc = R.generar(m, assert(S.resolver(m)), T.U1, { prec = { 3 } })
  local f = tabla_mij(capitulo(doc, "Momentos y cortantes")).filas
  cerca("libro portico base", abs(tonumber(f[1][3])), 24, 0.01)
  cerca("libro portico cabeza", abs(tonumber(f[1][4])), 16, 0.01)
  local t, ult = iteracion(capitulo(doc, "Iteración"))
  cerca("libro portico ψ'", tonumber(t[tostring(ult)]["ψ'1"]), 64 / 3, 2e-3)
  cerca("libro portico φ2", tonumber(t[tostring(ult)]["φ2"]), -16 / 3, 2e-3)
  -- ciclo 1: sin C, φ = 0; cortante: 1.5·2·2ψ'/4 = 20 → ψ' = 40/3
  cerca("libro portico ψ' ciclo 1", tonumber(t["1"]["ψ'1"]), 40 / 3, 2e-3)
  local hay = false
  for _, b in ipairs(capitulo(doc, "Iteración")) do hay = hay or b.s == "Ciclo 2, nudo 2" end
  cierto("libro portico sustituye ciclo 2", hay)
  local d
  for _, b in ipairs(capitulo(doc, "Giros y desplazamientos")) do
    d = d or (b.s or ""):match("^Δ1 .- = ([^= ]+) m = ")
  end
  cerca("libro portico Δ", tonumber(d), 0.0042667, 1e-6)
end
do
  local m = casos.continua2
  local o = R.opciones(m, nil, nil)
  cierto("opcion de precision", o[1].id == "prec" and o[1].sel[1] == 2)
  cierto("sin res no aplica", R.aplica(m, nil) == false)
end

print(string.format("== test_takabeya: %d comprobaciones, %d fallos; peor dif/(tol·ref) %.2f; max ciclos %d",
  total, fallos, peor, maxciclos))
os.exit(fallos == 0 and 0 or 1)
