-- carton.lua - Secciones de cartón por barra y carga de colapso del puente de «Mecánica del Sólido II» (IC-0610, UCR).
-- Se carga en Estructural después de union.lua y antes de solidos2.lua.
--   m.carton = { e (mm), kt (kgf por mm de ancho), t10, t6 = { kgf a 50, 100, 160 y 200 mm } }
--   s.carton = { t = "10x10" | "6x10" | "otro" | "tiras", b, h (mm), R (kgf), a (ancho de tira, mm), n (tiras) }
--   CARTON.colapso(m, c) -> { lam, P, filas, falla, ... } | nil, motivo      CARTON.repartir(m, c, op) tubos a compresión, tiras a tensión
-- El módulo de elasticidad vive en el material de las secciones de cartón: editarlo en Materiales también cuenta.
-- Resistencias iniciales: líneas de tendencia de los ensayos históricos en la presentación del curso.
local E, H, U, D, W, M, A, S = require("ui.estado"), require("ui.herramientas"), require("ui.unidades"), require("ui.dialogo"), require("ui.visor"), require("core.modelo"), require("core.motor"), require("core.seccion")
local abs, min, max, floor, pi, fmt = math.abs, math.min, math.max, math.floor, math.pi, string.format
local KGF, MM, MPA = 9.80665e-3, 1e-3, 1e3
local LARGOS = { 50, 100, 160, 200 }
local E0, e0 = 3000, 0.3                                       -- supuestos: el enunciado no los da
local function tendencia(a, b) local t = {}; for i, x in ipairs(LARGOS) do t[i] = floor((a - b * x) * 100 + 0.5) / 100 end return t end
local function nuevo() return { e = e0, kt = 0.533, t10 = tendencia(4.8052, 0.0109), t6 = tendencia(4.314, 0.0093) } end
local function n3(x) return (fmt("%.3g", x)) end
local function material(m)                                     -- índice del material de cartón; lo crea si no está
  for _, s in ipairs(m.secs) do if s.carton then return s.mat end end
  for i, q in ipairs(m.mats) do if q.nom:sub(1, 7) == "Cartón" then return i end end
  m.mats[#m.mats + 1] = { nom = "Cartón", E = E0 * MPA, nu = 0.3, g = 7, al = 1e-5 }
  return #m.mats
end
local function modulo(m)                                       -- E actual en MPa, sin crear nada
  for _, s in ipairs(m.secs) do if s.carton then return m.mats[s.mat].E / MPA end end
  for _, q in ipairs(m.mats) do if q.nom:sub(1, 7) == "Cartón" then return q.E / MPA end end
  return E0
end
local function medidas(s, e)                                   -- geometría de la sección con láminas de e mm
  local q = s.carton
  if q.t == "tiras" then s.forma, s.b, s.h, s.tf, s.tw = "rect", q.n * e * MM, q.a * MM, nil, nil
  else s.forma, s.b, s.h, s.tf, s.tw = "cajon", q.b * MM, q.h * MM, e * MM, e * MM end
end
local function nombre(q)
  if q.t == "10x10" then return "Tubo 10×10" elseif q.t == "6x10" then return "Tubo 6×10"
  elseif q.t == "otro" then return "Tubo " .. n3(q.b) .. "×" .. n3(q.h) .. " (" .. n3(q.R) .. " kgf)" end
  return n3(q.n) .. (q.n == 1 and " tira de " or " tiras de ") .. n3(q.a) .. " mm"
end
local TUBO = { ["10x10"] = { t = "10x10", b = 10, h = 10 }, ["6x10"] = { t = "6x10", b = 6, h = 10 } }
local function seccion(m, q)                                   -- índice de la sección; la reutiliza si ya existe
  m.carton = m.carton or nuevo()
  local nom = nombre(q)
  for i, s in ipairs(m.secs) do if s.carton and s.nom == nom then return i end end
  local s = { nom = nom, mat = material(m), carton = E.copia(q) }
  medidas(s, m.carton.e)
  m.secs[#m.secs + 1] = s
  return #m.secs
end
local function limpiar(m)                                      -- quita las secciones que ninguna barra usa
  for i = #m.secs, 1, -1 do
    local usada = #m.secs == 1
    for _, b in ipairs(m.barras) do if b.s == i then usada = true end end
    if not usada and (m.secs[i].carton or m.secs[i].nom == "Barra de cartón") then
      table.remove(m.secs, i)
      for _, b in ipairs(m.barras) do if b.s > i then b.s = b.s - 1 end end
    end
  end
end
local function poner(m, v)                                     -- espesor (mm) y E (MPa); recalcula todas las secciones de cartón
  m.carton = m.carton or nuevo()
  for _, s in ipairs(m.secs) do
    local q = s.carton
    if q and q.t ~= "tiras" and 2 * v.e >= min(q.b, q.h) then return "Ese espesor no cabe en la sección " .. s.nom end
  end
  m.mats[material(m)].E = v.E * MPA
  m.carton.e = v.e
  for _, s in ipairs(m.secs) do if s.carton then medidas(s, v.e) end end
end

-- ------------------------------------------------------------ resistencias (kgf)
local function curva(t, L)                                     -- entre los largos ensayados, y con la última pendiente fuera de ellos
  if L <= LARGOS[1] then return t[1] end
  local i = 1
  while i < 3 and L > LARGOS[i + 1] do i = i + 1 end
  return max(0, t[i] + (t[i + 1] - t[i]) * (L - LARGOS[i]) / (LARGOS[i + 1] - LARGOS[i]))
end
local function euler(m, s, L)                                  -- L en m; por el eje más débil, y cada tira pandea por su cuenta
  local q, I = s.carton, nil
  if q.t == "tiras" then I = q.n * q.a * m.carton.e ^ 3 / 12 * MM ^ 4
  else I = min(S.props(s).I, S.props({ forma = "cajon", b = s.h, h = s.b, tf = s.tf, tw = s.tw }).I) end
  return pi * pi * m.mats[s.mat].E * I / (L * L) / KGF
end
local function resiste(m, s, L, tension)                       -- resistencia, cómo falla, y si el largo no se ensayó
  local q, c = s.carton, m.carton
  if tension then return c.kt * (q.t == "tiras" and q.n * q.a or 2 * (q.b + q.h)), "Tensión" end
  local pe = euler(m, s, L)
  if q.t == "tiras" then return pe, "Pandeo de tira" end
  local r = q.t == "otro" and q.R or curva(q.t == "10x10" and c.t10 or c.t6, L / MM)
  if pe < r then return pe, "Pandeo de Euler" end
  return r, "Compresión", q.t ~= "otro" and (L / MM < 50 - 1e-6 or L / MM > 200 + 1e-6)
end

-- ------------------------------------------------------------ colapso
local FLOJA = 1e-6                                             -- rigidez que conserva una tira que se afloja
local function fuerzas(m, c, floja)
  local x = {}
  for k, v in pairs(m) do x[k] = v end
  x.op = {}; for k, v in pairs(m.op) do x.op[k] = v end
  x.op.pd = { on = false, f = m.op.pd.f }                      -- lineal: así la fuerza crece igual que la carga
  x.secs, x.barras = {}, {}
  for i, s in ipairs(m.secs) do x.secs[i] = s end
  for k, b in ipairs(m.barras) do
    x.barras[k] = b
    if floja[k] then
      local p, o = S.props(m.secs[b.s]), {}
      for a, v in pairs(b) do o[a] = v end
      x.secs[#x.secs + 1] = { nom = "", forma = "datos", A = p.A * FLOJA, I = p.I, h = p.h, mat = m.secs[b.s].mat }
      o.s = #x.secs; x.barras[k] = o
    end
  end
  local an, e = A.resolver(x)
  if not an then return nil, e and e.msg or "No se pudo calcular" end
  local nc = #m.casos
  local est, N, big = A.estado(an, c <= nc and c or m.combos[c - nc].f), {}, 0
  for k = 1, #m.barras do
    local v = A.extremos(A.barra(an, est, k), "N")
    N[k] = (v[1] > -v[3] and v[1] or v[3]) / KGF
    big = max(big, abs(N[k]))
  end
  return { N = N, big = big, an = an, est = est }
end
-- las tiras solo trabajan a tensión: las que quedan a compresión se aflojan y la carga se reparte entre las demás
local function repartida(m, c)
  local floja = {}
  local r, e
  for _ = 1, 40 do
    r, e = fuerzas(m, c, floja)
    if not r then return nil, e end
    local cambia = false
    for k, b in ipairs(m.barras) do
      if m.secs[b.s].carton.t == "tiras" then
        if not floja[k] and r.N[k] < -1e-6 * r.big then floja[k], cambia = true, true
        elseif floja[k] and r.N[k] > 1e-9 * r.big then floja[k], cambia = nil, true end
      end
    end
    if not cambia then break end
  end
  r.floja, r.falta = floja, {}
  for k in pairs(floja) do if -r.N[k] > 1e-3 * r.big then r.falta[#r.falta + 1] = k; floja[k] = nil end end   -- sin esa barra no hay equilibrio
  table.sort(r.falta)
  return r
end
local function colapso(m, c)
  if #m.barras == 0 then return nil, "Dibuje primero el puente, o ábralo en Plantillas, «Mecánica del Sólido II»" end
  local sin = 0
  for _, b in ipairs(m.barras) do if not m.secs[b.s].carton then sin = sin + 1 end end
  if sin > 0 or not m.carton then return nil, (sin == #m.barras and "Ninguna barra tiene" or sin == 1 and "Hay 1 barra que no tiene" or "Hay " .. sin .. " barras que no tienen") .. " sección de cartón. Use «Asignar tubos y tiras», o elija las barras en el dibujo y toque «Sección de cartón»." end
  local r, e = repartida(m, c)
  if not r then return nil, e end
  local P = 0
  for _, q in pairs(A.reacciones(r.an, r.est)) do P = P + q[2] / KGF end
  if r.big < 1e-9 or P < 1e-9 then return nil, "El puente no tiene cargas hacia abajo en este caso. Póngale una carga P, aunque sea de 1 kgf." end
  r.P0, r.lam, r.filas, r.falla, r.fuera, r.pan = P, 1 / 0, {}, {}, {}, 0
  for k, b in ipairs(m.barras) do
    local s, L, N = m.secs[b.s], M.L(m, k), r.N[k]
    local q = { k = k, s = s.nom, L = L, N = N, floja = r.floja[k] }
    if not q.floja and abs(N) > 1e-6 * r.big then
      local f
      q.R, q.modo, f = resiste(m, s, L, N > 0)
      q.lam = q.R / abs(N)
      r.lam = min(r.lam, q.lam)
      if f then r.fuera[#r.fuera + 1] = k end
    end
    r.filas[k] = q
  end
  for k, q in ipairs(r.filas) do if q.lam and q.lam <= r.lam * 1.0001 then r.falla[#r.falla + 1] = k; q.falla = true end end
  r.P = r.lam * P
  r.baja = 0
  for n = 1, #m.nudos do if r.an.usado[n] then r.baja = max(r.baja, -A.desp(r.an, r.est, n)[2] * r.lam) end end
  return r
end
local function repartir(m, c, op)                              -- op = { tubo = q, tira = q }
  local tb = seccion(m, op.tubo)
  for _, b in ipairs(m.barras) do b.s = tb end
  local r, e = fuerzas(m, c, {})
  if not r then return e end
  if r.big < 1e-9 then return "Ponga primero las cargas: con ellas se sabe cuáles barras quedan a compresión" end
  local ti = seccion(m, op.tira)
  for k, b in ipairs(m.barras) do if r.N[k] > -1e-6 * r.big then b.s = ti end end
  for _ = 1, #m.barras do                                      -- una tira que haría falta a compresión pasa a tubo
    r, e = repartida(m, c)
    if not r then return e end
    if #r.falta == 0 then break end
    for _, k in ipairs(r.falta) do m.barras[k].s = tb end
  end
  limpiar(m)
end
CARTON = { nuevo = nuevo, seccion = seccion, poner = poner, colapso = colapso, repartir = repartir, resiste = resiste, limpiar = limpiar, tubo = TUBO, E = E0, e = e0, modulo = modulo }

-- ------------------------------------------------------------ formularios
local function cambiar(fn, txt)                                -- con deshacer; si fn devuelve un motivo no cambia nada
  local m = E.copia(E.m)
  local mal = fn(m)
  if mal then return mal end
  E.guardar_paso(); E.m = m; E.cambio()
  if txt then H.aviso(txt) end
end
local function elegidas()
  if H.modelar then H.modelar() end
  local l = E.lista("b")
  if #l == 0 then H.aviso("Seleccione primero barras (clic en ellas)"); return end
  return l
end
local function asignar()
  local l = elegidas()
  if not l then return end
  local a = E.m.secs[E.m.barras[l[1]].s].carton or {}
  local function usar(q) return cambiar(function(m) local s = seccion(m, q); for _, k in ipairs(l) do m.barras[k].s = s end; limpiar(m) end, nombre(q) .. " en " .. #l .. (#l == 1 and " barra" or " barras")) end
  D.menu({ titulo = "Sección de cartón para " .. #l .. (#l == 1 and " barra" or " barras"), items = { "Tubo de 10×10 mm", "Tubo de 6×10 mm", "Tiras (barra a tensión)", "Otro tubo" }, elegir = function(i)
    if i < 3 then usar(TUBO[i == 1 and "10x10" or "6x10"])
    elseif i == 3 then
      D.form({ titulo = "Barra de tiras", campos = { { id = "a", etq = "Ancho de cada tira (mm)", valor = a.a or 3, min = 0.1, max = 100 }, { id = "n", etq = "Número de tiras", valor = a.n or 2, min = 1, max = 20 } }, aceptar = function(v)
        if v.n ~= floor(v.n) then return "El número de tiras debe ser entero" end
        return usar({ t = "tiras", a = v.a, n = v.n })
      end })
    else
      D.form({ titulo = "Otro tubo", campos = { { id = "b", etq = "Ancho del tubo (mm)", valor = a.b or 10, min = 1, max = 100 }, { id = "h", etq = "Alto del tubo (mm)", valor = a.h or 10, min = 1, max = 100 }, { id = "R", etq = "Resistencia a compresión (kgf)", valor = a.R or 3, min = 0.001 } }, aceptar = function(v)
        if 2 * (E.m.carton or nuevo()).e >= min(v.b, v.h) then return "El espesor de la lámina no cabe en ese tubo" end
        return usar({ t = "otro", b = v.b, h = v.h, R = v.R })
      end })
    end
  end })
end
local function propiedades()
  local c = E.m.carton or nuevo()
  local function lista(t) local r = {}; for i, x in ipairs(t) do r[i] = n3(x) end return table.concat(r, " ") end
  D.form({ titulo = "Cartón y resistencias", campos = {
    { id = "e", etq = "Espesor de la lámina (mm)", valor = c.e, min = 0.01, max = 5 }, { id = "E", etq = "Módulo de elasticidad E (MPa)", valor = modulo(E.m), min = 1, max = 1e6 },
    { id = "kt", etq = "Resistencia a tensión (kgf por mm de ancho)", valor = c.kt, min = 1e-4 },
    { id = "t10", etq = "Compresión del tubo 10×10 (kgf)", tipo = "texto", valor = lista(c.t10), largo = 40 }, { id = "t6", etq = "Compresión del tubo 6×10 (kgf)", tipo = "texto", valor = lista(c.t6), largo = 40 },
  }, aceptar = function(v)
    local L = {}
    for _, q in ipairs({ { "t10", "10×10" }, { "t6", "6×10" } }) do
      local t = {}
      for x in v[q[1]]:gsub(",", "."):gmatch("%S+") do t[#t + 1] = tonumber(x) or -1 end
      if #t ~= 4 or min(unpack(t)) <= 0 then return "Tubo " .. q[2] .. ": escriba cuatro cargas mayores que 0, separadas con espacios, para 50, 100, 160 y 200 mm de largo" end
      L[q[1]] = t
    end
    return cambiar(function(m)
      local mal = poner(m, v)
      if mal then return mal end
      m.carton.kt, m.carton.t10, m.carton.t6 = v.kt, L.t10, L.t6
    end, "Cartón actualizado")
  end })
end
local function caso()
  local c = H.c()
  return c <= #E.m.casos + #E.m.combos and c or 1
end
local function automatica()
  if #E.m.barras == 0 then return H.aviso("Dibuje primero la estructura") end
  if H.modelar then H.modelar() end
  D.form({ titulo = "Asignar tubos y tiras", campos = { { id = "t", etq = "Barras a compresión", tipo = "opcion", opciones = { "Tubo 10×10", "Tubo 6×10" }, valor = 1 }, { id = "a", etq = "Ancho de cada tira (mm)", valor = 3, min = 0.1, max = 100 }, { id = "n", etq = "Número de tiras", valor = 2, min = 1, max = 20 } }, aceptar = function(v)
    if v.n ~= floor(v.n) then return "El número de tiras debe ser entero" end
    return cambiar(function(m) return repartir(m, caso(), { tubo = TUBO[v.t == 1 and "10x10" or "6x10"], tira = { t = "tiras", a = v.a, n = v.n } }) end, "Tubos a compresión y tiras a tensión")
  end })
end

-- ------------------------------------------------------------ panel de resultados
local function fz(v, s) return U.num(v * KGF * U.factor("fuerza"), s or 3) end
local function lista_barras(t)
  local s = #t == 1 and "la barra " or "las barras "
  for i, k in ipairs(t) do s = s .. (i == 1 and "" or i == #t and " y " or ", ") .. k end
  return s
end
local function dibujo(m, r)
  local x0, x1, y0, y1 = 1 / 0, -1 / 0, 1 / 0, -1 / 0
  for _, n in ipairs(m.nudos) do x0, x1, y0, y1 = min(x0, n.x), max(x1, n.x), min(y0, n.y), max(y1, n.y) end
  local esc = min(286 / max(x1 - x0, 1e-6), 150 / max(y1 - y0, 1e-6))
  local alto = (y1 - y0) * esc
  return { h = floor(alto + 34), fig = function(gc, x, y)
    local function P(n) return floor(x + 161 + (n.x - (x0 + x1) / 2) * esc + 0.5), floor(y + 17 + (y1 - n.y) * esc + 0.5) end
    for paso = 1, 2 do                                         -- las que fallan, encima
      for k, b in ipairs(m.barras) do
        local q = r.filas[k]
        if (paso == 2) == (q.falla or false) then
          local tira = m.secs[b.s].carton.t == "tiras"
          if q.falla then gc:setColorRGB(200, 30, 40) elseif q.floja then gc:setColorRGB(165, 170, 182) elseif tira then gc:setColorRGB(20, 125, 85) else gc:setColorRGB(40, 80, 170) end
          gc:setPen((q.falla or not tira) and "thick" or "medium", q.floja and "dashed" or "smooth")
          local a, c = P(m.nudos[b.i]); local d, e = P(m.nudos[b.j])
          gc:drawLine(a, c, d, e)
        end
      end
    end
    gc:setPen("thin", "smooth"); gc:setFont("sansserif", "b", 8)
    for _, k in ipairs(r.falla) do
      local b = m.barras[k]
      local a, c = P(m.nudos[b.i]); local d, e = P(m.nudos[b.j])
      local s, u, v = tostring(k), floor((a + d) / 2), floor((c + e) / 2)
      local w = gc:getStringWidth(s) + 4
      gc:setColorRGB(255, 255, 255); gc:fillRect(u - floor(w / 2), v - 6, w, 12)
      gc:setColorRGB(200, 30, 40); gc:drawString(s, u - floor(w / 2) + 2, v - 6, "top")
    end
  end }
end
local function resumen(m, r, u)
  local L = { dibujo(m, r), "En rojo, " .. lista_barras(r.falla) .. ": " .. (#r.falla == 1 and "falla primero" or "fallan primero, a la vez") .. ". En azul los tubos y en verde las tiras" .. (next(r.floja) and "; punteadas, las tiras que se aflojan." or "."),
    { cab = { "Resultado", "Valor" }, filas = {
      { "Colapso de una armadura", fz(r.P) .. " " .. u }, { "Colapso del puente (dos)", fz(2 * r.P) .. " " .. u },
      { "Forma de falla", r.filas[r.falla[1]].modo }, { "Fuerza en esa barra", fz(r.filas[r.falla[1]].R) .. " " .. u },
      { "Descenso máximo", U.num(r.baja * U.factor("desp"), 3) .. " " .. U.etiqueta("desp") },
    } } }
  if #r.falta > 0 then L[#L + 1] = "Atención: " .. lista_barras(r.falta) .. (#r.falta == 1 and " queda" or " quedan") .. " a compresión y " .. (#r.falta == 1 and "es" or "son") .. " de tiras, que se doblan casi sin carga. Póngale" .. (#r.falta == 1 and "" or "s") .. " un tubo." end
  if #r.fuera > 0 then L[#L + 1] = "Largo no ensayado: los ensayos llegan de 50 a 200 mm. En " .. lista_barras(r.fuera) .. " se usó el valor de 50 mm si es más corta, o se siguió la tendencia si es más larga." end
  if abs(modulo(m) - E0) < 1e-6 and abs(m.carton.e - e0) < 1e-9 then L[#L + 1] = "El espesor de " .. e0 .. " mm y E = " .. E0 .. " MPa son supuestos. Escriba los suyos en «Cartón y resistencias»: cambian el descenso y el reparto de fuerzas cuando hay barras de más." end
  return L
end
local function tabla(r, u)
  local t = {}
  for i, q in ipairs(r.filas) do t[i] = q end
  table.sort(t, function(a, b) local x, y = a.lam or 1 / 0, b.lam or 1 / 0; if x ~= y then return x < y end return a.k < b.k end)
  local f = {}
  for i, q in ipairs(t) do
    if q.lam then f[i] = { q.k, q.s, U.len(q.L, 4), fz(q.N), fz(q.R), q.modo, fz(q.lam * r.P0), fmt("%.0f %%", 100 * r.lam / q.lam), mal = q.falla or nil }
    else f[i] = { q.k, q.s, U.len(q.L, 4), "0", "", q.floja and "Se afloja" or "Sin fuerza", "", "0 %" } end
  end
  return { "De la barra que falla primero a la que tiene más reserva.", { cab = { "Barra", "Sección", "L (" .. U.lu .. ")", "N (" .. u .. ")", "Resiste (" .. u .. ")", "Falla por", "P de falla (" .. u .. ")", "Uso" }, filas = f } }
end
local function como(m, r, u)
  local q, c = r.filas[r.falla[1]], m.carton
  return { { t = "1. Fuerza de cada barra" }, "Se resuelve la armadura con la carga dibujada, P = " .. fz(r.P0) .. " " .. u .. ". Las tiras solo trabajan a tensión: si una queda a compresión, se afloja y su parte la toman las demás. El diagrama Axial de Resultados no las afloja, así que con barras de más puede diferir un poco.",
    { t = "2. Resistencia de cada barra" }, "Tensión: " .. n3(c.kt) .. " kgf por cada mm de ancho de cartón, sumando todas las tiras.", "Compresión de los tubos: la carga de los ensayos para el largo de la barra, interpolada entre 50, 100, 160 y 200 mm. Si la carga de Euler, π²EI/L², es menor, se usa esa.",
    { t = "3. Carga que hace fallar a cada barra" }, "P de falla = P · resistencia / fuerza. En la barra " .. q.k .. ": " .. fz(r.P0) .. " · " .. fz(q.R) .. " / " .. fz(abs(q.N)) .. " = " .. fz(q.lam * r.P0) .. " " .. u .. ".",
    { t = "4. Colapso" }, "La menor de todas es la carga de colapso de una armadura. El puente lleva dos, así que resiste el doble: " .. fz(2 * r.P) .. " " .. u .. ".",
    { t = "Qué no incluye" }, "Uniones que se despegan, barras torcidas ni cargas descentradas. Además, los ensayos históricos del curso variaron cerca de ±35 % entre probetas iguales, así que el resultado es una estimación." }
end
local function mostrar()
  local c, m = caso(), E.m
  local r, e = colapso(m, c)
  if not r then return D.aviso(e, "Carga de colapso") end
  local u = U.etiqueta("fuerza")
  W.abrir({ titulo = "Carga de colapso, " .. E.nombre(c), pest = { { nom = "Resultado", bloques = function() return resumen(m, r, u) end }, { nom = "Barra por barra", bloques = function() return tabla(r, u) end }, { nom = "Cómo se calcula", bloques = function() return como(m, r, u) end } } })
end
H.menus[#H.menus + 1] = { "Cartón", { { "Cartón y resistencias...", propiedades }, { "Asignar tubos y tiras...", automatica }, { "Sección de cartón...", asignar }, { "Carga de colapso", mostrar } } }
