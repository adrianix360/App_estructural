// app.js - Modal 3D: botones y textos de la app sobre la pantalla común de dibujo (comun/taller.js).
import { iniciar } from '../comun/taller.js';
import { conectarTablas } from '../comun/tablas.js';

const A = (n, i, g, it, x) => ({ n, i, m: [g, it], ...x });
const tablas = conectarTablas();

iniciar({
  id: 'modal3d', nom: 'Modal 3D', lienzo: 'Dibujo de la estructura en tres dimensiones',
  deshacer: ['Modelo', 'Deshacer', 'Rehacer'], borrar: ['Asignar', 'Borrar'], resultado: ['Análisis', 'Modos de vibración'], pasos: ['Result.', 'Procedimiento...'],
  alIniciar: tablas.alIniciar, info: tablas.info,
  lineas: ['barra'], comp: ['Result.', 'Láminas...'], fuente: 'Modo, caso o combinación',
  vistas: (s) => (s.tipo === 'XZ' ? [['3D', '3D'], ['XZ', 'Frente']] : s.tipo === 'XY' ? [['3D', '3D'], ['XY', 'Planta']] : [['3D', '3D'], ['XY', 'Planta'], ['XZ', 'Frente'], ['YZ', 'Lado']]),
  herr: [
    { n: 'Elegir', i: 'mano', m: 'sel', es: (s) => !s.res && s.tool === 'sel' }, { n: 'Barra', i: 'barra', m: ['Modelo', 'Barra'], es: (s) => !s.res && s.tool === 'barra' && !s.sub },
    { n: 'Armadura', i: 'biela', m: ['Modelo', 'Barra de armadura'], es: (s) => !s.res && s.tool === 'barra' && !!s.sub }, { n: 'Losa o muro', i: 'losa', m: ['Modelo', 'Losa o muro'], es: (s) => !s.res && s.tool === 'area' },
  ],
  diags: [
    { n: 'Modos', c: '#2d3748', m: ['Análisis', 'Modos de vibración'], es: (r) => r.fuente === 'modo' && r.que === 'def' }, { n: 'Sismo', c: '#a34700', m: ['Análisis', 'Sismo espectral'], es: (r) => r.fuente === 'sismo' && r.que === 'def' },
    { n: 'Deformada', c: '#b3009a', m: ['Result.', 'Deformada'], es: (r) => r.que === 'def' && !['modo', 'sismo'].includes(r.fuente) }, { n: 'Reacciones', c: '#1f7a43', m: ['Result.', 'Reacciones'], es: (r) => r.que === 'reac' },
    { n: 'Axial', c: '#8c32be', m: ['Result.', 'Axial N'], es: (r) => r.que === 'N' }, { n: 'Cortante', c: '#c0262d', m: ['Result.', 'Cortante V2'], es: (r) => r.que === 'V2' || r.que === 'V3' }, { n: 'Momento', c: '#1446e1', m: ['Result.', 'Momento M3'], es: (r) => r.que === 'M3' || r.que === 'M2' },
  ],
  componentes: [['N', 'Axial', 'Axial N'], ['T', 'Torsión', 'Torsión T'], ['V2', 'Cortante 2-2', 'Cortante V2'], ['V3', 'Cortante 3-3', 'Cortante V3'], ['M2', 'Momento 2-2', 'Momento M2'], ['M3', 'Momento 3-3', 'Momento M3']].map(([que, n, it]) => ({ que, n, m: ['Result.', it] })),
  vacio: 'Empiece con un edificio listo y cámbiele las medidas, o elija Barra para dibujar sobre la cuadrícula.',
  pideSel: 'Arrastre para girar el dibujo. Toque nodos, barras o losas para ponerles apoyos, cargas o sección.',
  pista: 'Arrastre para girar. Toque una barra para leer sus esfuerzos.',
  resumen: (s) => `${s.nn} nodos, ${s.nb} barras${s.nl ? ` y ${s.nl} losas o muros` : ''}`,
  cuantos: (q) => [q.n && `${q.n} nodo${q.n > 1 ? 's' : ''}`, q.b && `${q.b} barra${q.b > 1 ? 's' : ''}`, q.l && `${q.l} lámina${q.l > 1 ? 's' : ''}`].filter(Boolean).join(', '),
  guia: (s) => (s.tool === 'barra' ? (s.sub ? 'Barra de armadura: marque sus dos extremos' : 'Barra: marque sus dos extremos') : s.modo === '3D' ? `Losa o muro: toque sus cuatro esquinas (van ${s.pts})` : 'Losa o muro: toque dentro de un cuadro'),
  seleccion: (s) => [
    ...(s.sel.n ? [A('Apoyo', 'apoyo', 'Asignar', 'Apoyos...'), A('Carga en el nodo', 'carga', 'Asignar', 'Carga en nudos...'), A('Peso adicional', 'mas', 'Asignar', 'Peso en nudos...')] : []),
    ...(s.sel.b ? [A('Carga en la barra', 'carga', 'Asignar', 'Carga en barras...'), A('Sección', 'seccion', 'Asignar', 'Sección...'), A('Rótulas y brazos', 'biela', 'Asignar', 'Conexiones, brazos...'), A('Brazos automáticos', 'barra', 'Asignar', 'Brazos automáticos')] : []),
    ...(s.sel.l ? [A('Carga por área', 'carga', 'Asignar', 'Carga en láminas...'), A('Espesor y tipo', 'losa', 'Asignar', 'Espesor y tipo...')] : []),
    ...(s.sel.b || s.sel.l ? [A('Dividir', 'menos', 'Asignar', 'Dividir...')] : []),
    A('Copiar', 'copiar', 'Asignar', 'Copiar...'), A('Borrar', 'borrar', 'Asignar', 'Borrar', { pel: true }),
  ],
  definir: () => [
    ['Medidas, secciones y materiales', [{ n: 'Editar en tablas', i: 'exportar', fn: tablas.abrir, larga: true }, A('Ejes y pisos', 'ventana', 'Modelo', 'Ejes y pisos...'), A('Secciones', 'seccion', 'Modelo', 'Secciones...'), A('Materiales', 'datos', 'Modelo', 'Materiales...'), A('Espesores de losas', 'losa', 'Modelo', 'Espesores...'), A('Nodo por coordenadas', 'punto', 'Modelo', 'Nudo exacto...'), A('Elegir por tipo', 'mano', 'Asignar', 'Seleccionar por tipo...')]],
    ['Cargas y sismo', [A('Casos de carga', 'carga', 'Modelo', 'Casos de carga...'), A('Combinaciones', 'mas', 'Modelo', 'Combinaciones...'), A('Combinaciones con sismo', 'mas', 'Modelo', 'Combinaciones con sismo...'), A('Masa sísmica', 'datos', 'Modelo', 'Masa sísmica...'), A('Espectro y norma', 'resultado', 'Análisis', 'Espectro y norma...'), A('P-Delta', 'signo', 'Análisis', 'P-Delta...'), A('Opciones de cálculo', 'datos', 'Análisis', 'Opciones de cálculo...')]],
    ['Vibraciones sin dibujar', [A('Un grado de libertad', 'onda', 'Análisis', 'Vibraciones (1 GDL)...'), A('Edificio de corte', 'onda', 'Análisis', 'Edificio de corte...')]],
  ],
  resultados: () => [
    ['Sismo', [A('Envolvente de diseño', 'resultado', 'Result.', 'Envolvente de diseño', { larga: true }), A('Derivas y cortantes por piso', 'pasos', 'Result.', 'Pisos: derivas, V...'), A('Espectro y norma', 'resultado', 'Análisis', 'Espectro y norma...'), A('Sismo estático', 'traer', 'Análisis', 'Sismo estático...'), A('Rigidez lateral', 'signo', 'Análisis', 'Rigidez lateral'), A('Sismo en el tiempo', 'onda', 'Análisis', 'Tiempo-historia...', { larga: true })], true],
    ['Más diagramas y tablas', [A('Tablas de resultados', 'pasos', 'Result.', 'Tablas...'), A('Esfuerzos en láminas', 'losa', 'Result.', 'Láminas...'),  A('Procedimiento', 'pasos', 'Result.', 'Procedimiento...')], true],
  ],
  panelEntra: [[/^Sismo estático/, 'Ver la deformada'], [/^Tiempo-historia/, 'Otro piso o animar']],
  ver: [['ext', 'Secciones reales', ['Ver', 'Secciones reales']], ['cargas', 'Cargas', ['Ver', 'Cargas']], ['ejes', 'Nombres de los ejes', ['Ver', 'Rótulos de ejes']], ['num', 'Números de nodos y barras', ['Ver', 'Números']], ['sec', 'Nombre de las secciones', ['Ver', 'Nombre de sección']], ['loc', 'Ejes de cada barra', ['Ver', 'Ejes locales']], ['cont', 'Colores en la deformada', ['Ver', 'Colores en deformada']]],
  nuevos: [{ n: 'Hoja en blanco', d: 'Edificio, marco o parrilla', m: ['Archivo', 'Nuevo...'], i: 'barra' }],
  notas: ['Vanos, pisos y muros a su medida', 'Marco de varios pisos', 'Cercha con cargas en los nodos', 'Vigas cruzadas con cargas', 'Empuje del suelo sobre un muro', 'Cerchas y columnas', 'Celosía con cargas laterales'],
  ayuda: ['#1. Arme la estructura', 'Lo más rápido es empezar con el edificio de la lista y cambiar vanos, pisos y luces. También puede dibujar: pase a Planta, Frente o Lado, elija Barra y arrastre de un punto a otro de la cuadrícula.', 'Para losas y muros, toque dentro de un cuadro de la cuadrícula en una vista plana. Las flechas junto al nombre cambian de piso o de eje.',
    '#2. Gire y acerque', 'En 3D, arrastre para girar. Con dos dedos, o con la rueda del ratón, mueve y acerca el dibujo.',
    '#3. Asigne', 'Con Elegir, toque nodos, barras o losas: el panel muestra los botones para ponerles apoyo, carga, sección o espesor.',
    'Con clic derecho (o dejando el dedo puesto) sobre un nodo o una barra ve sus datos, cargas y resultados.', 'Editar en tablas (ctrl+E) muestra el modelo como hojas de cálculo: se escribe, se pega desde Excel y se pulsa Aplicar.',
    '#4. Vea los resultados', 'Modos anima cada forma de vibrar y da su periodo y masa efectiva. Sismo usa el espectro de la norma que escoja. Deformada, Reacciones, Axial, Cortante y Momento muestran el caso o la combinación elegidos. Toque una barra para leer sus esfuerzos.', 'El panel elige la componente (axial, cortantes, torsión y momentos 2-2 y 3-3), el relleno, los valores y la escala. La automática se ajusta a cada resultado; con la fija usted escribe cuánto vale 1 m del dibujo y así compara casos.', 'Paso a paso muestra las matrices y las cuentas del análisis.',
    '#5. Diseño con sismo', 'En Cargas y sismo, Combinaciones con sismo: excentricidad accidental, parte de la otra dirección, f1 y el tipo de cada caso (CP, CT, CT de techo o empuje). Envolvente de diseño aplica las combinaciones del artículo 6.2.1 del Código Sísmico de Costa Rica 2010, con fR = 1, y muestra máximos y mínimos. Las láminas no se combinan con sismo.',
    '#Signos', 'Axial positivo es tensión. El momento se dibuja del lado en tensión. El eje 1 va a lo largo de la barra, el 2 hacia arriba en vigas y hacia X en columnas.'],
});
