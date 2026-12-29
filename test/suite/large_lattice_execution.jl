struct _LargeLineContextMap
    seen::Matrix{Int}
end
function (_large_line_context_self::_LargeLineContextMap)(ctx::TrackingContext, id, x, px, y, py, z, pz)
    _large_line_context_self.seen[ctx.turn+1,id] += 1
    return x, px + 1e-9*(ctx.turn+id), y, py, z, pz
end

struct _LargeLineWideningMap
    step::Float64
end
@inline (_large_line_widening_self::_LargeLineWideningMap)(x, px, y, py, z, pz) =
    (x+_large_line_widening_self.step,px,y,py,z,pz)
@inline (_large_line_widening_self::_LargeLineWideningMap)(::TrackingContext, id, x, px, y, py, z, pz) =
    _large_line_widening_self(x,px,y,py,z,pz)

struct _LargeLineCounterMap
    count::Base.RefValue{Int}
end
function (_large_line_counter_self::_LargeLineCounterMap)(x,px,y,py,z,pz)
    _large_line_counter_self.count[] += 1
    return x+_large_line_counter_self.count[],px,y,py,z,pz
end
(_large_line_counter_self::_LargeLineCounterMap)(::TrackingContext,id,x,px,y,py,z,pz) = _large_line_counter_self(x,px,y,py,z,pz)

function _large_line_rep(::Type{T}=Float64) where {T}
    return Phase6DRep(T[1e-4,-2e-4,3e-4],T[2e-5,-1e-5,3e-5],
        T[-2e-4,1e-4,-3e-4],T[1e-5,3e-5,-2e-5],T[1e-3,-2e-3,3e-3],
        T[1e-4,-2e-4,3e-4])
end

function _large_line_scalar_reference!(rep, ops::Vector{Any}, turns, ctx)
    for turn in 0:(turns-1)
        turn_ctx = with_turn(ctx,ctx.turn+turn)
        for i in 1:length(rep)
            u = rep[i]
            for op in ops
                u = op(turn_ctx,ctx.index_offset+i,u...)
            end
            rep[i] = u
        end
    end
    return nothing
end

_large_line_admission_bytes(rep,ops,policy,ctx) =
    least_allocated(() -> Octopus._track_admitted!(rep,ops,1,policy,ctx))

function _large_line_allocation_cell()
    return (DriftSpec(L=.001),QuadrupoleSpec(L=.001,k1=.01),
        SextupoleSpec(L=.001,k2=.1),HKickerSpec(hkick=1e-8),
        CorrectorSpec(L=.001,hkick=1e-8),RFCavitySpec(frequency=1e8,strength=0.,gamma0=1e8),
        CrabCavitySpec(frequency=1e8,strengthX=0.,gamma0=1e8),MarkerSpec())
end
function _large_line_allocation_ops(n)
    runtimes = map(compile_runtime,_large_line_allocation_cell())
    return ntuple(i -> runtimes[mod1(i,length(runtimes))],n)
end

function _large_line_binding_fixture(n,owned)
    cell = _large_line_allocation_cell()
    specs = (ntuple(i -> cell[mod1(i,length(cell))],n)...,
        ApertureSpec(x_limit=.001,y_limit=1.,name="BIND_AP"))
    elements = owned ? (BeamLine("owned_binding",specs...;x_offset=1e-5,ref_tilt=.01),) : specs
    entries = Octopus._runtime_line_entries(elements)
    rep = Phase6DRep(ntuple(_ -> zeros(2),6)...)
    return (;elements,entries,rep,record=LossRecord(["BIND_AP"],2,rep))
end
_large_line_aperture_bind_bytes(p,sink) = least_allocated(() -> (sink[]=Octopus._bind_apertures(p.entries,p.record)))
_large_line_survey_bind_bytes(p,sink) = least_allocated(() -> (sink[]=Octopus._bind_survey(p.entries,p.elements)))
function _large_line_bind_bytes(p)
    sink = Ref{Any}()
    for _ in 1:2
        _large_line_aperture_bind_bytes(p,sink)
        _large_line_survey_bind_bytes(p,sink)
    end
    return (aperture=_large_line_aperture_bind_bytes(p,sink),
        survey=_large_line_survey_bind_bytes(p,sink))
