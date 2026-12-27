# U1. Charge and clipping in a fixed-point CUDA deposit

## Scope and method

I read `src/tasks/strongstrong/spectral_cuda.jl` lines 524–680 and
937–976 at 0e66dad0, the full historical `diagnostics_2026_12_27_evidence/probe.jl`
and the full candidate `trajectory_2026_12_27_evidence/integer.jl`.
I also checked the floor guard in `spectral.jl` 18–19, the clipped
weight in `spectral_cuda.jl` 49–53, the warning at 373–381 and callers
at 797–835, 844–933 and 977–983. Lines 890–894 have separate floating
deposits for luminosity. Both field directions use two source planes.
The snapshot for the second direction precedes the first kick.

I ran the [CPU control](../trajectory_2026_12_27_evidence/charge.jl)
and [injections](../trajectory_2026_12_27_evidence/inject.sh)
from the repository root with Julia 1.12.4, four threads and CUDA
hidden. The control loads the candidate with serial addition and
a simulated 32-lane reduction. I did not execute GPU code, a field
transform or task tracking. Device compilation, timing, transforms
and whole trajectories fall outside this CPU check.

```bash
F=docs/history/trajectory_2026_12_27_evidence
julia --startup-file=no --threads=4 "$F/charge.jl"
bash "$F/inject.sh"
```

## Leads for the coordinator

### LEAD U1-1 [Minor, confidence high] docs/history/trajectory_2026_12_27_evidence/integer.jl:14
Claim: A repeated interior source can bias total charge despite zero clipping.
Mechanism: Nearest rounding of four independent weights need not preserve their sum. The clipping path reads the original floating weights.
Repro: Run `charge.jl` above, lines 120–141. For 170,667 coincident Float64 sources at normalized coordinates (1 + 2⁻⁴⁷, 2 + 2/257), the grid loses 170,667 integer units. After decoding, the mass error is −2.4344899429706857e−9 in particle units. The previous dropped charge of two is unchanged.

### LEAD U1-2 [Minor, confidence high] docs/history/trajectory_2026_12_27_evidence/integer.jl:5
Claim: A change in source count can change deposited charge at a node with unchanged contributors.
Mechanism: Increasing the plane count from 511 to 512 halves the scale. A weight of 2⁻⁵⁵ then rounds to zero at a tie.
Repro: Run `charge.jl` above, lines 149–162. A particle added at (4,4) changes the decoded charge at (2,2) from 1.4183099139586375e−14 to zero before field normalization.

## Range proof and checks

For a nonempty plane of n sources, let m = max(4,n) and
S = 2^leading_zeros(UInt64(m)). Then 2⁶³ ≤ mS < 2⁶⁴.
Only retained corners reach integer conversion. Rejected indices
cannot address any node, and for a retained corner each rounded
factor lies in [0,1]. A given source contributes at most S to each
node once. Thus nS fits, including all intermediate unsigned sums.
At n ≥ 4 a fully occupied single bin exceeds signed range.

Given k contributors to a bin, rounding to nearest changes the
sum of their computed weights by at most k/(2S) before decoding.
The grid-wide sum of absolute changes is at most 2n/S. For a bin
holding Q units, the final cast adds at most uQ/S, with u = 2⁻²⁴
or 2⁻⁵³. Binary rescaling is exact here. The bound excludes geometry,
stencil formation, transforms, clipping and any later turn. At
Y = 4 the first probe above attained the single-node bound
1.2126619708396902e−9 while total mass stayed exact.

In each precision, 48 exact dyadic comparisons used direct integer
hat functions at every node across gathered, indexed and reversed
input, including an empty slice and reuse across shrinking counts.
The two rejection controls each deposited 2.75 and increased the
loss accumulator from 2 to 7.25. Ninety count boundaries through
the Int32 limit passed arithmetic checks and 15 coincident-source
planes passed deposition checks. The four injections failed their
respective assertions for a wrong index, stale loss partials,
signed decoding and truncation.
