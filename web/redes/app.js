// app.js - Redes de tuberías (parte de la app Fluidos): botones y textos sobre la pantalla común de dibujo (comun/taller.js).
import { iniciar } from '../comun/taller.js';

const A = (n, i, g, it, x) => ({ n, i, m: [g, it], ...x });
const MAQ = ['bomba', 'turbina', 'valvula'];
const PONER = { T: 'Toque donde va el tanque', P: 'Toque donde va el tanque presurizado', L: 'Toque donde va el nivel libre', R: 'Toque donde va la cámara', D: 'Toque donde descarga la tubería' };

iniciar({
  id: 'redes', nom: 'Redes de tuberías', volver: '../fluidos/', volverTxt: 'Fluidos', sinEscala: true,
  deshacer: ['Dibujar', 'Deshacer', 'Rehacer'], borrar: ['Dibujar', 'Borrar selección'], resultado: ['Análisis', 'Calcular'], pasos: ['Análisis', 'Procedimiento'],
  lineas: ['tubo', 'vent'],
  herr: [
    { n: 'Elegir', i: 'mano', m: 'sel', es: (s) => !s.res && s.tool === 'sel' }, { n: 'Tubería', i: 'barra', m: ['Dibujar', 'Tubo'], es: (s) => !s.res && s.tool === 'tubo' },
    { n: 'Tanque', i: 'tanque', titulo: 'Poner un tanque o un nivel', es: (s) => !s.res && s.tool === 'tanque' && s.sub !== 'D', lista: [['Tanque o embalse', 'Dibujar', 'Tanque...', 1, 'tanque'], ['Tanque presurizado', 'Dibujar', 'Tanque...', 2, 'tanque'], ['Nivel libre o chimenea', 'Dibujar', 'Tanque...', 3, 'onda'], ['Cámara rompe presión', 'Dibujar', 'Tanque...', 4, 'onda']] },
    { n: 'Bomba o válvula', i: 'bomba', titulo: 'Poner en una tubería', es: (s) => !s.res && MAQ.includes(s.tool), lista: [['Bomba', 1, 'bomba'], ['Turbina', 2, 'bomba'], ['Válvula con pérdida K', 3, 'biela'], ['Válvula antirretorno', 4, 'biela'], ['Válvula reductora de presión', 5, 'biela'], ['Control de caudal', 6, 'biela']].map(([n, i, o]) => [n, 'Dibujar', 'Bomba, turbina o válvula...', i, o]) },
    { n: 'Descarga', i: 'chorro', m: ['Dibujar', 'Descarga libre'], es: (s) => !s.res && s.tool === 'tanque' && s.sub === 'D' },
    { n: 'Nodo', i: 'punto', m: ['Dibujar', 'Nudo'], es: (s) => !s.res && s.tool === 'nudo' }, { n: 'Mover', i: 'mover', m: ['Dibujar', 'Mover nudo'], es: (s) => !s.res && s.tool === 'mover' },
  ],
  diags: [
    { n: 'Caudal', c: '#1f5fbf', m: ['Ver', 'Caudal'], es: (r) => r.que === 'Q' }, { n: 'Velocidad', c: '#0b7a75', m: ['Ver', 'Velocidad'], es: (r) => r.que === 'V' },
    { n: 'Pérdida', c: '#b5442a', m: ['Ver', 'Pérdida'], es: (r) => r.que === 'h' }, { n: 'Factor f', c: '#6a3fa0', m: ['Ver', 'Factor f'], es: (r) => r.que === 'f' }, { n: 'Reynolds', c: '#4d5b68', m: ['Ver', 'Reynolds'], es: (r) => r.que === 'Re' },
  ],
  vacio: 'Elija Tubería y arrastre de un punto a otro, o empiece con una red de ejemplo.',
  pideSel: 'Toque una tubería o un nodo para escribir sus datos: longitud, diámetro, cota, demanda.',
  pista: 'Toque una tubería o un nodo para ver todos sus resultados.',
  resumen: (s) => `${s.nn} nodos y ${s.nb} tramos`,
  cuantos: (q) => [q.n && `${q.n} nodo${q.n > 1 ? 's' : ''}`, q.b && `${q.b} tramo${q.b > 1 ? 's' : ''}`].filter(Boolean).join(' y '),
  guia: (s) => ({ tubo: 'Tubería: marque dónde empieza y dónde termina', nudo: 'Toque donde va el nodo', tanque: PONER[s.sub], mover: s.pts ? 'Toque el lugar nuevo' : 'Toque el nodo que quiere mover', vent: 'Marque dos esquinas para elegir lo que quede adentro' }[s.tool] || 'Toque la tubería donde va, o marque su entrada y su salida'),
  seleccion: (s) => [
    A('Cambiar datos', 'datos', 'Definir', 'Datos de la selección...', { larga: true }),
    ...(s.sel.n ? [A('Cambiar tipo', 'tanque', 'Definir', 'Cambiar tipo de nudo...')] : []),
    ...(s.sel.b ? [A('Accesorios', 'biela', 'Definir', 'Accesorios (K)...'), A('Puntos del perfil', 'resultado', 'Definir', 'Vértices del perfil...'), A('Invertir sentido', 'signo', 'Definir', 'Invertir sentido'), A('Abrir o cerrar', 'x', 'Definir', 'Abrir o cerrar tramo')] : []),
    A('Es una incógnita', 'buscar', 'Condic.', 'Incógnita...'), A('Poner condición', 'bien', 'Condic.', 'Condición...'),
    A('Borrar', 'borrar', 'Dibujar', 'Borrar selección', { pel: true }),
  ],
  definir: (s) => [
    ['Fórmula, agua y unidades', [A('Fórmula, agua y altitud', 'onda', 'Definir', 'Fórmula, agua y altitud...', { larga: true }), A('Elegir por tipo', 'mano', 'Dibujar', 'Seleccionar por tipo...'), A('Elegir con ventana', 'ventana', 'Dibujar', 'Selección por ventana')], true],
    [`Hallar un dato${s.inc || s.cond ? ` (${s.inc} incógnita${s.inc === 1 ? '' : 's'}, ${s.cond} condici${s.cond === 1 ? 'ón' : 'ones'})` : ''}`, [A('Incógnita', 'buscar', 'Condic.', 'Incógnita...'), A('Condición', 'bien', 'Condic.', 'Condición...'), A('Restricción de diseño', 'signo', 'Condic.', 'Restricción...'), A('Ver o quitar', 'datos', 'Condic.', 'Ver, cambiar o quitar...')]],
  ],
  resultados: (s) => [
    ['En los nodos', [A('Presión', 'carga', 'Ver', 'Presión en nudos'), A('Carga H', 'onda', 'Ver', 'Carga H en nudos')], true],
    ['Tablas y perfiles', [A('Tablas y avisos', 'pasos', 'Análisis', 'Tablas y avisos'), A('Perfil y líneas de energía', 'resultado', 'Análisis', 'Perfil y líneas de energía'), A('Perfil entre dos nodos', 'resultado', 'Análisis', 'Perfil entre dos nudos...'), A('Presión mínima y cavitación', 'carga', 'Análisis', 'Presión mínima y cavitación'), A('Diagrama de Moody', 'resultado', 'Análisis', 'Moody del sistema', { larga: true })], true],
    ['Métodos paso a paso', [A('Procedimiento', 'pasos', 'Análisis', 'Procedimiento'), A('Gradiente con matrices', 'pasos', 'Análisis', 'Gradiente (matrices)'), A('Hardy Cross', 'pasos', 'Análisis', 'Hardy Cross'), A('Cornish, por nodos', 'pasos', 'Análisis', 'Cornish (nudos)')], true],
    ['Diseño y comparación', [A('Diámetros comerciales', 'datos', 'Condic.', 'Diámetros comerciales...'), A('Diseñar con comerciales', 'seccion', 'Condic.', 'Diseñar con comerciales'), A('Escenarios', 'copiar', 'Condic.', 'Escenarios...'), A('Variar un dato', 'ajustar', 'Condic.', 'Barrido de un dato...'), ...(s.inc ? [A('Usar lo hallado como dato', 'traer', 'Condic.', 'Pasar lo hallado a datos', { larga: true })] : [])]],
  ],
  ver: [['datos', 'Datos de tuberías y nodos', ['Ver', 'Datos en el dibujo sí / no']]],
  empezar: 'Redes de ejemplo', empezarTit: 'Empezar con una red',
  nuevos: [{ n: 'Hoja en blanco', d: 'Dibuje desde cero', m: ['Archivo', 'Nuevo'], i: 'barra' }],
  notas: [],
  ayuda: ['#1. Dibuje la red', 'Elija Tubería y arrastre de un punto a otro, o toque los dos extremos. Después ponga los tanques, las bombas, las válvulas y las descargas. Con dos dedos, o con la rueda del ratón, mueve y acerca el dibujo.',
    '#2. Escriba los datos', 'Con Elegir, toque una tubería o un nodo y luego Cambiar datos. Puede elegir varios y cambiarlos a la vez. Los caudales que salen de la red se escriben como demanda en los nodos.',
    '#3. Vea los resultados', 'En Resultados cambie entre caudal, velocidad, pérdida, factor f y Reynolds, y muestre la presión o la carga en los nodos. En Paso a paso están el procedimiento, el gradiente, Hardy Cross y Cornish.',
    '#Hallar un dato', 'Para buscar un diámetro, una rugosidad o la carga de una bomba, márquelo como incógnita y agregue una condición, por ejemplo la presión que quiere en un nodo. Se necesita una condición por cada incógnita.'],
});
