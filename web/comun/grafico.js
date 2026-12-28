// grafico.js - Gráficos x-y interactivos (se leen tocando o pasando el cursor), dibujos trazados por el motor y diagrama de fases, todo en SVG.
import { h, esc, num, icono, dialogo, animar, mate } from './ui.js';
import { medir } from './motor.js';

const NS = 'http://www.w3.org/2000/svg';
const s = (t, a) => { const e = document.createElementNS(NS, t); for (const k in a) if (a[k] !== undefined && a[k] !== null && a[k] !== false) e.setAttribute(k, a[k]); return e; };
const r1 = (v) => Math.round(v * 10) / 10;
let cuenta = 0;

function paso(r, n) { const b = 10 ** Math.floor(Math.log10(r / n)), f = r / n / b; return (f < 1.5 ? 1 : f < 3.5 ? 2 : f < 7.5 ? 5 : 10) * b; }

// ---------------------------------------------------------------- gráfico x-y
export function graficoXY(o, { alto, mini } = {}) {
  const caja = h('div.graf' + (mini ? '.mini' : ''));
  const svg = s('svg', { role: 'img', 'aria-label': `Gráfico de ${o.ey || 'y'} contra ${o.ex || 'x'}` });
  const nombres = o.s.filter((q) => q.nom);
  if (!mini && (nombres.length > 1 || o.banda)) {
    caja.append(h('div.leyenda', null, nombres.map((q) => h('span', null, h('i' + (q.linea === false ? '.pt' : q.raya ? '.raya' : ''), { style: `--c:${q.c}` }), q.nom)), o.banda && h('span', null, h('i.pt', { style: '--c:#8fcf9f' }), o.banda.nom)));
  }
  caja.append(svg);
  const lee = !mini && h('div.lectura', { 'aria-live': 'off' }, 'Toque la curva o pase el cursor para leer valores');
  if (lee) caja.append(lee);
  const fx = (v) => (o.logx ? Math.log10(Math.max(v, 1e-12)) : v), fy = (v) => (o.logy ? Math.log10(Math.max(v, 1e-12)) : v);
  let x0 = Infinity, x1 = -Infinity, y0 = Infinity, y1 = -Infinity;
  for (const q of o.s) if (!q.fuera) q.x.forEach((v, i) => { if (v === null || q.y[i] === null) return; const a = fx(v), b = fy(q.y[i]); x0 = Math.min(x0, a); x1 = Math.max(x1, a); y0 = Math.min(y0, b); y1 = Math.max(y1, b); });
  if (o.x0 !== undefined) x0 = fx(o.x0); if (o.x1 !== undefined) x1 = fx(o.x1);
  if (o.y0 !== undefined) y0 = fy(o.y0); if (o.y1 !== undefined) y1 = fy(o.y1);
  if (!(x1 - x0 > 1e-12)) { x0 = (Number.isFinite(x0) ? x0 : 0) - 0.5; x1 = x0 + 1; }
  if (!(y1 - y0 > 1e-12)) { y0 = (Number.isFinite(y0) ? y0 : 0) - 0.5; y1 = y0 + 1; }
  const ty = 0.05 * (y1 - y0);
  if (o.y0 === undefined && y0 !== 0) y0 -= ty; if (o.y1 === undefined && y1 !== 0) y1 += ty;
  let X, Y, W = 0, H = 0, L, R, T, B, cruz;

  function trazar(w) {
    W = w; H = alto || Math.round(Math.max(230, Math.min(400, w * 0.6)));
    if (mini) H = Math.round(w * 0.62);
    svg.replaceChildren(); svg.setAttribute('viewBox', `0 0 ${W} ${H}`); svg.setAttribute('height', H);
    const F = 13;
    const py = paso(y1 - y0, Math.max(3, Math.min(7, H / 55))), ny = [];
    if (o.logy) { const m = y1 - y0 < 1.3 ? [1, 1.5, 2, 3, 4, 5, 7] : y1 - y0 < 2.6 ? [1, 2, 5] : [1]; for (let d = Math.floor(y0); d <= y1; d++) for (const k of m) { const v = k * 10 ** d; if (Math.log10(v) >= y0 - 1e-9 && Math.log10(v) <= y1 + 1e-9) ny.push(v); } if (!ny.length) ny.push(10 ** y0, 10 ** y1); } else for (let k = Math.ceil(y0 / py - 1e-9); k <= y1 / py + 1e-9; k++) ny.push(k * py);
    const est = o.estratos && o.estratos.length ? 64 : 0;
    const mi = mini ? 6 : Math.max(...ny.map((v) => medir(num(v, 3), F))) + 12 + est;
    L = mi; R = W - (mini ? 6 : 14); T = mini ? 6 : 26; B = H - (mini ? 6 : 42);
    X = (v) => L + (fx(v) - x0) / (x1 - x0) * (R - L);
    Y = (v) => (o.inv ? T + (fy(v) - y0) / (y1 - y0) * (B - T) : B - (fy(v) - y0) / (y1 - y0) * (B - T));
    const id = 'c' + ++cuenta;
    const def = s('defs', {}); const cp = s('clipPath', { id }); cp.append(s('rect', { x: L, y: T, width: R - L, height: B - T })); def.append(cp); svg.append(def);
    const reja = s('g', { class: 'reja' }), txt = s('g', { class: 'ejes' });
    const t = (x, y, str, a = 'middle', cl) => { const e = s('text', { x: r1(x), y: r1(y), 'text-anchor': a, class: cl }); e.textContent = str; txt.append(e); };
    for (const v of ny) { reja.append(s('path', { d: `M${L} ${r1(Y(v))}H${R}`, class: Math.abs(v) < 1e-12 ? 'cero' : null })); if (!mini) t(L - 7 - 0, Y(v) + 4.5, num(v, 3), 'end'); }
    if (o.logx) {
      for (let d = Math.floor(x0); d <= Math.ceil(x1); d++) for (let k = 1; k < 10; k++) {
        const v = k * 10 ** d, q = X(v);
        if (q < L - 0.5 || q > R + 0.5) continue;
        reja.append(s('path', { d: `M${r1(q)} ${T}V${B}`, class: k === 1 ? 'dec' : null }));
        if (!mini && (k === 1 || (x1 - x0 < 1.3 && [2, 3, 5].includes(k)))) t(q, B + 17, num(v, 3));
      }
    } else {
      const px = paso(x1 - x0, Math.max(3, Math.min(9, (R - L) / 75)));
      for (let k = Math.ceil(x0 / px - 1e-9); k <= x1 / px + 1e-9; k++) { const q = X(k * px); reja.append(s('path', { d: `M${r1(q)} ${T}V${B}`, class: Math.abs(k) < 1e-12 ? 'cero' : null })); if (!mini) t(Math.min(q, W - medir(num(k * px, 3), F) / 2 - 1), B + 17, num(k * px, 3)); }
    }
    if (!mini) { t(est ? L - 7 : 2, 15, o.ey || '', est ? 'end' : 'start', 'tit'); t((L + R) / 2, H - 6, o.ex || '', 'middle', 'tit'); }
    svg.append(reja);
    const g = s('g', { 'clip-path': `url(#${id})` });
    svg.append(g);
    const linea = (x, y) => { let d = '', m = true; for (let i = 0; i < x.length; i++) { if (x[i] === null || y[i] === null) { m = true; continue; } d += `${m ? 'M' : 'L'}${r1(X(x[i]))} ${r1(Y(y[i]))}`; m = false; } return d; };
    if (est) {
      o.estratos.forEach((e, i) => {
        const a = Math.max(T, Y(e[0])), b = Math.min(B, Y(e[1]));
        if (b <= a) return;
        svg.append(s('rect', { x: 2, y: a, width: 46, height: b - a, fill: i % 2 ? '#dcc49a' : '#eadcbc', stroke: '#a88f63' }));
        if (b - a > 15) { const x = s('text', { x: 25, y: (a + b) / 2 + 4.5, 'text-anchor': 'middle', class: 'est' }); x.textContent = e[2]; svg.append(x); }
      });
      if (o.nf !== undefined && o.nf >= y0 && o.nf <= y1) { const q = Y(o.nf); svg.append(s('path', { d: `M0 ${q}H50`, stroke: '#0b6e99', 'stroke-width': 2 }), s('path', { d: `M36 ${q - 9}h10l-5 8z`, fill: '#0b6e99' })); }
    }
    if (o.banda) g.append(s('path', { d: linea(o.banda.ax, o.banda.ay) + linea([...o.banda.bx].reverse(), [...o.banda.by].reverse()).replace('M', 'L') + 'Z', fill: '#8fcf9f', 'fill-opacity': 0.4, stroke: '#3f9a58' }));
    for (const z of o.horiz || []) { g.append(s('path', { d: `M${L} ${r1(Y(z[0]))}H${R}`, stroke: '#3f9a58', 'stroke-width': 1.5, 'stroke-dasharray': '6 5' })); if (!mini) { const e = s('text', { x: L + 6, y: Y(z[0]) - 6, class: 'nota', fill: '#2c7a43' }); e.textContent = z[1]; g.append(e); } }
    if (o.zonas && o.zonas.length) {
      let a = L;
      for (const z of o.zonas) { const b = X(z[0]); if (fx(z[0]) < x1) g.append(s('path', { d: `M${r1(b)} ${T}V${B}`, stroke: '#a06e32', 'stroke-dasharray': '3 4' })); const c0 = Math.max(L, a), c1 = Math.min(R, b); if (!mini && c1 - c0 > medir(z[1], 12) + 6) { const e = s('text', { x: (c0 + c1) / 2, y: B - 7, 'text-anchor': 'middle', class: 'nota', fill: '#8a5a22' }); e.textContent = z[1]; g.append(e); } a = b; }
    }
    for (const q of o.s) {
      const d = linea(q.x, q.y);
      if (q.relleno) g.append(s('path', { d: `${d}L${r1(X(q.x[q.x.length - 1]))} ${r1(Y(0))}L${r1(X(q.x[0]))} ${r1(Y(0))}Z`, fill: q.c, 'fill-opacity': 0.15 }));
      if (q.linea !== false && q.x.length > 1) g.append(s('path', { d, fill: 'none', stroke: q.c, 'stroke-width': q.raya ? 1.75 : 2.5, 'stroke-linejoin': 'round', 'stroke-dasharray': q.raya ? '7 5' : null, class: q.raya ? null : 'traza', pathLength: q.raya ? null : 1 }));
      if (q.pts) q.x.forEach((v, i) => g.append(s('circle', { cx: r1(X(v)), cy: r1(Y(q.y[i])), r: mini ? 2.5 : q.grande ? 5 : 4, fill: q.c, stroke: '#fff', 'stroke-width': 1.5 })));
    }
    if (!mini) for (const q of o.textos || []) { const e = s('text', { x: Math.min(X(q.x), R - medir(q.s, 12)), y: Math.max(T + 10, Y(q.y) + 4), class: 'nota', fill: q.c }); e.textContent = q.s; g.append(e); }
    const ocup = [];
    for (const m of o.marcas || []) {
      const a = X(m.x), b = Y(m.y);
      if (m.guia) g.append(s('path', { d: `M${L} ${r1(b)}H${r1(a)}V${o.inv ? T : B}`, fill: 'none', stroke: m.c, 'stroke-width': 1.25, 'stroke-dasharray': '4 4' }));
      if (a < L - 1 || a > R + 1 || b < T - 1 || b > B + 1) continue;
      svg.append(s('circle', { cx: r1(a), cy: r1(b), r: mini ? 3 : 5.5, fill: m.c, stroke: '#fff', 'stroke-width': 2 }));
      if (mini || !m.s) continue;
      const an = medir(m.s, F, true);
      const op = [[a + 10, b - 8], [a - 10 - an, b - 8], [a + 10, b + 18], [a - 10 - an, b + 18], [a - an / 2, b - 14], [a + 10, b - 26], [a - 10 - an, b - 26], [a + 10, b + 34]].map(([x, y]) => [Math.max(L + 2, Math.min(R - an - 2, x)), y]);
      const choca = ([x, y]) => y < T + 11 || y > B - 2 || ocup.some((q) => x < q[2] && x + an > q[0] && y - 12 < q[3] && y + 3 > q[1]);
      const [x, y] = op.find((p) => !choca(p)) || op[0];
      ocup.push([x - 3, y - 13, x + an + 3, y + 4]);
      const e = s('text', { x: r1(x), y: r1(y), class: 'marca', fill: m.c }); e.textContent = m.s; svg.append(e);
    }
    if (o.texto && !mini) { const e = s('text', { x: L + 8, y: T + 18, class: 'marca', fill: '#17212b' }); e.textContent = o.texto; svg.append(e); }
    svg.append(txt, s('rect', { x: L, y: T, width: R - L, height: B - T, class: 'marco' }));
    cruz = s('g', { class: 'cruz', visibility: 'hidden' }); svg.append(cruz);
  }
  if (!mini) {
    const leer = (e) => {
      const c = svg.getBoundingClientRect(), mx = (e.clientX - c.left) * W / c.width, my = (e.clientY - c.top) * H / c.height;
      let mejor, dm = Infinity;
      for (const q of o.s) {
        if (q.fuera) continue;
        for (let i = 0; i < q.x.length; i++) {
          if (q.x[i] === null || q.y[i] === null) continue;
          const ax = X(q.x[i]), ay = Y(q.y[i]);
          const probar = (px, py, vx, vy) => { const d = (px - mx) ** 2 + ((py - my) * 0.6) ** 2; if (d < dm && px >= L - 1 && px <= R + 1 && py >= T - 1 && py <= B + 1) { dm = d; mejor = { px, py, vx, vy, q }; } };
          probar(ax, ay, q.x[i], q.y[i]);
          if (q.linea !== false && i + 1 < q.x.length && q.x[i + 1] !== null) {
            const bx = X(q.x[i + 1]), by = Y(q.y[i + 1]), l = (bx - ax) ** 2 + (by - ay) ** 2;
            const k = l ? Math.max(0, Math.min(1, ((mx - ax) * (bx - ax) + (my - ay) * (by - ay)) / l)) : 0;
            const u = fx(q.x[i]) + (fx(q.x[i + 1]) - fx(q.x[i])) * k;
            probar(ax + (bx - ax) * k, ay + (by - ay) * k, o.logx ? 10 ** u : u, q.y[i] + (q.y[i + 1] - q.y[i]) * k);
          }
        }
      }
      if (!mejor) return;
      const { px, py, vx, vy, q } = mejor;
      cruz.replaceChildren(s('path', { d: `M${r1(px)} ${T}V${B}M${L} ${r1(py)}H${R}` }), s('circle', { cx: px, cy: py, r: 6, fill: q.c }));
      cruz.setAttribute('visibility', 'visible');
      const un = (t) => { const m = /\(([^()]*)\)\s*$/.exec(t || ''); return m ? ' ' + m[1] : ''; };
      lee.innerHTML = `${q.nom && nombres.length > 1 ? `<b style="color:${q.c}">${esc(q.nom)}</b>` : ''}<span>${esc(o.nx || (o.ex || 'x').replace(/\s*\(.*/, ''))} = <b>${num(vx)}</b>${esc(o.ux !== undefined ? ' ' + o.ux : un(o.ex))}</span><span>${esc(o.ny || (o.ey || 'y').replace(/\s*\(.*/, ''))} = <b>${num(vy)}</b>${esc(o.uy !== undefined ? ' ' + o.uy : un(o.ey))}</span>`;
    };
    svg.addEventListener('pointermove', leer); svg.addEventListener('pointerdown', leer);
  }
  medida(caja, svg, trazar);
  return caja;
}
// vuelve a trazar cuando cambia el ancho disponible
function medida(caja, svg, trazar) {
  let w = 0;
  const f = () => { const n = Math.round(caja.clientWidth); if (n > 20 && n !== w) { w = n; trazar(n); } };
  new ResizeObserver(f).observe(caja);
  requestAnimationFrame(f);
  caja.retrazar = (n) => { w = n || Math.round(caja.clientWidth) || 640; trazar(w); };
}

