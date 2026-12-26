-- Motor de redes contra EPANET 2.2 (tests/ref/epanet.lua), soluciones exactas y métodos paso a paso.
local T = require("util")
local M = require("core.modelo")
local R = require("core.red")
local D = require("core.diseno")
local F = require("core.fluido")
local X = require("core.metodo")
local P = require("core.perfil")
local ref = dofile("tests/ref/epanet.lua")
local function red(ley, nud, tr)
  local m, id = M.nuevo(), {}
  m.op.ley = ley
  for _, n in ipairs(nud) do id[n[1]] = M.nudo(m, 0, 0, n[2], n[3]); m.nudos[id[n[1]]].nom = n[1] end
  for _, t in ipairs(tr) do local k = M.tramo(m, id[t[2]], id[t[3]], t[4], t[5]); m.tramos[k].nom = t[1] end
  -- viscosidad de EPANET: 1.022e-6 m²/s
  m.agua = { nu = 1.022e-6, gam = 9.81, rho = 1000, pv = 2.3 }
  return m, id
end
local function comparar(nom, m, tolQ, tolH)
  local s, e = R.resolver(m)
  if not T.ok(s, nom .. ": " .. (e and e.msg or "")) then return end
  for k, t in ipairs(m.tramos) do local q = ref[nom].Q[t.nom]; T.ok(math.abs(s.t[k].Q - q) < tolQ, nom .. " Q " .. t.nom .. ": " .. s.t[k].Q .. " / " .. q) end
  for n, o in ipairs(m.nudos) do local h = ref[nom].H[o.nom]; T.ok(math.abs(s.H[n] - h) < tolH, nom .. " H " .. o.nom .. ": " .. s.H[n] .. " / " .. h) end
  return s
end
local function K(k) return { { nom = "K", K = k, s = 0.5, n = 1 } } end
local m = M.ejemplo(4); m.tramos[1].nom = "1"; comparar("mallas", m, 2e-5, 6e-3)
comparar("dos_tanques", red(2, { { "A", "T", { H = 120 } }, { "n", "N", { z = 90 } }, { "B", "T", { H = 100 } } },
  { { "1", "A", "n", "tubo", { L = 425, D = .25, e = .00015, ac = K(6.65) } }, { "2", "n", "B", "tubo", { L = 425, D = .25, e = .00015, ac = K(6.65) } } }), 5e-5, 5e-3)
local nb = { { "A", "T", { H = 10 } }, { "1", "N", { z = 11 } }, { "2", "N", { z = 11, q = .01 } }, { "B", "T", { H = 42 } } }
local tb = { { "1", "A", "1", "tubo", { L = 12, D = .25, e = .00015, ac = K(3.4) } }, { "B0", "1", "2", "bomba", { mod = 1, pt = { { .06, 45, 0 } } } }, { "2", "2", "B", "tubo", { L = 900, D = .25, e = .00015, ac = K(4.76) } } }
comparar("bomba", red(2, nb, tb), 5e-5, 2e-2)
nb[3][3].q = 0; tb[2][5] = { mod = 2, P = 30, eta = 1 }
comparar("potencia", red(2, nb, tb), 1e-4, 5e-2)
comparar("reductora", red(5, { { "A", "T", { H = 150 } }, { "1", "N", { z = 80 } }, { "2", "N", { z = 80 } }, { "3", "N", { z = 75, q = .02 } }, { "4", "N", { z = 70, q = .015 } } },
  { { "1", "A", "1", "tubo", { L = 800, D = .2 } }, { "V0", "1", "2", "valvula", { tv = 3, D = .2, K = 0, p = 30 * 9.81 } }, { "2", "2", "3", "tubo", { L = 600, D = .2 } }, { "3", "3", "4", "tubo", { L = 200, D = .15 } } }), 1e-6, 1e-2)
comparar("caudal", red(5, { { "A", "T", { H = 100 } }, { "B", "T", { H = 80 } }, { "1", "N", { z = 50, q = .01 } }, { "2", "N", { z = 50, q = .005 } } },
  { { "1", "A", "1", "tubo", { L = 500, D = .2, C = 120 } }, { "V0", "1", "2", "valvula", { tv = 4, D = .2, K = 0, Q = .02 } }, { "2", "2", "B", "tubo", { L = 500, D = .2, C = 120 } } }), 1e-6, 1e-2)
