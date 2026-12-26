# Organización del código

`tools/build.py` une `src/` en `build/app.lua` (con su propio `require`) y Luna lo empaqueta en `App_Irrigaciones.tns`.

| Archivo | Qué hace |
|---|---|
| `core/unid.lua` | Formato de números, gravedad y peso del agua |
| `core/res.lua` | Resultado de un módulo: capítulos, valores, comprobaciones, memoria y gráficos |
| `core/modulos.lua` | Registro de módulos por tema, sus datos, validación y cálculo |
| `core/hidr.lua` | Hidráulica común: Manning, crítico, resalto, fricción en tubos |
| `mod/*.lua` | Los módulos, un archivo por tema |
| `ui/app.lua` | Pantallas, teclas, clics, proyecto e informe |
| `ui/grafico.lua` | Curvas, barras por mes y dibujos a escala |
| `ui/dialogo.lua`, `ui/tema.lua`, `ui/inicio.lua` | Ventanas, colores y pantalla de inicio |

## Agregar un módulo
Es una tabla en el archivo de su tema: `id`, `nom`, `sub`, `campos`, `tablas`, `ejemplos` y `calc(c, R, t)`. La interfaz, el
informe y las pruebas de pantalla salen de esa descripción. En `calc`, `c` trae los campos y `t` las tablas; `R` recibe lo
que se muestra. `R:c(símbolo, valor, unidad, descripción, fórmula, sustitución)` agrega a la vez el resultado y su línea en
la memoria. Con `traer`, el módulo toma resultados de otro.

Los `id` de los campos no se pueden repetir dentro de un módulo, ni al combinar un prefijo con una letra. Lo revisa
`tests/test_calculo.lua`.
