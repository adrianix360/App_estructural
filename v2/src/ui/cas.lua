-- ui/cas.lua - Presentacion de ecuaciones por tramo: CAS de la calculadora (math.evalStr) con
-- respaldo en el motor propio (core.poly). El solver nunca depende del CAS.
--   CAS.disponible()                       -> bool (existe math.evalStr; no se llama al cargar)
--   CAS.ecuacion(p, a, b, xref)            -> texto, fuente ("CAS" | "propio")
--   CAS.simult(K, F, n)                    -> {x1..xn} | nil, "motivo"   (resuelve K x = F con simult)
--   CAS.texto_simult(K, F, n)              -> "simult([[a,b][c,d]],[[f1][f2]])"
--        p = polinomio en x local; [a, b] = tramo donde es valido (para verificar el CAS).
-- El resultado del CAS solo se acepta si, evaluado numericamente en 2 puntos del tramo,
-- coincide con el polinomio propio; cualquier fallo (o pcall) vuelve al texto propio.
local P = require("core.poly")

local CAS = {}

local abs, max = math.abs, math.max

function CAS.disponible()
  return type(math) == "table" and type(math.evalStr) == "function"
end

-- Simbolos propios de TI -> ASCII. La E cientifica llega como U+F000 (documentada por TI);
-- tambien se acepta U+1D07. El menos puede venir como U+2212.
local function limpiar(s)
  s = s:gsub("\238\128\128", "e"):gsub("\225\180\135", "e"):gsub("\226\136\146", "-")
  return s
end

-- Texto del CAS -> numero
local function a_numero(s)
  if type(s) ~= "string" then return nil end
  s = limpiar(s):gsub("%s", "")
  return tonumber(s)
end

local function evaluar(expr)
  local ok, r = pcall(math.evalStr, expr)
  if ok then return r end
  return nil
end

-- Coincidencia numerica del texto del CAS con el polinomio en x1 y x2
local function verifica(txt, p, x1, x2, escala)
  local pts = { x1, x2 }
  for i = 1, 2 do
    local x = pts[i]
    local r = a_numero(evaluar("(" .. txt .. ")|x=" .. string.format("%.12g", x)))
    if r == nil then return false end
    local ref = P.eval(p, x)
    if abs(r - ref) > 5e-3 * max(abs(ref), escala) + 1e-12 then return false end
  end
  return true
end

function CAS.ecuacion(p, a, b, xref)
  local propio = P.tostring_sig(p, "x", 4, false, xref)
  if not CAS.disponible() then return propio, "propio" end
  local ex = P.tostring_sig(p, "x", 4, true, xref)
  local s = evaluar("expand(" .. ex .. ")")
  if type(s) ~= "string" or s == "" then return propio, "propio" end
  local x1, x2 = a + 0.3 * (b - a), a + 0.8 * (b - a)
  -- escala de comparacion: suma de |c_k| x^k en el extremo del tramo
  local esc = 0
  for i = 1, #p do esc = esc + abs(p[i]) * max(abs(a), abs(b)) ^ (i - 1) end
  if verifica(s, p, x1, x2, esc) then return limpiar(s), "CAS" end
  return propio, "propio"
end

-- ------------------------------------------------------------ sistema K x = F
-- Numero -> texto para el CAS: %.12g, sin notacion "e" y con los negativos entre parentesis
local function num_cas(v)
  local s = string.format("%.12g", v)
  local mant, ex = s:match("^(.-)e([+-]%d+)$")
  if ex then s = mant .. "*10^(" .. string.format("%d", tonumber(ex)) .. ")" end
  if s:sub(1, 1) == "-" then s = "(" .. s .. ")" end
  return s
end

function CAS.texto_simult(K, F, n)
  local filas, f = {}, {}
  for i = 1, n do
    local c = {}
    for j = 1, n do c[j] = num_cas(K[i][j]) end
    filas[i] = "[" .. table.concat(c, ",") .. "]"
    f[i] = "[" .. num_cas(F[i]) .. "]"
  end
  return "simult([" .. table.concat(filas) .. "],[" .. table.concat(f) .. "])"
end

-- "[[1][2]]", "[[1],[2]]", "{1,2}" ... -> {1, 2}. Admite fracciones a/b.
local function a_vector(s, n)
  s = limpiar(s):gsub("\226\129\187", "-"):gsub("[%[%]{},;]", " ")
  local v = {}
  for tok in s:gmatch("%S+") do
    local x = tonumber(tok)
    if not x then
      local a, b = tok:match("^([^/]+)/([^/]+)$")
      a, b = tonumber(a or ""), tonumber(b or "")
      if a and b and b ~= 0 then x = a / b end
    end
    if not x or x ~= x or abs(x) == math.huge then return nil, "el CAS devolvió un texto no numérico" end
    v[#v + 1] = x
  end
  if #v ~= n then return nil, "el CAS devolvió " .. #v .. " valores y se esperaban " .. n end
  return v
end

-- Pide al documento todas las cifras (si la version del sistema lo permite) y luego restaura
local function con_cifras(expr)
  local previo
  if type(math.getEvalSettings) == "function" and type(math.setEvalSettings) == "function" then
    local ok, a = pcall(math.getEvalSettings)
    if ok and type(a) == "table" then
      previo = a
      pcall(math.setEvalSettings, { { "Display Digits", "Float" } })
    end
  end
  local ok, r = pcall(math.evalStr, expr)
  if previo then pcall(math.setEvalSettings, previo) end
  return ok, r
end

function CAS.simult(K, F, n)
  if not CAS.disponible() then return nil, "el CAS no está disponible" end
  local ok, r = con_cifras("approx(" .. CAS.texto_simult(K, F, n) .. ")")
  if not ok then return nil, "el CAS dio un error" end
  if type(r) ~= "string" or r == "" then return nil, "el CAS no contestó" end
  return a_vector(r, n)
end

return CAS
