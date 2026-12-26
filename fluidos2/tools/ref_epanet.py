#!/usr/bin/env python
"""Referencia independiente: resuelve con EPANET 2.2 (paquete wntr) redes iguales a las de los ejemplos y otras más.

Uso: python tools/ref_epanet.py > tests/ref/epanet.lua      (requiere wntr)
EPANET usa Swamee-Jain en lugar de Colebrook, y 10.667 en Hazen-Williams; por eso se compara con esas leyes.
"""
import os
import tempfile

import wntr

os.chdir(tempfile.mkdtemp())


def red(nom, ley, tanques, nudos, tubos, bombas=(), valvulas=(), nu=None):
    """tanques {n: H}; nudos {n: (z, q)}; tubos {k: (i, j, L, D, rug, K, cv)}"""
    wn = wntr.network.WaterNetworkModel()
    o = wn.options.hydraulic
    o.headloss = ley
    o.accuracy = 1e-8
    o.trials = 500
    if nu:
        o.viscosity = nu / 1.022e-6          # EPANET: viscosidad relativa a 1.1e-5 ft2/s
    for n, h in tanques.items():
        wn.add_reservoir(n, base_head=h)
    for n, (z, q) in nudos.items():
        wn.add_junction(n, base_demand=q, elevation=z)
    for k, (i, j, L, D, r, K, cv) in tubos.items():
        wn.add_pipe(k, i, j, length=L, diameter=D, roughness=r, minor_loss=K, initial_status="CV" if cv else "OPEN", check_valve=cv)
    for k, (i, j, tipo, par) in enumerate(bombas):
        if tipo == "HEAD":
            wn.add_curve("C%d" % k, "HEAD", par)
            wn.add_pump("B%d" % k, i, j, "HEAD", "C%d" % k)
        else:
            wn.add_pump("B%d" % k, i, j, "POWER", par)
    for k, (i, j, D, tipo, K, val) in enumerate(valvulas):
        wn.add_valve("V%d" % k, i, j, D, tipo, K, val)
    r = wntr.sim.EpanetSimulator(wn).run_sim()
    Q, H = r.link["flowrate"].iloc[0], r.node["head"].iloc[0]
    print('["%s"] = { Q = { %s }, H = { %s } },' % (
        nom, ", ".join('["%s"] = %.7f' % (k, Q[k]) for k in wn.link_name_list),
        ", ".join('["%s"] = %.5f' % (n, H[n]) for n in wn.node_name_list)))


print("-- GENERADO por tools/ref_epanet.py (EPANET 2.2). Q en m3/s, H en m.")
print("return {")
red("mallas", "H-W", {"A": 60},
    {"1": (20, 0), "2": (18, .03), "3": (16, .025), "4": (17, .02), "5": (15, .035), "6": (14, .02)},
    {"1": ("A", "1", 300, .4, 130, 0, False), "2": ("1", "2", 400, .3, 130, 0, False), "3": ("2", "3", 400, .2, 130, 0, False),
     "4": ("1", "4", 350, .25, 130, 0, False), "5": ("2", "5", 350, .2, 130, 0, False), "6": ("3", "6", 350, .15, 130, 0, False),
     "7": ("4", "5", 400, .2, 130, 0, False), "8": ("5", "6", 400, .15, 130, 0, False)})
red("dos_tanques", "D-W", {"A": 120, "B": 100}, {"n": (90, 0)},
    {"1": ("A", "n", 425, .25, .00015, 6.65, False), "2": ("n", "B", 425, .25, .00015, 6.65, False)})
red("bomba", "D-W", {"A": 10, "B": 42}, {"1": (11, 0), "2": (11, .01)},
    {"1": ("A", "1", 12, .25, .00015, 3.4, False), "2": ("2", "B", 900, .25, .00015, 4.76, False)},
    bombas=[("1", "2", "HEAD", [(0.06, 45)])])
red("potencia", "D-W", {"A": 10, "B": 42}, {"1": (11, 0), "2": (11, 0)},
    {"1": ("A", "1", 12, .25, .00015, 3.4, False), "2": ("2", "B", 900, .25, .00015, 4.76, False)},
    bombas=[("1", "2", "POWER", 30000.0)])
red("reductora", "H-W", {"A": 150}, {"1": (80, 0), "2": (80, 0), "3": (75, .02), "4": (70, .015)},
    {"1": ("A", "1", 800, .2, 130, 0, False), "2": ("2", "3", 600, .2, 130, 0, False), "3": ("3", "4", 200, .15, 130, 0, False)},
    valvulas=[("1", "2", .2, "PRV", 0, 30.0)])
red("caudal", "H-W", {"A": 100, "B": 80}, {"1": (50, .01), "2": (50, .005)},
    {"1": ("A", "1", 500, .2, 120, 0, False), "2": ("2", "B", 500, .2, 120, 0, False)},
    valvulas=[("1", "2", .2, "FCV", 0, .02)])
red("retencion", "H-W", {"A": 100, "B": 90, "C": 60}, {"1": (50, .01)},
    {"1": ("A", "1", 500, .2, 120, 0, False), "2": ("B", "1", 500, .2, 120, 0, True), "3": ("1", "C", 900, .15, 120, 0, False)})
print("}")
