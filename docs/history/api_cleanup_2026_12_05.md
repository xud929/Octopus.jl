# The API cleanup: every replaced spelling removed, the thin cavities' single reference input (2026-12-05)

**Status (2026-12-05): done, gated green (section 6).** Plan step 2 of the owner's decisions of 2026-12-04/05
([record](owner_decisions_2026_12_05.md), decisions 6, 4, 5, 9b, 10, 11 (1, 2, 4)), carried out
under the handoff the owner approved on 2026-12-05 in one interview (`../HANDOFF.md`, section 8;
committed as `3e67513`). Four implementation units in worktrees, one integrator, an independent
neighbour review in two halves, one fix commit for its leads, one gate (section 6). Commits: the
units `835467a` (U2), `8e927f6` (U1), `a2e681c` (U4), `05a3d46` (U3); the integration `05f5f66`
(the deprecation machinery and the `Beam` keyword `seed`) and `5be9a7a` (the registry snapshot);
the review's fixes with this record and the ledger `716c52a`; two test commits the diagnostic run
and a CUDA check found, `d63c51f` and `1593416`; the gate on `1593416`, green (section 6).

## 1. What landed

Every removed spelling is refused by name: the message names the spelling, writes the replacement
out and says "removed in the API cleanup (owner decision 6, 2026-12-05)", one string for every
message (`_REMOVED_IN_API_CLEANUP`, src/knowledge/Knowledge.jl), and nothing is built, claimed,
drawn, activated or warned before the refusal.

