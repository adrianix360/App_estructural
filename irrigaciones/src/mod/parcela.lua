-- mod/parcela.lua - Riego en parcela: agua en el suelo, surcos y melgas, aspersion y goteo.
local U = require("core.unid")
local H = require("core.hidr")
local N = U.N
local L = {}
local floor, ceil, max, min, sqrt, pi = math.floor, math.ceil, math.max, math.min, math.sqrt, math.pi
local function r3(v) return tonumber(string.format("%.3f", v)) end

-- ------------------------------------------------------------- agua en el suelo
L[1] = { id = "PA1", nom = "Agua en el suelo", sub = "agua disponible, lámina, frecuencia y tiempo de riego",
  ayuda = "CC es la capacidad de campo y PMP el punto de marchitez permanente. Si están en % del peso seco se multiplican por la densidad aparente. p es la fracción del agua disponible que se deja gastar antes de regar (0.5 es usual; 0.3 en hortalizas).",
  campos = { { id = "hu", etq = "CC y PMP en", tipo = "opcion", ops = { "% del peso", "% del volumen" } }, { id = "zr", etq = "Profundidad de raíces", dim = "m", pos = true, max = 5 }, { id = "p", etq = "Fracción de agotamiento p", pos = true, max = 1, def = 0.5 },
    { id = "et", etq = "ETc de diseño", dim = "mm/día", pos = true }, { id = "ea", etq = "Eficiencia de aplicación Ea", dim = "%", pos = true, max = 100, def = 70 }, { id = "ib", etq = "Infiltración básica", dim = "mm/h", pos = true, opc = true }, { id = "a", etq = "Área", dim = "ha", pos = true, opc = true } },
  tablas = { { id = "s", tit = "Capas", fila = "Capa", que = "capa", pie = "Capas de arriba hacia abajo", cols = { { id = "h", etq = "Espesor", dim = "cm", pos = true }, { id = "d", etq = "Da", dim = "g/cm³", pos = true }, { id = "c", etq = "CC", dim = "%", pos = true }, { id = "w", etq = "PMP", dim = "%", pos = true } } } },
  ejemplos = { { nom = "Franco arcilloso en tres capas", c = { hu = 1, zr = 0.8, p = 0.5, et = 5.6, ea = 70, ib = 9, a = 12 }, t = { s = { { 25, 1.22, 29, 14.5 }, { 30, 1.31, 27, 14 }, { 40, 1.38, 25, 13.2 } } } },
    { nom = "Franco arenoso, humedad en volumen", c = { hu = 2, zr = 0.5, p = 0.35, et = 4.8, ea = 85, ib = 25 }, t = { s = { { 60, 1.45, 21, 9 } } } } },
  calc = function(c, R, t)
    local z, ad, cc, pm, da = 0, 0, 0, 0, 0
    local fil, dib = {}, {}
    for _, s in ipairs(t.s) do
      if s.c <= s.w then return R:error("Capa " .. s.i .. ": CC debe ser mayor que PMP") end
      local h = max(0, min(s.h / 100, c.zr - z))
      local k = c.hu == 1 and s.d or 1
      if h > 0 then
        local a, b = s.c * k, s.w * k
        local l = 10 * (a - b) * h
        ad, cc, pm, da = ad + l, cc + a * h, pm + b * h, da + s.d * h
        fil[#fil + 1] = { tostring(s.i), N(h, 3), N(a, 4), N(b, 4), N(l, 4) }
        local y1, y2, m = -z, -z - h, a - c.p * (a - b)
        dib[#dib + 1] = { "zona1", { 0, y1, b, y1, b, y2, 0, y2 } }
        dib[#dib + 1] = { "zona2", { b, y1, m, y1, m, y2, b, y2 } }
        dib[#dib + 1] = { "zona3", { m, y1, a, y1, a, y2, m, y2 } }
      end
      z = z + s.h / 100
    end
    if z < c.zr - 1e-9 then return R:error("Las capas suman " .. N(z) .. " m y las raíces llegan a " .. N(c.zr) .. " m") end
    cc, pm, da = cc / c.zr, pm / c.zr, da / c.zr
    R:cap("Agua disponible en las raíces")
    R:teo("Cada capa aporta 10 (θcc − θpmp) h, en mm, con θ en % del volumen y h en metros dentro de la zona de raíces.")
    if c.hu == 1 then R:form("θ = Da w") end
    local cab = { "Capa", "h m", "θcc %", "θpmp %", "mm" }
    R:tabla(cab, fil); R:mtabla(cab, fil)
    R:c("Da", da, "g/cm³", "Densidad aparente media")
    R:c("θcc", cc, "% vol.", "Capacidad de campo media", "Σ(θcc h)/Zr"); R:c("θpmp", pm, "% vol.", "Punto de marchitez medio", "Σ(θpmp h)/Zr")
    R:c("ADT", ad, "mm", "Agua disponible total", "10 (θcc − θpmp) Zr", "10 · (# − #) · #", cc, pm, c.zr)
    R:c("AFA", ad * c.p, "mm", "Agua fácilmente aprovechable", "p ADT", "# · #", c.p, ad)
    R:cap("Programación del riego")
    local fr = ad * c.p / c.et
    local fa = max(1, floor(fr + 1e-9))
    local ln = min(fa * c.et, fr >= 1 and 1 / 0 or c.et)
    R:c("Fr", fr, "días", "Frecuencia máxima", "AFA/ETc", "#/#", ad * c.p, c.et)
    R:c("Fa", fa, "días", "Frecuencia adoptada, en días enteros")
    R:c("Ln", ln, "mm", "Lámina neta", "Fa ETc", "# · #", fa, c.et)
    R:c("Lb", ln / c.ea * 100, "mm", "Lámina bruta", "Ln/Ea", "#/#", ln, c.ea / 100)
    if c.ib then R:c("tr", ln / c.ib, "h", "Tiempo para infiltrar la lámina neta", "Ln/Ib", "#/#", ln, c.ib) end
    R:c("Vh", 10 * ln / c.ea * 100, "m³/ha", "Volumen bruto por riego y hectárea", "10 Lb", "10 · #", ln / c.ea * 100)
    if c.a then R:c("Q", c.et / c.ea * 100 * c.a * 10 / 86.4, "L/s", "Caudal continuo para toda el área", "10 ETc A/(Ea · 86.4)", "10 · # · #/(# · 86.4)", c.et, c.a, c.ea / 100) end
    R:revisar(fr >= 1, "El agua aprovechable dura al menos un día (Fr ≥ 1)")
    R:revisar(ln <= ad * c.p + 1e-9, "La lámina neta no pasa del agua aprovechable")
    R.titular = "Regar " .. N(ln, 4) .. " mm netos cada " .. fa .. " día" .. (fa > 1 and "s" or "")
    R.ln, R.adm = ln, ad / c.zr
    R:grafico{ nom = "Perfil de humedad", dib = dib, libre = true, ejes = "profundidad (m) y humedad (% vol.)", inv = true, dato = "ADT " .. N(ad, 4) .. " mm   AFA " .. N(ad * c.p, 4) .. " mm", ley = { zona1 = "No disponible", zona2 = "Con estrés", zona3 = "Aprovechable" } }
  end }
-- pasa los datos del suelo a otros modulos
local function suelo(M, d, f)
  if M.vacio("PA1") then return 0 end
  local r = M.calcular("PA1"); if not r.ln then return 0 end
  f(d.c, r, M.valores(M.por.PA1, M.d("PA1"))); return 1
end
local AV, DE = "Primero escriba sus datos en Agua en el suelo.", "agua en el suelo"

-- ------------------------------------------------------------- surcos y melgas
local sur, mel = function(c) return c.ti == 1 end, function(c) return c.ti == 2 end
L[2] = { id = "PA2", nom = "Riego por surcos y melgas", sub = "infiltración, avance, longitud, caudal y eficiencia",
  ayuda = "Infiltración acumulada: Z = k t^a + f0 t, con Z en mm y t en minutos. Avance: x = p t^r, con x en metros. En surcos Z se reparte en la separación entre surcos. La regla del cuarto pide que el agua llegue al final en la cuarta parte del tiempo de infiltración.",
  traer_aviso = AV, traer_de = DE, traer = function(M, d) return suelo(M, d, function(c, r) c.ln = r3(r.ln) end) end,
  campos = { { id = "ti", etq = "Método", tipo = "opcion", ops = { "Surcos", "Melgas" } }, { id = "ln", etq = "Lámina neta Ln", dim = "mm", pos = true }, { id = "k", etq = "Infiltración k", dim = "mm/min^a", pos = true }, { id = "a", etq = "Infiltración a", pos = true, max = 1 }, { id = "f0", etq = "Infiltración f0", dim = "mm/min", min = 0, def = 0 },
    { id = "p", etq = "Avance p", dim = "m/min^r", pos = true }, { id = "r", etq = "Avance r", pos = true, max = 1 }, { id = "ml", etq = "Longitud", tipo = "opcion", ops = { "Regla del cuarto", "Escrita" } }, { id = "l", etq = "Longitud L", dim = "m", pos = true, si = function(c) return c.ml == 2 end },
    { id = "e", etq = "Separación entre surcos", dim = "m", pos = true, si = sur }, { id = "w", etq = "Ancho de la melga", dim = "m", pos = true, si = mel }, { id = "s", etq = "Pendiente", dim = "%", pos = true, max = 20 }, { id = "n", etq = "n de Manning", pos = true, def = 0.15, si = mel },
    { id = "q", etq = "Caudal por surco o melga", dim = "L/s", pos = true, opc = true }, { id = "qd", etq = "Caudal disponible", dim = "L/s", pos = true, opc = true }, { id = "ar", etq = "Área por regar", dim = "ha", pos = true, opc = true } },
  ejemplos = { { nom = "Surcos en suelo franco", c = { ti = 1, ln = 45, k = 3.1, a = 0.52, p = 9.5, r = 0.78, ml = 1, e = 0.75, s = 0.6, q = 0.7, qd = 40, ar = 4 } },
    { nom = "Melgas de 10 m con pasto", c = { ti = 2, ln = 60, k = 3.6, a = 0.5, f0 = 0.05, p = 9, r = 0.8, ml = 2, l = 180, w = 10, s = 0.2, n = 0.15, q = 10, qd = 40, ar = 6 } } },
  calc = function(c, R)
    local function Z(t) return t <= 0 and 0 or c.k * t ^ c.a + c.f0 * t end
    local tn = H.raiz(function(t) return Z(t) - c.ln end, 1e-6, 1e6)
    if not tn then return R:error("Con esa infiltración no se llega a la lámina neta") end
    local an = c.ti == 1 and c.e or c.w
    R:cap("Tiempos y longitud")
    if c.f0 > 0 then R:c("tn", tn, "min", "Tiempo para infiltrar Ln", "t que cumple k t^a + f0 t = Ln", "de # t^# + # t = #", c.k, c.a, c.f0, c.ln)
    else R:c("tn", tn, "min", "Tiempo para infiltrar Ln", "(Ln/k)^(1/a)", "(#/#)^(1/#)", c.ln, c.k, c.a) end
    local Lo, tl
    if c.ml == 1 then
      tl = tn / 4; Lo = c.p * tl ^ c.r
      R:c("tL", tl, "min", "Tiempo de avance", "tn/4", "#/4", tn); R:c("L", Lo, "m", "Longitud", "p tL^r", "# · #^#", c.p, tl, c.r)
    else Lo = c.l; tl = (Lo / c.p) ^ (1 / c.r); R:dato("L", Lo, "m", "Longitud"); R:c("tL", tl, "min", "Tiempo de avance", "(L/p)^(1/r)", "(#/#)^(1/#)", Lo, c.p, c.r) end
    local tc = tn + tl
    R:c("tco", tc, "min", "Tiempo de riego (corte)", "tn + tL", "# + #", tn, tl)
    if c.f0 == 0 and c.a < 1 then
      local tb = 600 * (1 - c.a)
      R:c("Ib", 60 * c.k * c.a * tb ^ (c.a - 1), "mm/h", "Infiltración básica", "60 k a tb^(a − 1);  tb = 600 (1 − a) min", "60 · # · # · #^(# − 1)", c.k, c.a, tb, c.a)
    end
    R:cap("Caudal")
    local qm, qn
    if c.ti == 1 then qm = 0.63 / c.s; R:c("Qmáx", qm, "L/s", "Caudal máximo no erosivo por surco", "0.63/S(%)", "0.63/#", c.s)
    else
      local s = c.s / 100
      qm = 0.1765 * s ^ -0.75 * c.w
      R:c("Qmáx", qm, "L/s", "Caudal máximo no erosivo por melga", "0.1765 S^(−0.75) w", "0.1765 · #^(−0.75) · #", s, c.w)
      qn = 0.00595 * Lo * sqrt(s) / c.n * c.w
      R:c("Qmín", qn, "L/s", "Caudal mínimo para cubrir el ancho", "0.00595 L √S/n · w", "0.00595 · # · √#/# · #", Lo, s, c.n, c.w)
    end
    local q = c.q or qm
    R:c("Q", q, "L/s", c.q and "Caudal por unidad" or "Caudal por unidad (se usa el máximo)")
    R:cap("Volúmenes y eficiencia")
    local vr, va = c.ln / 1000 * an * Lo, q * tc * 60 / 1000
    R:c("Vreq", vr, "m³", "Volumen requerido", "Ln " .. (c.ti == 1 and "e" or "w") .. " L/1000", "# · # · #/1000", c.ln, an, Lo)
    R:c("Vap", va, "m³", "Volumen aplicado", "0.06 Q tco", "0.06 · # · #", q, tc)
    -- lamina infiltrada media, por trapecios
    local xs, zs, ts, zm, n = {}, {}, {}, 0, 20
    for i = 0, n do
      local x = Lo * i / n
      local t = x > 0 and (x / c.p) ^ (1 / c.r) or 0
      xs[i + 1], ts[i + 1], zs[i + 1] = x, t, Z(tc - t)
      zm = zm + zs[i + 1] * ((i == 0 or i == n) and 0.5 or 1) / n
    end
    local vi = zm / 1000 * an * Lo
    R:c("Zm", zm, "mm", "Lámina media infiltrada", "promedio de k (tco − tx)^a a lo largo del campo")
    R:c("Vi", vi, "m³", "Volumen infiltrado", "Zm · ancho · L/1000", "# · # · #/1000", zm, an, Lo)
    R:c("Ea", vr / va * 100, "%", "Eficiencia de aplicación", "Vreq/Vap", "#/#", vr, va)
    R:c("Pp", (vi - vr) / va * 100, "%", "Percolación profunda", "(Vi − Vreq)/Vap", "(# − #)/#", vi, vr, va)
    R:c("Pe", (va - vi) / va * 100, "%", "Escurrimiento al final", "(Vap − Vi)/Vap", "(# − #)/#", va, vi, va)
    if c.qd then
      R:cap("Turnos")
      local nu = floor(c.qd / q + 1e-9)
      R:c("N", nu, "", (c.ti == 1 and "Surcos" or "Melgas") .. " regados a la vez", "entero(Qdisp/Q)", "entero(#/#)", c.qd, q)
      R:revisar(nu >= 1, "El caudal disponible alcanza para una unidad")
      if c.ar and nu >= 1 then
        local tot = ceil(c.ar * 1e4 / (an * Lo) - 1e-9)
        local tu = ceil(tot / nu)
        R:c("Nt", tot, "", "Unidades en toda el área", "A/(ancho · L)", "#/(# · #)", c.ar * 1e4, an, Lo)
        R:c("Turnos", tu, "", "Número de turnos", "Nt/N", "#/#", tot, nu)
        R:c("T", tu * tc / 60, "h", "Tiempo para regar toda el área", "turnos · tco/60", "# · #/60", tu, tc)
      end
    end
    R:revisar(q <= qm + 1e-9, "El caudal no erosiona (Q ≤ Qmáx)")
    if qn then R:revisar(q >= qn, "El caudal cubre el ancho de la melga (Q ≥ Qmín)") end
    R:revisar(tl <= tn / 4 * 1.001, "Regla del cuarto: tL ≤ tn/4")
    R:revisar(va >= vi, "El caudal alcanza para lo que se infiltra (Vap ≥ Vi)")
    R:revisar(vr / va >= 0.6, "Eficiencia de aplicación de al menos 60 %")
    R.titular = "L = " .. N(Lo, 4) .. " m, riego de " .. N(tc, 4) .. " min, eficiencia " .. N(vr / va * 100, 3) .. " %"
    local p1, p2, p3 = {}, {}, {}
    for i = 1, #xs do p1[2 * i - 1], p1[2 * i], p2[2 * i - 1], p2[2 * i], p3[2 * i - 1], p3[2 * i] = xs[i], ts[i], xs[i], tc, xs[i], zs[i] end
    R:grafico{ nom = "Avance y oportunidad", x = { min = 0, max = Lo, tit = "distancia, m" }, y = { min = 0, max = tc * 1.1, tit = "tiempo, min" }, lee = { "x", "m", "t", "min" }, series = { { nom = "Avance", col = "azul", pts = p1 }, { nom = "Corte", col = "rojo", pts = p2, raya = true } }, textos = { { Lo * 0.4, tc * 0.6, "tiempo de infiltración" } } }
    R:grafico{ nom = "Lámina infiltrada", x = { min = 0, max = Lo, tit = "distancia, m" }, y = { min = 0, max = zs[1] * 1.15, tit = "Z, mm", inv = true }, lee = { "x", "m", "Z", "mm" }, series = { { nom = "Infiltrada", col = "azul", pts = p3, relleno = true }, { nom = "Lámina neta", col = "rojo", pts = { 0, c.ln, Lo, c.ln }, raya = true } } }
  end }

-- ------------------------------------------------------------- aspersion
local LATE = { 1, 1.25, 1.5, 2, 3, 4, 5, 6, 8 }
local function g_lateral(R, xs, ps, nom, pa, dp, un, ent)
  local pts, pmi, pma = ent and { 0, ent } or {}, 1 / 0, ent or 0
  for i = 1, #xs do pts[#pts + 1] = xs[i]; pts[#pts + 1] = ps[i]; pmi, pma = min(pmi, ps[i]), max(pma, ps[i]) end
  local lo, hi = min(pmi, pma - dp), pma                    -- la franja cuelga de la presion mayor
  local m = (hi - lo) * 0.12
  local XM = xs[#xs]
  R:grafico{ nom = nom, x = { min = 0, max = XM, tit = "distancia desde la entrada, m" }, y = { min = lo - m, max = hi + m, tit = "presión, " .. un }, lee = { "x", "m", "P", un },
    banda = { { 0, pma - dp, XM, pma - dp }, { 0, pma, XM, pma }, nom = "Tolerancia" },
    series = { { nom = "Presión", col = "azul", pts = pts, puntos = #xs <= 40 }, { nom = "Nominal", col = "rojo", pts = { 0, pa, XM, pa }, raya = true } } }
end
L[3] = { id = "PA3", nom = "Riego por aspersión", sub = "lámina, intensidad, turnos, lateral, principal y bomba",
  ayuda = "El campo se riega con laterales de largo LX que se mueven a lo largo de LY. El desnivel es positivo si el lateral sube. El diámetro del lateral puede quedar vacío: se busca el menor que mantiene la variación de presión en 20 %.",
  traer_aviso = AV, traer_de = DE, traer = function(M, d) return suelo(M, d, function(c, r, v) c.ad, c.zr, c.pf, c.et = r3(r.adm), v.zr, v.p, v.et; if v.ib then c.ib = v.ib end end) end,
  campos = { { id = "ad", etq = "Agua disponible", dim = "mm/m", pos = true }, { id = "zr", etq = "Profundidad de raíces", dim = "m", pos = true, max = 5 }, { id = "pf", etq = "Fracción de agotamiento p", pos = true, max = 1, def = 0.5 }, { id = "et", etq = "ETc de diseño", dim = "mm/día", pos = true },
    { id = "ea", etq = "Eficiencia de aplicación Ea", dim = "%", pos = true, max = 100, def = 75 }, { id = "ib", etq = "Infiltración básica", dim = "mm/h", pos = true }, { id = "q", etq = "Caudal del aspersor", dim = "m³/h", pos = true }, { id = "pa", etq = "Presión del aspersor", dim = "m", pos = true },
    { id = "sa", etq = "Entre aspersores Sa", dim = "m", pos = true }, { id = "sl", etq = "Entre posiciones Sl", dim = "m", pos = true }, { id = "di", etq = "Diámetro mojado", dim = "m", pos = true, opc = true }, { id = "lx", etq = "Campo LX (lateral)", dim = "m", pos = true }, { id = "ly", etq = "Campo LY (principal)", dim = "m", pos = true },
    { id = "ho", etq = "Horas de trabajo por día", dim = "h", pos = true, max = 24, def = 12 }, { id = "tc", etq = "Cambio de posición", dim = "h", min = 0, def = 1 }, { id = "ds", etq = "Días sin riego por ciclo", dim = "días", min = 0, def = 0 }, { id = "dl", etq = "Diámetro int. del lateral", dim = "mm", pos = true, opc = true }, { id = "cl", etq = "C Hazen-W. del lateral", pos = true, def = 130 },
    { id = "zl", etq = "Desnivel del lateral", dim = "m", neg = true, def = 0 }, { id = "ha", etq = "Altura del elevador", dim = "m", min = 0, def = 1 }, { id = "vp", etq = "Velocidad en la principal", dim = "m/s", pos = true, def = 1.5 }, { id = "cp", etq = "C Hazen-W. principal", pos = true, def = 150 }, { id = "lp", etq = "Largo de la principal", dim = "m", pos = true, opc = true },
    { id = "zp", etq = "Desnivel hasta el lateral", dim = "m", neg = true, def = 0 }, { id = "hs", etq = "Altura de succión", dim = "m", min = 0, def = 0 }, { id = "ef", etq = "Eficiencia de la bomba", dim = "%", pos = true, max = 100, def = 70 } },
  ejemplos = { { nom = "Campo de 150 × 180 m, marco 12 × 18", c = { ad = 150, zr = 0.6, pf = 0.5, et = 5.2, ea = 75, ib = 12, q = 1.75, pa = 28, sa = 12, sl = 18, di = 29, lx = 150, ly = 180, ho = 14, tc = 1, ds = 1, cl = 130, zl = 0, ha = 1, vp = 1.5, cp = 150, lp = 200, zp = 3, hs = 2, ef = 70 } },
    { nom = "Lateral que sube 1.5 m", c = { ad = 120, zr = 0.9, pf = 0.5, et = 6, ea = 80, ib = 20, q = 2.4, pa = 35, sa = 12, sl = 18, lx = 120, ly = 144, ho = 12, tc = 1, ds = 0, cl = 130, zl = 1.5, ha = 1.5, vp = 2, cp = 150, ef = 65 } } },
  calc = function(c, R)
    R:cap("Lámina e intervalo")
    local lm = c.ad * c.zr * c.pf
    R:c("Lmáx", lm, "mm", "Lámina neta máxima", "AD Zr p", "# · # · #", c.ad, c.zr, c.pf)
    local fr = lm / c.et; local fa = max(1, floor(fr + 1e-9))
    R:c("Fr", fr, "días", "Intervalo máximo", "Lmáx/ETc", "#/#", lm, c.et); R:c("Fa", fa, "días", "Intervalo adoptado, en días enteros")
    local ln = fa * c.et; local lb = ln / c.ea * 100
    R:c("Ln", ln, "mm", "Lámina neta por riego", "Fa ETc", "# · #", fa, c.et); R:c("Lb", lb, "mm", "Lámina bruta", "Ln/Ea", "#/#", ln, c.ea / 100)
    R:cap("Aspersor y turnos")
    local ia = 1000 * c.q / (c.sa * c.sl)
    R:c("Ia", ia, "mm/h", "Intensidad de aplicación", "1000 q/(Sa Sl)", "1000 · #/(# · #)", c.q, c.sa, c.sl)
    local tr = lb / ia
    R:c("tr", tr, "h", "Tiempo de riego por posición", "Lb/Ia", "#/#", lb, ia)
    local np = floor(c.ho / (tr + c.tc) + 1e-9)
    R:c("np", np, "", "Posiciones por día de cada lateral", "entero[h/(tr + tc)]", "entero[#/(# + #)]", c.ho, tr, c.tc)
    if np < 1 then return R:error("Una posición tarda " .. N(tr + c.tc, 3) .. " h y el día de trabajo tiene " .. N(c.ho) .. " h") end
    local dias = fa - c.ds
    if dias <= 0 then return R:error("Los días sin riego deben ser menos que el intervalo de " .. fa .. " días") end
    local pt = ceil(c.ly / c.sl - 1e-9)
    R:c("Np", pt, "", "Posiciones en el campo", "LY/Sl", "#/#", c.ly, c.sl)
    local nl = ceil(pt / (np * dias) - 1e-9)
    R:c("NL", nl, "", "Laterales trabajando a la vez", "Np/(np días útiles)", "#/(# · #)", pt, np, dias)
    R:cap("Lateral")
    local ne = max(1, floor(c.lx / c.sa + 1e-9))
    local ql = ne * c.q
    R:c("Ne", ne, "", "Aspersores por lateral", "entero(LX/Sa)", "entero(#/#)", c.lx, c.sa)
    R:c("QL", ql, "m³/h", "Caudal del lateral", "Ne q", "# · #", ne, c.q)
    local Ll = (ne - 0.5) * c.sa
    R:c("L", Ll, "m", "Largo hasta el último aspersor", "(Ne − 0.5) Sa", "(# − 0.5) · #", ne, c.sa)
    local F = H.christ(ne, 1.852, true)
    local function hf(D) return H.hazen(ql / 3600, D, c.cl) * Ll * F end
    local da, D = 0.2 * c.pa, c.dl and c.dl / 1000
    local nomd = ""
    if not D then
      for _, p in ipairs(LATE) do D = p * 0.0254; nomd = " (" .. N(p) .. '")'; if hf(D) + math.abs(c.zl) <= da then break end end
      R:c("DL", D * 1000, "mm", "Diámetro del lateral" .. nomd, "menor comercial con hf + Δz ≤ 20 % Pa")
    else R:c("DL", c.dl, "mm", "Diámetro interior del lateral") end
    R:c("F", F, "", "Factor de salidas de Christiansen", "[2N F1 − 1]/(2N − 1);  F1 = 1/2.852 + 1/(2N) + √0.852/(6N²)")
    local h = hf(D)
    R:c("hf", h, "m", "Fricción en el lateral", "10.674 Q^1.852/(C^1.852 D^4.871) L F", "10.674 · #^1.852/(#^1.852 · #^4.871) · # · #", ql / 3600, c.cl, D, Ll, F)
    R:c("ΔPadm", da, "m", "Variación admisible", "0.20 Pa", "0.20 · #", c.pa)
    local pin = c.pa + 0.75 * h + 0.5 * c.zl + c.ha
    R:c("Pin", pin, "m", "Presión en la entrada del lateral", "Pa + 0.75 hf + 0.5 Δz + ha", "# + 0.75 · # + 0.5 · # + #", c.pa, h, c.zl, c.ha)
    R:cap("Principal y bomba")
    local Q = nl * ql
    R:c("Q", Q, "m³/h", "Caudal del sistema", "NL QL", "# · #", nl, ql)
    local dr = sqrt(4 * Q / 3600 / (pi * c.vp)); local dp, pu = H.comercial(dr)
    R:c("Dreq", dr * 1000, "mm", "Diámetro requerido", "√[4Q/(π v)]", "√[4 · #/(π · #)]", Q / 3600, c.vp)
    R:c("Dp", dp * 1000, "mm", "Diámetro adoptado" .. (pu and " (" .. pu .. '")' or ""))
    local lp = c.lp or c.ly
    local hp = H.hazen(Q / 3600, dp, c.cp) * lp
    R:c("hfp", hp, "m", "Fricción en la principal", "10.674 Q^1.852/(C^1.852 D^4.871) L", "10.674 · #^1.852/(#^1.852 · #^4.871) · #", Q / 3600, c.cp, dp, lp)
    local hm = 0.1 * (0.75 * h + hp)
    local hd = pin + hp + c.zp + c.hs + hm
    R:c("hm", hm, "m", "Pérdidas menores, 10 % de la fricción", "0.10 (0.75 hf + hfp)", "0.10 · (0.75 · # + #)", h, hp)
    R:c("HDT", hd, "m", "Carga dinámica total", "Pin + hfp + Δz + hs + hm", "# + # + # + # + #", pin, hp, c.zp, c.hs, hm)
    local kw = U.gw() * Q / 3600 * hd / (c.ef / 100)
    R:c("Pot", kw, "kW", "Potencia de la bomba (" .. N(kw / 0.7457, 3) .. " HP)", "γ Q HDT/η", "# · # · #/#", U.gw(), Q / 3600, hd, c.ef / 100)
    R:revisar(ia <= c.ib, "La intensidad no pasa de la infiltración del suelo (Ia ≤ Ib)")
    R:revisar(h + math.abs(c.zl) <= da + 1e-9, "Variación de presión en el lateral ≤ 20 % de Pa")
    if c.di then R:revisar(c.sa <= 0.5 * c.di + 1e-9 and c.sl <= 0.65 * c.di + 1e-9, "Marco dentro del diámetro mojado (Sa ≤ 50 % y Sl ≤ 65 %)") end
    R:revisar(fr >= 1, "La lámina aprovechable dura al menos un día")
    R.titular = nl .. (nl > 1 and " laterales de " or " lateral de ") .. ne .. " aspersores; bomba de " .. N(kw, 3) .. " kW"
    local ps, xs = H.lateral(ne, c.q / 3600, c.sa, c.sa / 2, pin - c.ha, c.zl, function(q) return H.hazen(q, D, c.cl) end)
    g_lateral(R, xs, ps, "Presión en el lateral", c.pa, da, "m", pin - c.ha)
    local fil = {}; for i = 1, ne do fil[i] = { tostring(i), N(xs[i], 4), N(ps[i], 4), N(c.q * sqrt(max(0, ps[i]) / c.pa), 4) } end
    R:paso("Presión en cada aspersor"); R:mtabla({ "Aspersor", "x m", "P m", "q m³/h" }, fil)
    -- planta: el campo, la principal y los laterales
    local d = { { "terr", { 0, 0, c.lx, 0, c.lx, c.ly, 0, c.ly } }, { "lin", "rojo", { 0, 0, 0, c.ly }, nom = "Principal" } }
    for k = 1, nl do
      local y = min(c.ly, (floor((k - 1) * pt / nl) + 0.5) * c.sl)
      d[#d + 1] = { "lin", "azul", { 0, y, Ll, y }, nom = "Lateral" }
      d[#d + 1] = { "txt", Ll / 2, y, " ", "azul" }
    end
    d[#d + 1] = { "ch", 0, c.lx, 0, N(c.lx) .. " m" }; d[#d + 1] = { "cv", c.lx * 1.04, 0, c.ly, N(c.ly) .. " m" }
    R:grafico{ nom = "Planta del campo", dib = d, plano = true }
  end }

-- ------------------------------------------------------------- goteo
local function blas(q, d) return 0.473 * q ^ 1.75 / d ^ 4.75 end      -- q en L/h, d en mm, J en m/m
L[4] = { id = "PA4", nom = "Riego por goteo", sub = "necesidades, emisores, tolerancia, lateral y terciaria",
  ayuda = "Kl: coeficiente de localización, promedio de los dos valores centrales de Aljibury, Decroix, Hoare y Keller. fe es la longitud equivalente de la conexión de cada emisor. La tolerancia de presión se reparte entre lateral y terciaria.",
  traer_aviso = AV, traer_de = DE, traer = function(M, d) return suelo(M, d, function(c, _, v) c.eto, c.kc = v.et, 1 end) end,
  campos = { { id = "eto", etq = "ETo de diseño", dim = "mm/día", pos = true }, { id = "kc", etq = "Kc", pos = true, max = 1.5 }, { id = "a", etq = "Entre hileras a", dim = "m", pos = true }, { id = "b", etq = "Entre plantas b", dim = "m", pos = true }, { id = "dc", etq = "Diámetro de copa", dim = "m", pos = true },
    { id = "kv", etq = "Factor clima y advección", pos = true, def = 1.2 }, { id = "ea", etq = "Eficiencia de aplicación Ea", dim = "%", pos = true, max = 100, def = 90 }, { id = "ci", etq = "CE del agua de riego", dim = "dS/m", min = 0, def = 0.5 }, { id = "ce", etq = "CE máxima del cultivo", dim = "dS/m", pos = true, def = 8 },
    { id = "cu", etq = "Uniformidad CU", dim = "%", pos = true, max = 100, def = 90 }, { id = "q", etq = "Caudal del emisor", dim = "L/h", pos = true }, { id = "ha", etq = "Presión del emisor", dim = "m", pos = true, def = 10 }, { id = "x", etq = "Exponente del emisor", pos = true, max = 1, def = 0.5 }, { id = "cv", etq = "Variación de fábrica CV", min = 0, max = 0.3, def = 0.05 },
    { id = "ra", etq = "Radio mojado", dim = "m", pos = true }, { id = "pm", etq = "Suelo mojado mínimo", dim = "%", pos = true, max = 100, def = 33 }, { id = "iv", etq = "Intervalo de riego", dim = "días", pos = true, def = 1 }, { id = "rl", etq = "Tolerancia al lateral", dim = "%", pos = true, max = 100, def = 55 },
    { id = "ll", etq = "Largo del lateral", dim = "m", pos = true }, { id = "dl", etq = "Diámetro int. del lateral", dim = "mm", pos = true }, { id = "fe", etq = "Conexión fe", dim = "m", min = 0, def = 0.2 }, { id = "sl", etq = "Pendiente del lateral", dim = "%", neg = true, def = 0 },
    { id = "lt", etq = "Largo de la terciaria", dim = "m", pos = true }, { id = "dt", etq = "Diámetro int. terciaria", dim = "mm", pos = true }, { id = "st", etq = "Pendiente de la terciaria", dim = "%", neg = true, def = 0 } },
  ejemplos = { { nom = "Cítricos a 6 × 4 m", c = { eto = 5.4, kc = 0.7, a = 6, b = 4, dc = 3.4, kv = 1.2, ea = 90, ci = 0.6, ce = 8, cu = 90, q = 4, ha = 10, x = 0.5, cv = 0.05, ra = 0.8, pm = 33, iv = 1, rl = 55, ll = 72, dl = 13.6, fe = 0.2, sl = 0, lt = 60, dt = 45.2, st = 0 } },
    { nom = "Papaya a 3 × 2.5 m, lateral que baja", c = { eto = 5, kc = 1, a = 3, b = 2.5, dc = 2.2, kv = 1.15, ea = 90, ci = 0.4, ce = 6, cu = 90, q = 2.3, ha = 10, x = 0.45, cv = 0.04, ra = 0.55, pm = 30, iv = 1, rl = 50, ll = 60, dl = 13.6, fe = 0.15, sl = -0.5, lt = 45, dt = 45.2, st = 0.3 } } },
  calc = function(c, R)
    local mr = c.a * c.b
    R:cap("Necesidades de agua")
    local A = min(1, pi * c.dc ^ 2 / 4 / mr)
    R:c("A", A, "", "Fracción de área sombreada", "π Dc²/(4 a b) ≤ 1", "π · #²/(4 · # · #)", c.dc, c.a, c.b)
    local K = { 1.34 * A, 0.1 + A, A + 0.5 * (1 - A), A + 0.15 * (1 - A) }
    R:form("Aljibury 1.34A;  Decroix 0.1 + A;  Hoare A + 0.5(1 − A);  Keller A + 0.15(1 − A)")
    R:sus(N(K[1], 4) .. ";  " .. N(K[2], 4) .. ";  " .. N(K[3], 4) .. ";  " .. N(K[4], 4))
    table.sort(K)
    local kl = min(1, (K[2] + K[3]) / 2)
    R:c("Kl", kl, "", "Coeficiente de localización", "promedio de los dos centrales", "(# + #)/2", K[2], K[3])
    local nn = c.eto * c.kc * kl * c.kv
    R:c("ETc", c.eto * c.kc, "mm/día", "Evapotranspiración del cultivo", "Kc ETo", "# · #", c.kc, c.eto)
    R:c("Nn", nn, "mm/día", "Necesidades netas", "ETc Kl Kv", "# · # · #", c.eto * c.kc, kl, c.kv)
    local lr = c.ci / (2 * c.ce)
    R:c("LR", lr, "", "Fracción de lavado", "CEa/(2 CEmáx)", "#/(2 · #)", c.ci, c.ce)
    local kk = max(1 - c.ea / 100, lr)
    if kk >= 1 then return R:error("La fracción de lavado llega a 1: el agua es demasiado salina") end
    local nt = nn / ((1 - kk) * c.cu / 100)
    R:c("Nt", nt, "mm/día", "Necesidades totales", "Nn/[(1 − K) CU];  K = máx(1 − Ea, LR)", "#/[(1 − #) · #]", nn, kk, c.cu / 100)
    local vp = nt * mr
    R:c("Vp", vp, "L/día", "Volumen por planta y día", "Nt a b", "# · # · #", nt, c.a, c.b)
    R:cap("Emisores")
    local ae = pi * c.ra ^ 2
    R:c("Ae", ae, "m²", "Área mojada por emisor", "π r²", "π · #²", c.ra)
    local e = max(1, ceil(mr * c.pm / 100 / ae - 1e-9))
    R:c("e", e, "", "Emisores por planta", "a b P/(100 Ae), hacia arriba", "# · # · #/(100 · #)", c.a, c.b, c.pm, ae)
    R:c("P", e * ae / mr * 100, "%", "Suelo mojado", "100 e Ae/(a b)", "100 · # · #/(# · #)", e, ae, c.a, c.b)
    local se = c.b / e
    R:c("Se", se, "m", "Separación entre emisores", "b/e", "#/#", c.b, e)
    local tr = vp * c.iv / (e * c.q)
    R:c("tr", tr, "h", "Tiempo por riego", "Vp I/(e q)", "# · #/(# · #)", vp, c.iv, e, c.q)
    R:cap("Tolerancia de presiones")
    local qs = c.q * c.cu / 100 / (1 - 1.27 * c.cv / sqrt(e))
    R:c("qns", qs, "L/h", "Caudal mínimo admisible", "q CU/(1 − 1.27 CV/√e)", "# · #/(1 − 1.27 · #/√#)", c.q, c.cu / 100, c.cv, e)
    local hs = (qs / c.q) ^ (1 / c.x) * c.ha
    R:c("hns", hs, "m", "Presión mínima admisible", "ha (qns/q)^(1/x)", "# · (#/#)^(1/#)", c.ha, qs, c.q, c.x)
    if hs >= c.ha then return R:error("Con esa uniformidad y variación de fábrica no queda tolerancia de presión: use un emisor con menor CV o más emisores") end
    local dH = 2.5 * (c.ha - hs)
    local d1, d2 = dH * c.rl / 100, dH * (1 - c.rl / 100)
    R:c("ΔH", dH, "m", "Tolerancia de la subunidad", "2.5 (ha − hns)", "2.5 · (# − #)", c.ha, hs)
    -- lateral
    local function tubo(tit, Lg, d, q, s, fe, pen, tol, hm, sub)
      R:cap(tit)
      local n = max(1, floor(Lg / s + 1e-9))
      R:c("n" .. sub, n, "", "Salidas", "entero(L/s)", "entero(#/#)", Lg, s)
      local Q = n * q
      R:c("Q" .. sub, Q, "L/h", "Caudal de entrada", "n q", "# · #", n, q)
      local J = blas(Q, d) * (s + fe) / s
      R:c("J" .. sub, J, "m/m", "Pérdida unitaria (Blasius)", "0.473 Q^1.75/d^4.75 · (s + fe)/s", "0.473 · #^1.75/#^4.75 · (# + #)/#", Q, d, s, fe, s)
      local F, l = H.christ(n, 1.75), n * s
      R:c("F" .. sub, F, "", nil, "1/2.75 + 1/(2n) + √0.75/(6n²)", "1/2.75 + 1/(2 · #) + √0.75/(6 · #²)", n, n)
      local hf, dz = J * F * l, pen / 100 * l
      R:c("hf" .. sub, hf, "m", "Fricción", "J F L", "# · # · #", J, F, l)
      local h0 = hm + 0.73 * hf + dz / 2
      R:c("h" .. sub, h0, "m", "Presión en la entrada", "hm + 0.73 hf + Δz/2", "# + 0.73 · # + #/2", hm, hf, dz)
      local ps, xs = H.lateral(n, q, s, s, h0, dz, function(k) return blas(k, d) * (s + fe) / s end)
      local a, b = h0, h0; for i = 1, n do a, b = min(a, ps[i]), max(b, ps[i]) end
      R:c("Δh" .. sub, b - a, "m", "Variación de presión", "hmáx − hmín", "# − #", b, a)
      R:revisar(b - a <= tol + 1e-9, "Variación en " .. (sub == "L" and "el lateral" or "la terciaria") .. ": " .. N(b - a, 3) .. " m ≤ " .. N(tol, 3) .. " m")
      g_lateral(R, xs, ps, "Presión en " .. (sub == "L" and "el lateral" or "la terciaria"), hm, tol, "m", h0)
      return h0, Q
    end
    local h0, Q = tubo("Lateral", c.ll, c.dl, c.q, se, c.fe, c.sl, d1, c.ha, "L")
    local ht, Qt = tubo("Terciaria", c.lt, c.dt, Q, c.a, c.fe, c.st, d2, h0, "T")
    R:c("Qs", Qt / 3600, "L/s", "Caudal de la subunidad", "QT/3600", "#/3600", Qt)
    R:revisar(e * ae / mr * 100 >= c.pm - 1e-9, "Suelo mojado de al menos " .. N(c.pm) .. " %")
    R:revisar(tr <= 24 * c.iv, "El tiempo de riego cabe en el intervalo")
    R.titular = e .. (e > 1 and " emisores" or " emisor") .. " por planta, " .. N(tr, 3) .. " h de riego, " .. N(ht, 4) .. " m de presión"
  end }
return L
