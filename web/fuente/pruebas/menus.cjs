// Comprueba que cada orden del motor de Modal 3D está en algún menú de la web, o en la lista de omitidas a propósito.
// Desde la raíz del repo (con motor.json ya armado): node web/fuente/pruebas/menus.cjs
const fs = require('fs');
const { execFileSync } = require('child_process');

const lua = `dofile("web/fuente/comun.lua")
local f = assert(io.open("web/modal3d/motor.json", "rb"))
local t = JSON.dec(f:read("*a")).lua; f:close()
assert(loadstring(t, "motor"))()
io.write("\\n@@", JSON.cod(API.menus()))`;
const M = JSON.parse(execFileSync('lua5.1', ['-e', lua], { encoding: 'utf8' }).split('\n@@')[1]);

// app.js sin sus importaciones: solo interesa la configuración que le pasa a la pantalla
let cfg;
const codigo = fs.readFileSync('web/modal3d/app.js', 'utf8').replace(/^import .*$/gm, '');
new Function('iniciar', 'conectarTablas', 'conectarMesa', codigo)((c) => { cfg = c; }, () => ({}), () => ({}));

const enMenu = new Set();
const ver = (o) => { if (o === '-') return; if (o.m) enMenu.add(o.m.join('|')); if (o.orden) enMenu.add(o.orden); (o.sub || []).forEach(ver); };
cfg.menus({ ancho: () => true }).forEach(([, L]) => L.forEach(ver));

const motor = Object.entries(M).flatMap(([g, L]) => L.map((it) => `${g}|${it}`));
const faltan = motor.filter((k) => !enMenu.has(k) && !cfg.omitidas[k]);
const sobran = [...enMenu, ...Object.keys(cfg.omitidas)].filter((k) => !motor.includes(k));
const iconos = cfg.iconos.flat().map((q) => q.o);
const ids = new Set();
const id = (o) => { if (o === '-') return; if (o.id) ids.add(o.id); (o.sub || []).forEach(id); };
cfg.menus({ ancho: () => true }).forEach(([, L]) => L.forEach(id));
const sinOrden = iconos.filter((q) => !ids.has(q));
if (faltan.length) console.log('En ningún menú:', faltan.join(', '));
if (sobran.length) console.log('No existen en el motor:', sobran.join(', '));
if (sinOrden.length) console.log('Iconos sin orden:', sinOrden.join(', '));
console.log(`menus: ${motor.length} órdenes del motor, ${Object.keys(cfg.omitidas).length} omitidas a propósito, ${faltan.length + sobran.length + sinOrden.length} mal`);
process.exit(faltan.length || sobran.length || sinOrden.length ? 1 : 0);
