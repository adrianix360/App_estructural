// taller.js - Pantalla común de las apps en las que se dibuja una estructura o una red (Pórticos, Modal 3D y Redes de tuberías).
// Con cfg.metodos, "Paso a paso" es una pantalla propia de la app en lugar del menú del motor.
// El motor (fuente/puente-taller.lua) lleva el modelo, los formularios y los resultados; aquí se muestran con botones, diálogos y gestos.
import { h, meter, icono, boton, aviso, dialogo, bajar, subir, memoria, quieto, mate } from './ui.js';
import { cargarMotor } from './motor.js';
import { bloques, dibujo, figura } from './grafico.js';
import { controles } from './diagramas.js';
import { exportar, aNumero } from './exportar.js';
import { barraMenus, barraIconos, barraEstado, dialogoMenus, dialogoAtajos, atajos, avisoBloqueo, marcoVistas, buscarOrden } from './menus.js';
import { caso, siglas, ayudaTaller, columna, simbolos, leyenda, verGlosario } from './terminos.js';

const LETRA = '"Fira Sans", sans-serif';
// los textos de la app hablan de teclas de la calculadora: aquí se dicen con palabras
const CAMBIOS = [[/\b1 ([a-záéíóúñ]+?)\((?:e?s)\)/g, '1 $1'], [/(\d) ([a-záéíóúñ]+?)\((e?s)\)/g, '$1 $2$3'], [/nudo/g, 'nodo'], [/Nudo/g, 'Nodo'], [/:? ENTER cambia sus datos/, ''], [/\s*\(ENTER: datos\)/, ''], [/ Siga, o ESC y ENTER para sus datos/, ' Siga con el próximo punto'], [/ \(([A-Z])\)/g, ''], [/ \([A-Z] deshace\)/, ''], [/: R para calcular/, ''], [/\. Guarde también el documento \(ctrl S\)/, ''], [/^Dibuje primero el sistema.*/, 'Dibuje primero un tubo o abra un ejemplo'], [/Haga clic/g, 'Toque'], [/haga clic/g, 'toque'], [/\(clic en ell[ao]s\)/, '(tóquelos en el dibujo)'], [/ \(clic\) y use ENTER/, ' tocándolo en el dibujo'], [/use Definir, Carril/, 'pulse "Usar como carril"'], [/vea las tablas/, 'vea las tablas de resultados'], [/: use L.*$/, ': use "Láminas"']];
const palabra = (t) => t.replace(/nudo/g, 'nodo').replace(/Nudo/g, 'Nodo');
const limpio = (t) => CAMBIOS.reduce((a, [b, c]) => a.replace(b, c), String(t)).replace(/\.\.\.$/, '').trim();
const nomb = (t) => limpio(t).replace(/^\d+ (?=[^\s\d])/, (m) => m.trim() + '. ');

// avisos que repiten lo que ya se ve en el panel
const CALLA = /^(Barra|Nudo|Tubo|Bomba|Turbina|Válvula|Losa|Lámina|Nada selec)[^:]*$|^\d+ (barra|nudo|tramo|seleccionad)|\d+ nudos, \d+ barras$/;

export function pintarLienzo(g, L) {
  let corte = 0;
  g.lineJoin = g.lineCap = 'round';
  for (const c of L) {
    const t = c[0];
    if (t === 'l') {
      const p = c[1];
      g.beginPath(); g.moveTo(p[0], p[1]);
      for (let i = 2; i < p.length; i += 2) g.lineTo(p[i], p[i + 1]);
      if (c[5]) g.closePath();
      g.strokeStyle = c[2]; g.lineWidth = c[3] === 1 ? 1 : c[3] * 1.05;
      if (c[4]) g.setLineDash([4, 4]);
      g.stroke();
      if (c[4]) g.setLineDash([]);
    } else if (t === 'f') {
      const p = c[1];
      g.beginPath(); g.moveTo(p[0], p[1]);
      for (let i = 2; i < p.length; i += 2) g.lineTo(p[i], p[i + 1]);
      g.closePath(); g.fillStyle = c[2]; g.fill();
    } else if (t === 't') {
      g.font = `${c[6] ? 600 : 500} ${c[5]}px ${LETRA}`;
      if (c[4] !== '#ffffff') { g.strokeStyle = 'rgb(255 255 255 / .9)'; g.lineWidth = 2.6; g.strokeText(c[1], c[2], c[3]); }
      g.fillStyle = c[4]; g.fillText(c[1], c[2], c[3]);
    } else if (t === 'p') { g.fillStyle = c[2]; for (let i = 0; i < c[1].length; i += 2) g.fillRect(c[1][i] - 0.6, c[1][i + 1] - 0.6, 1.2, 1.2);
    } else if (t === 'k') {
      while (corte) { g.restore(); corte--; }
      if (c.length > 1) { g.save(); corte++; g.beginPath(); g.rect(c[1], c[2], c[3], c[4]); g.clip(); }
    }
  }
  while (corte--) g.restore();
}

