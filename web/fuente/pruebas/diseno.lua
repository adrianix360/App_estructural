-- Pruebas de web/fuente/modal3d-diseno.lua. Desde la raíz del repo: lua5.1 web/fuente/pruebas/diseno.lua
package.path = "modal3d/src/?.lua;modal3d/tests/?.lua;" .. package.path
local T, C = require("util"), require("casos")
local A, MO, S, M, N = require("core.analisis"), require("core.modal"), require("core.sismo"), require("core.modelo"), require("core.norma")
local orig = { espectral = S.espectral, esf = S.esf, desp = S.desp, estado = S.estado }
local Dis = dofile("web/fuente/modal3d-diseno.lua")
local abs, max, sqrt = math.abs, math.max, math.sqrt
local sa = function() return 0.2 end

local function armar(m, nm)
  local an = assert(A.resolver(m)); local mod = assert(MO.modos(an, nm or 9))
  return an, mod
end
local function cfg(ecc) return { xi = 0.05, comb = "CQC", ecc = ecc } end
local function sismo(an, mod, ecc)
  local r = S.espectral(an, mod, sa, cfg(ecc))
  for d = 1, 2 do r[d].f, r[d].W = 1, mod.tot[d] * A.G end
  return r
end
-- CQC propia de la prueba (xi = 0.05), por otra vía
local function cqc(mod, v)
  local s, xi = 0, 0.05
  for i = 1, mod.n do for j = 1, mod.n do
    local b = mod.w[i] / mod.w[j]
    local rho = i == j and 1 or 8 * xi ^ 2 * (1 + b) * b ^ 1.5 / ((1 - b * b) ^ 2 + 4 * xi ^ 2 * b * (1 + b) ^ 2)
    s = s + rho * v[i] * v[j]
  end end
  return sqrt(max(s, 0))
end
local function iguales(a, b) for k, v in pairs(a) do if type(v) == "table" then if not iguales(v, b[k]) then return false end elseif v ~= b[k] then return false end end return true end

-- (a) ecc = 0 idéntico a la app (bit a bit)
do
  local an, mod = armar(C.edificio_l())
  local a, b = orig.espectral(an, mod, sa, cfg()), S.espectral(an, mod, sa, cfg(0))
  local ok = a[1].tor == nil and b[1].tor == nil
  for d = 1, 2 do
    ok = ok and a[d].V == b[d].V and iguales(a[d].pisos, b[d].pisos)
    for e = 1, #an.barras do ok = ok and iguales({ orig.esf(a, d, e, 1) }, { S.esf(b, d, e, 1) }) end
    for n = 1, #an.m.nudos do ok = ok and iguales(orig.desp(a, d, n), S.desp(b, d, n)) end
    ok = ok and iguales(orig.estado(a, d).u, S.estado(b, d).u)
  end
  T.ok(ok, "(a) ecc = 0 idéntico")
end

-- (b) el torsor: en la base ΣFx = ΣFy = 0 y ΣMz = momentos aplicados (calculados aparte)
do
  local m = C.edificio()
  local an, mod = armar(m)
  local r = sismo(an, mod, 0.05)
  for d = 1, 2 do
    local total = 0
    for q = 1, #an.dia do
      local f = {}
      for k = 1, mod.n do      -- fuerza modal del piso: M Γ φ Sa g
        f[k] = an.dia[q].M * mod.G[k][d] * mod.phi[k][an.gd[q][d]] * 0.2 * 9.81
      end
      total = total + 0.05 * (d == 1 and 10 or 12) * cqc(mod, f)   -- planta de 12 x 10 m
    end
    local sx, sy, mz = 0, 0, 0
    for n, f in pairs(A.reacciones(an, r[d].tor)) do
      local o = m.nudos[n]
      sx, sy, mz = sx + f[1], sy + f[2], mz + f[6] + o[1] * f[2] - o[2] * f[1]
    end
    T.ok(total > 1, "(b) hay torsor " .. total)
    T.ok(abs(sx) < 1e-7 * total and abs(sy) < 1e-7 * total, "(b) ΣF = 0: " .. sx .. ", " .. sy)
    T.cerca(abs(mz), total, 1e-8, "(b) Mz de reacciones = Σ momentos, dirección " .. d)
    -- derivas y desplazamientos por piso: CQC + |torsor| del mismo nudo, y luego el máximo
    local p = r.niv[1]
    local u = 0
    for _, n in ipairs(p.nudos) do
      local v = {}
      for k = 1, mod.n do v[k] = A.desp(an, { u = mod.phi[k] }, n)[d] * r[d].q[k] end
      u = max(u, cqc(mod, v) + abs(A.desp(an, r[d].tor, n)[d]))
    end
    T.cerca(r[d].pisos[1].u, u, 1e-10, "(b) desplazamiento del piso 1")
    T.cerca(r[d].pisos[1].der, u / p.h, 1e-10, "(b) deriva del piso 1 (pares con la base fija)")
    T.ok(r[d].pisos[3].u > orig.espectral(an, mod, sa, cfg())[d].pisos[3].u, "(b) la excentricidad aumenta u")
  end
