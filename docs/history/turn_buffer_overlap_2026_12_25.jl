# Two simultaneous automatic windows. Run from the project root:
# julia --project=. --threads=4 docs/history/turn_buffer_overlap_2026_12_25.jl
using Octopus, Test

function overlap_probe()
    policy = CPUThreadsExecutionPolicy(turn_value_buffer=:auto, threads=1)
    rep() = Phase6DRep(ntuple(_ -> zeros(17), 6)...)
    task(x) = TrackingTask((CorrectorSpec{Float64}(hkick=x),); policy, loss_report=false)
    ready = Channel{Int}(1)
    resume = Channel{Nothing}(1)
    source = TurnValue(n -> begin
        put!(ready, n)
        take!(resume)
        error("end reservation test")
    end; name="holder", nominal=0.)
    first_task = task(source)
    holder = Threads.@spawn begin
        try
            execute!(first_task, rep(); turns=8_388_613)
            error("did not reach stop")
        catch err
            occursin("end reservation test", sprint(showerror,err)) || rethrow()
        end
    end
    bind(ready, holder)
    second_task = task(2.0^-20 * TURN)
    beam = rep()
    function check_window(width)
        audit = with_execution_audit(() -> execute!(second_task, beam; turns=10))
        r = only(r.values for r in execution_receipts(audit) if r.consumer === :turn_values)
        println((; r.requested_turn_value_buffer, r.turn_value_buffer, r.rows, r.fills, r.bytes,
                   reserved=Octopus._TURN_BUFFER_RESERVED[]))
        @test r.requested_turn_value_buffer === :auto && r.turn_value_buffer == r.lookahead == width
        @test r.rows == max(1,width) && r.fills == cld(10,r.rows)
        @test r.bytes == 24 * r.rows
    end
    try
        @test take!(ready) == 0
        @test Octopus._TURN_BUFFER_RESERVED[] == 64*1024^2
        check_window(0)
        @test Octopus._TURN_BUFFER_RESERVED[] == 64*1024^2
    finally
        put!(resume, nothing)
        fetch(holder)
    end
    @test Octopus._TURN_BUFFER_RESERVED[] == 0
    check_window(10)
    @test all(==(sum(0:19)*2.0^-20), beam.px)
    @test Octopus._TURN_BUFFER_RESERVED[] == 0
end

@testset "Two concurrent automatic turn windows" overlap_probe()
