# U3. Task execution and cavity migration

The independent reader inspected changed lines against `429c24e6` in
`src/tasks/{turn_plan,Tasks,strongstrong/interface}.jl` and
`src/elements/{crab_cavity,rf_cavity,beam_line}.jl`, plus the initial
`src/tasks/turn_record.jl`. Targeted neighbours included turn sources, knobs,
knowledge, Gaussian and PTC inputs, radiation, BPM and other observers,
reference programs, artifact, tracking, counter RNG and line composition.
The review compared D8 and D11–D14 with the old cavity calculations and
the turn, artifact and reference tests. This was a read-only inspection.
Line numbers refer to that integration. The coordinator ran the
reproductions separately.

## LEAD U3-1 [Major, confidence high] src/tasks/turn_record.jl:14

Claim: A Gaussian field could be recorded twice or survive its override.
Mechanism: Both effective parameters and all retained constructor inputs
were traversed. A shared handle for `sigma` also matched a replaced `sigz`.
Repro: The Gaussian arm of `red4.jl` reports two `sigz` entries, then
one even after replacing the length with 0.03.

## LEAD U3-2 [Moderate, confidence high] src/tasks/strongstrong/interface.jl:4507

Claim: A repeated memory BPM could coincide with a spectral bin silently.
Mechanism: The physics-line tuple excluded observers. The same BPM can
read twice in memory mode. Occurrence one and bin one both use particle
slot one.
Repro: The two-beam arm of `red5.jl` showed readings on turns 0, 0, 1, 1
and no site-specific warning.

## LEAD U3-3 [Major, confidence high] src/tasks/Tasks.jl:2322

Claim: A recompile could change the reported source roster midway.
Mechanism: Only an artifact requested a layout comparison. The last plan's
receipt described the entire execution.
Repro: The `Move` action in `red5.jl` changed lanes (1,2) to (1,1) during
a program without output. The window originally completed.

## LEAD U3-4 [Major, confidence high] src/tasks/turn_record.jl:88

Claim: Recompilation could move the live RNG away from the entrance context.
Mechanism: A replacement row read current globals again.
Repro: `red6.jl` changes the global key and a static knob together. The
receipt showed seed 6 with SplitMix after admission at seed 5 with Philox.

## LEAD U3-5 [Moderate, confidence high] src/elements/beam_line.jl:546

Claim: Two occurrences of an assembly could lose their parent paths.
Mechanism: A child replaced the enclosing placement with its local path.
Repro: `red5.jl` read `S/C` twice instead of `R/S/C` and `R/S[2]/C`.

## LEAD U3-6 [Moderate, confidence high] src/tasks/turn_plan.jl:100

Claim: An existing runtime map could shift the following placement index.
Mechanism: An already compiled drift bypassed the spec compilation counter.
Repro: The mixed runtime/spec case of `red5.jl` read index 1 for element 2.

## LEAD U3-7 [Moderate, confidence high] src/tasks/turn_record.jl:147

Claim: Radiation could be flagged as sharing disjoint spectral cells.
Mechanism: The old intersection used no beam size or window. Rayleigh
components 3 and 4 were absent from the message.
Repro: `red5.jl` warned about bins 32–64 with two particles.

## Other comparisons and limits

The previous Float64 phase and shared-plane strength operations have the
same order in the prescribed expressions. The RF voltage route and the
Float32 conversion follow the changes in D8. The two beam plans refresh in
owner-first order. The second row copies shared source outputs. Survey,
reference-chain and aperture rebinds keep the live cell. HDF5 internals,
snapshot codecs and reference-reader accuracy were outside this unit.
