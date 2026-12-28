# ---------------------------------------------------------------------------
# `Beam` and `BeamParams`, bounded initialization, particle tunes,
# phase-space reset, execution policies and workers, the counter RNG and the
# stream registry, live masks and masked statistics, the constants. Peeled
# from `legacy.jl` on 2026-12-05 by `test/move_testsets.jl` for stage 2 of
# the parallel gate (owner decision 2 of
# docs/history/owner_decisions_2026_12_05.md). Selectable alone through
# `only=beam_core`.
# ---------------------------------------------------------------------------

@testset "Counter RNG smoke tests" begin
    philox1 = [counter_normal(0x12345678, 3, 9, i, 1, Float64) for i in 1:1000]
    philox2 = [counter_normal(0x12345678, 3, 9, i, 1, Float64) for i in 1:1000]
    another_component = [
        counter_normal(0x12345678, 3, 9, i, 2, Float64) for i in 1:1000
    ]
    uniforms = [counter_uniform01(0x12345678, 3, 9, i, 1, Float64) for i in 1:1000]

    @test philox1 == philox2
    @test philox1 != another_component
    @test all(isfinite, philox1)
    @test all(value -> 0.0 < value < 1.0, uniforms)

    @test Octopus._uniform_open01(UInt64(0), Float64) == 2.0^-53
    @test Octopus._uniform_open01(typemax(UInt64), Float64) == prevfloat(1.0)
    @test Octopus._uniform_open01(UInt64(0), Float32) == 2.0f0^-24
    @test Octopus._uniform_open01(typemax(UInt64), Float32) == prevfloat(1.0f0)
    @test all(UInt64(0):(UInt64(1) << 23) - UInt64(1)) do bits
        value = Octopus._uniform_open01(bits << 41, Float32)
        0.0f0 < value < 1.0f0
    end
end
# An in-line hook that does nothing but cut the task's line into two segments.
struct _NoopLineObserver <: Octopus.AbstractBeamObserver end
Octopus.observe!(::_NoopLineObserver, ctx::Octopus.TrackingContext, rep) = nothing

@testset "The counter RNG refuses by name a type it cannot draw: the draws, a counter-RNG Beam and a drawing element" begin
    # Plan step 9, the ledger row "The counter RNG recurses for BigFloat" (found by the rounding
    # triage, 2026-12-08; evidence docs/history/rounding_triage_2026_12_08_evidence/rng_big.jl):
    # `octopus_uniform01`'s forwarding method took every AbstractFloat and, given a UInt8 method
    # code and a type with no specialised method, called itself, so a BigFloat or Float16 draw
    # died of a StackOverflowError (79984 identical frames) -- a BigFloat beam through the
    # radiation element's excitation or a noise rule, and a Gaussian `Beam(n, backend, BigFloat)`
    # drawn from the counter RNG; the sibling draws (`counter_uniform01`, `splitmix_uniform01`
    # and their normals) died of a MethodError naming no cause. The owner's decision of
    # 2026-12-08: a refusal by name, not a widened draw.
    #
    # A StackOverflowError escapes `try` in the task it happens in on Julia 1.12 (measured: it
    # killed the probe script through a `try`), so every call runs in a spawned task whose
    # failure `fetch` reports: the unfixed tree records failures here instead of losing the file.
    refusal_of(f) = let task = Threads.@spawn f()
        try
            fetch(task)
            nothing
        catch err
            err isa TaskFailedException ? task.result : err
        end
    end
    message(err) = err isa Exception ? sprint(showerror, err) : repr(err)
    supported = (Float32, Float64)
    @testset "the supported set is the uniform map's methods" begin
        # The refusals name `_COUNTER_RNG_FLOAT_TYPES`; a type gains a draw by gaining a
        # `_uniform_open01` method, so the tuple is pinned to those methods both ways.
        @test Set(Octopus._COUNTER_RNG_FLOAT_TYPES) == Set(supported)
        @test Set(Octopus._COUNTER_RNG_FLOAT_TYPES) ==
              Set(m.sig.parameters[3].parameters[1] for m in methods(Octopus._uniform_open01))
    end
    for T in supported
        @test Octopus.octopus_uniform01(UInt64(7), :philox, 0, UInt64(11), 1, 1, T) isa T
        @test Octopus.octopus_normal(UInt64(7), Octopus.RNG_SPLITMIX, 0, UInt64(11), 1, 1, T) isa T
    end

    # (a) Every draw entry taking a type refuses one it cannot draw, by name, with the
    # supported types and the remedy; the method code and its symbol spelling alike.
    for T in (BigFloat, Float16)
        draws = Pair{String,Function}[]
        for method in (Octopus.RNG_PHILOX, Octopus.RNG_SPLITMIX, :philox, :splitmix)
            push!(draws,
                "octopus_uniform01 $(repr(method))" => () -> Octopus.octopus_uniform01(UInt64(7), method, 0, UInt64(11), 1, 1, T),
                "octopus_normal_pair $(repr(method))" => () -> Octopus.octopus_normal_pair(UInt64(7), method, 0, UInt64(11), 1, 1, T),
                "octopus_normal $(repr(method))" => () -> Octopus.octopus_normal(UInt64(7), method, 0, UInt64(11), 1, 1, T))
        end
        push!(draws,
            "counter_uniform01" => () -> counter_uniform01(UInt64(7), 0, UInt64(11), 1, 1, T),
            "splitmix_uniform01" => () -> Octopus.splitmix_uniform01(UInt64(7), 0, UInt64(11), 1, 1, T),
            "counter_normal_pair" => () -> Octopus.counter_normal_pair(UInt64(7), 0, UInt64(11), 1, 1, T),
            "splitmix_normal_pair" => () -> Octopus.splitmix_normal_pair(UInt64(7), 0, UInt64(11), 1, 1, T),
            "counter_normal" => () -> counter_normal(UInt64(7), 0, UInt64(11), 1, 1, T),
            "splitmix_normal" => () -> Octopus.splitmix_normal(UInt64(7), 0, UInt64(11), 1, 1, T))
        for (entry, draw) in draws
            @testset let draw_type = T, entry = entry
                err = refusal_of(draw)
                @test err isa ArgumentError
                text = message(err)
                @test occursin("counter RNG", text)
                @test occursin(string(T), text)
                @test all(S -> occursin(string(S), text), supported)
                @test occursin("Float64 or Float32", text)
            end
        end
    end
    # The fix's neighbours: a misspelt method is refused as a method before its type is judged,
    # and a method given as an Int is not called a type problem (it matches no method, as it
    # matched no `rng_method_code` before the fix).
    err = refusal_of(() -> Octopus.octopus_uniform01(UInt64(7), :mersenne, 0, UInt64(11), 1, 1, BigFloat))
    @test err isa ArgumentError && occursin("unknown RNG method", message(err))
    @test refusal_of(() -> Octopus.octopus_uniform01(UInt64(7), 1, 0, UInt64(11), 1, 1, Float64)) isa MethodError

    # (b) A Gaussian Beam drawn from the counter RNG in such a type is refused by name on
    # both entry points BEFORE the stream is taken (the counter does not move; "A refused
    # Beam has drawn nothing"), and the remedies it prints run: the explicit generator it
    # names, and the beam in Float64.
    for T in (BigFloat, Float16), second in (CPUThreadsExecutionPolicy(), CPUThreadsBackend)
        @testset let draw_type = T, second = second
            counter = Octopus._GLOBAL_RNG_ID_COUNTER[]
            err = refusal_of(() -> Beam(4, second, T))
            @test err isa ArgumentError
            text = message(err)
            @test occursin("Beam", text) && occursin(string(T), text)
            @test all(S -> occursin(string(S), text), supported)
            @test occursin("rng = Random.Xoshiro(seed)", text)
            @test Octopus._GLOBAL_RNG_ID_COUNTER[] == counter
            @test eltype(Beam(4, second, T; rng=Random.Xoshiro(20261208)).rep.x) === T
            @test eltype(Beam(4, second, Float64).rep.x) === Float64
        end
    end

    # (c) A BigFloat beam through a drawing element on the CPU meets a named refusal by every
    # route that reaches a draw, and since plan step 9 part (c) (the owner's answer 4 of
    # 2026-12-09) every route refuses BEFORE any element is tracked, from the derived property
    # `_counter_draw_type` (`_refuse_undrawable_counter_draws`): the beam is bit for bit the beam
    # given on every route, and a task's turn-level actions have not run. Until then the refusal
    # fired inside the draw, and on a line tracked in more than one pass the elements before the
    # drawing one had moved the beam (pinned so here from plan step 9 to part (c)).
    beam_of(::Type{T}) where {T} = Phase6DRep(ntuple(d -> T[T(1.0e-4) * d * i for i in 1:8], 6)...)
    snapshot(rep) = Tuple(copy(a) for a in coordinate_arrays(rep))
    unchanged(rep, saved) = all(map(isequal, coordinate_arrays(rep), saved))
    radiation(::Type{T}) where {T} = LumpedRadSpec{T}(; damping_turns=(4000.0, 4000.0, 2000.0),
        beta=(0.8, 0.072, 90.0), alpha=(0.0, 0.0, 0.0), emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.0))
    policy = CPUThreadsExecutionPolicy()
    function refused_by_name(err)
        text = message(err)
        return err isa ArgumentError && occursin("counter RNG", text) && occursin("BigFloat", text) &&
               occursin("Float64 or Float32", text)
    end
    refused_before(err) = refused_by_name(err) && occursin("before any element is tracked", message(err))
    # - a task over a short line, and the fused bare `track!` (a line up to
    #   `_HOST_FUSION_LIMIT` ops): the beam given;
    rep = beam_of(BigFloat)
    saved = snapshot(rep)
    @test refused_before(refusal_of(() -> execute!(TrackingTask((DriftSpec{BigFloat}(; L=0.5), radiation(BigFloat));
                                                                policy=policy), rep; turns=2)))
    @test unchanged(rep, saved)
    element = compile_runtime(radiation(BigFloat))
    rep = beam_of(BigFloat)
    @test refused_before(refusal_of(() -> track!(rep, (element,), 2; policy=policy, context=TrackingContext())))
    @test unchanged(rep, saved)
    # A source draws in Float64 even on a BigFloat cavity. The element's
    # own counter consumer (radiation above) remains subject to preflight.
    noisy = ThinRFCavitySpec{BigFloat}(197.0e6; strength=1.0e-4*(1+WhiteNoise(5e-3;rng_id=9120100,lane=2)),
                                        gamma0=reference_gamma(51.1e6,0.511e6))
    rep = beam_of(BigFloat)
    @test execute!(TrackingTask((DriftSpec{BigFloat}(; L=0.5), noisy);policy),rep;turns=2) === rep
    @test !unchanged(rep,saved) && all(a -> all(isfinite,a),coordinate_arrays(rep))
    # - a line longer than `_HOST_FUSION_LIMIT` tracks element by element: refused before the
    #   upstream elements move the beam (on 362b5f2 the beam the upstream elements alone give);
    drift = compile_runtime(DriftSpec{BigFloat}(; L=0.5))
    upstream = ntuple(_ -> drift, Octopus._HOST_FUSION_LIMIT + 2)
    rep = beam_of(BigFloat)
    @test refused_before(refusal_of(() -> track!(rep, (upstream..., element), 1; policy=policy,
                                                 context=TrackingContext())))
    @test unchanged(rep, saved)                                                       # was moved
    # ... and through a wrapper the walk descends (the drawing element inside a kept-whole line).
    rep = beam_of(BigFloat)
    @test refused_before(refusal_of(() -> track!(rep, (drift, Octopus.CompositeLine((drift, element))), 1;
                                                 policy=policy, context=TrackingContext())))
    @test unchanged(rep, saved)
    # - and so does a TASK over such a line (plan step 9, review lead R1-5; reviewer probe p2):
    #   the beam given, and the turn's task-level actions not run (on 362b5f2: moved, and one
    #   action run).
    calls = Ref(0)
    rep = beam_of(BigFloat)
    long_task = TrackingTask((ntuple(_ -> DriftSpec{BigFloat}(; L=0.5), Octopus._HOST_FUSION_LIMIT + 2)...,
                              radiation(BigFloat)); policy=policy, hooks=(_CountingTurnAction(calls),))
    @test refused_before(refusal_of(() -> execute!(long_task, rep; turns=2)))
    @test unchanged(rep, saved)                                                       # was moved
    @test calls[] == 0                                                                # was 1
    #   A short line an in-line hook cuts into two segments: the beam given (on 362b5f2 the
    #   first segment's drift had moved it).
    rep = beam_of(BigFloat)
    @test refused_before(refusal_of(() -> execute!(TrackingTask((DriftSpec{BigFloat}(; L=0.5),
                                                                 ScheduledObserver(_NoopLineObserver()),
                                                                 radiation(BigFloat)); policy=policy), rep; turns=2)))
    @test unchanged(rep, saved)                                                       # was moved
    #   The strong-strong twin: refused before either beam moves, naming the beam's line.
    mkss(T) = Beam(8, policy, T; rng=Random.Xoshiro(20261209), beta=(0.55, 0.056, 12.7), alpha=(0.0, 0.0, 0.0),
                   emit=(1.0e-8, 1.0e-9, 1.0e-6), charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=1.0e10)
    b1, b2 = mkss(BigFloat), mkss(BigFloat)
    s1, s2 = snapshot(b1.rep), snapshot(b2.rep)
    ip = StrongStrongCollision(:ip)
    err = refusal_of(() -> execute!(StrongStrongTask((DriftSpec{BigFloat}(; L=0.5), ip), (DriftSpec{BigFloat}(; L=0.5),
                                                     radiation(BigFloat), ip)), b1, b2; turns=1))
    @test refused_before(err) && occursin("in beam 2's line", message(err))
    @test unchanged(b1.rep, s1) && unchanged(b2.rep, s2)
    # - a damping-only radiation element draws nothing (the derived property, not the
    #   `rng_consumer` metadata the kind declares): it tracks a BigFloat beam on every route.
    damping = LumpedRadSpec{BigFloat}(; damping_turns=(4000.0, 4000.0, 2000.0), beta=(0.8, 0.072, 90.0),
                                      alpha=(0.0, 0.0, 0.0))
    @test !Octopus._lumped_rad_draws(compile_runtime(damping)) &&
          Octopus.ELEMENT_META_BY_KIND[:lumped_radiation].rng_consumer !== nothing
    rep = beam_of(BigFloat)
    execute!(TrackingTask((ntuple(_ -> DriftSpec{BigFloat}(; L=0.5), Octopus._HOST_FUSION_LIMIT + 2)..., damping);
                          policy=policy), rep; turns=2)
    @test !unchanged(rep, saved) && all(a -> all(isfinite, a), coordinate_arrays(rep))
    # The remedy the refusal prints, run as printed: the beam and its line in Float64 track.
    rep = beam_of(Float64)
    execute!(TrackingTask((DriftSpec{Float64}(; L=0.5), radiation(Float64)); policy=policy), rep; turns=2)
    @test all(a -> all(isfinite, a), coordinate_arrays(rep))
    @test !unchanged(rep, snapshot(beam_of(Float64)))
end
@testset "A drawing element on a beam type the counter RNG cannot draw is refused before the first element runs: the derived draws property against what each registered kind and turn rule does in BigFloat (plan step 9 part (c), the owner's answer 4)" begin
    # The coverage tripwire of `_counter_draw_type` (src/track/phase6d_track.jl): the derived
    # property is compared with BEHAVIOUR, independently of it -- every registered kind's runtime
    # example (`_runtime_example_rows`, the registry's rows) tracked one particle in BigFloat
    # through its context call, and every concrete turn-rule type (`_concrete_octopus_subtypes`)
    # realised in BigFloat: an object "draws" when that throws the counter RNG's refusal by name.
    # A drawing kind or rule that the property does not answer fails here.
    O = Octopus
    ctx = TrackingContext(; seed=20261209)
    counter_refusal(f) = try
        Logging.with_logger(Logging.NullLogger()) do
            f()
        end
        false
    catch err
        err isa ArgumentError && occursin("the counter RNG draws", sprint(showerror, err))
    end
    coords = big.((1.0e-4, 0.0, 1.0e-4, 0.0, 1.0e-3, 1.0e-4))
    rows = 0
    for (k, meta) in sort!(collect(O.ELEMENT_META_BY_KIND); by=first), row in O._runtime_example_rows(meta)
        row.spec === nothing && continue
        rt = Logging.with_logger(Logging.NullLogger()) do
            compile_runtime(row.spec, row.method)
        end
        rows += 1
        derived = O._first_undrawable((rt,), BigFloat) !== nothing
        observed = counter_refusal(() -> O.fusedTrack(ctx, rt, 1, coords...))
        @testset let kind = k, method = nameof(typeof(row.method)), runtime = nameof(typeof(rt))
            @test derived == observed
            # The beam types the counter RNG draws are never refused: the property's answer is
            # the beam's type, judged against `_COUNTER_RNG_FLOAT_TYPES` itself.
            @test all(T -> O._first_undrawable((rt,), T) === nothing, O._COUNTER_RNG_FLOAT_TYPES)
        end
    end
    @test rows >= length(O.ELEMENT_META_BY_KIND)
    # The registry's radiation examples draw nothing (none gives an emittance); an exciting one
    # under each method, the same comparison (anti-vacuity: the drawing branch is reached).
    for method in (Radiation6DMap(), Diffusion6DMap(), Damping6DMap())
        rt = Logging.with_logger(Logging.NullLogger()) do
            compile_runtime(LumpedRadSpec(; damping_turns=(4000.0, 4000.0, 2000.0), beta=(0.8, 0.072, 90.0),
                                          alpha=(0.0, 0.0, 0.0), emit=(1.0e-8, 1.0e-9, 1.0e-5)), method)
        end
        derived = O._first_undrawable((rt,), BigFloat) !== nothing
        @testset let tracking_method = nameof(typeof(method))
            @test derived == counter_refusal(() -> O.fusedTrack(ctx, rt, 1, coords...))
            @test derived == !(method isa Damping6DMap)
        end
    end
    # The plan reads the live source types. Spectral tables are already
    # synthesised and an expression never draws in its element's precision.
    sources = (WhiteNoise(1e-3;rng_id=9120101),PinkNoise(1e-3;rng_id=9120102),
               CorrelatedNoise([1.0 0.0;0.0 1.0];rng_id=9120104, lanes=(1,2)),
               RandomWalk(1e-3;rng_id=9120105),OrnsteinUhlenbeck(1e-3,2.;rng_id=9120106),
               SpectralNoise(1e-4,(1/64,0.5),:flat;rng_id=9120103,turns=64))
    @test Set(Base.unwrap_unionall(typeof(v.source)).name.wrapper for v in sources) ==
          Set(Base.unwrap_unionall(t).name.wrapper for t in O._concrete_octopus_subtypes(O._TurnNoise))
    for v in sources
        src = v.source
        @test O._counter_draw_type(src,BigFloat) === (src isa O._SpectralNoise ? nothing : Float64)
        if O._is_turn_generator(src)
            @test_throws "runs in order" turn_value(v,1)
        else
            @test !counter_refusal(() -> turn_value(v,1))
        end
        for dx in (0.0,1e-6)
            spec = ThinCrabCavitySpec{1,BigFloat}(197e6;phase=(v[1],),x_offset=dx)
            t = TrackingTask((spec,))
            ops = O._physics_line(O._runtime_entries(t))
            @test O._first_undrawable(ops,BigFloat) === nothing
            @test only(O._turn_plan(t).row.sources) === src
            if O._is_turn_generator(src)
                # An unowned plan has no history. Step its source directly.
                row = O._turn_plan(t).row
                values, _ = O._generator_step(only(row.inputs), row, 0, nothing)
                @test only(values) isa Float64 && isfinite(only(values))
            else
                @test !counter_refusal(() -> O._refresh_plan!(O._turn_plan(t),nothing,1))
            end
        end
    end
end
@testset "The 256-bit reference's draw seam: inside _with_exact_reference(T) a BigFloat draw is the arm's, widened exactly, and the CPU route's workers see it; outside both refusals stand (the rounding simplification batch, unit U2)" begin
    # docs/design/rounding_simplification.md, section 3 (the drawing kinds). `_DRAW_SHADOW` (src/math/counter_rng.jl) is
    # a ScopedValue set by `_with_exact_reference` only. Red on 3962dce: a BigFloat line holding the radiation element's
    # excitation was refused by the preflight (and the draw) with no way through, so the drawing rows had no reference.
    O = Octopus
    seed, id = UInt64(20261211), UInt64(9_121_201)
    for S in (Float64, Float32)
        @testset let shadow = S
            O._with_exact_reference(S) do
                @test O._DRAW_SHADOW[] === S
                for (t, p, c) in ((0, 1, 1), (3, 17, 2), (1 << 40, 5, 6))
                    @test O.octopus_normal(seed, :philox, t, id, p, c, BigFloat) == BigFloat(O.octopus_normal(seed, :philox, t, id, p, c, S))
                    @test O.octopus_uniform01(seed, O.RNG_SPLITMIX, t, id, p, c, BigFloat) ==
                          BigFloat(O.octopus_uniform01(seed, O.RNG_SPLITMIX, t, id, p, c, S))
                    @test O.octopus_normal_pair(seed, :philox, t, id, p, c, BigFloat) ==
                          BigFloat.(O.octopus_normal_pair(seed, :philox, t, id, p, c, S))
                end
            end
        end
    end
    # outside the scope both refusals stand (the derived draws property above reads them unchanged)
    refused(f) = try
        f(); false
    catch err
        err isa ArgumentError && occursin("the counter RNG draws", sprint(showerror, err))
    end
    @test O._DRAW_SHADOW[] === nothing
    @test refused(() -> O.octopus_normal(seed, :philox, 0, id, 1, 1, BigFloat))
    @test refused(() -> O.octopus_uniform01(seed, O.RNG_PHILOX, 0, id, 1, 1, BigFloat))
    rad = LumpedRadSpec(; damping_turns=(4000.0, 4000.0, 2000.0), beta=(0.8, 0.072, 90.0), alpha=(0.0, 0.0, 0.0),
                        emit=(1.0e-8, 1.0e-9, 1.0e-5), rng_id=9_121_202)
    op = compile_runtime(O._with_numeric_type(rad, BigFloat))
    beam(n) = Phase6DRep((BigFloat.(a) for a in coordinate_arrays(O._contract_default_initial_rep(n, Float64)))...)
    @test refused(() -> track!(beam(4), (op,), 1))
    # a task created before the scope is entered does not see it (a ScopedValue is captured at task creation): the
    # seam's hazard, and why every worker must be spawned inside it
    early = @task O._DRAW_SHADOW[]
    @test O._with_exact_reference(Float64) do
        schedule(early); fetch(early)
    end === nothing
    # inside the scope the BigFloat line tracks on the CPU route, whose workers are spawned inside it; the result is
    # independent of the worker count (thread-count invariance) and each draw is the arm's: the BigFloat run and the
    # Float64 run of the same beam differ by the kernel's rounding only (the draw is keyed on turn, particle and
    # component, and drawn in Float64 by both)
    n = 64
    runs = Dict{Int,Any}()
    for threads in unique((1, min(4, Threads.nthreads())))
        rep = beam(n)
        setprecision(BigFloat, 256) do
            O._with_exact_reference(Float64) do
                set_global_rng!(seed=20261211)
                track!(rep, (op,), 2; policy=CPUThreadsExecutionPolicy(threads=threads))
            end
        end
        runs[threads] = rep
    end
    Threads.nthreads() >= 4 || @test_skip "fewer than four threads: the draw seam's worker-scope check ran on $(Threads.nthreads())"
    @test all(coordinate_arrays(runs[1]) .== coordinate_arrays(runs[maximum(keys(runs))]))
    rep64 = O._contract_default_initial_rep(n, Float64)
    set_global_rng!(seed=20261211)
    track!(rep64, (compile_runtime(rad),), 2; policy=CPUThreadsExecutionPolicy(threads=1))
    moved = maximum(abs(Float64(runs[1].px[i]) - rep64.px[i]) for i in 1:n)
    scale = maximum(abs, rep64.px)
    @test moved <= 16 * eps(scale)          # a draw of its own would move px by the excitation's size, ~1e-6 of it
    @test maximum(abs(rep64.px[i] - O._contract_default_initial_rep(n, Float64).px[i]) for i in 1:n) > 1.0e-3 * scale
end
@testset "a torn coordinate record is reported, not mis-framed" begin
    # The compact format is `UInt32(n)` then `6n` Float64s, with no framing and
    # no per-record length, so a partial write mis-frames EVERY later record: a
    # sequential reader takes the next header out of the middle of the truncated
    # one and returns plausible garbage. The `.lum` twin got torn-last-line
    # handling in F1; this format cannot without a format change that would
    # invalidate every committed archive (2026-08-05_b audit, U7-13). What is
    # possible is checking the declared count against the bytes remaining.
    rep = Phase6DRep(collect(1.0:5.0), collect(1.0:5.0), collect(1.0:5.0),
                     collect(1.0:5.0), collect(1.0:5.0), collect(1.0:5.0))
    path = tempname()
    write_beam_coordinates(path, rep; append = false)
    write_beam_coordinates(path, rep)
    @test length(read_beam_coordinates(path; record = 0)) == 5
    @test length(read_beam_coordinates(path; record = 1)) == 5
    open(path, "r+") do io
        truncate(io, filesize(io) - 100)          # tear the second record
    end
    @test_throws ArgumentError read_beam_coordinates(path; record = 1)
    err = try
        read_beam_coordinates(path; record = 1); nothing
    catch e
        e
    end
    # The message must name the record, or it does not help anyone truncate.
    @test occursin("record 1", sprint(showerror, err))
    @test occursin("TORN", sprint(showerror, err))
    # Records BEFORE the tear are still readable: the guard reports the break,
    # it does not refuse the whole file.
    @test length(read_beam_coordinates(path; record = 0)) == 5
    rm(path; force = true)
end
@testset "write_beam_coordinates refuses npart beyond the count; a record past the end and mixed coordinate arrays are refused by name" begin
    # 2026-10-18 audit F-188/U27-4 and F-190/U27-8. `write_beam_coordinates(io,
    # rep; npart=5)` on two particles wrote a 2-particle record and returned 2
    # with no signal (`min(npart, length)`), where its twin
    # `CoordinateSnapshotObserver` refuses the same request by name; a `record`
    # index past the last record died in a bare EOFError, a negative one read
    # record 0 under another name, and six coordinate arrays of two types met
    # a MethodError. Red on da40d39 at each of the four.
    rep = Phase6DRep([1.0, 2.0], [3.0, 4.0], [5.0, 6.0], [7.0, 8.0], [9.0, 10.0], [11.0, 12.0])
    io = IOBuffer()
    err = try; write_beam_coordinates(io, rep; npart=5); nothing catch e; e end
    @test err isa ArgumentError && occursin("npart 5", err.msg) && occursin("2", err.msg)
    @test position(io) == 0                       # nothing was written before the refusal
    @test_throws ArgumentError write_beam_coordinates(io, rep; npart=-1)
    @test write_beam_coordinates(io, rep; npart=1) == 1   # a request the beam can fill is written as asked
    @test take!(io) == vcat(reinterpret(UInt8, [UInt32(1)]),
                            reinterpret(UInt8, [1.0, 3.0, 5.0, 7.0, 9.0, 11.0]))
    path = tempname()
    @test_throws ArgumentError write_beam_coordinates(path, rep; npart=3)
    @test filesize(path) == 0                     # the path form opens before it writes; nothing landed
    write_beam_coordinates(path, rep; append=false)
    @test write_beam_coordinates(path, rep) == 2  # two records now
    err = try; read_beam_coordinates(path; record=2); nothing catch e; e end
    @test err isa ArgumentError && occursin("record 2", err.msg) && occursin("2 record", err.msg)
    @test_throws ArgumentError read_beam_coordinates(path; record=-1)
    @test length(read_beam_coordinates(path; record=1)) == 2   # the last record is still read
    write(path, UInt8[])
    err = try; read_beam_coordinates(path); nothing catch e; e end
    @test err isa ArgumentError && occursin("empty", err.msg)
    rm(path; force=true)
    err = try; Phase6DRep(zeros(2), zeros(Float32, 2), zeros(2), zeros(2), zeros(2), zeros(2)); nothing catch e; e end
    @test err isa ArgumentError && occursin("Vector{Float32}", err.msg) && occursin("Vector{Float64}", err.msg)
