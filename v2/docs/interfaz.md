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
- E, A, I, canto y desplazamientos: métrico como hoy (GPa, cm², cm4, cm, mm; con kgf y tf, kgf/cm²); inglés: ksi (psi con lbf), in², in4, in, in.
  Los tres sistemas actuales quedan idénticos. Temperatura: °C en métrico, °F en inglés (diferencias: ×9/5).
- Se elige fuerza y luego longitud; Q recorre los favoritos (los tres actuales y kip-ft). Entradas y formularios, valores por omisión, ejes, grilla,
  catálogo, sección variable, plantillas, Tabla, Ecs, Memoria y CAS usan el sistema elegido. Ningún "m", "cm" o "kN" escrito fijo.

## 3. Tema oscuro

Un módulo `ui/tema.lua` es el único que llama a `setColorRGB`: `T.col(gc, r, g, b)`. En claro, devuelve el color igual; en oscuro, lo traduce con una
tabla para los colores con papel definido (fondo, rejilla, textos, barras, cargas, diagramas, selección) y una regla de luminosidad para el resto.
Contraste mínimo de texto 4.5:1 y de líneas 3:1 sobre su fondo.

## 4. Inglés

Alcance pendiente de la decisión de Adrián.

## 5. Resultados en letras

Vigas de pocos tramos: reacciones y ecuaciones con `w`, `P`, `L`, `a` por superposición con el motor numérico y fracciones; el CAS solo simplifica.
