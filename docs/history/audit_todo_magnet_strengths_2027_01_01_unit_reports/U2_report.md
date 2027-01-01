# U2 · Moving quadrupole and stored skew strength

0201f07bf1e444839cc40dcbbdb5b494

Unix start 1798781574, end 1798781712. Clean clone at `442414bce41ba36edb250eaa6cc06a4ff4754375` before and after. Read all of `src/tasks/turn_placement.jl` and `src/knowledge/Knowledge.jl:3400–3510`, plus the beam and turn-value examples in `docs/public_api.md`. Executed the probe below in Julia 1.12.4 with `julia --startup-file=no --project=. --threads=1`, CPU only.

### LEAD U2-1 [Moderate, confidence high] src/tasks/turn_placement.jl:62

Claim: Changing only how a fixed physical offset is supplied changes whether a `set_param!` skew strength acts on the particle.

Mechanism: `compile_runtime` at `src/knowledge/Knowledge.jl:3436,3472–3476` resolves dynamic nominal values and selects which spec to bind. `_turn_nominal(q)` yielded `ks=(0.,-0.5)` for the moving lens with a numeric `k1s`. With live strength its nominal was `ks=(0.,0.31)`. The moving path reconstructs the body via `ElementSpec{K}(d)` before binding its live fields. The fixed path binds the original spec, which still stores `k1s`.

Repro: Run the following. The fixed numeric alias leaves `px=0`, the fixed live alias raises `ArgumentError` naming `k1s` and “no realiser reading its turn value”, and both moving aliases give `px=0.0004`.

```julia
using Octopus
function run_case(key,moving,live)
    p = CPUThreadsExecutionPolicy(threads=1)
    x = moving ? TurnValue([1e-4];nominal=0.,name="dx") : 1e-4
    k = live ? TurnValue([-0.5];nominal=0.31,name="skew") : -0.5
    q = QuadrupoleSpec(L=0.4,x_offset=x)
    key == :none || set_param!(q,key,key==:ks ? (0.,k) : k)
    b = Beam(1,p,Float64;rng_id=35)
    fields = (:x,:px,:y,:py,:z,:pz)
    for (f,v) in zip(fields,(0.001,0.,-0.002,0.,0.,0.))
        getproperty(b.rep,f)[1] = v
    end
    execute!(TrackingTask((q,);policy=p),b;turns=1)
    vals = map(f->getproperty(b.rep,f)[1],fields)
    @assert all(isfinite,vals)
    vals
end
for moving in (false,true), live in (false,true), key in (:none,:ks,:k1s)
    try
        println((moving,live,key), " ",run_case(key,moving,live))
    catch e
        println((moving,live,key), " ",sprint(showerror,e))
    end
end
```

## Controls and limits

All four `ks` cases and both moving `k1s` cases returned `(0.0010800000076960012, 0.0004, -0.0020360000034632007, -0.00018, -1.924000277633245e-8, 0.0)`. All four no-strength cases and the fixed numeric alias returned the entrance tuple. Every successful output was finite. The probe used one turn and one Float64 particle. Other kinds, normal fields, precision variants, CUDA and suites were outside this independent review.
