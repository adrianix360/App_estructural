# Organización del código

`tools/build.py` une `src/` en `build/app.lua` (con su propio `require`) y Luna lo empaqueta en `App_Fluidos_I.tns`.

| Archivo | Qué hace |
|---|---|
| `core/unid.lua` | Sistemas coherentes, unidades de cada dato y formato de números |
| `core/hidro.lua` | Presión con capas; fuerzas sobre placas y arcos; formas planas |
| `core/res.lua` | Resultado de un módulo: secciones, comprobaciones, memoria y gráficos |
| `core/fig.lua` | Trazos de una figura en coordenadas reales |
| `core/modulos.lua` | Registro de módulos, validación, cálculo y búsqueda de la incógnita |
| `mod/*.lua` | Los módulos, un archivo por tema |
| `ui/app.lua` | Pantallas, teclas, clics e informes |
| `ui/figura.lua`, `ui/grafico.lua` | Figuras a escala; ejes y curvas |
| `ui/dialogo.lua`, `ui/tema.lua`, `ui/inicio.lua` | Ventanas, colores y pantalla de inicio (la misma en todas las apps) |

## Agregar un módulo
Es una tabla en el archivo de su tema: `id`, `nom`, `sub`, `campos`, `tablas`, `sal`, `ejemplos`, `calc(c, R, u, t)` y
`fig(F, c, v, u, t)`. La interfaz, las unidades, el informe y las pruebas salen de esa descripción.
- `c` trae los datos ya en la unidad base del sistema; `u`, los textos de unidades, `u.gw` (peso del agua) y `u.g`.
- `R` recibe lo que se muestra (`seccion`, `dato`, `tabla`, `revisar`) y la memoria (`paso`, `teo`, `form`, `sus`).
- Lo que se guarda en `R.v` queda para la figura (`v`) y para las salidas de `sal`, que pueden darse como dato en "Hallar".

## Buscar una incógnita
`M.resolver` evalúa `calc` en una malla del dato buscado, llega hasta los bordes de lo posible y afina cada cambio de signo.
Mientras busca, `U.mudo` evita dar formato a los números. Un `calc` nuevo debe ser rápido: se llama unas 100 veces.
