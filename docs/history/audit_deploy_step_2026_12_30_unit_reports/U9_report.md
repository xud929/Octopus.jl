## U9 — Rectangular bend warning verdict

bf0fa08c24b34d42adf45fc01259da06

Base `0b058ae3a77ad6b3b620b82a01343c510ba45b1f`, clean detached HEAD. UTC Unix interval `1798679377`–`1798679433`.

**Coverage.** Read `src/elements/lattice_magnets.jl:3022–3320` line by line. Compared the documented C3o rule with F5 in `docs/history/simplification_batch_s3_2026_12_12.md:44–54`. Ran read-only Python arithmetic and predicate checks. No defect leads in the assigned region.

**Clean checks**

- `src/elements/lattice_magnets.jl:3039–3053,3081–3083,3212–3239` applies 0.1 m to absolute x and y after a complete pass. Equality survives. Any nonfinite coordinate loses. For the historical 2 m, 1.5 rad, order-2 bend, `2/61` and `2/62` are 0.03278688524590164 and 0.03225806451612903 m. Neither is the transverse cutoff. F5’s 62 remains a tracking prediction for this review.
- `src/elements/lattice_magnets.jl:3252–3285` includes pass 30 and twin loss at exactly twice the probe loss pass. All 3,031 reachable pass pairs agreed with the ratio test. Of 2,130 warnings, a strict margin would miss 30 and excluding pass 30 would miss 42. A `(0,0)` return can mean the twin was never followed. The twin moves `kn[1]` into `b0` and cancels the judgment if their sum is zero.
- `src/elements/lattice_magnets.jl:3257–3263,3306–3320` rebuilds candidates in increasing order through 64 and stops at the first silent count. Synthetic first-silent cases `(start,first)` of `(1,62)`, `(61,62)`, `(63,64)`, `(64,65)` returned `62,62,64,None` via `next((n for n in range(start+1,65) if n>=first),None)`. This search alone does not demonstrate silence at all larger counts.
- `src/elements/lattice_magnets.jl:3177–3207` binds structured `nst`, `integrator_order`, `lost_pass`, `twin_pass` and `nst_needed` to the judged magnet and verdict. Ordinary warnings set `maxlog=1` with kind and magnet hash in the ID. Turn warnings use `maxlog=nothing` and a `_window` suffix. Recheck with `sed -n '3183,3207p' src/elements/lattice_magnets.jl`.

**Reproduction** for the predicate checks, using a Python transcription of the source. The three output lines were `34 0 4 4`, `3031 2130 30 42`, `0`. The first line counts cases and mismatches for the current, strict and old 1 m rules.

```sh
python3 -B - <<'PY'
from math import *
from itertools import product
steps=(nextafter(.1,0),.1,nextafter(.1,inf))
tests=[(i,sg*x,x>.1) for i,sg,x in product((0,2),(-1,1),steps)]
tests.extend((i,x,True) for i,x in product(range(6),(nan,inf,-inf)))
tests.extend((i,1.,False) for i in (1,3,4,5))
def errors(keep):
    def lost(v): return not(all(map(isfinite,v)) and keep(max(abs(v[0]),abs(v[2]))))
    return sum(lost([x if j==i else 0. for j in range(6)])!=r for i,x,r in tests)
p=[(0,0),*product(range(1,31),range(101))]
w=[(k,t) for k,t in p if k and (not t or t>=2*k)]
print(len(tests),errors(lambda d:d<=.1),errors(lambda d:d<.1),errors(lambda d:d<=1.))
print(len(p),len(w),sum(t==2*k for k,t in w),sum(k==30 for k,t in w))
print(sum(((k,t) in w)!=(k>0 and (t or 101)/k>=2) for k,t in p))
PY
```

**Unchecked.** The read-only assignment excluded Julia, GPU and external work. Actual tracking at 61–64, logger suppression, memo behavior, cross-file callers and suite gates remain with the coordinator.
