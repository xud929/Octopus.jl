# The parallel gate, stage 2: every area a worker, the default flipped, CI in shards (2026-12-05)

**Status (2026-12-05).** Implemented in four commits on `main` after the owner's approval
(`d86611f`, `../HANDOFF.md` section 8): the peel (`277a533`), the driver, CI and documentation
(`f042515`), the independent review's fixes (`aa0f555`), and the one red unit the first
diagnostic run found (`2625f1b`). The gates, the equivalence and the CI run of the push are
sections 4 and 5, filled by the gate-record commit from the logs. Plan step 3 of the owner's
decisions of 2026-12-04/05 ([record](owner_decisions_2026_12_05.md), decision 2; audit lead
U33-5). Design: [`../design/testing_lanes.md`](../design/testing_lanes.md), section 6.1.

## 1. What landed

**The peel** (`277a533`). A helper agent (high effort, an isolated worktree, structural checks
only, no suite run) moved everything left in `test/suite/legacy.jl` through
`test/move_testsets.jl`, the lists of [`suite_split_2026_11_27_peels.md`](suite_split_2026_11_27_peels.md)
refreshed on the tree first: 631 top-level expressions (437 testsets, 13 lane-gated blocks, 3
untitled blocks, 1 stray string, 163 definitions, 14 methods), all moved, the file removed.

| file | top-level expressions | testset units | helpers moved with them |
|---|---|---|---|
| `analysis_twiss.jl` | 249 (248 once its stray docstring was attached, `f042515`) | 113 | the stage 3 to 6 Twiss fixture families (136 names) |
| `lattice_machine.jl` | 72 | 69 | `_KnobMutatingVector` and its two methods |
| `elements_tracking.jl` | 99 (the `TRANSITION_NODES` block among them) | 91 | 7, the transition reference among them |
| `beam_core.jl` | 48 | 39 | three probe types and their six methods |
| `strong_strong.jl` | 97 | 94 (with the two CUDA blocks) | `test_beam` and the non-finite helpers |
| `cuda.jl` | 13 | 13 | none |
| `turn_modulation.jl` | 20 | 15 | the forwarding-op probes |
| `contracts_metadata.jl` | 15 | 15 | none |
| `artifact_observers.jl` | +7 | +3 (the three owed testsets) | `_FixGCountingVec` and its methods |
| `common.jl` | +11 | 0 | `_ST6_PIN`, the two test observers, the loss fixtures, `aperture_beam`, `coords_identical` |

The census found what the API cleanup had renamed: five listed titles under new names and three
new testsets, each placed by subject (the agent's report; the peel lists themselves are frozen and
unchanged). The mover gained `--spans` (an untitled unit by its exact line span: the two
`if _HAS_CUDA` blocks went to `strong_strong.jl`, whose solvers their parity testsets pin, and
the `TRANSITION_NODES` block to `elements_tracking.jl` with its two users) and `--gap-comments`
(the 25 section comments a blank line separated from their units moved with them). The checks,
by the agent's own script: titles 684 before and after as multisets, 737 literal `@testset`
titles nested ones included, the non-blank lines of the old files equal to the new ones' as
multisets but for the headers, the `_SUITE_FILES` lines and four comments that named
`legacy.jl`, the layout rule green on 29 files, the suite-text pins (`_st6_pin_lines`, the
GPU-only block count, the declared-classes set, the Twiss acceptance-windows prelude) unchanged.
The eight files sit after `core.jl` in `_SUITE_FILES` in the peel lists' order.

**The driver, CI and documentation** (`f042515`):