end

_large_line_ctor_bytes(ops,sink) = least_allocated(() -> (sink[]=Octopus.CompositeLine(ops)))
_large_line_type_bytes(line,sink) = least_allocated(() -> (sink[]=Octopus._required_beam_eltype(line)))
_large_line_guard_bytes(ops,sink) = least_allocated(() -> (sink[]=Octopus._requires_tracking_task(ops)))
function _large_line_walk_bytes(ops)
    line = Octopus.CompositeLine(ops)
    sink = Ref{Any}()
    for _ in 1:2
        _large_line_ctor_bytes(ops,sink)
        _large_line_type_bytes(line,sink)
        _large_line_guard_bytes(ops,sink)
    end
    return (constructor=_large_line_ctor_bytes(ops,sink),
        numeric_type=_large_line_type_bytes(line,sink),
        task_guard=_large_line_guard_bytes(ops,sink))
end

@testset "Small CPU lines retain allocation-free admitted tracking" begin
    ops = (compile_runtime(QuadrupoleSpec(L=.1,k1=.7)),
        compile_runtime(DriftSpec(L=.2)),
        compile_runtime(QuadrupoleSpec(L=.1,k1=-.7)),
        compile_runtime(DriftSpec(L=.2)))
    rep = Phase6DRep(ntuple(_ -> zeros(1),6)...)
    policy = Octopus.ResolvedCPUExecutionPolicy(1)
    ctx = TrackingContext()
    _large_line_admission_bytes(rep,ops,policy,ctx)
    @test _large_line_admission_bytes(rep,ops,policy,ctx) == 0
    @test (@inferred Octopus._capture_tracking_runtime(ops)) === ops
end

@testset "Large host lines preserve particle contexts and logical worker requests" begin
    n = Octopus._HOST_FUSION_LIMIT+3
    for workers in (1,4)
        seen = zeros(Int,10,32)
        op = _LargeLineContextMap(seen)
        ops = ntuple(_ -> op,n)
        rep = _large_line_rep()
        initial = [rep[i] for i in 1:length(rep)]
        ctx = TrackingContext(turn=3,seed=548,index_offset=11)
        audit = with_execution_audit() do
            track!(rep,ops,2;policy=CPUThreadsExecutionPolicy(threads=workers),context=ctx)
        end
        for i in 1:length(rep)
            px = initial[i][2]
            for turn in 3:4, _ in 1:n
                px += 1e-9*(turn+11+i)
            end
            @test rep[i][2] === px
            @test seen[4,11+i] == n
            @test seen[5,11+i] == n
        end
        plans = filter(r -> r.consumer === :cpu_tracking_plan,execution_receipts(audit))
        @test length(plans) == 1
        @test only(plans).values.workers == workers
        @test only(plans).values.operations == n
    end
end

@testset "Large host lines preserve intermediate precision for widening callables" begin
    n = Octopus._HOST_FUSION_LIMIT+1
    op = _LargeLineWideningMap(2.0^-26)
    ops = ntuple(_ -> op,n)
    rep = Phase6DRep(fill(1f0,1),zeros(Float32,1),zeros(Float32,1),
                     zeros(Float32,1),zeros(Float32,1),zeros(Float32,1))
    audit = with_execution_audit() do
        track!(rep,ops,1;policy=CPUThreadsExecutionPolicy(threads=4))
    end
    expected = 1.0
    for _ in 1:n
        expected += op.step
    end
    @test rep.x[1] === Float32(expected)
    @test rep.x[1] > 1f0
    plans = filter(r -> r.consumer === :cpu_tracking_plan,execution_receipts(audit))
    @test only(plans).values.strategy === :scalar_host
end

