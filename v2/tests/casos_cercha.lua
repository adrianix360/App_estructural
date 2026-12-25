-- tests/casos_cercha.lua: cerchas de prueba compartidas (metodos de nudos, Ritter, Henneberg).
--   C.casos[nombre] = modelo;  C.orden = nombres;  C.modelo(nodos, barras)
local Em, Am, Im = 2e8, 0.003, 1e-5
local PIN = { ux = true, uy = true }
local RODX = { uy = true } -- rodillo que impide v
local RODY = { ux = true } -- rodillo que impide u

local C = { casos = {}, orden = {}, PIN = PIN, ROD = RODX }

-- nodos = { {x, y, apoyo, carga} }, barras = { {ni, nj, {extras}} }
function C.modelo(nodos, barras)
  local m = { ver = 1, nodos = {}, barras = {} }
  for i, n in ipairs(nodos) do m.nodos[i] = { x = n[1], y = n[2], apoyo = n[3], carga = n[4] } end
  for i, b in ipairs(barras) do
    local t = { ni = b[1], nj = b[2], tipo = "cercha", E = Em, A = Am, I = Im, cargas = {} }
    for k, v in pairs(b[3] or {}) do t[k] = v end
    m.barras[i] = t
  end
  return m
end

local function caso(nombre, nodos, barras)
  C.orden[#C.orden + 1] = nombre
  C.casos[nombre] = C.modelo(nodos, barras)
end
local function P(fy, fx) return { fx = fx or 0, fy = fy, mz = 0 } end
local function w(v, a, b, v2, dir) return { t = "w", a = a, b = b, w1 = v, w2 = v2 or v, dir = dir } end

-- puente de 4 paneles de 3 m: cordon inferior 1-5, superior 6-8
local function puente(nombre, diagonales)
  local b = { { 1, 2 }, { 2, 3 }, { 3, 4 }, { 4, 5 }, { 6, 7 }, { 7, 8 }, { 1, 6 }, { 8, 5 }, { 2, 6 }, { 3, 7 },
    { 4, 8 } }
  for _, d in ipairs(diagonales) do b[#b + 1] = d end
  caso(nombre, { { 0, 0, PIN }, { 3, 0, nil, P(-10) }, { 6, 0, nil, P(-15) }, { 9, 0, nil, P(-20) },
    { 12, 0, RODX }, { 3, 4 }, { 6, 4, nil, P(0, 8) }, { 9, 4 } }, b)
end
puente("pratt", { { 6, 3 }, { 8, 3 } })
puente("howe", { { 2, 7 }, { 4, 7 } })

caso("warren", { { 0, 0, PIN }, { 4, 0, nil, P(-12) }, { 8, 0, RODX }, { 2, 3, nil, P(-6, 4) }, { 6, 3, nil, P(-9) } },
  { { 1, 2 }, { 2, 3 }, { 4, 5 }, { 1, 4 }, { 4, 2 }, { 2, 5 }, { 5, 3 } })

caso("voladizo", { { 0, 0, PIN }, { 0, 2, RODY }, { 2, 0 }, { 2, 2 }, { 4, 0, nil, P(-10) } },
  { { 1, 3 }, { 3, 5 }, { 2, 4 }, { 4, 5 }, { 3, 4 }, { 2, 3 }, { 1, 2 } })

-- Fink compuesta: se detiene tras los nudos extremos
caso("fink", {
  { 0, 0, PIN }, { 16, 0, RODX }, { 8, 6, nil, P(-10) },                    -- 1, 2, 3
  { 2, 1.5, nil, P(-10) }, { 4, 3, nil, P(-10) }, { 6, 4.5, nil, P(-10) },  -- 4, 5, 6
  { 14, 1.5, nil, P(-10) }, { 12, 3, nil, P(-10) }, { 10, 4.5, nil, P(-10) }, -- 7, 8, 9
  { 3.125, 0 }, { 6.25, 0 }, { 12.875, 0 }, { 9.75, 0 },                    -- 10, 11, 12, 13
  { 4.875, 1.5 }, { 11.125, 1.5 } },                                        -- 14, 15
  { { 1, 4 }, { 4, 5 }, { 5, 6 }, { 6, 3 }, { 2, 7 }, { 7, 8 }, { 8, 9 }, { 9, 3 },
    { 1, 10 }, { 10, 11 }, { 11, 13 }, { 13, 12 }, { 12, 2 },
    { 4, 10 }, { 10, 5 }, { 5, 14 }, { 14, 6 }, { 10, 14 }, { 14, 11 }, { 11, 3 },
    { 7, 12 }, { 12, 8 }, { 8, 15 }, { 15, 9 }, { 12, 15 }, { 15, 13 }, { 13, 3 } })

-- compleja (K3,3): ningun nudo con menos de 3 barras
caso("compleja", { { 0, 0, PIN }, { 6, 0, RODX }, { 7, 4, nil, P(-10) }, { 3, 6, nil, P(0, 5) }, { -1, 4 }, { 3, 2 } },
  { { 1, 2 }, { 1, 5 }, { 1, 6 }, { 3, 2 }, { 3, 5 }, { 3, 6 }, { 4, 2 }, { 4, 5 }, { 4, 6 } })

-- prisma: dos triangulos unidos por tres barras no concurrentes (carga en una barra)
caso("compleja prisma", { { 0, 0, PIN }, { 10, 0, RODX }, { 5, 8, nil, P(-10, 3) }, { 3, 2 }, { 7, 2.5, nil, P(-8) },
  { 4.5, 5 } },
  { { 1, 2 }, { 2, 3 }, { 3, 1 }, { 4, 5 }, { 5, 6 }, { 6, 4 },
    { 1, 4, { cargas = { w(-4, 0, 3) } } }, { 2, 5 }, { 3, 6 } })

-- compleja de 8 nudos: todos con 3 barras o mas
caso("compleja ocho", { { 0, 0, PIN }, { 8, 0, RODX }, { 8, 6, nil, P(-10) }, { 0, 6, nil, P(0, 5) },
  { 2, 1.5 }, { 6, 2 }, { 5.5, 4.5, nil, P(-7) }, { 2.5, 4 } },
  { { 1, 2 }, { 2, 3 }, { 3, 4 }, { 4, 1 }, { 5, 6 }, { 6, 7 }, { 7, 8 }, { 8, 5 }, { 1, 5 }, { 2, 6 }, { 3, 7 },
    { 4, 8 }, { 5, 7 } })

-- triarticulada: dos triangulos articulados en la clave, r = 4
caso("triarticulada", { { 0, 0, PIN }, { 8, 0, PIN }, { 4, 4, nil, P(-10) }, { 0, 3, nil, P(0, 6) },
  { 8, 3, nil, P(-4) } },
  { { 1, 4 }, { 4, 3 }, { 1, 3 }, { 2, 5 }, { 5, 3 }, { 2, 3 } })

-- arco triarticulado de dos barras: el unico nudo libre da 2 incognitas; los apoyos, 3
caso("dos barras", { { 0, 0, PIN }, { 6, 0, PIN }, { 3, 2, nil, P(-12) } }, { { 1, 3 }, { 2, 3 } })

caso("barras cero", { { 0, 0, PIN }, { 2, 0 }, { 4, 0 }, { 6, 0, RODX }, { 2, 2 }, { 4, 2, nil, P(-10) },
  { 6, 2 } },
  { { 1, 2 }, { 2, 3 }, { 3, 4 }, { 5, 6 }, { 1, 5 }, { 2, 5 }, { 5, 3 }, { 3, 6 }, { 6, 4 }, { 6, 7 },
    { 7, 4 } })

caso("al reves", { { 0, 0, PIN }, { 4, 0, nil, P(-12) }, { 8, 0, RODX }, { 2, 3, nil, P(-6, 4) }, { 6, 3, nil, P(-9) } },
  { { 2, 1 }, { 3, 2 }, { 5, 4 }, { 4, 1 }, { 2, 4 }, { 5, 2 }, { 3, 5 } })

caso("cargas en barras", { { 0, 0, PIN }, { 4, 0 }, { 8, 0, RODX }, { 2, 3 }, { 6, 3, nil, P(-9) } },
  { { 1, 2, { cargas = { w(-6, 0, 4) } } }, { 2, 3, { cargas = { { t = "P", a = 1, p = -8 } } } },
    { 4, 5, { cargas = { { t = "M", a = 1, m = 7 } } } },
    { 1, 4, { cargas = { w(-3, 0.5, 3, -5), { t = "P", a = 2, p = 4, dir = "LX" } } } },
    { 4, 2, { cargas = { { t = "T", du = 30, dg = 10, h = 0.2 } } } },
    { 2, 5, { cargas = { w(2, 0, 3, 6, "LX") } } }, { 5, 3, { cargas = { w(-4, 0, 3, -4, "L") } } } })

caso("resortes", { { 0, 0, { ux = true, ky = 5000 } }, { 4, 0, { ky = 2000 } }, { 2, 3, nil, P(-20, 6) } },
  { { 1, 2 }, { 2, 3 }, { 3, 1 } })

caso("asentamiento", { { 0, 0, { ux = true, uy = true, dy = -0.02 } }, { 4, 0, { uy = true, dy = 0.01 } },
  { 2, 3, nil, P(-20, 6) } },
  { { 1, 2 }, { 2, 3 }, { 3, 1, { cargas = { { t = "T", du = -15 } } } } })

caso("triangulo empotrado", { { 0, 0, { ux = true, uy = true, rz = true }, { fx = 0, fy = -3, mz = 5 } },
  { 4, 0, RODX }, { 2, 2, nil, P(-10) } },
  { { 1, 2 }, { 2, 3 }, { 3, 1 } })

return C
