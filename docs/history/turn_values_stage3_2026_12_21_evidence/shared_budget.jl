using Octopus, Test
struct BudgetAction{F} <: Octopus.AbstractBeamAction
    f::F
end
Octopus.apply_action!(a::BudgetAction,ctx::TrackingContext,rep) = (a.f(); nothing)
function simultaneous()
    p = CPUThreadsExecutionPolicy(threads=1,turn_value_buffer=:auto)
    rep() = Octopus._contract_default_initial_rep(16)
    line() = (CorrectorSpec{Float64}(hkick=TURN),)
    bytes(t) = sizeof(Octopus._turn_plan(t).buffer.data)
    n = 8_388_608
    reached = Ref(false)
    stop = BudgetAction(() -> begin
        reached[] = true
        @show bytes(outer) + bytes(inner)
        @test bytes(outer)+bytes(inner) <= 64*1024^2
        error("stop before fill")
    end)
    inner = TrackingTask(line();policy=p,hooks=(stop,),loss_report=false)
    start = BudgetAction(()->execute!(inner,rep();turns=n))
    outer = TrackingTask(line();policy=p,hooks=(start,),loss_report=false)
    err = try execute!(outer,rep();turns=n); "" catch e; sprint(showerror,e) end
    @show err
    @test reached[] || occursin("turn_value_buffer",err)
end
@testset "shared quota" begin
    simultaneous()
end
