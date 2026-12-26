-- mod/granulo.lua - Tamizado con curva y franja, y mezcla de materiales.
local U = require("core.unid")
local F = require("core.franjas")
local C = require("core.curva")
local N = U.N
local L = {}

local function tam(mm) return F.ind[mm] and F.tam[F.ind[mm]][1] or N(mm) .. " mm" end
local function r2(v) return string.format("%.2f", v) end

-- cumplimiento de una franja; devuelve filas y si cumple todo (nil si algun tamiz no se pudo evaluar)
local function cumple(p, fr)
  local filas, todo = {}, true
  for _, l in ipairs(fr.lim) do
    local v, exacto = C.pasa(p, l[1])
    local ok = v and v >= l[2] - 0.005 and v <= l[3] + 0.005
    if v == nil then if todo then todo = nil end elseif not ok then todo = false end
    filas[#filas + 1] = { tam(l[1]), l[2] == l[3] and N(l[2]) or N(l[2]) .. " a " .. N(l[3]), v and r2(v) .. (exacto and "" or " *") or "—",
      v == nil and "sin dato" or ok and "cumple" or "NO", mal = v and not ok }
  end
  return filas, todo
end
local function curva_graf(p, k, fr, otros)
  local g = { nom = "Curva granulométrica", x = { log = true, min = 0.01, max = 100, tit = "D (mm), escala logarítmica" }, y = { min = 0, max = 100, tit = "% que pasa" },
    series = {}, guias = {}, zonas = { { 0.075, "finos" }, { 4.75, "arena" }, { 100, "grava" } }, lee = { "D", "mm", "pasa", "%" } }
  if fr then
    local a, b = {}, {}
    for _, l in ipairs(fr.lim) do a[#a + 1] = l[1]; a[#a + 1] = l[2]; b[#b + 1] = l[1]; b[#b + 1] = l[3] end
    g.banda = { a, b, nom = fr.nom }
  end
  for _, o in ipairs(otros or {}) do g.series[#g.series + 1] = o end
  local s = { col = "azul", puntos = true, nom = otros and "mezcla" or "curva", pts = {} }
  for _, q in ipairs(p) do s.pts[#s.pts + 1] = q[1]; s.pts[#s.pts + 1] = q[2] end
  g.series[#g.series + 1] = s; g.principal = #g.series
  for _, d in ipairs({ { k.d10, 10 }, { k.d30, 30 }, { k.d60, 60 } }) do if d[1] then g.guias[#g.guias + 1] = { d[1], d[2], "D" .. d[2] .. " = " .. N(d[1], 3) } end end
  if k.cu and k.cc then g.texto = "Cu = " .. N(k.cu, 3) .. "   Cc = " .. N(k.cc, 3) end
  return g
end

local function coeficientes(R, p, k)
  R:paso("D10, D30 y D60")
  R:teo("Se interpola en la recta entre dos tamices, con el diámetro en escala logarítmica.")
  R:form("log D = log D2 + (log D1 − log D2)·(P − P2)/(P1 − P2)")
  for _, q in ipairs({ 10, 30, 60 }) do
    local d, a, b = C.D(p, q)
    if d then R:sus("D" .. q .. ": entre " .. N(a[1]) .. " mm (" .. N(a[2], 4) .. " %) y " .. N(b[1]) .. " mm (" .. N(b[2], 4) .. " %) → " .. N(d, 4) .. " mm")
    else R:sus("D" .. q .. ": la curva no llega a " .. q .. " %, no se puede determinar") end
  end
  R:seccion("Diámetros y coeficientes")
  for _, q in ipairs({ { "D10", k.d10 }, { "D30", k.d30 }, { "D60", k.d60 } }) do R:dato(q[1], q[2] or "—", q[2] and "mm" or "", q[2] and "interpolación semilogarítmica" or "la curva no llega", 4) end
  if k.cu then
    R:dato("Cu", k.cu, "", "coeficiente de uniformidad", 4)
    R:paso("Coeficientes"); R:form("Cu = D60/D10     Cc = D30²/(D10·D60)")
    R:sus("Cu = " .. N(k.d60, 4) .. "/" .. N(k.d10, 4) .. " = " .. N(k.cu, 4))
    if k.cc then R:dato("Cc", k.cc, "", "coeficiente de curvatura", 4)
      R:sus("Cc = " .. N(k.d30, 4) .. "²/(" .. N(k.d10, 4) .. "·" .. N(k.d60, 4) .. ") = " .. N(k.cc, 4)) end
  end
end

local function revisar_franja(R, p, fr)
  local filas, ok = cumple(p, fr)
  R:seccion(fr.nom .. " (" .. fr.norma .. ")")
  R:tabla({ "Tamiz", "Franja %", "Pasa %", "" }, filas)
  for _, f in ipairs(filas) do if f[3]:find("*", 1, true) then R:nota("* interpolado: ese tamiz no se usó en el ensayo"); break end end
  if fr.req then R:nota("La norma pide además: " .. fr.req .. ".") end
  R:revisar(ok, "Granulometría dentro de la franja " .. fr.nom)
  R:paso("Franja " .. fr.nom); R:teo("Fuente: " .. fr.norma .. ".")
  R:mtabla({ "Tamiz", "Franja %", "Pasa %", "" }, filas)
  return ok
end

local propia = function(c) return c.fr == 2 end
L[1] = { id = "GR1", nom = "Tamizado y curva", sub = "planilla, D10 D30 D60, Cu, Cc y franja", sis = { "lab", "kg", "ing" },
  ayuda = "Llene solo los tamices que usó (escriba 0 si no retuvo nada). El fondo se escribe aparte.",
  campos = { { id = "op", etq = "Datos por tamiz", tipo = "opcion", ops = { "Masa retenida", "% que pasa" } },
    { id = "fr", etq = "Franja", tipo = "opcion", ops = F.ops },
    { id = "fondo", etq = "Masa en el fondo", dim = "masa", min = 0, si = function(c) return c.op == 1 end, def = 0 },
    { id = "ini", etq = "Masa antes de lavar", dim = "masa", pos = true, opc = true, si = function(c) return c.op == 1 end },
    { id = "frac", etq = "Porción fina ensayada", dim = "masa", pos = true, opc = true, si = function(c) return c.op == 1 end },
    { id = "ftot", etq = "Total que pasó el N°4", dim = "masa", pos = true, opc = true, si = function(c) return c.op == 1 and c.frac ~= nil end } },
  tablas = { { id = "t", tit = "Tamices", filas = F.nom, min = 2, que = "tamices", cols = {
    { id = "v", etq = "Retenido", etq2 = "% pasa", dim = "masa", opc = true }, { id = "mi", etq = "Mín. %", opc = true, si = propia }, { id = "ma", etq = "Máx. %", opc = true, si = propia } } } },
  ejemplos = {
    { nom = "Material de base, lavado por el N°200", c = { op = 1, fr = 5, fondo = 12, ini = 5200 },
      t = { t = { [3] = 0, [5] = 520, [6] = 610, [8] = 1040, [10] = 780, [12] = 690, [16] = 760, [22] = 460 } } },
    { nom = "Arena para concreto", c = { op = 1, fr = 12, fondo = 11 }, t = { t = { [8] = 0, [10] = 18, [11] = 92, [13] = 121, [15] = 135, [17] = 88, [20] = 41 } } },
    { nom = "Con material mayor a 3 pulgadas", c = { op = 1, fr = 1, fondo = 270 }, t = { t = { [1] = 900, [3] = 1400, [5] = 1600, [6] = 800, [8] = 1000, [10] = 900, [12] = 1100, [16] = 900, [22] = 600 } } } },
  calc = function(c, R, u, t)
    local p, filas, tot = {}, {}, nil
    local dat = {}
    for _, f in ipairs(t.t) do if f.v then dat[#dat + 1] = { mm = F.tam[f.i][2], v = f.v, nom = F.tam[f.i][1] } end end
    if #dat < 2 then return R:falta("Tamices: al menos 2 con dato") end
    if c.op == 1 then
      local suma, gr, fi = 0, 0, 0
      for _, d in ipairs(dat) do if d.mm >= 4.75 then gr = gr + d.v else fi = fi + d.v end end
      local k = 1
      if c.frac then
        if not c.ftot then return R:falta("Total que pasó el N°4") end
        k = c.ftot / c.frac
        R:paso("Tamizado fraccionado"); R:teo("Solo se tamizó una porción de lo que pasó el N°4: cada masa fina se multiplica por el factor.")
        R:form("factor = total que pasó el N°4/porción ensayada"); R:sus("factor = " .. N(c.ftot) .. "/" .. N(c.frac) .. " = " .. N(k))
        for _, d in ipairs(dat) do if d.mm < 4.75 then d.v = d.v * k end end
      end
      suma = gr + fi * k
      local fondo, lav = c.fondo * k, 0
      tot = suma + fondo
      if c.ini then
        local base = c.ini
        if base < tot * 0.9999 then return R:error("La masa seca inicial (" .. N(base) .. ") es menor que la suma tamizada (" .. N(tot) .. ")") end
        lav = base - tot; tot = base
        R:paso("Finos que se fueron en el lavado"); R:form("lavado = masa inicial − Σ retenidos − fondo")
        R:sus("lavado = " .. N(base) .. " − " .. N(suma) .. " − " .. N(fondo) .. " = " .. N(lav) .. " " .. u.masa)
      end
      if tot <= 0 then return R:error("La masa total es cero") end
      local ac = 0
      R:paso("Porcentajes"); R:form("% ret = masa/total·100     % pasa = 100 − % ret. acumulado")
      for i, d in ipairs(dat) do
        local q = d.v / tot * 100
        ac = ac + q
        p[i] = { d.mm, math.max(0, 100 - ac) }
        filas[i] = { d.nom, N(d.mm), N(d.v), r2(q), r2(ac), r2(math.max(0, 100 - ac)) }
        if i <= 2 or d.mm == 0.075 then R:sus(d.nom .. ": " .. N(d.v) .. "/" .. N(tot) .. "·100 = " .. r2(q) .. " %;  pasa " .. r2(100 - ac) .. " %") end
      end
      if c.ini then filas[#filas + 1] = { "Lavado", "", N(lav), r2(lav / tot * 100), "", "" } end
      filas[#filas + 1] = { "Fondo", "", N(fondo), r2(fondo / tot * 100), "100.00", "" }
      filas[#filas + 1] = { "Total", "", N(tot), "100.00", "", "" }
    else
      for i, d in ipairs(dat) do
        if d.v > 100 or i > 1 and d.v > dat[i - 1].v + 1e-9 then return R:error(d.nom .. ": el % que pasa no puede subir ni ser mayor que 100") end
        p[i] = { d.mm, d.v }; filas[i] = { d.nom, N(d.mm), r2(i == 1 and 100 - d.v or dat[i - 1].v - d.v), r2(100 - d.v), r2(d.v) }
      end
    end
    local cab = c.op == 1 and { "Tamiz", "mm", "Ret. " .. u.masa, "% ret", "% ac.", "% pasa" } or { "Tamiz", "mm", "% ret", "% ac.", "% pasa" }
    -- material mayor a 3": la clasificacion usa solo lo que pasa 3"
    local p3 = C.pasa(p, 75)
    if p3 and p3 < 99.995 and p3 > 0 then
      cab[#cab + 1] = "corr."
      local q = {}
      for i, d in ipairs(p) do
        if d[1] <= 75 then q[#q + 1] = { d[1], d[2] / p3 * 100 }; filas[i][#filas[i] + 1] = r2(d[2] / p3 * 100) end
      end
      R:paso('Material mayor a 3"'); R:teo("ASTM D2487 clasifica solo la parte que pasa el tamiz de 3 pulgadas; el % que pasa se corrige.")
      R:form('% corregido = % pasa/% que pasa 3"·100')
      local z = q[#q]; R:sus(tam(z[1]) .. ": " .. r2(z[2] * p3 / 100) .. "/" .. r2(p3) .. "·100 = " .. r2(z[2]) .. " %")
      p = q
      R.v.sobre = 100 - p3
    end
    R:seccion("Planilla"); R:tabla(cab, filas)
    if R.v.sobre then R:nota('Material mayor a 3": ' .. r2(R.v.sobre) .. " %. Lo que sigue usa la columna corregida.") end
    R:mtabla(cab, filas)
    local k = C.coef(p)
    local p4, p200 = C.pasa(p, 4.75), C.pasa(p, 0.075)
    if p4 and p200 then
      R:seccion("Fracciones"); R:dato("Grava", 100 - p4, "%", "de 3 pulgadas al N°4", 4); R:dato("Arena", p4 - p200, "%", "del N°4 al N°200", 4); R:dato("Finos", p200, "%", "pasa el N°200", 4)
      R:paso("Fracciones"); R:form("grava = 100 − P4     arena = P4 − P200     finos = P200")
      R:sus("grava = " .. r2(100 - p4) .. " %   arena = " .. r2(p4) .. " − " .. r2(p200) .. " = " .. r2(p4 - p200) .. " %   finos = " .. r2(p200) .. " %")
    end
    coeficientes(R, p, k)
    -- tamano maximo, nominal y modulo de finura
    local tm, tmn
    for i = #p, 1, -1 do if p[i][2] >= 99.995 then tm = p[i][1] break end end
    for i = 1, #p do if 100 - p[i][2] > 10 then tmn = p[i - 1] and p[i - 1][1] break end end
    R:seccion("Tamaños y módulo de finura")
    if tm then R:dato("TM", tam(tm), "", "tamaño máximo: pasa el 100 %") end
    if tmn then R:dato("TMN", tam(tmn), "", "nominal: un tamiz mayor que el primero que retiene más de 10 %") end
    local mf, det = 0, {}
    for _, d in ipairs({ 75, 37.5, 19, 9.5, 4.75, 2.36, 1.18, 0.6, 0.3, 0.15 }) do
      local v = C.pasa(p, d)
      if not v then mf = nil break end
      mf = mf + (100 - v) / 100
      if v < 99.995 then det[#det + 1] = N(100 - v, 4) end
    end
    if mf then R:dato("MF", mf, "", "módulo de finura", 4); R:paso("Módulo de finura"); R:form('MF = Σ % ret. acumulado (3" a N°100, serie normal)/100')
      R:sus("MF = (" .. table.concat(det, " + ") .. ")/100 = " .. N(mf, 4)) else R:revisar(nil, "Módulo de finura: la curva no llega al N°100 o al tamaño máximo") end
    local fr = F.get(c.fr, t.t)
    if c.fr == 2 and not fr then R:revisar(nil, "Franja propia: escriba mín. y máx. en al menos un tamiz") end
    local ok
    if fr then ok = revisar_franja(R, p, fr); if fr.mf and mf then R:revisar(mf >= 2.3 and mf <= 3.1, "Módulo de finura entre 2.3 y 3.1") end end
    R.graf[1] = curva_graf(p, k, fr)
    for a, b in pairs({ P4 = p4, P10 = C.pasa(p, 2), P40 = C.pasa(p, 0.425), P200 = p200, cu = k.cu, cc = k.cc, d10 = k.d10, d30 = k.d30, d60 = k.d60, mf = mf }) do R.v[a] = b end
    R.v.p = p
    R.titular = fr and (ok and "Cumple " or ok == false and "No cumple " or "Sin evaluar: ") .. fr.nom or k.cu and "Cu = " .. N(k.cu, 3) .. (k.cc and "   Cc = " .. N(k.cc, 3) or "")
  end }

-- ------------------------------------------------------------ mezcla
-- region factible: a·x1 + b·x2 <= c con x3 = 1 - x1 - x2; con dos materiales x2 = 1 - x1
local function vertices(H)
  local V = {}
  local function dentro(x, y) for _, h in ipairs(H) do if h[1] * x + h[2] * y > h[3] + 1e-7 then return false end end return true end
  for i = 1, #H do for j = i + 1, #H do
    local a, b = H[i], H[j]
    local d = a[1] * b[2] - a[2] * b[1]
    if math.abs(d) > 1e-9 then
      local x, y = (a[3] * b[2] - a[2] * b[3]) / d, (a[1] * b[3] - a[3] * b[1]) / d
      if dentro(x, y) then V[#V + 1] = { x, y } end
    end
  end end
  return V
end
local tres = function(c) return c.n == 2 end
local con_costo = function(c) return c.costo == 2 end
L[2] = { id = "GR5", nom = "Mezcla de materiales", sub = "2 o 3 fuentes para cumplir una franja", sis = { "lab" },
  ayuda = "Escriba el % que pasa de cada material en los tamices de la franja.",
  campos = { { id = "n", etq = "Materiales", tipo = "opcion", ops = { "Dos (A y B)", "Tres (A, B y C)" } },
    { id = "fr", etq = "Franja", tipo = "opcion", def = 3, ops = F.ops },
    { id = "costo", etq = "Buscar", tipo = "opcion", ops = { "Centro de la franja", "Costo mínimo" } },
    { id = "ca", etq = "Costo de A por t", min = 0, si = con_costo }, { id = "cb", etq = "Costo de B por t", min = 0, si = con_costo },
    { id = "cc", etq = "Costo de C por t", min = 0, si = function(c) return c.n == 2 and c.costo == 2 end } },
  tablas = { { id = "t", tit = "% que pasa", filas = F.nom, min = 2, que = "tamices", cols = { { id = "a", etq = "A", opc = true }, { id = "b", etq = "B", opc = true },
    { id = "c", etq = "C", opc = true, si = tres }, { id = "mi", etq = "Mín.", opc = true, si = propia }, { id = "ma", etq = "Máx.", opc = true, si = propia } } } },
  ejemplos = {
    { nom = "Dos fuentes para base C", c = { n = 1, fr = 5, costo = 2, ca = 9500, cb = 6200 }, t = { t = { [3] = { 100, 100 }, [5] = { 78, 100 }, [6] = { 62, 100 }, [8] = { 38, 92 }, [10] = { 24, 78 }, [22] = { 2, 11 } } } },
    { nom = "Tres fuentes para base D", c = { n = 2, fr = 6, costo = 1 }, t = { t = { [5] = { 100, 100, 100 }, [6] = { 80, 100, 100 }, [8] = { 35, 88, 100 }, [10] = { 12, 60, 98 }, [16] = { 4, 18, 55 }, [22] = { 1, 5, 14 } } } } },
  calc = function(c, R, u, t)
    local fr = F.get(c.fr, t.t)
    if not fr then return R:falta("una franja (elija una del catálogo o escriba mín. y máx.)") end
    local nm = c.n + 1
    local L3 = { "A", "B", "C" }
    local pm = { {}, {}, {} }
    for _, f in ipairs(t.t) do
      for k, id in ipairs({ "a", "b", "c" }) do
        if k <= nm and f[id] then
          if f[id] > 100 then return R:error(F.tam[f.i][1] .. ": % que pasa mayor que 100") end
          pm[k][#pm[k] + 1] = { F.tam[f.i][2], f[id] }
        end
      end
    end
    for k = 1, nm do if #pm[k] < 2 then return R:falta("curva del material " .. L3[k]) end end
    local H, usados = { { -1, 0, 0 }, { 0, -1, 0 }, { 1, 1, 1 } }, {}
    if nm == 2 then H[3] = { 1, 1, 1 }; H[4] = { -1, -1, -1 } end
    for _, l in ipairs(fr.lim) do
      local P = {}
      for k = 1, nm do P[k] = C.pasa(pm[k], l[1]) end
      if not (P[1] and P[2] and (nm == 2 or P[3])) then return R:falta("% que pasa " .. tam(l[1]) .. " en todos los materiales (lo pide la franja)") end
      usados[#usados + 1] = { l[1], P, l }
      local z = P[3] or 0
      if nm == 3 then
        H[#H + 1] = { P[1] - z, P[2] - z, l[3] - z }; H[#H + 1] = { z - P[1], z - P[2], z - l[2] }
      else H[#H + 1] = { P[1], P[2], l[3] }; H[#H + 1] = { -P[1], -P[2], -l[2] } end
    end
    local V = vertices(H)
    local x
    local costo = c.costo == 2 and { c.ca, c.cb, c.cc or 0 }
    R:paso("Condiciones"); R:teo("En cada tamiz, la mezcla debe quedar entre el mínimo y el máximo de la franja; las proporciones suman 1.")
    R:form(nm == 2 and "mín ≤ a·PA + b·PB ≤ máx     a + b = 1" or "mín ≤ a·PA + b·PB + c·PC ≤ máx     a + b + c = 1")
    for _, q in ipairs(usados) do R:sus(tam(q[1]) .. ": " .. N(q[3][2]) .. " ≤ " .. N(q[2][1]) .. "a + " .. N(q[2][2]) .. "b" .. (nm == 3 and " + " .. N(q[2][3]) .. "c" or "") .. " ≤ " .. N(q[3][3])) end
    R:seccion("Proporciones")
    local ok = #V > 0
    local mn, mx = { 1, 1, 1 }, { 0, 0, 0 }
    if ok then
      local mejor, sx, sy = 1 / 0, 0, 0
      for _, v in ipairs(V) do
        local q = { v[1], v[2], 1 - v[1] - v[2] }
        for k = 1, 3 do mn[k] = math.min(mn[k], q[k]); mx[k] = math.max(mx[k], q[k]) end
        sx, sy = sx + v[1] / #V, sy + v[2] / #V
        if costo then local z = q[1] * costo[1] + q[2] * costo[2] + (nm == 3 and q[3] * costo[3] or 0); if z < mejor - 1e-9 then mejor, x = z, q end end
      end
      if not costo then
        if nm == 2 then x = { (mn[1] + mx[1]) / 2, (mn[2] + mx[2]) / 2, 0 } else x = { sx, sy, 1 - sx - sy } end
      end
      R:paso("Región posible")
      for k = 1, nm do R:sus(L3[k] .. ": de " .. N(mn[k] * 100, 4) .. " a " .. N(mx[k] * 100, 4) .. " %") end
      R:teo(costo and "El costo mínimo siempre cae en un vértice de la región posible." or nm == 2 and "Se toma el punto medio del rango." or "Se toma el promedio de los vértices de la región.")
    else
      -- sin solucion: la mezcla que menos se sale de la franja (paso de 1 %)
      local mejor = 1 / 0
      for i = 0, 100 do for j = (nm == 2 and 100 - i or 0), 100 - i do
        local q, z = { i / 100, j / 100, (100 - i - j) / 100 }, 0
        for _, w in ipairs(usados) do
          local v = q[1] * w[2][1] + q[2] * w[2][2] + (w[2][3] and q[3] * w[2][3] or 0)
          z = z + math.max(0, w[3][2] - v, v - w[3][3]) ^ 2
        end
        if z < mejor then mejor, x = z, q end
      end end
      R:paso("Sin solución exacta"); R:teo("Ninguna proporción cumple todos los tamices. Se da la que menos se sale (suma de cuadrados, paso de 1 %).")
    end
    for k = 1, nm do R:dato(L3[k], math.max(0, x[k]) * 100, "%", ok and "posible de " .. N(mn[k] * 100, 4) .. " a " .. N(mx[k] * 100, 4) .. " %" or "la que menos se sale", 4) end
    if costo then R:dato("Costo", x[1] * costo[1] + x[2] * costo[2] + (nm == 3 and x[3] * costo[3] or 0), "por t", ok and "mínimo dentro de la región posible" or "") end
    R:revisar(ok, "Existe una mezcla que cumple toda la franja")
    -- curva de la mezcla en todos los tamices donde se conocen los materiales
    local p, hechos = {}, {}
    for _, q in ipairs(F.tam) do
      local dato
      for k = 1, nm do for _, z in ipairs(pm[k]) do if z[1] == q[2] then dato = true end end end
      if dato then
        local v = 0
        for k = 1, nm do local z = C.pasa(pm[k], q[2]); v = v and z and v + x[k] * z end
        if v then p[#p + 1] = { q[2], v } end
      end
    end
    local filas = revisar_franja(R, p, fr)
    local z = usados[#usados]
    R:sus(tam(z[1]) .. ": " .. N(x[1], 4) .. "·" .. N(z[2][1]) .. " + " .. N(x[2], 4) .. "·" .. N(z[2][2]) .. (nm == 3 and " + " .. N(x[3], 4) .. "·" .. N(z[2][3]) or "") .. " = " .. r2(C.pasa(p, z[1])) .. " %")
    local k = C.coef(p)
    coeficientes(R, p, k)
    local ot, cols = {}, { "gris", "cafe", "morado" }
    for i = 1, nm do
      local s = { col = cols[i], puntos = true, nom = L3[i], pts = {} }
      for _, q in ipairs(pm[i]) do s.pts[#s.pts + 1] = q[1]; s.pts[#s.pts + 1] = q[2] end
      ot[i] = s
    end
    k.d10, k.d30, k.d60 = nil, nil, nil
    R.graf[1] = curva_graf(p, k, fr, ot)
    R.v.x, R.v.ok = x, ok
    R.titular = (ok and "" or "No cumple. ") .. "A " .. N(x[1] * 100, 3) .. " %   B " .. N(x[2] * 100, 3) .. " %" .. (nm == 3 and "   C " .. N(x[3] * 100, 3) .. " %" or "")
  end }
return L
