-- core/memoria.lua - Metodo de la rigidez paso a paso, con todas las barras. Cada capitulo es { nom, bloques = fn }.
--   R.capitulos(an, est, u, nom, F) -> lista     u = { f, l, fu, lu } factores y nombres de unidades
--   F(op) devuelve una figura para el visor (la da la interfaz; nil = sin figuras)
--   R.ecuacion(p, a, u, cant) -> texto del polinomio en x (x desde el nudo i)       R.tramos(an, est, k, u)
-- La numeracion de GDL de la memoria pone primero los libres, por orden de nudo, y despues los restringidos.
local A = require("core.motor")
local B = require("core.barra")
local Po = require("core.poly")
local R = {}
local abs, min, max = math.abs, math.min, math.max
local fmt = string.format

local function n4(v)
  if abs(v) < 1e-10 then return "0" end
  if abs(v) >= 1e6 or abs(v) < 1e-3 then return (fmt("%.3e", v):gsub("e%+0*", "e"):gsub("e%-0*", "e-")) end
  return (fmt("%.4f", v):gsub("0+$", ""):gsub("%.$", ""))
end
R.n4 = n4

-- factor de la unidad de una entrada segun el tipo de GDL (3 = giro)
local function fk(u, i, j) return u.f * u.l ^ ((i % 3 == 0 and 1 or 0) + (j % 3 == 0 and 1 or 0) - 1) end
local function ff(u, i) return i % 3 == 0 and u.f * u.l or u.f end
local function conv(k, u)
  local r = {}
  for i = 1, #k do r[i] = {}; for j = 1, #k[i] do r[i][j] = k[i][j] * fk(u, i, j) end end
  return r
end

local CANT = { N = { 1, 0 }, V = { 1, 0 }, M = { 1, 1 }, th = { 0, 0 }, v = { 0, 1 }, u = { 0, 1 } }     -- exponentes de fuerza y longitud
-- polinomio p en t = x - a, escrito en x, con las unidades de la app
function R.ecuacion(p, a, u, cant, L)
  local q, e = Po.shift(p, -a), CANT[cant]
  local mx, c = 0, {}
  for i = 1, #q do c[i] = q[i] * u.f ^ e[1] * u.l ^ (e[2] - (i - 1)); mx = max(mx, abs(c[i]) * ((L or 1) * u.l) ^ (i - 1)) end
  local s = ""
  for i = 1, #c do
    if abs(c[i]) * ((L or 1) * u.l) ^ (i - 1) > 1e-7 * mx and mx > 1e-12 then
      local v = c[i]
      local t = n4(abs(v)) .. (i == 1 and "" or i == 2 and " x" or i == 3 and " x²" or i == 4 and " x³" or " x^" .. (i - 1))
      s = s .. (s == "" and (v < 0 and "-" or "") or (v < 0 and " - " or " + ")) .. t
    end
  end
  return s == "" and "0" or s
end

