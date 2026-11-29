# Full-gate skipped and expected-broken checks

Gate exit code: 0. See full_gate.log for original context.

Summary rows with a nonzero Broken count (Julia uses this column for both explicit skips and expected-broken assertions):

- CUDA coverage status: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 2, "Total": 3, "name": "CUDA coverage status"}
- The deprecated CUDA LumpedRad route draws from the counter RNG: 1 Broken/skipped; recorded row {"Broken": 1, "Total": 1, "name": "The deprecated CUDA LumpedRad route draws from the counter RNG"}
- The CUDA elementwise walker has one implementation and the deprecated LumpedRad route runs the fused kernel (F-102, F-104): 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 11, "Total": 12, "name": "The CUDA elementwise walker has one implementation and the deprecated LumpedRad route runs the fused kernel (F-102, F-104)"}
- Deprecated strong-beam spellings stay alive (docs/design/strong_beam_element.md, stage 2): ThinStrongBeamSpec, constructor hvoffset and slice_*offset, mean: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 51, "Total": 52, "name": "Deprecated strong-beam spellings stay alive (docs/design/strong_beam_element.md, stage 2): ThinStrongBeamSpec, constructor hvoffset and slice_*offset, mean"}
- Misalignment maps: 2 Broken/skipped; recorded row {"Broken": 2, "Pass": 26, "Total": 28, "name": "Misalignment maps"}
- Aperture ids thread through the frame wrappers and kept-whole lines: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 30, "Total": 31, "name": "Aperture ids thread through the frame wrappers and kept-whole lines"}
- Spectral turn table: the producer through the consumer and the recorder: 2 Broken/skipped; recorded row {"Broken": 2, "Pass": 79, "Total": 81, "name": "Spectral turn table: the producer through the consumer and the recorder"}
- Turn modulation: the RF cavity by the same wrap: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 141, "Total": 142, "name": "Turn modulation: the RF cavity by the same wrap"}
- Precision policy of the modulated cavities and the radiation element: the Float64 floor and the by-name refusal of a mismatched beam: 2 Broken/skipped; recorded row {"Broken": 2, "Pass": 61, "Total": 63, "name": "Precision policy of the modulated cavities and the radiation element: the Float64 floor and the by-name refusal of a mismatched beam"}
- One precision rule: every element kind declares its beam type, a mismatched beam is refused by name on both backends, and every kind has a typed form: 2 Broken/skipped; recorded row {"Broken": 2, "Pass": 553, "Total": 555, "name": "One precision rule: every element kind declares its beam type, a mismatched beam is refused by name on both backends, and every kind has a typed form"}
- Cross-backend rounding classes declared per kind and checked by measurement, and the marker completes the one precision rule: 2 Broken/skipped; recorded row {"Broken": 2, "Pass": 133, "Total": 135, "name": "Cross-backend rounding classes declared per kind and checked by measurement, and the marker completes the one precision rule"}
- The luminosity tree reduction's power-of-two guard is enforced: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 14, "Total": 15, "name": "The luminosity tree reduction's power-of-two guard is enforced"}
- A launch config a bare collide! cannot apply is not discarded silently: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 4, "Total": 5, "name": "A launch config a bare collide! cannot apply is not discarded silently"}
- Solver option effectiveness: 2 Broken/skipped; recorded row {"Broken": 2, "Pass": 7, "Total": 9, "name": "Solver option effectiveness"}
- CUDA surveyed cavity matches CPU within its derived rounding class: 1 Broken/skipped; recorded row {"Broken": 1, "Total": 1, "name": "CUDA surveyed cavity matches CPU within its derived rounding class"}
- CUDA tracks a wrapped strong beam elementwise and matches CPU within its declared rounding class: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 30, "Total": 31, "name": "CUDA tracks a wrapped strong beam elementwise and matches CPU within its declared rounding class"}
- A CUDA beam is the CPU beam of the same seed and stream, bit for bit: 1 Broken/skipped; recorded row {"Broken": 1, "Total": 1, "name": "A CUDA beam is the CPU beam of the same seed and stream, bit for bit"}
- Bounded Beam preserves backend and policy semantics and the Gaussian default: 4 Broken/skipped; recorded row {"Broken": 4, "Pass": 14, "Total": 18, "name": "Bounded Beam preserves backend and policy semantics and the Gaussian default"}
- Uniform and grid beams track through a sliced weak-strong collision on CPU and CUDA: 2 Broken/skipped; recorded row {"Broken": 2, "Pass": 4, "Total": 6, "name": "Uniform and grid beams track through a sliced weak-strong collision on CPU and CUDA"}
- Particle tunes: independent dense maps, runtime variants and backend precision: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 69, "Total": 70, "name": "Particle tunes: independent dense maps, runtime variants and backend precision"}
- Phase-space reset: independent one-turn oracle on CPU and CUDA: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 130, "Total": 131, "name": "Phase-space reset: independent one-turn oracle on CPU and CUDA"}
- Slicing degenerate conventions and the spectral charge tripwire: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 8, "Total": 9, "name": "Slicing degenerate conventions and the spectral charge tripwire"}
- CUDA equal_area histogram matches the CPU membership rule: 1 Broken/skipped; recorded row {"Broken": 1, "Total": 1, "name": "CUDA equal_area histogram matches the CPU membership rule"}
- Machine description: every registered kind expands through @elements, derived from the registry: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 159, "Total": 160, "name": "Machine description: every registered kind expands through @elements, derived from the registry"}
- Strong-strong lines bind the survey, the apertures and the reference chain as a TrackingTask line does: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 46, "Total": 47, "name": "Strong-strong lines bind the survey, the apertures and the reference chain as a TrackingTask line does"}
- Tasks and turn modulation follow-ups: receipts after the refusals, one warning per cause, apertures inside a bare line, frozen tables and preset names, once-per-execute! walks, the stream registry's bounds: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 129, "Total": 130, "name": "Tasks and turn modulation follow-ups: receipts after the refusals, one warning per cause, apertures inside a bare line, frozen tables and preset names, once-per-execute! walks, the stream registry's bounds"}
- Turn modulation: the one-particle probe verifies the loop per harmonic: 2 Broken/skipped; recorded row {"Broken": 2, "Pass": 169, "Total": 171, "name": "Turn modulation: the one-particle probe verifies the loop per harmonic"}
- Every raw CUDA PIC launch site is pinned and its kernel fits the device thread ceiling: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 65, "Total": 66, "name": "Every raw CUDA PIC launch site is pinned and its kernel fits the device thread ceiling"}
- The hybrid's inert PIC options are one table its refusals and its report both read (F-44): 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 78, "Total": 79, "name": "The hybrid's inert PIC options are one table its refusals and its report both read (F-44)"}
- The CUDA spectral workspace gives the same mesh-width advisory as the CPU one (F-34): 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 5, "Total": 6, "name": "The CUDA spectral workspace gives the same mesh-width advisory as the CPU one (F-34)"}
- The multi-process seam runs under an MPI launcher: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 10, "Total": 11, "name": "The multi-process seam runs under an MPI launcher"}
- The developer harnesses run divided under an MPI launcher: 3 Broken/skipped; recorded row {"Broken": 3, "Pass": 7, "Total": 10, "name": "The developer harnesses run divided under an MPI launcher"}
- Slice moments are a function of the beam, not of the launch geometry: 1 Broken/skipped; recorded row {"Broken": 1, "Total": 1, "name": "Slice moments are a function of the beam, not of the launch geometry"}
- A launch the device accepts but the kernel cannot run: 1 Broken/skipped; recorded row {"Broken": 1, "Total": 1, "name": "A launch the device accepts but the kernel cannot run"}
- The wavefront bounds reduction is exact at every block size, warp multiple or not: 1 Broken/skipped; recorded row {"Broken": 1, "Total": 1, "name": "The wavefront bounds reduction is exact at every block size, warp multiple or not"}
- Offset beams see the same CUDA PIC kick at field_threads=100 and 128: 1 Broken/skipped; recorded row {"Broken": 1, "Total": 1, "name": "Offset beams see the same CUDA PIC kick at field_threads=100 and 128"}
- A field thread count the device accepts but the bounds kernel cannot run is capped, not fatal: 1 Broken/skipped; recorded row {"Broken": 1, "Total": 1, "name": "A field thread count the device accepts but the bounds kernel cannot run is capped, not fatal"}
- Contract coverage guards: declared kinds, solver tree, broken baselines, unrun contracts: 2 Broken/skipped; recorded row {"Broken": 2, "Pass": 111, "Total": 113, "name": "Contract coverage guards: declared kinds, solver tree, broken baselines, unrun contracts"}
- A task re-run on the other backend reallocates its loss record: 1 Broken/skipped; recorded row {"Broken": 1, "Total": 1, "name": "A task re-run on the other backend reallocates its loss record"}
- Lattice cells track and stay symplectic: 3 Broken/skipped; recorded row {"Broken": 3, "Pass": 41, "Total": 44, "name": "Lattice cells track and stay symplectic"}
- CUDA :equal_count is equal-count even when z has ties: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 3, "Total": 4, "name": "CUDA :equal_count is equal-count even when z has ties"}
- The CUDA spectral Dirichlet box honours allow_lost_particles: 1 Broken/skipped; recorded row {"Broken": 1, "Total": 1, "name": "The CUDA spectral Dirichlet box honours allow_lost_particles"}
- Lost-particle masking agrees between CPU and CUDA: 1 Broken/skipped; recorded row {"Broken": 1, "Total": 1, "name": "Lost-particle masking agrees between CPU and CUDA"}
- Gathered CUDA PIC routes carry pz; :node refuses silent degradation: 1 Broken/skipped; recorded row {"Broken": 1, "Total": 1, "name": "Gathered CUDA PIC routes carry pz; :node refuses silent degradation"}
- CUDA last_luminosity is the final turn's value, as on CPU: 1 Broken/skipped; recorded row {"Broken": 1, "Total": 1, "name": "CUDA last_luminosity is the final turn's value, as on CPU"}
- CUDA luminosity reduces on the device and honors the live mask: 1 Broken/skipped; recorded row {"Broken": 1, "Total": 1, "name": "CUDA luminosity reduces on the device and honors the live mask"}
- Fused CUDA moment row matches the CPU fold on every liveness path: 1 Broken/skipped; recorded row {"Broken": 1, "Total": 1, "name": "Fused CUDA moment row matches the CPU fold on every liveness path"}
- The straight drift's radicand is the source's fusion on both backends (fix batch 3b): 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 6, "Total": 7, "name": "The straight drift's radicand is the source's fusion on both backends (fix batch 3b)"}
- Aperture losses are identical on CPU and CUDA: 1 Broken/skipped; recorded row {"Broken": 1, "Total": 1, "name": "Aperture losses are identical on CPU and CUDA"}
- Turn modulation: CPU/CUDA identity and the device conversion: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 1, "Total": 2, "name": "Turn modulation: CPU/CUDA identity and the device conversion"}
- Solenoid agrees on CPU and CUDA: 1 Broken/skipped; recorded row {"Broken": 1, "Total": 1, "name": "Solenoid agrees on CPU and CUDA"}
- A Float32 beam with an artifact reuses its loss record across execute! calls: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 20, "Total": 21, "name": "A Float32 beam with an artifact reuses its loss record across execute! calls"}
- CUDA GaussianPIC coupled subtraction matches CPU: 1 Broken/skipped; recorded row {"Broken": 1, "Total": 1, "name": "CUDA GaussianPIC coupled subtraction matches CPU"}
- domain_factor is finite at construction and an overflowed box names it (F-38): 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 13, "Total": 14, "name": "domain_factor is finite at construction and an overflowed box names it (F-38)"}
- Dropped spectral charge is recorded in a receipt, not only in a warning (F-36): 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 9, "Total": 10, "name": "Dropped spectral charge is recorded in a receipt, not only in a warning (F-36)"}
- The CUDA spectral luminosity allocates no per-pair device temporaries (F-40): 1 Broken/skipped; recorded row {"Broken": 1, "Total": 1, "name": "The CUDA spectral luminosity allocates no per-pair device temporaries (F-40)"}
- CUDA routes record the pair schedule for every solver: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 1, "Total": 2, "name": "CUDA routes record the pair schedule for every solver"}
- The spectral pair-schedule receipt has one shape on every route and backend (F-39): 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 9, "Total": 10, "name": "The spectral pair-schedule receipt has one shape on every route and backend (F-39)"}
- CUDA GPU-only block: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 1, "Total": 2, "name": "CUDA GPU-only block"}
- CUDA GaussianPIC honours green_cache=:slice_pair: 1 Broken/skipped; recorded row {"Broken": 1, "Total": 1, "name": "CUDA GaussianPIC honours green_cache=:slice_pair"}
- CUDA GaussianPIC emits PIC phase timing records: 1 Broken/skipped; recorded row {"Broken": 1, "Total": 1, "name": "CUDA GaussianPIC emits PIC phase timing records"}
- CUDA PIC parity across every execution route: 1 Broken/skipped; recorded row {"Broken": 1, "Total": 1, "name": "CUDA PIC parity across every execution route"}
- PIC :standard alignment tie is resolved by rule, not by rounding noise: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 40, "Total": 41, "name": "PIC :standard alignment tie is resolved by rule, not by rounding noise"}
- PIC green_type=:lattice: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 10, "Total": 11, "name": "PIC green_type=:lattice"}
- Dropped PIC charge reaches a reader: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 18, "Total": 19, "name": "Dropped PIC charge reaches a reader"}
- Slice moments choose the solver's working precision on both backends: 1 Broken/skipped; recorded row {"Broken": 1, "Total": 1, "name": "Slice moments choose the solver's working precision on both backends"}
- The wavefront Gaussian route applies the solver's min_sigma, not the beam's rounding of it (F-29): 1 Broken/skipped; recorded row {"Broken": 1, "Total": 1, "name": "The wavefront Gaussian route applies the solver's min_sigma, not the beam's rounding of it (F-29)"}
- PIC-family luminosity returns Float64 on every backend and precision: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 8, "Total": 9, "name": "PIC-family luminosity returns Float64 on every backend and precision"}
- Flipping gaussian_when_luminosity moves luminosity and nothing else: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 4, "Total": 5, "name": "Flipping gaussian_when_luminosity moves luminosity and nothing else"}
- The spectral rms and Dirichlet box are bit-identical across backends: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 1, "Total": 2, "name": "The spectral rms and Dirichlet box are bit-identical across backends"}
- The gpic direct collide! stamps real turns on CUDA: 1 Broken/skipped; recorded row {"Broken": 1, "Total": 1, "name": "The gpic direct collide! stamps real turns on CUDA"}
- Slice geometry is bit-identical across backends: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 2, "Total": 3, "name": "Slice geometry is bit-identical across backends"}
- CUDA-requiring validation scripts run in the gate's CUDA arm: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 176, "Total": 177, "name": "CUDA-requiring validation scripts run in the gate's CUDA arm"}
- Observer finalizers, BPM noise keys, and the schedule planner: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 2013, "Total": 2014, "name": "Observer finalizers, BPM noise keys, and the schedule planner"}
- The run artifact records the realised turn modulation: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 259, "Total": 260, "name": "The run artifact records the realised turn modulation"}
- A Float32 beam's BPM centroid accumulates in Float64, as the moment observer does: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 5, "Total": 6, "name": "A Float32 beam's BPM centroid accumulates in Float64, as the moment observer does"}
- The coordinate snapshot copies npart particles, not the beam: 1 Broken/skipped; recorded row {"Broken": 1, "Pass": 7, "Total": 8, "name": "The coordinate snapshot copies npart particles, not the beam"}
- Machine composition: structural nesting preserves available CUDA consumers: 1 Broken/skipped; recorded row {"Broken": 1, "Total": 1, "name": "Machine composition: structural nesting preserves available CUDA consumers"}

