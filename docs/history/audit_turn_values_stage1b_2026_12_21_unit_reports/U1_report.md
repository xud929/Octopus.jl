# U1 — Task bindings and reference checks

An independent reader compared the first integration diff against
`308afd66` (SHA-256 of `git diff -- src` was
`edbc6370a3376f98ae62104381ba7a00b058c3b47dd223a0596e13bbf447bb68`).
The reader inspected changed lines in `src/tasks/{Tasks,turn_plan,turn_segments,strongstrong/interface}.jl`,
`src/knowledge/Knowledge.jl`, `src/elements/{aperture,ptc_finite_length,rf_cavity}.jl`,
their immediate callers, the related knob, wrapper and test paths.
The separate magnet and map changes were still in their worktrees.

This was source review only. No tests, device runs or measurements by
this reader. The coordinator reproduced the leads in focused tests.
The line references identify the reviewed version. The suite titles
below reproduce each check on the integrated tree via
`julia --project=. --threads=4 test/run_extracted_testsets.jl "<title>"`.
See the [audit](../audit_turn_values_stage1b_2026_12_21.md) for results.

The tracing found that the new aperture binding reserves the correct
record type and retains the assigned id. Both task caches key on record
identity. The prepared device path descends into the record. The
corrector reuses the finite-value check. The accelerating exit survives
nominal cleanup and reaches both task kinds.

### LEAD U1-1 [major, confidence high] src/tasks/Tasks.jl:1619

A zero-turn window fell through to the nominal exit on both task kinds.
A ten-megavolt on-crest cavity added 10 MeV to a proton without tracking it.
Run “An empty single-pass window leaves both references at the entrance”.

### LEAD U1-2 [moderate, confidence high] src/elements/aperture.jl:528

A nominal limit of 1e-50 passed before rounding to zero in Float32.
Run “Aperture nominal limits are checked in the element precision”.

### LEAD U1-3 [major, confidence high] src/elements/rf_cavity.jl:1475

The turn check discarded the precision of an upstream Float32 input
on a Float64 line and rejected a downstream declaration accepted by
numeric construction. Run “Live reference checks use the precision of
each adjacent declaration”.

### LEAD U1-4 [moderate, confidence high] src/elements/rf_cavity.jl:725

The strength route deferred a charge expression, then accepted zero
charge on a bare nominal compile. Run “Nominal cavity particles follow
the constructor checks” on both thin and both finite-length kinds.

### LEAD U1-5 [minor, confidence high] src/elements/beam_line.jl:1307

A kept line tried to resolve a turn-dependent placement as a static
knob. The error omitted the key. The last assertion of “Nominal cavity
particles follow the constructor checks” exercises line.x_offset.

### LEAD U1-6 [major, confidence high] src/tasks/Tasks.jl:3843

Checking each energy against the beam alone accepted adjacent
declarations differing by 1.6e-10 relative. The second control of
“Live reference checks use the precision of each adjacent declaration”
uses opposite offsets of 8e-11 relative to the beam.

### LEAD U1-7 [major, confidence high] src/elements/rf_cavity.jl:421

Omitting turn inputs from promotion rounded an integer frequency of
1,300,000,001 Hz to 1,300,000,000 Hz before compilation. Run
“A live Float64 cavity field participates in promotion before conversion”
for table and program-knob spellings of both thin RF kinds.
