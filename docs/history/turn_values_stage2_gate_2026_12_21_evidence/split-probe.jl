# On both revisions, at the root of the active checkout
# julia --startup-file=no --project=. --threads=4 split-probe.jl
using Octopus, Test
const O = Octopus

function bind_key(parts, ref)
    task = TrackingTask(parts; loss_report=false)
    Base.ScopedValues.with(O._REFERENCE_CONTEXT => ref) do
        O._runtime_entries(task)
    end
    return O._cuda_split_line_key(task)
end

@testset "split point before and after binding" begin
    ref = ReferenceParticle(:proton; E0=275e9)
    for T in (Float32, Float64)
        mixed = only(l for (k,l) in O._cuda_split_point_lines(T) if k == "mixed line")
        bare = O._cuda_split_line_key(mixed)
        bound = bind_key(deepcopy(mixed), ref)
        println(T, " mismatched nominal keys ", findall(i -> !isequal(bare[1][i],bound[1][i]),eachindex(bare[1])))
        println("  plan matches ", isequal(bare[2],bound[2]))
        @test isequal(bare, bound)
        @test hash(bare) == hash(bound)
        v = TurnValue([2e6]; name="voltage")
        physical = (ThinRFCavitySpec{T}(400.8e6; voltage=v),)
        other = ReferenceParticle(; charge=ref.charge, mc2=2*ref.mc2, E0=2*ref.E0)
        x, y = bind_key(physical,ref), bind_key(physical,other)
        @test !isequal(x, y)
        declared = (ThinRFCavitySpec{T}(400.8e6; voltage=v, reference=ref),)
        @test isequal(O._cuda_split_line_key(declared), bind_key(declared,ref))
    end
end