end
@testset "random Beam refuses non-AbstractFloat on BOTH entry points" begin
    # 2026-08-05_b audit, U14-5: the U15-7 directed refusal was added to the
    # policy overload only. The docstring advertises `CPUThreadsBackend` and
    # `CUDABackend` as second arguments too, and that is a SEPARATE method
    # rather than a forwarding wrapper -- so the deep MethodError the refusal
    # exists to prevent was still reachable through the documented signature.
    for second in (CPUThreadsExecutionPolicy(), CPUThreadsBackend)
        @test_throws ArgumentError Beam(4, second, Rational{Int})
        err = try
            Beam(4, second, Rational{Int}); nothing
        catch e
            e
        end
        @test occursin("AbstractFloat coordinate type", sprint(showerror, err))
    end
    # Still constructs for the types it is supposed to accept -- and the
    # coordinate type argument is honoured, not merely tolerated. (`eltype` of
    # the representation, not `numeric_type`: the latter has a generic Float64
    # fallback for anything that is not an `ElementSpec`, so it would pass here
    # no matter what the beam actually held.)
    @test eltype(Beam(4, CPUThreadsBackend, Float32).rep.x) === Float32
    @test eltype(Beam(4, CPUThreadsExecutionPolicy(), Float32).rep.x) === Float32
end
@testset "Beam refuses sigma with emit and a second spelling of the coupling coefficients, by name" begin
    # 2026-10-18 audit F-185/U27-1. `emit` silently overrode a non-default
    # `sigma` (requested 1e-3, built 1e-4, no warning) and `C` overrode `R`
    # and `coupling` through a pure precedence chain. A silently ignored
    # non-default request is a defect (AGENTS.md); two spellings of one truth
    # are reconciled by construction (`k1` with a nonzero `kn[2]` throws), so
    # both pairs are refused with the keywords named. Every refusal below
    # constructed silently on da40d39.
    refusal(f) = (err = try; f(); nothing catch e; e end;
                  (err, err === nothing ? "" : sprint(showerror, err)))
    rid = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)
    mk(; kw...) = Beam(2000, CPUThreadsBackend; beta=(1.0, 1.0, 1.0), rng_id=rid, kw...)
    err, msg = refusal(() -> mk(sigma=(1.0e-3, 1.0e-3, 1.0e-3), emit=(1.0e-8, 1.0e-8, 1.0e-8)))
    @test err isa ArgumentError
    # Since the API cleanup (owner decision 6, 2026-12-05) the keyword `sigma` is refused by name whatever
    # stands beside it, so the pair's "not both" refusal became the removal's.
    @test occursin("the `Beam` keyword `sigma` was removed in the API cleanup", msg) && occursin("emit = sigma .^ 2 ./ beta", msg)
    # The policy entry point forwards the keywords and refuses the same way.
    @test_throws ArgumentError Beam(16, CPUThreadsExecutionPolicy();
                                    sigma=(1.0e-3, 1.0e-3, 1.0e-3), emit=(1.0e-8, 1.0e-8, 1.0e-8))
    # Either alone acts: the rms is the one asked for. The coordinates are
    # standardized to unit rms before scaling, so this is a rounding-level
    # statement (1e-12 relative), not a sampling one; on da40d39 the first
    # line read 1e-4 when `emit` was given beside it.
    @test beam_statistics(mk(emit=(1.0e-3, 1.0e-3, 1.0e-3) .^ 2)).rms[1] ≈ 1.0e-3 rtol=1.0e-12
    @test beam_statistics(mk(emit=(1.0e-8, 1.0e-8, 1.0e-8))).rms[1] ≈ 1.0e-4 rtol=1.0e-12
    # The coupling coefficients: `coupling`, `R` and `C` name the same four
    # numbers. Two of them together are refused; each alone builds the same
    # beam bit for bit (same seed, same stream, same map), and that one acts.
    r = (0.1, 0.0, 0.0, 0.0)
    for kw in ((; coupling=r, R=(0.5, 0.0, 0.0, 0.0)), (; coupling=r, C=(0.5, 0.0, 0.0, 0.0)),
               (; R=r, C=(0.5, 0.0, 0.0, 0.0)), (; coupling=r, R=r, C=r))
        err, msg = refusal(() -> mk(; kw...))
        @test err isa ArgumentError
        @test all(k -> occursin(string(k), msg), keys(kw))
    end
    a, b, c = (coordinate_arrays(mk(; kw...)) for kw in ((; coupling=r), (; R=r), (; C=r)))
    @test a == b == c
    @test beam_statistics(mk(; coupling=r)).covariance[1, 3] != 0.0
    # An explicit all-zero `coupling` is the default and contradicts nothing.
    @test mk(; coupling=(0.0, 0.0, 0.0, 0.0), R=r) isa Beam
end
@testset "A refused Beam has drawn nothing: every keyword is checked before the stream is taken" begin
    # 2026-10-18 audit F-187/U27-3. The draw (`_standard_gaussian_rep`, which
    # takes or claims the stream id and allocates 6N normals) ran before the
    # Twiss, coupling and offset keywords were validated, so a construction
    # refused for `beta=(1.0, 2.0)` had consumed an automatic stream (counter
    # 1 -> 2 across the refusal) and shifted every later auto-assigned
    # consumer; through the policy entry point the policy had been activated
    # too. Now every keyword is validated first, the policy activated next
    # and the draw comes last. Red on da40d39: the automatic sequence advanced
    # by one per refusal, the explicit id was held, `cutoff=-1.0` constructed
    # a clamped-to-garbage beam silently, `seed=-1` died in an InexactError
    # and `rng_id=1.5` in a MethodError.
    would_be = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1)   # what the next automatic consumer receives
    bad = ((; beta=(1.0, 2.0)), (; alpha=(1.0, 2.0, 3.0, 4.0)), (; sigma=(1.0e-3,)),
           (; emit=(1.0e-8, 1.0e-8)), (; eta=(1.0, 0.0, 0.0)), (; zeta=(1.0,)),
           (; coupling=(0.1, 0.0)), (; initial_offset=(1.0, 2.0)),
           (; cutoff=-1.0), (; cutoff=0), (; seed=-1), (; rng_id=-3),
           (; optics=(1.0, 1.0, 1.0)))                                                 # 2026-11-21: optics must be a LinearOptics
    for kw in bad
        err = try; Beam(10, CPUThreadsBackend; kw...); nothing catch e; e end
        @test err isa ArgumentError
        # Directed: the message names the keyword.
        @test err isa ArgumentError && occursin(string(only(keys(kw))), err.msg)
    end
    @test Octopus.next_rng_id!() == would_be        # the refusals took no automatic stream
    rid = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)
    for second in (CPUThreadsBackend, CPUThreadsExecutionPolicy())
        @test_throws ArgumentError Beam(10, second; rng_id=rid, beta=(1.0, 2.0))
        @test !Octopus._rng_id_held(rid)             # and no explicit one: a refused beam claims nothing
    end
    err = try; Beam(10, CPUThreadsBackend; rng_id=1.5); nothing catch e; e end
    @test err isa ArgumentError && occursin("rng_id", err.msg) && occursin("1.5", err.msg)
    # The checks that already preceded the draw still do.
    @test_throws ArgumentError Beam(0, CPUThreadsBackend)
    @test_throws ArgumentError Beam(10, CPUThreadsBackend; bogus=1)
    # A valid construction still claims its explicit stream, so the pins above
    # are not satisfied by a registry that records nothing.
    @test Beam(10, CPUThreadsBackend; rng_id=rid) isa Beam
    @test Octopus._rng_id_held(rid)
end
@testset "BeamParams keyword defaults are typed: any keyword may be omitted, in the typed and the untyped form" begin
    # Auditor item A-6 of the 2026-10-18 audit: the `@kwdef` defaults were
    # `zero(FloatT)`, and the untyped keyword method does not bind the type
    # parameter, so the documented `BeamParams(; charge, mc2, E0, r0, npart)`
    # worked only with all five keywords given and died with
    # `UndefVarError: FloatT` otherwise (four of five given failed, five
    # succeeded, the typed form worked). Red on da40d39 at the first line.
    p = BeamParams(; charge=1.0, E0=275.0e9)
    @test p isa BeamParams{Float64}
    @test (p.charge, p.mc2, p.E0, p.r0, p.npart) === (1.0, 0.0, 275.0e9, 0.0, 0.0)
    @test BeamParams() === BeamParams{Float64}(0.0, 0.0, 0.0, 0.0, 0.0)
    # The untyped form promotes its keywords over a Float64 floor and never
    # narrows -- the precision rule every element kind follows -- so integers
    # and Float32 land on Float64; the typed form converts to its parameter.
    @test BeamParams(; charge=1, npart=10) === BeamParams{Float64}(1.0, 0.0, 0.0, 0.0, 10.0)
    @test BeamParams(; mc2=1.0f0) isa BeamParams{Float64}
    q = BeamParams{Float32}(; npart=10)
    @test q isa BeamParams{Float32} && q.npart === 10.0f0 && q.charge === 0.0f0
    # The five-keyword and the positional forms are unchanged.
    @test BeamParams{Float64}(charge=1.0, mc2=2.0, E0=3.0, r0=4.0, npart=5.0) ===
          BeamParams(1.0, 2.0, 3.0, 4.0, 5.0) ===
          BeamParams(; charge=1.0, mc2=2.0, E0=3.0, r0=4.0, npart=5.0)
    # Through a Beam the flat keywords spell a reference, all three together
    # (API migration stage 4, amendment 24): the partial set this probe built
    # until then (charge and E0, mc2 left at 0) is refused by name with both
    # remedies, before anything is drawn. A coordinate-only beam carries the
    # particle count as its default population.
    m = try; Beam(8, CPUThreadsBackend; charge=-1.0, E0=10.0e9); "ACCEPTED"; catch err; sprint(showerror, err); end
    @test occursin("spell the beam's reference all three together", m) && occursin("given without `mc2`", m) &&
          occursin("reference = ReferenceParticle(...)", m) && occursin("coordinate-only", m) && occursin("kbb1 =", m)
    b = Beam(8, CPUThreadsBackend)
    @test Octopus._beam_scalars(b) === BeamParams{Float64}(0.0, 0.0, 0.0, 0.0, 8.0) && !b.npart_given
end
# [REF-1] Reference particle batch, unit 1: `Beam(; reference = ReferenceParticle)` in place of
# charge, mc2, E0, documented on the constructor beside the three keywords it replaces (the option
# schema enumerates the receipt-bearing draw options, not the beam's physics), with the consumer-boundary test.

@testset "Reference particle: Beam takes the reference in place of charge, mc2 and E0" begin
    # Reference-particle batch, unit 1 (design docs/design/machine_description.md
    # D12): `Beam(; reference = ReferenceParticle(...))` gives charge, mc2 and
    # E0 at once. The three flat keywords stay accepted; beside `reference`
    # they are refused by name before the draw, as the optics keywords are
    # beside `optics`. One funnel (`_beam_physics`; `_beam_params` before API migration stage 4) serves every constructor
    # form, so the identity is pinned on each call site: gaussian, uniform,
    # grid, through the backend tag and through the policy.
    old_seed, old_method = global_rng_seed(), global_rng_method()
    refusal(f) = (err = try; f(); nothing catch e; e end;
                  (err, err === nothing ? "" : sprint(showerror, err)))
    ref = ReferenceParticle(; charge=1, mc2=PMASS_EV, E0=275.0e9)
    other = ReferenceParticle(; charge=1, mc2=PMASS_EV, E0=100.0e9)
    rid = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)
    rid2 = Octopus._unheld_rng_id(rid + 1)
    lower = (-1.0e-3, -1.0e-4, -1.0e-3, -1.0e-4, -1.0e-2, -1.0e-3)
    upper = (1.0e-3, 1.0e-4, 1.0e-3, 1.0e-4, 1.0e-2, 1.0e-3)
    try
        set_global_rng!(seed=20261125, method=:philox)
        # The same beam twice under one seed and one stream: the flat spelling
        # (an Int charge, as scripts write it) and the reference. BeamParams is
        # an isbits struct, so `===` is the bit-for-bit comparison of every
        # field; the coordinate arrays are compared whole. npart stays flat on
        # both sides; r0 is derived on both (R3, 2026-11-26), the reference's
        # and the flat mc2's derivation being one expression.
        flat = Beam(256, CPUThreadsBackend; rng_id=rid, emit=(1.0e-3, 1.0e-3, 1.0e-2) .^ 2,
                    charge=1, mc2=PMASS_EV, E0=275.0e9, npart=1.0e11)
        viaref = Beam(256, CPUThreadsBackend; rng_id=rid, emit=(1.0e-3, 1.0e-3, 1.0e-2) .^ 2,
                      reference=ref, npart=1.0e11)
        @test Octopus._beam_scalars(viaref) === Octopus._beam_scalars(flat) && flat.reference == ref && flat.reference_spelling === :flat
        @test Octopus._beam_scalars(flat) === BeamParams{Float64}(1.0, PMASS_EV, 275.0e9, RE * ME0 / PMASS_EV, 1.0e11)   # non-trivial
        @test coordinate_arrays(viaref) == coordinate_arrays(flat)
        # Anti-vacuity: a reference of another energy changes the parameters
        # and nothing else (the reference never touches the draw).
        viaother = Beam(256, CPUThreadsBackend; rng_id=rid, emit=(1.0e-3, 1.0e-3, 1.0e-2) .^ 2,
                        reference=other, npart=1.0e11)
        @test Octopus._beam_scalars(viaother) !== Octopus._beam_scalars(flat) && Octopus._beam_scalars(viaother).E0 == 100.0e9
        @test coordinate_arrays(viaother) == coordinate_arrays(flat)
        # The typed form converts the reference's Float64 fields to the
        # coordinate type exactly as it converts the flat values.
        flat32 = Beam(64, CPUThreadsBackend, Float32; rng_id=rid, charge=1, mc2=PMASS_EV, E0=275.0e9)
        ref32 = Beam(64, CPUThreadsBackend, Float32; rng_id=rid, reference=ref)
        @test Octopus._beam_scalars(ref32) isa BeamParams{Float32} && Octopus._beam_scalars(ref32) === Octopus._beam_scalars(flat32)
        @test Octopus._beam_scalars(ref32).mc2 === Float32(PMASS_EV) && coordinate_arrays(ref32) == coordinate_arrays(flat32)
        # The policy form forwards the keyword (one funnel).
        @test Octopus._beam_scalars(Beam(64, CPUThreadsExecutionPolicy(threads=1); rng_id=rid, reference=ref)) ===
              Octopus._beam_scalars(Beam(64, CPUThreadsBackend; rng_id=rid, charge=1, mc2=PMASS_EV, E0=275.0e9))
        # The two bounded call sites of `_beam_physics`: the no-count grid form
        # (npart defaults to the derived count) and the uniform box.
        grid = Beam(CPUThreadsBackend; lower, upper, grid_size=(2, 2, 2, 2, 2, 2), reference=ref)
        @test Octopus._beam_scalars(grid) === BeamParams{Float64}(1.0, PMASS_EV, 275.0e9, RE * ME0 / PMASS_EV, 64.0)   # r0 derived from mc2 (R3, 2026-11-26)
        @test Octopus._beam_scalars(grid) === Octopus._beam_scalars(Beam(CPUThreadsExecutionPolicy(threads=1); lower, upper,
                                   grid_size=(2, 2, 2, 2, 2, 2), charge=1, mc2=PMASS_EV, E0=275.0e9))
        @test Octopus._beam_scalars(Beam(32, CPUThreadsBackend; distribution=:uniform, lower, upper, rng_id=rid2, reference=ref)) ===
              Octopus._beam_scalars(Beam(32, CPUThreadsBackend; distribution=:uniform, lower, upper, rng_id=rid2,
                   charge=1, mc2=PMASS_EV, E0=275.0e9))
        # Refusals, by name: each flat keyword beside `reference` (whatever its
        # value, the matching one included), a wrong type, and the unknown-
        # keyword message that must not list `reference` as unknown. The
        # automatic-stream device of "A refused Beam has drawn nothing": the
        # id the next automatic consumer receives is unchanged across them.
        would_be = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1)
        for kw in ((; charge=1), (; mc2=PMASS_EV), (; E0=1.0e9), (; charge=-1, E0=1.0e9))
            err, msg = refusal(() -> Beam(16, CPUThreadsBackend; reference=ref, kw...))
            @test err isa ArgumentError
            @test all(k -> occursin(string(k), msg), keys(kw)) && occursin("reference", msg)
        end
        err, msg = refusal(() -> Beam(16, CPUThreadsBackend; reference=(1.0, PMASS_EV, 275.0e9)))
        @test err isa ArgumentError && occursin("reference", msg) && occursin("ReferenceParticle", msg)
        err, msg = refusal(() -> Beam(16, CPUThreadsBackend; reference=ref, bogus=1))
        @test err isa ArgumentError && occursin("unknown Beam keyword(s): bogus.", msg)
        err, msg = refusal(() -> Beam(CPUThreadsBackend; lower, upper, grid_size=(2, 2, 2, 2, 2, 2),
                                      reference=ref, mc2=PMASS_EV))
        @test err isa ArgumentError && occursin("mc2", msg) && occursin("reference", msg)
        @test Octopus.next_rng_id!() == would_be        # the refusals took no automatic stream
        rid3 = Octopus._unheld_rng_id(rid2 + 1)
        @test_throws ArgumentError Beam(16, CPUThreadsExecutionPolicy(threads=1); rng_id=rid3, reference=ref, E0=1.0e9)
        @test !Octopus._rng_id_held(rid3)               # and no explicit one
        # The consumer boundary. A TrackingTask line holding a ring cavity
        # declared from the same reference (`reference_beta_gamma(ref)`)
        # compiles and tracks a beam built from `reference = ref`. The task's
        # `_validate_reference_chain` compares the cavities' declared gamma0
        # with one another and never reads the beam, so a beam of another
        # energy is NOT refused there (binding the two is the D12 compile-path
        # campaign, not this batch); the beam's charge, mc2 and E0 reach the
        # physics through ONE site today, the strong-strong kick scale
        # `_strong_strong_kbb1/2` (src/tasks/strongstrong/slicing.jl, run by
        # `_preflight_solver_kbb` before the first turn), pinned instead: the
        # reference-built beams give the flat beams' scale bit for bit, another
        # energy moves it by the energy ratio, and no energy is refused by name.
        b0, g0 = reference_beta_gamma(ref)
        line = (DriftSpec(L=1.0), ThinRFCavitySpec(400.0e6; strength=0.01, gamma0=g0), DriftSpec(L=1.0))
        task = TrackingTask(line)
        tracked = Beam(64, CPUThreadsExecutionPolicy(threads=1); rng_id=rid,
                       emit=(1.0e-3, 1.0e-3, 1.0e-2) .^ 2, reference=ref)
        before = deepcopy(coordinate_arrays(tracked))
        execute!(task, tracked; turns=2)
        @test Octopus._beam_scalars(tracked).E0 == 275.0e9 && coordinate_arrays(tracked) != before   # it ran, on a reference-built beam
        solver = GaussianPoissonSolver()
        flat2 = Beam(256, CPUThreadsBackend; rng_id=rid2, charge=-1, mc2=EMASS_EV, E0=10.0e9, npart=1.0e11)
        viaref2 = Beam(256, CPUThreadsBackend; rng_id=rid2, npart=1.0e11,
                       reference=ReferenceParticle(; charge=-1, mc2=EMASS_EV, E0=10.0e9))
        k1 = Octopus._strong_strong_kbb1(solver, viaref, viaref2)
        k2 = Octopus._strong_strong_kbb2(solver, viaref, viaref2)
        @test k1 === Octopus._strong_strong_kbb1(solver, flat, flat2) && k1 != 0.0
        @test k2 === Octopus._strong_strong_kbb2(solver, flat, flat2) && k2 != 0.0
        @test Octopus._strong_strong_kbb1(solver, viaother, viaref2) ≈ k1 * 2.75 rtol=1.0e-12   # 275 -> 100 GeV
        err, msg = refusal(() -> Octopus._strong_strong_kbb1(solver, Beam(16, CPUThreadsBackend; rng_id=rid), viaref2))
        @test err isa ArgumentError && occursin("E0", msg)
    finally
        set_global_rng!(seed=old_seed, method=old_method)
    end
end
@testset "A CUDA beam is the CPU beam of the same seed and stream, bit for bit" begin
    # 2026-10-18 audit F-189/U27-5. The counter draw was already built on the
    # host for both backends, so the raw normals were identical, but the
    # standardization then ran on the device, whose `sum` reduces in another
    # order, and every coordinate moved by O(ulp) (x 1.6e-15 of rms, px
    # 4.4e-18; z happened to be bitwise). The construction now draws,
    # standardizes AND normalizes on the host for either backend and uploads
    # once, so a CUDA beam is the CPU beam of the same seed and `rng_id` bit
    # for bit, including the initial maps and offsets. Nonzero `alpha` here because
    # the normalization's `px - alpha*x` is a multiply-add the device would
    # fuse into one rounding, which is why it must not run there. Red on
    # da40d39 in x, px, y, py and pz.
    if CUDA_TESTS_ACTIVE
        rid = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)
        mk(backend) = Beam(20_000, backend, Float64; beta=(0.55, 0.056, 12.7), alpha=(0.3, -0.2, 0.4),
                           emit=(20.0e-9, 1.3e-9, 36.0e-6),
                           initial_offset=(1.0e-5, 0.0, -2.0e-6, 0.0, 1.0e-3, 0.0), rng_id=rid)
        cpu, gpu = mk(CPUThreadsBackend), mk(CUDABackend)
        @test gpu.rep.x isa Octopus.CUDA.CuArray             # a device beam, not a host beam in disguise
        for (a, g) in zip(coordinate_arrays(cpu), coordinate_arrays(gpu))
            @test a == Array(g)
        end
        @test beam_statistics(gpu).rms[1] ≈ sqrt(0.55 * 20.0e-9) rtol=1.0e-12   # and it is the beam asked for
    else
        @test_skip "CUDA device not available"
    end
end
@testset "Uniform Beam samples the requested box without Gaussian normalization" begin
    old_seed, old_method = global_rng_seed(), global_rng_method()
    rid = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)
    other_rid = Octopus._unheld_rng_id(rid + 1)
    lower = (-2.0, -0.5, 10.0, -0.02, -3.0, 0.125)
    upper = (4.0, 0.5, 14.0, 0.04, 1.0, 0.875)
    n = 16_384
    try
        for T in (Float32, Float64), method in (:philox, :splitmix)
            @testset let coordinate_type = T, rng_method = method
                set_global_rng!(seed=20261029, method=method)
                mk(; kw...) = Beam(n, CPUThreadsBackend, T;
                    distribution=:uniform, lower=lower, upper=upper, kw...)
                b = mk(rng_id=rid)
                coords = coordinate_arrays(b)
                @test all(a -> eltype(a) === T && length(a) == n, coords)
                @test Octopus._beam_scalars(b).npart == T(n)
                @test coords == coordinate_arrays(mk(rng_id=rid))
                @test all(a != c for (a, c) in zip(coords, coordinate_arrays(mk(rng_id=other_rid))))
                set_global_rng!(seed=20261030, method=method)
                @test all(a != c for (a, c) in zip(coords, coordinate_arrays(mk(rng_id=rid))))
                set_global_rng!(seed=20261029, method=method)

                # The reference is the continuous uniform law, not a second
                # evaluation of the sampler. Eight sampling standard errors:
                # Var(mean)=1/(12N), Var(sample variance)≈1/(180N).
                normalized = map(enumerate(coords)) do (j, a)
                    lo, hi = T(lower[j]), T(upper[j])
                    @test all(x -> lo <= x <= hi, a)
                    u = (Float64.(a) .- Float64(lo)) ./ (Float64(hi) - Float64(lo))
                    μ = sum(u) / n
                    v = sum(x -> (x - μ)^2, u) / n
                    @test abs(μ - 0.5) <= 8 / sqrt(12n)
                    @test abs(v - 1 / 12) <= 8 / sqrt(180n)
                    @test minimum(u) < 0.01 && maximum(u) > 0.99
                    u
                end
                for j in 1:5, k in (j + 1):6
                    a, c = normalized[j], normalized[k]
                    ma, mc = sum(a) / n, sum(c) / n
                    cov = sum((a .- ma) .* (c .- mc)) / n
                    @test abs(cov) <= 8 / (12sqrt(n))
                end
                # Moving one bound must act on only that coordinate. A global
                # normalization or a reused coordinate stream fails this.
                moved_lower = Base.setindex(lower, -0.04, 4)
                moved = Beam(n, CPUThreadsBackend, T; distribution=:uniform,
                             lower=moved_lower, upper=upper, rng_id=rid)
                for j in 1:6
                    @test (coordinate_array(moved, j) == coords[j]) == (j != 4)
                end
                single = Beam(1, CPUThreadsBackend, T; distribution=:uniform,
                              lower=lower, upper=upper, rng_id=rid)
                @test all(coordinate_array(single, j)[1] == coords[j][1] for j in 1:6)
            end
        end

        # The explicit RNG is reproducible, is actually consumed, and does not
        # consume an automatic counter stream. Do not prescribe a stateful
        # RNG's batching: only require repeatability and actual consumption.
        stateful = MersenneTwister(991)
        would_be = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1)
        a = Beam(37, CPUThreadsBackend; distribution=:uniform,
                 lower=lower, upper=upper, rng=stateful)
        b = Beam(37, CPUThreadsBackend; distribution=:uniform,
                 lower=lower, upper=upper, rng=MersenneTwister(991))
        @test coordinate_arrays(a) == coordinate_arrays(b)
        @test rand(stateful) != rand(MersenneTwister(991))
        @test Octopus.next_rng_id!() == would_be

        # The per-beam seed override is removed (the API cleanup, owner decision 6, 2026-12-05; until then
        # it warned and drew what the global seed draws, which this block pinned): refused by name before a
        # stream is taken, the global seed being the route (test/suite/beam_reference.jl pins every form).
        set_global_rng!(seed=20261029, method=:philox)
        counter = Octopus.next_rng_id!()
        err = try; Beam(17, CPUThreadsBackend; distribution=:uniform, lower=lower, upper=upper, seed=991, rng_id=rid); nothing; catch e; e; end
        @test err isa ArgumentError && startswith(sprint(showerror, err), "ArgumentError: the `Beam` keyword `seed` was removed in the API cleanup")
        @test Octopus.next_rng_id!() == counter + 1
        set_global_rng!(seed=991, method=:philox)
        reseeded = Beam(17, CPUThreadsBackend; distribution=:uniform, lower=lower, upper=upper, rng_id=rid)
        set_global_rng!(seed=991, method=:philox)
        @test coordinate_arrays(reseeded) == coordinate_arrays(Beam(17, CPUThreadsBackend;
            distribution=:uniform, lower=lower, upper=upper, rng_id=rid))
    finally
        set_global_rng!(seed=old_seed, method=old_method)
    end
