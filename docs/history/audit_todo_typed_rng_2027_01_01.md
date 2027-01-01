# Typed globals in the suite RNG check

OCT-RNG-TYPED-GLOBAL closes [U2-3](audit_todo_shard_header_2026_12_31.md#neighbour-audit).
The suite checks for load-time draws outside its RNG save and restore.
It now reports ordinary and typed global initializers, including typed
constants. Return annotations on methods leave the body deferred.
No live suite file produced a diagnostic before or after the change.

## Scope and evidence

Octopus runs beam tracking tests either in sequence or as workers.
The [suite design](../design/testing_lanes.md#61-stage-2-the-default-the-order-the-bracket-and-cis-shards-2026-12-05)
requires the same starting RNG state for each testset unit. A file
initializer runs outside that protection. A layout check looks for
direct uses of the default generator and global seed setters.

The coordinator checked the following boundaries at `b299ecb8` and
after the repair. Two read-only reviewers ran independently in clean
clones with separate depots. Their measured intervals overlapped by
27 seconds. The coordinator reran both reports' probes on both trees.

| Boundary | Coverage and result |
|---|---|
| Suite parser | [U6](audit_todo_typed_rng_2027_01_01_unit_reports/U6_report.md) and coordinator, all of `test/suite_structure.jl`. The parser retained all nine statements in U6's fixture. Both typed bindings reached the scanner. The shared helper at lines 45–50 now strips `where` and `::` before testing for a call. The method owner lookup at line 83 uses it too. |
| Definition filter | [U5](audit_todo_typed_rng_2027_01_01_unit_reports/U5_report.md) and coordinator, end of `test/parallel_driver.jl`. The old filter at 1193–1195 treated every annotated left side as a method. Lines 1192–1226 now inspect each statement and each macro argument. A bare name leaves the initializer visible. Calls can execute callback arguments immediately. |
| Consumers | Coordinator, `test/parallel_driver.jl:279–392,969–989,1241–1249`, `test/suite/common.jl:23,232–253` and the layout test in `test/runtests.jl:243–284`. Both include paths still use `pw_testset_unit` for their bracket. The scanner runs on every file, including the shared helpers. U6 checked the layout call independently. |
| Regressions | Coordinator, stage 2 bracket and escape fixtures in `test/suite/core.jl:1778–1836,1953–2000`. U6 read the original escape fixture. The new case checks the precise six reports in a mixed file. The extracted runner loads the same parser and driver at `test/run_extracted_testsets.jl:80–81`. |

## Measurements and corrections

The coordinator used Julia 1.12.4 on acnlinj4, with a private first
depot, four threads for development and one for the transfer check.
The [verifier](todo_typed_rng_2027_01_01_evidence/verify.jl) seeds
the default generator with 991 and records its state before and
after one scalar draw. It loads each snippet in a fresh module from
the same seed. The observed state must match one of those two
distinct states exactly. It then compares the number, location and
name of the scanner's reports with that observation. The
[per-statement results](todo_typed_rng_2027_01_01_evidence/draws.tsv)
matched at one and four threads after the fix.

| Probe | Original result | Corrected result |
|---|---|---|
| U2-3, ordinary global, typed global, typed constant, typed method | 1, 0, 0, 0 reports | 1, 1, 1, 0 reports |
| U6-1, nine statements | Only line 1 reported | Only lines 1, 2 and 3 reported |
| U5-2, methods under `begin` and `global`, assigned arrow | Three false reports | Zero reports |
| Verifier, 24 executed snippets | 15 passed, 9 failed, live section unreached | All 24 passed and all six live checks passed |
| Stage 2 fixture, lines reported | 1, 8, 9, 13 | 1, 2, 3, 12, 13, 14 |

U5-1 and U6-1 describe the same moderate coverage gap. Six of the
verifier's nine failures were missing reports. The three false
reports were U5-2, minor. An early draft passed the first 22 cases
but missed the two additional `@something` cases. The final argument
had caused the entire macro call to be skipped. One of those cases,
an untyped assignment, already worked before the draft. Looking at
the arguments separately retained that coverage. An initial anonymous
long-form function with a return annotation parsed but Julia refused
it at load time. Giving the function a name repaired the fixture.
Executing the 14 corrected statements in order with an explicit
`rng = Xoshiro(5)` changed the default state on exactly the six
lines in the table.

## Neighbour audit

Both U6 replays matched the raw parse of all 1,679 expressions in
31 files. The live check found 1,113 testset units and no escapes.
It then added a typed constant in memory to the shared file's units
and required its diagnostic alone. The original parser and the new
one returned the same names, kinds, spans and method owners for the
same suite bytes. The [neighbour checks](todo_typed_rng_2027_01_01_evidence/neighbours.jl)
passed 34 parser checks, including three callable receiver methods,
and 90 syntax checks. The old scanner failed 25 of the latter.
Two more assertions compared the mixed fixture directly with the
observed state changes. The old scanner failed the line comparison.
The first version of that replay looked for an assignment instead
of Julia’s keyword node and found no fixture. The corrected replay
requires exactly one match. The syntax checks derive all 12 call names from
`_PW_RNG_CALLS`. They also cover quotes, explicit generators, a
lane guard, a testset and a block combining a method and a draw.
The scanner remains a heuristic. It cannot follow indirect calls
or expand arbitrary macros. No physics formula, runtime generator,
public option or tolerance changed. No performance change is claimed.

## Reproduction

Run from the project root. For the original failure, run the new
verifier by absolute path from an unmodified checkout of `b299ecb8`.
The original stage 2 run used the test directory from that revision
with the new `test/suite/core.jl` fixture. Its extracted testset passed
112 assertions and failed the new check. The extraction had CUDA
hidden and lacked ForwardDiff and MPICH_jll. The layout replay passed
eight assertions and printed the synthetic fast skip for `shard control`.

```sh
set -eu
e=docs/history/todo_typed_rng_2027_01_01_evidence
shard=docs/history/todo_shard_header_2026_12_31_evidence
work=$(mktemp -d)
export JULIA_DEPOT_PATH="$work/depot:$HOME/.julia:"
git show b299ecb8:test/suite_structure.jl > "$work/original.jl"
(
    export CUDA_VISIBLE_DEVICES="" JULIA_NUM_THREADS=4
    julia --startup-file=no --project=. "$shard/neighbours.jl"
    julia --startup-file=no --project=. "$shard/layout.jl" lane=fast parallel=off
    julia --startup-file=no --project=. "$e/neighbours.jl" "$work/original.jl"
    julia --startup-file=no --project=. "$e/verify.jl"
    JULIA_NUM_THREADS=1 julia --startup-file=no --project=. "$e/verify.jl" \
        > "$work/out" 2> "$work/err"
    test "$(tail -1 "$work/out")" = "OCT-RNG-TYPED-GLOBAL verified"
)
```

## Targeted package checkpoint

The [package test summaries](todo_typed_rng_2027_01_01_evidence/checkpoint.txt)
include the two skip banners. The four-thread run used Julia 1.12.4,
CUDA.jl 6.3.1 and a single worker at a time. CUDA availability passed
the device assertion at `test/suite/core.jl:15–20`. The layout
test passed 8 assertions. The 26 core units passed 431, including
113 in stage 2 and 5 in the two live bracket tests. Architecture
integrity checked the registry snapshot and index. The parent
accounted for all 27 expected units with zero violations and passed
all 10 accounting assertions.

```sh
JULIA_PKG_OFFLINE=true JULIA_NUM_PRECOMPILE_TASKS=4 OPENBLAS_NUM_THREADS=1 \
    julia --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=["lane=fast","only=core,cuda_validation","parallel=1"], julia_args=["--threads=4"])'
```

The worker log included the identity radiation warning and the
observer schema test's two deliberate method overwrites at
`test/suite/core.jl:447,459`. The watchdog stopped its synthetic
launcher. The fast lane skipped the CUDA validation scripts. The
selection omitted the other 28 files named in the summaries. Neither
the complete fast lane nor the full suite ran here. The original
attended coordinator owns the full four-thread gate with CUDA on
the assembled batch, publication and CI.

## Method signatures

U5-3 remains open as OCT-RNG-SIGNATURE. Defining
`f(x::typeof(rand()))::Float64 = x` consumed one draw with zero
reports. The default argument and return-type controls consumed
none. The current heuristic skips a method signature with its body.
Checking argument types requires a separate walk that accounts for
when Julia evaluates each part of a signature.

## Suite binding names

U6-2 remains open as OCT-SUITE-BINDINGS. All six examples in U6's
last loop defined `a`. A reference from another file produced
diagnostic counts 1, 1, 0, 0, 0, 0 on each tree. The tuple filter at
`test/suite_structure.jl:41` retains bare symbols only. An explicit
global or semicolon group falls through to `:other`. Expanding the
name index affects the extractor and mover separately from checking
RNG calls.

## Ledger archive

| Item | State | Completion test | Source |
|---|---|---|---|
| Typed global draws in the suite layout check | Closed | Detect top-level draws in typed assignments and typed constants while leaving typed function bodies alone. Check ordinary assignments, return annotations and the live suite census. | [U2-3](audit_todo_shard_header_2026_12_31.md#neighbour-audit) <!-- task: OCT-RNG-TYPED-GLOBAL --> |
