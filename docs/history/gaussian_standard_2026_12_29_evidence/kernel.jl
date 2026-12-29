@testset "A live Gaussian restores its slices without writing through a borrowed kernel" begin
    O = Octopus
    k = ThinStrongBeam(O._thin_strong_beam_spec(; kbb=1.e-9, klum=2., beta=(1.,1.), sigma=(.001,.001)))
    make(s) = GaussianStrongBeamSpec(; thin=k, ns=3, sigz=s)
    static = compile_runtime(make(.01))
    policy = CPUThreadsExecutionPolicy(threads=4)
    values = TurnValue([.01,.02,.015,-.01]; name="kernel width", nominal=.01)
    art = RunArtifact(; storage=:memory, append=true)
    task = TrackingTask((make(values),); policy, artifact=art, loss_report=false)
    rep = Phase6DRep((fill(v,32) for v in (1.e-4,0.,1.e-4,0.,.002,0.))...)
    live = only(O._strong_beams_of(O._physics_line(O._runtime_entries(task,rep))))
    @test static.thin === live.thin === k
    centers = copy(live.slice_center)
    k.last_luminosity = 42.
    for (start,n) in ((0,2),(2,1),(3,1))
        k.kbb, k.xo = (start+5)*1.e-9, (start+1)*1.e-6
        before = map(f -> getfield(k,f),fieldnames(typeof(k)))
        if start == 3
            @test_throws ArgumentError execute!(task,rep; turns=n, start_turn=start)
        else
            expected = deepcopy(rep)
            for t in start:(start+n-1)
                execute!(TrackingTask((make(turn_value(values,t)),); policy,loss_report=false),
                         expected; turns=1,start_turn=t)
            end
            execute!(task,rep; turns=n,start_turn=start)
            @test coordinate_arrays(rep) == coordinate_arrays(expected)
            @test live.last_luminosity == last(read(TaskOutput(art),:luminosity; name="strong_beam_1").value) > 0
        end
        @test isequal(map(f -> getfield(k,f),fieldnames(typeof(k))),before)
        @test static.thin.kbb == (start+5)*1.e-9 && k.last_luminosity == 42.
        @test live.slice_center == centers
    end
    close(art.image)
end
