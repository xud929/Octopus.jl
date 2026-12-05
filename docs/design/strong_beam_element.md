# One strong-beam element: `GaussianStrongBeamSpec` self-contained

> Design note of the strong-beam consolidation, decided with the owner on
> 2026-11-21 and 2026-11-22 after the LinearOptics campaign
> ([`linear_optics.md`](linear_optics.md), whose open item 3 this note
> absorbs). Stage 1 is implemented by the batch this note opens
> ([record](../history/strong_beam_element_2026_11_22.md)); stage 2, the
> deprecate-and-keep batch, follows it the same day
> ([record](../history/strong_beam_element_stage2_2026_11_22.md)).

## 1. The problem

The weak-strong strong beam is two public specs for one physical object.
`ThinStrongBeamSpec` is the zero-length kick of one rigid Gaussian slice
(the 4D beam-beam lens of every code), and `GaussianStrongBeamSpec` slices it
in z, taking the thin spec as its `thin` argument. Measured before this
design (2026-11-21):

- A `GaussianStrongBeamSpec` with `ns = 1` reproduces `ThinStrongBeamSpec`
  bit for bit, for `:equal_area` and `:sqrt_density`, on a 2000-particle beam
  through one collision. The thin spec is redundant as a user-facing concept;
  what remains of it is the per-slice kernel, which is internal.
- Dispersion was attached to the wrong level. For one slice at fixed z,
  momentum dispersion only widens the transverse covariance, which a physical
  `sigma` already contains, and crab dispersion shifts the centroid by zeta
  times the slice's own z, nothing at z = 0. Both appear only with slicing:
  per-slice offsets and a per-slice conditional covariance, which the
  Gaussian element's 6×6 `covariance` route already computes. The thin spec's
  refusal of a dispersive `LinearOptics` point was therefore at a level where
  dispersion cannot mean anything.
- The footprint of the thin spec as a public name: 28 mentions in `src/`, 44
  of its kind symbol, 45 of its runtime type, 76 in the suite, 9 in
  validation scripts, 4 in examples and harnesses, its own contracts,
  effectiveness probe, CUDA luminosity route and metadata.

## 2. Decisions

- **S1 The Gaussian element is self-contained (stage 1).**
  `GaussianStrongBeamSpec{T}(; ...)` takes the thin parameters directly:
  `kbb`, `klum`, the optics as a `LinearOptics` point (`optics`, the
  recommended spelling) or as `beta`/`alpha`/`sigma` or as a 4×4
  `covariance`, with `coupling`, `center`, `angle`, `curvature` and
  `virtual_drift`, beside `ns`, `sigz`, the slice options and `hvoffset`
  (the last a deprecated spelling since stage 2, S7).
  `thin =` stays accepted and is exclusive with every thin parameter (refused
  by name beside any of them). The stored representation does not change:
  the constructor builds the `ThinStrongBeamSpec{T}` itself and stores it as
  `thin`, so every stored spec, every kick fingerprint and the runtime are
  untouched, and the new form and the `thin =` form build one spec exactly.
  `ns` stays required; `ns = 1` is the 4D case.
- **S2 A point's dispersion is consumed at the slice level.** When `optics`
  carries a nonzero `zeta` or `eta`, the constructor builds the 6×6
  covariance through `gaussian_strong_beam_covariance(transverse4,
  longitudinal2; crab_dispersion = zeta, momentum_dispersion = eta)`: the
  intrinsic transverse covariance from `beta`, `alpha`, `R` and `sigma`, and
  `longitudinal2 = diagm(sigz^2, sigma_delta^2)` from `sigz` and the new
  keyword `sigma_delta`, the strong beam's rms relative momentum spread. With
  a dispersive point `sigma` is the intrinsic (betatron) rms size and the
  physical size comes out larger by the dispersive term; without dispersion
  the two coincide and no 6×6 is built, so the spec equals today's. A
  dispersive point without `sigma_delta` is refused by name; `sigma_delta`
  without a dispersive point is refused by name, since nothing would read it;
  a dispersive point beside an explicit 6×6 `covariance` is refused by name
  (two sources of one covariance).
