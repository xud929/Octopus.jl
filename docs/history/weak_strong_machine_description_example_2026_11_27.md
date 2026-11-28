# The weak-strong example from a machine description (2026-11-27)

The owner asked, after the suite split of the same day, for a new example: a
weak-strong simulation whose beam line and reference particle are defined in a
TOML configuration, with a module that reads the TOML, adds a noise rule to
the crab cavity and modifies the lattice, and then runs the simulation. This
record holds the design, what the probes found, the owner's corrections to the
first draft and the revision they caused, the consistency study against the
two precedents on every backend, the checks and the gate. The example is
`examples/weak_strong_machine_description.jl` with its snapshot
`examples/weak_strong_machine_description.toml`; the catalogue entry is in
`src/examples/Examples.jl` and the registry snapshot lists it.

## 1. Design

The machine description already decided the shape (`design/machine_description.md`
D11, D13, D14; `design/machine_description_followups.md` R1, R10, R12): the
TOML snapshot is the flat data form, one self-contained file per machine; the
multi-file description is a Julia module that reads one-lattice snapshots and
derives what differs; a run's variant of a lattice is `with_overrides`; a beam
is a run object built on the lattice's reference, never part of the machine.
The example follows it:

- **The file is the definition of record.** The weak-strong example's line --
  the crab-cavity transfer maps, the two three-harmonic crab cavities, the
  Lorentz boosts, the sliced Gaussian strong beam, the one-turn map, the
  chromaticity kick, the lumped radiation element and the scheduled moment
  observer -- was written ONCE by `write_machine` from that example's own
  objects (its default 2-turn case run, the specs left in `Main`), every
  element named through the class form (R11) so that a placement is
  addressable by its path (`HSR/TCCB`, `HSR/GSB`); the recipe is the file's
  header comment, which the TOML reader ignores. From then on the file is
  hand-edited; nothing in the script re-declares the line.
- **The module derives the run's lattice.** `HSRMachine` reads the file with
  `read_lattice`, takes the reference from it, reads the IP optics off the
  one-turn map's stored point (a map built from `LinearOptics` points stores
  the flattened quintuple of each point, so the beam's optics and the map's
  are one set of numbers, nothing typed twice), checks the strong beam's two
  derived numbers against the config rather than retyping them -- `kbb`
  against the configured strong bunch through the file's reference, and the
  luminosity scale `klum = N_strong N_weak / n_macro` against the configured
  macroparticle count, which the file therefore fixes: a config asking for
  another count is refused by name with the regeneration recipe, never scaled
  silently -- and derives `HSR_RUN` through `with_overrides`: a `WhiteNoise`
  rule on every active harmonic of `TCCB` and `TCCA` (phase and strength,
  each slot its own stream, `10 + slot` and `20 + slot`, the beam on 1 and
  the file's radiation element on 2). Nothing is built from the stored
  kernel. A zero rms leaves a slot inactive, so the noise-free reference run
  is the same file with both rms at zero.
- **The run.** The weak `Beam` from the file's reference and the IP point
  (the emittances from the configured sizes over the file's betas; the file's
  longitudinal beta is checked equal to the configured `sigz / sigd`);
  `TrackingTask(HSRMachine.lattice)` with a `RunArtifact` recording the turn
  modulation, `execute!` in an execution audit; the weak-strong example's
  four execution modes, `:multiprocess` included (package mode under a
  launcher, the `OctopusMPIExt` refusal, `ranks` read by that mode alone).
- **The read-back, by the rank that holds the artifact.** Which rank this is
  comes from the `:multi_process_communicator` receipt the run recorded (one
  process records none: rank 0 of 1). That rank writes the derived lattice's
  snapshot beside the artifact and reads back the turn-modulation receipt and
  provenance, the recorded series' realised rms per slot against the
  requested rms, the luminosity, the emittances, and `read_machine(out)`
  compared equal to `Machine(HSRMachine.lattice)`; the source file re-read and
  compared equal to the source lattice.

## 2. What the probes found

- **`kbb` and `klum` are the two numbers the file stores that belong to the
  tracked beam.** The strong beam's per-slice kernel carries
  `klum = N_strong N_weak / n_macro`, which divides by the weak beam's
  macroparticle count, and `kbb = q_w q_s N_s r0_w mc2_w / E0_w`, which folds
  the weak reference; a snapshot therefore binds the machine to one weak beam
  and one run size. The gaussian kind declares neither key (its keys are
  `thin`, `ns`, the slice tables, `sigz`, `slice_method`, ...), so
  `with_overrides(lattice, "HSR/GSB" => (klum = ...,))` is refused by name,
  correctly; `GaussianStrongBeamSpec(spec; klum = ...)` through the class form
  meets the constructor's "either `thin=` or own parameters" refusal; and the
  kernel's own kind's class form, `ThinStrongBeamSpec(kernel; klum = ...)`,
  works but prints the deprecation warning of that spelling. The first draft
  rebuilt the kernel through the flexible form
  `ElementSpec{:thin_strong_beam}(merge(params(kernel), Dict(:klum => klum_run)))`
  and handed it to `with_overrides` as the placement's `thin` (the compiled
  strong beam carried the new value, `rt.thin.klum` 2.0 against 1.18e18 in
  the probe); section 3 says why that route was withdrawn. The design
  question is the `todo.md` row "`kbb` and `klum` are derived numbers typed
  into `GaussianStrongBeamSpec`".
