-- metodos/portico.lua: base de los metodos aproximados de porticos (docs/memoria.md §19-§22).
-- No es un metodo (no va en METODOS). Unidades internas (kN, m).
--
-- MALLA
--   P.leer(modelo) -> g | nil, motivo
--     g = { nv, np, x[1..nv+1], y[0..np], L[vano], H[piso],
--           nodo[piso 0..np][eje], viga[piso 1..np][vano], col[piso 1..np][eje] (de piso-1 a piso),
--           base[eje] = "emp" | "art",
--           de[e] = { viga = true|false, k = piso, j = vano o eje, inv = true si i-j va al reves }
--           (canonico: vigas de izquierda a derecha, columnas de abajo hacia arriba), nn, nb, modelo }
-- CARGAS
--   P.cargas(modelo, g) -> c = {
--       w[piso][vano]   carga uniforme vertical total en todo el vano, + hacia abajo
--       otras           { {barra, que} }: cargas de viga que no son verticales y uniformes completas
--       nodo[piso][eje] = {fx, fy, mz}: cargas nodales + las de columna (repartidas a sus extremos
--                         como viga simple) + la parte horizontal de las de viga
--       Fx[piso 0..np]  fuerza horizontal total del nivel
--       ncol, nhv       cuantas cargas hay en columnas y horizontales en vigas
--       temp, asent }
--   P.cortante(g, c, k) -> suma de Fx de los niveles k..np (cortante del piso k)
--   P.avisos(B, c, usa)  bloques "p" de lo que el metodo no usa. usa = { h, w, fy, mz } (true = usa)
-- SOLUCION. Se llena en ejes canonicos, con las fuerzas y momentos que los NODOS ejercen sobre la
-- barra: momentos antihorarios +; en vigas Vi, Vd hacia arriba; en columnas Vb, Vt hacia +X;
-- N + traccion.
--   P.nueva(g, c, usa) -> sol = { g, c, usa, w[k][j], P[k][i] = {fx, fy, mz} (cargas consideradas),
--                                 N[e], Mi[e], Mj[e], Vi[e], Vj[e], R[nodo] }  (convencion fl del solver)
--   P.viga(sol, k, j, {Mi, Md, Vi, Vd, N})   P.col(sol, k, i, {Mb, Mt, Vb, Vt, N})
--   P.de_viga(sol, k, j)  P.de_col(sol, k, i) -> las mismas tablas
--   P.reacciones(sol)     llena sol.R[nodo] = {rx, ry, mz} por equilibrio de los nodos de base
--   P.app(sol, e) -> Ni, Vi, Mi, Nj, Vj, Mj   con los signos de la app (barra de i a j)
--   P.esc(sol) -> escala de fuerzas, escala de momentos (para limpiar el ruido)
-- CAPITULOS (devuelven bloques; u = unidades de la memoria)
--   P.cap_datos(sol, u)  P.cap_hipotesis(sol, lineas)  P.cap_tablas(sol, u)
--   P.cap_reacciones(sol, u)  P.cap_resumen(sol, u)  P.cap_comprob(sol, res, u, op)
--   P.comprobar(sol, u, op) -> bloques, bien.  op = { sinFx = true }: el metodo no equilibra ΣFx en
--     los nudos (se informa la fuerza que falta por nivel, no es error)
--   P.comparar(B, sol, res, u)  tabla de momentos de extremo contra rigidez (informativa)
-- Ayudas: P.nombre(sol, e) -> "viga 2, vano 1".
-- CARGA LATERAL (portal y voladizo, §21)
--   P.leer_lateral(modelo) -> g, c | nil, motivo (exige carga horizontal sobre la base)
--   P.h_infl(g, k, i)  altura de la inflexion sobre el pie de la columna (0 en base articulada)
--   P.hip_lateral()    lineas comunes de hipotesis
--   P.axiales(sol, k)  N de las vigas del piso por ΣFx; antes, las columnas de los pisos k y k+1
--   P.ec_cortante(B, sol, k, u)  P.ec_axiales(B, sol, k, u)  sus ecuaciones
local LG = require("core.largo")
local S = require("core.solver")
local Elem = require("core.elemento")
local F = require("metodos.fuerzas")

local Fb = F.base
local num, limpio, par = Fb.num, Fb.limpio, Fb.par
local add, H, Pf, Ec, Tab = Fb.add, Fb.H, Fb.Pf, Fb.Ec, Fb.Tab

local abs, max, sqrt = math.abs, math.max, math.sqrt

local P = {}

