// app.js - Estructural: botones y textos de la app sobre la pantalla común de dibujo (comun/taller.js).
// Reúne lo que eran Estructural y Pórticos. id sigue siendo 'porticos': así se llaman su motor, su glosario y lo guardado en el navegador.
import { iniciar } from '../comun/taller.js';
import { crear } from './metodos.js';

const A = (n, i, g, it, x) => ({ n, i, m: [g, it], ...x });
const es = (t, b) => (s) => !s.res && s.tool === t && !!s.sub === !!b;

iniciar({
  id: 'porticos', nom: 'Estructural', archivo: 'estructural', anterior: 'ingcivil-estructural', metodos: crear, panelTecla: true,
  deshacer: ['Dibujar', 'Deshacer', 'Rehacer'], borrar: ['Dibujar', 'Borrar selección'], resultado: ['Mostrar', 'Momento M'], pasos: ['Analizar', 'Método paso a paso'],
  lineas: ['barra', 'vent'],
  herr: [
    { n: 'Elegir', i: 'mano', m: 'sel', es: es('sel') }, { n: 'Barra', i: 'barra', m: ['Dibujar', 'Barra'], es: es('barra') },
    { n: 'Biela', i: 'biela', m: ['Dibujar', 'Biela'], es: es('barra', true) }, { n: 'Nodo', i: 'punto', m: ['Dibujar', 'Nudo'], es: (s) => !s.res && s.tool === 'nudo' },
    { n: 'Ventana', i: 'ventana', m: ['Dibujar', 'Seleccionar con ventana'], es: (s) => !s.res && s.tool === 'vent' },
  ],
  diags: [
    { n: 'Reacciones', c: '#1f7a43', m: ['Mostrar', 'Reacciones'], es: (r) => r.que === 'reac' }, { n: 'Axial', c: '#8c32be', m: ['Mostrar', 'Axial N'], es: (r) => r.que === 'N' },
    { n: 'Cortante', c: '#c0262d', m: ['Mostrar', 'Cortante V'], es: (r) => r.que === 'V' }, { n: 'Momento', c: '#1446e1', m: ['Mostrar', 'Momento M'], es: (r) => r.que === 'M' },
    { n: 'Deformada', c: '#b3009a', m: ['Mostrar', 'Deformada'], es: (r) => r.que === 'def' },
  ],
  vacio: 'Elija Barra y arrastre de un punto a otro de la cuadrícula, o empiece con una estructura lista.',
  pideSel: 'Toque barras o nodos para ponerles apoyos, cargas o sección. Puede elegir varios a la vez.',
  pista: 'Toque una barra para ver sus diagramas y ecuaciones, o un nodo para ver sus desplazamientos. Si falta algún valor en el dibujo, acérquelo.',
  resumen: (s) => `${s.nn} nodos y ${s.nb} barras`,
  cuantos: (q) => [q.n && `${q.n} nodo${q.n > 1 ? 's' : ''}`, q.b && `${q.b} barra${q.b > 1 ? 's' : ''}`].filter(Boolean).join(' y '),
  guia: (s) => (s.tool === 'barra' ? (s.sub ? 'Biela: solo trabaja a tensión o compresión' : 'Barra: marque sus dos extremos') : s.tool === 'nudo' ? 'Toque donde va el nodo' : 'Marque dos esquinas para elegir lo que quede adentro'),
  seleccion: (s) => [
    ...(s.sel.n ? [A('Apoyo', 'apoyo', 'Asignar', 'Apoyo...'), A('Carga en el nodo', 'carga', 'Asignar', 'Carga en nudos...'), A('Apoyo elástico', 'resorte', 'Asignar', 'Resorte a tierra...'), A('Asentamiento', 'traer', 'Asignar', 'Asentamiento...'), A('Rótula', 'punto', 'Asignar', 'Rótula en el nudo...'), A('Mover a coordenadas', 'ajustar', 'Dibujar', 'Coordenadas exactas...')] : []),
    ...(s.sel.n === 2 ? [A('Resorte entre los dos', 'resorte', 'Asignar', 'Resorte entre 2 nudos...')] : []),
    ...(s.sel.b ? [...(s.carton ? [A('Sección de cartón', 'seccion', 'Cartón', 'Sección de cartón...', { larga: true })] : []), A('Carga en la barra', 'carga', 'Asignar', 'Carga en barras...'), A('Sección', 'seccion', 'Asignar', 'Sección...'), A('Extremos y rótulas', 'biela', 'Asignar', 'Extremos: rótulas, bielas...'), A('Brazos rígidos', 'barra', 'Asignar', 'Brazos rígidos, EA ∞...'), A('Dividir', 'menos', 'Dibujar', 'Dividir barras...'), A('Usar como carril', 'traer', 'Definir', 'Carril = barras elegidas')] : []),
    A('Copiar', 'copiar', 'Dibujar', 'Copiar...'), A('Borrar', 'borrar', 'Dibujar', 'Borrar selección', { pel: true }),
  ],
  definir: (s) => [
    ...(s.nb ? [['Puente de cartón', [A('Carga de colapso', 'resultado', 'Cartón', 'Carga de colapso', { larga: true }), A('Cartón y resistencias', 'datos', 'Cartón', 'Cartón y resistencias...', { larga: true }), A('Asignar tubos y tiras', 'bien', 'Cartón', 'Asignar tubos y tiras...', { larga: true })], s.carton]] : []),
    ['Materiales, secciones y ejes', [A('Secciones', 'seccion', 'Definir', 'Secciones...'), A('Materiales', 'datos', 'Definir', 'Materiales...'), A('Ejes y cuadrícula', 'ventana', 'Definir', 'Ejes y rejilla...'), A('Nodo por coordenadas', 'punto', 'Dibujar', 'Coordenadas exactas...')]],
    ['Casos y combinaciones', [A('Casos de carga', 'carga', 'Definir', 'Casos de carga...'), A('Combinaciones', 'mas', 'Definir', 'Combinaciones...'), A('Generar según la norma', 'bien', 'Definir', 'Generar combinaciones...', { larga: true })]],
    ['Opciones de análisis', [A('Cortante y signos', 'signo', 'Analizar', 'Opciones...'), A('P-Delta y pandeo', 'resultado', 'Analizar', 'P-Delta y carga crítica...'), A('Trenes de carga', 'traer', 'Definir', 'Trenes de carga...'), A('Elegir por tipo', 'mano', 'Dibujar', 'Seleccionar por tipo...')]],
  ],
  resultados: (s) => [
    ...(s.carton ? [['Puente de cartón', [A('Carga de colapso', 'resultado', 'Cartón', 'Carga de colapso', { larga: true })], true]] : []),
    ['Tablas y procedimiento', [A('Tablas de resultados', 'pasos', 'Mostrar', 'Tablas'), A('Rigidez con todo el modelo', 'pasos', 'Analizar', 'Método paso a paso'), A('Envolvente de casos', 'resultado', 'Analizar', 'Envolvente de comb....'), A('P-Delta y pandeo', 'resultado', 'Analizar', 'P-Delta y carga crítica...')], true],
    ['Cargas móviles', [A('Línea de influencia', 'resultado', 'Analizar', 'Línea de influencia...'), A('Posición más desfavorable', 'traer', 'Analizar', 'Carga móvil...'), A('Envolvente móvil', 'resultado', 'Analizar', 'Envolvente móvil...'), A('Trenes de carga', 'datos', 'Definir', 'Trenes de carga...')]],
  ],
  ver: [['cargas', 'Cargas', ['Mostrar', 'Cargas']], ['ejes', 'Ejes y cotas', ['Mostrar', 'Ejes y cotas']], ['num', 'Números de nodos y barras', ['Mostrar', 'Números']], ['sec', 'Nombre de las secciones', ['Mostrar', 'Nombres de sección']]],
  nuevos: [{ n: 'Hoja en blanco', d: 'Dibuje desde cero', m: ['Archivo', 'Nuevo'], i: 'barra' }],
  notas: ['Vanos y pisos iguales', 'Tramos iguales con carga', 'Con cargas en los nodos', 'Marco con techo inclinado', 'Con carril para camiones', 'Tubos y barras a la vez', 'Cada tramo a su medida y volados', 'Cada vano y piso a su medida', 'También como techo en punta', 'Parabólico o circular', 'Apoyo inclinado, resorte y más'],
  grupos: { 'Mecánica del Sólido II': { d: 'Los 15 puentes permitidos en el proyecto', mini: 'Parker',
    texto: ['Una armadura del puente de cartón, con los requisitos del enunciado: 700 ± 50 mm de largo, 150 ± 10 mm de altura, paneles inferiores de 100 ± 10 mm y cuatro cargas P/4 en los nodos inferiores del centro.', 'El puente lleva dos armaduras iguales, así que en total carga 2P. Con P = 1 kgf, la fuerza de cada barra es la fracción de P que recibe.', 'Las barras a compresión empiezan como tubos de 10×10 mm y las de tensión como dos tiras de 3 mm. Después usted cambia la sección de las que quiera y pide la carga de colapso.'],
    notas: { Pratt: 'Diagonales a tensión', Howe: 'Diagonales a compresión', Warren: 'Triángulos sin montantes', 'Warren con montantes': 'Barras verticales en cada nodo', Parker: 'Pratt con cuerda superior curva', Camelback: 'Cuerda superior de cinco pendientes', Bowstring: 'La cuerda superior nace en los apoyos', 'Armadura K': 'Diagonales cortas en forma de K', 'Waddell «A»': 'Triangular, con un solo pico', Fink: 'Tirantes desde los extremos y el centro', 'Pratt de doble intersección': 'Cada diagonal cruza dos paneles', 'Warren de doble intersección': 'Aspas entre las dos cuerdas', 'Celosía': 'Red de diagonales (Lattice)', Baltimore: 'Pratt con paneles subdivididos', Pennsylvania: 'Baltimore con cuerda superior quebrada' } } },
  ayuda: ['#1. Dibuje', 'Elija Barra y arrastre de un punto a otro, o toque los dos extremos. Los puntos se ajustan a la cuadrícula y a los nodos que ya existen. Biela es una barra que solo trabaja a tensión o compresión.', 'Con dos dedos, o con la rueda del ratón, mueve y acerca el dibujo.',
    '#2. Ponga apoyos y cargas', 'Con Elegir, toque uno o varios nodos o barras. En el panel aparecen los botones para ponerles apoyo, carga, sección o rótulas. Cada carga se guarda en el caso que indique el panel.',
    '#3. Vea los resultados', 'En Resultados cambie entre reacciones, axial, cortante, momento y deformada, y elija el caso o la combinación. Toque una barra para leer valores en cualquier punto, o un nodo para ver sus desplazamientos.', 'El panel cambia el diagrama entre relleno, rayado o solo línea, y muestra u oculta los valores. La escala automática se ajusta a cada resultado; con la fija usted escribe cuánto vale 1 m del dibujo y así compara casos.', '#4. Siga el procedimiento', 'Paso a paso resuelve la estructura con 27 métodos: rigidez, fuerzas, pendiente-deflexión, Cross, Kani, doble integración, nudos, Ritter y más. La lista muestra los que sirven para su estructura y dice por qué los otros no.', 'Cada método resuelve un caso de carga o una combinación, que se elige arriba. Los extremos semirrígidos, los brazos rígidos y las cargas con forma de función solo están en el método de rigidez de Resultados.',
    '#Puente de Mecánica del Sólido II', 'En Plantillas, «Mecánica del Sólido II» trae los 15 tipos de armadura del proyecto. Al abrir una se escriben el espesor de la lámina y el módulo de elasticidad E del cartón; se cambian después en «Cartón y resistencias».', 'Para cambiar la sección de algunas barras, elíjalas en el dibujo y toque «Sección de cartón»: tubo de 10×10, de 6×10, tiras u otro tubo con la resistencia que usted midió.', '«Carga de colapso» compara la resistencia de cada barra con su fuerza y dice cuál falla primero, con cuánta carga y cuánto resiste el puente completo, que lleva dos armaduras. Las tiras solo trabajan a tensión.', 'Las resistencias iniciales son las líneas de tendencia de los ensayos históricos en la presentación del curso. Si ensayó sus propias probetas, escriba sus valores. E y el espesor iniciales son supuestos, porque el enunciado no los da.',
    '#Signos', 'Axial positivo es tensión. Momento positivo tensiona la cara inferior de las vigas y la izquierda de las columnas, y se dibuja del lado en tensión. Los giros positivos son antihorarios.'],
});
