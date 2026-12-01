# API migration stage 0 independent neighbour review

## Review status and provenance

Review of stage 0 of the API migration (design
[`api_reference_and_task_interfaces.md`](../design/api_reference_and_task_interfaces.md),
stage-0 report [`audit_api_migration_stage0_2026_12_01.md`](audit_api_migration_stage0_2026_12_01.md),
handoff [`api_migration_handoff_2026_12_01.md`](api_migration_handoff_2026_12_01.md)),
under `docs/comprehensive_audit.md` as the "targeted neighbour audit" the
design's stage-0 acceptance requires: the audit that checks the fixtures reach
the real task consumers, cache paths and recorded configurations.

Reviewer provenance, as stated by the coordinator that launched this agent: a
separate Claude Fable 5.1 reviewer, launched through the general-purpose agent
type with the `fable` model alias at effort `max`, reading the role definition
`.claude/agents/octopus-api-review.md`. This agent is distinct from the Opus
stage-0 implementation worker and from the Fable coordinator. The identity is
the coordinator's statement, not this agent's self-description; the agent did
not and cannot verify its own model from inside the session.

Tree reviewed: branch `main`, HEAD `7e0b74a7ae34df7b37de01f72410b231a8fd0009`,
with the uncommitted stage-0 campaign files in the working tree (the four
modified ledger/index files and the untracked instruments, reports and evidence
directory listed by `git status --short` at the start of the review). The
previous scaffold at this path was untracked (`git ls-files` returned nothing
for it) and is replaced by this report.

Review discipline: this review modified no file under `src/`, `ext/`, `test/`,
`validation/`, `profiling/`, `examples/`, nor `docs/todo.md`,
`docs/experiences.md`, `docs/README.md`; it ran no `git` state-changing command;
scratch lives under `/tmp/claude-320114/api_migration/review/`. Julia status
during phase 1: the coordinator declared a suite active; the reviewer ran only
`python3`, shell inspection and bare `julia --startup-file=no -e` without
`--project` and without `using Octopus`. The host process check at the start
(`ps -eo pid,stat,etime,cmd | grep -E "[j]ulia|[m]piexec"`) listed 14 `julia`
processes, all in state `Zs` (`<defunct>` zombies, ages 11 to 136 days), and no
live `mpiexec`; no live Julia was found, but the coordinator's declaration
governs and no Octopus-loading process was launched in phase 1.

## Executive summary

Phase 1 (source inspection, evidence verification, Python-only executions) is
complete; phase 2 (the Julia reproductions queued at the end) waits for the
coordinator's "Julia is free". Verdict so far: the stage-0 claims that have a
file behind them hold, and the instruments reach the real consumers. The
fixtures execute through `TrackingTask`/`StrongStrongTask` `execute!` with the
same scoped factors and the same compile calls the run uses; the solver roster
is derived from the reflection registry with a negative control; the
configuration recorded is the configuration read (CUDA launches at the
non-default 128 threads, MPI `chunk_aligned` true then false from the run's
receipts, the process thread count and measured pins beside the request); the
four known open items are confirmed against code and evidence with current
anchors. Evidence integrity is clean: 31/31 archives and 2310/2310 members
match the manifest, 30/30 driver copies hash to their names, no credential or
environment-dump string and no line of the raw MPI log appears in the
evidence, and every quoted number except two smoke numbers traced to a file;
the five timing calibrations and the comparator's three defect controls
reproduce exactly with the committed tools.

Thirteen leads, none Critical or Major. Five Moderate: the instrument's CPU
policy assertion is satisfiable without the policy being read (R1-1); the
comparator never compares the compiled-operation projections the design
requires compared (R3-1); the comparator's receipts carry no provenance, so
four evidence files are byte-identical (R4-1); eight runs, the MPI arms among
them, have no recorded command or launcher (R4-3); and 48 evidence files are
git-ignored, so the closing commit must `git add -f` them and verify the
tracked count (R4-5). Eight Minor: the archived timing arms cannot be compared
by the committed tool against new-instrument arms (R3-4); non-scale receipts
are not compared (R3-2); the controls' initial state is not asserted (R1-2);
the existing-driver wrapper's hand-copied symbol list drops solver switches
(R2-1); two smoke numbers have no evidence file (R4-2); the summaries have no
committed generator (R4-4); `append=true` makes a rerun into a used directory
non-reproducible (R1-3, medium confidence, phase 2); and three statements go
stale at the closing commit (R6-1). The new `docs/experiences.md` lesson is
true and non-duplicative; the `docs/README.md` batch uses the narrow wholesale
marker correctly.

## Declared scope and depth (Phase 0)

Declared before the in-depth reading, on the brief's six units:

| Unit | Region | Depth | Phase |
|---|---|---|---|
| R1 | `validation/api_migration_preservation.jl` (483 lines) | full line by line | 1 inspect; 2 reproduce |
| R2 | `validation/api_migration_ramp_preservation.jl` (125), `api_migration_acceleration_baseline.jl` (78), `api_migration_existing_driver.jl` (53) | full line by line | 1 inspect; 2 reproduce |
| R3 | `validation/api_migration_compare.py` (142), `api_migration_timing.py` (174) | full line by line, self-tests and recorded failing controls EXECUTED from scratch copies | 1 |
| R4 | evidence directory `docs/history/audit_api_migration_stage0_2026_12_01_evidence/` (138 files): manifest recomputation, tarball member lists, every quoted number traced to a file, secret/raw-log scan | full for the manifest and the quoted numbers; inventory for the archive contents | 1 |
| R5 | consumer seams on the current tree: `_strong_beam_factors`, `_strong_beam_kick_scale`, `_validate_reference_chain` (`src/tasks/Tasks.jl`), the ramp action (`src/tasks/ReferenceRamp.jl`), `_runtime_entries`, the strong-strong execute path (`src/tasks/strongstrong/interface.jl`), the `TrackingTask` single-pass guard; the three `docs/todo.md` rows' mechanisms | targeted (the named functions and their callers, not the files whole) | 1 inspect; 2 reproduce where a number is owed |
| R6 | the documentation batch: stage-0 report, `docs/README.md` entries, `validation/README.md` paragraphs, the `docs/experiences.md` lesson, the handoff's internal consistency | full for the diff hunks and the two new reports | 1, late (the worker is editing `docs/README.md` and the evidence `README.md`) |

Hypotheses per unit are the brief's, drawn from this repository's recorded
defect classes (Measured Lessons 1, 4, 5, 11 and 12 of the protocol): a fixture
that does not reach the real consumer; a coverage check that cannot fail; a
record of the configuration passed rather than the configuration read;
controls that do not start from identical state; precision labelling; timing
mode and placement recorded from the process; receipts read from the run.

Not covered, and why: the solver kernels and their physics (the stage-0 report
excludes them too, and stage 0 changed no runtime); the full `src/` files the
seams sit in (targeted read only); the `result/` scratch directory except
where the evidence directory points into it; re-execution of the baseline
matrix (the handoff forbids repeating valid baselines without a concrete
reason; phase 2 reproduces controls and numbers, not the matrix); the fast
lane (owned by the coordinator); the archive members' numerical content
beyond the hashes and the quoted numbers.

## Coverage ledger

Provenance column: "reviewer, inspected" means this agent read the lines;
"reviewer, executed" means this agent ran the command and quotes its output;
no sub-agent was used for any row.

| File or region | Depth | Provenance |
|---|---|---|
| `.claude/agents/octopus-api-review.md` (73 lines) | full | reviewer, inspected |
| `docs/comprehensive_audit.md` (891 lines) | full | reviewer, inspected |
| `AGENTS.md` (197 lines) | full | reviewer, inspected |
| `docs/history/api_migration_handoff_2026_12_01.md` (401 lines) | full | reviewer, inspected |
| `docs/design/api_reference_and_task_interfaces.md` lines 1-99, 559-607 | full for those ranges | reviewer, inspected |
| `docs/history/audit_api_migration_stage0_2026_12_01.md` (227 lines) | full | reviewer, inspected |
| `validation/api_migration_preservation.jl` (483 lines) | full, line by line | reviewer, inspected |
| `validation/api_migration_ramp_preservation.jl` (125) | full, line by line | reviewer, inspected |
| `validation/api_migration_acceleration_baseline.jl` (78) | full, line by line | reviewer, inspected |
| `validation/api_migration_existing_driver.jl` (53) | full, line by line | reviewer, inspected |
| `validation/api_migration_compare.py` (142) | full, line by line; self-controls and defect controls executed (R3) | reviewer, inspected and executed |
| `validation/api_migration_timing.py` (174) | full, line by line; `self-test` executed (R3) | reviewer, inspected and executed |
| `src/tasks/Tasks.jl` 1125-1225, 1640-1662, 1880-1904, 2126 (signature), 2195-2257, 2670-2740 | targeted | reviewer, inspected |
| `src/elements/strong_beam.jl` 340-430 | targeted | reviewer, inspected |
| `src/tasks/strongstrong/slicing.jl` 118-152 | targeted | reviewer, inspected |
| `src/tasks/strongstrong/interface.jl` 2660-2676, 2878-2928, 3755-3779, 4038-4064; grep of the file for an accelerating guard | targeted | reviewer, inspected |
| `src/tasks/ReferenceRamp.jl` 236-305; grep of the file | targeted | reviewer, inspected |
| `src/registry/Registry.jl` 1-160 | targeted (`build_registry`, `summarize_registry`) | reviewer, inspected |
| `src/policies/Policies.jl` 1410-1424, 1504-1530 (grep); `src/beam/Beam.jl` 520-536; `src/track/phase6d_track.jl` 576-590 | targeted (receipt tuples) | reviewer, inspected |
| `src/tasks/strongstrong/*.jl` struct declarations (grep) | inventory | reviewer, inspected |
| evidence `archive_manifest.json`: 31 tarballs, 2310 members, SHA-256 recomputed; `drivers/` 30 files hash-named | full, executed (`verify_manifest.py`) | reviewer, executed |
| evidence baseline/ramp/perf/compiled/acceleration/existing archives, extracted to scratch and parsed | targeted (counts, receipts, scales, hashes, precision fields, ramp rows, sample counts) | reviewer, executed (`analyze_evidence.py`, `analyze2.py`) |
| evidence loose files: summaries, calibrations, comparator controls, logs, `execution_commands.json`, `live_state.json`, `starting_manifest.json`, `approval_checkpoint_recovery.txt`, affinity logs, redacted MPI log | full for the small files; grep for the quoted numbers and for credential-like strings | reviewer, inspected and executed |
| `result/api_migration_2026_12_01/baseline_mpi2.log` (git-ignored raw log) | token/line-shape scan only, values never printed | reviewer, executed |
| `docs/experiences.md` "Benchmark the entry the RUN uses" (974-) and the new lesson (3077-3089); `docs/todo.md` diff; `validation/README.md` diff | full for the hunks | reviewer, inspected |
| `docs/README.md` diff and the evidence `README.md` | read late in phase 1 (worker editing) | see R6 |
| bare `julia --startup-file=no --threads={1,4}` thread-pool probe (no project, no Octopus) | executed | reviewer, executed |

