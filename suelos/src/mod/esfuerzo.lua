-- mod/esfuerzo.lua - Perfil de esfuerzos geostaticos y levantamiento de fondo.
local U = require("core.unid")
local N = U.N
local L = {}

-- E = { {h, g, gs, pz}.. }; devuelve tramos { z1, z2, s1, s2, u1, u2, i } y los cortes
local function perfil(E, c, gw, zn, q, zq)
  local cap = c.hc or 0
  local z, cortes = 0, { [0] = true }
  for _, e in ipairs(E) do e.z1 = z; z = z + e.h; e.z2 = z; cortes[z] = true end
  local H = z
  for _, v in ipairs({ zn, zn - cap, zq or 0 }) do if v > 0 and v < H then cortes[v] = true end end
  local Z = {}
  for v in pairs(cortes) do Z[#Z + 1] = v end
  table.sort(Z)
  -- presion en un estrato: nivel comun, o su propio nivel piezometrico; con flujo, lineal en el estrato de encima
  local function hidro(y) if y >= zn then return gw * (y - zn) elseif y >= zn - cap and cap > 0 then return -gw * (zn - y) * (c.sc or 100) / 100 end return 0 end
  local function u(i, y)
    local e = E[i]
    if e.pz then return math.max(0, gw * (y - e.pz)) end
    local s = E[i + 1]
    if s and s.pz and c.tr == 2 and y >= math.max(zn, e.z1) then
      local a = math.max(zn, e.z1)
      local ua, ub = hidro(a), gw * (e.z2 - s.pz)
      return e.z2 > a and ua + (ub - ua) * (y - a) / (e.z2 - a) or ub
    end
    return hidro(y)
  end
  local function cero(p) return math.abs(p) < 1e-6 and 0 or p end      -- los cortes se leen a 1e-9 de la frontera
  local agua = zn < 0 and gw * -zn or 0
  local s, T = q + agua, {}
  for k = 1, #Z - 1 do
    local a, b = Z[k], Z[k + 1]
    local m, i = (a + b) / 2, 1
    while E[i].z2 < m do i = i + 1 end
    local sat = m >= zn - cap or E[i].pz ~= nil
    local g = sat and E[i].gs or E[i].g
    if not g then return nil, i, sat end
    if zq and m < zq then g = 0 end                                   -- suelo excavado
    local s2 = s + g * (b - a)
    T[#T + 1] = { z1 = a, z2 = b, s1 = s, s2 = s2, u1 = zq and m < zq and 0 or cero(u(i, a + 1e-9)), u2 = zq and m < zq and 0 or cero(u(i, b - 1e-9)), i = i, g = g, sat = sat }
    s = s2
  end
  return T, H
end
L.perfil = perfil
local function en(T, z) for _, t in ipairs(T) do if z >= t.z1 - 1e-9 and z <= t.z2 + 1e-9 then local r = (z - t.z1) / (t.z2 - t.z1); return t.s1 + (t.s2 - t.s1) * r, t.u1 + (t.u2 - t.u1) * r, t.i end end end

local fin = function(c) return c.fi == 2 end
L[1] = { id = "PE2", nom = "Perfil de esfuerzos", sub = "σ, u y σ' con agua, capilaridad y artesiano", sis = { "kn", "t", "ing" },
  ayuda = "Piez.: profundidad del nivel piezométrico de un estrato artesiano, medida desde la superficie; negativa si sube sobre el terreno. Déjela vacía en los demás.",
  campos = { { id = "zn", etq = "Prof. del nivel freático", dim = "lon", neg = true, def = 0 }, { id = "hc", etq = "Zona capilar", dim = "lon", min = 0, def = 0 }, { id = "sc", etq = "Saturación en zona capilar", dim = "pct", min = 0, max = 100, def = 100, si = function(c) return (c.hc or 0) > 0 end },
    { id = "q", etq = "Sobrecarga q", dim = "esf", min = 0, def = 0 }, { id = "z", etq = "Consultar a la profundidad", dim = "lon", min = 0, opc = true }, { id = "tr", etq = "Sobre artesiano", tipo = "opcion", ops = { "u hidrostática (con salto)", "u lineal (flujo)" } },
    { id = "fi", etq = "Condición final", tipo = "opcion", ops = { "No", "Sí" } }, { id = "zn2", etq = "Final: nivel freático", dim = "lon", neg = true, def = 0, si = fin }, { id = "q2", etq = "Final: sobrecarga", dim = "esf", min = 0, def = 0, si = fin }, { id = "ex", etq = "Final: excavación hasta", dim = "lon", min = 0, def = 0, si = fin } },
  tablas = { { id = "e", tit = "Estratos", pie = "Estratos de arriba hacia abajo. Piez.: solo en el artesiano", fila = "E", que = "estrato", cols = { { id = "h", etq = "Espesor", dim = "lon", pos = true }, { id = "g", etq = "γ", dim = "dens", pos = true, opc = true }, { id = "gs", etq = "γsat", dim = "dens", pos = true, opc = true }, { id = "pz", etq = "Piez.", dim = "lon", neg = true, opc = true } } } },
  ejemplos = { { nom = "Dos estratos con nivel freático", c = { zn = 2, q = 10 }, t = { e = { { 3, 17.2, 19.1 }, { 5, nil, 18.3 } } } }, { nom = "Zona capilar en arena fina", c = { zn = 3, hc = 1, z = 5 }, t = { e = { { 4, 16.5, 19.4 }, { 4, nil, 17.8 } } } },
    { nom = "Arcilla sobre arena artesiana", c = { zn = 0, tr = 2 }, t = { e = { { 6, nil, 18.4 }, { 3, nil, 20.1, -1.5 } } } }, { nom = "Baja el nivel freático y se rellena", c = { zn = 1, fi = 2, zn2 = 4, q2 = 25 }, t = { e = { { 5, 17, 19.2 }, { 4, 17, 18.6 } } } } },
  calc = function(c, R, u, t)
    local E, gw = t.e, u.gw
    local T, H, sat = perfil(E, c, gw, c.zn, c.q)
    if not T then return R:falta("E" .. E[H].i .. ": " .. (sat and "γsat (hay agua en ese estrato)" or "γ (parte del estrato está seca)")) end
    R:paso("Ecuaciones"); R:teo("El esfuerzo total es el peso de todo lo que hay encima. El agua carga una parte (u) y el suelo carga el resto (σ')."); R:form("σ = q + Σγ·h     u = γw·(z − zNF)     σ' = σ − u")
    if c.zn < 0 then R:sus("Agua sobre el terreno: σ(0) = " .. N(c.q) .. " + " .. N(gw) .. "·" .. N(-c.zn) .. " = " .. N(T[1].s1) .. " " .. u.esf) end
    local filas, S, UU, EF, est = {}, {}, {}, {}, {}
    local function fila(z, i, s, p) filas[#filas + 1] = { N(z, 4), "E" .. E[i].i, N(s), N(p), N(s - p), mal = s - p < -1e-6 } end
    for k, a in ipairs(T) do
      local ant = T[k - 1]
      if not ant or math.abs(ant.u2 - a.u1) > 1e-6 * (1 + math.abs(a.u1)) or ant.i ~= a.i and E[a.i].pz then fila(a.z1, a.i, a.s1, a.u1) end
      fila(a.z2, a.i, a.s2, a.u2)
      R:sus("z = " .. N(a.z2, 4) .. " (E" .. E[a.i].i .. "): σ = " .. N(a.s1) .. " + " .. N(a.g) .. "·" .. N(a.z2 - a.z1) .. " = " .. N(a.s2) .. ";  u = " .. N(a.u2) .. ";  σ' = " .. N(a.s2 - a.u2) .. " " .. u.esf)
      for _, q in ipairs({ { S, a.s1, a.s2 }, { UU, a.u1, a.u2 }, { EF, a.s1 - a.u1, a.s2 - a.u2 } }) do local p = q[1]; p[#p + 1] = q[2]; p[#p + 1] = a.z1; p[#p + 1] = q[3]; p[#p + 1] = a.z2 end
    end
    for i, e in ipairs(E) do est[i] = { e.z1, e.z2, "E" .. e.i .. (e.pz and " art." or "") } end
    if (c.hc or 0) > 0 then R:teo("En la zona capilar el agua está en tensión: u es negativa y σ' aumenta.") end
    local cab = { "z " .. u.lon, "", "σ", "u", "σ'" }
    R:seccion("σ, u y σ' (" .. u.esf .. ")"); R:tabla(cab, filas); R:paso("Resumen"); R:mtabla(cab, filas)
    local z = c.z or H
    if z > H then return R:error("La profundidad de consulta es mayor que el perfil (" .. N(H) .. " " .. u.lon .. ")") end
    local s, p = en(T, z)
    R:seccion("A z = " .. N(z) .. " " .. u.lon); R:dato("σ", s, u.esf, "esfuerzo total"); R:dato("u", p, u.esf, "presión de poros"); R:dato("σ'", s - p, u.esf, "esfuerzo efectivo")
    local ok = true; for _, f in ipairs(filas) do if f.mal then ok = false end end
    R:revisar(ok, "σ' mayor o igual que 0 en todo el perfil")
    local mx, mn = 0, 0
    for _, q in ipairs({ S, UU, EF }) do for k = 1, #q, 2 do mx, mn = math.max(mx, q[k]), math.min(mn, q[k]) end end
    R.graf[1] = { nom = "Diagramas de esfuerzo", estratos = est, nf = c.zn, x = { min = mn * 1.05, max = mx * 1.05, tit = u.esf }, y = { min = 0, max = H, inv = true, tit = "z (" .. u.lon .. ")" }, porY = true, principal = 3,
      series = { { col = "negro", nom = "σ", pts = S }, { col = "azul", raya = true, nom = "u", pts = UU }, { col = "rojo", nom = "σ'", pts = EF } }, guias = {}, lee = { "σ'", u.esf, "z", u.lon } }
    if c.fi == 2 then
      local E2 = {}; for i, e in ipairs(E) do E2[i] = { h = e.h, g = e.g, gs = e.gs, pz = e.pz, i = e.i } end
      local c2 = { hc = c.hc, sc = c.sc, tr = c.tr }
      local T2, i2, s2 = perfil(E2, c2, gw, c.zn2, c.q2, c.ex > 0 and c.ex or nil)
      if not T2 then return R:falta("E" .. E[i2].i .. ": " .. (s2 and "γsat" or "γ") .. " (condición final)") end
      R:paso("Condición final"); R:teo("Nivel freático a " .. N(c.zn2) .. ", sobrecarga " .. N(c.q2) .. (c.ex > 0 and ", excavado hasta " .. N(c.ex) or "") .. "."); R:form("Δσ' = σ' final − σ' inicial")
      local f2, D = {}, {}
      local Zs = {}
      for _, a in ipairs(T) do Zs[a.z2] = true end; for _, a in ipairs(T2) do Zs[a.z2] = true end; Zs[z] = true
      local Zo = {}; for v in pairs(Zs) do if v >= c.ex then Zo[#Zo + 1] = v end end; table.sort(Zo)
      for _, v in ipairs(Zo) do
        local a, b = en(T, v); local a2, b2 = en(T2, v)
        f2[#f2 + 1] = { N(v, 4), N(a - b), N(a2), N(b2), N(a2 - b2), N(a2 - b2 - a + b), mal = a2 - b2 < -1e-6 }
        D[#D + 1] = a2 - b2; D[#D + 1] = v
      end
      R:seccion("Condición final (" .. u.esf .. ")"); R:tabla({ "z", "σ' ini", "σ fin", "u fin", "σ' fin", "Δσ'" }, f2); R:mtabla({ "z", "σ' ini", "σ fin", "u fin", "σ' fin", "Δσ'" }, f2)
      local a, b = en(T2, z); R:dato("Δσ'", a - b - s + p, u.esf, "cambio a z = " .. N(z)); R.v.d = a - b - s + p
      for k = 1, #D, 2 do R.graf[1].x.max = math.max(R.graf[1].x.max, D[k] * 1.05); R.graf[1].x.min = math.min(R.graf[1].x.min, D[k] * 1.05) end
      R.graf[1].series[4] = { col = "verde", raya = true, nom = "σ' final", pts = D }
    end
    R.v.s, R.v.u, R.v.e = s, p, s - p
    R.titular = "σ' = " .. N(s - p, 4) .. " " .. u.esf .. " a " .. N(z, 4) .. " " .. u.lon
  end }

L[2] = { id = "PE3", nom = "Levantamiento de fondo", sub = "excavación en arcilla sobre arena artesiana", sis = { "kn", "t", "ing" },
  campos = { { id = "H", etq = "Espesor de la arcilla", dim = "lon", pos = true }, { id = "g", etq = "γsat de la arcilla", dim = "dens", pos = true }, { id = "hw", etq = "Carga de agua en la arena", dim = "lon", pos = true }, { id = "fs", etq = "FS exigido", def = 1.2, pos = true },
    { id = "d", etq = "Profundidad excavada (opc.)", dim = "lon", min = 0, opc = true }, { id = "a", etq = "Agua dentro de la excavación", dim = "lon", min = 0, def = 0 } },
  ayuda = "La carga de agua en la arena es la altura del nivel piezométrico sobre el techo de la arena.",
  ejemplos = { { nom = "Excavación de 5 m", c = { H = 9, g = 18.9, hw = 6.2, fs = 1.2, d = 5 } } },
  calc = function(c, R, u)
    local p = u.gw * c.hw
    local d0 = c.H - (p - u.gw * c.a) / c.g
    local d1 = c.H - (c.fs * p - u.gw * c.a) / c.g
    R:paso("Profundidad límite"); R:teo("El fondo se levanta cuando el peso de la arcilla que queda, más el agua dentro, iguala la presión del agua en la arena (σ' = 0).")
    R:form("(H − d)·γsat + γw·a = γw·hw     d = H − γw·(hw − a)/γsat"); R:sus("d = " .. N(c.H) .. " − " .. N(u.gw) .. "·(" .. N(c.hw) .. " − " .. N(c.a) .. ")/" .. N(c.g) .. " = " .. N(d0) .. " " .. u.lon)
    R:paso("Con factor de seguridad"); R:form("d = H − (FS·γw·hw − γw·a)/γsat"); R:sus("d = " .. N(c.H) .. " − (" .. N(c.fs) .. "·" .. N(p) .. " − " .. N(u.gw * c.a) .. ")/" .. N(c.g) .. " = " .. N(d1) .. " " .. u.lon)
    R:seccion("Levantamiento de fondo"); R:dato("u arena", p, u.esf, "presión en el techo de la arena"); R:dato("d límite", math.max(0, math.min(c.H, d0)), u.lon, "con FS = 1"); R:dato("d adm.", math.max(0, math.min(c.H, d1)), u.lon, "con FS = " .. N(c.fs))
    if d0 >= c.H then R:nota("El agua dentro compensa la presión: se puede excavar toda la arcilla.") end
    R.titular = "d límite = " .. N(math.max(0, math.min(c.H, d0)), 4) .. " " .. u.lon
    if c.d then
      if c.d > c.H then return R:error("La excavación es más profunda que la arcilla") end
      local s = (c.H - c.d) * c.g + u.gw * c.a
      local FS = s / p
      R:dato("σ", s, u.esf, "en la base de la arcilla"); R:dato("σ'", s - p, u.esf, "en la base de la arcilla"); R:dato("FS", FS, "", "σ/u", 4)
      R:paso("Excavación de " .. N(c.d) .. " " .. u.lon); R:form("FS = [(H − d)·γsat + γw·a]/(γw·hw)"); R:sus("FS = " .. N(s) .. "/" .. N(p) .. " = " .. N(FS, 4))
      R:revisar(FS >= c.fs, "FS = " .. N(FS, 3) .. ", exigido " .. N(c.fs))
      local bajar = c.hw - s / (c.fs * u.gw)
      if FS < c.fs then R:dato("Abatir", bajar, u.lon, "bajar el nivel en la arena para cumplir"); R:sus("Para FS = " .. N(c.fs) .. ": hw máx = " .. N(s) .. "/(" .. N(c.fs) .. "·" .. N(u.gw) .. ") = " .. N(s / (c.fs * u.gw)) .. " → bajar " .. N(bajar) .. " " .. u.lon) end
      R.v.FS = FS; R.titular = "FS = " .. N(FS, 4) .. "   d límite = " .. N(d0, 4) .. " " .. u.lon
    end
    R.v.d = d0
  end }
return L
