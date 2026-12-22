"""Generate the independent T12 control with Xtrack 0.112.0.

XSUITE_ALLOW_KERNEL_COMPILATION=1 python validation/generate_programmed_ring.py result/ring.tsv
Uses CPU tracking and relative time. Compare the printed diagnostics and the TSV
against validation/reference/programmed_ring.tsv. A separate output is required.
The Julia suite checks all six coordinates at both stations. At the design
particle the energy error must be <= 16 float64 eps of the total energy.
"""
import csv
from math import cos, pi, sqrt
from pathlib import Path
import sys

import numpy as np
import xobjects as xo
import xpart as xp
import xtrack as xt


def momentum(energy, mass):
    return np.sqrt((energy - mass) * (energy + mass))


def generate():
    # Include a design particle and particles of opposite delay. The current
    # at the line boundary is measured immediately following station 2.
    x, px, y, py, z, delta = np.array([
        [0, 1.1e-3, -2.1e-3], [0, 2e-3, -1e-3],
        [0, -2e-4, 4e-4], [0, 3e-4, -5e-4],
        [0, 3e-3, -9e-3], [0, .005, -.007]])
    for q in [1, -1]:
        m, e = 938272089.43, 2.5e9
        p = momentum(e, m)
        pc = p * (1 + delta)
        zeta = p/e * z * np.hypot(pc, m)/pc
        beam = xt.Particles(mass0=m, q0=q, p0c=p, x=x.copy(), px=px.copy(),
                            y=y.copy(), py=py.copy(), zeta=zeta, delta=delta.copy())
        for n in range(3):
            for i, (v, f, phi) in enumerate([(7e7, 1.3e9, .25), (4e7, 4e8, -.375)], 1):
                if i == 2:
                    xt.Drift(length=1.25, model='exact').track(beam)
                # Xtrack reads |q0| sin(phase - k*zeta/beta0).
                xt.Cavity(voltage=q*v, frequency=f, phase=pi/2-phi).track(beam)
                e += q*v*cos(phi)
                target = sqrt((e-m)*(e+m))
                xt.ReferenceEnergyIncrease(Delta_p0c=target-p).track(beam)
                p = target
                assert np.all(beam.state == 1)
                assert abs(beam.energy[0]-e) <= 16*np.finfo(float).eps*e
                np.testing.assert_allclose(beam.p0c, target, rtol=2e-15, atol=0)
                # Use the particle beta after the kick, not the design beta.
                path = np.array(beam.zeta) * beam.rvv
                for j in range(len(x)):
                    yield (q, n, i, j, e, beam.x[j], beam.px[j], beam.y[j],
                           beam.py[j], path[j], beam.delta[j])


if __name__ == "__main__":
    print("xtrack", xt.__version__, "xpart", xp.__version__, "xobjects", xo.__version__,
          "numpy", np.__version__, "python", sys.version.split()[0])
    rows = list(generate())
    with Path(sys.argv[1]).open("x") as f:
        table = csv.writer(f, delimiter="\t", lineterminator="\n")
        table.writerow("charge turn station particle E0_eV x px y py z delta".split())
        table.writerows(rows)
    print("wrote", len(rows), "rows")
