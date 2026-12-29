-- Pruebas de web/fuente/carton.lua. Desde la raíz del repo, después de construir.py: lua5.1 web/fuente/pruebas/carton.lua
-- Secciones de cartón, resistencias y carga de colapso, contra cuentas a mano y contra la presentación del curso.
MEDIR = function(s, t) return #s * t * 0.5 end
local function leer(p) local f = assert(io.open(p)); local s = f:read("*a"); f:close(); return s end
assert(loadstring(leer("web/fuente/comun.lua")))()
assert(loadstring(JSON.dec(leer("web/estructural/motor.json")).lua))()
local M, E, H, D, W = require("core.modelo"), require("ui.estado"), require("ui.herramientas"), require("ui.dialogo"), require("ui.visor")
local n, mal = 0, 0
local function ok(c, s) n = n + 1; if not c then mal = mal + 1; print("  MAL: " .. s) end return c end
local function cerca(a, b, t, s) return ok(a and math.abs(a - b) <= t, s .. ": " .. tostring(a) .. " en vez de " .. b) end
local KG = 9.80665e-3
local function puente(id, v) v = v or {}; v.n, v.a, v.h, v.p = v.n or 7, v.a or 100, v.h or 150, v.p or 1; return SOLIDOS2.generar(id, v) end
-- valores iniciales: tendencia de la presentación
local c = CARTON.nuevo()
cerca(c.t10[2], 3.72, 1e-9, "tubo 10×10 de 100 mm"); cerca(c.t6[4], 2.45, 1e-9, "tubo 6×10 de 200 mm")
-- propiedades y resistencias a mano
do
  local m = puente("pratt", { e = 0.4, E = 2500 })
  cerca(m.mats[1].E, 2.5e6, 1e-6, "E en kN/m²")
  local s, t = m.secs[CARTON.seccion(m, CARTON.tubo["10x10"])], m.secs[CARTON.seccion(m, { t = "tiras", a = 4, n = 3 })]
  local S = require("core.seccion")
  cerca(S.props(s).A * 1e6, 100 - 9.2 ^ 2, 1e-9, "área del tubo"); cerca(S.props(s).I * 1e12, (1e4 - 9.2 ^ 4) / 12, 1e-6, "inercia del tubo"); cerca(S.props(t).A * 1e6, 4.8, 1e-9, "área de las tiras")
  cerca(CARTON.resiste(m, t, 0.1, true), 0.533 * 12, 1e-9, "tensión de 3 tiras de 4"); cerca(CARTON.resiste(m, s, 0.13, false), 3.39, 1e-9, "interpola a 130 mm")
  cerca(CARTON.resiste(m, s, 0.03, false), 4.26, 1e-9, "más corta que lo ensayado"); cerca(CARTON.resiste(m, s, 0.24, false), 2.63 - 0.43, 1e-9, "más larga que lo ensayado")
  cerca(CARTON.resiste(m, t, 0.1, false), math.pi ^ 2 * 2500 * 3 * 4 * 0.4 ^ 3 / 12 / 1e4 / 9.80665, 1e-9, "Euler de las tiras")
  m.mats[1].E = 1e4
  local r, f = CARTON.resiste(m, s, 0.1, false)
  cerca(r, math.pi ^ 2 * 10 * (1e4 - 9.2 ^ 4) / 12 / 1e4 / 9.80665, 1e-9, "Euler del tubo con E bajo"); ok(f == "Pandeo de Euler", "avisa que es Euler")
  ok(type(CARTON.poner(m, { e = 6, E = 3000 })) == "string", "espesor que no cabe")
