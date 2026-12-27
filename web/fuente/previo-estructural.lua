-- previo-estructural.lua - Sustitutos de las pantallas de la calculadora que ui/memoria.lua nombra pero la página no usa.
package.preload["ui.dialogo"] = function() return { fmt_num = function(v) return (string.format("%.6g", v)) end } end
package.preload["ui.vista"] = function() return {} end
package.preload["ui.cas"] = function() return { disponible = function() return false end } end
package.preload["ui.resultados"] = function() return {} end           -- .res y .mec los pone el puente
