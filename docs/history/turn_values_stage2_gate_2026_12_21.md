# Stage 2 gate corrections and neighbour audit

## First full run

The [stage 2 implementation](turn_values_stage2_2026_12_21.md) at
`5dd2b402` passed its CUDA-hidden selection and the
[49 architecture checks](turn_values_stage2_gate_2026_12_21_evidence/arch.txt)
with the successor handoff staged. The
[first full gate](turn_values_stage2_gate_2026_12_21_evidence/first-gate.txt)
on tree `a6612cee2a3551a43480e1a9221f74c5ff414212` ran from 09:26:21
to 10:01:47 EST. It returned 1. Of 30 workers, 27 finished successfully.
Six assertions failed in three files. The failed workers left three
units unrun. They were the second radiation test, the launch-geometry
and storage-move test, and the final admission-table check. The
accounting test rejected this gate. No push was made.

The original [audit](audit_turn_values_stage2_2026_12_21.md) and
measurements describe the implementation before these two corrections.
Use that commit to replay its review patch. The changes below concern
host comparisons. They do not change coordinate calculations, RNG
streams, acceptance bounds, placement binding or recorded values.

## CUDA split class

The two failing CUDA assertions are `test/suite/cuda.jl` at the
segment-only comparison and `test/suite/task_selection.jl` at the
combined launch-geometry and segment comparison. Both use the
[measured mixed line](../design/gpu_line_segments.md) and a cut at
entry 11. The class keys a line compiled from its declarations. The
measurement keys the cached copy that ran against a beam.

The [CPU probe](turn_values_stage2_gate_2026_12_21_evidence/split-probe.jl)
at `5dd2b402` [failed six of eight assertions](turn_values_stage2_gate_2026_12_21_evidence/split-before.txt).
The declarations and bound copy had identical row descriptions. Only
the first nominal key differed, in both precisions. The RF cavity
declares the reference used by its kick. The additional beam check had
left a local reference on the host cell. A bare calibration line had
`nothing` there.

The comparison now keys the nominal map in `src/elements/turn_modulated.jl`.
In `src/tasks/turn_record.jl` the plan adds the actual energy, gamma,
mass and charge operands, using register indices for dynamic values.
The context remains part of the key if the cavity takes its physical
inputs from the beam, checks a dynamic declaration, or needs the species
for an accelerating exit. Reading a live register's storage in a key
would make membership depend on when the key was read.

**Neighbour check.** The review traced the compilation and cache in
`Tasks.jl` and `turn_plan.jl`, the two cavity realisers in `rf_cavity.jl`
and `ptc_finite_length.jl`, the point lookup and bound in `track/Track.jl`
and both judgement routes in `ExecutionMeasurement.jl`. Doubling the
energy and rest energy at fixed charge preserves gamma. For nominal
zero voltage both maps then have zero nominal strength, but the same
nonzero voltage produces strengths differing by a factor of two through
`qV/(β₀E₀)`. The new checks require the two physical-input keys to
differ on both thin and finite-length RF cavities. A declared input
keeps its key after the beam check. Lane, expression and table changes
still change the key. The CUDA tests retain a non-bitwise witness, the
original bound, the out-of-window refusal to judge and the ranking note.

## Radiation draw type

The four `test/suite/emittance_interface.jl` failures are the direct
draw-type queries for diffusion and full radiation at each precision.
During source migration the rule-specific dispatch disappeared with
the old container. The fallback answered `nothing` even for an exciting
inner map. The preflight continued to descend into the map. Its
BigFloat refusal before the upstream drift still ran successfully.

The wrapper forwards both the draw type and the description to its
inner map. The plan owns the separate host draws. The review compared
`track/phase6d_track.jl`, `elements/radiation.jl`, `math/counter_rng.jl`
and `tasks/turn_record.jl`. Both the direct method and the recursive
walk now reach the radiation method's excitation check. The tests
cover damping alone, excitation, zero emittance, stream identity, the
draw type of each source, moving input validation, restoration after
failure and the element registry's BigFloat draw checks.

## Verification and reproduction

The [CUDA-hidden run](turn_values_stage2_gate_2026_12_21_evidence/split-hidden.txt)
passed the eight probe checks and 2,896 assertions in eight extracted
blocks. These include both rounding instance sets, the line-key size
limit and the split planner. The [CUDA rerun](turn_values_stage2_gate_2026_12_21_evidence/split-active.txt)
passed 7/7 at the combined geometry and segment comparison and 8/8
at the segment-only comparison. The first gate's omitted launch and
admission checks still required the replacement full gate. The
[extraction commands](turn_values_stage2_gate_2026_12_21_evidence/check.sh)
select only those blocks. No other suite files count toward these
focused results.

From the project root use Julia 1.12.4 with four default threads.
Run the probe once on `5dd2b402` to see the mismatch and again with
these fixes. The first two commands below use the corrected checkout.
The extracted driver prints the test-only imports it cannot resolve
in the main project. Neither ForwardDiff nor MPICH_jll is needed by
these blocks. Both are direct dependencies in the full test environment.

```bash
e=docs/history/turn_values_stage2_gate_2026_12_21_evidence
CUDA_VISIBLE_DEVICES= julia --startup-file=no --project=. --threads=4 --check-bounds=yes "$e/split-probe.jl"
bash "$e/check.sh"
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(julia_args=["--threads=4"])'
```

The four-thread full gate on the final batch, including this correction
and the successor handoff, is reported by the carrying commit. The
separate stage 0 observable comparison remains open with the values
and unchanged limits in the stage record.
