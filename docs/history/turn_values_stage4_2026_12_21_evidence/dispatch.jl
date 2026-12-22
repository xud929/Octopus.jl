include("smoke_base.jl")
function costs(p)
    t=()
    for i in 1:100
        O._refresh_plan!(p,nothing,0)
    end
    nothing
end
function probe(p,bindings)
    q=O.TurnValuePlan(p.row,p.buffer,p.program,bindings,p.columns,p.links,p.fills,p.host_ns)
    costs(q)
    println(string(eltype(bindings))[1:min(end,60)]," bytes ", minimum(@allocated(costs(q)) for _ in 1:6))
end
for T in (Float32,Float64)
    t=TrackingTask(placed(T,:nested,true))
    O._runtime_entries(t)
    p=O._turn_plan(t)
    println(T)
    for b in (p.bindings, O._TurnBinding[p.bindings...], Any[p.bindings...], Tuple(p.bindings))
        probe(p,b)
    end
end
