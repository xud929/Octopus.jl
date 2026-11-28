# The weak-strong example from a machine description (2026-11-27)

The owner asked, after the suite split of the same day, for a new example: a
weak-strong simulation whose beam line and reference particle are defined in a
TOML configuration, with a module that reads the TOML, adds a noise rule to
the crab cavity and modifies the lattice, and then runs the simulation. This
record holds the design, what the probes found, the runs, the checks and the
gate. The example is `examples/weak_strong_machine_description.jl` with its
snapshot `examples/weak_strong_machine_description.toml`; the catalogue entry
is in `src/examples/Examples.jl` and the registry snapshot lists it.

## 1. Design

The machine description already decided the shape (`design/machine_description.md`
D11, D13, D14; `design/machine_description_followups.md` R1, R10, R12): the
TOML snapshot is the flat data form, one self-contained file per machine; the
multi-file description is a Julia module that reads one-lattice snapshots and
derives what differs; a run's variant of a lattice is `with_overrides`; a beam
is a run object built on the lattice's reference, never part of the machine.
The example follows it exactly:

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
  are one set of numbers, nothing typed twice), and derives `HSR_RUN` through
  `with_overrides`: a `WhiteNoise` rule on every active harmonic of `TCCB` and
  `TCCA` (phase and strength, each slot its own stream, `10 + slot` and `20 +
  slot`, the beam on 1 and the file's radiation element on 2), and the strong
  beam's per-slice kernel rebuilt for the run's macroparticle count (below).
  A zero rms leaves a slot inactive, so the noise-free reference run is the
  same file with both rms at zero.
- **The run.** The weak `Beam` from the file's reference and the IP point
  (the emittances from the configured sizes over the file's betas; the file's
  longitudinal beta is checked equal to the configured `sigz / sigd`, and the
  file's `kbb` against the configured strong bunch through the reference's
  own `r0`, `mc2` and `E0`, so the config and the file cannot describe two
  bunches silently); `TrackingTask(HSRMachine.lattice)` with a `RunArtifact`
  recording the turn modulation, `execute!` in an execution audit, the derived
  lattice's snapshot written beside the artifact.
- **The read-back.** The turn-modulation receipt and provenance, the recorded
  series' realised rms per slot against the requested rms, the luminosity,
  the emittances, and `read_machine(out)` compared equal to
  `Machine(HSRMachine.lattice)` with the embedded kernel's `klum` equal to the
  run's; the source file re-read and compared equal to the source lattice.

## 2. What the probes found

- **`klum` is the one run quantity the file stores.** The strong beam's
  per-slice kernel carries `klum = N_strong N_weak / n_macro`, which divides
  by the weak beam's macroparticle count; a snapshot therefore binds the
  machine to one run size. The gaussian kind declares no `klum` (its keys are
  `thin`, `ns`, the slice tables, `sigz`, `slice_method`, ...), so
  `with_overrides(lattice, "HSR/GSB" => (klum = ...,))` is refused by name,
  correctly; `GaussianStrongBeamSpec(spec; klum = ...)` through the class form
  would meet the constructor's "either `thin=` or own parameters" refusal; and
  the kernel's own kind's class form, `ThinStrongBeamSpec(kernel; klum = ...)`,
  works but prints the deprecation warning of that spelling. The route that
  is clean: rebuild the kernel through the flexible form,
  `ElementSpec{:thin_strong_beam}(merge(params(kernel), Dict(:klum => klum_run)))`,
  and hand it to `with_overrides` as the placement's `thin`, a key the kind
  declares; the compiled strong beam carried the new value (`rt.thin.klum`
  2.0 against 1.18e18 in the probe) and the embedded snapshot shows it. The
  design question this leaves is the `todo.md` row.
- **A rule through an override reaches the cavity**, and the source lattice
  does not change: the probe's effective spec of `HSR/TCCB` on the variant
  carried `(WhiteNoise(1e-4; rng_id = 11), WhiteNoise(1e-4; rng_id = 12),
  nothing)` and the source's stayed `(nothing, nothing, nothing)`; the derived
  lattice round-trips through its own text (`parse_machine(machine_toml(Machine(var)))`
  equal).
- **`find_entries` returns indices**, not entries; the module's `spec_at`
  reads the placement through `line_entries(lattice)[only(find_entries(lattice, path))].spec`.
- **The catalogue tripwire** holds every listed object to a word-boundary
  match in the script's text: the first draft said "lattice" everywhere and
  never `Lattice`, and the testset said so (73 of 74); one comment names the
  type now.

## 3. The runs

Both at the suite's size (2 turns, 10,000 macroparticles, seed 123456789),
from the project root, `julia --project=. examples/weak_strong_machine_description.jl`.

- **CUDA** (`:auto` on the RTX 4500 Ada): the receipt names `TCCB` and `TCCA`
  with `phase_noise[1]`, `phase_noise[2]`, `strength_noise[1]`,
  `strength_noise[2]` white (the third harmonic has zero weight and stays
  inactive); provenance stream ids 11, 12, 14, 15 and 21, 22, 24, 25; the
  realised-over-requested rms ratios of the eight two-turn series between 0.21
  and 0.84 (one sigma at two turns is 0.5); luminosity mean
  1.0798501019714584e30 over 2 turns; eps_x 1.12888e-8 to 1.12912e-8 and
  eps_y 1.00563e-9 to 1.00548e-9 against the design 1.128125e-8 and
  1.0034722e-9; the embedded machine equal to the derived lattice, its
  kernel's `klum` 1.18373843e18 (the run's, equal to the file's at this
  count); the source file re-reads equal to the source lattice.
- **CPU threads** (`CUDA_VISIBLE_DEVICES=""`, CI's path): the same receipt on
  `CPUThreadsBackend`, luminosity mean 1.0798501019714585e30 (one ulp from
  the CUDA value), the same equalities.

## 4. Checks and the gate

- Extracted (`result/gates/split/example_extracted.log`, the first run with
  the `Lattice` word missing, then the rerun): "the Example core object
  answers with real scripts" 74/74 after the comment, "No committed script
  constructs a retired observer or task spelling" 41/41, "Architecture
  integrity" 50/50 with the regenerated registry snapshot (two lines added,
  the new entry and its objects).
- "Every example script runs against the current interface", extracted on
  the final tree (`result/gates/split/examples_testset.log`): 23 of 23, 13 min
  10 s, every catalogued script and both harness directories' scripts run,
  the new example among them on the `:auto` device line.
- The full gate at CI settings, CUDA active, on the committed tree: [GATE].

Not verified: a long run (the defaults are the suite's two turns; the noise
response is a measurement for `config.turns` of order 10^5, the crab-noise
example's study); `:multiprocess`, which this example does not offer (the
weak-strong example shows the launcher form).

## 5. Files

`examples/weak_strong_machine_description.jl` (new), `examples/weak_strong_machine_description.toml`
(new, the snapshot with its header), `src/examples/Examples.jl` (the catalogue
entry), `docs/registry_snapshot.md` (regenerated), `docs/public_api.md`
("Describe A Lattice"), `docs/design/machine_description_followups.md` (R10's
status), `docs/todo.md` (the `klum` row), `docs/README.md` (this record).
