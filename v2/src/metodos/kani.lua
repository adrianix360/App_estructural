-- metodos/kani.lua: memoria del metodo de Kani (contrato: docs/memoria.md §8 y §10).
-- Sin interfaz. Todo en unidades internas; se multiplica por u.F al mostrar.
local LG = require("core.largo")
local N = require("metodos.nudos")
local PD = require("metodos.pendiente")
local Bs = PD.base

local R = { id = "kani", nombre = "Kani" }

local abs, max, floor = math.abs, math.max, math.floor
local num, par, limpio = Bs.num, Bs.par, Bs.limpio
local H, Pf, Ec, Tab, add = Bs.H, Bs.Pf, Bs.Ec, Bs.Tab, Bs.add
local concat = table.concat

local MAX_CICLOS = 200

R.aplica = N.aplica

function R.opciones(modelo, res, op) return { N.opcion_precision(op) } end

---------------------------------------------------------------------- calculo
local function copia(t)
  local c = {}
  for e, v in ipairs(t) do c[e] = { v[1], v[2] } end
  return c
end

-- Factor de M'ji en Mij: 2c/a del otro extremo (1 en barra normal, 0 si esta articulado o simple).
local function transporte(el, x)
  if el.c == 0 then return 0 end
  return 2 * el.c / el.a[3 - x]
end

-- Mij sin la parte de desplazamiento.
local function sin_delta(P, M1)
  local B = {}
  for e, el in ipairs(P.el) do
    local v = {}
    for x = 1, 2 do v[x] = el.C[x] + 2 * M1[e][x] + transporte(el, x) * M1[e][3 - x] end
    B[e] = v
  end
  return B
end

-- Ecuaciones de cortante: A·Δ + V = 0, con V el cortante sin M''.
local function matriz(P)
  local m, A = P.m, {}
  for d = 1, m do A[d] = {} end
  for k = 1, m do
    local Mk, D = {}, {}
    for e, el in ipairs(P.el) do Mk[e] = { el.s[1][k], el.s[2][k] } end
    for j = 1, m do D[j] = j == k and 1 or 0 end
    for d = 1, m do A[d][k] = N.cortante(P, d, Mk, D, false) end
  end
  return A
end

local function resolver(A, b, m)
  local Ac, bc = {}, {}
  for i = 1, m do
    bc[i], Ac[i] = b[i], {}
    for j = 1, m do Ac[i][j] = A[i][j] end
  end
  return assert(N.resolver_lineal(Ac, bc, m), "sistema singular")
end

