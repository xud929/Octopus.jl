# U1 Gaussian reference and transition audit

CPU reading unit, 2026-12-28. Line references use the opening tree
`375cab07`. The lead auditor owns fixes, cross-backend checks and decisions.

## Coverage and reproduction

I read `src/elements/strong_beam.jl:1630–2320` for the drift, principal
field, covariance and blend chain, `validation/near_round_gaussian_transition.jl`
and `docs/theory/near_round_bassetti_erskine_switch.md` in full. I checked
the BigFloat normalization against `src/constants/Constants.jl:29–32`,
`src/math/SpecialMath.jl:74–136`, `ext/OctopusForwardDiffRules.jl:17–35`,
the moment test at `test/suite/elements_tracking.jl:6664`, and the reference
floors in `docs/design/rounding_simplification.md:229–235`. I read the earlier
Unit W force and wide-beam probes for their scales. I ran the CPU probes below
with Julia 1.12.4, one thread, one OpenBLAS thread, a private first depot,
no visible CUDA device and ForwardDiff 1.5.1. GPU, suite gates, multi-turn
maps and solver consumers belong to the main study.

Run from the project root. Set `P` to the directory containing the probes and
`AD` to a scratch Julia project containing the test dependency ForwardDiff.

```bash
export JULIA_LOAD_PATH="@:$AD:@stdlib" OPENBLAS_NUM_THREADS=1 CUDA_VISIBLE_DEVICES=""
for probe in reference_constants dual moments gaussian_accuracy guard switch_refined
do
    julia --project=. -t1 "$P/$probe.jl"
done
for arm in none mid inner_edge outer_edge
do
    OCTOPUS_NEAR_ROUND_DEFECT="$arm" julia --project=. -t1 -L "$P/load.jl" validation/near_round_gaussian_transition.jl
    echo "$arm $?"
done
```

The measurement files use the same basenames except for `reference_constants.jl`
(`constants_before.csv`, `constants.csv`), `dual.jl` (`dual_negative.txt`,
`dual_after.txt`) and `gaussian_accuracy.jl` (`accuracy.csv`). The first constants
run omitted the redundant widened-control column and checked the widened
values against the measured ones within 1e−49. `injection.txt` keeps the
validation verdicts and measured errors. Standard Float32/64 grid checks
started on the opening kernel. The root and moment controls include the
lead auditor's subsequent edits. The last injection and the guard and dense
checks ran during those edits. The CPU hardware branches kept their constants
and term counts. These are targeted checks, without gate authority.

## Leads

### LEAD U1-1 [Major, confidence high] src/elements/strong_beam.jl:2182
Claim: The opening 256- and 512-bit reference can agree to displayed precision while the principal response errs by 0.0650 at adjacent Float64 beam sizes.
Mechanism: Widening the Float64 normalization multiplies the kick by a slightly wrong factor. The response at lines 1804–1805 divides that residual by the variance difference. A small relative kick error need not remain small in the covariance derivative.
Repro: Run `reference_constants.jl`. With `s1=nextfloat(1.0)`, `s2=1`, `x=0.75`, `y=0.5`, the opening first response is −0.541240722778149 against −0.606275636788013 from the integral. The error with only √π evaluated in BigFloat is 4.32e−17. With both roots formed at working precision it is 3.98e−43, at the integral truncation scale. At η about 0.0003 the old response error is 4.82e−14.

### LEAD U1-2 [Moderate, confidence high] src/elements/strong_beam.jl:2179
Claim: Selecting high-precision roots by exact type equality on the intermediate corrected tree leaves a BigFloat dual's value 0.0650 away from the scalar response.
Mechanism: A dual carrying a BigFloat does not have type BigFloat. The same primal must select the same constants.
Repro: Run `dual.jl` at that intermediate edit. Its 1e−40 BigFloat tolerance fails while Float64 agrees. With the subsequent primal-type selection both deltas are zero and the same probe exits 0.

