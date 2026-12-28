// app.js - App Estructural: editor táctil, resultados al instante y métodos paso a paso.
import { h, meter, icono, boton, aviso, dialogo, elegir, leerNum, num, bajar, subir, memoria, animar, quieto, esc, mate } from '../comun/ui.js';
import { cargarMotor } from '../comun/motor.js';
import { bloques } from '../comun/grafico.js';
import { controles } from '../comun/diagramas.js';
import { DIA, escalaDe, porSigno, escena, encajar, miniatura, apoyo, flecha, giro, limites, COL, maxAbs, maxDef } from './escena.js';
import { exportar } from '../comun/exportar.js';
import { significa, simbolos, leyenda, verGlosario } from '../comun/terminos.js';

const raiz = document.getElementById('app');
const ancho = matchMedia('(min-width: 1000px)');
let api;
try { api = await cargarMotor('motor.json'); } catch (e) {
  console.error(e);
  raiz.replaceChildren(h('div.cargando.error', { role: 'alert' }, h('p', null, 'No se pudo abrir la app. Revise la conexión e intente de nuevo.'), boton('Volver a intentar', 'girar', () => location.reload(), 'btn fuerte')));
  throw e;
}
const CLAVE = 'ingcivil-estructural';
const previo = memoria.leer(CLAVE);
if (previo) { try { api('abrir', previo.d); } catch (e) { console.warn(e); } }
const INI = api('inicio');
let fu = previo?.d?.u?.split('-')[0] || INI.fu, lu = previo?.d?.u?.split('-')[1] || INI.lu;

// ---------------------------------------------------------------- estado
let E, R, U, vista = 'dibujo', tool = 'sel', sel = null, diag = 'M', T = null, W = 0, H = 0, inicio = null, goma = null, paso = 0;
let barraTipo = 'portico', apoyoTipo = 'articulado', cargaTipo = 'P';
const CG = { P: { v: 10, dir: 'abajo' }, w: { v: 10, dir: 'abajo' }, M: { v: 10, dir: 'anti' }, T: { du: 20 } };
const dia = { ...DIA, ...(previo?.dia || {}), esc: { ...(previo?.dia?.esc || {}) } };                 // cómo se ven los diagramas
let metodo = null, amp = 1, parar = null, tg;

const DIR = { abajo: ['GY', -1, 'Hacia abajo'], arriba: ['GY', 1, 'Hacia arriba'], der: ['GX', 1, 'Hacia la derecha'], izq: ['GX', -1, 'Hacia la izquierda'], perp: ['L', -1, 'Perpendicular a la barra'] };
const APOYOS = [['articulado', 'Articulado', 'Impide moverse, permite girar'], ['rodilloX', 'Rodillo', 'Se mueve en horizontal'], ['empotrado', 'Empotrado', 'No se mueve ni gira'], ['rodilloY', 'Rodillo en pared', 'Se mueve en vertical'], ['inclinado', 'Rodillo inclinado', 'Con el ángulo que indique'], ['guiaX', 'Guía horizontal', 'Desliza sin girar'], ['guiaY', 'Guía vertical', 'Desliza sin girar'], ['resorte', 'Resorte', 'Apoyo elástico'], ['libre', 'Sin apoyo', 'Nodo libre']];
const nomApoyo = (t) => (APOYOS.find((a) => a[0] === t) || [0, 'Apoyo especial'])[1];
const estaticidad = (r) => (r.tipo === 'isostatica' || r.grado === 0 ? 'Estable e isostática' : `Estable, hiperestática de grado ${r.grado}`);

function guardar() { clearTimeout(tg); tg = setTimeout(() => memoria.poner(CLAVE, { d: api('guardar'), dia }), 300); }
addEventListener('pagehide', () => memoria.poner(CLAVE, { d: api('guardar'), dia }));
function leer() { E = api('estado'); U = E.uni; for (const k in U) if (U[k].u) U[k].u = U[k].u.replace(/([a-z])4$/, '$1⁴'); R = api('resolver'); if (sel && !(sel.t === 'nodo' ? E.m.nodos : E.m.barras)[sel.i]) sel = null; }
function cambio(encaja) { leer(); guardar(); if (encaja) ajustar(true); pintar(); panel(); estado(); if (vista === 'pasos') pasos(); }
function hacer(...a) { try { api('op', ...a); } catch (e) { aviso(e.message); cambio(); return false; } cambio(); return true; }

// ---------------------------------------------------------------- armazón
const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
svg.setAttribute('class', 'plano'); svg.setAttribute('role', 'application'); svg.setAttribute('aria-label', 'Dibujo de la estructura. Los nodos y barras también se eligen desde la lista del panel.');
const zEst = h('button.estado', { type: 'button', onclick: () => (R.estado === 'ok' ? ir('resultados') : R.nodo ? elige('nodo', R.nodo - 1) : null) }), zLee = h('div.lee', { hidden: true }), zVacio = h('div.sin', null);
const herr = h('div.herr', { role: 'toolbar', 'aria-label': 'Herramientas de dibujo' }, [['sel', 'Elegir', 'mano'], ['barra', 'Barra', 'barra'], ['apoyo', 'Apoyo', 'apoyo'], ['carga', 'Carga', 'carga'], ['borrar', 'Borrar', 'borrar']].map(([k, n, i]) => h('button', { type: 'button', 'data-k': k, onclick: () => usar(k) }, icono(i, 24), h('span', null, n))));
const bDes = h('button', { type: 'button', 'aria-label': 'Deshacer', title: 'Deshacer', onclick: () => { api('deshacer'); inicio = null; cambio(); } }, icono('deshacer')), bReh = h('button', { type: 'button', 'aria-label': 'Rehacer', title: 'Rehacer', onclick: () => { api('rehacer'); inicio = null; cambio(); } }, icono('rehacer'));
const zoomB = h('div.zoom', { role: 'group', 'aria-label': 'Vista' }, bDes, bReh, h('button', { type: 'button', 'aria-label': 'Acercar', title: 'Acercar', onclick: () => zoom(1.3) }, icono('mas')), h('button', { type: 'button', 'aria-label': 'Alejar', title: 'Alejar', onclick: () => zoom(1 / 1.3) }, icono('menos')), h('button', { type: 'button', 'aria-label': 'Ver todo', title: 'Ver todo', onclick: () => { ajustar(true); } }, icono('ajustar')));
const zDiag = h('div.diags', { role: 'group', 'aria-label': 'Resultado que se muestra' }, [['reac', 'Reacciones'], ['N', 'Axial'], ['V', 'Cortante'], ['M', 'Momento'], ['def', 'Deformada']].map(([k, n]) => h('button', { type: 'button', 'data-k': k, style: `--c:${COL[k]}`, onclick: () => { diag = k; crecer(); panel(); } }, n)));
const lienzo = h('div.lienzo', null, svg, zEst, zLee, zVacio, zoomB, zDiag);
const lado = h('aside.lado', { 'aria-label': 'Propiedades' });
const doc = h('div.doc', { hidden: true });
const nav = h('nav.partes', { 'aria-label': 'Partes de la app' }, [['dibujo', 'Dibujar', 'barra'], ['resultados', 'Resultados', 'resultado'], ['pasos', 'Paso a paso', 'pasos']].map(([k, n, i]) => h('button', { type: 'button', 'data-k': k, onclick: () => ir(k) }, icono(i), h('span', null, n))));
const siglario = () => dialogo({ titulo: 'Qué significa cada sigla', clase: 'medio', cuerpo: verGlosario('estructural') });
const ACC = [['Nueva', 'nuevo', comenzar], ['Unidades', 'unidades', verUnidades], ['Imprimir o PDF', 'imprimir', imprimir], ['Qué significa cada sigla', 'info', siglario], ['Exportar datos', 'exportar', sacar], ['Guardar archivo', 'guardar', () => { bajar(`estructura-${new Date().toISOString().slice(0, 10)}.json`, JSON.stringify(api('guardar'))); aviso('Archivo guardado en las descargas de su equipo'); }], ['Abrir archivo', 'abrir', () => subir((t) => { try { const d = JSON.parse(t); api('abrir', d); [fu, lu] = (d.u || 'kN-m').split('-'); sel = null; cambio(true); aviso('Archivo abierto'); } catch (e) { aviso(e instanceof SyntaxError ? 'Ese archivo no se puede leer. Elija uno guardado con esta app.' : e.message); } })]];
raiz.replaceChildren(h('header.barra', null, h('a.volver', { href: '../' }, icono('atras'), h('span', null, 'Apps')), h('div.titulo', null, 'Estructural'), nav,
  h('div.acc', null, ACC.map((a, i) => h('button.' + (i < 2 ? 'solo-ancho' : 'solo-extra'), { type: 'button', onclick: a[2] }, icono(a[1]), h('span', null, a[0]))),
    h('button.menu', { type: 'button', 'aria-label': 'Más opciones', onclick: () => { const L = ancho.matches ? ACC.slice(2) : ACC, d = dialogo({ titulo: 'Opciones', cuerpo: h('div.lista', null, L.map((a) => h('button.opcion', { type: 'button', onclick: () => { d.cerrar(); a[2](); } }, h('span', null, a[0]), icono(a[1])))) }); } }, icono('menu')))),
h('main.mesa', null, herr, lienzo, lado, doc));
document.body.classList.add('editor');

function ir(v) {
  vista = v; document.body.dataset.v = v; inicio = null; goma = null;
  for (const b of nav.children) b.setAttribute('aria-pressed', b.dataset.k === v);
  lienzo.hidden = lado.hidden = v === 'pasos'; doc.hidden = v !== 'pasos';
  zLee.hidden = true;
  if (v === 'pasos') pasos(); else { medirLienzo(); if (W) T = encuadre(); panel(); if (v === 'resultados') crecer(); else pintar(); }
}
function usar(k) { tool = k; inicio = null; goma = null; if (k !== 'sel') sel = null; pintar(); panel(); }
function elige(t, i) { if (vista !== 'dibujo') ir('dibujo'); tool = 'sel'; sel = { t, i }; pintar(); panel(); lado.scrollTop = 0; }

