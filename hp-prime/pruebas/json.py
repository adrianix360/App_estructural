# json.lua de las pruebas, con el lector propio de MicroPython: listas como tablas desde 1 y los null de un objeto se omiten.
import ujson

NULO = {}


def _t(x):
    if type(x) is list:
        return {i + 1: NULO if q is None else _t(q) for i, q in enumerate(x)}
    if type(x) is dict:
        return {k: _t(q) for k, q in x.items() if q is not None}
    return x


def decode(s, *_):
    return _t(ujson.loads(s))


def decode_file(p, *_):
    with open(p) as f:
        return decode(f.read())


MODULO = {"null": NULO, "decode": decode, "decode_file": decode_file}
