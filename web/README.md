# Versión web

Versión para computadora, tableta y teléfono de las apps. Los cálculos los hacen los mismos archivos Lua de la calculadora, sin copiarlos a mano; solo la interfaz es nueva.

- Una carpeta por app (`motor.json` se genera, no se edita). `redes/` es el editor de redes de tuberías de Fluidos II.
- `materiales/`: copia de la app de estudio del repo `pryecto_materiales`, con la estética de las demás (`fuente/materiales.css`) y fechas de examen que pone cada estudiante (`fuente/materiales-fechas.js`). No se edita: se rehace con `python3 -I web/fuente/materiales.py <clon>`.
- `comun/`: piezas compartidas. `modulos.js` es la pantalla de las apps por temas (Canales, Suelos, Suelos II, Fluidos I y II, Irrigaciones) y `taller.js` la de dibujo (Pórticos, Modal 3D y redes). Estructural tiene la suya. `diagramas.js` son los controles de los diagramas de esfuerzos (relleno, valores y escala automática o fija) de las tres apps de estructuras; en Pórticos y Modal 3D los dibuja `fuente/diagramas.lua`.
- `fuente/`: puentes entre el Lua y la página, y `construir.py`, con la lista de apps y los archivos Lua que usa cada una.

Después de cambiar el código Lua de una app: `python3 -I web/fuente/construir.py`

Para verla en la computadora: `python3 -m http.server` en la raíz del repo y abrir `http://localhost:8000/web/`.

Incluye [wasmoon-lua5.1](https://www.npmjs.com/package/wasmoon-lua5.1) (MIT) y Fira Sans (OFL); sus licencias están en `comun/`.
