-- mod/agua.lua - Capilaridad, permeabilidad, flujo por estratos, sifonamiento y redes de flujo.
local U = require("core.unid")
local N = U.N
local L = {}
local function opn(n, k) return function(c) return c[k or "op"] == n end end

-- viscosidad del agua en mPa·s cada 5 °C; entre valores, interpolacion logaritmica
local VIS = { 1.787, 1.519, 1.307, 1.139, 1.002, 0.890, 0.798, 0.719, 0.653, 0.596, 0.547, 0.504, 0.466 }
local function visc(T) local i = math.min(11, math.floor(T / 5)); local a, b = VIS[i + 1], VIS[i + 2]; return a * (b / a) ^ (T / 5 - i) end

L[1] = { id = "AG1", nom = "Capilaridad", sub = "altura de ascenso y presión del agua", sis = { "kn", "ing" },
  campos = { { id = "op", etq = "Método", tipo = "opcion", ops = { "Tubo de diámetro d", "Suelo: C/(e·D10)" } }, { id = "d", etq = "Diámetro del tubo o poro", dim = "mm", pos = true, si = opn(1) },
    { id = "T", etq = "Tensión superficial", dim = "nm", def = 0.0728, pos = true, si = opn(1) }, { id = "al", etq = "Ángulo de contacto (°)", def = 0, min = 0, max = 90, si = opn(1) },
    { id = "e", etq = "Relación de vacíos", pos = true, si = opn(2) }, { id = "D", etq = "D10", dim = "mm", pos = true, si = opn(2) }, { id = "C", etq = "C (10 a 50 mm²)", def = 30, pos = true, si = opn(2) } },
  ejemplos = { { nom = "Tubo de 0.05 mm", c = { op = 1, d = 0.05 } }, { nom = "Arena fina", c = { op = 2, e = 0.6, D = 0.08, C = 30 } } },
  calc = function(c, R, u)
    local h
    if c.op == 1 then
      local g = U.rw * U.g
      h = 4 * c.T * math.cos(math.rad(c.al)) / (c.d / 1000 * g)
      R:paso("Altura capilar"); R:teo("La tensión superficial en el borde del menisco sostiene el peso de la columna de agua.")
      R:form("hc = 4·T·cos α/(γw·d)"); R:sus("hc = 4·" .. N(c.T) .. "·cos " .. N(c.al) .. "°/(" .. N(g) .. "·" .. N(c.d / 1000) .. ") = " .. N(h) .. " m")
    else
      h = c.C / (c.e * c.D) / 1000
      R:paso("Altura capilar aproximada"); R:form("hc = C/(e·D10)"); R:sus("hc = " .. N(c.C) .. "/(" .. N(c.e) .. "·" .. N(c.D) .. ") = " .. N(h * 1000) .. " mm = " .. N(h) .. " m")
      R:dato("Rango", N(10 / (c.e * c.D) / 1000, 3) .. " a " .. N(50 / (c.e * c.D) / 1000, 3), "m", "con C de 10 a 50 mm²")
    end
    local hu = U.conv(h, "lon", "kn", u.id)
    table.insert(R.sec, 1, { t = "Ascenso capilar" }); R:dato("hc", hu, u.lon, "altura de ascenso"); R:dato("u", -hu * u.gw, u.esf, "presión del agua en el menisco, −γw·hc")
    R:paso("Presión en el menisco"); R:form("u = −γw·hc"); R:sus("u = −" .. N(u.gw) .. "·" .. N(hu) .. " = " .. N(-hu * u.gw) .. " " .. u.esf)
    R.v.h = h; R.titular = "hc = " .. N(hu, 4) .. " " .. u.lon
  end }

local function tipo_k(k) -- cm/s
  return k > 1 and "grava limpia" or k > 1e-3 and "arena limpia, buen drenaje" or k > 1e-5 and "arena fina o limosa" or k > 1e-7 and "limo, drenaje pobre" or "arcilla, casi impermeable"