@testset "Large serial user callables preserve particle-major side effects" begin
    n = Octopus._HOST_FUSION_LIMIT+1
    for wrapped in (false,true)
        op = _LargeLineCounterMap(Ref(0))
        entry = wrapped ? Octopus.CompositeLine((op,)) : op
        rep = Phase6DRep(ntuple(_ -> zeros(2),6)...)
        audit = with_execution_audit() do
            track!(rep,ntuple(_ -> entry,n),1;policy=CPUThreadsExecutionPolicy(threads=1))
        end
        @test rep.x == [sum(1:n),sum((n+1):2n)]
        plans = filter(r -> r.consumer===:cpu_tracking_plan,execution_receipts(audit))
        @test only(plans).values.strategy === :scalar_host
    end
end

@testset "Large stochastic lines are thread-count invariant" begin
    drift = compile_runtime(DriftSpec(L=0.001))
    rad = compile_runtime(LumpedRadSpec(damping_turns=(100.,120.,90.),
        beta=(1.,1.,1.),alpha=(0.,0.,0.),emit=(1e-6,2e-6,3e-6) .^ 2 ./ (1.,1.,1.),is_damping=false))
    ops = Tuple(isodd(i) ? drift : rad for i in 1:(Octopus._HOST_FUSION_LIMIT+2))
    a,b = _large_line_rep(),_large_line_rep()
    ctx = TrackingContext(turn=7,seed=769,index_offset=17)
    track!(a,ops,3;policy=CPUThreadsExecutionPolicy(threads=1),context=ctx)
    track!(b,ops,3;policy=CPUThreadsExecutionPolicy(threads=4),context=ctx)
    @test all(isequal(x,y) for (x,y) in zip(coordinate_arrays(a),coordinate_arrays(b)))
    reference = _large_line_rep()
    _large_line_scalar_reference!(reference,Any[ops...],3,ctx)
    @test all(isequal(x,y) for (x,y) in zip(coordinate_arrays(a),coordinate_arrays(reference)))
    @test a.px != _large_line_rep().px
end

@testset "Large physical assemblies preserve their entrance and exit maps" begin
    n = Octopus._HOST_FUSION_LIMIT+1
    d = DriftSpec(L=0.003)
    line = BeamLine("large_girder",ntuple(_ -> d,n)...;
        x_offset=0.001,y_offset=-0.002,x_pitch=0.0007,y_pitch=-0.0004,
        tilt=0.03,ref_tilt=0.17)
    equivalent = BeamLine("one_girder",DriftSpec(L=0.003n);
        x_offset=0.001,y_offset=-0.002,x_pitch=0.0007,y_pitch=-0.0004,
        tilt=0.03,ref_tilt=0.17)
    a,b = _large_line_rep(),_large_line_rep()
    task = TrackingTask(line;policy=CPUThreadsExecutionPolicy(threads=4),loss_report=false)
    execute!(task,a;turns=1)
    execute!(TrackingTask(equivalent;policy=CPUThreadsExecutionPolicy(threads=4),loss_report=false),b;turns=1)
    @test all(isapprox(x,y;atol=2e-15,rtol=0) for (x,y) in zip(coordinate_arrays(a),coordinate_arrays(b)))
    @test last(survey(line)).s ≈ last(survey(equivalent)).s
end

@testset "Large context-aware lines preserve aperture attribution" begin
    rep = _large_line_rep()
    rep.x[2] = 0.002
    record = LossRecord(["LARGE_AP"],length(rep),rep)
    aperture = compile_runtime(ApertureSpec(x_limit=0.001,y_limit=1.0,
        element_id=1,loss_record=record,name="LARGE_AP"))
    drift = compile_runtime(DriftSpec(L=0.001))
    ops = (ntuple(_ -> drift,Octopus._HOST_FUSION_LIMIT)...,aperture,drift)
    ctx = TrackingContext(turn=9,seed=717)
    audit = with_execution_audit() do
        track!(rep,ops,2;policy=CPUThreadsExecutionPolicy(threads=4),context=ctx)
    end
    plans = filter(r -> r.consumer===:cpu_tracking_plan,execution_receipts(audit))
    @test only(plans).values.strategy === :elementwise
    @test count_dead(rep) == 1
    @test loss_counts(record) == [1]
    rows = loss_records(record)
    @test rows.particle_id == [2]
    @test rows.turn == [9]
    @test rows.element_id == [1]
    @test_throws ArgumentError track!(rep,ops,1,Octopus.ResolvedCPUExecutionPolicy(4))