end
@testset "Grid Beam derives its population and ordered Cartesian product from its axes" begin
    # Literal axis values form the oracle independently of the implementation's
    # count/spacing resolver. The unequal counts make axis-order errors visible.
    axes = ((-1.0, 0.0, 1.0), (-0.5, 0.5), (2.0,), (-0.25, 0.25), (0.0,), (0.125,))
    lower, upper = map(first, axes), map(last, axes)
    counts = map(length, axes)
    expected = vec(collect(Iterators.product(axes...)))
    spacing = (1.0, 1.0, 0.0, 0.5, 0.0, 0.0)
    for T in (Float32, Float64), second in (CPUThreadsBackend, CPUThreadsExecutionPolicy(threads=1))
        @testset let coordinate_type = T, policy_or_backend = typeof(second)
            sampled = Ref{Any}()
            audit = with_execution_audit() do
                sampled[] = Beam(second, T; lower=lower, upper=upper, grid_size=counts)
            end
            grid = sampled[]
            @test length(grid.rep) == length(expected)
            @test [grid.rep[i] for i in 1:length(grid.rep)] == map(p -> T.(p), expected)
            @test all(a -> eltype(a) === T, coordinate_arrays(grid))
            @test Octopus._beam_scalars(grid).npart == T(length(expected))
            r = only(filter(r -> r.consumer === :beam_initialization, execution_receipts(audit)))
            @test r.backend === CPUThreadsBackend
            @test r.values.distribution === :grid
            @test r.values.lower == T.(lower) && r.values.upper == T.(upper)
            @test r.values.grid_size == counts && r.values.grid_step == T.(spacing)
            @test r.values.requested_grid_size == counts && r.values.requested_grid_step === nothing
            @test r.values.n_macro == length(expected) && r.values.coordinate_type === T
            by_step = Beam(second, T; distribution=:grid, lower=collect(lower), upper=collect(upper),
                           grid_step=collect(spacing))
            @test coordinate_arrays(by_step) == coordinate_arrays(grid)
            physical = Beam(second, T; lower=lower, upper=upper, grid_size=counts,
                            npart=8.0e10, charge=-1, mc2=EMASS_EV, E0=10.0e9)
            @test Octopus._beam_scalars(physical).npart == T(8.0e10)
            @test Octopus._beam_scalars(physical).charge == -one(T) && Octopus._beam_scalars(physical).E0 == T(10.0e9)
            @test coordinate_arrays(physical) == coordinate_arrays(grid)
        end
    end

    # Decimal division may differ from an integer by roundoff. Endpoints are
    # exact requested FloatT values, and the receipt records realized spacing.
    for T in (Float32, Float64)
        lo = ntuple(_ -> zero(T), 6)
        hi = (T(0.3), zero(T), zero(T), zero(T), zero(T), zero(T))
        step = (T(0.1), zero(T), zero(T), zero(T), zero(T), zero(T))
        holder = Ref{Any}()
        audit = with_execution_audit() do
            holder[] = Beam(CPUThreadsBackend, T; lower=lo, upper=hi, grid_step=step)
        end
        grid = holder[]
        @test length(grid.rep) == 4
        @test first(grid.rep.x) === lo[1] && last(grid.rep.x) === hi[1]
        @test all(diff(grid.rep.x) .> zero(T))
        @test all(isapprox(d, step[1]; rtol=8eps(T)) for d in diff(grid.rep.x))
        receipt = only(filter(r -> r.consumer === :beam_initialization, execution_receipts(audit)))
        @test receipt.values.requested_grid_step == step
        @test receipt.values.grid_size == (4, 1, 1, 1, 1, 1)
        @test receipt.values.grid_step[1] == (hi[1] - lo[1]) / T(3)
        adjacent = (nextfloat(one(T)), zero(T), zero(T), zero(T), zero(T), zero(T))
        base = (one(T), zero(T), zero(T), zero(T), zero(T), zero(T))
        g2 = Beam(CPUThreadsBackend, T; lower=base, upper=adjacent, grid_size=(2, 1, 1, 1, 1, 1))
        @test g2.rep.x == [one(T), nextfloat(one(T))]
        @test_throws ArgumentError Beam(CPUThreadsBackend, T; lower=base, upper=adjacent,
                                        grid_size=(3, 1, 1, 1, 1, 1))
    end

    # The one-point Cartesian product is a valid beam, even when all six
    # coordinates are fixed. Grid construction must leave the RNG alone.
    point = (3.0, -1.0, 2.0, 0.25, 0.0, -0.5)
    would_be = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1)
    singleton = Beam(CPUThreadsBackend; lower=point, upper=point, grid_size=ones(Int, 6))
    zero_steps = Beam(CPUThreadsBackend; lower=point, upper=point, grid_step=zeros(6))
    @test singleton.rep[1] == point && Octopus._beam_scalars(singleton).npart == 1.0
    @test coordinate_arrays(singleton) == coordinate_arrays(zero_steps)
    @test Octopus.next_rng_id!() == would_be
    fixed_random = Beam(11, CPUThreadsBackend; distribution=:uniform, lower=point, upper=point)
    @test all(fixed_random.rep[i] == point for i in 1:11)
end
@testset "Bounded Beam refuses invalid or inactive requests before policy and RNG effects" begin
    z6, o6 = ntuple(_ -> 0.0, 6), ntuple(_ -> 1.0, 6)
    counts = ntuple(_ -> 2, 6)
    policy = CPUThreadsExecutionPolicy(threads=1)
    rid = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)
    uniform(; kw...) = Beam(8, policy; distribution=:uniform, lower=z6, upper=o6, rng_id=rid, kw...)
    grid(; kw...) = Beam(policy; lower=z6, upper=o6, grid_size=counts, kw...)
    # One refusal probe checks the error type, named cause, receipt silence,
    # and registry state; an early return or deferred refusal cannot pass it.
    function refuses(name, f)
        err = Ref{Any}(nothing)
        audit = with_execution_audit() do
            try
                f()
            catch e
                err[] = e
            end
        end
        @test err[] isa ArgumentError
        @test err[] isa ArgumentError && occursin(name, sprint(showerror, err[]))
        @test isempty(execution_receipts(audit))
        @test !Octopus._rng_id_held(rid)
    end
    would_be = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1)
    for (name, f) in (
        ("distribution", () -> Beam(8, policy; distribution=:unknown)),
        ("distribution", () -> Beam(policy; distribution=:uniform, lower=z6, upper=o6, grid_size=counts)),
        ("distribution", () -> Beam(policy; distribution=:gaussian, lower=z6, upper=o6, grid_size=counts)),
        ("grid", () -> Beam(64, policy; distribution=:grid, lower=z6, upper=o6, grid_size=counts)),
        ("lower", () -> Beam(8, policy; distribution=:uniform, upper=o6)),
        ("upper", () -> Beam(8, policy; distribution=:uniform, lower=z6)),
        ("lower", () -> Beam(8, policy; distribution=:uniform, lower=zeros(5), upper=o6)),
        ("upper", () -> Beam(policy; lower=z6, upper=ones(5), grid_size=counts)),
        ("lower", () -> Beam(8, policy; distribution=:uniform, lower=Base.setindex(z6, NaN, 1), upper=o6)),
        ("upper", () -> Beam(8, policy; distribution=:uniform, lower=z6, upper=Base.setindex(o6, Inf, 1))),
        ("lower", () -> Beam(8, policy; distribution=:uniform, lower=o6, upper=z6)),
        ("lower", () -> Beam(8, policy; lower=z6)),
        ("upper", () -> Beam(8, policy; upper=o6)),
        ("grid_size", () -> uniform(grid_size=counts)),
        ("grid_step", () -> uniform(grid_step=o6)),
        ("grid_size", () -> Beam(8, policy; grid_size=counts)),
        ("grid_step", () -> Beam(8, policy; grid_step=o6)),
        ("grid", () -> Beam(policy; lower=z6, upper=o6)),
        ("grid", () -> grid(grid_step=o6)),
        ("grid_size", () -> Beam(policy; lower=z6, upper=o6, grid_size=(2, 2, 2))),
        ("grid_size", () -> Beam(policy; lower=z6, upper=o6, grid_size=(true, 2, 2, 2, 2, 2))),
        ("grid_size", () -> Beam(policy; lower=z6, upper=o6, grid_size=(2.0, 2, 2, 2, 2, 2))),
        ("grid_size", () -> Beam(policy; lower=z6, upper=o6, grid_size=(0, 2, 2, 2, 2, 2))),
        ("grid_size", () -> Beam(policy; lower=z6, upper=o6, grid_size=(1, 2, 2, 2, 2, 2))),
        ("grid_size", () -> Beam(policy; lower=z6, upper=z6, grid_size=counts)),
        ("grid_step", () -> Beam(policy; lower=z6, upper=o6, grid_step=(0.3, 1, 1, 1, 1, 1))),
        ("grid_step", () -> Beam(policy; lower=z6, upper=o6, grid_step=(0, 1, 1, 1, 1, 1))),
        ("grid_step", () -> Beam(policy; lower=z6, upper=o6, grid_step=(-1, 1, 1, 1, 1, 1))),
        ("grid_step", () -> Beam(policy; lower=z6, upper=o6, grid_step=(Inf, 1, 1, 1, 1, 1))),
        ("grid_step", () -> Beam(policy; lower=z6, upper=z6, grid_step=o6)),
        ("rng", () -> grid(rng=MersenneTwister(2))),
        ("seed", () -> grid(seed=2)),
        ("rng_id", () -> grid(rng_id=rid)),
    )
        @testset let refused_option = name
            refuses(name, f)
        end
    end
    inactive = ((; beta=(2, 1, 1)), (; alpha=(0.1, 0, 0)), (; sigma=(1, 1, 1)),
                (; emit=(1, 1, 1)), (; coupling=(0.1, 0, 0, 0)), (; R=(0, 0, 0, 0)),
                (; C=(0, 0, 0, 0)), (; mode=Octopus.XY_MODEB), (; eta=(0.1, 0, 0, 0)),
                (; zeta=(0.1, 0, 0, 0)), (; initial_offset=(0.1, 0, 0, 0, 0, 0)), (; cutoff=Inf))
    for kw in inactive
        key = string(only(keys(kw)))
        refuses(key, () -> uniform(; kw...))
        refuses(key, () -> grid(; kw...))
    end
    # These are non-default BEFORE conversion, neutral afterward: the caller's
    # requested option must not disappear when Float32 narrows it.
    for kw in ((; beta=(nextfloat(1.0), 1.0, 1.0)),
               (; alpha=(1.0e-100, 0.0, 0.0)),
               (; initial_offset=(1.0e-100, 0.0, 0.0, 0.0, 0.0, 0.0)),
               (; cutoff=nextfloat(5.0)))
        refuses(string(only(keys(kw))), () -> Beam(8, policy, Float32;
            distribution=:uniform, lower=z6, upper=o6, rng_id=rid, kw...))
    end
    # The suite deliberately has no MPI extension loaded. Asking for two
    # ranks is therefore a refusal, before all three initialization branches
    # may draw or claim success (the bounded-mode neighbour audit, BI-1).
    missing_ranks = MultiProcessExecutionPolicy(threads=1, ranks=2)
    refuses("ranks", () -> Beam(8, missing_ranks; distribution=:gaussian, rng_id=rid))
    refuses("ranks", () -> Beam(8, missing_ranks; distribution=:uniform,
        lower=z6, upper=o6, rng_id=rid))
    refuses("ranks", () -> Beam(missing_ranks; lower=z6, upper=o6, grid_size=counts))
    @test Octopus.next_rng_id!() == would_be

    # Geometry errors and arithmetic overflow are caught before any huge
    # allocation. These cases have no random state to consume.
    @test_throws ArgumentError Beam(policy, Float64; lower=z6, upper=o6,
                                    grid_size=(typemax(Int), 2, 2, 2, 2, 2))
    storage_overflow = div(typemax(Int), 6sizeof(Float64)) + 1
    @test_throws ArgumentError Beam(policy; lower=z6, upper=(1, 0, 0, 0, 0, 0),
                                    grid_size=(storage_overflow, 1, 1, 1, 1, 1))
    @test_throws ArgumentError Beam(8, policy, Float32; distribution=:uniform,
        lower=(1, 0, 0, 0, 0, 0), upper=(nextfloat(1.0), 1, 1, 1, 1, 1))
    @test_throws ArgumentError Beam(8, policy, Float32; distribution=:uniform,
        lower=z6, upper=(1.0e100, 1, 1, 1, 1, 1))
    @test_throws ArgumentError Beam(8, policy; distribution=:uniform,
        lower=(-floatmax(Float64), 0, 0, 0, 0, 0), upper=(floatmax(Float64), 1, 1, 1, 1, 1))
    @test_throws ArgumentError Beam(policy, Float32; lower=z6, upper=o6,
                                    grid_step=(1.0e-100, 1, 1, 1, 1, 1))
    for T in (Int, BigFloat), second in (policy, CPUThreadsBackend)
        @test_throws ArgumentError Beam(8, second, T; distribution=:uniform, lower=z6, upper=o6)
        @test_throws ArgumentError Beam(second, T; lower=z6, upper=o6, grid_size=counts)
    end
    # The positive control does claim a stream and activate its policy.
    accepted = with_execution_audit() do
        uniform()
    end
    @test Octopus._rng_id_held(rid)
    @test any(r -> r.consumer === :beam_initialization && r.values.distribution === :uniform,
              execution_receipts(accepted))
end
@testset "Bounded Beam preserves backend and policy semantics and the Gaussian default" begin
    rid = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)
    lower = (-0.125, -0.25, 0.5, -0.5, -0.75, 0.0)
    upper = (0.125, 0.25, 1.0, 0.5, 0.75, 0.125)
    counts = (3, 2, 3, 2, 2, 2)
    for T in (Float32, Float64)
        kwargs = (; beta=(0.55, 0.056, 12.7), alpha=(0.3, -0.2, 0.4),
                  emit=(20.0e-9, 1.3e-9, 36.0e-6), rng_id=rid)
        gaussian = Beam(127, CPUThreadsBackend, T; kwargs...)
        explicit_gaussian = Beam(127, CPUThreadsBackend, T; distribution=:gaussian, kwargs...)
        @test coordinate_arrays(gaussian) == coordinate_arrays(explicit_gaussian)
        for distribution in (:uniform, :grid)
            mk(second) = distribution === :uniform ?
                Beam(127, second, T; distribution=distribution, lower=lower, upper=upper, rng_id=rid, npart=1.0e10) :
                Beam(second, T; distribution=distribution, lower=lower, upper=upper, grid_size=counts, npart=1.0e10)
            cpu = mk(CPUThreadsBackend)
            one_worker = mk(CPUThreadsExecutionPolicy(threads=1))
            four_workers = mk(CPUThreadsExecutionPolicy(threads=4))
            mpi_one = mk(MultiProcessExecutionPolicy(threads=1, ranks=1))
            @test coordinate_arrays(cpu) == coordinate_arrays(one_worker) == coordinate_arrays(four_workers)
            @test coordinate_arrays(cpu) == coordinate_arrays(mpi_one)
            @test Octopus._beam_scalars(cpu) == Octopus._beam_scalars(mpi_one)
            if CUDA_TESTS_ACTIVE
                holder = Ref{Any}()
                audit = with_execution_audit() do
                    holder[] = mk(CUDAExecutionPolicy(device=0))
                end
                gpu = holder[]
                @test gpu.rep.x isa Octopus.CUDA.CuArray
                @test all(a == Array(g) for (a, g) in zip(coordinate_arrays(cpu), coordinate_arrays(gpu)))
                r = only(filter(r -> r.consumer === :beam_initialization, execution_receipts(audit)))
                @test r.backend === CUDABackend && r.values.distribution === distribution
                @test r.values.n_macro == length(gpu.rep)
                tag_gpu = mk(CUDABackend)
                @test all(a == Array(g) for (a, g) in zip(coordinate_arrays(cpu), coordinate_arrays(tag_gpu)))
            else
                @test_skip "CUDA bounded Beam construction: device not available"
            end
        end
    end
end
@testset "Uniform and grid beams track through a sliced weak-strong collision on CPU and CUDA" begin
    lower = (2.0e-5, -1.0e-5, -3.0e-6, -1.0e-5, -0.01, -1.0e-4)
    upper = (8.0e-5, 1.0e-5, 6.0e-6, 1.0e-5, 0.01, 1.0e-4)
    rid = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)
    strong = GaussianStrongBeamSpec{Float64}(kbb=-1.0e-8, klum=1.0,
        beta=(0.55, 0.056), sigma=(95.0e-6, 8.5e-6), ns=3, sigz=0.007, slice_method=:equal_area)
    for distribution in (:uniform, :grid)
        mk(policy) = distribution === :uniform ?
            Beam(128, policy; distribution=distribution, lower=lower, upper=upper, rng_id=rid) :
            Beam(policy; distribution=distribution, lower=lower, upper=upper, grid_size=(3, 2, 3, 2, 3, 2))
        cpu_policy = CPUThreadsExecutionPolicy(threads=1)
        cpu = mk(cpu_policy)
        original_px = copy(cpu.rep.px)
        execute!(TrackingTask((strong,); policy=cpu_policy), cpu; turns=2)
        @test count_live(cpu.rep) == length(cpu.rep)
        @test maximum(abs, cpu.rep.px .- original_px) > 1.0e-10
        if CUDA_TESTS_ACTIVE
            gpu_policy = CUDAExecutionPolicy(device=0)
            gpu = mk(gpu_policy)
            audit = with_execution_audit() do
                execute!(TrackingTask((strong,); policy=gpu_policy), gpu; turns=2)
            end
            @test count_live(gpu.rep) == length(gpu.rep)
            @test any(r -> r.backend === CUDABackend &&
                          r.consumer in (:cuda_fused_launch, :cuda_weak_strong_launch), execution_receipts(audit))
            for (a, g) in zip(coordinate_arrays(cpu), coordinate_arrays(gpu))
                # The analytic kick uses device special functions; this is a
                # physics agreement bound, not a bitwise tracking claim.
                scale = max(maximum(abs, a), 1.0e-12)
                @test maximum(abs, a .- Array(g)) <= 1.0e-10 * scale
            end
        else
            @test_skip "CUDA bounded Beam weak-strong tracking: device not available"
        end
    end
end
@testset "Beam initialization metadata and effectiveness checks detect injected drift" begin
    schema = beam_initialization_option_schema()
    @test isempty(Octopus._beam_initialization_metadata_errors(schema))
    m = schema.distribution
    wrong_default = merge(schema, (distribution=ConfigurationOptionMeta(
        m.option_type, :uniform, m.meaning; category=m.category,
        supported_backends=m.supported_backends, dependencies=m.dependencies,
        consumer=m.consumer, perturbs_timing=m.perturbs_timing),))
    default_errors = Octopus._beam_initialization_metadata_errors(wrong_default)
    @test any(s -> occursin("distribution", s) && occursin("default", s), default_errors)
    wrong_consumer = merge(schema, (distribution=ConfigurationOptionMeta(
        m.option_type, m.default, m.meaning; category=m.category,
        supported_backends=m.supported_backends, dependencies=m.dependencies,
        consumer=:not_the_initialization_consumer, perturbs_timing=m.perturbs_timing),))
    consumer_errors = Octopus._beam_initialization_metadata_errors(wrong_consumer)
    @test any(s -> occursin("distribution", s) && occursin("consumer", s), consumer_errors)
    extra_key = merge(schema, (nonexistent_initialization_option=schema.lower,))
    @test !isempty(Octopus._beam_initialization_metadata_errors(extra_key))
    missing_key = Base.structdiff(schema, NamedTuple{(:upper,)})
    @test !isempty(Octopus._beam_initialization_metadata_errors(missing_key))

    # the Gaussian and RNG classes (plan step 5b): dropping any member from the schema is reported, since the
    # consumer's receipt, the independent enumeration, still carries its field (the synthetic omission)
    for key in (Octopus._BEAM_GAUSSIAN_OPTIONS..., Octopus._BEAM_RNG_OPTIONS...)
        @testset let dropped = key
            @test any(s -> occursin("schema keys disagree", s),
                      Octopus._beam_initialization_metadata_errors(Base.structdiff(schema, NamedTuple{(key,)})))
        end
    end
    # a wrong default of a class member is reported too (the default compared with the request the receipt keeps)
    mr = schema.rng_id
    wrong_rng_default = merge(schema, (rng_id=ConfigurationOptionMeta(mr.option_type, 7, mr.meaning;
        category=mr.category, supported_backends=mr.supported_backends, dependencies=mr.dependencies,
        consumer=mr.consumer, perturbs_timing=mr.perturbs_timing),))
    @test any(s -> occursin("rng_id", s) && occursin("default", s),
              Octopus._beam_initialization_metadata_errors(wrong_rng_default))
    # ... and of `rng` (plan step 5b's review, lead R1-7): the probe passes an explicit rng, so its receipt cannot
    # judge the default; the default is judged against the counter RNG's receipt form (a run without `rng`
    # records rng = nothing), as the effectiveness contract's baseline judges it, and a drift is reported.
    rr = schema.rng
    for drifted_default in (MersenneTwister(1), Random.Xoshiro(3), :anything)
        drifted = merge(schema, (rng=ConfigurationOptionMeta(rr.option_type, drifted_default, rr.meaning;
            category=rr.category, supported_backends=rr.supported_backends, dependencies=rr.dependencies,
            consumer=rr.consumer, perturbs_timing=rr.perturbs_timing),))
        @testset let drifted_default = drifted_default
            @test any(s -> occursin("Beam.rng metadata default", s) && occursin("counter RNG", s),
                      Octopus._beam_initialization_metadata_errors(drifted))
        end
    end

    # 7 bounded cases and 8 Gaussian-draw cases (baseline, beta, alpha, emit, cutoff, rng_id, rng twice)
    check = Octopus._beam_initialization_effectiveness(CPUThreadsBackend)
    @test check.passed
    @test check.metrics[:rebuilds_checked] == 3
    @test check.metrics[:cases_checked] == 15 && check.metrics[:receipts_checked] == 15
    @test Set(check.metrics[:options_checked]) == Set(keys(schema))
    missing_receipts = Octopus._beam_initialization_effectiveness(CPUThreadsBackend;
        receipt_transform=receipts -> empty(receipts))
    @test !missing_receipts.passed
    @test missing_receipts.metrics[:cases_checked] == 15
    @test missing_receipts.metrics[:receipts_checked] == 0
    @test occursin("receipt", missing_receipts.message)

    # All real consumer receipts survive, but the returned distribution is
    # wrong. A check that only examines configuration echoes must fail here.
    function corrupted_coordinates(args...; kwargs...)
        beam = Beam(args...; kwargs...)
        beam.rep.x .= 0.0
        return beam
    end
    wrong_coordinates = Octopus._beam_initialization_effectiveness(CPUThreadsBackend;
        constructor=corrupted_coordinates)
    @test !wrong_coordinates.passed
    @test wrong_coordinates.metrics[:cases_checked] == 15
    @test wrong_coordinates.metrics[:receipts_checked] == 15
    @test occursin("coordinate", wrong_coordinates.message)
    # each Gaussian-class option ignored at the consumer is caught by its own probe: the constructor drops the
    # option (the receipt then records the default, so both halves of the judgment see it)
    for key in Octopus._BEAM_GAUSSIAN_OPTIONS
        dropping(args...; kwargs...) = Beam(args...; Base.structdiff(values(kwargs), NamedTuple{(key,)})...)
        @testset let ignored = key
            r = Octopus._beam_initialization_effectiveness(CPUThreadsBackend; constructor=dropping)
            @test !r.passed && occursin(string(key) * ":", r.message)
        end
    end
    # an rng_id ignored at the consumer (the default stream drawn instead) is caught by the stream oracle
    ignoring_stream(args...; kwargs...) = haskey(kwargs, :distribution) ? Beam(args...; kwargs...) :
        Beam(args...; Base.structdiff(values(kwargs), NamedTuple{(:rng_id,)})...)
    r = Octopus._beam_initialization_effectiveness(CPUThreadsBackend; constructor=ignoring_stream)
    @test !r.passed && occursin("rng_id:", r.message) && occursin("gaussian:", r.message)
    # an explicit rng ignored (the counter stream drawn instead) is caught by the rng probe
    ignoring_rng(args...; kwargs...) = Beam(args...; Base.structdiff(values(kwargs), NamedTuple{(:rng,)})...)
    r = Octopus._beam_initialization_effectiveness(CPUThreadsBackend; constructor=ignoring_rng)
    @test !r.passed && occursin("rng:", r.message)
