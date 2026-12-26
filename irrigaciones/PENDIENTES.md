# Pendientes de App Irrigaciones

## Probar en la calculadora real (Adrián)
1. Abrir `App_Irrigaciones.tns` y ver si carga sin error de memoria.
2. Agua para riego, Demanda: revisar la tabla de cultivos por mes (se desplaza hacia los lados) y los gráficos con TAB.
3. Captación, Bocatoma: pasar por las cuatro pestañas y acercar el dibujo con +.
4. Conducción, Rápida: ver si el cálculo punto a punto se siente lento.
5. Llenar un módulo con datos propios y abrir Proyecto para ver el informe.
6. Guardar el documento, cerrarlo y volver a abrirlo: los datos deben seguir ahí.
7. Resolver un ejercicio ya hecho en clase y comparar.

## Decisiones que tomó Claude (se pueden cambiar)
- Nombre "App Irrigaciones", carpeta `irrigaciones/`, y solo sistema internacional.
- Cada módulo abre con un ejemplo resuelto. Esos datos no cuentan como propios en Proyecto.
- El método por defecto de cada módulo se cambia en sus opciones (por ejemplo, ETo por Penman-Monteith o Hargreaves).

## Fórmulas por confirmar con su libro o profesor
Se escribieron de memoria técnica y no se pudieron cotejar con una fuente:
- Coeficiente de descarga de Rehbock para la cresta redondeada.
- Sumergencia mínima del sifón (Polikov y Krochin).
- Límite entre flujo escalonado y rasante en las gradas.
- Recomendaciones de detalle del USBR para la toma con tubo.
- Velocidades de sedimentación de la tabla de Arkhangelski en el desarenador.

## Límites conocidos
- Es para diseño preliminar: no diseña el acero ni revisa el concreto de las obras.
- El desarenador es de lavado intermitente; no hay de lavado continuo.
- El aliviadero lateral supone energía constante a lo largo de la cresta y solo resuelve flujo subcrítico.
- Los Kc de la tabla son los generales de FAO 56, sin ajuste por viento y humedad del sitio.
- Solo está en español.
