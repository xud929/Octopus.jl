# Coupled 6D optics study and targeted neighbour audit

On 2026-12-25 the owner selected all four sections of the downloaded
coupled-optics plan, authorized a push after a passing full gate, and
asked to preserve the pending Float32 handoff. The starting point was
`9a5441b6`. The study adds an opt-in global assignment and corrects the
transverse tie diagnostic. It leaves the sequential default in place.

## Guide for a paper

| Question | Derivation and measured result | Reusable evidence |
|---|---|---|
| How should a local label be chosen? | [Signed-area assignment](../theory/coupled_6d_assignment.md) | [Four rules, scores and permutations](../../validation/reference/coupled_6d/assignments.tsv) |
| Can a map determine dispersion at a resonance? | [Degeneracy](../theory/coupled_6d_degeneracy.md) | [Splittings](../../validation/reference/coupled_6d/thresholds.tsv), [two paths](../../validation/reference/coupled_6d/paths.tsv), [triple group](../../validation/reference/coupled_6d/triple.tsv) |
| Which plane continues from a weakly mixed reference? | [Ring and crossing](../theory/coupled_6d_continuation.md) | [Figure](../../validation/reference/coupled_6d/ring.pdf), [scan](../../validation/reference/coupled_6d/ring.tsv), [subspaces](../../validation/reference/coupled_6d/passage.tsv), [explicit selections](../../validation/reference/coupled_6d/continued_checks.tsv) |
| Which dispersion triples coexist? | [Joint sphere](../theory/coupled_6d_joint.md) | [Unitary checks](../../validation/reference/coupled_6d/joint.tsv), [singular limits](../../validation/reference/coupled_6d/limits.tsv) |

Use the [1,373 input maps](../../validation/reference/coupled_6d/maps.tsv)
by ID. Each row stores a 6 by 6 matrix as 36 comma-separated Float64
entries in Julia column order. The common limit, transverse control and
three-mode control have IDs `endpoint`, `transverse`, `triple`. The
[provenance](../../validation/reference/coupled_6d/provenance.txt) records
the base commit and the actual source digests, including the local edits,
Julia, BLAS, scaling and tolerances. The commit carrying this report
identifies the complete source. Avoid treating the base commit alone as
the implementation.

## Reproduction

Run at the repository root with the tracked manifest. The measurements
used Julia 1.12.4 on Sapphire Rapids with OpenBLAS. The plot uses Python
3.11 and Matplotlib 3.7.2. The reference benchmarks read committed
tables, with no external machine code run or tables regenerated.

```sh
julia --project=. --threads=4 validation/twiss_coupled_study.jl
python validation/plot_twiss_coupled.py
julia --project=. --threads=4 validation/twiss_dispersion_identities.jl
OPENBLAS_CORETYPE=Haswell julia -C haswell --project=. --threads=4 validation/twiss_dispersion_identities.jl
julia --project=. --threads=4 validation/twiss_madx_benchmark.jl
julia --project=. --threads=4 validation/twiss_ptc_benchmark.jl
julia --project=. --threads=4 validation/twiss_xsuite_benchmark.jl
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=["only=analysis_twiss"], julia_args=["--threads=4"])'
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(julia_args=["--threads=4"])'
```

The study writes `result/twiss_coupled/`. The identity script overwrites
its TSV on each run. The Haswell run used a separate copy of the driver
with the same source directory. The script runs used
`--compiled-modules=existing` while a suite was active. A publication
should report the normalized coordinates of each control, the choice
of longitudinal plane, the distinction between exact sets and
orientation envelopes, and the numerical grid size.

## Scope and evidence

This was a targeted post-feature review. Octopus maps are constructed in
canonical coordinates. The CPU analysis classifies their spectrum before
estimating dispersion and factoring the map into transverse and longitudinal
blocks. This pass covered the boundary between these operations, including
their receipts and use by the covariance and preferred-form accessors.
It excluded unrelated accelerator tracking kernels, a new GPU optics
implementation, full lattice-wide propagation and a public joint-set API.

The coordinator inspected the selected paths and their callers in the
following table, checked the identities in the four derivations, ran the
controls and made the changes. Two independent readers reviewed the
initial diff. Their [label report](audit_coupled_6d_2026_12_25_unit_reports/labels.md)
and [study report](audit_coupled_6d_2026_12_25_unit_reports/study.md)
are leads. Later changes to clustering, the small-phase calculation,
the reconstruction and the final study checks were reviewed directly.

| Property | Implementation and depth | Check |
|---|---|---|
| K12 signed labels and assignment | Changed branches of `src/analysis/dispersion_routes.jl:549–629,933–965,1812–1851` and `twiss_dispersion_analysis.jl:1284–1395` | Independent cofactor formula and all six scores in `validation/twiss_coupled_study.jl:65–116`. Explicit index, partner and tune in `test/suite/analysis_twiss.jl:7692` |
| Ordering and K9 | Frame assembly in `src/analysis/eigenmodes_4d.jl:379`, `canonical_separation.jl:467,682`, the covariance, normal-mode and preferred-form callers | Unequal emittances, known orthogonal normalizers and the small-area regression at ring sample 235 |
| Resolution and the D12 readout | Candidate comparisons in `src/analysis/mode_clusters.jl:1054`, threshold and construction in `degenerate_dispersion.jl:23–45,234,291–383`, T15 in `coupled_parameterizations.jl:270` | D5, D6 and D15–18 in `src/contracts/twiss_dispersion_identity.jl:409–630`, the 1,080 cases, 20 radial controls and two signed paths |
| Public option | Constructor, type and report in `src/analysis/twiss_dispersion_type.jl` and `twiss_dispersion_analysis.jl`, probe in `src/contracts/analysis_effectiveness.jl:487` | Moved physical dispersion and selected mode. The injected run that echoes the request but drops the choice fails. The suite and `validation/twiss_invariance_floor_census.jl` share coverage of the new testset |
| Continuation, joint readout | `validation/twiss_coupled_study.jl:194–395`, `src/elements/rf_cavity.jl:82–93`, `validation/plot_twiss_coupled.py` | Group projector, velocity-slip derivative, Hermitian support bounds, graph comparison, independent real plane, visual inspection of the PDF |

