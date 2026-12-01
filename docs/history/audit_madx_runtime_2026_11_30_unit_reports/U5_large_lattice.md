# U5 — public execution of full translated lattices

## Scope and disposition

The runtime continuation began on November 29 and completed on November 30,
2026. Its design is in
[`large_lattice_execution.md`](../../design/large_lattice_execution.md).
It fixes public CPU `TrackingTask` execution and host `one_turn_matrix` /
`analyze` for the complete translated ESR and HSR. The finite element maps
are unchanged from the frozen November 29 U2 unit.

The implementation bounds tracking fusion and generated bookkeeping, keeps
small CPU tuples on their original path, and uses a private ordered host
plan above 128 operations. Native maps batch particles only when coordinate
storage is injective and independent, actual wrapper contents are eligible,
and element return types preserve intermediate precision. Other callables
and storage retain the particle-major scalar fold. Physical assemblies keep
their entrance/exit frame and reference-roll transformations. Task captures,
contexts, stochastic stream/particle IDs, loss records and update ownership
remain at their original boundaries.

Large tuple admission, composite construction/type derivation and compilation
binding use indexed erased host walks. Explicit noinline barriers prevent
compiler inlining from restoring whole-tuple boxing. Binding callbacks keep
serial order, shared ID references, count checks and runtime-only cavity
refusal. Small paths and the `nothing` loss-record identity are preserved.

The unit did not commit, push, run the full gate, or execute CUDA. The root
integrator owns the final combined active-CUDA gate and records its result
separately. Full-machine CUDA and multi-rank execution were not verified by
this CPU unit.

## Red controls and neighbour findings

- The initial public ESR probe translated 5,446 placements in 11.107 s and
  constructed its task in 2.693 s, then timed out after 420 s inside first
  execution: 1,178,194,067 allocations. A first downstream barrier still
  timed out with 1,282,613,969 allocations; bounding generated bookkeeping
  without bounding upstream captures also remained insufficient.
- Erasing every CPU admission introduced 1,520 B per warmed small admitted
  call (original zero). The final large-only selection restores exact
  allocation parity; the permanent suite pins zero admitted allocation and
  inferred concrete small captures.
- Weighted short tuple analysis had accepted a raw nested tuple previously
  rejected with `MethodError`. The executing red showed no exception; both
  long and weighted-short routes now preserve the existing rejection.
- Serial arbitrary callables originally observed particle-major side
  effects. A shared counter red produced `[16641,16770]` instead of
  `[8385,25026]`. The scalar fold restores the order, including inside a
  composite. A finite-Union `RefTilted` exposed value eligibility wrongly
  cached by type: `[16384,16512]` instead of `[8256,24640]`. Eligibility is
  checked on every actual value; only the type-based return proof is cached.
  The CompositeLine sibling did not fail numerically and remains pinned.
- Shared x/px storage produced 0 instead of .01 after a kicker/quadrupole.
  Gather views with repeated indices also failed the scalar reference.
  Disjoint strided views retain batching; aliased/gather/unknown storage
  retains the existing final-store semantics through the scalar fold.
- Opaque Any/abstract/Union wrapper fields had undercounted a large inner
  line. Four executing assertions failed; conservative type weighting and
  an actual execution receipt now enforce the bound. A separate small
  capture witness showed physics captured through `Ref{Any}` while its
  enclosing `PhysicsEntry` remained concrete. Both captures now share the
  selected bound, with inferred small identity retained.
- An eight-runtime scaling ladder confirmed three quadratic scans. At
  1,024 operations, task admission, composite flatness and common numeric
  type each allocated approximately 94.45 MB. All three now allocate
  196,672 B. Spec matrix allocation fell from 287,760,848 to 5,002,224 B;
  warmed execution fell from 99,953,752 to 5,700,824 B in that fixture.
  Hook/action scan suspects measured zero and were left unchanged.
