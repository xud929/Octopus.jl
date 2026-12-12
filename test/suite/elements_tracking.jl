# ---------------------------------------------------------------------------
# Element kernels and specs, the weak-strong strong beam (its stored kernel,
# its removed spellings refused by name) and its luminosity routes, the
# near-round Gaussian transition reference, apertures and the loss record,
# the precision rule and the rounding classes, the PTC references,
# `TrackingTask`. Peeled from `legacy.jl` on 2026-12-05 by
# `test/move_testsets.jl` for stage 2 of the parallel gate (owner decision 2
# of docs/history/owner_decisions_2026_12_05.md). Selectable alone through
# `only=elements_tracking`.
# ---------------------------------------------------------------------------

@testset "Non-symplectic Lorentz method classification" begin
    forward_spec = LorentzBoostSpec(0.01)
    reverse_spec = RevLorentzBoostSpec(0.01)
    raw_forward_spec = ElementSpec{:lorentz_boost}(; angle=0.01)
    raw_reverse_spec = ElementSpec{:rev_lorentz_boost}(; angle=0.01)
    @test tracking_method(forward_spec) isa NonSymplectic6DMap
    @test tracking_method(reverse_spec) isa NonSymplectic6DMap
    @test tracking_method(raw_forward_spec) isa NonSymplectic6DMap
    @test tracking_method(raw_reverse_spec) isa NonSymplectic6DMap
    @test supported_tracking_methods(forward_spec) == DataType[NonSymplectic6DMap]
    @test supported_tracking_methods(reverse_spec) == DataType[NonSymplectic6DMap]
    @test :quasi_symplectic in physics_keywords(forward_spec)
    @test :quasi_symplectic in physics_keywords(reverse_spec)
    @test compile_runtime(forward_spec) isa LorentzBoost{NonSymplectic6DMap}
    @test compile_runtime(reverse_spec) isa RevLorentzBoost{NonSymplectic6DMap}
    @test compile_runtime(raw_forward_spec) isa LorentzBoost{NonSymplectic6DMap}
    @test compile_runtime(raw_reverse_spec) isa RevLorentzBoost{NonSymplectic6DMap}
    @test_throws MethodError compile_runtime(
        LorentzBoostSpec(0.01; tracking_method=Symplectic6DMap()))
end
@testset "Linear6D rejects non-symplectic matrices" begin
    for T in (Float32, Float64)
        identity_map = Matrix{T}(I, 6, 6)
        @test compile_runtime(Linear6DSpec{T}(matrix=identity_map)) isa Linear6D

        # Reciprocal scaling is symplectic even when its coordinate magnitudes
        # differ strongly; a global ||M||^2 tolerance would be far too loose.
        scaled = Matrix{T}(I, 6, 6)
        scale = T === Float32 ? T(1.0e3) : T(1.0e8)
        scaled[1, 1] = scale
        scaled[2, 2] = inv(scale)
        @test compile_runtime(Linear6DSpec{T}(matrix=scaled)) isa Linear6D

        canonical_shear = Matrix{T}(I, 6, 6)
        canonical_shear[1, 2] = T(0.3)
        @test compile_runtime(
            Linear6DSpec{T}(matrix=canonical_shear)) isa Linear6D
        raw_shear = ElementSpec{:linear6d}(
            matrix=canonical_shear, tracking_method=Symplectic6DMap())
        @test Matrix(compile_runtime(raw_shear)) == canonical_shear

        # This cross-plane shear has determinant one but omits the conjugate
        # py update, so determinant-only validation would incorrectly accept it.
        nonsymplectic = Matrix{T}(I, 6, 6)
        nonsymplectic[1, 3] = T(0.3)
        @test det(nonsymplectic) == one(T)
        @test_throws ArgumentError Linear6DSpec{T}(matrix=nonsymplectic)

        nonfinite = Matrix{T}(I, 6, 6)
        nonfinite[1, 1] = T(Inf)
        @test_throws ArgumentError Linear6DSpec{T}(matrix=nonfinite)
    end

    # Flexible specs and direct runtime construction must not bypass the same
    # invariant enforced by the friendly constructor.
    nonsymplectic = Matrix{Float64}(I, 6, 6)
    nonsymplectic[1, 1] = 1.001
    raw = ElementSpec{:linear6d}(
        matrix=Tuple(vec(transpose(nonsymplectic))),
        tracking_method=Symplectic6DMap(),
    )
    @test_throws ArgumentError compile_runtime(raw)
    tuple_matrix = Octopus._matrix66_tuple(nonsymplectic, Float64)
    @test_throws ArgumentError Linear6D(Symplectic6DMap(), tuple_matrix)

    optics = Linear6DSpec{Float64}(
        beta1=(0.55, 0.056, 12.7),
        beta2=(0.8, 0.072, 90.9),
        alpha1=(0.08, 0.14, -0.069),
        alpha2=(0.0, 0.0, 0.0),
        dmu=(0.3, 0.4, 0.2),
        zeta1=(0.01, -0.02, 0.03, -0.01),
        eta1=(0.02, 0.01, -0.01, 0.04),
        R1=(0.01, -0.02, 0.015, 0.005),
        zeta2=(-0.01, 0.01, 0.02, 0.03),
        eta2=(0.01, -0.03, 0.02, -0.01),
        R2=(-0.005, 0.01, -0.015, 0.02),
    )
    @test compile_runtime(optics) isa Linear6D
end
function run_tracking_smoke(hooks)
    spec = GaussianStrongBeamSpec(;
        kbb=1.0e-4,
        beta=(1.0, 1.0),
        sigma=(1.0e-3, 1.0e-3),
        ns=1,
    )
    rep = Phase6DRep([1.0e-3], [0.0], [2.0e-3], [0.0], [0.0], [0.0])
    execute!(TrackingTask((spec,); hooks=hooks), rep; turns=2)
    return rep[1]
end
@testset "TrackingTask smoke test" begin
    initial = (1.0e-3, 0.0, 2.0e-3, 0.0, 0.0, 0.0)
    fast = run_tracking_smoke(())
    planned = run_tracking_smoke((TestNoopObserver(),))

    @test fast == planned
    @test fast != initial
end
@testset "The fused route carries luminosity through every wrapper" begin
    # 2026-09-08, the follow-up to the 2026-09-07 guard. A strong beam behind a
    # CompositeLine, MisalignedElement or RefTilted is invisible to the
    # isolation scan, so on the :isolated route it CANNOT be measured and is
    # refused. The :fused route serves it, because each wrapper now forwards the
    # accumulator it used to drop.
    #
    # RefTilted is pinned here for the first time: _hidden_strong_beam_count walks
    # every member of the DERIVED wrapper set (each AbstractTrackOp with an `inner`
    # field -- MisalignedElement, RefTilted and TurnModulated today, pinned in both
    # directions by "Turn modulation: rules, wrapper and the pure hook") and the
    # fixtures covered two, and after this change the same walk decides which beams get artifact
    # channels -- a miss would be a missing channel, not just a missed guard.
    plain = GaussianStrongBeamSpec{Float64}(kbb=1.0e-4, beta=(1.0, 1.0),
                                            sigma=(106.0e-6, 9.5e-6), ns=1)
    offset = GaussianStrongBeamSpec{Float64}(kbb=1.0e-4, beta=(1.0, 1.0),
                                             sigma=(106.0e-6, 9.5e-6), ns=1, x_offset=1.0e-4)
    tilted = GaussianStrongBeamSpec{Float64}(kbb=1.0e-4, beta=(1.0, 1.0),
                                             sigma=(106.0e-6, 9.5e-6), ns=1, ref_tilt=0.3)
    n = 2048
    mkrep() = Phase6DRep(collect(range(-2.0e-4, 2.0e-4; length=n)), zeros(n),
                         collect(range(-1.0e-5, 1.0e-5; length=n)), zeros(n),
                         zeros(n), zeros(n))
    art() = RunArtifact(joinpath(mktempdir(), "wrap.h5"))
    function lum_of(line, route)
        task = TrackingTask(line; artifact=art(), luminosity_tracking=route)
        rep = mkrep()
        execute!(task, rep; turns=1)
        beams = Octopus._strong_beams_of(
            Octopus._physics_line(Octopus._runtime_entries(task, rep)))
        return only(beams).last_luminosity
    end

    flat = lum_of((DriftSpec(L=0.5), plain, DriftSpec(L=0.5)), :fused)
    @test flat > 0.0

    # A wrapper that does not move the beam must not move the number.
    @test lum_of((DriftSpec(L=0.5), BeamLine("in", plain), DriftSpec(L=0.5)), :fused) === flat
    @test lum_of((BeamLine("outer", BeamLine("in", plain)),), :fused) === flat

    # A wrapper that DOES move the beam changes it -- and agrees with itself
    # however it is nested, which is what proves the value is the element's own
    # rather than an artefact of where it sits.
    mis = lum_of((DriftSpec(L=0.5), offset, DriftSpec(L=0.5)), :fused)
    @test mis > 0.0
    @test mis != flat
    @test lum_of((BeamLine("in", offset),), :fused) === mis

    # RefTilted, previously unfixtured.
    tilt = lum_of((DriftSpec(L=0.5), tilted, DriftSpec(L=0.5)), :fused)
    @test tilt > 0.0
    @test lum_of((BeamLine("in", tilted),), :fused) === tilt

    # The isolated route still REFUSES every wrapped form: it cannot take a
    # wrapper apart, so a channel there would never be written.
    for line in ((DriftSpec(L=0.5), BeamLine("in", plain), DriftSpec(L=0.5)),
                 (DriftSpec(L=0.5), offset, DriftSpec(L=0.5)),
                 (DriftSpec(L=0.5), tilted, DriftSpec(L=0.5)),
                 (BeamLine("in", offset),))
        task = TrackingTask(line; artifact=art(), luminosity_tracking=:isolated)
        @test_throws ArgumentError execute!(task, mkrep(); turns=1)
    end
    # ...and the refusal now names the way out.
    err = try
        execute!(TrackingTask((BeamLine("in", plain),); artifact=art()), mkrep(); turns=1)
        nothing
    catch e
        e
    end
    @test occursin("luminosity_tracking = :fused", sprint(showerror, err))

    # ATTRIBUTION. Two strong beams, one wrapped, must keep separate numbers in
    # LINE ORDER -- the walk and the kernel's accumulator order have to agree or
    # beam 1's value lands in beam 2's dataset with nothing to notice it.
    #
    # NO DRIFT BETWEEN THEM, and that is not incidental. With a 0.5 m drift after
    # the first kick this fixture's bunch leaves the second beam's overlap and
    # the second luminosity reads exactly 0.0 -- physically right, and useless
    # for testing attribution, because a wiring bug that filled only the first
    # accumulator would look identical. Measured both ways when this was
    # written: with a drift between, 1.8192e11 then 0.0; back to back, 1.8192e11
    # twice. Only the second arrangement can tell the two apart.
    two = (plain, BeamLine("in", offset))
    task2 = TrackingTask(two; artifact=art(), luminosity_tracking=:fused)
    rep2 = mkrep()
    execute!(task2, rep2; turns=1)
    beams2 = Octopus._strong_beams_of(
        Octopus._physics_line(Octopus._runtime_entries(task2, rep2)))
    @test length(beams2) == 2
    @test all(b -> b.last_luminosity > 0.0, beams2)
    @test beams2[1].last_luminosity != beams2[2].last_luminosity
    # The first is the unwrapped one and sees the untouched bunch, so it must
    # equal that beam measured alone. If the order were crossed this would hold
    # the wrapped beam's number instead.
    solo = lum_of((plain,), :fused)
    @test beams2[1].last_luminosity === solo

    # TurnModulated, the wrapper added 2026-10-12 (turn-by-turn modulation): no
    # strong beam declares a rule from specs today, so the walk is pinned on a
    # hand-built wrapper -- it must still see through it, or a future modulated
    # strong beam would lose its channel silently. Both the collector and the
    # hidden count, since they are two walks. The container is the smallest
    # real one with both slots inactive (the wrap validates its container's
    # slots, so a bare `nothing` is no longer a container).
    let b = beams2[1], inactive = Octopus.RFCavityNoise(nothing, nothing)
        @test length(Octopus._strong_beams_of((Octopus.TurnModulated(b, inactive),))) == 1
        @test only(Octopus._strong_beams_of((Octopus.TurnModulated(b, inactive),))) === b
        @test Octopus._hidden_strong_beam_count(Octopus.TurnModulated(b, inactive)) == 1
    end
end
@testset "luminosity_tracking selects the route and both give the same number" begin
    # 2026-09-08. The per-element luminosity was obtainable only by lifting the
    # strong beam OUT of the fused traversal into its own plan segment
    # (Fused -> Isolated -> Fused), because the fused kernel computes the value
    # and discards it. `luminosity_tracking = :fused` folds it inside the single
    # pass instead.
    #
    # THE NUMBER MUST NOT MOVE, and that is asserted with `===`, not a
    # tolerance: the fused route reuses the isolated route's fixed 64-chunk
    # GLOBAL partition and its chunk-ordered `_mp_chunk_fold`, so the
    # accumulation order per chunk is identical and the rounding is identical.
    # Anything else here is a bug, not a judgement call.
    sb = GaussianStrongBeamSpec{Float64}(kbb=1.0e-4, beta=(1.0, 1.0),
                                         sigma=(106.0e-6, 9.5e-6), ns=1)
    line = (DriftSpec(L=0.5), sb, DriftSpec(L=0.5))
    n = 4096
    mkrep() = Phase6DRep(collect(range(-2.0e-4, 2.0e-4; length=n)), zeros(n),
                         collect(range(-1.0e-5, 1.0e-5; length=n)), zeros(n),
                         zeros(n), zeros(n))
    art() = RunArtifact(joinpath(mktempdir(), "route.h5"))
    strong_of(task, rep) = only(filter(e -> e isa Octopus.GaussianStrongBeam,
        collect(Octopus._physics_line(Octopus._runtime_entries(task, rep)))))

    results = Dict{Symbol,Any}()
    for route in (:isolated, :fused)
        task = TrackingTask(line; artifact=art(), luminosity_tracking=route)
        rep = mkrep()
        audit = ExecutionAudit()
        with_execution_audit(audit) do
            execute!(task, rep; turns=1)
        end
        # The receipt names the route that RAN. A receipt echoing the request
        # would pass while the run took the other path -- the `fast_path`
        # lesson from the turn-timing work.
        receipt = only(filter(r -> r.consumer === :tracking_luminosity_route,
                              execution_receipts(audit)))
        @test receipt.values.luminosity_tracking === route
        results[route] = (strong_of(task, rep).last_luminosity,
                          [copy(a) for a in coordinate_arrays(rep)])
    end
    @test results[:isolated][1] === results[:fused][1]      # exact, not approx
    @test results[:isolated][1] > 0.0                       # and not trivially zero
    for (a, b) in zip(results[:isolated][2], results[:fused][2])
        @test a == b
    end

    # The routes must actually DIFFER in plan shape, or the equality above is
    # comparing one implementation with itself.
    plan_for(route) = begin
        t = TrackingTask(line; artifact=art(), luminosity_tracking=route)
        e = Octopus._runtime_entries(t, mkrep())
        Octopus._build_tracking_plan(e,
            Octopus._active_plan_key(e, TrackingContext(), true, route))
    end
    @test length(plan_for(:isolated)) == 3
    @test length(plan_for(:fused)) == 1
    @test any(s -> s isa Octopus.IsolatedSegment, plan_for(:isolated))
    @test only(plan_for(:fused)) isa Octopus.LuminousFusedSegment

    # Thread-count invariance of the fused fold. The partition is a fixed 64
    # chunks in GLOBAL terms precisely so the answer does not depend on the
    # worker count; a fold sized by `policy.threads` is the defect this
    # repository already removed once.
    lums = map((1, 2, 4)) do nthreads
        t = TrackingTask(line; artifact=art(), luminosity_tracking=:fused,
                         policy=CPUThreadsExecutionPolicy(threads=nthreads))
        r = mkrep()
        execute!(t, r; turns=1)
        strong_of(t, r).last_luminosity
    end
    @test all(l -> l === first(lums), lums)
    @test first(lums) === results[:fused][1]

    # An illegal value is refused at construction, naming the legal set.
    err = try
        TrackingTask(line; luminosity_tracking=:nope)
        nothing
    catch e
        e
    end
    @test err isa ArgumentError
    @test occursin("luminosity_tracking", sprint(showerror, err))

    # The default is the route that works on every backend.
    @test TrackingTask(line).luminosity_tracking === :isolated
    @test tracking_task_option_schema().luminosity_tracking.default === :isolated
    # ...and it is declared CPU-only, which is a permanent fact rather than a
    # gap: measured 2026-09-08, the split costs nothing on CUDA (0.96x).
    @test tracking_task_option_schema().luminosity_tracking.supported_backends ==
          (CPUThreadsBackend,)

    # No artifact means no route is taken at all, so neither is requested and
    # no receipt is emitted -- the option is vacuous there rather than ignored.
    quiet = ExecutionAudit()
    with_execution_audit(quiet) do
        execute!(TrackingTask(line; luminosity_tracking=:fused), mkrep(); turns=1)
    end
    @test isempty(filter(r -> r.consumer === :tracking_luminosity_route,
                         execution_receipts(quiet)))
end
@testset "A wrapped strong beam cannot silently lose its luminosity" begin
    # 2026-09-07. A strong beam inside a BeamLine compiles to a CompositeLine, so
    # the top-level scan in _execute_tracking_task! does not see it: no
    # IsolatedSegment is built, last_luminosity is never written, and the
    # artifact opened with NO /luminosity channel -- no number and no error.
    # Measured before the guard: a flat line gave 1 visible strong beam, 3 plan
    # segments and luminosity 1.76e-13; the same beam inside BeamLine("inner",
    # sb) gave 0 visible, 1 segment, and nothing. NO TEST IN THIS SUITE PLACED A
    # STRONG BEAM INSIDE A LINE, which is why it survived; that gap is what this
    # testset closes.
    #
    # Refused rather than fixed in place, deliberately: making the element
    # visible is not sufficient, because a composite's call operator delegates to
    # `fusedTrack`, which DROPS the luminosity its own kernel already computed.
    # Threading luminosity through fusion is the real fix and is on docs/todo.md.
    sb = GaussianStrongBeamSpec{Float64}(kbb=1.0e-4, beta=(1.0, 1.0),
                                         sigma=(106.0e-6, 9.5e-6), ns=1)
    n = 64
    mkrep() = Phase6DRep(fill(1.0e-4, n), zeros(n), fill(1.0e-4, n),
                         zeros(n), zeros(n), zeros(n))
    art() = RunArtifact(joinpath(mktempdir(), "nested_lum.h5"))

    # Top level with an artifact is unaffected, and still records a luminosity.
    flat = TrackingTask((DriftSpec(L=0.5), sb, DriftSpec(L=0.5)); artifact=art())
    # ONE rep throughout: the runtime line is cached against the loss record,
    # which is keyed on the representation, so handing `_runtime_entries` a
    # fresh rep recompiles the line and returns a DIFFERENT element object whose
    # last_luminosity is still zero. Asking the rebuilt element for the value
    # the tracked element holds reads 0.0 and looks like a defect.
    # ONE turn, not two: `last_luminosity` holds the FINAL turn's value, and at
    # this fixture's offset (y = 1e-4 against sigma_y = 9.5e-6, about ten sigma)
    # the first kick scatters the beam far enough that the second turn's overlap
    # underflows to exactly 0.0. Measured: n=64 gives 5.64e-15 after one turn and
    # 0.0 after two. Asserting `> 0` after two turns tests the fixture, not the
    # code.
    flat_rep = mkrep()
    execute!(flat, flat_rep; turns=1)
    strong = only(filter(e -> e isa Octopus.GaussianStrongBeam,
                         collect(Octopus._physics_line(
                             Octopus._runtime_entries(flat, flat_rep)))))
    @test luminosity(strong, with_turn(TrackingContext(), Int64(1)), flat_rep) > 0.0

    # Nested plus an artifact must REFUSE, naming the cause and the remedy.
    nested = TrackingTask((DriftSpec(L=0.5), BeamLine("inner", sb), DriftSpec(L=0.5));
                          artifact=art())
    err = try
        execute!(nested, mkrep(); turns=2)
        nothing
    catch e
        e
    end
    @test err isa ArgumentError
    @test occursin("hidden behind a wrapper", sprint(showerror, err))
    @test occursin("luminosity", sprint(showerror, err))

    # Nesting is counted through more than one level.
    deep = TrackingTask((BeamLine("outer", BeamLine("inner", sb)),); artifact=art())
    @test_throws ArgumentError execute!(deep, mkrep(); turns=2)

    # MISALIGNMENT hides it too, and needs no sub-line at all -- an alignment
    # parameter alone wraps the element in a MisalignedElement, for which
    # `isa GaussianStrongBeam` is false. Measured 2026-09-07: visible=1 for the
    # plain spec, visible=0 with x_offset set. This is the likelier of the two
    # ways to hit it, and it was invisible to the first version of this guard.
    sb_off = GaussianStrongBeamSpec{Float64}(kbb=1.0e-4, beta=(1.0, 1.0),
                                             sigma=(106.0e-6, 9.5e-6), ns=1, x_offset=1.0e-4)
    misaligned = TrackingTask((DriftSpec(L=0.5), sb_off, DriftSpec(L=0.5));
                              artifact=art())
    err_m = try
        execute!(misaligned, mkrep(); turns=2)
        nothing
    catch e
        e
    end
    @test err_m isa ArgumentError
    @test occursin("hidden behind a wrapper", sprint(showerror, err_m))
    # and a misaligned beam inside a line is still exactly one hidden beam
    both = TrackingTask((BeamLine("inner", sb_off),); artifact=art())
    @test_throws ArgumentError execute!(both, mkrep(); turns=2)
    # without an artifact, misalignment stays legal
    execute!(TrackingTask((DriftSpec(L=0.5), sb_off, DriftSpec(L=0.5))), mkrep(); turns=2)
    @test true

    # WITHOUT an artifact no channel was promised, so nesting stays legal --
    # the guard must not become a blanket ban on strong beams in sub-lines.
    ok = TrackingTask((DriftSpec(L=0.5), BeamLine("inner", sb), DriftSpec(L=0.5)))
    execute!(ok, mkrep(); turns=2)
    @test true

    # And a sub-line with no strong beam is untouched.
    plain = TrackingTask((DriftSpec(L=0.5), BeamLine("plain", DriftSpec(L=0.2)));
                         artifact=art())
    execute!(plain, mkrep(); turns=2)
    @test true
end
@testset "TrackingTask records per-turn timings on BOTH of its turn loops" begin
    # 2026-09-07. TrackingTask had no per-turn timing while StrongStrongTask
    # did, so every weak-strong timing claim rested on differencing whole
    # process wall clocks -- which is what produced the retracted "the
    # 64-thread arm degrades as the run proceeds" finding
    # (docs/history/weak_strong_64thread_lead_2026_09_07.md).
    #
    # THE TRAP THIS TESTSET EXISTS FOR: TrackingTask has TWO turn loops, and
    # the witnesses for them disagree. The weak-strong harness always attaches
    # an artifact and takes the GENERAL loop; profiling/benchmark_track_cpu.jl
    # builds a bare task and takes the FAST loop. Instrumenting only the
    # general one leaves a green harness and a permanently empty vector for the
    # case the instrument was added for, so each loop is asserted here BY NAME,
    # through the receipt's `fast_path` field rather than by inference.
    line = (DriftSpec(L=1.0),)
    mkrep() = Phase6DRep([1.0e-4, 2.0e-4], [0.0, 0.0], [0.0, 0.0],
                         [0.0, 0.0], [0.0, 0.0], [0.0, 0.0])
    timing_receipt(audit) = only(filter(r -> r.consumer === :tracking_turn_timing,
                                        execution_receipts(audit)))

    # Off by default, and off means EMPTY -- the non-vacuous direction.
    off = TrackingTask(line)
    @test off.record_turn_times === false
    execute!(off, mkrep(); turns=5)
    @test isempty(turn_timings(off))

    # The FAST loop: no actions, no observers, no hooks, no artifact.
    fast = TrackingTask(line; record_turn_times=true)
    audit_fast = ExecutionAudit()
    wall_fast = @elapsed with_execution_audit(audit_fast) do
        execute!(fast, mkrep(); turns=7)
    end
    @test timing_receipt(audit_fast).values.fast_path === true
    @test timing_receipt(audit_fast).values.record_turn_times === true
    @test length(turn_timings(fast)) == 7
    @test all(>(0.0), turn_timings(fast))
    # A shape bound that kills a stamp-once-push-N implementation: the turns
    # must sum to less than the wall clock around the whole call.
    @test sum(turn_timings(fast)) <= wall_fast

    # The GENERAL loop: an artifact takes the run off the fast path.
    general = TrackingTask(line; record_turn_times=true,
                           artifact=joinpath(mktempdir(), "turn_timing.h5"))
    audit_general = ExecutionAudit()
    with_execution_audit(audit_general) do
        execute!(general, mkrep(); turns=4)
    end
    @test timing_receipt(audit_general).values.fast_path === false
    @test length(turn_timings(general)) == 4

    # CLEARED per execute!, never appended: `start_turn=` repositions, and an
    # appended index would then map to no turn at all.
    execute!(fast, mkrep(); turns=3)
    @test length(turn_timings(fast)) == 3
    execute!(fast, mkrep(); turns=2, start_turn=9)
    @test length(turn_timings(fast)) == 2

    # Defensive copy: the accessor must not hand out the task's own buffer.
    borrowed = turn_timings(fast)
    borrowed[1] = -1.0
    @test turn_timings(fast)[1] != -1.0

    # Recording must not move the physics. A radiating line, so the RNG stream
    # is in play and a changed call order would show.
    rad_line = (DriftSpec(L=1.0),
                LumpedRadSpec{Float64}(; damping_turns=(1.0e4, 1.0e4, 1.0e4),
                    beta=(1.0, 1.0, 1.0), alpha=(0.0, 0.0, 0.0),
                    emit=(1.0e-4, 1.0e-4, 1.0e-3) .^ 2 ./ (1.0, 1.0, 1.0), rng_id=2))
    rep_off = mkrep(); rep_on = mkrep()
    execute!(TrackingTask(rad_line), rep_off; turns=6)
    execute!(TrackingTask(rad_line; record_turn_times=true), rep_on; turns=6)
    for (a, b) in zip(coordinate_arrays(rep_off), coordinate_arrays(rep_on))
        @test a == b
    end

    # The instrument must not allocate per turn: the weak-strong path was taken
    # to 0.000 GiB/turn on 2026-09-04 and is pinned there. `sizehint!` at the
    # top of execute! means the vector grows once, not once per turn, so the
    # cost must not scale with the turn count.
    # The comparison is ON against OFF at the SAME turn count, not short against
    # long: the tracking machinery itself allocates per turn, so total
    # allocation scales with turns whatever this option does, and an
    # absolute-growth bound only measures that. What must hold is that turning
    # the instrument ON adds nothing that scales -- `empty!` plus `sizehint!` at
    # the top of execute! means the vector is allocated once per call, not once
    # per turn, so the whole overhead is the 8 bytes/turn of storage plus a
    # constant.
    warm_off = TrackingTask(line)
    warm_on = TrackingTask(line; record_turn_times=true)
    # THREE warm-up rounds each, not one: with a single round the first measured
    # call still pays compilation and reads ~101 kB against a steady-state
    # 6.9 kB, which would make any bound here pass for the wrong reason. Warmed
    # properly the two are bit-stable and EQUAL -- recording adds no
    # steady-state allocation at all, because `empty!` keeps the vector's
    # capacity between calls -- so the bound below is tight rather than
    # decorative, and a per-turn allocation regression blows it.
    for _ in 1:3
        execute!(warm_off, mkrep(); turns=8)
        execute!(warm_on, mkrep(); turns=8)
    end
    a_off = least_allocated(() -> execute!(warm_off, mkrep(); turns=64))
    a_on = least_allocated(() -> execute!(warm_on, mkrep(); turns=64))
    @test a_on <= a_off + 8 * 64 + 1024
end
@testset "TrackingTask absolute turns survive chunked execution" begin
    observer = TestTurnObserver(Int[])
    task = TrackingTask((); hooks=(observer,))
    rep = Phase6DRep([0.0], [0.0], [0.0], [0.0], [0.0], [0.0])
    execute!(task, rep; turns=2)
    execute!(task, rep; turns=3)
    @test observer.turns == collect(0:4)

    execute!(task, rep; turns=1, start_turn=9)
    @test observer.turns[end] == 9
    execute!(task, rep; turns=1)
    @test observer.turns[end] == 10
    @test_throws ArgumentError execute!(task, rep; turns=-1)
    @test_throws ArgumentError execute!(task, rep; turns=1, start_turn=-1)
    @test_throws ArgumentError execute!(task, rep; turns=1, start_turn=1.5)

    # Counter-based radiation must be bit-identical whether turns are executed
    # in one call or in chunks.
    radiation = LumpedRadSpec(
        damping_turns=(20.0, 25.0, 30.0),
        beta=(0.7, 0.9, 1.1),
        alpha=(0.2, -0.1, 0.05),
        emit=(1.2e-3, 0.8e-3, 2.0e-3) .^ 2 ./ (0.7, 0.9, 1.1),
        rng_id=0x1234,
    )
    n = 128
    initial = Phase6DRep(
        collect(range(-1.0e-3, 1.0e-3; length=n)),
        collect(range(2.0e-4, -2.0e-4; length=n)),
        collect(range(0.7e-3, -0.7e-3; length=n)),
        collect(range(-1.0e-4, 1.0e-4; length=n)),
        collect(range(-2.0e-3, 2.0e-3; length=n)),
        collect(range(3.0e-4, -3.0e-4; length=n)),
    )
    continuous = deepcopy(initial)
    chunked = deepcopy(initial)
    set_global_rng!(seed=0x5eed, method=:philox)
    execute!(TrackingTask((radiation,)), continuous; turns=7)
    set_global_rng!(seed=0x5eed, method=:philox)
    chunked_task = TrackingTask((radiation,))
    execute!(chunked_task, chunked; turns=3)
    execute!(chunked_task, chunked; turns=4)
    for (expected, actual) in zip(
            coordinate_arrays(continuous), coordinate_arrays(chunked))
        @test actual == expected
    end
end
@testset "Lumped radiation method and flag semantics" begin
    function radiation_spec(; kwargs...)
        return LumpedRadSpec{Float64}(;
            damping_turns=(10.0, 20.0, 30.0),
            beta=(0.7, 0.9, 1.1),
            alpha=(0.2, -0.1, 0.05),
            emit=(1.2e-3, 0.8e-3, 2.0e-3) .^ 2 ./ (0.7, 0.9, 1.1),
            zeta=(0.01, -0.02, 0.03, -0.04),
            eta=(0.05, -0.06, 0.07, -0.08),
            R=(0.01, 0.02, -0.015, 0.005),
            rng_id=0x4567,
            kwargs...,
        )
    end

    coords = (1.0e-3, -2.0e-4, 0.7e-3, 1.0e-4, -2.0e-3, 3.0e-4)
    ctx = TrackingContext(turn=17, seed=0x12345678, rng_method=:philox)
    both = radiation_spec(is_damping=true, is_excitation=true)
    damping = compile_runtime(both, Damping6DMap())
    diffusion = compile_runtime(both, Diffusion6DMap())
    damping_reference = compile_runtime(
        radiation_spec(is_damping=true, is_excitation=false), Radiation6DMap())
    diffusion_reference = compile_runtime(
        radiation_spec(is_damping=false, is_excitation=true), Radiation6DMap())

    @test damping.is_damping
    @test !damping.is_excitation
    @test !diffusion.is_damping
    @test diffusion.is_excitation
    @test damping(ctx, 11, coords...) == damping_reference(ctx, 11, coords...)
    @test diffusion(ctx, 11, coords...) == diffusion_reference(ctx, 11, coords...)

    damping_disabled = compile_runtime(
        radiation_spec(is_damping=false, is_excitation=true), Damping6DMap())
    diffusion_disabled = compile_runtime(
        radiation_spec(is_damping=true, is_excitation=false), Diffusion6DMap())
    @test damping_disabled(ctx, 11, coords...) == coords
    @test diffusion_disabled(ctx, 11, coords...) == coords

    long_turn = compile_runtime(LumpedRadSpec{Float32}(;
        damping_turns=(1.0f8, 1.0f8, 1.0f8),
        beta=(1.0f0, 1.0f0, 1.0f0),
        emit=(1.0f0, 1.0f0, 1.0f0) .^ 2 ./ (1.0f0, 1.0f0, 1.0f0),
        rng_id=1,
    ))
    @test long_turn.damping[1] == 1.0f0
    @test long_turn.excitation[1] == sqrt(-expm1(-2.0f0 / 1.0f8))
    @test long_turn.excitation[1] > 0.0f0

    infinite_turn = compile_runtime(LumpedRadSpec(;
        damping_turns=(Inf, Inf, Inf), emit=(1.0, 1.0, 1.0) .^ 2, rng_id=1,
    ))
    @test infinite_turn.damping == (1.0, 1.0, 1.0)
    @test infinite_turn.excitation == ntuple(_ -> 0.0, 9)

    @test_throws ArgumentError compile_runtime(
        LumpedRadSpec(damping_turns=(10.0, 0.0, 30.0)))
    @test_throws ArgumentError compile_runtime(
        LumpedRadSpec(damping_turns=(10.0, NaN, 30.0)))
    @test_throws ArgumentError compile_runtime(
        LumpedRadSpec(damping_turns=(10.0, 20.0, 30.0), beta=(1.0, 0.0, 1.0)))
    @test_throws ArgumentError compile_runtime(
        LumpedRadSpec(damping_turns=(10.0, 20.0, 30.0), emit=(1.0, -1.0, 1.0)))
    @test_throws ArgumentError compile_runtime(
        LumpedRadSpec(damping_turns=(10.0, 20.0, 30.0), emit=(1.0, Inf, 1.0)))
end
function covariance_xpxypy(A, B, Q)
    covariance_rp = [A B; transpose(B) Q]
    permutation = (1, 3, 2, 4)
    return covariance_rp[collect(permutation), collect(permutation)]
end
function covariance_kick_and_direct_pz(moments, S, x, y; kbb=0.7)
    result = Octopus._cp_covariance_kick(
        moments, kbb, S, x, y, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
    return (result[2], result[4]), result[6]
end
@testset "The CUDA LumpedRad route draws from the counter RNG" begin
    # 2026-08-05_b audit, U14-7: `track!(rep, elem::LumpedRad, turns,
    # CUDABackend)` was the only GPU radiation path outside the counter-RNG
    # guarantee — it drew with `Random.randn(CUDA.default_rng(), ...)`, so
    # its results depended on CUDA's global RNG state, could not match the
    # CPU, and were not thread- or layout-invariant ("statistically right
    # from a different and unreproducible stream", var ratio 1.0059). It also
    # allocated six N-length CuArrays per turn for the pre-drawn normals.
    # The kernel is now a thin wrapper over the same
    # `_track_lumped_rad_context` functions the fused route uses, keyed by
    # the global seed/method, 0-based turn, elem.rng_id and particle index.
    # The removed backend-tag spelling the audit measured is refused by name
    # since the API cleanup (owner decision 6, 2026-12-05); the keyword route
    # below, at the removed spelling's launch geometry (256 x 256), is its
    # replacement and carries the same counter-RNG guarantee.
    if CUDA_TESTS_ACTIVE
        cuda256 = CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=256, blocks=256))
        set_global_rng!(seed=777, method=:philox)
        spec = LumpedRadSpec(damping_turns=(20.0, 25.0, 30.0), beta=(0.7, 0.9, 1.1),
                             alpha=(0.2, -0.1, 0.05), emit=(1.2e-3, 0.8e-3, 2.0e-3) .^ 2 ./ (0.7, 0.9, 1.1),
                             rng_id=0x1234)
        elem = compile_runtime(spec)
        n = 4096
        mkrep() = begin
            s(scale, phase) = [scale * sin(0.7 * i + phase) for i in 1:n]
            Phase6DRep(s(1e-4, 0.0), s(1e-5, 0.3), s(1e-4, 0.9), s(1e-5, 1.2),
                       s(1e-3, 2.1), s(1e-4, 2.5))
        end
        gdev() = Phase6DRep(map(Octopus.CUDA.CuArray,
                                coordinate_arrays(mkrep()))...)
        # Reproducible: two identical runs are bitwise equal (the old route
        # was CUDA-global-RNG-state-dependent and could not be).
        g1 = gdev(); g2 = gdev()
        track!(g1, elem, 3; policy=cuda256); Octopus.CUDA.synchronize()
        track!(g2, elem, 3; policy=cuda256); Octopus.CUDA.synchronize()
        # every coordinate: each plane draws its own counter component (2026-10-18 audit F-159/U30-8: x, px and pz
        # were compared, y, py and z never)
        for f in (:x, :px, :y, :py, :z, :pz)
            @test Array(getproperty(g1, f)) == Array(getproperty(g2, f))
        end
        # And it matches the host context-path reference — the same draws by
        # construction (the counter is integer-exact across backends), the
        # kick arithmetic to within GPU/CPU FMA-contraction ulps (measured
        # 8.7e-19 absolute on 1e-4-scale coordinates).
        ref = mkrep()
        base = TrackingContext()
        for turn in 1:3
            ctx = with_turn(base, Int64(turn - 1))
            for i in 1:n
                ref[i] = Octopus._track_lumped_rad_context(
                    elem.method, elem, ctx, i, ref[i]...)
            end
        end
        # all six coordinates against the host reference (measured <= 8.7e-19 on every one, 2026-10-18 audit U30-8)
        for f in (:x, :px, :y, :py, :z, :pz)
            @testset let coordinate = f
                @test maximum(abs.(Array(getproperty(g1, f)) .- getproperty(ref, f))) <= 1.0e-16
            end
        end
        # Statistical sanity retained from the row's measurement: pure
        # diffusion variance grows as turns * exc^2.
        spec_d = LumpedRadSpec(damping_turns=(1e18, 1e18, 1e18), beta=(1.0, 1.0, 1.0),
                               alpha=(0.0, 0.0, 0.0), emit=(1.0e-3, 1.0e-3, 1.0e-3) .^ 2 ./ (1.0, 1.0, 1.0),
                               tracking_method=Diffusion6DMap(), rng_id=0x77)
        elem_d = compile_runtime(spec_d)
        gz = Phase6DRep(map(_ -> Octopus.CUDA.zeros(Float64, 200_000), 1:6)...)
        track!(gz, elem_d, 16; policy=cuda256); Octopus.CUDA.synchronize()
        xs = Array(gz.x)
        mu = sum(xs) / length(xs)
        varx = sum(abs2, xs .- mu) / (length(xs) - 1)
        ratio = varx / (16 * Float64(elem_d.excitation[1])^2)
        @test 0.95 < ratio < 1.05
    else
        @test_skip "CUDA device not available"
    end
end
function numerical_potential_hessian(moments, S, x, y; kbb=0.7, h=1.0e-5)
    force(x, y) = first(covariance_kick_and_direct_pz(moments, S, x, y; kbb=kbb))
    fxp, fyp = force(x + h, y)
    fxm, fym = force(x - h, y)
    fxu, fyu = force(x, y + h)
    fxd, fyd = force(x, y - h)
    return -[(fxp - fxm) / (2h) (fxu - fxd) / (2h);
             (fyp - fym) / (2h) (fyu - fyd) / (2h)]
end
@testset "Physical and unsafe weak-strong virtual drifts" begin
    selectors = (
        UnsafeVirtualDrift(:chromatic_frozen_energy),
        UnsafeVirtualDrift(:paraxial_frozen_longitudinal),
        :hirata,
        :chromatic,
        :exact,
    )
    types = (
        UnsafeVirtualDrift,
        UnsafeVirtualDrift,
        HirataParaxialDrift,
        ChromaticDrift,
        ExactHamiltonianDrift,
    )
    expected = (
        (0.0003999835039418916, 0.00013666524273487976,
         -0.00019998712362314373, -0.00017861989917526642,
         0.001200000004066925, 0.0002000229507998965),
        (0.00039998350064043646, 0.0001366652434746287,
         -0.00019998712104450967, -0.00017861990108964464,
         0.0012, 0.00020002295080011575),
        (0.00039998350064043646, 0.0001366652434746287,
         -0.00019998712104450967, -0.00017861990108964464,
         0.0012, 0.00020002747141457556),
        # The :chromatic and :exact rows were re-pinned on 2026-10-21 (fix
        # batch 3 of the 2026-10-18 audit, unit I): the chromatic kick now sees
        # the collision point's own S, S(1 + phi) instead of the IP value
        # (F-119; px, y, py, pz moved by 1 to 4 ulps at this kbb = 1e-7), and
        # the exact drift forms H_ex without cancellation (F-120; z and pz moved
        # by one ulp). Both maps' arithmetic is IEEE operations and `sqrt`, so
        # the pins are as portable as they were; measured on the same CPU
        # (probes/I/baseline_fixed.log of the batch). The :chromatic row's pz was
        # re-pinned in plan step 8 (unit KR, the drift's `sqrt(1 -+ q) - 1` formed
        # as `-+q / (1 + sqrt(1 -+ q))`): it moved 1889 ulps, from 0.000200027470509841,
        # to the value the same kernel gives with phi and psi rounded once from a
        # 256-bit evaluation, bit for bit (KR's probes/chrom_pin.jl); the other
        # five coordinates and every other row did not move.
        (0.0003999835039413922, 0.00013666524273485447,
         -0.00019998712362249106, -0.0001786198991751646,
         0.0012000000040669253, 0.0002000274705098922),
        (0.0003999835039409804, 0.00013666524273488455,
         -0.0001999871236220233, -0.00017861989917524238,
         0.0012000000040669255, 0.00020002747050993912),
    )
    q = (4.0e-4, 1.0e-4, -2.0e-4, -1.5e-4, 1.2e-3, 2.0e-4)
    # The pins hold at a STATED tolerance, 8 ulps of each component (2026-10-18 audit F-159/U30-7: `==` against
    # 17-digit literals rested on every operation's order and contraction). The maps are deterministic IEEE
    # arithmetic (measured 0 ulps on both gate arms); a legitimate re-association moves a result by O(1) ulps per
    # reordered operation, which 8 covers, while the five selectors stay told apart: every two differ by at least
    # 3620 ulps on some component (pz for the paraxial-frozen/Hirata pair, which share every other coordinate by
    # construction; x for the rest), asserted below at 1000, 125x the tolerance.
    drift_ulps = 8
    outputs = Vector{Float64}[]
    # The per-slice kernel's own runtime, built through its internal builder (the public
    # `ThinStrongBeamSpec` was removed in the API cleanup, owner decision 6, 2026-12-05).
    for (selector, drift_type, reference) in zip(selectors, types, expected)
        element = ThinStrongBeam(Octopus._thin_strong_beam_spec(;
            kbb=1.0e-7, beta=(0.8, 1.2), alpha=(0.3, -0.2),
            sigma=(1.1e-3, 0.7e-3), center=(2.0e-5, -1.0e-5, 3.0e-4),
            angle=(3.0e-4, -2.0e-4, 0.0),
            curvature=(2.0e-3, -1.0e-3, 0.0), virtual_drift=selector))
        @test element.virtual_drift isa drift_type
        out = collect(element(q...))
        @testset let selector = selector, worst_ulps = maximum(abs(out[c] - reference[c]) / eps(abs(reference[c])) for c in 1:6)
            @test worst_ulps <= drift_ulps
        end
        push!(outputs, out)
    end
    for i in 1:length(outputs), j in (i + 1):length(outputs)
        @test maximum(abs(outputs[i][c] - outputs[j][c]) / eps(abs(outputs[i][c])) for c in 1:6) >= 1000
    end
    direct = ThinStrongBeam(Octopus._thin_strong_beam_spec(;
        kbb=1.0e-7, beta=(1.0, 1.0), sigma=(1.0e-3, 1.0e-3),
        virtual_drift=ExactHamiltonianDrift()))
    @test direct.virtual_drift isa ExactHamiltonianDrift
    sliced = GaussianStrongBeam(GaussianStrongBeamSpec(;
        kbb=1.0e-7, beta=(1.0, 1.0), sigma=(1.0e-3, 1.0e-3),
        virtual_drift=:exact, ns=3, sigz=1.0e-2))
    inferred_result = @inferred Octopus._track_gaussian_strong_beam_with_luminosity(
        sliced, q...)
    @test all(isfinite, inferred_result)
    @test_throws ArgumentError GaussianStrongBeamSpec(;
        kbb=1.0, beta=(1.0, 1.0), sigma=(1.0, 1.0), virtual_drift=0, ns=1)
    @test_throws ArgumentError GaussianStrongBeamSpec(;
        kbb=1.0, beta=(1.0, 1.0), sigma=(1.0, 1.0), virtual_drift=:unknown, ns=1)
    @test_throws ArgumentError GaussianStrongBeamSpec(;
        kbb=1.0, beta=(1.0, 1.0), sigma=(1.0, 1.0),
        virtual_drift=:paraxial_frozen_longitudinal, ns=1)
    @test_throws ArgumentError UnsafeVirtualDrift(:hirata)
    @test_throws MethodError UnsafeVirtualDrift(HirataParaxialDrift())
end
@testset "Round Gaussian near-axis stability" begin
    function round_reference(T, sigma, x, y)
        setprecision(BigFloat, 256) do
            sb, xb, yb = BigFloat(sigma), BigFloat(x), BigFloat(y)
            r2 = xb * xb + yb * yb
            u = r2 / (2 * sb * sb)
            phi = iszero(u) ? one(u) : -expm1(-u) / u
            scale = phi / (sb * sb)
            return T(scale * xb), T(scale * yb)
        end
    end

    function round_hessian_reference(T, kbb, sigma, x, y)
        setprecision(BigFloat, 256) do
            kb, sb = BigFloat(kbb), BigFloat(sigma)
            xb, yb = BigFloat(x), BigFloat(y)
            r2 = xb * xb + yb * yb
            u = r2 / (2 * sb * sb)
            if iszero(u)
                h = -kb / (sb * sb)
                return T(h), zero(T), T(h)
            end
            phi = -expm1(-u) / u
            dphi = ((one(u) + u) * exp(-u) - one(u)) / (u * u)
            invsigma2 = inv(sb * sb)
            f = phi * invsigma2
            fp = dphi * invsigma2 * invsigma2 / 2
            return (
                T(-kb * (f + 2 * xb * xb * fp)),
                T(-kb * (2 * xb * yb * fp)),
                T(-kb * (f + 2 * yb * yb * fp)),
            )
        end
    end

    for (T, near_axis) in ((Float32, 1.0f-4), (Float64, 1.0e-8))
        sigma = one(T)
        for (x, y) in (
                (T(near_axis), T(-near_axis / 2)),
                (T(0.1), T(-0.05)),
                (T(0.2), T(-0.1)),
                (T(2), T(-1)))
            expected = round_reference(T, sigma, x, y)
            actual = gaussian_beambeam_kick(sigma, sigma, x, y)
            @test collect(actual) ≈ collect(expected) rtol=16eps(T) atol=zero(T)

            expterm = exp(-(x * x + y * y) / (2 * sigma * sigma))
            expected_hessian = round_hessian_reference(T, one(T), sigma, x, y)
            actual_hessian =
                Octopus._round_gaussian_hessian(one(T), sigma, x, y, expterm)
            @test collect(actual_hessian) ≈ collect(expected_hessian) rtol=32eps(T) atol=32eps(T)
        end
        @test gaussian_beambeam_kick(sigma, sigma, zero(T), zero(T)) ==
              (zero(T), zero(T))
        @test Octopus._round_gaussian_hessian(
            one(T), sigma, zero(T), zero(T), one(T)) ==
            (-one(T), zero(T), -one(T))
    end
end
# Hoisted out of the "Near-round Gaussian transition" testset so the
# drift tripwire against validation/near_round_gaussian_transition.jl's own copy
# can reach it (2026-08-05_b audit, U23-13). One definition here, used by both.
let beta = [k / sqrt(4k^2 - 1) for k in 1:95]
    quadrature = eigen(SymTridiagonal(zeros(96), beta))
    global const TRANSITION_NODES = (quadrature.values .+ 1) ./ 2
    global const TRANSITION_WEIGHTS = quadrature.vectors[1, :] .^ 2
end
function transition_reference(sig1, sig2, x, y)
    nodes, weights = TRANSITION_NODES, TRANSITION_WEIGHTS
        v = (Float64(sig1)^2 + Float64(sig2)^2) / 2
        eta = (Float64(sig1)^2 - Float64(sig2)^2) / (2v)
        xb, yb = Float64(x), Float64(y)
        X, Y = xb / sqrt(v), yb / sqrt(v)
        ix = iy = jx = jy = 0.0
        for (z, weight) in zip(nodes, weights)
            density = exp(-z / 2 * (
                X^2 / (1 + eta * z) + Y^2 / (1 - eta * z)))
            fx = density / ((1 + eta * z)^1.5 * (1 - eta * z)^0.5)
            fy = density / ((1 + eta * z)^0.5 * (1 - eta * z)^1.5)
            ix += weight * fx
            iy += weight * fy
            jx += weight * z / (1 + eta * z) * fx
            jy += weight * z / (1 - eta * z) * fy
        end
    return (
        xb / v * ix,
        yb / v * iy,
        -(ix / v - xb^2 / v^2 * jx),
        -(iy / v - yb^2 / v^2 * jy),
    )
end
@testset "Near-round Gaussian transition" begin
    for T in (Float32, Float64)
        inner, outer = Octopus._near_round_eta_bounds(zero(T))
        @test inner == outer / T(2)
        @test Octopus._near_round_blend(inner) == (zero(T), zero(T))
        @test Octopus._near_round_blend(outer) == (one(T), zero(T))
        midpoint_weight, midpoint_derivative =
            Octopus._near_round_blend((inner + outer) / T(2))
        @test midpoint_weight ≈ T(0.5) rtol=4eps(T)
        @test midpoint_derivative > zero(T)

        moment_tolerance = T === Float32 ? 5.0e-6 : 1.0e-12
        for q in (prevfloat(T(2)), T(2), nextfloat(T(2)))
            actual_moments = Octopus._near_round_moments_0_6(q)
            reference_moments = setprecision(BigFloat, 256) do
                qb = BigFloat(q)
                eq = exp(-qb)
                moment = -expm1(-qb) / qb
                values = BigFloat[moment]
                for order in 1:6
                    moment = (order * moment - eq) / qb
                    push!(values, moment)
                end
                values
            end
            @test collect(Float64, actual_moments) ≈
                  Float64.(reference_moments) rtol=moment_tolerance
        end

        force_tolerance = T === Float32 ? 3.0e-5 : 5.0e-11
        response_tolerance = T === Float32 ? 3.0e-5 : 5.0e-11
        for eta in (zero(T), inner, T(0.75) * outer, outer, T(1.2) * outer)
            sig1, sig2 = sqrt(one(T) + eta), sqrt(one(T) - eta)
            for (x, y) in (
                    (T(1.0e-6), T(-5.0e-7)),
                    (T(0.2), T(-0.1)),
                    (T(1.3), T(0.7)),
                    (sqrt(T(0.0625)) * cos(T(pi / 16)),
                     sqrt(T(0.0625)) * sin(T(pi / 16))),
                    (sqrt(T(5)) * cos(T(15pi / 32)),
                     sqrt(T(5)) * sin(T(15pi / 32))))
                actual = Octopus._gaussian_beambeam_kick_response(
                    one(T), sig1, sig2, x, y)
                reference = transition_reference(sig1, sig2, x, y)
                force_error = hypot(
                    Float64(actual[1]) - reference[1],
                    Float64(actual[2]) - reference[2]) /
                    hypot(reference[1], reference[2])
                response_error = hypot(
                    Float64(actual[3]) - reference[3],
                    Float64(actual[4]) - reference[4]) /
                    hypot(reference[3], reference[4])
                @test force_error < force_tolerance
                @test response_error < response_tolerance
            end
        end

        core_coordinate = T === Float32 ? T(1.0e-4) : T(1.0e-8)
        for eta in (outer, T(0.001), T(0.1), T(0.9))
            sig1, sig2 = sqrt(one(T) + eta), sqrt(one(T) - eta)
            Kx, _ = gaussian_beambeam_kick(
                sig1, sig2, core_coordinate, zero(T))
            _, Ky = gaussian_beambeam_kick(
                sig1, sig2, zero(T), core_coordinate)
            gx = T(2) / (sig1 * (sig1 + sig2))
            gy = T(2) / (sig2 * (sig1 + sig2))
            @test Kx / core_coordinate ≈ gx rtol=32eps(T)
            @test Ky / core_coordinate ≈ gy rtol=32eps(T)
        end
    end

    _, outer = Octopus._near_round_eta_bounds(0.0)
    eta = 0.75 * outer
    A = Matrix(Diagonal([1 + eta, 1 - eta]))
    B = Matrix(Diagonal([0.03, -0.02]))
    Q = transpose(B) * (A \ B) + 0.3I
    transition_element = ThinStrongBeam(Octopus._thin_strong_beam_spec(;      # the kernel's own runtime (stage 2)
        kbb=0.7, covariance=covariance_xpxypy(A, B, Matrix(Q))))
    q0 = [0.4, 1.0e-4, -0.2, -1.5e-4, 0.0, 2.0e-4]
    mapq(q) = collect(transition_element(q...))
    h = 1.0e-5
    jacobian = hcat([(
        mapq(q0 .+ (collect(1:6) .== column) .* h) -
        mapq(q0 .- (collect(1:6) .== column) .* h)
    ) / (2h) for column in 1:6]...)
    symplectic_form = zeros(6, 6)
    for coordinate in (1, 3, 5)
        symplectic_form[coordinate, coordinate + 1] = 1
        symplectic_form[coordinate + 1, coordinate] = -1
    end
    residual = transpose(jacobian) * symplectic_form * jacobian - symplectic_form
    @test norm(residual, Inf) < 2.0e-8
end
@testset "Near-round precision support and tracking consumers" begin
    for T in (Float16,)
        error = try
            Octopus._near_round_eta_bounds(zero(T))
            nothing
        catch caught
            caught
        end
        @test error isa ArgumentError
        @test occursin(
            "supports only Float32, Float64 and BigFloat", sprint(showerror, error))
    end
    # BigFloat, the 256-bit reference's type, takes Float64's factor 64 (the rounding
    # simplification batch, unit U2): the outer edge (8/3 64 eps)^(1/4) is 2.3e-19 at 256
    # bits, so the reference takes the exact Faddeeva difference on every instance.
    setprecision(BigFloat, 256) do
        @test Octopus._near_round_conditioning_factor(BigFloat) == 64
        inner, outer = Octopus._near_round_eta_bounds(zero(BigFloat))
        @test inner isa BigFloat && 2.2e-19 < outer < 2.4e-19 && inner == outer / 2   # (the note said 1.3e-19: eps(BigFloat) is 2^-255)
    end

    for T in (Float32, Float64)
        inner, outer = Octopus._near_round_eta_bounds(zero(T))
        for eta in (inner / T(2), T(0.75) * outer, T(1.2) * outer)
            sigx = sqrt(one(T) + eta)
            sigy = sqrt(one(T) - eta)
            kbb = T(-2.0e-3)
            covariance = Matrix(Diagonal(T[
                sigx * sigx, sigx * sigx,
                sigy * sigy, sigy * sigy,
            ]))
            weak_strong = ThinStrongBeam(Octopus._thin_strong_beam_spec(T;       # the kernel's own runtime (stage 2)
                kbb=kbb, covariance=covariance))
            initial = (
                T(0.4), T(1.0e-4), T(-0.2),
                T(-1.5e-4), zero(T), T(2.0e-4),
            )
            weak_result = collect(weak_strong(initial...))

            soft_rep = Phase6DRep(([value] for value in initial)...)
            soft_source = (
                mx=zero(T), sx=sigx, mpx=zero(T), spx=sigx,
                covxpx=zero(T),
                my=zero(T), sy=sigy, mpy=zero(T), spy=sigy,
                covypy=zero(T),
            )
            Octopus._apply_slice_kick_one!(
                soft_rep, 1, soft_source, zero(T), kbb, zero(T), true, false)
            soft_result = collect(soft_rep[1])

            # Tolerance scaled to the KICK, not to the coordinate norm.
            # `isapprox` takes `max(atol, rtol*max(norm(a),norm(b)))`, and with
            # x = 0.4 dominating the norm, `rtol=atol=32eps(T)` came to
            # atol = 3.8e-6 on the Float32 leg -- against a total px kick of
            # 7.6e-4. That is a 0.50% error admitted in the very quantity being
            # compared, while the agreement actually observed is 1.5e-11:
            # 250,000x looser than the signal. The Float64 leg was sound only by
            # accident of eps (2026-08-05_b audit, U17b-4).
            kick_scale = max(abs(weak_result[2] - initial[2]),
                             abs(weak_result[4] - initial[4]))
            @test kick_scale > T(1.0e-5)          # the comparison has a signal
            tolerance = T(32) * eps(T) * kick_scale
            @test all(isfinite, weak_result)
            @test all(isfinite, soft_result)
            @test all(abs.(soft_result .- weak_result) .<= tolerance)
        end
    end
end
@testset "Weak-strong coupled covariance and longitudinal limits" begin
    uncoupled = transverse_covariance(;
        beta=(0.8, 1.2), alpha=(0.3, -0.2), sigma=(1.1, 0.7))
    coupling = XYCouplingSpec{Float64}(r1=0.08, r2=0.03, r3=-0.02, r4=0.05)
    # The per-slice kernel's own runtime throughout, through its internal builder (the public
    # `ThinStrongBeamSpec` was removed in the API cleanup, owner decision 6, 2026-12-05).
    coupled_spec = Octopus._thin_strong_beam_spec(;
        kbb=1.0e-7, beta=(0.8, 1.2), alpha=(0.3, -0.2),
        sigma=(1.1, 0.7), coupling=coupling,
        center=(2.0e-5, -1.0e-5, 3.0e-4),
        angle=(3.0e-4, -2.0e-4, 0.0),
        curvature=(2.0e-3, -1.0e-3, 0.0), virtual_drift=:hirata)
    coupled = ThinStrongBeam(coupled_spec)
    @test coupled.moments isa StrongTransverseMoments{Float64,true}
    @test transverse_covariance(coupled.moments) ≈
          transverse_covariance(Float64;
              beta=(0.8, 1.2), alpha=(0.3, -0.2), sigma=(1.1, 0.7),
              coupling=coupling)
    @test minimum(eigvals(Symmetric(transverse_covariance(coupled.moments)))) >= -1.0e-14
    @test_throws ArgumentError transverse_covariance(;
        beta=(1.0, 1.0), sigma=(1.0, 1.0), coupling=ones(4, 4))

    # 1. With no transverse force, every part of the longitudinal kick vanishes.
    zero_force = ThinStrongBeam(Octopus._thin_strong_beam_spec(;
        kbb=0.0, covariance=uncoupled, angle=(0.2, -0.1, 0.0)))
    initial = (0.4, 0.03, -0.2, -0.04, 0.6, 0.05)
    @test zero_force(initial...) == initial

    # 2-3. A static offset changes the field, while a static covariance and
    # static centroid contribute no direct longitudinal derivative.
    static_covariance = Diagonal([1.4, 0.0, 0.8, 0.0]) |> Matrix
    static = ThinStrongBeam(Octopus._thin_strong_beam_spec(;
        kbb=0.2, covariance=static_covariance,
        center=(0.1, -0.05, 0.0), angle=(0.0, 0.0, 0.0)))
    static_result = static(0.4, 0.0, -0.2, 0.0, 0.0, 0.0)
    @test static_result[2] != 0.0
    @test static_result[4] != 0.0
    @test static_result[6] ≈
          (static_result[2]^2 + static_result[4]^2) / 4 rtol=2.0e-13

    # 4. The legacy Twiss construction is exactly the block-moment formula.
    legacy = ThinStrongBeam(Octopus._thin_strong_beam_spec(;
        kbb=0.1, beta=(0.8, 1.2), alpha=(0.3, -0.2), sigma=(1.1, 0.7)))
    S = 0.37
    a, b, d, au, bu, du = Octopus._transport_transverse_moments(legacy.moments, S)
    emitx, emity = 1.1^2 / 0.8, 0.7^2 / 1.2
    gammax, gammay = (1 + 0.3^2) / 0.8, (1 + (-0.2)^2) / 1.2
    @test a ≈ emitx * (0.8 + 2S * 0.3 + S^2 * gammax)
    @test d ≈ emity * (1.2 + 2S * (-0.2) + S^2 * gammay)
    @test (b, bu) == (0.0, 0.0)
    @test au ≈ -2emitx * (0.3 + S * gammax)
    @test du ≈ -2emity * (-0.2 + S * gammay)

    # 5. A fixed nonzero tilt rotates the transverse kick but has no direct
    # longitudinal covariance term.
    fixed_tilt_covariance = covariance_xpxypy(
        [1.3 0.25; 0.25 0.9], zeros(2, 2), zeros(2, 2))
    fixed_tilt = ThinStrongBeam(Octopus._thin_strong_beam_spec(;
        kbb=0.3, covariance=fixed_tilt_covariance))
    _, fixed_tilt_direct = covariance_kick_and_direct_pz(
        fixed_tilt.moments, 0.2, 0.4, -0.3)
    @test fixed_tilt_direct == 0.0

    # 6. For a changing tilt, the implemented principal-axis expression
    # reproduces the invariant laboratory-frame Hessian contraction.
    L = [1.0 0.0 0.0 0.0;
         0.1 0.6 0.0 0.0;
         0.2 -0.1 0.8 0.0;
         -0.05 0.08 0.12 0.5]
    changing = ThinStrongBeam(Octopus._thin_strong_beam_spec(;
        kbb=0.7, covariance=L * transpose(L)))
    S = 0.23
    x, y = 0.31, -0.27
    _, changing_direct = covariance_kick_and_direct_pz(changing.moments, S, x, y)
    H = numerical_potential_hessian(changing.moments, S, x, y)
    _, _, _, au, bu, du = Octopus._transport_transverse_moments(changing.moments, S)
    invariant_direct = 0.25 * (H[1, 1] * au + 2H[1, 2] * bu + H[2, 2] * du)
    @test changing_direct ≈ invariant_direct rtol=2.0e-8 atol=2.0e-10

    # 7. At an exactly round collision covariance the invariant branch stays
    # finite and agrees with a numerical Hessian even when A_u is anisotropic.
    A = Matrix{Float64}(I, 2, 2)
    B = [0.05 0.03; -0.02 -0.04]
    Q = transpose(B) * B + 0.3 * Matrix{Float64}(I, 2, 2)
    round_changing = ThinStrongBeam(Octopus._thin_strong_beam_spec(;
        kbb=0.7, covariance=covariance_xpxypy(A, B, Q)))
    _, round_direct = covariance_kick_and_direct_pz(
        round_changing.moments, 0.0, 0.31, -0.27)
    Hround = numerical_potential_hessian(
        round_changing.moments, 0.0, 0.31, -0.27)
    _, _, _, rau, rbu, rdu = Octopus._transport_transverse_moments(
        round_changing.moments, 0.0)
    round_invariant = 0.25 * (
        Hround[1, 1] * rau + 2Hround[1, 2] * rbu + Hround[2, 2] * rdu)
    @test isfinite(round_direct)
    @test round_direct ≈ round_invariant rtol=2.0e-8 atol=2.0e-10

    # 8. The source-centroid term combines with the Hirata slingshot exactly.
    moving = ThinStrongBeam(Octopus._thin_strong_beam_spec(;
        kbb=0.2, covariance=static_covariance,
        center=(0.1, -0.05, 0.0), angle=(0.03, -0.02, 0.0)))
    q = (0.4, 0.01, -0.2, -0.015, 0.0, 0.02)
    moved = moving(q...)
    Fx, Fy = moved[2] - q[2], moved[4] - q[4]
    expected_dpz = (
        moved[2]^2 + moved[4]^2 - q[2]^2 - q[4]^2) / 4 +
        0.5 * (Fx * moving.pxo + Fy * moving.pyo)
    @test moved[6] - q[6] ≈ expected_dpz rtol=2.0e-13

    # 9. The complete coupled map remains six-dimensionally symplectic with
    # nonzero centroid angle, curvature, b_u, and theta_u.
    q0 = [0.4, 1.0e-4, -0.2, -1.5e-4, 1.2e-3, 2.0e-4]
    mapq(q) = collect(coupled(q...))
    h = 3.0e-7
    jacobian = hcat([(
        mapq(q0 .+ (collect(1:6) .== column) .* h) -
        mapq(q0 .- (collect(1:6) .== column) .* h)
    ) / (2h) for column in 1:6]...)
    symplectic_form = zeros(6, 6)
    for coordinate in (1, 3, 5)
        symplectic_form[coordinate, coordinate + 1] = 1
        symplectic_form[coordinate + 1, coordinate] = -1
    end
    residual = transpose(jacobian) * symplectic_form * jacobian - symplectic_form
    @test norm(residual, Inf) < 2.0e-8
end
@testset "Virtual drifts: the named three are symplectic, the unsafe two are not" begin
    # ThinStrongBeamSpec claims all three named drifts are exact flows of their
    # own Hamiltonian and therefore symplectic. Only :hirata was checked.
    #
    # The step scan is what makes this a proof rather than a threshold: a
    # symplectic map's finite-difference residual is truncation error and falls
    # as step^2, while a structurally non-symplectic map's residual is flat.
    # The two UnsafeVirtualDrift models are the negative control -- without
    # them a passing tolerance says nothing about discriminating power.
    covariance = [
        1.21e-8   1.0e-9   2.4e-9  -3.0e-10
        1.0e-9    4.0e-8   2.0e-10  1.5e-9
        2.4e-9    2.0e-10  6.4e-9  -6.0e-10
       -3.0e-10   1.5e-9  -6.0e-10  2.25e-8
    ]
    q0 = [4.0e-4, 1.0e-4, -2.0e-4, -1.5e-4, 1.2e-3, 2.0e-4]
    form = zeros(6, 6)
    for coordinate in (1, 3, 5)
        form[coordinate, coordinate + 1] = 1
        form[coordinate + 1, coordinate] = -1
    end
    drift_residual(drift, step) = begin
        element = ThinStrongBeam(Octopus._thin_strong_beam_spec(Float64;      # the kernel's own runtime (stage 2)
            kbb=1.0e-8, covariance=covariance, center=(2.0e-5, -1.0e-5, 3.0e-4),
            angle=(3.0e-4, -2.0e-4, 0.0), virtual_drift=drift))
        jacobian = hcat([(
            collect(element((q0 .+ (collect(1:6) .== column) .* step)...)) -
            collect(element((q0 .- (collect(1:6) .== column) .* step)...))
        ) / (2step) for column in 1:6]...)
        norm(transpose(jacobian) * form * jacobian - form, Inf)
    end

    for drift in (:hirata, :chromatic, :exact)
        fine = drift_residual(drift, 3.0e-7)
        coarse = drift_residual(drift, 3.0e-6)
        @test fine < 5.0e-7
        # step^2: a decade coarser must cost about two decades of residual.
        @test 50 < coarse / fine < 200
    end

    for drift in (UnsafeVirtualDrift(:chromatic_frozen_energy),
                  UnsafeVirtualDrift(:paraxial_frozen_longitudinal))
        fine = drift_residual(drift, 3.0e-7)
        coarse = drift_residual(drift, 3.0e-6)
        @test fine > 1.0e-5
        # Flat under refinement: the violation is structural, not truncation.
        @test isapprox(coarse, fine; rtol=0.05)
    end
end
@testset "The chromatic composite kicks at the collision point's own S and is symplectic to the dual-Jacobian floor (F-119)" begin
    # 2026-10-18 audit F-119 (fix batch 3, unit I). `_thin_strong_beam_track` hands the kick
    # the S the forward drift returns. The chromatic flow moves z (`z* = z + 2 S phi`) and the
    # drift returned the INTERACTION-POINT S, so the kick's potential depended on the
    # collision-point momenta through phi(px, py, pz): its momentum updates were not the
    # gradient of a function of positions and the composite D^-1 B D was not symplectic at
    # first order in phi. Hirata leaves z alone and the exact drift solves for its
    # collision-point z, which is why only `:chromatic` failed. The finite-difference check
    # above ("Virtual drifts: the named three are symplectic ...", step 3e-7, tolerance 5e-7)
    # sits at its truncation floor of 7.9e-8 and could not see a 4.5e-12 residual at its
    # kbb = 1e-8; dual-number Jacobians are exact and can.
    #
    # (a) The mechanism: the S the forward chromatic drift returns IS the collision point's
    #     own (z* - zo)/2, read off the drifted z (one subtraction and one halving: within an
    #     ulp of S). Unfixed it was the interaction-point S, 1.25e-10 and 8.1e-9 relative away
    #     on these two points (probe red_baseline.jl of the unit).
    zo = 3.0e-4
    for u in ((0.8e-4, 1.0e-5, 0.4e-4, -2.0e-5, 3.0e-3, 1.0e-4),
              (4.0e-4, 1.0e-4, -2.0e-4, -1.5e-4, 1.2e-3, 2.0e-4))
        x, px, y, py, z, pz, S = Octopus._forward_virtual_drift(ChromaticDrift(), u..., zo)
        @test abs(S - (z - zo) / 2) <= eps(abs(S))
        # and the collision point did move: the two S differ by the factor 1 + phi
        @test abs(S - (u[5] - zo) / 2) > 1.0e-14
    end
    # (b) The property: max |J' S J - S| of the dual Jacobian of the one-element map on the
    #     audit's probe-H fixture (an elliptic 110 x 12 um beam with alpha, centre, angle and
    #     curvature) at kbb = 1e-5 -- a kick of 0.07 rad, far beyond physical, chosen so the
    #     first-order defect is large. Measured unfixed: chromatic 4.54e-9 (thin) and 1.43e-3
    #     (five slices); fixed: 2.1e-13 and 1.7e-13, the floor `:hirata` and `:exact` sit at
    #     (1.5e-13 / 4.3e-13 thin, 2.0e-13 / 1.7e-13 sliced). The tolerance 1e-11 is ~50x the
    #     fixed floor, 450x below the thin defect and 1e8 below the sliced one; every model is
    #     held to it, so the two controls are checked by the same number.
    S6 = zeros(6, 6)
    for (q, p) in ((1, 2), (3, 4), (5, 6))
        S6[q, p] = 1.0
        S6[p, q] = -1.0
    end
    u0 = [0.8e-4, 1.0e-5, 0.4e-4, -2.0e-5, 3.0e-3, 1.0e-4]
    residual(el) = (J = ForwardDiff.jacobian(u -> collect(el(u...)), u0); maximum(abs, J' * S6 * J - S6))
    kick_of(drift) = (; kbb=1.0e-5, beta=(0.8, 0.07), alpha=(0.3, -0.2), sigma=(110.0e-6, 12.0e-6),
                      center=(2.0e-6, -1.0e-6, 0.0), angle=(3.0e-4, -2.0e-4, 0.0),
                      curvature=(2.0e-3, -1.0e-3, 0.0), virtual_drift=drift)
    for drift in (:hirata, :chromatic, :exact)
        thin = compile_runtime(Octopus._thin_strong_beam_spec(Float64; kick_of(drift)...))    # the kernel's own runtime (stage 2)
        sliced = compile_runtime(GaussianStrongBeamSpec{Float64}(; kick_of(drift)..., ns=5, sigz=7.0e-3))
        @testset let model = drift, thin_residual = residual(thin), sliced_residual = residual(sliced)
            @test thin_residual < 1.0e-11
            @test sliced_residual < 1.0e-11
        end
    end
end
@testset "The exact drift's forward form is cancellation-free: its BigFloat reference and its round trip within the round class (F-120)" begin
    # 2026-10-18 audit F-120 (fix batch 3, unit I). The forward exact drift formed
    # `H = 1 + pz - ps`, the difference of two O(1) quantities, 4e-5 of relative precision lost
    # at these momenta, where the reverse drift has always used the small-quantity closed
    # form. On one backend that is ~1e-16 absolute in H; `pz -= H/2` carries it as ~900 ulps
    # of pz's SCALE (5e-4 here), and across backends the device's fused radicand turned it
    # into 1024 to 4096 ulps against declared classes of 8 (round thin), 64 (round sliced)
    # and 2048 (elliptic). The identity px^2 + py^2 = (1 + pz - ps)(1 + pz + ps) gives the
    # cancellation-free form the kernel uses now (theory note
    # beam_beam_longitudinal_kick.md, 7.2).
    #
    # Measured on the 400-particle contract fixture in ulps of each coordinate's scale (the
    # measure of `_cross_backend_agreement`): unfixed pz 891.5 against its 256-bit reference
    # and 891.5 in the forward-reverse round trip, every other coordinate <= 1.0; fixed pz
    # 0.5 and 0.0. Tolerances: 4 ulps against the reference (the few roundings of
    # a cancellation-free form; 200x below the defect) and the round thin beam's declared
    # class bound of 8 for the round trip (`_cross_backend_rounding`, the bound the `:exact`
    # option is measured against in the cross-backend table).
    base = Octopus._contract_default_initial_rep(400, Float64)
    drift = ExactHamiltonianDrift()
    zo = 0.0
    reference(u...) = setprecision(BigFloat, 256) do
        x, px, y, py, z, pz, zob = map(big, (u..., zo))
        ps = sqrt((1 + pz) * (1 + pz) - px * px - py * py)
        H = 1 + pz - ps                      # harmless at 256 bits: the reference, not the kernel
        rr = H / (2ps)
        z2 = (z + rr * zob) / (1 + rr)
        S = (z2 - zob) / 2
        (x + px / ps * S, px, y + py / ps * S, py, z - H / ps * S, pz - H / 2)
    end
    err = zeros(6); scale = zeros(6); trip = zeros(6); trip_scale = zeros(6)
    for i in 1:length(base.x)
        u = (base.x[i], base.px[i], base.y[i], base.py[i], base.z[i], base.pz[i])
        f = Octopus._forward_virtual_drift(drift, u..., zo)
        r = reference(u...)
        b = Octopus._reverse_virtual_drift(drift, f[1:6]..., zo)
        for k in 1:6
            err[k] = max(err[k], abs(Float64(big(f[k]) - r[k])))
            scale[k] = max(scale[k], abs(f[k]))
            trip[k] = max(trip[k], abs(b[k] - u[k]))
            trip_scale[k] = max(trip_scale[k], abs(u[k]), abs(b[k]))
        end
    end
    @testset let reference_ulps = err ./ eps.(scale), round_trip_ulps = trip ./ eps.(trip_scale)
        @test all(<=(4.0), reference_ulps)
        @test all(<=(8.0), round_trip_ulps)
    end
    # The reverse form is exact, not approximate (the note's closed-form inverse), so the round
    # trip measures the forward form's rounding alone; and the mechanism, named: on this
    # fixture `1 + pz - ps` and `(px^2 + py^2)/(1 + pz + ps)` differ by up to 4.0e-5 relative.
    worst = 0.0
    for i in 1:length(base.x)
        px, py, pz = base.px[i], base.py[i], base.pz[i]
        ps = sqrt((1 + pz)^2 - px^2 - py^2)
        q = px^2 + py^2
        worst = max(worst, abs((1 + pz - ps) - q / (1 + pz + ps)) / (q / (1 + pz + ps)))
    end
    @test 1.0e-6 < worst < 1.0e-3
end
@testset "hvoffset keys are validated by name and the Float32 Gaussian with hvoffset compiles in Float32 (F-122, F-123)" begin
    # 2026-10-18 audit F-122, F-123 (fix batch 3, unit I). Every key of the hvoffset Dict was
    # read with `get(hvoffset, key, default)`: a misspelled or missing key, String keys or a
    # non-positive frequency produced exactly the element built WITHOUT hvoffset (frequency
    # defaulted to -1, the waveform to zeros), and a tuple died with a MethodError from `get`.
    # And the waveform's Float64 constants promoted a Float32 Gaussian's offsets to Float64,
    # so its struct constructor died with a `convert` MethodError.
    # Stage 2 of docs/design/strong_beam_element.md: the waveform Dict is given through
    # `offset_slices!` / `offset_slices` (the constructor's hvoffset keyword was removed in the API
    # cleanup, pinned by "The strong beam's removed spellings are refused by name ..."); one helper,
    # `_validated_hvoffset`, checks it by name. Since plan step 4 the waveform has no other route: the
    # stored `hvoffset` the flexible form's compile used to validate here is refused on every route
    # (`_REMOVED_STORED_KEYS`, walked by "Removed stored keys: ..." in lattice_machine.jl).
    gsb(; kw...) = GaussianStrongBeamSpec(; kbb=1.0e-8, beta=(1.0, 1.0), sigma=(1.0e-4, 1.0e-4), ns=3, sigz=0.01, kw...)
    refused(hv, needle) = begin
        err = try
            offset_slices!(gsb(), hv)
            nothing
        catch e
            e
        end
        err isa ArgumentError && occursin(needle, sprint(showerror, err))
    end
    @test refused(Dict(:dim => :x, :coef => 1.0), "missing :frequency")
    @test refused(Dict(:dim => :x, :coef => 1.0, :freq => 1.0e9), "unknown key(s) :freq")
    @test refused(Dict("dim" => "y", "coef" => 1.0, "frequency" => 1.0e9), "unknown key(s)")
    @test_throws ArgumentError offset_slices!(gsb(), (1.0e-6, -2.0e-6))                       # a tuple is no shape
    @test refused(Dict(:dim => :x, :coef => 1.0, :frequency => -1.0), "frequency must be a positive")
    @test refused(Dict(:dim => :z, :coef => 1.0, :frequency => 1.0e9), "dim must be :x or :y")
    @test refused(Dict(:coef => 1.0, :frequency => 1.0e9, :harmonics => Dict(0 => 1.0)), "harmonics entries")
    # The flexible form refuses the stored key by name before a spec exists (plan step 4), whatever the Dict.
    flex = try
        ElementSpec{:gaussian_strong_beam}(Dict{Symbol,Any}(
            :thin => Octopus.params(gsb())[:thin], :ns => 3, :sigz => 0.01, :hvoffset => Dict(:coef => 1.0)))
        "ACCEPTED"
    catch e
        sprint(showerror, e)
    end
    @test occursin("`hvoffset`", flex) && occursin("removed in the API cleanup", flex) && occursin("offset_slices!", flex)
    # The complete Dict builds the waveform `_crab_offsets` builds, on x or on y as asked.
    good = compile_runtime(offset_slices(gsb(), Dict(:dim => :y, :coef => 1.0, :frequency => 1.0e9)))
    @test good.slice_voffset == collect(Octopus._crab_offsets(Tuple(good.slice_center), 1.0, 1.0e9, Dict(1 => 1.0)))
    @test all(iszero, good.slice_hoffset) && any(!iszero, good.slice_voffset)
    # F-123: a Float32 element with Float32 offsets, the Float64 waveform rounded. The waveform
    # `-coef (sin(k z)/k - z)` is the difference of two quantities of z's size (1e-2) some two
    # decades apart, so Float32 keeps about 5 of its 7 digits: the tolerance is that cancellation
    # ratio, measured in the test, times 8 eps(Float32).
    hv = Dict(:dim => :x, :coef => 1.0, :frequency => 1.0e9)
    e32 = compile_runtime(offset_slices(GaussianStrongBeamSpec{Float32}(kbb=1f-8, beta=(1f0, 1f0), sigma=(1f-4, 1f-4),
                                                                        ns=3, sigz=0.01f0), hv))
    e64 = compile_runtime(offset_slices(gsb(), hv))
    @test eltype(e32.slice_hoffset) === Float32 && typeof(e32.thin.kbb) === Float32
    nonzero = filter(!iszero, e64.slice_hoffset)
    ratio = maximum(abs, e64.slice_center) / minimum(abs, nonzero)
    @test e32.slice_hoffset ≈ Float32.(e64.slice_hoffset) rtol=8 * ratio * eps(Float32)
end
@testset "The strong beam's inert longitudinal components and a degenerate transverse covariance are refused by name (F-124, F-125)" begin
    # 2026-10-18 audit F-124, F-125 (fix batch 3, unit I). angle[3] (pzo), curvature[3] (ppzo)
    # and mean[6] were accepted, stored, threaded through every kernel argument list and read
    # by nothing: 0.05 and 7.0 tracked bit-identically to 0, luminosity included. And an
    # explicit covariance with a zero position variance passed the PSD check and compiled to
    # an element whose kernels took their early return for every particle -- no kick,
    # luminosity 0.0, silently.
    # Stage 2 of docs/design/strong_beam_element.md: the strong beam is spelled as the
    # self-contained GaussianStrongBeamSpec (ns = 1 for the one-slice case); `mean`, a constructor
    # keyword removed in the API cleanup, keeps its F-124 pin on the stored form in "The strong
    # beam's removed spellings are refused by name ...".
    refused(f, needle) = begin
        err = try
            f()
            nothing
        catch e
            e
        end
        err isa ArgumentError && occursin(needle, sprint(showerror, err))
    end
    kick = (; kbb=1.0e-8, beta=(1.0, 1.0), sigma=(1.0e-4, 1.0e-4))
    @test refused(() -> GaussianStrongBeamSpec(; kick..., ns=1, angle=(1.0e-4, 0.0, 5.0e-2)), "angle[3] = 0.05 is not read")
    @test refused(() -> GaussianStrongBeamSpec(; kick..., ns=1, curvature=(0.0, 0.0, 7.0)), "curvature[3] = 7.0 is not read")
    # Zero stays accepted on every route, and the flexible forms are checked at compile.
    @test GaussianStrongBeamSpec(; kick..., ns=1, angle=(1.0e-4, -2.0e-4, 0.0), curvature=(1.0e-3, -2.0e-3, 0.0)) isa ElementSpec
    kernel = Octopus.params(GaussianStrongBeamSpec(; kick..., ns=1))[:thin]
    raw_thin = ElementSpec{:thin_strong_beam}(merge(getfield(kernel, :params), Dict{Symbol,Any}(:angle => (0.0, 0.0, 1.0e-3))))
    @test refused(() -> compile_runtime(raw_thin), "angle[3] = 0.001 is not read")
    # The effectiveness contract's joint move keeps the two tuples CHECKED rather than
    # rejected: the transverse components moved, the inert one at zero (the suite's ratchet
    # 549 / 34 / 23 in "Element parameter effectiveness" is what this protects).
    for key in (:angle, :curvature)
        moves = Octopus._perturb_coupled_overrides(:thin_strong_beam, key, Dict{Symbol,Any}(key => (0.0, 0.0, 0.0)))
        @test moves !== nothing && length(moves) == 1
        move = moves[1][key]
        @test move[3] == 0.0 && move[1] != 0.0 && move[2] != 0.0
        @test GaussianStrongBeamSpec(; kick..., ns=1, key => move) isa ElementSpec
    end
    # F-125: the position variances and, coupled, the position block's determinant.
    @test refused(() -> GaussianStrongBeamSpec(kbb=1.0e-4, covariance=zeros(4, 4), ns=1), "position variances must be positive")
    @test refused(() -> GaussianStrongBeamSpec(kbb=1.0e-4, covariance=Matrix(Diagonal([0.0, 1.0e-8, 1.0e-8, 1.0e-8])), ns=1), "cov[1,1] = 0.0")
    @test refused(() -> GaussianStrongBeamSpec(kbb=1.0e-4, covariance=[1.0e-8 0.0 1.0e-8 0.0; 0.0 1.0e-8 0.0 0.0;
                                                                        1.0e-8 0.0 1.0e-8 0.0; 0.0 0.0 0.0 1.0e-8], ns=1),
                  "positive definite")
    # Zero MOMENTUM variances stay legal (the static-covariance fixture of "Weak-strong coupled
    # covariance and longitudinal limits"), and the 6 x 6 route is checked through its
    # conditional moments: x = 0.01 z exactly leaves a conditional x variance that is a rounding
    # residue (1.7e-24 measured against a 1e-8 variance), below the covariance's floor of
    # 100 eps max|cov| = 2.2e-22 that "positive" means here.
    @test GaussianStrongBeamSpec(kbb=0.2, covariance=Matrix(Diagonal([1.4, 0.0, 0.8, 0.0])), ns=1) isa ElementSpec
    degenerate6 = zeros(6, 6)
    degenerate6[1, 1] = 1.0e-8; degenerate6[2, 2] = 1.0e-8; degenerate6[3, 3] = 1.0e-8; degenerate6[4, 4] = 1.0e-8
    degenerate6[5, 5] = 1.0e-4; degenerate6[6, 6] = 1.0e-6
    degenerate6[1, 5] = degenerate6[5, 1] = 1.0e-6
    @test refused(() -> compile_runtime(GaussianStrongBeamSpec(; kick..., ns=3, covariance=degenerate6)),
                  "position variances must be positive")
end
@testset "Conditional 6D Gaussian strong-beam slicing" begin
    transverse = transverse_covariance(;
        beta=(0.7, 0.9), alpha=(0.1, -0.2), sigma=(1.2e-3, 0.8e-3))
    longitudinal = [4.0e-4 3.0e-5; 3.0e-5 9.0e-6]
    crab = (0.12, -0.03, 0.04, 0.02)
    momentum = (0.5, 0.1, -0.2, 0.3)
    covariance6 = gaussian_strong_beam_covariance(
        transverse, longitudinal;
        crab_dispersion=crab, momentum_dispersion=momentum)
    conditional, slope = Octopus._conditional_transverse_gaussian(
        covariance6, Float64)
    conditional_delta_variance = longitudinal[2, 2] -
        longitudinal[1, 2]^2 / longitudinal[1, 1]
    # `momentum` is the canonical eta (owner decision 2026-10-18, one convention
    # within Octopus); the covariance is physical, so the slicing sees the
    # slope eta / h with h = 1 - zeta' S_4 eta -- 0.957 here, the pair sitting
    # in conjugate components -- written out as an independent witness of the
    # builder's conversion. Until 2026-10-18 the parameter was the slope.
    h = 1 - (crab[1] * momentum[2] - crab[2] * momentum[1] +
             crab[3] * momentum[4] - crab[4] * momentum[3])
    slope_eta = collect(momentum) ./ h
    expected_slope = collect(crab) .+ slope_eta .* longitudinal[1, 2] / longitudinal[1, 1]
    expected_conditional = transverse +
        slope_eta * transpose(slope_eta) * conditional_delta_variance
    @test collect(slope) ≈ expected_slope
    @test conditional ≈ expected_conditional rtol=2.0e-13 atol=1.0e-15

    # Pure crab dispersion changes only conditional slice centroids/angles.
    pure_crab6 = gaussian_strong_beam_covariance(
        transverse, Diagonal([4.0e-4, 9.0e-6]) |> Matrix;
        crab_dispersion=crab)
    pure_crab_conditional, pure_crab_slope =
        Octopus._conditional_transverse_gaussian(pure_crab6, Float64)
    @test pure_crab_conditional ≈ transverse
    @test collect(pure_crab_slope) ≈ collect(crab)

    # The self-contained element (stage 2): with a 6 x 6 covariance each slice's conditional
    # covariance replaces the kernel's own, so the 6 x 6 alone describes the beam (S6).
    kick = (; kbb=1.0e-4, center=(1.0e-5, -2.0e-5, 3.0e-3), angle=(4.0e-4, -3.0e-4, 0.0))
    sliced = GaussianStrongBeam(GaussianStrongBeamSpec(; kick..., ns=3, covariance=covariance6))
    @test transverse_covariance(sliced.thin.moments) ≈ conditional
    @test sliced.slice_hoffset ≈ expected_slope[1] .* sliced.slice_center
    @test sliced.slice_pxoffset ≈ expected_slope[2] .* sliced.slice_center
    @test sliced.slice_voffset ≈ expected_slope[3] .* sliced.slice_center
    @test sliced.slice_pyoffset ≈ expected_slope[4] .* sliced.slice_center
    @test sliced.thin.zo == 3.0e-3

    # A nonlinear crab waveform composes with, rather than replaces, the
    # linear centroid slope contained in the six-dimensional covariance.
    crabbed = GaussianStrongBeam(offset_slices(GaussianStrongBeamSpec(; kick..., ns=3, covariance=covariance6),
        Dict(:dim => :x, :coef => 2.0e-4, :frequency => 4.0e8, :harmonics => Dict(1 => 1.0))))
    waveform = Octopus._crab_offsets(
        Tuple(crabbed.slice_center), 2.0e-4, 4.0e8, Dict(1 => 1.0))
    @test crabbed.slice_hoffset ≈
          expected_slope[1] .* crabbed.slice_center .+
          collect(waveform)

    # PSD validation is relative to the covariance scale, including small
    # physical beam covariances.
    @test_throws ArgumentError GaussianStrongBeamSpec(;
        kbb=1.0, covariance=Diagonal([1.0e-12, -1.0e-15, 1.0e-12, 1.0e-12]), ns=1)

    # Turn modulation is workflow state, not part of the collision element.
    @test !isdefined(Octopus, :LinearTurnSignal)
end
@testset "Strong beam element stage 1 (docs/design/strong_beam_element.md S1-S6): the self-contained GaussianStrongBeamSpec" begin
    kbb = 1.0e-8; β = (0.82, 0.075); α = (0.01, -0.02); σ = (110.0e-6, 12.0e-6)
    ctr = (2.0e-6, -1.0e-6, 0.0); ang = (1.0e-5, 0.0, 0.0)
    norm(s) = Dict(k => (k === :thin ? Octopus.params(v) : v) for (k, v) in Octopus.params(s))
    kern(s) = Octopus.params(Octopus.params(s)[:thin])
    same(a, b) = (transverse_covariance(a.thin.moments) == transverse_covariance(b.thin.moments) && a.thin.kbb == b.thin.kbb &&
                  (a.thin.xo, a.thin.pxo, a.thin.yo, a.thin.pyo, a.thin.zo, a.thin.pzo) ==
                  (b.thin.xo, b.thin.pxo, b.thin.yo, b.thin.pyo, b.thin.zo, b.thin.pzo) &&
                  a.slice_center == b.slice_center && a.slice_weight == b.slice_weight && a.slice_hoffset == b.slice_hoffset &&
                  a.slice_voffset == b.slice_voffset && a.slice_pxoffset == b.slice_pxoffset && a.slice_pyoffset == b.slice_pyoffset)
    new = GaussianStrongBeamSpec{Float64}(; kbb=kbb, klum=2.0, beta=β, alpha=α, sigma=σ, center=ctr, angle=ang,
                                          virtual_drift=:chromatic, ns=5, sigz=7.0e-3, slice_method=:equal_area)
    # --- S1: the kernel is stored as thin; the beta/alpha/sigma and the 4 x 4 routes build one spec, typed and untyped ----
    kernel = Octopus.params(new)[:thin]
    @test kernel isa ElementSpec{:thin_strong_beam}
    @test kern(new)[:kbb] == kbb && kern(new)[:klum] == 2.0 && kern(new)[:center] == ctr && kern(new)[:angle] == ang
    @test kern(new)[:virtual_drift] isa typeof(Octopus._virtual_drift(:chromatic)) && kern(new)[:numeric_type] === Float64
    cov4 = kern(new)[:covariance]
    @test cov4 == transverse_covariance(Float64; beta=β, alpha=α, sigma=σ)
    @test norm(GaussianStrongBeamSpec{Float64}(; kbb=kbb, klum=2.0, covariance=cov4, center=ctr, angle=ang, virtual_drift=:chromatic,
                                               ns=5, sigz=7.0e-3, slice_method=:equal_area)) == norm(new)                 # the 4 x 4 route
    untyped = GaussianStrongBeamSpec(; kbb=kbb, klum=2.0, beta=β, alpha=α, sigma=σ, center=ctr, angle=ang,
                                     virtual_drift=:chromatic, ns=5, sigz=7.0e-3, slice_method=:equal_area)
    @test !haskey(kern(untyped), :numeric_type) && kern(untyped)[:covariance] == cov4                                # the untyped kernel is unstamped
    @test norm(untyped) == norm(GaussianStrongBeamSpec(; kbb=kbb, klum=2.0, covariance=cov4, center=ctr, angle=ang,
                                                       virtual_drift=:chromatic, ns=5, sigz=7.0e-3, slice_method=:equal_area))
    # --- S1: ns = 1 is the 4D case: one slice at z = 0 with weight 1, with or without sigz, for every rule but :equal_width
    one_slice = compile_runtime(GaussianStrongBeamSpec{Float64}(; kbb=kbb, beta=β, alpha=α, sigma=σ, ns=1, sigz=7.0e-3))
    @test one_slice.slice_center == [0.0] && one_slice.slice_weight == [1.0] && transverse_covariance(one_slice.thin.moments) == cov4
    for m in Octopus.SLICE_METHODS
        m === :equal_width && continue
        @test same(compile_runtime(GaussianStrongBeamSpec{Float64}(; kbb=kbb, beta=β, alpha=α, sigma=σ, ns=1, slice_method=m)),
                   compile_runtime(GaussianStrongBeamSpec{Float64}(; kbb=kbb, beta=β, alpha=α, sigma=σ, ns=1, sigz=7.0e-3, slice_method=m)))
    end
    @test same(compile_runtime(GaussianStrongBeamSpec{Float64}(; kbb=kbb, beta=β, alpha=α, sigma=σ, ns=1, sigz=7.0e-3,
                                                               slice_method=:equal_width, slice_width=1.0e-3)), one_slice)
    @test_throws ArgumentError compile_runtime(GaussianStrongBeamSpec{Float64}(; kbb=kbb, beta=β, alpha=α, sigma=σ, ns=1, slice_method=:equal_width))  # its width and length, as for every ns
    @test_throws ArgumentError compile_runtime(GaussianStrongBeamSpec{Float64}(; kbb=kbb, beta=β, alpha=α, sigma=σ, ns=3))                             # more slices need the length
    # --- S1: exclusivity and the required pieces, refused by name ---------------------------------------------------
    @test_throws ArgumentError GaussianStrongBeamSpec{Float64}(; thin=kernel, kbb=kbb, ns=5, sigz=7.0e-3)
    @test_throws ArgumentError GaussianStrongBeamSpec{Float64}(; thin=kernel, covariance=cov4, ns=5, sigz=7.0e-3)      # a 4 x 4 beside thin
    @test_throws ArgumentError GaussianStrongBeamSpec{Float64}(; ns=5, sigz=7.0e-3)                                    # neither thin nor kbb
    @test_throws ArgumentError GaussianStrongBeamSpec{Float64}(; kbb=kbb, ns=5, sigz=7.0e-3)                           # no transverse optics
    @test_throws ArgumentError GaussianStrongBeamSpec{Float64}(; kbb=kbb, beta=β, sigma=σ, covariance=zeros(5, 5), ns=5, sigz=7.0e-3)
    # --- S1: a point without dispersion is the flat route's optics ----------------------------------------------------
    o = LinearOptics(; beta=(β..., 90.0), alpha=(α..., 0.0), R=(0.05, 0.01, -0.02, 0.03))
    @test norm(GaussianStrongBeamSpec{Float64}(; kbb=kbb, optics=o, sigma=σ, ns=3, sigz=7.0e-3)) ==
          norm(GaussianStrongBeamSpec{Float64}(; kbb=kbb, beta=β, alpha=α, coupling=XYCouplingSpec{Float64}(o.twiss), sigma=σ, ns=3, sigz=7.0e-3))
    @test_throws ArgumentError GaussianStrongBeamSpec{Float64}(; kbb=kbb, optics=o, beta=β, sigma=σ, ns=3, sigz=7.0e-3)             # flat beside the point
    @test_throws ArgumentError GaussianStrongBeamSpec{Float64}(; kbb=kbb, optics=o, sigma=σ, sigma_delta=1e-3, ns=3, sigz=7.0e-3)   # sigma_delta unread
    @test_throws ArgumentError GaussianStrongBeamSpec{Float64}(; kbb=kbb, optics=(β, α), sigma=σ, ns=3, sigz=7.0e-3)
    # --- S2: a dispersive point builds the 6 x 6 through the analysis's own conversion --------------------------------
    od = LinearOptics(; beta=(β..., 90.0), alpha=(α..., 0.0), R=(0.05, 0.01, -0.02, 0.03),
                      zeta=(2.0e-3, 1.0e-4, 0.0, 0.0), eta=(0.3, 0.02, 0.0, 0.0))
    @test_throws ArgumentError GaussianStrongBeamSpec{Float64}(; kbb=kbb, optics=od, sigma=σ, ns=3, sigz=7.0e-3)                    # needs sigma_delta
    @test_throws ArgumentError GaussianStrongBeamSpec{Float64}(; kbb=kbb, optics=od, sigma=σ, sigma_delta=1e-3, ns=3)                 # needs sigz
    @test_throws ArgumentError GaussianStrongBeamSpec{Float64}(; kbb=kbb, optics=od, sigma=σ, sigma_delta=-1e-3, ns=3, sigz=7.0e-3)
    gd = GaussianStrongBeamSpec{Float64}(; kbb=kbb, optics=od, sigma=σ, sigma_delta=1e-3, ns=3, sigz=7.0e-3)
    free = LinearOptics(; beta=(β..., 90.0), alpha=(α..., 0.0), R=(0.05, 0.01, -0.02, 0.03))
    t4 = transverse_covariance(Float64; beta=β, alpha=α, sigma=σ, coupling=XYCouplingSpec{Float64}(free.twiss))
    expected6 = gaussian_strong_beam_covariance(t4, [7.0e-3^2 0.0; 0.0 1e-6];
                                                crab_dispersion=od.dispersion.zeta, momentum_dispersion=od.dispersion.eta)
    @test Octopus.params(gd)[:covariance] == expected6
    @test kern(gd) == kern(GaussianStrongBeamSpec{Float64}(; kbb=kbb, optics=free, sigma=σ, ns=3, sigz=7.0e-3))          # the kernel takes the point without its dispersion
    @test_throws ArgumentError GaussianStrongBeamSpec{Float64}(; kbb=kbb, optics=od, sigma=σ, sigma_delta=1e-3, covariance=expected6, ns=3, sigz=7.0e-3)
    cg = compile_runtime(gd)
    slope = Octopus._conditional_transverse_gaussian(expected6, Float64)[2]
    @test slope[1] != 0 && slope[3] == 0
    @test cg.slice_hoffset ≈ slope[1] .* cg.slice_center && cg.slice_pxoffset ≈ slope[2] .* cg.slice_center     # zeta tilts the slices
    @test transverse_covariance(cg.thin.moments) ≈ Octopus._conditional_transverse_gaussian(expected6, Float64)[1]  # eta widens them
    # --- S3: the bunch's tilt at compile; the user's offsets through offset_slices! / offset_slices ------------------
    base = GaussianStrongBeamSpec{Float64}(; kbb=kbb, optics=od, sigma=σ, sigma_delta=1e-3, ns=3, sigz=7.0e-3)
    c0 = compile_runtime(base)
    @test c0.slice_hoffset ≈ slope[1] .* c0.slice_center                                               # the tilt alone
    s1 = offset_slices(base, (hoffset=(1e-6, 2e-6, 3e-6),))                                             # a copy ...
    @test Octopus.params(s1)[:slice_hoffset] == (1e-6, 2e-6, 3e-6) && Octopus.params(s1)[:slice_center] == Tuple(c0.slice_center)
    @test Octopus.getparam(base, :slice_hoffset, nothing) === nothing && Octopus.getparam(base, :slice_center, nothing) === nothing   # ... the argument untouched
    c1 = compile_runtime(s1)
    @test c1.slice_hoffset ≈ [1e-6, 2e-6, 3e-6] .+ slope[1] .* c1.slice_center                         # the user's offsets plus the bunch's tilt
    hv1 = Dict(:dim => :x, :coef => 2.0e-4, :frequency => 4.0e8, :harmonics => Dict(1 => 4 / 3, 2 => -1 / 3))
    wave = Octopus._crab_offsets(Tuple(c0.slice_center), 2.0e-4, 4.0e8, hv1[:harmonics])
    s2 = offset_slices(s1, hv1)                                                                         # :add accumulates, the waveform as a shape
    @test Octopus.params(s2)[:slice_hoffset] == (1e-6, 2e-6, 3e-6) .+ wave
    s3 = offset_slices(s2, z -> (2z, 0.0, -z, 1e-3); mode=:replace)                                    # :replace resets the user's part
    @test Octopus.params(s3)[:slice_hoffset] == 2 .* Tuple(c0.slice_center) && Octopus.params(s3)[:slice_voffset] == .-Tuple(c0.slice_center)
    @test all(==(1e-3), Octopus.params(s3)[:slice_pyoffset]) && all(iszero, Octopus.params(s3)[:slice_pxoffset])
    @test compile_runtime(s3).slice_hoffset ≈ 2 .* c0.slice_center .+ slope[1] .* c0.slice_center      # the tilt is not the user's to replace
    # in place: the same object, mutated, the slicing frozen into it
    inplace = GaussianStrongBeamSpec{Float64}(; kbb=kbb, beta=β, alpha=α, sigma=σ, ns=3, sigz=7.0e-3)
    before = collect(compile_runtime(offset_slices(inplace, hv1)).slice_hoffset)
    @test offset_slices!(inplace, hv1) === inplace
    @test collect(compile_runtime(inplace).slice_hoffset) == before && Octopus.params(inplace)[:slice_center] == Tuple(c0.slice_center)
    @test offset_slices!(inplace, (voffset=(1e-7, 1e-7, 1e-7),)) === inplace
    @test Octopus.params(inplace)[:slice_voffset] == (1e-7, 1e-7, 1e-7) && collect(compile_runtime(inplace).slice_hoffset) == before
    @test_throws ArgumentError offset_slices(base, (hoffset=(1e-6, 2e-6),))                            # ns values per slice
    @test_throws ArgumentError offset_slices(base, (xoffset=(1e-6, 2e-6, 3e-6),))                      # an unknown plane
    @test_throws ArgumentError offset_slices(base, z -> 2z)                                            # the function returns (x, px, y, py)
    @test_throws ArgumentError offset_slices(base, (hoffset=(1e-6, 2e-6, 3e-6),); mode=:overwrite)
    @test_throws ArgumentError offset_slices(base, 1.0)
    @test_throws ArgumentError offset_slices(base, Dict(:dim => :x, :coef => 1.0))                       # the waveform is validated by name
    @test_throws MethodError offset_slices(kernel, (hoffset=(1e-6,),))                                   # a gaussian_strong_beam spec only
    # the waveform's linear part is coef (1 - sum rel_h) z: zero for weights summing to one, the user's tilt otherwise
    h = 1.0e-4
    @test abs(Octopus._crab_offsets((h,), 2.0e-4, 4.0e8, hv1[:harmonics])[1] / h) < 1e-6 * 2.0e-4
    @test isapprox(Octopus._crab_offsets((h,), 2.0e-4, 4.0e8, Dict(1 => 0.9))[1] / h, 0.1 * 2.0e-4; rtol=1e-4)   # the cubic term is 1e-6 of the tilt here
    # --- S6 (stage 2): a 6 x 6 covariance alone describes the strong beam ---------------------------------------------
    g6 = GaussianStrongBeamSpec{Float64}(; kbb=kbb, ns=3, covariance=expected6)
    @test kern(g6)[:covariance] == expected6[1:4, 1:4]                                                   # the kernel's stored block ...
    @test same(compile_runtime(g6), compile_runtime(GaussianStrongBeamSpec{Float64}(; kbb=kbb, beta=β, alpha=α, sigma=σ, ns=3, covariance=expected6)))   # ... replaced by the conditional at compile
    s6 = offset_slices(g6, (hoffset=(1e-6, 2e-6, 3e-6),))                                                 # the functions slice as the compile does, no sigz stored
    @test Octopus.params(s6)[:slice_center] == Tuple(compile_runtime(g6).slice_center)
    @test compile_runtime(s6).slice_hoffset ≈ [1e-6, 2e-6, 3e-6] .+ compile_runtime(g6).slice_hoffset
    # --- help names the recommended form and its pieces --------------------------------------------------------------------
    io = IOBuffer(); element_help(io, :gaussian_strong_beam); txt = String(take!(io))
    @test occursin("sigma_delta", txt) && occursin("thin=", txt) && occursin("ecommended", txt) && occursin("S6", txt)
end
@testset "The strong beam's removed spellings are refused by name with their replacement, nothing built, no warning (API cleanup, owner decision 6, 2026-12-05); ns = 1 is the one-slice kernel bit for bit" begin
    # Stage 2 of docs/design/strong_beam_element.md kept four spellings alive with a once-per-process warning;
    # owner decision 6 (2026-12-05) removed them: `ThinStrongBeamSpec` (both forms), the GaussianStrongBeamSpec
    # constructor keywords `hvoffset` and `slice_hoffset`/`slice_voffset`/`slice_pxoffset`/`slice_pyoffset`, and
    # `mean`. Each is refused by name, the replacement written out, before anything is built and with no log
    # record. A slice-offset keyword given `nothing` is refused by its presence too since plan step 6 (the owner's
    # answer 8 of 2026-12-07; until then it passed as the stored form's "none", which the constructor stored under
    # all four keys and a spec's own parameters handed back): the constructor stores none of the four. The four
    # offset tuples stay parameters (what `offset_slices!` writes), and the class form carries a template's stored
    # offsets past the constructor; a stored `nothing` under one is refused on every route ("Removed stored keys:
    # ...", lattice_machine.jl, its `nothing_only` rows); the stored forms of `hvoffset` and `mean` are refused
    # on every route since plan step 4 (the owner's ruling of 2026-12-05, `_REMOVED_STORED_KEYS`; until then a
    # flexible-form or snapshot spec storing an `hvoffset` Dict or a `mean` compiled, and this testset pinned it).
    kbb = 1.0e-8; β = (0.82, 0.075); α = (0.01, -0.02); σ = (110.0e-6, 12.0e-6)
    ctr = (2.0e-6, -1.0e-6, 0.0); ang = (1.0e-5, 0.0, 0.0)
    cleanup = "removed in the API cleanup (owner decision 6, 2026-12-05)"
    judged(f) = begin
        logs, err = Test.collect_test_logs() do
            try
                f()
                "ACCEPTED"
            catch e
                e
            end
        end
        (err, logs)
    end
    thin_remedy = "write GaussianStrongBeamSpec(; charge, npart (or kbb, klum), optics or beta/alpha/sigma or a 4 x 4 " *
                  "covariance, coupling, center, angle, curvature, virtual_drift, ns = 1), the strong beam as one element " *
                  "(one slice needs no sigz; ns = 1 is bit for bit the one-slice kernel). The kind it built, " *
                  "ElementSpec{:thin_strong_beam}, is that element's stored kernel (its `thin` parameter), not a line element"
    hv_remedy = "write offset_slices!(spec, Dict(:dim => ..., :coef => ..., :frequency => ..., :harmonics => ...)) or " *
                "offset_slices(spec, ...) on the built spec"
    off_remedy = "write offset_slices!(spec, (hoffset = ..., voffset = ..., pxoffset = ..., pyoffset = ...); " *
                 "mode = :replace) or offset_slices(spec, ...) on the built spec"
    hv = Dict(:dim => :x, :coef => 2.0e-4, :frequency => 4.0e8, :harmonics => Dict(1 => 4 / 3, 2 => -1 / 3))
    m6 = (1.0e-6, 2.0e-6, -1.0e-6, 1.0e-6, 0.0, 0.0)
    gauss(; kw...) = GaussianStrongBeamSpec{Float64}(; kbb=kbb, beta=β, alpha=α, sigma=σ, ns=3, sigz=7.0e-3, kw...)
    # --- the refusals: spelling, the exact message (remedy included), no log record -----------------------------------
    cases = [
        ("ThinStrongBeamSpec(; ...)", () -> ThinStrongBeamSpec(; kbb=kbb, beta=β, alpha=α, sigma=σ),
         "ArgumentError: `ThinStrongBeamSpec` was $(cleanup); " * thin_remedy),
        ("ThinStrongBeamSpec{Float32}(; ...)", () -> ThinStrongBeamSpec{Float32}(; kbb=1f-8, beta=(1f0, 1f0), sigma=(1f-4, 1f-4)),
         "ArgumentError: `ThinStrongBeamSpec{Float32}` was $(cleanup); " *
         replace(thin_remedy, "write GaussianStrongBeamSpec(" => "write GaussianStrongBeamSpec{Float32}(")),
        ("ThinStrongBeamSpec(template)", () -> ThinStrongBeamSpec(gauss().thin; name="T"),
         "ArgumentError: `ThinStrongBeamSpec` was $(cleanup); " * thin_remedy),
        ("hvoffset", () -> gauss(; hvoffset=hv),
         "ArgumentError: the GaussianStrongBeamSpec constructor keyword `hvoffset` was $(cleanup); $(hv_remedy); " *
         "here: offset_slices!(spec, $(repr(hv)))"),
        ("slice_hoffset", () -> gauss(; slice_hoffset=(1e-6, 2e-6, 3e-6)),
         "ArgumentError: the GaussianStrongBeamSpec constructor keywords `slice_hoffset`, `slice_voffset`, " *
         "`slice_pxoffset` and `slice_pyoffset` were $(cleanup); $(off_remedy); here: slice_hoffset given"),
        ("slice_voffset", () -> gauss(; slice_voffset=(1e-7, 2e-7, 3e-7)),
         "ArgumentError: the GaussianStrongBeamSpec constructor keywords `slice_hoffset`, `slice_voffset`, " *
         "`slice_pxoffset` and `slice_pyoffset` were $(cleanup); $(off_remedy); here: slice_voffset given"),
        ("slice_pxoffset + slice_pyoffset", () -> gauss(; slice_pxoffset=(0.0, 1e-6, 0.0), slice_pyoffset=(1e-5, 0.0, -1e-5)),
         "ArgumentError: the GaussianStrongBeamSpec constructor keywords `slice_hoffset`, `slice_voffset`, " *
         "`slice_pxoffset` and `slice_pyoffset` were $(cleanup); $(off_remedy); here: slice_pxoffset, slice_pyoffset given"),
        ("mean", () -> gauss(; mean=m6),
         "ArgumentError: the GaussianStrongBeamSpec constructor keyword `mean` was $(cleanup); write center = (x, y, z) " *
         "and angle = (px, py, pz); here: center = (1.0e-6, -1.0e-6, 0.0), angle = (2.0e-6, 1.0e-6, 0.0)"),
        ("mean beside thin", () -> GaussianStrongBeamSpec{Float64}(; thin=gauss().thin, ns=1, mean=m6),
         "ArgumentError: the GaussianStrongBeamSpec constructor keyword `mean` was $(cleanup); write center = (x, y, z) " *
         "and angle = (px, py, pz); here: center = (1.0e-6, -1.0e-6, 0.0), angle = (2.0e-6, 1.0e-6, 0.0)"),
        ("slice_hoffset on the class form", () -> GaussianStrongBeamSpec(gauss(; name="G"); name="G2", slice_hoffset=(0.0, 0.0, 0.0)),
         "ArgumentError: the GaussianStrongBeamSpec constructor keywords `slice_hoffset`, `slice_voffset`, " *
         "`slice_pxoffset` and `slice_pyoffset` were $(cleanup); $(off_remedy); here: slice_hoffset given"),
        # given `nothing`: refused by presence (plan step 6, the owner's answer 8), on the class form too
        ("slice_hoffset = nothing", () -> gauss(; slice_hoffset=nothing),
         "ArgumentError: the GaussianStrongBeamSpec constructor keywords `slice_hoffset`, `slice_voffset`, " *
         "`slice_pxoffset` and `slice_pyoffset` were $(cleanup); $(off_remedy); here: slice_hoffset = nothing is no " *
         "offset: drop it"),
        ("all four = nothing", () -> gauss(; slice_hoffset=nothing, slice_voffset=nothing, slice_pxoffset=nothing,
                                           slice_pyoffset=nothing),
         "ArgumentError: the GaussianStrongBeamSpec constructor keywords `slice_hoffset`, `slice_voffset`, " *
         "`slice_pxoffset` and `slice_pyoffset` were $(cleanup); $(off_remedy); here: slice_hoffset, slice_voffset, " *
         "slice_pxoffset, slice_pyoffset = nothing is no offset: drop it"),
        ("slice_pyoffset = nothing on the class form", () -> GaussianStrongBeamSpec(gauss(; name="G"); name="G2", slice_pyoffset=nothing),
         "ArgumentError: the GaussianStrongBeamSpec constructor keywords `slice_hoffset`, `slice_voffset`, " *
         "`slice_pxoffset` and `slice_pyoffset` were $(cleanup); $(off_remedy); here: slice_pyoffset = nothing is no " *
         "offset: drop it"),
    ]
    for (label, f, text) in cases
        @testset let spelling = label
            err, logs = judged(f)
            @test err isa ArgumentError                                  # refused, nothing built
            @test sprint(showerror, err) == text                         # the spelling, the stage, the remedy
            @test isempty(logs)                                          # no warning before the refusal
        end
    end
    @test !isdefined(Octopus, :_strong_beam_deprecated)
    @test !isdefined(Octopus, :_DEPRECATIONS)                    # the table left with its last entries
    # The removed name's type-level help says it was removed and shows the kernel's page (lead R2-6; unfixed,
    # 5be9a7a, a page for a kind ":ThinStrongBeamSpec" with no construction help and no removal notice).
    let help = sprint(io -> element_help(io, ThinStrongBeamSpec))
        @test startswith(help, "`ThinStrongBeamSpec` was removed in the API cleanup") &&
              occursin("Element kind: :thin_strong_beam", help) && !occursin(":ThinStrongBeamSpec", help)
    end
    # A spec's own parameters handed back rebuild it silently and equal (since plan step 4 the parameters hold no
    # `mean` or `hvoffset` to hand back, since plan step 6 no offset `nothing`: the constructor stores none).
    let ex = Octopus.example_spec(ElementSpec{:gaussian_strong_beam})
        logs, back = Test.collect_test_logs(() -> GaussianStrongBeamSpec(; Octopus.params(ex)...))
        @test isempty(logs) && Octopus.params(back) == Octopus.params(ex)
        @test !any(k -> haskey(Octopus.params(ex), k), Octopus._REMOVED_GAUSSIAN_OFFSET_KEYWORDS)
        @test !any(k -> haskey(Octopus.params(gauss()), k), Octopus._REMOVED_GAUSSIAN_OFFSET_KEYWORDS)
    end
    # --- the kernel: the Gaussian builds it; ns = 1 is the one-slice kernel bit for bit ------------------------------
    new = GaussianStrongBeamSpec{Float64}(; kbb=kbb, klum=2.0, beta=β, alpha=α, sigma=σ, center=ctr, angle=ang,
                                          virtual_drift=:chromatic, ns=5, sigz=7.0e-3, slice_method=:equal_area)
    norm(s) = Dict(k => (k === :thin ? Octopus.params(v) : v) for (k, v) in Octopus.params(s))
    kernel = Octopus._thin_strong_beam_spec(Float64; kbb=kbb, klum=2.0, beta=β, alpha=α, sigma=σ, center=ctr, angle=ang,
                                            virtual_drift=:chromatic)
    @test Octopus.params(kernel) == Octopus.params(new.thin)                                         # the builder is the kernel's
    @test norm(GaussianStrongBeamSpec{Float64}(; thin=new.thin, ns=5, sigz=7.0e-3, slice_method=:equal_area)) == norm(new)   # thin= spells the same spec
    @test isempty(Test.collect_test_logs(() -> GaussianStrongBeamSpec{Float64}(; thin=new.thin, ns=5, sigz=7.0e-3))[1])     # ... silently
    o = LinearOptics(; beta=(β..., 90.0), alpha=(α..., 0.0), R=(0.05, 0.01, -0.02, 0.03))
    @test Octopus.params(Octopus._thin_strong_beam_spec(Float64; kbb=kbb, optics=o, sigma=σ)) ==
          Octopus.params(GaussianStrongBeamSpec{Float64}(; kbb=kbb, optics=o, sigma=σ, ns=1).thin)
    od = LinearOptics(; beta=(β..., 90.0), alpha=(α..., 0.0), R=(0.05, 0.01, -0.02, 0.03),
                      zeta=(2.0e-3, 1.0e-4, 0.0, 0.0), eta=(0.3, 0.02, 0.0, 0.0))
    @test_throws ArgumentError Octopus._thin_strong_beam_spec(Float64; kbb=kbb, optics=od, sigma=σ)       # S4: the kernel takes no dispersion
    thin_op = compile_runtime(kernel)                                                                # the kernel's own runtime
    one_spec = GaussianStrongBeamSpec{Float64}(; kbb=kbb, klum=2.0, beta=β, alpha=α, sigma=σ, center=ctr, angle=ang, virtual_drift=:chromatic, ns=1)
    one = compile_runtime(one_spec)
    @test thin_op isa Octopus.ThinStrongBeam && one isa Octopus.GaussianStrongBeam
    @test transverse_covariance(one.thin.moments) == transverse_covariance(thin_op.moments) && one.thin.kbb == thin_op.kbb && one.thin.xo == thin_op.xo
    q = (1.0e-4, 1.0e-5, 2.0e-5, -1.0e-5, 1.0e-3, 1.0e-4)
    @test Octopus._thin_strong_beam_track(thin_op, q...) == Octopus._track_gaussian_strong_beam_with_luminosity(one, q...)   # kick and luminosity
    pol = CPUThreadsExecutionPolicy()
    mk(policy) = (set_global_rng!(seed=20261122, method=:philox);
                  Beam(400, policy, Float64; beta=(0.8, 0.072, 90.0), emit=(95e-6, 8.5e-6, 0.06) .^ 2 ./ (0.8, 0.072, 90.0), rng_id=2061,
                       charge=1.0, mc2=PMASS_EV, E0=275e9, npart=1e11))
    coords(b) = vcat(collect(b.rep.x), collect(b.rep.px), collect(b.rep.y), collect(b.rep.py), collect(b.rep.z), collect(b.rep.pz))
    run(spec, policy) = (b = mk(policy);
                         execute!(TrackingTask((spec,); policy=policy, artifact=RunArtifact(tempname() * ".h5"; storage=:memory)), b; turns=2);
                         coords(b))
    kick(op, policy) = (b = mk(policy); track!(b.rep, (op,), 2; policy=policy); coords(b))
    @test kick(thin_op, pol) == run(one_spec, pol)                    # the kernel's runtime tracks as the ns = 1 element in a task
    if CUDA_TESTS_ACTIVE
        cpol = CUDAExecutionPolicy()
        @test kick(compile_runtime(kernel), cpol) == run(one_spec, cpol)
    else
        @test_skip "CUDA device not available: the kernel's tracking identity with ns = 1 is checked on the CPU only"
    end
    # --- the stored forms of `hvoffset` and `mean`: refused by name, each with the replacement route it names --------
    same(a, b) = (transverse_covariance(a.thin.moments) == transverse_covariance(b.thin.moments) && a.thin.kbb == b.thin.kbb &&
                  (a.thin.xo, a.thin.pxo, a.thin.yo, a.thin.pyo, a.thin.zo, a.thin.pzo) ==
                  (b.thin.xo, b.thin.pxo, b.thin.yo, b.thin.pyo, b.thin.zo, b.thin.pzo) &&
                  a.slice_center == b.slice_center && a.slice_weight == b.slice_weight && a.slice_hoffset == b.slice_hoffset &&
                  a.slice_voffset == b.slice_voffset && a.slice_pxoffset == b.slice_pxoffset && a.slice_pyoffset == b.slice_pyoffset)
    base = gauss()
    @test !any(k -> hasparam(base, k), (:slice_hoffset, :slice_voffset, :slice_pxoffset, :slice_pyoffset)) &&   # none stored (plan step 6)
          !hasparam(base, :hvoffset) && !hasparam(base, :mean)                                    # no key the constructor no longer reads
    refused(f, needles...) = (err = try f(); nothing catch e; e end;
                              err isa ArgumentError && all(n -> occursin(n, sprint(showerror, err)), (cleanup, needles...)))
    flex(key, v) = () -> ElementSpec{:gaussian_strong_beam}(merge(copy(getfield(base, :params)), Dict{Symbol,Any}(key => v)))
    @test refused(flex(:hvoffset, hv), "`hvoffset`", "here: offset_slices!(spec, $(repr(hv)))")    # the waveform's route, written out
    @test compile_runtime(offset_slices(base, hv)).slice_hoffset ==
          collect(Octopus._crab_offsets(Tuple(compile_runtime(base).slice_center), 2.0e-4, 4.0e8, hv[:harmonics]))   # ... and it works
    @test refused(flex(:mean, m6), "`mean`", "here: center = (1.0e-6, -1.0e-6, 0.0), angle = (2.0e-6, 1.0e-6, 0.0)")
    with_ca = compile_runtime(gauss(; center=(1.0e-6, -1.0e-6, 0.0), angle=(2.0e-6, 1.0e-6, 0.0)))   # the replacement it names
    @test with_ca.thin.xo == 1.0e-6 && with_ca.thin.pxo == 2.0e-6 && with_ca.thin.yo == -1.0e-6 && with_ca.thin.pyo == 1.0e-6
    @test refused(flex(:mean, nothing), "`mean`", "drop `mean`") && refused(flex(:hvoffset, nothing), "`hvoffset`", "drop `hvoffset`")
    # ... and a stored `nothing` under a slice offset, the form the constructor wrote until plan step 6 (the owner's
    # answer 8): refused by name, its remedy to drop it; a stored tuple is the offsets (the key stays a parameter).
    @test all(k -> refused(flex(k, nothing), "`$(k)`", "a stored `nothing`", "drop `$(k)`"),
              (:slice_hoffset, :slice_voffset, :slice_pxoffset, :slice_pyoffset))
    @test compile_runtime(flex(:slice_hoffset, (1e-6, 2e-6, 3e-6))()).slice_hoffset == compile_runtime(base).slice_hoffset .+ [1e-6, 2e-6, 3e-6]
    # The class form carries a template's stored offsets past the constructor, as the template had them.
    tmpl = offset_slices(gauss(; name="G"), (hoffset=(1e-6, 2e-6, 3e-6), pyoffset=(1e-5, 0.0, -1e-5)))
    derived = GaussianStrongBeamSpec(tmpl; name="G2")
    @test all(k -> Octopus.params(derived)[k] == Octopus.params(tmpl)[k], (:slice_hoffset, :slice_voffset, :slice_pxoffset, :slice_pyoffset))
    @test same(compile_runtime(derived), compile_runtime(tmpl)) && Octopus.getparam(derived, :name, "") == "G2"
    # --- the help of both kinds says so ----------------------------------------------------------------------------------
    io = IOBuffer(); element_help(io, :thin_strong_beam); tt = String(take!(io))
    @test occursin("Stored kernel: the stored kernel of GaussianStrongBeamSpec", tt) && occursin("not a line element", tt) &&
          !occursin("DEPRECATED", tt)
    io = IOBuffer(); element_help(io, :gaussian_strong_beam); tg = String(take!(io))
    @test occursin(cleanup, tg) && occursin("offset_slices!", tg) && !occursin("DEPRECATED", tg)
end
# A scratch constructor type for the stored-kernel tripwire's planted meta (a public type as a kernel's builder).
abstract type _U4KernelProbeSpec end
@testset "The :thin_strong_beam kind is the Gaussian strong beam's stored kernel only: a standalone one is refused by name on every route into a line or a task, and it round-trips as the kernel (owner ruling 2026-12-05)" begin
    # The owner's ruling at the API cleanup's approval (docs/HANDOFF.md section 8, item 5; decision 11 (2)): the
    # kind stays ONLY as GaussianStrongBeamSpec's stored kernel (its `thin` parameter); the snapshot format and the
    # ElementSpec/TOML round trips are unchanged; a standalone one in a line is refused by name with the remedy
    # GaussianStrongBeamSpec(...; ns = 1). Measured on the unchanged source (3e67513): every route below ACCEPTED it.
    # The guard reads `ElementMeta.stored_kernel_of`, at the two doors every route passes: the `LineEntry`
    # constructor and the tasks' `_element_tuple`.
    kernel = Octopus._thin_strong_beam_spec(; kbb=1e-4, beta=(1.0, 1.0), sigma=(1e-3, 1e-3), name="TSB")
    d = DriftSpec(L=1.0, name="D")
    remedy = "Build the strong beam as one element, GaussianStrongBeamSpec(; charge, npart (or kbb, klum), optics or " *
             "beta/alpha/sigma or a 4 x 4 covariance, coupling, center, angle, curvature, virtual_drift, ns = 1) (one " *
             "slice needs no sigz), which builds this kernel and stores it as its `thin`; a kernel already built goes " *
             "in as GaussianStrongBeamSpec(; thin = kernel, ns = 1)"
    message(where) = "ArgumentError: $(where): ElementSpec{:thin_strong_beam} is not a line element; it is the stored " *
                     "kernel of GaussianStrongBeamSpec (its `ElementSpec{:gaussian_strong_beam}` element stores it as a " *
                     "parameter), refused as a standalone element in a line or a task since the API cleanup (the " *
                     "owner's ruling of 2026-12-05, decision 11 (2)). " * remedy
    outcome(f) = try
        f()
        "ACCEPTED"
    catch e
        sprint(showerror, e isa LoadError ? e.error : e)
    end
    toml = joinpath(mktempdir(), "thin_in_line.toml")
    write(toml, """
        format = 3

        [machine]
        name = "R"
        knob_roots = []
        lattices = ["R"]

        [lattices.R]
        eltype = "Float64"
        knob_roots = []
        line = "R"

        [lattices.R.elements.D]
        kind = "drift"
        L = 1.0
        name = "D"

        [lattices.R.elements.TSB]
        kind = "thin_strong_beam"
        angle = [0.0, 0.0, 0.0]
        center = [0.0, 0.0, 0.0]
        covariance = { matrix = [[1.0e-6, 0.0, 0.0, 0.0], [0.0, 1.0e-6, 0.0, 0.0], [0.0, 0.0, 1.0e-6, 0.0], [0.0, 0.0, 0.0, 1.0e-6]] }
        curvature = [0.0, 0.0, 0.0]
        kbb = 0.0001
        klum = 1.0
        name = "TSB"
        tracking_method = { type = "WeakStrongBeamBeamMap" }
        virtual_drift = { type = "HirataParaxialDrift" }

        [lattices.R.lines.R]
        members = [
          { ref = "D", path = "R/D" },
          { ref = "TSB", path = "R/TSB" },
        ]
        """)
    routes = [
        ("BeamLine positional", () -> BeamLine("L", d, kernel), "a line placement"),
        ("BeamLine nested", () -> BeamLine("L", d, (d, [kernel])), "a line placement"),
        ("BeamLine(; entries)", () -> BeamLine(; name="L", entries=[LineEntry(kernel, [("TSB", 1)])]), "a line placement"),
        ("LineEntry", () -> LineEntry(kernel, [("TSB", 1)]), "a line placement"),
        ("Lattice", () -> Lattice(BeamLine("L", d, kernel)), "a line placement"),
        ("@elements, top level", () -> @eval(@elements begin
             X = thin_strong_beam(kbb=1e-4, beta=(1.0, 1.0), sigma=(1e-3, 1e-3))
             RING = line(X)
         end), "@elements: `thin_strong_beam(...)`"),
        ("@elements, keyword value", () -> @eval(@elements begin
             G = gaussian_strong_beam(thin = thin_strong_beam(kbb=1e-4, beta=(1.0, 1.0), sigma=(1e-3, 1e-3)), ns = 1)
         end), "@elements: `thin_strong_beam(...)`"),
        ("read_machine", () -> read_machine(toml), "a line placement"),
        ("TrackingTask(spec)", () -> TrackingTask(kernel), "a task's elements"),
        ("TrackingTask(tuple)", () -> TrackingTask((d, kernel)), "a task's elements"),
        ("TrackingTask(nested)", () -> TrackingTask((d, (d, kernel))), "a task's elements"),
        ("TrackingTask(vector)", () -> TrackingTask([d, kernel]), "a task's elements"),
        ("StrongStrongTask line", () -> StrongStrongTask((d, kernel), (d,)), "a task's elements"),
    ]
    # The compiled kernel is the same standalone element (the neighbour review's lead R2-1: unfixed, 5be9a7a,
    # `TrackingTask((d, compile_runtime(kernel)))` built and tracked it and `StrongStrongTask` constructed).
    rk = compile_runtime(kernel)
    for (label, f) in (("TrackingTask(compiled)", () -> TrackingTask((d, rk))),
                       ("TrackingTask(compiled, nested)", () -> TrackingTask((d, (rk,)))),
                       ("TrackingTask(compiled, vector)", () -> TrackingTask(Any[d, rk])),
                       ("StrongStrongTask(compiled)", () -> StrongStrongTask((d, rk), (d,))))
        @testset let route = label
            @test startswith(outcome(f), "ArgumentError: a task's elements: a compiled ThinStrongBeam, the runtime of " *
                                         "ElementSpec{:thin_strong_beam}, is not a line element")
        end
    end
    @test outcome(() -> TrackingTask((d, compile_runtime(GaussianStrongBeamSpec(; thin=rk, ns=1))))) == "ACCEPTED"   # the remedy
    for (label, f, where) in routes
        @testset let route = label
            # The reader appends the file it read ("\nEntry file: <path>", its own context line).
            @test replace(outcome(f), r"\nEntry file: [^\n]*$" => "") == message(where)
        end
    end
    @test endswith(outcome(() -> read_machine(toml)), "\nEntry file: $(toml)")
    # The kernel itself: built, compiled (the Gaussian's per-slice runtime), stored, round-tripped.
    @test compile_runtime(kernel) isa Octopus.ThinStrongBeam
    g = GaussianStrongBeamSpec(; thin=kernel, ns=1, name="G")
    lat = Lattice(BeamLine("R", d, g))
    @test outcome(() -> with_overrides(lat, "R/G" => (thin = kernel,))) == "ACCEPTED"           # an override of the stored kernel
    path = joinpath(mktempdir(), "g.toml")
    write_machine(path, lat)
    back = read_machine(path)[:R]
    @test back == lat && Octopus.params(back.line[2].spec.thin) == Octopus.params(g.thin)
    ex = read_machine(joinpath(pkgdir(Octopus), "examples", "weak_strong_machine_description.toml"))[:HSR]
    gsb = only(e.spec for e in ex.line if e.spec isa ElementSpec{:gaussian_strong_beam})
    @test gsb.thin isa ElementSpec{:thin_strong_beam}                                              # the example's line 128 reads back
    # The registry: the kind is declared a stored kernel, derived from its meta, not from a list.
    kernels = sort!([k for (k, m) in Octopus.ELEMENT_META_BY_KIND if m.stored_kernel_of !== nothing])
    @test kernels == [:thin_strong_beam] && Octopus.ELEMENT_META_BY_KIND[:thin_strong_beam].stored_kernel_of === :gaussian_strong_beam
    for k in kernels
        meta = Octopus.ELEMENT_META_BY_KIND[k]
        @test !(meta.friendly_constructor isa Type) && !Base.isexported(Octopus, nameof(meta.friendly_constructor))
        @test startswith(outcome(() -> LineEntry(meta.example, [("K", 1)])), "ArgumentError: a line placement: ElementSpec{:$(k)} is not a line element")
        @test startswith(outcome(() -> TrackingTask(meta.example)), "ArgumentError: a task's elements: ElementSpec{:$(k)} is not a line element")
    end
    @test occursin("- `ElementSpec{:thin_strong_beam}` via (the stored kernel of `GaussianStrongBeamSpec`, not a line element)",
                   registry_snapshot_markdown())
    @test validate_element_metadata().passed
    # The validator's tripwire reads the field: a planted kernel meta whose builder is a public type and whose owner
    # is not registered fails it, and its example placed in a line is refused through the same field.
    probe_type, registry_saved = _U4KernelProbeSpec, _element_registry_state()
    try
        Octopus.register_element_meta!(Octopus.ElementMeta(;
            kind=:u4_kernel_probe, spec_type=ElementSpec{:u4_kernel_probe}, friendly_constructor=probe_type,
            stored_kernel_of=:no_such_owner, runtime_type=Octopus.LatticeMagnet,
            example=ElementSpec{:u4_kernel_probe}(Dict{Symbol,Any}(:L => 1.0))))
        r = validate_element_metadata()
        @test !r.passed
        @test any(e -> occursin("u4_kernel_probe declares stored_kernel_of = no_such_owner, which is not a registered kind", e), r.errors)
        @test any(e -> occursin("u4_kernel_probe is a stored kernel but its friendly_constructor", e), r.errors)
        @test startswith(outcome(() -> LineEntry(ElementSpec{:u4_kernel_probe}(Dict{Symbol,Any}(:L => 1.0)), [("K", 1)])),
                         "ArgumentError: a line placement: ElementSpec{:u4_kernel_probe} is not a line element; it is the stored kernel of ElementSpec{:no_such_owner}")
    finally
        _restore_element_registry!(registry_saved)
    end
    @test validate_element_metadata().passed                                                       # registry restored
end
@testset "A flexible-form kernel missing what the constructor derives is refused by name at thin= and at the compile (todo: the knob-given values' survivor (2))" begin
    # Re-measured 2026-11-27 and on 3e67513: `GaussianStrongBeamSpec(; thin = ElementSpec{:thin_strong_beam}(; kbb,
    # sigma_x, sigma_y), ns = 1)` constructed, and its compile died with "KeyError: key :covariance not found". The
    # flexible form stores what it is given and derives nothing; the keys the kernel's compile reads without a
    # default are required by name, with the constructor as the remedy, on the constructor route and on the
    # snapshot reader's (flexible Gaussian) route.
    flex = ElementSpec{:thin_strong_beam}(Dict{Symbol,Any}(:kbb => 1e-4, :sigma_x => 1e-3, :sigma_y => 1e-3))
    tail = "the kernel ElementSpec{:thin_strong_beam} stores no covariance, center, angle, curvature, virtual_drift " *
           "(it stores kbb, sigma_x, sigma_y); the flexible form stores what it is given and derives nothing, and " *
           "the kernel's transverse covariance and its center, angle, curvature and virtual_drift are what the " *
           "constructor derives. Build the strong beam as one element, GaussianStrongBeamSpec(; charge, npart (or " *
           "kbb, klum), optics or beta/alpha/sigma or a 4 x 4 covariance, coupling, center, angle, curvature, " *
           "virtual_drift, ns = 1), which builds its kernel, or spell every kernel parameter: covariance (4 x 4, " *
           "(x, px, y, py)), center, angle, curvature, virtual_drift (e.g. HirataParaxialDrift())"
    shown(f) = try
        f()
        "ACCEPTED"
    catch e
        sprint(showerror, e)
    end
    @test shown(() -> GaussianStrongBeamSpec(; thin=flex, ns=1)) == "ArgumentError: GaussianStrongBeamSpec(; thin = ...): " * tail
    # A key stored as `nothing` is reported missing, not also listed among the stored ones (the neighbour review's
    # lead R2-7; unfixed, 5be9a7a, "stores no virtual_drift (it stores ..., virtual_drift)").
    nod = ElementSpec{:thin_strong_beam}(Dict{Symbol,Any}(:covariance => [1e-6 0 0 0; 0 1e-6 0 0; 0 0 1e-6 0; 0 0 0 1e-6],
        :center => (0.0, 0.0, 0.0), :angle => (0.0, 0.0, 0.0), :curvature => (0.0, 0.0, 0.0), :virtual_drift => nothing))
    @test occursin("stores no virtual_drift (it stores angle, center, covariance, curvature);",
                   shown(() -> GaussianStrongBeamSpec(; thin=nod, ns=1)))
    raw = ElementSpec{:gaussian_strong_beam}(Dict{Symbol,Any}(:thin => flex, :ns => 1, :name => "RAW"))
    # The compile hands the kernel the element's numeric type first (`_with_numeric_type`), so it lists that too.
    @test shown(() -> compile_runtime(raw)) == "ArgumentError: GaussianStrongBeam `RAW`: its kernel (thin): " *
                                                replace(tail, "(it stores kbb, sigma_x" => "(it stores kbb, numeric_type, sigma_x")
    @test shown(() -> compile_runtime(flex)) == "ArgumentError: ElementSpec{:thin_strong_beam}: " * tail
    # Spelled out, the flexible kernel compiles to the constructor's (a Symbol model included).
    built = GaussianStrongBeamSpec(; kbb=1e-4, beta=(1.0, 1.0), sigma=(1e-3, 1e-3), ns=1)
    spelled = ElementSpec{:thin_strong_beam}(Dict{Symbol,Any}(:kbb => 1e-4, :klum => 1.0, :covariance => built.thin.covariance,
                                                               :center => (0.0, 0.0, 0.0), :angle => (0.0, 0.0, 0.0),
                                                               :curvature => (0.0, 0.0, 0.0), :virtual_drift => :hirata))
    q = (1.0e-4, 1.0e-5, 2.0e-5, -1.0e-5, 1.0e-3, 1.0e-4)
    @test compile_runtime(GaussianStrongBeamSpec(; thin=spelled, ns=1))(q...) == compile_runtime(built)(q...)
end
@testset "Strong beam stage-2 neighbour audit (docs/history/audit_strong_beam_element_2026_11_22.md): U1-1..U1-4, U1-7, U2-1, U3-1..U3-3" begin
    # The leads of the four reading units, reproduced on the stage-2 tree 8e8139a before the fixes (the audit report's
    # section 4 quotes the unfixed outputs); every assertion below fails there for the lead's reason.
    kbb = 1.0e-8; β = (0.82, 0.075); α = (0.01, -0.02); σ = (110.0e-6, 12.0e-6)
    refused(f, needle) = (err = try f(); nothing catch e; e end; err isa ArgumentError && occursin(needle, sprint(showerror, err)))
    C = [4e-6 0 0 0; 0 4e-6 0 0; 0 0 1e-6 0; 0 0 0 1e-6]
    # --- U1-1: a nonzero alpha beside an explicit covariance was accepted and read by nothing (params equal unfixed) ---
    @test refused(() -> GaussianStrongBeamSpec(kbb=1e-4, covariance=C, alpha=(0.3, -0.2), ns=1), "alpha = (0.3, -0.2) is not read")
    @test refused(() -> Octopus._thin_strong_beam_spec(; kbb=1e-4, covariance=C, alpha=(0.3, -0.2)), "is not read beside an explicit covariance")
    cov6 = gaussian_strong_beam_covariance(transverse_covariance(; beta=β, sigma=σ), [3e-3^2 0; 0 1e-6])
    @test refused(() -> GaussianStrongBeamSpec(kbb=kbb, covariance=cov6, alpha=(0.3, -0.2), ns=3), "is not read beside an explicit covariance")   # the S6 route too
    @test GaussianStrongBeamSpec(kbb=1e-4, covariance=C, alpha=(0.0, 0.0), ns=1) isa ElementSpec                      # the declared default stays accepted
    @test Octopus.params(Octopus.params(GaussianStrongBeamSpec(kbb=1e-4, covariance=C, alpha=(0.0, 0.0), ns=1))[:thin]) ==
          Octopus.params(Octopus.params(GaussianStrongBeamSpec(kbb=1e-4, covariance=C, ns=1))[:thin])
    # --- U1-2: a point without sigma is refused by the Gaussian's own message, naming sigma ----------------------------
    @test refused(() -> GaussianStrongBeamSpec(kbb=1e-4, optics=LinearOptics(; beta=(1.0, 1.0, 90.0), alpha=(0.0, 0.0, 0.0)), ns=1),
                  "takes sigma beside a LinearOptics point")
    # --- U1-3: ns = 1 without sigz and an unknown rule blames the rule -------------------------------------------------
    @test refused(() -> compile_runtime(GaussianStrongBeamSpec(kbb=1e-4, beta=(1.0, 1.0), sigma=(1e-3, 1e-3), ns=1, slice_method=:bogus)),
                  "unknown slice_method :bogus")
    # --- U1-4: sigz beside a 6 x 6 covariance must agree with sqrt(cov[5, 5]); the dispersive route's own pair passes ----
    @test refused(() -> GaussianStrongBeamSpec(kbb=kbb, beta=β, alpha=α, sigma=σ, ns=3, sigz=7e-3, covariance=cov6), "disagree")
    @test GaussianStrongBeamSpec(kbb=kbb, beta=β, alpha=α, sigma=σ, ns=3, sigz=3e-3, covariance=cov6) isa ElementSpec
    base6 = GaussianStrongBeamSpec(kbb=kbb, beta=β, alpha=α, sigma=σ, ns=3, covariance=cov6)
    raw = ElementSpec{:gaussian_strong_beam}(merge(copy(getfield(base6, :params)), Dict{Symbol,Any}(:sigz => 7e-3)))
    @test refused(() -> compile_runtime(raw), "disagree")                                                             # the flexible form, at compile
    @test refused(() -> offset_slices(raw, (hoffset=(1e-6, 2e-6, 3e-6),)), "disagree")                               # and in the offset functions
    od = LinearOptics(; beta=(β..., 90.0), alpha=(α..., 0.0), zeta=(2.0e-3, 1.0e-4, 0.0, 0.0), eta=(0.3, 0.02, 0.0, 0.0))
    @test compile_runtime(GaussianStrongBeamSpec{Float64}(; kbb=kbb, optics=od, sigma=σ, sigma_delta=1e-3, ns=3, sigz=7.0e-3)) isa Octopus.GaussianStrongBeam
    # --- U1-7: thin= takes the kernel spec or a compiled kernel, refused by name otherwise ------------------------------
    @test refused(() -> GaussianStrongBeamSpec(thin=42, ns=1), "thin must be an ElementSpec{:thin_strong_beam}")
    @test refused(() -> GaussianStrongBeamSpec(thin=DriftSpec(L=1.0), ns=1), "thin must be an ElementSpec{:thin_strong_beam}")
    # --- mean beside center (S5): since the API cleanup the removed keyword is refused by name first, with no warning ---
    logs, _ = Test.collect_test_logs(() -> @test refused(() ->
        GaussianStrongBeamSpec{Float64}(; kbb=kbb, beta=β, sigma=σ, center=(1e-6, 0.0, 0.0), mean=(1e-6, 0.0, 0.0, 0.0, 0.0, 0.0), ns=3, sigz=7e-3),
        "the GaussianStrongBeamSpec constructor keyword `mean` was removed in the API cleanup"))
    @test isempty(logs)
    # --- U2-1: one slice is the thin kernel and keeps its rounding bound -------------------------------------------------
    class_of(spec) = Octopus._cross_backend_rounding(compile_runtime(spec))
    # (the one-slice bound is 32 since plan step 6 FX1 measured it on the 10000-particle point; it was 8)
    @test class_of(GaussianStrongBeamSpec(kbb=1e-8, beta=(1.0, 1.0), sigma=(1e-4, 1e-4), ns=1)).ulp_bound == 32
    @test class_of(GaussianStrongBeamSpec(kbb=1e-8, beta=(1.0, 1.0), sigma=(1e-4, 1e-4), ns=3, sigz=7e-3)).ulp_bound == 64
    @test class_of(Octopus._thin_strong_beam_spec(; kbb=1e-8, beta=(1.0, 1.0), sigma=(1e-4, 1e-4))).ulp_bound == 32
    @test class_of(GaussianStrongBeamSpec(kbb=1e-8, beta=(1.0, 1.0), sigma=(1e-4, 1e-4), ns=1)).ulp_bound ==
          class_of(Octopus._thin_strong_beam_spec(; kbb=1e-8, beta=(1.0, 1.0), sigma=(1e-4, 1e-4))).ulp_bound   # U2-1: one slice is the kernel
    # --- U3-1: the kernel builder's own optics refusals ------------------------------------------------------------------
    o = LinearOptics(; beta=(1.0, 1.0, 1.0), alpha=(0.0, 0.0, 0.0))
    @test refused(() -> Octopus._thin_strong_beam_spec(; kbb=1e-4, optics=o, beta=(1.0, 1.0), sigma=(1e-3, 1e-3)), "cannot be given beside it")
    @test refused(() -> Octopus._thin_strong_beam_spec(; kbb=1e-4, optics=o, coupling=XYCouplingSpec(r1=0.1), sigma=(1e-3, 1e-3)), "cannot be given beside it")
    @test refused(() -> Octopus._thin_strong_beam_spec(; kbb=1e-4, optics=((1.0, 1.0), (0.0, 0.0)), sigma=(1e-3, 1e-3)), "optics must be a LinearOptics")
    # --- U3-2: a non-Dict hvoffset is refused by name: the constructor keyword (removed in the API cleanup) as that,
    #     before its value is read, and the flexible form's stored key, refused at the flexible form's compile until
    #     plan step 4, as the removed stored key it is, before the spec exists (`_REMOVED_STORED_KEYS`); a non-Dict
    #     waveform's own route is offset_slices!, refused there ("hvoffset keys are validated by name ...") ----------
    @test refused(() -> GaussianStrongBeamSpec(; kbb=kbb, beta=β, sigma=σ, ns=3, sigz=0.01, hvoffset=(1.0e-6, -2.0e-6)),
                  "the GaussianStrongBeamSpec constructor keyword `hvoffset` was removed in the API cleanup")
    kernel = Octopus.params(GaussianStrongBeamSpec(; kbb=kbb, beta=β, sigma=σ, ns=3, sigz=0.01))[:thin]
    @test refused(() -> ElementSpec{:gaussian_strong_beam}(Dict{Symbol,Any}(
                      :thin => kernel, :ns => 3, :sigz => 0.01, :hvoffset => (1.0e-6, -2.0e-6))),
                  "`hvoffset` (hvoffset = (1.0e-6, -2.0e-6)) is the stored form of a gaussian_strong_beam spelling removed in the API cleanup")
    @test_throws ArgumentError offset_slices(GaussianStrongBeamSpec(; kbb=kbb, beta=β, sigma=σ, ns=3, sigz=0.01), (1.0e-6, -2.0e-6))
    # --- U3-3: the thin kind tracks in Float32 as a line element, bit for bit the one-slice element -------------------------
    rep32() = Phase6DRep(Float32[1e-4, -2e-4, 3e-4], Float32[1e-5, 2e-5, -1e-5], Float32[2e-5, -1e-5, 0.0],
                         Float32[-1e-5, 1e-5, 2e-5], Float32[1e-3, -1e-3, 0.0], Float32[1e-4, 0.0, -1e-4])
    a = rep32(); b = rep32()
    track!(a, compile_runtime(Octopus._thin_strong_beam_spec(Float32; kbb=1f-5, beta=(1f0, 1f0), sigma=(1f-3, 1f-3))), 1; policy=CPUThreadsExecutionPolicy())
    track!(b, compile_runtime(GaussianStrongBeamSpec{Float32}(kbb=1f-5, beta=(1f0, 1f0), sigma=(1f-3, 1f-3), ns=1)), 1; policy=CPUThreadsExecutionPolicy())
    @test eltype(a.x) === Float32 && all(x == y for (x, y) in zip(coordinate_arrays(a), coordinate_arrays(b))) && a.px != rep32().px
end
@testset "The strong beam's momentum dispersion is canonical: the builder forms the physical slope by (D7) and agrees with the Twiss analysis" begin
    # Owner decision 2026-10-18 (the todo row "Strong-beam `momentum_dispersion`
    # is a slope, not canonical η", retired to the archive): one convention
    # within Octopus. `gaussian_strong_beam_covariance` takes the canonical pair
    # (zeta, eta) as `TwissDispersionAnalysis` reports it and forms the physical
    # graph [zeta, eta / h], h = 1 - zeta' S_4 eta ((D7)-(D8) of
    # docs/theory/twiss_dispersion.md), through the analysis's own
    # `_dispersion_graph`. Until then the parameter WAS the slope, so a pair in
    # conjugate components (zeta' S_4 eta != 0) built a different covariance;
    # the first pins fail on that tree for that reason.
    S4 = [0.0 1.0 0.0 0.0; -1.0 0.0 0.0 0.0; 0.0 0.0 0.0 1.0; 0.0 0.0 -1.0 0.0]
    transverse = transverse_covariance(;
        beta=(0.7, 0.9), alpha=(0.1, -0.2), sigma=(1.2e-3, 0.8e-3))
    longitudinal = [4.0e-4 3.0e-5; 3.0e-5 9.0e-6]
    zeta = [0.12, -0.03, 0.04, 0.02]
    eta = [0.5, 0.1, -0.2, 0.3]
    h = 1 - dot(zeta, S4 * eta)                                  # conjugate components: 0.957
    @test h ≈ 0.957
    cov6 = gaussian_strong_beam_covariance(transverse, longitudinal;
        crab_dispersion=Tuple(zeta), momentum_dispersion=Tuple(eta))
    graph = cov6[1:4, 5:6] / cov6[5:6, 5:6]                      # the regression of r on (z, pz)
    @test graph ≈ hcat(zeta, eta ./ h) rtol=1.0e-12
    @test !isapprox(graph[:, 2], eta; rtol=1.0e-3)               # the slope form it had until 2026-10-18
    @test cov6[1:4, 1:4] ≈ transverse + hcat(zeta, eta ./ h) * longitudinal * transpose(hcat(zeta, eta ./ h)) rtol=1.0e-12
    # (D8) inverts the builder's (D7): the graph gives back the canonical pair.
    area = 1 + dot(graph[:, 1], S4 * graph[:, 2])
    @test 1 / area ≈ h rtol=1.0e-12
    @test graph[:, 2] ./ area ≈ eta rtol=1.0e-12
    # The pure limits, and a pair in one coordinate, are unchanged bit for bit:
    # h is exactly one and eta / 1.0 is eta.
    for (z0, e0) in ((zeros(4), eta), (zeta, zeros(4)), ([0.12, 0.0, 0.0, 0.0], [0.5, 0.0, 0.0, 0.0]))
        g = Octopus._dispersion_graph(z0, e0)
        @test g.h === 1.0 && g.graph[:, 1] == z0 && g.graph[:, 2] == e0
    end
    pure = gaussian_strong_beam_covariance(transverse, longitudinal; momentum_dispersion=Tuple(eta))
    @test pure[1:4, 5:6] == hcat(zeros(4), eta) * longitudinal
    # Agreement with the analysis: a decoupled ring dressed with the canonical
    # pair by the (D3) transformation has exactly (zeta, eta, h) as its
    # synchrotron-mode dispersions. The analysis recovers them, its physical
    # graph is the builder's, and the builder fed the analysis's own pair
    # reproduces that graph: the two layers cannot drift apart unnoticed.
    rot(mu) = [cos(mu) sin(mu); -sin(mu) cos(mu)]
    M0 = cat(rot(2pi * 0.28), rot(2pi * 0.31), rot(2pi * 0.012); dims=(1, 2))
    Tcal = Octopus._dispersion_transformation(zeta, eta)
    @test Tcal.h ≈ h
    M = Tcal.M_cal * M0 * Octopus._dispersion_transformation_inverse(zeta, eta, Tcal.h)
    r = analyze(TwissDispersionAnalysis(strict=false), M)
    # `r.physical` holds the unscaled quantities (`r.separation` is in the
    # analysis's reciprocal-scaled coordinates).
    @test r.physical.zeta.value ≈ zeta rtol=1.0e-9
    @test r.physical.eta.value ≈ eta rtol=1.0e-9
    @test r.physical.h.value ≈ h rtol=1.0e-9
    @test r.physical.graph.value ≈ hcat(zeta, eta ./ h) rtol=1.0e-9
    from_analysis = gaussian_strong_beam_covariance(transverse, longitudinal;
        crab_dispersion=Tuple(r.physical.zeta.value), momentum_dispersion=Tuple(r.physical.eta.value))
    @test from_analysis[1:4, 5:6] / from_analysis[5:6, 5:6] ≈ r.physical.graph.value rtol=1.0e-9
    # h = 0 (zeta' S_4 eta = 1) is the isotropic graph: refused by name.
    err = try
        gaussian_strong_beam_covariance(transverse, longitudinal;
            crab_dispersion=(1.0, 0.0, 0.0, 0.0), momentum_dispersion=(0.0, 1.0, 0.0, 0.0))
        nothing
    catch e
        e
    end
    @test err isa ArgumentError && occursin("h = 0", sprint(showerror, err)) &&
          occursin("isotropic", sprint(showerror, err))
    @test_throws ArgumentError Octopus._dispersion_graph(zeros(3), zeros(4))
    @test_throws ArgumentError Octopus._dispersion_graph([NaN, 0.0, 0.0, 0.0], zeros(4))
end
@testset "Gaussian longitudinal slicing rules" begin
    # Reference values: Table 1 of Furman, Zholents, Chen and Shatilov
    # (PEP-II/AP 95.39, LBL-37680, CBP Note-152, 1995) at ns = 5, sigz = 1.
    # Derivations: docs/theory/gaussian_longitudinal_slicing.md.
    # NOTE the published w_2 for algorithm #4 is 0.17350, which makes that row
    # sum to 1.072 and violate normalization; the self-consistent value is
    # 0.137503 (Section 4 of the note). This test pins the corrected value.
    table1 = Dict(
        :equal_spacing_density =>
            ([-1.166667, -0.5833333, 0.0, 0.5833333, 1.166667],
             [0.1368561, 0.2280002, 0.2702873, 0.2280002, 0.1368561]),
        :equal_area =>
            ([-1.281552, -0.5244005, 0.0, 0.5244005, 1.281552], fill(0.2, 5)),
        :equal_area_centroid =>
            ([-1.399809, -0.5319032, 0.0, 0.5319032, 1.399809], fill(0.2, 5)),
        :sqrt_density =>
            ([-1.59898, -0.67872, 0.0, 0.67872, 1.59898],
             [0.137503, 0.232216, 0.260561, 0.232216, 0.137503]),
        :min_cdf_area =>
            ([-1.44156, -0.63623, 0.0, 0.63623, 1.44156],
             [0.14943, 0.22577, 0.24960, 0.22577, 0.14943]),
    )
    # Element-wise, because Table 1 is printed to five decimals: the agreement
    # bound is per entry, not on the vector norm.
    for (method, (centers, weights)) in table1
        z, w = Octopus._gaussian_slices(Float64, 5, nothing, nothing, 1.0, method, nothing)
        @test maximum(abs, collect(z) .- centers) < 5.0e-6
        @test maximum(abs, collect(w) .- weights) < 5.0e-6
    end

    # :equal_area is Furman #2 in closed form; guard the shipped default.
    #
    # This leg is CIRCULAR by construction and stays only as a structure check:
    # the reference expression calls the same `Octopus.inverse_erf` the
    # implementation does, so the measured difference is exactly 0.0 and no
    # error in `inverse_erf` can show up here (2026-08-05_b audit, U17b-8).
    # What it does check is real but narrow: that `_gaussian_slices` applies
    # THAT formula, with the right k range, the right SQRT2 and uniform
    # weights. `inverse_erf` itself is anchored independently five lines up,
    # against Furman's published Table 1 at ns = 5 (measured 4.34e-7 against a
    # 5e-6 bound).
    for ns in (3, 5, 7, 15)
        z, w = Octopus._gaussian_slices(Float64, ns, nothing, nothing, 1.0, :equal_area, nothing)
        half = (ns - 1) ÷ 2
        @test collect(z) ≈ [Octopus.SQRT2 * Octopus.inverse_erf(2k / ns) for k in -half:half]
        @test collect(w) == fill(1 / ns, ns)
    end
    # ... so anchor `inverse_erf` non-circularly at the ratios the closed form
    # actually uses, against `SpecialFunctions.erf` (a different implementation)
    # by round trip. This is what the circular leg above cannot do.
    for ns in (3, 5, 7, 15), k in (-((ns - 1) ÷ 2)):((ns - 1) ÷ 2)
        u = 2k / ns
        @test Octopus.erf(Octopus.inverse_erf(u)) ≈ u atol=1.0e-12
    end

    # Gauss-Hermite is defined by moment exactness, not by Ref. [1]: an ns-point
    # rule reproduces every standard-normal moment through order 2*ns-1.
    for ns in (3, 5, 15)
        z, w = Octopus._gaussian_slices(Float64, ns, nothing, nothing, 1.0, :gauss_hermite, nothing)
        for order in 0:(2ns - 1)
            scale = prod(max(order - 1, 1):-2:1; init=1.0)     # (order-1)!!
            exact = iseven(order) ? scale : 0.0
            @test sum(collect(w) .* collect(z) .^ order) ≈ exact atol=1.0e-8 * scale
        end
    end

    # Structural invariants every rule must satisfy.
    for method in Octopus.SLICE_METHODS, ns in (1, 2, 3, 5, 8, 15, 32)
        width = method === :equal_width ? 2.0e-3 : nothing
        z, w = Octopus._gaussian_slices(Float64, ns, nothing, nothing, 7.0e-3, method, width)
        @test sum(collect(w)) ≈ 1.0
        @test all(>=(0), collect(w))
        @test all(isfinite, collect(z))
        @test issorted(collect(z))
        @test collect(z) ≈ -reverse(collect(z)) atol=1.0e-14
        @test collect(w) ≈ reverse(collect(w)) atol=1.0e-13
    end

    # Effectiveness at the consumer boundary: slice_method must reach the
    # compiled runtime AND change the tracked kick, not merely be stored.
    kick = (; kbb=1.0e-4, covariance=transverse_covariance(; beta=(0.5, 0.05), sigma=(1.0e-4, 1.0e-5)))
    coords = (2.0e-4, 1.0e-5, 3.0e-5, -2.0e-6, 5.0e-3, 1.0e-4)
    centers_seen = Vector{Float64}[]
    kicks_seen = Vector{Float64}[]
    for method in Octopus.SLICE_METHODS
        element = compile_runtime(GaussianStrongBeamSpec(;
            kick..., ns=7, sigz=7.0e-3, slice_method=method,
            slice_width=(method === :equal_width ? 2.0e-3 : nothing)))
        @test sum(element.slice_weight) ≈ 1.0
        out = track_particle(WeakStrongBeamBeamMap(), element, coords...)
        @test all(isfinite, out)
        push!(centers_seen, collect(element.slice_center))
        # Isolate the kick: x, y are unchanged by a thin lens and would otherwise
        # dominate the comparison.
        push!(kicks_seen, [out[2] - coords[2], out[4] - coords[4], out[6] - coords[6]])
    end
    for i in eachindex(centers_seen), j in (i + 1):length(centers_seen)
        @test !isapprox(centers_seen[i], centers_seen[j])
        @test !isapprox(kicks_seen[i], kicks_seen[j])
    end

    # slice_width is consumed only by :equal_width; the others must ignore it
    # rather than silently changing behaviour.
    for method in Octopus.SLICE_METHODS
        method === :equal_width && continue
        with_width = Octopus._gaussian_slices(
            Float64, 7, nothing, nothing, 7.0e-3, method, 5.0e-3)
        without = Octopus._gaussian_slices(
            Float64, 7, nothing, nothing, 7.0e-3, method, nothing)
        @test collect(with_width[1]) == collect(without[1])
        @test collect(with_width[2]) == collect(without[2])
    end

    # Invalid and inactive input.
    @test_throws ArgumentError compile_runtime(GaussianStrongBeamSpec(;
        kick..., ns=5, sigz=7.0e-3, slice_method=:not_a_rule))
    @test_throws ArgumentError Octopus._gaussian_slices(
        Float64, 5, nothing, nothing, -1.0, :equal_area, nothing)
    @test_throws ArgumentError Octopus._gaussian_slices(
        Float64, 0, nothing, nothing, 7.0e-3, :equal_area, nothing)

    # The shipped default is :sqrt_density (changed from :equal_area on
    # 2026-07-31; see docs/history/gaussian_slicing_convergence_2026_07_31.md).
    # Pinned here because changing it silently changes every user's results.
    default_spec = GaussianStrongBeamSpec(; kick..., ns=7, sigz=7.0e-3)
    @test getparam(default_spec, :slice_method, nothing) === :sqrt_density
    explicit_default = compile_runtime(GaussianStrongBeamSpec(;
        kick..., ns=7, sigz=7.0e-3, slice_method=:sqrt_density))
    @test collect(compile_runtime(default_spec).slice_center) ==
          collect(explicit_default.slice_center)
    # A raw ElementSpec with no slice_method must take the same default.
    raw_default = compile_runtime(ElementSpec{:gaussian_strong_beam}(;
        thin=Octopus.params(default_spec)[:thin], ns=7, sigz=7.0e-3))
    @test collect(raw_default.slice_center) == collect(explicit_default.slice_center)

    # Explicit centers and weights bypass slice_method entirely.
    explicit = compile_runtime(GaussianStrongBeamSpec(;
        kick..., ns=3, sigz=7.0e-3, slice_method=:gauss_hermite,
        slice_center=(-1.0e-3, 0.0, 1.0e-3), slice_weight=(0.25, 0.5, 0.25)))
    @test collect(explicit.slice_center) == [-1.0e-3, 0.0, 1.0e-3]
    @test collect(explicit.slice_weight) == [0.25, 0.5, 0.25]

    # The measured ranking of Section 5.1: within the equal-charge family the
    # centroid node beats the median, and the rules that push weight outward
    # beat both. Second-moment deficit, lower is better.
    deficit(method, ns) = begin
        z, w = Octopus._gaussian_slices(Float64, ns, nothing, nothing, 1.0, method, nothing)
        abs(1 - sum(collect(w) .* collect(z) .^ 2))
    end
    for ns in (15, 31)
        @test deficit(:gauss_hermite, ns) < deficit(:sqrt_density, ns)
        @test deficit(:sqrt_density, ns) < deficit(:equal_area_centroid, ns)
        @test deficit(:equal_area_centroid, ns) < deficit(:equal_area, ns)
    end
end
@testset "Lattice magnets" begin
    S6 = kron(Matrix{Float64}(I, 3, 3), [0.0 1.0; -1.0 0.0])
    u0 = (1.3e-3, 3.0e-4, -0.9e-3, -2.2e-4, 2.0e-3, 1.1e-3)
    # The complex-step rule lives in `one_turn_matrix` now (stage 1 of the
    # Twiss analysis, docs/design/twiss_dispersion_analysis.md "Input
    # boundary"). The closure this testset used to own stays as an
    # INDEPENDENT WITNESS: the helper must reproduce it bit for bit, so a
    # change to either arithmetic (the step, the read-out, the fold order)
    # lands here and not only in the helper's own testsets.
    function cs_jacobian_witness(elem)
        J = zeros(6, 6)
        for j in 1:6
            u = ComplexF64[u0...]
            u[j] += 1e-30im
            J[:, j] = imag.(collect(elem(u...))) ./ 1e-30
        end
        return J
    end
    cs_jacobian(elem) = one_turn_matrix(elem; point=u0).matrix

    # Every magnet must be symplectic to round-off, including a bend whose
    # frame curvature differs from its field and one with the full pole face.
    for (name, spec) in (
            ("drift", DriftSpec(L=0.7)),
            ("curved drift", DriftSpec(L=0.7, h=0.21)),
            ("quadrupole", QuadrupoleSpec(L=0.4, kn=(0.0, 1.7), nst=2)),
            ("quadrupole order 4", QuadrupoleSpec(L=0.4, kn=(0.0, 1.7), nst=3, integrator_order=4)),
            ("sextupole with fringes", SextupoleSpec(L=0.25, kn=(0.0, 0.0, 14.0), nst=2,
                                                     fringe=:all, va=0.03, vs=1.0e-4)),
            ("octupole", OctupoleSpec(L=0.15, kn=(0.0, 0.0, 0.0, 220.0), nst=2)),
            ("sector bend", SBendSpec(L=1.1, h=0.18, b0=0.18, nst=2)),
            ("bend with h != b0", SBendSpec(L=1.1, h=0.18, b0=0.23, nst=2)),
            ("bend with pole face", SBendSpec(L=1.1, h=0.18, b0=0.18, e1=0.09, e2=0.09,
                                              fint1=0.5, fint2=0.5, hgap1=0.03, hgap2=0.03,
                                              bend_fringe=true, nst=2)),
            # A curved frame makes the straight multipole kick a non-gradient
            # unless the content is a PURE NORMAL dipole: by Cauchy-Riemann,
            # d(dpx)/dy - d(dpy)/dx = -L h Im f. The skew dipole is the case
            # that looks exempt and is not -- its curved potential does not
            # terminate, Psi_1 = Ks0 (1+hx) seeding Psi_3 = h^2 Ks0/(1+hx) --
            # and tracking it straight cost L h Ks0, measured 2.5e-3.
            ("bend with skew dipole", SBendSpec(L=1.1, h=0.18, b0=0.18, ks=(0.05,), nst=2)),
            ("bend with skew quadrupole", SBendSpec(L=1.1, h=0.18, b0=0.18, k1s=0.4, nst=2)),
            ("bend with normal dipole error", SBendSpec(L=1.1, h=0.18, b0=0.18, kn=(0.05,), nst=2)))
        elem = compile_runtime(spec)
        J = cs_jacobian(elem)
        # Bit identity, not a tolerance: the helper IS this closure's arithmetic.
        @test J == cs_jacobian_witness(elem)
        @test maximum(abs, J' * S6 * J - S6) < 1.0e-13
    end

    # The curved drift must reproduce the closed form verified in
    # docs/theory/lattice_hamiltonian_and_conventions.md Section 5.
    let h = 0.21, L = 0.7, (x0, px0, y0, py0, z0, pz) = u0
        ps0 = sqrt((1 + pz)^2 - px0^2 - py0^2)
        c, sa = cos(h * L), sin(h * L)
        px = px0 * c + ps0 * sa
        ps = -px0 * sa + ps0 * c
        x = ((1 + h * x0) * ps0 - ps) / (h * ps)
        Δ = ((1 + h * x) * px - (1 + h * x0) * px0) / (h * ((1 + pz)^2 - py0^2))
        out = compile_runtime(DriftSpec(L=L, h=h))(u0...)
        @test collect(out) ≈ [x, px, y0 + py0 * Δ, py0, z0 + L - (1 + pz) * Δ, pz] atol=1.0e-14
    end

    # Section 5.2: 1/h is a removable singularity. The guarded form must
    # approach the straight drift linearly in h rather than losing digits.
    let straight = collect(compile_runtime(DriftSpec(L=0.7))(u0...))
        previous = Inf
        for h in (1.0e-3, 1.0e-6, 1.0e-9)
            d = maximum(abs, collect(compile_runtime(DriftSpec(L=0.7, h=h))(u0...)) .- straight)
            @test d < previous
            previous = d
        end
        @test previous < 1.0e-8
        @test collect(compile_runtime(DriftSpec(L=0.7, h=0.0))(u0...)) == straight
    end

    # nst is a runtime consumer, and integrator_order selects PTC's
    # Forest-Ruth coefficients: order 2 must converge as nst^-2 and order 4 as
    # nst^-4. This is the effectiveness test for both keywords.
    let reference = collect(compile_runtime(
            QuadrupoleSpec(L=0.4, kn=(0.0, 1.7), nst=4096, integrator_order=4))(u0...))
        err(order, nst) = maximum(abs, collect(compile_runtime(
            QuadrupoleSpec(L=0.4, kn=(0.0, 1.7), nst=nst, integrator_order=order))(u0...)) .- reference)
        @test err(2, 4) / err(2, 8) > 3.5          # ~4
        @test err(4, 4) / err(4, 8) > 12.0         # ~16
        @test err(4, 8) < err(2, 8)
    end

    # fringe reaches the tracked coordinates, and each mode differs.
    let base = QuadrupoleSpec(L=0.4, kn=(0.0, 1.7), nst=2)
        outs = [collect(compile_runtime(QuadrupoleSpec(
                    L=0.4, kn=(0.0, 1.7), nst=2, fringe=m, va=0.03, vs=1.0e-4))(u0...))
                for m in (:none, :multipole, :soft_quad, :all)]
        for i in eachindex(outs), j in (i + 1):length(outs)
            @test !isapprox(outs[i], outs[j])
        end
        @test outs[1] == collect(compile_runtime(base)(u0...))
    end

    # A drift is exact, so nst and integrator_order are documented as inactive:
    # they must not change the result rather than being silently applied.
    let a = collect(compile_runtime(DriftSpec(L=0.7, h=0.21))(u0...))
        @test collect(compile_runtime(DriftSpec(L=0.7, h=0.21, nst=17))(u0...)) == a
        @test collect(compile_runtime(DriftSpec(L=0.7, h=0.21, integrator_order=4))(u0...)) == a
    end

    # Combined-function bends: a curved frame changes the multipole potential
    # itself, so these route through the tabulated curved potential
    # (Section 4.4) rather than the straight kick.
    for ord in (2, 4), M in (4, 8)
        cf = compile_runtime(SBendSpec(L=1.0, h=0.18, b0=0.18, kn=(0.0, 0.6, 5.0),
                                       nst=4, integrator_order=ord, curved_order=M))
        J = cs_jacobian(cf)
        # The potential is tabulated rather than the field: differentiating one
        # truncated polynomial keeps the kick an exact gradient, so truncation
        # costs accuracy but never symplecticity.
        @test maximum(abs, J' * S6 * J - S6) < 1.0e-12
    end
    # curved_order is a convergence parameter and must converge.
    let ref = collect(compile_runtime(SBendSpec(L=1.0, h=0.18, b0=0.18, kn=(0.0, 0.6),
                                                nst=4, curved_order=16))(u0...))
        err(M) = maximum(abs, collect(compile_runtime(
            SBendSpec(L=1.0, h=0.18, b0=0.18, kn=(0.0, 0.6), nst=4, curved_order=M))(u0...)) .- ref)
        @test err(2) > err(6)
        @test err(6) < 1.0e-13
    end
    # A curved multipole must reduce to the straight one as h -> 0.
    let straight = collect(compile_runtime(QuadrupoleSpec(L=0.5, kn=(0.0, 1.7), nst=4))(u0...))
        previous = Inf
        for h in (1.0e-2, 1.0e-4, 1.0e-6)
            d = maximum(abs, collect(compile_runtime(
                SBendSpec(L=0.5, h=h, b0=0.0, kn=(0.0, 1.7), nst=4))(u0...)) .- straight)
            @test d < previous
            previous = d
        end
        @test previous < 1.0e-5
    end
    # A pure dipole stays on the exact single-step path: no multipole content
    # (N = 0) and no curved-potential table (NC = 0), so the body is integrable
    # in one step whatever nst says.
    let e = compile_runtime(SBendSpec(L=1.1, h=0.18, b0=0.18, nst=9))
        @test e isa LatticeMagnet{Symplectic6DMap,Float64,0}
        @test typeof(e).parameters[7] == 0                # NC
        @test collect(e(u0...)) ==
              collect(compile_runtime(SBendSpec(L=1.1, h=0.18, b0=0.18, nst=1))(u0...))
    end

    @test_throws ArgumentError compile_runtime(QuadrupoleSpec(L=0.4, kn=(0.0, 1.7), nst=0))
    @test_throws ArgumentError compile_runtime(
        QuadrupoleSpec(L=0.4, kn=(0.0, 1.7), integrator_order=3))
    @test_throws ArgumentError compile_runtime(
        QuadrupoleSpec(L=0.4, kn=(0.0, 1.7), fringe=:nope))

    # Fringe defaults, measured rather than assumed. The hard-edge multipole
    # fringe is purely nonlinear, so it is off by default and can be enabled per
    # magnet (a final-focus quadrupole, say) without perturbing the optics
    # elsewhere. The bend fringe defaults ON because it is first-order optics
    # whenever a pole-face angle is present.
    let lin(e) = begin
            J = zeros(6, 6)
            for j in 1:6
                v = ComplexF64[0, 0, 0, 0, 0, 0]
                v[j] += 1e-30im
                J[:, j] = imag.(collect(e(v...))) ./ 1e-30
            end
            J
        end
        qn = lin(compile_runtime(QuadrupoleSpec(L=0.4, kn=(0.0, 1.7), nst=4, fringe=:none)))
        qm = lin(compile_runtime(QuadrupoleSpec(L=0.4, kn=(0.0, 1.7), nst=4, fringe=:multipole)))
        @test qn == qm                                   # nonlinear only
        qs = lin(compile_runtime(QuadrupoleSpec(L=0.4, kn=(0.0, 1.7), nst=4,
                                                fringe=:soft_quad, va=0.05, vs=1.0e-3)))
        @test !isapprox(qn, qs)                          # soft edge IS linear
        # Bend: no linear effect with perpendicular faces, first-order with an angle.
        # The perpendicular-face fringe is second order, so its only trace in a
        # complex-step Jacobian is the step's own square (1e-60) surviving in
        # entries that are exactly zero otherwise. The bend exact on its design
        # orbit (fix batch 3 unit K, 2026-10-17) no longer swamps that trace in
        # a rounding residual, which is why this is a bound far below roundoff
        # (5.7e-64 measured) and not the bitwise equality it used to be; a
        # linear effect would be of order one.
        b0 = lin(compile_runtime(SBendSpec(L=1.1, h=0.18, b0=0.18, nst=4, bend_fringe=false)))
        b1 = lin(compile_runtime(SBendSpec(L=1.1, h=0.18, b0=0.18, nst=4, bend_fringe=true)))
        @test maximum(abs, b0 - b1) < 1.0e-40
        e0 = lin(compile_runtime(SBendSpec(L=1.1, h=0.18, b0=0.18, e1=0.1, e2=0.1,
                                           nst=4, bend_fringe=false)))
        e1 = lin(compile_runtime(SBendSpec(L=1.1, h=0.18, b0=0.18, e1=0.1, e2=0.1,
                                           nst=4, bend_fringe=true)))
        @test maximum(abs, e0 - e1) > 1.0e-3
        @test abs(e1[4, 3]) > 1.0e-3 && e0[4, 3] == 0
        # and the default is ON
        d = lin(compile_runtime(SBendSpec(L=1.1, h=0.18, b0=0.18, e1=0.1, e2=0.1, nst=4)))
        @test d == e1
    end

    # Every kind declares the PTC contract, and every kind has a literal
    # reference case behind that claim.
    for kd in (:drift, :quadrupole, :sextupole, :octupole, :multipole, :sbend)
        @test PTCConsistencyContract in required_contracts(ElementSpec{kd})
    end

    # Audit part 7, K1: RBendSpec is exported, user-facing and PTC-validated,
    # and constructs an ElementSpec{:sbend} -- so type-level queries must
    # resolve to the sbend metadata rather than silently missing the registry
    # and reporting a confident empty answer about a validated element. Before
    # the friendly-alias registration, required_contracts(RBendSpec) was [] and
    # element_help(RBendSpec) printed an invented kind :RBendSpec.
    @test required_contracts(RBendSpec) == required_contracts(SBendSpec)
    @test PTCConsistencyContract in required_contracts(RBendSpec)
    @test supported_tracking_methods(RBendSpec) == supported_tracking_methods(SBendSpec)
    @test !isempty(keys(parameter_schema(RBendSpec)))
    let help = sprint(io -> element_help(io, RBendSpec))
        @test occursin("Element kind: :sbend", help)
        @test !occursin(":RBendSpec", help)
        @test occursin("PTCConsistencyContract", help)
    end

    # Six element kinds share one runtime type and one tracking method.
    for spec in (DriftSpec(L=0.1), QuadrupoleSpec(L=0.1), SextupoleSpec(L=0.1),
                 OctupoleSpec(L=0.1), MultipoleSpec(L=0.1), SBendSpec(L=0.1))
        @test compile_runtime(spec) isa LatticeMagnet
    end
end
@testset "Named magnet strength keywords" begin
    u0 = (1.3e-3, 3.0e-4, -0.9e-3, -2.2e-4, 2.0e-3, 1.1e-3)
    same(a, b) = collect(compile_runtime(a)(u0...)) == collect(compile_runtime(b)(u0...))

    # Effectiveness at the consumer boundary: the named keyword must reach the
    # compiled runtime's kn/ks, not merely be stored on the spec. A keyword that
    # were silently ignored would leave kn empty and track as a drift.
    @test compile_runtime(QuadrupoleSpec(L=0.4, k1=1.7)).kn == (0.0, 1.7)
    @test compile_runtime(QuadrupoleSpec(L=0.4, k1s=0.9)).ks == (0.0, 0.9)
    @test compile_runtime(SextupoleSpec(L=0.25, k2=14.0)).kn == (0.0, 0.0, 14.0)
    @test compile_runtime(SextupoleSpec(L=0.25, k2s=3.0)).ks == (0.0, 0.0, 3.0)
    @test compile_runtime(OctupoleSpec(L=0.15, k3=220.0)).kn == (0.0, 0.0, 0.0, 220.0)
    @test compile_runtime(OctupoleSpec(L=0.15, k3s=7.0)).ks == (0.0, 0.0, 0.0, 7.0)

    # The named spelling and the positional one must be the same magnet, not
    # merely a close one: identical tracked coordinates, bit for bit.
    @test same(QuadrupoleSpec(L=0.4, k1=1.7, nst=2), QuadrupoleSpec(L=0.4, kn=(0.0, 1.7), nst=2))
    @test same(QuadrupoleSpec(L=0.4, k1s=0.9, nst=2), QuadrupoleSpec(L=0.4, ks=(0.0, 0.9), nst=2))
    @test same(SextupoleSpec(L=0.25, k2=14.0, nst=2), SextupoleSpec(L=0.25, kn=(0.0, 0.0, 14.0), nst=2))
    @test same(OctupoleSpec(L=0.15, k3=220.0, nst=2), OctupoleSpec(L=0.15, kn=(0.0, 0.0, 0.0, 220.0), nst=2))

    # The point of keeping both spellings: a sextupole with a measured K3 error
    # is still a sextupole, and must equal the general multipole that spells the
    # whole tuple out.
    @test same(SextupoleSpec(L=0.25, k2=14.0, kn=(0.0, 0.0, 0.0, 90.0), nst=2),
               MultipoleSpec(L=0.25, kn=(0.0, 0.0, 14.0, 90.0), nst=2))
    @test kind(SextupoleSpec(L=0.25, k2=14.0, kn=(0.0, 0.0, 0.0, 90.0))) === :sextupole

    # Contradiction throws rather than letting one spelling silently win.
    @test_throws ArgumentError SextupoleSpec(L=0.25, k2=14.0, kn=(0.0, 0.0, 12.0))
    @test_throws ArgumentError QuadrupoleSpec(L=0.4, k1=1.7, kn=(0.0, 1.2))
    @test_throws ArgumentError QuadrupoleSpec(L=0.4, k1s=0.9, ks=(0.0, 0.5))
    @test_throws ArgumentError OctupoleSpec(L=0.15, k3=220.0, kn=(0.0, 0.0, 0.0, 1.0))
    # A zero in the same slot is not a contradiction: nothing is overwritten.
    @test compile_runtime(SextupoleSpec(L=0.25, k2=14.0, kn=(0.0, 0.0, 0.0))).kn ==
          (0.0, 0.0, 14.0)

    # angle is the design-orbit spelling of h = b0 = angle / L.
    @test same(SBendSpec(L=1.1, angle=0.198, nst=2),
               SBendSpec(L=1.1, h=0.198 / 1.1, b0=0.198 / 1.1, nst=2))
    @test compile_runtime(SBendSpec(L=1.1, angle=0.198)).h ≈ 0.198 / 1.1
    @test compile_runtime(SBendSpec(L=1.1, angle=0.198)).b0 ≈ 0.198 / 1.1
    # Combined-function bends take k1/k2 alongside angle.
    @test same(SBendSpec(L=1.1, angle=0.198, k1=0.6, nst=2),
               SBendSpec(L=1.1, h=0.198 / 1.1, b0=0.198 / 1.1, kn=(0.0, 0.6), nst=2))
    @test same(SBendSpec(L=1.1, angle=0.198, k1=0.6, k2=5.0, nst=2),
               SBendSpec(L=1.1, h=0.198 / 1.1, b0=0.198 / 1.1, kn=(0.0, 0.6, 5.0), nst=2))
    # h/b0 stay available for a bend off its design orbit, but not with angle.
    @test compile_runtime(SBendSpec(L=1.1, h=0.18, b0=0.23)).b0 == 0.23
    @test_throws ArgumentError SBendSpec(L=1.1, angle=0.198, h=0.18)
    @test_throws ArgumentError SBendSpec(L=1.1, angle=0.198, b0=0.18)
    @test_throws ArgumentError SBendSpec(angle=0.198)
    @test_throws ArgumentError SBendSpec(L=0.0, angle=0.198)

    # MultipoleSpec takes K0 (corrector) through K5 (dodecapole) by name, so a
    # decapole does not need four leading zeros. Nothing about order 4 and up is
    # special to the kick: _lattice_kick is generic in N.
    @test compile_runtime(MultipoleSpec(L=0.15, k0=0.02)).kn == (0.02,)
    @test compile_runtime(MultipoleSpec(L=0.15, k4=1.0e5)).kn == (0.0, 0.0, 0.0, 0.0, 1.0e5)
    @test compile_runtime(MultipoleSpec(L=0.15, k5s=1.0e7)).ks ==
          (0.0, 0.0, 0.0, 0.0, 0.0, 1.0e7)
    @test same(MultipoleSpec(L=0.15, k4=1.0e5, nst=4),
               MultipoleSpec(L=0.15, kn=(0.0, 0.0, 0.0, 0.0, 1.0e5), nst=4))
    @test same(MultipoleSpec(L=0.2, k1=1.0, k2=5.0, nst=2),
               MultipoleSpec(L=0.2, kn=(0.0, 1.0, 5.0), nst=2))
    # Named and positional mix: K0..K5 by name, higher orders in the tuple.
    @test same(MultipoleSpec(L=0.15, k4=1.0e5, kn=(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0e9), nst=2),
               MultipoleSpec(L=0.15, kn=(0.0, 0.0, 0.0, 0.0, 1.0e5, 0.0, 1.0e9), nst=2))
    @test_throws ArgumentError MultipoleSpec(L=0.15, k4=1.0e5, kn=(0.0, 0.0, 0.0, 0.0, 2.0e5))

    # Orders past octupole are already tracked and symplectic to round-off, in a
    # straight frame, with the hard-edge fringe, and in a curved frame. This is
    # why no DecapoleSpec/DodecapoleSpec kinds exist: there is no new physics to
    # carry, only a longer tuple.
    let S6 = kron(Matrix{Float64}(I, 3, 3), [0.0 1.0; -1.0 0.0]),
        ua = (3.0e-3, 3.0e-4, -2.0e-3, -2.2e-4, 2.0e-3, 1.1e-3)

        function jac(elem)
            J = zeros(6, 6)
            for j in 1:6
                u = ComplexF64[ua...]
                u[j] += 1e-30im
                J[:, j] = imag.(collect(elem(u...))) ./ 1e-30
            end
            return J
        end
        for spec in (MultipoleSpec(L=0.15, k4=1.0e5, nst=4),
                     MultipoleSpec(L=0.15, k5=1.0e7, nst=4),
                     MultipoleSpec(L=0.15, k4s=1.0e5, nst=4),
                     MultipoleSpec(L=0.15, k4=1.0e5, nst=4, fringe=:multipole),
                     MultipoleSpec(L=0.15, kn=(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0e9), nst=4),
                     SBendSpec(L=1.1, angle=0.198, k1=0.6, kn=(0.0, 0.0, 0.0, 0.0, 1.0e5), nst=4))
            elem = compile_runtime(spec)
            J = jac(elem)
            @test maximum(abs, J' * S6 * J - S6) < 1.0e-13
            # and the high order actually acts, rather than compiling away
            @test collect(elem(ua...))[2] != ua[2]
        end
    end

    # The new keywords are declared metadata, so element_help and
    # parameter_schema show them rather than leaving users to read the source.
    @test haskey(parameter_schema(ElementSpec{:quadrupole}), :k1)
    @test haskey(parameter_schema(ElementSpec{:sextupole}), :k2)
    @test haskey(parameter_schema(ElementSpec{:octupole}), :k3)
    @test haskey(parameter_schema(ElementSpec{:sbend}), :angle)
    for key in (:k0, :k1, :k2, :k3, :k4, :k5, :k0s, :k5s)
        @test haskey(parameter_schema(ElementSpec{:multipole}), key)
    end
end
@testset "PTC fringe and wedge conventions" begin
    u = (3.0e-3, 3.0e-4, -2.0e-3, -2.2e-4, 2.0e-3, 1.1e-3)
    O = Octopus
    id = collect(u)

    # PTC returns from MULTIPOLE_FRINGER when NMUL <= 1: a pure dipole gets no
    # multipole fringe, because its fringe is already handled exactly by
    # FRINGE_dipole. Ours must agree, or a drift_kick bend double-counts it.
    @test collect(O._multipole_fringe((0.18,), (0.0,), 1.0, 0, false, u...)) == id

    # The BN(1) drop keeps the skew dipole and removes only the normal one,
    # matching PTC's IF(J==1.AND.EL%BEND_FRINGE) branch.
    kn = (0.18, 0.6); ks = (0.05, 0.0); zk = (0.0, 0.6)
    @test collect(O._multipole_fringe(kn, ks, 1.0, 0, true, u...)) ==
          collect(O._multipole_fringe(zk, ks, 1.0, 0, false, u...))
    @test collect(O._multipole_fringe(kn, ks, 1.0, 0, true, u...)) !=
          collect(O._multipole_fringe(kn, ks, 1.0, 0, false, u...))

    # The order cap reproduces PTC's MIN(NMUL, HIGHEST_FRINGE); 0 means uncapped.
    k3 = (0.0, 1.2, 8.0)
    z3 = (0.0, 1.2, 0.0)
    @test collect(O._multipole_fringe(k3, (0.0, 0.0, 0.0), 1.0, 2, false, u...)) ==
          collect(O._multipole_fringe(z3, (0.0, 0.0, 0.0), 1.0, 0, false, u...))
    @test collect(O._multipole_fringe(k3, (0.0, 0.0, 0.0), 1.0, 0, false, u...)) !=
          collect(O._multipole_fringe(k3, (0.0, 0.0, 0.0), 1.0, 2, false, u...))

    # The wedge kick is a gradient, so it must be exactly symplectic, and it must
    # vanish without both an edge angle and a quadrupole component.
    @test collect(O._wedge_quad(0.0, 0.6, 1.0, 2.0, u...)) == id
    @test collect(O._wedge_quad(0.1, 0.0, 1.0, 2.0, u...)) == id
    @test collect(O._wedge_quad(0.1, 0.6, 0.0, 0.0, u...)) == id      # PTC's other branch
    let S6 = kron(Matrix{Float64}(I, 3, 3), [0.0 1.0; -1.0 0.0]),
        J = zeros(6, 6)

        for j in 1:6
            v = ComplexF64[u...]
            v[j] += 1e-30im
            J[:, j] = imag.(collect(O._wedge_quad(0.1, 0.6, 1.0, 2.0, v...))) ./ 1e-30
        end
        @test maximum(abs, J' * S6 * J - S6) < 1.0e-14
    end

    # wedge_coeff and highest_fringe must reach the compiled runtime, not just
    # sit on the spec: a stored-but-unread option is what the PTC comparison
    # would silently absorb.
    @test compile_runtime(SBendSpec(L=1.1, angle=0.198, k1=0.6, e1=0.1)).wc1 == 1.0
    @test compile_runtime(SBendSpec(L=1.1, angle=0.198, k1=0.6, e1=0.1)).wc2 == 2.0
    @test compile_runtime(SBendSpec(L=1.1, angle=0.198, wedge_coeff=(0, 0))).wc1 == 0.0
    @test compile_runtime(QuadrupoleSpec(L=0.4, k1=1.7, highest_fringe=2)).hf == 2
    @test compile_runtime(QuadrupoleSpec(L=0.4, k1=1.7)).hf == 0
    @test_throws ArgumentError compile_runtime(QuadrupoleSpec(L=0.4, k1=1.7, highest_fringe=-1))
    @test_throws ArgumentError compile_runtime(SBendSpec(L=1.1, angle=0.198, wedge_coeff=(1,)))

    # KILL_ENT_FRINGE / KILL_EXI_FRINGE suppress the three fringe mechanisms at
    # one face. They must reach the runtime and must actually change the map.
    let base = QuadrupoleSpec(L=0.4, k1=1.7, nst=4, fringe=:multipole),
        k1 = QuadrupoleSpec(L=0.4, k1=1.7, nst=4, fringe=:multipole, kill_ent_fringe=true),
        k2 = QuadrupoleSpec(L=0.4, k1=1.7, nst=4, fringe=:multipole, kill_exi_fringe=true),
        kb = QuadrupoleSpec(L=0.4, k1=1.7, nst=4, fringe=:multipole,
                            kill_ent_fringe=true, kill_exi_fringe=true),
        off = QuadrupoleSpec(L=0.4, k1=1.7, nst=4)

        @test compile_runtime(k1).kill1 && !compile_runtime(k1).kill2
        @test !compile_runtime(k2).kill1 && compile_runtime(k2).kill2
        @test !compile_runtime(base).kill1 && !compile_runtime(base).kill2
        for s in (k1, k2)
            @test collect(compile_runtime(s)(u...)) != collect(compile_runtime(base)(u...))
            @test collect(compile_runtime(s)(u...)) != collect(compile_runtime(off)(u...))
        end
        # Killing both faces of a magnet whose only fringe is the multipole one
        # leaves exactly the no-fringe magnet.
        @test collect(compile_runtime(kb)(u...)) == collect(compile_runtime(off)(u...))
    end

    # The wedge term changes the map, so an angled combined-function bend is not
    # the same magnet with and without it.
    let a = compile_runtime(SBendSpec(L=1.1, angle=0.198, k1=0.6, e1=0.1, e2=0.1, nst=4,
                                      bend_model=:drift_kick)),
        b = compile_runtime(SBendSpec(L=1.1, angle=0.198, k1=0.6, e1=0.1, e2=0.1, nst=4,
                                      bend_model=:drift_kick, wedge_coeff=(0, 0)))

        @test collect(a(u...)) != collect(b(u...))
    end
end
@testset "Misalignment maps" begin
    u = (3.0e-3, 3.0e-4, -2.0e-3, -2.2e-4, 2.0e-3, 1.1e-3)
    S6 = kron(Matrix{Float64}(I, 3, 3), [0.0 1.0; -1.0 0.0])
    function jac(e)
        J = zeros(6, 6)
        for j in 1:6
            v = ComplexF64[u...]
            v[j] += 1e-30im
            J[:, j] = imag.(collect(e(v...))) ./ 1e-30
        end
        return J
    end

    # A magnet with no misalignment must compile to exactly the magnet it was,
    # bit for bit, straight or curved. The type-parameter bit is what makes this
    # possible, and it is what keeps the GPU kernel unchanged.
    for (a, b) in ((QuadrupoleSpec(L=0.4, k1=1.7, nst=4),
                    QuadrupoleSpec(L=0.4, k1=1.7, nst=4, x_offset=0.0, tilt=0.0)),
                   (SBendSpec(L=1.1, angle=0.198, nst=4),
                    SBendSpec(L=1.1, angle=0.198, nst=4, x_offset=0.0, y_pitch=0.0)),
                   (SBendSpec(L=1.1, h=0.18, b0=0.23, k1=0.6, nst=4),
                    SBendSpec(L=1.1, h=0.18, b0=0.23, k1=0.6, nst=4, z_offset=0.0)))
        @test collect(compile_runtime(a)(u...)) == collect(compile_runtime(b)(u...))
    end

    # Each M is a canonical transformation, so the composition stays symplectic
    # -- including for a bend, where the entrance and exit maps are genuinely
    # different transforms rather than inverses.
    for s in (QuadrupoleSpec(L=0.4, k1=1.7, nst=4, x_offset=1.0e-3),
              QuadrupoleSpec(L=0.4, k1=1.7, nst=4, x_pitch=1.0e-3, y_pitch=-7.0e-4),
              QuadrupoleSpec(L=0.4, k1=1.7, nst=4, tilt=0.03),
              QuadrupoleSpec(L=0.4, k1=1.7, nst=4, x_offset=1e-3, y_offset=-8e-4,
                             z_offset=2e-3, x_pitch=1e-3, y_pitch=-7e-4, tilt=0.02),
              SextupoleSpec(L=0.25, k2=14.0, nst=4, x_offset=1e-3, tilt=0.02),
              SBendSpec(L=1.1, angle=0.198, nst=4, x_offset=1.0e-3),
              SBendSpec(L=1.1, angle=0.198, nst=4, x_offset=1e-3, y_offset=-8e-4,
                        z_offset=2e-3, x_pitch=1e-3, y_pitch=-7e-4, tilt=0.02),
              SBendSpec(L=1.1, h=0.18, b0=0.23, k1=0.6, nst=4, x_offset=1e-3, tilt=0.02),
              SBendSpec(L=1.1, angle=0.198, k1=0.6, e1=0.1, e2=0.1, nst=4,
                        fringe=:multipole, x_offset=1e-3, y_pitch=-7e-4, tilt=0.02))
        J = jac(compile_runtime(s))
        @test maximum(abs, J' * S6 * J - S6) < 1.0e-13
    end

    # Physics check: rolling an upright quadrupole by phi is the same magnet as
    # the skew combination k1*cos(2phi), -k1*sin(2phi) with no roll.
    let φ = 0.037, k1 = 1.7
        a = compile_runtime(QuadrupoleSpec(L=0.4, k1=k1, nst=8, tilt=φ))
        b = compile_runtime(QuadrupoleSpec(L=0.4, kn=(0.0, k1 * cos(2φ)),
                                           ks=(0.0, -k1 * sin(2φ)), nst=8))
        @test maximum(abs, collect(a(u...)) .- collect(b(u...))) < 1.0e-15
    end

    # A rigid displacement of an entire line is a change of frame, not of
    # physics: displace every element and the beam alike, and the map is
    # unchanged. This is the check that would catch a wrong exit patch.
    let dx = 2.0e-4
        aligned = [QuadrupoleSpec(L=0.4, k1=1.7, nst=4), DriftSpec(L=0.6),
                   QuadrupoleSpec(L=0.4, k1=-1.7, nst=4), DriftSpec(L=0.6)]
        moved = [QuadrupoleSpec(L=0.4, k1=1.7, nst=4, x_offset=dx), DriftSpec(L=0.6),
                 QuadrupoleSpec(L=0.4, k1=-1.7, nst=4, x_offset=dx), DriftSpec(L=0.6)]
        trk(line, v) = foldl((c, s) -> compile_runtime(s)(c...), line; init=v)
        o1 = collect(trk(aligned, u))
        o2 = collect(trk(moved, (u[1] + dx, u[2], u[3], u[4], u[5], u[6])))
        o2[1] -= dx
        @test maximum(abs, o1 .- o2) < 1.0e-15
    end

    # The reference point is a real convention choice, not a detail: centre and
    # entrance agree for a pure translation of a straight element and disagree
    # for a rotation, and for a translation of a bend.
    let c = (misalign_convention=:bmad,), e = (misalign_convention=:madx,)
        @test collect(compile_runtime(QuadrupoleSpec(L=0.4, k1=1.7, nst=4, x_offset=1e-3; c...))(u...)) ==
              collect(compile_runtime(QuadrupoleSpec(L=0.4, k1=1.7, nst=4, x_offset=1e-3; e...))(u...))
        @test collect(compile_runtime(QuadrupoleSpec(L=0.4, k1=1.7, nst=4, x_pitch=1e-3; c...))(u...)) !=
              collect(compile_runtime(QuadrupoleSpec(L=0.4, k1=1.7, nst=4, x_pitch=1e-3; e...))(u...))
        @test collect(compile_runtime(SBendSpec(L=1.1, angle=0.198, nst=4, x_offset=1e-3; c...))(u...)) !=
              collect(compile_runtime(SBendSpec(L=1.1, angle=0.198, nst=4, x_offset=1e-3; e...))(u...))
    end
    @test_throws ArgumentError compile_runtime(
        QuadrupoleSpec(L=0.4, k1=1.7, x_offset=1e-3, misalign_convention=:middle))
    # The INACTIVE path (2026-10-18 audit F-211/U31-6, a seam with F-133): with
    # no placement error set, `_misalignment_wrap` returned the bare element
    # before it read the convention, so `:middle` -- or a String -- was accepted
    # silently at the spec, at compile and at the task. Refused by name since
    # the hygiene batch, at construction from the one table (every route:
    # "An invalid misalign_convention is refused by name on every route, with
    # or without an alignment error").
    refused(f) = try; f(); false; catch e; e isa ArgumentError; end
    @test refused(() -> compile_runtime(QuadrupoleSpec(L=0.4, k1=1.7, misalign_convention=:middle)))
    @test refused(() -> compile_runtime(QuadrupoleSpec(L=0.4, k1=1.7, misalign_convention="madx")))

    # The survey follows h, the frame curvature, and never b0, the field. Two
    # bends with the same h and different b0 must get the same misalignment
    # frames, which is what makes h != b0 meaningful.
    let a = compile_runtime(SBendSpec(L=1.1, h=0.18, b0=0.18, nst=4, x_offset=1e-3)),
        b = compile_runtime(SBendSpec(L=1.1, h=0.18, b0=0.23, nst=4, x_offset=1e-3))

        @test a isa MisalignedElement && b isa MisalignedElement
        @test a.qin == b.qin && a.oin == b.oin
        @test a.qout == b.qout && a.oout == b.oout
    end

    # A misalignment composes with an element rather than living inside it, so
    # an aligned element is exactly the runtime it always was and a misaligned
    # one is that runtime wrapped. This is what lets a new element type get
    # misalignments without implementing them.
    @test compile_runtime(QuadrupoleSpec(L=0.4, k1=1.7)) isa LatticeMagnet
    @test compile_runtime(QuadrupoleSpec(L=0.4, k1=1.7, x_offset=1e-3)) isa
          MisalignedElement{<:LatticeMagnet}
    @test compile_runtime(ThinQuadrupoleSpec(k1l=0.05, tilt=0.02)) isa
          MisalignedElement{<:ThinMultipole}
    # The wrapped element is reachable for inspection and IS the runtime the
    # aligned compile produces (`x || true` here used to be a tautology).
    let wrapped = compile_runtime(QuadrupoleSpec(L=0.4, k1=1.7, x_offset=1e-3))
        @test wrapped.inner isa LatticeMagnet
        @test typeof(wrapped.inner) ===
              typeof(compile_runtime(QuadrupoleSpec(L=0.4, k1=1.7)))
    end
end
@testset "An invalid misalign_convention is refused by name on every route, with or without an alignment error" begin
    # U31-6 (2026-10-18 audit; hygiene batch, owner decision 18): the check sat
    # after `_misalignment_wrap`'s early return, so `:middle` -- or the String
    # "madx" -- was accepted at the spec, at compile and at the task whenever no
    # alignment error was set, and refused only once the first offset arrived.
    # The rule is now one table, `_PLACEMENT_PARAMS.misalign_convention`'s
    # `alternatives`, read at construction (the flexible form every route
    # funnels through), at an assignment or a placement override, and at
    # compile (a dictionary mutated past those doors).
    msg(f) = try; f(); "ACCEPTED"; catch err; err isa ArgumentError ? sprint(showerror, err) : rethrow(); end
    named(m, v) = occursin("misalign_convention", m) && occursin(repr(v), m) &&
                  occursin(":bmad", m) && occursin(":madx", m)
    alternatives = Octopus._PLACEMENT_PARAMS.misalign_convention.alternatives
    @test alternatives == (:bmad, :madx)
    bad = (:middle, "madx", "bmad", :MADX, nothing, 1)
    q(c; kw...) = QuadrupoleSpec(L=0.4, k1=1.7; misalign_convention=c, kw...)
    for v in bad
        # (1) Construction, inactive and active: friendly, typed, flexible, a
        # thin kind, a drift, a line's own parameter.
        @test named(msg(() -> q(v)), v)
        @test named(msg(() -> q(v; x_offset=1e-3)), v)
        @test named(msg(() -> QuadrupoleSpec{Float32}(L=0.4f0, k1=1.7f0, misalign_convention=v)), v)
        @test named(msg(() -> ElementSpec{:quadrupole}(; L=0.4, kn=(0.0, 1.7), misalign_convention=v)), v)
        @test named(msg(() -> ThinQuadrupoleSpec(k1l=0.05, misalign_convention=v)), v)
        @test named(msg(() -> DriftSpec(L=0.5, misalign_convention=v)), v)
        @test named(msg(() -> BeamLine("U316_L", DriftSpec(L=1.0); misalign_convention=v)), v)
        # (2) An assignment on a spec, and a placement override in place and
        # through the derived lattice.
        spec = q(:bmad)
        @test named(msg(() -> (spec.misalign_convention = v)), v)
        @test getparam(spec, :misalign_convention) === :bmad          # refused before it was stored
        line = BeamLine("U316", q(:bmad), DriftSpec(L=0.6))
        @test named(msg(() -> (line[1].misalign_convention = v)), v)
        @test !haskey(line[1].overrides, :misalign_convention)
        @test named(msg(() -> with_overrides(Lattice(line), QuadrupoleSpec => (misalign_convention=v,))), v)
        # (3) Compile: a dictionary mutated past every door (`set_param!`, the
        # deliberate metadata door) is refused by the wrap with or without an
        # offset, before anything is built.
        raw = q(:bmad)
        set_param!(raw, :misalign_convention, v)
        @test named(msg(() -> compile_runtime(raw)), v)
        set_param!(raw, :x_offset, 1e-3)
        @test named(msg(() -> compile_runtime(raw)), v)
    end
    # (4) The snapshot: an element table and a placement override, read back.
    base = machine_toml(Machine(Lattice(BeamLine("U316T", QuadrupoleSpec(; name="Q", L=0.4, k1=1.7)))))
    @test occursin("[lattices.U316T.elements.Q]", base)
    elem = replace(base, "name = \"Q\"\n" => "name = \"Q\"\nmisalign_convention = \"middle\"\n"; count=1)
    @test elem != base && named(msg(() -> parse_machine(elem)), :middle)
    @test getparam(getfield(line_entries(parse_machine(replace(base, "name = \"Q\"\n" =>
        "name = \"Q\"\nmisalign_convention = \"madx\"\n"; count=1))[:U316T].line)[1], :spec), :misalign_convention) === :madx
    over = BeamLine("U316O", QuadrupoleSpec(; name="Q", L=0.4, k1=1.7))
    over[1].x_offset = 1e-3
    otext = machine_toml(Machine(Lattice(over)))
    @test occursin("overrides = { x_offset = 0.001 }", otext)
    obad = replace(otext, "overrides = { x_offset = 0.001 }" => "overrides = { misalign_convention = \"middle\", x_offset = 0.001 }")
    @test obad != otext && named(msg(() -> parse_machine(obad)), :middle)
    # (5) The two conventions are accepted on every route, inactive and active,
    # and the remedy the message writes out builds: the accepted set at
    # construction, at assignment and at compile is the table's.
    for v in alternatives
        @test q(v) isa ElementSpec{:quadrupole}
        @test compile_runtime(q(v)) isa LatticeMagnet
        @test compile_runtime(q(v; x_pitch=1e-3)) isa MisalignedElement
        s = q(:bmad); s.misalign_convention = v
        @test getparam(s, :misalign_convention) === v
        l = BeamLine("U316V", q(:bmad)); l[1].misalign_convention = v
        @test compile_runtime(l[1]) isa LatticeMagnet
        @test compile_runtime(BeamLine("U316W", DriftSpec(L=1.0); misalign_convention=v, x_offset=1e-3)) isa MisalignedElement
    end
    probe = (alternatives..., bad...)
    @test Set(v for v in probe if msg(() -> q(v)) == "ACCEPTED") == Set(alternatives)
    compile_accepts(v) = (s = q(:bmad); set_param!(s, :misalign_convention, v);
                          msg(() -> compile_runtime(s)) == "ACCEPTED")
    @test Set(v for v in probe if compile_accepts(v)) == Set(alternatives)
    # (6) The check reads the table it is handed, so it can fail: a table
    # missing :madx refuses :madx, by name, with the shortened list.
    @test Octopus._check_misalign_convention(:madx, "probe") === nothing
    let m = msg(() -> Octopus._check_misalign_convention(:madx, "probe"; alternatives=(:bmad,)))
        @test occursin("misalign_convention", m) && occursin(":madx", m) && !occursin("or :madx", m)
    end
    # (7) A `Symbol`-typed knob drives the convention (docs/knob_control.md): the
    # doors let the expression through and the compile judges the value it
    # resolves to (plan step 4's review, lead R1-1: the doors had refused the
    # expression itself, a convention the compile accepts).
    @knob u316k.conv::Symbol = :madx
    kq = q(@knob_expr(u316k.conv); x_offset=1e-3)
    @test getparam(Octopus.resolve_knobs(kq), :misalign_convention) === :madx
    @test compile_runtime(kq) isa MisalignedElement
    ks = q(:bmad); ks.misalign_convention = @knob_expr(u316k.conv)
    @test compile_runtime(ks) isa LatticeMagnet
    kl = BeamLine("U316K", q(:bmad)); kl[1].misalign_convention = @knob_expr(u316k.conv)
    @test compile_runtime(kl[1]) isa LatticeMagnet
    set_knob!(Symbol("u316k.conv"), :middle)
    @test named(msg(() -> compile_runtime(kq)), :middle)                  # judged where it resolves
    set_knob!(Symbol("u316k.conv"), :madx)
end
@testset "The patch's own convention is judged from the misalignment's one table at construction and on every route (plan step 5b)" begin
    # The owner's answer 5 of 2026-12-06: the patch's `convention` comes under the construction-time one-table
    # rule `misalign_convention` follows. Until plan step 5b the patch's normaliser (`_patch_madx`) judged it at
    # compile and survey only, and converted a String (`PatchSpec(convention = "madx")` built and tracked in the
    # :madx order); a misspelt Symbol built and was refused at the first compile.
    O = Octopus
    msg(f) = try; f(); "ACCEPTED"; catch err; err isa ArgumentError ? sprint(showerror, err) : rethrow(); end
    table = O._PLACEMENT_PARAMS.misalign_convention.alternatives
    named(m, v) = occursin("convention = $(repr(v))", m) && occursin("rotation-composition order", m) &&
                  all(a -> occursin(repr(a), m), table)
    p(c; kw...) = PatchSpec(; angle_x=0.2, angle_y=0.3, convention=c, kw...)
    for v in (:middle, "madx", "bmad", :MADX, nothing, 1)
        # (2) Construction: friendly, typed, flexible, with one angle or two.
        @test named(msg(() -> p(v)), v)
        @test named(msg(() -> PatchSpec(; angle_x=0.2, convention=v)), v)
        @test named(msg(() -> PatchSpec{Float32}(; angle_x=0.2f0, convention=v)), v)
        @test named(msg(() -> ElementSpec{:patch}(; angle_x=0.2, convention=v)), v)
        # (3) An assignment and a placement override, in place and derived: refused before anything is stored.
        s = p(:bmad)
        @test named(msg(() -> (s.convention = v)), v) && getparam(s, :convention) === :bmad
        line = BeamLine("PC5B", DriftSpec(L=0.5), p(:bmad))
        @test named(msg(() -> (line[2].convention = v)), v) && !haskey(line[2].overrides, :convention)
        @test named(msg(() -> with_overrides(Lattice(line), PatchSpec => (convention=v,))), v)
        # (4) Compile and survey: a dictionary mutated past every door (`set_param!`).
        raw = p(:bmad)
        set_param!(raw, :convention, v)
        @test named(msg(() -> compile_runtime(raw)), v) && named(msg(() -> survey((raw,))), v)
    end
    # (5) The table's two are accepted on every route, and they are two maps.
    for v in table
        s = p(:bmad); s.convention = v
        l = BeamLine("PC5V", DriftSpec(L=0.5), p(:bmad)); l[2].convention = v
        @test getparam(s, :convention) === v && compile_runtime(l[2]).madx == (v === :madx)
        @test compile_runtime(p(v)).madx == (v === :madx)
    end
    @test compile_runtime(p(:madx))(1.0e-3, 0.0, 0.0, 0.0, 0.0, 0.0) != compile_runtime(p(:bmad))(1.0e-3, 0.0, 0.0, 0.0, 0.0, 0.0)
    # (6) A `Symbol`-typed knob drives it, judged where it resolves.
    @knob pc5b.conv::Symbol = :madx
    kp = p(@knob_expr(pc5b.conv))
    @test compile_runtime(kp).madx && Octopus._floor_step(kp) == Octopus._floor_step(p(:madx))
    # (7) One table: the convention keys the rule judges are exactly the registry's Symbol parameters whose
    #     alternatives are the misalignment's table (an independent enumeration through the registry).
    by_registry = Set((k, key) for (k, meta) in O.ELEMENT_META_BY_KIND for (key, pm) in pairs(meta.parameters)
                      if pm.type === Symbol && pm.alternatives == table)
    by_rule = Set((k, key) for (k, meta) in O.ELEMENT_META_BY_KIND for key in keys(meta.parameters)
                  if O._is_convention_key(k, key))
    @test (:patch, :convention) in by_rule && by_registry == by_rule
end
@testset "Aperture ids thread through the frame wrappers and kept-whole lines" begin
    # 2026-10-18, todo row "Unbound aperture: `_bind_aperture_entry` neither
    # descends wrappers nor records losses" (U2-5 of the 2026-10-13
    # turn-modulation audit; pre-existing since 6f708bb). The binder matched
    # `PhysicsEntry{<:Aperture}` only, so an aperture compiled with a
    # placement parameter -- `x_offset` wraps it in `MisalignedElement`,
    # `ref_tilt` in `RefTilted` -- fell to the identity fallback while
    # `_aperture_specs` had counted its spec, and `execute!` was refused with
    # "loss record sized for 1 apertures but the compiled line contains 0";
    # an aperture inside a `BeamLine` placed in the task tuple (kept whole as
    # one `CompositeLine`) was sized OUT of the record by both walks and
    # killed unattributed, announced by a construction warning. Now
    # `_aperture_rebind` descends the four containers like `_survey_rebind`,
    # and the spec-side collector and the arc walker descend a line spec the
    # same way. Each pin below fails on 3a04d90 for the row's reason
    # (result/beam_beam_fixes_2026_10_18/N/red_3a04d90.log).
    #
    # Fixture: 200 particles, 129 at |x| in [2.01e-3, 3.29e-3] and 71 at
    # |x| <= 7.1e-5 against x_limit = 1e-3, every coordinate clear of the
    # boundary by more than the 1e-4 offset and than the cos(0.3) roll
    # shrinks it, so the aligned, the shifted and the rolled aperture kill
    # the same 129 -- the row's number, reproduced by construction rather
    # than by the audit's random beam.
    mkrep() = begin
        xs = zeros(200)
        for i in 1:129; xs[i] = (isodd(i) ? 1 : -1) * (2.0e-3 + 1.0e-5 * i); end
        for i in 130:200; xs[i] = (isodd(i) ? 1 : -1) * 1.0e-6 * (i - 129); end
        Phase6DRep(xs, zeros(200), zeros(200), zeros(200), zeros(200), zeros(200))
    end
    ap(; kw...) = ApertureSpec(shape=:rectangle, x_limit=1.0e-3, y_limit=1.0, name="A"; kw...)
    # The refusal is returned, not thrown, so each pin fails on its own with
    # the message in view (unfixed: `names` is the two-walker error text).
    attributed(line) = try
        task = TrackingTask(line)
        rep = mkrep()
        execute!(task, rep; turns=1)
        s = loss_summary(rep, task)
        (names=aperture_names(loss_record(task)), counts=Int.(loss_counts(loss_record(task))),
         dead=s.dead, unattributed=s.unattributed,
         types=[nameof(typeof(e)) for e in Octopus._physics_line(Octopus._runtime_entries(task, rep))])
    catch e
        (names=sprint(showerror, e), counts=Int[], dead=-1, unattributed=-1, types=Symbol[])
    end
    # The control, the row's measurement: 129 of 200 to "A".
    control = attributed((DriftSpec(L=1.0), ap(), DriftSpec(L=1.0)))
    @test control.names == ["A"] && control.counts == [129] && control.dead == 129 && control.unattributed == 0
    # (a) The misaligned aperture runs and attributes the same 129 by name.
    mis = attributed((DriftSpec(L=1.0), ap(x_offset=1.0e-4), DriftSpec(L=1.0)))
    @test mis.types == [:LatticeMagnet, :MisalignedElement, :LatticeMagnet]
    @test mis.names == ["A"]
    @test mis.counts == [129] && mis.dead == 129 && mis.unattributed == 0
    # (b) Through `RefTilted`.
    rolled = attributed((DriftSpec(L=1.0), ap(ref_tilt=0.3), DriftSpec(L=1.0)))
    @test rolled.types == [:LatticeMagnet, :RefTilted, :LatticeMagnet]
    @test rolled.names == ["A"]
    @test rolled.counts == [129] && rolled.dead == 129 && rolled.unattributed == 0
    # (c) A `BeamLine` inside the task tuple stays whole as one `CompositeLine`
    # (`_element_tuple(::Tuple)` is the identity); its aperture is now sized
    # in and attributed, with no construction warning (the retired "outside
    # loss accounting" one), bare and misaligned alike
    # (`MisalignedElement{CompositeLine}`).
    inner = BeamLine("l", DriftSpec(L=1.0), ap(), DriftSpec(L=1.0))
    @test_logs TrackingTask((inner,))
    @test length(Octopus._aperture_specs((inner,))) == 1
    comp = attributed((inner,))
    @test comp.types == [:CompositeLine]
    @test comp.names == ["A"] && comp.counts == [129] && comp.unattributed == 0
    miscomp = attributed((BeamLine("l", DriftSpec(L=1.0), ap(), DriftSpec(L=1.0); x_offset=1.0e-4),))
    @test miscomp.types == [:MisalignedElement]
    @test miscomp.names == ["A"] && miscomp.counts == [129] && miscomp.unattributed == 0
    # (d) Wrapped and bare in one line: the record is sized for both, in
    # lattice order; "B" downstream sees only the 129 already dead.
    both = attributed((ap(x_offset=1.0e-4), DriftSpec(L=1.0), ap(name="B")))
    @test both.names == ["A", "B"] && both.counts == [129, 0] && both.unattributed == 0
    # (e) The compiled wrapper holds the BOUND aperture: this task's record
    # and the lattice-order id.
    let task = TrackingTask((DriftSpec(L=1.0), ap(x_offset=1.0e-4), DriftSpec(L=1.0))), rep = mkrep()
        wrapped = try
            Octopus._physics_line(Octopus._runtime_entries(task, rep))[2]
        catch e
            e
        end
        @test wrapped isa Octopus.MisalignedElement
        @test wrapped isa Octopus.MisalignedElement && wrapped.inner.record === loss_record(task) &&
              wrapped.inner.element_id == 1
    end
    # (f) The arc walker descends the same lines, so `aperture_s` stays
    # aligned entry for entry with `aperture_names` in the artifact: 1.0
    # inside the placed line (after its drift); for an own-state line C
    # inside a bare parent P (P dissolves, C stays whole and misaligned),
    # "A" at 2.0 + 1.0 inside C and "B" at 2.0 + total_length(C) = 3.5
    # after it.
    # (unfixed, the artifact carries no /losses group at all: the read is
    # caught so the later pins still run and report their own reasons.)
    losses_of(path) = try
        read(TaskOutput(path), :losses)
    catch e
        sprint(showerror, e)
    end
    let path = tempname() * ".h5"
        try
            execute!(TrackingTask((inner,); artifact=path), mkrep(); turns=1)
        catch
        end
        l = losses_of(path)
        @test !(l isa AbstractString) && l.aperture_s == [1.0] && l.aperture_names == ["A"] &&
              l.aperture_counts == [129]
        rm(path; force=true)
    end
    let path = tempname() * ".h5",
        parent = BeamLine("P", DriftSpec(L=2.0),
                          BeamLine("C", DriftSpec(L=1.0), ap(), DriftSpec(L=0.5); x_offset=1.0e-4),
                          ap(name="B"))
        @test s_positions(parent) == [0.0, 2.0, 3.5]
        try
            execute!(TrackingTask(parent; artifact=path), mkrep(); turns=1)
        catch
        end
        l = losses_of(path)
        @test !(l isa AbstractString) && l.aperture_s == [3.0, 3.5] && l.aperture_names == ["A", "B"] &&
              l.aperture_counts == [129, 0]
        rm(path; force=true)
    end
    # (g) The count check stays loud for what the spec walk still cannot see:
    # a RUNTIME container handed to the task directly (the specs count one
    # aperture, the rebind finds two).
    let raw = Octopus.CompositeLine((compile_runtime(DriftSpec(L=1.0)), compile_runtime(ap(name="R")))),
        task = TrackingTask((ap(name="S"), raw))
        @test length(Octopus._aperture_specs(task.elements)) == 1
        err = try
            execute!(task, mkrep(); turns=1)
            nothing
        catch e
            e
        end
        @test err isa ErrorException
        @test err isa ErrorException &&
              occursin("loss record sized for 1 apertures but the compiled line contains 2", err.msg) &&
              occursin("_aperture_specs", err.msg)
    end
    # (h) The walk owns a method for every wrapper (derived by the `inner`
    # field rule, which the wrapper-walk tripwire pins against the forwarding
    # rule) and for `CompositeLine`, so a wrapper falling to the generic
    # fallback fails here by name. The tripwire's `wrapper_walks` list is the
    # single source of the walks a wrapper joins; this walk belongs in it.
    let ops = Octopus._concrete_octopus_subtypes(Octopus.AbstractTrackOp),
        wrappers = Any[T for T in ops if :inner in fieldnames(Base.unwrap_unionall(T))]
        @test Set(nameof.(wrappers)) == Set([:MisalignedElement, :RefTilted, :TurnModulated])
        owns(f, W) = any(methods(f)) do m
            P = Base.unwrap_unionall(m.sig).parameters
            length(P) > 1 || return false
            S = Base.rewrap_unionall(P[2], m.sig)
            !(Octopus.AbstractTrackOp <: S) && W <: S
        end
        @test isdefined(Octopus, :_aperture_rebind)
        for W in (wrappers..., Octopus.CompositeLine)
            @testset let wrapper = nameof(W)
                @test isdefined(Octopus, :_aperture_rebind) && owns(Octopus._aperture_rebind, W)
            end
        end
    end
    # (i) The arc walker's descent reaches the survey too: an RF cavity inside
    # a kept-whole line is now found by the spec walk as `_survey_rebind`
    # finds it on the runtime side, and binds to the flat placement's
    # `ds_turn` (10 m across the wrap-around, 5 m between the two), where the
    # survey's count check refused it before.
    let cav(nm) = ThinRFCavitySpec(400.0e6; voltage=1.0e6, e0=10.0e9, mc2=PMASS_EV, name=nm),
        ds_of(line) = try
            task = TrackingTask(line)
            out = Float64[]
            visit(e) = e isa Octopus.ThinRFCavity ? push!(out, e.ds_turn) :
                       e isa Octopus.CompositeLine ? foreach(visit, e.ops) : nothing
            foreach(visit, Octopus._physics_line(Octopus._runtime_entries(task, mkrep())))
            out
        catch e
            sprint(showerror, e)
        end
        @test ds_of((DriftSpec(L=10.0), cav("C1"), DriftSpec(L=5.0), cav("C2"))) == [10.0, 5.0]
        @test ds_of((DriftSpec(L=10.0), BeamLine("c", cav("C1"), DriftSpec(L=5.0); x_offset=0.0), cav("C2"))) == [10.0, 5.0]
    end
    # (j) The same placements through `execute!` on CUDA: the device record is
    # bound through the wrappers and converted at launch, the counts agree,
    # and the translation and composite cases are bitwise identical to the
    # CPU (polynomial maps only); the roll fuses `c x + s y` on the device, so
    # it is pinned on the counts and the dead set (measured max |dx| 1.4e-20
    # on the RTX 4500 Ada, 2026-10-18).
    if CUDA_TESTS_ACTIVE
        device(h) = Phase6DRep((Octopus.CUDA.CuArray(a) for a in coordinate_arrays(h))...)
        same_coords(a, b) = all(all(Array(x) .=== Array(y))
                                for (x, y) in zip(coordinate_arrays(a), coordinate_arrays(b)))
        for (label, line, bitwise) in (("misaligned", (DriftSpec(L=1.0), ap(x_offset=1.0e-4), DriftSpec(L=1.0)), true),
                                       ("rolled", (DriftSpec(L=1.0), ap(ref_tilt=0.3), DriftSpec(L=1.0)), false),
                                       ("BeamLine in tuple", (inner,), true),
                                       ("misaligned BeamLine",
                                        (BeamLine("l", DriftSpec(L=1.0), ap(), DriftSpec(L=1.0); x_offset=1.0e-4),), true))
            @testset let placement = label
                cpu = mkrep()
                gpu = device(mkrep())
                tc = TrackingTask(line)
                tg = TrackingTask(line; policy=CUDAExecutionPolicy())
                ran = try
                    execute!(tc, cpu; turns=1)
                    execute!(tg, gpu; turns=1)
                    Octopus.CUDA.synchronize()
                    true
                catch e
                    sprint(showerror, e)
                end
                @test ran === true
                if ran === true
                    @test loss_counts(loss_record(tg)) == loss_counts(loss_record(tc)) == Int32[129]
                    @test loss_summary(gpu, tg).unattributed == 0
                    @test isnan.(Array(gpu.x)) == isnan.(cpu.x)
                    if bitwise
                        @test same_coords(gpu, cpu)
                    end
                end
            end
        end
    else
        @test_skip "CUDA device not available: the wrapped-aperture record on the device is not checked"
    end
end
@testset "A straight lattice magnet compiles with no bend map (plan step 7 (a))" begin
    # Plan step 7 (a) (docs/history/bbscl_comparison_2026_11_22.md, section 9.3
    # item 2): `_body_step` tested `elem.b0 == 0` per particle inside the
    # runtime-trip-count `nst` loops, so every straight magnet's loop body
    # compiled the untaken `_lattice_bend` arm (3508 SASS instructions against
    # about 70 for the drift's; 2.37 ns per particle-element on a quadrupole at
    # nst = 1 against 0.41 on the RTX 4500 Ada). The test moved into the compile
    # (`LatticeMagnet`'s `BEND` parameter). This reads the methods inlined into,
    # or invoked from, the compiled `track_particle` (the optimized typed IR's
    # inlining tree, `debuginfo=:source`, and Octopus's own `:invoke`s, walked)
    # and asks that a body with b0 == 0 carries a drift and not `_lattice_bend`,
    # and that one with b0 != 0 carries `_lattice_bend` beside e3eb90d's drift
    # arm: a bend keeps the runtime test so its device kernel was the recorded
    # one (plan step 7 fix unit FXA; `_body_step`; plan step 8 then moved the
    # maps it calls on purpose, recorded with the fingerprint), and it is the
    # control that the walk sees an inlined map at all. Red when the runtime
    # test is put back into a straight magnet (plan step 7 unit MA's report).
    O = Octopus
    callees(op, ::Type{T}) where {T} = begin
        names = Set{Symbol}()
        todo = Any[Tuple{typeof(O.track_particle),Symplectic6DMap,typeof(op),ntuple(_ -> T, 6)...}]
        seen = Set{Any}()
        while !isempty(todo)
            sig = pop!(todo)
            sig in seen && continue
            push!(seen, sig)
            for (ci, _) in Base.code_typed_by_type(sig; optimize=true, debuginfo=:source)
                stack = Any[ci.debuginfo]
                while !isempty(stack)
                    di = pop!(stack)
                    di.def isa Core.MethodInstance && di.def.def isa Method && push!(names, di.def.def.name)
                    append!(stack, di.edges)
                end
                for st in ci.code
                    Meta.isexpr(st, :invoke) || continue
                    mi = st.args[1]
                    mi isa Core.CodeInstance && (mi = mi.def)
                    mi isa Core.MethodInstance && mi.def isa Method || continue
                    push!(names, mi.def.name)
                    mi.def.module === O && push!(todo, mi.specTypes)
                end
            end
        end
        return names
    end
    bare(e) = begin
        while e isa O.MisalignedElement || e isa O.RefTilted
            e = e.inner
        end
        e
    end
    bend_param(op) = typeof(op).parameters[9]
    # The straight frame's drift is `_straight_body_drift`, the curved frame's `_lattice_drift`, the
    # drift-kick body's `_dk_drift` (its own `BEND = :drift_kick`, plan step 9b unit DK: no bend map either).
    drifts(names) = :_straight_body_drift in names || :_lattice_drift in names || :_dk_drift in names
    # The design slot (plan step 9d unit SD): `DES === Nothing` iff `BEND === false`, an isbits design on every
    # body that carries one, and no design formed in the kernel (`_bend_step_design`, `_dk_design` and the
    # design excess run at compile only; on 53aa7dc the drift-kick kernel called `_dk_design` and the exact
    # bend's `_bend_design_excess`, red here).
    design_slot(op) = (bend_param(op) === false) == (typeof(op).parameters[10] === Nothing) &&
                      isbitstype(typeof(op).parameters[10])
    # The functions that form a design: the step designs and the design excess, the drift-kick formation's
    # callable and the curved potential's table it re-forms, the compile-time entry points (the formation, its
    # memo, a dual's partials, the route's existence test) and every series form (`_form_*`, read from the
    # module). Each must exist (a renamed or removed one turns this red rather than leaving a name the walk can
    # never see: unit O4 removed `_dk_kick_angle`, which the list kept until fix unit FX2 of plan step 9d, the
    # review's leads R1-4 and R2-8).
    design_formers = (:_bend_step_design, :_dk_design, :_bend_design_excess, :_DKDesignForm, :_curved_potential_coeffs,
                      :_formed_design, :_formed_design_wide, :_memoized_design, :_design_partials, :_bend_body_design,
                      :_dk_body_design, :_dk_design_exists,
                      filter(n -> startswith(string(n), "_form_"), names(O; all=true))...)
    @test length(design_formers) >= 18 && all(n -> isdefined(O, n), design_formers)
    formed_in_kernel(names) = any(in(names), design_formers)
    # Every kind whose declared runtime is `LatticeMagnet`, against an
    # independent enumeration: the kinds whose registered example compiles to one.
    kinds = sort!([k for (k, meta) in O.ELEMENT_META_BY_KIND
                   if any(rt -> rt === O.LatticeMagnet, O._declared_runtime_types(meta))])
    compiled = sort!([k for (k, meta) in O.ELEMENT_META_BY_KIND
                      if meta.example !== nothing && bare(compile_runtime(meta.example)) isa O.LatticeMagnet])
    @test !isempty(kinds) && kinds == compiled
    cache = Dict{Any,Set{Symbol}}()
    walk(op, T) = get!(() -> callees(op, T), cache, typeof(op))
    straight_failures = String[]
    bend_failures = String[]
    for k in kinds, (T, routes) in ((Float64, ((1, 2), (4, 4))), (Float32, ((4, 4),))), (nst, order) in routes
        loaded = (; L=0.6, nst, integrator_order=order, numeric_type=T)
        straight = (("drift body", (; L=0.6, numeric_type=T)),
                    ("loaded body", (; loaded..., kn=(0.0, 0.5, 2.0))),
                    ("curved drift body", (; L=0.6, h=0.05, numeric_type=T)),
                    ("loaded curved body", (; loaded..., h=0.05, kn=(0.0, 0.5, 2.0))),
                    ("drift-kick bend", (; loaded..., h=0.05, b0=0.05, bend_model=:drift_kick)),
                    # the kick through the curved potential (`_dk_curved_kick`), the review's lead R2-8
                    ("drift-kick bend with a gradient", (; loaded..., h=0.05, b0=0.05, kn=(0.0, 0.5), bend_model=:drift_kick)),
                    ("curved = true at h = 0", (; loaded..., kn=(0.0, 0.5), curved=true)))
        bent = (("exact bend", (; L=0.6, h=0.05, b0=0.05, numeric_type=T)),
                ("loaded exact bend", (; loaded..., h=0.05, b0=0.05, kn=(0.0, 0.5, 2.0))),
                ("straight-frame bend", (; loaded..., b0=0.05, kn=(0.0, 0.5))))
        for (label, kw) in straight
            op = bare(compile_runtime(ElementSpec{k}(; kw...)))
            names = walk(op, T)
            dkb = startswith(label, "drift-kick bend")
            curved_kick_ok = label != "drift-kick bend with a gradient" || (:_dk_curved_kick in names && !isempty(op.psi))
            (bend_param(op) === (dkb ? :drift_kick : false) && drifts(names) && curved_kick_ok &&
             !(:_lattice_bend in names) && design_slot(op) && !formed_in_kernel(names)) ||
                push!(straight_failures, "$(k) $(T) nst=$(nst) order=$(order) $(label): BEND=$(bend_param(op)), " *
                                         "drift $(drifts(names)), bend $(:_lattice_bend in names), " *
                                         "design slot $(design_slot(op)), design formed in the kernel $(formed_in_kernel(names)), " *
                                         "curved-potential kick walked $(curved_kick_ok)")
        end
        for (label, kw) in bent
            op = bare(compile_runtime(ElementSpec{k}(; kw...)))
            names = walk(op, T)
            (bend_param(op) === true && :_lattice_bend in names && :_lattice_drift in names &&
             !(:_straight_body_drift in names) && design_slot(op) && !formed_in_kernel(names)) ||
                push!(bend_failures, "$(k) $(T) nst=$(nst) order=$(order) $(label): BEND=$(bend_param(op)), " *
                                     "drift $(drifts(names)), bend $(:_lattice_bend in names), " *
                                     "design slot $(design_slot(op)), design formed in the kernel $(formed_in_kernel(names))")
        end
    end
    foreach(f -> @info("straight magnet carries a bend map or no drift: " * f), straight_failures)
    foreach(f -> @info("bend is not e3eb90d's body step (bend map and its drift arm): " * f), bend_failures)
    @test isempty(straight_failures)
    @test isempty(bend_failures)
    # The decision follows the stored b0 through a knob that moves it through
    # zero between compiles (a signed zero included: `-0.0 == 0`, as the runtime
    # test read it).
    @knob ma_p7a.b0 = 0.0
    spec = SBendSpec(L=0.6, h=0.05, b0=@knob_expr(ma_p7a.b0), kn=[0.0, 0.5], nst=2)
    for (value, bend) in ((0.0, false), (1.0e-3, true), (-0.0, false), (-2.0e-2, true), (0.0, false))
        set_knob!("ma_p7a.b0", value)
        op = compile_runtime(spec)
        @test op.b0 === value && bend_param(op) === bend
        @test (:_lattice_bend in walk(op, Float64)) === bend
        @test design_slot(op) && (op.design === nothing) === !bend
    end
    # The straight body drift rounds as the CPU's on both backends (plan step 7
    # (a)): with the runtime test gone the device contracted `x + (px/ps0) L`
    # into one fma (all 2000 particles of a 0.35 m drift matched the fused
    # form, 108 of them off the CPU's), where the untaken branch had kept the
    # CPU's two roundings by accident; `_straight_body_drift` spells them with
    # `_mul_rn`. On the host it is the shared straight drift to the bit. On the
    # device, at lengths that are not powers of two (at L = 0.5 the two forms
    # coincide, which is why the 0.5 m pins never saw it), three turns of the
    # contract's default beam in Float64 and in Float32 (each precision has its
    # own device override, review lead R1-3): two drifts and the registered
    # octupole and sextupole examples are bitwise across backends in x and y, as
    # they were before the change (a quadrupole's kick parts them by a few ulps
    # on any tree, so it is not pinned here).
    rng = MersenneTwister(77)
    for T in (Float64, Float32)
        for _ in 1:200
            u = Tuple(T(1.0e-3) .* randn(rng, T, 6))
            L = T(0.35)
            @test O._straight_body_drift(L, u...) === O._lattice_drift(Val(false), zero(T), L, u...)
        end
    end
    if O._HAS_CUDA && O.CUDA.functional()
        typed(k, T) = ElementSpec{k}(; Octopus._example_measurement_point(k).params..., numeric_type=T)
        for T in (Float64, Float32)
            base = O._contract_default_initial_rep(2000, T)
            for spec in (DriftSpec{T}(L=0.35), DriftSpec{T}(L=100.0), typed(:octupole, T), typed(:sextupole, T))
                op = compile_runtime(spec)
                cpu = O._contract_rep_for_backend(base, CPUThreadsBackend)
                dev = O._contract_rep_for_backend(base, CUDABackend)
                track!(cpu, (op,), 3; policy=CPUThreadsExecutionPolicy())
                track!(dev, (op,), 3; policy=CUDAExecutionPolicy())
                ag = O._cross_backend_agreement(cpu, dev)
                @test ag.x.bitwise && ag.y.bitwise
            end
        end
    else
        @test_skip "CUDA device not available: the straight body drift's device rounding is not checked"
    end
end
@testset "The bend map is cancellation-free as b0 goes to zero" begin
    lb(h, b0, L, v) = collect(Octopus._lattice_bend(h, b0, L, v...))
    ld(h, L, v) = collect(Octopus._lattice_drift(h, L, v...))
    # The compiled twin (plan step 9d fix unit FX2, the review's lead R1-4): `_lattice_bend(h, b0, L, x...)` forms
    # the step's design on the fly in T with the kernel's forms, a path no compiled Float32 or Float64 bend takes
    # since plan step 9d (they read the design formed at compile in 256 bits, `LatticeMagnet`'s `design`), so the
    # law and the Jacobian below are held on the compiled pure bend (one exact step, no faces) as well.
    cb(h, b0, L, v) = collect(compile_runtime(SBendSpec(L=L, h=h, b0=b0, bend_fringe=false))(v...))
    u = (1.3e-3, 3.0e-4, -0.9e-3, -2.2e-4, 0.0, 1.1e-3)
    big = (7.0e-3, 2.0e-3, -5.0e-3, -1.5e-3, 1.0e-3, -2.0e-3)

    # The defect this replaced: `_lattice_bend` formed 1/b0, so the map's error
    # grew as ~1.5e-16/b0 and passed 1e-12 once b0 fell below ~1.5e-4. Only
    # b0 EXACTLY zero was safe, because it took the drift branch instead. The
    # difference from the drift limit must now fall linearly in b0 with no
    # floor -- at b0 = 1e-15 the old map was off by 0.16.
    #
    # The tolerance has two parts. The relative part, 1e-8, is the linear law
    # itself. The absolute part is the floating-point floor made explicit
    # rather than hidden in a widening rtol: the quantity resolved is the
    # b0-sized change of an exit momentum of order h C1 ~ 0.2, and the bend
    # forms that momentum around its design orbit (`kappa = h - b0`,
    # `kappa C1`, `pxd + dp`; fix batch 3 unit K, 2026-10-17) against the
    # drift's `ps0 s` and its sum -- six roundings at ulp(0.2)/2, measured
    # 2.8 ulp after unit K and 0.4 before (the table that stood until then
    # allowed 2 to 4 ulp). The floor is eight ulp of the drift's exit momentum,
    # which still leaves the defect nowhere to hide: the old map was wrong by a
    # factor of 1.5e14 at b0 = 1e-15.
    # On the compiled route the residual beyond the linear law is 1.76 ulp (2.76 on the fly; fix unit FX2's
    # probe pins_b0.jl), so the floor of eight holds there by the same rule (four times, rounded up to a power of
    # two).
    for f in (lb, cb)
        let h = 0.18, L = 1.1, ref = ld(h, L, u)
            slope = maximum(abs, f(h, 1.0e-3, L, u) .- ref) / 1.0e-3
            floor8 = 8 * eps(abs(ref[2]))
            for b0 in (1.0e-5, 1.0e-7, 1.0e-9, 1.0e-11, 1.0e-13, 1.0e-15)
                @test isapprox(maximum(abs, f(h, b0, L, u) .- ref), slope * b0;
                               rtol = 1.0e-8, atol = floor8)
            end
        end
    end

    # The two paths now meet at the seam. `_body_step` still sends b0 = 0 to the
    # drift (by the compile's `BEND` type parameter since plan step 7 (a)) -- it is the fast path for every quadrupole, sextupole, octupole,
    # multipole and drift -- but that is now a speed choice rather than the only
    # defined option, and the bend agrees there instead of dividing by zero.
    for (h, L) in ((0.18, 1.1), (0.0, 0.8), (0.5, 1.0), (-0.4, 1.3))
        for v in (u, big)
            @test maximum(abs, lb(h, 0.0, L, v) .- ld(h, L, v)) < 1.0e-15
        end
    end

    # Beyond a quarter turn in one step the b0 -> 0 state runs backwards through
    # the rotated frame, so the rewrite hands back to the direct form. Those
    # bends must still track, and stay symplectic: the map on the fly, and the
    # compiled bend (its stored design, complex coordinates through a Float64
    # element), whose worst is 8.9e-16 (4 eps; 4.4e-16 on the fly; fix unit FX2's
    # probe pins_b0.jl): bound 16 eps.
    let S6 = kron(Matrix{Float64}(I, 3, 3), [0.0 1.0; -1.0 0.0])
        for (h, b0, L) in ((0.18, 0.18, 1.1), (0.18, 1.0e-6, 1.1), (0.0, 0.35, 0.8),
                           (2.5, 2.5, 1.0), (-2.5, -2.5, 1.0), (0.5, 0.1, 2.0))
            op = compile_runtime(SBendSpec(L=L, h=h, b0=b0, bend_fringe=false))
            for (g, bound) in ((v -> Octopus._lattice_bend(h, b0, L, v...), 1.0e-13), (v -> op(v...), 16 * eps()))
                J = zeros(6, 6)
                for j in 1:6
                    v = ComplexF64[u...]
                    v[j] += 1e-30im
                    J[:, j] = imag.(collect(g(v))) ./ 1e-30
                end
                @test maximum(abs, J' * S6 * J - S6) < bound
            end
        end
    end

    # atan(u)/u is 1 at the origin and continuous across the series crossover.
    @test Octopus._atan_over(0.0) == 1.0
    @test Octopus._atan_over(1.0e-5) ≈ 1.0 - 1.0e-10 / 3 rtol = 1.0e-12
    @test Octopus._atan_over(0.7) ≈ atan(0.7) / 0.7
    # The crossover is READ from the helper's source (a bare literal there;
    # 2026-10-18 audit F-211/U31-1: the straddle here hand-copied `1e-4`, so a
    # moved crossover turned it into a same-branch comparison that sees
    # neither a seam nor a stale series), and the helper is held to a 256-bit
    # reference on both sides of it and across seven decades: a seam jump or
    # a series truncation error beyond 4 ulp fails wherever the crossover sits
    # (the audit's probe -- a copy with the crossover at 1e-2 and a 1e-10
    # relative defect on the closed branch -- passed every line above). Four
    # ulp: one rounding each in `atan`, the division and the two series terms.
    let src = read(joinpath(pkgdir(Octopus), "src", "elements", "lattice_magnets.jl"), String),
        body = split(split(src, "function _atan_over(")[2], "\nend")[1],
        m = match(r"abs\(u\) < real\(T\)\(([0-9.e+-]+)\)", body)
        @test m !== nothing
        u_cross = m === nothing ? 1.0e-4 : parse(Float64, m.captures[1])
        @test 0 < u_cross < 1
        atan_over_ref(v) = v == 0 ? one(BigFloat) : atan(BigFloat(v)) / BigFloat(v)   # (`big` is a local tuple here)
        worst = 0.0
        for v in vcat(exp10.(range(-7, 0; length=1401)),
                      u_cross * (1 - 8 * eps()), prevfloat(u_cross), u_cross, nextfloat(u_cross), u_cross * (1 + 8 * eps()))
            ref = atan_over_ref(v)
            worst = max(worst, Float64(abs(Octopus._atan_over(v) - ref) / eps(Float64(ref))))
        end
        @testset let crossover = u_cross, worst_ulps = worst
            @test worst <= 4.0
        end
    end
end
@testset "Cancellation-free longitudinal updates for the curved drift, the bend and the solenoid" begin
    # 2026-10-17, fix batch 3 unit K (the row unit G opened): the curved drift,
    # `_lattice_bend` and both solenoid maps formed the path-length excess as
    # `z + L - (1 + pz) Delta`, two numbers near L rounded to eps(L) before
    # cancelling, an absolute error of eps(L) in a z orders of magnitude
    # smaller: measured against the SAME kernel in BigFloat, in ulps of the
    # computation's own scale max(|z|, |excess|), 2835 (curved drift), 5190
    # (sector bend, L = 2), 4855 (solenoid) and 768 (curved solenoid) at worst
    # over the sweep below. Now each excess is formed from the quantities that
    # make it small: the curved drift's from `(sin hL - hL)/h` and the
    # drift's px^2 + py^2 identity, the bend's from the design orbit's exit
    # momentum and the particle's rotation away from it, the solenoids' from
    # the kinetic momenta. The versine's closed branch is `2 sin^2(u/2)/h`.
    # The one regime kept on the direct form, a bend whose field is weaker
    # than half its frame's curvature, was pinned at its own class until plan
    # step 9b formed it from the in-plane chord too.
    O = Octopus
    kulps(got, ref, zin) = Float64(abs(big(got) - ref) / big(eps(max(abs(Float64(zin)), abs(Float64(big(zin) - ref))))))
    cerr(got, ref, scale) = Float64(abs(big(got) - ref) / big(eps(Float64(scale))))
    krng = Random.Xoshiro(2026)
    kparts = [(1.0e-3, 2.0e-4, -5.0e-4, 1.0e-4, 2.0e-3, 1.0e-3)]
    for _ in 1:100
        push!(kparts, (1.0e-3 * randn(krng), 1.0e-3 * randn(krng), 1.0e-3 * randn(krng), 1.0e-3 * randn(krng),
                       rand(krng, (-1, 1)) * (2.0e-4 + 4.8e-3 * rand(krng)), 1.0e-3 * randn(krng)))
    end
    # (a) z in ulps of max(|z|, |excess|), and the transverse outputs within a
    # few ulp of their scale, for every kernel over the sweep (measured 2026-10-17:
    # curved drift z <= 4.7, bend z <= 15.6 except the weak bend's 52.6, solenoid
    # 0.5, curved solenoid 2.1; transverse <= 10 everywhere; the bend's z since
    # plan step 9b below).
    # `scale(u, i)`: an extra floor of the transverse error's scale for coordinate i (the solenoids' kinetic
    # momentum below); the default adds nothing
    function worst(f64, fbig, through; scale=(u, i) -> 0.0)
        wz = 0.0; wt = 0.0
        for u in kparts
            r64 = f64(u); rb = fbig(big.(u))
            wz = max(wz, kulps(r64[5], rb[5], u[5]))
            for i in (1, 2, 3, 4)
                i in through && continue
                wt = max(wt, cerr(r64[i], rb[i], max(abs(Float64(rb[i])), abs(u[i]), scale(u, i))))
            end
            @test all(i -> r64[i] === u[i], through)   # the coordinates the map leaves alone
        end
        return wz, wt
    end
    for (h, L, zb, tb) in ((1.0e-3, 0.5, 4, 16), (0.05, 0.5, 4, 16), (0.35, 0.5, 16, 16), (0.35, 2.0, 16, 16))
        wz, wt = worst(u -> O._lattice_drift(Val(true), h, L, u...), u -> O._lattice_drift(Val(true), big(h), big(L), u...), (4, 6))
        @testset let kernel = "curved drift", h = h, L = L, z_ulps = wz, transverse_ulps = wt
            @test z_ulps <= zb
            @test transverse_ulps <= tb
        end
    end
    # The bend: until plan step 9b the excess's floor was the deviation angle's
    # rounding over b0, eps |px| ps0 / |b0| in z, so the weak bend (b0 = 0.05)
    # carried a bound of 256 (52.6 measured), and the drift-like regime
    # (|b0| < |h|/2) kept the direct form, pinned at its pre-fix class of 4096
    # (611 measured). Since plan step 9b (unit WB) both take the excess from
    # the in-plane chord, with no 1/b0 and no eps(L): measured on the tree of
    # that change 1.65, 2.83, 0.501, 1.07, 1.85 and 10.8 in the order below
    # (5.04, 15.6, 52.6, 11.8, 4.2 and 611 before; unit WB's probe
    # unitk_probe.log), bounds four times that, rounded up to a power of two.
    # Held on the COMPILED bend since plan step 9d fix unit FX2 (the review's
    # lead R1-4): `_lattice_bend(h, b0, L, x...)` forms the design on the fly
    # with the kernel's forms, which no compiled Float32 or Float64 bend does
    # any more (its design is formed at compile in 256 bits and stored); the
    # pure bend (one exact step, no faces) against the same 256-bit twin: z
    # the same six numbers, transverse 3.11, 5.89, 7.17, 6.90, 2.96 and 4.19
    # (7.89 on the fly at L = 2; fix unit FX2's probe pins_compiled.jl), the
    # transverse bound by the same rule.
    for (h, b0, L, zb, tb) in ((0.3, 0.3, 0.5, 8, 16), (0.3, 0.3, 2.0, 16, 32), (0.05, 0.05, 0.5, 4, 32),
                               (0.3, 0.25, 0.5, 8, 32), (0.0, 0.3, 0.5, 8, 16), (0.3, 1.0e-4, 0.5, 64, 32))
        op = compile_runtime(SBendSpec(L=L, h=h, b0=b0, bend_fringe=false))
        wz, wt = worst(u -> op(u...), u -> O._lattice_bend(big(h), big(b0), big(L), u...), (4, 6))
        @testset let kernel = "bend", h = h, b0 = b0, L = L, z_ulps = wz, transverse_ulps = wt
            @test typeof(op).parameters[9] === true && length(op.design) == 1
            @test z_ulps <= zb
            @test transverse_ulps <= tb
        end
    end
    # A sector bend on its design orbit (h = b0, the frame's axis) exits with
    # px = 0 and z unchanged EXACTLY: the excess is zero by construction (the
    # compiled bend's stored design, and the map on the fly).
    for r in (compile_runtime(SBendSpec(L=0.5, h=0.3, b0=0.3, bend_fringe=false))(0.0, 0.0, 0.0, 0.0, 2.0e-3, 0.0),
              O._lattice_bend(0.3, 0.3, 0.5, 0.0, 0.0, 0.0, 0.0, 2.0e-3, 0.0))
        @test r[2] === 0.0 && r[5] === 2.0e-3
    end
    # The solenoids' transverse outputs round at the KINETIC momentum, not at the coordinate they land in: the
    # body rotates (P_x, P_y) = (p_x + k y, p_y - k x) (`_solenoid_edge`, k = ks/2) and the exit edge subtracts
    # k y again, so an output p_x of 2e-5 carries the roundings of a |P| of 2e-3, and the displacement (P/p_s) C1
    # is of order |P| L. The transverse error's scale is therefore max(|out|, |in|, |P_in|) for the momenta and
    # max(|out|, |in|, |P_in| L) for the positions. Under the coordinate's own scale the straight solenoid read
    # 110 (seed 3, p_x) and 215 (seed 6, y) ulps of a CORRECT result for other seeds of this very sweep, and the
    # curved one 11.8 against its 16 (2026-10-18 audit, D11/U48-8: the pin held for seed 2026 alone). Under the
    # kinetic scale the worst over 13 seeds (2026 and 1..12, 101 particles each) is 3.4 ulps for the straight
    # solenoid and 3.3 for the curved one (fix batch 4b, probes/TS/logs/measure_native.log and measure_J.log,
    # section J), so the bound is 16, the sibling rows' class.
    solenoid_scale(ks, L) = (u, i) -> begin
        P = hypot(O._solenoid_edge(ks / 2, u[1], u[3], u[2], u[4])...)
        i in (2, 4) ? P : P * L
    end
    for (ks, L, zb) in ((1.7, 1.3, 2), (0.2, 0.5, 2))
        wz, wt = worst(u -> O._solenoid_map(ks, L, u...), u -> O._solenoid_map(big(ks), big(L), u...), (6,);
                       scale=solenoid_scale(ks, L))
        @testset let kernel = "solenoid", ks = ks, L = L, z_ulps = wz, transverse_ulps = wt
            @test z_ulps <= zb
            @test transverse_ulps <= 16
        end
    end
    for (h, ks, L, nst, zb) in ((0.18, 1.7, 1.3, 16, 8), (0.01, 0.2, 0.5, 4, 8))
        wz, wt = worst(u -> O._solenoid_curved_map(h, ks, L, nst, u...), u -> O._solenoid_curved_map(big(h), big(ks), big(L), nst, u...), (6,);
                       scale=solenoid_scale(ks, L))
        @testset let kernel = "curved solenoid", h = h, ks = ks, L = L, z_ulps = wz, transverse_ulps = wt
            @test z_ulps <= zb
            @test transverse_ulps <= 16
        end
    end
    # (b) The two helpers against BigFloat across their series/direct seams, and
    # the versine's closed branch at eps.
    for u in (1.0e-5, 1.0e-3, 0.1, 0.5, 0.99, 1.0, 1.5, 2.5)
        got = O._curv_sin_excess(u / 0.5, 0.5)
        ref = (sin(big(u)) - big(u)) / (big(u) / big(0.5))
        @test abs(big(got) - ref) / abs(ref) < 1.0e-15
    end
    for t in (1.0e-6, 1.0e-3, 0.1, 0.3, 0.39, 0.4, 0.6, 0.9)
        got = O._asin_excess(t)
        ref = asin(big(t)) - big(t)
        @test abs(big(got) - ref) / abs(ref) < (t < 0.4 ? 1.0e-15 : 1.0e-14)
    end
    for u in (0.125, 0.2, 0.5, 1.0)
        @test abs(big(O._curv_vers(u, 1.0)) - (1 - cos(big(u))) / big(u)) / ((1 - cos(big(u))) / big(u)) < 4.0e-16
    end
end
@testset "Series helpers hold full precision across their crossovers" begin
    # 2026-08-05 audit, U10-5/U10-6/U10-7. The removable-singularity helpers
    # guard |u| < crossover with a series, but the defects sat just OUTSIDE the
    # old windows (closed-branch cancellation) or in a truncated series.
    relerr(v, ref) = Float64(abs((big(v) - ref) / ref))

    # U10-5: (1 - cos u)/h cancels as ~eps/u^2, so at the old 1e-4 boundary the
    # closed branch was 5.86e-9 relative while the series held 5.2e-17 — an
    # 8-digit cliff one ulp wide. The crossover now sits at 0.125 with the
    # series extended through u^8; the series side holds <= 1e-15 and the
    # closed side <= 1e-13, the latter set by the 118x amplification of a `cos`
    # ulp rather than by the implementation (U17b-1 below).
    vers_ref(h) = (1 - cos(big(h))) / big(h)
    @test relerr(Octopus._curv_vers(1.001e-4, 1.0), vers_ref(1.001e-4)) < 1.0e-15
    @test relerr(Octopus._curv_vers(1.0e-2, 1.0), vers_ref(1.0e-2)) < 1.0e-15
    # The bound on the CLOSED branch is set by the conditioning of the
    # expression, not by this implementation (2026-08-05_b audit, U17b-1).
    # `(1 - cos u)/h` at u = 0.13 has `1 - cos u = 8.447e-3`, so an error in
    # `cos u` is amplified 118x: half an ulp of `cos` (1.1e-16) is 1.3e-14 of
    # relative error, LARGER than the 1e-14 the bound used to demand. Measured
    # today 5.89e-15 -- 0.45 ulp, a factor 1.7 from the old bound -- and
    # recomputing with `cos u` moved one ulp gives 7.15e-15 / 1.91e-14. A
    # different Julia version, or a build where `muladd` does not lower to
    # `fma`, would have turned the suite red from this line onward with nothing
    # wrong. Only `prevfloat(0.125)` was safe, because there the code takes the
    # series branch. 1e-13 leaves room for a few ulps of `cos` while still
    # being 8 orders below the 5.86e-9 cliff this test exists to guard.
    # The probe points are DERIVED from the source constant, not hand-copied.
    # These two lines used to read `prevfloat(0.125)` / `nextfloat(0.125)`;
    # moving the crossover in lattice_magnets.jl would have put both on the
    # same side, so the seam tests would silently stop straddling anything
    # while still passing (2026-08-05_b audit, U17b-2).
    let xo = Octopus.CURV_VERS_CROSSOVER
        for h in (prevfloat(xo), nextfloat(xo), 1.04 * xo, 1.2 * xo)
            @test relerr(Octopus._curv_vers(h, 1.0), vers_ref(h)) < 1.0e-13
        end
        # The two branches must MEET at the crossover. A truncated series (the
        # U10-6 defect one helper down) shows up here and nowhere else: the
        # closed-branch accuracy loop above cannot see it, because the series
        # branch is not the branch it evaluates.
        # Bounded by the CLOSED branch's own conditioning (5.65e-15 here, the
        # 118x `cos`-ulp amplification U17b-1 documents), not by the series,
        # which measures 2.0e-17. Measured jump 6.0e-15; 5e-14 leaves 8x.
        @test abs(Octopus._curv_vers(prevfloat(xo), 1.0) -
                  Octopus._curv_vers(nextfloat(xo), 1.0)) /
              abs(Octopus._curv_vers(xo, 1.0)) < 5.0e-14
    end

    # U10-6: _sol_log_over_h truncated its series at O(u^2) for a 1e-4
    # crossover: 2.5e-13 value jump and 1.5e-8 d/dh error at the boundary. The
    # series now runs through u^7 and switches at 1e-2 (the AD derivative of
    # log1p(u)/h cancels as ~2eps/u, so the closed side only supports the
    # 1e-13 derivative target for u >~ 4e-3). Value AND first derivative must
    # be continuous to <= 1e-13 on both sides.
    log_ref(h) = log1p(big(h)) / big(h)
    dlog_ref(h) = (1 / (1 + big(h)) / big(h)) - log1p(big(h)) / big(h)^2
    g(h) = Octopus._sol_log_over_h(h, 1.0)
    for h in (1.001e-4, prevfloat(Octopus.SOL_LOG_CROSSOVER),
              nextfloat(Octopus.SOL_LOG_CROSSOVER), 2.0 * Octopus.SOL_LOG_CROSSOVER)
        @test relerr(g(h), log_ref(h)) < 1.0e-15
        @test relerr(ForwardDiff.derivative(g, h), dlog_ref(h)) < 1.0e-13
    end
    let xo = Octopus.SOL_LOG_CROSSOVER
        @test abs(g(prevfloat(xo)) - g(nextfloat(xo))) / abs(g(xo)) < 1.0e-15
        # The DERIVATIVE must also meet, which is the quantity U10-6's truncated
        # series actually broke (1.5e-8 at its boundary, against a value jump of
        # 2.5e-13 -- five orders apart, so a value-only continuity check is the
        # weaker half of this pair).
        # Measured 4.96e-14, against the 1.5e-8 the truncated series produced
        # at its boundary -- six orders of discrimination.
        @test abs(ForwardDiff.derivative(g, prevfloat(xo)) -
                  ForwardDiff.derivative(g, nextfloat(xo))) /
              abs(ForwardDiff.derivative(g, xo)) < 5.0e-13
    end

    # U10-7: _wedge formed Delta = (A + asin(px/w) - asin(pxn/w))/b1, an O(b1)
    # angle from O(A) terms — error grew as ~eps*A/b1 (measured 2.8e-10 on z at
    # b1 = 1e-8). Rationalised like `_lattice_bend`; vs BigFloat (the original
    # closed formulas) the error must sit at the representation floor for small
    # b1, and the b1 -> 0 limit must still reach _rot_xz linearly.
    let A = 0.1, x = 1e-3, px = 2e-3, y = -1.5e-3, py = 1.2e-3, z = 5e-4, pz = 1e-3
        function wedge_big(b1)
            Ab, b1b, xb, pxb, yb, pyb, zb, pzb = big.((A, b1, x, px, y, py, z, pz))
            ps = sqrt((1 + pzb)^2 - pxb^2 - pyb^2)
            pxn = pxb * cos(Ab) + (ps - b1b * xb) * sin(Ab)
            w = sqrt((1 + pzb)^2 - pyb^2)
            psn = sqrt((1 + pzb)^2 - pxn^2 - pyb^2)
            xn = xb * cos(Ab) + (xb * pxb * sin(2Ab) + sin(Ab)^2 * (2xb * ps - b1b * xb^2)) /
                                (psn + ps * cos(Ab) - pxb * sin(Ab))
            D = (Ab + asin(pxb / w) - asin(pxn / w)) / b1b
            return xn, pxn, yb + pyb * D, pyb, zb - D * (1 + pzb), pzb
        end
        for b1 in (1e-6, 1e-8, 1e-10)
            o = Octopus._wedge(A, b1, x, px, y, py, z, pz)
            @test maximum(abs.(big.(collect(o)) .- collect(wedge_big(b1)))) < 1.0e-16
        end
        r = collect(Octopus._rot_xz(A, x, px, y, py, z, pz))
        slope = maximum(abs.(collect(Octopus._wedge(A, 1e-3, x, px, y, py, z, pz)) .- r)) / 1e-3
        for b1 in (1e-5, 1e-7, 1e-9)
            @test maximum(abs.(collect(Octopus._wedge(A, b1, x, px, y, py, z, pz)) .- r)) ≈
                  slope * b1 rtol = 1.0e-3
        end
        # exactly reached, and still symplectic, at b1 == 0 and at moderate b1
        @test collect(Octopus._wedge(A, 0.0, x, px, y, py, z, pz)) == r
        S6 = kron(Matrix{Float64}(I, 3, 3), [0.0 1.0; -1.0 0.0])
        for b1 in (0.3, 1e-8)
            J = zeros(6, 6)
            for j in 1:6
                v = ComplexF64[x, px, y, py, z, pz]
                v[j] += 1e-30im
                J[:, j] = imag.(collect(Octopus._wedge(A, b1, v...))) ./ 1e-30
            end
            @test maximum(abs, J' * S6 * J - S6) < 1.0e-13
        end
    end
end
@testset "ref_tilt rolls the design orbit" begin
    u = (3.0e-3, 3.0e-4, -2.0e-3, -2.2e-4, 2.0e-3, 1.1e-3)
    S6 = kron(Matrix{Float64}(I, 3, 3), [0.0 1.0; -1.0 0.0])
    function jac(e)
        J = zeros(6, 6)
        for j in 1:6
            v = ComplexF64[u...]
            v[j] += 1e-30im
            J[:, j] = imag.(collect(e(v...))) ./ 1e-30
        end
        return J
    end

    # Like a misalignment, a roll that is not asked for must leave the runtime
    # exactly what it was, so an ordinary bend keeps its type and its bits.
    @test compile_runtime(SBendSpec(L=1.1, angle=0.198, nst=4)) isa LatticeMagnet
    @test collect(compile_runtime(SBendSpec(L=1.1, angle=0.198, nst=4))(u...)) ==
          collect(compile_runtime(SBendSpec(L=1.1, angle=0.198, nst=4, ref_tilt=0.0))(u...))

    # The nesting is the physics and is visible in the type: the roll is the
    # OUTER wrapper, so a rolled misaligned bend is a RefTilted of a
    # MisalignedElement and never the other way round.
    @test compile_runtime(SBendSpec(L=1.1, angle=0.198, nst=4, ref_tilt=0.3)) isa
          RefTilted{<:LatticeMagnet}
    @test compile_runtime(SBendSpec(L=1.1, angle=0.198, nst=4, ref_tilt=0.3,
                                    x_offset=1e-3)) isa
          RefTilted{<:MisalignedElement}

    # An RBEND reaches the sector map by adding angle/2 to each pole face, and
    # forwards its keywords through that conversion, so it takes a roll too.
    @test compile_runtime(RBendSpec(L=1.1, angle=0.198, nst=4, ref_tilt=0.3)) isa
          RefTilted{<:LatticeMagnet}

    # A conjugation by a rotation inherits symplecticity from what it wraps.
    for s in (SBendSpec(L=1.1, angle=0.198, nst=4, ref_tilt=0.3),
              SBendSpec(L=1.1, angle=0.198, nst=4, ref_tilt=pi / 2),
              SBendSpec(L=1.1, angle=0.198, k1=0.6, nst=4, ref_tilt=0.3),
              RBendSpec(L=1.1, angle=0.198, nst=4, ref_tilt=pi / 2),
              RBendSpec(L=1.1, angle=0.198, k1=0.6, nst=4, ref_tilt=0.3,
                        x_offset=1e-3, misalign_convention=:madx),
              SBendSpec(L=1.1, angle=0.198, k1=0.6, e1=0.1, e2=0.1, nst=4,
                        ref_tilt=0.3, x_offset=1e-3, tilt=0.02,
                        misalign_convention=:madx))
        J = jac(compile_runtime(s))
        @test maximum(abs, J' * S6 * J - S6) < 1.0e-13
    end

    # On a STRAIGHT element the two meanings of "tilt" coincide exactly: with no
    # design orbit to roll, rolling the plane is rolling the body. Bit for bit,
    # because both go through the same pinned R_z -- this is the check that
    # would catch a sign or a transpose in the new rotation.
    for spec in ((L=0.3, k1=1.2, k2=8.0), (L=0.3, k1s=0.9,))
        a = compile_runtime(SBendSpec(; spec..., angle=0, nst=4, ref_tilt=0.37))
        b = compile_runtime(SBendSpec(; spec..., angle=0, nst=4, tilt=0.37))
        @test collect(a(u...)) == collect(b(u...))
    end

    # A rotationally symmetric element cannot notice the roll at all. This also
    # exercises the wrap on an element that does not declare ref_tilt: it is
    # applied wherever it is set, so it is never silently dropped.
    for s in (DriftSpec(L=0.7), SolenoidSpec(L=1.3, ks=0.35))
        rolled = compile_runtime(typeof(s)(; params(s)..., ref_tilt=0.41))
        @test maximum(abs, collect(rolled(u...)) .- collect(compile_runtime(s)(u...))) < 1.0e-15
    end

    # A vertical bend is a horizontal bend with ref_tilt = pi/2, which is the
    # case that was inexpressible before. Two ways of saying it: the dispersion
    # moves plane, and the map is the horizontal one with the axes exchanged.
    let off = (0.0, 0.0, 0.0, 0.0, 0.0, 3.0e-3),
        h = compile_runtime(SBendSpec(L=1.1, angle=0.198, nst=4)),
        v = compile_runtime(SBendSpec(L=1.1, angle=0.198, nst=4, ref_tilt=pi / 2))

        @test abs(v(off...)[1]) < 1.0e-15
        @test v(off...)[3] ≈ h(off...)[1] atol = 1.0e-15
        @test abs(h(off...)[3]) < 1.0e-15

        x, px, y, py, z, pz = u
        X, PX, Y, PY, Z, PZ = h(y, py, -x, -px, z, pz)
        @test maximum(abs, collect(v(u...)) .- (-Y, -PY, X, PX, Z, PZ)) < 1.0e-15
    end

    # Which frame an alignment error is quoted in is a convention split, exactly
    # as the reference point and the composition order already were. With no
    # misalignment there is nothing to quote, so the two must agree; with one,
    # they must not -- and that difference is the whole reason the PTC
    # comparison needs a two-parameter case.
    let b = (ref_tilt=0.3, misalign_convention=:bmad),
        m = (ref_tilt=0.3, misalign_convention=:madx)

        @test collect(compile_runtime(SBendSpec(L=1.1, angle=0.198, nst=4; b...))(u...)) ==
              collect(compile_runtime(SBendSpec(L=1.1, angle=0.198, nst=4; m...))(u...))
        @test collect(compile_runtime(SBendSpec(L=1.1, angle=0.198, nst=4, x_offset=1e-3; b...))(u...)) !=
              collect(compile_runtime(SBendSpec(L=1.1, angle=0.198, nst=4, x_offset=1e-3; m...))(u...))
    end

    # The roll reaches the map, and it is not a relabelling of the body roll:
    # on a BENT element ref_tilt and tilt are different magnets.
    let bare = compile_runtime(SBendSpec(L=1.1, angle=0.198, k1=0.6, nst=4)),
        roll = compile_runtime(SBendSpec(L=1.1, angle=0.198, k1=0.6, nst=4, ref_tilt=0.3)),
        body = compile_runtime(SBendSpec(L=1.1, angle=0.198, k1=0.6, nst=4, tilt=0.3))

        @test maximum(abs, collect(roll(u...)) .- collect(bare(u...))) > 1.0e-6
        @test maximum(abs, collect(roll(u...)) .- collect(body(u...))) > 1.0e-6
    end
end
@testset "A knob-valued ref_tilt resolves at every consumer and follows the knob" begin
    # Fix batch 3 (unit K, section 7) recorded that a knob-valued `ref_tilt`
    # (or `h`) on a bend or a line raised the knob system's directed
    # eager-conversion error in the floor plan, which read it through
    # `Float64(getparam(...))`; owner decision 18 sent it to the hygiene batch.
    # The MAD-X translation campaign (72ecc84) had already routed every floor
    # plan read through `_floor_param` (`_resolve_knob_param` first), so the
    # batch found the defect gone and pins it here, at every consumer of
    # `ref_tilt`: the tracking wrap (`_ref_tilt_wrap`), the `:madx`
    # misalignment's conjugation into the rolled frame, a placement override,
    # the girder's design frames (a misaligned line holding a rolled bend and
    # rolled itself), the survey and a task that must recompile when the knob
    # moves. Each is compared with its numeric twin, exactly: the same
    # operations on the same Float64, so a resolved knob is bit for bit the
    # number. Shown red (the extracted run, hygiene batch report of unit B1)
    # by restoring the old `Float64(getparam(entry, key, 0.0))` read.
    reset_knobs!()
    try
        @knob b1rt.roll = 0.3
        @knob b1rt.girder = -0.2
        u = (1.0e-3, 2.0e-4, -5.0e-4, 1.0e-4, 1.0e-3, 3.0e-4)
        run(op) = collect(op(u...))
        bend(t) = SBendSpec(L=1.1, angle=0.198, nst=4, ref_tilt=t)
        mis(t) = SBendSpec(L=1.1, angle=0.198, nst=4, ref_tilt=t, x_offset=1e-3,
                           x_pitch=7e-4, misalign_convention=:madx)
        girder(t, g) = BeamLine("B1RT_G", bend(t), DriftSpec(L=0.6), QuadrupoleSpec(L=0.4, k1=0.9, nst=2);
                                ref_tilt=g, x_offset=2e-4, y_pitch=-3e-4)
        for (roll, gr) in ((0.3, -0.2), (-0.71, 0.45))
            set_knob!("b1rt.roll", roll)
            set_knob!("b1rt.girder", gr)
            K, G = @knob_expr(b1rt.roll), @knob_expr(b1rt.girder)
            @test run(compile_runtime(bend(K))) == run(compile_runtime(bend(roll)))
            @test run(compile_runtime(mis(K))) == run(compile_runtime(mis(roll)))
            @test run(compile_runtime(girder(K, G))) == run(compile_runtime(girder(roll, gr)))
            @test survey(girder(K, G)) == survey(girder(roll, gr))
            @test Octopus._girder_design_frames(girder(K, G), 0.9) ==
                  Octopus._girder_design_frames(girder(roll, gr), 0.9)
            # A placement override and the derived lattice.
            live = BeamLine("B1RT_P", bend(0.0), DriftSpec(L=0.5))
            live[1].ref_tilt = K
            twin = BeamLine("B1RT_P", bend(roll), DriftSpec(L=0.5))
            @test run(compile_runtime(live[1])) == run(compile_runtime(twin[1]))
            @test survey(live) == survey(twin)
            derived = with_overrides(Lattice(BeamLine("B1RT_W", bend(0.0)); knob_root=:b1rt),
                                     SBendSpec => (ref_tilt=K,))
            @test run(compile_runtime(derived.line[1])) == run(compile_runtime(bend(roll)))
        end
        # A task built on the knob-valued line recompiles when the knob moves.
        set_knob!("b1rt.roll", 0.3); set_knob!("b1rt.girder", -0.2)
        rep() = Phase6DRep([u[1]], [u[2]], [u[3]], [u[4]], [u[5]], [u[6]])
        task = TrackingTask(girder(@knob_expr(b1rt.roll), @knob_expr(b1rt.girder)))
        a = rep(); execute!(task, a; turns=1)
        b = rep(); execute!(TrackingTask(girder(0.3, -0.2)), b; turns=1)
        @test coordinate_arrays(a) == coordinate_arrays(b)
        set_knob!("b1rt.roll", -0.71)
        c = rep(); execute!(task, c; turns=1)
        d = rep(); execute!(TrackingTask(girder(-0.71, -0.2)), d; turns=1)
        @test coordinate_arrays(c) == coordinate_arrays(d)
        @test coordinate_arrays(c) != coordinate_arrays(a)
    finally
        reset_knobs!()
    end
end
@testset "One precision rule: every element kind declares its beam type, a mismatched beam is refused by name on both backends, and every kind has a typed form" begin
    # Owner decision 2026-10-16 (fix H of the crab-cavity noise neighbour audit):
    # ONE precision rule for every element kind. A beam whose element type
    # differs from an element's parameter type is refused at compile by name,
    # for every kind, on both backends, so a Float32 beam needs Float32
    # elements everywhere -- loud, one rule, no silent narrowing anywhere. The
    # trait `_required_beam_eltype` (src/track/Track.jl) is DERIVED from the
    # runtime's numeric type parameter; every kind has a `Spec{T}` form that
    # stores `numeric_type = T`, which `numeric_type(spec)` returns and every
    # compile constructor builds in; the wraps follow their subject. RED on
    # ac3fbb2 (fix D's tree, three kinds behind the refusal): the trait of a
    # drift is `nothing`, 21 kinds have no typed form (a TypeError), the
    # keyword `numeric_type=Float32` is stored as inert metadata and compiles
    # Float64, a Float64 element on a Float32 beam runs narrowed on the CPU
    # for 28 kinds and fails CUDA device compile for 10 (`InvalidIRError`),
    # the Lorentz boost types itself from its angle.
    set_global_rng!(seed=0x5eed, method=:philox)
    cpu = CPUThreadsExecutionPolicy()
    rep32() = Phase6DRep(Float32[1.0e-3, -5.0e-4, 2.0e-4, 0.0], Float32[2.0e-4, 1.0e-4, -3.0e-4, 0.0],
                         Float32[-5.0e-4, 2.5e-4, 1.0e-4, 0.0], Float32[1.0e-4, -2.0e-4, 5.0e-5, 0.0],
                         Float32[2.0e-3, -1.0e-3, 5.0e-4, 0.0], Float32[1.0e-3, -5.0e-4, 2.0e-4, 0.0])
    rep64() = Phase6DRep([1.0e-3, -5.0e-4, 2.0e-4, 0.0], [2.0e-4, 1.0e-4, -3.0e-4, 0.0],
                         [-5.0e-4, 2.5e-4, 1.0e-4, 0.0], [1.0e-4, -2.0e-4, 5.0e-5, 0.0],
                         [2.0e-3, -1.0e-3, 5.0e-4, 0.0], [1.0e-3, -5.0e-4, 2.0e-4, 0.0])
    cuda_rep(h) = Phase6DRep((Octopus.CUDA.CuArray(a) for a in coordinate_arrays(h))...)
    message(err) = err isa ArgumentError ? sprint(showerror, err) : ""
    # Constructions the unfixed tree cannot form (a `Spec{Float32}` of a kind
    # without a typed form is a TypeError there) are attempted, not run bare,
    # so RED reports every part's own reason instead of stopping at the first.
    attempt(f) = try
        f()
    catch e
        e
    end
    refusal(spec, rep, policy) = try
        execute!(TrackingTask((spec,); policy=policy), rep; turns=1)
        nothing
    catch e
        e
    end
    finite32(rep) = eltype(first(coordinate_arrays(rep))) === Float32 &&
                    all(all(isfinite, Array(a)) for a in coordinate_arrays(rep))
    kinds = sort!(collect(keys(Octopus.ELEMENT_META_BY_KIND)))
    untyped_params(spec) = Dict{Symbol,Any}(k => v for (k, v) in Octopus.params(spec) if k !== :numeric_type)
    # The keyword route to a kind's typed form, over the registry example's own
    # parameters: what reflection and the effectiveness contract use.
    typed_example(kind, T) = Octopus.ELEMENT_META_BY_KIND[kind].friendly_constructor(;
        numeric_type=T, untyped_params(example_spec(ElementSpec{kind}))...)
    # The typed form's spelling as the remedy names it: the crab cavity's own
    # `{N,T}`, every other kind's `{T}` (derived from the registry).
    typed_name(kind, T) = kind === :thin_crab_cavity ?
        "ThinCrabCavitySpec{$(Octopus.param(example_spec(ElementSpec{kind}), :N)),$(T)}" :
        "$(nameof(Octopus.ELEMENT_META_BY_KIND[kind].friendly_constructor)){$(T)}"
    floats(v) = v isa AbstractFloat ? Any[v] :
                v isa Union{Tuple,AbstractArray} ? Any[x for u in v for x in floats(u)] : Any[]
    # The keys a kind keeps at the precision they were given in (the RF cavities' physical inputs, API
    # migration stage 6, `_toml_given_precision_keys`) obey the rule in their own form and are pinned beside
    # the other floats in (b) below (the pair-5+6 correction batch, review lead R6-2; left out silently before):
    # the typed form stores them AS GIVEN, bit for bit, the compile derives from them in that precision and
    # rounds to T (the `rf32` pins further down), and the snapshot carries their own type through a round
    # trip; every other float is T.
    given_keys(spec) = Octopus._toml_given_precision_keys(Val(Octopus.kind(spec)))
    stored_floats(spec) = Any[x for (k, v) in Octopus.params(spec) if !(k in given_keys(spec)) for x in floats(v)]
    read_back(lat) = getfield(only(line_entries(parse_machine(machine_toml(Machine(lat)))[Symbol(lat.name)].line)), :spec)
    fieldequal(a, b) = typeof(a) === typeof(b) &&
        all(f -> (x = getfield(a, f); y = getfield(b, f); x isa Octopus.AbstractTrackingMethod || isequal(x, y)), fieldnames(typeof(a)))

    # (a) The trait is DERIVED, for every kind, from the runtime's numeric type
    # parameter: every registry example compiles to a runtime answering Float64,
    # the marker included since fix I (its `Marker{M,T}` carries the type as a
    # bare parameter; it answered `nothing` before, the one kind outside the
    # rule); structurally, no concrete runtime op carries two numeric type
    # parameters, and the ops carrying none are exactly the two containers that
    # answer with what they hold.
    no_type = Symbol[]
    for kind in kinds
        t = Octopus._required_beam_eltype(compile_runtime(example_spec(ElementSpec{kind})))
        t === nothing ? push!(no_type, kind) : (@test t === Float64)
    end
    @test isempty(no_type)
    numeric_params(S) = [p for p in Base.unwrap_unionall(S).parameters
                         if p isa TypeVar && p.ub !== Any && p.ub <: Number]
    # Octopus-defined ops only: the suite's own fixture ops (synthetic
    # `AbstractTrackOp` subtypes other testsets define) are not kinds.
    concrete_ops = Octopus._concrete_octopus_subtypes(Octopus.AbstractTrackOp)
    @test all(S -> length(numeric_params(S)) <= 1, concrete_ops)
    @testset let typeless_ops = sort!(string.(nameof.([S for S in concrete_ops if isempty(numeric_params(S))])))
        @test typeless_ops == ["CompositeLine", "TurnModulated"]
    end
    @test Octopus._required_beam_eltype(compile_runtime(BeamLine("markers", MarkerSpec(), MarkerSpec()))) === Float64
    mixed = attempt(() -> compile_runtime(BeamLine("mixed", DriftSpec(L=0.5), DriftSpec{Float32}(L=0.5))))
    @test !(mixed isa Exception) && Octopus._required_beam_eltype(mixed) === nothing   # the members disagree
    @test occursin("LatticeMagnet: the beam's coordinates are Float32 but the element compiled in Float64",
                   message(refusal(BeamLine("mixed", DriftSpec(L=0.5), DriftSpec{Float32}(L=0.5)), rep32(), cpu)))

    # (b) Every kind but :line has a typed form, reached by `Spec{Float32}` and
    # by the keyword `numeric_type=Float32` (the same stored parameters): the
    # schema declares the key, the spec stores Float32 and every floating-point
    # parameter as Float32, the runtime's trait is Float32 (the marker's too,
    # since fix I), a Float32 beam tracks through it on the CPU with Float32
    # coordinates, and the two mismatches are refused by name, the remedy
    # naming this kind's typed form.
    # A stored kernel (`ElementMeta.stored_kernel_of`; the API cleanup's ruling of 2026-12-05) is no line
    # element and has no public typed form: its precision is its owner's, pinned through the owner here.
    is_kernel(kind) = Octopus.ELEMENT_META_BY_KIND[kind].stored_kernel_of !== nothing
    @test any(is_kernel, kinds) && all(k -> !is_kernel(Octopus.ELEMENT_META_BY_KIND[k].stored_kernel_of), filter(is_kernel, kinds))
    for kind in kinds
        (kind === :line || is_kernel(kind)) && continue
        meta = Octopus.ELEMENT_META_BY_KIND[kind]
        ctor = meta.friendly_constructor
        example = example_spec(ElementSpec{kind})
        @testset let kind = kind
            @test ctor isa UnionAll                                   # a parametric Spec{T}
            @test haskey(parameter_schema(ElementSpec{kind}), :numeric_type)
            @test parameter_schema(ElementSpec{kind}).numeric_type.default === Float64
            typed = typed_example(kind, Float32)
            @test numeric_type(typed) === Float32
            @test Octopus.param(typed, :numeric_type) === Float32
            @test all(x -> x isa Float32, stored_floats(typed))
            for k in given_keys(typed)
                haskey(untyped_params(example), k) || continue
                @test Octopus.param(typed, k) === untyped_params(example)[k]     # a given-precision key: stored as given
            end
            if !isempty(given_keys(typed))
                # the given-precision keys through the snapshot: the typed example (Float64 inputs in a Float32
                # element) and its all-Float32 twin (Float32 inputs) each read back with their stored input types
                # and compile the same element, in a Float32 lattice
                back = read_back(Lattice(BeamLine("OPR_$(kind)", typed); eltype=Float32))
                @test all(Octopus.param(back, k) === Octopus.param(typed, k) for k in given_keys(typed) if Octopus.hasparam(typed, k))
                @test fieldequal(compile_runtime(back), compile_runtime(typed))
                narrowed = ctor{Float32}(; (k => (k in given_keys(typed) && v isa AbstractFloat ? Float32(v) : v)
                                            for (k, v) in untyped_params(example))...)
                @test all(x -> x isa Float32, Any[Octopus.param(narrowed, k) for k in given_keys(narrowed)
                                                  if Octopus.hasparam(narrowed, k) && Octopus.param(narrowed, k) isa AbstractFloat])
                back32 = read_back(Lattice(BeamLine("OPR32_$(kind)", narrowed); eltype=Float32))
                @test all(Octopus.param(back32, k) === Octopus.param(narrowed, k) for k in given_keys(narrowed) if Octopus.hasparam(narrowed, k))
                @test fieldequal(compile_runtime(back32), compile_runtime(narrowed))
            end
            direct = attempt(() -> kind === :thin_crab_cavity ?
                ThinCrabCavitySpec{Octopus.param(example, :N),Float32}(Octopus.param(example, :frequency);
                    (k => v for (k, v) in untyped_params(example) if !(k in (:N, :frequency)))...) :
                ctor{Float32}(; untyped_params(example)...))
            @test !(direct isa Exception)                             # the `Spec{Float32}` spelling exists
            @test direct isa Exception || untyped_params(direct) == untyped_params(typed)   # the two spellings store the same
            @test direct isa Exception || numeric_type(direct) === Float32
            rt32 = compile_runtime(typed)
            @test Octopus._required_beam_eltype(rt32) === Float32
            set_global_rng!(seed=0x5eed, method=:philox)
            r = rep32()
            task = TrackingTask((typed,); policy=cpu)
            execute!(task, r; turns=1)
            if Octopus._requires_tracking_task(typeof(typed))
                expected = map(copy, coordinate_arrays(r))
                for (i, array) in enumerate(coordinate_arrays(r))
                    array .+= Float32(i)
                end
                execute!(task, r; turns=1)
                @test all(isequal(a, b) for (a, b) in zip(coordinate_arrays(r), expected))
            end
            @test finite32(r)
            err = refusal(example, rep32(), cpu)
            @test occursin("the beam's coordinates are Float32 but the element compiled in Float64", message(err))
            @test occursin("Remedy: ", message(err)) && occursin(typed_name(kind, Float32), message(err))
            reverse = refusal(typed, rep64(), cpu)
            @test occursin("the beam's coordinates are Float64 but the element compiled in Float32", message(reverse))
            @test occursin(typed_name(kind, Float64), message(reverse))
        end
    end
    # :line has no typed form of its own: its members carry the type. The
    # registry example (a Float64 quadrupole) refuses a Float32 beam naming the
    # member; the same line of Float32 members tracks it.
    line32 = attempt(() -> BeamLine("CELL32", QuadrupoleSpec{Float32}(L=0.4, k1=1.7, nst=2)))
    @test occursin("LatticeMagnet: the beam's coordinates are Float32", message(refusal(example_spec(ElementSpec{:line}), rep32(), cpu)))
    @test !(line32 isa Exception) && compile_runtime(line32) isa Octopus.CompositeLine &&
          Octopus._required_beam_eltype(compile_runtime(line32)) === Float32
    r_line = rep32()
    @test (line32 isa Exception ? false : (execute!(TrackingTask((line32,); policy=cpu), r_line; turns=1); finite32(r_line)))

    # (c) The same on CUDA, for every kind: the Float64 example refuses the
    # Float32 device beam with an ArgumentError before any device compile --
    # no InvalidIRError anywhere, where fix D's measurement had 12 kinds fail
    # there -- and the Float32 typed form tracks the Float32 device beam.
    if CUDA_TESTS_ACTIVE
        gpu = CUDAExecutionPolicy()
        for kind in kinds
            is_kernel(kind) && continue                             # tracked through its owner (part (b))
            example = example_spec(ElementSpec{kind})
            typed = kind === :line ? line32 : attempt(() -> typed_example(kind, Float32))
            if typed isa Exception                                  # reported by part (b)
                # Through `attempt`, so a kind without a typed form is one kind's
                # visible skip and not an abort of the device half at that kind
                # (2026-10-18 audit F-213/U32-6: only `line32` went through it).
                @testset let kind = kind
                    @test_skip "no typed form: this kind's device run is not exercised (part (b) reports it)"
                end
                continue
            end
            @testset let kind = kind
                err = refusal(example, cuda_rep(rep32()), gpu)
                @test err isa ArgumentError
                @test occursin("the beam's coordinates are Float32 but the element compiled in Float64", message(err))
                set_global_rng!(seed=0x5eed, method=:philox)
                g = cuda_rep(rep32())
                task = TrackingTask((typed,); policy=gpu)
                execute!(task, g; turns=1)
                if Octopus._requires_tracking_task(typeof(typed))
                    expected = map(Array, coordinate_arrays(g))
                    for (i, array) in enumerate(coordinate_arrays(g))
                        array .+= Float32(i)
                    end
                    execute!(task, g; turns=1)
                    @test all(isequal(Array(a), b) for (a, b) in zip(coordinate_arrays(g), expected))
                end
                Octopus.CUDA.synchronize()
                @test finite32(g)
            end
        end
    else
        @test_skip "CUDA inactive: the device side of the one rule ($(length(kinds)) refusals or runs, $(length(kinds)) typed runs) is not exercised"
    end

    # (d) The kinds that joined the rule here, each at its own seam. The
    # Lorentz boost follows the floor (its type followed `float(angle)` alone):
    # a Float32 angle gives a Float64 boost, the typed form a Float32 one, and
    # the inverse keeps its boost's type. The aperture floors (its limits'
    # types decided before). The RF cavity has the typed form fix D said it
    # lacked, by frequency and by harmon, and refuses a Float64 turn table on
    # it as the crab twin does. A magnet's typed form keeps its counts as
    # integers and types an integer length; the untyped form still floors
    # Float32 inputs and still widens to a dual (BigFloat standing in). The
    # Gaussian strong beam compiles its thin in its own type and refuses a
    # thin RUNTIME of another type; a stored numeric_type that is not a Number
    # type is refused by name.
    @test compile_runtime(LorentzBoostSpec(0.01f0)) isa Octopus.LorentzBoost{NonSymplectic6DMap,Float64}
    @test Octopus.param(LorentzBoostSpec(0.01f0), :angle) === 0.01f0           # stored as given, floored at compile
    b32 = attempt(() -> compile_runtime(LorentzBoostSpec{Float32}(0.01)))
    @test b32 isa Octopus.LorentzBoost{NonSymplectic6DMap,Float32} && b32.angle === 0.01f0
    @test compile_runtime(RevLorentzBoostSpec{Float32}(; angle=0.01)) isa Octopus.RevLorentzBoost{NonSymplectic6DMap,Float32}
    @test !(b32 isa Exception) && Octopus.inverse_boost(b32) isa Octopus.RevLorentzBoost{NonSymplectic6DMap,Float32}
    @test Octopus.inverse_boost(compile_runtime(LorentzBoostSpec(0.01))) isa Octopus.RevLorentzBoost{NonSymplectic6DMap,Float64}
    @test Octopus.LorentzBoost(0.01f0) isa Octopus.LorentzBoost{NonSymplectic6DMap,Float64}   # the direct form floors too
    @test compile_runtime(ApertureSpec(x_limit=1.0f-2, y_limit=1.0f-2)) isa Octopus.Aperture{Nothing,NonSymplectic6DMap,Nothing,Float64}
    @test compile_runtime(ApertureSpec{Float32}(x_limit=1.0e-2, y_limit=1.0e-2)) isa Octopus.Aperture{Nothing,NonSymplectic6DMap,Nothing,Float32}
    rf32 = attempt(() -> ThinRFCavitySpec{Float32}(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=PMASS_EV, phase=0.3, L=0.5))
    # The typed form keeps the voltage route's inputs at the precision they were given in (API migration
    # stage 6) and compiles the Float32 rounding of the Float64 derivation; its other floats are Float32.
    @test !(rf32 isa Exception) && numeric_type(rf32) === Float32 && Octopus.param(rf32, :voltage) === 12.0e6 &&
          Octopus.param(rf32, :e0) === 275.0e9 && compile_runtime(rf32).strength isa Float32 &&
          Octopus.param(rf32, :L) === 0.5f0
    @test compile_runtime(rf32) isa Octopus.ThinRFCavity{Symplectic6DMap,Float32}
    @test compile_runtime(ThinRFCavitySpec{Float32}(; frequency=400.8e6, voltage=12.0e6, e0=275.0e9, mc2=PMASS_EV)) isa
          Octopus.ThinRFCavity{Symplectic6DMap,Float32}
    harm32 = attempt(() -> ThinRFCavitySpec{Float32}(; harmon=1200, voltage=12.0e6, e0=275.0e9, mc2=PMASS_EV))
    @test !(harm32 isa Exception) && numeric_type(harm32) === Float32 && Octopus.param(harm32, :harmon) == 1200 &&
          !Octopus.hasparam(harm32, :frequency)
    err_rf_table = try
        compile_runtime(ThinRFCavitySpec{Float32}(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=PMASS_EV,
                                                   phase_noise=TurnTable([0.01, 0.02])))
        nothing
    catch e
        e
    end
    @test occursin("phase_noise: a Float64 turn table on a Float32 cavity", message(err_rf_table))
    @test compile_runtime(ThinRFCavitySpec{Float32}(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=PMASS_EV,
                                                     phase_noise=TurnTable([0.01f0, 0.02f0]))) isa TurnModulated
    @test compile_runtime(ThinRFCavitySpec(400.8f6; voltage=12.0f6, e0=275.0f9, mc2=Float32(PMASS_EV))) isa
          Octopus.ThinRFCavity{Symplectic6DMap,Float64}                               # untyped: the floor, unchanged
    q32 = attempt(() -> QuadrupoleSpec{Float32}(L=1, k1=0.3, nst=4))
    @test !(q32 isa Exception) && Octopus.param(q32, :nst) === 4 && Octopus.param(q32, :L) === 1 &&
          Octopus.param(q32, :kn) === (0.0f0, 0.3f0)
    @test compile_runtime(q32) isa Octopus.LatticeMagnet{Symplectic6DMap,Float32} && compile_runtime(q32).nst == 4
    @test compile_runtime(QuadrupoleSpec(L=0.5f0, k1=0.3f0)) isa Octopus.LatticeMagnet{Symplectic6DMap,Float64}
    @test compile_runtime(QuadrupoleSpec(L=big"0.4", k1=big"1.7", nst=4)) isa Octopus.LatticeMagnet{Symplectic6DMap,BigFloat}
    @test compile_runtime(RBendSpec{Float32}(L=1.0, angle=0.05, nst=2)) isa Octopus.LatticeMagnet{Symplectic6DMap,Float32}
    @test compile_runtime(SBendSpec(; numeric_type=Float32, L=1.0, angle=0.05, nst=2)) isa Octopus.LatticeMagnet{Symplectic6DMap,Float32}
    @test compile_runtime(ThinQuadrupoleSpec{Float32}(k1l=0.05)).knl === (0.0f0, 0.05f0)
    @test compile_runtime(SolenoidSpec{Float32}(L=2.0, ks=0.35)) isa Octopus.Solenoid{Symplectic6DMap,Float32}
    @test compile_runtime(PatchSpec{Float32}(angle_x=12.5e-3)) isa Octopus.Patch{NonSymplectic6DMap,Float32}
    @test compile_runtime(ThinAcceleratingCavitySpec{Float32}(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=PMASS_EV)) isa
          Octopus.ThinAcceleratingCavity{NonSymplectic6DMap,Float32}
    # The stored-form rule for a kernel given through thin= (the kernel built through its internal
    # builder; its public constructor is a deprecated spelling that warns, stage 2).
    thin64 = Octopus._thin_strong_beam_spec(; kbb=1.0e-7, beta=(1.0, 1.0), sigma=(1.0e-4, 1.0e-5))
    g32 = GaussianStrongBeamSpec{Float32}(thin=thin64, ns=3, sigz=7.0e-3)
    @test compile_runtime(g32) isa Octopus.GaussianStrongBeam{WeakStrongBeamBeamMap,Float32}
    @test compile_runtime(g32).thin isa Octopus.ThinStrongBeam{WeakStrongBeamBeamMap,Float32}
    err_thin = try
        compile_runtime(GaussianStrongBeamSpec{Float32}(thin=compile_runtime(thin64), ns=3, sigz=7.0e-3))
        nothing
    catch e
        e
    end
    @test occursin("gaussian_strong_beam: the wrapped thin strong beam compiled in Float64", message(err_thin))
    err_key = try
        numeric_type(ElementSpec{:drift}(; L=0.5, numeric_type=32))
        nothing
    catch e
        e
    end
    @test occursin("numeric_type must be a Number type", message(err_key))
    @test numeric_type(ElementSpec{:drift}(; L=0.5, numeric_type=Float32)) === Float32   # the raw spec's spelling

    # (e) The wraps follow their subject: a typed element's misalignment and
    # design roll are built in its type, a Float32 girder's frame changes in
    # its members' type, a modulated Float32 cavity's wraps in Float32, and a
    # marker's placement in its own type like every kind's (fix I: the
    # `Marker{M,T}` runtime carries the type the wraps are built in).
    wq = attempt(() -> compile_runtime(QuadrupoleSpec{Float32}(L=0.4, k1=1.7, nst=2, x_offset=1.0e-4, ref_tilt=0.01)))
    @test wq isa Octopus.RefTilted{<:Octopus.MisalignedElement{<:Octopus.LatticeMagnet{Symplectic6DMap,Float32},Float32},Float32}
    @test !(wq isa Exception) && Octopus._required_beam_eltype(wq) === Float32
    girder = attempt(() -> compile_runtime(BeamLine("G32", DriftSpec{Float32}(L=0.5), QuadrupoleSpec{Float32}(L=0.4, k1=1.7, nst=2); x_offset=1.0e-4)))
    @test girder isa Octopus.MisalignedElement{<:Octopus.CompositeLine,Float32}
    @test compile_runtime(BeamLine("G64", DriftSpec(L=0.5), QuadrupoleSpec(L=0.4, k1=1.7, nst=2); x_offset=1.0e-4)) isa
          Octopus.MisalignedElement{<:Octopus.CompositeLine,Float64}
    wc = compile_runtime(ThinCrabCavitySpec{1,Float32}(394.0f6; strengthX=(2.0f-3,), x_offset=1.0e-4,
                                                        phase_noise=(WhiteNoise(1.0e-3; rng_id=4120),)))
    @test wc isa Octopus.MisalignedElement{<:TurnModulated{<:Octopus.ThinCrabCavity{1,Symplectic6DMap,Float32}},Float32}
    # (a misaligned marker is the bare marker of its type since the simplification batch's second session, unit U5:
    # `_misaligned_identity`; the zero-zeta crab dispersion, an identity of a kind with a field, keeps the wrap)
    @test compile_runtime(MarkerSpec{Float32}(x_offset=1.0e-4)) isa Octopus.Marker{Symplectic6DMap,Float32}
    @test compile_runtime(MarkerSpec(x_offset=1.0e-4)) isa Octopus.Marker{Symplectic6DMap,Float64}
    @test compile_runtime(CrabDispersionSpec{Float32}(zeta1=0.0f0, x_offset=1.0e-4)) isa Octopus.MisalignedElement{<:Any,Float32}
    r_girder = rep32()
    @test (girder isa Exception ? false :
           (execute!(TrackingTask((BeamLine("G32", DriftSpec{Float32}(L=0.5), QuadrupoleSpec{Float32}(L=0.4, k1=1.7, nst=2); x_offset=1.0e-4),);
                                  policy=cpu), r_girder; turns=1); finite32(r_girder)))

    # (f) Float32 PHYSICS through a Float32 cell, stated tolerances: one turn
    # through quadrupoles, drifts, a sextupole, a thin quadrupole, a solenoid,
    # a patch, a sector bend and a weak-strong kick, Float32 elements on a
    # Float32 beam against the Float64 twin, and CPU against CUDA on the
    # Float32 cell. Each gap is taken per coordinate against that coordinate's
    # own scale (its largest magnitude over the beam), never in ulps: a
    # coordinate that passes near zero makes an ulp count meaningless (65757
    # ulps32 of a z of 1e-9 was 1.9e-7 absolute). Measured 2026-10-16 (RTX
    # 4500 Ada, the fix H report): transverse and pz, Float32 vs Float64 at
    # most 5.0e-6 of scale and CPU vs CUDA 2.6e-6; z, 1.35e-4 and 9.2e-5 -- the
    # drift's path-length term `1/ps - 1` cancels two O(1) numbers, so z
    # carries an absolute Float32 rounding of eps32 per drift however the rest
    # is computed, and the two backends' libm/libdevice and FMA contraction
    # differ at that level. The pins are above ten times each measurement
    # (the one-tenth / ten rule) and the measurements are printed so another
    # machine's log carries its own numbers; a Float64 element narrowed on
    # store, or a wrong kick, lands orders of magnitude outside them, and the
    # Float32-vs-Float64 gap is also required to be nonzero: the cell is
    # genuinely computed in Float32.
    cell(T) = (QuadrupoleSpec{T}(L=0.4, k1=1.7, nst=4), DriftSpec{T}(L=0.5),
               SextupoleSpec{T}(L=0.2, k2=3.0, nst=2), QuadrupoleSpec{T}(L=0.4, k1=-1.7, nst=4),
               DriftSpec{T}(L=0.5), ThinQuadrupoleSpec{T}(k1l=0.05), SolenoidSpec{T}(L=0.3, ks=0.4),
               PatchSpec{T}(angle_y=1.0e-3), SBendSpec{T}(L=1.0, angle=0.05, nst=4),
               GaussianStrongBeamSpec{T}(kbb=1.0e-5, beta=(1.0, 1.0), sigma=(1.0e-3, 1.0e-3), ns=1))
    n32 = 256
    big(T) = Phase6DRep(collect(T, range(-1.0e-3, 1.0e-3; length=n32)), zeros(T, n32),
                        collect(T, range(0.5e-3, -0.5e-3; length=n32)), zeros(T, n32),
                        collect(T, range(-2.0e-3, 2.0e-3; length=n32)), fill(T(1.0e-4), n32))
    c32 = try cell(Float32) catch e; e end
    @test !(c32 isa Exception)
    # Per-coordinate gaps over each coordinate's own scale: (transverse and
    # pz, z), the z class apart for the cancellation above.
    function scaled_gaps(a, b, ref)
        gaps = [maximum(abs.(Float64.(Array(x)) .- Float64.(Array(y))); init=0.0) / maximum(abs, Array(r))
                for (x, y, r) in zip(coordinate_arrays(a), coordinate_arrays(b), coordinate_arrays(ref))]
        return maximum(gaps[[1, 2, 3, 4, 6]]), gaps[5]
    end
    if !(c32 isa Exception)
        ref64 = big(Float64)
        execute!(TrackingTask(cell(Float64); policy=cpu), ref64; turns=1)
        out32 = big(Float32)
        execute!(TrackingTask(c32; policy=cpu), out32; turns=1)
        @test finite32(out32)
        gap_t, gap_z = scaled_gaps(out32, ref64, ref64)
        @testset let float32_vs_float64_transverse_pz = gap_t, float32_vs_float64_z = gap_z
            println("one precision rule: Float32 cell vs Float64 twin, max |gap| / scale: transverse and pz ",
                    float32_vs_float64_transverse_pz, ", z ", float32_vs_float64_z)
            @test float32_vs_float64_transverse_pz <= 1.0e-4            # measured 5.0e-6
            @test float32_vs_float64_z <= 2.0e-3                         # measured 1.35e-4
            @test float32_vs_float64_transverse_pz > 0.0                 # genuinely Float32 arithmetic
        end
        if CUDA_TESTS_ACTIVE
            gpu32 = cuda_rep(big(Float32))
            execute!(TrackingTask(c32; policy=CUDAExecutionPolicy()), gpu32; turns=1)
            Octopus.CUDA.synchronize()
            cg_t, cg_z = scaled_gaps(out32, gpu32, ref64)
            @testset let cpu_cuda_transverse_pz = cg_t, cpu_cuda_z = cg_z
                println("one precision rule: Float32 cell CPU/CUDA, max |gap| / scale: transverse and pz ",
                        cpu_cuda_transverse_pz, ", z ", cpu_cuda_z)
                @test cpu_cuda_transverse_pz <= 5.0e-5                   # measured 2.6e-6
                @test cpu_cuda_z <= 1.0e-3                               # measured 9.2e-5
            end
        else
            @test_skip "CUDA inactive: the CPU/CUDA agreement of the Float32 cell is not measured"
        end
    end

    # (g) The strong-strong twin refuses a mismatched magnet by name, per line,
    # and tracks the typed line.
    mkb(T, id) = Beam(64, cpu, T; beta=(0.55, 0.056, 12.7), alpha=(0.0, 0.0, 0.0),
                      emit=(1.0e-4, 1.0e-5, 1.0e-2) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0, charge=-1.0, mc2=EMASS_EV,
                      E0=10.0e9, npart=1.7e11, rng_id=id)
    err_ss = attempt(() -> execute!(StrongStrongTask((StrongStrongCollision(:ip), DriftSpec(L=1.0)),
                                                     (StrongStrongCollision(:ip), DriftSpec{Float32}(L=1.0))),
                                    mkb(Float32, 4121), mkb(Float32, 4122); turns=1))
    @test occursin("in beam 1's line: LatticeMagnet: the beam's coordinates are Float32 but the element compiled in Float64", message(err_ss))
    b1, b2 = mkb(Float32, 4123), mkb(Float32, 4124)
    ran32 = attempt(() -> execute!(StrongStrongTask((StrongStrongCollision(:ip), DriftSpec{Float32}(L=1.0)),
                                                    (StrongStrongCollision(:ip), DriftSpec{Float32}(L=1.0))), b1, b2; turns=1))
    @test !(ran32 isa Exception) && finite32(b1.rep) && finite32(b2.rep)
    set_global_rng!(seed=0x5eed, method=:philox)
end
@testset "A Float32 magnet with every fringe computes in Float32 on both backends" begin
    # Plan step 6, unit FX1 (found by unit JC, pre-existing): `_multipole_fringe`
    # formed its factor `NF = (j + 2) / j` from two Ints, a Float64, so a Float32
    # magnet with `fringe = :all` (or `:multipole`) returned Float64 coordinates
    # from the host kernel (stored back into the Float32 beam without a word) and
    # its CUDA kernel did not compile (`InvalidIRError ... ijl_get_nth_field_checked`
    # at the type-unstable body loop). The factor is now formed in the magnet's
    # type. Every kind with a `fringe` parameter (derived from the schemas) gets
    # a Float32 instance with multipole content and every fringe on; the host
    # kernel must return six Float32 values and a Float32 beam must track on the
    # device. Red on the unfixed tree for the defect's reason
    # (/tmp/claude-octopus-plan6/FX1/logs/).
    with_fringe = sort!([k for k in keys(Octopus.ELEMENT_META_BY_KIND)
                         if haskey(Octopus.parameter_schema(ElementSpec{k}), :fringe)])
    cases = Dict{Symbol,Any}(
        :drift => DriftSpec{Float32}(L=0.5, fringe=:all),
        :quadrupole => QuadrupoleSpec{Float32}(L=0.4, k1=0.8, nst=2, fringe=:all, va=0.03, vs=1.0e-4),
        :sextupole => SextupoleSpec{Float32}(L=0.25, k2=6.0, nst=2, fringe=:all),
        :octupole => OctupoleSpec{Float32}(L=0.15, k3=80.0, nst=2, fringe=:all),
        :multipole => MultipoleSpec{Float32}(L=0.3, k1=0.5, k2=4.0, nst=2, fringe=:all),
        :sbend => SBendSpec{Float32}(L=1.1, angle=0.05, k1=0.2, k2=1.0, e1=0.02, e2=0.015, fringe=:all, nst=2),
    )
    @testset let kinds_without_a_case = sort!(string.(setdiff(with_fringe, collect(keys(cases))))),
                 cases_without_a_kind = sort!(string.(setdiff(collect(keys(cases)), with_fringe)))
        @test isempty(kinds_without_a_case) && isempty(cases_without_a_kind) && !isempty(with_fringe)
    end
    particle = (1.0f-3, -2.0f-4, 5.0f-4, 1.0f-4, 2.0f-3, 1.0f-3)
    rep32() = Phase6DRep(Float32[1.0e-3, -5.0e-4, 2.0e-4], Float32[2.0e-4, 1.0e-4, -3.0e-4],
                         Float32[-5.0e-4, 2.5e-4, 1.0e-4], Float32[1.0e-4, -2.0e-4, 5.0e-5],
                         Float32[2.0e-3, -1.0e-3, 5.0e-4], Float32[1.0e-3, -5.0e-4, 2.0e-4])
    for kind in with_fringe
        spec = cases[kind]
        op = compile_runtime(spec)
        @testset let case = kind, returned = typeof(Octopus.track_particle(op.method, op, particle...))
            @test returned === NTuple{6,Float32}
        end
        if CUDA_TESTS_ACTIVE
            g = Phase6DRep((Octopus.CUDA.CuArray(a) for a in coordinate_arrays(rep32()))...)
            ran = try
                execute!(TrackingTask((spec,); policy=CUDAExecutionPolicy()), g; turns=2)
                Octopus.CUDA.synchronize()
                nothing
            catch e
                e
            end
            h = rep32()
            execute!(TrackingTask((spec,); policy=CPUThreadsExecutionPolicy()), h; turns=2)
            # Physics-level agreement of the two Float32 backends, stated: within the kind's declared
            # cross-backend bound IN FLOAT32 (`_cross_backend_bound`; a bound per precision since plan
            # step 7, the owner's answer to plan step 6's question 9), counted in Float32 ulps of each
            # coordinate's scale, at least 64 (this 3-particle beam is no point beam). The bend's pole
            # faces took the face class's cancellation, 8388608 in Float32, until plan step 8's composed
            # face momentum made it the body's.
            bound = max(64, Octopus._cross_backend_bound(Octopus._cross_backend_rounding(op), Float32))
            worst = ran === nothing ? maximum(getfield(Octopus._cross_backend_agreement(h, g), k).ulps_of_scale
                                             for k in Octopus._COORDINATE_NAMES) : Inf
            @testset let case = kind, device_error = ran === nothing ? "" : first(sprint(showerror, ran), 200), worst = worst, bound = bound
                @test ran === nothing
                @test ran === nothing && all(all(isfinite, Array(a)) for a in coordinate_arrays(g))
                @test worst <= bound
            end
        else
            @test_skip "CUDA inactive: the Float32 $(kind) with every fringe is not tracked on the device"
        end
    end
end
@testset "The strong beam's 256-bit route: the PSD check as a Cholesky, the BigFloat Faddeeva function, the near-round factor (the rounding simplification batch, unit U2)" begin
    # docs/design/rounding_simplification.md, section 3. Red on 3962dce (U2's base): an elliptic beam's 256-bit build
    # died of `MethodError: no method matching eigvals!(::Symmetric{BigFloat, Matrix{BigFloat}}; ...)` in the PSD check
    # (`_validated_covariance`), and past it `erfcx(::Complex{BigFloat})` had no method and the near-round factor
    # refused BigFloat by name (unit U2's probe u2_routes.jl, red_routes_base.out).
    O = Octopus
    # (1) The PSD check is "is cov + tol I positive definite", a Cholesky: the eigenvalue form's verdicts at its edge
    # (the smallest eigenvalue at -0.99 and -1.01 tol, the reviewer's fixtures, R/r_cholesky_psd.jl), every size.
    tol(scale, ::Type{T}) where {T} = O._covariance_rounding_floor(scale, T)
    function with_min_eig(n, lam_rel, ::Type{T}) where {T}
        Q = Matrix(qr(reshape(sin.(1:(n * n)), n, n)).Q)
        d = [1.0e-8 * 0.5^(i - 1) for i in 1:n]
        d[end] = 0.0
        A = Q * Diagonal(d) * Q'
        d[end] = lam_rel * Float64(tol(maximum(abs, (A + A') / 2), T))
        A = Q * Diagonal(d) * Q'
        return Matrix{T}((A + A') / 2)
    end
    accepted(A, n, T) = try
        O._validated_covariance(A, n, T); true
    catch err
        err isa ArgumentError && occursin("positive semidefinite", sprint(showerror, err)) || rethrow()
        false
    end
    for T in (Float64, Float32), n in (2, 4, 6), (lam, verdict) in ((1.0, true), (0.0, true), (-0.5, true), (-0.99, true),
                                                                   (-1.01, false), (-2.0, false), (-100.0, false))
        @testset let T = T, n = n, min_eigenvalue_over_tol = lam
            @test accepted(with_min_eig(n, lam, T), n, T) == verdict
        end
    end
    setprecision(BigFloat, 256) do
        good = BigFloat[1.0e-8 2.0e-9 0 0; 2.0e-9 1.0e-6 0 0; 0 0 1.0e-8 0; 0 0 0 1.0e-6]
        @test O._validated_covariance(good, 4, BigFloat) isa Matrix{BigFloat}
        bad = copy(good); bad[1, 2] = bad[2, 1] = big(1.0e-6)          # |rho| > 1: an eigenvalue far below -tol
        @test !accepted(bad, 4, BigFloat)
        # (2) the elliptic beam (the regime table's 110 x 12 um) builds and kicks in 256 bits: the near-round factor
        # is Float64's, so its eta (0.98) takes the exact Faddeeva difference; within 64 eps(Float64) of the Float64
        # kick (set at the host erfcx's 62.6-eps worst case, unit M's m1_faddeeva_check.out (d); the Float64 w is
        # within 6 eps since unit U3 of the second session)
        thin = O._thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0, beta=(0.82, 0.075), alpha=(0.01, -0.02),
                                         sigma=(110.0e-6, 12.0e-6))
        big_op = ThinStrongBeam(O._cross_backend_in_precision(thin, BigFloat))
        op = ThinStrongBeam(thin)
        v = (2.0e-4, 1.0e-6, -3.0e-5, 2.0e-7, 1.0e-3, 1.0e-4)
        kB = big_op(BigFloat.(v)...)
        k64 = op(v...)
        @test eltype(kB) === BigFloat
        @test all(abs(kB[c] - v[c] - (k64[c] - v[c])) <= 64 * eps(Float64) * max(abs(k64[c] - v[c]), eps(Float64)) + 1.0e-30
                  for c in (2, 4))
    end
end
@testset "The 256-bit Faddeeva function against Taylor's series at 1024 bits, every form and every switch (the rounding simplification batch, unit U2)" begin
    # `faddeeva_w(::Complex{BigFloat})` (src/math/SpecialMath.jl): the asymptotic series at |z| >= R_A(p) =
    # sqrt((p + 30) ln 2), the Laplace continued fraction at y |z| >= 30, the Dawson integral form elsewhere, the
    # reflection below the real axis. Each against Taylor's series w = sum (iz)^n / Gamma(n/2 + 1) at 1024 bits (unit
    # M's reference, an independent series), within 2^-255 relative at 256 bits; the whole grid and the cost are
    # validation/faddeeva_bigfloat.jl's. Red on 3962dce: `erfcx(::Complex{BigFloat})` had no method.
    O = Octopus
    function series1024(x, y)
        r2 = x * x + y * y
        wp = 1024 + ceil(Int, 1.4426950408889634 * r2 + 2 * log2(sqrt(r2) + 2)) + 40
        setprecision(BigFloat, wp) do
            iz = im * Complex{BigFloat}(BigFloat(x), BigFloat(y))
            iz2 = iz * iz
            te = one(Complex{BigFloat}); to = iz * 2 / sqrt(BigFloat(pi)); s = te + to; n = 0
            tol = BigFloat(2)^-1044
            while true
                te *= iz2 / (BigFloat(n) / 2 + 1); to *= iz2 / (BigFloat(n + 1) / 2 + 1); s += te + to; n += 2
                (n > 4 * r2 + 20 && abs(te) + abs(to) < tol * abs(s)) && break
            end
            s
        end
    end
    ref(x, y) = y >= 0 ? series1024(x, y) : setprecision(BigFloat, 1100) do
        z = Complex{BigFloat}(BigFloat(x), BigFloat(y)); 2 * exp(-z * z) - series1024(-x, -y)
    end
    R = O._faddeeva_big_asymptotic_radius(256)
    points = [(0.0, 0.0), (0.1, 0.05), (3.0, 1.0), (5.0, 0.0), (12.0, 0.1), (13.9, 0.5),     # Dawson (z = 0: af36b2b's
              # stopping rule `abs(term) < tol abs(s)` never held there, every term and the sum being 0, and looped)
              (8.0, 8.0), (3.0, 8.0), (1.0, 13.9),                                           # continued fraction
              (R * cos(0.3) + 1.0e-9, R * sin(0.3)), (R * cos(0.3) - 1.0e-9, R * sin(0.3)),  # |z| = R_A, both sides
              (R + 1.0e-9, 0.0), (20.0, 5.0),                                                # asymptotic
              (sqrt(100 - 9.0), 3.0 * (1 + 1.0e-9)), (sqrt(100 - 9.0), 3.0 * (1 - 1.0e-9)),   # y |z| = 30, both sides
              (0.0, 5.4), (0.0, 5.6), (1.0, -0.5), (5.0, -5.0)]                              # imaginary axis; y < 0
    setprecision(BigFloat, 256) do
        for (x, y) in points
            w = faddeeva_w(Complex{BigFloat}(BigFloat(x), BigFloat(y)))
            r = ref(x, y)
            @testset let z = (x, y)
                @test w isa Complex{BigFloat} && precision(real(w)) == 256
                @test Float64(abs(w - r) / abs(r)) < 2.0^-255
            end
        end
        @test faddeeva_w(big(0.5)) == faddeeva_w(Complex{BigFloat}(big(0.5)))
        # a lost particle's NaN passes through as in Float64 (a DomainError on b6dff43, met by the triage's composed line)
        @test all(isnan, reim(faddeeva_w(Complex{BigFloat}(big(NaN), big(1.0)))))
        @test all(isnan, reim(faddeeva_w(Complex{Float64}(NaN, 1.0))))
        # the Float64 path is the one both backends evaluate (`faddeeva_w_upper_reim`, unit U3 of the second session;
        # the host's erfcx until then)
        @test faddeeva_w(complex(0.5, 0.25)) === complex(faddeeva_w_upper_reim(0.5, 0.25)...)
    end
end
@testset "The Faddeeva function both backends evaluate: one algorithm, Float64-accurate (the rounding simplification batch, unit U3)" begin
    # docs/design/rounding_simplification.md, section 4.2 (the owner's answer 8): the strong beam's host kick evaluated
    # `erfcx(-im z)` (SpecialFunctions; 62.6 eps from the exact w on unit M's grid, 145.6 on U3's dense scan near the
    # real axis) and its CUDA kernel the N = 32 Weideman form (1393 eps at z = 5, the form's truncation), so CPU against
    # CUDA read the algorithms' difference (the two-beam line's CUDA arm at 6.9 times C_A max(envX, 1) over 3 turns on
    # 2000 particles, the base's run of U3's probe u3_instances.jl). Now both evaluate `faddeeva_w_upper_reim`, the
    # N = 40 Weideman form inside Johnson's continued fraction. Red on 7931719: (1) `_faddeeva_weideman_coefficients`
    # had no method; (2) `faddeeva_w` read 145.6 eps at (9.47, 1e-12) and 62.6 at (7.75, 0.01), the device's form
    # 1393 at (5, 0); (3) `faddeeva_w` was not the device's function (U3's red_test_base.out).
    O = Octopus
    # (1) the coefficients are Weideman's, recomputed in 512 bits (the one source the tuple was printed from)
    @testset "Weideman's coefficients" begin
        c, L = O._faddeeva_weideman_coefficients(O.FADDEEVA_WEIDEMAN_N)
        @test length(O.FADDEEVA_WEIDEMAN_COEFFS) == O.FADDEEVA_WEIDEMAN_N == 40
        @test c === O.FADDEEVA_WEIDEMAN_COEFFS && L === O.FADDEEVA_WEIDEMAN_L
    end
    # (2) accuracy against the 256-bit w at the old algorithms' worst points, each form and each switch of Johnson's
    # regions (both sides), in eps of the precision: at most 8 in Float64 (measured 6.8 at worst over 120801 points of
    # [0, 60] x [0, 20], U3's u3_src_accuracy.out; Johnson's fraction read 8.5 at (6.01, 0.2) before the hand-over moved
    # to y > 1 there) and 1 in Float32, which evaluates in Float64 and rounds (0.50 at worst; 3.4 evaluated in Float32)
    pts = [(5.0, 0.0), (5.75, 0.0), (7.75, 0.01), (9.47, 1.0e-12), (5.87, 1.25), (5.67, 5.78), (0.0, 0.0), (0.25, 0.1),
           (1.25, 0.0), (0.0, 5.0), (3.0, 3.0), (6.01, 0.5),
           (5.99, 0.2), (6.01, 0.2), (7.99, 1.0e-9), (8.01, 1.0e-9), (27.99, 0.0), (28.01, 0.0), (2.0, 6.99), (2.0, 7.01),
           (30.0, 1.0e-12), (1.0e3, 1.0e3), (3.0e3, 2.0e3), (1.0e7, 1.0)]
    for T in (Float64, Float32), (x, y) in pts
        xt, yt = T(x), T(y)
        ref = setprecision(BigFloat, 256) do
            faddeeva_w(Complex{BigFloat}(BigFloat(xt), BigFloat(yt)))
        end
        w = faddeeva_w(complex(xt, yt))
        @testset let T = T, z = (x, y)
            @test w isa Complex{T}
            @test Float64(abs(Complex{BigFloat}(w) - ref) / abs(ref)) <= (T === Float64 ? 8 : 1) * eps(T)
            # (3) the host's function is the device's, bitwise, and the lower half plane reflects it
            @test w === complex(faddeeva_w_upper_reim(xt, yt)...) === faddeeva_w_approx(complex(xt, yt))
            @test faddeeva_w(complex(-xt, -yt)) === complex(faddeeva_w_approx_reim(-xt, -yt)...)
        end
    end
    @test faddeeva_w(0.5) === faddeeva_w(complex(0.5)) && faddeeva_w(0.5f0) === faddeeva_w(complex(0.5f0))
    # (4) the host kick and the device kick, both evaluated on the host on the same arguments (the fixture beam, the
    # elliptic class's 110 x 12 um, both precisions): the same function, so the same numbers to the bit
    for T in (Float64, Float32)
        base = Octopus._contract_default_initial_rep(400, T)
        sig1, sig2 = T(110.0e-6), T(12.0e-6)
        host = [Octopus._elliptic_gaussian_kick_principal(sig1, sig2, x, y) for (x, y) in zip(base.x, base.y)]
        device_form = [Octopus._cuda_elliptic_gaussian_kick_principal(sig1, sig2, x, y) for (x, y) in zip(base.x, base.y)]
        @testset let T = T
            @test host == device_form
        end
    end
end
@testset "The 256-bit reference rounds every stored parameter through T before it widens (the owner's question 11; the rounding simplification batch, unit U2)" begin
    # `_cross_backend_in_precision(element, BigFloat)`: a T instance's parameters rounded through T, then widened
    # exactly (`BigFloat(T(p))`), rule parameters, sources and table entries included, so the reference solves the
    # arm's problem. Red on 3962dce: the Float32 instance's reference kept the Float64 literals (a drift's L 0.35 the
    # literal, 1.7e-8 relative from Float32(0.35)), and the leaf check failed on the rows below (they had no route at
    # all: the turn table, the draws, ParticleLinear6D's refusal; with unit M's seams, a WhiteNoise sigma and a
    # particle-tune source stayed Float64 leaves, M/m2_n2000.out, M/m3_particle_tunes.out).
    O = Octopus
    setprecision(BigFloat, 256) do
        for T in (Float64, Float32)
            d = compile_runtime(O._cross_backend_in_precision(O._cross_backend_in_precision(DriftSpec(L=0.35), T), BigFloat))
            @testset let T = T
                @test d.L isa BigFloat && d.L == BigFloat(T(0.35))
            end
        end
        # the Float64 and Float32 conversions are unchanged
        s = QuadrupoleSpec(L=0.35, k1=1.2)
        @test O._cross_backend_in_precision(s, Float64) === s
        @test getfield(O._cross_backend_in_precision(s, Float32), :params) == getfield(O._with_numeric_type(s, Float32), :params)
        @test getparam(O._cross_backend_in_precision(O._cross_backend_in_precision(s, Float32), BigFloat), :kn) ===
              (0.0, Float64(Float32(1.2)))
        # rules, tables and an Irrational, rounded through T and widened; integers kept
        w = O._widen_through(Float32, WhiteNoise(5.0e-3; rng_id=9_121_101))
        @test w isa WhiteNoise{BigFloat} && w.sigma == BigFloat(Float32(5.0e-3)) && w.rng_id == UInt64(9_121_101)
        t = O._widen_through(Float32, TurnTable(Float32[0.1, -0.2]; name="u2"))
        @test t isa TurnTable{BigFloat} && t.offsets == BigFloat.(Float32[0.1, -0.2]) && t.name == "u2"
        @test O._widen_through(Float32, pi) === Float64(Float32(pi)) && O._widen_through(Float32, 7) === 7
        @test O._widen_through(Float64, (0.1, [0.2, 0.3])) == (0.1, [0.2, 0.3])
    end
    # The leaf check (every float leaf of the compiled reference a BigFloat), the triage's first verification, on the
    # rows whose rule parameters or sources are read at use: a parameterized type the widening misses is red here.
    function narrow_leaves!(acc, x, path, depth=0)
        depth > 14 && return acc
        if x isa AbstractFloat
            x isa BigFloat || push!(acc, "$(typeof(x)) at $(path)")
        elseif x isa AbstractArray{<:AbstractFloat}
            eltype(x) === BigFloat || push!(acc, "$(eltype(x)) at $(path)")
        elseif x isa Union{Tuple,NamedTuple,AbstractArray}
            for (i, v) in pairs(x)
                narrow_leaves!(acc, v, path * "[$(i)]", depth + 1)
            end
        elseif isstructtype(typeof(x)) && !(x isa Union{Module,Function,DataType,Symbol,AbstractString,Task,IO})
            for f in fieldnames(typeof(x))
                isdefined(x, f) && narrow_leaves!(acc, getfield(x, f), path * "." * string(f), depth + 1)
            end
        end
        return acc
    end
    labels = ("rf modulated", "crab modulated", "linear6d particle tunes", "the backend-consistency script's composed line")
    for T in (Float64, Float32)
        rows = Dict(r.label => r.element for r in O._cross_backend_regime_instances(T))
        for label in labels
            narrow = O._with_exact_reference(T) do
                setprecision(BigFloat, 256) do
                    big_el = O._cross_backend_exact_reference(rows[label], T)
                    line = O._physics_line(O._runtime_entries(TrackingTask(big_el isa Tuple ? big_el : (big_el,))))
                    narrow_leaves!(String[], line, "line")
                end
            end
            @testset let row = label, T = T
                @test isempty(narrow)
            end
        end
    end
end
@testset "Every instance has a 256-bit route or declares why (_no_exact_route, both ways; the rounding simplification batch, unit U2)" begin
    # The derived instance list (the registry's kinds at their measurement points, a stored kernel inside its owner;
    # the frozen registry examples; every row of the regime table, a runtime row by its own builder), both precisions:
    # the reference built (`_cross_backend_exact_reference`) and tracked one turn (two for a task-managed kind, which
    # measures by mutate and restore) on two particles inside the draw
    # seam (`_with_exact_reference`). Both ways: a build that fails with no declared reason (`_no_exact_route`) is red
    # by name, a declared reason whose build runs is red (stale), and every method declaring one is reached by an
    # instance. Red on 3962dce: 36 instance-precisions had no route and no declaration (the strong beams, the
    # drawing rows, the turn-table cavity, the runtime rows, the particle tunes; the note's section 3). The triage and
    # the census verify the same references further (validation/rounding_triage.jl).
    O = Octopus
    policy = O._contract_policy(CPUThreadsBackend)
    # one turn (an accelerating line is single-pass); two for a task-managed kind (mutate and restore)
    turns(el) = el isa ElementSpec && O._requires_tracking_task(typeof(el)) ? 2 : 1
    function route(el, ::Type{T}, label) where {T}
        try
            O._with_exact_reference(T) do
                setprecision(BigFloat, 256) do
                    big_el = O._cross_backend_exact_reference(el, T; label=label)
                    rep = Phase6DRep((BigFloat.(a) for a in coordinate_arrays(O._contract_default_initial_rep(2, T)))...)
                    Logging.with_logger(Logging.NullLogger()) do
                        O._cross_backend_track!(rep, big_el, policy, turns(el))
                    end
                end
            end
            return nothing
        catch err
            return first(sprint(showerror, err), 300)
        end
    end
    owner_of(k, spec) = (o = O.ELEMENT_META_BY_KIND[k].stored_kernel_of; o === nothing ? spec : GaussianStrongBeamSpec(; thin=spec, ns=1))
    instances = Tuple{String,Any,Any}[]          # (label, T -> element, runtime label or nothing)
    for k in sort!(collect(keys(O.ELEMENT_META_BY_KIND)))
        push!(instances, (string(k), T -> O._cross_backend_in_precision(owner_of(k, O._example_measurement_point(k)), T), nothing))
    end
    for k in sort!(collect(keys(O._FROZEN_EXAMPLE_POINTS)))
        push!(instances, ("example: $(k)", T -> O._cross_backend_in_precision(owner_of(k, O.ELEMENT_META_BY_KIND[k].example), T), nothing))
    end
    tables = Dict(T => O._cross_backend_regime_instances(T) for T in (Float64, Float32))
    for r in tables[Float64]
        label = r.label
        push!(instances, (label, T -> only(x for x in tables[T] if x.label == label).element,
                          r.element isa O.AbstractTrackOp ? label : nothing))
    end
    declared_reached = Set{Any}()
    for (label, build, rlabel) in instances, T in (Float64, Float32)
        el = build(T)
        declared = O._no_exact_route(el)
        failure = route(el, T, rlabel)
        declared === nothing || push!(declared_reached, typeof(el))
        @testset let instance = label, T = T, failure = failure, declared = declared
            @test failure === nothing || declared !== nothing          # no route and no declared reason: red by name
            @test declared === nothing || failure !== nothing          # a stale declaration
        end
    end
    @test length(instances) >= length(O.ELEMENT_META_BY_KIND) + length(tables[Float64])
    # every declaring method (beyond the routed default and the tuple and line walks) is reached by an instance
    structural = (Any, Tuple, ElementSpec{:line})
    declaring = [m.sig.parameters[2] for m in methods(O._no_exact_route) if !(m.sig.parameters[2] in structural)]
    for S in declaring
        @testset let declaring_method = S
            @test any(t -> t <: S, declared_reached)
        end
    end
    # the witness: an element with no route and no declaration is what the first test reads as red (a runtime op
    # handed without its row's label is built by its row, not converted)
    op = compile_runtime(DriftSpec(L=1.0))
    @test route(op, Float64, nothing) !== nothing && O._no_exact_route(op) === nothing
end
@testset "Cross-backend rounding classes declared per kind and checked by measurement, and the marker completes the one precision rule" begin
    # Fix I of the 2026-10-16 crab-cavity noise neighbour audit (2026-10-17),
    # two owner-authorised follow-ups of batch 2.
    #
    # (1) Which cross-backend quantities are bitwise and which are of the ulp
    # class was stated nowhere, and the suite carried pins written "bit for
    # bit" by observation -- the surveyed-cavity pin held for z alone while pz
    # already parted by one ulp through `sin`. Now every runtime op type
    # DECLARES its class (`_cross_backend_rounding` -> `CrossBackendRounding`,
    # src/track/Track.jl: per coordinate `:untouched`, `:bitwise` or `:ulp`
    # with a bound in ulps of the coordinate's scale and a `why`), there is no
    # silent default, the set of types that must declare is derived from the
    # registry and the `AbstractTrackOp` tree, and the declaration is checked
    # by MEASUREMENT: every registry example tracked on both backends (part d),
    # with the mixed fixtures the wrappers and lines need. The rule the classes
    # rest on, measured on 1e5 particles (probes 1 to 7 in
    # result/audit_crab_noise_2026_10_16/fixes/I/): the device fuses `a*b + c`
    # into one FMA where the host rounds twice (which multiply it fuses is the
    # compiler's choice; the straight drift is bitwise at a power-of-two L
    # because the scaling is exact and, since fix batch 3b, its radicand is
    # one fma on both sides -- before that by the kernel's luck), and its libm
    # differs from the host's on
    # transcendentals by one to three ulp on a few percent of arguments, so
    # only untouched or single-operation coordinates are bitwise.
    #
    # (2) The marker, with no numeric parameter, answered `nothing` to
    # `_required_beam_eltype`, so an untyped marker in a Float32 beam was never
    # refused and its placement frames stayed Float64 inside a Float32 line.
    # `Marker{M,T}` now carries the type as a bare parameter: the trait derives
    # it, the wraps follow, the refusal names the kind like every other.
    coords = (:x, :px, :y, :py, :z, :pz)
    mark(class) = join((c === :ulp ? "u" : c === :bitwise ? "b" : "-") for c in (getfield(class, k) for k in coords))
    message(err) = err isa Exception ? sprint(showerror, err) : ""
    attempt(f) = try
        f()
    catch e
        e
    end
    kinds = sort!(collect(keys(Octopus.ELEMENT_META_BY_KIND)))
    cpu = CPUThreadsExecutionPolicy()
    rep32() = Phase6DRep(Float32[1.0e-3, -5.0e-4, 2.0e-4], Float32[2.0e-4, 1.0e-4, -3.0e-4],
                         Float32[-5.0e-4, 2.5e-4, 1.0e-4], Float32[1.0e-4, -2.0e-4, 5.0e-5],
                         Float32[2.0e-3, -1.0e-3, 5.0e-4], Float32[1.0e-3, -5.0e-4, 2.0e-4])
    rep64() = Phase6DRep([1.0e-3, -5.0e-4, 2.0e-4], [2.0e-4, 1.0e-4, -3.0e-4],
                         [-5.0e-4, 2.5e-4, 1.0e-4], [1.0e-4, -2.0e-4, 5.0e-5],
                         [2.0e-3, -1.0e-3, 5.0e-4], [1.0e-3, -5.0e-4, 2.0e-4])
    cuda_rep(h) = Phase6DRep((Octopus.CUDA.CuArray(a) for a in coordinate_arrays(h))...)
    finite_of(T, rep) = eltype(first(coordinate_arrays(rep))) === T &&
                        all(all(isfinite, Array(a)) for a in coordinate_arrays(rep))
    refusal(spec, rep, policy) = try
        execute!(TrackingTask((spec,); policy=policy), rep; turns=1)
        nothing
    catch e
        e
    end
    zpz_map = [1.0 0 0 0 0 0; 0 1.0 0 0 0 0; 0 0 1.0 0 0 0; 0 0 0 1.0 0 0; 0 0 0 0 1.0 -20.0; 0 0 0 0 0 1.0]

    # (a) The marker completes the one precision rule: its runtime carries the
    # type, the trait derives it, the wraps are built in it, a mismatched beam
    # is refused by name with the remedy naming MarkerSpec{T}, and a Float32
    # marker with placement tracks a Float32 beam on both backends.
    @testset "the marker completes the one precision rule" begin
        @test Octopus._required_beam_eltype(compile_runtime(MarkerSpec())) === Float64
        @test Octopus._required_beam_eltype(compile_runtime(MarkerSpec{Float32}())) === Float32
        @test Octopus._required_beam_eltype(compile_runtime(MarkerSpec(; numeric_type=Float32))) === Float32
        @test compile_runtime(MarkerSpec{Float32}()) isa Octopus.Marker{Symplectic6DMap,Float32}
        @test compile_runtime(MarkerSpec()) isa Octopus.Marker{Symplectic6DMap,Float64}
        @test Octopus.Marker() isa Octopus.Marker{Symplectic6DMap,Float64}            # the direct form floors
        w32 = attempt(() -> compile_runtime(MarkerSpec{Float32}(x_offset=1.0e-4, ref_tilt=0.01)))
        @test w32 isa Octopus.RefTilted{<:Octopus.Marker{Symplectic6DMap,Float32},Float32}   # the misalignment short-circuited (unit U5)
        @test !(w32 isa Exception) && Octopus._required_beam_eltype(w32) === Float32
        @test compile_runtime(MarkerSpec(x_offset=1.0e-4)) isa Octopus.Marker{Symplectic6DMap,Float64}
        @test Octopus._required_beam_eltype(compile_runtime(BeamLine("markers", MarkerSpec(), MarkerSpec()))) === Float64
        @test Octopus._required_beam_eltype(compile_runtime(BeamLine("markers32", MarkerSpec{Float32}(), DriftSpec{Float32}(L=0.5)))) === Float32
        @test Octopus._required_beam_eltype(compile_runtime(BeamLine("mixed", MarkerSpec(), DriftSpec{Float32}(L=0.5)))) === nothing   # the members disagree
        @test Octopus._typed_form_names(compile_runtime(MarkerSpec())) == ["MarkerSpec"]
        err = refusal(MarkerSpec(), rep32(), cpu)
        @test occursin("Marker: the beam's coordinates are Float32 but the element compiled in Float64", message(err))
        @test occursin("Remedy: ", message(err)) && occursin("MarkerSpec{Float32}(; ...)", message(err))
        @test occursin("Marker: the beam's coordinates are Float64 but the element compiled in Float32",
                       message(refusal(MarkerSpec{Float32}(), rep64(), cpu)))
        @test occursin("Marker: the beam's coordinates are Float32",
                       message(refusal(BeamLine("mixed", MarkerSpec(), DriftSpec{Float32}(L=0.5)), rep32(), cpu)))
        @test occursin("Marker: the beam's coordinates are Float32",
                       message(refusal(MarkerSpec(x_offset=1.0e-4, ref_tilt=0.01), rep32(), cpu)))   # the wraps descend
        r = rep32()
        @test refusal(MarkerSpec{Float32}(x_offset=1.0e-4, ref_tilt=0.01), r, cpu) === nothing && finite_of(Float32, r)
        r64 = rep64()
        @test refusal(MarkerSpec(x_offset=1.0e-4, ref_tilt=0.01), r64, cpu) === nothing && finite_of(Float64, r64)
        if CUDA_TESTS_ACTIVE
            g = cuda_rep(rep32())
            @test refusal(MarkerSpec{Float32}(x_offset=1.0e-4, ref_tilt=0.01), g, CUDAExecutionPolicy()) === nothing
            Octopus.CUDA.synchronize()
            @test finite_of(Float32, g)
            @test occursin("Marker: the beam's coordinates are Float32 but the element compiled in Float64",
                           message(refusal(MarkerSpec(), cuda_rep(rep32()), CUDAExecutionPolicy())))
        else
            @test_skip "CUDA inactive: the Float32 marker on the device and the device-side refusal are not exercised"
        end
        @test occursin("Symplectic6DMap => Marker", registry_snapshot_markdown())   # the runtime keeps its name
    end

    # (b) Every runtime op type declares its class and the set is derived both
    # ways: the concrete Octopus `AbstractTrackOp` subtypes (the suite's own
    # fixture ops are not Octopus types) are exactly the registry's runtime
    # types plus the three wrappers and `CompositeLine`, each owning a method
    # narrower than the root; a type without one is refused by name, never
    # defaulted; `_rounding_class` refuses a partial, double or unbounded
    # declaration.
    @testset "every runtime type declares, no default" begin
        @test Octopus._COORDINATE_NAMES == coords
        concrete_ops = Octopus._concrete_octopus_subtypes(Octopus.AbstractTrackOp)
        owns(W) = any(methods(Octopus._cross_backend_rounding)) do m
            P = Base.unwrap_unionall(m.sig).parameters
            length(P) >= 2 || return false
            S = Base.rewrap_unionall(P[2], m.sig)
            return !(Octopus.AbstractTrackOp <: S) && W <: S
        end
        @testset let undeclared = sort!(string.(nameof.([S for S in concrete_ops if !owns(S)])))
            @test isempty(undeclared)
        end
        registry_runtimes = Set{Any}(Base.unwrap_unionall(rt).name.wrapper
                                     for meta in values(Octopus.ELEMENT_META_BY_KIND)
                                     for rt in Octopus._declared_runtime_types(meta) if rt isa Type)
        containers = Set{Any}([Octopus.MisalignedElement, Octopus.RefTilted, Octopus.TurnModulated, Octopus.CompositeLine])
        @test Set{Any}(Base.unwrap_unionall(S).name.wrapper for S in concrete_ops) == union(registry_runtimes, containers)
        @test isempty(intersect(registry_runtimes, containers))
        isdefined(Main, :_FixIBareOp) || Core.eval(Main, :(struct _FixIBareOp <: Octopus.AbstractTrackOp end))
        bare = attempt(() -> Octopus._cross_backend_rounding(Main._FixIBareOp()))
        @test bare isa ArgumentError && occursin("_FixIBareOp declares no cross-backend rounding class", message(bare))
        @test_throws ArgumentError Octopus._rounding_class(untouched=(:x,), turns=3, regime="r", why="w")                       # five undeclared
        @test_throws ArgumentError Octopus._rounding_class(untouched=coords, ulp=(:x,), ulp_bound=4, turns=3, regime="r", why="w")   # listed twice
        @test_throws ArgumentError Octopus._rounding_class(untouched=(:x, :px, :y, :py, :z), ulp=(:pz,), ulp_bound=2, turns=3, regime="r", why="w")
        @test_throws ArgumentError Octopus._rounding_class(untouched=(:x, :px, :y, :py, :z), ulp=(:pz,), turns=3, regime="r", why="w")  # no bound
        @test_throws ArgumentError Octopus._rounding_class(untouched=coords, ulp_bound=4, turns=3, regime="r", why="w")           # bound without ulp
        @test_throws ArgumentError Octopus._rounding_class(untouched=coords, turns=3, regime="r", why="  ")
        @test_throws ArgumentError Octopus._rounding_class(untouched=(:x, :px, :y, :py, :z, :q), turns=3, regime="r", why="w")
        c = Octopus._rounding_class(untouched=(:x, :y), bitwise=(:z,), ulp=(:px, :py, :pz), ulp_bound=8, turns=3, regime="r", why="w")
        @test mark(c) == "-u-ubu" && c.ulp_bound == 8 && c.why == "w"
        @test Octopus._bitwise_coordinates(c) == (:x, :y, :z) && Octopus._ulp_coordinates(c) == (:px, :py, :pz)
        @test Octopus._untouched_coordinates(c) == (:x, :y) && !Octopus._all_bitwise(c)
        @test Octopus._all_bitwise(Octopus._rounding_class(untouched=coords, turns=3, regime="r", why="w"))
    end

    # (c) The declared table over the registry examples, printed so the
    # classification is visible in every run, with the load-bearing entries
    # pinned: what is bitwise by construction, what the instance decides, how
    # the wrappers and lines compose.
    table = Dict{Symbol,Any}()
    @testset "the declared classes" begin
        println("cross-backend rounding classes of the registry examples (u ulp, b bitwise, - untouched):")
        for kind in kinds
            # the class point (`_example_measurement_point`): the registry example, or the 7def736 example of a kind
            # plan step 8 moved to machine values, where the classes were measured
            class = Octopus._cross_backend_rounding(compile_runtime(Octopus._example_measurement_point(kind)))
            table[kind] = class
            println("    ", rpad(string(kind), 26), mark(class), "  bound=", class.ulp_bound)
            @test class isa Octopus.CrossBackendRounding && !isempty(class.why)
        end
        @test mark(table[:marker]) == "------" && mark(table[:aperture]) == "------"
        @test mark(table[:phase_space_reset]) == "bbbbbb"
        @test mark(table[:drift]) == "u-u-u-" && table[:drift].ulp_bound == 8          # the straight drift writes x, y, z only
        @test mark(table[:quadrupole]) == "uuuuu-" && table[:quadrupole].ulp_bound == 64      # 32 until the 10000-particle point (plan step 6 FX1)
        # The bend's body and the solenoid were 8192 and 4096 for the cancellation
        # class fix batch 3 unit K removed (2026-10-17); the face maps kept theirs
        # (262144 up to 0.1 rad since plan step 6 measured a field-free magnet with faces, the review's lead S1-3;
        # 65536 at the 10000-particle point before; `_rot_xz(e)` and `_wedge(-e, b1)` turning the momentum by an
        # O(sin e) share of ps and back), as did the Lorentz boost (32768): the
        # same class, declared rather than removed, priced for the ledger by the
        # 2026-10-18 audit (F-212/U32-3), until plan step 8 removed both (the faces'
        # composed momentum: the body's bound; the boost's `_boost_h`: 4).
        @test mark(table[:sbend]) == "uuuuu-" && table[:sbend].ulp_bound == 128      # 64 until every turn count up to 3 was measured (plan step 6 FX1)
        @test mark(table[:solenoid]) == "uuuuu-" && table[:solenoid].ulp_bound == 1024       # 128 until the 10000-particle point and its per-step range (plan step 6 FX1)
        @test mark(table[:thin_quadrupole]) == "-b-b--" && mark(table[:thin_dipole]) == "-b-b--"
        @test mark(table[:hkicker]) == "-b-b--" && mark(table[:vkicker]) == "-b-b--" && mark(table[:kicker]) == "-b-b--"
        @test mark(table[:thin_sextupole]) == "-u-u--" && mark(table[:thin_multipole]) == "-u-u--"
        @test mark(table[:thin_rf_cavity]) == "----uu" && mark(table[:thin_crab_cavity]) == "-u-u-u"
        # PTC finite-length registry examples, measured at the same three
        # turns as part (d): the gate records the CPU/CUDA residuals. These
        # pins close the registry coverage tripwire without widening bounds.
        @test mark(table[:corrector]) == "uuuuu-" && table[:corrector].ulp_bound == 64
        @test mark(table[:rf_cavity]) == "u-u-uu" && table[:rf_cavity].ulp_bound == 64
        @test mark(table[:crab_cavity]) == "uuuuuu" && table[:crab_cavity].ulp_bound == 128
        @test mark(table[:thin_accelerating_cavity]) == "-b-buu" && table[:thin_accelerating_cavity].ulp_bound == 128
        @test mark(table[:linear6d]) == "------"                     # the identity example: unit rows return as they came
        @test mark(table[:lumped_radiation]) == "bbbbbb"             # damping only: one multiply per coordinate
        @test mark(table[:thin_strong_beam]) == "uuuu-u" && mark(table[:gaussian_strong_beam]) == "uuuu-u"   # Hirata leaves z
        @test mark(table[:lorentz_boost]) == "uuubuu" && table[:lorentz_boost].ulp_bound == 4         # 32768 until plan step 8's `_boost_h`
        @test mark(table[:rev_lorentz_boost]) == "uuubuu"
        @test mark(table[:crab_dispersion]) == "u----u" && mark(table[:momentum_dispersion]) == "u---u-"
        @test mark(table[:xy_coupling]) == "uuuu--" && mark(table[:chromaticity_kick]) == "uuuuu-"
        @test mark(table[:patch]) == "uuuuu-" && mark(table[:line]) == "uuuuu-"
        @test mark(table[:sextupole]) == "uuuuu-" && table[:sextupole].ulp_bound == 64   # straight magnets, as the quadrupole
        @test mark(table[:octupole]) == "uuuuu-" && table[:octupole].ulp_bound == 64
        @test mark(table[:multipole]) == "uuuuu-" && table[:multipole].ulp_bound == 64
        # the instance decides
        class_of(spec) = Octopus._cross_backend_rounding(compile_runtime(spec))
        @test mark(class_of(ThinQuadrupoleSpec(k1l=0.05, k1sl=0.02))) == "-u-u--"              # normal and skew at one order
        @test mark(class_of(ThinMultipoleSpec(knl=(1.0e-3, 0.05)))) == "-b-b--"                 # dipole plus quadrupole: exact
        @test mark(class_of(DriftSpec(L=0.35))) == "u-u-u-" && class_of(DriftSpec(L=0.35)).ulp_bound == 8
        @test mark(class_of(DriftSpec(L=0.35, h=0.02))) == "uuuuu-" && class_of(DriftSpec(L=0.35, h=0.02)).ulp_bound == 128
        @test class_of(SBendSpec(L=1.1, angle=0.05, k1=0.2, nst=2)).ulp_bound == 128                           # content without faces: the body
        @test mark(class_of(SBendSpec(L=1.1, angle=0.05, e1=0.02))) == "uuuuu-" && class_of(SBendSpec(L=1.1, angle=0.05, e1=0.02)).ulp_bound == 128   # the pole-face maps (8192 until plan step 6 measured e = 0.1; 65536 at the 10000-particle point; 262144 from the field-free magnet's faces, the review's lead S1-3; the body's 128 since plan step 8's composed face momentum)
        @test mark(class_of(ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=PMASS_EV, L=0.5))) == "u-u-uu"
        @test mark(class_of(ThinRFCavitySpec(400.8e6; voltage=0.0, e0=275.0e9, mc2=PMASS_EV))) == "------"
        # A SURVEYED cavity at zero voltage is its slip alone (F-91, fix batch 2026-10-19): z is written by
        # `z + ds_turn g(pz)`, the one thing the dead cavity owes the ring, and nothing else is. The instance decides.
        rf_off(ds; kw...) = Octopus._attach_survey(compile_runtime(ThinRFCavitySpec(400.8e6; voltage=0.0, e0=275.0e9, mc2=PMASS_EV, kw...)), ds)
        @test mark(Octopus._cross_backend_rounding(rf_off(100.0))) == "----u-"
        @test mark(Octopus._cross_backend_rounding(rf_off(0.5; L=0.5))) == "u-u-u-"
        @test mark(class_of(Linear6DSpec(matrix=zpz_map))) == "----u-"                         # one coupled row
        @test mark(class_of(LumpedRadSpec(damping_turns=(1000.0, 1000.0, 500.0), emit=(1.0e-4, 8.0e-5, 1.0e-2) .^ 2))) == "uuuuuu"
        @test mark(class_of(LumpedRadSpec(damping_turns=(1000.0, 1000.0, 500.0), is_damping=false, is_excitation=false))) == "------"
        @test mark(class_of(CrabDispersionSpec(zeta1=0.0))) == "------"
        @test mark(class_of(XYCouplingSpec(r1=0.01, r2=-0.003, r3=0.002, r4=0.004))) == "uuuu--"
        # The thin kind, the Gaussian's stored kernel, keeps its class while its runtime exists (built through the internal builder).
        @test mark(class_of(Octopus._thin_strong_beam_spec(; kbb=1.0e-4, beta=(1.0, 1.0), sigma=(1.0e-3, 1.0e-3), virtual_drift=ChromaticDrift()))) == "uuuuuu"
        @test class_of(Octopus._thin_strong_beam_spec(; kbb=1.0e-4, beta=(1.0, 1.0), sigma=(1.0e-3, 1.0e-3))).ulp_bound == 32         # round (8 until the 10000-particle point)
        @test class_of(Octopus._thin_strong_beam_spec(; kbb=1.0e-8, beta=(0.82, 0.075), sigma=(110.0e-6, 12.0e-6))).ulp_bound == 4096  # elliptic: the Bassetti-Erskine cancellation and the two Faddeeva algorithms (2048 until plan step 6)
        @test mark(class_of(ChromaticityKickSpec(xi=(1.2, -0.8), beta=(0.82, 0.075), zeta=(0.002, -0.001, 0.0, 0.0)))) == "uuuuuu"   # the crab map writes pz
        # the wrappers and lines compose
        # (the frames around an identity that keeps its wrap, the zero-zeta crab dispersion: a misaligned marker is
        # the bare marker since unit U5 of the simplification batch's second session, `_misaligned_identity`)
        zc(; kw...) = CrabDispersionSpec(; zeta1=0.0, kw...)
        @test mark(class_of(zc(x_offset=1.0e-4))) == "------"                                  # a translation passes through
        @test mark(class_of(zc(z_offset=1.0e-3))) == "u-u-u-"                                  # the face drift reads the momenta
        @test mark(class_of(zc(x_pitch=1.0e-3))) == "uuuuu-" && class_of(zc(x_pitch=1.0e-3)).ulp_bound == 2048
        @test all(s -> mark(class_of(s)) == "------" && class_of(s).ulp_bound == 0,
                  (MarkerSpec(x_offset=1.0e-4), MarkerSpec(z_offset=1.0e-3), MarkerSpec(x_pitch=1.0e-3)))   # the identity
        @test mark(class_of(MarkerSpec(ref_tilt=0.01))) == "uuuu--" && class_of(MarkerSpec(ref_tilt=0.01)).ulp_bound == 64
        @test mark(class_of(SBendSpec(L=1.1, angle=0.05, ref_tilt=0.05))) == "uuuuu-" && class_of(SBendSpec(L=1.1, angle=0.05, ref_tilt=0.05)).ulp_bound == 128  # the roll's 64 beside the body's 128
        modulated = ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), phase_noise=(WhiteNoise(1.0e-3; rng_id=Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)),))
        @test compile_runtime(modulated) isa TurnModulated && mark(class_of(modulated)) == "-u-u-u"
        @test mark(class_of(BeamLine("markers", MarkerSpec(), MarkerSpec()))) == "------"
        @test mark(class_of(BeamLine("thin", ThinQuadrupoleSpec(k1l=0.05), HKickerSpec(hkick=1.0e-4)))) == "-b-b--"   # all members bitwise
        @test mark(class_of(BeamLine("rf", ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=PMASS_EV), DriftSpec(L=0.5)))) == "u-u-uu"
        @test mark(class_of(BeamLine("cell", DriftSpec(L=0.5), QuadrupoleSpec(L=0.4, k1=1.7, nst=2); x_offset=1.0e-4))) == "uuuuu-"
        @test mark(Octopus._cross_backend_rounding(map(compile_runtime, (DriftSpec(L=100.0), Linear6DSpec(matrix=zpz_map), ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=PMASS_EV))))) == "u-u-uu"
        @test mark(Octopus._cross_backend_rounding(())) == "------"
    end
    # Every registry kind has a pinned mark above (2026-10-18 audit
    # F-213/U32-11: 28 of 31 were pinned and nothing said so; on CI, where part
    # (d) does not run, an unpinned kind's declaration is checked for existence
    # alone). The pinned set is read off the suite's text (this testset's part (c)), the kinds off
    # the registry.
    pinned_kinds = let text = _suite_text(),
                       part = split(split(text, "@testset \"the declared classes\" begin")[2], "# the instance decides")[1]
        Set(Symbol(m.captures[1]) for m in eachmatch(r"table\[:([a-z_0-9]+)\]", part))
    end
    @testset let unpinned_kinds = sort!(string.(collect(setdiff(Set(kinds), pinned_kinds))))
        @test isempty(unpinned_kinds)
    end

    # (d) THE MEASUREMENT: every kind's class point (its registry example, or the
    # 7def736 example of a kind plan step 8 moved, `_example_measurement_point`) and every row of the regime
    # table `_cross_backend_regime_instances()` (src/contracts/Contracts.jl;
    # the backend-consistency script and the element contract read the same
    # table) tracked on the CPU and on CUDA from the same state -- the
    # measurement point's beam, the first `_CROSS_BACKEND_POINT_PARTICLES`
    # (10000) particles of `_contract_default_initial_rep` in Float64 (plan step
    # 6, FX1, the review's lead R1-11: 400 until then, where a rare particle 1
    # of 10000 was never sampled) -- for its class's `turns` (option
    # 1a), through the one tracking protocol (`_cross_backend_track!`), its
    # class read by the one reader (`_tracked_rounding_class`: the line the task
    # tracks, compiled and survey-bound) and judged by the one rule
    # (`_cross_backend_judgement`) at EVERY turn count up to it
    # (`_cross_backend_measured_turns`; the ulps of a coordinate's scale are
    # not monotone in the turns, and a reader below the point is judged): a
    # bitwise coordinate `===` on every particle, a ulp-class coordinate
    # within the declared bound in ulps of its scale. A ulp-class coordinate that agrees bitwise is not a violation.
    # The beam half of the point (plan step 6, the review's lead S1-5): every
    # count a reader judges by default (`_cross_backend_measured_particles()`)
    # is measured, as the agreement over that many first particles of the
    # point's run, because ulps of a coordinate's scale over a prefix are not
    # bounded by those over the whole beam; that a reader's n-particle run IS
    # that prefix (each particle tracked independently on each backend) is
    # checked on every row, at its class's turns, at the smallest count. The
    # draws of a stochastic row are the element contract's default seed and
    # method, the ones its default readers draw. A row built beyond a guard's
    # last measured range (`_cross_backend_may_be_unmeasured`: an outside edge
    # row, never a registry example or an in-range row; the review's lead
    # S1-2) must be reported NOT JUDGED (outside the measured regime), never
    # passed and never failed; every other row must be measured and judged.
    # The table is printed with each class's turns and regime, so the numbers
    # behind the bounds are in every log.
    fixtures = Octopus._cross_backend_regime_instances()
    if CUDA_TESTS_ACTIVE
        @testset "the declaration against the measurement" begin
            npoint = Octopus._CROSS_BACKEND_POINT_PARTICLES
            counts = Octopus._cross_backend_measured_particles()
            @test last(counts) == npoint
            # The RNG state is part of the point (plan step 7, the owner's answer of 2026-12-07 to plan
            # step 6's question 9b): every run here draws at it and every judgement names it.
            point_rng = Octopus._cross_backend_point_rng()
            default_contract = ElementTrackingBackendConsistencyContract(; line=())
            @test point_rng == (seed=default_contract.seed, method=default_contract.rng_method)
            first_of(rep, n) = Phase6DRep((a[1:n] for a in coordinate_arrays(rep))...)
            # Every turn count up to the class's (`_cross_backend_measured_turns`): the ulps of a
            # coordinate's scale are not monotone in the turns, and a reader is judged at any of them;
            # every count of particles a reader judges at, for the same reason; EACH PRECISION of the
            # point (`_CROSS_BACKEND_POINT_PRECISIONS`; the owner's answer to question 9): the registry
            # examples and the table's rows built in that type, judged against the class's bound in it.
            worst_ulps(class, a) = maximum((getfield(a, k).ulps_of_scale for k in coords if getfield(class, k) === :ulp); init=0.0)
            # A stored kernel (`ElementMeta.stored_kernel_of`, the API cleanup) is no line element: it is
            # measured inside its owner as one slice, bit for bit the kernel (derived from the flag; an owner
            # this measurement does not know fails by name).
            as_line_element(kind, spec) = let owner = Octopus.ELEMENT_META_BY_KIND[kind].stored_kernel_of
                owner === nothing ? spec :
                owner === :gaussian_strong_beam ? GaussianStrongBeamSpec(; thin=spec, ns=1) :
                error("a stored kernel of :$(owner): teach the cross-backend measurement its owner")
            end
            function measure_in(::Type{T}) where {T}
                base = Octopus._contract_default_initial_rep(npoint, T)
                function tracked(element, policy, turns, n=npoint)
                    b = n == npoint ? base : Octopus._contract_default_initial_rep(n, T)
                    rep = policy isa CUDAExecutionPolicy ?
                        Phase6DRep((Octopus.CUDA.CuArray(copy(a)) for a in coordinate_arrays(b))...) :
                        Phase6DRep((copy(a) for a in coordinate_arrays(b))...)
                    set_global_rng!(seed=point_rng.seed, method=point_rng.method)
                    Octopus._cross_backend_track!(rep, element, policy, turns)
                    Octopus.CUDA.synchronize()
                    return Phase6DRep((Array(a) for a in coordinate_arrays(rep))...)
                end
                println("cross-backend measurement in $(T), the first n of $(npoint) particles for n in $(counts), CPU against CUDA ",
                        "at each class's turns (the worst count and turn: measured B or ulps of scale / declared):")
                measured = Any[]                 # (class, agreement) per judged row, for the derived anti-vacuity below
                worst_measured = Dict{String,Tuple{Float64,Int,String}}()   # regime => (worst ulps, bound in T, row), for the x4 rule
                function measure(label, element, row)
                    class = Octopus._tracked_rounding_class(element)
                    runs = Any[]
                    for t in Octopus._cross_backend_measured_turns(element, class)
                        host = tracked(element, cpu, t)
                        device = tracked(element, CUDAExecutionPolicy(), t)
                        for n in counts
                            agreement = Octopus._cross_backend_agreement(first_of(host, n), first_of(device, n))
                            push!(runs, (t=t, n=n, host=host, device=device, agreement=agreement,
                                         judgement=Octopus._cross_backend_judgement(class, agreement; turns=t, beam=first_of(base, n),
                                                                                    rng=point_rng,
                                                                                    label="$(label) at $(t) turn(s), $(n) particles, $(T)")))
                        end
                    end
                    # a reader's own n-particle run is the prefix of the point's run, on each backend
                    last = runs[end]
                    nmin = first(counts)
                    own_host = tracked(element, cpu, last.t, nmin)
                    own_device = tracked(element, CUDAExecutionPolicy(), last.t, nmin)
                    @testset let case = label, precision = T, particles = nmin
                        @test all(isequal(a, b) for (a, b) in zip(coordinate_arrays(own_host), coordinate_arrays(first_of(last.host, nmin))))
                        @test all(isequal(a, b) for (a, b) in zip(coordinate_arrays(own_device), coordinate_arrays(first_of(last.device, nmin))))
                    end
                    w = runs[argmax([worst_ulps(class, r.agreement) for r in runs])]
                    println("    ", rpad(label, 48), Octopus._cross_backend_summary(class, w.agreement), " at t=", w.t, " n=", w.n,
                            all(r -> r.judgement.judged, runs) ? "" : "  NOT JUDGED")
                    if class.measured
                        # judged in this precision: a declaration with no bound in T is NOT JUDGED here and fails
                        @testset let case = label, precision = T, judged = [r.judgement.judged for r in runs],
                                     violations = reduce(vcat, [r.judgement.violations for r in runs])
                            @test all(judged) && isempty(violations)
                        end
                        foreach(r -> push!(measured, (class, r.agreement)), runs)
                        wu = worst_ulps(class, w.agreement)
                        bound = something(Octopus._cross_backend_bound(class, T), -1)
                        (haskey(worst_measured, class.regime) && worst_measured[class.regime][1] >= wu) ||
                            (worst_measured[class.regime] = (wu, bound, label))
                    else
                        @testset let case = label, precision = T, may_be_unmeasured = Octopus._cross_backend_may_be_unmeasured(row),
                                     judged = [r.judgement.judged for r in runs], note = runs[end].judgement.note
                            @test may_be_unmeasured
                            @test !any(judged) && occursin("outside the measured regime", note)
                        end
                    end
                    return last.agreement, last.host, last.device
                end
                for kind in kinds
                    measure(string(kind), Octopus._cross_backend_in_precision(as_line_element(kind, Octopus._example_measurement_point(kind)), T), nothing)
                end
                surveyed = Dict{String,Any}()
                for row in Octopus._cross_backend_regime_instances(T)
                    agreement, host, device = measure(row.label, row.element, row)
                    startswith(row.label, "rf surveyed") && (surveyed[row.label] = (agreement, host, device, row.element))
                end
                # The declaration rule (`CrossBackendRounding`: the measurement x 4, rounded up to a power of
                # two, never lowered) holds of every measured regime's worst row over every count and turn, in
                # each precision against that precision's bound: a bound that holds by its power-of-two margin
                # only (the field-free pole faces, 4.3x and 3.3x the declared measurement until plan step 6's
                # review lead S1-3) fails here by name.
                @testset let precision = T, margin_short = sort!([string(r, ": 4 x ", w, " > ", b, " (", l, ")")
                                                                  for (r, (w, b, l)) in worst_measured if 4 * w > b])
                    @test isempty(margin_short)
                end
                # Anti-vacuity: somewhere in the table the measurement SAW a
                # difference where a class says it may -- counted over every
                # measured ulp-class coordinate of every row, not pinned on one
                # kind's x (2026-10-18 audit F-213/U32-10: `!bend.x.bitwise` was a
                # pin on the device compiler's contraction choice for one kernel)
                # -- and the killing aperture killed something on both sides.
                parted = sum(count(getfield(c, k) === :ulp && !getfield(a, k).bitwise for k in coords)
                             for (c, a) in measured)
                @testset let precision = T, ulp_coordinates_that_parted = parted, rows = length(measured)
                    @test parted > 0
                end
                killed, _, _ = measure("aperture killing (anti-vacuity)",
                                       Octopus._cross_backend_in_precision(ApertureSpec(shape=:ellipse, x_limit=7.0e-5, y_limit=5.6e-5), T), nothing)
                @test killed.x.compared < npoint && killed.x.lost_one_backend == 0
                # The surveyed cavity at ZERO voltage (F-91, fix batch 2026-10-19), whose kick is the slip
                # shift alone: the table's two runtime rows, `_attach_survey(op, 100 m)` at 2.5 GeV where the
                # shift (0.14 C pz) is comparable to z's scale and the class can fail. The anti-vacuity half:
                # z moved from the input on every particle, on both backends.
                @test sort!(collect(keys(surveyed))) == ["rf surveyed, zero voltage, thick", "rf surveyed, zero voltage, thin"]
                for (label, (agreement_off, host_off, device_off, op_off)) in surveyed
                    class_off = Octopus._cross_backend_rounding(op_off)
                    @testset let case = label, precision = T, moved = count(a != b for (a, b) in zip(host_off.z, base.z))
                        @test class_off.z === :ulp && class_off.pz === :untouched
                        @test moved == npoint && all(device_off.z .!= base.z)
                    end
                end
            end
            foreach(measure_in, Octopus._CROSS_BACKEND_POINT_PRECISIONS)
            # R1-1: the contract judges the class of the line it TRACKED for every line form
            # `TrackingTask` accepts, on CPU against CUDA at the class's point (until plan step 6
            # FX1 a single spec or a `Lattice` threw a MethodError after both backends had
            # tracked, and a `BeamLine`'s line-level placement was dropped from the class, so a
            # correct run of pitched markers failed by name).
            # Since fix unit FXB (the review's lead R1-1) a line of several rounding members is judged only
            # where a row measures it: the measured DBA cell as a tuple and as a Lattice is JUDGED; an unmeasured
            # two-member tuple, and R1-1's lens, read NOT JUDGED (outside every measured regime) and the contract
            # keeps its tolerance verdict -- the lens failed `passed` on correct kernels on ab1ae6f.
            dba = only(r for r in Octopus._cross_backend_regime_instances() if r.label == "lattice cell DBA").element
            forms = (("a single spec", DriftSpec(L=0.35), true),
                     ("a measured line as a tuple", dba, true),
                     ("a BeamLine with a line-level pitch", BeamLine("P", MarkerSpec(), MarkerSpec(); x_pitch=1.0e-3), true),
                     ("a measured line as a Lattice", Lattice(BeamLine("L", dba...)), true),
                     ("an unmeasured tuple", (CrabDispersionSpec(zeta1=0.0, x_pitch=1.0e-3), DriftSpec(L=0.35)), false),
                     ("R1-1's lens", (ThinQuadrupoleSpec(k1l=100.0, k1sl=0.1), DriftSpec(L=0.01)), false))
            for (label, line, measured) in forms
                r = validate(ElementTrackingBackendConsistencyContract(; line=line, n_particles=2000, turns=3,
                                                                      backend_a=CPUThreadsBackend, backend_b=CUDABackend))
                @testset let form = label, judged = r.metrics[:rounding_class_judged], summary = r.metrics[:rounding_class_summary]
                    @test r.passed && judged === measured
                    measured || @test occursin("outside the measured regime", r.metrics[:rounding_class_note])
                    @test r.metrics[:rounding_class_regime] == Octopus._tracked_rounding_class(line).regime
                end
            end
            # R1-8: at or below the point the contract judges (its default turns = 1 under a
            # 3-turn class, 2000 particles of 10000); above it (more turns, more particles) the
            # class is not judged, loudly, and never passed as the class.
            below = validate(ElementTrackingBackendConsistencyContract(; line=(QuadrupoleSpec(L=0.4, k1=0.8, nst=2),),
                                                                      backend_a=CPUThreadsBackend, backend_b=CUDABackend))
            @test below.metrics[:rounding_class_judged] === true && below.passed
            # Plan step 7: a half crossing angle of 0.04 rad is JUDGED (NOT JUDGED, beyond the last measured
            # range, until then); a Float32 line from the point's Float32 beam is judged against its Float32
            # bound; a contract at another seed is NOT JUDGED (the RNG state is part of the point).
            boost_04 = validate(ElementTrackingBackendConsistencyContract(; line=(LorentzBoostSpec(0.04),), turns=3,
                                                                         backend_a=CPUThreadsBackend, backend_b=CUDABackend))
            @testset let boost_0_04 = boost_04.metrics[:rounding_class_note]
                @test boost_04.metrics[:rounding_class_judged] === true && boost_04.passed
            end
            quad32 = Octopus._cross_backend_in_precision(QuadrupoleSpec(L=0.4, k1=0.8, nst=2), Float32)
            line32 = validate(ElementTrackingBackendConsistencyContract(; line=(quad32,), turns=3,
                                                                       initial_rep=Octopus._contract_default_initial_rep(2000, Float32),
                                                                       atol=1.0e-6, rtol=1.0e-6,
                                                                       backend_a=CPUThreadsBackend, backend_b=CUDABackend))
            @testset let float32_line = line32.metrics[:rounding_class_note]
                @test line32.metrics[:rounding_class_judged] === true && line32.passed &&
                      occursin("(Float32)", line32.metrics[:rounding_class_summary])
            end
            other_seed = validate(ElementTrackingBackendConsistencyContract(; line=(QuadrupoleSpec(L=0.4, k1=0.8, nst=2),),
                                                                           seed=UInt64(42), backend_a=CPUThreadsBackend, backend_b=CUDABackend))
            @test other_seed.metrics[:rounding_class_judged] === false && occursin("another RNG state", other_seed.message)
            above_turns = validate(ElementTrackingBackendConsistencyContract(; line=(QuadrupoleSpec(L=0.4, k1=0.8, nst=2),), turns=4,
                                                                            backend_a=CPUThreadsBackend, backend_b=CUDABackend))
            @test above_turns.metrics[:rounding_class_judged] === false &&
                  occursin("NOT JUDGED (above the measurement point", above_turns.message)
            above_beam = validate(ElementTrackingBackendConsistencyContract(; line=(QuadrupoleSpec(L=0.4, k1=0.8, nst=2),),
                                                                           n_particles=npoint + 1,
                                                                           backend_a=CPUThreadsBackend, backend_b=CUDABackend))
            @test above_beam.metrics[:rounding_class_judged] === false &&
                  occursin("outside the measurement point's beam", above_beam.message)
        end
    else
        @test_skip "CUDA inactive: the measurement of the declared classes ($(length(kinds)) registry examples and $(length(fixtures)) regime rows) is not exercised"
    end

    # (d') The checker itself, fed known defects on the host (2026-10-18 audit
    # F-212/U32-1: every suite call site asserted `isempty(violations)` and
    # nothing ever showed the classifier firing, so an inverted or vacuous
    # checker would have turned every class measurement green). Synthetic
    # pairs: the agreeing pair that must stay clean, a declared-bitwise
    # coordinate parted by four ulps, a :ulp coordinate within its bound and
    # past it, and a NaN on one side.
    @testset "the checker fires on a known defect" begin
        base6 = Octopus._contract_default_initial_rep(64, Float64)
        copy6() = Phase6DRep((copy(a) for a in coordinate_arrays(base6))...)
        all_bitwise = Octopus._rounding_class(bitwise=coords, turns=1, regime="synthetic",
                                              why="synthetic: every coordinate bitwise")
        x_ulp4 = Octopus._rounding_class(bitwise=(:px, :y, :py, :z, :pz), ulp=(:x,), ulp_bound=4, turns=1,
                                         regime="synthetic", why="synthetic: x within 4 ulps of its scale")
        agree(a, b) = Octopus._cross_backend_agreement(a, b)
        @test isempty(Octopus._cross_backend_violations(all_bitwise, agree(copy6(), copy6()); label="clean"))
        parted = copy6()
        parted.x .= nextfloat.(parted.x, 4)
        v_parted = Octopus._cross_backend_violations(all_bitwise, agree(copy6(), parted); label="parted")
        @test length(v_parted) == 1 && occursin("x is declared :bitwise", v_parted[1])
        @test isempty(Octopus._cross_backend_violations(x_ulp4, agree(copy6(), parted); label="within"))
        far = copy6()
        far.x .+= 8 * eps(maximum(abs, far.x))
        v_far = Octopus._cross_backend_violations(x_ulp4, agree(copy6(), far); label="beyond")
        @test length(v_far) == 1 && occursin("declared :ulp within 4 ulps", v_far[1])
        one_nan = copy6()
        one_nan.y[3] = NaN
        v_nan = Octopus._cross_backend_violations(all_bitwise, agree(copy6(), one_nan); label="nan")
        @test length(v_nan) == 2 && any(s -> occursin("NaN on one backend only", s), v_nan)
    end

    # (e) The pointers are real: the backend-consistency script consults the
    # trait and the checker, and the backends section of current_runtime.md
    # names the trait and the script as the stated list.
    @testset "the stated list is pointed to" begin
        script = read(joinpath(pkgdir(Octopus), "validation", "tracking_backend_consistency.jl"), String)
        @test occursin("_cross_backend_rounding", script) && occursin("_cross_backend_violations", script)
        @test occursin("CrossBackendRounding", script)
        runtime_doc = read(joinpath(pkgdir(Octopus), "docs", "current_runtime.md"), String)
        backends = first(split(runtime_doc, "## Current Counter RNG"))
        @test occursin("## Current Backends", backends)
        @test occursin("_cross_backend_rounding", backends) && occursin("tracking_backend_consistency.jl", backends)
        @test occursin("CrossBackendRounding", backends)
    end
end
@testset "Cross-backend rounding classes state their measurement point, and the regime guards read the instance" begin
    # Plan step 6, unit JC (owner decision 2026-10-24, the quick path: option
    # 1a, every declaration states the turns and the regime it was measured
    # in and is measured there; option 2b, the elliptic kick's two Faddeeva
    # algorithms carry a declared algorithm class). The host-side half of the
    # class machinery, so it runs on CI where the GPU measurement of the class
    # testset above does not: the point is required on every construction,
    # composed by the line rule, counted in the representation's own type,
    # and every regime a method can return has a measured row (the table the
    # class testset, the backend-consistency script and the contract read).
    # Each part was red on the unfixed tree for its own reason
    # (/tmp/claude-octopus-plan6/JC/logs/; the record of plan step 6).
    coords = (:x, :px, :y, :py, :z, :pz)
    mark(class) = join((c === :ulp ? "u" : c === :bitwise ? "b" : "-") for c in (getfield(class, k) for k in coords))
    class_of(spec) = Octopus._cross_backend_rounding(compile_runtime(spec))
    attempt(f) = try
        f()
    catch e
        e
    end
    kinds = sort!(collect(keys(Octopus.ELEMENT_META_BY_KIND)))
    # A registry example as the line element the task tracks (a stored kernel inside its owner, one
    # slice; the class testset's `as_line_element`): the readers read the class of the TASK's line.
    as_line(k) = let spec = Octopus._example_measurement_point(k), owner = Octopus.ELEMENT_META_BY_KIND[k].stored_kernel_of
        owner === nothing ? spec : owner === :gaussian_strong_beam ? GaussianStrongBeamSpec(; thin=spec, ns=1) :
        error("a stored kernel of :$(owner): teach this testset its owner")
    end

    # (a) The point: `turns` (at least 1) and `regime` (non-empty) are fields
    # and required keywords, and the ONE constructor rule runs on every
    # construction, positional ones included.
    @testset "the measurement point is required on every construction" begin
        @test fieldnames(Octopus.CrossBackendRounding) ==
              (:x, :px, :y, :py, :z, :pz, :ulp_bound, :ulp_bound_float32, :turns, :regime, :measured, :why)
        @test attempt(() -> Octopus._rounding_class(untouched=coords, why="w")) isa UndefKeywordError
        @test attempt(() -> Octopus._rounding_class(untouched=coords, turns=3, why="w")) isa UndefKeywordError
        @test_throws ArgumentError Octopus._rounding_class(untouched=coords, turns=0, regime="r", why="w")
        @test_throws ArgumentError Octopus._rounding_class(untouched=coords, turns=3, regime="  ", why="w")
        c = Octopus._rounding_class(untouched=(:x, :y), bitwise=(:z,), ulp=(:px, :py, :pz), ulp_bound=8,
                                    turns=5, regime="a regime", why="w")
        @test c.turns == 5 && c.regime == "a regime" && mark(c) == "-u-ubu"
        # positional constructions run the same rule (no route skips it)
        @test_throws ArgumentError Octopus.CrossBackendRounding(:ulp, :bitwise, :bitwise, :bitwise, :bitwise, :bitwise, 0, 3, "r", "w")
        @test_throws ArgumentError Octopus.CrossBackendRounding(:bitwise, :bitwise, :bitwise, :bitwise, :bitwise, :bitwise, 0, 0, "r", "w")
        @test_throws ArgumentError Octopus.CrossBackendRounding(:sometimes, :bitwise, :bitwise, :bitwise, :bitwise, :bitwise, 0, 3, "r", "w")
        # every registry example and every regime row states its point
        rows = vcat(Any[(string(k), as_line(k)) for k in kinds],
                    Any[(r.label, r.element) for r in Octopus._cross_backend_regime_instances()])
        @testset let unstated = [label for (label, e) in rows
                                 for cl in (Octopus._tracked_rounding_class(e),)
                                 if !(cl.turns >= 1 && !isempty(strip(cl.regime)))]
            @test isempty(unstated)
        end
        # No positional construction outside Track.jl's rules (`_rounding_class`, the line rule and the
        # two wrapper rules), read through the parser over every file of src/.
        sites = String[]
        for (dir, _, files) in walkdir(joinpath(pkgdir(Octopus), "src")), f in files
            endswith(f, ".jl") || continue
            path = joinpath(dir, f)
            function walk(ex)
                ex isa Expr || return
                ex.head === :call && ex.args[1] === :CrossBackendRounding && push!(sites, relpath(path, pkgdir(Octopus)))
                foreach(walk, ex.args)
            end
            walk(Meta.parseall(read(path, String); filename=path))
        end
        @test !isempty(sites) && all(==(joinpath("src", "track", "Track.jl")), sites)
    end

    # (b) Composition: a line's turns is the smallest of its members', its
    # regime names theirs; a written frame follows the LINE rule (F-105: a
    # pitched or rolled frame around a damping-only radiation element kept
    # `:bitwise` on the coordinates it did not write).
    @testset "composition carries the point, and a written frame follows the line rule" begin
        inner = Octopus._rounding_class(bitwise=coords, turns=7, regime="inner regime", why="w")
        framed = Octopus._rounding_written_over(inner, (:x, :px, :y, :py), 32, "w"; turns=3, regime="frame regime")
        @test mark(framed) == "uuuuuu" && framed.turns == 3 && framed.ulp_bound == 32
        @test occursin("inner regime", framed.regime) && occursin("frame regime", framed.regime)
        @test Octopus._rounding_through(inner, "x").turns == 7 && Octopus._rounding_through(inner, "x").regime == "inner regime"
        untouched_inner = Octopus._rounding_class(untouched=coords, turns=3, regime="r", why="w")
        @test mark(Octopus._rounding_written_over(untouched_inner, (:x, :y, :z), 8, "w"; turns=3, regime="f")) == "u-u-u-"
        @test mark(class_of(LumpedRadSpec(damping_turns=(1000.0, 1000.0, 500.0), ref_tilt=0.01))) == "uuuuuu"   # F-105: z, pz were :bitwise
        @test mark(class_of(LumpedRadSpec(damping_turns=(1000.0, 1000.0, 500.0), x_pitch=1.0e-3))) == "uuuuuu"  # F-105: pz was :bitwise
        struct_line =Octopus._cross_backend_rounding((compile_runtime(CrabDispersionSpec(zeta1=0.0, x_pitch=1.0e-3)), compile_runtime(DriftSpec(L=0.35))))
        @test struct_line.turns == min(class_of(CrabDispersionSpec(zeta1=0.0, x_pitch=1.0e-3)).turns, class_of(DriftSpec(L=0.35)).turns)
        @test occursin(class_of(DriftSpec(L=0.35)).regime, struct_line.regime)
        # Fix unit FXB (the review's lead R1-1): no bound composes over SEVERAL rounding members -- a thin
        # lens of k1l = 100 imaging x onto px, then a 1 cm drift, measured x 512 ulps of its scale against
        # plan step 7's summed 24 (and the largest member's 16 before it) -- so such a line is UNMEASURED,
        # NOT JUDGED, unless a row of the regime table measures it (`line_bound`, `_measured_lines`). Red on
        # ab1ae6f, where the line was measured with the sum and the contract failed on correct kernels.
        lens = (ThinQuadrupoleSpec(k1l=100.0, k1sl=0.1), DriftSpec(L=0.01))
        @testset let r1_1_line = Octopus._tracked_rounding_class(lens).regime
            @test !Octopus._tracked_rounding_class(lens).measured
            @test occursin("no table row measures", r1_1_line)
        end
        @test !Octopus._tracked_rounding_class((DriftSpec(L=0.35), QuadrupoleSpec(L=0.4, k1=0.8, nst=2))).measured
        # Fix unit FXE (the review's lead R1-7), red on e8f386a: ONE rounding member among bitwise ones derives no
        # bound either -- an exact lens can bring the rounding lens's large px back to its small scale (px 512 to
        # 768 ulps against the rounding member's 16, both precisions) -- so every line of more than one member that
        # is not all bitwise is measured only through a row; a line of bitwise members keeps its class
        r1_7 = (ThinQuadrupoleSpec(k1l=-100.0, k1sl=0.1), ThinQuadrupoleSpec(k1l=100.0))
        @testset let r1_7_line = Octopus._tracked_rounding_class(r1_7).regime
            @test !Octopus._tracked_rounding_class(r1_7).measured
            @test !Octopus._tracked_rounding_class((ThinQuadrupoleSpec(k1l=0.05), DriftSpec(L=0.35))).measured
        end
        @test Octopus._tracked_rounding_class((ThinQuadrupoleSpec(k1l=0.05), HKickerSpec(hkick=1.0e-4))).measured   # all bitwise
        # Fix unit FXE (the review's lead R1-8), red on e8f386a: a translation is a regime with an edge on the
        # offset (`_ROUNDING_EDGE_TRANSLATION`), and a wrapped row's line is keyed WITH its frame, so the bare
        # inner line, or the same line at another offset, is not the row's line
        edge_t = Octopus._ROUNDING_EDGE_TRANSLATION
        @test class_of(SextupoleSpec(L=0.25, k2=6.0, nst=2, x_offset=edge_t)).measured
        # ... in two measured ranges (the coordinator's follow-up): up to 1e-4 m the inner class, up to 1e-2 m the
        # second range's own bound (`_TRANSLATION_FAR_BOUND`, measured on R1-8's two counterexamples and the other
        # translated kinds), beyond 1e-2 m unmeasured
        far = class_of(SextupoleSpec(L=0.25, k2=6.0, nst=2, x_offset=1.0e-2))
        @testset let r1_8_sextupole = far.regime
            @test far.measured && far.ulp_bound >= 4 * 128 && occursin("above 0.0001 and up to 0.01 m", far.regime)
            @test class_of(OctupoleSpec(L=0.15, k3=80.0, nst=2, x_offset=1.0e-2, y_offset=1.0e-2)).ulp_bound >= 4 * 256
            @test !class_of(SextupoleSpec(L=0.25, k2=6.0, nst=2, x_offset=1.1e-2)).measured
            @test class_of(SextupoleSpec(L=1.0, k2=6.0, nst=2, x_pitch=1.0e-2)).measured           # 10 mrad on 1 m: 5 mm
        end
        # ... on EVERY frame that carries an offset (the coordinator's follow-up; red on e8f386a, where a pitched
        # frame's offset was not read): a pitched sextupole at x_offset 1 cm is unmeasured, one whose frame
        # displaces the beam by 6.25e-5 m (0.5 mrad on 0.25 m) is measured
        @testset let pitched_offset = class_of(SextupoleSpec(L=0.25, k2=6.0, nst=2, x_pitch=1.0e-3, x_offset=1.0e-2)).regime
            @test !class_of(SextupoleSpec(L=0.25, k2=6.0, nst=2, x_pitch=1.0e-3, x_offset=1.0e-2)).measured
            @test class_of(SextupoleSpec(L=0.25, k2=6.0, nst=2, x_pitch=5.0e-4)).measured
        end
        inner_line = (DriftSpec(L=0.5), QuadrupoleSpec(L=0.4, k1=1.7, nst=2))
        @test Octopus._tracked_rounding_class(BeamLine("G", inner_line...; x_offset=1.0e-4)).measured          # the row
        @test !Octopus._tracked_rounding_class(inner_line).measured                                            # bare
        @test !Octopus._tracked_rounding_class(BeamLine("G", inner_line...; x_offset=5.0e-5)).measured         # another offset
        # a line a row measures takes that row's bounds, in each precision, whatever form holds it
        row = only(r for r in Octopus._cross_backend_regime_instances() if r.label == "lattice cell DBA")
        for form in (row.element, map(compile_runtime, row.element), BeamLine("DBA", row.element...))
            cl = Octopus._tracked_rounding_class(form)
            @test cl.measured && (cl.ulp_bound, cl.ulp_bound_float32) == row.line_bound &&
                  occursin("the measured line \"lattice cell DBA\"", cl.regime)
        end
        # the lines readers judged before fix unit FXB are measured rows, so they stay JUDGED (the coordinator's
        # ruling): test/suite/cuda.jl's two sub-lines and its two-beam attribution line, compiled (as cuda.jl tracks
        # them) and as specs, and the backend-consistency script's composed line, as its task holds it after tracking
        for w in (:round_between_drifts, :elliptic_between_drifts, :two_beams)
            spec = Octopus._cross_backend_strong_beam_line(w)
            @testset let reader_line = w
                @test Octopus._tracked_rounding_class(spec).measured && Octopus._tracked_rounding_class(compile_runtime(spec)).measured
            end
        end
        composed = TrackingTask(Octopus._cross_backend_composed_line(Float64))
        execute!(composed, Octopus._contract_default_initial_rep(16, Float64); turns=2)
        @test Octopus._tracked_rounding_class(composed).measured                       # keyed without the task's state
        @test !Octopus._tracked_rounding_class(Octopus._cross_backend_composed_line(Float64; table_turns=17)).measured
        # the row discipline (the review's lead R1-1): every measured line's row measures one, and the regression
        # row reads unmeasured by its tag only
        @test all(r -> r.line_bound === nothing || r.line_bound === :not_measured ||
                       (r.line_bound isa Tuple && length(r.line_bound) == 2 && all(>=(4), r.line_bound)),
                  Octopus._cross_backend_regime_instances())
        regression_lines = [r for r in Octopus._cross_backend_regime_instances() if r.line_bound === :not_measured]
        @test length(regression_lines) == 2 && all(Octopus._cross_backend_may_be_unmeasured, regression_lines)   # R1-1, R1-7
    end

    # (c) F-103: ulps of scale in the representation's own type, and NaN
    # payloads are agreement.
    @testset "ulps in the representation's own type; NaN payloads do not part" begin
        a32 = Phase6DRep((Float32[1.0f-3, -2.0f-3, 5.0f-4] for _ in 1:6)...)
        b32 = Phase6DRep((nextfloat.(Float32[1.0f-3, -2.0f-3, 5.0f-4]) for _ in 1:6)...)
        g = Octopus._cross_backend_agreement(a32, b32)
        @test 0.0 < g.x.ulps_of_scale <= 1.0                     # one Float32 ulp: was 5.4e8 Float64 ulps
        nan_a = Phase6DRep([1.0, NaN], [1.0, NaN], [1.0, NaN], [1.0, NaN], [1.0, NaN], [1.0, NaN])
        payload = reinterpret(Float64, 0x7ff8000000000001)
        nan_b = Phase6DRep([1.0, payload], [1.0, payload], [1.0, payload], [1.0, payload], [1.0, payload], [1.0, payload])
        h = Octopus._cross_backend_agreement(nan_a, nan_b)
        @test h.x.bitwise && h.x.lost_one_backend == 0
        @test isempty(Octopus._cross_backend_violations(Octopus._rounding_class(untouched=coords, turns=1, regime="r", why="w"), h))
    end

    # (d) The regime guards (F-162, F-118, the radiation element's coupled
    # dispersive class): an instance outside the regime its kind's base
    # declaration was measured in is answered with the declaration measured
    # for its own regime.
    @testset "the regime guards read the instance" begin
        registry_sbend = class_of(Octopus._example_measurement_point(:sbend))
        quarter = class_of(SBendSpec(L=1.0, h=2.5, b0=2.5))                    # 2.5 rad in one step
        @test quarter.ulp_bound > registry_sbend.ulp_bound && quarter.regime != registry_sbend.regime
        face = class_of(QuadrupoleSpec(L=0.3, k1=1.2, e1=0.1))                 # straight, a pole face, no dipole
        # a face is a regime of its own; since plan step 8 (the faces' composed momentum, a few ulps of scale)
        # its bound is the body's, a straight quadrupole's 64 here (262144 until then)
        @test face.regime != class_of(Octopus._example_measurement_point(:quadrupole)).regime
        @test face.ulp_bound == class_of(Octopus._example_measurement_point(:quadrupole)).ulp_bound
        # R1-4 (plan step 6 FX1): a dipole component does not remove the faces' cancellation (one of
        # 1e-9 measured 5304 ulps), so every magnet with a pole face takes the face class
        @test class_of(QuadrupoleSpec(L=0.3, k1=1.2, kn=(0.1,), e1=0.1)).ulp_bound == face.ulp_bound
        @test class_of(QuadrupoleSpec(L=0.3, k1=1.2, kn=(1.0e-9,), e1=0.1)).ulp_bound == face.ulp_bound
        rad_maps = LumpedRadSpec(; damping_turns=(10.0, 20.0, 30.0), beta=(0.7, 0.9, 1.1), alpha=(0.2, -0.1, 0.05),
                                 zeta=(0.01, -0.02, 0.03, -0.04), eta=(0.05, -0.06, 0.07, -0.08),
                                 R=(0.01, 0.02, -0.015, 0.005), is_excitation=false)
        @test mark(class_of(rad_maps)) == "uuuuuu" && class_of(rad_maps).ulp_bound >= 128   # measured py 78 at 3 turns; was 8
        thin(; kw...) = GaussianStrongBeamSpec(; thin=Octopus._thin_strong_beam_spec(; kw...), ns=1)
        round_class = class_of(thin(kbb=1.0e-4, beta=(1.0, 1.0), sigma=(1.0e-3, 1.0e-3)))
        elliptic_class = class_of(thin(kbb=1.0e-8, beta=(0.82, 0.075), sigma=(110.0e-6, 12.0e-6)))
        @test round_class.ulp_bound == 32 && elliptic_class.ulp_bound > round_class.ulp_bound
        # Plan step 7 (the owner's answer of 2026-12-07 to plan step 6's question 7, JC's Q2), red on e3eb90d:
        # a nearly round beam has a regime of its own, guarded on the kernel's own roundness
        # `eta = hypot(a - d, 2b)/(a + d)` at every collision point it evaluates on the point's beam, its
        # edge `_ROUNDING_EDGE_NEAR_ROUND_ETA`; the bound 8192 is the measured 1204 (the table's eta 5e-4
        # row; 1070 at 100.2 by 100 um on e3eb90d) times four rounded up, beyond the elliptic class's 4096.
        near(eta; kw...) = thin(kbb=1.0e-8, beta=(1.0, 1.0), sigma=(100.0e-6 * sqrt((1 + eta) / (1 - eta)), 100.0e-6), kw...)
        near_class = class_of(near(0.002))
        edge = Octopus._ROUNDING_EDGE_NEAR_ROUND_ETA
        @test near_class.ulp_bound == 8192 && near_class.regime != elliptic_class.regime && near_class.measured
        # The near-round regime refines the elliptic one (its guard reads the SMALLEST eta) and never judges
        # tighter than it, in either precision (fix unit FXB, the review's lead R1-4; red on ab1ae6f: Float32 32 < 64)
        @testset let near_bounds = (near_class.ulp_bound, near_class.ulp_bound_float32),
                     elliptic_bounds = (elliptic_class.ulp_bound, elliptic_class.ulp_bound_float32)
            @test all(near_bounds .>= elliptic_bounds)
        end
        @test class_of(near(edge * (1 - 1.0e-9))).regime == near_class.regime                    # at the edge: near round
        @test class_of(near(edge * (1 + 1.0e-6))).regime == elliptic_class.regime                # just beyond: elliptic
        @test class_of(near(3.0e-4)).regime == near_class.regime                                 # the series blend
        min_eta(spec) = let op = compile_runtime(spec)
            Octopus._strong_beam_min_eta(op.thin.moments, op.thin.zo, op.slice_center)
        end
        @test isapprox(min_eta(near(0.002)), 0.002; rtol=1.0e-9)                                  # eta is S-invariant at beta (1, 1)
        @test 0.975 < min_eta(thin(kbb=1.0e-8, beta=(0.82, 0.075), sigma=(110.0e-6, 12.0e-6))) < 0.977   # 0.9761: far from round at every S
        @test min_eta(thin(kbb=1.0e-8, beta=(1.0, 1.0), alpha=(0.5, 0.0), sigma=(1.0e-4, 1.0e-4))) < 1.0e-12   # round at S = 0
        cov = transverse_covariance(; beta=(1.0, 1.0), sigma=(1.0e-4, 1.0e-4))
        cov[1, 4] = cov[4, 1] = 0.3 * sqrt(cov[1, 1] * cov[4, 4])
        for (label, spec) in (("alpha asymmetric", thin(kbb=1.0e-8, beta=(1.0, 1.0), alpha=(0.5, 0.0), sigma=(1.0e-4, 1.0e-4))),
                              ("beta asymmetric", thin(kbb=1.0e-8, beta=(1.0, 0.1), sigma=(1.0e-4, 1.0e-4))),
                              ("x-py coupled", thin(kbb=1.0e-8, covariance=cov)))
            # F-118: round at the IP, not at the collision point -- never the round class; since plan step 7
            # the near-round class, the kernel's roundness eta reaching 0 at the IP (`_strong_beam_min_eta`)
            @testset let case = label, cl = class_of(spec)
                @test cl.ulp_bound == near_class.ulp_bound > elliptic_class.ulp_bound && cl.regime == near_class.regime
            end
        end
    end

    # (e) F-101, option 2b: the elliptic kick's Faddeeva algorithms measured
    # APART from the rounding: both routes evaluated on the host on the same
    # arguments (the fixture beam's x, y at the elliptic fixture's sigmas), so
    # the difference is the algorithms' alone. Until unit U3 of the rounding
    # simplification batch's second session (2026-12-11) the host evaluated
    # `erfcx` and the device the N = 32 Weideman form, 599.5 and 209.9 ulps of
    # the kick's scale apart (6 of 400 kicks equal); since then both evaluate
    # `faddeeva_w_upper_reim`, so the two routes agree to the bit and the class
    # (which unit U1 removes) covers the arithmetic alone.
    @testset "the elliptic kick's algorithm class, measured on the host" begin
        base = Octopus._contract_default_initial_rep(400, Float64)
        sig1, sig2 = 110.0e-6, 12.0e-6
        host = [Octopus._elliptic_gaussian_kick_principal(sig1, sig2, x, y) for (x, y) in zip(base.x, base.y)]
        device_form = [Octopus._cuda_elliptic_gaussian_kick_principal(sig1, sig2, x, y) for (x, y) in zip(base.x, base.y)]
        ulps(a, b) = maximum(abs.(a .- b)) / eps(maximum(max.(abs.(a), abs.(b))))
        kx = ulps(first.(host), first.(device_form))
        ky = ulps(last.(host), last.(device_form))
        cl = class_of(GaussianStrongBeamSpec(; thin=Octopus._thin_strong_beam_spec(; kbb=1.0e-8, beta=(0.82, 0.075), sigma=(sig1, sig2)), ns=1))
        @testset let kx = kx, ky = ky, bound = cl.ulp_bound
            @test max(kx, ky) == 0                                                # one algorithm: no difference on the host
        end
        @test occursin("one algorithm", cl.why) && occursin("faddeeva_w_upper_reim", cl.why)
    end

    # (f) Every regime a method can return has a measured row. The regimes
    # are read from the source through the parser (every string literal of a
    # `regime=` keyword of `_rounding_class` and `_rounding_written_over` in
    # src/elements/), the rows are the registry examples and
    # `_cross_backend_regime_instances()`, and each literal must occur in the
    # regime of at least one row's class. Shown red on a synthetic omission.
    @testset "every regime has a measured row (derived from the source)" begin
        literals = Dict{String,String}()          # regime literal => file
        bad = String[]
        for f in readdir(joinpath(pkgdir(Octopus), "src", "elements"); join=true)
            endswith(f, ".jl") || continue
            function strings!(out, ex)
                if ex isa String
                    push!(out, ex)
                elseif ex isa Expr && ex.head === :if
                    foreach(e -> strings!(out, e), ex.args[2:end])
                else
                    push!(bad, "$(basename(f)): regime=$(ex)")
                end
                return out
            end
            function walk(ex)
                ex isa Expr || return
                if ex.head === :call && ex.args[1] in (:_rounding_class, :_rounding_written_over)
                    kws = Any[]
                    for a in ex.args[2:end]
                        a isa Expr && a.head === :parameters && append!(kws, a.args)
                        a isa Expr && a.head === :kw && push!(kws, a)
                    end
                    for kw in kws
                        kw isa Expr && kw.head === :kw && kw.args[1] === :regime || continue
                        for s in strings!(String[], kw.args[2])
                            literals[s] = basename(f)
                        end
                    end
                end
                foreach(walk, ex.args)
            end
            walk(Meta.parseall(read(f, String); filename=f))
        end
        @test isempty(bad)                        # a regime is a literal (or a ternary of literals) the parser can read
        @test length(literals) >= 40
        regimes_of(rows) = String[Octopus._tracked_rounding_class(e).regime for e in rows]
        rows = vcat(Any[as_line(k) for k in kinds],
                    Any[r.element for r in Octopus._cross_backend_regime_instances()])
        measured = regimes_of(rows)
        unmeasured(m) = sort!([s for s in keys(literals) if !any(r -> occursin(s, r), m)])
        @testset let regimes_without_a_row = unmeasured(measured)
            @test isempty(regimes_without_a_row)
        end
        # synthetic omission: drop the rows that reach the bend's quarter-turn regime and the tripwire names it
        quarter = Octopus._cross_backend_rounding(compile_runtime(SBendSpec(L=1.0, h=2.5, b0=2.5))).regime
        thinned = [e for e in rows if Octopus._tracked_rounding_class(e).regime != quarter]
        @test length(thinned) < length(rows) && quarter in unmeasured(regimes_of(thinned))
    end

    # (g) Plan step 6, unit FX1 (the review's leads R1-3, R1-4, R1-5): every
    # range a regime states is read by its guard with the quantity the kernel
    # itself uses, and beyond the last measured range the class is UNMEASURED.
    # Red on d50fb93 for each lead's reason: the quarter-turn guard read the
    # whole body's `h L` (0.75 rad per step classed as a quarter turn, 1.5705 rad
    # classed base where it measured 3806 ulps against 64); a pitch of 10 mrad,
    # a boost of 0.1 rad, faces of 0.7 rad, a patch angle of 0.5 rad got the
    # small regime's class (measured 3584, 19926, 28039, 39 ulps against 1024,
    # 16384, 16384, 8).
    @testset "every range a regime states is guarded on the kernel's quantity" begin
        base_bend = class_of(Octopus._example_measurement_point(:sbend))
        @test class_of(SBendSpec(L=1.0, h=1.5705, b0=1.5705)).ulp_bound > base_bend.ulp_bound     # R1-3: the per-particle branch near pi/2
        @test class_of(SBendSpec(L=1.0, h=3.0, b0=3.0, k1=0.1, nst=2)).regime != class_of(SBendSpec(L=1.0, h=2.5, b0=2.5)).regime   # R1-3: 0.75 rad per body step is no quarter turn
        @test class_of(SBendSpec(L=1.0, h=3.0, b0=3.0, k1=0.1, nst=2)).ulp_bound < class_of(SBendSpec(L=1.0, h=2.5, b0=2.5)).ulp_bound
        @test class_of(CrabDispersionSpec(zeta1=0.0, y_pitch=1.0e-2)).ulp_bound > class_of(CrabDispersionSpec(zeta1=0.0, y_pitch=1.0e-3)).ulp_bound
        @test class_of(LorentzBoostSpec(0.1)).regime != class_of(LorentzBoostSpec(0.03)).regime
        @test class_of(RevLorentzBoostSpec(0.1)).regime != class_of(RevLorentzBoostSpec(0.03)).regime
        # Plan step 7 (the owner's answer of 2026-12-07 to plan step 6's question 7), red on e3eb90d: the half
        # crossing angle is measured to 0.05 rad (SuperKEKB's 41.5 mrad), a second range above 0.03 rad
        # (65536: 9863.25 ulps of px's scale at 0.05 rad times four, rounded up; 8 since plan step 8's
        # `_boost_h`, 2 ulps measured, the forward boost's first range 4 from 1), unmeasured beyond 0.05
        @testset let boost_at_0_04_measured = [class_of(B(a)).measured for B in (LorentzBoostSpec, RevLorentzBoostSpec) for a in (0.04, 0.0415, 0.05)]
            @test all(boost_at_0_04_measured)
        end
        @test class_of(LorentzBoostSpec(0.04)).ulp_bound == 8 && class_of(LorentzBoostSpec(0.03)).ulp_bound == 4
        @test class_of(LorentzBoostSpec(0.04)).regime != class_of(LorentzBoostSpec(0.03)).regime
        @test !class_of(LorentzBoostSpec(0.06)).measured && !class_of(RevLorentzBoostSpec(0.06)).measured
        @test class_of(SBendSpec(L=1.1, angle=0.198, e1=0.7, e2=0.7)).regime != class_of(SBendSpec(L=1.1, angle=0.198, e1=0.1, e2=0.1)).regime
        @test class_of(PatchSpec(angle_x=0.5)).regime != class_of(PatchSpec(angle_x=1.0e-2)).regime
        @test class_of(XYCouplingSpec(r1=0.9)).regime != class_of(XYCouplingSpec(r1=0.01)).regime
        @test class_of(SolenoidSpec(L=2.0, ks=4.0)).regime != class_of(SolenoidSpec(L=2.0, ks=0.35)).regime
        @test class_of(ThinCrabCavitySpec(; frequency=1.0e8, strengthX=ntuple(_ -> 1.0, 9))).regime !=
              class_of(ThinCrabCavitySpec(; frequency=1.0e8, strengthX=(1.0, 0.5))).regime
        beyond = (CrabDispersionSpec(zeta1=0.0, y_pitch=0.1), LorentzBoostSpec(0.1), RevLorentzBoostSpec(0.1), SBendSpec(L=1.1, angle=0.198, e1=0.7, e2=0.7),
                  SBendSpec(L=1.0, h=3.5, b0=3.5), SBendSpec(L=1.0, h=2.5, b0=2.5, e1=0.05), PatchSpec(angle_x=0.5), PatchSpec(dz=2.0),
                  XYCouplingSpec(r1=0.9), SolenoidSpec(L=2.0, ks=4.0), ThinCrabCavitySpec(; frequency=1.0e8, strengthX=ntuple(_ -> 1.0, 9)),
                  ThinCrabCavitySpec(; frequency=1.0e8, strengthX=(150.0,)))
        @testset let measured_beyond_the_last_range = [string(Octopus.kind(spec)) for spec in beyond if class_of(spec).measured]
            @test isempty(measured_beyond_the_last_range)
        end
        # an unmeasured member makes the line and the frame unmeasured
        @test !Octopus._cross_backend_rounding((compile_runtime(MarkerSpec()), compile_runtime(LorentzBoostSpec(0.1)))).measured
        @test !class_of(QuadrupoleSpec(L=0.4, k1=0.8, nst=2, y_pitch=0.1)).measured
        @test !class_of(LorentzBoostSpec(0.1; x_offset=1.0e-4)).measured
    end

    # (h) Every regime edge has a measured row on each side, derived from the
    # source: the `_ROUNDING_EDGE_*` constants of src/elements/ (read through
    # the parser) each have a table row tagged `(name, :inside)` and one tagged
    # `(name, :outside)`, on two different regimes, the inside one measured; and
    # every regime literal stating a range ("up to") is the regime of some
    # inside row, so no range is left unguarded. Shown red on a synthetic
    # omission (one edge's outside row dropped).
    @testset "every regime edge has a measured row on each side (derived from the source)" begin
        edges = Set{Symbol}()
        up_to = Set{String}()
        for f in readdir(joinpath(pkgdir(Octopus), "src", "elements"); join=true)
            endswith(f, ".jl") || continue
            function walk(ex)
                ex isa Expr || return
                if ex.head === :const && ex.args[1] isa Expr && ex.args[1].head === :(=) &&
                   ex.args[1].args[1] isa Symbol && startswith(string(ex.args[1].args[1]), "_ROUNDING_EDGE_")
                    push!(edges, ex.args[1].args[1])
                end
                if ex.head === :kw && ex.args[1] === :regime
                    lits = ex.args[2] isa String ? [ex.args[2]] :
                           ex.args[2] isa Expr && ex.args[2].head === :if ? [a for a in ex.args[2].args[2:end] if a isa String] : String[]
                    foreach(l -> occursin("up to", l) && push!(up_to, l), lits)
                end
                foreach(walk, ex.args)
            end
            walk(Meta.parseall(read(f, String); filename=f))
        end
        @test length(edges) >= 12 && length(up_to) >= 9
        rows = Octopus._cross_backend_regime_instances()
        missing_sides(rows) = sort!([string(e, " ", side) for e in edges for side in (:inside, :outside)
                                     if !any(r -> r.edge == (e, side), rows)])
        @testset let edge_sides_without_a_row = missing_sides(rows)
            @test isempty(edge_sides_without_a_row)
        end
        for e in sort!(collect(edges))
            inside = [Octopus._tracked_rounding_class(r.element) for r in rows if r.edge == (e, :inside)]
            outside = [Octopus._tracked_rounding_class(r.element) for r in rows if r.edge == (e, :outside)]
            @testset let edge = e, inside_regimes = unique(c.regime for c in inside), outside_regimes = unique(c.regime for c in outside)
                @test all(c -> c.measured, inside)
                @test isempty(intersect(inside_regimes, outside_regimes))
            end
        end
        inside_regimes = [Octopus._tracked_rounding_class(r.element).regime for r in rows if r.edge !== nothing && r.edge[2] === :inside]
        @testset let ranges_without_an_edge_row = sort!([l for l in up_to if !any(r -> occursin(l, r), inside_regimes)])
            @test isempty(ranges_without_an_edge_row)
        end
        # synthetic omission: the pitch's last edge loses its outside row, and the tripwire names it
        @test missing_sides([r for r in rows if r.edge != (:_ROUNDING_EDGE_PITCH_MAX, :outside)]) == ["_ROUNDING_EDGE_PITCH_MAX outside"]
    end

    # (i) The one rule every reader judges by (`_cross_backend_judgement`; the
    # review's leads R1-8, R1-11 and S1-5) and the one reader of the class
    # (`_tracked_rounding_class`; R1-1, R1-2), on the host: judged at or below
    # the point's turns on the first n particles of the point's beam for n one
    # of the MEASURED counts (`_cross_backend_measured_particles`), never above
    # the turns, never at another count (red on 167bc6d: 1, 64, 512, 4096 and
    # 9999 particles were judged, as "a subset" of the measured 10000, though
    # ulps of scale over a prefix are not bounded by those over the beam),
    # never for another beam or an unmeasured class; the class read from the
    # line the task tracks, whatever form the line takes.
    @testset "a class is judged at or below its point, read from the line the task tracks" begin
        npoint = Octopus._CROSS_BACKEND_POINT_PARTICLES
        @test npoint == 10_000
        counts = Octopus._cross_backend_measured_particles()
        m = first(counts)
        beam(n) = Octopus._contract_default_initial_rep(n, Float64)
        cl = Octopus._rounding_class(untouched=coords, turns=3, regime="r", why="w")
        um = Octopus._rounding_class(untouched=coords, turns=3, regime="r", measured=false, why="w")
        clean = Octopus._cross_backend_agreement(beam(m), beam(m))
        point_rng = Octopus._cross_backend_point_rng()
        judge(turns, b; c=cl, a=clean, rng=point_rng) = Octopus._cross_backend_judgement(c, a; turns=turns, beam=b, rng=rng)
        @test judge(3, beam(m)).judged && judge(1, beam(m)).judged               # at and below the turns
        @test !judge(4, beam(m)).judged && occursin("above the measurement point", judge(4, beam(m)).note)
        @test all(n -> judge(3, beam(n)).judged, counts)                          # at every measured count
        @testset let judged_at_unmeasured_counts = [n for n in (1, 64, 512, 4096, npoint - 1, npoint + 1) if judge(3, beam(n)).judged]
            @test isempty(judged_at_unmeasured_counts)                            # and at no other (S1-5)
        end
        @test occursin("outside the measurement point's beam", judge(3, beam(npoint + 1)).note) &&
              occursin("for n in $(counts)", judge(3, beam(512)).note) && occursin("NOT JUDGED", judge(3, beam(512)).note)
        # Plan step 7 (the owner's answers of 2026-12-07 to plan step 6's questions 9 and 9b), red on e3eb90d:
        # the PRECISION is part of the point -- the point's beam in Float32 is judged against the class's own
        # Float32 bound, a reading beyond it a judged violation, NOT JUDGED where no Float32 bound is declared
        # and for a Float32 beam that is not the point's -- and so is the RNG STATE: a reader drawing at
        # another seed or method is NOT JUDGED.
        beam32(n) = Octopus._contract_default_initial_rep(n, Float32)
        cl32 = Octopus._rounding_class(bitwise=(:px, :y, :py, :z, :pz), ulp=(:x,), ulp_bound=4, ulp_bound_float32=4,
                                       turns=3, regime="r", why="w")
        clean32 = Octopus._cross_backend_agreement(beam32(m), beam32(m))
        @test judge(3, beam32(m); c=cl32, a=clean32).judged && isempty(judge(3, beam32(m); c=cl32, a=clean32).violations)
        @test all(n -> judge(3, beam32(n); c=cl32, a=Octopus._cross_backend_agreement(beam32(n), beam32(n))).judged, counts)
        far32 = beam32(m)
        far32.x .+= 8 * eps(maximum(abs, far32.x))                                  # 8 Float32 ulps of x's scale
        beyond32 = judge(3, beam32(m); c=cl32, a=Octopus._cross_backend_agreement(beam32(m), far32))
        @testset let float32_beyond_its_bound = beyond32.note
            @test beyond32.judged && length(beyond32.violations) == 1 &&
                  occursin("declared :ulp within 4 ulps of its scale (Float32)", only(beyond32.violations))
        end
        no32 = judge(3, beam32(m); c=Octopus._rounding_class(bitwise=(:px, :y, :py, :z, :pz), ulp=(:x,), ulp_bound=4,
                                                             turns=3, regime="r", why="w"), a=clean32)
        @test !no32.judged && occursin("a precision the class was not measured in", no32.note)
        @test !judge(3, Phase6DRep((Float32.(a) for a in coordinate_arrays(beam(m)))...); c=cl32, a=clean32).judged   # not the point's Float32 beam
        @test !judge(3, Phase6DRep((Float16.(a) for a in coordinate_arrays(beam(m)))...)).judged                     # another precision
        foreign = judge(3, beam(m); rng=(seed=point_rng.seed + 1, method=point_rng.method))
        @testset let foreign_seed = foreign.note
            @test !foreign.judged && occursin("another RNG state", foreign.note)
        end
        @test !judge(3, beam(m); rng=(seed=point_rng.seed, method=point_rng.method === :philox ? :threefry : :philox)).judged
        @test attempt(() -> Octopus._cross_backend_judgement(cl, clean; turns=3, beam=beam(m))) isa UndefKeywordError   # no reader omits it
        shifted = beam(m)
        shifted.x[7] += 1.0e-9
        @test !judge(3, shifted).judged                                             # another distribution
        @test !judge(3, beam(m); c=um).judged && occursin("outside the measured regime", judge(3, beam(m); c=um).note)
        parted = beam(m)
        parted.x .= nextfloat.(parted.x, 4)
        dirty = Octopus._cross_backend_agreement(beam(m), parted)
        @test !isempty(judge(1, beam(m); a=dirty).violations) && judge(1, beam(m); a=dirty).judged   # a violation below the point is judged
        above = judge(4, beam(m); a=dirty)
        @test !above.judged && !isempty(above.violations) && occursin("NOT JUDGED", above.note)        # above it, a diagnostic
        # the reader: every line form `TrackingTask` accepts, through the task's compiled, survey-bound line
        pitched = BeamLine("P", MarkerSpec(), MarkerSpec(); x_pitch=1.0e-3)
        @test occursin("pitched", Octopus._tracked_rounding_class(pitched).regime)            # R1-1: the line-level placement is kept
        @test Octopus._tracked_rounding_class(DriftSpec(L=0.35)).regime == class_of(DriftSpec(L=0.35)).regime
        @test Octopus._tracked_rounding_class(Lattice(BeamLine("L", DriftSpec(L=0.35)))).regime == class_of(DriftSpec(L=0.35)).regime
        @test Octopus._tracked_rounding_class((LorentzBoostSpec(0.03),)).py === :bitwise      # a one-member line is the element
        dead(; kw...) = ThinRFCavitySpec(400.8e6; voltage=0.0, e0=275.0e9, mc2=PMASS_EV, kw...)
        @test Octopus._tracked_rounding_class(dead(L=0.5)).regime == "a surveyed thick cavity at zero voltage"   # R1-2: the task surveys it
        @test Octopus._tracked_rounding_class(compile_runtime(dead(L=0.5))).regime == "a bare thick cavity at zero voltage"
        # R1-9: the protocol measures a task-managed kind at exactly its turns, refusing fewer than two
        @test_throws ArgumentError Octopus._cross_backend_track!(beam(4), PhaseSpaceResetSpec(), CPUThreadsExecutionPolicy(), 1)
        # the contract reads and judges through the same two helpers (its source)
        contract_src = read(joinpath(pkgdir(Octopus), "src", "contracts", "Contracts.jl"), String)
        verdict = split(split(contract_src, "function _contract_rounding_class_verdict!")[2], "\nend\n")[1]
        @test occursin("_tracked_rounding_class(task)", verdict) && occursin("_cross_backend_judgement(", verdict)
        script = read(joinpath(pkgdir(Octopus), "validation", "tracking_backend_consistency.jl"), String)
        @test occursin("Octopus._tracked_rounding_class(element)", script) && occursin("Octopus._cross_backend_judgement(", script)
        @test occursin("Octopus._cross_backend_track!(", script)
    end

    # (j) The particle counts every class is measured at are ONE derived set
    # (`_cross_backend_measured_particles`, the review's lead S1-5), read by the
    # judgement and the class testset's measuring loop; this tripwire reads
    # each default reader's count from that reader's own source, through the
    # parser (the element contract's `@kwdef` default, the backend-consistency
    # script's default `OCTOPUS_CONTRACT_N` expression and its GATE-CUDA-ARM
    # run line, test/suite/cuda.jl's fixture), and requires every one to be a
    # measured count. Shown red on a synthetic omission (the gate's count
    # dropped from the set).
    @testset "a class is measured at every particle count a reader judges by default (derived from the readers)" begin
        root = pkgdir(Octopus)
        counts = Octopus._cross_backend_measured_particles()
        @test issorted(counts) && allunique(counts) && last(counts) == Octopus._CROSS_BACKEND_POINT_PARTICLES
        @test Octopus._contract_default_initial_rep(last(counts), Float64).x[1:first(counts)] ==
              Octopus._contract_default_initial_rep(first(counts), Float64).x          # prefix-stable: the counts share one beam
        readers = Dict{String,Int}()
        parsed(rel) = Meta.parseall(read(joinpath(root, rel), String); filename=rel)
        function each_expr(f, ex)
            f(ex)
            ex isa Expr && foreach(a -> each_expr(f, a), ex.args)
        end
        # the element contract's default `n_particles` (its `Base.@kwdef` field)
        each_expr(parsed("src/contracts/Contracts.jl")) do ex
            ex isa Expr && ex.head === :struct || return
            name = ex.args[2] isa Expr ? ex.args[2].args[1] : ex.args[2]
            name === :ElementTrackingBackendConsistencyContract || return
            each_expr(ex.args[3]) do f
                f isa Expr && f.head === :(=) && f.args[1] == :(n_particles::Int) &&
                    (readers["ElementTrackingBackendConsistencyContract's default n_particles"] = f.args[2])
            end
        end
        # the scripts' default N: the default of `get(ENV, "<VAR>", ...)`, resolved as the script resolves
        # it (`_cross_backend_particles`: a reader's name or a count)
        for (rel, var, who) in (("validation/tracking_backend_consistency.jl", "OCTOPUS_CONTRACT_N", "the backend-consistency script"),
                                ("validation/lattice_cells.jl", "OCTOPUS_LATTICE_N", "validation/lattice_cells.jl"))
            each_expr(parsed(rel)) do ex
                ex isa Expr && ex.head === :call && ex.args[1] === :get && length(ex.args) == 4 &&
                    ex.args[3] == var || return
                readers["$(who)'s default $(var)"] = Octopus._cross_backend_particles(Core.eval(Main, ex.args[4]))
            end
            # the gate's CUDA arm of that script: its run line's count, by the gate's own reading of the line
            # (plan step 7, the owner's answer of 2026-12-07 to plan step 6's question 9b: a reader's NAME,
            # resolved in Octopus, never a copied number)
            gate = match(r"^\s*(?:#\s*)?GATE-CUDA-ARM:\s*(.*?)\s*$"m, read(joinpath(root, rel), String))
            gate_n = gate === nothing ? nothing : match(Regex("(?:^|\\s)" * var * "=(\\S+)(?:\\s|\$)"), first(split(gate.captures[1], ';')))
            gate_n === nothing && continue
            readers["the gate's CUDA arm of $(who)"] = Octopus._cross_backend_particles(gate_n.captures[1])
            @testset let gate_line_names_its_count = (rel, gate_n.captures[1])
                @test Symbol(gate_n.captures[1]) in keys(Octopus._cross_backend_reader_particles())   # no copy of a count
            end
        end
        # the suite's CPU/CUDA readers outside the class testset: test/suite/cuda.jl's fixture
        each_expr(parsed("test/suite/cuda.jl")) do ex
            ex isa Expr && ex.head === :call && ex.args[1] == :(Octopus._contract_default_initial_rep) || return
            readers["test/suite/cuda.jl's CPU/CUDA fixture"] = Core.eval(Main, ex.args[2])
        end
        @test length(readers) == 6
        not_measured(set) = sort!([string(k, " = ", v) for (k, v) in readers if !(v in set)])
        @testset let reader_counts_not_measured = not_measured(counts), readers = readers
            @test isempty(reader_counts_not_measured)
        end
        # synthetic omission: the set without the gate's count names the gate's reader
        @test not_measured(filter(!=(Octopus._CROSS_BACKEND_GATE_ARM_PARTICLES), counts)) ==
              ["the gate's CUDA arm of the backend-consistency script = $(Octopus._CROSS_BACKEND_GATE_ARM_PARTICLES)"]
        # the names resolve through the one table, and anything else is refused by name
        @test Octopus._cross_backend_particles("gate") == Octopus._CROSS_BACKEND_GATE_ARM_PARTICLES
        @test Octopus._cross_backend_particles("1024") == 1024
        @test occursin("the name of a default reader", sprint(showerror, attempt(() -> Octopus._cross_backend_particles("gates"))))
        @test sort!(unique!(collect(values(Octopus._cross_backend_reader_particles())))) == counts
    end

    # (k) An UNMEASURED class only on an outside edge row (the review's lead
    # S1-2), on the host: every registry example and every other row of the
    # table is measured; only a row tagged `edge = (name, :outside)` may be
    # beyond a guard's last measured range (`_cross_backend_may_be_unmeasured`,
    # the rule part (d) of the class testset and the backend-consistency
    # script apply to the measurement). Red on 167bc6d: the untagged
    # "sbend quarter turn with pole faces". Shown red on a synthetic
    # unmeasured registry class.
    @testset "only an outside edge row may carry an unmeasured class" begin
        rows = Octopus._cross_backend_regime_instances()
        examples = [(string(k), as_line(k)) for k in kinds]
        unmeasured_elsewhere(examples, rows) =
            sort!(vcat([label for (label, e) in examples if !Octopus._tracked_rounding_class(e).measured],
                       [r.label for r in rows if !Octopus._tracked_rounding_class(r.element).measured &&
                                                 !Octopus._cross_backend_may_be_unmeasured(r)]))
        @testset let unmeasured_but_not_an_outside_edge_row = unmeasured_elsewhere(examples, rows)
            @test isempty(unmeasured_but_not_an_outside_edge_row)
        end
        @test count(r -> !Octopus._tracked_rounding_class(r.element).measured, rows) >= 10   # the outside rows are there
        @test !Octopus._cross_backend_may_be_unmeasured(nothing)                            # a registry example never
        # synthetic: a registry example whose class is unmeasured (a boost beyond its edge) is named
        @test unmeasured_elsewhere(vcat(examples, [("synthetic registry boost", LorentzBoostSpec(0.1))]), rows) ==
              ["synthetic registry boost"]
        # and an in-range row that lost its measurement
        @test unmeasured_elsewhere(examples, vcat(rows, [(label="synthetic in-range row", element=LorentzBoostSpec(0.1), edge=nothing)])) ==
              ["synthetic in-range row"]
    end

    # (k') Float32 is part of the point (plan step 7, the owner's answer of 2026-12-07 to plan step 6's
    # question 9), on the host so it runs on CI where the GPU measurement does not: the Float32 table is
    # the Float64 table row for row, every row and registry example built in Float32 (the one precision
    # rule) has a measured class with a declared Float32 bound (`ulp_bound_float32`; the class testset
    # measures each on the GPU and the x4 rule holds per precision), only an outside edge row may be
    # unmeasured, and a declaration without a Float32 bound is named. Red on e3eb90d (no Float32 bound
    # existed; every Float32 reading was a diagnostic).
    @testset "every Float32 row has a measured class with its own Float32 bound" begin
        rows64 = Octopus._cross_backend_regime_instances()
        rows32 = Octopus._cross_backend_regime_instances(Float32)
        @test [r.label for r in rows32] == [r.label for r in rows64] && [r.edge for r in rows32] == [r.edge for r in rows64]
        examples32 = [(string(k), Octopus._cross_backend_in_precision(as_line(k), Float32)) for k in kinds]
        @test Octopus._required_beam_eltype(compile_runtime(last(first(examples32)))) in (Float32, nothing)
        without_float32_bound(examples, rows) =
            sort!(vcat([label for (label, e) in examples
                        for c in (Octopus._tracked_rounding_class(e),) if c.measured && c.ulp_bound_float32 === nothing],
                       [r.label for r in rows
                        for c in (Octopus._tracked_rounding_class(r.element),) if c.measured && c.ulp_bound_float32 === nothing]))
        @testset let measured_rows_without_a_float32_bound = without_float32_bound(examples32, rows32)
            @test isempty(measured_rows_without_a_float32_bound)
        end
        @testset let unmeasured_float32_rows_that_are_no_outside_edge =
                     sort!([r.label for r in rows32 if !Octopus._tracked_rounding_class(r.element).measured &&
                                                      !Octopus._cross_backend_may_be_unmeasured(r)])
            @test isempty(unmeasured_float32_rows_that_are_no_outside_edge)
        end
        # every Float32 row tracks in Float32 on the host (the one precision rule holds of the built forms)
        bad_types = String[]
        for (label, e) in vcat(examples32, [(r.label, r.element) for r in rows32])
            rep = Octopus._contract_default_initial_rep(4, Float32)
            Octopus._cross_backend_track!(rep, e, CPUThreadsExecutionPolicy(), Octopus._tracked_rounding_class(e).turns)
            all(a -> eltype(a) === Float32, coordinate_arrays(rep)) || push!(bad_types, label)
        end
        @test isempty(bad_types)
        # synthetic omission: a declaration that states no Float32 bound is named
        synthetic = (label="synthetic row", element=compile_runtime(Octopus._cross_backend_in_precision(DriftSpec(L=0.35), Float32)), edge=nothing)
        @test Octopus._tracked_rounding_class(synthetic.element).ulp_bound_float32 !== nothing
        bare = Octopus._rounding_class(untouched=(:px, :py, :pz), ulp=(:x, :y, :z), ulp_bound=8, turns=3, regime="r", why="w")
        @test bare.ulp_bound_float32 === nothing && Octopus._cross_backend_bound(bare, Float32) === nothing
        @test Octopus._cross_backend_rounding((compile_runtime(DriftSpec(L=0.35)), compile_runtime(DriftSpec(L=0.5)))).ulp_bound_float32 !== nothing
        @test_throws ArgumentError Octopus._rounding_class(untouched=coords, ulp_bound_float32=4, turns=3, regime="r", why="w")   # bound without ulp
        @test_throws ArgumentError Octopus._rounding_class(ulp=coords, ulp_bound=8, ulp_bound_float32=2, turns=3, regime="r", why="w")
        # the line and frame rules carry the Float32 bound only when every part declares one
        with32 = Octopus._rounding_class(untouched=(:px, :py, :pz), ulp=(:x, :y, :z), ulp_bound=8, ulp_bound_float32=16, turns=3, regime="r", why="w")
        @test Octopus._rounding_written_over(with32, (:x,), 4, "w"; turns=3, regime="f", ulp_bound_float32=32).ulp_bound_float32 == 32
        @test Octopus._rounding_written_over(with32, (:x,), 4, "w"; turns=3, regime="f").ulp_bound_float32 === nothing
        @test Octopus._rounding_written_over(bare, (:x,), 4, "w"; turns=3, regime="f", ulp_bound_float32=32).ulp_bound_float32 === nothing
        @test Octopus._rounding_through(with32, "x").ulp_bound_float32 == 16
    end

    # (l) Every number a regime literal states is an edge its guard reads (the
    # review's lead S1-4): through the parser, each regime literal of src/
    # elements/ with a number, inside the function that returns it; every
    # number standing alone (not a digit of a word such as "Linear6D", nor of a
    # formula such as "d/2"), converted by the unit after it or after the next
    # number of its range ("1 and up to 10 mrad"), must equal the value of a
    # `_ROUNDING_EDGE_*` constant that function references, so a constant moved
    # without its words fails here. Shown red on a synthetic mismatch (the
    # boost's edge read as 0.04).
    @testset "every number a regime literal states is an edge its guard reads (derived from the source)" begin
        values = Dict{Symbol,Float64}()
        sites = Any[]                  # (file, literal, the edge constants its function references)
        refs(ex, out=Set{Symbol}()) = (ex isa Symbol && startswith(string(ex), "_ROUNDING_EDGE_") && push!(out, ex);
                                       ex isa Expr && foreach(a -> refs(a, out), ex.args); out)
        for f in readdir(joinpath(pkgdir(Octopus), "src", "elements"); join=true)
            endswith(f, ".jl") || continue
            function walk(ex, fn)
                ex isa Expr || return
                if ex.head === :const && ex.args[1] isa Expr && ex.args[1].head === :(=) && ex.args[1].args[1] isa Symbol &&
                   startswith(string(ex.args[1].args[1]), "_ROUNDING_EDGE_")
                    values[ex.args[1].args[1]] = Float64(getfield(Octopus, ex.args[1].args[1]))
                end
                (ex.head in (:function, :(=)) && ex.args[1] isa Expr && ex.args[1].head in (:call, :where)) && (fn = ex)
                if ex.head === :kw && ex.args[1] === :regime
                    lits = ex.args[2] isa String ? [ex.args[2]] :
                           ex.args[2] isa Expr && ex.args[2].head === :if ? [a for a in ex.args[2].args[2:end] if a isa String] : String[]
                    for l in lits
                        push!(sites, (basename(f), l, fn === nothing ? Set{Symbol}() : refs(fn)))
                    end
                end
                foreach(a -> walk(a, fn), ex.args)
            end
            walk(Meta.parseall(read(f, String); filename=f), nothing)
        end
        unit_scale = Dict("mrad" => 1.0e-3, "rad" => 1.0, "m" => 1.0)
        function stated(l)
            tokens = [(parse(Float64, m.captures[1]), m.captures[2]) for m in
                      eachmatch(r"(?<![\w./])(\d+(?:\.\d+)?)(?![\w.]*\w)(?:\s+(mrad|rad|m)\b)?", l)]
            units = [t[2] for t in tokens]
            return [let j = findfirst(!isnothing, units[i:end])
                        v * unit_scale[j === nothing ? "rad" : units[i + j - 1]]      # the unit after it, or after its range's end
                    end for (i, (v, _)) in enumerate(tokens)]
        end
        function mismatched(values)
            bad = String[]
            for (file, l, edges) in sites, v in stated(l)
                any(e -> haskey(values, e) && isapprox(v, values[e]; rtol=1.0e-12), edges) ||
                    push!(bad, "$(file): $(repr(l)) states $(v), no edge its guard reads ($(join(sort!(collect(edges)), ", ")))")
            end
            return sort!(bad)
        end
        @test length(values) >= 14 && count(site -> !isempty(stated(site[2])), sites) >= 20
        @testset let numbers_no_guard_reads = mismatched(values)
            @test isempty(numbers_no_guard_reads)
        end
        # synthetic mismatch: the boost's edge moved to 0.04 rad, its four literals still say 0.03
        moved = merge(values, Dict(:_ROUNDING_EDGE_BOOST => 0.04))
        @test length(mismatched(moved)) == 4 && all(b -> occursin("lorentz_boost.jl", b) && occursin("0.03", b), mismatched(moved))
    end

    # (m) The class's callers (the review's lead S1-1): `ElementTrackingBackendConsistencyContract`'s
    # status is its atol/rtol verdict, which a NOT JUDGED class leaves standing, so every in-tree
    # caller that validates the contract across a device backend (a backend keyword other than
    # the literal `CPUThreadsBackend`) either reads `rounding_class_judged` in the same top-level
    # statement or says it checks the "tolerance only". Derived through the parser over test/,
    # validation/, examples/, profiling/. Red on 167bc6d: "Lattice cells track and stay
    # symplectic" (the FODO/DBA cells, the stochastic radiation element), validation/lattice_cells.jl
    # and the backend-consistency script's single-pass, reset and aperture arms read the status alone.
    @testset "every CPU/device caller of the element contract reads the class verdict or says it checks the tolerance only" begin
        root = pkgdir(Octopus)
        files = String[]
        for dir in ("test", "validation", "examples", "profiling"), (d, _, fs) in walkdir(joinpath(root, dir)), f in fs
            endswith(f, ".jl") && push!(files, joinpath(d, f))
        end
        is_contract(ex) = ex isa Expr && ex.head === :call && ex.args[1] === :ElementTrackingBackendConsistencyContract
        arguments(ex) = vcat(Any[a for x in ex.args[2:end] if x isa Expr && x.head === :parameters for a in x.args], ex.args[2:end])
        backends(ex) = [a.args[2] for a in arguments(ex) if a isa Expr && a.head === :kw && a.args[1] in (:backend_a, :backend_b)]
        device_leg(ex) = any(b -> b !== :CPUThreadsBackend, backends(ex))
        function callers(text, file)
            top = Meta.parseall(text; filename=file)
            lines = split(text, '\n')
            found = String[]
            starts = [(i, a.line) for (i, a) in enumerate(top.args) if a isa LineNumberNode]
            for (k, (i, line)) in enumerate(starts)
                i < length(top.args) || continue
                stmt = top.args[i + 1]
                contracts = Any[]; validated = Any[]; assigned = Dict{Symbol,Any}()
                walk(ex) = ex isa Expr && (is_contract(ex) && push!(contracts, ex);
                                           ex.head === :call && ex.args[1] === :validate && length(ex.args) >= 2 && push!(validated, ex.args[2]);
                                           ex.head === :(=) && ex.args[1] isa Symbol && is_contract(ex.args[2]) && (assigned[ex.args[1]] = ex.args[2]);
                                           foreach(walk, ex.args))
                walk(stmt)
                validated_contracts = [v isa Symbol ? get(assigned, v, nothing) : v for v in validated]
                any(c -> is_contract(c) && device_leg(c), validated_contracts) || continue
                stop = k < length(starts) ? starts[k + 1][2] - 1 : length(lines)
                window = join(lines[line:stop], '\n')
                occursin("rounding_class_judged", window) || occursin("tolerance only", window) ||
                    push!(found, "$(relpath(file, root)):$(line)")
            end
            return found
        end
        all_callers = 0
        silent = String[]
        for f in files
            text = read(f, String)
            occursin("ElementTrackingBackendConsistencyContract", text) || continue
            all_callers += 1
            append!(silent, callers(text, f))
        end
        @test all_callers >= 4
        @testset let callers_reading_the_status_alone = sort!(silent)
            @test isempty(callers_reading_the_status_alone)
        end
        # synthetic: a caller validating a CPU/CUDA contract and reading only its status is named
        synthetic = "x = 1\nr = validate(ElementTrackingBackendConsistencyContract(; line=(DriftSpec(L=1.0),), backend_b=CUDABackend))\n@test r.status === :passed\n"
        @test callers(synthetic, joinpath(root, "synthetic.jl")) == ["synthetic.jl:2"]
    end
end
@testset "A measured line's key holds no concrete tuple of more than 32 members, so the keys of two precisions compare in linear time" begin
    # Plan step 8, unit SG: `_line_key` keyed a line as one concrete tuple of its members' keys, and comparing
    # two such keys of the same length and different element types (a line's Float64 and Float32 keys meeting
    # in one probe slot of `_measured_lines`) compiled Base's tuple `isequal` tail by tail: 279 s for a line of
    # 1024 members, every reader of the measured-line table paying it once per process
    # (/tmp/claude-octopus-plan8/SG/p2/d14_fn.log). A tuple of more than 32 members, and an array's values,
    # are now keyed as a vector of keys, which compares in a loop. The small instance: the 64-operation
    # stage-0 cycle of the CUDA split class's point, keyed in each precision. Red without the change: its key
    # was a 64-member tuple.
    long_tuple(k) = k isa Tuple ? (length(k) > 32 || any(long_tuple, k)) :
                    k isa AbstractVector ? any(long_tuple, k) : false
    cycle(T) = only(l for (label, l) in Octopus._cuda_split_point_lines(T) if label == "stage-0 cycle x 8")
    line_keys = Dict{DataType,Any}()
    for T in (Float64, Float32)
        ops = Octopus._cuda_split_ops(cycle(T))
        @test length(ops) == 64
        line_keys[T] = Octopus._line_key(ops)
        @testset let precision = T
            @test !long_tuple(line_keys[T])
        end
    end
    # the two precisions' keys differ, one line's key is stable, and both live in one table apart
    @test !isequal(line_keys[Float64], line_keys[Float32])
    @test isequal(line_keys[Float64], Octopus._line_key(Octopus._cuda_split_ops(cycle(Float64))))
    table = Dict{Any,Int}(line_keys[Float64] => 64, line_keys[Float32] => 32)
    @test length(table) == 2 && table[line_keys[Float32]] == 32 && table[line_keys[Float64]] == 64
    # an array's values the same way; a tuple of at most 32 members stays the tuple it was
    @test !long_tuple(Octopus._line_key(collect(1.0:100.0)))
    @test Octopus._line_key(ntuple(identity, 32)) isa Tuple && Octopus._line_key(ntuple(identity, 33)) isa Vector
end

# ---------------------------------------------------------------------------
# Fix batch 3, unit H (2026-10-21): element kinds' silent reads and conventions
# (comprehensive audit 2026-10-18, F-92..F-99, F-160..F-167). Each testset of
# this region was shown red on the unfixed tree and green on the fixed one;
# the record is result/fix_batch3_2026_10_20/units/H_report.md.
# ---------------------------------------------------------------------------

@testset "A raw spec with only its required keys compiles with the schema's declared defaults (F-93)" begin
    # The five runtime constructors the 2026-10-18 audit found reading declared
    # defaults through a bare `spec.params[key]` (U19-3): the documented flexible
    # form `ElementSpec{:crab_dispersion}(; zeta1=0.1)` died with `KeyError: key
    # :zeta2 not found` while the schema declared zeta2 = 0. Each raw spec built
    # from its required keys alone must compile to the map the friendly form
    # compiles to, and to the map the raw spec compiles to with every declared
    # default spelled out -- the defaults DERIVED from the schema, never retyped
    # (the placement table's keys are left out: they are the wraps', not the
    # constructor's).
    u = (1.1e-3, -2.0e-4, 0.7e-3, 1.3e-4, -1.5e-3, 4.0e-4)
    cases = (
        (:crab_dispersion, (zeta1=0.1,), CrabDispersionSpec(zeta1=0.1)),
        (:momentum_dispersion, (eta2=0.2,), MomentumDispersionSpec(eta2=0.2)),
        (:xy_coupling, (r1=0.01,), XYCouplingSpec(r1=0.01)),
        (:chromaticity_kick, (xi=(1.0, 1.0), beta=(1.0, 1.0)),
         ChromaticityKickSpec(xi=(1.0, 1.0), beta=(1.0, 1.0))),
        (:lumped_radiation, (damping_turns=(1.0e3, 1.0e3, 1.0e3), rng_id=0x4a93),
         LumpedRadSpec(damping_turns=(1.0e3, 1.0e3, 1.0e3), rng_id=0x4a94)),
    )
    for (k, required, friendly) in cases
        schema = Octopus.parameter_schema(ElementSpec{k})
        defaults = Dict(key => pm.default for (key, pm) in pairs(schema)
                        if !pm.required && pm.default !== nothing &&
                           !(key in keys(required)) && !(key in keys(Octopus._PLACEMENT_PARAMS)))
        @test !isempty(defaults)
        raw = ElementSpec{k}(; required...)
        spelled = ElementSpec{k}(; required..., defaults...)
        @testset let kind = k
            out = collect(compile_runtime(raw)(u...))        # KeyError before the fix
            @test out == collect(compile_runtime(spelled)(u...))
            @test out == collect(compile_runtime(friendly)(u...))
        end
    end
    # A REQUIRED key absent from the raw form is refused by name -- the kind,
    # the key -- not with a raw KeyError.
    err = try
        compile_runtime(ElementSpec{:chromaticity_kick}(; xi=(1.0, 1.0)))
        nothing
    catch e
        e
    end
    @test err isa ArgumentError
    @test err isa ArgumentError && occursin("beta", err.msg) && occursin("chromaticity_kick", err.msg)
end
@testset "The untyped ChromaticityKickSpec promotes its named parameters over the Float64 floor (F-94)" begin
    # The three linear-map constructors promote through `_linear_map_eltype`;
    # this one hard-coded `Float64`, so a complex chromaticity died with
    # `InexactError: Float64(1.0 + 0.1im)` while the kind's construction help
    # promised the floor promotion (2026-10-18 audit, U19-4).
    s = ChromaticityKickSpec(xi=(1.0 + 0.1im, 1.0), beta=(1.0, 1.0))
    @test Octopus.numeric_type(s) == ComplexF64
    @test compile_runtime(s) isa ChromaticityKick{Symplectic6DMap,ComplexF64}
    # A BigFloat beta widens too, and through a tuple-valued parameter.
    @test Octopus.numeric_type(ChromaticityKickSpec(xi=(1.0, 1.0), beta=(big(1.0), 1.0))) == BigFloat
    # The untyped form stores no type (the floor form re-derives at compile);
    # integers and Float32 land on Float64; only the typed form narrows.
    @test !hasparam(s, :numeric_type)
    @test Octopus.numeric_type(ChromaticityKickSpec(xi=(1, 1), beta=(1, 1))) == Float64
    @test Octopus.numeric_type(ChromaticityKickSpec(xi=(1.0f0, 1.0f0), beta=(1.0f0, 1.0f0))) == Float64
    @test Octopus.numeric_type(ChromaticityKickSpec{Float32}(xi=(1, 1), beta=(1, 1))) == Float32
    @test Octopus.numeric_type(ChromaticityKickSpec(xi=(1, 1), beta=(1, 1), numeric_type=Float32)) == Float32
    # The promoted element tracks: the complex-step derivative of px with
    # respect to xi_x at the origin of pz is zero (mu = 2 pi xi pz vanishes),
    # and the real part is the Float64 map.
    u = (1.1e-3, -2.0e-4, 0.7e-3, 1.3e-4, -1.5e-3, 4.0e-4)
    ref = collect(compile_runtime(ChromaticityKickSpec(xi=(1.0, 1.0), beta=(1.0, 1.0)))(u...))
    cs = collect(compile_runtime(ChromaticityKickSpec(xi=(1.0 + 1.0e-30im, 1.0), beta=(1.0, 1.0)))(u...))
    @test real.(cs) == ref
    @test all(isfinite, imag.(cs))
end
@testset "Dispersion parameters state the canonical convention, the coupling mode declares every value the runtime accepts, the cavity's L meta names the slip's owner (F-97, F-98, F-99)" begin
    u = (1.1e-3, -2.0e-4, 0.7e-3, 1.3e-4, -1.5e-3, 4.0e-4)
    # F-97: `xy_coupling` declared alternatives (XY_MODEA, XY_MODEB) while the
    # kernel, `_inverse` and the rounding class all carried an XY_UNDEF branch
    # (the identity), so the accepted enumeration was wider than the declared
    # one; the alternatives are derived from the enum since. 2026-11-21
    # (docs/design/linear_optics.md D14): XY_UNDEF is retired -- zero
    # coefficients in form 1, the default, are the identity -- so the enum is the two
    # Edwards-Teng forms and has no zero member.
    mode_meta = Octopus.parameter_schema(ElementSpec{:xy_coupling})[:mode]
    @test Set(mode_meta.alternatives) == Set(instances(XYCouplingMode)) == Set((XY_MODEA, XY_MODEB))
    @test mode_meta.default in mode_meta.alternatives
    @test occursin("identity", mode_meta.meaning)
    @test !isdefined(Octopus, :XY_UNDEF)
    @test_throws ArgumentError XYCouplingMode(0)
    @test collect(compile_runtime(XYCouplingSpec())(u...)) == collect(u)                    # zero coefficients: the identity
    @test collect(compile_runtime(XYCouplingSpec(r1=0.01, mode=XY_MODEA))(u...)) != collect(u)
    # F-99: every zeta/eta parameter of every registered kind is the canonical
    # pair of docs/theory/twiss_dispersion.md (D6)-(D8), as the analysis reports
    # it, and says so where it is declared -- the 2026-10-18 lesson "one
    # quantity, one convention", restated at every consumer. The set of
    # parameters is DERIVED from the registry by name, so a new dispersion
    # parameter cannot join without the statement.
    dispersion_keys = Tuple{Symbol,Symbol}[]
    for (k, meta) in Octopus.ELEMENT_META_BY_KIND, (key, pm) in pairs(meta.parameters)
        name = String(key)
        (startswith(name, "zeta") || startswith(name, "eta")) || continue
        push!(dispersion_keys, (k, key))
        @testset let kind = k, parameter = key
            @test occursin("canonical", pm.meaning)
            @test occursin("(D8)", pm.meaning)
        end
    end
    @test length(dispersion_keys) >= 16   # 4 + 4 + 2 + 2 + 4 (crab, momentum, chromaticity, radiation, linear6d)
    for k in (:crab_dispersion, :momentum_dispersion, :chromaticity_kick, :lumped_radiation, :linear6d)
        @test any(pair -> pair[1] == k, dispersion_keys)
    end
    # The maps realise (D6) with the canonical pair: composing the crab and
    # momentum maps as the chromaticity kick and the radiation element do
    # (coupling, eta, zeta) gives r = zeta z + eta pz and pz_out = h pz with
    # h = 1 - zeta' S4 eta; the parameter is the canonical eta, not the slope.
    zeta = (0.1, 0.02, -0.03, 0.01); eta = (0.4, 0.05, 0.02, -0.01)
    cz = compile_runtime(CrabDispersionSpec(zeta1=zeta[1], zeta2=zeta[2], zeta3=zeta[3], zeta4=zeta[4]))
    me = compile_runtime(MomentumDispersionSpec(eta1=eta[1], eta2=eta[2], eta3=eta[3], eta4=eta[4]))
    S4 = [0.0 1.0 0.0 0.0; -1.0 0.0 0.0 0.0; 0.0 0.0 0.0 1.0; 0.0 0.0 -1.0 0.0]
    h = 1 - collect(zeta)' * S4 * collect(eta)
    out = collect(cz(me(0.0, 0.0, 0.0, 0.0, 0.0, 1.0e-3)...))
    @test out[1:4] ≈ collect(eta) .* 1.0e-3 .+ collect(zeta) .* out[5] rtol=1e-12
    @test out[6] ≈ h * 1.0e-3 rtol=1e-12
    # F-98: the thin RF cavity's `L` meta no longer claims "no velocity-slip
    # term": a task-compiled cavity has carried the slip since the F16 closure.
    Lmeta = Octopus.parameter_schema(ElementSpec{:thin_rf_cavity})[:L]
    @test !occursin("no velocity-slip term", Lmeta.meaning)
    @test occursin("velocity slip", Lmeta.meaning) && occursin("ds_turn", Lmeta.meaning)
end
@testset "The thin kinds refuse a key their shared runtime reads but they do not declare (F-92)" begin
    # Seven kinds share `ThinMultipole(spec)`, which reads knl, ksl, hkick and
    # vkick for all of them while each declares its own subset, so an undeclared
    # key was warned about as "NOT being tracked" and then tracked:
    # `HKickerSpec(hkick=0.0, knl=(0.0, 0.1))` kicked px by -1e-4 at x = 1e-3
    # (2026-10-18 audit, U19-2). The kinds are derived from the registry (every
    # kind whose runtime is ThinMultipole), the read keys from the constructor's
    # own list, and every read key must be declared by at least one of them.
    thin_kinds = sort!([k for (k, m) in Octopus.ELEMENT_META_BY_KIND if m.runtime_type === ThinMultipole])
    @test length(thin_kinds) == 7
    read_keys = Octopus._THIN_RUNTIME_KEYS
    declared(k) = Octopus.parameter_schema(ElementSpec{k})
    @test Set(key for k in thin_kinds for key in read_keys if haskey(declared(k), key)) == Set(read_keys)
    u = (1.0e-3, 0.0, 0.0, 0.0, 0.0, 0.0)
    refused = 0
    for k in thin_kinds, key in read_keys
        haskey(declared(k), key) && continue
        value = key in (:knl, :ksl) ? (0.0, 0.1) : 1.0e-3
        raw = @test_logs (:warn, r"unknown parameter") match_mode=:any ElementSpec{k}(; key => value)
        err = try
            compile_runtime(raw)
            nothing
        catch e
            e
        end
        @testset let kind = k, parameter = key
            @test err isa ArgumentError
            @test err isa ArgumentError && occursin(String(key), err.msg) && occursin(String(k), err.msg)
        end
        refused += 1
    end
    # 16 today: hkick and vkick on the four multipole kinds (8), knl and ksl on
    # the three kickers (6), the kicker each lacks (2); a schema change moves it.
    @test refused == 16
    @test refused == sum(count(key -> !haskey(declared(k), key), read_keys) for k in thin_kinds)
    # The declared keys keep tracking exactly as before, friendly and raw alike.
    @test collect(compile_runtime(HKickerSpec(hkick=1.0e-3))(u...))[2] == 1.0e-3
    @test collect(compile_runtime(ElementSpec{:hkicker}(; hkick=1.0e-3))(u...))[2] == 1.0e-3
    @test collect(compile_runtime(ThinQuadrupoleSpec(knl=(0.0, 0.1)))(u...))[2] == -1.0e-4
    @test collect(compile_runtime(KickerSpec(hkick=1.0e-4, vkick=-5.0e-5))(u...))[[2, 4]] == [1.0e-4, -5.0e-5]
end
@testset "The radiation element warns when nothing it was asked for can run, and refuses an unkeyed excitation draw (F-95, F-96)" begin
    coords = (1.0e-3, -2.0e-4, 0.7e-3, 1.0e-4, -2.0e-3, 3.0e-4)
    # F-96: a LumpedRad whose only requested component is unavailable compiled
    # to the identity with no warning: Diffusion6DMap with the default sigma
    # (excitation disabled by sigma), Radiation6DMap with is_damping=false and
    # the default sigma, Damping6DMap with damping switched off (2026-10-18
    # audit, U19-6 A6). The flag semantics stay -- the element IS the identity,
    # as "Lumped radiation method and flag semantics" pins -- but it says so.
    inert = (
        LumpedRadSpec(damping_turns=(1.0e3, 1.0e3, 1.0e3), tracking_method=Diffusion6DMap(), rng_id=0x4a95),
        LumpedRadSpec(damping_turns=(1.0e3, 1.0e3, 1.0e3), is_damping=false, rng_id=0x4a96),
        LumpedRadSpec(damping_turns=(1.0e3, 1.0e3, 1.0e3), is_damping=false, emit=(1.0e-3, 1.0e-3, 1.0e-3) .^ 2,
                      tracking_method=Damping6DMap(), rng_id=0x4a97),
    )
    for spec in inert
        op = @test_logs (:warn, r"lumped_radiation compiles to the identity") match_mode=:any compile_runtime(spec)
        @test !op.is_damping && !op.is_excitation
        @test op(TrackingContext(), 1, coords...) == coords
    end
    # A request that can run is silent, and so is an explicit request for
    # nothing (both flags false): neither is a surprise.
    live = LumpedRadSpec(damping_turns=(1.0e3, 1.0e3, 1.0e3), emit=(1.0e-3, 1.0e-3, 1.0e-3) .^ 2, rng_id=0x4a98)
    @test_logs min_level=Base.CoreLogging.Warn compile_runtime(live)
    @test_logs min_level=Base.CoreLogging.Warn compile_runtime(LumpedRadSpec(damping_turns=(1.0e3, 1.0e3, 1.0e3),
                                                                    is_damping=false, is_excitation=false, rng_id=0x4a99))
    # F-95: the contextless call with excitation drew `Random.randn()` -- the
    # task-local stateful RNG, keyed by nothing, Float64 whatever the element,
    # so the deprecated CPU backend-tag route parted from the CUDA route by the
    # full excitation amplitude (4.5e-4) where the context routes agree to one
    # ulp (U19-5). It is refused by name; the context route is keyed and
    # reproducible; damping alone stays available contextless and deterministic.
    ex = compile_runtime(live)
    err = try
        ex(coords...)
        nothing
    catch e
        e
    end
    @test err isa ArgumentError && occursin("TrackingContext", err.msg) && occursin("lumped_radiation", err.msg)
    ctx = TrackingContext(turn=3, seed=0x1234, rng_method=:philox)
    @test ex(ctx, 7, coords...) == ex(ctx, 7, coords...)
    @test ex(ctx, 7, coords...) != coords
    diff = compile_runtime(LumpedRadSpec(damping_turns=(1.0e3, 1.0e3, 1.0e3), emit=(1.0e-3, 1.0e-3, 1.0e-3) .^ 2,
                                         tracking_method=Diffusion6DMap(), rng_id=0x4a9b))
    @test_throws ArgumentError diff(coords...)
    damp = compile_runtime(LumpedRadSpec(damping_turns=(1.0e3, 1.0e3, 1.0e3), rng_id=0x4a9a))
    @test damp.is_damping && !damp.is_excitation
    @test damp(coords...) == damp(TrackingContext(), 1, coords...)
    d32 = compile_runtime(LumpedRadSpec{Float32}(damping_turns=(1.0f3, 1.0f3, 1.0f3), rng_id=0x4a9c))
    @test all(v -> v isa Float32, d32(Float32.(coords)...))
    # Nothing in src/elements draws from the stateful RNG any more: the one
    # unkeyed draw was this element's (the beam builder's seeded draw is not
    # an element).
    for f in readdir(joinpath(pkgdir(Octopus), "src", "elements"); join=true)
        calls = [l for l in eachline(f) if occursin("Random.randn(", l) && !startswith(strip(l), "#")]
        @test isempty(calls)
    end
end
@testset "Linear6DSpec refuses the matrix and the optics form together, and the raw optics form reads its declared and partner defaults (F-165)" begin
    # `Linear6DSpec(matrix=I6, beta1=..., dmu=...)` stored the matrix and
    # silently discarded the optics keywords (2026-10-18 audit, U17-7): a
    # configuration you set that the code never read. Both forms together are
    # refused by name, friendly and raw; each form alone builds as before.
    I6 = Matrix{Float64}(I, 6, 6)
    err = try
        Linear6DSpec(matrix=I6, beta1=(1.0, 2.0, 3.0), dmu=(0.1, 0.2, 0.3))
        nothing
    catch e
        e
    end
    @test err isa ArgumentError && occursin("beta1", err.msg) && occursin("dmu", err.msg)
    @test_throws ArgumentError Linear6DSpec(matrix=I6, alpha1=(0.5, 0.0, 0.0))
    @test_throws ArgumentError Linear6DSpec{Float32}(matrix=I6, R2=(0.1, 0.0, 0.0, 0.0))
    @test hasparam(Linear6DSpec(matrix=I6), :matrix)
    s = Linear6DSpec(beta1=(1.0, 2.0, 3.0), dmu=(0.1, 0.2, 0.3))
    @test !hasparam(s, :matrix) && param(s, :beta2) == param(s, :beta1)
    raw_both = ElementSpec{:linear6d}(; matrix=I6, beta1=(1.0, 2.0, 3.0), dmu=(0.1, 0.2, 0.3))
    @test_throws ArgumentError compile_runtime(raw_both)
    # The raw optics form compiles with the schema's declared defaults and the
    # partner defaults the friendly constructor applies (beta2 = beta1,
    # alpha2 = alpha1, zeta2 = zeta1, eta2 = eta1, R2 = R1), which the schema
    # now states instead of declaring a literal default the constructor never
    # applied.
    kw = (beta1=(1.0, 2.0, 3.0), dmu=(0.1, 0.2, 0.3), zeta1=(0.01, 0.0, 0.0, 0.0), alpha1=(0.1, -0.2, 0.0))
    @test Matrix(compile_runtime(ElementSpec{:linear6d}(; kw...))) == Matrix(compile_runtime(Linear6DSpec(; kw...)))
    sch = Octopus.parameter_schema(Linear6DSpec)
    for (k, partner) in ((:beta2, "beta1"), (:alpha2, "alpha1"), (:zeta2, "zeta1"), (:eta2, "eta1"), (:R2, "R1"))
        @test occursin("defaults to $(partner)", sch[k].meaning) && sch[k].default === nothing
    end
    # A raw optics spec missing one of the two keys the form needs is refused
    # by name, not with a KeyError.
    err2 = try
        compile_runtime(ElementSpec{:linear6d}(; beta1=(1.0, 2.0, 3.0)))
        nothing
    catch e
        e
    end
    @test err2 isa ArgumentError && occursin("dmu", err2.msg)
end
@testset "The curved solenoid's gauge function and its derivative are one consistent pair (F-166)" begin
    # `_sol_g` is `2 ln(1+hx)/h - x` through the u^7 series of `_sol_log_over_h`
    # below the crossover, while `_sol_gp` was the exact derivative of the
    # UNTRUNCATED log, so the curved solenoid's vector field was not exactly
    # Hamiltonian: in exact arithmetic the implicit-midpoint map had a
    # symplecticity floor of ~1e-17 that no step or sweep count removed,
    # invisible at double precision (2026-10-18 audit, U17-8). `_sol_gp` is now
    # the derivative of `_sol_g` AS COMPUTED on each side of the crossover.
    O = Octopus
    setprecision(BigFloat, 256) do
        step = big(1.0e-40)
        # u = h x: three points on the series side (9e-3, 3.6e-3, 3e-4), one on
        # the closed side (7.2e-2), which was consistent before as well.
        for (h, x) in ((0.18, 0.05), (0.18, 0.02), (1.0e-3, 0.3), (0.18, 0.4))
            hb, xb = big(h), big(x)
            cs = imag(O._sol_g(hb, xb + im * step)) / step
            gp = O._sol_gp(hb, xb)
            @testset let h = h, x = x, u = h * x, mismatch = Float64(abs(gp - cs))
                # One pair: agreement to the 256-bit floor; the complex step's
                # own error is O(step^2) = 1e-80. The old mismatch was
                # 2 u^8 / (1 + u): 8.5e-17 at u = 9e-3, 1.3e-28 at u = 3e-4.
                @test mismatch < 1.0e-60
            end
        end
        # The 4D implicit-midpoint map of the code's own field in exact
        # arithmetic (the audit's probe I at reduced size: 256 bits, nst = 8,
        # 60 sweeps; q = |L ks|/(2 nst) = 0.138, so the fixed point's floor is
        # q^60 = 1e-52 and the central-difference step's 1e-60): the
        # symplectic residual |J' S4 J - S4| over the sweep that carries the
        # orbit through both sides of the crossover (|h x| reaches 0.018).
        hb, kb, Lb, pzb = big(0.18), big(1.7), big(1.3), big(1.1e-3)
        field(v) = collect(O._sol_curved_deriv(hb, kb, v[1], v[2], v[3], v[4], pzb)[1:4])
        function onestep(d, v)
            m = v
            for _ in 1:60
                m = v .+ (d / 2) .* field(m)
            end
            return v .+ d .* field(m)
        end
        function nsteps(v)
            d = Lb / 8
            for _ in 1:8
                v = onestep(d, v)
            end
            return v
        end
        q0 = BigFloat[1.3e-3, 3.0e-4, -0.9e-3, -2.2e-4]
        hs = big(1.0e-30)
        J = zeros(BigFloat, 4, 4)
        for j in 1:4
            qp = copy(q0); qm = copy(q0)
            qp[j] += hs; qm[j] -= hs
            J[:, j] = (nsteps(qp) .- nsteps(qm)) ./ (2hs)
        end
        S4 = kron(Matrix{BigFloat}(I, 2, 2), BigFloat[0 1; -1 0])
        residual = Float64(maximum(abs, J' * S4 * J - S4))
        @testset let symplectic_residual = residual
            # Measured 2026-10-21 (probes/H/logs/f166_*.log): the old pairing
            # 1.9e-18 here (the audit's 1.1e-17 at nst = 16), the consistent
            # pairing 9.0e-49 (nst = 8) and 1.4e-48 (nst = 16), the fixed
            # point's floor; the bound sits between them with eight orders
            # on each side.
            @test residual < 1.0e-40
        end
    end
end
@testset "An unphysical particle dies instead of aborting the run, and a curved drift refuses a quarter turn per step (F-163, F-167)" begin
    O = Octopus
    # Dead as the loss design defines it (`is_live`): any non-finite coordinate;
    # a map writes NaN into the coordinates it writes and leaves the rest.
    dead(r) = !all(isfinite, collect(r)) && any(isnan, collect(r))
    live(r) = all(isfinite, collect(r))
    # F-167: every longitudinal-momentum radicand of the lattice family marks a
    # particle whose transverse momentum exceeds its total momentum DEAD (NaN,
    # the loss design's marker: `is_live`, `allow_lost_particles`) instead of
    # throwing a DomainError from `sqrt` on the CPU and a KernelException on
    # CUDA, which aborted the whole run for one particle (2026-10-18 audit,
    # U17-9; the `_delta_from_pt` precedent of U14-3). The drift, the bend
    # (particle and design orbit), the pole-face maps, the solenoids and the
    # patch all answer alike.
    @test dead(O._lattice_drift(Val(false), 0.0, 1.0, 0.0, 1.5, 0.0, 0.0, 0.0, 0.0))
    @test dead(O._lattice_drift(Val(true), 0.3, 1.0, 0.0, 1.5, 0.0, 0.0, 0.0, 0.0))
    @test dead(O._lattice_bend(0.3, -0.3, 2.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0))
    @test dead(O._lattice_bend(0.3, 0.3, 0.5, 0.0, 1.2, 0.0, 0.0, 0.0, 0.0))
    @test dead(O._rot_xz(0.1, 0.0, 1.2, 0.0, 0.0, 0.0, 0.0))
    @test dead(O._wedge(0.1, 0.3, 0.0, 1.2, 0.0, 0.0, 0.0, 0.0))
    @test dead(O._fringe_dipole_exact(0.3, 0.0, 0.0, 1.0, 0.0, 1.2, 0.0, 0.0, 0.0, 0.0))
    @test dead(O._solenoid_map(1.7, 1.3, 0.0, 1.5, 0.0, 0.0, 0.0, 0.0))
    @test dead(O._solenoid_curved_map(0.18, 1.7, 1.3, 4, 0.0, 1.5, 0.0, 0.0, 0.0, 0.0))
    @test dead(compile_runtime(PatchSpec(angle_y=0.01))(0.0, 1.2, 0.0, 0.0, 0.0, 0.0))
    # The dead stay dead and the live are unchanged in kind: a healthy particle
    # through the same maps is finite.
    @test dead(O._lattice_bend(0.3, 0.3, 0.5, NaN, NaN, NaN, NaN, NaN, NaN))
    @test live(O._lattice_bend(0.3, 0.3, 0.5, 1.0e-3, 2.0e-4, -5.0e-4, 1.0e-4, 2.0e-3, 1.0e-3))
    @test live(O._wedge(0.1, 0.3, 1.0e-3, 2.0e-4, -5.0e-4, 1.0e-4, 2.0e-3, 1.0e-3))
    # Through a task the run completes, the particle is counted dead and the
    # live one tracks; the loss accounting reports the unattributed loss.
    rep = Phase6DRep([0.0, 1.0e-3], [1.5, 2.0e-4], zeros(2), zeros(2), zeros(2), zeros(2))
    task = TrackingTask((DriftSpec(L=1.0),); policy=CPUThreadsExecutionPolicy())
    @test_logs (:warn, r"non-finite") match_mode=:any execute!(task, rep; turns=1)
    @test count_dead(rep) == 1
    @test rep.x[2] ≈ 1.0e-3 + 2.0e-4 / sqrt(1 - 4.0e-8) rtol=1e-14
    # F-163: a curved drift's frame may not turn a quarter turn or more in one
    # body step -- no straight trajectory reaches an exit face rotated that far
    # in front of the particle -- so it is refused at compile by name, naming
    # the step count that would do; `DriftSpec(L=1.0, h=1.6)` returned exit
    # x = -22.03 m silently before. The exact bend model handles the regime
    # through its direct branch and stays compilable; a drift-kick bend's body
    # IS the curved drift and follows the guard per sub-step.
    err = try
        compile_runtime(DriftSpec(L=1.0, h=1.6))
        nothing
    catch e
        e
    end
    @test err isa ArgumentError && occursin("quarter turn", err.msg) && occursin("nst", err.msg)
    # A drift-kick bend steps its drift by L/(2 nst): 1.6 rad at nst = 1 is 0.8
    # per half drift, so it compiles -- and its design particle dies in the
    # second half (it threw a DomainError before); at 3.2 rad the half step is
    # the quarter turn and the compile refuses; nst = 2 traverses 1.6 rad.
    @test dead(compile_runtime(SBendSpec(L=1.0, angle=1.6, bend_model=:drift_kick, nst=1))(0.0, 0.0, 0.0, 0.0, 0.0, 0.0))
    @test_throws ArgumentError compile_runtime(SBendSpec(L=1.0, angle=3.2, bend_model=:drift_kick, nst=1))
    @test live(compile_runtime(SBendSpec(L=1.0, angle=1.6, bend_model=:drift_kick, nst=2))(0.0, 0.0, 0.0, 0.0, 0.0, 0.0))
    @test live(compile_runtime(SBendSpec(L=1.0, angle=1.6, nst=1))(0.0, 0.0, 0.0, 0.0, 0.0, 0.0))
    @test live(compile_runtime(DriftSpec(L=1.0, h=1.5))(0.0, 0.0, 0.0, 0.0, 0.0, 0.0))
    # A curved quadrupole splits its drift per sub-step: the guard sees the
    # sub-step, not the element length.
    @test compile_runtime(QuadrupoleSpec(L=1.0, k1=0.3, h=1.6, nst=2)) isa LatticeMagnet
    @test_throws ArgumentError compile_runtime(QuadrupoleSpec(L=4.0, k1=0.3, h=1.6, nst=1, integrator_order=4))
    # Below the quarter turn a particle whose momentum along the exit normal is
    # not forward never reaches the face either: dead, where it came back with
    # a finite wrong exit (x = -19.8 m at h = 0.5, L = 1, px = 0.9).
    @test dead(O._lattice_drift(Val(true), 0.5, 1.0, 0.0, 0.9, 0.0, 0.0, 0.0, 0.0))
    @test live(O._lattice_drift(Val(true), 0.5, 1.0, 0.0, 0.3, 0.0, 0.0, 0.0, 0.0))
end
@testset "An unphysical particle dies in the bend's and the wedge's direct forms instead of aborting the run, on both backends" begin
    # Plan step 8 (the row "`_lattice_bend`'s direct form aborts a CPU run on an unphysical particle",
    # found by plan step 7's unit MA): F-167 guarded every longitudinal-momentum radicand, but the
    # direct (beyond-a-quarter-turn) branches of `_lattice_bend` and `_wedge` took a plain
    # `sqrt((1 + pz)^2 - py^2)`. A particle with |py| > 1 + pz makes `ps0` NaN, which sends every later
    # comparison false and so into that branch: a DomainError on the CPU and a KernelException on the
    # device (7def736: both, through a task), where the loss design wants a dead particle. Both now take
    # `_ps_or_dead`. Through a task the run completes on each backend, in each precision, the particle
    # is counted dead and reported, and the live particle beside it tracks as it does alone.
    O = Octopus
    outcome(f) = try
        f()
    catch e
        e
    end
    dead(r) = r isa Tuple && any(isnan, r) && !all(isfinite, r)
    for T in (Float64, Float32)
        b = outcome(() -> O._lattice_bend(T(0.3), T(0.3), T(0.5), zero(T), zero(T), zero(T), T(1.2), zero(T), zero(T)))
        w = outcome(() -> O._wedge(T(0.1), T(0.3), zero(T), zero(T), zero(T), T(1.2), zero(T), zero(T)))
        @testset let precision = T, bend = b isa Exception ? sprint(showerror, b) : b, wedge = w isa Exception ? sprint(showerror, w) : w
            @test dead(b)
            @test dead(w)
        end
    end
    backends = CUDA_TESTS_ACTIVE ? (CPUThreadsExecutionPolicy(), CUDAExecutionPolicy()) : (CPUThreadsExecutionPolicy(),)
    CUDA_TESTS_ACTIVE || @test_skip "CUDA inactive: the device half (a KernelException on 7def736) is not exercised"
    for T in (Float64, Float32), policy in backends,
        (label, spec) in (("the bend body's direct form", SBendSpec{T}(L=0.5, angle=0.15, bend_fringe=false)),
                          ("the entrance wedge's direct form", SBendSpec{T}(L=0.5, angle=0.15, e1=0.05, bend_fringe=false)))
        host(py) = Phase6DRep(T[0.0, 1.0e-3], T[0.0, 2.0e-4], T[0.0, -5.0e-4], T[py, 1.0e-4], T[0.0, 2.0e-3], T[0.0, 1.0e-3])
        on(h) = policy isa CUDAExecutionPolicy ? Phase6DRep((Octopus.CUDA.CuArray(a) for a in coordinate_arrays(h))...) : h
        rep = on(host(T(1.2)))
        alone = on(Phase6DRep((a[2:2] for a in coordinate_arrays(host(T(1.2))))...))
        run = outcome(() -> @test_logs((:warn, r"non-finite"), match_mode=:any, execute!(TrackingTask((spec,); policy=policy), rep; turns=1)))
        execute!(TrackingTask((spec,); policy=policy), alone; turns=1)
        policy isa CUDAExecutionPolicy && Octopus.CUDA.synchronize()
        got = [Array(a) for a in coordinate_arrays(rep)]
        @testset let case = label, precision = T, backend = nameof(typeof(policy)), run = run isa Exception ? first(split(sprint(showerror, run), '\n')) : "completed"
            @test !(run isa Exception)
            @test count_dead(rep) == 1 && any(isnan, (g[1] for g in got))
            @test all(isequal(g[2], only(Array(a))) for (g, a) in zip(got, coordinate_arrays(alone)))
        end
    end
    # The walk of the kernels' other square roots found the same gap three more times on 7def736: the
    # exact dipole fringe's implicit `y` root (`1 - 2 B y < 0`, a particle metres off axis with large
    # slopes) and the strong beam's exact and chromatic virtual drifts (`ps` at |px| > 1 + pz, and
    # `sqrt(1 - q)` at q > 1), each a DomainError on the CPU; the strong beams through a task too.
    for T in (Float64, Float32)
        f = outcome(() -> O._fringe_dipole_exact(one(T), zero(T), zero(T), one(T), zero(T), T(0.4), T(-5), T(0.4), zero(T), zero(T)))
        @testset let precision = T, fringe = f isa Exception ? sprint(showerror, f) : f
            @test dead(f)
        end
    end
    for T in (Float64, Float32), policy in backends, drift in (ExactHamiltonianDrift(), ChromaticDrift())
        spec = Octopus._cross_backend_in_precision(GaussianStrongBeamSpec(; ns=1, thin=Octopus._thin_strong_beam_spec(;
                   kbb=1.0e-4, beta=(1.0, 1.0), sigma=(1.0e-3, 1.0e-3), virtual_drift=drift)), T)
        host() = Phase6DRep(T[0.0, 1.0e-3], T[1.6, 2.0e-4], T[0.0, -5.0e-4], T[0.0, 1.0e-4], T[1.0e-2, 2.0e-3], T[0.0, 1.0e-3])
        on(h) = policy isa CUDAExecutionPolicy ? Phase6DRep((Octopus.CUDA.CuArray(a) for a in coordinate_arrays(h))...) : h
        rep = on(host())
        alone = on(Phase6DRep((a[2:2] for a in coordinate_arrays(host()))...))
        run = outcome(() -> @test_logs((:warn, r"non-finite"), match_mode=:any, execute!(TrackingTask((spec,); policy=policy), rep; turns=1)))
        execute!(TrackingTask((spec,); policy=policy), alone; turns=1)
        policy isa CUDAExecutionPolicy && Octopus.CUDA.synchronize()
        got = [Array(a) for a in coordinate_arrays(rep)]
        @testset let case = nameof(typeof(drift)), precision = T, backend = nameof(typeof(policy)),
                     run = run isa Exception ? first(split(sprint(showerror, run), '\n')) : "completed"
            @test !(run isa Exception)
            @test count_dead(rep) == 1 && any(isnan, (g[1] for g in got))
            @test all(isequal(g[2], only(Array(a))) for (g, a) in zip(got, coordinate_arrays(alone)))
        end
    end
end
@testset "A misaligned element's frame change kills an unphysical particle instead of aborting the run, on both backends" begin
    # Plan step 8, the review's lead R1-6 (fix unit FX-KR): `_frame_change`, the entrance and exit map of every
    # misaligned or pitched element, took a plain `sqrt((1 + pz)^2 - px^2 - py^2)`, so one particle with
    # |px| > 1 + pz raised a DomainError on the CPU and a KernelException on the device (35ede04: both), where
    # the loss design wants a dead particle (`_ps_or_dead`, as every lattice radicand since F-167).
    O = Octopus
    outcome(f) = try
        f()
    catch e
        e
    end
    dead(r) = r isa Tuple && any(isnan, r) && !all(isfinite, r)
    for T in (Float64, Float32)
        q = outcome(() -> compile_runtime(QuadrupoleSpec{T}(L=0.4, k1=0.5, x_offset=1.0e-3))(zero(T), T(1.2), zero(T), zero(T), zero(T), zero(T)))
        b = outcome(() -> compile_runtime(SBendSpec{T}(L=0.5, angle=0.15, x_pitch=1.0e-4, bend_fringe=false))(zero(T), zero(T), zero(T), T(1.2), zero(T), zero(T)))
        @testset let precision = T, quadrupole = q isa Exception ? sprint(showerror, q) : q, sbend = b isa Exception ? sprint(showerror, b) : b
            @test dead(q)
            @test dead(b)
        end
    end
    backends = CUDA_TESTS_ACTIVE ? (CPUThreadsExecutionPolicy(), CUDAExecutionPolicy()) : (CPUThreadsExecutionPolicy(),)
    CUDA_TESTS_ACTIVE || @test_skip "CUDA inactive: the device half (a KernelException on 35ede04) is not exercised"
    for T in (Float64, Float32), policy in backends
        spec = QuadrupoleSpec{T}(L=0.4, k1=0.5, x_offset=1.0e-3, y_pitch=1.0e-4)
        host() = Phase6DRep(T[0.0, 1.0e-3], T[1.2, 2.0e-4], T[0.0, -5.0e-4], T[0.0, 1.0e-4], T[0.0, 2.0e-3], T[0.0, 1.0e-3])
        on(h) = policy isa CUDAExecutionPolicy ? Phase6DRep((Octopus.CUDA.CuArray(a) for a in coordinate_arrays(h))...) : h
        rep = on(host())
        alone = on(Phase6DRep((a[2:2] for a in coordinate_arrays(host()))...))
        run = outcome(() -> @test_logs((:warn, r"non-finite"), match_mode=:any, execute!(TrackingTask((spec,); policy=policy), rep; turns=1)))
        execute!(TrackingTask((spec,); policy=policy), alone; turns=1)
        policy isa CUDAExecutionPolicy && Octopus.CUDA.synchronize()
        got = [Array(a) for a in coordinate_arrays(rep)]
        @testset let precision = T, backend = nameof(typeof(policy)), run = run isa Exception ? first(split(sprint(showerror, run), '\n')) : "completed"
            @test !(run isa Exception)
            @test count_dead(rep) == 1 && any(isnan, (g[1] for g in got))
            @test all(isequal(g[2], only(Array(a))) for (g, a) in zip(got, coordinate_arrays(alone)))
        end
    end
end
@testset "A misalignment of the identity compiles to the identity, bit for bit (simplification batch s2, unit U5)" begin
    # The owner's answer 4 at the simplification batch's second session (2026-12-11; docs/HANDOFF.md section 8):
    # the untouched check red only on misaligned markers, the round trip of the two frame changes. On the base
    # (7931719; history/simplification_batch_s2_2026_12_11_evidence/U5/out/u5_misaligned_marker_base.out) x_offset
    # = 1 cm moved x on 1867 of 2000 particles in Float64 and 1847 in Float32, a 1 mrad x pitch px on 1920 and 1917,
    # every case below some. `_misaligned_identity` (src/elements/misalignment.jl) now compiles them to the marker.
    O = Octopus
    probe(T) = (T[0.0, -0.0, 1.0e-3, -2.5e-4, T(Inf), NaN, 0.0, nextfloat(zero(T))],
                T[-0.0, 0.0, 2.0e-4, 1.2, -1.0e-4, 1.0e-5, -T(Inf), 0.0],
                T[1.0e-3, -0.0, -5.0e-4, 0.0, 1.0e-4, 0.0, NaN, -0.0],
                T[0.0, 0.0, 1.0e-4, 0.0, -2.0e-5, NaN, 0.0, 0.0],
                T[2.0e-3, -0.0, -1.0e-3, 0.0, 5.0e-3, 0.0, 0.0, -1.0e-3],
                T[1.0e-3, 0.0, -5.0e-4, 0.0, 0.0, -0.0, 0.0, 1.0e-4])
    function random_cols(T, n)
        rng = Xoshiro(20261211)
        return Tuple(T[s * randn(rng) for _ in 1:n] for s in (1.0e-3, 1.0e-4, 1.0e-3, 1.0e-4, 1.0e-2, 1.0e-3))
    end
    bitwise(a, b) = length(a) == length(b) && all(a[i] === b[i] for i in eachindex(a))
    cases = (("x_offset 1 cm", (; x_offset=1.0e-2)), ("x_offset 0.1 mm", (; x_offset=1.0e-4)),
             ("x_pitch 1 mrad", (; x_pitch=1.0e-3)), ("y_pitch 1 mrad", (; y_pitch=1.0e-3)),
             ("z_offset 1 mm", (; z_offset=1.0e-3)), ("roll 1.5", (; tilt=1.5)),
             ("all six, bmad", (; x_offset=1.0e-2, y_offset=-3.0e-3, z_offset=2.0e-3, x_pitch=1.0e-3, y_pitch=-2.0e-3, tilt=0.3)),
             ("all six, madx", (; x_offset=1.0e-2, y_offset=-3.0e-3, z_offset=2.0e-3, x_pitch=1.0e-3, y_pitch=-2.0e-3, tilt=0.3,
                                misalign_convention=:madx)))
    backends = CUDA_TESTS_ACTIVE ? (CPUThreadsExecutionPolicy(), CUDAExecutionPolicy()) : (CPUThreadsExecutionPolicy(),)
    CUDA_TESTS_ACTIVE || @test_skip "CUDA inactive: the device half of the misaligned identity is not exercised"
    # (a) every coordinate of every particle comes back bit for bit, the direct call and a task on each backend;
    #     a particle with no real ps (px = 1.2), which the frame change's guard killed, passes as an aligned marker
    #     lets it pass, and a signed zero keeps its sign.
    for T in (Float64, Float32), (label, kw) in cases, policy in backends
        spec = MarkerSpec{T}(; kw...)
        op = compile_runtime(spec)
        cols = (random_cols(T, 2000)..., )
        cols = Tuple(vcat(c, p) for (c, p) in zip(cols, probe(T)))
        on(c) = policy isa CUDAExecutionPolicy ? Phase6DRep((O.CUDA.CuArray(a) for a in c)...) : Phase6DRep((copy(a) for a in c)...)
        rep = on(cols)
        track!(rep, op, 2; policy=policy)
        policy isa CUDAExecutionPolicy && O.CUDA.synchronize()
        got = Tuple(Array(a) for a in coordinate_arrays(rep))
        moved = [count(i -> got[k][i] !== cols[k][i], eachindex(cols[k])) for k in 1:6]
        direct = [op((cols[k][i] for k in 1:6)...) === Tuple(cols[k][i] for k in 1:6) for i in eachindex(cols[1])]
        @testset let precision = T, case = label, backend = nameof(typeof(policy)), compiled = nameof(typeof(op)), moved = moved
            @test op isa O.Marker{Symplectic6DMap,T}
            @test all(iszero, moved)
            @test all(direct)
        end
    end
    # (b) the predicate is the op's declaration (`_tracks_as_identity`), never a list of kinds: every declaring
    #     runtime type is a registered kind's runtime with no length and no curvature in its schema, and its
    #     registry example is the identity on the probe; the BigFloat and dual forms take the same route.
    kinds = sort!(collect(keys(O.ELEMENT_META_BY_KIND)))
    fallback = which(O._tracks_as_identity, Tuple{Any})
    declaring = [S for S in O._concrete_octopus_subtypes(O.AbstractTrackOp) if which(O._tracks_as_identity, Tuple{S}) !== fallback]
    runtime_of(k) = (rt = O.ELEMENT_META_BY_KIND[k].runtime_type; rt isa Type ? rt : Union{})   # :line has none
    declared_kinds = [k for k in kinds if any(S -> runtime_of(k) !== Union{} && runtime_of(k) <: S, declaring)]
    @testset let declaring = declaring, declared_kinds = declared_kinds
        @test !isempty(declaring) && length(declared_kinds) >= length(declaring)
        @test all(S -> any(k -> runtime_of(k) !== Union{} && runtime_of(k) <: S, kinds), declaring)
        for k in declared_kinds
            params = keys(O.ELEMENT_META_BY_KIND[k].parameters)
            op = compile_runtime(example_spec(ElementSpec{k}))
            p = probe(Float64)
            @test !(:L in params) && !(:h in params)
            @test O._tracks_as_identity(op) && all(op((p[c][i] for c in 1:6)...) === Tuple(p[c][i] for c in 1:6) for i in eachindex(p[1]))
        end
    end
    @test compile_runtime(MarkerSpec(x_offset=big"1e-2", x_pitch=big"1e-3")) isa O.Marker{Symplectic6DMap,BigFloat}
    let d = ForwardDiff.Dual(1.0e-2, 1.0), op = compile_runtime(MarkerSpec(x_offset=d))
        @test op isa O.Marker && O._required_beam_eltype(op) === typeof(d)          # a dual beam is still required
        @test ForwardDiff.derivative(u -> compile_runtime(MarkerSpec(x_offset=u))(1.0e-3, 0.0, 0.0, 0.0, 0.0, 0.0)[1], 1.0e-2) == 0.0
    end
    # (c) what stays wrapped: a girder (a `CompositeLine` declares nothing, even of markers), a kind with a field
    #     or a length at zero, and the design roll (not a misalignment: its own wrap, `RefTilted`, kept)
    @test compile_runtime(BeamLine("U5G", MarkerSpec(), MarkerSpec(); x_offset=1.0e-2)) isa O.MisalignedElement{<:O.CompositeLine}
    @test compile_runtime(DriftSpec(L=0.0, x_offset=1.0e-2)) isa O.MisalignedElement
    @test compile_runtime(ThinMultipoleSpec(knl=(0.0,), x_offset=1.0e-2)) isa O.MisalignedElement
    @test compile_runtime(MarkerSpec(x_offset=1.0e-2, ref_tilt=0.01)) isa O.RefTilted{<:O.Marker}
    # (d) the parameters stay on the spec and in every record: the TOML snapshot, the knob wiring (a knob on the
    #     offset recompiles at its epoch, to the same identity), the convention still judged by name
    m = MarkerSpec(x_offset=1.0e-2, y_pitch=1.0e-3, name="U5M")
    lat = Lattice(BeamLine("U5L", m))
    back = getfield(only(line_entries(parse_machine(machine_toml(Machine(lat)))[:U5L].line)), :spec)
    @test getparam(back, :x_offset) == 1.0e-2 && getparam(back, :y_pitch) == 1.0e-3
    @test compile_runtime(m) isa O.Marker && getparam(m, :x_offset) == 1.0e-2
    @knob u5mis.dx = 1.0e-2
    km = MarkerSpec(x_offset=@knob_expr(u5mis.dx))
    @test O._has_knob_parameters(km) && compile_runtime(km) isa O.Marker
    set_knob!("u5mis.dx", 0.0)
    @test compile_runtime(km) isa O.Marker
    set_knob!("u5mis.dx", 1.0e-2)
    let bad = MarkerSpec(x_offset=1.0e-2)
        set_param!(bad, :misalign_convention, :middle)
        @test_throws ArgumentError compile_runtime(bad)
    end
    # (e) the linear map (`one_turn_matrix`) through a misaligned marker is the aligned line's, bit for bit
    line(mk) = (compile_runtime(QuadrupoleSpec(L=0.4, k1=0.5)), compile_runtime(mk), compile_runtime(DriftSpec(L=1.0)))
    @test one_turn_matrix(line(MarkerSpec(x_offset=1.0e-2, x_pitch=1.0e-3, tilt=0.3))).matrix ==
          one_turn_matrix(line(MarkerSpec())).matrix
end
@testset "Pole faces, the boosts' h and the chromatic drift are near their 256-bit results (plan step 8's rewrites)" begin
    # Plan step 8, the row "Rounding-class kernel rewrites: the small-quantity forms" (plan step 6's unit JC,
    # plan step 7's units SF and RC). Each kernel's Float64 and Float32 result on the point's beam (its first
    # 400 particles, inputs rounded to the precision first) against its OWN 256-bit evaluation, one pass, in
    # ulps of each coordinate's scale. On 7def736 (probes of unit KR, logs/bigerr_base_np400.log):
    # (a) a pole face's two maps turned px by the face angle and back, cancelling O(sin e) terms onto the O(px)
    #     result: 3585 ulps on the bend with faces of 0.1 rad, 8277 with every fringe and a quadrupole, 5711 on
    #     a quadrupole's face without a dipole (Float32 3005, 5919, 3549); now `_composed_px`.
    # (b) a field-free magnet's face pair, the identity in exact arithmetic, ran as two rotations: 8349 ulps of
    #     px at 0.1 rad, 48310 at 0.5; now left out at compile (`_face_pair_is_identity`).
    # (c) the boosts' `h0 = 1 + pz - ps` lost the small h: 1714 ulps of px's scale at 0.03 rad, 2859 at 0.05.
    # (d) the chromatic drift's `sqrt(1 - q) - 1`: 762 ulps of pz's scale (forward), 2049 forward and back.
    # Measured after: at most 33.1 (the bend with every fringe and a quadrupole at 0.1 rad) over (a) and (b),
    # 2.2 over (c) and 0.5 over (d), in both precisions; bounds four times that, rounded up to a power of two.
    # Fix unit FX-KR (the review's lead R1-8) added the faces with a RUNNING soft-edge quadrupole fringe and
    # restored the maps' increment in both terms of `_composed_px`: every face case at most 7.1 ulps of scale
    # since (the skew quadrupole with faces of 0.3 rad), the bound 128 -> 32.
    O = Octopus
    setprecision(BigFloat, 256) do
        npart = 400
        base = O._contract_default_initial_rep(npart, Float64)
        names = (:x, :px, :y, :py, :z, :pz)
        function worst(make)
            out = Float64[]
            for T in (Float64, Float32)
                opT = make(T); opB = make(BigFloat)
                vT = [opT((T(getfield(base, k)[i]) for k in names)...) for i in 1:npart]
                vB = [opB((BigFloat(T(getfield(base, k)[i])) for k in names)...) for i in 1:npart]
                for k in 1:6
                    scale = maximum(i -> abs(Float64(vB[i][k])), 1:npart)
                    d = maximum(i -> abs(BigFloat(vT[i][k]) - vB[i][k]), 1:npart)
                    push!(out, scale == 0 ? Float64(d) : Float64(d / BigFloat(eps(T(scale)))))
                end
            end
            return maximum(out)
        end
        mag(spec) = T -> T === BigFloat ? O._lattice_magnet(spec, Symplectic6DMap(), BigFloat) :
                                          compile_runtime(O._cross_backend_in_precision(spec, T))
        faces = (("sbend, pole faces 0.1", SBendSpec(L=1.1, angle=0.198, e1=0.1, e2=0.1, nst=4)),
                 ("sbend, pole faces 0.1, no fringe", SBendSpec(L=1.1, angle=0.198, e1=0.1, e2=0.1, bend_fringe=false)),
                 ("sbend, pole faces 0.1, every fringe, quadrupole", SBendSpec(L=1.1, angle=0.05, k1=0.2, e1=0.1, e2=0.1, fringe=:all, nst=2)),
                 ("sbend, pole faces and face curvature", SBendSpec(L=1.0, angle=0.1, nst=2, fringe=:all, e1=0.04, e2=0.03, fint1=0.5,
                                                                   fint2=0.4, hgap1=0.02, hgap2=0.025, hface1=0.1, hface2=-0.1, wedge_coeff=(1, 1))),
                 ("quadrupole, pole face 0.1, no dipole", QuadrupoleSpec(L=0.3, k1=1.2, e1=0.1)),
                 ("quadrupole, pole face 0.1, dipole 1e-9", QuadrupoleSpec(L=0.3, k1=1.2, kn=(1.0e-9,), e1=0.1)),
                 ("rbend of 1 rad", RBendSpec(L=1.0, angle=1.0)),
                 # a running soft-edge quadrupole fringe between the face maps (the review's lead R1-8, fix unit
                 # FX-KR): 7772 / 18950 / 23450 / 17110 ulps from the 256-bit result before its momentum update was
                 # written as an increment and `_composed_px` took the restored increment in both its terms; 5.5 / 6.9
                 # / 7.1 / 5.4 after (Float32 5.2 / 6.5 / 6.9 / 4.6)
                 ("quadrupole, pole faces 0.1, every fringe, soft edge", QuadrupoleSpec(L=0.3, k1=1.2, e1=0.1, e2=0.1, fringe=:all, va=0.03, vs=1.0e-4, nst=2)),
                 ("quadrupole, pole faces 0.49, every fringe, soft edge", QuadrupoleSpec(L=0.3, k1=1.2, e1=0.49, e2=0.45, fringe=:all, va=0.03, vs=1.0e-4, nst=2)),
                 ("skew quadrupole, pole faces 0.3, soft edge", QuadrupoleSpec(L=0.3, kn=(0.0, 1.2), ks=(0.0, 0.3), e1=0.3, e2=0.3, fringe=:all, va=0.03, vs=1.0e-4, nst=2)),
                 ("combined-function sbend, pole faces 0.49, soft edge", SBendSpec(L=1.1, angle=0.05, k1=0.2, e1=0.49, e2=0.49, fringe=:all, va=0.03, vs=1.0e-4, nst=2)),
                 ("combined-function sbend, pole faces 0.49, every fringe", SBendSpec(L=1.1, angle=0.05, k1=0.2, e1=0.49, e2=0.49, fringe=:all, nst=2)),
                 ("drift, pole faces 0.1", DriftSpec(L=0.5, e1=0.1, e2=0.1)),
                 ("drift, an entry pole face 0.5", DriftSpec(L=0.5, e1=0.5)))
        for (label, spec) in faces
            @testset let case = label, ulps = worst(mag(spec))
                @test ulps <= 32
            end
        end
        boost(B, angle) = T -> O._lorentz_boost(B, T, angle, NonSymplectic6DMap())
        for (label, make) in (("boost 0.03", boost(O.LorentzBoost, 0.03)), ("boost 0.05", boost(O.LorentzBoost, 0.05)),
                              ("inverse boost 0.03", boost(O.RevLorentzBoost, 0.03)), ("inverse boost 0.05", boost(O.RevLorentzBoost, 0.05)))
            @testset let case = label, ulps = worst(make)
                @test ulps <= 16
            end
        end
        chrom(T) = (x, px, y, py, z, pz) -> begin
            zo = zero(T)
            x, px, y, py, z, pz, _ = O._forward_virtual_drift(ChromaticDrift(), x, px, y, py, z, pz, zo)
            O._reverse_virtual_drift(ChromaticDrift(), x, px, y, py, z, pz, zo)
        end
        chrom_fwd(T) = (x, px, y, py, z, pz) -> O._forward_virtual_drift(ChromaticDrift(), x, px, y, py, z, pz, zero(T))[1:6]
        for (label, make) in (("chromatic drift, forward", chrom_fwd), ("chromatic drift, forward and back", chrom))
            @testset let case = label, ulps = worst(make)
                @test ulps <= 4
            end
        end
    end
end
@testset "The drift-kick body is near its 256-bit result on both backends (plan step 9b, unit DK)" begin
    # Plan step 9b unit DK (the rounding triage's design signal 2; docs/history/rounding_triage_2026_12_08.md):
    # under `bend_model = :drift_kick` the curved drift turns px by about sin(h d) and the dipole kick takes it
    # back, so the plain body rounded px at eps(sin(h d)) and x at eps(C2) against a beam of 1e-4: on 76e8c4a,
    # one pass on 2000 particles of the point's beam, Float64 / Float32 ulps of scale from the 256-bit result,
    # the triage's instance (faces 0.05, fint) px 2440 / 2260 and x 556 / 514, nst 1 px 1450 / 1230 and x 739 /
    # 589, order 4 at nst 3 px 6530 / 6330, a combined-function bend (k1 0.3, the curved potential) px 573 / 461
    # and x 584 / 443. The body now composes the drift's turn with the kick's design term in the design angle
    # (`_dk_design`, `_dk_drift`; docs/theory/lattice_hamiltonian_and_conventions.md, section 5.4): at most 6.8
    # ulps of scale on any coordinate over these instances on 2000 particles (x of the triage's instance,
    # Float32). Each arm (the CPU; CUDA where a device is visible, through `track!`) on the point's first 400
    # particles, inputs in the precision, against the 256-bit evaluation of the SAME instance (the precision's
    # element widened, `_cross_backend_in_precision`), every coordinate, in ulps of its scale; the bound is the
    # 400-particle measurement times four rounded up to a power of two (at most 7.8 on the CPU, the angle 1.0 in
    # one step in Float64, and 7.1 on the RTX 4500 Ada: 32). Red on 76e8c4a (the plain body), 16 of the 24 arms
    # beyond the bound: the triage's instance 1778 ulps of scale on the CPU and 1838 on CUDA in Float64, 2257 in
    # Float32; order 4 at nst 3 5170 on the CPU. Since 2026-12-11 the Float32 instance's reference rounds its
    # parameters through Float32 before it widens (the rounding simplification batch, unit U2): the Float32 arms
    # re-read against it moved by -0.41 to +0.14 ulps (CPU / CUDA, the combined-function bend 6.19 / 4.93 -> 5.78 /
    # 4.53, the largest move; U2/out/pins_base.out, pins_new.out); Float64 unchanged; the bound stands.
    O = Octopus
    cases = (("the triage's instance: angle 0.1, nst 4, faces 0.05, fint",
              SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick, e1=0.05, e2=0.05, fint1=0.5, hgap1=0.02)),
             ("nst 1, no fringe", SBendSpec(L=1.0, angle=0.1, nst=1, bend_model=:drift_kick, bend_fringe=false)),
             ("integrator order 4, nst 3", SBendSpec(L=1.0, angle=0.1, nst=3, integrator_order=4, bend_model=:drift_kick,
                                                     bend_fringe=false)),
             ("angle 1.0 in one step", SBendSpec(L=1.0, angle=1.0, nst=1, bend_model=:drift_kick, bend_fringe=false)),
             ("combined function, k1 0.3 (the curved potential)", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=4,
                                                                            bend_model=:drift_kick)),
             ("a curved multipole's K0 at the route's edge h/2", MultipoleSpec(L=1.0, h=0.1, kn=(0.05,), nst=4)))
    gpu = O._HAS_CUDA && O.CUDA.functional()
    setprecision(BigFloat, 256) do
        npart = 400
        for (label, spec) in cases, T in (Float64, Float32)
            specT = O._cross_backend_in_precision(spec, T)
            op = compile_runtime(specT)
            opB = compile_runtime(O._cross_backend_in_precision(specT, BigFloat))
            # the reference ran in 256 bits and the arm in T (fix unit FXR, the review's lead R1-6: a reference
            # that fell back to the arm's precision would pass the bound vacuously)
            @test typeof(opB).parameters[2] === BigFloat && precision(BigFloat) == 256 && typeof(op).parameters[2] === T
            base = O._contract_default_initial_rep(npart, T)
            arrays = coordinate_arrays(base)
            ref = [opB((BigFloat(a[i]) for a in arrays)...) for i in 1:npart]
            arms = Pair{String,Any}["CPU" => [op((a[i] for a in arrays)...) for i in 1:npart]]
            if gpu
                dev = O._contract_rep_for_backend(base, CUDABackend)
                track!(dev, (op,), 1; policy=CUDAExecutionPolicy())
                host = [Array(a) for a in coordinate_arrays(dev)]
                push!(arms, "CUDA" => [Tuple(host[k][i] for k in 1:6) for i in 1:npart])
            end
            for (arm, v) in arms
                ulps = maximum(1:6) do k
                    scale = maximum(i -> abs(Float64(ref[i][k])), 1:npart)
                    d = maximum(i -> abs(BigFloat(v[i][k]) - ref[i][k]), 1:npart)
                    scale == 0 ? Float64(d) : Float64(d / BigFloat(eps(T(scale))))
                end
                get(ENV, "OCTOPUS_DK_PRINT", "") == "1" && println("DK-MEASURE ", label, " ", T, " ", arm, " ", round(ulps; sigdigits=3))
                @testset let case = label, T = T, arm = arm, ulps = ulps
                    @test ulps <= 32
                end
            end
        end
    end
    gpu || @test_skip "CUDA device not available: the drift-kick body's device arm against its 256-bit result is not checked"
end
@testset "The drift-kick body is the plain body's map in exact arithmetic, at both integrator orders (plan step 9b, unit DK)" begin
    # The composed body (`BEND = :drift_kick`) only rewrites the plain body's rounding: every identity of
    # `_dk_drift`, `_dk_kick`, `_dk_curved_kick` and `_dk_design` is exact, so in 256 bits the two agree to
    # the series the kernels share. The plain body is the same compiled fields with `BEND = false` (the
    # generic `track_particle`: `_body_step`, the curved drift, and `_step_kick`). Measured, worst over the
    # point's first 400 particles, |composed - plain| over the coordinate's scale: below 2e-23 wherever the
    # drift turns less than 0.04 rad per step; 4.7e-20 at nst 1, 1.4e-19 at angle 0.5 and 2.4e-18 on PTC's
    # order-4 bend (`sbend_m4_n2`), the u^10 truncation of `_curv_vers`'s series (a Float64-grade series,
    # which the plain body evaluates in every drift and the composed one once per design); with that series
    # replaced by `2 sin^2(u/2)/h` in BigFloat every case below agrees to 3e-43 (the remaining series of
    # `_curv_sin_excess`). Bound 1e-17 of scale: a twentieth of a Float64 ulp, where a defect of the
    # rewrite (a term of the design dropped, a kick's constant counted twice) is of the size of the map.
    O = Octopus
    plain(op) = begin
        P = typeof(op).parameters
        # the same fields without the stored design (`DES === Nothing` iff `BEND === false`, plan step 9d)
        O.LatticeMagnet{P[1],P[2],P[3],P[4],P[5],P[6],P[7],P[8],false,Nothing}(
            (getfield(op, f) for f in fieldnames(typeof(op)) if f !== :design)..., nothing)
    end
    cases = (("the triage's instance", SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick, e1=0.05, e2=0.05,
                                                 fint1=0.5, hgap1=0.02)),
             ("nst 1", SBendSpec(L=1.0, angle=0.1, nst=1, bend_model=:drift_kick, bend_fringe=false)),
             ("nst 3", SBendSpec(L=1.0, angle=0.1, nst=3, bend_model=:drift_kick, bend_fringe=false)),
             ("order 4, nst 4", SBendSpec(L=1.0, angle=0.1, nst=4, integrator_order=4, bend_model=:drift_kick, bend_fringe=false)),
             ("order 4, nst 3", SBendSpec(L=1.0, angle=0.1, nst=3, integrator_order=4, bend_model=:drift_kick, bend_fringe=false)),
             ("angle 0.5", SBendSpec(L=1.0, angle=0.5, nst=4, bend_model=:drift_kick, bend_fringe=false)),
             ("h 0.1, b0 0.12", SBendSpec(L=1.0, h=0.1, b0=0.12, nst=4, bend_model=:drift_kick, bend_fringe=false)),
             ("combined function k1", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=4, bend_model=:drift_kick, bend_fringe=false)),
             ("combined function, order 4, k1 k2 and a skew quadrupole",
              SBendSpec(L=1.0, angle=0.1, k1=0.3, k2=2.0, ks=(0.0, 0.05), nst=3, integrator_order=4, bend_model=:drift_kick,
                        bend_fringe=false)),
             ("PTC's sbend_m4_n2", SBendSpec(L=1.1, h=0.18, b0=0.18, nst=2, integrator_order=4, bend_model=:drift_kick,
                                            bend_fringe=true)),
             ("a curved multipole with K0", MultipoleSpec(L=0.5, h=0.05, kn=(0.04, 0.3), nst=4)))
    setprecision(BigFloat, 256) do
        npart = 400
        base = coordinate_arrays(O._contract_default_initial_rep(npart, Float64))
        for (label, spec) in cases
            op = compile_runtime(O._cross_backend_in_precision(spec, BigFloat))
            # both maps in 256 bits (fix unit FXR, the review's lead R1-6)
            @test typeof(op).parameters[2] === BigFloat && precision(BigFloat) == 256
            ref = plain(op)
            a = [op((BigFloat(c[i]) for c in base)...) for i in 1:npart]
            b = [ref((BigFloat(c[i]) for c in base)...) for i in 1:npart]
            rel = maximum(1:6) do k
                scale = maximum(i -> abs(b[i][k]), 1:npart)
                d = maximum(i -> abs(a[i][k] - b[i][k]), 1:npart)
                scale == 0 ? Float64(d) : Float64(d / scale)
            end
            @testset let case = label, rel = rel
                @test typeof(op).parameters[9] === :drift_kick && typeof(ref).parameters[9] === false
                @test rel <= 1.0e-17
            end
        end
    end
end
@testset "The drift-kick body is decided at compile on its regime (plan step 9b, unit DK)" begin
    # `_dk_route`: a curved frame, no dipole in the exact map, a normal dipole K0 in the kick within
    # `_DK_ROUTE_KAPPA |h|` of h, and a design that exists. Both sides of the K0 switch are accurate (outside it
    # the plain body's px is of the size of (h - K0) L: at h = 0.1 the plain body at K0 = 0.0499 read 5.8 ulps
    # of scale, the composed one at K0 = 0.05 5.0), so the switch is a route, not a rounding class.
    O = Octopus
    route(spec) = typeof(compile_runtime(spec)).parameters[9]
    @test O._DK_ROUTE_KAPPA == 0.5
    @test route(SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick)) === :drift_kick
    @test route(SBendSpec(L=1.0, angle=0.1, nst=4)) === true
    @test route(SBendSpec(L=1.0, h=0.0, b0=0.1, nst=4, bend_model=:drift_kick)) === false     # a straight frame
    @test route(QuadrupoleSpec(L=0.5, k1=0.3, h=0.05, nst=2)) === false                       # no K0
    @test route(DriftSpec(L=0.5, h=0.05)) === false
    @test route(QuadrupoleSpec(L=0.5, kn=(0.05, 0.3), curved=true, nst=2)) === false          # curved = true at h = 0
    # the K0 switch, both sides of each end
    @test route(MultipoleSpec(L=1.0, h=0.1, kn=(0.05,), nst=4)) === :drift_kick
    @test route(MultipoleSpec(L=1.0, h=0.1, kn=(0.05 * (1 - 1.0e-6),), nst=4)) === false
    @test route(MultipoleSpec(L=1.0, h=0.1, kn=(0.15,), nst=4)) === :drift_kick
    @test route(MultipoleSpec(L=1.0, h=0.1, kn=(0.15 * (1 + 1.0e-6),), nst=4)) === false
    @test route(MultipoleSpec(L=1.0, h=0.1, kn=(-0.1,), nst=4)) === false
    # a design that does not exist keeps the plain body, whose on-axis particle dies. Plan step 9d unit O4 (a
    # deliberate update): the existence is read on the FULL-kick design, the step's own maps on the on-axis
    # particle (so it takes the kick's content, here a pure dipole `kn = (K0,)`): the kick `(1 + h X) K0` at
    # the design's X turns it past the plane at 2.4 rad in one step (as the constant-only design did) and now at
    # 1.6 rad too (X = 0.27 after the first half step, the kick 2.3 against sin(0.8) = 0.72), where the
    # constant-only design existed and the composed body killed the on-axis particle as the plain one does; the
    # design particle IS the on-axis particle, so a design that exists keeps it alive (1.0 rad in one step)
    @test !O._dk_design_exists(2.4, (2.4,), (0.0,), (), 1.0, 1, 2) && !O._dk_design_exists(1.6, (1.6,), (0.0,), (), 1.0, 1, 2)
    @test O._dk_design_exists(1.0, (1.0,), (0.0,), (), 1.0, 1, 2)
    infeasible = compile_runtime(SBendSpec(L=1.0, angle=2.4, nst=1, bend_model=:drift_kick))
    @test typeof(infeasible).parameters[9] === false && all(isnan, infeasible(0.0, 0.0, 0.0, 0.0, 0.0, 0.0))
    steep = compile_runtime(SBendSpec(L=1.0, angle=1.6, nst=1, bend_model=:drift_kick))
    @test typeof(steep).parameters[9] === false && all(isnan, steep(0.0, 0.0, 0.0, 0.0, 0.0, 0.0))
    feasible = compile_runtime(SBendSpec(L=1.0, angle=1.0, nst=1, bend_model=:drift_kick))
    @test typeof(feasible).parameters[9] === :drift_kick && all(isfinite, feasible(0.0, 0.0, 0.0, 0.0, 0.0, 0.0))
    # At the existence edge the route reads the design that is stored (plan step 9d fix unit FX2, the review's lead
    # R2-2): the route read existence in Float64 with the kernel's forms and `hstep = Float64(L) / nst`, the stored
    # design is formed in 256 bits from the element's own `L / nst`, and at one ulp of the edge the two disagreed:
    # the route admitted the body, its stored design died, and the compile of a valid magnet threw `MethodError:
    # Cannot convert Nothing to Float64` (the guard naming the case unreachable). The review's last admitted angle
    # of each edge (its probe edge_error.jl): each compiles, takes the drift-kick body exactly when the stored design
    # lives, and otherwise the plain body whose design dies (`_dk_design_dies`). Red on 2f4c92c: each a MethodError.
    for (T, order, nst, angle) in ((Float64, 4, 3, 2.3385353737873706), (Float32, 2, 3, 3.842865228652954),
                                   (Float32, 4, 3, 2.3385353088378906), (Float32, 4, 5, 3.8975589275360107))
        spec = O._cross_backend_in_precision(SBendSpec(L=1.0, angle=angle, nst=nst, integrator_order=order,
                                                       bend_model=:drift_kick, bend_fringe=false), T)
        op = try
            compile_runtime(spec)
        catch e
            e
        end
        @testset let T = T, order = order, nst = nst, angle = angle, compiled = !(op isa Exception)
            @test !(op isa Exception)
            if !(op isa Exception)
                bend = typeof(op).parameters[9]
                lives = O._dk_design_exists(op.h, op.kn, op.ks, op.psi, op.L, op.nst, order)
                @test bend === (lives ? :drift_kick : false)
                @test bend === :drift_kick ? all(isfinite, O._dk_body_design(T, op.h, op.kn, op.ks, op.psi, op.L, nst, order)[2:4]) :
                                             O._dk_design_dies(op)
            end
        end
    end
    # a design that dies reaches the guard that names it (`_design_round` keeps `nothing`)
    @test O._design_round(Float64, nothing) === nothing
    @test_throws "that `_dk_route` admitted died" O._dk_body_design(Float64, 2.4, (2.4,), (0.0,), (), 1.0, 1, 2)
    # the class reads the body's curvature, the same on both routes
    cls(spec) = O._cross_backend_rounding(compile_runtime(spec))
    @test cls(SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick)).regime ==
          cls(SBendSpec(L=1.0, angle=0.1, nst=4)).regime
end
@testset "The drift-kick body under the Forest-Ruth integrator is near its 256-bit result, its design taking the full kick (plan step 9d unit O4; plan step 9b fix unit FXR, R1-2)" begin
    # The review's lead R1-2 (plan step 9b): the drift-kick body's design took only the kicks' constant `-k K0`,
    # so at integrator order 4 the kicks' x-linear terms at the design's stations X_k (the gradient's `k1 X_k`,
    # the dipole's `h X_k K0`) stayed in the departure, O(1e-3) each with a net 5570 times smaller (k1 1.0, nst
    # 3), and the departure rounded at eps(1e-3) against a px of 4e-5. Fix unit FXR held that remainder at its
    # size here (plan step 9b). Plan step 9d unit O4 cures it: the design takes the FULL kick at its stations,
    # formed at compile in 256 bits (`_dk_body_design`, `_dk_design`), and the departure's kicks are divided
    # differences (`_dk_kick`, `_dk_curved_kick`), so no design-sized term enters `u`; z is a departure too
    # (`_dk_drift`). This testset now holds the body NEAR its 256-bit result: one pass of the point's first 400
    # particles, each arm (the CPU; CUDA where a device is visible, through `track!`) against the 256-bit
    # evaluation of the same instance (the precision's element widened), every coordinate in ulps of its scale;
    # the bound per case is four times its worst arm over both precisions, rounded up to a power of two. Measured
    # (unit O4, RTX 4500 Ada; Float64 CPU / CUDA, Float32 CPU / CUDA): k1 0.3 6.8 / 7.8, 8.4 / 7.6 (bound 64), k1
    # 1.0 at nst 3 7.8 / 7.0, 8.0 / 6.4 (32), at nst 2 5.6 / 5.2, 5.0 / 5.1 (32), the pure dipole at 0.6 rad per
    # step 3.6 / 4.0, 6.9 / 5.8 (32), k1 3 at nst 6 and 1.2 rad per pass (the grid's worst before) 11.3 / 12.0,
    # 16.8 / 12.6 (128), a curved multipole kn (0.1, 1, 5) 4.5 / 4.4, 8.2 / 6.8 (64). Red on 11fcb09 (the
    # constant-only design; the CPU arms, 7 of 12 beyond their bounds): k1 1.0 at nst 3 76 / 166, at nst 2 55 /
    # 86, k1 0.3 88 (Float32), the curved multipole 66 / 140. Re-read 2026-12-11 against the Float32 instance's
    # reference with its parameters rounded through Float32 (the rounding simplification batch, unit U2; Float64
    # unchanged; U2/out/pins_base.out, pins_new.out), Float32 CPU / CUDA: k1 0.3 8.31 / 7.44 (from 8.43 / 7.58), k1
    # 1.0 at nst 3 7.82 / 6.4 (7.98 / 6.4), at nst 2 unchanged, the pure dipole 4.02 / 2.63 (6.89 / 5.77: most of its
    # Float32 distance was the angle's rounding), k1 3 at nst 6 15.6 / 11.4 (16.8 / 12.6), its bound by the same rule
    # 64 (from 128: four times Float64's 12.0), the curved multipole unchanged.
    O = Octopus
    cases = (("k1 0.3, nst 3", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=3, integrator_order=4, bend_model=:drift_kick)),
             ("k1 1.0, nst 3", SBendSpec(L=1.0, angle=0.1, k1=1.0, nst=3, integrator_order=4, bend_model=:drift_kick)),
             ("k1 1.0, nst 2", SBendSpec(L=1.0, angle=0.1, k1=1.0, nst=2, integrator_order=4, bend_model=:drift_kick)),
             ("a pure dipole, 0.6 rad per step", SBendSpec(L=1.0, angle=1.2, nst=2, integrator_order=4, bend_model=:drift_kick)),
             ("k1 3, nst 6, 1.2 rad per pass", SBendSpec(L=1.0, angle=1.2, k1=3.0, nst=6, integrator_order=4, bend_model=:drift_kick)),
             ("a curved multipole kn (0.1, 1, 5)", MultipoleSpec(L=1.0, h=0.1, kn=(0.1, 1.0, 5.0), nst=3, integrator_order=4)))
    bounds = Dict("k1 0.3, nst 3" => 64, "k1 1.0, nst 3" => 32, "k1 1.0, nst 2" => 32, "a pure dipole, 0.6 rad per step" => 32,
                  "k1 3, nst 6, 1.2 rad per pass" => 64, "a curved multipole kn (0.1, 1, 5)" => 64)
    gpu = O._HAS_CUDA && O.CUDA.functional()
    setprecision(BigFloat, 256) do
        npart = 400
        for (label, spec) in cases, T in (Float64, Float32)
            specT = O._cross_backend_in_precision(spec, T)
            op = compile_runtime(specT)
            opB = compile_runtime(O._cross_backend_in_precision(specT, BigFloat))
            @test typeof(opB).parameters[2] === BigFloat && precision(BigFloat) == 256 && typeof(op).parameters[2] === T
            @test typeof(op).parameters[9] === :drift_kick && typeof(op).parameters[4] == 4
            base = O._contract_default_initial_rep(npart, T)
            arrays = coordinate_arrays(base)
            ref = [opB((BigFloat(a[i]) for a in arrays)...) for i in 1:npart]
            arms = Pair{String,Any}["CPU" => [op((a[i] for a in arrays)...) for i in 1:npart]]
            if gpu
                dev = O._contract_rep_for_backend(base, CUDABackend)
                track!(dev, (op,), 1; policy=CUDAExecutionPolicy())
                host = [Array(a) for a in coordinate_arrays(dev)]
                push!(arms, "CUDA" => [Tuple(host[k][i] for k in 1:6) for i in 1:npart])
            end
            for (arm, v) in arms
                ulps = maximum(1:6) do k
                    scale = maximum(i -> abs(Float64(ref[i][k])), 1:npart)
                    d = maximum(i -> abs(BigFloat(v[i][k]) - ref[i][k]), 1:npart)
                    scale == 0 ? Float64(d) : Float64(d / BigFloat(eps(T(scale))))
                end
                get(ENV, "OCTOPUS_DK_PRINT", "") == "1" && println("DK4-MEASURE ", label, " ", T, " ", arm, " ", round(ulps; sigdigits=3))
                @testset let case = label, T = T, arm = arm, ulps = ulps
                    @test ulps <= bounds[label]
                end
            end
        end
    end
    gpu || @test_skip "CUDA device not available: the order-4 drift-kick body's device arm against its 256-bit result is not checked"
end
@testset "The drift-kick body under the Forest-Ruth integrator is classed by its kick's content and its turn per step (plan step 9b fix unit FXR, R2-1 and R2-5)" begin
    # The second review pass on fix unit FXR's regime (`_DK_ORDER4_BOUND`): (R2-1) its edges read the NORMAL
    # gradient only, so a skew gradient, a skew dipole or a sextupole and beyond passed every edge and the class
    # claimed "measured, 32768" where the point's beam dies (k2 100 at 0.4 rad per step, an octupole of 2000) or
    # the drift-kick map turns sensitive (k1s 10 at 0.033 rad per step: 62990 / 170400 ulps of scale from exact);
    # such content is now UNMEASURED (`_ROUNDING_EDGE_DK_EXTRA_CONTENT`). (R2-5) it had upper edges only, so every
    # order-4 drift-kick body went from the curved body's 128 to 32768, the pure dipoles that measure within 18
    # (CPU against CUDA, c9d57f8's grid) included: the dipole alone keeps the curved body's class up to 0.07 rad
    # per body step (`_ROUNDING_EDGE_DK_DIPOLE_TURN`). Red on f362710: the pure dipoles read 32768 and the skew,
    # sextupole and octupole instances read measured.
    O = Octopus
    cls(spec) = O._cross_backend_rounding(compile_runtime(spec))
    dk(; kw...) = SBendSpec(; L=1.0, integrator_order=4, bend_model=:drift_kick, kw...)
    curved_body = cls(SBendSpec(L=1.0, angle=0.1, nst=3, integrator_order=4)).regime
    @test O._ROUNDING_EDGE_DK_EXTRA_CONTENT == 0 && O._ROUNDING_EDGE_DK_DIPOLE_TURN == 0.07
    # the dipole alone at small turns per body step: the curved body's class, 128 in both precisions
    for (label, spec) in (("unit DK's order-4 row, 0.0225 rad per body step", dk(angle=0.1, nst=3)),
                          ("an ESR-like bend, 0.0011 rad per body step", SBendSpec(L=5.6, angle=0.0131, nst=8, integrator_order=4,
                                                                                  bend_model=:drift_kick)),
                          ("0.1 rad in one step (0.068 per body step)", dk(angle=0.1, nst=1)),
                          ("with pole faces", dk(angle=0.1, nst=3, e1=0.05, e2=0.05)))
        c = cls(spec)
        @testset let case = label, regime = c.regime
            @test typeof(compile_runtime(spec)).parameters[9] === :drift_kick
            @test c.measured && c.ulp_bound == 128 && c.ulp_bound_float32 == 128
            @test label == "with pole faces" || c.regime == curved_body
        end
    end
    # the dipole above the turn edge, and a normal gradient at any strength: the regime's measured bound
    for (label, spec) in (("a pure dipole at 0.135 rad per body step", dk(angle=0.6, nst=3)),
                          ("a pure dipole at 0.405 rad per body step", dk(angle=1.2, nst=2)),
                          ("k1 0.03", dk(angle=0.1, k1=0.03, nst=3)), ("k1 1.0 (R1-2)", dk(angle=0.1, k1=1.0, nst=3)))
        c = cls(spec)
        @testset let case = label
            @test c.measured && c.ulp_bound == O._DK_ORDER4_BOUND && occursin("Forest-Ruth", c.regime)
        end
    end
    # content beyond the dipole and a normal gradient: UNMEASURED, wherever the other edges stand
    for (label, spec) in (("a skew gradient k1s 1", dk(angle=0.3, k1s=1.0, nst=3)),
                          ("a skew gradient k1s 10 (sensitive)", dk(angle=0.1, k1s=10.0, nst=3)),
                          ("a skew dipole", dk(angle=0.1, nst=3, ks=(1.0e-3,))),
                          ("a sextupole k2 5", dk(angle=0.1, k2=5.0, nst=3)),
                          ("a sextupole k2 100 (the beam dies)", dk(angle=1.2, k2=100.0, nst=3)),
                          ("an octupole (the beam dies)", dk(angle=1.2, nst=2, kn=(0.0, 0.0, 0.0, 2000.0))),
                          ("a pure dipole with a sextupole at 0.0225 rad per body step", dk(angle=0.1, k2=0.5, nst=3)))
        c = cls(spec)
        # plan step 9d unit O4 (a deliberate update): the route's existence is read on the full-kick design,
        # whose particle the octupole of 2000 turns past the plane at 0.6 rad per step, so that magnet compiles
        # to the plain body, which kills its on-axis particle too: still UNMEASURED (`_dk_design_dies`)
        route = label == "an octupole (the beam dies)" ? false : :drift_kick
        @testset let case = label
            @test typeof(compile_runtime(spec)).parameters[9] === route
            @test !c.measured
            @test route !== false || (O._dk_design_dies(compile_runtime(spec)) && occursin("beyond its measured range", c.regime))
        end
    end
    # an order-4 magnet in the window whose full-kick design does not exist compiles to the plain body, whose
    # on-axis particle dies as the design's does: the drift-kick body's UNMEASURED class (plan step 9d unit O4;
    # until then such a magnet whose constant-only design existed took the drift-kick body and the regime's bound,
    # its beam dead: FXR's 0.8 rad in one step), while one whose design exists keeps its measured class
    for (label, spec, dies) in (("0.8 rad in one step", dk(angle=0.8, nst=1), true),
                                ("an octupole of 2000 at 0.6 rad per step", dk(angle=1.2, nst=2, kn=(0.0, 0.0, 0.0, 2000.0)), true),
                                ("0.8 rad in two steps", dk(angle=0.8, nst=2), false))
        op = compile_runtime(spec)
        c = cls(spec)
        @testset let case = label
            @test (typeof(op).parameters[9] === false) == dies && O._dk_design_dies(op) == dies
            @test c.measured == !dies
            @test !dies || occursin("beyond its measured range", c.regime)
        end
    end
    # the turn edge from its constant, both sides (the table's rows), in both precisions
    for T in (Float64, Float32)
        rows = [r for r in O._cross_backend_regime_instances(T) if r.edge !== nothing && r.edge[1] === :_ROUNDING_EDGE_DK_DIPOLE_TURN]
        inside = only(r for r in rows if r.edge[2] === :inside)
        outside = only(r for r in rows if r.edge[2] === :outside)
        ci, co = O._tracked_rounding_class(inside.element), O._tracked_rounding_class(outside.element)
        @testset let T = T
            @test ci.measured && ci.ulp_bound == 128 && ci.regime == curved_body
            @test co.measured && co.ulp_bound == O._DK_ORDER4_BOUND
        end
    end
end
@testset "The drift-kick body has a measured regime at integrator order 2, and no drift-kick class covers a beam whose on-axis particle is lost or leaves the survival edge (plan step 9d fix unit FX1, R2-1 and R2-4)" begin
    # The second review pass of plan step 9d. (R2-1) At integrator order 2 (the default) the drift-kick body read the
    # curved body's 128, which CPU against CUDA violated on living beams up to 12 times (each backend as far from its
    # 256-bit result: category B, pre-existing since plan step 9b); since fix unit FX1 it has a measured regime of its
    # own (`_DK_ORDER2_BOUND`, read from FX1's grid with survival first). (R2-4) Inside every edge of the order-4
    # regime, and in the curved body's class at order 2, the class point's beam could die within the class's 3 turns
    # while the class read measured (a kick dipole off the curvature, g = 0 at a large turn per step, a defocusing
    # gradient carrying the drift-kick model's own on-axis particle off): every drift-kick class now reads the
    # on-axis particle's survival first (`_ROUNDING_EDGE_DK_DESIGN_DEPARTURE`) and the regimes the kick dipole's
    # mismatch (`_ROUNDING_EDGE_DK_DIPOLE_MISMATCH`), and an order-2 magnet in the window whose design dies is
    # UNMEASURED as at order 4. Red on 2f4c92c: every instance below read a measured class there (order 2: the curved
    # body's 128; order 4: 8192), the R2-1 instance's CPU-CUDA reading violated it.
    O = Octopus
    cls(spec) = O._cross_backend_rounding(compile_runtime(spec))
    dk(; kw...) = SBendSpec(; L=1.0, bend_model=:drift_kick, kw...)
    @test O._ROUNDING_EDGE_DK_DESIGN_DEPARTURE == 0.4 && O._ROUNDING_EDGE_DK_DIPOLE_MISMATCH == 0.001
    @test O._ROUNDING_EDGE_DK_ORDER2_PASS == 1.0 && O._ROUNDING_EDGE_DK_ORDER2_DIPOLE_TURN == 0.05
    @test O._DK_ORDER2_BOUND == 8192 && O._DK_ORDER2_BOUND_FLOAT32 == 8192 && O._DK_ORDER4_BOUND_FLOAT32 == 8192
    # R2-1's instance: the order-2 regime, measured, its bound in both precisions; CPU against CUDA it violates the
    # curved body's 128 it read until FX1 (752 / 1192 ulps of px's scale at 10000 particles) within its new bound
    r21 = dk(angle=0.3, k1=1.0, nst=6)
    for T in (Float64, Float32)
        spec = O._cross_backend_in_precision(r21, T)
        c = cls(spec)
        @testset let T = T
            @test c.measured && O._cross_backend_bound(c, T) == 8192 && occursin("second-order integrator", c.regime)
            if CUDA_TESTS_ACTIVE
                op = compile_runtime(spec)
                base = O._contract_default_initial_rep(2000, T)
                host, dev = deepcopy(base), O._contract_rep_for_backend(base, O.CUDABackend)
                track!(host, (op,), c.turns; policy=CPUThreadsExecutionPolicy())
                track!(dev, (op,), c.turns; policy=O.CUDAExecutionPolicy())
                ag = O._cross_backend_agreement(host, dev)
                @test ag.px.ulps_of_scale > 128 && isempty(O._cross_backend_violations(c, ag))
            end
        end
    end
    CUDA_TESTS_ACTIVE || @test_skip "CUDA device not available: R2-1's order-2 instance is not measured CPU against CUDA here (the class testset measures its table row)"
    # the order-2 regime's edges read their order's values: a pure dipole up to 0.05 rad per body step keeps the
    # curved body's class, above it the regime; the frame's turn per pass up to 1 rad
    curved_body = cls(SBendSpec(L=1.0, angle=0.1, nst=4)).regime
    @test cls(dk(angle=0.1, nst=4)).regime == curved_body                               # 0.0125 rad per body step
    @test cls(dk(angle=0.6, nst=3)).ulp_bound == O._DK_ORDER2_BOUND                    # 0.1 rad per body step
    @test cls(dk(angle=1.0, k1=0.3, nst=4)).measured && !cls(dk(angle=1.2, k1=0.3, nst=6)).measured
    # every instance below loses its beam within the class's 3 turns (CPU, 2000 particles of the point's beam) and
    # reads a class outside every measured regime, its on-axis particle lost or carried off, or its design dead
    dead = (("order 2, k1 -3 at 0.1 rad per body step (the point's beam dies at its third turn)", dk(angle=0.6, k1=-3.0, nst=3)),
            ("order 2, k1 -2 in one step", dk(angle=0.3, k1=-2.0, nst=1)),
            ("order 2, g near 0 at 0.7 rad per body step", dk(angle=1.4, k1=-2.0, nst=1)),
            ("order 2, K0 0.6 h with k1 -2", MultipoleSpec(L=1.0, h=0.3, kn=(0.18, -2.0), nst=2)),
            ("order 2, a dead design in the window (the plain body)", MultipoleSpec(L=1.0, h=1.0, kn=(1.5,), nst=1)),
            ("order 4, K0 1.45 h (R2-4 a)", MultipoleSpec(L=1.0, h=0.5, kn=(0.725, -0.8), nst=3, integrator_order=4)),
            ("order 4, g = 0 at 1 rad in one step (R2-4 b)", dk(angle=1.0, k1=-1.0, nst=1, integrator_order=4)),
            ("order 4, g = 0 at 1.19 rad in one step (R2-4 b)", dk(angle=1.19, k1=-1.4161, nst=1, integrator_order=4)),
            ("order 4, q 0.2499 at 0.6 rad per step (R2-4 c)", dk(angle=1.2, k1=0.2499 / 0.15 - 1.44, nst=2, integrator_order=4)),
            ("order 4, K0 0.6 h with k1 -3 at 0.022 rad per body step", MultipoleSpec(L=1.0, h=0.1, kn=(0.06, -3.0), nst=3, integrator_order=4)))
    for (label, spec) in dead
        op = compile_runtime(spec)
        c = O._cross_backend_rounding(op)
        rep = O._contract_default_initial_rep(2000, Float64)
        track!(rep, (op,), c.turns; policy=CPUThreadsExecutionPolicy())
        @testset let case = label
            @test count(!isfinite, coordinate_arrays(rep)[1]) > 0
            @test !c.measured && occursin("beyond its measured range", c.regime)
            @test O._dk_design_dies(op) || O._dk_design_departure(op, 3) > O._ROUNDING_EDGE_DK_DESIGN_DEPARTURE
        end
    end
    # a kick dipole off the curvature with a gradient, on a LIVING beam: under Forest-Ruth at K0 = h/2 (angle 1.2,
    # nst 8, k1 2) CPU against CUDA read 38432 / 35840 ulps of scale on FX1's grid against the regime's 8192, at the
    # 0.001 h edge it reads as at K0 = h: UNMEASURED beyond the mismatch edge, measured within it
    @test !cls(MultipoleSpec(L=1.0, h=1.2, kn=(0.6, 2.0), nst=8, integrator_order=4)).measured
    @test cls(MultipoleSpec(L=1.0, h=0.1, kn=(0.1 * (1 + 0.999e-3), 1.0), nst=3, integrator_order=4)).measured
    @test !cls(MultipoleSpec(L=1.0, h=0.1, kn=(0.1 * (1 + 1.001e-3), 1.0), nst=3, integrator_order=4)).measured
    # the dipole alone below its turn edge keeps the curved body's class at any K0 in the window (pure dipoles off h
    # read within the curved body's 128 on FX1's grid), its survival read first
    @test cls(MultipoleSpec(L=1.0, h=0.1, kn=(0.05,), nst=4)).regime == curved_body
end
@testset "A parameter derivative passes the drift-kick route on the route its primal takes (plan step 9b fix unit FXR, R1-1)" begin
    # The review's lead R1-1: `_dk_route` and `_dk_design_exists` read `Float64(real(x))`, which has no method
    # for a ForwardDiff dual, so from unit DK (c36f783) a parameter derivative through every curved magnet with
    # b0 = 0 and a kick (a `:drift_kick` bend, every MAD-X-translated bend among them; a curved quadrupole with
    # no K0, whose route check runs before `iszero(K0)`; a curved multipole) failed to compile with
    # `MethodError: no method matching Float64(::ForwardDiff.Dual...)`, where 76e8c4a differentiated. The route
    # is now read on the primal (`_primal`, the ForwardDiff rules' method strips the partials), so a dual
    # element takes the route of its Float64 evaluation, including at a tie of the K0 window (h = 1, K0 = 1.5:
    # `|h - K0| == |h|/2` exactly, where ForwardDiff 1.x's `<=` would read the partials and send a dual of
    # partial +1 to the plain body). Each case: the route of the Float64 element, of duals of partial +1 and -1
    # and of a complex step, all equal; the dual's value equal to the Float64 evaluation (the same arithmetic);
    # the derivative of x, px and z against a central difference of step 1e-6 |p| (measured within 9.1e-5 of
    # a derivative of 1e-8 and 1.5e-7 elsewhere relative, about 1e-12 absolute: the difference's own error,
    # so bound 1e-9 + 1e-6 |d|) and against a complex step of 1e-20 (measured within 3.5e-15 relative: bound
    # 1e-13 relative). Red on c9d57f8: every drift-kick and curved quadrupole case a MethodError.
    O = Octopus
    u0 = (1.0e-3, 2.0e-4, 5.0e-4, 1.0e-4, 1.0e-2, 3.0e-3)
    route(el) = typeof(el).parameters[9]
    cases = (("drift-kick bend, the angle (K0 = h)", p -> SBendSpec(L=1.0, angle=p, nst=4, bend_model=:drift_kick), 0.1, :drift_kick),
             ("drift-kick bend at order 4, k1", p -> SBendSpec(L=1.0, angle=0.1, k1=p, nst=3, integrator_order=4,
                                                              bend_model=:drift_kick), 0.3, :drift_kick),
             ("drift-kick bend, h off K0 = 0.1", p -> SBendSpec(L=1.0, h=p, b0=0.1, nst=4, bend_model=:drift_kick), 0.12, :drift_kick),
             ("curved multipole, K0 at the window's inner edge h/2", p -> MultipoleSpec(L=1.0, h=0.1, kn=(p,), nst=4), 0.05, :drift_kick),
             ("curved multipole, K0 under the window", p -> MultipoleSpec(L=1.0, h=0.1, kn=(p,), nst=4), 0.0499, false),
             ("curved multipole, K0 at the window's outer edge, a tie", p -> MultipoleSpec(L=0.1, h=1.0, kn=(p,), nst=4), 1.5, :drift_kick),
             ("curved multipole, K0 over the window", p -> MultipoleSpec(L=0.1, h=1.0, kn=(p,), nst=4), 1.5001, false),
             ("curved quadrupole without K0, k1", p -> QuadrupoleSpec(L=0.5, k1=p, h=0.05, nst=2), 0.1, false),
             ("curved quadrupole with K0, k1", p -> QuadrupoleSpec(L=0.5, k1=p, h=0.05, kn=(0.05,), nst=2), 0.1, :drift_kick),
             ("curved multipole at order 4 (the curved potential), k2", p -> MultipoleSpec(L=1.0, h=0.1, kn=(0.1, 0.2, p), nst=4,
                                                                                     integrator_order=4), 2.0, :drift_kick))
    for (label, f, p0, expected) in cases, k in (1, 2, 5)
        g(p) = compile_runtime(f(p))(u0...)[k]
        routes = (route(compile_runtime(f(p0))), route(compile_runtime(f(ForwardDiff.Dual(p0, 1.0)))),
                  route(compile_runtime(f(ForwardDiff.Dual(p0, -1.0)))), route(compile_runtime(f(complex(p0, 1.0e-20)))))
        d = ForwardDiff.derivative(g, p0)
        δ = 1.0e-6 * abs(p0)
        fd = (g(p0 + δ) - g(p0 - δ)) / (2δ)
        cs = imag(compile_runtime(f(complex(p0, 1.0e-20)))(complex.(u0)...)[k]) / 1.0e-20
        @testset let case = label, coordinate = k
            @test all(==(expected), routes)
            @test ForwardDiff.value(g(ForwardDiff.Dual(p0, 1.0))) == g(p0)
            @test d != 0 && abs(d - fd) <= 1.0e-9 + 1.0e-6 * abs(d)
            @test abs(d - cs) <= 1.0e-13 * abs(d)
        end
    end
    # the primal of a nested dual (a second derivative) is its innermost value
    @test O._primal(ForwardDiff.Dual(ForwardDiff.Dual(0.25, 1.0), 2.0)) === 0.25 && O._primal(0.25f0) === 0.25f0
    d2 = ForwardDiff.derivative(p -> ForwardDiff.derivative(q -> compile_runtime(SBendSpec(L=1.0, angle=q, nst=4,
                                     bend_model=:drift_kick))(u0...)[2], p), 0.1)
    @test isfinite(d2) && d2 != 0
end
@testset "The large-step warning fires on the survival criterion C3o, not on the design term: R1-1's silent losses warn, its survivors do not (simplification batch unit U6)" begin
    # The owner's answer 1 of 2026-12-11 (docs/design/rounding_simplification.md, section 7; the simplification
    # batch's unit U6): the order-4 drift-kick warning's trigger is a survival criterion judged against the `:exact`
    # twin, C3o: a probe (1e-4, 0, 1e-4, 0) lost within 30 passes of the magnet repeated alone while the twin (its
    # kick's dipole moved into the exact map, b0 + K0) keeps it at least twice as long; the remedy is the smallest
    # nst at which C3o is silent. Plan step 9d's review lead R1-1 (one element repeated, the twin as control) found
    # the design term q = |g| |h - b0| (L/nst)^3 > 0.25 silent on three losses and warning on two survivors, and its
    # nst bringing q inside while the beam still died. Red on 65d772b (the q trigger): the three silent, the two
    # warned, the remedy of 1.2 rad in one step 2 (lost at pass 4 there) where C3o names 3.
    mk(; angle, k1 = 0.0, nst, model = :drift_kick) =
        SBendSpec(L = 1.0, angle = angle, k1 = k1, nst = nst, integrator_order = 4, bend_model = model, bend_fringe = false)
    dkwarnings(spec) = filter(l -> l.level == Base.CoreLogging.Warn && startswith(string(l.id), "lattice_dk_large_step"),
                              Test.collect_test_logs(() -> compile_runtime(spec))[1])
    function lost_at(op, n)
        v = (1.0e-4, 0.0, 1.0e-4, 0.0, 0.0, 0.0)
        for k in 1:n
            v = op(v...)
            (all(isfinite, v) && abs(v[1]) <= 1 && abs(v[3]) <= 1) || return k
        end
        return 0
    end
    # R1-1's three silent losses: q = 0 (the kick's gradient on the design vanishes), q 0.216 in one step, q 0.216 at
    # nst 2; each lost by the drift-kick model at the pass R1-1 read while the `:exact` twin keeps it 100 passes
    for (angle, k1, nst, pass) in ((1.0, -1.0, 1, 3), (0.6, 0.0, 1, 8), (1.2, 0.0, 2, 4))
        @testset let case = (; angle, k1, nst)
            @test lost_at(compile_runtime(mk(; angle, k1, nst)), 100) == pass
            @test lost_at(compile_runtime(mk(; angle, k1, nst, model = :exact)), 100) == 0
            w = dkwarnings(mk(; angle, k1, nst))
            @test length(w) == 1
            @test !isempty(w) && w[1].kwargs[:lost_pass] == pass && w[1].kwargs[:twin_pass] == 0
        end
    end
    # R1-1's two warned survivors (q 0.272 and 0.288): the drift-kick model keeps the probe 100 passes (the second
    # outlives its `:exact` twin, lost at pass 17): silent
    for (angle, k1) in ((0.8, -0.3), (0.8, -1.0))
        @testset let case = (; angle, k1)
            @test lost_at(compile_runtime(mk(; angle, k1, nst = 1)), 100) == 0
            @test isempty(dkwarnings(mk(; angle, k1, nst = 1)))
        end
    end
    @test lost_at(compile_runtime(mk(; angle = 0.8, k1 = -1.0, nst = 1, model = :exact)), 100) == 17
    # the remedy: 1.2 rad in one step names nst 3, the smallest step count at which C3o is silent (q named 2, where
    # the probe is lost at pass 4 and the twin keeps it), and at 3 the probe lives 100 passes
    w = dkwarnings(mk(; angle = 1.2, nst = 1))
    @test length(w) == 1 && w[1].kwargs[:nst_needed] == 3
    @test occursin("nst >= 3", string(w[1].message)) && occursin("bend_model = :exact", string(w[1].message))
    @test lost_at(compile_runtime(mk(; angle = 1.2, nst = 2)), 100) == 4 && !isempty(dkwarnings(mk(; angle = 1.2, nst = 2)))
    @test lost_at(compile_runtime(mk(; angle = 1.2, nst = 3)), 100) == 0 && isempty(dkwarnings(mk(; angle = 1.2, nst = 3)))
end
@testset "An order-4 drift-kick body whose probe its exact twin outlives warns at compile, names the nst that silences it, once per magnet (plan step 9d, its trigger since unit U6)" begin
    # The owner's answer 2 at plan step 9d's interview (2026-12-10): a drift-kick body under the Forest-Ruth
    # integrator that loses its beam where `bend_model = :exact` keeps it, the run reporting only particles "lost
    # with no aperture responsible", warns at compile, names a remedy nst and never refuses. Its trigger since the
    # simplification batch's unit U6 (the owner's answer 1 of 2026-12-11) is the survival criterion C3o, the
    # testset above; this one holds the scope, the message, the claim at the consumer and the memo. Re-pointed by
    # U6 from the design term q = |g| |h - b0| (L/nst)^3 > 0.25: the four warned instances keep their remedies (the
    # pass each is lost at replaces q), angle 0.6 in one step (q 0.216, "inside the edge", silent until U6) warns and
    # moved to the testset above, the plain body outside `_dk_route`'s window names nst 4 (q named 2), the split
    # dipole keeps nst 2. Red before plan step 9d: no warning at all.
    O = Octopus
    mk(; angle, k1 = 0.0, nst, order = 4, model = :drift_kick) =
        SBendSpec(L = 1.0, angle = angle, k1 = k1, nst = nst, integrator_order = order, bend_model = model, bend_fringe = false)
    dkwarnings(spec) = filter(l -> l.level == Base.CoreLogging.Warn && startswith(string(l.id), "lattice_dk_large_step"),
                              Test.collect_test_logs(() -> compile_runtime(spec))[1])
    v0 = (1.0e-4, 0.0, 1.0e-4, 0.0, 0.0, 0.0)
    passes(op, n) = (v = v0; for _ in 1:n; v = op(v...); end; v)
    for (angle, k1, nst, need, lost, twin) in ((0.8, 0.0, 1, 2, 1, 0), (1.0, 0.0, 1, 2, 1, 0), (1.2, 0.3, 2, 3, 2, 18),
                                               (0.6, 0.3, 1, 2, 2, 19))
        w = dkwarnings(mk(; angle, k1, nst))
        @test length(w) == 1
        @test w[1].kwargs[:nst_needed] == need && w[1].kwargs[:lost_pass] == lost && w[1].kwargs[:twin_pass] == twin
        @test occursin("nst >= $need", string(w[1].message)) && occursin("bend_model = :exact", string(w[1].message))
        @test occursin("at pass $lost", string(w[1].message))
        # the claim the warning makes, at the consumer: the beam dies here, `:exact` keeps it, the named nst keeps it
        @test any(isnan, passes(compile_runtime(mk(; angle, k1, nst)), 3))
        @test all(isfinite, passes(compile_runtime(mk(; angle, k1, nst, model = :exact)), 3))
        @test isempty(dkwarnings(mk(; angle, k1, nst = need)))
        @test all(isfinite, passes(compile_runtime(mk(; angle, k1, nst = need)), 3))
    end
    # silent: the same 0.8 rad in one step at order 2, whose probe and beam live (in the warning's scope since the
    # simplification batch's second session, unit U7: the testset below), `:exact`, a dipole whose probe lives (0.2
    # rad in one step), a straight quadrupole of a large gradient at order 4
    @test isempty(dkwarnings(mk(; angle = 0.8, nst = 1, order = 2)))
    @test isempty(dkwarnings(mk(; angle = 0.8, nst = 1, model = :exact)))
    @test isempty(dkwarnings(mk(; angle = 0.2, nst = 1)))
    @test isempty(dkwarnings(QuadrupoleSpec(L = 1.0, k1 = 3.0, nst = 1, integrator_order = 4)))
    # the plain drift-kick body outside `_dk_route`'s window (h = 1, K0 = 2.0: |h - K0| > |h|/2) warns alike: lost at
    # pass 1, its twin (b0 = 2, a field twice the curvature) at pass 2, the margin met; silent from nst 4
    w = dkwarnings(MultipoleSpec(L = 1.0, h = 1.0, kn = (2.0,), nst = 1, integrator_order = 4))
    @test typeof(compile_runtime(MultipoleSpec(L = 1.0, h = 1.0, kn = (2.0,), nst = 1, integrator_order = 4))).parameters[9] === false
    @test length(w) == 1 && w[1].kwargs[:nst_needed] == 4 && w[1].kwargs[:lost_pass] == 1 && w[1].kwargs[:twin_pass] == 2
    # every number type is judged on its Float64 magnet: a dual, a complex step, a Float32 and a BigFloat element of
    # the same values warn as the Float64 element does (the dual's primal, never a dual key)
    for spec in (mk(; angle = ForwardDiff.Dual(0.8, 1.0), nst = 1), mk(; angle = complex(0.8, 1.0e-20), nst = 1),
                 mk(; angle = big(0.8), nst = 1),
                 SBendSpec{Float32}(L = 1.0, angle = 0.8, nst = 1, integrator_order = 4, bend_model = :drift_kick, bend_fringe = false))
        w = dkwarnings(spec)
        @test length(w) == 1 && w[1].kwargs[:nst_needed] == 2 && w[1].kwargs[:lost_pass] == 1
    end
    # a b0 in the exact map beside the kick's dipole does not silence it (plan step 9d's review lead R1-2: b0 =
    # 1e-12 h compiles to the exact bend's body, was silent, and its beam is lost on the first pass); nor does a
    # dual b0 of value 0, which compiles to the bend (`bend = !(b0 == 0)` read on the dual, deliberately)
    for b0 in (1.0e-12 * 0.8, ForwardDiff.Dual(0.0, 1.0))
        spec = MultipoleSpec(L = 1.0, h = 0.8, b0 = b0, kn = (0.8,), nst = 1, integrator_order = 4)
        @test typeof(compile_runtime(spec)).parameters[9] === true
        w = dkwarnings(spec)
        @test length(w) == 1 && w[1].kwargs[:nst_needed] == 2
    end
    @test any(isnan, passes(compile_runtime(MultipoleSpec(L = 1.0, h = 0.8, b0 = 1.0e-12 * 0.8, kn = (0.8,), nst = 1,
                                                          integrator_order = 4)), 3))
    # but a dipole field ERROR on an `:exact` bend (b0 = h, kn[1] far below h/2) is no drift-kick body: silent, as the
    # same bend without the error is (plan step 9d's review lead R2-3: 6922bcf warned on kn[1] = 1e-6 and advised
    # the `:exact` model the bend already used); under C3o its twin (b0 = h + kn[1]) loses the probe with it
    for err in (0.0, 1.0e-6, -1.0e-4)
        @test isempty(dkwarnings(SBendSpec(L = 1.0, angle = 1.2, k1 = 1.0, kn = (err,), nst = 1, integrator_order = 4,
                                           bend_fringe = false)))
    end
    # a dipole split between the exact map and the kick (lead R2-11: b0 = 0.55 h, K0 = 0.45 h at 1.2 rad in one
    # step, the class point's beam lost at 3 passes where the `:exact` twin lives; 19e564e's |K0| >= |h|/2 had
    # silenced it) warns: the probe lost at pass 2, the twin keeping it
    w = dkwarnings(MultipoleSpec(L = 1.0, h = 1.2, b0 = 0.55 * 1.2, kn = (0.45 * 1.2,), nst = 1, integrator_order = 4))
    @test length(w) == 1 && w[1].kwargs[:nst_needed] == 2 && w[1].kwargs[:lost_pass] == 2 && w[1].kwargs[:twin_pass] == 0
    # the verdict is evaluated once per distinct magnet and process (`_DK_SURVIVAL_MEMO`, keyed on the Float64
    # magnet, an isbits value): a recompile, a dual and a Float32 element of the same values read it back; compiles
    # on several tasks agree and store one entry
    memo = O._DK_SURVIVAL_MEMO
    O._design_memo_reset!(memo)
    spec = mk(; angle = 1.1, nst = 1)
    @test length(dkwarnings(spec)) == 1
    s1 = O._design_memo_stats(memo)
    @test s1.entries == 1 && s1.misses == 1 && s1.hits == 0
    @test length(dkwarnings(spec)) == 1 && length(dkwarnings(mk(; angle = ForwardDiff.Dual(1.1, 1.0), nst = 1))) == 1
    s2 = O._design_memo_stats(memo)
    @test s2.entries == 1 && s2.misses == 1 && s2.hits == 2
    op = Base.CoreLogging.with_logger(() -> compile_runtime(spec), Base.CoreLogging.NullLogger())
    @test isbits(op)
    O._design_memo_reset!(memo)
    verdicts = fetch.([Threads.@spawn O._memoized(() -> O._dk_survival_verdict(op), memo, op) for _ in 1:8])
    @test all(==(verdicts[1]), verdicts) && verdicts[1].warns && verdicts[1].lost_pass == 1
    @test O._design_memo_stats(memo).entries == 1
end
@testset "The large-step warning judges the order-2 drift-kick body too: FX1's silent losses at 0.25 rad per step or less warn, a living order-2 magnet does not, one verdict per order (simplification batch s2 unit U7)" begin
    # The owner's answer 2 of 2026-12-11 (the simplification batch's second session, docs/HANDOFF.md section 8; the
    # todo row "The order-2 drift-kick body's silent losses"): the warning's scope widened from integrator order 4 to
    # order 2 with the same criterion C3o (the testsets above), measured at order 2 first (unit U7's evidence,
    # docs/history/simplification_batch_s2_2026_12_11_evidence/U7/). Unit U6 found FX1's order-2 grids holding 103
    # drift-kick bodies that lose the probe or the class point's beam within 100 passes while the `:exact` twin keeps
    # both, with no warning; eight of them at 0.25 rad per step or less (K0 = 1.001 h, k1 -1 to -3, nst 4 to 8, 0.8
    # to 1.4 rad per pass). Red on 7931719 (the scope order 4 only): every order-2 warning below absent.
    O = Octopus
    dkwarnings(spec) = filter(l -> l.level == Base.CoreLogging.Warn && startswith(string(l.id), "lattice_dk_large_step"),
                              Test.collect_test_logs(() -> compile_runtime(spec))[1])
    function lost_at(op, n)
        v = (1.0e-4, 0.0, 1.0e-4, 0.0, 0.0, 0.0)
        for k in 1:n
            v = op(v...)
            (all(isfinite, v) && abs(v[1]) <= 1 && abs(v[3]) <= 1) || return k
        end
        return 0
    end
    quiet(f) = Base.CoreLogging.with_logger(f, Base.CoreLogging.NullLogger())
    cr(spec) = quiet(() -> compile_runtime(spec))      # a compile whose warning the check does not read
    fx1b(; angle, nst, k1, order = 2) = MultipoleSpec(L = 1.0, h = angle, kn = (1.001 * angle, k1), nst = nst, integrator_order = order)
    fx1b_twin(; angle, nst, k1) = MultipoleSpec(L = 1.0, h = angle, b0 = 1.001 * angle, kn = (0.0, k1), nst = nst, integrator_order = 2)
    # seven of the eight: the probe lost at the pass U6 read, the twin keeping it 100 passes; the warning names the
    # order, the passes and the smallest nst at which C3o is silent (searched at order 2), and is silent there
    for (angle, nst, k1, lost, need) in ((0.8, 4, -1.0, 13, 5), (1.0, 4, -2.0, 6, 10), (1.0, 6, -2.0, 7, 10), (1.0, 8, -2.0, 8, 10),
                                         (1.2, 6, -3.0, 5, 13), (1.2, 8, -3.0, 6, 13), (1.4, 6, -3.0, 7, 8))
        @testset let case = (; angle, nst, k1)
            @test lost_at(cr(fx1b(; angle, nst, k1)), 100) == lost
            @test lost_at(cr(fx1b_twin(; angle, nst, k1)), 100) == 0
            w = dkwarnings(fx1b(; angle, nst, k1))
            @test length(w) == 1
            @test !isempty(w) && w[1].kwargs[:lost_pass] == lost && w[1].kwargs[:twin_pass] == 0 &&
                  w[1].kwargs[:nst_needed] == need && w[1].kwargs[:integrator_order] == 2
            @test !isempty(w) && occursin("integrator_order = 2)", string(w[1].message)) &&
                  occursin("at pass $lost", string(w[1].message)) && occursin("nst >= $need", string(w[1].message))
            @test isempty(dkwarnings(fx1b(; angle, nst = need, k1)))
        end
    end
    # the eighth (1.4 rad, nst 8, k1 -3): the probe lives 100 passes and the class point's beam loses 99 of 400
    # off-momentum particles; C3o, an on-momentum probe, does not judge it (U6's documented miss): silent
    @test lost_at(cr(fx1b(; angle = 1.4, nst = 8, k1 = -3.0)), 100) == 0
    @test isempty(dkwarnings(fx1b(; angle = 1.4, nst = 8, k1 = -3.0)))
    # an order-2 magnet whose probe and beam live: 0.8 rad in one step, a pure dipole (FX1a: all 400 kept 100
    # passes): silent at order 2, while the same magnet at order 4 is lost at pass 1 and warns
    mk(; angle, nst, order, x...) = SBendSpec(L = 1.0, angle = angle, nst = nst, integrator_order = order, bend_model = :drift_kick,
                                              bend_fringe = false, x...)
    @test lost_at(cr(mk(; angle = 0.8, nst = 1, order = 2)), 100) == 0
    @test isempty(dkwarnings(mk(; angle = 0.8, nst = 1, order = 2)))
    # one verdict per order: the memo's key is the Float64 magnet, whose type carries the integrator order, so the
    # order-2 and the order-4 magnet of the same values are two entries with their own verdicts, each read back
    memo = O._DK_SURVIVAL_MEMO
    O._design_memo_reset!(memo)
    @test isempty(dkwarnings(mk(; angle = 0.8, nst = 1, order = 2)))
    w4 = dkwarnings(mk(; angle = 0.8, nst = 1, order = 4))
    @test length(w4) == 1 && w4[1].kwargs[:integrator_order] == 4 && w4[1].kwargs[:lost_pass] == 1
    s = O._design_memo_stats(memo)
    @test s.entries == 2 && s.misses == 2 && s.hits == 0
    @test isempty(dkwarnings(mk(; angle = 0.8, nst = 1, order = 2))) && length(dkwarnings(mk(; angle = 0.8, nst = 1, order = 4))) == 1
    @test O._design_memo_stats(memo).hits == 2
    k2, k4 = (O._dk_survival_magnet(cr(mk(; angle = 0.8, nst = 1, order = o))) for o in (2, 4))
    @test !isequal(k2, k4) && typeof(k2).parameters[4] == 2 && typeof(k4).parameters[4] == 4
    # a translated bend's case at order 2 (`bend_model = :drift_kick`, its hard-edge fringe on): 1.5 rad in one step
    # is lost at pass 1 where `:exact` keeps it 100 passes, warns and names nst 2, which is silent; every number
    # type is judged on its Float64 magnet as at order 4 (a dual's primal, a complex step, BigFloat, Float32)
    sb(angle; nst = 1, model = :drift_kick) = SBendSpec(L = 1.0, angle = angle, nst = nst, integrator_order = 2, bend_model = model)
    @test lost_at(cr(sb(1.5)), 100) == 1 && lost_at(cr(sb(1.5; model = :exact)), 100) == 0
    for spec in (sb(1.5), sb(ForwardDiff.Dual(1.5, 1.0)), sb(complex(1.5, 1.0e-20)), sb(big(1.5)),
                 SBendSpec{Float32}(L = 1.0, angle = 1.5, nst = 1, integrator_order = 2, bend_model = :drift_kick))
        w = dkwarnings(spec)
        @test length(w) == 1 && w[1].kwargs[:nst_needed] == 2 && w[1].kwargs[:lost_pass] == 1 && w[1].kwargs[:integrator_order] == 2
    end
    @test isempty(dkwarnings(sb(1.5; nst = 2)))
end

@testset "The Forest-Ruth coefficients are one set consistent in the working precision, formed in one place (simplification batch s2, unit U5)" begin
    # The owner's answer 1 at the simplification batch's second session (2026-12-11; docs/HANDOFF.md section 8):
    # the order-4 kernels rounded the four Float64 constants one by one (`T(_FR_D2) * hstep`, ...), so in Float32
    # 2 d1 + 2 d2 - 1 = -5.96e-8 and 2 k1 + k2 - 1 = -1.19e-7, a first-order error per step, and the Float32
    # order-4 lines' distance from the 256-bit result grew with the passes (unit U0's census). Now
    # `_forest_ruth_coefficients(T)` forms d1 = T(_FR_D1), k1 = T(_FR_K1) and d2 = 1/2 - d1, k2 = 1 - 2 k1, each
    # exact (Sterbenz; the operands' exponents), and every order-4 kernel and design reads it. Red on 7931719:
    # the helper does not exist and seven sites in src/ convert the constants themselves.
    O = Octopus
    # One place: every conversion of a Forest-Ruth constant to a working type in src/ is the helper's own two.
    src = pkgdir(Octopus, "src")
    conversions = String[]
    for (dir, _, files) in walkdir(src), f in files
        endswith(f, ".jl") || continue
        for (i, line) in enumerate(eachline(joinpath(dir, f)))
            # a conversion to a type (`T(_FR_D1)`, `Float32(_FR_K2)`) on a code line; prose (a comment, a backticked
            # docstring span) and the Float64 regime quantities (`abs(_FR_D1)`) are not conversions
            code = !startswith(strip(line), "#") && !occursin('`', line)
            code && occursin(r"(?<![\w.])[A-Z]\w*\(_FR_[DK][12]\)", line) &&
                push!(conversions, "$(relpath(joinpath(dir, f), src)):$(i): $(strip(line))")
        end
    end
    @testset let conversions = conversions
        @test length(conversions) == 2 && all(c -> startswith(c, "elements/lattice_magnets.jl:"), conversions)
        @test Set(last(split(c, ": "; limit=2)) for c in conversions) == Set(["d1 = T(_FR_D1)", "k1 = T(_FR_K1)"])
    end
    @test isdefined(O, :_forest_ruth_coefficients)
    if isdefined(O, :_forest_ruth_coefficients)    # (on the base it is not: the rest would only error)
        for (T, bits) in ((Float32, nothing), (Float64, nothing), (BigFloat, 256), (BigFloat, 1024), (Float16, nothing))
            old = precision(BigFloat)
            bits === nothing || setprecision(BigFloat, bits)
            try
                d1, d2, k1, k2 = O._forest_ruth_coefficients(T)
                w(v) = setprecision(() -> BigFloat(v), BigFloat, 4096)
                exact_d2 = setprecision(() -> w(d2) == big(1) / 2 - w(d1), BigFloat, 4096)
                exact_k2 = setprecision(() -> w(k2) == 1 - 2 * w(k1), BigFloat, 4096)
                @testset let precision = T, bits = bits, drift_sum = 2d1 + 2d2, kick_sum = 2k1 + k2
                    @test d1 isa T && d2 isa T && k1 isa T && k2 isa T
                    @test d1 == T(O._FR_D1) && k1 == T(O._FR_K1)           # rounded once, from the one definition
                    @test 2d1 + 2d2 == 1 && 2k1 + k2 == 1                     # consistent in T
                    @test exact_d2 && exact_k2                                # and each formed exactly
                end
            finally
                setprecision(BigFloat, old)
            end
        end
        # What moves: in Float32 both d2 and k2 (by the constants' own rounding); in Float64 d2 by one ulp (the Float64
        # constants were themselves inconsistent: _FR_D2 - (1/2 - _FR_D1) = 2.78e-17), k2 not at all.
        c32, c64 = O._forest_ruth_coefficients(Float32), O._forest_ruth_coefficients(Float64)
        @test c32[2] != Float32(O._FR_D2) && c32[4] != Float32(O._FR_K2)
        @test c64[1] === O._FR_D1 && c64[2] === prevfloat(O._FR_D2) && c64[3] === O._FR_K1 && c64[4] === O._FR_K2
        # a dual's and a complex step's set is its value's
        let D = ForwardDiff.Dual{Nothing,Float64,1}
            @test map(ForwardDiff.value, O._forest_ruth_coefficients(D)) === c64
            @test map(real, O._forest_ruth_coefficients(ComplexF32)) === c32
        end
    end
end
@testset "The bends' design orbits are formed at compile and stored, each number its exact value rounded once (plan step 9d unit SD)" begin
    # Plan step 9d (unit SD; the owner's decision of 2026-12-10, `docs/todo.md` "The designs formed at compile"):
    # a bend's design orbit depends on the element's parameters alone, and its kernel formed it per particle,
    # element and turn (the drift-kick body's stations, theta_end and X_end, about 40 transcendental calls per
    # element at order 4; the exact bend's C1, C2, cos and sin of h d, design exit, excess and chords per body
    # step). The compile forms it once, in 256-bit BigFloat for Float32 and Float64, rounds each number once
    # (`_bend_body_design`, `_dk_body_design`) and stores it (`LatticeMagnet`'s `design`). Checked against an
    # independent oracle in 1024 bits: the exact bend's quantities from their closed forms (`sin(u)/h`,
    # `(1 - cos u)/h`, the design excess `-(asin(pxd) - (h - b0) d)/b0`, the design's exit from the direct form
    # `((psd - 1) + (h - b0) C2)/b0`, its chord from the exit point), the drift-kick design by running the design
    # particle through the step's drifts and kicks (the exact multiples of the kernel's `hstep`, each drift turning
    # by its exact `h d`); every stored number equals the oracle rounded once to T (an
    # exact zero within 2^-300), at every step length the kernel takes (the whole length of a pure bend, order
    # 2's half step, order 4's `_FR_D1` and backward `_FR_D2` of the step), in both precisions. Red on 53aa7dc:
    # no design is stored (`LatticeMagnet` has no tenth type parameter). Plan step 9d unit O4 (a deliberate
    # update of this testset): the drift-kick design takes the FULL kick at its stations and stores the design's
    # z at the step's end (`Z_end`), so its oracle does too; red on 11fcb09, whose design took the kicks'
    # constant only (every station after the first kick and P_end, X_end of the gradient and curved-potential
    # cases differ, and the design held no Z_end).
    O = Octopus
    once(v, x, ::Type{T}) where {T} = T(x) == v || abs(BigFloat(v) - x) < big(2.0)^-300
    bend_oracle(h, b0, d) = begin
        u = h * d
        C1 = iszero(h) ? d : sin(u) / h
        C2 = iszero(h) ? zero(d) : (1 - cos(u)) / h
        c, s = cos(u), sin(u)
        kappa = h - b0
        pxd = kappa * C1
        psd = sqrt(1 - pxd^2)
        xd = ((psd - 1) + kappa * C2) / b0
        DXd, DSd = xd * c - C2, C1 + xd * s
        sgn = d < 0 ? -1 : 1
        (C1=C1, C2=C2, c=c, s=s, opc=1 + c, pxd=pxd, psd=psd, Ed=-(asin(pxd) - kappa * d) / b0,
         Kd=(1 + c) + s * pxd / (1 + psd), dend=psd + c, xd=xd, DXd=DXd, DSd=DSd, cd=sgn * sqrt(DXd^2 + DSd^2),
         cr=sgn * sqrt(C1^2 + C2^2), sr=iszero(u) ? one(u) : sin(u / 2) / (u / 2))
    end
    # the drift-kick design: the step of `hstep = L / nst` (in T, as the kernel forms it), its drifts and kicks
    # the exact multiples of it, each drift turning by its exact `h d`, each kick the FULL kick at the design's
    # x (plan step 9d unit O4: the pure dipole's `(1 + h X) K0`, the curved potential's x-force at y = 0, its
    # table formed in the oracle's precision from the element's kn, ks and h), the design's z losing each
    # drift's path over its arc, `(1 + h X) sin(h d) / (h cos(theta'))  - d`
    dk_oracle(op, order) = begin
        hstep = big(op.L / op.nst)
        # the oracle's own Forest-Ruth set, consistent in its precision (unit U5 of the simplification batch's second
        # session: the widened Float64 constants, inconsistent by 5.55e-17, until then)
        D1, D2, K1, K2 = O._forest_ruth_coefficients(BigFloat)
        seq = order == 2 ? ((:d, hstep / 2), (:k, hstep), (:d, hstep / 2)) :
              ((:d, D1 * hstep), (:k, K1 * hstep), (:d, D2 * hstep), (:k, K2 * hstep), (:d, D2 * hstep),
               (:k, K1 * hstep), (:d, D1 * hstep))
        h, kn, ks = big(op.h), big.(op.kn), big.(op.ks)
        M = isempty(op.psi) ? 0 : isqrt(length(op.psi)) - 1   # the table holds (M + 1)^2 coefficients
        psi = M == 0 ? () : O._curved_potential_coeffs(BigFloat, kn, ks, h, M)
        force(X) = M == 0 ? (1 + h * X) * kn[1] : -sum(j * psi[j + 1] * X^(j - 1) for j in 1:M)
        theta, X, Z = zero(h), zero(h), zero(h)
        st = []
        for (i, (what, len)) in enumerate(seq)
            if what === :d
                J = (1 + h * X) * cos(theta)          # a drift conserves (1 + h X) cos(theta)
                l = (1 + h * X) * sin(h * len) / (h * cos(theta + h * len))
                theta += h * len
                X = (J / cos(theta) - 1) / h
                Z -= l - len
            else
                theta = asin(sin(theta) - len * force(X))
                push!(st, (sin(theta), cos(theta), X, 1 + h * X))
            end
        end
        return Tuple(st), sin(theta), X, Z
    end
    bends = (("a pure sector bend, one step", SBendSpec(L=1.0, angle=0.1, nst=4)),
             ("order 2, nst 3, k1", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=3)),
             ("order 4, nst 3, k1 (a backward substep)", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=3, integrator_order=4)),
             ("a straight-frame bend at order 4", SBendSpec(L=1.0, h=0.0, b0=0.1, k1=0.2, nst=2, integrator_order=4)),
             ("h 0.1, b0 0.12 at order 4", SBendSpec(L=1.0, h=0.1, b0=0.12, kn=(0.0, 0.2), nst=4, integrator_order=4)),
             ("a weak field, b0 = h/3", SBendSpec(L=0.5, h=0.3, b0=0.1, bend_fringe=false)),
             ("b0 = 2h (F-161)", SBendSpec(L=2.0, h=0.3, b0=0.6, bend_fringe=false)),
             ("0.6 rad per step", SBendSpec(L=1.0, angle=1.2, k1=0.1, nst=2, integrator_order=4)))
    dks = (("drift-kick, order 2", SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick)),
           ("drift-kick, order 4, nst 3", SBendSpec(L=1.0, angle=0.1, nst=3, integrator_order=4, bend_model=:drift_kick)),
           ("drift-kick, h 0.1, b0 0.12", SBendSpec(L=1.0, h=0.1, b0=0.12, nst=4, bend_model=:drift_kick)),
           ("drift-kick, the curved potential at order 4", SBendSpec(L=1.0, angle=0.1, k1=0.3, k2=2.0, nst=3,
                                                                      integrator_order=4, bend_model=:drift_kick)),
           ("a curved multipole with K0", MultipoleSpec(L=0.5, h=0.05, kn=(0.04, 0.3), nst=4)))
    setprecision(BigFloat, 1024) do
        for (label, spec) in bends, T in (Float64, Float32)
            op = compile_runtime(O._cross_backend_in_precision(spec, T))
            P = typeof(op).parameters
            N, ORDER, NC = P[3], P[4], P[7]
            hstep = op.L / op.nst
            lens = N == 0 && NC == 0 ? (op.L,) : ORDER == 2 ? (hstep / 2,) :
                   (O._forest_ruth_coefficients(T)[1] * hstep, O._forest_ruth_coefficients(T)[2] * hstep)
            ok = P[9] === true && P[10] !== Nothing && isbitstype(P[10]) && length(op.design) == length(lens)
            bad = String[]
            if ok
                for (d, ds) in zip(lens, op.design)
                    ref = bend_oracle(big(op.h), big(op.b0), big(d))
                    for name in keys(ref)
                        once(getfield(ds, name), getfield(ref, name), T) ||
                            push!(bad, "d = $(d): $(name) stored $(getfield(ds, name)), exact $(Float64(getfield(ref, name)))")
                    end
                end
            end
            @testset let case = label, T = T, bad = bad
                @test ok
                @test ok && any(<(0), lens) == (ORDER == 4 && !(N == 0 && NC == 0))
                @test isempty(bad)
            end
        end
        for (label, spec) in dks, T in (Float64, Float32)
            op = compile_runtime(O._cross_backend_in_precision(spec, T))
            P = typeof(op).parameters
            ok = P[9] === :drift_kick && isbitstype(P[10])
            bad = String[]
            if ok
                st, pend, xend = op.design[1], op.design[2], op.design[3]
                rst, rpend, rxend, rzend = dk_oracle(op, P[4])
                length(op.design) == 4 || push!(bad, "no Z_end stored")
                ok = length(st) == length(rst) == (P[4] == 2 ? 1 : 3)
                for (k, (a, b)) in enumerate(zip(st, rst)), j in 1:4
                    once(a[j], b[j], T) || push!(bad, "station $(k)[$(j)] stored $(a[j]), exact $(Float64(b[j]))")
                end
                once(pend, rpend, T) || push!(bad, "P_end stored $(pend), exact $(Float64(rpend))")
                once(xend, rxend, T) || push!(bad, "X_end stored $(xend), exact $(Float64(rxend))")
                length(op.design) == 4 && (once(op.design[4], rzend, T) ||
                                           push!(bad, "Z_end stored $(op.design[4]), exact $(Float64(rzend))"))
            end
            @testset let case = label, T = T, bad = bad
                @test ok
                @test isempty(bad)
            end
        end
    end
    # A knob that moves a bend's strength recompiles it, and the stored design follows: the knob-valued bend
    # and a task built on it equal their numeric twins, design and tracks, at each value.
    try
        @knob sd9d.b0 = 0.1
        knobbed = SBendSpec(L=1.0, h=0.1, b0=@knob_expr(sd9d.b0), kn=[0.0, 0.2], nst=3, integrator_order=4)
        numeric(v) = SBendSpec(L=1.0, h=0.1, b0=v, kn=[0.0, 0.2], nst=3, integrator_order=4)
        u = (1.0e-3, 2.0e-4, -5.0e-4, 1.0e-4, 1.0e-3, 3.0e-4)
        rep() = Phase6DRep([u[1]], [u[2]], [u[3]], [u[4]], [u[5]], [u[6]])
        task = TrackingTask(BeamLine("SD9D", knobbed, DriftSpec(L=0.5)))
        designs = []
        for v in (0.1, 0.13, -0.02)
            set_knob!("sd9d.b0", v)
            op = compile_runtime(knobbed)
            push!(designs, op.design)
            a = rep(); execute!(task, a; turns=1)
            b = rep(); execute!(TrackingTask(BeamLine("SD9D", numeric(v), DriftSpec(L=0.5))), b; turns=1)
            @testset let b0 = v
                @test op.b0 == v && op.design == compile_runtime(numeric(v)).design
                @test coordinate_arrays(a) == coordinate_arrays(b)
            end
        end
        @test allunique(designs)
    finally
        reset_knobs!()
    end
end
@testset "A parameter derivative through a stored design, and through b0 = 0 with both signs of the partial (plan step 9d unit SD)" begin
    # The designs are formed at compile (`_bend_body_design`, `_dk_body_design`): a ForwardDiff dual's value is
    # its primal's memoized 256-bit design (so it is the Float64 element's to the bit), its partials those of a
    # cheaper formation since fix unit FX2 (`_design_partials`: `_ExactForms` in the dual type for the exact bend,
    # the dual of 128-bit BigFloat for the drift-kick body; until then the dual of 256-bit BigFloat), a complex
    # step's in the complex of 256-bit BigFloat (unit O4). Each case: the derivative of x, px, y, py and z
    # against a central difference (step 1e-6 of the parameter's scale; bound 1e-9 + 1e-6 |d|, the difference's
    # own error, as plan step 9b's R1-1 testset) and a complex step of 1e-20 (bound 1e-13 of the largest of the
    # five derivatives, set when the complex step's design was formed in Float64: y's derivative in the angle,
    # 2e-7 against x's 1e-3, read the two formations' difference at 6.5e-19), for duals of partial +1 and -1
    # alike (a coordinate the map leaves alone, the drift's py, has the derivative 0).
    #
    # Through b0 = 0 (plan step 9b's small observation (2)): a perturbed b0 of value 0 compiles to the bend,
    # whose map is smooth through b0 = 0, while the primal compiles to the drift, which does not read b0, so
    # the bend's route carries the derivative the drift's cannot (measured on 53aa7dc: through the drift, dx/db0
    # and dpx/db0 of a quadrupole read 0 against -0.124 and -0.494); the two values agree within 7e-18. The
    # bend's own excess regime (`_bend_departs`) is read on the primal: on 53aa7dc a straight frame (h = 0)
    # with a dual b0 of value 0 and partial +1 read the tie `abs(b0) > 0` on its partials and took the 1/b0
    # departure form, so z's derivative was NaN for the partial +1 only (red there: the quadrupole's and the
    # straight drift's z).
    O = Octopus
    u0 = (1.0e-3, 2.0e-4, 5.0e-4, 1.0e-4, 1.0e-2, 3.0e-3)
    route(el) = typeof(el).parameters[9]
    cases = (("an exact bend at order 4, the angle", p -> SBendSpec(L=1.0, angle=p, k1=0.3, nst=3, integrator_order=4), 0.1, true),
             ("an exact bend, h 0.1, b0", p -> SBendSpec(L=1.0, h=0.1, b0=p, kn=(0.0, 0.2), nst=4), 0.12, true),
             ("a weak field, b0", p -> SBendSpec(L=0.5, h=0.3, b0=p, bend_fringe=false), 0.1, true),
             ("a straight-frame bend, b0", p -> SBendSpec(L=1.0, h=0.0, b0=p, k1=0.2, nst=2, integrator_order=4), 0.1, true),
             ("a drift-kick bend at order 4, the angle", p -> SBendSpec(L=1.0, angle=p, nst=3, integrator_order=4,
                                                                    bend_model=:drift_kick), 0.1, :drift_kick),
             ("a drift-kick bend at order 2, h", p -> SBendSpec(L=1.0, h=p, b0=0.1, nst=4, bend_model=:drift_kick), 0.12, :drift_kick),
             ("b0 through 0, a quadrupole", p -> QuadrupoleSpec(L=0.5, k1=0.3, b0=p, nst=4), 0.0, false),
             ("b0 through 0, a straight drift", p -> DriftSpec(L=0.5, b0=p), 0.0, false),
             ("b0 through 0, a curved frame", p -> SBendSpec(L=1.0, h=0.1, b0=p, nst=4), 0.0, false))
    for (label, f, p0, expected) in cases
        g(p) = compile_runtime(f(p))(u0...)
        plus, minus = g(ForwardDiff.Dual(p0, 1.0)), g(ForwardDiff.Dual(p0, -1.0))
        zc = compile_runtime(f(complex(p0, 1.0e-20)))(complex.(u0)...)
        δ = 1.0e-6 * max(abs(p0), 0.1)
        lo, hi = g(p0 - δ), g(p0 + δ)
        perturbed = (route(compile_runtime(f(ForwardDiff.Dual(p0, 1.0)))), route(compile_runtime(f(ForwardDiff.Dual(p0, -1.0)))),
                     route(compile_runtime(f(complex(p0, 1.0e-20)))))
        partial(v) = v isa ForwardDiff.Dual ? ForwardDiff.partials(v)[1] : zero(v)
        dscale = maximum(k -> abs(partial(plus[k])), 1:5)
        for k in 1:5
            dp = partial(plus[k])
            dm = -partial(minus[k])
            fd = (hi[k] - lo[k]) / (2δ)
            cs = imag(zc[k]) / 1.0e-20
            v = g(p0)[k]
            @testset let case = label, coordinate = k
                @test route(compile_runtime(f(p0))) === expected
                # a perturbed b0 at 0 takes the bend; elsewhere every perturbation takes the primal's route
                @test all(==(iszero(p0) ? true : expected), perturbed)
                @test isfinite(dp) && dp == dm
                @test abs(dp - fd) <= 1.0e-9 + 1.0e-6 * abs(dp)
                @test abs(dp - cs) <= 1.0e-13 * dscale
                # the dual's value: the Float64 element's to the bit off the tie, the bend's b0 -> 0 limit at it
                @test iszero(p0) ? abs(ForwardDiff.value(plus[k]) - v) <= 1.0e-16 : ForwardDiff.value(plus[k]) == v
            end
        end
    end
end
@testset "A formed design is memoized and a dual's takes its value from the memo: identical bends form once, a changed value forms again, the bound evicts (plan step 9d fix unit FX2)" begin
    # Plan step 9d's review lead R1-5: the designs formed at compile in 256 bits made every route that recompiles
    # bends pay the formation again (one task-level recompile of a 192-element arc with 32 order-4 bends 4.2 ->
    # 10.6 ms, a parameter gradient through one bend x7.5, a Hessian x18.5). Fix unit FX2: a Float32 or Float64
    # design is memoized on the element type, the formation and the exact values it reads (`_DESIGN_MEMO`), bounded
    # at `_DESIGN_MEMO_CAPACITY` entries (first in, first out); a ForwardDiff dual's design takes its value from its
    # primal's memoized design and its partials from a cheaper formation (`_design_partials`); the `_ExactForms`
    # series stop at the first term the sum absorbs both ways. None of it may move a stored bit. Red on 2f4c92c: no
    # memo (`_design_memo_stats`, `_DesignMemo`, `_memoized_design`, `_formed_design_wide` undefined).
    O = Octopus
    stats() = O._design_memo_stats()
    O._design_memo_reset!()      # a cache: emptying it moves no result, and makes the counts below this block's
    @test stats() == (entries=0, capacity=O._DESIGN_MEMO_CAPACITY, hits=0, misses=0, evictions=0)
    exact(a; T=Float64) = O._cross_backend_in_precision(SBendSpec(L=1.0, angle=a, k1=0.3, nst=3, integrator_order=4), T)
    dk(a) = SBendSpec(L=1.0, angle=a, nst=3, integrator_order=4, bend_model=:drift_kick)
    # an exact bend at order 4 reads two step designs (`_FR_D1` and `_FR_D2` of the step): two keys, formed once
    op1 = compile_runtime(exact(0.1234))
    @test stats().misses == 2 && stats().hits == 0 && stats().entries == 2
    op2 = compile_runtime(exact(0.1234))
    @test stats().misses == 2 && stats().hits == 2 && op2.design === op1.design
    # the memo returns the formation's own bits
    hstep = op1.L / op1.nst
    @test op1.design[1] === O._formed_design_wide(Float64, O._bend_step_design, (op1.h, op1.b0, O._forest_ruth_coefficients(Float64)[1] * hstep))
    @test op1.design[2] === O._formed_design_wide(Float64, O._bend_step_design, (op1.h, op1.b0, O._forest_ruth_coefficients(Float64)[2] * hstep))
    # a changed value forms again; a ring of eight identical bends forms each step design once
    @test compile_runtime(exact(0.1235)).design !== op1.design && stats().misses == 4
    ring = TrackingTask(BeamLine("FX2RING", [exact(0.1236) for _ in 1:8]...))
    rep = Phase6DRep([1.0e-3], [0.0], [0.0], [0.0], [0.0], [0.0])
    execute!(ring, rep; turns=1)
    @test stats().misses == 6 && stats().entries == 6 && stats().hits >= 2 + 14 && isfinite(coordinate_arrays(rep)[1][1])
    # Float32 is a key of its own; the drift-kick body reads one design (one key)
    @test compile_runtime(exact(0.1234; T=Float32)).design isa Tuple && stats().misses == 8
    # (its route reads the design's existence on the design it stores, `_dk_design_exists`: one formation, the
    # body's read a hit)
    d1 = compile_runtime(dk(0.1234))
    s = stats()
    @test s.misses == 9 && compile_runtime(dk(0.1234)).design === d1.design && stats().misses == 9 && stats().hits > s.hits
    # not memoized: a BigFloat element (formed in its own type with the kernel's forms)
    before = stats()
    compile_runtime(O._cross_backend_in_precision(dk(0.1234), BigFloat))
    @test stats() == before
    # a complex step is memoized on its exact value (the route's existence reads its primal's, a hit here)
    cstep = SBendSpec(L=1.0, angle=complex(0.1234, 1.0e-20), nst=3, integrator_order=4, bend_model=:drift_kick)
    c1 = compile_runtime(cstep)
    @test stats().misses == before.misses + 1
    @test compile_runtime(cstep).design === c1.design && stats().misses == before.misses + 1
    # A dual's design: its value is its primal's memoized design to the bit (formed on a miss, read back on a hit,
    # nested duals to the innermost value), its partials the cheaper formation's: for the exact bend `_ExactForms` in
    # the dual type, measured within 1.1e-16 of the design's largest partial from the 256-bit dual formation and
    # 7.7e-16 of the largest second derivative (fix unit FX2's probe dualdesign.jl, six exact routes), bound 1e-14;
    # for the drift-kick body the dual of 128-bit BigFloat, equal to the 256-bit dual's to the bit there.
    flat(x::Union{Tuple,NamedTuple}) = reduce(vcat, map(flat, Tuple(x)); init=Any[])
    flat(x) = Any[x]
    for (label, f, nkeys, exactish) in (("exact bend", a -> SBendSpec(L=1.0, angle=a, k1=0.3, nst=3, integrator_order=4), 2, true),
                                        ("drift-kick body", dk, 1, false),
                                        ("drift-kick body, the curved potential",
                                         a -> SBendSpec(L=2.0, angle=a, k1=-0.05, k2=0.3, nst=4, integrator_order=4, bend_model=:drift_kick), 1, false))
        a = 0.1237
        s0 = stats()
        opd = compile_runtime(f(ForwardDiff.Dual(a, 1.0)))
        s1 = stats()
        op = compile_runtime(f(a))
        s2 = stats()
        opn = compile_runtime(f(ForwardDiff.Dual(ForwardDiff.Dual(a, 1.0), 1.0)))
        s3 = stats()
        D = typeof(opd).parameters[2]
        P = typeof(opd).parameters
        wide = if P[9] === true
            lens = (O._forest_ruth_coefficients(D)[1] * (opd.L / opd.nst), O._forest_ruth_coefficients(D)[2] * (opd.L / opd.nst))
            map(d -> O._formed_design_wide(D, O._bend_step_design, (opd.h, opd.b0, d)), lens)
        else
            O._formed_design_wide(D, O._DKDesignForm{O._dk_potential_order(opd.psi),P[4]}(), (opd.h, opd.kn, opd.ks, opd.L / opd.nst))
        end
        got, ref, vals = flat(opd.design), flat(wide), flat(op.design)
        scale = maximum(d -> abs(ForwardDiff.partials(d)[1]), ref)
        dev = maximum(i -> abs(ForwardDiff.partials(got[i])[1] - ForwardDiff.partials(ref[i])[1]), eachindex(ref)) / scale
        @testset let case = label, partial_deviation = dev
            @test s1.misses == s0.misses + nkeys && s2.misses == s1.misses && s2.hits >= s1.hits + nkeys
            @test s3.misses == s2.misses && s3.hits >= s2.hits + nkeys
            @test all(map((d, v) -> ForwardDiff.value(d) === v, got, vals))
            @test all(map((d, v) -> ForwardDiff.value(ForwardDiff.value(d)) === v, flat(opn.design), vals))
            @test exactish ? dev <= 1.0e-14 : dev == 0
        end
    end
    # Thread-safe: 32 compiles of one fresh bend from every thread store each key once and agree to the bit
    O._design_memo_reset!()
    designs = Vector{Any}(undef, 32)
    Threads.@threads for i in 1:32
        designs[i] = compile_runtime(exact(0.1238)).design
    end
    @test all(d -> d === designs[1], designs) && stats().entries == 2 && stats().hits + stats().misses == 64
    # The bound: a memo of capacity 2 evicts its oldest entry; the key is exact (-0.0 and 0.0 are two keys)
    m = O._DesignMemo(2)
    keys3 = ((0.1, 0.1, 0.5), (-0.0, 0.1, 0.5), (0.0, 0.1, 0.5))
    vals3 = [O._memoized_design(m, Float64, O._bend_step_design, k) for k in keys3]
    st = O._design_memo_stats(m)
    @test st.entries == 2 && st.misses == 3 && st.evictions == 1
    @test all(i -> vals3[i] === O._formed_design_wide(Float64, O._bend_step_design, keys3[i]), 1:3)
    O._memoized_design(m, Float64, O._bend_step_design, keys3[3])           # still held
    O._memoized_design(m, Float64, O._bend_step_design, keys3[1])           # evicted: formed again
    st = O._design_memo_stats(m)
    @test st.hits == 1 && st.misses == 4 && st.evictions == 2
    @test_throws ArgumentError O._DesignMemo(0)
    # Its memory: 64 entries of the largest designs (an exact bend's step at order 4, a drift-kick body with the
    # curved potential at order 4, both precisions) measured 262 bytes an entry (fix unit FX2's probe memosize.jl;
    # a knob scan of 6000 values held 1.41 MB at the bound): under 1 KiB an entry, so the process's bound holds
    # under 4 MiB however long a scan runs.
    big64 = O._DesignMemo(64)
    for i in 1:16, T in (Float64, Float32)
        h = T(0.1 + 1.0e-6 * i); hs = T(1.0) / T(3)
        O._memoized_design(big64, T, O._bend_step_design, (h, h, O._forest_ruth_coefficients(T)[1] * hs))
        O._memoized_design(big64, T, O._DKDesignForm{3,4}(), (h, (h, T(0.3), T(2.0)), (zero(T), zero(T), zero(T)), hs))
    end
    per_entry = (Base.summarysize(big64.table) + Base.summarysize(big64.order)) / O._design_memo_stats(big64).entries
    @testset let bytes_per_entry = per_entry
        @test O._design_memo_stats(big64).entries == 64 && per_entry < 1024
        @test O._DESIGN_MEMO_CAPACITY * per_entry < 4 * 2^20
    end
    # The series of `_ExactForms` stop early and return the fixed-count sum's number to the bit: each against the
    # same recurrence summed to its full count, at 256 bits, over |u| (and the asin series' |t|) from 2^-40 to
    # just under each crossover, both signs.
    setprecision(BigFloat, 256) do
        full_sin(u) = (u2 = u * u; t = one(u); acc = one(u); for k in 1:O._EXACT_SIN_TERMS; t *= -u2 / ((2k) * (2k + 1)); acc += t; end; acc)
        full_vers(u) = (u2 = u * u; t = one(u) / 2; acc = t; for k in 1:O._EXACT_SIN_TERMS; t *= -u2 / ((2k + 1) * (2k + 2)); acc += t; end; u * acc)
        full_exc(u) = (u2 = u * u; t = -u2 / 6; acc = t; for k in 2:O._EXACT_SIN_TERMS; t *= -u2 / ((2k) * (2k + 1)); acc += t; end; acc)
        full_smc(u) = (u2 = u * u; b = u2 / 6; acc = 2 * b; for k in 2:O._EXACT_SIN_TERMS; b *= -u2 / ((2k) * (2k + 1)); acc += (2k) * b; end; acc)
        full_asin(t) = (t2 = t * t; x = t * t2 / 6; acc = x; for k in 2:O._EXACT_ASIN_TERMS; x *= t2 * (2k - 1)^2 / (2k * (2k + 1)); acc += x; end; acc)
        X = O._ExactForms()
        bad = String[]
        for e in range(-40, 0; length=81), s in (1, -1)
            u = s * big(2.0)^e * (1 - big(2.0)^-20)
            one_ = one(u)
            for (name, got, ref) in (("curv_sin", O._form_curv_sin(X, u, one_), full_sin(u)),
                                     ("curv_vers", O._form_curv_vers(X, u, one_), full_vers(u)),
                                     ("curv_sin_excess", O._form_curv_sin_excess(X, u, one_), full_exc(u)),
                                     ("sin_minus_ucos", O._form_sin_minus_ucos(X, u, one_), full_smc(u)))
                got == ref && signbit(got) == signbit(ref) || push!(bad, "$(name) at u = $(Float64(u))")
            end
            t = u / 8
            got = O._form_asin_excess(X, t)
            got == full_asin(t) || push!(bad, "asin_excess at t = $(Float64(t))")
        end
        @testset let bad = bad
            @test isempty(bad)
        end
    end
    O._design_memo_reset!()
end
@testset "A bend with a stored design tracks on the device within its cross-backend rounding class (plan step 9d unit SD)" begin
    # The CUDA lane of the stored designs: the device reads the same stored numbers as the host, so a bend's
    # CPU and CUDA tracks part only by the kernels' own rounding, held by the element's declared class
    # (`_cross_backend_rounding`: its bound in ulps of each coordinate's scale over its turns), on the contract's
    # default beam of 2000 particles, in both precisions: the exact bend at both integrator orders, a weak field,
    # and the drift-kick body at both orders.
    O = Octopus
    if O._HAS_CUDA && O.CUDA.functional()
        specs = (("an exact bend at order 2", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=3)),
                 ("an exact bend at order 4", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=3, integrator_order=4)),
                 ("a weak field", SBendSpec(L=0.5, h=0.3, b0=0.1)),
                 ("a drift-kick body at order 2", SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick)),
                 ("a drift-kick body at order 4", SBendSpec(L=1.0, angle=0.1, nst=3, integrator_order=4, bend_model=:drift_kick)))
        for (label, spec) in specs, T in (Float64, Float32)
            op = compile_runtime(O._cross_backend_in_precision(spec, T))
            cls = O._cross_backend_rounding(op)
            bound = T === Float32 && cls.ulp_bound_float32 !== nothing ? cls.ulp_bound_float32 : cls.ulp_bound
            base = O._contract_default_initial_rep(2000, T)
            cpu = deepcopy(base)
            track!(cpu, (op,), cls.turns; policy=CPUThreadsExecutionPolicy())
            dev = O._contract_rep_for_backend(base, CUDABackend)
            track!(dev, (op,), cls.turns; policy=CUDAExecutionPolicy())
            a = coordinate_arrays(cpu)
            b = [Array(c) for c in coordinate_arrays(dev)]
            ulps = maximum(1:6) do k
                scale = maximum(abs, a[k])
                scale == 0 ? 0.0 : maximum(abs.(Float64.(a[k]) .- Float64.(b[k]))) / Float64(eps(T(scale)))
            end
            @testset let case = label, T = T, ulps = ulps
                @test typeof(op).parameters[10] !== Nothing && cls.measured
                @test all(isfinite, a[1]) && ulps <= bound
            end
        end
    else
        @test_skip "CUDA device not available: the stored designs' device lane is not checked"
    end
end
@testset "A pole-face pair is left out only where it is the identity in exact arithmetic (plan step 8)" begin
    # `_face_pair_is_identity(b0, kn)` decides at compile that a magnet's pole-face maps (`FRINGE_DIPOLE_EDGE`:
    # `_rot_xz(e)`, `_face`, `_wedge_quad`, `_wedge(-e, b1)` at each face) are left out: no dipole the faces
    # see and at most one multipole order. The rule is a reading of `_entrance` and `_exit` (every map between
    # the two rotations returns unchanged there), so it is checked here against an independent oracle, the
    # maps themselves in 256-bit arithmetic: over a grid of b1 = 0 magnets (every kind, every fringe option,
    # the dipole fringe on and off, both kill flags, a face curvature, a skew dipole, wedge coefficients),
    # every magnet whose pair the rule leaves out tracks as the same magnet with the pair forced back in to
    # 1e-60 of the coordinate's scale (the pair is the identity), and the oracle is shown to see a pair that
    # acts (a quadrupole's face, whose wedge quadrupole acts between the rotations: forced out, it moves px by
    # far more). A rule that left out a pair with a map acting between them fails the first half by name.
    O = Octopus
    edge = O.FRINGE_DIPOLE_EDGE
    forced(op, F) = begin
        P = typeof(op).parameters
        O.LatticeMagnet{P[1],P[2],P[3],P[4],F,P[6],P[7],P[8],P[9],P[10]}((getfield(op, f) for f in fieldnames(typeof(op)))...)
    end
    bits(op) = typeof(op).parameters[5]
    base = O._contract_default_initial_rep(64, Float64)
    diff(a, b) = maximum(1:64) do i
        v = BigFloat.(Tuple(getfield(base, k)[i] for k in (:x, :px, :y, :py, :z, :pz)))
        ra = a(v...); rb = b(v...)
        maximum(Float64(abs(ra[k] - rb[k]) / max(abs(rb[k]), big(1.0e-12))) for k in 1:6)
    end
    setprecision(BigFloat, 256) do
        left_out = String[]; wrong = String[]
        for kind in (:drift, :quadrupole, :sextupole, :octupole, :multipole, :sbend),
            fringe in (:none, :multipole, :soft_quad, :all), bend_fringe in (false, true), kill in (false, true),
            content in ((), (kn=(0.0, 0.8),), (kn=(0.0, 0.0, 6.0),), (ks=(1.0e-3,),), (hface1=0.2, hface2=-0.1), (wedge_coeff=(0.0, 0.0),))
            spec = ElementSpec{kind}(; L=0.4, e1=0.05, e2=-0.03, fringe=fringe, bend_fringe=bend_fringe, va=0.01, vs=0.005,
                                     kill_ent_fringe=kill, nst=2, content...)
            op = O._lattice_magnet(spec, Symplectic6DMap(), BigFloat)
            label = "$(kind) fringe=$(fringe) bend_fringe=$(bend_fringe) kill=$(kill) $(content)"
            if bits(op) & edge == 0
                push!(left_out, label)
                d = diff(op, forced(op, bits(op) | edge))
                d <= 1.0e-60 || push!(wrong, "$(label): $(d)")
            end
        end
        @testset let left_out = length(left_out), wrong = wrong
            @test left_out >= 100        # the grid reaches the rule (the field-free and skew-dipole magnets)
            @test isempty(wrong)
        end
        # the oracle sees a pair that acts
        quad = O._lattice_magnet(QuadrupoleSpec(L=0.4, k1=0.8, e1=0.05), Symplectic6DMap(), BigFloat)
        @test bits(quad) & edge != 0
        @test diff(forced(quad, bits(quad) & ~edge), quad) > 1.0e-8
    end
    # In each precision the rule's magnets compile without the pair and are classed as the body they are.
    for T in (Float64, Float32)
        d = compile_runtime(DriftSpec{T}(L=0.5, e1=0.1, e2=0.1))
        @test bits(d) & edge == 0 && Octopus._cross_backend_rounding(d).ulp_bound == 8
        @test bits(compile_runtime(QuadrupoleSpec{T}(L=0.3, k1=1.2, e1=0.1))) & edge != 0
        @test bits(compile_runtime(SBendSpec{T}(L=0.5, angle=1.0e-9, e1=0.1))) & edge != 0
    end
end
@testset "The pole faces and the hard-edge dipole fringe read b0 + kn[1], PTC's total bn(1): the :exact and :drift_kick twins agree to their integration, a dual b0 of value 0 reads the Float64 element (the simplification batch's unit UF)" begin
    # The owner's answer 2 of 2026-12-11 (docs/design/rounding_simplification.md, section 8): the faces and the
    # dipole fringe see the magnet's whole normal dipole, the exact map's b0 plus the kick's kn[1], as PTC's
    # sector bend does (its K(1) = B0 + K(1) is the BN(1) that NEWFACER, FRINGE_dipoleR and wedger read). Until
    # then `_bend_strength` gave them b0 alone once b0 != 0, so the same magnet under `bend_model = :exact` (b0 in
    # the map) and `:drift_kick` (folded into kn[1]) differed by a whole face kick (plan step 9d's review lead
    # R1-3: px -2.0e-6 at e = 0.05 against the integration's 1.8e-13), and a dual b0 of value 0 (compiled to the
    # bend, faces reading the dual's 0) read 4.81e-6 in x from the Float64 element (the drift-kick body, faces
    # reading kn[1]). Red on 94781b4 on every row below but the face-free controls and the identities.
    O = Octopus
    u = (1.0e-3, 0.0, 1.0e-3, 0.0, 0.0, 0.0)
    w = (1.0e-3, 2.0e-4, 5.0e-4, 1.0e-4, 1.0e-2, 3.0e-3)
    dmax(a, b) = maximum(abs.(collect(a) .- collect(b)))
    bits(op) = typeof(op).parameters[5]
    # The strength itself: the sum where both are set, either alone where the other is zero (so a magnet with
    # one of them tracks bit for bit as before), b0 where the magnet has no kn, in the number type given.
    @test O._bend_strength(0.08, (0.02,)) === 0.08 + 0.02
    @test O._bend_strength(0.08, (0.0, 0.3)) === 0.08 && O._bend_strength(0.0, (0.02, 0.3)) === 0.02
    @test O._bend_strength(0.08, ()) === 0.08 && O._bend_strength(0.08f0, (0.02f0,)) === 0.08f0 + 0.02f0
    @test O._bend_strength(0.08 + 1.0e-20im, (0.02 + 0.0im,)) === (0.08 + 0.02) + 1.0e-20im
    # (a) The twins, L 1, h 0.1, b0 0.08, kn[1] 0.02 (the total the frame's curvature), nst 64 at order 4: the
    # face-free magnet's twins differ by their integration alone (the dipole in the exact map against the kick),
    # measured 9.8e-13 over the six coordinates (px 1.8e-13) at u and w, 4.5e-11 with a gradient kn[2] 0.3; every
    # face and edge variant now differs by no more than its control does (measured within 1.2e-13 of it), held at
    # twice the control's (2e-12, 1e-10 with the gradient); on 94781b4 they differed by 1.0e-9 (the hard edge
    # alone) to 2.3e-6 (a face). Each variant's :exact twin runs the edges the :drift_kick twin runs (the F bits).
    variants = (("no faces, no edge (the control)", (bend_fringe=false,), 2.0e-12),
                ("faces 0.05, no edge (R1-3 (a))", (bend_fringe=false, e1=0.05, e2=0.05), 2.0e-12),
                ("the hard-edge dipole fringe alone", (;), 2.0e-12),
                ("faces, edge, fint and hgap", (e1=0.05, e2=-0.03, fint1=0.5, fint2=0.4, hgap1=0.02, hgap2=0.025), 2.0e-12),
                ("faces with face curvature", (bend_fringe=false, e1=0.05, e2=0.05, hface1=0.1, hface2=-0.1), 2.0e-12),
                ("SAD's hard edge", (bend_fringe_model=:sad,), 2.0e-12),
                ("SAD's soft edge and faces", (bend_fringe_model=:sad, e1=0.05, e2=0.05, fint1=0.5, hgap1=0.02), 2.0e-12),
                ("a gradient, no faces, no edge (the control)", (bend_fringe=false, kn=(0.02, 0.3)), 1.0e-10),
                ("faces, a gradient, every fringe (drop1 leaves kn[1] to the edge)", (e1=0.05, e2=0.05, fringe=:all, kn=(0.02, 0.3)), 1.0e-10))
    twins(kw) = map((:exact, :drift_kick)) do model
        compile_runtime(SBendSpec(; L=1.0, h=0.1, b0=0.08, kn=(0.02,), nst=64, integrator_order=4, bend_model=model, kw...))
    end
    for (label, kw, tol) in variants
        ex, dk = twins(kw)
        @testset let variant = label
            @test bits(ex) == bits(dk)
            @test dmax(ex(u...), dk(u...)) <= tol
            @test dmax(ex(w...), dk(w...)) <= tol
        end
    end
    # (b) A dual b0 of value 0 (compiled to the bend, `bend = !(b0 == 0)` read on the dual) against the Float64
    # element at b0 = 0 (the drift-kick body), both with the kick dipole kn[1] = h = 0.1, nst 4: the values agree
    # to the two bodies' own rounding (measured 1.7e-18 face-free, 5.0e-18 with faces, 1.1e-17 with the edge, at
    # w; tolerance 1e-15, the coordinates' rounding at the 1e-2 of z), and the Float64 element is continuous in b0
    # through 0, its value at b0 = +-1e-7 within 1e-12 of the dual's first-order prediction (measured 1.7e-15 on
    # every row; the second order is ~1e-14). On 94781b4 the faced and edged rows read 1.9e-8 to 1.2e-5 for both.
    δ = 1.0e-7
    for (label, f) in (("multipole, no faces (the control)", p -> MultipoleSpec(L=1.0, h=0.1, b0=p, kn=(0.1, 0.2), nst=4)),
                       ("multipole, faces 0.05 (R1-3 (b))", p -> MultipoleSpec(L=1.0, h=0.1, b0=p, kn=(0.1, 0.2), nst=4, e1=0.05, e2=0.05)),
                       ("bend, faces 0.05", p -> SBendSpec(L=1.0, h=0.1, b0=p, kn=(0.1,), nst=4, e1=0.05, e2=0.05)),
                       ("bend, the hard-edge dipole fringe", p -> SBendSpec(L=1.0, h=0.1, b0=p, kn=(0.1,), nst=4)))
        v = compile_runtime(f(0.0))(w...)
        dual = compile_runtime(f(ForwardDiff.Dual(0.0, 1.0)))(w...)
        der = [q isa ForwardDiff.Dual ? ForwardDiff.partials(q)[1] : 0.0 for q in dual]
        hi = collect(compile_runtime(f(δ))(w...)); lo = collect(compile_runtime(f(-δ))(w...))
        @testset let case = label
            @test dmax(ForwardDiff.value.(dual), v) <= 1.0e-15
            @test maximum(abs.(hi .- collect(v) .- δ .* der)) <= 1.0e-12
            @test maximum(abs.(lo .- collect(v) .+ δ .* der)) <= 1.0e-12
        end
    end
    # (c) A total of zero, b0 0.1 and kn[1] -0.1 in a frame of h 0.1: the faces see no dipole, so the pair is the
    # identity and is left out (`_face_pair_is_identity`) as in the :drift_kick twin, whose fold gives kn[1] = 0,
    # and the hard-edge fringe returns at b1 = 0; PTC's BN(1) = 0 makes FACE, FRINGE_dipole and WEDGE the
    # field-free rotation pair there too. So the faced :exact magnet is the same magnet without faces or edge, bit
    # for bit (on 94781b4 its faces read b0 and it moved by 2.6e-4).
    bare = compile_runtime(SBendSpec(; L=1.0, h=0.1, b0=0.1, kn=(-0.1,), nst=8, bend_fringe=false))
    for kw in ((bend_fringe=false,), (;))
        ex, dk = map((:exact, :drift_kick)) do model
            compile_runtime(SBendSpec(; L=1.0, h=0.1, b0=0.1, kn=(-0.1,), nst=8, e1=0.05, e2=0.05, bend_model=model, kw...))
        end
        @test bits(ex) & O.FRINGE_DIPOLE_EDGE == 0 && bits(ex) == bits(dk)
        @test ex(w...) === bare(w...)
    end
    # (d) The device reads the same strength (the faces and fringes run inside the fused kernel): on CUDA the
    # :exact twin with faces, edge and fint/hgap tracks the contract's 2000-particle Float64 beam three turns
    # within the twins' integration of the CPU :drift_kick twin (measured 2.9e-12 in z, CPU against CPU the same
    # to the digit; tolerance 1e-11) and within the backends' rounding of the CPU :exact twin (measured 4.8e-18;
    # tolerance 1e-15).
    if CUDA_TESTS_ACTIVE
        ex, dk = twins((e1=0.05, e2=-0.03, fint1=0.5, fint2=0.4, hgap1=0.02, hgap2=0.025))
        base = O._contract_default_initial_rep(2000, Float64)
        traced(op, B, P) = (r = O._contract_rep_for_backend(base, B); track!(r, (op,), 3; policy=P()); r)
        dev = traced(ex, CUDABackend, CUDAExecutionPolicy)
        twin = O._cross_backend_agreement(traced(dk, CPUThreadsBackend, CPUThreadsExecutionPolicy), dev)
        same = O._cross_backend_agreement(traced(ex, CPUThreadsBackend, CPUThreadsExecutionPolicy), dev)
        @test all(r -> r.lost_one_backend == 0 && r.compared == 2000 && r.max_abs <= 1.0e-11, values(twin))
        @test all(r -> r.lost_one_backend == 0 && r.compared == 2000 && r.max_abs <= 1.0e-15, values(same))
    else
        @test_skip "CUDA device not available: the device's faces are not checked against the twin"
    end
end
@testset "The bend's design excess is cancellation-free at b0 = 2h as well (F-161)" begin
    # The design orbit's share of the bend's path-length excess,
    # `kappa S1 + (asin(pxd) - pxd)` with kappa = h - b0 and pxd = kappa C1,
    # vanishes identically at kappa = 0 (the sector bend, exact by
    # construction since unit K) AND at kappa = -h, b0 = 2h: a circle of half
    # the frame's radius, internally tangent to it, has the frame's arc length.
    # The two terms, each O(u^3/6) and rounded at eps of themselves (the
    # direct `asin(t) - t` from |pxd| = 0.4 on), cancelled to a residue that
    # landed on z: 4.8 / 56.7 / 757 / 1073 / 2136 ulp of max(|z|, |E|) at
    # L = 0.5 / 1 / 1.4 / 2 / 2.5, h = 0.3 (2026-10-18 audit, U17-2;
    # probes/H/logs/f161_probe_unfixed.log reproduces every row). Within
    # |2h - b0| <= |h|/16 the excess is now formed from the small quantities
    # that make it small (`_bend_design_excess`); the sweep and metric are the
    # unit-K pins' (BigFloat twin of the same kernel, ulps of max(|z|, |E|)).
    O = Octopus
    kulps(got, ref, zin) = Float64(abs(big(got) - ref) / big(eps(max(abs(Float64(zin)), abs(Float64(big(zin) - ref))))))
    cerr(got, ref, scale) = Float64(abs(big(got) - ref) / big(eps(Float64(scale))))
    krng = Random.Xoshiro(2026)
    kparts = [(1.0e-3, 2.0e-4, -5.0e-4, 1.0e-4, 2.0e-3, 1.0e-3)]
    for _ in 1:100
        push!(kparts, (1.0e-3 * randn(krng), 1.0e-3 * randn(krng), 1.0e-3 * randn(krng), 1.0e-3 * randn(krng),
                       rand(krng, (-1, 1)) * (2.0e-4 + 4.8e-3 * rand(krng)), 1.0e-3 * randn(krng)))
    end
    setprecision(BigFloat, 256) do
        # Measured 2026-10-21 after the repair (probes/H/logs/f161_probe_fixed*.log):
        # inside the band 2-27 ulp, at its edges (b0/h = 1.9375, 2.0625) up to 43,
        # just outside on the direct form (1.93, 2.07) up to 39; the weak bend
        # h = 0.05 sits at its own class (32-34 here, 42 on its sector orbit).
        # Bounds: the measured worst rounded up to the next power of two, as the
        # unit-K pins are.
        #
        # Held on the COMPILED bend since plan step 9d fix unit FX2 (the review's
        # lead R1-4: the map on the fly forms the design with the kernel's forms,
        # which no compiled Float32 or Float64 bend does any more): its design is
        # formed at compile in 256 bits, so the design's own share of z no longer
        # rounds at the kernel's eps (on the fly up to 37.5 ulp at the band's
        # edges, h = 0.3, L = 1). The compiled pure bend's worst z over the nine
        # ratios, by row: 2.29, 2.21, 3.23, 4.98, 4.74 and 1.89 ulp; transverse
        # 6.62 at worst (fix unit FX2's probe pins_compiled.jl). Bounds: four
        # times that, rounded up to a power of two (the unit-K rule).
        for (h, L, zb) in ((0.3, 0.5, 16), (0.3, 1.0, 16), (0.3, 1.4, 16), (0.3, 2.0, 32), (0.3, 2.5, 32), (0.05, 2.0, 8)),
            ratio in (2.0, 1.99, 2.01, 1.95, 2.05, 1.9375, 2.0625, 1.93, 2.07)
            b0 = ratio * h
            op = compile_runtime(SBendSpec(L=L, h=h, b0=b0, bend_fringe=false))
            wz = 0.0; wt = 0.0
            for u in kparts
                r64 = op(u...)
                rb = O._lattice_bend(big(h), big(b0), big(L), big.(u)...)
                wz = max(wz, kulps(r64[5], rb[5], u[5]))
                for i in (1, 2, 3)
                    wt = max(wt, cerr(r64[i], rb[i], max(abs(Float64(rb[i])), abs(u[i]))))
                end
            end
            @testset let h = h, b0_over_h = ratio, L = L, z_ulps = wz, transverse_ulps = wt
                @test z_ulps <= zb
                @test transverse_ulps <= 32
            end
        end
    end
    # On the frame's axis at b0 = 2h the excess is zero EXACTLY (the audit's
    # one-liner returned z - 2e-3 = 5.8e-17 at L = 2 and -4.0e-17 at L = 1.4):
    # the compiled bend's, and the map's on the fly.
    for L in (1.4, 2.0)
        for r in (compile_runtime(SBendSpec(L=L, h=0.3, b0=0.6, bend_fringe=false))(0.0, 0.0, 0.0, 0.0, 2.0e-3, 0.0),
                  O._lattice_bend(0.3, 0.6, L, 0.0, 0.0, 0.0, 0.0, 2.0e-3, 0.0))
            @test r[5] === 2.0e-3
        end
    end
    # The switch is a rule on the parameters alone (|2h - b0| <= |h|/16), the
    # same on every backend, and both sides are pinned above against the same
    # BigFloat twin, so nothing physics cares about moves across it.
end
@testset "A weak bend's z is near its 256-bit result: the path-length excess from the in-plane chord (plan step 9b unit WB)" begin
    # The rounding triage of 2026-12-08 (category B, `docs/todo.md` row "The weak bend's z"): `_lattice_bend`
    # formed its path-length excess as E_d - dphi/b0 + pz Δ, dividing the departure angle's O(eps px) rounding
    # by b0, so a weak bend's z lost digits as 1/b0, CPU and CUDA alike (no backend comparison could see it):
    # SBendSpec(L = 0.5, angle = a), 2000 particles, 3 turns, z from its 256-bit result in ulps of z's scale,
    # 282 / 149 (Float64 / Float32) at 1e-5, 45817 / 14595 at 1e-7, 2.69e6 / 8.06e5 at 1e-9; the curved-drift
    # branch (|b0| <= |h|/2) kept `(1 + pz) Δ - L` and its eps(L), 166 ulps at h = 2e-5, b0 = 0.9e-5 (one body
    # step, unit WB's kernel probe). Plan step 9b (unit WB) forms the excess from the in-plane chord, the arc
    # being its chord times (theta/2)/sin(theta/2) with theta = b0 Δ, so b0 enters only through theta.
    # Here: each magnet's Float64 and Float32 result on the point's beam (its first 400 particles, inputs
    # rounded to the precision first), one pass, against its own 256-bit evaluation (the precision's magnet
    # widened exactly to BigFloat), in ulps of each coordinate's scale, on the CPU and (where a device is
    # present) on CUDA. Measured on the tree of the change (unit WB's report, CPU and CUDA alike): z at most 3.8
    # ulps (the departure form at h = 0.3, b0 = 0.16, Float32) and every coordinate at most 6.8 (px of the order-4
    # combined-function bend, Float32) on every case but the strong frame-arc one (h = 0.3, b0 = 0.14, L = 2:
    # z 10.4, x's own rounding carried into the chord); on the base tree z read 178.6 (1e-5 rad), 14971 (1e-7),
    # and beyond in Float64. Bounds four times the measurement, rounded up to a power of two: (16, 32), (64, 64).
    # Re-read 2026-12-11 against the Float32 instance's reference with its parameters rounded through Float32 (the
    # rounding simplification batch, unit U2; U2/out/pins_base.out, pins_new.out; Float64 unchanged), the Float32
    # arms (CPU and CUDA alike) moved by -2.0 to +1.5 ulps: the departure form at h = 0.3, b0 = 0.16 z 3.8 -> 1.79,
    # the frame-arc one at b0 = 0.14 z 6.41 / 6.66 -> 7.89 / 8.07 (within its 64), the order-4 combined-function bend
    # at 1e-7 rad 6.76 / 6.26 -> 7.39 / 6.89; every bound stands.
    O = Octopus
    near = (16, 32)                     # z, every coordinate
    cases = (("sector bend 1e-3 rad, L 0.5", SBendSpec(L=0.5, angle=1.0e-3)),
             ("sector bend 1e-5 rad, L 0.5", SBendSpec(L=0.5, angle=1.0e-5)),
             ("sector bend 1e-7 rad, L 0.5", SBendSpec(L=0.5, angle=1.0e-7)),
             ("sector bend 1e-9 rad, L 0.5", SBendSpec(L=0.5, angle=1.0e-9)),
             ("sector bend 1e-12 rad, L 0.5", SBendSpec(L=0.5, angle=1.0e-12)),
             ("sector bend 0.1 rad, L 0.5", SBendSpec(L=0.5, angle=0.1)),
             ("sector bend 1e-5 rad, L 2", SBendSpec(L=2.0, angle=1.0e-5)),
             ("sector bend 1e-9 rad, L 2", SBendSpec(L=2.0, angle=1.0e-9)),
             ("sector bend 0.1 rad, L 2", SBendSpec(L=2.0, angle=0.1)),
             ("sector bend 1e-7 rad, L 2, nst 4", SBendSpec(L=2.0, angle=1.0e-7, nst=4)),
             ("sector bend 1e-7 rad, pole faces 0.1", SBendSpec(L=0.5, angle=1.0e-7, e1=0.1, e2=0.1)),
             ("straight-frame bend, b0 2e-9", SBendSpec(L=0.5, h=0.0, b0=2.0e-9)),
             ("straight-frame bend, b0 0.1, L 2", SBendSpec(L=2.0, h=0.0, b0=0.1)),
             ("curved frame h 2e-5, b0 1.1e-5 (the departure form)", SBendSpec(L=0.5, h=2.0e-5, b0=1.1e-5)),
             ("curved frame h 2e-5, b0 0.9e-5 (the frame-arc form)", SBendSpec(L=0.5, h=2.0e-5, b0=0.9e-5)),
             ("curved frame h 2e-5, b0 4e-5 (b0 = 2h)", SBendSpec(L=0.5, h=2.0e-5, b0=4.0e-5)),
             ("curved frame h 0.3, b0 0.16 (the departure form)", SBendSpec(L=2.0, h=0.3, b0=0.16)),
             ("curved frame h 0.3, b0 0.14 (the frame-arc form)", SBendSpec(L=2.0, h=0.3, b0=0.14), (64, 64)),
             # an order-4 body runs some of its steps backwards (L < 0): the chords are signed with the step
             ("combined-function bend 1e-7 rad, order 4", SBendSpec(L=1.0, angle=1.0e-7, kn=[0.0, 0.3, 2.0], nst=2, integrator_order=4)),
             ("combined-function bend 0.1 rad, order 4", SBendSpec(L=1.0, angle=0.1, kn=[0.0, 0.3, 2.0], nst=2, integrator_order=4)),
             ("quadrupole with b0 2e-9, order 4", QuadrupoleSpec(L=0.4, k1=1.7, b0=2.0e-9, nst=2, integrator_order=4)),
             # Fix unit FXR (the review's lead R1-3): where the chord form acted hardest, a STRAIGHT magnet with a
             # dipole component at a moderate b0, whose 1/b0 loss no triage instance had run: on 76e8c4a z was 218 /
             # 183 ulps of its scale from exact (the quadrupole, Float64 / Float32, the review's 120 particles) and
             # 85.5 / 82.2 (the sextupole at order 2), CPU against CUDA z 687 / 728 on the quadrupole, beyond the
             # class's 128; after the chord form 2.6 / 2.0 and 1.9 / 1.7.
             ("quadrupole with b0 0.01, order 4 (R1-3)", QuadrupoleSpec(L=0.4, k1=1.7, b0=0.01, nst=4, integrator_order=4)),
             ("sextupole with b0 -0.02, order 4 (R1-3)", SextupoleSpec(L=0.3, k2=5.0, b0=-0.02, nst=3, integrator_order=4)))
    setprecision(BigFloat, 256) do
        npart = 400
        base = O._contract_default_initial_rep(npart, Float64)
        names = (:x, :px, :y, :py, :z, :pz)
        inputs(T) = [Tuple(T(getfield(base, k)[i]) for k in names) for i in 1:npart]
        # the distance of `out[i][k]` from the 256-bit `ref[i][k]`, ulps of coordinate k's scale in T
        function far(out, ref, ::Type{T}) where {T}
            d = zeros(6)
            for k in 1:6
                scale = maximum(i -> abs(Float64(ref[i][k])), 1:npart)
                e = maximum(i -> abs(BigFloat(out[i][k]) - ref[i][k]), 1:npart)
                d[k] = scale == 0 ? Float64(e) : Float64(e / BigFloat(eps(T(scale))))
            end
            return d
        end
        device = O._HAS_CUDA && O.CUDA.functional()
        for case in cases
            label, spec = case[1], case[2]
            zb, ab = length(case) == 3 ? case[3] : near
            for T in (Float64, Float32)
                specT = O._cross_backend_in_precision(spec, T)
                opT = compile_runtime(specT)
                # the 256-bit magnet of the SAME instance: the T spec widened exactly (the triage's reference)
                opB = O._lattice_magnet(O._cross_backend_in_precision(specT, BigFloat), Symplectic6DMap(), BigFloat)
                vin = inputs(T)
                ref = [opB(BigFloat.(v)...) for v in vin]
                cpu = far([opT(v...) for v in vin], ref, T)
                @testset let case = label, precision = T, backend = "CPU", z_ulps = cpu[5], worst_ulps = maximum(cpu)
                    @test z_ulps <= zb
                    @test worst_ulps <= ab
                end
                if device
                    rep = O._contract_rep_for_backend(Phase6DRep((T[v[k] for v in vin] for k in 1:6)...), CUDABackend)
                    track!(rep, (opT,), 1; policy=CUDAExecutionPolicy())
                    host = [Array(a) for a in coordinate_arrays(rep)]
                    dev = far([Tuple(host[k][i] for k in 1:6) for i in 1:npart], ref, T)
                    @testset let case = label, precision = T, backend = "CUDA", z_ulps = dev[5], worst_ulps = maximum(dev)
                        @test z_ulps <= zb
                        @test worst_ulps <= ab
                    end
                end
            end
        end
        device || @test_skip "CUDA device not available: the weak bend's z is held near exact on the CPU only"
        # The b0 -> 0 seam: `_body_step` sends b0 = 0 to the drift, so a bend of b0 = 1e-12 and the drift of the
        # same frame must agree up to the exact O(b0) difference. z's jump minus the exact jump, in ulps of z's
        # scale (unit WB's probe, 2000 particles): base 3.3e9 (h = 0), 171 (h = 2e-5), 267 (h = 0.18, L = 1.1)
        # in Float64; on the tree of the change 0.93 / 0.85 / 7.4 (Float32 0 / 0 / 7.0): bounds 4 and 32. Held
        # on the COMPILED bend of b0 = 1e-12 since plan step 9d fix unit FX2 (the review's lead R1-4: the map on
        # the fly forms the design with the kernel's forms, which no compiled bend does any more): 0.93 / 0.85 /
        # 5.31 (Float32 0 / 0 / 7.0; fix unit FX2's probe pins_compiled.jl), the same bounds by the same rule.
        for T in (Float64, Float32), (h, L, bound) in ((0.0, 0.5, 4), (2.0e-5, 0.5, 4), (0.18, 1.1, 32))
            h, L, b0 = T(h), T(L), T(1.0e-12)
            drift(hh, LL, v) = iszero(hh) ? O._lattice_drift(Val(false), hh, LL, v...) : O._lattice_drift(Val(true), hh, LL, v...)
            op = compile_runtime(O._cross_backend_in_precision(SBendSpec(L=Float64(L), h=Float64(h), b0=Float64(b0),
                                                                         bend_fringe=false), T))
            @test typeof(op).parameters[2] === T && typeof(op).parameters[9] === true
            worst = 0.0; scale = 0.0
            for v in inputs(T)
                vb = BigFloat.(v)
                rb = O._lattice_bend(big(h), big(b0), big(L), vb...)
                exact = rb[5] - drift(big(h), big(L), vb)[5]
                got = BigFloat(op(v...)[5]) - BigFloat(drift(h, L, v)[5])
                worst = max(worst, Float64(abs(got - exact))); scale = max(scale, Float64(abs(rb[5])))
            end
            @testset let h = h, L = L, precision = T, seam_ulps = worst / eps(T(scale))
                @test seam_ulps <= bound
            end
        end
    end
end
@testset "bend_fringe is PTC's BEND_FRINGE, on by default for the bend kind and off on the straight kinds; the pole-face geometry follows its parameters (F-160)" begin
    # `bend_fringe` defaulted to true for every lattice-magnet kind, so a
    # straight magnet with a dipole component and `fringe=:multipole` ran PTC's
    # FRINGE_DIPOLE and dropped the dipole from the multipole fringe -- which
    # PTC does only for bends: against MAD-X 5.03.06 PTC the default was off by
    # 4.0e-6 to 1.1e-5 where `bend_fringe=false` agreed to 1.3e-12 (2026-10-18
    # audit, U17-1). The switch now means exactly PTC's BEND_FRINGE (the
    # Maxwell-required hard-edge dipole fringe with FINT/HGAP, and the dipole
    # term's exclusion from the multipole fringe), declared per kind in the
    # schema and read from it; the pole-face geometry (rotation, face
    # curvature, wedge) follows e1/e2/hface on every kind, as PTC's edge maps
    # do, so `e1` on a quadrupole keeps acting (the U9-2 pin) and a bend with
    # `bend_fringe=false` keeps its pole-face rotation.
    O = Octopus
    u = (2.3e-3, 4.1e-4, -1.7e-3, -3.2e-4, 1.5e-3, 9.0e-4)
    track(spec) = collect(compile_runtime(spec)(u...))
    # (i) the declared default, per kind, derived from the registry
    lattice_kinds = sort!([k for (k, m) in O.ELEMENT_META_BY_KIND if m.runtime_type === LatticeMagnet])
    @test length(lattice_kinds) == 6
    for k in lattice_kinds
        pm = O.parameter_schema(ElementSpec{k})[:bend_fringe]
        @testset let kind = k, default = pm.default
            @test default === (k === :sbend)
            @test occursin("BEND_FRINGE", pm.meaning)
        end
    end
    # (ii) a straight magnet with a dipole component: the default is the
    # bend_fringe=false map, bitwise, and differs from bend_fringe=true
    q = (L=0.4, k1=1.7, kn=(0.1,), nst=4, fringe=:multipole, highest_fringe=2)
    @test track(QuadrupoleSpec(; q...)) == track(QuadrupoleSpec(; q..., bend_fringe=false))
    @test track(QuadrupoleSpec(; q...)) != track(QuadrupoleSpec(; q..., bend_fringe=true))
    @test !O._has(compile_runtime(QuadrupoleSpec(; q...)), O.FRINGE_BEND)
    @test track(MultipoleSpec(L=0.3, k0=0.05, k1=1.2, nst=4, fringe=:multipole, highest_fringe=2)) ==
          track(MultipoleSpec(L=0.3, k0=0.05, k1=1.2, nst=4, fringe=:multipole, highest_fringe=2, bend_fringe=false))
    # (iii) the bend keeps it on by default (the PTC fixtures' setting)
    b = (L=1.1, angle=0.198, nst=4, fint1=0.5, fint2=0.5, hgap1=0.03, hgap2=0.03)
    @test track(SBendSpec(; b...)) == track(SBendSpec(; b..., bend_fringe=true))
    @test track(SBendSpec(; b...)) != track(SBendSpec(; b..., bend_fringe=false))
    @test O._has(compile_runtime(SBendSpec(L=1.1, angle=0.198)), O.FRINGE_BEND)
    # (iv) the pole-face geometry follows its parameters, not the switch
    @test track(QuadrupoleSpec(L=0.3, k1=1.2, e1=0.2)) != track(QuadrupoleSpec(L=0.3, k1=1.2))
    @test track(QuadrupoleSpec(L=0.3, k1=1.2, e1=0.2)) == track(QuadrupoleSpec(L=0.3, k1=1.2, e1=0.2, bend_fringe=false))
    @test track(SBendSpec(L=1.0, angle=0.1, e1=0.1, bend_fringe=false)) != track(SBendSpec(L=1.0, angle=0.1, bend_fringe=false))
    @test track(SBendSpec(L=1.0, angle=0.1, hface1=0.02, bend_fringe=false)) != track(SBendSpec(L=1.0, angle=0.1, bend_fringe=false))
    # (v) fint/hgap feed only the switched fringe: set on a straight kind that
    # leaves the switch at its default, they warn; given either way, silence.
    fq = (L=0.3, k1=1.2, fint1=0.5, hgap1=0.03)
    @test_logs (:warn, r"bend_fringe") match_mode=:any compile_runtime(QuadrupoleSpec(; fq...))
    @test_logs min_level=Base.CoreLogging.Warn compile_runtime(QuadrupoleSpec(; fq..., bend_fringe=true))
    @test_logs min_level=Base.CoreLogging.Warn compile_runtime(QuadrupoleSpec(; fq..., bend_fringe=false))
    @test_logs min_level=Base.CoreLogging.Warn compile_runtime(SBendSpec(; b...))
    # (vi) the effectiveness contract's straight probes keep fint/hgap reachable
    @test O._LATTICE_BODY_PROBE.bend_fringe === true
end
@testset "bend_fringe_model selects SAD's hard-edge dipole fringe: refused by name, inert without bend_fringe, its map against an independent reference and BBSCL, symplectic (plan step 7 (c))" begin
    # Plan step 7 (c), owner decision 16 of 2026-12-05 (spelling 2026-12-07): an opt-in
    # SAD-style hard-edge dipole fringe beside PTC's exact map (theory note, Section 6.3.3;
    # `_fringe_dipole_sad`), `:exact` the default. Validation against BBSCL's own code and the
    # order scan: validation/sad_fringe_bbscl_comparison.jl.
    O = Octopus
    lattice_kinds = (:drift, :quadrupole, :sextupole, :octupole, :multipole, :sbend)
    u = (2.3e-3, 4.1e-4, -1.7e-3, -3.2e-4, 1.5e-3, 9.0e-4)
    # (a) The declaration: one table, every lattice kind, the default first.
    @test O._BEND_FRINGE_MODELS == (:exact, :sad)
    for k in lattice_kinds
        pm = O.parameter_schema(O.ElementSpec{k})[:bend_fringe_model]
        @test pm.type === Symbol && pm.default === :exact && pm.alternatives === O._BEND_FRINGE_MODELS
        @test occursin("Inert when bend_fringe is false", pm.meaning)
    end
    @test occursin("bend_fringe_model=:exact", construction_help(SBendSpec))
    @test occursin("bend_fringe_model (its face map", O._LATTICE_BODY_HELP)
    # The one table maps each model to the FRINGE bit its face map is selected on. Tripwire: the
    # table's nonzero bits, by name, are exactly the `FRINGE_BEND_*` bits the two face kernels
    # (`_entrance`, `_exit`) read, enumerated through the parser -- a model added to the table
    # without a face map, or a face map without its model, fails here; the control shows the
    # comparison failing on a synthetic omission (the table without :sad).
    kernel_bits = let src = Meta.parseall(read(joinpath(pkgdir(Octopus), "src", "elements", "lattice_magnets.jl"), String)),
                      found = Set{Symbol}()
        walk(ex, inside) = if ex isa Symbol
            inside && startswith(string(ex), "FRINGE_BEND_") && push!(found, ex)
        elseif ex isa Expr
            fname = ex.head === :function && ex.args[1] isa Expr ?
                (ex.args[1].head === :where ? ex.args[1].args[1] : ex.args[1]).args[1] : nothing
            here = inside || fname in (:_entrance, :_exit)
            foreach(a -> walk(a, here), ex.args)
        end
        walk(src, false)
        found
    end
    table_bits(table) = Set(n for n in names(O; all=true)
                            if startswith(string(n), "FRINGE_BEND_") && getfield(O, n) in values(table) && getfield(O, n) != 0)
    @test !isempty(kernel_bits) && table_bits(O._BEND_FRINGE_MODEL_BITS) == kernel_bits
    @test table_bits((exact=0,)) != kernel_bits                 # the control: the omission is seen
    @test O._BEND_FRINGE_MODELS == keys(O._BEND_FRINGE_MODEL_BITS)
    # (b) The selection is the FRINGE type parameter's: the SAD bit rides beside FRINGE_BEND only.
    sad = compile_runtime(SBendSpec(L=1.1, angle=0.198, bend_fringe_model=:sad))
    exact = compile_runtime(SBendSpec(L=1.1, angle=0.198))
    @test O._has(sad, O.FRINGE_BEND) && O._has(sad, O.FRINGE_BEND_SAD)
    @test O._has(exact, O.FRINGE_BEND) && !O._has(exact, O.FRINGE_BEND_SAD)
    @test collect(sad(u...)) != collect(exact(u...))
    # (c) An invalid model is refused by name at compile, as `bend_model` and `fringe` are, and
    # the message's two remedies build and compile.
    bad = SBendSpec(L=1.1, angle=0.198, bend_fringe_model=:ptc)
    @test_throws "bend_fringe_model must be one of (:exact, :sad); got :ptc. Give bend_fringe_model = :exact" compile_runtime(bad)
    for remedy in (:exact, :sad)
        @test compile_runtime(SBendSpec(L=1.1, angle=0.198, bend_fringe_model=remedy)) isa O.LatticeMagnet
    end
    # (d) FINT/HGAP under :sad: SAD's hard-edge map has no such term, and SAD carries it in its
    # soft edge, which a running face with fint * hgap != 0 now takes (F_B = 12 FINT HGAP; plan
    # step 8, the owner's answer 10 of 2026-12-08; until then the compile refused the face by name).
    # Accepted on either face, the soft bit set; a killed face, a product that is zero or the
    # switch off leaves the gap-free :sad kernel, the same type. The soft edge's own pins are the
    # testset "bend_fringe_model = :sad carries SAD's soft edge ...".
    gap(; kw...) = SBendSpec(; L=1.1, angle=0.198, bend_fringe_model=:sad, kw...)
    for soft in (gap(fint1=0.5, hgap1=0.03), gap(fint2=0.4, hgap2=0.02))
        @test O._has(compile_runtime(soft), O.FRINGE_SAD_SOFT_EDGE)
    end
    @test !O._has(compile_runtime(SBendSpec(L=1.1, angle=0.198, fint1=0.5, hgap1=0.03, bend_fringe_model=:exact)),
                  O.FRINGE_SAD_SOFT_EDGE)
    for hard in (gap(fint1=0.0, hgap1=0.03), gap(fint1=0.5, hgap1=0.0), gap(fint1=0.5, hgap1=0.03, kill_ent_fringe=true))
        @test typeof(compile_runtime(hard)) === typeof(sad)
    end
    # With the switch off the integrals feed nothing, and nothing runs either.
    @test !O._has(compile_runtime(gap(fint1=0.5, hgap1=0.03, bend_fringe=false)), O.FRINGE_BEND)
    # (e) Inert with bend_fringe off: the same type and the same map as without the option.
    off_sad = compile_runtime(SBendSpec(L=1.1, angle=0.198, e1=0.05, bend_fringe=false, bend_fringe_model=:sad))
    off = compile_runtime(SBendSpec(L=1.1, angle=0.198, e1=0.05, bend_fringe=false))
    @test typeof(off_sad) === typeof(off) && off_sad(u...) === off(u...)
    # A straight kind's switch is off by its declared default: a :sad request there would be read
    # and do nothing, so it warns once by name; given bend_fringe either way, silence.
    @test_logs (:warn, r"bend_fringe_model = :sad selects the face map") compile_runtime(
        QuadrupoleSpec(L=0.4, k1=1.2, b0=0.05, bend_fringe_model=:sad))
    @test_logs compile_runtime(QuadrupoleSpec(L=0.4, k1=1.2, b0=0.05, bend_fringe=false, bend_fringe_model=:sad))
    @test_logs compile_runtime(QuadrupoleSpec(L=0.4, k1=1.2, b0=0.05, bend_fringe=true, bend_fringe_model=:sad))
    @test compile_runtime(QuadrupoleSpec(L=0.4, k1=1.2, b0=0.05, bend_fringe=false, bend_fringe_model=:sad))(u...) ===
          compile_runtime(QuadrupoleSpec(L=0.4, k1=1.2, b0=0.05))(u...)
    # (f) The face's values against a reference computed independently: the time-one flow of
    # its generator F(y, px, delta) = Y(y) px / sqrt((1+delta)^2 - px^2),
    # Y = b y^2/2 - b b1^2 y^4/24 (b = sigma b1), whose y, px, delta are constants of the flow,
    # so x += dF/dpx, py -= dF/dy, z += dF/ddelta with the derivatives by ForwardDiff, not by
    # the kernel's closed form. Agreement to 4 ulps of each coordinate's value at points from
    # beam size to 5 cm, both faces, three momenta.
    generator(b1, σ) = v -> begin                    # v = (y, px, delta)
        b = σ * b1
        (b * v[1]^2 / 2 - b * b1^2 * v[1]^4 / 24) * v[2] / sqrt((1 + v[3])^2 - v[2]^2)
    end
    for b1 in (0.1309, -0.15, 0.18), σ in (1.0, -1.0), delta in (0.0, 0.05, -0.08),
        (x, px, y, py, z) in ((1.0e-3, 2.0e-4, -2.0e-3, 1.0e-4, 3.0e-3), (-2.0e-2, 5.0e-3, 1.5e-2, -4.0e-3, -1.0e-2),
                              (4.0e-2, -4.0e-2, -5.0e-2, 3.0e-2, 5.0e-2))
        g = ForwardDiff.gradient(generator(b1, σ), [y, px, delta])
        ref = (x + g[2], px, y, py - g[1], z + g[3], delta)
        got = O._fringe_dipole_sad(b1, σ, x, px, y, py, z, delta)
        @test all(abs(got[k] - ref[k]) <= 4 * eps(abs(ref[k])) for k in 1:6)
    end
    # The identity without a dipole, as the exact face.
    @test O._fringe_dipole_sad(0.0, 1.0, u...) === u
    # (g) Against BBSCL's own lines (the step-3 and step-5 extracts of `mbcore_KO`, run by the
    # harness of validation/sad_fringe_bbscl/ and stored with their inputs): every row of the
    # committed table, both faces, within the comparison script's 4 ulps of each coordinate's
    # scale over a (bend, amplitude class) group of 24 rows (measured 1.0). BBSCL's step-5 px is
    # its body frame's, opposite in sign to the exit's physical px (measured: fed unchanged, the
    # exit face is off by the fringe's own size).
    table = joinpath(pkgdir(Octopus), "validation", "reference", "sad_fringe_bbscl_24b5eaf.tsv")
    rows = [parse.(Float64, split(l, '\t')) for l in eachline(table) if !startswith(l, "#")]
    @test length(rows) == 288
    worst_face = 0.0
    for first_row in 1:24:length(rows)
        group = rows[first_row:first_row + 23]
        for (cols, σ, flip) in ((18:23, 1.0, false), (24:29, -1.0, true))
            got = map(group) do r
                b1 = (r[2] + r[3]) / r[1]
                q = r[6:11]
                o = O._fringe_dipole_sad(b1, σ, q[1], flip ? -q[2] : q[2], q[3], q[4], q[5], q[6])
                (o[1], flip ? -o[2] : o[2], o[3], o[4], o[5], o[6])
            end
            for k in 1:6
                scale = maximum(r -> abs(r[cols[k]]), group)
                d = maximum(i -> abs(got[i][k] - group[i][cols[k]]), eachindex(group))
                worst_face = max(worst_face, iszero(d) ? 0.0 : d / eps(scale))
            end
        end
    end
    @test worst_face <= 4
    # (h) The element applies the face at both ends, in the face frame, honouring the kill flags
    # and the dipole strength the exact face sees (`_bend_strength`, b0 + kn[1]; here b0 alone or the drift-kick kn[1] alone):
    # without pole faces a :sad bend IS sad-face(+1) . body . sad-face(-1), bit for bit, the
    # body being the same bend compiled without its fringe.
    for (spec_kw, b1) in (((L=1.1, angle=0.198), 0.198 / 1.1),
                          ((L=1.1, angle=0.198, nst=4, bend_model=:drift_kick), 0.198 / 1.1),
                          ((L=0.8, h=0.1, b0=0.12), 0.12))
        body = compile_runtime(SBendSpec(; spec_kw..., bend_fringe=false))
        whole = compile_runtime(SBendSpec(; spec_kw..., bend_fringe_model=:sad))
        entry_killed = compile_runtime(SBendSpec(; spec_kw..., bend_fringe_model=:sad, kill_ent_fringe=true))
        exit_killed = compile_runtime(SBendSpec(; spec_kw..., bend_fringe_model=:sad, kill_exi_fringe=true))
        @test whole(u...) === O._fringe_dipole_sad(b1, -1.0, body(O._fringe_dipole_sad(b1, 1.0, u...)...)...)
        @test entry_killed(u...) === O._fringe_dipole_sad(b1, -1.0, body(u...)...)
        @test exit_killed(u...) === body(O._fringe_dipole_sad(b1, 1.0, u...)...)
    end
    # (i) Symplectic exactly, not to an order: the dual Jacobian of a face and of a whole :sad
    # combined-function bend with pole faces and every other fringe, max |J' S J - S|, at points up
    # to 5 cm (measured 2026-12-07 at most 1.7e-18 for a face and 1.9e-15 for the bend, whose
    # :exact twin measures 2.3e-15; tolerance 1e-13, about fifty times the bend's).
    S6 = zeros(6, 6)
    for (q, p) in ((1, 2), (3, 4), (5, 6))
        S6[q, p] = 1.0; S6[p, q] = -1.0
    end
    residual(f, q) = (J = ForwardDiff.jacobian(v -> collect(f(v...)), collect(q)); maximum(abs, J' * S6 * J - S6))
    cfbend = compile_runtime(SBendSpec(L=1.1, angle=0.198, k1=0.6, k2=5.0, nst=2, e1=0.1, e2=0.05,
                                       hface1=0.02, fringe=:all, highest_fringe=2, bend_fringe_model=:sad))
    for q in (u, (2.0e-2, -1.0e-2, 3.0e-2, 2.0e-2, -1.0e-2, 0.05), (-5.0e-2, 4.0e-2, 5.0e-2, -3.0e-2, 1.0e-2, -0.08))
        @test residual((v...) -> O._fringe_dipole_sad(0.18, 1.0, v...), q) < 1.0e-13
        @test residual((v...) -> O._fringe_dipole_sad(0.18, -1.0, v...), q) < 1.0e-13
        @test residual(cfbend, q) < 1.0e-13
    end
    # (j) Float32 computes in Float32 (the polynomial's literals are integers): the face infers
    # an all-Float32 tuple and a Float32 :sad bend tracks within Float32 rounding of the Float64 one.
    u32 = Float32.(u)
    @test @inferred(O._fringe_dipole_sad(0.18f0, 1.0f0, u32...)) isa NTuple{6,Float32}
    b32 = compile_runtime(SBendSpec{Float32}(L=1.1f0, angle=0.198f0, bend_fringe_model=:sad))
    @test b32(u32...) isa NTuple{6,Float32}
    @test all(isapprox.(collect(b32(u32...)), collect(sad(Float64.(u32)...)); rtol=1.0e-5, atol=1.0e-9))
    # (k) The effectiveness probe reaches the option: at a gap-free working point the generic
    # move (:exact -> :sad) alone moves every lattice kind's map. Since plan step 8 (the owner's
    # answer 10 (iii)) that point is the contract's per-key baseline (`_effectiveness_key_baseline`,
    # the gaps withdrawn from the shared probe, whose integrals keep fint/hgap reachable), and no
    # coupled move remains for the model.
    for k in lattice_kinds
        probe = Dict{Symbol,Any}(pairs(O.DEFAULT_ELEMENT_PARAM_PROBES[k]))
        ctor = O.element_meta(O.ElementSpec{k}).friendly_constructor
        @test O._perturb_coupled_overrides(k, :bend_fringe_model, probe) === nothing
        over = O._effectiveness_key_baseline(k, :bend_fringe_model, probe)
        @test over isa Dict{Symbol,Any} && over[:hgap1] == 0.0 && over[:hgap2] == 0.0
        gapfree = merge(probe, over)
        base = compile_runtime(ctor(; gapfree...))(u...)
        moved = compile_runtime(ctor(; merge(gapfree, Dict{Symbol,Any}(:bend_fringe_model => :sad))...))(u...)
        @testset let kind = k
            @test maximum(abs.(collect(moved) .- collect(base))) > 1.0e-15
        end
    end
end
@testset "bend_fringe_model = :sad carries SAD's soft edge with F_B = 12 FINT HGAP: one extent rule, selected at compile, its map against its generator and BBSCL, symplectic, the reference unmoved (plan step 8)" begin
    # The owner's answer 10 of 2026-12-08 to plan step 7's questions: under :sad a running face
    # whose fint * hgap is nonzero carries SAD's linear soft-edge fringe (BBSCL mbcore_KO steps 2
    # and 6, F1 = 0, FB = 12 FINT HGAP, DISFRIN = 0) beside the hard edge, where plan step 7 (c)
    # refused it (theory note, Section 6.3.3, "FINT/HGAP"; `_fringe_dipole_sad_soft`).
    # Validation against BBSCL's own code: validation/sad_fringe_bbscl_comparison.jl, sections 4-5.
    O = Octopus
    u = (2.3e-3, 4.1e-4, -1.7e-3, -3.2e-4, 1.5e-3, 9.0e-4)
    # (a) One extent rule, read by every consumer. Tripwire through the parser: the functions of
    # lattice_magnets.jl that call `_sad_soft_edge_extent` are exactly the two face kernels, the
    # compile's selection and the rounding class's range guard, and the rule's `12 * fint * hgap` is
    # written nowhere else in src/elements;
    # the control drops the selection's call from a parsed copy and the comparison sees it.
    src_file = joinpath(pkgdir(Octopus), "src", "elements", "lattice_magnets.jl")
    parsed = Meta.parseall(read(src_file, String))
    fname(ex) = ex isa Expr && ex.head in (:function, :(=)) && ex.args[1] isa Expr ?
        let sig = ex.args[1].head === :where ? ex.args[1].args[1] : ex.args[1]
            sig isa Expr && sig.head === :call ? sig.args[1] : nothing
        end : nothing
    function callers(tree, callee)
        found = Set{Any}()
        walk(ex, owner) = if ex isa Expr
            # a definition's body is its own; its signature is no call
            fname(ex) === nothing || return foreach(a -> walk(a, fname(ex)), ex.args[2:end])
            ex.head === :call && ex.args[1] === callee && owner !== nothing && push!(found, owner)
            foreach(a -> walk(a, owner), ex.args)
        end
        walk(tree, nothing)
        found
    end
    consumers = Set([:_entrance, :_exit, :_sad_soft_edge_runs, :_sad_soft_edge_unmeasured])
    @test callers(parsed, :_sad_soft_edge_extent) == consumers
    # the control: a parsed copy of the file whose `_sad_soft_edge_runs` no longer calls the rule
    omitted = let tree = deepcopy(parsed)
        strip!(ex) = if ex isa Expr
            if fname(ex) === :_sad_soft_edge_runs
                ex.args[2] = :(return false)
            else
                foreach(strip!, ex.args)
            end
        end
        strip!(tree)
        tree
    end
    @test callers(omitted, :_sad_soft_edge_extent) == setdiff(consumers, [:_sad_soft_edge_runs])
    mentions(ex, names) = ex in names || (ex isa QuoteNode && mentions(ex.value, names)) ||
        (ex isa Expr && any(a -> mentions(a, names), ex.args))
    integrals = (:fint, :hgap, :fint1, :fint2, :hgap1, :hgap2)
    twelves = Ref(0)
    count12(ex) = if ex isa Expr
        ex.head === :call && ex.args[1] === :* && any(==(12), ex.args[2:end]) && mentions(ex, integrals) && (twelves[] += 1)
        foreach(count12, ex.args)
    end
    for f in readdir(joinpath(pkgdir(Octopus), "src", "elements"); join=true)
        endswith(f, ".jl") && count12(Meta.parseall(read(f, String)))
    end
    @test twelves[] == 1                                   # the rule's own definition, and no copy
    @test O._sad_soft_edge_extent(0.5, 0.03) === 12 * 0.5 * 0.03
    # (b) Selected at compile: the bit rides beside FRINGE_BEND_SAD only, set iff a running face
    # carries a nonzero extent (every combination of the switch, the model and the request).
    for mode in O._FRINGE_MODES, bf in (false, true), geometry in (false, true), model in O._BEND_FRINGE_MODELS,
        soft in (false, true)
        bits = O._fringe_bits(mode, bf, geometry, model; sad_soft_edge=soft)
        @test (bits & O.FRINGE_SAD_SOFT_EDGE != 0) == (bf && model === :sad && soft)
        bits & O.FRINGE_SAD_SOFT_EDGE != 0 && @test bits & O.FRINGE_BEND_SAD != 0
    end
    runs(; f1=0.0, g1=0.0, f2=0.0, g2=0.0, k1=false, k2=false, bf=true, model=:sad) =
        O._sad_soft_edge_runs(bf, model, f1, f2, g1, g2, k1, k2)
    @test runs(f1=0.5, g1=0.03) && runs(f2=0.4, g2=0.02) && runs(f1=0.5, g1=0.03, k2=true)
    @test !runs() && !runs(f1=0.5) && !runs(g2=0.02) && !runs(f1=0.5, g1=0.03, k1=true)
    @test !runs(f1=0.5, g1=0.03, model=:exact) && !runs(f1=0.5, g1=0.03, bf=false)
    # (c) The face against a reference computed independently: the time-one flow of its generator
    # F = sigma dx px delta / p - (dy y^2 / 2 - dya y^4 / 4) / p - dx delta sin(e), with
    # dx = F_B^2 b1 / 24, dy = F_B b1^2 / 6, dya = 4 dy / F_B^2, whose y, px, delta are constants of
    # the flow, so x += dF/dpx, py -= dF/dy, z += dF/ddelta by ForwardDiff; 4 ulps of each value.
    generator(b1, fb, e, σ) = v -> begin                 # v = (y, px, delta)
        p = 1 + v[3]; dx = fb^2 * b1 / 24; dy = fb * b1^2 / 6; dya = 4 * dy / fb^2
        σ * dx * v[2] * v[3] / p - (dy * v[1]^2 / 2 - dya * v[1]^4 / 4) / p - dx * v[3] * sin(e)
    end
    for b1 in (0.1309, -0.15), fb in (0.18, 0.012), e in (0.0, 0.05, -0.08), σ in (1.0, -1.0), delta in (0.0, 0.05, -0.08),
        (x, px, y, py, z) in ((1.0e-3, 2.0e-4, -2.0e-3, 1.0e-4, 3.0e-3), (-2.0e-2, 5.0e-3, 1.5e-2, -4.0e-3, -1.0e-2))
        g = ForwardDiff.gradient(generator(b1, fb, e, σ), [y, px, delta])
        ref = (x + g[2], px, y, py - g[1], z + g[3], delta)
        got = O._fringe_dipole_sad_soft(b1, fb, e, σ, x, px, y, py, z, delta)
        @test all(abs(got[k] - ref[k]) <= 4 * eps(abs(ref[k])) for k in 1:6)
    end
    # the identity without a dipole or without an extent, as SAD's FB != 0 test
    @test O._fringe_dipole_sad_soft(0.0, 0.18, 0.05, 1.0, u...) === u
    @test O._fringe_dipole_sad_soft(0.18, 0.0, 0.05, 1.0, u...) === u
    # (d) The element applies it in SAD's order, per face, in the face frame: without pole faces a
    # soft-edged :sad bend IS soft(+1) . hard(+1) . body . hard(-1) . soft(-1) bit for bit, each
    # face with its own extent (zero skips it), honouring the kill flags.
    sad_kw = (L=1.1, angle=0.198)
    b1 = 0.198 / 1.1
    body = compile_runtime(SBendSpec(; sad_kw..., bend_fringe=false))
    hard_in(q) = O._fringe_dipole_sad(b1, 1.0, q...)
    hard_out(q) = O._fringe_dipole_sad(b1, -1.0, q...)
    soft_in(fb, q) = O._fringe_dipole_sad_soft(b1, fb, 0.0, 1.0, q...)
    soft_out(fb, q) = O._fringe_dipole_sad_soft(b1, fb, 0.0, -1.0, q...)
    fb1 = O._sad_soft_edge_extent(0.5, 0.03); fb2 = O._sad_soft_edge_extent(0.4, 0.02)
    both = compile_runtime(SBendSpec(; sad_kw..., fint1=0.5, hgap1=0.03, fint2=0.4, hgap2=0.02, bend_fringe_model=:sad))
    @test both(u...) === soft_out(fb2, hard_out(body(hard_in(soft_in(fb1, u))...)))
    exit_only = compile_runtime(SBendSpec(; sad_kw..., fint2=0.4, hgap2=0.02, bend_fringe_model=:sad))
    @test exit_only(u...) === soft_out(fb2, hard_out(body(hard_in(u)...)))
    killed_in = compile_runtime(SBendSpec(; sad_kw..., fint1=0.5, hgap1=0.03, fint2=0.4, hgap2=0.02,
                                         kill_ent_fringe=true, bend_fringe_model=:sad))
    @test killed_in(u...) === soft_out(fb2, hard_out(body(u...)))
    # and it moves the map: the soft edge is not inert
    @test both(u...) !== compile_runtime(SBendSpec(; sad_kw..., bend_fringe_model=:sad))(u...)
    # (e) Against BBSCL's own lines (the step-2 and step-6 extracts beside steps 3 and 5, run by
    # validation/sad_fringe_bbscl/sad_soft_edge_harness.cu and stored with their inputs): every row,
    # each soft face alone and each face's soft and hard edge chained, within the comparison
    # script's 8 ulps of each coordinate's scale over a group of 24 rows (measured 2.0). Step 6's
    # px is the body frame's, as step 5's.
    table = joinpath(pkgdir(Octopus), "validation", "reference", "sad_fringe_bbscl_soft_24b5eaf.tsv")
    rows = [parse.(Float64, split(l, '\t')) for l in eachline(table) if !startswith(l, "#")]
    @test length(rows) == 288 && all(length(r) == 49 for r in rows)
    flip(q) = (q[1], -q[2], q[3], q[4], q[5], q[6])
    worst_soft = 0.0
    for first_row in 1:24:length(rows)
        group = rows[first_row:first_row + 23]
        arms = (
            (26:31, r -> O._fringe_dipole_sad_soft((r[2] + r[3]) / r[1], r[6], r[4] * r[2], 1.0, r[8:13]...)),
            (32:37, r -> flip(O._fringe_dipole_sad_soft((r[2] + r[3]) / r[1], r[7], r[5] * r[2], -1.0, flip(r[8:13])...))),
            (38:43, r -> O._fringe_dipole_sad((r[2] + r[3]) / r[1], 1.0,
                             O._fringe_dipole_sad_soft((r[2] + r[3]) / r[1], r[6], r[4] * r[2], 1.0, r[8:13]...)...)),
            (44:49, r -> flip(O._fringe_dipole_sad_soft((r[2] + r[3]) / r[1], r[7], r[5] * r[2], -1.0,
                             O._fringe_dipole_sad((r[2] + r[3]) / r[1], -1.0, flip(r[8:13])...)...))),
        )
        for (cols, f) in arms
            got = map(f, group)
            for k in 1:6
                scale = maximum(r -> abs(r[cols[k]]), group)
                d = maximum(i -> abs(got[i][k] - group[i][cols[k]]), eachindex(group))
                worst_soft = max(worst_soft, iszero(d) ? 0.0 : d / eps(scale))
            end
        end
    end
    @test worst_soft <= 8
    # (f) Symplectic exactly: the dual Jacobian of each soft face, and of a whole soft-edged
    # combined-function bend with pole faces and every other fringe, max |J' S J - S| (measured
    # 2026-12-08 at most 2.2e-19 for a soft face; tolerance 1e-13, the hard edge's).
    S6 = zeros(6, 6)
    for (q, p) in ((1, 2), (3, 4), (5, 6))
        S6[q, p] = 1.0; S6[p, q] = -1.0
    end
    residual(f, q) = (J = ForwardDiff.jacobian(v -> collect(f(v...)), collect(q)); maximum(abs, J' * S6 * J - S6))
    cfsoft = compile_runtime(SBendSpec(L=1.1, angle=0.198, k1=0.6, k2=5.0, nst=2, e1=0.1, e2=0.05, hface1=0.02,
                                       fint1=0.5, hgap1=0.03, fint2=0.4, hgap2=0.02, fringe=:all, highest_fringe=2,
                                       bend_fringe_model=:sad))
    for q in (u, (2.0e-2, -1.0e-2, 3.0e-2, 2.0e-2, -1.0e-2, 0.05), (-5.0e-2, 4.0e-2, 5.0e-2, -3.0e-2, 1.0e-2, -0.08))
        @test residual((v...) -> O._fringe_dipole_sad_soft(0.18, 0.18, 0.05, 1.0, v...), q) < 1.0e-13
        @test residual((v...) -> O._fringe_dipole_sad_soft(0.18, 0.096, -0.03, -1.0, v...), q) < 1.0e-13
        @test residual(cfsoft, q) < 1.0e-13
    end
    # (g) The constant -dx sin(e) cancels the face frame's reference momentum, so the reference
    # particle leaves a soft-edged bend with pole faces unmoved (BBSCL's core does too; measured).
    for (L, angle, f1, f2) in ((1.1, 0.198, 0.25, 0.4), (0.8, -0.12, -0.3, 0.2), (2.0, 0.05, 0.5, 0.5))
        bend = compile_runtime(SBendSpec(L=L, angle=angle, e1=f1 * angle, e2=f2 * angle, fint1=0.5, hgap1=0.03,
                                         fint2=0.45, hgap2=0.025, bend_fringe_model=:sad))
        @test all(c -> abs(c) <= 1.0e-18, bend(0.0, 0.0, 0.0, 0.0, 0.0, 0.0))
    end
    # (h) Its departure from PTC's exact map is the theory note's: on the vertical axis the linear
    # vertical focusing parts at first order in delta (PTC's b tan(2 b FG p), SAD's 2 b1^2 FG / p),
    # the cubics cancel (the identification F_B = 12 FG), and SAD alone shifts x by sigma dx delta / p.
    for σ in (1.0, -1.0), delta in (0.05, -0.05)
        q = (0.0, 0.0, 2.0e-3, 0.0, 0.0, delta)
        p = 1 + delta; fg = 0.5 * 0.03; b = σ * 0.18
        sadf = σ > 0 ? O._fringe_dipole_sad(0.18, σ, O._fringe_dipole_sad_soft(0.18, O._sad_soft_edge_extent(0.5, 0.03), 0.0, σ, q...)...) :
                       O._fringe_dipole_sad_soft(0.18, O._sad_soft_edge_extent(0.5, 0.03), 0.0, σ, O._fringe_dipole_sad(0.18, σ, q...)...)
        d = O._fringe_dipole_exact(0.18, 0.5, 0.03, σ, q...) .- sadf
        @test isapprox(d[4], 2.0e-3 * (b * tan(2 * b * fg * p) - 2 * 0.18^2 * fg / p); rtol=1.0e-9)
        @test isapprox(d[1], b * 4.0e-6 * tan(2 * b * fg * p)^2 / (2p) + b * 0.18^2 * 1.6e-11 / (24p) -
                             σ * O._sad_soft_edge_extent(0.5, 0.03)^2 * 0.18 / 24 * delta / p; rtol=1.0e-9)
    end
    # (i) Float32 computes in Float32 (integer literals; sin of a Float32 angle): the soft face
    # infers an all-Float32 tuple and a Float32 soft-edged bend tracks within Float32 rounding of
    # the Float64 one.
    u32 = Float32.(u)
    @test @inferred(O._fringe_dipole_sad_soft(0.18f0, 0.18f0, 0.05f0, 1.0f0, u32...)) isa NTuple{6,Float32}
    b32 = compile_runtime(SBendSpec{Float32}(L=1.1f0, angle=0.198f0, e1=0.05f0, fint1=0.5f0, hgap1=0.03f0,
                                              bend_fringe_model=:sad))
    b64 = compile_runtime(SBendSpec(L=1.1, angle=0.198, e1=Float64(0.05f0), fint1=Float64(0.5f0), hgap1=Float64(0.03f0),
                                    bend_fringe_model=:sad))
    @test O._has(b32, O.FRINGE_SAD_SOFT_EDGE) && b32(u32...) isa NTuple{6,Float32}
    @test all(isapprox.(collect(b32(u32...)), collect(b64(Float64.(u32)...)); rtol=1.0e-5, atol=1.0e-9))
end
@testset "The conventions note's SAD cubic carries the code's 1/(1+delta) (F-164)" begin
    # docs/theory/lattice_hamiltonian_and_conventions.md 6.3.1 wrote the SAD
    # cubic of the hard-edge dipole fringe without the `1/(1+delta)` that the
    # code (`c3 = b^2/(72 fg)/p`) and PTC carry, and with the z term one power
    # short: the pair is the exact kick of V = b^2 y^4 / (72 FG (1+delta)),
    # dp_y = -dV/dy, dz = +dV/ddelta in the z = s - l convention (2026-10-18
    # audit, U17-6; PTC agreement to 4e-12 at delta = 0.09 where the
    # factor-free form parts by 8e-8). The note states the code's pair and the
    # kernel still forms it that way: two textual tripwires, one each.
    note = read(joinpath(pkgdir(Octopus), "docs", "theory", "lattice_hamiltonian_and_conventions.md"), String)
    @test occursin("\\frac{b^2y^3}{18\\,FG\\,(1+\\delta)}", note)
    @test occursin("\\frac{b^2y^4}{72\\,FG\\,(1+\\delta)^2}", note)
    @test !occursin("\\Delta z=+\\frac{b^2y^4}{72\\,FG}\\cdot\\frac{1+\\delta}{(1+\\delta)^2}", note)
    # and the field is the dipole strength `b` (`b = σ b1` in `_fringe_dipole_exact`), not the
    # frame curvature `h`, which the note wrote in all three formulas until 2026-10-22 against
    # its own parenthesis and the kernel (fix batch 4a lead D18; 2026-10-18 audit F-241/U48-5)
    @test !occursin("\\frac{h^2y^3}", note) && !occursin("\\frac{h^2y^4}", note)
    src = read(joinpath(pkgdir(Octopus), "src", "elements", "lattice_magnets.jl"), String)
    @test occursin("c3 = b * b / (72 * fg) / p", src) && occursin("py -= 4 * c3 * y^3", src) && occursin("z -= c3 * y^4 / p", src)
    # And the kick IS that of V: at the exit face with fint*hgap != 0, the cubic's
    # share of (dp_y, dz) at two deltas scales as 1/(1+delta) and 1/(1+delta)^2
    # relative to each other, read off the kernel by differencing against the
    # same face with the integrals' cubic removed through fg -> 0 at fixed
    # Phi (the main fringe term depends on fg too, so compare the DIFFERENCE
    # of two gap values, which isolates the fg-dependent part, and check the
    # delta scaling of its cubic-in-y component by a y^3 / y^4 fit).
    O = Octopus
    function cubic_share(delta, y)
        a = O._fringe_dipole_exact(0.3, 0.5, 0.03, 1.0, 0.0, 0.0, y, 0.0, 0.0, delta)
        b = O._fringe_dipole_exact(0.3, 0.5, 0.0, 1.0, 0.0, 0.0, y, 0.0, 0.0, delta)
        return a[4] - b[4], a[5] - b[5]
    end
    # The fg-dependent part at small y: the cubic (y^3 in py, y^4 in z) plus
    # the main term's fg pieces (linear in y and higher). Isolate the cubic by
    # the odd/even y combination y^3: f(y) - 2 f(y/2)*... simpler: fit on two y.
    for delta in (0.0, 0.09)
        p1, z1 = cubic_share(delta, 1.0e-3)
        p2, z2 = cubic_share(delta, 2.0e-3)
        # py: main fg term is linear in y (tan Phi's fg share), so the y^3 part is
        # (p2 - 2 p1)/6 per (1e-3)^3; z: main fg share is y^2, the cubic y^4:
        # (z2 - 4 z1)/12 per (1e-3)^4
        c3 = 0.3^2 / (72 * 0.5 * 0.03) / (1 + delta)
        @test isapprox((p2 - 2 * p1) / 6, -4 * c3 * (1.0e-3)^3; rtol=2.0e-3)
        @test isapprox((z2 - 4 * z1) / 12, -c3 * (1.0e-3)^4 / (1 + delta); rtol=2.0e-3)
    end
end
@testset "Thin elements, markers and RBEND" begin
    u = (3.0e-3, 3.0e-4, -2.0e-3, -2.2e-4, 2.0e-3, 1.1e-3)
    S6 = kron(Matrix{Float64}(I, 3, 3), [0.0 1.0; -1.0 0.0])
    function jac(e)
        J = zeros(6, 6)
        for j in 1:6
            v = ComplexF64[u...]
            v[j] += 1e-30im
            J[:, j] = imag.(collect(e(v...))) ./ 1e-30
        end
        return J
    end

    # A marker is the identity, exactly.
    @test collect(compile_runtime(MarkerSpec())(u...)) == collect(u)
    @test compile_runtime(MarkerSpec()) isa Marker

    # Thin kicks are analytic, so they can be checked against the closed form
    # rather than only against each other.
    @test collect(compile_runtime(ThinQuadrupoleSpec(k1l=0.05))(u...))[2] ≈ u[2] - 0.05 * u[1]
    @test collect(compile_runtime(ThinQuadrupoleSpec(k1l=0.05))(u...))[4] ≈ u[4] + 0.05 * u[3]
    @test collect(compile_runtime(ThinSextupoleSpec(k2l=1.2))(u...))[2] ≈
          u[2] - 1.2 * (u[1]^2 - u[3]^2) / 2
    @test collect(compile_runtime(ThinDipoleSpec(k0l=1.0e-3))(u...))[2] ≈ u[2] - 1.0e-3

    # A corrector is the opposite sign to a dipole field of the same magnitude.
    # Getting this backwards would flip every corrector in a lattice.
    @test collect(compile_runtime(HKickerSpec(hkick=1.0e-3))(u...))[2] ≈ u[2] + 1.0e-3
    @test collect(compile_runtime(VKickerSpec(vkick=1.0e-3))(u...))[4] ≈ u[4] + 1.0e-3
    let k = compile_runtime(KickerSpec(hkick=1.0e-4, vkick=-5.0e-5))(u...)
        @test collect(k)[2] ≈ u[2] + 1.0e-4
        @test collect(k)[4] ≈ u[4] - 5.0e-5
    end
    # Thin elements change no position and no energy.
    for s in (ThinQuadrupoleSpec(k1l=0.05), ThinSextupoleSpec(k2l=1.2),
              KickerSpec(hkick=1e-4, vkick=-5e-5), MarkerSpec())
        o = collect(compile_runtime(s)(u...))
        @test o[1] == u[1] && o[3] == u[3] && o[5] == u[5] && o[6] == u[6]
    end

    # Named integrated strengths land in knl/ksl, and the named kinds agree with
    # the general one, exactly as for the thick magnets.
    @test compile_runtime(ThinQuadrupoleSpec(k1l=0.05)).knl == (0.0, 0.05)
    @test compile_runtime(ThinSextupoleSpec(k2sl=0.8)).ksl == (0.0, 0.0, 0.8)
    @test collect(compile_runtime(ThinMultipoleSpec(k1l=0.05, k2l=1.2))(u...)) ==
          collect(compile_runtime(ThinMultipoleSpec(knl=(0.0, 0.05, 1.2)))(u...))
    @test_throws ArgumentError ThinMultipoleSpec(k1l=0.05, knl=(0.0, 0.07))

    # All of them are symplectic, being kicks from a potential.
    for s in (ThinMultipoleSpec(knl=(0.0, 0.05, 1.2), ksl=(0.0, 0.0, 0.8)),
              ThinQuadrupoleSpec(k1l=0.05), ThinSextupoleSpec(k2l=1.2),
              ThinDipoleSpec(k0l=1e-3), KickerSpec(hkick=1e-4, vkick=-5e-5),
              MarkerSpec())
        J = jac(compile_runtime(s))
        @test maximum(abs, J' * S6 * J - S6) < 1.0e-14
    end

    # RBEND is the sector bend with angle/2 added to each face, which is how
    # MAD-X converts it, so it must equal the SBend spelled out that way.
    let ang = 0.198
        a = compile_runtime(RBendSpec(L=1.1, angle=ang, k1=0.6, nst=4))
        b = compile_runtime(SBendSpec(L=1.1, angle=ang, k1=0.6, nst=4,
                                      e1=ang / 2, e2=ang / 2))
        @test collect(a(u...)) == collect(b(u...))
        # e1/e2 are additional face angles on top of the half angle.
        c = compile_runtime(RBendSpec(L=1.1, angle=ang, e1=0.01, nst=4))
        d = compile_runtime(SBendSpec(L=1.1, angle=ang, nst=4,
                                      e1=ang / 2 + 0.01, e2=ang / 2))
        @test collect(c(u...)) == collect(d(u...))
        @test compile_runtime(RBendSpec(L=1.1, angle=ang)) isa LatticeMagnet
        J = jac(compile_runtime(RBendSpec(L=1.1, angle=ang, k1=0.6, nst=4)))
        @test maximum(abs, J' * S6 * J - S6) < 1.0e-13
    end
    @test_throws ArgumentError RBendSpec(L=1.1)
    @test_throws ArgumentError RBendSpec(angle=0.198)

    # Thin elements take misalignments too, through the same frames the thick
    # magnets use. A displaced thin quadrupole feeds down to a dipole kick of
    # exactly k1l*dx, which is the analytic check.
    let dx = 1.0e-3, k1l = 0.05
        a = compile_runtime(ThinQuadrupoleSpec(k1l=k1l))
        b = compile_runtime(ThinQuadrupoleSpec(k1l=k1l, x_offset=dx))
        @test collect(b(u...))[2] - collect(a(u...))[2] ≈ k1l * dx
        @test collect(b(u...))[1] ≈ u[1]                      # still zero length
        J = jac(b)
        @test maximum(abs, J' * S6 * J - S6) < 1.0e-14
    end
    # A misalignment must not be silently ignored: it has to reach the map.
    for (aligned, moved) in ((ThinQuadrupoleSpec(k1l=0.05),
                              ThinQuadrupoleSpec(k1l=0.05, y_offset=1e-3)),
                             (ThinSextupoleSpec(k2l=1.2),
                              ThinSextupoleSpec(k2l=1.2, tilt=0.3)),
                             (KickerSpec(hkick=1e-4),
                              KickerSpec(hkick=1e-4, tilt=0.3)),
                             (ThinMultipoleSpec(knl=(0.0, 0.05)),
                              ThinMultipoleSpec(knl=(0.0, 0.05), x_pitch=1e-3)))
        @test collect(compile_runtime(moved)(u...)) != collect(compile_runtime(aligned)(u...))
    end
    # Zero misalignment compiles to the bare kick, bit for bit, and the flag is
    # a type parameter so the aligned element carries no runtime branch.
    @test collect(compile_runtime(ThinQuadrupoleSpec(k1l=0.05, x_offset=0.0))(u...)) ==
          collect(compile_runtime(ThinQuadrupoleSpec(k1l=0.05))(u...))
    @test typeof(compile_runtime(ThinQuadrupoleSpec(k1l=0.05))) !=
          typeof(compile_runtime(ThinQuadrupoleSpec(k1l=0.05, x_offset=1e-3)))
    @test_throws ArgumentError compile_runtime(
        ThinQuadrupoleSpec(k1l=0.05, x_offset=1e-3, misalign_convention=:middle))

    # Every new kind is registered and discoverable.
    for kd in (:marker, :thin_multipole, :thin_dipole, :thin_quadrupole,
               :thin_sextupole, :hkicker, :vkicker, :kicker)
        @test kd in map(k -> k, summarize_registry().elements)
        @test example_spec(ElementSpec{kd}) isa ElementSpec
    end

    # 2026-10-18 comprehensive audit, F-106 (fix batch 3, unit F): the RAW
    # form of a strength-folding thin kind. `ElementSpec{:thin_quadrupole}(;
    # k1l=0.1)` names a key the schema declares, so the unknown-key warning
    # stayed quiet, and compiled to `knl = ()`: the identity, silently (px 0.0
    # at x = 1e-3 against -1e-4 folded; probe_A_specs.jl A4). The compile
    # constructor now folds the kind's declared named strengths from the ONE
    # registry the friendly constructors and the override guard read
    # (`_FOLDED_NAMED_STRENGTHS`), so both spellings compile to one element;
    # the cases are derived from that registry: every thin kind, every key.
    let thin_kinds = sort!([k for (k, keys) in Octopus._FOLDED_TUPLE_KEYS if keys == (:knl, :ksl)]; by=string)
        @test thin_kinds == [:thin_dipole, :thin_multipole, :thin_quadrupole, :thin_sextupole]
        for k in thin_kinds, (nkey, skey, order) in Octopus._FOLDED_NAMED_STRENGTHS[k],
            (key, tuple_key) in ((nkey, :knl), (skey, :ksl))

            kw = Dict{Symbol,Any}(key => 0.1)
            raw = compile_runtime(ElementSpec{k}(; kw...))
            friendly = compile_runtime(Octopus.ELEMENT_META_BY_KIND[k].friendly_constructor(; kw...))
            @testset let kind = k, key = key
                @test length(getfield(raw, tuple_key)) == order + 1     # was 0
                @test getfield(raw, tuple_key) == getfield(friendly, tuple_key)
                @test collect(raw(u...)) == collect(friendly(u...))
            end
        end
        # One spelling per strength, raw as friendly: both set is refused by name.
        @test_throws ArgumentError compile_runtime(ElementSpec{:thin_quadrupole}(; k1l=0.1, knl=(0.0, 0.2)))
        # A kicker (no fold table) and a friendly spec read as before.
        @test compile_runtime(ElementSpec{:hkicker}(; hkick=1.0e-3)).hkick == 1.0e-3
        @test compile_runtime(ThinQuadrupoleSpec(k1l=0.05)).knl == (0.0, 0.05)
    end
end
@testset "Lattice-magnet body schemas are complete (U9-2)" begin
    # The six kinds compile through ONE `_lattice_magnet`, which reads the
    # same body keys for every kind (23 at U9-2; 24 since plan step 7's
    # `bend_fringe_model`); each schema now declares all of them,
    # merged from one table, so `element_help` is accurate, the unknown-key
    # warning needs no `_extra_tracked_keys` side list, and every key sits
    # under the effectiveness sweep. The key list is DERIVED from the table
    # (`keys(_LATTICE_BODY_PARAMS)`), so the 24 here pins table size, and the
    # per-kind loop pins that the merge actually happened everywhere.
    @test length(Octopus._LATTICE_BODY_KEYS) == 24
    for k in (:drift, :quadrupole, :sextupole, :octupole, :multipole, :sbend)
        sch = Octopus.parameter_schema(Octopus.ElementSpec{k})
        @test all(b -> haskey(sch, b), Octopus._LATTICE_BODY_KEYS)
    end
    # The merge cannot clobber a curated meaning -- later keys win -- so the
    # bend's angle-flavoured `h` and the quadrupole's fold-flavoured `kn`
    # survive the splice.
    @test occursin("angle", Octopus.parameter_schema(SBendSpec)[:h].meaning)
    @test occursin("k1", Octopus.parameter_schema(QuadrupoleSpec)[:kn].meaning)

    # The measured facts that motivated U9-2, pinned through the public API.
    u = (2.3e-3, 4.1e-4, -1.7e-3, -3.2e-4, 1.5e-3, 9.0e-4)
    # `e1` on a quadrupole is read (the audit's 7.7e-7-shift measurement).
    q0 = collect(compile_runtime(QuadrupoleSpec(L=0.3, k1=1.2))(u...))
    q1 = collect(compile_runtime(QuadrupoleSpec(L=0.3, k1=1.2, e1=0.2))(u...))
    @test maximum(abs, q1 .- q0) > 1.0e-9
    # A drift given b0 bends: the kind names the intent, the keys carry the
    # field, the runtime is one function.
    d0 = collect(compile_runtime(DriftSpec(L=0.5))(u...))
    d1 = collect(compile_runtime(DriftSpec(L=0.5, b0=0.02))(u...))
    @test maximum(abs, d1 .- d0) > 1.0e-6
    # The sbend's two formerly-missing keys were va/vs: the soft-edge
    # quadrupole fringe applies to a combined-function bend too.
    s0 = collect(compile_runtime(SBendSpec(L=1.0, angle=0.1, k1=0.6, fringe=:all))(u...))
    s1 = collect(compile_runtime(SBendSpec(L=1.0, angle=0.1, k1=0.6, fringe=:all, va=0.05))(u...))
    @test maximum(abs, s1 .- s0) > 0
    # Negative control: a genuine typo still warns. Completing the schemas
    # replaced the side list; it did not widen what is silently accepted.
    @test_logs (:warn, r"unknown parameter") QuadrupoleSpec(L=0.3, k1=1.2, e1_typo=0.1)
end
@testset "Curved magnets against straight magnets and coordinate changes" begin
    # Measured 2026-08-16. Free space is frame-independent, so a curved DRIFT
    # is EXACTLY a coordinate change: yaw half the arc angle, drift the chord,
    # yaw again. Only z differs, by exactly the arc-minus-chord reference
    # length -- the RBend arc-vs-chord ledger in patch costume (z is measured
    # against the declared reference, and the two constructions declare
    # different reference lengths).
    h, L, k1 = 0.21, 0.7, 1.7
    theta = h * L
    chord = 2 / h * sin(theta / 2)
    us = ((2.3e-3, 4.1e-4, -1.7e-3, -3.2e-4, 1.5e-3, 9.0e-4),
          (0.0, 0.0, 0.0, 0.0, 0.0, 0.0),
          (-1.0e-3, 8.0e-4, 2.0e-3, -6.0e-4, -2.0e-3, -1.2e-3))
    yrot_half = compile_runtime(PatchSpec(angle_y=theta / 2))
    curved_drift = compile_runtime(DriftSpec(L=L, h=h))
    straight_drift = compile_runtime(DriftSpec(L=chord))
    for u in us
        v = collect(yrot_half(straight_drift(yrot_half(u...)...)...))
        w = collect(curved_drift(u...))
        @test maximum(abs, (w .- v)[[1, 2, 3, 4, 6]]) < 5.0e-15
        @test abs(w[5] - v[5] - (L - chord)) < 1.0e-12
    end

    # The same conjugation on a QUADRUPOLE is not exact, and HOW it fails is
    # the measurement. N straight-quad slices along the arc's chords, with two
    # boundary treatments:
    #   (a) free-space yaw patches alone leave field-free WEDGES at every
    #       joint (a straight magnet's map is perpendicular-bounded), an
    #       aggregate that does NOT vanish with N -- measured stalling at
    #       1.32e-4 from N = 16 on, visible on the DESIGN RAY;
    #   (b) rotating each slice's pole faces instead (e1 = e2 = -phi/2, the
    #       RBend face conversion at quadrupole order: exact rotation plus
    #       wedge kick) makes the polygon converge like 1/N, down to a floor
    #       that is PURE Y-PLANE and proportional to y: the curved-frame
    #       off-midplane Maxwell correction Psi_2 = K1(1+hx) (theory note
    #       Section 4.4) that no straight quadrupole carries. Its identity is
    #       pinned by h-scaling, 1.12e-5 -> 3.10e-6 -> 9.29e-7 for
    #       h -> h/2 -> h/4 (dominantly quadratic: one h explicit in Psi_2,
    #       one through the design-orbit offset).
    curved_quad = compile_runtime(QuadrupoleSpec(L=L, h=h, k1=k1, nst=256,
                                                 integrator_order=4))
    function polygon_dev(N; faces)
        phi = theta / N
        c = 2 / h * sin(phi / 2)
        yr = compile_runtime(PatchSpec(angle_y=phi / 2))
        fkw = faces ? (e1=-phi / 2, e2=-phi / 2) : NamedTuple()
        q = compile_runtime(QuadrupoleSpec(; L=c, k1=k1, nst=max(1, cld(256, N)),
                                           integrator_order=4, fkw...))
        dL = L - N * c
        dev = 0.0
        devmid = 0.0
        for u in us
            v = u
            for _ in 1:N
                v = yr(q(yr(v...)...)...)
            end
            d = maximum(abs, collect((v[1], v[2], v[3], v[4], v[5] + dL, v[6])) .-
                             collect(curved_quad(u...)))
            dev = max(dev, d)
            u[3] == 0.0 && u[4] == 0.0 && (devmid = max(devmid, d))
        end
        return dev, devmid
    end
    naive64, _ = polygon_dev(64; faces=false)
    @test naive64 > 5.0e-5                # the wedge aggregate: patches alone
                                          # are the wrong boundary for a field
    d1, _ = polygon_dev(1; faces=true)
    d16, _ = polygon_dev(16; faces=true)
    d64, mid64 = polygon_dev(64; faces=true)
    @test d1 > 5.0e-3                     # one magnet + end patches is NOT the
                                          # curved magnet (measured 8.4e-3)
    @test d16 < d1 / 100                  # ... but the polygon converges
    @test d64 < 1.5e-5                    # measured 1.13e-5, the Psi_2 floor
    @test d64 < naive64 / 5               # and beats the wedge-blind version
    @test mid64 < 5.0e-6                  # the midplane ray converges through
    @test mid64 < d64 / 3                 # the floor (measured 2.1e-6 at
                                          # N=64, 1.3e-7 by N=256): what
                                          # remains is off-midplane content
                                          # only
end
@testset "PTC coverage cannot narrow silently" begin
    r = validate(PTCConsistencyContract())
    @test r.status === :passed
    # Every declared spec must have been compared, not just the ones the
    # committed table happens to carry.
    # Implied by `status === :passed` above, not independent (2026-08-05_b
    # audit, U17b-5): the contract returns a FAILURE carrying no metrics at all
    # when any declared spec is uncompared, so a passing status already means
    # every spec was. The line that actually pins this is the truncation
    # mutation control below.
    @test r.metrics[:cases] == length(Octopus._ptc_reference_specs())

    # The guard must be able to fire, or it is decoration: drop one case's rows
    # from a copy of the table and the contract has to fail naming it rather
    # than pass on the remaining cases.
    source = Octopus._ptc_reference_path(PTCConsistencyContract())
    mktempdir() do dir
        truncated = joinpath(dir, "ptc_madx_truncated.tsv")
        open(truncated, "w") do io
            for line in eachline(source)
                startswith(line, "drift\t") && continue
                println(io, line)
            end
        end
        narrowed = validate(PTCConsistencyContract(path=truncated))
        @test narrowed.status === :failed
        @test occursin("drift", narrowed.message)
    end
end
@testset "PTC rows cannot be lost silently: one dropped row, one malformed row (F-115)" begin
    # The generator writes every case's particles alike (`PARTICLES`, indices
    # 1:P, in validation/generate_ptc_reference.jl) and the contract derives
    # that invariant from the table itself: a case whose particle set is not
    # exactly 1:P fails by name, a data row that is not 14 tab-separated
    # numeric fields fails naming its line, and a row naming no declared case
    # is counted. Until this fix a malformed row was `continue`d and a case kept
    # its coverage after one surviving row, so a table that lost rows narrowed
    # the comparison under a passing verdict (2026-10-18 audit, F-115; measured
    # on the unfixed tree: one `drift` row dropped -> :passed, metrics[:rows]
    # 304; one tab removed -> :passed, the row skipped).
    source = Octopus._ptc_reference_path(PTCConsistencyContract())
    whole = validate(PTCConsistencyContract())
    @test whole.status === :passed
    @test whole.metrics[:rows] == whole.metrics[:cases] * whole.metrics[:particles_per_case]
    @test whole.metrics[:particles_per_case] >= 2      # 1:P with P = 1 would prove little
    @test whole.metrics[:rows_unmatched] == 0          # every row names a declared case
    mktempdir() do dir
        # (i) one row of one case lost: the coverage check needs a case with
        #     NO rows and cannot see it; the completeness check must.
        lost = joinpath(dir, "ptc_madx_lost_row.tsv")
        open(lost, "w") do io
            for line in eachline(source)
                startswith(line, "drift\t3\t") && continue
                println(io, line)
            end
        end
        r1 = validate(PTCConsistencyContract(path=lost))
        @test r1.status === :failed
        @test occursin("drift", r1.message) && occursin("[1, 2, 4, 5]", r1.message)
        # (ii) one tab lost from one row: 13 fields instead of 14, formerly skipped.
        malformed = joinpath(dir, "ptc_madx_malformed.tsv")
        nline = 0
        open(malformed, "w") do io
            for (i, line) in enumerate(eachline(source))
                if startswith(line, "drift\t2\t")
                    nline = i
                    line = replace(line, "\t" => " "; count=1)
                end
                println(io, line)
            end
        end
        @test nline > 0
        r2 = validate(PTCConsistencyContract(path=malformed))
        @test r2.status === :failed
        @test occursin("malformed", r2.message) && occursin("line $(nline)", r2.message)
        # (iii) one row duplicated: the particle set is not 1:P either.
        doubled = joinpath(dir, "ptc_madx_doubled.tsv")
        open(doubled, "w") do io
            for line in eachline(source)
                println(io, line)
                startswith(line, "drift\t4\t") && println(io, line)
            end
        end
        r3 = validate(PTCConsistencyContract(path=doubled))
        @test r3.status === :failed
        @test occursin("drift", r3.message) && occursin("twice", r3.message)
    end
end
@testset "The luminosity tree reduction's power-of-two guard is enforced" begin
    # `_cuda_pic_luminosity_overlap_partials_kernel!` reduces with a tree that
    # ORPHANS elements unless the thread count is a power of two, so a bad count
    # silently corrupts luminosity -- a headline observable. Two validations guard
    # it: the `CUDAPICLaunchConfig` constructor (interface.jl, `ispow2(lum)`) and
    # `_resolve_cuda_pic_configuration`, which catches a non-power-of-two
    # INHERITED from the generic policy thread count.
    #
    # Neither was exercised by any test. Both could have been deleted and nothing
    # would have noticed -- the part 1 pattern, "a check that exists and is never
    # executed", guarding the one number a beam-beam code is judged on.
    #
    # Measured reachability before writing this: bare `collide!` falls back to 256;
    # power-of-two policy counts are inherited unchanged; 96/192/320/100/224 are
    # all rejected at resolution; an explicit power-of-two override rescues a
    # non-power-of-two policy. No non-power-of-two value reaches the kernel.

    # (a) constructor guard -- host-side, needs no device
    for bad in (96, 192, 320, 100, 224, 3)
        @test_throws ArgumentError CUDAPICLaunchConfig(luminosity_threads=bad)
    end
    for good in (32, 64, 128, 256, 512, 1024)
        @test CUDAPICLaunchConfig(luminosity_threads=good).luminosity_threads == good
    end
    # the guard is specific to luminosity: the other families use no tree reduction
    @test CUDAPICLaunchConfig(kick_threads=96).kick_threads == 96

    # (b) the inherited path, and the override that rescues it
    if CUDA_TESTS_ACTIVE
        set_global_rng!(seed=7, method=:philox)
        b = Beam(256, CUDAExecutionPolicy(), Float64; beta=(0.55, 0.056, 12.7),
                 alpha=(0.0, 0.0, 0.0), emit=(1.0e-4, 1.0e-5, 1.0e-2) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0,
                 rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.0e11)
        resolved(t) = Octopus._resolve_execution_policy(
            CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=t)), b.rep)
        threads(pol, solver) = Octopus._with_solver_execution_configuration(solver, pol) do
            Octopus._cuda_pic_threads(:luminosity)
        end
        plain = PICPoissonSolver(; grid=(32, 32))
        for t in (32, 64, 128, 256)
            @test ispow2(threads(resolved(t), plain))
        end
        for t in (96, 192, 320, 100, 224)
            @test_throws ArgumentError threads(resolved(t), plain)
        end
        override = PICPoissonSolver(; grid=(32, 32),
            backend_configurations=(CUDAPICLaunchConfig(luminosity_threads=64),))
        @test threads(resolved(96), override) == 64
    else
        @test_skip "CUDA device not available"
    end
    # (c) the fallback a bare `collide!` uses when no configuration is installed
    @test ispow2(Octopus._cuda_pic_threads(:luminosity))
end
@testset "Element parameters carry their own number type" begin
    u = (1.0e-3, 1.0e-4, -0.5e-3, 2.0e-4, 0.0, 1.0e-3)

    # An ordinary element is still Float64, which is the thing that must not
    # change: the GPU kernels and every measured result depend on it.
    @test typeof(compile_runtime(QuadrupoleSpec(L=0.4, k1=1.7, nst=4))).parameters[2] === Float64
    @test typeof(compile_runtime(SBendSpec(L=1.1, angle=0.198, k1=0.6, nst=4))).parameters[2] === Float64
    @test numeric_type(QuadrupoleSpec(L=0.4, k1=1.7)) === Float64

    # The runtime numeric type is promoted from the SPEC rather than pinned, so
    # a parameter given in another precision survives instead of being silently
    # downcast. `_fold_named_strengths` used to force Float64 here.
    @test numeric_type(QuadrupoleSpec(L=big"0.4", k1=big"1.7")) === BigFloat
    @test typeof(compile_runtime(QuadrupoleSpec(L=big"0.4", k1=big"1.7", nst=4))).parameters[2] === BigFloat
    @test eltype(getparam(QuadrupoleSpec(L=0.4, k1=big"1.7"), :kn)) === BigFloat

    # And the bound is `Number`, not `AbstractFloat`, which is what lets a dual
    # number or a truncated power series be a magnet strength. Complex-step
    # exercises exactly that path with nothing extra: seed the imaginary part of
    # a PARAMETER and the imaginary part of the output is the derivative with
    # respect to it -- the same trick the symplecticity tests use on
    # coordinates, now available for strengths, lengths and misalignments.
    let h = 1e-30
        dk1(v) = [imag(x) / h for x in compile_runtime(
            QuadrupoleSpec(L=0.4, k1=complex(v, h), nst=4))(u...)]
        ref(k) = collect(compile_runtime(QuadrupoleSpec(L=0.4, k1=k, nst=4))(u...))
        @test maximum(abs, dk1(1.7) .- (ref(1.7 + 1e-6) .- ref(1.7 - 1e-6)) ./ 2e-6) < 1.0e-9

        # A misalignment derivative, which is what beam-based alignment needs,
        # and which required the wrappers to stop pinning Float64 too.
        dx(v) = [imag(x) / h for x in compile_runtime(
            QuadrupoleSpec(L=0.4, k1=1.7, nst=4, x_offset=complex(v, h)))(u...)]
        refx(d) = collect(compile_runtime(
            QuadrupoleSpec(L=0.4, k1=1.7, nst=4, x_offset=d))(u...))
        @test maximum(abs, dx(1.0e-3) .-
                           (refx(1.0e-3 + 1e-8) .- refx(1.0e-3 - 1e-8)) ./ 2e-8) < 1.0e-8

        # ... and through a bend, where the curvature enters the survey, the
        # pole faces and the curved-frame kick.
        dh(v) = [imag(x) / h for x in compile_runtime(
            SBendSpec(L=1.1, h=complex(v, h), b0=0.18, k1=0.6, e1=0.05, nst=4))(u...)]
        refh(g) = collect(compile_runtime(
            SBendSpec(L=1.1, h=g, b0=0.18, k1=0.6, e1=0.05, nst=4))(u...))
        @test maximum(abs, dh(0.18) .- (refh(0.18 + 1e-6) .- refh(0.18 - 1e-6)) ./ 2e-6) < 1.0e-8
    end

    # Non-numeric parameters must not disturb the promotion.
    @test numeric_type(QuadrupoleSpec(L=0.4, k1=1.7, nst=4, fringe=:all,
                                      misalign_convention=:madx)) === Float64

    # A knob is a machine control -- one supply feeding a whole magnet family --
    # so differentiating with respect to one is the most useful derivative
    # there is. That needs the knob to hold the seeded type and, crucially, the
    # COMPOUND expression evaluator not to cast its result: `Float64(f(vals...))`
    # would have computed the right value and thrown the derivative away
    # silently. BigFloat stands in for a dual here so the test needs no AD
    # dependency; both are simply "not Float64".
    let
        @knob adsweep_a::Real
        @knob adsweep_b::Real
        set_knob!(:adsweep_a, big"1.7")
        set_knob!(:adsweep_b, big"0.05")
        @test knob_value(:adsweep_a) isa BigFloat
        @test knob_value(@knob_expr adsweep_a) isa BigFloat
        @test knob_value(@knob_expr -(adsweep_a + adsweep_b)) isa BigFloat   # compound
        spec = ElementSpec{:quadrupole}(; L=0.4, nst=4,
                                        kn=(0.0, @knob_expr -(adsweep_a + adsweep_b)))
        @test numeric_type(Octopus.resolve_knobs(spec)) === BigFloat
        @test typeof(compile_runtime(spec)).parameters[2] === BigFloat
        # a Float64 knob still yields a Float64 element, unchanged
        set_knob!(:adsweep_a, 1.7); set_knob!(:adsweep_b, 0.05)
        @test typeof(compile_runtime(spec)).parameters[2] === Float64
        # A knob declared ::Float64 still narrows to Float64, which is the point
        # of declaring it -- and is exactly why an AD seed needs a wider
        # declaration. BigFloat narrows silently because the conversion exists;
        # a dual number has no conversion at all and is rejected outright.
        @knob adsweep_strict::Float64 = 1.7
        set_knob!(:adsweep_strict, big"1.9")
        @test knob_value(:adsweep_strict) isa Float64
    end

    # A sweep over every registered element: seed each numeric parameter with a
    # complex step and check the derivative against a central difference. This
    # is the regression guard for the whole class -- a future `Float64` written
    # where the type should be carried shows up here as a lost element rather
    # than as a silently non-differentiable one.
    let H = 1e-30, verified = String[], disagreed = String[], caught = String[]
        # The expected population comes from registry examples, independently
        # of which names the differentiation loop below actually visits.
        # Exact membership catches a dropped old name even when a new kind
        # contributes enough successful derivatives to keep a count unchanged.
        candidate_names = Set("$(kind(ex)).$(key)"
            for T in Octopus.registered_element_specs()
            for ex in (example_spec(T),) if ex isa ElementSpec
            for (key, value) in params(ex)
            if value isa Real && !(value isa Union{Bool,Integer}) && !iszero(value))
        expected_caught = ["aperture.x_limit", "aperture.y_limit", "gaussian_strong_beam.sigz",
                           "thin_strong_beam.kbb", "thin_strong_beam.klum"]
        expected_verified = sort!(collect(setdiff(candidate_names, Set(expected_caught))))
        seed(spec, key, v) = (p = copy(getfield(spec, :params)); p[key] = v;
                              ElementSpec{kind(spec)}(p))
        for T in sort(collect(Octopus.registered_element_specs()); by=string)
            meta = Octopus._element_meta_or_nothing(T)
            meta === nothing && continue
            ex = example_spec(T)
            ex isa ElementSpec || continue
            for (key, val) in sort(collect(getfield(ex, :params)); by=x -> string(x[1]))
                val isa Real && !(val isa Bool) && !(val isa Integer) || continue
                val == 0 && continue
                # The thin cavities' reference was a constrained pair moved on
                # its manifold here (gamma0 the variable, beta0 derived, U14-4)
                # until the API cleanup (owner decisions 4 and 6, 2026-12-05):
                # `gamma0` is now their one reference input and beta0 is derived
                # at compile, so every key is seeded alone.
                base = float(val)
                seeded(v) = seed(ex, key, v)
                try
                    d = [imag(x) / H for x in compile_runtime(seeded(complex(base, H)))(u...)]
                    h = abs(base) * 1e-6
                    f(v) = collect(compile_runtime(seeded(v))(u...))
                    fd = (f(base + h) .- f(base - h)) ./ (2h)
                    err = maximum(abs, d .- fd) / max(maximum(abs, fd), 1e-8)
                    push!(isfinite(err) && err < 1e-4 ? verified : disagreed,
                          "$(meta.kind).$(key)")
                catch sweep_err
                    # Genuinely not complex-steppable, and each for a reason:
                    # an aperture is a threshold test (a complex coordinate
                    # has no ordering, so it raises a MethodError) and the
                    # strong-beam evaluators are calibrated per precision
                    # (MethodError / InexactError on a complex parameter).
                    # Only those two exception types may be swallowed; a bare
                    # catch here once hid every possible regression, so
                    # anything else -- a genuine error in an element map --
                    # propagates and fails the testset.
                    sweep_err isa Union{MethodError,InexactError} || rethrow()
                    push!(caught, "$(meta.kind).$(key)")
                end
            end
        end
        @test isempty(disagreed)
        # The former exact count was 29. The distributed examples add fourteen
        # scalar fields (3 corrector, 5 RF, 6 crab), measured 43 on 2026-11-30.
        # Derive the full name set rather than replacing one stale number.
        coverage_ok(names) = sort(names) == expected_verified
        @test coverage_ok(verified)
        @test !isempty(expected_verified)
        @test !coverage_ok(verified[2:end])
        same_size_wrong_name = copy(verified)
        same_size_wrong_name[1] = "coverage_control.not_a_declared_parameter"
        @test !coverage_ok(same_size_wrong_name)
        # The caught bucket, BY NAME (2026-10-18 audit F-213/U32-12: the comment
        # above described a bucket that did not exist, so a parameter swallowed
        # from its first day was counted nowhere). A sixth name here is a new
        # parameter the sweep cannot differentiate, to be argued or fixed.
        @test sort(caught) == expected_caught
        # the kinds that must stay differentiable
        for k in ("quadrupole", "sextupole", "octupole", "multipole", "sbend",
                  "drift", "patch", "kicker", "thin_crab_cavity",
                  "thin_accelerating_cavity")
            @test any(startswith(v, k * ".") for v in verified)
        end
    end
end
@testset "RF cavity closes the longitudinal plane" begin
    # docs/theory/rf_cavity_and_reference_energy.md. A cavity WITHOUT
    # acceleration -- Bmad's rfcavity, not its lcavity -- so the reference
    # energy is constant and phase = 0 is no net acceleration.
    u = (1.0e-3, 1.0e-4, -0.5e-3, 2.0e-4, 0.2, 8.0e-4)
    S6 = kron(Matrix{Float64}(I, 3, 3), [0.0 1.0; -1.0 0.0])
    cav(; kw...) = compile_runtime(ThinRFCavitySpec(400.8e6; e0=275e9, mc2=PMASS_EV, kw...))

    # registered like any other element
    @test :thin_rf_cavity in summarize_registry().elements
    @test validate_element_metadata().passed

    # A switched-off cavity is exactly nothing, not nothing to round-off.
    @test collect(cav(voltage=0.0)(u...)) == collect(u)
    # ... and with a length it is a drift, to the round-off of splitting one
    # drift into two halves -- a few ulp on a z of 0.2, not a physics difference.
    @test maximum(abs, collect(cav(voltage=0.0, L=2.0)(u...)) .-
                       collect(compile_runtime(DriftSpec(L=2.0))(u...))) < 1.0e-15
    # A SURVEY-BOUND switched-off cavity is NOT the identity (F-91, fix batch
    # 2026-10-19): `_bind_survey` partitions the turn's arc over every compiled
    # cavity whatever its voltage, so the slip share bound to a dead cavity
    # enters at its kick or nowhere. The shift is the only thing it does: z
    # advances by `ds_turn * g(delta)` formed as the kernel forms it (one
    # multiply, one add -- the same IEEE operations, so the equality is exact
    # on the host), the other five coordinates return bit for bit, and on
    # momentum (delta = 0, g = 0 exactly) nothing moves. Unfixed, the
    # zero-voltage return sat above the survey branch and `off(u...)` was `u`.
    let bgc = reference_beta_gamma(275e9, PMASS_EV), offc = Octopus._attach_survey(cav(voltage=0.0), 37.5)
        @test Octopus._has_survey(offc) && iszero(offc.strength)
        o = offc(u...)
        slipz = 37.5 * Octopus._velocity_slip_g(u[6], Octopus._pt_from_delta(u[6], bgc[1], bgc[2]), bgc[1], bgc[2])
        @test slipz != 0 && o[5] == u[5] + slipz
        @test (o[1], o[2], o[3], o[4], o[6]) === (u[1], u[2], u[3], u[4], u[6])
        @test collect(offc(u[1], u[2], u[3], u[4], u[5], 0.0)) == [u[1], u[2], u[3], u[4], u[5], 0.0]
        # ...and with a length it is the slip-shifted drift: the two halves
        # around the shift against the drift plus the same shift, to the
        # round-off of the split (the pin above's 1e-15, on the same u).
        thickc = Octopus._attach_survey(cav(voltage=0.0, L=2.0), 37.5)(u...)
        drc = compile_runtime(DriftSpec(L=2.0))(u...)
        @test maximum(abs, collect(thickc) .- collect(drc) .- [0.0, 0.0, 0.0, 0.0, slipz, 0.0]) < 1.0e-15
    end

    # thin is the exact L -> 0 limit of drift-kick-drift, converging linearly
    let thin = collect(cav(voltage=12e6)(u...))
        prev = Inf
        for L in (1.0e-3, 1.0e-5, 1.0e-7)
            e = maximum(abs, collect(cav(voltage=12e6, L=L)(u...)) .- thin)
            @test e < prev
            prev = e
        end
        @test prev < 1.0e-10
    end

    # symplectic, which is the composition claim: two canonical wrappers around
    # a kick that changes only the momentum by a function of the coordinate
    for (L, ph) in ((0.0, pi / 2), (0.0, 0.3), (2.0, 0.3), (2.0, 0.0))
        e = cav(voltage=12e6, L=L, phase=ph)
        J = zeros(6, 6)
        for j in 1:6
            v = ComplexF64[u...]
            v[j] += 1e-30im
            J[:, j] = imag.(collect(e(v...))) ./ 1e-30
        end
        @test maximum(abs, J' * S6 * J - S6) < 1.0e-14
    end

    # The kick is exactly qV sin(theta)/(P0 c), measured in p_t where it is
    # stated -- not in pz, where it would pick up the beta factor and hide it.
    let e0 = 275e9, V = 12e6, f = 400.8e6, ph = 0.3, z = 0.2, pz = 8.0e-4
        b0, g0 = reference_beta_gamma(e0, PMASS_EV)
        o = cav(voltage=V, phase=ph)(0.0, 0.0, 0.0, 0.0, z, pz)
        z1, pin = convert_longitudinal(PATHLENGTH_DELTA => TIME_ENERGY, z, pz; beta0=b0, gamma0=g0)
        _, pout = convert_longitudinal(PATHLENGTH_DELTA => TIME_ENERGY, o[5], o[6]; beta0=b0, gamma0=g0)
        @test pout - pin ≈ V / (b0 * e0) * sin(2pi * f / CLIGHT * z1 + ph) atol = 1.0e-16
    end

    # THE BETA FACTOR. dδ/dp_t must be 1/beta, not 1. This is the check that a
    # formula lifted from a code with another longitudinal convention fails,
    # and it is invisible for an electron ring.
    for (e0, mc2) in ((10e9, PMASS_EV), (275e9, PMASS_EV), (10e9, EMASS_EV))
        b0, g0 = reference_beta_gamma(e0, mc2)
        e = compile_runtime(ThinRFCavitySpec(400.8e6; voltage=1.0e6, e0=e0, mc2=mc2, phase=pi / 2))
        o = e(0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
        _, pin = convert_longitudinal(PATHLENGTH_DELTA => TIME_ENERGY, 0.0, 0.0; beta0=b0, gamma0=g0)
        _, pout = convert_longitudinal(PATHLENGTH_DELTA => TIME_ENERGY, o[5], o[6]; beta0=b0, gamma0=g0)
        @test o[6] / (pout - pin) ≈ 1 / particle_beta(PATHLENGTH_DELTA, 0.0; beta0=b0, gamma0=g0) rtol = 1.0e-5
    end
    # and it is genuinely a proton-versus-electron difference, not a rounding one
    @test 1 / reference_beta(10e9, PMASS_EV) - 1 > 1.0e-3
    @test 1 / reference_beta(10e9, EMASS_EV) - 1 < 1.0e-8

    # Synchrotron motion in a toy ring: stable, area-preserving, and nu_s
    # scaling as sqrt(V), which is the signature of a harmonic bucket.
    ring(V) = begin
        M = Matrix{Float64}(I, 6, 6)
        M[5, 6] = -1.0e-3                     # a pure longitudinal slip
        [compile_runtime(ThinRFCavitySpec(400.8e6; voltage=V, e0=275e9, mc2=PMASS_EV)),
         compile_runtime(Linear6DSpec(; matrix=Tuple(vec(permutedims(M)))))]
    end
    nus = map((2e6, 8e6, 32e6)) do V
        ops = ring(V)
        J = zeros(2, 2)
        for j in 1:2
            v = ComplexF64[0, 0, 0, 0, 0, 0]
            v[4 + j] += 1e-30im
            o = foldl((c, op) -> op(c...), ops; init=Tuple(v))
            J[:, j] = [imag(o[5]), imag(o[6])] ./ 1e-30
        end
        @test abs(J[1, 1] * J[2, 2] - J[1, 2] * J[2, 1] - 1) < 1.0e-12   # area preserved
        @test abs(J[1, 1] + J[2, 2]) < 2                                  # stable
        acos((J[1, 1] + J[2, 2]) / 2) / 2pi
    end
    @test nus[2] / nus[1] ≈ 2 rtol = 1.0e-6      # quadrupling V doubles nu_s
    @test nus[3] / nus[2] ≈ 2 rtol = 1.0e-6

    # construction errors, each naming the fix
    # `voltage` alone is the physical-input form since API migration stage 6 (ruling 42):
    # it constructs and takes its reference at compile, from the executing beam or
    # `compile_runtime(spec; reference)`, and a bare compile is refused by name.
    @test ThinRFCavitySpec(400.8e6; voltage=1e6) isa ElementSpec{:thin_rf_cavity}
    @test_throws ArgumentError compile_runtime(ThinRFCavitySpec(400.8e6; voltage=1e6))   # no reference in scope
    @test_throws ArgumentError ThinRFCavitySpec(400.8e6; strength=1e-5)                  # no gamma0
    @test_throws ArgumentError ThinRFCavitySpec(400.8e6)                                 # nothing at all
    @test_throws ArgumentError ThinRFCavitySpec(-1.0; voltage=1e6, e0=275e9, mc2=PMASS_EV)
    @test_throws ArgumentError ThinRFCavitySpec(400.8e6; voltage=1e6, e0=275e9,
                                            mc2=PMASS_EV, strength=1e-5)             # both

    # Units match ThinCrabCavity deliberately: one meaning of `phase` per lattice.
    @test parameter_schema(ElementSpec{:thin_rf_cavity}).frequency.unit ==
          parameter_schema(ElementSpec{:thin_crab_cavity}).frequency.unit == "Hz"
    @test parameter_schema(ElementSpec{:thin_rf_cavity}).phase.unit ==
          parameter_schema(ElementSpec{:thin_crab_cavity}).phase.unit == "rad"
end
@testset "RF velocity slip closes the full slip factor (F16)" begin
    # docs/theory/arc_survey_and_velocity_slip.md, implemented. A ring built
    # from a pure-path drift, a Linear6D R56 map (the convention-#3 lattice
    # part, alpha_c only), and a task-compiled cavity must oscillate at the
    # tune of the FULL eta = alpha_c - 1/gamma0^2 -- the theory note's Sec. 8
    # item 4 criterion, at the working point where the defect measured 1.84x.
    C = 100.0
    E0 = 2.5e9
    freq = 2.99792458e6                       # harmonic 1 of C = 100 m
    gamma0 = E0 / PMASS_EV
    b0, g0 = reference_beta_gamma(E0, PMASS_EV)
    # 200 kV, deliberately weak: the analytic nu_s below is the LINEARIZED
    # one-turn map, which drops O(strength) pieces of the exact conjugated
    # kick (the back-conversion's coordinate response). At 1 MV those pieces
    # measured as a +0.7% tune excess against the formula — physics of the
    # exact map, not error — and they scale down with voltage; at 200 kV the
    # formula is in its regime and the 5e-3 tolerance is honest.
    cavspec() = ThinRFCavitySpec(freq; voltage=2.0e5, e0=E0, mc2=PMASS_EV)
    function ringspecs(alpha_c)
        m = [1.0 0 0 0 0 0; 0 1.0 0 0 0 0; 0 0 1.0 0 0 0; 0 0 0 1.0 0 0;
             0 0 0 0 1.0 -alpha_c*C; 0 0 0 0 0 1.0]
        (DriftSpec(L=C), Linear6DSpec(matrix=m), cavspec())
    end
    function track_z(specs; turns, corrected)
        local rep = Phase6DRep([0.0], [0.0], [0.0], [0.0], [1.0e-3], [0.0])
        local out = Vector{Float64}(undef, turns)
        if corrected
            local t = TrackingTask(specs)
            for n in 1:turns
                execute!(t, rep; turns=1)
                out[n] = rep.z[1]
            end
        else
            # The uncorrected baseline: the SAME ops compiled bare, i.e. the
            # recorded s = 0 model boundary, tracked without the task binding.
            local ops = Tuple(compile_runtime(s) for s in specs)
            local c = (rep.x[1], rep.px[1], rep.y[1], rep.py[1], rep.z[1], rep.pz[1])
            for n in 1:turns
                c = fusedTrack(ops, c...)
                out[n] = c[5]
            end
        end
        return out
    end
    # Tune estimator: FFT coarse bin, then golden-section refinement of the
    # Hann-windowed DTFT magnitude — unbiased to ~1e-7, where the first
    # draft's rectangular-window parabolic interpolation carried an
    # O(0.3 bin) systematic that read as a fake "physics excess" growing as
    # 1/nu (measured +0.7% at nu*N = 33, +1.7% at 15).
    # Every name in here is `local` on principle: a bare `kbin = ...` in a
    # closure ASSIGNS TO an enclosing variable of the same name rather than
    # shadowing it — the first draft's inner `k` silently overwrote the RF
    # wavenumber `k` above with an FFT bin index, and the analytic prediction
    # moved 17x while the measurement stood still. The same
    # assigned-in-closure class the Core.Box sweep hunts, caught here by the
    # lane checkpoint.
    function tune(zseries)
        local N = length(zseries)
        local zc = zseries .- sum(zseries) / N
        local w = [0.5 - 0.5 * cospi(2 * (n - 1) / N) for n in 1:N]
        local wz = w .* zc
        local amp = nu -> abs(sum(wz[n] * cispi(-2 * nu * (n - 1)) for n in 1:N))
        local a = abs.(Octopus.FFTW.rfft(wz))
        local kbin = argmax(a[2:end]) + 1
        local lo = (kbin - 2) / N
        local hi = kbin / N
        local gr = (sqrt(5) - 1) / 2
        local c = hi - gr * (hi - lo)
        local d = lo + gr * (hi - lo)
        for _ in 1:60
            if amp(c) > amp(d)
                hi = d
            else
                lo = c
            end
            c = hi - gr * (hi - lo)
            d = lo + gr * (hi - lo)
        end
        return (lo + hi) / 2
    end

    alpha_c = 0.2
    eta_full = alpha_c - 1 / gamma0^2
    strength = 2.0e5 / (b0 * E0)
    k = 2pi * freq / CLIGHT
    nu_of(eta) = acos(1 - k * strength * eta * C / (2 * b0^2)) / 2pi

    zs = track_z(ringspecs(alpha_c); turns=8192, corrected=true)
    nu = tune(zs)
    @test isapprox(nu, nu_of(eta_full); rtol=5e-3)      # the full eta...
    @test !isapprox(nu, nu_of(alpha_c); rtol=0.2)       # ...not alpha_c alone
    @test maximum(abs, zs) < 2.0e-3                     # bounded bucket motion

    # The uncorrected baseline still shows the documented boundary: alpha_c
    # alone, 1.84x off at this working point. Keeping it measurable is what
    # makes this pair a real A/B rather than a tautology.
    zs0 = track_z(ringspecs(alpha_c); turns=8192, corrected=false)
    nu0 = tune(zs0)
    @test isapprox(nu0, nu_of(alpha_c); rtol=5e-3)
    @test isapprox(nu0 / nu, sqrt(alpha_c / eta_full); rtol=1e-2)   # the 1.84

    # Wrong side of transition: alpha_c < 1/gamma0^2 makes the true eta
    # NEGATIVE, so the phase-0 fixed point the alpha_c-only ring happily
    # oscillates around is unstable for the corrected ring.
    ac2 = 0.10
    @test ac2 < 1 / gamma0^2
    zw = track_z(ringspecs(ac2); turns=2048, corrected=true)
    zw0 = track_z(ringspecs(ac2); turns=2048, corrected=false)
    @test maximum(abs, zw) > 10 * 1.0e-3                # corrected: unstable
    @test maximum(abs, zw0) < 2.0e-3                    # uncorrected: stable

    # _velocity_slip_g against BigFloat: the cancellation-free identity holds
    # to full relative precision across energies and amplitudes, including
    # gamma0 ~ 2e4 where the literal beta/beta0 - 1 loses everything. The
    # reference pair is built CONSISTENTLY from first principles in BigFloat
    # — big(bb)/big(gg) would freeze each value's own Float64 rounding into
    # a pair that satisfies beta0^2*gamma0^2 = gamma0^2 - 1 only to 1e-16,
    # and the ratio-form reference then measures that violation amplified by
    # gamma0^2 (observed 1.2e-11 at gamma0 = 293) instead of the formula's
    # arithmetic. Same lesson as U14-4: the pair is one particle, not two
    # numbers.
    for e0 in (2.5e9, 275.0e9, 1.8362e13)
        bb, gg = reference_beta_gamma(e0, PMASS_EV)
        gamB = big(e0) / big(PMASS_EV)
        betB = sqrt(1 - 1 / gamB^2)
        for pt in (1e-2, 1e-4, 1e-8, 1e-12, -1e-3)
            delta = Octopus._delta_from_pt(pt, bb, gg)
            g = Octopus._velocity_slip_g(delta, pt, bb, gg)
            gB = let p = big(pt)
                d = Octopus._delta_from_pt(p, betB, gamB)
                (1 + d) / (1 + betB * p) - 1
            end
            @test isapprox(g, Float64(gB); rtol=1e-13)
        end
    end

    # Survey binding: ds_turn partitions the ring by kick position and wraps.
    two = (DriftSpec(L=30.0), cavspec(), DriftSpec(L=70.0), cavspec())
    ents = Octopus._runtime_entries(TrackingTask(two))
    cs = [e.element for e in ents if e isa Octopus.PhysicsEntry &&
          e.element isa Octopus.ThinRFCavity]
    @test length(cs) == 2 && cs[1].ds_turn == 30.0 && cs[2].ds_turn == 70.0
    # A bare compile carries no survey and keeps the documented boundary.
    @test isnan(Octopus.ThinRFCavity(cavspec()).ds_turn)
    # ...and every share is applied WHATEVER the cavity's voltage (F-91, fix
    # batch 2026-10-19). The partition above does not read the strength, so a
    # surveyed cavity at zero voltage that skipped its shift dropped its share
    # and nothing else supplied it: the ring closed with eta = alpha_c -
    # (ds_live/C)/gamma0^2. Red on the unfixed tree for exactly that reason
    # (the audit's probe B, re-run as this block): (S, 0) measured
    # nu_s/nu_s(eta_full) = 1.633 and (0, S) 1.309, the predictions for the
    # slip fractions 0.3 and 0.7 the dead cavity owned, while the (S/2, S/2)
    # control read 0.9996. Two instruments, the first cheap and exact:
    #   * the one-turn z advance of a delta = 1e-3 particle at strengths
    #     (0, 0), (1e-12, 0), (0, 1e-12), (1e-12, 1e-12): the z-shears compose
    #     to exactly C g(delta) - alpha_c C delta = -eta_full C delta, the
    #     dead cavity's shift included, to 1e-13 absolute on a 5.9e-3 advance
    #     (a 1e-12 kick moves pt by 3e-16 and the R56 row turns that into
    #     6e-15 of z; the conversion round trip costs 4e-16). Unfixed,
    #     (1e-12, 0) read -1.578e-2 and (0, 1e-12) -1.015e-2;
    #   * nu_s of the two-cavity ring with one cavity off, against the full
    #     eta at the F16 tolerance (5e-3, the linearized formula's regime at
    #     200 kV; the control measures 4e-4 off at 8192 turns). Consecutive
    #     z-shears commute and add, so the linearized one-turn map is the
    #     single cavity's whatever the split, and nu_of(eta_full) is the
    #     prediction for every split.
    cav_s(s) = ThinRFCavitySpec(freq; strength=s, gamma0=g0)
    r56 = ringspecs(alpha_c)[2]
    two_ring(s1, s2) = (DriftSpec(L=30.0), cav_s(s1), DriftSpec(L=70.0), r56, cav_s(s2))
    d1 = 1.0e-3
    dz_full = -alpha_c * C * d1 +
              C * Octopus._velocity_slip_g(d1, Octopus._pt_from_delta(d1, b0, g0), b0, g0)
    for (s1, s2) in ((0.0, 0.0), (1.0e-12, 0.0), (0.0, 1.0e-12), (1.0e-12, 1.0e-12))
        rep1 = Phase6DRep([0.0], [0.0], [0.0], [0.0], [0.0], [d1])
        execute!(TrackingTask(two_ring(s1, s2)), rep1; turns=1)
        @testset let strengths = (s1, s2), dz = rep1.z[1], expected = dz_full
            @test isapprox(dz, expected; atol=1.0e-13)
        end
    end
    for (s1, s2) in ((strength, 0.0), (0.0, strength), (strength / 2, strength / 2))
        nu2 = tune(track_z(two_ring(s1, s2); turns=8192, corrected=true))
        @testset let strengths = (s1, s2), ratio = nu2 / nu_of(eta_full)
            @test isapprox(ratio, 1.0; rtol=5e-3)
        end
    end
    # The survey walker is the aperture walker: one traversal, one truth.
    line = BeamLine("curved", DriftSpec(L=1.0), SBendSpec(L=2.2, angle=0.5),
                    DriftSpec(L=0.5), SBendSpec(L=2.2, angle=0.5), cavspec(),
                    DriftSpec(L=3.0))
    pairs = Tuple{Float64,Float64,Any}[]
    acc = Ref(0.0)
    Octopus._collect_spec_s!(pairs, Octopus.line_entries(line), acc,
                             Val(:thin_rf_cavity))
    @test length(pairs) == 1 && pairs[1][1] == s_positions(line)[5]
    @test acc[] == Octopus.total_length(line)
    # A cavity inside a kept-whole line is surveyed THROUGH the line (since
    # 2026-10-18, U2-5: the arc walker descends a line spec exactly as the
    # runtime rebind descends the `CompositeLine` it compiles to) and binds to
    # the same `ds_turn` as the flat placement -- the whole 3.0 m turn for the
    # single cavity -- where the survey's count check refused it before
    # ("the walker does not descend own-state lines"). The check stays for
    # what the spec walk still cannot see, a runtime cavity or container
    # handed to the task directly, pinned for the aperture twin in "Aperture
    # ids thread through the frame wrappers and kept-whole lines".
    inner = BeamLine("inner", DriftSpec(L=1.0), cavspec(); x_offset=1.0e-3)
    kept = TrackingTask((DriftSpec(L=2.0), inner))
    kept_ents = Octopus._runtime_entries(kept)
    @test kept_ents[2].element isa Octopus.MisalignedElement &&
          kept_ents[2].element.inner isa Octopus.CompositeLine
    kept_cav = kept_ents[2].element.inner.ops[2]
    @test kept_cav isa Octopus.ThinRFCavity && Octopus._has_survey(kept_cav)
    flat_cs = [e.element for e in Octopus._runtime_entries(TrackingTask((DriftSpec(L=2.0), DriftSpec(L=1.0), cavspec())))
               if e isa Octopus.PhysicsEntry && e.element isa Octopus.ThinRFCavity]
    @test length(flat_cs) == 1 && flat_cs[1].ds_turn == 3.0 && kept_cav.ds_turn == 3.0
    # ...and the accelerating kind inside a kept-whole line is seen by the
    # same spec walk, so the chain validation and the single-pass refusal
    # (both walk specs) see it too: the compile agrees on the count and runs,
    # and a second pass is refused BY NAME by the single-pass rule rather
    # than by the survey's count check (the 2026-08-14 sibling tripwire,
    # which stays for a runtime cavity handed to the task directly).
    inner_acc = BeamLine("inner_acc", DriftSpec(L=1.0),
                         ThinAcceleratingCavitySpec(1.3e9; voltage=25.0e6,
                                                    e0=1.0e9, mc2=EMASS_EV);
                         x_offset=1.0e-3)
    kept_acc = TrackingTask((DriftSpec(L=2.0), inner_acc))
    @test Octopus._has_accelerating_cavity(kept_acc.elements)
    @test Octopus._runtime_entries(kept_acc) isa Tuple
    err_acc = try
        execute!(kept_acc, Phase6DRep([1.0e-4], zeros(1), zeros(1), zeros(1), zeros(1), zeros(1)); turns=2)
        nothing
    catch e
        e
    end
    @test err_acc isa ArgumentError &&
          occursin("SINGLE-PASS", sprint(showerror, err_acc))
end
@testset "Accelerating cavity changes the reference exactly (Scope B)" begin
    # docs/theory/rf_cavity_and_reference_energy.md Scope B + Sec. 8 items
    # 1-3. The element declares dimensionless ratios; the exit pair and the
    # damping ratio are DERIVED; a line validates that declarations compose.
    E0, V, mc2 = 1.0e9, 25.0e6, EMASS_EV
    cav = ThinAcceleratingCavitySpec(1.3e9; voltage=V, e0=E0, mc2=mc2)
    op = Octopus.ThinAcceleratingCavity(cav)
    b0, g0 = reference_beta_gamma(E0, mc2)
    # The strength is derived at compile from the stored voltage, e0 and mc2 (API migration stage 6).
    @test op.strength == rf_strength(; voltage=V, e0=E0, charge=1, beta0=b0) && !hasparam(cav, :strength)
    @test isapprox(op.gamma1, g0 * (1 + op.strength * b0);
                   rtol=1e-15)                       # on crest: E_out = E_in + qV
    @test op.rho == (op.beta0 * op.gamma0) / (op.beta1 * op.gamma1)
    @test op.rho < 1

    # Sec. 8 item 2: zero voltage is the identity, bit for bit.
    zop = Octopus.ThinAcceleratingCavity(
        ThinAcceleratingCavitySpec(1.3e9; strength=0.0, gamma0=g0))
    cin = (1e-3, 1e-4, -2e-3, 3e-4, 5e-3, 1e-4)
    @test zop(cin...) === cin

    # The design particle maps to itself exactly, and a phase-pi/2 cavity
    # leaves the reference alone to rounding: its design gain is
    # `strength beta0 cos(pi/2)` with `cos(pi/2) = 6.1e-17`, i.e. 1.5e-18 here,
    # below eps/2, so `rho == 1` held bit for bit by rounding and not by a zero
    # gain (2026-10-18 audit F-213/U32-5; the structural zero-gain pin is the
    # `strength=0.0` identity above). Stated as the bound it is: one ulp.
    @test all(iszero, op(0.0, 0.0, 0.0, 0.0, 0.0, 0.0))
    op90 = Octopus.ThinAcceleratingCavity(
        ThinAcceleratingCavitySpec(1.3e9; voltage=V, e0=E0, mc2=mc2, phase=pi/2))
    @test abs(op90.rho - 1) <= eps()

    # Adiabatic damping: px, py scale by rho exactly; x, y untouched; and the
    # full map's determinant is rho^3 exactly (one factor per canonical
    # pair), which is what "symplectic only after rescaling" means.
    out = op(1e-3, 1e-4, -2e-3, 3e-4, 0.0, 0.0)
    @test out[2] == 1e-4 * op.rho && out[4] == 3e-4 * op.rho
    @test out[1] == 1e-3 && out[3] == -2e-3
    J = ForwardDiff.jacobian(v -> collect(op(v...)), collect(cin))
    @test isapprox(det(J), op.rho^3; rtol=1e-12)
    # Sec. 8 item 3, the other exact law: the map is symplectic once the
    # reference-momentum rescale is undone. `M = C_out o S_rho o K o C_in` (the
    # entry and exit canonical conversions, the kick, the rescale of (px, py, pt)
    # by rho), so undoing the rescale in the EXIT pair's canonical (z1, pt)
    # coordinates, `C_out o S_(1/rho) o C_out^-1 o M = C_out o K o C_in`, must be
    # symplectic: every factor is. Pinned on the thin kick (the thick form
    # rescales between its drift halves, where an exit-side undo is not the
    # inverse). Tolerance: the suite's symplectic-defect bound 64 eps (the
    # Linear6D validator's constant, as the Twiss fixtures pin it) on the
    # scale-free Frobenius measure, and the validator's own row ratio <= 1;
    # measured 5.2e-17 here and 4.4e-17 on a 51 MeV, phase 0.3 cavity, where the
    # raw map reads 1.0e-2 and an undo by rho^2 9.9e-3, so a missing or wrong
    # undo is red (result/fix_batch4_2026_10_22/probes/TR/probe_cpu_f116_d8.log;
    # fix batch 4a lead D8: until 2026-10-22 only the determinant was pinned
    # while the element's comment claimed both laws were).
    undone = v -> begin
        x, px, y, py, z, pz = op(v...)
        z1, pt = Octopus.convert_longitudinal(Octopus.PATHLENGTH_DELTA => Octopus.TIME_ENERGY, z, pz;
                                              beta0=op.beta1, gamma0=op.gamma1)
        zn, pzn = Octopus.convert_longitudinal(Octopus.TIME_ENERGY => Octopus.PATHLENGTH_DELTA, z1, pt / op.rho;
                                               beta0=op.beta1, gamma0=op.gamma1)
        return [x, px / op.rho, y, py / op.rho, zn, pzn]
    end
    Ju = ForwardDiff.jacobian(undone, collect(cin))
    @test Octopus._symplectic_defect(Ju).frobenius <= 64 * eps()
    @test Octopus._symplectic_defect(Ju).row_ratio <= 1
    @test isapprox(det(Ju), 1.0; rtol=1e-12)

    # Sec. 8 item 1: the thin kick composed with explicit half drifts equals
    # the thick element, to round-off.
    thick = Octopus.ThinAcceleratingCavity(
        ThinAcceleratingCavitySpec(1.3e9; voltage=V, e0=E0, mc2=mc2, L=0.4))
    manual = let c = cin
        c = compile_runtime(DriftSpec(L=0.2))(c...)
        c = op(c...)
        compile_runtime(DriftSpec(L=0.2))(c...)
    end
    @test collect(thick(cin...)) ≈ collect(manual) rtol=1e-15

    # The declared chain: consistent composes, broken refuses loudly with
    # the derived exit reference in the message.
    E1 = E0 + V                                       # on-crest exit energy
    c2 = ThinAcceleratingCavitySpec(1.3e9; voltage=10.0e6, e0=E1, mc2=mc2)
    Octopus._runtime_entries(TrackingTask((DriftSpec(L=1.0), cav,
                                           DriftSpec(L=2.0), c2)))
    c2bad = ThinAcceleratingCavitySpec(1.3e9; voltage=10.0e6, e0=E0, mc2=mc2)
    err = try
        Octopus._runtime_entries(TrackingTask((DriftSpec(L=1.0), cav,
                                               DriftSpec(L=2.0), c2bad)))
        nothing
    catch e
        e
    end
    @test err isa ArgumentError && occursin("chain broken", sprint(showerror, err))

    # Construction refusals: mixed forms, and a design gain that decelerates
    # the reference below its rest energy.
    @test_throws ArgumentError ThinAcceleratingCavitySpec(1.3e9; voltage=V,
        e0=E0, mc2=mc2, strength=1e-3)
    @test_throws ArgumentError ThinAcceleratingCavitySpec(1.3e9;
        voltage=-0.9999e9, e0=1.0e9, mc2=PMASS_EV)
end
# [REF-2] Reference particle batch, unit 2: the thin RF and accelerating cavities taking
# `reference = ReferenceParticle` in place of beta0/gamma0 (and e0/mc2/charge on the voltage route).

@testset "Reference particle: the cavities take the reference in place of beta0 and gamma0" begin
    # Design D12 (docs/design/machine_description.md): `reference = ReferenceParticle(...)`
    # stands in for the flat reference keywords of both cavity kinds, on both routes.
    # The stored parameters are the flat call's bit for bit (the same
    # reference_beta_gamma derives the pair) and the reference itself is not stored,
    # so the compiled runtime is the flat call's too.
    ref = ReferenceParticle(; charge = 1, mc2 = PMASS_EV, E0 = 275e9)
    b, g = reference_beta_gamma(ref)
    @test 0.99 < b < 1 && g > 290                # a 275 GeV proton, not a trivial pair
    stored(spec) = getfield(spec, :params)
    # (the strength route's flat twin names the particle too: `reference` stores its `mc2` and `charge` beside
    # `gamma0` since the owner's answer 11 of 2026-12-08, rounding-triage unit CP)
    twins = (
        (ThinRFCavitySpec(400e6; strength = 0.01, reference = ref),
         ThinRFCavitySpec(400e6; strength = 0.01, gamma0 = g, mc2 = PMASS_EV, charge = 1)),
        (ThinRFCavitySpec(400e6; voltage = 2e6, reference = ref),
         ThinRFCavitySpec(400e6; voltage = 2e6, e0 = 275e9, mc2 = PMASS_EV, charge = 1)),
        (ThinAcceleratingCavitySpec(400e6; strength = 0.01, reference = ref),
         ThinAcceleratingCavitySpec(400e6; strength = 0.01, gamma0 = g, mc2 = PMASS_EV, charge = 1)),
        (ThinAcceleratingCavitySpec(400e6; voltage = 2e6, reference = ref),
         ThinAcceleratingCavitySpec(400e6; voltage = 2e6, e0 = 275e9, mc2 = PMASS_EV, charge = 1)),
        (ThinRFCavitySpec{Float32}(400e6; strength = 0.01, reference = ref),
         ThinRFCavitySpec{Float32}(400e6; strength = 0.01, gamma0 = g, mc2 = PMASS_EV, charge = 1)),
        (ThinRFCavitySpec{Float32}(400e6; voltage = 2e6, reference = ref),
         ThinRFCavitySpec{Float32}(400e6; voltage = 2e6, e0 = 275e9, mc2 = PMASS_EV)),
        (ThinAcceleratingCavitySpec{Float32}(400e6; strength = 0.01, reference = ref),
         ThinAcceleratingCavitySpec{Float32}(400e6; strength = 0.01, gamma0 = g, mc2 = PMASS_EV, charge = 1)),
        (ThinAcceleratingCavitySpec{Float32}(400e6; voltage = 2e6, reference = ref),
         ThinAcceleratingCavitySpec{Float32}(400e6; voltage = 2e6, e0 = 275e9, mc2 = PMASS_EV)),
        # the harmon keyword form builds through the same derivation
        (ThinRFCavitySpec(; harmon = 7560, strength = 0.01, reference = ref),
         ThinRFCavitySpec(; harmon = 7560, strength = 0.01, gamma0 = g, mc2 = PMASS_EV, charge = 1)),
    )
    for (with_ref, flat) in twins
        @test stored(with_ref) == stored(flat)
        @test !haskey(stored(with_ref), :reference)
    end
    # The consumer boundary, pinned once (the other pairs follow from the stored
    # parameters being equal): the voltage-route RF cavity compiles the same.
    @test compile_runtime(twins[2][1]) == compile_runtime(twins[2][2])
    # The strength route stores the reference's own gamma0, exactly, at the precision given (the typed form
    # too: its one reference input, owner decision 4 of 2026-12-05) and compiles beta0 derived from it, the
    # reference's own beta0; the voltage route stores the reference's E0, mc2 and charge (API migration stage
    # 6) and compiles the same pair.
    @test Octopus.param(twins[1][1], :gamma0) === g && !hasparam(twins[1][1], :beta0) &&
          compile_runtime(twins[1][1]).beta0 === b && compile_runtime(twins[2][1]).gamma0 == g
    @test Octopus.param(twins[2][1], :e0) == ref.E0 && Octopus.param(twins[2][1], :mc2) == ref.mc2 &&
          Octopus.param(twins[2][1], :charge) == ref.charge
    @test compile_runtime(twins[4][1]).beta0 == b && Octopus.param(twins[5][1], :gamma0) === g &&
          compile_runtime(twins[5][1]).beta0 === Float32(b)
    # Anti-vacuity: another reference stores another pair and compiles another cavity.
    other = ReferenceParticle(; charge = 1, mc2 = PMASS_EV, E0 = 270e9)
    @test stored(ThinRFCavitySpec(400e6; strength = 0.01, reference = other)) != stored(twins[1][2])
    @test compile_runtime(ThinRFCavitySpec(400e6; voltage = 2e6, reference = other)) !=
          compile_runtime(twins[2][2])
    # The charge is the reference's on the voltage route: an electron flips the strength.
    eref = ReferenceParticle(; charge = -1, mc2 = EMASS_EV, E0 = 10e9)
    s_e = compile_runtime(ThinRFCavitySpec(400e6; voltage = 2e6, reference = eref)).strength
    @test s_e < 0 && s_e == compile_runtime(
        ThinRFCavitySpec(400e6; voltage = 2e6, e0 = 10e9, mc2 = EMASS_EV, charge = -1)).strength

    # Refusals by name: every flat reference keyword beside `reference`, on both
    # kinds and whatever its value (the consistent one included), on the voltage
    # route and on the strength route; and a `reference` that is no ReferenceParticle.
    refusal(f) = (err = try; f(); nothing catch e; e end;
                  (err, err === nothing ? "" : sprint(showerror, err)))
    for K in (ThinRFCavitySpec, ThinAcceleratingCavitySpec)
        for (kw, val) in ((:beta0, b), (:gamma0, g), (:e0, 275e9), (:mc2, PMASS_EV), (:charge, 1))
            err, msg = refusal(() -> K(400e6; voltage = 2e6, reference = ref, kw => val))
            @test err isa ArgumentError && occursin("`$kw`", msg) && occursin("`reference`", msg)
        end
        err_s, msg_s = refusal(() -> K(400e6; strength = 0.01, reference = ref, e0 = 275e9))
        @test err_s isa ArgumentError && occursin("`e0`", msg_s) && occursin("`reference`", msg_s)
        # presence, not value: an explicit `nothing` beside the reference is given too
        err_n, msg_n = refusal(() -> K(400e6; voltage = 2e6, reference = ref, charge = nothing))
        @test err_n isa ArgumentError && occursin("`charge`", msg_n) && occursin("`reference`", msg_n)
        err_r, msg_r = refusal(() -> K(400e6; strength = 0.01, reference = 1.0))
        @test err_r isa ArgumentError && occursin("`reference`", msg_r) && occursin("ReferenceParticle", msg_r)
    end

    # A flat call without `charge` stores what it stored before the `charge = nothing`
    # signature: the voltage-route strength at charge 1, exactly; a given charge
    # still scales it; and nothing construction-only is stored.
    flat = ThinRFCavitySpec(400e6; voltage = 2e6, e0 = 275e9, mc2 = PMASS_EV)
    s1 = 1 * 2e6 / (b * 275e9)
    # (the voltage route stores charge = 1 beside its inputs and derives the strength at compile, API
    # migration stage 6: the compiled strength is what the spec stored before)
    @test Octopus.param(flat, :charge) === 1 && !hasparam(flat, :strength)
    @test compile_runtime(flat).strength == s1 == compile_runtime(twins[2][1]).strength
    @test compile_runtime(ThinAcceleratingCavitySpec(400e6; voltage = 2e6, e0 = 275e9, mc2 = PMASS_EV)).strength == s1
    @test compile_runtime(ThinRFCavitySpec(400e6; voltage = 2e6, e0 = 275e9, mc2 = PMASS_EV, charge = 2)).strength == 2 * s1
    # The voltage route stores its four inputs and never the reference object (API migration stage 6; until
    # then it stored the derived triple and none of the inputs).
    for spec in (twins[2][1], twins[4][1], flat)
        @test all(k -> haskey(stored(spec), k), (:charge, :voltage, :e0, :mc2)) && !haskey(stored(spec), :reference)
        @test !any(k -> haskey(stored(spec), k), (:strength, :beta0, :gamma0))
    end

    # The voltage route's energy without `voltage` is refused by name rather
    # than ignored (until 2026-11-25 a strength-route call carrying `e0` built
    # with the `e0` unread), on both kinds, the message naming the keyword,
    # `voltage` and the `reference` spelling, and every voltage-route keyword
    # given with it named. `mc2` and `charge` beside `strength` and `gamma0` are
    # the strength route's particle since the owner's answer 11 of 2026-12-08
    # (rounding-triage unit CP): stored, `charge` 1 by default, `charge` alone
    # refused by name (it names no particle). The flat strength route without
    # them is in `twins` above.
    for K in (ThinRFCavitySpec, ThinAcceleratingCavitySpec)
        err_v, msg_v = refusal(() -> K(400e6; strength = 0.01, gamma0 = g, e0 = 275e9))
        @test err_v isa ArgumentError && occursin("`e0` given without `voltage`", msg_v) &&
              occursin("reference = ReferenceParticle", msg_v)
        @test stored(K(400e6; strength = 0.01, gamma0 = g, mc2 = PMASS_EV))[:charge] === 1
        err_q, msg_q = refusal(() -> K(400e6; strength = 0.01, gamma0 = g, charge = 1))
        @test err_q isa ArgumentError && occursin("`charge` given beside `strength` without `mc2`", msg_q)
        err_3, msg_3 = refusal(() -> K(400e6; strength = 0.01, gamma0 = g,
                                        e0 = 275e9, mc2 = PMASS_EV, charge = 1))
        @test err_3 isa ArgumentError && occursin("`e0`, `mc2`, `charge` given without `voltage`", msg_3)
        # Presence, not value, on the flat routes: an explicit `nothing` is a given
        # value and no number, refused by name as an ArgumentError (`charge = nothing`
        # on the voltage route was a MethodError before the `charge` default moved
        # to a sentinel, and silently charge 1 in between).
        err_c, msg_c = refusal(() -> K(400e6; voltage = 2e6, e0 = 275e9, mc2 = PMASS_EV, charge = nothing))
        @test err_c isa ArgumentError && occursin("`charge` must be a number", msg_c) && occursin("nothing", msg_c)
        err_b, msg_b = refusal(() -> K(400e6; strength = 0.01, gamma0 = nothing))
        @test err_b isa ArgumentError && occursin("`gamma0` must be a number", msg_b)
        # `beta0` is no keyword since the API cleanup (owner decision 6): even an explicit `nothing` is the
        # removed spelling, refused by name before anything else is read
        err_r0, msg_r0 = refusal(() -> K(400e6; strength = 0.01, beta0 = nothing, gamma0 = g))
        @test err_r0 isa ArgumentError && occursin("removed in the API cleanup", msg_r0) && occursin("gamma0 = $(g)", msg_r0)
    end
end
@testset "Cavity chain composition, single-pass refusal, harmon resolution" begin
    # Closures of the Scope B ledger (2026-08-14): the chain now validates
    # EVERY cavity kind against the local reference, an accelerating line
    # refuses re-traversal, and harmon resolves against the line's
    # circumference through the survey channel (theory note Sec. 9 item 3).
    E0, V, mc2 = 1.0e9, 25.0e6, EMASS_EV
    acc(e) = ThinAcceleratingCavitySpec(1.3e9; voltage=V, e0=e, mc2=mc2)
    rfc(e) = ThinRFCavitySpec(2.99792458e6; voltage=1.0e5, e0=e, mc2=mc2)

    # A ring cavity mid-chain is a view of the same energy profile: it must
    # match the local reference where it sits, entry to derived exit.
    good = (rfc(E0), DriftSpec(L=1.0), acc(E0), DriftSpec(L=1.0),
            rfc(E0 + V), acc(E0 + V))
    Octopus._runtime_entries(TrackingTask(good))
    bad = (rfc(E0), DriftSpec(L=1.0), acc(E0), DriftSpec(L=1.0), rfc(E0))
    err = try
        Octopus._runtime_entries(TrackingTask(bad))
        nothing
    catch e
        e
    end
    @test err isa ArgumentError && occursin("ring cavity", sprint(showerror, err))
    # ...and two ring cavities declaring different references in one lattice
    # -- the two-E0 mistake, previously quiet -- now refuse even with no
    # accelerating cavity anywhere.
    err2 = try
        Octopus._runtime_entries(TrackingTask((rfc(E0), DriftSpec(L=1.0),
                                               rfc(2 * E0))))
        nothing
    catch e
        e
    end
    @test err2 isa ArgumentError && occursin("chain broken", sprint(showerror, err2))

    # An accelerating line is single-pass: multi-turn windows and
    # continuations refuse rather than track a second pass against a stale
    # reference.
    t = TrackingTask((DriftSpec(L=1.0), acc(E0)))
    rep = Phase6DRep([0.0], [0.0], [0.0], [0.0], [0.0], [0.0])
    execute!(t, rep; turns=1)
    @test_throws ArgumentError execute!(t, rep; turns=1)      # continuation
    t2 = TrackingTask((DriftSpec(L=1.0), acc(E0)))
    @test_throws ArgumentError execute!(t2, rep; turns=2)     # window

    # harmon: f = h*beta0*c/C resolved at bind. The harmonic-1 ring must
    # match the explicit-frequency ring built from the same C.
    C = 100.0
    b0, g0 = reference_beta_gamma(2.5e9, PMASS_EV)
    m = [1.0 0 0 0 0 0; 0 1.0 0 0 0 0; 0 0 1.0 0 0 0; 0 0 0 1.0 0 0;
         0 0 0 0 1.0 -0.2*C; 0 0 0 0 0 1.0]
    hring = TrackingTask((DriftSpec(L=C), Linear6DSpec(matrix=m),
                          ThinRFCavitySpec(; harmon=1, voltage=1.0e6,
                                           e0=2.5e9, mc2=PMASS_EV)))
    fring = TrackingTask((DriftSpec(L=C), Linear6DSpec(matrix=m),
                          ThinRFCavitySpec(b0 * CLIGHT / C; voltage=1.0e6,
                                           e0=2.5e9, mc2=PMASS_EV)))
    zh = Float64[]; zf = Float64[]
    reph = Phase6DRep([0.0], [0.0], [0.0], [0.0], [1e-3], [0.0])
    repf = Phase6DRep([0.0], [0.0], [0.0], [0.0], [1e-3], [0.0])
    for _ in 1:64
        execute!(hring, reph; turns=1); push!(zh, reph.z[1])
        execute!(fring, repf; turns=1); push!(zf, repf.z[1])
    end
    @test isapprox(zh, zf; rtol=1e-12)
    # A bare-compiled harmon cavity has no circumference: NaN k, and the
    # kick refuses with a static message rather than tracking garbage.
    hcav = Octopus.ThinRFCavity(ThinRFCavitySpec(; harmon=1, voltage=1.0e6,
                                                 e0=2.5e9, mc2=PMASS_EV))
    @test isnan(hcav.k)
    @test_throws ErrorException hcav(0.0, 0.0, 0.0, 0.0, 1e-3, 0.0)
    # Exactly one of frequency/harmon.
    @test_throws ArgumentError ThinRFCavitySpec(; frequency=1e6, harmon=2,
        voltage=1.0e6, e0=2.5e9, mc2=PMASS_EV)
    @test_throws ArgumentError ThinRFCavitySpec(; harmon=-1, voltage=1.0e6,
        e0=2.5e9, mc2=PMASS_EV)
end
@testset "Longitudinal conventions convert exactly" begin
    # docs/theory/lattice_hamiltonian_and_conventions.md Section 2, implemented.
    # The claim being tested is not "accurate" but EXACT: all four pairs come
    # from one (q_t, p_t) by generating functions, so every conversion is
    # symplectic at any amplitude, not to first order in delta.
    convs = (TIME_ENERGY, SIGMA_PSIGMA, PATHLENGTH_DELTA, TIME_DELTA)
    cases = (reference_beta_gamma(275e9, PMASS_EV),      # proton, beta0 < 1 visibly
             reference_beta_gamma(24e9, PMASS_EV),       # proton, lower
             reference_beta_gamma(10e9, EMASS_EV))       # electron, ultrarelativistic

    @test convention_number.(convs) == (1, 2, 3, 4)
    @test tracking_convention() === PATHLENGTH_DELTA     # Octopus tracks #3

    # round trip, every ordered pair, with and without an arc offset
    for (b0, g0) in cases, s in (0.0, 37.0), a in convs, b in convs
        z1, p1 = convert_longitudinal(PATHLENGTH_DELTA => a, 1.3e-3, 8.0e-4;
                                      beta0=b0, gamma0=g0, s=s)
        z2, p2 = convert_longitudinal(a => b, z1, p1; beta0=b0, gamma0=g0, s=s)
        z3, p3 = convert_longitudinal(b => a, z2, p2; beta0=b0, gamma0=g0, s=s)
        @test max(abs(z3 - z1), abs(p3 - p1)) < 1.0e-15
    end

    # 2026-08-05_b audit, U14-3: a particle decelerated below rest energy drives
    # `_delta_from_pt`'s radicand negative, and `sqrt` THREW a DomainError --
    # the one outcome the loss design cannot use. A dead particle is defined by
    # a non-finite coordinate, and `allow_lost_particles` exists so a run
    # continues over the survivors; a throw is invisible to that, and in a CUDA
    # kernel it aborted the whole launch instead of losing one particle. It
    # returns NaN now, which is also better device IR (one fewer throw on a
    # kernel-reachable branch).
    # DERIVED, not hand-typed. This block used to read
    # `b0 = 0.9268998208, g0 = 2.664472`, which is not one particle: the pair
    # leaves `1/b0^2 - 1/(b0*g0)^2 - 1 = -3.8e-8` where the identity says
    # exactly zero, so the two conversions below stop being mutual inverses
    # (2026-08-05_b audit, U14-4).
    let (b0, g0) = reference_beta_gamma(2.5e9, PMASS_EV)   # 2.5 GeV proton
        threshold = -inv(b0) + inv(b0 * g0)
        @test isnan(Octopus._delta_from_pt(threshold - 1.0e-4, b0, g0))
        @test isnan(Octopus._delta_from_pt(-1.0, b0, g0))
        @test isfinite(Octopus._delta_from_pt(threshold + 1.0e-3, b0, g0))
        # The conversion the RF kick runs per particle per turn yields
        # non-finite coordinates rather than throwing, so loss accounting sees it.
        zz, pp = convert_longitudinal(TIME_ENERGY => PATHLENGTH_DELTA, 0.01, -1.0;
                                      beta0=b0, gamma0=g0)
        @test !isfinite(zz) || !isfinite(pp)
        # In-range values are untouched: exact inverse of _pt_from_delta.
        for d in (-0.5, -0.1, 0.0, 0.05, 0.3)
            @test isapprox(Octopus._delta_from_pt(Octopus._pt_from_delta(d, b0, g0), b0, g0),
                           d; rtol = 1.0e-14, atol = 1.0e-15)
        end
    end

    # 2026-08-05_b audit, U14-4: both conversions used to be written in their
    # literal `-1 + √(...)` / `-1/β₀ + √(...)` forms, which subtract two
    # quantities that are both ≈ 1. That costs ~1e-16 ABSOLUTE regardless of
    # amplitude, so the relative accuracy degraded as 1/δ: measured 8.9e-5
    # relative error at p_t = 1e-12, and the δ → p_t → δ round trip returned
    # exactly ZERO for δ = 1e-16 -- a small-amplitude synchrotron oscillation
    # erased by the coordinate change alone. The identity
    # `1/β₀² - 1/(β₀γ₀)² = 1` is exact, which makes both cancellation-free.
    #
    # RELATIVE tolerances only, and no atol: an absolute tolerance is exactly
    # what hid this, and it is the small-amplitude end that the old forms lost.
    @testset "longitudinal conversions keep relative accuracy at small amplitude" begin
        for (b0, g0) in cases
            # δ = 0 is now bit-exact both ways, not 1.1e-16 off.
            @test Octopus._pt_from_delta(0.0, b0, g0) === 0.0
            @test Octopus._delta_from_pt(0.0, b0, g0) === 0.0
            for d in (3.0e-2, 1.0e-4, 1.0e-8, 1.0e-12, 1.0e-16,
                      -1.0e-3, -1.0e-8, -1.0e-14)
                rt = Octopus._delta_from_pt(Octopus._pt_from_delta(d, b0, g0), b0, g0)
                @test abs(rt - d) <= 1.0e-15 * abs(d)      # was 1.0 at d = 1e-16
            end
        end
        # Forward accuracy against the TRUE value: BigFloat all the way from
        # E₀/mc², not a BigFloat evaluation of the literal expression on the
        # already-rounded β₀. The distinction matters and is the point of the
        # rewrite -- `1/β₀² - 1/(β₀γ₀)² = 1` is the exact physical relation, so
        # using it REPAIRS the stored β₀'s own rounding instead of inheriting
        # it, and the identity-based form is therefore closer to the truth than
        # an exact evaluation of the form it replaced. Referencing the literal
        # expression would score that improvement as an error.
        for (E0, mc2) in ((275e9, PMASS_EV), (2.5e9, PMASS_EV), (10e9, EMASS_EV))
            b0, g0 = reference_beta_gamma(E0, mc2)
            for pt in (1.0e-2, 1.0e-6, 1.0e-10, 1.0e-12)
                G = BigFloat(E0) / BigFloat(mc2)
                B = sqrt((G - 1) * (G + 1)) / G
                ibg = inv(B * G)
                ref = -1 + sqrt((inv(B) + BigFloat(pt))^2 - ibg * ibg)
                got = Octopus._delta_from_pt(pt, b0, g0)
                @test abs(got - ref) <= 1.0e-15 * abs(ref)  # was 8.9e-5 at 1e-12
            end
        end
        # An inconsistent (beta0, gamma0) pair cannot be built: beta0 and gamma0
        # are two views of one reference energy, the cancellation-free
        # conversions are mutual inverses only where the identity holds, and a
        # pair typed by hand can disagree. This was not hypothetical: the
        # SymplecticityContract's own thin-RF-cavity fixture carried
        # `beta0=0.99, gamma0=100.0` (residual 2.0e-2, no particle at all) and
        # the round-trip block above carried a pair hand-typed to 10 digits
        # (residual -3.8e-8). Until the API cleanup the constructor refused an
        # inconsistent pair (tolerance 1e-10); since owner decisions 4 and 6
        # (2026-12-05) the cavity takes `gamma0` alone and DERIVES beta0 at
        # compile, and the pair spelling, consistent or not, is refused by name.
        # "0 or one ulp" (the docstring): exactly 0 for 29.6% of proton energies
        # in [1, 300] GeV and -5.55e-16 at 275.1 GeV (2026-10-18 audit
        # F-213/U32-4), so this energy's pin is the docstring's bound, not the
        # bit pattern it happens to produce.
        @test abs(reference_pair_residual(reference_beta_gamma(275e9, PMASS_EV)...)) <= eps()
        for (E0, mc2) in ((275e9, PMASS_EV), (2.5e9, PMASS_EV), (10e9, EMASS_EV))
            @test abs(reference_pair_residual(reference_beta_gamma(E0, mc2)...)) <= 1.0e-15
        end
        @test abs(reference_pair_residual(0.99, 100.0)) > 1.0e-2
        for (bb, gg) in ((0.99, 100.0), (0.9268998208, 2.664472), (sqrt(99.0 * 101.0) / 100.0, 100.0))
            err = try ThinRFCavitySpec(197.0e6; strength = 1.0e-4, beta0 = bb, gamma0 = gg); nothing catch e; e end
            @test err isa ArgumentError && occursin("removed in the API cleanup", sprint(showerror, err)) &&
                  occursin("gamma0 = $(gg)", sprint(showerror, err))
        end
        # gamma0 alone constructs, and the compile derives the beta0 the
        # consistent fixture typed, bit for bit: its map is symplectic to
        # 1.8e-13 -- 800x better than the pre-rewrite forms managed on the
        # inconsistent fixture that used to stand here.
        @test compile_runtime(ThinRFCavitySpec(197.0e6; strength = 1.0e-4, gamma0 = 100.0)).beta0 ===
              sqrt(99.0 * 101.0) / 100.0

        # The rewrite must not put a throw back on a kernel-reachable branch:
        # δ → -1 drives `1/β₀² + (2δ + δ²)` through zero, which is why the
        # radicand is kept in its provably-non-negative `(1+δ)² + 1/(β₀γ₀)²`
        # form rather than the algebraically equal one.
        for (b0, g0) in cases, d in (-1.0, -1.0 - 1.0e-12, -1.0 - 1.0e-6, -2.0)
            @test isfinite(Octopus._pt_from_delta(d, b0, g0))
        end
    end

    # exactly symplectic: the 2x2 longitudinal Jacobian has unit determinant
    for (b0, g0) in cases, a in convs, b in convs
        a === b && continue
        J = zeros(2, 2)
        for j in 1:2
            zc = complex(1.3e-3, j == 1 ? 1e-30 : 0.0)
            pc = complex(8.0e-4, j == 2 ? 1e-30 : 0.0)
            o = convert_longitudinal(a => b, zc, pc; beta0=b0, gamma0=g0, s=37.0)
            J[:, j] = [imag(o[1]), imag(o[2])] ./ 1e-30
        end
        @test abs(J[1, 1] * J[2, 2] - J[1, 2] * J[2, 1] - 1) < 1.0e-14
    end

    # the note's own identities, term by term
    let (b0, g0) = reference_beta_gamma(24e9, PMASS_EV), z = 1.3e-3, pz = 8.0e-4
        z1, pt = convert_longitudinal(PATHLENGTH_DELTA => TIME_ENERGY, z, pz; beta0=b0, gamma0=g0)
        z2, ps = convert_longitudinal(PATHLENGTH_DELTA => SIGMA_PSIGMA, z, pz; beta0=b0, gamma0=g0)
        z4, d4 = convert_longitudinal(PATHLENGTH_DELTA => TIME_DELTA, z, pz; beta0=b0, gamma0=g0)
        beta = particle_beta(PATHLENGTH_DELTA, pz; beta0=b0, gamma0=g0)
        @test z2 ≈ b0 * z1 atol = 1.0e-18
        @test z4 ≈ beta * z1 atol = 1.0e-18
        @test ps ≈ pt / b0 atol = 1.0e-18
        @test d4 ≈ pz atol = 1.0e-15               # #3 and #4 share a momentum
        @test beta ≈ (1 + pz) / (1 / b0 + pt) atol = 1.0e-15
        # an on-momentum particle travels at the reference velocity, exactly
        @test particle_beta(PATHLENGTH_DELTA, 0.0; beta0=b0, gamma0=g0) == b0
    end

    # `s` shifts ONLY PathLengthDelta -- its coordinate is s - l rather than a
    # pure time. That is the PTC `TIME=FALSE` offset the note flags, isolated
    # here so a comparison cannot pick it up by accident.
    let (b0, g0) = reference_beta_gamma(24e9, PMASS_EV)
        for c in convs
            a = convert_longitudinal(TIME_ENERGY => c, 1.3e-3, 8.0e-4; beta0=b0, gamma0=g0, s=0.0)
            b = convert_longitudinal(TIME_ENERGY => c, 1.3e-3, 8.0e-4; beta0=b0, gamma0=g0, s=37.0)
            if c === PATHLENGTH_DELTA
                @test abs(b[1] - a[1]) > 1.0e-6
            else
                @test b[1] == a[1]
            end
        end
    end

    # reference kinematics, and the error a kinetic energy would produce
    @test reference_gamma(275e9, PMASS_EV) ≈ 275e9 / PMASS_EV
    @test reference_beta(10e9, EMASS_EV) < 1
    @test reference_beta(1e12, EMASS_EV) > reference_beta(10e9, EMASS_EV)
    @test_throws ArgumentError reference_beta(0.5 * PMASS_EV, PMASS_EV)

    # differentiable, like every other map: dz1/dz = 1/beta for #3 -> #1
    let (b0, g0) = reference_beta_gamma(24e9, PMASS_EV), h = 1e-30, pz = 8.0e-4
        o = convert_longitudinal(PATHLENGTH_DELTA => TIME_ENERGY, complex(1.3e-3, h), pz;
                                 beta0=b0, gamma0=g0)
        @test imag(o[1]) / h ≈ 1 / particle_beta(PATHLENGTH_DELTA, pz; beta0=b0, gamma0=g0) rtol = 1e-12
    end
end
@testset "linear-map friendly constructors promote their element type" begin
    # `numeric_type` is for SPECS: `numeric_type(x, default=Float64) = default`
    # catches everything else, so calling it on a compiled runtime element
    # returns Float64 no matter what the element holds -- every assertion below
    # would pass vacuously. The runtime element's own last type parameter is
    # the number type, for all four kinds.
    map_eltype(el) = typeof(el).parameters[end]
    @test map_eltype(compile_runtime(XYCouplingSpec{Float32}(r1 = 0.1f0))) === Float32
    @test numeric_type(compile_runtime(XYCouplingSpec{Float32}(r1 = 0.1f0))) === Float64
    # 2026-08-05_b audit, U9-6: the four friendly linear-map constructors
    # hard-coded `{Float64}` and then converted with `T(value)`, so a Dual or
    # Complex parameter died with `Float64(::Dual)` unless the caller spelled
    # `Spec{T}` -- while every lattice magnet promotes automatically. Half of a
    # `T<:Number` widening delivers nothing.
    u = (1.0e-3, 2.0e-4, 5.0e-4, 1.0e-4, 1.0e-2, 3.0e-3)
    for f in (t -> CrabDispersionSpec(zeta1 = 0.11 + t),
              t -> MomentumDispersionSpec(eta1 = 0.11 + t),
              t -> XYCouplingSpec(r1 = 0.11 + t),
              t -> Linear6DSpec(beta1 = (3.1, 2.2, 40.0), dmu = (0.3 + t, 0.2, 0.1)),
              t -> Linear6DSpec(beta1 = (3.1, 2.2, 40.0), dmu = (0.3, 0.2, 0.1),
                                zeta1 = (0.01 + t, 0.0, 0.0, 0.0)))
        @test ForwardDiff.derivative(t -> sum(compile_runtime(f(t))(u...)), 0.0) isa Float64
    end
    # Two derivatives that must be NONZERO, so the test cannot pass by the
    # Dual silently collapsing to a Float64 on the way in.
    @test ForwardDiff.derivative(
        t -> compile_runtime(Linear6DSpec(beta1 = (3.1, 2.2, 40.0),
                                          dmu = (0.3 + t, 0.2, 0.1)))(u...)[1], 0.0) != 0
    @test ForwardDiff.derivative(
        t -> compile_runtime(Linear6DSpec(beta1 = (3.1, 2.2, 40.0), dmu = (0.3, 0.2, 0.1),
                                          zeta1 = (0.01 + t, 0.0, 0.0, 0.0)))(u...)[1], 0.0) != 0

    # Float64 is a FLOOR, not merely a fallback -- integers and rationals still
    # land on Float64, so this change only ever widens.
    for s in (CrabDispersionSpec(zeta1 = 1//10), MomentumDispersionSpec(eta1 = 0),
              XYCouplingSpec(r1 = 1//10),
              Linear6DSpec(beta1 = (3, 2, 40), dmu = (0.3, 0.2, 0.1)),
              Linear6DSpec(matrix = Matrix{Int}(I, 6, 6)))
        @test map_eltype(compile_runtime(s)) === Float64
    end
    # Descriptive metadata takes no part in the promotion: an integer
    # `some_count=2` must not drag the element type down to Int.
    let s = (@test_logs (:warn,) CrabDispersionSpec(zeta1 = 0.1, some_count = 2))
        @test map_eltype(compile_runtime(s)) === Float64
    end

    # 2026-08-05_b audit, U9-6, second half: `_linear6d_matrix_from_optics`
    # promoted over beta/alpha/dmu but NOT zeta/eta/R. Unreachable through the
    # friendly constructor, which pre-converts -- but reachable through the raw
    # `ElementSpec`, which is the documented flexible form.
    let dual = ForwardDiff.Dual(0.01, 1.0), z4 = (0.0, 0.0, 0.0, 0.0)
        raw = ElementSpec{:linear6d}(Dict{Symbol,Any}(
            :beta1 => (3.1, 2.2, 40.0), :beta2 => (3.1, 2.2, 40.0),
            :alpha1 => (0.0, 0.0, 0.0), :alpha2 => (0.0, 0.0, 0.0),
            :dmu => (0.3, 0.2, 0.1),
            :zeta1 => (dual, 0.0, 0.0, 0.0), :eta1 => z4, :R1 => z4,
            :zeta2 => z4, :eta2 => z4, :R2 => z4,
            :tracking_method => Symplectic6DMap()))
        @test map_eltype(compile_runtime(raw)) <: ForwardDiff.Dual
    end

    # 2026-08-05_b audit, U9-7: `XYCoupling(r1::T, r2::T, r3::T, r4::T)` was
    # strict same-type, so writing an exact zero as `0` rather than `0.0` --
    # which is what anyone does -- was a MethodError.
    @test map_eltype(XYCoupling(0.01, 0, 0, 0)) === Float64
    @test map_eltype(XYCoupling(1//100, 0.0, 0.0, 0.0)) === Float64
    @test map_eltype(XYCoupling(0.01, 0, 0, 0, XY_MODEB)) === Float64
    @test XYCoupling(0.01, 0, 0, 0, XY_MODEB).mode === XY_MODEB
end
@testset "Loss accounting reports itself" begin
    # Drained on a task so a full pipe buffer cannot deadlock the capture.
    function capture_stdout(f)
        original = stdout
        rd, wr = redirect_stdout()
        reader = @async read(rd, String)
        try
            f()
        finally
            redirect_stdout(original)
            close(wr)
        end
        return fetch(reader)
    end

    line = (DriftSpec(L=1.0), ApertureSpec(x_limit=2.0e-3, name="COLL_A"),
            DriftSpec(L=2.5), ApertureSpec(y_limit=1.0e-3, name="COLL_B"),
            DriftSpec(L=0.5))
    mk() = Phase6DRep([1.0e-3, 5.0e-3, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0],
                      [0.0, 0.0, 4.0e-3, 0.0], [0.0, 0.0, 0.0, 0.0],
                      zeros(4), zeros(4))

    # Arc position: the summed L ahead of each aperture, in the same order as
    # aperture_names and aperture_counts so a reader can zip the three.
    @test Octopus._aperture_s_positions(line) == [1.0, 3.5]
    @test Octopus._aperture_s_positions((MarkerSpec(), DriftSpec(L=0.4),
                                         ApertureSpec(x_limit=1.0))) == [0.4]
    # Zero-length entries advance nothing, including an in-line observer.
    @test Octopus._aperture_s_positions(
        (DriftSpec(L=1.0), ScheduledObserver(BPMObserver("b")),
         ApertureSpec(x_limit=1.0))) == [1.0]

    allow_lost_particles(; enabled=true) do
        # Silent when nothing was lost: this is what keeps an automatic
        # diagnostic usable in a test suite and a validation sweep.
        quiet = capture_stdout() do
            execute!(TrackingTask((DriftSpec(L=1.0),
                                   ApertureSpec(x_limit=1.0, name="WIDE"))), mk(); turns=1)
        end
        @test isempty(quiet)

        # Lossy run with no file: the summary goes to stdout, per collimator.
        out = capture_stdout() do
            execute!(TrackingTask(line), mk(); turns=1)
        end
        @test occursin("2 of 4 particles lost", out)
        @test occursin("COLL_A", out) && occursin("COLL_B", out)

        # ... and the off-switch works, or a library that chatters cannot be used.
        @test isempty(capture_stdout() do
            execute!(TrackingTask(line; loss_report=false), mk(); turns=1)
        end)

        # The switch skips the O(N) reduction rather than suppressing its
        # output, which is the point of having it -- so it also switches off the
        # detection. No warning on a non-finite particle, and no summary in the
        # file. Pinned because it is a trade a caller should not discover.
        @test Octopus._task_loss_summary(TrackingTask(line; loss_report=false),
                                         mk()) === nothing
        @test Octopus._task_loss_summary(TrackingTask(line), mk()) !== nothing
        silent = tempname() * ".h5"
        execute!(TrackingTask(line; artifact=silent, loss_report=false), mk(); turns=1)
        let l = read(TaskOutput(silent), :losses)
            @test l.summary === nothing          # detection off, records still written
            @test l.aperture_s == [1.0, 3.5]
        end
        rm(silent; force=true)

        # An artifact was asked for, so the console stays quiet and the numbers
        # land in its /losses group instead -- including the arc positions,
        # which the writer has always accepted and nothing ever supplied.
        path = tempname() * ".h5"
        @test isempty(capture_stdout() do
            execute!(TrackingTask(line; artifact=path), mk(); turns=1)
        end)
        let l = read(TaskOutput(path), :losses)
            @test l.aperture_s == [1.0, 3.5]
            @test l.aperture_names == ["COLL_A", "COLL_B"]
            # The whole summary, field for field and in order. `logged` and
            # `folded` joined it 2026-09-07: `logged` so
            # `sum(aperture_counts) == summary_logged` is checkable inside the
            # file, `folded` so a crashed divided run's rank-local accounting
            # says so rather than reading like a completed run's. Both apertures
            # attributed one particle each, and a completed run is folded.
            @test l.summary == (particles=4, live=2, dead=2, logged=2,
                                folded=true, unattributed=0)
            @test l.summary.logged == sum(l.aperture_counts)
        end
        rm(path; force=true)

        # `unattributed` is the whole reason the summary exists: a particle that
        # went non-finite with no aperture responsible. It must warn, and it
        # must do so even when the line has no aperture at all -- which is
        # exactly the case where nothing else would notice.
        nan_rep() = Phase6DRep([1.0e-3, NaN], [0.0, 0.0], [0.0, 0.0],
                               [0.0, 0.0], zeros(2), zeros(2))
        @test_logs (:warn,) match_mode = :any execute!(
            TrackingTask((DriftSpec(L=1.0), ApertureSpec(x_limit=1.0, name="WIDE"))),
            nan_rep(); turns=1)
        @test_logs (:warn,) match_mode = :any execute!(
            TrackingTask((DriftSpec(L=1.0),)), nan_rep(); turns=1)
        # ... and with the reduction skipped there is nothing left to warn from.
        @test_logs execute!(TrackingTask((DriftSpec(L=1.0),); loss_report=false),
                            nan_rep(); turns=1)
    end
end
if _lane_gate("Curved frame x transverse field: every routing is a gradient")
@testset "Curved frame x transverse field: every routing is a gradient" begin
    # The h != 0 cross-product sweep (archived todo row). A straight multipole
    # kick in a curved frame is a gradient iff h*Im f == 0 -- pure normal
    # dipole content only; everything else must route through the curved
    # potential. The 2026-08-03 audit found the routing missing twice
    # (2.5e-3 .. 3.2e-2 of symplecticity); this pins the whole content grid
    # on the kinds whose schemas offer both curvature and field -- originally
    # exactly sbend and solenoid, since U9-2 (2026-08-15) all six
    # lattice-magnet kinds, each with a routing case below -- plus the
    # undeclared-h channel through the shared LatticeMagnet compile. The
    # derived both-directions tripwire at the end keeps the case list honest.
    S6 = zeros(6, 6)
    for (q, p) in ((1, 2), (3, 4), (5, 6))
        S6[q, p] = 1.0
        S6[p, q] = -1.0
    end
    u0 = [1.0e-3, 1.0e-4, -0.5e-3, 2.0e-4, 1.0e-3, 1.0e-4]
    residual(mapf) = begin
        J = ForwardDiff.jacobian(u -> collect(mapf(u...)), u0)
        maximum(abs, J' * S6 * J - S6)
    end

    # Instrument self-check, and the sweep's negative control: the straight
    # kick fed skew-dipole content at h != 0 is the recorded defect, and the
    # residual must reproduce its analytic magnitude L*h*Ks0 -- measured to
    # 15 digits when this was built.
    let bad = (x, px, y, py, z, pz) ->
            Octopus._lattice_kick((0.0,), (0.05,), 0.05, 1.0, x, px, y, py, z, pz)
        @test isapprox(residual(bad), 2.5e-3; rtol=1.0e-6)
    end

    contents = [NamedTuple(), (kn=(0.02,),), (ks=(0.05,),), (kn=(0.0, 0.6),),
                (ks=(0.0, 0.6),), (kn=(0.0, 0.0, 2.0),), (ks=(0.0, 0.0, 2.0),),
                (kn=(0.0, 0.0, 0.0, 12.0),), (ks=(0.0, 0.0, 0.0, 12.0),),
                (kn=(0.0, 0.6, 1.0), ks=(0.03, 0.2))]
    for kw in contents
        @test residual(compile_runtime(SBendSpec(; L=1.1, h=0.05, b0=0.05, nst=2, kw...))) < 1.0e-12
    end
    for kw in [(nst=1,), (nst=8,), (nst=2, integrator_order=4),
               (nst=2, bend_model=:drift_kick), (nst=2, e1=0.1, e2=0.1),
               (nst=2, bend_fringe=false), (nst=2, fringe=:multipole)]
        @test residual(compile_runtime(SBendSpec(; L=1.1, h=0.05, b0=0.05,
                                                 ks=(0.05, 0.4), kw...))) < 1.0e-12
    end
    @test residual(compile_runtime(SBendSpec(; L=1.1, h=0.05, b0=0.03, nst=2,
                                             ks=(0.05, 0.4)))) < 1.0e-12
    # Solenoid: skew multipoles are spelled kskew there. This grid also
    # regression-covers the coordinate Jacobian itself -- `_sol_log_over_h`
    # used a strict `(::T, ::T)` signature and the curved solenoid was a
    # MethodError under ForwardDiff with Float64 elements until this sweep
    # was built (same strict-signature class as part 7's G1).
    sol_kw(kw) = NamedTuple(k === :ks ? :kskew => v : k => v for (k, v) in pairs(kw))
    for kw in contents
        # The empty content is the pure curved solenoid, which takes the
        # implicit-midpoint path and sits at its 1.1e-9 nst=4 floor -- it is
        # asserted at the right tolerances by the dedicated pair below, not
        # here. The 2026-08-05 audit found this loop asserting 1e-12 on it,
        # which failed (deterministically) every full-suite run since the
        # sweep landed and aborted the suite at this testset.
        isempty(pairs(kw)) && continue
        @test residual(compile_runtime(SolenoidSpec(; L=1.3, ks=1.7, h=0.18,
                                                    nst=4, sol_kw(kw)...))) < 1.0e-12
    end
    # The pure curved solenoid takes the implicit-midpoint path, whose fixed
    # 16-sweep solve has a DOCUMENTED convergence floor at coarse nst
    # (1.1e-9 at nst=4, machine epsilon by nst=16, per the table beside
    # _SOL_MIDPOINT_ITERS) -- convergent with nst, unlike the structural
    # non-gradient this sweep exists to catch, which nst does not remove.
    @test residual(compile_runtime(SolenoidSpec(L=1.3, ks=1.7, h=0.18, nst=4))) < 1.0e-8
    @test residual(compile_runtime(SolenoidSpec(L=1.3, ks=1.7, h=0.18, nst=16))) < 1.0e-12
    # Undeclared h on a raw spec still routes through the shared gate.
    @test residual(compile_runtime(ElementSpec{:quadrupole}(;
        L=0.7, nst=2, kn=(0.0, 1.1), ks=(0.04,), h=0.05))) < 1.0e-12

    # Since the body schemas completed (U9-2, 2026-08-15), EVERY lattice-
    # magnet kind declares both curvature and field content -- that is the
    # schema telling the truth about the one shared runtime, and the derived
    # tripwire below correctly demanded these kinds join the sweep the moment
    # the declarations landed. One mixed normal-and-skew case per kind
    # through the FRIENDLY constructor: the kernel grid above already pins
    # the shared curved potential exhaustively; these pin each constructor's
    # routing into it.
    @test residual(compile_runtime(DriftSpec(; L=0.7, h=0.05, nst=2,
        kn=(0.0, 1.1), ks=(0.04,)))) < 1.0e-12
    @test residual(compile_runtime(QuadrupoleSpec(; L=0.7, h=0.05, nst=2,
        k1=1.1, ks=(0.04,)))) < 1.0e-12
    @test residual(compile_runtime(SextupoleSpec(; L=0.6, h=0.05, nst=2,
        k2=2.0, ks=(0.04, 0.2)))) < 1.0e-12
    @test residual(compile_runtime(OctupoleSpec(; L=0.5, h=0.05, nst=2,
        k3=12.0, ks=(0.04,)))) < 1.0e-12
    @test residual(compile_runtime(MultipoleSpec(; L=0.6, h=0.05, nst=2,
        k1=0.6, k2=1.0, ks=(0.03, 0.2)))) < 1.0e-12

    # DERIVE the case list the comment above claims is derived.
    #
    # "the only two kinds whose schemas offer both curvature and field (derived,
    # not assumed)" was a hand-assertion: nothing in this testset computed that
    # set, so a newly registered kind carrying both would be swept by nothing
    # and fail no test. The claim was true when written -- exactly
    # [:sbend, :solenoid] carried both -- but that was a fact about that HEAD,
    # not an invariant the suite maintains, which is precisely why this
    # tripwire fired when the U9-2 schema completion (2026-08-15) made all six
    # lattice-magnet kinds declare both: the five new combinations got their
    # cases above the moment their declarations landed, which is the tripwire
    # doing its one job. The right long-term shape remains
    # `kinds_declaring_without_case == 0` on SymplecticityContract
    # (2026-08-05_b audit, U18-4).
    let curvature_keys = (:h, :curved, :b0),
        field_keys = (:kn, :ks, :kskew, :k1, :k2, :k3, :knl, :ksl),
        swept = Set([:sbend, :solenoid, :drift, :quadrupole, :sextupole,
                     :octupole, :multipole])
        both = Symbol[]
        for T in registered_element_specs()
            schema = parameter_schema(T)
            keys_present = keys(schema)
            any(k -> k in keys_present, curvature_keys) || continue
            any(k -> k in keys_present, field_keys) || continue
            push!(both, Octopus.element_meta(T).kind)
        end
        # Both directions, so the tripwire fires on an ADDITION (a new kind the
        # sweep does not cover) and on a REMOVAL (a swept kind that lost its
        # curvature or field, making its cases above vacuous).
        @test isempty(setdiff(Set(both), swept))     # unswept kind carrying both
        @test isempty(setdiff(swept, Set(both)))     # swept kind that no longer does
        @test Set(both) == swept
    end
end
end # _lane_gate("Curved frame x transverse field: every routing is a gradient")
@testset "Straight solenoids differentiate, and curved=false means straight" begin
    # 2026-08-05 audit F17 (U10-1/2/3/4). The straight solenoid's body was
    # complex-typed (`complex(x, y)` has no Dual method) and `_curv_sin` was
    # strict `(::T,::T)` with a coordinate-dependent kappa, so EVERY straight
    # solenoid was a MethodError under a ForwardDiff coordinate Jacobian —
    # invisible to the h≠0 sweep above, which only exercises curved solenoids.
    # The map is now a real-arithmetic transcription, verified bit-identical
    # on floats over a 42-point grid. And `curved=false` stored the RAW h, so
    # the solenoid tracked a silent non-gradient kick (|J'SJ-S| = 2.5e-3)
    # and the magnet kept the curvature its own warning said was ignored
    # (1.6e-7 against a real h=0 track); both runtimes now store the
    # curvature they actually track with.
    S6 = zeros(6, 6)
    for (q, p) in ((1, 2), (3, 4), (5, 6))
        S6[q, p] = 1.0
        S6[p, q] = -1.0
    end
    u0 = [1.0e-3, 1.0e-4, -0.5e-3, 2.0e-4, 1.0e-3, 1.0e-4]
    residual(mapf) = begin
        J = ForwardDiff.jacobian(u -> collect(mapf(u...)), u0)
        maximum(abs, J' * S6 * J - S6)
    end
    # Straight pure solenoid and straight solenoid with multipoles: the
    # Jacobian exists (no MethodError) and the map is symplectic.
    @test residual(compile_runtime(SolenoidSpec(L=1.3, ks=1.7))) < 1.0e-10
    @test residual(compile_runtime(SolenoidSpec(L=1.3, ks=1.7,
                                                kskew=(0.05,), nst=4))) < 1.0e-10
    # A dual PARAMETER through the multipole strengths compiles and tracks
    # (U10-2: the promotion once covered only L, ks, h).
    d_k1 = ForwardDiff.derivative(0.6) do k1
        el = compile_runtime(SolenoidSpec(L=1.3, ks=1.7, kn=(0.0, k1), nst=2))
        el(u0...)[2]
    end
    @test isfinite(d_k1)
    # curved=false with h≠0 warns, stores h=0, and tracks EXACTLY as h=0.
    sol_cf = @test_logs (:warn, r"curved = false") match_mode = :any compile_runtime(
        SolenoidSpec(L=1.3, ks=1.7, h=0.05, kskew=(0.05,), curved=false, nst=4))
    sol_h0 = compile_runtime(SolenoidSpec(L=1.3, ks=1.7, kskew=(0.05,), nst=4))
    @test sol_cf.h == 0.0
    @test sol_cf(u0...) == sol_h0(u0...)
    @test residual(sol_cf) < 1.0e-9
    mag_cf = @test_logs (:warn, r"curved = false") match_mode = :any compile_runtime(
        SBendSpec(L=1.1, h=0.1, b0=0.1, kn=(0.0, 0.4), curved=false, nst=2))
    mag_h0 = compile_runtime(SBendSpec(L=1.1, h=0.0, b0=0.1, kn=(0.0, 0.4), nst=2))
    @test mag_cf(u0...) == mag_h0(u0...)
end
@testset "A dual alignment parameter on a line differentiates like the element's (fix batch 3, F-126)" begin
    # `_wrap_numeric_type` took the members' common type over the line spec's
    # own promotion, so `BeamLine(...; x_offset=Dual)` threw
    # `MethodError: Float64(::Dual)` in `_misalignment_wrap` (and the same
    # `T(...)` in `_ref_tilt_wrap`), while a single element differentiates
    # (AD = central FD = 0.68 for x_offset, the audit's probe2). The Float64
    # FLOOR now yields to the members' declared precision -- a Float32 girder
    # keeps Float32 frame changes -- and any other spec type (a dual, a
    # complex, a BigFloat) widens the wrap.
    u = (1.0e-3, 2.0e-4, 5.0e-4, 1.0e-4, 1.0e-2, 3.0e-3)
    q() = QuadrupoleSpec(L=0.4, k1=1.7)
    g(t) = compile_runtime(BeamLine("G", q(); x_offset=t))(u...)[2]
    e(t) = compile_runtime(QuadrupoleSpec(L=0.4, k1=1.7, x_offset=t))(u...)[2]
    @test compile_runtime(BeamLine("G", q(); x_offset=ForwardDiff.Dual(0.0, 1.0))) isa
          MisalignedElement{<:Octopus.CompositeLine,<:ForwardDiff.Dual}
    dg, de = ForwardDiff.derivative(g, 0.0), ForwardDiff.derivative(e, 0.0)
    # The girder of one quadrupole equals the quadrupole misaligned directly
    # to 5e-14 (nested-lines testset) and AD differentiates that same
    # algebra, so the two derivatives agree to roundoff; central FD at
    # h = 1e-6 is the independent check, good to h^2 f''' ~ 1e-12 and the
    # cancellation of two O(1e-3) values at eps, ~1e-10.
    @test abs(dg - de) < 1.0e-12
    @test abs(dg - (g(1.0e-6) - g(-1.0e-6)) / 2.0e-6) < 1.0e-8
    @test abs(de) > 0.5                         # k1 L = 0.68, not a collapsed zero
    # ref_tilt on a line goes through the same type rule.
    b() = SBendSpec(L=1.0, h=0.3, b0=0.3)
    gr(t) = compile_runtime(BeamLine("R", b(); ref_tilt=t))(u...)[4]
    er(t) = compile_runtime(SBendSpec(L=1.0, h=0.3, b0=0.3, ref_tilt=t))(u...)[4]
    @test compile_runtime(BeamLine("R", b(); ref_tilt=ForwardDiff.Dual(0.0, 1.0))) isa
          RefTilted{<:Octopus.CompositeLine,<:ForwardDiff.Dual}
    @test abs(ForwardDiff.derivative(gr, 0.0) - ForwardDiff.derivative(er, 0.0)) < 1.0e-12
    @test ForwardDiff.derivative(er, 0.0) != 0
    # The precision rule is unchanged: a girder of Float32 members wraps in
    # Float32 (the Float64 floor of a Float64 offset yields to the declared
    # precision, as the precision-policy testset pins) and a Float64 girder
    # stays Float64.
    @test compile_runtime(BeamLine("G32", DriftSpec{Float32}(L=0.5), QuadrupoleSpec{Float32}(L=0.4, k1=1.7, nst=2);
                                   x_offset=1.0e-4)) isa MisalignedElement{<:Octopus.CompositeLine,Float32}
    @test compile_runtime(BeamLine("G64", q(); x_offset=1.0e-4)) isa MisalignedElement{<:Octopus.CompositeLine,Float64}
end
@testset "The Linear6D symplecticity validator accepts every numeric type it advertises" begin
    # 2026-08-05_b audit, U9-3. `_linear6d_symplectic_error` ordered on `T`
    # rather than `real(T)`: `typemax`, `max`, `>` and `<=` are all undefined
    # for Complex, so a Linear6D with complex entries died with
    # `MethodError: isless(::ComplexF64, ::Float64)` -- in the one function
    # whose widening to `T<:Number` exists to admit exactly that type. Complex
    # entries are complex-step differentiation, which is the recurring class
    # AGENTS.md names and which this session hit again in longitudinal.jl.
    #
    # Everything that should be real already was (`abs(value - target)` and
    # `abs(positive) + abs(negative)` return reals even for Complex); only the
    # ordered thresholds and the magnitude accumulators were wrongly typed.
    ident = ntuple(k -> ((k - 1) ÷ 6 == (k - 1) % 6 ? 1.0 : 0.0), 36)
    for build in (identity,
                  t -> ntuple(k -> complex(t[k], 0.0), 36),
                  t -> ntuple(k -> Float32(t[k]), 36),
                  t -> ntuple(k -> big(t[k]), 36))
        e = Octopus._linear6d_symplectic_error(build(ident))
        @test e.ratio == 0                      # the identity IS symplectic
        @test e.residual isa Real               # never Complex
        @test e.ratio isa Real
    end

    # It must still REJECT, and the complex path must agree with the real one
    # exactly -- a validator that accepts everything is the failure this guards.
    bad = ntuple(k -> k == 1 ? 1.0 + 1.0e-12 : ident[k], 36)
    real_ratio = Octopus._linear6d_symplectic_error(bad).ratio
    cplx_ratio = Octopus._linear6d_symplectic_error(
        ntuple(k -> complex(bad[k], 0.0), 36)).ratio
    @test real_ratio > 1                        # rejected
    @test cplx_ratio == real_ratio              # same answer, either arithmetic

    # And the public path the widening exists for must compile.
    @test compile_runtime(Linear6DSpec{ComplexF64}(
        beta1=(3.1, 2.2, 40.0), dmu=(0.7 + 0im, 1.3, 0.02))) !== nothing
end
@testset "The near-round Gauss-Legendre reference has not drifted from its twin" begin
    # 2026-08-05_b audit, U23-13. The 96-point Gauss-Legendre reference is the
    # independent standard the whole near-round validation rests on, and it
    # exists as TWO verbatim hand copies: `_transition_gauss_legendre` +
    # `_transition_reference` in validation/near_round_gaussian_transition.jl,
    # and the inline Golub-Welsch decomposition plus `transition_reference` in
    # this file. Character-for-character the same algorithm, with no shared
    # source and nothing tying them together -- "do not hand-copy knowledge",
    # and a correction to one would not reach the other.
    #
    # Both copies stay: an independent re-derivation is what makes the script a
    # validation of the suite's tolerances rather than a restatement of them.
    # What was missing is this: the script's OWN definitions are loaded here (a
    # slice of the file, so its sweep does not run) and the two are required to
    # agree.
    script = joinpath(pkgdir(Octopus), "validation", "near_round_gaussian_transition.jl")
    lines = readlines(script)
    first_line = findfirst(l -> startswith(l, "function _transition_gauss_legendre"), lines)
    last_line = findfirst(l -> startswith(l, "function _transition_value"), lines)
    @test first_line !== nothing && last_line !== nothing && last_line > first_line
    probe = Module(:NearRoundReferenceProbe)
    Core.eval(probe, :(using LinearAlgebra))
    Core.eval(probe, Meta.parseall(join(lines[first_line:(last_line - 1)], "\n")))

    worst = 0.0
    for (s1, s2) in ((1.0e-4, 1.0e-4), (1.0e-4, 0.9e-4), (2.0e-4, 1.0e-4)),
        (x, y) in ((1.0e-5, 2.0e-5), (-3.0e-5, 1.0e-5), (0.0, 4.0e-5))
        mine = transition_reference(s1, s2, x, y)
        theirs = Base.invokelatest(probe._transition_reference, s1, s2, x, y)
        worst = max(worst, maximum(abs.(collect(mine) .- collect(theirs)) ./
                                   max.(abs.(collect(mine)), abs.(collect(theirs)), 1.0e-300)))
    end
    # Same algorithm in the same arithmetic: they must agree to round-off, not
    # merely to a physics tolerance -- stated as a RELATIVE bound. The former
    # `worst <= 1e-18` was bitwise in disguise: the compared values run 3.3e2
    # to 1.1e8, where one ulp is 5.7e-14 to 1.5e-8 (2026-10-18 audit
    # F-216/U34-5), so a legitimate re-summation of either copy would have
    # failed it; the precedent defect (a 1e-9 relative CODATA drift) sits five
    # orders above this bound. Measured 0 here.
    @testset let worst_relative = worst
        @test worst <= 1.0e-14
    end
end
@testset "The elliptical strong-beam kick differentiates" begin
    # 2026-08-05 audit open-queue U7-1: the η≠0 Bassetti-Erskine kick threw
    # under ForwardDiff — the near-round precision calibration rejected dual
    # number types outright, and the exact CPU Faddeeva route had no dual
    # method. The OctopusForwardDiffExt rules (shared verbatim with script
    # mode) supply the holomorphic Faddeeva derivative w′(z) = −2zw(z) + 2i/√π
    # and the calibration pass-through. Correctness is pinned by the
    # symplecticity of the dual-computed Jacobian, which needs every entry
    # jointly right (central-difference cross-check at build: 6.8e-5, the FD
    # floor); pre-fix this testset errors instead of failing a tolerance.
    el = compile_runtime(GaussianStrongBeamSpec{Float64}(kbb=1.0e-4, beta=(1.0, 1.0),
                                                         sigma=(106.0e-6, 9.5e-6), ns=1))
    u0 = [0.8e-4, 1.0e-5, 0.4e-4, -2.0e-5, 1.0e-3, 1.0e-4]
    J = ForwardDiff.jacobian(u -> collect(el(u...)), u0)
    S6 = zeros(6, 6)
    for (q, p) in ((1, 2), (3, 4), (5, 6))
        S6[q, p] = 1.0
        S6[p, q] = -1.0
    end
    @test maximum(abs, J' * S6 * J - S6) < 1.0e-10
end
@testset "Wrapped stochastic elements keep their context, shared streams warn, unbound apertures cannot corrupt" begin
    # 2026-08-05 audit F13/F14/F15. F13: MisalignedElement/RefTilted/
    # CompositeLine defined no context-aware call, so the generic
    # AbstractTrackOp fallback dropped ctx and a wrapped LumpedRad fell back
    # to its stateful contextless RNG — measured |dx| = 1.4e-4 between two
    # identical executions. F14: LumpedRadSpec auto-assigns one rng_id per
    # spec OBJECT, so placing one spec twice draws identical noise at both
    # placements (two kicks measured exactly 2x one; variance 4x not 2x) —
    # now warned at task construction. F15: a loss_record bump with an
    # unbound element_id=0 was a silent @inbounds out-of-bounds write.
    rad = LumpedRadSpec(
        damping_turns=(20.0, 25.0, 30.0),
        beta=(0.7, 0.9, 1.1),
        alpha=(0.2, -0.1, 0.05),
        emit=(1.2e-3, 0.8e-3, 2.0e-3) .^ 2 ./ (0.7, 0.9, 1.1),
        rng_id=0x77,
        x_offset=1.0e-4)
    mk() = Phase6DRep([1.0e-3], [1.0e-4], [-0.5e-3], [2.0e-4], [1.0e-3], [1.0e-4])
    run_once() = begin
        set_global_rng!(seed=99, method=:philox)
        rep = mk()
        execute!(TrackingTask((rad,)), rep; turns=3)
        collect(coordinate_arrays(rep)[1])
    end
    @test compile_runtime(rad) isa Octopus.MisalignedElement
    @test run_once() == run_once()          # F13: bit-repeatable through the wrapper

    plain = LumpedRadSpec(damping_turns=(20.0, 25.0, 30.0), beta=(0.7, 0.9, 1.1),
                          alpha=(0.2, -0.1, 0.05), emit=(1.2e-3, 0.8e-3, 2.0e-3) .^ 2 ./ (0.7, 0.9, 1.1),
                          rng_id=0x78)
    @test_logs (:warn, r"share an rng_id") match_mode = :any TrackingTask(
        (plain, DriftSpec(L=1.0), plain))   # F14: duplicate placement warns
    @test_logs TrackingTask((plain, DriftSpec(L=1.0)))  # single placement silent
    # F14 through a placement OVERRIDE: two distinct specs (distinct auto ids,
    # silent) whose two placements are given one `rng_id` by override warn,
    # because the collector reads the spec the placement compiles
    # (`_effective_spec`; 2026-10-13 neighbour audit, U1-2, the sibling of the
    # turn-modulation case: every `LineEntry` collector read the raw spec).
    rad_a = LumpedRadSpec(damping_turns=(20.0, 25.0, 30.0), beta=(0.7, 0.9, 1.1),
                          alpha=(0.2, -0.1, 0.05), emit=(1.2e-3, 0.8e-3, 2.0e-3) .^ 2 ./ (0.7, 0.9, 1.1))
    rad_b = LumpedRadSpec(damping_turns=(20.0, 25.0, 30.0), beta=(0.7, 0.9, 1.1),
                          alpha=(0.2, -0.1, 0.05), emit=(1.2e-3, 0.8e-3, 2.0e-3) .^ 2 ./ (0.7, 0.9, 1.1))
    @test_logs TrackingTask((rad_a, DriftSpec(L=1.0), rad_b))
    shared_rad = BeamLine("R", rad_a, DriftSpec(L=1.0), rad_b)
    for i in (1, 3)
        line_entries(shared_rad)[i].rng_id = 0x79
    end
    @test Octopus._collect_radiation_ids!(UInt64[], Octopus._element_tuple(shared_rad)) == [0x79, 0x79]
    @test_logs (:warn, r"share an rng_id") match_mode = :any TrackingTask(shared_rad)
    @test_logs (:warn, r"share an rng_id") match_mode = :any TrackingTask((shared_rad,))

    # F15: an unbound (element_id=0) recording aperture kills the particle but
    # leaves counts untouched and the loss unattributed — defined behavior,
    # where the unguarded write was memory corruption.
    counts = zeros(Int32, 1)
    Octopus._aperture_bump!(counts, 0)
    Octopus._aperture_bump!(counts, 2)
    Octopus._aperture_bump!(counts, 1)
    @test counts == Int32[1]
end
@testset "A task re-run on the other backend reallocates its loss record" begin
    # Audit part 7, T2: the `fits` test compared shape only, against its own
    # docstring's "shape or backend" -- a CPU-built record handed to a CUDA
    # kernel is a KernelError, and a device record handed to the CPU bump is a
    # MethodError.
    if CUDA_TESTS_ACTIVE
        line = (DriftSpec(L=1.0), ApertureSpec(x_limit=2.0e-3, name="C"),
                DriftSpec(L=0.5))
        mk() = Phase6DRep([1.0e-3, 5.0e-3, 0.0, 0.0], zeros(4),
                          [0.0, 0.0, 1.0e-4, 0.0], zeros(4), zeros(4), zeros(4))
        task = TrackingTask(line)
        allow_lost_particles(; enabled=true) do
            execute!(task, mk(); turns=1)
            @test loss_counts(loss_record(task)) == [1]
            device = Phase6DRep((Octopus.CUDA.CuArray(a)
                                 for a in coordinate_arrays(mk()))...)
            execute!(task, device; turns=1)
            @test loss_record(task).counts isa Octopus.CUDA.CuArray
            @test loss_counts(loss_record(task)) == [1]
            execute!(task, mk(); turns=1)      # and back
            @test loss_record(task).counts isa Array
            @test loss_counts(loss_record(task)) == [1]
        end
    else
        @test_skip "CUDA device not available"
    end
end
@testset "PTC consistency" begin
    # Compares LatticeMagnet against a committed PTC reference table generated
    # by validation/generate_ptc_reference.jl. Skips cleanly when the table is
    # absent; MAD-X is never needed at test time.
    result = validate(PTCConsistencyContract())
    # The reference table IS committed (validation/reference/ptc_madx_*.tsv), so
    # `:skipped` here does not mean "no MAD-X available" -- it means the table
    # went missing, and the tolerant `status in (:passed, :skipped)` that used to
    # stand here would have turned 36 cross-code comparisons into a silent pass.
    # Same class as U18-3's CUDA assertions; asserted against the file so the
    # failure names its own cause (2026-08-05_b audit, U18-3).
    @test Octopus._ptc_reference_path(PTCConsistencyContract()) !== nothing
    @test result.status === :passed
    if result.status === :passed
        @test result.metrics[:cases] >= 36
        @test haskey(result.metrics, :madx_version)
        # Fringe and pole-face cases. These are what pin the PTC behaviours a
        # source comparison turned up: the MAD8 quadrupole-in-wedge kick
        # (cfbend_edge), the HIGHEST_FRINGE=2 cap (multipole_fringe), the
        # NMUL<=1 skip (sbend_fringe) and the BN(1) drop (cfbend_fringe).
        for k in (:dev_quadrupole_fringe, :dev_multipole_fringe, :dev_sbend_fringe,
                  :dev_cfbend_fringe, :dev_sbend_edge, :dev_cfbend_edge, :dev_sbend_fint,
                  :dev_quad_mis_dx, :dev_quad_mis_dy, :dev_quad_mis_ds,
                  :dev_quad_mis_dtheta, :dev_quad_mis_dphi, :dev_quad_mis_dpsi,
                  :dev_sext_mis_dx, :dev_quad_mis_all,
                  :dev_cfbend_mis_dx, :dev_cfbend_mis_all,
                  :dev_rbend, :dev_rbend_k1, :dev_thin_multipole,
                  :dev_thin_multipole_skew,
                  # ref_tilt: the design-orbit roll MAD-X spells `tilt` on the
                  # bend itself. The last two carry a roll AND a misalignment,
                  # which is the only way the frame the error is quoted in
                  # becomes observable -- with the wrong choice they land at
                  # 2.0e-4 and 3.5e-4 rather than here.
                  :dev_sbend_reftilt, :dev_sbend_reftilt_vertical,
                  :dev_cfbend_reftilt, :dev_cfbend_reftilt_mis_dx,
                  :dev_cfbend_reftilt_mis_all,
                  # The same through RBEND, which reaches the sector map via
                  # the angle/2 face conversion the roll has to survive.
                  :dev_rbend_reftilt, :dev_rbend_reftilt_vertical,
                  :dev_rbend_k1_reftilt_mis_all,
                  # A spread of roll angles: negative, cos = sin, cos < 0, the
                  # full flip, and the near-identity regime. Our map has no
                  # quadrant logic, so these mostly pin that MAD-X has none
                  # either -- it neither normalises nor special-cases `tilt`.
                  :dev_sbend_reftilt_neg, :dev_cfbend_reftilt_quarter,
                  :dev_sbend_reftilt_obtuse, :dev_sbend_reftilt_pi,
                  :dev_sbend_reftilt_small,
                  # The ordering case at a NEGATIVE roll: a sign slip in the
                  # R_z(-psi) conjugation survives every positive-angle case.
                  :dev_cfbend_reftilt_neg_mis_all)
            @test result.metrics[k] < 1.0e-11
        end
        # Straight elements should agree to MAD-X's printed precision. The bend
        # is looser and deliberately so -- see the contract docstring.
        # Every element type, including combined-function bends, agrees with
        # PTC to MAD-X's printed precision.
        @test result.metrics[:max_deviation] < 1.0e-11
        for k in (:dev_drift, :dev_quadrupole_m2_n1, :dev_quadrupole_m4_n3,
                  :dev_sextupole_m4_n2, :dev_octupole_m2_n4,
                  :dev_sbend_m2_n4, :dev_cfbend_m2_n4, :dev_cfbend_m4_n2,
                  :dev_multipole_m2_n4, :dev_multipole_m4_n2)
            @test result.metrics[k] < 1.0e-11
        end
    end
end
if _lane_gate("Lattice cells track and stay symplectic")
@testset "Lattice cells track and stay symplectic" begin
    S6 = kron(Matrix{Float64}(I, 3, 3), [0.0 1.0; -1.0 0.0])
    track(cell, u) = foldl((c, e) -> e(c...), cell; init=u)
    # The tuple-of-runtime-maps route of `one_turn_matrix` folds a cell in
    # this same order (stage 1 of the Twiss analysis). The former closure
    # stays as an INDEPENDENT WITNESS of the fold and of the complex-step
    # arithmetic: the helper must match it bit for bit on every cell below.
    function jac_witness(cell, u0)
        J = zeros(6, 6)
        for j in 1:6
            u = ComplexF64[u0...]
            u[j] += 1e-30im
            J[:, j] = imag.(collect(track(cell, Tuple(u)))) ./ 1e-30
        end
        return J
    end
    jac(cell, u0) = one_turn_matrix(cell; point=u0).matrix
    q(k, L=0.3) = compile_runtime(QuadrupoleSpec(L=L, kn=(0.0, k), nst=4, integrator_order=4))
    d(L) = compile_runtime(DriftSpec(L=L))
    b(L, ang) = compile_runtime(SBendSpec(L=L, h=ang / L, b0=ang / L, nst=4, integrator_order=4))
    sx(k2) = compile_runtime(SextupoleSpec(L=0.2, kn=(0.0, 0.0, k2), nst=4, integrator_order=4))

    fodo = (q(1.6), d(1.2), q(-1.6), d(1.2))
    dba = (q(-1.1, 0.25), d(0.6), b(1.0, 0.20), d(0.6), q(1.5, 0.35),
           d(0.6), b(1.0, 0.20), d(0.6), q(-1.1, 0.25))
    tba = (q(-1.0, 0.25), d(0.5), b(0.9, 0.14), d(0.5), q(0.9), d(0.5), b(0.9, 0.14),
           d(0.5), q(0.9), d(0.5), b(0.9, 0.14), d(0.5), q(-1.0, 0.25))

    u0 = (1.0e-4, 2.0e-5, -0.8e-4, -1.5e-5, 0.0, 0.0)
    for (name, cell) in (("FODO", fodo), ("DBA", dba), ("TBA", tba),
                         ("FODO+sext", (fodo..., sx(8.0))),
                         ("DBA+sext", (dba..., sx(8.0))),
                         ("TBA+sext", (tba..., sx(8.0))))
        J = jac(cell, u0)
        @test J == jac_witness(cell, u0)
        @test maximum(abs, J' * S6 * J - S6) < 1.0e-12
        # Linearly stable in both planes, i.e. a usable cell rather than an
        # arbitrary sequence of elements.
        @test abs(J[1, 1] + J[2, 2]) < 2
        @test abs(J[3, 3] + J[4, 4]) < 2
        # Bounded over many turns.
        u = u0
        for _ in 1:200
            u = track(cell, u)
        end
        @test all(isfinite, u)
        @test maximum(abs, collect(u)[1:4]) < 1.0e-2
    end

    # Composed lines must be backend-consistent, not just single elements: to the stated
    # tolerance (the contract's status) and, on CUDA, within the line's declared
    # cross-backend rounding class, which the contract judges at the class's point -- 2 turns
    # of a 3-turn class on the contract's default particle count, a measured one
    # (`_cross_backend_measured_particles`) -- and which a NOT JUDGED would leave the status
    # standing (plan step 6, the review's lead S1-1: until then this read the status alone,
    # at 512 particles, a count no class was measured at).
    for (name, cell) in (("FODO", fodo), ("DBA+sext", (dba..., sx(8.0))))
        r = validate(ElementTrackingBackendConsistencyContract(;
            line=cell, turns=2,
            backend_a=CPUThreadsBackend, backend_b=CPUThreadsBackend,
            atol=1.0e-12, rtol=1.0e-12))
        @test passed(r)
        gpu = validate(ElementTrackingBackendConsistencyContract(;
            line=cell, turns=2,
            backend_a=CPUThreadsBackend, backend_b=CUDABackend,
            atol=1.0e-10, rtol=1.0e-10))
        # `:skipped` is only legitimate WITHOUT a GPU. Asserted as
        # `status in (:passed, :skipped)` this check counted a vacuous skip as an
        # ordinary pass, and the test summary was byte-for-byte identical on a
        # GPU-less host and a real GPU run -- the F20 class in its subtler form
        # (2026-08-05_b audit, U18-3); the `||` form that replaced it still
        # recorded the unrun leg as a Pass (2026-10-18 audit F-218/U35-4).
        if CUDA_TESTS_ACTIVE
            @test gpu.status === :passed
            @testset let cell = name, note = get(gpu.metrics, :rounding_class_note, "")
                @test gpu.metrics[:rounding_class_judged] === true
            end
        else
            @test gpu.status === :skipped
            @test_skip "CUDA device not available: the CPU/CUDA cell consistency contract did not run"
        end
    end

    # A counter-RNG element must COMPILE in the fused CUDA kernel. Every
    # stochastic draw funnels through octopus_uint64, whose unknown-method
    # throw as first written (2026-08-05 hygiene sweep, U15-4) interpolated
    # the code into the message — a heap string, invalid device IR — so any
    # line containing a stochastic element failed cuda_track_kernel!
    # compilation outright, and nothing here tracked one to notice. Caught by
    # the U21-5 validation-line extension; the message is static now, and
    # this pins the whole class: compile, run, and agree with the CPU.
    lumped = LumpedRadSpec{Float64}(;
        damping_turns=(4000.0, 4000.0, 2000.0), beta=(0.8, 0.072, 90.0),
        alpha=(0.0, 0.0, 0.0), emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.0), rng_id=103)
    # Within the element's declared rounding class too, judged at its point (the contract's
    # default particle count, 2 of 3 turns; 256 particles until plan step 6, a count no
    # class was measured at, and the status alone: the review's lead S1-1).
    stochastic_gpu = validate(ElementTrackingBackendConsistencyContract(;
        line=(lumped,), turns=2,
        backend_a=CPUThreadsBackend, backend_b=CUDABackend,
        atol=1.0e-10, rtol=1.0e-10))
    # `:skipped` is only legitimate WITHOUT a GPU. Asserted as
    # `status in (:passed, :skipped)` this check counted a vacuous skip as an
    # ordinary pass, and the test summary was byte-for-byte identical on a
    # GPU-less host and a real GPU run -- the F20 class in its subtler form
    # (2026-08-05_b audit, U18-3); the `||` form that replaced it still
    # recorded the unrun leg as a Pass (2026-10-18 audit F-218/U35-4).
    if CUDA_TESTS_ACTIVE
        @test stochastic_gpu.status === :passed
        @testset let note = get(stochastic_gpu.metrics, :rounding_class_note, "")
            @test stochastic_gpu.metrics[:rounding_class_judged] === true
        end
    else
        @test stochastic_gpu.status === :skipped
        @test_skip "CUDA device not available: the stochastic-element CPU/CUDA consistency contract did not run"
    end
end
end # _lane_gate("Lattice cells track and stay symplectic")
@testset "Phase-space and element boundary validation" begin
    @test_throws ArgumentError Phase6DRep(
        zeros(2), zeros(1), zeros(2), zeros(2), zeros(2), zeros(2),
    )
    empty_rep = Phase6DRep(ntuple(_ -> Float64[], 6)...)
    @test length(empty_rep) == 0
    @test_throws ArgumentError Beam(0, CPUThreadsBackend)
    @test_throws ArgumentError longitudinal_slices(
        empty_rep, LongitudinalSlicing(method=:equal_count),
    )

    @test_throws ArgumentError ThinCrabCavity{1}(0.0)
    @test_throws ArgumentError ThinCrabCavitySpec{1}(Inf)
    @test_throws ArgumentError ThinCrabCavitySpec{1}(NaN)
end
@testset "The non-finite reporter does not assert what its own scan disproved" begin
    # `_nonfinite_coordinate_error` is called when a caller detects a non-finite
    # DERIVED quantity, and then scans the raw coordinates to name the culprit.
    # When the scan finds nothing it used to report
    #     "0 of N macroparticles have a non-finite coordinate; first at index 0 with ."
    # -- an error asserting a fact it had just disproved, with an empty detail and
    # a nonsense index, sending the reader to the particle array when the fault is
    # upstream of it.
    #
    # Reachable on BOTH backends, for two different reasons: a drifted position
    # `x + px*s` can overflow to +-Inf from finite `x` and `px` when the drift is
    # large; and on the CUDA fused wavefront route the flag is raised by a slice
    # MOMENT whose beam need not be the beam scanned, because the kick crosses
    # beams.
    finite = (x=[1.0, 2.0, 3.0], px=[0.0, 0.0, 0.0])
    err = try
        Octopus._nonfinite_coordinate_error(:beam2, finite; context="probe")
        nothing
    catch e
        e
    end
    @test err isa ArgumentError
    # it must NOT claim a count it did not find, nor point at index 0
    @test !occursin("0 of 3 macroparticles", err.msg)
    @test !occursin("index 0", err.msg)
    # it must say what it actually knows: coordinates clean, fault is derived
    @test occursin("are\nfinite", err.msg) || occursin("are finite", err.msg)
    @test occursin("DERIVED", err.msg)
    @test occursin("non-finite", err.msg)          # the shared marker other tests match on

    # the genuine case still reports precisely
    poisoned = (x=[1.0, NaN, 3.0], px=[0.0, 0.0, 0.0])
    err2 = try
        Octopus._nonfinite_coordinate_error(:beam1, poisoned)
        nothing
    catch e
        e
    end
    @test err2 isa ArgumentError
    @test occursin("1 of 3 macroparticles", err2.msg)
    @test occursin("index 2", err2.msg)
end
wide_aperture() = compile_runtime(ApertureSpec(x_limit=1.0, y_limit=1.0, name="WIDE"))
@testset "Aperture kills what is outside and nothing else" begin
    a = compile_runtime(ApertureSpec(shape=:rectangle, x_limit=1.0e-3, y_limit=2.0e-3,
                                     name="COLL"))
    @test a isa Aperture
    @test isbits(a)                       # must compile for the GPU
    @test tracking_method(ApertureSpec()) isa NonSymplectic6DMap

    # Inside passes through bit-unchanged; outside becomes NaN in all six.
    @test a(5.0e-4, 1.0, 1.0e-3, 2.0, 3.0, 4.0) === (5.0e-4, 1.0, 1.0e-3, 2.0, 3.0, 4.0)
    @test all(isnan, a(2.0e-3, 1.0, 0.0, 2.0, 3.0, 4.0))

    # A particle that arrives already dead is NOT re-killed and NOT attributed
    # here: `was_alive` is false, so this is not the transition. Tested through
    # a non-transverse coordinate too, since that is the case a two-coordinate
    # test would get wrong.
    @test a(NaN, 1.0, 0.0, 2.0, 3.0, 4.0)[2] === 1.0
    @test a(0.0, NaN, 0.0, 2.0, 3.0, 4.0)[1] === 0.0
    @test a(0.0, 1.0, 0.0, 2.0, 3.0, Inf)[1] === 0.0

    # Killing is idempotent: applying the aperture again changes nothing.
    once = a(2.0e-3, 1.0, 0.0, 2.0, 3.0, 4.0)
    @test all(isnan, a(once...))

    # Shapes. The rectellipse is the intersection, so a point inside the
    # rectangle but outside the ellipse is rejected.
    rect = compile_runtime(ApertureSpec(shape=:rectangle, x_limit=1.0e-3, y_limit=1.0e-3))
    ell = compile_runtime(ApertureSpec(shape=:ellipse, x_limit=1.0e-3, y_limit=1.0e-3))
    rel = compile_runtime(ApertureSpec(shape=:rectellipse, x_limit=1.0e-3, y_limit=1.0e-3))
    corner = (0.9e-3, 0.0, 0.9e-3, 0.0, 0.0, 0.0)   # in the rectangle, outside the circle
    @test !isnan(rect(corner...)[1])
    @test isnan(ell(corner...)[1])
    @test isnan(rel(corner...)[1])

    # A predicate reproduces an analytic shape exactly, and stays isbits.
    pred = compile_runtime(ApertureSpec(
        alive=(x, px, y, py, z, pz) -> (x / 1.0e-3)^2 + (y / 1.0e-3)^2 <= 1.0))
    @test isbits(pred)
    for (px_, py_) in ((0.5e-3, 0.5e-3), (0.9e-3, 0.9e-3), (0.0, 1.5e-3))
        probe = (px_, 0.0, py_, 0.0, 0.0, 0.0)
        @test isnan(pred(probe...)[1]) == isnan(ell(probe...)[1])
    end
    # A predicate can depend on coordinates a transverse shape cannot see.
    zcol = compile_runtime(ApertureSpec(alive=(x, px, y, py, z, pz) -> abs(z) < 0.1))
    @test !isnan(zcol(0.0, 0.0, 0.0, 0.0, 0.05, 0.0)[1])
    @test isnan(zcol(0.0, 0.0, 0.0, 0.0, 0.5, 0.0)[1])

    # Offsets move the acceptance with the magnet body.
    off = compile_runtime(ApertureSpec(shape=:rectangle, x_limit=1.0e-3, y_limit=1.0e-3,
                                       dx=5.0e-3))
    @test isnan(off(0.0, 0.0, 0.0, 0.0, 0.0, 0.0)[1])
    @test !isnan(off(5.0e-3, 0.0, 0.0, 0.0, 0.0, 0.0)[1])

    @test_throws ArgumentError ApertureSpec(shape=:hexagon, x_limit=1.0, y_limit=1.0) |> compile_runtime
    @test_throws ArgumentError ApertureSpec(x_limit=-1.0, y_limit=1.0) |> compile_runtime
end
@testset "An aperture that kills nothing changes nothing" begin
    # The load-bearing guarantee: inserting apertures must not perturb any other
    # physics. Bit-identical, not merely close.
    line = (compile_runtime(DriftSpec(L=0.5)),
            compile_runtime(ThinQuadrupoleSpec(k1l=0.05)))
    b1 = aperture_beam(2000)
    track!(b1.rep, line, 10; policy=CPUThreadsExecutionPolicy())
    b2 = aperture_beam(2000)
    track!(b2.rep, (line[1], wide_aperture(), line[2], wide_aperture()), 10;
           policy=CPUThreadsExecutionPolicy())
    @test coords_identical(b1.rep, b2.rep)
    @test count_dead(b2.rep) == 0

    # Weak-strong: coordinates and the luminosity diagnostic both unchanged.
    mkws() = compile_runtime(GaussianStrongBeamSpec(kbb=1.0e-3, sigma=(1.0e-3, 1.0e-3),
                                                    klum=1.0, beta=(0.5, 0.5), ns=1))
    ws1 = mkws(); w1 = aperture_beam(2000; seed=11)
    track!(w1.rep, (ws1,), 5; policy=CPUThreadsExecutionPolicy())
    ws2 = mkws(); w2 = aperture_beam(2000; seed=11)
    track!(w2.rep, (wide_aperture(), ws2, wide_aperture()), 5;
           policy=CPUThreadsExecutionPolicy())
    @test coords_identical(w1.rep, w2.rep)
    @test ws1.last_luminosity === ws2.last_luminosity

    # Strong-strong: every solver, luminosity and both beams unchanged.
    sl = LongitudinalSlicing(nslices=3, method=:equal_count)
    solvers = (
        PICPoissonSolver(kbb1=1.0e-4, kbb2=1.0e-4, luminosity_scale=1.0,
                         grid=(32, 32), green_cache=false, slicing=sl),
        GaussianPoissonSolver(kbb1=1.0e-4, kbb2=1.0e-4, luminosity_scale=1.0, slicing=sl),
        SpectralPoissonSolver(kbb1=1.0e-4, kbb2=1.0e-4, luminosity_scale=1.0,
                              grid=(32, 32), slicing=sl),
        GaussianPICPoissonSolver(kbb1=1.0e-4, kbb2=1.0e-4, luminosity_scale=1.0,
                                 grid=(32, 32), green_cache=false, slicing=sl),
    )
    # Every concrete solver is in the list (2026-10-18 audit F-219/U36-3).
    @test Set(nameof.(typeof.(solvers))) == Set(nameof.(Octopus._concrete_octopus_subtypes(Octopus.AbstractPoissonSolver)))
    for solver in solvers
        x1, y1 = aperture_beam(2000; seed=11), aperture_beam(2000; seed=11)
        plain = collide!(solver, x1, y1, CPUThreadsBackend)
        x2, y2 = aperture_beam(2000; seed=11), aperture_beam(2000; seed=11)
        track!(x2.rep, (wide_aperture(),), 1; policy=CPUThreadsExecutionPolicy())
        track!(y2.rep, (wide_aperture(),), 1; policy=CPUThreadsExecutionPolicy())
        with_aperture = collide!(solver, x2, y2, CPUThreadsBackend)
        @test plain === with_aperture
        @test coords_identical(x1.rep, x2.rep)
        @test coords_identical(y1.rep, y2.rep)
    end
end
@testset "Aperture loss record, counter and output" begin
    n = 500
    beam = aperture_beam(n)
    record = LossRecord(["COLL_A", "COLL_B"], n, beam.rep)
    line = (compile_runtime(DriftSpec(L=0.5)),
            compile_runtime(ApertureSpec(shape=:rectangle, x_limit=2.0e-3, y_limit=1.0,
                                         name="COLL_A", element_id=1, loss_record=record)),
            compile_runtime(ThinQuadrupoleSpec(k1l=0.05)),
            compile_runtime(ApertureSpec(shape=:ellipse, x_limit=3.0e-3, y_limit=1.5e-3,
                                         name="COLL_B", element_id=2, loss_record=record)))

    # A recording aperture cannot run on the context-free path, and must say so
    # rather than produce a correct run with a silently empty log.
    @test Octopus._requires_tracking_context(line)
    @test_throws ArgumentError track!(beam.rep, line, 1,
                                      Octopus.ResolvedCPUExecutionPolicy(1))
    # ...and the requirement must be seen THROUGH the wrappers, which forward
    # ctx to their inner op (F13): before the 2026-08-14 recursion methods a
    # recording aperture inside a composite/misaligned/rolled wrap was
    # invisible to this refusal and a bare track! ran it silently degraded
    # (neighbour audit 2026-08-14 — the fix had landed without this pin).
    let ap = line[2]
        @test Octopus._requires_tracking_context(Octopus.CompositeLine((ap,)))
        @test Octopus._requires_tracking_context(Octopus.MisalignedElement(
            ap, ntuple(i -> Float64(i == 1 || i == 5 || i == 9), 9),
            (0.0, 0.0, 0.0), ntuple(i -> Float64(i == 1 || i == 5 || i == 9), 9),
            (0.0, 0.0, 0.0)))
        @test Octopus._requires_tracking_context(Octopus.RefTilted(ap, 1.0, 0.0))
        @test Octopus._requires_tracking_context(Octopus.TurnModulated(ap, Octopus.RFCavityNoise(nothing, nothing)))
    end

    track!(beam.rep, line, 5; policy=CPUThreadsExecutionPolicy())
    losses = loss_records(record)
    dead = count_dead(beam.rep)
    @test dead > 0
    # NOTE: `sum(loss_counts(record)) == dead` below is a CONCURRENCY assertion
    # as much as a bookkeeping one, and it only bites when this process has more
    # than one thread -- `_run_logical_workers` never spawns for a single
    # worker. It passed for months against a counter that lost 53% of its
    # increments at 8 workers. CI now runs `--threads=4` so that this line means
    # something; if you are running it by hand, use `julia -t` or it proves
    # nothing about the shared counter.
    @test Threads.nthreads(:default) > 1 skip = (Threads.nthreads(:default) == 1)
    # Exactly one record per dead particle: no double-logging across turns or
    # across the two apertures, and no loss missed.
    @test length(losses.particle_id) == dead
    @test length(unique(losses.particle_id)) == dead
    @test sum(loss_counts(record)) == dead
    # The counter agrees with the records aperture by aperture, not just in total.
    for id in 1:2
        @test count(==(id), losses.element_id) == loss_counts(record)[id]
    end
    # Coordinates are the pre-kill ones. Recording after the kill would store NaN
    # and lose exactly the information the log exists for.
    @test all(isfinite, losses.x) && all(isfinite, losses.pz)
    @test all(0 .<= losses.turn .< 5)

    # Output carries only the losses, and names them.
    path = tempname() * ".h5"
    written = write_loss_record(path, record; s=[12.5, 47.0])
    @test written == dead
    @test written < n
    back = read_loss_record(path)
    @test back.particle_id == losses.particle_id
    @test back.turn == losses.turn && back.element_id == losses.element_id
    @test all(back[k] == losses[k] for k in (:x, :px, :y, :py, :z, :pz))
    @test back.aperture_names == ["COLL_A", "COLL_B"]
    @test back.aperture_counts == Int64.(loss_counts(record))
    @test back.aperture_s == [12.5, 47.0]

    # No log requested: counters only, no per-particle allocation, no file.
    counters = LossRecord(["A"], n, beam.rep; log=false)
    @test counters.slots === nothing
    @test_throws ArgumentError loss_records(counters)
end
@testset "Aperture reconciliation exposes unattributed deaths" begin
    n = 500
    beam = aperture_beam(n)
    # Kill three by hand before tracking: numerical deaths no aperture can claim.
    # Two of them die in coordinates the aperture does not even read.
    hand_killed = (3, 9, 17)
    beam.rep.x[3] = NaN; beam.rep.pz[9] = NaN; beam.rep.py[17] = NaN
    record = LossRecord(["COLL_A"], n, beam.rep)
    line = (compile_runtime(DriftSpec(L=0.5)),
            compile_runtime(ApertureSpec(shape=:rectangle, x_limit=2.0e-3, y_limit=1.0,
                                         name="COLL_A", element_id=1, loss_record=record)))
    track!(beam.rep, line, 5; policy=CPUThreadsExecutionPolicy())

    summary = loss_summary(beam, record)
    @test summary.particles == n
    @test summary.live + summary.dead == n
    @test summary.dead == summary.logged + summary.unattributed
    # The gap is the diagnostic: exactly the three that no aperture stopped.
    @test summary.unattributed == length(hand_killed)
    # And they are absent from the log, because the aperture did not lose them.
    losses = loss_records(record)
    @test !any(in(losses.particle_id), hand_killed)
end
@testset "The straight drift's radicand is the source's fusion on both backends (fix batch 3b)" begin
    # 2026-10-22: gate b3b2 of the comprehensive-audit fix batch 3 found the
    # straight drift at L = 0.5 parted by one ulp between CPU and CUDA in x for
    # 52 of 478 recorded losses ("Aperture losses are identical on CPU and
    # CUDA", below): the device had begun to contract `(1 + pz)^2` into the
    # radicand's first subtraction once the F-167 guard changed the kernel
    # around it (1165 of 20000 x in the one-drift kernel; 0 before the guard;
    # a standalone kernel of the plain shape contracts it on either tree).
    # `_ps_radicand` spells the radicand `fma(1 + pz, 1 + pz, -pt2)` with
    # `pt2 = _pt2_fused(px, py)`, so its roundings are the source's on both
    # sides, the rule `_pt2_fused` already followed. Host-side: the shape on
    # both IEEE types; the plain form on a complex-step coordinate; one drift
    # at L = 0.5 reproduced to the bit in x and y by the hand formula (red on
    # the unfixed tree, where the plain radicand parts them on a few percent
    # of particles); the guard still kills an over-momentum particle through
    # it. Device-side, CUDA permitting: one drift at L = 0.5 is bitwise across
    # backends in all six coordinates, the aperture-identity test's premise.
    rng = MersenneTwister(2026)
    for T in (Float64, Float32)
        px, py, pz = T(1e-3) .* randn(rng, T, 3)
        t = 1 + pz
        @test Octopus._ps_radicand(px, py, pz) === fma(t, t, -fma(px, px, py * py))
    end
    pxc, pyc, pzc = complex(1e-3, 1e-20), complex(-2e-3, 0.0), complex(5e-4, 0.0)
    @test Octopus._ps_radicand(pxc, pyc, pzc) == (1 + pzc)^2 - pxc * pxc - pyc * pyc
    @test isnan(Octopus._ps_or_dead(Octopus._ps_radicand(1.5, 0.0, 0.0)))
    n = 2000
    x0, px0, y0, py0, z0, pz0 = (1e-3 .* randn(rng, n) for _ in 1:6)
    rep = Phase6DRep(copy(x0), copy(px0), copy(y0), copy(py0), copy(z0), copy(pz0))
    track!(rep, (compile_runtime(DriftSpec(L=0.5)),), 1; policy=CPUThreadsExecutionPolicy())
    ps0 = [sqrt(fma(1 + pz0[i], 1 + pz0[i], -fma(px0[i], px0[i], py0[i] * py0[i]))) for i in 1:n]
    @test all(rep.x[i] === x0[i] + px0[i] / ps0[i] * 0.5 for i in 1:n)
    @test all(rep.y[i] === y0[i] + py0[i] / ps0[i] * 0.5 for i in 1:n)
    if Octopus._HAS_CUDA && Octopus.CUDA.functional()
        dev = Phase6DRep((Octopus.CUDA.CuArray(copy(a)) for a in (x0, px0, y0, py0, z0, pz0))...)
        track!(dev, (compile_runtime(DriftSpec(L=0.5)),), 1; policy=CUDAExecutionPolicy())
        @test coords_identical(dev, rep)
    else
        @test_skip "CUDA device not available"
    end
end
@testset "Curvature is resolved before tracking, not inside the kernel" begin
    u0 = (1.2e-3, 3.1e-4, -0.8e-3, -1.7e-4, 2.0e-3, 4.0e-3)
    # The frame decides by default, and the choice lands in the TYPE so no
    # curvature test survives into the tracking kernel.
    @test compile_runtime(DriftSpec(L=0.7)) isa
          Octopus.LatticeMagnet{<:Any,<:Any,<:Any,<:Any,<:Any,<:Any,<:Any,false}
    @test compile_runtime(DriftSpec(L=0.7, h=0.05)) isa
          Octopus.LatticeMagnet{<:Any,<:Any,<:Any,<:Any,<:Any,<:Any,<:Any,true}
    @test compile_runtime(SBendSpec(L=1.1, h=0.18, b0=0.18)) isa
          Octopus.LatticeMagnet{<:Any,<:Any,<:Any,<:Any,<:Any,<:Any,<:Any,true}

    # curved = true at h = 0 runs the curved closed form where the straight one
    # also applies. Both are exact here, so this validates the path rather than
    # an approximation -- and it must agree to roundoff.
    for spec in (DriftSpec(L=0.7), QuadrupoleSpec(L=0.4, k1=1.7, nst=4),
                 SextupoleSpec(L=0.25, k2=14.0, nst=4))
        straight = compile_runtime(spec)
        forced = compile_runtime(typeof(spec)(; spec.params..., curved=true))
        @test forced isa Octopus.LatticeMagnet{<:Any,<:Any,<:Any,<:Any,<:Any,<:Any,<:Any,true}
        @test collect(forced(u0...)) ≈ collect(straight(u0...)) atol=1e-15
    end

    # curved = false with h != 0 ignores the curvature and says so.
    # The warning's CONTENT, and one object (2026-08-05_b audit, U19-8). This
    # was two bare `@test_logs (:warn,)` calls, each compiling the spec again --
    # so any warning at all satisfied them (a deprecation, the unknown-parameter
    # warning added by U3-10), and the object whose map is checked below was not
    # the one whose warning was. The adjacent "Straight solenoids differentiate"
    # testset already does it the right way; that contrast is what makes this a
    # slip rather than a convention.
    ignored = (@test_logs (:warn, r"curved = false") match_mode = :any compile_runtime(
        DriftSpec(L=0.7, h=0.05, curved=false)))
    @test collect(ignored(u0...)) == collect(compile_runtime(DriftSpec(L=0.7))(u0...))

    # And a curved drift still equals the exact curved map it always did.
    @test collect(compile_runtime(DriftSpec(L=0.7, h=0.05))(u0...)) ==
          collect(Octopus._lattice_drift(0.05, 0.7, u0...))
end
@testset "Exact solenoid map" begin
    u0 = (1.2e-3, 3.1e-4, -0.8e-3, -1.7e-4, 2.0e-3, 4.0e-3)
    sol(ks, L) = compile_runtime(SolenoidSpec(L=L, ks=ks))

    @test isbits(sol(1.7, 1.3))          # must compile for the GPU

    # The requirement that forced an exact derivation instead of the paraxial
    # matrix: a switched-off solenoid must be the SAME drift the rest of the
    # lattice uses, to roundoff rather than to a tolerance.
    drift = collect(Octopus._lattice_drift(0.0, 1.3, u0...))
    @test collect(sol(0.0, 1.3)(u0...)) ≈ drift atol=1e-15
    @test collect(sol(1.0e-12, 1.3)(u0...)) ≈ drift atol=1e-14
    @test collect(sol(0.0, 1.3)(u0...)) ≈ collect(compile_runtime(DriftSpec(L=1.3))(u0...)) atol=1e-15

    # Zero length is the identity for any strength, stated as what it IS (2026-10-18
    # audit, D12/U48-9: a bitwise pin on one particle held for 44 % of random
    # particles at these amplitudes). The body at L = 0 multiplies by sin(0) = 0 and
    # cos(0) = 1 exactly (`_curv_sin(kappa/2, 0) = 0`), so x, y, z and pz come back
    # BIT FOR BIT; the momenta go through the two edges, fl(fl(p_x + k y) - k y):
    # two roundings at max(|p_x|, |P_x|), the same rounded product k y cancelling,
    # so |p_x' - p_x| <= eps(max(|p_x|, |P_x|)), the analytical bound, attained
    # (measured worst exactly 1.0 over 30 000 random particles at three amplitude
    # regimes; bitwise for 67 % at |p| ~ |x| ~ 1e-3, 98 % at |p| ~ 0.1, 4 % at
    # |p| ~ 1e-4; fix batch 4b, probes/TS/logs/measure_native.log, section K). Not
    # the same thing as a MAD-X thin solenoid, which holds ks*L fixed instead.
    let sol0 = sol(1.7, 0.0), k = 1.7 / 2, rng0 = MersenneTwister(20261022),
        exact_rest = true, worst_px = 0.0, worst_py = 0.0, n_rounded = 0
        for u in Iterators.flatten(((u0,), (1.0e-3 .* ntuple(_ -> randn(rng0), 6) for _ in 1:1000)))
            out = sol0(u...)
            exact_rest &= out[1] === u[1] && out[3] === u[3] && out[5] === u[5] && out[6] === u[6]
            Px, Py = Octopus._solenoid_edge(k, u[1], u[3], u[2], u[4])
            worst_px = max(worst_px, abs(out[2] - u[2]) / eps(max(abs(u[2]), abs(Px))))
            worst_py = max(worst_py, abs(out[4] - u[4]) / eps(max(abs(u[4]), abs(Py))))
            (out[2] === u[2] && out[4] === u[4]) || (n_rounded += 1)
        end
        @test exact_rest
        @test worst_px <= 1.0 && worst_py <= 1.0
        # the sweep sees the rounding it tolerates: about a third of the particles
        # are not bitwise in the momenta (zero here would be a fixture that cannot
        # fail on a wrong edge)
        @test n_rounded > 100
    end

    # The closed form must solve Hamilton's equations, not merely look like it.
    # RK4 on the equations of motion from the theory note, Section 4.1.
    function rk4_solenoid(ks, L, u0; n=100_000)
        k = ks / 2
        f(u) = begin
            x, px, y, py, z, pz = u
            Px = px + k * y; Py = py - k * x
            ps = sqrt((1 + pz)^2 - Px^2 - Py^2)
            (Px / ps, k * Py / ps, Py / ps, -k * Px / ps, 1 - (1 + pz) / ps, 0.0)
        end
        u = u0; h = L / n
        for _ in 1:n
            a = f(u); b = f(u .+ h / 2 .* a); c = f(u .+ h / 2 .* b); d = f(u .+ h .* c)
            u = u .+ (h / 6) .* (a .+ 2 .* b .+ 2 .* c .+ d)
        end
        return u
    end
    for ks in (0.35, 1.7, -0.9)
        @test collect(sol(ks, 1.3)(u0...)) ≈ collect(rk4_solenoid(ks, 1.3, u0)) atol=1e-12
    end

    # A solenoid is axisymmetric, so the map commutes with a rotation about s.
    # Catches any implementation that treats x and y asymmetrically.
    function rot(u, t)
        c, s = cos(t), sin(t)
        (c*u[1]-s*u[3], c*u[2]-s*u[4], s*u[1]+c*u[3], s*u[2]+c*u[4], u[5], u[6])
    end
    @test collect(sol(1.7, 1.3)(rot(u0, 0.7)...)) ≈ collect(rot(sol(1.7, 1.3)(u0...), 0.7)) atol=1e-15

    # The Larmor half-angle. The displacement runs along HALF the momentum
    # rotation; if the half disappears a factor of two is wrong in the potential.
    on_axis = (0.0, 1.0e-4, 0.0, 0.0, 0.0, 0.0)
    ks, L = 1.7, 1.3
    m = sol(ks, L)(on_axis...)
    ps = sqrt(1.0 - 1.0e-8)
    @test atan(m[3], m[1]) ≈ -ks * L / (2 * ps) rtol=1e-8

    # p_s is a constant of the motion, so the transverse kinetic momentum has
    # constant magnitude: the solenoid rotates it and does no work.
    kin(u, ks) = begin
        k = ks / 2
        (u[2] + k * u[3])^2 + (u[4] - k * u[1])^2
    end
    @test kin(sol(1.7, 1.3)(u0...), 1.7) ≈ kin(u0, 1.7) rtol=1e-14

    # Reversing sign and length returns the particle: the map is invertible and
    # the two edge conversions are consistent with each other.
    back = sol(1.7, -1.3)(sol(1.7, 1.3)(u0...)...)
    @test collect(back) ≈ collect(u0) atol=1e-15

    # Chromaticity is present, not added: kappa depends on p_s hence on delta.
    off = (u0[1], u0[2], u0[3], u0[4], u0[5], 0.02)
    on = (u0[1], u0[2], u0[3], u0[4], u0[5], 0.0)
    @test sol(1.7, 1.3)(off...)[1] != sol(1.7, 1.3)(on...)[1]

    # Over-momentum is a dead particle (NaN), exactly as the drift's: the loss
    # design's marker, counted and reported by the task, instead of the
    # DomainError that aborted the run (2026-10-18 audit, F-167; see
    # docs/theory/solenoid.md Section 9.1).
    @test !all(isfinite, collect(sol(1.7, 1.3)(0.0, 1.5, 0.0, 0.0, 0.0, 0.0)))
    # A dead particle stays dead and does not resurrect.
    @test all(isnan, collect(sol(1.7, 1.3)(NaN, NaN, NaN, NaN, NaN, NaN)))
end
@testset "Solenoid with superimposed multipoles" begin
    u0 = (1.2e-3, 3.1e-4, -0.8e-3, -1.7e-4, 2.0e-3, 4.0e-3)
    pure = compile_runtime(SolenoidSpec(L=1.3, ks=1.7))
    comb = compile_runtime(SolenoidSpec(L=1.3, ks=1.7, k1=0.6, nst=8))
    @test isbits(comb)

    # A pure solenoid drops to the exact single-map path and is bit-identical to
    # what it was before multipoles existed -- adding the capability must not
    # perturb the element that does not use it.
    @test collect(compile_runtime(SolenoidSpec(L=1.3, ks=1.7, k1=0.0))(u0...)) ==
          collect(pure(u0...))

    # ks = 0 with a quadrupole component must reproduce the actual quadrupole:
    # the splitting reduces to the thing it is splitting.
    @test collect(compile_runtime(SolenoidSpec(L=1.3, ks=0.0, k1=0.6, nst=64))(u0...)) ≈
          collect(compile_runtime(QuadrupoleSpec(L=1.3, k1=0.6, nst=64))(u0...)) atol=1e-15

    # Named strengths fold exactly as they do for the thick magnets, and the
    # skew partner lands in `kskew` because `ks` is taken by the solenoid.
    @test haskey(SolenoidSpec(L=1.0, ks=0.1, k1s=0.3).params, :kskew)
    @test collect(compile_runtime(SolenoidSpec(L=1.3, ks=0.5, kn=(0.0, 0.6), nst=8))(u0...)) ==
          collect(compile_runtime(SolenoidSpec(L=1.3, ks=0.5, k1=0.6, nst=8))(u0...))
    # Setting the same order twice is contradictory, not merely redundant.
    @test_throws ArgumentError SolenoidSpec(L=1.3, ks=0.5, k1=0.6, kn=(0.0, 0.9))
    @test_throws ArgumentError compile_runtime(SolenoidSpec(L=1.3, ks=0.5, k1=0.6, nst=0))

    # Second-order Strang: quadrupling the steps must cut the error ~16x. This
    # is what says the splitting is what it claims to be rather than merely
    # convergent to something.
    ref = collect(compile_runtime(SolenoidSpec(L=1.3, ks=1.7, k1=0.6, k2=8.0, nst=4096))(u0...))
    err(nst) = maximum(abs.(collect(
        compile_runtime(SolenoidSpec(L=1.3, ks=1.7, k1=0.6, k2=8.0, nst=nst))(u0...)) .- ref))
    for (coarse, fine) in ((4, 16), (16, 64), (64, 256))
        @test 12.0 < err(coarse) / err(fine) < 20.0
    end

    # The combined map stays symplectic: Strang splitting of two symplectic maps
    # is symplectic at every step count, exact or not.
    J = Float64[0 1 0 0 0 0; -1 0 0 0 0 0; 0 0 0 1 0 0; 0 0 -1 0 0 0; 0 0 0 0 0 1; 0 0 0 0 -1 0]
    h = 1.0e-7; M = zeros(6, 6)
    for j in 1:6
        up = collect(u0); dn = collect(u0); up[j] += h; dn[j] -= h
        M[:, j] = (collect(comb(up...)) .- collect(comb(dn...))) ./ (2h)
    end
    @test maximum(abs.(M' * J * M .- J)) < 1.0e-8
end
@testset "Solenoid in a curved frame" begin
    u0 = (1.2e-3, 3.1e-4, -0.8e-3, -1.7e-4, 2.0e-3, 4.0e-3)
    sol(; kw...) = compile_runtime(SolenoidSpec(; kw...))
    @test isbits(sol(L=1.3, ks=1.7, h=0.18, nst=8))

    # h = 0 must still take the exact closed form, untouched by curvature
    # support existing.
    @test collect(sol(L=1.3, ks=1.7, h=0.0, nst=8)(u0...)) ==
          collect(sol(L=1.3, ks=1.7)(u0...))

    # ks = 0 in a curved frame must reproduce the exact curved drift -- the
    # element reduces to the thing the rest of the lattice already uses.
    for h in (0.05, 0.18)
        @test collect(sol(L=1.3, ks=0.0, h=h, nst=400)(u0...)) ≈
              collect(Octopus._lattice_drift(h, 1.3, u0...)) atol=1e-7
    end

    # The integrator converges to the exact straight map as the frame flattens.
    # Taken at h = 1e-12 so the physical O(h*L) difference is negligible and
    # what is left is the integration error alone.
    exact = collect(sol(L=1.3, ks=1.7)(u0...))
    flat(n) = maximum(abs.(collect(sol(L=1.3, ks=1.7, h=1.0e-12, nst=n)(u0...)) .- exact))
    @test flat(128) < 1.0e-7
    @test flat(8) / flat(32) > 8.0        # second order

    # And the physical limit: at finite h the curved map differs from the
    # straight one at first order in h, which is the frame curvature doing what
    # it should rather than an error.
    dev(h) = maximum(abs.(collect(sol(L=1.3, ks=1.7, h=h, nst=200)(u0...)) .- exact))
    @test dev(1.0e-3) / dev(1.0e-4) ≈ 10.0 rtol=0.1

    # Second-order convergence in nst at production curvature.
    ref = collect(sol(L=1.3, ks=1.7, h=0.18, nst=8192)(u0...))
    err(n) = maximum(abs.(collect(sol(L=1.3, ks=1.7, h=0.18, nst=n)(u0...)) .- ref))
    for (coarse, fine) in ((8, 32), (32, 128), (128, 512))
        @test 12.0 < err(coarse) / err(fine) < 20.0
    end

    # Symplectic at EVERY step count, including a coarse one. This is what the
    # 16 fixed-point sweeps buy: a truncated implicit solve converges but is not
    # symplectic, and would pass every test above while failing this one.
    J = Float64[0 1 0 0 0 0; -1 0 0 0 0 0; 0 0 0 1 0 0; 0 0 -1 0 0 0; 0 0 0 0 0 1; 0 0 0 0 -1 0]
    for n in (4, 16, 64)
        el = sol(L=1.3, ks=1.7, h=0.18, nst=n); hh = 1.0e-7; M = zeros(6, 6)
        for j in 1:6
            up = collect(u0); dn = collect(u0); up[j] += hh; dn[j] -= hh
            M[:, j] = (collect(el(up...)) .- collect(el(dn...))) ./ (2hh)
        end
        @test maximum(abs.(M' * J * M .- J)) < 1.0e-7
    end

    # `curved` overrides the frame-derived default, and both directions matter.
    @test compile_runtime(SolenoidSpec(L=1.3, ks=1.7)) isa Octopus.Solenoid{<:Any,<:Any,0,false}
    @test compile_runtime(SolenoidSpec(L=1.3, ks=1.7, h=0.18)) isa Octopus.Solenoid{<:Any,<:Any,0,true}
    @test compile_runtime(SolenoidSpec(L=1.3, ks=1.7, curved=true)) isa Octopus.Solenoid{<:Any,<:Any,0,true}

    # curved = true at h = 0 is the strongest check the integrator gets: it runs
    # against the EXACT closed form on the same frame, so this is a direct
    # validation rather than an h -> 0 limit, and the reference has no error of
    # its own to hide behind.
    straight = collect(sol(L=1.3, ks=1.7)(u0...))
    ierr(n) = maximum(abs.(collect(sol(L=1.3, ks=1.7, curved=true, nst=n)(u0...)) .- straight))
    @test ierr(512) < 1.0e-8
    for (coarse, fine) in ((8, 32), (32, 128), (128, 512))
        @test 12.0 < ierr(coarse) / ierr(fine) < 20.0
    end

    # curved = false with h != 0 is a legitimate approximation, but never a
    # silent one: it warns, and then tracks as a straight solenoid.
    # Content-checked, single object (U19-8) -- see the drift twin above.
    ignored = (@test_logs (:warn, r"curved = false") match_mode = :any compile_runtime(
        SolenoidSpec(L=1.3, ks=1.7, curved=false, h=0.18)))(u0...)
    @test collect(ignored) == straight

    # Curvature composes with superimposed multipoles.
    @test isbits(sol(L=1.3, ks=1.7, h=0.18, k1=0.6, nst=8))
    @test all(isfinite, collect(sol(L=1.3, ks=1.7, h=0.18, k1=0.6, nst=8)(u0...)))

    # ...and it must stay SYMPLECTIC while doing so, which `isfinite` never
    # checked. A curved frame makes the straight multipole kick a non-gradient
    # for everything except a pure normal dipole -- by Cauchy-Riemann,
    # d(dpx)/dy - d(dpy)/dx = -L h Im f -- so the kick has to differentiate the
    # tabulated curved potential instead. Tracked straight it cost 9.6e-4 with
    # k1 and 3.2e-2 with k0s, neither of which `nst` removes, because it is a
    # structural error and not truncation. The pure normal dipole is the one
    # exemption and is included to pin that it stays on the cheap path.
    # Symplecticity alone cannot catch a map that is canonical but WRONG, and
    # nothing external implements a curved solenoid, so the falsifying check is
    # the limit. Two of them:
    #
    #   h -> 0   must converge to the STRAIGHT solenoid, which PTC validates at
    #            4.7e-13. Convergence is first order in h, because a curved
    #            frame really does differ from a straight one at O(h); what
    #            would indicate a wrong map is convergence to a different limit,
    #            or none. Measured ratios 10.0 / 10.0 / 10.01 per decade at
    #            nst = 1024. At coarse nst the Strang splitting error masks it
    #            below h ~ 1e-5, which is why this uses a fine nst.
    #
    #   ks -> 0  with k1 must reproduce a curved-frame QUADRUPOLE, which
    #            `LatticeMagnet` builds through a completely different path
    #            (exact curved drift plus `_curved_kick`, no implicit midpoint).
    #            Two independent implementations agreeing is the strongest
    #            evidence available here. Measured 1.09e-8 at nst = 256, which
    #            is the step count the assertion below actually runs at, and
    #            6.79e-10 at nst = 1024 -- 16x apart, as a second-order Strang
    #            splitting should be. The comment used to quote only the
    #            nst = 1024 number beside an nst = 256 assertion bounded at
    #            1e-6, i.e. 92x above what the assertion produces, so anything
    #            between 1e-8 and 1e-6 passed silently (2026-08-05_b audit,
    #            U19-9). The recorded defect this guards -- a straight
    #            multipole kick in a curved frame -- was 9.6e-4, so a 5x bound
    #            still catches it with four orders to spare.
    let u = u0, ferr = (a, b) -> maximum(abs, collect(a) .- collect(b))
        for (nm, kw) in (("k1", (k1=0.6,)), ("k0s", (k0s=0.2,)))
            ref = sol(; L=1.3, ks=1.7, nst=256, kw...)(u...)
            e4 = ferr(sol(; L=1.3, ks=1.7, h=1.0e-4, nst=256, kw...)(u...), ref)
            e5 = ferr(sol(; L=1.3, ks=1.7, h=1.0e-5, nst=256, kw...)(u...), ref)
            @test 8.0 < e4 / e5 < 12.0        # first order in h, not something else
        end
        qref = compile_runtime(SBendSpec(L=1.3, h=0.18, b0=0.0, k1=0.6,
                                         bend_fringe=false, nst=256))(u...)
        @test ferr(sol(L=1.3, ks=0.0, h=0.18, k1=0.6, nst=256)(u...), qref) < 5.0e-8
        # ... and it really is the splitting error, not a floor: 16x smaller at
        # 4x the steps. A bound alone cannot tell those apart.
        let qref1024 = compile_runtime(SBendSpec(L=1.3, h=0.18, b0=0.0, k1=0.6,
                                                 bend_fringe=false, nst=1024))(u...)
            @test ferr(sol(L=1.3, ks=0.0, h=0.18, k1=0.6, nst=1024)(u...), qref1024) < 3.0e-9
        end
    end

    for (name, kw) in (("normal quad", (k1=0.6,)), ("skew quad", (k1s=0.6,)),
                       ("skew dipole", (k0s=0.2,)), ("normal dipole", (k0=0.2,)),
                       ("sextupole", (k2=3.0,)))
        for n in (8, 32)
            el = sol(; L=1.3, ks=1.7, h=0.18, nst=n, kw...)
            hh = 1.0e-7; M = zeros(6, 6)
            for j in 1:6
                up = collect(u0); dn = collect(u0); up[j] += hh; dn[j] -= hh
                M[:, j] = (collect(el(up...)) .- collect(el(dn...))) ./ (2hh)
            end
            @test maximum(abs.(M' * J * M .- J)) < 1.0e-7
        end
    end
end
@testset "TrackingTask owns the loss record" begin
    n = 400
    specs = (DriftSpec(L=0.5),
             ApertureSpec(shape=:rectangle, x_limit=2.0e-3, y_limit=1.0, name="H"),
             ThinQuadrupoleSpec(k1l=0.05),
             ApertureSpec(shape=:ellipse, x_limit=3.0e-3, y_limit=1.5e-3, name="V"))

    # The ergonomic point: no hand-assigned element_id, no hand-built record.
    path = tempname() * ".h5"
    task = TrackingTask(specs; artifact=path)
    beam = aperture_beam(n)
    execute!(task, beam; turns=5)
    record = loss_record(task)
    @test record !== nothing
    # Ids come from lattice order, names from the specs.
    @test aperture_names(record) == ["H", "V"]
    summary = loss_summary(beam, task)
    @test summary.dead == summary.logged
    @test summary.unattributed == 0
    @test summary.by_aperture == Int.(loss_counts(record))

    # The artifact's /losses group is written without being asked, and its
    # per-loss rows hold only losses.
    written = read(TaskOutput(path), :losses)
    @test length(written.particle_id) == summary.dead
    @test length(written.particle_id) < n
    @test written.aperture_names == ["H", "V"]

    # A run split across execute! calls produces the same file as one long run.
    # The record is cumulative and a particle is lost at most once, so rewriting
    # whole is idempotent.
    split_path = tempname() * ".h5"
    split_task = TrackingTask(specs; artifact=split_path)
    split_beam = aperture_beam(n)
    execute!(split_task, split_beam; turns=2)
    execute!(split_task, split_beam; turns=3)
    split = read(TaskOutput(split_path), :losses)
    @test split.particle_id == written.particle_id
    @test split.turn == written.turn
    @test split.element_id == written.element_id
    @test split.x == written.x

    # The same specs on two beams must get two independent records: a spec is a
    # description, not a place to accumulate state.
    a, b = TrackingTask(specs), TrackingTask(specs)
    execute!(a, aperture_beam(n); turns=5)
    execute!(b, aperture_beam(n; seed=99); turns=5)
    @test loss_record(a) !== loss_record(b)
    @test loss_counts(loss_record(a)) != loss_counts(loss_record(b))

    # Re-running a task on a differently sized beam reallocates, because the
    # slots are indexed by particle.
    resized = TrackingTask(specs; artifact=tempname() * ".h5")
    execute!(resized, aperture_beam(n); turns=2)
    first_record = loss_record(resized)
    execute!(resized, aperture_beam(900); turns=2)
    @test loss_record(resized) !== first_record
    @test size(loss_record(resized).slots, 2) == 900

    # No artifact: counters only, no per-particle allocation.
    counters = TrackingTask(specs)
    execute!(counters, aperture_beam(n); turns=3)
    @test loss_record(counters).slots === nothing
    @test sum(loss_counts(loss_record(counters))) > 0

    # A line with no aperture allocates nothing and is otherwise untouched.
    plain = TrackingTask((DriftSpec(L=0.5), ThinQuadrupoleSpec(k1l=0.05)))
    plain_beam = aperture_beam(n)
    execute!(plain, plain_beam; turns=5)
    @test loss_record(plain) === nothing
    @test count_dead(plain_beam) == 0
end
@testset "A Float32 beam with an artifact reuses its loss record across execute! calls" begin
    # 2026-10-18 comprehensive audit, F-117. `LossRecord(names, n, rep)` widens
    # the per-particle slots to `promote_type(eltype(rep.x), Float64)` so the
    # turn row stays exact past 2^24 turns, while `_loss_record_matches_rep`
    # compared the slot eltype with the COORDINATE eltype. A Float32 record
    # with slots therefore never matched the rep it was built for, and a
    # Float32 beam with an artifact (slots wanted) got a fresh record on every
    # `execute!`: the cumulative counts restarted, the earlier losses became
    # unattributed deaths with the "no aperture responsible" warning, and the
    # artifact's /losses group held only the last call's rows. Measured on
    # the unfixed tree: counts [1] after the second call, summary
    # (dead, logged, unattributed) = (2, 1, 1), /losses 1 row; the Float64
    # beam with an artifact and the Float32 beam without one (counters only)
    # both reused the record and reported (2, 2, 0). The slot eltype is now
    # derived from one place (`_loss_slot_eltype`) by the allocator and the
    # matcher alike, and the round trip below is the tripwire: a record
    # freshly allocated for a rep matches that rep, whatever the coordinate
    # type, so the two cannot drift apart again without this going red.
    #
    # Self-contained fixtures (no suite-level helper), so the block runs under
    # the stage runner as it runs here. Particle 2 is outside the 1.5e-4
    # aperture at turn 0; particle 3 drifts past it by turn 1 (1.4e-4 + 0.5 *
    # 4e-5 = 1.6e-4); particle 1 never leaves.
    mkrep(T) = Phase6DRep(T[1e-4, 2e-4, 1.4e-4], T[0, 0, 4e-5], T[3e-5, 0, 0],
                          zeros(T, 3), T[1e-2, -1e-2, 0], zeros(T, 3))
    mkline(T) = (ApertureSpec{T}(shape=:rectangle, x_limit=1.5e-4, y_limit=1.0, name="tight"),
                 DriftSpec{T}(L=0.5))

    # The allocator/matcher round trip for both coordinate types the allocator
    # widens from: the slots are Float64 either way (the turn-row rule), and
    # the record matches the rep it was allocated for either way; a
    # counters-only record has no slot eltype to disagree about.
    for T in (Float32, Float64)
        rep = mkrep(T)
        record = LossRecord(["tight"], 3, rep)
        @test eltype(record.slots) === Float64
        @test Octopus._loss_record_matches_rep(record, rep)
        @test Octopus._loss_record_matches_rep(LossRecord(["tight"], 3, rep; log=false), rep)
    end

    # Task level: the record survives a second `execute!` for both coordinate
    # types, the counts accumulate, the summary reconciles, and the artifact's
    # /losses group carries both losses with the turns they happened on.
    for T in (Float32, Float64)
        path = tempname() * ".h5"
        task = TrackingTask(mkline(T); artifact=path)
        rep = mkrep(T)
        execute!(task, rep; turns=1)
        first_record = loss_record(task)
        @test loss_counts(first_record) == [1]
        execute!(task, rep; turns=1)
        @test loss_record(task) === first_record
        @test loss_counts(loss_record(task)) == [2]
        summary = loss_summary(rep, task)
        @test (summary.dead, summary.logged, summary.unattributed) == (2, 2, 0)
        written = read(TaskOutput(path), :losses)
        @test written.particle_id == [2, 3]
        @test written.turn == [0, 1]
        @test written.element_id == [1, 1]
    end

    # The backend-change reallocation the matcher's docstring promises stays:
    # a device record matches the device rep it was built for, for either
    # coordinate type, and a record built on one backend never matches a rep
    # on the other.
    if Octopus._HAS_CUDA && Octopus.CUDA.functional()
        for T in (Float32, Float64)
            host = mkrep(T)
            device = Phase6DRep((Octopus.CUDA.CuArray(a) for a in coordinate_arrays(host))...)
            device_record = LossRecord(["tight"], 3, device)
            @test eltype(device_record.slots) === Float64
            @test Octopus._loss_record_matches_rep(device_record, device)
            @test !Octopus._loss_record_matches_rep(device_record, host)
            @test !Octopus._loss_record_matches_rep(LossRecord(["tight"], 3, host), device)
        end
    else
        @test_skip "CUDA device not available"
    end
end
# The `include` is INSIDE the testset. As a top-level statement a load
# error in the validation script aborted the whole file instead of failing
# one testset, taking every later testset with it -- including the physics
# backstops that run last (2026-08-05_b audit, U20-12, carried from U17-7).
@testset "Finite-difference 6D symplecticity validation" begin
    include(joinpath(pkgdir(Octopus), "validation", "symplecticity_validation.jl"))
    # No default_tolerance override (2026-08-05_b audit, U24-6). This call
    # passed 5.0e-6 -- one hundred times the script's own floor and the
    # contract's -- and the script applies `max(case.tolerance,
    # default_tolerance)`, so every per-case declared tolerance was unbound
    # here: the four 5e-8 linear-map cases, measured at ~1.5e-13, were judged
    # at 5e-6, a 3.3e7x slack. That is exactly the defect the S3 fix removed,
    # reintroduced at the call site. The script's own DEFAULT_TOL binds now.
    results = run_symplecticity_validation(; step=3.0e-7)
    @test all(result -> result.passed, results)
    lorentz = run_lorentz_quasisymplectic_validation(; step=3.0e-7)
    @test lorentz.inverse_passed
    @test lorentz.determinant_passed
end
@testset "Weak-strong luminosity is thread-count invariant" begin
    # 2026-08-07 neighbour audit, N4. The strong-beam luminosity folds were
    # sized by policy.threads with STRIDED membership, so both the grouping
    # and the membership of every partial changed with the thread setting —
    # the exact class U5-1/U18-2 removed from the strong-strong stack,
    # surviving on the weak-strong path with no pin (the thread-invariance
    # testset sweeps strong-strong collide! only). Fixed chunk grid with
    # contiguous membership now; == across worker counts is the property.
    mkrep(n) = begin
        s(scale, phase) = [scale * sin(0.7 * i + phase) for i in 1:n]
        Phase6DRep(s(1.0e-4, 0.0), s(1.0e-5, 0.3), s(1.0e-4, 0.9),
                   s(1.0e-5, 1.2), s(1.0e-3, 2.1), s(1.0e-4, 2.5))
    end
    thin = compile_runtime(Octopus._thin_strong_beam_spec(Float64;          # the kernel's own route (stage 2)
        kbb=1.0e-4, beta=(1.0, 1.0), sigma=(106.0e-6, 9.5e-6)))
    outs = map(unique((1, 2, Threads.nthreads(:default)))) do k
        rep = mkrep(20_000)
        policy = Octopus._resolve_execution_policy(
            CPUThreadsExecutionPolicy(threads=k), rep)
        Octopus._with_execution_policy(policy) do
            track!(rep, thin, 2, policy)
        end
        (thin.last_luminosity, copy(rep.px))
    end
    # Anti-vacuity (2026-10-18 audit F-221/U37-9): `last_luminosity`
    # initialises to zero, so a fold that never ran passed `==` as 0.0 == 0.0.
    @test isfinite(outs[1][1]) && outs[1][1] > 0
    for other in 2:length(outs)
        @test outs[1][1] == outs[other][1]
        @test outs[1][2] == outs[other][2]
    end
    # Multi-process step 1 (2026-09-04): the sliced element's two loop copies
    # (fused callable and elementwise luminosity path) changed their per-slice
    # carrier, and the pin above tracked a ThinStrongBeam only -- neither copy
    # was under it. Same property, same shape, on the sliced element.
    sliced = compile_runtime(GaussianStrongBeamSpec{Float64}(
        kbb=1.0e-4, beta=(1.0, 1.0), sigma=(106.0e-6, 9.5e-6),
        ns=5, sigz=1.0e-3, slice_method=:equal_area))
    outs_sliced = map(unique((1, 2, Threads.nthreads(:default)))) do k
        rep = mkrep(20_000)
        policy = Octopus._resolve_execution_policy(
            CPUThreadsExecutionPolicy(threads=k), rep)
        Octopus._with_execution_policy(policy) do
            track!(rep, sliced, 2, policy)
        end
        (sliced.last_luminosity, copy(rep.px))
    end
    @test isfinite(outs_sliced[1][1]) && outs_sliced[1][1] > 0   # anti-vacuity
    for other in 2:length(outs_sliced)
        @test outs_sliced[1][1] == outs_sliced[other][1]
        @test outs_sliced[1][2] == outs_sliced[other][2]
    end
end
@testset "CPU weak-strong strong-beam tracking allocation does not scale with the particle count" begin
    # Multi-process step 1 (2026-09-04;
    # docs/history/weak_strong_allocation_2026_09_04.md). The production
    # weak-strong line allocated 1344 B per particle per turn -- 1.282 GiB/turn
    # at 1,024,000 particles, GC 31% of wall at the 16-thread optimum -- all
    # but the per-call constants at one site: the sliced strong beam built a fresh mutable
    # ThinStrongBeam per slice per particle (7 slices x 192 B pool class) and
    # handed it to a non-inlined kick, so it escaped. The per-slice carrier is
    # now the isbits ThinStrongBeamSlice. Allocation rather than wall time, for
    # the reasons the strong-strong collide pin gives: deterministic,
    # machine-independent, cannot flake.
    #
    # THE PROPERTY: tracking allocation is set by per-call constants (worker
    # tasks, the chunk fold), not by the particle count, so doubling n must
    # barely move it. Both loop copies are measured because both had the site:
    # the fused callable (a line tuple through `track!`) and the elementwise
    # luminosity path (`track!(rep, elem, turns, policy)`, the one every
    # observer or artifact run takes).
    #
    # Discriminating power, measured on the unfixed tree (5dd9e22) at 4 threads:
    #
    #                     n=20000       n=40000      growth
    #     fused        26,882,368 B  53,762,368 B   2.000   (1344 B/particle)
    #     elementwise  26,910,416 B  53,790,416 B   1.999
    #
    # and on the fixed tree 2,368 B / 2,368 B (fused) and 30,416 B / 30,416 B
    # (elementwise), growth 1.000 -- the per-call constants alone. The unfixed
    # growth fails the 1.5x bound below by a wide margin; the fixed one cannot
    # approach it without a per-particle term returning.
    mkrep(n) = begin
        s(scale, phase) = [scale * sin(0.7 * i + phase) for i in 1:n]
        Phase6DRep(s(1.0e-4, 0.0), s(1.0e-5, 0.3), s(1.0e-4, 0.9),
                   s(1.0e-5, 1.2), s(1.0e-3, 2.1), s(1.0e-4, 2.5))
    end
    sliced = compile_runtime(GaussianStrongBeamSpec{Float64}(
        kbb=1.0e-4, beta=(1.0, 1.0), sigma=(106.0e-6, 9.5e-6),
        ns=7, sigz=1.0e-3, slice_method=:equal_area))
    policy = CPUThreadsExecutionPolicy()
    fused(rep) = track!(rep, (sliced,), 1; policy=policy)
    elementwise(rep) = begin
        resolved = Octopus._resolve_execution_policy(policy, rep)
        Octopus._with_execution_policy(resolved) do
            track!(rep, sliced, 1, resolved)
        end
    end
    # The carrier's two structural claims, pinned directly: isbits (so the
    # per-slice copy lives on the stack) and outside the AbstractTrackOp tree
    # (so the registry snapshot does not list it).
    slice = Octopus._slice_thin_strong_beam(sliced.thin, sliced.thin.kbb, 0.0, 0.0, 0.0)
    @test slice isa Octopus.ThinStrongBeamSlice
    @test isbitstype(typeof(slice))
    @test !(Octopus.ThinStrongBeamSlice <: Octopus.AbstractTrackOp)
    for (label, track_once) in (("fused", fused), ("elementwise", elementwise))
        bytes = map((20_000, 40_000)) do n
            track_once(mkrep(n))          # warm: compilation allocates
            rep = mkrep(n)
            px0 = copy(rep.px)
            b = least_allocated(() -> track_once(rep))   # the kick acts on every reading
            @test rep.px != px0           # anti-vacuity: the kick acted
            b
        end
        @test bytes[2] <= 1.5 * bytes[1]
        @info "weak-strong $label tracking allocation" n=(20_000, 40_000) bytes ratio=round(bytes[2] / bytes[1], digits=3)
    end
    # anti-vacuity for the elementwise path: its luminosity fold ran
    @test isfinite(sliced.last_luminosity) && sliced.last_luminosity > 0
end

@testset "The measured-line table is built outside every frame, whatever frame its first reader is in (plan step 7, the review's lead R1-9)" begin
    # Red on e4459e8: `_measured_lines()` built its table lazily under its first caller's `_LINE_FRAME`, so a fresh
    # table first reached from a line read INSIDE a misalignment frame keyed every row with that extra frame, and
    # every measured line in the process then read unmeasured (the point testset run on its own: 12 failures).
    saved = Octopus._MEASURED_LINES[]
    try
        Octopus._MEASURED_LINES[] = nothing
        framed = BeamLine("G", DriftSpec(L=0.5), QuadrupoleSpec(L=0.4, k1=1.7, nst=2); x_offset=1.0e-4)
        @test Octopus._tracked_rounding_class(framed).measured        # the table's first reader, inside its frame
        dba = only(r for r in Octopus._cross_backend_regime_instances() if r.label == "lattice cell DBA")
        @test Octopus._tracked_rounding_class(dba.element).measured
        # a table built inside an arbitrary outer frame is the table built outside every frame
        Octopus._MEASURED_LINES[] = nothing
        inside = Octopus._in_line_frame(() -> Octopus._measured_lines(), (:r1_9_probe_frame,))
        Octopus._MEASURED_LINES[] = nothing
        outside = Octopus._measured_lines()
        @test !isempty(outside) && Set(keys(inside)) == Set(keys(outside))
    finally
        Octopus._MEASURED_LINES[] = saved
    end
end

# Plan step 8, the owner's answer 14 of 2026-12-08: the registry examples moved to machine values at a typical beam,
# and the cross-backend classes and the effectiveness contract's example-derived probes keep the point they were
# measured at (`_example_measurement_point`,
# src/contracts/Contracts.jl): a frozen point is of its kind, compiles to the runtime its example compiles to, and
# differs from the current example (an entry whose example came back is removed); every other kind's point IS its
# registry example, the same object.
@testset "Example measurement points: a moved registry example keeps its measured point, of its kind and differing from the example (plan step 8, the owner's answer 14)" begin
    O = Octopus
    frozen = O._FROZEN_EXAMPLE_POINTS
    @test !isempty(frozen)
    for (k, meta) in O.ELEMENT_META_BY_KIND
        point = O._example_measurement_point(k)
        @testset let kind = k
            if haskey(frozen, k)
                @test point isa ElementSpec && O.kind(point) === k
                @test O.params(point) != O.params(meta.example)
                @test nameof(typeof(compile_runtime(point))) === nameof(typeof(compile_runtime(meta.example)))
            else
                @test point === meta.example
            end
        end
    end
end

# Plan step 9 part (c), unit AP, the owner's answer 3 of 2026-12-09 (todo row "Arc positions after a compiled
# runtime object: the aperture and the RF cavity survey"). On 362b5f2 no accessor gave a compiled runtime object's
# length: the survey and the aperture walk advanced nothing for one (a compiled 2 m drift ahead of a ThinRFCavitySpec
# gave it ds_turn 3.0 for 5.0, and after one turn dz -1.758e-5, dpz -1.796e-7 against the spec line).
@testset "Every runtime type answers its arc length, the spec's own for every registered kind, wrapped and kept whole (plan step 9 part (c), the owner's answer 3)" begin
    O = Octopus
    # (a) The coverage tripwire: every concrete Octopus `AbstractTrackOp` owns a method narrower than the generic
    # `nothing` (the answer of a type outside Octopus); the enumeration is `_concrete_octopus_subtypes`, checked against
    # the registry's runtime types plus the four containers, so a runtime type of a new kind cannot fall to `nothing`.
    concrete_ops = O._concrete_octopus_subtypes(O.AbstractTrackOp)
    generic = which(O._runtime_arc_length, Tuple{Any})
    @testset let unanswered = sort!(string.(nameof.([S for S in concrete_ops if which(O._runtime_arc_length, Tuple{S}) == generic])))
        @test isempty(unanswered)
    end
    registry_runtimes = Set{Any}(Base.unwrap_unionall(rt).name.wrapper
                                 for meta in values(O.ELEMENT_META_BY_KIND)
                                 for rt in O._declared_runtime_types(meta) if rt isa Type)
    containers = Set{Any}([O.MisalignedElement, O.RefTilted, O.TurnModulated, O.CompositeLine])
    @test Set{Any}(Base.unwrap_unionall(S).name.wrapper for S in concrete_ops) == union(registry_runtimes, containers)
    # A runtime type defined outside Octopus, trackable (the identity), declaring no length; defined through `eval`,
    # so every call that tracks it runs in the latest world (`invokelatest`).
    isdefined(Main, :_APNoLengthOp) || Core.eval(Main, quote
        struct _APNoLengthOp <: Octopus.AbstractTrackOp end
        (::_APNoLengthOp)(x, px, y, py, z, pz) = (x, px, y, py, z, pz)
    end)
    nolen = Base.invokelatest(Main._APNoLengthOp)   # constructed in the world that defined it
    @test O._runtime_arc_length(nolen) === nothing && isnan(O._runtime_arc_step(nolen))
    # (b) The answer is the spec walk's number for the spec that compiles to it, bit for bit, for every runtime example
    # of every registered kind (the registry's rows, `_runtime_example_rows`), in Float64 and in Float32 where the kind
    # has a typed form.
    rows = 0
    for (k, meta) in sort!(collect(O.ELEMENT_META_BY_KIND); by=first), row in O._runtime_example_rows(meta)
        row.spec === nothing && continue
        rt = Logging.with_logger(Logging.NullLogger()) do
            compile_runtime(row.spec, row.method)
        end
        rows += 1
        @testset let kind = k, runtime = nameof(row.runtime), compiled = nameof(typeof(rt))
            @test O._runtime_arc_length(rt) === O._placement_length(row.spec)
        end
    end
    @test rows >= length(O.ELEMENT_META_BY_KIND)
    for spec in (DriftSpec{Float32}(L=0.1), QuadrupoleSpec{Float32}(L=0.3, k1=0.5), SolenoidSpec{Float32}(L=0.7, ks=0.1))
        @test O._runtime_arc_length(compile_runtime(spec)) === O._placement_length(spec)
    end
    # (c) The containers answer through their contents, and a walk over the compiled container reads the spec walk's
    # positions after it, to the bit: a misaligned and a tilted element, a turn-modulated cavity with drift space, a
    # kept-whole (misaligned) line holding every one of them.
    cav = ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=PMASS_EV, L=0.4, name="C")
    noisy = ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=PMASS_EV, L=0.4, phase_noise=WhiteNoise(1.0e-3; rng_id=7))
    parts = (QuadrupoleSpec(L=0.3, k1=0.5, x_offset=1.0e-4), SBendSpec(L=1.1, angle=0.01, ref_tilt=0.1), noisy, cav,
             DriftSpec(L=0.1 + 0.2))
    @test compile_runtime(parts[1]) isa O.MisalignedElement && compile_runtime(parts[2]) isa O.RefTilted &&
          compile_runtime(parts[3]) isa O.TurnModulated
    for p in parts
        @test O._runtime_arc_length(compile_runtime(p)) === O._placement_length(p)
    end
    whole = BeamLine("W", parts...; x_offset=1.0e-9)
    rw = compile_runtime(whole)
    @test rw isa O.MisalignedElement && rw.inner isa O.CompositeLine
    @test O._runtime_arc_length(rw) === O._placement_length(whole) == O.total_length(whole)
    mark(n) = ScheduledObserver(MomentObserver(; name=n, orders=1))
    walk(line) = [p[1] for p in O._collect_spec_s!(Tuple{Float64,Float64,Any}[], line, Ref(0.0), Val((:__probe__, :__stamped_arc__)))]
    let specs = walk((DriftSpec(L=0.7), whole, mark("A"), parts..., mark("B"))),
        rts = walk((DriftSpec(L=0.7), rw, mark("A"), map(compile_runtime, parts)..., mark("B")))
        @test length(specs) == 2 && specs == rts && all(isfinite, rts)
    end
    # Placed through a line, `s_positions` and `total_length` read the same step as the walk (red on 362b5f2:
    # [0.0, 0.0] and 1.0, while the walk under the stamped tag read the drift's end as unknown).
    let bl = BeamLine("X", compile_runtime(DriftSpec(L=2.0)), DriftSpec(L=1.0), mark("P"))
        @test s_positions(bl) == [0.0, 2.0, 3.0] && O.total_length(bl) == 3.0 && walk(bl) == [3.0]
    end
    # A container holding a runtime object of unknown length has none, and every later position is unknown.
    @test O._runtime_arc_length(O.CompositeLine((compile_runtime(DriftSpec(L=1.0)), nolen))) === nothing
    @test O._runtime_arc_length(O.RefTilted(nolen, 1.0, 0.0)) === nothing
    let s = walk((DriftSpec(L=1.0), mark("A"), nolen, DriftSpec(L=1.0), mark("B")))
        @test s[1] == 1.0 && isnan(s[2])
    end
    found = O._unknown_arc_objects((DriftSpec(L=1.5), O.RefTilted(nolen, 1.0, 0.0), nolen))
    @test length(found) == 2 && found[1][1] == 1.5 && found[1][3] isa Main._APNoLengthOp && isnan(found[2][1])
end

@testset "The cavity survey after a compiled runtime object: the walk advances by its length, both task kinds; a runtime object with no length ahead of a cavity is refused by name before anything runs (plan step 9 part (c), the owner's answer 3)" begin
    O = Octopus
    cav() = ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=10.0e9, mc2=PMASS_EV, name="CAV")
    rep() = Phase6DRep([1.0e-4], [0.0], [1.0e-4], [0.0], [1.0e-3], [1.0e-3])
    bound_cavity(t) = only(filter(o -> o isa O.ThinRFCavity, collect(O._physics_line(t.runtime_entries_cache[][1]))))
    function tracked(elements)
        t = TrackingTask(elements)
        r = rep()
        execute!(t, r; turns=2)
        return bound_cavity(t).ds_turn, map(a -> Array(a)[1], coordinate_arrays(r))
    end
    ds_spec, x_spec = tracked((DriftSpec(L=2.0), cav(), DriftSpec(L=3.0)))
    @test ds_spec == 5.0
    # (a) A compiled drift ahead of the cavity: the survey's ds_turn and the run are the spec line's, bit for bit
    # (red on 362b5f2: ds_turn 3.0, z off by 1.758e-5 after one turn).
    ds_rt, x_rt = tracked((compile_runtime(DriftSpec(L=2.0)), cav(), DriftSpec(L=3.0)))
    @test ds_rt == 5.0                                                              # was 3.0
    @test x_rt === x_spec
    # Placed through a line (a `LineEntry` holding the runtime object; red on 362b5f2: ds_turn 1.0 for 3.0).
    @test first(tracked(BeamLine("R", compile_runtime(DriftSpec(L=2.0)), DriftSpec(L=1.0), cav()))) == 3.0
    # Behind it and kept whole in a misaligned sub-line: the same.
    @test first(tracked((DriftSpec(L=2.0), cav(), compile_runtime(BeamLine("T", DriftSpec(L=1.0), DriftSpec(L=2.0); x_offset=1.0e-9))))) == 5.0
    # (b) The strong-strong twin compiles through the same bind (`_bind_line_entries`).
    ip = StrongStrongCollision(:ip)
    sst = StrongStrongTask((compile_runtime(DriftSpec(L=2.0)), cav(), ip, DriftSpec(L=3.0)), (ip, DriftSpec(L=1.0)))
    blocks = O._strong_strong_runtime_blocks(sst, 1)
    @test only(filter(o -> o isa O.ThinRFCavity, collect(O._strong_strong_physics_line(blocks)))).ds_turn == 5.0   # was 3.0
    # (c) A runtime object with no length, ahead of the cavity or behind it (the first cavity's share wraps the turn
    # through the circumference): refused by name at the compile, the beam untouched; the message names the object,
    # the cavity and the remedy.
    # A runtime type defined outside Octopus, trackable (the identity), declaring no length; defined through `eval`,
    # so every call that tracks it runs in the latest world (`invokelatest`).
    isdefined(Main, :_APNoLengthOp) || Core.eval(Main, quote
        struct _APNoLengthOp <: Octopus.AbstractTrackOp end
        (::_APNoLengthOp)(x, px, y, py, z, pz) = (x, px, y, py, z, pz)
    end)
    nolen = Base.invokelatest(Main._APNoLengthOp)   # constructed in the world that defined it
    for line in ((DriftSpec(L=2.0), nolen, cav(), DriftSpec(L=3.0)),
                 (DriftSpec(L=2.0), cav(), DriftSpec(L=3.0), nolen))
        r = rep()
        before = map(a -> copy(Array(a)), coordinate_arrays(r))
        err = try
            Base.invokelatest(execute!, TrackingTask(line), r; turns=1); nothing
        catch e
            e
        end
        @test err isa ArgumentError
        msg = err === nothing ? "" : sprint(showerror, err)
        @test occursin("_APNoLengthOp", msg) && occursin("defines no arc length", msg) && occursin("\"CAV\"", msg)
        @test occursin("ds_turn", msg) && occursin("as its spec", msg) && occursin("Octopus._runtime_arc_length(op::_APNoLengthOp)", msg)
        @test map(a -> Array(a), coordinate_arrays(r)) == before
    end
    @test_throws "defines no arc length" Base.invokelatest(O._strong_strong_runtime_blocks,
        StrongStrongTask((nolen, cav(), ip, DriftSpec(L=3.0)), (ip, DriftSpec(L=1.0))), 1)
    # The remedy as printed: the type's length declared, the line runs and the cavity's ds_turn counts it.
    isdefined(Main, :_APDeclaredOp) || Core.eval(Main, quote
        struct _APDeclaredOp <: Octopus.AbstractTrackOp end
        (::_APDeclaredOp)(x, px, y, py, z, pz) = (x, px, y, py, z, pz)
        Octopus._runtime_arc_length(op::_APDeclaredOp) = 2.0
    end)
    declared = Base.invokelatest(Main._APDeclaredOp)
    t = TrackingTask((DriftSpec(L=2.0), declared, cav(), DriftSpec(L=3.0)))
    Base.invokelatest(execute!, t, rep(); turns=1)
    @test bound_cavity(t).ds_turn == 7.0
    # A line with no cavity and no recording aperture is not refused: nothing reads the unknown position.
    r = rep()
    Base.invokelatest(execute!, TrackingTask((DriftSpec(L=1.0), nolen, DriftSpec(L=1.0))), r; turns=1)
    @test Array(r.x) == [1.0e-4]            # two zero-angle drifts and the identity
end
