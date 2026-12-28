-- union.lua - Une Estructural y Pórticos en la web. Se carga después del puente de la app de dibujo (motor de Pórticos).
--   API.a_metodos(c)  el modelo con el caso o la combinación c, en el formato de los métodos paso a paso (v2/), o { mal = motivo }
--   API.abrir(t)      abre también los archivos de la versión anterior de Estructural
--   H.plantillas      suma las plantillas de Estructural: viga y pórtico de luces distintas, cercha y arco
local E, Z, H = require("ui.estado"), require("ui.lienzo"), require("ui.herramientas")
local U, M, A, C, S = require("ui.unidades"), require("core.modelo"), require("core.motor"), require("core.cargas"), require("core.seccion")
local T, LG = require("core.plantillas"), require("core.largo")
local abs, sqrt, floor = math.abs, math.sqrt, math.floor

-- ------------------------------------------------------------ de Pórticos a los métodos
local MAX = 60                                    -- nodos: con más, los procedimientos son larguísimos
local function no(s) error({ union = s }) end
local LIB = { "axial", "cortante" }

local function apoyo_de(o, n)
  local ap, a, r = o.ap, (o.ang or 0) % 180, nil
  if ap then
    local x, y, g = ap[1] == 1, ap[2] == 1, ap[3] == 1
    if abs(a) < 1e-9 or x and y then r = { ux = x, uy = y, rz = g }
    elseif abs(a - 90) < 1e-9 then r = { ux = y, uy = x, rz = g }
    elseif (x or y) and not g then r = { ang = y and a or a - 90, dn = 0 }
    elseif g and not (x or y) then r = { ux = false, uy = false, rz = true }
    elseif x or y then no("El apoyo del nodo " .. n .. " está inclinado y no deja girar.") end
  end
  if o.kr then
    local kx, ky, kg = o.kr[1] or 0, o.kr[2] or 0, o.kr[3] or 0
    local t = (o.ka or 0) % 180
    if abs(kx - ky) > 1e-9 * (kx + ky) and t > 1e-9 then
      if abs(t - 90) < 1e-9 then kx, ky = ky, kx else no("El apoyo elástico del nodo " .. n .. " está inclinado.") end
    end
    if r and r.ang then no("El nodo " .. n .. " tiene un rodillo inclinado y un apoyo elástico a la vez.") end
    r = r or {}
    r.kx, r.ky, r.kr = r.ux and 0 or kx, r.uy and 0 or ky, r.rz and 0 or kg
  end
  return r
end
-- asentamiento d (en los ejes del apoyo) por el factor f
local function asiento(ap, o, d, f)
  local a = (o.ang or 0) * math.pi / 180
  if ap.ang then ap.dn = ap.dn + f * (o.ap[2] == 1 and d[2] or d[1] or 0); return end
  local x, y = (o.ap[1] == 1 and d[1] or 0) * f, (o.ap[2] == 1 and d[2] or 0) * f
  ap.dx = (ap.dx or 0) + x * math.cos(a) - y * math.sin(a)
  ap.dy = (ap.dy or 0) + x * math.sin(a) + y * math.cos(a)
  if o.ap[3] == 1 then ap.drz = (ap.drz or 0) + (d[3] or 0) * f end
end

