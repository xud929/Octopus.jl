# U2 — Integrated magnet and map review

The independent reader inspected all changed lines relative to `308afd66`
in `src/elements/{lattice_magnets,thin_elements,solenoid,chromaticity_kick,linear_maps,lorentz_boost,radiation,patch,turn_modulated}.jl`
and `src/contracts/rounding_reader.jl`. The reader traced the immediate
construction, refresh, wrapper, precision and test paths and revisited
the U1 reference changes. Two revisions were inspected as corrections
landed. This review was read-only. The coordinator ran the reproductions.

The review included the zero-content branch, normal/skew padding, curved
potential order, design keys, body selection, fringe bits and warning
resets. It followed both boost directions, the patch time shift, coupling
modes, radiation stream ownership and the placement frames in the
survival walk. No further missing field or stale design key was identified.
These checks establish no additional GPU, MPI or performance result.

Run each named suite block with
`julia --project=. --threads=4 test/run_extracted_testsets.jl "<title>"`.
The line references identify the reviewed versions. See the
[audit](../audit_turn_values_stage1b_2026_12_21.md) for disposition.

### LEAD U2-1 [major, confidence high] src/elements/lattice_magnets.jl:4436

Two finite Float32 inputs of 2e38 overflow the sum of the kick and
dipole. A curved potential or the SAD extent can also overflow. At
zero gap, multiplying the intermediate infinity by zero selected a
shape omitted by preflight. Run “Magnetic turn checks include the
folded kick, potential and stored contraction” and “A turn cannot
select a fringe with nonfinite SAD extent”.

### LEAD U2-2 [moderate, confidence high] src/elements/solenoid.jl:666

At unit length and one step, a raw or overridden `prevfloat(2.0)`
passes the input check but rounds to the divergent boundary in Float32.
The last cases in “Magnetic turn checks include the folded kick, potential
and stored contraction” exercise the numeric and dynamic routes.

### LEAD U2-3 [moderate, confidence high] src/tasks/Tasks.jl:2659

A new plan inherited its counters and lost its warning flags when a
hook changed a static knob. Run “A program recompile retains emitted
warnings for the current window”.

### LEAD U2-4 [major, confidence high] src/tasks/Tasks.jl:3846

The first U1 correction omitted lines with a reference program.
Two voltages declared with energies 0.2 eV either side of 2.6 GeV
differ by 1.54e-10 relative. Run “Every programmed declaration
matches its actual preceding exit”.

### LEAD U2-5 [minor, confidence high] src/elements/radiation.jl:192

Converting a deferred expression to Bool obscured which fixed flag
a caller attempted to change. Run “A turn source cannot select a
radiation flag or claim a stream”.
