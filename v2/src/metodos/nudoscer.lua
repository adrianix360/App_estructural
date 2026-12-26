-- metodos/nudoscer.lua: memoria del metodo de los nudos en cerchas (docs/memoria.md §1, §2, §5 y §16).
-- El calculo es de metodos/cercha.lua (equilibrio de cada nudo); res solo sirve para comparar.
local C = require("metodos.cercha")
local F = require("metodos.fuerzas")

local Fb = F.base
local num, par, limpio = Fb.num, Fb.par, Fb.limpio
local add, H, Pf, Ec, Tab = Fb.add, Fb.H, Fb.Pf, Fb.Ec, Fb.Tab

local abs, max = math.abs, math.max
local concat = table.concat

local R = { id = "nudoscer", nombre = "Método de los nudos" }
R.cortante = "nulo"

local MAX_SIS = 12

R.aplica = C.aplica

-- nudos por los que se puede empezar
local function iniciales(cer)
  local Rg = {}
  local q = C.reacciones(cer)
  if q then for a = 1, #q do Rg[a] = q[a] end end
  return C.elegibles(cer, {}, Rg)
end

function R.opciones(modelo, res, op)
  if not R.aplica(modelo, res) then return {} end
  local cer = C.preparar(modelo, res, { F = 1 })
  local l = iniciales(cer)
  if #l == 0 then return {} end
  local items = {}
  for k, n in ipairs(l) do items[k] = "Nudo " .. n end
  local sel = op and op.inicio and l[op.inicio[1]] and op.inicio[1] or 1
  return { { id = "inicio", titulo = "Nudo inicial", items = items, n = 1, sel = { sel } } }
end

---------------------------------------------------------------------- barras cero
local REGLA = {
  "nudo sin carga con una sola barra",
  "nudo sin carga con 2 barras no colineales",
  "nudo sin carga con 3 barras, 2 colineales",
}

local function cap_cero(X)
  local cer, B = X.cer, {}
  Pf(B, "Reglas (nudo sin carga ni apoyo):")
  Pf(B, "1) Con 2 barras no colineales, las dos son de fuerza cero.")
  Pf(B, "2) Con 3 barras y 2 colineales, la tercera es de fuerza cero.")
  Pf(B, "Las barras ya anuladas dejan de contar.")
  local l = C.barras_cero(cer)
  if #l == 0 then
    Pf(B, "Con estas reglas no hay barras de fuerza cero.")
    return B
  end
  local axial = false
  for _, x in ipairs(l) do
    local b = cer.barras[x.barra]
    Ec(B, "N" .. b.id .. " = 0")
    Pf(B, "Nudo " .. x.nodo .. ": " .. REGLA[x.regla] .. ".")
    axial = axial or b.di ~= 0 or b.dj ~= 0
  end
  if axial then Pf(B, "Con carga axial propia es 0 la parte nodal; ver Resumen.") end
  return B
end

---------------------------------------------------------------------- un nudo
local NOMF = { "ΣFx", "ΣFy" }

local function resultado(B, cer, f, v)
  local u = cer.u
  if f.tipo == "R" then
    Ec(B, C.sim(cer, f) .. " = " .. C.valor(cer, v) .. " " .. u.uF)
    return
  end
  local t = C.tc(cer, v)
  Ec(B, C.sim(cer, f) .. " = " .. C.valor(cer, v) .. " " .. u.uF
    .. (t == "T" and " (T)" or t == "C" and " (C)" or ""))
end