end

@testset "Large public tracking and optics use the same ordered maps" begin
    cell = (QuadrupoleSpec(L=.25,k1=.8),DriftSpec(L=.2),
            QuadrupoleSpec(L=.25,k1=-.8),DriftSpec(L=.2))
    repeats = div(Octopus._HOST_FUSION_LIMIT,length(cell))+2
    line = BeamLine("large_fodo",repeat(collect(cell),repeats)...)
    small = BeamLine("small_fodo",cell...)
    lm = one_turn_matrix(line)
    reference = one_turn_matrix(small).matrix^repeats
    @test lm.matrix ≈ reference atol=3e-12 rtol=3e-12
    analysis = TwissDispersionAnalysis(strict=false,scaling=:none)
    @test analyze(analysis,line).status == analyze(analysis,reference).status
    # Updating and walking a large tuple still visits every entry in order.
    ops = Tuple(compile_runtime(s) for s in repeat(collect(cell),repeats))
    updated = Octopus._update_line(ops,TrackingContext(turn=2))
    @test typeof(updated) === typeof(ops)
    @test isequal(updated,ops)
    visited = Any[]
    Octopus._foreach_unrolled(op -> push!(visited,op),ops)
    @test visited == collect(ops)
    @test ntuple(_ -> 1,Octopus._HOST_FUSION_LIMIT+1) isa Octopus._LongHostTuple
    @test !(ntuple(_ -> 1,Octopus._HOST_FUSION_LIMIT) isa Octopus._LongHostTuple)
    malformed = (ops..., (first(ops),))
    @test_throws ArgumentError one_turn_matrix(malformed)
    large_body = Octopus.CompositeLine(ntuple(_ -> first(ops),Octopus._HOST_FUSION_LIMIT+1))
    @test_throws ArgumentError one_turn_matrix((large_body,(first(ops),)))
end

@testset "Large worker kernels do not capture mutable bindings" begin
    rep = _large_line_rep()
    op = compile_runtime(DriftSpec(L=.001))
    policy = Octopus.ResolvedCPUExecutionPolicy(4)
    lowered = code_lowered(Octopus._track_cpu_one_batch!,
        Tuple{typeof(rep),typeof(op),typeof(policy),TrackingContext})
    @test !occursin("Core.Box",sprint(show,lowered))
end

