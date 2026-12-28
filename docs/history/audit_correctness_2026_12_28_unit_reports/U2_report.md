# Input validation

The independent reviewer inspected the first candidate's constructor,
coefficient and nominal-value changes and their callers against R6 and
the stage 1b probes. The coordinator ran the reproductions in
[neighbours.jl](../correctness_2026_12_28_evidence/neighbours.jl).
The file and line numbers below identify the first candidate.

* **U2-1.** At `src/knowledge/Knowledge.jl` 1661 an array's element type
  could be abstract or describe an empty array. Give the crab cavity
  `AbstractFloat[.1]`, the same with a wide value, and `BigFloat[]`.
  The last is a documented zero fill.
* **U2-2 and U2-3.** At `src/elements/strong_beam.jl` 1036, 1183,
  1201, 1363 and 2455–2463 a dispersive point, a coupling spec or map
  and a nested kernel can be converted to the surrounding type. Test
  each singly. An untyped Gaussian with BigFloat kbb must also work as
  the stated remedy. Lines 550 and 984 chose Float64 in advance.
* **U2-4.** At `Knowledge.jl` 1642 the default precision may change
  after construction. Create a 256-bit value and request Float32 with
  a 32-bit ambient BigFloat precision.
* **U2-5.** At `src/knobs/Knobs.jl` 1381–1394 a knob resolves after
  construction. Change its declared type to BigFloat before compiling
  a typed crab. The linear transfer's nominal tuple conversion at
  `src/elements/linear6d.jl` 635–646 is another early conversion.
* **U2-6.** At `src/knowledge/LinearOptics.jl` 137 a positive infinite
  determinant passes positivity. The factor at `linear6d.jl` 114–117
  then vanishes. Supply diagonal coefficients of 1e30 in Float32 and
  1e200 in Float64. Test the separate flat block rule at 507–512.
* **U2-7.** At `src/elements/rf_cavity.jl` 401 and 1492, checking every
  keyword could reject mc2 even when both builders retain it at the
  input precision. Try a strength and gamma0 with a wide species mass.

The reviewer also traced `chromaticity_kick.jl` 123–186,
`linear_maps.jl` 411–432 and `radiation.jl` 177–197, 375–405 and
443–449. Shape checks precede indexing, derived coefficients use the
tracking type and the infinite damping limit remains available.
No tests or device operations were run by this reviewer.