end
@testset "Beam's Gaussian and RNG classes: receipt fields on every form, inactive classes recorded as nothing (plan step 5b)" begin
    # The owner's answer 3 of 2026-12-06: emit, beta, alpha, cutoff, rng_id and rng are a class of
    # beam_initialization_option_schema, each with its field in the :beam_initialization receipt. The receipt
    # holds what the consumer read: beta and alpha resolved (from optics when given), rng_id the stream drawn.
    receipt(f) = (holder = Ref{Any}(); audit = with_execution_audit(() -> (holder[] = f()));
                  (beam=holder[], values=only(filter(r -> r.consumer === :beam_initialization, execution_receipts(audit))).values))
    rid = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000)
    g = receipt(() -> Beam(16, CPUThreadsBackend, Float32; beta=(2.0, 3.0, 4.0), alpha=(0.5, 0.0, -0.5),
                           emit=(1.0e-6, 2.0e-6, 3.0e-4), cutoff=4, rng_id=rid))
    @test g.values.beta === (2.0f0, 3.0f0, 4.0f0) && g.values.alpha === (0.5f0, 0.0f0, -0.5f0)
    @test g.values.emit === (1.0f-6, 2.0f-6, 3.0f-4) && g.values.cutoff === 4.0f0
    @test g.values.rng_id === UInt64(rid) && g.values.requested_rng_id == rid && g.values.rng === nothing
    # rng_id 0 resolves to the stream it assigned
    a = receipt(() -> Beam(8, CPUThreadsBackend))
    @test a.values.requested_rng_id == 0 && a.values.rng_id isa UInt64 && a.values.rng_id != 0
    @test a.values.emit === nothing && a.values.beta === (1.0, 1.0, 1.0) && a.values.cutoff === 5.0
    # optics: the receipt's beta and alpha are the point's
    o = LinearOptics(; beta=(4.0, 9.0, 2.0), alpha=(0.25, -0.5, 0.0))
    op = receipt(() -> Beam(8, CPUThreadsBackend; optics=o, emit=(1.0, 1.0, 1.0), rng_id=rid))
    @test op.values.beta === (4.0, 9.0, 2.0) && op.values.alpha === (0.25, -0.5, 0.0)
    # an explicit rng: no stream drawn, the nonzero request ignored loudly, the generator's type recorded
    e = @test_logs (:warn, r"rng_id is ignored") receipt(() -> Beam(8, CPUThreadsBackend; rng=Random.Xoshiro(3), rng_id=rid))
    @test e.values.rng_id === nothing && e.values.requested_rng_id == rid && e.values.rng === Random.Xoshiro
    # uniform: the Gaussian class inactive (nothing), the RNG class active
    z6, o6 = ntuple(_ -> 0.0, 6), ntuple(_ -> 1.0, 6)
    u = receipt(() -> Beam(8, CPUThreadsBackend; distribution=:uniform, lower=z6, upper=o6, rng_id=rid))
    @test all(k -> getproperty(u.values, k) === nothing, Octopus._BEAM_GAUSSIAN_OPTIONS)
    @test u.values.rng_id === UInt64(rid) && u.values.requested_rng_id == rid && u.values.rng === nothing
    ue = receipt(() -> Beam(8, CPUThreadsBackend; distribution=:uniform, lower=z6, upper=o6, rng=Random.Xoshiro(3)))
    @test ue.values.rng_id === nothing && ue.values.rng === Random.Xoshiro
    # grid: both classes inactive
    gr = receipt(() -> Beam(CPUThreadsBackend; lower=z6, upper=z6, grid_size=ntuple(_ -> 1, 6)))
    @test all(k -> getproperty(gr.values, k) === nothing, (Octopus._BEAM_GAUSSIAN_OPTIONS..., Octopus._BEAM_RNG_OPTIONS...))
    @test gr.values.requested_rng_id === nothing
    # the inactive requests are refused by name before anything is drawn (the bounded-form testset pins the table)
    for key in Octopus._BEAM_GAUSSIAN_OPTIONS
        value = (beta=(2.0, 1.0, 1.0), alpha=(0.1, 0.0, 0.0), emit=(1.0, 1.0, 1.0), cutoff=Inf)[key]
        @testset let inactive = key
            for f in (() -> Beam(8, CPUThreadsBackend; distribution=:uniform, lower=z6, upper=o6, rng_id=rid, (; key => value)...),
                      () -> Beam(CPUThreadsBackend; lower=z6, upper=z6, grid_size=ntuple(_ -> 1, 6), (; key => value)...))
                err = try; f(); nothing; catch x; x; end
                @test err isa ArgumentError && occursin(string(key), sprint(showerror, err))
            end
        end
    end
    for (key, value) in ((:rng_id, rid), (:rng, Random.Xoshiro(1)))
        err = try; Beam(CPUThreadsBackend; lower=z6, upper=z6, grid_size=ntuple(_ -> 1, 6), (; key => value)...); nothing; catch x; x; end
        @test err isa ArgumentError && occursin(string(key), sprint(showerror, err)) && occursin("inactive", sprint(showerror, err))
    end
    # the schema documents the classes and their receipts
    doc = string(Base.Docs.doc(Base.Docs.Binding(Octopus, :beam_initialization_option_schema)))
    @test occursin("Gaussian class", doc) && occursin("RNG class", doc) && occursin("requested_rng_id", doc)
end
struct _BoundedBeamProbePolicy <: Octopus.AbstractExecutionPolicy
    activation_count::Base.RefValue{Int}
end
Octopus.description(::Type{_BoundedBeamProbePolicy}) =
    "Test-only CPU policy that counts allocation-time beam activations."
Octopus.backend_type(::_BoundedBeamProbePolicy) = CPUThreadsBackend
function Octopus.activate_policy!(policy::_BoundedBeamProbePolicy)
    policy.activation_count[] += 1
    return policy
end
@testset "Uniform Beam validates its explicit RNG before activating the policy" begin
    lower, upper = ntuple(_ -> 0.0, 6), ntuple(_ -> 1.0, 6)
    activations = Ref(0)
    policy = _BoundedBeamProbePolicy(activations)
    err = try
        Beam(8, policy; distribution=:uniform, lower=lower, upper=upper, rng=:invalid)
        nothing
    catch e
        e
    end
    @test err isa ArgumentError && occursin("rng", sprint(showerror, err))
    @test activations[] == 0
    valid = Beam(8, policy; distribution=:uniform, lower=lower, upper=upper,
                 rng=MersenneTwister(31))
    @test activations[] == 1
    @test length(valid.rep) == 8 && all(a -> all(isfinite, a), coordinate_arrays(valid))
end
@testset "Beam's explicit rng is a supported convenience: accepted, documented, ignores rng_id, no deprecated wording" begin
    # The owner's decision of 2026-12-05 (docs/todo.md, "`Beam`'s explicit
    # `rng`: a supported convenience or a deprecated path?"): supported. Two
    # source comments called it "the documented deprecated path" while the
    # docstring called it a convenience (API cleanup review, lead R1-7). Since
    # plan step 5b (the owner's answer 3 of 2026-12-06) `rng` and `rng_id` are
    # the RNG class of `beam_initialization_option_schema`, each with its
    # receipt field and effectiveness probe; they stay documented on `Beam` too.
    N = 64
    # (1) Accepted on the Gaussian form, silently, and the draw is that RNG's:
    # the same seed gives the same beam, another seed another beam, and the
    # counter path (no rng) a third.
    a = @test_logs Beam(N, CPUThreadsBackend; rng=Random.MersenneTwister(5))
    b = Beam(N, CPUThreadsBackend; rng=Random.MersenneTwister(5))
    c = Beam(N, CPUThreadsBackend; rng=Random.MersenneTwister(6))
    @test coordinate_arrays(a) == coordinate_arrays(b)
    @test coordinate_arrays(a) != coordinate_arrays(c)
    # (2) It ignores rng_id, loudly: the same beam, one warning, no stream claimed.
    held = Octopus._rng_id_held_by(4_000_017, :beam)
    d = @test_logs (:warn, r"rng_id is ignored") Beam(N, CPUThreadsBackend; rng=Random.MersenneTwister(5), rng_id=4_000_017)
    @test coordinate_arrays(d) == coordinate_arrays(a)
    @test Octopus._rng_id_held_by(4_000_017, :beam) == held
    # (3) A non-RNG is refused by name, the Gaussian and the uniform forms.
    @test_throws ArgumentError Beam(N, CPUThreadsBackend; rng=5)
    @test_throws ArgumentError Beam(N, CPUThreadsBackend; distribution=:uniform,
                                    lower=ntuple(_ -> 0.0, 6), upper=ntuple(_ -> 1.0, 6), rng=5)
    # (4) Documented as supported, on Beam, without a cross-backend claim.
    doc = string(Base.Docs.doc(Base.Docs.Binding(Octopus, :Beam)))
    @test occursin("supported convenience", doc)
    @test occursin("ignores `rng_id`", doc)
    @test occursin("no cross-backend claim", doc)
    # (5) No comment or docstring in the beam file calls it deprecated any more.
    src = read(joinpath(pkgdir(Octopus), "src", "beam", "Beam.jl"), String)
    @test !occursin("deprecated path", src)
    @test !occursin(r"explicit-rng[^\n]*deprecated|explicit `rng`[^\n]*deprecated", src)
    @test !occursin("Legacy Gaussian optics", src)
end
mutable struct _PhaseResetFailureObserver <: Octopus.AbstractBeamObserver
    failure_turn::Int
    fail_finalize::Bool
end
Octopus.observe!(observer::_PhaseResetFailureObserver, ctx::TrackingContext, rep) =
    ctx.turn == observer.failure_turn ? error("reset trial observer failure") : nothing
Octopus.finalize_observer!(observer::_PhaseResetFailureObserver) =
    observer.fail_finalize ? error("reset trial finalizer failure") : nothing
mutable struct _PhaseResetReentrantObserver <: Octopus.AbstractBeamObserver
    task::Base.RefValue{Any}
    execute_errors::Vector{Any}
    clear_errors::Vector{Any}
end
function Octopus.observe!(observer::_PhaseResetReentrantObserver, ctx::TrackingContext, rep)
    try
        clear_phase_space_reset!(observer.task[])
    catch error
        push!(observer.clear_errors, error)
    end
    try
        execute!(observer.task[], rep; turns=1)
    catch error
        push!(observer.execute_errors, error)
    end
    return nothing
end
@testset "Particle tunes: independent dense maps, runtime variants and backend precision" begin
    include(joinpath(pkgdir(Octopus), "test", "particle_tunes_probe.jl"))
    policies = Any[CPUThreadsExecutionPolicy(threads=n) for n in (1, 2, 4)]
    if CUDA_TESTS_ACTIVE
        append!(policies, [CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=n)) for n in (64, 256)])
    end
    @test Set(runtime_variants(Linear6DSpec, Symplectic6DMap)) == Set([Linear6D, ParticleLinear6D])
    examples = runtime_examples(Linear6DSpec)
    @test Set(row.runtime for row in examples) == Set([Linear6D, ParticleLinear6D])
    for T in (Float64, Float32)
        baseline = nothing
        for policy in policies
            @testset let precision=T, execution_policy=policy
                result = pt_probe_dense(policy; T=T)
                @test result.comparison.equal
                @test result.execution.threads == (policy isa CUDAExecutionPolicy ? policy.launch.threads : policy.threads)
                table = only(result.tables)
                @test table.bound && table.epoch == 0
                @test table.global_range == 1:17 && table.global_particles == 17
                @test table.tunes == result.labels
                @test all(a -> eltype(a) === T, values(table.tunes))
                @test runtime_type(Linear6DSpec{T}(; result.optics..., particle_tunes=result.labels), Symplectic6DMap) === ParticleLinear6D
                if baseline === nothing
                    baseline = result.rows
                else
                    @test pt_probe_difference(result.rows, baseline, T; turns=3).equal
                end
                # Zero spread must agree with the original dense runtime,
                # including different entrance and exit optics.
                nominal = map(v -> T(v / T(2pi)), result.optics.dmu)
                fixed = NamedTuple{pt_probe_planes()}(map(v -> fill(v, 17), nominal))
                old = pt_probe_copy(result.initial, policy)
                new = pt_probe_copy(result.initial, policy)
                execute!(TrackingTask((Linear6DSpec{T}(; result.optics...),); policy=policy), old; turns=3)
                execute!(TrackingTask((Linear6DSpec{T}(; result.optics..., particle_tunes=fixed),); policy=policy), new; turns=3)
                @test pt_probe_difference(pt_probe_rows(new), pt_probe_rows(old), T; turns=3).equal
                # The typed active runtime must refuse a different beam
                # precision before any particle or callback moves.
                other_T = T === Float64 ? Float32 : Float64
                bad = pt_probe_copy(pt_probe_initial(other_T), policy)
                original = pt_probe_rows(bad)
                @test_throws ArgumentError execute!(TrackingTask((Linear6DSpec{T}(; result.optics..., particle_tunes=result.labels),); policy=policy), bad; turns=1)
                @test isequal(pt_probe_rows(bad), original)
            end
        end
    end
    CUDA_TESTS_ACTIVE || @test_skip "CUDA inactive: particle-tune device storage and launch-shape cases were not exercised"
    # The oracle distinguishes three plausible incorrect implementations.
    control = pt_probe_dense(CPUThreadsExecutionPolicy(threads=1); turns=1)
    swapped = (nux=reverse(control.labels.nux), nuy=control.labels.nuy, nuz=control.labels.nuz)
    ignored = (nux=fill(control.optics.dmu[1]/2pi, 17), nuy=control.labels.nuy, nuz=control.labels.nuz)
    @test !pt_probe_difference(control.rows, pt_probe_reference(control.optics, swapped, control.initial), Float64).equal
    @test !pt_probe_difference(control.rows, pt_probe_reference(control.optics, ignored, control.initial), Float64).equal
    @test !pt_probe_difference(control.rows, pt_probe_reference(control.optics, control.labels, control.initial; wrong_basis=true), Float64).equal
end
@testset "Particle tunes: all plane subsets, entrance sources and preparation errors" begin
    n = 7
    initial = pt_probe_initial(Float64; n=n)
    optics = pt_probe_optics(Float64)
    labels = pt_probe_labels(Float64, n)
    # Every subset uses exact index-labelled arrays; omitted planes carry the
    # declared phase advance converted to cycles, including signed nuz.
    for planes in pt_probe_subsets()
        source = NamedTuple{planes}(Tuple(getproperty(labels, p) for p in planes))
        task = TrackingTask((Linear6DSpec(; optics..., particle_tunes=source),))
        rep = pt_probe_copy(initial, CPUThreadsExecutionPolicy())
        execute!(task, rep; turns=1)
        table = only(particle_tune_tables(task))
        for (k, plane) in enumerate(pt_probe_planes())
            expected = plane in planes ? labels[k] : fill(optics.dmu[k]/2pi, n)
            @test getproperty(table.tunes, plane) == expected
        end
        @test pt_probe_difference(pt_probe_rows(rep), pt_probe_reference(optics, table.tunes, initial), Float64).equal
        # Joint function output names are independent of declaration order.
        f = let selected=planes
            (x, px, y, py, z, pz) -> begin
                values = (nux=0.21 + x + 2px, nuy=0.32 + y - 3py, nuz=-0.015 + z + 4pz)
                length(selected) == 1 ? getproperty(values, only(selected)) :
                    NamedTuple{reverse(selected)}(Tuple(getproperty(values, p) for p in reverse(selected)))
            end
        end
        joint = TrackingTask((Linear6DSpec(; optics..., particle_tunes=TuneFunction(f; planes=planes)),))
        rep2 = pt_probe_copy(initial, CPUThreadsExecutionPolicy())
        execute!(joint, rep2; turns=1)
        joint_table = only(particle_tune_tables(joint)).tunes
        for p in planes, i in 1:n
            coordinates = ntuple(k -> coordinate_arrays(initial)[k][i], 6)
            all_values = (nux=0.21 + coordinates[1] + 2coordinates[2],
                nuy=0.32 + coordinates[3] - 3coordinates[4], nuz=-0.015 + coordinates[5] + 4coordinates[6])
            @test getproperty(joint_table, p)[i] == getproperty(all_values, p)
        end
    end
    # A known upstream kick distinguishes task entrance, physical element
    # entrance and normalized coordinates without reusing any map helper.
    calls = Ref(0)
    source = (nuy=(x, px, y, py, z, pz) -> (calls[] += 1; 0.3 + x + 2px + 3y + 4py + 5z + 6pz),)
    spec = Linear6DSpec(; optics..., particle_tunes=source)
    kick = HKickerSpec(hkick=0.007)
    task = TrackingTask((kick, spec))
    rep = pt_probe_copy(initial, CPUThreadsExecutionPolicy())
    execute!(task, rep; turns=0)
    @test calls[] == 0
    @test all(t -> !t.bound && t.tunes === nothing, particle_tune_tables(task))
    execute!(task, rep; turns=1)
    expected = [0.3 + initial.x[i] + 2(initial.px[i]+0.007) + 3initial.y[i] + 4initial.py[i] + 5initial.z[i] + 6initial.pz[i] for i in 1:n]
    @test only(particle_tune_tables(task)).tunes.nuy == expected
    @test calls[] == n
    execute!(task, rep; turns=3)
    @test calls[] == n
    callable = TrackingTask((Linear6DSpec(; optics..., particle_tunes=(nuz=TuneFunction(PTProbeCallable()),)),))
    execute!(callable, pt_probe_copy(initial, CPUThreadsExecutionPolicy()); turns=1)
    @test only(particle_tune_tables(callable)).tunes.nuz ==
          [PTProbeCallable()((coordinate_arrays(initial)[j][i] for j in 1:6)...) for i in 1:n]
    # A second placement of one source sees the output of the first map.
    twice_calls = Ref(0)
    shared = Linear6DSpec(; optics..., particle_tunes=(nux=(x, px, y, py, z, pz) -> (twice_calls[] += 1; 0.2 + x),))
    twice = TrackingTask((shared, shared))
    twice_rep = pt_probe_copy(initial, CPUThreadsExecutionPolicy())
    execute!(twice, twice_rep; turns=1)
    tables = particle_tune_tables(twice)
    @test length(tables) == 2 && twice_calls[] == 2n
    @test tables[1].placement != tables[2].placement
    @test tables[1].tunes.nux != tables[2].tunes.nux
    first_rows = pt_probe_reference(optics, tables[1].tunes, initial)
    @test tables[2].tunes.nux ≈ 0.2 .+ first_rows[:, 1] atol=16eps() rtol=16eps()
    # Structure and preparation validation do not claim successful tables.
    for source in ((;), (), (bad=0.2,), (nux=true,), (nux=1+0im,), (nux=Inf,),
                   ((nux=0.2,), (nux=0.3,)), TuneFunction(identity),
                   (nux=TuneFunction((args...) -> 0.2; planes=(:nuy,)),))
        @test_throws ArgumentError Linear6DSpec(; optics..., particle_tunes=source)
    end
    @test_throws ArgumentError Linear6DSpec(; optics..., particle_tunes=(nux=0.2,), rng_id=13)
    @test_throws ArgumentError Linear6DSpec(matrix=Matrix{Float64}(I, 6, 6), particle_tunes=(nux=0.2,))
    for source in ((nux=[0.2],), (nux=fill(NaN, n),), (nux=fill(true, n),))
        bad = TrackingTask((HKickerSpec(hkick=0.01), Linear6DSpec(; optics..., particle_tunes=source)))
        trial = pt_probe_copy(initial, CPUThreadsExecutionPolicy())
        before = pt_probe_rows(trial)
        @test_throws ArgumentError execute!(bad, trial; turns=1)
        @test isequal(pt_probe_rows(trial), before)
        @test all(t -> !t.bound, particle_tune_tables(bad))
    end
    for f in ((args...) -> NaN, (args...) -> true, (args...) -> 1+0im,
              (args...) -> (0.2,), x -> 0.2, (args...) -> error("deliberate callback failure"))
        bad = TrackingTask((Linear6DSpec(; optics..., particle_tunes=(nux=f,)),))
        trial = pt_probe_copy(initial, CPUThreadsExecutionPolicy())
        before = pt_probe_rows(trial)
        @test_throws ArgumentError execute!(bad, trial; turns=1)
        @test isequal(pt_probe_rows(trial), before)
        @test all(t -> !t.bound, particle_tune_tables(bad))
    end
    for f in ((args...) -> (0.2,), (args...) -> (nux=0.2, nuy=0.3), (args...) -> [0.2, Inf])
        bad = TrackingTask((Linear6DSpec(; optics..., particle_tunes=TuneFunction(f; planes=(:nux, :nuz))),))
        @test_throws ArgumentError execute!(bad, pt_probe_copy(initial, CPUThreadsExecutionPolicy()); turns=1)
        @test all(t -> !t.bound, particle_tune_tables(bad))
    end
    overflow = TrackingTask((Linear6DSpec{Float32}(; pt_probe_optics(Float32)...,
        particle_tunes=(nux=(args...) -> 1e300,)),))
    @test_throws ArgumentError execute!(overflow, pt_probe_initial(Float32); turns=1)
    bad_sampler = TrackingTask((Linear6DSpec(; optics..., particle_tunes=(nux=TuneDistribution(PTProbeBadDistribution()),)),))
    @test_throws ArgumentError execute!(bad_sampler, pt_probe_copy(initial, CPUThreadsExecutionPolicy()); turns=1)
    @test all(t -> !t.bound, particle_tune_tables(bad_sampler))
    # An error at an interior entrance commits no tune table or particle map,
    # but the deliberately documented upstream kick has already run.
    bad = TrackingTask((HKickerSpec(hkick=0.01), Linear6DSpec(; optics..., particle_tunes=(nux=(args...) -> NaN,))))
    trial = pt_probe_copy(initial, CPUThreadsExecutionPolicy())
    @test_throws ArgumentError execute!(bad, trial; turns=1)
    @test trial.px == initial.px .+ 0.01
    @test trial.x == initial.x
    @test all(t -> !t.bound, particle_tune_tables(bad))
end
@testset "Particle tunes: distributions, histogram masses and keyed preparation" begin
    policy = CPUThreadsExecutionPolicy(threads=4)
    optics = pt_probe_optics(Float64; unit=true)
    n = 8192
    draw(spec; start=0) = begin
        task = TrackingTask((spec,); policy=policy)
        execute!(task, pt_probe_initial(Float64; n=n); turns=1, start_turn=start)
        task, only(particle_tune_tables(task)).tunes
    end
    set_global_rng!(seed=pt_probe_seed(), method=:philox)
    distribution = TuneDistribution(PTProbeUniform(0.17, 0.23))
    spec = Linear6DSpec(; optics..., particle_tunes=(nux=distribution, nuy=distribution))
    task, labels = draw(spec)
    @test all(x -> 0.17 <= x < 0.23, labels.nux)
    @test abs(sum(labels.nux)/n - 0.2) < 7 * 0.06 / sqrt(12n)
    centered_x = labels.nux .- sum(labels.nux)/n
    centered_y = labels.nuy .- sum(labels.nuy)/n
    @test abs(sum(centered_x .* centered_y) / sqrt(sum(abs2, centered_x)*sum(abs2, centered_y))) < 7/sqrt(n)
    _, repeated = draw(spec; start=97)
    @test repeated == labels
    swapped = Linear6DSpec(; optics..., particle_tunes=(nuy=distribution, nux=distribution), rng_id=spec.rng_id)
    _, reordered = draw(swapped)
    @test reordered == labels
    variable = Linear6DSpec(; optics..., particle_tunes=(nux=TuneDistribution(PTProbeVariableDraws()), nuy=distribution), rng_id=spec.rng_id)
    _, variable_labels = draw(variable)
    @test variable_labels.nuy == labels.nuy
    @test variable_labels.nux != labels.nux
    _, adapter_labels = draw(Linear6DSpec(; optics..., particle_tunes=(nuy=TuneDistribution(PTProbeAdapterDraws()),)))
    @test all(isfinite, adapter_labels.nuy)
    @test length(unique(adapter_labels.nuy)) > n ÷ 2
    for planes in pt_probe_subsets()
        joint = Linear6DSpec(; optics..., particle_tunes=TuneDistribution(PTProbeJointN(length(planes)); planes=planes))
        _, table = draw(joint)
        base = getproperty(table, first(planes))
        @test all(v -> 0.1 <= v < 0.11, base)
        for (j, plane) in enumerate(planes)
            @test getproperty(table, plane) == j .* base
        end
    end
    composite = Linear6DSpec(; optics..., particle_tunes=(TuneDistribution(PTProbeJoint(); planes=(:nux, :nuy)), (nuz=-0.007,)))
    _, composed = draw(composite)
    @test all(==(-0.007), composed.nuz)
    @test maximum(abs, (composed.nuy .+ 0.02) .- 0.2 .* (composed.nux .- 0.17)) < 8eps()
    # Shared joint draws preserve exact prescribed correlation in named planes.
    for planes in ((:nux, :nuy), (:nux, :nuz), (:nuy, :nuz))
        joint = Linear6DSpec(; optics..., particle_tunes=TuneDistribution(PTProbeJoint(); planes=planes))
        _, table = draw(joint)
        x, y = getproperty(table, planes[1]), getproperty(table, planes[2])
        @test maximum(abs, (y .+ 0.02) .- 0.2 .* (x .- 0.17)) < 8eps()
    end
    edges, weights = [0.1, 0.11, 0.14, 0.20], [1.0, 0.0, 3.0]
    histogram = TuneHistogram(edges, weights)
    edges[2] = 999; weights[1] = 0
    _, hist = draw(Linear6DSpec(; optics..., particle_tunes=(nuz=TuneDistribution(histogram),)))
    first_bin = count(x -> 0.1 <= x < 0.11, hist.nuz)
    @test all(x -> 0.1 <= x < 0.11 || 0.14 <= x < 0.20, hist.nuz)
    @test abs(first_bin/n - 0.25) < 7sqrt(0.25*0.75/n)
    # E[X]=sum p*(a+b)/2; E[X²]=sum p*(a²+ab+b²)/3.
    mean_ref = 0.25*0.105 + 0.75*0.17
    second_ref = 0.25*(0.1^2+0.1*0.11+0.11^2)/3 + 0.75*(0.14^2+0.14*0.20+0.20^2)/3
    @test abs(sum(hist.nuz)/n - mean_ref) < 7sqrt((second_ref-mean_ref^2)/n)
    low = filter(<(0.11), hist.nuz)
    high = filter(>=(0.14), hist.nuz)
    @test abs(sum(low)/length(low) - 0.105) < 7*0.01/sqrt(12length(low))
    @test abs(sum(high)/length(high) - 0.17) < 7*0.06/sqrt(12length(high))
    # Joint masses occupy two diagonal cells, with known positive covariance.
    h2 = TuneHistogram(([0.1, 0.2, 0.3], [0.4, 0.5, 0.6]), [1.0 0.0; 0.0 1.0])
    _, pair = draw(Linear6DSpec(; optics..., particle_tunes=TuneDistribution(h2; planes=(:nux, :nuy))))
    @test all((pair.nux .< 0.2) .== (pair.nuy .< 0.5))
    covariance = sum((pair.nux .- 0.2).*(pair.nuy .- 0.5))/n
    @test abs(covariance - 0.0025) < 7*0.01/sqrt(n)
    joint_weights = zeros(2, 2, 2)
    joint_weights[1, 1, 1] = 1
    joint_weights[2, 2, 2] = 3
    h3 = TuneHistogram(([0.1, 0.2, 0.3], [0.4, 0.5, 0.6], [-0.03, -0.02, -0.01]), joint_weights)
    _, triple = draw(Linear6DSpec(; optics..., particle_tunes=TuneDistribution(h3; planes=(:nux, :nuy, :nuz))))
    @test all((triple.nux .< 0.2) .== (triple.nuy .< 0.5))
    @test all((triple.nux .< 0.2) .== (triple.nuz .< -0.02))
    @test abs(count(<(0.2), triple.nux)/n - 0.25) < 7sqrt(0.25*0.75/n)
    # A rounded cumulative sum below one must not give a trailing zero-mass
    # bin any probability. Separate bin selection from the interior draw.
    edge_histogram = TuneHistogram([0.0, 1.0, 2.0, 3.0, 4.0], [1.0, 4.0, 1.0, 0.0])
    @test rand(PTProbeBoundaryRNG(true), edge_histogram) == 2.5
    for (edges, weights) in (([0.0, 0.0], [1.0]), ([0.0, Inf], [1.0]),
                            ([0.0, 1.0], [-1.0]), ([0.0, 1.0], [0.0]),
                            ([0.0, 1.0], [NaN]), ([0.0, 1.0, 2.0], [1.0]))
        @test_throws ArgumentError TuneHistogram(edges, weights)
    end
    @test_throws ArgumentError Linear6DSpec(; optics..., particle_tunes=(nux=TuneDistribution(h2),))