-- Gauss-Seidel: giros nudo por nudo y despues todos los Δ juntos.
local function iterar(P, S, tol)
  local m, ne = P.m, #P.el
  local M1, M2, cero, th = {}, {}, {}, {}
  for e = 1, ne do M1[e], M2[e] = { 0, 0 }, { 0, 0 } end
  for k = 1, m do cero[k] = 0 end
  S.hist, S.nc, S.ok = {}, 0, false
  local D = {}
  for k = 1, m do D[k] = 0 end
  local M, ref = {}, 0
  while S.nc < MAX_CICLOS do
    S.nc = S.nc + 1
    local cambio = 0
    for k, nd in ipairs(P.nudos) do
      local suma = -nd.M
      local sc, st = 0, 0
      for _, x in ipairs(nd.barras) do
        local el = P.el[x.e]
        sc = sc + el.C[x.ext]
        st = st + transporte(el, x.ext) * M1[x.e][3 - x.ext] + M2[x.e][x.ext]
      end
      suma = suma + sc + st
      -- primer calculo del ciclo 1 que se explica: el del primer nudo con desequilibrio
      if S.nc == 1 and (not S.ej or (S.ej.suma == 0 and abs(suma) > 1e-9 * P.R.esc)) then
        local val = {}
        for j, x in ipairs(nd.barras) do
          local el = P.el[x.e]
          val[j] = { el.C[x.ext], transporte(el, x.ext) * M1[x.e][3 - x.ext], M2[x.e][x.ext] }
        end
        S.ej = { k = k, suma = abs(suma) > 1e-9 * P.R.esc and suma or 0, val = val, sc = sc, st = st }
      end
      th[k] = -suma / nd.suma
      for _, x in ipairs(nd.barras) do
        local v = -0.5 * x.a / nd.suma * suma
        cambio = max(cambio, 2 * abs(v - M1[x.e][x.ext]))
        M1[x.e][x.ext] = v
      end
    end
    local base = sin_delta(P, M1)
    if m > 0 then
      local V, menos = {}, {}
      for d = 1, m do
        V[d] = N.cortante(P, d, base, cero, true)
        menos[d] = -V[d]
      end
      D = resolver(S.A, menos, m)
      if S.nc == 1 then S.V1 = V end
      for e, el in ipairs(P.el) do
        for x = 1, 2 do
          local v = 0
          for k = 1, m do v = v + el.s[x][k] * D[k] end
          cambio = max(cambio, abs(v - M2[e][x]))
          M2[e][x] = v
        end
      end
    end
    S.hist[S.nc] = { M1 = copia(M1), M2 = copia(M2) }
    ref = 0
    for e = 1, ne do
      M[e] = { base[e][1] + M2[e][1], base[e][2] + M2[e][2] }
      ref = max(ref, abs(M[e][1]), abs(M[e][2]))
    end
    local desq = 0
    for k, nd in ipairs(P.nudos) do
      local s = nd.kr * th[k] - nd.M
      for _, x in ipairs(nd.barras) do s = s + M[x.e][x.ext] end
      desq = max(desq, abs(s))
      ref = max(ref, abs(nd.M))
    end
    local lim = max(tol * ref, 1e-12 * P.R.esc)
    if cambio <= lim and desq <= lim then S.ok = true; break end
  end
  S.M1, S.M2, S.M, S.D, S.ref = M1, M2, M, D, ref
end

local function calcular(modelo, u, tol)
  local P = N.preparar(modelo, u)
  local S = { P = P, tol = tol }
  if P.m > 0 then
    S.A = matriz(P)
    -- M''ij = Σd ν[e][x][d]·Vd
    local inv = {}
    for d = 1, P.m do
      local b = {}
      for k = 1, P.m do b[k] = k == d and 1 or 0 end
      inv[d] = resolver(S.A, b, P.m)
    end
    S.nu = {}
    for e, el in ipairs(P.el) do
      S.nu[e] = { {}, {} }
      for x = 1, 2 do
        for d = 1, P.m do
          local v, mag = 0, 0
          for k = 1, P.m do
            local t = el.s[x][k] * inv[d][k]
            v, mag = v - t, mag + abs(t)
          end
          S.nu[e][x][d] = limpio(v, mag)
        end
      end
    end
  end
  iterar(P, S, tol)
  S.F = N.finales(P, S.M, tol)
  return S
end

---------------------------------------------------------------------- columnas
local function nombres(P, e)
  local el = P.el[e]
  return { Bs.nom_m(P.R, el.ni, el.nj):sub(2), Bs.nom_m(P.R, el.nj, el.ni):sub(2) }
end

