# U3 — Gate worker count and accounting

Read-only, line-by-line review of `test/runtests.jl:1–518`, `test/suite/common.jl:80–126`, `test/suite/core.jl:1775–1875`, `docs/design/testing_lanes.md:293–365` and the changed guide text in `docs/guides/development_workflow.md:63`. Compared with `git diff b85044ca`. No Julia, tests, or writes.

**Clean for restricted affinity.** `common.jl:89,104–115` uses the same libuv CPU count for parent and subprocess limits. The parent retains the previous memory, timing and minimum bounds. With four available CPUs and four threads the CPU term is zero and the floor gives one worker. `runtests.jl:307–308,342–350,362` uses one calculation for the printed count and scheduler slots. An explicit count bypasses it and `parallel=off` uses sequential inclusion. CPU availability does not enter shard selection, layout checks, expected units, or the worker/file equality assertion (`:213–229,252–284,388–403,439–460`). `core.jl:1851–1869` probes the live CPU term, three synthetic limits and shard coverage for 1–8 shards on both device columns.

### LEAD U3-1 [Minor, confidence high] test/runtests.jl:347
Claim: The pre-existing banner prints a zero-over-zero timing ratio for all-zero selected timings.
Mechanism: `common.jl:107` falls back to `max(length(m), 1)` when the longest time is zero, while the banner always describes division by the longest time.
Repro: `grep -n -e 'critical=longest' -e 't.longest' test/suite/common.jl test/runtests.jl` returns two lines. For two zero-minute files the timing bound is 2 and the banner describes `⌈0.0 ÷ 0.0⌉ = 2`.

### LEAD U3-2 [Unconfirmed, confidence med] test/runtests.jl:402
Claim: Outside the affinity change, diagnostic shards may be indistinguishable from gate shards at the join.
Mechanism: The parser allows `keep_going=true` with `shard=`. The parent forwards the flag to the worker but supplies no explicit diagnostic flag to the shard report writer. Whether the report or join detects it indirectly is unchecked.
Repro: `grep -nE '(_KEEP_GOING && push!\(args|pw_write_shard_report\(|parent_facts, results\)|_SHARD === nothing \|\| \(_PARALLEL)' test/runtests.jl` returns four lines, including one worker flag and zero explicit diagnostic arguments to the report writer.

Unchecked by assignment were runtime affinity, actual banners, the scheduler and report writer internals, the join implementation, and CI execution. Neither lead implicates the restricted CPU calculation.

## Follow-up

Source review only. The zero-timing fallback now prints its actual file limit (`runtests.jl:345–349`). Diagnostic reports carry `diagnostic-full`, which the join rejects (`runtests.jl:405–406`, `parallel_driver.jl:1051,1116`, `core.jl:1907`). Both `:def` and `:method` stay outside testset accounting (`parallel_driver.jl:309,771–773`). The four callable forms in `large_lattice_execution.jl:563–570` resolve to `Probe`, and both consumers include the method when selecting `Probe`.

### LEAD U3-3 [Minor, confidence high] test/move_testsets.jl:102
Claim: Selecting an unrelated helper can also move a callable method while leaving its receiver type behind.
Mechanism: The new `:method` classification enters a mover rule based on every symbol in the expression. A reference to a helper in the body satisfies that rule even when the receiver is a different type. The extracted runner follows dependencies transitively, but the mover does not.
Repro: `julia -e 'include("test/suite_structure.jl"); u=suite_units("struct Probe end\nhelper(x)=x\n(m::Probe)(x)=helper(x)\n"); println(findall(v -> (v.kind === :def && "helper" in unit_names(v)) || (v.kind === :method && :helper in unit_symbols(v)), u))'` should print `[2, 3]`, leaving `Probe` in unit 1. No execution or writes by U3.