end
L[2] = { id = "AG2", nom = "Permeámetros", sub = "carga constante o variable, k a 20 °C", sis = { "lab", "kn", "ing" },
  campos = { { id = "op", etq = "Ensayo", tipo = "opcion", ops = { "Carga constante", "Carga variable" } }, { id = "L", etq = "Longitud de la muestra", dim = "lon", pos = true }, { id = "ar", etq = "Muestra", tipo = "opcion", ops = { "Área", "Diámetro" } },
    { id = "A", etq = "Área de la muestra", dim = "area", pos = true, si = opn(1, "ar") }, { id = "D", etq = "Diámetro de la muestra", dim = "lon", pos = true, si = opn(2, "ar") },
    { id = "a", etq = "Área del tubo", dim = "area", pos = true, si = opn(2) }, { id = "T", etq = "Temperatura del agua", dim = "temp", def = 20, min = 0, max = 60 } },
  tablas = { { id = "c", tit = "Ensayos", fila = "Ens.", que = "ensayo", si = opn(1), cols = { { id = "V", etq = "Volumen", dim = "vol", pos = true }, { id = "t", etq = "t (s)", pos = true }, { id = "h", etq = "Carga h", dim = "lon", pos = true } } },
    { id = "v", tit = "Ensayos", fila = "Ens.", que = "ensayo", si = opn(2), cols = { { id = "h1", etq = "h inicial", dim = "lon", pos = true }, { id = "h2", etq = "h final", dim = "lon", pos = true }, { id = "t", etq = "t (s)", pos = true } } } },
  ejemplos = { { nom = "Arena, carga constante", c = { op = 1, L = 15, ar = 2, D = 7.5, T = 24 }, t = { c = { { 386, 120, 42 }, { 512, 120, 56 }, { 640, 120, 70 } } } }, { nom = "Limo, carga variable", c = { op = 2, L = 10, ar = 1, A = 31.7, a = 0.75, T = 25 }, t = { v = { { 90, 62, 1260 }, { 90, 45, 2310 } } } } },
  calc = function(c, R, u, t)
    local A = c.ar == 1 and c.A or math.pi * c.D ^ 2 / 4
    if c.ar == 2 then R:paso("Área"); R:form("A = π·D²/4"); R:sus("A = π·" .. N(c.D) .. "²/4 = " .. N(A) .. " " .. u.area) end
    local s, ks = 0, {}
    R:paso("Permeabilidad de cada ensayo"); R:form(c.op == 1 and "k = V·L/(A·h·t)" or "k = a·L/(A·t)·ln(h1/h2)")
    R:seccion("Ensayos")
    for i, f in ipairs(c.op == 1 and t.c or t.v) do
      local k
      if c.op == 1 then k = f.V * c.L / (A * f.h * f.t); R:sus("k" .. i .. " = " .. N(f.V) .. "·" .. N(c.L) .. "/(" .. N(A) .. "·" .. N(f.h) .. "·" .. N(f.t) .. ") = " .. N(k) .. " " .. u.k)
      else
        if f.h2 >= f.h1 then return R:error("Ensayo " .. f.i .. ": la carga final debe ser menor que la inicial") end
        k = c.a * c.L / (A * f.t) * math.log(f.h1 / f.h2); R:sus("k" .. i .. " = " .. N(c.a) .. "·" .. N(c.L) .. "/(" .. N(A) .. "·" .. N(f.t) .. ")·ln(" .. N(f.h1) .. "/" .. N(f.h2) .. ") = " .. N(k) .. " " .. u.k)
      end
      ks[i] = k; s = s + k; R:dato("k" .. i, k, u.k)
    end
    local k = s / #ks
    local ct = visc(c.T) / visc(20)
    R:seccion("Permeabilidad"); R:dato("k", k, u.k, "promedio, a " .. N(c.T) .. " °C"); R:dato("k20", k * ct, u.k, "corregida a 20 °C (factor " .. N(ct, 4) .. ")")
    local cm = u.a(k * ct, "k", "lab")
    if u.id ~= "lab" then R:dato("k20", cm, "cm/s") else R:dato("k20", cm / 100, "m/s") end
    R:dato("Suelo", tipo_k(cm), "")
    R:paso("Promedio y corrección a 20 °C"); R:teo("El agua más caliente es menos viscosa y pasa más rápido."); R:form("k20 = k·ηT/η20")
    R:sus("k = " .. N(k) .. " " .. u.k); R:sus("k20 = " .. N(k) .. "·" .. N(visc(c.T), 4) .. "/" .. N(visc(20), 4) .. " = " .. N(k * ct) .. " " .. u.k)
    if #ks > 1 then local lo, hi = 1 / 0, 0; for _, q in ipairs(ks) do lo, hi = math.min(lo, q), math.max(hi, q) end; R:revisar((hi - lo) / k <= 0.25, "Diferencia entre ensayos de " .. N((hi - lo) / k * 100, 3) .. " % (hasta 25 %)") end
    R.v.k, R.v.k20 = k, k * ct
    R.titular = "k20 = " .. N(k * ct, 4) .. " " .. u.k
  end }

