# U2. Eight-cell exact-dipole derivative

## Region and provenance

Reading unit U2 at `041e4dd45e5281adb12d81315f09f974c077c469`. The target
was the order-4, eight-cell combined-function reference at the origin, with
unit-length sectors of angle π/8 and alternating gradients ±0.75, each
followed by a 0.25 m drift. The hypothesis was that a systematic determinant
error enters within a single Float64 cell.

Read `docs/history/numerical_2026_12_26_evidence/gradient.jl` and
`src/analysis/one_turn_matrix.jl` in full. In `src/elements/lattice_magnets.jl`
read the coefficient and design formulas (27–61, 425–558, 718–739,
2198–2331), straight drift and sector substeps (694–698, 741–982), curved
potential and kick (1027–1161), zero-angle faces and fringe (1375–1596,
1712–1733, 1849–1935), substep dispatch and sequence (1937–2034), and
compile selections (3366–3508, 3912–3935). Consulted the row metric in
`src/analysis/symplectic_linear_algebra.jl` (91–120) and the lattice
Hamiltonian note (§§4.5, 5–5.2 and the order-4 composition in §7).

Executed on CPU, Julia 1.12.4 native, four Julia threads, ILP64 OpenBLAS
SapphireRapids with one thread. From the repository root, with `E` pointing
to the directory containing the new probe, the commands are

```bash
export OPENBLAS_NUM_THREADS=1
julia --project=. --threads=4 docs/history/numerical_2026_12_26_evidence/gradient.jl
julia --project=. --threads=4 "$E/ring_rounding.jl"
```

Both exited 0. The historical run reproduced the archived `gradient.tsv`
byte for byte. The probe reproduced all 18 full, power and analytic row
ratios. `ring_rounding.tsv` records its controls. The measurement uses the
original `:auto` reciprocal scaling and `_symplectic_defect` at unit row
ratio. Determinants are evaluated in 256 bits before the last conversion of
the matrix to Float64. The row check uses that Float64 matrix. These two
measurements can differ in their low digits.

### LEAD U2-1 [Moderate, confidence high] src/elements/lattice_magnets.jl:934
Claim: In the eight-step reference, rounding just the cosine multiplying horizontal momentum is sufficient to fail the symplectic row test.
Mechanism: The stored coefficient enters the momentum derivative directly at every sector substep. Both substep lengths have negative cosine rounding errors at eight steps, so their determinant errors accumulate across the ring.
Repro: `OPENBLAS_NUM_THREADS=1 julia --project=. --threads=4 "$E/ring_rounding.jl"` gives row ratios 1.43953333 for `full`, 1.27392330 for `momentum`, 0.00548698 for `other` and 0.20382773 for `wide_product` at `nst=8`.

At the origin, write `p` for horizontal momentum, `c = cos(hd)`,
`C = sin(hd)/h`, `a = C/(1+c)` and `b = h²C`. The sector body at lines
934 and 959 gives `p′ = cp p − b x`, `x′ = x + a(p′+p)`.
Thus `det = cp + ab`. With unrounded `a` and `b`, this equals
`1 + (cp − c)` because `h² C² = 1 − c²`. The linear kicks and straight
drifts are shears of determinant one. The zero-gap, zero-angle faces have
identity tangents. The analytic control uses the sector rotation directly,
and the probe checks its symplectic residual below `1e-65` at 256 bits.

`momentum` uses the compiled Float64 `cp` only for that product. The stored
cosines and C values matched the independently rounded 256-bit trigonometric
values. At eight steps the cosine errors are −3.357400807751079e−17 and
−5.2896757600029e−17, each acting 256 times. The determinant prediction
`[(1 + δc₁)(1 + δc₂)]^256 − 1 = −2.213651601344994e−14` agreed with the
composed determinant within `1e-65`. The full derivative had horizontal
`det − 1 = −2.5115141483015167e−14` and scaled row residual
2.5091040356528538e−14 against 1.7429982266097625e−14. In `other`,
rounding C, the denominator cosine and the product h² while retaining the
exact momentum cosine gave horizontal `det − 1 = +9.557533384833731e−18`.

## Controls and limits

The Float64 transverse replay reproduced the horizontal block entry for
entry in both one and eight cells at all six step counts. `wide_product`
changes only the product `p*c` in this replay, evaluating it with the
256-bit cosine and rounding the product once. The original vertical block
is retained. At eight steps the maximum horizontal entry error against the
analytic construction fell from 1.72283e−14 to 1.96724e−15. The single-cell
matrix raised to the eighth power in 256 bits went from 1.13379 to 0.73888
in row ratio. At 32 steps both cosine errors are positive. `momentum`
predicts 4.56035 against 4.89155 measured, and `wide_product` gives 0.03822.

This isolates a sufficient contribution. Residual arithmetic rounding
remains. No alternative production algorithm was validated. The failed
reference retains its unavailable tune. CUDA, suites, other CPU targets,
off-axis transport, timing and proposed changes were outside this unit.
