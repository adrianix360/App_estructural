// diagramas.js - Controles para mostrar diagramas como en SAP2000: relleno, valores, forma original y escala automática o fija.
import { h, icono, leerNum, num } from './ui.js';

const segm = (nombre, ops, act, fn) => h('div.campo', null, h('span.etq', null, nombre), h('div.segm', { role: 'group', 'aria-label': nombre }, ops.map(([k, t]) => h('button', { type: 'button', 'aria-pressed': String(k === act), onclick: () => k !== act && fn(k) }, t))));

// d = { que, forma, val, sombra, fija, v, u, ul, tam }: v es lo que vale 1 m del dibujo (u, por ul), o cuántas veces se aumenta la deformada
// cambia({ forma | val | sombra | fija | v }) aplica el cambio; tamano(f) mueve la escala automática. El elemento trae .pon(v) para refrescar el valor
export function controles(d, cambia, tamano) {
  const def = d.que === 'def', cab = def ? 'Aumento de la deformada' : `1 ${d.ul} del dibujo equivale a`;
  const c = h('section.diagr', { 'aria-label': 'Cómo se ve el diagrama' });
  if (!def) c.append(segm('Diagrama', [['relleno', 'Relleno'], ['rayado', 'Rayado'], ['linea', 'Solo línea']], d.forma, (forma) => cambia({ forma })));
  c.append(segm('Escala', [[false, 'Automática'], [true, 'Fija']], d.fija, (fija) => cambia({ fija })));
  const txt = (v) => (v === undefined || v === null ? 'Este resultado es cero en toda la estructura.' : def ? `${cab}: ${num(v, 3)} veces` : `${cab} ${num(v, 3)} ${d.u}`);
  if (d.fija) {
    const er = h('p.error', { hidden: true, role: 'alert' });
    const pone = (x) => { const mal = !(x > 0); er.hidden = !mal; er.textContent = mal ? 'Escriba un número mayor que 0' : ''; inp.setAttribute('aria-invalid', mal); if (!mal) cambia({ v: x }); };
    const inp = h('input', { type: 'text', inputmode: 'decimal', autocomplete: 'off', enterkeyhint: 'done', 'aria-label': cab, value: String(+(d.v ?? 1).toPrecision(5)), onfocus: () => setTimeout(() => document.activeElement === inp && inp.select(), 0), onkeydown: (e) => { if (e.key === 'Enter') inp.blur(); }, onchange: () => pone(leerNum(inp.value)) });
    const por = (f) => () => { const x = leerNum(inp.value); if (x > 0) pone(+(x * f).toPrecision(3)); }, k = def ? 1.25 : 0.8;
    c.append(h('div.campo', null, h('span.etq', null, cab), h('div.fija', null, h('div.entrada', null, inp, h('span.uni', null, def ? 'veces' : d.u)), h('button', { type: 'button', 'aria-label': 'Dibujo más pequeño', title: 'Más pequeño', onclick: por(1 / k) }, icono('menos')), h('button', { type: 'button', 'aria-label': 'Dibujo más grande', title: 'Más grande', onclick: por(k) }, icono('mas'))), er, h('p.ayuda', null, 'Se mantiene al cambiar de caso o de cargas, para poder comparar.')));
  } else {
    const nota = h('p.ayuda', null, txt(d.v));
    c.append(h('label.campo', null, h('span.etq', null, 'Tamaño del dibujo'), h('input', { type: 'range', min: '-2', max: '2', step: '0.1', value: String(Math.log2(d.tam || 1)), oninput: (e) => tamano(2 ** +e.target.value) })), nota);
    c.pon = (v) => { nota.textContent = txt(v); };
  }
  const [k, t] = def ? ['sombra', 'Mostrar la forma original'] : ['val', 'Mostrar los valores'];
  c.append(h('label.check', null, h('input', { type: 'checkbox', checked: d[k], onchange: (e) => cambia({ [k]: e.target.checked }) }), t));
  if (!def) c.append(h('p.signos', null, h('i.pos'), 'Positivo', h('i.neg'), 'Negativo'));
  return c;
}
