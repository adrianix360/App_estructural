-- tests/test_seccion.lua: esfuerzos en una seccion (metodos/seccion.lua, docs/memoria.md §26).
-- Desde la raiz:  LUA_PATH="./?.lua;./tests/?.lua;./src/?.lua" lua5.1 tests/test_seccion.lua
local S = require("core.solver")
local E = require("core.esfuerzos")
local P = require("core.poly")
local R = require("metodos.seccion")
local CN = require("casos_nudos")
local CC = require("casos_cercha")
local abs, max, min = math.abs, math.max, math.min
local total, fallos = 0, 0
local function cierto(nombre, cond, detalle)
  total = total + 1
  if not cond then
    fallos = fallos + 1
    if fallos <= 60 then print("  FALLA " .. nombre .. (detalle and (" (" .. tostring(detalle) .. ")") or "")) end
  end
end
local function igual(nombre, v, e) cierto(nombre, v == e, "obtenido " .. tostring(v) .. " esperado " .. tostring(e)) end
local function cerca(nombre, v, e, tol, esc)
  cierto(nombre, type(v) == "number" and abs(v - e) <= (tol or 1e-7) * max(abs(e), esc or 1),
    "obtenido " .. tostring(v) .. " esperado " .. tostring(e))
end
local U1, UN = CN.U1, CN.UN

---------------------------------------------------------------------- modelos
local N, B, FIJO, ART, ROD = CN.N, CN.B, CN.FIJO, CN.ART, CN.ROD
local function M(nodos, barras) return { nodos = nodos, barras = barras } end
local function w(a, b, w1, w2, dir) return { t = "w", a = a, b = b, w1 = w1, w2 = w2, dir = dir } end
local function todas() -- todos los tipos y direcciones (L = 6)
  return { w(1, 4.5, -5, -18), w(0.5, 5, 7, -9, "GX"), w(2, 6, 3, 3, "L"), w(0, 3.5, 2, 8, "LX"),
    { t = "P", a = 2, p = -20 }, { t = "P", a = 4, p = 12, dir = "GX" }, { t = "P", a = 2.5, p = 9, dir = "L" },
    { t = "P", a = 3, p = -6, dir = "LX" }, { t = "M", a = 2, m = 12 }, { t = "M", a = 5, m = -8 },
    { t = "T", du = 20, dg = 15, h = 0.3 } }