@testset "Large host plans preserve value-based eligibility and aliased storage" begin
    marker = compile_runtime(MarkerSpec())
    counter = _LargeLineCounterMap(Ref(0))
    inner_type = Union{typeof(marker),typeof(counter)}
    for style in (:composite,:ref_tilt)
        counter.count[] = 0
        good = style===:composite ? Octopus.CompositeLine{Tuple{inner_type}}((marker,)) :
            Octopus.RefTilted{inner_type,Float64}(marker,1.,0.)
        bad = style===:composite ? Octopus.CompositeLine{Tuple{inner_type}}((counter,)) :
            Octopus.RefTilted{inner_type,Float64}(counter,1.,0.)
        @test typeof(good) === typeof(bad)
        @test Octopus._host_batchable(good)
        @test !Octopus._host_batchable(bad)
        ops = (good,ntuple(_ -> bad,Octopus._HOST_FUSION_LIMIT)...)
        rep = Phase6DRep(ntuple(_ -> zeros(2),6)...)
        track!(rep,ops,1;policy=CPUThreadsExecutionPolicy(threads=1))
        n = Octopus._HOST_FUSION_LIMIT
        @test rep.x == [sum(1:n),sum((n+1):2n)]
    end

    shared = zeros(1)
    aliased = Phase6DRep(shared,shared,zeros(1),zeros(1),zeros(1),zeros(1))
    aliased_ops = (compile_runtime(HKickerSpec(hkick=.01)),
        compile_runtime(ThinQuadrupoleSpec(k1l=1)),
        ntuple(_ -> marker,Octopus._HOST_FUSION_LIMIT-1)...)
    track!(aliased,aliased_ops,1;policy=CPUThreadsExecutionPolicy(threads=1))
    @test shared == [.01]

    data = [.001,.002,.003]
    reference_data = copy(data)
    overlapping = Phase6DRep(view(data,1:2),view(data,2:3),ntuple(_ -> view(zeros(2),1:2),4)...)
    reference = Phase6DRep(view(reference_data,1:2),view(reference_data,2:3),ntuple(_ -> view(zeros(2),1:2),4)...)
    ctx = TrackingContext(seed=596)
    _large_line_scalar_reference!(reference,Any[aliased_ops...],1,ctx)
    audit = with_execution_audit() do
        track!(overlapping,aliased_ops,1;policy=CPUThreadsExecutionPolicy(threads=1),context=ctx)
    end
    @test data == reference_data
    plans = filter(r -> r.consumer===:cpu_tracking_plan,execution_receipts(audit))
    @test only(plans).values.strategy === :scalar_host
end

@testset "Large gather views preserve repeated-index particle stores" begin
    make_rep() = Phase6DRep(view(zeros(1),[1,1]),view(fill(.001,2),[1,2]),
        ntuple(_ -> view(zeros(2),[1,2]),4)...)
    rep,reference = make_rep(),make_rep()
    marker = compile_runtime(MarkerSpec())
    ops = (compile_runtime(DriftSpec(L=1)),compile_runtime(ThinQuadrupoleSpec(k1l=1)),
        ntuple(_ -> marker,Octopus._HOST_FUSION_LIMIT-1)...)
    ctx = TrackingContext(seed=429)
    _large_line_scalar_reference!(reference,Any[ops...],1,ctx)
    audit = with_execution_audit() do
        track!(rep,ops,1;policy=CPUThreadsExecutionPolicy(threads=1),context=ctx)
    end
    @test all(isequal(x,y) for (x,y) in zip(coordinate_arrays(rep),coordinate_arrays(reference)))
    plans = filter(r -> r.consumer===:cpu_tracking_plan,execution_receipts(audit))
    @test only(plans).values.strategy === :scalar_host
end

@testset "Large independent strided views retain native batching" begin
    storage = _large_line_rep()
    rep = Phase6DRep((view(a,1:length(a)) for a in coordinate_arrays(storage))...)
    reference = _large_line_rep()
    drift = compile_runtime(DriftSpec(L=.001))
    ops = ntuple(_ -> drift,Octopus._HOST_FUSION_LIMIT+1)
    ctx = TrackingContext(seed=846)
    _large_line_scalar_reference!(reference,Any[ops...],1,ctx)
    audit = with_execution_audit() do
        track!(rep,ops,1;policy=CPUThreadsExecutionPolicy(threads=1),context=ctx)
    end
    @test all(isequal(x,y) for (x,y) in zip(coordinate_arrays(rep),coordinate_arrays(reference)))
    plans = filter(r -> r.consumer===:cpu_tracking_plan,execution_receipts(audit))
    @test only(plans).values.strategy === :elementwise
end

