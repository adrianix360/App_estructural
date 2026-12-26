-- Cálculo contra valores de libro, soluciones exactas y tests/ref/ref.lua (tools/ref_python.py).
local T = require("util")
local X = require("core.modulos")
local E = require("core.esf")
local P = require("core.portante")
local S = require("core.talud")
local ref = dofile("tests/ref/ref.lua")
local R = require("core.reg")
local function nada() end
local function corre(id, cambios)
  local m = X.m[id]
  local d = X.defecto(m)
  for k, v in pairs(cambios or {}) do d[k] = v end
  local r = R.nuevo()
  local ok, e = pcall(m.calc, d, r, nada)
  T.ok(ok, id .. ": " .. tostring(type(e) == "table" and e.msg or e))
  return r.v, r, d
end
local function filas(id, tab, F)
  for _, c in ipairs(X.m[id].datos) do if c[1] == tab then local t = {}; for i, f in ipairs(F) do t[i] = X.fila(c, f) end; return t end end
end
local pi, tan, rad = math.pi, math.tan, math.rad

-- ES1 -------------------------------------------------------------------
T.cerca(E.esquina(1, 1, 1, 1), 0.1752, 1e-3, "Boussinesq, esquina m = n = 1 (Das)")
T.cerca(E.esquina(3, 2, 0.5, 1), 0.2485, 2e-3, "esquina m = 6, n = 4 (rama de atan)")
T.cerca(E.uno({ t = 1, q = 100, x = 0, y = 0, b = 0, l = 0 }, 0, 0, 2, 1), 0.4775 * 25, 1e-3, "carga puntual (Das)")
T.cerca(E.uno({ t = 3, q = 100, x = 0, y = 0, b = 2, l = 0 }, 0, 0, 2, 1), 54.98, 1e-3, "franja en el centro, z = B")
T.cerca(E.uno({ t = 7, q = 100, x = 0, y = 0, b = 2, l = 0 }, 0, 0, 1, 1), 64.645, 1e-4, "círculo, z = R")
local rec, ani = { t = 6, q = 100, x = 0, y = 0, b = 2, l = 3 }, { t = 8, q = 100, x = 0, y = 0, b = 4, l = 2 }
local pol = { t = 9, q = 100, x = 0, y = 0, b = 0, l = 0, P = { 0, 0, 4, 0, 4, 2, 2, 2, 2, 4, 0, 4 } }
local ter = { t = 5, q = 80, x = 0, y = 0, b = 4, l = 3 }
T.cerca(E.uno(rec, 0.7, 2, 1.5, 1), ref.rect_b, 1e-4, "rectángulo Boussinesq"); T.cerca(E.uno(rec, 0.7, 2, 1.5, 2), ref.rect_w, 1e-4, "rectángulo Westergaard")
T.cerca(E.uno(ani, 1.5, 0, 2, 1), ref.anillo_b, 1e-3, "anillo Boussinesq"); T.cerca(E.uno(ani, 1.5, 0, 2, 2), ref.anillo_w, 1e-3, "anillo Westergaard")
T.cerca(E.uno(pol, 1, 5, 1.2, 1), ref.poli_b, 1e-4, "polígono Boussinesq"); T.cerca(E.uno(pol, 1, 1, 1.2, 2), ref.poli_w, 1e-4, "polígono Westergaard")
T.cerca(E.uno(ter, 3, 0, 2.5, 1), ref.terr_b, 1e-5, "terraplén Boussinesq"); T.cerca(E.uno(ter, 3, 0, 2.5, 2), ref.terr_w, 1e-5, "terraplén Westergaard")
for _, met in ipairs({ 1, 2 }) do
  local c = { t = 9, q = 100, x = 0, y = 0, b = 0, l = 0, P = { -1, -1.5, 1, -1.5, 1, 1.5, -1, 1.5 } }
  for _, z in ipairs({ 0.05, 0.5, 5 }) do T.cerca(E.uno(c, 0.4, 0.9, z, met), E.uno(rec, 0.4, 0.9, z, met), 1e-4, "polígono = rectángulo, z = " .. z) end
  T.cerca(E.uno(c, 1, 0.3, 0.2, met), E.uno(rec, 1, 0.3, 0.2, met), 1e-4, "polígono, punto en el borde")
