# Organización del código

`tools/build.py` une `src/` en `build/app.lua` (con su propio `require`) y Luna lo empaqueta en `App_Suelos.tns`.

| Archivo | Qué hace |
|---|---|
| `core/unid.lua` | Sistemas de unidades y formato de números |
| `core/res.lua` | Resultado de un módulo: secciones, comprobaciones, memoria y gráficos |
| `core/modulos.lua` | Registro de módulos, sus datos, validación y cálculo |
| `core/curva.lua`, `core/franjas.lua` | Interpolación y regresiones; tamices y franjas |
| `mod/*.lua` | Los módulos, un archivo por familia |
| `ui/app.lua` | Pantallas, teclas, clics e informes |
| `ui/grafico.lua` | Ejes, curvas, franjas, estratos y diagrama de fases |
| `ui/dialogo.lua`, `ui/tema.lua`, `ui/inicio.lua` | Ventanas, colores y pantalla de inicio |

## Agregar un módulo
Es una tabla en el archivo de su familia: `id`, `nom`, `sub`, `sis` (unidades), `campos`, `tablas`, `ejemplos` y
`calc(c, R, u, t)`. La interfaz, las unidades, el informe y las pruebas de pantalla salen de esa descripción.
En `calc`, `c` trae los campos, `t` las tablas, `u` los textos de unidades y `u.gw` el peso o la densidad del agua.
`R` recibe lo que se muestra: `seccion`, `dato`, `tabla`, `revisar`; y la memoria: `paso`, `teo`, `form`, `sus`.

Cada sistema de unidades es coherente, así que se calcula con los mismos números que escribió la persona y la memoria los
sustituye tal cual. Las relaciones de fases usan una lista de reglas (`REG`) que se aplican hasta que no sale nada nuevo.
