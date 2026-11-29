# Machine-description composition: implementation and scoped neighbour audit

Date: 2026-11-29. Baseline: `f20331a4509a01cdb7d0bb17d4e72eb254222d10`.
This is a scoped feature-campaign audit under
[`comprehensive_audit.md`](../comprehensive_audit.md), not a new audit of all
physics. The owner authorized implementation, a design note before source
changes, relevant development checks, unchanged tracking/strong-strong results
and performance, a comprehensive example/output, a neighbour audit and a full
gate before GitHub delivery. The design note was created first.

## Executive summary

Implemented optional retained `BeamLine` structure, explicit user-selected
`Machine.data`, typed extensible persistence, relative source includes,
recursive inspection and occurrence editing, split writing, source receipts
and model differences. The weak-strong example retrieves saved IP optics and
beam keywords directly. Its original initial beam arrays are exactly
reproduced. The comprehensive example and both standalone and split TOML are
committed with the implementation.

The neighbour audit used three independent read-only reading units; root
executed the controls, applied fixes and reviewed their seams. Final bounded
source rereads found no further concrete issue in those fixes. The final
machine checkpoint ran 21 feature testsets: 192 assertions passed; its CUDA
consumer case was explicitly skipped. All structural-core checks in that
checkpoint passed. Neither a unit's prediction nor an unavailable GPU test
is counted as executed validation.

The original/final fixed-point runs preserved all five full-coordinate
digests and all recorded strong-strong luminosities exactly. Initial timing
median changes were +0.35% to +6.25% for four cases and +30.36% for PIC.
The PIC result prompted balanced old/new/new/old source controls with
21 repeats per process: pooled old/new medians were 6.855/6.484 ms,
with the new source 5.41% lower in that follow-up. Thus the initial
PIC median difference was not a consistent feature regression. Interleaved
final-tree tracking/strong-strong routes also retained exact coordinates;
actual timing ranges and nonzero route bookkeeping differences are below.

The full-gate command, exact source/document manifest, exit status, executed
test summaries and skipped checks are preserved in the indexed
[`evidence directory`](audit_machine_description_composition_2026_11_29_evidence/README.md).
The narrative, source, tests, examples and unit reports are frozen before
that gate; the gate subsequently creates its execution receipts there.
Consult `full_gate_receipt.json` and `full_gate_skips.md` for the final
outcome, rather than treating a checkpoint as a gate.

The session could not expose a CUDA device despite owner authorization:
`/dev/nvidia*` was empty and `cuInit(0)` returned 100, CUDA_ERROR_NO_DEVICE.
GPU numerical/performance validation is unrun. The original checkout's
`.git` is read-only; a separate writable delivery git directory retains the
commit. SSH remote inspection failed with `No user exists for uid 320114`;
HTTPS failed DNS resolution. The archived `delivery_preflight.json` records
those actual connection
attempts. Final push/bundle receipts are retained beside the bundle under
`result/machine_description_composition_2026_11_29/`; no push is inferred from
a local commit.

## Repository summary and change boundary

`Machine` and `Lattice` remain records over `ElementSpec{:line}`, outside the
Core Object taxonomy. Structural expansion happens at construction or task
admission. User data is consumed by persistence and never enters a particle
kernel. Existing physical assemblies retain composite alignment boundaries.
No tracking formula, solver numerical method, execution-policy default,
coordinate/loss convention or tolerance changed.

New implementation files are `src/lattice/composition.jl`, `saved_data.jl`,
`files.jl` and `tools.jl`, dependency-ordered in `src/Octopus.jl`. Existing
constructor, TOML, override, task-admission and snapshot-cache seams consume
those helpers. Public metadata and the existing effectiveness contract cover
the four new option surfaces. No internal submodule or new source directory
was added. `docs/registry_snapshot.md` remains generated.

## Declared scope and coverage ledger

The pre-review [scope](audit_machine_description_composition_2026_11_29_unit_reports/scope.md)
and the original unit reports preserve reading provenance and the original
line numbers. Their follow-up notes are new records; earlier leads were not
silently rewritten. All Julia execution in this campaign belongs to root.
The units did not execute Julia or change repository source.

