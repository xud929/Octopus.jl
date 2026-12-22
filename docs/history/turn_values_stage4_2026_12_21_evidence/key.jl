using Octopus,Test
function framekey(mode)
    x = TurnValue([.0001];name="position")
    line = (SBendSpec(;L=.4,angle=.01,x_pitch=x,misalign_convention=mode),)
    t = TrackingTask(line)
    Octopus._runtime_entries(t)
    key = Octopus._cuda_split_line_key(t)
    Octopus._refresh_plan!(Octopus._turn_plan(t),nothing,0)
    @test isequal(key,Octopus._cuda_split_line_key(t))
    return key
end
@test !isequal(framekey(:madx),framekey(:bmad))
