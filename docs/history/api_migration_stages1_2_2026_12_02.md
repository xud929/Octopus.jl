# API migration stages 1+2: one builder behind every friendly constructor, holes omitted at admission, and the top line owns the name (2026-12-02)

The record of the first stage pair of the API migration
([design and stage acceptance rules](../design/api_reference_and_task_interfaces.md);
owner ruling of 2026-12-01: stages close in pairs, 1 with 2, one lane and one
correction cycle per pair). Stage 1 landed as `8944351`, stage 2 as `9016ea1`,
both on the stage-0 baseline `005a7d9` over the frozen starting tree
`7e0b74a`; the reviews' corrections and this record land in the pair's closing
commit. Implementation, both stages and the correction batch: the worker agent
`octopus-api-early`; integration, commits, lanes and dispositions: the
coordinator. Reviews:
[stage 1](audit_api_migration_stage1_review_2026_12_02.md),
[stage 2](audit_api_migration_stage2_review_2026_12_02.md). Committed data
behind the stage-2 census and sweep numbers:
[`api_migration_stages1_2_2026_12_02_evidence/`](api_migration_stages1_2_2026_12_02_evidence/README.md).

Line numbers in the stage sections are those of the stage's own commit
(`8944351`, `9016ea1`); the correction batch's section cites the pair's final
tree. Logs named `stage1/...`, `stage2/...` and `pair12/...` are in the
git-ignored `result/api_migration_2026_12_01/` and are not evidence by
themselves; the numbers quoted here are copied from them.

## Summary

- Stage 1 (`8944351`): every friendly constructor's keyword, typed, positional
  and template spellings reach one normalization, derived from the registry; a
  value given twice (positionally and by keyword, or a typed form's parameter
  beside an unequal `numeric_type`) is refused by name; the crab cavity infers
  its harmonic count from every supplied collection; the raw crab spec is held
  to its schema at compile. The preservation instrument's records were
  unchanged.
- Stage 2 (`9016ea1`): a `nothing` among the children of a composition is a
  hole, omitted before anything counts it; a `Lattice` or `Machine` is refused
  as a child; a `Lattice` stores no name of its own, its name is its top line's,
  read through one builder serving the design's twelve input rows; the snapshot
  reader refuses a lattice keyed apart from its line, with both remedies; MAD-X
  emits the adoption spelling. The preservation instrument's records were
  unchanged against the stage's start, and against the frozen tree `7e0b74a`
  itself.
- The pair's lane (below): attempt 1 red on the index, attempt 2 red only in
  one stage-1 testset, a test-side comparison defect (LANE-1); the suite
  stopped after that file, so `test/suite/lattice_identity.jl`, stage 2's new
  file, ran in no lane before the final one.
- The reviews: two leads on stage 1 (S1-1 Moderate, S3-1 Minor) and a coverage
  gap; seven leads on stage 2 (W5-1 Moderate; W5-2, W5-3, W6-1, W8-1, W8-2,
  W4-1 Minor); every one dispositioned FIX and fixed in the correction batch,
  each red first, then green, together with one neighbour the coordinator
  added (the positional `BeamLine` dropped a `name` or `entries` keyword).
  The Julia 1.12.4 error-display loop the stage-2
  red runs hit, confirmed by both reviewers, is a ledger row, not a repository
  defect.

## The pair's lane

The fast lane at four threads, the coordinator's runner, on the stage-2 tree:

| Attempt | Start, end (UTC) | Tree | Result | Log |
|---|---|---|---|---|
| 1 | 03:43:48Z, 03:46:45Z | `9016ea1`, dirty 0, worktree-id `7f7e9860` | `exit=1`: red at `test/suite/core.jl:122` ("Architecture integrity"), the two review reports under `docs/history/` not yet in `docs/README.md`; 3 summaries | `fast_lane_pair12_RED_unindexed_reviews.log` |
| 2 | 03:47:54Z, 04:33:25Z | `9016ea1`, dirty 3, worktree-id `0acaa495` | `exit=1`: 588 testset summaries, 19 `LANE SKIP` lines; red only in "Element constructors: no construction route reassigns a stochastic stream id", 52 passed and 10 errored at `element_constructors.jl:515` (nine) and `:539` (one), "Expression evaluated to non-Boolean ... Value: missing" (log lines 2111-2152); the file's `LoadError` stopped the suite, so `lattice_identity.jl`, the next file, did not run (no testset of it in the log) | `fast_lane_pair12.log` |
| 3 (final) | 05:54:13Z, 06:40:37Z | `9016ea1`, dirty 16 (the correction batch, the record, the evidence directory, the two review reports), worktree-id `dbb32367` | `exit=0`: 605 testset summaries, 162,454 passes, 0 failures, 0 errors, 19 `LANE SKIP` lines, the three pre-existing `Broken` rows as in attempt 2; all 15 `lattice_identity.jl` testsets ran (310 assertions) and the LANE-1 testset passed 62 of 62 | `result/api_migration_2026_12_01/fast_lane_pair12_final.log` |

The red of attempt 2 is LANE-1 of the correction batch: a test-side
comparison, not a stream-id reassignment. The final lane (attempt 3) ran on the finished tree after the correction
batch, the coordinator's, 46.4 minutes, green: the first lane in which
`lattice_identity.jl` runs at all. Its receipt is the row above; the committed
tree differs from the lane's tree `dbb32367` by this record's lane receipt
only (this row, this paragraph and the bullet in the last section), which no
test reads.

## Stage 1: normalize element constructors

As committed in `8944351` (2026-12-01), written by the stage owner. Design: [`../design/api_reference_and_task_interfaces.md`](../design/api_reference_and_task_interfaces.md),
"Stage 1 Normalize element constructors"; owner rulings R1-R4 of 2026-12-01 on
the stage plan (scope of the sibling refusals, the integral float count, the raw
crab tuples, the new suite file) and the ruling that the TOML reader never infers.

### The rule that landed

