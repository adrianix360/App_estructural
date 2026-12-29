// app.js - Modal 3D: botones y textos de la app sobre la pantalla común de dibujo (comun/taller.js).
import { iniciar } from '../comun/taller.js';
import { conectarTablas } from '../comun/tablas.js';
import { conectarMesa } from './mesa.js';

const A = (n, i, g, it, x) => ({ n, i, m: [g, it], ...x });
const tablas = conectarTablas(), mesa = conectarMesa();
const COMPARAR = { n: 'Comparar teoría y medición', i: 'onda', fn: mesa.abrir, larga: true };

// ---------------------------------------------------------------- qué se ve y con qué cámara
const VER = [['ext', 'Secciones reales', ['Ver', 'Secciones reales']], ['cargas', 'Cargas', ['Ver', 'Cargas']], ['ejes', 'Nombres de los ejes', ['Ver', 'Rótulos de ejes']], ['num', 'Números de nodos y barras', ['Ver', 'Números']], ['sec', 'Nombre de las secciones', ['Ver', 'Nombre de sección']], ['loc', 'Ejes de cada barra', ['Ver', 'Ejes locales']], ['cont', 'Colores en la deformada', ['Ver', 'Colores en deformada']]];
const VISTAS = (s) => (s.tipo === 'XZ' ? [['3D', '3D'], ['XZ', 'Frente']] : s.tipo === 'XY' ? [['3D', '3D'], ['XY', 'Planta']] : [['3D', '3D'], ['XY', 'Planta'], ['XZ', 'Frente'], ['YZ', 'Lado']]);
const COMPONENTES = [['N', 'Axial', 'Axial N'], ['T', 'Torsión', 'Torsión T'], ['V2', 'Cortante 2-2', 'Cortante V2'], ['V3', 'Cortante 3-3', 'Cortante V3'], ['M2', 'Momento 2-2', 'Momento M2'], ['M3', 'Momento 3-3', 'Momento M3']].map(([que, n, it]) => ({ que, n, m: ['Result.', it] }));

// ---------------------------------------------------------------- menús de escritorio: cada orden donde la pone SAP2000
const haySel = (s) => s.sel.n + s.sel.b + s.sel.l > 0, hayModelo = (s) => s.nn > 0, hayEstructura = (s) => s.nb > 0 || s.nl > 0;
const conNodo = { cuando: (s) => s.sel.n > 0, falta: 'Elija primero un nodo' }, conBarra = { cuando: (s) => s.sel.b > 0, falta: 'Elija primero una barra' }, conLosa = { cuando: (s) => s.sel.l > 0, falta: 'Elija primero una losa o un muro' };
const calcula = { cuando: hayEstructura, falta: 'Dibuje primero una barra o una losa' };
const O = (n, g, it, x) => ({ n, m: [g, it], ...x });