## Unit R5: the consumer seams on the current tree (inspected; clean, with corrected anchors)

Every anchor below is the current tree (`7e0b74a` plus the uncommitted
campaign files, none of which touch `src/`). What was compared: each
instrument call against the function the real `execute!` path calls, with the
same scoped value and the same arguments.

- `execute!(task::TrackingTask, beam::Beam)` is `src/tasks/Tasks.jl:1134-1137`:
  it wraps `execute!(task, beam.rep)` in
  `Base.ScopedValues.with(_STRONG_BEAM_FACTORS => _strong_beam_factors(beam))`;
  the window function then calls `_runtime_entries(task, rep)` at
  `Tasks.jl:1220`. The instrument's `compile_bind!`
  (`validation/api_migration_preservation.jl:289-293`) reproduces exactly that
  pair (same scoped value, same `rep` argument). The compile cache tuple is
  written at `Tasks.jl:2248-2249` as
  `(entries, knob_dependent, kepoch, sepoch, record, binding, factors, scales)`;
  the instrument's `compiled()` reads element `[1]` = the entries, which is the
  physics line the run executes. Confirmed.
- `_strong_beam_factors` is `Tasks.jl:1151-1154`: `E0 = Float64(beam.params.E0)`
  (the typed construction energy). `_strong_beam_kick_scale` is NOT in
  `Tasks.jl`: it is `src/elements/strong_beam.jl:344-345`,
  `charge_w * charge_s * npart_s * r0_w * mc2_w / E0_w`, consumed at
  `strong_beam.jl:399` as `T(factors.E0)`. `E0` is the only energy field the
  consumer reads, so the instruments' counterfactual
  (`merge(factors, (; E0 = Float64(T(entrance))))`, ramp instrument line 71;
  acceleration witness line 41) exercises the real consumer with the real
  per-consumer rounding, as the stage-0 report claims. Confirmed.
- `_strong_strong_kbb1` is `src/tasks/strongstrong/slicing.jl:125-131`: it
  reads `solver.kbb1`, then `beam1.params.{charge, r0, mc2, E0}` and
  `beam2.params.{charge, npart}` only; the Gaussian collide calls it at
  `gaussian.jl:20` and the receipt at `interface.jl:3765-3767` records
  `(solver, turn, kbb1, kbb2)`. The witness's scalar surrogate
  `(; params = (; charge, mc2, E0 = T(exit_energy), r0, npart))` supplies every
  field read. Confirmed.
- `_validate_reference_chain` begins at `Tasks.jl:2686`; the eager read
  `g0 = Float64(getparam(ent, :gamma0))` is `Tasks.jl:2703` (the report's
  anchor is the read line, and it is current); `length(events) < 2 && return
  nothing` at `Tasks.jl:2690` is why one cavity passes and two throw. The
  recorded refusal message, "a knob expression cannot be converted to a number
  eagerly", is what the ramp instrument asserts (line 100). Confirmed.
- The ramp action is unchanged: `_ramp_rescale!` at `ReferenceRamp.jl:273`,
  `apply_action!` at `ReferenceRamp.jl:283-299` (knob set to the NEXT turn's
  program entry after the boundary map), so the ramp instrument's
  `entrance_E0` (knob before the window) and `exit_E0` (knob after) are the
  turn-entrance and turn-exit energies. Confirmed; the per-turn recompile sits
  at `Tasks.jl:1888-1897` (`_runtime_entries_stale`).
- The compile cache `_runtime_entries` (`Tasks.jl:2199-2257`) keys on the knob
  epoch, the spec epoch, the loss record and, for scale-dependent lines, the
  factors from `beam.params` (line 2221). The factors do not follow the knob,
  which is the mechanism of the "collision factors frozen at construction
  energy" item: the ramp moves the knob, `beam.params.E0` does not move.
- The strong-strong execute path: `execute!(task::StrongStrongTask, ...)` is
  `interface.jl:2878-2928`; its window is computed at 2880-2881 and no branch
  consults an accelerating-cavity flag. `grep -n accelerat
  src/tasks/strongstrong/*.jl` finds only the binding report field at
  `interface.jl:2672`. The `TrackingTask` twin refuses at `Tasks.jl:1210-1219`
  (`(nturns > 1 || first_turn != 0) && task.has_accelerating_cavity`). The
  missing guard is confirmed. The report's other anchors are current: 2684 is
  the tuple-form `StrongStrongTask` constructor, 2838/2843 the `Machine`-form
  constructors. `_strong_strong_runtime_blocks(task, which, rep)` at
  `interface.jl:4038-4064` is what the run calls at 3211-3212 and what the
  instrument's `compile_bind!` calls; its cache tuple's element `[1]` is the
  blocks the instrument projects.
- The registry roster: `build_registry().solvers` is
  `_subtypes_recursive(AbstractPoissonSolver)` (`src/registry/Registry.jl:55`),
  reflection over the type tree; the four concrete structs are
  `GaussianPoissonSolver` (`interface.jl:1039`), `PICPoissonSolver`
  (`interface.jl:1463`), `SpectralPoissonSolver` (`spectral.jl:66`) and
  `GaussianPICPoissonSolver` (`gaussian_pic.jl:87`), exactly the keys of
  `SOLVER_BUILDERS` (instrument lines 153-157). The instrument's set-equality
  check (lines 158-163) is derived from the registry and its negative control
  removes a member; it can fail. Confirmed (the Julia execution of
  `summarize_registry().solvers` is queued for phase 2).
