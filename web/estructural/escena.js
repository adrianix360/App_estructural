// escena.js - Dibujo de la estructura en SVG: barras, apoyos, cargas y diagramas. Funciones puras que devuelven texto SVG.
import { num, esc } from '../comun/ui.js';
import { medir } from '../comun/motor.js';

export const COL = { N: '#7b3fa0', V: '#c2410c', M: '#1f5fae', def: '#1f7a43', reac: '#0f766e', carga: '#c2410c', momento: '#8a5300', trac: '#1f5fae', comp: '#c0262d', pos: '#1f5fae', neg: '#c0262d', tinta: '#17212b' };
const f = (v) => Math.round(v * 10) / 10;
const P = (...a) => a.map(f).join(' ');

export function limites(m) {
  let x0 = Infinity, x1 = -Infinity, y0 = Infinity, y1 = -Infinity;
  for (const n of m.nodos) { x0 = Math.min(x0, n.x); x1 = Math.max(x1, n.x); y0 = Math.min(y0, n.y); y1 = Math.max(y1, n.y); }
  return m.nodos.length ? { x0, x1, y0, y1 } : { x0: 0, x1: 8, y0: 0, y1: 5 };
}
export function encajar(m, W, H, mar = 80, kmax = 160) {
  const b = limites(m), dx = b.x1 - b.x0, dy = b.y1 - b.y0;
  const k = Math.min(kmax, Math.max(0.02, Math.min((W - 2 * mar) / Math.max(dx, 1e-6), (H - 2 * mar) / Math.max(dy, 1e-6))));
  return { k, ox: W / 2 - k * (b.x0 + dx / 2), oy: H / 2 + k * (b.y0 + dy / 2) };
}
export function flecha(x1, y1, x2, y2, c, g = 2.5, t = 9) {
  const a = Math.atan2(y2 - y1, x2 - x1), q = (d) => `${f(x2 - t * Math.cos(a + d))},${f(y2 - t * Math.sin(a + d))}`;
  return `<path d="M${P(x1, y1)}L${P(x2 - t * 0.7 * Math.cos(a), y2 - t * 0.7 * Math.sin(a))}" stroke="${c}" stroke-width="${g}" fill="none"/><polygon points="${f(x2)},${f(y2)} ${q(0.42)} ${q(-0.42)}" fill="${c}"/>`;
}
// giro antihorario si s > 0
export function giro(x, y, s, c, r = 20) {
  const a0 = s > 0 ? -0.6 : Math.PI + 0.6, a1 = s > 0 ? Math.PI + 0.7 : -0.7, p = (a, q = r) => [x + q * Math.cos(a), y - q * Math.sin(a)];
  const [ax, ay] = p(a0), [bx, by] = p(a1), t = s > 0 ? a1 + Math.PI / 2 : a1 - Math.PI / 2;
  const d = (o) => `${f(bx - 10 * Math.cos(t + o))},${f(by + 10 * Math.sin(t + o))}`;
  return `<path d="M${P(ax, ay)}A${r} ${r} 0 1 ${s > 0 ? 0 : 1} ${P(bx, by)}" stroke="${c}" stroke-width="2.5" fill="none"/><polygon points="${f(bx + 2 * Math.cos(t))},${f(by - 2 * Math.sin(t))} ${d(0.45)} ${d(-0.45)}" fill="${c}"/>`;
}
const raya = (w, y) => { let d = `M${-w} ${y}H${w}`; for (let x = -w + 3; x <= w; x += 7) d += `M${x} ${y}l-6 7`; return d; };
const TRAZO = 'fill="none" stroke="#17212b" stroke-width="2" stroke-linejoin="round" stroke-linecap="round"';
const muelle = 'M0 0V6l7 3-14 6 14 6-14 6 7 3v5';
// símbolo de apoyo con el nudo en (0, 0) y el suelo hacia abajo
export function apoyo(tipo) {
  const tri = '<path d="M0 3L13 24H-13Z" fill="#fff" stroke="#17212b" stroke-width="2" stroke-linejoin="round"/>';
  const ruedas = (y) => `<circle cx="-7" cy="${y}" r="4" fill="#fff" stroke="#17212b" stroke-width="2"/><circle cx="7" cy="${y}" r="4" fill="#fff" stroke="#17212b" stroke-width="2"/>`;
  if (tipo === 'articulado') return `${tri}<path d="${raya(18, 25)}" ${TRAZO}/>`;
  if (tipo === 'rodilloX' || tipo === 'rodilloY' || tipo === 'inclinado') return `${tri}${ruedas(29)}<path d="${raya(18, 34)}" ${TRAZO}/>`;
  if (tipo === 'empotrado') return `<path d="${raya(18, 4)}" ${TRAZO} style="stroke-width:3"/>`;
  if (tipo === 'guiaX' || tipo === 'guiaY') return `<path d="M-18 4H18" ${TRAZO} style="stroke-width:3"/>${ruedas(10)}<path d="${raya(18, 15)}" ${TRAZO}/>`;
  if (tipo === 'resorte') return `<path d="${muelle}" ${TRAZO}/><path d="${raya(14, 35)}" ${TRAZO}/>`;
  if (tipo === 'otro') return `<path d="M-10 6H10V24H-10Z" fill="#fff" stroke="#17212b" stroke-width="2"/><path d="${raya(18, 25)}" ${TRAZO}/>`;
  return '';
}
// hacia dónde queda el empotramiento: opuesto a las barras que llegan
function orienta(m, i, tipo) {
  const n = m.nodos[i];
  if (tipo === 'inclinado') return -(n.apoyo.ang || 0);
  if (tipo === 'rodilloY' || tipo === 'guiaY' || tipo === 'empotrado') {
    let sx = 0, sy = 0;
    for (const b of m.barras) { const o = b.ni === i + 1 ? b.nj : b.nj === i + 1 ? b.ni : 0; if (o) { const q = m.nodos[o - 1], l = Math.hypot(q.x - n.x, q.y - n.y); sx += (q.x - n.x) / l; sy += (q.y - n.y) / l; } }
    if (tipo !== 'empotrado') return sx >= 0 ? 90 : -90;
    if (Math.abs(sx) > Math.abs(sy) + 1e-6) return sx > 0 ? 90 : -90;
    return sy < 0 ? 180 : 0;
  }
  return 0;
}
// escala del diagrama: pixeles por unidad (o pixeles por metro de desplazamiento). dia.esc[que] es la fija: valor de 1 m del dibujo, o aumento
export const DIA = { forma: 'relleno', val: true, sombra: true, esc: {}, tam: 1 };
export function escalaDe(m, T, R, que, dia = DIA) {
  const fija = dia.esc[que], lim = limites(m), tam = Math.max(lim.x1 - lim.x0, lim.y1 - lim.y0), mx = que === 'def' ? maxDef(R) : maxAbs(R, que);
  if (que === 'def') return fija ? fija * T.k : mx > 0 ? 0.09 * tam * T.k / mx * dia.tam : 0;
  return mx <= 1e-9 ? 0 : fija ? T.k / fija : Math.max(46, Math.min(90, 0.2 * T.k * tam)) / mx * dia.tam;
}
// parte la curva [x, v, x, v...] donde cambia de signo
export function porSigno(p) {
  const L = []; let q = null;
  for (let i = 0; i < p.length; i += 2) {
    const x = p[i], v = p[i + 1], s = Math.sign(v);
    if (q && s && q.s && s !== q.s) { const u = q.p[q.p.length - 1], c = [u[0] + (x - u[0]) * u[1] / (u[1] - v), 0]; q.p.push(c); L.push(q); q = { s, p: [c] }; }
    if (!q) q = { s, p: [] };
    q.s = q.s || s; q.p.push([x, v]);
  }
  if (q) L.push(q);
  return L;
}
export const dirVec = (d, c, s) => (d === 'GX' ? [1, 0] : d === 'L' ? [-s, c] : d === 'LX' ? [c, s] : [0, 1]);