-- válvula de retención cerrada
m = red(5, { { "A", "T", { H = 100 } }, { "B", "T", { H = 90 } }, { "x", "N", {} }, { "1", "N", { z = 50, q = .01 } }, { "C", "T", { H = 60 } } },
  { { "1", "A", "1", "tubo", { L = 500, D = .2, C = 120 } }, { "2", "B", "x", "tubo", { L = 500, D = .2, C = 120 } }, { "V", "x", "1", "valvula", { tv = 2, K = 0, D = .2 } }, { "3", "1", "C", "tubo", { L = 900, D = .15, C = 120 } } })
local s = R.resolver(m)
T.ok(s.t[3].est == "cerrado" and s.t[2].Q == 0 or math.abs(s.t[2].Q) < 1e-7, "retención cerrada"); T.cerca(s.H[4], ref.retencion.H["1"], 1e-4, "retención H1"); T.cerca(s.t[1].Q, ref.retencion.Q["1"], 1e-3, "retención Q1")

-- fricción: valores del diagrama de Moody
T.cerca(F.f(1e5, 0.001, 1), 0.02217, 2e-3, "Colebrook Re 1e5, 0.001"); T.cerca(F.f(1e6, 0.0001, 1), 0.01344, 3e-3, "Colebrook 1e6"); T.cerca(F.f(1000, 0.01, 1), 0.064, 1e-9, "laminar")
for _, re in ipairs({ 5e3, 1e5, 1e7 }) do for _, rr in ipairs({ 0, 1e-4, 0.02 }) do
  local f = F.turb(re, rr, 1); local a = -2 * math.log(rr / 3.7 + 2.51 / (re * math.sqrt(f))) / math.log(10); T.cerca(1 / math.sqrt(f), a, 1e-9, "Colebrook cumple su ecuación")
  T.cerca(F.turb(re, rr, 2), f, 0.04, "Swamee-Jain"); T.cerca(F.turb(re, rr, 3), f, 0.04, "Haaland")
end end
local ag = F.agua(20); T.cerca(ag.rho, 998.2, 1e-4, "densidad 20 °C"); T.cerca(ag.nu, 1.004e-6, 6e-3, "viscosidad 20 °C"); T.cerca(ag.pv, 2.338, 5e-3, "presión de vapor"); T.cerca(F.patm(1170), 88.0, 5e-3, "atmósfera a 1170 m")
-- gasto en ruta: 1/3 de la pérdida con todo el caudal si no sale nada por el extremo
local t = { L = 500, D = .2, f = .02, qr = .03 }
T.cerca(F.hf(t, .03, 4, 1e-6), F.hf({ L = 500, D = .2, f = .02 }, .03, 4, 1e-6) / 3, 1e-6, "gasto en ruta, un tercio")

