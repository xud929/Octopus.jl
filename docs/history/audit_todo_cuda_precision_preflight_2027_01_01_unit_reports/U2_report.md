# U2 · Task precision and strong-beam dispatch

9c4c935efa1942efbd2837ea14165abd

Task 68.4 at `59c5f2f72a376f662d0cea48421b5bb5d8bdd0df`. Unix start 1798814310, end 1798814458 from `date +%s`. `git rev-parse HEAD` and `git status --porcelain` showed the same clean revision at both boundaries.

## Scope and provenance

I read `src/tasks/Tasks.jl:2850–2909`, `src/track/Track.jl:138–262` and `src/track/strong_beam_track.jl:567–752` line by line. I traced the host calls in `src/track/phase6d_track.jl:27–39,982–1048,1289–1343` and `src/track/strong_beam_track.jl:276–280`. I compared the rules with `docs/public_api.md:1557–1570`, the task probes in `test/suite/elements_tracking.jl:4075–4168,4218–4285`, the cavity checks in `test/suite/turn_modulation.jl:1985–2068` and the marker contract note in `src/contracts/Contracts.jl:5716`.

I used `rg -n '_check_beam_eltype|_required_beam_eltype|_beam_eltype_remedy' src test/suite`, `nl -ba` and `sed -n` for source inspection. I ran the following host probes with `CUDA_VISIBLE_DEVICES="" JULIA_NUM_THREADS=1 OPENBLAS_NUM_THREADS=1 JULIA_NUM_PRECOMPILE_TASKS=1 julia --startup-file=no --threads=1 --project=. -e '<probe>'` in an isolated clone with a private first depot. Julia reported 1.12.4, one thread and an empty visible-device setting. The probes exited zero. The resolved CUDA methods used empty **host** arrays to test dispatch before any device operation. I did not run a suite, GPU workload or kernel compilation under the read-only assignment.

### LEAD U2-1 [moderate, confidence high] src/track/strong_beam_track.jl:631

Claim: Both resolved CUDA call forms zero stored luminosity for a mismatched empty beam despite the task precision walk refusing it.

Mechanism: The direct four-argument methods at lines 629–639 and 665–675 enter `_empty_strong_beam!` before checking either type. The context path reaches `src/track/phase6d_track.jl:982–983`, which returns from preflight for zero particles, and dispatches the lifted strong beam to the direct method. The public keyword path supplies a context at line 36. A guard only in the specialized methods would run after the generic preflight has already selected kernels for a nonempty beam.

Repro: Run this host probe. Both Float32 cases report an `ArgumentError` from the task helper naming the runtime kind and both types. All four Float32 resolved calls instead change `7` to `0.0`. The four matched Float64 calls also change `7` to `0.0`, with no helper refusal.

```julia
using Octopus
const O = Octopus
p = O.ResolvedCUDAExecutionPolicy(0, 256, :auto)
for k in (:thin_strong_beam, :gaussian_strong_beam), T in (Float32, Float64)
    op = compile_runtime(example_spec(ElementSpec{k}))
    r = Phase6DRep(ntuple(i -> T[], 6)...)
    @show k T O._required_beam_eltype(op)
    try
        O._check_beam_eltype((op,), T)
    catch e
        @show e
    end
    for args in ((), (O.TrackingContext(),))
        op.last_luminosity = 7
        track!(r, op, 1, p, args...)
        @show op.last_luminosity
    end
end
```

### LEAD U2-2 [moderate, confidence high] src/tasks/Tasks.jl:2892

Claim: A BigFloat alignment or design roll on a line of Float64 magnets reports a BigFloat beam requirement while the task accepts Float64 coordinates.

Mechanism: The frame methods in `src/elements/misalignment.jl:314–317` and `src/elements/ref_tilt.jl:74–77` promote the member and frame types. The task walk recurses directly into `inner` and checks the member only. The test at `test/suite/elements_tracking.jl:9861–9900` exercises the scalar map derivative. The lattice test at `test/suite/lattice_machine.jl:2016–2042` exercises a separate lattice constructor. Neither is the task call below.

Repro: Execute the following CPU probe. For both BigFloat frames the reported requirement is BigFloat, the Float64 helper and task pass, and `_check_beam_eltype(op, BigFloat)` refuses the Float64 `LatticeMagnet`. Ordinary offsets give the expected Float64 requirement and pass. Final `px` values for ordinary and BigFloat offsets were `0.0002521357285428464` and `0.00025213572854284645`. The roll produced `0.00018397257200692833` and `0.00018397257200692823`. These are observations of admission and storage, with no accuracy criterion.

```julia
using Octopus
for value in (1e-4, big"1e-4"), kw in (:x_offset, :ref_tilt)
    s = BeamLine("G", QuadrupoleSpec(L=0.4, k1=1.7); kw => value)
    op = compile_runtime(s)
    @show kw typeof(value) Octopus._required_beam_eltype(op)
    Octopus._check_beam_eltype(op, Float64)
    try
        Octopus._check_beam_eltype(op, BigFloat)
    catch e
        @show e
    end
    r = Phase6DRep(ntuple(i -> [0.001], 6)...)
    execute!(TrackingTask((s,)), r; turns=1)
    @show r.px[1]
end
```

## Controls and limits

The registry examples for both strong-beam types reported Float64 and the task helper distinguished Float32 from Float64 in both cases. The tuple walk descends through `CompositeLine.ops`, so an aggregate `nothing` for mixed members cannot by itself exempt a member (`src/tasks/Tasks.jl:2885–2895`, `src/elements/beam_line.jl:1253–1280`). The generated tuple walker switches to a bounded traversal for long host inputs (`src/elements/turn_modulated.jl:135–149`). These last two checks were by inspection. I did not assess device behavior for widened frames or alter the accepted scalar differentiation behavior.
