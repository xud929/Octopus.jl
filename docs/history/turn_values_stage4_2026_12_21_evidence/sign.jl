using Octopus, Test
function plan(x)
    c=ThinCrabCavitySpec{1}(394e6;strengthX=(1e-4,),phase=(x,),x_offset=x*1e-4)
    t=TrackingTask((c,))
    Octopus._runtime_entries(t)
    p=Octopus._turn_plan(t)
    Octopus._refresh_plan!(p,nothing,2)
    return p.row.values
end
a,b = map(x -> plan(TurnValue([0.,0.1,x];name="turn")), (.2,-.2))
@show a b
@test a != b
@test Octopus._turn_digest(a,length(a)) != Octopus._turn_digest(b,length(b))