local function carga_de(lis, q, f, k, L, c, s, p)
  local function mete(t) lis[#lis + 1] = t end
  if q.t == "M" then if q.m ~= 0 then mete({ t = "M", a = math.min(q.a, L), m = q.m * f }) end return end
  if q.t == "T" then
    local du, dg = (q.ts + q.ti) / 2 * f, (q.ti - q.ts) * f
    if du ~= 0 or dg ~= 0 then mete({ t = "T", du = du, dg = dg, alfa = p.al > 0 and p.al or nil, h = p.h }) end
    return
  end
  if q.t == "E" then
    if (q.kap or 0) ~= 0 then no("La barra " .. k .. " tiene una curvatura de fabricación.") end
    if (q.dl or 0) ~= 0 then mete({ t = "err", d = q.dl * f }) end
    return
  end
  if q.t == "f" then no("La barra " .. k .. " tiene una carga con forma de función. Use cargas repartidas rectas.") end
  local d, w = q.dir or "G", f
  if d == "A" then
    if q.t == "P" then if q.p ~= 0 then mete({ t = "Pi", a = math.min(q.a, L), p = q.p * f, ang = ((q.ang or 0) + 180) % 360 - 180 }) end return end
  end
  local _, _, pr = C.direccion(q, c, s)
  local D = { G = { { "GY", -1 } }, X = { { "GX", 1 } }, Y = { { "GY", 1 } }, x = { { "LX", 1 } }, y = { { "L", 1 } } }
  local comp = D[d]
  if d == "A" then local a = (q.ang or 0) * math.pi / 180; comp = { { "GX", math.cos(a) }, { "GY", math.sin(a) } } end
  for _, z in ipairs(comp) do
    local v = w * z[2]
    if abs(z[2]) > 1e-12 then
      if q.t == "P" then if q.p ~= 0 then mete({ t = "P", a = math.min(q.a, L), p = q.p * v, dir = z[1] }) end
      else
        local a, b, w1 = q.a or 0, math.min(q.z or L, L), q.w1 * v * pr
        local w2 = (q.w2 or q.w1) * v * pr
        if b - a > 1e-6 and (w1 ~= 0 or w2 ~= 0) then mete({ t = "w", a = a, b = b, w1 = w1, w2 = w2, dir = z[1] }) end
      end
    end
  end
end

local function a_metodos(m, c)
  if #m.barras == 0 then return { vacio = true } end
  if #m.nudos > MAX then no("Los procedimientos paso a paso admiten hasta " .. MAX .. " nodos y esta estructura tiene " .. #m.nudos .. ".") end
  local n = #m.casos
  local F = {}
  for i = 1, n do F[i] = c <= n and (i == c and 1 or 0) or (m.combos[c - n].f[i] or 0) end
  local o, nota = { ver = 1, nodos = {}, barras = {}, cortante = m.op.cort or nil }, LISTA.de()
  local usado = {}
  for _, b in ipairs(m.barras) do usado[b.i], usado[b.j] = true, true end
  for _, r in ipairs(m.res) do usado[r.i], usado[r.j] = true, true end
  for i, q in ipairs(m.nudos) do
    if not usado[i] then no("El nodo " .. i .. " no tiene barras. Bórrelo o únalo a la estructura.") end
    o.nodos[i] = { x = q.x, y = q.y, apoyo = apoyo_de(q, i) }
  end
  for _, q in ipairs(m.as) do
    if F[q.c] ~= 0 and m.nudos[q.n].ap then asiento(o.nodos[q.n].apoyo, m.nudos[q.n], q.d, F[q.c]) end
  end
  for _, q in ipairs(m.cn) do
    if F[q.c] ~= 0 then
      local v = o.nodos[q.n].carga or { fx = 0, fy = 0, mz = 0 }
      v.fx, v.fy, v.mz = v.fx + F[q.c] * (q.f[1] or 0), v.fy + F[q.c] * (q.f[2] or 0), v.mz + F[q.c] * (q.f[3] or 0)
      o.nodos[q.n].carga = v
    end
  end
  local barra = {}
  for k, b in ipairs(m.barras) do
    local p, s = A.prop(m, b), m.secs[b.s]
    if (b.bi or 0) > 0 or (b.bj or 0) > 0 then no("La barra " .. k .. " tiene brazos rígidos.") end
    local rot = { false, false }
    for q, l in ipairs({ b.li or {}, b.lj or {} }) do
      for d = 1, 2 do if l[d] then no("La barra " .. k .. " tiene suelta la fuerza " .. LIB[d] .. " en un extremo.") end end
      if l[3] == 0 then rot[q] = true elseif l[3] and not b.biela then no("La barra " .. k .. " tiene un extremo semirrígido.") end
    end
    local x, y = m.nudos[b.j].x - m.nudos[b.i].x, m.nudos[b.j].y - m.nudos[b.i].y
    local L = sqrt(x * x + y * y)
    local z = { ni = b.i, nj = b.j, tipo = "portico", E = p.E, A = p.EA / p.E, I = p.I, h = p.h, sec = s.nom, mat = m.mats[s.mat].nom,
      nu = m.mats[s.mat].nu, G = p.G, kappa = p.Av and p.Av / p.A or nil, rot_i = rot[1], rot_j = rot[2], cargas = {} }
    barra[k] = { z, p, L, x / L, y / L }
    o.barras[k] = z
    for i = 1, n do
      local pp = F[i] * (m.casos[i].pp or 0) * p.w
      if pp ~= 0 then z.cargas[#z.cargas + 1] = { t = "w", a = 0, b = L, w1 = -pp, w2 = -pp, dir = "GY" } end
    end
  end
  for _, q in ipairs(m.cb) do
    if F[q.c] ~= 0 then local z = barra[q.b]; carga_de(z[1].cargas, q, F[q.c], q.b, z[3], z[4], z[5], z[2]) end
  end
  for k, b in ipairs(m.barras) do
    if b.biela then
      local z = o.barras[k]
      local solo = true
      for _, q in ipairs(z.cargas) do if q.t ~= "T" and q.t ~= "err" then solo = false end end
      if solo then z.tipo = "cercha"; z.rot_i, z.rot_j = false, false else z.rot_i, z.rot_j = true, true end
    end
  end
  for _, r in ipairs(m.res) do
    if (r.ky or 0) ~= 0 or (r.kg or 0) ~= 0 or r.ang then no("El resorte entre los nodos " .. r.i .. " y " .. r.j .. " no trabaja solo a lo largo de su línea.") end
    o.barras[#o.barras + 1] = { ni = r.i, nj = r.j, tipo = "resorte", k = r.kx, E = 2e8, A = 0.01, I = 1e-4, rot_i = false, rot_j = false, cargas = {} }
  end
  if #m.res > 0 then nota[#nota + 1] = "Los resortes entre nodos aparecen como barras después de la " .. #m.barras .. "." end
  if m.op.pd.on then nota[#nota + 1] = "Los métodos son de primer orden: no incluyen P-Delta." end
  if m.op.cort then nota[#nota + 1] = "La deformación por cortante solo entra en los métodos que la incluyen; cada uno lo indica." end
  return { d = { app = "estructural", v = 1, u = U.actual, modelo = o }, nota = nota }
end
UNION = { a_metodos = a_metodos }
function API.a_metodos(c)
  local ok, r = pcall(a_metodos, E.m, c)
  if ok then return r end
  if type(r) == "table" and r.union then return { mal = r.union } end
  error(r, 0)
end
function API.casos()                              -- lo que se puede elegir en los métodos: casos y combinaciones
  local L = LISTA.de()
  for i = 1, #E.m.casos do L[i] = "Caso " .. E.m.casos[i].nom end
  for i = 1, #E.m.combos do L[#L + 1] = E.m.combos[i].nom end
  return { L = L, k = Z.r and Z.r.c or Z.caso, ver = E.ver, uni = U.actual }
end

-- ------------------------------------------------------------ de Estructural a Pórticos
-- secc(k, b, a, z) -> índice de una sección ya definida; sin ella se crean materiales y secciones con E, A e I de cada barra
local function de_estructural(v, secc)
  local m, pierde = M.nuevo(), {}
  local falta = function(s) pierde[s] = true end
  for i, q in ipairs(v.nodos) do
    local o = { x = q.x, y = q.y }
    m.nudos[i] = o
    local a = q.apoyo
    if a then
      if a.ang then
        o.ap, o.ang = { 0, 1, 0 }, a.ang
        if (a.dn or 0) ~= 0 then m.as[#m.as + 1] = { c = 1, n = i, d = { 0, a.dn, 0 } } end
      else
        if a.ux or a.uy or a.rz then o.ap = { a.ux and 1 or 0, a.uy and 1 or 0, a.rz and 1 or 0 } end
        local r = { a.ux and 0 or a.kx or 0, a.uy and 0 or a.ky or 0, a.rz and 0 or a.kr or 0 }
        if r[1] ~= 0 or r[2] ~= 0 or r[3] ~= 0 then o.kr = r end
        local d = { a.ux and a.dx or 0, a.uy and a.dy or 0, a.rz and a.drz or 0 }
        if d[1] ~= 0 or d[2] ~= 0 or d[3] ~= 0 then m.as[#m.as + 1] = { c = 1, n = i, d = d } end
      end
    end
    local f = q.carga
    if f and (f.fx ~= 0 or f.fy ~= 0 or f.mz ~= 0) then m.cn[#m.cn + 1] = { c = 1, n = i, f = { f.fx, f.fy, f.mz } } end
  end
  local EA, EI, vistos, mats = 0, 0, {}, {}
  if not secc then
    m.mats, m.secs = {}, {}
    for _, b in ipairs(v.barras) do if b.tipo == "portico" or b.tipo == "cercha" then EA, EI = math.max(EA, b.E * b.A), math.max(EI, b.E * b.I) end end
  end
  local function seccion(b)
    local Ex, Ar, In, nom, h = b.E, b.A, b.I, b.sec, b.h
    if b.tipo == "rigida" then nom = "Rígida"; Ar, In = 1e4 * (EA > 0 and EA / Ex or Ar), 1e4 * (EI > 0 and EI / Ex or In) end
    if b.rel then falta("EI relativo: los desplazamientos salen multiplicados por 1/EI"); Ex, In, nom = 1, b.EI, "EI = " .. b.EI; Ar = 1e4 * b.EI end
    local al
    for _, q in ipairs(b.cargas or {}) do if q.t == "T" then al = q.alfa or 1.2e-5 end end
    local conc = tostring(b.mat or ""):lower():find("concreto")
    al = al or (conc and 1e-5 or 1.2e-5)
    local km = Ex .. "|" .. al .. "|" .. tostring(b.mat)
    if not mats[km] then
      m.mats[#m.mats + 1] = { nom = b.mat or "Material " .. #m.mats + 1, E = Ex, nu = b.nu or (conc and 0.2 or 0.3), g = conc and 24 or 77, al = al }
      mats[km] = #m.mats
    end
    local ks = table.concat({ km, Ar, In, tostring(nom), tostring(h) }, "|")
    if not vistos[ks] then
      local k = b.kappa or b.ks
      m.secs[#m.secs + 1] = { nom = nom or "Sección " .. #m.secs + 1, forma = "datos", A = Ar, I = In, h = h or 0.3, Av = k and k * Ar or nil, mat = mats[km] }
      vistos[ks] = #m.secs
    end
    return vistos[ks], al, h or 0.3
  end
  local DIR = { GX = "X", GY = "Y", LX = "x", L = "y" }
  for _, b in ipairs(v.barras) do
    if b.tipo == "resorte" then m.res[#m.res + 1] = { i = b.ni, j = b.nj, kx = b.k, ky = 0, kg = 0 }
    else
      local s, al, h
      if secc then s = secc(b, v.nodos[b.ni], v.nodos[b.nj]) else s, al, h = seccion(b) end
      m.barras[#m.barras + 1] = { i = b.ni, j = b.nj, s = s, biela = b.tipo == "cercha" or nil, inx = b.tipo == "rigida" or nil,
        li = b.rot_i and b.tipo ~= "cercha" and { [3] = 0 } or nil, lj = b.rot_j and b.tipo ~= "cercha" and { [3] = 0 } or nil }
      local k = #m.barras
      for _, q in ipairs(b.cargas or {}) do
        local n = { c = 1, b = k }
        if q.t == "P" then n.t, n.a, n.p, n.dir = "P", q.a, q.p, DIR[q.dir]
        elseif q.t == "Pi" then n.t, n.a, n.p, n.dir, n.ang = "P", q.a, q.p, "A", q.ang
        elseif q.t == "M" then n.t, n.a, n.m = "M", q.a, q.m
        elseif q.t == "w" then n.t, n.a, n.z, n.w1, n.w2, n.dir = "w", q.a, q.b, q.w1, q.w2, DIR[q.dir]
        elseif q.t == "wp" then n.t, n.a, n.z, n.w1, n.w2, n.dir, n.proy = "w", q.a, q.b, q.w1, q.w2, q.proy == "V" and "X" or "Y", true
        elseif q.t == "T" then
          local r = (q.alfa or 1.2e-5) / (al or 1.2e-5)
          local dg = q.dg ~= 0 and q.dg * r * (h or 0.3) / (q.h or h or 0.3) or 0
          n.t, n.ts, n.ti = "T", q.du * r - dg / 2, q.du * r + dg / 2
        elseif q.t == "err" then n.t, n.dl, n.kap = "E", q.d, 0
        else n = nil; falta("los momentos repartidos, que esta versión no tiene") end
        if n and n.dir == "Y" and (n.p or n.w1 or 0) <= 0 and (n.w2 or 0) <= 0 then   -- hacia abajo se escribe positiva, como las que se ponen en esta app
          n.dir, n.p, n.w1, n.w2 = "G", n.p and -n.p, n.w1 and -n.w1, n.w2 and -n.w2
        end
        if n then m.cb[#m.cb + 1] = n end
      end
    end
  end
  if #m.secs == 0 then local d = M.nuevo(); m.mats, m.secs = d.mats, d.secs end
  M.orientar(m)
  if v.cortante then m.op.cort = true end
  local X, Y = {}, {}
  if v.grilla then X, Y = v.grilla.x, v.grilla.y
  else
    local function ejes(e)                        -- hasta 12 ejes por las coordenadas de los nodos
      local t, r = {}, {}
      for _, q in ipairs(m.nudos) do t[#t + 1] = q[e] end
      table.sort(t)
      for _, x in ipairs(t) do if #r == 0 or x - r[#r] > 1e-4 then r[#r + 1] = x end end
      return #r <= 12 and r or { r[1], r[#r] }
    end
    X, Y = ejes("x"), ejes("y")
  end
  if #X > 0 and #Y > 0 then m.ejes = { x = COPIA(X), y = COPIA(Y) } end
  local L = {}
  for s in pairs(pierde) do L[#L + 1] = s end
  return m, #L > 0 and table.concat(L, "; ") or nil
end
UNION.de_estructural = de_estructural

local abrir = API.abrir
function API.abrir(t)
  if type(t) == "table" and t.app == "estructural" then
    if type(t.modelo) ~= "table" or type(t.modelo.nodos) ~= "table" or type(t.modelo.barras) ~= "table" then error({ msg = "Este archivo está incompleto." }) end
    local ok, m, falta = pcall(de_estructural, t.modelo)
    if not ok then error({ msg = "No se pudo leer la estructura de este archivo." }) end
    m.nom = "Estructura"
    local s = abrir({ app = APP.id, m = m, cfg = { u = t.u } })
    if falta then s.msg = "Revise el modelo: el archivo tenía " .. falta end
    return s
  end
  return abrir(t)
end

-- ------------------------------------------------------------ plantillas de Estructural
local function campo(q, etq, val)
  local r = { id = q.id, etq = etq, tipo = q.tipo ~= "num" and q.tipo or nil, opciones = q.opciones }
  if q.tipo == "opcion" then r.valor = val or q.valor
  elseif q.tipo == "lista" then
    r.tipo, r.largo, r.etq = "texto", 60, etq .. " (" .. U.lu .. ")"
    r.valor = (val or q.valor):gsub("[%d%.]+", function(x) return string.format("%.4g", tonumber(x) * U.factor("long")) end):gsub(",", "")
  elseif q.cant then r.valor = (val or q.valor or 0) * U.factor(q.cant); r.etq = etq .. " (" .. U.etiqueta(q.cant) .. ")"
  else r.valor = val or q.valor or 0 end
  return r
end
local NOM = { luces = "Luces", ini = "Apoyo inicial", int = "Apoyos interiores", fin = "Apoyo final", vi = "Volado izquierdo", vd = "Volado derecho", w = "w", vanos = "Vanos", pisos = "Alturas", base = "Bases",
  tipo = "Tipo", cordon = "Cordón superior", luz = "Luz total", alt = "Altura", alt0 = "Altura en los extremos", n = "Paneles", carga = "Cordón cargado", forma = "Forma", flecha = "Flecha", ap = "Apoyos" }
local W0 = { viga = 10, portico = 20, cercha = 5, arco = 10 }
local function hacer_plantilla(id, v)
  local d, x = T.buscar(id), {}
  for _, q in ipairs(d.campos) do
    local y = v[q.id]
    if q.tipo == "lista" then                    -- "3x5 4", "3@5, 4" o "5 5 5 4", en la unidad de longitud elegida
      y = y:gsub("(%d)%s*[xX]%s*(%d)", "%1@%2"):gsub("([%d%.]+)(@?)", function(a, r) return r == "@" and a .. "@" or string.format("%.10g", (tonumber(a) or 0) / U.factor("long")) end)
    elseif q.cant then y = y / U.factor(q.cant) end
    x[q.id] = y
  end
  LG.f, LG.u = U.factor("long"), U.lu
  local g, e = T.generar(id, x)
  if not g then return (e:gsub("H extremos", "La altura en los extremos")) end
  local m = de_estructural(g, function(b, p, q)
    if id == "cercha" then return 3 end
    return id == "portico" and abs(p.x - q.x) < 1e-6 and 2 or 1
  end)
  if id == "arco" then                           -- la carga queda por metro horizontal, como se escribió
    m.cb = {}
    if x.w ~= 0 then for k = 1, #m.barras do m.cb[k] = { c = 1, b = k, t = "w", dir = "G", proy = true, w1 = x.w } end end
    m.ejes = { x = { 0, x.luz / 2, x.luz }, y = { 0, x.flecha } }
  else for _, q in ipairs(m.cb) do if q.dir == "Y" then q.dir, q.w1, q.w2, q.a, q.z = "G", -q.w1, nil, nil, nil end end end
  m.nom = ({ viga = "Viga", portico = "Pórtico", cercha = "Cercha", arco = "Arco" })[id]
  return m
end
local pos = #H.plantillas                         -- antes del ejercicio completo, que va al final
for _, q in ipairs({ { "Viga con tramos distintos", "viga" }, { "Pórtico con vanos distintos", "portico" }, { "Cercha plana o a dos aguas", "cercha" }, { "Arco", "arco" } }) do
  local id = q[2]
  table.insert(H.plantillas, pos, { q[1], function()
    local r = {}
    for i, c in ipairs(T.buscar(id).campos) do r[i] = campo(c, id == "arco" and c.id == "n" and "Número de barras" or NOM[c.id], c.id == "w" and W0[id] or c.id == "alt0" and 1 or nil) end
    return r
  end, function(v) return hacer_plantilla(id, v) end })
  pos = pos + 1
end
