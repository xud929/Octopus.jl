## U1 — Paired reference programs and MPI admission

**Scope and provenance.** Independent source reading of the frozen stage 7 tree, every line of `src/tasks/strongstrong/interface.jl:4142–4786` and `src/tasks/turn_buffer.jl:204–271`. Compared with `docs/design/multi_process_policy.md:169–178,250–290,345–398,1277–1315` and `src/tasks/Tasks.jl:1511–1864,1901–1979,2187–2320,2553–2584`. Read `AGENTS.md` and `docs/comprehensive_audit.md` in full, consulted the October 18 audit summary and queue. Static controls below use `F=src/tasks/strongstrong/interface.jl` and `B=src/tasks/turn_buffer.jl`. Runtime controls are proposals for the auditor.

### LEAD U1-1 [Major, confidence high] src/tasks/strongstrong/interface.jl:4158
Claim: A storage conflict confined to one process can leave its peer in the first MPI vote.
Mechanism: `_admit_storage!` checks the process-local `_ADMITTED_STORAGE` and throws on an existing token (`Tasks.jl:1548–1561`). Admission precedes `_with_execution_policy` and the first `_agree_local` at `interface.jl:4173–4175`. Identical distributed task definitions do not ensure identical local storage ownership. The tracking sibling has the same ordering at `Tasks.jl:1511–1519`.
Repro: `sed -n '/^function _execute_strong_strong!(/,/^end$/p' "$F" | grep -cE '_agree_local|_with_execution_policy'` gives 0. In a timeout-bounded two-rank fixture, reserve `Octopus._admit_storage!((beam1.rep,))` only on rank 0, catch `execute!` on both ranks and release the reservation in `finally`. Require 2 refusals. With neither reservation require 2 successful returns.

### LEAD U1-2 [Unconfirmed, confidence med] src/tasks/strongstrong/interface.jl:4561
Claim: An output preparation refusal after first-turn refresh may leave cached bindings at their refreshed values.
Mechanism: The first restore covers an exception *during* preflight or refresh (`4567–4570`). The second starts protecting the turn loop only at `4708–4714`. Recipe refusal, artifact opening, observer binding and replay commit fall between them. Tracking wraps the entire executor in restoration (`Tasks.jl:1720–1731`). The outer `_discard_turn_streams!` at `4164` could compensate. Its implementation lies outside this unit.
Repro: `sed -n '/^function _execute_strong_strong_task!/,/^end$/p' "$F" | grep -c 'foreach(_restore_plan!'` gives 2. Use a nonnominal first row and a duplicate named probe that refuses after refresh. Check both cached maps immediately after refusal against their nominal values, then retry with corrected output against fresh tasks. Require 0 stale bindings.

### LEAD U1-3 [Moderate, confidence med] src/tasks/strongstrong/interface.jl:4382
Claim: A rank-zero console write exception during beam 1 loss reporting can strand peers in beam 2 accounting.
Mechanism: `_report_losses` returns off root and calls `println` on root when losses occurred without an artifact (`Tasks.jl:1937–1958`). No vote separates that call from beam 2’s `_global_loss_summary` at `interface.jl:4381`. This concerns a failed console stream, outside ordinary working-output assumptions.
Repro: `sed -n '/^function _report_strong_strong_losses!/,/^end$/p' "$F" | grep -cE '^[[:space:]]+_report_losses\('` gives 1 unguarded call. Inject a root-only throw there for beam 1 under two ranks with `loss_report=true`, no artifact and a programmed beam. Require 2 caught errors and 0 cursor changes. Repeat without injection.

### LEAD U1-4 [Minor, confidence high] src/tasks/turn_buffer.jl:219
Claim: The tracking sibling omits the loss-report participation bit from window agreement.
Mechanism: Only the paired branch appends `task.loss_report`. Tracking skips `_mp_allsum!` when its local option is false (`Tasks.jl:1825–1826,1901–1908,1975–1978`). Divergent static settings violate `multi_process_policy.md:256–258`, so this is a defensive gap outside the paired hypothesis.
Repro: `sed -n '/^function _agree_turn_window!/,/^end$/p' "$B" | grep -c 'task.loss_report'` gives 1. Compare two-rank zero-turn runs with opposite flags. The paired branch should produce 2 refusals before accounting.

**Clean by inspection.** Both entrance checks share one refusal vote. The paired window compares both programs, buffer width, artifact presence and aperture counts even at zero turns. Observer flush and each beam’s loss positions and writer have agreement calls. Final mesh, reference and close outcomes precede publication of either reference, generators and cursor (`interface.jl:4723–4746,4227–4236`). No Julia, MPI, CUDA, contract or numerical runs were assigned. Helper internals and downstream collectives remain for the auditor’s cross-file check.