- **S3 Offsets: the bunch's tilt, and the user's through two functions.** A
  slice's centroid at compile is the covariance's crab slope times the slice
  centre, the bunch's own tilt (from a dispersive point's `zeta` or a given
  6×6), plus the user's stored per-slice offsets. The user's offsets are
  written by `offset_slices!(spec, shape; mode)` in place and
  `offset_slices(spec, shape; mode)` on a copy (the owner's design,
  2026-11-22, replacing an additive rule inside the constructor): `mode =
  :add` accumulates them, `:replace` resets them; `shape` is a `NamedTuple` of
  per-slice tuples, a function `z -> (x, px, y, py)` evaluated at the slice
  centres, or the crab-waveform `Dict` that `hvoffset` takes, the RF
  nonlinearity `coef (z - sum_h rel_h sin(h k z)/(h k))`. The functions store
  numbers, never a closure: the slicing is frozen into the spec
  (`slice_center`, `slice_weight`) and a stored legacy `hvoffset` is folded
  into the tuples, so the spec stays describable and `:replace` means what it
  says. The tilt is not an offset of the user's: `:replace` cannot remove it;
  removing the dispersion from the point does. No priority rule and no
  refusal: a waveform whose weights do not sum to one carries a linear tilt
  `coef (1 - sum_h rel_h) z` of its own, which is the user's to give or not
  (stated in the docstring). The constructor's `hvoffset` and
  `slice_*offset` keywords are deprecated spellings of the same stored
  offsets (they add at compile exactly as before): kept for existing scripts,
  each warning once per process (S7, stage 2).
- **S4 `ThinStrongBeamSpec` is unchanged in stage 1 and deprecated in
  stage 2.** It keeps refusing a dispersive point; the Gaussian element
  consumes the dispersion and builds the thin kernel from the per-slice
  conditional covariance. Stage 2 adds the once-per-process warning (S7) and
  nothing else: no feature is added to the thin constructor again.
- **S5 `mean` beside `center` and `angle`.** The 6-vector `mean` and the pair
  `center`/`angle` are one quantity spelled twice; until stage 2 `mean`
  replaced the thin spec's centre and angle only beside a 6×6 covariance and
  was stored unread otherwise (a silently inert request; measured on
  9d5c6ee, `thin.xo == 0` with `mean[1] = 1e-6`). Stage 1 refuses `mean`
  beside a `center` or `angle`; stage 2 makes it a deprecated spelling (S7)
  that acts as `center = (x, y, z)` and `angle = (px, py, pz)` in every
  case, through one compile-time helper for the flexible form too.
- **S6 A 6×6 covariance alone describes the strong beam (stage 2).** The
  self-contained form has one `covariance` keyword, so the thin= form's pair
  of a 4×4 kernel covariance beside a 6×6 had no spelling. With a 6×6 and no
  `beta`/`sigma`, 4×4 or point, the kernel's stored transverse covariance is
  the 6×6's transverse block; the compile replaces it by each slice's
  conditional covariance as for every 6×6, so the compiled element equals the
  one the thin= form built from any 4×4 beside the same 6×6. The same batch
  lets `ns = 1` go without `sigz` (every rule puts one slice at `z = 0` with
  weight 1, measured for all seven; `:equal_width` keeps requiring `sigz` and
  its width)
  and makes `offset_slices!` read `sigz` from a stored 6×6 as the compile
  does (a stage-1 defect: the function refused a spec that compiled).