All skip/unrun announcements from the raw log:

```text
┌ Info: NO CUDA DEVICE: the GPU half of this suite did NOT run.
│ Every CUDA-gated testset was skipped, including all CPU/CUDA parity
│ checks; each reports itself as Broken/skipped in the summary below.
Stage 8 registers TwissExternalReferenceContract: description, supertype, export, docstring, registry, snapshot, kwarg rejection, skipped path |   11     11  4.9s
┌ Info: the MPI launcher could not run the probe child; the probe's MPI arm was NOT exercised
┌ Info: the MPI child could not run; the MPI seam was NOT exercised
┌ Info: the MPI launcher could not run a harness child; the harness MPI branch was NOT exercised
┌ Info: the MPI launcher could not run a harness child; the harness MPI branch was NOT exercised
┌ Info: the MPI launcher could not run a harness child; the harness MPI branch was NOT exercised
│   rp.status = :skipped
│   rp.message = "CPU configuration checks passed; CUDA effectiveness was skipped: CUDA backend requested, but no functional CUDA device is visible to Julia."
    NO CUDA DEVICE: the gate's CUDA arm did not run these CUDA-requiring scripts:
[ Info: CUDA SKIP: machine-description tracking and strong-strong nesting parity require a visible CUDA device
```

CUDA numerical checks, device IR execution and GPU performance were not verified. The initial device probe records the actual environment; owner authorization did not supply device visibility.