// ---------------------------------------------------------------- lienzo
const X = (x) => T.ox + T.k * x, Y = (y) => T.oy - T.k * y, IX = (p) => (p - T.ox) / T.k, IY = (p) => (T.oy - p) / T.k;
function margen() { return Math.min(110, Math.max(58, Math.min(W, H) * 0.2)); }
// deja libre la franja de arriba (estado) y la de abajo (botones) cuando la pantalla es angosta
function encuadre() { const chico = W < 700, a = chico ? 78 : 0, b = chico ? (vista === 'resultados' ? 88 : 44) : 0, t = encajar(E.m, W, Math.max(120, H - a - b), chico ? 46 : margen()); t.oy += a; return t; }
function ajustar(suave) {
  const a = T, b = encuadre();
  if (!a || !suave) { T = b; pintar(); return; }
  animar(260, (t) => { T = { k: a.k + (b.k - a.k) * t, ox: a.ox + (b.ox - a.ox) * t, oy: a.oy + (b.oy - a.oy) * t }; pintar(); });
}
function zoom(f, px = W / 2, py = H / 2) { const k = Math.max(1, Math.min(2000, T.k * f)), x = IX(px), y = IY(py); T = { k, ox: px - k * x, oy: py + k * y }; pintar(); }
function medirLienzo() {
  const r = lienzo.getBoundingClientRect(); if (r.width < 20) return;
  const w = Math.round(r.width), al = Math.round(r.height);
  if (w === W && al === H) return;
  W = w; H = al; svg.setAttribute('viewBox', `0 0 ${W} ${H}`);
  T = encuadre();
  pintar();
}
new ResizeObserver(medirLienzo).observe(lienzo);
// cuadrícula: medida "redonda" en la unidad elegida, según el acercamiento
function rejilla() { const f = U.long.f, m = 26 / T.k * f; const b = 10 ** Math.floor(Math.log10(m)); const q = [1, 2, 5, 10].map((n) => n * b).find((n) => n >= m * 0.999); return q / f; }
function pintar() {
  if (!T || vista === 'pasos') return;
  let g = '';
  paso = rejilla();
  if (vista === 'dibujo') {
    const f = U.long.f, cada = 72 / (paso * T.k) > 2.01 ? 5 : 72 / (paso * T.k) > 1 ? 2 : 1;
    let a = '', b = '', t = '';
    for (let i = Math.ceil(IX(0) / paso); i * paso <= IX(W); i++) { const x = Math.round(X(i * paso)) + 0.5; if (i % cada === 0) { b += `M${x} 0V${H}`; t += `<text x="${x + 3}" y="${H - 6}">${num(i * paso * f)}</text>`; } else a += `M${x} 0V${H}`; }
    for (let i = Math.ceil(IY(H) / paso); i * paso <= IY(0); i++) { const y = Math.round(Y(i * paso)) + 0.5; if (i % cada === 0) { b += `M0 ${y}H${W}`; if (y < H - 24) t += `<text x="5" y="${y - 4}">${num(i * paso * f)}</text>`; } else a += `M0 ${y}H${W}`; }
    g += `<path d="${a}" class="r1"/><path d="${b}" class="r2"/><g class="regla">${t}</g>`;
  }
  const vis = vista === 'resultados' && R.estado === 'ok' ? diag : null;
  g += escena(E.m, T, { uni: U, sel: vista === 'dibujo' ? sel : null, R, vista: vis, dia, amp, W, H, detalle: true, inicio });
  if (vista === 'resultados' && R.estado === 'mal' && R.nodo) { const n = E.m.nodos[R.nodo - 1]; if (n) g += `<circle cx="${X(n.x)}" cy="${Y(n.y)}" r="22" class="falla"/>`; }
  if (goma) g += `<path d="M${X(goma.x1)} ${Y(goma.y1)}L${X(goma.x2)} ${Y(goma.y2)}" class="goma"/><circle cx="${X(goma.x2)}" cy="${Y(goma.y2)}" r="9" class="iman"/>`;
  if (inicio) g += `<circle cx="${X(inicio.x)}" cy="${Y(inicio.y)}" r="9" class="iman"/>`;
  svg.innerHTML = g;
  const vacio = E.m.barras.length === 0 && !inicio && !goma;
  zVacio.hidden = !vacio;
  if (vacio && !zVacio.firstChild) meter(zVacio, h('p', null, 'Elija ', h('b', null, 'Barra'), ' y arrastre de un punto a otro, o empiece con una estructura lista.'), boton('Empezar con una lista', 'nuevo', comenzar, 'btn fuerte'));
  for (const b of herr.children) b.setAttribute('aria-pressed', b.dataset.k === tool);
  for (const b of zDiag.children) b.setAttribute('aria-pressed', b.dataset.k === diag);
  bDes.disabled = !E.des; bReh.disabled = !E.reh;
}
function crecer() { if (parar) parar(); amp = 0; parar = animar(diag === 'def' ? 700 : 420, (k) => { amp = k; pintar(); }); if (quieto()) { amp = 1; pintar(); } }
function vibrar() {                                                     // la deformada va y vuelve tres veces
  if (parar) parar(); if (quieto()) { amp = 1; return pintar(); }
  const t0 = performance.now(); let id;
  const f = (t) => { const s = (t - t0) / 1500; if (s >= 3 || diag !== 'def' || vista !== 'resultados') { amp = 1; return pintar(); } amp = 0.999 * Math.cos(2 * Math.PI * s); pintar(); id = requestAnimationFrame(f); };
  id = requestAnimationFrame(f); parar = () => cancelAnimationFrame(id);
}
function estado() {
  const e = R.estado;
  zEst.dataset.e = e; zEst.hidden = e === 'vacio';
  meter(zEst, icono(e === 'ok' ? 'bien' : 'ojo', 20), h('span', null, e === 'ok' ? estaticidad(R) : R.mecanismo ? 'Inestable: faltan apoyos o barras' + (R.nodo ? ` cerca del nodo ${R.nodo}` : '') : R.msg));
}

