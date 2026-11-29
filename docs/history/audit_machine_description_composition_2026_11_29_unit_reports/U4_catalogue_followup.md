# U4 — catalogue gate follow-up, bounded read-only review

Date: 2026-11-29. This is a new follow-up report. No earlier report or frozen
history record was modified. U4 started no Julia processes, changed no
repository files and makes no claim that the full gate has passed.

## Scope and evidence

Read the changed `examples/machine_description.jl`, the affected header in
`examples/weak_strong_machine_description.jl`, the two catalogue entries and
their neighbouring conventions in `src/examples/Examples.jl`, the existing
testset `the Example core object answers with real scripts` in
`test/suite/legacy.jl:18900`, the line-call macro rewrite in
`src/lattice/elements_macro.jl`, and the artifact construction path in
`src/tasks/Tasks.jl` and `src/tasks/RunArtifact.jl`.

I inspected the frozen first-gate failure evidence. The named catalogue
testset recorded 82 passes and three failures: missing literal `BeamLine`
and `RunArtifact` names in the comprehensive script, and a missing literal
`LinearOptics` name in the weak-strong machine-description script. The gate
receipt records failure and exit code 1; that result remains the negative
control, not a pass for the later tree.

## Catalogue and neighbouring conventions

The catalogue tripwire checks every listed type's name against the complete
script text with a word-boundary regex. It does not require every mentioned
or indirectly constructed type to appear in the catalogue's object list.
The existing knob example omits `KnobRef` for its macro-mediated construction;
the Twiss example also documents macro-to-constructor mappings in comments.
Both conventions are visible in the neighbouring entries.

The comprehensive entry now lists `Machine`, `Lattice`, `LinearOptics`,
`ReferenceParticle`, `Beam`, `TrackingTask` and `RunArtifact`, each with a
concrete use in the script. Omitting `BeamLine` from that selected list does
not change the hierarchy example. Its explanatory comment accurately maps
the `@elements` block's `line` form to `BeamLine`, whose keywords the macro
forwards to the constructor. The macro still retains the requested nested
cells through `expand=false`.

The weak-strong header now identifies the saved IP point as a `LinearOptics`
value read from `Machine.data`. This describes the example's actual data
reuse and does not suggest that it reconstructs the optics manually or
certifies their freshness. Its remaining catalogue claims still correspond
to the script's reference, noise rules, derived lattice, beam, task and
artifact consumers.

As a read-only static neighbour check, I ran a Python scan using the same
word-boundary requirement across all seven `ReferenceExample` entries. It
checked 52 listed object names and found zero missing names. This is a
static text check, not execution of the Julia catalogue testset or scripts;
root owns those serialized checks and the subsequent full gate.

## Artifact runtime equivalence

The previous spelling was
`TrackingTask(run_model; policy=policy, artifact=artifact_path)`. The task's
constructor converts a string with `RunArtifact(String(artifact))`. The new
spelling supplies `artifact=RunArtifact(artifact_path)` directly, and that
same constructor branch retains the supplied `RunArtifact` object.

Here `artifact_path` is already a `String`. Both routes call the same public
`RunArtifact(path)` constructor with identical defaults: `append=false`,
`capacity=64`, `record_turn_modulation=false`, `storage=:file`, and
`machine_snapshot=true`. That constructor allocates the artifact record;
it does not open the file or consume a random stream. Moving its construction
into the explicit argument therefore changes neither task options, artifact
contents, particle tracking, nor per-turn work. No runtime source or kernel
was changed for this follow-up.

## Disposition and limits

No concrete remaining concern was found in these bounded catalogue/header/
artifact-spelling changes. The regenerated registry snapshot's example row
matches the selected object list by inspection. Actual catalogue and script
execution, final-tree verification and final gate outcome remain root's
responsibility. GPU checks, benchmarking and machine-description behavior
outside this follow-up were not re-executed by U4.
