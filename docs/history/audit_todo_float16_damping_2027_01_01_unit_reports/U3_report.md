# U3 — Float16 damping and the removed `sigma` keyword

6d9ee1721aaa4e02aec3d40774011c0e

Unix start `1798818557`, end `1798818744`. Base `0006bb706e02de0d6200929845b9d810fbcfcc32`.

**Coverage.** U3 read `src/elements/radiation.jl:1–264` line by line and compared the constructor and removal diagnostics against their docstring. Read `AGENTS.md` and `docs/comprehensive_audit.md` in full, consulted the audit history index and the 2026-10-18 audit’s scope, totals and queue. Executed constructor probes with Julia 1.12.4 on `sapphirerapids`, one Julia thread, one BLAS thread and CUDA hidden. The worktree remained clean.

**Clean result.** The hypothesis of conflation at construction did not reproduce. At lines 94–102, 141–215 and 224–255, typed Float16 damping accepted integer and Float16 turns with either the default method or `Damping6DMap()`. The stored spec had `is_damping=true` and omitted `emit`, `is_excitation` and `sigma`. An all-zero emittance was preserved as three Float16 zeros. Explicitly disabled excitation also preserved a supplied positive emittance. The untyped `sigma` plus `emit` control raised `ArgumentError` naming `sigma`. A misspelled `emmit` triggered the descriptive-metadata warning.

The following replay printed `(1, 2, 3, 12, 0)` in a fresh process. The first three values are assigned IDs, followed by the number of named refusals and the number of automatic IDs consumed across those refusals. All comparisons were exact.

```bash
CUDA_VISIBLE_DEVICES='' OPENBLAS_NUM_THREADS=1 JULIA_NUM_THREADS=1 julia --project=. --startup-file=no --threads=1 - <<'JULIA'
using Octopus
d = (10,20,30)
f(; kw...) = LumpedRadSpec{Float16}(damping_turns=d; kw...).params
a = f()
b = f(tracking_method=Damping6DMap())
c = f(emit=(0,0,0))
@assert all(p -> p[:numeric_type] === Float16 && p[:damping_turns] === Float16.(d) &&
                 p[:is_damping] && all(k -> !haskey(p,k), (:emit,:is_excitation,:sigma)), (a,b))
@assert c[:emit] === Float16.((0,0,0))
invalid = ((sigma=nothing,), (sigma=(-1,-1,-1),), (sigma=d,), (sigma=d,emit=d),
           (is_excitation=true,), (is_excitation=1,), (emit=(1,2),),
           ((emit=(1,x,3),) for x in (-1,true,NaN16,Inf16,65536))...)
refused = count(invalid) do kw
    try
        f(;kw...)
        false
    catch err
        err isa ArgumentError && occursin(string(first(keys(kw))), sprint(showerror,err))
    end
end
println((Int(a[:rng_id]), Int(b[:rng_id]), Int(c[:rng_id]), refused,
         Int(f()[:rng_id]-c[:rng_id])-1))
JULIA
```

The following leads are outside the primary hypothesis. Run the Julia expressions after `using Octopus` in the same environment.

### LEAD U3-1 [Minor, confidence med] src/elements/radiation.jl:62

Claim: The docstring describes `numeric_type` storage too broadly for callers inspecting an untyped spec.

Mechanism: The untyped constructor applies `_floor_form` at line 100. The returned dictionary omits the key even though the tuples reflect the promoted precision. The explicit typed constructor retains the key.

Repro: `d=(10,20,30); println([(haskey(p,:numeric_type),eltype(p[:damping_turns])) for p in (LumpedRadSpec(damping_turns=d).params,LumpedRadSpec{Float64}(damping_turns=d).params)])` printed `Tuple{Bool, DataType}[(0, Float64), (1, Float64)]`.

### LEAD U3-2 [Minor, confidence high] src/elements/radiation.jl:83

Claim: The statement that every keyword is checked before stream assignment overstates constructor validation for `tracking_method`.

Mechanism: The constructor assigns the ID at lines 196–197 and passes `tracking_method` through at line 210. An integer method is stored and the construction consumes an automatic ID. Whether validation is deliberately deferred to compilation remains unchecked.

Repro: `d=(10,20,30); f(;kw...)=LumpedRadSpec{Float16}(damping_turns=d;kw...).params; a=f(); p=f(tracking_method=0); b=f(); println((p[:tracking_method],Int(b[:rng_id]-a[:rng_id])-1))` gives `(0, 1)`.

### LEAD U3-3 [Minor, confidence high] src/elements/radiation.jl:139

Claim: For extreme finite inputs, the raw `sigma` removal diagnostic can suggest infinite or zero emittances where finite positive emittances are representable.

Mechanism: The hint squares each Float64 size before dividing by beta. The intermediate square can overflow or underflow. Choosing `sigma == beta > 0` makes the exact answer equal to the input.

Repro: `s=(1e160,1e-200,3.0); try ElementSpec{:lumped_radiation}(damping_turns=(10,20,30),sigma=s,beta=s) catch err println(last(split(sprint(showerror,err),"here: "))) end; println(Float64.(BigFloat.(s).^2 ./ BigFloat.(s)))` printed `emit = (Inf, 0.0, 3.0)` and `(1.0e160, 1.0e-200, 3.0)`.

**Unchecked.** Runtime compilation, tracking, stochastic draws, beam matching, placement and snapshot paths, GPU execution, suite lanes and contracts were outside this read-only constructor assignment. The observed ID gaps measure automatic allocation only. No tracking equation or equilibrium distribution was verified.
