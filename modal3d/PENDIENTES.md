# Pendientes de App Modal 3D

## Probar en la calculadora real (Adrián)
1. Abrir `App_Modal_3D.tns` y ver si carga sin error de memoria.
2. Archivo, Plantillas, Edificio: R (deformada), O (modos), espacio (animar), Z (sismo). Anotar cuánto tarda.
3. Dibujar un pórtico con el touchpad (B), poner apoyos (P) y carga (C), y ver M.
4. Plantilla Muro: tecla L, M22.
5. Guardar el documento, cerrarlo y volver a abrirlo.

## Funciones que faltan
- Combinar en la app el sismo espectral con las cargas de gravedad (envolvente de diseño) y la regla del 30 %.
- Reacciones del sismo espectral (hoy se ven por caso o combinación).
- Excentricidad accidental en el sismo espectral (en el estático sí está).
- Factores fR y casos de techo del código en las combinaciones generadas: se escriben a mano.

## Límites conocidos
- La torsión por el método de pórticos planos difiere cerca de 3 % del modelo 3D en el edificio de ejemplo.
- En muros de láminas, los desplazamientos difieren 1 a 2 % de OpenSees y un periodo hasta 5 %: los elementos son distintos.
- El Código Sísmico nuevo, oficializado en diciembre de 2026, no está incluido.
