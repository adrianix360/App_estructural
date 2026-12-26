# Pendientes de App Suelos

## Probar en la calculadora real (Adrián)
1. Abrir `App_Suelos.tns`, ver la pantalla de inicio y cerrarla con ESC.
2. Fases del suelo, Relaciones de fases: E, primer ejemplo, y recorrer las cuatro pestañas con TAB.
3. Granulometría, Tamizado: cargar el ejemplo de base y leer la curva con izquierda y derecha.
4. Escribir a mano un Proctor de 5 puntos y ver el gráfico.
5. Resolver Tamizado y Límites, abrir SUCS y pulsar T para traer los datos.
6. Laboratorio, I: informe integrado.
7. Guardar el documento, cerrarlo y volver a abrirlo.

## Decisiones que tomó Claude (se pueden cambiar)
- Nombre "App Suelos" y carpeta `suelos/`.
- Se agregó el ensayo de Gs con picnómetro, que no está en la app de referencia.
- Máximo de Proctor por parábola de los 3 puntos del pico; en el módulo se puede cambiar a polinomio de grado 2 o 3.
- g = 9.81 m/s² y agua de 1000 kg/m³; se cambian en Opciones.
- D10, D30 y D60 se interpolan con el diámetro en escala logarítmica.

## Fuera de esta versión
- Hidrómetro (sedimentación).
- Exportar el informe en hoja A4.
- Inglés: la app va solo en español.
- Consolidación, resistencia al corte, taludes, empujes y cimentaciones: corresponden a Suelos II.

## Límites conocidos
- La red de flujo no se dibuja: se escriben Nf, Nd y las caídas en cada punto.
- La subpresión se integra por trapecios entre los puntos escritos.