- Receipt field names the instruments assert exist: `:cpu_logical_workers`
  `(workers, pool_threads)` at `src/policies/Policies.jl:1418-1419`;
  `:multi_process_communicator` `(nranks, rank, requested_ranks, resolved_by,
  threads, shard, chunk_aligned)` at `src/beam/Beam.jl:529-532`, with
  `chunk_aligned = _mp_chunk_aligned(nranks, request.shard)` the rule IN FORCE;
  `:cuda_fused_launch` `(threads, blocks, requested_blocks, particles, stream)`
  at `src/track/phase6d_track.jl:580-582` (no `resolved_by`, which the
  instrument's `get(..., :active_policy)` default tolerates).

Known open items, confirmed against code and evidence (not re-reported):
(1) two knob-built RF cavities: `Tasks.jl:2703`, four `*_refusal.toml` per ramp
arm with `next_turn = 0`, knob `2.5e9`, equal initial/final digests;
(2) frozen collision factors: `Tasks.jl:2221` with `Tasks.jl:1153`; evidence
`acceleration_Float{32,64}.toml` ratios `1.0399999618530273` and `1.04` for
weak-strong and strong-strong (`acceleration_summary.json`), ramp rows with
`compiled_kbb = -5.759858187530168e-10` constant while the live counterfactual
falls to `-5.758706446240921e-10` at the sixth turn; (3) strong-strong repeated
pass: no guard in `interface.jl:2878-2928`, evidence `repeated accepted = true`,
`next_turn = 2`, `reference_E0 = 2.5e9`, both precisions; (4) CUDA 1024-operation
line: `unsupported_line_1024_Float{32,64}_rank0.toml` in `perf_cuda_a_complete`
and `perf_cuda_b` with `35.242 KiB`/`66.242 KiB` against `31.996 KiB`,
`next_turn = 0`, initial and final digests equal; `logs/perf_cuda_a.log:11`
carries the first occurrence after nine completed fixtures.

## Leads (most severe first; every lead is a reviewer claim until the coordinator reproduces it)

No Critical or Major lead: stage 0 changed no runtime file, every number the
record quotes that has a file behind it reproduced from that file, and the
baseline arms are internally consistent. The leads below are instrument and
record defects of the kinds the brief hypothesised.

### LEAD R1-1 [Moderate, confidence high] validation/api_migration_preservation.jl:242
Claim: The CPU branch of `assert_consumed_policy` cannot fail when the execution policy's worker count is ignored: it accepts ANY `:cpu_logical_workers` receipt whose `workers` equals the request, and every arm emits such receipts from fixed-count call sites whatever the policy says.
Mechanism: `_run_logical_workers(f, workers)` (`src/policies/Policies.jl:1415-1419`) records `(workers, pool_threads)` on every call, and most call sites pass a fixed count rather than `policy.threads`: `grid.local_chunks` (`src/track/strong_beam_track.jl:107,154`, `src/tasks/Tasks.jl:3138`), `nchunks` (`src/tasks/strongstrong/slicing.jl:461,635,645,977`), single-worker calls; only `src/track/phase6d_track.jl:75,104,211,220` pass `policy.threads`. The archived four-worker arm therefore carries 144 receipts with `workers = 1` and the one-worker arms 48 receipts with `workers = 4`, so `any(r -> ... r.values.workers == parse(Int, CONFIG["threads"]), receipts)` is true on either arm for either request (Measured Lesson 11: a setting asserted by a check that passes without the setting being read). The record itself discriminates (576 `workers = 1` receipts in the one-worker arms against 144; `pool_threads` 4 versus 1 between `baseline_cpu1` and `baseline_cpu1pool1`), the instrument's assertion does not.
Repro: `tar -xzf docs/history/audit_api_migration_stage0_2026_12_01_evidence/baseline_cpu4.tar.gz -C /tmp/claude-320114/api_migration/review/x && python3 -I -c 'import tomllib,glob,collections; h=collections.Counter(); [h.update([(r["values"]["workers"],r["values"]["pool_threads"])]) for p in glob.glob("/tmp/claude-320114/api_migration/review/x/baseline_cpu4/*.toml") for r in tomllib.loads(open(p).read()).get("receipts",[]) if r["consumer"]=="cpu_logical_workers"]; print(dict(sorted(h.items())))'` prints `{(1, 4): 144, (2, 4): 192, (3, 4): 72, (4, 4): 648, (6, 4): 24, (64, 4): 12}`; a `threads=1` request asserted against this four-worker arm passes on its 144 matches. Phase 2 item 7 measures it live.

### LEAD R3-1 [Moderate, confidence high] validation/api_migration_compare.py:34-40
Claim: The comparator never reads the `_compiled.txt` compiled-operation projections, so the design's "Compare compiled operations as well as executed results" (`docs/design/api_reference_and_task_interfaces.md:77-78`) has no instrument: a changed compiled line with unchanged coordinates passes as `exact`.
Mechanism: `records()` collects only TOMLs holding `final_hashes`; `physical()` (lines 57-65) projects case, precision, output, turns, `next_turn`, the two states, losses, outputs and the two scale receipts; no code path opens `<stem>_compiled.txt`, although every numerical record writes one (`preservation.jl:323`) and the dedicated `compiled_{cpu,cuda}` captures are text files with no comparator either.
Repro: executed 2026-12-01 on two copies of the archived `baseline_cpu4`: `S=/tmp/claude-320114/api_migration/review/r3; cp -r $S/old $S/probe; echo TAMPERED >> $S/probe/ws_derived_Float64_bare_rank0_compiled.txt; python3 -I validation/api_migration_compare.py $S/old $S/probe > $S/probe.json; echo exit=$?; grep '"status"' $S/probe.json` gives `exit=0` and `"status": "exact"` (reviewer scratch `r3/compiled_txt_changed.json`).

### LEAD R4-1 [Moderate, confidence high] validation/api_migration_compare.py:103,133-137
Claim: The comparator's report records neither the two directories it compared nor their driver and environment hashes, so the four comparison receipts in the evidence are byte-identical and cannot show that `true_cpu1_vs_cpu4.json` compared the arms its name claims.
Mechanism: `compare()` returns `{status, cases}` and `main()` adds only the timings and `report_only`; identical inputs give identical output whatever the roots. The claim behind the files holds (the reviewer re-measured 40/40 initial and 40/40 final hashes equal for `baseline_cpu4` against `baseline_cpu1` and against `baseline_cpu1pool1`), and the evidence `README.md` discloses the identity; the receipts themselves carry no provenance.
Repro: `sha256sum docs/history/audit_api_migration_stage0_2026_12_01_evidence/{baseline_cpu4_integrity,cpu1_vs_cpu4,true_cpu1_vs_cpu4,final_cpu_thread_comparison}.json` prints `5c44a9c7aa795c62e3991e06b7676a118da71ac9184ddddadb5659d3619d6539` four times.

### LEAD R4-3 [Moderate, confidence high] docs/history/audit_api_migration_stage0_2026_12_01_evidence/execution_commands.json (entries 0-7 of `completed`)
Claim: The six numerical-matrix runs and both ramp runs have no recorded command line, and no evidence file records the MPI launcher invocation (launcher path, rank flag, environment), so the two MPI arms cannot be reproduced from the committed record alone.
Mechanism: entries 0-7 hold only `label`, `exit`, `log`; the instrument arguments are recoverable from each archive's `environment_rank0.toml` `[config]` (`ranks`, `shard`, `threads`, `n`, `turns`, `repeats`), but the instrument reads `MPI.COMM_WORLD` (`preservation.jl:62-68`) and writes nothing about how it was launched; the evidence `README.md` reproduction section discloses the missing commands but cannot supply the launcher.
Repro: `python3 -I -c 'import json; c=json.load(open("docs/history/audit_api_migration_stage0_2026_12_01_evidence/execution_commands.json")); print([e["label"] for e in c["completed"] if "command" not in e])'` prints eight labels (the six matrices, both ramps); `grep -rIl -E "mpiexec|mpirun" docs/history/audit_api_migration_stage0_2026_12_01_evidence/ | wc -l` prints `0`.

### LEAD R4-5 [Moderate, confidence high] docs/history/audit_api_migration_stage0_2026_12_01_evidence/logs/ (47 files) and environments/LocalPreferences.toml
Claim: 48 files the record cites, every per-arm log behind the 40/40/40/40/80/120 counts, `logs/perf_cuda_a.log:11` (the CUDA refusal), the three red timing controls and the ramp validator's numbers among them, are excluded by `.gitignore` (`*.log`, `LocalPreferences.toml`); a plain `git add` of the directory commits the record without them while the local fast lane still passes.
Mechanism: the index rule (`test/suite/core.jl:111-118`) walks the files on DISK, not the index, so the omission is invisible locally and shows only as a committed tree with fewer evidence files, which the wholesale marker still covers. The evidence `README.md` states the `git add -f` requirement; this lead asks that the closing commit's tracked count be part of acceptance.
Repro: `find docs/history/audit_api_migration_stage0_2026_12_01_evidence -type f | git check-ignore --no-index --stdin | wc -l` prints `48`; after the closing commit `git ls-files docs/history/audit_api_migration_stage0_2026_12_01_evidence | wc -l` must print `139` (138 files plus `README.md`).

### LEAD R3-4 [Minor, confidence high] validation/api_migration_timing.py:72-76
Claim: The committed timing tool refuses to compare the archived CPU and CUDA timing arms, and the three calibrations built from them, with any arm the committed instrument produces, because the archived records predate the `placement`, `warmup_seconds` and `sample_windows` keys the settings signature now includes.
Mechanism: `signature()` reads `environment["placement"]` and `config["placement"|"warmup_seconds"|"sample_windows"]`; the archived `perf_cpu{1,4}_{a,b}`, `perf_cuda_a_complete` and `perf_cuda_b` environments (instrument versions `066cdfd5`, `f71f40a0`) carry none of them (all `None`), while the committed instrument writes all of them (`preservation.jl:33,449`), so `matching()` and the `compare()` calibration check assert "consumed settings differ"/"calibration settings differ". The archived calibrations stay valid as historical resolution numbers (the reviewer reproduced all five bit-identically); the stage-7 comparison needs fresh calibrations from arms of one instrument version, which the report's procedure (fresh interleaved arms) already implies but does not state.
Repro: `python3 -I -c 'import importlib.util; s=importlib.util.spec_from_file_location("t","validation/api_migration_timing.py"); t=importlib.util.module_from_spec(s); s.loader.exec_module(t); X="/tmp/claude-320114/api_migration/review/extract"; print(t.signature(t.load(X+"/perf_cpu4_a/perf_cpu4_a")["performance_line_8_Float64_rank0.toml"][0])["requested"]); print(t.signature(t.load(X+"/batched_cpu4_line8_a/batched_cpu4_line8_a")["performance_line_8_Float64_rank0.toml"][0])["requested"])'` prints `placement: None, warmup_seconds: None, sample_windows: None` for the archived arm and `'pinned', '1', '32'` for the committed-instrument arm; phase 2 item 8 runs the refusal end to end.

### LEAD R3-2 [Minor, confidence high] validation/api_migration_compare.py:64
Claim: Only the two scale receipts are compared; every other recorded receipt (`cpu_logical_workers`, the `cuda_*_launch` threads and blocks, `multi_process_communicator`, `tracking_line_binding`, `turn_modulation`, `solver_runtime`) is ignored, so a new tree that consumes a different worker count, launch configuration or line binding with unchanged coordinates passes as `exact`.
Mechanism: `physical()` keeps `[r["values"] for r in value["receipts"] if r["consumer"] in ("strong_beam_scale", "strong_strong_collision")]` and nothing else of the receipts the records carry.
Repro: executed 2026-12-01: one `workers = 4` changed to `workers = 2` in the NEW copy of `ws_derived_Float64_bare_rank0.toml`, `python3 -I validation/api_migration_compare.py old new` exits 0 with `"status": "exact"` (reviewer scratch `r3/worker_receipt_changed.json`); the same edit on `dead = 75` or on the `kbb` of the scale receipt exits 1 (`r3/loss_changed.json`, `r3/scale_receipt_changed.json`).

### LEAD R1-2 [Minor, confidence high] validation/api_migration_preservation.jl:327-341
Claim: The repeated and split-window controls' initial particle state is neither asserted nor recorded, so "Repeated and split-window controls begin from identical particle states" (stage-0 report lines 23-24) rests on the construction path alone; for the CUDA PIC, Spectral and Gaussian-PIC cases, whose finals differ by up to `1.862645149230957e-09`, nothing in the record shows the controls started from the same bytes.
Mechanism: `fixture()` reseeds (line 190) and rebuilds the beams, but the control loop keeps only the FINAL `digests` and the `differences` to the main run; `initial_hashes` exists for the main run only (lines 315-317). On the CPU and MPI arms the exact finals imply identical starts; on CUDA they do not.
Repro: `grep -n "initial" validation/api_migration_preservation.jl` lists lines 315-317 and 343 (main run only); `python3 -I -c 'import tomllib; v=tomllib.loads(open("/tmp/claude-320114/api_migration/review/extract/baseline_cuda/baseline_cuda/PICPoissonSolver_explicit_Float32_bare_rank0.toml").read()); print(sorted(v["controls"][0].keys()))'` prints `['differences', 'digests', 'next_turn', 'repeat', 'split']`, no initial digest.

### LEAD R2-1 [Minor, confidence high] validation/api_migration_existing_driver.jl:35-37
Claim: The wrapper's hand-written symbol list omits consumed switches of the frozen drivers, so `observations.toml` records neither `benchmark_collide_cpu.jl`'s `SOLVER`, `BATCH_MODE` and `PIC_LOOP` (the last two default to `:wavefront` and `:auto` and appear nowhere in the record when their variables are unset) nor `benchmark_track_cpu.jl`'s `BENCH_ARTIFACT` and `TURN_SERIES`, nor the constructed `solver` and `slicing` objects.
Mechanism: the `for symbol in (:times, ...)` list is copied by hand (the AGENTS.md invariant against hand-copied knowledge), and `API_DRIVER_ENV_NAMES` (line 26) records only variables PRESENT in `ENV` (line 31), so a defaulted switch leaves no trace. "Consumed size/policy globals" (stage-0 report lines 190-191) holds for the sizes and the resolved execution policy (`BENCH_RESOLVED`), not for the solver's execution options.
Repro: `grep -c -E "BATCH_MODE|PIC_LOOP|:SOLVER|TURN_SERIES|BENCH_ARTIFACT" validation/api_migration_existing_driver.jl` prints `0`; `grep -n -E "^const (BATCH_MODE|PIC_LOOP|SOLVER) " profiling/benchmark_collide_cpu.jl` prints lines 89, 100, 104; the archived `existing_collide_pic/observations.toml` keys are `BENCH_RANK, BENCH_RANKS, BENCH_RESOLVED, ELE, GRID, NSLICES, N_ELE, N_PRO, PRO, REPEATS, allocs, beam_ele, beam_pro, cpus, digests, gcs, lums, policy, times`.

### LEAD R4-2 [Minor, confidence high] docs/history/audit_api_migration_stage0_2026_12_01.md:66-69 and 143-145
Claim: Two sets of numbers the report quotes have no file in the evidence directory: the smoke digest `65695f290fec2039e3fe79ca9c086a6facd10fa23f76a559043122808199d364` and the CUDA smoke's "six kernel launches and eleven transfers totalling 216 bytes".
Mechanism: both smokes' outputs stayed in the git-ignored `result/api_migration_2026_12_01/` (`instrument_smoke3/ws_derived_Float64_{bare,artifact}_rank0.toml`, `comparator_smoke.json`; `perf_cuda_smoke/performance_ws_derived_Float64_rank0.toml` with `kernel_launches = 6`, `memcpy_events = 11`, `memcpy_bytes = 216`); only the one-line `logs/perf_cuda_smoke.log` was copied.
Repro: `grep -rl 65695f290fec docs/history/audit_api_migration_stage0_2026_12_01_evidence/ | wc -l` prints `0`; `grep -rl 65695f290fec result/api_migration_2026_12_01/ | head -3` names the smoke TOMLs; `grep -E "kernel_launches|memcpy" result/api_migration_2026_12_01/perf_cuda_smoke/performance_ws_derived_Float64_rank0.toml` prints `6`, `216`, `11`.

### LEAD R4-4 [Minor, confidence high] docs/history/audit_api_migration_stage0_2026_12_01_evidence/{numerical_matrix_summary,baseline_cpu4_summary,baseline_cuda_summary,performance_integrity_summary,mpi2_vs_cpu4_progress}.json
Claim: The summary and progress files were produced by scripts that are not in the evidence (`drivers/` holds one comparator and seven timing-tool versions, nothing else), so their numbers rest on a reader's re-derivation rather than a committed generator; `mpi2_vs_cpu4_progress.json` in particular (37 of 40 cases, per-case maxima such as `2.3283064365386963e-10`) needs a shard-concatenating comparison no committed tool performs.
Mechanism: ad-hoc Python in the Codex session; the README discloses that 16 of the 30 driver versions are named by no record. The reviewer re-derived the load-bearing numbers from the archives and they hold: records 40/40/40/40/80/120, controls 120/120/120/280/240/360, floors `0.0` and `1.862645149230957e-09`, per-case digests 40/40 matching in both `*_summary.json`, all five calibrations bit-identical.
Repro: `ls docs/history/audit_api_migration_stage0_2026_12_01_evidence/drivers/*.py | wc -l` prints `8`, each beginning with the timing or comparator docstring (`head -2`); the floor: `python3 -I -c 'import tomllib,glob; print(repr(max(max(c["differences"]) for p in glob.glob("/tmp/claude-320114/api_migration/review/extract/baseline_cuda/baseline_cuda/*.toml") for c in tomllib.loads(open(p).read()).get("controls",[]))))'` prints `1.862645149230957e-09`.

### LEAD R1-3 [Minor, confidence med] validation/api_migration_preservation.jl:194
Claim: Every artifact record is opened with `RunArtifact(...; append=true)`, so a rerun of a committed command into an existing `out=` directory continues the previous `.h5` instead of recreating it, and the record's `outputs` (hence the comparator's verdict) depend on the directory's history; the instrument neither refuses a non-empty `out` (`mkpath(OUT)`, line 73) nor keeps the artifact's `continued` receipt outside the `execution` block the comparator drops (`compare.py:63`).
Mechanism: `src/tasks/RunArtifact.jl:275,370` document `append` as the request and `continued` as what happened; one `execute!` per artifact record makes `append=true` unnecessary for the baseline. Not executed by the reviewer (no Julia in phase 1), hence medium confidence.
Repro: phase 2 item 9: run `julia --project=. --threads=4 validation/api_migration_preservation.jl backend=cpu threads=4 precision=64 case=ws_derived n=257 turns=3 repeats=1 out=/tmp/claude-320114/api_migration/review/p2/append` twice and compare the `outputs` table of `ws_derived_Float64_artifact_rank0.toml` between the runs; expected: the second run's `outputs.execution` reports `continued = true` and its `luminosity`/`moments` rows differ from the first run's.

