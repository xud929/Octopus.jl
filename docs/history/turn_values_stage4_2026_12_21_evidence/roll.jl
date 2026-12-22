using Octopus,Test
function check(T)
    q=pi/2
    g(t)=BeamLine("G",BeamLine("C",SBendSpec{T}(L=1.,angle=.5);numeric_type=T,ref_tilt=t);x_offset=.001,misalign_convention=:madx)
    a=compile_runtime(g(TurnValue([q];nominal=q,name="r")))
    b=compile_runtime(g(q))
    @test a.inner.inner.oout === b.oout
    t=TrackingTask((g(TurnValue([q];name="roll")),))
    op=only(Octopus._physics_line(Octopus._runtime_entries(t)))
    Octopus._refresh_plan!(Octopus._turn_plan(t),nothing,0)
    @test Octopus._update(op,TrackingContext()).inner.inner.oout === b.oout
end
@testset "Design roll on a typed assembly" begin
    check(Float32)
    check(Float64)
end