function R.tramos(an, est, k, u, todo)         -- ecuaciones de la barra k, tramo por tramo
  local r, g, L = A.barra(an, est, k), A.signo(an, k), an.barras[k].L
  local t = {}
  for i = 1, #r.tr do
    local s = r.tr[i]
    t[#t + 1] = { t = "Tramo " .. i .. ":  " .. n4(s.a * u.l) .. " ≤ x ≤ " .. n4(s.b * u.l) .. " " .. u.lu }
    if s.apr then t[#t + 1] = "Carga no polinómica: use la tabla de puntos."
    else
      t[#t + 1] = "N(x) = " .. R.ecuacion(s.N, s.a, u, "N", L)
      t[#t + 1] = "V(x) = " .. R.ecuacion(Po.scale(s.V, g), s.a, u, "V", L)
      t[#t + 1] = "M(x) = " .. R.ecuacion(Po.scale(s.M, g), s.a, u, "M", L)
      if todo then
        t[#t + 1] = "θ(x) = " .. R.ecuacion(s.th, s.a, u, "th", L)
        t[#t + 1] = "Δ(x) = " .. R.ecuacion(s.v, s.a, u, "v", L)
      end
    end
  end
  return t
end

function R.numerar(an)
  local g, n, no = {}, 0, {}
  for pasada = 1, 2 do
    for k = 1, #an.m.nudos do
      if an.usado[k] then
        g[k] = g[k] or {}
        for d = 1, 3 do
          if (an.gdl[k][d] > 0) == (pasada == 1) then n = n + 1; g[k][d] = n; no[n] = { k, d } end
        end
      end
    end
    if pasada == 1 then g.libres = n end
  end
  g.n = n
  return g, no
end

local LOC = { "u'i", "v'i", "θi", "u'j", "v'j", "θj" }
local FLO = { "N'i", "V'i", "Mi", "N'j", "V'j", "Mj" }

function R.capitulos(an, est, u, nom, F)
  local m = an.m
  local g, no = R.numerar(an)
  local nl, nt = g.libres, g.n
  local cap = {}
  local function c(n, fn) cap[#cap + 1] = { nom = #cap + 1 .. " " .. n, bloques = fn } end
  local function vec(b) local a, z = g[b.i], g[b.j]; return { a[1], a[2], a[3], z[1], z[2], z[3] } end
  local function tipo(i) return no[i][2] end
  local fu, lu = u.fu, u.lu
  local girado = false
  for n = 1, #m.nudos do if m.nudos[n].ap and (m.nudos[n].ang or 0) ~= 0 then girado = true end end
  local K                                      -- matriz completa, una sola vez
  local function completa()
    if K then return K end
    K = {}
    for i = 1, nt do K[i] = {}; for j = 1, nt do K[i][j] = 0 end end
    local function mete(k, v) for i = 1, #v do for j = 1, #v do K[v[i]][v[j]] = K[v[i]][v[j]] + k[i][j] end end end
    for q = 1, #an.barras do mete(an.barras[q].kg, vec(an.barras[q])) end
    for q = 1, #an.res do local r = an.res[q]; mete(r.kn, vec(r)) end
    for n = 1, #m.nudos do
      local o = m.nudos[n]
      if o.kr and an.usado[n] then
        local k, t = A.k_apoyo(o), A.giro(m, n)
        local cs, sn = math.cos(t), math.sin(t)
        local Q, z = { { cs, sn, 0 }, { -sn, cs, 0 }, { 0, 0, 1 } }, {}
        for i = 1, 3 do z[i] = {}; for j = 1, 3 do local s = 0; for p = 1, 3 do for q = 1, 3 do s = s + Q[i][p] * k[p][q] * Q[j][q] end end; z[i][j] = s end end
        mete(z, g[n])
      end
    end
    return K
  end
  -- vectores en la numeracion de la memoria
  local function cargas_nudo()
    local v = {}
    for i = 1, nt do v[i] = 0 end
    for q = 1, #est.f do
      for n, f in pairs(an.fn[q]) do
        if est.f[q] ~= 0 and an.usado[n] then
          local x, y = A.rot(A.giro(m, n), f[1], f[2])
          v[g[n][1]], v[g[n][2]], v[g[n][3]] = v[g[n][1]] + est.f[q] * x, v[g[n][2]] + est.f[q] * y, v[g[n][3]] + est.f[q] * f[3]
        end
      end
    end
    return v
  end
  local function equiv(b)                      -- fuerzas nodales equivalentes de la barra: locales y en ejes de los nudos
    local f = { 0, 0, 0, 0, 0, 0 }
    for q = 1, #est.f do local h = b.cg[q]; if est.f[q] ~= 0 and h.fn then for i = 1, 6 do f[i] = f[i] + est.f[q] * h.fn[i] end end end
    return f, B.Ttf(b.T, f)
  end
  local function cargas_barra()
    local v = {}
    for i = 1, nt do v[i] = 0 end
    for q = 1, #an.barras do local b = an.barras[q]; local _, f = equiv(b); local w = vec(b); for i = 1, 6 do v[w[i]] = v[w[i]] + f[i] end end
    return v
  end
  local function desp() local v = {}; for i = 1, nt do v[i] = est.u[no[i][1]][no[i][2]] end return v end
  local function rot_gdl(i) return "N" .. no[i][1] .. " " .. ({ "ux", "uy", "θ" })[no[i][2]] .. ((no[i][2] < 3 and m.nudos[no[i][1]].ap and (m.nudos[no[i][1]].ang or 0) ~= 0) and "'" or "") end
  local function nombres(a, b) local t = {}; for i = a, b do t[#t + 1] = tostring(i) end return t end
  local function sub(a1, a2, b1, b2)
    local X, r = completa(), {}
    for i = a1, a2 do r[#r + 1] = {}; for j = b1, b2 do r[#r][#r[#r] + 1] = X[i][j] * u.f * u.l ^ ((tipo(i) == 3 and 1 or 0) + (tipo(j) == 3 and 1 or 0) - 1) end end
    return r
  end
  local UK = "Unidades: " .. fu .. "/" .. lu .. " (fuerza-desplazamiento), " .. fu .. " (cruzados), " .. fu .. "·" .. lu .. " (momento-giro)."
  local TOPE = 36

  c("Datos y g", function()
    local bi, ma = 0, 0
    for k = 1, #an.barras do if an.barras[k].biela then bi = bi + 1 else ma = ma + 1 end end
    local t = { { t = m.nom .. " - " .. nom }, (bi == 0 and "Pórtico" or ma == 0 and "Armadura" or "Estructura mixta") .. ": " .. an.nn .. " nudos y " .. #an.barras .. " barras.",
      "g = 3·b + r - 3·n - c = 3·" .. #an.barras .. " + " .. an.r .. " - 3·" .. an.nn .. " - " .. an.lib .. " = " .. an.hiper,
      an.hiper > 0 and "Hiperestática de grado " .. an.hiper .. "." or an.hiper == 0 and "Isostática." or "Con menos vínculos que ecuaciones.",
      "r = reacciones y resortes, c = condiciones de rótulas y bielas.",
      F and { fig = F({ cargas = 1, numeros = true, comb = true }), h = 130 } or false }
    local a = { cab = { "Nudo", "x", "y", "Apoyo" }, filas = {} }
    for n = 1, #m.nudos do
      local o, s = m.nudos[n], ""
      if o.ap then s = (o.ap[1] == 1 and "x" or "") .. (o.ap[2] == 1 and "y" or "") .. (o.ap[3] == 1 and "θ" or ""); if (o.ang or 0) ~= 0 then s = s .. " a " .. n4(o.ang) .. "°" end end
      if o.kr then s = s .. " resorte" end
      a.filas[n] = { n, n4(o.x * u.l), n4(o.y * u.l), s }
    end
    local b = { cab = { "Barra", "i", "j", "L", "cos", "sen", "EA", "EI" }, filas = {} }
    for k = 1, #an.barras do
      local q = an.barras[k]
      b.filas[k] = { k, q.i, q.j, n4(q.L * u.l), n4(q.c), n4(q.s), n4(q.p.EA * u.f), n4(q.p.EI * u.f * u.l ^ 2) }
    end
    t[#t + 1] = a; t[#t + 1] = b
    t[#t + 1] = "Longitudes en " .. lu .. ", EA en " .. fu .. ", EI en " .. fu .. "·" .. lu .. "²."
    if m.op.cort then t[#t + 1] = "Con deformación por cortante (Timoshenko)." end
    if an.Npd then t[#t + 1] = "P-Delta: a cada k' se le sumó la rigidez geométrica con su axial (" .. an.pd_it .. " iteraciones)." end
    return t
  end)
  c("GDL", function()
    local t = { { t = "Grados de libertad" }, nt .. " GDL: " .. nl .. " libres (1 a " .. nl .. ") y " .. nt - nl .. " restringidos.",
      F and { fig = F({ gdl = g, libres = nl }), h = 140 } or false, "Azul: libre. Rojo: restringido.",
      girado and "En el apoyo inclinado los GDL siguen los ejes del apoyo (ux', uy')." or false }
    local a = { cab = { "Nudo", "ux", "uy", "θ" }, filas = {} }
    for n = 1, #m.nudos do if g[n] then a.filas[#a.filas + 1] = { n, g[n][1], g[n][2], g[n][3] } end end
    t[#t + 1] = a
    return t
  end)
  c("k' local", function()
    local t = { { t = "Rigidez en ejes locales k'" }, "a = EA/L,  b = 12EI/L³,  c = 6EI/L²,  d = 4EI/L,  e = 2EI/L", UK }
    for k = 1, #an.barras do
      local b = an.barras[k]
      t[#t + 1] = { t = "Barra " .. k }
      if m.op.cort and b.p.GA then t[#t + 1] = "Φ = 12EI/(G·Av·L²) = " .. n4(12 * b.p.EI / (b.p.GA * b.Lf ^ 2)) end
      if b.bi + b.bj > 0 then t[#t + 1] = "Brazos rígidos: " .. n4(b.bi * u.l) .. " y " .. n4(b.bj * u.l) .. " " .. lu .. "; L flexible = " .. n4(b.Lf * u.l) .. "." end
      if #b.lib > 0 then t[#t + 1] = "Condensada por sus extremos liberados: k'ij = kij - kir·krj/(krr + ks)." end
      t[#t + 1] = { mat = conv(b.k, u), f = LOC, c = LOC, nom = "k'" .. k }
    end
    return t
  end)
  c("T", function()
    local t = { { t = "Matriz de transformación T" }, "u' = T·u ;   k = Tᵗ·k'·T" , girado and "En un nudo con apoyo inclinado, el ángulo se mide desde los ejes del apoyo." or false }
    for k = 1, #an.barras do
      local b = an.barras[k]
      local o = vec(b)
      for i = 1, 6 do o[i] = tostring(o[i]) end
      t[#t + 1] = { t = "Barra " .. k .. ":  cos = " .. n4(b.c) .. "   sen = " .. n4(b.s) }
      t[#t + 1] = { mat = b.T, f = LOC, c = o, nom = "T" .. k }
    end
    return t
  end)
  c("k global", function()
    local t = { { t = "Rigidez de cada barra: k = Tᵗ·k'·T" }, "Filas y columnas con su número de GDL.", UK }
    for k = 1, #an.barras do
      local b = an.barras[k]
      local o = vec(b)
      for i = 1, 6 do o[i] = tostring(o[i]) end
      t[#t + 1] = { mat = conv(b.kg, u), f = o, c = o, nom = "k" .. k }
    end
    return t
  end)
  c("Ensamblaje", function()
    local t = { { t = "Ensamblaje de K" }, "K = Σ k: cada k se suma en las filas y columnas de su vector de código." }
    local a = { cab = { "Barra", "Vector de código" }, filas = {} }
    for k = 1, #an.barras do a.filas[k] = { k, "[ " .. table.concat(vec(an.barras[k]), "  ") .. " ]" } end
    t[#t + 1] = a
    if #an.res > 0 or #A.resortes(an, est) > 0 then t[#t + 1] = "Los resortes suman su k en los GDL de su nudo (último capítulo)." end
    if nt <= TOPE then t[#t + 1] = UK; t[#t + 1] = { mat = sub(1, nt, 1, nt), f = nombres(1, nt), c = nombres(1, nt), nom = "K" }
    else t[#t + 1] = "K es de " .. nt .. " x " .. nt .. "; se muestra su parte libre en el capítulo que sigue." end
    return t
  end)
  c("K partida", function()
    local n = min(nl, TOPE)
    local t = { { t = "Partición de K" }, "{ R1 }   [ K11  K12 ] { D1 }", "{ R2 } = [ K21  K22 ] { D2 }", "D1: libres (1 a " .. nl .. "). D2: restringidos, conocidos.", { t = "K11" .. (n < nl and " (primeras " .. n .. " filas)" or "") } }
    if nl > 0 then t[#t + 1] = { mat = sub(1, n, 1, n), f = nombres(1, n), c = nombres(1, n), nom = "K11" } end
    if nt <= TOPE and nt > nl and nl > 0 then t[#t + 1] = { t = "K21" }; t[#t + 1] = { mat = sub(nl + 1, nt, 1, nl), f = nombres(nl + 1, nt), c = nombres(1, nl), nom = "K21" } end
    return t
  end)
  c("Cargas en barras", function()
    local t, hay = { { t = "Fuerzas equivalentes de las barras" }, "Son las de empotramiento perfecto con el signo cambiado, en ejes locales (f') y de los nudos (f = Tᵗ·f')." }, false
    for k = 1, #an.barras do
      local b = an.barras[k]
      local l, h = equiv(b)
      local s = 0
      for i = 1, 6 do s = s + abs(l[i]) end
      if s > 0 then
        hay = true
        t[#t + 1] = { t = "Barra " .. k }
        if F then t[#t + 1] = { fig = F({ barra = k }), h = 66 } end
        local w, a = vec(b), { cab = { "", "f'", "GDL", "f" }, filas = {} }
        for i = 1, 6 do a.filas[i] = { FLO[i], n4(l[i] * ff(u, i)), w[i], n4(h[i] * ff(u, i)) } end
        t[#t + 1] = a
      end
    end
    if not hay then t[#t + 1] = "No hay cargas en las barras." end
    return t
  end)
  c("Vector R", function()
    local v, w = cargas_nudo(), cargas_barra()
    local t = { { t = "Vector de cargas R" }, "R1 = cargas en los nudos + equivalentes de las barras (" .. fu .. ", " .. fu .. "·" .. lu .. ")." }
    local a = { cab = { "GDL", "", "Nudo", "Barras", "R1" }, filas = {} }
    for i = 1, nl do local q = ff(u, tipo(i)); a.filas[i] = { i, rot_gdl(i), n4(v[i] * q), n4(w[i] * q), n4((v[i] + w[i]) * q) } end
    t[#t + 1] = a
    local d, hay = desp(), false
    for i = nl + 1, nt do if d[i] ~= 0 then hay = true end end
    if hay then
      t[#t + 1] = { t = "Asentamientos: R1 - K12·D2" }
      local X, b = completa(), { cab = { "GDL", "K12·D2", "R1 - K12·D2" }, filas = {} }
      for i = 1, nl do local s, q = 0, ff(u, tipo(i)); for j = nl + 1, nt do s = s + X[i][j] * d[j] end; b.filas[i] = { i, n4(s * q), n4((v[i] + w[i] - s) * q) } end
      t[#t + 1] = b
    end
    return t
  end)
  c("Desplaz. D", function()
    local d, X, v, w = desp(), completa(), cargas_nudo(), cargas_barra()
    local t = { { t = "Desplazamientos" }, "D1 = K11⁻¹·(R1 - K12·D2)" }
    local a, e, mx = { cab = { "GDL", "", "D", "en mm, mrad" }, filas = {} }, 0, 1e-12
    for i = 1, nt do local gi = tipo(i) == 3; a.filas[i] = { i, rot_gdl(i), n4(d[i] * (gi and 1 or u.l)), n4(d[i] * 1000) } end
    for i = 1, nl do local s = 0; for j = 1, nt do s = s + X[i][j] * d[j] end; e = max(e, abs(s - v[i] - w[i])); mx = max(mx, abs(v[i] + w[i])) end
    t[#t + 1] = a
    t[#t + 1] = "Desplazamientos en " .. lu .. " y giros en rad."
    t[#t + 1] = "Comprobación K·D - R: residuo máximo " .. n4(e * u.f) .. (e <= 1e-6 * mx and "  (cumple)" or "")
    return t
  end)
  c("Esfuerzos", function()
    local t = { { t = "Fuerzas en los extremos" }, "f' = k'·T·D - f' equivalente  (ejes locales, " .. fu .. " y " .. fu .. "·" .. lu .. ")" }
    for k = 1, #an.barras do
      local b, r = an.barras[k], A.barra(an, est, k)
      local d = B.Tu(b.T, r.un)
      local a = { cab = { "", "u'", "f'" }, filas = {} }
      for i = 1, 6 do a.filas[i] = { FLO[i], n4(d[i] * (i % 3 == 0 and 1 or u.l)), n4(r.fe[i] * ff(u, i)) } end
      t[#t + 1] = { t = "Barra " .. k .. "  (N" .. b.i .. " a N" .. b.j .. ")" }
      t[#t + 1] = a
      if b.bi + b.bj > 0 then t[#t + 1] = "En los extremos del tramo flexible." end
    end
    return t
  end)
  c("Reacciones", function()
    local t = { { t = "Reacciones: R2 = K21·D1 + K22·D2 - cargas" }, F and { fig = F({ que = "reac" }), h = 140 } or false }
    local a, s = { cab = { "Nudo", "Rx", "Ry", "M" }, filas = {} }, { 0, 0 }
    local r = A.reacciones(an, est)
    for n = 1, #m.nudos do
      if r[n] then
        a.filas[#a.filas + 1] = { n, n4(r[n][1] * u.f), n4(r[n][2] * u.f), n4(r[n][3] * u.f * u.l) }
        if (m.nudos[n].ang or 0) ~= 0 then a.filas[#a.filas + 1] = { "  ejes'", n4(r[n].l[1] * u.f), n4(r[n].l[2] * u.f), "" } end
      end
    end
    t[#t + 1] = a
    t[#t + 1] = "Fuerzas en " .. fu .. ", momentos en " .. fu .. "·" .. lu .. " (antihorario +)."
    return t
  end)
  c("Diagramas", function()
    local t = {}
    for _, q in ipairs({ { "N", "Axial N", fu }, { "V", "Cortante V", fu }, { "M", "Momento M", fu .. "·" .. lu } }) do
      t[#t + 1] = { t = q[2] .. " (" .. q[3] .. ")" }
      if F then t[#t + 1] = { fig = F({ que = q[1] }), h = 145 } end
    end
    t[#t + 1] = { t = "Deformada" }
    if F then t[#t + 1] = { fig = F({ que = "def" }), h = 145 } end
    return t
  end)
  c("Ecuaciones", function()
    local t = { { t = "Ecuaciones por tramo" }, "x en " .. lu .. " desde el nudo i. N, V en " .. fu .. "; M en " .. fu .. "·" .. lu .. "." }
    for k = 1, #an.barras do
      t[#t + 1] = { t = "Barra " .. k }
      for _, l in ipairs(R.tramos(an, est, k, u)) do t[#t + 1] = l end
    end
    return t
  end)
  c("Equilibrio", function()
    local a, r = A.equilibrio(an, est)
    local t = { { t = "Equilibrio de toda la estructura" }, "Cargas, apoyos y resortes a tierra; momentos respecto al origen." }
    local no3, uni = { "ΣFx", "ΣFy", "ΣMo" }, { u.f, u.f, u.f * u.l }
    for d = 1, 3 do
      local e = abs(a[d] + r[d])
      t[#t + 1] = "(" .. d .. ")  " .. no3[d] .. ":  " .. n4(a[d] * uni[d]) .. (r[d] < 0 and " - " or " + ") .. n4(abs(r[d]) * uni[d]) .. " = " .. n4(e < 1e-8 * max(1, abs(a[d])) and 0 or (a[d] + r[d]) * uni[d])
    end
    if an.Npd then t[#t + 1] = "Con P-Delta el momento cierra en la posición deformada, no en la inicial." end
    t[#t + 1] = { t = "Equilibrio de cada barra" }
    local b = { cab = { "Barra", "ΣN'", "ΣV'", "ΣM en i" }, filas = {} }
    for k = 1, #an.barras do
      local q = A.barra(an, est, k)
      local br = an.barras[k]
      local f = q.f0
      local s = { q.fe[1] + q.fe[4] + f[1] + f[4], q.fe[2] + q.fe[5] + f[2] + f[5], q.fe[3] + q.fe[6] + q.fe[5] * br.Lf + f[3] + f[6] + f[5] * br.Lf }
      if q.N then s[3] = s[3] - q.N * (q.ue[5] - q.ue[2]) end
      for d = 1, 3 do if abs(s[d]) < 1e-7 * max(1, A.escala(an, est)) then s[d] = 0 end end
      b.filas[k] = { k, n4(s[1] * u.f), n4(s[2] * u.f), n4(s[3] * u.f * u.l) }
    end
    t[#t + 1] = b
    return t
  end)
  local rs = A.resortes(an, est)
  if #rs > 0 then
    c("Resortes", function()
      local t = { { t = "Resortes: k = Tᵗ·k'·T" } }
      for _, r in ipairs(rs) do
        if r.n then
          local o = m.nudos[r.n]
          t[#t + 1] = { t = "Nudo " .. r.n .. ", ejes a " .. n4(o.ka or 0) .. "°" }
          t[#t + 1] = "k' = diag( " .. n4(o.kr[1] * u.f / u.l) .. ", " .. n4(o.kr[2] * u.f / u.l) .. ", " .. n4(o.kr[3] * u.f * u.l) .. " )"
          t[#t + 1] = { mat = conv(A.k_apoyo(o), u), f = { "ux", "uy", "θ" }, c = { "ux", "uy", "θ" }, nom = "k" }
          t[#t + 1] = "Fuerza sobre el nudo:  Fx = " .. n4(r[1] * u.f) .. ",  Fy = " .. n4(r[2] * u.f) .. ",  M = " .. n4(r[3] * u.f * u.l)
          t[#t + 1] = "En sus ejes:  " .. n4(r.l[1] * u.f) .. "   " .. n4(r.l[2] * u.f)
        else
          t[#t + 1] = { t = "Entre N" .. r.i .. " y N" .. r.j }
          t[#t + 1] = { mat = conv(an.res[r.q].kgl, u), f = { "uxi", "uyi", "θi", "uxj", "uyj", "θj" }, c = { "uxi", "uyi", "θi", "uxj", "uyj", "θj" }, nom = "k" }
          t[#t + 1] = "Fuerza a lo largo (+ estirado) = " .. n4(r[1] * u.f) .. "   transversal = " .. n4(r[2] * u.f) .. "   momento = " .. n4(r[3] * u.f * u.l)
        end
      end
      return t
    end)
  end
  return cap
end
return R
