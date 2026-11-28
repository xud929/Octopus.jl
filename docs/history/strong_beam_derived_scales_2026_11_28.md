# The strong beam's scale derived from the tracked beam (S8, 2026-11-27/28)

The owner, reading the machine-description example's record the same evening
it shipped, ruled: "remove kbb and klum from inputs, and keep them as derived
and reported quantities ... derive kbb and klum at compile from the beam it
tracks, with the beam's factors in the compile key, and the resolved values
would go into the receipt." This record holds what changed, what was
measured, the decisions taken on the way and what is left open. The design
is S8 of `../design/strong_beam_element.md`; the example that exposed the
seam is `weak_strong_machine_description_example_2026_11_27.md` (its section
3 and its revisions).

## 1. What changed

- **Two forms of the scale, one per spec.** `GaussianStrongBeamSpec` and the
  deprecated thin kind take the strong bunch's `charge` and `npart` (the
  physics form) or `kbb` with `klum` (the explicit form, `klum` default 1).
  Both on one constructor call, half of the physics form, `klum` alone, or
  neither are refused by name, each message naming both forms
  (`_strong_beam_scale_params`). The physics form is stored on the ELEMENT
  -- `charge` and `npart` are declared keys of the gaussian kind, so
  `with_overrides(lat, "L/GSB" => (npart = ...,))` reaches them -- and the
  kernel the constructor builds carries no scale (`_thin_strong_beam_spec`'s
  internal `_unscaled`); the explicit form stays on the kernel (`thin`) as
  every spec before S8 stored it, so no existing spec, snapshot or test
  changes representation. The `thin=` form accepts the element-level
  `charge`/`npart` beside an unscaled kernel, because that IS the stored
  representation and the class form (`GaussianStrongBeamSpec(template;
  name=...)`) and an `ElementSpec` round trip hand it back; beside a scaled
  kernel, or `kbb` beside any kernel, it refuses.
- **The compile derives from the tracked beam.** `execute!(task, beam::Beam)`
  puts the beam's factors in scope (`_STRONG_BEAM_FACTORS`, a `ScopedValue`
  like the execution audit's: `charge`, `r0`, `mc2`, `E0`, `npart`, whether
  `npart` was given, whether the beam carries a reference, `n_macro` and the
  backend) around the rep-level `execute!`; `_strong_beam_scales` resolves a
  spec's form at compile, the physics form through
  `_derived_strong_beam_scales` with the strong-strong task's R5 checks (a
  zero or non-finite factor on either side refused by name; a reference-built
  beam without `npart` refused; a flat beam without it warned once per
  process), the explicit form read as given. A physics-form compile with no
  beam in scope -- `compile_runtime(spec)` alone, or `execute!(task,
  beam.rep)` -- is refused with the remedy. The gaussian element resolves its
  own level first and hands the kernel the scale (`ThinStrongBeam(spec,
  method; scale, owner)`), so one receipt entry per element names the
  element.
- **The compile key.** `_runtime_entries` reads the factors in scope and
  `_has_derived_strong_beam(task.elements)` (a walker over entries, nested
  lines and bare specs, overrides of `charge`/`npart` included); a line that
  derives is cached beside its factors and recompiles when they change, a line
  that does not never recompiles for the beam. The cache tuple grew from six
  to eight entries (the factors and the scale log); its three readers
  destructure or index the first six.
- **The receipt.** Every strong beam compiled under a task appends its
  resolved scale to a scoped log (`_STRONG_BEAM_SCALE_LOG`) that travels with
  the compiled entries; every `execute!` whose line holds a strong beam
  records `:strong_beam_scale` beside `:tracking_line_binding`: per element
  its placement name, kind, form, `kbb`, `klum` and (physics form) the
  bunch's `charge` and `npart`; the weak beam's factors; `n_macro`.
- **`Beam.n_global`.** The whole beam's macroparticle count, a new field: the
  representation's length for a beam one process holds (the two- and
  four-field constructors fill it), the count every rank's shard was cut from
  under a multi-process policy (`_shard_initialized_beam` passes it). The
  derived `klum` divides by it, never by a rank's share.
