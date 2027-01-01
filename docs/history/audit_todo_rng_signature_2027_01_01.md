# RNG calls in method signatures

The suite layout check now reports direct RNG calls in argument
types and `where` bounds. It leaves default values, return types
and method bodies alone. This closes [U5-3](audit_todo_typed_rng_2027_01_01.md#method-signatures)
and OCT-RNG-SIGNATURE. The live suite had no such escapes.

## Scope and coverage

Octopus runs beam tracking tests sequentially and in separate
workers. In both modes, [each testset unit](../design/testing_lanes.md#61-stage-2-the-default-the-order-the-bracket-and-cis-shards-2026-12-05)
saves and restores the RNGs and task seed. A method can run code
when the file loads, outside this protection. A reseed there can
affect all later units. This review covered direct calls in
signatures and the adjacent tests at `bd71f8d8`. It left the
physics, runtime RNGs, suite parser and testset boundaries unchanged.

Two independent readers used clean clones and one CPU thread each.
Their reported work intervals overlapped by 44 seconds. The coordinator
replayed both commands with four threads before and after the repair.

| Boundary | Inspection and test |
|---|---|
| Parsing | [U4](audit_todo_rng_signature_2027_01_01_unit_reports/U4_report.md) and coordinator read `test/suite_structure.jl` in full. Lines 45–50 distinguish an annotated call from a typed binding. Lines 83–87 retain the receiver owner. All 18 U4 units contained the symbol `rand`. |
| Scanning | [U3](audit_todo_rng_signature_2027_01_01_unit_reports/U3_report.md) and coordinator read the end of `test/parallel_driver.jl` from line 1160. The old line 1207 skipped the whole definition. The new `_pw_signature_rng_calls!` at 1195 descends through argument lists and defaults to reach eager type expressions. It passes those expressions to the existing call check at 1225. The check for explicit generators at 1222 and per-statement deduplication in `pw_rng_escapes` at 1265 still apply. |
| Execution | Coordinator reviewed `test/parallel_driver.jl:278–390,969–989`, `test/suite/common.jl:242–253` and `test/runtests.jl:243–284`. The layout uses the same `pw_testset_unit` as both includes. The [neighbour probe](todo_rng_signature_2027_01_01_evidence/neighbours.jl) runs one definition outside the bracket and a reseed and body draw inside. Both include paths left exactly the state after one scalar draw. |
| Regression | U4 reviewed the old fixture in `test/suite/core.jl:1953–2001`. The coordinator inspected the stage 2 bracket at 1778–1836, the old fixtures and the new one at 2001–2019. The extracted runner includes the same parser and scanner at `test/run_extracted_testsets.jl:80–81`. |

## Findings and corrections

**U3-1 and U4-1, confirmed, moderate.** The scanner skipped
all 28 drawing cases in U3's 40 observations. U4 measured nine
further misses in 18 cases, including unnamed arguments, typed
receivers and stored callbacks. The probes overlap. On the repaired
tree each observed change had one report. The two replays preserved
every definition and call count and all U4 unit classifications.

The prior [typed-global verifier](todo_typed_rng_2027_01_01_evidence/verify.jl)
compared the state with zero or one draw. That would miss a crucial
distinction here. One positional type containing `typeof(rand())`
used one draw, two with a second optional positional and three with
a keyword. Its default value used a separate draw on invocation.
A keyword type itself used one draw at definition and one more on
an explicit keyword call. The return type consumed its draw only
on invocation. For short forms the parentheses in
`(f(x::T)::typeof(rand())) where T` matter. Without them Julia
parsed the `where` as part of the return type and rejected the
unbound argument type `T`. This was a fixture error.

The [verifier](todo_rng_signature_2027_01_01_evidence/verify.jl)
loads each definition in a fresh module at seed 991, then invokes it.
It compares both the default generator and task seed exactly with
copies after zero through eight draws. The [43 pairs](todo_rng_signature_2027_01_01_evidence/draws.tsv)
matched at one and four threads. The reseed control separately
checked the state for seed 17 and the verifier restored its original
state in a `finally` block.

| Check | Original scanner | Repaired scanner |
|---|---|---|
| Definitions, calls and reseed | 56 passed, 32 missed draws and one missed reseed | 89 passed |
| Syntax controls and live layout, run together with the preceding checks under an outer testset | 14 passed, 12 missed call names and one missed injection in `common.jl` | 27 passed |
| New fixture and both include paths | 20 passed, two missed diagnoses | 22 passed |
| Stage 2, four threads | 113 passed, one failed. Expected eight diagnostics and got none. | See the package checkpoint below. |

The first version of the verifier had 39 cases and missed 28
reports on the original driver. The final version also checks two
constructor forms, two anonymous functions and a reseed. Run alone,
its first failing testset stops before the layout checks. The outer
testset below let all checks execute against the original scanner.

## Neighbour audit

The new fixture's first eight statements changed the RNG when
evaluated in separate modules. The remaining four left it unchanged.
The fixture checks each reported function name as well as the
statement and line. Defining a function named `rand` never counted
as a call. The prior typed-global tests passed 24 initializer
checks and six live checks. The census covered 31 files, 1,683
expressions and 1,117 bracketed units. There were no cross-file
violations or RNG reports. Adding one drawing signature to the
shared units in memory produced just its diagnostic.

The previous neighbour checks passed 34 parser comparisons, 90
syntax checks and two mixed-fixture assertions. The 14 statements
still changed state only on lines 1, 2, 3, 12, 13 and 14. The
standalone layout replay passed eight checks and printed a fast
skip for the synthetic `shard control`. The scanner remains a
heuristic. It skips type definitions, treats callbacks passed to
calls as potentially immediate, recognizes explicit generators
by syntax and cannot follow indirect calls or arbitrary macro
expansion. No physics contract, formula, numerical tolerance or
performance result is at issue. No benchmark was run.

## Reproduction

Use Julia 1.12.4 from the checkout root. The coordinator ran on
acnlinj4 with a private first depot and one OpenBLAS thread.
The extracted negative control had CUDA hidden and could not
resolve ForwardDiff or MPICH_jll. The stage 2 block completed
without requiring either. For that control, put the new core
fixture in a disposable checkout of `bd71f8d8` and run
`test/run_extracted_testsets.jl` with the full stage 2 title.

```sh
set -eu
e=docs/history/todo_rng_signature_2027_01_01_evidence
a=docs/history/todo_typed_rng_2027_01_01_evidence
b=docs/history/todo_shard_header_2026_12_31_evidence
work=$(mktemp -d)
export JULIA_DEPOT_PATH="$work/depot:$HOME/.julia:" OPENBLAS_NUM_THREADS=1
git show bd71f8d8:test/suite_structure.jl > "$work/parser.jl"
git show bd71f8d8:test/parallel_driver.jl > "$work/original.jl"
(
    export JULIA_NUM_THREADS=4 CUDA_VISIBLE_DEVICES=""
    for f in verify neighbours; do
        if julia --startup-file=no --project=. -e '
            using Test
            @testset "original" begin
                include_string(Main, replace(read(ARGS[1],String),
                    "test/parallel_driver.jl"=>ARGS[2]), ARGS[1])
            end' "$e/$f.jl" "$work/original.jl"; then exit 1; fi
        julia --startup-file=no --project=. "$e/$f.jl"
    done
    julia --startup-file=no --project=. "$a/neighbours.jl" "$work/parser.jl"
    julia --startup-file=no --project=. "$a/verify.jl"
    julia --startup-file=no --project=. "$b/layout.jl" lane=fast parallel=off
    JULIA_NUM_THREADS=1 julia --startup-file=no --project=. "$e/verify.jl" \
        > "$work/out" 2> "$work/err"
    test "$(tail -1 "$work/out")" = "OCT-RNG-SIGNATURE verified"
)
```

## Package checkpoint

The [package summaries](todo_rng_signature_2027_01_01_evidence/checkpoint.txt)
record a four-thread fast selection with one worker at a time,
CUDA.jl 6.3.1 and an NVIDIA RTX 4500 Ada Generation with driver
580.119.02. The CUDA availability check at `test/suite/core.jl:15–20`
ran. The layout passed eight assertions. The core worker passed
432 assertions across 26 units, including all 114 stage 2 checks,
five live bracket checks and the architecture checks for the
registry snapshot and documentation index. The parent accounted for
27 expected units with zero violations and passed all ten accounting
checks. The run emitted the identity radiation warning, the two
observer schema overwrites at `test/suite/core.jl:447,459` and the
watchdog’s synthetic launch termination.

```sh
JULIA_PKG_OFFLINE=true JULIA_NUM_PRECOMPILE_TASKS=4 OPENBLAS_NUM_THREADS=1 \
    julia --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=["lane=fast","only=core,cuda_validation","parallel=1"], julia_args=["--threads=4"])'
```

The fast lane skipped the CUDA validation scripts. The selection
omitted the 28 files named in the summaries. Neither a complete
fast lane nor a full gate ran in this round. The original attended
writer owns the full four-thread gate with CUDA active on the
assembled batch and all delivery and CI checks.

## Ledger archive

| Item | State | Completion test | Source |
|---|---|---|---|
| Draws in method argument types | Closed | Detect a load-time draw in a positional argument type. Compare the default RNG before and after short and long definitions, including return annotations, optional arguments, where bounds and deferred bodies. | [U5-3](audit_todo_typed_rng_2027_01_01.md#method-signatures) <!-- task: OCT-RNG-SIGNATURE --> |