- **A rule through an override reaches the cavity**, and the source lattice
  does not change: the probe's effective spec of `HSR/TCCB` on the variant
  carried `(WhiteNoise(1e-4; rng_id = 11), WhiteNoise(1e-4; rng_id = 12),
  nothing)` and the source's stayed `(nothing, nothing, nothing)`; the derived
  lattice round-trips through its own text (`parse_machine(machine_toml(Machine(var)))`
  equal).
- **`find_entries` returns indices**, not entries; the module's `spec_at`
  reads the placement through `line_entries(lattice)[only(find_entries(lattice, path))].spec`.
- **The catalogue tripwire** holds every listed object to a word-boundary
  match in the script's text, both ways: the first draft said "lattice"
  everywhere and never `Lattice` (73 of 74), and after the revision the entry
  still listed `ElementSpec`, which the script no longer names (73 of 74
  again, the other way); one comment names the type, and the object list
  dropped the spec type.

## 3. The owner's corrections and the revision

The draft was committed locally as 5e2810c (never pushed) and its gate ran
green (521 rows). The owner read the report and corrected three things the
same evening, and the batch was revised before anything was pushed:

1. **The thin kernel spelling is retired.** Nothing in an example may
   construct the kernel through `ThinStrongBeamSpec` or the flexible
   `ElementSpec{:thin_strong_beam}` form, however clean the route looked. The
   kernel rebuild and the `thin` override are gone.
2. **`klum` is a derived parameter, and so is `kbb`.** A machine file should
   not have to know a run's macroparticle count. Until the element derives
   both from the strong bunch and the tracked beam, the example holds
   `config.n_macro` to the count the file's `klum` was written for and refuses
   a mismatch by name with the remedy (rewrite the snapshot at the new count
   by the header recipe, or keep the count). The owner's reading, recorded in
   the `todo.md` row with the measured blast radius (`kbb =` at 26 src, 186
   test and 69 script sites; `klum =` at 23, 23 and 27), is to derive both at
   compile from the beam the task tracks, the beam's factors in the compile
   key and the resolved values in the receipt (the strong-strong task's R5
   precedent); the owner gave that campaign the go-ahead on 2026-11-27 and
   it follows this batch.
3. **Every backend must agree, and with the old weak-strong example.** The
   first report's "CUDA and with no visible device, which is CI's path"
   described one GPU run and one run with `CUDA_VISIBLE_DEVICES=""` forcing
   the CPU; this machine has the GPU. The owner asked for MPI, CUDA and
   threads to be shown consistent with each other and equal to the weak-strong
   example. Section 4 is that study; `:multiprocess` was added to the example
   for it (the draft did not offer it).

