-- mod/plastico.lua - Limites de Atterberg y limite de contraccion.
local U = require("core.unid")
local C = require("core.curva")
local N = U.N
local L = {}
local masas = function(c) return c.op == 1 end
local COLS = { { id = "t", etq = "Tara", dim = "masa", si = masas }, { id = "h", etq = "T+húm.", dim = "masa", si = masas }, { id = "s", etq = "T+seco", dim = "masa", si = masas },
  { id = "w", etq = "w %", si = function(c) return c.op == 2 end } }
local function humedad(R, f, op, u, nom)
  if op == 2 then return f.w end
  local ms, mw = f.s - f.t, f.h - f.s
  if ms <= 0 or mw < 0 then R:error(nom .. ": revise las masas (tara < seco ≤ húmedo)"); return nil end
  local w = mw / ms * 100
  R:sus(nom .. ": w = (" .. N(f.h) .. " − " .. N(f.s) .. ")/(" .. N(f.s) .. " − " .. N(f.t) .. ")·100 = " .. N(w, 4) .. " %")
  return w
end
-- carta de plasticidad con uno o varios puntos
local function carta(pts)
  local g = { nom = "Carta de plasticidad", x = { min = 0, max = 100, tit = "Límite líquido LL (%)" }, y = { min = 0, max = 60, tit = "IP (%)" }, series = {}, guias = {},
    textos = { { 38, 21, "CL" }, { 64, 40, "CH" }, { 41, 7, "ML u OL" }, { 72, 18, "MH u OH" }, { 80, 51, "A" }, { 58, 51, "U" } }, lee = { "LL", "%", "IP", "%" } }
  for _, p in ipairs(pts) do if p[1] > 100 then g.x.max = 200; g.y.max = 120 end end
  local m = g.x.max
  g.series[1] = { col = "negro", pts = { 25.48, 4, m, 0.73 * (m - 20) } }
  g.series[2] = { col = "negro", pts = { 10, 4, 25.48, 4 } }
  g.series[3] = { col = "negro", pts = { 15.78, 7, 29.59, 7 } }
  g.series[4] = { col = "rojo", raya = true, pts = { 15.78, 7, m, 0.9 * (m - 8) } }
  g.series[5] = { col = "gris", raya = true, pts = { 50, 0, 50, m * 0.6 } }
  for _, p in ipairs(pts) do g.series[#g.series + 1] = { col = "azul", puntos = true, grande = true, pts = { p[1], p[2] } }; g.principal = #g.series; g.textos[#g.textos + 1] = { p[1] + 2, p[2] + 3, p[3] or "suelo", "azul" } end
  for i = 6, 1, -1 do -- el nombre de una zona se quita si lo tapa el del suelo
    local z = g.textos[i]
    for _, p in ipairs(pts) do if p[1] > z[1] - 18 and p[1] < z[1] + 12 and math.abs(p[2] + 1.5 - z[2]) < 8 then table.remove(g.textos, i) break end end
  end
  return g
end
L.carta = carta

L[1] = { id = "PL1", nom = "Límites de Atterberg", sub = "LL, LP, IP, fluidez, tenacidad, consistencia", sis = { "lab" },
  campos = { { id = "op", etq = "Datos", tipo = "opcion", ops = { "Masas de las latas", "Humedades" } },
    { id = "np", etq = "Rollito 3 mm", tipo = "opcion", ops = { "Se pudo hacer", "No: suelo no plástico" } },
    { id = "wn", etq = "Humedad natural (opcional)", dim = "pct", opc = true, min = 0 }, { id = "arc", etq = "% menor a 2 µm (opcional)", dim = "pct", opc = true, min = 0, max = 100 } },
  tablas = { { id = "l", tit = "L. líquido", fila = "Punto", que = "punto", cols = { { id = "n", etq = "Golpes", pos = true }, COLS[1], COLS[2], COLS[3], COLS[4] } },
    { id = "p", tit = "L. plástico", fila = "Rollito", que = "rollito", si = function(c) return c.np == 1 end, cols = COLS } },
  ejemplos = { { nom = "Arcilla: cuatro puntos y dos rollitos", c = { op = 1, np = 1, wn = 31, arc = 28 },
      t = { l = { { 16, 14.2, 41.86, 33.1 }, { 22, 13.9, 43.52, 34.4 }, { 29, 14.5, 40.31, 32.6 }, { 36, 14.1, 42.7, 34.6 } }, p = { { 14.3, 24.86, 22.9 }, { 13.8, 25.31, 23.2 } } } },
    { nom = "Un solo punto, con humedades", c = { op = 2, np = 1 }, t = { l = { { 23, nil, nil, nil, 41.2 } }, p = { { nil, nil, nil, 22.6 } } } } },
  calc = function(c, R, u, t)
    R:paso("Humedad de cada punto del límite líquido"); if c.op == 1 then R:form("w = (Mhúm − Mseca)/(Mseca − Mtara)·100") end
    local x, w = {}, {}
    for i, f in ipairs(t.l) do
      w[i] = humedad(R, f, c.op, u, N(f.n) .. " golpes"); if R.mal then return end
      if c.op == 2 then R:sus(N(f.n) .. " golpes: w = " .. N(w[i]) .. " %") end
      x[i] = math.log(f.n) / math.log(10)
      if #t.l > 1 then R:revisar(f.n >= 15 and f.n <= 35 or nil, N(f.n) .. " golpes: " .. (f.n >= 15 and f.n <= 35 and "dentro de" or "fuera de") .. " 15 a 35") end
    end
    local LL, IF
    local pts = {}
    for i = 1, #w do pts[#pts + 1] = t.l[i].n; pts[#pts + 1] = w[i] end
    if #w == 1 then
      LL = w[1] * (t.l[1].n / 25) ^ 0.121
      R:paso("Límite líquido de un punto"); R:form("LL = w·(N/25)^0.121"); R:sus("LL = " .. N(w[1]) .. "·(" .. N(t.l[1].n) .. "/25)^0.121 = " .. N(LL, 4) .. " %")
      R:revisar(t.l[1].n >= 20 and t.l[1].n <= 30, "Método de un punto: golpes entre 20 y 30")
    else
      local f, _, b, x0 = C.ajuste(x, w, 1)
      if not f then return R:error("Los puntos del límite líquido necesitan golpes distintos") end
      IF = -b[2]; LL = f(math.log(25) / math.log(10))
      R:paso("Curva de fluidez"); R:teo("Recta de mínimos cuadrados de w contra el logaritmo de los golpes. El límite líquido se lee en 25 golpes.")
      R:form("w = C − IF·log N"); R:sus("w = " .. N(b[1] + IF * x0, 4) .. " − " .. N(IF, 4) .. "·log N")
      R:sus("LL = " .. N(b[1] + IF * x0, 4) .. " − " .. N(IF, 4) .. "·log 25 = " .. N(LL, 4) .. " %")
      R:revisar(IF > 0, "La humedad baja al aumentar los golpes")
      local lo, hi = 1 / 0, -1 / 0
      for i = 1, #w do lo, hi = math.min(lo, w[i]), math.max(hi, w[i]) end
      local a = f(1); local z = f(2)
      R.graf[1] = { nom = "Curva de fluidez", x = { log = true, min = 10, max = 100, tit = "Golpes N, escala logarítmica" }, y = { min = math.floor(math.min(lo, LL) - 2), max = math.ceil(math.max(hi, LL) + 2), tit = "w (%)" },
        series = { { col = "azul", pts = { 10, a, 100, z } }, { col = "negro", puntos = true, solo = true, pts = pts } }, guias = { { 25, LL, "LL = " .. N(LL, 4) } }, principal = 1, lee = { "N", "", "w", "%" } }
    end
    R:seccion("Límites"); R:dato("LL", LL, "%", #w == 1 and "método de un punto" or "recta w-log N a 25 golpes", 4)
    R.v.LL = LL
    if c.np == 2 then R:dato("LP", "NP", "", "no se pudo determinar"); R.v.np = true; R.titular = "No plástico (NP)"; R:paso("Límite plástico"); R:sus("No se pudo formar el rollito de 3 mm: suelo no plástico (NP)"); return end
    local s = 0
    R:paso("Límite plástico")
    for i, f in ipairs(t.p) do local v = humedad(R, f, c.op, u, "Rollito " .. i); if R.mal then return end; s = s + v / #t.p end
    local LP, IP = s, LL - s
    R:sus("LP = promedio = " .. N(LP, 4) .. " %")
    R:dato("LP", LP, "%", "promedio de " .. #t.p, 4)
    if IP <= 0 then R:dato("IP", "NP", "", "LP ≥ LL: no plástico"); R.v.np = true; R.titular = "No plástico (NP)"; return end
    R:dato("IP", IP, "%", "índice de plasticidad LL − LP", 4)
    R.v.LP, R.v.IP = LP, IP
    R:paso("Índices"); R:form("IP = LL − LP"); R:sus("IP = " .. N(LL, 4) .. " − " .. N(LP, 4) .. " = " .. N(IP, 4) .. " %")
    if IF and IF > 0 then R:dato("IF", IF, "", "índice de fluidez", 4); R:dato("It", IP / IF, "", "índice de tenacidad IP/IF", 4); R:sus("It = IP/IF = " .. N(IP, 4) .. "/" .. N(IF, 4) .. " = " .. N(IP / IF, 4)) end
    if c.wn then
      local IL = (c.wn - LP) / IP
      local IC = 1 - IL
      local e = IC < 0 and "líquida" or IC < 0.25 and "muy blanda" or IC < 0.5 and "blanda" or IC < 0.75 and "media" or IC <= 1 and "firme" or "muy firme a dura"
      R:seccion("Consistencia"); R:dato("IL", IL, "", "índice de liquidez", 4); R:dato("IC", IC, "", "índice de consistencia", 4); R:dato("Estado", e, "")
      R:form("IL = (w − LP)/IP     IC = (LL − w)/IP"); R:sus("IL = (" .. N(c.wn) .. " − " .. N(LP, 4) .. ")/" .. N(IP, 4) .. " = " .. N(IL, 4) .. "     IC = " .. N(IC, 4))
    end
    if c.arc and c.arc > 0 then
      local A = IP / c.arc
      R:dato("A", A, "", "actividad: " .. (A < 0.75 and "inactiva" or A <= 1.25 and "normal" or "activa"), 4)
      R:form("A = IP/(% menor a 2 µm)"); R:sus("A = " .. N(IP, 4) .. "/" .. N(c.arc) .. " = " .. N(A, 4))
    end
    R.graf[#R.graf + 1] = carta({ { LL, IP } })
    R.titular = "LL = " .. N(LL, 3) .. "   LP = " .. N(LP, 3) .. "   IP = " .. N(IP, 3)
  end }

L[2] = { id = "PL4", nom = "Límite de contracción", sub = "método del mercurio o volúmenes", sis = { "lab" },
  campos = { { id = "op", etq = "Volúmenes", tipo = "opcion", ops = { "Con masa de mercurio", "Ya medidos" } },
    { id = "mh", sim = "Mh", etq = "Masa húmeda de la pastilla", dim = "masa", pos = true }, { id = "ms", sim = "Ms", etq = "Masa seca de la pastilla", dim = "masa", pos = true },
    { id = "h1", etq = "Mercurio en la cápsula", dim = "masa", pos = true, si = function(c) return c.op == 1 end },
    { id = "h2", etq = "Mercurio desalojado (seca)", dim = "masa", pos = true, si = function(c) return c.op == 1 end },
    { id = "rh", etq = "Densidad del mercurio", dim = "dens", def = 13.55, pos = true, si = function(c) return c.op == 1 end },
    { id = "vi", etq = "Volumen húmedo Vi", dim = "vol", pos = true, si = function(c) return c.op == 2 end }, { id = "vf", etq = "Volumen seco Vf", dim = "vol", pos = true, si = function(c) return c.op == 2 end } },
  ejemplos = { { nom = "Pastilla con mercurio", c = { op = 1, mh = 34.62, ms = 24.18, h1 = 262.9, h2 = 185.6, rh = 13.55 } } },
  calc = function(c, R, u)
    if c.mh < c.ms then return R:error("La masa húmeda debe ser mayor que la seca") end
    local w = (c.mh - c.ms) / c.ms * 100
    local vi, vf = c.vi, c.vf
    R:paso("Humedad y volúmenes"); R:form("w = (Mh − Ms)/Ms·100"); R:sus("w = (" .. N(c.mh) .. " − " .. N(c.ms) .. ")/" .. N(c.ms) .. "·100 = " .. N(w) .. " %")
    if c.op == 1 then
      vi, vf = c.h1 / c.rh, c.h2 / c.rh
      R:form("Vi = MHg/ρHg     Vf = MHg desalojado/ρHg"); R:sus("Vi = " .. N(c.h1) .. "/" .. N(c.rh) .. " = " .. N(vi) .. " " .. u.vol .. "     Vf = " .. N(c.h2) .. "/" .. N(c.rh) .. " = " .. N(vf) .. " " .. u.vol)
    end
    if vf > vi then return R:error("El volumen seco no puede ser mayor que el húmedo") end
    local LC = w - (vi - vf) * u.gw / c.ms * 100
    local RC = c.ms / (vf * u.gw)
    local cv = (w - LC) * RC
    R:paso("Límite de contracción"); R:teo("Es la humedad en la que el suelo deja de perder volumen al secarse.")
    R:form("LC = w − (Vi − Vf)·ρw/Ms·100"); R:sus("LC = " .. N(w) .. " − (" .. N(vi) .. " − " .. N(vf) .. ")·" .. N(u.gw) .. "/" .. N(c.ms) .. "·100 = " .. N(LC) .. " %")
    R:paso("Otros índices"); R:form("R = Ms/(Vf·ρw)     CV = (w − LC)·R"); R:sus("R = " .. N(c.ms) .. "/(" .. N(vf) .. "·" .. N(u.gw) .. ") = " .. N(RC) .. "     CV = " .. N(cv) .. " %")
    local G = 1 / (1 / RC - LC / 100)
    R:seccion("Límite de contracción"); R:dato("LC", LC, "%", "límite de contracción"); R:dato("R", RC, "", "relación de contracción")
    R:dato("w", w, "%", "humedad de la pastilla al moldear"); R:dato("Vi", vi, u.vol, "volumen húmedo"); R:dato("Vf", vf, u.vol, "volumen seco")
    R:dato("CV", cv, "%", "cambio volumétrico desde w"); R:dato("CL", 100 * (1 - (100 / (100 + cv)) ^ (1 / 3)), "%", "contracción lineal")
    R:form("CL = 100·(1 − ∛(100/(100 + CV)))     Gs = 1/(1/R − LC)")
    if G > 0 and G < 5 then R:dato("Gs", G, "", "estimada con R y LC") end
    R:revisar(LC > 0, "LC mayor que 0")
    R.v.LC = LC; R.titular = "LC = " .. N(LC, 4) .. " %"
  end }
return L
