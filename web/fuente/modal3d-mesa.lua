-- modal3d-mesa.lua - Solo para la web: plantillas «Proyecto de Dinámica» (edificios de balsa del ensayo en mesa vibratoria, IC-0502)
-- y los cálculos para comparar el modelo con lo que midió cada estudiante. No toca modal3d/src. La pantalla está en modal3d/mesa.js.
-- El movimiento de la mesa es en X; los arriostres van en los planos perpendiculares.
local E, Z, H, D, U = require("ui.estado"), require("ui.lienzo"), require("ui.herramientas"), require("ui.dialogo"), require("ui.unidades")
local M, A, MO, V, S, Pn = require("core.modelo"), require("core.analisis"), require("core.modal"), require("core.vibra"), require("core.sismo"), require("ui.paneles")
local abs, sqrt, max, min, pi = math.abs, math.sqrt, math.max, math.min, math.pi
local Nm = require("core.norma")
local GRUPO = "Proyecto de Dinámica"
local BASE, CERCA = 0.07, 0.05                      -- largo del refuerzo sobre la base y a cada lado de los nodos

local function falla(s) error({ msg = s }) end
local function n3(x) return (string.format("%.3g", x)) end

-- ------------------------------------------------------------ límites del enunciado (m, kg)
local TIPOS = {
  { nom = "esbelto", h = { 0.40, 0.50 }, H = { 0.80, 1.00 } },
  { nom = "chato", h = { 0.15, 0.20 }, H = { 0.30, 0.40 } },
}

