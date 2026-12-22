# U1 — Programmed RF survey and maps

Independent review of the working diff over `0ed87248`, before corrections.
Read `src/elements/rf_cavity.jl` lines 1–1732, `src/tasks/Tasks.jl`
3047–3592 and `docs/theory/programmed_ring.md` in full for the assigned
regions. Targeted reads of Tasks at 711–890, 1630–1650, 2605–2705,
2908–2925 and 3746–3829 covered the callers. The comparison included
reference_program, turn_plan, ptc_finite_length, runtime_arc_length,
beam_line, lattice_magnets, longitudinal conversions, the two RF and
arc theory notes and reference_preparation and elements_tracking tests.
JavaScript binary64 and Math.fround supplied independent arithmetic.
No Julia, suite, device, external code or MPI launch by U1.

## Leads for verification

1. Major. In rf_cavity.jl at 1624 a Float32 exit beta derived from
   rounded gamma can differ from the next entrance beta. The two
   opposite gains in `precision.jl` predict 0.96543646 for the product
   of the two momentum ratios. Expect one.
2. Major. Tasks.jl at 3417 counts only thin compiled cavities.
   A precompiled finite PTC map loses the voltage needed to normalise
   at the new location. Test both finite maps in `neighbors.jl`.
3. Moderate. Tasks.jl at 3186 accepts positive C with cT zero. The
   signed drifts in `clock.jl` give −3/0.6 + 4/0.8 = 0. A harmonic
   wave number formed from the result would be infinite.
4. Minor. The unknown-arc refusal at Tasks.jl 3108 hardcodes the
   thin ring constructor for either station. Use the existing
   unknown-length fixture before an accelerating station and check
   the constructor named in the error.
5. Minor. Help at rf_cavity.jl 1083, 1231, 1392 and 1731 and
   ptc_finite_length.jl 65 needs the programmed exceptions to
   single-pass, constant-speed and physical-input rules.
6. Moderate. The squared radicand in longitudinal.jl at 251 becomes
   positive again at negative total energy. See `physical.jl`.
7. Unconfirmed validation scope. The specialised gain type in
   reference_program.jl at 314 assumes Float64 slots. A BigFloat
   slot from an exact-reference run is a different type. Check
   whether the reader ever constructs a programmed task.

The wrapped survey should preserve coincident stations. Direct
differences for centres 1, 1, 2.5 and 7 m on 10 m give 4, 0, 1.5 and
4.5 m. Both mapped thin kicks retain the slip at zero voltage. At
gamma 2 and delta .003 the factored and direct slip differed by
−3.44e−17. Subtracting the design gain then changing momentum units
gives determinant rho cubed. The Xtrack phase transform agreed at
u = .02 m, phase .35 to 1.11e−16 in the cosine. These are arithmetic
controls only. The coordinator's runs decide the leads.