// ---------------------------------------------------------------- dibujo trazado por el motor
export function dibujo(d, svg) {
  const nuevo = !svg;
  svg ||= s('svg', { class: 'dib', role: 'img', 'aria-label': 'Dibujo del problema' });
  const antes = svg._d;
  svg._d = d;
  if (svg._fin) { svg._fin(); svg._fin = null; }
  const firma = (q) => q.L.map((c) => c[0] + (c[0] === 'l' || c[0] === 'f' ? c[1].length : '')).join();
  if (!nuevo && antes && antes.L && d.L && antes.w === d.w && firma(antes) === firma(d) && JSON.stringify(antes.L) !== JSON.stringify(d.L)) {
    const mez = (a, b, k) => a + (b - a) * k;
    svg._fin = animar(320, (k) => pintar(svg, { ...d, L: d.L.map((c, i) => { const a = antes.L[i]; if (c[0] === 'l' || c[0] === 'f') { const q = c.slice(); q[1] = c[1].map((v, j) => mez(a[1][j], v, k)); return q; } if (c[0] === 't') { const q = c.slice(); q[2] = mez(a[2], c[2], k); q[3] = mez(a[3], c[3], k); return q; } return c; }) }));
  } else pintar(svg, d);
  return svg;
}
function pintar(svg, d) {
  svg.setAttribute('viewBox', `0 0 ${d.w} ${d.h}`);
  let g = '', abre = 0, defs = '';
  for (const c of d.L) {
    if (c[0] === 'k') {
      while (abre) { g += '</g>'; abre--; }
      if (c.length > 1) { const id = 'k' + ++cuenta; defs += `<clipPath id="${id}"><rect x="${c[1]}" y="${c[2]}" width="${c[3]}" height="${c[4]}"/></clipPath>`; g += `<g clip-path="url(#${id})">`; abre++; }
    } else if (c[0] === 'f') g += `<polygon points="${pts(c[1])}" fill="${c[2]}"/>`;
    else if (c[0] === 'l') g += `<poly${c[5] ? 'gon' : 'line'} points="${pts(c[1])}" fill="none" stroke="${c[2]}" stroke-width="${c[3] === 1 ? 1.2 : c[3] * 1.2}"${c[4] ? ' stroke-dasharray="5 4"' : ''} stroke-linejoin="round" stroke-linecap="round"/>`;
    else if (c[0] === 't') g += `<text x="${r1(c[2])}" y="${r1(c[3])}" fill="${c[4]}" font-size="${c[5]}"${c[6] ? ' font-weight="600"' : ''}>${esc(c[1])}</text>`;
  }
  while (abre) { g += '</g>'; abre--; }
  svg.innerHTML = `<defs>${defs}</defs>${g}`;
}
const pts = (p) => { let o = ''; for (let i = 0; i < p.length; i += 2) o += `${r1(p[i])},${r1(p[i + 1])} `; return o; };