local function cap_nudo(X, k)
  local cer, paso, B = X.cer, X.pasos[k], {}
  local u, n = cer.u, paso.nodo
  if k == 1 then
    if X.aviso then add(B, "mal", X.aviso) end
    Pf(B, "Barras desconocidas a tracción: tiran del nudo hacia el otro extremo. + tracción, − compresión.")
  end
  local nuevo = {}
  for _, f in ipairs(paso.incog) do nuevo[f.tipo .. f.i] = true end
  -- valores conocidos antes de este nudo
  local antes = {}
  if X.global then for a = 1, #cer.apoyos do antes["R" .. a] = X.R[a] end end
  for j = 1, k - 1 do
    for e, v in pairs(X.pasos[j].N) do antes["N" .. e] = v end
    for a, v in pairs(X.pasos[j].reac) do antes["R" .. a] = v end
  end
  local fz = C.fuerzas_nudo(cer, n)
  local nd = cer.nodos[n]
  H(B, "Fuerzas en el nudo " .. n)
  if nd.px ~= 0 or nd.py ~= 0 then
    Ec(B, "Carga: Fx = " .. num(nd.px * u.F) .. " " .. u.uF .. ", Fy = " .. num(nd.py * u.F) .. " " .. u.uF)
  end
  local filas = {}
  for _, f in ipairs(fz) do
    local v = antes[f.tipo .. f.i]
    filas[#filas + 1] = { C.sim(cer, f), v and C.valor(cer, v) or "?",
      "(" .. num(limpio(f.cx, 1)) .. ", " .. num(limpio(f.cy, 1)) .. ")" }
  end
  Tab(B, { "Fuerza", "Valor [" .. u.uF .. "]", "(cos, sen)" }, filas)

  H(B, "Equilibrio")
  Pf(B, #paso.incog == 1 and "1 incógnita." or "2 incógnitas no colineales.")
  for d = 1, 2 do
    local carga = d == 1 and nd.px or nd.py
    local sust, red, cte = {}, {}, carga
    local hay_conocida = false
    for _, f in ipairs(fz) do
      local c = limpio(d == 1 and f.cx or f.cy, 1)
      if c ~= 0 then
        local key = f.tipo .. f.i
        if nuevo[key] then
          sust[#sust + 1] = { c, C.sim(cer, f) }
          red[#red + 1] = { c, C.sim(cer, f) }
        else
          local v = limpio(antes[key], cer.esc)
          cte = cte + c * v
          if v ~= 0 then
            hay_conocida = true
            sust[#sust + 1] = { c, par(v * u.F) }
          end
        end
      end
    end
    cte = limpio(cte, 100 * cer.esc)
    if carga ~= 0 then sust[#sust + 1] = { carga * u.F } end
    red[#red + 1] = { cte * u.F }
    Ec(B, NOMF[d] .. ": " .. C.ecuacion(sust))
    if hay_conocida then Ec(B, "→ " .. C.ecuacion(red)) end
  end
  H(B, "Resultado")
  for _, f in ipairs(paso.incog) do
    local v
    if f.tipo == "N" then v = paso.N[f.i] else v = paso.reac[f.i] end
    resultado(B, cer, f, v)
  end
  if #paso.incog == 1 then Pf(B, "La otra ecuación sirve de comprobación.") end
  return B
end

---------------------------------------------------------------------- sistema
local function cap_sistema(X)
  local cer, sis, B = X.cer, X.sis, {}
  local u = cer.u
  if #X.pasos == 0 and X.aviso then add(B, "mal", X.aviso) end
  Pf(B, "Ningún nudo tiene 1 o 2 incógnitas no colineales: cercha compuesta o compleja.")
  Pf(B, "Se plantea a la vez el equilibrio de los nudos que faltan: " .. concat(X.quedan, ", ") .. ".")
  local n = #sis.inc
  Ec(B, "incógnitas = " .. n)
  H(B, "Ecuaciones (una por incógnita)")
  for i, fila in ipairs(sis.filas) do
    local t = {}
    for j, f in ipairs(sis.inc) do
      t[#t + 1] = { limpio(sis.A[i][j], 1), C.sim(cer, f) }
    end
    t[#t + 1] = { limpio(-sis.b[i], 100 * cer.esc) * u.F }
    Pf(B, "Nudo " .. fila.nodo .. ", " .. NOMF[fila.k])
    Ec(B, C.ecuacion(t))
  end
  H(B, "Solución")
  for j, f in ipairs(sis.inc) do resultado(B, cer, f, sis.x[j]) end
  if n <= MAX_SIS then Pf(B, "Se puede comprobar con el CAS (tecla x).") end
  return B
end

---------------------------------------------------------------------- resumen
local function cap_resumen(X)
  local cer, B = X.cer, {}
  C.tabla_barras(B, cer, X.N)
  H(B, "Reacciones")
  local filas = {}
  for a, ap in ipairs(cer.apoyos) do filas[a] = { ap.sim, C.valor(cer, X.R[a]) } end
  Tab(B, { "Reacción", "Valor [" .. cer.u.uF .. "]" }, filas)
  return B
end

---------------------------------------------------------------------- comprobacion
local function cap_comprob(X)
  local cer, res, B = X.cer, X.res, {}
  local u = cer.u
  local tol = 1e-6 * cer.esc
  H(B, "Equilibrio de todos los nudos")
  Pf(B, "Sobran ecuaciones (las que no se usaron); deben cumplirse solas.")
  local filas, bien = {}, true
  for n = 1, #cer.nodos do
    local sx, sy = C.residuo(cer, n, X.N, X.R)
    if abs(sx) > tol or abs(sy) > tol then bien = false end
    filas[n] = { tostring(n), num(abs(sx) <= tol and 0 or sx * u.F), num(abs(sy) <= tol and 0 or sy * u.F) }
  end
  Tab(B, { "Nudo", "ΣFx [" .. u.uF .. "]", "ΣFy [" .. u.uF .. "]" }, filas)
  add(B, bien and "ok" or "mal", bien and "Todos los nudos están en equilibrio." or "Hay nudos sin equilibrio.")

  H(B, "Contra rigidez")
  filas, bien = {}, true
  local tope = 1e-5 * cer.esc
  for e, b in ipairs(cer.barras) do
    local rb = res.barras[b.id]
    local ni, nj = C.extremos(cer, e, X.N)
    local ri, rj = limpio(-rb.fl[1], cer.esc), limpio(rb.fl[4], cer.esc)
    local t = 1e-5 * max(cer.esc, abs(ri), abs(rj))
    if abs(ni - ri) > t or abs(nj - rj) > t then bien = false end
    filas[e] = { tostring(b.id), C.valor(cer, ni), num(abs(ri) <= tope and 0 or ri * u.F) }
  end
  Tab(B, { "Barra", "N nudos", "N rigidez" }, filas)
  for a, ap in ipairs(cer.apoyos) do
    local r = res.reac[ap.nodo]
    local v = r and (ap.dir == 1 and r.rx or r.ry) or 0
    if abs(X.R[a] - v) > 1e-5 * max(cer.esc, abs(v)) then bien = false end
  end
  add(B, bien and "ok" or "mal", bien and "N y reacciones coinciden con rigidez."
    or "No coinciden con rigidez.")
  return B
end

---------------------------------------------------------------------- API
function R.generar(modelo, res, u, op)
  local cer = C.preparar(modelo, res, u)
  local X = { cer = cer, res = res, global = C.reacciones(cer) ~= nil }
  local inicio
  local sel = op and op.inicio
  if sel and #sel > 0 then
    inicio = #sel == 1 and iniciales(cer)[sel[1]] or nil
    if not inicio then X.aviso = "El nudo elegido no sirve. Se usa el automático." end
  end
  X.pasos, X.quedan, X.N, X.R = C.progresivo(cer, { inicio = inicio })
  if #X.quedan > 0 then
    X.sis = assert(C.restante(cer, X.N, X.R), "sistema de nudos singular")
  end

  local caps = {}
  local function cap(titulo, fn, arg)
    caps[#caps + 1] = { titulo = titulo, bloques = function() return fn(X, arg) end }
  end
  cap("Datos", function() return C.cap_datos(cer) end)
  cap("Reacciones", function() return C.cap_reacciones(cer) end)
  cap("Barras de fuerza cero", cap_cero)
  for k, p in ipairs(X.pasos) do cap("Nudo " .. p.nodo, cap_nudo, k) end
  if X.sis then cap("Nudos restantes", cap_sistema) end
  cap("Resumen", cap_resumen)
  cap("Comprobación", cap_comprob)

  local doc = { metodo = R.nombre, caps = caps }
  local sis = X.sis
  if sis and #sis.inc >= 1 and #sis.inc <= MAX_SIS then
    doc.sistema = function()
      local A, b, x, etq, clase = {}, {}, {}, {}, {}
      for i = 1, #sis.inc do
        A[i] = {}
        for j = 1, #sis.inc do A[i][j] = sis.A[i][j] end
        b[i], x[i] = sis.b[i], sis.x[i]
        etq[i] = C.sim(cer, sis.inc[i])
        clase[i] = 1
      end
      return { A = A, b = b, x = x, etq = etq, clase = clase, nombre = "Equilibrio de nudos" }
    end
  end
  return doc
end

return R