function menus(x) {
  // orden: la del motor que la web hace a su modo (vuelve a encuadrar dejando su margen)
  const vista = (id, n, v, it) => ({ id, n, orden: 'Ver|' + it, fn: () => x.vista(v), radio: true, marca: (s) => s.modo === v, cuando: (s) => VISTAS(s).some((q) => q[0] === v), falta: 'Este modelo plano no tiene esa vista' });
  const plana = { cuando: (s) => s.modo !== '3D', falta: 'Pase primero a una vista plana' };
  return [
    ['Archivo', [
      O('Modelo nuevo...', 'Archivo', 'Nuevo...', { id: 'nuevo' }),
      { n: 'Plantillas...', fn: x.nuevo },
      { id: 'abrir', n: 'Abrir...', fn: x.abrir, atajo: 'Ctrl+O' },
      { id: 'guardar', n: 'Guardar', fn: x.guardar, atajo: 'Ctrl+S' },
      '-', { n: 'Exportar datos...', fn: x.exportar }, { n: 'Imprimir o PDF...', fn: x.imprimir },
    ]],
    ['Editar', [
      O('Deshacer', 'Modelo', 'Deshacer', { id: 'deshacer', tecla: 'Ctrl+Z', cuando: (s) => s.des, falta: 'No hay nada que deshacer' }),
      O('Rehacer', 'Modelo', 'Rehacer', { id: 'rehacer', tecla: 'Ctrl+Y', cuando: (s) => s.reh, falta: 'No hay nada que rehacer' }),
      '-', { id: 'tablas', n: 'Editar en tablas...', fn: tablas.abrir, tecla: 'Ctrl+E' },
      '-', O('Replicar (copiar)...', 'Asignar', 'Copiar...', { cuando: haySel, falta: 'Elija primero qué copiar' }),
      O('Dividir barras o láminas...', 'Asignar', 'Dividir...', { cuando: (s) => s.sel.b + s.sel.l > 0, falta: 'Elija primero una barra o una losa' }),
      O('Borrar', 'Asignar', 'Borrar', { tecla: 'Supr', cuando: haySel, falta: 'Elija primero qué borrar' }),
    ]],
    ['Ver', [
      vista('v3d', 'Vista 3D', '3D', 'Vista 3D'), vista('vxy', 'Planta XY', 'XY', 'Planta'), vista('vxz', 'Elevación XZ', 'XZ', 'Elevación XZ'), vista('vyz', 'Elevación YZ', 'YZ', 'Elevación YZ'),
      { id: 'pant', n: 'Plano anterior', fn: () => x.hacer('plano', -1), ...plana }, { id: 'psig', n: 'Plano siguiente', fn: () => x.hacer('plano', 1), ...plana },
      '-', { id: 'encuadrar', orden: 'Ver|Encuadrar', n: 'Encuadrar todo', fn: x.encuadrar, atajo: 'F3' }, { id: 'acercar', n: 'Acercar', fn: () => x.zoom(1.3) }, { id: 'alejar', n: 'Alejar', fn: () => x.zoom(1 / 1.3) },
      '-', { n: 'Una vista', fn: () => x.dos(false), radio: true, marca: () => !x.hayDos() }, { id: 'dos', n: 'Dos vistas', fn: () => x.dos(true), enIcono: () => x.dos(!x.hayDos()), radio: true, marca: () => x.hayDos(), cuando: () => x.ancho(), falta: 'Solo en pantallas anchas' },
      '-', ...VER.map(([k, n, m]) => ({ n, m, marca: (s) => !!s.v[k] })),
    ]],
    ['Definir', [
      O('Materiales...', 'Modelo', 'Materiales...'), O('Secciones...', 'Modelo', 'Secciones...'), O('Espesores de losas y muros...', 'Modelo', 'Espesores...'), O('Ejes y pisos (cuadrícula)...', 'Modelo', 'Ejes y pisos...'),
      '-', O('Casos de carga...', 'Modelo', 'Casos de carga...'), O('Masa sísmica...', 'Modelo', 'Masa sísmica...'), O('Espectro y norma...', 'Análisis', 'Espectro y norma...'), O('Combinaciones...', 'Modelo', 'Combinaciones...'), O('Combinaciones con sismo...', 'Modelo', 'Combinaciones con sismo...'),
    ]],
    ['Dibujar', [
      { n: 'Elegir', fn: () => x.hacer('modelar'), radio: true, marca: (s) => !s.res && s.tool === 'sel' },
      O('Barra', 'Modelo', 'Barra', { radio: true, marca: (s) => !s.res && s.tool === 'barra' && !s.sub }),
      O('Barra de armadura', 'Modelo', 'Barra de armadura', { radio: true, marca: (s) => !s.res && s.tool === 'barra' && !!s.sub }),
      O('Losa o muro', 'Modelo', 'Losa o muro', { radio: true, marca: (s) => !s.res && s.tool === 'area' }),
      O('Nodo por coordenadas...', 'Modelo', 'Nudo exacto...'),
    ]],
    ['Seleccionar', [
      { n: 'Todo', fn: () => x.hacer('sel_todo'), atajo: 'Ctrl+A', cuando: hayModelo, falta: 'El modelo está vacío' },
      O('Por tipo...', 'Asignar', 'Seleccionar por tipo...'),
      { n: 'Invertir', fn: () => x.hacer('sel_invertir'), cuando: hayModelo, falta: 'El modelo está vacío' },
      { n: 'Quitar la selección', fn: () => x.hacer('sel_nada'), tecla: 'Esc o Ctrl+Q', atajo: 'Ctrl+Q', cuando: haySel, falta: 'No hay nada elegido' },
    ]],
    ['Asignar', [
      { n: 'Nodo', sub: [O('Apoyos...', 'Asignar', 'Apoyos...', conNodo), O('Cargas...', 'Asignar', 'Carga en nudos...', conNodo), O('Peso adicional...', 'Asignar', 'Peso en nudos...', conNodo)] },
      { n: 'Barra', sub: [O('Sección...', 'Asignar', 'Sección...', conBarra), O('Cargas...', 'Asignar', 'Carga en barras...', conBarra), O('Rótulas y brazos...', 'Asignar', 'Conexiones, brazos...', conBarra), O('Brazos automáticos', 'Asignar', 'Brazos automáticos', conBarra)] },
      { n: 'Losa o muro', sub: [O('Espesor y tipo...', 'Asignar', 'Espesor y tipo...', conLosa), O('Carga por área...', 'Asignar', 'Carga en láminas...', conLosa)] },
    ]],
    ['Analizar', [
      O('Calcular', 'Análisis', 'Calcular', { id: 'calcular', atajo: 'F5', ...calcula }),
      '-', O('Modos de vibración', 'Análisis', 'Modos de vibración'), O('Sismo espectral', 'Análisis', 'Sismo espectral'), O('Sismo estático...', 'Análisis', 'Sismo estático...'), O('Tiempo-historia...', 'Análisis', 'Tiempo-historia...'),
      '-', O('P-Delta...', 'Análisis', 'P-Delta...'), O('Rigidez lateral', 'Análisis', 'Rigidez lateral'), O('Opciones de cálculo...', 'Análisis', 'Opciones de cálculo...'),
      '-', O('Oscilador de un grado de libertad (1 GDL)...', 'Análisis', 'Vibraciones (1 GDL)...'), O('Edificio de corte (masas y rigideces por piso)...', 'Análisis', 'Edificio de corte...'),
      '-', { n: 'Comparar teoría y medición (mesa vibratoria)...', fn: mesa.abrir },
    ]],
    ['Mostrar', [
      { id: 'sindef', n: 'Estructura sin deformar', fn: () => x.hacer('modelar'), atajo: 'F4', cuando: hayModelo, falta: 'El modelo está vacío', radio: true, marca: (s) => !s.res },
      O('Deformada', 'Result.', 'Deformada', { id: 'deformada', atajo: 'F6', radio: true, marca: (s) => !!s.res && s.res.que === 'def' && !['modo', 'sismo'].includes(s.res.fuente), ...calcula }),
      O('Reacciones', 'Result.', 'Reacciones', { id: 'reacciones', atajo: 'F7', radio: true, marca: (s) => s.res?.que === 'reac', ...calcula }),
      { id: 'fuerzas', n: 'Fuerzas en barras', atajo: 'F8', fn: () => x.menu(...COMPONENTES.find((q) => q.que === (x.fuerza() || 'M3')).m), radio: true, marca: (s) => COMPONENTES.some((q) => q.que === s.res?.que), ...calcula,
        sub: COMPONENTES.map((q) => ({ n: q.n, m: q.m, radio: true, marca: (s) => s.res?.que === q.que, ...calcula })) },
      O('Esfuerzos en láminas...', 'Result.', 'Láminas...', { cuando: (s) => s.nl > 0, falta: 'El modelo no tiene losas ni muros' }),
      O('Modos de vibración', 'Análisis', 'Modos de vibración', { id: 'modos', radio: true, marca: (s) => s.res?.fuente === 'modo', ...calcula }),
      O('Sismo espectral', 'Análisis', 'Sismo espectral', { id: 'sismo', radio: true, marca: (s) => s.res?.fuente === 'sismo', ...calcula }),
      '-', O('Envolvente de diseño', 'Result.', 'Envolvente de diseño'), O('Derivas y cortantes por piso', 'Result.', 'Pisos: derivas, V...'), O('Caso o combinación que se muestra...', 'Result.', 'Caso...'),
      '-', O('Tablas de resultados...', 'Result.', 'Tablas...'), O('Paso a paso...', 'Result.', 'Procedimiento...'),
    ]],
    ['Opciones', [
      O('Unidades...', 'Archivo', 'Unidades...'),
      { id: 'candado', n: 'Desbloquear el modelo', fn: x.desbloquear, cuando: (s) => s.calc, falta: 'El modelo no está bloqueado: se bloquea al calcular' },
    ]],
    ['Ayuda', [{ n: 'Guía rápida', fn: x.guia }, { n: 'Qué significa cada sigla', fn: x.siglas }, { n: 'Atajos de teclado', fn: x.atajos }]],
  ];
}

