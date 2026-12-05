# The owner's decisions of 2026-12-04/05: every `todo.md` item that waited on the owner

**Status (2026-12-05).** Decisions only: nothing in `src/`, `test/`, `validation/` or
`profiling/` changed. The rows of [`../todo.md`](../todo.md) carry each decision to the batch
that implements it, in the order of section 3. This record holds the decisions with the
reasons the owner gave, and the measurements taken during the session to inform them
(section 5, scripts and outputs inline). Gate: none yet; the batch is markdown-only and is
covered by the full gate before the next push (AGENTS.md, Definition of Done: the gate is
owed before every push).

## 1. The session

On 2026-12-04 the owner asked for the open ledger to be read and for every item that waited
on the owner to be explained and decided one at a time: what the item is, why it needs the
owner, several options, a recommendation, agreement, then the next item. Seventeen items and
the comprehensive audit's leftovers were decided that way; the session continued on
2026-12-05 with four questions the owner raised (the PIC `green_cache` keyword, the DC
component of noise rules, the artifact lock a cancelled job leaves, the place of the
crab-noise production study), the order of work, and rules for handing work between
sessions. Where a decision needed a fact the ledger did not carry, it was measured in the
session (section 5) rather than assumed.

The read also found the ledger stale in places: the API migration row still said its push
was owed though `47a3d71` was on `origin/main`; eight rows were marked closed and not yet
archived; three rows had been answered elsewhere (the moment-observer cost by fix batch 3
unit G, the composition delivery by `c59aed6` and later CUDA-active gates, the
class-composition question by the decision of 2026-10-24); CI runs 505 to 509 were
unrecorded. This batch retires those twelve rows into the archive and records the runs.

## 2. The decisions

Each line: the item, what was decided, and the plan step (section 3) that carries it.

1. **Unit J and the crab-noise production sweep.** Separated: unit J (the cross-backend
   rounding classes, decided 2026-10-24) no longer waits for the sweep; the only rule kept
   is that J's CUDA gate run never shares the GPU with a physics run. Amended 2026-12-05:
   the production study is the owner's physics research, Octopus only the tool, so it has
   no ledger row (section 4). J re-measures every finding on the current tree first and
   takes in the radiation element's exceeded rounding class (found by API migration
   stage 3). Step 6.
2. **The full gate's length** (119 minutes on `ed448cb`; section 5.1). A parallel gate with
   the same checks, in two stages: stage 1 peels the `mpi` and `examples_validation` areas
   out of `test/suite/legacy.jl` and runs them as worker processes beside the rest, their
   independent launches side by side (target about 50 minutes); stage 2 peels the other
   eight areas in one batch with one gate, runs every file as a worker, and splits CI into
   parallel jobs (target 15 to 25 minutes). Required: an exactly-once tripwire, loud
   failure shown for a failing, crashed, hung and missing worker, a sequential-versus-
   parallel equivalence run, repeat runs for flakiness. AGENTS.md's "full gate before every
   push" is unchanged. Until then small commits accumulate locally until a gate is needed.
   Steps 1 and 3.
3. **The CUDA kernel-argument cap** (a fused line above about 930 Float32 or 495 Float64
   elements of the stage-0 mix cannot launch). A `segments` option on `CUDALaunchConfig` in
   four forms: `:auto` (default: one kernel when the line fits, today's route bit for bit,
   otherwise the fewest fitting segments), `MaxSegment(elements = n)` or
   `MaxSegment(bytes = b)`, `SegmentCuts(...)` (exact cuts by element name or position,
   refused by name when a cut does not fit), `SubLines(; level = 1, per_segment = 1)` (cut
   at sub-lines; a piece that does not fit is cut at its own sub-lines, then by size, with
   one warning naming it and the cuts in the receipt). A separate
   `measure_execution(task; variants, turns, repeats)` for any policy (GPU segments,
   threads, blocks; CPU thread counts) reports compile time, time per turn with its spread,
   allocations and whether each variant's results match the first, on copies, never from
   `execute!`; `best(report; planned_turns)` ranks by compile time plus planned turns times
   time per turn. Results must be bitwise identical across splits. Step 8.