// ---------------------------------------------------------------- diagrama de fases del suelo
export function fases(f) {
  const tot = f.va + f.vw + f.vs, W = 460, H = 330, bx = 150, bw = 160, by = 44, bh = 250;
  const C = [['Aire', f.va, 0, '#eef1f4', '#51606e'], ['Agua', f.vw, f.mw, '#9fd0ea', '#0b4f70'], ['Sólidos', f.vs, f.ms, '#d9b98a', '#5f3d12']];
  let y = by, g = `<text x="${bx - 14}" y="26" text-anchor="end" class="tit">${esc(f.um)} (${esc(f.masa)})</text><text x="${bx + bw + 14}" y="26" class="tit">Volumen (${esc(f.vol)})</text>`;
  for (const [n, v, m, c, t] of C) {
    const a = bh * v / tot;
    if (a <= 0.5) continue;
    g += `<rect x="${bx}" y="${r1(y)}" width="${bw}" height="${r1(a)}" fill="${c}" stroke="#51606e" class="sube"/>`;
    if (a > 13) g += `<text x="${bx + bw / 2}" y="${r1(y + a / 2 + 5)}" text-anchor="middle" fill="${t}" class="marca">${n}</text>`;
    if (a > 9) g += `<text x="${bx - 14}" y="${r1(y + a / 2 + 5)}" text-anchor="end">${num(m)}</text><text x="${bx + bw + 14}" y="${r1(y + a / 2 + 5)}">${num(v)}</text>`;
    y += a;
  }
  g += `<text x="${bx + bw / 2}" y="${H - 10}" text-anchor="middle" class="tit">${f.base ? 'A escala, con volumen total 1' : 'A escala de la muestra'}</text>`;
  const caja = h('div.graf');
  caja.innerHTML = `<svg viewBox="0 0 ${W} ${H}" class="fases" role="img" aria-label="Diagrama de fases">${g}</svg>`;
  if (f.lado.length) caja.append(h('div.lectura', null, f.lado.map((l) => h('span', { html: `${esc(l[0])} = <b>${esc(l[1])}</b>` }))));
  return caja;
}