end
T.cerca(E.uno(rec, 0, 0, 2, 3), 100 * 6 / (4 * 5), 1e-9, "2:1")

-- CO1 a CO5 ------------------------------------------------------------
do
  local v = corre("co1")
  T.cerca(v.Cc, 0.08 / math.log10(2), 1e-9, "Cc")
  T.cerca(v.Cr, (0.485 - 0.425) / math.log10(64), 1e-9, "Cr")
  T.ok(v.sp > 100 and v.sp < 250, "σ'p Casagrande razonable: " .. v.sp)
  local w = corre("co1", { met = 2 }); T.ok(w.sp > 100 and w.sp < 250, "σ'p Pacheco Silva razonable: " .. w.sp)
  -- curva bilineal con quiebre en 100: los dos métodos deben dar cerca de 100
  local F = {}
  for i, s in ipairs({ 12.5, 25, 50, 100, 200, 400, 800 }) do F[i] = { s, s <= 100 and 0.8 - 0.02 * math.log10(s / 12.5) or 0.8 - 0.02 * math.log10(8) - 0.4 * math.log10(s / 100), 0 } end
  w = corre("co1", { met = 2, e0 = 0.8, t = filas("co1", "t", F), s0 = 0 })
  T.cerca(w.sp, 100, 0.02, "Pacheco Silva, curva bilineal")
end
do -- curva teórica con cv conocido: H 20 mm doble, cv = 0.02 m²/día... se recupera por ambos métodos
  local C = X.m.co4.C
  local cv, H = 2e-3, 0.02
  local F = {}
  for i, t in ipairs({ 0.1, 0.25, 0.5, 1, 2, 4, 8, 15, 30, 60, 120, 240, 480, 1440 }) do
    F[i] = { t, 0.0002 + 0.001 * C.U(1, 1, true, cv * (t / 1440) / (H / 2) ^ 2) + 0.00002 * math.log10(1 + t / 20) }
  end
  local v = corre("co2", { H = H, t = filas("co2", "t", F) })
  T.cerca(v.cvc, cv, 0.12, "cv por Casagrande"); T.cerca(v.cvt, cv, 0.12, "cv por Taylor")
end
do
  -- una capa NC: Sc = Cc H/(1+e0) log((σ0+Δσ)/σ0), centro
  local v = corre("co3", { e = filas("co3", "e", { { 4, 18, 18, 0.9, 0.3, 0.05, 1, 0, 50 } }), nf = 100, car = 1, q = 50, ev = 1 })
  T.cerca(v.tot, 0.3 * 4 / 1.9 * math.log10(86 / 36), 1e-9, "CO3 NC")
  v = corre("co3", { e = filas("co3", "e", { { 4, 18, 19.81, 0.9, 0.3, 0.05, 1.5, 0.01, 50 } }), nf = 0, car = 1, q = 50, ev = 1, t1 = 2, t2 = 20 })
  local s = 20
  local sc = 4 / 1.9 * (0.05 * math.log10(1.5) + 0.3 * math.log10(70 / 30))
  T.cerca(v.tot, sc, 1e-9, "CO3 SC que pasa σ'p")
  T.cerca(v.sec, 0.01 / (1 + 0.9 - sc * 1.9 / 4) * 4, 1e-9, "CO3 secundaria")
end
do
  local C = X.m.co4.C
  T.cerca(C.U(1, 1, true, 0.197), 0.5, 2e-3, "Tv50"); T.cerca(C.U(1, 1, false, 0.848), 0.9, 1e-3, "Tv90")
  T.cerca(C.U(100, 40, false, 0.3), ref.cs_U, 2e-3, "U trapecial simple"); T.cerca(C.u(100, 40, false, 0.3, 0.6), ref.cs_u, 2e-3, "u trapecial simple")
  T.cerca(C.U(0, 100, true, 0.15), ref.cd_U, 2e-3, "U triangular doble"); T.cerca(C.u(0, 100, true, 0.15, 0.7), ref.cd_u, 2e-3, "u triangular doble")
  local v = corre("co4", { m = 2, U = 90, H = 6, cv = 0.01 }); T.cerca(v.t, 0.848 * 9 / 0.01, 2e-3, "CO4 t90")
  v = corre("co4", { m = 3, S = 0.2, Sx = 0.1, dr = 2 }); T.cerca(v.T, 0.197, 5e-3, "CO4 S = 50%")
