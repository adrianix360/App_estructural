-- mod/compacta.lua - Proctor, cono de arena, sobretamano, movimiento de tierras y bancos de prestamo.
local U = require("core.unid")
local C = require("core.curva")
local N = U.N
local L = {}
local LAB = { "lab", "kn", "kg", "t", "ing" }

local function opn(n) return function(c) return c.op == n end end
L[1] = { id = "CO1", nom = "Proctor", sub = "γd máxima, w óptima, saturación y rango de w", sis = LAB,
  campos = { { id = "op", etq = "Datos por punto", tipo = "opcion", ops = { "Molde + suelo y w", "Densidad húmeda y w", "Densidad seca y w" } },
    { id = "mm", etq = "Masa (peso) del molde", dim = "masa", min = 0, si = opn(1) }, { id = "vm", etq = "Volumen del molde", dim = "vol", pos = true, si = opn(1) },
    { id = "Gs", etq = "Gs (opcional)", opc = true, pos = true }, { id = "gc", etq = "Compactación exigida", dim = "pct", def = 95, min = 50, max = 110 },
    { id = "met", etq = "Máximo por", tipo = "opcion", ops = { "Parábola de 3 puntos", "Polinomio grado 2", "Polinomio grado 3", "Mayor punto medido" } } },
  tablas = { { id = "p", tit = "Puntos", fila = "Punto", min = 3, que = "puntos", cols = { { id = "w", etq = "w %" }, { id = "m", etq = "Molde+s.", dim = "masa", pos = true, si = opn(1) },
    { id = "r", etq = "Húmeda", dim = "dens", pos = true, si = opn(2) }, { id = "d", etq = "Seca", dim = "dens", pos = true, si = opn(3) } } } },
  ejemplos = { { nom = "Proctor estándar, molde de 944 cm³", c = { op = 1, mm = 4210, vm = 944, Gs = 2.69, gc = 95 }, t = { p = { { 8.2, 5985 }, { 10.4, 6102 }, { 12.6, 6188 }, { 14.7, 6196 }, { 16.9, 6141 } } } },
    { nom = "Con densidades secas", c = { op = 3, Gs = 2.7, gc = 95 }, t = { p = { { 8, nil, nil, 1.72 }, { 10, nil, nil, 1.80 }, { 12, nil, nil, 1.84 }, { 14, nil, nil, 1.83 }, { 16, nil, nil, 1.79 } } } } },
  calc = function(c, R, u, t)
    local p, s = {}, u.r .. "d"
    if c.op ~= 3 then R:paso("Densidad seca de cada punto") end
    if c.op == 1 then R:form(u.r .. " = (" .. u.m .. " − " .. u.m .. "molde)/V     " .. s .. " = " .. u.r .. "/(1 + w)") elseif c.op == 2 then R:form(s .. " = " .. u.r .. "/(1 + w)") end
    local filas = {}
    for i, f in ipairs(t.p) do
      local r = c.op == 1 and (f.m - c.mm) / c.vm or f.r
      local d = c.op == 3 and f.d or r / (1 + f.w / 100)
      if d <= 0 then return R:error("Punto " .. f.i .. ": la densidad sale negativa") end
      p[i] = { f.w, d }; filas[i] = c.op == 3 and { N(f.w), N(d) } or { N(f.w), N(r), N(d) }
      if c.op == 1 then R:sus("w = " .. N(f.w) .. " %: (" .. N(f.m) .. " − " .. N(c.mm) .. ")/" .. N(c.vm) .. " = " .. N(r) .. " → " .. N(d) .. " " .. u.dens) elseif c.op == 2 then R:sus("w = " .. N(f.w) .. " %: " .. N(r) .. "/(1 + " .. N(f.w / 100) .. ") = " .. N(d) .. " " .. u.dens) end
    end
    table.sort(p, function(a, b) return a[1] < b[1] end)
    for i = 2, #p do if p[i][1] - p[i - 1][1] < 1e-9 then return R:error("Hay dos puntos con la misma humedad") end end
    local x, y, im = {}, {}, 1
    for i, q in ipairs(p) do x[i], y[i] = q[1], q[2]; if q[2] > p[im][2] then im = i end end
    local lo, hi = x[1], x[#x]
    local M = {}
    M[4] = { x[im], y[im], "mayor punto medido" }
    -- maximo de una curva dentro del intervalo medido
    local function pico(f, a, b)
      local bx, by = a, f(a)
      for i = 1, 400 do local q = a + (b - a) * i / 400; local v = f(q); if v > by then bx, by = q, v end end
      local h = (b - a) / 400
      if bx > a and bx < b then local d1, d0, d2 = f(bx - h), f(bx), f(bx + h); local den = d1 - 2 * d0 + d2; if den < 0 then bx = bx + h * (d1 - d2) / (2 * den); by = f(bx) end end
      return bx, by, bx > a + 1e-9 and bx < b - 1e-9
    end
    local fs = {}
    if im > 1 and im < #x then
      local f, _, b, x0 = C.ajuste({ x[im - 1], x[im], x[im + 1] }, { y[im - 1], y[im], y[im + 1] }, 2)
      if f and b[3] < 0 then local w = x0 - b[2] / (2 * b[3]); fs[1] = f; M[1] = { w, f(w), "parábola por los 3 puntos del pico" } end
    end
    for g = 2, 3 do
      if #x > g then
        local f, e, b, x0 = C.ajuste(x, y, g)
        if f then local w, d, ok = pico(f, lo, hi); if ok then fs[g] = f; M[g] = { w, d, "polinomio grado " .. g .. ", error medio " .. N(e, 2) } end end
      end
    end
    R:seccion("Puntos"); R:tabla(c.op == 3 and { "w %", s .. " " .. u.dens } or { "w %", u.r .. " húmeda", s .. " " .. u.dens }, filas)
    R:seccion("Máximo de la curva")
    R:dato("Medido", M[4][2], u.dens, "w = " .. N(M[4][1], 4) .. " %")
    for k, nom in ipairs({ "Parábola", "Polin. 2", "Polin. 3" }) do if M[k] then R:dato(nom, M[k][2], u.dens, "w = " .. N(M[k][1], 4) .. " % · " .. M[k][3]) end end
    local el = M[c.met]
    if not el then
      R:revisar(nil, im == 1 or im == #x and "El punto mayor está en un extremo: faltan puntos para ver el pico" or "No se pudo usar el método elegido")
      el = M[2] or M[3] or M[1] or M[4]
    end
    local w0, d0 = el[1], el[2]
    local f = fs[c.met] or fs[2] or fs[3] or fs[1]
    R:seccion("Resultado"); R:dato(s .. "máx", d0, u.dens, el[3]); R:dato("w ópt", w0, "%", "humedad óptima", 4)
    if u.id == "lab" or u.id == "kg" then R:dato("γdmáx", u.a(d0, "dens", "kn"), "kN/m³", "peso unitario seco máximo") end
    R:paso("Máximo"); R:teo("Humedad donde la curva ajustada tiene pendiente cero (" .. el[3] .. ").")
    R:sus(s .. "máx = " .. N(d0) .. " " .. u.dens .. "     w ópt = " .. N(w0, 4) .. " %")
    R:revisar(im > 1 and im < #x, "Hay puntos a los dos lados del máximo")
    if #x < 5 then R:revisar(nil, "La norma recomienda 5 puntos (hay " .. #x .. ")") end
    -- control
    local lim = c.gc / 100 * d0
    R:seccion("Control de campo"); R:dato(s .. " mín", lim, u.dens, N(c.gc) .. " % de compactación")
    R:paso("Rango de humedad"); R:form(s .. " mín = GC·" .. s .. "máx"); R:sus(s .. " mín = " .. N(c.gc / 100) .. "·" .. N(d0) .. " = " .. N(lim) .. " " .. u.dens)
    local wa, wb
    if f and c.gc < 100 then
      local function corte(a, b) if (f(a) - lim) * (f(b) - lim) > 0 then return nil end
        for _ = 1, 50 do local q = (a + b) / 2; if (f(a) - lim) * (f(q) - lim) <= 0 then b = q else a = q end end return (a + b) / 2 end
      wa, wb = corte(lo, w0), corte(w0, hi)
      R:dato("w desde", wa or "< " .. N(lo), "%", wa and "rama seca" or "fuera de los puntos medidos", 4); R:dato("w hasta", wb or "> " .. N(hi), "%", wb and "rama húmeda" or "fuera de los puntos medidos", 4)
      R:sus("La curva alcanza " .. N(lim) .. " entre w = " .. (wa and N(wa, 4) or "menos de " .. N(lo)) .. " y " .. (wb and N(wb, 4) or "más de " .. N(hi)) .. " %")
    end
    local g = { nom = "Curva de compactación", x = { min = math.floor(lo - 1), max = math.ceil(hi + 1), tit = "w (%)" }, series = {}, guias = { { w0, d0, "máx " .. N(d0, 4) .. "; " .. N(w0, 3) .. " %" } }, horiz = { { lim, "GC " .. N(c.gc) .. " %" } }, lee = { "w", "%", s, u.dens } }
    local ymin, ymax = math.min(lim, unpack(y)), math.max(d0, unpack(y))
    local h = ymax - ymin
    g.y = { min = ymin - 0.15 * h, max = ymax + 0.35 * h, tit = s .. " (" .. u.dens .. ")" }
    if f then local z = { col = "azul", nom = "ajuste", pts = {} }; for i = 0, 40 do local q = lo + (hi - lo) * i / 40; z.pts[#z.pts + 1] = q; z.pts[#z.pts + 1] = f(q) end; g.series[1] = z; g.principal = 1 end
    if c.Gs then
      local function sat(S, col, raya, nom) local z = { col = col, raya = raya, nom = nom, pts = {} }
        for i = 0, 30 do local q = g.x.min + (g.x.max - g.x.min) * i / 30; z.pts[#z.pts + 1] = q; z.pts[#z.pts + 1] = c.Gs * u.gw / (1 + q * c.Gs / S) end; g.series[#g.series + 1] = z end
      sat(100, "rojo", false, "Sr 100 %"); sat(80, "morado", true, "Sr 80 %")
      local e = c.Gs * u.gw / d0 - 1
      local S = w0 * c.Gs / e
      R:seccion("En el óptimo"); R:dato("e", e, "", "relación de vacíos", 4); R:dato("Sr", S, "%", "grado de saturación", 4); R:dato(s .. " Sr=100", c.Gs * u.gw / (1 + w0 * c.Gs / 100), u.dens, "sin aire, a la misma w")
      R:paso("Curva de saturación"); R:form(s .. " = Gs·" .. u.r .. "w/(1 + w·Gs/Sr)")
      R:sus("En el óptimo: e = " .. N(e, 4) .. ", Sr = " .. N(S, 4) .. " %;  con Sr = 100 %: " .. N(c.Gs * u.gw / (1 + w0 * c.Gs / 100)) .. " " .. u.dens)
      local ok = true
      for i = 1, #x do if y[i] > c.Gs * u.gw / (1 + x[i] * c.Gs / 100) * 1.001 then ok = false end end
      R:revisar(ok, "Todos los puntos quedan bajo la curva de saturación 100 %")
    end
    local z = { col = "negro", puntos = true, solo = true, pts = {} }
    for i = 1, #x do z.pts[#z.pts + 1] = x[i]; z.pts[#z.pts + 1] = y[i] end
    g.series[#g.series + 1] = z; g.principal = g.principal or #g.series
    R.graf[1] = g; R.v.d, R.v.w, R.v.wa, R.v.wb = d0, w0, wa, wb
    R.titular = s .. "máx = " .. N(d0, 4) .. " " .. u.dens .. "   w ópt = " .. N(w0, 3) .. " %"
  end }

L[2] = { id = "CO4", nom = "Cono de arena y control", sub = "densidad de campo y grado de compactación", sis = { "lab", "kg", "ing" },
  campos = { { id = "m1", etq = "Frasco + arena, antes", dim = "masa", pos = true }, { id = "m2", etq = "Frasco + arena, después", dim = "masa", min = 0 }, { id = "mc", etq = "Arena que llena el cono", dim = "masa", min = 0 },
    { id = "op", etq = "ρ de la arena", tipo = "opcion", ops = { "Dada", "Calibrar con recipiente" } }, { id = "ra", etq = "Densidad de la arena", dim = "dens", pos = true, si = opn(1) },
    { id = "ma", etq = "Arena que llena recipiente", dim = "masa", pos = true, si = opn(2) }, { id = "va", etq = "Volumen del recipiente", dim = "vol", pos = true, si = opn(2) },
    { id = "ms", etq = "Suelo húmedo del hoyo", dim = "masa", pos = true }, { id = "w", etq = "Humedad del suelo", dim = "pct", min = 0 },
    { id = "dm", etq = "Densidad seca máxima", dim = "dens", pos = true, opc = true }, { id = "gc", etq = "Compactación exigida", dim = "pct", def = 95, min = 50, max = 110 },
    { id = "wo", etq = "Humedad óptima (opcional)", dim = "pct", min = 0, opc = true }, { id = "tol", etq = "Tolerancia de w (±)", dim = "pct", def = 2, min = 0 } },
  traer = function(M, d)
    if M.vacio("CO1") then return 0 end
    local R = M.calcular("CO1")
    if not R.v.d then return 0 end
    d.c.dm = tonumber(string.format("%.5g", U.conv(R.v.d, "dens", M.d("CO1").u, d.u))); d.c.wo = tonumber(string.format("%.4g", R.v.w)); return 2
  end,
  ejemplos = { { nom = "Capa de subbase", c = { m1 = 6840, m2 = 3165, mc = 1480, op = 1, ra = 1.42, ms = 3312, w = 9.4, dm = 2.02, gc = 95, wo = 10.1, tol = 2 } } },
  calc = function(c, R, u)
    local ra = c.op == 1 and c.ra or c.ma / c.va
    local mh = c.m1 - c.m2 - c.mc
    if mh <= 0 then return R:error("La arena del hoyo sale negativa: revise las masas") end
    local V = mh / ra
    local r = c.ms / V
    local d = r / (1 + c.w / 100)
    if c.op == 2 then R:paso("Calibración de la arena"); R:form("ρarena = M/V"); R:sus("ρarena = " .. N(c.ma) .. "/" .. N(c.va) .. " = " .. N(ra) .. " " .. u.dens) end
    R:paso("Volumen del hoyo"); R:form("Mhoyo = M1 − M2 − Mcono     V = Mhoyo/ρarena")
    R:sus("Mhoyo = " .. N(c.m1) .. " − " .. N(c.m2) .. " − " .. N(c.mc) .. " = " .. N(mh) .. " " .. u.masa); R:sus("V = " .. N(mh) .. "/" .. N(ra) .. " = " .. N(V) .. " " .. u.vol)
    R:paso("Densidad de campo"); R:form("ρ = Msuelo/V     ρd = ρ/(1 + w)"); R:sus("ρ = " .. N(c.ms) .. "/" .. N(V) .. " = " .. N(r) .. " " .. u.dens); R:sus("ρd = " .. N(r) .. "/(1 + " .. N(c.w / 100) .. ") = " .. N(d) .. " " .. u.dens)
    R:seccion("Hoyo"); R:dato("M hoyo", mh, u.masa, "arena que llenó el hoyo"); R:dato("ρ arena", ra, u.dens, c.op == 1 and "dada" or "calibrada"); R:dato("V", V, u.vol, "volumen del hoyo")
    R:seccion("Densidad de campo"); R:dato("ρ", r, u.dens, "húmeda"); R:dato("ρd", d, u.dens, "seca"); R:dato("γd", u.a(d, "dens", "kn"), "kN/m³", "peso unitario seco")
    if c.dm then
      local GC = d / c.dm * 100
      R:dato("GC", GC, "%", "grado de compactación", 4); R:paso("Grado de compactación"); R:form("GC = ρd/ρdmáx·100"); R:sus("GC = " .. N(d) .. "/" .. N(c.dm) .. "·100 = " .. N(GC, 4) .. " %")
      R:revisar(GC >= c.gc, "GC = " .. N(GC, 4) .. " %, exigido " .. N(c.gc) .. " %")
      R.v.GC = GC; R.titular = "GC = " .. N(GC, 4) .. " %, " .. (GC >= c.gc and "cumple" or "no cumple")
    else R:revisar(nil, "Grado de compactación: falta la densidad seca máxima"); R.titular = "ρd = " .. N(d, 4) .. " " .. u.dens end
    if c.wo then R:revisar(math.abs(c.w - c.wo) <= c.tol + 1e-9, "Humedad " .. N(c.w) .. " % contra óptima " .. N(c.wo) .. " ± " .. N(c.tol) .. " %") end
    R.v.d = d
  end }

L[3] = { id = "CO2", nom = "Corrección por sobretamaño", sub = "ASTM D4718", sis = LAB,
  campos = { { id = "op", etq = "Corregir", tipo = "opcion", ops = { "De finos a material total", "De material total a finos" } }, { id = "tz", etq = "Tamiz", tipo = "opcion", ops = { "N°4", '3/4"' } },
    { id = "Pc", etq = "Sobretamaño (masa seca)", dim = "pct", min = 0, max = 99 }, { id = "G", etq = "Gravedad bulk de la grava", def = 2.65, pos = true }, { id = "wc", etq = "Humedad de la grava", dim = "pct", def = 1, min = 0 },
    { id = "d", etq = "Densidad o p. u. seco", dim = "dens", pos = true }, { id = "w", etq = "Humedad", dim = "pct", min = 0 } },
  ejemplos = { { nom = "Proctor de finos llevado al total", c = { op = 1, tz = 2, Pc = 18, G = 2.62, wc = 1.4, d = 1.94, w = 11.2 } } },
  calc = function(c, R, u)
    local Pc, Pf, g, s = c.Pc / 100, 1 - c.Pc / 100, c.G * u.gw, u.r .. "d"
    local d, w
    if c.op == 1 then
      d = 1 / (Pf / c.d + Pc / g); w = c.w * Pf + c.wc * Pc
      R:paso("Densidad seca del material total"); R:teo("El sólido grueso ocupa su propio volumen dentro de la matriz fina.")
      R:form(s .. "t = 1/(PF/" .. s .. "f + PC/(GM·" .. u.r .. "w))"); R:sus(s .. "t = 1/(" .. N(Pf) .. "/" .. N(c.d) .. " + " .. N(Pc) .. "/(" .. N(c.G) .. "·" .. N(u.gw) .. ")) = " .. N(d) .. " " .. u.dens)
      R:paso("Humedad del material total"); R:form("wt = wf·PF + wc·PC"); R:sus("wt = " .. N(c.w) .. "·" .. N(Pf) .. " + " .. N(c.wc) .. "·" .. N(Pc) .. " = " .. N(w) .. " %")
    else
      local z = 1 / c.d - Pc / g
      if z <= 0 then return R:error("Con ese sobretamaño la densidad total no es posible") end
      d = Pf / z; w = (c.w - c.wc * Pc) / Pf
      R:paso("Densidad seca de la fracción fina"); R:form(s .. "f = PF/(1/" .. s .. "t − PC/(GM·" .. u.r .. "w))"); R:sus(s .. "f = " .. N(Pf) .. "/(1/" .. N(c.d) .. " − " .. N(Pc) .. "/(" .. N(c.G) .. "·" .. N(u.gw) .. ")) = " .. N(d) .. " " .. u.dens)
      R:paso("Humedad de la fracción fina"); R:form("wf = (wt − wc·PC)/PF"); R:sus("wf = (" .. N(c.w) .. " − " .. N(c.wc) .. "·" .. N(Pc) .. ")/" .. N(Pf) .. " = " .. N(w) .. " %")
    end
    R:seccion("Resultado"); local q = c.op == 1 and "del material total" or "de la fracción fina"
    R:dato(s, d, u.dens, "seca " .. q); R:dato("w", w, "%", "humedad " .. q)
    local lim = c.tz == 1 and 40 or 30
    R:revisar(c.Pc <= lim, "ASTM D4718 aplica hasta " .. lim .. " % en " .. (c.tz == 1 and "N°4" or '3/4"') .. " (hay " .. N(c.Pc) .. " %)")
    R.v.d, R.v.w = d, w
    R.titular = s .. " = " .. N(d, 4) .. " " .. u.dens .. "   w = " .. N(w, 3) .. " %"
  end }

L[4] = { id = "CO6", nom = "Movimiento de tierras", sub = "banco, suelto, compactado, agua y viajes", sis = { "kn", "kg", "t", "ing" },
  campos = { { id = "op", etq = "Volumen compactado", tipo = "opcion", ops = { "Dado", "Terraplén trapecial" } }, { id = "V", etq = "Volumen compactado", dim = "vol", pos = true, si = opn(1) },
    { id = "b", etq = "Corona b", dim = "lon", min = 0, si = opn(2) }, { id = "h", etq = "Altura h", dim = "lon", pos = true, si = opn(2) }, { id = "z", etq = "Talud z (z H : 1 V)", min = 0, si = opn(2) }, { id = "L", etq = "Longitud L", dim = "lon", pos = true, si = opn(2) },
    { id = "dm", etq = "Seco máximo (Proctor)", dim = "dens", pos = true }, { id = "gc", etq = "Compactación", dim = "pct", def = 95, min = 50, max = 110 }, { id = "wo", etq = "Humedad de colocación", dim = "pct", min = 0 },
    { id = "rb", etq = "Banco: p. u. húmedo", dim = "dens", pos = true }, { id = "wb", etq = "Banco: humedad", dim = "pct", min = 0 },
    { id = "es", etq = "Esponjamiento", dim = "pct", min = 0, def = 25 }, { id = "cam", etq = "Vagoneta (volumen suelto)", dim = "vol", opc = true, pos = true } },
  ejemplos = { { nom = "Terraplén de acceso", c = { op = 2, b = 8, h = 3, z = 2, L = 250, dm = 18.4, gc = 95, wo = 12, rb = 17.3, wb = 8, es = 25, cam = 12 } } },
  calc = function(c, R, u)
    local s, m = u.r .. "d", u.m
    local V = c.V
    R:paso("Volumen compactado y sólidos")
    if c.op == 2 then V = (c.b + c.z * c.h) * c.h * c.L; R:form("V = (b + z·h)·h·L"); R:sus("V = (" .. N(c.b) .. " + " .. N(c.z) .. "·" .. N(c.h) .. ")·" .. N(c.h) .. "·" .. N(c.L) .. " = " .. N(V, 7) .. " " .. u.vol) end
    local d = c.dm * c.gc / 100
    local Ms = d * V
    R:teo("El peso de sólidos es lo único que no cambia entre banco, vagoneta y relleno.")
    R:form(m .. "s = GC·" .. s .. "máx·V"); R:sus(m .. "s = " .. N(c.gc / 100) .. "·" .. N(c.dm) .. "·" .. N(V, 7) .. " = " .. N(Ms, 7) .. " " .. u.masa)
    local db = c.rb / (1 + c.wb / 100)
    local Vb = Ms / db
    local Vs = Vb * (1 + c.es / 100)
    local ag = Ms * (c.wo - c.wb) / 100
    R:paso("Volumen en banco y suelto"); R:form(s .. "b = " .. u.r .. "b/(1 + wb)     Vb = " .. m .. "s/" .. s .. "b     Vsuelto = Vb·(1 + E)")
    R:sus(s .. "b = " .. N(c.rb) .. "/(1 + " .. N(c.wb / 100) .. ") = " .. N(db) .. " " .. u.dens); R:sus("Vb = " .. N(Ms, 7) .. "/" .. N(db) .. " = " .. N(Vb, 7) .. " " .. u.vol); R:sus("Vsuelto = " .. N(Vb, 7) .. "·(1 + " .. N(c.es / 100) .. ") = " .. N(Vs, 7) .. " " .. u.vol)
    R:paso("Agua"); R:form("Δ" .. m .. "w = " .. m .. "s·(wcolocación − wb)"); R:sus("Δ" .. m .. "w = " .. N(Ms, 7) .. "·(" .. N(c.wo / 100) .. " − " .. N(c.wb / 100) .. ") = " .. N(ag) .. " " .. u.masa)
    local ag3 = U.conv(math.abs(ag) / u.gw, "vol", u.id, "kg")
    R:seccion("Relleno"); R:dato("V comp.", V, u.vol, "volumen compactado", 7); R:dato(s, d, u.dens, "seco en el relleno"); R:dato(m .. "s", Ms, u.masa, "sólidos", 7)
    R:seccion("Volúmenes"); R:dato("V banco", Vb, u.vol, "por excavar", 7); R:dato("V suelto", Vs, u.vol, "por transportar", 7); R:dato("Merma", (1 - V / Vb) * 100, "%", "de banco a compactado", 4)
    R:seccion("Agua y acarreo"); R:dato(ag >= 0 and "Añadir" or "Secar", ag3, "m³", "de agua, " .. N(ag3 * 1000 / U.conv(V, "vol", u.id, "kg"), 4) .. " L por m³ compactado")
    if c.cam then local n = math.ceil(Vs / c.cam - 1e-9); R:dato("Viajes", n, "", "de " .. N(c.cam) .. " " .. u.vol, 7); R:paso("Viajes"); R:sus(N(Vs, 7) .. "/" .. N(c.cam) .. " → " .. N(n, 7) .. " viajes"); R.v.n = n end
    R.v.Vb, R.v.Vs, R.v.Ms, R.v.ag = Vb, Vs, Ms, ag
    R.titular = "Banco " .. N(Vb, 5) .. "   suelto " .. N(Vs, 5) .. " " .. u.vol
  end }

L[5] = { id = "CO7", nom = "Bancos de préstamo", sub = "volumen, costo y el más económico", sis = { "kn", "kg", "t", "ing" },
  campos = { { id = "V", etq = "Volumen compactado", dim = "vol", pos = true }, { id = "op", etq = "Compacidad por", tipo = "opcion", ops = { "Relación de vacíos", "Peso unitario seco" } },
    { id = "e", etq = "e en el relleno", pos = true, si = opn(1) }, { id = "d", etq = "Seco en el relleno", dim = "dens", pos = true, si = opn(2) }, { id = "es", etq = "Esponjamiento", dim = "pct", def = 25, min = 0 },
    { id = "ct", etq = "Transporte por m³·km suelto", min = 0, def = 0 } },
  tablas = { { id = "b", tit = "Bancos", fila = "Banco", que = "banco", cols = { { id = "e", etq = "e", pos = true, si = opn(1) }, { id = "d", etq = "Seco", dim = "dens", pos = true, si = opn(2) }, { id = "c", etq = "Costo/m³" }, { id = "km", etq = "km", opc = true } } } },
  ejemplos = { { nom = "Tres bancos por relación de vacíos", c = { V = 7500, op = 1, e = 0.62, es = 25, ct = 180 }, t = { b = { { 0.95, nil, 2400, 6 }, { 0.78, nil, 3100, 9 }, { 1.12, nil, 1900, 4 } } } } },
  calc = function(c, R, u, t)
    local mejor, filas = nil, {}
    R:paso("Volumen de cada banco"); R:teo("El volumen de sólidos es el mismo en el banco y en el relleno.")
    R:form(c.op == 1 and "Vb = V·(1 + eb)/(1 + e)" or "Vb = V·" .. u.r .. "d/" .. u.r .. "db"); R:form("costo = Vb·cu + Vb·(1 + E)·km·ct")
    for i, f in ipairs(t.b) do
      local Vb = c.op == 1 and c.V * (1 + f.e) / (1 + c.e) or c.V * c.d / f.d
      local Vs = Vb * (1 + c.es / 100)
      local tr = Vs * (f.km or 0) * c.ct
      local ct = Vb * f.c + tr
      R:sus("Banco " .. f.i .. ": Vb = " .. N(c.V) .. (c.op == 1 and "·(1 + " .. N(f.e) .. ")/(1 + " .. N(c.e) .. ")" or "·" .. N(c.d) .. "/" .. N(f.d)) .. " = " .. N(Vb, 6) .. " " .. u.vol)
      R:sus("   costo = " .. N(Vb, 6) .. "·" .. N(f.c) .. " + " .. N(Vs, 6) .. "·" .. N(f.km or 0) .. "·" .. N(c.ct) .. " = " .. N(ct, 8))
      filas[i] = { "Banco " .. f.i, N(Vb, 6), N(Vs, 6), N(tr, 7), N(ct, 8) }
      if not mejor or ct < mejor[2] then mejor = { f.i, ct, Vb } end
    end
    R:seccion("Bancos"); R:tabla({ "", "V banco", "V suelto", "Transporte", "Costo total" }, filas)
    R:seccion("Más económico"); R:dato("Banco", mejor[1], "", "costo total " .. N(mejor[2], 8)); R:dato("V banco", mejor[3], u.vol, "por excavar", 6)
    R:paso("Comparación"); R:sus("El menor costo es el del banco " .. mejor[1] .. ": " .. N(mejor[2], 8))
    R.v.b, R.v.costo, R.v.Vb = mejor[1], mejor[2], mejor[3]
    R.titular = "Banco " .. mejor[1] .. ", costo " .. N(mejor[2], 8)
  end }
return L