### LEAD U1-3 [Minor, confidence high] src/elements/strong_beam.jl:1997
Claim: The original 25-term sum leaves absolute error 6.94e−20 at q=2 for M3, far above 256-bit rounding.
Mechanism: For 0≤q≤2 the omitted alternating tail is bounded by its first term, 2^25/(25! (j+26)) ≤ 7.46e−20 for 3≤j≤11. The blend term multiplies this small residual by additional powers of η.
Repro: Run `moments.jl`. The positive expansion Mj=exp(−q) j! Σ q^k/(j+k+1)! in 1024 bits checks the legacy 25 and a 200-term series. With the lead auditor's precision-based count the maximum observed error on q≤2 is 5.49e−78 at 256 bits and 5.72e−155 at 512. The separate recurrence above 2 reaches 3.09e−74 and 3.51e−152 just outside the crossover.

For the blend residual at lines 2089–2115 I independently expanded the
integrand by differentiating its generating function. The coefficients of
the η powers of the density obey n b_n = Σ k a_k b_(n−k), where a_k is the
coefficient in its logarithm. This reproduces U4 through U6 without copying
the moment combinations. Their absolute coefficient sums are bounded by
16, 26 and 42 when |d|≤q≤2, by the triangle inequality in theory §7.1.
With |w′|≤3.75/η_outer the 25-term truncation alone contributes at most
1.20e−74 or 1.90e−132 to |w′ ΔU| at 256 or 512 bits. This term cannot
explain U1-1. Those bounds exclude arithmetic error and higher powers of η.

## Independent field check

`gaussian_ref.jl` integrates derivatives of the original semi-infinite
potential after t=v exp(u) on −98≤u≤98. The half-step comparison uses
h=0.14 and 0.07 in 256 bits. Before changing variable, set
a=λ1+t, b=λ2+t and ρ=exp(−(x²/a+y²/b)/2)/√(ab). The integrands of Kx and
Uxx are xρ/a and (x²/a−1)ρ/a. Exchange the axes for y. Uxy has integrand
xyρ/(ab) and L/D has its negative. Differentiating ρ under the integral
gives 2U_λi=U_ii. All inputs are widened from the tested precision.
In mean-variance units the left tail is suppressed by exp(−98) even with
the factor 1/(B√(AB)), where A=λ1/v and B=λ2/v≥0.000199 on this grid.
The right tail decays at least as exp(−u). For 3,531 Float64 and 3,530
Float32 points, refinement changes no natural component by more than
3.60e−29. Independent round fields and exact origin gradients at 117
points per precision differ by at most 6.64e−38. The probe refuses
discrepancies ≥1e−22 and ≥1e−32 respectively.

`gaussian_gl.jl` uses 16 or 24 Legendre nodes and weights computed at
256 bits and rounded once. For a=1+ηz and b=1−ηz let X=x/√v and Y=y/√v.
The finite potential is −log(v)+Σw(ρ−1)/z with
ρ=exp(−z(X²/a+Y²/b)/2)/√(ab). Its force, spatial Hessian, covariance
responses and rotation term are derivatives of this same sum. In particular
vU_v=−1+Σwρ(X²/a+Y²/b)/2 and
U_η=Σwρz(2η/(ab)+X²/a²−Y²/b²)/2. The exact heat identity cannot simply
replace the finite sum's covariance derivative. The longitudinal test uses
(λ′1,λ′2,A′12)=v(0.06,−0.04,0.03) in the principal frame, giving
v(6P1−4P2−6L/D)/400 at unit strength by lines 1781–1785.

The grid in `gaussian_accuracy.jl` includes both axes, the origin, the
near-axis switch, both blend edges, η=0.0003, neighbors of 0.2, both
sides of R=1 and R=3, 1 and 2 mm beams, flat beams and tails through R=16.
Standard spatial derivatives use ForwardDiff. Krel uses the two-component
force norm, with exact zero checked separately. P and H scale the maximum
absolute component by v. Inside η≤0.2 and R≤3 the maxima are below.