-- Extremos con contribucion de giro M', en el orden de los nudos.
local function col_giro(P)
  local t = {}
  for k, nd in ipairs(P.nudos) do
    for _, x in ipairs(nd.barras) do
      if x.a > 0 then
        t[#t + 1] = { e = x.e, x = x.ext, k = k, nom = nombres(P, x.e)[x.ext], mu = -0.5 * x.a / nd.suma }
      end
    end
  end
  return t
end

-- Columnas de M'': una por barra si los dos extremos valen igual, si no una por extremo.
local function col_delta(P)
  local t = {}
  for e, el in ipairs(P.el) do
    local hay, igual = { false, false }, true
    for k = 1, P.m do
      local a, b = el.s[1][k], el.s[2][k]
      if a ~= 0 then hay[1] = true end
      if b ~= 0 then hay[2] = true end
      if abs(a - b) > 1e-9 * max(abs(a), abs(b)) then igual = false end
    end
    local nom = nombres(P, e)
    if hay[1] and hay[2] and igual then
      t[#t + 1] = { e = e, x = 1, nom = nom[1], doble = nom[2] }
    else
      for x = 1, 2 do
        if hay[x] then t[#t + 1] = { e = e, x = x, nom = nom[x] } end
      end
    end
  end
  return t
end

local function nombre_delta(P, k)
  local g = P.R.K.dg[k]
  local i = floor((g - 1) / 3) + 1
  return (g - 3 * (i - 1) == 1 and "u" or "v") .. P.R.nodo[i]
end

---------------------------------------------------------------------- capitulos
-- Explica los momentos iniciales C que no son el empotramiento puro.
local function ajustes(B, S)
  local P, u = S.P, S.P.u
  local F = u.F
  local esc = N.escala(P)
  local function v(x) return num(limpio(x, esc) * F) end
  local function w(x) return par(limpio(x, esc) * F) end
  for e, el in ipairs(P.el) do
    local x0 = P.R.el[e]
    local base = { x0.Mi.c, x0.Mj.c }
    local rig = { not el.ri, not el.rj }
    local nom = nombres(P, e)
    for x = 1, 2 do
      local fem = x0.fc[x * 3]
      if rig[x] and abs(base[x] - fem) > 1e-7 * esc then
        Ec(B, "C" .. nom[x] .. " por apoyos (asentamiento o giro): " .. v(fem) .. " + " .. w(base[x] - fem)
          .. " = " .. v(base[x]))
      end
    end
    for x = 1, 2 do
      local y = 3 - x
      if el.simple and el.simple[x] and not el.simple[y] and rig[y] then
        local t = x0.kc[3][6] / x0.kc[x * 3][x * 3]
        if t ~= 0 and abs(el.C[y] - base[y]) > 1e-9 * esc then
          Pf(B, "El extremo " .. nom[x] .. " es simple: su momento vale " .. v(el.C[x]) .. " y se corrige el otro.")
          Ec(B, "C" .. nom[y] .. " = " .. v(base[y]) .. " + (" .. v(el.C[x]) .. " − " .. w(base[x]) .. ")·"
            .. num(t) .. " = " .. v(el.C[y]))
        end
      end
    end
  end
end

local function cap_factores(S)
  local P, u = S.P, S.P.u
  local F, B = u.F, {}
  H(B, "Momentos iniciales C")
  Pf(B, "C: momento de empotramiento de cada extremo, en " .. u.uM .. ", antihorario positivo.")
  ajustes(B, S)
  local filas = {}
  for e, el in ipairs(P.el) do
    local nom = nombres(P, e)
    for x = 1, 2 do
      if not (x == 1 and el.ri or x == 2 and el.rj) then
        filas[#filas + 1] = { nom[x], num(limpio(el.C[x], N.escala(P)) * F) }
      end
    end
  end
  Tab(B, { "Extremo", "C" }, filas)

  H(B, "Factores de giro μ")
  Pf(B, "K = 4EI/L, o 3EI/L si el otro extremo es articulado o simple. μij = −½·Kij/ΣK del nudo, en "
    .. u.uF .. "·" .. LG.u .. ". Sin resorte de giro, Σμ = −½.")
  filas = {}
  for _, nd in ipairs(P.nudos) do
    local i = P.R.nodo[nd.i]
    H(B, "Nudo " .. i)
    local sumandos = {}
    for _, x in ipairs(nd.barras) do
      local el = P.el[x.e]
      local n = floor(x.a * el.L / el.EI + 0.5)
      Ec(B, "K" .. nombres(P, x.e)[x.ext] .. " = " .. n .. "EI/L = " .. n .. "·" .. num(el.EI * F) .. "/"
        .. num(el.L) .. " = " .. num(x.a * F))
      sumandos[#sumandos + 1] = num(x.a * F)
    end
    if nd.kr > 0 then
      Ec(B, "Resorte de giro: kr = " .. num(nd.kr * F))
      sumandos[#sumandos + 1] = num(nd.kr * F)
    end
    Ec(B, "ΣK = " .. concat(sumandos, " + ") .. " = " .. num(nd.suma * F))
    for _, x in ipairs(nd.barras) do
      local nom = nombres(P, x.e)[x.ext]
      local mu = -0.5 * x.a / nd.suma
      Ec(B, "μ" .. nom .. " = −½·" .. num(x.a * F) .. "/" .. num(nd.suma * F) .. " = " .. num(mu))
      filas[#filas + 1] = { tostring(i), nom, num(x.a * F), num(mu) }
    end
  end
  if #filas > 0 then
    H(B, "Resumen de μ")
    Tab(B, { "Nudo", "Extremo", "K", "μ" }, filas)
  else
    Pf(B, "No hay nudos con giro que iterar.")
  end

  if P.m == 0 then return B end
  H(B, "Factores de desplazamiento ν")
  Pf(B, "s: momento que produce en un extremo Δ = 1 sin giros, −6EIψ/L (−3EIψ/L con el otro extremo "
    .. "articulado o simple). V: cortante de cada Δ sin M'' (trabajo virtual, en " .. u.uF .. ").")
  Ec(B, "V = −Σ(Mij+Mji)·ψ − Σcargas·δ + Σresortes")
  local escA = 0
  for d = 1, P.m do
    for k = 1, P.m do escA = max(escA, abs(S.A[d][k])) end
  end
  for d = 1, P.m do
    local s
    for k = 1, P.m do
      local a = limpio(S.A[d][k], escA) * F
      if a ~= 0 then
        local t = num(abs(a)) .. "·Δ" .. k
        if s then s = s .. (a < 0 and " − " or " + ") .. t else s = (a < 0 and "−" or "") .. t end
      end
    end
    Ec(B, "Δ" .. d .. " (" .. nombre_delta(P, d) .. "): " .. (s or "0") .. " + V" .. d .. " = 0")
  end
  local cols = col_delta(P)
  if P.m == 1 then
    Pf(B, "Con una sola Δ: Δ = −V/kΔ y M''ij = s·Δ = νij·V, con νij = −sij/kΔ (ν en " .. LG.u .. ").")
  else
    Pf(B, "Las Δ se resuelven juntas: M''ij = Σ νij,d·Vd (ν en " .. LG.u .. ").")
  end
  filas = {}
  for _, q in ipairs(cols) do
    local nom = q.nom .. (q.doble and (" y " .. q.doble) or "")
    for k = 1, P.m do
      local s = P.el[q.e].s[q.x][k]
      if s ~= 0 then
        Ec(B, "s" .. q.nom .. (P.m > 1 and (" (Δ" .. k .. ")") or "") .. " = " .. num(s * F))
      end
    end
    for d = 1, P.m do
      local nu = S.nu[q.e][q.x][d]
      if P.m == 1 then
        Ec(B, "ν" .. q.nom .. " = −" .. par(P.el[q.e].s[q.x][1] * F) .. "/" .. par(S.A[1][1] * F) .. " = " .. num(nu))
      end
      filas[#filas + 1] = { nom, "V" .. d, num(nu) }
    end
  end
  H(B, "Resumen de ν")
  Tab(B, { "Extremo", "De", "ν" }, filas)
  return B
end

-- Sustitucion del primer calculo del ciclo 1.
local function ejemplo(B, S)
  local P, u = S.P, S.P.u
  local F = u.F
  local esc = max(N.escala(P), S.ref)
  local function v(x) return num(limpio(x, esc) * F) end
  local function w(x) return par(limpio(x, esc) * F) end
  local ej = S.ej
  if ej then
    local nd = P.nudos[ej.k]
    H(B, "Ciclo 1, nudo " .. P.R.nodo[nd.i])
    local cs, ts = {}, {}
    for j, x in ipairs(nd.barras) do
      cs[j] = w(ej.val[j][1])
      local t = transporte(P.el[x.e], x.ext)
      if t ~= 0 then ts[#ts + 1] = w(ej.val[j][2]) end
      if P.m > 0 then ts[#ts + 1] = w(ej.val[j][3]) end
    end
    Ec(B, "ΣC = " .. concat(cs, " + ") .. " = " .. v(ej.sc))
    Ec(B, "Σ(M'ji" .. (P.m > 0 and " + M''ij" or "") .. ") = "
      .. (#ts > 1 and (concat(ts, " + ") .. " = ") or "") .. v(ej.st))
    local s = v(ej.sc) .. (nd.M ~= 0 and (" − " .. w(nd.M)) or "") .. " + " .. w(ej.st)
    Ec(B, "R = ΣC" .. (nd.M ~= 0 and " − M" or "") .. " + Σ = " .. s .. " = " .. v(ej.suma))
    for _, x in ipairs(nd.barras) do
      if x.a > 0 then
        local nom = nombres(P, x.e)[x.ext]
        local mu = -0.5 * x.a / nd.suma
        Ec(B, "M'" .. nom .. " = μ·R = " .. par(mu) .. "·" .. w(ej.suma) .. " = " .. v(mu * ej.suma))
      end
    end
  end
  local q = P.m > 0 and col_delta(P)[1]
  if q then
    H(B, "Ciclo 1, desplazamiento")
    local ts, val = {}, 0
    for d = 1, P.m do
      local escV = max(abs(S.V1[d]), 1e-9 * P.R.esc)
      Ec(B, "V" .. d .. " = " .. num(limpio(S.V1[d], escV) * F) .. " (con los M' del ciclo 1)")
      ts[d] = par(S.nu[q.e][q.x][d]) .. "·" .. par(limpio(S.V1[d], escV) * F)
      val = val + S.nu[q.e][q.x][d] * S.V1[d]
    end
    Ec(B, "M''" .. q.nom .. " = " .. concat(ts, " + ") .. " = " .. v(val))
  end
end

local function cap_iteracion(S)
  local P, u = S.P, S.P.u
  local F, B = u.F, {}
  if not S.ok then
    add(B, "mal", "No converge en " .. MAX_CICLOS .. " ciclos: los momentos son aproximados.")
  end
  Pf(B, "Cada nudo usa de inmediato los últimos valores:")
  Ec(B, "M'ij = μij·[ΣC − M aplicado + Σ(M'ji" .. (P.m > 0 and " + M''ij" or "") .. ")]")
  Pf(B, "M'ji no suma si el otro extremo es articulado, simple o empotrado.")
  if P.m > 0 then Pf(B, "Al final de cada ciclo se calculan los M'' con los M' nuevos.") end
  ejemplo(B, S)

  local fmt = N.formato(max(S.ref, N.escala(P)) * F)
  local function tabla(cols, pref, campo, inicio)
    local cabs = {}
    for j, q in ipairs(cols) do cabs[j] = pref .. q.nom end
    N.tabla_ciclos(B, {
      primera = "Ciclo", cabs = cabs, nc = S.nc, sumar = false, fmt = fmt, inicio = inicio,
      ciclo = function(k)
        local vals = {}
        for j, q in ipairs(cols) do vals[j] = S.hist[k][campo][q.e][q.x] * F end
        return { { tostring(k), vals } }
      end,
    })
  end
  local giro = col_giro(P)
  if #giro > 0 then
    H(B, "Contribuciones de giro M' [" .. u.uM .. "]")
    local mu = {}
    for j, q in ipairs(giro) do mu[j] = num(q.mu) end
    tabla(giro, "M'", "M1", { { "μ", mu } })
  end
  if P.m > 0 then
    local cols = col_delta(P)
    if #cols > 0 then
      H(B, "Contribuciones de desplazamiento M'' [" .. u.uM .. "]")
      local ini = {}
      for d = 1, P.m do
        local vals = {}
        for j, q in ipairs(cols) do vals[j] = num(S.nu[q.e][q.x][d]) end
        ini[d] = { P.m == 1 and "ν" or ("ν" .. d), vals }
      end
      tabla(cols, "M''", "M2", ini)
      for _, q in ipairs(cols) do
        if q.doble then Pf(B, "M''" .. q.nom .. " = M''" .. q.doble .. ".") end
      end
    end
    H(B, "Desplazamientos")
    local esc = 0
    for k = 1, P.m do esc = max(esc, abs(S.D[k])) end
    for k = 1, P.m do
      local d = limpio(S.D[k], esc)
      Ec(B, "Δ" .. k .. " (" .. nombre_delta(P, k) .. ") = " .. num(d) .. " " .. LG.u .. " = " .. num(d * u.D) .. " " .. u.uD)
    end
  end
  Pf(B, (S.ok and "Converge en " or "Se detiene en ") .. S.nc .. (S.nc == 1 and " ciclo." or " ciclos."))
  return B
end

local function cap_momentos(S)
  local P, u = S.P, S.P.u
  local F, B = u.F, {}
  local esc = max(S.ref, N.escala(P))
  local function v(x) return num(limpio(x, esc) * F) end
  local function w(x) return par(limpio(x, esc) * F) end
  local formula = "Mij = C + 2·M'ij + M'ji" .. (P.m > 0 and " + M''ij" or "")
  Ec(B, formula)
  Pf(B, "Con los valores del último ciclo, en " .. u.uM .. ". M'ji no aparece si el otro extremo es "
    .. "articulado o simple.")
  for e, el in ipairs(P.el) do
    local nom = nombres(P, e)
    H(B, "Barra " .. P.R.barra[e])
    for x = 1, 2 do
      if x == 1 and el.ri or x == 2 and el.rj then
        Ec(B, "M" .. nom[x] .. " = 0 (rótula)")
      elseif el.simple and el.simple[x] then
        Ec(B, "M" .. nom[x] .. " = " .. v(el.C[x]) .. " (extremo simple)")
      else
        local y = 3 - x
        local t = transporte(el, x)
        local s = w(el.C[x]) .. " + 2·" .. w(S.M1[e][x])
        if t ~= 0 then s = s .. " + " .. w(t * S.M1[e][y]) end
        if P.m > 0 then s = s .. " + " .. w(S.M2[e][x]) end
        Ec(B, "M" .. nom[x] .. " = " .. s .. " = " .. v(S.M[e][x]))
      end
    end
  end
  return B
end

---------------------------------------------------------------------- API
function R.generar(modelo, res, u, op)
  local tol = N.PRECISION[N.precision(op)]
  local red, info = Bs.reducir(modelo)
  local S
  local function calc()
    S = S or calcular(modelo, u, tol)
    return S
  end
  local caps = {}
  local function cap(titulo, fn)
    caps[#caps + 1] = { titulo = titulo, bloques = function() return fn(calc()) end }
  end
  cap("Datos", function(s) return Bs.cap_datos(s.P.C) end)
  if #info.quitadas > 0 then cap("Voladizos", function(s) return N.cap_voladizos(s.P) end) end
  cap("Empotramiento", function(s) return Bs.cap_fem(s.P.R) end)
  cap("Factores", cap_factores)
  cap("Iteración", cap_iteracion)
  cap("Momentos", cap_momentos)
  cap("Momentos y cortantes", function(s) return Bs.cap_extremos(s.F) end)
  cap("Comprobación", function(s) return N.cap_comprobacion(s.P, s.F, s.M, s.D, res, tol) end)
  return { metodo = R.nombre, caps = caps }
end

return R