| Unit | Actually read | Reference and depth |
|---|---|---|
| U1 | All `src/elements/beam_line.jl`, `src/lattice/composition.jl`, `src/lattice/overrides.jl` and the feature tests at initial review; task constructors/cache boundaries by symbol | Flat versus retained occurrence semantics, live overrides and physical assemblies; line-by-line unit review, then bounded final reread |
| U2 | All `Machine.jl`, `saved_data.jl`; TOML public/element-codec sections and targeted `LinearOptics.jl` constructors; final equality/precision tests; supported Julia 1.12 MPFR scopes | Explicit stored values/types versus reconstruction; line-by-line unit review, then final source and receipt reread |
| U3 | All `files.jl`, `tools.jl`; TOML file/context/bulk/object/line/knob/lattice/emitter/digest seams; feature tests | Standalone round trips, source paths, safe aliases, independent file order and local sidecars; line-by-line unit review, then final reread |
| Root | Authored/reviewed all changed source and feature tests; task-to-artifact ordering and caches; metadata/effectiveness integration; examples, catalogue, public docs and snapshot | Direct implementation and source inspection; controls and tests actually executed; numerical/timing measurements below |

Archived reports:
[U1](audit_machine_description_composition_2026_11_29_unit_reports/U1_report.md),
[U2](audit_machine_description_composition_2026_11_29_unit_reports/U2_report.md),
[U3](audit_machine_description_composition_2026_11_29_unit_reports/U3_report.md).
Their final bounded rereads are
[U1](audit_machine_description_composition_2026_11_29_unit_reports/U1_final_reread.md),
[U2](audit_machine_description_composition_2026_11_29_unit_reports/U2_final_reread.md),
[U3](audit_machine_description_composition_2026_11_29_unit_reports/U3_final_reread.md).
Not reviewed as a new campaign: solver equations, all GPU IR branches,
external-code translators, filling/collision geometry, filesystem crash
recovery and the older audit queue. No physics equation was independently
rederived in this record-layer audit.

## Traceability matrix

| Request/contract | Consumer and source | Executed evidence |
|---|---|---|
| Preserve nesting without changing the default | `BeamLine` in `beam_line.jl:342`; `repeat`; existing macro keyword forwarding; `_task_description_entries` in `composition.jl:7` | Default/retained/physical construction, shared definitions, hook exposure, flat/retained CPU tracking and collision tests |
| Save chosen information and reuse it explicitly | `Machine`/`_machine_saved_data` in `Machine.jl`; `_encode_saved_value`/`_decode_saved_value_impl` in `saved_data.jl` | Typed/stale values, optics, custom codecs, malformed input, original Beam initialization, concurrent high-precision reads |
| Include multiple files without overwrite order | `_load_machine_fragment!`/`_merge_machine_document!` in `files.jl` | Reversed forward-reference includes, canonical-file-once, cycles/missing files/conflicts, syntax/source errors, relative sidecars |
| Inspect/edit individual repeated occurrences | `placement_table`, `find_placements`, `line_tree`; recursive `with_overrides` | Full paths/arc lengths/tags, copied occurrence state, outermost selection, unchanged sharing and parent/child alignment boundaries |
| Split output and locate definitions | `_write_machine_files`/`source_location` in `files.jl` | All three writer layouts, deterministic output, source-map queries and full artifact read-back |
| Compare saved models without installing knobs | `machine_diff`/`_normalize_diff_folds!` in `tools.jl` | Actual parameter/data changes, missing versus nothing, safe named-strength and Float32 bend aliases, unchanged knob registry and epoch |
| Record later data edits | `_ra_machine_snapshot` in `RunArtifact.jl` | Mutable value, replacement and nonempty-to-empty data across three artifact windows |
| Public option effectiveness | `machine_description_option_schema`; `_machine_description_effectiveness`; metadata validator and `PublicConfigurationEffectivenessContract` | Four declared/probed surfaces; actual constructed counts, written layouts/read-back and placement rows |
| Preserve existing execution | Both task cache boundaries and unchanged tracking/solver kernels | Backend script, legacy neighbours, flat/retained tests, fixed baseline/final benchmarks and interleaved runtime routes |

## Findings and dispositions

The original reports use LEAD deliberately. Root controls below converted
predictions to findings. Archived scripts beside the unit reports identify
the exact probes; current non-circular regression assertions live in
`test/suite/machine_composition.jl`. All confirmed defects listed below were
fixed. No tolerance was widened.