// ---------------------------------------------------------------- gestos: tocar, arrastrar, mover con dos dedos y rueda
const dedos = new Map(); let gesto = null;
const pos = (e) => { const r = svg.getBoundingClientRect(); return { x: e.clientX - r.left, y: e.clientY - r.top }; };
function cercaNodo(p, rad) { let b = -1, d = rad * rad; E.m.nodos.forEach((n, i) => { const q = (X(n.x) - p.x) ** 2 + (Y(n.y) - p.y) ** 2; if (q < d) { d = q; b = i; } }); return b; }
function cercaBarra(p, rad) {
  let b = null, d = rad;
  E.m.barras.forEach((q, e) => {
    const a = E.m.nodos[q.ni - 1], c = E.m.nodos[q.nj - 1], ax = X(a.x), ay = Y(a.y), bx = X(c.x) - ax, by = Y(c.y) - ay, l = bx * bx + by * by, t = Math.max(0, Math.min(1, ((p.x - ax) * bx + (p.y - ay) * by) / l));
    const k = Math.hypot(ax + bx * t - p.x, ay + by * t - p.y); if (k < d) { d = k; b = { e, x: t * q.L }; }
  });
  return b;
}
function iman(p, tacto) {                                                // punto del modelo: nodo, punto de barra o cuadrícula
  const i = cercaNodo(p, tacto ? 24 : 15); if (i >= 0) return { ...E.m.nodos[i], nodo: i };
  const x = Math.round(IX(p.x) / paso) * paso, y = Math.round(IY(p.y) / paso) * paso;
  return { x: +x.toPrecision(12), y: +y.toPrecision(12), nodo: -1 };
}
const enPaso = (b) => { const L = E.m.barras[b.e].L, f = U.long.f; let x = Math.round(b.x / paso) * paso; if (Math.abs(b.x - L / 2) * T.k < 14) x = L / 2; return Math.max(0, Math.min(L, x)); };
svg.addEventListener('pointerdown', (e) => {
  if (e.button > 1) return;
  svg.setPointerCapture(e.pointerId);
  const p = pos(e); dedos.set(e.pointerId, p);
  if (document.activeElement?.blur && document.activeElement !== document.body) document.activeElement.blur();
  if (dedos.size === 2) { goma = null; if (gesto?.t === 'nodo') pintar(); const [a, b] = [...dedos.values()]; gesto = { t: 'pinza', d: Math.hypot(a.x - b.x, a.y - b.y), cx: (a.x + b.x) / 2, cy: (a.y + b.y) / 2, T: { ...T } }; return; }
  if (dedos.size > 2) return;
  const tacto = e.pointerType !== 'mouse';
  gesto = { t: 'toque', p, tacto, T: { ...T } };
  if (vista === 'dibujo' && tool === 'barra' && e.button === 0) { gesto.a = iman(p, tacto); }
  if (vista === 'dibujo' && tool === 'sel') { const i = cercaNodo(p, tacto ? 24 : 14); if (i >= 0) gesto.nodo = i; }
});
svg.addEventListener('pointermove', (e) => {
  const p = pos(e);
  if (!dedos.has(e.pointerId)) { if (vista === 'resultados') leerEn(p, 40); else if (vista === 'dibujo' && tool === 'barra' && inicio) { const q = iman(p, false); goma = { x1: inicio.x, y1: inicio.y, x2: q.x, y2: q.y }; pintar(); } return; }
  dedos.set(e.pointerId, p);
  if (!gesto) return;
  if (gesto.t === 'pinza') {
    if (dedos.size < 2) return;
    const [a, b] = [...dedos.values()], d = Math.hypot(a.x - b.x, a.y - b.y), cx = (a.x + b.x) / 2, cy = (a.y + b.y) / 2, G = gesto, k = Math.max(1, Math.min(2000, G.T.k * d / G.d)), mx = (G.cx - G.T.ox) / G.T.k, my = (G.T.oy - G.cy) / G.T.k;
    T = { k, ox: cx - k * mx, oy: cy + k * my }; pintar(); return;
  }
  if (gesto.t === 'toque' && Math.hypot(p.x - gesto.p.x, p.y - gesto.p.y) > (gesto.tacto ? 9 : 4)) gesto.t = vista === 'resultados' ? 'leer' : gesto.a ? 'trazo' : gesto.nodo >= 0 ? 'nodo' : 'mover';
  if (gesto.t === 'leer') { if (!leerEn(p, 60)) { gesto.t = 'mover'; } else return; }
  if (gesto.t === 'mover') { T = { ...T, ox: gesto.T.ox + p.x - gesto.p.x, oy: gesto.T.oy + p.y - gesto.p.y }; pintar(); }
  else if (gesto.t === 'trazo') { const q = iman(p, gesto.tacto); goma = { x1: gesto.a.x, y1: gesto.a.y, x2: q.x, y2: q.y }; pintar(); }
  else if (gesto.t === 'nodo') {
    const x = +(Math.round(IX(p.x) / paso) * paso).toPrecision(12), y = +(Math.round(IY(p.y) / paso) * paso).toPrecision(12), n = E.m.nodos[gesto.nodo];
    if (!gesto.o) gesto.o = { x: n.x, y: n.y };
    n.x = x; n.y = y; E.m.barras.forEach((b) => { const a = E.m.nodos[b.ni - 1], c = E.m.nodos[b.nj - 1], L = Math.hypot(a.x - c.x, a.y - c.y); b.cargas.forEach((q) => { if (q.b !== undefined && Math.abs(q.b - b.L) < 1e-6) q.b = L; }); b.L = L; }); pintar();
  }
});
function soltar(e) {
  if (!dedos.has(e.pointerId)) return;
  const p = pos(e), g = gesto; dedos.delete(e.pointerId);
  if (dedos.size) { if (g?.t === 'pinza') gesto = { t: 'fin' }; return; }
  gesto = null;
  if (e.type === 'pointercancel') { goma = null; cambio(); return; }
  if (!g || g.t === 'fin' || g.t === 'pinza' || g.t === 'mover' || g.t === 'leer') return;
  if (g.t === 'nodo') { const n = E.m.nodos[g.nodo]; sel = { t: 'nodo', i: g.nodo }; if (n.x === g.o.x && n.y === g.o.y) return cambio(); hacer('mover', g.nodo + 1, n.x, n.y); return; }
  if (g.t === 'trazo') { const q = iman(p, g.tacto); goma = null; inicio = null; if (q.x === g.a.x && q.y === g.a.y) { inicio = g.a; pintar(); panel(); } else trazar(g.a, q); return; }
  toque(p, g);
}
svg.addEventListener('pointerup', soltar); svg.addEventListener('pointercancel', soltar);
svg.addEventListener('pointerleave', () => { if (vista === 'resultados' && !dedos.size) zLee.hidden = true, svg.querySelector('.marcador')?.remove(); });
svg.addEventListener('wheel', (e) => { e.preventDefault(); const p = pos(e); zoom(Math.exp(-e.deltaY * (e.ctrlKey ? 0.01 : 0.0015)), p.x, p.y); }, { passive: false });
function trazar(a, b) { const n0 = E.m.barras.length; if (hacer('barra', a.x, a.y, b.x, b.y, barraTipo) && n0 === 0) aviso('Bien. Ahora ponga los apoyos con el botón Apoyo'); }
function toque(p, g) {
  const rn = g.tacto ? 26 : 15, i = cercaNodo(p, rn), b = cercaBarra(p, g.tacto ? 24 : 13);
  if (vista === 'resultados') { const q = R.estado === 'ok' && cercaBarra(p, g.tacto ? 30 : 16); if (q) verBarra(q.e, q.x); else leerEn(p, 70); return; }
  if (tool === 'sel') { sel = i >= 0 ? { t: 'nodo', i } : b ? { t: 'barra', i: b.e } : null; pintar(); panel(); lado.scrollTop = 0; }
  else if (tool === 'barra') { const q = iman(p, g.tacto); if (!inicio) { inicio = q; pintar(); panel(); } else { const a = inicio; inicio = null; goma = null; if (a.x === q.x && a.y === q.y) { pintar(); panel(); } else trazar(a, q); } }
  else if (tool === 'apoyo') { if (i < 0) return aviso('Toque un nodo (los círculos) para poner el apoyo'); if (apoyoTipo === 'inclinado') pedirAngulo(i); else if (apoyoTipo === 'resorte') pedirResorte(i); else hacer('apoyo', i + 1, apoyoTipo); }
  else if (tool === 'carga') ponerCarga(i, b);
  else if (tool === 'borrar') { if (i >= 0) hacer('borrar_nodo', i + 1); else if (b) hacer('borrar_barra', b.e + 1); }
}
function ponerCarga(i, b) {
  const c = CG[cargaTipo];
  if (cargaTipo === 'P') {
    const [dir, s] = DIR[c.dir], v = c.v / U.fuerza.f * s;
    if (i >= 0 && dir !== 'L') return hacer('sumar_nodo', i + 1, dir === 'GX' ? v : 0, dir === 'GY' ? v : 0, 0);
    if (b) return hacer('carga_barra', b.e + 1, { t: 'P', a: enPaso(b), p: v, dir });
    return aviso('Toque un nodo o una barra para poner la fuerza');
  }
  if (cargaTipo === 'M') {
    const v = c.v / U.momento.f * (c.dir === 'anti' ? 1 : -1);
    if (i >= 0) return hacer('sumar_nodo', i + 1, 0, 0, v);
    if (b) return hacer('carga_barra', b.e + 1, { t: 'M', a: enPaso(b), m: v });
    return aviso('Toque un nodo o una barra para poner el momento');
  }
  if (!b) return aviso('Toque una barra para poner la carga');
  if (cargaTipo === 'w') { const [dir, s] = DIR[c.dir]; const v = c.v / U.dist.f * s; return hacer('carga_barra', b.e + 1, { t: 'w', w1: v, w2: v, dir }); }
  hacer('carga_barra', b.e + 1, { t: 'T', du: c.du / U.temp.f, dg: 0 });
}
function leerEn(p, rad) {
  svg.querySelector('.marcador')?.remove();
  const b = R.estado === 'ok' && cercaBarra(p, rad); zLee.hidden = !b; if (!b) return false;
  const q = E.m.barras[b.e], a = E.m.nodos[q.ni - 1], c = E.m.nodos[q.nj - 1], t = b.x / q.L, v = api('en', b.e + 1, b.x);
  const g = document.createElementNS('http://www.w3.org/2000/svg', 'circle'); g.setAttribute('class', 'marcador'); g.setAttribute('r', 7); g.setAttribute('cx', X(a.x + (c.x - a.x) * t)); g.setAttribute('cy', Y(a.y + (c.y - a.y) * t)); svg.append(g);
  const I = [['N', 'N', 'fuerza', v.N], ['V', 'V', 'fuerza', v.V], ['M', 'M', 'momento', v.M], ['def', 'Δ', 'desp', Math.hypot(v.u, v.v)]];
  zLee.innerHTML = `<span>Barra ${b.e + 1}, x = <b>${num(b.x * U.long.f, 3)}</b> ${U.long.u}</span>` + I.map(([k, n, u, z]) => `<span class="${k === diag ? 'act' : ''}" style="--c:${COL[k]}">${n} = <b>${num(Math.abs(z) < 1e-10 ? 0 : z * U[u].f)}</b> ${U[u].u}</span>`).join('');
  return true;
}
addEventListener('keydown', (e) => {
  if (document.querySelector('.velo') || /INPUT|SELECT|TEXTAREA/.test(e.target.tagName)) return;
  if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'z') { e.preventDefault(); api(e.shiftKey ? 'rehacer' : 'deshacer'); cambio(); } else if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'y') { e.preventDefault(); api('rehacer'); cambio(); }
  else if (e.key === 'Escape') { inicio = null; goma = null; sel = null; tool = 'sel'; pintar(); panel(); } else if ((e.key === 'Delete' || e.key === 'Backspace') && sel && vista === 'dibujo') { const s = sel; sel = null; hacer(s.t === 'nodo' ? 'borrar_nodo' : 'borrar_barra', s.i + 1); }
});

// ---------------------------------------------------------------- panel de propiedades
const val = (cant, v, c = 4) => `${num(v * U[cant].f, c)} ${U[cant].u}`;
function campo({ etq, cant, v, u, fn, ayuda, neg = true, pos, clase = '' }) {
  const f = cant ? U[cant].f : 1, un = u ?? (cant ? U[cant].u : ''), txt = v === null || v === undefined ? '' : String(+(v * f).toPrecision(6));
  const er = h('p.error', { hidden: true, role: 'alert' });
  const inp = h('input', { type: 'text', inputmode: 'decimal', autocomplete: 'off', enterkeyhint: 'done', value: txt, 'aria-label': etq.replace(/<[^>]+>/g, ''), onfocus: () => setTimeout(() => document.activeElement === inp && inp.select(), 0), onkeydown: (e) => { if (e.key === 'Enter') inp.blur(); },
    onchange: () => { const x = leerNum(inp.value); const m = x === null ? 'Escriba un número' : pos && x <= 0 ? 'Debe ser mayor que 0' : !neg && x < 0 ? 'No puede ser negativo' : ''; er.textContent = m; er.hidden = !m; inp.setAttribute('aria-invalid', !!m); if (!m) fn(x / f, inp); } });
  const c = h('div.campo.caja' + clase, null, h('label.etq', { html: etq, onclick: () => inp.focus() }), h('div.entrada', null, inp, neg && !pos && h('button.signo', { type: 'button', 'aria-label': 'Cambiar el signo', onclick: () => { inp.value = /^\s*[-−]/.test(inp.value) ? inp.value.replace(/^\s*[-−]/, '') : '-' + inp.value; inp.dispatchEvent(new Event('change')); } }, '±'), un && h('span.uni', null, un)), h('div.extra', null, er, ayuda && h('p.ayuda', null, ayuda)));
  c.valor = () => { const x = leerNum(inp.value); return x === null || (pos && x <= 0) || (!neg && x < 0) ? null : x / f; };
  return c;
}
const segm = (ops, act, fn, col) => h('div.segm' + (col ? '.col' : ''), null, ops.map(([k, n]) => h('button', { type: 'button', 'aria-pressed': String(k === act), onclick: () => fn(k) }, n)));
const dibA = (t) => `<svg viewBox="-24 -12 48 56" aria-hidden="true"><g transform="${t === 'rodilloY' || t === 'guiaY' ? 'translate(-14 16) rotate(-90)' : t === 'inclinado' ? 'translate(0 -4) rotate(-20) scale(.9)' : ''}">${apoyo(t)}<circle r="5" fill="#fff" stroke="#17212b" stroke-width="2.5"/></g></svg>`;
const galApoyo = (act, fn, todos) => h('div.gal-ap', null, APOYOS.slice(0, todos ? 9 : 8).map(([k, n]) => h('button' + (k === act ? '.sel' : ''), { type: 'button', 'aria-pressed': String(k === act), onclick: () => fn(k) }, h('span', { html: dibA(k) }), h('strong', null, n))));
const dibD = (k) => { const v = { abajo: [16, 5, 16, 27], arriba: [16, 27, 16, 5], der: [5, 16, 27, 16], izq: [27, 16, 5, 16], perp: [20, 4, 14, 24] }[k]; return `<svg viewBox="0 0 32 32" width="30" height="30" aria-hidden="true">${k === 'perp' ? '<path d="M3 21l26 7" stroke="#17212b" stroke-width="3"/>' : ''}${k === 'anti' || k === 'hor' ? giro(16, 17, k === 'anti' ? 1 : -1, 'currentColor', 10) : flecha(...v, 'currentColor', 3, 9)}</svg>`; };
const dirs = (L, act, fn) => h('div.dirs', { role: 'group', 'aria-label': 'Dirección' }, L.map(([k, n]) => h('button', { type: 'button', 'aria-pressed': String(k === act), onclick: () => fn(k) }, h('span', { html: dibD(k) }), h('span', null, n))));
const DIRS = Object.entries(DIR).map(([k, v]) => [k, v[2]]), GIROS = [['anti', 'Antihorario'], ['hor', 'Horario']];
const ayudaP = (t) => h('p.guia', null, icono('info', 20), h('span', null, t));

