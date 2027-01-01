# U4 · Survey and task binding for 71.6

3f9e840e5b164e0c96f106eb8682a1f1

Unix start 1798784043, end 1798784450. `git status -sb` and `git rev-parse HEAD` showed a clean detached `27c0d20356d9682e59feadc662cc32604487770b` before and after. Read `src/elements/beam_line.jl:898–1020,1321–1415` and `ext/OctopusForwardDiffExt.jl:1–15` in full. Ran CPU probes in package mode with Julia 1.12.4, one thread, ForwardDiff 1.5.1 from an offline scratch environment and `Base.get_extension(Octopus,:OctopusForwardDiffExt) == OctopusForwardDiffExt` by inspection of the loaded module. CUDA hidden. Loading warned about runtime 13.3 versus compiler 13.0.

### LEAD U4-1 [Minor, confidence high] src/elements/beam_line.jl:951

Claim: Both constructors fail the survey even when the length has zero partials.
Mechanism: `_placement_length_value` converts a non-knob `L` directly to `Float64`. The placement reader at line 990 feeds the position walk at 1015, total at 1329 and composite geometry at 1397. The conversion fails for both `Dual(0.125,0.0)` and `Dual(0.125,1.0)`. Extracting the primal unconditionally would erase real geometry sensitivity. With two placements of the same length, the total is `2L` and the second entrance is `L`, with derivatives 2 and 1.
Repro: Run the following with `JULIA_LOAD_PATH="@:$env:@stdlib" julia --startup-file=no --threads=1 --project=. probe.jl`, where `$env` contains ForwardDiff. Each of the four operations raises `MethodError` for `Float64` at line 951 on both dual cases for each kind.

```julia
using Octopus, ForwardDiff
d = ForwardDiff.Dual(0.013, 1.0)
for C in (ThinRFCavitySpec, ThinAcceleratingCavitySpec)
    for (s,L,override) in ((0.013,0.125,false), (d,0.125,false),
        (0.013,ForwardDiff.Dual(0.125,1.0),false), (d,0.125,true))
        a = C(4e8; strength=s, phase=0.4, gamma0=4.0, L)
        @show Octopus.getparam(a,:L)
        pair, single = BeamLine("pair",a,a), BeamLine("ring",a)
        if override
            for e in (pair[1], pair[2], single[1])
                e.L = 0.125
            end
        end
        T = promote_type(typeof(s),typeof(L))
        rep = Phase6DRep(T[0],T[0],T[0],T[0],T[0.02],T[0.015])
        task = TrackingTask(single)
        for f in (() -> Octopus.total_length(pair), () -> Octopus.s_positions(pair),
                  () -> nameof(typeof(compile_runtime(pair))),
                  () -> (execute!(task,rep; turns=1); (rep.pz[1],task.next_turn[])))
            try
                @show f()
            catch err
                @show typeof(err) first(stacktrace(catch_backtrace()))
            end
        end
    end
end
```

**Measured controls.** Plain and placement-override pairs gave `0.25`, `[0.0,0.125]` and `CompositeLine` for both kinds. Single placements tracked to `next_turn[] == 1`. Plain RF and accelerating `pz` were `0.022282179629190966` and `0.013736136845717143`. Overriding just the placement length preserved these primals exactly and yielded strength derivatives `0.5600472138280133` and `−0.09595663106482497`, respectively.

### LEAD U4-2 [Minor, confidence high] src/tasks/Tasks.jl:1511

Claim: A separate conversion failure remains on the explicit `Beam` task route after overriding the passive length.
Mechanism: The first failing frame moved to `_strong_beam_factors` with `MethodError` for `Float64`. This is a measured cross-file lead outside the assigned source region.
Repro: In the one-turn probe, replace the second argument of `execute!` with `Beam(rep,CPUThreadsExecutionPolicy(); reference=ReferenceParticle(charge=1,mc2=1e9,E0=4e9))`. Both override cases fail there. Both plain controls return the same `pz` as above.

**Limits.** No suite, GPU or MPI work by assignment. Static phase only. No inspection of task internals, extension rule definitions or independent validation of the kick derivative. No repository changes.
