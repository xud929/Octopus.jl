# CPU negative control. Use the unmodified replay helper from the suite.
# A deliberate defect confined to this process uses each line entrance
# at every collision, including downstream of the accelerated station.
using Octopus, Test, LinearAlgebra
@show pathof(Octopus)
file = abspath("test/suite/strong_strong.jl")
helper = only(ex for ex in Meta.parseall(read(file,String)).args if
    ex isa Expr && ex.head === :function && ex.args[1] isa Expr &&
    ex.args[1].args[1] === :_paired_replay)
Core.eval(Main,helper)
@knob tv7local.p = TurnProgram([2.5e9,2.6e9,2.7e9])
@knob tv7local.e = TurnProgram([3.5e9,3.45e9,3.4e9])
@knob tv7local.steps1 = TurnProgram([2.5e9,2.54e9,2.6e9,2.64e9,2.7e9])
@knob tv7local.steps2 = TurnProgram([3.5e9,3.48e9,3.45e9,3.43e9,3.4e9])
if only(ARGS)=="inject"
    @eval Octopus begin
        function _local_collision_energy(blocks,plan,ref,beam,j,turn)
            return _reference_at(ref,blocks.turn_plan.program,turn).E0
        end
    end
end
@testset "Station scale control" begin
    sl = LongitudinalSlicing(nslices=2,method=:normal_quantile)
    _paired_replay(Float64,CPUThreadsExecutionPolicy(turn_value_buffer=7),
                   GaussianPoissonSolver,(;slicing=sl),(;))
end
