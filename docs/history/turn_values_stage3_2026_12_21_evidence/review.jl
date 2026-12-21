# Run from the reviewed tree with julia --project=. --threads=4
using Octopus, Test
const O = Octopus
rep() = Phase6DRep(ntuple(_ -> zeros(8), 6)...)
cav(x) = ThinCrabCavitySpec{1}(394e6;strengthX=(1e-4,),phase=(x,))
struct ResizeRegisters <: O.AbstractBeamAction
    spec
    phase
end
function O.apply_action!(a::ResizeRegisters, ctx::TrackingContext, rep)
    ctx.turn == 1 && set_param!(a.spec,:phase,(a.phase,))
    return nothing
end

@testset "Review controls" begin
    @testset "A later lag can use the last retained row" begin
        v = TurnValue((0.001*n for n in 0:10);name="series",nominal=0.)
        c = cav(v)
        art = RunArtifact(;storage=:memory,record_turn_values=true)
        t = TrackingTask((c,);artifact=art)
        b = rep()
        execute!(t,b;turns=3)
        set_param!(c,:phase,(delay(v,1),))
        execute!(t,b;turns=2)
        @test vec(only(turn_value_provenance(art)).fields) == [0.002,0.003]
    end
    @testset "A new tape can change register width" begin
        energy = @knob review.energy = TurnProgram([2.5e9,2.51e9,2.52e9])
        ref = ReferenceParticle(:proton;E0=energy)
        calls = Int[]
        x = TurnValue(n -> (push!(calls,n); 0.01*n); name="angle",nominal=0.)
        c = cav(x)
        policy = CPUThreadsExecutionPolicy(turn_value_buffer=7)
        art = RunArtifact(;storage=:memory,record_turn_values=true)
        task = TrackingTask((c,);reference_program=ref,hooks=(ResizeRegisters(c,2*x),),policy,artifact=art)
        beam = Beam(8,policy,Float64;reference=ref,npart=1e10,emit=(1e-8,1e-9,1e-4))
        audit = with_execution_audit(()->execute!(task,beam;turns=3))
        r = only(r.values for r in execution_receipts(audit) if r.consumer === :turn_values)
        @show r.recompiles r.fills r.row_bytes r.bytes
        @test r.bytes == 3*2*sizeof(Float64)
        @test calls == [0,1,2]
        @test only(turn_value_provenance(art)).fields[:,2] == [0.,.02,.04]
    end
    @testset "A contract does not consume the caller's source" begin
        c = CorrectorSpec{Float64}(hkick=RandomWalk(1e-6;rng_id=9120391))
        @test validate(ElementTrackingBackendConsistencyContract(;line=(c,),n_particles=8,turns=2)).passed
        @test execute!(TrackingTask((c,)),rep()) isa Phase6DRep
    end
    @testset "Independent rounding arms" begin
        c = CorrectorSpec{Float64}(hkick=RandomWalk(1e-6;rng_id=9120392))
        readout = O._rounding_read("walk",c,Float64;turns=2,arms=:cpu,n=8)
        @show readout.violations
        @test isempty(readout.violations)
        @test execute!(TrackingTask((c,)),rep()) isa Phase6DRep
    end
    @testset "A refused owner releases scratch" begin
        s = RandomWalk(0.001;rng_id=9120393)
        execute!(TrackingTask((cav(s),)),rep())
        t = TrackingTask((cav(s),);policy=CPUThreadsExecutionPolicy(turn_value_buffer=7))
        @test_throws "another task" execute!(t,rep();turns=7)
        p = O._turn_plan(t)
        @show sizeof(p.buffer.data) length(p.row.generators)
        @test isempty(p.buffer.data) && isempty(p.row.generators)
    end
    @testset "An old increment remains part of the state" begin
        function probe(ws)
            a = RandomWalk(1e-6;rng_id=9120394)
            b = delay(WhiteNoise(1e-6;rng_id=9120394),1)
            t = TrackingTask((CorrectorSpec{Float64}(hkick=a+b),))
            r = rep()
            for w in ws
                execute!(t,r;turns=w)
            end
            return length(t.reported_sharing)
        end
        @test probe((2,)) == probe((1,1)) == 1
    end
    @testset "MPI report inventory" begin
        policy = MultiProcessExecutionPolicy(shard=:balanced)
        reports = (configuration_report(policy), configuration_report(policy,rep()),
                   configuration_report(TrackingTask((DriftSpec(L=0.),);policy),rep()).policy)
        @show map(r -> map(e -> e.name,r), reports)
    end
    @testset "A no-op relabel does not create a second column" begin
        w = RandomWalk(1e-6;rng_id=9120395,name="w")
        u = TurnValue(w;name="w",nominal=0)
        art = RunArtifact(storage=:memory,record_turn_values=true)
        t = TrackingTask((CorrectorSpec{Float64}(hkick=w+u),);artifact=art)
        execute!(t,rep();turns=2)
        r = only(turn_value_provenance(art))
        @test size(r.values,2) == length(t.turn_streams.committed) == 1
    end
end