// iconos: la orden (por id), su dibujo y, si hace falta, un nombre más claro
const I = (o, i, n, estado) => ({ o, i, n, estado });
const ICONOS = [
  [I('nuevo', 'nuevo', 'Modelo nuevo'), I('abrir', 'abrir'), I('guardar', 'guardar')], [I('deshacer', 'deshacer'), I('rehacer', 'rehacer')],
  [I('candado', 'candadoa', null, (s) => (s.calc ? { i: 'candado', n: 'Modelo bloqueado porque tiene resultados. Desbloquear' } : { i: 'candadoa', n: 'Modelo sin bloquear' }))],
  [I('calcular', 'calcular'), I('modos', 'onda'), I('sismo', 'sismo')], [I('encuadrar', 'ajustar'), I('acercar', 'acercar'), I('alejar', 'alejar')],
  [I('v3d', 'cubo'), I('vxy', 'vxy'), I('vxz', 'vxz'), I('vyz', 'vyz'), I('pant', 'atras'), I('psig', 'sigue')],
  [I('sindef', 'sindef'), I('deformada', 'deformada'), I('reacciones', 'reacciones'), I('fuerzas', 'fuerzas')], [I('tablas', 'exportar')],
  [I('dos', 'dos', 'Dos vistas')],
];

// ---------------------------------------------------------------- bloqueo: órdenes que cambian el modelo y borran los resultados
const SIEMPRE = ['Modelo|Barra', 'Modelo|Barra de armadura', 'Modelo|Losa o muro', 'Modelo|Nudo exacto...', 'Modelo|Ejes y pisos...', 'Modelo|Materiales...', 'Modelo|Secciones...', 'Modelo|Espesores...', 'Modelo|Casos de carga...',
  'Modelo|Combinaciones...', 'Modelo|Masa sísmica...', 'Modelo|Combinaciones con sismo...', 'Análisis|P-Delta...', 'Análisis|Opciones de cálculo...'];