Every friendly constructor has one canonical spelling, `F(; all physics
keywords...)`, and each kind keeps its own builder (no universal
keyword-to-`Dict` constructor). The conveniences reach that builder with its
checks: a positional argument means the keyword of its name, `F{T}(...)` means
`F(...; numeric_type = T)`, the crab cavity's `{N}` means `N = N`. A second
spelling of one value is refused by name: a same-name keyword beside the
positional argument (`_refuse_positional_duplicate`, five families, untyped and
typed), an unequal `numeric_type` beside `Spec{T}` (`_refuse_numeric_type_conflict`,
called by `_typed_spec_params` and `_stamp_numeric_type!`, the two entries all
34 typed forms store through, and by the RF cavity's typed keyword forward),
`harmon` beside the RF cavity's positional frequency, an unequal `N` keyword
beside `{N}`. The flexible layer `ElementSpec{kind}` and the runtime
constructors are unchanged; the class form (`_derive_spec`) already entered the
canonical keyword form and needed no change; the snapshot reader rebuilds the
stored, materialized parameters through the flexible form and never infers.

The crab cavity infers `N` from every nonempty `strengthX`, `strengthY`,
`phase`, `phase_noise` and `strength_noise` collection (a tuple or vector),
requires agreement among them and with an explicit `N`, keeps the zero/`nothing`
fill of omitted or empty collections, requires `N` when nothing determines it
(never from a scalar frequency), keeps `N = 0` as the identity cavity, and
stores the count as an `Int` (`_crab_harmonic_count`, `_crab_count`,
`src/elements/crab_cavity.jl`). The count class is one predicate on every
route: an `Integer` other than `Bool` in `[0, typemax(Int)]`; `true`, `2.0` (R2),
`-1`, a type and a symbol are refused by name; `Int32(2)`, `UInt8(2)`, `big(2)`
are the count 2. The six spellings:

```julia
ThinCrabCavitySpec(; frequency, strengthX, ..., N=nothing, numeric_type=nothing)  # canonical
ThinCrabCavitySpec(frequency; ...)                                               # new
ThinCrabCavitySpec{N}(frequency; ...)        ThinCrabCavitySpec{N}(; frequency, ...)      # second new
ThinCrabCavitySpec{N,T}(frequency; ...)      ThinCrabCavitySpec{N,T}(; frequency, ...)    # second new
```

### Widened acceptance, stated (R3 and the raw count)

The flexible form `ElementSpec{:thin_crab_cavity}` now reads `N`, `frequency`,
`strengthX`, `strengthY` and `phase` through `_declared_param` at compile (F-93's
rule): a raw spec without `N` or `frequency` is refused by name where it died
with `KeyError`; a raw spec omitting `strengthX`, `strengthY` or `phase` now
COMPILES with the declared default `()` and the zero fill (it died with
`KeyError`), as the noise keys already did. A raw count that is an exact integer
of another type now compiles (`Int32(2)` and `UInt8(2)` failed with "cannot
convert a value to Union{} for assignment", `big(2)` with a `TypeError`); a raw
`big(2)` compiles a `BigFloat` cavity, because `numeric_type(spec)` promotes over
every stored number, the count included (pinned in testset F; the friendly
forms store an `Int` and never reach it; a Float64 beam is refused by name at
task compile).

### The inventory the stage was planned from (derived, executed on `cc06205`)

`Octopus.ELEMENT_META_BY_KIND` holds 35 kinds; their 35 friendly constructors
are all types; `:line` (`BeamLine`) composes and is outside the rule, leaving 34
element constructors (33 with `{T}`, the crab cavity with `{N,T}`) and the alias
`RBendSpec`. The text tripwire `grep -rhoE "^(function )?[A-Z][A-Za-z0-9]*Spec"
src/elements src/knowledge | sort -u` prints 45 lines, 37 names once the
`function ` prefix is stripped: the 35 `*Spec` friendly types plus `ElementSpec`
(the flexible layer) and `MyElementSpec` (the `@element_spec` docstring's
template); `BeamLine` is the registry's only non-`*Spec` constructor. On the
unfixed tree all 34 kinds already round-tripped their example through the
keyword form, the keyword `numeric_type`, the `{T}` keyword form (the crab's
`{N,T}` excepted) and the class form; the positional conveniences, derived from
the methods (one positional argument named as a declared parameter), were the
two Lorentz boosts' `angle` and the thin RF, accelerating and crab cavities'
`frequency`, the crab without an untyped positional form. The probes found seven
defects, G1-G7, listed with their red quotes below. Plan:
`result/api_migration_2026_12_01/stage1_plan.md` (git-ignored); probes and logs
under `/tmp/claude-320114/api_migration/` and
`result/api_migration_2026_12_01/stage1/`.

### Work items, red on the unfixed tree and green after

The six testsets of the new suite file `test/suite/element_constructors.jl` (in
`_SUITE_FILES`, R4) were written first and run extracted on the unfixed tree
(`005a7d9`, `src/` unchanged): 173 assertions failed and none errored
(A 51 of 285, B 20 of 46, C 52 of 62, D 14 of 15, E 11 of 46, F 25 of 27;
log `stage1/red_unfixed.log`, digest `stage1/red_unfixed_digest.txt`). After the
implementation every assertion passed (A 293, B 97, C 64, D 49, E 62, F 26;
`stage1/green_A_to_F_2.log`, exit 0). The red texts, quoted from the log:

- G1, the crab spellings: `UndefKeywordError(:N) isa ElementSpec` (canonical, N
  omitted); `MethodError(Core.kwcall, ((strengthX = (0.002, 0.001),),
  ThinCrabCavitySpec, 3.94e8), ...)` (untyped positional);
  `MethodError(Core.kwcall, ((frequency = 3.94e8, strengthX = (0.002, 0.001)),
  ThinCrabCavitySpec{2}), ...)` (keyword frequency on `{2}`; the same on
  `{2,Float32}`).
- G2, the count class: `"ACCEPTED" == ""` for `N = true`, `false`, `2.0` and
  `2 + 0im`; `"NOT AN ArgumentError: InexactError: Int64(2.5)"`;
  `"ArgumentError: tuple length should be ≥ 0, got -1"`; `ThinCrabCavitySpec{true}`
  accepted; `{2.0}`, `{Float32}` and `{:two}` died in `ntuple` with a
  `MethodError`; `{Int32(2)}` stored `Int32(2)` and its compile failed with
  `ArgumentError("cannot convert a value to Union{} for assignment")`.
- G3, `{2}(f; N = 3)`: `"ACCEPTED" == ""` (it stored N = 3 beside two-entry tuples).
- G4, positional plus same-name keyword: `"ACCEPTED" == ""` on
  `LorentzBoostSpec`, `LorentzBoostSpec{Float32}`, `RevLorentzBoostSpec`,
  `RevLorentzBoostSpec{Float32}`, `ThinRFCavitySpec`, `ThinRFCavitySpec{Float32}`,
  `ThinAcceleratingCavitySpec`, `ThinAcceleratingCavitySpec{Float32}`,
  `ThinCrabCavitySpec{2}`, `ThinCrabCavitySpec{2,Float32}` (testset A, ten
  derived forms; the eleventh, the crab's untyped positional, did not exist:
  `10 == 11`); the crab's `{1}(4e8; frequency = -1.0)` accepted (testset C).
- G5, `ThinRFCavitySpec(f; harmon = 100, ...)`: `"ACCEPTED" == ""` on the untyped
  and the typed form.
- G6, `F{Float32}(; p..., numeric_type = Float64)`: `"ACCEPTED" == ""` on all 34
  kinds.
- G7 and the raw count: `"NOT AN ArgumentError: KeyError: key :N not found"`,
  `"NOT AN ArgumentError: KeyError: key :frequency not found"`,
  `KeyError(:strengthX) === (...)` (and `:strengthY`, `:phase`) for an omitted
  tuple, `"ACCEPTED"` for the turn-rule walk and the spec indexing at `N = true`.

### The sibling re-walk (read, then executed where a test covers it)

- Positional families: the eleven positional methods derived by testset A are
  exactly the eleven `_refuse_positional_duplicate` call sites in `src/`
  (crab_cavity.jl 3, lorentz_boost.jl 4, rf_cavity.jl 4); the keyword forms of
  the four sibling kinds forward to their positional methods with the positional
  key captured by the signature, so the new refusal never fires on them
  (testset A's keyword spellings pass on all eleven forms).
- Typed forms: the 24 `_typed_spec_params`/`_stamp_numeric_type!` call sites in
  `src/elements/` cover the 34 kinds (15 files); the one typed form that
  forwarded instead of storing, `ThinRFCavitySpec{T}(; ...)`, checks before its
  forward. No `src/` caller passes a `numeric_type` keyword to a typed form
  (grep, plan section 5.1); the untyped forms capture `numeric_type` in their
  signatures, the class form passes the template's stored type to the untyped
  form, the `@elements` block passes the header's type to the untyped form.
- Thin and thick twins: the thick `CrabCavitySpec` and `RFCavitySpec`
  (`ptc_finite_length.jl`) have keyword and typed forms only; they take the G6
  refusal through `_typed_spec_params` (testset A, `crab_cavity` and
  `rf_cavity`). The thin RF cavity's harmon route (`ThinRFCavitySpec(; harmon)`)
  builds through `ThinRFCavitySpec(1.0; kwargs...)` with `harmon` and
  `frequency` captured, so the G5 refusal does not reach it.
- Raw route: every `N` read of the crab cavity (compile, the turn-rule walk, the
  spec's indexing) goes through `_crab_spec_count`; `grep` finds no other
  `param(spec, :N)` in `src/`. Placement overrides merge into the stored
  dictionary and compile through the same reads.
- CPU and CUDA: the kernel, the runtime struct, `_turn_modulation_wrap` and the
  device conversion are unchanged; the compiled runtime of every existing
  spelling is the one it was (stored parameters `===`, testsets A, B, D, E).
- Both task families compile specs through `compile_runtime`; the strong-strong
  example's machine round trip is among the neighbour testsets run (the other
  strong-strong testsets that build a crab cavity were not run extracted; the
  pair's lane runs them).

### Preservation

- Stored parameters: every existing spelling stores what it stored before,
  compared value and type (`===` per entry) against the registry example on all
  34 kinds and against the old crab spellings in testsets A, B and D; the
  registered crab example is now spelled in the canonical inferred form and
  stores the same dictionary (the help's Example line unchanged:
  `ElementSpec{:thin_crab_cavity}(; N=2, frequency=1.0e8, strengthX=(1.0, 0.5),
  strengthY=(0.25, 0.125), phase=(0.0, 0.1))`).
- The element parameter effectiveness contract, run before (unfixed tree) and
  after by `/tmp/claude-320114/api_migration/stage1_baseline.jl`: status
  `passed` both times, and every metric line identical, lists included
  (`diff` of the two logs empty): checked 608, rejected 32, unperturbable 38,
  undecided 70, ignored 0, carried 35, exemptions 27 of 27, stale 0, weak
  evidence 11, expression arm checked 379, inapplicable 75, refused 0, failures
  0 (`stage1/baseline_before.log`, `stage1/after_metrics.log`).
- `validate_element_metadata()`: passed with 0 errors before and after; 666 of
  666 declared defaults and 37 of 37 runtime variants checked both times.
- `write_registry_snapshot()` regenerated `docs/registry_snapshot.md`
  byte-identical (`git diff docs/registry_snapshot.md` empty): stage 1 adds
  methods and internal helpers, no export.
- Precision: the new spellings keep the Float64 floor (a Float32 frequency
  beside Float64 strengths compiles `ThinCrabCavity{2,Symplectic6DMap,Float64}`,
  no stored type), the typed narrowing (`Float32` values stored), the complex
  widening and the dual propagation (the derivative of px leaving the cavity
  bitwise equal to the old spelling's and within rtol 1e-12 of
  `-sin(kcc z)/kcc`), and knob resolution at compile (testset D).
- Stream ids (testset E): across nine in-memory construction routes (the
  canonical form with and without `N`, the untyped positional, `{2}` and
  `{2,Float64}` each positional and keyword, the class form, an `@elements`
  block) the automatic counter and the explicit claims are unchanged after each
  route and after compiling all of them, every route stores the caller's rule
  objects (`===`), one id set is collected, and the compiled cavities realise
  bitwise-equal draws at one turn and seed; a snapshot write and read of the
  explicit and the inferred spelling writes one text, reads back equal, keeps
  the ids and issues no automatic id.

### Checks executed (host: the four-thread CUDA host of stage 0, Julia 1.12.4; one Julia process at a time)

Extracted runs use `julia --project=. --threads=4 test/run_extracted_testsets.jl
<titles>` through `/tmp/claude-320114/api_migration/run_extracted.sh`, which
stacks a scratch environment holding ForwardDiff 1.5.0 (a test dependency the
extracted runner does not load) and refuses to start beside a live Julia
process. Logs under `result/api_migration_2026_12_01/stage1/`.

| Check | Command or title | Exit | Result | Log |
|---|---|---:|---|---|
| Baseline, unfixed tree | `stage1_baseline.jl before` | 0 | effectiveness `passed` (checked 608); metadata passed, 666/666, 37/37; snapshot equal | `baseline_before.log` |
| New testsets, unfixed tree (red) | A-F extracted | 1 | 173 failed, 0 errored, 308 passed | `red_unfixed.log` |
| New testsets, fixed tree (green) | A-F extracted | 0 | 591 passed (293, 97, 64, 49, 62, 26), 0 failed | `green_A_to_F_2.log` |
| Metrics after, help, snapshot | `stage1_after.jl after` | 0 | metric lines identical to the baseline; metadata passed 666/666, 37/37; both `element_help` forms print for the crab, both boosts, the thin RF and accelerating cavities; `write_registry_snapshot()` byte-identical | `after_metrics.log` |
| Source sweeps | 8 blocks extracted (Core.Box, detached docstrings, exports documented, precompile without overwriting, Architecture integrity, exported names in snapshot, metadata queries, U12-8) | 0 | 114 passed, 0 failed | `sweeps_after.log` |
| Neighbour testsets | 20 blocks extracted (plan 6.3 step 6) | 1 (an empty 21st title from the caller's array; every named block ran) | 2612 passed, 1 broken (the existing `@test_skip` of the line kind), 0 failed, 0 errored; the CUDA arms of the two precision testsets ran | `neighbours_after.log` |
| Lane-gated effectiveness | "Element parameter effectiveness", "Machine description: the effectiveness contract's expression arm" | 0 | 106 and 30 passed | `effectiveness_after.log` |
| Backend consistency | `OCTOPUS_REQUIRE_GPU_CONTRACT=1 julia --project=. --threads=4 validation/tracking_backend_consistency.jl` | 0 | 8 of 8 contract runs `passed` (CPU/CPU and CPU/CUDA); "per-kind cross-backend rounding classes: 39 instances within their declared classes on CPU/CPU and CPU/GPU" | `backend_consistency.log` |
| R6 classification (for the todo row) | `stage1_r6_probe.jl` | 0 | nine kinds store a `BigFloat` narrowed to `Float32` (36 parameters), 23 refuse every one | `r6_probe.log` |
| Targeted checkpoint with the layout tripwire | `julia --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=["only=element_constructors"], julia_args=["--threads=4"])'` | 0 | 761 passed in 21 testsets (the suite-files layout tripwire 6 of 6, the structural core, A-F, the package-image check); the banner names the 11 files not run | `only_element_constructors.log` |

### Observations at the stage's commit, and what stage 1 did not verify

- A raw `ElementSpec{:thin_crab_cavity}` with a `BigInt` count compiles a
  `BigFloat` cavity: `numeric_type(spec)` promotes over every stored number, the
  count included. Pinned in testset F as the one precision rule's literal
  outcome; the friendly forms store an `Int` and never reach it. A reviewer may
  prefer the raw route to refuse a count that is not an `Int`; that is a ruling,
  not a fix inside this stage.
- The spec's indexing `spec[row, harmonic]` (`_spec_cavity_get`) now reads the
  count through `_crab_spec_count`, but still reads the tuples with `param`, so a
  raw spec omitting a tuple raises a `KeyError` there while it compiles (R3); the
  friendly forms always store the tuples. Left as it was at the stage's commit; the
  stage-1 review made it lead S3-1, fixed in the correction batch below.
- The class form keeps "a keyword replaces its key": deriving a crab cavity with
  a collection of another length beside the template's stored `N` is refused (the
  message now names the lengths and the given `N`); changing the count needs `N`
  and every stored collection, because the template stores them materialized.
- Not run: the fast lane and the full gate (the pair's lane is the
  coordinator's); the suite files other than `core.jl` and the new file (the
  `only=` run covers those two); the strong-strong and artifact testsets that
  build a crab cavity but probe neither construction nor precision (Appendix A
  of the plan lists them); MPI.

## Stage 2: normalize composition and lattice construction

As committed in `9016ea1` (2026-12-02), written by the stage owner. Design: [`../design/api_reference_and_task_interfaces.md`](../design/api_reference_and_task_interfaces.md),
"Stage 2 Normalize composition and lattice construction", and the coordinator
rulings at stage 2 (2026-12-02) recorded at the end of that note: the equal-name
single-line refusal (1), the record-child refusal in `BeamLine` and the task
element tuples (2), no snapshot format bump (3), the derived lattice keeping the
source's path root (4), the one-spelling helper of the stage-0 instruments (5);
and the plan's decisions D1-D10 as ruled (D1 `TrackingTask(nothing)` refused by
name, D2 holes omitted from `BeamLine(; entries)`, D5 runtime-map inputs
unchanged with a ledger row, D6-D8 an empty name, a `Symbol` name or a second
positional string, and line parameters refused, D9 no bump, D10 source root
kept). The stage's plan (`stage2_plan.md`) is scratch and not committed.

### The rules that landed

**Holes.** A `nothing` anywhere among the children of a composition is a hole,
omitted before any occurrence counter, selector, survey, aperture id, observer
slot, collision match or compilation sees it, so the surviving sequence is the
one written without it, paths and ids included. One function does it,
`_omit_nothing` (`src/elements/beam_line.jl`): it walks only tuples and vectors,
never element parameters (a crab cavity's `phase_noise = (rule, nothing,
nothing)` keeps its holes), placements or built lines, keeps container shapes,
and returns a hole-free input as itself (the same object, `===`, in T9) after a
check through the linear host walk `_any_host_bounded` (T9 bounds the bytes of
a 512-child normalization and admission by 2.5 times the 256-child ones, with
and without holes; it does not claim zero bytes). It is called at the two funnels every
composition passes: `BeamLine(name, children...)` (and so `@elements` lines,
every composing `Lattice` spelling and MAD-X's generated code) and
`_element_tuple` for a task's tuple or vector (`TrackingTask`, both
`StrongStrongTask` slots, the contract and analysis collectors), plus the
keyword form's ready-made `entries` (D2). An all-`nothing` input is the empty
line or task under the existing rules; a bare `TrackingTask(nothing)` or
`StrongStrongTask(nothing, x)` is refused by name, `()` being the empty task
(D1). No other value is omitted: a `Float64`, `missing` or `String` child keeps
today's late failure (the in-line-hook compile refusal, the not-callable
execute error); a `Lattice` or a `Machine` is refused by name as a child in
`BeamLine` and in the task tuples, remedy `.line` (ruling 2). TOML snapshots,
include bundles and MAD-X sources cannot express a hole (every member resolves
a `ref`), and the runtime-map inputs (`track!`, `one_turn_matrix` on compiled
maps, `CompositeLine`) are not compositions and are unchanged (D5, ledger row).

**The top line owns the name.** `Lattice` stores four fields (line, reference,
knob roots, numeric type) behind a private token, so the default positional
constructor is gone and every construction runs the one builder. `lattice.name`
(a `getproperty` method) and `Octopus.name(lattice)` read
`line_name(lattice.line)`; `propertynames` still lists `:name`. The builder
serves the design's twelve input rows: without an explicit name only a single
`BeamLine` supplies identity and is adopted as it is (`lattice.line === line`,
its paths kept); an explicit name (positional or `name =`) composes a new top
line through `BeamLine`, which normalizes holes and leaves every input line
untouched. Lattice options (`reference`, `knob_root`, `eltype`) go with every
spelling; `expand` and `tags` with the composing ones only. Refused by name,
each with its remedy: no name and anything but one line (no input, a raw
element, a collection, `nothing`, several inputs); two explicit names, even
equal; children beside `line =`; a `Lattice` or `Machine` input; a construction
keyword on an adopting spelling; an unknown option; a line parameter (D8:
`x_offset`, `numeric_type`, ... with the build-and-adopt remedy); an empty name
(D6); a `Symbol` name or a second positional string (D7); and, by ruling 1, an
explicit name equal to the name of a single input line, today's adoption idiom,
which composing would have turned into paths `R/R/...` (remedy `Lattice(L)`, or
`Lattice(BeamLine("R", L))` for a deliberate same-name parent). The numeric-type
and knob-root tripwires run unchanged on every route, their messages naming the
resolved name.

Consumers of the delegated name: equality, hash and display (`Lattice.jl`); the
machine's construction check, knob-root bookkeeping, `getindex`, `haskey`,
`keys`, the one-lattice consumer and display (`Machine.jl`, now through
`_machine_names`, which re-reads the keys at every lookup, export and task
admission and refuses by name a rename that left two equal or one empty);
`with_overrides` (the variant adopts its private top-line copy, renamed when
`name` is given, the source's paths kept, ruling 4); the snapshot writer (keys
from the revalidated names) and reader (a table key that differs from its root
line's NAME is refused in formats 1 and 2 with both remedies, a `name` on the
root line's table or the table renamed; nothing renamed on read; ruling 3, no
format bump); the strong-strong derived machine; MAD-X's returned lattice and
generated Julia (`lattice = Lattice(line; reference=..., knob_root=...)`); the
`expand` effectiveness probe (`src/lattice/tools.jl`, now also on the
`Lattice` composition and refused on adoption). A root rename after a task was
admitted is not structural: the admitted tuple and every path-derived id stay,
the next artifact row records the new key (the snapshot cache is keyed on the
spec epoch the rename bumps), and a rename that duplicates a key of a task's
two-lattice machine takes the existing snapshot-refused warning route.

### How the call sites moved before the meaning changed

The design orders the migration ("migrate current call sites that mean adoption
to `Lattice(existing)` before changing that method"), and it ran in five steps.
M1 added the two adopting spellings beside the old keyword form, on the old
record. M2 moved every call site: a parser-driven rewrite (JuliaSyntax byte
ranges, so nested calls, strings and multi-line keyword lists are rewritten
exactly; the tool and its class map are kept with the plan) turned each
equal-name `Lattice("X"; line = L, opts...)` into `Lattice(L; opts...)`, and
each dynamic or two-name site by a per-site class read from its testset: A
(adopt the line as given; the record name was an unasserted dummy, so the paths
and every message stay as they were), R (the inline line renamed to the record
name and adopted, where the testset asserts the name, a machine key or a
snapshot table). No site needed a composition: where one line object carried
two record names (`lattice equality` A/B over one line, the `md4c_SP1x`
anti-vacuity twin) the testset now builds two lines. M3 ran the touched
testsets and the preservation instrument on the old meaning. M4 changed the
record, the builder and every consumer, rewrote the three probes whose
rejection the new table turns into acceptance, and added the new suite file.
M5 swept the suite at runtime for any composition of a single line (the one
old spelling that is not loud after ruling 1).

Every assertion the migration changed, found by a word diff of the changed
`@test` lines (72 added and 69 removed, all in `test/suite/legacy.jl`; the
other edited suite files change no `@test` line) and of the changed lines
carrying a comparison:

- Tightened: the three probes at `legacy.jl:20987-20989` whose rejection the
  new table turns into acceptance now assert the full path lists
  (`["T/QUADRUPOLE", "T/DRIFT"]`, `["T/QUADRUPOLE"]`, and the vector twin).
- Moved to the unnamed form, which still refuses: `legacy.jl:20991, 20994,
  20997` (`Lattice(; line = ...)`), the substrings following the new message
  ("only a single BeamLine" for "`line`"; the compose remedy
  `Lattice("NAME"` for `BeamLine("T"`). The bare-element probe lost its remedy
  clause `occursin("BeamLine(", m)` in M4; the pin audit for this record caught
  the loosening, and it is restored as `occursin("Lattice(BeamLine(", m)`,
  which implies the old clause (`legacy.jl:20994-20995`).
- Following the delegated name: `lattice.name == "DBA"` (was the record name
  `"DBA_RING"`, `legacy.jl:20922`), and the two snapshot lookups
  `parse_machine(...)[:CELL]` (were `[:md11_L]`, `legacy.jl:20741, 20758`): the
  lattice adopts its line, so its name and its key are the line's.
- Same strength, other source of the difference: the lattice-equality
  testset's "the name" inequality now differs in the line's name
  (`mkline(name = "B")`), and the `md4c_SP1x` anti-vacuity twin builds its
  own line.

No path pin and no other message pin changed: an adopted line keeps its
paths, and a class R rename only touches testsets that pin no path.

### The tests

`test/suite/lattice_identity.jl` (new, registered in `_SUITE_FILES` like stage
1's file), fourteen testsets, every one shown red on the unfixed tree first:

- Composition holes, lines: one fixture (a state-free cell placed twice, a bend,
  an own-state girder, a sub-line retaining a cell twice, a re-placed placement
  with tags and an override, a marker, all under a tagged parent) authored with
  holes at the top level, in tuples, vectors, a tuple in a vector and inside
  the girder's, sub-line's and cell's own children, against the same fixture
  without them: paths, structure, tags, placement tables (leaves and not),
  selector and tag lookups, survey, arc positions, length; a raw tuple's
  survey. Red: paths `LI_TOP/NOTHING`, `LI_TOP/CELL/NOTHING`, 25 placements
  against 14.
- Assemblies survive omission: the girder keeps its own state, the retained
  cells stay one shared spec, the placement keeps its override and its tags.
- `TrackingTask` and `StrongStrongTask` run every holed spelling (tuple, vector,
  nested, line) as the hole-free one on the CPU and on CUDA: coordinates
  equal under `isequal` (a lost particle's NaN included), loss counts, moment rows (exact on the CPU, 1e-12 relative on CUDA,
  whose reductions may order additions differently between runs), runtime entry
  types, luminosity series. Red: `MethodError: objects of type Nothing are not
  callable` at execute.
- An all-hole input is the empty one: lines, `@elements`, both task kinds.
- Other invalid children are not omitted (`Float64`, `missing`, `String` keep
  their labels and late failures); a `Lattice` or `Machine` child is refused in
  `BeamLine` and the task tuples; holes among `BeamLine(; entries)` are omitted;
  `TrackingTask(nothing)` and both `StrongStrongTask` slots refuse `nothing`.
- Every input row of the constructor table and every refusal (43 cases, each
  asserting what was given and the remedy, plus the deliberate same-name parent
  `Lattice(BeamLine("R", L))` composing to `R/R/...`); linear admission (a hole-free
  256/512-element tuple is returned as itself, the omission and the positional
  admission allocate within the 2.5x linear bound the large-lattice file uses);
  the renamed top line and the machine's revalidation; the derived lattice's
  private rename with alias controls on a shared source line; an admitted task
  across a rename and a structural change; snapshots of every row, the two-name
  snapshot refused in formats 1 and 2 and through an include bundle, both
  remedies loading; MAD-X's emitted adoption spelling, the generated code
  reproducing the returned lattice.

### A lead the red runs exposed, and its cause

Rendering a "not callable" `MethodError` in the suite recursed through
`show_error_hints` -> `handle_message_nothrow` -> `show_exception_stack` (164
nested levels in a native stack captured with `eu-stack` after about three
minutes, still growing). Both red runs stopped in the same testset,
`Composition holes: other invalid children are not omitted, and a lattice or a
machine is refused as a child`, whose `missing`-child arm renders the
not-callable error through the message helper; each held its process until
stopped (`stage2/red_lattice_identity.log`, exit 143, and
`stage2/red_lattice_identity_6_14_hung.log`, the stack). The cause is in Julia 1.12.4's Base, not in Octopus, and the probes
of this record pin it down (`stage2/hint_probe.log`,
`stage2/hint_probe_catch.log`; the environment is the suite's: `using
Octopus, Test` and `test/suite/common.jl`, five `MethodError` hint handlers,
four of Base's and one of `AbstractFFTs.TestUtils`):

- `Base.nonsetable_type_hint_handler` (`base/errorshow.jl:1053`) begins `if
  ex.f == setindex!`; for a `missing` callee that is `if missing`, a
  `TypeError: non-boolean (Missing) used in boolean context`.
- `Base.Experimental.show_error_hints` (`base/experimental.jl:323-326`) catches
  it and logs it with `exception = current_exceptions()`.
- Outside a `catch`, that stack holds the `TypeError` alone: `sprint(showerror,
  missing_error)` returned in 1.231 s after printing the logged error once.
- Inside the `catch` of the `MethodError` itself, the stack holds the
  `MethodError` too; displaying it re-enters `showerror`, the same handler
  throws again, and the log re-renders the growing stack: the probe did not
  return in 300 s (exit 124), and its native stack at 120 s shows the
  15-frame cycle `show_error_hints` -> `handle_message_nothrow` ->
  `show_exception_stack` -> `show_error_hints` repeating.

A `nothing` callee does not trip the handler (`nothing == setindex!` is
`false`; rendered in 0.226 s and 0.368 s, no handler error logged). The suite's message
helpers (`msg(f) = try f() catch err; sprint(showerror, err) end` and the new
file's `_li_msg`) render inside the `catch`, so any test that renders a
`missing`-callee `MethodError` that way hangs; the new file asserts that late
failure by type (`@test_throws MethodError`), not by text.

### Red on the unfixed tree (8944351 plus the new test file only)

Run extracted, one process at a time (logs in the git-ignored
`result/api_migration_2026_12_01/stage2/`, `red_lattice_identity*.log`):

- Holes in lines: `Evaluated: ["LI_TOP/NOTHING", "LI_TOP/CELL/QF", "LI_TOP/CELL/NOTHING", ...]`;
  assemblies: `Evaluated: 25 == 14`.
- Holes in tasks: `MethodError: objects of type Nothing are not callable` from
  `_rethrow_worker_failure` at execute, both task kinds.
- Empty: three `BeamLine` spellings fail `isempty(line_entries(line))` (the
  block: 0 passed, 9 failed, 3 errored). The run then entered the
  invalid-children block, hung rendering its `missing` child's error through
  the message helper (the lead above), and was stopped at 20:19:38, 8.5 minutes
  after its start (exit 143); a second attempt at blocks 6-14 hung at the same
  place (`red_lattice_identity_6_14_hung.log`, the native stack), after which
  that arm asserts by type and the third attempt ran to the end.
- Invalid children: `BeamLine(..., lattice)` and `TrackingTask((q, lattice))`
  accepted (`occursin(".line", "ACCEPTED")` false); `BeamLine(; entries)` with a
  hole: `MethodError: no method matching _copy_line_entry(::Nothing)`;
  `TrackingTask(nothing)`: `MethodError: no method matching _element_tuple(::Nothing)`.
- Constructor rows and refusals: `MethodError: no method matching
  Lattice(::ElementSpec{:line}; reference::ReferenceParticle{Float64},
  knob_root::Symbol, eltype::DataType)`; renamed root, derived lattice, admitted
  task, snapshot: `MethodError: no method matching Lattice(::ElementSpec{:line})`.
- Linear admission: `UndefVarError: _omit_nothing not defined in Octopus`
  (the identity of a hole-free task tuple already held).
- MAD-X: `occursin("lattice = Lattice(line; ", t.julia)` false.
- The old behaviours the new tests replace, from a probe of the unfixed tree:
  a renamed root left `lattice.name == "LI_R"`; renaming a machine's first top
  line to its second's name left `keys(m) == ("LI_A", "LI_B")`;
  `with_overrides(...; name = "LI_VAR")` gave a lattice named `LI_VAR` over a
  line named `LI_SRC`; a two-name snapshot loaded silently as `("T", "LI_DBA")`;
  the MAD-X emitter wrote `lattice = Lattice("li_ring"; line=line, reference=reference, knob_root=nothing)`.

### Preservation: the stage-0 instrument before M2, after M2, after M4

`julia --project=. --threads=4 validation/api_migration_preservation.jl
backend=cpu threads=4 mode=numerics out=<dir>` (every case family, both
precisions, the default n, turns and repeats), compared by
`python3 validation/api_migration_compare.py OLD NEW`:

| Run | Tree | Exit | Wall | Records |
|---|---|---|---|---|
| before M2 | `8944351` (the instrument unmodified) | 0 | 710.76 s | 40, "API-PRESERVATION COMPLETE backend=cpu rank=0" |
| after M2 | M1+M2 (the instrument through `preservation_lattice`) | 0 | 716.30 s | 40, complete |
| after M4 | the final stage-2 tree | 0 | 704.22 s | 40, "API-PRESERVATION COMPLETE backend=cpu rank=0" |

The three comparisons (`stage2/compare_*.json`):

| Pair | Comparator exit | status / physics / configuration | Records compared | Missing / extra | Compiled absent on both |
|---|---|---|---|---|---|
| before M2 vs after M2 | 0 | exact / exact / exact | 40 | none / none | 0 |
| before M2 vs after M4 | 0 | exact / exact / exact | 40 | none / none | 0 |
| after M2 vs after M4 | 0 | exact / exact / exact | 40 | none / none | 0 |

The 40 printed digest lines of each run are identical to the other two. The
instrument builds its two lattices through `preservation_lattice` (ruling 5):
`Lattice(line; opts...)` where the adoption method exists, `Lattice(name;
line=line, opts...)` on the frozen tree `7e0b74a`, the physics inputs
identical; the before-M2 run used the instrument unmodified, so the first
comparison is also the proof that the helper changes nothing.

### Green on the stage-2 tree

- The new file, extracted (`test/run_extracted_testsets.jl`, the fourteen
  titles): first pass 12 of 14 green; the two red ones were test defects, not
  behaviour: coordinates of lost particles are NaN, which `==` never equates
  (now `isequal`, stated in the testset), and an in-memory artifact holds only
  the latest execute!'s ledger row (each snapshot is now read right after its
  execute!). Rerun: both green, 36 of 36 (the CPU and CUDA arms) and 8 of 8; the
  CUDA arms ran (no skip line in either log).
- M3 checkpoint, the 61 census testsets extracted on the M2 tree (old meaning):
  per-block pass counts identical to the pre-M2 census, 1811 passes, and the
  same six blocks stopped by the extracted runner's limits (a multi-method
  helper, a struct helper, `TOML` or `CUDA` not loaded in `Main`) with the same
  exception lines.
- The same 61 on the M4 tree, plus `MAD-X reference: source snapshots, native
  output and refusals`: per-block counts identical except `a Lattice wraps a
  line` (42 -> 45, the three flipped probes now assert full path lists and three
  unnamed refusals), 1814 passes, the same six runner-limited blocks, and the
  MAD-X reference block 15 of 15. (The runner stopped at a `madx_ptc.jl` title
  it cannot address; that file runs in the `only=` selection below.)
- One `only=` run at CI settings, `julia --project=. --threads=4 -e 'using Pkg;
  Pkg.test(test_args=["only=lattice_identity,machine_composition,large_lattice_execution,element_constructors,madx_translator,strong_beam_scales,madx_geometry,madx_ptc,madx_expressions,madx_reference"],
  julia_args=["--threads=4"])'`: exit 0, 598 s, 115 testsets, 1947 passes, no
  failure, error or broken test; per file: core 13 testsets / 162 passes (the
  Core.Box, method-overwrite, documented-export and layout sweeps among them),
  lattice_identity 14 / 248 (the CUDA arms ran, no skip), machine_composition
  21 / 195, large_lattice_execution 16 / 111, element_constructors 6 / 591,
  madx_translator 18 / 250, strong_beam_scales 9 / 62, madx_geometry 2 / 46,
  madx_ptc 9 / 161, madx_expressions 2 / 58, madx_reference 3 / 55. Not run,
  as the run itself names: legacy.jl (its lattice blocks ran extracted above),
  artifact_observers.jl, ptc_elements.jl.
- Metadata, effectiveness and snapshot (`stage2/final_checks.log`, one
  process, exit 0, 144 s): `validate_configuration_metadata()` true;
  `Octopus._machine_description_effectiveness()` passed, checked 4, errors
  none; `validate_element_metadata()` passed, 666 of 666 defaults and 37 of 37
  runtime variants, no error; `write_registry_snapshot()` rewrote
  `docs/registry_snapshot.md` byte-identical to `8944351` (`git diff --quiet`
  exit 0): stage 2 adds no export, no element kind and no policy, solver,
  task or observer option, and the snapshot records none of the moved
  surfaces (the `Lattice` field list, its constructor forms). The composing
  `Lattice` spellings forward `BeamLine`'s existing `expand` and `tags`:
  `expand` is probed there by the machine-description effectiveness check
  (`src/lattice/tools.jl`, the 2-versus-4 placement probe, now also on
  `Lattice("RING", cell, cell)`), and `tags` has no option metadata on either
  constructor (pre-existing, the open todo row).
- Stage 1's after-script rerun on the stage-2 tree (`stage2/after_metrics.log`,
  exit 0, 218 s): `validate(ElementParameterEffectivenessContract())` passed in
  124 s with its 30 metric lines identical, lists included, to stage 1's
  after-run (`stage1/after_metrics.log`, the tree committed as `8944351`, so
  the before of this stage); the metadata line, the five `element_help` length
  pairs and `snapshot equal: true` identical too.

### The neighbours re-walked

- Both task families reach their elements through the one `_element_tuple`
  (`src/tasks/Tasks.jl:319` for `TrackingTask`,
  `src/tasks/strongstrong/interface.jl:2709-2710` for the two lines of
  `StrongStrongTask`), and so do the declared-contract, declared-analysis and
  aperture collectors (`Tasks.jl:1078`, `1084`, `2484`): the record refusal
  and the hole omission (`Tasks.jl:967-974`) hold on every path a task takes,
  and `_element_tuple(nothing)` is refused by name for both (`Tasks.jl:976`,
  T6). A record given AS the task's input is still taken
  (`Tasks.jl:984`, `991`), as the ruling requires.
- `BeamLine`'s positional appender (`src/elements/beam_line.jl:353-354`) and
  its `entries` form (`beam_line.jl:561`) share `_omit_nothing`
  (`beam_line.jl:421-440`); the walk never enters an element's parameters, a
  `LineEntry` or a built line, keeps tuple and vector shapes, and returns a
  hole-free input as the same object, so the stage-1 admission bound and the
  large-line route are untouched (T9's admission bytes; the
  `large_lattice_execution.jl` file green in the `only=` run).
- The analysis inputs (`one_turn_matrix`, `analyze`) take compiled runtime
  maps through `_linearizable` (`src/analysis/one_turn_matrix.jl:213-232`),
  not specs: a `nothing` or a record inside such a tuple is the D5 class
  (unchanged by ruling, the todo row written), while a `Lattice` or `Machine`
  given whole linearizes as its line (`one_turn_matrix.jl:218-219`), which
  stage 2 did not touch.
- Every reader of a lattice's name goes through `line_name` (the section 2.6
  greps below); the `Machine` consumers (`getindex`, `haskey`, `keys`,
  `_machine_only_lattice`, the TOML writer) all read `_machine_names`, which
  revalidates the live keys (`src/lattice/Machine.jl:256, 277-306, 315-316`);
  `show` (`Machine.jl:359-367`) reads the names through `_lattice_name`
  without validating, so a broken machine still prints.
- The MAD-X emitter's two spellings (`src/lattice/madx_translate.jl:713`,
  `798`) write the adoption form, and the emitted Julia is executed by
  `Base.include_string` in `test/suite/madx_translator.jl:190, 207, 231, 247`
  and `test/suite/madx_reference.jl:99` (both files green) and by T14.
- No kernel, no `compile_runtime` method, no CUDA-reachable code and no
  worker closure changed (`git diff --stat -- src/`: ten files, all in
  `src/elements/beam_line.jl`, `src/lattice/`, `src/tasks/Tasks.jl`,
  `src/tasks/ReferenceRamp.jl` (a docstring) and one name read in
  `src/tasks/strongstrong/interface.jl:2816`); the CUDA arms of T2 and T3 ran
  on the device.

### The two name greps after the flip

`grep -rn 'getfield([^)]*, *:name)' src ext` finds 13 lines, every one a
machine's own name (`src/lattice/Machine.jl:260, 279, 298, 310, 324, 351, 364`;
`src/lattice/overrides.jl:74, 75`; `src/lattice/toml.jl:1859`;
`src/tasks/RunArtifact.jl:984`; `src/tasks/strongstrong/interface.jl:2847`) or
an observer's (`src/tasks/BeamObservers.jl:325`); `grep -rn ')), :name)' src`
finds none. No lattice field is read: the field is gone, so a missed read would
be a `FieldError`, not a stale name.

