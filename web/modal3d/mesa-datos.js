// mesa-datos.js - Lectura y estadística de las mediciones del ensayo en mesa vibratoria. Sin pantalla: se prueba con node.
const G = 9.81;
const numero = (s) => { const t = s.replace(/^"|"$/g, '').trim(); if (!/^[+\-−]?(\d+[.,]?\d*|[.,]\d+)(e[+-]?\d+)?$/i.test(t)) return NaN; return parseFloat(t.replace('−', '-').replace(',', '.')); };
// el separador sale de una fila de números: tabulador, punto y coma, coma (si el decimal es punto) o espacios
function separador(l) {
  if (l.includes('\t')) return '\t';
  if (l.includes(';')) return ';';
  return /,/.test(l) && /\./.test(l) || /,\s/.test(l) || (l.match(/,/g) || []).length > 1 && !/\s/.test(l.trim()) ? ',' : ' ';
}
const partes = (l, s) => (s === ' ' ? l.trim().match(/"[^"]*"|\S+/g) || [] : l.split(s));
const recorta = (P) => { while (P.length && !P[P.length - 1].trim()) P.pop(); return P; };

/** Columnas de números de un texto. { cols: [[...]], nombres: [...] | null, malas: filas que no se pudieron leer } */
export function leerColumnas(txt) {
  const filas = []; let nombres = null, malas = 0, n = 0;
  const L = String(txt).replace(/^\uFEFF/, '').split(/\r\n|\r|\n/).filter((l) => l.trim());
  const s = separador(L.find((l) => !recorta(partes(l, separador(l))).map(numero).some(Number.isNaN)) || '');
  for (const l of L) {
    const P = recorta(partes(l, s)), V = P.map(numero);
    if (V.some(Number.isNaN) || (n && V.length < n)) { if (!filas.length) nombres = P.map((p) => p.replace(/^"|"$/g, '').trim()); else malas++; continue; }
    if (!n) n = V.length;
    filas.push(V);
  }
  return { cols: Array.from({ length: n }, (_, j) => filas.map((f) => f[j])), nombres: nombres && nombres.length === n ? nombres : null, malas };
}

/** Registro del laboratorio: necesita tiempo con paso constante. */
export function leerRegistro(txt) {
  const r = leerColumnas(txt), t = r.cols[0] || [];
  if (r.cols.length < 3 || t.length < 50) throw new Error('El archivo debe tener al menos tres columnas de números (tiempo, mesa y techo) y 50 filas.');
  const dt = (t[t.length - 1] - t[0]) / (t.length - 1);
  if (!(dt > 0) || t.some((v, i) => i && Math.abs(v - t[i - 1] - dt) > 0.25 * dt)) throw new Error('La primera columna debe ser el tiempo, en segundos y con paso constante.');
  return { ...r, dt, n: t.length, dur: t[t.length - 1] - t[0], t: t.map((v) => v - t[0]) };
}

const media = (x, a = 0, b = x.length) => { let s = 0; for (let i = a; i < b; i++) s += x[i]; return s / Math.max(1, b - a); };
export function correlacion(x, y, a = 0, b = Math.min(x.length, y.length)) {
  const mx = media(x, a, b), my = media(y, a, b); let sx = 0, sy = 0, p = 0;
  for (let i = a; i < b; i++) { const u = x[i] - mx, v = y[i] - my; sx += u * u; sy += v * v; p += u * v; }
  return sx > 0 && sy > 0 ? p / Math.sqrt(sx * sy) : 0;
}
const eficaz = (x) => { const m = media(x); return Math.sqrt(media(x.map((v) => (v - m) ** 2))); };
const suave = (x, k = 4) => x.map((_, i) => media(x, Math.max(0, i - k), Math.min(x.length, i + k + 1)));
export const pico = (x, a = 0, b = x.length) => { let k = a; for (let i = a; i < b; i++) if (Math.abs(x[i]) > Math.abs(x[k])) k = i; return { v: Math.abs(x[k]), i: k }; };

/** Quita el valor en reposo: la media del primer segundo. */
export function sinReposo(x, dt) { const m = media(x, 0, Math.max(1, Math.min(x.length, Math.round(1 / dt)))); return x.map((v) => v - m); }

/** Compara cada columna con la segunda derivada del desplazamiento de la mesa (mm): dice cuál es su aceleración, en qué unidad y con qué signo. */
export function parecidoMesa(cols, mesa, dt, aMM = 1) {
  const x = cols[mesa], d = x.map((_, i) => (i && i < x.length - 1 ? (x[i + 1] - 2 * x[i] + x[i - 1]) * aMM / 1000 / dt / dt : 0));
  const s = suave(d);
  return cols.map((c, j) => {
    if (j === 0 || j === mesa) return null;
    const q = suave(c), r = correlacion(s, q), k = eficaz(s) / (eficaz(q) || Infinity);
    return { r, u: k > Math.sqrt(G) ? 'g' : 'm/s²' };
  });
}

/** Respuesta relativa del techo y aceleración de la mesa, listas para comparar. c: columnas y unidades elegidas */
export function preparar(R, c) {
  const L = { mm: 1, cm: 10, m: 1000 }[c.ul], A = c.ua === 'g' ? 1 : 1 / G;
  const mesa = sinReposo(R.cols[c.mesa], R.dt), techo = sinReposo(R.cols[c.techo], R.dt), sg = c.inv ? -1 : 1;
  return {
    rel: techo.map((v, i) => (sg * v - mesa[i]) * L), ag: sinReposo(R.cols[c.ag], R.dt).map((v) => v * A),
    at: c.at ? sinReposo(R.cols[c.at], R.dt).map((v) => v * A) : null,
  };
}
/** Comparación entre los instantes a y b (índices). */
export function comparar(teo, med, dt, a, b) {
  const p = pico(teo, a, b), q = pico(med, a, b);
  return { teo: p.v, tteo: p.i * dt, med: q.v, tmed: q.i * dt, dif: q.v ? 100 * (p.v - q.v) / q.v : null, r: correlacion(teo, med, a, b) };
}

/** Vibración forzada: frecuencia y transmisibilidad, o frecuencia, amplitud de la mesa y amplitud del techo. */
export function leerForzada(txt) {
  const r = leerColumnas(txt), n = r.cols.length;
  if (!n) return { pts: [], malas: r.malas };
  if (n < 2) throw new Error('Cada fila necesita dos o tres números: frecuencia, amplitud de la mesa y amplitud del techo.');
  const pts = r.cols[0].map((f, i) => ({ f, tr: n === 2 ? r.cols[1][i] : Math.abs(r.cols[2][i] / r.cols[1][i]) })).filter((p) => p.f > 0 && Number.isFinite(p.tr)).sort((a, b) => a.f - b.f);
  return { pts, malas: r.malas + r.cols[0].length - pts.length };
}
/** Pico de la curva medida y amortiguamiento por ancho de banda, (fb − fa)/(2f). */
export function anchoBanda(pts, fmax = Infinity) {
  const P = pts.filter((p) => p.f <= fmax);
  if (P.length < 3) return null;
  let k = 0; P.forEach((p, i) => { if (p.tr > P[k].tr) k = i; });
  const c = P[k].tr / Math.SQRT2;
  const cruce = (s) => { for (let i = k; P[i + s]; i += s) if (P[i + s].tr <= c) { const a = P[i], b = P[i + s]; return a.f + (b.f - a.f) * (a.tr - c) / (a.tr - b.tr); } return null; };
  const fa = cruce(-1), fb = cruce(1);
  return { f: P[k].f, tr: P[k].tr, fa, fb, xi: fa && fb ? (fb - fa) / (2 * P[k].f) : null };
}
/** ξ por decremento logarítmico entre dos picos separados n ciclos. */
export function decremento(a, b, n) { if (!(a > b && b > 0 && n > 0)) return null; const d = Math.log(a / b) / n; return d / Math.sqrt(4 * Math.PI ** 2 + d * d); }