L[3] = { id = "AG3", nom = "Permeabilidad empírica", sub = "Hazen, Shepherd, Casagrande, Kozeny-Carman", sis = { "lab" },
  campos = { { id = "op", etq = "Ecuación", tipo = "opcion", ops = { "Hazen", "Shepherd", "Casagrande", "Kozeny-Carman (k y e)", "Chapuis" } },
    { id = "D10", etq = "D10", dim = "mm", pos = true, si = function(c) return c.op == 1 or c.op == 5 end }, { id = "CH", etq = "C de Hazen (0.4 a 1.5)", def = 1, pos = true, si = opn(1) },
    { id = "D50", etq = "D50", dim = "mm", pos = true, si = opn(2) }, { id = "dep", etq = "Depósito", tipo = "opcion", ops = { "Canal", "Playa", "Duna" }, si = opn(2) },
    { id = "k1", etq = "k conocido", dim = "k", pos = true, si = opn(4) }, { id = "e1", etq = "e de ese k", pos = true, si = opn(4) }, { id = "k85", etq = "k con e = 0.85", dim = "k", pos = true, si = opn(3) },
    { id = "e", etq = "e buscada", pos = true, si = function(c) return c.op >= 3 end } },
  ejemplos = { { nom = "Hazen en arena limpia", c = { op = 1, D10 = 0.18, CH = 1 } }, { nom = "Cambio de k al compactar", c = { op = 4, k1 = 0.032, e1 = 0.72, e = 0.55 } } },
  calc = function(c, R, u)
    local k, nota
    local nom = ({ "Hazen", "Shepherd", "Casagrande", "Kozeny-Carman", "Chapuis" })[c.op]
    R:paso(nom)
    if c.op == 1 then k = c.CH * c.D10 ^ 2; R:form("k = C·D10²   (k en cm/s, D10 en mm)"); R:sus("k = " .. N(c.CH) .. "·" .. N(c.D10) .. "² = " .. N(k) .. " cm/s"); nota = "Arenas limpias"
      R:revisar(c.D10 >= 0.1 and c.D10 <= 3 or nil, "D10 entre 0.1 y 3 mm (rango de Hazen)")
    elseif c.op == 2 then
      local q = ({ { 450, 1.65 }, { 1600, 1.75 }, { 5000, 1.85 } })[c.dep]
      local fd = q[1] * c.D50 ^ q[2]; k = fd * 30.48 / 86400
      R:form("k = C·D50^j   (k en ft/día, D50 en mm)"); R:sus("k = " .. q[1] .. "·" .. N(c.D50) .. "^" .. q[2] .. " = " .. N(fd) .. " ft/día = " .. N(k) .. " cm/s")
    elseif c.op == 3 then k = 1.4 * c.e ^ 2 * c.k85; R:form("k = 1.4·e²·k(0.85)"); R:sus("k = 1.4·" .. N(c.e) .. "²·" .. N(c.k85) .. " = " .. N(k) .. " cm/s")
    elseif c.op == 4 then
      local Ck = c.k1 * (1 + c.e1) / c.e1 ^ 3; k = Ck * c.e ^ 3 / (1 + c.e)
      R:form("k = C·e³/(1 + e)     C = k1·(1 + e1)/e1³"); R:sus("C = " .. N(c.k1) .. "·(1 + " .. N(c.e1) .. ")/" .. N(c.e1) .. "³ = " .. N(Ck) .. " cm/s"); R:sus("k = " .. N(Ck) .. "·" .. N(c.e) .. "³/(1 + " .. N(c.e) .. ") = " .. N(k) .. " cm/s"); R:dato("C", Ck, "cm/s", "constante del suelo")
    else k = 2.4622 * (c.D10 ^ 2 * c.e ^ 3 / (1 + c.e)) ^ 0.7825; R:form("k = 2.4622·[D10²·e³/(1 + e)]^0.7825"); R:sus("k = 2.4622·[" .. N(c.D10) .. "²·" .. N(c.e) .. "³/(1 + " .. N(c.e) .. ")]^0.7825 = " .. N(k) .. " cm/s") end
    table.insert(R.sec, 1, { t = nom }); R:dato("k", k, "cm/s", "permeabilidad"); R:dato("k", k / 100, "m/s"); R:dato("Suelo", tipo_k(k), "")
    R:revisar(nil, "Correlación empírica: confirme con un ensayo")
    R.v.k = k; R.titular = "k = " .. N(k, 4) .. " cm/s"
  end }