`grep -rnE '(lattice|lat|l1|l2|\.lattice)\.name\b' src` finds 8 lines: four
code reads through the delegated property (`src/tasks/ReferenceRamp.jl:405`;
`src/lattice/madx_translate.jl:642, 711, 855`) and four docstring lines
(`src/lattice/overrides.jl:4`, `src/lattice/Machine.jl:15`,
`src/lattice/Lattice.jl:291, 299`). Every read returns the top line's name.

### Source sweeps, extracted

`test/run_extracted_testsets.jl` over stage 1's eight structural blocks plus
the stage-6 pin tripwire (`stage2/sweeps_after.log`, one process, exit 0,
2026-12-01 21:40:48 to 21:45:17 EST, failed blocks 0): `No method grows a
Core.Box outside the argued allowlist` 5, `No docstring is detached by comment
lines` 11, `Every export is documented` 1, `The module precompiles without
overwriting its own methods` 5, `Architecture integrity` 50, `Every exported
API name appears in the registry snapshot` 17, `Metadata queries and the
validator check declarations, not themselves` 23, `The U12-8 probe leaves the
drift's class form as it found it` 2, and `Stage 6: the identity contract
passes on the tree with pinned metrics, and every negative is red` 179 (its
`_st6_pin_lines` count reads the new suite file too, through `_suite_lines()`).

