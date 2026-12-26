# Organización del código

`tools/build.py` une `src/` en `build/app.lua` (con su propio `require`) y Luna lo empaqueta en `App_Suelos_II.tns`.

| Archivo | Qué hace |
|---|---|
| `core/mate.lua` | Raíces, regresiones, integración y errores para el usuario (`M.err`, `M.exige`) |
| `core/reg.lua` | Registro de un cálculo: memoria (`tit`, `txt`, `ec`) y resultados (`sec`, `dato`, `tabla`, `cumple`) |
| `core/modulos.lua` | Familias, módulos y valores por omisión |
| `core/esf.lua` | Incrementos de esfuerzo de cada tipo de carga |
| `core/suelo.lua` | Perfil de estratos, esfuerzos y agua |
| `core/portante.lua` | Factores de capacidad portante |
| `core/talud.lua` | Dovelas y búsqueda del círculo crítico |
| `mod/*.lua` | Un archivo por módulo |
| `ui/app.lua` | Pantallas, teclas, ratón, tablas, casos guardados y cálculos largos |
| `ui/hoja.lua` | Dibujo de resultados y memoria |
| `ui/graf.lua` | Dibujo de modelos y gráficos x-y |
| `ui/unidades.lua` | Los cuatro sistemas de unidades |
| `main.lua` | Conecta los eventos de la calculadora |

Un módulo es una tabla: `datos` (campos, opciones y tablas con su unidad, límites y condición `si`), `modelo` (dibujo),
`calc(d, r, paso)` y `vistas` (gráficos). La interfaz se arma sola a partir de esa tabla.

Convenciones: kN, m, kPa, días y grados por dentro; `ui/unidades` convierte al mostrar. Los cálculos largos llaman a
`paso`, así ESC puede cancelarlos.
