-- metodos/cercha.lua: base comun de los metodos de cerchas isostaticas (docs/memoria.md §16-§18).
-- No es un metodo (no va en METODOS). Fuerzas en unidades internas; N > 0 = traccion.
--
-- La cercha es una tabla propia, independiente del modelo (se puede copiar y cambiar):
--   cer = { nodos = { {x, y, px, py} },                      -- px, py: carga nodal equivalente
--           barras = { {id, ni, nj, L, c, s, di, dj} },      -- N en i = N + di, en j = N + dj
--           apoyos = { {nodo, dir = 1 (X) | 2 (Y), sim, resorte} },  -- una por reaccion
--           esc }                                            -- escala de fuerzas (ruido)
--   C.aplica(modelo, res) -> true | false, motivo
--   C.preparar(modelo, res, u) -> cer (ademas cer.u, cer.cargas = cargas de barra repartidas)
--   C.barra(nodos, ni, nj, id) -> barra nueva (para sustituirla)
--   C.fuerzas_nudo(cer, n) -> { {tipo = "N"|"R", i, cx, cy} }  (coseno y seno desde el nudo)
--   C.reacciones(cer) -> {[a] = R} | nil   (equilibrio global; solo con 3 reacciones)
--   C.progresivo(cer, {inicio = nudo}) -> pasos, quedan, N, R
--       paso = { nodo, incog = { {tipo, i} }, N = {[e] = v}, reac = {[a] = v} }
--       quedan = nudos con incognitas sin resolver (vacio si termino)
--   C.elegibles(cer, N, R) -> nudos con 1 o 2 incognitas no colineales
--   C.restante(cer, N, R) -> sis = { inc, filas = {nodo, k, t}, A, b, x } | nil  (completa N y R)
--   C.barras_cero(cer) -> { {barra, nodo, regla = 1|2|3} }
--   C.residuo(cer, n, N, R) -> sx, sy
-- Texto y capitulos: C.sim, C.valor, C.tc, C.ecuacion, C.extremos, C.cap_datos(cer),
-- C.cap_reacciones(cer), C.tabla_barras(B, cer, N).
local LG = require("core.largo")
local S = require("core.solver")
local Elem = require("core.elemento")
local LA = require("core.linalg")
local F = require("metodos.fuerzas")

local Fb = F.base
local num, par, limpio = Fb.num, Fb.par, Fb.limpio
local H, Pf, Ec, Tab = Fb.H, Fb.Pf, Fb.Ec, Fb.Tab

local abs, max, sqrt = math.abs, math.max, math.sqrt
local concat = table.concat

local C = {}
local COL = 1e-9 -- seno minimo entre dos direcciones para no ser colineales

---------------------------------------------------------------------- datos
function C.aplica(modelo, res)
  if not res or not res.clasif then return false, "Primero hay que poder resolver la estructura." end
  local eq, err = S.equilibrio(modelo)
  if not eq then return false, err.msg end
  for e = 1, eq.nb do
    local g = eq.geo[e]
    if not (g.ri and g.rj) then return false, "Solo para cerchas: hay barras sin rótulas." end
  end
  local g = res.clasif.grado
  if g > 0 then return false, "Hiperestática (grado " .. g .. "): el equilibrio no basta." end
  return true
end

function C.barra(nodos, ni, nj, id)
  local a, b = nodos[ni], nodos[nj]
  local dx, dy = b.x - a.x, b.y - a.y
  local L = sqrt(dx * dx + dy * dy)
  return { id = id, ni = ni, nj = nj, L = L, c = dx / L, s = dy / L, di = 0, dj = 0 }
end

