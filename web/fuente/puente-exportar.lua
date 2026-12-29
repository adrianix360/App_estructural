-- puente-exportar.lua - Tablas para exportar de las apps de dibujo (Pórticos, Modal 3D y Redes de tuberías).
-- API.exportar(n) -> { hojas, uni, falta }: n = partes en que se lee cada barra; falta = por qué no hay resultados.
local E, U = require("ui.estado"), require("ui.unidades")
local abs, fmt = math.abs, string.format

if APP.id == "redes" then
  local Pn, W, S = require("ui.paneles"), require("ui.visor"), nil
  local LEY = { "Colebrook", "Swamee-Jain", "Haaland", "Darcy, f dado", "Hazen-Williams", "Manning" }
  local COEF = { { "e", "Rugosidad ε", "rug" }, { "e", "Rugosidad ε", "rug" }, { "e", "Rugosidad ε", "rug" }, { "f", "Factor f" }, { "C", "C (Hazen-Williams)" }, { "n", "n (Manning)" } }
  local TT = { tubo = "Tubo", bomba = "Bomba", turbina = "Turbina", valvula = "Válvula" }
  local function tablas(fn)                                      -- las tablas de un panel, sin abrirlo
    local abrir, r = W.abrir, nil
    W.abrir = function(q) r = q; return q end
    local ok, e = pcall(fn)
    W.abrir = abrir
    if not ok then error(e, 0) end
    return r and r.pest or {}
  end
  function API.exportar()
    local L, hoja = HOJAS()
    local m = E.m
    local function K(c, v) return v and U.val(c, v) end
    local function e(s, c) return s .. " (" .. U.et(c) .. ")" end
    local CO = COEF[m.op.ley]
    local f = hoja("Datos de nodos", { "Nodo", "Tipo", e("Cota z", "long"), e("Demanda", "caudal") }, "Cotas y demandas que se escribieron")
    for _, o in ipairs(m.nudos) do f(o.nom, Pn.TIPN[o.t], K("long", o.z), o.t == "N" and K("caudal", o.q) or nil) end
    f = hoja("Datos de tramos", { "Tramo", "Tipo", "De", "A", e("Longitud", "long"), e("Diámetro", "diam"), CO[3] and e(CO[2], CO[3]) or CO[2], "K de accesorios", e("Gasto en ruta", "caudal") }, "Fórmula de pérdidas: " .. LEY[m.op.ley])
    for _, t in ipairs(m.tramos) do
      local tb = t.t == "tubo"
      f(t.nom, TT[t.t], m.nudos[t.i].nom, m.nudos[t.j].nom, tb and K("long", t.L) or nil, (tb or t.t == "valvula") and K("diam", t.D) or nil, tb and (CO[3] and K(CO[3], t[CO[1]]) or t[CO[1]]) or nil, tb and t.K or nil, tb and K("caudal", t.qr) or nil)
    end
    if #m.tramos == 0 then return { hojas = L, uni = "" } end
    local _, falla = DE_UNA(E.f_analisis)
    if not E.r then return { hojas = L, falta = type(falla) == "table" and falla.msg or "No se pudo calcular la red" } end
    local lg = " (" .. U.et("long") .. ")"
    local UNI = { ["H - z"] = lg, hL = lg, ["p/γ"] = lg, ["L.P."] = lg, ["P eje"] = " (" .. U.et("pot") .. ")", Sale = " (" .. U.et("caudal") .. ")" }
    local NOM = { Nudos = "Resultados en nodos", Tubos = "Resultados en tubos", ["Máquinas"] = "Bombas, turbinas y válvulas", ["Vértices"] = "Vértices del perfil", Balance = "Balance de agua", Tabla = "Perfil y líneas de energía" }
    local NOTA = { Nudos = "Carga, presión y caudal que llega a cada nodo", Tubos = "Caudal negativo: va del segundo nodo al primero", Balance = "Agua que entra y sale del sistema" }
    U.cifras = 11
    local ok, er = pcall(function()
      local function pasar(pest)
        for _, p in ipairs(pest) do
          if p.bloques and p.nom ~= "Avisos" then
            for _, b in ipairs(p.bloques()) do
              if type(b) == "table" and b.cab and b.filas then
                local cab = {}
                for i, c in ipairs(b.cab) do cab[i] = c == "" and (i == 1 and "Lugar" or "Estado") or c .. (UNI[c] or "") end
                f = hoja(NOM[p.nom] or p.nom, cab, NOTA[p.nom])
                for _, q in ipairs(b.filas) do f(unpack(q, 1, #cab)) end
              end
            end
          end
        end
      end
      pasar(tablas(function() Pn.tablas() end))
      local avisa = Pn.aviso; Pn.aviso = function() end           -- sin un recorrido abierto no hay perfil
      pcall(function() pasar(tablas(function() Pn.perfil() end)) end)
      Pn.aviso = avisa
    end)
    U.cifras = nil
    if not ok then error(er, 0) end
    return { hojas = L }
  end
  return
end

local A = APP.id == "modal3d" and require("core.analisis") or require("core.motor")
local function K(c, v) return v and v * U.factor(c) end
local function e(s, c) return s .. " (" .. U.etiqueta(c) .. ")" end
local function si(v) return v and "Sí" or "No" end
local FORMA = { rect = "Rectangular", circ = "Circular", tubo = "Tubo circular", cajon = "Cajón", I = "Perfil I", T = "Perfil T", C = "Canal C", L = "Angular L", datos = "Por propiedades" }
local function materiales(m, hoja)
  local f = hoja("Materiales", { "Material", e("E", "E"), "Poisson", e("Peso específico", "peso"), APP.id == "porticos" and "Dilatación térmica (1/°C)" or nil }, "Materiales definidos")
  for _, q in ipairs(m.mats) do f(q.nom, K("E", q.E), q.nu, K("peso", q.g), q.al) end
end
local function casos(m, hoja)                                    -- factores de cada caso en cada combinación
  local cab = { "Caso o combinación", "Tipo" }
  for i, c in ipairs(m.casos) do cab[i + 2] = "Factor de " .. c.nom end
  cab[#cab + 1] = "Factor de peso propio"
  if m.masa then cab[#cab + 1] = "Factor en la masa sísmica" end
  local f = hoja("Casos y combinaciones", cab, "Cada combinación suma los casos por su factor")
  for i, c in ipairs(m.casos) do local t = { c.nom, "Caso" }; for k = 1, #m.casos do t[k + 2] = k == i and 1 or 0 end; t[#t + 1] = c.pp or 0; t[#t + 1] = m.masa and (m.masa[i] or 0) or nil; f(unpack(t)) end
  for _, c in ipairs(m.combos) do local t = { c.nom, "Combinación" }; for k = 1, #m.casos do t[k + 2] = c.f[k] or 0 end; f(unpack(t)) end
end
local function estados(m, an)                                    -- nombre y estado de cada caso y combinación
  local t, ya = {}, {}
  local function nom(s) ya[s] = (ya[s] or 0) + 1; return ya[s] > 1 and s .. " #" .. ya[s] or s end
  for i, c in ipairs(m.casos) do t[#t + 1] = { nom(c.nom), A.estado(an, i) } end
  for _, c in ipairs(m.combos) do t[#t + 1] = { nom(c.nom), A.estado(an, c.f) } end
  return t
end
local function puntos(L, n, extra)                               -- { {x, izq} }: lecturas iguales más los saltos (antes y después)
  local X, S, r = {}, {}, {}
  for k = 0, n do X[#X + 1] = L * k / n end
  for _, x in ipairs(extra) do if x > 1e-9 * L and x < L * (1 - 1e-9) then X[#X + 1] = x; S[x] = true end end
  table.sort(X)
  for _, x in ipairs(X) do
    local a = r[#r]
    if not a or x - a[1] > 1e-9 * L then r[#r + 1] = { x, x > L * (1 - 1e-9) } end
    if S[x] then r[#r].salto = true end
  end
  return r
end
local function salto(a, b) for i = 1, #a do if abs(a[i] - b[i]) > 1e-9 * (abs(a[i]) + abs(b[i])) + 1e-9 then return true end end return false end

if APP.id == "porticos" then
  local S = require("core.seccion")
  function API.exportar(n)
    local L, hoja = HOJAS()
    local m = E.m
    local function giro(o) return o.ang end
    local f = hoja("Nodos", { "Nodo", e("X", "long"), e("Y", "long"), "X fijo", "Y fijo", "Giro fijo", "Ángulo del apoyo (°)", e("k1", "rig"), e("k2", "rig"), e("k giro", "rigrot"), "Ángulo del resorte (°)" }, "Coordenadas, apoyos y resortes")
    for i, o in ipairs(m.nudos) do local a, k = o.ap or {}, o.kr or {}; f(i, K("long", o.x), K("long", o.y), si(a[1] == 1), si(a[2] == 1), si(a[3] == 1), o.ap and giro(o) or nil, K("rig", k[1]), K("rig", k[2]), K("rigrot", k[3]), o.kr and o.ka or nil) end
    local function lib(l, d) if not (l and l[d]) then return "No" end; return l[d] == 0 and "Sí" or "Con resorte" end
    local function otras(b)                                      -- axial o cortante sueltos y uniones con resorte
      local t, GD = {}, { "Axial", "Cortante", "Momento" }
      for q, l in ipairs({ b.li or {}, b.lj or {} }) do
        for d = 1, 3 do
          local k, c = l[d], d == 3 and "rigrot" or "rig"
          if k and (k ~= 0 or d < 3) then t[#t + 1] = GD[d] .. (k == 0 and " libre" or fmt(" con resorte de %.6g %s", K(c, k), U.etiqueta(c))) .. (q == 1 and " en i" or " en j") end
        end
      end
      return #t > 0 and table.concat(t, "; ") or nil
    end
    f = hoja("Barras", { "Barra", "Nodo i", "Nodo j", e("Longitud", "long"), "Sección", "Biela", "Rótula en i", "Rótula en j", e("Brazo rígido en i", "long"), e("Brazo rígido en j", "long"), "Otras uniones" }, "Conectividad y uniones")
    local M = require("core.modelo")
    for i, b in ipairs(m.barras) do f(i, b.i, b.j, K("long", M.L(m, i)), m.secs[b.s].nom, si(b.biela), b.biela and "Sí" or lib(b.li, 3), b.biela and "Sí" or lib(b.lj, 3), K("long", b.bi or 0), K("long", b.bj or 0), otras(b)) end
    f = hoja("Secciones", { "Sección", "Forma", "Material", e("b", "canto"), e("h", "canto"), e("Espesor del ala", "canto"), e("Espesor del alma", "canto"), e("A", "A"), e("I", "I") }, "Medidas y propiedades calculadas")
    for _, s in ipairs(m.secs) do local p, d = S.props(s), s.forma == "datos"; f(s.nom, FORMA[s.forma] or s.forma, m.mats[s.mat].nom, not d and K("canto", s.b) or nil, K("canto", s.h), not d and K("canto", s.tf) or nil, not d and K("canto", s.tw) or nil, K("A", p.A), K("I", p.I)) end
    f = hoja("Resortes entre nodos", { "Nodo i", "Nodo j", e("kx", "rig"), e("ky", "rig"), e("k giro", "rigrot") }, "Resortes que unen dos nodos")
    for _, q in ipairs(m.res) do f(q.i, q.j, K("rig", q.kx or 0), K("rig", q.ky or 0), K("rigrot", q.kg or 0)) end
    materiales(m, hoja); casos(m, hoja)
    f = hoja("Cargas en nodos", { "Caso", "Nodo", e("FX", "fuerza"), e("FY", "fuerza"), e("M", "momento") }, "Ejes globales; momento positivo antihorario")
    for _, q in ipairs(m.cn) do f(m.casos[q.c].nom, q.n, K("fuerza", q.f[1] or 0), K("fuerza", q.f[2] or 0), K("momento", q.f[3] or 0)) end
    f = hoja("Asentamientos", { "Caso", "Nodo", e("UX", "desp"), e("UY", "desp"), e("Giro", "giro") }, "Movimientos impuestos en los apoyos")
    for _, q in ipairs(m.as) do f(m.casos[q.c].nom, q.n, K("desp", q.d[1] or 0), K("desp", q.d[2] or 0), K("giro", q.d[3] or 0)) end
    f = hoja("Cargas en barras", { "Caso", "Barra", "Tipo", "Dirección", e("Desde", "long"), e("Hasta", "long"), "Valor inicial", "Valor final", "Unidad" }, "Posiciones medidas desde el nodo i")
    local DI = { G = "Gravedad", X = "Global X", Y = "Global Y", x = "Local x", y = "Local y" }
    local FN = { par = "Parabólica", sen = "Seno", cos = "Coseno", exp = "Exponencial", pol = "Polinomio", lib = "Función escrita" }
    local CF = {}
    for _, q in ipairs(m.cb) do
      local d = (q.dir == "A" and fmt("%.6g° desde X", q.ang or 0) or DI[q.dir or "G"]) .. (q.proy and ", por proyección" or "")
      local c, z = m.casos[q.c].nom, K("long", q.z or M.L(m, q.b))
      if q.t == "w" then f(c, q.b, "Repartida", d, K("long", q.a or 0), z, K("dist", q.w1), K("dist", q.w2 or q.w1), U.etiqueta("dist"))
      elseif q.t == "P" then f(c, q.b, "Fuerza", d, K("long", q.a), nil, K("fuerza", q.p), nil, U.etiqueta("fuerza"))
      elseif q.t == "M" then f(c, q.b, "Momento", "Antihorario", K("long", q.a), nil, K("momento", q.m), nil, U.etiqueta("momento"))
      elseif q.t == "T" then f(c, q.b, "Temperatura arriba y abajo", nil, nil, nil, K("temp", q.ts), K("temp", q.ti), U.etiqueta("temp"))
      elseif q.t == "E" then
        if (q.dl or 0) ~= 0 then f(c, q.b, "Alargamiento impuesto", nil, nil, nil, K("desp", q.dl), nil, U.etiqueta("desp")) end
        if (q.kap or 0) ~= 0 then f(c, q.b, "Curvatura impuesta", nil, nil, nil, q.kap / U.factor("long"), nil, "1/" .. U.lu) end
      elseif q.t == "f" then
        local a, nom = q.a or 0, (FN[q.fn] or "Función") .. (q.fn == "lib" and q.ex and " " .. q.ex or "")
        f(c, q.b, nom .. " (ver Cargas por función)", d, K("long", a), z, nil, nil, U.etiqueta("dist"))
        CF[#CF + 1] = { c, q, nom, d, a, (q.z or M.L(m, q.b)) - a }
      end
    end
    f = hoja("Cargas por función", { "Caso", "Barra", "Función", "Dirección", e("x", "long"), e("q", "dist") }, "Valor de cada carga de forma variable, medido desde el nodo i")
    for _, q in ipairs(CF) do local g = require("core.cargas").funcion(q[2], q[6]); for k = 0, n do local t = q[6] * k / n; f(q[1], q[2].b, q[3], q[4], K("long", q[5] + t), K("dist", g(t))) end end
    if #m.barras == 0 then return { hojas = L, uni = U.actual } end
    local _, falla = DE_UNA(E.f_analisis)
    local an = E.an
    if not an then return { hojas = L, falta = type(falla) == "table" and falla.msg or "No se pudo calcular la estructura", uni = U.actual } end
    local T = estados(m, an)
    f = hoja("Desplazamientos", { "Caso", "Nodo", e("UX", "desp"), e("UY", "desp"), e("Giro", "giro") }, "Todos los casos y combinaciones, en ejes globales")
    for _, t in ipairs(T) do for i = 1, #m.nudos do if an.usado[i] then local u = A.desp(an, t[2], i); f(t[1], i, K("desp", u[1]), K("desp", u[2]), K("giro", u[3])) end end end
    f = hoja("Reacciones", { "Caso", "Nodo", e("RX", "fuerza"), e("RY", "fuerza"), e("M", "momento") }, "Ejes globales; momento positivo antihorario")
    for _, t in ipairs(T) do local r = A.reacciones(an, t[2]); for i = 1, #m.nudos do local q = r[i]; if q then f(t[1], i, K("fuerza", q[1]), K("fuerza", q[2]), K("momento", q[3])) end end end
    f = hoja("Fuerzas en resortes", { "Caso", "Resorte", e("F1", "fuerza"), e("F2", "fuerza"), e("M", "momento") }, "En los ejes de cada resorte")
    for _, t in ipairs(T) do for _, q in ipairs(A.resortes(an, t[2])) do local l = q.l or q; f(t[1], q.n and "Nodo " .. q.n or "Nodos " .. q.i .. " a " .. q.j, K("fuerza", l[1]), K("fuerza", l[2]), K("momento", l[3])) end end
    f = hoja("Esfuerzos en barras", { "Caso", "Barra", e("x", "long"), e("N", "fuerza"), e("V", "fuerza"), e("M", "momento"), e("Giro", "giro"), e("Deflexión", "desp") }, "x desde el nodo i. N positiva en tensión. Donde hay una carga puntual salen dos filas: antes y después. " .. (m.op.sap and "M en columnas con el signo de SAP2000" or "M en columnas con el signo de libro"))
    for _, t in ipairs(T) do
      for k = 1, #an.barras do
        local r, b, g, X = A.barra(an, t[2], k), an.barras[k], A.signo(an, k), {}
        for _, q in ipairs(r.tr) do X[#X + 1] = q.a - b.bi end
        for _, p in ipairs(puntos(b.Lf, n, X)) do
          local x = p[1] + b.bi
          local function lee(izq) return { A.valor(r, "N", x, izq), g * A.valor(r, "V", x, izq), g * A.valor(r, "M", x, izq), A.valor(r, "th", x, izq), A.valor(r, "v", x, izq) } end
          local function pon(v) f(t[1], k, K("long", x), K("fuerza", v[1]), K("fuerza", v[2]), K("momento", v[3]), K("giro", v[4]), K("desp", v[5])) end
          local v = lee(p[2])
          if p.salto then local w = lee(true); if salto(w, v) then pon(w) end end
          pon(v)
        end
      end
    end
    f = hoja("Máximos por barra", { "Caso", "Barra", "Esfuerzo", "Máximo", e("x del máximo", "long"), "Mínimo", e("x del mínimo", "long"), "Unidad" }, "Valores extremos exactos de N, V y M")
    for _, t in ipairs(T) do
      for k = 1, #an.barras do
        local r, g = A.barra(an, t[2], k), A.signo(an, k)
        for _, q in ipairs({ "N", "V", "M" }) do
          local x, c = A.extremos(r, q), q == "M" and "momento" or "fuerza"
          if q ~= "N" and g < 0 then x = { -x[3], x[4], -x[1], x[2] } end
          f(t[1], k, q, K(c, x[1]), K("long", x[2]), K(c, x[3]), K("long", x[4]), U.etiqueta(c))
        end
      end
    end
    if m.carton then
      for i, t in ipairs(T) do
        local r = CARTON.colapso(m, i)
        if r then
          local g = 9.80665e-3
          f = hoja("Carga de colapso, " .. t[1], { "Barra", "Sección", e("Longitud", "long"), e("N", "fuerza"), e("Resistencia", "fuerza"), "Falla por", e("P de falla", "fuerza") }, fmt("Colapso de una armadura: %.4g %s; del puente completo, con dos armaduras: %.4g %s. Espesor de lámina %.4g mm y E = %.4g MPa", K("fuerza", r.P * g), U.etiqueta("fuerza"), K("fuerza", 2 * r.P * g), U.etiqueta("fuerza"), m.carton.e, CARTON.modulo(m)))
          for k, q in ipairs(r.filas) do f(k, q.s, K("long", q.L), q.floja and 0 or K("fuerza", q.N * g), q.R and K("fuerza", q.R * g) or nil, q.modo or q.floja and "Se afloja" or "Sin fuerza", q.lam and K("fuerza", q.lam * r.P0 * g) or nil) end
        end
      end
    end
    return { hojas = L, uni = U.actual }
  end
  return
end

-- ------------------------------------------------------------ Modal 3D
local S = require("core.sismo")
local Dis = require("web.modal3d-diseno")
local GDL = { "UX", "UY", "UZ", "RX", "RY", "RZ" }
local CE = { "fuerza", "fuerza", "fuerza", "momento", "momento", "momento" }
-- combinaciones con sismo y envolvente: máximos y mínimos, y con qué se calcularon
local function diseno(hoja, m, an, sis, n)
  local C, KS = Dis.combos(m), {}
  for k, c in ipairs(C) do if c.sis then KS[#KS + 1] = k end end
  if #KS == 0 then return end
  KS[#KS + 1] = #C + 1
  local EXT = { "máx", "mín" }
  -- fila(..., "máx"|"mín", 6 valores convertidos)
  local function par(f, hi, lo, uni, ...)
    for z, v in ipairs({ hi, lo }) do
      local t, c = { ... }, select("#", ...)
      t[c + 1] = EXT[z]
      for d = 1, 6 do t[c + 1 + d] = K(uni(d), v[d]) end
      f(unpack(t, 1, c + 7))
    end
  end
  local function cab(a, b, uni) for d, g in ipairs(b) do a[#a + 1] = e(g, uni(d)) end return a end
  local function ud(d) return d < 4 and "desp" or "giro" end
  local function uf(d) return CE[d] end
  local f = hoja("Reacciones de diseño", cab({ "Combinación", "Nodo", "Extremo" }, { "RX", "RY", "RZ", "MX", "MY", "MZ" }, uf), "Combinaciones con sismo y envolvente. Ejes globales")
  for _, k in ipairs(KS) do
    local R, nom = Dis.reacciones(an, sis, m, k), Dis.nombre(m, k)
    for i = 1, #m.nudos do if R[i] then par(f, R[i].max, R[i].min, uf, nom, i) end end
  end
  f = hoja("Desplazamientos de diseño", cab({ "Combinación", "Nodo", "Extremo" }, GDL, ud), "Combinaciones con sismo y envolvente. Ejes globales, desplazamientos elásticos")
  for _, k in ipairs(KS) do
    local nom = Dis.nombre(m, k)
    for i = 1, #m.nudos do if an.usado[i] then local hi, lo = Dis.desp(an, sis, m, k, i); par(f, hi, lo, ud, nom, i) end end
  end
  f = hoja("Esfuerzos de diseño", cab({ "Combinación", "Barra", e("x", "long"), "Extremo" }, { "N", "V2", "V3", "T", "M2", "M3" }, uf), "x desde el nodo i. N positiva en tensión. Donde hay una carga puntual salen los valores antes y después")
  for _, k in ipairs(KS) do
    local nom = Dis.nombre(m, k)
    for i = 1, #an.barras do
      local b, xs = an.barras[i], Dis.estaciones(an, i, n)
      local hi, lo = Dis.barra(an, sis, m, k, i, xs)
      for s = 1, #xs do
        if xs[s] <= b.Lf + 1e-9 then
          local x = s > 1 and xs[s] - xs[s - 1] < 2e-6 and xs[s - 1] or xs[s]
          par(f, hi[s], lo[s], uf, nom, i, K("long", x + b.bi))
        end
      end
    end
  end
  f = hoja("Diseño con sismo", { "Concepto", "Valor" }, "Ecuaciones y suposiciones de las hojas de diseño")
  f("Norma", "Código Sísmico de Costa Rica 2010 (rev. 2014), artículos 6.2.1 y 7.3")
  for _, c in ipairs(C) do f("Combinación " .. c.num, c.nom) end
  f("Sismo de diseño CS", m.tipo == "XZ" and "CS = EX (pórtico plano)" or "CS = máx(EX + p·EY, p·EX + EY)")
  f("Máximo y mínimo", "G + CS y G - CS, con G la parte sin sismo; cada valor se combina por separado")
  if m.tipo ~= "XZ" then f("p", Dis.p(m)) end
  f("Excentricidad accidental e (fracción)", m.sis.ecc or 0)
  f("f1", Dis.f1(m))
  f("fR", 1)
  for c = 1, #m.casos do f("Tipo de " .. m.casos[c].nom, Dis.TIPOS[Dis.tipo(m, c)]) end
  if #an.laminas > 0 then f("Láminas", "No tienen combinación con sismo") end
  f("Modos", Dis.faltan_modos(sis, m) or "Masa efectiva de los modos usados: 90 % o más (artículo 7.5.2 d)")
end

function API.exportar(n)
  local L, hoja = HOJAS()
  local m = E.m
  local cab = { "Nodo", e("X", "long"), e("Y", "long"), e("Z", "long") }
  for _, g in ipairs(GDL) do cab[#cab + 1] = g .. " fijo" end
  local f = hoja("Nodos", cab, "Coordenadas y apoyos")
  for i, o in ipairs(m.nudos) do local a = o.ap or {}; f(i, K("long", o[1]), K("long", o[2]), K("long", o[3]), si(a[1] == 1), si(a[2] == 1), si(a[3] == 1), si(a[4] == 1), si(a[5] == 1), si(a[6] == 1)) end
  f = hoja("Barras", { "Barra", "Nodo i", "Nodo j", e("Longitud", "long"), "Sección", "Tipo", "Rótula en i", "Rótula en j", e("Brazo rígido en i", "long"), e("Brazo rígido en j", "long"), "Giro de la sección (°)" }, "Conectividad y uniones")
  for i, b in ipairs(m.barras) do local p, q = m.nudos[b.i], m.nudos[b.j]; f(i, b.i, b.j, K("long", math.sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2 + (p[3] - q[3]) ^ 2)), m.secs[b.s].nom, b.cer and "Armadura" or "Marco", si(b.cer or b.ri), si(b.cer or b.rj), K("long", not b.cer and b.bi or 0), K("long", not b.cer and b.bj or 0), b.ang or 0) end
  f = hoja("Losas y muros", { "Lámina", "Tipo", "Nodo 1", "Nodo 2", "Nodo 3", "Nodo 4", "Nombre", e("Espesor", "canto"), "Material" }, "Las losas solo reparten su carga a las vigas; los muros aportan rigidez")
  for i, l in ipairs(m.laminas) do local q = m.esps[l.e]; f(i, l.mem and "Losa" or "Lámina con rigidez", l.n[1], l.n[2], l.n[3], l.n[4], q.nom, K("canto", q.t), m.mats[q.mat].nom) end
  f = hoja("Secciones", { "Sección", "Forma", "Material", e("b", "canto"), e("h", "canto"), e("Espesor del ala", "canto"), e("Espesor del alma", "canto"), e("A", "A"), e("I3", "I"), e("I2", "I"), e("J", "I") }, "Medidas y propiedades calculadas")
  for _, s in ipairs(m.secs) do local p, d = A.seccion(s), s.forma == "datos"; f(s.nom, FORMA[s.forma] or s.forma, m.mats[s.mat].nom, not d and K("canto", s.b) or nil, not d and K("canto", s.h) or nil, not d and K("canto", s.tf) or nil, not d and K("canto", s.tw) or nil, K("A", p.A), K("I", p.I3), K("I", p.I2), K("I", p.J)) end
  materiales(m, hoja); casos(m, hoja)
  f = hoja("Cargas en nodos", { "Caso", "Nodo", e("FX", "fuerza"), e("FY", "fuerza"), e("FZ", "fuerza"), e("MX", "momento"), e("MY", "momento"), e("MZ", "momento") }, "Ejes globales")
  for _, q in ipairs(m.cn) do local v = {}; for d = 1, 6 do v[d] = K(CE[d], q.f[d] or 0) end; f(m.casos[q.c].nom, q.n, unpack(v)) end
  local DI = { G = "Gravedad", X = "Global X", Y = "Global Y", Z = "Global Z", ["1"] = "Local 1", ["2"] = "Local 2", ["3"] = "Local 3", N = "Perpendicular a la lámina" }
  local TI = { w = { "Repartida", "dist" }, P = { "Fuerza", "fuerza" }, M = { "Momento", "momento" } }
  f = hoja("Cargas en barras", { "Caso", "Barra", "Tipo", "Dirección o eje", e("Desde", "long"), e("Hasta", "long"), "Valor inicial", "Valor final", "Unidad" }, "Posiciones medidas desde el nodo i")
  for _, q in ipairs(m.cb) do
    local p, r, t = m.nudos[m.barras[q.b].i], m.nudos[m.barras[q.b].j], TI[q.t]
    local l = math.sqrt((p[1] - r[1]) ^ 2 + (p[2] - r[2]) ^ 2 + (p[3] - r[3]) ^ 2)
    local w = q.t == "w"
    f(m.casos[q.c].nom, q.b, t[1], DI[tostring(q.dir or "G")], K("long", q.a or 0), w and K("long", q.z or l) or nil, K(t[2], q.w1), w and K(t[2], q.w2 or q.w1) or nil, U.etiqueta(t[2]))
  end
  f = hoja("Cargas por área", { "Caso", "Lámina", "Tipo", "Dirección", "Valor", "Unidad", e("Z donde vale cero", "long") }, "En losas y muros. La que crece con la profundidad vale Valor × (Z donde vale cero - Z), y nada más arriba")
  for _, q in ipairs(m.ca) do
    local c = q.z0 and "peso" or "pres"
    f(m.casos[q.c].nom, q.l, q.z0 and "Crece con la profundidad" or "Uniforme", DI[tostring(q.dir or "G")], K(c, q.q), U.etiqueta(c), K("long", q.z0))
  end
  if m.tipo == "3D" then
    f = hoja("Pisos", { "Piso", e("Z", "long"), "Diafragma rígido" }, "Niveles de la estructura")
    for i, q in ipairs(m.pisos) do f(i, K("long", q.z), si(q.d)) end
  end
  if #m.barras + #m.laminas == 0 then return { hojas = L, uni = U.actual } end

  local _, falla = DE_UNA(E.f_estatico)
  local an = E.an
  if not an then return { hojas = L, falta = type(falla) == "table" and falla.msg or "No se pudo calcular la estructura", uni = U.actual } end
  local T, SI = estados(m, an), {}
  local ok, _, fm = pcall(DE_UNA, m.tipo == "XY" and E.f_modal or E.f_sismo)      -- sin masa no hay modos: el resto se exporta igual
  E.tarea = nil
  local mod, r = E.mod, E.sis
  if r and m.tipo ~= "XY" then for d = 1, 2 do if (r[d].W or 0) > 0 and r[d].V > 0 then SI[#SI + 1] = { "Sismo " .. (d == 1 and "X" or "Y") .. " (máximos)", d } end end end

  if mod then
    f = hoja("Modos", { "Modo", "Periodo T (s)", "Frecuencia (Hz)", "ω (rad/s)", "Masa efectiva X (%)", "Masa efectiva Y (%)", "Suma X (%)", "Suma Y (%)" }, "Periodos y masa que participa en cada modo")
    local x, y = 0, 0
    for k = 1, mod.n do local p = mod.pm[k]; x, y = x + 100 * p[1], y + 100 * p[2]; f(k, mod.T[k], mod.f[k], mod.w[k], 100 * p[1], 100 * p[2], x, y) end
    f = hoja("Formas modales", { "Modo", "Nodo", "UX", "UY", "UZ", "RX", "RY", "RZ" }, "Normalizadas con φᵗ·M·φ = 1, con masas en kN·s²/m, desplazamientos en m y giros en rad")
    for k = 1, mod.n do for i = 1, #m.nudos do if an.usado[i] then f(k, i, unpack(A.desp(an, { u = mod.phi[k] }, i), 1, 6)) end end end
  end
  if #SI > 0 then
    local fd, lim = E.fd(), E.lim()
    f = hoja("Sismo por pisos", { "Dirección", "Piso", e("Z", "long"), e("Altura", "long"), e("Cortante", "fuerza"), e("Desplazamiento", "desp"), "Deriva elástica Δe/h", "Deriva inelástica Δi/h", "Límite de deriva", "Cumple" }, "Sismo espectral: máximos combinados de los modos")
    for _, q in ipairs(SI) do for i, p in ipairs(r[q[2]].pisos) do f(q[2] == 1 and "X" or "Y", i, K("long", p.z), K("long", p.h), K("fuerza", p.V), K("desp", p.u), p.der, p.der * fd, lim, si(p.der * fd <= lim)) end end
  end
  if E.th and #E.th.niv > 0 then
    local h, V = E.th, require("core.vibra")
    cab = { "t (s)", "Aceleración del suelo (g)" }
    local s = {}
    for i = 1, #h.niv do for _, q in ipairs({ { "u", "Desplazamiento", "desp" }, { "V", "Cortante", "fuerza" }, { "a", "Aceleración" } }) do s[#s + 1] = { V.piso(h, i, q[1]), q[3] and U.factor(q[3]) or 1 }; cab[#cab + 1] = "P" .. i .. " " .. q[2] .. " (" .. (q[3] and U.etiqueta(q[3]) or "g") .. ")" end end
    f = hoja("Sismo en el tiempo", cab, "Respuesta de cada piso en dirección " .. (h.d == 1 and "X" or "Y"))
    for i = 1, h.n do local t = { (i - 1) * h.dt, h.g.a[i] }; for k, q in ipairs(s) do t[k + 2] = q[1][i] * q[2] end; f(unpack(t)) end
  end
  cab = { "Caso", "Nodo" }
  for d, g in ipairs(GDL) do cab[d + 2] = e(g, d < 4 and "desp" or "giro") end
  f = hoja("Desplazamientos", cab, "Todos los casos y combinaciones, en ejes globales. Los del sismo son máximos sin signo")
  local function desp(nom, i, u) local v = {}; for d = 1, 6 do v[d] = K(d < 4 and "desp" or "giro", u[d]) end; f(nom, i, unpack(v)) end
  for _, t in ipairs(T) do for i = 1, #m.nudos do if an.usado[i] then desp(t[1], i, A.desp(an, t[2], i)) end end end
  for _, q in ipairs(SI) do for i = 1, #m.nudos do if an.usado[i] then desp(q[1], i, S.desp(r, q[2], i)) end end end
  f = hoja("Reacciones", { "Caso", "Nodo", e("RX", "fuerza"), e("RY", "fuerza"), e("RZ", "fuerza"), e("MX", "momento"), e("MY", "momento"), e("MZ", "momento") }, "Ejes globales. Las del sismo son máximos sin signo")
  local function reac(nom, R) for i = 1, #m.nudos do if R[i] then local v = {}; for d = 1, 6 do v[d] = K(CE[d], R[i][d]) end; f(nom, i, unpack(v)) end end end
  for _, t in ipairs(T) do reac(t[1], A.reacciones(an, t[2])) end
  for _, q in ipairs(SI) do reac(q[1], Dis.reac_sismo(r, q[2])) end
  f = hoja("Esfuerzos en barras", { "Caso", "Barra", e("x", "long"), e("N", "fuerza"), e("V2", "fuerza"), e("V3", "fuerza"), e("T", "momento"), e("M2", "momento"), e("M3", "momento") }, "x desde el nodo i. N positiva en tensión. Donde hay una carga puntual salen dos filas: antes y después. Los del sismo son máximos sin signo")
  local function esf(nom, i, x, v) local w = {}; for d = 1, 6 do w[d] = K(CE[d], v[d]) end; f(nom, i, K("long", x), unpack(w)) end
  for _, t in ipairs(T) do
    for i = 1, #an.barras do
      local rb, X = A.barra(an, t[2], i), {}
      for _, q in ipairs(rb.cargas) do if q.t ~= "w" then X[#X + 1] = q.a end end
      for _, p in ipairs(puntos(rb.L, n, X)) do
        local v = { A.esf(rb, p[1], p[2]) }
        if p.salto then local w = { A.esf(rb, p[1], true) }; if salto(w, v) then esf(t[1], i, p[1] + rb.bi, w) end end
        esf(t[1], i, p[1] + rb.bi, v)
      end
    end
  end
  for _, q in ipairs(SI) do for i, b in ipairs(an.barras) do for k = 0, n do local x = b.Lf * k / n; esf(q[1], i, x + b.bi, { S.esf(r, q[2], i, x) }) end end end
  local CL = { "F11", "F22", "F12", "M11", "M22", "M12", "V13", "V23" }
  cab = { "Caso", "Lámina" }
  for d, c in ipairs(CL) do cab[d + 2] = e(c, (d <= 3 or d >= 7) and "dist" or "mdist") end
  f = hoja("Esfuerzos en láminas", cab, "En el centro de cada lámina con rigidez")
  for _, t in ipairs(T) do for i = 1, #an.laminas do local s = A.lamina(an, t[2], i, 0, 0); if s then local v = {}; for d = 1, 8 do v[d] = K((d <= 3 or d >= 7) and "dist" or "mdist", s[d]) end; f(t[1], i, unpack(v)) end end end
  local cp = false
  for c = 1, #m.casos do cp = cp or Dis.tipo(m, c) == 1 end
  if r and m.tipo ~= "XY" and cp then diseno(hoja, m, an, r, n) end
  return { hojas = L, uni = U.actual, falta = not mod and "No hay modos de vibración: " .. (type(fm) == "table" and fm.msg or "revise la masa") or nil }
end