export function figura(d, op = {}) {
  if (d.t === 'xy') return graficoXY(d, op);
  if (d.t === 'fases') return fases(d);
  if (d.t === 'dib') return h('div.graf.dibujo', null, dibujo(d));
  return h('p.vacio', null, d.s || 'No hay gráfico con estos datos.');
}
export function ampliar(titulo, d) { dialogo({ titulo, clase: 'grande', cuerpo: figura(d, { alto: Math.max(260, Math.min(620, innerHeight - 230)) }) }); }

// ---------------------------------------------------------------- textos del motor: títulos, datos, fórmulas, tablas y comprobaciones
/** nota(k): significado de un resultado que no trae su propia nota (opcional). */
export function bloques(L, nota) {
  const z = h('div.bloques');
  let dl = null, pasoN = null;
  const pon = (e) => { dl = null; (pasoN || z).append(e); };
  for (const b of L) {
    if (b.t === 'h') { dl = null; pasoN = h('section', null, h('h3', { html: mate(b.s) })); z.append(pasoN); }
    else if (b.t === 'd') { if (!dl) { const n = h('div.valores'); pon(n); dl = n; } dl.append(h('div', null, h('span.k', { html: mate(b.k) }), h('span.v', { html: mate(b.v) }), ((n) => n && h('span.n', { html: mate(n) }))(b.n || nota?.(b.k)))); }
    else if (b.t === 'p' || b.t === 'teo') pon(h('p' + (b.t === 'teo' ? '.teo' : ''), { html: mate(b.s) }));
    else if (b.t === 'form') pon(h('div.formula', { html: mate(b.s) }));
    else if (b.t === 'sus') pon(h('div.sust', { html: mate(b.s) }));
    else if (b.t === 'ec' && b.nom === undefined) pon(h('div.sust', { html: mate(b.s) }));
    else if (b.t === 'ec') pon(b.f !== undefined || b.s !== undefined
      ? !b.s && b.f ? h('div.formula', { html: `<b>${mate(b.nom)}</b> = ${mate(b.f)}${b.v ? ` = <b>${mate(b.v)}</b>` : ''}` }) : h('div.ecu', null, h('div.formula', { html: `<b>${mate(b.nom)}</b>${b.f ? ' = ' + mate(b.f) : ''}` }), (b.s || b.v) && h('div.sust', { html: `${mate(b.nom)}${b.s ? ' = ' + mate(b.s) : ''}${b.v ? ` = <b>${mate(b.v)}</b>` : ''}` }))
      : h('div.sust', { html: b.nom && b.v ? `${mate(b.nom)} = <b>${mate(b.v)}</b>` : mate(b.nom) }));
    else if (b.t === 'tab') pon(h('div.rueda', { tabindex: '0', role: 'group', 'aria-label': 'Tabla' }, h('table', null, h('thead', null, h('tr', null, b.cab.map((c) => h('th', { html: mate(c) })))), h('tbody', null, b.filas.map((f) => h('tr' + (f.mal ? '.mal' : ''), null, b.cab.map((_, i) => h('td', { html: mate((Array.isArray(f) ? f[i] : f[i + 1]) ?? '') }))))))));
    else if (b.t === 'mat') {
      const mx = Math.max(...b.m.flat().map(Math.abs), 0), nc = b.m[0]?.length || 0, cab = b.col.length && b.col.some((c) => c !== '') ? b.col : null;
      pon(h('figure.mat', null, (b.s || b.u) && h('figcaption', { html: mate(b.s || '') + (b.u ? ` <span>(${mate(b.u)})</span>` : '') }), h('div.rueda', { tabindex: '0', role: 'group', 'aria-label': 'Matriz' }, h('table', null, cab && h('thead', null, h('tr', null, h('th'), Array.from({ length: nc }, (_, j) => h('th', { html: mate(cab[j] ?? '') })))), h('tbody', null, b.m.map((f, i) => h('tr', null, h('th', { scope: 'row', html: mate(b.fil[i] ?? '') }), f.map((v) => h('td' + (Math.abs(v) < 1e-9 * mx ? '.cero' : ''), null, Math.abs(v) < 1e-9 * mx ? '0' : num(v, 5))))))))));
    } else if (b.t === 'graf') {
      if (b.s) pon(h('p.sub', { html: mate(b.s) }));
      pon(graficoXY({ s: [{ x: b.x, y: b.y, c: 'var(--acento)', relleno: true }], ex: `x${b.ux ? ` (${b.ux})` : ''}`, ey: b.uy || '', ny: 'valor', uy: b.uy || '', marcas: b.marcas.map((m) => ({ x: m[0], y: m[1], s: String(m[2] ?? ''), c: 'var(--acento-osc)' })) }, { alto: 240 }));
    } else if (b.t === 'ok' || b.t === 'mal' || b.t === 'na') pon(h('div.comp.' + b.t, null, icono(b.t === 'ok' ? 'bien' : b.t === 'mal' ? 'mal' : 'info', 20), h('span', { html: mate(b.s) })));
  }
  return z;
}
