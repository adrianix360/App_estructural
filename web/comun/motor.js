// motor.js - Carga el intérprete de Lua y el motor de una app. llamar(nombre, ...args) devuelve el valor o lanza Error(mensaje).
import { Lua } from './lua51.js';

const lienzo = document.createElement('canvas').getContext('2d');
const anchos = new Map();
export function medir(s, tam, negrita) {
  const k = `${negrita ? 'b' : ''}${s}`;
  let a = anchos.get(k);
  if (a === undefined) {
    lienzo.font = `${negrita ? 600 : 400} 100px "Fira Sans", sans-serif`;
    a = lienzo.measureText(s).width / 100;
    if (anchos.size > 5000) anchos.clear();
    anchos.set(k, a);
  }
  return a * tam;
}

export async function cargarMotor(url) {
  const [r] = await Promise.all([fetch(url), document.fonts ? document.fonts.load('400 16px "Fira Sans"').catch(() => 0) : 0]);
  if (!r.ok) throw new Error('No se pudo descargar el motor de cálculo');
  const { lua: codigo } = await r.json();
  const lua = await Lua.create();
  lua.ctx.MEDIR = medir;
  await lua.doString(codigo);
  const f = lua.ctx.LLAMAR;
  return (nombre, ...args) => {
    while (args.length && args[args.length - 1] === undefined) args.pop();
    const o = {};
    args.forEach((a, i) => { if (a !== undefined && a !== null) o[i + 1] = a; });
    o.n = args.length;
    const v = JSON.parse(f(nombre, JSON.stringify(o)));
    if ('mal' in v) throw new Error(v.mal);
    return v.ok;
  };
}