- **U1, the beam and the radiation element** (`8e927f6`). The `Beam` keyword `sigma` (every
  distribution and policy form: `emit = sigma .^ 2 ./ beta`), the property `beam.params`
  (`beam.reference` and `beam.npart`), a two-component `alpha` (the neutral `(0, 0)` of the
  bounded and grid forms included: `(αx, αy, 0)`), and the `LumpedRadSpec` keyword `sigma`
  (untyped, typed and class forms); the helpers embodying the retired rules went
  (`_beam_alpha`, `_beam_params_view`, the `:sigma` route and "not both" check of
  `_beam_normalization`). Every `sigma` site of `test/`, `validation/`, `profiling/` and
  `examples/` spells `emit`, stage 7's 35 kept sites included (section 5). The live copies of the
  API-migration instruments (`validation/api_migration_{preservation,ramp_preservation,
  acceleration_baseline,existing_driver}.jl`, `profiling/machine_description_parity.jl`) spell
  only current forms; none was retired, since three run in the gate's CUDA arm and each keeps a
  purpose (the same-tree controls; decision 7a's witness); their version gates whose archive
  branch spells a refused form went; the history copies are untouched. The STORED `sigma` of a raw
  radiation spec or an older snapshot still compiles (section 2, item 4).
- **U2, tracking, policies and tasks** (`835467a`). The backend-tag `track!` (CPU and CUDA tags,
  with or without a context; the CUDA strong-beam launch, itself a public backend-tag spelling
  that never warned, is renamed `_track_strong_beam_cuda!`), a positional execution policy to
  `track!` (the `(policy, ctx)` form included), `GPUExecutionPolicy` (the type, its adapter,
  schema, report and the `:deprecated` configuration status; the exported name stays as a function
  refusing every call with the `CUDAExecutionPolicy` spelling filled in, so it leaves the
  snapshot's execution policies and stays in its exported API), and the `TrackingTask` keywords
  `actions` and `observers` (aliases of `hooks`). `configuration_report(task)` on both task kinds
  through one resolution shared with `execute!` (`_with_default_beam`,
  `_with_strong_strong_beams`; decision 9b).
- **U3, the thin cavities** (`05a3d46`). `ThinRFCavitySpec` and `ThinAcceleratingCavitySpec`
  take `gamma0` beside `strength`, or the energy (`e0` with `mc2`, or `reference`) beside
  `voltage`; `beta0` is derived at compile and the compiled cavity keeps both. The pair, `beta0`
  alone and `beta0` beside `voltage` or `reference` are refused on every route into a cavity's
  stored reference (the constructor forms, the flexible form, an assignment or placement override,
  `with_overrides`, the TOML element tables and member overrides, `set_param!` at compile). The
  pair checks went (`_check_reference_pair`, `_REFERENCE_PAIR_TOLERANCE`, the compile's pair check,
  `_rf_stored_unit`); the ramp guard reads `gamma0`; a knob energy below the rest energy is refused
  by name through `reference_beta`'s guard (decision 11 (1)); a stored reference key the route
  never reads is refused at compile (until then silently ignored). The prepared ramp route's
  boxed plan segment is gone (section 5).
- **U4, the strong beam and the registry** (`a2e681c`). `ThinStrongBeamSpec` (both forms) and
  the `GaussianStrongBeamSpec` keywords `hvoffset`, `slice_*offset` and `mean`; physics tests
  spell the Gaussian's own parameters, `ns = 1` pinned bit for bit against the kernel on CPU and
  CUDA. `:thin_strong_beam` is the Gaussian's stored kernel only (the owner's ruling, section 2):
  `ElementMeta.stored_kernel_of` declares it, checked by `validate_element_metadata`; a standalone
  kernel is refused at the two points every route passes (the `LineEntry` constructor and the
  tasks' `_element_tuple`; thirteen routes tested, every one accepted it before); the registry
  sweeps read the flag; the snapshot format is unchanged and
  `examples/weak_strong_machine_description.toml` reads back. An incomplete flexible kernel is
  refused by name at `thin =` and at compile instead of a `KeyError` (decision 11 (2)).
  `register_element_meta!` refuses a kind's claim on a friendly type another kind owns before
  anything is written (decision 10); the U12-8 control has a scratch type of its own.
  `examples/strong_strong_tracking.jl` spells electron beam 1, radiation 2, proton beam 3
  (decision 11 (4)).
- **The integration** (`05f5f66`, `5be9a7a`). With the units' last entries gone, the deprecation
  table `_DEPRECATIONS`, its warning `_deprecated` and the validators' silencing scope
  (`_SILENCE_DEPRECATIONS`, `_silence_deprecations`) were removed; the suite's coverage tripwire
  became a pin of their absence and of a metadata validator that prints no deprecation. The
  `Beam` keyword `seed` was removed (section 2, item 2). The registry snapshot was regenerated on
  the merged tree (two lines: `GPUExecutionPolicy` leaves the execution policies;
  `:thin_strong_beam` is listed as the Gaussian's stored kernel).

## 2. Decisions taken in the session

1. **The owner's ruling at the interview (decision 11 (2)).** The decision retired
   `:thin_strong_beam` "unless an internal use is found"; the check before the interview found it:
   the Gaussian strong beam stores its per-slice kernel as an `ElementSpec{:thin_strong_beam}`.
   The owner ruled the kind stays only as that stored kernel (`../HANDOFF.md`, section 8, item 5).
2. **The `Beam` keyword `seed`.** A deprecated spelling that warned through a bare `@warn` outside
   the deprecation table, so the decision's census missed it; found by the integration's grep of
   `src/` for `deprecat` and removed by decision 6's rule ("every replaced spelling removed now"),
   refused by name with `set_global_rng!(seed = ...)` and `rng_id`. The same census found the
   explicit `rng`, which the docstring calls a convenience and two comments call deprecated: not
   decided here, a `todo.md` row for the owner.
3. **The units' split.** The handoff's four units, with the items regrouped by file to cut merge
   conflicts: the beam's `alpha` moved from U2 to U1 (both in `Beam.jl`), the strong beam's four
   spellings from U1 to U4 (all in `strong_beam.jl`), and the live API-migration instruments to U1
   alone. Recorded here; the owner approved four units, not their content.
4. **The stored forms of removed spellings: two rules, one question for the owner.** U3 refuses the
   cavities' `beta0` on every route, older snapshots included (`beta0` is no parameter any more);
   U1 and U4 kept the radiation `sigma` and the strong beam's `mean` and `hvoffset` readable where a
   spec stores them, so older snapshots load, and with them writable through the assignment and
   override routes, where they act at compile (review leads R1-5, R2-2). Both behaviours are loud
   or as before, none silent; which rule is right is a snapshot-compatibility policy with no clear
   default, so it is a `todo.md` row for the owner's next interview, not a choice made here. The
   radiation `sigma`'s parameter meaning was corrected to say what is true today.
5. **A cavity's reference must move.** Decision 4 keeps "`gamma0 >= 1`" as the one value check.
   The review found that the removed pair check had also refused, as a side effect, a reference at
   rest and a non-finite one, which since the removal compiled to an infinite strength or a NaN
   `beta0` and tracked every particle to NaN (lead R2-3). The fix refuses, for a cavity, `gamma0`
   not finite or not above 1, as `ReferenceParticle` refuses the same reference; so `gamma0 = 1`
   exactly, which the decision's wording admits, is refused. Stated here for the owner.

## 3. Red first

Every new or changed refusal and fix was run on the unchanged source (an exported copy, or the
removed form re-injected through a prelude) before it was run on the change, the failure texts
quoted in the unit reports (section 8):

- U1: the four refusal and tripwire testsets on `45cd7cf` failed 54 of 62 (`sigma`), 13 of 21
  (`alpha`), 18 of 26 (`params`) and 1 of 23 (the tripwire), each for the right reason
  (`"ACCEPTED"` where the refusal was expected, the old deprecation warning in the log); the final
  test files on an exported copy failed 6 blocks; green: the 35 testsets of `emittance_interface.jl`
  and `beam_reference.jl` 917 of 917, the 10 touched `legacy.jl` testsets 1318 of 1318 under the
  lock with their CUDA arms, `only=emittance_interface,beam_reference` exit 0.
- U2: 31 testsets on an exported `45cd7cf`: 4 blocks red (the refusal testset 21 of 40 failing,
  `"ACCEPTED" == "ArgumentError: ..."`; `MethodError: no method matching configuration_report(::TrackingTask)`);
  green 31 blocks, 1341 assertions; the five touched CUDA blocks green under the lock.
- U3: its four new testsets 4 of 4 blocks red on `45cd7cf`, 4 of 4 green; 51 extracted blocks with
  0 failures (3367 passes); `only=reference_preparation` passed; `validation/tracking_backend_consistency.jl`
  exit 0 with CUDA active.
- U4: 7 of 7 new blocks red on `3e67513`; 114 affected blocks green or explained (the unit report);
  `validation/tracking_backend_consistency.jl` with CUDA active (39 instances in class),
  `validation/strong_beam_kick_fingerprint.jl` (digests equal to the recorded ones), and
  `only=core,strong_beam_scales,element_constructors,emittance_interface,mpi`, the MPI seam
  included, 2688 of 2688.
- The integration: the `seed` testset 14 of 19 red on `a2e681c` (`"ACCEPTED"`, the deprecation
  warning, a consumed stream id `0x4 == 0x3`), 19 of 19 green; the 26 touched or neighbouring
  testsets green extracted (one assertion of the new absence pin first asked for no warning at all
  and was narrowed: the metadata validator warns by design for an inert radiation element).

## 4. The neighbour review

Two independent reviewers at xhigh effort, read-only, given the code and the decisions and not
the units' conclusions: R1 on `835467a`, `8e927f6` and the `seed` part of `05f5f66`; R2 on
`05a3d46`, `a2e681c`, the machinery part of `05f5f66` and `5be9a7a`. R2 ran the old tree from an
exported copy with a depot of its own, so the repository's compile cache was not touched.
Twenty-one leads; every one re-read against the source before its disposition:

| lead | severity | what | disposition |
|---|---|---|---|
| R1-1 | defect | a `legacy.jl` testset ("Uniform Beam samples the requested box ...") still passed `seed` and expected its warning: the gate would have gone red | fixed: the block pins the refusal and the reseeded remedy |
| R1-2 | gap | `configuration_report(::StrongStrongTask)` reported a pair `execute!` refuses (one Beam attached to both lattices) | fixed: the pair refusals are one function (`_refuse_strong_strong_pair`) both run |
| R1-3 | gap | the report had no slot forms while its refusal text advertised them | fixed: `configuration_report(task, beam1, nothing)` and siblings, `(trackingtask, nothing)` |
| R1-4 | nit | the `actions`/`observers` remedy dropped the hooks the call gave | fixed: the call's own hooks come first, as the removed merge took them |
| R1-5 | gap | the radiation `sigma` is writable as new input through the override routes | the stored-forms `todo.md` row (section 2, item 4); the parameter meaning corrected |
| R1-6 | gap (pre-existing) | the Gaussian `Beam` judged `rng` only after the policy was activated | fixed: refused by name before the activation |
| R1-7 | doc | the explicit `rng` called deprecated and a convenience | a `todo.md` row for the owner |
| R1-8 | nit | `Beam(rep, ...)` sent a `sigma`/`seed` caller to a constructor that refuses them | fixed: refused in their own words first |
| R1-9 | doc | design and theory notes describing the `seed` and `beam.params` as live | fixed: dated clauses |
| R1-10 | nit | the `seed` testset claimed more than it compared; a negative `seed` got a remedy that throws | fixed: the claim reworded, the remedy without an invalid value |
| R1-11 | doc | ruling 34's "no `configuration_report(task)`" not marked superseded; the public page silent on `seed` | fixed |
| R1-12 | nit | the removal stamp hand-copied (two constants, eight literals) | fixed: one constant |
| R1-13 | gap | the CUDA `last_luminosity` pin no longer reached the in-kernel turn loop it guards | fixed: the pin calls the one-launch resolved route, and the public route beside it |
| R2-1 | gap | a compiled `ThinStrongBeam` passed both choke points | fixed: the guard reads the kernel's declared runtime types; four routes pinned, the remedy shown to track |
| R2-2 | gap | the strong beam's `mean` and `hvoffset` live on the assignment and override routes | the stored-forms `todo.md` row |
| R2-3 | defect | a cavity at rest or with a non-finite reference constructed and tracked to NaN | fixed (section 2, item 5) |
| R2-4 | gap (pre-existing) | a consistent all-Float32 accelerating chain refused at `execute!` by the fixed 1e-10 | fixed: 1e-10 plus four units of the cavities' roundoff; a real break still refused |
| R2-5 | gap | `register_friendly_alias!` rebound another kind's friendly type silently | fixed: refused as the registration refuses it; the U12-8 control stages the rebinding in the table |
| R2-6 | doc | `element_help(ThinStrongBeamSpec)` printed a page for a kind `:ThinStrongBeamSpec` | fixed: the removal and the kernel's page |
| R2-7 | doc | about ten stale sentences (the reference docstring, both cavities' help, `mean` among the knob refusals, the PTC generator's header, a builder that swallowed `cavity_beta0`, two messages) | fixed, but for the snapshot generator's "via (" wording, left |
| R2-8 | nit | a stray cavity reference key on an override is refused only at compile, without the placement | a `todo.md` row |

R2 also checked and found clean: every `beta0` route on both cavities refused (a strong-strong
`execute!` included); the compiled cavity values bit-identical to `3e67513` on 163 of 167 cases
(both kinds, both routes, both types, references with all four energy keys, knob references,
`harmon`; the four others the Float32 cases the old tree refused); the unrolled plan loop keeps
the old order for every plan length and segment kind; no deprecation machinery left anywhere; the
regenerated snapshot byte for byte the generator's. R1 checked and found clean: every `Beam` form
(count, policy, multi-process, Float32, CUDA tag, bounded) refuses every removed keyword before a
stream is claimed (70 calls); nothing in `ext/` or the CUDA paths dispatches on the removed type or
arity; no `track!` method ambiguity.

## 5. Measurements

**What moved by rounding** (the owner: no fixture is held still; each move declared). The `sigma`
sites moved to `emit = sigma .^ 2 ./ beta`: every Float64 site bitwise (`sqrt(beta * emit) ===
sigma` per plane); the Float32 beams of `legacy.jl` move by at most one ulp per plane (the electron
beam (0, +1, -1), the proton beam (0, 0, +1), the `legacy.jl` precision-rule fixture (+1, 0, 0)), and
every one feeds a relative comparison or a CPU-versus-CUDA comparison on one beam; no pinned number
moved. The radiation pins of `emittance_interface.jl` were rebuilt in the stored form, so they still
pin the pre-stage-3 fields. The cavities' 136 moved call-site lines: no compiled value moved, since
every pair on the tree had been derived from the energy (37 cavity forms, old spelling on the old
tree against the new spelling on the new, the bit patterns of strength, k, phase, L, beta0 and
gamma0 identical; the Twiss PTC, MAD-X and Xsuite benchmark digests unchanged). One storage change:
a typed `{Float32}` strength-built spec keeps `gamma0` at the precision given.

**The prepared ramp route's bytes** (decision 5; a copy of stage 6's `perf6.jl`, one thread, under
the host lock). `Profile.Allocs` over a 200-turn window, the stage-6 tree against this one: the one
per-turn group that changed is the plan loop's box of the ramp's `ActionSegment`, 120 bytes at
stage 6 and 128 since review lead R6-1's `epochs` field, one GC size class up (+16 B; the flat route
moved by the same 16 B, so the residual was never the prepared route's own). The loop is unrolled
(`_foreach_unrolled`), so no segment is boxed. Interleaved A/B in separate processes, coordinates
compared bitwise first: prepared 1527.4 to 1223.4 B/turn and flat 1511.4 to 1207.4 on the 4-entry
F16 ring; 297695 to 297392 and 297680 to 297376 on the 164-entry line (-304 B/turn on every route).
The prepared route keeps 16 B over the flat one: the knob registry boxes each value the ramp sets
(`_KnobEntry.value::Any`, a knob's type being per knob), present since stage 6, stays.

**The strong-strong example's fingerprints** (decision 11 (4); the examples' recipe: SHA-256 of
the Float64 payload, 2000 + 2000 macro-particles, 20 turns, seed 123456789, threads, the
weak-strong example run first in the same process, as the suite's examples testset does). The old
ids collided only after another example: the proton beam's `rng_id = 2` was then already held by a
radiation consumer, and the example warned. All six moved:

| fingerprint | before (`3e67513`, ids 1, 3 radiation, 2 proton) | after (ids 1, 2 radiation, 3 proton) |
|---|---|---|
| electron final coordinates | `a1cfea9e817a638f1a09837f4eb19039027e5e78ff67b8685176ec7aee14b527` | `3318b512602c5a60228bc87ffc90836cf71ac80fac52546502f78a8bdc348638` |
| proton final coordinates | `2aa9524b1aed93b712d2f0d541811bfa69761d34c71bf6d7c695367c0a0c8c16` | `0802aee896fe4a0526616f5ce2564ddb81ad9d5dbafac438f8cfa9489daec9c9` |
| rms | `80e4841409255c35bcf39d2cf866099bfcc5e46cd0e5ee4b995426458655cf5f` | `adbe39ba8bccccf6bcc94c40af0beb1f8fcf9a5a0591e6d0df71109ccf3b8d04` |
| luminosity | `c66eec4637087ba783bab5b513795de3bf5cfbb8dae101facf7703ea4dc0e444` | `3ba806222760892e5125f46e882d78b3cc06282419931ab4b84ce3a0aa9c6198` |
| electron moments | `bb780250a3908aee9746ca09798c2a4e6dc720e34ca0557c16fdc7605fd48b00` | `636999622e620ea45978d883762163e2ab7725181eec4f1106441a1befdb4562` |
| proton moments | `0f6f3731d67941b6a5e300b8c929f6166d5ce3698b7aa057a3aa7d645583cff8` | `329f1fe7a4ff4ea885c8a4e3237ec14b091ea2c29d9d7e62e402582764c7b761` |

No suite pin holds the example's numbers; the CUDA fingerprints were not taken. The developer
harness `test/examples/strong_strong_tracking.jl` keeps ids 1, 2, 3 in its own process, where they
do not collide.

**The Float32 cavities.** A Float32 sweep over 1 to 300 GeV protons and 0.1 to 20 GeV electrons
constructs and compiles on both kinds (the record of decision 4 measured 71 % and 54 % of that
grid refused before); a line of two consistent Float32 accelerating cavities executes since the
chain check's tolerance follows the cavities' type (lead R2-4).

## 6. Checkpoints and the gate

- **The diagnostic run** (`keep_going=true`, parallel, CUDA active, on `5be9a7a`, the merged units
  before the review's fixes; `result/gates/cleanup/keepgoing1.log`): 50.5 min; twenty of the 21
  files ended `ok`; `legacy.jl` ran to its end red in three testsets: review lead R1-1's `seed` pin,
  and two CUDA-only testsets that still placed a bare `:thin_strong_beam` kernel in a task or a line
  ("Cross-backend rounding classes declared per kind and checked by measurement ..." and "CUDA tracks
  a wrapped strong beam elementwise ..."), which no unit's CPU run could reach. Fixed in `716c52a`
  and `d63c51f` (each now places the kernel as a one-slice Gaussian, bit for bit the kernel, the
  per-kind loop deriving the exception from `stored_kernel_of`); a third fixture of the first
  testset, behind its first error, was found by the CUDA check below and fixed in `1593416`.
- **Extracted checkpoints.** On the fix branch, CPU: 98 testsets (every testset of the cleanup,
  of the review's leads and of the touched files), 96 green, one test bug of `716c52a` fixed and
  green (210 of 210), one the extracted runner's known second-method limitation
  (`strong_beam_scales.jl`, green under the driver). On `d63c51f`/`1593416`, CUDA active, under the
  host lock: "Cross-backend rounding classes ..." 213 of 213, "CUDA tracks a wrapped strong beam
  ..." 96 of 96, "CUDA last_luminosity is the final turn's value, as on CPU" 4 of 4 (lead R1-13's
  one-launch route), "Metadata queries and the validator check declarations, not themselves" 27 of
  27 (the U12-8 control with lead R2-5), "Architecture integrity" 49 of 49 (the snapshot).
- **The gate**: `Pkg.test(test_args=["parallel=4"], julia_args=["--threads=4"])` on `1593416`
  (tree `7a379a8`, porcelain 0), CUDA active, 2026-12-05 22:07:53 to 23:00:39 UTC, **52.8 min,
  exit 0** (`result/gates/cleanup/gate1.log`): the 21 workers ended `ok`; the accounting testset 67
  of 67, 686 testset units expected, 0 exactly-once violations; `legacy.jl` the critical path at
  51.4 min, `cuda_validation.jl` 11.9 min. The log comparator against the last pushed tree's gate
  (P4 of the parallel gate's stage 1, on `e560932`; `result/gates/cleanup/cmp_P4_gate1.txt`) reads
  707 top-level rows with (pass, fail, error, broken) = (168051, 0, 0, 3) against 693 with
  (167764, 0, 0, 3); its 80 differences are this batch's added, renamed and removed testsets, the
  two trees being different (no equivalence is claimed).
- **After the gate**: this section, the closure line of `../todo.md` and the next handoff are one
  markdown-only commit; the matrix's gate for it is the fast lane on the final tree, run before the
  push (the owner authorized the push after a green full gate at the session's interview). The
  push's CI run is recorded at the next ledger touch.

## 7. Not verified, and what remains

- The developer harness's and the example's CUDA fingerprints; the size of the strong-strong
  example's rms change under the new ids (statistically equivalent draws, not quantified).
- The R1-13 pin was re-pointed at the one-launch route and runs in the gate's CUDA arm; it was not
  shown red by injecting an in-kernel accumulation.
- Open for the owner (`../todo.md`): the stored forms of the removed spellings (one rule);
  `Beam`'s explicit `rng`; the PTC finite-length cavities' `beta0`; the stray cavity key's
  compile-time refusal (a nit). Not done, by decision: the beam-versus-cavity reference check
  (survivor (3), plan step 10).

## 8. Evidence

The unit reports (`U1` to `U4`), the two reviewers' leads with their probes, the red and green logs
and the scratch instruments are kept untracked under `result/api_cleanup_2026_12_05/` (the tracked
record is this file, by the rule of 2026-09-15); the gate scripts and logs under
`result/gates/cleanup/`.