function panel() {
  if (vista === 'pasos') return;
  if (vista === 'resultados') return panelRes();
  const L = [];
  if (tool === 'barra') {
    L.push(h('h2', null, 'Dibujar barras'), ayudaP(inicio ? 'Ahora toque donde termina la barra.' : 'Arrastre de un punto a otro, o toque el inicio y luego el final.'),
      h('div.campo', null, h('span.etq', null, 'Unión con las demás barras'), segm([['portico', 'Rígida (marco)'], ['cercha', 'Articulada (cercha)']], barraTipo, (k) => { barraTipo = k; panel(); })),
      E.m.barras.length > 0 && boton('Material y sección de todas', 'seccion', () => dlgSeccion(0), 'btn'));
  } else if (tool === 'apoyo') {
    L.push(h('h2', null, 'Poner apoyos'), ayudaP('Elija el apoyo y toque el nodo donde va.'), galApoyo(apoyoTipo, (k) => { apoyoTipo = k; panel(); }, true));
  } else if (tool === 'carga') {
    const c = CG[cargaTipo], n = { P: 'Toque el nodo o el punto de la barra donde va la fuerza.', w: 'Toque la barra que recibe la carga. Se aplica en todo el largo; después puede ajustar el tramo.', M: 'Toque el nodo o el punto de la barra.', T: 'Toque la barra que cambia de temperatura.' };
    L.push(h('h2', null, 'Poner cargas'), h('div.tipos', null, [['P', 'Fuerza', flecha(20, 4, 20, 30, COL.carga, 3.5, 11) + '<path d="M2 34H38" stroke="#17212b" stroke-width="4"/>'], ['w', 'Repartida', [6, 15, 25, 34].map((x) => flecha(x, 10, x, 30, COL.carga, 2, 7)).join('') + `<path d="M6 10H34" stroke="${COL.carga}" stroke-width="2.5"/><path d="M2 34H38" stroke="#17212b" stroke-width="4"/>`], ['M', 'Momento', giro(20, 22, 1, COL.momento, 13) + '<path d="M2 34H38" stroke="#17212b" stroke-width="4"/>'], ['T', 'Temperatura', '<path d="M17 6a3 3 0 0 1 6 0v14a7 7 0 1 1-6 0z" fill="#fff" stroke="#17212b" stroke-width="2.500"/><circle cx="20" cy="26" r="4" fill="#c0262d"/><path d="M20 26V12" stroke="#c0262d" stroke-width="3"/>']].map(([k, t, d]) => h('button', { type: 'button', 'aria-pressed': String(k === cargaTipo), onclick: () => { cargaTipo = k; panel(); } }, h('span', { html: `<svg viewBox="0 0 40 38" width="40" height="38" aria-hidden="true">${d}</svg>` }), h('strong', null, t)))));
    if (cargaTipo === 'T') L.push(campo({ etq: 'Cambio de temperatura', u: U.temp.u, v: c.du, fn: (v) => { c.du = v; } }));
    else L.push(campo({ etq: { P: 'Magnitud', w: 'Magnitud', M: 'Magnitud' }[cargaTipo], u: U[{ P: 'fuerza', w: 'dist', M: 'momento' }[cargaTipo]].u, v: c.v, pos: true, neg: false, fn: (v) => { c.v = v; } }), dirs(cargaTipo === 'M' ? GIROS : DIRS, c.dir, (k) => { c.dir = k; panel(); }));
    L.push(ayudaP(n[cargaTipo]));
  } else if (tool === 'borrar') L.push(h('h2', null, 'Borrar'), ayudaP('Toque un nodo o una barra para quitarlo. Con Deshacer vuelve atrás.'), E.m.barras.length > 0 && boton('Vaciar todo', 'borrar', () => { api('vaciar'); sel = null; cambio(true); aviso('Se borró la estructura', { txt: 'Deshacer', fn: () => { api('deshacer'); cambio(true); } }); }, 'btn peligro'));
  else if (sel?.t === 'nodo') panelNodo(L); else if (sel?.t === 'barra') panelBarra(L);
  else {
    const n = E.m.nodos.length;
    L.push(h('h2', null, 'Su estructura'), n ? ayudaP('Toque un nodo o una barra para cambiarlo. Arrastre un nodo para moverlo.') : ayudaP('Todavía no hay nada dibujado.'));
    if (n) L.push(h('div.campo', null, h('span.etq', null, 'Nodos'), h('div.nums', null, E.m.nodos.map((_, i) => h('button', { type: 'button', 'aria-label': `Nodo ${i + 1}`, onclick: () => elige('nodo', i) }, i + 1)))), h('div.campo', null, h('span.etq', null, 'Barras'), h('div.nums', null, E.m.barras.map((_, i) => h('button', { type: 'button', 'aria-label': `Barra ${i + 1}`, onclick: () => elige('barra', i) }, i + 1)))), h('div.fila', null, boton('Material y sección de todas', 'seccion', () => dlgSeccion(0), 'btn'), E.m.barras.length > 0 && boton('Ver resultados', 'resultado', () => ir('resultados'), 'btn fuerte')));
    else L.push(boton('Empezar con una lista', 'nuevo', comenzar, 'btn fuerte'));
  }
  meter(lado, h('div.cont', null, L));
}
function panelNodo(L) {
  const i = sel.i, n = E.m.nodos[i], c = n.carga || { fx: 0, fy: 0, mz: 0 }, a = n.apoyo;
  L.push(h('div.cab-p', null, h('h2', null, `Nodo ${i + 1}`), boton('Borrar', 'borrar', () => { sel = null; hacer('borrar_nodo', i + 1); }, 'btn peligro')),
    h('div.campo', null, h('span.etq', null, 'Apoyo'), h('button.elige-sec', { type: 'button', onclick: () => { const d = dialogo({ titulo: `Apoyo del nodo ${i + 1}`, cuerpo: galApoyo(n.tipo, (k) => { d.cerrar(); if (k === 'inclinado') pedirAngulo(i); else if (k === 'resorte') pedirResorte(i); else hacer('apoyo', i + 1, k); }, true) }); } }, h('span.fig', { html: dibA(n.tipo) }), h('span.nom', null, nomApoyo(n.tipo)), h('span.cambia', null, 'Cambiar'))),
    n.tipo === 'inclinado' && campo({ etq: 'Ángulo del plano', u: '°', v: a.ang, fn: (v) => hacer('apoyo', i + 1, 'inclinado', v) }),
    n.tipo === 'resorte' && boton('Cambiar rigideces', 'datos', () => pedirResorte(i), 'btn'),
    h('h3', null, 'Cargas en el nodo'), h('div.campos', null, campo({ etq: 'Fuerza horizontal', cant: 'fuerza', v: c.fx, ayuda: '+ a la derecha', fn: (v) => hacer('carga_nodo', i + 1, v, c.fy, c.mz) }), campo({ etq: 'Fuerza vertical', cant: 'fuerza', v: c.fy, ayuda: '+ hacia arriba', fn: (v) => hacer('carga_nodo', i + 1, c.fx, v, c.mz) }), campo({ etq: 'Momento', cant: 'momento', v: c.mz, ayuda: '+ antihorario', fn: (v) => hacer('carga_nodo', i + 1, c.fx, c.fy, v) })),
    h('h3', null, 'Posición'), h('div.campos', null, campo({ etq: 'X', cant: 'long', v: n.x, fn: (v) => hacer('mover', i + 1, v, n.y) }), campo({ etq: 'Y', cant: 'long', v: n.y, fn: (v) => hacer('mover', i + 1, n.x, v) })));
  if (a) {
    const inc = n.tipo === 'inclinado';
    L.push(h('details.mas', { open: !!(a.dx || a.dy || a.drz || a.dn) }, h('summary', null, 'Asentamiento del apoyo', icono('abajo')), h('div.campos', null,
      !inc && a.ux && campo({ etq: 'Horizontal', cant: 'desp', v: a.dx, fn: (v) => hacer('asiento', i + 1, v, a.dy, a.drz) }), (inc || a.uy) && campo({ etq: inc ? 'Perpendicular al plano' : 'Vertical', cant: 'desp', v: inc ? a.dn : a.dy, ayuda: '− si baja', fn: (v) => hacer('asiento', i + 1, a.dx, v, a.drz) }), !inc && a.rz && campo({ etq: 'Giro', cant: 'giro', v: a.drz, fn: (v) => hacer('asiento', i + 1, a.dx, a.dy, v) }))));
  }
}
const nomCarga = (q) => { const d = q.dir && Object.values(DIR).find((x) => x[0] === q.dir && (x[1] === Math.sign(q.p ?? (q.w1 || q.w2)) || q.dir === 'L')); const m = (v) => num(Math.abs(v)); return q.t === 'P' ? `Fuerza de ${m(q.p * U.fuerza.f)} ${U.fuerza.u}, ${(d ? d[2] : 'a lo largo de la barra').toLowerCase()}` : q.t === 'w' ? `Repartida de ${q.w1 === q.w2 ? '' : m(q.w1 * U.dist.f) + ' a '}${m(q.w2 * U.dist.f)} ${U.dist.u}` : q.t === 'M' ? `Momento de ${m(q.m * U.momento.f)} ${U.momento.u}` : q.t === 'T' ? `Temperatura ${val('temp', q.du)}` : q.t === 'Pi' ? `Fuerza de ${m(q.p * U.fuerza.f)} ${U.fuerza.u} a ${num(q.ang)}°` : q.t === 'err' ? `Error de fabricación ${val('desp', q.d)}` : 'Carga repartida especial'; };
function panelBarra(L) {
  const e = sel.i, b = E.m.barras[e];
  L.push(h('div.cab-p', null, h('h2', null, `Barra ${e + 1}`), boton('Borrar', 'borrar', () => { sel = null; hacer('borrar_barra', e + 1); }, 'btn peligro')), h('p.guia', null, `Une los nodos ${b.ni} y ${b.nj}. Mide ${val('long', b.L)}.`),
    h('h3', null, 'Cargas'), b.cargas.length ? h('div.lista', null, b.cargas.map((q, k) => h('div.item', null, h('button', { type: 'button', onclick: () => dlgCarga(e, k) }, nomCarga(q)), h('button.redondo', { type: 'button', 'aria-label': 'Quitar la carga', onclick: () => hacer('quitar_carga', e + 1, k + 1) }, icono('x', 18))))) : h('p.ayuda', null, 'Sin cargas.'), b.tipo !== 'cercha' && boton('Agregar carga', 'mas', () => { const x = E.m.barras[e]; dlgCarga(e, -1, { t: 'w', a: 0, b: x.L, w1: -10 / U.dist.f, w2: -10 / U.dist.f, dir: 'GY' }); }, 'btn suave'),
    h('h3', null, 'Material y sección'), h('button.elige-sec', { type: 'button', onclick: () => dlgSeccion(e + 1) }, h('span.nom', null, b.sec ? `${b.mat ? b.mat + ', ' : ''}${b.sec}` : `E = ${val('E', b.E)}`, h('small', null, `A = ${val('A', b.A)}, I = ${val('I', b.I)}`)), h('span.cambia', null, 'Cambiar')),
    h('h3', null, 'Uniones'), segm([['portico', 'Rígida (marco)'], ['cercha', 'Articulada (cercha)'], ['rigida', 'Infinitamente rígida']], b.tipo, (k) => hacer('tipo', e + 1, k), true),
    b.tipo !== 'cercha' && h('div.checks', null, [['i', b.ni, b.rot_i], ['j', b.nj, b.rot_j]].map(([k, n, v]) => h('label.check', null, h('input', { type: 'checkbox', checked: !!v, onchange: (x) => hacer('rotula', e + 1, k, x.target.checked) }), h('span', null, `Rótula en el nodo ${n}`)))),
    boton('Dividir con un nodo', 'mas', () => { let c; const d = dialogo({ titulo: 'Dividir la barra', clase: 'chico', cuerpo: c = campo({ etq: `Distancia desde el nodo ${b.ni}`, cant: 'long', v: b.L / 2, pos: true, fn: () => {} }), pie: [boton('Cancelar', null, () => d.cerrar(), 'btn'), boton('Dividir', null, () => { const v = c.valor(); if (v !== null && hacer('dividir', e + 1, v)) d.cerrar(); }, 'btn fuerte')] }); }, 'btn'));
}
function pedirAngulo(i) { let c; const n = E.m.nodos[i]; const d = dialogo({ titulo: 'Rodillo inclinado', clase: 'chico', cuerpo: c = campo({ etq: 'Ángulo del plano con la horizontal', u: '°', v: n.apoyo?.ang ?? 30, fn: () => {} }), pie: [boton('Cancelar', null, () => d.cerrar(), 'btn'), boton('Poner apoyo', null, () => { const v = c.valor(); if (v !== null && hacer('apoyo', i + 1, 'inclinado', v)) d.cerrar(); }, 'btn fuerte')] }); }
function pedirResorte(i) {
  const a = E.m.nodos[i].apoyo || {}, C = [campo({ etq: 'Rigidez horizontal', cant: 'rig', v: a.kx || 0, neg: false, fn: () => {} }), campo({ etq: 'Rigidez vertical', cant: 'rig', v: a.ky || 1000 / U.rig.f, neg: false, fn: () => {} }), campo({ etq: 'Rigidez al giro', cant: 'rigrot', v: a.kr || 0, neg: false, fn: () => {} })];
  const d = dialogo({ titulo: `Resorte en el nodo ${i + 1}`, clase: 'chico', cuerpo: [h('p.ayuda', null, 'Deje en 0 lo que no tenga resorte.'), C], pie: [boton('Cancelar', null, () => d.cerrar(), 'btn'), boton('Poner resorte', null, () => { const v = C.map((c) => c.valor()); if (v.every((x) => x !== null) && hacer('resorte', i + 1, ...v)) d.cerrar(); }, 'btn fuerte')] });
}
function dlgCarga(e, k, nueva) {
  const b = E.m.barras[e], q = structuredClone(k >= 0 ? b.cargas[k] : nueva);
  const cu = h('div.cont'); let F = {};
  const dk = () => { const s = Math.sign(q.p ?? (q.w1 || q.w2)); return Object.keys(DIR).find((x) => DIR[x][0] === q.dir && (DIR[x][1] === s || q.dir === 'L')); };
  const signo = () => DIR[F.dir]?.[1] ?? 1;
  function armar() {
    if (q.t === 'P' || q.t === 'w') F.dir = dk(); if (q.t === 'M') F.dir = q.m >= 0 ? 'anti' : 'hor';
    const C = [], c = (id, o) => { F[id] = campo({ fn: () => {}, ...o }); return F[id]; };
    if (k < 0) C.push(segm([['w', 'Repartida'], ['P', 'Fuerza'], ['M', 'Momento'], ['T', 'Temperatura']], q.t, (t) => { for (const x in q) delete q[x]; Object.assign(q, t === 'w' ? nueva : t === 'P' ? { t, a: b.L / 2, p: -10 / U.fuerza.f, dir: 'GY' } : t === 'M' ? { t, a: b.L / 2, m: 10 / U.momento.f } : { t, du: 20 / U.temp.f, dg: 0 }); F = {}; armar(); }));
    if (q.t === 'P') C.push(h('div.campos', null, c('p', { etq: 'Magnitud', cant: 'fuerza', v: q.dir === 'LX' ? q.p : Math.abs(q.p), pos: q.dir !== 'LX' }), c('a', { etq: `Distancia desde el nodo ${b.ni}`, cant: 'long', v: q.a, neg: false })));
    else if (q.t === 'w') { const s = q.dir === 'LX' ? 1 : Math.sign(q.w1 || q.w2); C.push(h('div.campos', null, c('w1', { etq: 'Valor al inicio', cant: 'dist', v: q.w1 * s, neg: true }), c('w2', { etq: 'Valor al final', cant: 'dist', v: q.w2 * s, neg: true }), c('a', { etq: `Empieza a (desde el nodo ${b.ni})`, cant: 'long', v: q.a, neg: false }), c('b', { etq: 'Termina a', cant: 'long', v: q.b, neg: false }))); }
    else if (q.t === 'M') C.push(h('div.campos', null, c('m', { etq: 'Magnitud', cant: 'momento', v: Math.abs(q.m), pos: true }), c('a', { etq: `Distancia desde el nodo ${b.ni}`, cant: 'long', v: q.a, neg: false })));
    else if (q.t === 'T') C.push(h('div.campos', null, c('du', { etq: 'Cambio uniforme', cant: 'temp', v: q.du }), c('dg', { etq: 'Diferencia entre caras', cant: 'temp', v: q.dg || 0, ayuda: 'Cara inferior menos superior' }), c('h', { etq: 'Altura de la sección', cant: 'canto', v: q.h ?? b.h ?? 0.3, pos: true }), c('alfa', { etq: 'Coeficiente de dilatación', cant: 'alfa', v: q.alfa ?? 1.2e-5, pos: true })));
    else if (q.t === 'Pi') C.push(h('div.campos', null, c('p', { etq: 'Magnitud', cant: 'fuerza', v: q.p }), c('ang', { etq: 'Ángulo', u: '°', v: q.ang }), c('a', { etq: 'Posición', cant: 'long', v: q.a, neg: false })));
    else C.push(h('p', null, 'Esta carga viene de la calculadora. Puede quitarla y poner otra.'));
    if (F.dir) C.push(dirs(q.t === 'M' ? GIROS : DIRS, F.dir, (x) => { F.dir = x; for (const z of cu.querySelectorAll('.dirs button')) z.setAttribute('aria-pressed', z.textContent.includes((q.t === 'M' ? Object.fromEntries(GIROS) : Object.fromEntries(DIRS))[x])); }));
    meter(cu, C);
  }
  armar();
  const d = dialogo({ titulo: k >= 0 ? 'Cambiar carga' : `Carga en la barra ${e + 1}`, cuerpo: cu, pie: [boton('Cancelar', null, () => d.cerrar(), 'btn'), boton(k >= 0 ? 'Guardar' : 'Agregar', null, () => {
    const z = { ...q };
    for (const c of ['p', 'a', 'b', 'w1', 'w2', 'm', 'du', 'dg', 'h', 'alfa', 'ang']) if (F[c]) { const v = F[c].valor(); if (v === null) return aviso('Revise los valores marcados'); z[c] = v; }
    if (q.t === 'P' && F.dir) { z.dir = DIR[F.dir][0]; z.p *= signo(); } if (q.t === 'w' && F.dir) { z.dir = DIR[F.dir][0]; z.w1 *= signo(); z.w2 *= signo(); } if (q.t === 'M') z.m *= F.dir === 'anti' ? 1 : -1;
    if (k >= 0 ? hacer('cambiar_carga', e + 1, k + 1, z) : hacer('carga_barra', e + 1, z)) d.cerrar();
  }, 'btn fuerte')] });
}
function dlgSeccion(e) {
  const b = e ? E.m.barras[e - 1] : E.m.barras[0] || E.props;
  let mat = Math.max(0, INI.materiales.findIndex((m) => m.nom === b.mat)), sec = 0, modo = b.sec ? 'cat' : 'cat', d0 = {}, res = null, C = {};
  const cu = h('div.cont'), pv = h('div.previa');
  const f = (x) => num(x, 3);
  function calc() {
    const s = INI.secciones[sec], v = {};
    for (const q of s.dims) { v[q.id] = C[q.id].valor(); if (v[q.id] === null) { res = null; meter(pv, h('p.ayuda', null, 'Complete las medidas')); return; } d0[q.id] = v[q.id]; }
    try { res = api('seccion', s.id, v); } catch (x) { res = null; meter(pv, h('p.error', null, x.message)); return; }
    const p = res.ext, xs = p.filter((_, i) => !(i % 2)), ys = p.filter((_, i) => i % 2), w = Math.max(...xs) - Math.min(...xs), al = Math.max(...ys), k = Math.min(110 / w, 110 / al), P = (q) => { let o = ''; for (let i = 0; i < q.length; i += 2) o += `${i ? 'L' : 'M'}${(60 + q[i] * k).toFixed(1)} ${(115 - q[i + 1] * k).toFixed(1)}`; return o + 'Z'; };
    pv.innerHTML = `<svg viewBox="0 0 120 120" aria-hidden="true"><path d="${P(p)}${res.int ? P(res.int) : ''}" fill="var(--acento-2)" fill-rule="evenodd" stroke="var(--tinta)" stroke-width="2"/></svg><div><p>Área <b>${val('A', res.A)}</b></p><p>Inercia <b>${val('I', res.I)}</b></p><p>Módulo E <b>${val('E', INI.materiales[mat].E)}</b></p></div>`;
  }
  function armar() {
    const s = INI.secciones[sec]; C = {};
    const camb = segm([['cat', 'Por medidas'], ['man', 'Escribir E, A e I']], modo, (k) => { modo = k; armar(); });
    if (modo === 'man') { C = { E: campo({ etq: 'Módulo de elasticidad, E', cant: 'E', v: b.E, pos: true, ayuda: 'Qué tan rígido es el material', fn: () => {} }), A: campo({ etq: 'Área, A', cant: 'A', v: b.A, pos: true, fn: () => {} }), I: campo({ etq: 'Inercia, I', cant: 'I', v: b.I, pos: true, ayuda: 'Resistencia de la sección a doblarse', fn: () => {} }) }; meter(cu, camb, h('div.campos', null, Object.values(C))); return; }
    const E2 = { 'b base': 'Base, b', 'h canto': 'Altura, h', d: 'Diámetro, d', 'd ext.': 'Diámetro exterior, d', 't pared': 'Espesor, t', 'bf ala': 'Ancho del ala, bf', 'tf ala': 'Espesor del ala, tf', 'tw alma': 'Espesor del alma, tw' };
    const M2 = { 'Concreto 21': 'Concreto de 21 MPa', 'Concreto 28': 'Concreto de 28 MPa', 'Concreto 35': 'Concreto de 35 MPa' };
    for (const q of s.dims) C[q.id] = campo({ etq: E2[q.etq] || q.etq, cant: 'canto', v: d0[q.id] ?? q.v, pos: true, fn: calc });
    for (const c of Object.values(C)) c.querySelector('input').addEventListener('input', calc);
    const F = { rect: 'M8 2h16v28H8z', circ: 'M16 2a14 14 0 1 0 .01 0z', tubo: 'M16 2a14 14 0 1 0 .01 0zM16 7a9 9 0 1 1-.01 0z', tubor: 'M6 2h20v28H6zM10 6v20h12V6z', i: 'M5 2h22v5h-8v18h8v5H5v-5h8V7H5z', t: 'M4 2h24v7h-8v21h-8V9H4z' };
    meter(cu, camb, h('div.campo', null, h('span.etq', null, 'Material'), h('div.nums.txt', null, INI.materiales.map((m, i) => h('button', { type: 'button', 'aria-pressed': String(i === mat), onclick: () => { mat = i; armar(); } }, M2[m.nom] || m.nom)))),
      h('div.campo', null, h('span.etq', null, 'Forma'), h('div.gal-ap', null, INI.secciones.map((q, i) => h('button' + (i === sec ? '.sel' : ''), { type: 'button', 'aria-pressed': String(i === sec), onclick: () => { sec = i; armar(); } }, h('span', { html: `<svg viewBox="0 0 32 32" aria-hidden="true"><path d="${F[q.id]}" fill="var(--acento-2)" fill-rule="evenodd" stroke="#17212b" stroke-width="1.5"/></svg>` }), h('strong', null, q.nom))))), h('div.campos', null, Object.values(C)), pv);
    calc();
  }
  function listo(todas) {
    let p;
    if (modo === 'man') { p = { E: C.E.valor(), A: C.A.valor(), I: C.I.valor() }; if (Object.values(p).some((x) => x === null)) return aviso('Revise los valores'); }
    else { calc(); if (!res) return; const s = INI.secciones[sec]; p = { E: INI.materiales[mat].E, A: res.A, I: res.I, h: res.h, mat: INI.materiales[mat].nom, sec: `${s.nom} ${s.dims.map((q) => num(d0[q.id] * U.canto.f, 4)).join('×')} ${U.canto.u}` }; }
    if (hacer('seccion', todas ? 0 : e, p)) { d.cerrar(); aviso(todas ? 'Sección aplicada a todas las barras' : `Sección aplicada a la barra ${e}`); }
  }
  armar();
  const d = dialogo({ titulo: e ? `Material y sección, barra ${e}` : 'Material y sección de todas las barras', cuerpo: cu, pie: [e ? boton('Usar en todas', null, () => listo(true), 'btn') : boton('Cancelar', null, () => d.cerrar(), 'btn'), boton(e ? 'Usar en esta barra' : 'Usar en todas', null, () => listo(!e), 'btn fuerte')] });
}