| ID | Root observation on the unfixed behavior | Correction and final guard |
|---|---|---|
| U1-1 (Major) | An old task omitted a retained parent's later alignment; a fresh task applied it | Record dissolved source boundaries; on a cache miss refuse new assembly state before compilation/artifact/turn advancement, for both tasks |
| U1-2 (Minor) | In-place `expand` override refused, derived line override silently stored it | Reuse the undeclared-key guard for retained line variants |
| U1-3 (clarification) | Construction expansion copied one insertion level; tasks still saw all leaves | Keep legacy depth semantics, explicitly document and test them; no recursive-construction change claimed |
| U1-4 (Minor) | Repeated knob sites reported the same child-relative path | Rebase wiring paths through each enclosing occurrence |
| U1-5 (Major) | Reversing flat and retained quad/drift cells produced different maps | Reverse structural descendants recursively with shared-definition reuse; physical assemblies remain units |
| U1-6 (Major) | After `cell.entries = ...`, old/fresh tasks drifted about 0.0001/0.0002 m | Retain original entries-container identity and refuse replacement with the rebuild remedy |
| U2-1 (Moderate) | Saved 256-bit optics fields became 128-bit at lower reader precision | Reconstruct from decoded stored fields, retaining their original precision |
| U2-2 (Minor) | BigFloat fields/diff agreed but full Machine equality failed | Local stored-field equality for built-in saved optics, without changing general optics/tracking equality |
| U2-3 (Moderate) | A custom vector's accepted codec had zero encode calls; it restored as a plain vector | Selected registered codecs precede generic containers; test callback and restored type |
| U2-4 (Minor) | An extra dictionary-entry field was silently accepted | Require exactly `key` and `value` |
| U2-5 (Moderate) | A malformed Char-tagged `[7]` decoded as Int64 | Require a one-character string |
| U2-6 (Minor) | An older loaded guard accepted an ineffective primitive registration | Reject intrinsic type intersections, including subtype/union cases; use unique names in each refusal probe |
| U2-7 (Minor) | Differently labeled custom containers made equal Machines despite a nonempty saved diff | Restrict structural container equality to built-in Dict/Array; custom values retain ordinary `isequal` |
| U2-8 (Minor) | A Machine sharing a self-referencing value lost reflexivity with StackOverflowError | Short-circuit built-in container identity; persistence still refuses cycles |
| U2-9 (Minor) | Empty strings were accepted as container sequences/shapes | One tag schema declares required/optional/sequence fields; require actual TOML arrays |
| U3-1 (Moderate) | Equal canonical/`k1` files produced three diff rows | Reuse existing constructor fold with safely lowered inputs, no element/RNG construction or knob install |
| U3-2 (Minor) | A bad dotted-ID definition in `b.toml` was attributed to `a.toml` | Resolve original context segments against the scoped source map before rendering |
| U3-3 (Moderate) | An ordinary top-level saved 64-hex `sha256` string became a nonexistent bulk table | Do not classify the user data namespace as a codec record; preserve real saved-array/TurnTable/ramp digests |
| U3-4 (Minor) | Included syntax errors reported only `none:<line>` | Attach the declaring filename at source parsing |
| U3-5 (Minor) | Float32 bend aliases falsely changed h/b0 from 0.09999999403953552 to 0.10000000149011612 | Inherit lattice type and decode element numeric_type before folding |
| Root A1 | Full-file merge falsely conflicted on separately decoded equal optics and accepted equal-valued Float32/Float64 last-writer replacement | Compare canonical saved representations including type/precision; keep the first equal object, report both conflicting files |
| Root A2 | A valid 256-bit coupled record failed to load at reader precision128; RoundDown changed saved scalars | Explicit nearest scalar parsing and task-local saved-precision/nearest optics checking; concurrent tasks retain their own arithmetic settings |

Earlier root controls also confirmed and fixed literal/generated ID suffix
collisions, incomplete mixed-version full-file receipts, copied leaf
mappings that ignored later source overrides, and acceptance of Bool/float
format versions. The final suite covers those four seams. They are recorded
in `neighbour_controls_red.log`, `mutation_control_red.log` and
`format_control_red.log`; construction's old-tree red control is
`red_control.log`.

