"""Evaluate a candidate regime over the merged grids: the worst CPU-CUDA ulps of scale per precision of the
instances it covers (F32 coverage read with Float32's angle: 1.2f0 > 1.2), and every covered instance's survival."""
from anal2 import *
import sys, struct

def f32(x):
    return struct.unpack('f', struct.pack('f', x))[0]

def evaluate(o, M, D, P, Q, SF, grad=True, TS=None):
    rs = loadm(o)
    def cov(r, T):
        a = r['angle'] if T == 64 else f32(r['angle'])
        if abs(1 - r['kfac']) > M * (1 + 1e-9) or not (r['dp'] <= D): return False
        if grad and r['k1'] == 0 and (TS is None or r['ts'] <= TS): return False   # dipole-alone branch elsewhere
        if not grad and (r['k1'] != 0 or r['ts'] > TS): return False
        if grad:
            return a <= P and r['q'] <= Q and r['sf'] <= SF
        return True
    out = {}
    for T in (64, 32):
        s = [r for r in rs if cov(r, T)]
        k = 'w64' if T == 64 else 'w32'
        m = max(s, key=lambda r: r[k])
        out[T] = (len(s), m[k], fmt(m)[:70], sum(not r['alive'] for r in s))
    return out

if __name__ == '__main__':
    o = int(sys.argv[1]); M = float(sys.argv[2]); D = float(sys.argv[3]); P = float(sys.argv[4]); Q = float(sys.argv[5]); SF = float(sys.argv[6])
    TS = float(sys.argv[7]) if len(sys.argv) > 7 else None
    for T, v in evaluate(o, M, D, P, Q, SF, True, TS).items():
        print(f'order {o} M {M} D {D} P {P} Q {Q} SF {SF} TS {TS} | F{T}: n {v[0]} worst {v[1]} dead {v[3]} at {v[2]}')
    if TS is not None:
        for T, v in evaluate(o, 1.0, D, P, Q, SF, False, TS).items():
            print(f'   pure dipoles ts<={TS} any mismatch in window | F{T}: n {v[0]} worst {v[1]} dead {v[3]} at {v[2]}')