- **The scripts.** `examples/weak_strong_tracking.jl`,
  `examples/crab_cavity_noise.jl`, `test/examples/weak_strong_tracking.jl`,
  `validation/bbscl_comparison/octopus_weak_strong_bbscl.jl`,
  `profiling/benchmark_track_cpu.jl` and `profiling/machine_description_parity.jl`
  spell the strong beam in the physics form (their `kbb = ...`, `klum = ...`
  and the then-unused `weak_r0` gone). The crab-noise HARNESS
  (`test/examples/crab_cavity_noise.jl`) keeps the explicit form: its
  `OCTOPUS_KBB_SCALE` multiplies the kick coefficient alone (0 is the
  kick-off control with the luminosity bookkeeping kept), which only the
  explicit form can say; at scale 1 it computes the same product in the same
  order, so its runs stay bit for bit the example's. The response study's
  cases are unchanged.
- **The machine-description example.** The module no longer checks anything
  about the strong beam: `config.strong_beam` and the two refusals are gone,
  `config.n_macro` is the run's choice alone, and the read-back prints the
  `:strong_beam_scale` receipt (form, `kbb`, `klum`, the bunch's `charge` and
  `npart`, the beam's `npart` and `n_macro`) and refuses a receipt that is
  not the physics form or whose `n_macro` is not the configured count. The
  snapshot was regenerated by its header's recipe from the migrated
  weak-strong example: `GSB` now carries `charge = -1.0`, `npart = 1.7203e11`
  and an unscaled kernel; no key of the file is a run quantity.
- **The tests.** `test/suite/strong_beam_scales.jl`, a new area file of the
  split suite (registered in `_SUITE_FILES`; nine testsets, every helper
  `_sbs_`-prefixed): the flat beam's warning and macro-count derivation; the
  stored forms, the class form, the TOML round trip and the schemas; the
  physics form compiling to the explicit numbers bit for bit with the same
  luminosity series (CPU, and CUDA when active, the thin kind too); the
  compile key (another population recompiles and doubles `klum`, the same
  beam does not, an explicit line never does); the receipt's contents on
  every `execute!` and its absence without a strong beam; `with_overrides`
  of `npart` and `charge`; eleven refusals by name; the shard's `n_global`;
  the scripts' spelling.
- **Docs.** S8 and stage 3 in `../design/strong_beam_element.md`; the
  constructors' docstrings and both kinds' help and metadata (`charge`,
  `npart` declared, `kbb`/`klum` no longer required); `../public_api.md`'s
  example; `../design/testing_lanes.md`; the lesson in `../experiences.md`;
  the `todo.md` row closed into the archive; `../registry_snapshot.md`.

## 2. Measured

- **Probes on this tree** (CPU threads, 10,000 macroparticles, the example's
  numbers): the physics form compiles to `kbb = -9.00789458182559e-10` and
  `klum = 1.18373843e18`, the file's typed values to the bit; a beam of twice
  the population recompiles the line and doubles `klum` with `kbb` unchanged;
  the same beam again does not recompile; the receipt carries the resolved
  values and the factors; an override of `npart` on an explicit placement is
  refused at compile ("stored twice"); the physics-form snapshot round-trips.
- **Checks on this tree** (`result/gates/split/s8_checks.log`, `s8_only2.log`):
  `validate_element_metadata()` passed (614 declared defaults checked, 34
  runtime-variant pairs; one iteration of the metadata named a unit `e` the
  validator does not know, dropped); `validate(ElementParameterEffectivenessContract())`
  passed (555 parameters checked on the first tree, `charge` and `npart` of
  both kinds then in its refused-by-the-constructor bucket, which the gate's
  ratchet caught: section 3 and the gate line below); `only=strong_beam_scales`
  green, nine testsets and 62 assertions after one correction of the tests
  themselves (an `ElementSpec` compares by identity, so the rebuilt-spec
  check reads the snapshot text instead); 43 of the 46 strong-beam testsets
  of `legacy.jl` green extracted, the other three unrunnable outside the
  suite (a block-scoped constant and the test-only `ForwardDiff` and
  `Logging`), owned by the gate; "Every example script runs against the
  current interface" 23 of 23 in 13 min 14 s on the migrated examples and
  harnesses; the registry snapshot regenerated and unchanged (it lists
  objects, not parameters).
- **The consistency study rerun** (the four modes and four cases of the
  example record's section 4, on the migrated examples; sixteen runs, 23:26
  to 23:48 EST, every exit 0): within every mode the noise-free
  machine-description run is the weak-strong example's bit for bit
  (luminosity and all 28 moment columns, on CPU threads, CUDA, package mode
  and two MPI ranks) and the noisy run the crab-noise example's; across
  modes every number of the first study returns to the printed digit --
  threads against CUDA 1.29e-16 and 3.88e-16 relative in the luminosity with
  the moments at rounding (2.9e-10 and 9.4e-11 of the near-zero mean's
  scale), one process against two ranks identical in the luminosity and at
  rounding in the moments (2.0e-10 of that scale), script mode against
  package mode identical. The physics form therefore compiles to the
  artifacts the typed scales produced, on every backend the examples offer.
- **The full gate** at CI settings, CUDA active: the first run, on 1b4d15c,
  stopped after 186 testsets at one assertion, the effectiveness contract's
  ratchet on rejected parameters (section 3; `full_gate_s8.log`, 00:08:07
  EST); the second, on the batch's final tree 52cad99 with the contract fix,
  green: 530 testsets, 163,762 assertions, exit 0, 101 min 17 s (00:30:53 to 02:12:10 EST on 2026-11-28; `result/gates/split/full_gate_s8b.log`), the RTX 4500 Ada active (the CUDA arms ran; no lane skip).

## 3. Decisions

- **The explicit form stays, undeprecated.** The owner's words were "remove
  kbb and klum from inputs". Removed as the physics inputs they are, and
  gone from every script that describes a physical bunch, from the example
  and from the snapshot; kept as the low-level form because a kick scan or a
  unit test of the kick needs a scale without a physical beam (98
  constructor sites of the suite build the strong beam with `kbb = 1e-4`
  and a flat test beam whose charge is zero; the response study's
  `OCTOPUS_KBB_SCALE = 0` control is a kick switched off with the luminosity
  kept). Deprecating it would print a warning that those callers cannot act
  on. The owner may still rule otherwise; the suite's explicit sites are then
  a migration of their own.
- **The association is the scripts'.** `q_w * q_s * N_s * r0 * mc2 / E0`,
  left to right, is what every weak-strong script typed, so the physics form
  reproduces their runs bit for bit and the recorded luminosities stand. The
  strong-strong R5 derivation associates `r0` before `npart` (one ulp apart
  in general) and is untouched: unifying the two would move strong-strong
  numbers by rounding for no physics.
- **`klum` divides by the initial whole count.** As the scripts always did:
  a lost macroparticle takes its share of the bunch with it. The strong-strong
  task divides by the LIVE count (`_strong_strong_luminosity_scales`), so
  there a lost macroparticle leaves the bunch population on the survivors.
  Two conventions for one quantity; the owner's decision, carried as a
  `todo.md` row, not changed here.
- **The registry examples stay explicit, and the effectiveness contract
  decides the physics form through a coupled move.** The metadata validator
  compiles examples with no beam in scope, so a physics-form example would
  fail it. The element parameter effectiveness contract first saw `charge`
  and `npart` as parameters whose every candidate the constructor refuses
  beside the explicit example, which its ratchet on the rejected count
  caught at the first gate (36 against the bound of 32, the gate's one
  failure); the fix is the contract's own pattern for an exclusive spelling
  (`_perturb_coupled_overrides`): the move re-spells the probe in the physics
  form with `kbb`/`klum` withdrawn, and the probes' entry for the two kinds
  (`_element_metadata_probe`) compiles a deriving spec under fixed
  tracked-beam factors (`_STRONG_BEAM_PROBE_FACTORS`, a 275 GeV proton bunch
  of 1e11, one macroparticle) that no user compile sees. The contract then
  measures both parameters moving the map (checked 555 to 559, rejected back
  at its bound), and the suite file proves the physics form at the consumer
  boundary (the derived scale equal to the explicit one, `npart` doubling
  `klum`, the override moving the luminosity).
- **One receipt per `execute!`, from the compile.** The derivation happens
  once per compile, so the compile logs it and the task records the log on
  every run beside the binding receipt: what the run used, repeated for each
  window, as the turn-modulation receipt is.

## 4. Not verified, and open

- The two-rank arm with the physics form is the consistency rerun's M mode
  (section 2); rank counts other than 2 were not run.
- The suite's explicit constructor sites and the validation scripts that
  scan the kick keep the explicit form (section 3).
- The weak-strong against strong-strong luminosity-count convention
  (section 3).

## 5. Files

`src/elements/strong_beam.jl` (the scale machinery, both constructors and
runtime constructors, metadata, docstrings), `src/tasks/Tasks.jl` (the factors
scope on `execute!`, `_strong_beam_factors`, the compile key and scale log in
`_runtime_entries`, the receipt, `_has_derived_strong_beam`),
`src/beam/Beam.jl` (`n_global`), `test/suite/strong_beam_scales.jl` (new),
`test/suite/common.jl`, the six scripts and the harness above,
`examples/weak_strong_machine_description.jl` and `.toml`,
`src/examples/Examples.jl`, `docs/design/strong_beam_element.md`,
`docs/design/testing_lanes.md`, `docs/design/machine_description_followups.md`,
`docs/public_api.md`, `docs/experiences.md`, `docs/todo.md`,
`docs/history/todo_ledger_archive.md`, `docs/registry_snapshot.md`,
`docs/README.md`.

## 6. Addendum, 2026-11-28: the owner's rulings, the per-turn cost, CI

Later the same day the owner ruled on the two decisions section 3 left open.
The explicit form stays as the low-level input ("it is good to keep" it), so
the suite's explicit constructor sites and the kick-scan scripts are not a
migration owed; and of the two luminosity-count conventions the weak-strong
one is the physical one and the strong-strong task follows it, which
`strong_strong_loss_convention_2026_11_28.md` implements (`d6f42c0`).
Section 4's second and third bullets are closed by those rulings.

Asked whether the derivation costs tracking time, the answer was measured
rather than argued (`result/gates/split/perf/`, untracked: the runner scripts
`perf_ab.sh` and `perf_ab_pinned.sh` beside their logs). Nothing that runs per
turn changed: the runtime slice carrier keeps its `kbb` and `klum` fields, the
derivation runs once per compile, and the additions are per `execute!` call
-- the scoped-value wrapper, one walk of the task's elements for a
physics-form strong beam, one `isequal` of the factors against the compile
key, one receipt. The instrument is `profiling/benchmark_track_cpu.jl` at its
production point (1,024,000 protons, 16 threads, three windows of 20 turns
after a two-turn warm-up), the baseline `81e268e` (the tree before this
campaign, the script in its explicit form) in a detached worktree against
`c596395` (this campaign and the loss-convention batch, the script in the
physics form), the arms interleaved, each run a fresh process. Seconds per
turn of the two steady windows:

| arm | unpinned, run 1 | unpinned, run 2 | pinned to NUMA node 0, run 1 | pinned, run 2 |
|---|---|---|---|---|
| before, `81e268e` | 0.1910, 0.1949 | 0.1889, 0.2010 | 0.1535, 0.1539 | 0.1512, 0.1514 |
| after, `c596395` | 0.1517, 0.1505 | 0.1612, 0.1516 | 0.1564, 0.1566 | 0.1521, 0.1514 |

The unpinned rows read as a 20% speed-up and are not one: the CPU-seconds per
turn were equal within a few percent while the utilisation column was not
(0.19 s at 75% of 16 threads against 0.15 s at 94%), so the wall-clock
difference was where the OS had placed the threads on the two-socket box, a
per-process coin that fell the same way in both pairs. With both arms bound
to one node (`numactl --cpunodebind=0 --membind=0`) they interleave within 2%
of each other, the spread of one arm's own runs. Every run allocates 0.000
GiB per turn, and every one of the eight ends on the digest
`0xbb09efa9e44e2017` after 62 turns: the physics form reproduces the explicit
numbers bit for bit, as section 3's association decision intended. Not
measured: the CUDA tracking path (unchanged by the same argument; the
consistency rerun of section 2 holds its bitwise agreement within the mode)
and a divided run. The strong-strong collide's measurement is addendum 7 of
the loss-convention record. The placement lesson is in `../experiences.md`
("Interleave the arms of an A/B").

CI: the push carrying this record (`46fbd6d`) was run 502, red -- in the
examples testset's leftover tripwire on the example's machine snapshot, a
test-side accident of the example's declaration and not this batch's code
(`weak_strong_machine_description_example_2026_11_27.md`, addendum 8; the fix
`13012cc` rode the loss-convention batch). Run 503 (id 46180507364), on the
loss-convention batch's final tree `c596395` with that fix, is green: success,
2026-11-28T19:18:50Z to 2026-11-28T20:36:52Z, 78 min 2 s
(`result/gates/split/ci_watch_loss.log`).
