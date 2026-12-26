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

Alcance pendiente de la decisión de Adrián.

## 5. Resultados en letras

Vigas de pocos tramos: reacciones y ecuaciones con `w`, `P`, `L`, `a` por superposición con el motor numérico y fracciones; el CAS solo simplifica.
