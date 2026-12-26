-- core/expr.lua - Compila una expresion en x a una funcion, sin CAS.
--   X.compilar("20*sin(pi*x/6)") -> f(x) | nil, mensaje
-- Admite + - * / ^ ( ), x, pi, numeros y sin cos tan exp ln sqrt abs. Los angulos van en radianes.
local X = {}
local FN = { sin = math.sin, cos = math.cos, tan = math.tan, exp = math.exp, ln = math.log, sqrt = math.sqrt, abs = math.abs }

function X.compilar(s)
  s = tostring(s):gsub("\226\136\146", "-"):gsub("\207\128", "pi"):gsub("\226\136\154", "sqrt"):gsub("\194\178", "^2")
  s = s:gsub("\194\183", "*"):gsub(",", "."):gsub("%s", ""):lower()
  local pos, expr, signo = 1, nil, nil
  local function mira(t)
    if s:sub(pos, pos + #t - 1) == t then pos = pos + #t; return true end
  end
  local function primario()
    if mira("(") then
      local a = expr()
      return a and mira(")") and a or nil
    end
    local t = s:match("^%d+%.?%d*", pos) or s:match("^%.%d+", pos)
    if t then
      pos = pos + #t
      local v = tonumber(t)
      return function() return v end
    end
    local n = s:match("^%a+", pos)
    for k, fn in pairs(FN) do
      if n and n:sub(1, #k) == k and s:sub(pos + #k, pos + #k) == "(" then
        pos = pos + #k + 1
        local a = expr()
        if not a or not mira(")") then return nil end
        return function(x) return fn(a(x)) end
      end
    end
    if mira("pi") then return function() return math.pi end end
    if mira("x") then return function(x) return x end end
  end
  local function potencia()
    local a = primario()
    if a and mira("^") then
      local b = signo()
      if not b then return nil end
      return function(x) return a(x) ^ b(x) end
    end
    return a
  end
  function signo()
    if mira("-") then local a = signo(); return a and function(x) return -a(x) end end
    if mira("+") then return signo() end
    return potencia()
  end
  local function term()
    local a = signo()
    while a do
      local p = s:sub(pos, pos)
      local por = p == "*" or p == "/"
      if por then pos = pos + 1
      elseif not (p:match("[%a%(%d%.]")) then break end        -- 2x, 3sin(x): producto implicito
      local u, v = a, por and signo() or not por and potencia() or nil
      if not v then return nil end
      if p == "/" then a = function(x) return u(x) / v(x) end else a = function(x) return u(x) * v(x) end end
    end
    return a
  end
  function expr()
    local a = term()
    while a do
      local u, v = a, nil
      if mira("+") then v = term(); a = v and function(x) return u(x) + v(x) end
      elseif mira("-") then v = term(); a = v and function(x) return u(x) - v(x) end
      else break end
    end
    return a
  end
  local f = s ~= "" and expr()
  if not f or pos <= #s then return nil, "No se entiende la función" end
  return f
end
return X