- First-compilation binding still used tuple maps. At 256→512, flat survey
  allocation grew 7.25→28.40 MB and owned survey 6.26→24.33 MB; enabled-record
  aperture binding showed the same quadratic growth. The source tuple
  survey collector was a second quadratic walk. After correction, flat
  survey is 174,040→350,808 B and owned survey 341,624→683,768 B. Aperture
  binding is 113,304→230,168 B flat and 253,800→323,928 B owned. The former
  Base.map strategy fails exactly four permanent scaling assertions;
  corrected binding passes all 22 correctness/scaling assertions.

The independent U7 review is frozen separately. Two later confirmed
follow-ups—the explicit noinline predicate barrier and inherited owned-line
entry capture—and the binding continuation are covered by the final source
checks here and the parent integrator's final review disposition. No frozen
November 29 or U7 record was rewritten.

## Final public acceptance and measurements

All three public paths passed with 15 reference particles and actual four-worker elementwise receipts. ESR source and emitted Julia have 5,446 placements; HSR `hsr_02` has 4,705.

| Input | First execute: s / B | Warm execute: s / B | Warm matrix: s / B |
|---|---:|---:|---:|
| esr_000 source | 64.202865 / 5,127,387,480 | 0.121649 / 55,056,904 | 0.354917 / 39,660,688 |
| esr_000 emitted Julia | 0.683653 / 3,727,157,808 | 0.106545 / 54,722,936 | 0.131348 / 39,660,688 |
| hsr_02 source | 47.659907 / 3,253,307,392 | 0.119523 / 48,752,920 | 0.141073 / 29,648,832 |

Maximum coordinate residuals against PTC were `3.179496901493332e-13` (ESR) and `1.7628259962876314e-13` (HSR); Taylor residuals were `2.028954781962966e-11` and `6.483702463810914e-13`. Periodic tune cosines, physical beta/alpha and dispersion passed the primary comparator. Source/emitted ESR coordinates and matrices were bitwise equal.

Both real machines retain `:degraded` coasting status. The recorded closed-orbit max residual is `1.0604785870128686e-9` for ESR and `0.0012550537835776011` for HSR, with actual action `:warned`; the PTC transverse orbit does not constrain the path coordinate. The measured Frobenius symplectic defects are `4.802306951825544e-15` and `2.6397197097368915e-15` under the explicit Frobenius rule.

A remaining initialization cost is visible rather than hidden: emitted ESR first execution still allocates `3,727,157,808 B` with zero compilation time, despite linear corrected binding fixtures. This unit does not claim all task initialization is linear. Warm calls and the confirmed binding walks are bounded as recorded; the root integrator owns the disposition of this residual setup cost.

Timings are first calls per input followed by warm repeats in one shared
Julia process, ordered source ESR, emitted ESR, then HSR. Later inputs reuse
compiled code. Campaign Julia jobs were idle during the definitive timing
interval; allocation controls recorded their separate shared-host interval.
These are descriptive receipts, not a general throughput or speedup claim.

The public driver asserts the actual four-worker elementwise receipt and
reads `configuration_report` from each actual analysis result. It records
requested/resolved values, statuses, inactive reasons, consumers, symplectic
defect/rule, and closed-orbit diagnostics. Its explicit analysis options are
`strict=false`, `scaling=:none`, `symplectic_rtol=1e-10`, and
`closed_orbit=:warn`. This does not change the analysis defaults or physics
acceptance. The explicit tolerance handles accumulated machine-scale
roundoff; the PTC coasting orbit's unconstrained path residual remains
visible as a degraded result.

The final 200,000-call hot-path comparison (one particle, four-element FODO, one requested worker on a four-thread process) has exact allocation parity:

| Call | Current B/call | Selected HEAD B/call | Current µs/call | Selected HEAD µs/call |
|---|---:|---:|---:|---:|
| Admitted tracking | 0 | 0 | 0.16137638 | 0.232755425 |
| Public track! | 240 | 240 | 0.99063439 | 1.517779405 |
| Public execute! | 18399.92128 | 18399.92128 | 13.69092987 | 13.56758804 |

The hot-path reference restores selected HEAD tracking/task methods in a
disposable process, rather than using a complete baseline checkout. Exact
allocation parity is the regression claim; microtimings support no broad
speedup claim.