- **S7 Deprecate and keep, never remove (owner, 2026-11-22).** The old
  spellings stay in the code for existing scripts: the `ThinStrongBeamSpec`
  constructor (both forms), the constructor keywords `hvoffset` and
  `slice_*offset`, and `mean`. Each warns once per process through a visible
  `@warn ... maxlog = 1` naming its replacement (Julia's `Base.depwarn` is
  silent unless julia runs with `--depwarn=yes`, and the point is that a
  reader learns the new form); one table feeds the warnings and the suite's
  tripwire (`_STRONG_BEAM_DEPRECATIONS` until 2026-12-02, since then the API
  migration's campaign table `_DEPRECATIONS`, its ruling D3-12). `thin =` itself is not a warned
  spelling: it is the stored form's keyword, which the validators and every
  `ElementSpec` round trip pass back; building the kernel yourself is what
  warns. Octopus's own validators and the element effectiveness contract run
  under a `ScopedValue` (`_silence_deprecations`), since their warning would
  be addressed to nobody; internal callers build the kernel through
  `_thin_strong_beam_spec`. The suite's physics tests spell the strong beam
  in the recommended form; tests of the kernel's own runtime (its drift
  models, rounding class, wrapped CUDA route) build it through the internal
  builder; one compatibility testset pins every deprecated spelling (warns
  once, silent in the scope, same spec bit for bit, the thin kind tracking
  as `ns = 1` on CPU and CUDA) for as long as the code exists.
  **Superseded by the API cleanup (owner decision 6, 2026-12-05; record
  `../history/owner_decisions_2026_12_05.md`; the batch's record
  `../history/api_cleanup_2026_12_05.md`, where the table `_DEPRECATIONS`, the
  once-per-process warning and the `_silence_deprecations` scope left with
  their last entries).** The four spellings are
  removed and refused by name with their replacement, before anything is
  built and with no warning: `ThinStrongBeamSpec` (both forms) names
  `GaussianStrongBeamSpec(...; ns = 1)`, the constructor's `hvoffset` and
  `slice_*offset` name `offset_slices!`/`offset_slices`, `mean` names
  `center` and `angle`. A keyword given `nothing` (the stored form's "none")
  passes, and the stored keys stay (`nothing` from the constructor), so the
  snapshot format is unchanged and a flexible-form or snapshot spec storing an
  `hvoffset` or a `mean` still compiles; the class form carries a template's
  stored offsets past the constructor. The owner's ruling of the same day
  (decision 11 (2)): the `:thin_strong_beam` kind stays ONLY as the Gaussian's
  stored kernel (`ElementMeta.stored_kernel_of`); a standalone one in a line
  or a task is refused by name at the `LineEntry` constructor and the tasks'
  `_element_tuple`, and the flexible form of a kernel missing what the
  constructor derives is refused by name at `thin =` and at the compile.
- **S8 The scale is the bunch's, derived from the beam the task tracks
  (owner, 2026-11-27).** `kbb = charge_weak * charge * npart * r0_weak *
  mc2_weak / E0_weak` and `klum = npart * npart_weak / n_macro` fold the
  TRACKED beam into the element, so typed into a spec they put a weak beam
  and a run size into every machine snapshot
  (`../history/weak_strong_machine_description_example_2026_11_27.md`,
  section 3). The strong beam stores its scale in ONE of two forms. The
  physics form, `charge` and `npart` of the strong bunch, lives on the
  ELEMENT (`GaussianStrongBeamSpec`; a placement override reaches it), the
  kernel it builds carrying no scale: the compile derives both numbers from
  the factors `execute!(task, beam)` puts in scope (`_STRONG_BEAM_FACTORS`:
  the beam's `charge`, `r0`, `mc2`, `E0` and `npart`, whether `npart` was
  given, whether it carries a reference, `Beam.n_global` -- the WHOLE beam's
  count, every rank's under a multi-process policy -- and the backend), with
  the strong-strong task's R5 checks (a zero or non-finite factor on either
  side refused by name; a reference-built beam without `npart` refused; a
  flat one warned once), keys the task's compiled line on those factors when
  the line holds such a beam (another beam recompiles; a scale-independent
  line never does, as a knob-independent line does not recompile when a knob
  moves), and records the resolved scales in the `:strong_beam_scale`
  receipt of every `execute!`, beside the beam's factors (since API migration
  stage 6 the factors' `E0` is the beam's CONSTRUCTION energy, the frozen
  energy the scales read, and the receipt's `weak.E0_current` is the beam's
  current reference energy beside it; the compile key leaves `E0_current`
  out, so a moved reference alone recompiles nothing). A compile with no
  beam in scope (`compile_runtime(spec)` alone, `execute!` on a bare
  representation) is refused by name with the remedy. The explicit form,
  `kbb` with `klum` (default 1), is kept and not deprecated: kick scans and
  unit tests need a scale without a physical beam (98 constructor sites of
  the suite, the response study's `OCTOPUS_KBB_SCALE`), and it stays on the
  kernel as every spec before S8 stored it. Both forms on one spec, or on the
  element and its kernel (an override of `npart` on an explicit placement),
  are two sources and refused. The products associate as the weak-strong
  examples typed them (`q_w * q_s * N_s * r0 * mc2 / E0`), so a physics-form
  spec compiles bit for bit to what those scripts computed; the strong-strong
  R5 derivation associates `r0` before `npart` and is left alone. The
  registry examples stay explicit, because the metadata validator compiles
  them with no beam; the parameter-effectiveness contract decides `charge`
  and `npart` through a coupled move to the physics form compiled under the
  probes' fixed tracked-beam factors (`_STRONG_BEAM_PROBE_FACTORS`, read by
  `_element_metadata_probe` for the two kinds and by no user compile); the
  deprecated thin kind takes both forms. The
  weak-strong `klum` divides by the beam's INITIAL whole count, as the scripts
  always did; the strong-strong soft-Gaussian and spectral solvers divided by
  the LIVE count until the owner's ruling of 2026-11-28 made the whole count
  the framework's one convention
  (`../history/strong_strong_loss_convention_2026_11_28.md`).

