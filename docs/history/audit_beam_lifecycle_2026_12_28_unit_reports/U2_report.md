# U2. Reference profiles and window provenance

Independent source review of items 1 and 4 during implementation. The
hypothesis was disagreement between the saved profile and the program
receipt or loss of continuation guarantees. This unit ran no Julia, MPI,
failure injections or timings. The coordinator ran the
[reproductions](../beam_lifecycle_2026_12_28_evidence/neighbours.jl).

### LEAD U2-1 [moderate, confidence high] src/tasks/RunArtifact.jl:4659

Losing only the profile marker could hide recorded values. Both reader and
preflight treated an unmarked table as old. The writer then refilled the
entire prefix at lines 4663–4668. Remove only the attribute from a temporary
one-window file and read it before and after append. Expect the earlier
profile to become `unknown`. Check key ordering on older files too.

### LEAD U2-2 [major, confidence high] src/tasks/Tasks.jl:1528

The Beam overload binds three values before calling the public representation
overload. Entering the latter from another task's callback leaves them in
scope. Execute a three-particle bare drift from an eight-particle Gaussian
beam's callback. Expect a Gaussian recipe for eight particles and a beam
reference. Repeat with both outer task types. This overlaps U1-4.

## Checks without leads

Both task writers and the receipt use the same plan predicate in
`src/tasks/reference_program.jl:410–434`, `src/tasks/Tasks.jl:2251–2254,2301`
and `src/tasks/strongstrong/interface.jl:4800–4805,5443–5447` in the interim
diff. The ring binding is in `src/tasks/turn_plan.jl:221–271`. An inactive
program returns before inspecting the links. On marked files the profile
participates in preflight and cursor handling at
`src/tasks/RunArtifact.jl:3289–3294,4684–4838`. Recipe text still precedes
its window row and each complete row advances the cursor once.
