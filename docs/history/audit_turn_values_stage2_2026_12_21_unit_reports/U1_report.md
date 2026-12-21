# U1. Turn sources and snapshot identity

The independent reader inspected the changes from `429c24e6` in
`src/knobs/Knobs.jl`, `turn_values.jl` and `src/lattice/toml{,_hooks}.jl`,
plus all of `src/knobs/turn_noise.jl` and the current `turn_values.jl`.
The reader traced the relevant knob, overlay, registry, receipt and counter
paths and compared the previous `src/elements/turn_modulated.jl` with D8
and D11–D14. This was source inspection. The coordinator ran the
reproductions separately. Line numbers refer to the first integration.

## LEAD U1-1 [Moderate, confidence high] src/lattice/toml.jl:1005

Claim: Two distinct live sources could satisfy one shared `source_id`.
Mechanism: The live prepass discarded the object returned by
`_toml_bind_source`. It checked equal values and only one direction of
the identity mapping. A raw delay with lag zero or nested delays could
also evade the one-layer prepass.
Repro: Run `red.jl`, function `sharing`. Reloading accepted the conflict
with two dependencies where the file had one.

## LEAD U1-2 [Moderate, confidence high] src/lattice/toml.jl:987

Claim: A matching pair of noise overrides could lose sharing and reservation.
Mechanism: `overlay.jl:522` ran the member decoder outside the snapshot
scope. The usual override claim handles the field `rng_id` only.
Repro: Run `red2.jl`. Both identity and stream ownership were false.

## LEAD U1-3 [Moderate, confidence high] src/lattice/toml.jl:493

Claim: A refused file could install a knob without reserving its stream.
Mechanism: The knob installation preceded lattice validation and the
claim followed it. The partial installation predates the migration.
Repro: Run the missing-lattice arm of `red2.jl`. The name survived and the
stream was unheld.

## LEAD U1-4 [Minor, confidence high] src/knobs/Knobs.jl:603

Claim: An interpolated keyword in a source constructor failed in a macro.
Mechanism: Interpolation was unwrapped only for direct arguments. Keyword
expressions retain the interpolation inside two more syntax nodes.
Repro: The interpolation block of `red3.jl` expects stream 7137 and
originally raised a syntax error.

## LEAD U1-5 [Minor, confidence high] src/knobs/turn_values.jl:424

Claim: Internal edits of a table's nominal vector invalidated delayed outputs.
Mechanism: The row copied the nominal, while provenance read the mutable
original. The digest covered only the samples.
Repro: The nominal block of `red3.jl` read 1.0 from the row and 2.0 from
both direct evaluation and the receipt.

## Other comparisons and limits

White and pink component numbers, shifts, summation order and normalization
agreed with the old Float64 route at `turn_modulated.jl:1135–1159`.
Spectral bins, phases, Rayleigh pair, Nyquist sign and inverse transform
agreed with lines 587–615. Descending Cholesky multiplication preserves
unread normals. Delay preserves the base identity and shifts both ends
of table admission. Only the coordinator ran Julia. This unit did not
cover artifact corruption, task scheduling or performance.