export async function iniciar(cfg) {
  const raiz = document.getElementById('app');
  const ancho = matchMedia('(min-width: 1000px)');
  document.body.classList.add('editor');
  let api;
  try { api = await cargarMotor('motor.json'); } catch (e) {
    console.error(e);
    raiz.replaceChildren(h('div.cargando.error', { role: 'alert' }, h('p', null, 'No se pudo abrir la app. Revise la conexión e intente de nuevo.'), boton('Volver a intentar', 'girar', () => location.reload(), 'btn fuerte')));
    throw e;
  }
  const CLAVE = 'ingcivil-' + cfg.id;
  const INI = api('inicio');
  const viejo = cfg.anterior && memoria.leer(cfg.anterior);                 // dibujo de la app que esta reemplaza
  const previo = memoria.leer(CLAVE) || viejo;
  if (previo) { try { api('abrir', previo.d); } catch (e) { console.warn(e); } }

  // ---------------------------------------------------------------- estado y armazón
  let S = {}, L = [], W = 0, H = 0, k = 1.4, tg, anim = null, ultimo = null, abiertos = {}, panelAntes = '', selAntes = '', enRes = false, guardado = -1;
  const nuevoLienzo = (n) => h('canvas.plano', { role: 'application', tabindex: '0', 'aria-label': (cfg.lienzo || 'Dibujo de la estructura') + n });
  let lz = nuevoLienzo(''), g = lz.getContext('2d');   // el lienzo activo (con dos vistas cambia)
  const LZ = cfg.dosVistas ? [lz, nuevoLienzo(', ventana derecha')] : [lz];
  let dos = false, otro = null, Lo = [], MV = null, PM = null, sinAnim = false;   // otro: el lienzo inactivo y su dibujo
  const zTit = h('div.tit'), zVacio = h('div.sin'), zVistas = h('div.vistas', { hidden: !cfg.vistas, role: 'group', 'aria-label': 'Punto de vista' }), zDiag = h('div.diags', { role: 'group', 'aria-label': 'Resultado que se muestra' });
  const zOcup = h('div.ocupado', { hidden: true, role: 'status' });
  const mini = (n, i, fn) => h('button', { type: 'button', 'aria-label': n, title: n, onclick: fn }, icono(i));
  const bDes = mini('Deshacer', 'deshacer', () => menu(cfg.deshacer[0], cfg.deshacer[1])), bReh = mini('Rehacer', 'rehacer', () => menu(cfg.deshacer[0], cfg.deshacer[2]));
  const zoomB = h('div.zoom', { role: 'group', 'aria-label': 'Vista' }, bDes, bReh, mini('Acercar', 'mas', () => solo('zoom', 1.3)), mini('Alejar', 'menos', () => solo('zoom', 1 / 1.3)), mini('Ver todo', 'ajustar', () => hacer('encuadrar', abajo())));
  const herr = h('div.herr', { role: 'toolbar', 'aria-label': 'Herramientas de dibujo' }, cfg.herr.map((q) => h('button', { type: 'button', onclick: () => (q.lista ? elegirHerr(q) : usar(q.m)) }, icono(q.i, 24), h('span', null, q.n))));
  const lienzo = h('div.lienzo', null, lz, zTit, zVistas, zVacio, zoomB, zDiag, zOcup);
  if (cfg.dosVistas) MV = marcoVistas(lienzo, LZ);
  const lado = h('aside.lado', { 'aria-label': 'Opciones' });
  const nav = h('nav.partes', { 'aria-label': 'Partes de la app' }, [['dibujo', 'Dibujar', 'barra', () => { sale(); if (S.res) hacer('modelar'); }], ['resultados', 'Resultados', 'resultado', () => { sale(); if (!S.res) menu(...cfg.resultado); }], ['pasos', 'Paso a paso', 'pasos', () => (Met ? entra() : menu(...cfg.pasos))]].map(([c, n, i, fn]) => h('button', { type: 'button', 'data-k': c, onclick: fn }, icono(i), h('span', null, n))));
  const guardarArchivo = () => { bajar(`${cfg.archivo || cfg.id}-${new Date().toISOString().slice(0, 10)}.json`, JSON.stringify(api('guardar'))); aviso('Archivo guardado en las descargas de su equipo'); };
  const abrirArchivo = () => subir((t) => { try { S = api('abrir', JSON.parse(t)); sale(); aviso('Archivo abierto'); pone(S); } catch (e) { aviso(e instanceof SyntaxError ? 'Ese archivo no se puede leer. Elija uno guardado con esta app.' : e.message); } });
  const ACC = [[cfg.empezar || 'Plantillas', 'nuevo', comenzar], ['Unidades', 'unidades', () => menu('Archivo' in M && M.Archivo.includes('Unidades...') ? 'Archivo' : 'Ver', 'Unidades...')], ['Imprimir o PDF', 'imprimir', imprimir],
    ['Exportar datos', 'exportar', sacar], ['Guardar archivo', 'guardar', guardarArchivo],
    ['Abrir archivo', 'abrir', abrirArchivo], ['Qué significa cada sigla', 'info', siglario], ['Guía rápida', 'info', guia]];
  const M = api('menus'), doc = cfg.metodos && h('div.doc', { hidden: true });
  let Met = null, enDoc = false;
  raiz.replaceChildren(h('header.barra', null, h('a.volver', { href: cfg.volver || '../' }, icono('atras'), h('span', null, cfg.volverTxt || 'Apps')), h('div.titulo', null, cfg.nom), nav,
    h('div.acc' + (cfg.menus ? '.de-menus' : ''), null, ACC.map((a, i) => h('button.' + (i < 2 ? 'solo-ancho' : 'solo-extra'), { type: 'button', onclick: a[2] }, icono(a[1]), h('span', null, a[0]))),
      h('button.menu', { type: 'button', 'aria-label': 'Más opciones', onclick: () => { if (PM) return dialogoMenus(PM.menus, PM.ctx); const Q = ancho.matches ? ACC.slice(2) : ACC, d = dialogo({ titulo: 'Opciones', cuerpo: h('div.lista', null, Q.map((a) => h('button.opcion', { type: 'button', onclick: () => { d.cerrar(); a[2](); } }, h('span', null, a[0]), icono(a[1])))) }); } }, icono('menu')))),
  h('main.mesa', null, herr, lienzo, lado, doc));

  // ---------------------------------------------------------------- hablar con el motor
  function hacer(...a) {
    let s;
    try { s = api(...a); } catch (e) { console.error(e); aviso(limpio(e.message)); return false; }
    pone(s);
    return true;
  }
  // con resultados, las órdenes que cambian el modelo preguntan antes (cfg.bloqueo)
  const desbloquear = (sigue) => avisoBloqueo(() => { if (hacer('desbloquear')) sigue?.(); }, sigue ? undefined : 'Desbloquear');
  const frena = (si, sigue) => (si ? (desbloquear(sigue), true) : false);
  const menu = (gr, it) => !frena(cfg.bloqueo?.(gr, it, S), () => menu(gr, it)) && hacer('menu', gr, it);
  const elige = (q, i) => { if (!frena(cfg.bloqueoElige?.(q, i, S), () => hacer('elige', i))) hacer('elige', i); };
  function solo(...a) { const r = api(...a); if (r) { L = r.L; dibuja(); } return r; }
  const usar = (m) => (m === 'sel' ? hacer('modelar') : menu(...m));
  let turno = 0;
  function pone(s) {
    const antes = S;
    S = s; L = s.L;
    if (anim && (!s.res || s.res.que !== 'def')) parar();
    const v = enDoc ? 'pasos' : s.res ? 'resultados' : 'dibujo';
    if (W && !ancho.matches && !s.tarea && !!s.res !== enRes) { enRes = !!s.res; setTimeout(() => !S.tarea && !S.dlg && !S.vis && hacer('encuadrar', abajo()), 0); }
    document.body.dataset.v = v; document.body.dataset.t = !s.res && s.tool !== 'sel' ? 'dibuja' : 'elige';
    for (const b of nav.children) b.setAttribute('aria-pressed', b.dataset.k === v);
    dibuja(); dibujaOtro(); titulo(); botones(); panel(); refleja(); PM?.pone(S);
    if (enDoc && !imprime && (s.ver !== antes.ver || s.uni !== antes.uni)) Met.mostrar();
    if (s.msg && s.msg !== ultimo && !(s.tool === 'sel' && CALLA.test(s.msg))) aviso(limpio(s.msg));
    ultimo = s.msg || null;
    if (s.ver !== guardado) { guardado = s.ver; clearTimeout(tg); tg = setTimeout(guardar, 400); }
    zOcup.hidden = !s.tarea;
    if (s.tarea) {
      meter(zOcup, h('span', null, s.tarea.txt + '…'), h('progress', { max: 1, value: s.tarea.av }), boton('Cancelar', 'x', () => { turno++; hacer('cancelar'); }, 'btn'));
      const t = ++turno;
      setTimeout(() => t === turno && hacer('seguir'), 0);
    } else if (s.res && s.res.que === 'def' && !anim && !sinAnim && (s.anim || (s.res.fuente === 'modo' && !(antes.res && antes.res.fuente === 'modo'))) && !quieto()) mueve();
  }
  // ---------------------------------------------------------------- pantalla propia de los métodos (cfg.metodos)
  let imprime = false;
  function parte(si) {
    enDoc = si; doc.hidden = !si; lienzo.hidden = lado.hidden = si;
    const v = si ? 'pasos' : S.res ? 'resultados' : 'dibujo';
    document.body.dataset.v = v;
    for (const b of nav.children) b.setAttribute('aria-pressed', b.dataset.k === v);
  }
  function sale() { if (enDoc) parte(false); }
  function entra() { if (enDoc || S.tarea) return; if (S.pts) hacer('suelta'); parte(true); Met.mostrar(true); }
  if (doc) Met = cfg.metodos(doc, { api, menu, dibujar: () => { sale(); if (S.res) hacer('modelar'); }, vigente: () => enDoc });

  // ---------------------------------------------------------------- imprimir
  function imprimir() {
    if (!S.nn) return aviso('Dibuje primero algo para imprimir');
    const foto = (n) => { dibuja(3); return h('figure', null, h('figcaption', null, n), h('img', { src: lz.toDataURL('image/png'), alt: n })); };
    const F = [], r = S.res, met = Met && enDoc ? Met.impreso() : null;
    if (cfg.metodos && (enDoc || !r)) {                                     // todos los diagramas del caso
      const c = enDoc ? Met.caso : S.caso;
      imprime = true;
      try {
        if (r) hacer('modelar');
        F.push(foto('Estructura y cargas'));
        for (const d of cfg.diags) {
          if (!menu(...d.m)) break;
          while (S.tarea) { turno++; hacer('seguir'); }
          if (!S.res) break;
          if (S.res.k !== c) hacer('caso', c);
          parar();
          F.push(foto(d.n));
        }
        if (!r) hacer('modelar'); else { const d = cfg.diags.find((q) => q.es(r)); if (d) { menu(...d.m); if (r.k) hacer('caso', r.k); } }
      } finally { imprime = false; }
    } else if (dos) {                                                       // las dos ventanas, de izquierda a derecha
      const nom = (c) => document.getElementById(c.getAttribute('aria-describedby')).firstChild.textContent;
      dibuja(3);
      for (const c of LZ) F.push(h('figure', null, h('figcaption', null, nom(c)), h('img', { src: c.toDataURL('image/png'), alt: nom(c) })));
    } else F.push(foto(r ? limpio(r.tit || '') : S.nom || cfg.nom));
    dibuja();
    document.querySelector('.hoja-imp')?.remove();
    document.body.append(h('div.hoja-imp', null, h('h1', null, cfg.nom), h('p', null, `${new Date().toLocaleDateString('es-CR', { dateStyle: 'long' })}. ${cfg.resumen(S)}. Unidades: ${S.uni}.`), h('div.' + (F.length > 1 ? 'figs' : 'fig-u'), null, F), met && [h('h2', null, `Paso a paso: ${met.nom}`), met.caps], h('p.firma', null, 'App elaborada por Adrián Castro Ramírez. Herramienta de estudio.')));
    setTimeout(() => print(), 80);
  }
  addEventListener('afterprint', () => document.querySelector('.hoja-imp')?.remove());
  function guardar() { if (!S.nn && !previo) return; try { memoria.poner(CLAVE, { d: api('guardar') }); } catch (e) { console.warn(e); } }
  addEventListener('pagehide', guardar);

  // ---------------------------------------------------------------- lienzo
  const abajo = () => (ancho.matches ? (cfg.iconos ? 12 : 62) : S.res ? 116 : 58) / k + (!ancho.matches && S.modo && S.modo !== '3D' && zVistas.offsetHeight > 60 ? 34 : 0);
  function medir() {
    const r = (dos ? lz : lienzo).getBoundingClientRect(); if (r.width < 20 || r.height < 20) return;
    if (Math.round(r.width) === W && Math.round(r.height) === H) return;
    const primera = !W;
    W = Math.round(r.width); H = Math.round(r.height); k = W < 700 ? 1.3 : 1.42;
    if (!dos) { lz.style.width = W + 'px'; lz.style.height = H + 'px'; }
    hacer('medida', W / k, H / k, abajo());
    if (!primera) { hacer('encuadrar', abajo()); dibujaOtro(true); }
  }
  function pinta(c, L, extra) {
    if (!W) return;
    const d = extra || Math.min(3, devicePixelRatio || 1), a = Math.round(W * d), b = Math.round(H * d), g = c.getContext('2d');
    if (c.width !== a || c.height !== b) { c.width = a; c.height = b; }
    g.setTransform(1, 0, 0, 1, 0, 0); g.fillStyle = '#fff'; g.fillRect(0, 0, a, b);
    g.setTransform(d * k, 0, 0, d * k, 0, -16 * d * k);
    pintarLienzo(g, L);
  }
  function dibuja(extra) { pinta(lz, L, extra); if (extra && dos) pinta(otro, Lo, extra); }

  // ---------------------------------------------------------------- dos vistas
  const CLAVE_V = CLAVE + '-vistas';
  let prefV = cfg.dosVistas ? memoria.leer(CLAVE_V) || {} : {};
  const recuerdaV = (q) => { prefV = { ...prefV, ...q }; memoria.poner(CLAVE_V, prefV); };
  function dibujaOtro(encuadrar) {
    if (!dos || S.tarea) return;
    const r = api('ventana_otra', !!encuadrar);
    if (!r) return;
    Lo = r.L; pinta(otro, Lo);
    MV.titulo(otro, `${palabra(r.vista)} · ${palabra(r.cont)}`, r.sub && palabra(r.sub));
    const lado = LZ.indexOf(lz);
    if (lado !== prefV.lado || JSON.stringify(r.cam) !== JSON.stringify(prefV.otra)) recuerdaV({ otra: r.cam, lado });
  }
  // pasa a ser activa la ventana del lienzo c; devuelve true si cambió
  function activa(c) {
    if (!dos || c === lz || S.tarea) return false;
    parar();
    otro = lz; lz = c; g = lz.getContext('2d'); Lo = L;
    MV.activa(lz);
    sinAnim = true; panelAntes = ''; hacer('ventana_cambia'); sinAnim = false;
    return true;
  }
  function ponDos(si, recordar = true) {
    if (!cfg.dosVistas || S.tarea) return;
    if (recordar) recuerdaV({ on: si });
    si = !!si && ancho.matches;
    if (si === dos) return PM?.pone(S);
    parar();
    if (si) {                                              // al recordarlas, la activa vuelve a su lado
      const i = !recordar && prefV.lado === 1 ? 1 : 0;
      lz = LZ[i]; g = lz.getContext('2d'); otro = LZ[1 - i];
    }
    dos = si;
    document.body.classList.toggle('dos', si);
    MV.mostrar(si, lz);
    W = 0; H = 0;
    if (!si) { api('dos', false); otro = null; }
    medir();                                              // primero la medida de cada ventana
    hacer('encuadrar', abajo());
    if (si) { api('dos', true, prefV.otra || null); hacer('quieto'); }
  }
  function parar() { cancelAnimationFrame(anim); anim = null; }
  function mueve() {
    const t0 = performance.now(); let u = 0;
    const f = (t) => { if (t - u > 28) { u = t; const r = api('cuadro', Math.max(0, t - t0) || 0.001); if (!r) { anim = null; return; } L = r.L; dibuja(); if (r.t !== undefined) { const t = `t = ${r.t.toFixed(2)} s`; if (dos) MV.sub(lz, t); else { const z = zTit.querySelector('small'); if (z) z.textContent = t; } } } anim = requestAnimationFrame(f); };
    anim = requestAnimationFrame(f); panelAntes = ''; panel();
  }
  const alterna = () => { if (anim) { parar(); hacer('quieto'); } else mueve(); };

  const dedos = new Map(); let ge = null, cola = null, largo = false;
  // cfg.info(x, y, dedo) abre la información del objeto que está ahí: clic derecho o pulsación larga
  const pulsaLargo = (q) => setTimeout(() => { if (ge === q && q.t === 'toque' && dedos.size === 1 && (S.res || S.tool === 'sel') && cfg.info(q.x, q.y, true)) { q.t = 'fin'; largo = true; } }, 550);
  const pos = (e) => { const r = lz.getBoundingClientRect(); return { x: (e.clientX - r.left) / k, y: (e.clientY - r.top) / k }; };
  const enCola = (f) => { const v = !cola; cola = f; if (v) requestAnimationFrame(() => { const q = cola; cola = null; q(); }); };
  const deLinea = () => !S.res && (cfg.lineas || []).includes(S.tool);
  const atiende = (c) => {
  c.addEventListener('touchend', (e) => { if (largo) e.preventDefault(); largo = false; });  // que al soltar no se toque nada del diálogo
  c.addEventListener('pointerdown', (e) => {
    if (S.tarea) return;
    const recien = activa(c);                            // un toque en la ventana inactiva solo la activa
    try { lz.setPointerCapture(e.pointerId); } catch { /* sin captura */ }
    const p = pos(e); dedos.set(e.pointerId, p); lz.focus({ preventScroll: true });
    if (dedos.size === 1) { ge = { t: 'toque', x: p.x, y: p.y, ux: p.x, uy: p.y, b: e.button, dedo: e.pointerType !== 'mouse', recien }; if (ge.dedo && cfg.info && !recien) pulsaLargo(ge); }
    else if (dedos.size === 2) { if (ge && ge.t === 'trazo') hacer('suelta'); const [a, b] = [...dedos.values()]; ge = { t: 'pinza', d: Math.hypot(a.x - b.x, a.y - b.y), cx: (a.x + b.x) / 2, cy: (a.y + b.y) / 2 }; }
  });
  c.addEventListener('pointermove', (e) => {
    if (c !== lz) return;
    const p = pos(e);
    if (!dedos.has(e.pointerId)) { if (e.pointerType === 'mouse' && !S.res && S.tool !== 'sel') enCola(() => cursor(p)); return; }
    dedos.set(e.pointerId, p);
    if (!ge) return;
    if (ge.t === 'pinza' && dedos.size === 2) {
      const [a, b] = [...dedos.values()], d = Math.hypot(a.x - b.x, a.y - b.y), cx = (a.x + b.x) / 2, cy = (a.y + b.y) / 2;
      enCola(() => { if (!ge || ge.t !== 'pinza') return; const f = d / Math.max(ge.d, 1); api('mueve', cx - ge.cx, cy - ge.cy); ge.d = d; ge.cx = cx; ge.cy = cy; solo('zoom', f, cx, cy); });
      return;
    }
    if (ge.t === 'toque' && Math.hypot(p.x - ge.x, p.y - ge.y) > 5) {
      if (deLinea() && ge.b === 0 && !ge.recien) { ge.t = 'trazo'; ge.ya = S.pts > 0; if (!ge.ya) hacer('toque', ge.x, ge.y); } else ge.t = ge.b === 0 ? 'arrastra' : 'mueve';
    }
    if (ge.t === 'arrastra' || ge.t === 'mueve') enCola(() => { if (!ge || ge.ux === undefined) return; const dx = p.x - ge.ux, dy = p.y - ge.uy; ge.ux = p.x; ge.uy = p.y; solo(ge.t, dx, dy); });
    else if (ge.t === 'trazo') enCola(() => cursor(p));
  });
  const suelta = (e, cancela) => {
    if (!dedos.has(e.pointerId)) return;
    const p = pos(e); dedos.delete(e.pointerId);
    const q = ge;
    if (!q) return;
    if (dedos.size) { ge = { t: 'fin' }; return; }
    ge = null;
    if (cancela) return;
    if (q.t === 'toque' && q.b === 0) { if (!q.recien) hacer('toque', q.x, q.y, q.dedo); }
    else if (q.t === 'toque' && q.b === 2 && cfg.info) cfg.info(q.x, q.y, false);
    else if (q.t === 'trazo') { hacer('toque', p.x, p.y); if (S.tool !== 'sel') hacer('suelta'); }
  };
  c.addEventListener('pointerup', (e) => suelta(e)); c.addEventListener('pointercancel', (e) => suelta(e, true));
  c.addEventListener('wheel', (e) => { e.preventDefault(); activa(c); const p = pos(e); solo('zoom', Math.exp(-Math.max(-60, Math.min(60, e.deltaY)) * 0.0045), p.x, p.y); }, { passive: false });
  c.addEventListener('contextmenu', (e) => e.preventDefault());
  c.addEventListener('pointerleave', () => PM?.xyz(''));
  };
  function cursor(p) {
    const r = api('cursor', p.x, p.y);
    if (!r) return;
    L = r.L; dibuja();
    if (PM && ancho.matches) PM.xyz(S.modo !== '3D' && r.en);
    else if (r.en) { const z = zTit.querySelector('small'); if (z) z.textContent = r.en; }
  }
  LZ.forEach(atiende);
  addEventListener('keydown', (e) => {
    if (document.querySelector('.velo') || /INPUT|SELECT|TEXTAREA/.test(e.target.tagName)) return;
    const c = e.key.toLowerCase();
    if (enDoc) return;
    if ((e.ctrlKey || e.metaKey) && c === 'z') { e.preventDefault(); menu(cfg.deshacer[0], cfg.deshacer[e.shiftKey ? 2 : 1]); }
    else if ((e.ctrlKey || e.metaKey) && c === 'y') { e.preventDefault(); menu(cfg.deshacer[0], cfg.deshacer[2]); }
    else if (e.key === 'Escape') { if (S.pts) hacer('suelta'); else if (S.res || S.tool !== 'sel') hacer('modelar'); else hacer('sel_nada'); }
    else if ((e.key === 'Delete' || e.key === 'Backspace') && !S.res && S.sel.n + S.sel.b + S.sel.l) menu(...cfg.borrar);
    else if (e.target === lz && c.startsWith('arrow')) { e.preventDefault(); solo('arrastra', c === 'arrowleft' ? -20 : c === 'arrowright' ? 20 : 0, c === 'arrowup' ? -20 : c === 'arrowdown' ? 20 : 0); }
  });

  // ---------------------------------------------------------------- textos y botones sobre el lienzo
  function titulo() {
    const r = S.res;
    if (dos) {
      zTit.hidden = true; zVacio.hidden = !!S.nn || S.tool !== 'sel';
      const v = api('vista_titulo');
      MV.titulo(lz, `${palabra(v.vista)} · ${palabra(v.cont)}`, r && limpio((r.sub || '').replace(/\s+(ENTER|izq\/der):?.*$/, '')));
      if (!zVacio.hidden && !zVacio.firstChild) meter(zVacio, h('p', null, cfg.vacio), boton('Empezar con una lista', 'nuevo', comenzar, 'btn fuerte'));
      return;
    }
    zTit.hidden = false;
    if (r) meter(zTit, h('b', null, limpio(r.tit || '')), r.lo !== undefined ? h('div.esc', null, r.lo, r.col.map((c) => h('i', { style: `background:${c}` })), r.hi) : h('small', null, limpio((r.sub || cfg.pista || '').replace(/\s+(ENTER|izq\/der):?.*$/, ''))));
    else if (S.tool !== 'sel') meter(zTit, h('b', null, cfg.guia(S)), h('small', null, S.pts ? 'Toque otro punto, o arrastre' : ''));
    else if (S.nn) meter(zTit, h('b', null, S.nom || cfg.nom), h('small', null, cfg.resumen(S)));
    else zTit.hidden = true;
    const vacio = !S.nn && S.tool === 'sel';
    zVacio.hidden = !vacio;
    if (vacio && !zVacio.firstChild) meter(zVacio, h('p', null, cfg.vacio), boton('Empezar con una lista', 'nuevo', comenzar, 'btn fuerte'));
    if (PM && cfg.dosVistas && ancho.matches) {        // la barra de estado ya dice qué hay elegido y cómo dibujar
      const v = api('vista_titulo');
      if (!r) meter(zTit, h('b', null, S.nom || cfg.nom), h('small', null, palabra(v.vista)));
      else zTit.append(h('small', null, palabra(v.vista)));
      zTit.hidden = false;
    }
  }
  function botones() {
    cfg.herr.forEach((q, i) => herr.children[i].setAttribute('aria-pressed', !!q.es(S)));
    bDes.disabled = !S.des; bReh.disabled = !S.reh;
    const r = S.res;
    meter(zDiag, cfg.diags.map((d) => h('button', { type: 'button', 'aria-pressed': !!r && d.es(r), style: d.c && `--c:${d.c}`, onclick: () => (d.m ? menu(...d.m) : null) }, d.n)));
    const act = zDiag.querySelector('[aria-pressed="true"]'); if (act && !ancho.matches) zDiag.scrollLeft = act.offsetLeft - 60;
    if (cfg.vistas) meter(zVistas, cfg.vistas(S).map((v) => h('button', { type: 'button', 'aria-pressed': S.modo === v[0], onclick: () => { hacer('vista', v[0]); hacer('encuadrar', abajo()); } }, v[1])), S.modo !== '3D' && h('div.pl-n', null, h('button', { type: 'button', 'aria-label': 'Plano anterior', onclick: () => hacer('plano', -1) }, icono('atras', 20)), h('span', null, S.plano), h('button', { type: 'button', 'aria-label': 'Plano siguiente', onclick: () => hacer('plano', 1) }, icono('sigue', 20))));
  }
  function elegirHerr(q) { const d = dialogo({ titulo: q.titulo, cuerpo: h('div.acts', null, q.lista.map((o) => h('button', { type: 'button', onclick: () => { d.cerrar(); menu(o[1], o[2]); if (o[3]) hacer('elige', o[3]); } }, icono(o[4] || q.i), o[0]))) }); }

  // ---------------------------------------------------------------- panel
  const accion = (a) => h('button' + (a.pel ? '.pel' : '') + (a.larga ? '.larga' : ''), { type: 'button', onclick: () => (a.fn ? a.fn(api, hacer) : menu(...a.m)) }, icono(a.i || 'sigue', 20), a.n);
  const acts = (Q) => h('div.acts', null, Q.map(accion));
  const grupo = (n, ...c) => h('details.mas', { open: !!abiertos[n], ontoggle: (e) => { abiertos[n] = e.target.open; } }, h('summary', null, h('span', null, n), icono('abajo')), c);
  const deCaso = (ops, sel) => { const t = siglas(ops[sel - 1] || ''); return /[+*]|\d(CP|CT|CS)/.test(ops[sel - 1] || '') && t && h('p.nota-l', null, t); };   // qué suma la combinación elegida
  const lista = (txt, ops, sel, fn) => h('label.linea-c', null, h('span', null, txt), h('select', { onchange: (e) => fn(+e.target.value + 1) }, ops.map((o, i) => h('option', { value: String(i), selected: i === sel - 1 }, caso(o)))));
  function panel() {
    const r = S.res, n = S.sel ? S.sel.n + S.sel.b + S.sel.l : 0;
    const firma = JSON.stringify([r && { ...r, sub: 0 }, S.sel, S.tool, S.sub, S.casos, S.caso, S.v, S.tipo, S.nn > 0, S.nb > 0, S.inc, S.cond, S.uni, S.carton, !!anim]);
    if (firma === panelAntes) return;
    panelAntes = firma;
    const sel1 = JSON.stringify([S.sel, S.tool, !!r]), arriba = sel1 === selAntes ? lado.scrollTop : 0, c = h('div.cont');
    if (r) {
      c.append(h('h2', null, 'Resultados'));
      if (r.fuentes && r.fuentes.length) c.append(lista(cfg.fuente || 'Caso o combinación', r.fuentes, r.k, (i) => hacer('caso', i)), deCaso(r.fuentes, r.k) || '');
      if (cfg.comp && r.comp !== undefined) c.append(lista('Qué se muestra en las láminas', INI.comp, r.comp + 1, (i) => { menu(...cfg.comp); hacer('elige', i); }));
      if (['li', 'tren'].includes(r.que)) c.append(h('label.linea-c', null, h('span', null, 'Mover la carga por el carril'), h('input', { type: 'range', min: '0', max: '1', step: '0.005', oninput: (e) => { S = api('lugar', +e.target.value); L = S.L; dibuja(); titulo(); } })));
      if (['li', 'tren', 'env'].includes(r.que)) c.append(boton(r.que === 'tren' ? 'Ver el desglose' : 'Ver la tabla', 'pasos', () => hacer('detalle_res'), 'btn fuerte'));
      if (cfg.componentes && cfg.componentes.some((q) => q.que === r.que)) c.append(h('div.campo', null, h('span.etq', null, 'Componente'), h('div.comps', { role: 'group', 'aria-label': 'Componente' }, cfg.componentes.map((q) => h('button', { type: 'button', 'aria-pressed': String(q.que === r.que), onclick: () => menu(...q.m) }, q.n)))));
      if (r.dia) { const z = controles(r.dia, (q) => hacer('diagrama', q), (f) => { const q = solo('escala', f); if (q.dia) z.pon(q.dia.v); }); c.append(z); }
      if (r.que === 'def') c.append(boton(anim ? 'Detener el movimiento' : 'Animar la deformada', anim ? 'x' : 'resultado', alterna, 'btn suave'));
      c.append(h('p.guia', null, icono('mano', 20), cfg.pista));
      for (const [t, Q, abre] of cfg.resultados(S)) { if (abre && abiertos[t] === undefined) abiertos[t] = true; c.append(grupo(t, acts(Q))); }
    } else {
      if (n) {
        const q = S.sel.cual;
        c.append(h('div.selec', null, h('b', null, q ? limpio(q[0]) : cfg.cuantos(S.sel)), q && h('span', null, q[1])), acts(cfg.seleccion(S)), boton('Quitar la selección', 'x', () => hacer('sel_nada'), 'btn'));
      } else if (S.tool !== 'sel') c.append(h('h2', null, cfg.herr.find((x) => x.es(S))?.n || 'Dibujar'), h('p.guia', null, icono('info', 20), cfg.guia(S)), h('p.nota-l', null, deLinea() ? 'Toque los dos extremos o arrastre de uno a otro. Con dos dedos mueve y acerca el dibujo.' : 'Con dos dedos mueve y acerca el dibujo.'), boton('Terminar de dibujar', 'bien', () => hacer('modelar'), 'btn fuerte'));
      else if (S.nn) c.append(h('p.guia', null, icono('mano', 20), cfg.pideSel), boton('Calcular y ver resultados', 'resultado', () => menu(...cfg.resultado), 'btn fuerte'));
      else c.append(h('p.guia', null, icono('info', 20), cfg.vacio), boton('Empezar con una lista', 'nuevo', comenzar, 'btn fuerte'));
      if (S.casos.length && S.nn) c.append(lista('Caso de carga que se está dibujando', S.casos, S.caso, (i) => hacer('caso', i)));
      for (const [t, Q, abre] of cfg.definir(S)) { if (abre && abiertos[t] === undefined) abiertos[t] = true; c.append(grupo(t, acts(Q))); }
    }
    if (cfg.ver.length) c.append(grupo('Qué se ve en el dibujo', h('div.checks', null, cfg.ver.map(([kk, t, m]) => h('label.check', null, h('input', { type: 'checkbox', checked: !!S.v[kk], onchange: () => menu(...m) }), t)))));
    c.append(h('p.nota-l.uni-p', null, 'Unidades: ' + S.uni));
    lado.replaceChildren(c);
    lado.scrollTop = arriba; selAntes = sel1;
  }

  // ---------------------------------------------------------------- diálogos y paneles del motor
  let D = null, V = null;
  function refleja() {
    if (V && (!S.vis || S.vis.id !== V.id)) { const q = V; V = null; q.d.cerrar(); }
    if (D && (!S.dlg || S.dlg.id !== D.id)) { const q = D; D = null; q.d.cerrar(); }
    if (S.vis && !V) abrePanel(S.vis);
    if (S.dlg) { if (D) D.msg(S.dlg.msg); else abreDlg(S.dlg); }
  }
  function abreDlg(q) {
    const o = { id: q.id, msg() {} };
    const cierra = () => { if (D === o) { D = null; hacer('cierra'); } };
    if (q.tipo === 'menu') {
      o.d = dialogo({ titulo: limpio(q.titulo), clase: q.items.length > 8 ? 'medio' : '', cuerpo: h('div.' + (q.items.length > 8 ? 'acts' : 'lista'), null, q.msg && h('p', null, limpio(q.msg)), q.items.map((t, i) => (q.items.length > 8 ? h('button', { type: 'button', 'aria-pressed': false, onclick: () => elige(q, i + 1) }, limpio(t)) : h('button.opcion', { type: 'button', onclick: () => elige(q, i + 1) }, h('span', null, limpio(t)), icono('sigue'))))), alCerrar: cierra });
    } else if (q.tipo === 'texto') {
      const P = [];                                                          // las líneas cortadas para la pantalla chica se vuelven a unir
      for (const l of q.lineas) { const a = P[P.length - 1]; if (a && l && /[a-záéíóúñ,)]$/.test(a) && /^[a-záéíóúñ(]/.test(l)) P[P.length - 1] = a + ' ' + l; else P.push(l); }
      o.d = dialogo({ titulo: limpio(q.titulo), cuerpo: h('div', null, P.filter(Boolean).map((t) => h('p', { html: mate(limpio(t)) }))), pie: boton('Entendido', null, () => o.d.cerrar(), 'btn fuerte'), alCerrar: cierra });
    } else {
      const sale = {}, zMal = h('p.falta', { role: 'alert', hidden: true });
      let tp, svg;
      const caja = q.vista && h('div.vprev');
      const cambia = (i, v) => { sale[i + 1] = v; zMal.hidden = true; if (caja) { clearTimeout(tp); tp = setTimeout(previa, 140); } };
      const vals = () => sale;
      const previa = () => { const d = api('previa', vals(), 200, 150); if (!d) return; if (!svg) caja.append(svg = dibujo(d)); else dibujo(d, svg); };
      const C = q.campos.map((c, i) => {
        const et = limpio(c.etq), id = `f${q.id}-${i}`, ay = ((t) => t && h('small.ayuda', null, t))(ayudaTaller(cfg.id, et));
        if (c.tipo === 'opcion') {
          sale[i + 1] = c.opt;
          if (c.ops.length <= 3 && c.ops.join('').length < 34) { const z = h('div.segm', { role: 'group', 'aria-label': et }, c.ops.map((t, j) => h('button', { type: 'button', 'aria-pressed': j + 1 === c.opt, onclick: (e) => { for (const b of z.children) b.setAttribute('aria-pressed', b === e.currentTarget); cambia(i, j + 1); } }, limpio(t)))); return h('div.fcampo' + (c.ops.join('').length > 14 || c.ops.length > 2 ? '.ancho' : ''), null, h('span', null, et), z, ay); }
          return h('label.fcampo.ancho', null, h('span', null, et), h('select', { onchange: (e) => cambia(i, +e.target.value) }, c.ops.map((t, j) => h('option', { value: String(j + 1), selected: j + 1 === c.opt }, caso(limpio(t))))), ay);
        }
        const texto = c.tipo === 'texto';
        const e = h('input', { id, type: 'text', inputmode: texto ? null : 'decimal', value: c.val, autocomplete: 'off', spellcheck: 'false', maxlength: String(Math.max(c.largo || 24, 24)), oninput: () => cambia(i, e.value.replace(/−/g, '-')), onfocus: () => e.select() });
        const neg = !texto && (c.min === undefined || c.min < 0);
        return h('div.fcampo' + (texto ? '.ancho' : ''), null, h('span', null, h('label', { for: id, html: mate(et) })), neg ? h('div.doble', null, e, h('button', { type: 'button', 'aria-label': 'Cambiar el signo', title: 'Cambiar el signo', onclick: () => { e.value = /^\s*-/.test(e.value) ? e.value.replace(/^\s*-/, '') : '-' + e.value; cambia(i, e.value); } }, icono('signo', 20))) : e, ay);
      });
      const f = h('form.forma' + (caja ? '.con' : ''), { onsubmit: (e) => { e.preventDefault(); hacer('acepta', vals()); } }, h('div.fcampos', null, C), caja, h('button.vh', { type: 'submit', tabindex: '-1', 'aria-hidden': 'true' }, 'Aceptar'));
      o.msg = (t) => { zMal.hidden = !t; zMal.textContent = t ? limpio(t) : ''; if (t) zMal.scrollIntoView({ block: 'nearest' }); };
      o.d = dialogo({ titulo: limpio(q.titulo), clase: caja || C.length > 6 ? 'medio' : '', cuerpo: h('div', null, f, zMal), pie: [boton('Cancelar', null, () => o.d.cerrar(), 'btn'), boton('Aceptar', 'bien', () => hacer('acepta', vals()), 'btn fuerte')], alCerrar: cierra });
      if (caja) previa();
      if (ancho.matches) o.d.caja.querySelector('input')?.focus();
    }
    D = o;
  }
  function abrePanel(q) {
    const o = { id: q.id }, zona = h('div.panel-c'), tira = h('div.pest', { role: 'group', 'aria-label': 'Secciones' });
    let act = q.sel;
    const muestra = (r) => {
      if (!r) return;
      if (r.graf) {
        const gr = figura(r.graf, { alto: Math.max(240, Math.min(520, innerHeight - 330)) });
        if (r.toca && r.graf.t === 'dib') { const s = gr.querySelector('svg'); s.style.cursor = 'pointer'; s.addEventListener('pointerdown', (e) => { const b = s.getBoundingClientRect(); muestra(api('toca_panel', (e.clientX - b.left) * r.graf.w / b.width, (e.clientY - b.top) * r.graf.h / b.height)); }); }
        meter(zona, gr, r.toca && h('div.mover', null, h('button', { type: 'button', 'aria-label': 'Punto anterior', onclick: () => muestra(api('mueve_panel', 'left')) }, icono('atras')), h('button', { type: 'button', 'aria-label': 'Punto siguiente', onclick: () => muestra(api('mueve_panel', 'right')) }, icono('sigue'))));
      } else {
        const B = [];                                                       // seguidos: textos, tablas, títulos y figuras
        let sig = [];
        const cierra = () => { if (sig.length) B.push(bloques(sig)); sig = []; };
        for (const b of r.L) if (b.t === 'dib') { cierra(); B.push(figura(b)); } else sig.push(b.s ? { ...b, s: palabra(b.s) } : b.t === 'tab' ? { ...b, cab: b.cab.map(palabra), filas: b.filas.map((f, i) => (b.mal && b.mal.includes(i) ? { ...f, mal: true, length: f.length } : f)).map((f) => (Array.isArray(f) ? f : Object.assign(Array.from(f), { mal: true }))) } : b);
        cierra();
        const P = simbolos(r.L.map((b) => (b.t === 'tab' ? { ...b, cab: b.cab.map(palabra) } : b)), (s) => columna(cfg.id, s));
        meter(zona, B, leyenda('Qué significa cada símbolo', P));
      }
    };
    const ir = (i) => { act = i; [...tira.children].forEach((b, j) => b.setAttribute('aria-pressed', j === i - 1)); tira.children[i - 1]?.scrollIntoView({ block: 'nearest', inline: 'center' }); try { muestra(api('pestana', i)); } catch (e) { console.error(e); meter(zona, h('p', null, limpio(e.message))); } o.d && o.d.caja.querySelector('.dlg-cuerpo').scrollTo(0, 0); };
    if (q.pest.length > 1) meter(tira, q.pest.map((t, i) => h('button', { type: 'button', onclick: () => ir(i + 1) }, nomb(t))));
    const pie = [];
    if (cfg.panelTecla && q.tecla && /^Barra/.test(q.titulo)) pie.push(boton('Barra anterior', 'atras', () => hacer('tecla_panel', '-'), 'btn'), boton('Barra siguiente', 'sigue', () => hacer('tecla_panel', '+'), 'btn'), boton('Leer en un punto', 'buscar', () => hacer('tecla_panel', 'x'), 'btn'));
    else if (q.enter) { const t = cfg.panelEntra?.find((x) => x[0].test(q.titulo)); pie.push(boton(t ? t[1] : 'Continuar', 'sigue', () => hacer('entra_panel'), 'btn fuerte')); }
    else if (q.pest.length > 3) pie.push(boton('Anterior', 'atras', () => ir(Math.max(1, act - 1)), 'btn'), boton('Siguiente', 'sigue', () => ir(Math.min(q.pest.length, act + 1)), 'btn'));
    o.d = dialogo({ titulo: limpio(q.titulo), clase: 'grande', cuerpo: h('div', null, q.pest.length > 1 && tira, zona), pie: pie.length ? pie : null, alCerrar: () => { if (V === o) { V = null; hacer('cierra_panel'); } } });
    V = o;
    o.relee = () => ir(act);
    ir(act);
  }

  // ---------------------------------------------------------------- empezar y guía
  function comenzar() {
    const d = dialogo({ titulo: cfg.empezarTit || 'Empezar con una estructura', clase: 'grande', cuerpo: h('div.empezar', null, [...cfg.nuevos, ...(viejo ? [{ n: 'Su dibujo anterior', d: `El de ${cfg.nom} antes de esta versión`, i: 'abrir', fn: () => hacer('abrir', viejo.d) }] : [])].map((q) => h('button', { type: 'button', onclick: () => { d.cerrar(); sale(); if (q.fn) return q.fn(hacer); menu(q.m[0], q.m[1]); if (q.op) hacer('elige', q.op); } }, h('span.graf-m', null, icono(q.i || 'nuevo', 44)), h('strong', null, q.n), h('small', null, q.d))),
      GRUPOS.map((q) => tarjeta(q.n, cfg.grupos?.[q.n]?.d, q.mini, () => { d.cerrar(); comenzarGrupo(q); })),
      INI.plantillas.map((n, i) => (n.includes(': ') ? null : tarjeta(n.replace(/ \(ejemplo\)/, ''), cfg.notas?.[i], i, () => { d.cerrar(); sale(); hacer('plantilla', i + 1); })))) });
  }
  // plantillas de un mismo tema («Tema: nombre»): una sola tarjeta que abre las suyas
  const GRUPOS = [];
  INI.plantillas.forEach((n, i) => { const [t, x] = n.split(': '); if (!x) return; let q = GRUPOS.find((r) => r.n === t); if (!q) GRUPOS.push(q = { n: t, L: [], mini: i }); q.L.push([x, i]); if (x === cfg.grupos?.[t]?.mini) q.mini = i; });
  const tarjeta = (n, d, i, fn) => { const z = h('span.graf-m'); setTimeout(() => { try { z.append(dibujo(api('mini', i + 1, 200, 120))); } catch (e) { console.warn(n, e); } }, 30 + 25 * i); return h('button', { type: 'button', onclick: fn }, z, h('strong', null, n), h('small', null, d || '')); };
  function comenzarGrupo(q) {
    const c = cfg.grupos?.[q.n] || {};
    const d = dialogo({ titulo: q.n, clase: 'grande', cuerpo: h('div', null, (c.texto || []).map((t) => h('p', null, t)), h('div.empezar.de-tema', null, q.L.map(([x, i]) => tarjeta(x, c.notas?.[x], i, () => { d.cerrar(); sale(); hacer('plantilla', i + 1); })))), pie: boton('Volver a las plantillas', 'atras', () => { d.cerrar(); comenzar(); }, 'btn') });
  }
  function sacar() {
    exportar({ app: cfg.nom, titulo: S.nom, archivo: cfg.archivo || cfg.id, unidades: S.uni, puntos: cfg.id !== 'redes', tablas: (n) => {
      const r = api('exportar', n);
      return Object.assign(r.hojas.map((t) => ({ nom: palabra(t.nom), nota: t.nota && palabra(t.nota), cab: t.cab.map(palabra), filas: t.filas.map((f) => f.map((v) => (cfg.id === 'redes' ? aNumero(v === '-' ? null : v) : v)).map((v) => (typeof v === 'string' ? palabra(v) : v))) })), { falta: r.falta && `Solo se exporta una parte. ${limpio(r.falta).replace(/ \(tecla \w\)/, '')}` });
    } });
  }
  function siglario() { dialogo({ titulo: 'Qué significa cada sigla', clase: 'medio', cuerpo: verGlosario(cfg.id) }); }
  function guia() { dialogo({ titulo: 'Guía rápida', clase: 'medio', cuerpo: h('div', null, cfg.ayuda.map((t) => (t.startsWith('#') ? h('h3', null, t.slice(1)) : h('p', null, t))), h('p.nota-l', null, 'Elaborada por Adrián Castro Ramírez. Los resultados deben revisarse con criterio profesional antes de usarse.')) }); }

  // ---------------------------------------------------------------- menús, iconos, barra de estado y atajos (comun/menus.js)
  function escritorio() {
    let fuerza = cfg.fuerzaInicial;
    const x = { api, hacer, menu, ancho: () => ancho.matches, nuevo: comenzar, guardar: guardarArchivo, abrir: abrirArchivo, exportar: sacar, imprimir, siglas: siglario, guia,
      atajos: () => dialogoAtajos(menus, cfg.atajosExtra), encuadrar: () => hacer('encuadrar', abajo()), vista: (v) => { hacer('vista', v); hacer('encuadrar', abajo()); },
      zoom: (f) => { solo('zoom', f); }, desbloquear: () => desbloquear(), dos: ponDos, hayDos: () => dos, fuerza: () => fuerza };
    const menus = cfg.menus(x);
    const ctx = { estado: () => S, orden: (o) => (o.m ? menu(...o.m) : o.fn()) };
    const bm = barraMenus(menus, ctx);
    const iconos = cfg.iconos && barraIconos(cfg.iconos.map((G) => G.map((q) => ({ ...q, o: buscarOrden(menus, q.o) }))), ctx);
    const est = barraEstado(api('unidades_lista'), (u) => hacer('unidades_poner', u));
    const arriba = raiz.querySelector('.barra');
    arriba.after(bm.el, ...(iconos ? [iconos.el] : []));
    raiz.append(est.el);
    document.body.classList.add('con-menus');
    atajos(menus, ctx, bm.cerrar);
    const estado = (S) => {
      if (S.res && (cfg.componentes || []).some((q) => q.que === S.res.que)) fuerza = S.res.que;
      iconos?.pone(S);
      est.unidad(S.uni);
      const s = S.sel, junto = [s.n && `${s.n} nodo${s.n > 1 ? 's' : ''}`, s.b && `${s.b} barra${s.b > 1 ? 's' : ''}`, s.l && `${s.l} lámina${s.l > 1 ? 's' : ''}`].filter(Boolean).join(', ');
      est.texto(S.tarea ? S.tarea.txt + '…' : junto ? `${junto} ${s.n + s.b + s.l > 1 ? 'elegidos' : 'elegido'}`.replace(/^1 lámina elegido$/, '1 lámina elegida')
        : !S.res && S.tool !== 'sel' ? `${cfg.guia(S)}${S.pts ? '. Toque otro punto, o arrastre' : ''}` : S.nn ? cfg.resumen(S) : 'Modelo vacío');
      if (S.res || S.tool === 'sel') est.xyz('');
    };
    PM = { menus, ctx, pone: estado, xyz: est.xyz };
  }

  zTit.hidden = true;
  if (cfg.menus) escritorio();
  new ResizeObserver(medir).observe(lienzo);
  medir();
  if (cfg.alIniciar) cfg.alIniciar({ api, hacer, menu, pone, bloqueado: (sigue) => frena(!!cfg.bloqueo && S.calc, sigue) });
  if (cfg.dosVistas) {
    ancho.addEventListener('change', () => { ponDos(!!prefV.on, false); if (!prefV.on) { PM?.pone(S); titulo(); } });
    if (prefV.on) ponDos(true, false);
  }
  if (!previo) comenzar();
  Object.assign(window, { __taller: { api, get k() { return k; }, px: (n) => { const p = api('donde', n), r = lz.getBoundingClientRect(); return [r.x + p.x * k, r.y + p.y * k]; }, hacer, menu, get S() { return S; }, M, cfg } });
}