### LEAD R6-1 [Minor, confidence high] docs/history/audit_api_migration_stage0_2026_12_01.md:12-14,224; docs/README.md (review entry)
Claim: Three statements will be false at the closing commit: "The independent stage reviewer is a separate gpt-6-astra at max reasoning" (lines 12-14), "The separate Astra neighbour audit follows the fast lane; it has not yet run" (line 224), and the docs index's review entry "in progress on 2026-12-01, until its executive summary and the dispositions of its findings are written".
Mechanism: the handoff (lines 16-17, 53) reassigns the review to a separate Fable agent; this review has run; the index entry describes a transient state. The coordinator sentence of line 12 is historical and can stay in the past tense.
Repro: `grep -n -E "gpt-6-astra|has not yet run" docs/history/audit_api_migration_stage0_2026_12_01.md` prints lines 12, 13, 224; `grep -n "in progress on 2026-12-01" docs/README.md` prints the entry.

Lead count by severity guess: Critical 0, Major 0, Moderate 5 (R1-1, R3-1, R4-1, R4-3, R4-5), Minor 8 (R3-4, R3-2, R1-2, R2-1, R4-2, R4-4, R1-3, R6-1), Unconfirmed 0.

## Areas checked and found sound (what was compared)

**R1, `api_migration_preservation.jl`.** Every fixture runs through the real
task entry: `TrackingTask(lattice; ...)` and `StrongStrongTask(lat1, lat2; ...)`
(lines 203, 222) executed by `execute!(task, beams...)` inside
`with_execution_audit` (line 227), not a bare `track!`/`collide!`. The solver
roster is derived from `build_registry().solvers` (reflection,
`Registry.jl:55`) with a removable-member negative control (lines 158-163), and
the executed case list is derived from the same dictionary (lines 455-457).
Explicit scales reach the consumers: the archived `ws_explicit` receipt reads
`form = explicit, kbb = -2.5e-10, klum = 1.25e18`, the derived one
`form = physics, kbb = -9.00789458182559e-10`; the explicit strong-strong
receipt reads `kbb1 = -9.99999993922529e-09, kbb2 = -2.0000000233721948e-07`
(the Float32 roundings of `-1e-8`, `-2e-7`), the derived PIC one
`kbb1 = -9.007894430368424e-10`. The record keeps the request (`config`) beside
what the process had (`threads = Threads.nthreads()`, which on this Julia
1.12.4 is the default pool: bare `julia --threads=1` gives default 1,
interactive 0; `--threads=4` gives 4 and 1) and the measured placement
(`measured_placement`, lines 90-102; the batched and pinned arms record
`main = [0]`, `workers = [[1],[2],[3],[4]]`, as the report states). The CUDA
policy assertion is non-vacuous: `threads = 128` differs from the 256 default
and all three launch consumers recorded 128 in all 40 records. The MPI
assertion reads `chunk_aligned` from the run's receipt (line 246): the archived
two-rank arm records `(nranks 2, shard chunk_aligned, chunk_aligned true,
threads 4)`, the three-rank arm `(3, balanced, false, 4)`, one tuple each.
Precision: `coordinate_type == precision` in all 400 records; the 20 Float32
compiled projections (CPU and CUDA captures) contain no Float64 solver or
element, only `LongitudinalSlicing.positions::Vector{Float64}` (empty) and the
`LossRecord{..., Matrix{Float64}, ...}` type parameter of the aperture. The
fixture-defining region of every instrument version that produced the matrix
(`2593bb2d`, `93a4223d`, `53ed09f3`, `efb59555`, `e6ddbbd7`) differs from the
committed version only by the `quiet` keyword, inert in `numerics` mode, and
the archived initial and final hashes agree 40/40 across the three CPU arms.
Timing: fresh preparation (lines 361-370) and warm windows (405-422) are
separate records; the audited run and the CUPTI profile come after the timed
windows (424-437); all 133 archived `performance_*.toml` hold 21 warm rows and
21 fresh rows, the batched arms 32 windows per sample; warm digests are equal
across repeats in every CPU file and differ only in 15 CUDA PIC-family files,
as the record says of atomic noise. The compiled projection excludes
`last_luminosity` and the observer buffer and its controls can fail (lines
279-287). `next_turn == turns` in all 400 records and in all 1240 controls.
Caveats, not leads: the "construction" interval of `fresh_preparation`
includes the Beam's particle sampling (`perf_task` line 350-355); controls of
an `output=true` record are output-free runs (line 328), which tests observer
inertness rather than artifact-run repeatability; CPU and CUDA fixtures do not
share initial bytes (max |diff| `4.3e-19` Float64, `2.3e-10` Float32 on
`ws_derived`), so the matrices support same-backend comparisons only, which is
all the record claims.