Sound regions checked: initial physical assemblies retain their original
map; inspection/variants/reverse copy occurrence mappings while admission
keeps leaf override mappings live; includes resolve before object references;
canonical file cycles are checked before deduplication; sidecars remain local
to each declaring fragment; real digests are verified; repeated refs share
definitions within each lattice; source order supplies no overwrite priority;
split manifests are published last; empty-data snapshots retain format1 and
the cache fast path. These source conclusions have consumer-level tests;
they are not claims of a global filesystem transaction or GPU validation.

## Corrections to the audit's own analysis

U1-3 was a compatibility clarification, not a demonstrated regression.
U2-2 was an equality gap, not a violation of the hash implication. Unit
reports' initial line numbers describe their reading tree, not the final
layout; probe identities and final symbols are the stable references.

`run_probes.jl` and `run_followups.jl` catch individual test exceptions to
continue collecting leads. Their process exit0 is not a green result:
`audit_probes_red.log` and `audit_followups_red.log` contain the actual failing
assertions. A later U2 diagnostic was wrapped to let correct Char refusal
reach its assertion; the original red receipt remains unchanged. U2-6's
six-case follow-up already passed after the guard fix; its earlier rejection
failure is in `targeted_suite_1.log`, not in that follow-up. An early test
loop reused a codec name, which could mask a guard omission; current names
are unique. Source/tests were edited while that older checkpoint still had
an earlier package image loaded; subsequent package checkpoints froze source
until completion. No result from that inconsistent checkpoint is called green.

Two targeted_7 errors were test-harness mistakes (Vector/Tuple comparison and
an unsupported keyword on `list_knobs`), corrected without changing physics.
An early metadata harness incorrectly demanded `.passed` from the whole
public configuration contract with no GPU: the correct result was
`status=:skipped` after CPU checks passed. The corrected harness explicitly
checks and records that partial status. Intermediate receipts are preserved,
not silently discarded in favour of later success.

## Formula verification

No tracking equation, normalizer convention, solver formula or tolerance was
changed or independently rederived. The high-precision check uses the stored
record's precision and explicit nearest rounding in Julia 1.12 task-local
scopes. Independent field comparisons, flat/retained coordinate comparisons
and original/saved Beam comparisons provide the numerical oracles for the
changed boundaries. These are record/runtime equivalence checks, not new
accelerator-physics validation against another code.

## Contract verification and test report

`validate_element_metadata(; throw_on_error=true)` and
`validate_configuration_metadata()` passed. Both `element_help(:line)` and
`element_help(BeamLine)` advertise the consumed construction keyword. The
public configuration contract recorded four machine-description surfaces
with zero errors, CPU workers [1, 2, 4] with maximum coordinate error 0, and 54
output-receipt pairs. Its overall status remained skipped because CUDA
was unavailable; the harness records 7 passes and 1 explicit skip.

Final targeted package command (four threads):

```bash
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=["only=machine_composition"], julia_args=["--threads=4"])'
```

`targeted_suite_4.log`: structural core passed; 192 feature assertions passed
in 20 CPU testsets, plus 1 CUDA testset skipped. Its banner explicitly names
`legacy.jl`, `artifact_observers.jl` and `strong_beam_scales.jl` as not run by
that checkpoint. All 50 previously selected original machine-description
and neighbour testsets passed in `legacy_targeted_1.log`; after the audit
fixes, 15 selected legacy/walker/override/task/snapshot/reference-ramp testsets
passed with 0 failed blocks in `legacy_followup.log`. Those extracted runs do
not claim the rest of the suite ran.

Root A1 red control: 2 failures / 1 error; fixed control: 4 passes.
Root A2 red control: 1 pass / 1 failure / 1 error; fixed control: 4 passes. Final package
checks add the saved-context and concurrent-scope regressions.

The final full lane uses the CI-settings command, without `only=` or fast
lane exclusions:

```bash
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(julia_args=["--threads=4"])'
```

Actual completion, every recorded skipped/broken check and any unrun category
are in the adjacent `full_gate_receipt.json`, `full_gate_skips.md` and raw
`full_gate.log`. Dependency loading used a writable first depot under `/tmp`
and the installed dependency depot second; package-compiling Julia processes
were serialized. The gate source/document hashes are in `gate_tree.sha256`.

## Validation report

