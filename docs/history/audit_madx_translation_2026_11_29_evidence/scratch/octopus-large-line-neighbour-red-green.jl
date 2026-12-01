using Octopus,Test,LinearAlgebra
struct CounterOrderWitness
    count::Base.RefValue{Int}
end
function (map::CounterOrderWitness)(x,px,y,py,z,pz)
    map.count[] += 1
    return x+map.count[],px,y,py,z,pz
end
(map::CounterOrderWitness)(::TrackingContext,id,x,px,y,py,z,pz) = map(x,px,y,py,z,pz)
function counter_witness()
    count=Ref(0)
    op=CounterOrderWitness(count)
    rep=Phase6DRep(ntuple(_->zeros(2),6)...)
    track!(rep,ntuple(_->op,129),1;policy=CPUThreadsExecutionPolicy(threads=1))
    return rep.x
end
const witness_d=compile_runtime(DriftSpec(L=.001))
const witness_big=Octopus.CompositeLine(ntuple(_->witness_d,129))
try
    @testset "RED weighted-short nested tuple retains MethodError" begin
        @test_throws MethodError one_turn_matrix((witness_big,(witness_d,)))
    end
catch error
    error isa Test.TestSetException || rethrow()
end
try
    @testset "RED serial arbitrary callable preserves particle-major order" begin
        @test counter_witness()==[8385.,25026.]
    end
catch error
    error isa Test.TestSetException || rethrow()
end
println("RED CONTROLS COMPLETE; awaiting narrow source correction")
flush(stdout)
readline()
function declaration_name(expression)
    expression isa Expr || return nothing
    expression.head==:macrocall && return declaration_name(last(expression.args))
    expression.head in (:function,:(=)) || return nothing
    signature=expression.args[1]
    while signature isa Expr && signature.head in (:where,:(::))
        signature=signature.args[1]
    end
    return signature isa Expr && signature.head==:call ? signature.args[1] : nothing
end
for (file,names) in (("src/analysis/one_turn_matrix.jl",Set((:_linearizable,:_linearizable_host_tuple))),
        ("src/track/phase6d_track.jl",Set((:_host_batchable,:_host_batches_preserve_type))))
    for expression in Meta.parseall(read(file,String)).args
        declaration_name(expression) in names || continue
        Core.eval(Octopus,expression)
    end
end
@testset "GREEN weighted-short nested tuple and serial callable" begin
    @test_throws MethodError one_turn_matrix((witness_big,(witness_d,)))
    @test counter_witness()==[8385.,25026.]
end
include(joinpath(pwd(),"test/suite/large_lattice_execution.jl"))