- *The default.* Plain `Pkg.test()` runs the parallel form; `parallel=<N>` sets the workers at
  a time, otherwise `_default_workers()` derives them, `clamp(min(threads ÷ (2 × worker
  threads), memory ÷ 6 GiB, 8), 1, 8)`, printed with its terms in the banner. `parallel=off` is
  the sequential form. The arguments refuse every meaningless combination by name
  (`idle_limit=` and `keep_going=true` with `parallel=off`, `shard=` with `only=` or
  `parallel=off`, `shard_report=` without `shard=`, a worker's own arguments with any of them).
- *The order.* `test/suite_minutes.tsv`, each file's wall as a worker with CUDA active and
  without, orders the workers slowest first (`pw_order`) instead of stage 1's proxy; the
  layout testset holds its files equal to the suite's; `test/suite_minutes.jl` rewrites it.
- *The bracket* (U33-5): `pw_bracket`, `pw_include_sequential` and the `bracket` keyword of
  `pw_include`; `_SUITE_BRACKET` in `common.jl` saves Octopus's global seed and method,
  `Random`'s default RNG and the task's seed before every testset unit, in both forms, and
  restores them after it.
- *The shards.* `shard=<k>/<n>`, `shard_report=<path>`, `pw_shards`, `pw_suite_digest`,
  `pw_write_shard_report`, `pw_read_shard_report`, `pw_join_shards` and
  `test/join_shard_reports.jl`; `.github/workflows/ci.yml` as six shard jobs and a join job.
- *Self-tests* in `core.jl`: the real bracket through both includes and its red case without
  it, the table reader's refusals, the order and the shards, the join on a clean pair and on
  each violation, the join's command line, and a live pair of units that holds the driver to
  bracketing `core.jl` itself.
- *Text*: `AGENTS.md` (the owner's text, word for word), `testing_lanes.md` (status, section 1,
  section 6.1), `development_workflow.md`, `docs/README.md`; neighbours of the peel: the
  `_ST6_PIN` and `_ST6_REOPEN` comments and the identity contract's pointer name the files the
  pins now live in, and `_st4b_b_fake_run`'s docstring, detached since before the peel, is
  attached.

## 2. What running every area alone found

The bracket's first live run (`only=core`, both forms, on the pre-peel tree) was red on the new
self-test's own assertion that the bracket's stack is empty: inside a bracketed unit it holds
that unit's entry. The assertion compares the depth before and after now.

`@testset` starts its body from the task's seed (`Random.get_tls_seed()`), not from the default
RNG's state (Test.jl, Julia 1.12.4, lines 1768-1790; measured: three testsets around a
`rand(10)` drew the same first number). So draws between testsets change nothing, and a
`Random.seed!` outside a testset reseeds every testset after it. The bracket saves the task's
seed with the default RNG, as `@testset` does; its first version saved the default RNG alone, and
its own red case (a `Random.seed!` in a block unit) showed it.

The keep-going diagnostic of the merged tree (`f042515`; CUDA active; the default, eight workers;
22.8 min; `result/gates/stage2/diag1_keepgoing.log`) ran all 28 files and 689 testset units, the
accounting clean (0 exactly-once violations), with one red unit: in `strong_strong.jl`,
"Strong-strong lines bind the survey, the apertures and the reference chain as a TrackingTask line
does", three of its 53 assertions, each a `TrackingTask` beam against its `StrongStrongTask` twin
through a zero-strength collision, compared bitwise (the drift line and the cavity line on the CPU,
the cavity line on CUDA). Green extracted, alone and after its nine titled predecessors. Bisected in
workers over truncated copies of the file (`only=strong_strong`): green alone (one unit), green
after the file's first block, red after units 2 to 6, green after units 7 to 10. Units 2 to 6 draw
three automatic stream ids, so the counter gave the testset `rid = 1000004` instead of `1000001`,
and with that beam one particle of 64 came back one ulp off in `y` (0.01674380183542235 against
...345), on the CPU and the device alike; repeats of either task kind were bitwise. The cause is the
premise: a zero-strength soft-Gaussian kick adds exactly 0.0, but the slice-pair collision first
drifts each particle to the collision point and back (`_forward_virtual_drift`,
`_reverse_virtual_drift`: `y + S py`, then `- S py`), which is the identity to rounding only.
Every gate before had handed the testset ids whose beams rounded back exactly. Fixed in the test
(`2625f1b`): the twins agree within 8 ulps of each coordinate's largest magnitude (two ulps of
`max(|y|, |S py|)` per crossing, one crossing per turn, fourfold headroom), the defects they pin
having moved `z` by 0.1986; the same data then passed, 93 of 93, CUDA active. The two other
zero-strength Gaussian solvers of the suite assert finiteness and luminosity, not coordinates.

The memory monitor of that run (`result/gates/stage2/diag1_rss.tsv`, every 15 s): at most 61
julia and launcher processes, 54.2 GiB together, 3.7 GiB the largest; the load average at most
24.6 of 128 hardware threads; the device at most 5.2 GiB of 24. The memory term of the default worker count (one per
6 GiB) is 1.6 times the largest process measured.