@testset "Large physical wrappers with opaque fields retain the compiler bound" begin
    marker = compile_runtime(MarkerSpec())
    body = Octopus.CompositeLine(ntuple(_ -> marker,Octopus._HOST_FUSION_LIMIT+1))
    for inner_type in (Any,AbstractTrackOp,Union{typeof(marker),typeof(body)})
        wrapped = Octopus.RefTilted{inner_type,Float64}(body,1.,0.)
        @test Octopus._host_fusion_large(typeof(wrapped))
    end
    wrapped = Octopus.RefTilted{Any,Float64}(body,1.,0.)
    rep = _large_line_rep()
    reference = _large_line_rep()
    audit = with_execution_audit() do
        track!(rep,(wrapped,),1;policy=CPUThreadsExecutionPolicy(threads=1))
    end
    @test all(isequal(x,y) for (x,y) in zip(coordinate_arrays(rep),coordinate_arrays(reference)))
    @test any(r -> r.consumer===:cpu_tracking_plan,execution_receipts(audit))
end

@testset "Large heterogeneous admission and composite walks allocate linearly" begin
    small_ops,big_ops = _large_line_allocation_ops(256),_large_line_allocation_ops(512)
    small,big = _large_line_walk_bytes(small_ops),_large_line_walk_bytes(big_ops)
    for name in keys(small)
        @test getproperty(big,name) <= 2.5 * max(getproperty(small,name),1)
    end
    @test Octopus._required_beam_eltype(Octopus.CompositeLine(big_ops)) === Float64
    mixed = (big_ops...,compile_runtime(DriftSpec{Float32}(L=.001)))
    @test Octopus._required_beam_eltype(Octopus.CompositeLine(mixed)) === nothing
    untyped = (big_ops...,_LargeLineCounterMap(Ref(0)))
    @test Octopus._required_beam_eltype(Octopus.CompositeLine(untyped)) === Float64
    @test_throws ArgumentError Octopus.CompositeLine((big_ops...,(first(big_ops),)))
    @test !Octopus._requires_tracking_task(big_ops)
    @test Octopus._requires_tracking_task((big_ops...,PhaseSpaceResetSpec()))
    @test !Octopus._requires_tracking_context(big_ops)
end

@testset "Owned large lines bound both task closure captures" begin
    marker = compile_runtime(MarkerSpec())
    owned = Octopus.CompositeLine(ntuple(_ -> marker,Octopus._HOST_FUSION_LIMIT+1))
    entries,elems = (Octopus.PhysicsEntry(owned),),(owned,)
    captured_elems = Octopus._capture_tracking_runtime(elems)
    captured_entries = Octopus._capture_tracking_entries(entries,captured_elems)
    @test captured_elems isa Base.RefValue{Any}
    @test captured_entries isa Base.RefValue{Any}
    @test captured_entries[] === entries
    small_entries,small_elems = (Octopus.PhysicsEntry(marker),),(marker,)
    @test (@inferred Octopus._capture_tracking_entries(small_entries,
        Octopus._capture_tracking_runtime(small_elems))) === small_entries
end

@testset "Large flat and owned binding preserves callback order and linear allocation" begin
    for owned in (false,true)
        small = _large_line_binding_fixture(256,owned)
        big = _large_line_binding_fixture(512,owned)
        a,b = _large_line_bind_bytes(small),_large_line_bind_bytes(big)
        @test b.aperture <= 2.5 * max(a.aperture,1)
        @test b.survey <= 2.5 * max(a.survey,1)
        @test Octopus._bind_apertures(big.entries,nothing) === big.entries
        surveyed,info = Octopus._bind_survey(big.entries,big.elements)
        @test surveyed === big.entries
        @test info.rf_cavities == 0
        bound = Octopus._bind_apertures(big.entries,big.record)
        big.rep.x[2] = .002
        track!(big.rep,Octopus._physics_line(bound),1;
            policy=CPUThreadsExecutionPolicy(threads=1),context=TrackingContext(turn=3))
        @test loss_counts(big.record) == [1]
        @test loss_records(big.record).element_id == [1]
        @test loss_records(big.record).turn == [3]
        mismatched_record = LossRecord(["EXTRA_1","EXTRA_2"],2,big.rep)
        @test_throws ErrorException Octopus._bind_apertures(big.entries,mismatched_record)
    end
    legacy = element_meta(:thin_rf_cavity).example
    cell = _large_line_allocation_cell()
    elements = (legacy,ntuple(i -> cell[mod1(i,length(cell))],256)...,legacy)
    entries = Octopus._runtime_line_entries(elements)
    bound,info = Octopus._bind_survey(entries,elements)
    @test info.rf_cavities == 2
    L = Float64(getparam(legacy,:L,0.))
    @test first(bound).element.ds_turn ≈ L
    @test last(bound).element.ds_turn ≈ info.circumference-L
    @test_throws ErrorException Octopus._bind_survey(entries,(MarkerSpec(),))