end

-- (c) un solo modo: Σ reacciones de base = cortante basal
do
  local m = C.portico()
  local an, mod = armar(m, 1)
  local r = sismo(an, mod)
  local R, s = Dis.reac_sismo(r, 1), 0
  for _, f in pairs(R) do s = s + f[1] end
  T.cerca(s, r[1].V, 1e-7, "(c) Σ Rx = V")
end

-- (d) CS, máximo, mínimo y envolvente contra un cálculo a mano
local function a_mano(m, an, mod, r, e, x, q, p)
  local ex = {}
  for d = 1, 2 do
    local v = {}
    for k = 1, mod.n do v[k] = select(q, A.esf(A.barra(an, { u = mod.phi[k], f = {} }, e), x)) * r[d].q[k] end
    ex[d] = cqc(mod, v) * r[d].f
    if r[d].tor then ex[d] = ex[d] + abs(select(q, A.esf(A.barra(an, r[d].tor, e), x))) * r[d].f end
  end
  local cs = m.tipo == "XZ" and ex[1] or max(ex[1] + p * ex[2], p * ex[1] + ex[2])
  local cp = select(q, A.esf(A.barra(an, A.estado(an, 1), e), x))
  local ct = select(q, A.esf(A.barra(an, A.estado(an, 2), e), x))
  return cs, { 1.4 * cp, 1.2 * cp + 1.6 * ct, 1.05 * cp + 0.5 * ct + cs, 0.95 * cp + cs }, { 1.4 * cp, 1.2 * cp + 1.6 * ct, 1.05 * cp + 0.5 * ct - cs, 0.95 * cp - cs }
