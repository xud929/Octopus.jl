# Exercise both directions of the mover on a temporary suite file.
using Test
@testset "mover does not separate a call method from its receiver" begin
    mktempdir() do dir
        from=joinpath(dir,"source.jl")
        to=joinpath(dir,"dest.jl")
        for name in ("helper","Probe")
            write(from,"struct Probe end\nhelper(x)=x\n(m::Probe)(x)=helper(x)\n")
            target=to*name
            run(`$(Base.julia_cmd()) --startup-file=no test/move_testsets.jl --from $from --to $target --names $name`)
            for f in (from,target)
                src=read(f,String)
                @test occursin("struct Probe",src)==occursin("m::Probe",src)
            end
        end
    end
end
