using Octopus,Profile
O=Octopus
function trial(T)
    v = TurnProgram([.002];name="angle")
    lens=ThinQuadrupoleSpec{T}(k1l=.0001,x_offset=v*.01,tilt=v,ref_tilt=-v)
    task=TrackingTask((lens,))
    O._runtime_entries(task)
    p=O._turn_plan(task)
    O._refresh_plan!(p,nothing,0)
    measure(p,only(p.bindings))
end
function measure(p,b)
    step()=O._refresh_binding!(b,nothing)
    step()
    @show typeof(b) (@allocated step())
    Profile.Allocs.clear()
    Profile.Allocs.@profile sample_rate=1.0 step()
    for a in Profile.Allocs.fetch().allocs
        println(a.size," bytes type=",a.type, ": ", join([string(x.func,"@",basename(string(x.file)),"#",x.line) for x in a.stacktrace if occursin("placement",string(x.file)) || occursin("misalignment",string(x.file)) || occursin("turn_plan",string(x.file))],","))
    end
end
trial(Float64)
