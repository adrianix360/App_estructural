-- core/metodo.lua - Métodos del curso con sus tablas: gradiente (matrices), Hardy Cross y Cornish (carga de los nudos).
-- Devuelven hojas { { nombre, bloques } } para ui/visor.
local F = require("core.fluido")
local M = require("core.mate")
local R = require("core.red")
local U = require("ui.unidades")
local X = {}
local abs, max, min, sqrt, pi, floor = math.abs, math.max, math.min, math.sqrt, math.pi, math.floor
local function n(v, s) return U.num(v, s or 5) end
local function q(v) return U.n("caudal", v, 5) end
local function l(v) return U.n("long", v, 6) end
local function eq() return " (" .. U.et("caudal") .. ")" end
local function el() return " (" .. U.et("long") .. ")" end

local LEYT = {
  "hf = f·(L/D)·V²/2g = 8·f·L·Q²/(π²·g·D^5), f de Colebrook-White: 1/√f = -2·log(ε/(3.7·D) + 2.51/(Re·√f))",
  "hf = 8·f·L·Q²/(π²·g·D^5), f de Swamee-Jain: f = 0.25/[log(ε/(3.7·D) + 5.74/Re^0.9)]²",
  "hf = 8·f·L·Q²/(π²·g·D^5), f de Haaland: 1/√f = -1.8·log[(ε/(3.7·D))^1.11 + 6.9/Re]",
  "hf = 8·f·L·Q²/(π²·g·D^5), con f conocido",
  "Hazen-Williams: hf = 10.674·L·Q^1.852/(C^1.852·D^4.871), en m y m³/s",
  "Manning: hf = 10.294·n²·L·Q²/D^5.333, en m y m³/s",
}
X.LEYT = LEYT
function X.coef(m) return ({ "ε", "ε", "ε", "f", "C", "n" })[m.op.ley] end
function X.valcoef(m, t) local c = ({ "e", "e", "e", "f", "C", "n" })[m.op.ley]; return c == "e" and U.n("rug", t.e, 5) or n(t[c]) end
function X.datos(m)
  local B = { { t = "Datos del sistema" }, LEYT[m.op.ley] .. "." }
  local ag = F.agua(m.op.T)
  B[#B + 1] = "Agua a " .. n(m.op.T) .. " °C: ν = " .. n(ag.nu, 4) .. " m²/s, γ = " .. n(ag.gam, 5) .. " kN/m³. g = 9.81 m/s²."
  local f = {}
  for _, o in ipairs(m.nudos) do
    local ti = ({ N = "nudo", T = "tanque", P = "presurizado", L = "nivel libre", R = "rompe presión", D = "descarga" })[o.t]
    f[#f + 1] = { o.nom, ti, l(o.z), R.FIJO[o.t] and l(R.carga_fija(o, ag.gam)) or "?", (o.t == "N" or o.t == "L") and q(o.q) or "-" }
  end
  B[#B + 1] = { cab = { "Nudo", "Tipo", "z" .. el(), "H" .. el(), "Consumo" .. eq() }, filas = f }
  f = {}
  for _, t in ipairs(m.tramos) do
    if t.t == "tubo" then f[#f + 1] = { t.nom, m.nudos[t.i].nom .. "-" .. m.nudos[t.j].nom, l(t.L), U.n("diam", t.D, 5), X.valcoef(m, t), n(t.K) } end
  end
  local ec = X.coef(m) .. (m.op.ley <= 3 and " (" .. U.et("rug") .. ")" or "")
  if #f > 0 then B[#B + 1] = { cab = { "Tubo", "De-a", "L" .. el(), "D (" .. U.et("diam") .. ")", ec, "ΣK" }, filas = f } end
  for k, t in ipairs(m.tramos) do
    if t.t == "bomba" then
      if t.mod == 1 then local c = R.curva(t); B[#B + 1] = "Bomba " .. t.nom .. ": H = " .. n(c[1]) .. (c[2] ~= 0 and " + (" .. n(c[2]) .. ")·Q" or "") .. " + (" .. n(c[3]) .. ")·Q², en m y m³/s, por unidad."
      elseif t.mod == 2 then B[#B + 1] = "Bomba " .. t.nom .. ": potencia " .. U.t("pot", t.P) .. ", eficiencia " .. n(100 * t.eta) .. "%; H = η·P/(γ·Q)."
      else B[#B + 1] = "Bomba " .. t.nom .. ": altura fija " .. U.t("long", t.Hb) .. "." end
    elseif t.t == "turbina" then B[#B + 1] = "Turbina " .. t.nom .. (t.mod == 1 and ": potencia al eje " .. U.t("pot", t.P) .. ", eficiencia " .. n(100 * t.eta) .. "%." or ": carga " .. U.t("long", t.Ht) .. ".")
    elseif t.t == "valvula" then B[#B + 1] = "Válvula " .. t.nom .. ": " .. X.VAL[t.tv]:lower() .. ", K = " .. n(t.K) .. (t.tv == 3 and ", presión fijada " .. U.t("pres", t.p) or t.tv == 4 and ", caudal fijado " .. U.t("caudal", t.Q) or "") .. "." end
  end
  return B
end
X.VAL = { "Con pérdida K", "Antirretorno", "Reductora de presión", "Control de caudal" }

function X.resultados(m, s)
  local f, B = {}, { { t = "Resultados" } }
  for k, t in ipairs(m.tramos) do local r = s.t[k]; f[#f + 1] = { R.nom_t(m, k), m.nudos[t.i].nom .. "-" .. m.nudos[t.j].nom, q(r.Q), r.V and U.n("vel", r.V, 4) or "-", l(r.h) } end
  B[2] = { cab = { "Tramo", "De-a", "Q" .. eq(), "V (" .. U.et("vel") .. ")", "h" .. el() }, filas = f }
  f = {}
  for i, o in ipairs(m.nudos) do f[#f + 1] = { o.nom, l(o.z), l(s.H[i]), U.n("pres", s.p[i], 5), q(s.Qn[i]) } end
  B[3] = { cab = { "Nudo", "z" .. el(), "H" .. el(), "p (" .. U.et("pres") .. ")", "Q que llega" .. eq() }, filas = f }
  B[4] = "Q negativo: va del segundo nudo al primero."
  return B
end

-- ------------------------------------------------------------ gradiente hidráulico
function X.gradiente(m, s0, paso)
  local hist = {}
  local s, e = R.resolver(m, paso, nil, hist)
  if not s then return nil, e end
  local H = { { "Sistema", X.datos(m) } }
  local li, fi = {}, {}
  for i, o in ipairs(m.nudos) do if s.ids[i] then li[#li + 1] = i else fi[#fi + 1] = i end end
  local lt, des, act, nk = {}, {}, {}, #m.tramos               -- tramos y descargas como filas
  for k, t in ipairs(m.tramos) do if not t.cer then lt[#lt + 1] = k; des[k] = R.nom_t(m, k) end end
  for i, o in ipairs(m.nudos) do if o.t == "D" then nk = nk + 1; lt[#lt + 1] = nk; des[nk] = "Descarga " .. o.nom; act[nk] = i end end
  local function ext(k) if act[k] then return act[k], nil end; return m.tramos[k].i, m.tramos[k].j end
  local cN, cF, rT, A12, A10 = {}, {}, {}, {}, {}
  for j, i in ipairs(li) do cN[j] = "H" .. m.nudos[i].nom end
  for j, i in ipairs(fi) do cF[j] = "H" .. m.nudos[i].nom end
  for _, i in ipairs(act) do end
  for k, i in pairs(act) do cF[#cF + 1] = "z" .. m.nudos[i].nom end
  local col = {}; do local c = #fi; for k in pairs(act) do c = c + 1; col[k] = c end end
  for r, k in ipairs(lt) do
    rT[r] = des[k]
    local i, j = ext(k)
    A12[r], A10[r] = {}, {}
    for c, nd in ipairs(li) do A12[r][c] = nd == i and -1 or nd == j and 1 or 0 end
    for c = 1, #cF do A10[r][c] = 0 end
    for c, nd in ipairs(fi) do A10[r][c] = nd == i and -1 or nd == j and 1 or 0 end
    if col[k] then A10[r][col[k]] = 1 end
  end
  if #li == 0 then return nil, { msg = "Todos los nudos tienen carga conocida: no hay matriz que armar. Vea el procedimiento." } end
  local B = { { t = "Método del gradiente (Todini y Pilati)" }, "Incógnitas: el caudal de cada tramo y la carga H de cada nudo sin nivel fijo.",
    "Energía en cada tramo: h(Q) = Hi - Hj. Continuidad en cada nudo: ΣQ que entra - ΣQ que sale = q.", "En forma de matrices: A11·Q + A12·H = -A10·H0,   A21·Q = q,   con A21 = A12 transpuesta.",
    "A11 es diagonal, con h/Q de cada tramo. D es diagonal, con la derivada D = dh/dQ (si h = r·Q^n, D = n·h/Q).",
    "En cada iteración:   H = -(A21·D⁻¹·A12)⁻¹·[q - A21·(Q - D⁻¹·h) + A21·D⁻¹·A10·H0]", "y después:   Q nuevo = Q - (h + A12·H + A10·H0)/D",
    { t = "Conectividad de los nudos sin nivel fijo, A12" }, "-1: el tramo sale del nudo. +1: llega a él.", { mat = A12, f = rT, c = cN, nom = "A12" },
    { t = "Conectividad de los niveles conocidos, A10" }, #cF > 0 and { mat = A10, f = rT, c = cF, nom = "A10" } or "No hay." }
  local h0 = {}
  for _, i in ipairs(fi) do h0[#h0 + 1] = { "H" .. m.nudos[i].nom, l(s.H[i]) } end
  for k, i in pairs(act) do h0[#h0 + 1] = { "z" .. m.nudos[i].nom, l(m.nudos[i].z) } end
  B[#B + 1] = { cab = { "H0", "Nivel" .. el() }, filas = h0 }
  local qq = {}
  for j, i in ipairs(li) do qq[j] = { m.nudos[i].nom, q(s.q[i]) } end
  B[#B + 1] = { cab = { "Nudo", "q" .. eq() }, filas = qq }
  B[#B + 1] = "Caudales de partida: los que dan V = " .. U.t("vel", m.op.v0 or 1) .. " en cada tubo, y el nominal en las bombas."
  H[2] = { "Matrices", B }
  local res = {}
  for it, g in ipairs(hist) do
    B = { { t = "Iteración " .. it } }
    local f, f2 = {}, {}
    for _, k in ipairs(lt) do
      local r = g.t[k]
      if r.h then f[#f + 1] = { des[k], q(r.Q), l(r.h), n(abs(r.Q) > 0 and r.h / r.Q or 0), n(r.g), n(1 / r.g) }
      else f[#f + 1] = { des[k], "-", "-", "-", "-", "válvula" } end
      f2[#f2 + 1] = { des[k], r.Q and q(r.Q) or "-", q(r.Q1), r.Q and q(r.Q1 - r.Q) or "-" }
    end
    B[#B + 1] = "1. Coeficientes con los caudales de partida. h/Q, D y 1/D van en m y m³/s."
    B[#B + 1] = { cab = { "Tramo", "Q" .. eq(), "h" .. el(), "h/Q", "D", "1/D" }, filas = f }
    B[#B + 1] = "2. Sistema de ecuaciones [A]·[H] = [F], con A = A21·D⁻¹·A12 (en m²/s) y F en m³/s:"
    local A, c = {}, {}
    for i = 1, #li do A[i] = {}; for j = 1, #li do A[i][j] = g.A[i][j] end; A[i][#li + 1] = g.b[i]; c[i] = cN[i] end
    c[#li + 1] = "F"
    B[#B + 1] = { mat = A, f = cN, c = c, nom = "A | F" }
    B[#B + 1] = "3. Cargas halladas y caudales corregidos:"
    local fh = {}
    for j, i in ipairs(li) do fh[j] = { m.nudos[i].nom, it > 1 and l(g.H0[i]) or "-", l(g.H1[i]) } end
    B[#B + 1] = { cab = { "Nudo", "H anterior", "H nueva" .. el() }, filas = fh }
    B[#B + 1] = { cab = { "Tramo", "Q" .. eq(), "Q nuevo", "ΔQ" }, filas = f2 }
    B[#B + 1] = "4. Continuidad en los nudos, con los caudales nuevos:"
    local fc = {}
    for j, i in ipairs(li) do
      local s1 = 0
      for _, k in ipairs(lt) do local a, b = ext(k); if a == i then s1 = s1 - g.t[k].Q1 end; if b == i then s1 = s1 + g.t[k].Q1 end end
      fc[j] = { m.nudos[i].nom, q(s1), q(s.q[i]), n(abs(s1 - s.q[i]) < 1e-7 and 0 or U.val("caudal", s1 - s.q[i]), 2) }
    end
    B[#B + 1] = { cab = { "Nudo", "ΣQ", "q", "Error" }, filas = fc }
    B[#B + 1] = "5. Criterio: Σ|ΔQ|/Σ|Q| = " .. n(g.cr, 3) .. (g.cr < 1e-3 and "; ya es menor que 0.001." or "; sigue otra iteración.")
    H[#H + 1] = { "Iteración " .. it, B }
    res[it] = { it, n(g.cr, 3) }
    for j, i in ipairs(li) do res[it][j + 2] = l(g.H1[i]) end
  end
  local cab = { "It.", "Criterio" }
  for j, i in ipairs(li) do cab[j + 2] = "H " .. m.nudos[i].nom end
  H[#H + 1] = { "Resumen", { { t = "Resumen de las iteraciones" }, { cab = cab, filas = res }, "La app sigue hasta un error de 1e-10; a mano basta con 0.001." } }
  H[#H + 1] = { "Resultados", X.resultados(m, s) }
  return H
end

-- ------------------------------------------------------------ Hardy Cross y Cornish: leyes por tramo
local function leyes(m)
  local ag, ley = F.agua(m.op.T), m.op.ley
  local L, em = {}, {}
  for i, o in ipairs(m.nudos) do
    if o.t == "D" then
      local c = 0
      for k, t in ipairs(m.tramos) do if not t.cer and (t.i == i or t.j == i) then c = c + 1; em[k] = { i, o } end end
      if c ~= 1 or o.q ~= 0 then return nil, { msg = "Este método admite un solo tubo por descarga." } end
    end
  end
  for k, t in ipairs(m.tramos) do
    if not t.cer then
      if t.t == "valvula" and t.tv > 1 or t.t == "turbina" and t.mod == 1 or t.t == "bomba" and t.mod == 2 then return nil, { msg = R.nom_t(m, k) .. ": este método paso a paso admite tubos, bombas con curva y válvulas con K. Use el del gradiente." } end
      if t.t == "bomba" then t.cv = t.mod == 1 and R.curva(t) or nil end
      local e, ce = em[k], 0
      if e then local o = e[2]; ce = (o.d or 0) > 0 and F.kv(o.d) / o.cd ^ 2 or F.kv(t.D or 0.1) end
      L[k] = { i = t.i, j = t.j, k = k, f = function(Q)
        local h, g
        if t.t == "tubo" then h, g = F.tubo(t, Q, ley, ag.nu)
        elseif t.t == "bomba" then local a, b = R.bomba(t, Q, ag.gam); h, g = -a, -b
        elseif t.t == "turbina" then h, g = t.Ht, 0
        else local c = t.K * F.kv(t.D); h, g = c * Q * abs(Q), 2 * c * abs(Q) end
        return h + ce * Q * abs(Q), max(g + 2 * ce * abs(Q), 1e-6)
      end }
    end
  end
  local H = {}
  for i, o in ipairs(m.nudos) do if R.FIJO[o.t] then H[i] = R.carga_fija(o, ag.gam) elseif o.t == "D" then H[i] = o.z end end
  local d = {}
  for i, o in ipairs(m.nudos) do d[i] = H[i] and 0 or o.q or 0 end
  for _, t in ipairs(m.tramos) do if not t.cer and (t.qr or 0) ~= 0 then d[t.j] = d[t.j] + t.qr end end
  return L, H, d
end

local function redondea(v) if v == 0 then return 0 end; local p = 10 ^ floor(M.log10(abs(v))); return floor(v / p * 2 + 0.5) / 2 * p end

function X.hardy(m, s)
  local L, H, d = leyes(m)
  if not L then return nil, H end
  local nn = #m.nudos
  -- árbol desde los niveles conocidos; los tramos que sobran cierran los lazos
  local padre, orden, vis = {}, {}, {}
  for i = 1, nn do if H[i] then vis[i] = true; orden[#orden + 1] = i end end
  local arbol, p = {}, 1
  while orden[p] do
    local a = orden[p]; p = p + 1
    for k = 1, #m.tramos do
      local t = L[k]
      if t then
        local o, sg
        if t.i == a then o, sg = t.j, 1 elseif t.j == a then o, sg = t.i, -1 end
        if o and not vis[o] then vis[o] = true; padre[o] = { a, k, sg }; arbol[k] = true; orden[#orden + 1] = o end
      end
    end
  end
  local Q, lazos = {}, {}
  for k = 1, #m.tramos do
    if L[k] then
      local t = m.tramos[k]
      if not arbol[k] then
        Q[k] = t.t == "bomba" and t.mod == 1 and (#t.pt == 1 and t.pt[1][1] or t.pt[math.ceil(#t.pt / 2)][1]) * t.np or redondea(pi * (t.D or 0.2) ^ 2 / 4 * 0.5)
        if s and s.t[k].Q < 0 then Q[k] = -Q[k] end
      end
    end
  end
  local acu = {}
  for i = 1, nn do acu[i] = d[i] end
  for k = 1, #m.tramos do if L[k] and not arbol[k] then acu[L[k].i] = acu[L[k].i] + Q[k]; acu[L[k].j] = acu[L[k].j] - Q[k] end end
  for z = #orden, 1, -1 do local i = orden[z]; local r = padre[i]; if r then Q[r[2]] = r[3] * acu[i]; acu[r[1]] = acu[r[1]] + acu[i] end end
  for k = 1, #m.tramos do
    if L[k] and not arbol[k] then
      local en, ord = {}, {}
      local function sube(i, sg) while padre[i] do local r = padre[i]; if not en[r[2]] then ord[#ord + 1] = r[2] end; en[r[2]] = (en[r[2]] or 0) + sg * r[3]; i = r[1] end return i end
      ord[1] = k; en[k] = 1
      local a, b = sube(L[k].i, 1), sube(L[k].j, -1)
      local z = { dH = (H[a] or 0) - (H[b] or 0), a = a, b = b }
      for _, c in ipairs(ord) do if en[c] ~= 0 then z[#z + 1] = { c, en[c] } end end
      lazos[#lazos + 1] = z
    end
  end
  local S = { { "Sistema", X.datos(m) } }
  local B = { { t = "Método de Hardy Cross" }, "Se suponen caudales que cumplen la continuidad en los nudos y se corrige lazo por lazo:",
    "ΔQ = -(Σh - ΔH)/Σ|dh/dQ|, y si h = r·Q^n, dh/dQ = n·h/Q.", "ΔH es la diferencia de nivel entre los dos extremos conocidos del lazo; es 0 en un lazo cerrado." }
  local f = {}
  for k = 1, #m.tramos do if L[k] then f[#f + 1] = { R.nom_t(m, k), m.nudos[L[k].i].nom .. "-" .. m.nudos[L[k].j].nom, q(Q[k]) } end end
  B[#B + 1] = { cab = { "Tramo", "De-a", "Q supuesto" .. eq() }, filas = f }
  for i, z in ipairs(lazos) do
    local t = {}
    for _, c in ipairs(z) do t[#t + 1] = (c[2] > 0 and "+" or "-") .. m.tramos[c[1]].nom end
    B[#B + 1] = "Lazo " .. i .. ": " .. table.concat(t, ", ") .. (z.a ~= z.b and ". Va de " .. m.nudos[z.a].nom .. " a " .. m.nudos[z.b].nom .. ", ΔH = " .. U.t("long", z.dH, 6) .. "." or ". Cerrado, ΔH = 0.")
  end
  if #lazos == 0 then B[#B + 1] = "La red no tiene lazos: la continuidad da los caudales de una vez." end
  S[2] = { "Lazos", B }
  local conv, resu = #lazos == 0, {}
  for it = 1, 300 do
    if conv then break end
    local mx = 0
    B = { { t = "Iteración " .. it } }
    local fila = { it }
    for i, z in ipairs(lazos) do
      local sh, sg, f3 = 0, 0, {}
      for _, c in ipairs(z) do
        local h, g = L[c[1]].f(Q[c[1]])
        sh, sg = sh + c[2] * h, sg + g
        f3[#f3 + 1] = { m.tramos[c[1]].nom, q(c[2] * Q[c[1]]), l(c[2] * h), n(g) }
      end
      local dq = -(sh - z.dH) / sg
      if it > 60 then dq = dq * 0.6 end
      for j, c in ipairs(z) do Q[c[1]] = Q[c[1]] + c[2] * dq; f3[j][5] = q(c[2] * Q[c[1]]) end
      mx = max(mx, abs(dq))
      if it <= 12 then
        B[#B + 1] = "Lazo " .. i .. " (signos según su recorrido):"
        B[#B + 1] = { cab = { "Tramo", "Q" .. eq(), "h" .. el(), "dh/dQ", "Q corregido" }, filas = f3 }
        B[#B + 1] = "Σh = " .. l(sh) .. ", ΔH = " .. l(z.dH) .. ", Σ dh/dQ = " .. n(sg) .. ". ΔQ = " .. q(dq) .. " " .. U.et("caudal") .. "."
      end
      fila[#fila + 1] = q(dq)
    end
    if it <= 12 then S[#S + 1] = { "It. " .. it, B } end
    resu[it] = fila
    if mx ~= mx then return nil, { msg = "Hardy Cross no converge en este sistema. Use el método del gradiente." } end
    if mx < 1e-7 then conv = true end
  end
  if not conv then return nil, { msg = "Hardy Cross no converge en 300 iteraciones. Use el método del gradiente." } end
  if #lazos > 0 then
    local cab = { "It." }
    for i = 1, #lazos do cab[i + 1] = "ΔQ lazo " .. i end
    S[#S + 1] = { "Resumen", { { t = "Correcciones ΔQ" .. eq() }, { cab = cab, filas = resu }, #resu > 12 and "Se muestra el detalle de las primeras 12 iteraciones." or "" } }
  end
  if s then S[#S + 1] = { "Resultados", X.resultados(m, s) } end
  return S, Q
end

function X.cornish(m, s)
  local L, H, d = leyes(m)
  if not L then return nil, H end
  local lib, suma, c = {}, 0, 0
  for i = 1, #m.nudos do if H[i] then suma, c = suma + H[i], c + 1 else lib[#lib + 1] = i end end
  if #lib == 0 then return nil, { msg = "Todos los nudos tienen carga conocida: no hay nada que iterar." } end
  for z, i in ipairs(lib) do H[i] = suma / c - 0.01 * z end
  local Q = {}
  for k, t in pairs(L) do local b = m.tramos[k]; Q[k] = pi * (b.D or 0.2) ^ 2 / 4 end
  local function inv(k, dH)                                  -- Q tal que h(Q) = dH
    local t = L[k]
    if m.tramos[k].t == "bomba" then                         -- su curva solo vale con Q >= 0
      if -t.f(0) <= -dH then Q[k] = 0; return 0 end
      local a, b = 0, 0.01
      while t.f(b) < dH and b < 1e3 do b = 2 * b end
      for _ = 1, 60 do local c = (a + b) / 2; if t.f(c) < dH then a = c else b = c end end
      Q[k] = b
      return b
    end
    local v = abs(Q[k]) > 1e-9 and Q[k] or 1e-3
    if m.tramos[k].t == "tubo" and v * dH < 0 and (m.tramos[k].qr or 0) == 0 then v = -v end
    for _ = 1, 60 do local h, g = t.f(v); local e = (h - dH) / g; v = v - e; if abs(e) < 1e-10 then break end end
    Q[k] = v
    return v
  end
  local S = { { "Sistema", X.datos(m) } }
  local B = { { t = "Iteración de la carga de los nudos (Cornish)" }, "Se supone la carga H de cada nudo. Con ella, cada tramo lleva el Q que cumple h(Q) = Hi - Hj.",
    "En cada nudo se corrige ΔH = ΣQ/Σ(dQ/dh), con ΣQ = lo que entra - lo que sale - consumo. Si h = r·Q^n, dQ/dh = Q/(n·h).", "Se pasa al nudo siguiente con las cargas ya corregidas, hasta que ΣQ sea casi 0 en todos.",
    "Cargas de partida: el promedio de los niveles conocidos." }
  local cab, fil = { "It." }, {}
  for z, i in ipairs(lib) do cab[2 * z], cab[2 * z + 1] = "H " .. m.nudos[i].nom .. el(), "ΣQ " .. m.nudos[i].nom .. eq() end
  local conv, det = false, nil
  for it = 1, 400 do
    local mx, f = 0, { it }
    local dt = it == 1 and {} or nil
    for z, i in ipairs(lib) do
      local sq, sg = -d[i], 0
      for k = 1, #m.tramos do
        local t = L[k]
        if t and (t.i == i or t.j == i) then
          local v = inv(k, H[t.i] - H[t.j])
          local h, g = t.f(v)
          sq, sg = sq + (t.j == i and v or -v), sg + 1 / g
          if dt then dt[#dt + 1] = { m.nudos[i].nom, m.tramos[k].nom, l(H[t.i] - H[t.j]), q(t.j == i and v or -v), n(1 / g) } end
        end
      end
      f[2 * z], f[2 * z + 1] = l(H[i]), q(sq)
      local dh = sq / sg
      H[i] = H[i] + max(-100, min(100, dh))
      mx = max(mx, abs(sq))
    end
    if dt then det = dt end
    fil[it] = f
    if mx ~= mx then break end
    if mx < 1e-7 then conv = true; break end
  end
  if not conv then return nil, { msg = "La iteración de cargas no converge en este sistema. Use el método del gradiente." } end
  S[2] = { "Método", B }
  B[#B + 1] = { t = "Detalle de la primera iteración" }
  B[#B + 1] = { cab = { "Nudo", "Tramo", "Hi - Hj" .. el(), "Q al nudo" .. eq(), "dQ/dh" }, filas = det }
  S[3] = { "Iteraciones", { { t = "Corrección de las cargas" }, { cab = cab, filas = fil } } }
  if s then S[4] = { "Resultados", X.resultados(m, s) } end
  return S, H
end

-- ------------------------------------------------------------ procedimiento general
function X.procedimiento(m, s)
  local S = { { "Datos", X.datos(m) } }
  local B = { { t = "Pérdidas en cada tubo" }, LEYT[m.op.ley] .. ".", "Pérdidas locales: hL = ΣK·V²/2g. V = 4Q/(πD²), Re = V·D/ν." }
  for k, t in ipairs(m.tramos) do
    local r = s.t[k]
    if t.t == "tubo" and not t.cer then
      B[#B + 1] = { t = "Tubo " .. t.nom .. " (" .. m.nudos[t.i].nom .. "-" .. m.nudos[t.j].nom .. ")" }
      B[#B + 1] = "Q = " .. U.t("caudal", r.Q, 5) .. ((t.qr or 0) ~= 0 and " al inicio, con " .. U.t("caudal", t.qr) .. " de gasto en ruta" or "") .. "; V = " .. U.t("vel", r.V, 5) .. "; Re = " .. n(r.Re, 4) .. " (" .. F.regimen(r.Re) .. ")."
      if m.op.ley <= 4 then B[#B + 1] = (m.op.ley <= 3 and "ε/D = " .. n(t.e / t.D, 4) .. "; " or "") .. "f = " .. n(r.f, 5) .. "; hf = " .. n(r.f, 5) .. "·(" .. l(t.L) .. "/" .. l(t.D) .. ")·V²/2g = " .. U.t("long", r.hf, 5) .. "."
      else B[#B + 1] = "hf = " .. U.t("long", r.hf, 5) .. "; S = hf/L = " .. n(r.S, 4) .. "." end
      if t.K > 0 then
        local z = {}
        for _, a in ipairs(t.ac) do z[#z + 1] = ((a.n or 1) ~= 1 and n(a.n) .. "·" or "") .. n(a.K) .. " (" .. a.nom:lower() .. ")" end
        B[#B + 1] = "ΣK = " .. table.concat(z, " + ") .. " = " .. n(t.K) .. "; hL = " .. U.t("long", r.hm, 4) .. "."
      end
    elseif t.t == "bomba" and r.Q > 0 then
      B[#B + 1] = { t = "Bomba " .. t.nom }
      B[#B + 1] = "H = " .. U.t("long", r.Hb, 5) .. " con Q = " .. U.t("caudal", r.Q, 5) .. ". Potencia útil γ·Q·H = " .. U.t("pot", r.Ph) .. "; al eje, γ·Q·H/η = " .. U.t("pot", r.P) .. " con η = " .. n(100 * r.eta, 3) .. "%."
    elseif t.t == "turbina" and r.Q > 0 then
      B[#B + 1] = { t = "Turbina " .. t.nom }
      B[#B + 1] = "Toma " .. U.t("long", r.h, 5) .. " con Q = " .. U.t("caudal", r.Q, 5) .. ". Potencia al eje η·γ·Q·H = " .. U.t("pot", r.P) .. "."
    end
  end
  S[2] = { "Pérdidas", B }
  B = { { t = "Energía en cada tramo: Hi - Hj = h" } }
  local f = {}
  for k, t in ipairs(m.tramos) do if not t.cer then f[#f + 1] = { R.nom_t(m, k), l(s.H[t.i]), l(s.H[t.j]), l(s.t[k].h) } end end
  B[2] = { cab = { "Tramo", "Hi" .. el(), "Hj" .. el(), "h" .. el() }, filas = f }
  B[3] = { t = "Continuidad en los nudos" }
  for i, o in ipairs(m.nudos) do
    if s.ids[i] then
      local z = {}
      for k, t in ipairs(m.tramos) do
        if not t.cer and (t.i == i or t.j == i) then local v = s.t[k].Q - (t.j == i and t.qr or 0); if t.i == i then v = -v end; if abs(v) > 1e-12 then z[#z + 1] = (v >= 0 and "+ " or "- ") .. q(abs(v)) end end
      end
      B[#B + 1] = "Nudo " .. o.nom .. ": " .. table.concat(z, " ") .. " = " .. q(s.Qn[i]) .. (o.t == "D" and " (sale por la descarga)" or " = consumo") .. "."
    end
  end
  B[#B + 1] = { t = "Presión: p = γ·(H - z)" }
  f = {}
  for i, o in ipairs(m.nudos) do f[i] = { o.nom, l(s.H[i]), l(o.z), l(s.H[i] - o.z), U.n("pres", s.p[i], 5) } end
  B[#B + 1] = { cab = { "Nudo", "H" .. el(), "z" .. el(), "H - z", "p (" .. U.et("pres") .. ")" }, filas = f }
  S[3] = { "Comprobación", B }
  S[4] = { "Resultados", X.resultados(m, s) }
  return S
end
return X