4. **Float32 cavities refused at construction** (section 5.2). The owner's design: the thin
   cavities' strength route takes one degree of freedom, `gamma0` or the energy
   (`e0` with `mc2`, or `reference = ReferenceParticle(...)`), never `beta0` alone (ill-
   conditioned near the speed of light: about 0.5 % in `gamma0` at 275 GeV in Float32);
   `beta0` is derived at compile and the compiled object keeps both; the pair checks
   disappear for new code, only `gamma0 >= 1` stays; the voltage routes' self-check goes; the
   reference ramp's guard reads `gamma0`. By decision 6 the `beta0` plus `gamma0` spelling is
   refused by name, its call sites moved in the same batch. Step 2.
5. **The prepared ramp route's 16 bytes per turn.** Located inside the decision-4 batch,
   which changes what the route rebuilds every turn and re-measures its bytes anyway.
   Step 2.
6. **Deprecated spellings.** Every one removed now ("Octopus is still small"): the seven
   `_DEPRECATIONS` entries (`Beam` and `LumpedRadSpec` `sigma`, the `Beam` property
   `params`, `ThinStrongBeamSpec`, `hvoffset`, the `slice_*offset` keywords, `mean`), the four
   spellings behind silent `Base.depwarn` calls (backend-tag `track!`, a positional policy to
   `track!`, `GPUExecutionPolicy`, the two-component `Beam` `alpha`) and the `TrackingTask`
   keywords `actions` and `observers`. Removed means refused by name with the replacement,
   as API migration stage 7 refused the Machine-taking spellings. A standing rule follows
   (section 4). Step 2.
7. **Physics under a reference ramp.** 7a: fix now; a weak-strong strong beam's derived
   kick scale follows the beam's live energy (today `_strong_beam_factors` reads the
   construction energy and nothing warns), validated against the analytic scaling with the
   effect on a reference case measured. 7b: the owner judged the flat-turn model incorrect;
   the reference energy changes at each accelerating cavity and downstream elements see it
   within the turn, with a theory note, CPU and CUDA, and an external validation (Xsuite's
   reference-energy change at a cavity is the likely reference, Bmad not being installed).
   One design for both, 7a first and reading the reference at the strong beam's own
   position. Step 10.
8. **The recorder's nominal under a ramp, and turn modulation itself.** The record keeps
   realized values per turn, what the tracking used. The owner widened the item into a
   redesign: any value parameter may be a number, a knob expression, a turn rule (a table,
   a pure function of the turn, a noise generator, a program) or an expression mixing them;
   knobs may carry programs for shared quantities (the reference ramp's program and
   companions become knob programs); one wrapper per element refreshes all its
   turn-dependent fields each turn, refreshing that element's numbers and never recompiling
   code; the GPU sees only realized elements. A `turn_value_buffer` option on the execution
   policy (CPU and GPU, one meaning) computes K turns of values ahead and keeps them in
   memory (`:auto` from a memory budget, `0` per turn, an integer K), refilled in chunks;
   results bitwise identical with and without it. A design note comes first, reviewed by the
   owner. Step 10.
9. **The two postponed stage-5 conveniences.** 9b: `configuration_report(task)` resolving
   the attached beams through one helper shared with `execute!`, step 2. 9a: the
   default-beam swap's recompile stays postponed and is revisited in the redesign, step 10.
10. **A kind taking over another kind's constructor type** (section 5.3). Refused at
    registration before anything changes, the message naming both kinds and the type; the
    U12-8 control gets a scratch type of its own. Step 2.
11. **The knob-given values' four survivors.** (1) A knob energy below the rest mass is
    refused by name through `reference_beta` in the decision-4 batch; (2) the
    `:thin_strong_beam` kind is retired with `ThinStrongBeamSpec`, its raw form refused with
    the remedy `GaussianStrongBeamSpec`, unless an internal use is found; (3) the
    beam-versus-cavity reference check is re-measured and folded into the redesign; (4) the
    shipped strong-strong example gets distinct explicit stream ids, its old and new
    fingerprints recorded. Steps 2 and 10.
