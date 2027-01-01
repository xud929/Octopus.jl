# U2 · Raw radiation specifications and explicit compilation

99475bf496154e0795e9d7adb7142382

Work started at Unix 1798829005 and ended at 1798829120. The detached clone was clean before and after the review at `ce3a242c3f84a60eac04275ec0295ee3c4408cec`. I read `src/knowledge/Knowledge.jl` lines 65–114, 245–282 and 3331–3460 and all of `src/knowledge/Methods.jl`. I executed the probes below with Julia 1.12.4, one Julia thread, one OpenBLAS thread, CUDA hidden and a private first depot.

### LEAD U2-1 [Moderate, confidence high] src/knowledge/Knowledge.jl:102
Claim: Both raw construction forms claim explicit stream 21 for an invalid integer or unsupported map before the default compile fails.
Mechanism: `_claim_spec_stream!` checks the ID and consumer class at lines 264–273 without checking the method. The integer fails at `_tracking_method_object` on line 3348. The unsupported type and instance both answer `Symplectic6DMap()` from `tracking_method`, contrary to the query guarantee at lines 3333–3338, then fail the runtime lookup at line 3441. An explicit supported override bypasses the stored selection.
Repro: Run the Julia block below with `julia --startup-file=no --project=. -`. All six invalid explicit-ID combinations return a spec with counter 0, ID 1 unheld and ID 21 held by radiation. Default compilation gives six `MethodError`s. Explicit damping compiles all six with ID 21.

```julia
using Octopus
R = ElementSpec{:lumped_radiation}
ms = supported_tracking_methods(R)
args = (;damping_turns=(10.,10.,10.), emit=(1e-6,1e-6,1e-6))
bad = (0,Symplectic6DMap,Symplectic6DMap())
state() = (Octopus._GLOBAL_RNG_ID_COUNTER[], Octopus._rng_id_held(1),
           Octopus._rng_id_held_by(21,:lumped_radiation))
function seen(f)
    try
        f()
    catch e
        e isa MethodError && return e.f
        e isa ArgumentError && occursin("rng_id",e.msg) && return :rng_id
        rethrow()
    end
end
snapshot(x) = (typeof(x.method), Int(x.rng_id), x.is_damping, x.is_excitation)
for dict in (false,true), id in (missing,0,21), m in (missing,nothing,bad...,ms...,map(M->M(),ms)...)
    Octopus.reset_rng_id_counter!(0)
    d = merge(args, ismissing(id) ? (;) : (;rng_id=id), ismissing(m) ? (;) : (;tracking_method=m))
    s = dict ? R(Dict{Symbol,Any}(pairs(d))) : R(;d...)
    start = state()
    @assert start == (0,false,id===21)
    q = seen(()->typeof(tracking_method(s)))
    c = seen(()->snapshot(compile_runtime(s)))
    o = seen(()->snapshot(compile_runtime(s,Damping6DMap)))
    @assert start == state()
    @assert o == (id===21 ? (Damping6DMap,21,true,false) : :rng_id)
    if m === 0
        @assert q === c === Octopus._tracking_method_object
    elseif m === Symplectic6DMap || m === Symplectic6DMap()
        @assert q === Symplectic6DMap && c === compile_runtime
    else
        M = ismissing(m) || isnothing(m) ? Radiation6DMap : m isa Type ? m : typeof(m)
        @assert q === M && c == (id===21 ? (M,21,M!==Diffusion6DMap,M!==Damping6DMap) : :rng_id)
    end
end
Octopus.reset_rng_id_counter!(0)
s = R(;args...,rng_id=21)
for m in (nothing,bad...,ms...,map(M->M(),ms)...)
    println(m, " => ",seen(()->snapshot(compile_runtime(s,m))))
    @assert state() == (0,false,true)
end
println("66 raw, 10 explicit")
```

## Controls and limits

The probe exited zero and printed `66 raw, 10 explicit`. Omission and stored `nothing` selected `Radiation6DMap()`. All three supported types and instances preserved the explicit stream. With positive emittances, the damping and excitation flags were `(true,true)` for radiation, `(true,false)` for damping and `(false,true)` for diffusion. Raw absent and zero streams stayed unclaimed, and valid methods reached the named `rng_id` refusal.

On an already valid spec, explicit `nothing` and `0` gave `MethodError` at `_tracking_method_object`. Explicit `Symplectic6DMap` and its instance gave `MethodError` at `compile_runtime`. All six valid overrides compiled. No override changed the measured registry state. An explicit `nothing` argument and stored `nothing` therefore have different baseline semantics.

The assignment excluded friendly constructors, setter implementations, live tracking, the suite and device execution. I made no repository edits.
