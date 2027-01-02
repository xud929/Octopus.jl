# U4 review of candidate1.patch: derivatives through a Beam

6c51ca9a5e9f4842b1761078dcaea201

Start 1798869306, end 1798870626 (`date +%s`). Base d8c79fe5. Patch sha256 2cd0f09d.
CPU only, four threads, Julia 1.12.4, ForwardDiff 1.5. Line numbers are on the
patched tree. Scripts are in `c3/u4/s`, outputs in `c3/u4/o`. Run one with
`c3/u4/run.sh after p7.jl out.txt` (or `base`).

## Verdict

- **No silently lost partial was found in the new code.** Every scalar that
  `_beam_number` converts is fed from a Float64 field, by every route I tried.
- **Admitted derivatives are right.** They match central differences and my own
  tracker in absolute energy and arrival time.
- **A real referenced Beam keeps every result of the chain record.** 307 runs,
  no difference from the injected reference in status, text or bits.
- **The remedy of `_DUAL_EXIT_REFERENCE` fails when a beam-beam element is in
  the line** (U4-1). Followed to its end, it gives a silently wrong derivative.
  The new paragraph in `docs/public_api.md` makes the same promise.
- Everything else is minor, and most of it is on the base already.

## Findings

### U4-1. With a strong beam in the line, the printed remedy goes in a circle and ends in a wrong derivative
Moderate. Confidence high. New text in the patch. The fixed-kick behaviour it
leads to is already on the base.
`src/tasks/Tasks.jl:3331-3336`, `docs/public_api.md:1579-1584`.

Weak-strong, physics form (`p4.jl`, `p11.jl`):

```julia
d = ForwardDiff.Dual(0.01, 1.0); T = typeof(d)
line = (ThinAcceleratingCavitySpec(394e6; strength=d, gamma0=3.0, phase=0.31),
        GaussianStrongBeamSpec{T}(; charge=-1.0, npart=1.7e12, beta=(0.55,0.056),
                                  sigma=(95e-6,8.5e-6), ns=3, sigz=0.007))
```

1. Referenced Beam: refused. "track the coordinates alone: execute!(task, rep)
   with the Phase6DRep, or a Beam built with no reference."
2. `execute!(task, rep)`: refused. "compile and track it through a TrackingTask,
   `execute!(task, beam)` with the Beam itself (not its representation), or give
   kbb and klum explicitly for a fixed kick scale."
3. Beam with no reference: refused. "the tracked beam's `charge` is 0.0 ...
   Build the Beam with `reference = ReferenceParticle(...)`", or kbb and klum.
4. What is left is a number for `kbb`, taken at the exit energy. It is accepted.
   The values equal the referenced run. The derivative of the kick with the exit
   energy is gone:

| strength 0.01, phase 0.3 | d(px) | d(py) |
|---|---|---|
| numeric, referenced Beam | 6.33649e-3 | -8.79938e-4 |
| plain `kbb` at the exit energy | -1.4879e-5 | 4.92e-6 |
| `kbb` built from `compile_runtime(station).gamma1` | 6.33649e-3 | -8.79938e-4 |

Strong-strong is worse (`p9.jl`, `p11.jl`, `p13.jl`). The same message now
reaches a `StrongStrongTask`, where the base stopped in `Float64(::Dual)`.

- `execute!(task, rep1, rep2)` has no method: `MethodError`.
- Beams without reference: "beam1 E0 must be finite and nonzero when kbb1 is not
  specified".
- Plain `kbb1`, `kbb2` at the exit energy: values equal to the last bit. The
  d(px) error is 7.1e-3 where the numeric derivative is 6.6e-3.
- `GaussianPoissonSolver(; kbb1=dual)` stops in `Float64(::Dual)` at
  `interface.jl:1711`.
- `GaussianPoissonSolver{T}(; kbb1=...)` with the dual exit energy works. It
  agrees to 2.2e-12 of 3.1e-2.

So a working remedy exists in both tasks. It is an explicit kick scale that
follows the dual exit energy. Neither the message nor the paragraph says so.
The patch's remedy test has single-cavity lines only, so it cannot see this.

### U4-2. Other places where a literal reader of the same message fails
Minor. Confidence high. New text. `Tasks.jl:3331-3336` (`p4.jl`).

- **`gamma0` beside `voltage`.** The message offers "gamma0, or reference =". The
  constructor refuses `voltage` with `gamma0`. Its own message is clear.
- **Second station, or a cavity behind the station.** `reference =
  ReferenceParticle(...)` can never work there. With the beam's reference the
  values break. With the exit energy "their derivatives differ". The next
  message gives the right recipe, `gamma1` of the compiled cavity. Following it
  works (2.8e-13).
- **Flat keywords.** `Beam(rep, ...; charge, mc2, E0)` never typed `reference`,
  but it is refused as a referenced beam. "Built with no reference" does not say
  that these three keywords make one.

