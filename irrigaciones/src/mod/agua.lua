-- mod/agua.lua - Agua para riego: ETo, Kc por etapas, demanda con cedula de cultivo, balance y embalse.
local U = require("core.unid")
local H = require("core.hidr")
local N = U.N
local L = {}
local MES, DIAS, pi = H.MES, H.DIAS, math.pi
local MES31 = {}
for i, m in ipairs(MES) do MES31[i] = m end
local function suma(t) local s = 0; for i = 1, #t do s = s + t[i] end return s end
local function mayor(t) local k = 1; for i = 2, #t do if t[i] > t[k] then k = i end end return k end
local AZ = { 172, 194, 248 }

-- ------------------------------------------------------------- ETo (FAO 56)
local function rad(lat, J)                    -- radiacion extraterrestre, MJ/m2/dia, y horas de sol
  local f = lat * pi / 180
  local dr, de = 1 + 0.033 * math.cos(2 * pi * J / 365), 0.409 * math.sin(2 * pi * J / 365 - 1.39)
  local x = math.max(-1, math.min(1, -math.tan(f) * math.tan(de)))
  local ws = math.acos(x)
  return 24 * 60 / pi * 0.0820 * dr * (ws * math.sin(f) * math.sin(de) + math.cos(f) * math.cos(de) * math.sin(ws)), 24 / pi * ws, dr, de, ws
end
local function es(T) return 0.6108 * math.exp(17.27 * T / (T + 237.3)) end
-- d = { tx, tn, ea o hr, u, n }; G = flujo de calor del suelo
local function penman(d, lat, z, J, G)
  local r = {}
  r.Ra, r.N, r.dr, r.de, r.ws = rad(lat, J)
  r.Tm = (d.tx + d.tn) / 2
  r.es = (es(d.tx) + es(d.tn)) / 2
  r.ea = d.ea or d.hr / 100 * r.es
  r.D = 4098 * es(r.Tm) / (r.Tm + 237.3) ^ 2
  r.P = 101.3 * ((293 - 0.0065 * z) / 293) ^ 5.26
  r.ga = 0.665e-3 * r.P
  r.Rs = (0.25 + 0.5 * math.min(1, d.n / r.N)) * r.Ra
  r.Rso = (0.75 + 2e-5 * z) * r.Ra
  r.Rns = 0.77 * r.Rs
  r.Rnl = 4.903e-9 * ((d.tx + 273.16) ^ 4 + (d.tn + 273.16) ^ 4) / 2 * (0.34 - 0.14 * math.sqrt(r.ea)) * (1.35 * math.min(1, r.Rs / r.Rso) - 0.35)
  r.Rn, r.G = r.Rns - r.Rnl, G or 0
  r.ETo = math.max(0, (0.408 * r.D * (r.Rn - r.G) + r.ga * 900 / (r.Tm + 273) * d.u * (r.es - r.ea)) / (r.D + r.ga * (1 + 0.34 * d.u)))
  return r