-- ------------------------------------------------------------ modelo
-- v = { tipo, lx, ly, h1, h2 (m), c, vb, vh (m), E (GPa), m1, m2 (kg), ref = 1 sin refuerzo | 2 a los lados | 3 en la dirección del movimiento }
local function generar(v)
  if v.h1 < BASE + CERCA + 0.02 or v.h2 < 2 * CERCA + 0.02 then
    if v.ref > 1 then return "Con refuerzo, cada nivel debe medir al menos 14 cm" end
  end
  local m = M.nuevo("3D")
  m.nom = "Edificio " .. TIPOS[v.tipo].nom
  local z1, z2, c = v.h1, v.h1 + v.h2, v.c
  local mm = function(a, b) return n3(a * 1000) .. "x" .. n3(b * 1000) end
  m.mats = { { nom = "Balsa (E supuesto)", E = v.E * 1e6, nu = 0.3, g = 1.5 } }
  m.secs = { { nom = "Viga " .. mm(v.vb, v.vh), forma = "rect", b = v.vb, h = v.vh, mat = 1 }, { nom = "Columna " .. mm(c, c), forma = "rect", b = c, h = c, mat = 1 }, { nom = "Arriostre " .. mm(c, c), forma = "rect", b = c, h = c, mat = 1 } }
  if v.ref > 1 then                                 -- en las columnas, h va en X (la dirección del movimiento)
    local b, h = v.ref == 2 and 3 * c or c, v.ref == 3 and 3 * c or c
    m.secs[4] = { nom = "Columna reforzada " .. mm(b, h), forma = "rect", b = b, h = h, mat = 1 }
  end
  m.casos, m.combos, m.masa = { { nom = "CP", pp = 1 } }, {}, { 1 }
  m.ejes, m.pisos = { x = { 0, v.lx }, y = { 0, v.ly } }, { { z = z1, d = true }, { z = z2, d = true } }
  m.pd.f = { 1 }
  m.sis = Nm.nueva()
  m.sis.xi = 0.02
  local P = { { 0, 0 }, { v.lx, 0 }, { v.lx, v.ly }, { 0, v.ly } }
  local N, z = { [0] = {}, {}, {} }, { [0] = 0, z1, z2 }
  for p = 0, 2 do for i = 1, 4 do N[p][i] = M.nudo(m, P[i][1], P[i][2], z[p]) end end
  for i = 1, 4 do                                   -- columnas, por tramos si llevan refuerzo
    local x, y = P[i][1], P[i][2]
    if v.ref > 1 then
      local z = { 0, BASE, z1 - CERCA, z1, z1 + CERCA, z2 - CERCA, z2 }
      local s = { 4, 2, 4, 4, 2, 4 }
      for q = 1, 6 do M.barra(m, M.nudo(m, x, y, z[q]), M.nudo(m, x, y, z[q + 1]), s[q]) end
    else M.barra(m, N[0][i], N[1][i], 2); M.barra(m, N[1][i], N[2][i], 2) end
  end
  for p = 1, 2 do
    for i = 1, 4 do M.barra(m, N[p][i], N[p][i % 4 + 1], 1) end
    for _, q in ipairs({ { 1, 4 }, { 2, 3 } }) do   -- aspas en x = 0 y en x = lx
      M.barra(m, N[p - 1][q[1]], N[p][q[2]], 3, { cer = true }); M.barra(m, N[p - 1][q[2]], N[p][q[1]], 3, { cer = true })
    end
    for i = 1, 4 do m.cn[#m.cn + 1] = { c = 1, n = N[p][i], f = { 0, 0, -v["m" .. p] * A.G / 4000, 0, 0, 0 } } end
  end
  M.empotrar(m)
  m.mesa = v.tipo
  return m
end

local real = E.abrir                                -- la miniatura de la plantilla usa otra función y no debe cambiar las unidades
local function plantilla(tipo, d)
  local function c(id, etq, valor) return { id = id, etq = etq, valor = valor, min = 1e-6 } end
  return { GRUPO .. ": Edificio " .. TIPOS[tipo].nom, function()
    D.form({ titulo = "Edificio " .. TIPOS[tipo].nom, campos = {
      c("lx", "Planta en el sentido del movimiento, X (cm)", d.lx), c("ly", "Planta en el otro sentido, Y (cm)", d.ly), c("h1", "Altura del primer nivel (cm)", d.h), c("h2", "Altura del segundo nivel (cm)", d.h),
      c("c", "Lado de la columna (mm)", 6), { id = "ref", etq = "Refuerzo de las columnas", tipo = "opcion", opciones = { "sin refuerzo", "dos piezas a los lados", "dos piezas hacia el movimiento" }, valor = d.ref },
      c("vb", "Ancho de las vigas (mm)", 6), c("vh", "Alto de las vigas (mm)", 12), c("E", "E de la balsa (GPa)", 3.5),
      { id = "m1", etq = "Masa del piso 1 (kg)", valor = 1, min = 0.001 }, { id = "m2", etq = "Masa del piso 2 (kg)", valor = 1, min = 0.001 },
    }, aceptar = function(v)
      local m = generar({ tipo = tipo, lx = v.lx / 100, ly = v.ly / 100, h1 = v.h1 / 100, h2 = v.h2 / 100, c = v.c / 1000, vb = v.vb / 1000, vh = v.vh / 1000, E = v.E, m1 = v.m1, m2 = v.m2, ref = v.ref })
      if type(m) == "string" then return m end
      H.modelar(); E.abrir(m); Z.caso = 1
      if E.abrir == real then U.set("N-cm"); Pn.unidades()
      else for _, b in ipairs(m.barras) do b.cer = nil end end   -- los círculos de las rótulas no caben en la miniatura
      H.vista("3D")
      H.aviso(m.nom .. ": " .. #m.nudos .. " nudos, " .. #m.barras .. " barras")
    end })
  end }
end
H.plantillas[#H.plantillas + 1] = plantilla(1, { lx = 16, ly = 16, h = 40, ref = 2 })
H.plantillas[#H.plantillas + 1] = plantilla(2, { lx = 16, ly = 15, h = 16, ref = 1 })

-- ------------------------------------------------------------ requisitos del enunciado, medidos en el modelo abierto
local function revisar(m, an, niv, tipo)
  local r = LISTA.de()
  local function pon(ok, s) r[#r + 1] = { ok = ok and true or false, s = s } end
  local function en(x, a, b) return x > a - 1e-6 and x < b + 1e-6 end
  local a, b = { 1 / 0, 1 / 0 }, { -1 / 0, -1 / 0 }
  for n, o in ipairs(m.nudos) do if an.usado[n] then for d = 1, 2 do a[d], b[d] = min(a[d], o[d]), max(b[d], o[d]) end end end
  local x, y, t = b[1] - a[1], b[2] - a[2], TIPOS[tipo]
  pon(en(max(x, y), 0.15, 0.20) and en(min(x, y), 0.14, 0.17), "Planta de " .. n3(100 * x) .. " por " .. n3(100 * y) .. " cm (de 15 a 20 cm por de 14 a 17 cm)")
  pon(#niv == 2, #niv .. (#niv == 1 and " nivel" or " niveles") .. " (deben ser 2)")
  local alt, bien = {}, true
  for i, p in ipairs(niv) do alt[i] = n3(100 * p.h); bien = bien and en(p.h, t.h[1], t.h[2]) end
  pon(bien, "Niveles de " .. table.concat(alt, " y ") .. " cm (de " .. 100 * t.h[1] .. " a " .. 100 * t.h[2] .. " cm)")
  if tipo == 1 then local h = niv[#niv].z - niv.base; pon(en(h, t.H[1], t.H[2]), "Altura total de " .. n3(100 * h) .. " cm (de 80 a 100 cm)") end
  local lado, enX, enY = 0, false, false
  for k, q in ipairs(m.barras) do
    local i, j, s = m.nudos[q.i], m.nudos[q.j], m.secs[q.s]
    local dx, dy, dz = abs(i[1] - j[1]), abs(i[2] - j[2]), abs(i[3] - j[3])
    if dz > 1e-4 then
      if dx > 1e-4 then enX = true elseif dy > 1e-4 then enY = true
      elseif s.forma == "rect" then local g = max(s.b, s.h); if lado == 0 or g < lado then lado = g end end
    end
  end
  if lado > 0 then pon(lado < 0.006 + 1e-6, "Columnas de " .. n3(1000 * lado) .. " mm de lado, sin contar el refuerzo (hasta 6 mm)") end
  pon(not enX, enX and "Hay arriostres en el sentido del movimiento, X (no se permiten)" or "Sin arriostres en el sentido del movimiento, X")
  pon(enY, enY and "Con arriostres en el otro sentido, Y" or "Faltan los arriostres en el otro sentido, Y")
  local mt = 0                                      -- los discos: lo cargado en los nudos, sin el peso de la madera
  for _, c in ipairs(m.cn) do mt = mt - (c.f[3] or 0) * 1000 / A.G end
  if mt > 0 then pon(en(mt, 1.999, 3.001), "Masa agregada de " .. n3(mt) .. " kg (de 2 a 3 kg)") end
  return r
end

-- ------------------------------------------------------------ teoría del modelo abierto (sin marcarlo como calculado)
local guardada
local function teoria()
  if guardada and guardada.ver == E.ver and guardada.m == E.m then return guardada end
  local m = E.m
  if #m.barras == 0 then falla("Abra primero una de las plantillas «" .. GRUPO .. "» o dibuje su edificio.") end
  if m.tipo == "XY" then falla("Una parrilla no se puede comparar con el ensayo en la mesa vibratoria.") end
  if #m.nudos > 400 then falla("Este modelo es muy grande para esta comparación. Use un edificio de hasta 400 nudos.") end
  local an, e = E.an, nil
  if not an then an, e = A.resolver(m) end
  if not an then falla(e.msg) end
  local niv = S.niveles(an)
  if #niv == 0 then falla("Defina los pisos del edificio en Ejes y pisos: el techo es el más alto.") end
  local mod = MO.modos(an, 12, nil, { mz = m.sis.mz })
  if not mod then falla("El modelo no tiene masa. Póngala como carga vertical en el caso CP o como peso adicional en los nudos.") end
  for i, p in ipairs(niv) do p.M = 0 end
  for n, q in pairs(an.mn) do                       -- masa de cada nudo, al piso más cercano (en kg)
    local z, k, d = m.nudos[n][3], nil, abs(m.nudos[n][3] - niv.base)
    for i, p in ipairs(niv) do if abs(z - p.z) <= d then k, d = i, abs(z - p.z) end end
    if k then niv[k].M = niv[k].M + 1000 * q end
  end
  for _, d in ipairs(an.dia) do
    local z = m.nudos[d.nudos[1]][3]
    for _, p in ipairs(niv) do if abs(p.z - z) < 1e-3 then p.M = p.M + 1000 * d.M end end
  end
  local L = LISTA.de()
  local h = { an = an, mod = mod, d = 1, niv = niv }
  for i = 1, #niv do V.piso(setmetatable({ n = 0 }, { __index = h }), i, "u") end   -- deja en niv[i].rep el nudo que representa al piso
  for k = 1, mod.n do
    if mod.pm[k][1] > 1e-4 then
      local c = LISTA.de()
      for i, p in ipairs(niv) do c[i] = mod.G[k][1] * A.desp(an, { u = mod.phi[k] }, p.rep)[1] end
      L[#L + 1] = { f = mod.f[k], c = c, pm = mod.pm[k][1] }
    end
  end
  if #L == 0 then falla("El modelo no tiene modos de vibración en X, el sentido del movimiento de la mesa.") end
  local tipo = m.mesa or (niv[1].h > 0.3 and 1 or 2)
  local N, Es = LISTA.de(), 0
  for i, p in ipairs(niv) do N[i] = { z = p.z - niv.base, h = p.h, M = p.M } end
  for _, b in ipairs(m.barras) do Es = max(Es, m.mats[m.secs[b.s].mat].E) end
  guardada = { ver = E.ver, m = m, r = { nom = m.nom, tipo = tipo, mesa = m.mesa and true or false, modos = L, niv = N, E = Es / 1e6, xi = m.sis.xi, rev = revisar(m, an, niv, tipo) } }
  return guardada
end
function API.mesa_teoria() return teoria().r end

-- cambia E de todos los materiales para que las frecuencias suban o bajen a la vez; se puede deshacer
function API.mesa_E(k)
  if not (k > 0 and k < 1e4) then falla("Con esa frecuencia no se puede ajustar E.") end
  E.guardar_paso()
  for _, q in ipairs(E.m.mats) do q.E = q.E * k end
  H.modelar(); E.cambio()
  return API.suelta()
end

-- ------------------------------------------------------------ dos masas y dos resortes: m en kg, k en N/m, f en Hz
function API.mesa_corte(m1, m2, k1, k2)
  if not (m1 > 0 and m2 > 0 and k1 > 0 and k2 > 0) then falla("Las masas y las rigideces deben ser mayores que 0.") end
  local r = V.corte({ m1, m2 }, { k1, k2 })
  local L = LISTA.de()
  for k = 1, 2 do L[k] = { f = r.w[k] / (2 * pi), c = LISTA.de({ r.G[k] * r.phi[k][1], r.G[k] * r.phi[k][2] }), pm = r.Me[k] / r.mt } end
  return { modos = L, k1 = k1, k2 = k2 }
end
-- k1 y k2 a partir de las dos frecuencias medidas: k2²(1/m1 + 1/m2) − S·k2 + P·m2 = 0, con S = λ1 + λ2 y P = λ1·λ2
function API.mesa_retro(m1, m2, f1, f2)
  if not (m1 > 0 and m2 > 0 and f1 > 0) then falla("Las masas y la frecuencia deben ser mayores que 0.") end
  local l1, r = (2 * pi * f1) ^ 2, { pares = LISTA.de() }
  local b = m1 + 2 * m2                             -- k1 = k2 = k, solo con f1: m1·m2·λ² − (m1 + 2·m2)·k·λ + k² = 0
  r.k = l1 * (b + sqrt(b * b - 4 * m1 * m2)) / 2
  if not f2 then return r end
  if f2 <= f1 then falla("La segunda frecuencia debe ser mayor que la primera.") end
  local l2 = (2 * pi * f2) ^ 2
  local s, p, a = l1 + l2, l1 * l2, 1 / m1 + 1 / m2
  local q = 2 * sqrt(1 + m2 / m1)
  r.min = (q + sqrt(q * q - 4)) / 2
  local di = s * s - 4 * a * p * m2
  if di < 0 then return r end
  for _, g in ipairs({ -1, 1 }) do
    local k2 = (s + g * sqrt(di)) / (2 * a)
    r.pares[#r.pares + 1] = { k1 = p * m1 * m2 / k2, k2 = k2 }
  end
  if abs(math.log(r.pares[2].k1 / r.pares[2].k2)) < abs(math.log(r.pares[1].k1 / r.pares[1].k2)) then r.pares[1], r.pares[2] = r.pares[2], r.pares[1] end
  return r
end

-- ------------------------------------------------------------ respuesta en el techo. modos = { { f (Hz), c = Γ·φ del techo, xi }, ... }
local function valida(L) for _, q in ipairs(L) do if not (q.xi >= 0 and q.xi < 1) then falla("El amortiguamiento debe ser menor que 100 %.") end end end
-- transmisibilidad: amplitud absoluta del techo entre la de la mesa, |1 + Σ c·β²/(1 − β² + 2iξβ)|
local function tr(L, f)
  local re, im = 1, 0
  for _, q in ipairs(L) do
    local b = f / q.f
    local x, y = 1 - b * b, 2 * q.xi * b
    local d = max(x * x + y * y, 1e-18)
    re, im = re + q.c * b * b * x / d, im - q.c * b * b * y / d
  end
  return sqrt(re * re + im * im)
end
function API.mesa_tr(L, f0, f1)
  valida(L)
  local fs = {}
  for i = 0, 400 do fs[#fs + 1] = f0 + (f1 - f0) * i / 400 end
  for _, q in ipairs(L) do for i = -30, 30 do local f = q.f * (1 + i * max(q.xi, 0.002) / 6); if f > f0 and f < f1 then fs[#fs + 1] = f end end end   -- más puntos en los picos
  table.sort(fs)
  local x, y = LISTA.de(), LISTA.de()
  for i, f in ipairs(fs) do x[i], y[i] = f, tr(L, f) end
  return { x = x, y = y }
end
function API.mesa_tr_en(L, F) valida(L); local r = LISTA.de(); for i, f in ipairs(F) do r[i] = tr(L, f) end return r end

-- a: aceleración de la mesa en g. Devuelve el desplazamiento relativo del techo (mm) y su aceleración absoluta (g)
function API.mesa_sismo(L, a, dt)
  valida(L)
  if #a < 3 or not (dt > 0) then falla("El registro de aceleración está vacío.") end
  local f, u, ac = {}, LISTA.de(), LISTA.de()
  local resto = 1
  for _, q in ipairs(L) do resto = resto - q.c end
  for i = 1, #a do f[i] = -a[i] * A.G; u[i], ac[i] = 0, a[i] * resto end
  for _, q in ipairs(L) do
    local w = 2 * pi * q.f
    local x, v = V.integrar(w, q.xi, dt, f)
    for i = 1, #a do u[i] = u[i] + 1000 * q.c * x[i]; ac[i] = ac[i] - q.c * (2 * q.xi * w * v[i] + w * w * x[i]) / A.G end
  end
  return { u = u, a = ac }
end

-- movimiento del edificio completo en el dibujo, con ese registro
function API.mesa_anima(a, dt, xi, nom)
  if E.m.tipo == "XY" then falla("Una parrilla no tiene sismo horizontal.") end
  H.modelar()
  E.lanzar("Movimiento con el registro", function()
    local mod, e = E.f_modal()
    if not mod then return nil, e end
    E.th = V.historia(E.an, mod, { a = a, dt = dt, nom = nom or "Registro medido" }, xi, 1, E.paso)
    return #E.th.niv > 0 and E.th or nil, { msg = "Defina los pisos del edificio en Ejes y pisos." }
  end, function() H.animar_th() end)
  return API.suelta()
end
MESA = { generar = generar, GRUPO = GRUPO }
