# Arquitectura de App Modal 3D

`src/main.lua` conecta los eventos de la calculadora con `ui/herramientas`. `tools/build.py` une los módulos en un solo
archivo y lo empaqueta con Luna. `src/core` no usa nada de la calculadora y se prueba con Lua 5.1.

| `src/core` | |
|---|---|
| `perfil`, `matriz` | LDLᵗ en perfil; matrices densas y valores propios (Jacobi) |
| `barra`, `lamina` | barra de 12 GDL con cortante, brazos, rótulas y rigidez geométrica; lámina de 4 nudos |
| `analisis` | numeración, pisos rígidos, ensamble, casos, P-Delta, esfuerzos y reacciones |
| `modelo` | datos del modelo, edición y plantillas |
| `modal`, `sismo`, `norma`, `fed` | modos, espectral y estático, normas y tablas del Anexo E |
| `lateral`, `vibra` | pórticos planos y centros; un GDL, edificio de corte, tiempo-historia |
| `memoria` | procedimientos paso a paso como capítulos de bloques |

| `src/ui` | |
|---|---|
| `estado` | modelo activo, selección, deshacer y análisis por partes |
| `camara`, `lienzo` | proyección; dibujo del modelo y de los resultados |
| `visor`, `paneles`, `dialogo` | tablas y gráficas con pestañas; pantallas de cada función; formularios |
| `herramientas` | menús, teclas, ratón y herramientas de dibujo |

## Reglas
- Unidades internas: kN, m, t, s, rad. `ui/unidades` convierte solo al mostrar o leer.
- Modelo: `nudos`, `barras`, `laminas`, `mats`, `secs`, `esps`, `casos`, `combos`, cargas `cn` (nudos), `cb` (barras) y
  `ca` (láminas), `masa` (factor por caso), `pisos`, `ejes`, `pd` (P-Delta), `sis` (sismo), `tipo` (3D, XZ o XY).
- Los cálculos largos corren en una corrutina: `E.lanzar(texto, función, después)`. La función llama a `paso()` y cede cada
  80 ms; `on.timer` la reanuda. Los datos de cada resultado se preparan igual (`Z.preparar`) antes de dibujarlos.
- Un error de cálculo se devuelve como `nil, { msg, nudo, barra }`.
- Agregar una plantilla: función en `core/modelo` y una línea en `H.plantillas`.
