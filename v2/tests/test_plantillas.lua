-- test_plantillas.lua - Plantillas: geometria (core.plantillas) y dialogo con vista previa.
-- Uso: desde la raiz, tras `python -I tools/build.py --no-tns`. PNG en build/png/pla_NN_*.png
local T = require("core.plantillas")
local S = require("core.solver")
local E = require("core.esfuerzos")

local fails, checks = 0, 0
local function check(cond, msg)
  checks = checks + 1
  if not cond then
    fails = fails + 1
    if fails <= 60 then print("FALLO: " .. tostring(msg)) end
  end
end
local function eq(a, b, msg) check(a == b, (msg or "eq") .. ": esperado " .. tostring(b) .. ", obtenido " .. tostring(a)) end
local function near(a, b, msg, tol)
  check(type(a) == "number" and math.abs(a - b) <= (tol or 1e-7),
    (msg or "near") .. ": esperado " .. tostring(b) .. ", obtenido " .. tostring(a))
end

local PROPS = { E = 2e8, A = 0.01, I = 1e-4 }
local casos = 0

local function generar(id, v, nom)
  local m, msg = T.generar(id, v, PROPS)
  check(m ~= nil, nom .. ": no genera: " .. tostring(msg))
  return m
end
local function resolver(m, nom)
  casos = casos + 1
  local res, err = S.resolver(m)
  check(res ~= nil, nom .. ": no resuelve: " .. tostring(err and err.msg))
  if not res then return nil end
  check(res.clasif.tipo ~= "inestable", nom .. ": inestable")
  check(res.equilibrio.rel < 1e-7, nom .. ": equilibrio " .. res.equilibrio.rel)
  return res
