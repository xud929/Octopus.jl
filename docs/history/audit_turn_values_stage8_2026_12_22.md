# Closing review of turn values

## Result and scope

The most consequential error in the first joint generator was in the
matrix check. An invalid cross-power could create a full-strength
second channel with zero declared power. A numerical test for small
negative eigenvalues now operates on the dimensionless correlation
matrix. Separate review found two ways for a failed call to affect the
next one and an order-dependent error in delayed generator history.

Octopus compiles a physical specification into host maps and device
arguments. Source columns feed those maps and the optional writer.
Both collision beams may read one source. Each process evaluates
its own inputs, even a process with no particles. That puts the
mathematics, cache keys, admission checks and recorded columns in
the same [review scope](turn_values_stage8_2026_12_22_evidence/scope.md).

This was a targeted review of the stage 8 changes and the earlier
turn-value lifecycle. The [stage record](turn_values_stage8_2026_12_22.md)
gives the numerical, performance and test results. The
[guide](turn_values_stage8_2026_12_22_evidence/README.md) identifies
the source behind each run. I inspected the changed code and traced
the following interfaces. Line references refer to this stage unless
explicitly marked as the review patch or baseline.

| Decision and property | Coordinator inspection under src/ | Independent coverage and controls |
|---|---|---|
| D12, D13, D15. Bin convention and correlation | knobs/turn_noise.jl 197–597 and 673 onward, math/counter_rng.jl 593–614, tasks/BPMObserver.jl 228, tasks/turn_record.jl 146–288 | [U3](audit_turn_values_stage8_2026_12_22_unit_reports/U3_report.md). test/suite/turn_modulation.jl 694, 3803, 4596–4724 and 4872. Scalar phase reconstruction, real endpoints, complex coherence, invalid data and actual overlaps. |
| D9, D15. Sharing, loss binding, cache and seed | knobs/turn_values.jl 6–31, 310 onward, tasks/turn_plan.jl 177–224, tasks/Tasks.jl 1601–1621 and 2629 onward, tasks/strongstrong/interface.jl 5700–5796, tasks/ExecutionMeasurement.jl 130–218 and 369–388 | [U2](audit_turn_values_stage8_2026_12_22_unit_reports/U2_report.md). test/suite/task_selection.jl 447 and 1071, strong_strong.jl 163 and turn_modulation.jl 4725–4871 and 4900. An attached replacement, a seed change with and without a recompile, measurement copies and a rejected reset. |
| D2, D3, D9. History and retry | tasks/turn_buffer.jl 6–143 and 184–392, tasks/turn_plan.jl 268, tasks/Tasks.jl 2303 and tasks/strongstrong/interface.jl 4729 and 5139 | U2 and the added generator and paired retry regressions in test/suite/turn_modulation.jl and reference_preparation.jl. |
| D11, D14, D16. Provenance, signal integrity and rank agreement | tasks/turn_record.jl 67–144, tasks/RunArtifact.jl 2779–2895, lattice/toml.jl 1002–1150, tasks/Tasks.jl 1628–1686 and tasks/strongstrong/interface.jl 4549 | [U1](audit_turn_values_stage8_2026_12_22_unit_reports/U1_report.md). Offline snapshots, live source refusal, two-window HDF5 replay, legacy headers, test/mpi_program_check.jl and its parent in test/suite/mpi.jl. |

I also compared the API, design notes, examples/crab_cavity_noise.jl,
test/examples/crab_cavity_noise.jl, the validation's noise section
and the profiling driver's measured point. I checked the changed
names and arities across src/. U1–U3 read their own regions first
at b0d11cf0 and then on the intermediate patch. Their reports are
leads. The reproductions and corrections below are mine.

## Formula and test sensitivity

