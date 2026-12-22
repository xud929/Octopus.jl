import xtrack as xt, xobjects as xo, xpart as xp
import numpy as np
from math import sqrt, pi, cos
print(xt.__version__, xo.__version__, xp.__version__)
m, e = 938272081.3, 2.5e9
p = sqrt((e-m)*(e+m))
f, phase, v = 1.3e9, 0.23, 7e7
z1 = np.array([0., .003, -.009])
part=xt.Particles(mass0=m, q0=1., p0c=p, zeta=z1*p/e, px=.003, py=-.004)
xt.Cavity(frequency=f, voltage=v, phase=pi/2-phase).track(part)
gain = v*np.cos(2*pi*f/299792458*z1+phase)
assert np.allclose(part.energy, e+gain, rtol=2e-15,atol=0)
print('gain errors (eV)',part.energy-e-gain)
en=e+v*cos(phase)
pn=sqrt((en-m)*(en+m))
xt.ReferenceEnergyIncrease(Delta_p0c=pn-p).track(part)
print('tau error (m)',part.zeta/part.beta0-z1, 'px error',part.px-.003*p/pn)
assert np.allclose(part.zeta/part.beta0,z1, rtol=2e-15,atol=0)
assert np.allclose(part.px,.003*p/pn,rtol=2e-15,atol=0)