end
@testset "Particle tunes: persistent ownership, coordinate resets and refusal recovery" begin
    policies = Any[CPUThreadsExecutionPolicy(threads=4)]
    CUDA_TESTS_ACTIVE && push!(policies, CUDAExecutionPolicy())
    for policy in policies, T in (Float64, Float32)
        @testset let precision=T, execution_policy=policy
            n = 9
            optics = pt_probe_optics(T; periodic=true)
            initial = pt_probe_initial(T; n=n)
            input = pt_probe_labels(T, n)
            spec = Linear6DSpec{T}(; optics..., particle_tunes=input)
            rep = pt_probe_copy(initial, policy)
            task = TrackingTask((spec,); policy=policy)
            @test isempty(particle_tune_tables(task))
            audit = with_execution_audit() do
                execute!(task, rep; turns=1, start_turn=7)
            end
            receipt = only(filter(r -> r.consumer === :particle_tune_initialization, execution_receipts(audit)))
            @test receipt.values.global_n == n && receipt.values.n_local == n
            @test receipt.values.epoch == 0 && receipt.values.initialization_turn == 7
            @test Set(receipt.values.planes) == Set(pt_probe_planes())
            @test receipt.backend === (policy isa CUDAExecutionPolicy ? CUDABackend : CPUThreadsBackend)
            table = only(particle_tune_tables(task))
            @test table.initialization_turn == 7 && table.epoch == 0
            binding = only(values(task.particle_tunes[].bindings))
            owned = binding.tunes
            rotations = binding.rotations
            @test all(a -> typeof(a) === typeof(rep.x), owned)
            @test all(a -> typeof(a) === typeof(rep.x), rotations)
            @test all(a !== b for (a, b) in zip(owned, values(input)))
            # The accessor and original arrays are both independent of tracking.
            input.nux .+= T(0.05)
            table.tunes.nuy .+= T(0.07)
            @test only(particle_tune_tables(task)).tunes.nux != input.nux
            @test only(particle_tune_tables(task)).tunes.nuy != table.tunes.nuy
            original_labels = only(particle_tune_tables(task)).tunes
            # Physical-coordinate changes and a changed shared basis preserve
            # labels, buffers and initialization provenance through recompilation.
            rep.x .+= T(0.001)
            spec.beta1 = T.(1.1 .* optics.beta1)
            spec.beta2 = T.(1.1 .* optics.beta2)
            later = with_execution_audit() do
                execute!(task, rep; turns=2)
            end
            @test isempty(filter(r -> r.consumer === :particle_tune_initialization, execution_receipts(later)))
            @test binding.tunes === owned && binding.rotations === rotations
            @test only(particle_tune_tables(task)).tunes == original_labels
            @test only(particle_tune_tables(task)).initialization_turn == 7
            # A replacement ensemble of the same length is not the same owner.
            other = pt_probe_copy(initial, policy)
            other_before = pt_probe_rows(other)
            prior_next = task.next_turn[]
            @test_throws ArgumentError execute!(task, other; turns=1)
            @test isequal(pt_probe_rows(other), other_before)
            @test task.next_turn[] == prior_next
            @test only(particle_tune_tables(task)).tunes == original_labels
            execute!(task, rep; turns=1)
            @test binding.tunes === owned
            # One replaced coordinate array also refuses, before touching any.
            replacement = Phase6DRep(copy(rep.x), rep.px, rep.y, rep.py, rep.z, rep.pz)
            saved = pt_probe_rows(rep)
            @test_throws ArgumentError execute!(task, replacement; turns=1)
            @test isequal(pt_probe_rows(rep), saved)
            # Clear leaves position, turn and global RNG unchanged, then consumes
            # the edited input in a new epoch on a new explicitly accepted owner.
            seed, method, next_turn = Octopus.global_rng_seed(), Octopus.global_rng_method_code(), task.next_turn[]
            clear_particle_tunes!(task)
            @test isequal(pt_probe_rows(rep), saved)
            @test task.next_turn[] == next_turn
            @test Octopus.global_rng_seed() == seed && Octopus.global_rng_method_code() == method
            @test all(t -> !t.bound && t.epoch == 1, particle_tune_tables(task))
            execute!(task, other; turns=1)
            @test only(particle_tune_tables(task)).tunes == input
            @test only(particle_tune_tables(task)).epoch == 1
            # Reusing the declarative spec in another task creates another owner.
            independent = TrackingTask((spec,); policy=policy)
            execute!(independent, pt_probe_copy(initial, policy); turns=1)
            @test only(values(independent.particle_tunes[].bindings)).tunes !== only(values(task.particle_tunes[].bindings)).tunes
        end
    end
    # One call versus continuation chunks, under both coordinate-dependent
    # labels and an interior map, gives the same fixed experiment.
    for policy in policies
        calls = Ref(0)
        f = (x, px, y, py, z, pz) -> (calls[] += 1; 0.2 + 0.7x - 0.3px)
        spec = Linear6DSpec(; pt_probe_optics(Float64; periodic=true)..., particle_tunes=(nux=f,))
        line = (HKickerSpec(hkick=0.001), spec)
        whole = TrackingTask(line; policy=policy)
        chunks = TrackingTask(line; policy=policy)
        initial = pt_probe_initial(Float64; n=11)
        a, b = pt_probe_copy(initial, policy), pt_probe_copy(initial, policy)
        execute!(whole, a; turns=5)
        for count in (1, 2, 2)
            execute!(chunks, b; turns=count)
        end
        @test calls[] == 22
        @test isequal(pt_probe_rows(a), pt_probe_rows(b))
        @test only(particle_tune_tables(whole)).tunes == only(particle_tune_tables(chunks)).tunes
        # Reset and tune state have separate clear operations. In particular,
        # this checks that task-only does not accidentally mean reset-only.
        reset_calls = Ref(0)
        reset_spec = Linear6DSpec(; pt_probe_optics(Float64; periodic=true)...,
            particle_tunes=(nuy=(x, px, y, py, z, pz) -> (reset_calls[] += 1; 0.3 + y),))
        reset = TrackingTask((PhaseSpaceResetSpec(), HKickerSpec(hkick=0.001), reset_spec); policy=policy)
        r = pt_probe_copy(initial, policy)
        execute!(reset, r; turns=1)
        first_response = pt_probe_rows(r)
        saved_tunes = only(particle_tune_tables(reset))
        snapshot = reset.phase_space_reset[].snapshot
        execute!(reset, r; turns=3)
        @test reset_calls[] == 11
        @test isequal(pt_probe_rows(r), first_response)
        @test only(particle_tune_tables(reset)).tunes == saved_tunes.tunes
        clear_phase_space_reset!(reset)
        @test only(particle_tune_tables(reset)).epoch == saved_tunes.epoch
        execute!(reset, r; turns=1)
        @test reset_calls[] == 11
        new_snapshot = reset.phase_space_reset[].snapshot
        @test new_snapshot !== snapshot
        clear_particle_tunes!(reset)
        @test reset.phase_space_reset[].snapshot === new_snapshot
        execute!(reset, r; turns=1)
        @test reset_calls[] == 22
        @test only(particle_tune_tables(reset)).epoch == saved_tunes.epoch + 1
    end
    # Negative experiment: deliberately constructing a fresh task each turn
    # redraws an amplitude-dependent source. Its final response must disagree
    # with the fixed-label continuation it could otherwise masquerade as.
    redraw_calls = Ref(0)
    redraw_spec = Linear6DSpec(; pt_probe_optics(Float64; periodic=true)...,
        particle_tunes=(nux=(x, px, y, py, z, pz) -> (redraw_calls[] += 1; 0.2 + 2x),))
    fixed_rep = pt_probe_initial(Float64; n=7)
    redrawn_rep = pt_probe_copy(fixed_rep, CPUThreadsExecutionPolicy())
    fixed_task = TrackingTask((redraw_spec,))
    execute!(fixed_task, fixed_rep; turns=3)
    @test redraw_calls[] == 7
    for _ in 1:3
        execute!(TrackingTask((redraw_spec,)), redrawn_rep; turns=1)
    end
    @test redraw_calls[] == 28
    @test !pt_probe_difference(pt_probe_rows(redrawn_rep), pt_probe_rows(fixed_rep), Float64; turns=3).equal
    # A distribution's epoch changes on explicit clear only. Global seed
    # changes do not affect an already bound table.
    stochastic = Linear6DSpec(; pt_probe_optics(Float64)..., particle_tunes=(nuz=TuneDistribution(PTProbeUniform(-0.02, -0.01)),))
    task = TrackingTask((stochastic,))
    rep = pt_probe_initial(Float64; n=17)
    set_global_rng!(seed=pt_probe_seed(), method=:philox)
    execute!(task, rep; turns=1)
    first = only(particle_tune_tables(task))
    set_global_rng!(seed=pt_probe_seed()+1, method=:splitmix)
    execute!(task, rep; turns=1)
    @test only(particle_tune_tables(task)).tunes == first.tunes
    set_global_rng!(seed=pt_probe_seed(), method=:philox)
    clear_particle_tunes!(task)
    execute!(task, rep; turns=1)
    @test only(particle_tune_tables(task)).tunes.nuz != first.tunes.nuz
    @test only(particle_tune_tables(task)).epoch == 1
    # A nominal phase is inert only in an explicitly overridden plane. A
    # changed omitted-plane nominal or changed source requires explicit rearm.
    optics = pt_probe_optics(Float64)
    partial_spec = Linear6DSpec(; optics..., particle_tunes=(nux=0.21,))
    partial_task = TrackingTask((HKickerSpec(hkick=0.001), partial_spec))
    partial_rep = pt_probe_initial(Float64; n=5)
    execute!(partial_task, partial_rep; turns=1)
    partial_labels = only(particle_tune_tables(partial_task)).tunes
    partial_spec.dmu = (optics.dmu[1]+0.1, optics.dmu[2], optics.dmu[3])
    execute!(partial_task, partial_rep; turns=1)
    @test only(particle_tune_tables(partial_task)).tunes == partial_labels
    accepted_dmu = partial_spec.dmu
    partial_spec.dmu = (accepted_dmu[1], accepted_dmu[2]+0.1, accepted_dmu[3])
    before_refusal = pt_probe_rows(partial_rep)
    @test_throws ArgumentError execute!(partial_task, partial_rep; turns=1)
    @test isequal(pt_probe_rows(partial_rep), before_refusal)
    partial_spec.dmu = accepted_dmu
    execute!(partial_task, partial_rep; turns=1)
    original_source = partial_spec.particle_tunes
    partial_spec.particle_tunes = (nux=0.24,)
    before_refusal = pt_probe_rows(partial_rep)
    @test_throws ArgumentError execute!(partial_task, partial_rep; turns=1)
    @test isequal(pt_probe_rows(partial_rep), before_refusal)
    partial_spec.particle_tunes = original_source
    execute!(partial_task, partial_rep; turns=1)
    @test only(particle_tune_tables(partial_task)).tunes == partial_labels
    # A failed clear/recursive operation inside user preparation cannot erase
    # the outer execution's ownership guard or install a half table.
    active_task = Ref{Any}(nothing)
    attempt_clear = Ref(true)
    f = (args...) -> (attempt_clear[] && clear_particle_tunes!(active_task[]); 0.2)
    active_task[] = TrackingTask((Linear6DSpec(; optics..., particle_tunes=(nux=f,)),))
    active_rep = pt_probe_initial(Float64; n=5)
    @test_throws ArgumentError execute!(active_task[], active_rep; turns=1)
    @test all(t -> !t.bound, particle_tune_tables(active_task[]))
    attempt_clear[] = false
    execute!(active_task[], active_rep; turns=1)
    @test only(particle_tune_tables(active_task[])).bound
    # Invalid first callback entrance is refused before any callback, even
    # when the invalid particle is late in the array. Coordinate-independent
    # labels still cover dead slots and survive subsequent losses.
    for policy in policies
        calls = Ref(0)
        spec = Linear6DSpec(; pt_probe_optics(Float64)..., particle_tunes=(nux=(args...) -> (calls[] += 1; 0.2),))
        bad = TrackingTask((spec,); policy=policy)
        dead = pt_probe_initial(Float64; n=5)
        dead.x[end] = NaN
        rep = pt_probe_copy(dead, policy)
        @test_throws ArgumentError execute!(bad, rep; turns=1)
        @test calls[] == 0
        @test all(t -> !t.bound, particle_tune_tables(bad))
        # Recover on the same storage after deliberately restoring coordinates.
        copyto!(rep.x, pt_probe_initial(Float64; n=5).x)
        execute!(bad, rep; turns=1)
        @test calls[] == 5 && only(particle_tune_tables(bad)).bound
        labels = pt_probe_labels(Float64, 5)
        independent = TrackingTask((Linear6DSpec(; pt_probe_optics(Float64)..., particle_tunes=labels),); policy=policy)
        rep2 = pt_probe_copy(dead, policy)
        execute!(independent, rep2; turns=1)
        @test only(particle_tune_tables(independent)).tunes == labels
        @test isnan(Array(rep2.x)[end])
    end
end
@testset "Particle tunes: fixed-label symplecticity and analytic phase-mixing response" begin
    policies = Any[CPUThreadsExecutionPolicy(threads=4)]
    CUDA_TESTS_ACTIVE && push!(policies, CUDAExecutionPolicy())
    for policy in policies, T in (Float64, Float32)
        optics = pt_probe_optics(T)
        labels = pt_probe_labels(T, 3)
        task = TrackingTask((Linear6DSpec{T}(; optics..., particle_tunes=labels),); policy=policy)
        rep = pt_probe_copy(pt_probe_initial(T; n=3), policy)
        execute!(task, rep; turns=1)
        matrices = [zeros(Float64, 6, 6) for _ in 1:3]
        # Apply the actual fixed-label runtime to each coordinate basis vector;
        # no callback is re-evaluated while measuring the linear Jacobian.
        for column in 1:6
            for (j, array) in enumerate(coordinate_arrays(rep))
                fill!(array, T(j == column))
            end
            execute!(task, rep; turns=1)
            rows = pt_probe_rows(rep)
            for particle in 1:3
                matrices[particle][:, column] = rows[particle, :]
            end
        end
        J = zeros(6, 6)
        for j in 1:3
            J[2j-1, 2j] = 1
            J[2j, 2j-1] = -1
        end
        for (i, M) in enumerate(matrices)
            @test norm(transpose(M)*J*M - J, Inf) <= 128eps(T)*max(1, norm(M, Inf)^2)
            reference = Float64.(pt_probe_matrix(optics, labels, i))
            @test pt_probe_difference(M, reference, T).equal
        end
        periodic = pt_probe_optics(T; periodic=true)
        stable = pt_probe_copy(pt_probe_initial(T; n=3), policy)
        start = BigFloat.(transpose(pt_probe_rows(stable)))
        A = pt_probe_basis(periodic.beta1, periodic.alpha1, periodic.zeta1, periodic.eta1, periodic.R1)
        q0 = inv(A) * start
        periodic_task = TrackingTask((Linear6DSpec{T}(; periodic..., particle_tunes=labels),); policy=policy)
        execute!(periodic_task, stable; turns=256)
        q1 = inv(A) * BigFloat.(transpose(pt_probe_rows(stable)))
        for plane in 1:3, particle in 1:3
            before = abs2(q0[2plane-1, particle]) + abs2(q0[2plane, particle])
            after = abs2(q1[2plane-1, particle]) + abs2(q1[2plane, particle])
            @test abs(after/before - 1) <= 256eps(T)*256
        end
        for kicks in (false, true), spread in (false, true)
            @testset let precision=T, execution_policy=policy, prescribed_kicks=kicks, tune_spread=spread
                response = pt_probe_response(policy; T=T, turns=kicks ? 24 : 128, kicks=kicks, spread=spread)
                @test response.max_ratio <= 1
                @test response.centroid_gap <= 128eps(T)*response.turns*0.01
                @test response.covariance_gap <= 256eps(T)*response.turns*0.01^2
                if !kicks
                    @test response.action_relative <= 128eps(T)*response.turns
                    @test response.phasor_gap <= 128eps(T)*response.turns
                end
            end
        end
    end
    # Unsupported routes refuse without invoking a source or advancing a beam.
    calls = Ref(0)
    spec = Linear6DSpec(; pt_probe_optics(Float64)..., particle_tunes=(nux=(args...) -> (calls[] += 1; 0.2),))
    op = compile_runtime(spec)
    @test_throws ArgumentError Matrix(op)
    @test_throws ArgumentError op(zeros(6)...)
    @test_throws ArgumentError one_turn_matrix((spec,))
    @test_throws ArgumentError analyze(TwissDispersionAnalysis(), (spec,))
    @test calls[] == 0
    rep = pt_probe_initial(Float64)
    initial = pt_probe_rows(rep)
    @test_throws ArgumentError track!(rep, (compile_runtime(HKickerSpec(hkick=0.1)), op), 1)
    @test isequal(pt_probe_rows(rep), initial)
    for line in ((BeamLine("nested_tunes", spec; x_offset=0.01),),
                 (Linear6DSpec(; pt_probe_optics(Float64)..., particle_tunes=(nux=0.2,), x_offset=0.01),))
        @test_throws ArgumentError execute!(TrackingTask(line), rep; turns=1)
        @test isequal(pt_probe_rows(rep), initial)
    end
    action = _CountingTurnAction()
    @test_throws ArgumentError execute!(TrackingTask((spec,); hooks=(action,)), rep; turns=1)
    @test action.calls[] == 0 && calls[] == 0
    # Both strong-strong line entrances refuse before either beam moves.
    cpu = CPUThreadsExecutionPolicy(threads=1)
    makebeam(id) = Beam(5, cpu, Float64; charge=-1.0, mc2=EMASS_EV,
        E0=10.0e9, npart=1.7e11, rng_id=id)
    ip = StrongStrongCollision(:ip)
    for side in (1, 2)
        line1, line2 = side == 1 ? ((spec, ip), (ip,)) : ((ip,), (spec, ip))
        strong = StrongStrongTask(line1, line2; policy=cpu)
        beams = (makebeam(0x505401), makebeam(0x505402))
        before = map(b -> pt_probe_rows(b.rep), beams)
        @test_throws ArgumentError execute!(strong, beams...; turns=1)
        @test strong.next_turn[] == 0
        @test all(isequal(pt_probe_rows(b.rep), rows) for (b, rows) in zip(beams, before))
    end
end
@testset "Particle tunes: shared stochastic source-band warnings" begin
    optics = pt_probe_optics(Float64)
    distribution = TuneDistribution(PTProbeUniform(0.2, 0.21))
    shared = Linear6DSpec(; optics..., particle_tunes=(nux=distribution,))
    @test_logs (:warn, r"multiple particle-tune placements share an rng_id and named source band") TrackingTask((shared, shared))
    stream = Octopus._unheld_rng_id(next_rng_id!() + 1_000_000)
    x = Linear6DSpec(; optics..., particle_tunes=(nux=distribution,), rng_id=stream)
    other_x = Linear6DSpec(; optics..., particle_tunes=(nux=distribution,), rng_id=stream)
    y = Linear6DSpec(; optics..., particle_tunes=(nuy=distribution,), rng_id=stream)
    @test_logs (:warn, r"multiple particle-tune placements share an rng_id and named source band") TrackingTask((x, other_x))
    @test_logs TrackingTask((x, y))
    ordinary = Linear6DSpec(; optics..., particle_tunes=(nux=0.2,))
    @test_logs TrackingTask((ordinary, ordinary))
    fresh_stream = Octopus._unheld_rng_id(stream + 1)
    changed = Linear6DSpec(; optics..., particle_tunes=(nux=distribution,), rng_id=fresh_stream)
    override = Octopus.LineEntry(changed, [("tunes", 1)], Set{Symbol}(), Dict{Symbol,Any}(:rng_id => stream))
    @test_logs (:warn, r"multiple particle-tune placements share an rng_id and named source band") TrackingTask((x, override))
end
@testset "Particle tunes: clearing and disabling preserves an admitted failed run" begin
    enabled = Ref(false)
    spec = Linear6DSpec(beta1=(1.0, 1.0, 1.0), dmu=(0.3, 0.4, -0.05), particle_tunes=(nux=0.21,))
    aperture = ApertureSpec(shape=:rectangle, x_limit=1.0, y_limit=1.0, name="removed_tunes_loss")
    task = TrackingTask((spec, aperture, PTProbeFailSecond(enabled)); policy=CPUThreadsExecutionPolicy(threads=1))
    previous = Phase6DRep(ntuple(_ -> fill(0.001, 2), 6)...)
    execute!(task, previous; turns=1)
    old_record = loss_record(task)
    clear_particle_tunes!(task)
    spec.particle_tunes = nothing
    enabled[] = true
    current = Phase6DRep([2.0, 0.001], zeros(2), zeros(2), zeros(2), zeros(2), zeros(2))
    @test_throws Exception execute!(task, current; turns=1)
    @test !isfinite(current.x[1])
    @test task.loss_owner[].value === current.x
    @test loss_record(task) !== old_record
    @test sum(Octopus.loss_counts(loss_record(task))) == 1
end
@testset "Particle tunes: concurrent admission is atomic and releases its guard" begin
    @test Threads.nthreads(:default) >= 2
    result = pt_probe_concurrent_admission()
    @test result.arrived == 1
    @test length(result.results) == 2
    @test count(r -> r.ok, result.results) == 1
    @test count(r -> !r.ok && occursin("concurrently or recursively", r.error), result.results) == 1
    @test !result.running_before_clear
    @test length(result.clear_errors) == 2
    @test all(error -> error isa ArgumentError && occursin("while", sprint(showerror, error)), result.clear_errors)
    @test result.guards_after_clear == [1, 1]
    @test result.clears_after_run == (true, true)
    @test only(particle_tune_tables(result.task)).bound
end
@testset "Particle tunes: immutable coordinate views retain identity across GC" begin
    view_rep() = Phase6DRep(map(a -> view(a, 2:7), ntuple(_ -> zeros(8), 6))...)
    policy = CPUThreadsExecutionPolicy(threads=1)
    for kind in (:particle_tunes, :phase_space_reset)
        spec = kind === :particle_tunes ?
            Linear6DSpec(beta1=(1.0, 1.0, 1.0), dmu=(0.3, 0.4, -0.05), particle_tunes=(nux=0.21,)) :
            PhaseSpaceResetSpec()
        task = TrackingTask((spec,); policy=policy)
        rep = view_rep()
        execute!(task, rep; turns=1)
        previous = kind === :particle_tunes ? only(particle_tune_tables(task)).tunes : phase_space_reset_summary(task)
        GC.gc()
        @test execute!(task, rep; turns=1) !== nothing
        if kind === :particle_tunes
            @test only(particle_tune_tables(task)).tunes == previous
        else
            current = phase_space_reset_summary(task)
            @test current.completed_trials == previous.completed_trials == 1
            @test current.last_trial.reference_epoch == previous.last_trial.reference_epoch
            @test current.last_trial.capture_turn == previous.last_trial.capture_turn
        end
        @test_throws ArgumentError execute!(task, view_rep(); turns=1)
    end
    aperture = ApertureSpec(shape=:rectangle, x_limit=1.0, y_limit=1.0, name="view_loss")
    task = TrackingTask((aperture,); policy=policy, loss_report=false)
    rep = view_rep()
    rep.x[1] = 2.0
    execute!(task, rep; turns=1)
    previous = loss_record(task)
    GC.gc()
    @test task.loss_owner[].value === rep.x
    execute!(task, rep; turns=1)
    @test loss_record(task) === previous
    @test loss_counts(previous) == [1]
    @test loss_summary(rep, task).unattributed == 0
    # StrongStrongTask uses the same owner discriminator per beam. Exercise
    # that binding boundary directly, without adding a collision to this test.
    ip = StrongStrongCollision(:ip)
    strong = StrongStrongTask((aperture, ip), (ip,); policy=policy)
    strong_rep = view_rep()
    strong_previous = Octopus._ensure_loss_record!(strong, 1, strong_rep)
    strong_previous.counts[1] = 1
    GC.gc()
    @test strong.loss_owners[1][].value === strong_rep.x
    @test Octopus._ensure_loss_record!(strong, 1, strong_rep) === strong_previous
    @test loss_counts(strong_previous) == [1]
    @test Octopus._ensure_loss_record!(strong, 1, view_rep()) !== strong_previous
end
@testset "Phase-space reset: independent one-turn oracle on CPU and CUDA" begin
    include(joinpath(pkgdir(Octopus), "test", "phase_space_reset_probe.jl"))
    policies = Any[CPUThreadsExecutionPolicy(threads=4)]
    CUDA_TESTS_ACTIVE && push!(policies, CUDAExecutionPolicy())
    for T in (Float64, Float32)
        kinds = T === Float64 ? psr_probe_kinds() : (:table, :pink)
        for kind in kinds
            line = psr_probe_line(T, kind)
            cpu_result = nothing
            for policy in policies
                @testset let precision=T, noise=kind, execution_policy=typeof(policy)
                    result = psr_probe_verify(policy, mktempdir(); T=T, kind=kind,
                                              line_override=line)
                    @test psr_probe_pass(result)
                    @test result.coordinates.bitwise
                    @test result.starts_exact
                    @test result.noise_equal
                    @test result.row_count == 68
                    @test all(==(1.0), result.trials.completed)
                    @test all(==(1.0), result.trials.folded)
                    @test all(==(17.0), result.trials.live)
                    @test result.window_summary.completed_trials == 4
                    @test result.window_summary.last_trial.completed && result.window_summary.last_trial.folded
                    operations = filter(r -> r.consumer === :phase_space_reset, result.receipts)
                    @test [r.values.operation for r in operations] == [:capture, :restore, :restore, :restore]
                    trial_receipts = filter(r -> r.consumer === :phase_space_reset_trial, result.receipts)
                    @test length(trial_receipts) == 4
                    @test all(r -> r.values.flush_mode === :per_trial && !r.values.capacity_applies, trial_receipts)
                    if kind in (:table, :white, :pink)
                        @test result.noise_count == 4
                        @test length(unique(values(result.noise))) > 1
                    else
                        @test result.noise_count == 0
                    end
                    if policy isa CPUThreadsExecutionPolicy
                        cpu_result = result
                    else
                        # Established tracking-backend tolerance, with a
                        # Float32 scale derived from the fixture's precision.
                        comparison = psr_probe_backend_difference(result.rows, cpu_result.rows, T)
                        @test comparison.equal
                        @test comparison.identity_equal && comparison.loss_mask_equal
                        @test result.noise == cpu_result.noise
                    end
                end
            end
        end
    end
    CUDA_TESTS_ACTIVE || @test_skip "CUDA inactive: reset device storage and GPU one-turn oracle were not exercised"

    # Falsify the independent oracle with the two plausible wrong experiments:
    # evolving the same beam, and reusing the turn-zero noise realization.
    policy = CPUThreadsExecutionPolicy(threads=4)
    control = psr_probe_verify(policy, mktempdir(); kind=:table)
    evolving = psr_probe_copy(control.initial, policy)
    execute!(TrackingTask(control.line; policy=policy), evolving; turns=4)
    final_reference = control.rows[control.rows[:, 1] .== 3, 3:8]
    @test !psr_probe_difference(hcat(coordinate_arrays(evolving)...), final_reference).equal
    repeated_zero = psr_probe_copy(control.initial, policy)
    execute!(TrackingTask(control.line; policy=policy), repeated_zero; turns=1, start_turn=0)
    next_reference = control.rows[control.rows[:, 1] .== 1, 3:8]
    @test !psr_probe_difference(hcat(coordinate_arrays(repeated_zero)...), next_reference).equal
    # A micrometre-scale error cannot hide under an unscaled Float32 atol.
    bad_scale = copy(control.rows)
    bad_scale[1, 3] += 1e-6
    @test !psr_probe_backend_difference(bad_scale, control.rows, Float32).equal

    for policy in policies, T in (Float64, Float32)
        @testset let loss_policy=typeof(policy), precision=T
            result = psr_probe_verify(policy, mktempdir(); T=T, kind=:table,
                                      losses=true, chunks=(1, 1, 2))
            @test psr_probe_pass(result)
            @test result.losses.bitwise
            @test result.window_summary.completed_trials == 2
            @test result.window_summary.last_trial.turn == 3
            @test all(result.trials.dead .== result.trials.logged)
            @test all(iszero, result.trials.unattributed)
            @test sum(result.trials.logged) == size(result.reset_loss_rows, 1)
            @test any(>(0), result.trials.logged)
            @test any(iszero, result.trials.logged)
            # A sample that dies under one table value must be retried and
            # can survive at a later value, not disappear from the ensemble.
            @test length(unique(result.reset_loss_rows[:, 2])) < size(result.reset_loss_rows, 1)
            @test all(isfinite, result.rows[result.rows[:, 1] .== 3, 3:8])
            @test all(==(17.0), result.trials.particles)
        end
    end