## 2b. The independent review, and what it changed

The approved setup ended with an independent review of the driver and CI changes (xhigh,
read-only, synthetic probes only, no package load) on `f042515`. No high-severity finding (no
red suite readable as green, no check silently not run, nothing in CI doing other than it
claims); the probes confirmed the bracket changes no unit's evaluation (a global assigned in a
block, a function and a `const` defined in one, a `let` with a `return`, a `module`, a `for`:
identical through the plain include and both bracketed ones), that `@testset` restores exactly
the default RNG and the task's seed on 1.12.4, that every argument combination behaves, that the
default worker count is never 0, that the split is identical under 200 shuffles in both columns,
that the shard reports round-trip any text, and that the workflow's quoting, `pipefail`, artifact
layout and per-shard crash steps hold. Its findings, each with its disposition (`aa0f555`):

- **M1, each shard resolves the test-only dependencies on its own** (Symbolics, ForwardDiff and
  MPI are `[extras]`, not in the committed manifest), and nothing recorded the versions. Every
  process now records the commit and the SHA-256 of the test environment's manifest; both are
  stable facts the join holds equal across shards, and the join holds each shard's commit to its
  own checkout's.
- **L1, a statement outside every unit escapes the bracket.** `pw_rng_escapes` sweeps for one that
  calls an RNG function without an explicit generator or `set_global_rng!`; the layout testset
  requires none (there is none).
- **L2, the bracket's self-test could not see a missing restore of the default RNG** (every draw
  sat inside a `@testset`, which reseeds). The probe now draws outside a testset and runs a
  lane-gated unit through the bracket; the join's self-test adds the device column's split,
  another shard count, the commit check, a differing manifest, the sweep and the command line's
  `auto` with reports naming different counts. The live pair's first unit is a block that moves
  the global seed and the task's seed outside its testset.
- **L3, the extracted runner had no bracket**; it has.
- **L4, the suite digest leaves out the package's code**: the commit fact covers it.
- **L5, the join alone is not the gate**: stated in the join's header and section 6.1 (CI is
  green only when every shard job and the join are).
- **L6, neighbours**: the nightly script's header (the parallel form; its testset count rose by
  about thirty, a rise its coverage tripwire accepts), and `.github/ci_core_report.sh`, which now
  names a dead worker from its parent's log.
- **L7, the minutes pipeline** could not read the join's annotation or a timestamped log, and took
  failed workers' walls; it reads both and takes `ok` workers only (and a keep-going run's
  `failed` workers, which ran their whole files).
- **L8, CI**: one cache for every shard (`include-matrix: false`); the join runs whatever the
  shards' verdicts, not after a cancel.
- **L9, the bracket repairs silently**: the design (a unit that sets a seed sets it for itself),
  recorded here.

## 3. Red first

- The bracket: the stage 2 self-test includes its probe file through the sequential include
  without the bracket and shows every leak the bracket closes (Octopus's seed and method left by
  a testset and by a lane-gated unit, the task's seed left by a block's `Random.seed!`, the
  default RNG advanced by a block's draws); the same file through both bracketed includes leaks
  none.
- The join: a clean pair of reports joins green after a round trip through the report file,
  and each of a missing shard, a repeated shard, another suite, the fast lane, other settings,
  another manifest, another commit, another shard count, a shard that ran another share (on
  either device's split), a worker not `ok`, a unit reported by two shards and a unit run by
  none is named; the command line is red with no report and with reports naming different
  counts.
- The strong-strong twins: red (3 failed) and then green (93 of 93) on the same truncated file in
  a worker, CUDA active (section 2).

## 4. Equivalence, repeats and time

*(Filled by the gate-record commit from the logs.)*

## 5. CI

*(Filled by the gate-record commit: the temporary branch's run of the split workflow, then
`main`'s.)*

## 6. Not verified, and what remains

*(Filled by the gate-record commit.)*

## 7. The owner's decisions at the interview

Recorded in `../HANDOFF.md` section 8 and the four `todo.md` rows they decide (the work is a later
batch's): a stored key of a removed spelling is refused everywhere, old machine files included;
`Beam`'s explicit `rng` is a supported convenience; the PTC finite-length cavities take decision
4's rule; the thin cavities' refusal of `gamma0 = 1` and of a non-finite reference stands.
