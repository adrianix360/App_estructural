# App Estructural v2: funciones pendientes

Lista para llegar al nivel de la app de referencia (ESTRUCTURAS H TI de SolverHPV), según lo que publica su ficha.
Se marca `[x]` lo que ya está en esta versión. Los métodos se programan en el orden de los grupos.

## Ya incluido en la v2.7

- [x] Todo lo de Estructural v1.1: vigas, marcos y cerchas, apoyos, resortes, asentamientos, temperatura, rótulas, reacciones,
      N, V, M, deformada, tabla, ecuaciones por tramo, clasificación, deshacer, ejemplos y modelos guardados
- [x] Pestañas Estructura, Diagramas y Memoria
- [x] Memoria por capítulos con índice, matrices y tablas
- [x] **Método 1 de 26: rigidez matricial**, paso a paso
- [x] **Método 2 de 26: fuerzas (flexibilidad)**, con redundantes automáticas o elegidas, hasta grado 12
- [x] **Método 3 de 26: pendiente-deflexión**, con desplazamiento lateral, hasta 12 incógnitas
- [x] **Método 4 de 26: Hardy Cross**, con desplazamiento lateral y precisión a elegir
- [x] **Método 5 de 26: Kani**, con desplazamiento lateral y precisión a elegir
- [x] **Método 6 de 26: Takabeya**, con desplazamiento lateral y precisión a elegir
- [x] **Método 7 de 26: tres momentos**, para vigas continuas, con asentamientos y voladizos
- [x] **Método 8 de 26: Castigliano (trabajo mínimo)**, con redundantes a elegir
- [x] **Método 9 de 26: doble integración**, para vigas
- [x] **Método 10 de 26: Macaulay**, para vigas de EI constante, también con rótulas
- [x] **Método 11 de 26: área-momento**, para vigas
- [x] **Método 12 de 26: viga conjugada**
- [x] **Método 13 de 26: trabajo virtual**, en cualquier estructura, con punto, dirección y términos a elegir
- [x] **Método 14 de 26: energía de deformación**, con comprobación de Clapeyron
- [x] **Método 15 de 26: Castigliano para deflexiones**, con fuerza ficticia Q
- [x] **Método 16 de 26: equilibrio y estabilidad**, también para estructuras inestables: muestra el mecanismo
- [x] **Método 18: nudos**, para cerchas isostáticas, con barras de fuerza cero
- [x] **Método 19: secciones (Ritter)**, eligiendo barra y corte
- [x] **Método 17: matriz de equilibrio y Henneberg** (sustitución de una barra en cerchas complejas)
- [x] **Método 20: cargas verticales (aproximado)**, para pórticos rectangulares
- [x] **Método 21: portal (aproximado)**, con reparto 1:2:1 o por ancho tributario
- [x] **Método 22: voladizo (aproximado)**, con áreas reales o iguales
- [x] **Método 23: líneas de influencia**, con gráfica, máximos y áreas
- [x] **Método 24: cierre de holgura**, con punto, sentido y tamaño a elegir
- [x] **Método 26: esfuerzos en una sección**, por la izquierda y por la derecha del corte
- [x] **Método 25: condición de cortante** de cada piso, con la deriva. Con este quedan los 26
- [x] **Plantillas con vista previa**: viga, pórtico, cercha (Pratt, Howe, Warren) y arco (Menú, Archivo)
- [x] **Propiedades**: EI relativo, barra rígida, barra resorte, y catálogo de material y sección por medidas
- [x] **Apoyos**: rodillo inclinado con ángulo, guías horizontal y vertical
- [x] **Cargas**: puntual inclinada, por proyección, momento repartido y error de fabricación
- [x] **Grilla X Y** con separaciones propias, ejes rotulados y cursor que se pega a los cruces
- [x] **Sección variable** (lineal, parabólica o con cartelas): divide la barra en tramos y estima el error
- [x] **Deformación por cortante** (Timoshenko), opcional: Ajustes > Cortante
- [x] **Buscar x**: lista los puntos donde N, V, M, θ o y toman un valor y lleva el cursor ahí
- [x] **30 sistemas de unidades**: N, kN, kgf, tf, lbf o kip con mm, cm, m, in o ft, también en la Memoria
- [x] **Tema oscuro**, en Ajustes; se guarda con el documento
- [x] **Resultados en letras**: reacciones, V(x), M(x), máximos y flechas como 5wL/8 o 9wL²/128
- [x] **Inglés** en menús, diálogos y resultados, en Ajustes
- [x] Comprobación con el CAS del sistema de ecuaciones de cada método
- [x] Operaciones en los campos numéricos (`2*3`, `5/2`, `sqrt(2)`)

