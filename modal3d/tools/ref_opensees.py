#!/usr/bin/env python
"""Compara el motor de App Modal 3D con OpenSees (pip install openseespy numpy).

Guarda desplazamientos y periodos de OpenSees en tests/ref/, que usa tests/test_ref.lua.
Uso: python tools/ref_opensees.py [caso ...]      (desde modal3d/)
Modela cada caso de tests/casos.lua en OpenSees con las mismas propiedades y compara
desplazamientos de cada caso de carga y periodos.
"""
import json
import math
import os
import subprocess
import sys

import numpy as np
import openseespy.opensees as o

LUA = os.environ.get("LUA", "lua5.1")
CASOS = ["edificio", "edificio_l", "muros", "portico", "armadura", "parrilla", "muro", "nave", "torre"]
FUERA = {"3D": [], "XZ": [1, 3, 5], "XY": [0, 1, 5]}


def armar(d, c):
    o.wipe()
    o.model("basic", "-ndm", 3, "-ndf", 6)
    nd = d["nudos"]
    rot = [False] * len(nd)
    for b in d["barras"]:
        if not b["cer"]:
            for q, r in (("i", "ri"), ("j", "rj")):
                rot[b[q] - 1] = True
    for l in d["laminas"]:
        for n in l["n"]:
            rot[n - 1] = True
    for k, n in enumerate(nd):
        if n["usado"]:
            o.node(k + 1, n["x"], n["y"], n["z"])
            f = list(n["ap"])
            for g in FUERA[d["tipo"]]:
                f[g] = 1
            if not rot[k]:
                f[3:] = [1, 1, 1]
            o.fix(k + 1, *f)
            if n["m"] > 0:
                o.mass(k + 1, *([n["m"]] * 2 + [1e-12] * 4 if d["tipo"] != "XY" else [1e-12] * 2 + [n["m"]] + [1e-12] * 3))
    for k, q in enumerate(d["dia"]):
        t = 100000 + k
        o.node(t, q["x"], q["y"], q["z"])
        o.fix(t, 0, 0, 1, 1, 1, 0)
        o.mass(t, q["M"], q["M"], 1e-12, 1e-12, 1e-12, q["I"])
        o.rigidDiaphragm(3, t, *q["nudos"])
    o.timeSeries("Constant", 1)
    o.pattern("Plain", 1, 1)
    for k, b in enumerate(d["barras"]):
        e, R = k + 1, b["R"]
        i, j = nd[b["i"] - 1], nd[b["j"] - 1]
        if b["cer"]:
            o.uniaxialMaterial("Elastic", 10 + e, b["E"])
            o.element("Truss", e, b["i"], b["j"], b["A"], 10 + e)
            continue
        # vecxz = -eje 3? local z de OpenSees = x cruz (vecxz cruz x). Con vecxz = eje 3: z = 3, y = 3 x 1 = 2
        v = R[2]
        off = [b["bi"] * R[0][q] for q in range(3)] + [-b["bj"] * R[0][q] for q in range(3)]
        o.geomTransf("Linear", e, *v, "-jntOffset", *off)
        rel = [0, 0]
        cod = (1 if b["ri"] else 0) + (2 if b["rj"] else 0)
        args = ["ElasticTimoshenkoBeam", e, b["i"], b["j"], b["E"], b["G"], b["A"], b["J"], b["I2"], b["I3"], b.get("As2"), b.get("As3"), e]
        if "As2" not in b:  # el Timoshenko de OpenSees no admite rotulas ni brazos: ese caso va sin cortante
            args = ["elasticBeamColumn", e, b["i"], b["j"], b["A"], b["E"], b["G"], b["J"], b["I2"], b["I3"], e,
                    *(["-releasez", cod, "-releasey", cod] if cod else [])]
        o.element(*args)
    for k, l in enumerate(d["laminas"]):
        o.section("ElasticMembranePlateSection", 5000 + k, l["E"], l["nu"], l["t"], 0.0)
        o.element("ShellMITC4", 5000 + k, *l["n"], 5000 + k)
    if c is None:
        return
    for k, f in enumerate(d["F"][c]):
        if any(f):
            o.load(k + 1, *f)
    # cargas de barra: como nodales equivalentes calculadas aparte (integracion fina independiente)
    for k, b in enumerate(d["barras"]):
        for q in b["c"][c]:
            carga(d, k + 1, b, q)


def carga(d, e, b, q):
    """Reparte la carga en muchas puntuales para eleLoad beamPoint (independiente de la app)."""
    nd = d["nudos"]
    i, j = nd[b["i"] - 1], nd[b["j"] - 1]
    Lt = math.dist((i["x"], i["y"], i["z"]), (j["x"], j["y"], j["z"]))
    L = Lt - b["bi"] - b["bj"]
    R = np.array(b["R"])
    pts = []
    if q["t"] == "w":
        n = 40
        for s in range(n):
            x = q["a"] + (q["b"] - q["a"]) * (s + 0.5) / n
            r = (x - q["a"]) / (q["b"] - q["a"])
            w = np.array(q["q1"]) * (1 - r) + np.array(q["q2"]) * r
            pts.append((x, w * (q["b"] - q["a"]) / n, None))
    elif q["t"] == "P":
        pts.append((q["a"], np.array(q["p"]), None))
    else:  # momento = par de puntuales cercanas
        h = 1e-3
        m = np.array(q["m"])
        # M3 = par en 2; M2 = par en 3
        pts.append((q["a"] + h, np.array([0, m[2], -m[1]]) / (2 * h), None))
        pts.append((q["a"] - h, -np.array([0, m[2], -m[1]]) / (2 * h), None))
    # fuerzas de empotramiento de una viga de Timoshenko resuelta por flexibilidad
    f = np.zeros(12)
    for x, p, _ in pts:
        f += empotrado(b, L, x, p)
    # liberaciones
    if b["ri"] or b["rj"] or b["cer"]:
        f = liberar(b, L, f, pts)
    T = np.eye(12)
    T[1, 5], T[2, 4], T[7, 11], T[8, 10] = b["bi"], -b["bi"], -b["bj"], b["bj"]
    f = T.T @ f
    G = np.zeros((12, 12))
    for z in range(4):
        G[3 * z:3 * z + 3, 3 * z:3 * z + 3] = R
    g = G.T @ f
    if b["cer"]:
        g[3:6] = 0
        g[9:] = 0
    o.load(b["i"], *g[:6])
    o.load(b["j"], *g[6:])


