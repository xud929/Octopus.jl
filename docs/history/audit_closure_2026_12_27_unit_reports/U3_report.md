# U3. Exact sector diagnostic

I read the closure probes `sector.jl` and `device.jl`, the trajectory
probe `sector.jl` and its `sector_control.jl` in full. The comparison used
the Hamiltonian and exact sector in section 5 through 5.2 of
`docs/theory/lattice_hamiltonian_and_conventions.md`. The production reads
were targeted. I ran the first Python command below. The coordinator
owns Julia, CUDA and the fresh measurement checks.

## Tangent and numerical precision

With \(R=p_s-b_0(x+1/h)\), Hamilton's equations give
\(p_x'=hR\) and \(R'=-hp_x\). The independent rotation in
`sector_control.jl:16–26` has this sign, including for negative lengths.
The second derivative of the sector Hamiltonian at the design origin
where \(h=b_0\) gives
\(x'=p_x, p_x'=-h^2x+h p_z, y'=p_y, z'=-hx\).
The check below composes its analytic solution with opposite linear
gradient kicks, free drifts and an optional skew kick, using 85 decimal
digits. At the origin the zero-angle faces with zero fringe integrals have
identity tangent (`src/elements/lattice_magnets.jl:1558–1587,1849–1934`).
This analytic check concerns the origin only.

The signed order and lengths in the original probe at lines 78–107 and
the closure formation at lines 23–38 follow
`src/elements/lattice_magnets.jl:57–61,718–739,915–982,1997–2034,2209–2215`.
The residual from the stored cosine affects the momentum departure
only. Closure lines 81–114 recompute each perturbed design. The secants
distinguish differentiation at finite spacing from exact derivatives.
These do not test a dual implementation. The gain probe varies the body
kick scale at fixed faces. At the origin its true response is zero, so
the displaced points carry the sensitivity test.

### LEAD U3-1 [Moderate, confidence high] docs/history/closure_2026_12_27_evidence/sector.jl:140 (first draft)

Claim: The initial gain probe called a kick with incompatible numeric types.
Mechanism: A complex length met the real coefficient tuple through the original probe's line 77, while `_curved_kick` at `src/elements/lattice_magnets.jl:1141` requires one type. The coordinator revised the probe before measurement. I read the revised dispatch at closure lines 120–128, which gives the polynomial coefficients zero imaginary parts only for the gain check.
Repro: `rg -n 'function _curved_kick|_curved_kick\(elem.psi' src/elements/lattice_magnets.jl` gives one typed kernel and its direct caller. This is source evidence only. I did not run the discarded draft.

`one_turn_matrix` uses ComplexF64 and a Float64 point
(`src/analysis/one_turn_matrix.jl:98–101,291–299,435–473`). A Float32
matrix measured at the probe's own step is a diagnostic. The reciprocal
similarity returns Float64, and the optics defect uses Float64
(`src/analysis/symplectic_linear_algebra.jl:108–120,164–201,234–238`).
The native columns convert the scaled matrix back to T before the
64-epsilon check at `src/elements/linear6d.jl:310–319,335–391`.
A passing native ratio does not certify a Float64 optics result.
The GPU probe measures a single skewed tour kernel. It checks the entire
output digest repeatedly, and two points against the reference. It
does not measure general line compilation, a task or device derivatives.

## Independent comparison

From the root, with the archived unit report directory in `R`, run

```bash
python3 -B "$R/check_origins.py"
python3 -B "$R/check_origins.py" "$E"
```

The first command checks the original 24 pairs and recomputes every
4D and 6D ratio from the recorded residual and tolerance. Five maxima
increase. These are skewed origin and offset at one and two steps,
plus plain offset at two steps. Every 6D ratio decreases. Two 4D ratios
increase, the one-step skewed offset and two-step plain offset. For the
one-step skewed origin the 4D residual even increases from 7.293e−15
to 1.019e−14 as the worst-row allowance changes from 4.934e−14 to
1.203e−13. Comparing ratios alone would miss this distinction.

The second command takes the new CPU tables in `E`. It checks exact
agreement of the repeated Float64 ratios and peak errors with the
archived values, verifies the listed peak locations against the signed
error table, and compares the recorded reference entries on axis with
the analytic tangent rounded to Float64. Adding each reported signed
error to that tangent should land on a Float64 entry to within 1e−28,
allowing for the final Float64 conversion of errors below 1e−13.

## Second review of the collected CPU tables

I ran the second command above on the fresh tables. All repeated
Float64 ratios and peak errors matched. The analytic origin calculation
matched all 24 rounded peak entries including repeats. The largest
distance to the binary64 grid after adding a reported signed error was
5.80750e−30.

In all five regressions, the old peak entry either improved or stayed
fixed while another entry became the maximum. Three new peaks are
∂z/∂pz. The other two are ∂x/∂px and ∂x/∂pz. The two signed-step
corrections interact through the rounded composition. For instance,
at the skewed origin with two steps, the ∂z/∂pz error was +3.5504e−15
both originally and with negative steps alone, +1.7741e−15 with positive
steps alone and +7.1032e−15 with both (`attribution.tsv:10`). An additive
attribution would miss this reversal.

I also read `optics.jl` in full and compared all 48 of its rows to the
Float32 rows in `ring.tsv`. Every reference defect and refinement matched.
There are three measurements. The native test on a scaled and re-rounded
Float32 matrix passes all 24 corrected cases in each dimension. Widening
the same Float32 Jacobian for the optics test passes none. Recomputing
the Jacobian with public Float64 linearization on Float32 elements
(`optics.jl:13–27`, including a direct equality check with the unskewed
production line) also passes none in either arm. Even the smallest
corrected 4D and 6D ratios in that last test are 477.42 and 194744.38.
Thus the native improvement alone cannot justify the optics change.
