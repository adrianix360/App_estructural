# Organización del código

`tools/build.py` une `src/` en `build/app.lua` (con su propio `require`) y Luna lo empaqueta en `App_Porticos.tns`.

| Archivo | Qué hace |
|---|---|
| `core/modelo.lua` | Datos del modelo, edición (partir, dividir, borrar), plantillas y combinaciones |
| `core/seccion.lua` | Propiedades de secciones |
| `core/cargas.lua` | Convierte cada carga en pedazos polinómicos en ejes locales |
| `core/expr.lua` | Lee f(x) escritas por el usuario |
| `core/barra.lua` | Rigidez de barra, liberaciones, brazos, rigidez geométrica |
| `core/perfil.lua` | Sistema LDLᵗ por perfil |
| `core/motor.lua` | Análisis: ensamblaje, estados, polinomios de N, V, M, θ, Δ, P-Delta y carga crítica |
| `core/influencia.lua` | Líneas de influencia, trenes, HL-93 y envolventes |
| `core/memoria.lua` | Capítulos del método paso a paso |
| `ui/estado.lua` | Modelo abierto, selección, deshacer, tareas largas por partes |
| `ui/lienzo.lua` | Dibujo del modelo, cargas y resultados |
| `ui/paneles.lua` | Definiciones, tablas, detalle y formularios de análisis |
| `ui/herramientas.lua` | Menús, teclas, dibujo y asignaciones |
| `ui/dialogo.lua`, `ui/visor.lua` | Formularios y páginas con pestañas |
| `main.lua` | Conecta los eventos de la calculadora |

Convenciones: kN, m y rad por dentro (`ui/unidades` convierte al mostrar); las barras van de izquierda a derecha, o de abajo
hacia arriba. Las líneas de influencia salen de un solo sistema por efecto (campo adjunto), no de mover la carga.
Los cálculos largos ceden el control con `E.paso`, así ESC puede cancelarlos.
