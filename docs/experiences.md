# Experiences

The recurring lessons this project has paid for, distilled from the completed
work now frozen in
[`history/todo_ledger_archive.md`](history/todo_ledger_archive.md) and the
audit records beside it. AGENTS.md states the working rules; this file is the
evidence base — each lesson names the incidents that taught it, so a future
session can weigh the rule against what actually happened. When new work
teaches something reusable, it lands here (dated), and the full record goes to
`history/`. A number quoted in a lesson with no record pointer beside it was
measured in that session's scratch and is recorded only here (stated
2026-10-22, comprehensive audit F-235, U55-7).

## A check must be able to fail

- A lesson can still apply long after its heading was written. On
  2026-12-29 the [compiler probe](history/audit_cuda_device_2026_12_29.md#smaller-call-boundaries)
  exited successfully with four of 28 expected rows. Its reader caught
  the omission. The [agent harness plan](history/agent_harness_plan_2026_12_29.md)
  uses that case to check whether a future agent finds and applies this
  lesson. Preserve the evidence when moving a lesson or revising its scope.
- The effectiveness contract's original success message counted 353 checked
  while 112 declared parameters were dropped by two `continue`s with no trace —
  an unrun check reported as a pass, in the file whose job is to forbid that
  (U4-2). Every verdict the contract does not reach is now a counted metric.
- The aperture half could not fail at all: the probe killed its particle,
  `NaN <= atol` is false, and all 11 aperture parameters fell through both
  comparisons into "checked" whatever the map did (U4-1, closed 2026-08-16
  with the NaN-aware comparator and the survivable corner probe).
- The element metadata validator caught 1 of 13 injected defects because its
  checks compared values that route through the same object — `x == x` in
  three different costumes (U12-8; its two successor rows closed 2026-09-07,
  `history/todo_ledger_archive.md`).
- Every can-fail control the suite carries exists because an earlier control
  could not fail: `status in (:passed, :failed)` asserts nothing (U16-2).
  Corollary learned twice since: the control's exemplar must be chosen so no
  probe improvement can un-inert it — `drift.nst` stopped serving when the
  drift probe gained kick content, and `marker.x_offset` never could serve
  because its exemption exists precisely for last-bit hair the sweep counts as
  consumed.
- The field named after an option carries what the consumer DID with it,
  never a copy of the field. The effectiveness contract certifies an option
  by finding that field in a receipt with the requested value, so a receipt
  that echoes the field certifies a loop that never read it (U4-6, and nearly
  again on 2026-09-04: a draft of the pair-schedule receipts put the request
  in `batch_mode` and what ran in a sibling field, and an adversarial review
  of the plan caught it before the gate did). Write the literal in the branch
  that executed; put the request beside it under another name.
- A rejected fixture must be one the defect can reach. Measuring the
  rejected side of the stage 2 Twiss tolerances (2026-09-11), the wrong
  formulas were fed the suite's own fixtures and three of them scored a
  rejected ratio of 0 instead of the required 10: on an uncoupled cell
  `R = 0` has no sign to drop, and on every plane with `kappa^2 = 1` the
  wrong gamma `(1 + alpha^2)/beta` IS the (M1) gamma, including the
  `kappa = -1` plane that the design row `det R = -0.5` produces by algebra
  (`u = 1/(1 + det R) = 2`). The fixture was not rejected because the
  defect had nothing to act on there, not because the check was weak. Pick
  the witness fixtures where the wrong and the right formula differ by
  O(1), state that condition in the script, and count the fixtures it
  excludes.

## A filter keyed on a proxy stops checking when the proxy moves

- `SolverOptionEffectivenessContract` chose what the DEVICE must honour with
  `!(CPUThreadsBackend in meta.supported_backends)` — a stand-in for "only CUDA
  reads this". Teaching the CPU soft-Gaussian to read `batch_mode` (2026-09-04)
  therefore removed the option from the device half silently: nothing went red,
  because a check that stops running is not a failing check. The CPU half
  gained a case and the CUDA half lost one, and the net assertion count barely
  moved.
- Ask the question you mean. The filter now says "CUDA reads it, and either the
  CPU cannot see it or it is an execution choice", which is the actual
  precondition for the assertion that follows ("the result must not move").
- Enumerate before widening a filter: printing exactly which options the new
  predicate admits that the old one did not turned an unbounded-feeling change
  into a one-line risk (it admitted exactly the option that had just fallen
  out).

## Measure before designing, and record the negatives

- Price conversion at the actual call boundary. On a 300-entry line,
  passing the original tuple to the occupancy query converted it again
  even with a warm occupancy cache. An indexed walk and a query on the
  ready argument cut preparation from 14,960,192 to 262,184 B without
  retaining a beam or loss record across windows. Test whole-tuple
  extensions on both Adapt entry points. An outer Octopus wrapper can
  hide the operation that makes a tuple method applicable.
  [CUDA setup, 2026-12-29](history/audit_cuda_device_2026_12_29.md#3-short-cuda-windows-and-host-setup).
- Bracket the profiler with ordinary windows. Tracing a million-particle
  PIC run left device activity near 42 ms per turn but increased the
  observed span from about 86 to 148 ms. Even a device-only trace added
  gaps. In a separate experiment, removing all reported spills from a
  repeated patch changed its numerical fingerprint with little change
  in turn time. Compare complete calls and both endpoints before acting
  on one hardware metric.
  [CUDA measurements, 2026-12-29](history/audit_cuda_device_2026_12_29.md#4-float32-pic-on-float64-beams).
- Check the source actually loaded, including absolute and relative
  paths and a preloaded package. Git run in a source directory can
  report a clean nonexistent subdirectory or the commit enclosing an
  untracked export. Verify the entry file is tracked before using HEAD.
  [Survey correction, 2026-12-29](history/audit_cuda_device_2026_12_29.md#survey-provenance-correction).
- The F16 velocity-slip closure shipped only on its third design; the first
  two were plausible and measurably wrong, and both dead ends are recorded in
  the theory note so nobody rediscovers them (arc_survey_and_velocity_slip.md §4).
- The `tune()` "physics discrepancy" was an FFT interpolation bias growing as
  1/ν — instrument error masquerading as physics until measured down.
- Node-solve caching / the ~1e-4 interpolation floor closed NEGATIVE twice: it
  introduces more error than it removes. Standing decision; reopen only with
  new evidence.
- The CPU-threading campaign mis-attributed its ceiling twice before measuring
  it (CPU-time inflation was GC threads, a red herring; the wall ceiling is
  memory bandwidth, established by three independent tests including a
  cache-resident positive control).
- The curved-magnet-vs-patches question (2026-08-16) split exactly along
  measurement lines: free-space patches stall at the field-free wedge
  aggregate; the pole-face wedge maps converge like 1/N to the Ψ₂ floor. The
  wrong construction's stall value is pinned in the suite as a negative
  control.
- The machine-description design (2026-11-24, `design/machine_description.md`)
  was about to specify a TOML emitter of its own because the standard
  library's printer "is basic", a claim made in conversation and never
  measured. A ten-line probe run before the note showed `TOML.print` takes
  `sorted`, `by` and `inline_tables` keywords and prints shortest round-trip
  floats, so the emitter is a thin wrapper choosing the inline set and the
  key order; the same probe confirmed the parser handles mixed arrays, nested
  inline tables and quoted dotted keys. The probe cost less than the paragraph
  it replaced; a library's limits are measured, not remembered.

## Derive, don't hand-copy — and give every derived list a tripwire

- The one-place fold-site table fell behind twice in two days (U11-3, U15-7),
  each miss turning a placement override into a written-reported-never-read
  no-op; fold sites are now declared BESIDE each fold and verified at every
  construction.
- An unread duplicate WILL drift: the PTC generator once carried its own copy
  of each case's Octopus spec that nothing read, and it had already drifted
  (U21-6). The spec table lives in exactly one place now.
- `_LATTICE_BODY_KEYS` is `keys(_LATTICE_BODY_PARAMS)` — the list cannot
  disagree with the table it indexes (U9-2). The curved-frame symplecticity
  sweep DERIVES the set of kinds carrying both curvature and field, and that
  tripwire fired correctly the moment the U9-2 schemas landed, demanding the
  five new routing cases on the spot.
- The registry snapshot is regenerated, never hand-edited; a stale snapshot
  aborts the suite loudly.
- The LABEL beside a derived number is a hand-copy too. The stage 1 Twiss
  measurement (2026-09-11) computed every extreme from its fixture set and
  typed the name of the extreme fixture by hand; twice in one session the
  name was wrong ("the TBA+sext finite-difference matrix" for a value that
  belonged to a 1e-10 entry perturbation), while the number beside it was
  right. Carry the name with the value and print the argmax's own name.
- A derivation by regex is a hand-copy of the grammar, and a tripwire that
  shares its blindness cannot fire. API migration stage 7 (2026-12-03) made
  the existing-driver wrapper derive its recorded symbols from the driver's
  text, `^\s*const NAME =`, with a parser-based tripwire that kept only
  `inner.args[1] isa Symbol`; the drivers' `const BENCH_RANK, BENCH_RANKS =
  let ... end` is an `Expr(:tuple)` on the left, so the derivation dropped
  both names and the tripwire, blind to the same form, passed (the stage-7
  review's lead U4-1, measured on the live tree). Derive through the parser,
  keep the regex as the lower bound the parser must contain, and make the
  tripwire compare the recorded set with the parsed set, so a dropped name
  fails whatever form declared it.

### A RULE gets hand-copied too, and the missing copy is the last one written

The hand-copy lesson was learned on lists — case tables, spec tables, fold
sites. The 2026-09-06 neighbour audit found the same failure in a one-line
RULE. "A decision that gates a collective must be broadcast" was written three
times, once per solver that divides, each with a comment explaining why:
`pic_cpu.jl`, and both spectral routes. Gaussian-PIC, the fourth solver and the
last divided, rides the identical slice-aligned transport and did not have it —
so a `PredicateSchedule` answering differently on two ranks skipped sends its
pair coordinator was already blocked on. A deadlock, in a public option, with
no error.

Three tells, each of which is cheap to look for and any one of which would have
caught it:

- The rule was stated in the design note as a general requirement and nowhere
  as a mechanism. Prose that says "must" with no single place that makes it so
  is a list of future omissions.
- The comment was copied with the code. Three sites carrying the same sentence
  is the signature of a rule that wants to be a function.
- The omission was in the LAST sibling to be written. A rule established while
  implementing N-1 of something is at its weakest when N arrives, because by
  then it reads as settled.

The repair for a copied rule is the same as for a copied list — one source and
a tripwire — but the source is a function every consumer must route through,
not a table they read. Where that function already exists, as it did here (one
memoized schedule consult shared by all four solvers), the copies are pure
liability.

## Loud beats silent — and loud-but-wrong is worse than silent

- A typo'd physics key stored as silent metadata is silent wrong physics; the
  unknown-key warning exists for that. But before the schemas told the truth,
  that warning claimed keys the runtime READS were "NOT being tracked" —
  measured shifts up to 5.8e-2 — loud AND wrong (U9-2). A warning that lies is
  worse than none.
- Count tripwires catch what silence hides: the dropped-charge tripwire caught
  83% of a slice silently discarded the day it landed; the accelerating-cavity
  count tripwire caught a kept-whole hidden cavity that compiled and ran
  multi-turn.
- Fast-lane skips print a banner naming every skipped gate: a checkpoint that
  looks like a finish line is how coverage quietly narrows.

## Exemptions and allowlists age

- An exemption for a parameter that has become effective excuses it forever,
  silently — the direction that matters. The stale-exemption tripwire (U4-17)
  catches entries the sweep never reaches; nothing mechanical catches a wrong
  one, so retiring exemptions beats accumulating them (drift.nst and
  drift.integrator_order were retired the day a loaded drift genuinely split).
- Thirty copies of one reason is worse than one: kind-independent facts
  (`name` is carried, never consumed) get one entry, not per-kind copies each
  needing its own staleness bookkeeping.

## A probe must put the parameter where it can act

- `highest_fringe` at a pure-k1 quadrupole capped nothing; `fringe` at
  highest_fringe=1 compiled four bitwise-identical maps (U4-4). The probe
  table's own rule: conditional parameters sit in a configuration where they
  can act.
- The misalignment CONVENTION is observable only with all six placement
  degrees of freedom nonzero — measured 0.0 at single offsets, 1.294e-4 at the
  full shape (U4-12). One central merge enriches every probe identically.
- The curved-frame truncation taught the two-sided version: a normal K_n needs
  `curved_order >= n+1` to reach the curved body at all, while the truncation
  STEP is invisible without high-order content to correct — the multipole
  probe needed its own working point where both are simultaneously visible
  (U9-2).
- An aperture's map is the identity for survivors, so its only strong
  observable is the alive/dead flip — which requires a baseline that LIVES,
  and shrinking-limit alternatives, because the generic perturbation only ever
  grows a value (U4-1).

## Two spellings of one truth are reconciled by construction, not convention

- `k1` and a nonzero `kn[2]` together THROW rather than letting one spelling
  silently win; `angle` contradicts `h`/`b0` and throws; a `harmon` cavity
  compiled without its ring context carries a NaN sentinel and REFUSES to
  track rather than guessing a frequency.
- A constrained pair is one degree of freedom: `beta0`/`gamma0` are perturbed
  JOINTLY on the physical manifold, after the generic sweep "checked" beta0
  at 1.12 — faster than light (U14-4).
- A positional convenience is a second spelling of a keyword. Stage 1 of the
  API migration (2026-12-01) found all five positional families (the two
  Lorentz boosts' angle, the thin RF, accelerating and crab cavities'
  frequency) letting a keyword of the same name beside the positional argument
  win silently, the crab cavity's copy skipping the frequency check and the
  conversion to the element type (`ThinCrabCavitySpec{1}(4e8; frequency =
  -1.0)` stored -1.0), and the typed forms resolving an unequal `numeric_type`
  keyword in opposite directions (the RF cavity took the keyword, the other
  33 kinds the parameter). The reconciliation is a test, not a convention:
  `test/suite/element_constructors.jl` derives every positional convenience
  from the constructors' methods (one positional argument named as a declared
  parameter), refuses the duplicate on each and the unequal type on every
  typed form, and pins the derived set by name, so the next convenience fails
  there until it is covered.
- A name stored twice is two spellings too, and removing one moves the check.
  Before API migration stage 2 a `Lattice` stored a name beside its top
  line's, and 140 of the 534 lattice constructions the stage's census logged
  in the suite gave them different values; a snapshot could key a lattice
  apart from its line, and the old adoption idiom `Lattice("R"; line = L)`
  would have silently doubled every path to `R/R/...` once a name meant a
  composition. Stage 2 reads the name from the line instead (`lattice.name`
  delegates), refuses the equal-name spelling by name, and refuses the
  two-name snapshot with both remedies. The cost of one spelling on a MUTABLE
  object is that construction-time checks no longer hold: a machine's key
  uniqueness is re-checked at every lookup, export and task admission
  (`_machine_names`), because renaming a top line now renames a key.

## External codes: measure their conventions, never read them

- MAD-X RBEND `L` is the CHORD by default (`rbarc`); MAD-X `sbend, tilt=` is
  Octopus `ref_tilt`, NOT `tilt` — the keyword trap the whole ref_tilt feature
  exists for; PTC's `T` is conjugate to delta with opposite orientation; MAD-X
  TFS output truncates to 10 digits unless `set, format="22.16e"` — which once
  masqueraded as a 3.9e-10 physics deviation.
- MAD-X 5.03.06 IGNORES `k0` on SBEND for PTC (measured bit-identical with k0
  absent, 0, 0.12, 1e-6), so `h != b0` has no spelling there; EFCOMP field
  errors DO transfer, take INTEGRATED strengths, and are the only door to
  orders above K3 on a thick element — the k3 ceiling is MAD-X's attribute
  surface, not PTC's.
- PTC's wedge branch reads a module variable left with no initializer; its
  MAD8_WEDGE branch hardcodes (1,2). Both are now declared behavior in
  `wedge_coeff`'s metadata because they were measured, not because any manual
  says so.
- PTC ptc_twiss carries its own proton mass (0.938272081358 GeV, measured
  2026-09-15 from a thin-cavity M65 that missed the header-beta0 formula by
  3.4670291637617368e-10 and closed to 1.1102230246251565e-16 at the
  effective beam); MAD-X twiss scales its (T, PT) by beta0 and omits the
  slip; xtrack's (zeta, delta) needs only the slip shear Sh(-C/gamma0^2).
  The conversion law per code is now a table header line, not prose.
- BBSCL (2026-11-22, `history/bbscl_comparison_2026_11_22.md`) scales both
  strong-strong kicks with the ELECTRON classical radius and no charge sign
  (`bbcol3d.cu:284-285`), prints its luminosity per particle pair in cm^-2,
  takes the half crossing angle, rotates its longitudinal plane by `-nu_z`,
  and reads SAD integrated strengths where Octopus reads per-metre ones. None
  of this is written anywhere in its tree; each was read from the source and
  then confirmed by a small matched run before the production runs (the
  first-turn luminosity agreeing to 0.1% was the receipt that the
  `N_e m_e/m_p` workaround did what the reading said). An external code with
  no sample input and no manual is compared by reading its parser, writing
  the smallest input that runs, and matching one observable before trusting
  a timing. Its clock bit too (record section 9.1): `gpu_time` closes after
  a 147 MB text dump of the beam, so the per-turn numbers first recorded
  were a total divided by a turn count; a foreign clock is read as a slope,
  the same input at two run lengths. And the attribution written from
  reading both codes (the integrator order) was wrong: a per-element
  decomposition, one kind per arm against a baseline and summed back to the
  full turn (2%), put half the lattice gap in the dipole fringe model and a
  third in a branch the physics never takes, settled by `@eval` variants of
  the one method with bit-identical physics. Measure before attributing.

## Mechanics that bit more than once

- `Core.Box` closure captures broke performance or correctness THREE times in
  one campaign (reused variable names, both-branch assignment); the tripwire
  that hunts it earns its keep.
- A docstring is detached by any expression inserted between it and its
  target: the tripwire caught the same mistake twice in two days
  (`_PLACEMENT_PROBE_DOF`, `_LATTICE_BODY_PROBE`). Put new consts ABOVE the
  docstring block.
- Backticks in `git commit -m` are command-substituted by the shell; commit
  messages go through `git commit -F <file>`.
- Test pins must use representable arithmetic: `(1.0 + 1e-9) - 1.0` is not
  1e-9, and `isapprox` at tiny magnitudes fails on the representation error of
  the pin itself.
- A NamedTuple iterates VALUES; iterate `pairs(...)` for key-value loops.
- Generated artifacts are written to a temp file and renamed on success —
  truncating the committed reference before the first of 55 jobs runs leaves a
  partial artifact on any mid-run failure (U24-10).
- Warnings that fire per compile need `maxlog` and a content-keyed `_id`: a
  knob sweep recompiles thousands of times, and a warning that repeats
  thousands of times is silence with extra steps.
- Marker-span deletion scripts overshoot: deleting `LuminosityObserver`
  (2026-08-18) by from-marker-to-marker cuts also swallowed the neighbouring
  `observer_option_schema` stub, two other observers' schemas, and the
  snapshot prepare/discard machinery — and the module still LOADED, because
  Julia only misses a method at call time. After any type-level deletion, run
  a survival probe of the neighbours' surface (their schemas, constructors,
  reports), and recover swallowed text from `git diff`, which still holds it
  verbatim.
- A mutable object built per particle inside a hot loop and handed to a
  non-inlined callee escapes to the heap, one pool allocation per copy: the
  sliced strong beam did this per slice per particle -- 7 x 192 B = 1344 B per
  particle per turn, all but the per-call constants of the weak-strong line's
  1.282 GiB/turn (1344 B x 1,024,000 is the whole figure) and the
  whole reason its thread scaling capped with half of wall in GC (multi-process
  step 1, 2026-09-04). The fix-1 shape again: an isbits carrier, the
  arithmetic untouched, the digest unmoved. Two habits sharpened: divide a
  per-turn allocation by the particle count before reading it (the Phase 0
  record's "1.25 KB" was the decimal reading of the same 1344 B), and check
  the sibling copy of the loop -- the elementwise luminosity path every
  observer and artifact run takes had the same site, and the benchmark
  exercised only the fused copy.
- A refusal's blast radius includes the validation scripts that construct
  what it refuses: the accelerating cavity's single-pass refusal (2026-08-14)
  broke `validation/tracking_backend_consistency.jl` at its two-turn default
  the same day the cavity joined that script's line, and nothing ran the
  script for three weeks -- found 2026-09-04 when multi-process step 1 ran it
  as the matrix's targeted check. Second time for this script (the U14-4
  reference-pair invariant did the same for three days). A targeted check is
  only a check while something runs it; a change to acceptance or rejection
  semantics re-walks the validations, not only the suite.
- A sweep that covers the file you are editing and not its sibling: U3-2
  capped 4 of 12 kick launches (3a395ae); U1-6 updated 8 call sites in
  `pic_cuda.jl` and missed 4 in `gaussian_pic_cuda.jl` (81430eb). Both were
  caught by the full gate, not the edit. Grep the whole `src/` tree for the
  old name or arity (Measured Lesson 12 in `comprehensive_audit.md`).

## Measure the machine you are on, and only that

- A rank-scaling table came out non-monotonic with a peak at sixteen ranks,
  which the owner spotted as suspicious because the beam had fifteen slices.
  It was two artifacts and one real effect. The first table bound each rank to
  a core, which confines all of that rank's threads there, so every cell with
  more than one thread per rank was oversubscribed and the numbers described
  the binding flag. The second ran two repeats on a box that was not idle --
  and one of the runs was contaminated by a test suite this session started
  itself while the sweep was going. At five repeats the run-to-run spread was
  176% at sixteen ranks and 1760% at sixty-four, which is the real effect:
  1874 synchronisation points per collide amplify any one rank's jitter
  (2026-09-04).
- So: vary one axis at a time, check the load average at each launch and
  record it, use enough repeats to see the spread rather than a point, and do
  not run anything else on the box -- including this project's own suite --
  while measuring. A spread column would have caught all three sooner than a
  median column did.
- An A/B run names the tree each arm loaded. The first measurement of the
  spectral luminosity fold change reported "bit-identical at every size", and
  it was pre against pre: a `cd` into the pre-change worktree earlier in the
  same shell command made the post arm's `--project=.` resolve to the worktree
  as well (2026-09-04). What caught it was not the numbers but a synthetic
  check that the two associations must differ on random data of the same
  shape. Print `pathof(Octopus)` from both arms, run each arm from its own
  directory in its own command, and distrust a null result that a synthetic
  model says cannot be null.

## A predicted metric is a hand-copy of the future

- A ledger row said the device-side effectiveness count "must rise, not stay
  put" when the PIC solvers' `batch_mode` widened to both backends. It stayed
  at 10 while the CUDA-only count fell from 9 to 7: the two options changed
  bucket rather than being added, and the filter that was fixed the evening
  before had already kept them checked (2026-09-04). The direction was a
  guess dressed as a requirement; the suite now asserts the identity the
  metrics actually satisfy -- device checks equal the CUDA-only options plus
  the both-backend execution options derived from the schemas -- which
  cannot be satisfied by a filter that silently drops either bucket.

## When a quantity acquires a global twin, rename both

- A slice's member count became two numbers under sharding -- how many this
  rank holds, and how many the slice has -- and one name was left doing both
  jobs. The loops kept the global one and ran off the end of a local list;
  with `@inbounds` that is a segmentation fault (2026-09-04, step 4a). It
  survived a green full gate, because at one rank the two counts are equal and
  the gate is a single process, and it survived the divided probe too, because
  that probe's slices were below the size at which the reduction switches to
  its chunked branch. It appeared only when a divided run met a slice big
  enough to chunk.
- Two habits follow. Name both quantities so a use has to choose, rather than
  leaving the old name to mean whichever the reader assumes. And when a change
  only manifests above a size threshold, the probe has to cross that threshold
  -- a divided run at a size the code takes a different path for is a
  different test.
- Third instance (2026-09-05, step 4c): PIC's per-macroparticle kick scale
  divided by `length(beam.rep)`, which had always been the beam and became
  the shard. Every kick scaled by the rank count -- 1.9x at two ranks, 3.5x
  at four -- and the luminosity series drifted with it, while every mesh,
  every deposit and every slice weight was already the beam's. Before
  dividing anything, grep the solver for every `length(` of a beam or a
  slice and decide each one: a denominator is the beam's, a loop bound is
  the shard's.
- The instrument can have the same defect: the first divided-collide arms of
  the launcher check called `collide!` OUTSIDE the policy scope, where the
  collide sees a communicator of one and collides the shard alone as if it
  were the beam, and their luminosity fell as 1/P^2. The 3c lesson -- a
  collective outside its scope is a silent no-op -- applies to test fixtures
  as much as to `execute!`.
- A NaN is not a signal across ranks (2026-09-05, from the 4c review, then
  reproduced): `MPI_MIN`/`MPI_MAX` with a NaN input hand different ranks
  different answers -- the rank holding the NaN got it back, its peer got the
  finite value -- so a rank that decides whether to throw from an exchanged
  bound leaves its peers blocked at the next collective. Take the verdict on
  local data, agree it as an integer count, throw on every rank, and only
  then consume the exchanged bounds.
- Two ranks printing at the same moment merge mid-line in the launcher's
  stdout (2026-09-05: `MPI-PICVAR MPI-PICVARLUM node 1 ...`), and a
  `println` of several arguments is several writes. A line a parent will
  parse is built whole and written once; lines that every rank prints go out
  one rank at a time with a barrier between, inside the policy scope where
  the barrier is a collective.
- A buffer that a divided run rebuilds per call is the first thing to look
  at when a run is slow before it is warm (2026-09-05, step 4e). The
  slice-aligned PIC collide allocated 0.149 GiB per rank per collide and its
  first two collides ran 2-4x the later ones; the heap was the whole of it.
  An allocation profile named three sites in one run -- the one-rank
  passthrough copying every send, the virtual positions rebuilt per pair, the
  migration rebuilding its scratch -- and pooling all three took the collide
  to 0.004-0.011 GiB and removed the warm-up entirely. It also removed a
  2x performance gap that had been attributed to the SCHEDULE: with the
  garbage gone the two loops came within 10% of each other where one had
  looked twice as slow. Measure allocation before drawing a conclusion about
  a schedule.
- An origin is a moving particle (2026-09-05, step 4d). The `:sigma` mesh
  estimator is shifted about a slice's first member, and the per-pair path
  reads that member at each pair -- already kicked by the pairs before it.
  The slice-aligned collide's first cut exchanged the origins once at the
  collide's start and was off by 4e-4 at one rank while thirteen other arms
  were bit for bit; the one-rank pin found it in one run, and the origins
  now travel before every batch. Any value a divided path hoists out of a
  loop must be checked against WHEN the undivided path reads it.
- A cache of buffers typed `Vector` (abstract) made the seam's all-sum 40x
  slower than the MPI calls inside it (2026-09-05, step 4c performance
  phase): the rank-ordered fold dispatched per element, 42 ms per 512 KB
  plane against 0.09 ms of MPI, and the divided PIC collide at two ranks
  took 9.4 s against 2.5 s serial -- while a standalone probe of the same
  algorithm with concretely typed locals had measured 0.25 ms. Two lessons:
  a Dict-held buffer is returned through a type assertion (or a function
  barrier), and a probe that reproduces the algorithm is not a measurement
  of the code -- the extension's per-kind collective clocks
  (`_mp_collective_times`, printed by the benchmark) are what found it, in
  one run. And a profile hook that calls the collide OUTSIDE the policy
  scope profiles an undivided collide of one shard: the 3c lesson met by the
  instrument.

## A scope that holds one of something is a one-beam assumption

- The shard scope stored one `(offset, global_n)` and every fold read it
  whatever beam it was folding. Harmless through three steps that each held
  one beam; wrong the moment a strong-strong task held two of different
  sizes, when the second beam was handed the first beam's offset -- its
  radiating elements keyed on the wrong global indices and its collide looked
  for the slice's first member on the wrong rank (2026-09-05, step 4b). The
  obvious repair, keying by local count, is ambiguous in principle: beams of
  256 and 257 particles give rank 1 of 2 the same 128-particle shard at
  different offsets, and a rank that guessed would guess silently. Key it by
  the object every consumer already holds, and let the count-keyed form throw
  on the ambiguous case rather than guess.
- The general shape: when a run first holds TWO of what every earlier run
  held one of, every scoped singleton and every "the beam's" accessor is a
  decision that was never made. Enumerate them before the run, not after the
  numbers disagree.

## A global quantity does not make what is derived from it global

- The longitudinal statistics of a divided beam were summed across the ranks
  and agreed to the bit, and the slice boundaries derived from them were still
  wrong at two and four ranks -- because equal-area boundaries are cut from a
  HISTOGRAM of the beam, a different reduction that had to be found separately
  (2026-09-04, step 4a). The luminosity came out 2% and 11% out and whole
  slices were empty. What made it findable in minutes rather than hours was
  printing the statistics AND the boundaries: the first pair agreed, so the
  fault had to lie between them.
- The corollary when dividing anything: enumerate the reductions, not the
  quantities. Two numbers that look like one derived from the other may come
  from two independent passes over the data.

## A collective outside its scope is a silent no-op

- The post-run accounting in `execute!` ran after the execution-policy block
  closed, where every collective sees a communicator of one and quietly does
  nothing. Each rank therefore reported and wrote its own shard's answer as
  the beam's (2026-09-04, found in step 3c, present in committed step 3b).
  Nothing errored, nothing warned, and each wrong number looked plausible --
  42 loss rows became 42, 17 and 9 at one, two and four ranks. The shape to
  watch for: an operation whose correctness depends on ambient scope, called
  from a place that has left it.
- The test that should have caught it did not, because it called the reduction
  INSIDE a scope it established itself. A test that sets up the context the
  code under test is supposed to inherit is testing the function, not the
  route to it. The fix was to assert on the artifact the run WROTE rather than
  on a value computed beside it -- the same "assert what the run recorded"
  rule, applied to a reduction rather than to a configuration.

### The same scope rule makes a TEST vacuous, not only a collective

`_mp_nranks()` and `_mp_is_root()` read the policy in force, so outside an
execution scope they correctly report a single process. A launcher-child arm
written outside the scope therefore computes `expected = _mp_nranks() > 1` as
`false` on every rank, asserts `false == false`, and prints its receipt once
per rank because every rank thinks it is rank 0. That is exactly what the
first draft of step 4g's deny-by-default arm did at four ranks: it passed,
four times, and proved nothing. The fixture already carried the warning for
`_mp_rank` in a comment about LABELLING; the lesson is that the rule applies to
the assertion's premise too. A count of the receipt lines is the cheap tell --
one line per run means the scope was there, `P` lines mean it was not.

It bit twice in one session. Step 4h's in-process loop pin called `collide!`
outside the scope as well, so both arms took the UNDIVIDED route and the pin
compared that path with itself -- and this time it FAILED rather than passing
vacuously, only because the arms also asserted which loop each had run. That is
the shape to copy: whenever a test claims two paths agree, make it assert that
each arm really took its path. Here the receipt already carried it
(`exchange = :sliced`, `schedule = :batched`/`:dataflow`), so the check cost one
line and turned a silent tautology into a loud failure.

## A guard that reads the scheduler is a guard on how you launched the process

The `:funneled` tripwire asked `Threads.threadid() != 1` and its comment said it
caught "a collective reached from a worker task". Those are different questions,
and which way the difference falls depends on the command line. Measured on
Julia 1.12.4, 256 spawned tasks:

- `--threads=4`, `--threads=auto`, `JULIA_NUM_THREADS=4` — one INTERACTIVE
  thread, the driver on id 1, spawned tasks on ids 2 and up. Zero land on the
  driver's thread, so the guard happens to be right.
- `--threads=4,0` — no interactive thread, so the default pool contains id 1.
  104 of 256 spawned tasks run there, read `threadid() == 1`, and walk through
  the guard.

Both are ordinary invocations. The guard was correct under the one the gate
uses and wrong under the other, which is exactly why it survived: the check that
would have failed was never run in the configuration that fails it.

The repair is to ask a question the runtime cannot answer differently on
different days: a `ScopedValue` bound where the property actually begins is
inherited by spawned tasks and does not know what thread it is on. The shape to
watch for is any guard whose condition is a fact about the SCHEDULER --
a thread id, a task count, a pool size, `nprocs()` -- standing in for a fact
about the PROGRAM. Write the program fact down.

Two corollaries, both paid for here:

- **State the predicate precisely before implementing it.** "Inside a worker
  body" and "on a task that is not the driver's" sound like the same thing and
  are not: the divided PIC collide deliberately runs its collectives through a
  ONE-worker grid whose body executes inline on the main thread, where they are
  legal. The first draft used the lexical predicate and would have refused that
  path at every rank count.
- **A guard that cannot be shown failing has not been tested.** The in-process
  pin cannot demonstrate this one, because under the suite's own invocation the
  old guard also passes. Demonstrating it took a subprocess launched the other
  way, which first asserts the premise -- that workers really do land on the
  driver's thread there -- and only then asserts the refusal.

## A weak dependency's extension does not exist for an `include`d module

Both `test/examples` harnesses load Octopus with
`include(joinpath(@__DIR__, "..", "..", "src", "Octopus.jl"))`. That is
convenient -- no precompilation, the working tree runs as it stands -- and it
also means `Base.PkgId(Main.Octopus)` is `Base.PkgId(nothing, "Main")`. Package
extensions are keyed on a package's id, so they never attach. Measured
2026-09-06, one probe, both loads: `Base.get_extension(Main.Octopus,
:OctopusMPIExt)` is `nothing` under the include and `OctopusMPIExt` under
`using Octopus` followed by `using MPI` -- a `[weakdeps]` extension attaches
only once both the package and the weak dependency are loaded, so `using
Octopus` alone also gives `nothing` (this sentence said "under `using
Octopus`" until 2026-10-22; corrected after the comprehensive audit's U55-4
probe measured `nothing` under `using Octopus` alone and `OctopusMPIExt`
after `using MPI`, `history/comprehensive_audit_2026_10_18_unit_reports/U55_report.md`).

Nothing warns. The extension simply is not there, every method it would have
added is missing, and the core fallback answers instead. When that fallback is
a legitimate degenerate case -- here the collective seam's serial passthrough,
"this process is a communicator of one" -- the result is not an error but a
wrong answer at scale: a multi-process branch bolted onto those files as they
stood would have made `mpiexec -n 8` eight identical whole simulations racing
on one artifact path, exit 0, with timings a reader would believe.

And the sharpest part of it: THE RULE WAS ALREADY WRITTEN DOWN.
`docs/guides/development_workflow.md`, "Two load modes", says it exactly --
"Only package mode activates the `ext/` extensions ... for `MPI` that is the
collective seam's serial passthrough, a communicator of one", and even closes
with "A probe that passes in one mode has not verified the other". The guide was
right, and the two harnesses that needed it were in another file and did not
apply it. A rule stated in a guide does not enforce itself; what closed this was
an assertion at the site, in the code that would otherwise have been wrong.
Prose teaches the reader who already went looking.

The shape to watch for: a script that includes a package's SOURCE rather than
loading the package, in a repository that has `[weakdeps]`. Every behaviour
that lives in an extension is silently absent there, and a degenerate fallback
cannot tell you it is degenerate. Two guards, and the cheap one is not the
assertion:

- Assert the extension by name where the script asks for the behaviour:
  `Base.get_extension(M, :Ext) !== nothing`, with an error that names the
  consequence rather than the condition.
- Ask for an explicit COUNT rather than accepting whatever is there.
  `ranks = :auto` accepts a communicator of one as legitimate; `ranks = 2`
  makes the policy reject it. A default that accepts anything cannot fail, so
  a pin built on one proves nothing -- the same reason the launcher pin in
  `test/runtests.jl` passes `OCTOPUS_RANKS=2` rather than letting it default.

## A keyword one solver ignores is a second keyword

- `batch_mode` was spelled identically on three solvers and meant three
  things: the soft-Gaussian read it on both backends, the PIC pair loops read
  it on CUDA and scheduled by their own mesh rule on CPU, and the spectral
  solver had no such field while its two backends disagreed by construction
  (2026-09-04). The owner's rule -- reuse keywords, invent none -- has a
  flip side: a shared spelling is only reuse when every consumer reads it,
  and the receipt is how that is checked. Since every route records the
  requested mode beside the schedule that ran, a tripwire derived from the
  solver tree can assert the shape once for all of them, and the next solver
  cannot join without it.
- Where a request cannot be honoured (a mesh that cannot batch, a map with no
  order, a device with one schedule), the honest landing is three things at
  once: the receipt shows the request beside what ran, the schema declares
  the dependency or the backend, and the report says inactive. Silence and a
  throw were both wrong here: the default value is the one that cannot act.

## `muladd` is a 1-ulp coin that refactoring flips

### A float atomic is deterministic within a block and not across blocks

The other half of the same investigation, and a different mechanism with a
similar smell. A CIC deposit written as `CUDA.@atomic charge[i, j] += w` is a
FLOAT atomic add, and float addition does not associate, so the order concurrent
threads land in is part of the answer. Measured on 64 particles over a 16x16
grid, 200 repetitions per geometry in one quiet process: `blocks=2` gave FOUR
distinct charge arrays, while `blocks=1` at 64, 128, 256 and 512 threads gave
ONE each -- the same one. Two thousand repetitions at `blocks=1` gave a single
profile.

So the ordering is repeatable while one block owns the contended cell, and stops
being repeatable the moment two blocks do.

But block count was NOT the lever in the case that prompted this. That route
deposits 64 particles at 256 threads, so it runs in one block, and one block had
just measured as deterministic. The lever is ALLOCATION LAYOUT: at that exact
geometry, 400 deposits across ten CUDA memory-pool states produced EXACTLY TWO
distinct charge arrays, 242 and 158 occurrences. Same launch shape, same input,
different addresses, two bit-identical answers.

That is why a standalone probe of such a kernel comes back "20 of 20 bit-exact"
and is believed: a quiet process reuses the same addresses every run, so it
draws the same profile every time. A late-suite process, whose pool has grown
and fragmented, hands the two arms different layouts and straddles. The probe
was not wrong about its own process; it was answering a question about a pool
state the suite never has.

Two things follow, and the second is the expensive one:

- **A launch geometry is part of a bitwise claim.** Anywhere a thread count is
  chosen by ambient configuration rather than fixed -- here
  `_cuda_pic_threads` returns 256 unless a task scope installs a config -- a
  bit-identity pin on an atomically-accumulated quantity is really a pin on
  that configuration too, whether or not it says so.
- **"Bit-exact standalone" is not evidence about the suite** unless the probe
  reproduces the suite's launch shape. Twenty repetitions of the wrong geometry
  is twenty repetitions of the wrong question.

The repair is usually not to make the deposit deterministic -- per-block
partials and an ordered reduction change every result to buy a reproducibility
the physics does not need -- but to derive the tolerance from the measured
spread and say WHY it is there. A tolerance with a mechanism behind it is a
different object from one fitted to the last failure.

### The device flips that coin for you, and only where there is a multiply

The GPU does not need a `muladd` in the source to contract. `acc += (zi - μ) *
(zi - μ)` in a CUDA kernel compiles to a single `fma.rn.f64` on NVPTX -- one
rounding -- while the identical Julia source on the host rounds twice, because
Julia's codegen does not contract by default. Nothing in the source says `fma`,
no `@fastmath` is present, and the two backends still disagree by 1 ulp on
inputs that sit on a rounding boundary. Twelve ledgered observations, three of
them chasing a process-state phantom, cost less than the one measurement that
settled it: emulate the fold on the host BOTH ways and see which reproduces
which backend, to the bit.

The tell is available before any measurement, and it is worth learning to read:
**a reduction that moves has a multiply feeding its accumulator; one that never
moves does not.** In the same family of folds, `acc += zi` (the mean, the
centroid) had never once wobbled across backends, while `acc += (zi-μ)*(zi-μ)`
(sigma, rms) wobbled repeatedly. That asymmetry was recorded as a puzzle for a
month; it was the answer.

So when a cross-backend bit-identity pin fails on ONE statistic and not its
neighbours, look at which of them contains a contractible multiply-add before
looking anywhere else. And when writing a fold that a device twin must match,
choose the contraction explicitly on BOTH sides -- `fma` on the host too -- so
the two agree by construction rather than by luck about codegen.


- `muladd(x, y, z)` is defined as "fuse if the compiler thinks it profitable",
  so which of two last bits a call site returns is a CODEGEN decision, not a
  property of the source. Splitting `_slice_transverse_moments`'s finalize into
  its own function so a batched caller could share it -- same source text, same
  input bits, verified by dumping the raw shifted sums -- flipped
  `_shifted_second_moment` from fused to unfused and moved a coupled collide's
  coordinates by 1 ulp (2026-09-04). Uncoupled was unaffected: ten accumulators
  fit where fourteen did not, which is how a register-pressure decision reaches
  a physics result.
- The fix is to spell the choice out. `fma` where fusion is what the tree
  already does -- measured first, 400 of 400 sampled shifted moments came back
  fused -- so the arithmetic is pinned instead of left to the inliner. Both
  backends have the instruction.
- The general shape: a bit-identity posture and `muladd` are in tension. Every
  remaining `muladd` is a coin that any refactor touching its caller can flip,
  and the tree's recorded near-identity wobbles have this shape. When a
  bit-identity pin fails after a pure code MOVE, suspect this before suspecting
  the move was not pure.
- Diagnosis order that worked, and would have worked faster taken first:
  compare the pre-change tree at the SAME commit (a stale worktree from earlier
  in the session sent the first comparison chasing an unrelated campaign's
  changes), then bisect by dumping the intermediate the two paths share -- the
  raw sums matched, which localised the flip to the finalize in one step.

### An `@simd` sum rounds by the process's flags: a stored coordinate digest is not portable

API migration stage 3 (2026-12-02) pinned seven legacy `Beam` spellings by the
SHA-256 of their coordinates, taken in a plain `julia` process, and its first
`Pkg.test` run missed all seven. The draw standardizes each coordinate with
`sum(values) / N` and `sum(abs2, values) / N`, and Base's `sum` is an `@simd`
loop over `@inbounds` reads: without `--check-bounds=yes` LLVM vectorizes it and
reassociates the sum; with it (Pkg.test's setting, so the suite's and CI's) the
bounds checks keep the loop in order. Measured on the unchanged tree (a
`git archive` copy of `ae2c764`, one host, two processes): 7 of 7 beam digests
differed between the two settings, while 7 of 7 compiled radiation-element pins,
formed from stored numbers with no reduction, did not. A vectorized sum also
reassociates at the CPU's vector width, so a digest taken without bounds checks
is a property of the machine as well (inferred, not measured). Pin a coordinate
set against an in-process recomputation instead -- the beam against its own
standardized draw put through the reference formula (`_ei_expected_beam` in
`test/suite/emittance_interface.jl`) -- and leave the identity across trees to a
comparison that runs both trees in one setting (the stage-0 preservation
instrument). (2026-12-08, plan step 8: the same mechanism across processes: a profiling driver under the gate's `--check-bounds=yes` recomputed a harness child's `sum(values) / n` and demanded bit-for-bit equality; it had held by accident until the batch moved the values, then the gate went red twice; a reduction compared across processes is held to its rounding, here 8 eps.)

## An exact kernel breaks the pins that leaned on its rounding

The 2026-10-17 longitudinal rewrite of the curved drift, the bend and the
solenoid (crab-cavity noise audit, fix batch 3 unit K) made the bend exact on
its design orbit: a sector bend on its axis exits with `px === 0.0` where it
used to exit with the rounding of `s - b0 C1`. Two pins moved, neither because
the physics did.

- The b0 -> 0 slope pin resolved a 1e-15 change of a momentum of order 0.2
  against a widening rtol table (1e-3 at 1e-13, 0.05 at 1e-15) that was an
  absolute floor of two to four ulp in disguise. The design-orbit form costs
  two more roundings at that scale -- 2.8 ulp measured, 0.4 before -- and the
  table failed at 6.6% against 5%. The floor is now written as what it is:
  `atol` in ulps of the quantity that carries the rounding, derived from the
  count of roundings, with the relative law stated separately.
- The lattice-magnets pin held the bend's complex-step Jacobian bitwise equal
  with and without the perpendicular-face fringe. That fringe is second order,
  so its only trace is the step's own square (1e-60) in entries that are
  exactly zero otherwise; the old bend swamped the trace in a 1e-17 rounding
  residual at the design orbit and the exact bend keeps it (5.7e-64). The pin
  was bitwise because of garbage. It is now a bound far below roundoff, where
  a linear effect would be of order one.

Three things follow:

- **A bitwise pin between two routes is a pin on their shared rounding garbage**
  unless both routes are exact. Before making a kernel exact, grep the suite
  for `==` on its outputs and read what each equality rests on.
- **A tolerance table that widens as a parameter shrinks is an absolute floor
  in disguise.** Write the floor as a floor, in ulps of the carrier quantity,
  and derive the count; a widening rtol hides both the mechanism and the margin.
- **The owning file's testset belongs in every targeted list.** Unit K's
  targeted run covered 24 neighbour testsets and missed "Lattice magnets", the
  testset of the file it changed; the first fast lane found it six minutes in,
  at the price of a lane.

And a measurement rule from the same unit: when an output can cross zero,
state its error in ulps of `max(|input|, |excess|)`, not of the output. Ulps
of a `z` passing through zero said nothing about the kernel.

## One quantity, one convention: the analysis owns the meaning of an optics parameter

The strong beam's `momentum_dispersion` (a 2026-09-11 lead, closed 2026-10-18)
was the slope `eta / h` of the physical longitudinal graph, while
`TwissDispersionAnalysis` reports the canonical `eta` of (D8); the two agree
only when `zeta' S_4 eta = 0`, and on the suite's own fixture they differed by
4.5 %. Both readings had arguments: Xsuite and MAD-X report the slope, a
fitted beam exhibits the slope, and the conversion is one scalar either way.
The owner decided on the principle, not the convenience: within Octopus a
parameter that carries the name of an optics quantity means what the analysis
reports, and a consumer that needs another form converts inside, through the
analysis's own function, with the derivation cited. Two layers that read one
name two ways are a defect waiting for the first user who feeds one into the
other.

How to apply:

- Before adding or renaming a parameter named for an optics quantity
  (dispersion, Twiss functions, emittances, tunes), read what the analysis
  reports under that name and use that meaning. If the kernel wants another
  form, convert in the consumer -- `_dispersion_graph` in
  `src/analysis/canonical_separation.jl` is the pattern -- and say so in the
  docstring.
- State in the docstring how the external codes' quantities map onto the
  parameter, with the conversion (Xsuite's `dx` is `eta / h`; (D8) recovers
  `eta`), so a user copying numbers from another code is told what to do.
- Tie the consumer to the analysis with a test that runs the analysis on a
  fixture with a known canonical triple and feeds its output straight into
  the consumer (the strong-beam testset of 2026-10-18 is the pattern): then
  the two layers cannot drift apart unnoticed.

## The attractive uniformity is sometimes the wrong one

- Making a reduction uniform across rank counts looked strictly good: fold the
  moment observer on the fixed chunk grid the rest of the stack uses, and a
  divided beam's moments become the undivided beam's moments bit for bit. It
  was implemented, and the suite refused it: a chunk grid partitions SLOTS,
  and a masked beam has more slots than survivors, so "a lost particle is
  excluded from every reduction, exactly" stopped holding (2026-09-04, step
  3b). Two invariants wanted the same code and only one could have it; the one
  about physics won over the one about reproducibility, and the loser is
  priced and recorded rather than quietly dropped.
- The corollary for a campaign: when a step's own posture already prices
  something at a tolerance, check that price before paying more for the bit.

## Derive a run's shape from what it holds, not from what it was told

- A rank's slice of a divided beam is derived at the run's entry -- sum the
  ranks' counts, re-derive the rule, check the local count against it -- rather
  than stored in the representation (2026-09-04, step 3a). A stored field can
  disagree with the array beside it; a derivation cannot disagree with itself,
  and a beam split some other way then fails loudly instead of tracking with
  the wrong random streams.
- Two properties that look like they compose often do not. A beam's
  standardization is a mean and variance over the WHOLE array, so a rank that
  standardizes its own slice does not produce a slice of the standardized beam,
  and no ordering of collectives recovers Julia's pairwise sum. Drawing the
  whole beam on every rank and slicing costs one transient allocation and is
  bit-identical by construction; the clever version is wrong.
- A per-particle random stream keyed on an index makes sharding visible: the
  divided run is identical everywhere until an element DRAWS, and then it is
  different everywhere. Any test of a divided run should contain a drawing
  element for that reason, with an anti-vacuity arm showing the comparison
  fails without the offset.

## A type inner code dispatches on is a bad thing to wrap

- The multi-process policy was designed as a wrapper around
  `ResolvedCPUExecutionPolicy` and an unwrap at "the task drivers"; an
  adversarial read of the draft found the public keyword `track!` entry
  resolves and passes the resolved object positionally into a method typed on
  the concrete CPU type, so the published entry point would have thrown a
  `MethodError` (2026-09-04, step 2). Eight methods and the worker-count
  accessor dispatch on that type and four call sites pass it on. A SLOT on the
  existing type instead of a wrapper around it made "at one rank nothing
  changes" true by construction rather than by an argument that had to be
  right at every site.
- Resolution must stay pure. `configuration_report` resolves a policy only to
  describe it and the strong-strong task resolves once per beam, so a side
  effect at resolution (initialising MPI) fires when someone asks a question.
  Side effects belong at activation, which happens once, where the run
  actually begins.
- A package extension must ADD a method, never redefine one its parent
  already defined for the same signature -- that fails to precompile. Core
  declares the fallback on `::Any` (or on `::Nothing` for the communicator
  argument) and the extension the specific method; the dispatch, not a
  mutable hook, is what selects it.
- The docstring-detachment trap fired twice more in one session (2026-09-04,
  a third and fourth time overall): a new documented method inserted ABOVE an
  existing `function` line lands between that function and ITS docstring, and
  the module refuses to load with "cannot document the following expression".
  The rule that survives both: insert a documented method after its
  neighbour's `end`, or before its neighbour's DOCSTRING -- never between a
  docstring and the signature it belongs to.
- An accessor that reads the policy in force reports the single-process answer
  outside an execution scope, which is correct and is also how a multi-rank
  instrument came to label every line rank 0. An instrument that identifies
  ranks should read the communicator, not the policy, and should read it after
  the run has initialised MPI rather than at load time.

## Re-price accepted limitations after every campaign

- The curved-girder exit patch was measured wrong at dx·θ, documented, warned
  about, and ACCEPTED in 2026-08-05 — correctly, because closing it "needs a
  real accumulated-frame survey, which is a feature, not a patch". The
  floor-plan campaign then built exactly that feature for a different reason,
  and the limitation's price collapsed: the closure (2026-08-16) was one
  generalised frames function plus a walker over machinery that already
  existed, exact at 2.3e-16 where the acceptance had tolerated 4e-4. An
  accepted limitation is a decision priced against the machinery of its day;
  when a campaign lands new machinery, re-read the accepted list — one of its
  prices has usually just dropped.
- Second instance (2026-08-19): `GaussianPoissonSolver` was deliberately
  denied `luminosity_schedule` because scheduling could save no compute (the
  by-product, ~0%). The run artifact changed what the schedule MEANS — which
  turns get a row — and that half applies to every solver, so the refusal's
  price collapsed and the keyword completed the set with reporting-only
  semantics. A refusal is priced against what a knob DID at the time; when a
  campaign changes what the knob means, re-read the refusals too.

## A synchronising collective's clock is mostly the skew it absorbs

The divided spectral collide issued 91 all-sums, 72 of them from
`longitudinal_slices` taking two per slice. Folding them into one all-sum over
a length-`ns` vector cut the count to 35 and the wall by under a millisecond --
because the remaining 35 calls then cost 141 us each where 91 had cost 65. The
time was never the calls' own latency; it was the ranks arriving at different
moments, and the first collective after the imbalance charges for all of it.
Removing calls concentrates the same waiting into fewer of them.

So a per-kind clock answers "where does a rank wait", not "what costs time",
and a call COUNT is the thing to reason about for a bigger machine while the
clock is the thing to reason about for imbalance. Read them as two different
measurements. The corollary for optimisation: cutting collectives is worth
doing on its own terms -- latency a wider machine will pay for real -- but do
not expect the wall to move unless the skew moves too, and do not let a clock
that dropped convince you the term is gone.

## Vary the CHAIN, not the rank count, to find what a parallel wall tracks

A divided collide that stopped scaling past thirty-two ranks took three
attempts at the wrong term -- merge the migration's four exchanges into two
(no change), balance the solve deal from a 2.9x spread to 1.33x (no change),
strip the luminosity (13%). Each was a defensible reading of a per-kind clock
and each was structurally right; none of them was the wall.

What settled it took one experiment: hold the rank count and the particle
count and vary the SLICE count, because the number of sequential batches is
`2 * nslices - 1`. Halving the slices halves the work per rank, so a work-bound
collide predicts one number and a chain-bound one predicts another, and they
differ enough to tell apart -- 21 ms against 27, measured 27.1. The wall was
the batch count times a roughly constant per-batch cost that was ten times the
compute inside it.

The general move: when a parallel wall will not scale, find the parameter that
changes the LENGTH of the dependency chain without changing the total work, and
sweep that. Rank scans cannot separate the two -- more ranks shrink the work
per rank and leave the chain alone, so both hypotheses predict the same
flattening. And note the failure mode of the alternative: three plausible
attributions, each confirmed by a clock, all wrong, because a per-kind clock
tells you where a rank waits and not what the run is waiting ON.

## Keep a structural fix that measures flat, and say that it measured flat

Two changes in this campaign were correct and bought nothing: one migration
exchange instead of two per direction (4,096 messages to 2,048, 15.11 -> 14.80
ms, noise), and an owner deal that actually rotates (solve spread 2.9x -> 1.33x,
wall 41.2 against 39.5, noise). Both stayed in -- fewer messages and an even
deal are right on a machine where those terms bind, and neither costs
complexity worth removing.

What must not happen is the write-up quietly inheriting the motivation as a
result. The commit message and the design note say the change is in and the
clock did not move, and they say what that REFUTES: the migration is not
latency-bound, and the solve imbalance was not the binding one. A flat
measurement on a change you believed in is the most informative kind, and it
is the one most easily lost.

## A launcher's merged stdout is not a data channel, and a pin built on it lies

The multi-process suite reads its receipts by capturing the MPI child's stdout
and stderr into ONE buffer and parsing fields off lines that start with a
marker. On 2026-09-06 the luminosity bit-identity pin
(`runtests.jl`, `all(==(reference_lum), reported)`) failed on a tree that had
passed the same gate an hour earlier and passed it again straight after.

Twenty child runs settled it. Three came back corrupted and every luminosity
value that survived was the correct one:

    MPI-LUM 2 MPI-LUM 35.02448981514298e9          rank 2 truncated, a space dropped
    MPI-LUM 0 5.02448981514298e9MPI-LUM 1 5.02...  the newline between two ranks lost
    MPI-LUM MPI-LUM 3 5.02448981514298e9           a rank id lost

So `split(line)[3]` returns `"MPI-LUM"`, or `"5.02448981514298e9MPI-LUM"`, or
`"3"`, and the test reports a broken bit-identity claim. The bits were never
wrong. The launcher forwards several processes' output through one stream and
under load it interleaves AND drops bytes -- the third case is missing
characters, not merely reordered ones, which is why no cleverer parse of that
stream can be trusted either.

Two things this teaches beyond the one bug. A pin that fails ~10% of the time
on correct code is worse than no pin: it trains everyone to re-run, and the
day it means something nobody believes it. And the anti-vacuity guard chosen
here could not catch it -- `!isempty(reported)` still passed while the receipt
COUNT silently fell from four to three, so the guard proved only that the
channel had said something. Where N processes each owe one receipt, assert that
N arrived.

The fix is to stop using the merged stream as a data channel: each rank writes
its receipts to its own file and the suite reads the files, leaving stdout for
what it is good at, which is diagnosing a rank that died.

## Nothing that recompiles may run while a gate or a launcher does

Two failures in one session traced to the same thing: a probe that recompiled
Octopus while a long multi-process run was loading it. Sixty-four ranks all
loading the package while another process wrote the precompile cache sat at 0%
CPU for seven minutes and looked exactly like a protocol deadlock -- the same
configuration completed cleanly once the cache was warm and nothing else was
building. And a gate reported a `Core.Box` in `_pic_collide! @ pic_cpu.jl:106`,
a line where that function has never been defined in this tree; its methods sit
at 15, 112 and 116, so the offender came from a cache the run had no business
loading.

The tell for both is a claim that does not typecheck against the source: a line
number that holds nothing of that name, or a hang with no CPU and no message
outstanding that a rerun cannot reproduce. Before believing either, check
whether anything else was writing `~/.julia/compiled` at the time. The rule is
simply that a gate, a launcher child and a rank scan get the depot to
themselves -- `ps` for `Pkg.test`, `runtests.jl` and `mpiexec` before starting
one, and no `julia --project=.` probe of your own until it is done. (A third
consequence, measured 2026-11-28: a recompile that rewrites a package image a
running process has mapped breaks that process's unwinder, below.)

## Benchmark the entry the RUN uses, not the one that is convenient

`collide!(solver, b1, b2, backend)` and a `StrongStrongTask` do not run the
same thing. The task holds the collide's scratch, migration and pool refs in
its runtime cache across turns; the bare entry defaults them to fresh `Ref`s,
so every call rebuilds every buffer the collide owns. Step 4g's rank scan used
the bare entry and measured buffer construction as physics -- harmless at low
rank counts, where the collide's own work dominates, and decisive at high ones,
where each rank's share is small: 209 ms at sixty-four ranks against 40.8 ms
for the identical collide with the refs a task holds. A whole conclusion ("the
curve turns up past thirty-two ranks") rested on it, was written into two
documents and pushed, and had to be withdrawn.

Two habits fall out. Benchmark through the entry the run actually uses, or pass
the persistent refs explicitly and say in the harness that you did. And when a
scaling curve turns UP, suspect the harness before the design: the per-call
overheads that are invisible at one rank are exactly the ones that dominate at
sixty-four.

## Interleave the arms of an A/B, do not run all of A then all of B

The same campaign measured its two loops by running the whole rank ladder for
one and then the whole ladder for the other, on a box carrying other work. The
arms then differ by the box's mood as much as by the code, and best-of-five
does not save you: the 16-rank comparison came out "batched wins by 26%" that
way and "dataflow wins by 25%" when the two were interleaved in ONE process,
alternating rep by rep. Interleaving costs nothing and removes the confound;
the spread between an arm's own reps (54.8 best against 123.2 median, in the
contended run) is the tell that the numbers are not yet about the code.

Placement is a second confound of the same kind, and interleaving does not
remove it. The derived-scale campaign's per-turn A/B (2026-11-28,
`history/strong_beam_derived_scales_2026_11_28.md`, addendum 6) ran the
weak-strong production point at 16 threads ABAB on the idle two-socket box and
read a 20% win for the arm that had changed nothing per turn: 0.19-0.20
against 0.15-0.16 s/turn, twice. The CPU-seconds per turn were equal within a
few percent and the utilisation column was not (75% against 94%): the OS had
placed the arms' threads differently across the sockets, a per-process coin
that fell the same way in both pairs. Bound to one NUMA node (`numactl
--cpunodebind=0 --membind=0`, both arms) the arms sat within 2% of each
other, inside one arm's own spread. So: pin both arms of a threaded A/B to
the same cores and memory, and read equal CPU time at unequal wall time as
placement before reading it as code.

## A structural claim read off one route is not a claim about the solver

A solver with a flag that selects a different ALGORITHM has more than one
structure, and a claim about "the solver" is only as good as the route it was
read from. The multi-process campaign's step 4f recorded that spectral would
divide on the home layout because "its collide is order-free -- it records
`batch_mode = :order_free`, has no pair schedule, and solves each source
slice once rather than once per pair". Every clause was true. Every clause
was read from `longitudinal_kick = false`, the compatibility route. The
DEFAULT route is the 6D map, which is order-dependent in exactly the way the
PIC collide is -- a slice is kicked by the pairs before it, then serves as a
source at its kicked positions -- and needed the slice-aligned transport the
note had just ruled out.

The tell was in the reading itself: `_spectral_option_active` says
`batch_mode` is INACTIVE under `longitudinal_kick = false`, which is the code
saying "this route has no schedule because the other one does". Cheap check,
and it is the one to run before a design decision rests on a structural
claim: find the dispatch that selects the route, and re-read the claim on
each branch, starting with the default.

## Process habits that earned their place

- The full-suite gate runs before every PUSH, on the final tree of the batch
  being pushed (owner decision 2026-09-04, superseding "before every commit").
  Measured, on the change that prompted it: the gate is 24.5 minutes of which
  0.8 is setup, so the cost is what it covers and not overhead -- the three
  heaviest testsets (every example script, solver-option effectiveness,
  physics contracts) are 39% of it and are already the ones the fast lane
  skips. A batch of four commits therefore cost four gates and 100 minutes to
  buy per-commit bisectability that a single-owner history rarely spends. The
  trade accepted: an intermediate commit is not individually gated, so a
  bisect can land on one that was never run alone; nothing reaches `origin`
  ungated. The fast lane remains a checkpoint, never a finish line. One
  derived exception since 2026-09-03: a diff that `git diff --name-only` shows
  to be markdown-only (no `.jl`, no `.toml`, no `.yml`, not the registry
  snapshot) finishes with the fast lane on the final tree, because the fast
  lane already runs every docs check the suite has.
- A neighbour audit follows every campaign; each one so far has found and
  fixed a real gap the campaign itself missed.
- A recorded claim can be wrong: the curved-frame solenoid was closed on a
  wrong argument, reopened, and implemented — the withdrawn closure is kept
  readable so the mistake stays visible. Corrections live BESIDE originals,
  never replacing them.
- Decisions outrank stale plans: a phase list written before a decision does
  not override it — check the decision items before implementing a
  predecessor's sub-item.
- One interview per session (owner rule, 2026-12-05): a session asks every
  approval its plan will need -- the handoff's questions, the push after the
  gate, any foreseeable irreversible step -- in one interview at its start,
  then runs to its end without stopping to ask. A question that arises later
  and needs the owner is recorded in `todo.md` or the next handoff and asked
  at the next session's start, while the work it does not block goes on.
  Prompted by the parallel gate's stage-1 session, which stopped twice
  mid-way (the `AGENTS.md` text, the push word). Procedure:
  [`guides/session_handoff.md`](guides/session_handoff.md).

## A singular optics parameterization need not mean unstable motion

The Twiss/dispersion theory review (2026-09-08) supplies a concrete example:
at ideal GLSF compression the continuously labeled longitudinal mode has no
physical z projection, so its longitudinal 2x2 projection is singular while
the full symplectic basis and distinct stable tunes remain regular. Changing
from an iterative graph solve to a closed-form graph solve cannot repair a
missing coordinate chart. Retain the invariant basis and covariance, report
unavailable coefficients, and make any mode reassignment explicit. The
derivation and reproducible fixture are in
[the theory-review record](history/audit_twiss_dispersion_theory_2026_09_08.md).

## Translate references into one notation

The notation review of the first optics note (2026-09-09) found that correct
algebra was not enough to make a comparison usable: carrying source-paper
letters into each section made one quantity acquire several names and one
name acquire several dimensions. Translate references into the note's own
symbols, keep a source dictionary, and name intermediate quantities only
when they have a clear role and repeated use. Renaming also needs a neighbour
check: equation tags, function arguments, and LaTeX command boundaries can
change accidentally. The [notation-review record](history/audit_twiss_dispersion_notation_2026_09_09.md)
keeps reproducible algebra and syntax checks, including failing injections.

## A source's decoupling basis is not necessarily canonical

The optics literature review (2026-09-09) encountered three distinct
constructions: Glukhov's mode-adapted columns carry signed area factors,
Dieci–Friedman's continuation basis is orthogonal, and our normalizer is
symplectic. All isolate invariant subspaces, but their normalization metrics
are different. Verify the preserved form before substituting one basis for
another. A computational chart change also cannot restore dispersion over
a singular physical longitudinal projection. The
[literature-review record](history/audit_twiss_dispersion_literature_2026_09_09.md)
keeps the matrix identities, source translations, and numerical controls.

## A substring match over type names is not a set

The Twiss-analysis design review (2026-09-11) needed "every element kind
whose tracking methods contain `Symplectic6DMap`". A grep counted 27 kinds;
the exact-identity test the symplecticity contract already uses counts 22,
because `Symplectic6DMap` is a substring of `NonSymplectic6DMap`. The 27 would
have declared a symplectic optics analysis on the aperture and both Lorentz
boosts, which the analysis's own symplectic check would then reject. Derive
membership by `===` on the type, never by substring, and tripwire the derived
set against the declared set in both directions. The
[design note](design/twiss_dispersion_analysis.md) records the episode and
the rule it adopted.

## A cache keyed by a quantity that changes every turn is a leak with a long fuse

The multi-process migration kept its send and receive matrices in a dictionary
keyed by shape, "because between the turns of a run their shapes repeat"
(`history/multi_process_exchange_leak_2026_11_23.md`). The plane and record
buffers beside it do repeat; the migration's column count is the number of
particles changing slice that turn, which never does, so every turn added a
matrix that nothing released. Every test the project runs is a few turns long,
and every one was green. The owner's 64-rank, 512 GB Perlmutter job was killed
between turns 4000 and 4999, after 2.5 hours, 1296 times over had the queue
not been cancelled.

Three habits follow. A process-lifetime cache is bounded BY CONSTRUCTION — a
fixed key set, a high-water mark that grows in place, or an eviction rule —
and its key never includes a per-turn quantity; the review question for every
`get!` on a global `Dict` is "what varies in this key, and how often". A code
path meant to run for 10^5 turns is measured for 10^2 to 10^3 of them with the
resident memory of every rank sampled over time before a production campaign;
a flat line is the receipt, a slope is a defect whatever the suite says. And
a memory diagnosis is a short decision tree, not a reading exercise: the slope
per turn per rank; a heap-hint A/B (the same peak means retention, not
garbage); a one-rank control (flat means the multi-process path); the live
heap after full collections (rising means Julia objects, not a C library);
then every process-lifetime cache reported at exit, which names the object.
The reading done first attributed the growth to the GC and to the Green cache,
both wrong; the five measurements took an evening.

## Code that runs only on the failure path is the least-tested code

The one-turn-matrix helper's relabelling guard (2026-09-11) read `err.val` on
an `InexactError`, whose fields on Julia 1.12.4 are `(:func, :args)`. Every
green run had taken the success path; the first genuine `InexactError` from a
user map made the guard itself throw a `FieldError`, replacing the map's own
error with one from inside the helper, under both differentiation methods. A
review found it, not a test: the fixtures covered the error classes the guard
was designed around and none of the class it also claimed to handle. A
`catch` branch is exercised only when something is already wrong, so it needs
one fixture per error class it names, plus a pin on the fields it reads
(`hasfield(InexactError, :args) && !hasfield(InexactError, :val)`), so that a
Julia release moving a field is loud instead of a second silent relabelling.

Rendering an error is failure-path code too, Julia's own included. On Julia
1.12.4, Base's `nonsetable_type_hint_handler` evaluates `if ex.f ==
setindex!`, which for a `missing` callee is `if missing`; `show_error_hints`
catches the `TypeError` and logs it with `current_exceptions()`, and inside
the `catch` of the `MethodError` being rendered that stack holds the
`MethodError` itself, so the log renders it again, without end. Two red runs
of API migration stage 2 hung for minutes in a message helper before the
mechanism was found (the open `docs/todo.md` row holds the bare repro). A
suite message helper renders inside its `catch` by construction, so an error
whose rendering is not known to return is asserted by type
(`@test_throws`), or bound in the `catch` and rendered after it.

## The kappa in `c eps kappa` is the condition number of the quantity COMPARED

- A simple eigenvalue of a symplectic map with an (E3)-normalized eigenvector
  `u` has condition number `||u|| ||S u|| / |u' S u| = ||u||^2 / 2`, so a
  backward error `rho` moves the computed eigenvalue, its modulus and anything
  read off the restricted map by `rho ||u||^2 / 2`, not by `rho`. The same
  missing factor bit five times in one day of the Twiss stage 3 campaign
  (2026-09-12), in five places written by four agents: the design's chord
  sketch at unit kappa (2.5e-6 against the measured 2.96e-5: the FODO's Gram
  has minimum eigenvalue 0.084, kappa 11.9); a stability multiplier fitted to
  256 so that stable manufactured maps stayed stable (their departures were
  `rho kappa`, up to 21 rho); a recovered eigenvalue read from the N21
  restricted map (1766 eps ||M|| on one map against a 64 eps ||M|| pin); the
  complex Schur moduli of the same map (1268 eps); and a stable crab-cavity
  map near its Krein collision flagged unstable (departures `eps ||M|| kappa /
  2` with kappa up to 1.4e5). Every fix was the same and none was a larger
  `c`: put the conditioning of the compared quantity into the scale (`kappa_c`
  in the stability scale, the snap to the backward-stable Schur eigenvalue,
  `||u||^2` in the modulus pin). A multiplier that has to grow past about a
  hundred before a valid fixture is accepted is a kappa missing from the
  formula, and the measurement rule (accepted below one tenth, rejected above
  ten) is what exposes it: the 256 lay outside the window the corrected
  formula produced ([5.2, 189]).

## A tolerance measured on one CPU is a hand-copy of that CPU's rounding

The stage 3-4 Twiss batch (2026-09-12) passed the full gate on the local
Sapphire Rapids host (AVX-512) and failed CI on an `ubuntu-latest` runner
(an AVX2 EPYC class machine) in one assertion of 11406: a test-side pin on
a worst ratio `residual / (eps kappa)` measured at 23.9 here, pinned at 64,
and pushed past 64 by the runner's LAPACK kernels and JIT vectorization.
Emulating the runner locally with `OPENBLAS_CORETYPE=Haswell julia -C
haswell` doubled that ratio (55.7), doubled a second one (88 to 178 against
256) and broke a third assertion outright (96 eps against 64 eps). Julia
1.12.6 and 1.12.7 with the native target were green: the version was not
the variable, the CPU was.

All three had a `kappa` that was not the condition number of the quantity
compared -- `||P||^2` for a projector's idempotency (the chord factor was
missing), a pin of 64 on the difference of two condition-number estimates that are
one quantity by two arithmetic chains (their relative roundoff is a
hardware-set chain constant, 24 ulps here and 56 there), `eps kappa` for the sum
of N5 projectors (the frame norm was missing) -- and a wrong kappa passes
on the machine that measured it because the constant absorbs that machine's
rounding. Two tells: a measured ratio far above 1 beside a claimed
`eps kappa` conditioning (88 is not roundoff), and a ratio that moves with
the CPU target (the corrected N5-sum normalization moved 88 to 10.7; the chain
constant is measured on both targets and the pin set above the larger).

Rules adopted: a `c eps kappa` row is measured in two CPU arms, native and
`-C haswell` with Haswell OpenBLAS kernels, before its constant is frozen;
the analysis extract and the pre-push gate run in both arms; a test-side
pin obeys the one-tenth / ten rule against the larger of the two arms. The
floating `'1.12'` pin resolved to 1.12.7 on 2026-09-13 UTC, so "1.12.6 is
the newest" in the CI segfault row is a fact that aged.

## A docstring template is a hand-copy the suite never runs

The `@element_spec` docstring carries a fill-in template of an element
declaration. When the Twiss analysis object landed (stage 4b, 2026-09-12)
the template kept `analyses = [PlaceholderAnalysis]` beside
`tracking_methods = [Symplectic6DMap]`, and the handoff ruled that it
"stays". Stage 5 (2026-09-13) then added the tripwire that derives the
required analysis set from the tracking methods: from that commit on, a
kind copied from the template would have failed the suite on the spot,
and nothing would have said so before the copy was made, because a
docstring is text the tests never execute. The readiness audit caught it
and the template now declares the analysis the rule requires.

Rule adopted: when a tripwire starts deriving a set from declarations,
grep the docstrings and guides for every TEMPLATE a reader is meant to
copy and make each one pass the new rule in the same commit; a template
that the suite's own rule rejects is a trap, not documentation. The
tripwire protects the tree, not the reader who copies stale text.

## A headroom tripwire is a tolerance too, and CI is a CPU nobody measured

The stage 6 contract (2026-09-13) froze 57 multipliers by the rule adopted
after run 434: measured in two CPU arms, `c` at least ten times the larger
arm. The suite then PINNED that rule, `ratio <= 0.1` per row, and CI run 436
on `ubuntu-latest` was red on three rows at 0.154, 0.125 and 0.115 while both
arms put every row under 0.095; the contract itself passed there (its
threshold is 1). The pin re-measured the rule on a third CPU class that the
two arms only emulate, with the margin the rule had already spent: the
one-tenth rule guarantees headroom on the arms, not on the runner, and a pin
AT the rule's value has none left for the class-to-class swing (1.2 to 1.7
here; 2 to 2.3 between the arms after run 434). One row (`c_d8_round_trip`,
kappa 1, `c` 8) went from exactly half an ulp to exactly one ulp: a quantized
row does not swing by percent, it flips.

Rules adopted: a tripwire on a measured ratio sits at half the enforced
threshold, never at the measured arms' rule; a pinned table is PRINTED by the
testset that pins it, so the only channel an unmeasured class has (its CI
log) carries the measurement; a pin inside a loop names its row (`@testset
let slug = slug, ratio = ...`), because a bare `Evaluated: 0.1537 <= 0.1` on
an admin-walled runner is a number without a row. The review had recorded
the risk as R2 with "decide before CI shows it": a recorded risk with a
known fix is cheaper to close before the push than after. The fix that
adopted these rules applied them to the two pins it moved and not to a third
copy of the same pin in `Physics contracts`, which CI run 437 found the same
afternoon at the same 0.1537; the next lesson is that copy.

## A moved pin has copies the fix did not move, and running a copy is not reading it

The run-436 fix (21bce7d) moved the stage 6 testset's two `<= 0.1` pins on
the identity contract's ratios to `st6_pin = 0.5`, each naming its row. The
same metric had a third pin, `@test idc.metrics[:worst_ratio] <= 0.1` in
`Physics contracts` (then line 22368, in a testset the fast lane skips), and
CI run 437 on ce43179 was red there at 17:34:59 EDT at `0.1537336459459216
<= 0.1`: run 436's worst row again, and again a bare number without its row.

The fix's own verification RAN that copy: `extract_main_ci.py` put the `idc`
lines of `Physics contracts` into the scratch `t3_identity.jl` (line 4 the
literal `<= 0.1`), and both arms passed it 3/3, as they had to: both put the
worst row at 0.0948, under any pin at or above 0.1. Running a neighbour on
the host whose rounding the constant absorbs cannot show the constant wrong;
reading it can. The invariant asks for both, re-run the property AND find
every test probing the old behavior; the first was done and felt like the
second, while a grep for `worst_ratio` returns the line at once.

The pin is now one source, `const _ST6_PIN = 0.5` above the stage 6 testset,
read by both testsets inside `@testset let` contexts naming the row, under a
tripwire: `_st6_pin_lines(src)` cuts the two blocks out by title and returns
their `@test ... ratio <= ` lines; the stage 6 testset asserts, last and on
the suite read by its package path (so an extract still audits the suite), in
a `@testset let` that prints the lines found, that exactly three exist and
each names `_ST6_PIN` (158 assertions, was 157). Both arms 170/170, worst row
`k_longitudinal_block_symplecticity` 0.09476, named in red by a pin at 0.01;
the literal restored (3 lines, one unnamed), the pin line deleted (2) and the
title renamed (2, no throw) all fail the tripwire, a regex: the grep is owed.

Rules adopted: a fix that moves a tolerance or a pin greps the tree for the
NUMBER and the METRIC it pins, reads every hit and names the hits read in its
commit message beside the blocks run; a value pinned in more than one testset
is one named constant under a tripwire that reads the file by its package
path, not the running file, counts the pin lines and sits where a structural
error in it cannot abort the assertions it guards; a neighbour that executed
green on the measuring host was run, not audited, and "green" names what ran.

## A residual normalized by the quantity's own norms cannot be judged by a floor that grows with those norms

The dispersion route kernel `_route_from_graph` accepted a graph `D` when its
normalized (I1) invariance residual sat under `256 eps max(1, ||M||) max(1,
||D||)^2`. The residual is `||M_rr D + M_rl - D (M_lr D + M_ll)|| / max(1,
||M_rr D||, ||M_rl||, ||D (M_lr D + M_ll)||)`: dividing by the largest term
of the very sum it measures bounds it by 3 for every graph, and on a graph
that has diverged (`||D||` of order 1e11 to 1e20) it goes to 1. The floor,
meanwhile, grows with `||D||^2` and passes 3 near `||D|| = 7e6`. Above that
norm the acceptance test was a tautology: a fixed-point iteration that
stopped at its cap with `converged = false` and a garbage graph was reported
`:none` with Determined `zeta`, `eta`, `h`, and the analysis's route
agreement diagnostic dutifully paired the garbage with the three real routes
(`k_route_agreement` 1.29e32 on one contract map). The kernel had the
`converged` flag in hand and used it only to gate the branch test. The
docstring two lines up promised `:not_invariant` for an unconverged result;
the docstring on the function itself documented the tautology as intended
behaviour, so reading either alone confirmed whichever belief one came with.

Two things went wrong, and the second is the lesson. First, an iteration's
own verdict on itself (did it converge) was overruled by a downstream test
that could not see the difference between a converged and a diverged
iterate. Second, the floor and the residual scaled with the same quantity in
opposite directions: kappa in the floor's numerator, kappa's terms in the
residual's denominator. Such a pair has a crossover norm beyond which the
test accepts everything, and the crossover is a computable number (here
`sqrt(3 / (256 eps))` over `sqrt(max(1, ||M||))`), which nobody computed
when the floor was frozen because the freezing set (the 20 + 5 default maps
and the stage 4a probes) contained no iterate that had diverged that far;
the 200 + 20 family the validation script runs contained three. The stage 6
route census (400 fixed-point runs, every route's status and `converged`
printed) found them in one pass; the frozen multiplier table, which reports
ratios to the floor, could not, because a ratio of 1.000 to a floor of 4e9
looks like a comfortable pass.

Rules adopted: an iteration's convergence flag decides its status before any
residual floor is consulted; a residual that is normalized by the norms of
its own terms is bounded, and its floor must not grow with those norms (or
the floor's crossover norm is computed, written into the docstring and
covered by a fixture beyond it); a census that prints every status and
convergence flag over the LARGEST family the tree runs is part of freezing
any floor, since a ratio table cannot show a tautological pass.

## A metric that is pinned but printed nowhere is measured only where the pin runs

The stage 6 identity contract (2026-09-13) computed two normalizer metrics
beside its identity rows, the analysis's U_6 residuals over `rho_M1`, and
the suite pinned them (`< 64`, `< 32`); the validation twin that runs the
same contract on 200 + 20 dense maps instead of the suite's 20 + 5 printed
neither. The stage 6 record therefore judged the carried item on the suite's
numbers (2.47 / 1.80 native, 3.30 / 1.49 haswell, "all below 6.4, nothing to
carry") while its own 200-map table already held the larger set's answer in
another guise: the `r_u6_reconstruction` row at 0.206 on map 42 is the same
residual over `64 rho_M1`, i.e. 13.2 over `rho_M1`, twice the closing
criterion. Nobody misread a number; the number the verdict needed was never
printed where the larger set ran, and a verdict about the larger set was
drawn from the smaller one.

Rules adopted (2026-09-14, the `TW-NORMALIZER` lines): every metric a
testset pins, the validation twin prints beside its rows and writes to its
TSV, with the pin as its `c`; a verdict about a fixture set is read from
that set's own printout, never carried over from the suite's; and a script
that runs a larger set than the one its tolerances were frozen on names both
sets in its header.

## A "carries every option" fixture must leave no option at its default, and say so

The `_with_longitudinal_mode` testset (2026-09-14) rebuilt an analysis and
compared every field with the original; its fixture set four of the thirteen
carried options, so for the other nine a rebuild that reset the option to its
default would have compared equal, exactly the regression the testset was
written to catch, and the record said "every option away from its default"
of a fixture that was not. A review found it; the fixture now sets all
thirteen and the loop asserts each differs from the default before asserting
it is carried. The same review found four line anchors in the batch's
sections read on the wrong tree or two lines off, and one commit body that
claimed more than its test pinned.

Rules adopted (2026-09-14): a fixture that proves "every field is carried"
asserts every field away from its default inside the same loop; a record's
line numbers are read on the tree the record declares, by `git show
<sha>:<path>`, not from the editor; and the strength a commit message claims
for a pin is the strength the assertion has (`== declaring`, not `>= 1`).

## A floor's kappa belongs to the quantity the floor bounds, and a reported condition number is not an amplification factor until it is derived as one

The dispersion route kernel `_route_from_graph` accepted a formed graph `D`
when its normalized (I1) residual sat under `256 eps max(1, ||M||_F) max(1,
||D||_F)^2`. That kappa is the RAW residual's: the roundoff of forming `M_rr D
+ M_rl - D (M_lr D + M_ll)` is of order `eps ||M||_F max(1, ||D||_F)^2`. The
residual the floor judged is the raw one divided by `N(D) = max(1, ||M_rr
D||_F, ||M_rl||_F, ||D (M_lr D + M_ll)||_F)`, and its first-order roundoff is
`6 eps max(1, ||M||_F) max(1, ||D||_F^2 / N(D))`, whose bracket is bounded: on
the 805 accepted rows of each arm of the landed route dump it is 1 on 208 rows
and at most 5.93 on the rest, while `||D||_F^2` grows without bound, so a
graph scaled by 1e8 met a floor above 3 (every normalized residual is at most
3) and the test was vacuous exactly where it was needed (the M1 lesson above).
The (I1) rejection that had stood for two days, the weak cavity's polynomial
graph at 642 times `eps kappa`, was the other face of the same error: under
the RAW kappa a valid graph formed through an ill-conditioned solve reads as
642, because the kappa did not carry the route's amplification; under the
kappa of the quantity actually bounded it reads as 1.7e-3 in both arms.
Deriving the kappa for the normalized quantity, with the route's own
amplification factor as a third term, moved a rejected valid graph inside the
floor and a garbage graph outside it in the same stroke.

The second error hid inside the first. The routes reported a
`coefficient_condition` and the plan called it the route's amplification. It
was not: the polynomial route reported `cond(A_s)`, while its roundoff into
the graph is `||M||_F^2 / sigma_min(A_s)`, which on the witness of a synthetic
scan (31087 formed polynomial graphs) is 1.59e4 against `cond(A_s) = 1.318`,
the missing factor being `||M||_F^2 / ||A_s||_2` (a kappa built on `cond(A_s)`
leaves that exact graph at 134.8 times `eps kappa`, the derived one at 0.121);
the projector route reported the trace-separation condition, while the
roundoff of a FORMED projector graph is `max(1, cc)^2 max(1, ||P_s||_2 /
|h|)`: on 883 synthetic projector rows the reported `cc` leaves a multiplier-1
ratio of 5.6e3, the derived form 0.34. Only the eigenplane and the two
iterative routes reported the number that is their amplification. A condition
number is a property of a solve; an amplification factor is a property of the
route from the solve to the quantity bounded, and it has to be derived per
route from the first-order error of the graph formula, not read off the field
the route happened to report.

The two-arm corpus (201 fixtures, 1005 route rows per arm, `||M||_F` in
[2.470, 3.712], `||D||_F <= 0.9993` on every row whose `N(D) = 1`) could not
tell the derived kappa from the simpler hypothesis `max(1, ||M||_F) max(1,
cc)`: both accept and reject the same rows at c = 64 and at 256. Three
synthetic families (`M = blockdiag(R(a1), R(a2), R(a3)) exp(K(X))`, 120000
draws, 703 with `||D||_F > 30`; a generic family; a scaled-graph family)
separated them at once: on graphs of norm 30 to 3.3e4 the simpler hypothesis
puts exact graphs at 41.6, 80.9, 46.5 and 11.3 times `eps kappa` by decade of
`||D||_F` (the worst row `||M||_F` 2.450, `||D||_F` 235.7, cc 1.447,
normalized 6.366e-14), the derived kappa at 0.578, 0.385, 0.025 and 0.00034:
without the bracket the floor rejects exact graphs outside the corpus. A
corpus certifies a kappa on its own support; the exponent of `||M||_F` (1
against 2) is still undecided by any fixture the tree has, and the record says
so instead of choosing by taste.

The acceptance window is a measurement, not a freezing rule. Stage 4a prints
`[accepted extreme x10, rejected extreme / 10]` for `c_inv`, and on 2026-09-12
it was EMPTY (`[1519, 64.2]`): the largest accepted ratio, a valid graph at
151.9, sat within a factor 4.2 of the smallest rejected one, the weak cavity's
polynomial graph at 642. An empty window says the kappa is wrong, since a
valid graph cannot lose to roundoff by a factor 150; it does not say which way
to move the constant, and nobody moved it. H15 (`c = max(8, 2^ceil(log2(10
x)))` from the measured accepted extreme x) freezes an identity-contract row;
the kernel's acceptance constant 256 is frozen by the window rule and is the
owner's to move once the window under the derived kappa is measured in both
arms (measured accepted extreme 5.34 | 5.28, a converged fixed-point iterate,
so that H15 would say 64; the constant stays 256 in the commit that changes
the kappa, so that the two moves are never confounded).

A prediction is not a measurement, even the derivation's own. The derivation
predicted the weak cavity's polynomial amplification at 2.29e6 and the plan
wrote the acceptance ratio 0.0845 | 0.0804 into the pin's expected comment;
both numbers used `cond(A_s)` on the scaled matrix, the very field the
derivation had just shown to under-state the amplification. The landed
condition measured 1.107e8 in both arms (the missing `||M_s||_F^2 / ||A_s||_2`
is 48 here) and the ratio 1.75e-3 | 1.66e-3. The spec's "the landed form
exceeds the bounded one by at least s" was false at s = 1e2 (the quotient is
`N(sD)`, 33.5 on the fixture) and the test now asserts the exact bound `s
||M_rr D||_F`. Every number written into a pin, a contract row or a docstring
before its run is a bracketed placeholder naming its measurement, which the
fingerprint replaces; a predicted value never loses its brackets. Three more
predictions missed here: the c_d14 row's H15 (32 predicted, 16 measured), the
k_route_agreement row's (unchanged 32 predicted, 8 measured: its condition
maximum sees the extended amplification factors) and the census (a drop of
about 3 predicted; unchanged, because the census family has no weak cavity).

Rules adopted (2026-09-14, the kappa_route re-derivation): a floor's kappa is
derived from the first-order error of the QUANTITY the floor compares,
normalized or raw, and the derivation is recorded beside the constant; a
route's reported condition is called its amplification factor only after the
route's graph formula has been differentiated to show it, and a route whose
reported condition is not its amplification extends the field rather than
letting the floor guess; a kappa is tested on synthetic families outside the
corpus's support before it is frozen, and the record names the parameters the
corpus leaves undecided; an empty acceptance window sends the kappa back to
derivation and moves no constant, while the constant itself moves only from a
measured window, in a separate decision; a predicted number enters a pin, a
row or a docstring only inside a bracketed placeholder that names its
measurement, until the two-arm run replaces it.

## A redundant assertion inside a tripwire's scan is a copy the tripwire counts

The stage 8 contract commit (d5fc720) added six assertions on
`TwissExternalReferenceContract` to "Physics contracts", the sixth
`@test ext.metrics[:worst_ratio] <= 1.0`. The first two-arm gate of the batch
(a351d74, 2026-09-15) was red in both arms after four minutes at the stage 6
pin tripwire `_st6_pin_lines`, which cuts the stage 6 testset and "Physics
contracts" out by title and requires every `@test ... ratio <= ` line in them
to name `_ST6_PIN`: it found four lines, the fourth a literal. Seventeen
top-level rows had passed (the red one the eighteenth); `Pkg.test` stops at
the first red testset, so the rest of the suite never ran and the fixed tree
owes both arms in full.

The assertion was redundant. `passed` requires `failed == 0`, a row fails
when its difference exceeds its class bound, and the ratio is the difference
over the bound, so `worst_ratio <= 1` follows from the rows passing and is
not a second fact. It was written as a sanity line, the kind that costs
nothing, and it cost a gate. The commit's pre-gate check ran the two new
testset bodies as a script and `validate` on the tables; the tripwire lives
in the stage 6 testset, a block the new lines did not touch. The run-437
entry above (a copy that RAN is not a copy that was READ) applied in mirror:
the new line was read by a tripwire the check did not run.

The fixed tree's gate was red again, thirteen minutes into each arm, at the
Core.Box sweep: `_extref_read_wide` built each row's `Dict` from a generator
over `columns`, a local assigned twice (empty, then the column row), so the
generator's closure captured it in a `Core.Box`, the class this file's first
entries record three times over. The sweep reads lowered code and runs in
under two seconds after `using Octopus`; extracted from the suite, it would
have named the method in a minute. A workflow that writes `src/` and runs
its own testset bodies has run none of the suite's sweeps over the tree, and
every sweep it did not run is a gate attempt it may cost: the gate stops at
its first red testset and owes both arms again.

Rules adopted: a new `@test` on a ratio inside "Physics contracts" or the
stage 6 testset reads `_ST6_PIN` or is not written; an assertion that follows
from the ones before it is not written either (it adds a pin to move without
adding a fact to check); a commit that adds lines to a block a tripwire scans
runs the testset that holds the tripwire before the gate, and the checklist
of a workflow's integrator names the tripwires of the blocks it edits
(`_st6_pin_lines` for the two ratio blocks; the snapshot-equality and
docs-index tripwires of "Architecture integrity" for the registry and the
docs); the integrator of a workflow that writes source runs the suite's
source sweeps extracted (the Core.Box sweep, the detached-docstring sweep,
`_st6_pin_lines`) before it commits; a batch whose `src/` or `test/` changed
runs the fast lane on its final tree before the two-arm gate (seventeen
minutes, against ninety owed again after a red); a red gate's logs are kept
under a name that says red and names the tree, and the run on the fixed tree
is the gate of record.

## A subagent inherits its parent's working directory, not its prompt's

The stage 9 neighbour audit's first workflow run (2026-09-16) lost 15 of its
18 agents to the same refusal: the session's shell had been pinned outside
the worktree by one `cd` into the shared checkout's `result/` directory, and
every agent spawned after that inherited the pinned directory. Their prompts
began every command with `cd <worktree> && ...`, and the isolation hook
judged the process's working directory, not the command text, so the prefix
changed nothing; the three agents that recovered were the ones that found
the re-entry tool on their own. The run was stopped, the partial output moved
aside, one ground rule added ("if refused with 'resolved to the shared
checkout', call EnterWorktree once with the worktree path, then continue"),
and the relaunch had zero refusals.

Rules adopted: an orchestrator never changes the shell's directory out of the
worktree, not even for a read-only command on an absolute path (address
outside files by absolute path from inside the worktree); before launching a
workflow it runs one trivial command and checks that it was not refused; a
workflow's ground rules name the recovery tool for the one refusal its agents
can meet, because an agent that cannot run any command produces a report
that says "unchecked" or nothing at all, and a sweep that ran no command is
not coverage.

## A floor that can reach the residual's own bound is not a floor

The (I1) invariance acceptance of every dispersion route was `normalized
residual <= c_inv eps kappa_route`, with `kappa_route` carrying the route's
amplification, the reciprocal of the trace differences in its denominators.
The normalized residual is bounded by 3 (the triangle inequality; 2.19 is
the largest seen over 3000 random pairs), and nothing bounded the floor. A
map whose synchrotron trace lies 1e-7 from a betatron trace has
amplification 5e14 and a floor of 70.7: a garbage graph with residual 0.24
was certified. No fixture found it, because no benchmark fixture brings two
traces that close; the audit's floor-multiplier lens (S2) found it by asking,
for each floor, what the quantity it bounds can be at most.

The rule: every tolerance on a normalized residual is written beside the
residual's range, and when the floor can reach the top of that range the
acceptance refuses with the value reported instead of certifying
(`_INVARIANCE_RESIDUAL_CAP`, stage 9, 2026-09-16). The suite pins a fixture
that drives the floor past the cap. A floor in [1, 3) still admits the zero
graph (residual exactly 1); where the acceptance should stop below the cap
is a design question the record carries for the owner.

## The workflow's synthesis is code, and a lead's Repro is a command

Two things failed the same way in the stage 9 audit workflow. The
ledger-scribe agent, handed 220 leads with their three verdicts, died twice
with "Prompt is too long"; the ledger was regenerated in minutes by a script
over the workflow's returned result object. And the completeness critic
found eight leads whose Repro field was a pointer to a log column or a
paraphrase of the claim; their L1 skeptics could not run anything and had to
construct a reproduction before judging.

The rules: a workflow returns structured results and the orchestrator
writes the ledger, the coverage table and the totals in code, never through
an agent whose prompt would have to hold everything (the same lesson as the
watchdog-sized reading lists, one level up). And a sweep prompt demands that
Repro be a runnable command or an exact text quote, with the critic
rejecting a lead that has neither; a lead nobody can re-run is a claim, not a
finding.

## A red check is test code, and it must be red for the defect's reason

Three of the batch's red checks failed for their own reasons, not the
defect's: `[[true, 6]]` promotes to `Vector{Int}` and raises nothing, so the
"Bool stand-in" case passed on the unfixed tree for the wrong reason; a
`Vector` handed as `dispersion_routes` reaches the "must be a tuple" check
before the unknown-route check, so the expected message never appeared; and
the moderates mirror built its clusters on a different matrix than it passed
to `_dispersion_routes`, so its one "fail" was an `ArgumentError` of the
mirror, not of the code. Each was caught only because the check ran on both
trees and its failure text was read, not counted.

The rule: a regression test is run red on the unfixed tree and green on the
fixed one, and the red failure text is read to confirm it fails for the
defect (the message the defect produces), not for the test. A red count
alone certifies nothing.

## A conversion defined on a type is not reached through a container that has none

The turn-modulation design named one untested step: that the CUDA launch
applies the wrapper's device conversion through the fused tuple. Tested, it
did, for a wrapper placed directly in the tuple. One level down, inside
`MisalignedElement`, `RefTilted` or `CompositeLine`, the same wrapper reached
the launch unconverted and the kernel refused it with "passing non-bitstype
argument ... .rule is of type TurnTable", a field named three levels deep.
`Adapt` descends a tuple element-wise, but for a struct it does not know its
`adapt_structure` is the identity, so the recursion stops at the first
container without a method and never sees what is inside.

The rule: when adding a device conversion for a type, enumerate every
container that can hold the type, give each a descending method, and test
the nested placement, not only the flat one. A probe that passes on the flat
tuple has tested the recursion into tuples, which Adapt already owned, and
nothing about the containers the code actually builds.

The same descent fixed a defect nobody was looking for: on the base tree a
recording aperture inside a kept-whole `BeamLine` never launched on CUDA, its
device record reaching the kernel unconverted through the same identity
default (the base-tree run is described in
`history/turn_modulation_stage1_2026_10_12.md`, section 3; the regression
test is the neighbour probe in "Turn modulation: CPU/CUDA identity and the
device conversion"). A conversion added for one type is owed to every type
the container can hold.

## A shared stream id separates nothing when two consumers key the same cell

The counter RNG key is `(seed, turn, rng_id, particle slot, component)`. The
rule's first draft keyed particle slot 0 and component 1 or 2, exactly the
cell the BPM's occurrence-0 reading noise draws, so a cavity and the BPM
measuring it would have drawn identical normals under one `rng_id`: the
U14-2 shape again, two consumers on one stream. The repair is a band per
consumer class, written down in one place (the key-layout comment above
`_RULE_COMPONENT_BASE` in `src/elements/turn_modulated.jl`), and claimed ids
(`rng_id = 0` assigns a fresh stream, an explicit id is claimed). The tell:
any new consumer that reuses "slot 0" or "component 1" without reading the
layout.

## A documented layout assumption is not an enforced one

The pink rule's component band assumed `2N <= 64` slots per element, and
the assumption lived in a comment and a docstring ("assumed, not enforced:
a crab cavity has few harmonics"). The audit compiled a crab cavity with
N = 33 and a pink rule: it compiled silently, and on a shared `rng_id` a
pink generator's component coincided with a white rule's, 64 of 64 draws
identical (corr +0.2873), where N = 32 gave 0 of 64 (corr +0.0043). The
configuration is outside practice; the silence is the defect. Every bound
a key layout assumes gets a check at the constructor and a test on both
sides of it (N = 33 refused, N = 32 accepted).

## A docstring above `function (::Type{T})(...)` binds to `Core.Type`

The crab cavity's modulation paragraph sat above its parametric constructor
and was bound to `Core.Type`, so `?ThinCrabCavitySpec` showed no
`phase_noise` while `?ThinRFCavitySpec`, whose constructor is a plain method
on the name, showed it. The detached-docstring sweep could not see this,
because the docstring IS attached, to the wrong binding; the tripwire now
refuses any Octopus docstring bound outside the module. The rule: a
docstring for a type goes on the type, and a sweep that checks attachment
must also check where.

## A per-turn step compared as a row difference carries the state's rounding

The one-particle probe that verifies the `execute!` loop turn by turn
(2026-10-15, `docs/history/turn_modulation_record_2026_10_15.md`, section
2.2) first measured each turn's kick as the difference of two observed
rows and compared it with the kick predicted from the recorded offsets, in
ulps of the kick. That metric read 27-35 ulp on `px` and 128-4030 ulp on
`pz`, although the loop was exact: the difference of two rounded states
carries one rounding of the state, which is `ulp(state)/ulp(kick)` kicks
when the kick is small against the coordinate (the `pz` kick is 1e-3 of
`pz`). Re-anchoring, that is forming the predicted row from the previous
observed row plus the kick exactly as the kernel forms it, made every CPU
and MPI row bitwise and left the CUDA rows within a few ulp of the kick,
which is libdevice's `sin`. The same reading applies to any free-running
comparison: an ulp count of a gap at a coordinate's zero crossing means
nothing (1540 "ulp" there was 3.4e-21), so the pin is the gap relative to
the kick, not to the value. The rule: verify a loop step against the state
it started from, and state the tolerance in the kick's units.

## A per-index type that rests on constant propagation is a type stability nobody promised

The crab cavity's realisation built its per-slot draws with `ntuple(i ->
_turn_offset(rules.phase[i], ctx, i, T), Val(N))`. On a homogeneous
container (every slot a `WhiteNoise`) `rules.phase[i]` has one concrete type
for any `i`, and the suite's zero-allocation pin, measured on exactly that
fixture, stayed green from stage 1 through the recorder batch. On a MIXED
container (`nothing` beside a rule, or a `PinkNoise`, whose loop keeps the
closure from being inlineable) the index-typed `getindex` infers a `Union`,
and the one thing that could have resolved it -- constant propagation of the
literal index into the closure -- is a heuristic Julia skips when the
closure's inferred body is not inlineable. The draws tuple and the successor
container inferred as `Union`s, and every `realize`, `update` and
`update_line` on such an element allocated: 336 / 640 B per `realize` /
`update` on the main checkout, 688 / 720 B with the recording hook, 14400 B
per turn on a 40-element line (review F1 of the recorder batch, 2026-10-15;
the numbers in `design/turn_modulation.md`, section 7). The reviewer found
it by running the mixed shapes; the pin could not, because its fixture never
exercised per-index inference -- the "A check must be able to fail" family,
in the costume of a fixture where the defect has nothing to act on.

Rules adopted: when a tuple's per-index type matters, unroll with LITERAL
indices (a `@generated` body, the `fusedTrack` precedent; `_slot_draws` in
`src/elements/turn_modulated.jl`) rather than through an `ntuple` closure,
and say in the docstring that inference alone, not constprop, makes it
stable; `Base.map` over tuples is type-stable the same way but takes a
`Vector{Any}` path from 32 entries on (592 B at exactly 32, 0 at 31 --
"longer than 32" in the design note was off by one); an allocation pin on a
container type covers the MIXED shapes, since the homogeneous one is the
shape that cannot fail.

## A new consumer of a keyed RNG must carry every dimension the existing promise spans

The spectral producer (2026-10-16, `docs/history/spectral_turn_table_2026_10_16.md`,
review F1) keyed its synthesis on the seed, the stream id and the bin, and
left out the slot, while the live rules key on the slot too and their
docstring promises that one `rng_id` on every entry of a cavity gives
independent draws per entry. Two `SpectralNoise` rules sharing one explicit
id on two slots of one cavity therefore resolved to identical tables, fully
correlated noise on two harmonics, and nothing warned: the shared-id warning
counts ids per element, and the equal-digest warning sees no digest before
resolution. The implementer's tests covered two cavities sharing an id and
missed the two-slots-of-one-cavity case the promise was actually about. The
fix put the slot into the key's turn field and added the regression, which
failed red on the old tree (equal digests, correlation 1.0). The rule: when
a new consumer joins an existing keyed stream, list every dimension the
existing consumers' guarantees span and show each one in the new key, with
a test per dimension that the two draws differ.

## A process-wide registry makes a strict silence pin order-dependent

The counter-RNG registry remembers every stream id this process issued or
recorded and warns once when a class first claims an id an auto-assigned
consumer or another class already holds (fix group C of the 2026-10-16
crab-noise neighbour audit, leads S1-1/S1-2/S1-5/S1-6/S1-7, todo rows 34
and 38). The suite is one long process whose testsets reuse small literal
ids across classes, so by the time a strict `@test_logs f()` pin builds
`WhiteNoise(rng_id = 26)`, id 26 has been auto-assigned to something: the
pin failed in the full lane and passed in a short runner process. The first
repair, `next_rng_id!() + 20`, failed the other way round: in a short
process the fresh id was 26, which the very next testset's literal met. An
id that is "fresh" for a strict silence pin must sit above the counter AND
above every literal of the suite (`next_rng_id!() + 1_000_000`), and a
testset that pins the registry's own warnings clears the memory first
(`reset_rng_id_counter!(next_rng_id!())`) so its pins describe its own
claims. The same memory is why the package clears it in `__init__`: the
`@element_spec` examples claim streams while the package precompiles, and
without the clear every `Beam(...; rng_id = 1)` would warn against an
example nobody built.

## A runtime walk over a heterogeneous isbits tuple copies the tuple per step

The compiled line is an isbits tuple whose elements have different types.
Two innocent-looking idioms on it allocate a copy of the WHOLE tuple at every
step: `for entry in entries` (the iterator's `getindex` with a runtime index
boxes the element, and for a tuple of mixed isbits types the boxed value is
the tuple itself) and `blocks[j]` with a runtime `j` on a tuple of mixed
blocks (a copy of the block, its own entries tuple inline). The 2026-10-16
crab-noise neighbour audit measured the general turn loop's plan key at about
200 kB per turn on a 40-element line of eight types, quadratic in the line
length, and the strong-strong loop at 713 kB per turn against 226 kB for a
one-type pair; `get!(dict, key) do ... end` added a copy of the captured
tuple per turn. The fixes are structural, not clever: resolve what the turn
loop needs from the tuple ONCE (the hook entries, per `execute!` or per block
compilation), index with literal positions through a `@generated` unroll
(`_update_line_unrolled`), store per-block runtime data in a `Vector` so a
turn reads a pointer, and probe caches with `get` / `setindex!`. The pin that
catches a regression is the slope of `@allocated execute!` between two turn
counts on a heterogeneous line against the same line's fast path, which
cancels the once-per-call walks and the per-element thread overhead; a pin on
a one-element line, or one that compares an option on against off on the same
loop, cancels the defect with the noise.

## A "fresh id above the counter" is a hand-copy of the counter's semantics

The suite's convention for an explicit stream id a strict silence pin may
claim -- `next_rng_id!() + 1_000_000`, "above the counter and above every
literal" -- was written when an explicit claim raised the counter past its
id, so two testsets drawing from that band could never meet: the first claim
moved the counter a million past the second's start. Fix group F of the
2026-10-16 crab-noise neighbour audit changed the registry so that the
automatic sequence steps over explicit ids instead of jumping past them (an
explicit `typemax(UInt64)` had exhausted the counter), and the convention
broke at once: the neighbour-audit testset claimed `base`, `base + 1` as
radiation streams, the effectiveness testset's "fresh" id landed on
`base + 1` two testsets later, and the registry warned, by design, about a
turn rule sharing a radiation stream. Five sites carried the convention, and
three more pins read consecutive automatic ids off the counter (`next ==
claimed + 1`), which the skip also breaks once a small literal sits ahead of
the sequence. The repair is one derived query, `_unheld_rng_id(start)`, which
asks the registry rather than assuming what the counter does, and pins that
read the registry (`_rng_id_held`) instead of inferring a claim from
arithmetic. The rule: a test convention that encodes how an internal counter
moves is a hand-copy of that mechanism; derive the property from the
component that owns it, and when a mechanism changes grep the suite for the
arithmetic that assumed the old one.

## A structural pin over the subtype tree sees the suite's fixtures too

A pin that enumerates `_subtypes_recursive(AbstractTrackOp)` and compares the
result with the package's kinds is true in a process that loaded Octopus
alone and false in the suite, which defines synthetic subtypes of the same
roots for its own tripwires (the ownership tripwire's three fixture ops,
2026-10-16). The second fix batch of the crab-noise audit met it when two
units' testsets, each green in its own worktree and under the stage runner's
per-block process, ran together in one fast lane: unit H's "typeless ops are
exactly the marker and the two containers" grew unit G's `_FixG*` fixtures.
Enumerate package-defined types through `_concrete_octopus_subtypes`, as the
analysis and linearization derivations do, and treat the stage runner's green
as what it is: one block in one process. Only the lane runs the suite as the
one process it is.

## A fix's neighbours include the walker and the twin that did not change

The 2026-10-18 comprehensive audit found the three largest correctness
defects exactly one step from a closed fix: the strong-strong line compile
never calls the three binding steps (`_bind_apertures`, `_bind_survey`,
`_validate_reference_chain`) the TrackingTask compile gained one by one
(F-4; a cavity in a `StrongStrongTask` line tracks `ds_turn = NaN`, max|dz|
0.199 at sigma_z 1e-2); the F16 closure added the survey z-shift to `_rf_kick`
BELOW the older `iszero(strength) && return`, so a switched-off cavity drops
its slip share (F-91, nu_s off by 31 % and 63 %); the `BeamLine` probe walk
never reached the `LineEntry` arm the 2026-10-18 batch taught the aperture
walk (F-75). Each fix had a neighbour audit that re-read the file it changed
and not the twin that consumes the same object. Re-walk the other task type,
the other container form and the early returns above the new branch.

A static blast-radius scan is a neighbour too, and it misses what only a run reaches. API migration
stage 6 changed two things with wide probe sets: a voltage-only cavity became a form that constructs
and takes its reference at compile, and every run artifact gained a group. The stage's grep for the old
behaviour's pins found the literal spellings; six pins in four testsets survived it, one asserting the
old construction-time refusal and five asserting an artifact's group list, three of those through a
helper (`group_names(f)`) a literal pattern cannot see. They surfaced one per `only=` run, each costing
an hour or two, because the earlier runs had aborted before reaching them. Before the first run after a
change of acceptance or of a product's shape, scan for the OLD fact (the refused spelling, the old
list) through helpers and bindings as well as literals, and run the files that hold the probes first.

## A new case in an accessor's return is a rename for its callers

The shard option's core commit (5e91b99, 2026-11-23) taught `_mp_first_chunk`
and `_mp_local_chunks` a third case: under a balanced shard that is not
chunk-aligned they return `1` and `64`, meaning "no global position, chunk
the local range". Their only three callers, the weak-strong luminosity loops
of `_track_thin_strong_beam!`, `_track_gaussian_strong_beam!` and
`_track_fused_luminous!`, read those two numbers as a position on the GLOBAL
grid and subtracted the shard offset, exactly what the comment above each
loop argued for ("the local partition IS the global one"). At three balanced
ranks every rank walked all 64 global chunks minus its own offset:
`BoundsError ... at index [-84]`, found by the batch's tests unit in the MPI
child, not by the core commit's own checks, which exercised the strong-strong
path (it chunks the local range everywhere and never read the accessors).
The invariant says to grep `src/` when a symbol, arity or launch site
changes; here the symbol and arity did not change, its MEANING did, for one
case the callers could not know about. Treat a new case in a return value as
a rename: walk every caller before committing, and prefer a helper that
returns what the callers need (local bounds) over two numbers they must
interpret. The fix (`_mp_chunk_grid`, `_mp_chunk_local_bounds`; d11c25b)
made the local-bounds rule one function and left the callers nothing to
interpret.

## A contract whose override and fallback coincide verifies nothing

The public-configuration contract built its CUDA PIC launch-family overrides
and the policy's own launch config from one `contract.cuda_threads`, so the
receipts read the same number whether the override reached the consumer or
the fallback did; the predicate was true with no override at all (F-10). The
Twiss effectiveness contract's `longitudinal_mode` alternative equalled the
heuristic's own choice on its fixture (F-140). A contract's alternative must
differ from every value the code could have used instead, and the contract
should prove it by showing the fallback value fail.

## A cursor keyed on a value cannot see a torn tail of fill values

`_ra_truncate_probe!` keys the artifact's torn-tail rule on the turn VALUE
(`searchsortedlast(turns, keep_through)`), so a tail of HDF5 fill rows (turn
0) survives and a continuation appends after it: `[0,1,2,3,4,5,0,0,6,7]`
(F-74); `observe!(::MomentObserver)` increments the row count before the row
exists, so a mid-row exception leaves the garbage row that the cursor then
stamps (F-73; the retry of a chunked run destroyed chunk 1). Protocols that
promise "rows beyond the cursor are a torn tail" must key the cursor on the
row index they own, and must write a row only after it exists.

## A validation script CI cannot run must be run by the gate's CUDA arm or it rots

Three committed scripts died on the 2026-08-18 retirement of the standalone
`MomentObserver(path)` writer and nothing executing noticed for two months:
`validation/moment_observer_backend_consistency.jl` (A-4, the README still
presents it as live; the check it wraps passes through the current
constructor), `profiling/benchmark_strong_strong_pic.jl` (F-200) and
`validation/coherent_beam_beam_modes.jl` (F-236, the "community-standard
physics acceptance test"). CI has no GPU and the gate's heavyweight sections
do not include them. A constructor's acceptance change has a blast radius
across `validation/` and `profiling/` (invariant 2), and a script only the
GPU machine can run belongs in that machine's gate.

## A convention stated once must be stated at every consumer

The 2026-10-18 lesson "one quantity, one convention" was paid for again
before it was a day old: the canonical-dispersion convention is stated on the
strong-beam builder and in the analysis, and nowhere on the element kinds
whose `zeta`/`eta`/`eta1..eta4` are the same canonical pair (F-99); a String
`convention` on a patch is read as `:bmad` by the survey and as `:madx` by the
tracked map (F-133); the MAD-X TOL-B rows compare canonical eta with a slope
and hold only because every fixture is coasting (F-143). State the
convention in the ParamMeta of every parameter that carries it, and make the
consumer that converts say which side of the (D8) factor it is on.

## One suite at a time on one machine, whatever the worktree

The sequential-arms rule (2026-10-15) was stated for one worktree's
`result/<seed>/`. On 2026-10-19 two full suites in two different worktrees ran
at once and the second one failed "The multi-process seam runs under an MPI
launcher": the MPI seam child writes fixed names under the shared
`tempdir()` (`octopus_mpi_seam_check_3c.h5` and siblings, F-223 of the
comprehensive audit), so the two children overwrote each other's artifacts.
Worktrees isolate the tree, not `/tmp`. Run one suite per machine; a
diagnosis that needs parallel runs needs per-run `TMPDIR`s first.

## A segfault without a trace needs a core before it needs a bisection

The 2026-10-18 comprehensive audit's gate died with `signal 11` and nothing
else, four times in twelve runs at one testset, never in the last six (F-244).
Block-buffered stdout hid the site until the arm ran under a pseudo-terminal;
two environment hypotheses (compiled caches, leftover files) each cost a
full run to exclude; the site alone and its neighbours with forced GC were
green; a bisection of 19,000 suite lines at four threads would have cost a
day and, for an intermittent fault, proved nothing. The cheap instrument is a
core: `ulimit -c unlimited` in the gate script, the core lands in the test
process's cwd (`<worktree>/test/`), and `gdb -batch -ex "thread apply all bt"`
names the library. Arm it first; bisect only with a backtrace in hand.
(2026-11-28: the first core captured named the cause at once, the lesson
"A package image replaced under a running process" below.)

## Two fixes that are each green alone can leave a seam between them

The 2026-10-19 fix batch's units R (one loss record per strong-strong beam,
`/losses/beam_<i>`) and S (the artifact's `/losses` under the replay rule)
each passed their regression tests on their own branch; merged, S's merge read
the earlier rows from `/losses` while R wrote `/losses/beam_1`, and the
prepare's new aperture check did not know the per-beam layout. Neither unit's
tests could see it. When two units touch one function, the integration is a
unit of its own: read both diffs against each other before the merge, write
the joined behaviour's test (block 3d of unit R's testset), and run both
units' tests on the merged tree, not one after the other on their branches.

## A same-anchor merge can take a shared `end` as context

Two branches that each append a testset at the same place conflict as two
insertions whose last line, `end`, git treats as common context; keeping both
sides verbatim leaves the first testset unclosed. `Meta.parseall` returned no
`:error` for the file, because a premature end of input is an `:incomplete`
expression, and the stage runner's cut by title exposed it as a `ParseError`
at 0.0 s. Check for `:incomplete` as well as `:error` after every hand-resolved
conflict in a test file, and treat the title cut as the structural tripwire it
is.

## A tie decided by a rounding residual is decided by the backend

`_pic_align_grid_origins` chose a half-cell offset by the sign of a fractional
separation that the slice-pair cache's expansion put exactly on zero for every
`k = 2 (mod 5)`; the device's fused `x + px s` and the host's two roundings
fell on opposite sides and the `:standard` kernel solved on grids a whole cell
apart (F-3, 7.8e-3 CPU/CUDA, 1e-2 run to run). Fix I's fusion rule (match the
device's arithmetic) would have kept the knife edge for atomic-order noise;
unit Q resolved the tie by rule inside a band whose two bounds were measured
(noise below 1e-10 cells, the nearest non-tie residual 0.2) and left every
non-tie input bit-identical. A decision that physics does not care about must
still be the same on every backend and every run, and a sign test on a
representable boundary never is.

## The suite compiles kernels with bounds checks on, so it measures a stricter ceiling

The fix batch's launch-site tripwire passed in every plain process (the
unit's census, the stage runner) and failed on the first full gate:
`_cuda_gaussian_build_moments_kernel!` compiles to 56 and 64 registers
(uncoupled, coupled) and launches 1024 threads in a production process, but
`Pkg.test` runs the test process with `--check-bounds=yes`, `@inbounds` is
void there, and the same kernel compiles to 66 and 76 registers with ceilings
of 896 and 768, so a legal `threads = 1024` failed the raw launch on the gate
and nowhere else. A device property measured in a plain process is not the
property the suite asserts; measure it inside the suite (the tripwire's device
half does), and treat the bounds-checked ceiling as the one to fit under, since
a kernel that fits there fits without. The remedy was the same cap the batch
already had.

## Validate before you mutate, from one table

Four by-name refusals of a continued run artifact fired after the replay
truncation had already dropped rows, and each probe bind truncated its own
group before the next bind could refuse (F-56, F-58). The shape of the fix is
general: every refusal of a window runs first, from one derived table the
suite reads (`_RA_PREPARE_CHECKS`, one byte-identity fixture per entry), and
one commit applies every mutation after the last refusal; a row that arrives
before the commit is refused by name. A refusal that follows a write is a
partial write with an error message.

## An instrument is finished when it has been shown failing

Batch 2 of the audit's fix campaign repaired 37 suite checks, nine contracts, two
validators and a dozen scripts whose common defect was that they could not fail:
tautologies, pins derived from the quantity they pinned, gates with no `else`,
override values equal to the fallback they displaced, a validator that compared
only what the example happened to set (77 of 608 declared defaults), scripts
whose verdict was print-only. The rule that closed every one: inject the
regression the check exists to catch and watch it go red, then watch it go green
on the real tree; quote both. The batch's units ran 112 such runner invocations
for the suite alone and four of their own first drafts were caught by it. A check
without a red run on record is a claim, not a check.

## A verdict taken on one rank's data is a deadlock in waiting

`_mp_resolve_shard` judged this rank's particle count against the rule and threw
or proceeded on its own; four ranks holding (256, 256, 255, 257) split two and
two, and the proceeding pair sat in the next collective until the launcher was
killed (F-170). At two ranks a mismatch is always mutual by arithmetic, which is
why the launcher testset never saw it. A collective decision is taken on the
all-summed data every rank holds alike, so every rank throws or none does; the
probe that shows it is a hand `mpiexec -n 4` with per-rank verdict files, not the
merged stdout.

## A script that only a GPU can run is run by nobody until the gate runs it

CI has no GPU; three committed validation scripts died on a constructor retirement
and stayed dead for two months because nothing executing ever loaded them (A-4,
F-200, F-236). The class fix is a suite testset that DERIVES the CUDA-capable
scripts from the refusals in their own code, requires each to declare its reduced
size and verdict token in one machine-readable header line, runs them in
subprocesses with the gate's own flags when the process has a device (18 scripts,
370 s, four at a time), and records a visible skip naming them when it has none.
Both directions are tripwires: a new CUDA script cannot join unrun, and a stale
declaration fails as stale. A list of scripts in a README is not a gate.

## A subprocess under `Pkg.test` does not have the shell's load path

The CUDA arm's testset ran eighteen validation scripts green in every stage-runner
process and failed four of them on its first full gate: `Pkg.test` runs the test
process with `JULIA_LOAD_PATH = @:<test environment>` and no `@stdlib`, a
subprocess inherits that path, and `using Statistics` or `using DelimitedFiles`
-- standard libraries the project does not depend on -- cannot resolve there,
where a terminal's default path has them. A script that passes in a shell has
been measured in the shell's environment, not the gate's; a testset that launches
processes gives them their load path and working directory explicitly, and the
gate is the only run that proves it.

## Two units that raise one ratchet add; measure the sum on the merged tree

Units A and C each raised the element-parameter effectiveness floor from 530 (to
542 and 537) by independent repairs; the merge conflicted on the number and the
right value was neither: 549, measured on the merged tree, because the two sets of
newly checked parameters were disjoint. A ratchet resolved by taking the larger
side would have passed and under-asserted. Resolve a numeric conflict by running
the measurement on the result of the merge, never by choosing a side.

## A gate's wall time is not the suite's time; a slow gate is diagnosed, not relaunched

Batch 2's second gate ran its native arm in 4 h 05 min where the first attempt on
the same tree, one testset apart, took 69 min; every testset was green and the
per-testset time column summed to 3.3x the earlier run, the subprocess-heavy
testsets (the examples, the MPI seam, the CUDA arm) 3 to 16x. The cause was outside
the repository: the machine's NFS client to `/cfs/ad`, which holds the worktree and
the Julia depot, was saturated by another user's jobs (about 4,100 WRITE operations
per second at a 2.2 s service time, GETATTR 16 ms against its long-run 0.63 ms, read
from `/proc/self/mountstats`), so package images and CUDA kernel caches queued
behind them. A test process alternating between running and uninterruptible I/O
wait while summary rows keep appearing is slow, not hung; its verdict is as valid
as a fast one, and launching more work on the same mount deepens the queue.
Diagnose from the mount statistics before suspecting the tree or killing the run.

## A convention is one function

Batch 3 of the audit's fix campaign met the same defect in five dresses: a luminosity
scale with two conventions, a slicing-method alias list spelled in three places, a
deposit-method pair hand-written at every validator and message, a hook-kind table that
existed only in the code that happened to warn, and a namespace prefix matched by
`startswith` in one view and by the dot in another. Each fix was one table or one predicate
that every consumer reads (`_LONGITUDINAL_SLICING_METHODS`, `_PIC_DEPOSIT_METHODS`,
`_HOOK_KINDS`, `_knob_under_prefix`, `LongitudinalSlices.live`) and a tripwire that derives
the consumers from it, so a second spelling cannot grow back unnoticed. Where two units
held the two halves (unit M's predicate, unit K's twin), the integrator joined them on the
merged tree with a red run first.

## A refused run leaves no receipt claiming it ran

Both task kinds recorded their output receipt before the last refusal that could stop the
run -- the observers' prepare -- so a duplicate probe name or a refusing observer left
`:tracking_output` or `:strong_strong_output` on record with no turn tracked (F-80, U6-5).
The receipt now follows the commit, beside the per-run receipts, and the strong-strong
twin was shown red with a refusing test observer because the audit's own refusal had
moved into the artifact's prepare in batch 1. A receipt is a claim; it is recorded where the
claim becomes true.

## A check's precondition is part of the check

A luminosity-schedule memo keyed on the schedule and the turn passed every multi-turn test
and returned the previous run's value on a one-turn run (F-6); a sliced pair's non-finite
verdict taken by one owner passed at two ranks, where a mismatch is mutual by arithmetic,
and split at three (F-11); a positivity test with `> 0` admitted a 1.65e-24 rounding residue
(F-125). Each check was green on the cases it was written for and red on the case it
existed for. The regression test states the precondition -- one-turn runs, both directions,
the rounding floor -- and the fix keys on it: the run epoch, the joint verdict, the floor.

## Declared uncertainty lives in the caller's coordinates

`map_uncertainty` and a finite-difference provenance's `step^2 ||J||_F` bound a perturbation
of the matrix the caller handed in; the analysis compares them with the SCALED matrix's
defect, where the similarity `E -> C E C^-1` amplifies a perturbation by up to
`max_ij C_ii / C_jj` (63 on the DBA ring, 1.5e3 at beta = 1000 m). Folding the declared
numbers unscaled under-asserted the resolution test by that factor (F-194). An uncertainty
crosses a change of coordinates multiplied by the transformation's gain, and the gain is
reported beside the arms so a reader can see which one won.

## Nothing is accepted for its shape alone

A Bool where a number is expected, a `hvoffset` key nobody reads, a longitudinal
component the rigid Gaussian's field ignores, a differentiation variable that is not a knob,
a `sigma` beside an `emit`, a second spelling of the coupling coefficients: each was
accepted and silently ignored or silently overridden (F-122 to F-124, F-181, F-185, F-199,
A-6). The repaired constructors refuse each by name at construction, before anything is
activated or drawn, so a refusal consumes no stream and a configuration the code did not
read cannot look like one it did.

## A performance fix is proven bitwise before it is timed

The fused CPU moment row (F-78) and the host-side counter draw of a CUDA beam (F-189) were
pinned equal to the folds they replaced -- sixteen committed `/moments` fixtures
byte-identical, every CPU beam bit unmoved, a CUDA beam now the CPU beam of the same seed
bit for bit -- before any timing was quoted, and the timings (15.6x on the row at N = 1e5)
are ratios against baselines measured in the same process under the same load (43 to 48
on the shared box). A speed-up whose output moved is a different computation; one proven
identical first can be timed with a plain number.

## Never edit a running shell script

Bash reads a script incrementally by byte offset. The verify scripts of batch 3 were
edited (an override for the red worktree, another for the runner) while three runs were
inside their `julia` line; when the child exited, bash resumed mid-line in the edited file
and executed a fragment (`--threads=4: command not found`, `stage3_run_testsets.jl:
Permission denied`), leaving exit codes 126 and 127 after the runner's own `TESTSETS-DONE`
marker. The verdict lines and the restore steps survived; the exit codes did not. A script
in use is frozen: write the new behaviour to a new file and switch the next launch to it.

## A cost pin is a neighbour of every path it measures

Batch 3's first two-arm gate was red in both arms at one assertion: the 2026-10-16 cost pin
that holds every once-per-execute! walk under 256 bytes measured 352 for
`prepare_line_observers!`, because unit G's repeated-observer refusal counted a line's
placements inside that walk with a vector and an `IdDict`. The unit had run eight new
testsets and ten neighbours green; the pin's testset was not among them, because nothing
in the walk's name or file points at it. The fix moved the count to the once-per-compile
path, where the hook entries are already resolved. The rule: a change to a function that
a cost or allocation pin measures re-runs that pin before the gate, and the pins are found
by grepping `test/` for the function's name, not by reading the function's file.

Again on 2026-12-06 (plan step 4, record [`history/hygiene_batch_2026_12_06.md`](history/hygiene_batch_2026_12_06.md),
section 5): the review's fix R2-4 made `count_live` reduce on the device, and the first full gate was
red in `beam_core.jl` at a spy's POSITIVE CONTROL, which proved the host-copy spy active by expecting
`count_dead(device)` to hit it. The fix's own tests and the five neighbouring testsets the integrator
ran were green; the grep of `test/` for `count_dead`, the rule above, was not run. A positive control
names a path, and a fix that removes the path removes the control.

## A declared default is read from the one place it is declared

Five runtime constructors restated their parameters' defaults beside a `getparam`
fallback, or read a defaulted key with a bare `spec.params[key]`, so a raw
`ElementSpec{:crab_dispersion}(; zeta1=0.1)` was refused for the keys it was allowed to
omit while the schema said otherwise (F-93, after batch 1's by-name refusal had reached
past the required keys). `_declared_param(spec, key)` reads the schema's default when the
spec carries no value and refuses by name only a key the schema requires; the same rule
made `bend_fringe` a per-kind declaration (PTC's BEND_FRINGE, on for the bend, off for the
straight kinds) instead of one switch carrying two meanings (F-160). The batch-2 validator
compares every declared default on two bases, so a constructor that restates a default
wrongly is caught; one that reads it from the declaration cannot restate it at all.

## An unphysical particle is a dead particle, not an exception

A radicand `(1 + pz)^2 - px^2 - py^2` below zero -- an over-momentum particle in a drift,
a bend or a solenoid -- went to `sqrt` unguarded in eight lattice sites and aborted the
whole run with a `DomainError` on CPU or a kernel exception on CUDA (F-163, F-167), where
the loss design marks a dead particle by a non-finite coordinate and the aperture, the
observers and the loss summary already handle one. `_ps_or_dead` and `_asin_or_dead`
return NaN instead, the six coordinates die together, and `execute!`'s loss summary
reports the death on both backends; a geometry that cannot be tracked at all (a curved
drift turning a quarter turn or more per step) is refused by name at compile, where it is
a configuration error, not a particle's fate.

## A bitwise cross-backend agreement is only as explained as its last accident

The straight drift was bitwise across CPU and CUDA at L = 0.5, and its class text said
why: scaling by a power of two is exact. It was also bitwise because the device happened
not to contract `(1 + pz)^2` into the radicand's first subtraction in that kernel --
unmeasured, and gone the moment the F-167 guard changed the kernel around it (gate b3b2
of batch 3b: one ulp in x for 52 of 478 recorded losses, 1165 of 20000 particles through
one drift; a standalone kernel of the same plain shape contracts it on either tree).
Which product the device fuses is the compiler's choice in the surrounding kernel, so an
agreement that must hold is spelled on both sides: `_ps_radicand` is one `fma`, as
`_pt2_fused` already was, and the aperture-identity test rests on construction, not
luck. When a test asserts bitwise agreement across backends, name every operation whose
rounding it depends on and spell each one the compiler cannot change.

## A status banner is a dated claim

"Written before the implementation", "remains future work", "question 3 remains open", "does not exist
yet", "remains design only": the 2026-10-18 audit's documentation-drift row (F-208, F-230 to F-242) was
mostly banners true the day they were written and false by the audit, none saying when it was written or
what would retire it. Fix batch 4a made each a dated statement naming what landed and the record that
holds the measurement; a banner that cannot name its retirement condition is a pointer to a `todo.md`
row, or it is not written. Its sibling: a count the suite derives (heavyweight sections, findings, Major
rows) is stated by its derivation or dropped -- three hand-copied counts disagreed with the tree by two
to four, and two had been copied from each other.

## The suite pins documentation text: grep before the sweep, change pin and text together

Batch 4a's fast lane went red once, at a testset of batch 3b's unit H that pins two formula strings of
the conventions note: a sweep unit had corrected the symbol in exactly those strings (the kernel's field
`b`, not the curvature `h`), and the pin, written days earlier from the note's own text, still said `h`.
Fourteen suite sites read a document and `occursin` its sentences. A documentation change is therefore a
coupled change whenever a pin exists: grep `test/runtests.jl` for every `read(joinpath(` of the file and
for the strings you touch, and change the pin and the text in one commit (batch 4b's unit TR did, D18).
The static check that found no second collision -- every pin re-evaluated against the edited tree -- is
the five-line script a sweep runs before its gate, not after.

## Bounded initialization needs a distinct validation path

The uniform/grid feature (2026-10-29) reused the Gaussian constructor family,
but its bounds describe physical coordinates: Gaussian sample standardization
or initial maps would invalidate the requested box. The reviewed design gives
the bounded modes their own validation and sampling path, rejects non-default
Gaussian transforms before narrowing can hide them, and verifies actual
coordinates beside consumer receipts. The neighbour review also found that
MPI communicator validation occurred after drawing; moving communicator and
shard-range validation before sampling prevents refused constructors from
claiming streams or recording successful initialization. The
[record](history/audit_beam_initialization_2026_10_29.md) carries the failing
controls, unchanged Gaussian fingerprints, and measured checks.

A probe's RNG reservation is still a source claim site. The full gate caught
an unnamed reservation in the new effectiveness helper after all initialization
checks had passed. Naming its `:beam` consumer made the unchanged RNG-policy
testset pass 36/36. Include that existing source census when adding a draw or
reservation, alongside the metadata and `Core.Box` checks.

Test fixtures also join live subtype reflection: the activation-counting
policy needed a `description` method even though it lived in `Main`. The
unchanged registry checks caught that omission. Run the registry checks with
new fixtures loaded, not only against a clean package session.

## Resetting coordinates also resets the meaning of loss scratch

The phase-space reset feature (2026-10-29) revives the finite reference ensemble
for each noise trial. A cumulative aperture count cannot be reconciled with
that trial's dead count: finalize trial diagnostics before restoring, flush the
last trial explicitly, and retain aggregate counts plus the last summary in
memory. Optional artifact rows carry turn and reference epoch. An early vector
of summaries was rejected because it grew with turn count even without output.
On CUDA, the ordinary host-based liveness helper would copy all six coordinate
arrays each trial; a persistent device mask and scalar reduction preserve the
backend-local loop. The [record](history/audit_phase_space_reset_2026_10_29.md)
contains the checks and the deliberately explicit per-trial output flush rule.

A refusal also has state. Failure cleanup for a rejected recursive call belonged
to the outer active trial; moving the guard before that cleanup fixed the
corruption. Candidate compilation could replace the last accepted loss record,
so pre-admission rollback restores both record and owner. Clearing the runtime
cache during that rollback introduced another neighbour defect: an unchanged
resolved spectral table was regenerated under a newly selected global seed.
Restore the accepted cache, whose existing key still detects actual spec/knob
changes, and clear only derived plans. Test a valid continuation after refusal,
not merely the exception itself.

The full reset gate caught the same heterogeneous-tuple trap documented above:
an ordinary `any` scan for a task-only reset allocated 189824 bytes on the
40-cavity/eight-type line. Repeating it during admission and finalization broke
both existing per-execution allocation limits, even though the numerical
baseline and focused reset tests passed. The rollback wrapper was excluded by
measurement. Use the established unrolled entry walk and include new guard
predicates in the existing per-walk allocation checks; a tiny one-element
reset fixture cannot reveal overhead on an ordinary long line. The final full
CUDA-active gate passed 449 testsets and 158918 assertions, with the two
pre-existing expected-broken checks recorded separately.

## Persistent labels require an admission boundary independent of compilation

The [particle-tune campaign](history/audit_particle_tunes_2026_10_30.md)
keeps sampled tunes outside compiled caches and coordinate-reset references.
Two neighbours matter: a cleared manager can still exist after its feature is
removed, and a rejected caller must not release another caller's execution
guard. The removed-feature failure witness restored an earlier beam's loss
record until the ordinary fast path also advanced admission. A forced two-thread
race admitted both callers under the later Boolean guard; a task-owned atomic
at public entry admitted one and refused one. Both clear APIs use that same
guard, including the interval before a feature manager exists. Test the
inactive transition and the earliest mutation, not only the initialized loop.

MPI presence is part of admission too. A local early return before collective
agreement mixed ordinary tracking collectives with initialization collectives.
The injected old method sometimes changed peers' coordinates and reported
impossible shard counts, and sometimes aborted with a truncated `Allgather`.
The initial negative-control prediction of a hang was too narrow. Require all
ranks to enter the experiment and identify the actual collective failure;
generic launch or compilation failures are not evidence. Agree feature/state
presence before choosing a collective path, then agree the observable source
schema before evaluating callbacks.

## A live immutable array wrapper is not a live weak-reference box

The same campaign's first concurrency fixture used an immutable array wrapper.
Its post-GC refusal did not prove a race: the WeakRef referred to a temporary
box, even while the beam retained the wrapper and parent storage. Standard
`SubArray` views reproduced the real ownership defect in tunes, coordinate
reset, ordinary loss and the shared strong-strong loss owner. Use weak owners
for mutable arrays and retained owners for immutable wrappers; document that
the latter retain parent storage until clearing or replacement. Re-walk all
consumers of the shared owner type. The corrected mutable-wrapper race and
the independent GC ownership regression establish different properties.

## A fixed-label derivative must not resample its labels

An amplitude-dependent preparation function defines fixed particle labels,
not a coordinate-dependent force evaluated at each turn. The symplecticity
probe initializes once, then differentiates the bound indexed map while
holding its tunes fixed. Otherwise it measures a different map. Metadata
coverage must also enumerate alternate runtime types of the same spec:
checking only its default runtime silently omitted the new map. A declared
extra variant without a case now fails coverage. When probing a non-default
tracking method, compile and execute the same method in the representative
spec; testing compilation alone can leave the actual consumer unexamined.

## A new mode of a sink is a storage, not a second sink

The [in-memory run artifact](history/in_memory_run_artifact_2026_11_03.md)
(2026-11-03) could have been a second artifact type implementing the probe,
channel, ledger and loss API over Julia containers. Measured first: 32 of the
76 functions of `RunArtifact.jl` touch the HDF5 file directly and the
turn-modulation recorder holds an `HDF5.File`, so that type would have
re-implemented the cursor, replay and ledger protocol -- the maintained-twice
shape the artifact design exists to remove -- and widened nine
`Union{Nothing,RunArtifact}` annotations. The library's core driver gave the
same artifact in memory for one open call, and every producer, cursor and
reader stayed one implementation; the saved file is the image byte for byte.
Before choosing a mechanism for a new mode, count the functions the
alternative would duplicate.

Two rules the mode needed. A handle that outlives the operation it served
must not be the flag that says the operation is in flight: `file !== nothing`
meant "an `execute!` is in flight" at six sites, so the image kept between
windows lives in a slot of its own and `file` keeps its meaning in both
storages. And a dependency's exports are part of your namespace: JLD2, which
Octopus loads, exports `save`, so the companion is `save_run_artifact`, named
like the artifact's other verbs -- check `names(Dep)` for a common verb before
exporting it, because the user who loads both packages pays for the clash. A
scratch probe settled each design question before the design was written
(the driver touches no file under a create; it loads an existing file for a
continuation and never writes it back; the growth step is a factor of two on
tens of milliseconds per 64 MB): the probes are cheap and the decisions they
decided -- `append` keeping its file meaning, the step a constant and not an
option -- would otherwise have been guessed.

## One name on six constructors is six conventions until one object carries it

Measured 2026-11-21 while designing the shared linear-optics object
([`design/linear_optics.md`](design/linear_optics.md), record
[`history/linear_optics_2026_11_21.md`](history/linear_optics_2026_11_21.md)):
the quintuple (beta, alpha, zeta, eta, R) was spelled on six constructors and
the symbol `R` meant two different matrices. `Linear6DSpec`'s `R1`/`R2` held
the Edwards-Teng BLOCK `C = adj(R) / sqrt(1 + det R)` with the normaliser
`sqrt(1 - det C)` (`_mR66`), while `XYCouplingSpec`, `Beam`,
`ChromaticityKickSpec` and `LumpedRadSpec` held the Edwards-Teng matrix R
itself, the latter two with form 1 hard-coded; no `ParamMeta` said which, no
test built a `Linear6DSpec` with a nonzero `R1`, and the `Beam` docstring
asserted that `R` was "the element specs' spelling". The same four numbers
given to two constructors built two different coupling maps. Nothing had
failed, because every lattice in the suite and in the owner's studies was
uncoupled: a convention mismatch is invisible until the parameter is
nonzero.

The remedy was structural, not editorial: a value type that carries the
convention once (`EdwardsTengTwiss` with R and its form in the theory note's
(T2)), consumers that FLATTEN it into their own stored parameters so that the
object form and the flat form are bitwise one spec (pinned per consumer), a
conversion inside the one consumer whose storage differs, and the convention
restated in every `ParamMeta` (the F-99 rule). A pre-edit fingerprint of
every flat path (14 SHA-256 hashes, CPU and CUDA) stayed identical through the
batch, which is what let the flattening be added without a tolerance.

Two rules adopted: when a name is reused across constructors, the first test
is a nonzero round trip between them, not the docstrings; and when the
analysis owns a quantity's meaning, the constructors' job is to convert into
it, never to define a second one.

## A form-2 point is a form-1 point with its modes exchanged

Measured 2026-11-21 (same record): the Twiss analysis labels mode 1 as the
x-dominant mode, so under `preferred_form = :auto` it presents form 1
whenever that form is admissible, and a `LinearOptics` written in form 2 with
a y-dominant first mode returned from `linear_optics(analyze(...))` as the
form-1 point with beta and alpha exchanged and the same R -- the (T4)
identity, the rebuilt map equal to 1e-13. The first round-trip test compared
labels and failed on a correct result. Rule: a round trip through a
labelling-dependent representation compares the OBJECT the labels describe
(here the map) in every case and the labels only where the labelling is
canonical; a forced presentation (`preferred_form = 2`) round-trips under the
same request and is tested that way.

## An option whose rule can never pick one of its values must say so

`preferred_form = :auto` promised "the admissible Edwards-Teng form with the
larger area weight, ties to form 1". The rule is correct, and under the
analysis's own labelling (mode 1 = the x-dominant mode) it is also a constant:
form 1's weight `1 - u` always exceeds form 2's `u`, and form 1 is admissible
whenever the pair is. Nothing was wrong in the code; the description invited a
reader to expect form 2 from `:auto` in a strongly coupled ring, and the first
such reader was the owner, asking during the LinearOptics design whether the
analysis ever presents form 2. The 2026-11-21 second batch (design D13) kept
the rule, wrote the consequence into the option's description and both
docstrings, and pinned it with a tripwire over coupled fixtures.

How to apply: when an option's rule depends on a convention the code fixes
elsewhere (a labelling, an ordering, a sign), state the resulting constant in
the option's description, and add the tripwire that would fire if the
convention moved.

## A zero "undefined" enum member is a third branch in every kernel

`XYCouplingMode` carried `XY_UNDEF = 0`, "the identity", beside the two
Edwards-Teng forms. It bought nothing: zero coefficients in the default form
give the identity (in form 2 they give the plane exchange, which is what form 2
means). It cost a branch in the tracking kernel, in the inverse and in
the cross-backend rounding class, a coefficient check so that nonzero
coefficients beside it would not be ignored silently (D8), a sentence in two
docstrings and the mode metadata, and a value the effectiveness sweep had to
visit. The 2026-11-21 third LinearOptics batch retired it (D14).

How to apply: an enum of conventions should hold conventions only. When a
"none" or "undefined" member is spelled equally well by a neutral value of the
parameters it governs, do not add it; if it exists, retire it as its own
commit (the symbol-removal class), since every reader of the enum is a site.

## A deprecation keeps the code, warns once, and keeps one test

The strong-beam consolidation's stage 2 (2026-11-22) deprecated four
spellings (`ThinStrongBeamSpec`, the constructor's `hvoffset` and
`slice_*offset`, `mean`) under the owner's condition that old scripts keep
running. The form that satisfied every invariant at once: the code stays; each
spelling warns once per process through a visible `@warn ... maxlog = 1`
naming its replacement (not `Base.depwarn`, which is silent unless julia runs
with `--depwarn=yes`); one table feeds the warnings and the suite's tripwire;
the validators and the effectiveness contract run under a `ScopedValue` that
silences the helper, since they build every kind through its friendly
constructor and the message would be addressed to nobody; internal callers
build through an internal constructor; the physics tests move to the
recommended spelling; and ONE compatibility testset pins each deprecated
spelling, built twice, warned once, the same spec bit for bit. Deleting that
testset later would turn the compatibility into a claim. Two things surfaced
while converting: a keyword read on one route only (`mean` without a 6×6
covariance) is an inert request on the others, and a self-contained form
needs a spelling for every combination the nested form allowed (a 6×6 beside
the kernel's 4×4: S6 of the design note).

How to apply: deprecate by keeping, warning once and pinning. Grep the
validators, contracts and registry examples for the deprecated constructor
before adding the warning, since they call it at load and in every gate.
`Test.TestLogger` counts `maxlog` per logger, so a fresh `collect_test_logs`
block sees the warning however often the process has printed it; assert
"built twice, one record" there.

Superseded as a default on 2026-12-05 by the owner's standing rule below: while Octopus is
small, a replaced spelling is removed in the batch that replaces it, refused by name with its
replacement, and every deprecated spelling of the table was scheduled for removal then
([`history/owner_decisions_2026_12_05.md`](history/owner_decisions_2026_12_05.md), decision
6). The mechanics above remain the way to deprecate if the owner ever asks for a period of
grace again.

## A gate-record commit message is filled from the log

The shard option batch's gate record (`78a7d47`, 2026-11-23) reached `origin`
with its body still a template: `(TIP)`, `NATIVE_LINE` and `AVX2_LINE` stand
where the tree and the two arms' summary lines belong, while the record it
announces ([`history/multi_process_shard_option_2026_11_23.md`](history/multi_process_shard_option_2026_11_23.md),
section 6) holds every number. The gate-record commit one batch earlier
(`d89dee0`) was filled in; the in-memory artifact batch's addendum (`1194818`,
2026-11-04) misstated its lane clock and was corrected beside it in the next
commit. Both have the shape of a predicted number entering a pin without its
brackets ("A floor's kappa belongs to the quantity the floor bounds", above):
the message was written before the measurement it names existed, and nothing
read it back. Found 2026-11-24 by the ledger touch, which read the commit
messages for the gates they name. The message cannot be amended (history is
not rewritten), so the correction sits beside it, in the multi-process row of
`todo.md` and here.

Rule: a gate-record commit's message is written AFTER the gate from the log's
own lines (exit code, summaries, failures, clocks), never from a template to
be filled later; `git log -1 --format=%B` is read back for placeholders and
against the record's gate section before the push; and a message that went
out wrong is corrected beside it in the next commit that touches the ledger,
as a frozen record would be.

## A new input type at an entry point is a method on every helper that dispatches on the old ones

The machine description's stage 2 (2026-11-25, record
[`history/machine_description_stage2_2026_11_25.md`](history/machine_description_stage2_2026_11_25.md))
let `analyze` and `one_turn_matrix` take a `Lattice` by forwarding ONE method,
`_linearizable(::Lattice)`, to the line. The matrix came out bitwise the
line's and the example's one-turn-matrix fingerprint still moved: the
`LinearizedMap` provenance read `source_kind = :callable`, `source =
"Lattice"`, because the two describers beside the forward, `_describe_map`
and `_source_kind`, kept their generic fallbacks. Nothing failed; a label was
wrong, and only a fingerprint that hashed the provenance beside the numbers
saw it. The same shape sat in the stage's own tripwire: the numeric-type
check re-derived `numeric_type(spec)`'s fold with the lattice's type as the
floor where the compile uses `Float64`, so a Float32 lattice accepted an
untyped marker that compiled in Float64 and refused the Float32 beam at
`execute!` (found by the review, not by the tests, which pinned the
re-derivation as correct).

Rules adopted: when an entry point learns a new input type, grep every
helper that dispatches on the old input types (describe, classify, source,
validate) and give each the forwarding method, then pin the new input's
receipt or provenance equal to the old input's, not only its numbers; and a
tripwire that mirrors a rule the code already has calls that code (here
`numeric_type` and `_wrap_numeric_type`) rather than restating it with its
own constants, because the restatement is a hand-copy of the rule.

## A pin that inspects the stored form has not accepted the input

The machine description's stage 2 (2026-11-25) made `StrongStrongTask` take
two `Lattice`s and pinned it: the task built from the lattices held, entry
for entry, the same placement objects as the task built from the lines. True,
and the task had never executed: a collision marker placed in a line is a
`LineEntry` whose spec is the marker, the strong-strong compile walker
recognised markers by `::StrongStrongCollision` dispatch alone, so the wrapped
marker fell to the element arm, compiled as a physics entry and was called as
a map at the first turn. Stage 3 found it (record
[`history/machine_description_stage3_2026_11_25.md`](history/machine_description_stage3_2026_11_25.md))
because its pin compared the COMPILED runtime blocks of the two spellings and
tracked both for three turns, which is what the construction pin should have
done: a new input accepted at an entry point is accepted when the consumer has
run it through to its output, and a pin that stops at the stored form proves
only that the storing worked. The lesson beside the stage-2 one above: that
one says every helper dispatching on the old type needs a method for the new
one; this one says the test that would have found the missing method is the
one that executes, so write the executing pin first and let the stored-form
identity be its anti-vacuity arm, never the other way round. The same
measurement answered the owner's performance question for free: identical
compiled blocks are identical kernels, so the parity driver had only to show
that nothing per turn sits in front of them.

## A serializer is the strictest reader of metadata

The machine description's stage 4 (2026-11-25, record
[`history/machine_description_stage4_2026_11_25.md`](history/machine_description_stage4_2026_11_25.md))
derived the TOML snapshot's schema from the element metadata, as the design
said it would, and found at once what no earlier consumer had needed:
`ParamMeta` records a default, a unit, a meaning and alternatives, and no
type. A writer can print any value; a reader must know whether `"center"`
comes back as a `Symbol` or a `String`, whether `[0.0, 0.0]` is a tuple or a
vector, whether `0` is the `UInt64` a stream id was, and the metadata could
not say. The codec takes the class from the default, the alternatives and
the kind's example value, and where none of the three speaks it prints a
marker form (`{ tuple = [...] }`, `{ symbol = "..." }`) that needs no hint,
so the round trip is total but the text is less readable exactly where the
metadata is thinnest (`Linear6DSpec`'s optics tuples, a schedule's unset
`stop` printed as `typemax(Int)`). The same reading surfaced run state kept
inside description objects (`MomentObserver`'s buffer and artifact handle,
which make a lattice unequal to its pristine twin once it has run) and an
identity `==` on a schedule holding a `Set`. The lesson: when a design says
"derived from the metadata", build the strictest consumer first, a round
trip that must rebuild every value, because it audits the metadata the way
help text and validators never will; and what it finds missing (here a
type, or a typed default, on every parameter) is a metadata campaign, not a
codec special case, so record it as the lead and keep the marker forms
honest rather than guessing a class. Closed 2026-11-26 as batch B of the
follow-ups (record
[`history/machine_description_param_types_2026_11_26.md`](history/machine_description_param_types_2026_11_26.md)):
the declaration went on every parameter, and the survey that preceded it
showed why it could not be inferred from the defaults -- 371 of the 681
parameters declare a real quantity through an integer default `0`.

## A new route to an old state inherits the old route's missing guards

Stage 5 of the machine description (2026-11-25, records
[`history/machine_description_stage5_2026_11_25.md`](history/machine_description_stage5_2026_11_25.md)
and [`history/audit_machine_description_2026_11_25.md`](history/audit_machine_description_2026_11_25.md))
added `with_overrides`, a second route to the placement overrides the in-place
`entry.k = v` route had written since the line layer landed, and gave the new
route the guards its docstring promised: a key on a hook or marker placement
refused, a key the kind does not declare refused. The audit that followed
walked the OLD route with the new route's guard list in hand and found both
holes there: an override on a hook placement was stored, bumped the epoch and
was read by nothing, and an undeclared key was stored, written by the
snapshot's writer and refused by its reader, a file that could not be read
back. The audit's other finding came the same way: the codec's round trip,
a new route through every schedule, compared two `AtTurns` built apart and
found their `==` was identity. The lesson is procedural: when a feature adds
a second route to a state the code already reaches, enumerate the routes to
that state before writing the new one's guards, and give every route the one
guard family (here `_reject_folded_override`, `_reject_line_placement_override`,
`_reject_hook_placement_override`, `_reject_undeclared_override`, run by the
in-place route, the derived route and the snapshot's writer and reader alike);
a guard the new route needs is a guard the old route needed all along, and
the new route's tests are the cheapest place to discover it.

A remedy is a route too, and it is read against the guards on the route it sends
the user into. API migration stage 4C moved the reference ramp's run check from the
lattice's reference to the machine's saved design references; the two-lattice
refusal kept steering users to `machine[:NAME]`, which returns a bare lattice and
so a task with no saved data, where the moved check skipped in silence (stage-4
review lead S4-1, measured: the knob stepped with no warning). The first remedy
written for it, "keep the machine's data", would have sent a two-ring machine's
proton ramp into a refusal on the electron ring's entry, because the check as
first translated compared every saved reference instead of the one the task's
lattice owns (amendment 27). Before a remedy is printed, build what it says to
build and run it through the check that printed it; and when a check loses its
subject, let the route that lost it say so once rather than pass. Second instance
(API migration stage 7, review lead U1-2, 2026-12-04): the stage-2 refusal of a
`Machine` given as a line's child kept its second remedy, "or give the machine
itself where a task takes one", after stage 7 removed `TrackingTask(machine)`; the
removal's re-walk grepped the retired spellings and the remedy spelled none of
them. A removal re-reads every remedy that names the removed route, and the pin
of a refusal's text covers its remedy, not only its subject.

## A claim at a choke point must know the holder's own id

The compile-path batch of the machine description (2026-11-26, record
[`history/machine_description_compile_path1_2026_11_26.md`](history/machine_description_compile_path1_2026_11_26.md),
unit U5) moved the stream-id claim to the flexible form `ElementSpec{kind}(params)`,
the one door every construction route passes, so a snapshot's explicit
`rng_id` is held after the reload and a reload onto another class's id warns.
The first version called `claim_rng_id!` there as the friendly constructor
does, and the registry's policy -- an explicit claim of an auto-assigned id
warns by name -- would have fired on every rebuild of every `LumpedRadSpec`
built with `rng_id = 0`: the constructor resolves the fresh stream, stores it,
and the knob resolve at compile, the numeric retyping and a derived lattice's
copy all hand the stored id back to the form, which now saw "an explicit claim
of an auto-assigned id" about the spec's own stream, loud and wrong on the
most common construction there is. The lesson: a check moved from a route to
the choke point behind every route sees the states the routes themselves
produced, so it must first answer "does the claimant already hold this?"
(`_rng_id_held_by`, explicit or auto-assigned, the forgotten window read as
the class's own) before applying a policy written for first claims. Found by
reading the friendly constructor before the testset ran, not by the gate,
which is the cheap place.

## A loop over a registry in a later file is include order in disguise

The class form of the same batch (unit U8) was first generated by a loop over
`ELEMENT_META_BY_KIND` in a file included last in `src/elements/Elements.jl`,
and the registry-derived smoke run found the aperture without one: its spec
registers from `src/elements/aperture.jl`, included from `src/Octopus.jl` after
`Elements.jl` because its runtime needs the loss record. "Derive it from one
source" is not satisfied by a loop that runs once at a time of its own
choosing; the registration (`_install_class_form!`, called where
`ELEMENT_META_BY_KIND[kind] = meta` is written) is the one place every kind
passes, whenever it passes, and the method body it points at may live
anywhere in the module since it is resolved at the call. The suite's tripwire
now derives every registered kind, so a kind registered later would fail the
suite rather than silently lack the form.

## An allocation equality between two runtime shapes is not a cost pin

Unit U6 of the same batch cached the accelerating-cavity flag at task
construction (the 416 bytes per `execute!` of audit item C-3) and first pinned
the fix as "a single-turn `execute!` allocates the same on the tuple and the
lattice spelling". It did not (17520 against 17488 bytes): a `TrackingTask`
built from a `Lattice` compiles the whole line as one runtime and the tuple
spelling compiles the elements one by one, two shapes whose per-call
bookkeeping differs by one small object for reasons unrelated to the walk the
fix removed. A cost pin must measure the quantity the fix changed on one
shape (here: the executor's text names the field and no per-call survey; the
before/after bytes of one spelling in the record), not the equality of two
shapes that were never promised equal.

## A step and its recompile fall on different sides of a window boundary

The reference ramp (batch C of the machine-description follow-ups,
2026-11-27, record `history/machine_description_reference_ramp_2026_11_27.md`)
steps the reference at the END of a turn and recompiles the line at the START
of the next. A window of 100 turns whose program steps at every boundary has
100 steps and 99 recompiles: the last step's recompile belongs to the next
window (or to nobody). The first pin expected both counts equal and read
`100 == 99`. **Why:** two events a sentence calls "the step" sit on
different sides of the window boundary, and a receipt that reports only one
of them cannot be checked against the other. **How to apply:** when an
action at the end of a turn has a consequence at the start of the next,
record both counts in the receipts (`steps` and `recompiles` here) and pin
them separately; and state in the docstring which side of the boundary each
belongs to.

## A side effect that configures the run precedes the snapshot of the run

The ramp's companion knobs (the RF phase program) are set to the first turn's
value as a window starts. Placed after the per-run receipts, the assignment
came AFTER the artifact's machine snapshot was rendered, so the snapshot
recorded the knob at the user's declared value while the run tracked with
the program's; `read_machine(out)` then refused the file by name against the
live knob. **Why:** the snapshot is "the machine as the window ran it", and
anything that configures the window must be in force before it is taken.
**How to apply:** in `_execute_tracking_task!`, a check-and-configure step
sits before `prepare_run_artifact!` (its refusals first, its assignments
last, so a refused run configures nothing); the receipts come after, and a
pin reads the configured value back out of the embedded snapshot.

## A knob-independent line does not recompile when the knob moves

The compile cache (`_runtime_entries`) ignores the knob epoch for a line
with no knob-dependent element (`_has_knob_parameters`), so the ramp's
per-turn epoch check recompiles nothing on a line of numeric matrices and
recompiles once per step on a line whose cavity is built on the reference.
A pin that expected nine recompiles on the numeric line read zero. **Why:**
the recompile is a property of the line's dependence, not of the knob's
motion. **How to apply:** measure a recompile count on a line that depends
on the knob, and pin the zero on the one that does not, as the suite's
testsets now do; a cost claim about the recompile names the line it was
measured on (4.7 ms per step on 162 entries, 55 us on four).

## A suite file is addressed through the parser, not through its indentation

The 2026-11-27 split of `test/runtests.jl` into `test/suite/` (record
`history/suite_split_2026_11_27.md`) first cut blocks with a regex over
column 0: a block from its opener to the first column-0 `end`. Measured
against a stack of column-0 openers and closers, 24 places disagreed: the
17 lane-gated testsets sit at column 0 INSIDE their `if _lane_gate(...)`,
so the `if` would have closed at the testset's `end` and the
`end # _lane_gate` line become an orphan, and several column-0 `end`s close
indented openers (`const X = let ... end`, a testset whose body is
outdented). `Meta.parseall` gives every top-level expression with its line,
the comment run above it is the only thing to add, and a parse `:error` or
`:incomplete` is loud. **Why:** indentation is a convention nobody checks,
and a cut that trusts it moves half a block and reports success. **How to
apply:** `test/suite_structure.jl` is the one reader of a suite file (the
driver's layout tripwire, `test/move_testsets.jl`, the extracted runner and
`validation/twiss_dispersion_acceptance_windows.jl` go through it); a tool
that cuts code out of a file parses the file and re-parses both results
before anything runs (the mover does). And a file that moves is grepped for
by NAME across the whole tree, scripts included, before the move is called
done: the acceptance-windows script read `test/runtests.jl` by path for its
fixture helpers, nothing in the suite runs that script, and only the grep
found it.

## A restore written against yesterday's registration misses today's side effect

The suite's U12-8 control (2026-09-07) registers a scratch element kind with
`DriftSpec` as its friendly constructor and restores afterwards every
container the registration wrote: four of them, derived from the registering
function's source so that a fifth could not join unrestored. On 2026-11-26
the registration gained a side effect that is not a container, the class
form `(::Type{DriftSpec})(template::ElementSpec)` installed by `@eval`, and
the control's restore was complete for the old registration and silent
about the new one: every `DriftSpec(template)` after that block derived a
`u12_8_probe`. Nothing failed, because in the single-file suite every
consumer of the drift's class form happened to run before the control; the
2026-11-27 split put the structural sweeps first and the next gate's fast
lane was red 231 rows in (`history/suite_split_2026_11_27.md`, section 2).
**Why:** a restore enumerates the effects it knows; a side effect added to
the registration later is outside the enumeration, and a method is not a
container. **How to apply:** when a registration or constructor gains a
side effect, grep `test/` for every call that registers and restores it in
the same commit and extend each restore (here `_install_class_form!` of the
displaced meta); write the control that checks the restore from OUTSIDE the
block (an `@eval`ed method is a world-age matter inside it); and treat a
reorder of the suite -- a split, an `only=` run -- as the instrument that
finds such leaks, which is one more reason for testsets that do not depend
on their order.

## A derived number typed into a spec puts the object it came from into the spec's snapshot

`GaussianStrongBeamSpec` takes `kbb` and `klum` as inputs, and both are
derived from the TRACKED beam -- its charge, reference and population, and
for `klum` its macroparticle count -- with the strong bunch. In a script
that is invisible: two lines beside the constructor compute them from the
same `input` block. Written to a machine snapshot (2026-11-27, the
weak-strong example from a machine description), the element carries a weak
beam and a run size into a file whose rule is that it holds the machine
alone (R1 of `design/machine_description_followups.md`). The first draft
worked around it by rebuilding the kernel through the flexible spec form,
which also revived the retired thin-kernel spelling, and the owner refused
both the same day (`history/weak_strong_machine_description_example_2026_11_27.md`,
"Revisions"). **Why:** a spec parameter is whatever its constructor accepts;
a number that depends on another object is a dependency the file cannot
express, so it either binds the file to that object or is retyped by every
reader and checked. **How to apply:** when a spec takes a parameter that a
run object determines, derive it at compile from that object (the
strong-strong kick scale, R5, is the precedent) and keep the explicit
spelling as a deprecate-and-keep override; until then a reader holds the
run to the file by a refusal that names the remedy, never by scaling
silently; and a workaround that needs the flexible spec form to reconstruct
a kind no constructor offers is the signal that the kind is retired or the
parameter is misplaced. (The strong beam's derivation landed the same
night as S8 of `design/strong_beam_element.md`: the physics form `charge`,
`npart`, the compile keyed on the tracked beam, the `:strong_beam_scale`
receipt; the stopgap refusal lived for one commit.)

## A parameter exclusive with the example's spelling is undecidable to the effectiveness contract until it gets a move of its own

The strong beam's physics form (`charge`, `npart`; S8, 2026-11-27) is
exclusive with the explicit `kbb`/`klum` its registry examples spell, so
the element parameter effectiveness contract's generic move -- one key added
beside the example's -- was refused by the constructor for all four new
parameters, and they landed in the contract's rejected bucket. The first
gate caught it at the ratchet (36 against the bound of 32), after every
targeted check had passed: the contract itself had reported "passed" with
the four under "undecided and NOT verified", a line in a long message.
**Why:** the contract decides a parameter by perturbing the example; a
parameter the example cannot hold beside its own spelling needs the probe
re-spelled, and the contract has a table for exactly that
(`_perturb_coupled_overrides`: the thin beam's inert third components, form
2 of the optics point), which a new exclusive spelling must join. **How to
apply:** when a kind gains a parameter that is an alternative spelling of
something its example already has, add the coupled move in the same batch
(withdraw the example's spelling with `nothing`, give the new one, move it),
give the probe whatever the new spelling needs to compile
(`_STRONG_BEAM_PROBE_FACTORS` for a scale derived from a beam), and read the
contract's `rejected` metric against the suite's ratchet BEFORE the gate: the
ratchet is the tripwire, and it fires in the gate's second hour.

## Two families each consistent with themselves are one decision not taken

The 2026-10-18 audit found the soft-Gaussian's luminosity dividing by the
full macroparticle count while its kick renormalized to the survivors (F-8)
and made the luminosity follow the kick; PIC followed the other rule, a dead
particle taking its charge with it, and the suite pinned the two families
apart ("the two semantics must stay distinguishable"). Each family was
consistent with itself, and the framework held two meanings of a lost
macroparticle for six weeks without anyone asking which one it meant. The
weak-strong element's derived luminosity scale (S8, 2026-11-27) had to pick
one, the question reached the owner as a todo row, and the ruling of
2026-11-28 made the physical one the framework's
(`history/strong_strong_loss_convention_2026_11_28.md`). **Why:** aligning a
quantity with its neighbour inside one family is a local repair; a physical
convention is a framework-wide decision, and a pin that keeps two
conventions distinguishable records the absence of that decision as if it
were one. **How to apply:** when a fix aligns one quantity with another
inside a family, grep every other family for the same quantity; if the
conventions differ, open a todo row for the owner's decision instead of
pinning the difference, and until the ruling state at both sites which
convention each follows and why.

## A leftover tripwire compares against what is already there

The examples testset lists `result/<seed>/` before it runs the examples,
removes the files each run declared on its `artifact = ` line, and fails on
anything new that remains. On 2026-11-28 CI run 502 failed on the
machine-description example's snapshot file, declared on a `snapshot = ` line
the cleanup did not read; the full gate on this machine had passed twice,
because the same file already sat in `result/123456789/` from the day's
manual runs and so was in the listing taken before. The strong-strong
example's snapshot had passed the same tripwire since 2026-11-25 for another
accident: an earlier testset writes it first. **Why:** a check that compares
against a prior state is only as strong as that state is clean; a developer
who runs the example by hand before the suite, or a testset that runs it
earlier, hands the tripwire the very file it should catch, and a green that
depends on what was already there is the vacuous pass AGENTS.md names.
**How to apply:** before the gate that precedes a push carrying a new or
changed example, clear `result/<seed>/` of that example's outputs (or move
the directory aside) so the examples testset meets CI's empty tree; when an
example writes any file beside its artifact, declare it on the line the
testset reads (`machine snapshot = <path>` since this fix); and when a
tripwire passes locally and fails on CI, ask first what state the local tree
carried that CI's did not.

## A package image replaced under a running process breaks its unwinder, silently

The intermittent signal 11 of CI and of F-244 (record
`history/ci_segfault_root_cause_2026_11_28.md`) was the suite's own
precompile probe: `Base.compilecache(Octopus)` in a child with the test
process's binary, flags and project wrote the cache file name the test process
had loaded its image from, and renamed a new build over it. Julia 1.12's
package images carry no `.eh_frame_hdr` and only JIT code is registered with
libunwind, so libunwind 1.8.1 looks up a package image's `.eh_frame` by
re-opening the image FILE by path, on every lookup, with every signal
blocked. Two builds of one source are not laid out alike, so every later
backtrace through Octopus code walked the old image's bytes at the new
build's offset: 398 of 400 lookups right before the rebuild, 0 after. Most
walks returned garbage; one that met unmapped memory could not be delivered to
Julia's handler, and the kernel killed the process with no banner, at whatever
testset threw next. Open from August to November across three Julia
versions, it was suspected of HDF5 finalizers, a runtime regression, GPU
state, compiled caches and leftover files, because nothing about it printed.

**Why:** a process's compiled code is not only in its memory; its unwinder
reads it back from the disk by name, so a file a running process loaded is
part of that process's state, and a process that rewrites it, a child or a
neighbour, corrupts the parent without touching it.

**How to apply:** a probe or child that compiles (`Base.compilecache`,
`Pkg.precompile`, a load that finds its cache stale) gets a `DEPOT_PATH[1]`
of its own (the probe's fix: a `mktempdir()` ahead of the parent's depots);
the driver's last testset pins every image the test process mapped by inode
and size, not mtime, since loading `touch`es a `.ji`; and a death that prints
no Julia banner is read from the core before it is re-run: `p $_siginfo`, the
faulting thread's `sighold` (`eu-readelf -n`), and gdb's `(deleted)` and
"not at the expected address" warnings, which named this one in its first
capture.

## A rare fault is reproduced by many isolated copies, each with a depot of its own

The 2026-11-28 capture ran 20 CI-like full suites at once on the 128-thread
box, each pinned to two cores, and caught the 1-in-160 death twice about two
hours in. Four traps cost time first, two of them a relaunch. An empty entry in
`JULIA_DEPOT_PATH` expands to the bundled depots WITHOUT the user depot, so
`"<slot>:"` installed 143 packages and a registry per slot: write
`"<slot>:$HOME/.julia:"`. Worktrees at different paths all contend for one
cache-file name per package, so twenty slots recompiled over one another,
exactly the hazard the rule above forbids: give each slot its own first depot.
`Pkg.test` hands `julia_args` such as a `-L` preload to its precompile
workers, where defining a module in `Main` fails incremental compilation:
guard the preload with `ccall(:jl_generating_output, Cint, ()) == 0`. And
`pkill -f <pattern>` matches the shell that runs it, so a stop command that
names its own pattern kills itself halfway (exit 144): put it in a script, or
write the pattern so it cannot match itself (`farm_dead[l]ine`). Two
measurement facts made the capture readable: child stdout through a pipe (the
CI runner's case) survives a crash while stdout to a file is block-buffered
and lost, and an allocation-free watchdog was needed beside the suite's
`@allocated` pins, which read a process-wide counter.

The CI core report the capture left behind (`.github/ci_core_report.sh`) runs
only after a failed test step, so no green run executes it. Its first test on
a farm core counted three annotations of plausible size; read line by line on
both cores before the push, the fault annotation held frame #0 alone, because
gdb prints the faulting frame once when it loads a core and the script took
that line for the backtrace (fixed in `5a13035`). A failure-path instrument is
read on a real failure, each line against the claim it makes, before it ships.

## Saved data has a persistence consumer of its own

The owner reopened the machine-description restrictions on 2026-11-29 after
the weak-strong example had to reconstruct its IP point from flattened map
fields. The new requirement is broader than an optics field: users choose
named data to save, including beam initialization keywords, calculations
that no longer match the lattice and other future structured values. Writing
and reading are legitimate consumers; attached data need not be tracking
configuration. Keep it separate from element parameters, preserve its type
and content, and never interpret saving as a claim of physical validity.
The implementation keeps these values in `Machine.data`; the weak-strong
example now reads its saved optics and ordinary beam keyword tuple directly.
Its initialization regression reproduces the original beam arrays exactly.
The design is `design/machine_description_composition.md`; the controls,
measurements and limits are in
[`history/audit_machine_description_composition_2026_11_29.md`](history/audit_machine_description_composition_2026_11_29.md).

Preserving a numeric field is different from reconstructing a record at the
reader's arithmetic precision. A valid 256-bit coupled-optics record failed
to load in a 128-bit scope because its normalization check rounded a small
nonzero determinant to zero. The scalar decoder also inherited the reader's
rounding mode. The saved-data boundary now parses with explicit nearest
rounding and reconstructs optics in task-local scopes at saved precision,
retaining the original fields. Controls failed on both mechanisms before
the fixes; concurrent-read tests check each task's settings afterward.

Retained structure introduces a second lifetime: the authored hierarchy can
change after a task has admitted its leaf tuple. Keeping leaf override
dictionaries live preserves ordinary magnet edits, but adding parent
assembly state or replacing a retained line's entries cannot change that
tuple's shape. Controls showed the old and rebuilt tasks tracking different
maps. The existing task now refuses those changes on a compile-cache miss
and asks for a rebuild. The check stays outside warm tracking; physical
assemblies that were already present keep their existing recompile route.

Seven PIC timing repeats initially suggested a 30% regression in this
campaign, although the coordinates and luminosity were unchanged. Balanced
old/new/new/old source runs with 21 repeats each gave pooled medians of
6.85/6.48 ms and did not reproduce a consistent slowdown. The original
5.6/7.3 ms medians remain in the record beside the follow-up controls. Keep
the reference source, unchanged driver and raw repeats with a performance
claim; overlapping ranges alone do not explain a suspicious median.

An example that runs can still overstate its catalogue. This campaign's
first full gate caught three name/declaration mismatches after both scripts
had run successfully. The existing catalogue tripwire was the regression
control: remove an unsupported type claim, show an artifact constructor
explicitly, and name the saved optics type where the script explains its
input. The correction and replacement gate live in
[`history/audit_machine_description_composition_gate_followup_2026_11_29.md`](history/audit_machine_description_composition_gate_followup_2026_11_29.md);
the first failed gate remains intact.

## A source translator needs an independent instrument at each boundary

The MAD-X campaign of 2026-11-29 found differences that an element-name
table cannot express. MAD-X powers associate left (`2^3^2 = 64`), its
`DEGRAD` is 180/pi, and BEAM commands snapshot a reference with their own
species and energy-key precedence. The source evaluator, native field
consumer and emitted Julia each need a witness. A parsed expression that
prints plausibly is not evidence that the exported lattice has the same
live relationship. The expression oracle is regenerated independently from
MAD-X; the native round trip checks both the original and retuned value.

The validation instrument also has a state boundary. A fresh Julia module
still shares Octopus's global knobs, so a generated file with missing knob
declarations can appear self-contained while the source translator's knobs
remain registered. Remove its private knobs and hide the copied source
inputs before loading the emitted script. Survey coverage comes from the
independent engine's explicit occurrences, not the converter's element
dictionary; otherwise a completely dropped element can disappear from both
sides of the check. Keep deliberate sign and normalization defects beside
the green comparisons.

Two supplied pre-match HSR scenarios have hyperbolic transverse spectra.
PTC can print finite beta columns there; those columns are not stable
periodic optics. Octopus's `physical.tunes` requires a complete normal-mode
frame and is empty on those inputs, while its mode clusters retain the
surviving stable pair. The first classifier incorrectly used the former as
an inventory of the latter. The corrected check compares the spectrum and
resolved cluster modes and requires the whole-frame optics to be
unavailable. A third HSR case has only an initial-value Twiss reference;
transport agreement must not be called a periodic-orbit result.

## Exercise the public API at the machine's actual size

The same campaign's explicit per-element validation loop ran a full ESR
map, while the public `TrackingTask` probe did not return before a 420 s
timeout and allocated about 1.18 billion objects. Generated bookkeeping
walkers and captured machine-sized tuples caused compiler work before the
particle kernel was reached. A branch returning a host loop from inside a
generated method still instantiates the giant tuple expression. The large
tuple must dispatch around that generated method, and inference barriers
must also cover the closures that admit it. The bounded execution route
keeps the small-line fused route and verifies particle contexts, stochastic
streams, intermediate precision, loss attribution and physical assembly
entrance/exit maps. The design is
[`large_lattice_execution.md`](design/large_lattice_execution.md).

Device availability has an execution boundary too. The filesystem sandbox
hid the host's NVIDIA device nodes; an approved host process saw the RTX
4500 Ada and ran the required CPU/CUDA checks. Report `CUDA.functional()`
and the device from the process that ran the check. A negative sandbox
probe does not establish that a GPU is absent from the machine.

The follow-up on 2026-11-30 found that homogeneous drift probes were too
kind to the compiler. An eight-runtime tuple cycle exposed quadratic
boxing in ordinary guard, constructor and common-type scans: each allocated
94.45 MB at 1,024 entries, and compiling the line paid three scans.
Indexed inference-erased walks reduced each to 196,672 B, but the constructor
needed an explicit noinline boundary too: the optimizer otherwise
inlined the erased walk back into its concrete tuple. Allocation scaling,
not a short wall-clock sample, was the discriminating check. Initial bind
maps and their source-side tuple walk needed the same treatment; a zero
source-cavity count could not justify skipping the runtime census, which
exists to reject a runtime-only cavity. The final public input paths and
remaining initial preparation cost are in
[`audit_madx_runtime_2026_11_30.md`](history/audit_madx_runtime_2026_11_30.md).

Batching also changes when coordinates are stored. A return-type proof
prevents narrowing but says nothing about shared callable state or aliased
storage. The runtime review's counter callable changed its serial results
under element-major execution; shared x/px arrays and repeated-index views
did too. Positive native eligibility, checked through actual wrapper values,
injective strided storage and pairwise nonaliasing admit batching. Other
accepted inputs keep the original scalar fold. Cache the return-type proof
by type; a wrapper's eligibility can depend on its actual inner value.
Keep the failing controls and the rejected finite-Union witness together.

### A registry addition changes the existing sweep's outer tests

The MAD-X campaign's 2026-11-30 gate passed the parameter-effectiveness
contract with 608 checked parameters and zero ignored fields, then failed
its suite wrapper's old unperturbable ceiling: 38 instead of 35. The three
additions were single-method declarations; the same five nonmethod holes
remained. A second unchanged wrapper required 29 derivative successes while
the new examples produced 43, with no disagreements and the same five
documented exceptions. Both failures were reproduced before correction.

Read the global registry consumers and their outer test assertions when
adding a kind. Derive declaration names from registry schemas and pin
nonmethod holes by name and reason. Derive the expected derivative population
from examples, then compare actual verified names and exercise lost-name and
equal-count wrong-name controls. This preserves old coverage as kinds grow.
The corrected blocks passed 106 and 33 assertions; the ten-block neighbour
checkpoint passed 1815 assertions with one existing explicit line-construction
skip. No physics tolerance, contract acceptance or exception bucket changed.
The indexed U8 registry-tripwire report records the executing evidence.

### Struct-like reflection includes indefinite structural aliases

The 2026-11-30 MAD-X gate completed its legacy checks and all 22 CUDA
validation scripts, then the observer suite's module-wide hook discovery
errored on the private long-tuple dispatch alias. Julia reports such a
Tuple type as struct-like, while fieldnames requires a definite field count.
The runtime was not the failing consumer. A local test predicate now
distinguishes Tuple/NamedTuple aliases from nominal hook-entry structs and
uses hasfield only on the latter. Concreteness is not the distinction:
LineObserverEntry and LineActionEntry are valid UnionAll declarations.

Five structural-alias counterexamples and registry-derived parametric
positives preserve that boundary. The corrected scheduled-hook block
passed 41 assertions and its strong-strong sibling passed 5. The independent
source/test census found no second arbitrary module-binding fieldnames scan;
the other field sweeps start from AbstractTrackOp descendants. Run the
unchanged reflection consumers when introducing a private type alias:
area-only checkpoints and a passing core do not execute them. U9 preserves
the red exception and scoped green evidence; the combined full gate retains
its separate authority.

## Removing duplicate storage can remove a precision boundary

The 2026-11-30 API design review found that `Beam` stores both a Float64
numeric `ReferenceParticle` and `BeamParams{T}` converted to the coordinate
type. Replacing a read of the latter with the former changes more than
ownership: Float32 rounds 275e9 to 275000000512.0 before the existing solver
arithmetic. Preserve each consumer's conversion and association when removing
the duplicate; a precision-policy change needs its own evidence. The first
probe at 1e10 showed no difference because that value is exactly representable.
The [review](history/audit_api_reference_and_task_design_2026_11_30.md) records
that control and the nonrepresentable witness. Implementation remains pending.

The same review separated two meanings of reference update. Eliminating
per-turn knob recompilation can preserve the existing flat-turn model;
moving its coordinate scaling to an RF location generally changes downstream
maps and timing. An API campaign must establish equivalence before treating
the latter as a refactor. The
[staged design](design/api_reference_and_task_interfaces.md) preserves that
boundary and requires numerical and performance baselines before code changes.

## A typed beam does not make a typed solver

The API migration's stage-0 instrument (2026-12-01) initially labelled a
fixture Float32 because its Beam and line were Float32, while its untyped
Gaussian solver remained Float64. Tracking and repeated/split controls passed;
the artifact refused to snapshot the mixed solver/lattice description and
warned that its machine digest was absent. The fixture now chooses the solver's
type explicitly and records actual runtime receipts. A precision claim names
every arithmetic consumer, not only the input arrays. The mixed-precision
smoke remains recorded as such rather than being relabelled or discarded;
the [stage-0 record](history/audit_api_migration_stage0_2026_12_01.md) carries
the instrument corrections and resulting measurements.

## Bulk evidence is regenerable; the repository keeps the manifest

Stage 0 of the API migration (2026-12-01) first committed 212 evidence files,
41 MB of them binary run archives of coordinate bytes, because the rule "the
numbers behind a claim land with the claim" was applied without a size
judgement; the largest earlier evidence directory was 8 MB, and a binary
archive stays in the history forever. The owner's ruling the same day: the
archives are campaign data, not Octopus. The frozen revision plus the
committed drivers regenerate them (the review's phase 2 reproduced the
archived digests bit for bit), so they live in the git-ignored
`result/evidence_store/`, verified by the committed per-member manifest, and
the repository keeps the record, the manifest, the summaries and the small
receipts. **How to apply:** before committing an evidence directory, list its
size by group; anything large and regenerable goes to the store with a
manifest beside the record; a reader verifies the store against the manifest
before trusting an archive, and a record that cites an archive says where it
lives.

## A per-turn hook is priced per turn, and a route with nothing to do takes the plain path

The reference ramp's prepared route (API migration stage 6, 2026-12-02;
`docs/theory/reference_ramp.md`, status block) replaced a per-step recompile
of the whole line (63 us per step on the 4-entry F16 ring, 4.25 ms on the
162-entry FODO line, `validation/reference_ramp.jl`) by a per-turn rebuild of
the cavity's nominal from the program's record. The first measurement showed
the step overhead gone and the FLAT per-turn cost of the 4-entry ring
doubled, 2.5 to 5.2 us per turn: the record was built through
`_reference_derive`, whose operator table is a dynamic call per operation,
and it was built on every turn of every ramped line, the knob-independent
`boundary` line included. Writing the same formulas on numbers (the suite
pins the record against the outer constructor under the four energy keys,
field for field) and entering the fold only where a cavity was actually
rewrapped brought the ring to 1.7 us per turn stepping and flat alike. Two
rules came out of it: a hook that runs every turn is priced per turn, not per
step, so its inputs are built with the cheapest exact arithmetic and pinned
bitwise against the general one; and a route is entered only where it has
work -- a prepared route with zero prepared elements is the plain hook.

The same stage measured a prologue the recompile route pays: the window's
compile runs before the ramp's run check, and the check sets the companion
knobs to their first-turn values, so a companion knob that was elsewhere
costs that route one more recompile at turn 0 (`steps = 6, recompiles = 7`
against `6, 6` when the knob starts on the program; the prepared route reads
its epoch after the check and counts 0). Kept as it was and pinned
(`test/suite/reference_preparation.jl`, "a ramp whose only reference
consumers are prepared cavities ..."): what a compile reads should be set
before the compile, and a count that includes a prologue should say so.

## A census is a snapshot of one tree; the edits it drives must land on that tree

API migration stage 7 (2026-12-03) built its `sigma` round-trip table from a static census of every call
site, then edited the test suite for another item (the Machine-taking task forms) before the table drove the
mover. The census had been taken forty minutes earlier; the test edits added eighteen net lines to
`test/suite/legacy.jl` above most of the sites, and the mover, addressing calls by `file:line`, found no
`sigma` keyword at 109 of them (and, once it searched forward for nested calls, would have claimed the wrong
ones). Nothing was moved: the dry run is what showed it, and its skip count was the tripwire. The census was
retaken on the tree as it stood and the table rebuilt before the apply.

How to apply: a table that names lines is valid for the tree it was computed on and no other; re-derive it
after any edit of the files it names, however unrelated, and make the mover refuse (not guess) when a line
holds no call of the expected shape. Keep the dry run between the table and the apply, and read its skip
count as a verdict on the table, not on the sites.

## A warning hook sees callers of the public spelling, not probes of the mechanism beneath it

Stage 7 removed four deprecated task spellings after three caller censuses (static text, run-time warning
records, the examples' and drivers' warning scans) agreed that only the tripwire and the compatibility
testset called them. The removal's green run over every testset the censuses had named then failed one
more: a stage-3 testset asserting that `_element_tuple(machine)` equals the lattice's tuple, a probe of the
internal acceptance one level below the warning, which no census could see because it never produced a
warning. The probe was rewritten to the refusal (red under the re-injected forwarding, green on the tree).

How to apply: when a deprecation is removed, the warning-based censuses find the public callers; the probes
of the mechanism underneath are found by running every testset the censuses named and reading the failures,
so that run is part of the method, not a confirmation of it. Grep the internal helper's name across
`test/` as well as the public spelling's.

## A frame inside an extracted block names the block, not the line

The stage-7 run-time `sigma` census logged each construction's site from the stack, intending to join the
records to the static table by `file:line`. Under `test/run_extracted_testsets.jl` a block is evaluated as
one top-level thunk from the pseudo-file `<file>[<title>]`, and every frame of its body carries the body's
first statement's line, so the records named the testset and nothing finer; a mapping by statement range
attached nothing. The merge was re-keyed by block: one unvalued site in a block takes every record of its
type; several take them only when the records agree on one `(beta, sigma)` pair per type, and otherwise stay
unvalued and say so.

How to apply: when a hook attributes run-time facts to source sites under the extracted runner, key by the
block title and treat the line as noise; where finer attribution matters, record it from the call itself (a
keyword the hook can read, or a value the site alone produces) rather than from the stack.

## A mover's report is derived from the edits it made, not from the decisions it took

Stage 7's `sigma` mover decided per census statement and reported one line per decision; its first
application also rewrote a call the report never named, a `sigma`-beside-`emit` refusal probe that fell
between one statement's census line and the next because rows of the untouched class were no boundary, and
the result (`emit = ..., emit = ...`) would not even have parsed. The dry run was clean by construction, since
it printed the decisions. The discrepancy showed in the kept list, which lacked a row the table held; the
plain-copy backup taken before the apply made the undo a file copy.

How to apply: let a rewriting tool report every edit from the edit list itself (file, line, old text, new
text), never from the plan that produced it; bound a statement by every census line of the file, the
untouched classes included; take a copy of each file before applying, outside git, so an undo needs no
history command; and diff the first and second application against each other when a tool is corrected
mid-batch, so the record can say the two differ in the one repaired site alone.

## A refusal check followed by a per-rank write needs a collective between them

Stage 7A of the API migration (2026-12-03) made the preservation instrument's environment file a record a used
`out=` refuses (the stage-0 review's R1-4): `record_stems` lists `environment_rank<r>` for every rank, `main()`
refuses when any listed file exists and then writes this rank's environment file. Shown red and green in one
process (two runs into one directory, the second refused by name) and committed. The first MPI arm of 7B
(2026-12-04) refused all five launches within thirty seconds: under a launcher the first rank through the check
writes its environment file at once, and a sibling rank reaching the check a moment later finds a record "this
run would write" already there. Stage 0's stems were the case records, written minutes after the check, so the
same check had never raced; the single-process control could not race either, because a race between ranks needs
ranks. The fix is one collective, `barrier()`, between the check and the write, so every rank's refusal completes
before any rank writes (`validation/api_migration_preservation.jl`, `main()`).

How to apply: a check that reads a shared directory and is followed by a write into it is rank-sensitive the
moment the write comes soon after the check; put a collective between them, and run the MPI arm before calling
a divided-run surface verified, because it is the only control that can see a rank race (the stage-7 record,
"7B", rows 6-10).

## A grep for spellings misses a helper that embodies the retired rule

Stage 7 of the API migration (2026-12-03) removed the task spellings that selected a machine's lattice by its
count, re-walked stages 1-6 by grepping every retired spelling (341 textual hits, each classified) and found
no live call. The stage's review (2026-12-04, lead U1-1) found what the grep could not: a helper,
`_description_boundaries(::Machine)`, that selected the lattice by count through `_machine_only_lattice(machine,
"task admission")`, left alive under the label of an admission that no longer admitted a machine, dead on the
task path since the refusal moved ahead of it and answering a direct call by the retired rule. Its text held no
retired spelling, so no grep for spellings could see it; a `::Machine` method listing (34 hits in `src/`) read
against the design's rule did (the review's U1 unit). The 7D correction batch removed it, pinned the generic
fallback (`which(_description_boundaries, Tuple{Machine})` is the `::Any` method) beside the refusal testset,
and the re-walk table gained a class, `helper-rule`, for a hit found by reading the methods rather than the
spellings.

How to apply: when a rule is retired (a selection by count, an implicit default, a forwarding), the re-walk
greps the spellings AND lists every method dispatching on the type the rule took (`grep -rn "::Machine" src/`),
reading each against the rule; a helper whose consumer string names the retired route ("task admission") is
the tell. A remedy string is part of the same walk: the stage-2 child refusal still sent a user to "give the
machine itself where a task takes one", a route stage 7 had just refused (lead U1-2; the "remedy is a route"
lesson above).

## A cancelled Julia process runs `atexit` hooks, not `finally` blocks

Measured 2026-12-05 on Julia 1.12.4 ([`history/owner_decisions_2026_12_05.md`](history/owner_decisions_2026_12_05.md),
section 5.4): under SIGTERM, which `kill`, `timeout`, SLURM's `scancel` and its wall-time
limit send first, Julia prints "signal 15: Terminated", runs the `atexit` hooks and exits
without unwinding the stack, so no `finally` block runs; under SIGKILL nothing runs. The run
artifact releases its sidecar lock in a `finally`, so every cancelled job had left its lock
behind and the next run on that path was refused, a cost that looked like a locking defect
and was a cleanup placed where a cancellation never reaches.

**How to apply:** cleanup that must survive a cancellation (a lock, a temporary file, a
cursor) registers an `atexit` hook as well as its `finally`; nothing survives SIGKILL, so a
resource a dead process can leave behind also needs a liveness test (pid and start time on
the same host, a heartbeat across hosts). The measurement was taken with the process idle in
`sleep`: before relying on the hook, measure the busy states too (a CPU turn in progress, a
CUDA kernel, an MPI wait).

## A file run alone is an order the suite never had

The parallel gate's stage 1 (2026-12-05, record
[`history/parallel_gate_stage1_2026_12_05.md`](history/parallel_gate_stage1_2026_12_05.md))
runs each suite file as a worker of its own, so `legacy.jl` ran for the first time without
`core.jl` in front of it. Its first full run stopped at a stream-id pin that took "the counter
plus 100" as an id nobody holds: after `core.jl`'s claims the counter sat above every literal id
the suite claims, alone it sat lower, and plus 100 landed on one an earlier testset of the same
file claims. The 2026-10-16 lesson above ("A 'fresh id above the counter' is a hand-copy of the
counter's semantics") had moved five sites to `_unheld_rng_id`; this was a sixth, green in every
order the suite had run in. **Why:** a pin that reads process-wide state (a counter, a registry,
a cache) reads what the code before it left, and a split moves that code into another process.
**How to apply:** when a split changes what runs before a file, run the file alone with
`keep_going=true` before the gate, so one pass names every such pin (here it named this one and
nothing else); fix each to ask for what it needs rather than to compute it from where the
process happens to be.

## `Base.julia_cmd()` is not the test process's command line

`Base.julia_cmd()` rebuilds the flags it knows from `Base.JLOptions()` (bounds checks,
deprecation warnings, debug level, image, CPU target, coverage), and not `--warn-overwrite`,
which `Pkg.test` sets, nor the thread layout (measured on Julia 1.12.4, `base/util.jl`). A child
built from it alone is a different run of the suite: one without the overwrite warnings, on one
thread. The parallel gate's workers add both, and each records every integer field of its
`JLOptions` with its threads, load and depot paths, project and working directory, which the
parent holds equal to its own. **How to apply:** a child that must BE the test process again
adds `--warn-overwrite` and `--threads` to `julia_cmd()` and proves the match by recording its
settings for the parent to compare; a child that is only a script under the gate's flags
(the examples, the CUDA arm) says which flags it takes.

## A wrapper around top-level code is a scope

The parallel gate's first worker (stage 1, 2026-12-05, record
[`history/parallel_gate_stage1_2026_12_05.md`](history/parallel_gate_stage1_2026_12_05.md),
section 2b) recorded each top-level unit's outcome by evaluating it inside a `try` inside a call
argument. In a file, a top-level `if` or `begin` block has no scope of its own; inside a `try`
it has a soft local one, so an assignment to a global became a new local (Julia warns, and the
suite reads warnings as noise), a function the block defined became a closure, and a `const`
became a syntax error. The independent review built a suite that is red in order and green in
the worker; `legacy.jl`'s CUDA block already ran its helpers as closures, green only because
every use sat inside the block. Every run of the gate had been green. **Why:** recording an
outcome by wrapping the code that produces it changes the code. **How to apply:** record
around top-level code with separate top-level statements (`Expr(:toplevel, before, code,
after)` from a `mapexpr`), catch its failure outside (around `include`), and wrap only what is
already its own scope (here each `@testset` call); test the wrapper with the forms it could
change (a global assigned in a block, a definition and a `const` used after it, a `return`).

## Exactly once is a property of what the parser can see

The parallel gate holds every testset to running exactly once, and the parser sees top-level
expressions, not testsets: three of the suite's units hold several (a lane-gated block of
`madx_ptc.jl` with eight, an `if CUDA_TESTS_ACTIVE` block of `legacy.jl` with sixteen, a loop of
two), and a testset inside a block may run zero times (no device) or several (a loop). A rule
stated per testset would have been false on CI and on every loop. **How to apply:** state the
rule over the units the parser enumerates (each reported once, by its own worker, and each file's
count of top-level expressions evaluated), count a unit's inner testsets into it, and compare
two runs' printed rows one for one for what the units hide; the first small parallel run, whose
rows did not all match a unit, is what showed the gap.

## A merged log interleaves its streams

The equivalence comparator's first version took the line after each "Test Summary:" header as
the row. A gate log holds stdout and stderr in one file; stdout is block-buffered and stderr is
not, so a line written to stderr while a summary block was open lands between the header and its
row. The sequential log of 2026-12-05 held two (a logged `[ Info:` line, a Julia 1.12 world-age
warning): the comparator missed both rows and named two equivalent runs different, while the
three parallel logs held none. **How to apply:** a reader of a merged log keys on the content it
wants (here the header's column, counts after it, before the next header), never on line
adjacency; and an instrument's first disagreement is checked against the raw log before it is
read as a finding about the runs.

## A census of deprecated spellings that reads one table misses the one that warns by hand

The API cleanup (2026-12-05, record [`history/api_cleanup_2026_12_05.md`](history/api_cleanup_2026_12_05.md))
was asked to remove "every replaced spelling", and the owner's list was the deprecation table's seven
entries and the four `Base.depwarn` calls. The integration's grep of `src/` for the word `deprecat` found an
eighth: the `Beam` keyword `seed`, which warned "deprecated" through a bare `@warn` in `_resolve_rng` and so
was in neither list. The decision's rule removed it too. **How to apply:** a census of deprecated spellings
greps the word and the warning sites, not only the registry built to hold them; a spelling a later author
deprecated by hand is invisible to the table, and the same census also turned up a path the comments call
deprecated and the docstring calls a convenience (the explicit `rng`, an owner question).

## Units removing spellings in parallel decide the stored form each their own way

The same batch removed spellings in four worktree units, and each met the same question underneath its
keyword: what happens to the STORED form an older snapshot, a raw spec or an override still carries. Unit U3
refused the cavities' `beta0` on every route, old snapshots included; units U1 and U4 kept the radiation
`sigma` and the strong beam's `mean` and `hvoffset` readable wherever a spec stores them, so old snapshots
load, and with them the assignment and override routes, where the stored keys still act as new input. Each
answer was defensible; together they are two rules for one question, and only the neighbour review, reading
all four, saw it (leads R1-5, R2-2). **How to apply:** when a fan-out removes or changes several spellings,
the coordinator decides the stored-form rule (snapshot, flexible form, overrides) once, before the units
start, and writes it into every brief; a question the decision record does not answer goes to the owner at
the interview, not to each unit separately.

## A removed check takes its side effects with it

Decision 4 removed the thin cavities' `beta0`/`gamma0` pair check, and the batch kept the one value check
the decision named, `gamma0 >= 1`. The removed check had also refused, as a side effect, a reference at rest
(`beta0 = 0` gave a NaN residual) and a non-finite energy; without it `ThinRFCavitySpec(f; voltage, e0 = mc2,
mc2)` compiled to an infinite strength and tracked every particle to NaN (review lead R2-3). **How to
apply:** before deleting a consistency check, list the inputs it refused (run it on the edge values: zero,
one, infinity, NaN, overflow), and give each one that is still wrong a refusal of its own; the decision's
statement of what stays is the minimum, not an inventory.

## A pin re-pointed off a removed spelling can lose the path it was written for

The backend-tag `track!` was the one public spelling that launched a strong beam's CUDA kernel with `turns =
3` in one launch. A pin from 2026-08 ("CUDA last_luminosity is the final turn's value") existed to catch an
accumulation inside that in-kernel turn loop; when the spelling was removed, the pin moved to the keyword
route, which walks a bare strong beam one turn per launch, and the pin could no longer fail for its defect
(review lead R1-13). **How to apply:** when a removal moves a test to the replacement spelling, re-read what
the test was written to catch and check that the replacement reaches the same code path; if it does not,
point the test at the internal route that does, as the radiation testset beside it already did.

## `@testset` starts its body from the task's seed, not from the RNG's state

The parallel gate's stage 2 (2026-12-05, record
[`history/parallel_gate_stage2_2026_12_05.md`](history/parallel_gate_stage2_2026_12_05.md))
brackets every testset unit with a save and a restore of the process-wide RNG state (audit lead
U33-5). Its first version saved `copy(Random.default_rng())` alone, and its own red case showed
it was not enough: `@testset` copies the task's seed (`Random.get_tls_seed()`) into the default
RNG at entry and restores both at exit (Test.jl, Julia 1.12.4; measured: three testsets around a
`rand(10)` drew the same first number). So draws between testsets change nothing, and a
`Random.seed!` outside any testset reseeds every testset after it. **How to apply:** a guard
around test code that must leave the RNG as it found it saves and restores what `@testset` does,
the default RNG and the task's seed (with Octopus's global seed and method); and a red case for
such a guard draws or reseeds OUTSIDE a testset, since inside one the testset itself hides the
leak.

## A bitwise twin that passes on one draw is a claim about that draw

The stage 2 peel moved a strong-strong testset behind other testsets of its area, which drew
three more automatic stream ids before it, so the counter-relative id it builds its beams from
changed (1000004 for 1000001), and so did its beams. With the new beams one particle of 64 came
back one ulp off in `y` between a `TrackingTask` and its `StrongStrongTask` twin through a
zero-strength collision: the collision drifts each particle to the collision point and back
(`y + S py - S py`), the identity to rounding only, and every earlier gate had drawn beams that
happened to round back exactly. Green alone and in every order the suite had run in; red in the
one the peel made. **Why:** a test whose data come from where the process is (the stream-id
counter) gets new data when its order changes, so a bitwise comparison that is not argued
operation by operation holds only for the data it happened to see. **How to apply:** before
pinning two code paths bitwise, name every operation each applies; where one has an operation the
other lacks (a drift and its reverse, a zero kick that still rounds), compare at a derived ulp
bound stated in the test, with the defect the pin names many orders above it. When a bitwise pin
fails after a pure move, bisect what changed the DATA (ids, seeds, counters) before suspecting
the code.

## A check whose coverage is "what this process has done" shrinks when its file runs alone

The CUDA raw-launch ceiling check measured "every pinned raw kernel this process has compiled":
40 of 41 at the end of the sequential suite, 34 of 41 inside `legacy.jl`'s worker in every stage 1
gate, 24 of 41 once the stage 2 peel ran `cuda.jl` alone in a worker. Green in every form; the
parallel gate had quietly stopped measuring ten kernels, and one kernel no gate had ever measured.
Only the comparison of a sequential and a parallel log of one tree showed it (112 assertions
against 96, record [`history/parallel_gate_stage2_2026_12_05.md`](history/parallel_gate_stage2_2026_12_05.md),
section 4). **Why:** a check that enumerates what the process happens to hold (compiled kernels,
registered ids, cached plans) inherits its coverage from the order. **How to apply:** such a check
produces what it checks (here, nine routes that compile every pinned kernel) and requires all of
it, naming what is missing; and every regrouping of a suite gets one comparison of the two forms'
logs, row by row, before its gate counts.

## `@allocated` reads the whole process, so a pin reads the least of several measurements

On Julia 1.12 `@allocated` is a process-wide counter: an allocation-free loop read 1.5 MB while
another thread allocated (measured 2026-12-06). A CUDA luminosity pin (`< 200_000` bytes per
call) read 3.58 MB once in the stage 2 batch's repeat gate, in a worker that passed it on the same
tree twice and in 151 earlier gate logs: a collection's finalizers or another task landed in the
window. **How to apply:** an allocation pin takes the least of a few readings (the defect it names,
a per-call copy, is in every reading; background noise is not), and a pin's red reading is
reproduced before it is believed; repeat runs exist to find exactly this.

## A carried audit item is re-measured on today's tree before it is worked

Plan step 4 (2026-12-06, record [`history/hygiene_batch_2026_12_06.md`](history/hygiene_batch_2026_12_06.md))
worked items the 2026-10-18 audit and its fix batches had priced six to seven weeks earlier. Two were
already fixed by campaigns that never named the row: the crab-noise driver's exit status (`21d2cc2`,
two days after the audit) and the knob-valued `ref_tilt` (`72ecc84`, the MAD-X translator, which needed
live geometry knobs). Every count the ledger carried had drifted upward: five hand-written registry
restores were eight, fifteen hand-encoded deposit ids were eighteen, three spectral mesh copies were
six. Each unit found it by probing or parsing the current tree first; none was surprised mid-fix.
**How to apply:** a carried item starts with its probe on today's tree (a green probe is the closure,
with the commit that fixed it named), and an item that names a count of sites is re-counted through
the parser before it is worked; a campaign that fixes a defect it did not set out to fix names the row
in its record.

## A shared rule decided before a fan-out still needs its mechanism decided

The 2026-12-05 lesson ("Units removing spellings in parallel decide the stored form each their own
way") was applied: the coordinator wrote the owner's rule (refuse every stored key of a removed
spelling, on every route) into every brief. It was not enough. Unit B2 built one table that every
route reads; unit B1, removing the PTC cavities' `beta0` at the same time, gave its kinds four guards
of their own and a compile check, each correct. Merged, the tree held two mechanisms for one rule
until the integration folded B1's rows into B2's table (`b89cbb6`), and the review then found the
asymmetry the fold left in the runtime constructors (R1-10). **How to apply:** when two units will
enforce one rule, the brief names the mechanism too (here: "register your key in the one table"), or
the units are sequenced so the second builds on the first's source.

## A bitwise before/after on a CUDA route needs the same tree run twice first

Units A1 and A2 were asked to show their CUDA refactors bitwise neutral. The CUDA PIC and spectral
deposits accumulate with atomics, so two runs of the UNCHANGED tree already differ (up to 9e-14 in
coordinates); a before/after diff read on its own reported "differences" the refactor did not cause.
What worked: pin structurally the values the change could alter (the deposit codes' Int32 values),
compare each coordinate within a stated multiple of the run-to-run floor each tree measures, and show
the comparison's sensitivity (CIC against TSC differs by 5.4e-3, 10^10 times the bound); for a
host-side refactor, compare the host values at the call sites instead (A2's 180 mesh calls, none
different). **How to apply:** before promising bitwise on a device route, read the file's
reproducibility note and measure two runs of the unchanged tree.

## A task's timer does not fire while the main task does not yield

The parallel gate's worker watched its parent from a housekeeping task (`sleep` in a loop). Started
before a package load, it flushed nothing in 120 s and stopped nothing 30 s after its parent died
(measured, plan step 4): `sleep` waits on the event loop, which outside a threaded region runs only
when the main task yields, and a load does not. The same starved a noise probe's `sleep`-paced
allocating thread. **How to apply:** a watchdog that must act during a load or a long kernel uses the
kernel (`prctl(PR_SET_PDEATHSIG)`, a signal) or a spinning thread, never `sleep` in a task.

## A census over the fixture lists missed the one case the decision moved

Decision 14 moved the Twiss invariance cap from 3 to 1 after "measuring how many valid cases have a
floor in [1, 3)". Every fixture family and both contracts' `validate` (1621 rows) had none; the one
valid case was built on the fly by a negative probe inside a suite testset (a symplectic perturbation
of a coasting map), found only by recording at the kernel while the suite's blocks ran (12,691 rows).
**How to apply:** measure a constant's blast radius at its consumer (a recording method around the
function that reads it), over the suite's blocks as well as the named fixtures, each row carrying its
case's name.

## A verdict taken before a widening is not a verdict on what is built

A2 made the PIC mesh sizing refuse, by name, an extent whose Green table its type cannot represent,
and the slice-aligned collide's joint verdict takes the same judgement for both directions, so every
rank agrees before any throw. Gaussian-PIC's owner then widens the source extent by its margin box,
AFTER the verdict, and builds through the checked sizing: a table unrepresentable only with the margin
threw on that owner alone, its peers waiting at P > 1 (review lead R2-1). Now judged on the owner
without a throw, the pair flagged bad in the message every member reads. **How to apply:** a
collective verdict judges the object each rank will build, after every rank-local adjustment; a check
added inside a builder is a new throw site, and every builder reached after the verdict is walked for
it (the 2026-10 lesson "A verdict taken on one rank's data is a deadlock in waiting" names the other
half).

## A typed keyword is not a named refusal

`StrongStrongTask(...; loss_report = :yes)` with the keyword typed `::Bool` reports, on Julia 1.12,
"TypeError: non-boolean (Symbol) used in boolean context", naming neither the keyword nor the task
(plan step 4, unit A2). A public option's "invalid values refused by name" needs an explicit check
(`_validated_loss_report` serves both task kinds now); the other `::Bool` public keywords share the
gap (a `todo.md` row). Closed by plan step 5b: one helper, `_require_bool`, on 59 public slots and the
element flags; a `Union{Nothing,Bool}` annotation, by contrast, is reported with the keyword's name.

## An agent worktree starts at the remote's main, not at the commit the brief names

Plan step 5 (2026-12-06) landed its stage A as a local commit (`552e3a0`) and then started two units in
agent worktrees whose briefs said "your base is 552e3a0". Both worktrees were created at `a637957`,
`origin/main`: the tooling branches from the remote's default branch, not from the coordinator's local
HEAD. Unit N1 applied stage A to its working tree as a diff; unit N2 fast-forwarded its own branch; both
said so, and the coordinator integrated each as its diff over `552e3a0`. **How to apply:** a brief that
names an unpushed base also says how to reach it (`git diff a637957 <base> | git apply`, or the patch
file), every unit checks `git rev-parse HEAD` first, and the coordinator integrates `git diff <base>`,
never `git diff HEAD`.

## A recompile anywhere during a suite run can delete the image its workers mapped

Julia keeps a bounded number of package images per package in the depot and deletes the oldest when it
writes a new one. During plan step 5's keep-going diagnostic the coordinator ran extracted testsets on
the edited tree beside it; each run recompiled Octopus into the same depot slot set, and eight suite
files went red at "The run left every package image this process mapped in place" (the 2026-11-28
signal-11 mechanism, caught this time by the check written after it). The diagnostic was stopped and
recorded as contaminated. A unit's worktree, a `/tmp` copy of the tree and a reviewer's probe compile
into the same slots. **How to apply:** while a suite or gate runs, no Julia process anywhere on the
machine loads an Octopus whose source differs from the one the suite compiled: edits wait, probes wait,
units and reviewers are told. A stopped coordinator also leaves its workers running (their parent watch
covers only the load, plan step 4's question 10): kill them by PID, since `pkill -f` on the run
directory's name matches the shell that runs it.

## A memoization claim measured on one call is not a claim across calls

The 2026-08-04 audit measured the Green cache "exactly 0.0 at growth 0" against no cache, and the option
text carried that as "growth 0 is exact". It was measured on one collide, where no cache key is looked
up twice; across turns a growth-0 entry was reused for any later request it covered, so a narrowing slice
took the previous turn's wider mesh (plan step 5: three reds, 47 reuses of a non-identical mesh, once a
test ran six turns with breathing extents). **How to apply:** a cache's "equal to the uncached result" is
measured over several calls whose inputs move the way production inputs do, and the rule that makes it
true (here: reuse only the identical mesh) is written where the reuse is decided.

## A growth cache turned on by default moves pins far from the cache

Giving `:node` the cross-turn Green cache at the default growth changed pins that never mention the
cache: two MPI node arms asserting dropped charge (`drops > 0`, "warns once") and the dropped-charge
reader's node arm read zero, because a cache miss builds the GROWN mesh even on a single bare collide and
the grown mesh covers the escapees the plain one dropped. **How to apply:** before a cache with a growth
factor becomes the default on a route, grep the suite for that route's coverage-dependent pins (drops,
warnings, extents) and keep each pin's coverage by pinning its arm to the exact setting (growth 0 or the
cache off), not by deleting it.

## A refusal of a retired name is a read of it

Stage A made the strong-strong harness refuse the four retired `OCTOPUS_*_SLICE_PAIR_GREEN_*` variables
by name. The harness, and the EIC benchmark beside it, check that their header names exactly the
variables their body reads as string literals; the refusal's `haskey(ENV, "...")` is such a read, so both
scripts died at load ("header drift") and four suite testsets that run them went red in the diagnostic
(no targeted check had run them). **How to apply:** a refusal added to a script with a header-drift check
names the refused names in the header ("read only to be refused"), and a renamed harness variable is
checked by loading the harness, not only by grepping it.

## An extracted MPI block without its launcher is a pass that launched nothing

Unit N1's first "red" for the MPI node cache was a run of the launcher testset through the extracted
runner: `10 pass, 1 broken` in one second. `MPICH_jll`, imported by `test/runtests.jl`, is not in the
extracted runner's `Main`, so the testset took its `@test_broken` branch and launched no rank. **How to
apply:** an MPI block runs extracted only with a prelude that loads `MPI`, binds `MPICH_jll` and imports
`Logging`, and the run is read by its launch lines ("MPI seam launch at N ranks: exited 0"); a "Broken"
count there means NOT RUN.

## A tripwire that pins a block's line count makes a comment edit red

"CUDA and CPU PIC cache keys cannot drift apart" pins the CUDA workspace-key block to exactly 30 source
lines (its guard against capturing too much); unit N2's one-line comment correction inside the block
turned it red. **How to apply:** before editing a comment inside a block a suite test parses, grep
`test/` for the block's marker (here `:cuda_pic_workspace,`), the rule for docstring pins extended to
pinned source blocks.

## Julia's first SIGTERM is a graceful exit that can stall; a kernel watch that must stop uses SIGKILL

CI run 515 (2026-12-06) went red in the driver's self-test: a worker that never yields, its parent
killed, was still alive 30 s later under `prctl(PR_SET_PDEATHSIG, SIGTERM)`; on an idle host it died in
0.1 to 0.3 s in 38 tries (Julia 1.12.4 and 1.12.7, idle and on four contended CPUs). Julia's signal
listener (`src/signals-unix.c`, 1.12.7) answers a first SIGTERM with a graceful exit on thread 0 (a
backtrace of every thread, the exit hooks, the event loop's teardown), waits up to 30 s to suspend
thread 0 before it raises the signal itself, and says the exit "can get stuck"; only a second request
forces it. The kernel sends the parent-death signal once. The first fix kept SIGTERM after the loads
with an exit hook to stop the worker's children; under the load of four units on this host it stalled
too: the worker printed "signal 15: Terminated", its main thread then slept in a futex wait, and the
hook never ran (120 s). The red was read only from the token-gated job log, which the owner fetched.
**How to apply:** a watch that must stop a process uses SIGKILL and puts whatever must run afterwards
(stopping the children) in a process that does not depend on the dying one's runtime (here a shell
group watch in a session of its own); never an exit hook reached through Julia's SIGTERM path. A red
CI assertion reaches the public annotations (`.github/ci_core_report.sh`, "Failed assertions"), and a
wait that times out prints the process's `/proc` state and log, which is how the stall was read.

## A threshold rule is tried at the regimes it borders, not only on the census's rows

Plan step 5b coded the owner's "refuse the zero graph once the floor reaches its own residual". The
literal rule refused every dispersion-free map (the floor is absolute, the residual zero: 25 valid
rows of the census); the unit's exemption passed the census's 12735 rows, and the review then built a
dispersion-suppressed interaction point (dispersion 1e-11 to 1e-10 m) on which every route, the
primary included, was refused, between an exempt 1e-12 m and a judged 1e-9 m. No fixture of the tree
sits in that band; the rule was withdrawn. **How to apply:** before a threshold ships, evaluate it at
zero, at roundoff, and across the decades a physical case occupies on each side of the threshold
(here a suppressed quantity), and look for a non-monotone verdict; the census of the tree's rows is
the second check, not the first (the sequel of "A census over the fixture lists missed the one case
the decision moved").

## A cache that holds the mesh across turns is a physics change, not only a speed-up

Plan step 5's cross-turn Green cache moved one collide by 3e-3 relative at production size, the figure
its record carried. Re-run at 600 turns over four seeds (plan step 5b, item (v)), the cached `:node`
arm's electron emittance growth was 8.1 % below the slice-pair arm, the uncached one 19.5 % above, and
its dropped charge fell from 4,387 particles to 15; an uncached slice-pair run grew 14 % faster than
its cached twin. **How to apply:** when a cache or a reuse rule changes what the solver sees from turn
to turn, re-run the multi-turn validation arms, not only the per-collide comparison, and record which
observable moved.

## A check that runs only when its script runs is not a gate's check

The Twiss census checks its by-title suite selection against the parser before it runs (plan step 5b,
item (i)). A suite block the same batch added called a route without being listed; the census would
have stopped at once, and every gate stayed green, because no gate runs the census (review lead R2-5).
**How to apply:** a tripwire written inside a validation or profiling script also runs in the suite,
from the script's own definitions (here parsed from the file into a sandbox module, since loading the
script installs its recorder), so the gate fails where the script would.

## A derivation keyed on the feature a fix removes goes blind to the fix

The Bool-keyword tripwire derived its rows from "the default is a Bool, or the annotation names Bool".
Unit F removed the `Union{Nothing,Bool}` annotation of `StrongStrongTask`'s `record_turn_times` (its
default is `nothing`), and the row vanished from the derivation with nothing failing: 80 rows became
79. **How to apply:** when a fix removes what a tripwire derives from, add the fix's own marker as a
second source (here: the keywords a body hands to `_require_bool`) and compare the derived count before
and after the fix.

## A bitwise claim names its precisions

Two headers said a one-rank multi-process slice-aligned collide is the in-process one bit for bit; the
pin ran Float64 only. On Float32 beams both differ at 2e-7 to 3e-7 (plan step 5b, item (e)): one route
rounds to the storage type after each pair, the other holds the working type. **How to apply:** a
bitwise claim states the precisions it was measured in, and its pin runs every precision the API
accepts.

## A writer must refuse what its own reader refuses

After plan step 5b's flag check landed at construction, a flag set through a placement override
(`entry.bend_fringe = "yes"`) still skipped it: `machine_toml` wrote it and `parse_machine` refused the
file (review lead R1-10). The routes into one table had one guard list except for the newest check.
**How to apply:** every route that writes a table runs the one guard list, and the snapshot writer
runs the reader's own value rule, so a value either never reaches the file or reads back; a new check
is added to the list, never beside it.

## Units in depots of their own can compile while others run suites

Plan step 5b ran six implementation units and two reviewers at once on one host, each with its compiled
images in a depot of its own placed first in `JULIA_DEPOT_PATH` (packages, registries, artifacts and
the dependencies' images still read from the shared depot). No unit's compile evicted an image another
unit's or the coordinator's suite run had mapped, the hazard of "A recompile anywhere during a suite
run can delete the image its workers mapped". The units' own suite runs, on a host loaded by the
others, were also what caught the first form of the CI run 515 fix stalling. **How to apply:** give
every agent that compiles Octopus a wrapper that sets its own first depot; keep the gate in the
default depot, with no agent running.

## A count relative to a moving scale is monotone in nothing

Plan step 6 (2026-12-07, record [`history/rounding_classes_2026_12_07.md`](history/rounding_classes_2026_12_07.md))
gave every cross-backend rounding class a measurement point, three turns on a fixed beam, and the
coordinator ruled that a reader at fewer turns or fewer particles is inside it, "a max over a subset".
Both halves were false. The class is a difference in ulps of a coordinate's SCALE, and the 3-turn
measurement samples the state at turn 3 only: a bend turning just under 1.56 rad per pass shrinks px's
scale at turn 2, where the gap read 218 ulps against a class of 64 that held at turn 3 (fix unit FX1's
first run at the gate's settings). A shorter prefix of the beam has a smaller scale the same way (the
neighbour audit's S1-5). **How to apply:** a claim "holds at or below N" for a quantity normalized by
the data's own scale is backed by a measurement at every value it is judged at, not by a subset
argument; check what the measurement sampled before calling a smaller run a subset of it.

## A stated range is a guard, or nothing checks it

Unit JC made every rounding-class regime a string literal the parser could read and a tripwire required a
measured row for each literal; ten literals said "up to X" and no code read X, so a 10 mrad pitch
measured 1784 ulps against the 1 mrad regime's 1024, a 0.3 rad boost 44472 against 16384 (review lead
R1-5). The literal tripwire could not see it: it checked words, not ranges. **How to apply:** a regime,
precondition or validity range written in prose is enforced by a guard that reads the instance's
parameter with the kernel's own quantity, with measured rows at the edge and beyond, and a tripwire that
the number in the words is the guard's constant; beyond the last measured range the declaration says
"unmeasured" and every reader reports NOT JUDGED.

## A bound derived by linearization is an estimate until its remainder is bounded

Unit QA reported a dispersion's stated error `floor N(D) / sigma_min(J_D)` and called it a bound; the
(I1) residual is exactly quadratic in the graph, and the neglected term is largest in the very band the
owner's answer concerned: a graph certified at 0.80 from every invariant graph carried a stated error of
0.66 (review lead R1-6). The suite's only witness had `M_lr = 0`, where the remainder vanishes, so no
test could go red. The Newton-Kantorovich radius, with its condition, is the bound; where the condition
fails the error is unavailable, not small (fix unit FX3). **How to apply:** a stated error lands with a
witness where its neglected term is non-zero and a check that it covers there; a guarantee that holds
only under a condition reports the condition's failure as "unavailable", never as a number.

## A restored precision is only as wide as its narrowest input

Restoring the Float64 luminosity of Float32 beams by reading the scale unconverted (review lead R2-1)
left the result 4.8e-7 off the same coordinates widened: the CPU overlap buffers were still Float32 and
the mesh extent was subtracted (`xmax - xmin`) before the widening (fix unit FX2). **How to apply:** when
a type is restored, walk the consumer's data path (buffers, extrema, every subtraction) in the restored
type, and compare against the same inputs widened, not against another type's run.

## A study's baseline names its cache setting, or the comparison measures the cache

The 2026-11-05 node assessment's "+14 to +22 % node penalty" compared a slice-pair baseline that ran
with the Green cache (hard-coded in the harness then) against node arms without it; plan step 6's study
(unit QC) found the cache solves on cells 1.35x the requested size, and uncached, node equals slice pair
at every point. **How to apply:** a comparison's arms record every solver setting that differs between
them, read back off the solver (the harness's meta row does so now), and an arm whose configuration a
default changed later is re-run before it is compared.

## A unit's green script is a measurement of its tree, not of the batch

Unit JC ran `validation/tracking_backend_consistency.jl` green at the gate's settings; unit QE, in
another worktree, made the reference chain refuse PTC cavities at a gamma0 other than the line's, which the
script's composed line had; merged, the script died at its first `validate`, and with it the gate's CUDA
arm (review leads R1-7 = R2-3, found by both reviewers, not by a unit). The sequel of "Two fixes that are
each green alone can leave a seam between them". **How to apply:** a refusal's blast radius includes
the validation scripts of every other unit in flight; after an integration, run the gate's CUDA-arm
scripts on the merged tree before the review, not only the suite files the units share.

Second instance, a timing (plan step 9, 2026-12-08): unit LK measured its lock's heartbeat watcher at 1.005 of
the turn time on its own tree; on the integrated tree, the same harness, the watcher cost 8.5 % at a 1 s period and
3.8 % at 30 s (the libuv lesson below). A performance claim a unit makes is re-measured on the batch's tree before
the record repeats it.

## Removing an untaken branch is not arithmetic-neutral on the device

Plan step 7 (a) (2026-12-07, record [`history/thick_magnets_sad_fringe_2026_12_07.md`](history/thick_magnets_sad_fringe_2026_12_07.md))
moved `LatticeMagnet`'s `b0 == 0` test from run time to the type, so a straight magnet's kernel no longer
compiled the bend arm it never took. The CPU stayed bitwise on every case; 47 of 132 CUDA fingerprint arrays
moved by up to 46.5 ulps of scale, deterministically, including magnets that take the same arm on both trees.
The untaken branch had been a block boundary that kept the drift's `x + px/ps0 L` as two roundings on the
device; without it the device fused them. Spelling that one rounding (`_mul_rn`, `llvm.nvvm.mul.rn` on the
device) restored the arrays named, the review found more (an order-4 straight-frame bend body, 61 ulps), and
the set stayed open because the device contracts across the whole kernel. What closed it was construction,
not search: a bend now runs the base's body step verbatim, so its kernel is the recorded one, and only the
straight path, whose speed-up was the point, is new code with its rounding spelled; even so one large fused
kernel (81 elements) moved at 1e-14 relative. **How to apply:** a "bitwise on every existing result" claim for a
control-flow change is a CUDA measurement with a fingerprint over every route, never an argument from the
source; where the result must not move, keep the code the base compiled and change only the path the change
is for, and state any residual a large kernel still shows. (2026-12-08, plan step 8: the bends no longer run the base's body verbatim; unit KR's face rewrites and the abort fixes moved the faced magnets deliberately, toward the exact result, the fingerprint re-recorded with every move.)

## A bound in ulps of the output's scale does not compose over a line

The rounding-class line rule took the largest member's bound, then the sum of the members' bounds (plan step
7, unit RC, after the first judged lattice cell broke the max), then exempted a line with one rounding member
(fix unit FXB). The review broke each with a two-element line: a thin lens of k1l = 100 imaging x onto a large
px, then a short drift or an opposite lens bringing it back to a small scale, measured 512 to 768 ulps against
a derived 16 or 24 (leads R1-1, R1-7). Ulps are counted in units of the output's scale, and a line can carry a
large intermediate scale onto a small output, so no rule over the members' bounds is a bound. **How to apply:**
a line of several members that is not all bitwise is judged only where a measured row covers it (matched by its
compiled values and its frames), everything else NOT JUDGED; before declaring a composition rule for a
normalized error, try the member order that collapses the scale.

## A table built lazily inherits the scope of its first caller

Fix unit FXE keyed every measured line with the misalignment frames around it (a `ScopedValue`), and the table
of measured lines was built on first use. The first reader in the table's own order was a row INSIDE a
misalignment frame, so the build ran under that frame and keyed every row with it; from then on no line
matched and every measured line in the process read NOT JUDGED (review lead R1-9: a testset run on its own
failed 12 of 195; green in the order the fix unit ran it). **How to apply:** a cache built lazily under scoped
state resets every scoped value its build reads (`with(_LINE_FRAME => ()) do ... end`), and its regression test
empties the cache and reaches it first from inside the scope.

## An edge converted to another precision can leave its range

`Float32(0.1) = 0.10000000149 > 0.1`: the Float32 copies of three inside-edge rows (a patch angle 0.1, a half
turn 3.14, a solenoid step 3.14) were classed beyond their edges and unmeasured once the rounding classes were
judged in Float32 (unit RC). **How to apply:** build an inside-edge row in each precision as the largest value
of that type at or below the edge, and run the unmeasured-row rule per precision.

## A default that widens hides the range of the fixtures built under it

The F-29 strong-strong fixture (kicks of order 30 rad on 1e-6 rms beams) stayed finite on Float32 beams only
because the untyped soft-Gaussian solver widened their moments to Float64; when the solver followed the beams'
type (the owner's rule, unit SS) it overflowed. **How to apply:** when a rule narrows a working type, re-run
every fixture of that type at the extremes it was built for, and say which were finite only through the old
widening.

## A recorded count must not depend on how many ranks ran

`/pic_mesh_cells` summed its solve counts over the ranks, right on the slice-aligned routes where each rank
solves its share and P-fold on `:node` and `:source_slice`, where every rank solves every mesh (96, 144, 192
solves at P = 2, 3, 4 against the undivided 48; review lead R2-7). **How to apply:** a reduction of a counter
asks whether the work it counts is divided or repeated across the ranks, and the test compares the divided
row with the undivided run's at several rank counts, on every route.

## A bound measured where a feature is inactive bounds nothing about the feature

Plan step 8 (2026-12-08, record [`history/gpu_segments_2026_12_08.md`](history/gpu_segments_2026_12_08.md)) cut
the pole faces' cross-backend bounds from 229704 ulps of scale to the magnet body's 64 after a rewrite, every
measured row having `fringe = :all` with `va = vs = 0`, where the soft quadrupole fringe does nothing. With the
fringe running, CPU against CUDA reached 25278 ulps (Float32 41936) and the judged class was violated (reviewer
lead R1-8); the cancellation had been there all along (16290 to 50770 ulps from the 256-bit result on the base
tree) and the old, loose bound had hidden it. **How to apply:** before a measurement shrinks a bound, list the
options that change the kernel's arithmetic and put each at a value where it acts, in a row of its own; a
feature at its inert default is not a measurement of the feature. (2026-12-08, the rounding triage: no regime row had ever run `bend_model = :drift_kick`, and the faces' and curved body's class of 128 was violated at its own point by the drift-kick body, CPU-CUDA px 607; the triage's exact reference put the body itself 3000 ulps from exact.)

## A record's "taken" is checked against the code before the owner approves it

Plan step 7's record said two lines' solvers were "compared after resolution (R2-10)"; the owner kept it "as
taken" at plan step 8's interview. The code compared them before resolution: R2-10's fix had changed only a
message, the comparison after resolution being a reviewer's optional suggestion (unit SS, plan step 8). The owner
had approved a behaviour that did not exist; it was implemented as approved. **How to apply:** a question that
tells the owner something is already done quotes the commit and the test that show it; when a record's claim and
the code disagree, the record is corrected beside it and the owner's approved reading is what gets built.

Second instance (plan step 9, 2026-12-08): the coordinator's own design addendum said a lock refusal "reaches every
rank by the prepare's existing collective"; the review found no such collective (`prepare_run_artifact!` returns at
once on the other ranks). A design note's sentence about code that already exists is a claim like a record's, and is
read against the code before it is committed; corrected beside it, the hazard ledgered.

Third instance (plan step 9's part (c), 2026-12-09): the coordinator's addendum (v) said a CUDA beam is the CPU beam
of its seed and stream "(F-189)"; unit BR measured that it holds only without the coupling, dispersion and offset
maps, which run on the device (a `beam_core` testset already said so). A cited audit id is a claim about the code
too; the addendum's "as landed" note corrects it.

## Remove the cancellation first: the reorder noise above it shrinks with it

Unit SG measured the CUDA split class at 2733.5 / 3173.9 ulps of scale on the base kernels; after unit KR removed
the pole faces' cancellation the same lines measured 243.5 / 264.0, the bound 16384 -> 1024 / 2048. The boosts'
Float32 bound fell from 65536-class numbers to 8 once the precision-scaling check (a Float32 difference that does
not scale with eps against Float64) showed `h0` was exactly zero in Float32, a dropped term, not a rounding.
**How to apply:** when a few-ulp difference is large, first ask whether either backend is far from a
high-precision result (a cancellation, category B) and whether the difference scales with the precision (else a
dropped term or a bug); fix those, then measure the reorder noise that remains (the owner's rounding direction,
2026-12-08; `todo.md` row "Rounding triage").

## A check at compile needs the compile cache to key on what it checks

Unit CV placed the beam-versus-cavity reference check where the line is compiled, the beam's reference in scope
on every route; the compiled line is cached across `execute!` calls and was keyed on the reference only for the
physical-input form, so a second beam of another energy would have reused the line unchecked. **How to apply:**
when a compile-time refusal reads scoped state, add that state to the cache key of every line the check
concerns, and pin the cached second call.

## A moved example moves every measurement that defaulted to it

Moving the registry examples to machine values (plan step 8, the owner's answer 14) moved measurements that never
name an example: the effectiveness contract falls back to a kind's example where it has no curated probe, and the
thin crab cavity's `frequency` at machine strength moved the map below roundoff, so the contract's expression arm
failed; the GPU survey re-ran an accelerating line from turn 0 with the exit reference until the new beam check
refused it. **How to apply:** before moving an example, grep the fallbacks (`example_spec`, `meta.example`) as well
as the literals, and route every measurement that must not move through one point function
(`_example_measurement_point`); a harness that re-runs a single-pass line restores the beam's entry reference.

## A measurement that runs a task restores what the task writes outside it

`measure_execution` ran each variant on copies and told the caller "untouched", but a ReferenceRamp inside the
window moved the global knob table, so the second variant and the caller's own next `execute!` were refused
(reviewer lead R2-1); the timed repeats also reused a copy carrying its Green cache (R2-2). **How to apply:** a
function that runs a task on the caller's behalf walks every global the task writes (knobs, registries, id
counters, caches, warn-once state), restores what changes a later result, on the error path too, and runs each
timed call on a fresh copy.

## A refusal after the first launch is a mutation

The thread-limit refusal fired per kernel: earlier kernels of the turn had moved the beam before a later one was
refused (R3-13), on a strong-strong turn the collision had run (R3b-1), and a tracking task's turn actions ran
before the check, so a retry applied them twice (R3b-2). A printed remedy was refused by the very route that
printed it (R3-6, R1b-1). **How to apply:** check every kernel a turn will launch, and every action it will
run, before the first one runs ("Validate before you mutate"), through the walker the launch itself uses; and
build every remedy a refusal prints, as printed, and run it through the same check on the same route in the test.

## A comparison between backends is blind to an error they share

The rounding triage (2026-12-08, record [`history/rounding_triage_2026_12_08.md`](history/rounding_triage_2026_12_08.md))
measured every declared class against a 256-bit evaluation of the same instance. A sector bend of 1e-9 rad carries z
through the body's `dphi / b0` 2.69e6 ulps of scale from exact in Float64, CPU and CUDA alike, while CPU against
CUDA reads 1 to 3 ulps; the drift-kick body is 3000 ulps from exact on both. Seven weeks of cross-backend classes (since fix I, 2026-10-17:
declared, measured, guarded, judged at a point) could not see either, because a class bounds the DIFFERENCE of two
computations that share the formula. **How to apply:** a rounding claim about a kernel is checked against an exact
reference (a 256-bit run of the same instance from the same inputs) before it is checked against another backend; a
class bound speaks of a difference, never of an error (`docs/design/rounding_policy.md`).

## An envelope taken in the kernel's own precision measures the kernel too

The triage's first rule read the problem's sensitivity from eight +-1-ulp perturbed runs in the kernel's own
precision (envT). Wherever a formula cancels, the kernel rounds each perturbed input as badly as the unperturbed one,
so envT is as large as the error and a cancellation reads as sensitive physics (C instead of B). The conditioning of
the problem is the envelope of the EXACT map: the same perturbed inputs tracked in 256 bits (envX), which no kernel
rounding enters. **How to apply:** to tell a cancellation from a sensitive problem, perturb the inputs and track them
exactly; keep the in-precision envelope for what it is, the size of the noise a reader should expect between two
correct implementations.

## A key that gains a second meaning on another route inherits every reader of the first

Unit CP of the rounding triage stored a strength-route cavity's particle as the voltage route's `mc2` and `charge`.
`_declared_reference_eps` read a stored `mc2` as "the precision the energy was given in", right on the voltage route
where `e0 / mc2` makes the energy, wrong on the strength route where `mc2` enters no energy: a Float32 `mc2` beside a
Float64 `gamma0` widened the energy tolerance to 4 eps(Float32) (red: a 1e-9 energy error accepted). The unit's own
neighbour walk caught it before it landed. **How to apply:** when a stored key starts being written on a new route,
grep its readers (`getparam(spec, :k`, `hasparam(spec, :k)`) and ask of each whether it assumed the old route.

## A friendly constructor is a reader of its own stored form

"Store the particle only through `reference`" was not an option for unit CP: the class form and the keyword rebuild
(`ctor(; params(spec)...)`, `ctor(template; ...)`) hand a constructor the keys a spec stores, so a stored form the
constructor refuses breaks the rebuild of every element built through the new route. The flat spelling became legal
with the same meaning. **How to apply:** before adding a stored key that only one keyword route writes, rebuild an
element of that route through the class form and the keyword form; the sibling of "A writer must refuse what its own
reader refuses".

## An evidence directory is a document: its index marker lands in the same commit

The rounding triage committed its evidence directory before its gate (so the gate would cover the `.jl` probes in it)
and started the gate; `core.jl`'s index tripwire walks every file under `docs/` and requires a link or an
`indexed-wholesale` marker in `docs/README.md`, and the commit had neither. The coordinator caught it three minutes
in and restarted on a tree with the marker, which cost the minutes, not a red gate. **How to apply:** a commit that
adds any file under `docs/` adds its index entry or the directory's marker in the same commit, and "Architecture
integrity" runs extracted on that tree before the gate.

## A live child process keeps the event loop alive, and every threaded turn pays for it

Plan step 9 (2026-12-08) gave the run artifact's lock a heartbeat: a `sh` watcher started with `run(...;
wait=false)`, which touches the lock once a period. It cannot be a Julia `Timer`, which does not fire while the main
task runs a turn that never yields (0 ticks in 10 s at 1, 2 and 4 threads). Measured on four pinned cores with ABBA
pairs, the watcher cost 8.5 % of the turn at a 1 s period and 3.8 % at 30 s, where no refresh fell inside an arm: a
cost of the child existing, not of its work. An external loop doing the same work on the same cores cost nothing; a
bare `sleep` child of the Julia process cost 1.9 to 4.0 %, the same child with its libuv handle unreferenced -2.6 to
0.3 %. A referenced process handle keeps libuv's loop alive, and while it is alive an idle Julia thread waits in the
event loop instead of on its futex, so each threaded region wakes it more slowly. With `uv_unref` on the watcher's
handle the cost fell inside the noise (1.008 at 30 s, 0.984 at 1 s); the exit is still reported whenever the loop
runs. **How to apply:** a helper process a run keeps for its whole length (a watcher, a monitor, a logger) is
unreferenced after it starts (`ccall(:uv_unref, Cvoid, (Ptr{Cvoid},), proc.handle)`) and pinned so
(`uv_has_ref == 0`); its cost is measured against the turn on pinned cores, where the effect shows, at a period long
enough that no tick lands in the arm, so a continuous cost is told from a per-tick one.

## A pid names a process only inside its pid namespace

Plan step 9's lock first judged a holder dead when the lock's host and boot id were this machine's and its pid was
not running here (or ran with another start time). The review ran a holder under `unshare --user --pid`: same
hostname, same boot id, its line saying `pid=1`; the second writer found pid 1 running with another start time,
called the pid reused, took the lock over while the holder ran, and the holder's file was left unreadable (`Cannot
determine whether moments exists`). Containers (Apptainer with `--pid` or `--containall`, podman) are this case on
every cluster. The fix: the line records the holder's pid namespace (`readlink /proc/self/ns/pid`), "dead here"
needs the same namespace and a death confirmed by `kill(pid, 0)` giving ESRCH (EPERM is alive: another user's
process, or a `/proc` hidden by `hidepid`), and every other doubt refuses with its evidence. **How to apply:** an
automatic action on another process's resource (a takeover, a cleanup, a kill) judges that process by the triple
host, boot and pid namespace, and treats "cannot tell" as alive; the test that shows it runs a holder in another
namespace, not only a SIGKILLed one.

## A product written after a decision joins the decision's check table

Plan step 9's part (c) (2026-12-09, record [`history/machine_description_items_2026_12_09.md`](history/machine_description_items_2026_12_09.md))
made the run artifact's prepare one decision on every MPI rank (unit SM) and, in another worktree, added a column
table written after that decision's ledger row, `/beam_recipes` (unit BR). Each was right on its tree. Merged, a torn
`/beam_recipes` in a continued file was refused by its writer after the ledger row: a phantom row, on rank 0 alone (a
two-rank launch hung), a strong-strong artifact left open and locked, a missing column a bare `KeyError` (review lead
R1-1). The common brief had said "a refusal added to the prepare goes into its check table"; a writer's cursor
refusal is a refusal too, and it was not seen as one. Fix unit FX1 found two more of the same shape
(`/pic_mesh_cells`, the per-loss columns of `/losses`) and made a parser-derived tripwire tear every column table.
**How to apply:** every writer that runs after a collective decision point gets a read-only check in that decision's
table, and the table's tripwire derives the writers from the source, not from a list the next writer must remember.

The second pass found the census itself one level short: FX1's tripwire derived the guarded groups from their
CREATOR (`_ra_column_table_group!`), and two families written or truncated after the ledger row by other means, the
loss groups' merge and the luminosity channels' truncation, kept the same defect, present since before the batch
(review leads R2-1, R2-2; three-rank launches hung). Fix unit FX2 started the census from the READ primitive the
late writers share (every caller of `_ra_row_cursor`, each classified with a reason) and gave each family one judge
that both the late reader and the prepare's check call, its dataset reads enumerated through the parser and torn one
by one. **How to apply:** when a decision point guards later writers, find what they READ of existing state, route
each read through one judge the decision's check also calls, and derive the tripwire's tears from that judge.

## A suite run killed whole leaves its driver's fixtures holding what they inherited

The coordinator SIGKILLed an orphaned `only=` run's process group (2026-12-09); two fixture processes of the
parallel driver's self-test (`stubborn.jl`, which ignores SIGTERM, and `chatty.jl`) live in sessions of their own,
survived, and kept the inherited descriptor of the session's suite lock (`flock`), so the coordinator's fast lane
waited 35 minutes behind them. `fuser` on the lock file named them at once. **How to apply:** stop a suite run by its
driver (or let it finish), not by killing its group; after any kill, `fuser <lockfile>` and `ps` for the driver's
fixtures before the next run.

## A long job's package image lives in a shared depot, and any compile there can remove it

On 2026-12-09 the owner's GPU strong-strong job, started from this checkout at about 12:42, mapped an Octopus image
that had since been removed from the default depot (its `/proc/<pid>/maps` showed an NFS silly-renamed `.nfs...`
file): a later compile into that depot (the owner's comparison runs on a copy of the repository, or the
coordinator's) had rotated it out. The running code is intact; an unwind through Octopus code re-reads the image by
its path ("A package image replaced under a running process breaks its unwinder, silently"). **How to apply:** a job
meant to run for hours, and a session's gates, get a depot of their own first in `JULIA_DEPOT_PATH`
(`/tmp/<depot>:$HOME/.julia:...`), as the units' wrappers already do; before compiling into the default depot, look
for long Julia processes mapping it (`grep compiled /proc/<pid>/maps`).

## A shell runs a pending trap between two commands

The run artifact lock's heartbeat watcher started its `sleep` in one command and recorded its pid in the next
(`sleep $p & sp=$!`); a SIGTERM delivered between them ran the trap with no pid to kill, and the `sleep` outlived the
watcher (14 of 300 random stops, unit AP; the gate's "left processes" line of plan step 9). **How to apply:** a
script's trap only marks the stop; the loop kills (SIGKILL) and reaps what it started after checking the mark, and a
release waits, bounded, for the helper to be reaped. Found by listing the worker's process group at its exit, not by
reading the script.

## Small lessons of plan step 9's part (c)

- An empty comprehension over a `Vector{Any}` is a `Vector{Any}`: the strong-strong labels were `Vector{String}`
  whenever a marker existed, so the marker-less task's `MethodError` had no fixture (unit SM). A comprehension feeding
  a typed signature is typed, and its empty case is a fixture.
- A sensitivity arm must move the output it guards: the recipe's omission probe for `cutoff` passed vacuously at 3.3
  sigma, where no draw of 576 was clipped (unit BR); the fixture moved to 2.2 sigma, about 3 % clipped.
- A key no schema declares still needs a decoder entry: the snapshot reader types a value by its kind's schema hint,
  so a kind-independent `template = 3` would have read with no check (unit TL); the hint function falls back to the
  key's own table entry.
- A builder that claims process-global state claims after its own last refusal: `with_overrides` claimed an
  `rng_id` stream before its `Lattice` tripwire could refuse (unit OV); the claims now follow the built object.
- A poll's step is a floor on every wait: the lock's release polled for the watcher's exit in 2 ms steps and so
  cost about 3 ms whatever the watcher took (it exits in under 1 ms); a wait on the exit notification raced with a
  timer for the bound took 0.9 ms (fix unit FX2, ten pinned pairs). Wait on the event, bound it with a timer.
- Do not commit in a worktree while an `only=` run of it is in flight: the parallel gate's accounting holds the
  workers' HEAD to the parent's and fails on the commit, every testset green (unit TL).

## A cancellation between two maps is cured by a design they share, not by reordering their sums

Plan step 9b (2026-12-09/10, record [`history/design_signals_2026_12_10.md`](history/design_signals_2026_12_10.md))
rewrote the drift-kick body, where the curved drift turns px by sin(h d) and the dipole kick takes it back. No
reordering of the sums could fix it: any form that still multiplies the rounded `sin(fl(h d))` against an O(1)
momentum carries eps(sin(h d)) into px. What fixed it (unit DK) was carrying the particle as its departure from an
exactly defined design (the on-momentum particle entering the step on the axis) and forming the design's end from its
identities, so the rounded rotation only ever multiplies small quantities: px 2440 -> 5 ulps of scale from the 256-bit
result. Two things followed. x, which the brief and the triage had read as px's error propagated, was a cancellation of
its own (the design's excursion h d^2/2 against a beam of 1e-4: 70 to 450 ulps with px alone fixed). And where a
design is only the constant part of a kick, the kick's linear part at the design's stations stays in the departure:
under the order-4 integrator with a gradient the remainder is 400 to 5000 ulps (review lead R1-2; fix unit FXR measured
that composing it in the kernel only moves the rounding, the substep terms' net being the integrator's own quadrature
error with no closed form). **How to apply:** when one map takes back what another gave, write both as departures from
the trajectory the large terms describe and form that trajectory analytically; after each rewrite re-run the exact
reference on EVERY coordinate before calling the rest propagation; and say which part of the field the design carries.

## A 256-bit reference is as exact as the series inside the kernel

Unit DK's "the same map in 256 bits" check read 2.4e-18 of scale where it expected 1e-40; the review's read 4e-19 on
the weak bend (lead R1-4). Both were `_curv_vers`'s Float64-grade series (u^10 truncation below |hL| = 0.125), which
the old and the new kernels evaluate at different places; with it in closed form for BigFloat the trees agree to
1e-27, with every such series exact to 1e-65. **How to apply:** when two kernels compared in 256 bits differ far above
2^-256 yet far below a Float64 ulp, look for a Float64-grade series or constant they evaluate differently before
suspecting the identity; state the floor with its cause.

## A kernel identity derived for a forward step is probed at a backward one

Unit WB's chord form (the arc is its chord times (theta/2)/sin(theta/2)) assumed a positive step; the order-4
integrator's Forest-Ruth substeps are negative, and the first fingerprint moved z by 2e5 to 3e12 ulps of scale on every
order-4 body with a dipole. Every probe the unit had run used L > 0. **How to apply:** a body-step rewrite is probed at
L < 0 and at every integrator order before its first fingerprint; the fingerprint, which runs order 4, is the net that
caught it, not the plan.

## A triage judges only the instances it runs

The rounding triage's B list named the weak sector bend's `dphi / b0`; the same 1/b0 loss sat at 500 to 1400 ulps of
z's scale in every STRAIGHT magnet with a dipole component (quadrupole, sextupole, multipole with b0 0.01 to 0.02),
where the base even violated its class (CPU-CUDA z 687 against 128), because no regime row or backlog instance had one.
Unit WB's rewrite fixed it in passing; the fingerprint, which has such cases, showed it; review lead R1-3 added the
rows. **How to apply:** when a B signal is a formula's, list every route through the formula (every kind that reaches
it with the term active) and measure each against the exact result, not only the instance that found it.

## A compile decision read in a dual type reads the partials at a tie

Unit DK's route decision called `Float64(real(x))`, which has no method for a ForwardDiff dual: every curved magnet
with b0 = 0 stopped compiling under a parameter derivative (review lead R1-1, a regression no suite test covered).
Deciding "in the element's own real type" would not have been right either: ForwardDiff 1.x orders `<=` and `==` by
the partials where the values tie, and the route window has binary-exact ends, so a dual of partial +1 would take
another kernel than its primal. Fix unit FXR reads the primal (`_primal`, one method in the ForwardDiff extension).
**How to apply:** a compile decision that must follow the primal reads the primal; its test differentiates through
every route, AT a tie, with both signs of the partial, against a central difference and a complex step.

## A regime's bound is read from a grid of the regime, below the first dead instance

The review measured the order-4 drift-kick body at 355 ulps CPU against CUDA at its instance; fix unit FXR's grid over
the turn per step and the gradient found 4980 elsewhere, non-monotonic in both (the point's scale moves with the
optics), and found that beyond a design term of 0.25 rad per step the point's beam dies within three turns on the old
and the new body alike, which a rounding class then reads as every coordinate violated. **How to apply:** before a
bound is set for a new regime, scan its parameters on a grid, check survival first, put the edge below the first dead
instance, and read the bound from the surviving grid's worst at every count.

## `wait(proc)` waits for the output too, and a watchdog's margin is measured on the runner's shape

CI run 522 (plan step 9b's start) went silent in the MPI seam for two hours. The seam's six launches ran side by side
(15 ranks of two threads busy-polling MPICH's collectives) and each was bounded by `Timer(1800) do _; kill(proc) end`.
Pinned to two physical cores and their SMT siblings (a 4-vCPU runner's shape) the coordinator measured every launch at
1662 to 1750 s, within 50 s of the bound; on four physical cores 1076 to 1137 s; unpinned 482 s. On the runner a launch
most likely crossed the bound (inferred from the timing: the job log needs a token) and the SIGTERM did not
end the wait: `wait(proc)` on a process run into an IOBuffer waits for every
holder of the pipe's write end, so ending the launcher does not bound it while a descendant lives (the exact
post-SIGTERM mechanism on the runner was not reproduced here; three MPICH probes exited within 1.4 s). Unit FXCI routed
all seven watchdogs through one bounded wait (`Octopus._wait_or_kill`: SIGKILL to the launcher's whole tree read from
/proc, a bounded wait for the output copy) with a parser tripwire, and sized the side-by-side launches from the CPUs the
process may use: `Sys.CPU_THREADS` read 128 under `taskset -c 0-3`, libuv's `uv_available_parallelism` read 4.
**How to apply:** bound a launched process with `_wait_or_kill` and read its verdict, never `success(proc)` after a
kill; derive any side-by-side count from the affinity mask (`_available_cpus()`); and before trusting a bound measured
on the development host, re-measure the slowest launch pinned to the runner's shape (two cores and their SMT siblings
for a 4-vCPU runner): a 3.7x margin on 128 cores was a 3 % margin there.

## A fused kernel's registers are its heaviest member's, so a per-element cost is a per-segment cost

Units DK and WB measured their rewrites per body step on the CPU (x1.5 to x2). The review measured whole lattices per
turn: on CUDA a fused line is one kernel whose register count is the maximum over its members, and both rewrites raised
it past an occupancy step (the drift-kick DBA ring Float64 162 -> 255 registers, the hardware's maximum, with spills;
Float32 111 -> 133), slowing every element of the segment: the `:exact` DBA ring x1.14 / x1.71 (Float64 / Float32), the
drift-kick ring x1.50 / x3.11, the MAD-X-translated cell x1.26 / x2.33, against x1.06 to x1.34 on the CPU (review lead
R1-7). **How to apply:** the cost of a kernel change is measured per turn on a whole lattice on both backends, both
precisions, with the fused kernel's `ptxas -v` registers and stack frame before and after; a per-element micro-benchmark
does not bound it.

## Small lessons of plan step 9b

- **A run reads the checkout it was started in.** The coordinator cherry-picked a unit's commit into the main checkout
  while a suite run launched from it was starting; the run's MPI children would have compiled the new tree into the
  same depot. It was stopped within seconds and restarted from a detached worktree of its own. A reproduction or a gate
  runs from a tree nothing else will change (a worktree, a depot of its own); integration waits for it.
- **A `pgrep -f` wait loop matches its own command line.** Five of a unit's `until ! pgrep -f "<pattern>"; do sleep 5;
  done` loops ran for two hours after the unit finished, each matching the shell that ran it. Wait on a pid, or on the
  run's notification.
- **Naming a condition is not arithmetic-neutral on the device either** (beside "Removing an untaken branch ..."): unit
  WB's `cfree = <the branch condition>; if cfree`, tested again after the branches, moved CUDA's x and px by up to 11
  ulps of scale with the CPU bitwise, and a second use of `h * x` turned off the device's fma for `q = 1 + h x`. New
  work goes inside the branch that needs it; a reused operand product is spelled (`_mul_rn`) and A/B'd in the real
  kernel.
- **A silent testset is bounded by the sum of its bounds.** The seam testset waited on six launches and four contract
  legs of 1800 s each, more than the parallel driver's two-hour idle limit with no hang at all; it now prints a line as
  each launch and each contract check ends.

## A design formed at compile is the exact design, not the kernel's rounded one

Plan step 9d (2026-12-10, record [`history/designs_at_compile_2026_12_10.md`](history/designs_at_compile_2026_12_10.md))
moved the bends' design orbits out of the kernel and formed them once at compile in 256 bits. Unit SD tried a variant
whose design followed the kernel's own rounded step lengths and turns (so the design would be "the kernel's" design)
and measured it far worse: a sector drift-kick body at nst 3 read px 157 ulps of scale from the 256-bit result over 3
turns, at order 4 2580, against 6.0 and 8.1 for the design formed from the exact lengths and turns (the base 6.9 and
8.2). A design that follows the rounded steps IS the rounded map, and its error accumulates over the steps and the
turns exactly as the cancellation it was meant to remove. **How to apply:** form a stored design from the element's
stored parameters with exact lengths and turns, round each number once, and let the kernel carry only the particle's
departure from it.

## Reading the primal can delete a derivative

Plan step 9b's small observation (2) proposed reading `bend = !(b0 == 0)` on the primal, as the drift-kick route had
been taught to, so a dual b0 of value 0 would take its primal's arm. Unit SD measured that first: on the primal's arm
(the drift, which does not read b0) every derivative in b0 at b0 = 0 is zero (dx/db0 -0.124 and dpx/db0 -0.494 against
0.0, a central difference and a complex step agreeing with the bend's), while the bend's value is within 7e-18 of the
drift's. The rule was kept and the defect underneath fixed instead (the bend's own regime test, read in the dual at a
tie, sent a partial of +1 to a 1/b0 form: z's derivative NaN). **How to apply:** a compile decision reads the primal
where both arms carry the derivative and only the route must agree; where one arm does not depend on the parameter at
all, the arm that does is the one a derivative needs: measure the derivative on both before choosing.

## A bound below the floor of rounding the state cannot be reached: measure the floor first

Unit O4 cured the order-4 drift-kick body's remainder at one pass (236 grid instances within 67 ulps of scale of the
256-bit result, from up to 853), yet over 3 turns the worst stayed 770 / 1161. Its floor probe rounded a 256-bit body's
state to the precision after every step (132 / 135 from exact there) and after every sub-map (342 / 376): the class
point's beam collapses in scale at the third turn (px from 1.7e-3 to 4.4e-5, the absolute error 5e-18), and no kernel
that holds its state in the precision can reach the curved body's 128 there. The regime took a measured bound (8192)
with the floor stated as its reason instead of a target no kernel meets. **How to apply:** before promising a bound,
run the exact map with the state rounded to the precision between steps; a target under that floor is a property of
the point, not of the kernel.

## A cost moved to compile is paid on every route that recompiles

Plan step 9d moved the design formation from the kernel (per particle per turn) to the compile (once per element),
which recovered the GPU's per-turn cost (the drift-kick ring's Float32 turn 3.60 -> 1.02 ms), and the review found the
price where nobody had measured it: every route that RECOMPILES pays the 256-bit formation again (a task recompile of a
192-element arc 4.2 -> 10.6 ms, a reference ramp +30 ms per turn, a parameter gradient x7.5 and a Hessian x18.5:
every dual evaluation recompiles). Fix unit FX2 memoized the formed designs on their exact inputs (a ring's identical
bends form once; a scan revisiting values reuses them) and took a dual's value from its primal's memoized design: back
within 7 % of the base wherever values repeat; a never-seen value still costs 2.5 to 15 times the base's compile.
**How to apply:** when work moves from the kernel to the compile, measure the compile on every route that repeats it
(knob scans, ramps, derivatives, MPI ranks, a precision conversion), not only the first compile.

## A memo keys a function, not its methods, and a dual is not a key

Fix unit FX2's memo keys a design on the element type, the formation and the exact argument values. Review lead R2-10:
redefining a formation or one of its helpers in a live session (an `@eval` A/B, a Revise edit) leaves the designs
already memoized formed by the old definition, silently; keying on the world age would empty the memo on every
recompile (a `compile_runtime(line)` advances the world counter by 1). And a ForwardDiff dual cannot be a key at all:
its `isequal` and `hash` read only the value, so two seeds would share an entry. **How to apply:** state what a memo's
key does not see beside the memo, give the reset its name, and never key on a type whose equality ignores part of it.

## A warning's trigger borrowed from a rounding class is not a survival criterion

The owner's answer at plan step 9d's interview put the large-step warning on the drift-kick body's design-term edge (q
= 0.25 per body step, where plan step 9b's class point lost its beam). Review lead R1-1 ran 280 bends 100 passes each:
q misses losses where the kick's gradient on the design vanishes (q = 0 at 1.0 rad in one step) and inside the edge
(0.6 rad in one step, q 0.216), fires on beams that live 1000 passes, and the nst it names can bring q inside while the
beam still dies. The message was rewritten to claim only the measured range, and a survival criterion became an owner
question. Lead R2-3 then found the first widening (any kick dipole) warning on a 1e-6 dipole field error of an `:exact`
bend, and its correction (|K0| >= h/2) silenced split dipoles that lose their beam (lead R2-11: 21 silent losses on the
reviewer's grid against 10): the term that separates them is the design's excursion from the curvature the exact map
does not carry, |h - b0|. **How to apply:** a trigger taken from a rounding class's edge is labelled as such; every
change to a trigger is re-run on the grid that found the previous defect, in both directions (silent losses and false
alarms); and a single element repeated many passes is its own optics: an `:exact` bend with a gradient is lost there
too, so a "lost after 100 passes" verdict needs the `:exact` twin as its control.

## A cheaper derivative route is checked on second derivatives too

Fix unit FX2 formed a dual's partials with the kernel's forms in the dual type: first derivatives within 6e-16 of the
256-bit dual's, a Hessian 1.5e-12 off at a weak bend near b0 = 2h, where the exact forms in the dual type give 1.9e-16;
the drift-kick body's partials in a Float64 dual read 1.4e-13 (its drift's turn against the kick's design term) and
needed a 128-bit dual. **How to apply:** a cheaper route to a derivative is measured against the exact one on the
Hessian and at the regime ties, not only on the gradient.

## Small lessons of plan step 9d

- **A subagent's report file may be refused; the coordinator saves it.** Four of the session's units and the review had
  their Write of a report refused by the harness and returned the report as their final message; the coordinator wrote
  each to the scratch directory the evidence is assembled from. A brief says where the report goes AND that the final
  message carries it in full if the file cannot be written.
- **The worktree guard's "git" check matches inside words.** A unit's heredoc containing `sigdigits` or `digits` was
  refused as a git command outside its worktree. Write such probe files with the Write tool.
- **A same-anchor merge took a shared `end` again** ("A same-anchor merge can take a shared `end` as context"): two
  units' testsets added at one anchor; the resolution kept both and re-added the lost `end`; the top-level testset count
  of both parents was compared to the merge's (113 + 1 + 3 = 117).
- **A unit's renamed helper breaks a sibling's caller** ("Two fixes that are each green alone can leave a seam between
  them"): unit SD replaced `_dk_dipole(elem)` by `_dk_dipole(kn, psi)` while the coordinator's warning, written on the
  base beside it, called the old method; a grep of the helpers both commits use, at integration, caught it before any
  run.
- **A log a spawned child writes is read after the child writes it, not after the spawn returns.** The heartbeat
  testset's spy `sh` logs each watcher start from the child; the fast lane under eight workers read the log empty right
  after the spawn (a flake the full gate had passed 33 minutes before), and a one-turn run's watcher can be killed at its
  release before its spy logs. A positive read waits, bounded, for the count it expects, and a short-lived child is held
  alive until it has written; forcing the race (a delay in the spy) is the red check.
- **The extracted runner does not load ForwardDiff.** A block that differentiates errors extracted on every tree; load
  it from a scratch environment through `LOAD_PATH` (`push!(LOAD_PATH, <env>); using ForwardDiff`) before including
  `test/run_extracted_testsets.jl`.

## A 256-bit reference built from the wider literal is the exact answer to another problem

The simplification note's measuring unit (2026-12-11, record
[`history/simplification_note_2026_12_11.md`](history/simplification_note_2026_12_11.md)) found that a Float32 row's
256-bit reference was built from the Float64 literals of the instance (`DriftSpec(L = 0.35)` is `0.35f0` on the arm and
`0.35` in the reference), although the triage's header said "every parameter widened exactly". On case L (8 cells, 20
turns) the Float32 arms read 199 ulps of scale from that reference and 107 from one built from the Float32 parameters:
the two references are 120 ulps apart, and the difference is the problem's own parameter rounding, which no kernel can
remove. **How to apply:** an exact reference of a precision-T instance is built from the parameters the T instance
holds (each rounded through T, then widened exactly), rule parameters, sources and tables included; check it by
building the reference both ways once and stating what separates them.

## A metric's scale is a decision: re-read every witness under a new one

Case L's distance from exact, in the class's metric (ulps of each coordinate's scale at the turn read), fitted neither
a linear nor a square-root law in the element passes (scatter x9 to x26): a coordinate's scale dips at some turn
counts, and every rounding made at the larger scale before reads hundreds of ulps of the small one. In a steady scale
the square root fitted (3.2 sqrt(P) in Float64), and the note adopted a causal one (the largest |c| over the turns read
so far). Its reviewer then found that this scale turned the R1-1 lens row, the note's named red witness, into 3.3 ulps
(its 840 had been the dip), and that a sliced order-4 line needed a per-pass factor of 22.5 in it: roundings made at
the line's intermediate scale, inside a turn, which a turn-end scale cannot see. The note's fix took the largest |c| at
every element exit (the sliced line 69 ulps, the factor 6.0 / 8.7) and made the lens rows the metric's witnesses, A in
it and red in today's. The second pass then re-read plan step 9d's Major R2-14 (the `:exact` body off the curvature
with a gradient, 66 to 8660 ulps of scale from exact at 3 turns): six of its 35 readings, the worst included, read A
in the adopted scale (px 6019 -> 11.8), the 3-turn scale dipping up to 512 times below an earlier turn end; a Major the
owner had taken into a batch was probably the old metric's. **How to apply:** a metric's scale is the scale the
arithmetic passed through, recorded inside the reference's own run; when a new metric is proposed, re-read every witness
and every recorded B under it before naming one, and state which disagreements it stops seeing.

## A B lives in a parameter range, not in a branch

The note's first instance rule kept one row per kernel branch an instance activates. Its review found the near-round
strong beams in Float64 beyond the exact bound from eta 4.4e-4 to about 0.1 (the plain Faddeeva difference's
cancellation, the host arm 9.05 to 0.92 of the bound, both Faddeeva algorithms alike), inside one branch, where no
regime row lay between eta 0.01 and 0.98, and the generic CPU-CUDA rule holding there (at most 9.0 x envT): only the
exact check sees it, and only at parameters a row reaches. **How to apply:** an instance set the exact check judges is
chosen by the parameters a formula's conditioning depends on (a scan across them, rows kept within a factor of two of
their bound), not by the branches alone; a branch-based row rule is a coverage floor, not the set.

## A test's cost includes its first compile

The note's gate estimate priced the new instances by their runs. Its reviewer timed the first CUDA call of the case-L
lines the note added: 50 to 63 s at 8 cells and 270 to 374 s at 32 cells per precision (the second call 0.004 to 0.075
s), enough to make the new worker the gate's critical path and to bring `validation/tracking_backend_consistency.jl`
within a few minutes of its 1800 s guard. **How to apply:** price a new instance with its first call on every backend
it runs on (a fused CUDA line compiles once per shape and precision), and give the estimate as compile plus runs.

## Small lessons of the simplification note's session

- **One algorithm on both backends fixes their agreement, not their accuracy.** The device's Weideman form run on both
  backends brought CPU against CUDA on the elliptic beams from 228 to 1332 ulps of scale down to 2 to 10, and moved
  neither arm's distance from exact (229 to 1345): "A comparison between backends is blind to an error they share",
  seen from the other side.
- **A "no route" list is a list of untried seams.** The triage's rows with no 256-bit reference (the strong beams, the
  drawing kinds, the turn-table cavity, the runtime rf rows, the particle tunes) were all routed by probe-only methods
  in one unit's session: three seams for the strong beam, one for every draw (the arm's own draws widened exactly),
  two for the turn table.
- **A design note's measurements and its review run in parallel with the writing, not after it.** The author drafted
  every section that did not need the measuring unit's numbers with marked placeholders while the unit measured; the
  coordinator extended the unit's brief mid-run when the draft's proposal (lazy envelopes) needed a number the brief
  had not asked for.

## A code constant a kernel converts per precision is a parameter of the T instance

The rounding simplification batch's census (2026-12-11, unit U0, record
[`history/simplification_batch_s1_2026_12_11.md`](history/simplification_batch_s1_2026_12_11.md)) read the per-pass
need k on Float32 order-4 lines rising with the turns (case L: 9.05, 14.5, 25.7, 31 at 1, 3, 10, 20 turns, against a
flat 6.35 in Float64), with every stored parameter already rounded through Float32 in the 256-bit reference. The
cause was a constant the widening could not see: the order-4 kernels form their steps as `T(_FR_D1) * hstep` from the
Float64 Forest-Ruth constants, so the Float32 arm integrates with rounded coefficients while the reference widens the
Float64 ones; with the reference's coefficients rounded through Float32 the need fell to 6.35, 5.7, 5.42. A
coefficient set rounded one by one is a different integrator, and its difference from the exact one grows with every
pass, not with the arithmetic. **How to apply:** before an exact reference judges a precision T, list every
`T(<constant>)` the kernel forms from a wider literal (integrator coefficients, `SQRTPI`, `SQRT2`) and decide for each:
the kernel forms a set that is consistent in T, or the reference rounds it through T and says so; a residual that grows
linearly with the passes on one precision only is the first sign.

## A survival verdict at compile keeps its own memo

Unit U6 of the same session put the large-step warning on a survival criterion that tracks a probe through the magnet
and through twins built only to judge it (the `:exact` twin, the remedy's step counts). Forming those twins' designs
in the shared design memo moved the hit and miss counts plan step 9d's memo testset pins (four failures in
`only=elements_tracking`); forming them unmemoized doubled a warned magnet's compile. A private memo for the judging
magnets (`_DK_SURVIVAL_DESIGNS`, selected by a scoped value) kept both: the public memo still means "the designs of
compiled elements". **How to apply:** an auxiliary computation at compile that builds objects of the same kind as the
compile's own gets a memo of its own (same lock, same bound), so a pinned count of the public one keeps its meaning.

## Threaded BigFloat code can deadlock in MPFR's constant cache

Unit U2 of the rounding simplification batch's first session (2026-12-11) ran the triage's 256-bit references on 16
threads; the process went to sleep at 0 % CPU inside the strong beam's 512-bit check and stayed there for hours. MPFR
keeps process-wide caches of its constants (pi, log 2, ...) that grow under MPFR's own lock when a higher precision first
asks for them, and the growth reallocates through Julia's allocator, which can start a garbage collection; a thread
blocked on MPFR's lock never reaches a safepoint, so the collection waits for it and it waits for the lock. The cure is
to fill the caches at the largest precision the run will use (max(4096, 4p) bits) on one thread before any worker
starts (`_with_exact_reference`). **How to apply:** any threaded BigFloat computation raises the precision only after
warming MPFR's constants at that precision on the main thread; a BigFloat run that sleeps at 0 % CPU is this first.

## Small lessons of the rounding simplification batch's first session

- **A generic interface resolves to one procedure: cite the one that runs.** Unit UF read PTC's face map through the
  generic `FACE`, which resolves to `NEWFACER` (an exact-form map that also moves x and z), not to `FACER`, which the
  design note cited; the dipole the faces read was the same, the map was not (a row of its own).
- **A wait loop whose pattern is in its own command line never ends.** `until ! pgrep -f "probes/lattices.jl"; do
  sleep 15; done` matches the shell running it, so a unit's watchers outlived the unit (stopped by hand). Use a pattern
  the loop's own text cannot match (`pgrep -f "[p]robes/lattices.jl"`) or wait on a pid.
- **A Major read in one metric is closed by the census in the next.** R2-14 (plan step 9d's `:exact` body with a
  gradient, 66 to 8660 ulps at 3 turns) read 0 of 35 B in the element-boundary scale on both arms, the CUDA arm's
  distance included for the first time: the earlier lesson's "re-read every witness under a new metric" bought a unit
  of work (U5's rewrite) back.
- **A stopping rule relative to the sum never holds when the sum is zero.** The 256-bit w(z)'s Dawson form stopped
  when a term fell below 2^-(p+20) |sum|; at z = 0 every term and the sum are 0, so `<` never held and the validation
  script sat in the loop for 21 minutes. A relative test needs an absolute floor or an exact-zero exit.
- **A probe of 16 particles loses none.** The census verified every reference on 16 particles; the composed line loses
  895 of 2000 to its aperture, and the first BigFloat w(z) threw on the lost particles' NaN. A check of a route's
  arithmetic runs at least once on a beam that loses particles.

## A file that stops at its first failing unit hides every unit after it

The rounding simplification batch's second session (2026-12-11 and 12, record
[`history/simplification_batch_s2_2026_12_11.md`](history/simplification_batch_s2_2026_12_11.md)) had three units' "green" rest on testsets that never ran. A suite file
stops at its first failing top-level testset, and the accounting names the rest "not run": unit U3 ran both rounding
files on its tree, saw them red only on the misaligned-marker rows (a known red, another unit's), and reported the
declarations' witness and outside rows green; that testset sat after the red one and never ran, and it held a
hand-copied count (`length(regimes) >= 12`) that U3's own removal of a declaration had just made false. The same early
stop hid 81 of 156 `elements_tracking.jl` units for most of the session behind four announced reds of a testset
another unit was about to remove. The reviewer found both (lead RV-1). **How to apply:** a known red in a file is not a
license to read its later units as green: read the accounting's "exactly-once violations" and name the units it lists
as not run; when a unit's change touches a testset placed after a known red, run that testset extracted; and a
tripwire's floor is derived from what it checks (here the witness table already tied every regime), never a count.

## A unit that removes one of two merged causes re-reads the declaration that remains

Unit U1a derived the near-round strong beam's declared bound (8192) from 1029 ulps read while the device algorithm's
declaration was merged into the same op; unit U3 then replaced the device's w(z) and removed that declaration, and the
near-round bound stayed, eight times what the rule gives on the new tree (worst 145.6 ulps, rule 1024), its witness at
1.03 of the exact bound (lead RV-3). A bound measured with two causes acting is the larger cause's. **How to apply:** a
unit whose change removes a cause, or moves a kernel a declaration reaches, re-reads every declaration on the ops it
touches by the declarations' own rule, and its report lists each with its old and new bound.

## A stored design is of the design's size: an eps change in its integrator shows whole

Unit U5 made the Float32 order-4 integrator's Forest-Ruth coefficients consistent in T. Forming the bends' stored
designs with the element's own rounded set made the Float32 drift-kick pins three to five times worse in one pass (k1
1.0 at nst 3: 41.5 ulps of scale against 7.82): the design orbit is of order the bend angle while the beam is of order
1e-4, so an eps(Float32) change in the design's step lengths lands on the beam undivided. Forming the design with the
working type's consistent set in 256 bits gave 7.64. **How to apply:** a quantity computed once at compile and
subtracted from a small beam is judged at the beam's scale: form it exactly (in 256 bits, with the coefficients the
kernel will use) and measure a change to it on the beam's coordinates, not on the design's.

## A verification that nudges every input at once cannot see a narrowed term

The 256-bit reference counts only when verified: every leaf a BigFloat, a 2^-180 relative nudge of the inputs moving
the output by less than 2^-100, a 512-bit run agreeing. A reference whose BigFloat w(z) went through the arm's Float64
function passed all three (lead RV-2): the identity part of each coordinate carries the nudge, so a term that responds
with exactly zero is hidden under it, and the 512-bit run shares the same code. The reviewer's trial separates them: one
input coordinate at a time, nudged at two sizes 2^140 apart, each output's response compared with the other's (genuine:
|log2(ratio) - 140| <= 2.4e-10; narrowed: 10.6 to 13.1). **How to apply:** a precision check perturbs one input at a time
and checks the response's linearity, not only its size; a check that shares code with what it checks inherits its
defects.

## Small lessons of the rounding simplification batch's second session

- **A subagent's report is its final message.** The harness refuses a subagent's write of a report file under `/tmp`;
  the coordinator saves the final message beside the unit's evidence.
- **A wait loop for a run the unit later stopped never ends.** Unit U3 stopped a suite run to rebase and left three
  shells polling its log for the run's last line; as with the first session's U6, the coordinator stopped them.
- **A tree copied under the main checkout reads the main repository's git.** Unit U5 ran suites from copies under
  `result/`; when `main` moved mid-run the suite's accounting reported a commit mismatch with every row green.
- **`muladd` folded at compile and fused at run time can differ by one ulp.** Unit U3's literal-argument test of the
  Horner steps read one ulp off the run-time value; `fma` gives one result in every context.
- **A top-level `for` loop runs in the world age it started in.** Unit U3's first cost probes redefined a method inside
  such a loop and measured the original under every variant's name (equal hashes): `@eval` and `invokelatest`, or one
  process per variant.
- **Accuracy in Float32 bought with Float64 arithmetic costs several times on a consumer GPU.** Unit U3's Float32 w(z)
  evaluated in Float64 kept Float32 within the exact check and made a Float32 strong-beam turn 4.3 times slower on the RTX
  4500 Ada (Float64 unchanged): measure each precision's device cost before choosing the evaluation precision, and give
  the owner the trade.
- **`only=` names a suite file without `.jl`, and a suite run reads the working tree.** The coordinator's first check of
  the rounding files exited at once on `only=rounding_float64.jl`; an unindexed document added to `docs/` while a suite
  runs turns its architecture check red, and a commit mid-run its accounting: draft in scratch, commit between runs.

## An edge read off a few scan points is not an onset

Unit F2 of the simplification batch's third session moved five declared guards to the first B its scans read (a pitch of
0.1 mrad, an offset of 0.5 mm, skew content of 0.03, eta 0.08, 64 steps). The second review pass found a B undeclared just
beyond each, on magnets the scans did not use (a 3 m quadrupole pitched by 1e-7 already reads 5.3 times the bound) and
between the scan's own points (the 1 m body at 50 to 62 steps: B at five of seven counts, A at the two between): the B is
not monotonic in the guard's quantity, and its size grows with length and strength. Instances the base declared read red.
Unit F7 returned the edges to the base's with the factor between the bound and the inside readings stated, keeping a
narrower edge only where a dense scan of long and strong magnets read every instance beyond it at most about 0.8.
**How to apply:** narrowing a guard is a claim about every instance beyond the edge; it needs a dense scan over the
longest and strongest magnets of the regime, not the scan that found the B; by default keep the wider edge and state the
factor.

## A calibration measured through an approximate function calibrates the approximation

The near-round switch's Float64 conditioning factor (nominal 64, observed 40.53) was meant to measure the Faddeeva
difference's cancellation; the second review pass found it measures the truncation of Johnson's continued fraction with
his fitted term count (up to 23.5 eps at 20 <= |z| < 160, where the switch evaluates): one more term and the observed
factor falls to 3.84 and the calibration script's floor goes red. **How to apply:** before a measured constant is read as
a property of the physics, check that the functions it is measured through are accurate in the region it samples (a
denser grid there than the function's own validation used).

## A Float32-accurate function in Float32 arithmetic: find where the rounding is made, then compensate only there

Unit F6 replaced the Float32 strong beam's w(z), evaluated in Float64 at a 4.3 times slower GPU turn, by an algorithm in
Float32 arithmetic. Step 1 separated the error's sources on the failing rows: w's own Float32 rounding (3.4 to 4.7 eps),
amplified about 1/eta by the near-round difference, was the whole of it; the switch needed no change. A shorter Weideman
form (N = 22, its coefficients for its own L computed in 512 bits) with error-free pairs only at the last 8 Horner steps,
the reciprocal and the final combination reads 0.4989 eps (the Float64 evaluation 0.4954) and is cheaper on the GPU than
the plain N = 40 form (0.20 against 0.35 ns per kick). The GPU compiler contracted a plain product feeding an add into an
`fma` even inside the error-free transformation (28 of 236,683 points one ulp off the host): written `fma(a, b, 0)` it
cannot. **How to apply:** locate the dominant rounding before choosing a precision; compensate there; on the device write
every product of an error-free transformation as an `fma` with a zero addend; and test host-device agreement bitwise on a
dense grid.

## A check that reads a CUDA quantity needs a run without CUDA before the push

Unit F2's declared-bounds tripwire held each cause's CPU-against-CUDA bound to twice the rule computed from the suite's
own CPU-against-CUDA readings. Every run of the session, the units' and the gate's, had CUDA active; CI's runners have
none, so the readings were absent, the rule 0, and the assertion `32768 <= 0` turned CI run 528 red and stopped both
rounding files there (13 later testset units unrun). The local gate is green on the CUDA path only, CI on the CPU path
only: a new testset that reads a CUDA result is covered by neither until both have run. **How to apply:** when a session
adds or changes a check whose inputs come from the CUDA arm, run its suite file whole with `CUDA_VISIBLE_DEVICES=`
(CUDA.functional() false, as on CI) before the push, and give the check a named, visible skip where its reading cannot
exist, never a comparison against an empty reading.

## Small lessons of the rounding simplification batch's third session

- **A one-sided large step mis-reads a phase-sensitive genuine map.** Unit F1's per-coordinate nudge first stepped one
  way at 2^-40: a genuine thin crab cavity at 50 THz read 1.04e-6 against a tolerance of 2^-20 and was called narrowed;
  the central difference reads genuine RF and crab cavities from 1 GHz to 100 THz at most 8.0e-11.
- **A compile in the unit's own depot while a suite's `core.jl` runs turns core red.** Unit F6's probes recompiled
  Octopus in its depot during a suite run: core's "The module precompiles without overwriting its own methods" went red
  and its 19 later units did not run. One process per depot compiles at a time.
- **A commit or a rebase in a worktree voids the suite run reading it.** Unit F1 lost two runs: a commit mid-run (the
  accounting's commit mismatch) and a rebase mid-run (two exactly-once violations). Run suites from a detached worktree of
  a commit, or change nothing until they end.
- **A validation script run as a script has no package directory.** Unit F3's backend-script change read a source file
  through `pkgdir(Octopus)`, which is `nothing` when the script includes `src/` itself; its synthetic runs had loaded the
  package and missed it. Read files beside the script through `@__DIR__`, and run the script the way the gate runs it.
- **A unit rebased onto the coordinator's commit fast-forwards.** Unit F3 rebased onto the coordinator's ledger commit;
  cherry-picking its range from the old base began with that commit and stopped empty. Check `git merge-base
  --is-ancestor main <branch>` first and fast-forward when it holds.
- **A declared bound is absolute while X scales with envX.** Unit F7 found a strong translated quadrupole at 0.83 of
  C_A max(envX, 1) (envX about 400) beyond the translation declaration's 4096: a declaration can be stricter than the
  undeclared rule. A row records it; read a declaration's bound against X's on large-envX instances.
- **A limit justified by the critical path expires as the suite grows.** The parallel gate's cap of 8 workers was set
  when the suite summed to less than 8 times its slowest file; at 292.6 worker-minutes against 27.5 the gate waited on
  it (37.3 min at 8, 29.5 at 11, 27.9 at 16 on one tree). Derive such a limit from the measured minutes it rests on, and
  print the derivation, rather than writing its value.
- **The harness refuses a subagent's report file in its worktree too.** Every unit's report but one came back as its
  final message only; the coordinator saved each from the unit's transcript beside its evidence.

## A limit is the formula's only once every approximate function in it reads exact

The third session documented a wide Float64 strong beam reading B at every eta as the Faddeeva difference's cancellation
near the axis, and unit W of the fourth session first kept it as a documented limit beyond the near-round range. The
third review pass read the same beams with the 256-bit w correctly rounded in place of the Float64 one: 3.05 to 31.9 of
the bound fell to 0.49 to 4.14, the witness at eta 0.3 to 0.956. Weideman's form, accurate to 4 to 6 eps everywhere,
was the cause where |z| < 1, and the difference only amplified it. A Maclaurin series there removed the limit outside
the near-round range. **How to apply:** before a B is documented as a limit of the formula, read it once with every
approximate function the formula calls replaced by its exact value (an `@eval` in a probe process); what remains is the
formula's, what goes is the function's, and a function's fix is usually cheaper than the formula's rewrite.

## A bound taken from the worst instance of a cause applies to its best

Four times in the fourth session a declared bound, correct by the census's rule for the instance that set it, held
instances of the same cause that read far less, so a defect there passed: the pitched frame's CPU-against-CUDA 16384 at
any pitch (a planted 4096-ulp device defect at 1e-6 rad passed; the base caught 256), its exact 32768 at any pitch
(slightly pitched magnets reading 1.6 to 64 ulps held at 32768), the near-round cause widened to x, y and pz at 2048 for
one wide beam (21 rows reading 1 to 4 ulps there), and the solenoid band's 16384 from a 0.1 m magnet (long solenoids
reading at most 465). Each was split on the quantity its reading follows: the pitch's quantum, the beam's core radius,
|ks|. **How to apply:** a new or widened bound is read against the best instances it covers, not only the worst; when
they differ by more than the rule's factor of four, find the quantity the reading follows and split the cause on it, or
scale the bound by it.

## A declaration on an element changes how every line holding it is judged

Unit D declared a CPU-against-CUDA bound for the pitched frame from a pitch of 6.1e-5. The reader's member rule, written
when only the quarter turn declared one, turns G NOT JUDGED on any line holding a member with such a bound, so every
misaligned lattice with a typical pitch would have lost G on every element; no row of the set is such a line, and the
suite stayed green. The reviewer's planted defect on a pitched FODO cell found it. A floor (the line's G bounded by the
larger of its own envelope and the members' declared bounds) kept the base's sensitivity. **How to apply:** a
declaration that adds a CPU-against-CUDA bound, or any member-level verdict, is checked on a line holding the member, with
a planted defect, before it lands; a member rule written for a rare cause is re-read when the cause becomes common.

## A survival check on the bare element misses what its placement does

F7's translated strong quadrupole, the third session's witness for a declaration stricter than X, was a dying beam: the
survival check tracked the bare magnet while the offset pushed the beam into it, so the row was read at 2 turns while
298 of 400 particles were lost at turn 2, and its "envX about 400" was the blow-up. Read on the magnet as tracked, the
same instance reads 6.68 ulps at its one turn. **How to apply:** a check that decides which turns or which instances are
judged runs on the element exactly as the line tracks it (misalignment, tilt and any wrap), and a probe that prints "ok"
from the violations alone also reads the losses check.

## Small lessons of the rounding simplification batch's fourth session

- **A warp that straddles a branch pays for both sides.** W's Maclaurin series below |z| = 1 made the elliptic Float64
  GPU kick 40% slower (4.41 against 3.15 ns); the reviewer sorted the particles by side and read 2.94 against 3.21: the
  series alone is cheaper. Time a device branch on unsorted and sorted inputs before reading its cost as arithmetic.
- **`Base.tail` of a long tuple compiles to a dynamic call on the device.** A 39-coefficient tuple walked by `Base.tail`
  failed `@cuda`'s IR check (`argtail`); a loop over the whole tuple from index one compiles.
- **A reviewer reading a unit's working tree shortens the loop.** Two of the four Majors were sent to their units from a
  preview of uncommitted work, while the units still held the context to fix them; every Major and Minor was fixed before
  its unit landed.
- **A unit that knows both intents resolves the conflict.** D and S edited the same docstring list and witness table;
  rebasing each onto `main` by itself, after the coordinator's trial cherry-pick named the conflicts, cost the
  coordinator no hand merge.
- **A suite run's tree goes outside any checkout.** The reviewer's preview tree under `result/` read the main checkout's
  HEAD in the driver's recorded-commit check, and a unit landed mid-run: one false red. (The second session's lesson,
  met again by a reviewer.)

## A cause that one member of a line declares can hide what no cause names

The faces' offset session (2026-12-13, record [`history/faces_offset_horner_2026_12_13.md`](history/faces_offset_horner_2026_12_13.md)) set out to remove a cause that bounded z
alone (a pitched frame's faces' offset), its B gone once the offsets were formed from small quantities. The reviewer
read the instances the cause reached as the suite reads them and found misaligned beam lines holding bends whose x and
px read up to 47 of X with no cause naming them (lead RV4-4): Float32 read them RED already, Float64 read "ok" only
because the z-only cause, fired by any pitch and by the rounding-noise pitch sine of an offset-only girder, made the
girder a line with a declared member, and the reader's member rule turns X off on every coordinate of such a line. The
removal would have turned them RED; no row of the instance set was such a line, so the suite would have stayed green
either way. Unit F gave those lines a cause of their own before the removal. **How to apply:** before removing (or
narrowing) a cause, read every instance it reaches with the cause gone, lines holding the element included, and give a
B the member rule was hiding a cause of its own first; a line whose only declared op is its wrap is judged by the
member rule on every coordinate, not only the ones its cause names (the row "A misaligned line's declared wrap silences
X on all its coordinates").

## A fix for divergent warps is paid by the warps that never diverged

Unit H measured one Horner loop over per-lane coefficients for the Float64 w(z), meant to remove the 40% the near-origin
series costs an elliptic beam whose warps straddle |z| = 1. Every variant removed it (-27 to -28%, near round up to
-20%), and every variant was slower, beyond the spread, on the wide beam whose particles all take the series (+0.7 to
+1.5%): those warps had nothing to remove, and a per-lane selection adds work to each of their steps. The owner's rule,
faster on every fixture, kept the code. **How to apply:** time a branch-free or unified rewrite on the inputs where
every lane takes one side, as well as the mixed ones, and on the device clock (CUDA events): the wall clock of a long
probe process carried a host-side state of about 3 ms per call that came and went between blocks.

## Small lessons of the faces' offset session

- **A 256-bit reference computed through the code under test checks its rounding, not its algebra.** F's first red-first
  test compared the new delta's frames with the same delta in BigFloat; a delta composed in the wrong order passed 4074
  of 4075 assertions and one without its cross term all of them (lead RV4-1). Its references now avoid the delta: the
  rotation matrix minus the identity in 256 bits, and the base's difference of the faces.
- **Removing a cause's B moves the beyond rows too.** Two rows asserting an undeclared B beyond the pitched frame's 10
  mrad edge had read z, the faces' offset; with z fixed they read no violation and the declared-classes testsets went red
  (unit F's first run). A beyond row is re-read with the cause it borders.
- **A helper that reads a declaration meets `nothing` once a cause can disappear.** The pitched frame's CPU-against-CUDA
  helper took a removed cause's declaration as given and threw a MethodError that stopped `rounding_float64.jl` with 9
  units unrun (unit F's second run): every reader of a declaration takes "none declared" as a value.
- **A bound narrowed to the worst instance of one cause can fall under the rule where causes merge.** Unit F's Float32
  curved bound 65536 -> 32768 left a pitched curved frame's px, where two causes merge, 3.1 times inside the bound
  instead of the rule's four (lead RV4-10); the merged coordinate is read as its own instance set.

## A "recorded" baseline is a file someone can open

The faces' offset session's handoff named the crab-noise example and validation as the turn-value redesign's bitwise
preservation baseline and said "the crab-noise baseline's digests are recorded". The turn-value note's survey (the
session of 2026-12-13, record [`history/turn_modulation_redesign_note_2026_12_13.md`](history/turn_modulation_redesign_note_2026_12_13.md))
looked for them: `validation/crab_cavity_noise_response.jl` computes its FNV digests at run time and compares within
the run, the example's suite lane runs the script with no digest check, and the only committed bitwise digests of
modulated runs were the API migration preservation instrument's white-noise fixtures. A redesign started on the
handoff's word would have had nothing to compare its pink, table and spectral runs against once the old code was
gone. **How to apply:** before a plan names a baseline, open the committed file of its numbers and the harness that
regenerates them; a check computed and compared inside one run is a property test, not a baseline. If the file does
not exist, recording it on the tree before the change is the plan's first stage.

## Small lessons of the turn-value note's session

- **A probe's closure over a non-const global measures boxing.** The note's cost probe first timed closures reading
  untyped globals: 64 to 112 B per call and up to 8 times the time (the RF cavity's typed rebuild 46.3 ns against 5.5)
  where the typed calls allocate nothing. Time inside a function, or over `const` bindings, before quoting a cost or an
  allocation.
- **A `.jl` file under `docs/` changes the session's gate class.** A design session whose evidence holds a script is no
  longer "markdown only" (`AGENTS.md`'s matrix: the full gate); this session kept its probe's source and output inside
  a markdown evidence file, so the tree it pushed stayed markdown-only and the owner's approval of a fast-lane push
  held.
- **A constructor that accepts a spelling may not keep it.** The note's draft put the ramp's program on the beam because
  `Beam(...; reference = ReferenceParticle(; E0 = @knob_expr(...)))` is accepted; the beam resolves the knob at
  construction and stores a number (`_numeric_reference`), so the program would have been lost (the review's
  Critical lead, RV5-1). A design that moves where a value lives reads what the object stores, not what its
  constructor takes.
- **A design's example code runs against the language's refusals.** The draft's `phi0 + WhiteNoise(...)` would have hit
  the deliberate refusal of eager arithmetic on knob expressions (audit U14-7, pinned): an example in a design note is
  checked against the refusals of the layer it extends, or marked as proposed syntax with the question it raises.
- **CI's per-file minutes move 20 to 40% between runs of the same code.** Runs 532 and 533 (2026-12-13) tracked the
  same `.jl` tree (the second commit was markdown only): `mpi.jl` 63.2 and 43.3 min, `elements_tracking.jl` 26.0 and
  18.4, `rounding_float64.jl` 20.6 and 25.3. A per-file change inside that spread says nothing about a commit; compare
  local timings on a pinned node, or several CI runs.
- **A per-kind list of what may vary is a hand-copied list.** The note's first draft declared turn-variable parameters
  kind by kind; the owner's "every field" showed the set was already in the metadata (`ParamMeta.type`), and the
  revision derives it with a tripwire, as the invariant on hand-copied knowledge asks.
- **A host cost you did not suspect can sit beside the one you measure.** Asked to measure the per-turn rebuild of
  turn-modulated elements, the end-to-end probe found a Float32 CUDA turn 4.7% slower with 50 of them, of which the
  rebuild was 15.6 us of 224; the rest was the launch converting the line into kernel arguments on the host, 104 us
  for the plain line and twice that with wrappers (probe A). Time the whole turn modulated against plain first, then
  attribute the difference part by part, before optimising the part you were asked about.

## A knob declaration returns a live reference (2026-12-20)

The first arithmetic example in the [turn-value review](history/turn_value_decisions_2026_12_20.md)
assumed a declaration bound a Julia variable. The macro returns a `KnobRef`
(`src/knobs/Knobs.jl`, `@knob`). Capture that result with
`V0 = @knob rf.voltage = 1.0e6`. A namespace read such as `rf.voltage`
gets a number for a static knob, so using that number in a deferred
expression would freeze the voltage. Test the distinction by moving the
knob after building the expression. Arithmetic on live references is
planned for stage 1a.

## Standing decisions, deliberately not being done

Closed with reasons; reopen only if the stated condition changes.

- **Named turn-value outputs** — indexed selection (`v[i]`) is sufficient
  for shared sources. The [owner's decision](history/turn_value_outputs_2026_12_25.md)
  closes the proposal for `v.x` in D13.

- **Soft-fringe solenoid** — only Elegant has one and it is a field-map
  integrator, not a portable analytic model. Revisit if a fringe-region study
  appears.
- **`pz` fail-fast gap** — accepted because production runs use
  `allow_lost_particles`; the conditions that would reverse it are recorded in
  the archive.
- **Node-solve caching / the ~1e-4 interpolation floor** — closed negative,
  twice: it introduces more error than it removes.
- **Deriving the beam-beam-mediated vertical response ratio** (0.205 of the
  horizontal emittance growth rate under horizontal crab phase noise; the
  crab-cavity noise theory note, section 4.5) — owner decision 2026-10-18: a
  physics research problem, not Octopus development. The validation keeps the
  measured ratio as an explicit input; the row is in the archive.
- **Nightly scheduled jobs on the shared 128-thread box** — the 2026-08-07
  system-manager directive stands; benchmark and nightly scripts ship inert
  and opt-in per machine, and nothing unattended writes to shared history.
- **`AGENTS.md` carries stable invariants and routing only** (2026-09-03
  restructure, owner decision). Dates, campaign identifiers, directory
  counts, and incident narratives live in generated registries, this file,
  the Measured Lessons, and `docs/history/`; procedures live in
  `docs/guides/`, one guide per routing row. A fact that will age does not
  go in the entry point; a tripwire test replaces any hand-maintained count.
  Reaffirmed 2026-12-08: the owner declined the rounding policy's proposed
  invariant and routing row, `AGENTS.md` serving as the entry point; a
  policy is reached from the guide its work already routes to and from
  `docs/README.md`.
- **Automatic beam definitions and machine-level reference particles on the
  `Machine`** (owner decision 2026-11-26, R1 of
  `design/machine_description_followups.md`). The machine holds lattices
  and shared knob roots; a beam is a run object built on a
  `ReferenceParticle`, and each lattice carries its entrance reference.
  Reopen when a consumer needs a beam described by the machine; the beam
  receipt in the run artifact comes with it (the deferred row of
  `todo.md`, 2026-11-27). Superseded in part on 2026-11-29: user-selected
  saved data, including beam keyword definitions, is authorised by
  `design/machine_description_composition.md`. Tracking still constructs
  the live beam, and the reference remains the lattice's. Planned revision
  agreed 2026-11-30: [the API design](design/api_reference_and_task_interfaces.md)
  moves the authoritative live reference to Beam and adds an optional live
  lattice beam attachment, with explicit analysis/export context. This is not
  implemented; the current lattice reference remains until that migration's
  stages land. Landed in part 2026-12-02 (stage 4 of that design): the beam
  carries the live reference as its one physical record and a `Lattice`
  carries none (`Lattice(...; reference = ...)` is refused by name with both
  remedies); a design reference is saved data of the machine,
  `data[:design_references][:NAME]`, and the snapshot is written in format 3,
  an older file's lattice reference reading only through
  `migrate_references = true`. The optional live lattice beam attachment and
  the explicit analysis context remain stages 5 and 6.
- **Element templates and libraries inside TOML** remain Julia abstractions,
  through `include`, `using` a library module and the class form on friendly
  constructors (`design/machine_description_followups.md`, R10 to R12,
  owner decision 2026-11-26). That decision's separate prohibition on source
  includes was reopened by the owner on 2026-11-29 for hand-authored files:
  source includes and split export are implemented under
  `design/machine_description_composition.md`. Resolved run snapshots stay
  self-contained and preserve the selected line hierarchy; the TOML stores
  explicit definitions and references, without a template language.
- **A deprecation period for replaced spellings** (owner decision 2026-12-05,
  [`history/owner_decisions_2026_12_05.md`](history/owner_decisions_2026_12_05.md),
  decision 6). While Octopus is small, a replaced spelling is removed in the batch that
  replaces it and refused by name with its replacement; existing scripts are migrated, not
  kept running. Supersedes the deprecate-and-keep condition of 2026-11-22 (the lesson "A
  deprecation keeps the code" above). Reopen if Octopus gains users whose scripts the
  owner does not migrate.
- **A removal verb for collision markers, collision-owned IP geometry and boosts, a JSON projection of the machine
  snapshot** (owner decision 13 of 2026-12-05, closed with their reasons 2026-12-09:
  [`design/machine_description.md`](design/machine_description.md), the addendum after D18, (c)). A marker outside a
  strong-strong task is inert and counted, and the keyword line form removes one; the boost-element pair placed in
  each beam's line is good enough; the TOML snapshot is the one machine-readable format. Reopen: a second use for a
  `without_entries`; a tilted ring whose beams need a roll before the half-angle boost (a theory note first); a
  consumer that needs JSON and cannot convert the TOML.
- **Physics studies in the Octopus ledger** (owner decision 2026-12-05, same record, section
  4). A study that uses Octopus (the crab-noise production study is the first instance) is
  the owner's research, not Octopus development: it gets no `todo.md` row, and the ledger
  tracks only the tooling it needs. Same footing as the 2026-10-18 ruling on the
  beam-beam-mediated vertical response ratio above.

## Match Julia flags when comparing particle digests (2026-12-20)

The [turn-value baseline](history/turn_values_stage0_2026_12_20.md)
repeated on CUDA with the same flags. Between `--check-bounds=auto` and
`yes`, the initial RF beam already differed in 33 of 129 horizontal positions
in Float32 and 25 in Float64. Each run retained its own transverse input
coordinates exactly. The noise and realised strengths agreed. Compare initial
state first and keep the gate's internal checks separate from the standalone
reference. A requested backend also belongs to a specific consumer. A CUDA
tracking run can legitimately record a host collective.

## A turn's local reference belongs to one placement

The [stage 1a review](history/audit_turn_values_stage1a_2026_12_20.md)
placed the same physical ring cavity on both sides of an accelerating
cavity. Looking up the spec by identity gave its first occurrence the
second one's energy. A downstream-only test missed the error. Bind local
references in chain order, and compare the repeated placement against
fresh numeric construction. A bare representation lacks a beam reference
but still has adjacent cavity declarations to compare on each turn.

## Host identity and device arithmetic need separate checks

The [Gaussian launch probe](history/turn_values_stage1a_2026_12_20_evidence/covariance_launch.jl)
held the beam, workspace, covariances, slice vectors and initial particles
fixed. A device branch covering both zero and nonzero coupling rounded
some positions differently from the corresponding specialized kernels.
Vary the argument type separately from its numbers. When one host type
can select multiple kernels, preflight all of them before the first launch.

The same stage's [allocation probes](history/turn_values_stage1a_2026_12_20.md)
also found that writing a wrapper with host references into a mutable slot
can allocate on every assignment. Keep the wrapper as the input and store
the bare realized element inline. Measure the row, the segment update and
the launch conversion as well as complete turns. A timer stopping after
the row omits the last two costs.

## File comparison must work before knob installation

The [stage 1a gate](history/audit_turn_values_gate_followup_2026_12_20.md)
caught a snapshot change in a read-only tool. Normalizing aliases in
`machine_diff` decodes a value, folds the name and writes the value
again. Live lookup on that last step rejected two matching files with a
knob the Julia session had never installed. Test both directions with a
fresh name, including a structured expression and an invalid operator.
Verify that neither the registry nor its epoch changed.

## A turn can change a magnet's runtime type without changing tuple length

In [turn values stage 1b](history/turn_values_stage1b_2026_12_21.md) a
quadrupole with zero field lost its multipole tuple at compile. Other
inputs switched on a curved potential, a face or a different body design.
Derive the possible layouts from fixed settings and live slots, then test
the transitions with zero, nonzero and cancelling fields. Compare each
selected map against independent numeric construction. A kernel with
several layouts may round differently from a specialized kernel even
when the host fields match. Record that comparison separately and keep
the timed arms on the same layout.

## A reference check belongs to an adjacent pair

The [stage 1b review](history/audit_turn_values_stage1b_2026_12_21.md)
found that two declarations could each agree with the beam and still
disagree with each other. Comparing directly with the beam also rejected
a valid downstream declaration when the preceding link had lower precision.
Keep the beam at the entrance, compare each following link with the
previous exit using both input precisions, and check the same cases under
a program. An empty single-pass window has no exit kick. Check the
recorded row and the current beam after cleanup on both task types.

## The realiser and the recorder must agree on which input survived

In [turn values stage 2](history/audit_turn_values_stage2_2026_12_21.md)
one table supplied both a Gaussian beam size and its bunch length. A
placement override replaced the length. The table was still a live input
to the size, so checking the expression's identity alone let the recorder
describe the old length as live. Read the effective spec first. Consult
the original constructor only for inputs consumed by a derivation that
the effective spec no longer contains. Test a shared input with one use
overridden and retain the other use in the same test.

## A turn plan is part of a numerical comparison point

The [stage 2 rounding check](history/turn_values_stage2_2026_12_21.md)
found that a compiled nominal cavity lost the stream id from its printed
key when source ownership moved to the plan. Three pairs of different
calculations then compared equal, including a lane change and an
amplitude multiplier. Key the measured point on both the nominal line
and the plan's input registers, source definitions and operations.
Exclude working storage that changes each turn. Compare two independent
builds as well as a changed input on an unchanged nominal line.

## Compare the calibrated line with the bound task

The [stage 2 gate](history/turn_values_stage2_gate_2026_12_21.md)
caught two CUDA comparisons that lost their classification even though
independent builds of the line agreed. The measurement reads a task
after the beam has been checked. The calibration starts with bare
specs. A declared RF cavity can have the same physical inputs in both
forms and still have different local reference storage. Check the same
line before and after binding. Also check the opposite case with a
physical voltage that starts at zero. Two species with equal gamma can
have identical nominal strengths and respond differently on the first
nonzero turn.

## Prepared turns, recorded turns and a committed position can differ

The [stage 3 review](history/audit_turn_values_stage3_2026_12_21.md)
tested a generator that runs out during the first fill of a continued
window. Three additional turns had valid values. They belong in the
artifact after tracking, even though the task retains its earlier
position when the window fails. Keep a working copy of iterator state
and history. Validate the current turn before moving the beam, append
after tracking and commit the generator at the same point as the task
cursor. Retry with a copy of the entrance coordinates. An iterator with
mutable returned state exposes shallow copies that a scalar test misses.

## The size of a replacement expression is not the size of its buffer

In the [same review](history/audit_turn_values_stage3_2026_12_21.md)
a hook replaced `x` with `2*x` after the first turn. Source metadata
and field labels stayed the same. The new tape needed four registers
where the old one had two. Reporting its width against the earlier
chunk gave 96 bytes for a 48-byte allocation. Keep the admitted storage
layout with its data. A replacement plan reads the original source
columns, then evaluates the changed expression against the new settings.
Test an edit inside the first chunk and a later refill separately.

## A design roll has two consumers

The [stage 4 placement review](history/audit_turn_values_stage4_2026_12_21.md)
put a vertical bend inside a displaced girder. Tracking uses the roll
converted to the element type. The girder uses the stored roll in a
Float64 floor plan. A typed constructor has already rounded its number.
A direct assignment can retain the original Float64 value. Inferring
both from the element type gave an exit translation of −2.10×10⁻¹¹ m
where fresh numeric assignment gave +2.94×10⁻²⁰ m. Preserve the input
conversion through overrides and snapshots. Compare both faces and
the body after rebuilding with numbers through the same entry point.

## Check MPI agreement on the whole row the run actually fills

One rank reversed a cavity phase in the [same review](history/audit_turn_values_stage4_2026_12_21.md).
The existing disagreement check caught that change until the phase
also drove the placement offset. Both signs then reversed together,
and the old comparison treated the rows as equal. Test one source
in several fields, the last partially filled chunk and the valid
prefix before a mismatch. A nominal compile can also fail on one
rank before the first fill. Agree on that outcome before continuing.

## A fixed cell type can hide an allocating dispatch

The [placement measurements](history/turn_values_stage4_2026_12_21.md#moving-placements)
found a mixed vector whose frame and cell types were known but whose
realiser type was abstract. Inlining the cell store around a dynamic
call boxed each result. Dispatching the whole binding brought 100 warm
nested refreshes from 184,000 bytes in Float32 and 321,600 in Float64
to zero. Include a heterogeneous assembly in the allocation test and
check the numeric map before and after the representation change.

## An energy match near rest can hide a momentum mismatch

The [stage 5 control](history/audit_turn_values_stage5_2026_12_22.md) decelerated and
reaccelerated a Float32 beam. Matching the adjacent Lorentz factors
left a product of momentum ratios of 0.96543646 instead of one.
Computing the exit beta from a rounded gamma had lost most of the
precision of gamma minus one. Share the physical station reference,
round each ratio once and verify closure in momentum as well as energy.
A corrector between the gains reveals a misplaced scaling even when
the total reference gain is exact.

## A sign guard can change rounding on valid particles

A negative-energy check in the [same stage](history/turn_values_stage5_2026_12_22.md#preservation)
changed 127 repeatable CUDA keys on valid inputs. The guard reused
a product that also enters the longitudinal conversion. Comparing
the momentum variable directly with the negative reciprocal of the
reference speed restored every key. Measure both the refusal and the
unchanged non-triggering cases on the device.

## A filled row can end before its last physical input

In [stage 6](history/audit_turn_values_stage6_2026_12_22.md) turn 8
read entrance 9 to rescale momenta. A nine-row buffer ended at turn 8.
Check the next entrance with the turn that uses it. At a station,
changing the sign of the static phase preserved the design gain but
changed the kick for a delayed particle. Near rest two equal rounded
energies even hid different reference momenta. Check the local
momenta and the actual maps alongside the input rows. Keep the
comparison in the validation vote so a failed turn moves no shard.

## The writer's last operation precedes every rank's commit

The [same review](history/audit_turn_values_stage6_2026_12_22.md)
removed a reference column before the final write. The writer refused
while the other rank advanced one turn. Sharing the prepare outcome
had covered only the start of the window. Agree before any gather that
a local check could skip, then share the final write outcome before
committing the task position, generator state and beam reference.

## A report can replace the state it describes

During the [stage 7 review](history/audit_turn_values_stage7_2026_12_22.md)
a final-turn hook changed a program and requested a configuration
report. The report populated the compile cache with the new plan.
The tracked coordinates and turn receipt ended at 2.7 GeV, but the
executor read the replacement cache and committed 3.7 GeV. A report
inside a window now compiles privately. Retune a static knob in a
second check. A programmed line reads the change on the next turn,
while its fixed companion waits for the next window.

## A collision replay needs the same station arithmetic

The [two-rank control](history/turn_values_stage7_2026_12_22.md)
first compared a ring station with a transfer-line cavity. Zero arc
eliminated velocity slip, but the Float32 particles still disagreed.
The two maps form their ratios from different intermediate references.
Run each station separately using the same reference convention.
Then rebuild the collision on numeric beams, with explicit scales
calculated from the prescribed local energies. This tests the placement
and the actual kick independently of the receipt.

## Empty shards can share an allocation identifier

In the [same review](history/audit_turn_values_stage7_2026_12_22.md)
one and two ranks passed. Four aligned ranks and three balanced ranks
refused two independent beams. A rank holding zero slots of both beams
got the same data identifier for all twelve empty host arrays. Check
the empty root by identity. Keep the allocation check on a nonempty
root, including for views. Test a rank that owns neither beam as well
as one that owns just one of them.

## Validate cross-power in each channel's units

The [stage 8 review](history/audit_turn_values_stage8_2026_12_22.md)
tried a spectral matrix with unit power in one channel, zero in the
other and a cross term of 1e−8. A tolerance relative to the largest
eigenvalue let the matrix through. Clipping its small negative
eigenvalue introduced power near 1e−16. Scaling the second channel
to its requested rms then produced full-strength motion. Check zero
rows explicitly and scale both axes to unit power before testing
positive semidefiniteness. Include a perfectly correlated band and
a complex phase in the positive controls.

## A replacement can acquire state before its companion is admitted

In the [paired retry](history/audit_turn_values_stage8_2026_12_22.md)
beam 1 acquired its old turn buffer before beam 2 rejected a program
change. The cleanup list still held both original plans. Retrying
from turn zero encountered a buffer starting at turn one. Register
each replacement for cleanup as soon as it can take state. When
restoring an earlier line after failed ownership checks, restore its
table cache too. Count synthesis calls to distinguish a cache hit
from a deterministic rebuild.

## A table key must include every input to normalization

In the [closing review](history/audit_turn_values_stage8_2026_12_22.md#further-check-after-independent-review)
two matrices had adjacent Float64 diagonal powers starting at 1.04.
Their square roots rounded to the same number. Hashing the factors
therefore gave one cache key, even though the normalization sums
used the original diagonals and gave two different tables. Compare
a cached result to a separate build of each input. A test using
only an unchanged key cannot reveal a missing dependency.

## A particle at the fixed point cannot tell stable from unstable

The [turn-value audit](history/audit_turn_values_2026_12_22.md) found a
documented cavity phase that gave the right energy gain and defocused the
bunch. Every earlier check launched the design particle, which stays at
zero for both phases. Launch a second particle off the fixed point, for
many periods, and run the other phase as a control.

## A tolerance follows the numbers compared, not the precision tracked

The closure check of a Float32 ring used the Float32 rounding, although
both energies were computed in Float64. It accepted 4.8e-7 per turn, more
than a real ramp step, so a ring without any gain passed. Derive the
allowance from the one input that is stored in Float32.

## A repair guarded by a condition leaves the other arm broken

Stage 6 made every MPI rank learn the writer's outcome when a task had a
reference program. A task without one commits the same cursor and
generator state and kept the defect. State the guard in terms of what
follows it, here the commit, and not in terms of the case that failed.

## A test that qualifies a name cannot see that it is not exported

The suite called `Octopus.TurnTable` and got the refusal it wanted. A
script says `TurnTable` and got a bare `UndefVarError`. Test a removed
public name as a script writes it.

## `map` over a long tuple builds an array

A repair in the [turn-value audit](history/audit_turn_values_2026_12_22.md)
converted a 36-entry matrix tuple with `map(T, matrix)`. From 32 entries on,
Base collects the result in a vector. The refresh went from 0 to 1.3 kB per
turn and to twice its time. Use `ntuple(k -> T(matrix[k]), Val(36))`. Pin the
allocation of every per-turn path a repair touches, not only its values.

## Time a mixed-precision idea on the real kernel, at the real size

BBSCL computes in single precision on double coordinates, and the plan was to
do the same. On the real PIC kick at 10 million particles it gained nothing
([record](history/float32_solver_on_float64_beams_2026_12_24.md)). The kernel waited for particles scattered through memory,
not for arithmetic. Ordering them by slice gave 3.4 times, and Float32 on top
of that 3 times more. Measure what a kernel waits for before choosing how it
computes, and do it at the size that motivated the question. At one million
particles the same kernel showed a different ratio.

## A small change added to a large Float32 number is lost in the sum

In the first Float32 copy a proton's pz held its energy deviation, near 7e-4,
and received changes near 1e-9. The result was off by 23% of the kick, although
the kick itself was right to 1e-4. Let the narrow type carry the change alone,
and add it once in the wide type.

## A unique plane can survive a label tie (2026-12-25)

A 45° transverse roll with distinct phase advances gave an x-area margin
of 4.44e−16 and a z-area margin of 1. The combined tie flag nevertheless
described the longitudinal selection as ambiguous. Check the competing
assignments, the spectral group and the projection separately. An
independent eigensolve after canonical separation can also reverse the
transverse labels. Test the covariance with distinct mode emittances so
the exchange is observable. See the
[coupled optics study](history/audit_coupled_6d_2026_12_25.md).

## Reconstruct against the input before blaming the eigenvectors (2026-12-25)

In the [mode exchange scan](theory/coupled_6d_continuation.md) the
continued longitudinal plane stayed isolated as its projected area
approached zero. Conjugating the separated map back to obtain a reference
for the full normalizer amplified roundoff twice. Use the stored input
matrix for the residual. The selected 6D vectors can also recover a poorly
scaled transverse frame through the inverse separation. Applying this
last step unconditionally lost symplectic accuracy on a close doublet.
Keep the independent solve and test both regimes against the same
residual limits.

## Local memory pressure can change a collective's schedule (2026-12-25)

A task can hold most of the automatic turn buffer on just one MPI rank.
Sizing the next window independently then changes which turns vote on
whole chunks. The [two-rank probe](history/audit_turn_buffer_2026_12_25.md)
holds memory on the last rank only. Compare the requested policies and
plan layouts first, choose the smallest local capacity, then allocate.
A zero capacity still leaves the live row available for tracking.

## A precise ratio can still lose the entire damping step (2026-12-25)

At a relative momentum step of 7e−8, three initial momenta multiplied by
the same Float32 scale gave 0.88 to 1.66 times the expected damping.
The [slow-ramp study](history/audit_float32_ramps_2026_12_25.md) tracks
the product's rounding error per particle as well as forming the small
change of scale before conversion. Test several mantissas and split the
run across windows. A preview must copy each particle's history, while
an in-place replacement starts a fresh one.

## A clean heartbeat verdict still needs its timing spread (2026-12-26)

In the [two-node Perlmutter run](history/perlmutter_heartbeat_2026_12_26.md)
the watcher refreshed once in each enabled run. The median turn time
rose 6.62% while the disabled runs spanned 24.20% of their median.
The harness accepted that ratio. Report both numbers and the number of
refreshes when deciding whether the evidence supports a default change.

## Preserve the solver revision in a hardware comparison (2026-12-26)

The [A100 repeat](history/perlmutter_a100_2026_12_26.md) kept the
original Float64 PIC baseline by exporting the old solver. Matching
precision CUDA ordering had since sped up that baseline on the RTX.
The timing driver keeps Float64 beams while the kick probe changes
both beams and solver. Each result needs its own precision labels.

## A saved image and a timing series outlive policy scope (2026-12-26)

The [artifact and MPI review](history/audit_artifact_mpi_2026_12_26.md)
called the same save from both ranks in an observer and after execution.
Rank one returned `nothing` during tracking but tried to access the
absent image later. Record the writing role when the artifact is prepared.
Keep the activated communicator with the completed timing window and
test the accessors outside the scope using the launcher's actual rank.
A reduction on a defensive copy can use its storage directly. Caching
three scratch vectors for each distinct length from 1 through 1000
retained 12,012,000 bytes per process.

## A shell can miss a running SSH agent (2026-12-26)

During [delivery of the artifact and MPI batch](history/numerical_validation_plan_2026_12_26.md)
the shell lacked both SSH agent variables. The owner already had a running
agent. Its PID identifies the process, while SSH connects through
`SSH_AUTH_SOCK`. Verify the owner's socket against the configured public
key and check the remote tip with `git ls-remote`. Agent PIDs and socket
paths can change between sessions.

## A whole-ring check needs two different controls (2026-12-26)

In the [integration study](history/audit_numerical_2026_12_27.md)
the order-2 reference's vertical half-trace moved from 0.048 to
0.938 between one and two steps. An exact dipole still splits a
gradient. Match order and step count to isolate the dipole split,
then refine both for convergence. A stable orbit can also lie far
from the beam. Check the fate of off-axis particles before quoting
a tune shift. A 45° roll needs a label-tie check even when the two
frequencies are distinct.

## Replay what the diagnostic consumed (2026-12-26)

The [repeatability controls](history/audit_numerical_2026_12_27.md#diagnostic-reproducibility)
recovered every recorded CPU mesh mean in lock order. The same
contributions sorted into a common order gave a repeatable mean.
On CUDA, a fixed reduction order reproduced both moment discrepancies
because the coordinates had already moved. Capture the input at the
turn of the discrepancy. A final snapshot cannot recover an earlier
maximum.

## One name can have many defining expressions (2026-12-26)

The [scale test](history/audit_numerical_2026_12_27.md#extraction-and-girder-checks)
used a helper with methods on tasks and runtime maps. Loading by
name left just the first method. Track definitions by file and parsed
unit, and select a test twice to check that neither method is redefined.
A related counting mistake hid a girder's checks. Keep its three spec
passes for the error budget, and inspect which operation actually
declares the bound, even through a design roll.

## A shared deadline needs the serial schedule (2026-12-27)

In [CI 552](history/audit_numerical_2026_12_27.md#incoming-ci-failure-and-regression)
the six independent MPI launches ran serially on four CPUs. Four
completed launches consumed 4,511.2 seconds. Only 888.8 remained
for a two-rank child when the earlier two-rank child had needed
918.3 seconds. The concurrent local gate could never measure that
margin. Replay the cumulative clock at admission as well as testing
a hung child. Retain a cap per launch and stop the queue on timeout.

## A static analysis still has to recognize dynamic wrappers (2026-12-27)

The [ring analysis review](history/audit_ring_wrapper_2026_12_27.md)
found that a line with a programmed cavity reached the compiled
reference walk, where the generic fallback refused it. A neighbouring
RF detector returned false on the same object. Exercise each walk
directly, including both frame wrappers around the programmed element.
Keep numeric admission inside the wrapper method so the ownership
census can see the full wrapper family.

## A lock orders writes by arrival (2026-12-27)

The [CPU mesh check](history/audit_diagnostics_2026_12_27.md) found
different sums even with one worker. A wavefront visits independent
pairs in a different order from the serial loop when bunch lengths
differ. Reuse the collision positions already computed for luminosity
and test the order separately from the worker count. On the next turn
a rank may own only the opposite direction of a pair. Clear both slots
before any worker writes.

## A stored rotation coefficient repeats its rounding (2026-12-27)

In the [eight-cell replay](history/audit_diagnostics_2026_12_27.md#eight-cell-reference)
the two sector substeps each used the same rounded cosine 256 times.
Their errors had the same sign at eight steps. Widening the composition
after forming one Float64 cell kept the error. Form individual
coefficients in high precision and round them one at a time to test
which error is already sufficient to cross the limit.

## A field solve can repeat while luminosity varies (2026-12-27)

The [trajectory study](history/audit_trajectory_2026_12_27.md#full-trajectories)
made both field directions repeat. Two explicit Float32 luminosities
still varied. The overlap uses two separate deposits from the same
particles. Count all four launch sites, capture both beams at every
turn and judge the overlap separately. A fixed-point accumulator also
needs a charge check before normalization. At 511 versus 512 sources
one node moved solely because the resolution changed.

## A symplectic map can still have the wrong derivative (2026-12-27)

In the [sector control](history/audit_trajectory_2026_12_27.md#compensated-momentum-in-the-eight-cell-reference)
reversing the skew sign kept the kick canonical and passed the
symplecticity rule in all 12 cases. A Jacobian entry missed by at
least 0.12470 in each. Check a derivative against independent dynamics
as well as the symplectic form. Compensation lowered a scaled residual
while increasing an entry error even without a planted defect.

## A maximum needs a complete comparison set (2026-12-27)

The [reader injections](history/audit_trajectory_2026_12_27.md#reader-defects-confirmed-outside-the-experiment)
lost a beam comparison before taking a maximum with default zero,
and lost one measured repeat when its length mismatch became an
infinite distance. Check the expected beam, stage and turn identities
before taking a maximum. For a split execution verify each window
before the next one replaces it.

## A payload cannot also be the only evidence that a record exists (2026-12-27)

In the [reader review](history/audit_closure_2026_12_27.md#comparison-readers)
both roots lost the same two digest lists. The directory scanner reported
one exact comparison instead of two. Look for the accompanying beam states
as well. A final missing repeat leaves no gap in the numbering, so check
the requested count in the environment. The split output belongs to the
last window even though its endpoint covers the full trajectory.

## Total charge and local resolution need separate witnesses (2026-12-27)

The [constant-scale test](history/audit_closure_2026_12_27.md#device-checks)
preserved every interior integer total. A half-unit intersection still
rounded to zero. Placing the same small corner just inside the wall made
it the only charge that should have reached the grid. Measure individual
nodes against independent hats as well as totals and clipped charge.

## A precision test needs the consumer's derivative (2026-12-27)

The [sector comparison](history/audit_closure_2026_12_27.md#jacobians-and-the-two-precisions)
met both native Float32 symplecticity limits on every compensated ring.
The public optics entry takes a Float64 point and differentiates with
ComplexF64. Even after recomputing with those inputs, Float32 coefficients
remained visible and no case met either optics limit. Test the actual
linearization as well as the native map.

## A GPU census at launch covers only that instant (2026-12-28)

The [closure gate](https://github.com/xud929/Octopus.jl/commit/d21f202e2c165abb7de51af359022748bef2d565)
hit the 1,800 s tracking watchdog on a shared host. A retry on the same
tree finished that script in 1,605.6 s after both the worker count and
CPU placement changed. The initial GPU process list cannot establish
whether another job used the GPU later. Record host load, CPU affinity
and GPU processes during the timed interval before attributing a timeout.

## Check the source before promoting a whole tuple (2026-12-28)

The [constructor census](history/audit_correctness_2026_12_28.md)
found 36 silent conversions. It also found ten refusals that named a
cavity frequency after another wide input promoted it. Inject one
parameter at a time, require its name, and test a retained species value
alongside a quantity that actually narrows. An empty harmonic vector
contains no wide value. An abstractly typed vector needs its entries
checked. The working precision can change after a BigFloat was created.

## A read needs ownership until it completes (2026-12-28)

The [swap review](history/audit_correctness_2026_12_28.md#beam-replacement)
held a source inside a tracking call, then reversed the experiment and
paused a copy on the sixth coordinate. Both orders admitted a conflicting
operation. Check both, including a view of the same allocation. A device
copy can still be reading after its launch returns. For the sequential
control, start from distinct coordinates and select a turn in the actual
window. Two identical arrays hid an action scheduled one turn too late.

## Check the derived coefficient on each turn (2026-12-28)

The first [chromaticity correction](history/audit_correctness_2026_12_28.md)
rechecked every field of two dispersion maps after each update. Each
field walk cost 192 bytes in Float32 and 256 in Float64. Checking the
static and nominal inputs at construction and each live value when read
restored the zero-allocation refresh. Keep the gamma check where the
updated values meet, since finite factors can still overflow.

## A device view can have a different call interface (2026-12-28)

A [wrapped strong beam](history/audit_correctness_2026_12_28.md#cuda-adaptation)
became a view with a luminosity method after host validation. Running
the host constructor again rejected the device argument before launch.
Test both parts of the rule. Adapt a valid line through both conversions
and require its device argument to be isbits. Hand the same views to
the public host constructor and require a refusal.

## A refused analysis input still belongs to the census (2026-12-28)

The [runtime-entry test](history/audit_correctness_2026_12_28.md#first-gate-and-correction)
calls `analyze` with invalid inputs. No dispersion graph should form,
yet the census selects blocks by their calls. Run its by-title selection
check when adding any such test. The first gate caught the missing title
after 38 targeted blocks had passed.

## Replacing coordinates and replacing a beam (2026-12-28)

The [window comparison](history/audit_correctness_2026_12_28.md#boundaries-of-equivalence)
matched all six coordinates at the turn boundary while the supplied
reference could still differ. Verify the active reference and recorded
beam history separately from particle coordinates. The [owner decision](history/beam_lifecycle_plan_2026_12_28.md)
retires the in-place action in the next campaign. Its MPI tests also
exercise generic callback admission. Keep that evidence with an action
that counts calls after the concrete provider goes away.

## A grid can be rebuilt without a random stream (2026-12-28)

The [beam lifecycle audit](history/audit_beam_lifecycle_2026_12_28.md)
checks replay of a Gaussian draw, a uniform draw and a deterministic grid.
Only the first two have a counter key. Pass the origin through a private
constructor argument and record replay on the successful operation. Verify
that rejected keys and singular coupling maps leave their streams unclaimed.

## A callback can cross a beam ownership boundary (2026-12-28)

A [nested bare task](history/beam_lifecycle_2026_12_28_evidence/neighbours-before.txt)
recorded the caller's eight-particle Gaussian beam for three supplied
particles. Use separate entries for an explicitly scoped beam and for
bare coordinates. Check the recorded count, recipe and reference from an
independent inner task, including a paired outer task.

## Distinguish old columns from torn ones at creation (2026-12-28)

A profile column missing from a [new empty table](history/beam_lifecycle_2026_12_28_evidence/column-before.txt)
looked like an old file. Record the layout as the table is made. Check
both directions by removing only the marker and only the column. The
former must preserve the recorded values and the latter must fail before
the next ledger write.

## Pin a CI watch to the delivered commit (2026-12-28)

The [Gaussian study](history/gaussian_accuracy_speed_plan_2026_12_28.md)
begins with a local handoff above the beam campaign. The running
[CI 558](https://github.com/xud929/Octopus.jl/actions/runs/52364494131)
belongs to the push of `377fe2e1`. Follow its run ID and delivered SHA
across a session boundary. Verify the MPI verdicts and the join separately.
A partial set of successful shards cannot certify the push.

## Widen constants before cancellation (2026-12-28)

In the [Gaussian comparison](history/audit_gaussian_2026_12_28.md)
256 and 512 bits reproduced the same error of 0.065 in a covariance
derivative. Both runs widened the same rounded factors before dividing
by a difference of variances. Form the roots at the working precision
and select that precision from the primal. Check the scalar, the dual
and an independent integral on the same rounded inputs.

## Measure the worker and both sides of a switch (2026-12-28)

The [fused luminosity worker](history/audit_gaussian_2026_12_28.md)
allocated 64 bytes per particle while the outer method looked clean.
Its closure call was missing from the module-binding scan. Eliminating
the box still left 16 bytes per particle until the accumulator's length
was carried by its type. Compare at two particle counts on the same
chunk grid. On the device, sort by both field arguments and time
homogeneous inputs too. A change to the Horner code moved the cost of
the unchanged continued fraction.

## Differentiate the change of panel as well as its contents (2026-12-28)

In the [Gaussian selection study](history/audit_gaussian_selection_2026_12_28.md)
the difference between two accurate potentials was so small that dropping
a weight derivative was hard to detect. The same code with two nodes per
panel made the radial and anisotropy omissions visible at 0.095 and 0.324.
Compare to AD of a separately written scalar potential. Keep a physical
accuracy check on the actual rule as well.

## A branch can have two entrances (2026-12-28)

In the [continued-fraction experiment](history/audit_gaussian_selection_2026_12_28.md)
all lanes took nine iterations of the same fraction. Half entered through
the first predicate, half through the second. A change to a different
polynomial moved a reconvergence instruction and changed the cost from
4.25 to 2.94 ns. Grouping those same particles by entrance gave 2.91 and
2.90 ns. Sort by the predicates that split lanes before attributing time
to arithmetic inside a branch.

## A captured worker has its own call method (2026-12-28)

The [closure census](history/audit_gaussian_selection_2026_12_28.md)
found 2,288 additional call methods in the local module. Looking at a
closure type's constructors had missed both luminous workers and a box
in the moment reader. Check the signature in the current world and include
a known worker the old scan missed. The serial reader now captures the
input rows separately from the selected result.

## Check artifact contents on both sides of a new binding (2026-12-29)

The [Gaussian field gate](history/audit_gaussian_selection_2026_12_28.md#first-gate-attempt-and-correction)
caught a stale HDF5 group list in a loss-accounting test. A zero-strength
collision still bound a field for each beam. The aperture-only control
had no binding. When changing which objects a window records, check the
exact group lists in neighboring fixtures, including zero-strength sources,
and verify the absence of the group when the source is absent.

## Recheck what an accuracy witness measures after a repair (2026-12-29)

In the [Gaussian study](history/audit_gaussian_standard_2026_12_29.md)
the old conditioning probe read 0.02468 at the Float64 transition.
Following the calls showed that the new core had bypassed the
subtraction the probe calibrated. Reading the elliptic formula directly
gave 3.31563. Keep both the calibration and the production upper bound.
A second check had relied on different methods rounding to different
momenta at one radius. Six comparisons became equal after the repair.
At 16 radii with the same rms widths the tests saw every deliberately
misdirected live kick on CPU. Compare the impulse before adding it to
the incoming momentum too.

## Bind observer handles separately from window initialization (2026-12-29)

A [programmed recompile](history/audit_gaussian_standard_2026_12_29.md#ownership-and-observer-binding)
can replace the source of a measurement during an observer's lifetime.
Compare the observer with the rows the task actually wrote, and count
both bindings and initializations. Test a first-turn change separately
from a later change. The first can still affect the admission receipt.
The second would need another binding in an already admitted window.
A compiled kernel supplied by the caller also has its own lifetime.
Restore only the fields the task owns and check a second caller's view
on both success and failure.

## Confirm a compiler experiment on the full tracking window (2026-12-29)

The [Gaussian inlining controls](history/audit_gaussian_standard_2026_12_29.md#inlining-controls)
took a one-turn Float64 flat case from 927.45 to 566.13 ns per particle-turn.
The separate device method then took 974.86 versus 932.48 inline in the
three-turn production comparison. Recheck the candidate from a fresh
process on the full workload. Keep the unchanged input digest, generated
kernel resources and timing ranges together.

## A type proof and a storage check have different lifetimes (2026-12-29)

The [host review](history/audit_cuda_host_2026_12_29.md) used two
representations of identical length and type. Only one shared storage.
A prepared line can reuse the proof that its maps preserve the
coordinate type while the Julia methods and slot types stay fixed.
The next beam still needs its own independence check. A particle-major
loop also needs an ordering between workers if their final stores can
reach the same array entry. Check short fused lines and the long
fallback with a repeated index and a sum of exact binary kicks.

## Measure a realiser with both a single input and the full set (2026-12-29)

Reading optics through an indexed closure removed the 1,792 bytes
allocated with every input live. The same change introduced up to
12,480 bytes with one phase live. Literal field indices kept both at
zero. A separate cavity measurement gave 80 or 96 bytes with a mutable
global module alias and zero with a constant one on the very same plan.
Keep the call inside a function and its callee binding constant.