end
@testset "Phase-space reset: lifecycle, ownership, exact restoration and refusals" begin
    policies = Any[CPUThreadsExecutionPolicy(threads=1), CPUThreadsExecutionPolicy(threads=4)]
    CUDA_TESTS_ACTIVE && push!(policies, CUDAExecutionPolicy())
    for policy in policies, T in (Float32, Float64)
        @testset let policy_type=typeof(policy), precision=T
            original = psr_probe_initial(T; n=7)
            original.x[1] = -zero(T)
            rep = psr_probe_copy(original, policy)
            task = TrackingTask((PhaseSpaceResetSpec{T}(),); policy=policy)
            execute!(task, rep; turns=0)
            @test phase_space_reset_summary(task).completed_trials == 0
            @test task.phase_space_reset[] === nothing || task.phase_space_reset[].snapshot === nothing
            first_audit = with_execution_audit() do
                execute!(task, rep; turns=1, start_turn=3)
            end
            capture = only(filter(r -> r.consumer === :phase_space_reset, execution_receipts(first_audit)))
            @test capture.values.operation === :capture
            @test capture.values.turn == 3 && capture.values.capture_turn == 3
            @test capture.values.local_particles == capture.values.global_particles == 7
            saved = task.phase_space_reset[].snapshot
            @test all(a !== b for (a, b) in zip(coordinate_arrays(saved), coordinate_arrays(rep)))
            @test all(typeof(a) === typeof(b) for (a, b) in zip(coordinate_arrays(saved), coordinate_arrays(rep)))
            @test all(isequal(Array(a), b) for (a, b) in zip(coordinate_arrays(saved), coordinate_arrays(original)))
            for (i, array) in enumerate(coordinate_arrays(rep))
                array .+= T(i)
            end
            second_audit = with_execution_audit() do
                execute!(task, rep; turns=1)
            end
            restore = only(filter(r -> r.consumer === :phase_space_reset, execution_receipts(second_audit)))
            @test restore.values.operation === :restore && restore.values.turn == 4
            @test task.phase_space_reset[].snapshot === saved
            @test all(isequal(Array(a), b) for (a, b) in zip(coordinate_arrays(rep), coordinate_arrays(original)))
            @test signbit(Array(rep.x)[1])
            summary = phase_space_reset_summary(task)
            @test summary.completed_trials == 1
            @test summary.last_trial.turn == 4
            other = psr_probe_copy(original, policy)
            @test_throws ArgumentError execute!(task, other; turns=1)
            @test phase_space_reset_summary(task).last_trial.turn == 4
            replacement = Phase6DRep(copy(rep.x), rep.px, rep.y, rep.py, rep.z, rep.pz)
            @test_throws ArgumentError execute!(task, replacement; turns=1)
            execute!(task, rep; turns=1, start_turn=1)
            @test phase_space_reset_summary(task).last_trial.turn == 1
            @test task.phase_space_reset[].snapshot === saved
            seed, method, next_turn = Octopus.global_rng_seed(), Octopus.global_rng_method_code(), task.next_turn[]
            epoch = task.phase_space_reset[].reference_epoch
            clear_phase_space_reset!(task)
            @test task.next_turn[] == next_turn
            @test Octopus.global_rng_seed() == seed && Octopus.global_rng_method_code() == method
            @test phase_space_reset_summary(task) === nothing
            other.x .+= T(0.125)
            execute!(task, other; turns=1)
            @test task.phase_space_reset[].reference_epoch > epoch
            @test all(isequal(Array(a), Array(b)) for (a, b) in
                      zip(coordinate_arrays(task.phase_space_reset[].snapshot), coordinate_arrays(other)))
            # Scalar and low-level refusals occur before any particle changes.
            runtime = compile_runtime(PhaseSpaceResetSpec{T}())
            @test_throws ArgumentError runtime(ntuple(_ -> zero(T), 6)...)
            before = map(a -> Array(a), coordinate_arrays(other))
            @test_throws ArgumentError track!(other, (runtime,), 2; policy=policy)
            @test all(isequal(Array(a), b) for (a, b) in zip(coordinate_arrays(other), before))
            @test_throws ArgumentError track!(other, (runtime,), 1; policy=policy,
                                              context=TrackingContext(turn=9))
            @test all(isequal(Array(a), b) for (a, b) in zip(coordinate_arrays(other), before))
            @test_throws ArgumentError track!(other, (compile_runtime(DriftSpec{T}(L=T(1))), runtime),
                                              1; policy=policy)
            @test all(isequal(Array(a), b) for (a, b) in zip(coordinate_arrays(other), before))
        end
    end
    @test supported_tracking_methods(PhaseSpaceResetSpec) == [NonSymplectic6DMap]
    @test Set(T for T in registered_element_specs() if Octopus._requires_tracking_task(T)) ==
          Set([ElementSpec{:phase_space_reset}])
    @test !(TwissDispersionAnalysis in supported_analyses(PhaseSpaceResetSpec))
    @test_throws MethodError compile_runtime(PhaseSpaceResetSpec(tracking_method=Symplectic6DMap()))
    @test_throws ArgumentError one_turn_matrix((PhaseSpaceResetSpec(),))
    @test_throws ArgumentError Octopus._split_strong_strong_line((PhaseSpaceResetSpec(),), nothing)
    # Both beams and a kept-whole nested line must refuse before a live
    # strong-strong task mutates either ensemble or advances its turn.
    cpu = CPUThreadsExecutionPolicy(threads=1)
    makebeam(id) = Beam(8, cpu, Float64; charge=-1.0, mc2=EMASS_EV,
        E0=10.0e9, npart=1.7e11, rng_id=id)
    ip = StrongStrongCollision(:ip)
    for line in ((PhaseSpaceResetSpec(), ip),
                 (BeamLine("buried", PhaseSpaceResetSpec(); x_offset=0.01), ip)), reset_beam in (1, 2)
        line1, line2 = reset_beam == 1 ? (line, (ip,)) : ((ip,), line)
        task = StrongStrongTask(line1, line2; policy=cpu)
        beams = (makebeam(0x3211), makebeam(0x3212))
        initial = map(b -> map(copy, coordinate_arrays(b.rep)), beams)
        err = try
            execute!(task, beams...; turns=1)
            nothing
        catch error
            error
        end
        @test err isa ArgumentError && occursin("joint reset", sprint(showerror, err))
        @test task.next_turn[] == 0
        @test all(isequal(a, b) for (beam, saved) in zip(beams, initial)
                  for (a, b) in zip(coordinate_arrays(beam.rep), saved))
    end
    for key in Octopus._PLACEMENT_PARAM_KEYS
        value = key === :misalign_convention ? :madx : 0.01
        @test_throws ArgumentError compile_runtime(PhaseSpaceResetSpec(; NamedTuple{(key,)}((value,))...))
    end
    for elements in ((DriftSpec(L=0.1), PhaseSpaceResetSpec()),
                     (PhaseSpaceResetSpec(), PhaseSpaceResetSpec()),
                     (BeamLine("hidden", PhaseSpaceResetSpec(); x_offset=0.01),))
        rep = psr_probe_initial(Float64)
        original = map(copy, coordinate_arrays(rep))
        @test_throws ArgumentError execute!(TrackingTask(elements), rep; turns=1)
        @test all(isequal(a, b) for (a, b) in zip(coordinate_arrays(rep), original))
    end
    @test_throws ArgumentError execute!(TrackingTask((PhaseSpaceResetSpec(),); loss_report=false),
                                        psr_probe_initial(Float64); turns=1)
    # Recompiling a changed physical map keeps the experimental reference.
    shared_reset = PhaseSpaceResetSpec()
    kick = HKickerSpec(hkick=1e-3)
    original = psr_probe_initial(Float64; n=3)
    initial_px = copy(original.px)
    task = TrackingTask((shared_reset, kick))
    execute!(task, original; turns=1)
    snapshot = task.phase_space_reset[].snapshot
    compiled = task.runtime_entries_cache[]
    kick.hkick = 2e-3
    execute!(task, original; turns=1)
    @test task.runtime_entries_cache[] !== compiled
    @test task.phase_space_reset[].snapshot === snapshot
    @test original.px == initial_px .+ 2e-3
    independent = psr_probe_initial(Float64; n=3)
    independent.x .+= 0.25
    other_task = TrackingTask((shared_reset,))
    execute!(other_task, independent; turns=1)
    @test other_task.phase_space_reset[].snapshot !== snapshot
    @test other_task.phase_space_reset[].snapshot.x == independent.x
    @test snapshot.x != independent.x
    action = _CountingTurnAction()
    @test_throws ArgumentError execute!(TrackingTask((PhaseSpaceResetSpec(),); hooks=(action,)),
                                        psr_probe_initial(Float64); turns=1)
    @test action.calls[] == 0
    for dim in 1:6
        rep = psr_probe_initial(Float64)
        coordinate_arrays(rep)[dim][1] = NaN
        task = TrackingTask((PhaseSpaceResetSpec(),))
        @test_throws ArgumentError execute!(task, rep; turns=1)
        @test phase_space_reset_summary(task) === nothing
        @test task.phase_space_reset[] === nothing || task.phase_space_reset[].snapshot === nothing
    end
    # A coordinate array can be resized in place without changing its owner
    # identity. Refuse all six length/axes changes before a restore writes x.
    rep = psr_probe_initial(Float64; n=7)
    task = TrackingTask((PhaseSpaceResetSpec(),))
    execute!(task, rep; turns=1)
    rep.x .+= 1.0
    before_x = copy(rep.x)
    resize!(rep.py, 8)
    @test_throws ArgumentError execute!(task, rep; turns=1)
    @test isequal(rep.x, before_x)
    malformed = psr_probe_initial(Float64; n=7)
    resize!(malformed.pz, 6)
    @test_throws ArgumentError execute!(TrackingTask((PhaseSpaceResetSpec(),)), malformed; turns=1)

    if CUDA_TESTS_ACTIVE
        # The host-copy spy is narrower than the production fallback, never
        # overwrites it, and is removed in finally. Its positive control makes
        # the check fail if the spy stopped intercepting a host copy: since plan
        # step 4 (review lead R2-4) `count_dead` reduces on the device and no
        # longer reaches it, so the control is `beam_statistics`, which still
        # copies, and `count_dead` is pinned free of the copy beside it.
        device = psr_probe_copy(psr_probe_initial(Float64; n=9), CUDAExecutionPolicy())
        task = TrackingTask((PhaseSpaceResetSpec(), ApertureSpec(x_limit=5e-4));
                            policy=CUDAExecutionPolicy())
        @eval function Octopus._host_coordinate_arrays(rep::Octopus.Phase6DRep{A}) where {A<:Octopus.CUDA.CuArray}
            error("phase-space reset host-copy spy")
        end
        spy_method = which(Octopus._host_coordinate_arrays, (typeof(device),))
        try
            @test_throws ErrorException Base.invokelatest(beam_statistics, device)
            @test Base.invokelatest(Octopus.count_dead, device) isa Int
            audit = with_execution_audit() do
                Base.invokelatest(execute!, task, device; turns=3)
            end
            flags = task.phase_space_reset[].ledger.live_flags
            @test flags isa Octopus.CUDA.CuArray
            Base.invokelatest(execute!, task, device; turns=2)
            @test task.phase_space_reset[].ledger.live_flags === flags
            @test phase_space_reset_summary(task).completed_trials == 2
            checks = filter(r -> r.consumer === :phase_space_reset_liveness, execution_receipts(audit))
            @test !isempty(checks)
            @test all(r -> r.values.reduction === :device && r.values.host_coordinate_copies == 0, checks)
        finally
            Base.delete_method(spy_method)
        end
        @test Base.invokelatest(Octopus.count_dead, device) >= 0
    end
end
@testset "Phase-space reset: trial output, replay, recapture and failures" begin
    # Read-only entry observation may precede the first tracking position.
    # A named, flattened line keeps the reset's chosen diagnostic identity.
    mktempdir() do directory
        path = joinpath(directory, "named.h5")
        original = psr_probe_initial(Float64; n=3)
        entry = ScheduledObserver(CoordinateSnapshotObserver(name="entry"))
        line = BeamLine("experiment", entry, PhaseSpaceResetSpec(name="reference"), HKickerSpec(hkick=1e-3))
        task = TrackingTask(line; artifact=RunArtifact(path))
        execute!(task, original; turns=2)
        rows = psr_probe_snapshot_rows(path, "entry")
        @test rows[rows[:, 1] .== 1, 4] == rows[rows[:, 1] .== 0, 4] .+ 1e-3
        @test read(TaskOutput(path), :reset_trials; name="reference").turn == [0.0, 1.0]
        @test Set(keys(read(TaskOutput(path), :reset_trials))) == Set(["reference"])
        @test phase_space_reset_summary(task).completed_trials == 2
    end
    mktempdir() do directory
        path = joinpath(directory, "trials.h5")
        aperture = ApertureSpec(x_limit=5e-4, name="COLL")
        rep = psr_probe_initial(Float64; n=7)
        observer = _PhaseResetFailureObserver(1, false)
        task = TrackingTask((PhaseSpaceResetSpec(), aperture);
            hooks=(observer,), artifact=RunArtifact(path; append=true, capacity=2))
        err = try
            execute!(task, rep; turns=3)
            nothing
        catch error
            error
        end
        @test err isa ErrorException && occursin("reset trial observer failure", sprint(showerror, err))
        summary = phase_space_reset_summary(task)
        @test summary.completed_trials == 1
        @test summary.attempted_particle_trials == 7
        @test !summary.last_trial.completed && !summary.last_trial.folded
        @test task.next_turn[] == 0
        stored = read(TaskOutput(path), :reset_trials; name="reset")
        @test stored.turn == [0.0, 1.0]
        @test stored.completed == [1.0, 0.0]
        @test stored.folded == [1.0, 0.0]
        events = read(TaskOutput(path), :reset_losses; name="reset")
        @test !isempty(events.turn)
        @test all(iszero, events.completed[events.turn .== 1])
        @test all(iszero, events.folded[events.turn .== 1])
        observer.failure_turn = -1
        execute!(task, rep; turns=3)
        stored = read(TaskOutput(path), :reset_trials; name="reset")
        @test stored.turn == [0.0, 1.0, 2.0]
        @test all(==(1.0), stored.completed)
        @test all(==(1.0), stored.folded)
        @test phase_space_reset_summary(task).completed_trials == 3
        events = read(TaskOutput(path), :reset_losses; name="reset")
        @test length(unique(zip(events.turn, events.particle_id))) == length(events.turn)
        @test all(stored.logged .== stored.logged[1])
        @test loss_summary(rep, task).logged == stored.logged[end]
        @test loss_summary(rep, task).logged < sum(stored.logged)
        @test !haskey(read(TaskOutput(path)), "losses")
        @test read(TaskOutput(path), :reset_trials; name="reset", column=:turn) == stored.turn
        @test Set(keys(read(TaskOutput(path), :reset_trials))) == Set(["reset"])

        # Recapture labels the new X0 without touching old rows. A new task
        # appending to the same artifact receives a third, unique epoch.
        epoch = maximum(stored.reference_epoch)
        old_turn = task.next_turn[]
        clear_phase_space_reset!(task)
        @test task.next_turn[] == old_turn
        @test read(TaskOutput(path), :reset_trials; name="reset").turn == stored.turn
        for array in coordinate_arrays(rep)
            fill!(array, 0.0)
        end
        execute!(task, rep; turns=1)
        stored = read(TaskOutput(path), :reset_trials; name="reset")
        @test stored.reference_epoch[end] > epoch
        @test stored.capture_turn[end] == 3
        @test stored.logged[end] == 0
        epoch2 = stored.reference_epoch[end]
        next_task = TrackingTask((PhaseSpaceResetSpec(), aperture);
            artifact=RunArtifact(path; append=true))
        execute!(next_task, psr_probe_initial(Float64; n=7); turns=1, start_turn=4)
        stored = read(TaskOutput(path), :reset_trials; name="reset")
        @test stored.reference_epoch[end] > epoch2
        @test stored.capture_turn[end] == 4
        @test stored.turn == Float64.(0:4)
        # Same count with different names cannot reinterpret aperture_i.
        bad_task = TrackingTask((PhaseSpaceResetSpec(), ApertureSpec(x_limit=5e-4, name="OTHER"));
            artifact=RunArtifact(path; append=true))
        @test_throws ArgumentError execute!(bad_task, psr_probe_initial(Float64; n=7);
                                             turns=1, start_turn=2)
        @test read(TaskOutput(path), :reset_trials; name="reset").turn == stored.turn
        @test read(TaskOutput(path), :reset_trials; name="reset").reference_epoch == stored.reference_epoch
    end

    # A later observer finalizer failure cannot make already-observed turns
    # partial. This also checks the final trial without a following reset.
    observer = _PhaseResetFailureObserver(-1, true)
    task = TrackingTask((PhaseSpaceResetSpec(),); hooks=(observer,))
    @test_throws ErrorException execute!(task, psr_probe_initial(Float64); turns=2)
    @test phase_space_reset_summary(task).completed_trials == 2
    @test phase_space_reset_summary(task).last_trial.completed && phase_space_reset_summary(task).last_trial.folded

    # Domain deaths remain visible before every reset, including no-aperture
    # lines with no output artifact; finite capture alone cannot certify them.
    rep = Phase6DRep([0.0], [2.0], [0.0], [0.0], [0.0], [0.0])
    task = TrackingTask((PhaseSpaceResetSpec(), DriftSpec(L=0.1)))
    @test_logs (:warn, r"phase-space reset trial") (:warn, r"phase-space reset trial") execute!(task, rep; turns=2)
    @test phase_space_reset_summary(task).unattributed_loss_events == 2
    @test phase_space_reset_summary(task).aperture_loss_events == 0

    # In an all-lost trial, aperture attribution and a later domain failure
    # stay distinct, and both original samples are attempted again.
    rep = Phase6DRep([0.01, 0.0], [0.0, 2.0], zeros(2), zeros(2), zeros(2), zeros(2))
    task = TrackingTask((PhaseSpaceResetSpec(), ApertureSpec(x_limit=0.001), DriftSpec(L=0.1)))
    @test_logs (:warn, r"phase-space reset trial") (:warn, r"phase-space reset trial") execute!(task, rep; turns=2)
    summary = phase_space_reset_summary(task)
    @test summary.attempted_particle_trials == 4 && summary.survivor_particle_trials == 0
    @test summary.aperture_loss_events == 2 && summary.unattributed_loss_events == 2
    @test summary.last_trial.dead == 2 && summary.last_trial.logged == 1
end
@testset "Phase-space reset: refused reuse preserves active and prior trials" begin
    for output in (false, true)
        @testset let artifact=output
            observer = _PhaseResetReentrantObserver(Ref{Any}(nothing), Any[], Any[])
            path = output ? tempname() * ".h5" : nothing
            task = TrackingTask((PhaseSpaceResetSpec(), DriftSpec(L=0.5));
                                hooks=(observer,), artifact=path)
            observer.task[] = task
            rep = Phase6DRep([1e-4], [2e-4], zeros(1), zeros(1), zeros(1), zeros(1))
            execute!(task, rep; turns=1)
            @test length(observer.execute_errors) == length(observer.clear_errors) == 1
            @test only(observer.execute_errors) isa ArgumentError
            @test only(observer.clear_errors) isa ArgumentError
            @test occursin("concurrently or recursively", sprint(showerror, only(observer.execute_errors)))
            @test occursin("while its task is executing", sprint(showerror, only(observer.clear_errors)))
            summary = phase_space_reset_summary(task)
            @test task.next_turn[] == 1
            @test summary.completed_trials == 1
            @test summary.last_trial.completed && summary.last_trial.folded
            if output
                @test task.artifact.file === nothing && !isfile(path * ".lock")
                rows = read(TaskOutput(path), :reset_trials; name="reset")
                @test rows.turn == [0.0] && rows.completed == [1.0] && rows.folded == [1.0]
            end

            # Rejected same-size beam reuse must leave the prior trial's
            # attributed loss scratch intact, not just preserve its summary.
            path = output ? tempname() * ".h5" : nothing
            aperture = ApertureSpec(x_limit=5e-4, name="COLL")
            task = TrackingTask((PhaseSpaceResetSpec(), aperture);
                                artifact=output ? RunArtifact(path; append=true) : nothing)
            rep = Phase6DRep([1e-3, 1e-4], zeros(2), zeros(2), zeros(2), zeros(2), zeros(2))
            execute!(task, rep; turns=1)
            previous_record = loss_record(task)
            previous_summary = loss_summary(rep, task)
            previous_window = phase_space_reset_summary(task)
            previous_coordinates = map(copy, coordinate_arrays(rep))
            foreign = Phase6DRep(zeros(2), zeros(2), zeros(2), zeros(2), zeros(2), zeros(2))
            @test_throws ArgumentError execute!(task, foreign; turns=1)
            @test loss_record(task) === previous_record
            @test loss_summary(rep, task) == previous_summary
            @test phase_space_reset_summary(task) == previous_window
            @test all(isequal(a, b) for (a, b) in zip(coordinate_arrays(rep), previous_coordinates))
            @test task.next_turn[] == 1
            if output
                @test task.artifact.file === nothing && !isfile(path * ".lock")
                @test read(TaskOutput(path), :reset_trials; name="reset").turn == [0.0]
                @test read(TaskOutput(path), :reset_losses; name="reset").particle_id == [1.0]
                # A same-count changed aperture catalogue must not silently
                # write new trials under the old attribution labels.
                aperture.name = "OTHER"
                @test_throws ArgumentError execute!(task, rep; turns=1)
                @test loss_record(task) === previous_record
                @test loss_summary(rep, task) == previous_summary
                @test phase_space_reset_summary(task) == previous_window
                @test task.next_turn[] == 1
                @test read(TaskOutput(path), :reset_trials; name="reset").turn == [0.0]
                @test read(TaskOutput(path), :reset_losses; name="reset").particle_id == [1.0]
            end
        end
    end
