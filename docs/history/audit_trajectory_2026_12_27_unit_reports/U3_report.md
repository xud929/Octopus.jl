# U3 · Signed sector steps and coupled derivatives

On 0e66dad0 I tested whether a low symplecticity residual alone can
certify an off-axis sector calculation. I found no production defect in
the inspected substeps. An injected change of skew sign escaped the
symplecticity criterion in all 12 coupled checks. The independent
Jacobian comparison exposed each one.

## Reading and scope

I read `src/elements/lattice_magnets.jl` lines 27–61, 368–436,
700–982, 995–1161, 1849–1944, 1976–2034 and 2198–2331. The design
forms a cosine at the actual signed step length and rounds once from
256 bits for a compiled Float64 magnet. The two order-four steps
use different stored designs. The product in the momentum departure
at line 934 also affects the exit position and both path-length updates.
A second product at line 923 belongs to the rotated reference.
The linear replay alone cannot check those nonlinear dependencies.
I read the prior `diagnostics_2026_12_27_evidence/ring_rounding.jl`
and `numerical_2026_12_26_evidence/gradient.jl` in full, and checked
the defect rule in `src/analysis/symplectic_linear_algebra.jl` 19–120.

## Independent check

Run from the repository root with the [control](sector_control.jl)
beside this report, setting `U` to its directory.

```bash
CUDA_VISIBLE_DEVICES= OPENBLAS_NUM_THREADS=1 \
  JULIA_DEPOT_PATH="$(mktemp -d):$HOME/.julia:" \
  julia --project=. --startup-file=no --threads=4 "$U/sector_control.jl"
```

Julia 1.12.4 on CPU produced [36 rows](control.tsv). I widened the actual
Float64 inputs to 256 bits. For the Hamiltonian of section 5 in
`docs/theory/lattice_hamiltonian_and_conventions.md`, set
\(R=p_s-b_0(x+1/h)\). Then \(dp_s/ds=-h p_x+b_0 dx/ds\), so
\(dR/ds=-h p_x\) and \(dp_x/ds=hR\). Rotate the pair analytically,
recover \(x\) from \(R\), and integrate the angle by the two arcsines
(lines 13–26). This avoids the production chord and departure formulas.
I used centered differences in all six coordinates at increments
\(2^{-80}\) and \(2^{-90}\), and complex steps of 1e-30 for the
Float64 body. The maximum change on refinement was 2.29e-49 or less.
The largest absolute entry of the reference symplectic residual was
5.17e-50 or less. The reference check allows 1e-44 for truncation
and division noise. The tracking threshold stays at a row ratio of one.

For each of the six historical step counts I checked the origin and
the offset on line 12, each signed sector alone, then a positive step,
a thin skew kick of strength 1/16 and a negative step. The largest
absolute Jacobian entry error was 4.14e-16 or less and the largest
scaled row ratio 0.02783 or less. Maximum absolute discrepancies in
\((x,p_x,y,p_y,z,p_z)\) were bounded by
\((1.61,0.414,0.514,0.311,3.49,0)\times10^{-19}\)
in metres and normalized momenta. Reversing the sign of both skew
kick components preserves the gradient form. All 12 wrong maps met
the ratio limit, while a Jacobian entry moved by at least 0.12470
in each case (lines 58–63).

This check covers isolated body steps and a manufactured coupling.
It does not exercise fringe maps, whole-ring behavior, parameter
derivatives, Float32, CUDA or a tune.
