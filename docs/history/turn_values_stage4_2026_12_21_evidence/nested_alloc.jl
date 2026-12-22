using Profile
include("smoke_base.jl")
function inspect(p)
    O._refresh_plan!(p,nothing,0)
    @show typeof(p.bindings)
    Profile.Allocs.clear()
    Profile.Allocs.@profile sample_rate=1.0 O._refresh_plan!(p,nothing,0)
    for a in Profile.Allocs.fetch().allocs
        println(a.size," ",join([string(x.func,"@",basename(string(x.file)),"#",x.line) for x in a.stacktrace if occursin("Octopus",string(x.file))],",")," type=",a.type)
    end
end
for T in (Float64,)
    t=TrackingTask(placed(T,:nested,true))
    O._runtime_entries(t)
    inspect(O._turn_plan(t))
end
