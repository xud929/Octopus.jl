using Octopus,Test
@testset "Constructor and stored roll precision" begin
    for route in (:typed,:assigned,:setter,:flexible,:override)
        function g(t)
            b=SBendSpec{Float32}(L=1.,angle=.5)
            if route === :typed
                b=SBendSpec{Float32}(L=1.,angle=.5,ref_tilt=t)
            elseif route === :assigned
                b.ref_tilt=t
            elseif route === :setter
                set_param!(b,:ref_tilt,t)
            elseif route === :flexible
                b=ElementSpec{:sbend}(merge(params(b),Dict(:ref_tilt=>t)))
            end
            line=BeamLine("G",b;x_offset=.001,misalign_convention=:madx)
            route === :override && (line[1].ref_tilt=t)
            return line
        end
        q=pi/2
        live=g(TurnValue([q];nominal=q,name="r"))
        numeric=g(q)
        @test compile_runtime(live).inner.inner.oout === compile_runtime(numeric).oout
        tables=Dict{String,Any}()
        snapshot=machine_toml(Machine(Lattice(live;eltype=Float32)),tables)
        restored=parse_machine(snapshot;tables)[:G].line
        @test compile_runtime(restored).inner.inner.oout === compile_runtime(numeric).oout
    end
end