end

# Only inspect a MethodError's type. Julia 1.12.4 can recurse when
# rendering a missing callee inside its catch.
function _large_bad_map(f, bad, index)
    err = try
        f()
        nothing
    catch e
        e
    end
    err isa ArgumentError || return string(typeof(err))
    return occursin(string(typeof(bad)), err.msg) && occursin("entry $index", err.msg) ? "" : err.msg
end

@testset "Runtime entries are checked before the first call" begin
    calls = Ref(0)
    function first_op(args...)
        calls[] += 1
        x, px, y, py, z, pz = args[end-5:end]
        return x+1, px, y, py, z, pz
    end
    rep = Phase6DRep(ntuple(_ -> zeros(1), 6)...)
    policy = CPUThreadsExecutionPolicy(threads=1)
    step = compile_runtime(DriftSpec(L=0.1))
    body = ntuple(_ -> step, Octopus._HOST_FUSION_LIMIT)
    mis = compile_runtime(DriftSpec(L=1, x_offset=0.001))
    for bad in (nothing, missing, 3, identity, Octopus.RefTilted(nothing, 1., 0.),
                Octopus.TurnModulated(nothing, nothing, nothing),
                Octopus._with_alignment_inner(mis, nothing))
        ops = (first_op, bad)
        for run in (() -> track!(rep, ops, 1; policy),
                    () -> track!(rep, (step, ops), 1; policy),
                    () -> Octopus.CompositeLine(ops),
                    () -> one_turn_matrix(ops),
                    () -> analyze(TwissDispersionAnalysis(), ops))
            calls[] = 0
            @test _large_bad_map(run, bad, 2) == ""
            @test calls[] == 0
        end
        # A host plan may store intermediate coordinates before a later batch.
        long = (first_op, body..., bad)
        calls[] = 0
        @test _large_bad_map(() -> track!(rep, long, 1; policy), bad, length(long)) == ""
        @test _large_bad_map(() -> one_turn_matrix(long), bad, length(long)) == ""
        @test calls[] == 0 && all(iszero, rep[1])
    end
    calls[] = 0
    track!(rep, (Octopus.CompositeLine((first_op,)),), 1; policy)
    @test calls[] == 1
    affine(x, px, y, py, z, pz) = (x+px, px, y, py, z, pz)
    @test one_turn_matrix((affine,)).matrix[1,2] == 1
end

@testset "Runtime entries distinguish strong-beam device views from host maps" begin
    O = Octopus
    for T in (Float32, Float64)
        p = (; kbb=1e-8, beta=(.82,.075), sigma=(110e-6,12e-6))
        thin = compile_runtime(O._thin_strong_beam_spec(T; p...))
        sliced = compile_runtime(GaussianStrongBeamSpec{T}(; p..., ns=3, sigz=.007))
        for op in (thin, sliced)
            if op === sliced && !CUDA_TESTS_ACTIVE
                @test_skip "Gaussian device views require CUDA slice buffers"
                continue
            end
            line = O.CompositeLine((compile_runtime(DriftSpec{T}(L=.5)), op))
            adapted = O.Adapt.adapt(O._StrongBeamDeviceViews{T}(64,nothing), line)
            @test adapted isa O.CompositeLine && first(adapted.ops) === first(line.ops)
            @test_throws ArgumentError O.CompositeLine(adapted.ops)
            if CUDA_TESTS_ACTIVE
                @test isbits(O.CUDA.cudaconvert(adapted))
            else
                @test isbits(adapted)
            end
        end
    end