`metadata_backend_2.log` records `validation/tracking_backend_consistency.jl`
at 10000 particles / two turns: 36 declared element instances were CPU/CPU
bitwise, maximum coordinate errors 0; CPU/GPU was not run. Accelerating-cavity
and reset cases passed; the aperture case lost 6725/10000 particles on both
runs, with no one-sided loss. The available CPU rounding-class declaration
bounds were met; no bound was changed.

Both final script-mode examples passed (`example_script.log`,
`weak_strong_script.log`). The comprehensive case recorded 128 particles and
3 CPU turns; source includes were reversed and both layouts read back.
Its generated standalone output is byte-identical to the committed TOML;
a Python TOML merge independently checked that the 11-fragment committed
bundle has the same document (`example_outputs_receipt.json`). The weak-strong
case recorded 10000 particles, 2 CPU turns and mean luminosity
1.0798501019714585e30. Its artifact read back the derived lattice and selected
data, while its source lattice remained unchanged.

## Performance report

The new `profiling/benchmark_machine_description.jl` drives the unchanged
existing tracking/collision benchmark scripts. The baseline was captured
before active source changes at the SHA above; final measurements use the
same driver hashes and recorded configurations. CPUs 0–3, four Julia threads,
`JULIA_THREAD_SLEEP_THRESHOLD=0`, `OPENBLAS_NUM_THREADS=1`. Weak-strong:
32768 particles, 2 warmup turns, 5 windows of 4 turns. Strong-strong: 8192/4096 particles,
3 slices, 7 repeats; grid 16 for applicable solvers, while the unchanged spectral
driver records its own fixed 127x383 grid. Claims follow recorded driver
configuration, not an assumed override.

| Case | Baseline median [range], ms | Final median [range], ms | Median change | Exact coordinate digest |
|---|---:|---:|---:|---|
| tracking | 28.30 [27.90, 39.90] | 28.40 [28.00, 40.10] | +0.35% | `0x941f6b6d13adb299` |
| gaussian | 15.00 [13.20, 108.60] | 15.60 [13.10, 109.80] | +4.00% | `0xbc6256df63c5c4aa` |
| gaussian_pic | 29.30 [26.70, 129.80] | 30.40 [23.00, 125.20] | +3.75% | `0x2f714dc00fe2421c` |
| pic | 5.60 [5.10, 72.40] | 7.30 [5.30, 70.60] | +30.36% | `0x68977ad298cffa12` |
| spectral | 153.70 [121.10, 385.80] | 163.30 [142.70, 336.40] | +6.25% | `0x9955e12595615340` |

All coordinate digests and each recorded collision luminosity agree exactly.
Raw repeat timings, rounded allocation summaries, driver hashes/configuration
and luminosities are archived as `baseline_*`, `final_*` and their measurement
TOMLs. Rounded GiB summaries cannot establish exact allocation equality.

The seven-repeat PIC comparison was not accepted as sufficient performance
evidence: its +30.36% median difference required a matched old-source control.
The initial ranges/receipts above remain intact. Root extracted the baseline
source with `git archive`, kept the benchmark driver byte-identical, and ran
old/new/new/old serially at the same point except 21 repeats per process.
The output-only `octopus_mdc_pic_raw.jl` instrument printed the driver's raw
times and exact allocation counters after its timed region.

| Process | Median ms | Range ms | Median allocated bytes/collision |
|---|---:|---:|---:|
| old_1 | 6.683118 | [5.359522, 100.189738] | 1465408 |
| new_1 | 6.531802 | [6.143740, 100.962127] | 1464752 |
| new_2 | 6.345603 | [4.923647, 100.489055] | 1465024 |
| old_2 | 7.001756 | [6.656710, 102.579172] | 1464896 |

Pooling 42 observations per source gives old 6.854925 ms and new
6.483792 ms, ratio 0.945859. Every repeat retained the same digest
and luminosity. Allocation medians differ by at most 656 bytes between
these processes, below 0.05% of roughly 1.465 MB/collision; exact allocation
equality is not claimed. This evidence does not establish a feature speedup.
It fails to reproduce the original apparent slowdown as a consistent source
effect. The balanced controls and all raw values are in
`matched_pic_receipt.json` and `matched_pic_*.log`.

