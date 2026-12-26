# Pendientes de App Pórticos

## Probar en la calculadora real (Adrián)
1. Abrir `App_Porticos.tns` y ver si carga sin error de memoria.
2. Archivo, Plantillas, Pórtico: R, D, espacio (animar), M, clic en una viga. Anotar cuánto tarda R.
3. Dibujar un pórtico con el touchpad (B), poner apoyos (P) y carga (C), y ver M.
4. Plantilla Ejercicio completo: G y recorrer los capítulos con TAB.
5. Plantilla Puente: I, luego O (HL-93).
6. Guardar el documento, cerrarlo y volver a abrirlo.

## Decisiones que tomó Claude (se pueden cambiar)
- Nombre "App Pórticos", carpeta `porticos/`.
- Camión de norma incluido: HL-93 de AASHTO LRFD, con 33 % de impacto. El tren propio se edita en Definir, Trenes.
- Combinaciones incluidas: Costa Rica 2010 y ASCE 7-22. El factor de carga temporal con sismo queda en 0.5 y se puede cambiar.
- Signo de M en columnas como SAP2000 por defecto.

## Funciones que faltan
- Sección variable a lo largo de la barra y barras curvas.
- Vista de la sección con sus esfuerzos.
- Combinar en una sola envolvente la carga móvil con las demás cargas.
- Fatiga, deflexión por carga móvil y otros camiones de norma.
- Diseño de elementos: no está previsto; la app solo analiza.

## Límites conocidos
- Las cargas funcionales se aproximan por tramos de quinto grado; al dividir una barra que las tiene, pasan a trapecios
  cortos que conservan la resultante.
- P-Delta usa la rigidez geométrica: con axiales cercanos al pandeo conviene dividir las barras (Dibujar, Dividir).
- Máximo 10 casos de carga.
