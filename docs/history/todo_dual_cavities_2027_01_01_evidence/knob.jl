# Exercise the resolved-knob branch using a fixed dual, then seed L.
using Octopus, ForwardDiff
let D = typeof(ForwardDiff.Dual(0.0,0.0))
    ref = @knob arc_test.length::D
    try
        for ctor in (ThinRFCavitySpec,ThinAcceleratingCavitySpec)
            spec = ctor(394e6; strength=0.01, gamma0=3., L=ref)
            line = BeamLine("R",spec,MarkerSpec())
            for seed in (0.0,1.0,0.0)
                value = ForwardDiff.Dual(0.375,seed)
                set_knob!(ref,value)
                @assert knob_value(ref) === value
                op = compile_runtime(spec)
                @assert op.L === value
                if iszero(seed)
                    @assert Octopus.total_length(line) === Octopus._runtime_arc_length(op) === 0.375
                    @assert s_positions(line) == [0.0,0.375]
                else
                    try
                        Octopus.total_length(line)
                        error("differentiated knob length accepted")
                    catch e
                        @assert e isa ArgumentError && occursin("survey requires a fixed L",e.msg)
                    end
                end
                println(ctor," L=",knob_value(ref), " survey=", iszero(seed) ? "0.375" : "refused")
            end
        end
    finally
        reset_knobs!()
    end
end
flush(stdout)
