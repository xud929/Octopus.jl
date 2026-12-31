d9b8f3d46ea54555ba484f285e3c3d29

## U7 — generator declarations and aliases, task 71.8

Unix start 1798678055, end 1798678083. Clean `43fc9b6b0dcd58b15ee12134a524c61d09d6af65` at both checks.

Read `src/knobs/turn_values.jl` lines 1–180 and `src/knobs/turn_generators.jl` lines 1–214 in full. Compared with design D1–D2, public API “Generators and buffering” and archived U3-6. Read `AGENTS.md`, `docs/HANDOFF.md`, `docs/comprehensive_audit.md` and the October 18 audit’s scope and queue. Source review only.

### LEAD U7-1 [Minor, confidence high] src/knobs/turn_values.jl:131
Claim: Copying a graph containing a generator declaration and its bare source can split one owner into two, explaining the cache-dependent refusal in U3-6.
Mechanism: `deepcopy_internal(::TurnSource, ::IdDict)` returns the original wrapper unconditionally. Bare `_TurnIterator`, `_RandomWalk` and `_OrnsteinUhlenbeck` carry a mutable `owner` reference at `turn_generators.jl:10,20,30`. Ordinary recursive copying can duplicate that reference while preserving aliases among the bare copies. Recompilation from the copied wrapper then encounters the original owner. D1 requires declaration identity through spec copies and D2 requires a single consumer.
Repro: `julia --project=. -e 'using Octopus; w=RandomWalk(1e-6; rng_id=41); a=TurnValue(w; name="alias", nominal=2); x,y,p,q=deepcopy((w,a,w.source,a.source)); println(Int.((x.source.owner===y.source.owner,p.owner===q.owner,x.source.owner===p.owner)))'` predicts `(1, 1, 0)`. Repeat with the bare pair first and with `OrnsteinUhlenbeck(1e-6,40; rng_id=42)`. For a task probe use `TurnValue((i/1024 for i in 1:12); name="steps", nominal=0)` directly and delayed two turns. Copy after three turns, advance each two turns, invalidate both compiled lines and retry in both orders. A successful turn 5 must give `6/1024` and `4/1024` respectively. Record any refusal, owner identities and unchanged cursor on refusal.

**Clean by inspection.** Both stochastic relabel methods preserve the exact `s.owner`, starting state and stream parameters at `turn_generators.jl:134–147`. Both generator key methods exclude ownership at lines 50–52. `_base_turn_source` unwraps a delayed declaration before `_require_addressable` tests generator status at `turn_values.jl:51–52` and `turn_generators.jl:35–40`.

**Unchecked.** Task caching, state commits and recompilation are outside this unit. No Julia, GPU, suite or runtime probes were authorized for this read-only review. The predicted outputs await coordinator verification.
