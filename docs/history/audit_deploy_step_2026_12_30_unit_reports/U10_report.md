## U10 — Rectangular bend geometry and order

d24538fbf1954a6ab72061db1ad1d878

Base `0b058ae3a77ad6b3b620b82a01343c510ba45b1f` verified with `git rev-parse HEAD`. Unix interval 1798679401–1798679441 UTC.

**Coverage.** Read all 292 assigned lines using `nl -ba src/elements/lattice_magnets.jl | sed -n '2000,2055p;3410,3530p;3810,3924p'`. Read F5 in `docs/history/simplification_batch_s3_2026_12_12.md:44–54`. Executed independent Python binary64 arithmetic only.

**Clean checks.** No lead on the canonical bend.

- `src/elements/lattice_magnets.jl:3890–3922` sends both typed and untyped constructors through `SBendSpec`, folds the chord into `L`, adds half the angle to each face and preserves other keywords. `python3 -B -c 'from math import sin; h=.75; c=2*sin(h)/h; L=c*h/sin(h); print(c,L,1.5/L,h,h,h+.125,h-.25)'` gives `1.8177033600622243 2.0 0.75 0.75 0.75 0.875 0.5`. The final pair tests additional face angles.
- `src/elements/lattice_magnets.jl:3410–3418,3445–3476,3499–3526` transfers the drift-kick dipole to the first normal coefficient, zeroes `b0`, reads fringe and face settings and passes `L,nst,order` to route and design selection. The compiled magnet reaches `_warn_dk_large_step`. The numbered source command above shows one such call in these ranges.
- `src/elements/lattice_magnets.jl:2017–2050` uses `L/nst` in the generic split branch, with two half drifts per kick at order 2. `python3 -B -c 'print([(n,2/n) for n in (19,20,21,62)])'` gives `0.10526315789473684`, `0.1`, `0.09523809523809523`, `0.03225806451612903` m. F5 lines 46–53 describe 0.1 m as the probe-loss threshold for both maps. These step lengths alone cannot establish a warning.

### LEAD U10-1 [Minor, confidence med] src/elements/lattice_magnets.jl:3915

Claim: Outside the canonical hypothesis, a subnormal nonzero angle may turn a 0.625 m chord into a 1 m arc.
Mechanism: Multiplication by the smallest positive binary64 half-angle rounds the numerator to that same half-angle before division by its sine. The zero guard does not select the limiting value.
Repro: `python3 -B -c 'from math import sin; h=1e-323/2; c=.625; print(c*h/sin(h),c/(sin(h)/h))'` produced `1.0 0.625`. This measures the written arithmetic only. The Julia constructor remains unverified.

**Skipped.** The isolated reading assignment excluded Julia, GPU, remote work and source outside these ranges. No runtime configuration, specialized drift-kick dispatch, `_knob_arith` implementation, probe or warning decision, contract, suite or backend check was executed.