end
local function cuenta(m, nn, nb, nom)
  eq(#m.nodos, nn, nom .. " nodos"); eq(#m.barras, nb, nom .. " barras")
end

-- simetria respecto de x = cx: cada nodo y cada barra tiene su espejo (con apoyo en y y carga iguales)
local function simetrico(m, cx, nom)
  local par = {}
  for i, n in ipairs(m.nodos) do
    for j, o in ipairs(m.nodos) do
      if math.abs(o.x - (2 * cx - n.x)) < 1e-6 and math.abs(o.y - n.y) < 1e-6 then par[i] = j end
    end
    if not par[i] then check(false, nom .. ": nodo " .. i .. " sin espejo"); return end
    local o = m.nodos[par[i]]
    check((n.apoyo ~= nil) == (o.apoyo ~= nil), nom .. ": apoyos no simetricos")
    near(n.carga and n.carga.fy or 0, o.carga and o.carga.fy or 0, nom .. ": carga nodal simetrica")
  end
  local hay = {}
  for _, b in ipairs(m.barras) do hay[math.min(b.ni, b.nj) .. "-" .. math.max(b.ni, b.nj)] = true end
  for e, b in ipairs(m.barras) do
    local i, j = par[b.ni], par[b.nj]
    check(hay[math.min(i, j) .. "-" .. math.max(i, j)], nom .. ": barra " .. e .. " sin espejo")
  end
  checks = checks + 1
end

local function carga_total(m)
  local f = 0
  for _, n in ipairs(m.nodos) do f = f - (n.carga and n.carga.fy or 0) end
  for _, b in ipairs(m.barras) do
    local a, c = m.nodos[b.ni], m.nodos[b.nj]
    local L = math.sqrt((c.x - a.x) ^ 2 + (c.y - a.y) ^ 2)
    for _, q in ipairs(b.cargas) do f = f - q.w1 * L end
  end
  return f
end

-- ------------------------------------------------------------------ listas
print("-- listas")
local function lista(s) local t, m = T.leer_lista(s, "Luces"); return t and table.concat(t, "|"), m end
eq(lista("5, 6, 5"), "5|6|5", "comas")
eq(lista("5;6;5"), "5|6|5", "punto y coma")
eq(lista("5 6   5"), "5|6|5", "espacios")
eq(lista(" 5 ,6; 5.5 ,"), "5|6|5.5", "mezcla")
eq(lista("3@5"), "5|5|5", "repetir")
eq(lista("2 @ 4, 6, 2@.5"), "4|4|6|0.5|0.5", "repetir con espacios")
for _, caso in ipairs({
  { "", "al menos una" }, { "  ,; ", "al menos una" }, { "a", "no es un número" }, { "5, b", "no es un número" },
  { "-5", "positivas" }, { "\226\136\1465", "positivas" }, { "0", "0.01" }, { "1001", "1000" },
  { "3x5", "use @" }, { "3*5", "use @" }, { "2.5@3", "entero" }, { "0@3", "entero" }, { "@3", "entero" },
  { "3@", "no es un número" }, { "3@@5", "no es un número" }, { "21@1", "máximo" }, { "1..2", "no es un número" },
}) do
  local t, m = T.leer_lista(caso[1], "Luces")
  check(t == nil and m and m:find(caso[2], 1, true), "lista mala '" .. caso[1] .. "': " .. tostring(m))
end

-- ------------------------------------------------------------------- viga
print("-- viga")
local n_est, n_inest = 0, 0
for _, luces in ipairs({ "6", "5, 5", "5, 6, 5", "4@3", "2 7 3 4" }) do
  local ns = #T.leer_lista(luces)
  for ini = 1, 4 do for int = 1, 3 do for fin = 1, 4 do
    for _, vol in ipairs({ { 0, 0 }, { 1.5, 0 }, { 0, 2 }, { 1, 1 } }) do
      local nom = ("viga %s %d%d%d v%g,%g"):format(luces, ini, int, fin, vol[1], vol[2])
      local v = { luces = luces, ini = ini, int = int, fin = fin, vi = vol[1], vd = vol[2], w = 10 }
      local m, msg = T.generar("viga", v, PROPS)
      if m then
        n_est = n_est + 1
        local nt = ns + (vol[1] > 0 and 1 or 0) + (vol[2] > 0 and 1 or 0)
        cuenta(m, nt + 1, nt, nom)
        resolver(m, nom)
      else
        n_inest = n_inest + 1
        check(msg and msg:find("Inestable", 1, true), nom .. ": motivo " .. tostring(msg))
        -- el rechazo es real: ningun apoyo fija X, o no alcanzan los apoyos
        local fx = ini == 1 or ini == 3 or fin == 1 or fin == 3 or (ns > 1 and int > 1)
        local nuy = (ini < 4 and 1 or 0) + (fin < 4 and 1 or 0) + ns - 1
        local emp = ini == 3 or fin == 3 or (ns > 1 and int == 3)
        check(not fx or nuy == 0 or (nuy < 2 and not emp), nom .. ": rechazada sin motivo")
      end
    end
  end end end
end
check(n_est > 500 and n_inest > 20, "cobertura viga " .. n_est .. "/" .. n_inest)
do
  -- tres tramos iguales con carga uniforme: M apoyo = -wL^2/10, R = 0.4 wL y 1.1 wL
  local m = generar("viga", { luces = "3@5", ini = 1, int = 1, fin = 2, vi = 0, vd = 0, w = 10 }, "continua")
  local r = resolver(m, "continua 3")
  local _, _, M1 = E.eval(r, 1, 5)
  near(M1, -25, "M en apoyo interior 3 tramos", 1e-6)
  near(r.reac[1].ry, 20, "R extrema"); near(r.reac[2].ry, 55, "R interior")
  local s = generar("viga", { luces = "2@6", ini = 1, int = 1, fin = 2, vi = 0, vd = 0, w = 8 }, "continua 2")
  local rs = resolver(s, "continua 2")
  local _, _, M2 = E.eval(rs, 1, 6)
  near(M2, -36, "M central 2 tramos = -wL^2/8")
  simetrico(generar("viga", { luces = "4, 6, 4", ini = 2, int = 2, fin = 2, vi = 1, vd = 1, w = 3 }, "sim"),
    8, "viga simetrica")
  local c = generar("viga", { luces = "4", ini = 3, int = 1, fin = 4, vi = 0, vd = 0, w = 5 }, "voladizo")
  local rc = resolver(c, "voladizo")
  near(rc.reac[1].mz, 40, "voladizo M = wL^2/2")
  local sin_w = generar("viga", { luces = "4", ini = 1, int = 1, fin = 2, vi = 0, vd = 0, w = 0 }, "sin carga")
  eq(#sin_w.barras[1].cargas, 0, "w = 0 sin carga")
end

-- ---------------------------------------------------------------- portico
print("-- portico")
for _, vanos in ipairs({ "6", "5, 7", "3@4", "2@5" }) do
  for _, pisos in ipairs({ "3", "4, 3", "3@3", "5 3 3 3" }) do
    for base = 1, 2 do for _, w in ipairs({ 0, 12 }) do
      local nom = "portico " .. vanos .. " / " .. pisos .. " b" .. base
      local lv, lp = T.leer_lista(vanos), T.leer_lista(pisos)
      local nx, ny = #lv + 1, #lp + 1
      local m = generar("portico", { vanos = vanos, pisos = pisos, base = base, w = w }, nom)
      cuenta(m, nx * ny, (ny - 1) * (nx + nx - 1), nom)
      resolver(m, nom)
      local ancho, pal = 0, true
      for i = 1, #lv do ancho = ancho + lv[i]; if lv[i] ~= lv[#lv + 1 - i] then pal = false end end
      if pal then simetrico(m, ancho / 2, nom) end
      near(carga_total(m), w * ancho * (ny - 1), nom .. " carga total")
      for i = 1, nx do eq(m.nodos[i].apoyo.rz, base == 1, nom .. " base") end
    end end
  end
end

-- ----------------------------------------------------------------- cercha
print("-- cercha")
local TIPOS = { "Pratt", "Howe", "Warren", "Warren+m" }
local n_diag = 0
for tipo = 1, 4 do
  for cordon = 1, 2 do
    for _, n in ipairs({ 2, 3, 4, 5, 6, 8, 10, 12, 16 }) do
      for _, dim in ipairs({ { 12, 2 }, { 24, 3 }, { 6, 4 }, { 30, 1.5 } }) do
        for _, f0 in ipairs(cordon == 2 and { 0, 0.25, 0.6, 0.9, 1 } or { 0 }) do
          for carga = 1, 2 do
            local L, h = dim[1], dim[2]
            local nom = ("%s c%d n%d %gx%g h0=%g q%d"):format(TIPOS[tipo], cordon, n, L, h, f0, carga)
            local v = { tipo = tipo, cordon = cordon, luz = L, alt = h, alt0 = f0 * h, n = n, carga = carga, w = 10 }
            local m, msg = T.generar("cercha", v, PROPS)
            local debe = not ((tipo <= 2 and n % 2 ~= 0) or (tipo > 2 and cordon == 2))
            check((m ~= nil) == debe, nom .. ": " .. tostring(msg))
            if m then
              local h0 = cordon == 2 and f0 * h or h
              local nn, nb
              if tipo == 3 then nn, nb = 2 * n + 1, 4 * n - 1
              elseif tipo == 4 then nn, nb = 3 * n + 1, 6 * n - 1
              elseif cordon == 2 and h0 > 0 then nn, nb = 2 * n + 2, 4 * n + 1
              else nn, nb = 2 * n, 4 * n - 3 end
              cuenta(m, nn, nb, nom)
              local r = resolver(m, nom)
              simetrico(m, L / 2, nom)
              near(carga_total(m), 10 * L, nom .. " carga total")
              if r then
                eq(r.clasif.tipo, "isostatica", nom .. " isostatica")
                near(r.reac[1].ry, 5 * L, nom .. " reaccion", 1e-6)
                -- diagonales: inclinadas e interiores (ni cordones ni extremos inclinados)
                if tipo <= 2 then
                  for e, b in ipairs(m.barras) do
                    local a, c = m.nodos[b.ni], m.nodos[b.nj]
                    local abajo_a, abajo_c = a.y == 0, c.y == 0
                    local vertical = math.abs(a.x - c.x) < 1e-9
                    local extremo = (cordon == 1 or h0 == 0)
                      and (math.min(a.x, c.x) < 1e-9 or math.max(a.x, c.x) > L - 1e-9)
                    if abajo_a ~= abajo_c and not vertical and not extremo then
                      local N = E.eval(r, e, 0)
                      n_diag = n_diag + 1
                      if tipo == 1 then check(N > -1e-6, nom .. ": diagonal " .. e .. " en compresion " .. N)
                      else check(N < 1e-6, nom .. ": diagonal " .. e .. " en traccion " .. N) end
                    end
                  end
                end
              end
              for _, b in ipairs(m.barras) do eq(b.tipo, "cercha", nom .. " tipo") end
            end
          end
        end
      end
    end
  end
end
check(n_diag > 2000, "diagonales revisadas " .. n_diag)
do
  -- valores de libro: Pratt plana 4 paneles de 3 m, h = 2, cargas en el cordon inferior (P = 30)
  local m = generar("cercha", { tipo = 1, cordon = 1, luz = 12, alt = 2, alt0 = 0, n = 4, carga = 1, w = 10 }, "libro")
  local r = resolver(m, "libro")
  local nmax, nmin = 0, 0
  for e in ipairs(m.barras) do
    local N = E.eval(r, e, 0)
    nmax, nmin = math.max(nmax, N), math.min(nmin, N)
  end
  -- M = wx(L-x)/2: 135 en x = 3 (traccion inferior maxima) y 180 en el centro (compresion superior)
  near(nmin, -90, "cordon superior Pratt: M/h = 180/2", 1e-6)
  near(nmax, 67.5, "cordon inferior Pratt: M/h = 135/2", 1e-6)
end

-- ------------------------------------------------------------------- arco
print("-- arco")
for forma = 1, 2 do
  for _, dim in ipairs({ { 12, 3 }, { 20, 2 }, { 10, 5 }, { 8, 0.5 } }) do
    for n = 2, 16 do
      for ap = 1, 3 do
        local L, f = dim[1], dim[2]
        local nom = ("arco f%d %gx%g n%d ap%d"):format(forma, L, f, n, ap)
        local v = { forma = forma, luz = L, flecha = f, n = n, ap = ap, w = 10 }
        local m, msg = T.generar("arco", v, PROPS)
        check((m ~= nil) == not (ap == 3 and n % 2 ~= 0), nom .. ": " .. tostring(msg))
        if m then
          cuenta(m, n + 1, n, nom)
          local r = resolver(m, nom)
          simetrico(m, L / 2, nom)
          near(carga_total(m), 10 * L, nom .. " carga proyectada total = wL", 1e-6)
          if n % 2 == 0 then
            near(m.nodos[n / 2 + 1].y, f, nom .. " clave", 1e-9)
          end
          if r then
            near(r.reac[1].ry, 5 * L, nom .. " reaccion vertical", 1e-6)
            if ap == 3 then
              eq(r.clasif.tipo, "isostatica", nom .. " triarticulado isostatico")
              near(r.reac[1].rx, 10 * L * L / (8 * f), nom .. " empuje wL^2/8f", 1e-6)
              if forma == 1 then
                local mm = 0
                for e = 1, n do
                  local len = r.barras[e].L
                  local _, _, a = E.eval(r, e, 0)
                  local _, _, b = E.eval(r, e, len)
                  mm = math.max(mm, math.abs(a), math.abs(b))
                end
                check(mm < 1e-6 * 10 * L * L, nom .. ": M en nodos " .. mm)
              end
            end
          end
        end
      end
    end
  end
end
near(T.desvio({ forma = 1, luz = 12, flecha = 3, n = 8 }), 3 / 64, "desvio parabola", 1e-12)
do
  local a = T.desvio({ forma = 2, luz = 12, flecha = 3, n = 8 })
  local b = T.desvio({ forma = 2, luz = 12, flecha = 3, n = 16 })
  near(a / b, 4, "desvio circular se divide por 4", 0.05)
  local m = generar("arco", { forma = 2, luz = 10, flecha = 5, n = 6, ap = 2, w = 0 }, "semicircular")
  for _, nd in ipairs(m.nodos) do near(math.sqrt((nd.x - 5) ^ 2 + nd.y ^ 2), 5, "nodo sobre el circulo") end
end

-- ---------------------------------------------------------- entradas malas
print("-- entradas malas")
local function malo(id, v, frag)
  local m, msg = T.generar(id, v, PROPS)
  check(m == nil and type(msg) == "string" and msg:find(frag, 1, true),
    id .. ": se esperaba '" .. frag .. "', salio " .. tostring(msg))
end
malo("nada", {}, "desconocida")
malo("viga", { luces = "", w = 0 }, "al menos una")
malo("viga", { vi = -1, w = 0 }, "positivos")
malo("viga", { vd = 0.001, w = 0 }, "fuera de rango")
malo("viga", { ini = 9, w = 0 }, "opción")
malo("viga", { ini = 2, fin = 2, int = 1, w = 0 }, "fija en X")
malo("viga", { luces = "5", ini = 1, fin = 4, w = 0 }, "empotrado")
malo("viga", { w = 0 / 0 }, "carga")
malo("portico", { vanos = "x", w = 0 }, "Vanos")
malo("portico", { pisos = "3x3", w = 0 }, "Pisos")
malo("portico", { vanos = "10@3", pisos = "10@3", w = 0 }, "Demasiados nodos")
malo("cercha", { luz = 0, w = 0 }, "luz")
malo("cercha", { alt = -1, w = 0 }, "altura")
malo("cercha", { n = 1, w = 0 }, "Paneles")
malo("cercha", { n = 4.5, w = 0 }, "Paneles")
malo("cercha", { n = 18, w = 0 }, "Paneles")
malo("cercha", { n = 5, w = 0 }, "par")
malo("cercha", { cordon = 2, alt = 2, alt0 = 3, w = 0 }, "altura central")
malo("cercha", { cordon = 2, alt0 = -1, w = 0 }, "H extremos")
malo("cercha", { tipo = 3, cordon = 2, w = 0 }, "plano")
malo("arco", { flecha = 0, w = 0 }, "flecha")
malo("arco", { n = 1, w = 0 }, "Tramos")
malo("arco", { n = 17, w = 0 }, "Tramos")
malo("arco", { forma = 2, luz = 10, flecha = 6, w = 0 }, "media luz")
malo("arco", { luz = 1, flecha = 6, w = 0 }, "5 veces")
malo("arco", { n = 7, ap = 3, w = 0 }, "pares")
print("   casos resueltos: " .. casos)

-- ---------------------------------------------------------------- interfaz
print("-- interfaz")
local mock = dofile("tests/mock_nspire.lua")
local env = mock.load_app("build/app.lua")
local ED = env.require("ui.modelo_ed")
local D = env.require("ui.dialogo")
local H = env.require("ui.herramientas")
local U = env.require("ui.unidades")
local PL = env.require("ui.plantillas")
local R = env.require("ui.resultados")

local function key(k) mock.key(k) end
local function typed(s) for c in s:gmatch(".") do mock.key(c) end end
local function shown(s) mock.paint(); return (mock.has_text(s)) end
local function dentro(label)
  mock.paint()
  for _, t in ipairs(mock.screen_text()) do
    check(t.x >= 0 and t.x + t.w <= mock.W + 2 and t.y >= 0 and t.y + t.h <= mock.H + 2,
      label .. ": texto fuera de pantalla '" .. t.text .. "'")
  end
  local d = D.activo()
  if d and d.vista then
    check(d.lado and d.vis == #d.campos, label .. ": vista a la derecha y todos los campos visibles")
    local encima = false       -- solo lo pintado desde el titulo del dialogo (el resto queda tapado)
    for _, t in ipairs(mock.screen_text()) do
      if t.y == d.by + 2 and t.x == d.bx + 6 then encima = true end
      if encima and t.y >= d.by and t.y < d.by + d.bh then
        check(t.x + t.w <= d.bx + d.bw + 1, label .. ": texto sale del dialogo '" .. t.text .. "'")
        -- nada de la columna de campos invade la vista previa
        if t.x < d.bx + d.fw and t.y > d.by + 16 and t.y < d.by + d.bh - 25 then
          check(t.x + t.w <= d.bx + d.fw + 1, label .. ": campo encimado '" .. t.text .. "' " .. (t.x + t.w))
        end
      end
    end
  end
end
local function png(name)
  mock.paint()
  mock.dump_ops("build/png/" .. name .. ".json")
  check(mock.render_png(name) == 0 or mock.render_png(name) == true, "png " .. name)
end
local function menu_item(titulo, nombre)
  for _, mn in ipairs(mock.toolpalette_menu) do
    if mn[1] == titulo then
      for i = 2, #mn do if mn[i][1] == nombre then return mn[i][2] end end
    end
  end
end
local function campo(id)
  local d = D.activo()
  for i, f in ipairs(d.campos) do
    if f.id == id then d.idx = i; return f end
  end
  error("sin campo " .. id)
end
local function poner(id, s)
  local f = campo(id)
  if f.tipo == "opcion" then
    for _ = 1, #f.opciones do
      if f.opciones[f.opt] == s then return end
      key("right")
    end
    check(false, "opcion " .. s)
  else
    f.fresh = true
    typed(s)
  end
end

-- Nuevo > Plantilla
check(D.activo() and shown("Plantilla..."), "arranque ofrece Plantilla")
key("escape")
menu_item("Archivo", "Nuevo")()
check(shown("Plantilla..."), "Nuevo ofrece Plantilla")
key("3")
check(shown("Viga") and shown("Pórtico") and shown("Cercha") and shown("Arco"), "menu de plantillas")
png("pla_01_menu")
key("1")
check(D.activo() and D.activo().vista, "dialogo de viga con vista previa")
check(shown("Apoyo inicial") and shown("4 nodos, 3 barras"), "vista previa inicial")
dentro("viga")
png("pla_02_viga")
-- cambiar un campo redibuja
poner("luces", "4@3")
check(shown("5 nodos, 4 barras"), "la vista previa cambia al escribir")
poner("vi", "1.5"); poner("vd", "1")
check(shown("7 nodos, 6 barras"), "volados en la vista")
dentro("viga volados")
png("pla_03_viga_volados")
poner("luces", "3x5")
check(shown("use @"), "motivo en vez del dibujo")
dentro("viga error")
png("pla_04_viga_error")
key("enter")
check(D.activo() ~= nil and #ED.m.nodos == 0, "ENTER con error no crea")
poner("luces", "5, 6, 5, 4, 5, 6, 3")
dentro("lista larga")
poner("luces", "3@5"); poner("vi", "0"); poner("vd", "0")
key("enter")
check(D.activo() == nil, "ENTER crea")
eq(#ED.m.nodos, 4, "viga creada"); eq(#ED.m.barras, 3, "barras")
eq(H.tool, "sel", "queda en seleccionar")
check(shown("Viga creado") or shown("Viga"), "aviso")
png("pla_05_viga_creada")
H.resolver()
check(R.res ~= nil and D.activo() == nil, "resuelve sin sugerencias")
H.salir_resultados()
H.deshacer()
eq(#ED.m.nodos, 0, "deshacer quita la plantilla en un paso")
H.rehacer()

-- recuerda los valores; agregar a la derecha
menu_item("Archivo", "Plantillas...")(); key("1")
eq(campo("luces").buf, "3@5", "recuerda las luces")
poner("luces", "7"); key("escape")
menu_item("Archivo", "Plantillas...")(); key("1")
eq(campo("luces").buf, "7", "recuerda tambien al cancelar")
poner("destino", "Agregar der.")
key("enter")
eq(#ED.m.nodos, 6, "agregado a la derecha"); eq(#ED.m.barras, 4, "barras agregadas")
near(ED.m.nodos[5].x, 15 + PL.SEPARACION, "a la derecha del anterior")
eq(ED.m.barras[4].ni, 5, "indices desplazados")
H.deshacer()
eq(#ED.m.nodos, 4, "deshacer quita solo lo agregado")

-- portico, cercha, arco
PL.abrir("portico")
dentro("portico"); png("pla_06_portico")
poner("base", "Articulada"); poner("pisos", "3@3")
dentro("portico pisos"); png("pla_07_portico_pisos")
key("escape")
PL.abrir("cercha")
dentro("cercha"); png("pla_08_cercha_pratt")
poner("tipo", "Howe"); poner("cordon", "Dos aguas"); poner("carga", "Superior")
dentro("howe"); png("pla_09_cercha_howe_aguas")
poner("tipo", "Warren+mont.")
check(shown("Warren solo"), "warren a dos aguas: motivo")
dentro("warren aguas"); png("pla_10_cercha_motivo")
poner("cordon", "Plano")
dentro("warren m"); png("pla_11_cercha_warren")
key("enter")
eq(ED.m.barras[1].tipo, "cercha", "cercha creada"); eq(ED.props.tipo, "cercha", "modo cercha")
PL.abrir("arco")
dentro("arco"); png("pla_12_arco")
poner("forma", "Circular"); poner("ap", "Triarticulado"); poner("n", "12")
check(shown("Poligonal"), "dice que es poligonal")
dentro("arco circular"); png("pla_13_arco_circular")
key("enter")
eq(#ED.m.barras, 12, "arco creado"); check(ED.m.barras[6].rot_j, "rotula en la clave")
eq(ED.props.tipo, "portico", "modo marco")
H.resolver()
check(R.res ~= nil and D.activo() == nil, "arco resuelve")
H.salir_resultados()

-- tope de nodos
local antes = #ED.m.nodos
PL.abrir("portico")
poner("vanos", "4@3"); poner("pisos", "4@3")
check(shown("Más de 20"), "la vista avisa")
dentro("tope")
png("pla_14_tope_vista")
key("enter")
check(D.activo() and shown("Modelo grande"), "avisa antes de crear")
eq(#ED.m.nodos, antes, "aun no crea")
png("pla_15_tope_aviso")
key("2")
check(D.activo() and D.activo().vista, "Volver regresa al dialogo")
eq(campo("vanos").buf, "4@3", "con lo escrito")
key("enter"); key("escape")
check(D.activo() and D.activo().vista, "ESC en el aviso regresa")
key("enter"); key("1")
eq(#ED.m.nodos, 25, "crea de todos modos")
eq(D.activo(), nil, "sin dialogos")
H.deshacer()
eq(#ED.m.nodos, antes, "deshacer")

-- raton: opcion, fila y botones
PL.abrir("viga")
local d = D.activo()
mock.click(d.bx + d.fw - 20, d.by + 17 + 1 * d.rh + 5)
eq(d.idx, 2, "clic elige fila"); eq(d.campos[2].opt, 2, "clic cambia la opcion")
mock.click(d.bx + d.bw - 40, d.by + d.bh - 12)
eq(D.activo(), nil, "clic en Cancelar")

-- unidades: la carga se recuerda en unidades internas
PL.memoria = PL.memoria
H.set_unidades("tf-m")
PL.memoria.viga = nil
PL.abrir("viga")
check(shown("w tf/m"), "etiqueta con unidades")
eq(campo("w").buf, "1", "carga por omision en tf/m")
dentro("tf"); png("pla_16_viga_tf")
key("enter")
near(ED.m.barras[1].cargas[1].w1, -U.TF, "1 tf/m en kN/m", 1e-6)
H.set_unidades("N-m")
PL.abrir("viga")
near(D.parse_num(campo("w").buf), 9806.65, "recordada y convertida a N/m", 0.1)
dentro("N-m"); key("escape")
H.set_unidades("kN-m")

-- texto largo sigue editable
menu_item("Archivo", "Plantillas...")(); key("1")
poner("luces", "1,2,3,4,5,6,7,8,9,1,2,3")
eq(#campo("luces").buf, 23, "la lista admite mas de 14 caracteres")
dentro("texto largo")
key("escape")

print(("== test_plantillas: %d comprobaciones, %d fallo(s)"):format(checks, fails))
os.exit(fails == 0 and 0 or 1)