end
local function comprobar(nom, m, ecc, p, f)
  m.sis = N.nueva(); m.sis.p = p
  local an, mod = armar(m)
  local r = sismo(an, mod, ecc)
  if f then r[1].f, r[2].f = f, f end
  local cb = Dis.combos(m)
  T.ok(#cb == 4 and cb[3].nom == "1.05CP + 0.5CT ± CS" and cb[1].nom == "1.4CP", nom .. " nombres: " .. tostring(cb[3].nom))
  local x = { 0, an.barras[1].Lf / 2, an.barras[1].Lf }
  local hi4, lo4 = Dis.barra(an, r, m, 5, 1, x)
  for s = 1, 3 do
    for q = 1, 6 do
      local _, a, b = a_mano(m, an, mod, r, 1, x[s], q, p or 0.3)
      for k = 1, 4 do
        local hi, lo = Dis.barra(an, r, m, k, 1, x)
        T.ok(abs(hi[s][q] - a[k]) < 1e-6 * (1 + abs(a[k])) and abs(lo[s][q] - b[k]) < 1e-6 * (1 + abs(b[k])), nom .. " comb " .. k .. " q " .. q .. ": " .. hi[s][q] .. " / " .. a[k])
      end
      local a1, b1 = max(a[1], a[2], a[3], a[4]), math.min(b[1], b[2], b[3], b[4])
      T.ok(abs(hi4[s][q] - a1) < 1e-6 * (1 + abs(a1)) and abs(lo4[s][q] - b1) < 1e-6 * (1 + abs(b1)), nom .. " envolvente q " .. q)
    end
  end
  return an, mod, r
end
do
  local an, mod, r = comprobar("(d)", C.edificio(), 0.05, nil)
  -- reacciones de la combinación 6-3, a mano
  local m = an.m
  local R = Dis.reacciones(an, r, m, 3)
  local g1, g2 = A.reacciones(an, A.estado(an, 1)), A.reacciones(an, A.estado(an, 2))
  local ex = {}
  for d = 1, 2 do
    local v = {}
    for k = 1, mod.n do v[k] = A.reacciones(an, { u = mod.phi[k], f = {} })[1][3] * r[d].q[k] end
    ex[d] = cqc(mod, v) + abs(A.reacciones(an, r[d].tor)[1][3])
  end
  local cs = max(ex[1] + 0.3 * ex[2], 0.3 * ex[1] + ex[2])
  T.cerca(R[1].max[3], 1.05 * g1[1][3] + 0.5 * g2[1][3] + cs, 1e-9, "(d) Rz máx")
  T.cerca(R[1].min[3], 1.05 * g1[1][3] + 0.5 * g2[1][3] - cs, 1e-9, "(d) Rz mín")
  -- desplazamiento: máx - mín = 2 CS
  local hi, lo = Dis.desp(an, r, m, 4, 20)
  local a, b = S.desp(r, 1, 20)[1], S.desp(r, 2, 20)[1]
  T.cerca((hi[1] - lo[1]) / 2, max(a + 0.3 * b, 0.3 * a + b), 1e-9, "(d) CS de ux")
  -- f1 = 1
  m.sis.f1 = 1
  T.ok(Dis.combos(m)[3].nom == "1.05CP + 1CT ± CS", "(d) f1 = 1: " .. Dis.combos(m)[3].nom)
end

-- (e) p = 0: CS = max(EX, EY)
do
  T.cerca(Dis.cs({ tipo = "3D", sis = { p = 0 } }, 3, 7), 7, 1e-12, "(e) cs")
  comprobar("(e)", C.edificio(), 0, 0)
end

-- (f) pórtico plano XZ: CS = EX
do
  local m = C.portico()
  T.ok(m.tipo == "XZ", "(f) es XZ")
  comprobar("(f)", m, 0, nil)
  T.ok(Dis.cs(m, 5, 100) == 5, "(f) CS = EX")
end

-- (h) sin pantalla: tipos por defecto, XY y combinaciones que sobran
do
  local m = M.muro and C.muro()
  m.sis = N.nueva()
  T.ok(Dis.tipo(m, 1) == 1 and Dis.tipo(m, 2) == 4, "(h) EMP es empuje")
  local c = Dis.combos(m)
  T.ok(c[3].nom == "1.05CP ± CS + CE", "(h) nombre con empuje: " .. c[3].nom)
  local p = C.parrilla(); p.sis = N.nueva()
  for _, q in ipairs(Dis.combos(p)) do T.ok(not q.sis, "(h) parrilla sin sismo") end
end

-- (g) y (h) con la app completa: factor de cortante mínimo, borrar y agregar casos
dofile("web/fuente/comun.lua")
function MEDIR(s, t) return #s * t * 0.5 end
APP = { id = "modal3d", nom = "Modal 3D" }
-- el dibujo tal como va en la web (con los ajustes de construir.py, que hay que correr antes)
dofile("web/fuente/diagramas.lua")
do
  local f = assert(io.open("web/modal3d/motor.json"))
  local js = f:read("*a"):match('^{"lua": "(.*)"}$'):gsub("\\(.)", { n = "\n", t = "\t", r = "\r", ['"'] = '"', ["\\"] = "\\" })
  f:close()
  local cuerpo = assert(js:match('package%.preload%["ui%.lienzo"%] = (function%(%.%.%.%).-)\nend\npackage%.preload'), "no está ui.lienzo")
  package.preload["ui.lienzo"] = assert(loadstring("return " .. cuerpo .. "\nend"))()
end
local E, Z, H, Pn, D = require("ui.estado"), require("ui.lienzo"), require("ui.herramientas"), require("ui.paneles"), require("ui.dialogo")
local W = require("ui.visor")
Dis.enganchar()
local function sigue() while E.tarea do E.seguir() end assert(not E.error, E.error and E.error.msg) end
do
  E.abrir(C.edificio()); E.m.sis.ecc = 0.05
  local r = assert(E.f_sismo())
  local e1 = { S.esf(r, 1, 1, 0) }
  E.cambio(); E.m.sis.vmin = 3 * r[1].V / r[1].W
  local r2 = assert(E.f_sismo())
  T.cerca(r2[1].f, 3, 1e-9, "(g) f = 3")
  local e2 = { S.esf(r2, 1, 1, 0) }
  local v = {}
  for k = 1, r2.mod.n do v[k] = select(6, A.esf(A.barra(E.an, { u = r2.mod.phi[k], f = {} }, 1), 0)) * r2[1].q[k] end
  local tor = abs(select(6, A.esf(A.barra(E.an, r2[1].tor, 1), 0)))
  T.cerca(e2[6], r2[1].f * (cqc(r2.mod, v) + tor), 1e-9, "(g) f multiplica CQC y torsor")
  T.cerca(e2[6], 3 * e1[6], 1e-9, "(g) M3 = 3 veces")
  T.cerca(r2[1].pisos[1].u, 3 * r[1].pisos[1].u, 1e-9, "(g) piso escalado")
end
do
  E.abrir(C.edificio())
  local m = E.m
  m.casos[3], m.casos[4] = { nom = "Viento", pp = 0 }, { nom = "EMP", pp = 0 }
  for _, q in ipairs(m.combos) do q.f[3], q.f[4] = 0, 0 end
  m.masa[3], m.masa[4], m.pd.f[3], m.pd.f[4] = 0, 0, 0, 0
  m.sis.tipos = { 1, 2, 3, 4 }
  Pn.borrar_de(E.m.casos, 1)
  T.ok(table.concat(E.m.sis.tipos, ",") == "2,3,4" and #E.m.casos == 3, "(h) borrar el primero: " .. table.concat(E.m.sis.tipos, ","))
  E.deshacer()
  T.ok(table.concat(E.m.sis.tipos, ",") == "1,2,3,4" and #E.m.casos == 4, "(h) deshacer")
  -- sin tipos guardados: borrar el caso 1 no convierte CT en CP
  E.abrir(C.edificio())
  Pn.borrar_de(E.m.casos, 1)
  T.ok(Dis.tipo(E.m, 1) == 2, "(h) CT sigue siendo CT")
  -- agregar un caso: queda sin usar y los demás no cambian
  E.abrir(C.edificio()); E.m.sis.tipos = { 1, 3 }
  Pn.casos(); local d = D.activo(); d.sel = #d.items; D.enter(); D.enter()
  T.ok(#E.m.casos == 3 and Dis.tipo(E.m, 2) == 3 and Dis.tipo(E.m, 3) == 5, "(h) agregar: " .. #E.m.casos)
end

-- la pantalla: cada resultado y sus tablas se arman sin errores
do
  E.abrir(C.edificio_l()); E.m.sis.ecc = 0.05
  H.size(818, 600)
  local function ver(q) E.lanzar("Análisis", E.f_sismo, function() H.ver_res(q) end); sigue() end
  local function pantalla() local gc = PIZARRA.nueva(); return Z.pintar(gc, H), gc end
  local function tablas()
    Pn.tablas(H)
    local w = W.activo()
    for _, p in ipairs(w.pest) do local b = p.bloques(); T.ok(#b > 0, "tabla " .. p.nom) end
    W.cerrar()
  end
  for _, q in ipairs({ { "sismo", "d", 1 }, { "dis", "k", 3 }, { "dis", "k", 5 } }) do
    for _, que in ipairs({ "M3", "N", "reac" }) do
      ver({ que = que, fuente = q[1], [q[2]] = q[3] })
      local txt = pantalla()
      T.ok(type(txt) == "string" and Z.r.que == que and (q[1] ~= "dis" or H.titulo():match("CS") or H.titulo():match("Envolvente")), q[1] .. " " .. que .. ": " .. tostring(txt))
    end
    tablas()
    Pn.barra(H, 3, 0.5)
    for _, p in ipairs(W.activo().pest) do T.ok(p.bloques and p.bloques() or p.graf(), "barra " .. p.nom) end
    W.cerrar()
  end
  local d = Z.diagrama({ que = "M3", fuente = "dis", k = 5 })
  T.ok(d.b[1].v2 and #d.b[1].v == #d.b[1].x and d.max >= 0 and d.min <= 0 and d.abs == max(d.max, -d.min), "contrato del diagrama")
  T.ok(Z.diagrama({ que = "M3", fuente = "dis", k = 3, f = 1 }) ~= d, "la clave distingue k")
  -- la envolvente la dibuja la app: relleno, rayado o solo líneas, valores y escala fija
  ver({ que = "M3", fuente = "dis", k = 5 })
  local function cuenta()
    local txt, gc = pantalla()
    local n = { p = 0, l = 0, s = 0 }
    for _, q in ipairs(gc.L) do
      if q[1] == "f" then n.p = n.p + 1 elseif q[1] == "l" then n.l = n.l + 1 elseif q[1] == "t" then n.s = n.s + 1 end
    end
    return n, txt
  end
  local a, txt = cuenta()
  WEBD.forma, WEBD.val = "lineas", false
  local b = cuenta()
  WEBD.forma = "rayado"
  local c = cuenta()
  WEBD.forma, WEBD.val = "relleno", true
  T.ok(txt:match("^máx .* mín .* kN") , "resumen: " .. txt)
  T.ok(a.p > b.p and c.l > b.l and a.s > b.s, "relleno, rayado y valores: " .. a.p .. "/" .. b.p .. " " .. c.l .. "/" .. b.l .. " " .. a.s .. "/" .. b.s)
  H.resultado("def"); sigue()
  T.ok(Z.r.fuente == "sismo" and Z.r.d == 1 and Z.r.que == "def", "deformada desde dis pasa a Sismo X")
end

-- exportación: los números son los de Dis, convertidos a la unidad
do
  API = API or {}
  package.loaded["web.modal3d-diseno"] = Dis
  dofile("web/fuente/puente-exportar.lua")
  local U = require("ui.unidades")
  local function hojas() local t, x = {}, API.exportar(4); for _, q in ipairs(x.hojas) do t[q.nom] = q end return t, x end
  local function de(h, ...)                          -- filas que empiezan con esos valores
    local r, k = {}, { ... }
    for _, f in ipairs(h.filas) do
      local ok = true
      for i = 1, #k do ok = ok and f[i] == k[i] end
      if ok then r[#r + 1] = f end
    end
    return r
  end
  E.abrir(C.edificio_l()); E.m.sis.ecc = 0.05; E.m.sis.tipos = nil
  local T_ = hojas()
  local an, sis, m = E.an, E.sis, E.m
  local nc = #Dis.combos(m)
  local nom, k = Dis.nombre(m, nc + 1), nc + 1
  local F, Mo = U.factor("fuerza"), U.factor("momento")
  local R = Dis.reacciones(an, sis, m, k)
  local n = next(R)
  local f = de(T_["Reacciones de diseño"], nom, n)
  T.ok(#f == 2 and f[1][3] == "máx" and f[2][3] == "mín", "filas máx y mín")
  for d = 1, 6 do
    local u = d < 4 and F or Mo
    T.cerca(f[1][3 + d], R[n].max[d] * u, 1e-12, "exportar reacción máx " .. d)
    T.cerca(f[2][3 + d], R[n].min[d] * u, 1e-12, "exportar reacción mín " .. d)
  end
  local xs = Dis.estaciones(an, 1, 4)
  local hi, lo = Dis.barra(an, sis, m, k, 1, xs)
  f = de(T_["Esfuerzos de diseño"], nom, 1)
  T.ok(#f == 2 * #xs, "estaciones exportadas " .. #f)
  for s = 1, #xs do
    for q = 1, 6 do
      local u = q < 4 and F or Mo
      T.cerca(f[2 * s - 1][4 + q], hi[s][q] * u, 1e-12, "exportar esfuerzo máx")
      T.cerca(f[2 * s][4 + q], lo[s][q] * u, 1e-12, "exportar esfuerzo mín")
    end
  end
  local Rs = Dis.reac_sismo(sis, 2)
  f = de(T_["Reacciones"], "Sismo Y (máximos)", n)
  T.cerca(f[1][5], Rs[n][3] * F, 1e-12, "exportar reacción del sismo")
  T.ok(T_["Desplazamientos de diseño"] and T_["Diseño con sismo"], "hojas de diseño")
  -- paso a paso: el torsor de la tabla es e · F y suma lo aplicado
  local cap = require("core.memoria").sismo(an, E.mod, sis, m.sis, E.fd(), {})
  T.ok(cap[#cap].nom == "7 Excentricidad" and #cap[#cap].bloques() > 4, "pestaña de excentricidad")
  for d = 1, 2 do for q, p in ipairs(sis[d].ect) do T.cerca(p.Mt, 0.05 * p.L * p.F, 1e-12, "Mt = e F") end end
  -- sin CP, parrilla y sin masa: sin hojas de diseño y sin error
  E.abrir(C.edificio()); E.m.sis.tipos = { 2, 2 }
  T_ = hojas()
  T.ok(T_["Reacciones"] and not T_["Reacciones de diseño"] and not T_["Diseño con sismo"], "sin CP")
  E.abrir(C.parrilla())
  T_ = hojas()
  T.ok(T_["Reacciones"] and not T_["Reacciones de diseño"], "parrilla")
  E.abrir(C.edificio())
  for i = 1, #E.m.casos do E.m.masa[i] = 0 end
  for _, q in ipairs(E.m.mats) do q.g = 0 end
  local x
  T_, x = hojas()
  T.ok(T_["Reacciones"] and not T_["Reacciones de diseño"] and x.falta, "sin masa: " .. tostring(x.falta))
end
T.fin("diseno")