These work literally on the rep and on a Beam without reference, error below
3e-13: strength, phase, gamma0, `voltage` with `reference=` or `e0`/`mc2`, a
live phase, misaligned and rolled, nested `BeamLine`, and a RunArtifact.

### U4-3. A switched-off station refuses a phase seed that cannot move the exit
Minor. Confidence high. New in the patch. On the base it was a `MethodError`.
`Tasks.jl:3337-3342`.

`ThinAcceleratingCavitySpec{T}(394e6; strength=0.0, gamma0=3.0, phase=Dual(0.3,1.0))`
on the referenced Beam is refused. The numeric exit is 3.0e9 for phases 0.0, 0.3
and 1.0. The cavity map is the identity there. The same holds for a live
strength that is 0 at the nominal and at the turn. The message then states a
dependence that does not exist. A strength that is zero with zero partials is
the only such case I found. A seeded strength at zero crossing is refused too.
The author's report chose that.

### U4-4. The first sentence of the new paragraph is too strong
Minor. Confidence high. New text. `docs/public_api.md:1579`.

"Dual coordinates track through a `Beam` as they do through a bare
`Phase6DRep`." A ring or PTC cavity whose `gamma0`, `e0`, `mc2` or `charge` is
seeded tracks bare and is refused on a referenced Beam ("is the executing
beam's, but it carries a derivative", "name the executing beam's particle").
In the replay below this happened in 43 of the 307 runs. The refusals are
right and their remedies work. The paragraph names only the exit-energy case.

### U4-5. A failed `write_beam_coordinates` leaves a torn record, and the next read is silent garbage
Minor to moderate. Confidence high. Already on the base, bare and Beam alike.
`src/beam/Beam.jl:2391-2404`, missing from the author's table.

The header `UInt32(n)` is written before `Float64.(...)` fails. The path form
appends by default, so an existing good file grows by 4 bytes. After a further
good write:

```
size 196 -> 200 ; record 1 x [7.8e-97, -1.6e195, -4.4e-252, -5.9e126]
```

`read_beam_coordinates` returns this without an error. In a longer file the next
record index reports "TORN". Converting before writing the header would fix it.

### U4-6. Loss rows of a RunArtifact stop after the whole window was tracked
Minor. Confidence high. Already on the base, bare and Beam alike.
`src/tasks/RunArtifact.jl:3462`, missing from the author's table.

A line with an aperture that kills a particle, dual coordinates and a
`RunArtifact` raises `MethodError Float64(::Dual)`. All turns have run.
`next_turn` stays 0 and the file exists. Without a loss, or without the
artifact, the same line works and keeps its partials.

## The author's neighbour table

"Bare" means the base behaves the same with a bare rep. No row drops a partial
silently. `p5.jl` on both trees, `p8.jl`, `p13.jl`.

| Row | Result | Statement | Particles moved | Base, bare |
|---|---|---|---|---|
| RunArtifact with a strong beam | confirmed | `Float64(lum)`, `Tasks.jl:2430` | yes | same |
| BPM, also scheduled | confirmed | `sum(Float64, v)`, `BPMObserver.jl:289` | yes | same |
| MomentObserver, in line or as hook | confirmed | `Float64(x[i])`, `BeamObservers.jl:1387` | yes | same |
| CoordinateSnapshotObserver | confirmed | `Float64.(Array(...))`, `BeamObservers.jl:1133` | yes | same |
| Strong-strong equal area | confirmed | `cumulative[end] = one(T)`, `slicing.jl:270` | yes, by the elements before the collision | same |
| `write_beam_coordinates` | confirmed, and it tears the file (U4-5) | `Beam.jl:2402` | nothing tracked | same |
| dual npart, charge, mc2, E0 | confirmed, zero partials too | `Beam.jl:2126`, `reference.jl:137,139` | nothing tracked | same |

Others of the family:

| Place | Result |
|---|---|
| PIC and GaussianPIC solvers, CPU | `MethodError plan_fft!(::Matrix{Complex{Dual}})`, `interface.jl:1402`, after moving. So `pic_cpu.jl:438` and `gaussian_pic.jl:1248` are not reached. Same on base |
| Spectral solver | `MethodError _spectral_ws_setbox!`, `spectral.jl:819`, after moving. Same on base |
| `strongstrong/interface.jl:5483`, Gaussian solver with an artifact | `Float64(lum)`, after moving. Same on base |
| `Track.jl:955`, `_ElementBoundaryScale` | `MethodError`. Only the rounding reader builds it. No task reaches it |
| LumpedRadSpec in a dual type | refused by name at compile, nothing moved |
| `particle_tunes` in a dual type | refused by name at construction |
| apertures without artifact, `PhaseSpaceResetSpec`, `save_run_artifact`, `record_turn_values`, `record_turn_times`, `beam_statistics`, receipts, `repr` | work and keep the partials |
| strong-strong with the Gaussian solver and equal_count, equal_width, normal_quantile or specified slices | works, differences agree to 1e-8 relative |

Equal area is the default slicing. A plain dual strong-strong task therefore
fails after the first drift on both trees.

## Checked and found sound

**Derivatives** (scope 1). Errors are absolute. Sizes are the largest entries.

| Case | Seeds | First | Second |
|---|---|---|---|
| crab, quadrupole, drift, 3 turns, 3 particles | 6 coordinates, strength, phase, gradient | 2.5e-14 of 1e-2 | 6e-15 |
| two thin rings, quadrupole, 3 turns | same | 2.8e-14 of 5e-2 | 1.2e-14 |
| live ring phase with finite cavity | same | 3.4e-14 | not run |
| voltage-only ring and finite cavity | both voltages, phase, coordinates | 2.4e-14 | 4.8e-15 |
| strong beams, 3 turns | population, both sizes, offset, gradient, coordinates | 8.2e-14 of 1e-3 | 2.4e-13 |
| strong, station, quadrupole, strong, static and live phase | population, size, gradient, coordinates | 3.3e-15 of 1e-3 | 8e-17, static |
| programmed ring with station and strong beam, 3 turns | voltage, population, gradient together | 2.4e-13 of 1.4e-2 | 3.2e-11 of 6.9e-2 |
| misaligned, rolled, nested line with a bend | strength, gradient, field together | 1.8e-14 of 0.15 | not run |

- Mixed second partials from numeric runs alone agree to 1e-13. A zero outer
  partial around an active inner one equals the first-order run with `===`.
- Bare, no-reference, flat and referenced results are equal with `===` wherever
  more than one of them is admitted.
- **Independent reference** (`p7.jl`). My tracker carries total energy, momentum
  in eV and arrival time in 200-bit arithmetic. It was compared with a three-turn
  ring of two cavities, a station with drift and ring, and a voltage-only ring
  behind a station. Worst relative error is 3.4e-15, first and second order.
- **Strong beam behind a station** (`p2.jl`). The kick derivative equals an
  explicit `kbb` computed by me from the exit energy, difference exactly 0. The
  entrance energy would miss by 3.2e-3 of 3.6e-2.
- Float32 duals agree with Float64 duals to 2e-7 relative, static, live, strong
  and programmed. In the programmed ring their values equal the Float32 numeric run.
- A beam carried from a station task into a strong-beam task over two windows
  keeps the derivative, 1.4e-14.

**Plain scalars** (scope 2, `p6.jl`, `p6b.jl`).

- `Beam.npart` is Float64, both references are `ReferenceParticle{Float64}`.
- Dual E0, p0c, gamma0, brho, mc2 and charge all stop in `ReferenceParticle`.
  A hand-made `ReferenceParticle{Dual}` stops in `Beam`. Setting
  `beam.reference` is refused by name.
- A knob holding a dual cannot be a reference energy or a program. `TurnProgram`,
  `TurnValue` tables, nominals and functions returning a dual are refused by
  name before tracking. So are products of a dual with a live source.
- Dual charge or npart of the strong beam, beside a live partner or from a dual
  knob, keep their partials in `kbb` and `klum`, static and live. Explicit dual
  `kbb`/`klum` also do. Changing only a partial with `set_knob!` recompiles.
- A dual charge in an untyped or Float64 strong-beam spec is a `MethodError` at
  construction, loud and already on the base.

**Chain record through a real Beam** (scope 3, `p3.jl`). I ran the five testsets
with every `execute!` repeated four ways: bare, injected, real referenced Beam,
Beam without reference.

| Testset | Runs | Dual | Injected equals Beam |
|---|---|---|---|
| Two cavities on one reference | 66 | 43 | all, text and bits |
| An accelerating link | 78 | 52 | all |
| A cancelled derivative | 119 | 97 | all |
| A reference in scope | 33 | 16 | all |
| A programmed ring | 11 | 5 | all |

A Beam without reference equals bare in all of them. 37 dual lines with a seeded
station are admitted bare and refused on the Beam by the new message. That is
the intended change. It includes the zero crossing and the closed bump. Two
assertions failed in my copy because my text substitution changed a quoted
string. They are not defects.

**Refusal timing** (scope 4). In every refused case the coordinates were
unchanged and `next_turn` was 0. I could not build a partial that only the live
turn has. So `_refresh_at!` and `_accelerating_exit_reference` never raised it
after tracking. Hand-compiled cavities are refused earlier by the survey walk.
At a compile refusal the artifact file is not created.
Admitted as they should be: a seed in a crab, quadrupole, offset, frequency or
later ring, zero partials, nested zeros, an exactly cancelled partial, and a
plain station followed by seeded voltages.

**The patch's own tests.** The five new testsets pass here: 48, 72, 11, 33, 32.

## Not checked

- CUDA (also `BeamObservers.jl:1543`, read only), MPI, the full gate and the suite files beyond the extracted testsets.
- Numeric bit identity before and after. That is the other reviewer's scope.
- Coordinates that already carry a station's derivative and are then wrapped in
  a new Beam with a plain reference. No check is possible there, and the run is
  accepted. The docs could say it in one line.