L[4] = { id = "AG4", nom = "Flujo por estratos", sub = "en serie o en paralelo, cargas en cada unión", sis = { "kn", "lab", "ing" },
  ayuda = "En serie el agua cruza los estratos uno tras otro. En paralelo corre a lo largo de todos.",
  campos = { { id = "op", etq = "Flujo", tipo = "opcion", ops = { "En serie (perpendicular)", "En paralelo (a lo largo)" } }, { id = "di", etq = "Dirección", tipo = "opcion", ops = { "Vertical hacia abajo", "Vertical hacia arriba", "Horizontal" }, si = opn(1) },
    { id = "cg", etq = "Carga", tipo = "opcion", ops = { "Diferencia de carga", "Presiones en los extremos" }, si = opn(1) },
    { id = "dh", etq = "Diferencia de carga Δh", dim = "lon", pos = true, si = function(c) return c.op == 2 or c.cg == 1 end }, { id = "p1", etq = "Presión en la entrada", dim = "esf", neg = true, si = function(c) return c.op == 1 and c.cg == 2 end }, { id = "p2", etq = "Presión en la salida", dim = "esf", si = function(c) return c.op == 1 and c.cg == 2 end },
    { id = "A", etq = "Área perpendicular al flujo", dim = "area", pos = true, def = 1, si = opn(1) }, { id = "L", etq = "Longitud del recorrido", dim = "lon", pos = true, si = opn(2) }, { id = "b", etq = "Ancho", dim = "lon", pos = true, def = 1, si = opn(2) } },
  tablas = { { id = "e", tit = "Estratos", pie = "Escriba los estratos en el orden en que los cruza el agua", fila = "E", que = "estrato", cols = { { id = "h", etq = "Espesor", dim = "lon", pos = true }, { id = "k", etq = "k", dim = "k", pos = true }, { id = "A", etq = "Área", dim = "area", pos = true, opc = true, si = opn(1) } } } },
  ejemplos = { { nom = "Tres estratos en serie", c = { op = 1, di = 1, cg = 1, dh = 1.8, A = 1 }, t = { e = { { 1.5, 2e-5 }, { 0.8, 4e-6 }, { 2.2, 6e-5 } } } }, { nom = "Tres estratos en paralelo", c = { op = 2, dh = 2.4, L = 60, b = 1 }, t = { e = { { 1.5, 2e-5 }, { 0.8, 4e-6 }, { 2.2, 6e-5 } } } } },
  calc = function(c, R, u, t)
    local E, H, sk, sr = t.e, 0, 0, 0
    -- en el sistema de laboratorio esf es kPa y dens es g/cm3: carga = u/γw con γw en kPa por cm
    local gw = u.id == "lab" and U.g * U.rw / 1e5 or u.gw
    for _, f in ipairs(E) do H = H + f.h; sk = sk + f.k * f.h; f.a = f.A or c.A or 1; sr = sr + f.h / (f.k * f.a) end
    if c.op == 2 then
      local ke, i = sk / H, c.dh / c.L
      local q = ke * i * H * c.b
      R:paso("Permeabilidad equivalente"); R:teo("En paralelo todos los estratos tienen el mismo gradiente y los caudales se suman."); R:form("kh = Σ(k·H)/ΣH")
      local s = {}; for j, f in ipairs(E) do s[j] = N(f.k) .. "·" .. N(f.h) end
      R:sus("kh = (" .. table.concat(s, " + ") .. ")/" .. N(H) .. " = " .. N(ke) .. " " .. u.k)
      R:paso("Caudal"); R:form("i = Δh/L     q = kh·i·H·b"); R:sus("i = " .. N(c.dh) .. "/" .. N(c.L) .. " = " .. N(i)); R:sus("q = " .. N(ke) .. "·" .. N(i) .. "·" .. N(H) .. "·" .. N(c.b) .. " = " .. N(q) .. " " .. u.q)
      R:seccion("Resultado"); R:dato("kh eq", ke, u.k, "permeabilidad equivalente"); R:dato("i", i, "", "gradiente, igual en todos"); R:dato("q", q, u.q, "caudal total")
      local filas = {}
      for j, f in ipairs(E) do filas[j] = { "E" .. f.i, N(f.h), N(f.k), N(f.k * i), N(f.k * i * f.h * c.b), N(f.k * f.h / sk * 100, 3) } end
      R:seccion("Por estrato"); R:tabla({ "", "H", "k", "v", "q", "% de q" }, filas); R:mtabla({ "", "H", "k", "v", "q", "% de q" }, filas)
      local z = 0
      for _, f in ipairs(E) do z = z + f.h / f.k end
      R:dato("kv eq", H / z, u.k, "si el flujo fuera perpendicular")
      R.v.k, R.v.q = ke, q; R.titular = "kh = " .. N(ke, 4) .. " " .. u.k .. "   q = " .. N(q, 4) .. " " .. u.q
      return
    end
    -- serie: datum en la salida si el flujo baja, en la entrada si sube
    local z1 = c.di == 1 and H or 0
    local z2 = c.di == 2 and H or 0
    local h1, h2, dh
    if c.cg == 2 then
      h1, h2 = c.p1 / gw + z1, c.p2 / gw + z2; dh = h1 - h2
      R:paso("Cargas en los extremos"); R:form("h = u/γw + z"); R:sus("entrada: h = " .. N(c.p1) .. "/" .. N(gw) .. " + " .. N(z1) .. " = " .. N(h1) .. " " .. u.lon); R:sus("salida: h = " .. N(c.p2) .. "/" .. N(gw) .. " + " .. N(z2) .. " = " .. N(h2) .. " " .. u.lon)
      if dh <= 0 then return R:error("La carga en la salida es mayor que en la entrada: el agua fluye al revés") end
      R:seccion("Cargas en los extremos"); R:dato("h entrada", h1, u.lon, "u/γw + z"); R:dato("h salida", h2, u.lon, "u/γw + z")
    else dh = c.dh; h2 = z2; h1 = h2 + dh end
    local Q = dh / sr
    local igual = true
    for _, f in ipairs(E) do if math.abs(f.a - E[1].a) > 1e-12 then igual = false end end
    R:paso("Caudal"); R:teo("En serie pasa el mismo caudal por todos los estratos y las pérdidas de carga se suman."); R:form("Q = Δh/Σ(H/(k·A))")
    local s = {}; for j, f in ipairs(E) do s[j] = N(f.h) .. "/(" .. N(f.k) .. "·" .. N(f.a) .. ")" end
    R:sus("Q = " .. N(dh) .. "/[" .. table.concat(s, " + ") .. "] = " .. N(Q) .. " " .. u.q)
    R:seccion("Resultado"); R:dato("Q", Q, u.q, "caudal"); R:dato("Δh", dh, u.lon, "carga total perdida")
    if igual then local ke = H * Q / (dh * E[1].a); R:dato("kv eq", ke, u.k, "permeabilidad equivalente ΣH/Σ(H/k)"); R:form("kv = ΣH/Σ(H/k)"); R:sus("kv = " .. N(ke) .. " " .. u.k); R:dato("v", Q / E[1].a, u.k, "velocidad de descarga"); R.v.k = ke end
    local filas, h, z, pts, dz = {}, h1, z1, { h1, 0 }, 0
    local est = {}
    local up = {}
    R:paso("Pérdida en cada estrato"); R:form("Δhi = Q·H/(k·A)     u = γw·(h − z)")
    up[1] = { "entrada", N(z1), N(h1), N((h1 - z1) * gw), "", "" }
    for j, f in ipairs(E) do
      local d = Q * f.h / (f.k * f.a)
      h = h - d; z = z + (c.di == 1 and -f.h or c.di == 2 and f.h or 0); dz = dz + f.h
      R:sus("E" .. f.i .. ": Δh = " .. N(Q) .. "·" .. N(f.h) .. "/(" .. N(f.k) .. "·" .. N(f.a) .. ") = " .. N(d) .. " " .. u.lon .. ", i = " .. N(d / f.h, 4))
      up[#up + 1] = { j == #E and "salida" or "E" .. f.i .. "/E" .. E[j + 1].i, N(z), N(h), N((h - z) * gw), N(d), N(d / f.h, 4) }
      pts[#pts + 1] = h; pts[#pts + 1] = dz; est[j] = { dz - f.h, dz, "E" .. f.i }
    end
    R:seccion("Cargas y presiones en las uniones"); R:tabla({ "", "z", "h", "u " .. u.esf, "Δh", "i" }, up); R:mtabla({ "", "z", "h", "u " .. u.esf, "Δh", "i" }, up)
    if c.cg == 1 then R:nota("Con Δh conocida se toma presión cero en la salida.") end
    R.graf[1] = { nom = "Carga total", estratos = est, x = { min = math.min(h1, h2) - 0.05 * dh, max = math.max(h1, h2) + 0.05 * dh, tit = "carga total h (" .. u.lon .. ")" }, y = { min = 0, max = H, inv = true, tit = "recorrido (" .. u.lon .. ")" }, series = { { col = "azul", puntos = true, pts = pts } }, guias = {}, principal = 1, porY = true, lee = { "h", u.lon, "recorrido", u.lon } }
    R.v.Q = Q; R.titular = "Q = " .. N(Q, 4) .. " " .. u.q
  end }

L[5] = { id = "AG5", nom = "Sifonamiento", sub = "gradiente crítico, FS y σ' con flujo ascendente", sis = { "kn", "ing" },
  campos = { { id = "op", etq = "Suelo", tipo = "opcion", ops = { "Gs y e", "Peso unitario saturado" } }, { id = "Gs", etq = "Gs", pos = true, si = opn(1) }, { id = "e", etq = "Relación de vacíos", pos = true, si = opn(1) }, { id = "gs", etq = "Peso unitario saturado", dim = "dens", pos = true, si = opn(2) },
    { id = "dh", etq = "Carga que se pierde Δh", dim = "lon", pos = true }, { id = "L", etq = "Espesor o recorrido L", dim = "lon", pos = true }, { id = "fs", etq = "FS exigido", def = 3, pos = true } },
  ejemplos = { { nom = "Arena con flujo ascendente", c = { op = 1, Gs = 2.66, e = 0.71, dh = 1.1, L = 3.2, fs = 3 } } },
  calc = function(c, R, u)
    local gb = c.op == 1 and (c.Gs - 1) / (1 + c.e) * u.gw or c.gs - u.gw
    if gb <= 0 then return R:error("El peso unitario sumergido sale negativo: revise los datos") end
    local ic, i = gb / u.gw, c.dh / c.L
    local FS, s = ic / i, (gb - i * u.gw) * c.L
    R:paso("Gradiente crítico"); R:teo("Es el gradiente que levanta los granos: la fuerza de filtración iguala al peso sumergido.")
    if c.op == 1 then R:form("ic = (Gs − 1)/(1 + e)"); R:sus("ic = (" .. N(c.Gs) .. " − 1)/(1 + " .. N(c.e) .. ") = " .. N(ic)) else R:form("ic = (γsat − γw)/γw"); R:sus("ic = (" .. N(c.gs) .. " − " .. N(u.gw) .. ")/" .. N(u.gw) .. " = " .. N(ic)) end
    R:paso("Gradiente y factor de seguridad"); R:form("i = Δh/L     FS = ic/i"); R:sus("i = " .. N(c.dh) .. "/" .. N(c.L) .. " = " .. N(i)); R:sus("FS = " .. N(ic) .. "/" .. N(i) .. " = " .. N(FS, 4))
    R:paso("Esfuerzo efectivo en la base"); R:form("σ' = (γ' − i·γw)·L"); R:sus("σ' = (" .. N(gb) .. " − " .. N(i) .. "·" .. N(u.gw) .. ")·" .. N(c.L) .. " = " .. N(s) .. " " .. u.esf)
    R:seccion("Sifonamiento"); R:dato("ic", ic, "", "gradiente crítico"); R:dato("i", i, "", "gradiente que actúa"); R:dato("FS", FS, "", "ic/i", 4); R:dato("γ'", gb, u.dens, "peso unitario sumergido"); R:dato("σ'", s, u.esf, "en la base, con flujo hacia arriba"); R:dato("j", i * u.gw, u.dens, "fuerza de filtración por volumen")
    local dm = ic * c.L / c.fs
    R:seccion("Para FS = " .. N(c.fs)); R:dato("Δh máx", dm, u.lon, "carga admisible")
    if FS < c.fs then local w = (c.fs * i * u.gw - gb) * c.L; R:dato("q", w, u.esf, "sobrecarga (filtro) que lo cumple"); R:paso("Sobrecarga para el FS exigido"); R:form("q = (FS·i·γw − γ')·L"); R:sus("q = (" .. N(c.fs) .. "·" .. N(i) .. "·" .. N(u.gw) .. " − " .. N(gb) .. ")·" .. N(c.L) .. " = " .. N(w) .. " " .. u.esf) end
    R:revisar(s > 0, "σ' mayor que 0 en la base"); R:revisar(FS >= c.fs, "FS = " .. N(FS, 3) .. ", exigido " .. N(c.fs))
    R.v.ic, R.v.FS, R.v.s = ic, FS, s; R.titular = "FS = " .. N(FS, 4) .. (FS < 1 and ", hay sifonamiento" or "")
  end }

L[6] = { id = "AG6", nom = "Red de flujo", sub = "caudal, presiones, salida y subpresión", sis = { "kn", "ing" },
  ayuda = "Para cada punto escriba cuántas caídas ha recorrido el agua (nd), su elevación z y su posición x en la base.",
  campos = { { id = "h1", etq = "Nivel aguas arriba", dim = "lon", neg = true }, { id = "h2", etq = "Nivel aguas abajo", dim = "lon", def = 0, neg = true }, { id = "Nf", etq = "Canales de flujo Nf", pos = true }, { id = "Nd", etq = "Caídas Nd", pos = true },
    { id = "kx", etq = "k horizontal", dim = "k", pos = true }, { id = "ky", etq = "k vertical (si es distinta)", dim = "k", pos = true, opc = true }, { id = "B", etq = "Ancho de la obra", dim = "lon", pos = true, def = 1 },
    { id = "l", etq = "Lado del último cuadro", dim = "lon", pos = true, opc = true }, { id = "ic", etq = "Gradiente crítico", pos = true, def = 1 } },
  tablas = { { id = "p", tit = "Puntos", pie = "Puntos en la base (opcional). nd: caídas ya recorridas", fila = "P", min = 0, cols = { { id = "nd", etq = "nd" }, { id = "z", etq = "z", dim = "lon", neg = true, opc = true }, { id = "x", etq = "x", dim = "lon", opc = true } } } },
  ejemplos = { { nom = "Presa con cinco puntos en la base", c = { h1 = 9, h2 = 1, Nf = 4, Nd = 12, kx = 2.5e-5, B = 40, l = 2.2, ic = 0.98 }, t = { p = { { 2, -1.5, 0 }, { 4, -1.5, 5 }, { 6, -1.5, 10 }, { 8, -1.5, 15 }, { 10, -1.5, 20 } } } } },
  calc = function(c, R, u, t)
    local H = c.h1 - c.h2
    if H <= 0 then return R:error("El nivel aguas arriba debe ser mayor que el de aguas abajo") end
    local k = c.ky and math.sqrt(c.kx * c.ky) or c.kx
    local q, d = k * H * c.Nf / c.Nd, H / c.Nd
    if c.ky then R:paso("Permeabilidad equivalente"); R:teo("La red se dibuja en la sección transformada, con x multiplicada por √(kv/kh)."); R:form("k' = √(kh·kv)"); R:sus("k' = √(" .. N(c.kx) .. "·" .. N(c.ky) .. ") = " .. N(k) .. " " .. u.k) end
    R:paso("Caudal"); R:form("q = k·H·Nf/Nd"); R:sus("H = " .. N(c.h1) .. " − " .. N(c.h2) .. " = " .. N(H) .. " " .. u.lon); R:sus("q = " .. N(k) .. "·" .. N(H) .. "·" .. N(c.Nf) .. "/" .. N(c.Nd) .. " = " .. N(q) .. " " .. u.q .. " por " .. u.lon)
    R:seccion("Caudal"); if c.ky then R:dato("k'", k, u.k, "equivalente √(kh·kv)") end
    R:dato("q", q, u.q, "por " .. u.lon .. " de ancho"); if c.B ~= 1 then R:dato("Q", q * c.B, u.q, "en " .. N(c.B) .. " " .. u.lon) end
    R:dato("Q día", U.conv(q * c.B, "q", u.id, "kn") * 86400, "m³/día", ""); R:dato("Δh", d, u.lon, "caída entre equipotenciales H/Nd")
    R:paso("Caída por equipotencial"); R:form("Δh = H/Nd"); R:sus("Δh = " .. N(H) .. "/" .. N(c.Nd) .. " = " .. N(d) .. " " .. u.lon)
    if c.l then
      local i = d / c.l
      R:dato("i salida", i, "", "Δh/l en el último cuadro"); R:dato("FS", c.ic / i, "", "contra sifonamiento, ic/i", 4)
      R:paso("Gradiente de salida"); R:form("i = Δh/l     FS = ic/i"); R:sus("i = " .. N(d) .. "/" .. N(c.l) .. " = " .. N(i) .. "     FS = " .. N(c.ic) .. "/" .. N(i) .. " = " .. N(c.ic / i, 4))
      R:revisar(c.ic / i >= 3, "FS = " .. N(c.ic / i, 3) .. " en la salida (recomendado 3 o más)"); R.v.i = i
    end
    if #t.p > 0 then
      local filas, xs = {}, {}
      R:paso("Presión en los puntos"); R:form("h = h1 − nd·Δh     u = γw·(h − z)")
      for j, f in ipairs(t.p) do
        if f.nd > c.Nd then return R:error("P" .. f.i .. ": nd no puede ser mayor que Nd") end
        local h = c.h1 - f.nd * d
        local p = u.gw * (h - (f.z or 0))
        filas[j] = { "P" .. f.i, f.x and N(f.x) or "", N(f.nd), N(h), N(f.z or 0), N(p) }
        if j <= 2 or j == #t.p then R:sus("P" .. f.i .. ": h = " .. N(c.h1) .. " − " .. N(f.nd) .. "·" .. N(d) .. " = " .. N(h) .. "; u = " .. N(u.gw) .. "·(" .. N(h) .. " − " .. N(f.z or 0) .. ") = " .. N(p) .. " " .. u.esf) end
        if f.x then xs[#xs + 1] = { f.x, p } end
      end
      R:seccion("Presiones"); R:tabla({ "", "x", "nd", "h", "z", "u " .. u.esf }, filas); R:mtabla({ "", "x", "nd", "h", "z", "u " .. u.esf }, filas)
      if #xs >= 2 then
        table.sort(xs, function(a, b) return a[1] < b[1] end)
        local A, Mx, pts, mx = 0, 0, {}, 0
        for j = 1, #xs do
          pts[#pts + 1] = xs[j][1]; pts[#pts + 1] = xs[j][2]; mx = math.max(mx, xs[j][2])
          if j > 1 then local a, b = xs[j - 1], xs[j]; local w = b[1] - a[1]; A = A + (a[2] + b[2]) / 2 * w; Mx = Mx + w * (a[2] * (2 * a[1] + b[1]) + b[2] * (a[1] + 2 * b[1])) / 6 end
        end
        local fu = u.id == "kn" and "kN/m" or "lb/ft"
        R:seccion("Subpresión"); R:dato("U", A, fu, "área del diagrama de presiones"); R:dato("x de U", Mx / A, u.lon, "punto de aplicación")
        R:paso("Subpresión"); R:teo("Diagrama de presiones por trapecios entre los puntos."); R:form("U = Σ (ui + uj)/2·Δx     xU = Σ(U·x)/U"); R:sus("U = " .. N(A) .. " " .. fu .. "     xU = " .. N(Mx / A) .. " " .. u.lon)
        R.graf[1] = { nom = "Subpresión en la base", x = { min = xs[1][1], max = xs[#xs][1], tit = "x (" .. u.lon .. ")" }, y = { min = 0, max = mx * 1.1, inv = true, tit = "u (" .. u.esf .. ")" }, series = { { col = "azul", puntos = true, relleno = true, pts = pts } }, guias = {}, principal = 1, lee = { "x", u.lon, "u", u.esf } }
        R.v.U, R.v.xU = A, Mx / A
      end
    end
    R.v.q = q; R.titular = "q = " .. N(q, 4) .. " " .. u.q .. " por " .. u.lon
  end }
return L
