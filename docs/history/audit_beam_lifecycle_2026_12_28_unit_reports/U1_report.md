# U1. Beam and callback ownership

Independent source review against 7f11d74a during implementation. The reviewer
read the changed beam and observer hunks and the scopes removed from both
tasks. The hypothesis was a loss of backend selection, stream ownership or
storage protection. Line numbers refer to the interim diff. The coordinator
ran the [reproductions](../beam_lifecycle_2026_12_28_evidence/neighbours.jl).
This unit ran no Julia, MPI, CUDA or timing checks.

### LEAD U1-1 [moderate, confidence high] src/beam/Beam.jl:331

Failed replay may claim an unheld stream. The recipe codec checks the
payload shape at `src/lattice/saved_data.jl:494–526`. The draw claims
the stream before validating the method. Replay a saved Gaussian recipe
with an unheld id and method `:invalid`. Expect a refusal with the id held.

### LEAD U1-2 [moderate, confidence high] src/beam/Beam.jl:223

A positive cutoff can round to zero in Float32. The source precision
check precedes the conversion used to clip and store it. A counter draw
with `cutoff=1e-60` should record zero and fail replay. Avoid the explicit
generator's rejection loop in the reproduction.

### LEAD U1-3 [moderate, confidence high] src/beam/Beam.jl:1611

The draw claims its stream before the coupling map checks its determinant
at `src/elements/linear_maps.jl:423–430`. Try `R=(0.,1.,1.,0.)` and
an unheld stream. Expect rejection with the id held.

### LEAD U1-4 [major, confidence high] src/tasks/Tasks.jl:1528

A callback that executes an independent task on bare coordinates can
inherit the caller's reference, factors and recipe. The Beam overload
sets all three scoped inputs at lines 1302–1306. The inner window reads
them at lines 2241 and 2251. Use an eight-particle outer beam and a
smaller bare inner representation. Expect the outer count and reference.

## Checks without leads

The counter maps and offsets precede transfer. Target activation, explicit
generator routing and whole-beam MPI slicing remain in
`src/beam/Beam.jl:509–545,1432–1456,1602–1643,2189–2215` and
`src/policies/Policies.jl:1758–1765`. The rebuild flag is independent of
the counter. Both task types still admit storage and release it on exit.
The ramp check at `src/tasks/reference_program.jl:173–194` compares all six
owners, the length, program and turn. No swap provider, copy or scoped
recipe writer remained. Tests in development and external callers were
outside this review.