The revision also moved the derived lattice's snapshot write after the run,
to the rank that holds the artifact, so every print of the read-back block is
the recorded run's; renamed the `todo.md` row; and corrected the catalogue
summary, the public API sentence, the follow-ups note's R10 status and the
README index.

## 4. The consistency study

Scratch copies of the three examples (`result/consistency/`, untracked: the
driver `run_all.sh`, the copy-maker and the two comparison scripts), with
environment hooks for the execution mode, the rank count, the result directory
and, for the new example, the two rms values and the snapshot path; nothing
else changed in them. Four modes:

| mode | what | how |
|---|---|---|
| T | CPU threads, script mode | `julia --project=. --threads=4 -e 'include("src/Octopus.jl"); using .Octopus; include(copy)'` |
| C | CUDA, script mode | the same with `execution = :cuda` (RTX 4500 Ada) |
| P | CPU threads, package mode | a scratch environment holding Octopus (dev), MPI and MPICH_jll, with the repository's CUDA runtime preference; `using Octopus; include(copy)` |
| M | two MPI ranks, two threads each, package mode | `mpiexec -n 2 julia --threads=2 -e 'using Octopus, MPI; include(copy)'`, `JULIA_LOAD_PATH="@:@stdlib"`, `ranks = 2` asserted |

Four cases per mode, all at 2 turns, 10,000 macroparticles, seed 123456789:
`old` = `examples/weak_strong_tracking.jl`; `new0` = the new example with
both rms at 0; `newN` = the new example with the crab-noise example's values
(phase rms 10 urad, relative strength rms 1e-4); `crab` =
`examples/crab_cavity_noise.jl` with `rule = :white`. Sixteen runs, 21:58 to
22:16 EST, every exit 0; the two-rank runs recorded `mpi_rank = 0 of 2`
(threads per rank = 2) and, for `newN`, the provenance stream ids 11, 12, 14,
15 and 21, 22, 24, 25 with realised-over-requested rms ratios 0.21 to 0.84
(one sigma at two turns is 0.5). Compared per artifact pair: the two-turn
`/luminosity/strong_beam_1` series and all 28 columns of `/moments/weak_beam`
(2 rows), bitwise and by the largest difference.

**Within every mode, the new example is its precedent, bit for bit:**

| mode | old vs new0 | newN vs crab |
|---|---|---|
| T | identical (luminosity and 28 columns) | identical |
| C | identical | identical |
| P | identical | identical |
| M | identical | identical |

**Across modes** (T against each other mode, the same for old, new0 and newN):

| pair | luminosity | moments |
|---|---|---|
| T vs P | identical | identical |
| T vs C | relative 1.3e-16 (old, new0), 3.9e-16 (newN); max abs 4.2e14 on 1.09e30 | every column at rounding: max abs 1.4e-20 on the mean pz (column scale 1.1e-10, 1.2e-10 of it), 1.1e-18 on the mean z (scale 3.1e-7) |
| T vs M | identical, all three cases | every column at rounding: max abs 1.6e-20 on the mean pz (1.4e-10 of its scale; 8.3e-11 for newN), 3.8e-19 on the mean z |

Luminosity means over the two turns: `new0` 1.0798475587693206e30 (T) and
1.0798475587693207e30 (C); `newN` = `crab` 1.0798479446432903e30 (T) and
1.0798479446432904e30 (C). The cross-mode picture is the documented posture
(`docs/current_runtime.md`, backends and the multi-process shard): a divided
tracking task reproduces the undivided one bit for bit in the luminosity
series, its recorded moments agree at the parity class rather than bitwise
(a deliberate trade for the masking invariant, `src/policies/Policies.jl`),
and CPU against CUDA agrees at rounding. The near-zero means (`m000001`,
`m000010`) are where a relative measure exaggerates a 1e-20 difference; the
absolute numbers are the ones to read.