12. **Where ramps run.** Both under MPI (knob programs are data, the same on every rank; a
    two-rank against one-rank parity test first) and in strong-strong tasks (each beam's
    reference follows its program, the solvers' kick scales the live energies), as late
    stages of the redesign. Step 10.
13. **The machine description's deferred items.** Do: an automatic record of how the beam
    was built in the run artifact; a `template` label on specs derived by the class form;
    overlay files (small scenario files applied on a base machine through `with_overrides`
    and the knobs, the same refusal guards as every override route, the overlays applied
    recorded). Close: a removal verb for collision markers; collision-owned IP geometry (the
    owner finds the boost-element design good enough); a JSON export. Keep deferred:
    converters for codes other than MAD-X; filling patterns. Step 9.
14. **The Twiss acceptance shapes.** `_REAL_CLASS_MULTIPLIER` moves from 1 to 3 (the
    every-run window is [2.95, 3.36]); `_INVARIANCE_RESIDUAL_CAP` moves from 3 to 1 so the
    zero graph can never pass, after measuring how many valid cases have a floor in [1, 3);
    K11 and `c_inv = 256` are accepted and closed as undecided by any fixture; the
    benchmark-maps header is fixed at the next regeneration of benchmark C. Step 4.
15. **The turn-modulation owner items (a) to (g).** Carried by the redesign. Step 10.
16. **Thick straight multipoles on the GPU** (2.37 against 0.41 ns per particle-element, the
    BBSCL record's section 9.3). Bend or straight is decided at compile time, as `curved`
    already is; a static check found the pattern only in `LatticeMagnet`'s `_body_step`,
    which serves every thick straight multipole. Added by the owner: a GPU timing survey of
    every registered kind against a drift baseline with compiled instruction counts, and an
    opt-in SAD-style hard-edge dipole fringe beside PTC's exact map, validated by
    symplecticity and against BBSCL's implementation. Step 7.
17. **Run-artifact choices.** A mid-run `save_run_artifact` flushes every producer first, so
    a checkpoint saved from an observer is complete up to its turn; luminosity channels get
    their `s`, probes a provenance path, weak-strong channels element-name labels where an
    element has a name. Step 9.
18. **The audit leftovers** (decided as groups). Already fixed, ledger only: the CUDA-arm
    class fix, F-215, the PIC contracts' `green_type`, the PIC benchmark verdict. To unit J:
    U32-3, U37-7, the five Float32 ids. To the redesign: F-61, F-67, F-68, F-70, F-71,
    F-69 with U31-4. To gate stage 2: U33-5. To the hygiene batch: U31-6, F-179, the
    knob-valued `ref_tilt`, the inert placement `name` override, the strong beams'
    undeclared enums, the MAD-X benchmark's coasting precondition, the `:extrema` overflow,
    the crab-noise backends driver's exit status, the dead `_moment_denominator`, and the
    hand-copied lists (six CUDA route lists, `_active_cuda_launch`'s `:auto` rule, three
    spectral mesh-arithmetic copies, fifteen deposit ids, five registry restores, the PIC
    receipt shapes, the ForwardDiff twin gate), plus a `loss_report` option for
    `StrongStrongTask`, a measured verdict on `_cuda_pic_async_luminosity_enabled` (removed
    if unused, declared otherwise) and a re-run of the Gaussian slicing convergence study.
    F-60 moves to the lock work (decision 21). Closed: the device-profile fork's stale note,
    the `grid = 128` rows, the nightly script's lock and logging details. Steps 4, 6, 9, 10.
19. **The PIC `green_cache` keyword** (raised by the owner). It becomes a switch,
    `green_cache = true` (default) or `false`: Green FFTs persist across turns in the
    solver's workspace, one entry per mesh the `interaction_grid` defines. The tuning knobs
    become `green_cache_growth` and `green_cache_min_ratio`. The `:node` route gains the
    cross-turn cache on the CPU, CUDA and MPI routes (today it builds a fresh cache every
    collision, `pic_cpu.jl`), still decided at turn start. The cache is not pure
    memoization (growth 0.25 moved coordinates by 1.96e-3 relative against no cache, exactly
    0 at growth 0), so node-mode results change at that level, declared; growth 0 is
    documented as exact reuse. Step 5.
20. **The DC component of noise rules** (raised by the owner). Only the spectral producer
    excludes DC today, for every spectrum (design note D3: the band's lower edge must be
    positive). The band may start at 0: a spectrum finite at zero gets its DC bin (a real
    bin, Gaussian under `:rayleigh`, a random sign of fixed size under `:fixed`, counted once
    in the normalisation); a spectrum infinite at zero (`:pink`, a custom `1/f`) skips it,
    documented and recorded in the table's provenance; tables with a positive lower edge are
    unchanged bit for bit. Step 10.
21. **The artifact lock a cancelled job leaves** (raised by the owner; section 5.4). Four
    layers: on SIGTERM an `atexit` hook renames `<path>.lock` to `<path>.lock.cancelled`
    adding the end time and signal (an atomic release that keeps the history; the next
    writer records the cancellation in its receipt and the artifact's ledger, then deletes
    the cancelled file); on the same host a dead pid, with the process start time against
    pid reuse, is taken over automatically with a warning; the holder refreshes the lock's
    modification time about once a minute from a timer and the line carries the job id, so a
    lock on another host not refreshed for about ten minutes is reported as probably stale
    with its evidence, removal staying manual; readers give the same verdict. To be shown:
    the release in a busy CPU turn, a CUDA kernel and an MPI wait; results bitwise identical
    and turn time unchanged with the heartbeat. Step 9.
22. **The order of work**: the proposal of section 3, as written.
23. **Handoffs between sessions**: section 4.

## 3. The plan of record, in order

| step | batch | decisions | estimate |
|---|---|---|---|
| 1 | Parallel gate, stage 1 | 2 | about 2 days |
| 2 | API cleanup | 6, 4, 5, 10, 9b, 11 (1, 2, 4) | about 3 to 4 days |
| 3 | Parallel gate, stage 2 | 2, U33-5 | about 3 days |
| 4 | Hygiene batch and the Twiss tolerances | 18, 14 | about 4 to 5 days |
| 5 | `green_cache` | 19 | about 2 to 3 days |
| 6 | Unit J | 1, 18 (U32-3, U37-7, Float32 ids) | about 2 to 3 days |
| 7 | Thick magnets, the timing survey, the SAD fringe | 16 | about 3 to 4 days |
| 8 | GPU segments and `measure_execution` | 3 | about 5 to 6 days |
| 9 | Run artifact, machine description, the lock | 13, 17, 21, F-60 | about 5 to 6 days |
| 10 | Turn-modulation redesign, design note first | 7, 8, 9a, 11 (3), 12, 15, 20, 18 (its ids) | about 1 to 2 days of note, then 3 to 4 weeks |

The estimates are predictions, not measurements. Design notes: new notes for step 10 and
step 8; addenda to `design/testing_lanes.md` (steps 1, 3) and `design/run_artifact.md`
(step 9); a theory section for the SAD fringe (step 7); none for the other steps, whose
ledger rows and batch records suffice. Recommended working pattern (advice to the owner, not
a rule): a new session per batch from the handoff; within a batch three to six units in
worktrees, each red then green, one integrator, one gate; design notes may be drafted in
parallel since they need no test machine; effort max or xhigh for design and physics work,
high for mechanical units, xhigh for the closing review.

## 4. Standing rules adopted

- **While Octopus is small, a replaced spelling is removed in the batch that replaces it**,
  refused by name with its replacement; no deprecation period. Supersedes the
  deprecate-and-keep condition of 2026-11-22 (`../experiences.md`).
- **Physics studies that use Octopus are research, not Octopus development.** They have no
  ledger row; the ledger tracks only the tooling they need. Precedent: the owner's ruling of
  2026-10-18 on the beam-beam-mediated vertical response ratio. First instance: the
  crab-noise production study, whose four scope questions (sizes, seeds, the spectral and
  common-timing arms, the amplitude scan) are the owner's, outside the repository.
- **Handoffs between sessions** ([`../guides/session_handoff.md`](../guides/session_handoff.md)):
  the tracked [`../HANDOFF.md`](../HANDOFF.md) holds only the latest handoff, superseded
  ones are copied to the untracked `result/handoff/`; a session that finds a handoff awaiting
  approval verifies the state it records, presents it, and changes nothing until the owner
  approves; a handoff never holds the only copy of a decision. AGENTS.md gained one routing
  row and one authorization sentence for it.

## 5. Measurements behind the decisions

### 5.1 Where the full gate's time goes (decision 2)

The log of the API migration's full gate on `ed448cb` (2026-12-04, 694 top-level rows, CUDA
active, one native arm) parsed by the two scripts below. Summed testset time 117.4 minutes;
the 10 slowest rows hold 61.2 % of it, the 613 rows under 10 s hold 17.2 minutes. By suite
file: `legacy.jl` 104.3 minutes, every other file together about 13. The four child-process
sections: the MPI seam 24.5 minutes (six independent launches run one after another, at 1,
2, 4, 3 balanced, 2 balanced and 3 default ranks), the examples 18.2, the CUDA validation
arm 11.2, the harnesses under MPI 3.0. The machine has 128 hardware threads and 503 GB of
memory.

```python
import re, sys
pat = re.compile(r'^(?P<title>.+?)\s*\|\s*(?P<nums>[\d\s]+?)\s+(?P<time>(?:\d+h)?(?:\d+m)?[\d.]+s)\s*$')
def secs(t):
    h = m = 0.0
    mm = re.match(r'(?:(\d+)h)?(?:(\d+)m)?([\d.]+)s', t)
    return float(mm.group(1) or 0)*3600 + float(mm.group(2) or 0)*60 + float(mm.group(3))
rows = []
for line in open(sys.argv[1], errors='replace'):
    line = line.rstrip('\n')
    m = pat.match(line)
    if m and not line.startswith(' '):
        rows.append((secs(m.group('time')), m.group('title').strip()))
rows.sort(reverse=True)
tot = sum(r[0] for r in rows)
print(f"top-level rows: {len(rows)}, summed {tot/60:.1f} min")
acc = 0
for i, (s, t) in enumerate(rows[:30], 1):
    acc += s
    print(f"{i:2d} {s/60:6.1f} min  cum {100*acc/tot:5.1f}%  {t[:95]}")
for k in (10, 20, 50, 100):
    print(f"top {k}: {100*sum(r[0] for r in rows[:k])/tot:.1f}% of time")
print("rows under 10 s:", sum(1 for r in rows if r[0] < 10), " summed", f"{sum(r[0] for r in rows if r[0] < 10)/60:.1f} min")
```

```python
import re, sys, os, glob
log, suite = sys.argv[1], sys.argv[2]
pat = re.compile(r'^(?P<title>.+?)\s*\|\s*(?P<nums>[\d\s]+?)\s+(?P<time>(?:\d+h)?(?:\d+m)?[\d.]+s)\s*$')
def secs(t):
    mm = re.match(r'(?:(\d+)h)?(?:(\d+)m)?([\d.]+)s', t)
    return float(mm.group(1) or 0)*3600 + float(mm.group(2) or 0)*60 + float(mm.group(3))
rows = []
for line in open(log, errors='replace'):
    line = line.rstrip('\n')
    m = pat.match(line)
    if m and not line.startswith(' '):
        rows.append((m.group('title').strip(), secs(m.group('time'))))
tpat = re.compile(r'^@testset\s+"((?:[^"\\]|\\.)*)"')
owner = {}
for f in sorted(glob.glob(os.path.join(suite, '*.jl'))):
    for line in open(f, errors='replace'):
        m = tpat.match(line)
        if m:
            owner.setdefault(m.group(1)[:50], os.path.basename(f))
per, unmatched = {}, 0.0
for title, s in rows:
    f = owner.get(title[:50])
    if f is None:
        unmatched += s; f = '(unmatched)'
    per[f] = per.get(f, 0.0) + s
for f, s in sorted(per.items(), key=lambda x: -x[1]):
    print(f"{s/60:6.1f} min  {f}")
```

Run as `python3 -I <script> result/api_migration_2026_12_01/full_gate_batch_final.log
[test/suite]`; the log itself is in the git-ignored `result/` tree, the numbers above are
what this record keeps.

### 5.2 Float32 cavities at construction (decision 4)

Five spellings and an energy scan, Julia 1.12.4, `julia --project=.` on `47a3d71`:

```julia
using Octopus
function try_build(label, f)
    err = nothing; s = nothing
    try
        s = f()
    catch e
        err = e
    end
    if err === nothing
        println(label, " => ACCEPTED ", typeof(s))
    else
        msg = sprint(showerror, err)   # rendered outside the catch (Julia 1.12.4 hint-handler hang)
        println(label, " => REFUSED: ", first(replace(msg, '\n' => ' '), 260))
    end
end
P64 = Octopus.PMASS_EV
P32 = Float32(P64)
try_build("accel {Float32}, Float32 inputs ", () -> ThinAcceleratingCavitySpec{Float32}(1.3f9; voltage=1.0f8, e0=2.5f9, mc2=P32))
try_build("accel {Float32}, Float64 inputs ", () -> ThinAcceleratingCavitySpec{Float32}(1.3e9; voltage=1.0e8, e0=2.5e9, mc2=P64))
try_build("accel untyped,   Float32 inputs ", () -> ThinAcceleratingCavitySpec(1.3f9; voltage=1.0f8, e0=2.5f9, mc2=P32))
try_build("accel {Float32}, reference=     ", () -> ThinAcceleratingCavitySpec{Float32}(1.3f9; voltage=1.0f8, reference=ReferenceParticle(:proton; E0=2.5e9)))
try_build("RF    {Float32}, Float32 inputs ", () -> ThinRFCavitySpec{Float32}(1.3f9; voltage=1.0f8, e0=2.5f9, mc2=P32))
try_build("accel {Float32}, 275 GeV F32    ", () -> ThinAcceleratingCavitySpec{Float32}(1.3f9; voltage=1.0f8, e0=2.75f11, mc2=P32))
```

```text
accel {Float32}, Float32 inputs  => REFUSED: ArgumentError: ThinAcceleratingCavitySpec: beta0 = 0.9268998 and gamma0 = 2.6644723 are not the same reference particle. ... = 1.1920929e-7 ...
accel {Float32}, Float64 inputs  => ACCEPTED ElementSpec{:thin_accelerating_cavity}
accel untyped,   Float32 inputs  => REFUSED: (the same message)
accel {Float32}, reference=      => ACCEPTED ElementSpec{:thin_accelerating_cavity}
RF    {Float32}, Float32 inputs  => REFUSED: ArgumentError: ThinRFCavitySpec: beta0 = 0.9268998 and gamma0 = 2.6644723 ...
accel {Float32}, 275 GeV F32     => ACCEPTED ElementSpec{:thin_accelerating_cavity}
```

```julia
using Octopus
function scan(mc2, Emin, Emax, n)
    refused = 0
    for k in 0:n-1
        E = Float32(Emin * (Emax / Emin)^(k / (n - 1)))
        b, g = Octopus.reference_beta_gamma(E, Float32(mc2))
        r = Octopus.reference_pair_residual(b, g)
        abs(r) > Octopus._REFERENCE_PAIR_TOLERANCE && (refused += 1)
    end
    return refused
end
n = 2000
println("protons 1-300 GeV, Float32 pair from e0/mc2: refused ", scan(Octopus.PMASS_EV, 1.0e9, 3.0e11, n), " of ", n)
println("electrons 0.1-20 GeV, Float32 pair from e0/mc2: refused ", scan(Octopus.EMASS_EV, 1.0e8, 2.0e10, n), " of ", n)
```

```text
protons 1-300 GeV, Float32 pair from e0/mc2: refused 1429 of 2000
electrons 0.1-20 GeV, Float32 pair from e0/mc2: refused 1079 of 2000
```

The construction check (`_check_reference_pair`, fixed tolerance 1e-10) refuses an
all-Float32 pair at 71 % of proton energies and 54 % of electron energies; the rest pass
because their rounding lands on zero. The compile check (`_check_cavity_at_compile`) allows
four units of the stored precision and would accept every one.

### 5.3 A kind taking over `DriftSpec` (decision 10)

A fresh process registers a kind whose friendly constructor is `DriftSpec`, the copy-paste
mistake the ledger row describes:

```julia
using Octopus, Logging
function attempt(f)
    try
        return (f(), nothing)
    catch e
        return (nothing, e)
    end
end
show_result(r, err) = err === nothing ? "kind $(kind(r))" : "ERROR: " * first(replace(sprint(showerror, err), '\n' => ' '), 220)

template = DriftSpec(L = 1.0)
r, err = attempt(() -> DriftSpec(template; name = "d_before"))
println("1. before:  DriftSpec(template; name = ...) -> ", show_result(r, err))

# 2. Someone adds a new element kind by copying the drift's declaration and
#    forgets to rename the friendly constructor type:
io = IOBuffer()
with_logger(SimpleLogger(io, Logging.Debug)) do
    Octopus.register_element_meta!(Octopus.ElementMeta(;
        kind = :my_kicker, spec_type = ElementSpec{:my_kicker},
        friendly_constructor = DriftSpec,              # <- the copy-paste mistake
        tracking_methods = [Symplectic6DMap], example = nothing))
end
w = strip(String(take!(io)))
println("2. register :my_kicker with friendly_constructor = DriftSpec -> warnings: ", isempty(w) ? "none" : w)

# 3. Afterwards:
r, err = attempt(() -> DriftSpec(L = 1.0))
println("3. after:   DriftSpec(L = 1.0)                 -> ", show_result(r, err))
r, err = attempt(() -> DriftSpec(template; name = "d_after"))
println("   after:   DriftSpec(template; name = ...) -> ", show_result(r, err))
println("   the registry now says DriftSpec belongs to kind :", Octopus.ELEMENT_META_BY_FRIENDLY_TYPE[DriftSpec].kind)
```

```text
1. before:  DriftSpec(template; name = ...) -> kind drift
2. register :my_kicker with friendly_constructor = DriftSpec -> warnings: none
3. after:   DriftSpec(L = 1.0)                 -> kind drift
   after:   DriftSpec(template; name = ...) -> ERROR: ArgumentError: DriftSpec(template; ...): the template is a drift spec, not a my_kicker; the class form derives an element from a template of its own kind (MAD-X's `QF: Q, K1 = 1.0`). Use DriftSpec(template; ...) for a dr
   the registry now says DriftSpec belongs to kind :my_kicker
```

### 5.4 What a cancelled Julia process runs (decision 21)

```julia
fa, ff = ARGS[1], ARGS[2]
touch(fa); touch(ff)
atexit(() -> rm(fa; force=true))      # removed only if atexit hooks run
try
    while true
        sleep(0.5)
    end
finally
    rm(ff; force=true)                # removed only if the stack unwinds through finally
end
```

Run under `timeout -s TERM 8` and `timeout -s KILL 8` with two scratch files:

```text
after SIGTERM: atexit-file removed, finally-file PRESENT
after SIGKILL: atexit-file PRESENT, finally-file PRESENT
```

Julia 1.12.4 answers SIGTERM by printing "signal 15: Terminated", running the `atexit` hooks
and exiting without unwinding the stack: no `finally` block runs. The run artifact releases
its sidecar lock in a `finally` (`src/tasks/RunArtifact.jl`, the artifact's close), so every
cancelled job has left its lock behind. Measured with the process idle in `sleep`; the busy
states are owed to the lock batch.

### 5.5 CI runs 504 to 509

Read from the repository's public Actions API on 2026-12-05 and entered in the archive's
table (`todo_ledger_archive.md`, the section of this date): 504 failure (`bbe7469`, the
signal 11 whose cause was found the same night), 505 to 509 success (`f20331a`, `c59aed6`,
`72ecc84`, `7e0b74a`, `47a3d71`).

## 6. What this record does not establish

- Every estimate in sections 2 and 3 (gate minutes, effort days) is a prediction.
- The physics effects of 7a and 7b are unmeasured; their batch measures them.
- The heartbeat's cost and the SIGTERM release in busy states are unmeasured.
- The `:node` cache's speed-up and its result change at the default growth are unmeasured.
- The static check behind decision 16 read the step loops of the lattice magnets, the
  solenoid and the PTC-style elements only; the timing survey is what covers every kind.