### The three examples

`julia --project=. --threads=4 examples/<name>.jl`, one process each, in turn
(`stage2/example_<name>.log`):

| Example | Exit | Wall | What it printed |
|---|---|---|---|
| `machine_description.jl` | 0 | 84.33 s | `Machine("EXAMPLE": 2 lattices HSR (4 placements), ESR (3 placements), ...)`, paths `HSR/FODO/QF` ..., `MACHINE-DESCRIPTION-EXAMPLE-PASS turns=3 particles=128` |
| `strong_strong_tracking.jl` | 0 | 131.35 s | the CUDA policy (auto), `Machine("EIC": 2 lattices ESR (13 placements), HSR (12 placements), ...)`, the artifact and snapshot paths, both beams' rms |
| `twiss_dispersion_dba_ring.jl` | 0 | 82.63 s | `Lattice("DBA_RING": 10 placements, 5.25 m, ...)`, `status = passed`, every identity check within its printed bound |

The keys and names are the adopted lines' own (`HSR`, `ESR`, `DBA_RING`):
every example site was an equal-name `Lattice("X"; line = X, ...)`, which M2
rewrote to `Lattice(X; ...)` without renaming anything.

### M5: the instrumented sweep for a surviving old spelling

After ruling 1 the one old spelling that stays silent is an explicit name over
a single line whose name differs (`Lattice("R"; line = L)` or `Lattice("R",
L)` with `L.name != "R"`): it now composes, every path gaining the prefix
`R/`. The sweep redefines the private composition step
(`_lattice_composed_line`, `src/lattice/Lattice.jl:548`) with its body
unchanged plus one log line (explicit name, the input line's name, the first
frame outside `src/`); the body was checked identical to the source by a
diff of the prelude minus its log block. Two routes, so that no block is cut
short by the extracted runner's limits:

