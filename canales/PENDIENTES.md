# Pendientes de App Canales

## Probar en la calculadora real (Adrián)
1. Abrir `App_Canales.tns`, ver la pantalla de inicio y cerrarla con ESC.
2. Flujo uniforme (SU2): R con el ejemplo; debe dar yn = 0.83081 m. Recorrer las pestañas con TAB.
3. En Sección, ENTER: ver la galería y elegir otra con las flechas.
4. Flujo variado, FG2 y obras, OB2: anotar cuánto tardan, son los cálculos más largos.
5. E en la pantalla de inicio: abrir un ejemplo de la lista.
6. Flujo crítico (EN1), ejemplo 5: abrir la tabla de puntos y cambiar uno.
7. Calcular SU2, abrir EN4 y pulsar C para traer la sección.
8. Guardar un caso con S, guardar el documento, cerrarlo y volver a abrirlo.

## Decisiones que tomó Claude (se pueden cambiar)
- Nombre "App Canales", carpeta `canales/`, solo en español.
- Se agregaron módulos que la app de referencia no anuncia: escalón y contracción (EN5) y revisión de un canal (DI2).
- Tercer sistema de unidades de laboratorio (cm, L/s) además de SI e inglés.
- Longitud del resalto: Sieñchin al iniciar en EN4; también USBR, 6.9(y2 - y1) y 6(y2 - y1).

## Límites conocidos
- Parshall sumergida: avisa, pero no corrige el caudal.
- Bakhmeteff usa los exponentes en el tirante medio, como en los libros; en tramos largos se aparta cerca de 1 a 2 % del
  valor exacto. Paso directo e integración gráfica con pocos tramos también se apartan cerca del tirante normal: el
  resultado incluye la longitud con 200 tramos para comparar.
- OB2 supone fondo de pendiente única entre los dos controles.
- Los perfiles en secciones con varios tirantes críticos usan el más alto si el control está sobre el más bajo.
- La rápida no calcula aireación ni ondas rodantes.
- El tipo III usa LB = 2.7·y2 en todo el rango de Froude (HEC-14 lo lee de una figura).