end
local propios = {
  recta = M({ N(0, 0, ART), N(6, 0, ROD) }, { B(1, 2, { cargas = todas() }) }),
  al_reves = M({ N(6, 0, ROD), N(0, 0, ART) }, { B(1, 2, { cargas = todas() }) }),
  inclinada = M({ N(0, 0, FIJO), N(3.6, 4.8, ROD) }, { B(1, 2, { cargas = todas() }) }),
  inclinada_reves = M({ N(3.6, 4.8, FIJO), N(0, 0, FIJO) }, { B(1, 2, { cargas = todas() }) }),
  vertical = M({ N(0, 0, FIJO), N(0, 6) }, { B(1, 2, { cargas = todas() }) }),
  vertical_abajo = M({ N(0, 6, FIJO), N(0, 0) }, { B(1, 2, { cargas = todas() }) }),
  extremos = M({ N(0, 0, FIJO), N(6, 0, FIJO) }, { B(1, 2, { cargas = { { t = "P", a = 0, p = -10 },
    { t = "P", a = 6, p = -7 }, { t = "M", a = 0, m = 9 }, { t = "M", a = 6, m = -6 } } }) }),
  libre = M({ N(0, 0, FIJO), N(6, 0) }, { B(1, 2) }),
}
local casos, orden = {}, {}
for _, g in ipairs({ { "n ", CN.casos }, { "c ", CC.casos }, { "p ", propios } }) do
  for k, m in pairs(g[2]) do casos[g[1] .. k] = m; orden[#orden + 1] = g[1] .. k end
end
table.sort(orden)

local function foto(v)
  if type(v) ~= "table" then return type(v) .. ":" .. tostring(v) end
  local ks = {}
  for k in pairs(v) do ks[#ks + 1] = k end
  table.sort(ks, function(a, b) return tostring(a) < tostring(b) end)
  local t = {}
  for i, k in ipairs(ks) do t[i] = tostring(k) .. "=" .. foto(v[k]) end
  return "{" .. table.concat(t, ",") .. "}"
end

---------------------------------------------------------------------- esquema
local function texto_ok(nombre, s)
  local bien = type(s) == "string" and s ~= ""
  if bien and s ~= "-" then
    local l = " " .. s:lower() .. " "
    bien = not (l:find("[^%a]nan[^%a]") or l:find("[^%a]inf[^%a]") or l:find("%-0[^%.%de]")
      or l:find("%-0$") or l:find("−0[^%.%d]") or l:find("?", 1, true) and not l:find("¿"))
  end
  cierto(nombre .. ": texto valido", bien, s)
  cierto(nombre .. ": sin combinados", not tostring(s):find("\204[\128-\191]")
    and not tostring(s):find("\205[\128-\175]"), s)
end
local function esquema(nombre, Bl)
  cierto(nombre .. ": hay bloques", type(Bl) == "table" and #Bl > 0)
  for _, b in ipairs(Bl) do
    if b.t == "h" or b.t == "p" or b.t == "ec" or b.t == "ok" or b.t == "mal" then
      texto_ok(nombre, b.s)
    elseif b.t == "tab" then
      cierto(nombre .. ": columnas", #b.cab >= 1 and #b.cab <= 6)
      for _, c in ipairs(b.cab) do texto_ok(nombre, c) end
      for _, f in ipairs(b.filas) do
        igual(nombre .. ": largo de fila", #f, #b.cab)
        for _, c in ipairs(f) do texto_ok(nombre, c) end
      end
    else
      cierto(nombre .. ": tipo de bloque", false, b.t)
    end
  end
end
local TITULOS = { "Datos", "Fuerzas en el extremo i", "Corte por la izquierda", "Corte por la derecha",
  "Resultado", "Comprobación" }
local function documento(nombre, m, res, u, op)
  local d = R.generar(m, res, u or U1, op)
  local t = {}
  igual(nombre .. ": capitulos", #d.caps, 6)
  for i, c in ipairs(d.caps) do
    igual(nombre .. ": titulo", c.titulo, TITULOS[i])
    local ok, Bl = pcall(c.bloques)
    cierto(nombre .. " " .. c.titulo .. ": se compone", ok, Bl)
    if ok then
      esquema(nombre .. " " .. c.titulo, Bl)
      t[c.titulo] = Bl
    end
  end
  return t, d
end
local function texto(Bl)
  local t = {}
  for _, b in ipairs(Bl) do
    if b.s then t[#t + 1] = b.s end
    if b.t == "tab" then for _, f in ipairs(b.filas) do t[#t + 1] = table.concat(f, " | ") end end
  end
  return table.concat(t, "\n")
end
local function hay(Bl, tipo) for _, b in ipairs(Bl) do if b.t == tipo then return b end end end
local function opcion(l, id) for _, o in ipairs(l) do if o.id == id then return o end end end

---------------------------------------------------------------------- referencia propia
-- Equilibrio del trozo izquierdo sumando las cargas del modelo por integracion propia (sin
-- core.elemento). incl: incluye lo que actua justo en x.
local function referencia(m, res, e, x, incl)
  local rb, b = res.barras[e], m.barras[e]
  local ni, nj = m.nodos[b.ni], m.nodos[b.nj]
  local L = math.sqrt((nj.x - ni.x) ^ 2 + (nj.y - ni.y) ^ 2)
  local c, s = (nj.x - ni.x) / L, (nj.y - ni.y) / L
  local function comp(dir)
    if dir == "GX" then return c, -s elseif dir == "L" then return 0, 1 elseif dir == "LX" then return 1, 0 end
    return s, c
  end
  local tol = 1e-9 * L
  local sx, sy, sm = rb.fl[1], rb.fl[2], rb.fl[3] - x * rb.fl[2]
  for _, q in ipairs(b.cargas or {}) do
    local a = max(0, min(L, q.a or 0))
    local dentro = a < x - tol or (incl and a <= x + tol)
    if q.t == "P" and dentro then
      local kx, ky = comp(q.dir)
      sx, sy, sm = sx + q.p * kx, sy + q.p * ky, sm - (x - a) * q.p * ky
    elseif q.t == "M" and dentro then
      sm = sm + q.m
    elseif q.t == "w" then
      local bb = max(0, min(L, q.b or L))
      local u1 = min(bb, x)
      if u1 > a then
        local kx, ky = comp(q.dir)
        local n, h = 4, (u1 - a) / 4 -- Simpson: exacto para w lineal (momento cuadratico)
        for i = 0, n do
          local sp = a + i * h
          local peso = (i == 0 or i == n) and 1 or (i % 2 == 1 and 4 or 2)
          local q1 = (q.w1 + ((q.w2 or q.w1) - q.w1) * (sp - a) / (bb - a)) * peso * h / 3
          sx, sy, sm = sx + q1 * kx, sy + q1 * ky, sm - (x - sp) * q1 * ky
        end
      end
    end
  end
  return -sx, sy, -sm
end

-- tablas "Fuerza" de un capitulo de corte
local function tablas(Bl)
  local t = {}
  for _, b in ipairs(Bl) do if b.t == "tab" and b.cab[1] == "Fuerza" then t[#t + 1] = b end end
  return t
end
local function valor(Bl, letra)
  local t = {}
  for _, b in ipairs(Bl) do
    local v = b.t == "ec" and b.s:match("^" .. letra .. " = (%S+) ")
    if v then t[#t + 1] = tonumber(v) end
  end
  return t
end
-- suma a mano lo que muestra la tabla y despeja N, V, M
local function sumar(nombre, tab, izq, esc, escm)
  local sx, sy, sm = 0, 0, 0
  for _, f in ipairs(tab.filas) do
    local m = assert(tonumber(f[5]))
    if f[2] ~= "-" then
      local fx, fy, d = tonumber(f[2]), tonumber(f[3]), tonumber(f[4])
      sx, sy = sx + fx, sy + fy
      cerca(nombre .. " M = d·Fy (" .. f[1] .. ")", m, d * fy, 2e-4, escm)
      cierto(nombre .. " lado del brazo", izq and d <= 1e-9 or d >= -1e-9, f[1] .. " d=" .. d)
    end
    sm = sm + m
  end
  if izq then return -sx, sy, -sm end
  return sx, -sy, sm
end

---------------------------------------------------------------------- todo
local cortes, documentos = 0, 0
for _, nombre in ipairs(orden) do
  local m = casos[nombre]
  local antes = foto(m)
  local res, err = S.resolver(m)
  cierto(nombre .. ": resuelve", res ~= nil, err and err.msg)
  if res then
    cierto(nombre .. ": aplica", R.aplica(m, res))
    for e, b in ipairs(m.barras) do
      local rb = res.barras[e]
      local L = rb.L
      local xs, vistos = {}, {}
      local function mete(x)
        x = max(0, min(L, x))
        if not vistos[x] then vistos[x] = true; xs[#xs + 1] = x end
      end
      mete(0); mete(L); mete(L / 2); mete(0.137 * L); mete(0.731 * L)
      for _, q in ipairs(b.cargas or {}) do
        if q.t ~= "T" then mete(q.a or 0) end
        if q.t == "w" then
          local a, bb = q.a or 0, q.b or L
          mete(bb); mete(a + 0.3 * (bb - a)); mete(a + 0.8 * (bb - a))
        end
      end
      for _, x in ipairs(xs) do
        local op = { barra = { e }, x = { x } }
        local C = R.base.calcular(m, res, U1, op)
        local n = nombre .. " b" .. e .. " x=" .. x
        igual(n .. ": sin avisos", #C.avisos, 0)
        cerca(n .. ": x", C.x, x, 1e-6)
        local esc, escm = C.esc, C.esc * L
        for _, lado in ipairs(C.lados) do
          cortes = cortes + 1
          local incl = lado == "despues"
          local _, Ni, Vi, Mi = R.base.corte(C, "i", lado)
          local _, Nd, Vd, Md = R.base.corte(C, "d", lado)
          local Nr, Vr, Mr = referencia(m, res, e, x, incl)
          cerca(n .. " N izq/ref", Ni, Nr, 1e-7, esc); cerca(n .. " V izq/ref", Vi, Vr, 1e-7, esc)
          cerca(n .. " M izq/ref", Mi, Mr, 1e-7, escm)
          cerca(n .. " N izq/der", Nd, Ni, 1e-6, esc); cerca(n .. " V izq/der", Vd, Vi, 1e-6, esc)
          cerca(n .. " M izq/der", Md, Mi, 1e-6, escm)
          local Ng, Vg, Mg = R.base.diagrama(C, lado)
          cerca(n .. " N diag", Ni, Ng, 1e-6, esc); cerca(n .. " V diag", Vi, Vg, 1e-6, esc)
          cerca(n .. " M diag", Mi, Mg, 1e-6, escm)
          -- core.esfuerzos directo: en x (lado derecho) y muy cerca a cada lado
          if incl and not (C.salto and x >= L - C.tol) then
            local a, b2, c = E.eval(res, e, C.x)
            cerca(n .. " N core", Ni, a, 1e-6, esc); cerca(n .. " V core", Vi, b2, 1e-6, esc)
            cerca(n .. " M core", Mi, c, 1e-6, escm)
          end
          local xx = C.x + (incl and 1 or -1) * 1e-7 * L
          if xx > 0 and xx < L then
            local a, b2, c = E.eval(res, e, xx)
            cerca(n .. " N cerca", Ni, a, 1e-4, esc); cerca(n .. " V cerca", Vi, b2, 1e-4, esc)
            cerca(n .. " M cerca", Mi, c, 1e-4, escm)
          end
        end
        -- documento completo en una muestra (todos los x en los modelos propios)
        if nombre:sub(1, 2) == "p " or x == 0 or x == L or e == 1 then
          documentos = documentos + 1
          local u = documentos % 3 == 0 and UN or U1
          local t = documento(n, m, res, u, op)
          cierto(n .. ": comprobacion ok", hay(t["Comprobación"], "ok") and not hay(t["Comprobación"], "mal"))
          for _, lado in ipairs({ "i", "d" }) do
            local cap = t[lado == "i" and "Corte por la izquierda" or "Corte por la derecha"]
            local tt = tablas(cap)
            igual(n .. ": una tabla por lado", #tt, #C.lados)
            local vN, vV, vM = valor(cap, "N"), valor(cap, "V"), valor(cap, "M")
            for k, tab in ipairs(tt) do
              local f = u.F
              local Nr, Vr, Mr = referencia(m, res, e, x, C.lados[k] == "despues")
              local Ns, Vs, Ms = sumar(n .. " " .. lado, tab, lado == "i", esc * f, escm * f)
              cerca(n .. " tabla N " .. lado, Ns, Nr * f, 3e-4, esc * f)
              cerca(n .. " tabla V " .. lado, Vs, Vr * f, 3e-4, esc * f)
              cerca(n .. " tabla M " .. lado, Ms, Mr * f, 3e-4, escm * f)
              cerca(n .. " texto N " .. lado, vN[k], Nr * f, 3e-4, esc * f)
              cerca(n .. " texto V " .. lado, vV[k], Vr * f, 3e-4, esc * f)
              cerca(n .. " texto M " .. lado, vM[k], Mr * f, 3e-4, escm * f)
            end
          end
        end
      end
    end
    documento(nombre .. " auto", m, res, U1)
    documento(nombre .. " auto N", m, res, UN)
    igual(nombre .. ": modelo intacto", foto(m), antes)
  end
end
print("   cortes contrastados: " .. cortes .. ", documentos: " .. documentos)

---------------------------------------------------------------------- casos de libro
do -- viga simple L = 8: puntual de 40 en x = 2 y repartida de 10 de 4 a 8
  local m = M({ N(0, 0, ART), N(8, 0, ROD) }, { B(1, 2, { cargas = { { t = "P", a = 2, p = -40 }, w(4, 8, -10, -10) } }) })
  local res = assert(S.resolver(m))
  local ra = 40 * 6 / 8 + 40 * 2 / 8 -- 40
  local C = R.base.calcular(m, res, U1, { x = { 6 } })
  local _, Nv, V, Mv = R.base.corte(C, "i", "despues")
  cerca("libro N", Nv, 0, 1e-9); cerca("libro V", V, ra - 40 - 20, 1e-9)
  cerca("libro M", Mv, ra * 6 - 40 * 4 - 20 * 1, 1e-9)
  local t = documento("libro", m, res, U1, { x = { 6 } })
  local s = texto(t["Corte por la izquierda"])
  cierto("libro: resultante parcial", s:find("R = ((-10) + (-10))/2·2 = -20 kN", 1, true), s)
  cierto("libro: brazo", s:find("a 1 m del corte", 1, true), s)
  cierto("libro: parte", s:find("solo la parte", 1, true))
  cierto("libro: traccion abajo", texto(t["Resultado"]):find("cara inferior", 1, true))
  -- automatica: |M| maximo = 80 en todo [2, 4] (V = 0): se toma el primero
  C = R.base.calcular(m, res, U1)
  cerca("x automatica", C.x, 2, 1e-9)
  local _, _, _, ma = R.base.corte(C, "i", "despues")
  cerca("M automatica", ma, 80, 1e-9)
  cierto("auto en la carga: salto", C.salto)
  -- en la carga puntual: antes y despues
  C = R.base.calcular(m, res, U1, { x = { 2 + 1e-9 } })
  igual("pegado a la carga", C.x, 2)
  igual("dos lados", #C.lados, 2)
  local _, _, va = R.base.corte(C, "i", "antes")
  local _, _, vd = R.base.corte(C, "i", "despues")
  cerca("V antes", va, 40, 1e-9); cerca("V despues", vd, 0, 1e-9)
  t = documento("salto", m, res, U1, { x = { 2 } })
  cierto("salto: antes", texto(t["Resultado"]):find("Justo antes de x = 2 m", 1, true))
  cierto("salto: despues", texto(t["Resultado"]):find("Justo después de x = 2 m", 1, true))
  -- kN y N
  local a = documento("kN", m, res, U1, { x = { 6 } })
  local b = documento("N", m, res, UN, { x = { 6 } })
  cierto("kN: V", texto(a["Resultado"]):find("V = -20 kN", 1, true), texto(a["Resultado"]))
  cierto("N: V", texto(b["Resultado"]):find("V = -20000 N", 1, true), texto(b["Resultado"]))
  cierto("N: M", texto(b["Resultado"]):find("M = 60000 N·m", 1, true))
  cierto("kN: w", texto(a["Corte por la derecha"]):find("kN/m", 1, true))
  cierto("MPa igual", texto(a["Resultado"]):match("σ = [^\n]- MPa") == texto(b["Resultado"]):match("σ = [^\n]- MPa"))
end

do -- trapecio que cambia de signo: la resultante nula no rompe el brazo
  local m = M({ N(0, 0, FIJO), N(6, 0) }, { B(1, 2, { cargas = { w(0, 6, -12, 12) } }) })
  local res = assert(S.resolver(m))
  local t = documento("signo", m, res, U1, { x = { 0 } })
  igual("dos triangulos", #tablas(t["Corte por la derecha"])[1].filas, 4)
  cierto("signo: comprobacion", hay(t["Comprobación"], "ok"))
end

do -- cercha: x automatica a la mitad; barra y sigma
  local m = CC.casos.pratt
  local res = assert(S.resolver(m))
  local C = R.base.calcular(m, res, U1)
  cerca("cercha x = L/2", C.x, C.L / 2, 1e-12)
  local nmax = 0
  for _, rb in ipairs(res.barras) do nmax = max(nmax, abs(rb.fl[4])) end
  cerca("cercha barra con mayor |N|", abs(C.rb.fl[4]), nmax, 1e-9)
  local t = documento("cercha", m, res, U1)
  local Nv = C.rb.fl[4]
  cierto("cercha sigma", texto(t["Resultado"]):find(Nv > 0 and "Tracción" or "Compresión", 1, true))
end

---------------------------------------------------------------------- opciones y avisos
do
  local m = casos["p recta"]
  local res = assert(S.resolver(m))
  local l = R.opciones(m, res, nil, U1)
  igual("opciones", #l, 2)
  igual("barra", opcion(l, "barra").sel[1], 1)
  local o = opcion(l, "x")
  igual("x numerica", o.tipo, "num"); igual("x unidad", o.unidad, "m"); igual("x min", o.min, 0)
  cerca("x max", o.max, 6)
  local auto = o.valor
  for _, caso in ipairs({ { barra = { 9 } }, { barra = { 0 } }, { barra = { 1.5 } }, { barra = { 1, 1 } },
      { barra = { "a" } }, { x = { -0.1 } }, { x = { 6.1 } }, { x = { "a" } }, { x = { 1, 2 } },
      { x = { 0 / 0 } }, { x = { 1 / 0 } } }) do
    local C = R.base.calcular(m, res, U1, caso)
    igual("invalido: un aviso", #C.avisos, 1)
    cerca("invalido: x automatica", C.x, auto)
    local t = documento("invalido", m, res, U1, caso)
    cierto("invalido: bloque mal", hay(t["Datos"], "mal"))
  end
  local previo, llamadas = S.resolver, 0
  S.resolver = function(...) llamadas = llamadas + 1; return previo(...) end
  documento("sin resolver", m, res, U1)
  S.resolver = previo
  igual("no vuelve a resolver", llamadas, 0)
  cierto("sin res no aplica", R.aplica(m, nil) == false)
  igual("sin opciones", #R.opciones(m, nil, nil, U1), 0)
  -- barra sin esfuerzos: M = 0, x a la mitad
  res = assert(S.resolver(propios.libre))
  local C = R.base.calcular(propios.libre, res, U1)
  cerca("sin M: L/2", C.x, 3)
  local t = documento("libre", propios.libre, res, U1)
  cierto("libre: sin momento", texto(t["Resultado"]):find("Sin momento", 1, true))
end

print(string.format("== test_seccion: %d comprobaciones, %d fallo(s)", total, fallos))
os.exit(fallos == 0 and 0 or 1)