end
L.penman = penman
local pm = function(c) return c.met == 1 end
L[1] = { id = "AG1", nom = "Evapotranspiración ETo", sub = "Penman-Monteith FAO 56 o Hargreaves, mes a mes",
  ayuda = "Escriba el promedio de cada mes. u: viento a 2 m de altura; sol: horas de brillo solar por día. Hargreaves solo usa las temperaturas. La demanda puede tomar esta ETo con la tecla T.",
  campos = { { id = "met", etq = "Método", tipo = "opcion", ops = { "Penman-Monteith", "Hargreaves" } }, { id = "lat", etq = "Latitud (sur negativa)", dim = "°", neg = true, min = -66, max = 66 },
    { id = "z", etq = "Altitud", dim = "m", min = 0, def = 0, si = pm } },
  tablas = { { id = "m", tit = "Mes", filas = MES31, min = 1, que = "mes", pie = "Promedios del mes. Izquierda y derecha: columnas", cols = { { id = "tx", etq = "Tmáx", dim = "°C", neg = true }, { id = "tn", etq = "Tmín", dim = "°C", neg = true },
    { id = "hr", etq = "HR", dim = "%", si = pm }, { id = "u", etq = "u", dim = "m/s", si = pm }, { id = "n", etq = "Sol", dim = "h", si = pm } } } },
  ejemplos = { { nom = "Valle cálido a 10.4° N", c = { met = 1, lat = 10.4, z = 60 }, t = { m = { { 33.4, 21.2, 66, 3.4, 9.4 }, { 34.4, 21.5, 62, 3.6, 9.9 }, { 35.6, 22.2, 61, 3.4, 9.6 }, { 36, 23.3, 64, 2.9, 8.6 }, { 34.1, 23.6, 77, 1.9, 6.6 }, { 32.5, 23.3, 83, 1.4, 5.6 },
      { 32.6, 22.9, 80, 1.8, 5.8 }, { 32.7, 22.8, 81, 1.5, 6 }, { 32, 22.6, 85, 1.1, 5.4 }, { 31.7, 22.4, 86, 1, 5.7 }, { 31.9, 21.9, 80, 1.7, 7 }, { 32.6, 21.4, 72, 2.7, 8.5 } } } },
    { nom = "Hargreaves, solo temperaturas", c = { met = 2, lat = 9.9 }, t = { m = { { 27.2, 15.6 }, { 28.3, 15.8 }, { 29.4, 16.4 }, { 29.6, 17.3 }, { 28.4, 17.9 }, { 27.6, 17.9 }, { 27.5, 17.6 }, { 27.6, 17.4 }, { 27.3, 17.1 }, { 26.9, 17.2 }, { 26.5, 16.9 }, { 26.7, 16.1 } } } } },
  calc = function(c, R, t)
    local T, fil, x, mm = t.m, {}, {}, 0
    for _, r in ipairs(T) do if r.tx < r.tn then return R:error(MES[r.i] .. ": la temperatura máxima es menor que la mínima") end; if r.hr and r.hr > 100 then return R:error(MES[r.i] .. ": la humedad relativa no puede pasar de 100 %") end end
    local tm = {}
    for _, r in ipairs(T) do tm[r.i] = (r.tx + r.tn) / 2 end
    local det, r1
    for i = 1, 12 do x[i] = 0 end
    for _, r in ipairs(T) do
      local i = r.i
      local J = math.floor(30.4 * i - 15)
      local e, q
      if c.met == 1 then
        local a, b = tm[(i - 2) % 12 + 1], tm[i % 12 + 1]
        q = penman(r, c.lat, c.z, J, a and b and 0.07 * (b - a) or 0)
        e = q.ETo
        fil[#fil + 1] = { MES[i], N(q.Tm, 4), N(q.Ra, 4), N(q.Rn, 4), N(q.es - q.ea, 4), N(e, 4), N(e * DIAS[i], 4) }
      else
        local Ra = rad(c.lat, J)
        e = 0.0023 * (tm[i] + 17.8) * math.sqrt(r.tx - r.tn) * Ra * 0.408
        q = { Ra = Ra }
        fil[#fil + 1] = { MES[i], N(tm[i], 4), N(Ra, 4), N(r.tx - r.tn, 4), N(e, 4), N(e * DIAS[i], 4) }
      end
      x[i] = e; mm = mm + e * DIAS[i]
      if not det or e > x[r1.i] then det, r1 = q, r end
    end
    local i, q, r = r1.i, det, r1
    R:cap("ETo del mes mayor (" .. MES[i] .. ")")
    local J = math.floor(30.4 * i - 15)
    R:c("J", J, "", "Día del año, a mitad de mes", "entero(30.4 M − 15)", "entero(30.4 · # − 15)", i)
    R:c("Ra", q.Ra, "MJ/m²/día", "Radiación extraterrestre", "(1440/π) 0.082 dr [ωs sen φ sen δ + cos φ cos δ sen ωs]")
    if c.met == 1 then
      R:c("Tm", q.Tm, "°C", "Temperatura media", "(Tmáx + Tmín)/2", "(# + #)/2", r.tx, r.tn)
      R:c("es", q.es, "kPa", "Presión de saturación", "[e°(Tmáx) + e°(Tmín)]/2;  e°(T) = 0.6108 exp[17.27 T/(T + 237.3)]", "(# + #)/2", es(r.tx), es(r.tn))
      R:c("ea", q.ea, "kPa", "Presión real de vapor", "HR es/100", "# · #/100", r.hr, q.es)
      R:c("Δ", q.D, "kPa/°C", "Pendiente de la curva de presión", "4098 e°(Tm)/(Tm + 237.3)²", "4098 · #/(# + 237.3)²", es(q.Tm), q.Tm)
      R:c("γ", q.ga, "kPa/°C", "Constante psicrométrica", "0.665×10⁻³ · 101.3 [(293 − 0.0065 z)/293]^5.26", "0.665×10⁻³ · #", q.P)
      R:c("Rs", q.Rs, "MJ/m²/día", "Radiación solar", "(0.25 + 0.50 n/N) Ra", "(0.25 + 0.50 · #/#) · #", r.n, q.N, q.Ra)
      R:c("Rns", q.Rns, "MJ/m²/día", nil, "0.77 Rs", "0.77 · #", q.Rs)
      R:c("Rnl", q.Rnl, "MJ/m²/día", nil, "σ [(Tmáx⁴ + Tmín⁴)/2] (0.34 − 0.14 √ea)(1.35 Rs/Rso − 0.35)")
      R:c("Rn", q.Rn, "MJ/m²/día", "Radiación neta", "Rns − Rnl", "# − #", q.Rns, q.Rnl)
      R:c("G", q.G, "MJ/m²/día", "Flujo de calor del suelo", "0.07 (Tm del mes siguiente − Tm del anterior)")
      R:c("ETo", q.ETo, "mm/día", "Evapotranspiración de referencia", "[0.408 Δ (Rn − G) + γ 900/(Tm + 273) u (es − ea)]/[Δ + γ (1 + 0.34 u)]", "[0.408 · # · (# − #) + # · 900/(# + 273) · # · (# − #)]/[# + # · (1 + 0.34 · #)]",
        q.D, q.Rn, q.G, q.ga, q.Tm, r.u, q.es, q.ea, q.D, q.ga, r.u)
    else R:c("ETo", x[i], "mm/día", "Evapotranspiración de referencia", "0.0023 (Tm + 17.8) √(Tmáx − Tmín) · 0.408 Ra", "0.0023 · (# + 17.8) · √(# − #) · 0.408 · #", tm[i], r.tx, r.tn, q.Ra) end
    R:cap("Resumen por mes")
    if #T == 12 then R:c("ETo año", mm, "mm", "Suma de los doce meses") end
    local cab = c.met == 1 and { "Mes", "Tm", "Ra", "Rn", "es−ea", "mm/día", "mm/mes" } or { "Mes", "Tm", "Ra", "ΔT", "mm/día", "mm/mes" }
    R:tabla(cab, fil); R:mtabla(cab, fil)
    R.titular = "ETo máxima de " .. N(x[i], 4) .. " mm/día en " .. MES[i]
    R.eto = {}; for k = 1, 12 do R.eto[k] = tm[k] and x[k] * DIAS[k] or nil end
    R:grafico{ nom = "ETo por mes", dato = R.titular, barras = { nom = H.M1, tit = "ETo, mm/día", marca = i, ser = { { "ETo", AZ[1], AZ[2], AZ[3], x } } } }
  end }

-- ------------------------------------------------------------- Kc por etapas
-- cultivos de FAO 56 (tablas 11 y 12): duraciones ini, des, med, fin y Kc ini, med, fin
local CUL = { { "Arroz", 30, 30, 60, 30, 1.05, 1.2, 0.9 }, { "Maíz (grano)", 25, 40, 45, 30, 0.3, 1.2, 0.6 }, { "Frijol seco", 20, 30, 40, 20, 0.4, 1.15, 0.35 }, { "Caña de azúcar (soca)", 25, 70, 135, 50, 0.4, 1.25, 0.75 },
  { "Melón", 25, 35, 40, 20, 0.5, 1.05, 0.75 }, { "Sandía", 20, 30, 30, 30, 0.4, 1, 0.75 }, { "Tomate", 30, 40, 45, 30, 0.6, 1.15, 0.8 }, { "Chile dulce", 30, 35, 40, 20, 0.6, 1.05, 0.9 }, { "Cebolla seca", 15, 25, 70, 40, 0.7, 1.05, 0.75 },
  { "Papa", 25, 30, 45, 30, 0.5, 1.15, 0.75 }, { "Zanahoria", 20, 30, 50, 20, 0.7, 1.05, 0.95 }, { "Repollo", 40, 60, 50, 15, 0.7, 1.05, 0.95 }, { "Lechuga", 20, 30, 15, 10, 0.7, 1, 0.95 }, { "Yuca, primer año", 20, 40, 90, 60, 0.3, 0.8, 0.3 },
  { "Camote", 20, 30, 60, 40, 0.5, 1.15, 0.65 }, { "Sorgo", 20, 35, 40, 30, 0.3, 1.05, 0.55 }, { "Soya", 15, 15, 40, 15, 0.4, 1.15, 0.5 }, { "Maní", 25, 35, 45, 25, 0.4, 1.15, 0.6 }, { "Banano, primer año", 120, 90, 120, 35, 0.5, 1.1, 1 },
  { "Banano, segundo año", 120, 60, 180, 5, 1, 1.2, 1.1 }, { "Café", 90, 90, 90, 95, 0.9, 0.95, 0.95 }, { "Piña", 60, 120, 180, 5, 0.5, 0.3, 0.3 }, { "Cítricos", 60, 90, 120, 95, 0.7, 0.65, 0.7 }, { "Palma", 140, 30, 150, 45, 0.95, 1, 1 }, { "Pasto en rotación", 90, 90, 90, 95, 0.4, 0.95, 0.85 } }
local CN = { "Propio (escribir)" }
for i, k in ipairs(CUL) do CN[i + 1] = k[1] end
-- Kc del dia d despues de la siembra (0 el primero); nil fuera del cultivo
local function kcdia(e, d)
  if d < 0 or d >= e[1] + e[2] + e[3] + e[4] then return nil end
  if d < e[1] then return e[5] end
  d = d - e[1]
  if d < e[2] then return e[5] + (e[6] - e[5]) * (d + 0.5) / e[2] end
  d = d - e[2]
  if d < e[3] then return e[6] end
  return e[6] + (e[7] - e[6]) * (d - e[3] + 0.5) / e[4]
end
local function dia0(mes, dia) local s = 0; for i = 1, mes - 1 do s = s + DIAS[i] end return s + dia - 1 end
-- Kc medio de cada mes y fraccion del mes con cultivo
local function kcmes(e, ini, escal)
  local s, n = {}, {}
  for i = 1, 12 do s[i], n[i] = 0, 0 end
  local m, r = 1, 0
  for d = 0, 364 do
    while d >= r + DIAS[m] do r = r + DIAS[m]; m = m + 1 end
    local k = kcdia(e, (d - ini) % 365)
    if k then s[m] = s[m] + k; n[m] = n[m] + 1 end
  end
  local f = {}
  for i = 1, 12 do f[i] = n[i] / DIAS[i]; s[i] = n[i] > 0 and s[i] / n[i] or 0 end
  return s, f
end
L.kcmes = kcmes
local prop = function(c) return c.cu == 1 end
L[2] = { id = "AG2", nom = "Kc por etapas", sub = "curva de cuatro etapas de 25 cultivos, y Kc de cada mes",
  ayuda = "Los Kc y las duraciones de la lista son los de FAO 56 (tablas 11 y 12). Son valores guía: use los locales si los tiene, con «Propio».",
  campos = { { id = "cu", etq = "Cultivo", tipo = "opcion", ops = CN }, { id = "ms", etq = "Mes de siembra (1 a 12)", min = 1, max = 12 }, { id = "ds", etq = "Día de siembra", min = 1, max = 31, def = 1 },
    { id = "l1", etq = "Etapa inicial", dim = "días", pos = true, si = prop }, { id = "l2", etq = "Desarrollo", dim = "días", pos = true, si = prop }, { id = "l3", etq = "Etapa media", dim = "días", pos = true, si = prop }, { id = "l4", etq = "Etapa final", dim = "días", pos = true, si = prop },
    { id = "k1", etq = "Kc inicial", pos = true, max = 1.5, si = prop }, { id = "k2", etq = "Kc medio", pos = true, max = 1.5, si = prop }, { id = "k3", etq = "Kc final", pos = true, max = 1.5, si = prop }, { id = "eto", etq = "ETo media", dim = "mm/día", pos = true, opc = true } },
  ejemplos = { { nom = "Maíz sembrado el 10 de diciembre", c = { cu = 3, ms = 12, ds = 10, eto = 5.8 } }, { nom = "Cultivo propio, siembra en mayo", c = { cu = 1, ms = 5, ds = 1, l1 = 20, l2 = 35, l3 = 45, l4 = 25, k1 = 0.45, k2 = 1.1, k3 = 0.7 } } },
  calc = function(c, R)
    local e
    if c.cu == 1 then e = { c.l1, c.l2, c.l3, c.l4, c.k1, c.k2, c.k3 } else local k = CUL[c.cu - 1]; e = { k[2], k[3], k[4], k[5], k[6], k[7], k[8] } end
    local ini = dia0(math.floor(c.ms), c.ds)
    local tot = e[1] + e[2] + e[3] + e[4]
    if tot > 365.01 then return R:error("Las cuatro etapas suman más de 365 días") end
    R:cap("Etapas del cultivo")
    R:c("T", tot, "días", "Duración del cultivo", "Lini + Ldes + Lmed + Lfin", "# + # + # + #", e[1], e[2], e[3], e[4])
    local s, f = kcmes(e, ini)
    local m = 0
    local fm, k = ini + tot, 1
    fm = (fm - 1) % 365; while fm >= DIAS[k] do fm = fm - DIAS[k]; k = k + 1 end
    R:c("Cosecha", math.floor(fm) + 1 .. " " .. MES[k], "", "Último día del cultivo")
    local et = { { "Inicial", N(e[1]), N(e[5]) }, { "Desarrollo", N(e[2]), N(e[5]) .. " a " .. N(e[6]) }, { "Media", N(e[3]), N(e[6]) }, { "Final", N(e[4]), N(e[6]) .. " a " .. N(e[7]) } }
    R:tabla({ "Etapa", "días", "Kc" }, et); R:mtabla({ "Etapa", "días", "Kc" }, et)
    local med = (e[1] * e[5] + e[2] * (e[5] + e[6]) / 2 + e[3] * e[6] + e[4] * (e[6] + e[7]) / 2) / tot
    R:c("Kc medio", med, "", "Promedio de todo el ciclo", "[Lini Ki + Ldes (Ki + Km)/2 + Lmed Km + Lfin (Km + Kf)/2]/T")
    if c.eto then R:c("ETc", med * c.eto * tot, "mm", "Consumo de todo el ciclo", "Kc medio · ETo · T", "# · # · #", med, c.eto, tot) end
    R:cap("Kc de cada mes")
    R:teo("Promedio de los días con cultivo. La fracción dice qué parte del mes estuvo sembrada.")
    local fil = {}
    for i = 1, 12 do if f[i] > 0 then fil[#fil + 1] = { MES[i], N(s[i], 4), N(f[i] * 100, 3) } end end
    R:tabla({ "Mes", "Kc", "% del mes" }, fil); R:mtabla({ "Mes", "Kc", "% del mes" }, fil)
    R.titular = CN[c.cu]:gsub(" %(escribir%)", "") .. ": " .. N(tot) .. " días, Kc medio " .. N(med, 3)
    R.etapas, R.ms = e, math.floor(c.ms) + (c.ds - 1) / DIAS[math.floor(c.ms)]
    local a, b, d = e[1], e[1] + e[2], e[1] + e[2] + e[3]
    local mx = math.max(e[5], e[6], e[7])
    R:grafico{ nom = "Curva del cultivo", x = { min = 0, max = tot, tit = "días desde la siembra" }, y = { min = 0, max = mx * 1.2, tit = "Kc" }, lee = { "día", "", "Kc", "" },
      series = { { nom = "Kc", col = "azul", pts = { 0, e[5], a, e[5], b, e[6], d, e[6], tot, e[7] }, puntos = true } }, textos = { { a / 3, e[5] + mx * 0.1, N(e[5]) }, { (b + d) / 2, e[6] + mx * 0.1, N(e[6]) }, { tot, e[7] + mx * 0.1, N(e[7]) } } }
    R:grafico{ nom = "Kc por mes", barras = { nom = H.M1, tit = "Kc del mes", ser = { { "Kc", AZ[1], AZ[2], AZ[3], s } } } }
  end }

-- ------------------------------------------------------------- demanda
local PEF = { "Ya es efectiva", "USDA-SCS", "FAO (80 %)", "Porcentaje fijo" }
local function pefec(op, P, pc)
  if op == 2 then return P <= 250 and P * (125 - 0.2 * P) / 125 or 125 + 0.1 * P end
  if op == 3 then return math.max(0, P <= 70 and 0.6 * P - 10 or 0.8 * P - 24) end
  if op == 4 then return P * pc / 100 end
  return P
end
L.pefec = pefec
local ced, eta, dot = function(c) return c.mo == 1 end, function(c) return c.mo == 2 end, function(c) return c.mo == 3 end
local cli = function(c) return c.mo ~= 3 end
local KC = { { id = "a", etq = "Área", dim = "ha", pos = true } }
for i, m in ipairs(MES) do KC[#KC + 1] = { id = "k" .. i, etq = "Kc " .. m, opc = true } end
local CE = { { id = "a", etq = "Área", dim = "ha", pos = true }, { id = "ms", etq = "Mes", pos = true }, { id = "l1", etq = "Lini", dim = "d", pos = true }, { id = "l2", etq = "Ldes", dim = "d", pos = true }, { id = "l3", etq = "Lmed", dim = "d", pos = true },
  { id = "l4", etq = "Lfin", dim = "d", pos = true }, { id = "k1", etq = "Kini", pos = true }, { id = "k2", etq = "Kmed", pos = true }, { id = "k3", etq = "Kfin", pos = true } }
L[3] = { id = "AG3", nom = "Demanda de agua", sub = "cédula de cultivo, eficiencias, módulo y caudal de diseño",
  ayuda = "Cédula mes a mes: deje vacío el Kc de los meses sin cultivo. Por etapas: «Mes» es el mes de siembra y admite decimales (12.3 es cerca del 10 de diciembre). El área física es la del mes con más área sembrada. T trae la ETo del módulo de evapotranspiración y, si la cédula es por etapas, agrega el cultivo de «Kc por etapas».",
  traer_aviso = "Primero escriba sus datos en Evapotranspiración ETo o en Kc por etapas.", traer_de = "ETo y Kc",
  traer = function(M, d)
    local n = 0
    if not M.vacio("AG1") then
      local r = M.calcular("AG1").eto
      if r then d.t.m = d.t.m or {}; for i = 1, 12 do if r[i] then d.t.m[i] = d.t.m[i] or { p = 0 }; d.t.m[i].e = tonumber(string.format("%.1f", r[i])); n = n + 1 end end end
    end
    if not M.vacio("AG2") and d.c.mo == 2 then
      local r = M.calcular("AG2"); local e = r.etapas
      if e then local q = d.ej and {} or d.t.e or {}; local k = 1; while q[k] and next(q[k]) do k = k + 1 end
        q[k] = { a = 1, ms = tonumber(string.format("%.2f", r.ms)), l1 = e[1], l2 = e[2], l3 = e[3], l4 = e[4], k1 = e[5], k2 = e[6], k3 = e[7] }; d.t.e = q; n = n + 1 end
    end
    return n
  end,
  campos = { { id = "mo", etq = "Cálculo", tipo = "opcion", ops = { "Cédula, Kc por mes", "Cédula por etapas", "Con dotación" } }, { id = "ar", etq = "Área de riego", dim = "ha", pos = true, si = dot }, { id = "du", etq = "Dotación neta", dim = "L/s/ha", pos = true, si = dot },
    { id = "ec", etq = "Eficiencia de conducción Ec", dim = "%", pos = true, max = 100, def = 90 }, { id = "ed", etq = "Eficiencia distribución Ed", dim = "%", pos = true, max = 100, def = 85 }, { id = "ea", etq = "Eficiencia de aplicación Ea", dim = "%", pos = true, max = 100, def = 60 },
    { id = "ho", etq = "Horas de riego por día", dim = "h", pos = true, max = 24, def = 24 }, { id = "pe", etq = "Lluvia efectiva", tipo = "opcion", ops = PEF, si = cli }, { id = "pc", etq = "Porcentaje efectivo", dim = "%", min = 0, max = 100, def = 70, si = function(c) return c.mo ~= 3 and c.pe == 4 end },
    { id = "ot", etq = "Percolación y otros usos", dim = "mm/día", min = 0, def = 0, si = cli } },
  tablas = { { id = "k", tit = "Cédula", fila = "Cult.", que = "cultivo", si = ced, cols = KC, pie = "Flechas a los lados: área y Kc de los 12 meses" }, { id = "e", tit = "Cédula", fila = "Cult.", que = "cultivo", si = eta, cols = CE, pie = "Flechas a los lados: siembra, duraciones y Kc" },
    { id = "m", tit = "Clima", filas = MES31, min = 12, que = "meses", si = cli, pie = "ETo y lluvia del mes completo", cols = { { id = "e", etq = "ETo", dim = "mm" }, { id = "p", etq = "Lluvia", dim = "mm" } } } },
  ejemplos = { { nom = "Tres cultivos, Kc mes a mes", c = { mo = 1, ec = 90, ed = 85, ea = 60, ho = 24, pe = 2 }, t = { k = { { 40, 1.05, 1.15, 1.2, 0.95, nil, nil, 1.05, 1.15, 1.2, 0.95 }, { 25, 0.9, 1.2, 0.85, nil, nil, nil, nil, nil, nil, nil, 0.35, 0.6 }, { 15, 0.95, 0.95, 0.95, 0.95, 0.95, 0.95, 0.95, 0.95, 0.95, 0.95, 0.95, 0.95 } },
      m = { { 192, 4 }, { 193, 5 }, { 221, 9 }, { 206, 36 }, { 165, 196 }, { 139, 244 }, { 151, 160 }, { 148, 209 }, { 130, 334 }, { 131, 306 }, { 141, 103 }, { 170, 18 } } } },
    { nom = "Melón y maíz por etapas", c = { mo = 2, ec = 95, ed = 90, ea = 75, ho = 16, pe = 3 }, t = { e = { { 30, 12.3, 25, 35, 40, 20, 0.5, 1.05, 0.75 }, { 20, 1, 25, 40, 45, 30, 0.3, 1.2, 0.6 } },
      m = { { 192, 4 }, { 193, 5 }, { 221, 9 }, { 206, 36 }, { 165, 196 }, { 139, 244 }, { 151, 160 }, { 148, 209 }, { 130, 334 }, { 131, 306 }, { 141, 103 }, { 170, 18 } } } },
    { nom = "Con dotación de 0.75 L/s/ha", c = { mo = 3, ar = 120, du = 0.75, ec = 90, ed = 85, ea = 60, ho = 24 } } },
  calc = function(c, R, t)
    R:cap("Eficiencia de riego")
    local Er = c.ec * c.ed * c.ea / 1e6
    R:c("Er", Er * 100, "%", "Eficiencia total de riego", "Ec Ed Ea", "# · # · #/100²", c.ec, c.ed, c.ea)
    if c.mo == 3 then
      R:cap("Caudal de diseño")
      R:c("MR", c.du / Er * 24 / c.ho, "L/s/ha", "Módulo de riego bruto", "(du/Er)(24/h)", "(#/#) · (24/#)", c.du, Er, c.ho)
      local Q = c.du / Er * 24 / c.ho * c.ar
      R:c("Qd", Q, "L/s", "Caudal de diseño", "MR A", "# · #", Q / c.ar, c.ar)
      R:c("V", c.du * c.ar * 86.4 / Er, "m³/día", "Volumen por día", "86.4 du A/Er", "86.4 · # · #/#", c.du, c.ar, Er)
      R.titular = "Caudal de diseño " .. N(Q, 4) .. " L/s"
      return
    end
    local CU = {}
    for _, q in ipairs(t.k or t.e) do
      local k, f = {}, {}
      if c.mo == 1 then for i = 1, 12 do k[i], f[i] = q["k" .. i] or 0, (q["k" .. i] or 0) > 0 and 1 or 0 end
      else
        if q.ms < 1 or q.ms >= 13 then return R:error("Cultivo " .. q.i .. ": el mes de siembra va de 1 a 12.99") end
        if q.l1 + q.l2 + q.l3 + q.l4 > 365 then return R:error("Cultivo " .. q.i .. ": las etapas suman más de 365 días") end
        local m = math.floor(q.ms)
        k, f = kcmes({ q.l1, q.l2, q.l3, q.l4, q.k1, q.k2, q.k3 }, math.floor(dia0(m, 1) + (q.ms - m) * DIAS[m] + 0.5))
      end
      CU[#CU + 1] = { a = q.a, k = k, f = f, i = q.i }
    end
    local A, K, NR, Q, V, PE, fil = {}, {}, {}, {}, {}, {}, {}
    local cl = {}
    for _, r in ipairs(t.m) do cl[r.i] = r end
    for i = 1, 12 do
      local a, ka = 0, 0
      for _, u in ipairs(CU) do a = a + u.a * u.f[i]; ka = ka + u.a * u.f[i] * u.k[i] end
      A[i], K[i] = a, a > 0 and ka / a or 0
      PE[i] = pefec(c.pe, cl[i].p, c.pc)
      NR[i] = a > 0 and math.max(0, K[i] * cl[i].e + c.ot * DIAS[i] - PE[i]) or 0
      V[i] = 10 * NR[i] * a / Er
      Q[i] = V[i] / (DIAS[i] * 3.6 * c.ho)
      fil[i] = { MES[i], N(a, 4), N(K[i], 4), N(cl[i].e, 4), N(K[i] * cl[i].e, 4), N(PE[i], 4), N(NR[i], 4), N(Q[i], 4) }
    end
    local d = mayor(Q)
    if Q[d] <= 0 then R:nota("La lluvia cubre la necesidad de todos los meses: no hace falta riego."); R.titular = "No hace falta riego"; return end
    local e = cl[d].e
    R:cap("Mes de mayor demanda: " .. MES[d])
    R:c("A", A[d], "ha", "Área sembrada ese mes", "Σ Ai")
    R:c("Kc", K[d], "", "Kc ponderado", "Σ(Ai Kci)/Σ Ai", "#/#", K[d] * A[d], A[d])
    R:c("ETc", K[d] * e, "mm", "Evapotranspiración del cultivo", "Kc ETo", "# · #", K[d], e)
    local fp = ({ false, cl[d].p <= 250 and "P (125 − 0.2 P)/125" or "125 + 0.1 P", cl[d].p <= 70 and "0.6 P − 10 ≥ 0" or "0.8 P − 24", "% P/100" })[c.pe]
    R:c("Pe", PE[d], "mm", "Lluvia efectiva", fp or nil, fp and "con P = #" or nil, cl[d].p)
    if c.ot > 0 then R:c("Nn", NR[d], "mm", "Necesidad neta del mes", "ETc + otros − Pe", "# + # − #", K[d] * e, c.ot * DIAS[d], PE[d])
    else R:c("Nn", NR[d], "mm", "Necesidad neta del mes", "ETc − Pe", "# − #", K[d] * e, PE[d]) end
    R:c("Nb", NR[d] / Er, "mm", "Necesidad bruta", "Nn/Er", "#/#", NR[d], Er)
    R:c("Qd", Q[d], "L/s", "Caudal de diseño", "10 Nb A · 1000/(3600 h días)", "10 · # · # · 1000/(3600 · # · #)", NR[d] / Er, A[d], c.ho, DIAS[d])
    R:c("MR", Q[d] / A[d], "L/s/ha", "Módulo de riego", "Qd/A", "#/#", Q[d], A[d])
    R:cap("Año completo")
    local af, sa = 0, 0
    for i = 1, 12 do af = math.max(af, A[i]) end
    for _, u in ipairs(CU) do local s = 0; for i = 1, 12 do s = s + u.f[i] end; sa = sa + u.a * s end
    R:c("V", suma(V), "m³", "Volumen bruto anual", "Σ 10 Nb A")
    R:c("Af", af, "ha", "Área física, la mayor sembrada a la vez")
    R:c("Iu", sa / (12 * af) * 100, "%", "Uso de la tierra en el año", "Σ(Ai meses)/(12 Af)", "#/(12 · #)", sa, af)
    local cab = { "Mes", "A ha", "Kc", "ETo", "ETc", "Pe", "Nn mm", "Q L/s" }
    R:tabla(cab, fil); R:mtabla(cab, fil)
    if c.mo == 2 then
      local f2, cb = {}, { "Mes" }
      for k, u in ipairs(CU) do if k <= 6 then cb[k + 1] = "Kc " .. u.i end end
      for i = 1, 12 do f2[i] = { MES[i] }; for k, u in ipairs(CU) do if k <= 6 then f2[i][k + 1] = u.f[i] > 0 and N(u.k[i], 3) or "–" end end end
      R:paso("Kc de cada cultivo"); R:mtabla(cb, f2)
    end
    R.titular = "Caudal de diseño " .. N(Q[d], 4) .. " L/s en " .. MES[d]
    R.q, R.af = Q, af
    R:grafico{ nom = "Caudal por mes", dato = R.titular, barras = { nom = H.M1, tit = "Q, L/s", marca = d, ser = { { "Q", AZ[1], AZ[2], AZ[3], Q } } } }
    local etc = {}; for i = 1, 12 do etc[i] = K[i] * cl[i].e end
    R:grafico{ nom = "ETc y lluvia efectiva", barras = { nom = H.M1, tit = "mm por mes", ser = { { "ETc", 0, 150, 60, etc }, { "Pe", AZ[1], AZ[2], AZ[3], PE } } } }
  end }

-- ------------------------------------------------------------- balance y embalse
L[4] = { id = "AG4", nom = "Balance y embalse", sub = "oferta, demanda, área regable, curva masa y volumen",
  ayuda = "La oferta es el caudal medio disponible de cada mes, por ejemplo con 75 u 80 % de persistencia. T trae la demanda y el área del módulo de demanda. El embalse supone que el año se repite.",
  traer_aviso = "Primero escriba sus datos en Demanda de agua (con cédula).", traer_de = "demanda de agua",
  traer = function(M, d)
    if M.vacio("AG3") then return 0 end
    local r = M.calcular("AG3"); if not r.q then return 0 end
    local h = M.valores(M.por.AG3, M.d("AG3")).ho
    d.t.m = d.t.m or {}
    for i = 1, 12 do d.t.m[i] = d.t.m[i] or { o = 0 }; d.t.m[i].d = tonumber(string.format("%.6f", r.q[i] * h / 24000)) end
    d.c.a = r.af
    return 12
  end,
  campos = { { id = "a", etq = "Área regada con esa demanda", dim = "ha", pos = true }, { id = "ec", etq = "Caudal ecológico", dim = "% oferta", min = 0, max = 99, def = 10 }, { id = "pe", etq = "Pérdidas del embalse", dim = "% útil", min = 0, max = 100, def = 10 }, { id = "mu", etq = "Volumen muerto", dim = "% útil", min = 0, max = 100, def = 15 } },
  tablas = { { id = "m", tit = "Mes", filas = MES31, min = 12, que = "meses", pie = "Caudales medios del mes", cols = { { id = "o", etq = "Oferta", dim = "m³/s" }, { id = "d", etq = "Demanda", dim = "m³/s" } } } },
  ejemplos = { { nom = "Río con estiaje de febrero a abril", c = { a = 250, ec = 10, pe = 10, mu = 15 }, t = { m = { { 0.42, 0.27 }, { 0.27, 0.31 }, { 0.2, 0.33 }, { 0.19, 0.26 }, { 0.55, 0.05 }, { 1.1, 0 }, { 0.95, 0.02 }, { 1.15, 0 }, { 1.6, 0 }, { 1.85, 0 }, { 1.2, 0.08 }, { 0.72, 0.21 } } } },
    { nom = "Quebrada con agua suficiente", c = { a = 60, ec = 20 }, t = { m = { { 0.21, 0.07 }, { 0.17, 0.08 }, { 0.13, 0.08 }, { 0.12, 0.06 }, { 0.3, 0.01 }, { 0.5, 0 }, { 0.5, 0 }, { 0.6, 0 }, { 0.8, 0 }, { 0.8, 0 }, { 0.5, 0.02 }, { 0.3, 0.05 } } } } },
  calc = function(c, R, t)
    local O, D, S, fil, ndef, vo, vd = {}, {}, {}, {}, 0, 0, 0
    local ar, ma = 1 / 0, nil
    for _, r in ipairs(t.m) do
      local i, s = r.i, 86400 * DIAS[r.i] / 1e6
      O[i], D[i] = r.o * (1 - c.ec / 100), r.d
      S[i] = (O[i] - D[i]) * s; vo, vd = vo + O[i] * s, vd + D[i] * s
      if r.d > 0 and O[i] / D[i] * c.a < ar then ar, ma = O[i] / D[i] * c.a, i end
      if S[i] < -1e-9 then ndef = ndef + 1 end
      fil[i] = { MES[i], N(O[i], 4), N(D[i], 4), N(S[i], 4), S[i] < -1e-9 and "déficit" or "", mal = S[i] < -1e-9 }
    end
    if not ma then return R:error("Ningún mes tiene demanda") end
    R:cap("Oferta y demanda")
    R:teo("Oferta neta = oferta del río menos el caudal ecológico. Los volúmenes van en hm³ (millones de m³).")
    R:c("On", O[ma], "m³/s", "Oferta neta de " .. MES[ma], "O (1 − eco/100)", "# · (1 − #/100)", O[ma] / (1 - c.ec / 100), c.ec)
    R:c("Vo", vo, "hm³", "Oferta neta del año", "Σ On · 86400 · días/10⁶")
    R:c("Vd", vd, "hm³", "Demanda del año", "Σ D · 86400 · días/10⁶")
    R:c("Ar", ar, "ha", "Área regable sin embalse", "A · mín(On/D)", "# · #/#", c.a, O[ma], D[ma])
    local cab = { "Mes", "Oferta", "Demanda", "Saldo hm³", "" }
    R:tabla(cab, fil); R:mtabla(cab, fil)
    R:revisar(ndef == 0 and true or nil, ndef == 0 and "La oferta cubre la demanda todos los meses" or ndef .. " mes(es) con déficit: hace falta embalse o regar " .. N(ar, 3) .. " ha")
    R:cap("Embalse (curva masa)")
    if vo < vd then
      R:revisar(false, "La oferta del año alcanza para la demanda del año"); R:nota("Ni con embalse alcanza el agua: reduzca el área a " .. N(c.a * vo / vd, 3) .. " ha o menos.")
      R.titular = "La oferta anual no alcanza"
    else
      R:revisar(true, "La oferta del año alcanza para la demanda del año")
      -- pico secuente en dos anos iguales
      local def, mx, ini, fin, ki = 0, 0, nil, nil, nil
      for k = 1, 24 do
        local i = (k - 1) % 12 + 1
        if def <= 1e-9 and S[i] < 0 then ki = i end
        def = math.max(0, def - S[i])
        if def > mx + 1e-9 then mx, ini, fin = def, ki, i end
      end
      R:teo("Déficit acumulado: K = máx(0, K anterior + D − On), recorriendo el año dos veces. El mayor es el volumen útil.")
      R:c("Vu", mx, "hm³", "Volumen útil", "máx(K)")
      if mx > 0 then
        R:c("Período", MES[ini] .. " a " .. MES[fin], "", "Período crítico")
        R:c("Vm", mx * c.mu / 100, "hm³", "Volumen muerto", "mu Vu/100", "# · #/100", c.mu, mx)
        R:c("Vp", mx * c.pe / 100, "hm³", "Pérdidas por evaporación e infiltración", "pe Vu/100", "# · #/100", c.pe, mx)
        R:c("Vt", mx * (1 + (c.mu + c.pe) / 100), "hm³", "Volumen total", "Vu + Vm + Vp", "# + # + #", mx, mx * c.mu / 100, mx * c.pe / 100)
        R.titular = ndef .. " meses con déficit; embalse de " .. N(mx * (1 + (c.mu + c.pe) / 100), 4) .. " hm³"
      else R.titular = "Sin déficit; se pueden regar " .. N(ar, 4) .. " ha" end
    end
    R:grafico{ nom = "Oferta y demanda", barras = { nom = H.M1, log = true, tit = "Q, m³/s", ser = { { "Oferta neta", AZ[1], AZ[2], AZ[3], O }, { "Demanda", 225, 100, 0, D } } } }
    local a, b, so, sd = { 0, 0 }, { 0, 0 }, 0, 0
    for i = 1, 12 do local s = 86400 * DIAS[i] / 1e6; so = so + O[i] * s; sd = sd + D[i] * s; a[#a + 1] = i; a[#a + 1] = so; b[#b + 1] = i; b[#b + 1] = sd end
    R:grafico{ nom = "Curva masa", x = { min = 0, max = 12, tit = "meses del año" }, y = { min = 0, max = math.max(so, sd) * 1.08, tit = "volumen acumulado, hm³" }, lee = { "mes", "", "V", "hm³" },
      series = { { nom = "Oferta", col = "azul", pts = a, puntos = true }, { nom = "Demanda", col = "rojo", pts = b, puntos = true } } }
  end }
return L