- A, the driver: `Pkg.test(test_args=["only=lattice_identity,machine_composition,large_lattice_execution,element_constructors,madx_translator,strong_beam_scales,madx_geometry,madx_ptc,madx_expressions,madx_reference"],
  julia_args=["--threads=4", "-L", <prelude>])` with
  `JULIA_PKG_PRECOMPILE_AUTO=0` (`stage2/m5_sweep_pkgtest.log`): exit 0,
  558.49 s, 115 testsets, 1947 passes, no failure, error or broken test (the
  same totals as the clean `only=` run), the prelude's overwrite warning
  printed once in the test process, no CUDA skip line. (A first attempt
  without the switch stopped before any test: Pkg hands `julia_args` to a
  cache-flags probe whose stdout it parses, and the prelude's banner broke the
  parse, `stage2/m5_sweep_pkgtest_attempt1_stdout_parse.log`; with the switch
  off, neither that probe nor Pkg's precompile runs, so `-L` reaches the test
  process only.) Logged: 17 single-line compositions, all in
  `lattice_identity.jl` (13 deliberate compositions of the table's rows, 4
  equal-name spellings that ruling 1 refuses, each asserted refused); 0
  anywhere else.
- B, the legacy blocks: the 36 `legacy.jl` titles of the census, extracted
  with the same body and log (`stage2/m5_sweep_legacy.log`): exit 0, 36
  testsets, 1438 passes, no failure, error or broken test, failed blocks 0
  (`Machine description: a Lattice wraps a line and is accepted where the line
  is` 45 of 45, with the restored remedy clause). Logged: 0. A positive control
  shows the instrument live in this runner: the same prelude over `Lattice
  identity: every input row of the constructor table builds the top line it
  names` logged its 6 deliberate compositions
  (`stage2/m5_control_extracted.log`, 21 of 21).