**R2.** The two-cavity refusal asserts the error type, the message, `next_turn
== 0`, the knob at `2.5e9` and unchanged arrays (lines 99-103); both archived
arms hold four such records with equal initial and final digests. The
counterfactual compiles the real consumer (lines 66-73 reach
`strong_beam.jl:399`) with `Float64(T(entrance))`, and the record's
`compiled_kbb` equals the `:strong_beam_scale` receipt's `kbb`
(`-5.759858187530168e-10`) in every weak-derived row, while the live value
falls turn by turn. The acceleration witness executes `turns = 2` through the
accelerating map (line 69) and records `next_turn` and the beam's reference
(lines 70-71): archived `2` and `2.5e9`, both precisions; `map_exit_E0 = 2.6e9`
exactly in Float64, ratios `1.04`. The existing-driver wrapper hashes the text
it then includes (lines 25-33) and records the environment variables it read
(lines 26, 31); the four frozen drivers' recorded hashes equal the current
tree's files, which `git status` shows unmodified.

**R3.** Comparator, executed from scratch copies: identity exit 0 `exact`;
coordinate defect with recomputed hash exit 1, `max_abs_difference 0.001`
(equal to `comparator_coordinate_defect.json`); `next_turn` defect exit 1;
missing case exit 1 with the missing name; `--report-only` on the coordinate
defect exit 0 with `"status": "different"` and `"report_only": true` (the
printed status is the verdict in that mode, the exit code is not; no banner can
be mistaken for a pass); a changed loss count and a changed scale receipt both
exit 1. Timing tool: `self-test` exit 0 printing `TIMING-CONTROLS CLI identity
exits 0; injected 20 percent slowdown exits 1`; the verdict rule
(`high <= resolution and low <= 0.0`, line 108) makes a wholly positive
interval unresolved whatever the band (synthetic 2% shift against a 5% band:
unresolved) and accepts any speedup (synthetic 2x: within), the latter by
design; the five archived calibrations reproduce bit-identically from the
archived arms with the committed tool (`metrics` equal; the pinned one's
`settings` block differs in format, an older tool version wrote it); the
identity comparison of the real cpu4 arms exits 0; the cpu4 calibration
against the cpu1 arms exits 1 (`calibration settings differ`); a pinned arm
against a batched arm exits 1 (`consumed settings differ`).

**R4.** 31/31 archives and 2310/2310 members match `archive_manifest.json`;
30/30 drivers hash to their names; every number the brief listed traced to a
file (table in the R4 integrity note above and in the leads); no
credential-like string, no environment-dump variable name and no line of the
raw `baseline_mpi2.log` occurs in any evidence file; the redacted excerpt
carries its redaction marker at line 201; the evidence `README.md` counts
(138, 31, 23, 47, 30, 5, 46) verified. Disclosed by the README and confirmed:
`starting_manifest.json` names a ramp-instrument version `4aa25fd1` no run
used (both ramp arms ran the committed `31529ea8`).

**R6.** The `docs/experiences.md` lesson is true (`GaussianPoissonSolver(;
kwargs...) = GaussianPoissonSolver{Float64}(; kwargs...)`,
`src/tasks/strongstrong/interface.jl:1111`; `logs/instrument_ss2.log` shows
the Float32 case running with the artifact's "could not be snapshotted"
warning) and non-duplicative (the nearest headings, lines 2729 and 3057, are
different lessons). The `docs/README.md` batch uses the narrow wholesale
marker inside the markers block, three well-formed entries at the head of the
dated list, `history` itself not wholesale; the evidence `README.md` is linked
from the stage-0 entry. The three `docs/todo.md` rows state the mechanisms the
code shows (R5). `validation/README.md` is accurate, except that "CPU, CUDA or
balanced MPI" understates the instrument (both `chunk_aligned` and `balanced`
ran). The handoff's numbers all traced; its line 252 anchor `Tasks.jl:2703` is
current.

## Unverified routes, with reasons

- Every Julia execution: the coordinator declared a suite active for the whole
  of phase 1, so no instrument, no `summarize_registry()` and no Octopus-loading
  probe ran under this reviewer; the queue below is what phase 2 owes.
- The two MPI arms' launcher and environment (lead R4-3): not reproducible from
  the committed record; the archived `environments/mpi_resolved` manifest was
  not exercised.
- Anything on the GPU beyond the archived records: the CUDA refusal, the 128-
  thread launches and the atomic-noise floor were read from the records, not
  re-executed.
- The `:solver_runtime` receipt's full content (`interface.jl:3741`): the
  reviewer confirmed only that it exists and is recorded; whether it names the
  solver's numeric type was not checked (the compiled projection does).
- The `.h5` artifacts inside the archives: hashed, never opened.
- `mpi2_vs_cpu4_progress.json`: no generator and no shard concatenation
  performed; its values were not re-derived (lead R4-4).
- The pinned placement of the default workers through `Threads.@threads :static`
  (`preservation.jl:97-99`): argued from `Base.Threads.threading_run` using
  `threadpoolsize(:default)` with the interactive offset, and consistent with
  `logs/affinity_probe4.log` (five distinct OS threads, CPUs 0-4); not executed
  by the reviewer.
- The fast lane and the coordinator's gate: outside this review.

## Phase 2 reproductions queued (run only after the coordinator says Julia is free)

Before each: `ps -eo pid,stat,etime,cmd | grep -E "[j]ulia|[m]piexec"` (state
`Z` is a zombie). Output root `P=/tmp/claude-320114/api_migration/review/p2`.

1. `julia --project=. -e 'using Octopus; println(sort(summarize_registry().solvers))'` prints the four names `GaussianPICPoissonSolver, GaussianPoissonSolver, PICPoissonSolver, SpectralPoissonSolver`, the keys of `SOLVER_BUILDERS`.
2. `julia --project=. --threads=4 validation/api_migration_acceleration_baseline.jl $P/accel` prints `ws_ratio=1.04 ss_ratio=1.04 repeated_ss_accepted=true` for both precisions; `acceleration_Float64.toml`: `used_kbb = -5.759858187530168e-10`, `counterfactual_live_kbb = -5.53832518031747e-10`, `used_kbb1 = -1.1519716375060338e-08`, `counterfactual_live_kbb1 = -1.1076650360634941e-08`, repeated `next_turn = 2`, `reference_E0 = 2.5e9`.
3. `julia --project=. --threads=4 validation/api_migration_ramp_preservation.jl backend=cpu precision=64 turns=3 n=17 out=$P/ramp` prints 8 `split_exact=true` lines, 2 `starting_tree_refusal=true` lines and `API-RAMP-PRESERVATION COMPLETE`; `weak_derived_Float64_flatfalse_splittrue.toml` rows carry `compiled_kbb = -5.759858187530168e-10` three times and `counterfactual_live_kbb` `-5.759858187530168e-10, -5.759627802418071e-10, -5.759397435735309e-10`.
4. Committed instrument against the archived cpu4 record: `julia --project=. --threads=4 validation/api_migration_preservation.jl backend=cpu threads=4 mode=numerics precision=64 case=ws_derived n=1025 turns=3 repeats=3 out=$P/ws` prints digest `441e495cad7b3018fc27ca177f82582c4fb3132183e0f3a4fc70416bd54bd90f` for both the bare and the artifact record (initial `fd508b754854...`); then `python3 -I validation/api_migration_compare.py $P/old_ws $P/ws` with `$P/old_ws` holding only the archived `ws_derived_Float64_{bare,artifact}_rank0.toml` and their `.bin` files exits 0 `exact`.
5. Same for a strong-strong Float32 case: `... precision=32 case=GaussianPoissonSolver repeats=1 out=$P/gs` prints digests `08ff8b0eca7f60de27a6944254b47bc28511d083c60b4d1ecc2e14a0b641c826,e4db178f8e1f518299bf816ee24a4f957d8a4b86e571cc48ca63862d712280be` for both records.
6. True one-thread process: `julia --project=. --threads=1 validation/api_migration_preservation.jl backend=cpu threads=1 mode=numerics precision=64 case=ws_explicit repeats=1 out=$P/t1` prints digest `34156ab31aba67cf8bce78d2e8e558e36d0ba259deb250fb6dc55698bc218be5` and writes `threads = 1` in `environment_rank0.toml`.
7. Lead R1-1 live: `julia --project=. --threads=4 validation/api_migration_preservation.jl backend=cpu threads=1 mode=numerics precision=64 case=ws_derived repeats=1 out=$P/w1`, then `python3 -I -c 'import tomllib; v=tomllib.loads(open("'$P'/w1/ws_derived_Float64_bare_rank0.toml").read()); print(sum(1 for r in v["receipts"] if r["consumer"]=="cpu_logical_workers" and r["values"]["workers"]==4))'` prints a count greater than 0 despite the one-worker request (the archived cpu1 arm has 48 such receipts over 40 records).
8. Lead R3-4 end to end: `julia --project=. --threads=4 validation/api_migration_preservation.jl backend=cpu threads=4 mode=performance precision=64 n=4097 turns=7 repeats=21 case=line_8 out=$P/line8` (seconds of work), then `python3 -I validation/api_migration_timing.py calibrate $P/old_line8 $P/line8 $P/cal.json` with `$P/old_line8` holding the archived `perf_cpu4_a` `environment_rank0.toml` and `performance_line_8_Float64_rank0.toml` only: expected exit 1, `AssertionError: ('performance_line_8_Float64_rank0.toml', 'consumed settings differ')`.
9. Lead R1-3: the two-run append probe in the lead's Repro line.
10. Optional, GPU idle and the coordinator willing: the header gate arms, `validation/api_migration_preservation.jl backend=cuda precision=64 n=129 turns=2 repeats=2 case=ws_derived mode=numerics out=$P/gcuda` ending in `API-PRESERVATION COMPLETE backend=cuda rank=0` with every launch receipt at `threads = 128`, and `validation/api_migration_ramp_preservation.jl backend=cuda precision=both turns=3 n=17 out=$P/rcuda` ending in `API-RAMP-PRESERVATION COMPLETE` with 16 `split_exact=true` and 4 refusals.

