# U2. Weak Gaussian evaluator selection

This reading unit targets the opening tree `0ca058ed`. The question is
whether a field selector could disappear between the public constructor,
covariance rebuilds, the kicks and their receipts. The following leads
describe the opening behavior and risks for a new selector. They do not
claim a fix, rank an evaluator or certify the final implementation.

## Coverage and controls

I read `src/elements/strong_beam.jl:1–3550` and
`src/track/strong_beam_track.jl:1–984` in full. The additional reads below
target specific callers and tests. I used source searches for the runtime
constructors, launch sites and consumers in `src/` and their checks in
`test/`. I ran one-thread CPU reproductions from the project root with
Julia 1.12.4, a private first depot and one BLAS thread. The probe uses the
existing effectiveness point, then the older GL24 specialization from
`docs/history/gaussian_2026_12_28_evidence/{candidate.jl,live/response_variant.jl}`
in a scratch process. This last part measures sensitivity to that earlier
candidate only. The initial diagnostic tried to read `thin` directly from
a misaligned wrapper and failed. The recorded probe descends through
`inner` and leaves the wrapper in the tracked map.

### LEAD U2-1 [moderate, confidence high] src/elements/strong_beam.jl:1244
Claim: Storing a requested evaluator alone gives an apparent choice under the opening API.
Mechanism: Constructor keyword forwarding at 1044 and 1244 retains arbitrary metadata. The warning at `src/knowledge/Knowledge.jl:298–313` fires once per kind and key set. Neither the compile at 1369–1436 nor the default CPU or CUDA kick reads the stored symbol. Registering the key without its consumer would remove that warning.
Repro: Run `julia --project=. -t1 probe.jl` from the root with the path to the probe. At η = 0.005 and 0.6, both `:quadrature` and `:unsupported` are present in the spec and leave all six coordinates identical to the omitted request. Check the first two groups before the experimental specialization.

### LEAD U2-2 [moderate, confidence high] src/contracts/Contracts.jl:5792
Claim: The ordinary effectiveness point cannot discriminate the guarded GL24 route.
Mechanism: The tilt-sensitive probe at 5758–59 and 5792–93 uses a two-to-one size ratio. Its η is 0.6 at every collision point. This always takes the old candidate's standard branch. The per-key baseline at 5997–6017 and 6587–6616 can retain that tilt probe and give the selector its own near-round point. The coverage check at `test/suite/contracts_metadata.jl:111–119` derives those keys.
Repro: Compare both groups in `probe.jl` before and after loading the candidate. The ordinary fixture gives identical six-vectors. With σy = 2 mm and σx = σy √(1.005/0.995), py changes from −0.021715486962897167 to −0.021715486962897157. This is weak evidence under the 1e−12 reporting floor at 5845. Also check an independent force and covariance response on each backend and inject loss of the selector at the kick.

### LEAD U2-3 [moderate, confidence high] src/elements/strong_beam.jl:1381
Claim: The scale log alone cannot count every accepted Gaussian runtime.
Mechanism: A compiled `thin=` carries its own scale and bypasses both scale resolution routes at 1381–83. The task reads the log at `src/tasks/Tasks.jl:2165–73`. The wrapper-aware ordered walk at 4446–49 and `src/track/strong_beam_track.jl:17–29` can instead report every live Gaussian occurrence. The existing artifact-only collection at `src/tasks/Tasks.jl:2217` does not run when output is off.
Repro: In `probe.jl`, compile the same one-slice source with the kernel spec and with the compiled kernel under a scoped scale log. The log counts are 1 and 0 respectively, and both maps agree exactly.

### LEAD U2-4 [moderate, confidence high] src/lattice/toml.jl:1387
Claim: Adding an unconditional field to the Gaussian constructor replay record would invalidate earlier dynamic snapshots.
Mechanism: `src/elements/strong_beam.jl:1070–78` records the original dynamic inputs. The reader at `src/lattice/toml.jl:1377–89` requires the replayed record to have exactly the same ordered keys. A defaulted selector can be omitted in that record for old files. Read the effective selector from the outer spec, since placement overrides can supersede the original choice.
Repro: The 24-key record in `probe.jl` round-trips exactly on the opening tree and its keys differ after an unconditional `field_evaluator` insertion. Generate the two old snapshots on the opening tree with `julia --project=. -t1 snapshot.jl`. Run the same script with argument `read` to exercise only readback on a later tree. The baseline suite case is `test/suite/lattice_machine.jl:7893–7916`.

## Paths to check on a changed tree

- Keep a single outer selector for both `thin=` and self-contained forms.
  The constructor excludes kernel-specific settings at 1101–26. The
  conditional covariance replaces the thin runtime at 1394–97 and
  2556–62. Turn-varying covariance rebuilds the moments at 3096–99 and
  the outer runtime at 3153–83. A fixed selector can follow the outer
  runtime as an isbits type tag, just as slice angles use a type
  parameter. `src/tasks/turn_plan.jl:37–60` excludes Symbol-valued fields
  from numeric turn variation by schema.
- The CPU calls in `src/elements/strong_beam.jl:1458,1496` and
  `src/track/strong_beam_track.jl:172` meet at the thin track body,
  then the centroid and covariance kick at 1508–16 and 1706–86 of the
  element. Passing the selector outside the thin payload avoids mutating
  a shared kernel. An isolated pass, plain coordinate traversal and
  luminous traversal each need their own numerical witness.
- In `src/track/strong_beam_track.jl` the bare CUDA argument tuple
  at 584–89 feeds 229–66. The wrapped launch at 678–91 uses a separate
  adapted view at 402–13, 477–85 and 433–51. Both reach the same
  thin and centroid helpers at 753–88. Retain host coupling preflight
  at 364–85. For a wrapped line with two varying covariances, 380
  deliberately reverts to the device branch. Keep the moment argument
  first on both covariance helpers so `:variable` forwarding at
  `src/elements/strong_beam.jl:3086–93` still applies.
- Coupled kicks at `src/elements/strong_beam.jl:1745–73` and
  `src/track/strong_beam_track.jl:811–38` have two bypasses of the
  principal response. At zero eigenvalue gap they use the round
  Hessian. At positive η below the inner bound they use a series on
  the original gap. Exercise each route and the uncoupled axis swap
  at 2260–69 and 966–75 respectively. The centroid derivative, mixed
  covariance response and post-kick liveness mask must survive selection.
- A configured quadrature algorithm can still evaluate the standard
  formula outside its support. The decision depends on the particle's
  drifted coordinates and transported covariance. The class guards
  at 1318–66 use the rounding reader's reference beam, so they cannot
  certify which branch ran. Distinguish an effective guarded algorithm
  from any measured branch counts. Keep the BigFloat reference
  independent. The widening at `src/contracts/Contracts.jl:2696–2707,
  2730–48` carries stored symbols across precision changes.

I did not run a Julia suite, GPU, MPI, timing comparison or the new
implementation. These checks belong to the coordinator. The numerical
lead measures only a single wrapped CPU point and has no authority over
the smooth transition or default accuracy defects.