// escala que se ve: valor de 1 m (o pie, según la unidad) del dibujo, o aumento de la deformada
function escalaVista() { const e = T && escalaDe(E.m, T, R, diag, dia); return e ? (diag === 'def' ? e / T.k : T.k / e * uniEsc()) : undefined; }
const uniEsc = () => (diag === 'def' ? 1 : U[diag === 'M' ? 'momento' : 'fuerza'].f / U.long.f);
function ctrlDiagrama() {
  const fija = !!dia.esc[diag], z = controles({ que: diag, forma: dia.forma, val: dia.val, sombra: dia.sombra, fija, v: fija ? dia.esc[diag] * uniEsc() : escalaVista(), u: diag === 'def' ? '' : U[diag === 'M' ? 'momento' : 'fuerza'].u, ul: U.long.u, tam: dia.tam }, (q) => {
    if (parar) { parar(); parar = null; } amp = 1;
    if (q.fija === false) delete dia.esc[diag];
    else if (q.fija) { const v = escalaVista(); if (v) dia.esc[diag] = +v.toPrecision(2) / uniEsc(); }
    else if (q.v) dia.esc[diag] = q.v / uniEsc();
    else Object.assign(dia, q);
    guardar(); pintar(); panel();
  }, (f) => { dia.tam = f; amp = 1; guardar(); pintar(); z.pon(escalaVista()); });
  return z;
}
// una barra con todos sus diagramas y un cursor común, como la ventana de barra de SAP2000
function verBarra(e, x0) {
  const AN = 640, AL = 104, MX = 14, FI = [['N', 'Axial', 'fuerza'], ['V', 'Cortante', 'fuerza'], ['M', 'Momento', 'momento'], ['def', 'Desplazamiento transversal', 'desp']];
  const zona = h('div.vbarra'), d = dialogo({ titulo: 'Barra', clase: 'medio', cuerpo: zona, pie: [boton('Barra anterior', 'atras', () => ver(e - 1), 'btn'), boton('Barra siguiente', 'sigue', () => ver(e + 1), 'btn')] });
  function ver(k, x = null) {
    const n = E.m.barras.length; e = (k + n) % n;
    const b = E.m.barras[e], r = R.barras[e], px = (t) => MX + (AN - 2 * MX) * t / b.L, dl = [];
    for (let i = 0; i < r.d.length; i += 3) dl.push(r.d[i], r.c * r.d[i + 2] - r.s * r.d[i + 1]);
    const mayor = { def: [0, 0] }; for (let i = 0; i < dl.length; i += 2) if (Math.abs(dl[i + 1]) > Math.abs(mayor.def[1])) mayor.def = [dl[i], dl[i + 1]];
    for (const q of ['N', 'V', 'M']) mayor[q] = r[q].ex.reduce((a, z) => (Math.abs(z.v) > Math.abs(a[1]) ? [z.x, z.v] : a), [0, 0]);
    const cur = [], lee = {};
    const filas = FI.map(([q, nom, cant]) => {
      const p = q === 'def' ? dl : r[q].p, m = Math.abs(mayor[q][1]), cero = m <= (q === 'def' ? 1e-12 : 1e-9 * Math.max(1, maxAbs(R, q))), abajo = q === 'M' ? -1 : 1, y = (v) => AL / 2 - (cero ? 0 : v / m * (AL / 2 - 8) * abajo);
      let s = '';
      if (!cero && q === 'def') { s = `<path d="M${dl.reduce((a, v, i) => a + (i % 2 ? ` ${y(v).toFixed(1)}` : `${i ? 'L' : ''}${px(v).toFixed(1)}`), '')}" fill="none" stroke="${COL.def}" stroke-width="3"/>`; }
      else if (!cero) for (const t of porSigno(p)) if (t.s) { const c = t.s > 0 ? COL.pos : COL.neg; s += `<path d="M${px(t.p[0][0])} ${y(0)}${t.p.map((z) => `L${px(z[0]).toFixed(1)} ${y(z[1]).toFixed(1)}`).join('')}L${px(t.p[t.p.length - 1][0])} ${y(0)}" fill="${c}" fill-opacity=".2" stroke="${c}" stroke-width="2"/>`; }
      const g = h('div.vb-g', { html: `<svg viewBox="0 0 ${AN} ${AL}" aria-hidden="true"><path d="M${MX} ${AL / 2}H${AN - MX}" stroke="${COL.tinta}" stroke-width="3"/>${s}<path class="cur" d="M0 0V${AL}" stroke="${COL.tinta}" stroke-width="1.5" stroke-dasharray="4 3"/></svg>` });
      cur.push(g.querySelector('.cur')); lee[q] = h('b');
      const va = (ev) => { const c = g.getBoundingClientRect(); pon(((ev.clientX - c.left) / c.width * AN - MX) / (AN - 2 * MX) * b.L); };
      g.addEventListener('pointerdown', (ev) => { g.setPointerCapture(ev.pointerId); va(ev); }); g.addEventListener('pointermove', (ev) => { if (ev.buttons || ev.pointerType === 'mouse') va(ev); });
      return h('div.vb-f', null, h('div.vb-t', null, h('span', null, nom), h('span', null, lee[q], ' ' + U[cant].u)), g);
    });
    const des = h('input', { type: 'range', min: '0', max: String(b.L), step: 'any', 'aria-label': 'Punto de la barra', oninput: () => pon(+des.value) });
    const inp = h('input', { type: 'text', inputmode: 'decimal', autocomplete: 'off', 'aria-label': `Distancia desde el nodo ${b.ni}`, onkeydown: (ev) => { if (ev.key === 'Enter') inp.blur(); }, onchange: () => { const v = leerNum(inp.value); pon(v === null ? x : v / U.long.f); } });
    function pon(v) {
      x = Math.max(0, Math.min(b.L, v)); const z = api('en', e + 1, x), w = { N: z.N, V: z.V, M: z.M, def: z.v };
      for (const c of cur) c.setAttribute('transform', `translate(${px(x)})`);
      for (const [q, , c] of FI) lee[q].textContent = num(Math.abs(w[q]) < (q === 'def' ? 1e-12 : 1e-9 * Math.max(1, maxAbs(R, q))) ? 0 : w[q] * U[c].f);
      des.value = x; inp.value = String(+(x * U.long.f).toPrecision(4));
    }
    d.caja.querySelector('h2').textContent = `Barra ${e + 1}, del nodo ${b.ni} al ${b.nj}`;
    const foco = mayor[diag] ? diag : 'M';
    meter(zona, h('div.vb-x', null, h('span', null, 'Punto x ='), h('div.entrada', null, inp, h('span.uni', null, U.long.u)), h('div.nums.txt', null, [[`Nodo ${b.ni}`, 0], [`Mayor ${{ N: 'axial', V: 'cortante', M: 'momento', def: 'desplazamiento' }[foco]}`, mayor[foco][0]], [`Nodo ${b.nj}`, b.L]].map(([t, v]) => h('button', { type: 'button', onclick: () => pon(v) }, t)))), des, filas);
    pon(x ?? mayor[foco][0]);
  }
  ver(e, x0);
}
function panelRes() {
  const L = [];
  if (R.estado !== 'ok') { L.push(h('h2', null, R.estado === 'vacio' ? 'Nada que calcular todavía' : 'No se puede calcular'), h('p', null, R.estado === 'vacio' ? 'Dibuje la estructura o empiece con una lista.' : R.mecanismo ? 'La estructura se puede mover libremente. Agregue apoyos o barras, o quite rótulas.' : R.msg), R.nodo && h('p.guia', null, `Revise cerca del nodo ${R.nodo}.`), boton('Volver al dibujo', 'barra', () => ir('dibujo'), 'btn fuerte')); return meter(lado, h('div.cont', null, L)); }
  const tab = (cab, filas) => bloques([{ t: 'tab', cab, filas }]);
  const nz = (v, f, m) => num(Math.abs(v) < 1e-9 * (m || 1) ? 0 : v * f);
  if (diag === 'reac') { L.push(h('h2', null, 'Reacciones'), tab(['Nodo', `X (${U.fuerza.u})`, `Y (${U.fuerza.u})`, `M (${U.momento.u})`], R.reac.map((r) => [r.nodo, nz(r.rx, U.fuerza.f), nz(r.ry, U.fuerza.f), nz(r.mz, U.momento.f)])), h('p.ayuda', null, 'Positivas a la derecha, hacia arriba y en sentido antihorario.')); }
  else if (diag === 'def') { L.push(h('h2', null, 'Desplazamientos'), h('p', null, 'Máximo: ', h('b', null, val('desp', maxDef(R)))), boton('Animar', 'girar', vibrar, 'btn suave'), ctrlDiagrama(), tab(['Nodo', `X (${U.desp.u})`, `Y (${U.desp.u})`, `Giro (${U.giro.u})`], R.d.map((d, i) => [i + 1, nz(d.ux, U.desp.f, 1e-3), nz(d.uy, U.desp.f, 1e-3), d.rz === undefined || d.rz === null ? '—' : nz(d.rz, U.giro.f, 1e-3)])), h('p.ayuda', null, 'El dibujo exagera la deformación para que se note.')); }
  else {
    const c = diag === 'M' ? 'momento' : 'fuerza', n = { N: 'Fuerza axial', V: 'Fuerza cortante', M: 'Momento flector' }[diag], mx = maxAbs(R, diag);
    let q = null; R.barras.forEach((b, e) => b[diag].ex.forEach((x) => { if (!q || Math.abs(x.v) > Math.abs(q.v)) q = { ...x, e }; }));
    L.push(h('h2', null, n), mx > 1e-9 && h('p', null, 'Mayor valor: ', h('b', { style: `color:${q.v > 0 ? COL.pos : COL.neg}` }, val(c, q.v)), ` en la barra ${q.e + 1}, a ${val('long', q.x, 3)} del nodo ${E.m.barras[q.e].ni}`), mx > 1e-9 && ctrlDiagrama(),
      tab(['Barra', `Mínimo (${U[c].u})`, `Máximo (${U[c].u})`], R.barras.map((b, e) => { const v = b[diag].ex.map((x) => x.v); return [e + 1, nz(Math.min(...v), U[c].f, mx), nz(Math.max(...v), U[c].f, mx)]; })),
      h('p.ayuda', null, { N: 'Es la fuerza a lo largo de la barra. Positiva: tensión, la estira. Negativa: compresión, la acorta.', V: 'Es la fuerza perpendicular a la barra. Se dibuja hacia arriba si es positiva.', M: 'Es lo que dobla la barra. Se dibuja del lado en tensión.' }[diag]));
  }
  L.push(h('p.guia', null, icono('info', 20), h('span', null, 'Toque una barra para ver todos sus diagramas, o recórrala para leer valores.')), boton('Ver cómo se calcula', 'pasos', () => ir('pasos'), 'btn fuerte'));
  meter(lado, h('div.cont', null, L));
}

