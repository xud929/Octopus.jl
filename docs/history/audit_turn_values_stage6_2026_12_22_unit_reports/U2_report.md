## U2 — Turn rows, buffering and rank agreement

Independent read-only review against 5ba0316f. Read all 1,456 lines of
src/tasks/turn_plan.jl (565, blob d02c6844), src/tasks/turn_buffer.jl
(375, 93974f7b) and src/knobs/turn_values.jl (516, b9921327). Compared
selected call sites in src/tasks/Tasks.jl, src/tasks/strongstrong/interface.jl,
src/tasks/turn_record.jl, src/tasks/reference_program.jl, src/beam/reference.jl,
src/elements/rf_cavity.jl, test/mpi_program_check.jl and test/mpi_seam_check.jl.
Consulted the launcher references in test/suite/mpi.jl, the turn-value design,
MPI policy and ramp notes, the handoff, scope, audit protocol and latest full
precedent. Proposed probes for the coordinator, no execution or edits.

### LEAD U2-1 [Major, confidence high] src/tasks/turn_plan.jl:309
Claim: Ranks can agree on the energy sequence and flight time while using different local momenta or accelerating kicks.
Mechanism: The vote hashes E0 and ct. Static operands bypass the row at src/knobs/turn_values.jl line 393. The station exit preserves momentum for zero gain and reconstructs it from rounded energy otherwise (src/tasks/reference_program.jl lines 337–338). Binary64 arithmetic at mc2=1e9 and p0c=100 gives E0=1000000000.000005 after either 0 or 1e−9 eV gain, with momenta 100 and 100.06787857382433. Opposite static phases give equal gains and different off-centre kicks at src/elements/rf_cavity.jl lines 1691–1692.
Repro: Run `mpiexec -n 2 julia --project="$MPI_ENV" --threads=2 test/mpi_seam_check.jl` with charge=1, mc2=1e9, a p0c knob over TurnProgram([100.,44732538.49280212]), and two 400 MHz stations at voltages (rank==0 ? 0. : 1e-9, 1e6). Read Octopus._turn_plan(t).links.refs[2].p0c after one turn. Predict distinct momenta and zero refusals. Also try voltage=1e6/cos(0.25) with phase ±0.25.

### LEAD U2-2 [Moderate, confidence med] src/tasks/turn_plan.jl:305
Claim: An external step can underflow in tracking precision and erase transverse momenta.
Mechanism: The boundary in src/tasks/reference_program.jl lines 116–123 converts the ratio after transport. Compare the finite positive ratio guard in src/elements/rf_cavity.jl lines 1604–1607.
Repro: In the same command use a Float32 drift and proton p0c program [2.5e9,1e60]. Expect px and py zero and pz=-1 on both shards.

### LEAD U2-3 [Minor, confidence high] src/tasks/turn_plan.jl:367
Claim: A local station failure loses its cause on every rank.
Mechanism: The vote throws at line 316 before the local wrapper at lines 369–370. Window admission preserves local detail at src/tasks/turn_buffer.jl line 228.
Repro: Print each caught error in the station case at test/mpi_program_check.jl lines 120–135. Predict two refusals and zero messages containing “accelerating cavity gains do not close”.

The fixed-length window in turn_buffer.jl lines 204–260 includes missing
plans, artifact presence, profile, species and initial input. The paired
task retains its two slots. Lines 266–350 and turn_plan.jl lines 325–347
limit hashing to populated rows, fall back on disagreement or replay and
check the next input on the partial fill. Generator state stays pending
until success at turn_buffer.jl lines 37–95 and 119–142. The paired task
refreshes both plans before tracking at strongstrong/interface.jl lines
4533–4543 and 5011–5015. No evidence of extra draws or early commit there.
This unit did not independently verify CUDA, threading, performance,
artifact recovery or full physics.
