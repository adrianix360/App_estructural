# Organización del código

`tools/build.py` une `src/` en `build/app.lua` (con su propio `require`) y Luna lo empaqueta en `App_Canales.tns`.

| Archivo | Qué hace |
|---|---|
| `core/secc.lua` | Las 15 secciones: contorno de rectas y arcos con A, P, T e I exactos; subsecciones y puntos para dibujar |
| `core/flujo.lua` | Conductancia (Manning, Chézy, α y β), tirantes normal y crítico, E, M, conjugados y alternos |
| `core/perfil.lua` | Clasificación y perfiles de flujo variado: paso estándar y paso directo |
| `core/mate.lua`, `core/reg.lua` | Raíces y cuadraturas; registro de resultados y memoria |
| `core/modulos.lua` | Familias, módulos, valores por omisión, ejemplos y paso de datos entre módulos |
| `mod/*.lua` | Los módulos, un archivo por familia (`resalto.lua` lo comparten tres módulos) |
| `ui/vistas.lua` | Sección con agua, E(y), M(y), Q(y) y perfil longitudinal |
| `ui/app.lua` | Pantallas, galería de secciones, teclas, ratón, tablas y casos guardados |
| `ui/graf.lua`, `ui/hoja.lua`, `ui/dialogo.lua`, `ui/tema.lua`, `ui/inicio.lua`, `ui/unidades.lua` | Dibujo, hojas de texto, ventanas, colores, pantalla de inicio y unidades |

## Agregar un módulo
Es una tabla en el archivo de su familia: `nom`, `que`, `datos` (campos, opciones y tablas con unidad, límites y condición
`si`), `modelo` (dibujo), `calc(d, r, paso)`, `vistas` (gráficos), `ej0` y `ej` (ejemplos). Luego se pone su id en
`core/modulos.lua`. La interfaz y las pruebas de pantalla salen de esa tabla. `S.campos` y `F.campos` dan los campos de la
sección y del flujo con las mismas claves en todos los módulos; por eso la tecla C puede pasarlos de uno a otro.

Por dentro todo va en m, s, kN y kPa; `ui/unidades` convierte al mostrar. g = 9.81 m/s² (32.2 ft/s² en unidades inglesas).