## Phase 2 results (Julia reproductions, run after the coordinator's "Julia is free")

Context from the coordinator: the fast lane on the corrected tree is green
(exit 0, 584 testset summaries, 161497 passes, 0 failures, 19 lane-skipped
sections; `result/api_migration_2026_12_01/stage0_fast_attempt2.log`), and
the gate's CUDA-arm testset ran extracted with both instruments'
`GATE-CUDA-ARM` lines exiting 0 (`cuda_arm_extracted_1.log`), so queue item
10 was not run by the reviewer. Items 1 to 9 ran one Julia process at a time;
before each launch `ps -eo pid,stat,etime,cmd | grep -E "[j]ulia|[m]piexec"`
showed no live process (zombies excluded). Logs and outputs under
`/tmp/claude-320114/api_migration/review/p2/` (`item<k>.log`). Every command
ran from the repository root with `--startup-file=no
--project=/cfs/ad/dxu/Library/Julia/Octopus`.

| Item | Command (abridged) | Exit | Expected | Produced |
|---|---|---|---|---|
| 1 | `julia -e 'using Octopus; println(sort(summarize_registry().solvers))'` | 0 | the four `SOLVER_BUILDERS` keys | `[:GaussianPICPoissonSolver, :GaussianPoissonSolver, :PICPoissonSolver, :SpectralPoissonSolver]`; reproduced |
| 2 | `julia --threads=4 validation/api_migration_acceleration_baseline.jl $P/accel` | 0 | `ws_ratio=1.04 ss_ratio=1.04 repeated_ss_accepted=true` both precisions; Float64 `used_kbb = -5.759858187530168e-10`, live `-5.53832518031747e-10`, `used_kbb1 = -1.1519716375060338e-08`, live `-1.1076650360634941e-08`, repeated `next_turn = 2`, `reference_E0 = 2.5e9` | stdout `ACCELERATION-BASELINE type=Float32 ws_ratio=1.04 ss_ratio=1.04 repeated_ss_accepted=true`, same for Float64, `COMPLETE`; `acceleration_Float64.toml`: `-5.759858187530168e-10`, `-5.53832518031747e-10`, `-1.1519716375060338e-08`, `-1.1076650360634941e-08`, `next_turn 2`, `2500000000.0`; Float32: `-5.75985814599278e-10`, `-5.538325353882101e-10`, `-1.151971584789635e-08`, `-1.1076649819585782e-08` (equal to the archived `acceleration_summary.json`); driver `1e20d22f`; reproduced |
| 3 | `julia --threads=4 validation/api_migration_ramp_preservation.jl backend=cpu precision=64 turns=3 n=17 out=$P/ramp` | 0 | 8 `split_exact=true`, 2 `starting_tree_refusal=true`, `COMPLETE`; `weak_derived_Float64_flatfalse_splittrue.toml` rows `compiled_kbb = -5.759858187530168e-10` three times, live `-5.759858187530168e-10, -5.759627802418071e-10, -5.759397435735309e-10` | 8, 2, 1 (0 `ERROR` lines); rows 3: `compiled_kbb` `[-5.759858187530168e-10, -5.759858187530168e-10, -5.759858187530168e-10]`, live `[-5.759858187530168e-10, -5.759627802418071e-10, -5.759397435735309e-10]`, entrance `[2.5e9, 2.5001e9, 2.5002e9]`, `next_turn [1, 2, 3]`; refusal record `next_turn 0`, knob `2500000000.0`, initial and final digests equal; reproduced |
| 4 | `julia --threads=4 validation/api_migration_preservation.jl backend=cpu threads=4 mode=numerics precision=64 case=ws_derived n=1025 turns=3 repeats=3 out=$P/ws`, then `python3 -I validation/api_migration_compare.py $P/old_ws $P/ws` (`old_ws` = the archived `baseline_cpu4` `ws_derived_Float64_{bare,artifact}_rank0` records and bins) | 0 and 0 | digest `441e495cad7b3018fc27ca177f82582c4fb3132183e0f3a4fc70416bd54bd90f` for both records; comparator `exact` | both records printed `441e495cad7b3018fc27ca177f82582c4fb3132183e0f3a4fc70416bd54bd90f`; comparator `status exact`, both cases `exact = True`, `physical_and_observable_values_equal = True`; the new run's `driver_sha256 = e08ff2f9...` (the committed instrument) against the archived record's `2593bb2d` version, `threads = 4` recorded; reproduced, which closes the instrument-version question of the clean list by measurement |
| 5 | `julia --threads=4 validation/api_migration_preservation.jl backend=cpu threads=4 mode=numerics precision=32 case=GaussianPoissonSolver n=1025 turns=3 repeats=1 out=$P/gs` | 0 | digests `08ff8b0eca7f60de27a6944254b47bc28511d083c60b4d1ecc2e14a0b641c826, e4db178f8e1f518299bf816ee24a4f957d8a4b86e571cc48ca63862d712280be` for both records | both records printed exactly those two digests; `COMPLETE`; reproduced (the Float32 strong-strong case, the subject of the experiences lesson, with the committed instrument) |
| 6 | `julia --threads=1 validation/api_migration_preservation.jl backend=cpu threads=1 mode=numerics precision=64 case=ws_explicit n=1025 turns=3 repeats=1 out=$P/t1` | 0 | digest `34156ab31aba67cf8bce78d2e8e558e36d0ba259deb250fb6dc55698bc218be5`; `threads = 1` in `environment_rank0.toml` | both records printed `34156ab31aba67cf8bce78d2e8e558e36d0ba259deb250fb6dc55698bc218be5`; environment `threads = 1` (process) beside `config.threads = "1"` (request); the record's `cpu_logical_workers` receipts are all `(workers 1, pool_threads 1)`, three of them; reproduced (the true one-thread process arm, equal to the archived `baseline_cpu1pool1` record) |
| 7 | `julia --threads=4 validation/api_migration_preservation.jl backend=cpu threads=1 mode=numerics precision=64 case=ws_derived n=1025 turns=3 repeats=1 out=$P/w1` | 0 | a count greater than 0 of `cpu_logical_workers` receipts with `workers = 4` in the record despite the one-worker request | **did not reproduce**: the count is 0; the record's receipts are `{(workers 1, pool_threads 4): 3}`, environment `threads = 4` (process) and `config.threads = "1"` (request); digests `441e495c...` as in item 4. See the correction to R1-1 below |
| 8 | `julia --threads=4 validation/api_migration_preservation.jl backend=cpu threads=4 mode=performance precision=64 n=4097 turns=7 repeats=21 case=line_8 out=$P/line8`, then `python3 -I validation/api_migration_timing.py calibrate $P/old_line8 $P/line8 $P/item8_cal.json` (`old_line8` = the archived `perf_cpu4_a` environment and `performance_line_8_Float64_rank0.toml`) | 0, then 1 | calibrate exit 1 with `AssertionError: ('performance_line_8_Float64_rank0.toml', 'consumed settings differ')` | the instrument printed `API-PERFORMANCE line_8 Float64 median_s=0.003306167 median_bytes=51152.0` and `COMPLETE` (21 warm rows, 21 fresh rows; the median is informational, this arm was not placed with `numactl`); calibrate exit 1 with exactly that `AssertionError`; `signature(...)["requested"]` of the archived record ends `placement: None, warmup_seconds: None, sample_windows: None`, of the new record `'inherited', '0', '1'`; reproduced (lead R3-4 end to end) |
| 9 | twice: `julia --threads=4 validation/api_migration_preservation.jl backend=cpu threads=4 mode=numerics precision=64 case=ws_derived n=257 turns=3 repeats=1 out=$P/append` (second run into the directory the first filled), then `python3 -I validation/api_migration_compare.py $P/item9_old $P/append` (`item9_old` = the first run's two records with the identical bins) | 0, 0, then 1 | the second run's `outputs.execution` reports `continued = true`; its `luminosity`/`moments` rows differ from the first run's | **partially reproduced**: the second run did not refuse (exit 0) and both runs printed digest `65695f290fec2039e3fe79ca9c086a6facd10fa23f76a559043122808199d364` for the bare and the artifact record; the bare records are identical; the artifact record's `outputs.execution` grew from one ledger row to two (`current_turn [2]` to `[2, 2]`, `start_turn [0, 0]`, `turns [3, 3]`, two `elapsed`, two equal `machine_sha256`), and `outputs.turn_modulation` from a one-entry list to two (752 to 1504 bytes), so the record depends on the directory's history and the comparator says `different` (artifact case `exact False`, `physical_and_observable_values_equal False`; bare case exact). Two details of the expectation were wrong: `losses`, `luminosity` and `moments` are EQUAL between the runs, and no `continued` key appears at the top level of `execution` (the continuation shows as the second ledger row). The lead's claim (history-dependent record, no refusal of a used `out=`) holds; its stated specifics do not |

Phase-2 side result for lead R4-2: the digest `65695f290fec2039e3fe79ca9c086a6facd10fa23f76a559043122808199d364`
quoted by the stage-0 report (lines 68-69) is exactly what the committed
instrument prints for `backend=cpu threads=4 precision=64 case=ws_derived
n=257 turns=3` (bare and artifact alike, item 9, both runs), so the number is
reproducible by command even though no evidence file carries it.

### Correction to LEAD R1-1, recorded beside the original claim (protocol: overturned analysis stays visible)

Original mechanism, as written in phase 1: "every arm emits such receipts from
fixed-count call sites whatever the policy says", with the Repro "a
`threads=1` request asserted against this four-worker arm passes on its 144
matches" and phase-2 item 7 predicting a weak-strong window would carry
`workers = 4` receipts under a one-worker request. Measurement: item 7's
weak-strong window carried none (0 of 3 receipts), and a per-record breakdown
of the archived arms (`analyze` of the MAIN-window receipts, reviewer scratch)
shows where the foreign counts live: in `baseline_cpu4` (four workers
requested) 24 of 40 records carry a `workers = 1` receipt, exactly the
`PICPoissonSolver`, `GaussianPICPoissonSolver` and `SpectralPoissonSolver`
families (derived and explicit, bare and artifact, both precisions); in
`baseline_cpu1` and `baseline_cpu1pool1` (one worker requested) 8 of 40
records carry a `workers = 4` receipt, the `GaussianPoissonSolver` family; the
weak-strong and Gaussian windows of the four-worker arm and the weak-strong,
PIC, Gaussian-PIC and Spectral windows of the one-worker arms carry none. No
record in any arm lacks a receipt equal to its request. Corrected claim: for
the one-worker policy control, the assertion would pass even if the policy
had been ignored in the 24 cases of the PIC, Gaussian-PIC and Spectral
families (a policy-ignoring run in a four-thread process would still emit the
fixed `workers = 1` receipts those solvers' paths emit), and it discriminates
in the 16 weak-strong and Gaussian cases; for the true one-thread process arm
the question does not arise. The lead stands, narrower than first stated; the
severity guess stays Moderate (24 of 40 cases) and the remedy is unchanged:
assert the policy-carrying receipts (or compare `pool_threads` and the
per-run receipt histogram), not `any` match.

Phase-2 summary: ten Julia processes launched (items 1 to 8 once each, item 9
twice), all exit 0, none concurrent, each preceded by a `ps` check that showed
no live `julia`/`mpiexec`; item 10 skipped as instructed. Reproduced exactly:
items 1, 2, 3, 4, 5, 6, 8. Did not reproduce as predicted: item 7 (0 against
a predicted count above 0; lead narrowed and corrected above). Partially
reproduced: item 9 (claim held, two stated specifics wrong, recorded above).
No expectation was adjusted after the fact; the table keeps both numbers.

## Dispositions (coordinator)

Written 2026-12-01 by the coordinator (Claude Fable 5.1, effort max) after
reproducing the shell-verifiable leads itself (R1-1 receipt counts, R3-1,
R3-2, R4-1, R4-3, R2-1, R4-2; scratch `/tmp/claude-320114/api_migration/coord/`),
reading the corrections batch's diff of the instrument against the archived
version `e08ff2f9` and the comparator's new header, re-running the comparator's
controls on its own scratch copies, and reading the batch's receipts under the
evidence subdirectories `corrections_2026_12_01/` and `comparisons_2026_12_01/`.
The owner ruling of 2026-12-01 (design note, last section) governs the two
deferrals. The corrections batch was executed by the Opus stage-0 worker
(`octopus-api-early`, claude-opus-5-5, effort max); its record is the section
"Corrections of 2026-12-01 (the stage-0 review)" of the stage-0 report.

| Lead | Disposition | Verification the coordinator holds |
|---|---|---|
| R1-1 | FIXED: `consumed_policy_verdict`, a counterfactual run per record at an adjacent worker count; the counts that move must equal the request; inert in a one-thread pool and said so | self-controls refuse 4 of 4 synthetic defects and accept 3 of 3 honest runs; offline judgement of the archived arms 40/40 under each arm's own request and 0/40 under the other (the former rule passed 24/40 and 8/40 wrong requests); live, every case family, 20/20 at `threads=4` and at `threads=1`; the coordinator read the diff |
| R3-1 | FIXED: the compiled projection compared byte for byte, missing on one side a difference, absent on both recorded | coordinator: missing-on-one-side control exits 1 on its own copies; worker: one tampered byte in the two-rank MPI arm exits 1. Finding confirmed by `tar -tzf`: the archived CPU and CUDA numerical arms hold 0 projections (the MPI arm 80, `compiled_cpu` 40). Decision for stage 7 recorded in the stage-0 report: regenerate the old-tree arms with the final instrument from `7e0b74a`; the archived arms stay the frozen physics reference the regenerated arms must match exactly |
| R4-1 | FIXED: roots, environment identities, per-file hashes and the tool's own hash in every output; the four old byte-identical files kept and described | coordinator ran the identity comparison: provenance keys present |
| R4-3 | DOCUMENTED: the evidence README reconstructs the eight commands, the MPI launcher and the `numactl` placements from the archives and the Codex checkpoint, provenance named; `execution_commands.json` untouched | reviewer phase 3 executes the reconstructed two-rank launcher line |
| R4-5 | COMMIT STEP: `git add -f` of the evidence directory; acceptance `git ls-files <dir> \| wc -l` = 181 after the owner's decision of 2026-12-01 to keep the 31 run archives outside git in the evidence store (212 before it: 138 files, the README, 73 added by the batch; the store verifies against the committed manifest, 31 of 31) | at the closing commit, by the coordinator |
| R3-4 | DOCUMENTED in the report's timing section; under the owner ruling stage 7 compares one interleaved production-fixture run | read |
| R3-2 | FIXED with R3-1: every receipt compared as configuration after a declared volatile list; `--allow-configuration-differences` records its relaxation | coordinator: `workers = 4` to `2` exits 1 by default and 0 relaxed, the relaxation recorded |
| R1-2 | FIXED: initial digests recorded and asserted for every control and the policy counterfactual; the archived CUDA controls qualified in the report | negative control refused on every run (quoted in the report) |
| R2-1 | DEFERRED by the owner ruling to the `todo.md` row "API migration stage 0: instrument items deferred by owner ruling 2026-12-01" | row read |
| R4-2 | FIXED: the smoke records copied into `smokes/`, scanned for credential-like strings (none) | listing read |
| R4-4 | DEFERRED by the owner ruling to the same row | row read |
| R1-3 | FIXED: artifacts created fresh, a used `out=` refused by name before anything runs | former behaviour reproduced (ledger rows 1 to 2, `continued = true`), the refusal text quoted in the report |
| R6-1 | FIXED: the report, the index entries and `validation/README.md` state the closing commit's facts; the worker's P1-P13 applied | diffs read |
| R6-2 (phase 3) | FIXED by the coordinator: the two CUDA-arm rows and the arm sentence of `validation/README.md` now cite the committed instrument's extracted run (90.2 s, 202.9 s; 24 scripts in 555.9 s, own times 2008.0 s), the pre-batch walls kept beside them | `cuda_arm_extracted_corrections.txt` read; the pinned heading unchanged |
| R1-4 (phase 3) | DEFERRED under the owner ruling (not verdict-bearing: stage 7's arms go to fresh directories) to the deferred-items `todo.md` row, item (3) | row read |

Not re-run: the baseline matrix. No finding invalidated a measurement; the
committed instrument reproduces the archived `baseline_cpu4` digests exactly
(the review's phase 2, item 4), so the archived arms stand as the frozen
reference. The corrected instrument's MPI branch is the one path no one has
executed; it is the reviewer's phase-3 item, run with the README's
reconstructed launcher line. The fast lane on the final tree and the closing
commit follow phase 3.

## Phase 3 re-check (reviewer)

Re-check of the stage-0 corrections batch (instrument `becbba6c`, comparator
`a69773d2`, timing tool unchanged `e46c4e21`), the coordinator's dispositions
above being the claims under review. Julia was free; every launch followed a
`ps` check showing no live `julia`/`mpiexec`; three Julia jobs ran, one at a
time (the serial warm-up, the two-rank launch, its rerun). Scratch:
`/tmp/claude-320114/api_migration/review/p3/`. No repository file other than
this report was modified.

**1. `consumed_policy_verdict` and `policy_control` (preservation.jl:289-353),
read line by line.** The verdict takes the multiset difference of
`:cpu_logical_workers` counts between the run and a counterfactual at the
adjacent count (`+1` when the pool admits it, else `-1`, lines 96-97), refuses
when nothing moved, and otherwise requires the moved counts to be exactly the
request (the `counterfactual < requested` branch's `(cf, requested]` admits
only the request itself when `cf = requested - 1`). Ways an ignored policy
could pass: an ignored policy leaves both runs identical, so nothing moves and
the run is refused; a fixed-count site that happens to record the request
(the Gaussian family's batch width 4 under a request of 4) recurs under the
counterfactual and cancels, so it cannot supply the moved count; a consumer
reading a count other than the request moves that count and is refused by the
second branch. The one route that passes is inherent to the method: a
consumer that ignores the policy while another reads it cancels and is
invisible, so the verdict proves that at least one policy-reading consumer
received the request in every record, not that every consumer did (the
instrument's comment says exactly this, line 300-301; the re-comparison
`recompare_cpu1_vs_cpu1pool1` adds the evidence that no consumer in these
fixtures sized its work by the pool). Honest runs: an honest run is refused
only if no policy-reading site records the request itself (every one capped
below it) or a fixed-count site is called a request-dependent number of
times; neither exists in these fixtures (20/20 records at `threads=4` and
`threads=1` in the batch's runs, four MPI records below). The MPI seam I
suspected is closed: `src/beam/Beam.jl:430-432` resolves a
`MultiProcessExecutionPolicy` to `ResolvedCPUExecutionPolicy` with the policy's
own thread count (`_composed_cpu_policy`, `Policies.jl:342-343`), so the
`_cpu_worker_count()` consumers read the MPI policy too, and the communicator
receipt is asserted at the counterfactual's count (line 283). The
self-controls cover the two defect classes (ignored, disagreeing) and three
honest shapes drawn from the archived receipts, plus the equal-count misuse and
a foreign pool (lines 593-595); they do not and cannot cover partial
consumption. The record's `policy_control` table holds what the report says:
`status`, `requested`, `counterfactual`, `moved` as `(workers, receipts)`
pairs, the counterfactual's final digests and `next_turn`.

**2. The corrected instrument's MPI branch, executed.** Following the evidence
README's launcher line (its item 4) with the committed instrument and the
coordinator's sizes. Warm-up: `julia --startup-file=no
--project=/tmp/octopus_api_mpi_env --threads=4 -e 'using Octopus, MPI; ...'`:
exit 0, 6.44 s, `pathof(Octopus)` = this checkout, extension loaded, MPICH
5.0.2; the private environment's `Manifest.toml` is byte-identical to the
archived `environments/mpi_resolved/Manifest.toml`. Run 1:
`/cfs/ad/dxu/.julia/packages/MPI/iGOlM/bin/mpiexecjl --project=/tmp/octopus_api_mpi_env -n 2 julia --startup-file=no --project=/tmp/octopus_api_mpi_env --threads=4 validation/api_migration_preservation.jl backend=mpi ranks=2 shard=chunk_aligned threads=4 precision=64 case=ws_derived n=257 turns=3 repeats=1 out=$P3/mpi2`:
exit 0, 82.66 s, both ranks printed the two `API-SELF-CONTROLS` lines,
`API-POLICY-CONTROL requested=4 counterfactual=3 pool=4` and `API-PRESERVATION
COMPLETE backend=mpi rank={0,1}`; 19 files written (two environments, four
records with `.bin`, `_compiled.txt` and the rank-0 `.h5`). All four records:
`policy_control = {status consumed, requested 4, counterfactual 3, moved
[(workers 4, receipts 3)]}`, counterfactual final digests equal to the run's,
communicator receipt `nranks 2, shard chunk_aligned, chunk_aligned true,
threads 4, resolved_by mpi_communicator`, shards 128 and 129 of 257, every
control's `initial_digests` equal to the run's, control differences `[0.0]`,
`next_turn 3`; the artifact records carry three fixed `workers = 32` receipts
(the 64-chunk fold over two ranks) that cancelled; the two ranks' compiled
projections are byte-identical (`4be05f62...`). Environments: `threads = 4`,
`ranks = 2`, driver `becbba6c`, manifest `4d67b2d4`. As expected. Run 2 (same
command, same `out=`): exit 1, 29.34 s, `ERROR: LoadError: out=... already
holds records this run would write: ws_derived_Float64_artifact_rank0.h5,
...`; 19 files before and after with identical SHA-256 (diff empty). Where the
README's line falls short: it does not say that the private environment should
be loaded serially once before a multi-rank launch (the original failure was
two ranks precompiling at once; here the image existed and the warm-up took
6 s), it omits `--startup-file=no`, and mpiexec's merged stdout shows ONE
rank's refusal line (the other rank's output stops after its self-controls,
MPICH ending the job on the first nonzero exit), so "the refusal on every
rank" holds by construction (each rank runs `refuse_existing_records` before
any collective, line 667) but is not demonstrable from the merged log.

**3. Comparator controls re-run from scratch copies.**
`control_workers_4_to_2` exit 1 (physics exact, configuration different),
`control_workers_4_to_2_allowed` exit 0 (relaxation recorded),
`control_compiled_tampered_mpi2` exit 1 (one byte at offset 5005 of
`ws_derived_Float64_bare_rank0_compiled.txt`): the `cases` blocks are identical
to the archived JSONs and the tool hash in every output is `a69773d2`. The
volatile list (six fields) is sound: the three artifact paths differ by `out=`
by construction and keep their file name; the three `pic_slice_exchange`
counters are clocks and progress counts of the dataflow schedule, recorded as
a constant 0 in all 360 archived records (`receipt_key_inventory.txt` lines
110-113), so dropping them hides nothing here; every other key is compared,
and the batch's own `compare_green_t1_vs_t4.json` (two independent processes)
differs in `cpu_logical_workers` and `pic_pair_schedule` only, which is the
measured completeness of the list for these fixtures.

**4. Documentation spot-checks (each against the file it cites).** Report
section "Corrections of 2026-12-01": the moved counts "18 receipts of every
strong-strong record and 3 of every weak-strong one" at `threads=4` and
"15 ... 6 ... 3" at `threads=1` match `green_runs_summary.txt` lines 13-22 and
2-11; the walls 74.58, 25.07, 390.21, 363.11, 129.44, 80.58, 81.00, 43.11 and
49.06 s match `final_summary.txt`; `compare_green_t1_vs_t4.json` holds 72 of
72 coordinate arrays exact, 20 of 20 compiled projections exact, configuration
differing in `cpu_logical_workers` (20) and `pic_pair_schedule` (8), relaxed,
exit 0; the tampered byte at offset 5005 is in
`control_compiled_tampered_mpi2.json`; the CUDA arm's 247 of 247, 90.2 s,
202.9 s, 555.9 s and 21:22:51Z to 21:32:17Z are in
`cuda_arm_extracted_corrections.txt`; `tar -tzf` gives 0, 0, 80 and 40
projections for `baseline_cpu4`, `baseline_cuda`, `baseline_mpi2_resolved` and
`compiled_cpu`; the former instrument's second run carries `append = true,
continued = true, execution = 2` in its `run_artifact_output` receipt
(`former_instrument_append/run2/...artifact_rank0.toml:220-224`), which is the
`continued = true` the dispositions table and the report cite and my phase-2
item 9 looked for in the wrong block. The handoff's correction sentence (14 of
30 driver versions named, 15 with the smokes) matches a grep over the evidence
and the extracted archives (15 named, 15 unnamed). The three index entries
and the two `docs/todo.md` rows state the dispositions' counts (ten fixed or
documented, one commit step, two deferred) and my phase-2 numbers correctly.
The dispositions table: every statement I could test holds (R4-5's 212 files,
the judgement's 40/40 and 0/40 with the former rule's 24/40 and 8/40, the live
20/20 twice, R3-1's projection counts, R3-2's exit codes).

### LEAD R6-2 [Minor, confidence high] validation/README.md (the CUDA-arm table's two API-migration rows)
Claim: The two rows give the walls of the coordinator's pre-batch run (90.0 s and 202.0 s; the paragraph below them 563.9 s and 2025.1 s), measured with the superseded instrument `e08ff2f9`, while the committed instrument's own arm run measured 90.2 s and 202.9 s (arm 555.9 s, scripts' sum 2008.0 s).
Mechanism: the rows were written from `corrections_2026_12_01/coordinator_cuda_arm_extracted_1.txt` (19:47:25Z, `dirty=15`, "before the stage-0 corrections batch", which the row's own parenthesis states) and not updated when `cuda_arm_extracted_corrections.txt` (21:22:51Z, instrument `becbba6c`) superseded it; the numbers are honest but belong to a version of the instrument no longer in the tree.
Repro: `grep -n -E "90\.0 s|202\.0 s|563\.9|2025\.1" validation/README.md` and `grep -E "api_migration|CUDA arm wall" docs/history/audit_api_migration_stage0_2026_12_01_evidence/corrections_2026_12_01/cuda_arm_extracted_corrections.txt` (90.2 s, 202.9 s, 555.9 s, 2008.0 s).

### LEAD R1-4 [Minor, confidence high] validation/api_migration_preservation.jl:667-673
Claim: The used-`out=` refusal covers the record files only; `environment_rank$(RANK).toml` is rewritten unconditionally on every run, so a directory filled by runs of different cases (allowed by the refusal) is described by the last run's environment, and a `threads=1` run after a `threads=4` run of another case into one directory leaves the first run's records beside an environment claiming four threads, which the timing tool's settings signature and the comparator's provenance then attribute to them.
Mechanism: `refuse_existing_records(OUT, record_stems(types, cases))` (line 667) matches only the stems of the cases this run writes; `write_record(joinpath(OUT, "environment_rank$(RANK).toml"), ...)` (line 669) follows with no existence check. The stage-0 report (its last paragraph) records this as an observation left as it was; the cheap tightening is to add `environment_rank$(RANK).toml` to the refused names, which also makes "one record per directory" hold for the provenance file. Not executed by the reviewer (two more Julia runs); the mechanism is the code quoted.
Repro: `grep -n "refuse_existing_records(OUT\|environment_rank" validation/api_migration_preservation.jl` prints lines 667 and 669; running the instrument twice into one `out=` with `case=ws_derived threads=4` then `case=ws_explicit threads=1` (both `--threads=4`) is expected to exit 0 twice and leave one `environment_rank0.toml` with `config.threads = "1"` beside the `ws_derived` records made at four workers.

**Clean list (what was compared).** The verdict logic against the three
defect classes and the archived receipt shapes (read); the records'
`policy_control` tables against the report (MPI run, four records); the MPI
communicator receipt against the request (nranks, shard, chunk_aligned,
threads); the refusal against the file hashes before and after (19 files,
identical); three comparator controls against their archived JSON `cases`
blocks (identical) and the tool hash; the volatile list against the receipt
inventory and the two-process comparison; eleven numbers of the report's new
section, the handoff sentence, the index entries, the todo rows and the
dispositions table against their evidence files. Not run in phase 3: the
three-rank balanced MPI branch, the MPI performance mode, `placement=pinned`,
and the R1-4 two-run probe.