end
do
  local a, b = X.m.co5.K.steinbrenner(2, 10); T.cerca(a, 0.641, 1e-3, "F1 (Das)"); T.cerca(b, 0.031, 2e-2, "F2 (Das)")
  -- capa homogénea profunda, zapata cuadrada: ΣIz·Δz = área del diagrama
  local v = corre("co5", { B = 2, L = 2, q = 120, Df = 1, g = 20, g2 = 20, t = 0, e = filas("co5", "e", { { 6, 10000 } }) })
  local Ip = 0.5 + 0.1 * math.sqrt(100 / 40)
  local ar = (0.1 + Ip) / 2 * 1 + Ip * 3 / 2
  T.cerca(v.S, 0.9 * 100 * ar / 10000, 1e-6, "Schmertmann a mano")
end

-- RC -------------------------------------------------------------------
do
  local v, _, d = corre("rc1", { sx = 50, sy = 150, t = 40, th = 30, u = 0, c = 0, f = 30 })
  T.cerca(v.R, math.sqrt(50 ^ 2 + 40 ^ 2), 1e-9, "radio"); T.cerca(v.sn, 100 + 50 * 0.5 + 40 * math.sin(pi / 3), 1e-9, "σn")
  local k = tan(rad(30))                                -- la recta a θ por el polo pasa por (σn, τn)
  T.cerca(v.tn - -40, k * (v.sn - 50), 1e-9, "polo")
  local w = corre("rc4", { t = 1, p = filas("rc4", "p", { { 100, 200, 0 }, { 200, 400, 0 }, { 300, 600, 0 } }) })
  T.cerca(w.E[1][2], 30, 1e-6, "CD φ' = 30"); T.ok(math.abs(w.E[1][1]) < 1e-6, "CD c' = 0")
  for m = 1, 3, 2 do -- c = 10, φ = 25: Δσ = σ3 (Kp - 1) + 2c√Kp
    local kp = tan(rad(57.5)) ^ 2
    local F = {}
    for i, s in ipairs({ 100, 200, 400 }) do F[i] = { s + 30, s * (kp - 1) + 20 * math.sqrt(kp), 30 } end
    w = corre("rc4", { t = 2, m = m, p = filas("rc4", "p", F) })
    T.cerca(w.E[2][2], 25, 1e-6, "CU φ' = 25, modo " .. m); T.cerca(w.E[2][1], 10, 1e-6, "CU c' = 10, modo " .. m)
  end
  w = corre("rc2", { ent = 2 }); T.cerca(w.e1[1] + tan(rad(w.e1[2])) * 116.6667, 69.3333, 1e-5, "corte directo pasa por el promedio")
  w = corre("rc3"); T.cerca(w.qu, 0.149 * (1 - 0.006 / 0.072) / (pi * 0.036 ^ 2 / 4), 1e-9, "qu")