end

# Dispatching the heterogeneous vector has its own cost. Compare the
# prepared turn with the same batch loop, leaving 1 KiB for fixed overhead.
function _large_prepared_cost(rep,line,policy,ctx)
    raw = least_allocated() do
        for op in line.ops
            Octopus._track_cpu_one_batch!(rep,op,policy,ctx)
        end
    end
    hot = least_allocated(() -> Octopus._track_prepared!(rep,line,policy,ctx,nothing))
    return raw,hot
end

@testset "Prepared CPU lines reuse type checks and reconsider storage on each beam" begin
    O = Octopus
    policy = O.ResolvedCPUExecutionPolicy(1)
    ctx = TrackingContext()
    n = O._HOST_FUSION_LIMIT+1
    for field in (0.001,TurnProgram([0.001,0.002]))
        task = TrackingTask((HKickerSpec(hkick=field),ThinQuadrupoleSpec(k1l=1.),
                             ntuple(_->MarkerSpec(),n-2)...);loss_report=false)
        rep = Phase6DRep(ntuple(_->zeros(2),6)...)
        elems = O._physics_line(O._runtime_entries(task,rep))
        line = O._prepare_segment(rep,elems,policy,ctx)
        O._refresh_plan!(O._turn_plan(task),nothing,0)
        O._refresh_segment!(line,ctx)
        raw,hot = _large_prepared_cost(rep,line,policy,ctx)
        @test hot <= raw + 1024
        shared = zeros(2)
        alias = Phase6DRep(shared,shared,ntuple(_->zeros(2),4)...)
        for (beam,expected) in ((rep,:elementwise),(alias,:scalar_host),(rep,:elementwise))
            log = with_execution_audit(() -> O._track_prepared!(beam,line,policy,ctx,nothing))
            plan = only(r for r in execution_receipts(log) if r.consumer===:cpu_tracking_plan)
            @test plan.values.strategy===expected
        end
        @test shared==fill(0.001,2)
    end
end

@testset "CPU tracking serializes particle stores when storage can overlap" begin
    O = Octopus
    n = 64
    fresh() = view(zeros(n),collect(1:n))
    marker = compile_runtime(MarkerSpec())
    kick = compile_runtime(HKickerSpec(hkick=2.0^-20))
    for long in (false,true), ctx in (nothing,TrackingContext())
        ops = (kick,ntuple(_->marker,long ? O._HOST_FUSION_LIMIT : 1)...)
        shared = zeros(1)
        a = Phase6DRep(fresh(),view(shared,ones(Int,n)),ntuple(_->fresh(),4)...)
        policy = O.ResolvedCPUExecutionPolicy(4)
        log = with_execution_audit() do
            if ctx === nothing
                track!(a,ops,1,policy)
            else
                track!(a,ops,1,policy,ctx)
            end
        end
        rs = execution_receipts(log)
        if long
            plan = only(r for r in rs if r.consumer===:cpu_tracking_plan)
            @test plan.values.strategy===:scalar_host && plan.values.workers==1
            @test plan.values.requested_workers==4 && !plan.values.independent_storage
        end
        @test only(r for r in rs if r.consumer===:cpu_logical_workers).values.workers==1
        @test only(shared)==n*2.0^-20
    end
end

@testset "Extraction associates callable methods with their receiver type" begin
    for src in ("(m::Probe)(x)=x", "function (m::Probe{T})(x)::T where T; x; end",
                "@inline (::Probe)(x)=x", "function (m::Probe)(x); x; end")
        u = only(suite_units(src))
        @test (u.name,u.kind) == ("Probe",:method)
    end
    # A body dependency does not own the method when moving definitions.
    u = only(suite_units("(m::Probe)(x)=helper(x)"))
    @test :Probe in unit_method_owners(u)
    @test :helper in unit_symbols(u) && :helper ∉ unit_method_owners(u)
    @test only(suite_units("f(x)::Float64=x")).name == "f"
end
