# Duplicate headers in a CI shard report

OCT-SHARD-HEADER closes the [CI review's parser finding](audit_deploy_ci_2026_12_30.md#duplicate-shard-headers).
The original evidence showed an overwritten header. This round also
produced an otherwise complete synthetic report that passed both
command-line joins after the addition of a second header. No evidence
indicates that GitHub received such a report in an actual Octopus run.

## Scope and findings

Octopus splits the CPU suite across CI jobs. The final accounting
step reads each job's report and checks the partition, settings and
testset outcomes. A count of files cannot reveal a repeated header
inside one file. The fix requires the writer's single leading header
and rejects ambiguous reports before their identity can be trusted.

The coordinator inspected the following boundaries directly. Two
read-only reviewers worked independently on `7837e030` in isolated
clones. Their work overlapped by 30 seconds at whole-second resolution.
The reviewer reports retain their own leads and scope.

| Boundary | Inspection and disposition |
|---|---|
| Writer and reader | [U1](audit_todo_shard_header_2026_12_31_unit_reports/U1_report.md), plus coordinator review of `test/parallel_driver.jl`, `pw_write`, `pw_read_report`, `pw_write_shard_report` and `pw_read_shard_report`. At intake lines 1078–1079 reassigned all four fields for each header. The corrected reader at 1078–1123 records format errors and clears all four fields. A short or torn event cannot hide a later replacement. |
| Join | [U2](audit_todo_shard_header_2026_12_31_unit_reports/U2_report.md), plus coordinator review of `pw_join_shards` at 1138, `pw_exactly_once` at 787 and all of `test/join_shard_reports.jl`. The automatic count and join now use the same parse. Both modes name duplicate headers. The existing two-file duplicate test still checks a different error. |
| Settings | The coordinator followed `pw_process_facts`, `pw_open_report`, `test/runtests.jl:237–241,398–407,422` and the parser through `pw_fact_mismatches` at 844. A repeated key was lost during dictionary construction. Check parent keys before trusting the report and worker keys while reading them. |
| Consumers | The coordinator inspected the stage 2 block at `test/suite/core.jl:1778`, the worker settings probes around 1709 and the successful join log reader in `tools/harness/delivery_ci.py:143–163`. No other runtime consumer of the shard reader or join was found. |

The direct probes confirmed U1-1 and U2-1 (moderate), and the adjacent
U1-2, U1-3 and U2-2 (minor). The latter cover malformed shard rows,
parent facts after a worker, and duplicate fact keys. All five are
corrected. The writer, suite split and successful CLI verdict are
unchanged. Repeated parent and worker settings fail even when the values
agree. This is a structural check on the shard format. It does not
authenticate a worker or validate every field of a worker event.

## Measurements and reproduction

Linux on acnlinj4, Julia 1.12.4, four default threads, CPU only, private
first depot. The [standalone test](todo_shard_header_2026_12_31_evidence/verify.jl)
builds a one-file suite in a temporary directory. Its digest matches
the copied driver, minutes table, parser and file. The same payload
and digest reach each CLI mode. No synthetic outcome counts as suite
execution. To repeat the before case, run the new verifier by absolute
path from a clean checkout of `7837e030`.

```sh
e=docs/history/todo_shard_header_2026_12_31_evidence
export JULIA_DEPOT_PATH="$(mktemp -d):$HOME/.julia:" CUDA_VISIBLE_DEVICES=""
julia --startup-file=no --project=. --threads=4 "$e/verify.jl" --cli
julia --startup-file=no --project=. --threads=4 "$e/layout.jl" lane=fast parallel=off
julia --startup-file=no --project=. --threads=4 "$e/neighbours.jl"
title=$(sed -n 's/^@testset "\(The parallel gate.s stage 2: .*\)" begin$/\1/p' test/suite/core.jl)
julia --startup-file=no --project=. --threads=4 test/run_extracted_testsets.jl "$title"
```

| Report | Before, auto and explicit exit | After, auto and explicit exit |
|---|---|---|
| One valid header | 0, 0 | 0, 0 |
| Identical duplicate | 0, 0 | 1, 1 |
| Conflicting prefix, valid last | 0, 0 | 1, 1 |

The final verifier failed 43 of 52 assertions on the original reader
and passed all 52 on the correction. It checks the valid control and
14 mutations. The [original probe](deploy_ci_2026_12_30_evidence/header.jl)
read two headers and returned `(1, 1, "full", "expected")` at intake.
The first extracted stage 2 run passed 99 assertions and failed the
nine new header assertions. After the header repair it passed 108.
The four additional duplicate-setting assertions then failed. With both
repairs the block passed 112 of 112. The [layout replay](todo_shard_header_2026_12_31_evidence/layout.jl)
passed eight assertions and printed the fast skip and summary for
`shard control`, the sole synthetic skipped section.

The extraction lacked ForwardDiff and MPICH_jll and hid CUDA. The
layout replay calls only the selected parts of the test driver.
These checks earn no full-lane credit. The batch owes a four-thread
full gate with CUDA. No accelerator equations, public options, numerical
thresholds or tracking performance changed. No benchmark was needed.

## Neighbour audit

U2-3 is a separate confirmed coverage gap. The
[probe](todo_shard_header_2026_12_31_evidence/neighbours.jl)
found escape counts 1, 0, 0, 0 for an ordinary global draw, a typed
global draw, a typed constant draw and a typed function definition.
Only the function should hide the draw. The definition filter at
`test/parallel_driver.jl:1193` skips the typed initializers too.
OCT-RNG-TYPED-GLOBAL tracks the change to the layout check, with
its own baseline and negative control. The same probe found unique
keys in the current process facts.

## Ledger archive

| Item | State | Evidence | Source |
|---|---|---|---|
| Duplicate shard report headers | Closed | The parser clears the ambiguous identity and both joins refuse identical and conflicting duplicates while accepting the one-header report. | [Original finding](audit_deploy_ci_2026_12_30.md#duplicate-shard-headers) <!-- task: OCT-SHARD-HEADER --> |
