# U2 — matched weak-strong launch controls

Read at local handoff `375cab07`. Scope is the two leads pinned at
[lines 51 and 72](https://github.com/xud929/Octopus.jl/blob/377fe2e186baa5aa790983a3336462360ae0c4f6/docs/todo.md#L51-L72).
I read the full tracking implementation in `src/track/strong_beam_track.jl`,
`src/track/fused_track.jl`, and the case W driver
`validation/bbscl_comparison/octopus_weak_strong_bbscl.jl`. I read the
relevant routines, not every line, of the other files cited here.
This is a reading-unit report. Independent replay and conclusions belong to
the campaign report.

## Traces

- `profiling/gpu_element_survey.jl:46–69,304–311,379–386,429–440` draws a
  275 GeV proton beam. Its flat option uses the Gaussian centroid slope of
  0.0125 with seven slices. The single-slice option derives its distribution
  from registry metadata. The two measurements cannot isolate the crossing
  cost. The probe uses the explicit flat survey case with crossing on and
  off, then repeats it with equal IP widths. Both axes keep their original
  betas. Equal IP widths therefore do not imply a round beam after transport.
  Matched comparisons use the mixed rows. Sorting uses the first slice’s
  transported radius, so sorted permutations can differ by fixture.
- The ring uses the separate geometry of BBSCL W. The two boosts at 0.0125
  surround a Gaussian with zero centroid slope and seven equal-area slices.
  `src/elements/lorentz_boost.jl:184–229` implements the forward and
  inverse maps. The optics and tune advance are the case W values.
  `src/elements/strong_beam.jl:445–480` and `src/tasks/Tasks.jl:1503–1515`
  supply both scales, evaluated in the beam precision.
  `docs/history/bbscl_comparison_2026_11_22.md` section 9.5 corrected the
  historical comparison. The probe does not retime BBSCL.
- `src/tasks/Tasks.jl:4389–4402,4421–4436,4636–4659` creates isolated
  segments or a CPU luminous pass. Both CPU folds follow the fixed chunk
  grid. `src/elements/strong_beam.jl:1476–1502,1706–1736` evaluates slices
  in reverse order and weights luminosity before applying the liveness
  mask. `src/track/strong_beam_track.jl:119–190,236–268,406–439,729–752`
  contains the CPU isolated path, CUDA bare loop, device view and wrapped
  reduction. `src/track/phase6d_track.jl:1228–1267` normally lifts a bare
  beam from the device tuple. The scratch CUDA fusion routes the existing
  composite directly into the wrapped launcher. Its device view holds no
  mutable luminosity result. The host element owns the sum and the
  workspace. `src/elements/beam_line.jl:1204–1224,1291–1293` and
  `src/track/fused_track.jl:74–109` forward the contributions in line order.
  The CUDA public task still refuses a fused request at
  `src/tasks/Tasks.jl:2300–2307`.
- `src/tasks/Tasks.jl:2395–2419` emits a row per positive or nonfinite
  luminosity before task-level observers. The scheduled observer is a
  separate output. The fixture checks its even-turn axis independently.
  Per-collision schedules are a separate strong-strong feature.
- `probe.jl:68–95` adds only a scratch dispatch tag for uncoupled
  moments. It retains the two backends’ own density arithmetic. The tag
  selects the passed candidate file. `probe.jl:121–151` counts first-slice
  inputs satisfying the candidate predicate on the host. A count of
  mixed groups of 32 is an input diagnostic, not a hardware measurement.
  `probe.jl:166–195,315–376` separate runtime timing from task output and
  coefficient controls. Both field arms and both execution paths are
  interleaved. Timing samples exclude coordinate reset and output checks.
  The device-only replay excludes reductions, host work and slice uploads.
  Receipt counts cover tracking launches, not reductions or transfers.

## Leads for independent verification

### LEAD U2-1 [moderate, confidence high] src/tasks/Tasks.jl:4649
Claim: The existing CPU fused luminosity pass allocates an additional 64 bytes per particle per turn on the W-shaped control.
Mechanism: The accumulator assignment closes over its previous value. Julia 1.12.4 puts that binding in one chunk-local box. At N = 1,024, allocation profiling saw 64 boxes in the worker and 3,072 Float64 and 1,024 single-element tuple objects at the updating expression. No inter-worker alias or race is inferred.
Repro: `julia --project=. --threads=1 alloc.jl`. At 512, 1,024, 2,048 and 4,096 particles the warm fused pass allocated 36,864, 69,632, 135,168 and 266,240 bytes respectively. The same isolated pass allocated 1,040 bytes throughout. All three samples agreed per case and both arms returned identical six-coordinate arrays and luminosity.

### LEAD U2-2 [minor, confidence high] test/suite/core.jl:343
Claim: The module-binding sweep misses the captured worker call method above.
Mechanism: A closure type is a module binding. Its constructors and its call method are different methods. The cost sits in the latter.
Repro: `julia --project=. --threads=1 box.jl`. The outer method at 4636 is visible to the Octopus scan and box-free. The worker method at 4642 is absent from that scan and has a box in its lowered code. The sibling closures at 4643 and 4649 are absent and box-free. The probe uses Julia’s call-signature reflection in 1.12.4. The complete suite was not run by this unit.

## Scope limits

No repository files changed in this unit. CPU probes used a private first
depot, Julia 1.12.4, `OPENBLAS_NUM_THREADS=1`,
`CUDA_VISIBLE_DEVICES=''` and one Julia thread while the coordinator
worked in the same checkout. These are diagnostic controls. Timing rankings,
device compilation and CUDA execution are left for coordinator replay.
The probe does not establish general eligibility for public CUDA fusion.
It holds slicing fixed, uses one static uncoupled strong-beam owner,
checks three ring turns, and does not cover MPI, multiple owners,
time-varying slice offsets, loss masking, or an observer inserted between
the boost and the Gaussian. A standalone candidate tag has no public API
or persistence semantics.

## CPU reproduction and clean controls

Run from the project root with the files next to this report, adjusting
their paths as needed.

```bash
julia -t1 --project=. probe.jl cpu 1024 3 3 both octgauss_candidate.jl
julia -t1 --project=. alloc.jl
julia -t1 --project=. box.jl
```

The candidate SHA-256 was
`9bd0f001266b117cb242e735ca751a39743ddd44b8012e99bd391916eeedfa0d`.
The 64 control rows in `probe.log` had zero losses. Every warm repeat
reproduced the six-array digest and the whole luminosity vector of its
own arm. All 16 CPU isolated/fused pairs agreed bitwise in both quantities.
The two real task paths in each precision reported luminosity on turns
0, 1 and 2 and moments on turns 0 and 2. The final values were
2.0857508115331225e29 and 2.0857516e29 per square metre in Float64 and
Float32. Zeroing the luminosity coefficient zeroed all three diagnostics
without moving any final coordinate in eight controls. Restoring it
returned all three luminosities. This checks the independent output
property even though the flat W fixture takes the standard arithmetic
through the candidate guard. The round-at-IP W control put 307 of the
1,024 first-slice inputs inside the candidate region in both precisions.
Sorting reduced the number of mixed 32-particle groups from 32 to 1.

The script requires CPU equality, a device split within G when the digest
moves, and a maximum relative device luminosity difference of 64 eps
for this short window. These are probe conditions. The GPU arm remains
unverified by this unit. Candidate accuracy and production performance are
separate questions requiring the full campaign controls.
