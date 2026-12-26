# Resultados e interfaz (grupo G): diseño

Regla general: con las opciones por omisión (kN-m, tema claro, español) nada cambia respecto a la v2.7.
Las preferencias (unidades, tema, idioma) se guardan con el documento junto al modelo, pero no son parte del modelo ni se deshacen.

## 1. Buscar x

En Diagramas (menú Vista > Buscar x y tecla W; sin botón: la barra de Diagramas está completa): "¿dónde N, V o M vale tanto?" (también θ e y local).

- Datos: magnitud (N, V, M, θ, y), valor en las unidades actuales (0 por omisión), alcance (barra activa o todas).
  Con EI relativo, θ e y van ×1/EI.
- Respuesta: lista de barra y x (con x/L y el valor), exacta desde los polinomios por tramo (`core/esfuerzos`, `poly.roots_in`), sin muestreo.
  - Un salto (fuerza o momento puntual) que cruza el valor se lista como "salto: de a a b".
  - Un tramo donde la magnitud es constante e igual al valor se lista como intervalo "x de a a b", no como puntos.
  - Los extremos compartidos por dos tramos no se repiten.
  - Si solo un lado de un salto vale lo buscado, el punto se marca "(izq.)" o "(der.)" y el cursor muestra ese lado.
- Sin soluciones: dice el rango de la magnitud (mín. y máx.) en el alcance, para orientar.
- Elegir una línea lleva el cursor de la vista a esa barra y a esa x. El valor mostrado ahí debe ser el buscado.

## 2. Unidades

Sistema = fuerza × longitud: N, kN, kgf, tf, lbf, kip × mm, cm, m, in, ft (30 sistemas). El modelo sigue siempre en kN y m.

- Coherencia obligatoria: momento = fuerza·longitud, carga = fuerza/longitud, rigideces igual. La Memoria opera con esos números, así que
  cada cuenta escrita debe cerrar en los 30.
- E depende de la **fuerza**: GPa con N y kN, kgf/cm² con kgf y tf, psi con lbf, ksi con kip.
- A, I, canto, desplazamientos y temperatura dependen de la **longitud**: con mm, cm o m van cm², cm4, cm, mm y °C; con in o ft, in², in4, in, in y °F
  (diferencias ×9/5). Giros en mrad. Excepción: N-m es SI puro (Pa, m², m4, m, rad). Los sistemas kN-m, N-m y tf-m quedan idénticos a la v2.7.
- Menú en dos pasos: fuerza y después longitud, con el actual marcado (ESC en cualquiera no cambia nada). Q recorre los favoritos:
  kN-m, N-m, tf-m, kip-ft.
- Entradas y formularios, valores por omisión (redondos en cada sistema), ejes, rejilla, snap, grilla, zoom, catálogo, sección variable, plantillas,
  Tabla, Ecs, Memoria y CAS usan el sistema elegido. Un campo sin tocar devuelve el valor exacto, sin redondeo de ida y vuelta.
- Límite: con EI relativo **y** resortes (rigidez real), la Memoria va en m y lo dice. Las propiedades por omisión de una barra nueva
  (E, A, I) son las mismas en todos los sistemas, sin redondear a cada unidad.

## 3. Tema oscuro

Un módulo `ui/tema.lua` es el único que llama a `setColorRGB`: `T.col(gc, r, g, b)` recibe el color del tema claro. En claro pasa igual; en oscuro lo
traduce con una tabla para los colores con papel definido (fondo, rejilla, textos, barras, cargas, diagramas, selección) y una regla de luminosidad
para el resto (calculada una vez por color). `T.fijo` es para el texto blanco sobre barra de título, botón principal y fila elegida.

- Se elige en Ajustes > Tema claro / oscuro (menú con marca), con efecto inmediato. Sin tecla.
- Se guarda con el documento (`cfg.tema`), no pasa por deshacer; un documento sin ese dato abre en claro.
- Contraste mínimo de texto 4.5:1 y de líneas 3:1 sobre lo que tienen debajo (`tests/test_tema.lua`). La rejilla y el área bajo las gráficas de la
  Memoria son tenues a propósito.