function C.preparar(modelo, res, u)
  local cer = { nodos = {}, barras = {}, apoyos = {}, cargas = {}, u = u, temp = false, asent = false,
    momento = false }
  local esc = 1e-9
  for i, n in ipairs(modelo.nodos) do
    local c = n.carga or {}
    cer.nodos[i] = { x = n.x, y = n.y, px = c.fx or 0, py = c.fy or 0 }
    if (c.mz or 0) ~= 0 then cer.momento = true end
    local ap = n.apoyo
    if ap then
      for k = 1, 2 do
        local fijo = ap[k == 1 and "ux" or "uy"]
        local res_k = not fijo and (ap[k == 1 and "kx" or "ky"] or 0) > 0
        if fijo or res_k then
          cer.apoyos[#cer.apoyos + 1] = { nodo = i, dir = k, resorte = res_k,
            sim = (k == 1 and "Rx" or "Ry") .. i }
          if fijo and (ap[k == 1 and "dx" or "dy"] or 0) ~= 0 then cer.asent = true end
        end
      end
    end
  end
  for e, b in ipairs(modelo.barras) do
    local x = C.barra(cer.nodos, b.ni, b.nj, e)
    cer.barras[e] = x
    local q = {}
    for _, carga in ipairs(b.cargas or {}) do
      if carga.t == "T" then cer.temp = true else q[#q + 1] = carga end
    end
    if #q > 0 then
      -- viga biarticulada: fuerzas de los nodos sobre la barra, cambiadas de signo
      local Em, Am, Im = Elem.props(b, x.L)
      local _, f = Elem.condensar(Elem.rigidez(Em, Am, Im, x.L),
        Elem.empotramiento({ cargas = q }, x.L, x.c, x.s), true, true)
      local g = Elem.a_global(f, x.c, x.s)
      local t = { barra = e, ni = b.ni, nj = b.nj, fxi = -g[1], fyi = -g[2], fxj = -g[4], fyj = -g[5] }
      cer.cargas[#cer.cargas + 1] = t
      local a, c = cer.nodos[b.ni], cer.nodos[b.nj]
      a.px, a.py = a.px + t.fxi, a.py + t.fyi
      c.px, c.py = c.px + t.fxj, c.py + t.fyj
      x.di, x.dj = -f[1], f[4]
      esc = max(esc, abs(t.fxi), abs(t.fyi), abs(t.fxj), abs(t.fyj))
    end
  end
  for _, n in ipairs(cer.nodos) do esc = max(esc, abs(n.px), abs(n.py)) end
  for _, r in pairs(res and res.reac or {}) do esc = max(esc, abs(r.rx), abs(r.ry)) end
  cer.esc = esc
  for _, n in ipairs(cer.nodos) do n.px, n.py = limpio(n.px, esc), limpio(n.py, esc) end
  for _, x in ipairs(cer.barras) do x.di, x.dj = limpio(x.di, esc), limpio(x.dj, esc) end
  return cer
end

---------------------------------------------------------------------- analisis
function C.fuerzas_nudo(cer, n)
  local t = {}
  for e, b in ipairs(cer.barras) do
    if b.ni == n then t[#t + 1] = { tipo = "N", i = e, cx = b.c, cy = b.s }
    elseif b.nj == n then t[#t + 1] = { tipo = "N", i = e, cx = -b.c, cy = -b.s } end
  end
  for a, ap in ipairs(cer.apoyos) do
    if ap.nodo == n then
      t[#t + 1] = { tipo = "R", i = a, cx = ap.dir == 1 and 1 or 0, cy = ap.dir == 2 and 1 or 0 }
    end
  end
  return t
end

local function conocida(f, N, R)
  if f.tipo == "N" then return N[f.i] end
  return R[f.i]
end

local function incognitas_nudo(cer, n, N, R)
  local t = {}
  for _, f in ipairs(C.fuerzas_nudo(cer, n)) do
    if not conocida(f, N, R) then t[#t + 1] = f end
  end
  return t
end

local function sirve(t)
  if #t == 1 then return true end
  return #t == 2 and abs(t[1].cx * t[2].cy - t[1].cy * t[2].cx) > COL
end

function C.elegibles(cer, N, R)
  local t = {}
  for n = 1, #cer.nodos do
    if sirve(incognitas_nudo(cer, n, N, R)) then t[#t + 1] = n end
  end
  return t
end

function C.reacciones(cer)
  if #cer.apoyos ~= 3 then return nil end
  local A = cer.nodos[cer.apoyos[1].nodo]
  local M, b = { {}, {}, {} }, { 0, 0, 0 }
  for j, ap in ipairs(cer.apoyos) do
    local n = cer.nodos[ap.nodo]
    M[1][j] = ap.dir == 1 and 1 or 0
    M[2][j] = ap.dir == 2 and 1 or 0
    M[3][j] = ap.dir == 1 and -(n.y - A.y) or (n.x - A.x)
  end
  for _, n in ipairs(cer.nodos) do
    b[1] = b[1] - n.px
    b[2] = b[2] - n.py
    b[3] = b[3] - ((n.x - A.x) * n.py - (n.y - A.y) * n.px)
  end
  local q = LA.solve(M, b, 3)
  if not q then return nil end
  for j = 1, 3 do q[j] = limpio(q[j], cer.esc) end
  return q
end

-- suma de carga y fuerzas ya conocidas del nudo
local function constante(cer, n, N, R)
  local sx, sy = cer.nodos[n].px, cer.nodos[n].py
  for _, f in ipairs(C.fuerzas_nudo(cer, n)) do
    local v = conocida(f, N, R)
    if v then sx, sy = sx + f.cx * v, sy + f.cy * v end
  end
  return sx, sy
end

function C.residuo(cer, n, N, R)
  local sx, sy = constante(cer, n, N, R)
  return limpio(sx, 100 * cer.esc), limpio(sy, 100 * cer.esc)
end

function C.progresivo(cer, op)
  local N, R = {}, {}
  local q = C.reacciones(cer)
  if q then for a = 1, #q do R[a] = q[a] end end
  local pasos = {}
  local primero = op and op.inicio
  while true do
    local l = C.elegibles(cer, N, R)
    local n = l[1]
    if primero then
      for _, x in ipairs(l) do if x == primero then n = x end end
      primero = nil
    end
    if not n then break end
    local inc = incognitas_nudo(cer, n, N, R)
    local sx, sy = constante(cer, n, N, R)
    local v
    if #inc == 1 then
      local f = inc[1]
      v = { abs(f.cx) >= abs(f.cy) and -sx / f.cx or -sy / f.cy }
    else
      local a, b = inc[1], inc[2]
      local det = a.cx * b.cy - a.cy * b.cx
      v = { (-sx * b.cy + sy * b.cx) / det, (-sy * a.cx + sx * a.cy) / det }
    end
    local paso = { nodo = n, incog = {}, N = {}, reac = {} }
    for k, f in ipairs(inc) do
      local x = limpio(v[k], cer.esc)
      paso.incog[k] = { tipo = f.tipo, i = f.i }
      if f.tipo == "N" then N[f.i], paso.N[f.i] = x, x
      else R[f.i], paso.reac[f.i] = x, x end
    end
    pasos[#pasos + 1] = paso
  end
  local quedan = {}
  for n = 1, #cer.nodos do
    if #incognitas_nudo(cer, n, N, R) > 0 then quedan[#quedan + 1] = n end
  end
  return pasos, quedan, N, R
end

function C.restante(cer, N, R)
  local inc = {}
  for e = 1, #cer.barras do if not N[e] then inc[#inc + 1] = { tipo = "N", i = e } end end
  for a = 1, #cer.apoyos do if not R[a] then inc[#inc + 1] = { tipo = "R", i = a } end end
  local k = #inc
  if k == 0 then return { inc = inc, filas = {}, A = {}, b = {}, x = {} } end
  local col = {}
  for j, f in ipairs(inc) do col[f.tipo .. f.i] = j end
  -- ecuaciones de nudo independientes, hasta completar tantas como incognitas
  local sis = { inc = inc, filas = {}, A = {}, b = {} }
  local base = {}
  for n = 1, #cer.nodos do
    local fz = C.fuerzas_nudo(cer, n)
    local sx, sy = constante(cer, n, N, R)
    for d = 1, 2 do
      if #sis.A == k then break end
      local fila, v, hay = {}, {}, false
      for j = 1, k do fila[j] = 0 end
      for _, f in ipairs(fz) do
        local j = col[f.tipo .. f.i]
        if j then
          fila[j] = d == 1 and f.cx or f.cy
          hay = hay or abs(fila[j]) > COL
        end
      end
      if hay then
        for j = 1, k do v[j] = fila[j] end
        for _, p in ipairs(base) do
          local m = v[p.j] / p.v[p.j]
          if m ~= 0 then
            for j = 1, k do v[j] = v[j] - m * p.v[j] end
            v[p.j] = 0
          end
        end
        local pj, pv = 0, 1e-8
        for j = 1, k do if abs(v[j]) > pv then pj, pv = j, abs(v[j]) end end
        if pj > 0 then
          base[#base + 1] = { v = v, j = pj }
          local i = #sis.A + 1
          sis.A[i] = fila
          sis.b[i] = limpio(-(d == 1 and sx or sy), 100 * cer.esc)
          sis.filas[i] = { nodo = n, k = d }
        end
      end
    end
  end
  if #sis.A < k then return nil end
  local x = LA.solve(sis.A, sis.b, k)
  if not x then return nil end
  sis.x = x
  for j, f in ipairs(inc) do
    x[j] = limpio(x[j], cer.esc)
    if f.tipo == "N" then N[f.i] = x[j] else R[f.i] = x[j] end
  end
  return sis
end

-- Reglas de barra de fuerza cero, repetidas mientras salgan nuevas:
--   1: nudo sin carga ni apoyo con 1 barra;  2: con 2 no colineales;
--   3: con 3, dos colineales (la tercera es cero).
function C.barras_cero(cer)
  local cero, lista = {}, {}
  local function col(a, b) return abs(a.cx * b.cy - a.cy * b.cx) <= COL end
  local function mete(f, n, regla)
    cero[f.i] = true
    lista[#lista + 1] = { barra = f.i, nodo = n, regla = regla }
  end
  local cambia = true
  while cambia do
    cambia = false
    for n = 1, #cer.nodos do
      local nd = cer.nodos[n]
      if nd.px == 0 and nd.py == 0 then
        local t, apoyo = {}, false
        for _, f in ipairs(C.fuerzas_nudo(cer, n)) do
          if f.tipo == "R" then apoyo = true
          elseif not cero[f.i] then t[#t + 1] = f end
        end
        if not apoyo then
          if #t == 1 then
            mete(t[1], n, 1); cambia = true
          elseif #t == 2 and not col(t[1], t[2]) then
            mete(t[1], n, 2); mete(t[2], n, 2); cambia = true
          elseif #t == 3 then
            for k = 1, 3 do
              local a, b = t[k % 3 + 1], t[(k + 1) % 3 + 1]
              if col(a, b) and not col(a, t[k]) then
                mete(t[k], n, 3); cambia = true
                break
              end
            end
          end
        end
      end
    end
  end
  return lista
end

---------------------------------------------------------------------- texto
function C.sim(cer, f)
  if f.tipo == "R" then return cer.apoyos[f.i].sim end
  return "N" .. cer.barras[f.i].id
end

function C.valor(cer, v) return num(limpio(v, cer.esc) * cer.u.F) end

function C.tc(cer, v)
  v = limpio(v, cer.esc)
  if v > 0 then return "T" elseif v < 0 then return "C" end
  return "0"
end

-- N en los dos extremos de la barra e
function C.extremos(cer, e, N)
  local b = cer.barras[e]
  return limpio(N[e] + b.di, cer.esc), limpio(N[e] + b.dj, cer.esc)
end

-- "0.6·N1 − N2 + 5 = 0". terminos = { {coef, simbolo} | {numero} }
function C.ecuacion(terminos)
  local s = ""
  for _, t in ipairs(terminos) do
    local c, sim = t[1], t[2]
    if abs(c) > 1e-12 then
      local m = abs(c)
      local x = sim and ((abs(m - 1) < 1e-9 and "" or (num(m) .. "·")) .. sim) or num(m)
      if s == "" then s = (c < 0 and "−" or "") .. x
      else s = s .. (c < 0 and " − " or " + ") .. x end
    end
  end
  return (s == "" and "0" or s) .. " = 0"
end

---------------------------------------------------------------------- capitulos
function C.cap_datos(cer)
  local u, f, B = cer.u, cer.u.F, {}
  Pf(B, "Cercha: barras articuladas en los dos extremos. Isostática: b + r = 2·n.")
  Ec(B, "b = " .. #cer.barras .. ", r = " .. #cer.apoyos .. ", n = " .. #cer.nodos)
  H(B, "Nudos")
  local filas = {}
  for i, n in ipairs(cer.nodos) do filas[i] = { tostring(i), num(n.x), num(n.y) } end
  Tab(B, { "Nudo", "x [" .. LG.u .. "]", "y [" .. LG.u .. "]" }, filas)
  H(B, "Barras")
  filas = {}
  for e, b in ipairs(cer.barras) do
    filas[e] = { tostring(b.id), b.ni .. "-" .. b.nj, num(b.L), num(limpio(b.c, 1)), num(limpio(b.s, 1)) }
  end
  Tab(B, { "Barra", "i-j", "L [" .. LG.u .. "]", "cos", "sen" }, filas)
  Pf(B, "cos y sen van de i a j.")
  H(B, "Apoyos (reacciones)")
  filas = {}
  local hay_res = false
  for a, ap in ipairs(cer.apoyos) do
    hay_res = hay_res or ap.resorte
    filas[a] = { tostring(ap.nodo), ap.sim, (ap.dir == 1 and "X" or "Y") .. (ap.resorte and " (res.)" or "") }
  end
  Tab(B, { "Nudo", "Reacción", "Dirección" }, filas)
  if hay_res then Pf(B, "(res.): resorte; cuenta como reacción.") end
  if #cer.cargas > 0 then
    H(B, "Cargas en barras")
    Pf(B, "Cada carga de barra se reparte a sus dos nudos como en una viga simple.")
    filas = {}
    for _, q in ipairs(cer.cargas) do
      local b = cer.barras[q.barra]
      filas[#filas + 1] = { tostring(b.id), tostring(q.ni), C.valor(cer, q.fxi), C.valor(cer, q.fyi) }
      filas[#filas + 1] = { tostring(b.id), tostring(q.nj), C.valor(cer, q.fxj), C.valor(cer, q.fyj) }
    end
    Tab(B, { "Barra", "Al nudo", "Fx [" .. u.uF .. "]", "Fy [" .. u.uF .. "]" }, filas)
    for _, b in ipairs(cer.barras) do
      if b.di ~= b.dj then
        Pf(B, "Con carga axial en la barra, N no es constante: se da N en i y en j.")
        break
      end
    end
  end
  H(B, "Cargas en nudos (totales)")
  filas = {}
  for i, n in ipairs(cer.nodos) do
    if n.px ~= 0 or n.py ~= 0 then filas[#filas + 1] = { tostring(i), num(n.px * f), num(n.py * f) } end
  end
  if #filas > 0 then Tab(B, { "Nudo", "Fx [" .. u.uF .. "]", "Fy [" .. u.uF .. "]" }, filas)
  else Pf(B, "No hay fuerzas en los nudos.") end
  if cer.momento then Pf(B, "El momento aplicado en un apoyo lo toma ese apoyo; no produce N.") end
  if cer.temp then Pf(B, "Temperatura o error de fabricación: en una isostática no produce fuerzas en las barras.") end
  if cer.asent then Pf(B, "Asentamientos: en una isostática no producen fuerzas.") end
  return B
end

function C.cap_reacciones(cer)
  local u, B = cer.u, {}
  local q = C.reacciones(cer)
  if not q then
    Pf(B, "Hay " .. #cer.apoyos .. " reacciones y el equilibrio global da solo 3 ecuaciones.")
    Pf(B, "Las reacciones quedan como incógnitas en sus nudos y salen junto con las barras.")
    return B
  end
  local a1 = cer.apoyos[1].nodo
  local A = cer.nodos[a1]
  Pf(B, "Equilibrio de toda la cercha. Momentos respecto al nudo " .. a1 .. ", antihorario positivo.")
  local sx, sy, sm = 0, 0, 0
  for _, n in ipairs(cer.nodos) do
    sx, sy = sx + n.px, sy + n.py
    sm = sm + (n.x - A.x) * n.py - (n.y - A.y) * n.px
  end
  local t = { {}, {}, {} }
  for _, ap in ipairs(cer.apoyos) do
    local n = cer.nodos[ap.nodo]
    t[1][#t[1] + 1] = { ap.dir == 1 and 1 or 0, ap.sim }
    t[2][#t[2] + 1] = { ap.dir == 2 and 1 or 0, ap.sim }
    t[3][#t[3] + 1] = { limpio(ap.dir == 1 and -(n.y - A.y) or (n.x - A.x), 1), ap.sim }
  end
  local cte = { sx, sy, sm }
  for k, nom in ipairs({ "ΣFx: ", "ΣFy: ", "ΣM: " }) do
    t[k][#t[k] + 1] = { limpio(cte[k], cer.esc) * u.F }
    Ec(B, nom .. C.ecuacion(t[k]))
  end
  H(B, "Reacciones")
  for j, ap in ipairs(cer.apoyos) do Ec(B, ap.sim .. " = " .. C.valor(cer, q[j]) .. " " .. u.uF) end
  Pf(B, "Positivas: X hacia la derecha, Y hacia arriba.")
  return B
end

-- Tabla resumen: barra, N y T/C (dos valores de N si alguna barra tiene carga axial)
function C.tabla_barras(B, cer, N)
  local u, doble = cer.u, false
  for _, b in ipairs(cer.barras) do doble = doble or b.di ~= 0 or b.dj ~= 0 end
  local filas = {}
  for e, b in ipairs(cer.barras) do
    local ni, nj = C.extremos(cer, e, N)
    local ti, tj = C.tc(cer, ni), C.tc(cer, nj)
    local tc = ti == tj and ti or concat({ ti, tj }, "/")
    if doble then
      filas[e] = { tostring(b.id), b.ni .. "-" .. b.nj, C.valor(cer, ni), C.valor(cer, nj), tc }
    else
      filas[e] = { tostring(b.id), b.ni .. "-" .. b.nj, C.valor(cer, ni), tc }
    end
  end
  if doble then
    Tab(B, { "Barra", "i-j", "N en i [" .. u.uF .. "]", "N en j [" .. u.uF .. "]", "T/C" }, filas)
  else
    Tab(B, { "Barra", "i-j", "N [" .. u.uF .. "]", "T/C" }, filas)
  end
  Pf(B, "T: tracción (+). C: compresión (−). 0: sin fuerza.")
end

return C
