// Pruebas de web/modal3d/mesa-datos.js con mediciones inventadas. Desde la raíz del repo: node web/fuente/pruebas/mesa.mjs
import assert from 'node:assert';
import { leerRegistro, leerColumnas, parecidoMesa, preparar, comparar, correlacion, leerForzada, anchoBanda, decremento } from '../../modal3d/mesa-datos.js';
const cerca = (a, b, t = 1e-6) => assert(Math.abs(a - b) <= t * Math.max(1, Math.abs(b)), `${a} no es ${b}`);
const dt = 0.01, n = 2000, w = 2 * Math.PI * 1.3, W = 2 * Math.PI * 5, t = Array.from({ length: n }, (_, i) => i * dt);
const sube = (x) => (x < 1 ? 0 : Math.min(1, x - 1)), mesa = t.map((x) => 8 * sube(x) * Math.sin(w * x)), rel = t.map((x) => 3 * sube(x) * Math.sin(W * x));
const ac = mesa.map((_, i) => (i && i < n - 1 ? (mesa[i + 1] - 2 * mesa[i] + mesa[i - 1]) / 1000 / dt / dt / 9.81 : 0));
const texto = (sep, dec) => ['X_Value\tlaser_0\tlaser_1\t"Untitled 1"\tUntitled'.replaceAll('\t', sep), ...t.map((x, i) => [x, mesa[i] + 40, -(mesa[i] + rel[i]) + 7, rel[i] / 10, ac[i] + 0.02].map((v) => v.toFixed(6).replace('.', dec)).join(sep))].join('\r\n');
for (const [s, d] of [['\t', '.'], [';', ','], [',', '.'], ['  ', '.'], ['\t', ',']]) {
  const R = leerRegistro(texto(s, d));
  assert.equal(R.n, n); assert.equal(R.cols.length, 5); cerca(R.dt, dt);
  if (s !== '  ') assert.equal(R.nombres[3], 'Untitled 1');
  const P = parecidoMesa(R.cols, 1, R.dt);
  assert(P[4].r > 0.99 && P[4].u === 'g' && P[3].r < 0.5, 'reconoce la aceleración de la mesa');
  assert.equal(parecidoMesa(R.cols.map((c, j) => (j === 4 ? c.map((v) => v * 9.81) : c)), 1, R.dt)[4].u, 'm/s²');
  assert(correlacion(R.cols[1], R.cols[2]) < -0.3, 'techo con el signo al revés');
  const D = preparar(R, { mesa: 1, techo: 2, ag: 4, at: 0, ul: 'mm', ua: 'g', inv: true }), C = comparar(rel, D.rel, dt, 0, n);
  cerca(C.r, 1, 1e-4); cerca(C.med, 3, 0.01); cerca(D.ag[700], ac[700], 1e-4);
}
assert.throws(() => leerRegistro('a b c\n1 2 3\n'), /tres columnas/);
assert.throws(() => leerRegistro(t.map((x) => `${Math.sin(x)}\t1\t2`).join('\n')), /tiempo/);
assert.equal(leerColumnas('1 2\n3 x\n5 6').malas, 1);
const xi = 0.03, tr = (b) => Math.sqrt((1 + (2 * xi * b) ** 2) / ((1 - b * b) ** 2 + (2 * xi * b) ** 2));
const F = leerForzada('f\tmesa\ttecho\n' + Array.from({ length: 400 }, (_, i) => 3 + i * 0.01).map((f) => `${f}\t2\t${2 * tr(f / 5)}`).join('\n')), B = anchoBanda(F.pts);
cerca(B.f, 5, 0.01); cerca(B.xi, xi, 0.001);
assert.equal(leerForzada('').pts.length, 0); assert.equal(leerForzada('2 1.5\n3 4').pts[1].tr, 4); assert.throws(() => leerForzada('2\n3'));
cerca(decremento(1, Math.exp(-2 * Math.PI * 0.02 * 5 / Math.sqrt(1 - 0.0004)), 5), 0.02, 1e-9); assert.equal(decremento(1, 2, 3), null);
console.log('mesa-datos: todo bien');
