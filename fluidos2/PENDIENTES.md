# Pendientes de App Fluidos II

## Probar en la calculadora real (Adrián)
1. Abrir `App_Fluidos_II.tns` y ver si carga sin error de memoria (pesa 106 KB).
2. Tecla 0, ejemplo 4 (dos mallas): R, luego L, T, G. Anotar si el cálculo tarda.
3. Tecla 0, ejemplo 8 (diámetros para caudales dados): es de los más lentos. Ver si ESC lo cancela.
4. Dibujar un sistema propio: K, un clic; B, dos clics; ENTER para los datos.
5. Meter una bomba en un tubo: M, 1, clic en el tubo.
6. J, golpe de ariete y perfil de flujo por tramos.
7. Cambiar unidades (menú Ver), guardar el documento, cerrarlo y volver a abrirlo.
8. Resolver un ejercicio ya hecho en clase y comparar.

## Decisiones
- Abastecimiento con la norma del AyA de Costa Rica (2017-281): la eligió Adrián. FMH = 1.8 se aplica sobre el caudal máximo
  diario, como dice la norma; el caudal de incendio se escribe a mano (lo fija Bomberos).
- Tomadas por Claude, se pueden cambiar: nombre "App Fluidos II", carpeta `fluidos2/`, unidades iniciales L/s, m, kPa y kW,
  y los costos de los diámetros comerciales, que son solo de ejemplo.

## Límites conocidos
- Los canales se resuelven en sus módulos (CA1 a CA4), no se dibujan en el mismo lienzo que los tubos.
- Las distancias del dibujo no cuentan: valen la longitud y las cotas escritas.
- Hardy Cross y Cornish no admiten reductoras, control de caudal ni máquinas dadas por potencia; el gradiente y el
  procedimiento general sí.
- Una turbina dada por potencia puede tener dos soluciones: se da la de mayor caudal.
- El diseño con diámetros comerciales reduce un tamaño por vez: da una solución económica, no siempre la mínima.
- La presión de los nudos es γ·(H - z), sin descontar V²/2g; la de los perfiles sí lo descuenta.
- El golpe de ariete es de un tubo con tanque y válvula, sin cavitación de la columna.
- Solo está en español.