end
-- una sola barra a cada lado: triángulo con fuerzas de estática
do
  local m = M.nuevo()
  local a, b, d = M.nudo(m, 0, 0), M.nudo(m, 0.16, 0), M.nudo(m, 0.08, 0.06)
  M.barra(m, a, b, 1, { biela = true }); M.barra(m, a, d, 1, { biela = true }); M.barra(m, d, b, 1, { biela = true })
  m.nudos[a].ap, m.nudos[b].ap = { 1, 1, 0 }, { 0, 1, 0 }
  m.cn = { { c = 1, n = d, f = { 0, -2 * KG, 0 } } }
  local tu, ti = CARTON.seccion(m, CARTON.tubo["10x10"]), CARTON.seccion(m, { t = "tiras", a = 3, n = 1 })
  m.barras[1].s, m.barras[2].s = ti, tu
  ok(type(select(2, CARTON.colapso(m, 1))) == "string", "avisa que falta una sección")
  m.barras[3].s = tu
  local r = CARTON.colapso(m, 1)                     -- N inclinadas = 2/2/0.6 = 1.667; N de abajo = 1.333
  cerca(r.filas[2].N, -5 / 3, 1e-9, "inclinada"); cerca(r.filas[1].N, 4 / 3, 1e-9, "de abajo")
  cerca(r.P, 2 * 0.533 * 3 / (4 / 3), 1e-9, "colapso"); ok(#r.falla == 1 and r.falla[1] == 1, "falla la tira")
  m.barras[1].s = CARTON.seccion(m, { t = "tiras", a = 8, n = 2 })
  r = CARTON.colapso(m, 1)
  cerca(r.P, 2 * 3.72 / (5 / 3), 1e-9, "colapso por los tubos"); ok(#r.falla == 2, "fallan los dos tubos a la vez")
  for _, q in ipairs(m.cn) do q.f[2] = q.f[2] * 7 end
  cerca(CARTON.colapso(m, 1).P, r.P, 1e-9, "el colapso no depende de la carga dibujada")
  m.barras[2].s = ti
  r = CARTON.colapso(m, 1)
  ok(#r.falta == 1 and r.falta[1] == 2 and r.P < 0.05, "avisa de la tira a compresión")
  m.cn = {}; ok(type(select(2, CARTON.colapso(m, 1))) == "string", "avisa que no hay carga")
end
-- ejemplo de la presentación: tubos con 2.4 kg y barras de 6 mm con 2.0 kg dan 2.53 por armadura
do
  local m = puente("parker", { h1 = 80 })
  m.carton.t10 = { 2.4, 2.4, 2.4, 2.4 }; m.carton.kt = 2 / 6
  local r = CARTON.colapso(m, 1)
  cerca(r.P, 2.53, 0.03, "presentación")
end
-- todas las plantillas: se pueden calcular recién abiertas y cumplen equilibrio con las tiras flojas
for _, t in ipairs(SOLIDOS2.tipos) do
  for _, p in ipairs(t[3]) do
    local nom = t[2] .. " de " .. p
    local m = puente(t[1], { n = p, a = p == 8 and 90 or p == 6 and 110 or 100, h1 = t[4] })
    local r, e = CARTON.colapso(m, 1)
    if ok(r, nom .. ": " .. tostring(e)) then
      ok(#r.falta == 0 and r.P > 0.5 and r.P < 20 and #r.falla >= 1, nom .. ": P = " .. r.P)
      cerca(r.P0, 1, 1e-6, nom .. ": carga total")
      local R, fl = {}, 0
      for i in ipairs(m.nudos) do R[i] = { 0, 0 } end
      for _, q in ipairs(m.cn) do R[q.n][2] = R[q.n][2] + q.f[2] / KG end
      for k, b in ipairs(m.barras) do
        local a, d, L, q = m.nudos[b.i], m.nudos[b.j], M.L(m, k), r.filas[k]
        if q.floja then fl = fl + 1 end
        local N = q.floja and 0 or q.N
        if m.secs[b.s].carton.t == "tiras" then ok(N > -1e-5, nom .. ": tira " .. k .. " a compresión") end
        if q.R then ok(math.abs(N) * r.lam <= q.R * (1 + 1e-9), nom .. ": barra " .. k .. " pasada") end
        local x, y = (d.x - a.x) / L * N, (d.y - a.y) / L * N
        R[b.i][1], R[b.i][2], R[b.j][1], R[b.j][2] = R[b.i][1] + x, R[b.i][2] + y, R[b.j][1] - x, R[b.j][2] - y
      end
      local peor = 0
      for i, q in ipairs(m.nudos) do if not q.ap then peor = math.max(peor, math.abs(R[i][1]), math.abs(R[i][2])) end end
      ok(peor < 1e-3, nom .. ": sin equilibrio por " .. peor)
      print(string.format("%-34s P = %.3f  puente = %.3f kgf  falla %s (%s)  flojas %d  baja %.2f mm", nom, r.P, 2 * r.P, table.concat(r.falla, ","), r.filas[r.falla[1]].modo, fl, r.baja * 1000))
    end
  end
end
-- los botones: cambiar unas barras, el espesor y E, y deshacer
do
  local op = {}
  for _, g in ipairs(H.menus) do if g[1] == "Cartón" then for _, q in ipairs(g[2]) do op[q[1]] = q[2] end end end
  local function acepta(v) local d = D.activo(); local e = d.aceptar(v); if not e then D.cerrar() end return e end
  E.abrir(puente("howe"))
  local P0 = CARTON.colapso(E.m, 1).P
  E.sel.b = { [1] = true, [2] = true }
  op["Sección de cartón..."](); local d = D.activo(); D.cerrar(); d.elegir(3)
  ok(acepta({ a = 5, n = 2.5 }) ~= nil, "tiras enteras"); acepta({ a = 5, n = 2 })
  local m = E.m
  ok(m.secs[m.barras[1].s].nom == "2 tiras de 5 mm" and m.barras[1].s == m.barras[2].s and m.barras[3].s ~= m.barras[1].s, "solo cambian las elegidas")
  op["Cartón y resistencias..."]()
  ok(acepta({ e = 0.5, E = 4000, kt = 0.6, t10 = "4 3 2", t6 = "4 3 2 1" }) ~= nil, "faltan cargas")
  ok(acepta({ e = 0.5, E = 4000, kt = 0.6, t10 = "4 3,5 2 1", t6 = "4 3 2 1" }) == nil, "acepta coma decimal")
  m = E.m
  cerca(m.secs[m.barras[1].s].b * 1000, 1, 1e-9, "recalcula las tiras con el espesor"); cerca(CARTON.modulo(m), 4000, 1e-6, "E nuevo"); cerca(m.carton.t10[2], 3.5, 1e-9, "resistencia nueva")
  op["Carga de colapso"]()
  local w = W.activo()
  if ok(w, "abre el panel") then for _, p in ipairs(w.pest) do ok(#p.bloques() > 0, p.nom) end W.cerrar() end
  E.deshacer(); E.deshacer()
  cerca(CARTON.colapso(E.m, 1).P, P0, 1e-9, "deshacer")
  op["Asignar tubos y tiras..."](); acepta({ t = 2, a = 8, n = 1 })
  local v = {}; for _, s in ipairs(E.m.secs) do v[#v + 1] = s.nom end
  ok(table.concat(v, "|") == "Tubo 6×10|1 tira de 8 mm", "asignación automática: " .. table.concat(v, "|"))
  local x = API.exportar(4); local hay
  for _, h in ipairs(x.hojas) do if tostring(h.nom or h[1]):find("colapso") then hay = true end end
  ok(hay, "hoja de colapso al exportar")
end
print(string.format("carton: %d comprobaciones, %d mal", n, mal))
os.exit(mal == 0 and 0 or 1)