| Arithmetic | Points | Evaluator | Krel | P | H | Longitudinal term |
|---|---:|---|---:|---:|---:|---:|
| Float64 | 2193 | standard | 1.59e−12 | 2.35e−12 | 1.91e−12 | 5.17e−14 |
| Float64 | 2193 | GL16 | 4.96e−16 | 4.47e−16 | 4.53e−16 | 3.85e−18 |
| Float64 | 2193 | GL24 | 6.69e−16 | 4.32e−16 | 5.87e−16 | 5.58e−18 |
| Float32 | 2098 | standard | 4.81e−6 | 3.52e−6 | 2.66e−6 | 9.32e−8 |
| Float32 | 2098 | GL16 | 2.36e−7 | 2.25e−7 | 2.60e−7 | 2.37e−9 |
| Float32 | 2098 | GL24 | 2.98e−7 | 2.65e−7 | 3.45e−7 | 2.56e−9 |

At aspect ratio 100 the unguarded Float64 GL24 relative force error reaches
0.512. At 110 by 12 μm it reaches 2.77e−6. Even a near-round 2 mm beam at
η=0.005 reaches 2.13e−7 over the grid including tails. On Float32 in the
guarded deep core, R<0.1, GL16/24 reach 2.30e−7 and 2.49e−7 versus standard
2.04e−7. These are reasons to test restricted arithmetic separately.

`guard.jl` compares the limiting formulas at η=0.2 and R=3 in a common
gauge. Across both GL24 interfaces Float64 has maximum potential gap
1.35e−17 using rounded rule coefficients in high precision, force gap
6.66e−16 and response or rotation gap 1.27e−12. Normal derivatives from
ForwardDiff scaled by the boundary coordinate differ by up to 8.44e−16
and 9.32e−13. The corresponding Float32 results are 6.26e−9, 2.38e−7,
2.02e−6, 3.58e−7 and 2.78e−6. A hard guard has finite numerical gaps.
These sampled comparisons cannot establish exact C² continuity.

## Calibration and injection controls

`switch_refined.jl` compares the series, elliptic formula with radial
protection, and actual standard blend at 1,752,960 samples per precision,
including R through 16, an extra 129 core radii and neighboring inputs
around the radial switch and both |z|=1 seams. Screening uses the 96-node
rule in `screen.jl`, with refined nodes and compensated sums. Each winning
point of each metric for each η and arm is rechecked against the independent
log integral. This is a finite screen. It need not locate the exact supremum.

The standard Float64 relative-force peak is 2.69842e−12 near η=0.000314815,
leaving 7.41-fold margin to the current 2e−11 gate at
`validation/near_round_gaussian_transition.jl:562`. At the outer edge the
natural response error reaches 5.893e−12, an effective factor 6.96 against
the nominal 8 on this larger grid. The standard Float32 relative-force peak
is 6.842e−6. The original script's 96-node rule suffices on its own
domain. Extending its screening to R=16 biased some relative-force maxima
by up to 7.04e−14 against the refined winners. The largest standard Float64
screen-to-integral discrepancy across the three metrics on the refined
screen is below 2.20e−16.

The sampled crossover between series and elliptic maximum errors depends
on the quantity and scale. For these rows Kabs is √v times the force error
norm and Pabs is v times the two principal response error norm.

| Arithmetic | Krel crossover η | Kabs crossover η | Pabs crossover η |
|---|---|---|---|
| Float64 | 0.00120 to 0.00130 | 0.000750 to 0.0007871 | 0.000223 to 0.0002493 |
| Float32 | 0.0500 to 0.05991 | 0.04392 to 0.04793 | 0.01996 to 0.02996 |

At η=0.0003 the series and elliptic maxima respectively are 3.34e−15
and 2.38e−12 in relative force, 1.41e−15 and 7.08e−14 in natural force,
and 1.43e−11 and 6.27e−12 in natural response. The series retains force
accuracy farther out. Choosing those crossovers independently for the
two parts of a kick would discard the common potential and its blend
chain derivative at `src/elements/strong_beam.jl:2256–2265`.

The CPU validation script exits zero on the clean tree of the opening
kernel with relative force 1.415e−12 and 6D finite-difference residual
3.09e−10. The three 1.1× defects at
`validation/near_round_gaussian_transition.jl:471` each produce exit 1.
The mid-blend force error is 0.100000000000009, inner gap
0.100000131199243 and outer gap 0.100000000000102. The edge cases keep
the global sweep's force error unchanged. This supports retaining both
the existing force bound and the separate continuity gates. All four
runs skip both CUDA parity checks explicitly.
