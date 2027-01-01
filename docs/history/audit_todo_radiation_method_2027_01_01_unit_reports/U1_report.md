# U1 · Radiation constructor and stream assignment

8092a07d49074698b08e64d7e471d071

Start 1798828977
End 1798829082

Read every line of `src/elements/radiation.jl:1–212,468–512,679–709` at `ce3a242c3f84a60eac04275ec0295ee3c4408cec`. Verified the revision with `git rev-parse HEAD` and an empty `git status --porcelain` before and after. Ran isolated CPU probes on Julia 1.12.4 with one Julia thread, one OpenBLAS thread, a private first depot and CUDA hidden.

### LEAD U1-1 [Moderate, confidence high] src/elements/radiation.jl:192

Claim: The friendly constructors assigned or claimed a stream in all 16 invalid-method cases, and compilation later failed with `MethodError`.
Mechanism: Lines 169–191 validate flags, size, tuple conversions and type conflicts. Lines 192–193 claim the stream before line 206 stores the unchecked selector. The unsupported-map refusal at lines 502–510 is unreachable through the observed failed `compile_runtime` calls.
Repro: Run the first command below. For each constructor and each invalid selector, automatic ID 1 was held and the next ID was 2. Explicit ID 91 was held and the next automatic ID was 1. All 16 rows printed `(:compile, MethodError)`.

```sh
julia --startup-file=no --project=. - <<'JL'
using Octopus
O = Octopus
println((VERSION,Threads.nthreads()))
for C in (LumpedRadSpec, LumpedRadSpec{Float32}), id in (0,91)
    for kw in ((;), (;tracking_method=nothing),
               ((;tracking_method=m) for m in (0, Symplectic6DMap, Symplectic6DMap(),
                    AbstractTrackingMethod, Radiation6DMap, Radiation6DMap(),
                    Damping6DMap, Damping6DMap(), Diffusion6DMap, Diffusion6DMap()))...,
               (;is_damping=0), (;emit=(-1,1,1)))
        O.reset_rng_id_counter!(0)
        k = id==0 ? 1 : id
        held() = O._rng_id_held_by(k,:lumped_radiation)
        @assert !held()
        s = try
            C(;damping_turns=(10,20,30),emit=(1,1,1),rng_id=id,kw...)
        catch e
            e
        end
        h = held()
        out = if s isa Exception
            (:construct,typeof(s))
        else
            try
                b = compile_runtime(s)
                (typeof(b.method),b.is_damping,b.is_excitation,Int(b.rng_id))
            catch e
                (:compile,typeof(e))
            end
        end
        println((C,id,kw,h,out,Int(O.next_rng_id!())))
    end
end
JL
```

The second probe distinguished the failing callees for `numeric_type=Float64` and tested the component helper directly.

```sh
julia --startup-file=no --project=. - <<'JL'
using Octopus
for m in (0,Symplectic6DMap,Symplectic6DMap(),AbstractTrackingMethod,nothing)
    Octopus.reset_rng_id_counter!(0)
    s = LumpedRadSpec(;damping_turns=(10,20,30),tracking_method=m,numeric_type=Float64)
    err = try
        typeof(compile_runtime(s).method)
    catch e
        e isa MethodError ? e.f : typeof(e)
    end
    println((m,err,Int(Octopus._GLOBAL_RNG_ID_COUNTER[]),Octopus._rng_id_held_by(1,:lumped_radiation)))
end
try
    Octopus._lumped_rad_effective_components(Symplectic6DMap(),true,true)
catch e
    println(typeof(e))
end
JL
```

The four failing callees in order were `_tracking_method_object`, `compile_runtime`, `compile_runtime`, and `AbstractTrackingMethod`. All four left counter 1 and holder `true`. The direct helper threw `ArgumentError`.

## Controls and limits

All 32 valid cases in the first command compiled and retained their IDs. Omission and explicit `nothing` both selected `Radiation6DMap`. The types and instances declared at line 687 gave damping and excitation flags `(true,true)`, `(true,false)` and `(false,true)` in declaration order, matching lines 504–506. All eight invalid flag and negative emittance controls threw `ArgumentError` during construction, left the queried ID unheld and returned 1 on the next automatic request.

Raw specs and generic dispatch internals were outside this reading unit. No suite, GPU, tracking calculation or modified build ran here.
