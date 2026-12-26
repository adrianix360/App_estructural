-- Comprueba los calculos con ejemplos publicados, con soluciones exactas y con balances de energia y de fuerzas.
local T = require("util")
local M, U, H = require("core.modulos"), require("core.unid"), require("core.hidr")
local g = U.g
-- calcula un modulo con los datos dados y devuelve los resultados por simbolo
local function corre(id, c, t)
  local m = M.por[id]
  M.cargar_ejemplo(id, 1); local d = M.datos[id]
  d.c, d.ej = c, nil; if t then d.t = t end
  local R = M.calcular(id)
  T.ok(not R.mal and #R.faltan == 0, id .. ": " .. tostring(R.mal) .. " " .. table.concat(R.faltan, "; "))
  local v = {}
  for _, s in ipairs(R.sec) do if s.sim then v[s.sim] = tonumber(s.val) or s.val end end
  return v, R
end

-- FAO 56, ejemplo 17 (Bangkok, abril) y ejemplo 8 (radiacion)
local ag = require("mod.agua")
local r = ag.penman({ tx = 34.8, tn = 25.6, ea = 2.85, u = 2, n = 8.5 }, 13 + 44 / 60, 2, 105, 0.14)
T.cerca(r.ETo, 5.72, 0.005, "FAO 56 ej. 17, ETo") ; T.cerca(r.Ra, 38.06, 0.003, "Ra"); T.cerca(r.Rn, 14.33, 0.005, "Rn"); T.cerca(r.D, 0.246, 0.005, "Δ")
T.cerca(ag.penman({ tx = 25, tn = 15, ea = 1.5, u = 2, n = 5 }, -20, 0, 246).Ra, 32.2, 0.003, "FAO 56 ej. 8, Ra")
T.cerca(ag.pefec(2, 100), 84, 1e-9, "USDA P=100"); T.cerca(ag.pefec(2, 250), ag.pefec(2, 250.0001), 1e-5, "USDA continua"); T.cerca(ag.pefec(3, 100), 56, 1e-9, "FAO P=100"); T.ok(ag.pefec(3, 10) == 0, "FAO P=10")
-- Kc por etapas: el promedio ponderado de los meses da el del ciclo
local e = { 25, 40, 45, 30, 0.3, 1.2, 0.6 }
local k, f = ag.kcmes(e, 343); local s, n = 0, 0
for i = 1, 12 do s = s + k[i] * f[i] * H.DIAS[i]; n = n + f[i] * H.DIAS[i] end
T.cerca(n, 140, 1e-9, "días con cultivo"); T.cerca(s / n, (25 * 0.3 + 40 * 0.75 + 45 * 1.2 + 30 * 0.9) / 140, 1e-6, "Kc medio")
-- demanda a mano: 10 ha, ETc 115.978, Pe 12.3, Er 0.42 en agosto
local cl = {}; for i = 1, 12 do cl[i] = { e = 50, p = 0 } end; cl[8] = { e = 112.6, p = 12.3 }
local ks = { a = 10 }; for i = 1, 12 do ks["k" .. i] = 1.03 end
local v = corre("AG3", { mo = 1, ec = 100, ed = 100, ea = 42, pe = 1 }, { k = { ks }, m = cl })
T.cerca(v.Qd, 10 * (1.03 * 112.6 - 12.3) * 10 / 0.42 / (31 * 86.4), 1e-4, "Qd de agosto")
-- embalse: un solo mes con deficit
local b = {}; for i = 1, 12 do b[i] = { o = 1, d = 0.5 } end; b[3] = { o = 0.2, d = 0.5 }; b[4] = { o = 0.4, d = 0.5 }
v = corre("AG4", { a = 100, ec = 0, pe = 0, mu = 0 }, { m = b }); T.cerca(v.Vu, (0.3 * 31 + 0.1 * 30) * 0.0864, 1e-4, "volumen útil"); T.cerca(v.Ar, 40, 1e-6, "área regable")

-- riego: valores publicados en la ficha de la app de referencia (goteo y surcos)
v = corre("PA4", { eto = 5.5, kc = 0.75, a = 6, b = 4, dc = math.sqrt(4 * 24 * 0.4009 / math.pi), kv = 1.2, ea = 90, ci = 0.5, ce = 8, cu = 90, q = 4, ra = 0.8, pm = 33, ll = 50, dl = 13.6, lt = 48, dt = 45 })
T.cerca(v.Kl, 0.519, 1e-3, "goteo Kl"); T.cerca(v.Nn, 2.5692, 1e-3, "goteo Nn"); T.cerca(v.Nt, 3.1718, 1e-3, "goteo Nt"); T.cerca(v.Vp, 76.1244, 1e-3, "goteo Vp"); T.cerca(v.P, 33.5103, 1e-4, "goteo P"); T.ok(v.e == 4, "goteo e = 4")
v = corre("PA2", { ti = 1, ln = 80, k = 80 / 214.4766 ^ 0.5, a = 0.5, p = 162.3768 / 53.6191 ^ 0.8, r = 0.8, ml = 1, e = 0.5, s = 0.84, q = 0.6 })
T.cerca(v.tL, 53.6191, 1e-4, "surco tL"); T.cerca(v.L, 162.3768, 1e-4, "surco L"); T.cerca(v.Vreq, 6.4951, 1e-4, "surco Vreq"); T.cerca(v.Vap, 9.6514, 1e-4, "surco Vap"); T.cerca(v.Ea, 67.2964, 1e-4, "surco Ea"); T.cerca(v["Qmáx"], 0.75, 1e-4, "surco Qmáx")
-- Christiansen contra la suma exacta
for _, N in ipairs({ 5, 20, 60 }) do for _, m in ipairs({ 1.852, 1.75 }) do for _, me in ipairs({ true, false }) do
  local ex, L = 0, me and N - 0.5 or N
  for i = 1, N do ex = ex + (i / N) ^ m * (i == N and me and 0.5 or 1) end
  T.cerca(H.christ(N, m, me), ex / L, 0.003, "Christiansen N=" .. N)
end end end
-- el lateral de goteo: la presion media de los emisores queda cerca de la nominal
v = corre("PA4", M.copia(M.por.PA4.ejemplos[1].c)); local J = 0.473 * 288 ^ 1.75 / 13.6 ^ 4.75 * 1.2
T.cerca(v.JL, J, 1e-4, "J de Blasius"); local ps = H.lateral(72, 4, 1, 1, v.hL, 0, function(q) return 0.473 * q ^ 1.75 / 13.6 ^ 4.75 * 1.2 end); s = 0; for i = 1, 72 do s = s + ps[i] / 72 end; T.cerca(s, 10, 0.01, "presión media")
-- perfil del suelo a mano
v = corre("PA1", { hu = 2, zr = 1, p = 0.5, et = 5, ea = 80 }, { s = { { h = 50, d = 1.2, c = 30, w = 15 }, { h = 80, d = 1.2, c = 20, w = 10 } } }); T.cerca(v.ADT, 75 + 50, 1e-9, "ADT de dos capas"); T.ok(v.Fa == 12, "Fa")

-- hidraulica basica
T.cerca(H.y2(0.4894, 5.2512), 3.3978, 2e-4, "conjugado de la referencia"); T.cerca(H.yc(3, 2, 0), (1.5 ^ 2 / g) ^ (1 / 3), 1e-9, "crítico rectangular")
local y = H.yn(3, 2, 1.5, 0.015, 0.001); T.cerca(H.manning(2, 1.5, y, 0.015, 0.001), 3, 1e-9, "Manning"); local ff, Re = H.fcole(2, 0.5, 0.00015); T.cerca(1 / math.sqrt(ff), -2 * math.log(0.0003 / 3.7 + 2.51 / Re / math.sqrt(ff)) / math.log(10), 1e-6, "Colebrook")
-- bocatoma: ejercicio publicado (rio de 15 m, 70 m3/s): Ho, y1, y2 y F1
v = corre("CA1", { b = 15, qm = 70, s = 0.01, n = 0.04, qc = 0.8, po = 3.6, hv = 0.4, p = 4.27, lc = 1.4, pi = 0.35, ka = 0.2, kp = 0.2, mc = 3, c = 70 / (13.25 - 0.4 * 2.0447) / 2.0447 ^ 1.5, rp = 0.9222, tp = 4, su = 6 })
T.cerca(v.Ho, 2.0447, 1e-4, "Ho"); T.cerca(v.y1, 0.4894, 2e-3, "y1"); T.cerca(v.y2, 3.3978, 1e-3, "y2"); T.cerca(v.F1, 5.2512, 3e-3, "F1")
T.cerca(v.y1 + v.v1 ^ 2 / 2 / g, 4.27 + v.Ho + 0.9222, 1e-4, "energía al pie")
-- estabilidad: empujes del mismo ejercicio
v = corre("CA2", { p = 4.27, hd = 2.0447, co = 1, e = 1.5, la = 5.2, gs = 10, fs = 30, cs = 0.6, kh = 0.1, mu = 0.75, qa = 300 })
T.cerca(v.Ew, 163.3017, 1e-4, "empuje del agua"); T.cerca(v.Es, 30.3882, 5e-4, "sedimentos"); T.cerca(v.Ed, 19.0519, 1e-4, "Westergaard"); T.cerca(v.Sh, 0.1 * (v.W1 + v.W2), 1e-4, "sismo")
T.cerca(v.FSd, 0.75 * v["ΣV"] / v["ΣH"], 1e-3, "deslizamiento"); T.cerca((v["σ1"] + v["σ2"]) / 2 * v.B, v["ΣV"], 1e-3, "presiones en equilibrio"); T.cerca((v["σ1"] - v["σ2"]) * v.B ^ 2 / 12, v["ΣV"] * v.ec, 2e-3, "momento de las presiones")
local X = 0.27 * 2.0447 + (2 * 2.0447 ^ 0.85 * 4.27) ^ (1 / 1.85); T.cerca(v.X, X, 1e-4, "largo del perfil"); local d = X - 0.27 * 2.0447; T.cerca(v.A1, 4.27 * d * (1 - 1 / 2.85) + 0.27 * 2.0447 * 4.27, 0.012, "área del perfil contra la integral (sin el redondeo de la cresta)")
-- caida vertical publicada: D = 0.01057, Ld = 1.8883 y L = 6.1098
local z = 1.8883 / 4.3 / 0.01057 ^ 0.27; T.cerca(1.8883 + 6.9 * (1.66 * 0.01057 ^ 0.27 - 0.54 * 0.01057 ^ 0.425) * z, 6.1098, 1e-3, "fórmulas de la caída")
v = corre("CO1", M.copia(M.por.CO1.ejemplos[1].c)); T.cerca(v.D, v.q ^ 2 / g / v.zt ^ 3, 1e-3, "número de caída"); T.cerca(v.L, v.Ld + 6.9 * (v.y2 - v.y1), 1e-3, "longitud de la caída")
-- rapida: contra una integracion fina con paso en el tirante
local c = M.copia(M.por.CO3.ejemplos[1].c); v = corre("CO3", c)
do local q, B, So = v.q, v.B, v.So; local function Sf(h) return (0.014 * q / h) ^ 2 / (B * h / (B + 2 * h)) ^ (4 / 3) end
  local function E(h) return h + (q / h) ^ 2 / 2 / g end
  local x, h, N = 0, v.yc, 20000; local dy = (v.yc - v.ye) / N; local ct = math.cos(math.atan(So))
  for _ = 1, N do local h2 = h - dy; x = x + (E(h2) - E(h)) / (So - (Sf(h) + Sf(h2)) / 2 / ct); h = h2 end
  T.cerca(x, 45, 0.05, "rápida: distancia al tirante final"); T.cerca(v.y1 + v.v1 ^ 2 / 2 / g, v.ye + v.ve ^ 2 / 2 / g + v.r, 1e-3, "rápida: energía al pie") end
-- sifon: goteo de perdidas y sumergencias
v = corre("CO5", M.copia(M.por.CO5.ejemplos[1].c)); T.cerca(v["Σh"], v.he + v.hr + v.hf + v.hc + v.hs, 1e-3, "suma de pérdidas"); T.cerca(v.hf, 10.674 * 0.7 ^ 1.852 * 99 / 130 ^ 1.852 / v.D ^ 4.871, 1e-3, "Hazen-Williams")
T.cerca(H.hazen(0.1, 0.3, 145), H.darcy(0.1, 0.3, 0.00005), 0.06, "Hazen (C de tubo liso) y Darcy cerca")
-- alcantarilla: con la carga disponible igual a la perdida, la capacidad es el caudal
c = M.copia(M.por.CO4.ejemplos[1].c); v = corre("CO4", c); c.dh = v["Σh"]; v = corre("CO4", c); T.cerca(v["Qmáx"], 1.1, 1e-3, "capacidad de la alcantarilla")
-- acueducto: energia entre A y D
v = corre("CO6", M.copia(M.por.CO6.ejemplos[1].c)); T.cerca(100 - v.D, v["Σh"], 0.02, "caída del fondo del acueducto"); T.cerca(v.q or 1, v.v * v.b * v.y, 1e-3, "continuidad en la canoa")
-- aliviadero lateral rectangular contra la solucion exacta de De Marchi
do local bb, p, E, C = 1.1, 0.47, 0.65559, 1.8; local lat = require("mod.distribucion").lateral
  local x, pt = lat(0.9, 0.6, bb, 0, p, C, E); local mu = C / (2 / 3 * math.sqrt(2 * g))
  local function phi(y) return (2 * E - 3 * p) / (E - p) * math.sqrt((E - y) / (y - p)) - 3 * math.asin(math.sqrt((E - y) / (E - p))) end
  T.cerca(x, 1.5 * bb / mu * math.abs(phi(pt[1][2]) - phi(pt[#pt][2])), 0.003, "De Marchi") end
-- toma: perdidas publicadas con v = 0.8566 m/s: hv = 0.0374, he = 0.0187
v = corre("DI2", { q0 = 3, cb = 1.2, cn = 0.015, cs = 0.0008, cz = 1, q = 1, lb = 0.8, lz = 1, ln = 0.015, ls = 0.001, v = 1.07, lg = 5 }); T.cerca(v.D, 1.2192, 1e-4, "tubo de 48 pulg"); T.cerca(v.v, 0.8566, 1e-3, "v en el tubo"); T.cerca(v.hv, 0.0374, 2e-3, "hv"); T.cerca(v["Δh"], 0.06012, 0.02, "Δh publicada")
-- partidor: critico y reparto
v = corre("DI3", M.copia(M.por.DI3.ejemplos[1].c)); T.cerca(v.b1 / v.b2, 0.55 / 0.35, 1e-3, "reparto"); T.cerca(v.p + v.H, v.ya + (0.9 / 1.4 / v.ya) ^ 2 / 2 / g, 1e-3, "energía sobre el umbral")
-- toma parcelaria: las tres incognitas dan lo mismo
for ti = 1, 3 do for de = 1, 2 do
  local base = { ti = ti, de = de, b = 0.5, a = ti ~= 3 and 0.12 or nil, h = 0.5, p = 0.3, y2 = ti == 3 and 0.45 or 0.3 }
  local q = M.copia(base); q.ha = 3; local Q = corre("DI4", q).Q
  local x = M.copia(base); x.ha, x.q, x.b = 1, Q, nil; T.cerca(corre("DI4", x).b, 0.5, 1e-3, "toma " .. ti .. de .. " ancho")
  x = M.copia(base); x.ha, x.q = 2, Q; if ti == 3 then x.h = nil; T.cerca(corre("DI4", x).h, 0.5, 1e-3, "toma carga") else x.a = nil; T.cerca(corre("DI4", x).a, 0.12, 1e-3, "toma " .. ti .. de .. " abertura") end
end end
-- desarenador
T.cerca(require("mod.captacion").arkh(0.2), 2.16, 1e-9, "Arkhangelski"); v = corre("CA3", M.copia(M.por.CA3.ejemplos[1].c)); T.cerca(v.B * 1.6 * v.v, 0.9, 1e-3, "continuidad en la cámara"); T.cerca(v.th / v.ts, v.K, 1e-3, "K")
-- identificadores sin repetir, y ejemplos solo con campos que existen
for _, id in ipairs(M.orden) do local m, vis = M.por[id], {}; for _, q in ipairs(m.campos) do T.ok(not vis[q.id], id .. ": campo repetido " .. q.id); vis[q.id] = true end
  for _, ej in ipairs(m.ejemplos) do for q in pairs(ej.c) do T.ok(vis[q], id .. ": el ejemplo usa un campo que no existe, " .. q) end end end
-- todos los ejemplos cumplen
for _, id in ipairs(M.orden) do for i = 1, #M.por[id].ejemplos do M.cargar_ejemplo(id, i); local R = M.calcular(id); local st = R:estado(); T.ok(st == "CUMPLE" or st == "RESUELTO", id .. " ejemplo " .. i .. ": " .. st .. " " .. tostring(R.mal)) end end
T.fin("test_calculo")