## Reproduction and evidence

The public acceptance reuses the primary validator's tolerances and
periodic-optics comparisons. Full tracking uses its `(atol,rtol) =
(3e-9,1e-9)` rule; Taylor matrices `(2e-7,2e-8)`; physical optics
`(3e-5,3e-6)`; tune cosines `3e-8` absolute. Numerical rules were not relaxed
for the execution fix.

```bash
JULIA_PKG_PRECOMPILE_AUTO=0 julia --compiled-modules=existing --startup-file=no --project=. --threads=4 validation/large_lattice_public_api.jl esr=/path/to/esr-main-10GeV-HSR275-1IP.seq hsr=/path/to/EIC-HSR-main.zip
```

The original unfiltered HSR archive is used. The ESR emitted artifact is
loaded in a fresh Julia module after deleting its private source-created
knobs and hiding scratch MAD-X inputs. Public tracking and matrices must be
bitwise equal to the source translation. No MAD-X, cpymad or Python runs
inside this acceptance driver; unzip is used for the HSR archive.

```julia
using Octopus, Test, LinearAlgebra
include("test/suite/large_lattice_execution.jl")
for n in (256,512,1024)
    println(n, " ", _large_line_walk_bytes(_large_line_allocation_ops(n)))
end
```

The definitive fresh-source run passed **111/111** focused assertions and **5/5** assertions in the repository-wide Core.Box sweep. The separate actual-analysis-configuration serialization check passed **2/2**. The binding source check passed **22/22**, following an explicit former-map control with **18 passed / 4 failed / 0 errors**. No full suite, MPI launcher or GPU execution was run by this unit.

Definitive log: `/tmp/octopus-large-lattice-public-api-20261130-bound-final.log`.
Final reference SHA-256: `41fa8bf8a5f8b81128a6a36e6792833d73eb2b9a0264c221303e8da836fc100c`.
Julia **1.12.4**, actual default pool **4** threads. The final receipt records every timed operation, allocated byte count, compilation/GC time, numerical comparison and configuration row.

The root integrator archives raw `/tmp` controls, logs and the final
`result/large_lattice_public_api/receipt.toml` outside git-ignored results.
Key receipts include the original public timeout, the pre-final public
receipt, `octopus-large-line-neighbour-red-green.log` (not a green run),
`octopus-large-line-union-alias-red2.log`,
`octopus-large-line-storage-red-and-perf.log`,
`octopus-large-line-bounded-final-check.log`,
`octopus-large-binding-control.log` (before ladder only; pause timeout),
`octopus-large-binding-source-check2.log`, and the definitive public log.
Earlier harness parse/mixed-array/mismatch-fixture failures are retained as
failures and are not counted as verification passes.

Final source SHA-256 values (before the integrator gate):

```text
c6ce91f691aa894128aabd80a0c3d6d2d044b05636d3776bb8bfa8411f76a8ee  src/track/Track.jl
6c250b70bdf350d1cb744fc02117166bcd74c975b33c3c1abba328f3251c1d15  src/track/phase6d_track.jl
28a62854b0238069166898b6b9c1201fac26e3f2109fe808b7f5c0e8372bef0d  src/elements/aperture.jl
c531b104838b29c1772be5f63baca87af9092eb2a8534f0e097181cc48522768  src/elements/beam_line.jl
376df8e88458578baf7f1c979720c8c862effd2c0b2252cb2611ff5255b5a06d  src/elements/turn_modulated.jl
a4fba062e73fef875968c0a8f0b4706d186f7928fd31e0feed034e56850ebcf7  src/analysis/one_turn_matrix.jl
f9034de666b37b6eb6c38374d67e2e0c99bfb66d4bf2ddd0ce5d22b6828c78ba  src/tasks/Tasks.jl
7294b6170011ac80a5954d6aeeac284fca3cfa623c0f911485610a0d1a48caa7  test/suite/large_lattice_execution.jl
c6e14f4f525a26b10853b71b8146252b20fd3941869fbfaba1e3a7e6fbb71799  validation/large_lattice_public_api.jl
```