---------------------------------------------------------------------- malla
-- coordenadas distintas, ordenadas
local function distintas(v, tol)
  local s = {}
  for i = 1, #v do s[i] = v[i] end
  table.sort(s)
  local t = {}
  for _, x in ipairs(s) do
    if not t[1] or x - t[#t] > tol then t[#t + 1] = x end
  end
  return t
end

local function indice(t, x, tol)
  for k, v in ipairs(t) do
    if abs(v - x) <= tol then return k end
  end
end

local function fijado(ap)
  return ap and (ap.ux or ap.uy or ap.rz or (ap.kx or 0) > 0 or (ap.ky or 0) > 0 or (ap.kr or 0) > 0)
end

function P.leer(modelo)
  local eq, err = S.equilibrio(modelo)
  if not eq then return nil, err.msg end
  local nodos, barras = modelo.nodos, modelo.barras
  local nn, nb = #nodos, #barras
  for e, b in ipairs(barras) do
    for _, q in ipairs(b.cargas or {}) do
      if q.t == "m" then
        return nil, "Momento repartido en la barra " .. e .. ": los métodos aproximados no lo incluyen."
      end
    end
  end
  local tam = 1
  for _, n in ipairs(nodos) do tam = max(tam, abs(n.x - nodos[1].x), abs(n.y - nodos[1].y)) end
  local tol = 1e-6 * tam

  -- barras: solo columnas y vigas, sin rotulas
  local esv, ady = {}, {}
  for i = 1, nn do ady[i] = { h = 0, v = 0 } end
  for e, b in ipairs(barras) do
    local a, c = nodos[b.ni], nodos[b.nj]
    local horiz, vert = abs(c.y - a.y) <= tol, abs(c.x - a.x) <= tol
    if horiz == vert then
      return nil, "La barra " .. e .. " es inclinada: solo columnas y vigas."
    end
    local g = eq.geo[e]
    if g.ri or g.rj then return nil, "La barra " .. e .. " tiene rótula: no se admite." end
    esv[e] = horiz
    local k = horiz and "h" or "v"
    ady[b.ni][k], ady[b.nj][k] = ady[b.ni][k] + 1, ady[b.nj][k] + 1
  end

  -- apoyos: todos en la base, con X e Y
  local y0 = nodos[1].y
  for _, n in ipairs(nodos) do if n.y < y0 then y0 = n.y end end
  for i, n in ipairs(nodos) do
    local ap, abajo = n.apoyo, n.y - y0 <= tol
    if fijado(ap) then
      if not abajo then return nil, "El nodo " .. i .. " tiene un apoyo arriba de la base." end
      if not (ap.ux and ap.uy) or (not ap.rz and (ap.kr or 0) > 0) then
        return nil, "Apoyo del nodo " .. i .. ": solo empotrado o articulado."
      end
    elseif abajo then
      return nil, "El nodo " .. i .. " de la base no tiene apoyo."
    end
  end

  local xs, ys = {}, {}
  for i, n in ipairs(nodos) do xs[i], ys[i] = n.x, n.y end
  local x, y = distintas(xs, tol), distintas(ys, tol)

  -- barras partidas y voladizos, con su propio mensaje
  local hay_viga_en, hay_col_en = {}, {}
  for e, b in ipairs(barras) do
    if esv[e] then hay_viga_en[indice(y, nodos[b.ni].y, tol)] = (hay_viga_en[indice(y, nodos[b.ni].y, tol)] or 0) + 1
    else hay_col_en[indice(x, nodos[b.ni].x, tol)] = true end
  end
  for i, n in ipairs(nodos) do
    if n.y - y0 > tol then
      local a = ady[i]
      if a.v == 2 and a.h == 0 and not hay_viga_en[indice(y, n.y, tol)] then
        return nil, "Columna partida en el nodo " .. i .. ": una barra por piso."
      end
      if not hay_col_en[indice(x, n.x, tol)] then
        if a.h == 1 then return nil, "Voladizo de viga en el nodo " .. i .. ": no entra." end
        return nil, "Viga partida en el nodo " .. i .. ": una barra por vano."
      end
    end
  end
  local nv, np = #x - 1, #y - 1
  if nv < 1 or np < 1 then return nil, "Hace falta al menos un vano y un piso." end

  local g = { nv = nv, np = np, x = x, y = {}, L = {}, H = {}, nodo = {}, viga = {}, col = {},
    base = {}, de = {}, nn = nn, nb = nb, modelo = modelo }
  for k = 0, np do g.y[k] = y[k + 1] end
  for j = 1, nv do g.L[j] = x[j + 1] - x[j] end
  for k = 1, np do g.H[k] = g.y[k] - g.y[k - 1] end
  for k = 0, np do g.nodo[k] = {} end
  for k = 1, np do g.viga[k], g.col[k] = {}, {} end
  local en = {} -- en[nodo] = {piso, eje}
  for i, n in ipairs(nodos) do
    local k, j = indice(y, n.y, tol) - 1, indice(x, n.x, tol)
    if g.nodo[k][j] then return nil, "Los nodos " .. g.nodo[k][j] .. " y " .. i .. " coinciden." end
    g.nodo[k][j] = i
    en[i] = { k, j }
  end

  for e, b in ipairs(barras) do
    local a, c = en[b.ni], en[b.nj]
    local d = { viga = esv[e] }
    if esv[e] then
      local k, j1, j2 = a[1], a[2], c[2]
      d.inv = j1 > j2
      if d.inv then j1, j2 = j2, j1 end
      if k == 0 then return nil, "La barra " .. e .. " es una viga a nivel de la base." end
      if j2 - j1 ~= 1 then return nil, "La viga " .. e .. " salta un eje: una barra por vano." end
      if g.viga[k][j1] then return nil, "Barras " .. g.viga[k][j1] .. " y " .. e .. " en el mismo tramo." end
      g.viga[k][j1] = e
      d.k, d.j = k, j1
    else
      local j, k1, k2 = a[2], a[1], c[1]
      d.inv = k1 > k2
      if d.inv then k1, k2 = k2, k1 end
      if k2 - k1 ~= 1 then return nil, "La columna " .. e .. " salta un nivel: una por piso." end
      if g.col[k2][j] then return nil, "Barras " .. g.col[k2][j] .. " y " .. e .. " en el mismo tramo." end
      g.col[k2][j] = e
      d.k, d.j = k2, j
    end
    g.de[e] = d
  end

  -- malla completa
  for k = 1, np do
    for j = 1, nv do
      if not g.viga[k][j] then return nil, "Falta la viga del piso " .. k .. ", vano " .. j .. "." end
    end
    for j = 1, nv + 1 do
      if not g.col[k][j] then return nil, "Falta la columna del piso " .. k .. ", eje " .. j .. "." end
    end
  end
  for j = 1, nv + 1 do
    local ap = nodos[g.nodo[0][j]].apoyo
    g.base[j] = ap.rz and "emp" or "art"
  end
  return g
end

---------------------------------------------------------------------- cargas
local function nula(q)
  if q.t == "P" then return (q.p or 0) == 0 end
  if q.t == "M" then return (q.m or 0) == 0 end
  return (q.w1 or 0) == 0 and (q.w2 or q.w1 or 0) == 0
end

function P.cargas(modelo, g)
  local c = { w = {}, otras = {}, nodo = {}, Fx = {}, ncol = 0, nhv = 0, temp = false, asent = false }
  for k = 0, g.np do
    c.nodo[k] = {}
    for i = 1, g.nv + 1 do
      local n = modelo.nodos[g.nodo[k][i]]
      local q = n.carga or {}
      c.nodo[k][i] = { fx = q.fx or 0, fy = q.fy or 0, mz = q.mz or 0 }
      local ap = n.apoyo
      if ap and ((ap.ux and (ap.dx or 0) ~= 0) or (ap.uy and (ap.dy or 0) ~= 0)
        or (ap.rz and (ap.drz or 0) ~= 0)) then c.asent = true end
    end
  end
  for k = 1, g.np do
    c.w[k] = {}
    for j = 1, g.nv do c.w[k][j] = 0 end
  end
  for e, b in ipairs(modelo.barras) do
    local d = g.de[e]
    local a, z = modelo.nodos[b.ni], modelo.nodos[b.nj]
    local dx, dy = z.x - a.x, z.y - a.y
    local L = sqrt(dx * dx + dy * dy)
    local cs, sn = dx / L, dy / L
    local reparte = {} -- cargas que van a los nodos como viga simple
    for _, q in ipairs(b.cargas or {}) do
      if q.t == "T" then
        c.temp = true
        c.fab = c.fab or q.err ~= nil
      elseif not nula(q) then
        if d.viga then
          local gx, gy = Elem.dir_global(q.dir, cs, sn)
          local horizontal = q.t ~= "M" and abs(gx) > 0.5
          local completa = q.t == "w" and (q.a or 0) <= 1e-6 * L and (q.b or L) >= L * (1 - 1e-6)
            and abs((q.w2 or q.w1) - q.w1) <= 1e-9 * abs(q.w1)
          if horizontal then
            reparte[#reparte + 1] = q
            c.nhv = c.nhv + 1
            c.otras[#c.otras + 1] = { barra = e, que = "una carga horizontal" }
          elseif completa then
            c.w[d.k][d.j] = c.w[d.k][d.j] - q.w1 * gy
          else
            local que = q.t == "P" and "una carga puntual" or q.t == "M" and "un momento puntual"
              or "una carga parcial o variable"
            c.otras[#c.otras + 1] = { barra = e, que = que }
          end
        else
          reparte[#reparte + 1] = q
          c.ncol = c.ncol + 1
        end
      end
    end
    if #reparte > 0 then
      local Em, Am, Im = Elem.props(b, L)
      local _, f = Elem.condensar(Elem.rigidez(Em, Am, Im, L),
        Elem.empotramiento({ cargas = reparte }, L, cs, sn), true, true)
      local v = Elem.a_global(f, cs, sn)
      local ki, kj, ji, jj
      if d.viga then
        ki, kj = d.k, d.k
        ji, jj = d.j, d.j + 1
        if d.inv then ji, jj = jj, ji end
      else
        ji, jj = d.j, d.j
        ki, kj = d.k - 1, d.k
        if d.inv then ki, kj = kj, ki end
      end
      local ni, nj = c.nodo[ki][ji], c.nodo[kj][jj]
      ni.fx, ni.fy = ni.fx - v[1], ni.fy - v[2]
      nj.fx, nj.fy = nj.fx - v[4], nj.fy - v[5]
    end
  end
  for k = 0, g.np do
    local s = 0
    for i = 1, g.nv + 1 do s = s + c.nodo[k][i].fx end
    c.Fx[k] = s
  end
  return c
end

function P.cortante(g, c, k)
  local s = 0
  for n = k, g.np do s = s + c.Fx[n] end
  return s
end

function P.avisos(B, c, usa)
  local hx, fy, mz = false, false, false
  for _, fila in pairs(c.nodo) do
    for _, q in ipairs(fila) do
      hx = hx or abs(q.fx) > 1e-12
      fy = fy or abs(q.fy) > 1e-12
      mz = mz or abs(q.mz) > 1e-12
    end
  end
  local w = false
  for _, fila in pairs(c.w) do for _, v in ipairs(fila) do w = w or v ~= 0 end end
  if hx and not usa.h then Pf(B, "Las cargas horizontales NO entran aquí.") end
  if w and not usa.w then Pf(B, "Las cargas uniformes de vigas NO entran.") end
  if fy and not usa.fy then Pf(B, "Las cargas verticales en nodos NO entran.") end
  if fy and usa.fy and c.ncol > 0 then
    Pf(B, "Cargas de columna: van a sus nodos como viga simple; no dan flexión a la columna.")
  end
  if usa.h and c.ncol > 0 then
    Pf(B, "Cargas de columna: van a sus nodos como viga simple.")
  end
  if usa.h and c.nhv > 0 then
    Pf(B, "Horizontales en vigas: van a sus nodos como viga simple.")
  end
  if mz and not usa.mz then Pf(B, "Los momentos aplicados en nodos NO entran.") end
  local resto = 0
  for _, o in ipairs(c.otras) do
    if o.que ~= "una carga horizontal" then resto = resto + 1 end
  end
  if resto > 0 then Pf(B, "Hay cargas puntuales o parciales en vigas: NO entran.") end
  if c.temp then
    Pf(B, c.fab and "La temperatura y el error de fabricación NO entran en este método."
      or "La temperatura NO entra en este método.")
  end
  if c.asent then Pf(B, "Los asentamientos NO entran en este método.") end
end

---------------------------------------------------------------------- carga lateral
function P.leer_lateral(modelo)
  local g, motivo = P.leer(modelo)
  if not g then return nil, motivo end
  local c = P.cargas(modelo, g)
  for k = 1, g.np do
    for i = 1, g.nv + 1 do
      if abs(c.nodo[k][i].fx) > 1e-12 then return g, c end
    end
  end
  return nil, "No hay carga horizontal en el pórtico."
end

function P.h_infl(g, k, i)
  if k == 1 and g.base[i] == "art" then return 0 end
  return g.H[k] / 2
end

function P.hip_lateral()
  return {
    "Método aproximado para carga horizontal.",
    "Columnas: M = 0 a media altura.",
    "Base articulada: M = 0 en la base.",
    "Vigas: M = 0 a media luz.",
    "Las cargas verticales no entran.",
  }
end

---------------------------------------------------------------------- solucion
function P.nueva(g, c, usa)
  local sol = { g = g, c = c, usa = usa, w = {}, P = {}, N = {}, Mi = {}, Mj = {}, Vi = {}, Vj = {}, R = {} }
  for k = 1, g.np do
    sol.w[k] = {}
    for j = 1, g.nv do sol.w[k][j] = usa.w and c.w[k][j] or 0 end
  end
  for k = 0, g.np do
    sol.P[k] = {}
    for i = 1, g.nv + 1 do
      local q = c.nodo[k][i]
      sol.P[k][i] = { fx = usa.h and q.fx or 0, fy = usa.fy and q.fy or 0, mz = usa.mz and q.mz or 0 }
    end
  end
  return sol
end

-- La cortante local es la proyeccion sobre y local = (−sen, cos): en una viga invertida cambia de
-- signo; en una columna de abajo hacia arriba y local apunta a −X.
function P.viga(sol, k, j, t)
  local e = sol.g.viga[k][j]
  sol.N[e] = t.N or 0
  if sol.g.de[e].inv then
    sol.Mi[e], sol.Mj[e], sol.Vi[e], sol.Vj[e] = t.Md, t.Mi, -t.Vd, -t.Vi
  else
    sol.Mi[e], sol.Mj[e], sol.Vi[e], sol.Vj[e] = t.Mi, t.Md, t.Vi, t.Vd
  end
end

function P.col(sol, k, i, t)
  local e = sol.g.col[k][i]
  sol.N[e] = t.N or 0
  if sol.g.de[e].inv then
    sol.Mi[e], sol.Mj[e], sol.Vi[e], sol.Vj[e] = t.Mt, t.Mb, t.Vt, t.Vb
  else
    sol.Mi[e], sol.Mj[e], sol.Vi[e], sol.Vj[e] = t.Mb, t.Mt, -t.Vb, -t.Vt
  end
end

function P.de_viga(sol, k, j)
  local e = sol.g.viga[k][j]
  if sol.g.de[e].inv then
    return { Mi = sol.Mj[e], Md = sol.Mi[e], Vi = -sol.Vj[e], Vd = -sol.Vi[e], N = sol.N[e] }
  end
  return { Mi = sol.Mi[e], Md = sol.Mj[e], Vi = sol.Vi[e], Vd = sol.Vj[e], N = sol.N[e] }
end

function P.de_col(sol, k, i)
  local e = sol.g.col[k][i]
  if sol.g.de[e].inv then
    return { Mt = sol.Mi[e], Mb = sol.Mj[e], Vt = sol.Vi[e], Vb = sol.Vj[e], N = sol.N[e] }
  end
  return { Mb = sol.Mi[e], Mt = sol.Mj[e], Vb = -sol.Vi[e], Vt = -sol.Vj[e], N = sol.N[e] }
end

function P.reacciones(sol)
  local g = sol.g
  for i = 1, g.nv + 1 do
    local t, q = P.de_col(sol, 1, i), sol.P[0][i]
    sol.R[g.nodo[0][i]] = { rx = t.Vb - q.fx, ry = -t.N - q.fy, mz = g.base[i] == "emp" and t.Mb - q.mz or 0 }
  end
  return sol.R
end

function P.app(sol, e)
  return sol.N[e], sol.Vi[e], -sol.Mi[e], sol.N[e], -sol.Vj[e], sol.Mj[e]
end

-- ΣFx del nudo, de izquierda a derecha: N der = N izq + V abajo − V arriba − Fx
function P.axiales(sol, k)
  local g, n = sol.g, 0
  for i = 1, g.nv do
    local arriba = k < g.np and P.de_col(sol, k + 1, i).Vt or 0
    n = n + P.de_col(sol, k, i).Vt - arriba - sol.P[k][i].fx
    sol.N[g.viga[k][i]] = n
  end
end

function P.esc(sol)
  local g, f, m = sol.g, 1e-9, 1e-9
  local tam = 1
  for _, v in ipairs(g.L) do tam = max(tam, v) end
  for _, v in ipairs(g.H) do tam = max(tam, v) end
  for e = 1, g.nb do
    f = max(f, abs(sol.N[e] or 0), abs(sol.Vi[e] or 0), abs(sol.Vj[e] or 0))
    m = max(m, abs(sol.Mi[e] or 0), abs(sol.Mj[e] or 0))
  end
  for k = 0, g.np do
    for _, q in ipairs(sol.P[k]) do f = max(f, abs(q.fx), abs(q.fy)) end
  end
  return f, max(m, f * tam)
end

function P.nombre(sol, e)
  local d = sol.g.de[e]
  if d.viga then return "viga piso " .. d.k .. ", vano " .. d.j end
  return "columna piso " .. d.k .. ", eje " .. d.j
end

---------------------------------------------------------------------- capitulos
function P.ec_cortante(B, sol, k, u)
  local g, c = sol.g, sol.c
  local ef = P.esc(sol)
  local t = {}
  for n = g.np, k, -1 do t[#t + 1] = par(limpio(c.Fx[n], ef) * u.F) end
  H(B, "Cortante del piso")
  Pf(B, "Suma de las cargas horizontales de arriba.")
  local suma = #t > 1 and table.concat(t, " + ") .. " = " or ""
  Ec(B, "ΣV = " .. suma .. num(limpio(P.cortante(g, c, k), ef) * u.F) .. " " .. u.uF)
end

function P.ec_axiales(B, sol, k, u)
  local g = sol.g
  local ef = P.esc(sol)
  local function n(v) return par(limpio(v, ef) * u.F) end
  H(B, "N de vigas (ΣFx en cada nudo)")
  Pf(B, "N der = N izq + V col. abajo − V col. arriba − Fx. + tracción.")
  local izq = 0
  for i = 1, g.nv + 1 do
    local arriba = k < g.np and P.de_col(sol, k + 1, i).Vt or 0
    local s = n(izq) .. " + " .. n(P.de_col(sol, k, i).Vt) .. " − " .. n(arriba) .. " − " .. n(sol.P[k][i].fx)
    if i <= g.nv then
      izq = sol.N[g.viga[k][i]]
      Ec(B, "Vano " .. i .. ": N = " .. s .. " = " .. num(limpio(izq, ef) * u.F) .. " " .. u.uF)
    else
      Ec(B, "Último nudo: " .. s .. " = 0")
    end
  end
end

function P.cap_datos(sol, u)
  local g, c, B = sol.g, sol.c, {}
  local modelo, f = g.modelo, u.F
  Pf(B, "Pórtico rectangular: " .. g.nv .. (g.nv == 1 and " vano y " or " vanos y ") .. g.np
    .. (g.np == 1 and " piso." or " pisos."))
  Pf(B, "Ejes de columna de izquierda a derecha; pisos de abajo hacia arriba (base = nivel 0).")
  H(B, "Vanos y pisos")
  local filas = {}
  for j = 1, g.nv do filas[j] = { tostring(j), num(g.L[j]) } end
  Tab(B, { "Vano", "L [" .. LG.u .. "]" }, filas)
  filas = {}
  for k = 1, g.np do filas[k] = { tostring(k), num(g.H[k]), num(g.y[k] - g.y[0]) } end
  Tab(B, { "Piso", "H [" .. LG.u .. "]", "Nivel [" .. LG.u .. "]" }, filas)
  H(B, "Bases")
  filas = {}
  for i = 1, g.nv + 1 do
    filas[i] = { tostring(i), tostring(g.nodo[0][i]), g.base[i] == "emp" and "empotrada" or "articulada" }
  end
  Tab(B, { "Eje", "Nodo", "Base" }, filas)
  H(B, "Barras")
  filas = {}
  for e, b in ipairs(modelo.barras) do
    local d = g.de[e]
    filas[e] = { tostring(e), b.ni .. "-" .. b.nj, (d.viga and "viga " or "col. ") .. d.k .. "," .. d.j,
      b.I and num(b.I * u.I) or "-" }
  end
  Tab(B, { "Barra", "i-j", "Malla", "I [" .. u.uI .. "]" }, filas)
  Pf(B, "Malla: \"viga piso,vano\" o \"col. piso,eje\".")
  H(B, "Cargas uniformes en vigas")
  filas = {}
  for k = 1, g.np do
    for j = 1, g.nv do
      if c.w[k][j] ~= 0 then
        filas[#filas + 1] = { tostring(g.viga[k][j]), tostring(k), tostring(j), num(c.w[k][j] * f) }
      end
    end
  end
  if #filas > 0 then
    Tab(B, { "Barra", "Piso", "Vano", "w [" .. u.uF .. "/" .. LG.u .. "]" }, filas)
    Pf(B, "w positiva hacia abajo.")
  else
    Pf(B, "No hay.")
  end
  H(B, "Cargas en nodos")
  filas = {}
  for k = 0, g.np do
    for i = 1, g.nv + 1 do
      local q = c.nodo[k][i]
      if q.fx ~= 0 or q.fy ~= 0 or q.mz ~= 0 then
        filas[#filas + 1] = { tostring(g.nodo[k][i]), num(q.fx * f), num(q.fy * f), num(q.mz * f) }
      end
    end
  end
  if #filas > 0 then
    Tab(B, { "Nodo", "Fx [" .. u.uF .. "]", "Fy [" .. u.uF .. "]", "Mz [" .. u.uM .. "]" }, filas)
    if c.ncol > 0 or c.nhv > 0 then Pf(B, "Incluye lo repartido desde las barras.") end
  else
    Pf(B, "No hay.")
  end
  return B
end

function P.cap_hipotesis(sol, lineas)
  local B = {}
  for _, s in ipairs(lineas) do Pf(B, s) end
  H(B, "Cargas que no se usan")
  local n = #B
  P.avisos(B, sol.c, sol.usa)
  if #B == n then Pf(B, "Todas las cargas entran.") end
  return B
end

function P.cap_tablas(sol, u)
  local g, B, f = sol.g, {}, u.F
  local ef, em = P.esc(sol)
  local function F_(v) return num(limpio(v, ef) * f) end
  local function M_(v) return num(limpio(v, em) * f) end
  Pf(B, "Signos de la app con vigas de izquierda a derecha y columnas de abajo hacia arriba.")
  Pf(B, "Viga: M + tracciona abajo. Unidades: " .. u.uM .. ", " .. u.uF .. ".")
  for k = g.np, 1, -1 do
    H(B, "Vigas del piso " .. k)
    local filas = {}
    for j = 1, g.nv do
      local t = P.de_viga(sol, k, j)
      filas[j] = { tostring(j), M_(-t.Mi), M_(t.Md), F_(t.Vi), F_(-t.Vd), F_(t.N) }
    end
    Tab(B, { "Vano", "M izq", "M der", "V izq", "V der", "N" }, filas)
    H(B, "Columnas del piso " .. k)
    filas = {}
    for i = 1, g.nv + 1 do
      local t = P.de_col(sol, k, i)
      filas[i] = { tostring(i), M_(-t.Mb), M_(t.Mt), F_(t.Vt), F_(t.N) }
    end
    Tab(B, { "Eje", "M abajo", "M arriba", "V", "N" }, filas)
  end
  Pf(B, "N + tracción, − compresión.")
  return B
end

function P.cap_reacciones(sol, u)
  local g, B, f = sol.g, {}, u.F
  local ef, em = P.esc(sol)
  Pf(B, "Cada reacción sale del equilibrio del nodo de base con su columna.")
  local filas, sy = {}, 0
  for i = 1, g.nv + 1 do
    local n = g.nodo[0][i]
    local r = sol.R[n]
    sy = sy + r.ry
    filas[i] = { tostring(n), num(limpio(r.rx, ef) * f), num(limpio(r.ry, ef) * f), num(limpio(r.mz, em) * f) }
  end
  Tab(B, { "Nodo", "Rx [" .. u.uF .. "]", "Ry [" .. u.uF .. "]", "M [" .. u.uM .. "]" }, filas)
  Ec(B, "ΣRy = " .. num(limpio(sy, ef) * f) .. " " .. u.uF)
  Pf(B, "Positivas: X derecha, Y arriba, M antihorario.")
  return B
end

function P.cap_resumen(sol, u)
  local g, B, f = sol.g, {}, u.F
  local ef, em = P.esc(sol)
  Pf(B, "Signos de la app, cada barra de i a j. N + tracción; M + tracciona la cara −y local.")
  local filas = {}
  for e, b in ipairs(g.modelo.barras) do
    local Ni, Vi, Mi, Nj, Vj, Mj = P.app(sol, e)
    for k, x in ipairs({ { b.ni, Ni, Vi, Mi }, { b.nj, Nj, Vj, Mj } }) do
      filas[#filas + 1] = { k == 1 and tostring(e) or "", tostring(x[1]), num(limpio(x[2], ef) * f),
        num(limpio(x[3], ef) * f), num(limpio(x[4], em) * f) }
    end
  end
  Tab(B, { "Barra", "Nodo", "N [" .. u.uF .. "]", "V [" .. u.uF .. "]", "M [" .. u.uM .. "]" }, filas)
  return B
end

---------------------------------------------------------------------- comprobacion
-- Sumas por nodo (cargas consideradas, reacciones y fuerzas de las barras sobre el nodo)
local function sumas(sol)
  local g = sol.g
  local s = {}
  for k = 0, g.np do
    for i = 1, g.nv + 1 do
      local q = sol.P[k][i]
      s[g.nodo[k][i]] = { q.fx, q.fy, q.mz, k = k }
    end
  end
  for n, r in pairs(sol.R) do
    s[n][1], s[n][2], s[n][3] = s[n][1] + r.rx, s[n][2] + r.ry, s[n][3] + r.mz
  end
  local function resta(n, fx, fy, m)
    s[n][1], s[n][2], s[n][3] = s[n][1] - fx, s[n][2] - fy, s[n][3] - m
  end
  for k = 1, g.np do
    for j = 1, g.nv do
      local t = P.de_viga(sol, k, j)
      resta(g.nodo[k][j], -t.N, t.Vi, t.Mi)
      resta(g.nodo[k][j + 1], t.N, t.Vd, t.Md)
    end
    for i = 1, g.nv + 1 do
      local t = P.de_col(sol, k, i)
      resta(g.nodo[k - 1][i], t.Vb, -t.N, t.Mb)
      resta(g.nodo[k][i], t.Vt, t.N, t.Mt)
    end
  end
  return s
end

function P.comprobar(sol, u, op)
  local g, B, f = sol.g, {}, u.F
  local sinFx = op and op.sinFx
  local ef, em = P.esc(sol)
  local tf, tm = 1e-6 * ef, 1e-6 * em

  H(B, "Equilibrio de cada barra")
  local mal = {}
  for k = 1, g.np do
    for j = 1, g.nv do
      local t, L, w = P.de_viga(sol, k, j), g.L[j], sol.w[k][j]
      if abs(t.Vi + t.Vd - w * L) > tf or abs(t.Mi + t.Md + t.Vd * L - w * L * L / 2) > tm then
        mal[#mal + 1] = g.viga[k][j]
      end
    end
    for i = 1, g.nv + 1 do
      local t = P.de_col(sol, k, i)
      if abs(t.Vb + t.Vt) > tf or abs(t.Mb + t.Mt - t.Vt * g.H[k]) > tm then mal[#mal + 1] = g.col[k][i] end
    end
  end
  local bien = #mal == 0
  add(B, bien and "ok" or "mal", bien and "Vigas y columnas en equilibrio."
    or ("No cierran las barras " .. table.concat(mal, ", ") .. "."))

  H(B, "Equilibrio de cada nodo")
  local s = sumas(sol)
  local filas, nodos_bien = {}, true
  for n = 1, g.nn do
    local x = s[n]
    local fx, fy, m = abs(x[1]) <= tf and 0 or x[1], abs(x[2]) <= tf and 0 or x[2], abs(x[3]) <= tm and 0 or x[3]
    if fy ~= 0 or m ~= 0 or (fx ~= 0 and not sinFx) then nodos_bien = false end
    filas[n] = sinFx and { tostring(n), num(fy * f), num(m * f) } or { tostring(n), num(fx * f), num(fy * f), num(m * f) }
  end
  if sinFx then
    Tab(B, { "Nodo", "ΣFy [" .. u.uF .. "]", "ΣM [" .. u.uM .. "]" }, filas)
  else
    Tab(B, { "Nodo", "ΣFx [" .. u.uF .. "]", "ΣFy [" .. u.uF .. "]", "ΣM [" .. u.uM .. "]" }, filas)
  end
  local cuales = sinFx and "ΣFy y ΣM" or "ΣFx, ΣFy y ΣM"
  add(B, nodos_bien and "ok" or "mal", nodos_bien and (cuales .. " = 0 en todos los nodos.")
    or "Hay nodos que no cierran.")

  -- fuerza horizontal que faltaria en cada nivel para cerrar ΣFx (solo sinFx)
  local falta = {}
  for k = 0, g.np do falta[k] = 0 end
  if sinFx then
    for n = 1, g.nn do falta[s[n].k] = falta[s[n].k] - s[n][1] end
    H(B, "ΣFx por nivel")
    Pf(B, "Con N = 0 en las vigas, los cortantes de columna no cierran ΣFx. Es propio de la aproximación.")
    filas = {}
    for k = g.np, 1, -1 do
      filas[#filas + 1] = { tostring(k), num((abs(falta[k]) <= tf and 0 or falta[k]) * f) }
    end
    Tab(B, { "Nivel", "Fx que falta [" .. u.uF .. "]" }, filas)
  end

  H(B, "Equilibrio de todo el pórtico")
  local sx, sy, sm = 0, 0, 0
  local x0, y0 = g.x[1], g.y[0]
  local function suma(x, y, fx, fy, m)
    sx, sy, sm = sx + fx, sy + fy, sm + m + (x - x0) * fy - (y - y0) * fx
  end
  for k = 0, g.np do
    for i = 1, g.nv + 1 do
      local q = sol.P[k][i]
      suma(g.x[i], g.y[k], q.fx, q.fy, q.mz)
    end
    if k > 0 then
      suma(x0, g.y[k], falta[k], 0, 0)
      for j = 1, g.nv do
        suma((g.x[j] + g.x[j + 1]) / 2, g.y[k], 0, -sol.w[k][j] * g.L[j], 0)
      end
    end
  end
  for i = 1, g.nv + 1 do
    local r = sol.R[g.nodo[0][i]]
    suma(g.x[i], y0, r.rx, r.ry, r.mz)
  end
  local ancho = max(g.x[g.nv + 1] - x0, g.y[g.np] - y0)
  local todo = true
  for k, v in ipairs({ sx, sy, sm }) do
    if abs(v) <= 1e-6 * (k == 3 and max(em, ef * ancho) * (g.nn) or ef * g.nn) then v = 0 end
    todo = todo and v == 0
    Ec(B, ({ "ΣFx", "ΣFy", "ΣM" })[k] .. " = " .. num(v * f) .. " " .. (k == 3 and u.uM or u.uF))
  end
  Pf(B, "Momentos respecto a la base del eje 1.")
  if sinFx then Pf(B, "Incluye la Fx que falta en cada nivel.") end
  add(B, todo and "ok" or "mal", todo and "El pórtico está en equilibrio." or "El pórtico no cierra.")
  return B, bien and nodos_bien and todo
end

function P.comparar(B, sol, res, u)
  local f = u.F
  local _, em = P.esc(sol)
  local mayor = 0
  for _, rb in ipairs(res.barras) do mayor = max(mayor, abs(rb.fl[3]), abs(rb.fl[6])) end
  if mayor <= 1e-9 * em then mayor = em end
  H(B, "Comparación con rigidez")
  Pf(B, "Informativa: un método aproximado no tiene por qué coincidir. Rigidez usa todas las cargas.")
  local filas = {}
  for e, b in ipairs(sol.g.modelo.barras) do
    local _, _, Mi, _, _, Mj = P.app(sol, e)
    local rb = res.barras[e]
    for k, x in ipairs({ { b.ni, Mi, -rb.fl[3] }, { b.nj, Mj, rb.fl[6] } }) do
      local a, r = limpio(x[2], em), limpio(x[3], em)
      local d = limpio((a - r) / mayor * 100, 1e4)
      filas[#filas + 1] = { k == 1 and tostring(e) or "", tostring(x[1]), num(a * f), num(r * f),
        string.format("%.1f", abs(d) < 0.05 and 0 or d) }
    end
  end
  Tab(B, { "Barra", "Nodo", "M aprox.", "M rigidez", "dif. %" }, filas)
  Pf(B, "M en " .. u.uM .. ". dif. % = (aprox. − rigidez) / mayor |M| de rigidez.")
end

function P.cap_comprob(sol, res, u, op)
  local B = P.comprobar(sol, u, op)
  if res and res.barras then P.comparar(B, sol, res, u) end
  return B
end

return P
