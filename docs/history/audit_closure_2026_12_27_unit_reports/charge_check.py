"""Exact tensor hats vs CPU emulation of constant.jl. Python 3.11, standard library."""
from fractions import Fraction as F
from math import floor, isfinite
from random import Random
from struct import pack, unpack

S, B, N = 1 << 62, 1 << 31, (1 << 31) - 1
grid = [(i, j) for j in range(1, 8) for i in range(1, 8)]
u64 = F(1, 1 << 53)


def single(x):
    return unpack("f", pack("f", x))[0]


def candidate(X, Y, T):
    if not (-1e15 < X < 1e15 and -1e15 < Y < 1e15):
        return {}, 1.0
    i, j = floor(X), floor(Y)
    if not (0 <= i <= 7 and 0 <= j <= 7):
        return {}, 1.0
    u, v = X-i, Y-j
    a, b = min(u, 1-u), min(v, 1-v)
    x, y, t = (round(S*z) for z in (a, b, a*b))
    # Place the four values by offset from the nearest node.
    p, q = int(u > .5), int(v > .5)
    corners = {(p, q): S-x-y+t, (1-p, q): x-t, (p, 1-q): y-t, (1-p, 1-q): t}
    assert min(corners.values()) >= 0 and sum(corners.values()) == S
    assert sum(corners[1, k] for k in (0, 1)) == round(S*u)
    assert sum(corners[k, 1] for k in (0, 1)) == round(S*v)
    # Preserve original floating stencil for the clipping diagnostic.
    out = {}
    total = written = 0.
    for h, k in ((0, 0), (1, 0), (0, 1), (1, 1)):
        w = T(T(u if h else 1-u)*T(v if k else 1-v))
        total = T(total+w)
        if (i+h, j+k) in grid:
            out[i+h, j+k] = corners[h, k]
            written = T(written+w)
    return out, max(0., T(total-written))


def exact(X, Y):
    if not (isfinite(X) and isfinite(Y)):
        return {}
    # Full 7 x 7 reference, with no floor, quadrant choice or stencil logic.
    hx = [max(0, 1-abs(F(X)-i)) for i in range(1, 8)]
    hy = [max(0, 1-abs(F(Y)-j)) for j in range(1, 8)]
    return {(i, j): hx[i-1]*hy[j-1] for i, j in grid if hx[i-1] and hy[j-1]}


def decode(w, n, T):
    high, low = (w//B)*n, (w%B)*n
    assert 0 <= high < S and 0 <= low < S
    assert high*B+low == n*w
    out = T(float(high)/B+float(low)/S)
    truth = F(n*w, S)
    bound = (1+u64)**(1 if n <= 2**22 else 2)
    if T is single:
        bound *= (1+F(1, 2**24))
    assert abs(F(out)-truth) <= truth*(bound-1)
    return out


def check(T):
    name, e = ("Float32", 24) if T is single else ("Float64", 53)
    vals = list(map(T, (-float("inf"), float("inf"), float("nan"), 1e20, -1e15,
                        -2.25, -.5, 0, 2**-31, .25, .5, 1-2**(-e), 1, 1.125,
                        1.5, 2, 4.75, 6.875, 7, 7.75, 8, 12.5)))
    cases = [(x, y) for x in vals for y in vals]
    rng = Random(20261227)
    cases += [(T(9*rng.random()-.5), T(9*rng.random()-.5)) for _ in range(512)]
    worst_bin = worst_clip = F(0)
    for X, Y in cases:
        target = exact(X, Y)
        out, loss = candidate(X, Y, T)
        if not target:
            assert sum(out.values()) == 0 and loss == 1
        if sum(target.values()) == 1:
            assert sum(out.values()) == S and loss == 0
        for node in target.keys() | out.keys():
            err = abs(F(out.get(node, 0), S)-target.get(node, 0))
            worst_bin = max(worst_bin, err)
            assert err <= F(1, 2**56)+F(3, 2*S)
        worst_clip = max(worst_clip, abs(F(loss)-1+sum(target.values())))
    print(name, "pairs", len(cases), "max absolute bin, clip errors",
          float(worst_bin), float(worst_clip))
    # Exact U1 count-boundary witness for Float64, distinct representable
    # neighbours for Float32. The 512th source at (4,4) misses (2,2).
    k = 22 if T is single else 27
    X, Y = T(1+2**(-k)), T(1+2**(-k-1))
    old, _ = candidate(X, Y, T)
    new, _ = candidate(4., 4., T)
    charges = []
    for sources in ([old]*511, [old]*511+[new]):
        units = [d.get((2, 2), 0) for d in sources]
        hi, lo = sum(w//B for w in units), sum(w%B for w in units)
        charges.append(T(float(hi)/B+float(lo)/S))
    assert charges[0] == charges[1] == 511*exact(X, Y)[2, 2] > 0
    print(name, "(2,2) at 511 and 512", *charges)
    if T is float:
        original = [511*round(exact(X, Y)[2, 2]*2**b)/2**b for b in (55, 54)]
        assert original == [charges[0], 0]
        print(name, "prior changing scale", *original)
    # U1 interior bias witness. Float32 loses the offset before accumulation.
    X, Y = T(1+2**-47), T(2+2/257)
    out, loss = candidate(X, Y, T)
    assert sum(out.values()) == S and loss == 0
    print(name, "raw total error 0, decoded mass error",
          float(sum(F(decode(w, 170667, T)) for w in out.values())-170667))
    counts = sorted({n for h in range(32) for n in (2**h-1, 2**h, 2**h+1) if 1 <= n <= N})
    for n in counts:
        for w in (S, S-1, B-1, B, 1, 0, *out.values()):
            decode(w, n, T)
    print(name, "limb count checks", len(counts))


for kind in (single, float):
    check(kind)
for off in (0, 1):
    X, Y = off+2**-31, off+2**-32
    node = (off+1, off+1)
    out, loss = candidate(X, Y, float)
    truth = exact(X, Y)[node]
    assert truth == F(1, 2*S) and out[node] == 0
    print("Float64 node", node, "at 170667, true, fixed, clip per source",
          float(170667*truth), 0, loss)
X, Y = map(float.fromhex, ("0x1.06a49f8e7affbp+0", "0x1.1578703fc8f36p+0"))
w = candidate(X, Y, float)[0][2, 2]
decoded = decode(w, N, float)
ratio = abs(F(decoded)/F(w*N, S)-1)/u64
assert 1 < ratio < 2
print("Float64 largest count witness", N, "decode error in u64", float(ratio))