## 3. Stages

1. Stage 1 (9d5c6ee): S1-S5 with `offset_slices!` and `offset_slices`; the
   examples, harnesses, validation and profiling scripts move to the
   self-contained form; the help and docstrings present it as the one
   strong-beam element.
2. Stage 2 (the batch after it, same day): S5's active `mean`, S6 and S7; the
   suite and the remaining validation scripts off the deprecated spellings,
   with the compatibility testset; the weak-strong physics and performance
   measured unchanged before and after on CPU threads, MPI and CUDA
   ([record](../history/strong_beam_element_stage2_2026_11_22.md)). `ns`
   stays required (owner).
3. Stage 3 (2026-11-27/28): S8, the derived scale -- the physics form on
   both kinds, the compile keyed on the tracked beam, the receipt, the
   refusals; the examples, the harness, the BBSCL comparison and the
   profiling drivers moved to the physics form (bit for bit the same runs);
   the machine-description example's snapshot rewritten without a run
   quantity ([record](../history/strong_beam_derived_scales_2026_11_28.md)).
4. Nothing scheduled. Removing the deprecated spellings is the owner's
   decision alone and is not planned; a turn-dependent offset through a
   scheduled task action (never the element) remains a candidate, as the
   turn-modulation design already provides for cavities.

## 4. Verification of stage 1

The new form against `thin =` for the examples' parameters, bit for bit
(`params`, the compiled kernel, the tracked coordinates);
`validation/strong_beam_kick_fingerprint.jl` unchanged; the dispersive point
against the explicit 6×6 built by `gaussian_strong_beam_covariance`, bit for
bit; the two offset functions (`:add` accumulating, `:replace` resetting the
user's part, the tilt untouched, a stored `hvoffset` folded, every shape and
every refusal by name); `validate_element_metadata()`, both `element_help`
forms; the full gate with CUDA active (the kernels are unchanged, the CUDA
arm runs the backend-consistency script). Stage 2's verification and the
neighbour audit that followed it are in their records
([stage 2](../history/strong_beam_element_stage2_2026_11_22.md),
[audit](../history/audit_strong_beam_element_2026_11_22.md)).