// o: { dia, vista, uni, sel, R, amp (0..1), W, H, mini, detalle }
export function escena(m, T, o) {
  const X = (x) => T.ox + T.k * x, Y = (y) => T.oy - T.k * y, U = o.uni;
  let gb = '', gn = '', ga = '', gc = '', gd = '', gt = '';
  const cajas = [], dia = o.dia || DIA;
  const rot = (x, y, s, c, neg = false, ancla = 'm', fijo = false) => {
    const F = o.mini ? 11 : 13, w = medir(s, F, neg) + 6;
    const base = ancla === 'i' ? x : ancla === 'd' ? x - w : x - w / 2;
    const op = [[base, y], [base, y - 16], [base, y + 16], [base + w * 0.7, y], [base - w * 0.7, y], [base, y - 32], [base, y + 32]];
    const libre = ([a, b]) => !cajas.some((q) => a < q[2] && a + w > q[0] && b - F < q[3] && b + 4 > q[1]);
    const p = op.find(libre);
    if (!p && !fijo) return;
    let [a, b] = p || op[0];
    if (o.W) { a = Math.max(4, Math.min(o.W - w - 2, a)); b = Math.max(16, Math.min(o.H - 6, b)); }
    cajas.push([a, b - F, a + w, b + 4]);
    gt += `<text x="${f(a + 3)}" y="${f(b)}" fill="${c}" class="rot${neg ? ' neg' : ''}">${esc(s)}</text>`;
  };
  const val = (cant, v, un = true) => num(v * U[cant].f, 4) + (un ? ' ' + U[cant].u : '');
  const g = m.barras.map((b) => {
    const a = m.nodos[b.ni - 1], q = m.nodos[b.nj - 1], L = b.L || Math.hypot(q.x - a.x, q.y - a.y);
    return { a, q, L, c: (q.x - a.x) / L, s: (q.y - a.y) / L };
  });
  for (const n of m.nodos) cajas.push([X(n.x) - 8, Y(n.y) - 8, X(n.x) + 8, Y(n.y) + 8]);
  const diag = o.R && o.R.estado === 'ok' ? o.vista : null;

  // barras
  m.barras.forEach((b, e) => {
    const { a, q, c, s } = g[e], x1 = X(a.x), y1 = Y(a.y), x2 = X(q.x), y2 = Y(q.y);
    const el = o.sel && o.sel.t === 'barra' && o.sel.i === e;
    let col = b.tipo === 'cercha' ? '#5b6b78' : COL.tinta, w = o.mini ? 3.5 : b.tipo === 'cercha' ? 4.5 : 6;
    if (diag === 'N' && b.tipo === 'cercha') { const N = o.R.barras[e].N.p[1]; if (Math.abs(N) > 1e-9 * maxAbs(o.R, 'N')) { col = N > 0 ? COL.trac : COL.comp; w = 7; } }
    if (diag === 'def') { if (dia.sombra) gb += `<path d="M${P(x1, y1)}L${P(x2, y2)}" stroke="#a9b6c0" stroke-width="2.5" stroke-dasharray="6 6"/>`; }
    else {
      if (el) gb += `<path d="M${P(x1, y1)}L${P(x2, y2)}" stroke="var(--acento-2)" stroke-width="18" stroke-linecap="round"/>`;
      gb += `<path d="M${P(x1, y1)}L${P(x2, y2)}" stroke="${el ? 'var(--acento)' : col}" stroke-width="${w}" stroke-linecap="round"/>`;
    }
    if (diag !== 'def' && !o.mini) {
      const h = (x, y, d) => { gn += `<circle cx="${f(x + d * c * 13)}" cy="${f(y - d * s * 13)}" r="5" fill="#fff" stroke="${COL.tinta}" stroke-width="2"/>`; };
      if (b.rot_i && b.tipo !== 'cercha') h(x1, y1, 1);
      if (b.rot_j && b.tipo !== 'cercha') h(x2, y2, -1);
    }
  });
  // nudos y apoyos
  m.nodos.forEach((n, i) => {
    const x = X(n.x), y = Y(n.y);
    if (n.tipo && n.tipo !== 'libre') ga += `<g transform="translate(${P(x, y)}) rotate(${orienta(m, i, n.tipo)})${o.mini ? ' scale(.7)' : ''}">${apoyo(n.tipo)}</g>`;
    const el = o.sel && o.sel.t === 'nodo' && o.sel.i === i;
    if (el) gn += `<circle cx="${f(x)}" cy="${f(y)}" r="17" fill="var(--acento-2)"/>`;
    const pend = o.inicio && o.inicio.nodo === i;
    if (!o.mini) gn += `<circle cx="${f(x)}" cy="${f(y)}" r="${el || pend ? 8 : 5.5}" fill="${el || pend ? 'var(--acento)' : '#fff'}" stroke="${COL.tinta}" stroke-width="2.5"/>`;
  });
  // cargas
  if (!diag || diag === 'cargas' || o.vista === 'reac') {
    let wm = 0;
    m.barras.forEach((b) => b.cargas.forEach((c) => { if (c.t === 'w' || c.t === 'wp') wm = Math.max(wm, Math.abs(c.w1), Math.abs(c.w2)); }));
    const LF = o.mini ? 24 : 50;
    m.barras.forEach((b, e) => {
      const { a, c, s, L } = g[e], pt = (x) => [X(a.x + c * x), Y(a.y + s * x)];
      for (const q of b.cargas) {
        if (q.t === 'w' || q.t === 'wp') {
          const [dx, dy] = q.t === 'wp' ? (q.proy === 'H' ? [0, -1] : [1, 0]) : dirVec(q.dir, c, s), H = o.mini ? 14 : 34;
          const xa = q.a || 0, xb = q.b ?? L, lp = (xb - xa) * T.k, n = Math.max(2, Math.min(14, Math.round(lp / (o.mini ? 14 : 30))));
          let techo = '';
          const eje = q.dir === 'LX';
          for (let i = 0; i <= n; i++) {
            const t = i / n, w = q.w1 + (q.w2 - q.w1) * t, h = H * w / (wm || 1), [px, py] = pt(xa + (xb - xa) * t);
            if (eje) { if (i < n) gc += flecha(px, py - 10, px + Math.sign(w) * dx * 20, py - 10 - Math.sign(w) * dy * 20, COL.carga, 2, 7); continue; }
            const tx = px - dx * h, ty = py + dy * h;
            techo += `${i ? 'L' : 'M'}${P(tx, ty)}`;
            if (Math.abs(h) > 7) gc += flecha(tx, ty, px - dx * Math.sign(h) * 4, py + dy * Math.sign(h) * 4, COL.carga, o.mini ? 1.5 : 2, o.mini ? 5 : 8);
          }
          if (!eje) gc += `<path d="${techo}" fill="none" stroke="${COL.carga}" stroke-width="2.5"/>`;
          if (!o.mini) {
            const lej = b.cargas.some((z) => (z.t === 'P' || z.t === 'M') && Math.abs(z.a - (xa + xb) / 2) * T.k < 60); const [px, py] = pt(xa + (xb - xa) * (lej ? 0.25 : 0.5)), wv = (q.w1 + q.w2) / 2 || q.w1 || q.w2, h = (H * Math.abs(wv) / (wm || 1) + 12) * Math.sign(wv);
            const tx = px - dx * h, ty = py + dy * h;
            rot(tx, ty + (Math.abs(dy) > 0.5 ? (dy * wv < 0 ? 2 : 12) : 4), (Math.abs(q.w1 - q.w2) < 1e-9 ? '' : num(Math.abs(q.w1) * U.dist.f) + ' a ') + val('dist', Math.abs(q.w2)), COL.carga, true, Math.abs(dx) > 0.7 ? (dx * wv > 0 ? 'd' : 'i') : 'm');
          }
        } else if (q.t === 'P' || q.t === 'Pi') {
          let [dx, dy] = q.t === 'Pi' ? [Math.cos(q.ang * Math.PI / 180), Math.sin(q.ang * Math.PI / 180)] : dirVec(q.dir, c, s);
          const sg = Math.sign(q.p); dx *= sg; dy *= sg;
          const [px, py] = pt(q.a);
          gc += flecha(px - dx * LF, py + dy * LF, px - dx * 4, py + dy * 4, COL.carga, 3, o.mini ? 7 : 10);
          if (!o.mini) rot(px - dx * (LF + 6), py + dy * (LF + 6) + (dy < -0.5 ? 0 : dy > 0.5 ? 10 : 4), val('fuerza', Math.abs(q.p)), COL.carga, true, dx > 0.5 ? 'd' : dx < -0.5 ? 'i' : 'm', true);
        } else if (q.t === 'M' || q.t === 'm') {
          const [px, py] = pt(q.t === 'M' ? q.a : (q.a + q.b) / 2);
          gc += giro(px, py, q.m, COL.momento); if (!o.mini) rot(px, py - 28, val(q.t === 'M' ? 'momento' : 'mdist', Math.abs(q.m)), COL.momento, true, 'm', true);
        } else if (q.t === 'T' && !o.mini) {
          const [px, py] = pt(L / 2); rot(px, py + 24, `ΔT ${val('temp', q.du)}${q.dg ? `, gradiente ${val('temp', q.dg)}` : ''}`, COL.momento, true, 'm', true);
        } else if (q.t === 'err' && !o.mini) { const [px, py] = pt(L / 2); rot(px, py + 24, `δ = ${val('desp', q.d)}`, COL.momento, true, 'm', true); }
      }
    });
    m.nodos.forEach((n) => {
      const c = n.carga; if (!c) return;
      const x = X(n.x), y = Y(n.y);
      const F = c.ang !== undefined && c.p ? [[c.fx, c.fy]] : [[c.fx, 0], [0, c.fy]];
      for (const [fx, fy] of F) {
        const l = Math.hypot(fx, fy); if (l < 1e-12) continue;
        const dx = fx / l, dy = fy / l, t0 = 9;
        gc += flecha(x - dx * (LF + t0), y + dy * (LF + t0), x - dx * t0, y + dy * t0, COL.carga, 3, o.mini ? 7 : 10);
        if (!o.mini) rot(x - dx * (LF + 15), y + dy * (LF + 15) + (dy < -0.5 ? 0 : dy > 0.5 ? 10 : 4), val('fuerza', l), COL.carga, true, dx > 0.5 ? 'd' : dx < -0.5 ? 'i' : 'm', true);
      }
      if (Math.abs(c.mz) > 1e-12) { gc += giro(x, y, c.mz, COL.momento, 24); if (!o.mini) rot(x, y - 32, val('momento', Math.abs(c.mz)), COL.momento, true, 'm', true); }
    });
  }
  // resultados
  if (diag === 'reac') {
    for (const r of o.R.reac) {
      const n = m.nodos[r.nodo - 1], x = X(n.x), y = Y(n.y), tol = 1e-7 * maxReac(o.R);
      if (Math.abs(r.ry) > tol) { const s = Math.sign(r.ry); gd += flecha(x, y + 44 + (s > 0 ? 46 : 0), x, y + 44 + (s > 0 ? 0 : 46), COL.reac, 3.5, 11); rot(x, y + 106, val('fuerza', Math.abs(r.ry)), COL.reac, true, 'm', true); }
      if (Math.abs(r.rx) > tol) { const s = Math.sign(r.rx), lado = x <= X((limites(m).x0 + limites(m).x1) / 2) ? -1 : 1, a = x + lado * 26, b = x + lado * 76; gd += s === lado ? flecha(a, y + 12, b, y + 12, COL.reac, 3.5, 11) : flecha(b, y + 12, a, y + 12, COL.reac, 3.5, 11); rot((a + b) / 2, y + 34, val('fuerza', Math.abs(r.rx)), COL.reac, true, 'm', true); }
      if (Math.abs(r.mz) > 1e-7 * maxReac(o.R)) { gd += giro(x, y, r.mz, COL.reac, 30); rot(x, y - 38, val('momento', Math.abs(r.mz)), COL.reac, true, 'm', true); }
    }
  } else if (diag === 'N' || diag === 'V' || diag === 'M') {
    const mx = maxAbs(o.R, diag), esc0 = escalaDe(m, T, o.R, diag, dia) * (o.amp ?? 1), sg = diag === 'M' ? -1 : 1, c0 = COL[diag], R = [];
    m.barras.forEach((b, e) => {
      const { a, c, s } = g[e], q = o.R.barras[e][diag], pt = (x, v) => [X(a.x + c * x) - s * v * esc0 * sg, Y(a.y + s * x) - c * v * esc0 * sg];
      if (diag === 'N' && b.tipo === 'cercha') { if (dia.val) R.push([Math.abs(q.p[1]), () => rot(X((a.x + g[e].q.x) / 2), Y((a.y + g[e].q.y) / 2) + 4, Math.abs(q.p[1]) < 1e-7 * mx ? '0' : `${num(Math.abs(q.p[1]) * U.fuerza.f)} ${q.p[1] > 0 ? 'T' : 'C'}`, Math.abs(q.p[1]) < 1e-7 * mx ? '#4d5b68' : q.p[1] > 0 ? COL.trac : COL.comp, true, 'm', true)]); return; }
      if (mx <= 1e-9) return;
      for (const t of porSigno(q.p)) {
        if (!t.s) continue;
        const cs = t.s > 0 ? COL.pos : COL.neg, xa = t.p[0][0], xb = t.p[t.p.length - 1][0], d = `M${P(...pt(xa, 0))}${t.p.map((z) => 'L' + P(...pt(...z))).join('')}L${P(...pt(xb, 0))}`;
        if (dia.forma === 'relleno') gd += `<path d="${d}Z" fill="${cs}" fill-opacity=".2"/>`;
        if (dia.forma === 'rayado') {
          let r = '', i = 0; const n = Math.max(1, Math.round((xb - xa) * T.k / 7));
          for (let j = 0; j <= n; j++) { const x = xa + (xb - xa) * j / n; while (i < t.p.length - 2 && t.p[i + 1][0] < x) i++; const u = t.p[i], w = t.p[i + 1] || u, v = w[0] > u[0] ? u[1] + (w[1] - u[1]) * (x - u[0]) / (w[0] - u[0]) : u[1]; r += `M${P(...pt(x, 0))}L${P(...pt(x, v))}`; }
          gd += `<path d="${r}" stroke="${cs}" stroke-opacity=".5" stroke-width="1.2" fill="none"/>`;
        }
        gd += `<path d="${d}" fill="none" stroke="${cs}" stroke-width="2.5" stroke-linejoin="round"/>`;
      }
      if (dia.val && (o.amp ?? 1) >= 1) for (const k of q.ex) if (Math.abs(k.v) > 1e-6 * mx) R.push([Math.abs(k.v), () => { const [px, py] = pt(k.x, k.v), si = Math.sign(k.v) * sg; rot(px - s * si * 14, py - c * si * 12 + 4, num(k.v * U[diag === 'M' ? 'momento' : 'fuerza'].f), k.v > 0 ? COL.pos : COL.neg, Math.abs(k.v) > mx * 0.999, Math.abs(s) > 0.7 ? (s * si > 0 ? 'd' : 'i') : 'm'); }, `${num(k.v, 4)} ${pt(k.x, k.v).map(Math.round)}`]);
    });
    const ya = new Set();                                                // dos barras que llegan al mismo punto con el mismo valor: un solo rótulo
    R.sort((a, b) => b[0] - a[0]).forEach((r) => { if (r[2]) { if (ya.has(r[2])) return; ya.add(r[2]); } r[1](); });
    if (mx <= 1e-9) gt += `<text x="${(o.W || 400) / 2}" y="40" text-anchor="middle" class="rot neg" fill="${c0}">No hay ${diag === 'M' ? 'momentos' : diag === 'V' ? 'cortantes' : 'fuerzas axiales'} en esta estructura</text>`;
  } else if (diag === 'def') {
    const es = escalaDe(m, T, o.R, 'def', dia) / T.k * (o.amp ?? 1);
    let mejor = null;
    m.barras.forEach((b, e) => {
      const { a, c, s } = g[e], d = o.R.barras[e].d; let p = '';
      for (let i = 0; i < d.length; i += 3) { const x = X(a.x + c * d[i] + es * d[i + 1]), y = Y(a.y + s * d[i] + es * d[i + 2]); p += `${i ? 'L' : 'M'}${P(x, y)}`; const v = Math.hypot(d[i + 1], d[i + 2]); if (!mejor || v > mejor.v) mejor = { v, x, y }; }
      gd += `<path d="${p}" fill="none" stroke="${COL.def}" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/>`;
    });
    if (mejor && mejor.v > 0 && (o.amp ?? 1) >= 1) { gd += `<circle cx="${f(mejor.x)}" cy="${f(mejor.y)}" r="6" fill="${COL.def}" stroke="#fff" stroke-width="2"/>`; rot(mejor.x, mejor.y + 26, 'máx. ' + val('desp', mejor.v), COL.def, true, 'm', true); }
  }
  // números de nudo y barra, longitudes
  if (o.detalle && !o.mini) {
    m.nodos.forEach((n, i) => rot(X(n.x) + 9, Y(n.y) - 10, String(i + 1), '#4d5b68', true, 'i'));
    if (!diag) m.barras.forEach((b, e) => { const { a, q, c, s } = g[e]; if (b.L * T.k > 54) rot(X((a.x + q.x) / 2) + s * 16, Y((a.y + q.y) / 2) + c * 18 + 4, val('long', b.L), '#4d5b68', false, Math.abs(s) > 0.7 ? (s > 0 ? 'i' : 'd') : 'm'); });
  }
  return `<g class="barras">${gb}</g><g>${ga}</g><g>${gd}</g><g>${gc}</g><g>${gn}</g><g>${gt}</g>`;
}
export const maxAbs = (R, k) => { let v = 0; for (const b of R.barras) for (const q of b[k].ex) v = Math.max(v, Math.abs(q.v)); return v; };
export const maxReac = (R) => { let v = 0; for (const r of R.reac) v = Math.max(v, Math.abs(r.rx), Math.abs(r.ry), Math.abs(r.mz)); return v || 1; };
export const maxDef = (R) => { let v = 0; for (const b of R.barras) for (let i = 0; i < b.d.length; i += 3) v = Math.max(v, Math.hypot(b.d[i + 1], b.d[i + 2])); return v; };
export function miniatura(m, W = 200, H = 110, uni, mar = 30) { return `<svg viewBox="0 0 ${W} ${H}" aria-hidden="true" stroke-linecap="round">${escena(m, encajar(m, W, H, mar), { uni, mini: true })}</svg>`; }
