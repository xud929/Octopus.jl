using Octopus
O = Octopus
const Raw = ElementSpec{:lumped_radiation}
const opts = (; damping_turns=(4.,5.,6.), emit=(1e-6, 2e-6, 3e-6))
const ctx = TrackingContext(seed=987, turn=2)
const coords = (0.1,0.2,0.3,0.4,0.5,0.6)
function trial(route,ctor,kw,rid)
    reset_rng_id_counter!(70)
    stage = :make
    outcome = try
        s = ctor(;opts...,rng_id=rid,kw...)
        stage = :compile
        w = compile_runtime(s)
        stage = :call
        (w.method, w.rng_id, w(ctx,1,coords...))
    catch e
        (stage, typeof(e), e isa ArgumentError ? e.msg : "")
    end
    println((route,kw,rid,outcome,O._GLOBAL_RNG_ID_COUNTER[],O._rng_id_held_by(71,:lumped_radiation),O._rng_id_held_by(170,:lumped_radiation)))
end
println((VERSION,Threads.nthreads(),supported_tracking_methods(Raw)))
for (route,ctor) in ((:friendly,LumpedRadSpec), (:typed,LumpedRadSpec{Float64}), (:raw,Raw)), rid in (0,170)
    for x in (0, Symplectic6DMap(), Symplectic6DMap, nothing, (m for M in supported_tracking_methods(Raw) for m in (M,M()))...)
        trial(route,ctor,(; tracking_method=x),rid)
    end
    trial(route,ctor,(;),rid)
end
for x in (0, Symplectic6DMap(), Symplectic6DMap, Damping6DMap, nothing)
    s = Raw(;opts...,rng_id=170)
    for route in (:compile, :stored)
        try
            if route === :stored
                params(s)[:tracking_method] = x
            end
            op = route === :compile ? compile_runtime(s,x) : compile_runtime(s)
            println((route, x, op.method))
        catch e
            println((route,x,typeof(e),e isa ArgumentError ? e.msg : ""))
        end
    end
end
