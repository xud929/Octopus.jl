# U2 — finite-length PTC element maps

## Scope and disposition

The finite-element unit implemented `CorrectorSpec`, `RFCavitySpec` and
`CrabCavitySpec` in `src/elements/ptc_finite_length.jl`, with include wiring,
metadata, typed forms, symplecticity cases and parameter-effectiveness probes.
Tracking theory for **each** spec is in
[`ptc_finite_length_elements.md`](../../theory/ptc_finite_length_elements.md).
The existing thin models keep their previous meaning. The unit is ready for
integration; the campaign's final GPU/full-suite gate remains the integrator's
responsibility. No commit or push was performed by this unit.

The source frozen for the focused and offline-device checks has SHA-256
`f97b72d7ebb06364364be9299716efe8ef4360898747441c4dfbc857251ad0e7`.

## Independent reference and neighbours

The reference is MAD-X 5.09.03, tag commit
`3865cb633e66fb4cf53d2f37b00c919dbd6ab495`, PTC MODEL=1, TIME=false,
EXACT=true, METHOD=2/4 and stated NST, with radiation, cavity fringes and
Bessel radial terms off. The native kick signs, longitudinal coupling,
frequency normalization and phase clock were independently checked by the
PTC-validation unit. Its active portable comparison reported a maximum
coordinate difference of approximately `7e-16` over 15 particles at METHOD=4,
NST=4 after selecting the existing `bend_model=:drift_kick` on bends.

The neighbour review covered the shared exact drift and dead-particle
semantics; thin-kicker and thick-multipole normalization; canonical crab
cross derivatives; generic placement and survey length; Float32 compilation;
knob expressions; metadata/defaults; and tracking-derived linearization.
Specific source-interface boundaries were measured rather than guessed:

- Current PTC_TRACK output T already has the native z orientation; the old
  5.03.06 table's extra sign flip must not be copied.
- MAD-X enables `piotr_freq`, giving `k=2πf/(beta0*c)` in TIME=false.
- The finite crab interface retains a field density, so its integrated
  amplitude carries an extra L, whereas finite RF VOLT is divided by L.
- PTC's source CRABCAVITY branch ignores TILT; the translator reports it.
- A sole active cavity with FREQ=HARMON=0 is disabled by the MAD-X interface;
  the translator rejects it instead of importing the native DC extension.
- A method-2, NST=1 cavity samples only its centre, so its reference-phase
  advance selector is inactive there. Effectiveness probes use NST=2.

## Red controls and numerical checks

Before implementation, the constructor regression failed 3/3 assertions
against the original module. Log:
`/tmp/octopus_ptc_elements_red_cached_20261129.log`.

The final focused suite passed **110/110** assertions, including separate
consumer checks for RF roll controls under both placement conventions.
Corrector-versus-existing-multipole agreement uses absolute tolerance
`3e-16`; exact zero-field drift checks use `3e-16`; complex-step symplectic
checks use `2e-12`; wrapped-roll invariance uses `2e-16`. The source constructor
checks reject invalid integration counts/orders, nonfinite fields and
unphysical reference speeds. Numeric type checks include Float32.

The shared finite-difference SymplecticityContract passed, with residuals:

| Runtime | Measured residual | New case tolerance |
|---|---:|---:|
| Corrector | 7.227311007113803e-13 | 1e-10 |
| RFCavity | 1.2039258479035198e-12 | 2e-10 |
| CrabCavity | 4.208251087570791e-13 | 5e-11 |

The parameter-effectiveness contract passed **608** numeric and **379**
expression checks, with **0 ignored parameters** and **0 missing probes**.
The generic RF `ref_tilt` probe is explicitly weak at its MAD-X placement
working point; the independent Bmad-placement consumer pin supplies strong
evidence. Metadata passed **666/666** default comparisons with no errors.
Both help forms for each of the three specs ran and include the theory note.

Reproduction (script mode, no package-cache rewrites):

```julia
include("src/Octopus.jl")
using .Octopus, Test, LinearAlgebra
include("test/suite/ptc_elements.jl")
validate(SymplecticityContract())
validate(ElementParameterEffectivenessContract())
validate_element_metadata()
```

Final focused/help/metadata log:
`/tmp/octopus_ptc_elements_metadata_final_20261129.log`.
Contract counts and residuals:
`/tmp/octopus_ptc_elements_final_targeted_20261129.log`.
That contract process still saw the earlier four disallowed keyword tags;
the tags were corrected to the existing vocabulary and the final metadata
run above passed. A printed failed validator was never counted as a pass.

## Device compilation and execution limits

`validation/ptc_finite_length_device_ir.jl` passed all **six** jobs, deriving
membership from the body-kick methods: three runtimes, Float32 and Float64.
GPUCompiler device-IR validation was on, targeting sm_80/PTX 8.0, without
creating a GPU context or executing on a device. Runtime length, order and
phase-clock branches remain in the kernel arguments. Julia was 1.12.4,
CUDACore 6.3.1, GPUCompiler 2.5.3. PTX byte counts, in registry order, were
8763, 11000, 28815, 30419, 31361 and 35268. The generated hash/configuration
receipt is `result/ptc_finite_length_device_ir/receipt.toml`; the integrator
archives the evidence outside git-ignored result output.

The integrator separately ran the active GPU backend check on the RTX 4500
Ada: 39 instances, 2,000 particles, two turns and four CPU threads, including
the three new runtimes; CPU/CPU and CPU/GPU comparisons passed. Its log is
`/tmp/octopus-madx-backend-gpu-20261129.log`. This does not replace the final
registry-example rounding/precision checks or the complete campaign gate.
The unit did not independently execute CUDA or claim full-machine CUDA
tracking. Cavity fringes, radiation, modulation and reference-energy changes
remain outside these new element models.
