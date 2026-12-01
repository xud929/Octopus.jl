using Octopus,Test,LinearAlgebra
include(joinpath(pwd(),"test/suite/large_lattice_execution.jl"))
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