## Grupo A. Hiperestáticas (completo)

- [x] 2. Método de las fuerzas (flexibilidad), eligiendo las redundantes
- [x] 3. Pendiente-deflexión
- [x] 4. Hardy Cross
- [x] 5. Kani
- [x] 6. Takabeya
- [x] 7. Tres momentos
- [x] 8. Castigliano, segundo teorema

## Grupo B. Deflexiones y energía (completo)

Aquí el CAS sirve más: integra tramo por tramo y muestra la expresión.

- [x] 9. Doble integración
- [x] 10. Macaulay
- [x] 11. Área-momento
- [x] 12. Viga conjugada
- [x] 13. Trabajo virtual, eligiendo nudo, dirección y términos (M, M+N, M+N+V)
- [x] 14. Energía de deformación
- [x] 15. Castigliano, primer teorema

## Grupo C. Cerchas y estabilidad (completo)

- [x] 16. Equilibrio y estabilidad
- [x] 17. Matriz de equilibrio y Henneberg
- [x] 18. Método de los nudos
- [x] 19. Método de las secciones (Ritter)

## Grupo D. Métodos aproximados (pórticos rectangulares) (completo)

- [x] 20. Cargas verticales
- [x] 21. Portal
- [x] 22. Voladizo

## Grupo E. Otras consultas (completo)

- [x] 23. Líneas de influencia
- [x] 24. Cierre de holgura
- [x] 25. Condición de cortante (como cortante de piso en pórticos; se puede ampliar a "dónde V = 0")
- [x] 26. Esfuerzos en una sección

## Grupo F. Modelado (completo)

- [x] Plantillas con vista previa: viga de varios tramos, pórtico de vanos por pisos, cercha Pratt, Howe y Warren, arco
- [x] Grilla X Y con separaciones propias (hoy hay rejilla uniforme con snap)
- [x] Barras: arco (poligonal, desde Plantillas), resorte y rígida
- [x] Barras de sección variable
- [x] Apoyos: rodillo inclinado y guías
- [x] Cargas: momento repartido, por proyección horizontal o vertical, puntual inclinada y error de fabricación
- [x] Propiedades: EI relativo, y catálogo de material y sección
- [x] Deformación por cortante (M+N+V en los métodos de energía)

## Grupo G. Resultados e interfaz (completo)

- [x] "Buscar x": dónde N, V, M, θ o y toma un valor dado (tecla W en Diagramas)
- [x] 30 sistemas de unidades (6 de fuerza por 5 de longitud)
- [x] Tema oscuro (Ajustes > Tema)
- [x] Inglés en menús, diálogos, avisos y resultados (la Memoria paso a paso sigue en español)

## Extra, fuera de la referencia

- [x] Resultados en letras (`w`, `P`, `L`) en vigas y pórticos pequeños (el CAS solo comprueba)

## Pruebas finales en la calculadora

- [ ] Que las tres pestañas y la Memoria se lean bien, sin textos cortados ni símbolos raros (θ, √, Σ, κ, ε, ³, ⁴, ≈)
- [ ] Que "Comprobar CAS" conteste y cuánto tarda con 3, 6 y 12 grados de libertad
- [ ] Qué escriben las teclas √, π y x² dentro de un campo
- [ ] Que las ecuaciones por tramo digan "Motor: CAS"
- [ ] Velocidad con unos 20 nodos
- [ ] Que el archivo cargue y abra sin aviso de memoria (es el primer paso: pesa más de 300 KB)
- [ ] Tema oscuro, inglés y otras unidades: que se vean bien y se conserven al guardar y reabrir
- [ ] Resultados en letras: que ⁴ y las fracciones se lean bien y que la tecla x conteste
