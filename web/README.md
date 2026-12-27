# Versión web

Versión para computadora, tableta y teléfono de las apps. Los cálculos los hacen los mismos archivos Lua de la calculadora, sin copiarlos a mano; solo la interfaz es nueva.

- `estructural/`, `canales/`, `suelos/`: una carpeta por app (`motor.json` se genera, no se edita).
- `materiales/`: copia de la app de estudio del repo `pryecto_materiales`; se rehace con `python3 -I web/fuente/materiales.py <clon>`.
- `comun/`: piezas compartidas (motor, gráficos, estilos, íconos y letra).
- `fuente/`: puentes entre el Lua y la página.

Después de cambiar el código Lua de una app: `python3 -I web/fuente/construir.py`

Para verla en la computadora: `python3 -m http.server` en la raíz del repo y abrir `http://localhost:8000/web/`.

Incluye [wasmoon-lua5.1](https://www.npmjs.com/package/wasmoon-lua5.1) (MIT) y Fira Sans (OFL); sus licencias están en `comun/`.
