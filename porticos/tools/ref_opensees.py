#!/usr/bin/env python
"""Compara el motor de App Porticos con OpenSees (pip install openseespy numpy).

Uso: python tools/ref_opensees.py [caso ...]      (desde porticos/)
Cada barra se modela en OpenSees con 40 elementos, las cargas repartidas como puntuales en sus nudos, los extremos
liberados con zeroLength y los apoyos inclinados con un resorte muy rigido en su direccion. Guarda los
desplazamientos de OpenSees en tests/ref/ (los usa tests/test_ref.lua) e imprime la mayor diferencia.
"""
import json
import math
import os
import subprocess
import sys

import numpy as np
import openseespy.opensees as o

LUA = os.environ.get("LUA", "lua5.1")
CASOS = ["portico", "portico_cortante", "viga", "armadura", "nave", "mixto", "ejercicio", "semirrigido"]
NE, GRANDE = 40, 1e10


def armar(d, w):
    o.wipe()
    o.model("basic", "-ndm", 2, "-ndf", 3)
    nd = d["nudos"]
    con = [False] * len(nd)
    for b in d["barras"]:
        libres = {g for g, k in b["lib"] if k == 0}
        con[b["i"] - 1] |= 3 not in libres
        con[b["j"] - 1] |= 6 not in libres
    for r in d["res"]:
        if r["kg"] > 0:
            con[r["i"] - 1] = con[r["j"] - 1] = True
    tag = [100000]

    def nuevo():
        tag[0] += 1
        return tag[0]

    def resorte(a, b, ks, t):
        ks = [(k, g) for g, k in enumerate(ks, 1) if k > 0]
        if not ks:
            return
        ms = []
        for k, _ in ks:
            m = nuevo()
            o.uniaxialMaterial("Elastic", m, k)
            ms.append(m)
        o.element("zeroLength", nuevo(), a, b, "-mat", *ms, "-dir", *[{1: 1, 2: 2, 3: 3}[g] for _, g in ks],
                  "-orient", math.cos(t), math.sin(t), 0, -math.sin(t), math.cos(t), 0)

    def tierra(n, x, y):
        t = nuevo()
        o.node(t, x, y)
        o.fix(t, 1, 1, 1)
        return t

    o.timeSeries("Constant", 1)
    o.pattern("Plain", 1, 1)
    for k, n in enumerate(nd):
        o.node(k + 1, n["x"], n["y"])
    for k, n in enumerate(nd):
        a = w["as"][k]
        if n["ang"] == 0:
            f = list(n["ap"])
            if not con[k] and n["kr"][2] == 0:
                f[2] = 1
            pres = [bool(f[g]) and a[g] != 0 for g in range(3)]
            o.fix(k + 1, *[0 if pres[g] else f[g] for g in range(3)])
            for g in range(3):
                if pres[g]:
                    o.sp(k + 1, g + 1, a[g])
        else:
            assert not any(a)
            resorte(tierra(k, n["x"], n["y"]), k + 1, [GRANDE * v for v in n["ap"]], math.radians(n["ang"]))
            if not con[k]:
                o.fix(k + 1, 0, 0, 1)
        if any(n["kr"]):
            resorte(tierra(k, n["x"], n["y"]), k + 1, n["kr"], math.radians(n["ka"]))
    for r in d["res"]:                       # resorte entre nudos: armadura de longitud finita o dos zeroLength
        a, b = nd[r["i"] - 1], nd[r["j"] - 1]
        m = nuevo()
        L = math.dist((a["x"], a["y"]), (b["x"], b["y"]))
        o.uniaxialMaterial("Elastic", m, r["kx"] * L)
        o.element("Truss", nuevo(), r["i"], r["j"], 1.0, m)
        assert r["ky"] == 0 and r["kg"] == 0
    F = {}
    for k, b in enumerate(d["barras"]):
        a, c = nd[b["i"] - 1], nd[b["j"] - 1]
        L = math.dist((a["x"], a["y"]), (c["x"], c["y"]))
        cx, sx = (c["x"] - a["x"]) / L, (c["y"] - a["y"]) / L
        t = math.atan2(sx, cx)
        lib = dict((int(g), v) for g, v in b["lib"])
        # extremos: nudo -> (brazo) -> extremo -> (zeroLength) -> primer nudo interior
        x0, x1 = b["bi"], L - b["bj"]

        def extremo(n, x, g0):
            e = n
            if (b["bi"] if g0 == 0 else b["bj"]) > 0:
                e = nuevo()
                o.node(e, a["x"] + cx * x, a["y"] + sx * x)
                o.rigidLink("beam", n, e)
            g = {q - g0: v for q, v in lib.items() if g0 < q <= g0 + 3}
            if not g:
                return e
            f = nuevo()
            o.node(f, a["x"] + cx * x, a["y"] + sx * x)
            resorte(e, f, [g.get(q, GRANDE) for q in (1, 2, 3)], t)
            return f

        # puntos de corte: cargas puntuales y malla
        car = w["carga"][k]
        pts = {round(x0 + (x1 - x0) * i / NE, 9) for i in range(NE + 1)}
        pts |= {round(q[0], 9) for q in car if len(car) < 20 and x0 < q[0] < x1}
        pts = sorted(pts)
        ns = [extremo(b["i"], x0, 0)]
        for x in pts[1:-1]:
            m = nuevo()
            o.node(m, a["x"] + cx * x, a["y"] + sx * x)
            ns.append(m)
        ns.append(extremo(b["j"], x1, 3))
        gt = nuevo()
        o.geomTransf("Linear", gt)
        eles = []
        for i in range(len(ns) - 1):
            e = nuevo()
            if b["GA"] > 0:
                o.element("ElasticTimoshenkoBeam", e, ns[i], ns[i + 1], 1.0, b["GA"], b["EA"], b["EI"], 1.0, gt)
            else:
                o.element("elasticBeamColumn", e, ns[i], ns[i + 1], b["EA"], 1.0, b["EI"], gt)
            eles.append(e)
        for q in car:                        # cada franja se lleva al extremo de su elemento por estatica local
            x = min(max(q[0], 0), L)
            fx, fy = q[1] * cx - q[2] * sx, q[1] * sx + q[2] * cx
            if x <= x0 and x0 > 0:
                F.setdefault(b["i"], np.zeros(3))
                F[b["i"]] += [fx, fy, q[3] + q[2] * x]
                continue
            i = max(0, min(len(pts) - 2, int(np.searchsorted(pts, x) - 1)))
            l = pts[i + 1] - pts[i]
            z = min(max((x - pts[i]) / l, 0), 1)
            # cubicas de Hermite
            N = [1 - 3 * z**2 + 2 * z**3, l * (z - 2 * z**2 + z**3), 3 * z**2 - 2 * z**3, l * (z**3 - z**2)]
            dN = [(6 * z**2 - 6 * z) / l, 1 - 4 * z + 3 * z**2, (6 * z - 6 * z**2) / l, 3 * z**2 - 2 * z]
            if b["GA"] > 0:
                N = [1 - z, 0, z, 0]
            v = [N[h] * q[2] + dN[h] * q[3] for h in range(4)]
            for m, ax, ve, mo in ((ns[i], (1 - z) * q[1], v[0], v[1]), (ns[i + 1], z * q[1], v[2], v[3])):
                F.setdefault(m, np.zeros(3))
                F[m] += [ax * cx - ve * sx, ax * sx + ve * cx, mo]
        for kt, ts, ti in w["T"]:            # temperatura: fuerzas iniciales autoequilibradas en cada elemento
            if kt == k + 1:
                n0, m0 = b["EA"] * b["al"] * (ts + ti) / 2, b["EI"] * b["al"] * (ti - ts) / b["h"]
                for m, s in ((ns[0], -1), (ns[-1], 1)):
                    F.setdefault(m, np.zeros(3))
                    F[m] += [s * n0 * cx, s * n0 * sx, s * m0]
    for k, f in enumerate(w["fn"]):
        if any(f):
            F.setdefault(k + 1, np.zeros(3))
            F[k + 1] += f
    for n, f in F.items():
        o.load(n, *[float(v) for v in f])
    o.constraints("Transformation")
    o.numberer("RCM")
    o.system("UmfPack")
    o.algorithm("Linear")
    o.integrator("LoadControl", 1.0)
    o.analysis("Static")
    assert o.analyze(1) == 0
    return [[o.nodeDisp(k + 1, g + 1) for g in range(3)] for k in range(len(nd))], con


def main():
    mal = 0
    for caso in sys.argv[1:] or CASOS:
        d = json.loads(subprocess.check_output([LUA, "tests/volcar.lua", caso]))
        ref = []
        for c, w in enumerate(d["casos"]):
            u, con = armar(d, w)
            U, V = np.array(u), np.array(w["u"])
            for k in range(len(con)):
                if not con[k]:
                    U[k, 2] = V[k, 2] = 0
            e = [np.abs(U[:, g] - V[:, g]).max() / max(np.abs(U[:, g]).max(), 1e-9) for g in (slice(0, 2), 2)]
            mal += max(e) > 2e-4
            print(f"{caso:18s} caso {c + 1}: umax {np.abs(U[:, :2]).max():.6g}  dif u {e[0]:.1e}  dif giro {e[1]:.1e}")
            ref.append({"u": U.tolist(), "giro": con})
        with open(f"tests/ref/{caso}.json", "w") as fh:
            json.dump(ref, fh)
    return mal


if __name__ == "__main__":
    sys.exit(1 if main() else 0)
