# Hold the argument through a dynamic cell as the device piece builder
# does. Check the real conversion even on CI, with a line requiring no
# device allocation. The bound allows two KiB per small entry for an
# indexed walk, but excludes one copy of the whole line per operation.
Base.@nospecializeinfer function _segment_conversion_cost(f::F, @nospecialize(ops::Tuple)) where F
    Base.@noinline
    out = Ref{Any}(nothing)
    measure() = (out[] = f(ops); nothing)
    measure()
    bytes = least_allocated(measure)
    return out[], bytes
end

@testset "Device argument conversion preserves live entries with linear storage" begin
    O = Octopus
    for (T,n) in ((Float32,31),(Float32,40),(Float32,130),(Float64,300))
        task = TrackingTask(_tv_chain(T,n,TurnProgram([0.1,0.2]));loss_report=false)
        ops = O._physics_line(O._runtime_entries(task))
        converted,bytes = _segment_conversion_cost(O._convert_segment,ops)
        expected,raw = _segment_conversion_cost(O.CUDA.cudaconvert,ops)
        @test isbits(converted) && converted === expected
        # The short tuple already has a cheap direct conversion. Allow
        # one small fixed box but no extra copy of its entire payload.
        @test bytes <= (n == 31 ? raw + 256 : 2048n)
    end
end