end
@testset "Stream ids are UInt64, automatic assignments skip explicit claims and turn sources check counter cells" begin
    # The 2026-10-16 crab-noise neighbour audit, seam S1 (leads S1-1, S1-2,
    # S1-5, S1-6, S1-7) and the todo rows 34 and 38, under the owner's policy
    # of 2026-10-16: `rng_id = 0` requests a fresh stream for EVERY consumer
    # (the BPM read it as stream 0; a raw or override-0 radiation spec drew on
    # stream 0 at compile), ids are `UInt64` wherever a consumer stores one
    # (the BPM narrowed to `Int`), and the registry WARNS, never refuses, when
    # an explicit id meets an auto-assigned one or an explicit one of another
    # consumer class; reuse of one id by one class is the reproducibility
    # handle and stays silent, as a fresh id always is. Every pin below failed
    # on 8ace18b. The registry is process-wide and earlier testsets hold the
    # small literal ids, so every explicit id here sits above the counter and
    # the owner memory is cleared first: the pins describe this block's claims.
    set_global_rng!(seed=0x5eed, method=:philox)
    rng_warns(f) = String[string(l.message) for l in Test.collect_test_logs(f)[1]
                          if l.level == Base.CoreLogging.Warn]
    refusal(f) = begin
        err = try; f(); nothing catch e; e end
        (err, err === nothing ? "" : sprint(showerror, err))
    end
    base = Octopus.next_rng_id!()
    Octopus.reset_rng_id_counter!(base)        # the counter stays; the owners are forgotten
    rad_kw = (damping_turns=(100.0, 100.0, 50.0), beta=(1.0, 1.0, 1.0), alpha=(0.0, 0.0, 0.0),
              emit=(1.0e-6, 1.0e-6, 1.0e-6))  # sigma = 1e-3 until API migration stage 3: the deprecated spelling's warning would meet this testset's strict warning counts
    # (a) S1-1: `BPMObserver(rng_id=0)` claims a fresh stream at construction,
    # as `Beam`, `LumpedRadSpec` and the rules do, and the field is `UInt64`;
    # the option metadata says the same.
    bpm0 = BPMObserver("z"; x_noise=1.0e-6, rng_id=0)
    @test bpm0.rng_id isa UInt64 && bpm0.rng_id == base + 1
    @test BPMObserver("z"; x_noise=1.0e-6).rng_id == base + 2
    @test fieldtype(BPMObserver, :rng_id) === UInt64
    bmeta = observer_option_schema(BPMObserver).rng_id
    @test bmeta.option_type === UInt64 && bmeta.default == 0
    @test occursin("fresh stream", bmeta.meaning)
    # (b) S1-2: a `:lumped_radiation` spec that reaches `compile_runtime`
    # with `rng_id` 0 is refused by name -- a raw spec without the key, a raw
    # spec with 0, a placement override 0 on a friendly spec, directly and
    # through the task -- while a positive raw id or override is honoured.
    rad_full = (rad_kw..., zeta=(0.0, 0.0, 0.0, 0.0), eta=(0.0, 0.0, 0.0, 0.0), R=(0.0, 0.0, 0.0, 0.0),
                is_damping=true, is_excitation=true, tracking_method=Radiation6DMap())
    for raw0 in (ElementSpec{:lumped_radiation}(; rad_full...),
                 ElementSpec{:lumped_radiation}(; rad_full..., rng_id=0))
        err, msg = refusal(() -> compile_runtime(raw0))
        @test err isa ArgumentError
        @test occursin("rng_id", msg) && occursin("fresh stream", msg) && occursin("construction", msg) &&
              occursin("LumpedRadSpec", msg) && occursin("override", msg)
    end
    @test compile_runtime(ElementSpec{:lumped_radiation}(; rad_full..., rng_id=base + 10)).rng_id == base + 10
    rad_line = BeamLine("R", LumpedRadSpec(; rad_kw...))
    rad_entry = line_entries(rad_line)[1]
    rad_entry.rng_id = 0
    err_ov, msg_ov = refusal(() -> compile_runtime(rad_entry))
    @test err_ov isa ArgumentError && occursin("override", msg_ov) && occursin("fresh stream", msg_ov)
    err_task, msg_task = refusal(() -> execute!(TrackingTask(rad_line),
        Phase6DRep([1.0e-4], [0.0], [3.0e-5], [0.0], [1.0e-2], [0.0]); turns=1))
    @test err_task !== nothing && occursin("fresh stream", msg_task)
    rad_entry.rng_id = base + 11
    @test compile_runtime(rad_entry).rng_id == base + 11
    # (c) S1-6, row 34: an explicit id chosen after a fresh consumer took it
    # warns by name (the id, the auto-assigned holder's class, the claimant's
    # class, the remedy); the reverse order never collides.
    peek = Octopus.next_rng_id!()
    Beam(8, CPUThreadsExecutionPolicy())                 # auto-assigned: peek + 1
    auto_id = peek + 1
    w_auto = rng_warns(() -> LumpedRadSpec(; rad_kw..., rng_id=auto_id))
    @test length(w_auto) == 1
    @test length(w_auto) == 1 && occursin(string(auto_id), w_auto[1]) && occursin("auto-assigned", w_auto[1]) &&
          occursin("beam", w_auto[1]) && occursin("lumped_radiation", w_auto[1]) && occursin("rng_id = 0", w_auto[1])
    @test isempty(rng_warns(() -> Beam(8, CPUThreadsExecutionPolicy(); rng_id=peek + 50)))
    # The fresh id continues the automatic sequence (peek + 1 was the Beam's);
    # the claim of peek + 50 is stepped over when the sequence reaches it.
    # Until fix group F (2026-10-16) the claim raised the counter and the fresh
    # id landed at peek + 51.
    @test getparam(LumpedRadSpec(; rad_kw...), :rng_id) == peek + 2
    # A beam draws on turn zero. A live spectral source uses a positive
    # lane as its turn key. Both id claims remain registered.
    id5 = peek + 100
    @test isempty(rng_warns(() -> Beam(8, CPUThreadsExecutionPolicy(); rng_id=id5)))
    w5 = rng_warns(() -> SpectralNoise(1.0e-3, (1 / 64, 0.5), :flat; rng_id=id5, turns=64))
    @test isempty(w5) && Octopus._rng_id_held_by(id5,:turn_rule) && Octopus._rng_id_held_by(id5,:beam)
    id38 = peek + 200
    @test isempty(rng_warns(() -> LumpedRadSpec(; rad_kw..., rng_id=id38)))
    w38 = rng_warns(() -> BPMObserver("b"; x_noise=1.0e-6, rng_id=id38))
    @test length(w38) == 1 && occursin(string(id38), w38[1]) && occursin("lumped_radiation", w38[1]) &&
          occursin("bpm_observer", w38[1])
    # The silence cases: two Beams on one explicit id; two radiation specs on
    # one explicit id (the registry is silent, the task constructor warns as
    # before); fresh ids of every class.
    id_same = peek + 300
    @test isempty(rng_warns(() -> (Beam(8, CPUThreadsExecutionPolicy(); rng_id=id_same),
                                   Beam(8, CPUThreadsExecutionPolicy(); rng_id=id_same))))
    rad_a, rad_b = LumpedRadSpec(; rad_kw..., rng_id=id_same + 1), nothing
    @test isempty(rng_warns(() -> (rad_b = LumpedRadSpec(; rad_kw..., rng_id=id_same + 1))))
    @test_logs (:warn, r"share an rng_id") match_mode = :any TrackingTask((rad_a, DriftSpec(L=1.0), rad_b))
    @test isempty(rng_warns(() -> (WhiteNoise(1.0e-3;rng_id=id_same+2), PinkNoise(1.0e-3;rng_id=id_same+3), LumpedRadSpec(; rad_kw...),
                                   BPMObserver("f"), Beam(8, CPUThreadsExecutionPolicy()))))
    err0, msg0 = refusal(() -> Octopus.claim_rng_id!(0))
    @test err0 isa ArgumentError && occursin("fresh stream", msg0) && occursin("next_rng_id!", msg0)
    # (e) S1-7: ids are UInt64 end to end. `typemax(Int64)` is accepted and
    # the next auto-assigned BPM works (it used to overflow the Int field);
    # `typemax(UInt64)` is accepted (it used to be an InexactError). Since fix
    # group F (2026-10-16) a claim no longer raises the counter: the automatic
    # sequence continues below the claims (it used to jump to typemax(Int64)
    # + 1, and an explicit typemax(UInt64) exhausted it), and the exhausted
    # counter refuses by name only at its own top, instead of wrapping to 0.
    before_max = Octopus.next_rng_id!()
    @test BPMObserver("m"; rng_id=typemax(Int64)).rng_id === UInt64(typemax(Int64))
    @test BPMObserver("n").rng_id === before_max + 1
    @test BPMObserver("u"; rng_id=typemax(UInt64)).rng_id === typemax(UInt64)
    @test BPMObserver("v").rng_id === before_max + 2
    Octopus.reset_rng_id_counter!(typemax(UInt64) - 1)
    @test Octopus.next_rng_id!() == typemax(UInt64)
    err_x, msg_x = refusal(() -> Octopus.next_rng_id!())
    @test err_x isa ArgumentError && occursin("exhausted", msg_x) && occursin("typemax(UInt64)", msg_x)
    Octopus.reset_rng_id_counter!(before_max + 2)
    @test Octopus.next_rng_id!() == before_max + 3
    # (f) Particle tunes follow the same construction-time stream policy.
    # Deterministic sources reserve nothing; stochastic zero ids reserve once,
    # explicit same-class reuse is silent, and recompilation preserves the id.
    tune_optics = (beta1=(1.0, 1.0, 1.0), dmu=(0.2, 0.3, -0.1))
    tune_distribution = TuneDistribution(TuneHistogram([0.2, 0.3], [1.0]))
    deterministic_before = Octopus._GLOBAL_RNG_ID_COUNTER[]
    Linear6DSpec(; tune_optics..., particle_tunes=(nux=0.23,))
    @test Octopus._GLOBAL_RNG_ID_COUNTER[] == deterministic_before
    tune_a = Linear6DSpec(; tune_optics..., particle_tunes=(nux=tune_distribution,), rng_id=0)
    tune_b = Linear6DSpec(; tune_optics..., particle_tunes=(nux=tune_distribution,))
    tune_a_id = getparam(tune_a, :rng_id)
    tune_b_id = getparam(tune_b, :rng_id)
    @test tune_a_id isa UInt64 && tune_b_id isa UInt64 && tune_a_id != tune_b_id
    compile_before = Octopus._GLOBAL_RNG_ID_COUNTER[]
    @test compile_runtime(tune_a).rng_id == compile_runtime(tune_a).rng_id == tune_a_id
    @test Octopus._GLOBAL_RNG_ID_COUNTER[] == compile_before
    tune_explicit = Octopus._unheld_rng_id(compile_before + 1_000_000)
    @test isempty(rng_warns(() -> (
        Linear6DSpec(; tune_optics..., particle_tunes=(nux=tune_distribution,), rng_id=tune_explicit),
        Linear6DSpec(; tune_optics..., particle_tunes=(nux=tune_distribution,), rng_id=tune_explicit))))
    tune_cross = rng_warns(() -> Beam(8, CPUThreadsExecutionPolicy(); rng_id=tune_a_id))
    @test length(tune_cross) == 1 && occursin("particle_tunes", only(tune_cross)) &&
          occursin("beam", only(tune_cross))
    raw_tune_params = copy(params(tune_a))
    raw_tune_params[:rng_id] = 0
    @test_throws ArgumentError compile_runtime(ElementSpec{:linear6d}(raw_tune_params))
    # (g) The tripwire: every claim site in src/ (outside the registry file)
    # names its consumer class, and each expected class is exercised above.
    claim_sites = Tuple{String,Int,String}[]
    for (root, _, files) in walkdir(joinpath(pkgdir(Octopus), "src")), file in files
        endswith(file, ".jl") || continue
        path = joinpath(root, file)
        endswith(path, joinpath("math", "counter_rng.jl")) && continue
        for (i, line) in enumerate(readlines(path))
            startswith(strip(line), "#") && continue
            code = replace(line, r"`[^`]*`" => "")        # prose in backticks is not a call
            occursin(r"\b(next_rng_id!|claim_rng_id!)\(", code) &&
                push!(claim_sites, (relpath(path, pkgdir(Octopus)), i, line))
        end
    end
    @test length(claim_sites) >= 4
    @testset let sites = [s[1] * ":" * string(s[2]) for s in claim_sites]
        # Every site names its class literally, except the flexible form's claim
        # (R8b, 2026-11-26), whose class is the kind's `ElementMeta.rng_consumer`
        # and which returns before claiming when the kind declares none.
        @test all(s -> occursin(r"consumer\s*=\s*(:[a-z_]+|meta\.rng_consumer)", s[3]), claim_sites)
    end
    claim_classes = Set(Symbol(m.captures[1]) for s in claim_sites
                        for m in eachmatch(r"consumer\s*=\s*:([a-z_]+)", s[3]))
    @test claim_classes == Set([:beam, :lumped_radiation, :turn_rule, :bpm_observer, :particle_tunes])
    set_global_rng!(seed=0x5eed, method=:philox)
end
@testset "A spawned worker on the driver's own thread is still refused" begin
    # The exposure the `:funneled` tripwire's thread half actually has, and the
    # only configuration in which it has one. Measured on Julia 1.12.4:
    #
    #   --threads=4          interactive=1, driver on id 1, spawned on 2..5,
    #                        0 of 256 spawned tasks on id 1
    #   --threads=auto       same shape
    #   JULIA_NUM_THREADS=4  same shape
    #   --threads=4,0        interactive=0, driver on id 1, spawned on 1..4,
    #                        104 of 256 spawned tasks ON id 1
    #
    # So with no interactive thread the default pool contains the driver's own
    # thread, and roughly forty per cent of spawned workers read
    # `threadid() == 1` and are waved through by the thread half. That is the
    # 2026-09-06 neighbour audit's finding, narrowed: the audit said workers run
    # on thread 1 "frequently", which is true only here and not under the
    # invocation this suite and CI use -- which is why it was never caught.
    #
    # `--threads=4,0` is a legal invocation (no idle interactive thread), so the
    # tripwire must not depend on avoiding it. `_ON_SPAWNED_WORKER` does not.
    root = pkgdir(Octopus)
    script = """
        using Octopus
        Threads.nthreads(:interactive) == 0 || error("expected no interactive thread")
        ctx = Octopus.MultiProcessContext(nothing, 2, 0, :auto, :serial_passthrough)
        Octopus._with_resolved_policy(Octopus.ResolvedCPUExecutionPolicy(1, ctx)) do
            tids = zeros(Int, 64)
            Octopus._run_logical_workers(64) do w, n
                tids[w] = Threads.threadid()
            end
            # The premise: workers DO land on the driver's thread here, where
            # `threadid() != 1` is false and the thread half sees nothing.
            println("ON-DRIVER-THREAD ", count(==(1), tids) > 0)
            caught = Ref{Any}(nothing)
            try
                Octopus._run_logical_workers(64) do w, n
                    Octopus._mp_barrier()
                end
            catch err
                caught[] = err
            end
            println("REFUSED ", caught[] isa ArgumentError)
            println("BY-WORKER-FLAG ",
                    caught[] !== nothing &&
                    occursin("spawned _run_logical_workers", sprint(showerror, caught[])))
        end
        """
    buf = IOBuffer()
    cmd = `$(Base.julia_cmd()) --startup-file=no --threads=4,0 --project=$(root) -e $(script)`
    proc = run(pipeline(cmd; stdout=buf, stderr=buf); wait=false)
    waited = wait_or_kill(proc, 600; label="no-interactive-thread child", out=buf)
    text = String(take!(buf))
    waited.ok || @info "the no-interactive-thread child failed" out=last(text, 2000)
    @test waited.ok
    # If this first one ever fails the premise is gone and the rest is vacuous,
    # so it is asserted rather than assumed.
    @test occursin("ON-DRIVER-THREAD true", text)
    @test occursin("REFUSED true", text)
    @test occursin("BY-WORKER-FLAG true", text)
end
@testset "Scalar diagnostics reduce the whole beam, and a lost particle still counts for nothing" begin
    # Multi-process step 3b. The moment and orbit reductions became
    # rank-aware; at one rank they must be EXACTLY what they were, because
    # every recorded artifact was written by that path.
    #
    # The invariant that decided the design is here: a chunk-ordered fold
    # would have made a divided beam's moments the undivided beam's moments
    # bit for bit, but a chunk grid partitions SLOTS, and a masked beam has
    # more slots than survivors -- so the masked row stopped equalling the
    # survivors-only row. That property is worth more than cross-rank
    # bitwise agreement, and this is the test that says so.
    n, dead = 4000, Set([3, 11, 977, 2500])
    co(a, ph) = [a * sin(0.7i + ph) for i in 1:n]
    arrs = (co(1.0e-4, 0.0), co(1.0e-5, 0.3), co(1.0e-4, 0.9),
            co(1.0e-5, 1.2), co(1.0e-3, 2.1), co(1.0e-4, 2.5))
    poisoned = Phase6DRep(map(copy, arrs)...)
    for d in dead, a in coordinate_arrays(poisoned)
        a[d] = NaN
    end
    keep = [i for i in 1:n if !(i in dead)]
    survivors = Phase6DRep(map(a -> a[keep], arrs)...)
    ms = (Moment((1, 0, 0, 0, 0, 0)), Moment((0, 0, 1, 0, 0, 0)),
          Moment((2, 0, 0, 0, 0, 0)), Moment((1, 1, 0, 0, 0, 0)))
    ctx = TrackingContext(turn=7)
    masked = allow_lost_particles() do
        Octopus._moment_observer_row(ctx, poisoned, ms)
    end
    reference = Octopus._moment_observer_row(ctx, survivors, ms)
    @test masked == reference          # bitwise, not approximately
    @test masked[1] == 7.0
    @test any(!=(0.0), masked[2:end])  # anti-vacuity: real moments

    # The seam helpers at one rank: the sum is the serial sum it always was,
    # and the count is the live count.
    islive = k -> true
    @test Octopus._masked_global_sum(k -> Float64(k), islive, 100) == sum(1.0:100.0)
    @test Octopus._masked_global_count(islive, 100) == 100
    flags = [isodd(k) for k in 1:100]
    odd = k -> flags[k]
    @test Octopus._masked_global_count(odd, 100) == 50
    @test Octopus._masked_global_sum(k -> Float64(k), odd, 100) == sum(1.0:2.0:99.0)

    # A loss summary at one rank is its own global summary.
    rep = Phase6DRep(map(copy, arrs)...)
    for d in dead, a in coordinate_arrays(rep)
        a[d] = NaN
    end
    summary = Octopus.loss_summary(rep, nothing)
    @test Octopus._global_loss_summary(summary) === summary
    @test summary.dead == length(dead)
    @test Octopus._global_loss_summary(nothing) === nothing

    # Which observers can be divided is a declared property, not a guess.
    @test !Octopus._observer_is_per_particle(MomentObserver(name="m"))
    @test Octopus._observer_is_per_particle(CoordinateSnapshotObserver(name="s"))
end
@testset "The pool-of-one inline worker path agrees with the spawning one" begin
    # `_run_logical_workers` runs its chunk grid inline instead of spawning when
    # `Threads.nthreads(:default) == 1`, and one thread per rank is the
    # configuration that scales best under MPI -- so this is the branch the
    # production multi-process runs actually take. Nothing exercised it. The
    # 2026-09-06 neighbour audit read all 25 callers and found the property it
    # rests on holds per caller, but an unrun check is not a pass.
    #
    # The audit's own proposed fix -- launching the MPI seam-check child at one
    # thread -- is impossible: that child's thread-count sweeps build
    # `MultiProcessExecutionPolicy(threads = 2)`, which a one-thread process
    # rejects with "CPU threads must be in 1:1". A plain one-thread subprocess
    # needs no MPI and no launcher, which is what this is. The parent (four
    # threads) took the spawning branch above; this child takes the inline one,
    # and the two must agree. Costs one package load.
    root = pkgdir(Octopus)
    script = """
        using Octopus
        Threads.nthreads(:default) == 1 || error("expected a one-thread pool")
        seen = zeros(Int, 16)
        Octopus._run_logical_workers(16) do w, n
            seen[w] = w * 10 + n
        end
        println("INLINE-GRID ", seen == [w * 10 + 16 for w in 1:16])
        # The inline path must NOT set `_ON_SPAWNED_WORKER`: it runs on the
        # caller's own task, on the main thread, where a collective is legal at
        # :funneled -- and the divided PIC collide depends on that being
        # allowed, routing its per-pair collectives through this very branch.
        flags = fill(true, 16)
        Octopus._run_logical_workers(16) do w, n
            flags[w] = Octopus._ON_SPAWNED_WORKER[]
        end
        println("INLINE-UNFLAGGED ", !any(flags))
        """
    buf = IOBuffer()
    cmd = `$(Base.julia_cmd()) --startup-file=no --threads=1 --project=$(root) -e $(script)`
    proc = run(pipeline(cmd; stdout=buf, stderr=buf); wait=false)
    waited = wait_or_kill(proc, 600; label="one-thread worker child", out=buf)
    text = String(take!(buf))
    waited.ok || @info "the one-thread worker child failed" out=last(text, 2000)
    @test waited.ok
    @test occursin("INLINE-GRID true", text)
    @test occursin("INLINE-UNFLAGGED true", text)
end
@testset "A lost particle is a comparison, not a poison pill" begin
    # 2026-08-05_b audit, U25-4. `_aperture_kill` writes NaN into all six
    # coordinates; `abs(NaN - NaN)` is NaN and `max(x, NaN)` is NaN in Julia, so
    # ONE lost particle turned every backend-consistency metric into NaN and
    # passed_tolerance into false -- even when both backends killed exactly the
    # same particles. That made the aperture untestable, so
    # validation/tracking_backend_consistency.jl had to carry 1 m limits against
    # a 1e-4 m beam and covered :aperture by name and nothing else.
    mk(x) = Phase6DRep(copy(x), zeros(length(x)), zeros(length(x)),
                       zeros(length(x)), zeros(length(x)), zeros(length(x)))
    m(a, b) = Octopus._contract_coordinate_metrics(mk(a), mk(b), 1e-12, 1e-12)

    # Both backends killed the same particle: that IS agreement.
    agree = m([1.0, 2.0, NaN, 4.0], [1.0, 2.0, NaN, 4.0])
    @test agree[:passed_tolerance]
    @test agree[:lost_both_backends] == 1
    @test agree[:lost_one_backend] == 0
    @test isfinite(agree[:max_abs_error])          # no longer NaN-poisoned

    # One kept a particle the other killed: the worst disagreement there is, and
    # it must fail on its own count, not by being averaged into a tolerance.
    split = m([1.0, 2.0, NaN, 4.0], [1.0, 2.0, 3.0, 4.0])
    @test !split[:passed_tolerance]
    @test split[:lost_one_backend] == 1

    # Survivors still have to agree: skipping NaNs must not skip real error.
    @test !m([1.0, 2.0, NaN], [1.0, 2.5, NaN])[:passed_tolerance]

    # And a comparison with nothing left in it is not a pass. Without this,
    # every particle dying on both backends leaves max_allowed_ratio at its
    # initial 0.0 and reports success having compared zero coordinates.
    allnan(n) = Phase6DRep(fill(NaN, n), fill(NaN, n), fill(NaN, n),
                           fill(NaN, n), fill(NaN, n), fill(NaN, n))
    empty_cmp = Octopus._contract_coordinate_metrics(allnan(4), allnan(4), 1e-12, 1e-12)
    @test empty_cmp[:compared_coordinates] == 0
    @test !empty_cmp[:passed_tolerance]

    # The end-to-end property the validation script now relies on: an aperture
    # tight enough to bite kills particles, both backends agree about which, and
    # the survivors still compare exactly.
    line = (ApertureSpec(shape=:ellipse, x_limit=7.0e-5, y_limit=5.6e-5),)
    res = validate(ElementTrackingBackendConsistencyContract(;
        line=line, n_particles=2000, turns=1,
        backend_a=CPUThreadsBackend, backend_b=CPUThreadsBackend,
        seed=UInt64(123456789), rng_method=:philox, atol=1e-10, rtol=1e-10))
    @test res.passed
    @test res.metrics[:lost_both_backends] > 0        # it really kills
    @test res.metrics[:compared_coordinates] > 0      # and really compares
    @test res.metrics[:lost_one_backend] == 0
    # the CPU/CPU docstring's exact-zero expectation, observed as a metric (F-50, fix batch 2)
    @test res.metrics[:bitwise] === true && res.metrics[:max_abs_error] == 0.0
end
@testset "Philox4x32-10 matches the Random123 known-answer vectors" begin
    # 2026-08-05 audit (U15-1/U19-5): the RNG validation script measures only
    # moments and correlations, and PASSED a Philox with the Weyl key bump
    # removed and a 3-round variant. The upstream Random123 kat_vectors for
    # philox4x32-10 pin the implementation, not its statistics.
    #
    # 2026-08-05_b audit, U25-2: this testset used to re-write the round loop
    # locally, so it pinned `_philox4x32_round` and the constants but NOT the
    # Weyl key schedule that consumes them -- the very thing whose removal the
    # statistical gate could not see. The vectors and the driver now live in
    # `philox4x32_self_test`, which runs the production block function, and
    # the validation script gates on the same call.
    @test Octopus.PHILOX4X32_ROUNDS == 10
    @test Octopus.philox4x32_self_test()

    # The self-test must be able to FAIL, or it is decoration. Perturbing the
    # key schedule by one Weyl step -- the exact regression the moment gate
    # accepts -- has to break every vector.
    bumpless(c0, c1, c2, c3, k0, k1) = begin
        for _ in 1:Octopus.PHILOX4X32_ROUNDS
            c0, c1, c2, c3 = Octopus._philox4x32_round(c0, c1, c2, c3, k0, k1)
        end
        (c0, c1, c2, c3)
    end
    @test bumpless(0x00000000, 0x00000000, 0x00000000, 0x00000000,
                   0x00000000, 0x00000000) !=
          Octopus._philox4x32_block(0x00000000, 0x00000000, 0x00000000,
                                    0x00000000, 0x00000000, 0x00000000)

    # And the block function must be the one the production driver runs, not a
    # parallel copy that could drift away from it.
    @test Octopus.counter_philox4x32(123456789, 7, 11, 42, 1) ==
          Octopus._philox4x32_block(
              Octopus._counter_rng_low32(UInt64(42)),
              Octopus._counter_rng_high32(UInt64(42)),
              Octopus._counter_rng_low32(UInt64(7)),
              Octopus._counter_rng_high32(UInt64(7)),
              Octopus._counter_rng_low32(
                  Octopus._counter_rng_splitmix64(UInt64(123456789)) ⊻
                  Octopus._counter_rng_splitmix64(UInt64(11) + 0x9e3779b97f4a7c15) ⊻
                  Octopus._counter_rng_splitmix64(UInt64(1) + 0xbf58476d1ce4e5b9)),
              Octopus._counter_rng_high32(
                  Octopus._counter_rng_splitmix64(UInt64(123456789)) ⊻
                  Octopus._counter_rng_splitmix64(UInt64(11) + 0x9e3779b97f4a7c15) ⊻
                  Octopus._counter_rng_splitmix64(UInt64(1) + 0xbf58476d1ce4e5b9)))
end
@testset "allow_lost_particles is off by default and scoped" begin
    @test allow_lost_particles() == false
    @test allow_lost_particles(() -> allow_lost_particles()) == true
    @test allow_lost_particles(() -> allow_lost_particles(); enabled=false) == false
    # The scope must not leak, including out of a throwing body.
    @test_throws ErrorException allow_lost_particles(() -> error("boom"))
    @test allow_lost_particles() == false

    # A particle is live only when all six coordinates are finite. Testing fewer
    # would call a particle that died in momentum alive.
    @test is_live(1.0, 2.0, 3.0, 4.0, 5.0, 6.0)
    for slot in 1:6, bad in (NaN, Inf, -Inf)
        coords = Any[1.0, 2.0, 3.0, 4.0, 5.0, 6.0]
        coords[slot] = bad
        @test !is_live(coords...)
    end
    rep = loss_test_rep(20, [3, 11])
    @test count_live(rep) == 18
    @test count_dead(rep) == 2
end
@testset "Lost particles are excluded from every reduction" begin
    n = 200
    dead = [5, 77, 133]
    poisoned = loss_test_rep(n, dead)
    survivors = loss_survivor_rep(n, dead)

    # Beam statistics: masked over the full beam must equal the same statistics
    # computed on a beam that simply does not contain the dead particles, and
    # `n` must report the denominator actually used.
    masked = allow_lost_particles() do
        beam_statistics(poisoned; diagonal_fourth=true)
    end
    reference = beam_statistics(survivors; diagonal_fourth=true)
    @test masked.n == n - length(dead)
    # Bit for bit, and structurally so (2026-10-18 audit F-186/U27-2, closed in
    # fix batch 3, unit L): the masked path of `beam_statistics` compacts the
    # live entries and runs the UNMASKED reductions on them, so "masked over
    # the poisoned beam" and "unmasked over the survivors" are one arithmetic
    # on one array, whatever the size or the values. History of these four
    # lines: `atol=1e-24` on a covariance of 5e-5 and `atol=1e-30` on a fourth
    # moment of 4e-9 were bitwise pins resting on rounding -- the masked loops
    # were sequential, the plain ones Base's pairwise sums, and the two
    # associated alike only at n = 200 (random values at n = 200000 put the
    # covariance 1.1e-23 apart, the suite's own sinusoid at n = 5000 the
    # fourth moment 3.3e-24 apart); F-219/U36-1 relaxed them to `rtol=1e-13`.
    # The size-and-values sweep that shows the identity is the next testset.
    @test masked.mean == reference.mean
    @test masked.covariance == reference.covariance
    @test masked.emittance == reference.emittance
    @test masked.diagonal_fourth_central == reference.diagonal_fourth_central
    # Without the flag the same beam still poisons the statistics, which is the
    # signal that a non-finite coordinate is a bug when losses are not expected.
    @test !isfinite(beam_statistics(poisoned).mean[1])

    # Moment observer rows, the reduction the todo names first.
    ms = (Moment((1, 0, 0, 0, 0, 0)), Moment((0, 0, 1, 0, 0, 0)),
          Moment((2, 0, 0, 0, 0, 0)), Moment((1, 1, 0, 0, 0, 0)),
          Moment((0, 0, 0, 0, 2, 0)))
    ctx = TrackingContext(turn=7)
    row_masked = allow_lost_particles() do
        Octopus._moment_observer_row(ctx, poisoned, ms)
    end
    row_reference = Octopus._moment_observer_row(ctx, survivors, ms)
    @test row_masked == row_reference
    @test row_masked[1] == 7.0
    # One dead particle takes out every moment, not just its own coordinate,
    # because all six means feed every central moment.
    @test any(!isfinite, Octopus._moment_observer_row(ctx, poisoned, ms)[2:end])

    # An all-dead beam has no moments. NaN is the honest answer and the turn
    # column must survive so the record still says when it happened.
    all_dead = loss_test_rep(8, 1:8)
    row_dead = allow_lost_particles() do
        Octopus._moment_observer_row(ctx, all_dead, ms)
    end
    @test row_dead[1] == 7.0
    @test all(isnan, row_dead[2:end])
