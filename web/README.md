# Versión web

Versión para computadora, tableta y teléfono de las apps. Los cálculos los hacen los mismos archivos Lua de la calculadora, sin copiarlos a mano; solo la interfaz es nueva.

- Una carpeta por app (`motor.json` se genera, no se edita). `redes/` es el editor de redes de tuberías de Fluidos II.
- `materiales/`: copia de la app de estudio del repo `pryecto_materiales`, con la estética de las demás (`fuente/materiales.css`) y fechas de examen que pone cada estudiante (`fuente/materiales-fechas.js`). No se edita: se rehace con `python3 -I web/fuente/materiales.py <clon>`.
- `comun/`: piezas compartidas. `modulos.js` es la pantalla de las apps por temas (Canales, Suelos, Suelos II, Fluidos I y II, Irrigaciones) y `taller.js` la de dibujo (Estructural, Modal 3D y redes). `diagramas.js` son los controles de los diagramas de esfuerzos (relleno, valores y escala automática o fija) de Estructural y Modal 3D; los dibuja `fuente/diagramas.lua`.
- `estructural/`: reúne lo que en la calculadora son dos apps. Dibuja y calcula el motor de Pórticos (`motor.json`; por dentro la app se sigue llamando `porticos`) y los 27 métodos paso a paso los hace el de Estructural v2 (`metodos.json`, que se descarga al abrir esa parte; pantalla en `metodos.js`). `fuente/union.lua` pasa el modelo de uno al otro, abre los archivos de la versión anterior y agrega plantillas. Prueba: `lua5.1 web/fuente/pruebas/union.lua`. `porticos/` solo lleva a `estructural/`.
- `fuente/solidos2.lua`: plantillas «Mecánica del Sólido II» de Estructural, con los 15 tipos de armadura y los límites del proyecto del puente de cartón (IC-0610). Prueba: `lua5.1 web/fuente/pruebas/solidos2.lua`. Una plantilla llamada «Tema: nombre» se agrupa en una sola tarjeta; sus textos van en `cfg.grupos` de `app.js`.
- `fuente/`: puentes entre el Lua y la página, y `construir.py`, con la lista de apps y los archivos Lua que usa cada una.
- Exportar datos: `comun/exportar.js` arma el Excel (.xlsx), los CSV y lo que se copia, sin bibliotecas ni servidor. Las tablas salen de `API.exportar` (`fuente/puente-exportar.lua`, para las apps de dibujo) y, en las apps por temas, de `tablas()` en `comun/modulos.js`. Una tabla es `{ nom, cab, filas, nota }`.
- Términos: `comun/terminos.js` explica cada símbolo, sigla, campo y opción. De ahí salen las notas de los resultados, la ayuda de los campos y las leyendas «Qué significa...». Al agregar un dato, una columna o un cálculo, agregue su línea ahí; si un símbolo cambia de sentido en un cálculo, va en la sección de ese módulo.
- `fuente/modal3d-diseno.lua` (solo Modal 3D web): excentricidad accidental, reacciones del sismo y combinaciones de diseño con sismo (CSCR 2010), en pantalla, tablas, paso a paso y exportación. Prueba, desde la raíz y después de `construir.py`: `lua5.1 web/fuente/pruebas/diseno.lua`
- `comun/menus.js` y `menus.css`: pantalla de escritorio (barra de menús, iconos, barra de estado, atajos, aviso de modelo bloqueado y marco de dos vistas). Es opcional: cada app la pide con `cfg.menus`, `cfg.iconos`, `cfg.dosVistas` y `cfg.bloqueo`. `fuente/modal3d-vistas.lua` guarda la cámara y el resultado de cada vista. Pruebas, desde la raíz y después de `construir.py`: `lua5.1 web/fuente/pruebas/vistas.lua` y `node web/fuente/pruebas/menus.cjs` (cada orden del motor está en un menú u omitida a propósito).
- `videos/`: video de uso de cada app (MP4, portada y subtítulos), que `videos.js` abre desde la página de entrada. La narración se generó con [Supertonic 3](https://huggingface.co/Supertone/supertonic-3), un modelo de inteligencia artificial.

Después de cambiar el código Lua de una app: `python3 -I web/fuente/construir.py`

Para verla en la computadora: `python3 -m http.server` en la raíz del repo y abrir `http://localhost:8000/web/`.

Incluye [wasmoon-lua5.1](https://www.npmjs.com/package/wasmoon-lua5.1) (MIT) y Fira Sans (OFL); sus licencias están en `comun/`.
