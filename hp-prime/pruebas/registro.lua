-- Corre una prueba de fluidos2 con lua5.1 y anota todo lo dibujado: lua5.1 registro.lua prueba.lua salida.txt
local prueba, salida = arg[1], arg[2]
local viejo = dofile
local fh = io.open(salida, "w")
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