## Findings and corrections

1. On the unfixed tree a 45° roll with phases (0.73, 1.41, 0.27)
   gave margins 4.44e−16 transverse and 1 longitudinal. The assertion
   that the longitudinal selection had no tie failed. The two flags are
   now independent. The legacy label `tie` is their union. The selection's
   `tie` refers only to z.
2. L1 and L3 exposed two orders of the same modes. A witness in L1
   returned (0.81, 1.27, 0.37) for physical phases but (1.27, 0.81, 0.37)
   for dispersion. Now the assigned phases order the separated frame.
   A resolved partition uses individual areas consistently. Under the
   default this corrects the edge case where the combined area of a
   resolved multi-member cluster beat the largest single area. An
   unresolved group still competes as a group. The separated frame may
   now prefer Edwards–Teng form 2 under automatic presentation.
3. L2 was qualified by execution. At chord 2 the exactly repeated
   singleton split hit LAPACK's spectral-projector refusal before scoring.
   Global mode assignment now refuses incompatible forced or explicit
   splitting of numerically coincident groups by name. With automatic
   clustering, naming a repeated eigenvalue by index or tune leaves the
   group set intact and the individual choice uncertified.
4. At passage sample 3 the true doublet gap was 9.97e−14. Its finite
   chord was 0.0593, while the two candidates including the distant
   spectator had no condition estimate and were capped at 2. Merging
   a capped candidate first produced a false triple. The closest
   eligible pair now wins such a round. This also cleared the
   projector refusal at stretch 4, automatic scaling, declared error
   1e−12 and phase split 5e−11. The exact-set multiplier remains 10.
5. The extended native identity script exceeded the scaling tolerance
   on dense map 98. Its modal covariance discrepancy 6.70685e−12 against
   6.03140e−12 reproduced on the starting revision. The longitudinal
   sine now uses the determinant expression when better conditioned.
   A unit rotation at 1e−6 failed a beta error check of 1e−12 before
   the change. The identity multipliers and rejection guards are unchanged.
6. The ring's continued graph agreed with the projector while full
   reconstruction failed on 52 points. The
   [first results](../../validation/reference/coupled_6d/before_projection.tsv)
   show both measurements. The worst transverse residual at sample
   235 was 9.0511e−11 against 2.0375e−12. Always transporting the
   assigned vectors fixed that residual but failed symplecticity at
   a 1e−11 tune split and left 20 full reconstruction failures.
   The final method uses the independent frame first, transports the
   original modes on a missed reconstruction tolerance, and evaluates
   the physical residual on the input map. All 113 explicit selections
   pass. The criteria were unchanged.
7. S1–S3 corrected the explicit linear slip and its location, excluded
   failed verdicts from the added diagnostic controls, and made group
   history depend on observed membership. The group projector uses
   the full real Gram matrix. Rank one is excluded for the full momentum
   marginal of a definite doublet, as derived in the degeneracy note.

## Validation and limits

The native and Haswell-targeted identity runs each evaluated 58 identities
on 941 fixture runs with 28 expected diagnostics and zero silent ones.
The worst ratios to the unchanged acceptance limits were 0.620954
[native](../../validation/reference/coupled_6d/identities_native.tsv)
and 0.515681 [Haswell](../../validation/reference/coupled_6d/identities_haswell.tsv),
both on K7. Of 226 judged results, 39 had declared degradations.
The metadata sweep analyzed 19 kinds and refused seven for the documented
closed-orbit reason. Neither dense family skipped a map.

The benchmark scripts reported the following row counts with zero failures.
The programs' per-row tolerances remain in their committed headers. The
ratios below compare absolute or relative errors to the applicable limits.

| Benchmark | Reported rows | Worst ratio |
|---|---:|---:|
| MAD-X twiss 5.03.06 | 391 | 0.405032 |
| PTC ptc_twiss 5.03.06 | 257 | 0.594998 |
| Xsuite xtrack 0.112.0 | 1068 | 0.356764 |

The Xsuite digest includes recorded comparisons and convention witnesses.
The independent light external contract certified 705 rows. The default
identity contract certified 58 identities on 176 fixture runs. The analysis
option contract checked 20 probes, 34 receipts and 18 inactive entries,
including a change from longitudinal index 2 to 3 on its new fixture.
Configuration metadata validated and the regenerated registry snapshot
was unchanged. The public configuration effectiveness check reached CPU,
fused CUDA and CUDA PIC consumers on the RTX 4500 Ada.

The first targeted suite run stopped on 15 documentation and inventory
checks. The new assignment type, fields, function and constants are now
documented and the inventory pins include them. A subsequent interrupted
run returned signal 15 without a verdict. The later targeted run covered
the complete structural and Twiss files. The four-thread full gate result
and exact tree are in the commit message. The other suites omitted by
the targeted run are part of that gate.

The front end is a CPU optics analysis. This study makes no throughput
claim. The global search checks six scores, including the four ineligible
rows when the longitudinal choice is fixed. The separated frame can
require a second solve at small projected area. Neither solver throughput
nor long-term beam evolution was benchmarked. The numerical experiments
are manufactured controls and a synthetic ring. The joint ambiguity
derivation assumes one definite semisimple doublet. Transfer to an
indefinite or defective group, identity after losing the individual
plane, and graph slopes at zero area are outside that result.