With Fourier coefficients X and an inverse transform divided by N,
the sum of squared samples is the sum of squared coefficients divided
by N. Complex positive frequencies have a separate conjugate, DC
and even Nyquist have none. Dividing by N once more gives mean
square and the scale in the [spectral convention](../design/spectral_turn_table.md#current-convention).
Subtracting the mean here would erase precisely the new DC term.
The DC regression checks the uncentered sum of squares, transforms
the samples back and independently obtains the signed or Gaussian
coefficient from the RNG. The live and offline diagonal-channel
controls compare the entire sequences with independent scalar lanes.

In each constant band let Z be the independently drawn channel
inputs and F the factor of the density. Expanding the product of
the two outputs and taking expectations leaves only matching input
indices, since E[Zᵢ conj(Zⱼ)] is one on the diagonal and zero
elsewhere. Thus cross-power uses the conjugate of the second
output. For Gaussian interior bins the normalized complex product
has variance one. For fixed independent phases, the diagonal
terms are constant and removing their variance can only reduce
the bound. For m independent bins the mean has standard deviation
at most 1/√m. The [independent reader](turn_values_stage8_2026_12_22_evidence/coherence.jl)
uses t = 6/√m for the two normalized powers and normalized complex
cross-power. When all three errors are bounded by t the geometric
mean of the powers lies in [1−t,1+t]. Dividing by it gives the
coherence bound (1+|ρ|)t/(1−t). Conjugating the result fails on the
second band. These statistical bounds concern the chosen finite
spectrum and seeds. They are separate from the tracking tolerances.

## Confirmed leads

* U1-1 and U1-2. The [baseline](turn_values_stage8_2026_12_22_evidence/red.log)
  admitted two delayed views of the same input prepared under
  different seeds, and impossible scalar metadata. Check the base
  source before warning or deduplicating. Validate frequency units,
  limits, labels and DC status on both read and write. The seed
  control builds two rows directly. It does not imply that every
  public retune can create such a pair.
* U1-3 and U1-4. The [intermediate run](turn_values_stage8_2026_12_22_evidence/review.log)
  raised a setindex! error in the ordered TOML writer. Append the
  ordered pair. Keep custom offline names and test both DC states
  on a machine round trip. The same run accepted a negative spectral
  delay and a joint descriptor under a scalar preset. Both now
  refuse. These were foreign metadata controls.
* U2-1. The [old summary](turn_values_stage8_2026_12_22_evidence/edgesbefore.log)
  named only the reference's spread. The judgement already used
  the larger spread. The report, test and guide now say so.
* U2-2. After three turns an undelayed generator retains just the
  last sample. Adding lags 1 then 2 gave an accepted fourth turn
  on the baseline. Reversing them refused. Binding now checks the
  committed history before expanding the working ring.
* U2-3 and U2-4. The review patch gave the same table to flat and
  pink functions under a common custom label. The second sample at
  turn zero read 7.20132e−6 instead of 1.67501e−5. Only canonical
  presets bypass sampling. A rejected storage owner also replaced
  the accepted spectrum dictionary with one at seed 2002. Restore
  it alongside the compiled entries at seed 1001. Retain the count
  of work actually performed.
* U2-5. In the [paired failure](turn_values_stage8_2026_12_22_evidence/retry-red.log)
  changing the second reference at turn 1 left the first beam's
  replacement holding the old buffer. Retrying from the entrance
  failed at turn zero. Register each replacement for cleanup before
  carrying its handles and initialize the first turn on every fill
  configuration. The test retries on new entrance coordinates.
* U3-1 through U3-3. The id check already preceded the warning.
  A Float32 overflow occurred later. Warn only after successful
  offline conversion. Change multiplication order only on overflow
  in the hertz conversion, where the original gave infinity instead
  of 2.5e307 Hz. Reject a scale that underflows to zero or a subnormal
  for positive rms. The latter originally survived the first fix.
* U3-4 and U3-5. The harness now counts the actual DC disposition
  and reports the dispersion of mean square for the flat model.
  The [first integrated run](turn_values_stage8_2026_12_22_evidence/run1.log)
  caught the missing square-root warning in the live docstring.
* U3-6. Both impossible matrices in the unit report passed on the
  review patch. A zero diagonal requires a zero row. For positive
  power, check the correlation before computing its square root
  and normalize from the supplied diagonal. The impossible
  100-fold coherence now refuses alongside the zero-power case.

## Further check after independent review

The normalization fix changed which matrix entries determine the
answer. I tried two diagonal matrices differing only by one Float64
step above 1.04 in the first power. Both powers have the same
rounded square root. The [first fingerprint](turn_values_stage8_2026_12_22_evidence/scale-red.log)
therefore matched on the factors. The weighted sums of input powers
did not match. The second table had a different digest when built
alone. The check saw one synthesis where it required two and failed
three assertions. The key now includes the original matrix at every
bin in ComplexF64, before diagonal normalization
(src/knobs/turn_noise.jl 309). The scalar case already computes its
weights from the same rounded amplitudes it fingerprints.

## Limits

The spectral implementation is host-side. The wider pass reused the
existing device, rounding, replay and distributed tests for earlier
stages. It did not rederive the collision solvers or the station maps.
No test establishes purity of arbitrary Julia callbacks. Check them
again at rebuild and require a new declaration to change the spectrum.
Window retry still requires restored entrance coordinates. Survey
admission, generator checkpoint recovery and the unresolved diagnostic
spreads remain outside this review.