// ---------------------------------------------------------------- paso a paso
const GRUPOS = [['Análisis de la estructura', ['rigidez', 'estab', 'seccion', 'letras']], ['Estructuras hiperestáticas', ['fuerzas', 'pendiente', 'cross', 'kani', 'takabeya', 'tresmom', 'castigliano']], ['Deflexiones', ['dobleint', 'macaulay', 'areamom', 'conjugada', 'virtual', 'castdef', 'energia']], ['Cerchas', ['nudoscer', 'ritter', 'henneberg']], ['Métodos aproximados', ['aprvert', 'portal', 'voladizo']], ['Otros temas', ['influencia', 'holgura', 'cortante']]];
const DESC = { rigidez: 'Matrices de cada barra, ensamblaje y solución', estab: 'Grado de indeterminación y equilibrio', seccion: 'Cortante, momento y axial en un punto', letras: 'Fórmulas con P, w, L y EI', fuerzas: 'Redundantes y compatibilidad', pendiente: 'Giros y desplazamientos como incógnitas', cross: 'Distribución de momentos', kani: 'Iteración con contribuciones de giro', takabeya: 'Iteración con giros', tresmom: 'Para vigas continuas', castigliano: 'Redundantes por trabajo mínimo', dobleint: 'Ecuación de la elástica', macaulay: 'Elástica con funciones de singularidad', areamom: 'Teoremas de Mohr', conjugada: 'Flechas como momentos de otra viga', virtual: 'Carga unitaria', castdef: 'Derivada de la energía', energia: 'Trabajo de las cargas', nudoscer: 'Equilibrio de cada nodo', ritter: 'Un corte por tres barras', henneberg: 'Sustitución de barras', aprvert: 'Pórticos con carga vertical', portal: 'Pórticos con carga lateral', voladizo: 'Pórticos altos con carga lateral', influencia: 'Efecto de una carga que se mueve', holgura: 'Apoyo que toca al deformarse', cortante: 'Equilibrio de cortante en cada piso' };
let MET = [];
function pasos() {
  if (R.estado === 'vacio') return meter(doc, h('div.vacio', null, h('p', null, 'Dibuje primero una estructura para ver el procedimiento.'), boton('Ir al dibujo', 'barra', () => ir('dibujo'), 'btn fuerte')));
  MET = api('metodos');
  const ok = MET.filter((m) => m.ok);
  if (!ok.length) return meter(doc, h('div.vacio', null, h('p', null, R.msg || 'Ningún método aplica a esta estructura.'), boton('Volver al dibujo', 'barra', () => ir('dibujo'), 'btn fuerte')));
  if (!ok.some((m) => m.id === metodo)) metodo = (ok.find((m) => m.id === 'rigidez') || ok[0]).id;
  const por = Object.fromEntries(MET.map((m) => [m.id, m])), no = MET.filter((m) => !m.ok);
  const it = (m) => h('button.met', { type: 'button', 'aria-pressed': String(m.id === metodo), onclick: () => { metodo = m.id; pasos(); if (ancho.matches) doc.querySelector('.met[aria-pressed="true"]')?.focus({ preventScroll: true }); } }, h('strong', null, m.nom), h('span', null, DESC[m.id] || ''));
  const lista = () => [GRUPOS.map(([n, L]) => { const q = L.map((x) => por[x]).filter((m) => m && m.ok); return q.length ? h('section', null, h('h3', null, n), q.map(it)) : null; }), no.length > 0 && h('details.mas', null, h('summary', null, `No aplican a esta estructura (${no.length})`, icono('abajo')), no.map((m) => h('div.nomet', null, h('strong', null, m.nom), h('span', null, m.por))))];
  const y = doc.querySelector('.indice')?.scrollTop || 0;
  const cont = h('div.memoria');
  meter(doc, h('div.indice', null, h('h2', null, 'Métodos'), lista()), h('div.lectura-m', null, h('button.elige-met', { type: 'button', onclick: () => { const d = dialogo({ titulo: 'Elija un método', cuerpo: h('div.indice.en-dlg', { onclick: (e) => { if (e.target.closest('.met')) d.cerrar(); } }, lista()) }); } }, h('span', null, 'Método: ', h('b', null, por[metodo].nom)), icono('abajo')), cont));
  doc.querySelector('.indice').scrollTop = y;
  memoriaDe(cont, por[metodo]);
}
function memoriaDe(cont, m) {
  let D; try { D = api('documento', m.i); } catch (e) { console.error(e); return meter(cont, h('p.vacio', null, 'No se pudo generar este procedimiento.')); }
  const abre = (d, k) => { if (d.open && !d.dataset.listo) { d.dataset.listo = 1; try { d.append(bloques(api('capitulo', k + 1).filter((b) => b.s !== ''))); } catch (e) { console.error(m.id, k, e); d.append(h('p.vacio', null, 'No se pudo generar esta parte.')); } } };
  const caps = D.caps.map((t, k) => { const d = h('details.cap', { ontoggle: () => abre(d, k) }, h('summary', null, h('span.n', null, k + 1), h('span', null, t), icono('abajo'))); return d; });
  // la leyenda se arma al abrirla: hay que generar todos los pasos para saber qué símbolos usan
  const ley = h('details.que-es', { ontoggle: () => { if (!ley.open || ley.dataset.listo) return; ley.dataset.listo = 1; const B = D.caps.flatMap((_, k) => { try { return api('capitulo', k + 1); } catch (e) { console.warn(m.id, k, e); return []; } }); ley.append(...leyenda('', simbolos(B, (s) => significa('estructural', m.id, s)))?.querySelectorAll('dl') || []); } }, h('summary', null, 'Qué significa cada símbolo'));
  meter(cont, h('h2', null, m.nom), DESC[m.id] && h('p.ayuda', null, DESC[m.id]), ley, D.ops.length > 0 && h('div.ops', null, D.ops.map((o) => opcion(m, o))), h('div.fila', null, boton('Abrir todos los pasos', 'abajo', (e) => { const ab = caps.some((c) => !c.open); caps.forEach((c) => { c.open = ab; }); e.currentTarget.querySelector('span:last-child').textContent = ab ? 'Cerrar todos' : 'Abrir todos los pasos'; }, 'btn')), caps);
  caps[0].open = true;
}
function opcion(m, o) {
  const fijar = (v) => { api('opcion', o.id, v); pasos(); };
  if (o.tipo === 'num') { const c = campo({ etq: esc(o.titulo), u: o.unidad || '', v: o.valor, neg: !(o.min >= 0), fn: (v) => { if ((o.min !== undefined && v < o.min - 1e-6) || (o.max !== undefined && v > o.max + 1e-6)) return aviso(`Debe estar entre ${num(o.min)} y ${num(o.max)}`); fijar(v); } }); return c; }
  if (o.n === 1) return h('label.campo', null, h('span.etq', null, o.titulo), h('span.sel', null, h('select', { onchange: (e) => fijar([e.target.selectedIndex + 1]) }, o.items.map((t, i) => h('option', { selected: i + 1 === o.sel[0] }, t))), icono('abajo')));
  return h('div.campo', null, h('span.etq', null, `${o.titulo} (elija ${o.n})`), boton(o.sel.map((i) => o.items[i - 1]).join('; ') || 'Elegir', 'datos', () => {
    const S = new Set(o.sel), cu = h('div.checks', null, o.items.map((t, i) => h('label.check', null, h('input', { type: 'checkbox', checked: S.has(i + 1), onchange: (e) => { if (e.target.checked) S.add(i + 1); else S.delete(i + 1); } }), h('span', null, t))));
    const d = dialogo({ titulo: `${o.titulo}: elija ${o.n}`, cuerpo: cu, pie: [boton('Automático', null, () => { d.cerrar(); fijar(undefined); }, 'btn'), boton('Usar estas', null, () => { if (S.size !== o.n) return aviso(`Marque exactamente ${o.n}`); d.cerrar(); fijar([...S].sort((a, b) => a - b)); }, 'btn fuerte')] });
  }, 'btn'));
}