end
@testset "Masked statistics are the unmasked statistics of the survivors, bit for bit, at any size and for any values" begin
    # 2026-10-18 audit F-186/U27-2. The identity the lost-particle design rests
    # on ("a lost particle is excluded from every reduction, exactly" -- the
    # reason `Policies.jl` rejected a chunk-grid fold) was not structural for
    # `beam_statistics`: the masked reductions were sequential conditional
    # loops and the plain ones Base's pairwise sums, so it held only where the
    # two happened to associate alike. The auditor's re-run: random values at
    # n = 200000, covariance 1.1e-23 and fourth moment 4.5e-22 apart; the
    # suite's own sinusoid at n = 5000, fourth moment 3.3e-24 apart; with ZERO
    # losses, switching `allow_lost_particles` on moved every mean. Fix batch 3
    # (unit L) chose one reduction order over a tolerance: the masked path
    # compacts the live entries and runs the unmasked reductions on them, so
    # every pin here is `==`. Red on da40d39 at every row but the n = 200
    # sinusoid (4 rows, 3 of them red; the zero-loss block red).
    sfix(scale, phase, n) = [scale * sin(0.7 * i + phase) for i in 1:n]
    srand(scale, phase, n) = scale .* randn(MersenneTwister(round(Int, phase * 1000) + n), n)
    coords6(n, mk) = Any[mk(1.0e-4, 0.0, n), mk(1.0e-5, 0.3, n), mk(1.0e-4, 0.9, n),
                         mk(1.0e-5, 1.2, n), mk(1.0e-2, 2.0, n), mk(1.0e-4, 2.5, n)]
    dead = [5, 77, 133]
    for (label, mk, n) in (("sinusoid n=200", sfix, 200), ("sinusoid n=5000", sfix, 5000),
                           ("randn n=200", srand, 200), ("randn n=200000", srand, 200_000))
        @testset "$label" begin
            c = coords6(n, mk)
            keep = setdiff(1:n, dead)
            survivors = Phase6DRep((v[keep] for v in c)...)
            for (k, d) in enumerate(dead)                 # the fixtures' rotation: x, pz, py, z, px, y
                c[(1, 6, 4, 5, 2, 3)[mod1(k, 6)]][d] = isodd(k) ? NaN : Inf
            end
            poisoned = Phase6DRep(c...)
            masked = allow_lost_particles(() -> beam_statistics(poisoned; diagonal_fourth=true))
            reference = beam_statistics(survivors; diagonal_fourth=true)
            @test masked.n == reference.n == n - length(dead)
            @test masked.mean == reference.mean
            @test masked.covariance == reference.covariance
            @test masked.rms == reference.rms
            @test masked.emittance == reference.emittance
            @test masked.diagonal_fourth_central == reference.diagonal_fourth_central
            # Anti-vacuity: the dead particles poison the unmasked row.
            @test !isfinite(beam_statistics(poisoned).mean[1])
        end
    end
    # Zero losses: the flag changes where the denominator comes from, never
    # the number. (CUDA storage reduces on the host after one copy, so the
    # identity covers it unchanged.)
    let n = 200_000, clean = Phase6DRep(coords6(n, srand)...)
        off = beam_statistics(clean; diagonal_fourth=true)
        on = allow_lost_particles(() -> beam_statistics(clean; diagonal_fourth=true))
        @test on == off
        @test on.n == n && all(!=(0.0), on.rms)       # real moments, not an empty identity
    end
end
@testset "CODATA 2022 constants" begin
    @test RE == 2.8179403205e-15
    @test EMASS_EV == 0.51099895069e6
    @test ME0 === EMASS_EV
    @test PMASS_EV == 938.27208943e6
end

# ---------------------------------------------------------------------------
# The beam's recipe (plan step 9 part (c), addendum (v) of docs/design/run_artifact.md): every Beam carries a
# `BeamRecipe` made in the constructors' one funnel, the `:beam_initialization` receipt is derived from it,
# `Beam(recipe, policy_or_backend)` rebuilds a reproducible beam bit for bit, and the recipe round-trips through
# the saved-data codec of `Machine.data`.
# ---------------------------------------------------------------------------

# Bitwise equality of two beams' coordinates (host copies; `-0.0` and NaN payloads distinguished).
_br_bits(b) = [(h = Array(a); reinterpret(Base.uinttype(eltype(h)), h)) for a in coordinate_arrays(b)]
_br_same(a, b) = _br_bits(a) == _br_bits(b)
# The beam fixtures of the recipe testsets, one per form and spelling, in coordinate type T: the Gaussian one
# with every map non-trivial (coupling through `R` in mode B, eta, zeta, an offset, alpha, emit, a Float64
# cutoff that rounds in Float32 and clips about 3 % of the draws) and the flat physics; the `optics` spelling; the bounded forms.
function _br_fixtures(T, target)
    o = LinearOptics(; beta=(0.6, 0.4, 2.0), alpha=(0.1, -0.2, 0.0), R=(0.01, 0.02, -0.03, 0.04),
                     eta=(0.001, 0.0, 0.002, 0.0), zeta=(0.1, 0.01, 0.0, 0.0))
    return (
        maps=() -> Beam(96, target, T; beta=(0.5, 2.0, 3.0), alpha=(0.1, -0.2, 0.3), emit=(1e-9, 2e-9, 3e-6),
                        R=(0.01, 0.02, -0.03, 0.04), mode=XY_MODEB, eta=(0.001, 0.0, 0.002, 0.0),
                        zeta=(0.1, 0.01, 0.0, 0.0), initial_offset=(1e-4, 0, -2e-4, 0, 0.01, 1e-5), cutoff=2.2,
                        charge=-1, mc2=EMASS_EV, E0=10e9),
        optics=() -> Beam(64, target, T; optics=o, emit=(1e-9, 2e-9, 3e-6),
                          reference=ReferenceParticle(:proton; p0c=275e9), npart=6.9e10),
        unit=() -> Beam(64, target, T; cutoff=Inf),
        uniform=() -> Beam(64, target, T; distribution=:uniform, lower=(-1, -1, -1, -1, -1, -1),
                           upper=(1, 2, 3, 4, 5, 6), npart=1e10),
        grid=() -> Beam(target, T; lower=(0.0, 0, -1, 0, 0, 0), upper=(0.3, 0, 1, 0, 0, 0),
                        grid_step=[0.1, 0, 0.5, 0, 0, 0], reference=ReferenceParticle(:electron; E0=18e9)))
end

@testset "Beam recipe: every form's recipe holds what its constructor read, the receipt is derived from it, the copies carry it" begin
    set_global_rng!(seed=0x5eed, method=:philox)
    for T in (Float32, Float64)
        f = _br_fixtures(T, CPUThreadsBackend)
        holder = Ref{Any}()
        audit = with_execution_audit() do
            holder[] = f.maps()
        end
        b = holder[]
        r = b.recipe
        @test r isa BeamRecipe && isconst(typeof(b), :recipe)
        @test r.form === :gaussian && r.n_macro == 96 && r.coordinate_type === T && r.backend === CPUThreadsBackend
        @test keys(r.options) == Octopus._BEAM_RECIPE_OPTIONS.gaussian
        # every option in the coordinate type, as the draw and the maps read it (R spelled the coupling)
        @test r.options.coupling === T.((0.01, 0.02, -0.03, 0.04)) && r.options.mode === XY_MODEB
        @test r.options.eta === T.((0.001, 0.0, 0.002, 0.0)) && r.options.zeta === T.((0.1, 0.01, 0.0, 0.0))
        @test r.options.initial_offset === T.((1e-4, 0, -2e-4, 0, 0.01, 1e-5)) && r.options.cutoff === T(2.2)
        @test r.options.emit === T.((1e-9, 2e-9, 3e-6)) && r.options.alpha === T.((0.1, -0.2, 0.3))
        @test r.stream.seed === UInt64(0x5eed) && r.stream.method === :philox && r.stream.rng_id isa UInt64 &&
              r.stream.requested_rng_id === 0 && r.stream.rng === nothing
        @test r.reference === b.construction_reference && r.reference_spelling === :flat &&
              r.npart === 96.0 && !r.npart_given && r.reproducible
        # the receipt IS the recipe's derivation (one source), field for field and type for type
        receipt = only(filter(x -> x.consumer === :beam_initialization, execution_receipts(audit))).values
        @test receipt === Octopus._beam_initialization_receipt(r)
        for (name, mk) in pairs(f)
            audit2 = with_execution_audit() do
                holder[] = mk()
            end
            @testset let coordinate_type = T, fixture = name
                bb = holder[]
                @test bb.recipe.form === (name === :grid ? :grid : name === :uniform ? :uniform : :gaussian)
                @test keys(bb.recipe.options) == Octopus._BEAM_RECIPE_OPTIONS[bb.recipe.form]
                @test only(filter(x -> x.consumer === :beam_initialization, execution_receipts(audit2))).values ===
                      Octopus._beam_initialization_receipt(bb.recipe)
                @test only(x.values for x in execution_receipts(audit2) if x.consumer === :beam_initialization).rebuilt === false
                @test bb.recipe.reproducible && (bb.recipe.stream === nothing) == (name === :grid)
            end
        end
        # the backend copy and the shard copy carry the recipe unchanged
        @test Octopus._beam_with_rep(b, Phase6DRep(map(copy, coordinate_arrays(b.rep))...), CPUThreadsBackend).recipe === r
        @test Octopus._shard_initialized_beam(b, 1:10).recipe === r
        # the adopted form: the representation's count, type and backend, the physics given; not reproducible
        rep = Phase6DRep(map(copy, coordinate_arrays(b.rep))...)
        a = Beam(rep, CPUThreadsBackend; reference=ReferenceParticle(:proton; E0=100e9), npart=5)
        @test a.recipe.form === :adopted && a.recipe.n_macro == 96 && a.recipe.coordinate_type === T &&
              a.recipe.options === NamedTuple() && a.recipe.stream === nothing && !a.recipe.reproducible &&
              a.recipe.npart === 5.0 && a.recipe.npart_given && a.recipe.reference === a.construction_reference
        # an explicit generator: its type's printed name (review lead R1-3), no counter key, not reproducible
        x = Beam(8, CPUThreadsBackend, T; rng=Xoshiro(3))
        @test x.recipe.stream === (seed=nothing, method=nothing, rng_id=nothing, requested_rng_id=0, rng="Random.Xoshiro") &&
              !x.recipe.reproducible
    end
end

@testset "Beam(recipe, policy_or_backend) rebuilds a reproducible beam bit for bit, both precisions and backends, without moving the global RNG settings" begin
    for T in (Float32, Float64), (name, mk) in pairs(_br_fixtures(T, CPUThreadsBackend))
        @testset let coordinate_type = T, fixture = name
            set_global_rng!(seed=0x5eed, method=:philox)
            b = mk()
            # another seed and method in force at the rebuild: the recipe's are read, the global ones kept
            set_global_rng!(seed=0x0bad, method=:splitmix)
            for target in (CPUThreadsBackend, CPUThreadsExecutionPolicy(threads=2), MultiProcessExecutionPolicy())
                holder = Ref{Any}()
                audit = with_execution_audit(() -> (holder[] = Beam(b.recipe, target)))
                rb = holder[]
                receipt = only(x.values for x in execution_receipts(audit) if x.consumer === :beam_initialization)
                @test receipt.rebuilt === true
                @test receipt === Octopus._beam_initialization_receipt(rb.recipe; rebuilt=true)
                @test global_rng_seed() === UInt64(0x0bad) && global_rng_method() === :splitmix
                @test _br_same(rb, b)
                @test rb.reference === b.reference && rb.construction_reference === b.construction_reference &&
                      rb.npart === b.npart && rb.npart_given === b.npart_given &&
                      rb.reference_spelling === b.reference_spelling && rb.n_global == b.n_global
                @test rb.recipe == b.recipe      # the rebuilt beam's own recipe is the original's
            end
        end
    end
    # The rebuild is the test that the recipe is complete: a recipe missing one of the maps or options (each
    # replaced by its neutral value, a synthetic omission) rebuilds ANOTHER beam, so the comparison above
    # would fail on a recipe that dropped it.
    set_global_rng!(seed=0x5eed, method=:philox)
    for T in (Float32, Float64)
        b = _br_fixtures(T, CPUThreadsBackend).maps()
        r = b.recipe
        neutral = (coupling=ntuple(_ -> zero(T), 4), mode=XY_MODEA, eta=ntuple(_ -> zero(T), 4),
                   zeta=ntuple(_ -> zero(T), 4), initial_offset=ntuple(_ -> zero(T), 6),
                   alpha=ntuple(_ -> zero(T), 3), emit=nothing, beta=ntuple(_ -> one(T), 3), cutoff=T(Inf))
        for (key, value) in pairs(neutral)
            @testset let coordinate_type = T, omitted = key
                cut = BeamRecipe(r.form, r.n_macro, r.coordinate_type, r.backend, merge(r.options, NamedTuple{(key,)}((value,))),
                                 r.stream, r.reference, r.reference_spelling, r.npart, r.npart_given, r.reproducible)
                @test !_br_same(Beam(cut, CPUThreadsBackend), b)
            end
        end
        for (key, value) in pairs((seed=r.stream.seed + 1, method=:splitmix, rng_id=r.stream.rng_id + 1))
            @testset let coordinate_type = T, omitted = key
                cut = BeamRecipe(r.form, r.n_macro, r.coordinate_type, r.backend, r.options,
                                 merge(r.stream, NamedTuple{(key,)}((value,))), r.reference, r.reference_spelling,
                                 r.npart, r.npart_given, r.reproducible)
                @test !_br_same(Beam(cut, CPUThreadsBackend), b)
            end
        end
    end
    # The counter path applies all maps on the host before transfer.
    if CUDA_TESTS_ACTIVE
        for T in (Float32, Float64), (name, mk) in pairs(_br_fixtures(T, CUDABackend))
            @testset let coordinate_type = T, fixture = name, backend = :cuda
                set_global_rng!(seed=0x5eed, method=:philox)
                g = mk()
                @test g.rep.x isa Octopus.CUDA.CuArray && g.recipe.backend === CUDABackend
                rg = Beam(g.recipe, CUDABackend)
                @test rg.rep.x isa Octopus.CUDA.CuArray && _br_same(rg, g) && rg.recipe == g.recipe
                @test _br_same(Beam(g.recipe, CUDAExecutionPolicy()), g)
                @test _br_same(Beam(g.recipe, CPUThreadsBackend), g)
            end
        end
        for T in (Float32, Float64)
            set_global_rng!(seed=0x5eed, method=:philox)
            c = _br_fixtures(T, CPUThreadsBackend).maps()
            r = c.recipe
            g = Beam(r.n_macro, CUDAExecutionPolicy(), T; r.options..., rng_id=r.stream.rng_id)
            @test _br_same(g, c) && g.recipe.stream.rng_id == r.stream.rng_id
            @test _br_same(Beam(r, CUDABackend), c)
        end
    else
        @test_skip "CUDA device not available: the device rebuild was not run"
    end
end

@testset "Beam(recipe, ...) refuses a recipe that is not reproducible by name, claims nothing for it, and keeps the stream registry silent on the beam's own stream" begin
    set_global_rng!(seed=0x5eed, method=:philox)
    msg(f) = try; f(); ""; catch e; sprint(showerror, e); end
    for T in (Float32, Float64)
        x = Beam(32, CPUThreadsBackend, T; rng=Xoshiro(7), emit=(1e-9, 1e-9, 1e-6))
        counter = Octopus._GLOBAL_RNG_ID_COUNTER[]
        m = msg(() -> Beam(x.recipe, CPUThreadsBackend))
        @test occursin("not reproducible", m) && occursin("explicit rng of type Random.Xoshiro", m) &&
              occursin("state the recipe does not record", m) && occursin("counter RNG", m)
        @test Octopus._GLOBAL_RNG_ID_COUNTER[] == counter
        # the remedy as written: the same keywords and a generator in the same state
        @test _br_same(Beam(32, CPUThreadsBackend, T; rng=Xoshiro(7), emit=(1e-9, 1e-9, 1e-6)), x)
        rep = Phase6DRep(map(copy, coordinate_arrays(x.rep))...)
        a = Beam(rep, CPUThreadsBackend; reference=ReferenceParticle(:proton; E0=100e9))
        m = msg(() -> Beam(a.recipe, CPUThreadsExecutionPolicy()))
        @test occursin("not reproducible", m) && occursin("adopted a given representation", m) &&
              occursin("Beam(rep, backend; reference = recipe.reference, npart = recipe.npart)", m)
        # the remedy as written
        again = Beam(rep, CPUThreadsBackend; reference=a.recipe.reference, npart=a.recipe.npart)
        @test again.recipe.reference === a.recipe.reference && _br_same(again, a)
    end
    # The stream registry. In the process that built the beam the rebuild draws the beam's own stream and warns
    # nothing, auto-assigned or explicit; in a registry that has forgotten it (a fresh process's view) the
    # rebuild claims it for the beam class, so the automatic sequence skips it from then on.
    warns(f) = [l for l in Test.collect_test_logs(f)[1] if l.level >= Base.CoreLogging.Warn]
    base = Octopus.next_rng_id!()
    Octopus.reset_rng_id_counter!(base)
    auto = Beam(16, CPUThreadsBackend, Float64)
    explicit = Beam(16, CPUThreadsBackend, Float64; rng_id=base + 500)
    for b in (auto, explicit)
        @test isempty(warns(() -> Beam(b.recipe, CPUThreadsBackend)))
    end
    id = auto.recipe.stream.rng_id
    Octopus.reset_rng_id_counter!(id - 1)          # the registry forgets every holder; id is the next auto id
    @test !Octopus._rng_id_held_by(id, :beam)
    rebuilt = Ref{Any}()
    @test isempty(warns(() -> (rebuilt[] = Beam(auto.recipe, CPUThreadsBackend))))
    @test _br_same(rebuilt[], auto)
    @test Octopus._rng_id_held_by(id, :beam)       # claimed for the beam class
    @test Octopus.next_rng_id!() != id             # and the automatic sequence skips it
    # another class holding the id: the claim warns as any shared stream does
    Octopus.reset_rng_id_counter!(id - 1)
    @test Octopus.next_rng_id!(consumer=:lumped_radiation) == id
    @test any(l -> occursin("already held", string(l.message)), warns(() -> Beam(auto.recipe, CPUThreadsBackend)))
    Octopus.reset_rng_id_counter!(base + 1000)
end

@testset "BeamRecipe round-trips through the saved-data codec: text to recipe to text identical, every value's type kept, and as Machine data" begin
    set_global_rng!(seed=0x5eed, method=:philox)
    recipes = BeamRecipe[]
    for T in (Float32, Float64), mk in values(_br_fixtures(T, CPUThreadsBackend))
        push!(recipes, mk().recipe)
    end
    push!(recipes, Beam(16, CPUThreadsBackend, Float32; rng_id=0x55, distribution=:uniform,
                        lower=(-1, -1, -1, -1, -1, -1), upper=(1, 1, 1, 1, 1, 1)).recipe)
    push!(recipes, Beam(16, CPUThreadsBackend, Float64; rng=Xoshiro(1)).recipe)
    push!(recipes, Beam(4, CPUThreadsBackend, BigFloat; rng=Xoshiro(1), beta=(2, 1, 1)).recipe)
    push!(recipes, Beam(Phase6DRep((zeros(Float32, 3) for _ in 1:6)...), CPUThreadsBackend).recipe)
    push!(recipes, Beam(CPUThreadsBackend, Float32; lower=(0, 0, 0, 0, 0, 0), upper=(1, 0, 0, 0, 0, 0),
                        grid_size=(UInt8(3), 1, 1, 1, 1, 1)).recipe)
    for (i, r) in enumerate(recipes)
        @testset let recipe = i, form = r.form, coordinate_type = r.coordinate_type
            text = Octopus._beam_recipe_text(r)
            back = Octopus._beam_recipe_from_text(text)
            @test back == r                                     # type-exact: Float32 stays Float32, nothing, tuples
            @test Octopus._beam_recipe_text(back) == text
            @test typeof(back.options) === typeof(r.options) && typeof(back.stream) === typeof(r.stream)
        end
    end
    # A recipe saved as machine data reads back equal through write_machine / read_machine.
    dir = mktempdir()
    m = Machine(Lattice(BeamLine("br_codec", DriftSpec(L=1.0))); data=Dict(:beam_recipe => recipes[1],
                :all => Dict{Symbol,Any}(Symbol("r", i) => r for (i, r) in enumerate(recipes))))
    path = write_machine(joinpath(dir, "br.toml"), m)
    back = read_machine(path)
    @test back.data[:beam_recipe] == recipes[1]
    @test all(back.data[:all][Symbol("r", i)] == r for (i, r) in enumerate(recipes))
    @test machine_toml(back) == machine_toml(m)
    # The reader refuses by name what no writer writes: an unknown form, an option set that is not the form's,
    # a `reproducible` flag the form and stream contradict, a type that does not resolve.
    msg(f) = try; f(); ""; catch e; sprint(showerror, e); end
    text = Octopus._beam_recipe_text(recipes[1])
    @test occursin("is not one of (:gaussian, :uniform, :grid, :adopted)",
                   msg(() -> Octopus._beam_recipe_from_text(replace(text, "value = \"gaussian\"" => "value = \"ellipse\""; count=1))))
    @test occursin("says reproducible = false", msg(() -> Octopus._beam_recipe_from_text(replace(text, r"false, true\] \} \}" => "false, false] } }"))))
    @test occursin("defines no NoSuchBackend",
                   msg(() -> Octopus._beam_recipe_from_text(replace(text, "CPUThreadsBackend" => "NoSuchBackend"))))
    @test occursin("takes the options", msg(() -> Octopus._beam_recipe_from_text(replace(text, "\"zeta\", " => "\"zetta\", "; count=1))))
end

@testset "A recipe records an explicit generator by its printed name, which no reader resolves, and the receipt keeps the generator's type (plan step 9 part (c), review lead R1-3)" begin
    # An explicit `rng` is descriptive only: its state is not recorded, the recipe is not reproducible and its
    # rebuild is refused. On d5a10f1 the recipe held the generator's TYPE and the codec stored it as `(module,
    # name, parameters)`, resolved on reading: a beam drawn from a generator the reading process does not define
    # (one defined in the writer's `Main`, a package not loaded) made `read(out, :beam_recipes)` and `read(out,
    # :all)` refuse the whole artifact in a fresh session, and one defined in a module no path names was refused
    # at the RUN, the writer refusing what its reader would. The recipe now holds the type's printed name,
    # module-qualified whatever the printing context (`_recipe_rng_name`), which the codec saves as text.
    home = Module(:FX1GeneratorHome)
    Gen = Core.eval(home, quote
        using Random
        struct FX1Gen <: Random.AbstractRNG
            x::Random.Xoshiro
        end
        Random.rng_native_52(::FX1Gen) = UInt64
        Random.rand(r::FX1Gen, ::Random.SamplerType{UInt64}) = rand(r.x, UInt64)
        Random.rand(r::FX1Gen, sp::Random.SamplerTrivial{Random.CloseOpen01{Float64}}) = rand(r.x, sp)
        FX1Gen
    end)
    msg(f) = try; f(); ""; catch e; sprint(showerror, e); end
    holder = Ref{Any}()
    audit = with_execution_audit() do
        holder[] = Beam(8, CPUThreadsExecutionPolicy(threads=1); emit=(1.0e-6, 1.0e-6, 1.0e-6), rng=Gen(Xoshiro(1)))
    end
    b = holder[]
    name = "Main.FX1GeneratorHome.FX1Gen"
    @test b.recipe.stream.rng == name && b.recipe.stream.rng isa String && !b.recipe.reproducible
    # The receipt's own field is unchanged: the generator's type.
    receipt = only(filter(x -> x.consumer === :beam_initialization, execution_receipts(audit))).values
    @test receipt.rng === Gen && receipt === Octopus._beam_initialization_receipt(b.recipe, Gen(Xoshiro(1)))
    # Module-qualified in every printing context: Xoshiro is `Random.Xoshiro` from Main, where it is visible.
    for T in (Float32, Float64)
        @test Beam(8, CPUThreadsBackend, T; rng=Xoshiro(2)).recipe.stream.rng == "Random.Xoshiro"
    end
    # The codec saves the name as text and never resolves it: a name no module of this process defines reads back.
    text = Octopus._beam_recipe_text(b.recipe)
    @test Octopus._beam_recipe_from_text(text) == b.recipe
    foreign = replace(text, name => "NoSuchPackageFX1.Gen")
    @test foreign != text && Octopus._beam_recipe_from_text(foreign).stream.rng == "NoSuchPackageFX1.Gen"
    # The rebuild refuses it by name, the name in the message.
    @test occursin("explicit rng of type $(name)", msg(() -> Beam(b.recipe, CPUThreadsBackend)))
    # A run with an artifact records the recipe and reads it back, singly and in `:all`.
    p = tempname() * ".h5"
    execute!(TrackingTask((DriftSpec(L=1.0),); artifact=RunArtifact(p)), b; turns=1)
    @test read(TaskOutput(p), :beam_recipes).recipe == [b.recipe]
    @test read(TaskOutput(p), :all).beam_recipes.recipe == [b.recipe]
end

@testset "Beam replay validates precision, map and key before claiming a stream" begin
    O = Octopus
    id = O._unheld_rng_id(O.next_rng_id!() + 1_000_000)
    recipe = Beam(8, CPUThreadsBackend).recipe
    bad = O._beam_recipe_value(merge(O._beam_recipe_payload(recipe),
        (stream=merge(recipe.stream, (rng_id=id, method=:invalid)),)))
    audit = ExecutionAudit()
    with_execution_audit(audit) do
        @test_throws "unknown RNG method" Beam(bad, CPUThreadsBackend)
        @test_throws "invertible" Beam(8, CPUThreadsBackend; R=(0.,1.,1.,0.), rng_id=id)
        @test_throws "cutoff" Beam(8, CPUThreadsBackend, Float32; cutoff=1e-60, rng_id=id)
        @test !O._rng_id_held_by(id, :beam)
    end
    @test !any(r -> r.consumer === :beam_initialization, execution_receipts(audit))
    bounds = (lower=ntuple(_ -> 0, 6), upper=ntuple(_ -> 1, 6))
    for T in (O._COUNTER_RNG_FLOAT_TYPES..., Float16, BigFloat)
        for grid in (true, false)
            make(S) = grid ? Beam(CPUThreadsBackend, S; bounds..., grid_size=ntuple(_ -> 2,6)) :
                             Beam(8, CPUThreadsBackend, S; bounds..., distribution=:uniform)
            if T in O._COUNTER_RNG_FLOAT_TYPES
                b = make(T)
                @test _br_same(Beam(b.recipe, CPUThreadsBackend), b)
            else
                @test_throws "bounded distributions require" make(T)
                r = make(Float64).recipe
                refused = BeamRecipe(r.form,r.n_macro,T,r.backend,r.options,r.stream,r.reference,
                                     r.reference_spelling,r.npart,r.npart_given,r.reproducible)
                @test_throws "bounded distributions require" Beam(refused, CPUThreadsBackend)
            end
        end
    end
end