def flex(b, L):
    """Rigidez 12x12 por inversion de la flexibilidad del voladizo."""
    E, G = b["E"], b["G"]
    As2, As3 = (1e15, 1e15) if "As2" not in b else (b["As2"], b["As3"])
    F = np.zeros((6, 6))
    F[0, 0] = L / (E * b["A"])
    F[3, 3] = L / (G * b["J"])
    F[1, 1] = L ** 3 / (3 * E * b["I3"]) + L / (G * As2)
    F[1, 5] = F[5, 1] = L ** 2 / (2 * E * b["I3"])
    F[5, 5] = L / (E * b["I3"])
    F[2, 2] = L ** 3 / (3 * E * b["I2"]) + L / (G * As3)
    F[2, 4] = F[4, 2] = -L ** 2 / (2 * E * b["I2"])
    F[4, 4] = L / (E * b["I2"])
    return F


def equil(L):
    H = np.zeros((6, 6))  # fuerzas en i que equilibran las de j
    H[:3, :3] = -np.eye(3)
    H[3:, 3:] = -np.eye(3)
    H[5, 1] = -L
    H[4, 2] = L
    return H


def empotrado(b, L, a, p):
    """Cargas nodales equivalentes (= - reacciones de empotramiento) de p en a."""
    Fa, F, H = flex(b, a), flex(b, L), equil(L - a)
    q = np.array([p[0], p[1], p[2], 0, 0, 0.0])
    da = Fa @ q                       # voladizo hasta a
    d = da.copy()                     # traslado rigido hasta L
    d[1] += da[5] * (L - a)
    d[2] -= da[4] * (L - a)
    rj = -np.linalg.solve(F, d)       # reaccion en j
    ri = equil(L) @ rj + equil(a) @ q
    return -np.concatenate([ri, rj])


def liberar(b, L, f, pts):
    F = np.linalg.inv(flex(b, L))
    H = equil(L)
    K = np.zeros((12, 12))
    K[6:, 6:] = F
    K[:6, 6:] = H @ F
    K[6:, :6] = K[:6, 6:].T
    K[:6, :6] = H @ F @ H.T
    lib = ([4, 5] if b["ri"] else []) + ([10, 11] if b["rj"] else [])
    if b["cer"]:
        lib = [4, 5, 10, 11]
    k = [x for x in range(12) if x not in lib]
    g = f.copy()
    g[k] = f[k] - K[np.ix_(k, lib)] @ np.linalg.solve(K[np.ix_(lib, lib)], f[lib])
    g[lib] = 0
    return g


def main():
    mal = 0
    os.makedirs("tests/ref", exist_ok=True)
    for caso in sys.argv[1:] or CASOS:
        d = json.loads(subprocess.run([LUA, "tests/volcar.lua", caso], capture_output=True, text=True, check=True).stdout)
        peor, ref = 0, []
        nc = len(d["U"])
        for c in range(nc):
            armar(d, c)
            o.constraints("Transformation")
            o.numberer("RCM")
            o.system("UmfPack")
            o.test("NormUnbalance", 1e-6, 5)
            o.algorithm("Linear")
            o.integrator("LoadControl", 1.0)
            o.analysis("Static")
            if o.analyze(1) != 0:
                print(caso, "OpenSees no resolvio")
                mal += 1
                continue
            U = np.array([[o.nodeDisp(k + 1, g + 1) for g in range(3)] if n["usado"] else [0] * 3 for k, n in enumerate(d["nudos"])])
            ref.append([[float(f"{x:.7g}") for x in f] for f in U])
            V = np.array(d["U"][c])[:, :3]
            peor = max(peor, abs(U - V).max() / max(abs(U).max(), 1e-12))
        armar(d, None)
        o.constraints("Transformation")
        o.numberer("RCM")
        o.system("UmfPack")
        nm = min(len(d["T"]), 6)
        # con pocas masas (diafragmas) Arpack no arranca: solucion completa
        lam = o.eigen("-fullGenLapack", nm) if d["dia"] else o.eigen("-genBandArpack", nm)
        T = np.array([2 * math.pi / math.sqrt(x) for x in lam])
        dT = abs(T - np.array(d["T"][:nm])) / T
        with open(f"tests/ref/{caso}.json", "w") as fh:
            json.dump({"U": ref, "T": [float(f"{x:.8g}") for x in T]}, fh, separators=(",", ":"))
        print(f"{caso:11s} ec={d['n']:4d} costo={d['costo']:8.0f} despl {peor:.1e}  periodos {dT.max():.1e}  T1={T[0]:.4f} "
              f"{d['metodo']} sturm={d.get('sturm')} t={d['t'][0]:.2f}+{d['t'][1]:.2f}s")
        print("   T app", [round(x, 5) for x in d["T"]], "\n   T OS ", [round(x, 5) for x in T])
    return mal


if __name__ == "__main__":
    sys.exit(main())
