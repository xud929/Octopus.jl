using Octopus,Test,LinearAlgebra
expressions=Meta.parseall(read("test/suite/large_lattice_execution.jl",String)).args
for expression in expressions
    expression isa Expr && expression.head==:macrocall && expression.args[1]==Symbol("@testset") && break
    Core.eval(Main,expression)
end
marker=compile_runtime(MarkerSpec())
owned=Octopus.CompositeLine(ntuple(_ -> marker,129))
entries=(Octopus.PhysicsEntry(owned),)
elems=(owned,)
try
    @testset "RED owned-line entries retain the same capture bound as physics" begin
        @test Octopus._capture_tracking_runtime(elems) isa Base.RefValue{Any}
        @test Octopus._capture_tracking_runtime(entries) isa Base.RefValue{Any}
    end
catch error
    error isa Test.TestSetException || rethrow()
end
for expression in expressions
    if expression isa Expr && expression.head==:macrocall && length(expression.args)>=3 &&
            expression.args[3]=="Large heterogeneous admission and composite walks allocate linearly"
        try
            Core.eval(Main,expression)
        catch error
            error isa Test.TestSetException || rethrow()
        end
    end
end
println("CAPTURE RED AND NOINLINE ALLOCATION CONTROLS COMPLETE; awaiting final capture source")
flush(stdout)
readline()
function _large_source_declaration_name(expression)
    expression isa Expr || return nothing
    expression.head==:macrocall && return _large_source_declaration_name(last(expression.args))
    expression.head in (:function,:(=)) || return nothing
    signature=expression.args[1]
    while signature isa Expr && signature.head in (:where,:(::))
        signature=signature.args[1]
    end
    return signature isa Expr && signature.head==:call ? signature.args[1] : nothing
end
for expression in Meta.parseall(read("src/tasks/Tasks.jl",String)).args
    _large_source_declaration_name(expression) in (:_capture_tracking_entries,:_execute_tracking_window!) || continue
    Core.eval(Octopus,expression)
end
for expression in Meta.parseall(read("test/suite/large_lattice_execution.jl",String)).args
    expression isa Expr && expression.head==:macrocall && expression.args[1]==Symbol("@testset") || continue
    Core.eval(Main,expression)
end
for expression in Meta.parseall(read("test/suite/core.jl",String)).args
    if expression isa Expr && expression.head==:macrocall && length(expression.args)>=3 &&
            expression.args[3]=="No method grows a Core.Box outside the argued allowlist"
        Core.eval(Main,expression)
    end
end
include(joinpath(pwd(),"validation/large_lattice_public_api.jl"))
@testset "Public benchmark records consumed analysis configuration" begin
    line=BeamLine("configuration_fixture",QuadrupoleSpec(L=.1,k1=.7),DriftSpec(L=.2),
        QuadrupoleSpec(L=.1,k1=-.7),DriftSpec(L=.2))
    result=analyze(TwissDispersionAnalysis(strict=false,scaling=:none,
        symplectic_rtol=1e-10,closed_orbit=:warn),line)
    configuration=_large_public_configuration(result)
    @test length(configuration)==length(configuration_report(result))
    io=IOBuffer()
    TOML.print(io,Dict("configuration"=>configuration,
        "closed_orbit"=>_large_public_determined(result.diagnostics.closed_orbit),
        "symplectic_defect"=>_large_public_value(result.symplectic_defect)))
    @test !isempty(take!(io))
end
function large_allocation_metric(label,n,f)
    f();f();GC.gc()
    run=@timed f()
    println("ALLOC-SCALE n=",n," operation=",label," bytes=",run.bytes," seconds=",run.time)
    flush(stdout)
end
for expression in Meta.parseall(read("/tmp/octopus-large-line-heterogeneous.jl",String)).args
    expression isa Expr && expression.head==:function && Core.eval(Main,expression)
end
for n in (256,512,1024)
    large_heterogeneous_allocation_probe(n)
end
println("FINAL SOURCE CHECK PASS")
