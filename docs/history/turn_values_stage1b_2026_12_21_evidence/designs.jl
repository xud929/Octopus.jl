# Isolate the host work of a cold design, distinct from repeated holding.
# First calls outside @allocated warm each method. Compare active fields to
# direct numeric construction only after taking the measurement.
using Octopus
const O = Octopus
function measure(T, model)
    build(q) = SBendSpec{T}(; L=0.21, h=0.10, b0=q, nst=3, integrator_order=4, bend_model=model)
    values = collect(range(0.100001,0.100033,length=33))
    task = TrackingTask((build(TurnValue(values;name="dipole",nominal=0.1)),);loss_report=false)
    O._runtime_entries(task)
    p=O._turn_plan(task)
    O._turn_window!(p,0,length(values))
    O._refresh_plan!(p,nothing,0)
    probe(p,n) = (@allocated O._refresh_plan!(p,nothing,n))
    probe(p,0)
    fresh = Int[]
    repeat = Int[]
    for n in 1:32
        push!(fresh,probe(p,n))
        op=O._turn_numeric(only(p.bindings).cell.value)
        push!(repeat,minimum(probe(p,n) for _ in 1:5))
        @assert op === compile_runtime(build(values[n+1]))
    end
    println((T,model,fresh,repeat))
end
for T in (Float32,Float64), model in (:exact,:drift_kick)
    measure(T,model)
end