// ---------------------------------------------------------------- empezar, unidades, imprimir
const PL = { viga: ['Viga', 'De uno o varios tramos'], portico: ['Pórtico', 'Varios vanos y pisos'], cercha: ['Cercha', 'Pratt, Howe o Warren'], arco: ['Arco', 'Parabólico o circular'] };
const CP = { Luces: ['Luces de los tramos', 'Separe con espacios: 5 6 5'], Vanos: ['Ancho de los vanos', 'Separe con espacios: 6 6'], Pisos: ['Altura de los pisos', 'De abajo hacia arriba'], 'Volado izq.': ['Volado izquierdo', '0 si no tiene'], 'Volado der.': ['Volado derecho', '0 si no tiene'], w: ['Carga repartida', '0 si no tiene'], 'w vigas': ['Carga repartida en las vigas', '0 si no tiene'], 'w horiz.': ['Carga repartida', 'Por metro horizontal'], Base: ['Apoyos de la base'], 'Cordón sup.': ['Cordón superior'], Luz: ['Luz total'], Altura: ['Altura'], 'H extremos': ['Altura en los extremos'], Cargado: ['Cordón cargado'], Interiores: ['Apoyos interiores'], Flecha: ['Altura del arco'], Tramos: ['Número de barras'], Paneles: ['Número de paneles'] };
const limpia = (t) => t.replace(/\s*\(m\)$/, '');
function valoresPl(p) { const v = {}; for (const c of p.campos) v[c.id] = c.valor ?? (c.cant === 'dist' ? 10 : 0); return v; }
const listaU = (s) => String(s).replace(/[\d.]+/g, (x) => String(+(x * U.long.f).toPrecision(4)));
function previaDe(p, v) { try { return miniatura(api('previa', p.id, v), 260, 130, U, 34); } catch (e) { return `<p class="error">${esc(e.message)}</p>`; } }
function comenzar() {
  const ej = { 'Viga apoyada': 'Viga simple', Voladizo: 'Voladizo', 'Viga continua': 'Viga continua', Cercha: 'Cercha sencilla', Portal: 'Portal con empuje' };
  const d = dialogo({ titulo: '¿Qué quiere analizar?', clase: 'medio', cuerpo: [
    h('div.empezar', null, INI.plantillas.map((p) => { const v = valoresPl(p); for (const c of p.campos) if (c.tipo === 'lista') v[c.id] = listaU(c.valor); return h('button', { type: 'button', onclick: () => { d.cerrar(); plantilla(p, v); } }, h('span', { html: previaDe(p, v) }), h('strong', null, PL[p.id][0]), h('small', null, PL[p.id][1])); })),
    h('h3', null, 'Ejemplos resueltos'), h('div.nums.txt', null, INI.ejemplos.map((n) => h('button', { type: 'button', onclick: () => { d.cerrar(); api('ejemplo', n); sel = null; tool = 'sel'; ir('dibujo'); cambio(true); } }, ej[n] || n))),
    h('h3', null, 'O empiece de cero'), boton('Dibujar en una hoja en blanco', 'barra', () => { d.cerrar(); if (E.m.nodos.length) api('vaciar'); sel = null; ir('dibujo'); cambio(true); usar('barra'); }, 'btn')] });
}
function plantilla(p, v) {
  const pv = h('div.previa-pl'), F = h('div.campos');
  const ver = () => { pv.innerHTML = previaDe(p, v); };
  for (const c of p.campos) {
    const [n, ay] = CP[limpia(c.etq)] || [limpia(c.etq)];
    if (c.tipo === 'opcion') F.append(h('label.campo.caja', null, h('span.etq', null, n), h('span.sel', null, h('select', { onchange: (e) => { v[c.id] = e.target.selectedIndex + 1; ver(); } }, c.opciones.map((o, i) => h('option', { selected: i + 1 === v[c.id] }, o))), icono('abajo'))));
    else if (c.tipo === 'lista') F.append(h('div.campo', null, h('span.etq', null, n), h('div.entrada', null, h('input', { type: 'text', autocomplete: 'off', value: v[c.id].replace(/,/g, ''), 'aria-label': n, oninput: (e) => { v[c.id] = e.target.value.replace(/(\d),(\d)/g, '$1.$2'); ver(); } }), h('span.uni', null, U.long.u)), h('p.ayuda', null, ay)));
    else { const q = campo({ etq: n, cant: c.cant, v: v[c.id], neg: false, ayuda: ay, fn: () => {} }); q.querySelector('input').addEventListener('input', () => { const x = q.valor(); if (x !== null) { v[c.id] = x; ver(); } }); F.append(q); }
  }
  ver();
  const d = dialogo({ titulo: PL[p.id][0], clase: 'medio', cuerpo: h('div.pl', null, pv, F), pie: [boton('Atrás', null, () => { d.cerrar(); comenzar(); }, 'btn'), boton('Crear ' + PL[p.id][0].toLowerCase(), null, () => { try { api('plantilla', p.id, v); } catch (e) { return aviso(e.message); } d.cerrar(); sel = null; tool = 'sel'; ir('dibujo'); cambio(true); }, 'btn fuerte')] });
}
function verUnidades() {
  const NF = { kN: 'kN', N: 'N', tf: 'tonelada fuerza (tf)', kgf: 'kgf', lbf: 'libra (lbf)', kip: 'kip' }, NL = { m: 'metro (m)', cm: 'centímetro (cm)', mm: 'milímetro (mm)', in: 'pulgada (in)', ft: 'pie (ft)' };
  let a = fu, b = lu; const cu = h('div.cont');
  const ar = () => meter(cu, h('div.campo', null, h('span.etq', null, 'Fuerza'), h('div.nums.txt', null, INI.fuerzas.map((x) => h('button', { type: 'button', 'aria-pressed': String(x === a), onclick: () => { a = x; ar(); } }, NF[x])))), h('div.campo', null, h('span.etq', null, 'Longitud'), h('div.nums.txt', null, ['m', 'cm', 'mm', 'ft', 'in'].map((x) => h('button', { type: 'button', 'aria-pressed': String(x === b), onclick: () => { b = x; ar(); } }, NL[x])))), h('p.ayuda', null, 'La estructura no cambia: solo se muestran los valores en estas unidades.'));
  ar();
  const d = dialogo({ titulo: 'Unidades', cuerpo: cu, pie: boton('Usar estas unidades', null, () => { fu = a; lu = b; const f0 = U.fuerza.f, d0 = U.dist.f, m0 = U.momento.f; api('unidades', `${a}-${b}`); d.cerrar(); cambio(); CG.P.v = +(CG.P.v / f0 * U.fuerza.f).toPrecision(3); CG.w.v = +(CG.w.v / d0 * U.dist.f).toPrecision(3); CG.M.v = +(CG.M.v / m0 * U.momento.f).toPrecision(3); panel(); }, 'btn fuerte') });
}
function sacar() {
  exportar({ app: 'Estructural', titulo: R.estado === 'ok' ? estaticidad(R) : '', archivo: 'estructura', unidades: `${fu}, ${lu}`, puntos: true, tablas: (n) => { const r = api('exportar', n); return Object.assign(r.hojas, { falta: r.falta && `Solo se exportan los datos. ${r.falta}` }); } });
}
function imprimir() {
  if (R.estado !== 'ok') return aviso('Complete la estructura para imprimir la memoria de cálculo');
  const fig = (v, n) => { const w = 640, al = 360; return h('figure', null, h('figcaption', null, n), h('div', { html: `<svg viewBox="0 0 ${w} ${al}" class="plano">${escena(E.m, encajar(E.m, w, al, 90), { uni: U, R, vista: v, dia, W: w, H: al, detalle: true })}</svg>` })); };
  MET = api('metodos'); const m = MET.find((x) => x.id === metodo && x.ok) || MET.find((x) => x.id === 'rigidez');
  const D = api('documento', m.i), caps = D.caps.map((t, k) => h('section', null, h('h3', null, `${k + 1}. ${t}`), bloques(api('capitulo', k + 1).filter((b) => b.s !== ''))));
  document.querySelector('.hoja-imp')?.remove();
  document.body.append(h('div.hoja-imp', null, h('h1', null, 'Análisis estructural'), h('p', null, `${new Date().toLocaleDateString('es-CR', { dateStyle: 'long' })}. ${estaticidad(R)}. Unidades: ${fu}, ${lu}.`), h('div.figs', null, fig(null, 'Estructura y cargas'), fig('reac', 'Reacciones'), maxAbs(R, 'N') > 1e-9 && fig('N', `Axial (${U.fuerza.u})`), maxAbs(R, 'V') > 1e-9 && fig('V', `Cortante (${U.fuerza.u})`), maxAbs(R, 'M') > 1e-9 && fig('M', `Momento (${U.momento.u})`), fig('def', 'Deformada')), h('h2', null, `Paso a paso: ${m.nom}`), caps, h('p.firma', null, 'App elaborada por Adrián Castro Ramírez. Herramienta de estudio.')));
  setTimeout(() => print(), 80);
}
addEventListener('afterprint', () => document.querySelector('.hoja-imp')?.remove());

leer(); ir('dibujo'); estado();
window.APP = api; window.REFRESCAR = cambio;                             // para las pruebas
if (!E.m.nodos.length) comenzar();
