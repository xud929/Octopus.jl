using Test, Octopus
include("/cfs/ad/dxu/Library/Julia/Octopus/test/suite/madx_reference.jl")
include("/tmp/octopus-madx-U4-probes.jl")
include("/cfs/ad/dxu/Library/Julia/Octopus/validation/madx_translation_ptc.jl")
@testset "U4 explicit survey row and nonfinite oracle control" begin
    line=BeamLine("r",[DriftSpec(name="drift_1",L=1),MarkerSpec(name="q")])
    oracle=Dict{String,Any}("name"=>["drift_1:1","q:1"],"s"=>[1.,1.],
        "x"=>[0.,0.],"y"=>[0.,0.],"z"=>[1.,1.],
        "theta"=>[0.,0.],"phi"=>[0.,0.],"psi"=>[0.,0.])
    checks=Dict{String,Any}[]
    @test _mptc_survey!(checks,line,oracle,["drift_1","q"])==2
    @test all(c["passed"] for c in checks)
    oracle["x"][1]=NaN
    @test_throws ErrorException _mptc_survey!(checks,line,oracle,["drift_1","q"])
end
@testset "U4 generated-knob isolation negative control" begin
    mktempdir() do dir
        input=joinpath(dir,"input.madx")
        write(input,"beam,energy=3; strength=.2; q:quadrupole,l=1,k1:=strength; ring:line=(q);")
        result=translate_madx(input)
        missing=join(filter(line->!startswith(line,"@knob "),split(result.julia,'\n')),'\n')
        try
            # Demonstrates why the source registry must be cleared before
            # judging emitted code: the defective emission succeeds here.
            restored=Base.include_string(Module(gensym(:U4SharedKnobs)),missing)
            @test restored isa Machine
            for path in reverse(collect(values(result.variables))); Octopus._forget_knob!(path); end
            @test_throws LoadError Base.include_string(Module(gensym(:U4IsolatedKnobs)),missing)
        finally
            for path in reverse(collect(values(result.variables)))
                haskey(Octopus._KNOB_TABLE,path) && Octopus._forget_knob!(path)
            end
        end
    end
end
mktempdir() do dir
    input=joinpath(dir,"input.madx");output=joinpath(dir,"linked.jl")
    original="beam,energy=3; d:drift,l=1; ring:line=(d);"
    write(input,original);hardlink(input,output)
    try
        translate_madx(input;output)
        println("U4_HARDLINK_SOURCE_CLOBBER ",read(input,String)!=original)
    catch error
        println("U4_HARDLINK_REFUSED ",sprint(showerror,error))
    end
end
for source in ("m:multipole,knl={.01};","m:multipole,ksl={.01};","dip=0; m:multipole,knl:={dip};")
    mktempdir() do dir
        input=joinpath(dir,"multi.madx");write(input,"beam,energy=3; "*source*" ring:line=(m);")
        try
            translate_madx(input)
            println("U4_MULTIPOLE_DIP_ACCEPTED ",source)
        catch error
            println("U4_MULTIPOLE_DIP_REFUSED ",sprint(showerror,error))
        end
    end
end
println("U4_FINAL_PROBES_DONE")