The existing `profiling/machine_description_parity.jl` additionally ran
interleaved final-tree routes at 2000 particles, 2 turns and 3 runs per route.
Both cases reported exact coordinate digests, maximum coordinate difference 0
and a stable bare-tuple control, verdict PASS. The actual route measurements
are:

| Case | Route | Median ms/turn | Median allocated bytes/turn |
|---|---|---:|---:|
| ws | tuple | 2.497 | 36888 |
| ws | control | 2.423 | 36888 |
| ws | lattice | 2.676 | 36904 |
| ws | machine | 2.729 | 36904 |
| ss | tuples | 885.835 | 56459112 |
| ss | control | 879.634 | 56459080 |
| ss | machine | 875.899 | 56457824 |

The weak-strong described routes have 16 more bytes/turn than the tuple
at this two-turn point (32 bytes/execution); exact allocation equality is
not claimed. The older
[`compile-path record`](machine_description_compile_path1_2026_11_26.md)
also documented a 32-byte per-execution route difference. Strong-strong
Machine allocation is 1288 bytes/turn below its tuple route here, within
the measured roughly 56.46 MB/turn total. These are observed route counts,
not an assertion that every allocation comes from the same source.
The original/final fixed-point allocation logs above are rounded separately.

Selected data is encoded at each artifact execution window; large
attachments add output work at that boundary. Existing empty-data machines
retain the cached path. These particle-tracking benchmarks do not measure
saving large attachments.

These finite CPU measurements do not establish a universal timing bound,
GPU performance, or performance for every particle count and machine. They
show unchanged numerical fingerprints at the stated fixed points and report
the actual timing ranges rather than asserting timing equality.

## Change log and examples

The initial design is
[`machine_description_composition.md`](../design/machine_description_composition.md).
Public usage is in `docs/public_api.md` and each exported docstring. Option
schemas declare defaults, consumers, invalid/inactive handling, and a
schema/probe-set coverage tripwire. Registry output was regenerated.

Run the comprehensive example:

```bash
julia --project=. --threads=4 examples/machine_description.jl
```

It constructs two rings sharing knobs and FODO definitions, retains cells,
keeps a physical cryostat, saves optics/beam keyword inputs/historical results
and ordinary reserved-looking dictionary keys, demonstrates a custom codec,
prints a tree and recursive positions, writes/reads both split modes,
reverses include order, queries a source, edits one cell occurrence, compares
models, constructs a beam explicitly from saved data, tracks on CPU and reads
the same selected data back from an embedded artifact. Committed
[`standalone output`](../../examples/machine_description.toml) and
[`section bundle`](../../examples/machine_description_bundle.toml) show the
result. Runtime outputs go under ignored `result/`; the example does not
rewrite its committed input/output precedents. The bundle has 11 fragments plus its entry file;
the manifest uses relative includes. The existing
[`weak-strong example`](../../examples/weak_strong_machine_description.jl)
and its TOML now use the same saved-data route.

## Remaining risks and closure

- CUDA/device IR execution and GPU timing are unverified in this environment;
  no CUDA test is counted as passed. The device and delivery receipts retain
  actual errors. Enabling authorization did not expose device nodes.
- Task admission fixes retained assembly boundaries. Adding parent physical
  state or replacing retained line entries requires rebuilding. Raw
  in-container structural edits and concurrent mutation remain outside that
  contract. Existing physical assemblies and leaf epoch-driven edits keep
  their prior route.
- Saving calculated data does not certify it against the machine. User codecs
  must provide stable supported payloads; custom equality/hash is the user's
  ordinary Julia contract. Generic containers save contents/item types;
  preserving a wrapper's extra fields requires its custom codec.
- Writer publication is atomic per file, with manifest last and
  content-addressed fragment directories. TOML/sidecar replacement and an
  entire multi-file bundle are not a filesystem transaction; crash durability
  and concurrent source edits are outside this campaign.
- Automatic receipts of live tracking beams, marker removal,
  derivation-provenance, translators and collision/filling geometry remain
  the pre-existing deferred work. User-selected beam definitions, source
  includes and split export are implemented and removed from that deferred
  list. `docs/todo.md` carries only the remaining queue and environmental
  delivery/device limitations.

The targeted audit closes with all reproduced in-scope defects corrected and
regressions exercised. Its performance/validation claims are limited to the
recorded CPU configurations. The full gate and authorized delivery are
assessed by their generated receipts, not by a prediction in this narrative.
