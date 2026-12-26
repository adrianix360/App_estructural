-- tests/casos_nudos.lua: modelos de prueba compartidos (los de test_pendiente.lua).
local fh = assert(io.open("tests/test_pendiente.lua", "rb"))
local src = fh:read("*a")
fh:close()
local fin = assert(src:find("local orden = {}", 1, true))
return assert(loadstring(src:sub(1, fin - 1) .. "\nreturn { casos = casos, U1 = U1, UN = UN, N = N, B = B, W = W, P = P, M = M, FIJO = FIJO, ART = ART, ROD = ROD, texto_ok = texto_ok }"))()