end
do
  -- Cam-clay: arcilla NC no drenada: cu/p0 = M/2·(1/2)^((λ-κ)/λ)
  local v = corre("rc5", { t = 2, mf = 2, M = 1, l = 0.2, k = 0.04, pc = 200, p0 = 200 })
  T.cerca(v.qf / 2 / 200, 0.5 * 0.5 ^ 0.8, 1e-9, "cu/p'0 de Cam-clay")
  T.cerca(v.Q[#v.Q], v.qf, 0.01, "la trayectoria no drenada llega a la falla")
  for _, R0 in ipairs({ 1, 1.5, 4 }) do
    v = corre("rc5", { t = 1, mf = 2, M = 1, l = 0.2, k = 0.04, pc = 200, p0 = 200 / R0, e0 = 0.9 })
    T.cerca(v.pf, 3 * 200 / R0 / 2, 1e-9, "p'f drenado"); T.cerca(v.Q[#v.Q], v.qf, 0.01, "trayectoria drenada, R0 = " .. R0)
    T.cerca(v.E[#v.E] * 1.9, 0.9 - v.ef, 0.04, "εv de la trayectoria contra la CSL, R0 = " .. R0)
    v = corre("rc5", { t = 2, mf = 2, M = 1, l = 0.2, k = 0.04, pc = 200, p0 = 200 / R0 }); T.cerca(v.Q[#v.Q], v.qf, 0.01, "no drenada, R0 = " .. R0)
  end
end

-- EM -------------------------------------------------------------------
do
  local K = X.m.em1.K
  T.cerca(K.rankine(rad(30), 0, 0, true), 1 / 3, 1e-9, "Ka 30"); T.cerca(K.rankine(rad(30), 0, 0, false), 3, 1e-9, "Kp 30")
  T.cerca(K.rankine(rad(30), rad(10), 0, true), 0.3495, 1e-3, "Ka α = 10 (Das: 0.350)")
  T.cerca(K.rankine(rad(30), 0, 0.2, true), 1 / 3 - 0.4 / math.sqrt(3), 1e-9, "Rankine c-φ")
  T.cerca(K.coulomb(rad(30), rad(20), 0, 0, true), 0.2973, 1e-3, "Ka Coulomb (Das)")
  T.cerca(K.coulomb(rad(30), rad(20), 0, 0, false), 6.105, 1e-3, "Kp Coulomb (Das)")
  T.cerca(K.coulomb(rad(30), rad(20), rad(10), rad(8), true), ref.ka_cou, 1e-5, "Ka Coulomb contra cuñas")
  T.cerca((1 - 0.1) * K.coulomb(rad(35), rad(17.5), rad(5), rad(5), true, math.atan(0.2 / 0.9)), ref.kae, 1e-5, "Kae contra cuñas")
  local e = filas("em1", "e", { { 5, 18, 20, 0, 30 } })
  local v = corre("em1", { e = e, nf = 9, q = {} }); T.cerca(v.P, 75, 1e-9, "Pa = ½KaγH²"); T.cerca(v.yb, 5 / 3, 1e-9, "a H/3")
  v = corre("em1", { e = filas("em1", "e", { { 5, 18, 20, 10, 0 } }), nf = 9, q = {} })
  T.cerca(v.P, (90 - 20) ^ 2 / 36, 1e-6, "arcilla con grieta: γ(H - zt)²/2")
  v = corre("em1", { e = e, nf = 0, q = {} }); T.cerca(v.P, (20 - 9.81) * 12.5 / 3 + 9.81 * 12.5, 1e-9, "sumergido")
  v = corre("em1", { m = 3, e = e, nf = 9, q = {}, de = 20, th = 10, al = 8 }); T.cerca(v.cu.P, v.P, 2e-3, "cuñas de prueba = Coulomb")
  -- Das: carga lineal m > 0.4: P = 0.64q/(m² + 1)
  v = corre("em1", { m = 1, e = filas("em1", "e", { { 5, 1e-9, 1e-9, 0, 30 } }), nf = 9, q = filas("em1", "q", { { 3, 60, 3, 0 } }) }); T.cerca(v.P, 0.6366 * 60 / 1.36, 1e-2, "carga lineal")
end
do -- Das, Principles of Foundation Engineering, muro en voladizo
  local v = corre("em2", { H = 6, t1 = 0.5, t2 = 0.7, cara = 1, pu = 0.7, ta = 2.6, D = 0.7, Df = 1.5, gc = 23.58, g1 = 18, f1 = 30, al = 10, q = 0, g2 = 19, f2 = 20, c2 = 40, k1 = 2 / 3, k2 = 2 / 3 })
  T.cerca(v.FV, 2.98, 0.01, "FS volteo (Das 2.98)"); T.cerca(v.FD, 2.73, 0.03, "FS deslizamiento (Das 2.7)")
  T.cerca(v.qp, 189.2, 0.02, "q punta (Das 189.2)"); T.cerca(v.qt, 45.9, 0.06, "q talón (Das 45.9)")
end

-- TA -------------------------------------------------------------------
do
  local v = corre("ta1", { a = 1, b = 20, c = 0, f = 30 }); T.cerca(v.F, tan(rad(30)) / tan(rad(20)), 1e-9, "talud infinito seco")
  v = corre("ta1", { a = 2, dw = 0, b = 15, c = 0, f = 30, gs = 20 }); T.cerca(v.F, 10.19 / 20 * tan(rad(30)) / tan(rad(15)), 1e-9, "flujo paralelo")
  v = corre("ta2", { b = 60, c = 25, f = 18 }); local H = v.Hc
  local w = corre("ta2", { b = 60, c = 25, f = 18, H = H }); T.cerca(w.F, 1, 1e-4, "FS = 1 en Hcr"); T.cerca(w.t, 39, 1e-3, "θcr = (β + φ)/2")
end
do
  local TA = X.m.ta3
  local d = X.defecto(TA); d.kh = 0.1
  local m = TA.geometria((function() d.geo = 2; d.p = filas("ta3", "p", { { -25, 0 }, { 0, 0 }, { 20, 10 }, { 45, 10 } }); d.e = filas("ta3", "e", { { 1, 4, 18, 19.5, 5, 28 }, { -10, -10, 18.5, 20, 15, 22 } }); d.w = filas("ta3", "w", { { -25, 0 }, { 0, 0 }, { 12, 4 }, { 45, 7 } }); return d end)())
  local L, sg = S.dovelas(m, 5, 18, 19, 60)
  T.cerca(S.fs(m, L, sg, 5, 18, 19, 1), ref.dov_bis, 3e-3, "Bishop contra Python"); T.cerca(S.fs(m, L, sg, 5, 18, 19, 2), ref.dov_fel, 3e-3, "Fellenius contra Python")
  local f, f0 = S.fs(m, L, sg, 5, 18, 19, 3); T.cerca(f / f0, ref.dov_jan, 3e-3, "Janbu contra Python")
  -- el mismo talud en espejo da lo mismo
  d.p = filas("ta3", "p", { { -45, 10 }, { -20, 10 }, { 0, 0 }, { 25, 0 } }); d.e = filas("ta3", "e", { { 4, 1, 18, 19.5, 5, 28 }, { -10, -10, 18.5, 20, 15, 22 } }); d.w = filas("ta3", "w", { { -45, 7 }, { -12, 4 }, { 0, 0 }, { 25, 0 } })
  m = TA.geometria(d); L, sg = S.dovelas(m, -5, 18, 19, 60); T.cerca(S.fs(m, L, sg, -5, 18, 19, 1), ref.dov_bis, 3e-3, "Bishop en espejo")
  -- ACADS 1(a): H 10, 2:1, c 3, φ 19.6, γ 20: Bishop mínimo 0.987 (respuesta de referencia 1.00)
  local v = corre("ta3", { H = 10, b = math.deg(math.atan(0.5)), e = filas("ta3", "e", { { 0, 0, 20, 20, 3, 19.6 } }), ag = 1, hm = 0.5, ng = 9 })
  T.cerca(v.F, 0.987, 5e-3, "ACADS 1(a)")
end
do
  local m = X.m.ta4.K.m
  T.cerca(m(90, 0, 1), 0.261, 5e-3, "Taylor β = 90, φ = 0: 0.261"); T.cerca(m(60, 0, 1), 0.191, 5e-3, "Taylor β = 60, φ = 0: 0.191")
  T.cerca(m(45, 15, 1), 0.083, 0.02, "Taylor β = 45, φ = 15: 0.083"); T.cerca(m(30, 10, 1), 0.075, 0.02, "Taylor β = 30, φ = 10: 0.075"); T.cerca(m(75, 20, 1), 0.134, 0.02, "Taylor β = 75, φ = 20: 0.134")
  T.cerca(m(30, 0, 4), 0.181, 0.02, "Taylor φ = 0, D grande: 0.181"); T.cerca(m(53, 0, 4), 0.181, 0.03, "Taylor β = 53")
  local v = corre("ta4", { bus = 2, FS = 1.5 }); local w = corre("ta4", { bus = 1, H = v.H }); T.cerca(w.F, 1.5, 2e-3, "altura y FS se corresponden")
  local z = corre("ta4", { bus = 3, H = v.H, FS = 1.5 }); T.cerca(z.b, 35, 2e-3, "talud y FS se corresponden")
  v = corre("ta4", { met = 2, H = 10, b = math.deg(math.atan(0.5)), g = 20, c = 3, f = 19.6, ru = 0, D = 1 }); T.cerca(v.F, 0.987, 0.01, "Bishop-Morgenstern contra ACADS 1(a)")
end

-- CP y PI --------------------------------------------------------------
do
  local a, b, c = P.N(25, 5); T.cerca(a, 20.72, 1e-3, "Nc 25"); T.cerca(b, 10.66, 1e-3, "Nq 25"); T.cerca(c, 10.88, 1e-3, "Nγ Vesic 25")
  a, b, c = P.N(25, 1); T.cerca(a, 25.13, 1e-3, "Nc Terzaghi 25"); T.cerca(b, 12.72, 1e-3, "Nq Terzaghi 25"); T.cerca(c, 8.34, 1e-3, "Nγ Terzaghi 25")
  _, _, c = P.N(30, 3); T.cerca(c, 15.67, 2e-3, "Nγ Meyerhof 30"); _, _, c = P.N(30, 4); T.cerca(c, 15.07, 2e-3, "Nγ Hansen 30")
  -- Das: cuadrada 1.5 m, φ 20, c 15.2, γ 17.8, Df 1, Terzaghi: qu = 521 aprox.
  local v = corre("cp1", { met = 1, fo = 2, B = 1.5, Df = 1, c = 15.2, f = 20, g = 17.8 }); T.cerca(v.qu, 1.3 * 15.2 * 17.69 + 17.8 * 7.44 + 0.4 * 17.8 * 1.5 * 3.64, 1e-3, "Terzaghi cuadrada (Das)")
  v = corre("cp1", { met = 6, fo = 2, B = 2, Df = 2, c = 50, f = 0, g = 18 }); T.cerca(v.qu, 50 * 5 * 1.2 * 1.2 + 36, 1e-9, "Skempton")
  v = corre("cp1", { met = 4, fo = 4, B = 2, Df = 0, c = 50, f = 0, i = 5 }); T.ok(v.qu < 257 and v.qu > 200, "Hansen φ = 0 inclinada: " .. v.qu)
  v = corre("pi1", { fa = 1, zc = 2, L = 10, nf = 100, D = 0.4, e = filas("pi1", "e", { { 1, 12, 18, 19, 60, 25, 0 } }) }); T.cerca(v.Qu, 0.62 * 60 * pi * 0.4 * 10 + 540 * pi * 0.04, 1e-9, "pilote en arcilla, α")
  v = corre("pi1", { pa = 1, L = 10, nf = 100, D = 0.4, se = 2, K = 1, dr = 0.6, e = filas("pi1", "e", { { 2, 12, 17, 19, 0, 30, 0 } }) })
  local f = 0.5 * tan(rad(18))
  T.cerca(v.Qs, f * 1.6 * (102 * 6 / 2 + 102 * 4), 1e-9, "pilote en arena con 15D"); T.cerca(v.Qp, math.min(170 * 56.7, 50 * 56.7 * tan(rad(30))) * 0.16, 1e-9, "punta Meyerhof con límite")
  v = corre("pi2", { m = 4, n = 3, s = 1.2, D = 0.4, ef = 1 }); T.cerca(v.eta, 1 - math.deg(math.atan(1 / 3)) * (8 + 9) / (90 * 12), 1e-9, "Converse-Labarre")
  v = corre("pi2", { m = 2, n = 2, ef = 2 }); T.cerca(v.eta, 13 / 16, 1e-9, "Feld 2x2 = 13/16"); v = corre("pi2", { m = 3, n = 3, ef = 2 }); T.cerca(v.eta, 0.7222, 1e-4, "Feld 3x3 = 72%")
end
for id in pairs(X.m) do local _, r = corre(id); T.ok(r.cab and #r.mem > 3 and #r.res > 2, id .. ": titular, memoria y resultados") end
T.fin("test_calculo")
