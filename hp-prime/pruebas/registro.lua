-- Corre una prueba de fluidos2 con lua5.1 y anota todo lo dibujado: lua5.1 registro.lua prueba.lua salida.txt
local prueba, salida = arg[1], arg[2]
local viejo = dofile
local fh = io.open(salida, "w")
-- pairs en un orden fijo, el mismo de rt_pruebas.py: si no, las pantallas salen en otro orden en cada lado
function pairs(x)
  local K = {}
  for k in next, x do
    if type(k) ~= "string" and type(k) ~= "number" then return next, x, nil end
    K[#K + 1] = k
  end
  table.sort(K, function(a, b)
    if type(a) ~= type(b) then return type(a) == "number" end
    return a < b
  end)
  local i = 0
  return function()
    repeat i = i + 1 until K[i] == nil or x[K[i]] ~= nil
    if K[i] ~= nil then return K[i], x[K[i]] end
  end
end
local function t(x)
  if type(x) == "string" then return x end
  if type(x) == "table" then local p = {}; for i = 1, #x do p[i] = t(x[i]) end; return "[" .. table.concat(p, ",") .. "]" end
  if x == 0 then return "0" end
  return string.format("%.6g", x)
end
function dofile(f)
  local m = viejo(f)
  if f:find("mock_nspire") then
    local pinta = m.paint
    m.paint = function()
      local ops = pinta()
      fh:write("== pantalla\n")
      for _, op in ipairs(ops) do local p = {}; for i = 1, #op do p[i] = t(op[i]) end; fh:write(table.concat(p, " "), "\n") end
      return ops
    end
  end
  return m
end
local sale = os.exit
os.exit = function(c) fh:close(); sale(c) end
viejo(prueba)
