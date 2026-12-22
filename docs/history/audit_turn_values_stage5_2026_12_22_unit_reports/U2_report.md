# U2 — Turn rows and reference links

Independent source review of the working diff over `0ed87248` before
corrections. Full reads of src/tasks/reference_program.jl 1–396,
turn_plan.jl 1–535, turn_buffer.jl 1–361 and the programmed ring note.
Targeted reads of RF, PTC and Gaussian realisers, admission, execution,
turn registers, placement, recording, reference conversion and suite
assertions. No Julia, GPU, benchmark or external comparison run by U2.

## Leads for verification

1. Major. The reconstructed Float64 exit at turn_plan.jl 526 can hide
   the loss of a resolvable momentum change at rf_cavity.jl 1619–1628.
   At E = PMASS_EV × (1 + 2^-20) a 50 eV gain in a typed Float32
   station predicts a ratio of 1 against 0.9731798689345464. U1's
   closed cycle in `precision.jl` also probes this.
2. Moderate. A finite design period in reference_program.jl at 354
   can still be zero. The control in `clock.jl` tests the signed
   drift case at positive circumference.
3. Moderate. The copy restored by turn_plan.jl 201 and the record
   from strong_beam.jl 495–517 use entrance factors. With unchanged
   nominal inputs, the repeated Gaussian in `strong.jl` predicts a
   downstream/upstream ratio of 1 versus 2/3 on the live route.
4. Minor. The assertion at reference_preparation.jl 956 expects the
   former blanket refusal. A frozen energy now reaches the plain
   number check at reference_program.jl 250. Run the suite file.

The gain pass and realisers read the same slots after loading the
turn. Recompilation copies the prepared input columns and evaluates
the replacement tape. No extra generator step appeared in this path.
Voltage uses signed qV and strength uses P₀S. A moving placement's
frame does not advance the station. Actual generator counts, window
splits, species errors and nominal cleanup still need executing checks.
