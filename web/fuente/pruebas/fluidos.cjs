// fluidos.cjs - Prueba de la app Fluidos en el navegador, con la página servida en http://localhost:8000 (o la dirección que se pase).
// Uso: node web/fuente/pruebas/fluidos.cjs [dirección de web/] [dirección de una web/ anterior a la unión, para comparar cálculos]
const { chromium } = require('playwright');
const assert = require('assert');
const B = (process.argv[2] || 'http://localhost:8000/web/').replace(/\/?$/, '/'), VIEJA = process.argv[3];

const calcula = () => { const o = {}; for (const f of APP('inicio').fam) for (const m of f.mods) { const n = APP('modulo', m.id).ejemplos.length; for (let i = 1; i <= n; i++) { APP('ejemplo', m.id, i); o[m.id + '/' + i] = JSON.stringify([APP('calcular', m.id), APP('dibujo', m.id, 400, 224)]); } } return o; };
(async () => {
  const nav = await chromium.launch(), errores = [];
  const abre = async (ctx, url) => { const p = await ctx.newPage(); p.on('pageerror', (e) => errores.push(url + ': ' + e.message)); p.on('console', (m) => m.type() === 'error' && errores.push(url + ': ' + m.text())); await p.goto(url); return p; };
  const lista = (p) => p.waitForFunction(() => window.APP);

  // cada cálculo y cada ejemplo da un resultado
  let ctx = await nav.newContext({ viewport: { width: 1366, height: 900 } });
  let p = await abre(ctx, B + 'fluidos/'); await lista(p);
  const N = await p.evaluate(calcula), malos = Object.entries(N).filter(([, v]) => JSON.parse(v)[0].estado !== 'ok');
  assert.deepEqual(malos.map((x) => x[0]), []);
  console.log(Object.keys(N).length, 'ejemplos resueltos');
  if (VIEJA) for (const a of ['fluidos1', 'fluidos2']) {
    const q = await abre(ctx, VIEJA + a + '/'); await lista(q);
    const V = await q.evaluate(calcula), d = Object.keys(V).filter((k) => V[k] !== N[k]);
    console.log(a, Object.keys(V).length, 'ejemplos; distintos:', d.join() || 'ninguno');
  }
  await ctx.close();

  // portada: todo cálculo aparece una vez, el buscador encuentra redes y no hay repetidos
  ctx = await nav.newContext({ viewport: { width: 1366, height: 900 } });
  p = await abre(ctx, B + 'fluidos/'); await lista(p);
  const enlaces = await p.$$eval('.modulo-t', (L) => L.map((a) => a.getAttribute('href')));
  const ids = await p.evaluate(() => APP('inicio').fam.flatMap((f) => f.mods.map((m) => '#' + m.id)).filter((x) => x !== '#or1'));
  assert.deepEqual(enlaces.filter((x) => x[0] === '#').sort(), ids.sort());
  for (const [t, s] of [['red', 'Redes de tuberías'], ['venturi', 'Medidor Venturi'], ['vaciado', 'Vaciado de tanques'], ['tobera', 'Tobera y placa orificio']]) { await p.fill('input[type=search]', t); assert((await p.$$eval('.modulo-t strong', (L) => L.map((x) => x.textContent))).includes(s), t); }
  await p.goto(B + 'fluidos/#me1');
  assert.deepEqual((await p.$$eval('[data-clave="t"] option', (L) => L.map((x) => x.textContent))), ['Tobera', 'Orificio']);
  await ctx.close();

  // datos de las dos apps anteriores, enlaces viejos y archivos
  ctx = await nav.newContext({ viewport: { width: 1366, height: 900 } });
  p = await abre(ctx, B); 
  await p.evaluate(() => {
    localStorage.setItem('ingcivil-fluidos1', JSON.stringify({ d: { app: 'fluidos1', v: 1, datos: { BE3: { u: 'kn', uf: {}, c: { op: 1, D: 250, d: 100, h: 18 }, t: {} } } }, rec: ['BE3'] }));
    localStorage.setItem('ingcivil-fluidos2', JSON.stringify({ d: { app: 'fluidos2', v: 1, u: 1, d: { or1: { m: 1, h1: 4, h2: 1, d: 0.05, C: 0.61, Cv: 0.98, A: 4, B: 3, Q: 0, y: 1 }, me1: { t: 1, m: 1, D: 0.3, d: 0.15, C: 0, e: 1, h: 0.2, p: 20, Sm: 13.6, Q: 0.1, S: 1, k: 0.82 } } }, rec: ['or1'] }));
  });
  await p.goto(B + 'fluidos1/#BE3'); await p.waitForURL('**/fluidos/#BE3'); await lista(p);
  assert.equal(await p.inputValue('[data-clave="D"]'), '250');
  await p.goto(B + 'fluidos2/#or1'); await p.waitForURL('**/fluidos/#or1'); await lista(p);
  assert.equal(await p.inputValue('[data-clave="h1"]'), '4');
  await p.goto(B + 'fluidos/#me1'); await p.waitForSelector('[data-clave="t"]');
  assert.equal(await p.$eval('[data-clave="t"]', (s) => s.selectedOptions[0].textContent), 'Venturi');
  await p.goto(B + 'fluidos/#'); await p.waitForSelector('.temas');
  assert((await p.$$eval('.modulo-t', (L) => L.map((a) => a.getAttribute('href')))).includes('#or1'));
  await p.waitForTimeout(600);
  await p.reload(); await lista(p);
  const r = await p.evaluate(() => {
    const g = APP('guardar'), dice = (f) => { try { return f(); } catch (e) { return e.message; } };
    APP('abrir', { app: 'fluidos1', v: 1, datos: { FL1: { u: 'kn', uf: {}, c: {}, t: {} } } });
    const h = APP('guardar');
    return { app: g.app, D: g.partes.fluidos1.datos.BE3.c.D, h1: g.partes.fluidos2.d.or1.h1, FL1: !!h.partes.fluidos1.datos.FL1, sigue: h.partes.fluidos2.d.or1.h1, vuelta: dice(() => APP('abrir', JSON.parse(JSON.stringify(g)))), otra: dice(() => APP('abrir', { app: 'canales', d: {} })) };
  });
  assert.deepEqual(r, { app: 'fluidos', D: 250, h1: 4, FL1: true, sigue: 4, vuelta: true, otra: 'Este archivo no es de la App Fluidos.' });
  await ctx.close();

  // el título de la barra se abrevia a propósito: el nombre completo va debajo
  // pantalla: sin desbordes ni textos cortados en la portada, los temas y los 55 cálculos
  for (const w of [360, 390, 768, 1024, 1366, 1920]) {
    ctx = await nav.newContext({ viewport: { width: w, height: 850 } });
    p = await abre(ctx, B + 'fluidos/'); await lista(p);
    const revisa = () => p.evaluate(() => {
      const M = [], ancho = document.documentElement.clientWidth;
      if (document.documentElement.scrollWidth > ancho) M.push('desborda ' + document.documentElement.scrollWidth);
      for (const e of document.querySelectorAll('button, .modulo-t strong, .modulo-t span, h1, h2, .etq, .volver')) { if (!e.offsetParent) continue; if (e.scrollWidth > e.clientWidth + 1 && e.clientWidth && getComputedStyle(e).display !== 'inline') M.push('cortado: ' + e.textContent.slice(0, 40)); }
      const T = [...document.querySelectorAll('.temas button, .acciones .btn, .barra button')].filter((e) => e.offsetParent).map((e) => [e, e.getBoundingClientRect()]);
      for (let i = 0; i < T.length; i++) for (let j = i + 1; j < T.length; j++) { const a = T[i][1], b = T[j][1]; if (a.left < b.right - 1 && b.left < a.right - 1 && a.top < b.bottom - 1 && b.top < a.bottom - 1 && T[i][0].parentNode === T[j][0].parentNode) M.push('encimados: ' + T[i][0].textContent + ' / ' + T[j][0].textContent); }
      return M;
    });
    const malas = {}; let m = await revisa(); if (m.length) malas.portada = m;
    for (const id of ids) { await p.evaluate((x) => { location.hash = x; }, id); await p.waitForTimeout(45); m = await revisa(); if (m.length) malas[id] = m; }
    console.log(w, 'px:', Object.keys(malas).length ? JSON.stringify(malas) : 'bien');
    await ctx.close();
  }
  console.log(errores.length ? errores : 'sin errores en la consola');
  await nav.close();
  if (errores.length) process.exit(1);
})().catch((e) => { console.error(e); process.exit(1); });