-- todos los ejemplos: continuidad, energía, y los tres métodos dan lo mismo
local pas = { 0, 0 }
for i = 1, #M.ej do
  m = M.ejemplo(i)
  local s, mm = D.resolver(m)
  if T.ok(s, "ejemplo " .. i .. ": " .. (not s and mm.msg or "")) then
    for n, o in ipairs(mm.nudos) do if s.ids[n] and o.t ~= "D" then T.ok(math.abs(s.Qn[n] - (o.q or 0)) < 1e-8, "ejemplo " .. i .. " continuidad en " .. o.nom) end end
    for k, t in ipairs(mm.tramos) do if t.t == "tubo" then T.ok(math.abs(s.t[k].hf + s.t[k].hm - s.t[k].h) < 1e-6, "ejemplo " .. i .. " energía en " .. t.nom) end end
    for j, c in ipairs(m.cond) do T.ok(math.abs(D.valor(mm, s, c) - (c.k:sub(1, 1) == "r" and 0 or c.v)) < 1e-6, "ejemplo " .. i .. " condición " .. j) end
    mm.agua = nil
    local S, Q = X.hardy(mm, s)
    if S then pas[1] = pas[1] + 1; for k in pairs(s.t) do if Q[k] then T.ok(math.abs(Q[k] - s.t[k].Q) < 1e-6, "ejemplo " .. i .. " Hardy Cross " .. k .. ": " .. Q[k] .. " / " .. s.t[k].Q) end end else print("  Hardy, ejemplo " .. i .. ": " .. Q.msg) end
    local S2, H = X.cornish(mm, s)
    if S2 then pas[2] = pas[2] + 1; for n in pairs(s.H) do if mm.nudos[n].t ~= "D" then T.ok(math.abs(H[n] - s.H[n]) < 1e-3, "ejemplo " .. i .. " Cornish " .. n .. ": " .. H[n] .. " / " .. s.H[n]) end end else print("  Cornish, ejemplo " .. i .. ": " .. H.msg) end
    local a, b = P.extremos(mm, s)
    local p = P.perfil(mm, s, P.camino(mm, a, b))
    T.ok(math.abs(p.pts[1].E - s.H[a]) < 1e-6 and math.abs(p.pts[#p.pts].E - s.H[b]) < 1e-5, "ejemplo " .. i .. " perfil cierra")
    local c = s.H[a]; for _, q in ipairs(p.cas) do c = c + q[2] end; T.ok(math.abs(c - s.H[b]) < 1e-5, "ejemplo " .. i .. " cascada cierra")
    T.ok(X.procedimiento(mm, s) and P.minimos(mm, s), "procedimiento")
  end
end
T.ok(pas[1] >= 7 and pas[2] >= 5, "métodos disponibles: " .. pas[1] .. ", " .. pas[2])
-- sifón: presión en la cumbre a mano
m = M.ejemplo(7); s, m = D.resolver(m)
local mn = P.minimos(m, s)[1]; T.ok(mn.z == 54 and mn.neg and not mn.cav, "mínimo en la cumbre"); m.nudos[1].z = 48
-- diseño con diámetros comerciales, comparado con todas las combinaciones
m = M.ejemplo(4); m.res = { { k = "p", id = 0, op = "min", v = 300 }, { k = "V", id = 0, op = "max", v = 2.5 } }
local com = { m.com[3], m.com[4], m.com[5], m.com[6], m.com[7] }
local r = D.comercial(m, { 1, 2, 4 }, com)
T.ok(r and select(2, D.restricciones(r.m, r.s)), "diseño cumple")
local mejor = 1 / 0
for a = 1, 5 do for b = 1, 5 do for c = 1, 5 do local q = M.copia(m); q.tramos[1].D, q.tramos[2].D, q.tramos[4].D = com[a][1], com[b][1], com[c][1]; local z, w = D.resolver(q); if z and select(2, D.restricciones(w, z)) then mejor = math.min(mejor, com[a][2] * 300 + com[b][2] * 400 + com[c][2] * 350) end end end end
T.ok(r.costo <= mejor * 1.1, "costo " .. r.costo .. ", el mínimo es " .. mejor)
-- barrido y errores explicados
local b = D.barrido(M.ejemplo(1), { o = "t", id = 1, c = "L" }, 400, 1600, 5, { k = "Q", id = 1 }); T.ok(#b.x == 5 and b.y[1] > b.y[5], "barrido")
m = M.ejemplo(1); m.inc = { { o = "n", id = 1, c = "z" } }; m.cond = { { k = "Q", id = 1, v = .1 } }; local _, e = D.resolver(m); T.ok(e and e.msg:find("no influye"), "incógnita sin efecto")
m = M.ejemplo(1); m.inc = { { o = "t", id = 1, c = "D" } }; _, e = D.resolver(m); T.ok(e and e.msg:find("1 incógnita y 0 condiciones"), "faltan condiciones")
m = M.ejemplo(2); m.tramos[1].cer = true; s = D.resolver(m); T.ok(s and math.abs(s.t[1].Q) < 1e-9 and math.abs(s.t[2].Q + s.t[3].Q) < 1e-6, "tubo cerrado")
for _, c in ipairs({ "D", "L", "ru" }) do local m0 = M.ejemplo(1); local s0 = D.resolver(m0); local v0 = D.leer(m0, { o = "t", id = 1, c = c }); D.poner(m0, { o = "t", id = 1, c = c }, v0 * 1.7); m0.inc = { { o = "t", id = 1, c = c } }; m0.cond = { { k = "Q", id = 1, v = s0.t[1].Q, s = 1 } }; local s1 = D.resolver(m0); T.ok(s1 and math.abs(s1.inc[1][2] / v0 - 1) < 1e-5, "recupera " .. c) end
-- edición
m = M.ejemplo(4); M.borrar(m, { [3] = true }, {}); T.ok(#m.nudos == 6 and #m.tramos == 5, "borrar un nudo quita sus tubos")
m = M.ejemplo(3); M.borrar(m, { [3] = true }, {}); T.ok(#m.inc == 1 and #m.cond == 1 and m.inc[1].id == 3, "borrar renumera incógnitas y condiciones")
m = M.ejemplo(1); local q0 = D.resolver(m).t[1].Q; M.partir(m, 1, 5, 4); T.ok(math.abs(D.resolver(m).t[1].Q - q0) < 1e-7 and #m.tramos == 2, "partir un tubo no cambia el caudal")
M.invertir(m.tramos[1]); T.ok(math.abs(D.resolver(m).t[1].Q + q0) < 1e-7, "invertir un tubo")
T.fin("test_red")