M5's count (the three logs are committed in the evidence directory): 17
single-line compositions in the instrumented driver run, every
one in `test/suite/lattice_identity.jl` (13 deliberate rows at
`lattice_identity.jl:241, 275, 446, 519`, and the 4 equal-name spellings of
the refusal table at `lattice_identity.jl:375-378`, each asserted refused),
and 0 in `legacy.jl`; 0 outside the new file. Outside the suite, a static
listing finds no explicit-name construction in `examples/`, `validation/`
(but the old-tree branch of `preservation_lattice`, never taken on this tree)
or `profiling/`: every site there adopts.

### Ruling 5 on the frozen tree

The stage-2 instrument was run against the frozen tree itself: `git archive
7e0b74a` into scratch, compiled into a scratch depot placed first in the depot
path (`JULIA_DEPOT_PATH=<scratch>:<user depot>:`, so no cache in the user's
depot was written), and `julia --project=<archive> --threads=4
validation/api_migration_preservation.jl backend=cpu threads=4 mode=numerics
out=<dir>` (`stage2/preservation_frozen_7e0b74a.log`): Octopus loaded from the
archive, `hasmethod(Lattice, Tuple{ElementSpec{:line}})` false there (so the
helper took the keyword branch), exit 0, 701.98 s, "API-PRESERVATION COMPLETE
backend=cpu rank=0". Against the after-M4 run the comparator gave exit 0,
`exact` / `exact` / `exact`, 40 records compared, none missing or extra
(`stage2/compare_frozen_7e0b74a_vs_after_m4.json`). The 40 printed case-digest
lines of all four runs (before M2, after M2, after M4, frozen tree) are
identical (sorted-line hash `bff6871213fe0ee0`); the one other printed line
that differs, the self-controls' refusal texts, differs only in the name of a
temporary directory. (A first attempt with `JULIA_DEPOT_PATH=<scratch>:` found
no package sources, because that trailing empty entry expands to the bundled
depots without the user's; `stage2/preservation_frozen_attempt1_depot.log`.)
So the instrument stays runnable on `7e0b74a`, and the stage-2 tree reproduces
the frozen tree's CPU numerics records exactly, both precisions, every case
family.

### What stage 2 did not verify

- No fast lane and no full gate (by the brief); the gate is the pair's, after
  review. `legacy.jl` was not run whole: its lattice blocks ran extracted (the
  census titles, the M5 legacy sweep) and the stage-6 pin tripwire ran
  extracted; `artifact_observers.jl` and `ptc_elements.jl` did not run at all.
- The `PublicConfigurationEffectivenessContract` (full lane only) did not run;
  stage 2 adds no policy, solver or task option, and
  `validate_configuration_metadata()` passed.
- The preservation instrument ran its CPU numerics arm only (every case family,
  both precisions); its CUDA, MPI, compilation and performance arms did not
  run in stage 2. No thread-count invariance run (no worker closure,
  reduction, chunk grid or counter-RNG site changed).
- No AVX2 parity arm and no CI.
- The examples were run for "the script runs"; their numbers were not
  compared with a pre-stage run.
- The error-display lead is a Julia 1.12.4 Base defect reproduced in a probe;
  no Octopus change addresses it, and no suite helper was changed to render
  outside its `catch`.
- The effectiveness metrics of this stage's "before" are stage 1's after-run on
  the tree the coordinator committed as `8944351`; they were not re-measured on
  `8944351` itself.

## The reviews and their dispositions

Two independent reviews, one per stage, each read the stage's diff and its
neighbours in phase 1 and measured its leads in phase 2 on `9016ea1` once the
lane had released Julia; the coordinator wrote the dispositions into each
report. Every lead, its measurement and its disposition:

| Lead (severity) | What it found | Measured (phase 2) | Disposition |
|---|---|---|---|
| S1-1 (Moderate) | the object conveniences `CrabDispersionSpec(d; ...)`, `MomentumDispersionSpec(d; ...)`, `XYCouplingSpec(t; ...)`, untyped and `{T}`, spliced the caller's keywords after the object's, so a flat `zeta1`, `eta1`, `r1` or `mode` replaced the object's value silently | Q1a-Q1d: `0.5`, `0.5`, `0.9`, `XY_MODEB`, no error; the sibling `Linear6DSpec(o1, o2; beta1 = ...)` refused (Q1e) | FIX |
| S3-1 (Minor) | the crab spec's indexer `spec[row, harmonic]` read the harmonic tuples with a bare `param`, so a raw spec the compile accepted (R3) threw a raw `KeyError` | Q2a compiles; Q2b `KeyError(:strengthX)` | FIX |
| G6 coverage gap | the typed-form `numeric_type` refusal held on `RBendSpec{T}` and on the typed positional RF and accelerating forms, but no suite test executed them | Q3, Q4: refused as designed | FIX (tests) |
| Q5-Q9 | the class form infers `N` from a raw template; the reader's re-claim of an auto id warns once; snapshot equality; a complex vector strength; an `Int32` `N` stored as `Int` | as predicted | recorded; no change |
| W5-1 (Moderate, low exposure) | ruling 1's equal-name refusal keyed on the raw input shape, so a hole or a one-element collection beside the same-named line composed `R/R/...` | P1: 1 of 7 spellings refused, 6 composed `["R/R/QUADRUPOLE"]` | FIX |
| W5-2 (Minor) | the D8 remedy for the line's computed keys `L` and `entries` named a `BeamLine(...; L = ...)` spelling that `BeamLine` refuses | P2: the remedy text and `BeamLine`'s own refusal | FIX |
| W5-3 (Minor) | `eltype` was checked after the top line was built, so an identity refusal took precedence | P8: ruling 1's text first | FIX |
| W6-1 (Minor) | the reader's acceptance of a suffixed root with `name = key` is reachable only by hand and pinned by no test; its remedy printed the header unquoted, which TOML reads as a comment | P3: refused without `name`, loads with it; the writer gives the root the plain id | FIX (test, quoting) |
| W4-1 (Minor, new in phase 2) | the comment above `_omit_nothing` claimed a hole-free input costs no allocation | P4: 6208 bytes at 256 children, 12352 at 512 (about 24 a child), 2% of `BeamLine`'s own bytes; the T9 bound holds | FIX (comment) |
| W8-1 (Minor) | the census numbers in two committed texts traced only to `/tmp`, and 537 and 534 were unreconciled | phase 1 listing | FIX (evidence, text) |
| W8-2 (Minor) | the stage-2 draft said the `getfield` grep finds 15 lines; it finds 13 | phase 1 grep | FIX (number) |
| P4 identity, P5-P7, P9 | the walkers, the machine-level rename, MAD-X with a knob, the legacy probe block | clean, as predicted | recorded; no change |
| The error-display loop (worker lead) | Julia 1.12.4 renders a `missing`-callee `MethodError` without end inside its own `catch` | reproduced by both reviewers without Octopus | LEDGER: a `docs/todo.md` row and an experiences paragraph |
| LANE-1 (the lane's red) | `_ec_rng_registry() == before` is three-valued once a stream claim's `auto` is `missing` | the lane's ten errors | FIX (test side) |
| The positional `BeamLine`'s keywords (the coordinator, at the batch) | `BeamLine(name, children...; ...)` overwrote a `name` or `entries` keyword silently; `BeamLine("R"; entries = ...)` returned an empty line | the batch's red control (`0 === nothing`) | FIX |

## The correction batch (2026-12-02)

Every FIX of the dispositions, in the coordinator's order, by the stage owner,
on `9016ea1` plus the coordinator's documentation edits. Each code fix's test
was written first and shown red on the unfixed source, then green. Line numbers
are the pair's final tree. One Julia process at a time throughout; the red and
green runs extract the touched testsets through `test/run_extracted_testsets.jl`
with a ForwardDiff prelude (`pair12/*.log`).

**LANE-1, the lane's red (test side).** `_RngIdClaim.auto` is documented as
`nothing`, a class `Symbol`, or `missing` for an explicit claim of an automatic
id more than `_RNG_ID_CLASS_WINDOW` (65536) assignments old
(`src/math/counter_rng.jl:49-54`, returned at `:164` and `:166`); after
thousands of testsets the lane's registry held such a claim, and `==` over the
registry value (`_ec_rng_registry()`) is then `missing`. Red: the lane log
(above), and bare Julia, `(missing, Symbol[]) == (missing, Symbol[])` is
`missing` while `isequal` is `true` (and `false` for a changed claim); and an
extracted run of the unfixed testset under a prelude that recreates the lane's
state (an id auto-assigned, the counter moved 65537 past it, the id claimed:
`auto === missing`, counter 65538) gave the lane's numbers exactly, 52 passed
and 10 errored of 62, "Expression evaluated to non-Boolean ... Value: missing"
(`pair12/lane1_red_extracted_lane_state.log`, wall 30.18 s). Fix: both pins
compare with `isequal` (`test/suite/element_constructors.jl:617, 641`) and the
helper's comment names the documented domain and this lane
(`element_constructors.jl:138-149`). Green: 62 of 62 under the same lane-state
prelude (wall 26.17 s), and 62 of 62 in the plain extracted run below. A grep
of `test/` for other pins over registry values: `_RNG_ID_REGISTRY` and `.auto`
are read only by this helper (`element_constructors.jl:148-149`) and by two
`Base.summarysize` probes (`legacy.jl:27471, 27476`, numbers);
`_rng_id_held` and `_rng_id_held_by`, pinned in about twenty `@test` lines of
`legacy.jl`, return a `Bool` by construction (`counter_rng.jl:188-199,
218-230`); the counter pins compare `UInt64`s. No other pin needed the change.
The final lane is the green of record.

**W5-1 (Moderate).** Ruling 1 now reads the effective input, the children
`BeamLine` would place: `_lattice_sole_child` (`src/lattice/Lattice.jl:595-615`)
walks holes and tuples and vectors as `_append_line_child!` does, stops at the
second child and does not specialize on the input's tuple type; the refusal
(`Lattice.jl:576-585`) keeps its message and remedy, adding when the input was
wrapped that it "places that one line once its holes are omitted and its
tuples and vectors flattened". Red: the review's P1 (1 of 7 spellings refused);
the refusal testset with the six P1 spellings and two more (`Lattice("LI_RING",
ring, ())`, `Lattice("LI_RING", [[ring], nothing])`) as cases
(`test/suite/lattice_identity.jl:379-390`) failed them on the unfixed source:
"ACCEPTED" for all eight. Controls that must still compose
(`lattice_identity.jl:413-416`): the deliberate parent
`Lattice(BeamLine("LI_RING", ring))` (paths `LI_RING/LI_RING/...`), another name
over the one line, the same name over two children. The `Lattice` docstring and
`docs/public_api.md` state the effective-input reading.

**S1-1 (Moderate).** The six object conveniences refuse by name every flat
keyword their object determines (`src/elements/linear_maps.jl:116-121` the
shared refusal, `:123`, `:246`, `:386` the keys, `:134-141`, `:258-265`,
`:398-405` the methods), "`CrabDispersionSpec(d)` takes zeta1, zeta2, zeta3,
zeta4 from the CanonicalDispersion; zeta1 cannot be given beside it (give one
form)", as `Linear6DSpec(o1, o2)` words it; the docstrings, the coupling help
text and `docs/public_api.md` say so. Testset A derives the object
conveniences from the methods as it derives the positional ones
(`_ec_object_forms`, `element_constructors.jl:90-107`: a positional argument
that is neither a declared parameter nor an element spec), finds what each
takes from its object by building from two different objects
(`_ec_object_fixtures`, `:114-123`), refuses each such key beside the object
given the other object's value or the object's own, and pins the derived set
(`:249-282`: eight methods of four kinds, `Linear6DSpec(o1, o2)` included, with
`zeta1..4`, `eta1..4`, `mode, r1..4`, and `alpha1, alpha2, beta1, beta2` from
the fixtures). Red: the review's Q1a-Q1d; testset A on the unfixed source, 343
passed and 52 failed of 395, every failure "ACCEPTED" from one of the six
methods (8, 8, 8, 8, 10, 10), `Linear6DSpec` refusing already
(`pair12/red_testsetA_unfixed_src_3.log`, wall 34.39 s; two earlier red runs
of the new block stopped on the test's own derivation, a bounded type
parameter compared with `<:` and a `Union` argument type, both fixed in the
helper before this one).

**S3-1 (Minor).** `_spec_cavity_get` (`src/elements/crab_cavity.jl:547-560`)
reads the three harmonic tuples through `_declared_param`, as
`ThinCrabCavity(spec)` does, and an omitted tuple (its declared default `()`)
reads the compile's zero fill, `zero(numeric_type(spec))` (`_harmonic_tuple`).
Red: the review's Q2b, `KeyError(:strengthX)`; the raw-crab testset with the
new pins (`test/suite/element_constructors.jl:708-714`: the omitted row reads
`0.0` at both harmonics, the kept rows their stored values) failed 3 of 32 on
the unfixed source.

**The G6 coverage gap.** Testset A asserts the typed-form `numeric_type`
refusal on every typed positional form it derives (`element_constructors.jl:205-208`;
the RF and accelerating cavities of the review's Q4, the crab cavity's
`{N,T}` and both Lorentz boosts), and on every registered friendly alias,
derived from `ELEMENT_META_BY_FRIENDLY_TYPE` and pinned as `[:RBendSpec]`
(`:233-240`, the review's Q3 spelling, refusal and equal-type storage). These
assert behaviour the review found sound, so they were green on the unfixed
source too; they are coverage, not a fix.

**W5-2 (Minor).** `L` and `entries`, the line parameters a composition computes
from its children (`_LATTICE_COMPUTED_LINE_PARAMS`, `src/lattice/Lattice.jl:419-424`),
are refused as such: "`L` is computed from the children (the line's length, the
sum of its contents' lengths) and cannot be set on a lattice or on its line:
remove it; to change it, change the children" (`Lattice.jl:489-493`); every
other line parameter keeps the build-and-adopt remedy, which `BeamLine` takes
(the control `BeamLine("NAME", q; x_offset = 1.0e-3)` in
`lattice_identity.jl:420`). Red: the review's P2; the refusal testset's two new
cases and the absence of the old remedy text failed (3 of the testset's 12
failures on the unfixed source).

**W5-3 (Minor).** `eltype` is checked before any line is built
(`Lattice.jl:467-472`), its message prefixed with the spelling's name, or the
adopted line's (`Lattice("DBA")`, unchanged for adoption). Red: the review's
P8; the case `Lattice("LI_RING", ring; eltype = String)` gave ruling 1's text
on the unfixed source (1 of the 12).

**W6-1 (Minor).** No writer emits a suffixed root (`_toml_collect_objects!`
pushes the top line first, `src/lattice/toml.jl:1093`, so the root takes the
plain id); the reader's branch is pinned by a hand-written snapshot in the
snapshot testset (`test/suite/lattice_identity.jl:594-611`): the writer-side
control (the `LI_NEST` nest writes `line = "LI_NEST"` and a
`[lattices.LI_NEST.lines."LI_NEST#2"]` table carrying `name = "LI_NEST"`), the
root edited to `R#2` refused with the add-name remedy, and the same file with
`name = "R"` loading as `R` with the paths `["R/QUADRUPOLE"]`. The remedy now
spells its headers through `_toml_key`, as the writer does
(`[lattices.R.lines."R#2"]`; an unquoted `#` starts a TOML comment), and a
comment at the branch says it is reachable by hand only (`toml.jl:1689-1705`).
Red: the review's P3 measured the branch; the quoted-header assertion failed on
the unfixed source (the snapshot testset 21 of 22).

**W4-1 (Minor).** The comment above `_omit_nothing`
(`src/elements/beam_line.jl:416-423`) states the measured cost, about 24 bytes
a child (6208 at 256 children, 12352 at 512, 2% of `BeamLine`'s own bytes), and
names the pin, the admission testset's 2.5 linear bound; no code change.

**W8-1 and W8-2 (Minor).** The census and the M5 logs are committed in the
evidence directory with a README stating the split and the command; its
`derive_census.py` reproduces the two derived census tables byte for byte from
the census rows, reading the census tree's sources through `git show 8944351`.
The split, from the 537 census rows: 394 adoption spellings (record name equal
to the line's) and 143 with two names, 3 of which passed a `line` that was not
a line (the old refusal probes, constructing nothing), so 534 constructions with
a line = 394 + 140. The design note's ruling text (the coordinator's edit) says
"394 of the 534 ... out of 537 census rows of which three" and
`docs/experiences.md` says "140 of the 534": they agree. The stage-2 section's
`getfield` count is 13, the grep's (it was 15 in the draft); on the final tree
the same 13 sites, `toml.jl` now at `:1866`.

**The ledger.** A `docs/todo.md` row for the Julia 1.12.4 error-display loop
(the mechanism, the bare repro measured again for the row: no return in 60 s,
`timeout` exit 124, while the same error bound in the `catch` and rendered after
it returns, the process taking 1.33 s; the exposure; the remedy), and a
paragraph under "Code that runs only on the failure path is the least-tested
code" in `docs/experiences.md`.

**The positional `BeamLine`'s `name` and `entries` keywords (the coordinator's
addition, beside the F3 funnel).** `BeamLine(name, children...; kwargs...)` set
`params[:name]` and `params[:entries]` after copying the keywords, so a `name =`
or `entries =` keyword was overwritten without a word, and `BeamLine("R";
entries = [e1, e2])`, which has no children, returned an EMPTY line named R,
dropping the caller's placements. Both keywords are now refused by name before
anything is built (`_refuse_positional_line_keywords`,
`src/elements/beam_line.jl:373-390`, called at `:354`): the name "is given twice,
positionally and as `name =`, refused even when equal: give it once, as the
first argument"; `entries` "is the keyword form's argument ...: give the
placements as the keyword form BeamLine(; name = "R", entries = ...) or as
positional children, BeamLine("R", children...), not both". The keyword-only
form `BeamLine(; name, entries)` is unchanged; the positional docstring and the
line kind's help say so. Before the change, a parse of every `BeamLine(` call in
`src ext test validation profiling examples docs` (`Base.JuliaSyntax`, the `.jl`
files and the fenced code blocks of the `.md` files, multi-line calls included;
950 files, 505 fenced blocks, 720 calls; plus a single-line scan of the `.md`
prose) found no positional call with a `name` or `entries` keyword. It found
seven positional calls with a keyword splat, none of which can carry either key:
the method's own signature, `Lattice.jl:587` (`build` holds `expand` and `tags`
only), and `legacy.jl:28373-28417` (`mis`, a NamedTuple of misalignment keys).
`@elements` moves an explicit `name =` of a `line(...)` to the first positional
argument and deletes the keyword (`src/lattice/elements_macro.jl:286-290`), so
none reaches the method from there. Red: a new testset beside the admission
ones (`test/suite/lattice_identity.jl:449-480`) failed 5 of 8 on the unfixed
source: its control measured the drop, `Evaluated: 0 === nothing` (the caller's
two placements became zero), and the four refusals were "ACCEPTED"; the
keyword-only form, a positional line with a placement key (`x_offset`) and one
with an undeclared metadata key (`li_kw_note`, stored with the usual warning)
built on both sides. Green: 8 of 8, with every `lattice_identity.jl` testset and
the five `machine_composition.jl` blocks that build lines with keywords
("Machine composition: admitted nested placements observe source override
mutations" 2, "... changed admitted assembly boundaries fail explicitly on both
task kinds" 6, "... expansion is explicit and the default preserves legacy
construction" 17, "... reflection and knob reports follow full retained
occurrences" 4, "... structural nesting reaches unchanged CPU tracking
consumers" 4).

**The batch's checks**, every Julia process alone on the host (`ps` before
each), on `9016ea1` plus the batch:

| Check | Exit | Wall | Counts | Log (`pair12/`) |
|---|---|---|---|---|
| LANE-1 red, the unfixed testset under the lane-state prelude | 1 | 30.18 s | 52 passed, 10 errored of 62 | `lane1_red_extracted_lane_state.log` |
| LANE-1 green, the same prelude | 0 | 26.17 s | 62 of 62 | `lane1_green_extracted_lane_state.log` |
| Red, the four touched testsets on the unfixed source | 1 | 52.09 s | refusal testset 48 passed, 12 failed; snapshot testset 21, 1; testset A 322, 31 (its object block's derivation still wrong, see S1-1); raw crab 29, 3 | `red_touched_unfixed_src.log` |
| Red, testset A again after the derivation's two fixes | 1, 1 | 33.88 s, 34.39 s | an error in the helper; then 343 passed, 52 failed of 395 | `red_testsetA_unfixed_src_{2,3}.log` |
| Green, the twenty testsets of `lattice_identity.jl` and `element_constructors.jl` | 0 | 246.16 s | 968 assertions, no failure, error or broken test; the CUDA arms ran (36 and 16, no skip line) | `green_li_ec_extracted.log` |
| `validate_configuration_metadata()`, the machine-description effectiveness probe, `validate_element_metadata()`, `write_registry_snapshot()` | 0 | 175.91 s | `true`; passed, checked 4, no error; passed, 666 of 666 and 37 of 37; `docs/registry_snapshot.md` byte-identical (`git diff --quiet` exit 0) | `final_checks.log` |
| The finished tree: the twenty testsets and the three `legacy.jl` blocks that read the changed paths ("LinearOptics: the shared optics object feeds every consumer by one flattening rule" 114, "Strong beam element stage 1 ...: the self-contained GaussianStrongBeamSpec" 61, "Machine description: a Lattice wraps a line and is accepted where the line is" 45) | 0 | 262.60 s | 23 testsets, 1188 assertions, no failure, error or broken test | `final_touched_extracted.log` |
| The source sweeps, extracted last: the Core.Box tripwire, the detached-docstring sweep, the documented exports, the overwrite-free precompile, "Architecture integrity" (the docs index rule among its 50), the snapshot's export list, the metadata queries, U12-8, and the stage-6 block with `_st6_pin_lines` | 0 | 267.66 s | 5, 11, 1, 5, 50, 17, 23, 2, 179 | `sweeps_final.log` |
| The docs index replica (bare Julia, `core.jl`'s rule copied verbatim; `core.jl` unchanged since `7e0b74a`) | 0 | 0.91 s | 14 wholesale markers; unindexed 0, dangling 0, stale 0 | (terminal) |
| The bare-Julia display-loop repro of the todo row | 124, 0 | 60.09 s, 1.33 s | inside the `catch`: no return in 60 s, 110079 bytes of log; outside: 200 characters | `bare_{inside,outside}_catch.log` (scratch) |
| The positional-`BeamLine` keyword item, red: its new testset on the unfixed source | 1 | 11.09 s | 3 passed, 5 failed of 8 (`0 === nothing`, four "ACCEPTED") | `kw_red_unfixed_src.log` |
| ... green: the fifteen `lattice_identity.jl` testsets and the five `machine_composition.jl` blocks above | 0 | 196.49 s | 20 testsets, 310 assertions, no failure, error or broken test; the new testset 8 of 8 | `kw_green_extracted.log` |
| ... the Core.Box tripwire, the detached-docstring sweep and the stage-6 block with `_st6_pin_lines`, extracted again after it | 0 | 117.32 s | 5, 11, 179 | `sweeps3_after_kw.log` |

## What the pair did not verify

Each stage's own list is in its section above; for the pair as closed:

- The final fast lane on the finished tree ran green after the correction
  batch (attempt 3 in the lane table: 605 summaries, 162,454 passes, 19 `LANE
  SKIP`): the first lane in which `test/suite/lattice_identity.jl` ran at all,
  its 15 testsets passing. What a fast lane skips (the 19 `LANE SKIP` sections,
  the examples, the CUDA-arm testset of the full lane) stays unverified until
  the campaign's full gate.
- No full gate and no CI: the campaign owes one full gate before its push, at
  the end of the migration.
- The preservation instrument was not rerun after the correction batch. Every
  correction refuses a spelling that was accepted, reorders two refusals,
  changes message text or reads an omitted crab tuple as the zero the compile
  already used; none changes what an accepted spelling builds. That is argued
  from the diff, not measured.
- The M5 instrument logged single-`BeamLine` inputs only; after W5-1 widened
  ruling 1 to the effective input, no instrumented sweep looked for a wrapped
  same-named line. A static listing found none outside the new test file, and
  the final lane runs every suite file under the new rule.
- The object-form derivation in testset A finds what an object determines by
  building from two fixture objects; a field equal in both fixtures is not
  found. The fixtures differ in every field the three single-object kinds
  read; the two `LinearOptics` points differ in `beta` and `alpha` only, so
  for `Linear6DSpec(o1, o2)` the block exercises those four keys and not its
  other optics keys (`zeta`, `eta`, `R`, `form`; `dmu` is an input of that
  form, refused only when it disagrees with the points' phases). The derived
  sets are pinned, so a change of either shows.
- The Julia 1.12.4 display loop is reproduced, not fixed: it is Base's; the
  suite's message helpers still render inside their `catch`, and only the
  testset that reaches a `missing` callee asserts by type.
- After the positional-`BeamLine` keyword item, the metadata validators and
  `write_registry_snapshot()` were not rerun (the item adds a refusal and help
  text, no export, kind or option), and the full sweep set ran before it (only
  the three sweeps above ran after). A call that passes `name` or `entries`
  through a runtime keyword splat is judged by the final lane, not by the
  static parse.
- MPI, the AVX2 parity arm and the preservation instrument's CUDA, MPI,
  compilation and performance arms did not run in this pair.