- Formularios (catálogo, sección variable, plantillas): un valor aceptado sin tocar no pasa a otro sistema de unidades (salvo entre kN-m, N-m y tf-m);
  allí se propone de nuevo un valor por omisión redondo. Lo tecleado sí se recuerda y se convierte.

## 4. Inglés

Menús, diálogos, avisos, errores, barra de estado, ayuda, leyenda, Diagramas, Tabla y Ecs. La Memoria paso a paso (la hoja, su cabecera y los títulos de
capítulo del índice) queda en español; sus botones, avisos en la barra, opciones y menú de métodos van en inglés. El español es el idioma por omisión y el
del código.

- Se elige en Ajustes > Idioma / Language (menú con marca), con efecto inmediato, incluido el menú de la calculadora (`toolpalette` se vuelve a registrar).
  Se guarda con el documento (`cfg.idioma`), no pasa por deshacer; un documento sin ese dato abre en español. La pestaña Memoria se llama «Solution».
- `ui/idioma.lua`: `I.t(s)` devuelve la traducción si el idioma es inglés y `s` tal cual en español. Diccionario `español<TAB>inglés`; en la clave, `#` es un
  número, `{` un texto que también se traduce y `}` un dato del usuario, y el inglés los repite en el mismo orden. Con caché por texto.
- Se traduce donde el texto entra a pantalla: en inglés `on.paint` dibuja con `I.gc(gc)`; `D.ajustar`, `recortar` y la barra de estado traducen antes de
  partir o recortar. El código sigue comparando los textos en español.
- Los datos que escribe el usuario (nombres de modelos) no se traducen (`I.crudo`, o `crudo = true` en `D.menu`). Las teclas no cambian.
- Un texto sin traducción sale en español: `tests/test_idioma.lua` recorre las pantallas (`tests/recorrido_idioma.lua`) y exige que no quede ninguno,
  que quepan y que ninguna entrada del diccionario sobre. Un texto nuevo en pantalla necesita su entrada.

## 5. Resultados en letras

Método extra de la Memoria (`metodos/letras.lua`, id `letras`; va al final del menú como "Extra: Resultados en letras"): fórmulas con las cargas y la luz en letras,
para vigas y pórticos pequeños.

- **Letras**: L = luz de referencia (la barra más larga, o la elegida en la opción `L`); cada carga recibe una letra: w (repartida), P (puntual), M0 (momento). Cargas de igual tipo
  y valor comparten letra; las que son múltiplo sencillo (p/q con p ≤ 12, q ≤ 6) se escriben como 2P o w/2; las demás son P1, P2… (momentos M1, M2…). Sin subíndices Unicode.
  Cada componente de una carga nodal o inclinada es una fuerza P. Se muestra la tabla letra = valor en las unidades activas.
- **Cómo**: superposición, sin CAS: una solución por letra con valor 1, L = 1 y EI = 1. Las barras no cambian de longitud (multiplicadores sobre la rigidez de `S.sistema`).
  Cada coeficiente se escribe como fracción (denominador ≤ 10000, error relativo ≤ 1e-9); si no la hay, con 4 cifras y ≈. En pórticos se dice que las barras se toman sin cambio de longitud.
- **Capítulos**: Datos y letras; Reacciones; V(x) y M(x) por barra y tramo (x desde el primer nodo); Momentos máximos (una letra: fórmula; varias: con los números actuales);
  Flechas y giros (flecha máxima de cada barra, giros y desplazamientos de nodos con EI en letra); Comprobación (sustitución contra el motor y equilibrio en letras).
  En pórticos el motor de referencia se resuelve con las áreas × 10000.
- **CAS**: tecla x: `expand` de cada suma de equilibrio simbólico, que debe dar 0 (solo con coeficientes exactos). Va en `doc.cas`.
- **No aplica** (con motivo): temperatura, error de fabricación, asentamientos, resortes, rodillo inclinado, barras de cercha o rígidas, momento repartido, E, I o A distintos,
  cortante de Timoshenko, más de 5 letras o más de 6 barras; y con barras inclinadas o cargas en X global sobre barras, si V o M no salen como fracciones.