Not verified: rank counts other than 2; a long run (the defaults are the
suite's two turns; the noise response is a measurement for `config.turns` of
order 10^5, the crab-noise example's study).

## 5. Checks and the gate

- Extracted on the final tree (`result/gates/split/example_checks2.log` and
  `example_checks3.log`): "Architecture integrity" 50 of 50 with the
  regenerated registry snapshot (the entry's object list without
  `ElementSpec`), "the Example core object answers with real scripts" 73 of
  73 (the run before the object-list fix: 73 of 74, `ElementSpec` unmatched),
  "No committed script constructs a retired observer or task spelling" 41 of
  41, "Every example script runs against the current interface" 23 of 23 in
  12 min 54 s (22:24 to 22:37 EST), the new example among them on the `:auto`
  device line.
- The full gate at CI settings, CUDA active, on the batch's final tree 52cad99 (this
  record's revision, the derivation campaign and its contract fix): green: 530 testsets, 163,762 assertions, exit 0, 101 min 17 s (00:30:53 to 02:12:10 EST on 2026-11-28; `result/gates/split/full_gate_s8b.log`), the RTX 4500 Ada active (the CUDA arms ran; no lane skip).
  The first gate on 1b4d15c stopped at one assertion of the effectiveness
  contract's ratchet after 186 testsets and was rerun after the fix (the
  campaign record, section 3).

## 6. Files

`examples/weak_strong_machine_description.jl` (new), `examples/weak_strong_machine_description.toml`
(new, the snapshot with its header), `src/examples/Examples.jl` (the catalogue
entry), `docs/registry_snapshot.md` (regenerated), `docs/public_api.md`
("Describe A Lattice"), `docs/design/machine_description_followups.md` (R10's
status), `docs/todo.md` (the `kbb`/`klum` row), `docs/experiences.md` (the
lesson "A derived number typed into a spec puts the object it came from into
the spec's snapshot"), `docs/README.md` (this record).

## 7. Revisions

Written first for the draft 5e2810c, which rebuilt the strong beam's kernel
for the run's macroparticle count; rewritten the same evening, before the
batch left this machine, for the revision section 3 describes. The draft's
runs (one on CUDA, one with the device hidden) are superseded by section 4.
The derivation campaign the owner then ordered the same night
(`strong_beam_derived_scales_2026_11_28.md`) moved the strong beam to its
physics form: the module's two checks of section 1 and `config.strong_beam`
are gone, the read-back prints the `:strong_beam_scale` receipt, and the
snapshot was regenerated without a run quantity; the consistency study of
section 4 was rerun on that tree (its record, section 2).

## 8. Addendum, 2026-11-28: CI run 502

The push carrying this record (`46fbd6d`) went red on CI: the examples
testset's leftover tripwire named `result/123456789/weak_strong_machine_description.machine.toml`,
the derived lattice's snapshot this example writes beside its artifact, as a
file no run had declared. The testset learns what each script writes from the
`artifact = <path>` line it prints and removes exactly those files; this
example printed its snapshot as `snapshot = `, so the cleanup left it and the
listing taken before the runs did not hold it. Locally the gate had passed
because that file already existed in `result/123456789/` from the day's
manual runs, so the listing taken before the runs already contained it: a
leftover tripwire compares against what is already there, and a result
directory populated by hand blinds it. The strong-strong example's snapshot
escaped the same tripwire on every run for a different accident: an earlier
testset of the suite writes it before the examples testset lists the
directory. The fix (the commit after `d6f42c0`): the testset also collects
`machine snapshot = <path>` declarations, the line the strong-strong example
already prints and this example now prints, and removes those files too; the
reproduction in a fresh worktree of `46fbd6d` under CI's conditions (Julia
1.12.7, the GPU hidden, an empty `result/`) and the fixed tree's run with the
seed directory cleared are in `strong_strong_loss_convention_2026_11_28.md`'s
batch record of the same push. The lesson is in `../experiences.md`.