const CON_SEL = { 'Asignar|Apoyos...': 'n', 'Asignar|Carga en nudos...': 'n', 'Asignar|Peso en nudos...': 'n', 'Asignar|Carga en barras...': 'b', 'Asignar|Sección...': 'b', 'Asignar|Conexiones, brazos...': 'b', 'Asignar|Brazos automáticos': 'b',
  'Asignar|Carga en láminas...': 'l', 'Asignar|Espesor y tipo...': 'l', 'Asignar|Dividir...': 'bl', 'Asignar|Copiar...': 'nbl', 'Asignar|Borrar': 'nbl' };
function bloqueo(g, it, s) {
  const k = g + '|' + it;
  if (!s.calc) return false;
  if (SIEMPRE.includes(k)) return true;
  if (k === 'Modelo|Deshacer') return s.des;
  if (k === 'Modelo|Rehacer') return s.reh;
  return !!CON_SEL[k] && [...CON_SEL[k]].some((t) => s.sel[t] > 0);
}
// en «Espectro y norma» solo «Ver el espectro» (la cuarta) deja el modelo como está
const bloqueoElige = (q, i, s) => s.calc && /^Espectro: /.test(q.titulo) && i <= 3;

iniciar({
  id: 'modal3d', nom: 'Modal 3D', lienzo: 'Dibujo de la estructura en tres dimensiones',
  deshacer: ['Modelo', 'Deshacer', 'Rehacer'], borrar: ['Asignar', 'Borrar'], resultado: ['Análisis', 'Modos de vibración'], pasos: ['Result.', 'Procedimiento...'],
  alIniciar: (c) => { tablas.alIniciar(c); mesa.alIniciar(c); }, info: tablas.info,
  lineas: ['barra'], comp: ['Result.', 'Láminas...'], fuente: 'Modo, caso o combinación',
  vistas: VISTAS, dosVistas: true, menus, iconos: ICONOS, bloqueo, bloqueoElige,
  atajosExtra: [['Esc', 'Cortar el trazo, volver a dibujar o quitar la selección'], ['Flechas', 'Con el dibujo enfocado, girar o mover la vista']],
  // órdenes del motor que no van en los menús porque la web las hace de otra forma
  omitidas: {
    'Archivo|Plantillas...': 'Archivo, Plantillas abre la galería con miniaturas', 'Archivo|Guardar como...': 'guarda dentro del documento de la calculadora', 'Archivo|Abrir...': 'abre lo guardado en la calculadora',
    'Archivo|Borrar guardado...': 'borra lo guardado en la calculadora', 'Archivo|Tema claro / oscuro': 'tema de la calculadora', 'Archivo|Guía rápida': 'la web tiene su propia guía', 'Archivo|Acerca de': 'datos de la app de la calculadora',
    'Modelo|Seleccionar': 'Dibujar, Elegir',
  },
  herr: [
    { n: 'Elegir', i: 'mano', m: 'sel', es: (s) => !s.res && s.tool === 'sel' }, { n: 'Barra', i: 'barra', m: ['Modelo', 'Barra'], es: (s) => !s.res && s.tool === 'barra' && !s.sub },
    { n: 'Armadura', i: 'biela', m: ['Modelo', 'Barra de armadura'], es: (s) => !s.res && s.tool === 'barra' && !!s.sub }, { n: 'Losa o muro', i: 'losa', m: ['Modelo', 'Losa o muro'], es: (s) => !s.res && s.tool === 'area' },
  ],
  diags: [
    { n: 'Modos', c: '#2d3748', m: ['Análisis', 'Modos de vibración'], es: (r) => r.fuente === 'modo' && r.que === 'def' }, { n: 'Sismo', c: '#a34700', m: ['Análisis', 'Sismo espectral'], es: (r) => r.fuente === 'sismo' && r.que === 'def' },
    { n: 'Deformada', c: '#b3009a', m: ['Result.', 'Deformada'], es: (r) => r.que === 'def' && !['modo', 'sismo'].includes(r.fuente) }, { n: 'Reacciones', c: '#1f7a43', m: ['Result.', 'Reacciones'], es: (r) => r.que === 'reac' },
    { n: 'Axial', c: '#8c32be', m: ['Result.', 'Axial N'], es: (r) => r.que === 'N' }, { n: 'Cortante', c: '#c0262d', m: ['Result.', 'Cortante V2'], es: (r) => r.que === 'V2' || r.que === 'V3' }, { n: 'Momento', c: '#1446e1', m: ['Result.', 'Momento M3'], es: (r) => r.que === 'M3' || r.que === 'M2' },
  ],
  componentes: COMPONENTES,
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
    ['Ensayo en mesa vibratoria', [COMPARAR]],
  ],
  resultados: () => [
    ['Sismo', [A('Envolvente de diseño', 'resultado', 'Result.', 'Envolvente de diseño', { larga: true }), A('Derivas y cortantes por piso', 'pasos', 'Result.', 'Pisos: derivas, V...'), A('Espectro y norma', 'resultado', 'Análisis', 'Espectro y norma...'), A('Sismo estático', 'traer', 'Análisis', 'Sismo estático...'), A('Rigidez lateral', 'signo', 'Análisis', 'Rigidez lateral'), A('Sismo en el tiempo', 'onda', 'Análisis', 'Tiempo-historia...', { larga: true })], true],
    ['Más diagramas y tablas', [A('Tablas de resultados', 'pasos', 'Result.', 'Tablas...'), A('Esfuerzos en láminas', 'losa', 'Result.', 'Láminas...'),  A('Procedimiento', 'pasos', 'Result.', 'Procedimiento...')], true],
    ['Ensayo en mesa vibratoria', [COMPARAR], true],
  ],
  panelEntra: [[/^Sismo estático/, 'Ver la deformada'], [/^Tiempo-historia/, 'Otro piso o animar']],
  ver: VER,
  nuevos: [{ n: 'Hoja en blanco', d: 'Edificio, marco o parrilla', m: ['Archivo', 'Nuevo...'], i: 'barra' }],
  notas: ['Vanos, pisos y muros a su medida', 'Marco de varios pisos', 'Cercha con cargas en los nodos', 'Vigas cruzadas con cargas', 'Empuje del suelo sobre un muro', 'Cerchas y columnas', 'Celosía con cargas laterales'],
  grupos: { 'Proyecto de Dinámica': { d: 'Los dos edificios de balsa del ensayo en mesa vibratoria', mini: 'Edificio chato',
    texto: ['Los dos edificios de dos pisos del proyecto, con los requisitos del enunciado: columnas de hasta 6 mm de lado, base empotrada y arriostres solo en el sentido que no se mueve. La mesa se mueve en X.', 'Ponga las medidas y las masas de su modelo, y luego abra «Comparar teoría y medición» en el menú Analizar, o al final del panel, para ver qué tan cerca quedó la teoría de lo que midió.'],
    notas: { 'Edificio esbelto': 'Niveles de 40 a 50 cm, con columnas reforzadas', 'Edificio chato': 'Niveles de 15 a 20 cm' } } },
  ayuda: ['#1. Arme la estructura', 'Lo más rápido es empezar con el edificio de la lista y cambiar vanos, pisos y luces. También puede dibujar: pase a Planta, Frente o Lado, elija Barra y arrastre de un punto a otro de la cuadrícula.', 'Para losas y muros, toque dentro de un cuadro de la cuadrícula en una vista plana. Las flechas junto al nombre cambian de piso o de eje.',
    '#2. Gire y acerque', 'En 3D, arrastre para girar. Con dos dedos, o con la rueda del ratón, mueve y acerca el dibujo.',
    '#3. Asigne', 'Con Elegir, toque nodos, barras o losas: el panel muestra los botones para ponerles apoyo, carga, sección o espesor.',
    'Con clic derecho (o dejando el dedo puesto) sobre un nodo o una barra ve sus datos, cargas y resultados.', 'Editar en tablas (ctrl+E) muestra el modelo como hojas de cálculo: se escribe, se pega desde Excel y se pulsa Aplicar.',
    '#4. Vea los resultados', 'Modos anima cada forma de vibrar y da su periodo y masa efectiva. Sismo usa el espectro de la norma que escoja. Deformada, Reacciones, Axial, Cortante y Momento muestran el caso o la combinación elegidos. Toque una barra para leer sus esfuerzos.', 'El panel elige la componente (axial, cortantes, torsión y momentos 2-2 y 3-3), el relleno, los valores y la escala. La automática se ajusta a cada resultado; con la fija usted escribe cuánto vale 1 m del dibujo y así compara casos.', 'Paso a paso muestra las matrices y las cuentas del análisis.',
    '#5. Diseño con sismo', 'En Cargas y sismo, Combinaciones con sismo: excentricidad accidental, parte de la otra dirección, f1 y el tipo de cada caso (CP, CT, CT de techo o empuje). Envolvente de diseño aplica las combinaciones del artículo 6.2.1 del Código Sísmico de Costa Rica 2010, con fR = 1, y muestra máximos y mínimos. Las láminas no se combinan con sismo.',
    '#6. Compare con un ensayo', 'En Plantillas, «Proyecto de Dinámica» trae los edificios esbelto y chato de la mesa vibratoria. «Comparar teoría y medición», en el menú Analizar o al final del panel, tiene cuatro partes. Propiedades compara frecuencias y formas de los modos, ajusta E y calcula k₁ y k₂. Vibración forzada dibuja la transmisibilidad con sus puntos. Sismo lee el archivo del laboratorio y encima lo calculado y lo medido. Requisitos revisa las medidas del enunciado.',
    'Funciona con cualquier edificio que se mueva en X: el techo es el piso más alto. Lo que usted escribe queda guardado en su navegador, y el archivo del ensayo hay que cargarlo cada vez.',
    '#En pantalla grande: menús como en SAP2000', 'Arriba están Archivo, Editar, Ver, Definir, Dibujar, Seleccionar, Asignar, Analizar, Mostrar, Opciones y Ayuda, con cada orden donde la pone SAP2000; debajo, los iconos de lo más usado. En pantalla angosta los mismos menús salen con el botón ☰.',
    'Dos vistas (Ver, o el último icono) muestra dos ventanas, cada una con su cámara y su contenido. Un toque en la otra ventana la activa; los menús, iconos y atajos actúan en la activa.',
    'Candado: al calcular, el modelo queda bloqueado. Para cambiarlo hay que desbloquearlo, y eso borra los resultados. «Estructura sin deformar» (F4) solo los oculta.',
    'Atajos: F5 calcular, F4 sin deformar, F6 deformada, F7 reacciones, F8 fuerzas en barras, F3 encuadrar. Todos están en Ayuda, Atajos de teclado. Abajo, la barra de estado muestra lo elegido, las coordenadas al dibujar y las unidades.',
    '#Signos', 'Axial positivo es tensión. El momento se dibuja del lado en tensión. El eje 1 va a lo largo de la barra, el 2 hacia arriba en vigas y hacia X en columnas.'],
});
