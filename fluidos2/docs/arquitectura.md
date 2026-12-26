# Organización del código

`tools/build.py` une `src/` en `build/app.lua` (con su propio `require`) y Luna lo empaqueta en `App_Fluidos_II.tns`.

| Archivo | Qué hace |
|---|---|
| `core/fluido.lua` | Agua, factor de fricción, leyes de pérdida, coeficientes de accesorios |
| `core/red.lua` | Motor: caudales y cargas por el método del gradiente, con bombas, válvulas y descargas |
| `core/diseno.lua` | Incógnitas con condiciones, restricciones, diámetros comerciales y barrido |
| `core/modelo.lua` | Datos del sistema dibujado, edición y ejemplos |
| `core/perfil.lua` | Recorridos, líneas de energía y piezométrica, presión mínima |
| `core/metodo.lua` | Tablas del gradiente, Hardy Cross, Cornish y procedimiento |
| `core/canal.lua` | Secciones, tirantes y perfiles de flujo |
| `core/mate.lua`, `core/reg.lua` | Raíces y sistemas; registro de memoria y resultados de los módulos |
| `core/modulos.lua`, `mod/*.lua` | Familias de herramientas; un archivo por módulo |
| `ui/estado.lua` | Sistema abierto, solución, selección, deshacer, cálculos por partes |
| `ui/lienzo.lua` | Dibujo del sistema y de los resultados |
| `ui/herramientas.lua` | Pantalla de dibujo: menús, teclas, ratón |
| `ui/paneles.lua` | Formularios de datos, condiciones y diseño; tablas y gráficos de resultados |
| `ui/app.lua` | Pantallas de los módulos |
| `ui/visor.lua`, `ui/hoja.lua`, `ui/graf.lua`, `ui/dialogo.lua` | Paneles con pestañas, hojas de texto, gráficos y diálogos |
| `ui/unidades.lua` | Sistemas de unidades y combinación por magnitud |
| `main.lua` | Conecta los eventos de la calculadora |

Un módulo es una tabla: `datos` (campos, opciones y tablas con su unidad, límites y condición `si`), `modelo` (dibujo),
`calc(d, r, paso)` y `vistas` (gráficos). La interfaz se arma sola a partir de esa tabla.

Convenciones: m, m³/s, kPa, kW y segundos por dentro, g = 9.81 m/s²; `ui/unidades` convierte al mostrar. Los cálculos largos
llaman a `paso`, así ESC puede cancelarlos.
