# ---------------------------------------------------------------------------
# The turn-modulation rules and wrappers, the spectral turn tables, the
# modulated cavities, the one-particle probe. Peeled from `legacy.jl` on
# 2026-12-05 by `test/move_testsets.jl` for stage 2 of the parallel gate
# (owner decision 2 of docs/history/owner_decisions_2026_12_05.md).
# Selectable alone through `only=turn_modulation`.
# ---------------------------------------------------------------------------

@testset "Turn modulation: effectiveness at the kernel boundary, chunking and repositioning" begin
    # 2026-10-12, turn-by-turn modulation stage 1, the task-layer half of
    # docs/design/turn_modulation.md section 8: test 1 (the realised phase
    # reaches the kernel, on BOTH turn loops), test 3 (one call, many calls and
    # a repositioned call agree), the window refusal before any turn runs, the
    # :turn_values provenance receipt, the duplicate-stream warning and the
    # knob composition (nominal from the knob, offset from the rule).
    # Strong-strong is deliberately NOT exercised here: the shared segment
    # executor carries the update, and a strong-strong noise test is stage 2 or
    # later.
    kcc = 2 * pi * 394.0e6 / Octopus.CLIGHT
    cavity(; kw...) = ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), phase=(0.0,), kw...)
    noisy(; kw...) = cavity(; phase=(WhiteNoise(1.0e-2; rng_id=7),), kw...)
    n = 500
    # z = 0 and px = 0 everywhere: the kick is then -strength * sin(phase_t) / kcc
    # for every particle, so <px> after turn t is the running sum of the kicks.
    zrep() = Phase6DRep(collect(range(-1.0e-3, 1.0e-3; length=n)), zeros(n),
                        collect(range(0.5e-3, -0.5e-3; length=n)), zeros(n), zeros(n), zeros(n))
    copyrep(rep) = Phase6DRep([copy(a) for a in coordinate_arrays(rep)]...)
    mean_px(rep) = sum(rep.px) / length(rep.px)
    same(a, b) = all(all(getfield(a, f) .=== getfield(b, f)) for f in (:x, :px, :y, :py, :z, :pz))
    phase_at(t, seed, method) =   # slot 1 of the rules' component band
        1.0e-2 * Octopus.octopus_normal(seed, method, Int64(t), UInt64(7), 0,
                                        Octopus._RULE_COMPONENT_BASE + 1, Float64)
    timing_receipts(audit) = filter(r -> r.consumer === :tracking_turn_timing, execution_receipts(audit))
    modulation_receipts(audit) = filter(r -> r.consumer === :turn_values, execution_receipts(audit))

    # (a) Test 1, the FAST loop (a bare task): one turn per call so the absolute
    # turn is the loop variable, the pinned kick recomputed from the counter RNG
    # at the task's own seed. The loop is asserted BY NAME through the timing
    # receipt's `fast_path` flag, as the per-turn timing testset does.
    set_global_rng!(seed=0x5eed, method=:philox)
    seed, method = Octopus.global_rng_seed(), Octopus.global_rng_method_code()
    kicks = [-2.0e-3 * sin(phase_at(t, seed, method)) / kcc for t in 0:5]
    expected_px = cumsum(kicks)
    @test maximum(abs, kicks) > 1.0e-7
    fast = TrackingTask((noisy(),))
    rep_fast = zrep()
    audit_fast = ExecutionAudit()
    with_execution_audit(audit_fast) do
        for t in 0:5
            execute!(fast, rep_fast; turns=1)
            @test isapprox(mean_px(rep_fast), expected_px[t + 1]; rtol=1e-12)
        end
    end
    @test length(timing_receipts(audit_fast)) == 6
    @test all(r.values.fast_path === true for r in timing_receipts(audit_fast))
    # With the rule inactive px stays EXACTLY zero (sin(0) = 0, no draw).
    quiet = zrep()
    execute!(TrackingTask((cavity(phase=()),)), quiet; turns=6)
    @test all(==(0.0), quiet.px)
    # The GENERAL loop (an artifact takes it): bit-identical coordinates.
    set_global_rng!(seed=0x5eed, method=:philox)
    general = TrackingTask((noisy(),); artifact=joinpath(mktempdir(), "turnmod_general.h5"))
    rep_general = zrep()
    audit_general = ExecutionAudit()
    with_execution_audit(audit_general) do
        for _ in 0:5
            execute!(general, rep_general; turns=1)
        end
    end
    @test length(timing_receipts(audit_general)) == 6
    @test all(r.values.fast_path === false for r in timing_receipts(audit_general))
    @test same(rep_fast, rep_general)

    # (b) Test 3, chunking and repositioning: one `execute!` of 7 turns, seven
    # calls of one turn, and a run restored with `start_turn=3` on a copy of the
    # 3-turn state agree bit for bit, for the stateless white rule and for a
    # table (which indexes the ABSOLUTE turn, so the restored run reads entry 4
    # first).
    for (kind, rule) in (("white", WhiteNoise(1.0e-2; rng_id=7)),
                         ("table", TurnValue(collect(0.01:0.01:0.10); name="amp")))
        spec = cavity(phase=(rule,))
        set_global_rng!(seed=0x5eed, method=:philox)
        one_call = zrep()
        execute!(TrackingTask((spec,)), one_call; turns=7)
        set_global_rng!(seed=0x5eed, method=:philox)
        seven_calls = zrep()
        t7 = TrackingTask((spec,))
        for _ in 1:7
            execute!(t7, seven_calls; turns=1)
        end
        set_global_rng!(seed=0x5eed, method=:philox)
        first3 = zrep()
        t3 = TrackingTask((spec,))
        execute!(t3, first3; turns=3)
        restored = copyrep(first3)
        t4 = TrackingTask((spec,))
        execute!(t4, restored; turns=4, start_turn=3)
        @testset let rule_kind = kind
            @test t7.next_turn[] == 7 && t3.next_turn[] == 3 && t4.next_turn[] == 7
            @test same(one_call, seven_calls)
            @test same(one_call, restored)
            @test !same(one_call, first3)
        end
    end

    # (c) The window refusal: a 5-turn table cannot serve 6 turns, so `execute!`
    # throws BEFORE any turn runs -- the beam is untouched and the stored turn
    # has not advanced -- names the table and says a table never wraps; the
    # window it covers runs; the turn past its end is refused again.
    five = cavity(phase=(TurnValue(fill(0.02, 5); name="five"),))
    task5 = TrackingTask((five,))
    rep5 = zrep()
    before = copyrep(rep5)
    err5 = try
        execute!(task5, rep5; turns=6)
        nothing
    catch e
        e
    end
    @test err5 isa ArgumentError
    @test occursin("insufficient", sprint(showerror, err5))
    @test occursin("five", sprint(showerror, err5))
    @test same(rep5, before)
    @test task5.next_turn[] == 0
    execute!(task5, rep5; turns=5)
    @test task5.next_turn[] == 5
    @test !same(rep5, before)
    after5 = copyrep(rep5)
    @test_throws ArgumentError execute!(task5, rep5; turns=1)
    @test same(rep5, after5)
    @test task5.next_turn[] == 5

    for audit in (audit_fast, audit_general)
        receipts = modulation_receipts(audit)
        @test length(receipts) == 6
        for (i,r) in pairs(receipts)
            @test r.values.first_turn == i-1 && r.values.turns == r.values.fills == 1
            @test only(r.values.source_metadata).rng_id == 7
            @test only(r.values.placements).field == "phase[1]"
        end
    end
    knob = @knob tm_test_phase = 0.2
    jitter = WhiteNoise(1e-2;rng_id=7)
    spec_k = cavity(phase=(knob + jitter,))
    task_k = TrackingTask((spec_k,))
    try
        for phi in (0.2,0.4)
            set_knob!(:tm_test_phase,phi)
            @test compile_runtime(spec_k).base.phase == (phi,)
            actual = zrep()
            execute!(task_k,actual;start_turn=0)
            expected = zrep()
            execute!(TrackingTask((cavity(phase=(phi+phase_at(0,seed,method),)),)),expected)
            @test same(actual,expected)
        end
    finally
        Octopus._forget_knob!("tm_test_phase")
    end
end

# The wrapper set of the ownership tripwire (test 7 of the testset below), as
# the design asked for it: DERIVED from the subtypes that FORWARD
# `track_particle` (docs/design/turn_modulation.md, "derive the set from the
# subtypes that forward track_particle"), not from the field name `inner`,
# which `_compiled_matches_runtime` walks by and which a future wrapper holding
# its subject under another name would not carry (2026-10-16 neighbour audit,
# S3-3). A type FORWARDS when it is a concrete `AbstractTrackOp` subtype owning
# a `track_particle` method narrower than the root at the element position,
# generic over the tracking method (the subject's method decides, as the three
# wrappers' `method::AbstractTrackingMethod` signatures are), whose lowered body
# calls `track_particle` again. `CompositeLine` tracks its ops through
# `fusedTrack` and is not a forwarder by this rule, which is why the tripwire
# checks it beside the derived set. Pinned both ways: against the known
# wrappers and the `inner` rule in the tripwire, and against probe types with
# and without the forward in the follow-up testset after it.
function _forwarding_track_ops(types)
    mentions(ex) = ex isa GlobalRef ? ex.name === :track_particle :
                   ex isa QuoteNode ? ex.value === :track_particle :
                   ex isa Symbol ? ex === :track_particle :
                   ex isa Expr ? any(mentions, ex.args) : false
    out = Any[]
    for T in types
        isabstracttype(Base.unwrap_unionall(T)) && continue
        forwards = any(methods(Octopus.track_particle)) do m
            P = Base.unwrap_unionall(m.sig).parameters
            length(P) == 9 || return false          # f, method, elem, x, px, y, py, z, pz
            S = Base.rewrap_unionall(P[3], m.sig)
            (Octopus.AbstractTrackOp <: S || !(T <: S)) && return false
            Octopus.AbstractTrackingMethod <: Base.rewrap_unionall(P[2], m.sig) || return false
            any(mentions, Base.uncompressed_ast(m).code)
        end
        forwards && push!(out, T)
    end
    return Set(out)
end
@testset "Turn modulation: rules, wrapper and the pure hook" begin
    set_global_rng!(seed=42,method=:philox)
    nominal_spec(; kw...) = ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), phase=(0.0,), kw...)
    noisy_spec(; kw...) = nominal_spec(; phase=(WhiteNoise(1.0e-2; rng_id=7),), kw...)
    mkrep(n=200) = Phase6DRep([randn(MersenneTwister(2026 + k), n) .* 1.0e-3 for k in 1:6]...)
    same(a, b) = all(all(getfield(a, f) .=== getfield(b, f)) for f in (:x, :px, :y, :py, :z, :pz))
    # The design's 5.1 fixture: seed 42, rng_id 7, sigma 1e-2, the phase of
    # harmonic 1 is slot 1 (a strength of harmonic i is slot N + i). A rule
    # draws particle slot 0 and the component `_RULE_COMPONENT_BASE + slot`,
    # the band that keeps it off the cells a BPM (occurrence 0, components 1-2)
    # or a radiation element (particle id, components 1-6) draws on a shared
    # rng_id (the key layout in src/elements/turn_modulated.jl).
    draw(turn, seed=42, slot=1, rng_id=7) =
        Octopus.octopus_normal(UInt64(seed), Octopus.global_rng_method_code(), Int64(turn),
                               UInt64(rng_id), 0, Octopus._RULE_COMPONENT_BASE + slot, Float64)

    # (a) What compiles. A rule-free spec is exactly the runtime object it always
    # was; `(nothing,)` is the inactive rule; a rule wraps the cavity INNERMOST
    # of the three compile-time wraps, so the misalignment and the roll act on
    # the frame around the realised element (design 4.2).
    bare = compile_runtime(nominal_spec())
    @test bare isa Octopus.ThinCrabCavity
    task = TrackingTask((noisy_spec(),))
    w = only(Octopus._physics_line(Octopus._runtime_entries(task)))
    plan = Octopus._turn_plan(task)
    @test w isa TurnModulated && w.inner === w.base === bare
    @test !isbits(w) && isbits(w.inner)
    w_table = compile_runtime(nominal_spec(phase=(TurnValue([0.1,0.2,0.3];name="table"),)))
    @test !isbits(w_table) && isbits(w_table.base)
    @test compile_runtime(noisy_spec(x_offset=1.0e-3)) isa Octopus.MisalignedElement{<:TurnModulated}
    rolled = compile_runtime(noisy_spec(x_offset=1.0e-3, ref_tilt=0.3))
    @test rolled isa Octopus.RefTilted{<:Octopus.MisalignedElement}
    @test rolled.inner.inner isa TurnModulated

    # (b) The 5.1 table: the realised phase on turn t is sigma times the counter
    # draw keyed on (seed, t, rng_id, slot) EXACTLY, the strengths untouched,
    # and turn 1 reproduces the note's printed -6.5957e-03 rad (the value in
    # the rules' component band; +2.0085e-03 was component 1, the pre-band
    # keying that shared a cell with a noisy BPM, review S1 2026-10-12).
    for turn in 1:8
        Octopus._refresh_plan!(plan,nothing,turn)
        cav = w.dependence.value
        @test typeof(cav) === typeof(w.base)
        @test cav.phase[1] == 1.0e-2 * draw(turn)
        @test cav.strengthX == w.base.strengthX && cav.strengthY == w.base.strengthY
    end
    Octopus._refresh_plan!(plan,nothing,1)
    @test isapprox(w.dependence.value.phase[1],
                   -6.5957e-3; atol=5e-7)
    # S1 regression: on a shared rng_id the realised draw is neither the cell a
    # noisy BPM reads (occurrence 0, component 1) nor the one a radiation
    # element reads (particle 1, component 1); before the band the first was
    # bitwise the same normal on every turn.
    other_cell(turn, particle, component) =
        Octopus.octopus_normal(UInt64(42), Octopus.global_rng_method_code(), Int64(turn),
                               UInt64(7), particle, component, Float64)
    for turn in 1:8
        Octopus._refresh_plan!(plan,nothing,turn)
        realised_phase = w.dependence.value.phase[1]
        @test realised_phase != 1.0e-2 * other_cell(turn, 0, 1)
        @test realised_phase != 1.0e-2 * other_cell(turn, 0, 2)
        @test realised_phase != 1.0e-2 * other_cell(turn, 1, 1)
    end

    # (c) Test 2, the nominal path: the contextless `track!` never updates, so a
    # wrapped line tracks the NOMINAL element bit for bit (design D5), while
    # `update` yields a realised wrapper of the same type whose inner element
    # is no longer the base -- and that realised wrapper tracks differently.
    rep_w, rep_b = mkrep(), mkrep()
    track!(rep_w, (w,), 3)
    track!(rep_b, (w.base,), 3)
    Octopus._refresh_plan!(plan,nothing,1)
    @test same(rep_w, rep_b)
    u = Octopus._update(w, TrackingContext(turn=1, seed=42))
    @test typeof(u) === typeof(w)
    @test u.inner !== w.base
    @test u.base === w.base
    @test u.inner.phase[1] == 1.0e-2 * draw(1)
    rep_u, rep_b1 = mkrep(), mkrep()
    track!(rep_u, (u,), 1)
    track!(rep_b1, (w.base,), 1)
    @test !same(rep_u, rep_b1)

    # (d) Test 4: `update_line` on a line LONGER than 32 elements keeps the tuple
    # type and allocates nothing (`ntuple(..., Val(N))`; `map` over a tuple past
    # 32 entries takes the generic path and allocated 79 kB per turn, design 7).
    disp = compile_runtime(CrabDispersionSpec{Float64}(zeta1=0.1))
    line40 = Tuple(isodd(i) ? w : disp for i in 1:40)
    @test length(line40) == 40 && count(e -> e isa TurnModulated, line40) == 20
    ctx3 = TrackingContext(turn=3, seed=42)
    Octopus._refresh_plan!(plan,nothing,3)
    up = Octopus._update_line(line40, ctx3)
    @test typeof(up) === typeof(line40)
    @test all(e.inner.phase[1] == 1.0e-2 * draw(3) for e in up if e isa TurnModulated)
    @test all(e === disp for e in up if !(e isa TurnModulated))
    alloc_update(line, ctx) = least_allocated(() -> Octopus._update_line(line, ctx))
    alloc_update(line40, ctx3)
    @test alloc_update(line40, ctx3) == 0
    Octopus._refresh_plan!(plan,nothing,1)
    # (f) Test 7's TRIPWIRE. The wrapper set is DERIVED, not declared: every
    # concrete AbstractTrackOp of the Octopus module that FORWARDS
    # `track_particle` (`_forwarding_track_ops` above; the design's rule), pinned
    # in both directions against the three known wrappers AND against the field
    # rule `_compiled_matches_runtime` walks by (a field named `inner`), so a
    # future wrapper holding its subject under another name fails here by name
    # on the second pin while joining every walk check through the first
    # (2026-10-16 neighbour audit, S3-3; the set was derived by the field name
    # alone before). Then every wrapper-aware walk must own a method whose
    # wrapper-position parameter is narrower than the abstract root for every
    # member: a wrapper that falls to a walk's generic fallback fails HERE BY
    # NAME, which is what replaced the hand-enumerated lists.
    octopus_track_ops = Octopus._concrete_octopus_subtypes(Octopus.AbstractTrackOp)
    derived = _forwarding_track_ops(octopus_track_ops)
    by_inner_field = Set(Any[T for T in octopus_track_ops if :inner in fieldnames(Base.unwrap_unionall(T))])
    @testset let derived_wrappers = sort!(string.(nameof.(collect(derived)))),
                 inner_field_wrappers = sort!(string.(nameof.(collect(by_inner_field))))
        @test derived == Set(Any[Octopus.MisalignedElement, Octopus.RefTilted, Octopus.TurnModulated])
        @test by_inner_field == derived
    end
    # F-69. Derive the operation and argument position from the methods
    # themselves. Two independent frame/turn/line overrides identify a
    # traversal even if one sibling is missing. The two device methods are
    # sentinels against accidentally excluding a non-first argument.
    owners = (derived..., Octopus.CompositeLine)
    wrapper_walks = Set{Tuple{Function,Int}}()
    for name in names(Octopus; all=true)
        startswith(string(name),"#") && continue
        isdefined(Octopus,name) || continue
        f = getfield(Octopus,name)
        f isa Function && parentmodule(f) === Octopus || continue
        counts = Dict{Int,Set{Any}}()
        for m in methods(f)
            sig = Base.unwrap_unionall(m.sig).parameters
            for pos in 1:length(sig)-1
                arg = Base.rewrap_unionall(sig[pos+1],m.sig)
                arg isa Type || continue
                Octopus.AbstractTrackOp <: arg && continue
                for W in owners
                    W <: arg && push!(get!(Set{Any},counts,pos), W)
                end
            end
        end
        for (pos,seen) in counts
            length(seen) >= 2 || continue
            # These operations classify a single lattice magnet in its
            # placement frame. They intentionally stop at a whole line.
            if f in (Octopus._survival_magnet,Octopus._lattice_survival_exempt,Octopus._lattice_survives)
                @test seen == derived
            elseif f === Octopus._declared_class
                # A composite's members have their own rounding classes.
                @test seen == derived
            else
                push!(wrapper_walks,(f,pos))
            end
        end
    end
    @test (Octopus._update,1) in wrapper_walks
    @test (Octopus._chain_rebind,1) in wrapper_walks
    @test (Octopus._track_cuda_elementwise!,2) in wrapper_walks
    @test (Octopus._cuda_preflight_elementwise!,2) in wrapper_walks
    # The device conversion (design D8): `cudaconvert` recurses through the
    # fused tuple with `Adapt.adapt_structure`, so a wrapper without its own
    # method reaches the launch unconverted. The methods are defined whenever
    # Adapt loads (a hard dependency), so the walk is checked on a CPU-only
    # machine too; `CompositeLine` holds elements without being a wrapper by
    # the `inner` rule, so it is checked beside the derived set below.
    if Octopus._HAS_ADAPT
        push!(wrapper_walks, (Octopus.Adapt.adapt_structure, 2))
    else
        @test_skip "Adapt not loaded: the adapt_structure walk is not checked"
    end
    # This tripwire checks method OWNERSHIP -- each wrapper has a method of each
    # walk narrower than the abstract root -- not DESCENT, that the method
    # reaches the element inside; descent is asserted per frame wrapper after
    # the instance checks below.
    function owns_wrapper_method(f, pos, W)
        for m in methods(f)
            P = Base.unwrap_unionall(m.sig).parameters
            length(P) > pos || continue
            S = Base.rewrap_unionall(P[pos + 1], m.sig)
            (Octopus.AbstractTrackOp <: S || !(W <: S)) && continue
            return true
        end
        return false
    end
    # `CompositeLine` is not a wrapper by the `inner` rule but holds elements
    # and joins every walk, so it is checked against EACH walk beside the
    # derived set: a CompositeLine-blind walk fails here by name (2026-10-13
    # neighbour audit, U2-3 -- only `adapt_structure` was checked for it).
    for W in (derived..., Octopus.CompositeLine), (f, pos) in wrapper_walks
        @testset let wrapper = nameof(W), walk = nameof(f)
            @test owns_wrapper_method(f, pos, W)
        end
    end
    # The walks treat `CompositeLine.ops` as FLAT: the strong-beam collector,
    # the hidden count and the survey rebind hand each member to a generic
    # fallback (a nested tuple's contents went unseen while `update` and the
    # fused kernels tracked them), and `_inner_method` reads `first(ops).method`.
    # The constructor refuses a Tuple member rather than let that disagreement
    # stay silent (U2-2); every compiler returns one op per placement, so
    # nothing that compiles today builds one.
    @test_throws ArgumentError Octopus.CompositeLine((disp, (w,)))
    @test_throws ArgumentError Octopus.CompositeLine(((disp, w),))
    @test Octopus.CompositeLine((disp, w)).ops === (disp, w)
    @test Octopus.CompositeLine(()).ops === ()
    # ...and each wrapper has its OWN context-aware call (the F13 class: the
    # root fallback dropped the context of a wrapped stochastic element), on
    # instances built the way the aperture tests build theirs; the instance list
    # is tied to the derived set so a fourth wrapper is not forgotten here.
    eye = ntuple(i -> Float64(i == 1 || i == 5 || i == 9), 9)
    instances = (Octopus.MisalignedElement(bare, eye, (0.0, 0.0, 0.0), eye, (0.0, 0.0, 0.0)),
                 Octopus.RefTilted(bare, 1.0, 0.0), w)
    @test Set(Any[typeof(inst).name.wrapper for inst in instances]) == derived
    ctx_call = Tuple{TrackingContext, Int, Float64, Float64, Float64, Float64, Float64, Float64}
    for inst in instances
        @test hasmethod(inst, ctx_call)
        m = which(inst, ctx_call)
        owner = Base.rewrap_unionall(Base.unwrap_unionall(m.sig).parameters[1], m.sig)
        @test !(Octopus.AbstractTrackOp <: owner)
    end
    # DESCENT, one assertion per frame wrapper and for the kept-whole line:
    # `update` through the frame reaches the modulated element inside (the
    # realised inner element differs from the base after one update and carries
    # the pinned draw) and the frame is rebuilt around it. The misaligned case
    # is covered again by the hand composition in (g).
    ctx_d = TrackingContext(turn=1, seed=42)
    tilted_up = Octopus._update(Octopus.RefTilted(w, 1.0, 0.0), ctx_d)
    @test tilted_up isa Octopus.RefTilted && tilted_up.inner.inner !== w.base
    @test tilted_up.inner.inner.phase[1] == 1.0e-2 * draw(1)
    misaligned_up = Octopus._update(Octopus.MisalignedElement(w, eye, (0.0, 0.0, 0.0), eye, (0.0, 0.0, 0.0)), ctx_d)
    @test misaligned_up isa Octopus.MisalignedElement && misaligned_up.inner.inner !== w.base
    @test misaligned_up.inner.inner.phase[1] == 1.0e-2 * draw(1)
    composite_up = Octopus._update(Octopus.CompositeLine((disp, w)), ctx_d)
    @test composite_up isa Octopus.CompositeLine && composite_up.ops[2].inner !== w.base
    @test composite_up.ops[2].inner.phase[1] == 1.0e-2 * draw(1)

    # (g) Test 7's physics. A noisy MISALIGNED cavity through `execute!` equals,
    # bit for bit, the hand composition "frame change, realised cavity, frame
    # change back" built from the compiled wrapper's own frame data and
    # `realize` at turn 0 -- so the realised element really sits INSIDE the
    # frame transforms and the frame is carried untouched. A noisy cavity in a
    # kept-whole `BeamLine` (a `CompositeLine`) equals the flat line.
    set_global_rng!(seed=0x7a11, method=:philox)
    comp = compile_runtime(noisy_spec(x_offset=1.0e-3))
    rep_task = mkrep()
    execute!(TrackingTask((noisy_spec(x_offset=1.0e-3),)), rep_task; turns=1)
    realised = compile_runtime(nominal_spec(phase=(1e-2*draw(0,0x7a11),)))
    @test realised.phase[1] != 0.0
    hand = Octopus.MisalignedElement(realised, comp.qin, comp.oin, comp.qout, comp.oout)
    rep_hand = mkrep()
    track!(rep_hand, (hand,), 1)
    @test same(rep_task, rep_hand)
    rep_nominal = mkrep()
    track!(rep_nominal, (Octopus.MisalignedElement(comp.inner.base, comp.qin, comp.oin,
                                                   comp.qout, comp.oout),), 1)
    @test !same(rep_task, rep_nominal)
    flat_line = (DriftSpec(L=0.5), noisy_spec(), DriftSpec(L=0.5))
    sub_line = (DriftSpec(L=0.5), BeamLine("in", noisy_spec()), DriftSpec(L=0.5))
    set_global_rng!(seed=0x7a11, method=:philox)
    rep_flat = mkrep()
    execute!(TrackingTask(flat_line), rep_flat; turns=3)
    set_global_rng!(seed=0x7a11, method=:philox)
    sub_task = TrackingTask(sub_line)
    rep_sub = mkrep()
    execute!(sub_task, rep_sub; turns=3)
    @test same(rep_flat, rep_sub)
    runtime_sub = Octopus._physics_line(Octopus._runtime_entries(sub_task, rep_sub))
    @test any(e -> e isa Octopus.CompositeLine && any(o -> o isa TurnModulated, e.ops), runtime_sub)
    set_global_rng!(seed=0x7a11, method=:philox)
    rep_nom3 = mkrep()
    execute!(TrackingTask((DriftSpec(L=0.5), nominal_spec(), DriftSpec(L=0.5))), rep_nom3; turns=3)
    @test !same(rep_flat, rep_nom3)

    @test validate_element_metadata().passed
    for k in (:thin_crab_cavity,:thin_rf_cavity)
        for key in (:phase_noise,:strength_noise)
            @test !haskey(parameter_schema(ElementSpec{k}),key)
            @test !haskey(Octopus.DEFAULT_INACTIVE_ELEMENT_PARAMS,(k,key))
            @test_throws "lane=" ElementSpec{k}(; (key=>nothing,)...)
        end
        for arg in (k,Octopus.ELEMENT_META_BY_KIND[k].friendly_constructor)
            help = sprint(io->element_help(io,arg))
            @test occursin("TurnValue",help) && occursin("WhiteNoise",help)
            @test !occursin("phase_noise",help) && !occursin("strength_noise",help)
        end
    end
end
# Probe types of the follow-up testset below (defined at top level, as types
# must be): a holder that neither forwards nor names `inner`, an `inner` holder
# that forwards nothing, and a wrapper forwarding `track_particle` under
# another field name -- the case the `inner` rule cannot see. Defined in Main,
# so the module-filtered derivation of the tripwire above never meets them.
struct _FixGBareOp <: Octopus.AbstractTrackOp; elem::Any; end
struct _FixGInnerNoForward <: Octopus.AbstractTrackOp; inner::Any; end
struct _FixGSubjectOp{E} <: Octopus.AbstractTrackOp; subject::E; end
@inline Octopus.track_particle(method::Octopus.AbstractTrackingMethod, w::_FixGSubjectOp, x, px, y, py, z, pz) =
    Octopus.track_particle(method, w.subject, x, px, y, py, z, pz)
@testset "Elements and scripts follow-ups: the crab cavity's realize and update at forty harmonics, the drift's z update, the catalogue in the snapshot, the harness's readbacks and device, the derived default seed, the ownership tripwire by forwarding" begin
    # Fix group G of the 2026-10-16 crab-noise neighbour audit (leads U1-2,
    # U2-4, S2-1, S4-7, U7-3, U7-4, U6-6, S3-3). Each part was RED on the
    # unfixed tree for its defect's reason (result/audit_crab_noise_2026_10_16/
    # fixes/G_report.md); the script items (the backend-consistency cases, the
    # harness's readbacks, the derived seed) are pinned here by what the suite
    # can see of them -- their text -- and were verified by running them.
    root = pkgdir(Octopus)

    set_global_rng!(seed=42,method=:philox)
    ctx = TrackingContext(turn=3, seed=42)
    a_refresh(plan) = least_allocated(() -> Octopus._refresh_plan!(plan,nothing,3))
    a_update(e,c) = least_allocated(() -> Octopus._update(e,c))
    a_line(l,c) = least_allocated(() -> Octopus._update_line(l,c))
    for N in (32,33,40)
        white(i) = WhiteNoise(1e-2; rng_id=88101,lane=i)
        table = TurnValue(collect(0.001:0.001:0.064);name="t64")
        for shape in (:white,:last,:table)
            phase = ntuple(i -> shape === :white || (shape === :last && i == N) ? 0.1 + white(i) : 0.1,N)
            gain = ntuple(i -> shape === :white ? 1+white(N+i) :
                               (shape === :table && i == N ? 1+table : 1.),N)
            spec = ThinCrabCavitySpec{N}(394e6;phase,strengthX=map(d->2e-3*d,gain),strengthY=map(d->5e-4*d,gain))
            task = TrackingTask((spec,))
            e = only(Octopus._physics_line(Octopus._runtime_entries(task)))
            plan = Octopus._turn_plan(task)
            for _ in 1:2
                a_refresh(plan); a_update(e,ctx); a_line((e,),ctx)
            end
            @testset let N=N, shape=shape
                @test a_refresh(plan) == 0
                @test a_update(e,ctx) == 0
                @test a_line((e,),ctx) == 0
                @test typeof(Octopus._update(e,ctx)) === typeof(e)
                @test e.dependence.value !== e.base
            end
        end
    end

    # (2) U2-4: the shared straight drift's `z` against the closed formula in
    # BigFloat. `z + L - (1 + pz)/ps0 * L` cancelled two numbers near L rounded
    # to eps(L): 94.8 ulp of z = 2e-3 at the probe particle per 0.25 m, up to
    # 6469 ulp over this particle set at L = 2 m, 67.7-94.8 ulp through the
    # thick RF cavity; the cancellation-free excess `L (px^2 + py^2) / (ps0 ((1
    # + pz) + ps0))` is within half an ulp. Pins: 1 ulp for the drift over
    # 101 particles and three lengths (measured worst 0.50), 4 ulp for the
    # thick RF cavity's z and pz (measured 1.20 and 1.05); the old form stays
    # as the negative control.
    zref(L, u) = begin
        x, px, y, py, z, pz = big.(u)
        ps0 = sqrt((1 + pz)^2 - px * px - py * py)
        z + big(L) - (1 + pz) / ps0 * big(L)
    end
    ulps(got, ref) = Float64(abs(big(got) - ref) / big(eps(Float64(ref))))
    u0 = (1.0e-3, 2.0e-4, -5.0e-4, 1.0e-4, 2.0e-3, 1.0e-3)
    rng = Random.Xoshiro(2026)
    particles = [u0]
    for _ in 1:100
        push!(particles, (1.0e-3 * randn(rng), 1.0e-3 * randn(rng), 1.0e-3 * randn(rng), 1.0e-3 * randn(rng),
                          rand(rng, (-1, 1)) * (2.0e-4 + 4.8e-3 * rand(rng)), 1.0e-3 * randn(rng)))
    end
    worst_drift_ulp = maximum(ulps(Octopus._lattice_drift(Val(false), 0.0, L, u...)[5], zref(L, u))
                              for L in (0.25, 0.5, 2.0), u in particles)
    @test worst_drift_ulp <= 1.0
    let (x, px, y, py, z, pz) = u0, L = 0.25
        ps0 = sqrt((1 + pz)^2 - px * px - py * py)
        old_form_ulp = ulps(z + L - (1 + pz) / ps0 * L, zref(L, u0))
        @test old_form_ulp > 10.0                     # the negative control: the pre-fix form
    end
    rf = compile_runtime(ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=PMASS_EV, phase=0.3, L=0.5))
    rfref = let (x, px, y, py, z, pz) = big.(u0), b0 = big(rf.beta0), g0 = big(rf.gamma0), L = big(0.5)
        drift(x, px, y, py, z, pz, L) = (ps0 = sqrt((1 + pz)^2 - px * px - py * py);
            (x + px / ps0 * L, px, y + py / ps0 * L, py, z + L - (1 + pz) / ps0 * L, pz))
        x, px, y, py, z, pz = drift(x, px, y, py, z, pz, L / 2)
        z1, pt = Octopus.convert_longitudinal(Octopus.PATHLENGTH_DELTA => Octopus.TIME_ENERGY, z, pz; beta0=b0, gamma0=g0)
        pt += big(rf.strength) * sin(big(rf.k) * z1 + big(rf.phase))
        zn, pzn = Octopus.convert_longitudinal(Octopus.TIME_ENERGY => Octopus.PATHLENGTH_DELTA, z1, pt; beta0=b0, gamma0=g0)
        drift(x, px, y, py, zn, pzn, L / 2)
    end
    rf_out = rf(u0...)
    @test ulps(rf_out[5], rfref[5]) <= 4.0
    @test ulps(rf_out[6], rfref[6]) <= 4.0

    # (3) S4-7: every catalogue entry is in the snapshot and in
    # `summarize_registry().examples`, which listed the three category TYPES
    # and no entry before.
    md = registry_snapshot_markdown()
    listed = summarize_registry().examples
    for e in example_catalog()
        @testset let title = e.title
            in_snapshot = occursin("`" * e.title * "`", md)
            @test in_snapshot
            @test Symbol(e.title) in listed
        end
    end

    # (4) U7-3 / U7-4: the harness's summary line reads back and records the
    # device; what the suite can see of a script is its text (the lines were
    # verified by running the harness on the CPU and on CUDA). Bools first,
    # so a failure prints a word and not the file.
    harness = read(joinpath(root, "test", "examples", "crab_cavity_noise.jl"), String)
    validation = read(joinpath(root, "validation", "crab_cavity_noise_response.jl"), String)
    harness_has = (header_field = occursin("device=<n|NA>", harness),
                   summary_field = occursin("\" device=\"", harness),
                   device_receipt = occursin(":cuda_device", harness),
                   seed_ledger = occursin("rng_seed", harness))
    validation_has = (device_field = occursin("fields[\"device\"]", validation),
                      device_in_verify = occursin("device", split(validation, "function verify_receipt")[2][1:2000]))
    @test harness_has == map(_ -> true, harness_has)
    @test validation_has == map(_ -> true, validation_has)

    # (4b) Fix batch 4 (2026-10-22; D13, F-209/U40-12): the crab script's
    # reference numbers are declared once (`REPORT_REFERENCE_DEFAULTS`) and the
    # script holds its own header to them at load, but CI never runs the
    # script, so the suite holds the declaration to the theory note's text --
    # section 6's production-point rates and section 5.2's tune-band pink
    # ratios, parsed from the note's own table and sentence -- and the header's
    # default `cases=` list to the sweep table's rows (every id but the
    # optional C3, in the table's order), the derivation spelled as the script
    # spells it.
    note = read(joinpath(root, "docs", "theory", "crab_cavity_noise_response.md"), String)
    defaults_block = match(r"const REPORT_REFERENCE_DEFAULTS = \((.*?)\n\)"s, validation)
    @test defaults_block !== nothing
    script_ref(key) = (m = defaults_block === nothing ? nothing :
                           match(Regex(key * "\\s*=\\s*([0-9.eE+-]+)"), defaults_block.captures[1]);
                       m === nothing ? nothing : parse(Float64, m.captures[1]))
    note_rate(row) = (m = match(row, note);
                      m === nothing ? nothing : parse(Float64, m.captures[1]) * 10.0^parse(Int, m.captures[2]))
    note_ratio(plane) = (m = match(Regex("\\\\bar\\\\rho_" * plane * " \\\\approx ([0-9.]+)"), note);
                         m === nothing ? nothing : parse(Float64, m.captures[1]))
    crab_refs = (ref_phase_white_x = (script_ref("ref_phase_white_x"),
                                      note_rate(r"\| phase, [^|\n]*\| white \| \$x\$ \| \$([0-9.]+)\\times10\^\{(-?\d+)\}\$")),
                 ref_amp_white_x = (script_ref("ref_amp_white_x"),
                                    note_rate(r"\| amplitude, [^|\n]*\| white \| \$x\$ \| \$([0-9.]+)\\times10\^\{(-?\d+)\}\$")),
                 ref_pink_ratio_x = (script_ref("ref_pink_ratio_x"), note_ratio("x")),
                 ref_pink_ratio_y = (script_ref("ref_pink_ratio_y"), note_ratio("y")))
    for (name, (code, doc)) in pairs(crab_refs)
        @testset let reference = name, script_value = code, note_value = doc
            @test script_value !== nothing && note_value !== nothing
            @test script_value !== nothing && note_value !== nothing &&
                  isapprox(script_value, note_value; rtol=1e-9)
        end
    end
    sweep_block = match(r"const SWEEP_CASES = \((.*?)\n\)"s, validation)
    header_cases = match(r"sweep\s+tag=<tag> \[cases=([A-Za-z0-9,]+) ", validation)
    @test sweep_block !== nothing && header_cases !== nothing
    if sweep_block !== nothing && header_cases !== nothing
        ids = [String(m.captures[1]) for m in eachmatch(r"\(id = \"([A-Za-z0-9]+)\"", sweep_block.captures[1])]
        @test length(ids) >= 17 && "C3" in ids          # the note's sweep table and its optional row
        @test header_cases.captures[1] == join(filter(!=("C3"), ids), ",")
        @test occursin("const SWEEP_DEFAULT_ORDER = join([c.id for c in SWEEP_CASES if c.id != \"C3\"], \",\")", validation)
    end

    # (5) U6-6: the default seed is one constant per MPI-capable harness,
    # derived by the MPI testset from the harness's text; the suite's own
    # text no longer carries the copy.
    suite = _suite_text()
    suite_copies_seed = occursin("joinpath(outdir, \"123456789\")", suite)
    @test !suite_copies_seed
    # Every harness that mentions the switch at all must carry the exact gate
    # line this loop keys on, and the loop must have visited the MPI-capable
    # ones (2026-10-18 audit F-211/U31-5: a bare `continue` on a respelled
    # gate line left this part with no executed assertion and a green
    # summary; the sibling scan in the MPI testset carries both tripwires).
    seed_gate = "use_mpi = env_bool(\"OCTOPUS_USE_MPI\", false)"
    visited = String[]
    for h in sort(filter(f -> endswith(f, ".jl"), readdir(joinpath(root, "test", "examples"))))
        text = read(joinpath(root, "test", "examples", h), String)
        occursin("OCTOPUS_USE_MPI", text) || continue
        @testset let harness = h, has_gate = occursin(seed_gate, text)
            @test has_gate                            # the gate line, spelled as this loop keys on it
        end
        occursin(seed_gate, text) || continue
        push!(visited, h)
        m = match(r"^const HARNESS_DEFAULT_SEED = (\d+)"m, text)
        @testset let harness = h
            @test m !== nothing
            reads_constant = m !== nothing && occursin("HARNESS_DEFAULT_SEED", split(text, "HARNESS_DEFAULT_SEED = ")[2])
            @test reads_constant                      # read by the harness, not only declared
        end
    end
    @test length(visited) >= 2                        # the MPI-capable harnesses were visited (three today)

    # (6) S3-3: the wrapper set by forwarding, both ways. On Octopus's own
    # track ops the derivation names the three wrappers and agrees with the
    # `inner` rule; on the probe types it finds the forwarder under another
    # field name and rejects the bare holder and the `inner` holder that
    # forwards nothing -- the discriminating power the field rule lacked.
    octopus_ops = Octopus._concrete_octopus_subtypes(Octopus.AbstractTrackOp)
    derived = _forwarding_track_ops(octopus_ops)
    @test derived == Set(Any[Octopus.MisalignedElement, Octopus.RefTilted, Octopus.TurnModulated])
    @test Set(Any[T for T in octopus_ops if :inner in fieldnames(Base.unwrap_unionall(T))]) == derived
    probe = _forwarding_track_ops((_FixGBareOp, _FixGInnerNoForward, _FixGSubjectOp, Octopus.CompositeLine, Octopus.RefTilted))
    @test probe == Set(Any[_FixGSubjectOp, Octopus.RefTilted])
    # The pattern is assembled at run time so this line's own text is not an
    # occurrence (2026-10-18 audit F-211/U31-2: the literal matched itself and
    # the pin could not fail); the one occurrence left is the derivation in
    # "Turn modulation: rules, wrapper and the pure hook".
    derivation_line = "derived = _forwarding_track_ops(" * "octopus_track_ops)"
    @test count(derivation_line, suite) == 1
end

@testset "Spectral turn table: exact spectrum, rms, phases and refusals" begin
    # docs/design/spectral_turn_table.md (owner's go-ahead 2026-10-15, stage 1
    # 2026-10-16): the producer side of the table rule's D7 boundary --
    # `spectral_turn_table`, the offline synthesis, and `SpectralNoise`, the
    # spec-level rule that resolves into that table at compile -- through the
    # note's section 6 checks 1 to 5 plus the `amplitudes = :rayleigh` keyword
    # of the owner's Q3 decision (2026-10-16). Every tolerance is stated at its
    # pin; the statistical ones are derived in the comments below from the
    # construction, not fitted. The RED EVIDENCE is the negative controls --
    # the pink table against the flat periodogram, the flat table against the
    # pink slope, the D2 amplitude trap (`1/f` handed as an amplitude) against
    # the slope, the Rayleigh table against the exact periodogram, a two-bin
    # table against Gaussian kurtosis -- each asserted to FAIL the pin it
    # mirrors by a stated margin.
    #
    # Rayleigh tolerances (owner corrections 2026-10-16, from a 200-draw
    # simulation): the per-bin ratio periodogram/(c^2 S) of a Rayleigh table is
    # Exp(1), so its band mean is 1 with sd 1/sqrt(K) -> pinned within
    # 5/sqrt(K); its sample variance is 1 with sd sqrt(8/K) -> within
    # 5 sqrt(8/K); the realised rms scatters by 1/(2 sqrt(K_eff)) of sigma
    # with K_eff = (sum w_k)^2 / sum w_k^2 over the band weights w_k = 2 a_k^2
    # (Nyquist 1 a_k^2), K for a flat band and about 294 of 32765 bins for the
    # pink band (its power sits in the lowest bins) -> within 5/(2 sqrt(K_eff));
    # the time-series excess kurtosis of a wide FLAT Rayleigh table has sd
    # about 0.015 -> within 0.15 of 0 (a ten-sigma band), while the pink one
    # has sd about 0.066 and is printed, not pinned. The sample correlation of
    # two tables of one spectrum with independent phases is a weighted mean of
    # cos(dphi_k): sd 1/sqrt(2 K_eff) for fixed amplitudes (the note's
    # 4/sqrt(N) is this bound for a full-band flat table, K_eff = N/2) and
    # about 1/sqrt(K_eff) for Rayleigh ones (E rho^4 = 2).
    sp_data(t) = vec(t.source.values)
    sp_N = 2^16
    sp_sigma = 1.0e-5
    sp_seed, sp_id = 2026, 11
    sp_rfft = Octopus.FFTW.rfft
    sp_bins(lb, ub, N) = [k for k in 1:N÷2 if lb <= k / N <= ub]
    sp_weights(S, ks, N) = [((iseven(N) && k == N ÷ 2) ? 1.0 : 2.0) * S(k / N) for k in ks]
    # The D5 scale, re-derived from the note -- sigma N / sqrt(2 sum_interior a^2 + a_Nyquist^2) -- never read from the code.
    sp_scale(S, ks, N, sigma) = sigma * N / sqrt(sum(sp_weights(S, ks, N)))
    sp_keff(S, ks, N) = (w = sp_weights(S, ks, N); sum(w)^2 / sum(abs2, w))
    sp_rms(x) = (m = sum(x) / length(x); sqrt(sum(abs2, x .- m) / length(x)))
    sp_periodogram(x) = abs2.(sp_rfft(x))          # bin k at index k + 1
    sp_corr(a, b) = (ma = sum(a) / length(a); mb = sum(b) / length(b);
                     sum((a .- ma) .* (b .- mb)) / sqrt(sum(abs2, a .- ma) * sum(abs2, b .- mb)))
    sp_kurt(v) = (m = sum(v) / length(v); d = v .- m;
                  (sum(d .^ 4) / length(v)) / (sum(d .^ 2) / length(v))^2 - 3)
    sp_err(f) = try f(); nothing catch e; e end
    sp_msg(err) = err === nothing ? "" : err isa ArgumentError ? err.msg : sprint(showerror, err)   # the message itself, without the type prefix
    sp_shapes = (flat = f -> 1.0, pink = f -> 1.0 / f)   # the note's D2 shapes, the expectation the presets must meet

    # (a) The preset table is the one source: the note's two shapes, the two
    # docstrings derived from it (`?spectral_turn_table`, `?SpectralNoise`
    # render and name every preset and the D2 trap), the unknown-preset
    # refusal listing it.
    @test Tuple(keys(Octopus._SPECTRAL_PRESETS)) == (:flat, :pink)
    for (k, p) in pairs(Octopus._SPECTRAL_PRESETS), f in (1.0e-4, 0.25, 0.5)
        @test p.S(f) == sp_shapes[k](f)
        @test occursin(p.label, string(k))
    end
    for nm in (:spectral_turn_table, :SpectralNoise)
        d = string(Base.Docs.doc(Base.Docs.Binding(Octopus, nm)))
        @testset let documented = nm
            @test !occursin("No documentation found", d)
            @test all(occursin(":" * String(k), d) for k in keys(Octopus._SPECTRAL_PRESETS))
            @test occursin("brown", d) && occursin("sqrt", d)
        end
    end
    @test :spectral_turn_table in names(Octopus) && :SpectralNoise in names(Octopus)

    # Check 1 on one table (measured 2026-10-16 on these tables, the pins'
    # envelope: flat rms_rel 2.2e-16, periodogram_rel 8.9e-16,
    # outside_over_peak 6.6e-32, dc_over_peak 1.5e-33; pink -1.2e-15, 1.5e-14,
    # 3.4e-33, 5.0e-35): the population rms equals sigma within 1e-12
    # relative, the periodogram over c^2 equals S(f_k) within 1e-10 relative on
    # every band bin, every bin outside the band is below 1e-12 of the band
    # peak, the DC bin too and the mean is zero to rounding (measured 1.6e-17
    # of sigma; pinned at 1e-12).
    function sp_check1(x, S, lb, ub, N, sigma; label)
        ks = sp_bins(lb, ub, N)
        c = sp_scale(S, ks, N, sigma)
        P = sp_periodogram(x)
        inband = falses(N ÷ 2 + 1)
        for k in ks
            inband[k + 1] = true
        end
        rel = maximum(abs(P[k + 1] / c^2 - S(k / N)) / S(k / N) for k in ks)
        peak = maximum(P[k + 1] for k in ks)
        outside = maximum(P[.!inband]) / peak
        @testset let table = label, bins = length(ks), rms_rel = sp_rms(x) / sigma - 1,
                     periodogram_rel = rel, outside_over_peak = outside, dc_over_peak = P[1] / peak,
                     mean_over_sigma = (sum(x) / N) / sigma
            @test length(x) == N
            @test abs(rms_rel) <= 1.0e-12
            @test periodogram_rel <= 1.0e-10
            @test outside_over_peak <= 1.0e-12
            @test dc_over_peak <= 1.0e-12
            @test abs(mean_over_sigma) <= 1.0e-12
        end
        return (c = c, ks = ks, P = P, rel = rel, inband = inband)
    end

    # (b) Check 1: `:flat` over (1e-3, 1e-2) and `:pink` over (2^-14, 1/2) at
    # N = 2^16 (590 and 32765 bins; the pink band ends on the Nyquist bin,
    # which counts once), plus the small Nyquist case N = 64 over (1/64, 1/2):
    # exactly 32 bins, so no few-bins warning, and the Nyquist weight 1 is
    # what makes its rms exact (weight 2 there would miss sigma by 0.8 %).
    cases = (("flat", :flat, sp_shapes.flat, 1.0e-3, 1.0e-2), ("pink", :pink, sp_shapes.pink, 2.0^-14, 0.5))
    tables = Dict{String,Any}()
    for (label, preset, S, lb, ub) in cases
        t = spectral_turn_table(preset, sp_sigma, (lb, ub); turns=sp_N, seed=sp_seed, rng_id=sp_id)
        @test t isa TurnValue && t.source.input_type === Float64
        tables[label] = (t, sp_check1(sp_data(t), S, lb, ub, sp_N, sp_sigma; label=label))
    end
    for (label, preset, S) in (("flat N=64 Nyquist", :flat, sp_shapes.flat), ("pink N=64 Nyquist", :pink, sp_shapes.pink))
        t64 = @test_logs spectral_turn_table(preset, sp_sigma, (1 / 64, 0.5); turns=64, seed=sp_seed, rng_id=sp_id)
        r64 = sp_check1(sp_data(t64), S, 1 / 64, 0.5, 64, sp_sigma; label=label)
        @test length(r64.ks) == 32 && r64.ks[end] == 32
        @test abs(imag(sp_rfft(sp_data(t64))[33])) <= 1.0e-12 * abs(sp_rfft(sp_data(t64))[33])   # the Nyquist entry is real
    end
    # the Nyquist bin sign follows the phase: + when cos(phi) >= 0
    t_nyq = @test_logs spectral_turn_table(:flat, 1.0, (1 / 64, 0.5); turns=64, seed=sp_seed, rng_id=sp_id)
    phi_nyq = 2pi * Octopus.octopus_uniform01(UInt64(sp_seed), Octopus.RNG_PHILOX, 0, UInt64(sp_id), 32, 1, Float64)
    @test sign(real(sp_rfft(sp_data(t_nyq))[33])) == (cos(phi_nyq) >= 0 ? 1.0 : -1.0)

    # (c) Check 2, the slope: power per octave band (bins 2^j .. 2^(j+1) - 1)
    # over the twelve FULL octaves of (2^-14, 1/2) at N = 2^16, j = 2..13
    # (the top octave [2^14, 2^15] ends on the band's closed Nyquist edge and
    # is excluded); least-squares slope of log2(power) per octave within 0.02
    # of 0 for the pink table (measured -0.0083). The factory has no ripple:
    # the per-bin periodogram is exactly c^2 N/k (check 1), so the octave sums
    # are exactly c^2 N H(2^j, 2^(j+1) - 1), and the only departure from flat
    # is the discrete harmonic sum (the lowest octave's sum_{k=4}^{7} 1/k is
    # 1.096 ln 2, a step of log2 -0.066 to the next, halving per octave); the
    # measured slope equals that expectation to 1e-9. Negative controls: the
    # `:flat` table's slope is +1 exactly (2^j bins at equal power) and the D2
    # trap -- `1/f` as an AMPLITUDE, i.e. the custom PSD `f -> 1/f^2` -- gives
    # -1.017, one unit per octave steeper; both miss the pink pin by about 50
    # times its tolerance (the flat by exactly 50, the brown by 50.8).
    sp_octave(P, j) = sum(P[k + 1] for k in 2^j:2^(j + 1) - 1)
    function sp_slope(y)
        x = collect(0.0:length(y) - 1)
        xm, ym = sum(x) / length(x), sum(y) / length(y)
        return sum((x .- xm) .* (y .- ym)) / sum(abs2, x .- xm)
    end
    y_pink = [log2(sp_octave(tables["pink"][2].P, j)) for j in 2:13]
    y_expected = [log2(sum(1 / k for k in 2^j:2^(j + 1) - 1)) for j in 2:13]
    slope_pink = sp_slope(y_pink)
    sp_slope_tol = 0.02                 # the pink pin; the controls below are stated in units of it
    @testset let slope = slope_pink, expected = sp_slope(y_expected), steps = round.(diff(y_pink); digits=4)
        @test abs(slope) <= sp_slope_tol
        @test abs(slope - expected) <= 1.0e-9
        @test maximum(abs.(y_pink .- y_expected .- (sum(y_pink) - sum(y_expected)) / 12)) <= 1.0e-9
    end
    t_flat_wide = spectral_turn_table(:flat, sp_sigma, (2.0^-14, 0.5); turns=sp_N, seed=sp_seed, rng_id=sp_id)
    slope_flat = sp_slope([log2(sp_octave(sp_periodogram(sp_data(t_flat_wide)), j)) for j in 2:13])
    t_brown = spectral_turn_table("brown" => f -> 1 / f^2, sp_sigma, (2.0^-14, 0.5); turns=sp_N, seed=sp_seed, rng_id=sp_id)
    slope_brown = sp_slope([log2(sp_octave(sp_periodogram(sp_data(t_brown)), j)) for j in 2:13])
    # The flat slope is exactly +1 by construction, so "50 times the pink
    # tolerance" is saturated, not exceeded: measured 1 + 30 ulp here and
    # 1 + 2e-18 in BigFloat (2026-10-18 audit F-210), and a strict `> 50 tol`
    # rode on the sign of that rounding -- a false red that would abort the
    # suite. The controls are pinned at 40 times the pink tolerance, in units
    # of the constant the pink pin reads, so a widened pink pin fails here.
    @testset let negative_control = "slopes", flat = slope_flat, brown = slope_brown, tol = sp_slope_tol
        @test abs(slope_flat - 1.0) <= 1.0e-9
        @test abs(slope_flat) >= 40 * sp_slope_tol
        @test abs(slope_brown + 1.0) <= 0.05
        @test abs(slope_brown) >= 40 * sp_slope_tol
    end
    @test t_brown.source.name == "spectral(brown; sigma=1.0e-5, band=6.103515625e-5..0.5, turns=65536, seed=2026, rng_id=11, lane=0, amplitudes=fixed)"

    # (d) Negative control for check 1: the pink table against the FLAT
    # comparison (its band bins span a factor 8192 in power) misses by more
    # than 0.5 relative where the pin is 1e-10, and the flat table against the
    # pink shape likewise.
    let rp = tables["pink"][2], rf = tables["flat"][2]
        c_flat = sp_scale(sp_shapes.flat, rp.ks, sp_N, sp_sigma)
        @test maximum(abs(rp.P[k + 1] / c_flat^2 - 1.0) for k in rp.ks) > 0.5
        c_pink = sp_scale(sp_shapes.pink, rf.ks, sp_N, sp_sigma)
        @test maximum(abs(rf.P[k + 1] / c_pink^2 - sp_shapes.pink(k / sp_N)) / sp_shapes.pink(k / sp_N) for k in rf.ks) > 0.5
    end

    # (e) Check 3: the owner's generator (the note's section 1), written here
    # with `rand()` replaced by the injected Philox phase of the same bin and
    # `std` in population form, equals the `:flat` table over the same band to
    # 1e-12 relative; its closed band selects exactly the factory's bins. This
    # also pins the phase keying bit for bit: the factory's phases ARE
    # 2 pi octopus_uniform01(seed, RNG_PHILOX, 0, rng_id, k, 1).
    function sp_owner_noise(f0, bw, N, fs, sigma, phase)
        f = Octopus.FFTW.rfftfreq(N, fs)
        index = findall((f .>= f0 - bw / 2) .& (f .<= f0 + bw / 2))
        A = zeros(Complex{Float64}, length(f))
        A[index] .= [exp(1im * 2pi * phase(i - 1)) for i in index]   # bin k = i - 1
        ret = Octopus.FFTW.irfft(A, N)
        mu = sum(ret) / N
        ret .*= sigma / sqrt(sum(abs2, ret .- mu) / N)
        return ret, index .- 1
    end
    sp_phase(k) = Octopus.octopus_uniform01(UInt64(sp_seed), Octopus.RNG_PHILOX, 0, UInt64(sp_id), k, 1, Float64)
    owner, owner_bins = sp_owner_noise(5.5e-3, 9.0e-3, sp_N, 1.0, sp_sigma, sp_phase)
    x_flat = sp_data(tables["flat"][1])
    @test owner_bins == tables["flat"][2].ks
    @test maximum(abs.(owner .- x_flat)) <= 1.0e-12 * maximum(abs.(x_flat))
    # ... and a table with the phases shifted by one bin is NOT the owner's
    # (the comparison can fail): the same generator keyed on k + 1.
    shifted, _ = sp_owner_noise(5.5e-3, 9.0e-3, sp_N, 1.0, sp_sigma, k -> sp_phase(k + 1))
    @test maximum(abs.(shifted .- x_flat)) > 0.1 * maximum(abs.(x_flat))

    # (f) Check 4: reproducibility and independence. Equal arguments give equal
    # digests, offsets and the canonical name (D7; pinned as text, never a
    # digest value, D9); rng_id + 1 and seed + 1 give different digests and a
    # sample correlation within the derived bound; the note's 4/sqrt(N) is
    # pinned on the table it describes, the full-band flat one; a band given in
    # hertz with f_rev = 2^16 (an exact scaling) reproduces the tune table bit
    # for bit with the tunes in the name; `T = Float32` converts at the end.
    t_pink = tables["pink"][1]
    t_again = spectral_turn_table(:pink, sp_sigma, (2.0^-14, 0.5); turns=sp_N, seed=sp_seed, rng_id=sp_id)
    @test t_again.source.digest == t_pink.source.digest && sp_data(t_again) == sp_data(t_pink) && t_again.source.name == t_pink.source.name
    @test t_pink.source.name == "spectral(pink; sigma=1.0e-5, band=6.103515625e-5..0.5, turns=65536, seed=2026, rng_id=11, lane=0, amplitudes=fixed)"
    @test tables["flat"][1].source.name == "spectral(flat; sigma=1.0e-5, band=0.001..0.01, turns=65536, seed=2026, rng_id=11, lane=0, amplitudes=fixed)"
    @test spectral_turn_table(:flat, sp_sigma, (1.0e-3, 1.0e-2); turns=sp_N, seed=sp_seed, rng_id=sp_id, name="mine").source.name == "mine"
    t_next = spectral_turn_table(:pink, sp_sigma, (2.0^-14, 0.5); turns=sp_N, seed=sp_seed, rng_id=sp_id + 1)
    t_seed = spectral_turn_table(:pink, sp_sigma, (2.0^-14, 0.5); turns=sp_N, seed=sp_seed + 1, rng_id=sp_id)
    keff_pink = sp_keff(sp_shapes.pink, tables["pink"][2].ks, sp_N)
    @testset let K = length(tables["pink"][2].ks), K_eff = keff_pink, corr_next = sp_corr(sp_data(t_pink), sp_data(t_next)),
                 corr_seed = sp_corr(sp_data(t_pink), sp_data(t_seed)), bound = 4 / sqrt(2 * keff_pink)
        @test t_next.source.digest != t_pink.source.digest && t_seed.source.digest != t_pink.source.digest && t_next.source.digest != t_seed.source.digest
        @test abs(corr_next) <= bound       # measured -0.084 against 0.165 (K_eff 294 of 32765 bins)
        @test abs(corr_seed) <= bound
        @test abs(K_eff - 294.4) < 1.0
    end
    full = spectral_turn_table(:flat, sp_sigma, (1 / sp_N, 0.5); turns=sp_N, seed=sp_seed, rng_id=sp_id)
    full_next = spectral_turn_table(:flat, sp_sigma, (1 / sp_N, 0.5); turns=sp_N, seed=sp_seed, rng_id=sp_id + 1)
    @test length(sp_bins(1 / sp_N, 0.5, sp_N)) == sp_N ÷ 2
    @test abs(sp_corr(sp_data(full), sp_data(full_next))) <= 4 / sqrt(sp_N)   # the note's bound: K_eff = N/2 here
    t_hz = spectral_turn_table(:pink, sp_sigma, (2.0^-14 * 65536.0, 0.5 * 65536.0); turns=sp_N, seed=sp_seed, rng_id=sp_id, f_rev=65536.0)
    @test sp_data(t_hz) == sp_data(t_pink) && t_hz.source.name == t_pink.source.name
    t_hz_real = spectral_turn_table(:pink, sp_sigma, (100.0, 39100.0); turns=sp_N, seed=sp_seed, rng_id=sp_id, f_rev=78.2e3)
    sp_check1(sp_data(t_hz_real), sp_shapes.pink, 100.0 / 78.2e3, 39100.0 / 78.2e3, sp_N, sp_sigma; label="pink in hertz, f_rev 78.2 kHz")
    @test occursin("band=$(repr(100.0 / 78.2e3))..$(repr(39100.0 / 78.2e3))", t_hz_real.source.name)
    t_32 = spectral_turn_table(:pink, sp_sigma, (2.0^-14, 0.5); turns=sp_N, seed=sp_seed, rng_id=sp_id, T=Float32)
    @test t_32 isa TurnValue && t_32.source.input_type === Float32 && sp_data(t_32) == Float32.(sp_data(t_pink))
    @test sp_data(spectral_turn_table(:flat, 0, (1 / 32, 0.5); turns=1024, seed=1, rng_id=1)) == zeros(1024)   # sigma 0: a quiet table
    # The `lane` keyword (review F1, 2026-10-16): the table's lane enters the
    # bin keying as the counter RNG's turn field. `lane = 0` is the default
    # and the offline table, bitwise the default's (its phases are the ones
    # (e) pinned, turn field 0); lane 1 under the same (seed, rng_id) is
    # another table, named `lane=1`, with the sample correlation of two
    # independent tables of one spectrum (the bound above), its phases the
    # documented draws with 1 in the turn field; lanes 1 and 2 differ from
    # each other likewise; the Rayleigh moduli follow the lane as the phases
    # do. `_prepare_turn_source` passes a rule's lane (the consumer testset).
    t_lane0 = spectral_turn_table(:pink, sp_sigma, (2.0^-14, 0.5); turns=sp_N, seed=sp_seed, rng_id=sp_id, lane=0)
    t_lane1 = spectral_turn_table(:pink, sp_sigma, (2.0^-14, 0.5); turns=sp_N, seed=sp_seed, rng_id=sp_id, lane=1)
    t_lane2 = spectral_turn_table(:pink, sp_sigma, (2.0^-14, 0.5); turns=sp_N, seed=sp_seed, rng_id=sp_id, lane=2)
    @test sp_data(t_lane0) == sp_data(t_pink) && t_lane0.source.digest == t_pink.source.digest && t_lane0.source.name == t_pink.source.name
    @test occursin("rng_id=11, lane=0, amplitudes=fixed", t_pink.source.name)
    @test t_lane1.source.name == replace(t_pink.source.name, "lane=0" => "lane=1") && t_lane2.source.name == replace(t_pink.source.name, "lane=0" => "lane=2")
    @testset let K_eff = keff_pink, corr_01 = sp_corr(sp_data(t_pink), sp_data(t_lane1)),
                 corr_12 = sp_corr(sp_data(t_lane1), sp_data(t_lane2)), bound = 4 / sqrt(2 * keff_pink)
        @test t_lane1.source.digest != t_pink.source.digest && t_lane2.source.digest != t_pink.source.digest && t_lane2.source.digest != t_lane1.source.digest
        @test abs(corr_01) <= bound
        @test abs(corr_12) <= bound
    end
    ks_lane = tables["pink"][2].ks
    X_lane0 = sp_rfft(sp_data(t_pink))
    X_lane1 = sp_rfft(sp_data(t_lane1))
    phase_lane1 = [cis(2pi * Octopus.octopus_uniform01(UInt64(sp_seed), Octopus.RNG_PHILOX, 1, UInt64(sp_id), k, 1, Float64)) for k in ks_lane]
    @test maximum(abs(X_lane1[k + 1] / abs(X_lane1[k + 1]) - phase_lane1[j]) for (j, k) in enumerate(ks_lane) if k != sp_N ÷ 2) <= 1.0e-9
    @test maximum(abs(X_lane1[k + 1] / abs(X_lane1[k + 1]) - X_lane0[k + 1] / abs(X_lane0[k + 1]))
                  for k in ks_lane if k != sp_N ÷ 2) > 1.0          # the lane-0 phases are NOT lane 1's (the comparison can fail)
    t_lane1_r = spectral_turn_table(:pink, sp_sigma, (2.0^-14, 0.5); turns=sp_N, seed=sp_seed, rng_id=sp_id, lane=1, amplitudes=:rayleigh)
    rho_lane1 = [sqrt(sum(abs2, Octopus.octopus_normal_pair(UInt64(sp_seed), Octopus.RNG_PHILOX, 1, UInt64(sp_id), k, 2, Float64)) / 2) for k in ks_lane]
    X_lane1_r = sp_rfft(sp_data(t_lane1_r))
    q_lane1 = [X_lane1_r[k + 1] / X_lane1[k + 1] for k in ks_lane]
    @test maximum(abs(imag(z)) / abs(z) for z in q_lane1) <= 1.0e-10
    @test maximum(abs.(real.(q_lane1) .- rho_lane1) ./ rho_lane1) <= 1.0e-10
    @test t_lane1_r.source.name == replace(t_lane1.source.name, "amplitudes=fixed" => "amplitudes=rayleigh")

    # (g) `amplitudes = :rayleigh` (owner Q3, 2026-10-16): the same phases bin
    # for bin, the same scale c, Rayleigh moduli rho_k = |z_k| from the
    # documented pair-2 draws, a stationary Gaussian process matching the
    # target in expectation. The keyword's EFFECT is pinned by what the fixed
    # table cannot do: the per-bin ratio periodogram/(c^2 S) has unit variance
    # (the fixed table's is 0 to 1e-20), so the Rayleigh table FAILS check 1's
    # exact-periodogram pin by more than 5e9 times its tolerance; dividing the
    # moduli out recovers the fixed table's spectrum bin for bin.
    rayleigh = Dict{String,Any}()
    for (label, preset, S, lb, ub) in cases
        tf, rf = tables[label]
        tr = spectral_turn_table(preset, sp_sigma, (lb, ub); turns=sp_N, seed=sp_seed, rng_id=sp_id, amplitudes=:rayleigh)
        rayleigh[label] = tr
        ks, c = rf.ks, rf.c
        K = length(ks)
        keff = sp_keff(S, ks, sp_N)
        Pr = sp_periodogram(sp_data(tr))
        ratio = [Pr[k + 1] / (c^2 * S(k / sp_N)) for k in ks]
        mean_ratio = sum(ratio) / K
        var_ratio = sum(abs2, ratio .- mean_ratio) / K
        peak = maximum(Pr[k + 1] for k in ks)
        Xf = sp_rfft(sp_data(tf))
        Xr = sp_rfft(sp_data(tr))
        q = [Xr[k + 1] / Xf[k + 1] for k in ks]
        rho = [sqrt(sum(abs2, Octopus.octopus_normal_pair(UInt64(sp_seed), Octopus.RNG_PHILOX, 0, UInt64(sp_id), k, 2, Float64)) / 2)
               for k in ks]
        @testset let table = label * " rayleigh", K = K, K_eff = keff, mean_ratio = mean_ratio, var_ratio = var_ratio,
                     rms_rel = sp_rms(sp_data(tr)) / sp_sigma - 1, outside_over_peak = maximum(Pr[.!rf.inband]) / peak,
                     dc_over_peak = Pr[1] / peak, max_ratio_dev = maximum(abs.(ratio .- 1)),
                     fixed_var_ratio = sum(abs2, [rf.P[k + 1] / (c^2 * S(k / sp_N)) for k in ks] .- 1) / K
            @test tr isa TurnValue && tr.source.input_type === Float64 && length(sp_data(tr)) == sp_N
            @test tr.source.name == replace(tf.source.name, "amplitudes=fixed" => "amplitudes=rayleigh")
            @test tr.source.digest != tf.source.digest
            @test abs(mean_ratio - 1) <= 5 / sqrt(K)
            @test abs(var_ratio - 1) <= 5 * sqrt(8 / K)
            @test abs(rms_rel) <= 5 / (2 * sqrt(keff))
            @test outside_over_peak <= 1.0e-12
            @test dc_over_peak <= 1.0e-12
            # the keyword acts: the exact-periodogram pin (1e-10) is missed by a factor above 5e9
            @test max_ratio_dev > 0.5
            @test fixed_var_ratio <= 1.0e-20
            # the phases are the fixed table's bin for bin, the moduli the documented draws
            @test maximum(abs(imag(z)) / abs(z) for z in q) <= 1.0e-10
            @test maximum(abs.(real.(q) .- rho) ./ rho) <= 1.0e-10
            @test abs(sum(abs2, rho) / K - 1) <= 5 / sqrt(K)         # E rho^2 = 1
        end
        # reproducibility and independence, as for the fixed table
        @test spectral_turn_table(preset, sp_sigma, (lb, ub); turns=sp_N, seed=sp_seed, rng_id=sp_id, amplitudes=:rayleigh).source.digest == tr.source.digest
        tr_next = spectral_turn_table(preset, sp_sigma, (lb, ub); turns=sp_N, seed=sp_seed, rng_id=sp_id + 1, amplitudes=:rayleigh)
        @testset let table = label * " rayleigh", corr_next = sp_corr(sp_data(tr), sp_data(tr_next)), bound = 4 / sqrt(keff)
            @test tr_next.source.digest != tr.source.digest
            @test abs(corr_next) <= bound      # measured 0.037 (flat, bound 0.165) and -0.036 (pink, bound 0.233)
        end
    end
    # Kurtosis. On the wide flat band (2^-14, 1/2) the Rayleigh table's excess
    # kurtosis is within 0.15 of 0 (measured 0.030; sd about 0.015). The FIXED
    # wide table is near 0 as well (measured 0.022 flat, 0.046 pink): with
    # thousands of bins the time series of either mode is near-Gaussian, so the
    # time kurtosis is NOT what separates the modes (the periodogram spread
    # above is). What it does show is that a fixed table on few bins is a
    # waveform: TWO bins give exactly -0.75 (-1.5 sum a^4 / (sum a^2)^2 for two
    # equal sinusoids, independent of the phases; eight consecutive bins
    # resonate through k1 + k2 = k3 + k4 and scatter by 0.6 across phase
    # draws, so the pin is on two). The pink Rayleigh value is printed.
    tr_flat_wide = spectral_turn_table(:flat, sp_sigma, (2.0^-14, 0.5); turns=sp_N, seed=sp_seed, rng_id=sp_id, amplitudes=:rayleigh)
    t_two = @test_logs (:warn, r"only 2 bin") match_mode = :any spectral_turn_table(
        :flat, sp_sigma, ((1000 - 0.5) / sp_N, (1001 + 0.5) / sp_N); turns=sp_N, seed=sp_seed, rng_id=sp_id)
    @testset let kurt_rayleigh_flat_wide = sp_kurt(sp_data(tr_flat_wide)), kurt_fixed_flat_wide = sp_kurt(sp_data(t_flat_wide)),
                 kurt_rayleigh_pink_wide_printed = sp_kurt(sp_data(rayleigh["pink"])), kurt_fixed_two_bins = sp_kurt(sp_data(t_two))
        println("spectral kurtosis: rayleigh flat wide ", kurt_rayleigh_flat_wide, "  fixed flat wide ", kurt_fixed_flat_wide,
                "  rayleigh pink wide (printed, not pinned) ", kurt_rayleigh_pink_wide_printed,
                "  fixed two bins ", kurt_fixed_two_bins)
        @test abs(kurt_rayleigh_flat_wide) <= 0.15
        @test abs(kurt_fixed_flat_wide) <= 0.15
        @test length(sp_bins((1000 - 0.5) / sp_N, (1001 + 0.5) / sp_N, sp_N)) == 2
        @test kurt_fixed_two_bins < -0.5
        @test abs(kurt_fixed_two_bins + 0.75) <= 1.0e-6
    end

    # Two identical syntheses are independent sources, despite their
    # equal content. Reusing one object across expressions shares it.
    @test t_pink == t_again && t_pink !== t_again
    @test length(knob_dependencies(t_pink + t_again; turn_sources=true).sources) == 2
    @test length(knob_dependencies(t_pink + t_pink; turn_sources=true).sources) == 1

    # (i) Check 5, the refusals of D6 by message, each carrying its numbers, on
    # the factory; the few-bins warning with its count and band (32 bins is
    # silent, 31 warns); `rng_id = 0` refused on the factory by name.
    sp_ok(; kw...) = spectral_turn_table(:flat, sp_sigma, (0.1, 0.5); turns=64, seed=1, rng_id=1, kw...)
    refusals = [
        ("turns < 2", () -> spectral_turn_table(:flat, sp_sigma, (0.1, 0.2); turns=1, seed=1, rng_id=1), ["turns", "got 1"]),
        ("turns not an integer", () -> spectral_turn_table(:flat, sp_sigma, (0.1, 0.5); turns=64.0, seed=1, rng_id=1), ["turns", "64.0"]),
        ("no bin", () -> spectral_turn_table(:flat, sp_sigma, (1.0e-3, 2.0e-3); turns=64, seed=1, rng_id=1), ["0.001", "0.002", "64", "0.015625"]),
        ("lb < 0", () -> spectral_turn_table(:flat, sp_sigma, (-0.1, 0.2); turns=64, seed=1, rng_id=1), ["lower edge", "-0.1"]),
        ("lb = ub", () -> spectral_turn_table(:flat, sp_sigma, (0.2, 0.2); turns=64, seed=1, rng_id=1), ["lb = 0.2", "ub = 0.2"]),
        ("lb > ub", () -> spectral_turn_table(:flat, sp_sigma, (0.3, 0.2); turns=64, seed=1, rng_id=1), ["lb = 0.3", "ub = 0.2"]),
        ("ub > 1/2", () -> spectral_turn_table(:flat, sp_sigma, (0.1, 0.6); turns=64, seed=1, rng_id=1), ["Nyquist", "ub = 0.6"]),
        ("band shape", () -> spectral_turn_table(:flat, sp_sigma, (0.1,); turns=64, seed=1, rng_id=1), ["band", "(0.1,)"]),
        ("S < 0", () -> spectral_turn_table("neg" => f -> -1.0, sp_sigma, (0.1, 0.5); turns=64, seed=1, rng_id=1), ["bin k = 7", "0.109375", "-1.0"]),
        ("S NaN", () -> spectral_turn_table("nan" => f -> NaN, sp_sigma, (0.1, 0.5); turns=64, seed=1, rng_id=1), ["bin k = 7", "NaN"]),
        ("S Inf", () -> spectral_turn_table("inf" => f -> Inf, sp_sigma, (0.1, 0.5); turns=64, seed=1, rng_id=1), ["bin k = 7", "Inf"]),
        ("S NaN in hertz", () -> spectral_turn_table("nan" => f -> NaN, sp_sigma, (0.1 * 78.2e3, 0.5 * 78.2e3); turns=64, seed=1, rng_id=1, f_rev=78.2e3), ["bin k = 7", "Hz"]),
        ("S vanishes", () -> spectral_turn_table("zero" => f -> 0.0, sp_sigma, (0.1, 0.5); turns=64, seed=1, rng_id=1), ["vanishes", "0.1..0.5"]),
        ("sigma < 0", () -> spectral_turn_table(:flat, -sp_sigma, (0.1, 0.5); turns=64, seed=1, rng_id=1), ["sigma", "non-negative", "-1.0e-5"]),
        ("sigma NaN", () -> spectral_turn_table(:flat, NaN, (0.1, 0.5); turns=64, seed=1, rng_id=1), ["sigma", "finite", "NaN"]),
        ("sigma Inf", () -> spectral_turn_table(:flat, Inf, (0.1, 0.5); turns=64, seed=1, rng_id=1), ["sigma", "finite", "Inf"]),
        ("empty label", () -> spectral_turn_table("" => f -> 1.0, sp_sigma, (0.1, 0.5); turns=64, seed=1, rng_id=1), ["label"]),
        ("blank label", () -> spectral_turn_table("  " => f -> 1.0, sp_sigma, (0.1, 0.5); turns=64, seed=1, rng_id=1), ["label"]),
        ("unknown preset", () -> spectral_turn_table(:brown, sp_sigma, (0.1, 0.5); turns=64, seed=1, rng_id=1), [":brown", Octopus._spectral_preset_names()]),
        ("spectrum type", () -> spectral_turn_table(1.0, sp_sigma, (0.1, 0.5); turns=64, seed=1, rng_id=1), ["spectrum", "1.0", Octopus._spectral_preset_names()]),
        ("amplitudes", () -> sp_ok(amplitudes=:gaussian), [":gaussian", ":fixed", ":rayleigh"]),
        ("amplitudes not a symbol", () -> sp_ok(amplitudes="fixed"), ["\"fixed\"", ":fixed", ":rayleigh"]),
        ("T not a float", () -> sp_ok(T=Int), ["AbstractFloat", "Int64"]),
        ("T not a type", () -> sp_ok(T=1.0), ["AbstractFloat", "1.0"]),
        ("seed < 0", () -> spectral_turn_table(:flat, sp_sigma, (0.1, 0.5); turns=64, seed=-1, rng_id=1), ["seed", "-1"]),
        ("seed not an integer", () -> spectral_turn_table(:flat, sp_sigma, (0.1, 0.5); turns=64, seed=1.5, rng_id=1), ["seed", "1.5"]),
        ("rng_id < 0", () -> spectral_turn_table(:flat, sp_sigma, (0.1, 0.5); turns=64, seed=1, rng_id=-1), ["rng_id", "-1"]),
        ("rng_id = 0", () -> spectral_turn_table(:flat, sp_sigma, (0.1, 0.5); turns=64, seed=1, rng_id=0), ["rng_id", "positive", "got 0"]),
        ("f_rev = 0", () -> sp_ok(f_rev=0.0), ["f_rev", "positive", "0.0"]),
        ("f_rev < 0", () -> sp_ok(f_rev=-1.0), ["f_rev", "-1.0"]),
        ("f_rev NaN", () -> sp_ok(f_rev=NaN), ["f_rev", "NaN"]),
        ("retired slot", () -> sp_ok(slot=0), ["slot", "lane"]),
        ("lane < 0", () -> sp_ok(lane=-1), ["lane", "integer", "-1"]),
        ("lane not an integer", () -> sp_ok(lane=1.0), ["lane", "1.0"]),
        ("S not callable", () -> spectral_turn_table("const" => 1.0, sp_sigma, (0.1, 0.5); turns=64, seed=1, rng_id=1), ["callable", "1.0"]),
        ("S of two arguments", () -> spectral_turn_table("pair" => (f, g) -> 1.0, sp_sigma, (0.1, 0.5); turns=64, seed=1, rng_id=1), ["callable"]),
    ]
    for (label, f, needles) in refusals
        logs, err = Test.collect_test_logs(() -> sp_err(f))
        @test isempty(logs)
        msg = sp_msg(err)
        @testset let refusal = label, message = msg
            @test err isa ArgumentError
            @test startswith(msg, "spectral_turn_table: ")
            for needle in needles
                @test occursin(needle, msg)
            end
        end
    end
    @test_logs (:warn, r"only 10 bin") match_mode = :any spectral_turn_table(:flat, sp_sigma, (0.1, 0.11); turns=1024, seed=1, rng_id=1)
    logs_few, t_few = Test.collect_test_logs(() -> spectral_turn_table(:flat, sp_sigma, (0.1, 0.11); turns=1024, seed=1, rng_id=1))
    @test length(logs_few) == 1 && length(sp_data(t_few)) == 1024
    if length(logs_few) == 1
        kw_few = Dict(logs_few[1].kwargs)
        @test kw_few[:bins] == 10 && kw_few[:band] == (0.1, 0.11) && kw_few[:turns] == 1024
        @test occursin("0.1..0.11", logs_few[1].message) && occursin("1024 turns", logs_few[1].message)
        @test !haskey(kw_few, :maxlog) && !haskey(kw_few, :_id)
    end
    # Review F2 (2026-10-16): the warning carried `maxlog = 1` under an id
    # keyed on (K, N, lb, ub), so a second few-bin rule of another sigma or
    # spectrum later in the process warned nothing (the TestLogger honours
    # maxlog per id as the ConsoleLogger does; one logger spans the sequence
    # below). Now every construction warns -- three of one band and different
    # sigma or spectrum -- and the compile-time resolution of a rule warns
    # nothing, the rule having warned when it was built.
    active_id = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)
    logs_f2, _ = Test.collect_test_logs() do
        SpectralNoise(sp_sigma, (0.1, 0.11), :flat; turns=1024, rng_id=active_id)
        SpectralNoise(2 * sp_sigma, (0.1, 0.11), :pink; turns=1024, rng_id=active_id)
        spectral_turn_table(:flat, 3 * sp_sigma, (0.1, 0.11); turns=1024, seed=1, rng_id=1)
    end
    @testset let few_bin_constructions = 3, warnings = length(logs_f2)
        @test warnings == 3
        @test all(l -> l.level == Base.CoreLogging.Warn && occursin("only 10 bin", l.message), logs_f2)
        @test [l.message[1:findfirst(':', l.message)] for l in logs_f2] == ["SpectralNoise:", "SpectralNoise:", "spectral_turn_table:"]
    end
    logs_f2b, _ = Test.collect_test_logs() do
        rr_f2 = SpectralNoise(sp_sigma, (0.1, 0.11), :flat; turns=1024, rng_id=active_id)
        Octopus._turn_field!(Octopus._TurnRow(), rr_f2)
        Octopus._turn_field!(Octopus._TurnRow(), rr_f2)
    end
    @testset let construction_then_two_compiles = true, warnings = length(logs_f2b)
        @test warnings == 1
    end
    @test_logs spectral_turn_table(:flat, sp_sigma, (1 / 64, 0.5); turns=64, seed=1, rng_id=1)
    @test_logs (:warn, r"only 31 bin") match_mode = :any spectral_turn_table(:flat, sp_sigma, (2 / 64, 0.5); turns=64, seed=1, rng_id=1)
    @test_logs (:warn, r"only 2 bin") match_mode = :any spectral_turn_table(:pink, sp_sigma, (1 / 1024, 2 / 1024); turns=1024, seed=1, rng_id=1)
    # the DC bin is never evaluated: `:pink` over a band starting at the first bin diverges at zero and is accepted
    @test length(sp_data(spectral_turn_table(:pink, sp_sigma, (1 / 1024, 0.5); turns=1024, seed=1, rng_id=1))) == 1024

    # (j) `SpectralNoise`, the spec-level rule (owner decision 2026-10-16): the
    # same refusals by name at CONSTRUCTION (prefixed `SpectralNoise:`), the
    # same few-bins warning, no stream claimed by a rejected source.
    # The source preserves the label, shape, turns, amplitudes and f_rev.
    sp_refused_id = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)   # handed to every refused rule below; must stay unheld
    rule_refusals = [
        ("turns < 2", () -> SpectralNoise(sp_sigma, (0.1, 0.5), :flat; rng_id=1, turns=1), ["turns", "got 1"]),
        ("no bin", () -> SpectralNoise(sp_sigma, (1.0e-3, 2.0e-3), :flat; rng_id=sp_refused_id, turns=64), ["0.001", "0.002", "64", "0.015625"]),
        ("lb > ub", () -> SpectralNoise(sp_sigma, (0.3, 0.2), :flat; rng_id=sp_refused_id, turns=64), ["lb = 0.3", "ub = 0.2"]),
        ("ub > 1/2", () -> SpectralNoise(sp_sigma, (0.1, 0.6), :flat; rng_id=sp_refused_id, turns=64), ["Nyquist", "ub = 0.6"]),
        ("S < 0", () -> SpectralNoise(sp_sigma, (0.1, 0.5), "neg" => f -> -1.0; rng_id=sp_refused_id, turns=64), ["bin k = 7", "-1.0"]),
        ("S vanishes", () -> SpectralNoise(sp_sigma, (0.1, 0.5), "zero" => f -> 0.0; rng_id=sp_refused_id, turns=64), ["vanishes"]),
        ("sigma < 0", () -> SpectralNoise(-sp_sigma, (0.1, 0.5), :flat; rng_id=sp_refused_id, turns=64), ["sigma", "non-negative"]),
        ("sigma NaN", () -> SpectralNoise(NaN, (0.1, 0.5), :flat; rng_id=sp_refused_id, turns=64), ["sigma", "finite"]),
        ("empty label", () -> SpectralNoise(sp_sigma, (0.1, 0.5), "" => f -> 1.0; rng_id=sp_refused_id, turns=64), ["label"]),
        ("unknown preset", () -> SpectralNoise(sp_sigma, (0.1, 0.5), :brown; rng_id=sp_refused_id, turns=64), [":brown", Octopus._spectral_preset_names()]),
        ("amplitudes", () -> SpectralNoise(sp_sigma, (0.1, 0.5), :flat; rng_id=sp_refused_id, turns=64, amplitudes=:gaussian), [":gaussian", ":fixed", ":rayleigh"]),
        ("f_rev = 0", () -> SpectralNoise(sp_sigma, (0.1, 0.5), :flat; rng_id=sp_refused_id, turns=64, f_rev=0.0), ["f_rev", "0.0"]),
    ]
    for (label, f, needles) in rule_refusals
        logs, err = Test.collect_test_logs(() -> sp_err(f))
        @test isempty(logs)
        msg = sp_msg(err)
        @testset let refusal = label, message = msg
            @test err isa ArgumentError
            @test startswith(msg, "SpectralNoise: ")
            for needle in needles
                @test occursin(needle, msg)
            end
        end
    end
    @test !Octopus._rng_id_held(sp_refused_id)                         # no refused rule claimed a stream
    err_id = sp_err(() -> SpectralNoise(sp_sigma, (1 / 64, 0.5), :flat; rng_id=-1, turns=64))
    @test err_id isa ArgumentError && occursin("rng_id", sp_msg(err_id)) && occursin("-1", sp_msg(err_id))
    @test_throws UndefKeywordError SpectralNoise(sp_sigma, (1 / 64, 0.5), :flat; rng_id=1)   # turns is mandatory
    @test_logs (:warn, r"only 10 bin") match_mode = :any SpectralNoise(sp_sigma, (0.1, 0.11), :flat; rng_id=active_id, turns=1024)
    @test_throws ArgumentError SpectralNoise(sp_sigma, (1 / 64, 0.5), :flat; turns=64)
    @test_throws ArgumentError SpectralNoise(sp_sigma, (1 / 64, 0.5), :flat; rng_id=0, turns=64)
    r_explicit = SpectralNoise(sp_sigma, (1/64, 0.5), :pink; rng_id=sp_refused_id,
                               turns=64, amplitudes=:rayleigh)
    @test r_explicit isa TurnValue && r_explicit.source isa Octopus.AbstractTurnSource
    s = r_explicit.source
    @test Octopus._rng_id_held(s.rng_id) && Octopus.next_rng_id!() != s.rng_id
    @test (s.sigma, s.band, s.label, s.turns, s.amplitudes, s.f_rev, s.lane) ==
          (sp_sigma, (1 / 64, 0.5), "pink", 64, :rayleigh, nothing, 1)
    @test s.S(0.25) == 4.0
    r_hz = SpectralNoise(sp_sigma, (100.0, 39100.0), :pink; rng_id=1, turns=sp_N, f_rev=78.2e3)
    @test (r_hz.source.f_rev, r_hz.source.band) == (78.2e3, (100.0, 39100.0))
    @test r_hz.source.bins == first(sp_bins(100/78.2e3, 39100/78.2e3, sp_N)):last(sp_bins(100/78.2e3, 39100/78.2e3, sp_N))
    r_custom = SpectralNoise(sp_sigma, (1/64, 0.5), "measured LLRF" => f -> 1 + f; rng_id=1, turns=64)
    @test r_custom.source.label == "measured LLRF" && r_custom.source.S(1.0) == 2.0
    for source in (r_explicit, r_hz, r_custom)
        s = source.source
        offline = spectral_turn_table(s.label => s.S, s.sigma, s.band; turns=s.turns, seed=123,
                                      rng_id=s.rng_id, lane=s.lane, amplitudes=s.amplitudes, f_rev=s.f_rev)
        row = Octopus._TurnRow(; seed=123)
        col = Octopus._turn_field!(row, source)
        Octopus._turn_field!(row, delay(source, 1))
        @test first(row.tables) === last(row.tables)
        @test first(row.tables).digest == offline.source.digest
        @test Octopus._source_receipt(row, 1).kind === :spectral
        @test Octopus._source_receipt(row, 1).sha256 == offline.source.digest
        @test Octopus._source_receipt(row, 1).seed === UInt64(123)
        @test Octopus._source_receipt(row, 2).delay == 1
        @test Octopus._turn_nominal(source) === 0.0
        for t in (0, 1, 17, s.turns - 1)
            Octopus._fill_turn_row!(row, t)
            @test Octopus._turn_read(col) === turn_value(offline, t)
        end
        @test turn_value(source, 2; seed=123, method=:splitmix) === turn_value(offline, 2)
        @test_throws ArgumentError Octopus._check_turn_window(row, 1, s.turns)
        @test_throws ArgumentError Octopus._fill_turn_row!(row, s.turns)
    end
end

@testset "Turn modulation: white and pink spectra" begin
    # 2026-10-12, turn-by-turn modulation stage 2, test 9 of
    # docs/design/turn_modulation.md section 8: the reduced-size twin of
    # validation/turn_modulation_spectra.jl (16384 turns against the script's
    # 65536; the same rules, seed, bands and estimator, the script's slope
    # tolerances and this size's own pink rms bound, stated at the test;
    # measured there white +0.957, pink -0.039, pink rms 0.8799 at this size
    # under the original component band) through the turn plan's row.
    sp_turns = 16384
    sp_seed = UInt64(42)
    sp_cavity(; kw...) = ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), kw...)
    function sp_compiled(source)
        row = Octopus._TurnRow(; seed=sp_seed, method=:philox)
        return row, Octopus._turn_field!(row, source)
    end
    function sp_offset((row, col), n)
        Octopus._fill_turn_row!(row, n)
        return Octopus._turn_read(col)
    end
    sp_sequence(source) = (w = sp_compiled(source); [sp_offset(w, t) for t in 0:sp_turns-1])
    # Power per octave band of the periodogram (bins 2^i .. 2^(i+1) - 1 of the
    # mean-subtracted sequence), normalised to the top octave, as the script.
    function sp_octave_power(seq)
        mu = sum(seq) / length(seq)
        P = abs2.(Octopus.FFTW.rfft(seq .- mu))
        bands = Float64[]
        lo = 2
        while 2lo <= length(P)
            push!(bands, sum(@view P[lo:2lo-1]))
            lo *= 2
        end
        return bands ./ bands[end]
    end
    # Least-squares slope of log2(power) per octave over the trusted bands
    # (the two lowest, 2 and 4 bins, are excluded as in the note).
    function sp_slope(bands)
        y = log2.(bands[3:end])
        x = collect(Float64, 0:length(y)-1)
        xm, ym = sum(x) / length(x), sum(y) / length(y)
        return sum((x .- xm) .* (y .- ym)) / sum(abs2, x .- xm)
    end
    sp_rms(seq) = sqrt(sum(abs2, seq) / length(seq))

    # (a) The spectra twin: white doubles per octave, pink is flat per octave,
    # the pink rms is sigma within the script's bound, and the pink offset on
    # one turn computed alone equals the sequence's entry (statelessness).
    white = WhiteNoise(1.0; rng_id=7)
    pink = PinkNoise(1.0; rng_id=7, octaves=16)
    seq_white = sp_sequence(white)
    seq_pink = sp_sequence(pink)
    pw = sp_octave_power(seq_white)
    pp = sp_octave_power(seq_pink)
    @test length(pw) == 12 && length(pp) == 12
    @test abs(sp_slope(pw) - 1.0) <= 0.15
    @test abs(sp_slope(pp)) <= 0.20
    # The pink rms bound is a QUANTILE bound on a PINNED deterministic sequence
    # (seed 42, rng_id 7, slot 1: 0.8799 at this size, which only a re-keying
    # can move, and the keying is pinned bitwise in (b)), not a tolerance. The
    # expectation of rms^2 is exactly 1 at any length, but its scatter at
    # 16384 turns is wide and skewed: Var[rms^2] = (2/(K^2 N)) sum_k min(2^k, N)
    # (2K - 1 - 2k) = 0.0860 (std 0.293; half of it, the one sigma of the rms,
    # 14.7 %; Monte Carlo 13.3 % over 8192 streams, the rms distribution being
    # skewed so half the sd of rms^2 overstates it), with a heavy upper tail
    # from the slow generators. The `min` is because generators 14 and 15 hold
    # for the whole run here: the form with 2^k alone is valid while 2^(K-1)
    # <= N, gives 0.0937 (15.3 %) at this size, and "13.8 %" -- the value of
    # neither -- stood in this comment, the script's header and the README
    # until 2026-10-22 (audit F-209/U40-8). The script's [0.8, 1.25] at 65536
    # turns (one sigma 7.6 %, where every 2^k < N)
    # misses 5.9 % of streams at THIS size (120 of 2048, binomial SE 0.5 %), so
    # a re-keying would have gone red 1 time in 17 for no defect (2026-10-13
    # neighbour audit, U7-4). [0.75, 1.6] lies below the measured 0.1 %
    # quantile of the rms (0.779) and above its 99.5 % quantile (1.538): 7 of
    # 2048 streams outside (0.34 %, binomial SE 0.13 %), all above. The sample
    # std about the run's MEAN is not judged here; its expectation at this
    # size is E[s^2] = (N/(N-1)) (1 - (1/K) sum_k min(2^k, N)/N) = 0.8126 (std
    # 0.9014; the script's corrected formula, U7-3).
    @test 0.75 <= sp_rms(seq_pink) <= 1.6
    @test abs(sp_rms(seq_white) - 1.0) <= 0.05
    check_turn = min(40000, sp_turns - 1)
    @test sp_offset(sp_compiled(pink), check_turn) == seq_pink[check_turn + 1]

    # (b) The keying, by the documented formula: generator k of slot s is the
    # counter-RNG normal keyed on turn >> k with component
    # _RULE_COMPONENT_BASE + s + _PINK_COMPONENT_STRIDE (k + 1), the sum over
    # sqrt(K); the same summation order gives bitwise equality.
    function sp_formula(turn, slot; K=16, sigma=1.0, rng_id=7)
        acc = 0.0
        for k in 0:K-1
            acc += Octopus.octopus_normal(sp_seed, Octopus.RNG_PHILOX, turn >> k, UInt64(rng_id), 0,
                                          Octopus._RULE_COMPONENT_BASE + slot +
                                          Octopus._PINK_COMPONENT_STRIDE * (k + 1), Float64)
        end
        return sigma * acc / sqrt(Float64(K))
    end
    @test seq_pink[1] == sp_formula(0, 1)
    @test seq_pink[check_turn + 1] == sp_formula(check_turn, 1)
    @test sp_offset(sp_compiled(PinkNoise(0.3; rng_id=7, octaves=5)), 1000) ==
          0.3 * (sum(Octopus.octopus_normal(sp_seed, Octopus.RNG_PHILOX, 1000 >> k, UInt64(7), 0,
                                            Octopus._RULE_COMPONENT_BASE + 1 +
                                            Octopus._PINK_COMPONENT_STRIDE * (k + 1), Float64) for k in 0:4) / sqrt(5.0))
    # Generator k holds its draw for 2^k turns: with one octave the rule IS a
    # white sequence on component _RULE_COMPONENT_BASE + 1 + _PINK_COMPONENT_STRIDE,
    # and with two the second generator is
    # constant across each pair of turns.
    one = sp_compiled(PinkNoise(1.0; rng_id=7, octaves=1))
    @test all(sp_offset(one, t) == Octopus.octopus_normal(sp_seed, Octopus.RNG_PHILOX, t, UInt64(7), 0,
                                                              Octopus._RULE_COMPONENT_BASE + 1 + Octopus._PINK_COMPONENT_STRIDE, Float64)
              for t in 0:7)
    two = sp_compiled(PinkNoise(1.0; rng_id=7, octaves=2))
    slow(t) = sqrt(2.0) * sp_offset(two, t) - Octopus.octopus_normal(sp_seed, Octopus.RNG_PHILOX, t, UInt64(7), 0,
                                                              Octopus._RULE_COMPONENT_BASE + 1 + Octopus._PINK_COMPONENT_STRIDE, Float64)
    @test isapprox(slow(4), slow(5); atol=1.0e-12) && isapprox(slow(6), slow(7); atol=1.0e-12) &&
          !isapprox(slow(5), slow(6); atol=1.0e-12)

    # (c) All guards see explicit ids. A rejected octave can never hide
    # behind the separate missing-id refusal.
    for octaves in (0, 63, 1.5, true, -1)
        err = try PinkNoise(1.0; rng_id=7, octaves); "" catch e; sprint(showerror, e) end
        @test occursin("PinkNoise", err) && occursin("octaves", err)
    end
    @test PinkNoise(1.0; rng_id=7, octaves=1).source.octaves == 1
    @test PinkNoise(1.0; rng_id=7, octaves=62).source.octaves == 62
    @test PinkNoise(1.0; rng_id=7).source.octaves == 16
    @test PinkNoise(1.0f0; rng_id=7).source.sigma === 1.0
    @test sp_offset(sp_compiled(PinkNoise(0.0; rng_id=7)), 12) == 0.0

    # (d) A white and a pink source use disjoint components at lanes 1 and 2.
    mixed = Octopus._TurnRow(; seed=sp_seed, method=:philox)
    a = Octopus._turn_field!(mixed, white)
    b = Octopus._turn_field!(mixed, PinkNoise(1.0; rng_id=7, lane=2))
    Octopus._fill_turn_row!(mixed, 0)
    @test Octopus._turn_read(a) != Octopus._turn_read(b)
    @test Octopus._turn_read(a) == Octopus.octopus_normal(sp_seed, Octopus.RNG_PHILOX, 0, UInt64(7), 0,
                                                        Octopus._RULE_COMPONENT_BASE + 1, Float64)
    @test Octopus._turn_read(b) == sp_formula(0, 2)

    # (e) Chunking invariance through execute!: one call of six turns equals
    # six calls of one turn bitwise on a small beam, and the noise acted.
    n = 50
    sp_zrep() = Phase6DRep(collect(range(-1.0e-3, 1.0e-3; length=n)), zeros(n),
                           collect(range(0.5e-3, -0.5e-3; length=n)), zeros(n), zeros(n), zeros(n))
    sp_same(a, b) = all(all(getfield(a, f) .=== getfield(b, f)) for f in (:x, :px, :y, :py, :z, :pz))
    pink_spec = sp_cavity(phase=(PinkNoise(1.0e-2; rng_id=7),))
    set_global_rng!(seed=0x5eed, method=:philox)
    one_call = sp_zrep()
    execute!(TrackingTask((pink_spec,)), one_call; turns=6)
    set_global_rng!(seed=0x5eed, method=:philox)
    six_calls = sp_zrep()
    t6 = TrackingTask((pink_spec,))
    for _ in 1:6
        execute!(t6, six_calls; turns=1)
    end
    @test t6.next_turn[] == 6
    @test sp_same(one_call, six_calls)
    set_global_rng!(seed=0x5eed, method=:philox)
    quiet = sp_zrep()
    execute!(TrackingTask((sp_cavity(),)), quiet; turns=6)
    @test !sp_same(one_call, quiet)

    # (f) Warm row fill never allocates, including turns outside the small
    # integer cache, and its receipt states the actual keys.
    wp = sp_compiled(pink)
    alloc_realize(w, n) = least_allocated(() -> Octopus._fill_turn_row!(first(w), n))
    alloc_realize(wp, 600)
    @test alloc_realize(wp, 601) == 0
    prov = Octopus._source_receipt(first(wp), 1)
    @test prov.kind === :pink && prov.rng_id == 7 && prov.lanes == (1,)
    @test prov.sigma === 1.0 && prov.octaves == 16 && prov.seed == sp_seed

    # (g) One relative factor scales both planes bitwise.
    p = PinkNoise(1.0e-3; lane=2, rng_id=9)
    x, y = 2e-3, -1e-3
    rx, ry = x * (1 + p), y * (1 + p)
    d = sp_formula(3, 2; sigma=1.0e-3, rng_id=9)
    @test !iszero(d)
    @test turn_value(rx, 3; seed=sp_seed, method=:philox) === x * (1 + d)
    @test turn_value(ry, 3; seed=sp_seed, method=:philox) === y * (1 + d)
    @test x * (1 + d) != x + d
end

@testset "Turn noise identities, counter cells, schemas and nominal delay" begin
    O = Octopus
    shapes = ((WhiteNoise, (1.0,), (;)),
              (PinkNoise, (1.0,), (;octaves=3)),
              (RandomWalk, (1.0,), (;initial=2.)),
              (OrnsteinUhlenbeck, (1.0,3.), (;initial=2.)),
              (CorrelatedNoise, ([1.0 0.1; 0.1 1.0],), (;lanes=(5,6))),
              (SpectralNoise, (1.0, (0.01,0.5), :pink), (;turns=128)))
    @test Set(O._turn_constructor(T) for T in O._concrete_octopus_subtypes(O._TurnNoise)) ==
          Set(first.(shapes))
    @test allunique(O._turn_source_kinds())
    for (ctor, args, opts) in shapes
        @test nameof(ctor) in O._TURN_CONSTRUCTOR_NAMES
        schema = turn_source_option_schema(ctor)
        @test Set(keys(schema)) == Set(k for m in methods(ctor) for k in Base.kwarg_decl(m))
        @test all(meta -> meta.consumer === :turn_values, schema)
        @test_throws ArgumentError ctor(args...; opts...)
        for rng_id in (0,-1,true,1.5,nothing,big(2)^64)
            err = try ctor(args...; opts...,rng_id); "" catch e; sprint(showerror,e) end
            @test occursin("rng_id",err) && occursin("positive",err)
        end
        id = O._unheld_rng_id(O.next_rng_id!() + 1_000_000)
        @test_throws ArgumentError ctor(args...; opts..., rng_id=id, name=" ")
        for lane in (0,-1,true,1.5,nothing,O._TURN_LANE_MAX+1,typemax(UInt64))
            lanes = ctor === CorrelatedNoise ? (;lanes=(1,lane)) : (;lane)
            err = try ctor(args...; opts..., lanes..., rng_id=id); "" catch e; sprint(showerror,e) end
            @test occursin("lane",err)
        end
        @test !O._rng_id_held(id)
        source = ctor(args...; opts...,rng_id=id,name="signal")
        other = ctor(args...; opts...,rng_id=id,name="signal")
        @test source == other && source !== other
        @test deepcopy(source) === source
        @test O._rng_id_held(id)
        @test occursin(string(nameof(ctor)), string(source))
        @test occursin("signal",string(source))
        @test delay(source,0) === source
        if O._is_turn_generator(source.source)
            @test O._turn_nominal(source) === 0.0
            @test_throws "signal" turn_value(delay(source,4), 3)
            @test_throws "signal" turn_value(delay(delay(source,1),3), 47)
        else
            @test turn_value(delay(source,4), 3) === (ctor === CorrelatedNoise ? (0.0,0.0) : 0.0)
            @test turn_value(delay(source,4), 47) === turn_value(source,43)
            @test turn_value(delay(delay(source,1),3), 47) === turn_value(source,43)
        end
        @test_throws ArgumentError delay(source,-1)
        @test_throws ArgumentError delay(source,true)
        @test_throws ArgumentError delay(delay(source,typemax(Int)),1)
        row = O._TurnRow()
        v,w = ctor === CorrelatedNoise ? (source[1],source[2]) : (source,source)
        O._turn_field!(row, v + 2w)
        O._turn_field!(row, delay(v,2) + delay(w,2))
        @test length(row.sources) == 2
        @test O._source_receipt(row, 1).nominal == O._source_receipt(row, 2).nominal
        @test O._source_receipt(row, 1).kind in O._turn_source_kinds()
        @test O._turn_source_kind(typeof(row.sources[2])) == O._source_receipt(row, 1).kind
        @test O._source_receipt(row, 1).rng_id === id
        @test O._source_receipt(row, 2).delay == 2
    end
    @test Set(keys(turn_source_option_schema(spectral_turn_table))) ==
          setdiff(Set(Base.kwarg_decl(only(methods(spectral_turn_table)))), Set([:slot]))
    @test turn_source_option_schema(spectral_turn_table).lane.default == 0
    @test turn_source_option_schema(PinkNoise).octaves.default == PinkNoise(1;rng_id=7).source.octaves
    @test turn_source_option_schema(WhiteNoise).lane.default == WhiteNoise(1;rng_id=7).source.lane
    @test Set(keys(turn_source_option_schema(turn_value))) == Set(Base.kwarg_decl(only(methods(turn_value))))
    @test turn_source_option_schema(turn_value).seed.default === global_rng_seed()
    @test turn_source_option_schema(turn_value).method.default === global_rng_method()
    @test_throws ArgumentError Octopus.TurnTable([1.,2.];name="old")
    for ctor in (WhiteNoise, PinkNoise), sigma in (-1.,Inf,NaN,true,"bad")
        @test_throws ArgumentError ctor(sigma;rng_id=7)
    end
    for ctor in (WhiteNoise, PinkNoise)
        v = ctor(1.;rng_id=7,lane=O._TURN_LANE_MAX)
        @test isfinite(turn_value(v,0))
    end
    @test_logs @test_throws ArgumentError spectral_turn_table(:flat,1.,(0.1,0.11);turns=1024,seed=1,rng_id=0)
    @test_logs @test_throws ArgumentError SpectralNoise(1.,(0.1,0.11),:flat;turns=1024,rng_id=0)
    @test_throws ArgumentError turn_value(TURN,0; seed=-1)
    @test_throws ArgumentError turn_value(TURN,0; method=0xff)
    @test_throws ArgumentError turn_value(TURN,0; method=:invalid)
    @test_throws ArgumentError turn_value(TURN,0; method=1)
    @test_throws ArgumentError turn_value(TURN,0; seed=true)
    @test_throws ArgumentError turn_value(TURN,0; seed=big(2)^64)
    @test_throws ArgumentError knob_expression("WhiteNoise(1.0; rng_id=71)")
    @test turn_value(delay(TURN,3),2) === 0.0 && turn_value(delay(TURN,3),4) === 1.0
    t = TurnValue(Float32[0.25,0.5];name="t",nominal=1)
    @test turn_value(delay(t,2),1) === 1.0
    @test turn_value(delay(t,2),3) === 0.5
    @test_throws ArgumentError turn_value(delay(t,2),4)
    row = O._TurnRow()
    O._turn_field!(row, delay(t,2))
    @test isnothing(O._check_turn_window(row,0,4))
    @test_throws ArgumentError O._check_turn_window(row,3,2)
    @test_throws ArgumentError O._check_turn_window(row,typemax(Int),2)

    # Independent scalar oracle, using literal lane offsets to pin the
    # historical key layout rather than recomputing with its helpers.
    for method in (:philox, :splitmix), n in (0,1,2,127,8193), lane in (1,2,65)
        seed, id, sigma = UInt64(23), UInt64(71), 0.123
        w = WhiteNoise(sigma; rng_id=id,lane)
        p = PinkNoise(sigma; rng_id=id,lane,octaves=18)
        @test turn_value(w,n;seed,method) === sigma * octopus_normal(seed,method,n,id,0,1024+lane)
        z = 0.0
        for k in 0:17
            z += octopus_normal(seed,method,n >> k,id,0,1024+lane+64*(k+1))
        end
        @test turn_value(p,n;seed,method) === sigma * z / sqrt(18.)
    end

    # Under the reference seam the normals still have the production
    # Float64 bits on each tracking arm. Only the sum and scale widen.
    for T in (Float32,Float64)
        O._with_exact_reference(T) do
            exact = O._TurnRow(BigFloat; seed=42,method=:philox)
            p = O._turn_field!(exact,PinkNoise(1e-3;rng_id=7,octaves=5))
            O._fill_turn_row!(exact,601)
            z = sum(BigFloat(octopus_normal(42,:philox,601 >> k,7,0,1025+64*(k+1))) for k in 0:4)
            @test O._turn_read(p) == BigFloat(1e-3) * z / sqrt(BigFloat(5))
        end
    end
end

# Exercise both iterate methods, including a legitimate state of nothing.
struct _TurnIteratorProbe{F}
    step::F
end
Base.iterate(g::_TurnIteratorProbe, state...) = g.step(state...)

@testset "Turn generators advance by Julia iteration or keyed Gaussian increments" begin
    O = Octopus
    calls = Ref(0)
    function next_pair(state...)
        calls[] += 1
        return (isempty(state) ? (1, -2) : (2, -4)), nothing
    end
    probe = _TurnIteratorProbe(next_pair)
    for bad in (1, "text", :wrong, nothing, Channel{Int}(0), Iterators.Stateful(1:3))
        @test_throws "invalid" TurnValue(bad; name="invalid", nominal=0)
    end
    @test_throws "name" TurnValue(probe; nominal=0)
    @test_throws "nominal" TurnValue(probe; name="trial")
    for nominal in ((), true, Inf, (0, NaN))
        @test_throws "trial" TurnValue(probe; name="trial", nominal)
    end
    trial = TurnValue(probe; name="trial", nominal=(3, 5))
    @test deepcopy(trial) === trial
    @test trial !== TurnValue(probe; name="trial", nominal=(3,5))
    @test occursin("trial", string(trial[2]))
    @test O._turn_nominal(trial[1] + 2trial[2]) === 13.0
    @test_throws "trial" turn_value(trial, 0)
    @test_throws "trial" turn_value(delay(trial[2], 3) + TURN, 1)
    @test calls[] == 0
    row = O._TurnRow()
    O._turn_field!(row, trial[1] + trial[2])
    desc = O._source_receipt(row, 1)
    @test desc.kind === :generator && desc.nominal === (3.0, 5.0) && !desc.snapshotable
    @test isnothing(O._ra_tv_source(desc, "trial"))
    @test_throws "snapshot" O._ra_tv_source(merge(desc, (snapshotable=true,)), "trial")
    @test calls[] == 0
    outputs, state = O._generator_step(trial.source, row, 0, nothing)
    @test outputs === (1.0, -2.0) && state === nothing
    @test O._generator_step(trial.source, row, 1, Some(state)) === ((2.0,-4.0),nothing)
    @test calls[] == 2
    for (f, reason) in ((() -> nothing, "exhausted"), (() -> (1,), "iterate"),
                        (() -> error("broken"), "broken"), (() -> (true,0), "finite"),
                        (() -> (NaN,0), "finite"), (() -> ((1,2),0), "outputs"))
        src = TurnValue(_TurnIteratorProbe(f); name="invalid_step", nominal=0)
        message = try
            O._generator_step(src.source, row, 0, nothing)
            ""
        catch err
            @test err isa ArgumentError
            sprint(showerror, err)
        end
        @test all(word -> occursin(word, message), ("invalid_step", "turn 0", reason))
    end
    unstable = TurnValue(_TurnIteratorProbe(x -> (1, 1.0)); name="unstable", nominal=1)
    @test_throws "state type" O._generator_step(unstable.source, row, 1, Some(1))

    id = O._unheld_rng_id(O.next_rng_id!() + 1_000_000)
    for bad in (NaN, Inf, true, "bad", nothing, 1im)
        @test_throws "initial" RandomWalk(1; initial=bad, rng_id=id)
        @test_throws "initial" OrnsteinUhlenbeck(1, 2; initial=bad, rng_id=id)
        @test_throws "tau" OrnsteinUhlenbeck(1, bad; rng_id=id)
    end
    for bad in (0, -1, -Inf, big"1e-500")
        @test_throws "tau" OrnsteinUhlenbeck(; sigma=1, tau=bad, rng_id=id)
    end
    for bad in (-1, Inf, NaN, true, "bad")
        @test_throws "sigma" RandomWalk(bad; rng_id=id)
        @test_throws "sigma" OrnsteinUhlenbeck(bad, 2; rng_id=id)
    end
    @test !O._rng_id_held(id)
    for ctor in (RandomWalk, OrnsteinUhlenbeck)
        schema = turn_source_option_schema(ctor)
        args = ctor === RandomWalk ? (1.,) : (1., 2.)
        src = ctor(args...; rng_id=id).source
        @test schema.lane.default == src.lane && schema.name.default == src.name
        @test schema.initial.default == src.initial
        @test schema.sigma.default === nothing
        @test O._turn_overlap(src, WhiteNoise(1.; rng_id=id).source, 0, 1) !== nothing
        @test O._turn_overlap(src, WhiteNoise(1.; rng_id=id, lane=2).source, 0, 1) === nothing
    end

    reset_knobs!()
    try
        walk = @knob tv_gen.walk = RandomWalk(; sigma=0.25, rng_id=id, name="trial walk")
        @test_throws "trial walk" turn_value(walk.path, 0)
        @test_throws "trial walk" knob_value(walk)
        @test occursin("RandomWalk", sprint(io -> knob_report(io=io)))
        @test @knob_expr(OrnsteinUhlenbeck(0.5, 4; rng_id=$id)) ==
              OrnsteinUhlenbeck(; sigma=0.5, tau=4, rng_id=id)
        src = OrnsteinUhlenbeck(; tau=2.0e4, sigma=1e-6, rng_id=id)
        drift = TurnValue(src; name="ip_orbit", nominal=0.0)
        @test drift.source.owner === src.source.owner
        @test O._turn_nominal(drift) === 0.0
        @test occursin("ip_orbit", string(drift))
        named = TurnValue(src; name="offset", nominal=2)
        @test O._turn_nominal(named) === 2.0 && named.source.initial === 0.0
        @test_throws "nominal" TurnValue(src; name="wrong", nominal=(1,2))
    finally
        reset_knobs!()
    end

    # Use the public counter keys. Exact equality checks both the order
    # of the recurrence and the Float64 draw before widening to BigFloat.
    function recurrence(W, method, lane, tau)
        seed = UInt64(20261221)
        # A later execution can use different live settings from those
        # captured at compile. Neither the step nor its receipt may go stale.
        r = O._TurnRow(W; seed=41, method=method === :philox ? :splitmix : :philox)
        r.live_seed, r.live_method = seed, O.rng_method_code(method)
        sigma, initial = 0.123, -0.251
        w = RandomWalk(sigma; rng_id=id, lane, initial)
        u = OrnsteinUhlenbeck(sigma, tau; rng_id=id, lane, initial)
        x = y = W(initial)
        a = exp(-one(W)/W(tau))
        b = W(sigma) * sqrt(-expm1(-W(2)/W(tau)))
        for n in 0:8
            z = W(octopus_normal(seed, method, n, id, 0, 1024 + lane, Float64))
            vx, sx = O._generator_step(w.source, r, n, n == 0 ? nothing : Some(x))
            vy, sy = O._generator_step(u.source, r, n, n == 0 ? nothing : Some(y))
            x += W(sigma) * z
            y = a * y + b * z
            @test only(vx) isa W && only(vx) == sx == x
            @test only(vy) isa W && only(vy) == sy == y
        end
        for v in (w, u)
            O._turn_field!(r, delay(v, 3))
            meta = merge(O._source_receipt(r, length(r.sources)), (outputs=1,))
            @test meta.seed == seed && meta.method == method && meta.lanes == (lane,)
            @test meta.initial == initial && meta.sigma == sigma && meta.delay == 3
            @test isnothing(O._ra_tv_source(meta, "test"))
            for bad in ((initial=NaN,), (rng_id=UInt64(0),), (lanes=(0,),), (sigma=-1.,),
                        (outputs=2,), (delay=0,), (snapshotable=true,))
                @test_throws "test" O._ra_tv_source(merge(meta, bad), "test")
            end
            if v === u
                @test meta.kind === :ornstein_uhlenbeck && meta.tau == tau
                @test_throws "tau" O._ra_tv_source(merge(meta, (tau=0.,)), "test")
            else
                @test meta.kind === :random_walk
            end
        end
    end
    for method in (:philox,:splitmix), lane in (9, O._TURN_LANE_MAX)
        recurrence(Float64, method, lane, 2.51)
    end
    for T in (Float32, Float64)
        O._with_exact_reference(T) do
            recurrence(BigFloat, :philox, 9, 2.51)
        end
    end
    # In this regime 1 - exp(-2/tau) would erase every innovation.
    slow = OrnsteinUhlenbeck(1., 1e20; rng_id=id)
    @test 1 - exp(-2/slow.source.tau) == 0.0
    @test !iszero(last(O._generator_step(slow.source, row, 0, nothing)))
end

@testset "CorrelatedNoise reproduces the joint draw and covariance" begin
    O = Octopus
    id = O._unheld_rng_id(O.next_rng_id!() + 1_000_000)
    Sigma = [4.0 -1.0; -1.0 1.25]
    for bad in (zeros(0,0), ones(1,2), [1. 2.; 2. 1.], [1. 0.; 0. 0.],
                [1. 0.; 1. 1.], [1. 0.;0. NaN], [1.,2.])
        @test_throws ArgumentError CorrelatedNoise(bad; rng_id=id, lanes=(5,8))
    end
    for lanes in (nothing,(5,),(5,5),(5,8,2))
        @test_throws ArgumentError CorrelatedNoise(Sigma; rng_id=id, lanes)
    end
    @test !O._rng_id_held(id)
    id = UInt64(0x3816ab83) # fixed statistical sample, independent of registry order
    v = CorrelatedNoise(Sigma; rng_id=id, lanes=[5,8], name="pair")
    @test_throws ArgumentError v + 1.0
    @test turn_value(v,11;seed=42) == (turn_value(v[1],11;seed=42),turn_value(v[2],11;seed=42))
    reset_knobs!()
    try
        live = @knob tv_cov.noise = WhiteNoise(1.0; rng_id=id, lane=11)
        gain = @knob tv_cov.gain = 3.0
        c = @knob_expr(CorrelatedNoise(Sigma; rng_id=id, lanes=[5,8], name="pair")[2])
        @test c == v[2]
        @test turn_value(@knob_expr(delay($v,2)[1]), 14) === turn_value(v[1],12)
        x = @knob_expr(tv_cov.gain * (tv_cov.noise + $v[2]))
        @test turn_value(x,2) == 3 * (turn_value(live,2) + turn_value(v[2],2))
        set_knob!(gain, 2.)
        @test turn_value(x,2) == 2 * (turn_value(live,2) + turn_value(v[2],2))
        @test turn_value(knob_derivative(x,gain),2) == turn_value(live,2) + turn_value(v[2],2)
    finally
        reset_knobs!()
    end

    row = O._TurnRow(; seed=42,method=:philox)
    a = O._turn_field!(row,v[1])
    b = O._turn_field!(row,v[2])
    @test length(row.sources) == 1
    meta = O._source_receipt(row,1)
    @test meta.lanes == (5,8)
    @test meta.covariance == ((4.,-1.),(-1.,1.25))
    @test meta.factor == ((2.,0.),(-0.5,1.))
    # For this Sigma both Cholesky columns are exactly representable.
    # A shifted key or transposed factor must fail the equality at once.
    O._fill_turn_row!(row, 607)
    u,w = (octopus_normal(42,:philox,607,id,0,1024+k) for k in (5,8))
    @test (O._turn_read(a),O._turn_read(b)) == (2u,-0.5u+w)
    @test least_allocated(() -> O._fill_turn_row!(row,608)) == 0
    n = 32768
    samples = zeros(n,2)
    for i in 1:n
        O._fill_turn_row!(row,i-1)
        samples[i,1] = O._turn_read(a)
        samples[i,2] = O._turn_read(b)
    end
    # For a zero-mean Gaussian the second moment estimator has variance
    # (Sigma_ii Sigma_jj + Sigma_ij^2)/n. Use six standard deviations.
    for j in 1:2, k in 1:2
        bound = 6sqrt((Sigma[j,j]*Sigma[k,k] + Sigma[j,k]^2)/n)
        estimate = sum(i -> samples[i,j]*samples[i,k], 1:n)/n
        @test abs(estimate - Sigma[j,k]) <= bound
        j != k && @test abs(estimate) > bound
    end
end

@testset "Turn modulation: the RF cavity by the same wrap" begin
    set_global_rng!(seed=42, method=:philox)
    rf(; kw...) = ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=PMASS_EV, kw...)
    noisy(; kw...) = rf(; phase=WhiteNoise(1.0e-2; rng_id=21), kw...)
    draw(turn, slot, rng_id=21, seed=42) =
        Octopus.octopus_normal(UInt64(seed), Octopus.global_rng_method_code(), Int64(turn),
                               UInt64(rng_id), 0, Octopus._RULE_COMPONENT_BASE + slot, Float64)
    n = 300
    # z = 0 and pz = 0 everywhere: the first kick is strength * sin(phase) in p_t
    # for every particle, so pz leaves zero on turn 1 iff the phase did.
    zrep(m=n) = Phase6DRep(collect(range(-1.0e-3, 1.0e-3; length=m)), zeros(m),
                           collect(range(0.5e-3, -0.5e-3; length=m)), zeros(m), zeros(m), zeros(m))
    mkrep(m=200) = Phase6DRep([randn(MersenneTwister(2026 + k), m) .* 1.0e-3 for k in 1:6]...)
    copyrep(rep) = Phase6DRep([copy(a) for a in coordinate_arrays(rep)]...)
    same(a, b) = all(all(getfield(a, f) .=== getfield(b, f)) for f in (:x, :px, :y, :py, :z, :pz))
    mean_pz(rep) = sum(rep.pz) / length(rep.pz)
    timing_receipts(audit) = filter(r -> r.consumer === :tracking_turn_timing, execution_receipts(audit))
    modulation_receipts(audit) = filter(r -> r.consumer === :turn_values, execution_receipts(audit))

    bare = compile_runtime(rf())
    w = compile_runtime(noisy())
    @test w.base === bare && w.inner === bare
    w_table = compile_runtime(rf(phase=TurnValue([0.1,0.2,0.3];name="phase")))
    @test w_table isa TurnModulated && w_table.base === bare
    for key in (:phase_noise,:strength_noise), v in (nothing,(),WhiteNoise(0.1;rng_id=30005))
        @test_throws "lane=" rf(; (key=>v,)...)
    end
    hspec = ThinRFCavitySpec(harmon=360; voltage=12.0e6, e0=275.0e9, mc2=PMASS_EV,
                             phase=WhiteNoise(1.0e-2; rng_id=23))
    @test getparam(hspec,:phase) isa TurnValue
    @test !hasparam(hspec, :frequency) && hasparam(hspec, :harmon)

    numeric(t) = compile_runtime(rf(phase=1e-2 * draw(t,1)))
    rep_w,rep_b = mkrep(),mkrep()
    track!(rep_w,(w,),3)
    track!(rep_b,(bare,),3)
    @test same(rep_w,rep_b)
    # (d) Effectiveness at the kernel boundary through `execute!`, FAST loop (a
    # bare task), one call per turn: the beam equals, bit for bit, the beam
    # tracked turn by turn through the cavity `realize` builds at that absolute
    # turn from the TASK's compiled wrapper -- read from `_runtime_entries`
    # BEFORE the first `execute!` (the cache then serves the same entries to the
    # run). The wrapper is taken from the task because the task binds the survey
    # on its nominal cavity (`ds_turn`, the 10 m line length here; a drift is in
    # the line so the binding is observable) while a bare `compile_runtime`
    # leaves `ds_turn = NaN`: a reference realised from the bare wrapper misses
    # the slip shift from turn 2 on and is NOT bitwise equal, which is asserted.
    # `pz` leaves zero on turn 1 while the inactive cavity leaves it exactly
    # zero; the GENERAL loop (an artifact attached, as the sibling testset
    # forces it; the loop is asserted by name through the timing receipt) agrees
    # with the fast run to the bit. The per-turn `mean(pz)` is the measured
    # fixture of the record.
    set_global_rng!(seed=42, method=:philox)
    seed = Octopus.global_rng_seed()
    line_d = (DriftSpec(L=10.0), noisy())
    fast = TrackingTask(line_d)
    rep_fast = zrep()
    entries_d = Octopus._physics_line(Octopus._runtime_entries(fast, rep_fast))
    drift_rt, wt = entries_d[1], entries_d[2]
    @test wt isa TurnModulated && wt.inner === wt.base
    @test wt.base.ds_turn == 10.0 && isnan(w.base.ds_turn)
    @test wt.base.k == w.base.k && wt.base.phase == w.base.phase && wt.base.strength == w.base.strength
    rep_hand, rep_hand_bare = zrep(), zrep()
    pz_means = Float64[]
    audit_fast = ExecutionAudit()
    with_execution_audit(audit_fast) do
        for t in 0:3
            execute!(fast, rep_fast; turns=1)
            t == 0 && @test all(!=(0.0), rep_fast.pz)
            live = numeric(t)
            track!(rep_hand, (drift_rt,Octopus._attach_survey(live,10.0)),1)
            track!(rep_hand_bare,(drift_rt,live),1)
            push!(pz_means, mean_pz(rep_fast))
        end
    end
    @test same(rep_fast, rep_hand)
    @test !same(rep_fast, rep_hand_bare)
    @test length(timing_receipts(audit_fast)) == 4
    @test all(r.values.fast_path === true for r in timing_receipts(audit_fast))
    @test isapprox(pz_means, [-6.245113175e-7, 2.070708176e-7, 8.248204741e-7, 2.258442609e-7]; rtol=1.0e-6)
    quiet = zrep()
    execute!(TrackingTask((DriftSpec(L=10.0), rf())), quiet; turns=4)
    @test all(==(0.0), quiet.pz)
    set_global_rng!(seed=42, method=:philox)
    general = TrackingTask(line_d; artifact=joinpath(mktempdir(), "turnmod_rf_general.h5"))
    rep_general = zrep()
    audit_general = ExecutionAudit()
    with_execution_audit(audit_general) do
        for _ in 0:3
            execute!(general, rep_general; turns=1)
        end
    end
    @test length(timing_receipts(audit_general)) == 4
    @test all(r.values.fast_path === false for r in timing_receipts(audit_general))
    @test same(rep_fast, rep_general)

    # (e) Chunking and repositioning: one call of 6 turns, six calls of one turn
    # and a run restored with `start_turn=3` on a copy of the 3-turn state agree
    # bit for bit, for the white rule on the phase and for an 8-entry table on
    # the strength (absolute-turn indexing: the restored run reads entry 4
    # first). Particles with nonzero z, so a strength factor has an effect.
    for (rule_kind, kw) in (("white", (phase=WhiteNoise(1.0e-2; rng_id=21),)),
                            ("table", (voltage=12e6*(1+TurnValue(collect(1.0e-7:1.0e-7:8.0e-7);name="volt")),)))
        spec_e = rf(; kw...)
        set_global_rng!(seed=42, method=:philox)
        one_call = mkrep()
        execute!(TrackingTask((spec_e,)), one_call; turns=6)
        set_global_rng!(seed=42, method=:philox)
        six_calls = mkrep()
        t6 = TrackingTask((spec_e,))
        for _ in 1:6
            execute!(t6, six_calls; turns=1)
        end
        set_global_rng!(seed=42, method=:philox)
        first3 = mkrep()
        t3 = TrackingTask((spec_e,))
        execute!(t3, first3; turns=3)
        restored = copyrep(first3)
        t4 = TrackingTask((spec_e,))
        execute!(t4, restored; turns=3, start_turn=3)
        @testset let rf_rule_kind = rule_kind
            @test t6.next_turn[] == 6 && t3.next_turn[] == 3 && t4.next_turn[] == 6
            @test same(one_call, six_calls)
            @test same(one_call, restored)
            @test !same(one_call, first3)
            nominal6 = mkrep()
            execute!(TrackingTask((rf(),)), nominal6; turns=6)
            @test !same(one_call, nominal6)
        end
    end

    # (f) The harmon cavity: the task resolves `k` against the line's arc length
    # and binds `ds_turn` on the wrapper's NOMINAL cavity (`_survey_rebind` of
    # the wrapper rebinds `base` once and reuses it for `inner`), and the
    # realised cavity after `update` carries the same `k` and `ds_turn` with the
    # turn's phase. Compiled BARE, the same spec has `k = NaN`; realising it
    # does not invent a frequency, and the first kick throws the documented
    # harmon error.
    set_global_rng!(seed=42, method=:philox)
    htask = TrackingTask((DriftSpec(L=100.0), hspec))
    hrep = zrep()
    hw = Octopus._physics_line(Octopus._runtime_entries(htask, hrep))[2]
    @test hw isa TurnModulated{<:Octopus.ThinRFCavity}
    @test hw.inner === hw.base
    @test isfinite(hw.base.k) && hw.base.ds_turn == 100.0
    @test isapprox(hw.base.k, 2 * pi * 360 * hw.base.beta0 / 100.0; rtol=1.0e-14)
    Octopus._refresh_plan!(Octopus._turn_plan(htask),nothing,2)
    hu = Octopus._update(hw, TrackingContext(turn=2, seed=42))
    @test typeof(hu) === typeof(hw)
    @test hu.inner.k === hw.base.k && hu.inner.ds_turn === hw.base.ds_turn
    @test hu.inner.phase == 1.0e-2 * draw(2, 1, 23)
    execute!(htask, hrep; turns=2)
    @test any(!=(0.0), hrep.pz)
    hb = compile_runtime(hspec)
    @test hb isa TurnModulated && isnan(hb.base.k) && isnan(hb.base.ds_turn)
    hb_up = Octopus._update(hb, TrackingContext(turn=0, seed=42))
    @test hb_up.inner === hb.base
    let id = Ref(0), acc = Ref(0)
        rb = Octopus._survey_rebind(hb_up, [1.0, 2.0], [0.5, 1.0], Any[hspec, hspec], 100.0, id, acc)
        @test id[] == 1
        @test rb isa TurnModulated && rb.inner === rb.base && rb.dependence === hb_up.dependence
        @test rb.base.ds_turn == 0.5 && isfinite(rb.base.k)
        @test isapprox(rb.base.k, 2 * pi * 360 * rb.base.beta0 / 100.0; rtol=1.0e-14)
    end
    err_h = try
        track!(zrep(), (hb_up,), 1)
        nothing
    catch e
        e
    end
    @test err_h !== nothing && occursin("harmon", sprint(showerror, err_h))

    @test_throws "voltage" execute!(TrackingTask((rf(voltage=12e6 * (1+TurnValue([1e-7];name="one"))),)),
                                      zrep();turns=2)
    # (i) CUDA (design D8): the noisy RF cavity line tracked 3 turns through
    # `execute!` agrees between host and device within the contract's
    # atol = rtol = 1e-10; the device run equals, TO THE BIT, the device `track!`
    # of the hand-realised cavity turn by turn (same kernel: the realised
    # cavity is what it sees), realised from the TASK-bound wrapper; the noise
    # moved the beam; the conversion drops the wrapper to its realised cavity.
    if Octopus._HAS_CUDA && Octopus.CUDA.functional()
        m = 512
        host() = Phase6DRep(collect(range(-1.0e-3, 1.0e-3; length=m)), zeros(m),
                            collect(range(0.5e-3, -0.5e-3; length=m)), zeros(m),
                            collect(range(-2.0e-3, 2.0e-3; length=m)), zeros(m))
        device(h) = Phase6DRep((Octopus.CUDA.CuArray(a) for a in coordinate_arrays(h))...)
        identical(d, h) = all(all(Array(x) .=== Array(y))
                              for (x, y) in zip(coordinate_arrays(d), coordinate_arrays(h)))
        near(d, h) = all(all(isapprox.(Array(x), Array(y); atol=1.0e-10, rtol=1.0e-10))
                         for (x, y) in zip(coordinate_arrays(d), coordinate_arrays(h)))
        maxdiff(d, h) = maximum(maximum(abs.(Array(x) .- Array(y)))
                                for (x, y) in zip(coordinate_arrays(d), coordinate_arrays(h)))
        line_i = (noisy(), DriftSpec(L=1.0))
        function run_on(policy, line)
            set_global_rng!(seed=42, method=:philox)
            rep = policy isa CUDAExecutionPolicy ? device(host()) : host()
            execute!(TrackingTask(line; policy=policy), rep; turns=3)
            Octopus.CUDA.synchronize()
            return rep
        end
        cpu_i = run_on(CPUThreadsExecutionPolicy(), line_i)
        gpu_i = run_on(CUDAExecutionPolicy(), line_i)
        @test near(gpu_i, cpu_i)
        @test maxdiff(gpu_i, run_on(CUDAExecutionPolicy(), (rf(), DriftSpec(L=1.0)))) > 1.0e-9
        set_global_rng!(seed=42, method=:philox)
        gpu_hand = device(host())
        task_i = TrackingTask(line_i; policy=CUDAExecutionPolicy())
        entries_i = Octopus._physics_line(Octopus._runtime_entries(task_i, gpu_hand))
        wi, drift_i = entries_i[1], entries_i[2]
        @test wi isa TurnModulated && wi.base.ds_turn == 1.0
        for t in 0:2
            realised_i = Octopus._attach_survey(numeric(t),1.0)
            track!(gpu_hand, (realised_i, drift_i), 1; policy=CUDAExecutionPolicy())
        end
        Octopus.CUDA.synchronize()
        @test identical(gpu_i, gpu_hand)
        conv = Octopus.CUDA.cudaconvert((w_table, w))
        @test conv[1] isa Octopus.ThinRFCavity && conv[1] === w_table.inner
        @test conv[2] === w.inner
    else
        @test_skip "CUDA device not available"
    end

    @test validate_configuration_metadata()
    if !(@isdefined _lane_full) || _lane_full()
        eff = validate(ElementParameterEffectivenessContract())
        @test eff.passed
        @test eff.metrics[:stale_exemptions] == 0
        @test eff.metrics[:exemptions_applied] == eff.metrics[:exemptions_declared]
    else
        @test_skip "fast lane: the effectiveness contract runs only in its lane-gated testset"
    end
end
@testset "Precision policy of the modulated cavities and the radiation element: the Float64 floor and the by-name refusal of a mismatched beam" begin
    # Fix D of the 2026-10-16 crab-cavity noise neighbour audit (leads U2-1,
    # S2-2, S2-3, S1-9), owner's policy: every untyped constructor promotes
    # over a Float64 FLOOR and never narrows, a deliberately typed form exists
    # where the siblings have one (`ThinCrabCavitySpec{N,T}` beside
    # `LumpedRadSpec{T}`), and ONE by-name refusal, at the seam where a task's
    # compiled line meets the beam (`_runtime_entries` and its strong-strong
    # twin), of a beam whose element type differs from the element's
    # (`_required_beam_eltype`, src/track/Track.jl). Fix D put three kinds
    # behind that refusal; the owner's decision of 2026-10-16 made it every
    # kind's rule (fix H, the "One precision rule" testset below), which is
    # why the RF twin now has the typed form part (d) says and the tripwire
    # of part (g) pins the derived rule instead of the three. RED on 8ace18b, each part
    # for its own reason: (a) the crab cavity's type followed `frequency`
    # alone, so a Float32 frequency narrowed Float64 strengths and phases and a
    # complex strength raised an InexactError; (b) and (c) a Float32 beam
    # through a Float64 crab cavity, RF cavity or radiation element ran on the
    # CPU narrowing every coordinate on store, and on CUDA failed at device
    # compile (RF cavity, radiation: `InvalidIRError`) or narrowed (crab
    # cavity); (d) the typed form did not exist (a TypeError ends the unfixed
    # run there, after the three parts above have reported).
    set_global_rng!(seed=0x5eed, method=:philox)
    rep32() = Phase6DRep(Float32[1.0e-3, -5.0e-4, 2.0e-4, 0.0], Float32[2.0e-4, 1.0e-4, -3.0e-4, 0.0],
                         Float32[-5.0e-4, 2.5e-4, 1.0e-4, 0.0], Float32[1.0e-4, -2.0e-4, 5.0e-5, 0.0],
                         Float32[2.0e-3, -1.0e-3, 5.0e-4, 0.0], Float32[1.0e-3, -5.0e-4, 2.0e-4, 0.0])
    rep64() = Phase6DRep([1.0e-3, -5.0e-4, 2.0e-4, 0.0], [2.0e-4, 1.0e-4, -3.0e-4, 0.0],
                         [-5.0e-4, 2.5e-4, 1.0e-4, 0.0], [1.0e-4, -2.0e-4, 5.0e-5, 0.0],
                         [2.0e-3, -1.0e-3, 5.0e-4, 0.0], [1.0e-3, -5.0e-4, 2.0e-4, 0.0])
    cpu = CPUThreadsExecutionPolicy()
    crab64 = ThinCrabCavitySpec{2}(394.0e6; strengthX=(2.0e-3, 1.0e-3), strengthY=(1.0e-3, 0.0), phase=(0.1, 0.2))
    rf64 = ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=PMASS_EV, phase=0.3, L=0.5)
    rad64 = LumpedRadSpec{Float64}(damping_turns=(100.0, 100.0, 50.0), emit=(1.0e-3, 1.0e-3, 1.0e-3) .^ 2, rng_id=4107)
    refusal(spec, rep, policy) = try
        execute!(TrackingTask((spec,); policy=policy), rep; turns=1)
        nothing
    catch e
        e
    end
    message(err) = err isa ArgumentError ? sprint(showerror, err) : ""
    cuda_rep(h) = Phase6DRep((Octopus.CUDA.CuArray(a) for a in coordinate_arrays(h))...)

    # (a) The Float64 floor on the crab cavity: a Float32 frequency promotes,
    # nothing narrows, on the friendly form, the keyword (reflection) form, the
    # raw spec and the direct runtime constructor; a complex strength widens.
    s32f = ThinCrabCavitySpec{2}(1.0f8; strengthX=(1.0, 0.5), strengthY=(0.25f0, 0.0), phase=(0.0, 0.1))
    @test Octopus.param(s32f, :frequency) === 1.0e8
    @test Octopus.param(s32f, :strengthX) === (1.0, 0.5)        # was (1.0f0, 0.5f0)
    @test Octopus.param(s32f, :strengthY) === (0.25, 0.0)
    @test Octopus.param(s32f, :phase) === (0.0, 0.1)            # was (0.0f0, 0.1f0)
    c64 = compile_runtime(s32f)
    @test c64 isa Octopus.ThinCrabCavity{2,Symplectic6DMap,Float64}
    @test c64.strengthX === (1.0, 0.5) && c64.phase === (0.0, 0.1)
    @test c64.kcc === 2.0 * Float64(pi) * 1.0e8 / Float64(CLIGHT)
    @test numeric_type(s32f) === Float64
    @test compile_runtime(ThinCrabCavitySpec(; frequency=1.0f8, N=2, strengthX=(1.0, 0.5))) isa
          Octopus.ThinCrabCavity{2,Symplectic6DMap,Float64}
    raw = compile_runtime(ElementSpec{:thin_crab_cavity}(; N=1, frequency=1.0f8, strengthX=(2.0e-3,),
                                                           strengthY=(0.0,), phase=(0.0,)))
    @test raw isa Octopus.ThinCrabCavity{1,Symplectic6DMap,Float64} && raw.strengthX === (2.0e-3,)
    direct = ThinCrabCavity{1}(394.0f6; strengthX=(2.0e-3,))
    @test direct isa Octopus.ThinCrabCavity{1,Symplectic6DMap,Float64} && direct.strengthX === (2.0e-3,)
    @test compile_runtime(ThinCrabCavitySpec{1}(1.0e8; strengthX=(1.0 + 1.0e-8im,))) isa
          Octopus.ThinCrabCavity{1,Symplectic6DMap,ComplexF64}                # was InexactError
    @test_throws ArgumentError ThinCrabCavitySpec{1}(0.0f0)

    # (b) The by-name refusal of a Float32 beam through a Float64 element of
    # each declaring kind, on the CPU: the message names the kind, both types
    # and the remedy; the stored turn does not advance; the refusal reaches
    # through the three wrappers, a BeamLine, the cached line, a `Beam`, and
    # each strong-strong line with the beam in front.
    remedies = (("ThinCrabCavity", crab64, "ThinCrabCavitySpec{2,Float32}(frequency; ...)"),
                ("ThinRFCavity", rf64, "ThinRFCavitySpec{Float32}(; ...)"),
                ("LumpedRad", rad64, "LumpedRadSpec{Float32}(; ...)"))
    for (kind, spec, remedy) in remedies
        task = TrackingTask((spec,); policy=cpu)
        err = try
            execute!(task, rep32(); turns=1)
            nothing
        catch e
            e
        end
        @testset let kind = kind
            @test err isa ArgumentError
            @test occursin(kind * ": the beam's coordinates are Float32 but the element compiled in Float64", message(err))
            @test occursin("Remedy: ", message(err)) && occursin(remedy, message(err))
            @test task.next_turn[] == 0
        end
    end
    wrapped = ThinCrabCavitySpec{2}(394.0e6; strengthX=(2.0e-3, 1.0e-3), x_offset=1.0e-4, ref_tilt=0.01,
                                    phase=(WhiteNoise(1.0e-3; rng_id=4108), 0.0))
    @test compile_runtime(wrapped) isa Octopus.RefTilted{<:Octopus.MisalignedElement{<:TurnModulated}}
    @test occursin("ThinCrabCavity: the beam's coordinates are Float32", message(refusal(wrapped, rep32(), cpu)))
    # A Float32 drift beside the Float64 cavity: under the one rule of fix H
    # the drift would otherwise be refused first, by its own name.
    @test occursin("ThinCrabCavity: the beam's coordinates are Float32",
                   message(refusal(BeamLine("precision_line", DriftSpec{Float32}(L=0.5), crab64), rep32(), cpu)))
    cached = TrackingTask((crab64,); policy=cpu)
    execute!(cached, rep64(); turns=1)                            # compiles and caches the line
    err_cached = try
        execute!(cached, rep32(); turns=1)
        nothing
    catch e
        e
    end
    @test occursin("ThinCrabCavity: the beam's coordinates are Float32", message(err_cached))
    @test cached.next_turn[] == 1
    err_beam = try
        execute!(TrackingTask((rf64,); policy=cpu), Beam(8, cpu, Float32; rng_id=4112); turns=1)
        nothing
    catch e
        e
    end
    @test occursin("ThinRFCavity: the beam's coordinates are Float32", message(err_beam))
    mkb(T, id) = Beam(64, cpu, T; charge=-1.0, mc2=EMASS_EV, E0=10.0e9,
                      npart=1.7e11, rng_id=id)
    ss = StrongStrongTask((StrongStrongCollision(:ip), DriftSpec{Float32}(L=1.0)),   # Float32, so beam 2's element is the one refused
                          (StrongStrongCollision(:ip), rad64))
    err_ss = try
        execute!(ss, mkb(Float32, 4113), mkb(Float32, 4114); turns=1)
        nothing
    catch e
        e
    end
    @test occursin("in beam 2's line: LumpedRad: the beam's coordinates are Float32", message(err_ss))

    # (c) The same refusal on CUDA, an ArgumentError before any device compile
    # (not the InvalidIRError the RF cavity and the radiation element raised,
    # and not the silent narrowing of the crab cavity).
    if CUDA_TESTS_ACTIVE
        for (kind, spec, remedy) in remedies
            err = refusal(spec, cuda_rep(rep32()), CUDAExecutionPolicy())
            @testset let kind = kind
                @test err isa ArgumentError
                @test occursin(kind * ": the beam's coordinates are Float32 but the element compiled in Float64", message(err))
            end
        end
    else
        @test_skip "CUDA inactive: the device side of the by-name refusal is not exercised"
    end

    # (d) The deliberately typed form, as every kind has one: it stores
    # `numeric_type = Float32` (what `numeric_type(spec)` answers and
    # `compile_runtime` builds in; fix H), compiles Float32, is where "a
    # Float64 turn table on a Float32 cavity" is reachable, and refuses a
    # Float64 beam (the other direction); the RF twin's untyped form compiles
    # Float32 inputs to Float64 (numeric_type's floor) and takes a Float64
    # table, while its typed form `ThinRFCavitySpec{Float32}` behaves as the
    # crab's (the "One precision rule" testset).
    s32 = ThinCrabCavitySpec{1,Float32}(394.0f6; strengthX=(2.0e-3,), phase=(0.1,))
    @test Octopus.param(s32, :strengthX) === (2.0f-3,) && Octopus.param(s32, :frequency) === 394.0f6
    c32 = compile_runtime(s32)
    @test c32 isa Octopus.ThinCrabCavity{1,Symplectic6DMap,Float32}
    @test numeric_type(s32) === Float32 && numeric_type(XYCouplingSpec{Float32}(r1=0.1)) === Float32   # the stored type; was the generic floor
    for T in (Float32,Float64)
        @test compile_runtime(ThinCrabCavitySpec{1,Float32}(394.0f6; strengthX=(2.0f-3,),
                              phase=(TurnValue(T[0.01,0.02];name="mixed"),))) isa TurnModulated
    end
    reverse = refusal(s32, rep64(), cpu)
    @test occursin("ThinCrabCavity: the beam's coordinates are Float64 but the element compiled in Float32", message(reverse))
    @test occursin("ThinCrabCavitySpec{1,Float64}(frequency; ...)", message(reverse))
    rf32 = ThinRFCavitySpec(197.0f6; voltage=1.0f6, e0=275.0f9, mc2=Float32(PMASS_EV), phase=0.3f0)
    # The voltage route stores its inputs as given (API migration stage 6) and derives the strength at
    # compile in their precision: Float32 inputs, a Float32 derivation, the Float64 element (the floor).
    @test Octopus.param(rf32, :voltage) isa Float32 && !hasparam(rf32, :strength) && numeric_type(rf32) === Float64
    @test compile_runtime(rf32).strength === Float64(rf_strength(; voltage=1.0f6, e0=275.0f9, charge=1,
                                                                   beta0=reference_beta(275.0f9, Float32(PMASS_EV))))
    @test compile_runtime(rf32) isa Octopus.ThinRFCavity{Symplectic6DMap,Float64}
    @test compile_runtime(ThinRFCavitySpec(197.0f6;voltage=1f6*(1+TurnValue([0.01,0.02];name="volt")),
                          e0=275.0f9,mc2=Float32(PMASS_EV))) isa TurnModulated

    # (e) A Float64 beam through each kind is unchanged: the compiled fields
    # are the independently written expressions, the compiled element IS the
    # hand-built runtime, and the task route tracks bitwise as the bare
    # `track!` over that runtime does, on the same machine. The CPU digests of
    # this fixture were captured on the unfixed tree 8ace18b and re-measured on
    # the fixed tree bitwise equal (crab 0x492c1c30b5967ac6, RF
    # 0xbbbff952530665cc, radiation 0x09802b6943e3e9c6; the fix D report); they
    # are printed here and not pinned, because the suite pins no
    # machine-specific bitwise literal (docs/experiences.md, the CPU-rounding
    # lessons).
    digest(rep) = Octopus._fnv1a64(reinterpret(UInt8, vcat(map(Array, coordinate_arrays(rep))...)))
    rt_crab = compile_runtime(crab64)
    @test rt_crab === ThinCrabCavity{2}(394.0e6; strengthX=(2.0e-3, 1.0e-3), strengthY=(1.0e-3, 0.0), phase=(0.1, 0.2))
    @test rt_crab.kcc === 2.0 * Float64(pi) * 394.0e6 / Float64(CLIGHT)
    rt_rf = compile_runtime(rf64)
    beta0, gamma0 = reference_beta_gamma(275.0e9, PMASS_EV)
    @test rt_rf.strength === rf_strength(; voltage=12.0e6, e0=275.0e9, beta0=beta0)
    @test rt_rf.k === 2.0 * Float64(pi) * 400.8e6 / Float64(CLIGHT) && rt_rf.phase === 0.3 && rt_rf.L === 0.5
    @test rt_rf.beta0 === beta0 && rt_rf.gamma0 === gamma0
    rt_rad = compile_runtime(rad64)
    @test rt_rad.damping === (exp(-1 / 100.0), exp(-1 / 100.0), exp(-1 / 50.0))
    @test rt_rad.excitation[1] === 1.0e-3 * sqrt(-expm1(-2 / 100.0)) && rt_rad.excitation[7] === 1.0e-3 * sqrt(-expm1(-2 / 50.0))
    for (label, spec, runtime) in (("crab", crab64, rt_crab),
                                   ("rf", rf64, Octopus._attach_survey(rt_rf, 0.5)),   # one cavity: ds_turn = L
                                   ("rad", rad64, rt_rad))
        set_global_rng!(seed=0x5eed, method=:philox)
        via_task = rep64()
        execute!(TrackingTask((spec,); policy=cpu), via_task; turns=3)
        set_global_rng!(seed=0x5eed, method=:philox)
        via_track = rep64()
        track!(via_track, (runtime,), 3; policy=cpu)
        @testset let label = label, digest_task = repr(digest(via_task))
            println("precision policy: Float64 ", label, " CPU digest ", digest_task)
            @test digest(via_task) == digest(via_track)
            @test all(a == b for (a, b) in zip(coordinate_arrays(via_task), coordinate_arrays(via_track)))
        end
    end

    # (f) The explicit Float32 cavity, modulated, tracks a Float32 beam on both
    # backends and the two agree within a stated Float32 tolerance. Measured:
    # 68 ulp32 by the S2 unit on the unfixed tree's Float32-frequency cavity
    # (pink, 16 turns, 256 particles, phase 0; libdevice sinf/cosf and FMA
    # contraction in theta, the Float64 mechanism of the CPU/CUDA identity
    # testset, two orders larger in Float32) and 2.0 ulp32 on this fixture
    # (RTX 4500 Ada, 2026-10-16; the fix D probe log). The pin, 1024, is above
    # ten times the larger measurement (the one-tenth / ten rule) and is
    # printed so another machine's log carries its own number; a wrong turn's
    # realisation on one backend is 1e5 ulp32 and fails it.
    n32 = 256
    big32() = Phase6DRep(collect(Float32, range(-1.0f-3, 1.0f-3; length=n32)), zeros(Float32, n32),
                         collect(Float32, range(0.5f-3, -0.5f-3; length=n32)), zeros(Float32, n32),
                         collect(Float32, range(-2.0f-3, 2.0f-3; length=n32)), zeros(Float32, n32))
    d32 = WhiteNoise(1.0e-3; rng_id=4110,lane=2)
    mod32 = ThinCrabCavitySpec{1,Float32}(394.0f6;strengthX=(2.0f-3*(1+d32),),strengthY=(1.0f-3*(1+d32),),
                                          phase=(0.1f0+PinkNoise(1.0e-2;rng_id=4109),))
    @test compile_runtime(mod32) isa TurnModulated{<:Octopus.ThinCrabCavity{1,Symplectic6DMap,Float32}}
    set_global_rng!(seed=0x5eed, method=:philox)
    r32 = big32()
    execute!(TrackingTask((mod32,); policy=cpu), r32; turns=16)
    @test eltype(r32.px) === Float32 && all(isfinite, r32.px) && any(!iszero, r32.px)
    if CUDA_TESTS_ACTIVE
        set_global_rng!(seed=0x5eed, method=:philox)
        g32 = cuda_rep(big32())
        execute!(TrackingTask((mod32,); policy=CUDAExecutionPolicy()), g32; turns=16)
        Octopus.CUDA.synchronize()
        ulps32 = maximum(maximum(abs.(Float64.(c) .- Float64.(Array(g))) ./
                                 eps.(max.(abs.(c), abs.(Array(g)), floatmin(Float32))); init=0.0)
                         for (c, g) in zip(coordinate_arrays(r32), coordinate_arrays(g32)))
        gap = maximum(maximum(abs.(Float64.(c) .- Float64.(Array(g))); init=0.0)
                      for (c, g) in zip(coordinate_arrays(r32), coordinate_arrays(g32)))
        @testset let max_ulps32 = ulps32, max_abs_gap = gap
            println("precision policy: Float32 crab cavity CPU/CUDA max ulps32 = ", max_ulps32, " max |gap| = ", max_abs_gap)
            @test max_ulps32 <= 1024.0
        end
    else
        @test_skip "CUDA inactive: the Float32 CPU/CUDA agreement of the typed crab cavity is not measured"
    end

    # (g) The three kinds no longer declare the trait by hand: it is DERIVED
    # from the runtime's numeric type parameter for every kind (fix H; the
    # "One precision rule" testset below pins the derived set against the
    # registry both ways and the device side for every kind). What this
    # testset keeps: the three answer their type, the only per-kind remedy
    # method left is the crab cavity's (its `{N,T}` form the keyword spelling
    # would hide), and a drift answers Float64 where fix D's rule said nothing.
    remedy_owners = Set(Any[Base.unwrap_unionall(Base.unwrap_unionall(m.sig).parameters[2]).name.wrapper
                            for m in methods(Octopus._beam_eltype_remedy)
                            if Base.unwrap_unionall(m.sig).parameters[2] !== Any])
    @test remedy_owners == Set(Any[Octopus.ThinCrabCavity])
    @test Octopus._required_beam_eltype(compile_runtime(DriftSpec(L=0.5))) === Float64   # was nothing under fix D
    @test Octopus._required_beam_eltype(rt_crab) === Float64 && Octopus._required_beam_eltype(c32) === Float32
    @test Octopus._required_beam_eltype(rt_rf) === Float64 && Octopus._required_beam_eltype(rt_rad) === Float64
    set_global_rng!(seed=0x5eed, method=:philox)
end
@testset "Tasks and turn modulation follow-ups: receipts after the refusals, one warning per cause, apertures inside a bare line, frozen tables and preset names, once-per-execute! walks, the stream registry's bounds" begin
    # 2026-10-16 crab-cavity noise neighbour audit, fix group F: leads U3-6
    # (the two per-run receipts were recorded before three refusals), U8-16
    # and fix B's open point (the sharing warnings said "on different
    # elements" for one spec placed twice, and a pair the constructor named
    # was named again at compile), S3-1 (an aperture inside a bare `BeamLine`
    # placed in a task tuple warned nothing and its kill read as "nothing was
    # collimating"), U1-7 and U1-8 (a custom spectrum under a preset's label
    # took the preset's canonical name; a `TurnTable` whose `offsets` field
    # was written to ran under a stale digest), U9-4 (every once-per-execute!
    # walk boxed the heterogeneous entries tuple per element, 1.25 MB and
    # 1.82 MB per `execute!` on an eight-type line of 40 elements), fix C's
    # open points and todo row 40 (the registry kept one Dict entry per
    # automatic assignment, an explicit `typemax(UInt64)` exhausted the
    # counter, a negative id was an `InexactError`). Each pin failed on
    # ac3fbb2 for its defect's reason (fixes/F/probe_F_RED_ac3fbb2.log).
    warns(f, re=r"") = [l for l in Test.collect_test_logs(f)[1]
                        if l.level == Base.CoreLogging.Warn && occursin(re, string(l.message))]
    rcpts(audit, c) = filter(r -> r.consumer === c, execution_receipts(audit))
    function attempt(f)
        audit = ExecutionAudit()
        err = Ref{Any}(nothing)
        with_execution_audit(audit) do
            try; f(); catch e; err[] = e; end
        end
        return audit, err[]
    end
    refusal(f) = begin
        err = try; f(); nothing catch e; e end
        (err, err === nothing ? "" : sprint(showerror, err))
    end
    crab(; kw...) = ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), phase=(0.0,), kw...)
    disp = CrabDispersionSpec{Float64}(zeta1=0.1)
    mkp() = Phase6DRep([1.0e-4], [0.0], [3.0e-5], [0.0], [1.0e-2], [0.0])
    ip = StrongStrongCollision(:ip)
    mkb(rng_id, charge, mc2, E0; policy=CPUThreadsExecutionPolicy()) = Beam(64, policy, Float64;
        beta=(0.55, 0.056, 12.7), alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7),
        cutoff=5.0, rng_id=rng_id, charge=charge, mc2=mc2, E0=E0, npart=1.0e10)
    # The suite's fresh-explicit-id convention: above the counter, above every
    # literal id, and clear of what another test claimed in the same band.
    fresh() = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)
    tbl5 = TurnValue([0.001, 0.002, 0.003, 0.004, 0.005]; name="five")
    set_global_rng!(seed=0x5eed, method=:philox)
    try
        band = (1 / 64, 1 / 4)
        sig = 1.0e-4
        b1, b2 = mkb(1, -1.0, EMASS_EV, 10.0e9), mkb(2, 1.0, PMASS_EV, 275.0e9)
        @testset "(f) the stream registry: negative ids, skipped claims, typemax, bounded memory" begin
            # (f) The stream registry (fix C's open points, todo row 40), first,
            # outside the artifact directory the other sections share. A negative
            # id is refused by name at the registry and at every consumer that
            # converts there; an explicit claim leaves the automatic sequence where
            # it was and the sequence steps over the claimed id when it reaches it,
            # so `typemax(UInt64)` is claimable and only the counter's own top
            # exhausts it; the explicit-after-auto warning names the holder's class
            # within the 2^16-assignment window and still warns beyond it; and the
            # registry's memory does not grow with automatic assignments. The
        # holders are forgotten first (the counter stays) so the consecutive
        # ids below are not stepped over by a literal an earlier testset claimed.
            Octopus.reset_rng_id_counter!(Octopus.next_rng_id!())
            rad_kw = (damping_turns=(100.0, 100.0, 50.0), beta=(1.0, 1.0, 1.0), alpha=(0.0, 0.0, 0.0),
                      emit=(1.0e-6, 1.0e-6, 1.0e-6))  # sigma = 1e-3 until API migration stage 3: the deprecated spelling's warning would meet this testset's strict warning counts
            for (label, f) in (("claim_rng_id!", () -> Octopus.claim_rng_id!(-1; consumer=:beam)),
                               ("LumpedRadSpec", () -> LumpedRadSpec(; rad_kw..., rng_id=-1)),
                               ("BPMObserver", () -> BPMObserver("b"; rng_id=-1)),
                               ("Beam", () -> Beam(8, CPUThreadsExecutionPolicy(); rng_id=-1)))
                err, msg = refusal(f)
                @testset let consumer = label
                    @test err isa ArgumentError
                    @test occursin("-1", msg) && occursin("negative", msg) && occursin("non-negative integer", msg)
                end
            end
            c0 = Octopus.next_rng_id!()
            Octopus.claim_rng_id!(c0 + 2; consumer=:beam)
            @test Octopus.next_rng_id!() == c0 + 1
            @test Octopus.next_rng_id!() == c0 + 3                      # c0 + 2 is stepped over
            Octopus.claim_rng_id!(c0 + 1000; consumer=:beam)
            @test Octopus.next_rng_id!() == c0 + 4                      # a far claim moves nothing (it used to jump the counter to 1000)
            @test Octopus.claim_rng_id!(typemax(UInt64); consumer=:bpm_observer) === typemax(UInt64)
            @test Octopus.next_rng_id!() == c0 + 5                      # the sequence continues (it used to be exhausted)
            Octopus.reset_rng_id_counter!(typemax(UInt64) - 2)
            @test Octopus.next_rng_id!() == typemax(UInt64) - 1
            Octopus.claim_rng_id!(typemax(UInt64); consumer=:beam)
            err_x, msg_x = refusal(() -> Octopus.next_rng_id!())
            @test err_x isa ArgumentError && occursin("exhausted", msg_x) && occursin("reset_rng_id_counter!", msg_x)
            Octopus.reset_rng_id_counter!(c0 + 5)
            peek = Octopus.next_rng_id!()
            Beam(8, CPUThreadsExecutionPolicy())                        # auto-assigned peek + 1, class :beam
            wa = warns(() -> LumpedRadSpec(; rad_kw..., rng_id=peek + 1))
            @test length(wa) == 1 && occursin("beam consumer (auto-assigned", string(wa[1].message))
            old_auto = Octopus.next_rng_id!(consumer=:turn_rule)
            for _ in 1:Octopus._RNG_ID_CLASS_WINDOW
                Octopus.next_rng_id!(consumer=:beam)
            end
            wo = warns(() -> Octopus.claim_rng_id!(old_auto; consumer=:lumped_radiation))
            @test length(wo) == 1 && occursin("no longer retained", string(wo[1].message)) &&
                  !occursin("turn_rule", string(wo[1].message))
            GC.gc()
            s0 = Base.summarysize(Octopus._RNG_ID_REGISTRY)
            for _ in 1:(1 << 17)
                Octopus.next_rng_id!(consumer=:beam)
            end
            GC.gc()
            s1 = Base.summarysize(Octopus._RNG_ID_REGISTRY)
            # 132.6 B per automatic assignment on ac3fbb2 (13.3 MB per 100,000).
            @testset let registry_bytes_before = s0, registry_bytes_after = s1
                @test s1 - s0 <= 1024
                @test s1 < 200_000
            end
        end
        mktempdir() do dir
            @testset "(a) receipts after the refusals" begin
                # (a) U3-6: a run refused before its first turn leaves neither the
                # `:tracking_turn_timing` nor the `:turn_values` receipt -- the
                # hidden-strong-beam refusal, the artifact's label mismatch and a
                # duplicate probe name on the weak-strong task, a duplicate probe
                # name on the strong-strong task -- while a run that tracks records
                # exactly one of each, on the general loop and on the fast loop.
                # Before, both receipts were recorded in `execute!` ahead of every
                # refusal but the divided-run one (1 of each on every refused run).
                sb_hidden = GaussianStrongBeamSpec(; kbb=1.0e-4, beta=(1.0, 1.0), sigma=(1.0e-3, 1.0e-3), ns=1, x_offset=1.0e-4)
                sb = GaussianStrongBeamSpec(; kbb=1.0e-4, beta=(1.0, 1.0), sigma=(1.0e-3, 1.0e-3), ns=1)
                dup_probe() = (ScheduledObserver(MomentObserver(; name="m", orders=1)),
                               ScheduledObserver(MomentObserver(; name="m", orders=1)))
                p_lab = joinpath(dir, "labels.h5")
                execute!(TrackingTask((crab(phase=(tbl5,)), sb, disp); artifact=RunArtifact(p_lab; append=true)),
                         mkp(); turns=2)
                refused = (("hidden strong beam",
                            TrackingTask((crab(phase=(tbl5,)), sb_hidden, disp);
                                         artifact=RunArtifact(joinpath(dir, "hidden.h5"); record_turn_values=true)),
                            r"hidden behind a wrapper"),
                           ("artifact label mismatch",
                            TrackingTask((crab(phase=(tbl5,)), disp); artifact=RunArtifact(p_lab; append=true)),
                            r"do not match this task's collision labels"),
                           ("duplicate probe name",
                            TrackingTask((crab(phase=(tbl5,)), dup_probe()...);
                                         artifact=RunArtifact(joinpath(dir, "dup.h5"))),
                            r"duplicate probe name"))
                for (label, task, re) in refused
                    audit, err = attempt(() -> execute!(task, mkp(); turns=3))
                    @testset let refusal = label
                        @test err isa ArgumentError && occursin(re, sprint(showerror, err))
                        @test isempty(rcpts(audit, :turn_values))
                        @test isempty(rcpts(audit, :tracking_turn_timing))
                        @test task.next_turn[] == 0
                    end
                end
                if CUDA_TESTS_ACTIVE
                    tcu = TrackingTask((crab(phase=(tbl5,)), sb, disp);
                                       artifact=RunArtifact(joinpath(dir, "fused_cuda.h5")),
                                       luminosity_tracking=:fused, policy=CUDAExecutionPolicy())
                    bcu = mkb(0, -1.0, EMASS_EV, 10.0e9; policy=CUDAExecutionPolicy())
                    audit_cu, err_cu = attempt(() -> execute!(tcu, bcu; turns=3))
                    @test err_cu isa ArgumentError && occursin("CPU threads backend only", sprint(showerror, err_cu))
                    @test isempty(rcpts(audit_cu, :turn_values)) && isempty(rcpts(audit_cu, :tracking_turn_timing))
                else
                    @test_skip "CUDA inactive: the :fused-on-CUDA refusal leaves no receipt (not exercised)"
                end
                ok = TrackingTask((crab(phase=(tbl5,)), sb, disp);
                                  artifact=RunArtifact(joinpath(dir, "ok.h5"); record_turn_values=true))
                audit_ok, err_ok = attempt(() -> execute!(ok, mkp(); turns=3))
                @test err_ok === nothing
                @test length(rcpts(audit_ok, :turn_values)) == 1 && length(rcpts(audit_ok, :tracking_turn_timing)) == 1
                @test only(rcpts(audit_ok, :turn_values)).values.turns == 3
                @test only(rcpts(audit_ok, :tracking_turn_timing)).values.fast_path == false
                fast = TrackingTask((crab(phase=(tbl5,)), disp))
                audit_f, err_f = attempt(() -> execute!(fast, mkp(); turns=2))
                @test err_f === nothing && length(rcpts(audit_f, :turn_values)) == 1
                @test only(rcpts(audit_f, :tracking_turn_timing)).values.fast_path == true
                tss = StrongStrongTask((ip, crab(phase=(tbl5,)), dup_probe()...), (ip, DriftSpec(L=0.1));
                                       artifact=RunArtifact(joinpath(dir, "dup_ss.h5"); record_turn_values=true))
                audit_ss, err_ss = attempt(() -> execute!(tss, b1, b2; turns=2))
                @test err_ss isa ArgumentError && occursin("duplicate probe name", sprint(showerror, err_ss))
                @test isempty(rcpts(audit_ss, :turn_values))
                @test tss.artifact.file === nothing
                ss_ok = StrongStrongTask((ip, crab(phase=(tbl5,))), (ip, DriftSpec(L=0.1)))
                audit_sso, err_sso = attempt(() -> execute!(ss_ok, b1, b2; turns=2))
                @test err_sso === nothing && length(rcpts(audit_sso, :turn_values)) == 1

            end
            @testset "(b) one warning per cause" begin
                cell(id,lane=1) = WhiteNoise(sig;rng_id=id,lane)
                pair(x,y) = TrackingTask((crab(phase=(x,),name="left"),disp,crab(phase=(y,),name="right")))
                id = fresh()
                x = cell(id)
                for y in (x,cell(id,2),SpectralNoise(sig,band,:flat;rng_id=id,turns=256))
                    t = pair(x,y)
                    @test isempty(warns(()->execute!(t,mkp())))
                end
                for (left,right) in ((x,cell(id)),(PinkNoise(sig;rng_id=id),cell(id,65)),
                                     (TurnValue([.1,.2];name="a"),TurnValue([.1,.2];name="b")))
                    task = pair(left,right)
                    msg = string(only(warns(()->execute!(task,mkp()))).message)
                    @test occursin("left",msg) && occursin("right",msg) && occursin("overlap",msg)
                    @test isempty(warns(()->execute!(task,mkp())))
                end
                spec = SpectralNoise(sig,band,:flat;rng_id=id,turns=256,lane=2)
                tab = spectral_turn_table(:flat,sig,band;turns=256,seed=global_rng_seed(),rng_id=id,lane=2)
                t = pair(spec,tab)
                @test length(warns(()->execute!(t,mkp()),r"identical table")) == 1
                table = first(Octopus._turn_plan(t).row.tables)
                set_global_rng!(seed=0x101,method=:philox)
                @test length(warns(()->execute!(t,mkp()),r"synthesised under seed")) == 1
                @test first(Octopus._turn_plan(t).row.tables) === table
                set_global_rng!(seed=0x5eed,method=:philox)
            end
            @testset "(c) apertures inside a bare line placed in a tuple" begin
                # (c) S3-1 found that an aperture inside a bare `BeamLine` placed
                # in a task tuple compiles into a `CompositeLine` the binder could
                # not reach, and made the construction warning ("outside loss
                # accounting") cover it. Since 2026-10-18 (U2-5) the aperture
                # binder, the sizing collector and the arc walker all descend the
                # line, so the aperture inside it is sized in and attributed by
                # name exactly as the line handed directly is, and the warning
                # retired with the limitation it announced: construction and
                # `execute!` are both silent, bare and own-state alike. See
                # "Aperture ids thread through the frame wrappers and kept-whole
                # lines" for the full placement matrix.
                line = (DriftSpec(L=1.0), BeamLine("A", ApertureSpec(x_limit=2.0e-3, name="COLL_A"), DriftSpec(L=1.0)))
                @test length(Octopus._aperture_specs(line)) == 1
                tA = @test_logs TrackingTask(line)
                rA = Phase6DRep([5.0e-3, 1.0e-4], zeros(2), zeros(2), zeros(2), zeros(2), zeros(2))
                @test [nameof(typeof(e)) for e in Octopus._physics_line(Octopus._runtime_entries(tA, rA))] ==
                      [:LatticeMagnet, :CompositeLine]
                @test isempty(warns(() -> allow_lost_particles(() -> execute!(tA, rA; turns=1); enabled=true)))
                @test loss_record(tA) !== nothing && aperture_names(loss_record(tA)) == ["COLL_A"]
                @test loss_counts(loss_record(tA)) == [1] && loss_summary(rA, tA).unattributed == 0
                tDir = @test_logs TrackingTask(BeamLine("A", ApertureSpec(x_limit=2.0e-3, name="COLL_A"), DriftSpec(L=1.0)))
                rDir = Phase6DRep([5.0e-3, 1.0e-4], zeros(2), zeros(2), zeros(2), zeros(2), zeros(2))
                @test_logs allow_lost_particles(() -> execute!(tDir, rDir; turns=1); enabled=true)
                @test loss_counts(loss_record(tDir)) == [1] && loss_summary(rDir, tDir).unattributed == 0
                tOwn = @test_logs TrackingTask(
                    (DriftSpec(L=1.0), BeamLine("A", ApertureSpec(x_limit=2.0e-3, name="COLL_A"), DriftSpec(L=1.0); x_offset=0.0)))
                rOwn = Phase6DRep([5.0e-3, 1.0e-4], zeros(2), zeros(2), zeros(2), zeros(2), zeros(2))
                @test_logs allow_lost_particles(() -> execute!(tOwn, rOwn; turns=1); enabled=true)
                @test loss_counts(loss_record(tOwn)) == [1] && loss_summary(rOwn, tOwn).unattributed == 0
                @test_logs TrackingTask((ApertureSpec(x_limit=1.0e-3, name="OPEN"), DriftSpec(L=1.0)))

            end
            @testset "(d) preset names and frozen tables" begin
                # (d) U1-7: a custom spectrum under a preset's name is refused by
                # name on the factory and on the rule (case and blank padding do
                # not make it distinct); a label of its own passes, and the
                # preset's own shape under its own label passes (the resolution
                # path). U1-8: `offsets` is the table's own copy; an entry written
                # into the field after construction is refused at compile by name,
                # with both digests, directly and through the task.
                for (label, f) in (("factory", () -> spectral_turn_table("flat" => f -> 1 / f, sig, band; turns=64, seed=1, rng_id=fresh())),
                                   ("rule", () -> SpectralNoise(sig,band,"Pink " => f -> 1.;rng_id=fresh(),turns=64)))
                    err, msg = refusal(f)
                    @testset let case = label
                        @test err isa ArgumentError
                        @test occursin("preset", msg) && occursin("label", msg) && occursin("digest", msg) && occursin("_custom", msg)
                    end
                end
                idP = fresh()
                @test spectral_turn_table("flat_custom" => f -> 1/f,sig,band;turns=64,seed=1,rng_id=idP) isa TurnValue
                @test spectral_turn_table(:flat,sig,band;turns=64,seed=1,rng_id=idP).source.name ==
                      spectral_turn_table("flat" => Octopus._spectral_flat,sig,band;turns=64,seed=1,rng_id=idP).source.name
                v = [0.001,0.002,0.003]
                tv = TurnValue(v;name="own")
                v[1] = 9.0
                @test vec(tv.source.values) == [0.001,0.002,0.003]
                @test compile_runtime(crab(phase=(tv,))) isa TurnModulated
                tv.source.values[2] = 5.0
                @test_throws "changed after construction" compile_runtime(crab(phase=(tv,)))
                @test_throws ArgumentError execute!(TrackingTask((crab(phase=(tv,)), disp)), mkp(); turns=1)

            end
            @testset "(e) once-per-execute! walks" begin
                # (e) U9-4: the once-per-execute! walks no longer box the entries
                # tuple per element. Measured on ac3fbb2 at 4 threads, eight-type
                # line of 40 crab cavities: 1,245,392 B per `execute!(turns = 1)` on
                # the fast path and 1,820,560 B on the general one, each walk about
                # 185-206 kB; fixed, 97,792 B and 103,632 B (the turn's own chunk
                # tasks), each walk 0-32 B. The bound is four times the fixed
                # value and a third of the defect; the per-walk bound 256 B.
                crabN(N) = ThinCrabCavitySpec{N}(394.0e6; strengthX=ntuple(_ -> 2.0e-3, N),
                                                strengthY=ntuple(_ -> 5.0e-4, N), phase=ntuple(_ -> 0.1, N))
                hetero = Tuple(crabN(mod1(i, 8)) for i in 1:40)
                rep4() = Phase6DRep(collect(range(-1.0e-3, 1.0e-3; length=4)), zeros(4), zeros(4), zeros(4),
                                    zeros(4), zeros(4))
                task_f = TrackingTask(hetero)
                task_g = TrackingTask(hetero; hooks=(BPMObserver("walks"),))   # any observer leaves the fast loop
                rf, rg = rep4(), rep4()
                for _ in 1:3
                    execute!(task_f, rf; turns=1)
                    execute!(task_g, rg; turns=1)
                end
                a_fast = least_allocated(() -> execute!(task_f, rf; turns=1))
                a_gen = least_allocated(() -> execute!(task_g, rg; turns=1))
                @testset let fast_path_bytes = a_fast, general_path_bytes = a_gen
                    @test a_fast < 400_000
                    @test a_gen < 400_000
                end
                entries = Octopus._runtime_entries(task_f, rf)
                elems = Octopus._physics_line(entries)
                f_pl(e) = least_allocated(() -> Octopus._physics_line(e))
                f_sb(e) = least_allocated(() -> Octopus._strong_beams_of(e))
                f_hs(e) = least_allocated(() -> Octopus._count_hidden_strong_beams(e))
                f_tw(e) = least_allocated(() -> Octopus._turn_window!(nothing, Int64(0), 1))
                f_em(e) = least_allocated(() -> Octopus._each_modulated(w -> nothing, e))
                f_be(e) = least_allocated(() -> Octopus._check_beam_eltype(e, Float64))
                f_po(e) = least_allocated(() -> Octopus.prepare_line_observers!(e; turns=1, first_turn=0))
                f_fo(e) = least_allocated(() -> Octopus._finalize_line_observers!(e))
                f_hk(e) = least_allocated(() -> Octopus._line_hook_entries(e))
                f_pr(e) = least_allocated(() -> Octopus._has_phase_space_reset(e))
                f_pt(e) = least_allocated(() -> Octopus._has_particle_tunes(e))
                f_rt(e) = least_allocated(() -> Octopus._requires_tracking_task(e))
                walks = (("_physics_line", () -> f_pl(entries)), ("_strong_beams_of", () -> f_sb(elems)),
                         ("_count_hidden_strong_beams", () -> f_hs(elems)), ("_check_turn_window", () -> f_tw(elems)),
                         ("_each_modulated", () -> f_em(elems)), ("_check_beam_eltype", () -> f_be(elems)),
                         ("prepare_line_observers!", () -> f_po(entries)), ("_finalize_line_observers!", () -> f_fo(entries)),
                         ("_line_hook_entries", () -> f_hk(entries)),
                         ("_has_phase_space_reset", () -> f_pr(entries)),
                         ("_has_particle_tunes", () -> f_pt(entries)),
                         ("_requires_tracking_task", () -> f_rt(elems)))
                for (name, f) in walks
                    f(); f()
                    @testset let walk = name, bytes = f()
                        @test bytes <= 256
                    end
                end
                # The reset predicate must stay effective at the end of a
                # heterogeneous line and through a kept-whole frame wrapper.
                # Its initial `any` implementation allocated 189824 B on the
                # no-reset entries above, making an ordinary fast/general
                # execute allocate 867120/689744 B; limits are unchanged.
                reset_op = compile_runtime(PhaseSpaceResetSpec())
                wrapped_reset = compile_runtime(BeamLine("walk_reset", PhaseSpaceResetSpec(); x_offset=1e-4))
                @test !Octopus._has_phase_space_reset(())
                @test !Octopus._requires_tracking_task(())
                @test !Octopus._has_phase_space_reset(entries)
                @test !Octopus._requires_tracking_task(elems)
                for op in (reset_op, wrapped_reset)
                    @test Octopus._has_phase_space_reset((entries..., Octopus.PhysicsEntry(op)))
                    @test Octopus._requires_tracking_task((elems..., op))
                    guarded = rep4()
                    saved = map(copy, coordinate_arrays(guarded))
                    @test_throws ArgumentError track!(guarded, (elems..., op), 1;
                                                      policy=CPUThreadsExecutionPolicy())
                    @test all(isequal(a, b) for (a, b) in zip(coordinate_arrays(guarded), saved))
                end
                # The second task-only runtime must neither masquerade as a
                # reset nor charge an ordinary heterogeneous line a tuple walk.
                tune_op = compile_runtime(Linear6DSpec(beta1=(1.0, 1.0, 1.0),
                    dmu=(0.1, 0.2, -0.03), particle_tunes=(nux=0.21,)))
                @test !Octopus._has_particle_tunes(())
                @test !Octopus._has_particle_tunes(entries)
                @test Octopus._has_particle_tunes((entries..., Octopus.PhysicsEntry(tune_op)))
                @test !Octopus._has_phase_space_reset((entries..., Octopus.PhysicsEntry(tune_op)))
                @test Octopus._requires_tracking_task((elems..., tune_op))
                tune_guarded = rep4()
                tune_saved = map(copy, coordinate_arrays(tune_guarded))
                @test_throws ArgumentError track!(tune_guarded, (elems..., tune_op), 1)
                @test all(isequal(a, b) for (a, b) in zip(coordinate_arrays(tune_guarded), tune_saved))
                l6a = Linear6DSpec{Float64}(; beta1=(0.55, 0.056, 12.7), beta2=(0.55, 0.056, 12.7),
                                            alpha1=(0.0, 0.0, 0.0), alpha2=(0.0, 0.0, 0.0), dmu=2pi .* (0.08, 0.14, -0.069))
                ss_h = StrongStrongTask((ip, hetero..., l6a), (ip, hetero..., l6a))
                blocks = Octopus._strong_strong_runtime_blocks(ss_h, 1)
                f_sp(b) = least_allocated(() -> Octopus._strong_strong_physics_line(b))
                f_lo(b) = least_allocated(() -> Octopus._line_observers(b))
                for _ in 1:2
                    f_sp(blocks); f_lo(blocks)
                end
                # 38,736 B and 26,704 B on ac3fbb2 (two blocks of 41 elements);
                # fixed, 12,064 B -- the 42 elements boxed into the result vector
                # and the result tuple itself (4,928 B), bounded at three times the
                # tuple plus 2 kB, under half the defect -- and 32 B (the vector).
                res_sp = Octopus._strong_strong_physics_line(blocks)
                @testset let strong_strong_physics_line_bytes = f_sp(blocks), line_observers_bytes = f_lo(blocks),
                             result_tuple_bytes = sizeof(typeof(res_sp))
                    @test strong_strong_physics_line_bytes <= 3 * result_tuple_bytes + 2048
                    @test line_observers_bytes <= 256
                end
            end
        end

    finally
        set_global_rng!(seed=0x5eed, method=:philox)
    end
end
@testset "Turn modulation: the one-particle probe verifies the loop per harmonic" begin
    # docs/design/turn_modulation_record.md section 6.1 as the owner planned it
    # (2026-10-15): a 3-harmonic crab cavity, one harmonic at a time carrying a
    # white or pink rule on its phase and, independently drawn, on its strength,
    # then all three; one particle at randomised `initial_offset`, 64 turns, a
    # `MomentObserver` every turn; three comparisons per verification --
    # recording on against off bitwise, modulated against all-`nothing` (the
    # px and pz steps differ from turn 0, py bitwise equal), and the rows
    # predicted from the RECORDED offsets and nominals against the observed
    # rows. The probe is test/turn_modulation_probe.jl, functions only, shared
    # with the two-rank mpiexec child below (one source for the three arms).
    #
    # What the measurements are (phase A from result/crab_noise/S1B, 24/24,
    # record docs/history/turn_modulation_record_2026_10_15.md section 2.2):
    # on the CPU the predicted rows are the kernel's BITWISE -- the host
    # forms the same Float64 operations in the same order with Julia's `sin`
    # and no FMA contraction -- so the pin is 0 ulp, re-anchored on the
    # previous observed row (the naive step difference reads 27-35 ulp of the
    # px kick and up to 4e3 of the pz kick, which is the state's one rounding,
    # not a prediction error). On CUDA the device contracts `i k z + phi` into
    # one FMA and libdevice sin/cos differ from Base by 1 ulp on some inputs
    # (the CPU/CUDA identity testset's header), so each harmonic's term
    # differs by a few ulps of itself: the pin is one state ulp plus 1e-14 of
    # `sum_i |kick_i|` (about 45 ulp of the kick); measured <= 2.0e-16 on px
    # and 0 on pz. The schedule's base seed was chosen so the drawn kinds
    # cover both rules on both slot types; the coverage is asserted, so a
    # schedule that verifies less than it claims fails here by name.
    include(joinpath(pkgdir(Octopus), "test", "turn_modulation_probe.jl"))
    schedule = tm_probe_schedule()
    cov = tm_probe_coverage(schedule)
    @test length(schedule) == 4 && [v.label for v in schedule] == ["H1", "H2", "H3", "ALL"]
    @test cov.single_phase
    @test cov.single_strength
    @test cov.all_both
    turns = tm_probe_turns()

    # The per-field assertions of one verification; `exact` selects the pin.
    function assert_verification(backend, v, r; exact)
        @testset let backend = backend, label = v.label, seed = v.seed, coords = v.coords,
                     phase_kinds = v.phase_kinds, strength_kinds = v.strength_kinds
            @test r !== nothing && r.root
            if r !== nothing && r.root
            @test r.same_start
            @test r.nominal_same
            @test sum(r.counts) == 1
            # 1. recording on against off: nothing in the tracking changes
            @test r.c1.bitwise
            @test r.c1.max_abs == 0.0
            @test r.c1.receipt_identical
            @test r.c1.series_on            # on: every active slot carries 64 entries
            @test r.c1.series_off           # off: the same slots, `series === nothing`
            @test r.c1.nothing_recorded_for_plain
            # 2. the modulation is consumed, from the first turn, on px and pz;
            #    py is untouched (S_Y = 0 stays 0 under the relative factor)
            @test r.c2.px_all
            @test r.c2.px_first == 1
            @test r.c2.pz_all
            @test r.c2.pz_first == 1
            @test r.c2.py_equal
            @test r.c2.receipts == (1, 1, 0)
            @test r.c2.window_ok
            # 3. the recorded values are the ones the element used
            @test r.c3.series_eq_replay     # plan 6.2: the series is the hook's replay, bitwise
            @test r.c3.same_as_read         # turn_value_provenance == read(out, :turn_values)
            @test r.c3.fields_recorded     # the slot groups' nominals are the spec's
            @test r.c3.start_turn == [0]
            @test r.c3.window_turns == [turns]
            @test r.c3.active_nonzero
            @test r.c3.inactive_zero
            @test r.c3.max_dphi > 1.0e-6 && r.c3.max_d > 1.0e-5   # the rules moved something
            for p in (r.c3.mod, r.c3.nom)
                @test p.turns_ok
                @test p.xyz_const
                @test p.py_const
                @test p.dpy_zero
                if exact
                    @test p.px_ulp == 0
                    @test p.pz_ulp == 0
                    @test p.chain_px == 0.0 && p.chain_pz == 0.0
                else
                    @test p.px_excess <= 1.0e-14
                    @test p.pz_excess <= 1.0e-14
                end
            end
            @test r.c3.within
            if r.ref.series_bitwise !== nothing
                @test r.ref.series_bitwise           # host-side draws: identical across backends
                if exact
                    @test r.ref.rows_bitwise         # one particle on one rank folds exactly
                else
                    @test r.ref.rows_max_abs <= 1.0e-17   # the CPU/CUDA identity testset's pin
                end
            end
            @test tm_probe_pass(r)
            end
        end
    end

    # (a) CPU threads: the reference arm; its artifacts are the other arms' reference.
    dir_cpu = mktempdir()
    results_cpu = Dict{String,Any}()
    for v in schedule
        r = tm_probe_verify(v, CPUThreadsExecutionPolicy(), dir_cpu; exact=true)
        results_cpu[v.label] = r
        println(tm_probe_line("cpu", v, r))
        assert_verification("cpu", v, r; exact=true)
    end
    @test all(tm_probe_pass(results_cpu[v.label]) for v in schedule)

    # (b) CUDA: the same schedule on the device; the recorded series is
    # host-side and must be the CPU arm's bit for bit, the rows within the pin.
    if Octopus._HAS_CUDA && Octopus.CUDA.functional()
        dir_cuda = mktempdir()
        for v in schedule
            r = tm_probe_verify(v, CUDAExecutionPolicy(), dir_cuda; exact=false, cpu_ref=dir_cpu)
            println(tm_probe_line("cuda", v, r))
            assert_verification("cuda", v, r; exact=false)
        end
    else
        @test_skip "CUDA device not available -- the probe's CUDA arm skipped"
    end

    # (c) MPI, two ranks: the child runs THIS probe file as a script under the
    # launcher the suite's other MPI sections use, writing per-rank receipt
    # files (the merged stdout drops bytes under load; test/mpi_seam_check.jl)
    # and its artifacts into a directory the parent names; the parent asserts
    # the child's lines AND reads the child's artifacts itself: the moments
    # bitwise against the CPU arm's (one particle on one rank folds exactly)
    # and the recorded series bitwise. Full lane only, like its siblings.
    mpi_arm = @isdefined(_lane_gate) ? _lane_gate("Turn modulation: the one-particle probe, two-rank arm") : true
    if mpi_arm
        launcher = try
            MPICH_jll.mpiexec()
        catch err
            @info "MPICH_jll provided no mpiexec; the probe's MPI arm was NOT exercised" err
            nothing
        end
        if launcher === nothing
            @test_broken false          # visible in the summary, never a silent pass
        else
            child = joinpath(pkgdir(Octopus), "test", "turn_modulation_probe.jl")
            dir_mpi = mktempdir()
            # The child's load path is the parent's own, expanded: under
            # `Pkg.test` that is the test sandbox and @stdlib, exactly the
            # `@:@stdlib` the sibling sections pass; in package mode on a
            # worktree (the stage runner) `@:@stdlib` cannot reach MPI at all,
            # while the parent's stack can.
            cmd = addenv(`$(launcher) -n 2 $(Base.julia_cmd()) --startup-file=no --threads=2 $(child)`,
                         "JULIA_LOAD_PATH" => join(Base.load_path(), Sys.iswindows() ? ";" : ":"),
                         "JULIA_PROJECT" => Base.active_project(),
                         "OCTOPUS_TM_PROBE_DIR" => dir_mpi,
                         "OCTOPUS_TM_PROBE_CPU_REF" => dir_cpu)
            buf = IOBuffer()
            proc = run(pipeline(cmd; stdout=buf, stderr=buf); wait=false)
            waited = wait_or_kill(proc, 1800; label="the turn-modulation probe's MPI child", out=buf)
            raw = String(take!(buf))
            files = [joinpath(dir_mpi, "rank_$(r).txt") for r in 0:1]
            delivered = count(isfile, files)
            receipts = join((isfile(f) ? read(f, String) : "" for f in files), "")
            ran = occursin("TM-PROBE", receipts)
            if !waited.ok && !ran
                @info "the MPI launcher could not run the probe child; the probe's MPI arm was NOT exercised" out=last(raw, 3000)
                @test_broken false
            else
                waited.ok || @info "the probe's MPI child failed" out=last(raw, 4000) receipts=last(receipts, 4000)
                @test waited.ok
                @test delivered == 2
                lines = split(receipts, '\n')
                done = filter(l -> startswith(l, "TM-PROBE-DONE "), lines)
                @test length(done) == 1
                @test occursin(" verifications=4 pass=4/4 coverage=true verdict=PASS", only(done))
                @test count(l -> startswith(l, "TM-PROBE backend=mpi2 "), lines) == 4
                @test !any(l -> startswith(l, "TM-PROBE-FAIL"), lines)
                # One particle, two ranks: exactly one rank holds it (the chunk
                # rule puts a single particle in the LAST chunk, rank 1).
                shards = filter(l -> startswith(l, "TM-PROBE-SHARD "), lines)
                @test length(shards) == 8
                for v in schedule
                    held = [parse(Int, match(r"nlocal=(\d+)", l)[1])
                            for l in shards if occursin(" label=$(v.label) ", l)]
                    @test length(held) == 2 && sum(held) == 1
                    # The parent's own reading of the child's artifacts.
                    for tag in ("mod_a", "mod_b", "nom")
                        p_child = joinpath(dir_mpi, "$(v.label)_$(tag).h5")
                        p_cpu = joinpath(dir_cpu, "$(v.label)_$(tag).h5")
                        @test isfile(p_child)
                        isfile(p_child) || continue
                        @test tm_probe_columns_bitwise(tm_probe_rows(p_child), tm_probe_rows(p_cpu))
                    end
                    rec_child = tm_probe_recorded(joinpath(dir_mpi, "$(v.label)_mod_a.h5"); turns=turns)
                    rec_cpu = tm_probe_recorded(joinpath(dir_cpu, "$(v.label)_mod_a.h5"); turns=turns)
                    @test rec_child.series_present && rec_cpu.series_present
                    @test all(rec_child.dphi .=== rec_cpu.dphi) && all(rec_child.d .=== rec_cpu.d)
                end
            end
        end
    end
end
@testset "Turn modulation: the strong-strong window and receipt" begin
    # 2026-10-13 neighbour audit, U4-1 and U4-2: no strong-strong fixture
    # carried a `TurnTable`, so the two window checks of
    # `_execute_strong_strong_task!` had no regression test (dropping either,
    # or moving them below the artifact prepare, failed nothing). A 3-turn
    # table on a crab cavity nested in beam 2's KEPT-WHOLE sub-line:
    # `execute!(turns=4)` is refused before any turn by an `ArgumentError`
    # naming the table, the slot AND the beam (the same cavity kind may sit in
    # both lines, and the walk's `where` names the element and slot only); the
    # stored turn stays 0, both beams are untouched and no `:turn_values`
    # receipt is recorded (the two diagnostics receipts recorded before the
    # preflight are the pre-existing strong-strong position, U4-3, an owner
    # item). `turns=3` runs and its one receipt lists beam 1's white cavity
    # then beam 2's nested table; the turn past the table is refused again.
    mkb(rng_id, charge, mc2, E0) = begin
        set_global_rng!(seed=5, method=:philox)
        Beam(64, CPUThreadsExecutionPolicy(), Float64;
            beta=(0.55, 0.056, 12.7), alpha=(0.0, 0.0, 0.0),
            emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0, rng_id=rng_id,
            charge=charge, mc2=mc2, E0=E0, npart=1.0e10)
    end
    snap(b) = Tuple(copy(a) for a in coordinate_arrays(b.rep))
    table3 = TurnValue([0.001, 0.002, 0.003]; name="three")
    cav_tab = ThinCrabCavitySpec{1}(394.0e6;strengthX=(2e-3*(1+table3),),phase=(0.,))
    cav_w = ThinCrabCavitySpec{1}(394.0e6;strengthX=(2e-3,),phase=(WhiteNoise(1e-2;rng_id=31),))
    sub = BeamLine("sub", DriftSpec(L=0.1), cav_tab; x_offset=0.0)   # own state: kept whole
    ip = StrongStrongCollision(:ip)
    task = StrongStrongTask((ip, cav_w), (ip, DriftSpec(L=0.2), sub))
    # The table sits inside a `CompositeLine` of beam 2's physics line, which
    # is what makes this the nested case.
    @test [nameof(typeof(e)) for e in Octopus._strong_strong_physics_line(
              Octopus._strong_strong_runtime_blocks(task, 2))] == [:LatticeMagnet, :CompositeLine]
    b1, b2 = mkb(1, -1.0, EMASS_EV, 10.0e9), mkb(2, 1.0, PMASS_EV, 275.0e9)
    s1, s2 = snap(b1), snap(b2)
    audit_bad = ExecutionAudit()
    err_box = Ref{Any}(nothing)
    with_execution_audit(audit_bad) do
        try
            execute!(task, b1, b2; turns=4)
        catch e
            err_box[] = e
        end
    end
    err = err_box[]
    msg = err === nothing ? "" : sprint(showerror, err)
    @test err isa ArgumentError
    @test occursin("three",msg) && occursin("strengthX[1]",msg) && occursin("insufficient",msg)
    @test occursin("beam 2", msg) && !occursin("beam 1", msg)
    @test task.next_turn[] == 0
    @test snap(b1) == s1 && snap(b2) == s2
    @test !any(r -> r.consumer === :turn_values, execution_receipts(audit_bad))
    # The same table in beam 1's line names beam 1.
    task1 = StrongStrongTask((ip, cav_tab), (ip, cav_w))
    err1 = try
        execute!(task1, mkb(1, -1.0, EMASS_EV, 10.0e9), mkb(2, 1.0, PMASS_EV, 275.0e9); turns=4)
        nothing
    catch e
        e
    end
    @test err1 isa ArgumentError
    @test err1 !== nothing && occursin("beam 1", sprint(showerror, err1)) &&
          !occursin("beam 2", sprint(showerror, err1))
    # The window the table serves runs: one receipt, beam 1 then beam 2.
    audit = ExecutionAudit()
    with_execution_audit(audit) do
        execute!(task, b1, b2; turns=3)
    end
    rcpts = filter(r -> r.consumer === :turn_values, execution_receipts(audit))
    @test length(rcpts) == 2
    rc = [r.values for r in rcpts]
    @test [r.beam for r in rc] == [1,2]
    @test [only(r.placements).kind for r in rc] == [:thin_crab_cavity,:thin_crab_cavity]
    @test [only(r.placements).field for r in rc] == ["phase[1]","strengthX[1]"]
    @test [only(r.source_metadata).kind for r in rc] == [:white,:table]
    @test only(rc[2].source_metadata).name == "three" && only(rc[2].source_metadata).rows == 3
    @test all(r->r.first_turn == 0 && r.turns == 3,rc)
    @test task.next_turn[] == 3
    @test snap(b2) != s2
    @test_throws ArgumentError execute!(task, b1, b2; turns=1)
    @test task.next_turn[] == 3
end
@testset "Turn modulation: CPU/CUDA identity and the device conversion" begin
    # 2026-10-12, turn-by-turn modulation stage 1, test 6 of
    # docs/design/turn_modulation.md section 8: the realised sequence and the
    # tracked coordinates agree between backends to the existing near-identity
    # tolerance, and the kernel's element type is the bare cavity (design D8).
    #
    # WHAT IS BITWISE AND WHAT IS NOT, measured on the RTX 4500 Ada, 2026-10-12
    # (the attribution corrected by the 2026-10-13 neighbour audit, U3-4). The
    # realised sequence is drawn on the HOST and shared by both backends, so on
    # the device an `execute!` run equals, TO THE BIT, tracking the hand-realised
    # cavity turn by turn with the same kernel -- the realised element is what
    # the kernel sees. CPU against CUDA is NOT bitwise for this element, from
    # two causes of a few ulps each: the device `sin`/`cos` (libdevice) differ
    # from `Base.sin`/`Base.cos` by one ulp on some inputs (30 and 14 of 1000
    # measured), which is the WHOLE gap of the nominal phase-0 line (there
    # `fma(ikcc, z, 0.0) == ikcc * z` on 1000 of 1000 particles, and the GPU px
    # is reproduced bit for bit by a host evaluation using the device `sin`
    # values); with a nonzero realised phase the device additionally contracts
    # `ikcc * z + phase` into one FMA (GPU px reproduced 1000 of 1000 by
    # fma(theta) plus the device `sin`), and the CrabDispersion element beside
    # it is pure FMA. So the noisy and the nominal lines show the SAME gap --
    # 4.3e-19 on 1e-3-scale coordinates here, 3.4e-21 on px -- i.e. the
    # modulation adds no backend discrepancy of its own. Pinned at an ABSOLUTE
    # 1e-17 (20x headroom at this fixture's coordinate scale; a larger beam
    # needs a larger pin), seven orders inside the contract's
    # atol = rtol = 1e-10, which is also asserted, against a noise effect of
    # 4e-6 on the device.
    #
    # No Octopus method extends `CUDA.cudaconvert` (2026-10-13 neighbour audit,
    # U3-1): `@cuda` converts its arguments through the two-argument
    # `kernel_convert` into `adapt(KernelAdaptor(managed), x)`, so a
    # one-argument `cudaconvert` method is never on the launch path -- the one
    # Octopus had, on `Phase6DRep`, counted 0 calls over six launch paths (bare,
    # backend-tag, fast loop, general loop, device-record aperture, CUDA
    # strong-strong) and CUDA documents the function as not to be extended.
    # Every Octopus conversion is an `Adapt.adapt_structure` method. Host-side,
    # so CI without a GPU runs it.
    if Octopus._HAS_CUDA
        @test all(m -> m.module !== Octopus, methods(Octopus.CUDA.cudaconvert))
    end
    # Any adaptor sees the realized element alone, at every depth a wrapper
    # can sit. The device checks below skip in CI, so this one runs on the host.
    let q = QuadrupoleSpec(;L=0.1,k1=TurnValue([0.2,0.3];nominal=0.1,name="adapt.k1"),x_offset=1e-4)
        task = TrackingTask((q,);policy=CPUThreadsExecutionPolicy(threads=1))
        body = only(Octopus._physics_line(Octopus._runtime_entries(task,Phase6DRep((zeros(2) for _ in 1:6)...))))
        held(x) = occursin("TurnModulated",string(typeof(x)))
        for x in (body,(body,),Octopus.CompositeLine((body,Octopus.CompositeLine((body,)))))
            @test held(x)
            @test !held(Octopus.Adapt.adapt(Array,x))
        end
    end
    if Octopus._HAS_CUDA && Octopus.CUDA.functional()
        n = 512
        host() = Phase6DRep(collect(range(-1.0e-3, 1.0e-3; length=n)), zeros(n),
                            collect(range(0.5e-3, -0.5e-3; length=n)), zeros(n),
                            collect(range(-2.0e-3, 2.0e-3; length=n)), zeros(n))
        device(h) = Phase6DRep((Octopus.CUDA.CuArray(a) for a in coordinate_arrays(h))...)
        identical(d, h) = all(all(Array(x) .=== Array(y))
                              for (x, y) in zip(coordinate_arrays(d), coordinate_arrays(h)))
        maxdiff(d, h) = maximum(maximum(abs.(Array(x) .- Array(y)))
                                for (x, y) in zip(coordinate_arrays(d), coordinate_arrays(h)))
        near(d, h) = all(all(isapprox.(Array(x), Array(y); atol=1.0e-10, rtol=1.0e-10))
                         for (x, y) in zip(coordinate_arrays(d), coordinate_arrays(h)))
        cavity(; kw...) = ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), phase=(0.0,), kw...)
        disp = CrabDispersionSpec{Float64}(zeta1=0.1)
        function run_on(policy, line)
            set_global_rng!(seed=0x5eed, method=:philox)
            rep = policy isa CUDAExecutionPolicy ? device(host()) : host()
            execute!(TrackingTask(line; policy=policy), rep; turns=3)
            Octopus.CUDA.synchronize()
            return rep
        end
        # The hand-realised reference on a backend: the nominal cavity realised by
        # `realize` at each absolute turn and tracked for one turn, no wrapper and
        # no update machinery anywhere.
        function hand_realised(policy, rule)
            set_global_rng!(seed=0x5eed, method=:philox)
            d_rt = compile_runtime(disp)
            rep = policy isa CUDAExecutionPolicy ? device(host()) : host()
            for t in 0:2
                realised = compile_runtime(cavity(phase=(turn_value(rule,t),)))
                track!(rep, (realised, d_rt), 1; policy=policy)
            end
            Octopus.CUDA.synchronize()
            return rep
        end
        nominal_gpu = run_on(CUDAExecutionPolicy(), (cavity(), disp))
        for (kind, rule) in (("white", WhiteNoise(1.0e-2; rng_id=7)),
                             ("table", TurnValue(collect(0.01:0.01:0.10); name="amp")))
            line = (cavity(phase=(rule,)), disp)
            cpu = run_on(CPUThreadsExecutionPolicy(), line)
            gpu = run_on(CUDAExecutionPolicy(), line)
            @testset let rule_kind = kind, gap = maxdiff(gpu, cpu)
                # device run == hand-realised device reference, to the bit (D8)
                @test identical(gpu, hand_realised(CUDAExecutionPolicy(), rule))
                @test identical(cpu, hand_realised(CPUThreadsExecutionPolicy(), rule))
                # CPU vs CUDA: the contract's tolerance and the measured ulp bound
                @test near(gpu, cpu)
                @test gap <= 1.0e-17
                # the noise moved the beam on the device by ten orders more
                @test maxdiff(gpu, nominal_gpu) > 1.0e-7
            end
        end

        # The conversion the launch reaches: `cudaconvert` recurses through the
        # fused tuple with `Adapt.adapt_structure`, and the wrapper adapts to its
        # realised element -- a bare `ThinCrabCavity`, no rule -- at any depth,
        # through the three containers that hold elements.
        w_table = compile_runtime(cavity(phase=(TurnValue([0.1,0.2,0.3];name="table"),)))
        bare = compile_runtime(cavity())
        disp_rt = compile_runtime(disp)
        holds_wrapper(x::TurnModulated) = true
        holds_wrapper(x::Tuple) = any(holds_wrapper, x)
        holds_wrapper(x) = (x isa AbstractArray || x isa AbstractString) ? false :
            isstructtype(typeof(x)) && any(i -> holds_wrapper(getfield(x, i)), 1:fieldcount(typeof(x)))
        @test holds_wrapper((w_table, bare))
        conv = Octopus.CUDA.cudaconvert((w_table, bare))
        @test conv[1] isa Octopus.ThinCrabCavity
        @test conv[1] === w_table.inner
        @test conv[2] === bare
        @test !holds_wrapper(conv)
        eye = ntuple(i -> Float64(i == 1 || i == 5 || i == 9), 9)
        nested = (Octopus.CompositeLine((disp_rt, w_table)),
                  Octopus.RefTilted(w_table, 1.0, 0.0),
                  Octopus.MisalignedElement(w_table, eye, (0.0, 0.0, 0.0), eye, (0.0, 0.0, 0.0)),
                  Octopus.CompositeLine((Octopus.RefTilted(w_table, 1.0, 0.0),)))
        @test holds_wrapper(nested)
        nconv = Octopus.CUDA.cudaconvert(nested)
        @test !holds_wrapper(nconv)
        @test nconv[1] isa Octopus.CompositeLine && nconv[1].ops[2] isa Octopus.ThinCrabCavity
        @test nconv[2] isa Octopus.RefTilted && nconv[2].inner isa Octopus.ThinCrabCavity
        @test nconv[3] isa Octopus.MisalignedElement && nconv[3].inner isa Octopus.ThinCrabCavity
        @test nconv[4] isa Octopus.CompositeLine && nconv[4].ops[1].inner isa Octopus.ThinCrabCavity

        # A noisy cavity inside a kept-whole BeamLine (a CompositeLine): the
        # container conversion reaches the wrapper, the device run equals the
        # flat line's device run to the bit, and both backends agree as above.
        noisy = cavity(phase=(WhiteNoise(1.0e-2; rng_id=7),))
        sub_line = (DriftSpec(L=0.5), BeamLine("in", noisy), DriftSpec(L=0.5))
        flat_line = (DriftSpec(L=0.5), noisy, DriftSpec(L=0.5))
        cpu_sub = run_on(CPUThreadsExecutionPolicy(), sub_line)
        gpu_sub = run_on(CUDAExecutionPolicy(), sub_line)
        @test identical(gpu_sub, run_on(CUDAExecutionPolicy(), flat_line))
        @test near(gpu_sub, cpu_sub)
        @test maxdiff(gpu_sub, cpu_sub) <= 1.0e-17
        @test maxdiff(gpu_sub, run_on(CUDAExecutionPolicy(),
                                      (DriftSpec(L=0.5), BeamLine("in", cavity()), DriftSpec(L=0.5)))) > 1.0e-7

        # NEIGHBOUR PROBE (the container `adapt_structure` methods, 2026-10-12).
        # Before them Adapt's default was the identity for `CompositeLine`, so a
        # kept-whole sub-line carrying a recording aperture's DEVICE record
        # reached the kernel unconverted (a CuArray field inside a kernel
        # argument). It launches now, and the losses and coordinates match the
        # CPU's to the bit (polynomial maps only, no transcendental kick).
        coll(rec) = (compile_runtime(DriftSpec(L=0.5)),
                     compile_runtime(BeamLine("coll", ApertureSpec(shape=:rectangle, x_limit=0.5e-3,
                                                                   y_limit=1.0, name="A", element_id=1,
                                                                   loss_record=rec))))
        cpu_ap = host()
        cpu_rec = LossRecord(["A"], n, cpu_ap)
        track!(cpu_ap, coll(cpu_rec), 2; policy=CPUThreadsExecutionPolicy())
        gpu_ap = device(host())
        gpu_rec = LossRecord(["A"], n, gpu_ap)
        track!(gpu_ap, coll(gpu_rec), 2; policy=CUDAExecutionPolicy())
        Octopus.CUDA.synchronize()
        @test sum(loss_counts(cpu_rec)) > 0
        @test loss_counts(gpu_rec) == loss_counts(cpu_rec)
        @test identical(gpu_ap, cpu_ap)

        # The same recording aperture inside the two FRAME wrappers of a
        # kept-whole line (`MisalignedElement`, `RefTilted`; identity frames,
        # so the polynomial maps stay bitwise). The container methods fixed
        # these two placements in passing -- Adapt's identity default left the
        # device record inside them unconverted as well -- and the probe above
        # covered the kept-whole placement only (2026-10-13 neighbour audit,
        # U3-5; measured losses 500 = 500, coordinates identical). Red with the
        # `MisalignedElement`/`RefTilted` `adapt_structure` methods deleted:
        # the launch fails with a `KernelError` (non-bitstype argument).
        z3 = (0.0, 0.0, 0.0)
        framed = (("MisalignedElement", ap -> Octopus.MisalignedElement(ap, eye, z3, eye, z3)),
                  ("RefTilted", ap -> Octopus.RefTilted(ap, 1.0, 0.0)))
        framed_line(wrap, rec) = (compile_runtime(DriftSpec(L=0.5)),
                                  Octopus.CompositeLine((wrap(compile_runtime(ApertureSpec(
                                      shape=:rectangle, x_limit=0.5e-3, y_limit=1.0, name="A",
                                      element_id=1, loss_record=rec))),)))
        for (frame, wrap) in framed
            cpu_fr = host()
            cpu_frec = LossRecord(["A"], n, cpu_fr)
            track!(cpu_fr, framed_line(wrap, cpu_frec), 2; policy=CPUThreadsExecutionPolicy())
            gpu_fr = device(host())
            gpu_frec = LossRecord(["A"], n, gpu_fr)
            @testset let frame_wrapper = frame
                @test !isbits(framed_line(wrap, gpu_frec))
                @test isbits(Octopus.CUDA.cudaconvert(framed_line(wrap, gpu_frec)))
                track!(gpu_fr, framed_line(wrap, gpu_frec), 2; policy=CUDAExecutionPolicy())
                Octopus.CUDA.synchronize()
                @test sum(loss_counts(cpu_frec)) > 0
                @test loss_counts(gpu_frec) == loss_counts(cpu_frec)
                @test identical(gpu_fr, cpu_fr)
            end
        end
    else
        @test_skip "CUDA device not available"
    end
end

# A nonzero nominal distinct from both actual phases detects a skipped
# refresh just as a different second phase detects caching a single row.
function _tv_chain(T, n, phase)
    cav = ThinCrabCavitySpec{1,T}(394e6; strengthX=(1e-4,),phase=(phase,))
    d = DriftSpec{T}(L=0.002)
    return Tuple(i in (1,div(n,2),n) ? cav : d for i in 1:n)
end
function _tv_coordinates(T,device)
    data = ntuple(i -> T[1e-5*sin(j*0.7+i) for j in 1:17],6)
    Phase6DRep(map(a -> device ? Octopus.CUDA.CuArray(a) : a,data)...)
end
# The refresh of a line short enough to stay one fused tuple on the CPU.
_tv_tuple_refresh_bytes(tv,elems,ctx) = least_allocated(() -> begin
    Octopus._refresh_plan!(tv,nothing,ctx.turn)
    Octopus._segment_update(elems,ctx)
    nothing
end)
function _tv_refresh_bytes(tv,line,ctx)
    return least_allocated(() -> begin
        Octopus._refresh_plan!(tv,nothing,ctx.turn)
        Octopus._refresh_segment!(line,ctx)
        nothing
    end)
end

@testset "Turn values refresh long lines in place with device-ready segments" begin
    O = Octopus
    for device in (false,true)
        if device && !CUDA_TESTS_ACTIVE
            @test_skip "CUDA device not available for turn-value long lines"
            continue
        end
        policy = device ? CUDAExecutionPolicy() : CPUThreadsExecutionPolicy(threads=4)
        for (T,n) in ((Float32,40),(Float32,130),(Float64,300))
            counter = Int[]
            src = TurnValue(i -> (push!(counter,i); 0.1*(i+1)); name="shared",nominal=0.05)
            a,b = _tv_coordinates(T,device),_tv_coordinates(T,device)
            task = TrackingTask(_tv_chain(T,n,src); policy, loss_report=false)
            audit = with_execution_audit(()->execute!(task,a;turns=2))
            @test counter == [0,1]
            receipt = only(r for r in execution_receipts(audit) if r.consumer === :turn_values)
            @test receipt.values.sources == 1 && receipt.values.fills == 2
            for i in 0:1
                fixed = TrackingTask(_tv_chain(T,n,0.1*(i+1));policy,loss_report=false)
                execute!(fixed,b;start_turn=i)
                @test O._turn_plan(fixed) === nothing
                @test !O._line_needs_refresh(typeof(O._physics_line(fixed.runtime_entries_cache[][1])))
            end
            @test map(Array,coordinate_arrays(a)) == map(Array,coordinate_arrays(b))
            # Use an ordinary table for the allocation check. The instrumented
            # function above deliberately writes to a growing counter.
            v = TurnProgram([0.1,0.2])
            probe = TrackingTask(_tv_chain(T,n,v);policy,loss_report=false)
            elems = O._physics_line(O._runtime_entries(probe,a))
            ctx = TrackingContext(turn=1)
            if device || n > O._HOST_FUSION_LIMIT
                line = O._prepare_segment(a,elems,O._resolve_execution_policy(policy,a),ctx)
                @test _tv_refresh_bytes(O._turn_plan(probe),line,ctx) == 0
                if device
                    @test all(isbits(p.ready.ops) for p in line.pieces)
                    @test all(!O._line_needs_refresh(typeof(p.ready.ops)) for p in line.pieces)
                    @test first(first(line.pieces).ready.ops).phase[1] === T(0.2)
                end
            else
                @test _tv_tuple_refresh_bytes(O._turn_plan(probe),elems,ctx) == 0
            end
        end
    end
end

@testset "Turn values share one row per strong-strong beam across collisions" begin
    O = Octopus
    set_global_rng!(seed=5,method=:philox)
    policy = CPUThreadsExecutionPolicy(threads=4)
    fresh(id,q,m,E) = Beam(64,policy,Float64; rng_id=id,charge=q,mc2=m,E0=E,
                             emit=(1e-8,1e-9,1e-4),npart=1e10)
    beams() = (fresh(1,-1.,EMASS_EV,1e10),fresh(2,1.,PMASS_EV,275e9))
    snap(bs) = map(b->map(Array,coordinate_arrays(b)), bs)
    ip = StrongStrongCollision(:tv)
    cav(x) = ThinCrabCavitySpec{1}(394e6;strengthX=(1e-4,),phase=(x,))
    build(x,y) = StrongStrongTask((cav(x),ip,cav(x)),(ip,cav(y));policy,loss_report=false)
    a, b = beams(), beams()
    bad = build(TURN,TurnValue([1.0];name="short"))
    initial = snap(a)
    @test_throws "short" execute!(bad,a...;turns=2)
    @test snap(a) == initial
    seen = Int[]
    x = TurnValue(n -> (push!(seen,n); n*0.1);name="joint",nominal=0.01)
    task = build(x, 0.2 + 0.1*TURN)
    audit = with_execution_audit(()->execute!(task,a...;turns=2))
    @test seen == [0,1]
    @test [r.values.beam for r in execution_receipts(audit) if r.consumer === :turn_values] == [1,2]
    for n in 0:1
        execute!(build(0.1*n,0.2+0.1*n),b...;start_turn=n)
    end
    @test snap(a) == snap(b)
end

@testset "Turn values track live Gaussian covariance with mixed CUDA segments" begin
    if !CUDA_TESTS_ACTIVE
        @test_skip "CUDA device not available for dynamic Gaussian covariance"
    else
        for T in (Float32,Float64), n in (4,6)
            policy = CUDAExecutionPolicy()
            function line(x)
                cov = Matrix{Any}(Matrix{T}(I,n,n))
                cov[1,3] = cov[3,1] = x
                n == 6 && (cov[2,5] = cov[5,2] = x)
                g = GaussianStrongBeamSpec{T}(; kbb=1e-9, covariance=cov, ns=3,
                                                sigz=n == 4 ? 0.01 : nothing)
                c = ThinCrabCavitySpec{1,T}(394e6;strengthX=(1e-4,),phase=(x,))
                return (c,g,c)
            end
            a,b = _tv_coordinates(T,true),_tv_coordinates(T,true)
            t = TrackingTask(line(TurnValue([0.0,0.013];name="rho"));policy,loss_report=false)
            execute!(t,a;turns=2)
            for (i,x) in enumerate((0.0,0.013))
                execute!(TrackingTask(line(x);policy,loss_report=false), b;start_turn=i-1)
            end
            @test map(Array,coordinate_arrays(a)) == map(Array,coordinate_arrays(b))
        end
    end
end

@testset "Lifted CUDA frames refresh cavities alongside strong beams" begin
    if !CUDA_TESTS_ACTIVE
        @test_skip "CUDA device not available for lifted turn values"
    else
        function tracked(phase)
            g = GaussianStrongBeamSpec(;kbb=1e-9,beta=(1.,2.),sigma=(1e-3,1e-3),ns=1,sigz=0.01)
            c = ThinCrabCavitySpec{1}(394e6; strengthX=(0.001,),phase=(phase,))
            group = BeamLine("G",g,c; x_offset=1e-6)
            rep = _tv_coordinates(Float64,true)
            execute!(TrackingTask((group,);policy=CUDAExecutionPolicy(),loss_report=false),rep)
            return map(Array,coordinate_arrays(rep))
        end
        actual = tracked(TurnValue([0.4]; name="lifted"))
        @test actual == tracked(0.4)
        @test actual != tracked(0.0)
    end
end

@testset "A task rejects an unbound runtime turn cell" begin
    v = TurnValue([0.4]; name="phase")
    w = compile_runtime(ThinCrabCavitySpec{1}(394e6; strengthX=(0.001,),phase=(v,)))
    @test w.inner === w.base
    for op in (w, Octopus.RefTilted(w,1.,0.), Octopus.CompositeLine((w,)))
        t = TrackingTask((op,);policy=CPUThreadsExecutionPolicy(threads=1),loss_report=false)
        @test_throws "turn values" execute!(t,_tv_coordinates(Float64,false))
    end
end
@testset "Wrapped Gaussian covariance and preflight matrix" begin
    O = Octopus
    if !CUDA_TESTS_ACTIVE
        @test_skip "CUDA device not available for wrapped Gaussian covariance"
    else
    for T in (Float32,Float64)
        policy = CUDAExecutionPolicy()
        function g(x;wrapped=true)
            cov = Matrix{Any}(Matrix{T}(I,6,6))
            cov[1,3] = cov[3,1] = x
            cov[2,5] = cov[5,2] = x
            GaussianStrongBeamSpec{T}(;kbb=1e-9,covariance=cov,ns=3,x_offset=wrapped ? T(1e-6) : zero(T))
        end
        src=TurnValue([0.0,0.013];name="rho")
        a,b = _tv_coordinates(T,true),_tv_coordinates(T,true)
        execute!(TrackingTask((g(src),);policy,loss_report=false),a;turns=2)
        for (i,x) in enumerate((0.0,0.013))
            execute!(TrackingTask((g(x),);policy,loss_report=false),b;start_turn=i-1)
        end
        @test map(Array,coordinate_arrays(a)) == map(Array,coordinate_arrays(b))
        rep = _tv_coordinates(T,true)
        e = compile_runtime(g(src;wrapped=false))
        w = compile_runtime(g(src))
        beams = O._collect_strong_beams!(Any[],w)
        @test O._cuda_coupling_cases(e) == O._cuda_coupling_cases(beams) == (false,true)
        @test O._cuda_coupling_cases(vcat(beams,beams)) === (nothing,)
        for tag in O._cuda_coupling_cases(e)
            kernel,args,ws = O._cuda_strong_beam_kernel(rep,e,1,tag)
            kw,_,_,view,_ = O._cuda_wrapped_strong_beam_kernel(rep,w,TrackingContext(),beams,tag)
            @test args[12] isa StrongTransverseMoments{T,tag}
            @test view.inner.thin.moments isa StrongTransverseMoments{T,tag}
        end
    end
    end
end

@testset "Turn source receipts and field guards follow the consumer" begin
    O = Octopus
    v = TurnValue(Float32[0.1,0.2]; name="sample", nominal=0.05)
    p = TurnProgram([0.1,0.3]; name="ramp", start_turn=1)
    f = TurnValue(i->i/100; name="phase", nominal=0.01)
    spec = ThinCrabCavitySpec{1}(394e6; strengthX=(0.001,), phase=(v+p+f+TURN,))
    t = TrackingTask((spec,); policy=CPUThreadsExecutionPolicy(threads=1),loss_report=false)
    audit = with_execution_audit(()->execute!(t,_tv_coordinates(Float64,false);turns=2))
    rr = only(r for r in execution_receipts(audit) if r.consumer === :turn_values).values
    md = Dict(s.kind=>s for s in rr.source_metadata)
    @test keys(md) == Set((:table,:program,:function,:turn))
    @test md[:table].input_type === Float32 && md[:table].rows == 2
    @test md[:table].nominal == (0.05,) && md[:table].sha256 == v.source.digest
    @test md[:program].hold === :ends && md[:program].start_turn == 1
    @test md[:function].name == "phase" && md[:function].nominal == (0.01,)
    @test_throws "tracking_method" compile_runtime(ElementSpec{:thin_rf_cavity}(; tracking_method=TURN))
    @test_throws "L" TrackingTask((ThinRFCavitySpec(4e8;strength=.01,gamma0=3.,L=TURN),))
    @test_throws "phase" O._check_turn_readers(spec,IdDict{Any,Int}(),"cavity")
    for T in registered_element_specs()
        k = kind(T)
        meta = O.ELEMENT_META_BY_KIND[k]
        sample = example_spec(T)
        for (key,param) in pairs(meta.parameters)
            declared = param.type
            if declared === Bool || (declared isa Type && declared <: Integer) ||
               key in (:L,:harmon,:tracking_method,:misalign_convention)
                @test !O._turn_field_allowed(sample,key)
            end
        end
    end
end

# T1 starts from every registry declaration. A missing method must fail
# coverage even when the other methods all reproduce their inputs.
function _tv_fields!(seen,spec)
    for (k,v) in params(spec)
        Octopus._has_turn_value(v) || continue
        k in Octopus._TURN_RECORD_KEYS && continue
        push!(seen,(kind(spec),k))
        v isa ElementSpec && _tv_fields!(seen,v)
    end
    if kind(spec) === :gaussian_strong_beam && hasparam(spec,:_turn_inputs)
        input = param(spec,:_turn_inputs)
        for (k,v) in pairs(input)
            Octopus._has_turn_value(v) || continue
            if k in (:beta,:alpha,:sigma) || (k === :covariance && size(v) == (4,4))
                push!(seen,(kind(spec.thin),k))
            elseif k === :covariance
                push!(seen,(kind(spec),k))
            end
        end
    end
end
function _tv_physics(x)
    if x isa Union{Octopus.GaussianStrongBeam,Octopus.ThinStrongBeam,Octopus.StrongTransverseMoments}
        return map(k->_tv_physics(getfield(x,k)),fieldnames(typeof(x)))
    end
    return x
end

# Construction inputs, independent of the turn realisers and their method table.
# Give different values to neighbours so that a swapped pair cannot pass.
function _tv_more_cases(replay, T)
    O = Octopus
    for S in registered_element_specs()
        meta = element_meta(S)
        ctor = meta.friendly_constructor
        k = meta.kind
        thick = meta.runtime_type === O.LatticeMagnet
        thin = meta.runtime_type === O.ThinMultipole
        if thick
            replay(q -> ctor(; numeric_type=T, L=0.2, b0=q, kn=(0.,2q), ks=(3q,4q),
                  wedge_coeff=(5q,6q), e1=7q, e2=8q, hface1=9q, hface2=10q,
                  fint1=11q, fint2=12q, hgap1=13q, hgap2=14q, va=15q, vs=16q,
                  fringe=:all, bend_fringe=true))
        elseif thin
            if haskey(meta.parameters, :knl)
                replay(q -> ctor(; numeric_type=T, knl=(q,2q),ksl=(3q,4q)))
            else
                kicks = filter(in((:hkick,:vkick)),keys(meta.parameters))
                replay(q -> ctor(; numeric_type=T, (key => (key === :hkick ? q : -q) for key in kicks)...))
            end
        end
        if haskey(O._FOLDED_NAMED_STRENGTHS,k)
            aliases = O._FOLDED_NAMED_STRENGTHS[k]
            isempty(aliases) && continue
            lengths = thin ? (;) : (; L=0.2)
            fields = Tuple(sym for (n,s,i) in aliases for sym in (n,s))
            replay(q -> ctor(;numeric_type=T, lengths...,
                       (key => j*q for (j,key) in enumerate(fields))...),fields)
        end
    end
    replay(q -> SolenoidSpec{T}(;L=0.2, ks=q, kn=(2q,3q), kskew=(4q,5q)))
    replay(q -> CorrectorSpec{T}(;L=0.2, hkick=q, vkick=-q, nst=3, integrator_order=4))
    replay(q -> ApertureSpec{T}(; shape=:ellipse, x_limit=q, y_limit=2q, dx=-q, dy=-2q))
    replay(q -> PatchSpec{T}(; angle_y=0.01, t_offset=q))
    replay(q -> LorentzBoostSpec{T}(q))
    replay(q -> RevLorentzBoostSpec{T}(q))
    replay(q -> CrabDispersionSpec{T}(;zeta1=q,zeta2=2q,zeta3=3q,zeta4=4q))
    replay(q -> MomentumDispersionSpec{T}(;eta1=q,eta2=2q,eta3=3q,eta4=4q))
    replay(q -> XYCouplingSpec{T}(;r1=q,r2=2q,r3=3q,r4=4q))
    replay(q -> ChromaticityKickSpec{T}(;xi=(q,-q),beta=(1+q,2+q),alpha=(2q,3q),
        zeta=(4q,5q,6q,7q),eta=(8q,9q,10q,11q),R=(12q,13q,14q,15q)))
    replay(q -> LumpedRadSpec{T}(;damping_turns=(100+q,200+q,300+q),beta=(1+q,2+q,3+q),
        alpha=(q,2q,3q),emit=(4q,5q,6q),zeta=(7q,8q,9q,10q),eta=(11q,12q,13q,14q),
        R=(15q,16q,17q,18q),rng_id=61027))
    replay(q -> ThinAcceleratingCavitySpec{T}(4e8*(1+q); gamma0=3+q, strength=q, phase=2q))
    replay(q -> ThinAcceleratingCavitySpec{T}(4e8; voltage=1e6*q, charge=1+q,
                                              mc2=1e8*(1+2q), e0=2e9*(1+3q)))
end

# Bind independently for each numeric reference. A drift makes the ring
# cavity's survey term nonzero even for a zero-length kick. Requesting
# entries without a beam keeps the strong-beam factors in the test scope
# and the apertures kill-only. Recording apertures have a separate test.
function _tv_bound(spec, T)
    task = TrackingTask((DriftSpec{T}(L=100.0),spec); loss_report=false)
    op = last(Octopus._physics_line(Octopus._runtime_entries(task)))
    return op, Octopus._turn_plan(task)
end

function _tv_replay!(seen,T,x,make,aliases=())
    O = Octopus
    spec = make(x)
    k = kind(spec)
    @testset let precision=T, element_kind=k, folded=aliases
        op, plan = _tv_bound(spec,T)
        nominal, no_plan = _tv_bound(make(0.01),T)
        want, plain = _tv_bound(make(0.013),T)
        @test no_plan === plain === nothing
        @test plan !== nothing && length(plan.bindings) == 1
        current() = _tv_physics(O._turn_numeric(op isa TurnModulated ? op.dependence.value : op))
        @test isequal(current(),_tv_physics(nominal))
        @test !isequal(_tv_physics(nominal),_tv_physics(want))
        O._turn_window!(plan,0,1)
        try
            O._refresh_plan!(plan,nothing,0)
            @test isequal(current(),_tv_physics(want))
            @test plan.fills[] == 1
            # Carry this same sweep through the actual recorder. The
            # source column must reproduce the numeric input of the
            # independent construction above, even for folded fields.
            layout = O._turn_layout((plan,))
            art = RunArtifact(;storage=:memory,record_turn_values=true)
            O.prepare_run_artifact!(art,String[],0,1;turn_values=layout.header)
            try
                O.commit_run_artifact!(art)
                art.current_turn = 0
                O._record_turn_values!(art,0,layout)
            finally
                O.finalize_run_artifact!(art)
            end
            saved = only(turn_value_provenance(art))
            @test only(saved.values) === 0.013
            @test !isempty(saved.placements) && allunique(saved.field_labels)
            @test all(p -> p.index == 2 && p.beam == 1 && p.kind === k &&
                           p.source_ids == (1,), saved.placements)
            @test all(j -> saved.fields[1,j] === O._turn_read(layout.fields[j]),eachindex(layout.fields))
            @test all(isfinite,saved.fields)
            close(art.image)
        finally
            O._restore_plan!(plan)
        end
        @test isequal(current(),_tv_physics(nominal))
        _tv_fields!(seen,spec)
        # A named multipole disappears in the constructor. Give credit
        # only after checking the slot and the direction it moved in.
        if !isempty(aliases)
            normal, skew = get(O._FOLDED_TUPLE_KEYS,k,(:kn,:ks))
            for (n,s,i) in O._FOLDED_NAMED_STRENGTHS[k], (alias,field) in ((n,normal),(s,skew))
                index = findfirst(==(alias),aliases)
                @test index !== nothing
                @test O._has_turn_value(param(spec,field)[i+1])
                @test turn_value(param(spec,field)[i+1],0) == index*0.013
                push!(seen,(k,alias))
            end
        end
    end
end

# Compare the live entry with the numeric constructor, dropping storage
# and disabled faces only. Include every member of both composed frames.
function _tv_map(x)
    O = Octopus
    x isa TurnModulated && return _tv_map(x.inner)
    x isa O.CompositeLine && return map(_tv_map,x.ops)
    if x isa O.MisalignedElement
        body = _tv_map(x.inner)
        return x.active === false ? body : (body,x.qin,x.oin,x.qout,x.oout)
    elseif x isa O.RefTilted
        body = _tv_map(x.inner)
        return x.active === false ? body : (body,x.c,x.s)
    end
    return _tv_physics(O._turn_numeric(x))
end

function _tv_frame_cases!(seen,T)
    O = Octopus
    drive = TurnValue([0.,0.0002,-0.0001]; nominal=3e-5, name="motion")
    for S in registered_element_specs()
        k = kind(S)
        prototype = example_spec(S)
        keys = filter(key -> parameter_schema(S)[key].type === Real,O._PLACEMENT_PARAM_KEYS)
        permitted = !O._requires_tracking_task(prototype) && element_meta(S).stored_kernel_of === nothing
        @test all(key -> O._turn_field_allowed(prototype,key) == permitted,keys)
        permitted || continue
        function build(q)
            spec = O._cross_backend_in_precision(deepcopy(prototype),T)
            for (i,key) in pairs(keys)
                set_param!(spec,key,i*q)
            end
            return spec
        end
        @testset let frame_kind=k, precision=T
            op,plan = _tv_bound(build(drive),T)
            @test op isa TurnModulated
            @test isequal(_tv_map(op),_tv_map(first(_tv_bound(build(3e-5),T))))
            @test only(plan.row.sources) === drive.source
            @test Set(c.field for c in plan.columns) == Set(string.(keys))
            O._turn_window!(plan,0,3)
            try
                for n in 0:2
                    O._refresh_plan!(plan,nothing,n)
                    got = O._update(op,TrackingContext(turn=n))
                    want,_ = _tv_bound(build(turn_value(drive,n)),T)
                    @test isequal(_tv_map(got),_tv_map(want))
                    @test typeof(got) === typeof(op)
                end
            finally
                O._restore_plan!(plan)
            end
            @test isequal(_tv_map(O._update(op,TrackingContext())),_tv_map(op))
            union!(seen,((k,key) for key in keys))
        end
    end
end

@testset "Turn realisers reproduce every registered physical field after task binding" begin
    O = Octopus
    expected = Set{Tuple{Symbol,Symbol}}()
    for T in registered_element_specs()
        spec = example_spec(T)
        for key in keys(parameter_schema(T))
            O._turn_field_allowed(spec,key) && push!(expected,(kind(spec),key))
        end
        # Includes construction-only aliases, e.g. a solenoid's skew strengths.
        for (n,s,_) in get(O._FOLDED_NAMED_STRENGTHS,kind(spec),())
            push!(expected,(kind(spec),n),(kind(spec),s))
        end
        if any(t -> first(t) === kind(spec) && !(last(t) in O._PLACEMENT_PARAM_KEYS),expected)
            @test !isempty(methods(O._turn_realiser,Tuple{Any,T,Any,Any,Any}))
        end
    end
    @test !isempty(expected)
    for T in (Float32,Float64)
        seen = Set{Tuple{Symbol,Symbol}}()
        x = TurnValue([0.013];name="input",nominal=0.01)
        factors = O._strong_beam_factors(Beam(17,CPUThreadsExecutionPolicy(),T;
            reference=ReferenceParticle(:proton;E0=2.5e9),npart=1e10,rng_id=61023))
        replay(make,aliases=()) = _tv_replay!(seen,T,x,make,aliases)
        _tv_more_cases(replay,T)
        _tv_frame_cases!(seen,T)
        Base.ScopedValues.with(O._STRONG_BEAM_FACTORS=>factors) do
            for ctor in (ThinRFCavitySpec{T},RFCavitySpec{T},CrabCavitySpec{T})
                kicks(q) = ctor === CrabCavitySpec{T} ? (;strengthX=q,strengthY=-q) : (;strength=q)
                volts(q) = ctor === CrabCavitySpec{T} ? (;voltageX=q,voltageY=-q) : (;voltage=q)
                replay(q -> ctor(; frequency=4e8*(1+q),phase=q,gamma0=3+q,kicks(q)...))
                replay(q -> ctor(; frequency=4e8,charge=1+q,mc2=1e8*(1+q),e0=2e9*(1+q),volts(q)...))
            end
            replay(q -> ThinCrabCavitySpec{1,T}(4e8*(1+q);phase=(q,),strengthX=(q,),strengthY=(-q,)))
            replay(q -> Linear6DSpec{T}(; matrix=ntuple(i->i==2 ? q : i%7 == 1 ? 1.0 : 0.0,36)))
            replay(q -> Linear6DSpec{T}(; beta1=(q,1.,2.),beta2=(1.,q,2.),alpha1=(q,0.,0.),alpha2=(0.,q,0.),
                      dmu=(q,0.2,0.3),eta1=(q,0.,0.,0.),eta2=(0.,q,0.,0.),zeta1=(q,0.,0.,0.),
                      zeta2=(0.,q,0.,0.),R1=(q,0.,0.,0.),R2=(0.,q,0.,0.)))
            replay(q -> GaussianStrongBeamSpec{T}(;charge=-1+q,npart=q*1e10,beta=(1+q,2.),
                alpha=(q,0.),sigma=(q,0.002),ns=3,sigz=q,slice_width=q,slice_method=:equal_width))
            replay(q -> GaussianStrongBeamSpec{T}(;thin=O._thin_strong_beam_spec(T; charge=-1+q,
                npart=q*1e10,beta=(1.,2.),sigma=(0.001,0.002)),ns=1))
            for n in (4,6)
                replay() do q
                    cov = Matrix{Any}(Matrix{T}(I,n,n))
                    cov[1,3] = cov[3,1] = q
                    GaussianStrongBeamSpec{T}(;kbb=1e-9,covariance=cov,ns=3,sigz=n==4 ? 0.01 : nothing)
                end
            end
            replay() do q
                spec = GaussianStrongBeamSpec{T}(; kbb=q,klum=q,beta=(1.,2.),sigma=(0.001,0.002),
                    center=(q,0.,0.),angle=(q,0.,0.),curvature=(q,0.,0.),ns=2,
                    slice_center=(-q,q),slice_weight=(q,1-q))
                for key in (:slice_hoffset,:slice_voffset,:slice_pxoffset,:slice_pyoffset)
                    set_param!(spec,key,(-q,q))
                end
                spec
            end
        end
        @test setdiff(expected,seen) == Set()
        @test setdiff(seen,expected) == Set()
    end
end

@testset "A moving aperture keeps its task record and placement through turn refresh" begin
    for device in (false,true)
        if device && !CUDA_TESTS_ACTIVE
            @test_skip "CUDA unavailable for a moving recording aperture"
            continue
        end
        policy = device ? CUDAExecutionPolicy() : CPUThreadsExecutionPolicy(threads=4)
        for T in (Float32,Float64), record_rows in (true,false)
            art = record_rows ? RunArtifact(;storage=:memory) : nothing
            limit = TurnValue([0.003,0.001];nominal=0.004,name="gap")
            a = ApertureSpec{T}(;x_limit=limit, name="jaw",ref_tilt=0.01, x_offset=limit*0.01)
            line = (ApertureSpec{T}(;x_limit=1.), BeamLine("C",a;x_offset=1e-6))
            task = TrackingTask(line;policy,artifact=art,loss_report=false)
            data = (T[1e-4,2e-3],ntuple(i -> zeros(T,2),5)...)
            rep = Phase6DRep(map(v -> device ? Octopus.CUDA.CuArray(v) : copy(v),data)...)
            audit = with_execution_audit(() -> execute!(task,rep;turns=2))
            binding = only(r.values for r in execution_receipts(audit) if r.consumer === :tracking_line_binding)
            @test binding.apertures == 2 && binding.loss_rows == record_rows
            rec = loss_record(task)
            @test loss_counts(rec) == [0,1]
            @test all(v -> isfinite(v[1]) && isnan(v[2]),map(Array,coordinate_arrays(rep)))
            if record_rows
                @test loss_records(rec).element_id == [2]
                @test loss_records(rec).turn == [1]
            end
        end
    end
end

@testset "Invalid turn inputs stop before tracking and leave a nominal cell" begin
    for T in (Float32,Float64)
        source = TurnValue([0.01,-1.0]; name="limits",nominal=0.02)
        jaw = ApertureSpec{T}(;x_limit=source, name="jaw")
        corrector = CorrectorSpec{T}(;L=0.03,hkick=source*1e-3)
        task = TrackingTask((corrector,jaw);policy=CPUThreadsExecutionPolicy(threads=4),loss_report=false)
        a,b = _tv_coordinates(T,false),_tv_coordinates(T,false)
        err = try
            execute!(task,a;turns=2)
            nothing
        catch e
            e
        end
        @test err isa ArgumentError
        @test all(key -> occursin(key,sprint(showerror,err)), ("jaw","x_limit","turn 1"))
        execute!(TrackingTask((CorrectorSpec{T}(;L=0.03,hkick=0.01*1e-3),ApertureSpec{T}(;x_limit=0.01));
                 policy=CPUThreadsExecutionPolicy(threads=1),loss_report=false),b)
        @test coordinate_arrays(a) == coordinate_arrays(b)
        @test task.next_turn[] == 0
        @test all(binding -> binding.cell.value === binding.base,Octopus._turn_plan(task).bindings)
    end
    @test_throws "x_limit" compile_runtime(ApertureSpec(;x_limit=TURN,alive=(args...)->true))
    @test_throws "hkick" execute!(TrackingTask((CorrectorSpec{Float32}(hkick=TurnValue([1e60];name="over")),)),
                                  _tv_coordinates(Float32,false))
end

@testset "Survey inputs remain fixed while physical offsets and kicks can move" begin
    O = Octopus
    v = TurnValue([0.2];name="angle",nominal=0.1)
    for s in (DriftSpec(L=1.,h=v),SBendSpec(L=1.,angle=v),SolenoidSpec(L=1.,h=v))
        @test_throws "survey" compile_runtime(s)
    end
    for key in (:dx,:dy,:dz,:angle_x,:angle_y,:angle_s)
        @test_throws "patch.$key" compile_runtime(PatchSpec(; key=>v))
    end
    for key in O._TURN_FRAME_KEYS
        @test_throws string(key) compile_runtime(PhaseSpaceResetSpec(;key=>v))
    end
    @test_throws "misalign_convention" compile_runtime(DriftSpec(;L=1.,misalign_convention=v))
    for key in (:nst,:integrator_order,:fringe,:curved_order)
        @test_throws "$key" compile_runtime(QuadrupoleSpec(; L=0.2,k1=0.1,key=>v))
    end
    @test !O._turn_field_allowed(BeamLine("R",DriftSpec(L=1.)),:entries)
    # A new field on a kind with no implementation still takes the named
    # missing-realiser path, even after every current kind is covered.
    @test_throws "marker M (strength) has no typed turn realiser" O._bind_turn_request(
        MarkerSpec(name="M"), (dynamic=true,fields=[:strength]), compile_runtime(MarkerSpec()))
end

@testset "Turn values in shared placements, folded strengths and machine overrides" begin
    for T in (Float32,Float64)
        table = TurnValue([0.2,0.0,-0.3]; name="gradient",nominal=0.1)
        separate = TurnValue([0.2,0.0,-0.3]; name="gradient",nominal=0.1)
        q = QuadrupoleSpec{T}(;name="Q",L=0.3,k1=table)
        original = Lattice(BeamLine("R",q,q,ThinQuadrupoleSpec{T}(;k1l=separate));eltype=T)
        derived = with_overrides(original,"R/Q[2]" => (kn=(0.,-table),))
        @test_throws "folded" with_overrides(original,"R/Q[2]" => (k1=-table,))
        tables = Dict{String,Any}()
        saved = machine_toml(Machine(derived),tables)
        loaded = parse_machine(saved;tables)[:R]
        @test machine_toml(Machine(loaded)) == saved
        @test line_entries(original)[2].kn[2].source === table.source
        a,b = _tv_coordinates(T,false),_tv_coordinates(T,false)
        task = TrackingTask(loaded; policy=CPUThreadsExecutionPolicy(threads=4),loss_report=false)
        for (i,k) in enumerate((0.2,0.0,-0.3))
            audit = with_execution_audit(() -> execute!(task,a))
            row = only(r.values for r in execution_receipts(audit) if r.consumer === :turn_values)
            @test row.sources == 2 && row.first_turn == i-1 && row.fills == 1
            line = (QuadrupoleSpec{T}(L=0.3,k1=k),QuadrupoleSpec{T}(L=0.3,k1=-k),
                    ThinQuadrupoleSpec{T}(k1l=k))
            execute!(TrackingTask(line;policy=CPUThreadsExecutionPolicy(threads=1),loss_report=false),b)
            @test coordinate_arrays(a) == coordinate_arrays(b)
        end
    end
end

@testset "Aperture nominal limits are checked in the element precision" begin
    for key in (:x_limit,:y_limit)
        for width in (1e-50,TurnValue([0.1];nominal=1e-50,name="jaw"))
            @test_throws "$key" compile_runtime(ApertureSpec{Float32}(;key=>width))
        end
    end
    offset = TurnValue([0.];nominal=1e60,name="offset")
    @test_throws "dx" compile_runtime(ApertureSpec{Float32}(;dx=offset))
end

@testset "The rounding reader sees the nominal magnet in its placement" begin
    O = Octopus
    for T in (Float32,Float64)
        lens(q) = QuadrupoleSpec{T}(;L=0.5,k1=q,x_offset=3e-4,ref_tilt=0.02)
        fixed = compile_runtime(lens(0.2))
        actual = compile_runtime(lens(TurnValue([0.];nominal=0.2,name="strength")))
        @test O._rounding_magnets((actual,)) == [actual]
        @test O._survival_magnet(actual) === O._survival_magnet(fixed)
        @test O._lattice_survival_exempt(actual) == O._lattice_survival_exempt(fixed)
        @test O._lattice_survives(actual,2) == O._lattice_survives(fixed,2)
    end
end

@testset "Mixed turn inputs behind a frame reach the CPU and CUDA tracking segments" begin
    set_global_rng!(seed=20261220,method=:philox)
    id = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)
    for device in (false,true)
        if device && !CUDA_TESTS_ACTIVE
            @test_skip "CUDA unavailable for mixed turn inputs"
            continue
        end
        policy = device ? CUDAExecutionPolicy() : CPUThreadsExecutionPolicy(threads=4)
        for T in (Float32,Float64)
            function line(q)
                # One fixed nonzero coefficient keeps both multipole
                # runtimes on the same route as the numeric replay.
                frame = BeamLine("arc", QuadrupoleSpec{T}(L=0.1,k1=q,k1s=0.01),
                    CorrectorSpec{T}(L=0.2,hkick=1e-5*q),
                    ThinMultipoleSpec{T}(k2l=q,k1l=-0.01),
                    SolenoidSpec{T}(L=0.05,ks=q); tilt=0.02)
                return (frame, LorentzBoostSpec{T}(q), RevLorentzBoostSpec{T}(q),
                    PatchSpec{T}(t_offset=1e-6*q), KickerSpec{T}(hkick=1e-4*q,vkick=-1e-4*q),
                    CrabDispersionSpec{T}(zeta1=q), MomentumDispersionSpec{T}(eta3=q),
                    XYCouplingSpec{T}(r2=q), ChromaticityKickSpec{T}(xi=(q,0.2),beta=(1.,2.)),
                    LumpedRadSpec{T}(damping_turns=(50,60,70+q), emit=(1e-9,2e-9,1e-8),rng_id=id))
            end
            q = TurnValue([0.02,-0.03];name="motion",nominal=0.01)
            a,b = _tv_coordinates(T,device),_tv_coordinates(T,device)
            task = TrackingTask(line(q); policy,loss_report=false)
            audit = with_execution_audit(()->execute!(task,a;turns=2))
            row = only(r for r in execution_receipts(audit) if r.consumer === :turn_values)
            @test row.values.sources == 1 && row.values.fills == 2
            @test row.backend === (device ? CUDABackend : CPUThreadsBackend)
            for (turn,v) in enumerate((0.02,-0.03))
                execute!(TrackingTask(line(v);policy,loss_report=false),b;start_turn=turn-1)
            end
            @test all(v->all(isfinite,v),map(Array,coordinate_arrays(a)))
            @test map(Array,coordinate_arrays(a)) == map(Array,coordinate_arrays(b))
        end
    end
end

@testset "A turn source cannot select a radiation flag or claim a stream" begin
    before = Octopus._GLOBAL_RNG_ID_COUNTER[]
    for key in (:is_damping,:is_excitation)
        @test_throws string(key) LumpedRadSpec(;damping_turns=(1.,2.,3.),key=>TURN)
    end
    @test Octopus._GLOBAL_RNG_ID_COUNTER[] == before
end

@testset "Placement paths and actual source consumers survive a nested compile" begin
    O = Octopus
    function columns(line)
        task = TrackingTask(line)
        O._runtime_entries(task)
        return O._turn_plan(task).columns
    end
    c = ThinCrabCavitySpec{1}(394e6;name="C",strengthX=(1e-4,),phase=(TURN,))
    s = BeamLine("S",c;x_offset=1e-4)
    ring = BeamLine("R",s,s)
    @test getproperty.(columns(ring),:name) == getproperty.(placement_table(ring),:path)
    p = only(columns((compile_runtime(DriftSpec(L=.1)),ThinCrabCavitySpec{1}(394e6;phase=(TURN,)))))
    @test p.index == 2 && p.name == "#2"
    q = TurnValue([.013];nominal=.01,name="q")
    g = GaussianStrongBeamSpec(; kbb=1e-9,ns=3,beta=(1.,2.),sigma=(q,.002),sigz=q)
    @test sort(getproperty.(columns((g,)),:field)) == ["sigma[1]","sigz"]
    set_param!(g,:sigz,.03)
    @test getproperty.(columns((g,)),:field) == ["sigma[1]"]
end

@testset "Physical noise inputs preserve derivatives on static parameters" begin
    O = Octopus
    noise = WhiteNoise(1e-3;rng_id=898765)
    offsets = TurnValue(Float32[0.01,0.03];name="mixed phases")
    function live(T,static)
        c = ThinCrabCavitySpec{2,T}(394e6;strengthX=(static,1e-3*(1+noise)),
                                    phase=(noise,offsets))
        task = TrackingTask((c,))
        O._runtime_entries(task)
        p = O._turn_plan(task)
        O._refresh_plan!(p,nothing,1)
        return only(p.bindings).cell.value
    end
    for T in (Float32,Float64,ComplexF64)
        a = live(T,T(0.001))
        @test a.phase === (T(turn_value(noise,1)),T(0.03f0))
        @test a.strengthX[2] === T(1e-3*(1+turn_value(noise,1)))
    end
    D = ForwardDiff.Dual{Nothing,Float64,1}
    a = live(D,ForwardDiff.Dual(0.001,1.))
    @test only(ForwardDiff.partials(a.strengthX[1])) == 1.
    @test all(x -> iszero(only(ForwardDiff.partials(x))),(a.phase...,a.strengthX[2]))
end

@testset "The arc survey accepts fixed dual lengths and refuses length derivatives" begin
    O = Octopus
    d = ForwardDiff.Dual(0.01, 1.0)
    for ctor in (ThinRFCavitySpec, ThinAcceleratingCavitySpec)
        # The other field promotes even the *default* length to a dual.
        for spec in (ctor(394e6; strength=d, gamma0=3.0),
                     ctor{typeof(d)}(394e6; voltage=d, e0=3.0, mc2=1.0, L=0.625))
            op = compile_runtime(spec)
            L = ForwardDiff.value(spec.L)
            @test spec.L === op.L === typeof(d)(L)
            @test O._runtime_arc_length(op) === L
            line = BeamLine("R", spec, MarkerSpec())
            @test O.total_length(line) === L
            @test O.s_positions(line) == [0.0, L]
            @test last(survey(line)).s === L
        end
        active = ctor(394e6; strength=0.01, gamma0=3.0, L=d)
        op = compile_runtime(active)
        @test op.L === d
        @test_throws "survey requires a fixed L" O._runtime_arc_length(op)
        @test_throws "survey requires a fixed L" O.total_length(BeamLine("R", active))
    end
    # A zero outer partial can hide an active inner value, or vice versa.
    fixed = ForwardDiff.Dual(0.625, 0.0)
    for L in (ForwardDiff.Dual(d, zero(d)), ForwardDiff.Dual(fixed, d - 0.01),
              ForwardDiff.Dual(0.625, 0.0, -1.0))
        @test_throws "survey requires a fixed L" O.total_length(BeamLine("R", DriftSpec(L=L)))
    end
    @test O.total_length(BeamLine("R", DriftSpec(L=ForwardDiff.Dual(fixed, zero(d))))) === 0.625
end

@testset "Thin cavity tasks retain a static derivative beside a live phase" begin
    u = (0.003, 0.002, -0.0001, -0.0003, 0.035, 0.002)
    rep(T) = Phase6DRep(map(v -> [T(v)], u)...)
    function track(spec)
        r = rep(numeric_type(spec))
        task = TrackingTask((spec,))
        audit = with_execution_audit(() -> execute!(task, r; turns=1))
        binding = only(a.values for a in execution_receipts(audit) if a.consumer === :tracking_line_binding)
        @test binding.circumference === ForwardDiff.value(spec.L)
        @test task.next_turn[] == 1
        return r[1]
    end
    # The off-momentum probe sees RF slip at finite L. Compare with fresh
    # numeric tasks at the actual phase, independent of the nominal map.
    s, h = 0.01, 2.0^-18
    drive = TurnValue([0.31]; name="phase", nominal=0.19)
    for ctor in (ThinRFCavitySpec, ThinAcceleratingCavitySpec), L in (0.0, 0.625)
        cavity(a, phi) = ctor(394e6; strength=a, gamma0=3.0, phase=phi, L)
        numeric(a) = track(cavity(a, 0.31))
        expected = numeric(s)
        slope = (numeric(s + h) .- numeric(s - h)) ./ (2h)
        @test abs(slope[6]) > 0.1
        @test abs(track(cavity(s, 0.19))[6] - expected[6]) > 1e-4
        for phase in (0.31, drive)
            spec = cavity(ForwardDiff.Dual(s, 1.0), phase)
            bare = compile_runtime(spec)
            base = phase === drive ? bare.base : bare
            @test base.L === spec.L === ForwardDiff.Dual(L, 0.0)
            @test base.strength === ForwardDiff.Dual(s, 1.0)
            @test base.phase === ForwardDiff.Dual(phase === drive ? 0.19 : 0.31, 0.0)
            result = track(spec)
            for i in 1:6
                @test isapprox(ForwardDiff.value(result[i]), expected[i]; atol=16eps(Float64), rtol=0)
                @test isapprox(only(ForwardDiff.partials(result[i])), slope[i]; atol=1e-10, rtol=0)
            end
        end
    end
end

@testset "Two cavities on one reference keep a static derivative through the chain check" begin
    O, FD = Octopus, ForwardDiff
    u = (0.003, 0.002, -0.0001, -0.0003, 0.035, 0.002)
    rep(line) = Phase6DRep(map(v -> [promote_type(map(numeric_type, line)...)(v)], u)...)
    function track(line...; turns=1)
        r = rep(line)
        execute!(TrackingTask(line), r; turns)
        return r[1]
    end
    # A refusal leaves the particle where it was.
    function refusal(line...; turns=1, moved=false)
        r = rep(line)
        start = r[1]
        m = try execute!(TrackingTask(line), r; turns); "accepted" catch err; sprint(showerror, err) end
        @test (r[1] != start) == moved
        return m
    end
    s, h = 0.01, 2.0^-18
    d = FD.Dual(s, 1.0)
    nested = FD.Dual(d, FD.Dual(1.0, 0.0))
    hidden = FD.Dual(d, FD.Dual(0.0, 0.0))      # zero outer partial, active inner one
    drive = TurnValue([0.31, 0.44]; name="phase", nominal=0.19)
    steady = TurnValue([3.0, 3.0]; name="gamma", nominal=3.0)
    ring(a; g=3.0, phase=0.31) = ThinRFCavitySpec(394e6; strength=a, gamma0=g, phase, L=0.25)
    ptc(a; g=3.0) = RFCavitySpec(; L=0.25, frequency=394e6, strength=a, gamma0=g)
    @test maximum(abs, track(ring(s; phase=drive), ring(2s; phase=drive); turns=2) .-
                       track(ring(s; phase=0.19), ring(2s; phase=0.19); turns=2)) > 1e-4
    for line in (a -> (ring(a), ring(2a)),                                            # compiled comparison
                 a -> (ring(a; phase=drive), ring(2a; phase=drive)),                  # with a live phase
                 a -> (ring(a; g=steady, phase=drive), ring(2a; g=steady)),           # live comparison
                 a -> (ring(a), ptc(a), ring(a)))
        plain(a) = track(line(a)...; turns=2)
        first_order(a) = map(x -> only(FD.partials(x)), track(line(FD.Dual(a, 1.0))...; turns=2))
        value, slope = plain(s), (plain(s + h) .- plain(s - h)) ./ (2h)
        bend = (first_order(s + h) .- first_order(s - h)) ./ (2h)
        @test abs(slope[6]) > 0.1 && abs(bend[6]) > 0.1
        once, twice, inner = (track(line(x)...; turns=2) for x in (d, nested, hidden))
        fixed = track(line(FD.Dual(s, 0.0))...; turns=2)
        for i in 1:6
            @test isapprox(FD.value(once[i]), value[i]; atol=16eps(Float64), rtol=0)
            @test isapprox(only(FD.partials(once[i])), slope[i]; atol=1e-9, rtol=0)
            @test FD.value(twice[i]) === FD.value(inner[i]) === once[i]
            @test isapprox(only(FD.partials(only(FD.partials(twice[i])))), bend[i]; atol=1e-7, rtol=0)
            @test iszero(only(FD.partials(inner[i])))
            @test fixed[i] === FD.Dual(FD.value(once[i]), 0.0)
        end
    end
    # The same refusals, word for word, as the numeric line.
    broken = TurnValue([3.0, 3.1]; name="gamma", nominal=3.0)
    for (line, when, turns) in ((a -> (ring(a), ring(a; g=3.1)), "declares gamma0 = 3.1", 1),
                                (a -> (ring(a; phase=drive), ring(a; g=3.1, phase=drive)), "declares gamma0 = 3.1", 1),
                                (a -> (ring(a), ptc(a), ring(a; g=3.1)), "cavity 3 of 3", 1),
                                (a -> (ring(a; g=broken), ring(a)), "refused turn 1", 2))
        expected = refusal(line(s)...; turns, moved=turns == 2)
        @test occursin("cavity reference chain broken", expected) && occursin(when, expected)
        for x in (d, nested, hidden)
            @test refusal(line(x)...; turns, moved=turns == 2) == expected
        end
    end
    # Seeding the reference itself moves both cavities or neither.
    g = FD.Dual(3.0, 1.0)
    gline(a) = (ring(s; g=a), ptc(s; g=a), ring(2s; g=a, phase=drive))
    slope = (track(gline(3.0 + h)...) .- track(gline(3.0 - h)...)) ./ (2h)
    @test maximum(abs, slope) > 1e-3
    @test all(isapprox.(map(x -> only(FD.partials(x)), track(gline(g)...)), slope; atol=1e-9, rtol=0))
    @test occursin("chain broken", refusal(ring(s; g=3.0 + h), ring(s)))
    for line in ((ring(s; g), ring(s)), (ring(s), ring(s; g)), (ring(s; g), ptc(s)),
                 (ring(s; g=FD.Dual(g, FD.Dual(1.0, 1.0))), ring(s; g=FD.Dual(g, FD.Dual(1.0, 0.0)))))
        @test occursin("their derivatives differ", refusal(line...))
    end
    # The PTC cavity's voltage route reads its energy from the spec.
    volts(e; mc2=1e9) = RFCavitySpec(; L=0.25, frequency=394e6, voltage=1e7, e0=e, mc2)
    slope = (track(volts(3e9 + 1e3), volts(3e9 + 1e3)) .- track(volts(3e9 - 1e3), volts(3e9 - 1e3))) ./ 2e-6
    energy = FD.Dual(3e9, 1e9)
    @test all(isapprox.(map(x -> only(FD.partials(x)), track(volts(energy), volts(energy))), slope; atol=1e-8, rtol=0))
    @test occursin("their derivatives differ", refusal(volts(energy), volts(3e9)))
end

@testset "An accelerating link keeps a derivative only when the next reference follows it" begin
    O, FD = Octopus, ForwardDiff
    u = (0.003, 0.002, -0.0001, -0.0003, 0.035, 0.002)
    function run(line)
        r = Phase6DRep(map(v -> [promote_type(map(numeric_type, line)...)(v)], u)...)
        start = r[1]
        m = try execute!(TrackingTask(line), r); "accepted" catch err; sprint(showerror, err) end
        m == "accepted" || @test r[1] === start
        return m, r[1]
    end
    refusal(line) = first(run(line))
    track(line) = ((m, x) = run(line); @test m == "accepted"; x)
    station(a, phase; g=3.0, T=nothing) = ThinAcceleratingCavitySpec(394e6; strength=a, gamma0=g, phase, L=0.25, numeric_type=T)
    ring(g; a=0.02, T=nothing) = ThinRFCavitySpec(394e6; strength=a, gamma0=g, phase=0.2, numeric_type=T)
    exit(a, phase=0.31; g=3.0, T=nothing) = compile_runtime(station(a, phase; g, T)).gamma1
    s, h = 0.01, 2.0^-18
    d = FD.Dual(s, 1.0)
    # The nominal phase has the opposite sign. It gives the same exit energy
    # and another kick, so the live check runs and the live kick is visible.
    drive = TurnValue([0.31]; name="phase", nominal=-0.31)
    @test abs(track((station(s, -0.31), ring(exit(s))))[6] - track((station(s, 0.31), ring(exit(s))))[6]) > 1e-4
    ptc(g) = RFCavitySpec(; L=0.25, frequency=394e6, strength=0.02, gamma0=g)
    for phase in (0.31, drive), next in (ring, ptc)
        follows(a) = (station(a, phase), next(exit(a)))
        value, slope = track(follows(s)), (track(follows(s + h)) .- track(follows(s - h))) ./ (2h)
        @test abs(slope[6]) > 0.1
        for (x, partial) in ((d, y -> only(FD.partials(y))),
                             (FD.Dual(d, FD.Dual(1.0, 0.0)), y -> FD.value(only(FD.partials(y)))))
            result = track(follows(x))
            @test all(isapprox.(map(O._primal, result), value; atol=16eps(Float64), rtol=0))
            @test all(isapprox.(map(partial, result), slope; atol=1e-9, rtol=0))
        end
        # A fixed downstream energy is broken by one step along the seed.
        @test occursin("chain broken", refusal((station(s + h, phase), next(exit(s)))))
        v, p = O._primal(exit(d)), only(FD.partials(exit(d)))
        for g in (v, FD.Dual(v, 0.0), FD.Dual(v, 1.000001p), FD.Dual(v, -p))
            m = refusal((station(d, phase), next(g)))
            @test occursin("their derivatives differ", m) && occursin("gamma0 = compile_runtime(spec).gamma1", m)
        end
        second = exit(FD.Dual(d, FD.Dual(1.0, 0.0)))
        # Following the printed remedy on the cavity as built.
        op = compile_runtime(station(d, phase))
        remedy = phase === drive ? op.base.gamma1 : op.gamma1
        @test track((station(d, phase), next(remedy))) === track(follows(d))
        @test occursin("their derivatives differ", refusal((station(FD.Dual(d, FD.Dual(1.0, 0.0)), phase),
                                                            next(second + FD.Dual(FD.Dual(0.0, 0.0), FD.Dual(0.0, 1.0))))))
        # Mismatched energies are refused as on the numeric line.
        expected = refusal((station(s, phase), next(3.1)))
        @test occursin("chain broken", expected)
        @test refusal((station(d, phase), next(3.1))) == refusal((station(d, phase), next(FD.Dual(3.1, p)))) == expected
    end
    # A derivative that only the live turn has: the nominal strength is zero.
    idle(gain) = (station(TurnValue([gain]; name="gain", nominal=0.0), FD.Dual(0.31, 1.0)), ring(3.0; T=typeof(d)))
    @test track(idle(0.0)) isa NTuple{6,typeof(d)}
    for (gain, cause) in ((s, "gamma0 = 3.0 follows"), (1e-12, "their derivatives differ"))
        m = refusal(idle(gain))
        @test occursin("refused turn 0", m) && occursin(cause, m)
    end
    # At the zero crossing, and after a closed bump, the exit energy keeps
    # only the roundoff of its derivative. The next energy follows it all the same.
    closing(a) = (station(a, 0.31), station((3.0/exit(a) - 1)/(O._beta_from_gamma(exit(a))*cos(0.4)), 0.4; g=exit(a)))
    for stations in (a -> (station(a, pi/2),), closing)
        following(a) = (stations(a)..., ring(compile_runtime(last(stations(a))).gamma1))
        slope = (track(following(s + h)) .- track(following(s - h))) ./ (2h)
        @test abs(slope[6]) > 1e-2
        @test all(isapprox.(map(x -> only(FD.partials(x)), track(following(d))), slope; atol=1e-9, rtol=0))
        left = only(FD.partials(last(following(d)).gamma0))
        answer = refusal((stations(d)..., ring(3.0; T=typeof(d))))
        @test abs(left) < 1e-14 && (iszero(left) ? answer == "accepted" : occursin("their derivatives differ", answer))
    end
    # Single precision compares at its own roundoff.
    D = FD.Dual{Nothing,Float32,1}
    d32 = D(0.01f0, FD.Partials((1f0,)))
    line(g) = (station(d32, 0.31f0; T=D), ring(g; T=D))
    wide, narrow = track((station(d, 0.31), ring(exit(d)))), track(line(exit(d32, 0.31f0; T=D)))
    @test narrow[6] isa D && isapprox(only(FD.partials(narrow[6])), only(FD.partials(wide[6])); rtol=1e-4)
    @test occursin("their derivatives differ", refusal(line(FD.value(exit(d32, 0.31f0; T=D)))))
end

@testset "A cancelled derivative is refused unless the next energy follows the exit" begin
    O, FD = Octopus, ForwardDiff
    u = (0.003, 0.002, -0.0001, -0.0003, 0.035, 0.002)
    function run(line; kw...)
        r = Phase6DRep(map(v -> [promote_type(map(numeric_type, line)...)(v)], u)...)
        start = r[1]
        text = try execute!(TrackingTask(line; kw...), r); "accepted" catch err; sprint(showerror, err) end
        text == "accepted" || @test r[1] === start
        return text, r[1]
    end
    refusal(line; kw...) = first(run(line; kw...))
    track(line) = ((text, x) = run(line); @test text == "accepted"; x)
    partial(x) = map(y -> only(FD.partials(y)), x)
    s, h = 0.01, 2.0^-10
    d = FD.Dual(s, 1.0)
    T = typeof(d)
    ring(g; a=0.02, kw...) = ThinRFCavitySpec(394e6; strength=a, gamma0=g, phase=0.2, kw...)
    station(a, phase=0.31; g=3.0, kw...) = ThinAcceleratingCavitySpec(394e6; strength=a, gamma0=g, phase, L=0.25, kw...)
    exit(spec) = compile_runtime(spec).gamma1
    follows(a, phase=0.31) = exit(station(a, phase))
    # A live gamma0 in the line makes the turn check run as well.
    steady(g) = TurnValue([g]; name="gamma", nominal=g)
    # The quotient e0/mc2 keeps roundoff where the derivative in mc2 is zero.
    m = FD.Dual(938.27208816e6, 1.0)
    volts(e, mc2; kind=ThinRFCavitySpec) = kind(; frequency=394e6, voltage=1e7, e0=e, mc2)
    residues = filter(g -> !iszero(only(FD.partials(O._reference_pair_fold(g*m, m)[2]))), (20:3000) ./ 10)
    @test length(residues) > 100 && 293.1 in residues
    for g in residues[1:20:end], kind in (ThinRFCavitySpec, RFCavitySpec)
        @test refusal((ring(g; numeric_type=T), volts(g*m, m; kind))) == "accepted"
    end
    for g in (293.1, steady(293.1)), moved in (1.0, 1e-6)
        e = 293.1*m
        @test refusal((ring(g; numeric_type=T), volts(e, m), ring(compile_runtime(volts(e, m)).gamma0))) == "accepted"
        @test occursin("their derivatives differ", refusal((ring(g; numeric_type=T), volts(e, m), ring(293.1; numeric_type=T))))
        # A derivative that is no roundoff is refused at any size of its seed.
        for line in ((ring(g; numeric_type=T), volts(e + FD.Dual(0.0, moved), m)),
                     (ring(g; numeric_type=T), ring(293.1 + FD.Dual(0.0, moved))))
            @test occursin("their derivatives differ", refusal(line))
        end
    end
    # Following the exit keeps the derivative through rings and stations. The plain
    # energy, which the numeric line may use, passes only where nothing is left.
    zero_crossing(a) = station(a, pi/2)
    at_zero(a) = exit(zero_crossing(a))
    flat(g=3.0) = a -> ring(g; numeric_type=typeof(a))
    bump(a) = (station(a), station((3.0/follows(a) - 1)/(O._beta_from_gamma(follows(a))*cos(0.4)), 0.4; g=follows(a)))
    crossing = TurnValue([pi/2]; name="phase", nominal=pi/2)
    after(a) = station(s, 0.2; g=at_zero(a))
    for line in ((a, last_) -> (zero_crossing(a), ring(at_zero(a)), last_(at_zero(a))),
                 (a, last_) -> (zero_crossing(a), last_(at_zero(a)), ring(at_zero(a))),
                 (a, last_) -> (station(a, crossing), ring(at_zero(a)), last_(at_zero(a))),
                 (a, last_) -> (zero_crossing(a), after(a), last_(exit(after(a)))),
                 (a, last_) -> (bump(a)..., ring(exit(last(bump(a)))), last_(exit(last(bump(a))))))
        followed(a) = line(a, ring)
        slope = (track(followed(s + h)) .- track(followed(s - h))) ./ (2h)
        finer = (track(followed(s + h/2)) .- track(followed(s - h/2))) ./ h
        @test abs(slope[6]) > 1e-2
        @test all(isapprox.(partial(track(followed(d))), (4 .* finer .- slope) ./ 3; atol=1e-9, rtol=0))
        for next in (O._primal, x -> steady(O._primal(x)))
            left = Any[]
            plain(x) = (push!(left, x); ring(next(x); numeric_type=typeof(x)))
            @test refusal(line(s, plain)) == "accepted"
            answer = refusal(line(d, plain))
            @test iszero(only(FD.partials(last(left)))) ? answer == "accepted" : occursin("their derivatives differ", answer)
        end
    end
    for wrong in (1e-3, 1e-8, Inf, -Inf, NaN)
        g = FD.Dual(3.0, wrong)
        for line in ((zero_crossing(d), ring(at_zero(d)), ring(at_zero(d) + FD.Dual(0.0, wrong))),
                     (flat()(d), flat(steady(3.0))(d), ring(g)), (ring(g), flat()(d)), (flat()(d), ring(g)))
            @test occursin("their derivatives differ", refusal(line))
        end
    end
    # A large seed that cancelled upstream must not hide a small real derivative.
    clock = FD.Dual(0.0, 1.0)
    for rate in (1e-3, 0.2, 10.0)
        first_ = station(s, 2pi*394e6*clock)
        second = station(s*(1 + rate*clock), 0.0; g=exit(first_))
        g = exit(second)
        @test abs(only(FD.partials(g))) > 1e-5 && iszero(only(FD.partials(exit(first_))))
        @test refusal((first_, second, ring(g))) == "accepted"
        for next in (O._primal(g), steady(O._primal(g)))
            @test occursin("their derivatives differ", refusal((first_, second, ring(next; numeric_type=T))))
        end
    end
    @test track((station(d, crossing), ring(at_zero(d)))) === track((zero_crossing(d), ring(at_zero(d))))
    # The printed remedies for a placed station, for a turn value and for a PTC
    # cavity whose gamma0 is an integer.
    slope = partial(track((station(d), ring(follows(d)))))
    for placement in ((; x_offset=1e-3), (; ref_tilt=0.1), (; tilt=0.1, y_pitch=1e-4))
        line = (station(d; placement...), ring(follows(d)))
        @test refusal(line) == "accepted"
        @test occursin("without its offsets, pitches and rolls", refusal((station(d; placement...), ring(O._primal(follows(d)); numeric_type=T))))
    end
    drive(nominal) = TurnValue([0.31]; name="phase", nominal)
    live(nominal) = (spec = station(d, drive(nominal)); (spec, ring(compile_runtime(spec).base.gamma1)))
    @test partial(track(live(0.31))) == slope
    @test occursin("gamma0 = ", refusal(live(0.19)))
    ptc(g) = RFCavitySpec(; L=0.25, frequency=394e6, strength=s, gamma0=g)
    @test track((ptc(FD.Dual(3, 1)),)) === track((ptc(FD.Dual(3.0, 1.0)),))
    @test ptc(3).gamma0 === 3.0
    # Plain consumers look at partials alone, and a precision is read from the value.
    @test O._plain_number(FD.Dual(big"0.1", big"0"), "refused") === 0.1
    @test_throws "refused" O._plain_number(FD.Dual(big"0.1", big"1e-30"), "refused")
    ref = ReferenceParticle(; charge=1.0, mc2=938.27208816e6, E0=3*938.27208816e6)
    narrow = FD.Dual{Nothing,Float32,1}(938.27208816f6, FD.Partials((0f0,)))
    for g in (3.0, steady(3.0)), mc2 in (938.27208816f6, narrow)
        line = (ThinRFCavitySpec(394e6; strength=d, gamma0=g, mc2, charge=1),)
        @test Base.ScopedValues.with(() -> refusal(line), O._REFERENCE_CONTEXT => ref) == "accepted"
    end
    # The species message prints the value of a dual energy.
    heavy(e) = (ThinRFCavitySpec(394e6; voltage=1e7, e0=e, mc2=2e9, numeric_type=typeof(e)),)
    light = ReferenceParticle(; charge=1.0, mc2=1e9, E0=3e9)
    refusals = map(e -> Base.ScopedValues.with(() -> refusal(heavy(e)), O._REFERENCE_CONTEXT => light), (6e9, FD.Dual(6e9, 1.0)))
    @test allequal(refusals) && occursin("chain broken", first(refusals))
    # A dual keeps the precision its value was given in.
    given = FD.Dual{Nothing}(3.1f0, 0f0)
    @test refusal((ring(given; a=d), ring(3.1; a=d))) == "accepted"
    @test occursin("chain broken", refusal((ring(FD.Dual(3.1 + 1e-7, 0.0); a=d), ring(3.1; a=d))))
    # The live PTC link reads its derivative from the lowered inputs.
    live_ptc = ElementSpec{:rf_cavity}(; L=0.25, frequency=394e6, voltage=1e6, e0=steady(3e9), mc2=FD.Dual(1e9, 1e9), charge=1)
    @test refusal((live_ptc, ring(FD.Dual(3.0, -3.0)))) == "accepted"
    @test occursin("their derivatives differ", refusal((live_ptc, ring(3.0; numeric_type=T))))
    energy = O._knob_define!(gensym(:dual_species), TurnProgram([3.0e9, 3.01e9]))
    mass = O._knob_define!(gensym(:dual_mass), typeof(m), nothing, nothing)
    set_knob!(mass, FD.Dual(1e9, 1e9))
    program = ReferenceParticle(; charge=1.0, mc2=1e9, E0=energy)
    line = (ThinRFCavitySpec(394e6; voltage=1e6, e0=energy, mc2=mass, phase=0.31),)
    text = refusal(line; reference_program=program)
    @test occursin("without a reference_program", text) && occursin("Derivatives through a Beam", text)
end

@testset "No seed hides a real derivative, and the printed remedy passes behind every cancellation" begin
    O, FD = Octopus, ForwardDiff
    F, FS, E, M = 394e6, 2.856e9, 0.51099895e6, 938.27208816e6
    U = (1e-4, 1e-6, -1e-4, -3e-6, 0.0, 1e-3)               # on the RF phase
    t = FD.Dual(0.0, 1.0)
    T = typeof(t)
    tt = FD.Dual(t, FD.Dual(1.0, 0.0))
    D = FD.Dual{Nothing,Float32,1}
    t32 = D(0f0, FD.Partials((1f0,)))
    plain = O._primal
    partial(x) = only(FD.partials(x))
    station(a, phase; g=3.0, kw...) = ThinAcceleratingCavitySpec(F; strength=a, gamma0=g, phase, kw...)
    ring(g; kw...) = ThinRFCavitySpec(F; strength=0.02, gamma0=g, phase=0.2, kw...)
    volts(e, m; v=1e7, kind=ThinRFCavitySpec, kw...) = kind(; frequency=F, voltage=v, e0=e, mc2=m, kw...)
    exit(spec) = compile_runtime(spec).gamma1
    live(g) = TurnValue([g]; name="gamma", nominal=g)
    # The compile's check alone, without a task.
    check(line) = try O._validate_reference_chain(map(compile_runtime, line), line); "accepted" catch err; sprint(showerror, err) end
    accepted(line) = check(line) == "accepted"
    differ(line) = occursin("their derivatives differ", check(line))
    function run(line)
        r = Phase6DRep(map(v -> [promote_type(map(numeric_type, line)...)(v)], U)...)
        text = try execute!(TrackingTask(line), r); "accepted" catch err; sprint(showerror, err) end
        return text, r[1]
    end
    refused(line) = (x = run(line); occursin("their derivatives differ", first(x)) && last(x) == U)
    # Stations by voltage in time x, and a last cavity whose energy is `last_` of
    # the exit. Each energy is the printed remedy of the station before it.
    function stations(x, pairs, last_; e0=1e8, V=Float64)
        e, line, N = V(e0) + zero(x), Any[], typeof(x)
        for (v, p) in pairs
            push!(line, ThinAcceleratingCavitySpec(FS; voltage=v, e0=e, mc2=V(E), phase=p, numeric_type=N))
            e = exit(line[end])*V(E)
        end
        return Tuple(push!(line, ThinRFCavitySpec(FS; voltage=V(5e6), e0=last_(e), mc2=V(E), phase=V(0.2), numeric_type=N)))
    end
    w(V=Float64) = V(2pi)*V(FS)

    # An electron linac on crest. The seed is the time and the volts drift. A plain
    # energy behind it would lose 99.9 % of the derivative of pz. Whole periods in
    # each phase leave roundoff far above the drift.
    linac(x, rate, last_; n=3, periods=0, V=Float64, w=w(V)) =
        stations(x, [(V(5e8)*(1 + V(rate)*x), w*x + V(2pi)*V(k*periods)) for k in 1:n], last_; V)
    for rate in (1e-5, 1e-4)
        h = 1e-3/rate
        numeric = (last(run(linac(h, rate, identity; w=0.0)))[6] - last(run(linac(-h, rate, identity; w=0.0)))[6]) / 2h
        @test isapprox(partial(last(run(linac(t, rate, identity)))[6]), numeric; rtol=1e-4)
        @test refused(linac(t, rate, plain)) && refused(linac(t, rate, e -> live(plain(e))))
    end
    for rate in (1e-8, 1e-5, 1e-2), periods in (0, 1, 100, 10^5)
        @test differ(linac(t, rate, plain; periods, n=10)) && accepted(linac(t, rate, identity; periods, n=10))
    end
    @test accepted(linac(t, 0.0, plain; n=10))               # exactly on crest nothing is lost
    for rate in (1e-5, 1e-2), periods in (0, 100)
        @test differ(linac(t32, rate, plain; periods, V=Float32)) && accepted(linac(t32, rate, identity; periods, V=Float32))
    end
    @test differ(linac(t, 1e-5, e -> Float32(plain(e))))      # one literal of another precision

    # Energy recovery. The injector drifts, and two stations give back at the phase
    # 0.35 what two others took there. Their terms cancel in the derivative and leave
    # roundoff larger than the drift of the injector.
    recovery(x, drift, last_; V=Float64, w=w(V)) =
        stations(x, [(V(5e6)*drift(x), V(0)); [(V(v), V(0.35) + w*x) for v in (5e8, 5e8, -5e8, -5e8)]], last_; e0=1e7, V)
    for rate in (2.5e-3, 1e-3)
        drift(x) = 1 + rate*x
        h = 1e-3/rate
        numeric = (last(run(recovery(h, drift, identity; w=0.0)))[6] - last(run(recovery(-h, drift, identity; w=0.0)))[6]) / 2h
        followed = last(run(recovery(t, drift, identity)))[6]
        @test isapprox(partial(followed), numeric; rtol=0.15)
        @test refused(recovery(t, drift, plain)) && refused(recovery(t, drift, e -> live(plain(e))))
        narrow(x) = 1 + Float32(rate)*x
        @test differ(recovery(t32, narrow, plain; V=Float32)) && accepted(recovery(t32, narrow, identity; V=Float32))
    end
    curved(tau) = x -> 1 + (x/tau)^2/2
    for tau in (5e-5, 1e-4, 1e-2)
        @test differ(recovery(tt, curved(tau), plain)) && accepted(recovery(tt, curved(tau), identity))
    end
    # Two bunchers that cancel, then volts with a curvature.
    bunchers(tau, last_) = stations(tt, ((1e7, pi/2 + w()*tt), (1e7, -pi/2 + w()*tt), (1e7*curved(tau)(tt), 0.31)), last_)
    for tau in (1e-5, 6e-3, 0.1)
        @test differ(bunchers(tau, plain)) && accepted(bunchers(tau, identity))
    end
    # A phase next to a whole number of periods keeps its own derivative.
    for k in 1:2
        phase = foldl((p, _) -> nextfloat(p), 1:k; init=Float32(2pi*6000))
        near = station(1f-2, phase + t32; g=3f0, numeric_type=D)
        @test differ((near, ring(plain(exit(near)); numeric_type=D))) && accepted((near, ring(exit(near))))
    end
    f = FD.Dual(FS, 1.0)
    near = ThinAcceleratingCavitySpec(f; strength=0.01, gamma0=3.0, phase=2pi*f*100.0 + 3e-4)
    @test differ((near, ring(plain(exit(near)); numeric_type=T))) && accepted((near, ring(exit(near))))
    # Up and down many times. Errors of the past are no excuse at the end.
    line = Any[station(0.01, 0.31; g=FD.Dual(3.0, 1.0))]
    for k in 1:60; push!(line, station(isodd(k) ? 0.5 : -1/3, 0.0; g=exit(line[end]))); end
    g = exit(line[end])
    @test accepted((line..., ring(g)))
    @test differ((line..., ring(g + 1e-9abs(partial(g))*t))) && differ((line..., ring(plain(g); numeric_type=T)))

    # Each of these leaves roundoff alone. The plain energy is refused, and following
    # the exit passes, beside a strength and beside a voltage with a seeded mass.
    d, m = FD.Dual(0.01, 1.0), FD.Dual(M, 1.0)
    for n in (0, 1, 11, 400, 10^5), s in (station(0.01, FD.Dual(2pi*n, 1.0)), station(d, pi/2 + 2pi*n),
                                          station(0.01, 2pi*F*FD.Dual(n/F, 1.0)), station(0.01, 2pi*FD.Dual(F, 1.0)*(n/F)))
        g = exit(s)
        @test abs(partial(g)) < 1e-2                         # on a slope of 7e7 for the last two
        @test iszero(partial(g)) ? accepted((s, ring(plain(g); numeric_type=T))) : differ((s, ring(plain(g); numeric_type=T)))
        @test accepted((s, ring(g), ring(g), volts(g*m, m)))
    end
    g = FD.Dual(FD.Dual(5870.9, 5870.9), FD.Dual(5870.9, 0.0))   # the compile loses digits of a second derivative
    s = station(0.01, 0.31; g)
    @test differ((s, ring(g*(1 + 0.01*sqrt(1 - 1/g^2)*cos(0.31))))) && accepted((s, ring(exit(s))))
    # Single precision. The remedy repeats the compiled number and its product.
    m32 = D(938.27208816f6, FD.Partials((1f0,)))
    for k in 1:30, phase in (Float32(pi/2), 0.3f0k, 2f0*Float32(pi)*k)
        s = volts((1.5f0 + 0.1f0k)*m32, m32; v=0.3f0k*m32/10f0, kind=ThinAcceleratingCavitySpec, phase, numeric_type=D)
        g = exit(s)
        next = volts(g*m32, m32; v=1f6, numeric_type=D)      # its quotient e0/mc2 is the next energy to repeat
        @test accepted((s, ring(g), next, ring(compile_runtime(next).gamma0)))
    end

    # A seeded mass cancels in e0/mc2 or in e0. The cavity may repeat either energy.
    for (e, c) in ((4.1M, m), (4.1m, m)), kind in (ThinRFCavitySpec, RFCavitySpec)
        @test accepted((volts(e, c), volts(e, c; kind)))
    end
    # Fixed energies in eV leave roundoff in eV and a real derivative in gamma0.
    left = 0
    for e in M .* (1.02:0.37:15), phase in (0.31, 1.2)
        s = volts(e, m; kind=ThinAcceleratingCavitySpec, phase)
        left += !iszero(partial(exit(s)*m))
        @test accepted((s, volts(e + 1e7*cos(phase), m), volts(e + 1e7*cos(phase), m; kind=RFCavitySpec)))
    end
    @test left > 10
    # The check of the turn reads e0 and mc2 as the compile's does.
    for phase in (0.2, TurnValue([0.2]; name="phase", nominal=0.2)), g in (293.1, live(293.1))
        next = volts(293.1m, m; phase)
        @test !iszero(partial(compile_runtime(volts(293.1m, m)).gamma0))
        @test first(run((ring(g; numeric_type=T), next))) == "accepted"
    end
    for k in (0.011, 0.37), g in (1.02, 2.9, 293.1)
        s = volts(g*m, m; v=(k*(g - 1))*m, kind=ThinAcceleratingCavitySpec, phase=0.31)
        own = g*m + (k*(g - 1))*m*cos(0.31)
        @test accepted((s, volts(own, m))) && differ((s, volts(own + 1e-12g*t, m)))
    end
    # Four units of roundoff of both energies, 8 eps of the mass term, is all that can hide.
    for (V, c) in ((Float64, m), (Float32, m32)), (units, answer) in ((6, "accepted"), (10, "their derivatives differ"))
        e = V(2.5)*c
        @test occursin(answer, check((ring(V(2.5); numeric_type=typeof(c)), volts(e + V(2.5)*units*eps(V)*(c - plain(c)), c; v=V(1e6), numeric_type=typeof(c)))))
    end
    # A neighbour declared in Float32 gives this cavity no more room.
    near(units) = (ring(2.5f0; numeric_type=T), volts(2.5m + 2.5units*eps()*(m - plain(m)), m))
    @test accepted(near(6)) && differ(near(10))
    # Behind a ring by voltage the message asks for its e0 and mc2, or for their quotient beside a strength.
    behind(g) = (volts(293.1m, m), ring(g; numeric_type=T))
    @test differ(behind(293.1)) && accepted(behind((293.1m)/m)) && accepted((volts(293.1m, m), volts(293.1m, m; v=2e7)))
    @test occursin("repeat what it declares, its gamma0, or its e0 and mc2, which beside a strength is gamma0 = e0/mc2", check(behind(293.1)))
    swing = TurnValue([4.1M]; name="energy", nominal=4.1M)    # the energy of the turn beside a seeded mass
    mass = O._knob_define!(gensym(:dual_mass), T, nothing, nothing)
    set_knob!(mass, m)
    for moving in (volts(swing, mass; numeric_type=T),
                   ElementSpec{:rf_cavity}(; L=0.25, frequency=F, voltage=1e7, e0=swing, mc2=m, charge=1))
        @test first(run((volts(4.1M, m), moving))) == "accepted"
        @test refused((ring(4.1; numeric_type=T), moving))
    end

    # The refusal names what a remedy needs.
    text = check((station(d, 0.31), ring(plain(exit(station(d, 0.31))); numeric_type=T)))
    @test occursin("the particle's charge, which is 1 when left out", text) && occursin("only the roundoff", text)
    @test occursin("needs a kick scale that carries the derivative, see docs/public_api.md, \"Derivatives through a Beam\"", text)
    # A programmed ring holds plain energies. Several turns fit into one line.
    energy = O._knob_define!(gensym(:dual_gain), TurnProgram([3.0e9, 3.01e9, 3.02e9]))
    program = ReferenceParticle(; charge=1.0, mc2=1e9, E0=energy)
    gain = FD.Dual(1e7, 1.0)
    for turns in (1, 2)
        r = Phase6DRep(map(v -> [T(v)], U)...)
        task = TrackingTask((ThinAcceleratingCavitySpec(F; voltage=gain, L=0.25),); reference_program=program)
        @test_throws "write several turns as one line" execute!(task, r; turns)
        function passes(v)
            e, line = 3e9, Any[]
            for _ in 1:turns
                push!(line, volts(e, 1e9; v, kind=ThinAcceleratingCavitySpec, L=0.25))
                e = exit(line[end])*1e9
            end
            return last(run(Tuple(line)))
        end
        h = 2.0^10
        @test all(isapprox.(map(partial, passes(gain)), (passes(1e7 + h) .- passes(1e7 - h)) ./ 2h; atol=1e-16, rtol=1e-6))
    end
    # A dual without partials is its value, alone and nested.
    for bare in (FD.Dual(0.01), FD.Dual(FD.Dual(0.01), FD.Dual(1.0))), phase in (0.31, TurnValue([0.31]; name="phase", nominal=0.19))
        pair(a) = (ThinRFCavitySpec(F; strength=a, gamma0=3.0, phase), ThinRFCavitySpec(F; strength=2a, gamma0=3.0, phase=0.31))
        @test map(plain, last(run(pair(bare)))) === last(run(pair(0.01)))
        for ctor in (ThinRFCavitySpec, ThinAcceleratingCavitySpec)
            bare isa FD.Dual{Nothing,Float64} || continue
            function through(a)
                r = Phase6DRep(map(v -> [typeof(a)(v)], U)...)
                execute!(TrackingTask((ctor(F; strength=a, gamma0=3.0, phase),)), Beam(r, CPUThreadsBackend; reference=ReferenceParticle(; charge=1.0, mc2=1e9, E0=3e9)))
                return map(plain, r[1])
            end
            @test through(bare) === through(0.01)
        end
    end
end

@testset "A reference in scope is the chain's entry link for a dual cavity" begin
    O, FD = Octopus, ForwardDiff
    u = (0.003, 0.002, -0.0001, -0.0003, 0.035, 0.002)
    ref = ReferenceParticle(; charge=1.0, mc2=1e9, E0=3e9)
    function run(line; context=ref)
        rep() = Phase6DRep(map(v -> [promote_type(map(numeric_type, line)...)(v)], u)...)
        outcome(f) = try f(); "accepted" catch err; sprint(showerror, err) end
        r, q = rep(), rep()
        start = r[1]
        m = outcome(() -> Base.ScopedValues.with(() -> execute!(TrackingTask(line), r), O._REFERENCE_CONTEXT => context))
        m == "accepted" || @test r[1] === start
        # A beam built on that reference, or on none, gives the same answer.
        beam = context === nothing ? Beam(q, CPUThreadsBackend) : Beam(q, CPUThreadsBackend; reference=context)
        @test outcome(() -> execute!(TrackingTask(line), beam)) == m && q[1] === r[1]
        return m, r[1]
    end
    refusal(line; kw...) = first(run(line; kw...))
    track(line; kw...) = ((m, x) = run(line; kw...); @test m == "accepted"; x)
    s, h = 0.01, 2.0^-18
    d = FD.Dual(s, 1.0)
    drive = TurnValue([0.31]; name="phase", nominal=0.19)
    steady = TurnValue([3.0]; name="gamma", nominal=3.0)
    ring(a; g=3.0, phase=0.31) = ThinRFCavitySpec(394e6; strength=a, gamma0=g, phase)
    physical(v) = ThinRFCavitySpec(394e6; voltage=v, phase=0.31)
    ptc(v) = RFCavitySpec(; L=0.25, frequency=394e6, voltage=v)
    partial(x) = map(y -> only(FD.partials(y)), x)
    # One cavity is enough: the beam is the other link.
    for line in (a -> (ring(a),), a -> (ring(a; phase=drive),), a -> (ring(a; g=steady, phase=drive),),
                 a -> (ring(a), ring(2a)), a -> (ThinRFCavitySpec(394e6; strength=a, reference=ref),),
                 a -> (physical(1e9a),), a -> (physical(1e9a), ptc(1e9a)))
        slope = (track(line(s + h)) .- track(line(s - h))) ./ (2h)
        @test abs(slope[6]) > 0.1
        @test all(isapprox.(partial(track(line(d))), slope; atol=1e-9, rtol=0))
    end
    for (x, phase) in ((s, 0.31), (s, drive))
        expected = refusal((ring(x; g=3.1, phase),))
        @test occursin("chain broken at its entry, the executing beam", expected)
        @test refusal((ring(d; g=3.1, phase),)) == expected
    end
    # The beam's energy and particle are plain numbers.
    g = FD.Dual(3.0, 1.0)
    for phase in (0.31, drive)
        m = refusal((ring(s; g, phase),))
        @test occursin("is the executing beam's, but it carries a derivative", m) && occursin("execute!(task, beam.rep)", m)
        @test partial(track((ring(s; g, phase),); context=nothing))[6] != 0.0
    end
    particle(e, m, q=1.0) = (ThinRFCavitySpec(394e6; voltage=1e7, e0=e, mc2=m, charge=q),)
    m = refusal(particle(FD.Dual(3e9, 3e9), FD.Dual(1e9, 1e9)))
    @test occursin("name the executing beam's particle", m)
    @test refusal(particle(3e9, 1e9, FD.Dual(1.0, 1.0))) == m
    zeroed = track(particle(3e9, FD.Dual(1e9, 0.0), FD.Dual(1.0, 0.0)))
    @test map(FD.value, zeroed) === track(particle(3e9, 1e9)) && all(iszero, partial(zeroed))
end

@testset "A programmed ring keeps the derivative of a cavity that does not accelerate" begin
    FD = ForwardDiff
    u = (0.003, 0.002, -0.0001, -0.0003, 0.035, 0.002)
    energy = Octopus._knob_define!(gensym(:dual_ring), TurnProgram([3.0e9, 3.01e9, 3.02e9]))
    ref = ReferenceParticle(; charge=1.0, mc2=1e9, E0=energy)
    function run(line; turns=2)
        r = Phase6DRep(map(v -> [promote_type(map(numeric_type, line)...)(v)], u)...)
        start = r[1]
        m = try execute!(TrackingTask(line; reference_program=ref), r; turns); "accepted" catch err; sprint(showerror, err) end
        m == "accepted" || @test r[1] === start
        return m, r[1]
    end
    track(line) = ((m, x) = run(line); @test m == "accepted"; x)
    line(v; gain=1e7, phase=0.0, T=typeof(v)) =
        (ThinRFCavitySpec(394e6; voltage=v, phase=0.31, numeric_type=T),
         ThinAcceleratingCavitySpec(394e6; voltage=gain, phase, L=0.25, numeric_type=T),
         ThinRFCavitySpec(394e6; voltage=v, phase=0.31, numeric_type=T))
    # Derivatives per megavolt.
    v, h = 1e6, 2.0^-10
    slope = (track(line(v*(1 + h))) .- track(line(v*(1 - h)))) ./ (2h)
    d = FD.Dual(v, v)
    dual = track(line(d))
    @test abs(slope[6]) > 1e-4
    @test all(isapprox.(map(FD.value, dual), track(line(v)); atol=16eps(Float64), rtol=0))
    @test all(isapprox.(map(x -> only(FD.partials(x)), dual), slope; atol=1e-9, rtol=0))
    fixed = track(line(v; gain=FD.Dual(1e7, 0.0), T=typeof(d)))
    @test map(FD.value, fixed) === map(FD.value, dual)
    # Ranks compare the values of the stations.
    function digest(line)
        task = TrackingTask(line; reference_program=ref)
        execute!(task, Phase6DRep(map(v -> [numeric_type(first(line))(v)], u)...))
        return Octopus._program_signature(Octopus._turn_plan(task), 0)
    end
    tilted(sign) = line(v; gain=1e7/cos(0.1), phase=0.1sign)
    @test digest(line(v)) === digest(line(d))
    @test digest(tilted(1)) !== digest(tilted(-1))
    for line in (line(v; gain=FD.Dual(1e7, 1.0), T=typeof(d)), line(v; phase=FD.Dual(0.0, 1.0), T=typeof(d)))
        text = first(run(line))
        @test occursin("must reach the energies of the reference_program", text) && occursin("declare the reference of every cavity", text)
    end
end

@testset "Spectral counter intersections use actual particle ids, turns and BPM occurrences" begin
    set_global_rng!(seed=5,method=:philox)
    id = Octopus._unheld_rng_id(Octopus.next_rng_id!()+1_000_000)
    spec = SpectralNoise(.001,(.25,.5),:flat;rng_id=id,turns=128,amplitudes=:rayleigh)
    cav(s) = ThinCrabCavitySpec{1}(394e6;phase=(s,),strengthX=(1e-4,))
    rad = LumpedRadSpec(;damping_turns=(100.,100.,100.),beta=(1.,1.,1.),alpha=(0.,0.,0.),
                        emit=(1e-9,1e-9,1e-6),rng_id=id)
    t = TrackingTask((cav(spec),rad))
    run(n,turn) = execute!(t,Phase6DRep((zeros(n) for _ in 1:6)...);start_turn=turn,turns=1)
    run(2,1)
    run(64,0)
    @test isempty(t.reported_sharing)
    run(64,1)
    @test occursin("32:64",only(t.reported_sharing))
    @test occursin("(1, 3, 4)",only(t.reported_sharing))
    id2 = Octopus._unheld_rng_id(id+1)
    s = SpectralNoise(.001,(1/128,.4),:flat;rng_id=id2,turns=128,lane=1)
    cpu = CPUThreadsExecutionPolicy(threads=1)
    beam(i,q,m,E) = Beam(64,cpu,Float64;rng_id=i,charge=q,mc2=m,E0=E,
                         emit=(1e-8,1e-9,1e-4),npart=1e10)
    for scheduled in (true,false)
        b = BPMObserver("b";rng_id=id2,x_noise=1e-6)
        second = scheduled ? ScheduledObserver(b,AtTurns([0])) : b
        pair = StrongStrongTask((cav(s),b,second),(DriftSpec(L=.1),);policy=cpu)
        execute!(pair,beam(1,-1.,EMASS_EV,1e10),beam(2,1.,PMASS_EV,275e9);turns=2)
        @test b.turns == (scheduled ? [0,0,1] : [0,0,1,1])
        @test length(pair.reported_sharing) == Int(!scheduled)
        scheduled || @test occursin("occurrence 1",only(pair.reported_sharing))
    end
end

@testset "The measured CUDA split point includes the actual turn inputs" begin
    O = Octopus
    key(x) = O._cuda_split_line_key((ThinCrabCavitySpec{1}(401e6;phase=(x,)),))
    n(i) = WhiteNoise(1e-3;rng_id=12000,lane=i)
    @test isequal(key(n(1)),key(n(1)))
    @test !isequal(key(n(1)),key(n(2)))
    @test !isequal(key(n(1)),key(2*n(1)))
    @test !isequal(key(TurnValue([1.];name="table")),key(TurnValue([2.];name="table")))

    # The nominal frames are identical, yet a later pitch can act at
    # the centre or at the entrance. Refresh never changes the key.
    function framekey(mode)
        x = TurnValue([.0001];name="position")
        line = (SBendSpec(;L=.4,angle=.01,x_pitch=x,misalign_convention=mode),)
        t = TrackingTask(line)
        O._runtime_entries(t)
        before = O._cuda_split_line_key(t)
        O._refresh_plan!(O._turn_plan(t),nothing,0)
        @test isequal(before,O._cuda_split_line_key(t))
        return before
    end
    @test !isequal(framekey(:madx),framekey(:bmad))

    # A declared reference is checked at binding. This must not move the
    # measured mixed line off its own point. A physical voltage, however,
    # can produce different kicks at the same nominal strength and gamma.
    function bound_key(line, ref)
        task = TrackingTask(line; loss_report=false)
        Base.ScopedValues.with(O._REFERENCE_CONTEXT => ref) do
            O._runtime_entries(task)
        end
        return O._cuda_split_line_key(task)
    end
    ref = ReferenceParticle(:proton; E0=275e9)
    other = ReferenceParticle(; charge=ref.charge, mc2=2*ref.mc2, E0=2*ref.E0)
    for T in (Float32,Float64)
        mixed = only(line for (k,line) in O._cuda_split_point_lines(T) if k == "mixed line")
        calibrated = O._cuda_split_line_key(mixed)
        measured = bound_key(deepcopy(mixed),ref)
        @test isequal(calibrated, measured)
        @test hash(calibrated) == hash(measured)
        voltage = TurnValue([2e6]; name="voltage")
        for ctor in (ThinRFCavitySpec{T}, RFCavitySpec{T})
            spec(r) = ctor(; frequency=400.8e6, voltage, r...)
            physical = (spec((;)),)
            x,y = bound_key(physical,ref),bound_key(physical,other)
            @test isequal(x[1], y[1])
            @test !isequal(x, y)
            declared = (spec((;reference=ref)),)
            @test isequal(O._cuda_split_line_key(declared), bound_key(declared,ref))
            @test !isequal(bound_key(declared,ref), x)
        end
    end
end

@testset "Joint and delayed source columns are recorded once at their working precision" begin
    O = Octopus
    v = CorrelatedNoise([4.0 -1.0; -1.0 1.25];rng_id=71213,lanes=(7,9))
    later = delay(v,1)
    for T in (Float32,Float64)
        art = RunArtifact(;storage=:memory,record_turn_values=true,capacity=2)
        x = 1e-5 * (v[1]+later[2])
        y = 1e-5 * v[2]
        task = TrackingTask((KickerSpec{T}(;hkick=x,vkick=y),);artifact=art)
        execute!(task,Phase6DRep(ntuple(_->zeros(T,2),6)...);turns=4)
        w = only(turn_value_provenance(art))
        @test size(w.values) == (4,4) && size(w.fields) == (4,2)
        @test only(s for s in w.sources if haskey(s,:delay)).delay == 1
        @test all(s -> s.factor == ((2.,0.),(-0.5,1.)) && s.lanes == (7,9),w.sources)
        for n in 0:3
            @test Tuple(w.values[n+1,:]) === (turn_value(v,n)...,turn_value(later,n)...)
            @test Tuple(w.fields[n+1,:]) === (turn_value(x,n),turn_value(y,n))
            plan = O._turn_plan(task)
            O._refresh_plan!(plan,nothing,n)
            want = compile_runtime(KickerSpec{T}(;hkick=w.fields[n+1,1],vkick=w.fields[n+1,2]))
            @test O._turn_numeric(only(plan.bindings).cell.value) === want
        end
        close(art.image)
    end
end

# The vector is the state returned by iterate. Reusing it makes a shallow
# copy on a failed window observable. The log measures actual consumption.
struct _TVSequence
    calls::Vector{Int}
    stop::Int
end
function Base.iterate(g::_TVSequence, state=[0])
    n = only(state)
    push!(g.calls,n)
    n == g.stop && return nothing
    state[1] += 1
    return ((0.001*(n+1),-0.002*(n+1)), state)
end
_tv_sequence(calls; stop=typemax(Int)) =
    TurnValue(_TVSequence(calls,stop); name="pair", nominal=(0.04,0.03))
_tv_receipts(a) = [r.values for r in execution_receipts(a) if r.consumer === :turn_values]

function _tv_check_buffer(r, k, n, width = k === :auto ? n : min(k,n))
    @test r.active && r.requested_turn_value_buffer === k
    @test r.lookahead == r.turn_value_buffer == width
    @test r.rows == (n == 0 ? 0 : max(width,1))
    @test r.fills == cld(n,max(width,1))
    @test r.row_bytes > 0 && r.bytes == r.rows*r.row_bytes
    @test r.budget == 64*1024^2
end

function _tv_run_buffer(T, device, strong, k, recording; available=nothing)
    set_global_rng!(seed=173,method=:philox)
    policy = device ? CUDAExecutionPolicy(turn_value_buffer=k) :
                      CPUThreadsExecutionPolicy(threads=4,turn_value_buffer=k)
    calls = Int[]
    v = _tv_sequence(calls)
    a = RandomWalk(0.001;rng_id=9120251,initial=0.003,lane=2)
    b = OrnsteinUhlenbeck(0.002,4.0;rng_id=9120252,lane=3)
    # A delayed use before the first immediate one, sharing across
    # placements and both beams. The lag exceeds the shorter window.
    c(x) = ThinCrabCavitySpec{1,T}(394e6;strengthX=(1e-4,),phase=(x,))
    moving(x) = ThinCrabCavitySpec{1,T}(394e6;strengthX=(1e-4,),phase=(x,),x_offset=x)
    left = (c(delay(v[2],5)),moving(v[1]+a+b))
    right = (c(v[2]),moving(delay(a,2)+b))
    art = recording === nothing ? nothing :
          RunArtifact(;storage=:memory,capacity=3,record_turn_values=recording,append=true)
    task = strong ? StrongStrongTask(left,right;policy,artifact=art,loss_report=false) :
                    TrackingTask((left...,right...);policy,artifact=art,loss_report=false)
    beam(id) = Beam(64,policy,T;rng_id=id,reference=ReferenceParticle(:proton;E0=2.5e9),
                    emit=(1e-8,1e-9,1e-4),npart=1e10)
    beams = strong ? (beam(1),beam(2)) : (beam(1),)
    start = 0
    for n in (3,9)
        audit = with_execution_audit(()->execute!(task,beams...;turns=n))
        rows = _tv_receipts(audit)
        @test length(rows) == length(beams)
        @test getproperty.(rows,:beam) == collect(eachindex(beams))
        width = k === :auto ? n : min(k,n)
        if available !== nothing && k === :auto
            width = min(n, div(available, sum(r.row_bytes for r in rows)))
        end
        for r in rows
            _tv_check_buffer(r,k,n,width)
            @test r.first_turn == start
        end
        @test sum(r.bytes for r in rows) <= first(rows).budget
        start += n
        @test calls == collect(0:start-1)
        @test task.next_turn[] == start
    end
    coords = map(beam -> map(Array,coordinate_arrays(beam)),beams)
    @test all(xs -> all(x -> all(isfinite,x),xs),coords)
    art === nothing && return coords,nothing
    records = turn_value_provenance(art)
    @test length(records) == 2
    @test all(w -> w.recording === recording && w.state === nothing,records)
    @test all(w -> length(w.sources) == 5 && length(w.placements) == 6,records)
    if !recording
        @test all(w -> w.rows == 0 && w.values === w.fields === nothing,records)
        return coords,nothing
    end
    @test getproperty.(records,:rows) == [3,9]
    values = reduce(vcat,getproperty.(records,:values))
    fields = reduce(vcat,getproperty.(records,:fields))
    @test size(values) == (12,7) && size(fields) == (12,6)
    # Independent recurrence and nominal prehistory. Physical columns
    # retain line order even when both plans point to the first register.
    walk, ou = 0.003, 0.0
    walks = Float64[]
    for n in 0:11
        walk += 0.001 * octopus_normal(173,:philox,n,9120251,0,1026)
        ou = exp(-0.25)*ou + 0.002*sqrt(-expm1(-0.5))*octopus_normal(173,:philox,n,9120252,0,1027)
        push!(walks,walk)
        want = (n < 5 ? 0.03 : -0.002*(n-4), (0.001*(n+1)+walk)+ou,
                -0.002*(n+1), (n < 2 ? 0.0 : walks[n-1])+ou)
        @test Tuple(fields[n+1,:]) === (want[1],want[2],want[2],want[3],want[4],want[4])
        @test Tuple(values[n+1,:]) === (n < 5 ? 0.04 : 0.001*(n-4), want[1],
            0.001*(n+1), want[3], walk, ou, n < 2 ? 0.0 : walks[n-1])
    end
    return coords,(values,fields)
end

@testset "Automatic turn buffers shrink to available rows and fall back to live registers" begin
    O = Octopus
    budget = O._TURN_VALUE_BUFFER_BUDGET
    @test O._TURN_BUFFER_RESERVED[] == 0
    for strong in (false,true)
        reference = _tv_run_buffer(Float64,false,strong,0,true)
        for available in (0, 1, 256)
            holder = O._TurnStreams()
            try
                # Account for another live window without allocating its matrix.
                @test O._reserve_turn_buffer!(holder,:auto,1,budget-available) == 1
                actual = _tv_run_buffer(Float64,false,strong,:auto,true; available)
                @test isequal(actual,reference)
                @test O._TURN_BUFFER_RESERVED[] == holder.reserved == budget-available
                if available == 0
                    @test isequal(_tv_run_buffer(Float64,false,strong,7,true),reference)
                    @test O._TURN_BUFFER_RESERVED[] == budget
                end
            finally
                O._discard_turn_streams!(holder)
            end
            @test O._TURN_BUFFER_RESERVED[] == 0
        end
        @test isequal(_tv_run_buffer(Float64,false,strong,:auto,true),reference)
    end
end

@testset "Turn buffers preserve every row across windows, tasks and precisions" begin
    O = Octopus
    # The MPI generator mismatch changes the sign of a phase and its
    # placement together. Test the row and fill checksums even at one rank.
    for n in (1,7)
        left = repeat([.2,1e-4,2e-5],1,n)
        right = copy(left)
        right[[1,3],end] .*= -1
        @test O._turn_digest(left,length(left)) != O._turn_digest(right,length(right))
        @test O._turn_digest(left,length(left)-3) == O._turn_digest(right,length(right)-3)
    end
    @test O._buffer_width(:auto,typemax(Int),3*8) == div(64*1024^2,24)
    @test O._buffer_width(:auto,17,64*1024^2+1) == 1
    @test O._buffer_width(:auto,0,8) == O._buffer_width(:auto,17,0) == 0
    for device in (false,true)
        if device && !CUDA_TESTS_ACTIVE
            @test_skip "CUDA not available for buffered tracking and strong-strong lines"
            continue
        end
        for T in (Float32,Float64), strong in (false,true)
            reference = _tv_run_buffer(T,device,strong,0,true)
            for k in (0,1,7,:auto), recording in (true,false,nothing)
                k === 0 && recording === true && continue
                @testset let device=device, T=T, strong=strong, buffer=k, record=recording
                    coords,rows = _tv_run_buffer(T,device,strong,k,recording)
                    @test isequal(coords,first(reference))
                    recording === true && @test isequal(rows,last(reference))
                end
            end
        end
    end
end

@testset "Turn generators commit on success and reject a competing owner" begin
    O = Octopus
    rep() = _tv_coordinates(Float64,false)
    snap(b) = map(copy,coordinate_arrays(b))
    line(x) = (ThinCrabCavitySpec{1}(394e6;strengthX=(1e-4,),phase=(x,)),)
    for k in (0,1,7,:auto)
        policy = CPUThreadsExecutionPolicy(turn_value_buffer=k,threads=1)
        calls = Int[]
        v = _tv_sequence(calls; stop=5)
        art = RunArtifact(;storage=:memory,capacity=2,record_turn_values=true,append=true)
        t = TrackingTask(line(v[1]);policy,artifact=art,loss_report=false)
        b = rep()
        before = snap(b)
        @test_throws "pair" execute!(t,b;start_turn=3)
        @test isempty(calls) && snap(b) == before && t.next_turn[] == 0
        a = with_execution_audit(()->execute!(t,b;turns=0))
        _tv_check_buffer(only(_tv_receipts(a)),k,0)
        @test isempty(calls)
        execute!(t,b;turns=2)
        @test calls == [0,1]
        accepted = snap(b)
        @test_throws "another task" execute!(TrackingTask(line(deepcopy(delay(v[2],1)));policy),rep())
        for n in (0,1,3)
            @test_throws "pair" execute!(t,b;start_turn=n)
        end
        @test snap(b) == accepted && t.next_turn[] == 2 && calls == [0,1]
        @test length(turn_value_provenance(art)) == 2
        err = try execute!(t,b;turns=8); "" catch e; sprint(showerror,e) end
        @test occursin("pair",err) && occursin("turn 5",err) && occursin("exhausted",err)
        @test calls == collect(0:5) && t.next_turn[] == 2
        prefix = last(turn_value_provenance(art))
        @test prefix.rows == 3 && prefix.fields[:,1] == [0.001*i for i in 3:5]
        @test last(read(TaskOutput(art),:execution).current_turn) == 4
        # The caller supplies the beam at the window entrance on retry.
        retry = Phase6DRep(accepted...)
        execute!(t,retry;start_turn=2,turns=3)
        @test calls == [0:5; 2:4] && t.next_turn[] == 5
        @test isequal(snap(retry),snap(b))
        @test isequal(last(turn_value_provenance(art)).values,prefix.values)
    end
    # A refused admission does not reserve the first generator in a pair.
    owned = RandomWalk(0.001;rng_id=9120253)
    execute!(TrackingTask(line(owned)),rep())
    free = _tv_sequence(Int[])[1]
    @test_throws "another task" execute!(TrackingTask(line(free+owned)),rep())
    execute!(TrackingTask(line(free)),rep())
    @test_throws "another task" execute!(TrackingTask(line(free)),rep())
end

@testset "Buffered functions reposition, prepare bounded chunks and validate one turn at a time" begin
    O = Octopus
    for k in (0,1,7,:auto)
        policy = CPUThreadsExecutionPolicy(turn_value_buffer=k)
        calls = Int[]
        x = TurnValue(n -> (push!(calls,n); 0.001*n); name="orbit",nominal=0.0)
        art = RunArtifact(;storage=:memory,record_turn_values=true,append=true,capacity=2)
        line(phase) = (ThinCrabCavitySpec{1}(394e6;strengthX=(1e-4,),phase=(phase,)),)
        task = TrackingTask(line(x);policy,artifact=art,loss_report=false)
        beam = _tv_coordinates(Float64,false)
        control = _tv_coordinates(Float64,false)
        for (start,n) in ((9,10),(6,0),(2,8))
            empty!(calls)
            audit = with_execution_audit(()->execute!(task,beam;start_turn=start,turns=n))
            _tv_check_buffer(only(_tv_receipts(audit)),k,n)
            @test calls == collect(start:start+n-1)
            for i in calls
                execute!(TrackingTask(line(0.001*i);loss_report=false),control;start_turn=i)
            end
            @test isequal(coordinate_arrays(beam),coordinate_arrays(control))
            w = last(turn_value_provenance(art))
            @test w.rows == n && w.first_turn == start
            @test w.fields == w.values == reshape(0.001 .* calls,:,1)
        end

        # The realiser refuses the third row, after preparing exactly
        # the first chunk(s). A source failure on turn four cannot mask it.
        empty!(calls)
        bad = TurnValue(n -> (push!(calls,n); n == 4 && error("later"); n == 2 ? -1.0 : 1.0);
                        name="beta", nominal=1.0)
        lens = Linear6DSpec(;beta1=(bad,1.,1.),beta2=(1.,1.,1.),dmu=(0.01,0.02,0.03))
        broken = TrackingTask((lens,);policy,artifact=art,loss_report=false)
        err = try execute!(broken,beam;turns=10); "" catch e; sprint(showerror,e) end
        @test occursin("turn 2",err) && occursin("beta",err) && !occursin("later",err)
        @test calls == (k in (0,1) ? collect(0:2) : collect(0:4))
        @test last(turn_value_provenance(art)).rows == 2
        @test last(read(TaskOutput(art),:execution).current_turn) == 1
        @test broken.next_turn[] == 0
    end
end

@testset "Copying a task preserves generator ownership across line recompilation" begin
    O = Octopus
    path = gensym(:copy_gain)
    try
        gain = O._knob_define!(path, 1.)
        policy = CPUThreadsExecutionPolicy(threads=1,turn_value_buffer=2)
        rep() = Phase6DRep(ntuple(_ -> [0.],6)...)
        for source in (_tv_sequence(Int[])[1], RandomWalk(1e-6;rng_id=9120395),
                       OrnsteinUhlenbeck(1e-6,4.;rng_id=9120396))
            # A cached plan holds bare inputs. The spec holds a TurnSource.
            # The same declaration has one owner through both representations.
            set_knob!(gain,1.)
            line = (KickerSpec(hkick=gain*source,vkick=delay(source,2)),)
            task = TrackingTask(line;policy,loss_report=false)
            beam = rep()
            execute!(task,beam;turns=3)
            other = deepcopy(task)
            copy_beam = deepcopy(beam)
            entrance = map(copy,coordinate_arrays(beam))
            committed(t) = only(values(t.turn_streams.committed))
            @test task.turn_streams.token !== other.turn_streams.token
            @test committed(task).history !== committed(other).history
            @test only(keys(other.turn_streams.committed)) === source.source.owner
            for rebuild in (false,true)
                old = O._turn_plan(other)
                rebuild && set_knob!(gain,2.)
                @test_throws "already belongs to another task" execute!(other,copy_beam;turns=2)
                plan = O._turn_plan(other)
                @test (plan !== old) == rebuild
                @test all(x -> x === source.source, plan.row.inputs)
                @test other.next_turn[] == committed(other).next == 3
                @test coordinate_arrays(copy_beam) == entrance
                @test isempty(other.turn_streams.pending)
                execute!(task,beam;turns=2)
                @test task.next_turn[] == committed(task).next == (rebuild ? 7 : 5)
            end
        end
    finally
        O._forget_knob!(path)
    end
end

@testset "Turn generators survive rebinds and measurement copies" begin
    O = Octopus
    calls = Int[]
    v = _tv_sequence(calls)
    policy = CPUThreadsExecutionPolicy(turn_value_buffer=7)
    spec = ThinCrabCavitySpec{1}(394e6;strengthX=(1e-4,),phase=(delay(v[1],2),))
    art = RunArtifact(;storage=:memory,record_turn_values=true,append=true)
    task = TrackingTask((spec,ApertureSpec(x_limit=1.));policy,artifact=art,loss_report=false)
    # A fresh beam changes the loss-record binding and recompiles the line.
    execute!(task,_tv_coordinates(Float64,false);turns=3)
    old = O._turn_plan(task)
    b = _tv_coordinates(Float64,false)
    execute!(task,b;turns=2)
    @test O._turn_plan(task) !== old
    @test calls == collect(0:4)
    @test last(turn_value_provenance(art)).fields[:,1] == [0.002,0.003]
    # The same exact field copy path used for each timed variant.
    copy_task = O._measure_task_copy(task,CPUThreadsExecutionPolicy())
    execute!(copy_task,_tv_coordinates(Float64,false);turns=2)
    @test task.next_turn[] == 5
    execute!(task,b;turns=2)
    @test calls == [0:6;5:6]
    @test last(turn_value_provenance(art)).fields[:,1] == [0.004,0.005]
    @test only(turn_value_provenance(copy_task.artifact)).fields == last(turn_value_provenance(art)).fields
end

@testset "Generator validation, delayed history and buffer reservations respect ownership" begin
    O = Octopus
    rep() = _tv_coordinates(Float64,false)
    line(x) = (CorrectorSpec{Float64}(hkick=x),)
    policy = CPUThreadsExecutionPolicy(turn_value_buffer=:auto)
    x = RandomWalk(1e-6;rng_id=9120391,name="walk")
    @test TurnValue(x;name="walk",nominal=0.) === x
    c = only(line(x))
    @test validate(ElementTrackingBackendConsistencyContract(;line=(c,),n_particles=8,turns=2)).passed
    reading = O._rounding_read("walk",c,Float64;turns=2,arms=:cpu,n=8)
    @test isempty(reading.violations)
    task = TrackingTask((c,);policy)
    execute!(task,rep())
    rejected = TrackingTask((c,);policy)
    @test_throws "another task" execute!(rejected,rep();turns=7)
    p = O._turn_plan(rejected)
    @test isempty(p.buffer.data) && isempty(p.row.generators)
    @test O._TURN_BUFFER_RESERVED[] == 0
    # Exercise the actual shared budget without allocating a production
    # matrix. A second automatic window can use only the remainder.
    a,b = O._TurnStreams(), O._TurnStreams()
    try
        @test O._reserve_turn_buffer!(a,:auto,7,8*1024^2) == 7
        @test O._reserve_turn_buffer!(b,:auto,12,4*1024^2) == 2
        @test O._TURN_BUFFER_RESERVED[] == O._TURN_VALUE_BUFFER_BUDGET
        @test O._reserve_turn_buffer!(O._TurnStreams(),:auto,1,8) == 0
        @test O._TURN_BUFFER_RESERVED[] == O._TURN_VALUE_BUFFER_BUDGET
    finally
        O._discard_turn_streams!(b)
        O._discard_turn_streams!(a)
    end
    @test O._TURN_BUFFER_RESERVED[] == 0

    v = _tv_sequence(Int[])[1]
    spec = only(line(v))
    art = RunArtifact(;storage=:memory,record_turn_values=true)
    t = TrackingTask((spec,);policy,artifact=art)
    r = rep()
    execute!(t,r;turns=3)
    for i in 1:2
        set_param!(spec,:hkick,delay(v,i))
        execute!(t,r;turns=2)
        @test vec(only(turn_value_provenance(art)).values[:,1]) == [0.001*j for j in (i+2):(i+3)]
    end
    set_param!(spec,:hkick,delay(v,4))
    @test_throws "insufficient history" execute!(t,r)
    @test t.next_turn[] == 7

    # At turn one the delayed draw is turn zero's innovation only if
    # both use the same counter settings.
    for changed in (false,true)
        set_global_rng!(seed=42,method=:philox)
        a1 = RandomWalk(1e-6;rng_id=9120394)
        a2 = delay(WhiteNoise(1e-6;rng_id=9120394),1)
        probe = TrackingTask(line(a1+a2);policy)
        execute!(probe,rep())
        @test isempty(probe.reported_sharing)
        changed && set_global_rng!(seed=43,method=:philox)
        logs,_ = Test.collect_test_logs(() -> execute!(probe,rep()))
        @test count(l -> occursin("overlap on rng_id",l.message),logs) == Int(!changed)
    end
end

@testset "Scheduled segments share one generator and concurrent tasks admit one owner" begin
    O = Octopus
    calls = Int[]
    pair = _tv_sequence(calls)
    kick(x) = CorrectorSpec{Float64}(hkick=x,tilt=x,ref_tilt=.5*x)
    bp = BPMObserver("mid")
    schedule = ScheduledObserver(bp,AtTurns([1,3,7,10]))
    policy = CPUThreadsExecutionPolicy(turn_value_buffer=7,threads=1)
    t = TrackingTask((kick(pair[1]),schedule,kick(pair[2]));policy)
    beam = _tv_coordinates(Float64,false)
    control = _tv_coordinates(Float64,false)
    for count in (5,7)
        execute!(t,beam;turns=count)
    end
    @test bp.turns == [1,3,7,10]
    @test length(t.plan_cache) == 2 && calls == collect(0:11)
    for i in 1:12
        execute!(TrackingTask((kick(0.001*i),kick(-0.002*i));policy),control)
    end
    @test isequal(coordinate_arrays(beam),coordinate_arrays(control))

    x = RandomWalk(1e-6;rng_id=9120398)
    tasks = ntuple(_->TrackingTask((kick(x),);policy),2)
    function attempt(task)
        b = _tv_coordinates(Float64,false)
        try
            execute!(task,b)
            return :advanced
        catch err
            err isa ArgumentError && occursin("another task",err.msg) || rethrow()
            return :refused
        end
    end
    attempts = map(task -> Threads.@spawn(attempt(task)),tasks)
    @test sort(collect(fetch.(attempts))) == [:advanced,:refused]
    @test sum(task.next_turn[] for task in tasks) == 1
end

# A child roll changes the parent's two faces. Its stored precision
# depends on whether a typed constructor or a later write supplied it.
@testset "Live design rolls reach the girder in their construction precision" begin
    O = Octopus
    for route in (:typed,:assigned,:setter,:flexible,:override,:assembly)
        function build(t)
            b = SBendSpec{Float32}(L=1.,angle=.5)
            if route === :typed
                b = SBendSpec{Float32}(L=1.,angle=.5,ref_tilt=t)
            elseif route === :assigned
                b.ref_tilt = t
            elseif route === :setter
                set_param!(b,:ref_tilt,t)
            elseif route === :flexible
                b = ElementSpec{:sbend}(merge(params(b),Dict(:ref_tilt=>t)))
            end
            item = route === :assembly ? BeamLine("C",b;numeric_type=Float32,ref_tilt=t) : b
            line = BeamLine("G",item;x_offset=.001,misalign_convention=:madx)
            route === :override && (line[1].ref_tilt=t)
            return line
        end
        v = TurnValue([0.,pi/2,-.1];nominal=pi/2,name="roll")
        live = build(v)
        tables = Dict{String,Any}()
        snapshot = machine_toml(Machine(Lattice(live;eltype=Float32)),tables)
        restored = parse_machine(snapshot;tables)[:G].line
        for assembly in (live,restored)
            op,plan = _tv_bound(assembly,Float32)
            @test _tv_map(op) == _tv_map(compile_runtime(build(pi/2)))
            @test only(plan.columns).field == "ref_tilt"
            O._turn_window!(plan,0,3)
            for n in 0:2
                O._refresh_plan!(plan,nothing,n)
                current = O._update(op,TrackingContext(turn=n))
                @test isequal(_tv_map(current),_tv_map(compile_runtime(build(turn_value(v,n)))))
            end
            O._restore_plan!(plan)
        end
    end
    l = BeamLine("R",DriftSpec(L=1.))
    l[1].x_pitch = 1e-4*TURN
    @test turn_value(O._cross_backend_in_precision(l,BigFloat)[1].x_pitch,2) == 2e-4
end

@testset "Moving frames and shared placement overrides retain their recorded paths" begin
    O = Octopus
    for T in (Float32,Float64)
        v = TurnValue([0.,.012,-.021];name="pose")
        lens = QuadrupoleSpec{T}(;name="Q",L=.3,k1=.1+v,x_offset=v,tilt=v)
        cell = BeamLine("A",lens,lens;y_pitch=v*.01)
        original = Lattice(BeamLine("R",cell,cell);eltype=T)
        derived = with_overrides(original,"R/A[2]/Q[2]" => (x_offset=-v,tilt=0.))
        art = RunArtifact(;storage=:memory,record_turn_values=true)
        task = TrackingTask(derived;artifact=art,loss_report=false)
        r = _tv_coordinates(T,false)
        execute!(task,r;turns=3)
        saved = only(turn_value_provenance(art))
        @test only(saved.sources).name == "pose"
        @test allunique(saved.field_labels)
        @test saved.values[:,1] == [0.,.012,-.021]
        paths = getproperty.(placement_table(derived),:path)
        for (index,path) in enumerate(paths)
            columns = findall(c -> c.name == path && c.index == index,saved.placements)
            inputs = Dict(saved.placements[j].field=>saved.fields[:,j] for j in columns)
            @test inputs["x_offset"] == (index == 4 ? -1 : 1) .* saved.values[:,1]
            @test haskey(inputs,"tilt") == (index != 4)
            @test inputs["kn[2]"] == .1 .+ saved.values[:,1]
        end
        @test [(p.name,p.index) for p in saved.placements if p.kind === :line] == [("R/A",1),("R/A[2]",3)]
        close(art.image)
    end
    a = BeamLine("G";x_offset=1e-4*TURN)
    b = BeamLine("G",QuadrupoleSpec(L=.4,k1=1.);x_offset=2e-4*TURN)
    t = TrackingTask((a,a,b))
    O._runtime_entries(t)
    @test allunique(O._turn_layout((O._turn_plan(t),)).header.field_labels)
    cavity = ThinRFCavitySpec(1e6;strength=1e-4,gamma0=5.,x_offset=1e-4*TURN)
    _,p = _tv_bound(cavity,Float64)
    @test p.program === nothing && !any(b -> occursin("reference_program",b.label),p.bindings)
end

function _tv_nested_motion(T,q,mode)
    bend = SBendSpec{T}(;L=1.,h=.05,b0=.05,x_pitch=q*1e-3,y_offset=1e-4,
                       ref_tilt=q,misalign_convention=mode)
    group = BeamLine("B",bend,QuadrupoleSpec{T}(L=.1,k1=.2+q,tilt=q);
                     x_offset=q*1e-3,ref_tilt=-q)
    outer = BeamLine("C",group,DriftSpec{T}(L=.2);x_offset=1e-3)
    return (outer,ThinRFCavitySpec{T}(;harmon=1,strength=0.,gamma0=3.,x_offset=q),
            ApertureSpec{T}(;x_limit=1.,y_limit=1.,tilt=q))
end

function _tv_frame_refresh_cost(plan)
    O = Octopus
    O._refresh_plan!(plan,nothing,0)
    return least_allocated(() -> O._refresh_plan!(plan,nothing,0))
end

@testset "Placement refresh keeps mixed frame bindings unboxed" begin
    O = Octopus
    for T in (Float32,Float64)
        v = TurnProgram([.002];name="alignment")
        member = SBendSpec{T}(L=.1,h=.05,b0=.05,ref_tilt=v)
        girder = BeamLine("girder",member,DriftSpec{T}(L=.01);x_offset=v*.01,y_pitch=v*.005,
                          misalign_convention=:madx)
        task = TrackingTask((BeamLine("P",girder;x_offset=.0001),))
        O._runtime_entries(task)
        plan = O._turn_plan(task)
        @test length(plan.bindings) == 3
        @test _tv_frame_refresh_cost(plan) == 0
        O._restore_plan!(plan)
    end
end

@testset "Live frames follow fresh numeric maps through a curved assembly and task binds" begin
    O = Octopus
    for T in (Float32,Float64), mode in (:bmad,:madx)
        v = TurnValue([0.,.02,-.03];name="angle")
        line(x) = _tv_nested_motion(T,x,mode)
        policy = CPUThreadsExecutionPolicy(threads=4,turn_value_buffer=7)
        task = TrackingTask(line(v);policy,loss_report=false)
        r,s = _tv_coordinates(T,false),_tv_coordinates(T,false)
        for n in 0:2
            execute!(task,r)
            ref = TrackingTask(line(turn_value(v,n));policy,loss_report=false)
            execute!(ref,s)
            @test isequal(coordinate_arrays(r),coordinate_arrays(s))
            p = O._turn_plan(task)
            O._turn_window!(p,n,1)
            O._refresh_plan!(p,nothing,n)
            entries = O._physics_line(O._runtime_entries(task,r))
            actual = map(_tv_map,O._update_line(entries,TrackingContext(turn=n)))
            want = map(_tv_map,O._physics_line(O._runtime_entries(ref,s)))
            @test actual[1:2] == want[1:2]
            @test (n == 0 ? actual[2] : actual[2][1]) isa O.ThinRFCavity
            O._restore_plan!(p)
        end
    end
end

@testset "Long CPU assemblies refresh both faces and their contents" begin
    O = Octopus
    for T in (Float32,Float64)
        drift = DriftSpec{T}(L=.002)
        count = O._HOST_FUSION_LIMIT + 1
        line(q) = BeamLine("long",ntuple(_ -> drift,count)...,
            ThinQuadrupoleSpec{T}(k1l=.03+q);x_offset=q,y_pitch=.01*q,ref_tilt=-q)
        v = TurnValue([.002,0.,-.003];name="motion")
        a,b = _tv_coordinates(T,false),_tv_coordinates(T,false)
        policy = CPUThreadsExecutionPolicy(threads=4)
        task = TrackingTask(line(v);policy,loss_report=false)
        execute!(task,a;turns=3)
        for n in 0:2
            execute!(TrackingTask(line(turn_value(v,n));policy,loss_report=false),b)
        end
        @test isequal(coordinate_arrays(a),coordinate_arrays(b))
        @test all(x->all(isfinite,x),coordinate_arrays(a))
    end
end

# An omitted static face and an inactive dynamic face select different
# CUDA kernels. Check the existing G base allowance at the final scale,
# without envelope enlargement. CPU replay and numeric frame fields
# remain bitwise. This comparison concerns the two device kernels.
function _tv_frame_tracking_check(actual,expected,device)
    for (x,y) in zip(actual,expected)
        @test all(isfinite,x) && all(isfinite,y)
        if device
            @test maximum(abs,x.-y) <= Octopus._ROUNDING_G * eps(eltype(y)) * maximum(abs,y)
        else
            @test isequal(x,y)
        end
    end
end

@testset "A moving Gaussian keeps its handle, nominal fields and luminosity" begin
    O = Octopus
    for device in (false,true)
        if device && !CUDA_TESTS_ACTIVE
            @test_skip "CUDA unavailable for moving Gaussian placements"
            continue
        end
        p = device ? CUDAExecutionPolicy(turn_value_buffer=7) :
                     CPUThreadsExecutionPolicy(threads=4,turn_value_buffer=7)
        for T in (Float32,Float64)
            g(x) = GaussianStrongBeamSpec{T}(;kbb=1e-9*(1+x),klum=1.,
                beta=(1.,1.),sigma=(.001,.001),ns=3,sigz=.01,
                x_offset=x*1e-4,y_pitch=x*1e-5,ref_tilt=-x)
            v = TurnValue([0.,.02,-.01];name="beam motion")
            a,b = _tv_coordinates(T,device),_tv_coordinates(T,device)
            art = device ? nothing : RunArtifact(;storage=:memory,record_turn_values=true)
            task = TrackingTask((g(v),);policy=p,loss_report=false,artifact=art,
                                luminosity_tracking=device ? :isolated : :fused)
            member() = only(O._strong_beams_of(O._physics_line(O._runtime_entries(task,a))))
            original = member()
            nominal = original.thin.kbb
            audit = with_execution_audit(()->execute!(task,a;turns=3))
            @test original === member() && original.thin.kbb === nominal
            @test only(_tv_receipts(audit)).fills == 1
            for n in 0:2
                execute!(TrackingTask((g(turn_value(v,n)),);policy=p,loss_report=false),b;start_turn=n)
            end
            _tv_frame_tracking_check(map(Array,coordinate_arrays(a)),map(Array,coordinate_arrays(b)),device)
            if device
                launches = [r.values for r in execution_receipts(audit) if r.consumer === :cuda_weak_strong_launch]
                @test length(launches)==3 && all(r -> r.element === :wrapped,launches)
            else
                signal = read(TaskOutput(art),:luminosity;name="strong_beam_1")
                @test signal.turn == [0,1,2] && all(>(0),signal.value)
                @test only(turn_value_provenance(art)).rows == 3
                close(art.image)
            end
        end
    end
end

@testset "Invalid placement leaves the previous window and both beams intact" begin
    for pair in (false,true)
        policy = CPUThreadsExecutionPolicy(threads=1,turn_value_buffer=7)
        make(i) = Beam(17,policy,Float32;reference=ReferenceParticle(:proton;E0=2.5e9),
                       npart=1e10,emit=(1e-8,1e-8,1e-4),rng_id=61120+i)
        art = RunArtifact(;storage=:memory,append=true,machine_snapshot=false,record_turn_values=true)
        function trial(x)
            line = (DriftSpec{Float32}(L=.1,x_offset=x),)
            pair ? StrongStrongTask((DriftSpec{Float32}(L=.1),),line;policy,artifact=art,loss_report=false) :
                   TrackingTask(line;policy,artifact=art,loss_report=false)
        end
        beams = pair ? (make(1),make(2)) : (make(1),)
        execute!(trial(1e-6*TURN),beams...;turns=2)
        saved = map(b -> map(copy,coordinate_arrays(b)),beams)
        rejected = trial(TurnValue([1e100];name="offset"))
        @test_throws "x_offset" execute!(rejected,beams...;start_turn=0)
        @test only(read(TaskOutput(art),:execution).current_turn) == 1
        @test only(turn_value_provenance(art)).rows == 2
        @test map(coordinate_arrays,beams) == saved && rejected.next_turn[] == 0
        close(art.image)
    end
end

@testset "Placement alone retains static magnet warnings" begin
    for (make,message) in (
        (v -> SolenoidSpec(;L=1.,h=.01,nst=1,ks=.8,x_offset=v),"not converged"),
        (v -> DriftSpec(;L=1.,fint1=.5,x_offset=v),"feed the hard-edge"),
        (v -> SBendSpec(;L=1.,h=.8,b0=.8,nst=1,bend_model=:drift_kick,
                         bend_fringe=false,x_offset=v),"drift-kick integration"))
        for v in (0.,TurnValue([0.,1e-5];name="step"))
            logs = first(Test.collect_test_logs() do
                t = TrackingTask((make(v),);loss_report=false)
                execute!(t,Phase6DRep(ntuple(_ -> zeros(1),6)...);turns=2)
            end)
            @test count(l -> occursin(message,string(l.message)),logs) == 1
        end
    end
end

@testset "Bare and prepared frames cross zero without applying an identity patch" begin
    O = Octopus
    for device in (false,true)
        if device && !CUDA_TESTS_ACTIVE
            @test_skip "CUDA unavailable for moving nested frames"
            continue
        end
        policy = device ? CUDAExecutionPolicy(turn_value_buffer=7) :
                          CPUThreadsExecutionPolicy(threads=4,turn_value_buffer=7)
        for T in (Float32,Float64)
            drive = TurnValue([.02,0.,-.01];name="swing",nominal=.005)
            function frame(q)
                inner = ThinQuadrupoleSpec{T}(k1l=.15,x_offset=q*1e-3,ref_tilt=q)
                BeamLine("outer",BeamLine("inner",inner;tilt=q);y_offset=.001*q)
            end
            a,b = _tv_coordinates(T,device),_tv_coordinates(T,device)
            # No turn context selects the nominal map.
            track!(a,(compile_runtime(frame(drive)),),1;policy)
            track!(b,(compile_runtime(frame(.005)),),1;policy)
            snapshot(r) = map(Array,coordinate_arrays(r))
            _tv_frame_tracking_check(snapshot(a),snapshot(b),device)
            task = TrackingTask((frame(drive),);policy,loss_report=false)
            execute!(task,a;turns=3)
            for n in 0:2
                execute!(TrackingTask((frame(turn_value(drive,n)),);policy,loss_report=false),b;start_turn=n)
            end
            @test all(xs -> all(isfinite,xs),snapshot(a))
            _tv_frame_tracking_check(snapshot(a),snapshot(b),device)
            # A disabled transform must not run the drift to the face.
            # The marker also keeps its identity at a nonzero body error.
            data = (T[-0.],T[2],ntuple(_->zeros(T,1),4)...)
            r = Phase6DRep(map(a -> device ? O.CUDA.CuArray(a) : copy(a),data)...)
            marker = MarkerSpec{T}(x_offset=drive)
            execute!(TrackingTask((marker,);policy,loss_report=false),r;turns=3)
            @test isequal(snapshot(r),data)
        end
    end
end

struct _FrameHit <: Octopus.AbstractBeamAction
    turns::Vector{Int}
end
Octopus.apply_action!(a::_FrameHit,ctx::TrackingContext,rep) = (push!(a.turns,ctx.turn);nothing)

@testset "The selected placement segment consumes its schedule decision once" begin
    for device in (false,true)
        if device && !CUDA_TESTS_ACTIVE
            @test_skip "CUDA unavailable for the preflight schedule"
            continue
        end
        p = device ? CUDAExecutionPolicy() : CPUThreadsExecutionPolicy(threads=1)
        for paired in (false,true)
            calls,hits = Int[],Int[]
            hook = ScheduledAction(_FrameHit(hits),PredicateSchedule(ctx ->
                (push!(calls,ctx.turn); isodd(length(calls)))))
            line = (DriftSpec(L=.1,x_offset=1e-6*TURN),hook)
            art = RunArtifact(storage=:memory,machine_snapshot=false)
            task = paired ? StrongStrongTask(line,(DriftSpec(L=.1),);policy=p,artifact=art) :
                            TrackingTask(line;policy=p,artifact=art)
            beam(i) = Beam(16,p,Float64;rng_id=61240+i,reference=ReferenceParticle(:proton;E0=2.5e9),
                           npart=1e10,emit=(1e-8,1e-8,1e-4))
            beams = paired ? (beam(1),beam(2)) : (beam(1),)
            execute!(task,beams...;turns=3)
            @test calls == [0,1,2]
            @test hits == [0,2]
            close(art.image)
        end
    end
end

@testset "A generator rebind cannot manufacture missing delay history" begin
    for order in ((1,2),(2,1))
        v = _tv_sequence(Int[])[1]
        spec = HKickerSpec(;hkick=v)
        t = TrackingTask((spec,))
        r = Phase6DRep((zeros(2) for _ in 1:6)...)
        execute!(t,r;turns=3)
        set_param!(spec,:hkick,delay(v,order[1])+delay(v,order[2]))
        @test_throws "insufficient history" execute!(t,r)
        @test t.next_turn[] == 3
    end
end

@testset "Spectral admission checks the result before warning and keeps valid provenance" begin
    @test Octopus._spectral_bin_frequency(2,8,1e308) == 2.5e307
    @test_logs @test_throws ArgumentError spectral_turn_table(:flat,1e50,(0.1,.11);
        turns=1024,seed=1,rng_id=1,T=Float32)
    @test_logs @test_throws ArgumentError spectral_turn_table("huge"=>f->1e280,1e-300,
        (1/64,.02);turns=64,seed=1,rng_id=1)
    @test_throws ArgumentError SpectralNoise(1.,(nextfloat(0.),1.),:flat;turns=128,rng_id=1,f_rev=2.)
    s = (kind=:spectral,rows=64,sha256=repeat("a",64),rng_id=UInt64(1),seed=UInt64(2),
         lanes=(1,),outputs=1,method=:philox,sigma=1.,band=(.01,.5),spectrum="flat",
         f_rev=nothing,amplitudes=:fixed)
    @test Octopus._ra_tv_source(s,"probe") === nothing  # previous positive-band record
    for bad in ((;band=(-1.,.5)),(;spectrum=""),(;f_rev=-1.),(;band=(0.,.5)),(;dc=:included))
        @test_throws ArgumentError Octopus._ra_tv_source(merge(s,bad),"probe")
    end
    v = SpectralNoise(1.,(1/64,.5),:flat;turns=64,rng_id=77)
    function plan(x,k)
        r = Octopus._TurnRow(;seed=k)
        Octopus._turn_field!(r,x)
        return (;row=r,columns=())
    end
    p = (plan(v,1),plan(delay(v,1),2))
    @test only(p[1].row.tables).digest != only(p[2].row.tables).digest
    @test_throws "two seeds" Octopus._check_turn_sources!(Set{String}(),p,0,1,(),())
end

@testset "Spectral DC uses one real coefficient and one weight" begin
    O = Octopus
    for N in (127,128), law in (:fixed,:rayleigh)
        seed, id, lane = UInt64(420), UInt64(511), 7
        kw = (;turns=N,seed,rng_id=id,lane,amplitudes=law)
        tab = spectral_turn_table(:flat,1.,(0.,.5);kw...)
        x = vec(tab.source.values)
        X = O.rfft(x)
        u = O.octopus_uniform01(seed,O.RNG_PHILOX,lane,id,0,1,Float64)
        dc = law === :fixed ? (cos(2pi*u)>=0 ? 1. : -1.) :
            O.octopus_normal(seed,O.RNG_PHILOX,lane,id,0,1,Float64)
        @test isapprox(real(X[1]),sqrt(N)*dc;atol=1e-12)
        @test O._source_receipt(tab.source).dc === :included
        if law === :fixed
            @test maximum(abs.(abs2.(X) .- N)) <= N*1e-12
            @test abs(sum(abs2,x)/N - 1) <= 1e-12
        end
        for shape in (:pink, "inverse" => f -> 1/f)
            a = spectral_turn_table(shape,1.,(0.,.5);kw...,name="custom")
            b = spectral_turn_table(shape,1.,(1/N,.5);kw...)
            @test a.source.values == b.source.values
            @test O._source_receipt(a.source).dc === :skipped
            @test O._source_receipt(b.source).dc === :excluded
        end
    end
end

@testset "Joint spectral noise follows complex coherence in each frequency band" begin
    O = Octopus
    # E[X1 conj(X2)] / sqrt(P1 P2), with the phase changing by band.
    # Each band has m independent interior bins. The standard deviation
    # of the normalized complex cross-power is at most 1/sqrt(m).
    N = 32768
    rho(f) = f <= 1/8 ? 1.0 : f <= 1/4 ? 0.6im : f <= 3/8 ? 0.0 : -0.5
    S(f) = [1 2rho(f); 2conj(rho(f)) 4]
    for law in (:fixed,:rayleigh)
        v = SpectralNoise((1.,3.),(0.,.5),"pair"=>S;turns=N,rng_id=901,
                          lanes=(5,9),amplitudes=law)
        row = O._TurnRow(;seed=200)
        O._turn_field!(row,v[1]+v[2])
        table = only(row.tables)
        @test size(table.values) == (N,2)
        a,b = map(j -> O.rfft(table.values[:,j]) ./ (sqrt(N)*(j==1 ? 1 : 3)),1:2)
        for g in 1:4
            bins = ((g-1)*N÷8+1):min(g*N÷8,N÷2-1)
            m = length(bins)
            z = sum(a[k+1]*conj(b[k+1]) for k in bins)/m
            @test abs(z-rho(first(bins)/N)) < 6/sqrt(m)
            for x in (a,b)
                @test abs(sum(abs2(x[k+1]) for k in bins)/m-1) < 6/sqrt(m)
            end
        end
    end
end

@testset "Spectral inputs reject impossible densities without warning or stream claims" begin
    O = Octopus
    id = O._unheld_rng_id(O.next_rng_id!()+1_000_000)
    joint = (1.,2.)
    shape = "unit" => f -> [1. 0.;0. 1.]
    args = (;rng_id=id,turns=8,lanes=(1,2))
    for bad in (f->NaN, f->-Inf, f->-1., f->true, f->f==0 ? 0. : Inf)
        @test_logs @test_throws ArgumentError SpectralNoise(1.,(0.,.5),"bad"=>bad;turns=8,rng_id=id)
    end
    for M in ([1 0;1 1], [1 2;2 1], [1 NaN;NaN 1], [1 im;-im 1], ones(3,3), 1, zeros(2,2))
        @test_logs @test_throws ArgumentError SpectralNoise(joint,(0.,.5),"bad"=>f->M;args...)
    end
    @test_logs @test_throws ArgumentError SpectralNoise(joint,(.125,.5),"nyquist"=>f->[1 im;-im 1];args...)
    for lanes in (nothing,(1,1),(1,),(-1,2),(true,2),(0,2),(1,O._TURN_LANE_MAX+1))
        @test_logs @test_throws ArgumentError SpectralNoise(joint,(0.,.5),shape;args...,lanes)
    end
    @test_logs @test_throws ArgumentError SpectralNoise(joint,(0.,.5),shape;args...,lane=2)
    @test_logs @test_throws ArgumentError SpectralNoise(1.,(0.,.5),:flat;args...)
    @test_logs @test_throws ArgumentError spectral_turn_table(:pink,1.,(0.,.001);seed=1,rng_id=id,turns=8)
    @test_logs @test_throws ArgumentError spectral_turn_table(shape,joint,(0.,.5);seed=1,args...,lanes=(3,3))
    @test !O._rng_id_held(id)
    @test_logs (:warn,r"only 1 bin") spectral_turn_table(:flat,1.,(0.,.001);seed=1,rng_id=id,turns=8)
    for ctor in (SpectralNoise,spectral_turn_table)
        @test turn_source_option_schema(ctor).lanes.consumer === :turn_values
    end
    # Independent diagonal channels give the original scalar streams,
    # including the sign, the lane in the turn slot and the Nyquist weight.
    for law in (:fixed,:rayleigh)
        multi = spectral_turn_table(shape,[1.,2.],(0.,.5);seed=23,turns=128,rng_id=id,
                                    amplitudes=law,lanes=[0,7])
        for (j,lane) in enumerate((0,7))
            v = spectral_turn_table(:flat,j,(0.,.5);seed=23,turns=128,rng_id=id,amplitudes=law,lane)
            @test multi.source.values[:,j] ≈ vec(v.source.values) rtol=1e-13
        end
    end
    for (preset,status) in ((:pink,:skipped),(:flat,:included))
        x = spectral_turn_table(preset,.001,(0.,.5);seed=11,rng_id=id,turns=128,name="offline")
        tables = Dict{String,Any}()
        latin = Lattice(BeamLine("S",HKickerSpec(hkick=x)))
        text = machine_toml(Machine(latin),tables)
        lat = parse_machine(text;tables)[:S]
        @test machine_toml(Machine(lat)) == text
        a = RunArtifact(;storage=:memory)
        execute!(TrackingTask(lat;artifact=a),_tv_coordinates(Float64,false))
        meta = only(only(turn_value_provenance(a)).sources)
        @test meta.name == "offline" && meta.dc === status && meta.sha256 == x.source.digest
    end
end

@testset "A task reuses spectra across retunes and validates the sampled shape" begin
    O = Octopus
    set_global_rng!(seed=100,method=:philox)
    scale = @knob spectral_gain = 1.
    a = Ref(0.1)
    shape = "custom" => f -> 1 + a[]*f
    kw = (;rng_id=192755,turns=128,lane=3)
    noise = SpectralNoise(1e-5,(0.,.5),shape;kw...)
    h = HKickerSpec(hkick=scale*noise)
    t = TrackingTask((h,))
    r = _tv_coordinates(Float64,false)
    tab() = only(O._turn_plan(t).row.tables)
    cache = t.turn_streams.spectra
    try
        execute!(t,r)
        first = tab()
        plan = O._turn_plan(t)
        @test cache.syntheses == 1
        set_knob!(scale,2.)
        execute!(t,r)
        @test O._turn_plan(t) !== plan && first === tab() && cache.syntheses == 1
        set_global_rng!(seed=101,method=:philox)
        @test_logs (:warn,r"synthesised under seed") match_mode=:any execute!(t,r)
        @test first === tab() && cache.syntheses == 1
        set_knob!(scale,3.)
        execute!(t,r)
        current = tab()
        @test current !== first && first.digest != current.digest && cache.syntheses == 2
        @test current.digest == spectral_turn_table(shape,1e-5,(0.,.5);seed=101,kw...).source.digest
        a[] = 0.3
        set_knob!(scale,4.)
        @test_throws "changed after construction" execute!(t,r)
        @test current === tab() && t.next_turn[] == 4 && cache.syntheses == 2
        # Same label, function object and seed. Changed samples mean a new key.
        set_param!(h,:hkick,SpectralNoise(1e-5,(0.,.5),shape;kw...))
        execute!(t,r)
        @test current.digest != tab().digest && cache.syntheses == 3
        @test sum(length,cache.lines) == 1
        set_param!(h,:hkick,0.0)
        execute!(t,r)
        @test all(isempty,cache.lines)
    finally
        O._forget_knob!("spectral_gain")
    end
end

@testset "Joint spectral sources reach both task kinds, both beams and the writer" begin
    O = Octopus
    set_global_rng!(seed=303,method=:philox)
    shape = "coupled" => f -> f == 0 ? Inf : [1. .7;.7 1.]
    kw = (;rng_id=9120347,lanes=(7,3),turns=128,amplitudes=:rayleigh)
    v = SpectralNoise((1e-6,2e-6),(0.,.5),shape;kw...)
    ref = spectral_turn_table(shape,(1e-6,2e-6),(0.,.5);seed=303,kw...)
    @test v.source.bins == 1:64
    @test occursin("lanes=(7, 3)",string(v[2]))
    @test turn_value(delay(v[2],1),3) == ref.source.values[3,2]
    @test_throws "spectral shape" machine_toml(Machine(Lattice(BeamLine("J",HKickerSpec(hkick=v[2])))))
    for device in (false,true)
        if device && !CUDA_TESTS_ACTIVE
            @test_skip "no CUDA for joint noise replay"
            continue
        end
        p = device ? CUDAExecutionPolicy(turn_value_buffer=7) :
                     CPUThreadsExecutionPolicy(threads=4,turn_value_buffer=7)
        for T in (Float32,Float64), paired in (false,true)
            mktempdir() do dir
                art = RunArtifact(joinpath(dir,"joint.h5");append=true,record_turn_values=true)
                make(x) = HKickerSpec{T}(hkick=x)
                input(i) = Beam(17,p,T;rng_id=100+i,emit=(1e-8,1e-9,1e-6),
                                reference=ReferenceParticle(:proton;E0=2.5e9))
                beams = ntuple(input,paired ? 2 : 1)
                control = ntuple(input,length(beams))
                task = paired ? StrongStrongTask((make(v[1]),),(make(v[2]),);policy=p,artifact=art) :
                                TrackingTask((make(v[1]),make(v[2]));policy=p,artifact=art)
                execute!(task,beams...;turns=3)
                execute!(task,beams...;turns=2)
                @test task.turn_streams.spectra.syntheses == 1
                @test isempty(task.reported_sharing)
                @test task.next_turn[] == 5
                if paired
                    one,two = task.turn_streams.spectra.lines
                    @test only(values(one)) === only(values(two))
                end
                windows = turn_value_provenance(art)
                @test [w.rows for w in windows] == [3,2]
                for w in windows
                    s = only(w.sources)
                    @test s.kind === :spectral && s.outputs == 2 && s.dc === :skipped
                    @test s.lanes == (7,3) && s.sigma == (1e-6,2e-6) && s.amplitudes === :rayleigh
                    @test s.sha256 == ref.source.digest && s.seed == 303 && s.method === :philox
                    @test s.shape_sha256 == v.source.fingerprint
                    @test w.fields == w.values == ref.source.values[w.first_turn .+ (1:w.rows),:]
                end
                for i in 1:5
                    x,y = ref.source.values[i,:]
                    replay = paired ? StrongStrongTask((make(x),),(make(y),);policy=p) :
                                      TrackingTask((make(x),make(y));policy=p)
                    execute!(replay,control...)
                end
                for (a,b) in zip(beams,control)
                    @test all(x -> all(isfinite,x),coordinate_arrays(a))
                    @test map(Array,coordinate_arrays(a)) == map(Array,coordinate_arrays(b))
                end
            end
        end
    end
end

@testset "Spectral cache and admission distinguish shape and storage" begin
    O = Octopus
    id = O._unheld_rng_id(O.next_rng_id!()+1_000_000)
    alias(f) = SpectralNoise(1e-5,(1/64,.5),"custom"=>f;turns=64,rng_id=id)
    a,b = alias(O._spectral_flat),alias(O._spectral_pink)
    c = O._SpectralCache()
    r = O._TurnRow(;seed=7,spectra=O._SpectralBuild(c))
    O._turn_field!(r,a+b)
    @test c.syntheses == 2 && r.tables[1] !== r.tables[2]
    @test r.tables[1].values[1] == turn_value(a,0;seed=7)
    @test r.tables[2].values[1] == turn_value(b,0;seed=7)
    for y in (0.,1e-20)
        @test_throws ArgumentError SpectralNoise((1.,1.),(.01,.5),"bad"=>f->[1. 1e-8;1e-8 y];
            turns=128,rng_id=id,lanes=(1,2))
    end
    @test_logs @test_throws ArgumentError spectral_turn_table("huge"=>f->1e280,6e-186,
        (1/64,.02);turns=64,seed=1,rng_id=id)
    set_global_rng!(seed=1001,method=:philox)
    x = HKickerSpec(hkick=a)
    t = TrackingTask((PhaseSpaceResetSpec(),x,ApertureSpec(x_limit=1.,y_limit=1.)))
    beam = Phase6DRep((zeros(3) for _ in 1:6)...)
    execute!(t,beam)
    old = only(O._turn_plan(t).row.tables)
    cache = t.turn_streams.spectra
    set_global_rng!(seed=2002,method=:philox)
    @test_throws ArgumentError execute!(t,deepcopy(beam))
    @test only(O._turn_plan(t).row.tables) === old
    @test only(values(cache.lines[1])) === old
    set_global_rng!(seed=1001,method=:philox)
    n = cache.syntheses
    set_param!(x,:hkick,2a)
    execute!(t,beam)
    @test cache.syntheses == n && only(O._turn_plan(t).row.tables) === old
    s = O._source_receipt(O._turn_plan(t).row,1)
    @test_throws ArgumentError O._ra_tv_source(merge(s,(outputs=1,delay=-1,)),"probe")
    @test_throws ArgumentError O._ra_tv_source(merge(s,(outputs=2,spectrum="flat",sigma=(1.,1.),
        lanes=(1,2),shape_sha256=s.sha256)),"probe")
end

@testset "Spectral overlaps include the second lane and actual DC draws" begin
    O = Octopus
    set_global_rng!(seed=44,method=:philox)
    id = O._unheld_rng_id(O.next_rng_id!()+1_000_000)
    kw = (;rng_id=id,turns=128,amplitudes=:rayleigh)
    v = SpectralNoise((1e-6,2e-6),(0.,.5),"joint"=>f->[1 0;0 1];kw...,lanes=(5,1))
    function pair(y)
        t = TrackingTask((HKickerSpec(hkick=v[1]+y),))
        execute!(t,_tv_coordinates(Float64,false))
        t.reported_sharing
    end
    scalar(s,lane) = SpectralNoise(1e-7,(0.,.5),s;kw...,lane)
    @test isempty(pair(v[2]))
    @test isempty(pair(scalar(:flat,6)))
    @test occursin("DC components (1, 2)",only(pair(scalar(:flat,1))))
    @test occursin("bins 1:64",only(pair(scalar(:pink,1))))
    for signal in (v[1],scalar(:pink,1))
        bpm = BPMObserver("DC";rng_id=id,x_noise=1e-6)
        t = TrackingTask((HKickerSpec(hkick=signal),bpm))
        execute!(t,_tv_coordinates(Float64,false);turns=2)
        if signal.source === v.source
            @test occursin("occurrence 0, components (1, 2)",only(t.reported_sharing))
        else
            @test isempty(t.reported_sharing)
        end
    end
end

@testset "Execution measurement keeps spectral tables and generator positions private" begin
    O = Octopus
    policy = CPUThreadsExecutionPolicy(threads=1)
    for paired in (false,true)
        n = SpectralNoise(1e-6,(0.,.5),:flat;rng_id=91010,turns=128)
        w = RandomWalk(1e-7;rng_id=91011)
        h = HKickerSpec(hkick=w+n)
        t = paired ? StrongStrongTask((h,),(h,);policy) : TrackingTask((h,);policy)
        beams = ntuple(i -> Beam(17,policy,Float64;reference=ReferenceParticle(:proton;E0=2.5e9),
                      rng_id=91011+i,emit=(1e-8,1e-9,1e-6)),paired ? 2 : 1)
        execute!(t,beams...)
        cache = t.turn_streams.spectra
        table = only(values(cache.lines[1]))
        coords = map(b -> map(copy,coordinate_arrays(b)),beams)
        gen = only(values(t.turn_streams.committed))
        history = copy(gen.history)
        m = measure_execution(t,beams...;variants=[policy],turns=2,repeats=2)
        @test m.start_turn == 1 && occursin("larger",m.match_rule)
        @test t.next_turn[] == gen.next == 1 && gen.history == history
        @test coords == map(coordinate_arrays,beams)
        @test cache.syntheses == 1 && table === only(values(cache.lines[1]))
        preview = O._measure_task_copy(t,policy)
        @test preview.turn_streams.spectra !== cache && all(isempty,preview.turn_streams.spectra.lines)
        execute!(t,beams...)
        @test only(values(t.turn_streams.committed)).next == 2 && cache.syntheses == 1
    end
end

@testset "Spectral keys include matrix powers before square-root rounding" begin
    O = Octopus
    function source(d)
        SpectralNoise((1.,1.),(0.,.5),"diagonal" => f -> [d 0.;0. 1.];
                      turns=64,rng_id=72930,lanes=(2,3))
    end
    x = 1.04
    @test sqrt(x) == sqrt(nextfloat(x))
    v,w = source(x),source(nextfloat(x))
    cache = O._SpectralCache()
    row = O._TurnRow(;seed=7,spectra=O._SpectralBuild(cache))
    O._turn_field!(row,v[1]+w[1])
    @test v.source.fingerprint != w.source.fingerprint
    @test cache.syntheses == 2
    ref = O._TurnRow(;seed=7)
    O._turn_field!(ref,w[1])
    @test first(row.tables).digest != only(ref.tables).digest
    @test last(row.tables).digest == only(ref.tables).digest
end

@testset "A spectral band given in hertz keeps the bins on its edges" begin
    # Independent count: the band in tunes names the same bins exactly.
    bins(edges,N,f) = Octopus._spectral_plan("band",:flat,1.0,edges,N,f,:fixed).bins
    for N in (1000,1024,10000), f in (78196.75,11245.0,0.1), k in (1,3,9,37,115)
        j = k + 30
        @test bins((k/N,j/N),N,nothing) == k:j
        @test bins((k*f/N,j*f/N),N,f) == k:j
        @test bins((k/N*f,j/N*f),N,f) == k:j
        # An edge a thousandth of a bin away still excludes the bin.
        @test bins(((k+1e-3)*f/N,(j-1e-3)*f/N),N,f) == k+1:j-1
    end
    a = spectral_turn_table(:flat,1.0,(9*78196.75/1000,115*78196.75/1000);
                            f_rev=78196.75,turns=1000,seed=3,rng_id=9)
    b = spectral_turn_table(:flat,1.0,(0.009,0.115);turns=1000,seed=3,rng_id=9)
    @test a.source.values == b.source.values
    # The Nyquist edge has the same rounding. A thousandth above it is out.
    fs = [1000+17.31i for i in 0:400]
    @test count(f -> (5*f/10)/f > 0.5,fs) > 0
    @test all(f -> bins((4*f/10,5*f/10),10,f) == 4:5,fs)
    @test_throws "Nyquist" bins((400.,500.001),1000,1000.5/1.0005)
end

@testset "A stream overlap is reported alike in one window and in several" begin
    set_global_rng!(seed=11,method=:philox)
    kick(v) = HKickerSpec(hkick=v)
    fresh() = Octopus._unheld_rng_id(Octopus.next_rng_id!()+1_000_000)
    function warnings(sources,windows;between=nothing)
        t = TrackingTask(map(kick,sources))
        rep = _tv_coordinates(Float64,false)
        for (i,w) in enumerate(windows)
            i > 1 && between !== nothing && between()
            start = w isa Tuple ? first(w) : nothing
            execute!(t,rep;turns=last(w),start_turn=start)
        end
        return length(t.reported_sharing)
    end
    for windows in ((90,),(30,30,30),(30,0,30,30))
        id = fresh()
        a,b = WhiteNoise(1e-6;rng_id=id),WhiteNoise(1e-6;rng_id=id)
        @test warnings((a,delay(b,40)),windows) == 1
        # The second pink octave reads turn n >> 1. From turn 40 it meets
        # the white draws of turns 40 to 64 only in later windows.
        id = fresh()
        @test warnings((WhiteNoise(1e-6;rng_id=id,lane=65+64),
                        PinkNoise(1e-6;rng_id=id,octaves=5)),((40,windows[1]),windows[2:end]...)) == 1
    end
    # A window placed elsewhere, or a changed seed, starts a new history.
    id = fresh()
    pair() = (WhiteNoise(1e-6;rng_id=id),delay(WhiteNoise(1e-6;rng_id=id),40))
    @test warnings(pair(),(30,(100,30))) == 0
    @test warnings(pair(),(30,30);between=()->set_global_rng!(seed=12,method=:philox)) == 0
end

@testset "The recorded line index counts observers, markers and assembly members" begin
    cpu = CPUThreadsExecutionPolicy(threads=1)
    kick(name=nothing) = KickerSpec(;hkick=TurnValue([1e-6];name="k"),(name === nothing ? (;) : (;name))...)
    still = KickerSpec(;hkick=5e-6)
    probe() = BPMObserver("b";rng_id=Octopus._unheld_rng_id(Octopus.next_rng_id!()+1_000_000))
    ip = StrongStrongCollision(:ip)
    placements(task,beams...) = begin
        audit = with_execution_audit(()->execute!(task,beams...))
        [(p.beam,p.index,p.name) for r in execution_receipts(audit) if r.consumer === :turn_values
                                 for p in r.values.placements]
    end
    rep() = _tv_coordinates(Float64,false)
    for front in ((),(probe(),),(ip,),(DriftSpec(L=1),probe(),still,ip))
        line = (front...,kick(),still,kick("named"))
        n = length(front)
        @test placements(TrackingTask(line;policy=cpu),rep()) == [(1,n+1,"#$(n+1)"),(1,n+3,"named")]
        @test all(j -> line[j] isa ElementSpec{:kicker}, (n+1,n+3))
    end
    # A lattice's own table numbers the same placements, including the
    # members of a rolled assembly that holds a marker.
    girder = BeamLine("G",ip,kick("K1"),still,kick("K2");tilt=1e-3)
    ring = BeamLine("R",DriftSpec(L=1),probe(),girder,ip,kick("K3"))
    rows = placement_table(ring)
    table = Dict(r.path => i for (i,r) in pairs(rows))
    seen = placements(TrackingTask(ring;policy=cpu),rep())
    @test length(seen) == 3 && all(p -> table[p[3]] == p[2],seen)
    beam(i) = Beam(8,cpu,Float64;reference=ReferenceParticle(:proton;E0=1e10),npart=1e9,
                   emit=(1e-8,1e-8,1e-5),rng_id=73100+i)
    solver = GaussianPoissonSolver(;slicing=LongitudinalSlicing(nslices=1))
    cross = StrongStrongCollision(:ip;poisson_solver=solver)
    pair = StrongStrongTask((probe(),kick(),cross,kick()),(cross,kick());policy=cpu)
    @test placements(pair,beam(1),beam(2)) == [(1,2,"#2"),(1,4,"#4"),(2,2,"#2")]
end

@testset "set_param! rejects construction-only magnet names before storage" begin
    O = Octopus
    function refused(spec, key, value, remedy)
        before = copy(params(spec))
        epoch = O._spec_epoch()
        err = try
            set_param!(spec,key,value)
            nothing
        catch e
            e
        end
        @test err isa ArgumentError && occursin("`$key`",err.msg) && occursin(remedy,err.msg)
        @test isequal(params(spec),before) && O._spec_epoch() == epoch
    end
    drive = TurnValue([0.25,-0.125]; nominal=0.0625,name="gradient")
    # The fold registry is independently checked at each constructor. Only
    # thin multipoles fold their integrated strengths again at compile.
    for (k,aliases) in O._FOLDED_NAMED_STRENGTHS
        thin = element_meta(k).runtime_type === ThinMultipole
        normal, skew = get(O._FOLDED_TUPLE_KEYS,k,(:kn,:ks))
        ctor = element_meta(k).friendly_constructor
        kwargs = thin ? (;) : (;L=0.4)
        for (n,s,i) in aliases, (key,slot) in ((n,normal),(s,skew))
            spec = ctor(;kwargs...)
            empty_map = compile_runtime(spec)
            built = ctor(;kwargs...,key=>0.25)
            if thin
                set_param!(spec,key,0.25)
            else
                for value in (0.25,drive)
                    refused(ctor(;kwargs...),key,value,"$slot[$(i+1)]")
                end
                set_param!(spec,slot,ntuple(j -> j == i+1 ? 0.25 : 0.0,i+1))
            end
            @test compile_runtime(spec) === compile_runtime(built) !== empty_map
        end
    end
    for (name,slot) in ((:k1,:kn),(:k1s,:ks)), value in (0.25,drive)
        q = QuadrupoleSpec(L=0.4,k1=0.1,x_offset=TurnValue([0.,1e-4];name="dx"))
        refused(q,name,value,"$slot[2]")
    end
    refused(SBendSpec(L=0.4),:angle,0.1,"`h` and `b0`")
    refused(RBendSpec(L=0.4,angle=0.1),:chord,0.5,"`L`")
    q = QuadrupoleSpec(L=0.4)
    set_param!(q,:survey_note,"west")
    @test q.survey_note == "west"
end

@testset "Thick magnet tuple updates reach cached static and live lines" begin
    cpu = CPUThreadsExecutionPolicy(threads=1)
    for T in (Float32,Float64), (key,slot) in ((:k1,:kn),(:k1s,:ks)),
        moving in (false,true), live in (false,true)
        dx = moving ? TurnValue([1e-4,-1e-4];name="dx") : 1e-4
        g = live ? TurnValue([0.25,-0.125];nominal=0.0625,name="gradient") : 0.25
        q = QuadrupoleSpec{T}(;L=0.4,x_offset=dx)
        task = TrackingTask((q,);policy=cpu)
        bare, updated, reference = ntuple(_ -> _tv_coordinates(T,false),3)
        execute!(task,bare;turns=2)
        set_param!(q,slot,(0.,g))
        execute!(task,updated;turns=2,start_turn=0)
        # Independent numeric construction for each turn, including the
        # actual offset and strength instead of their nominal values.
        for turn in 1:2
            offset = moving && turn == 2 ? -1e-4 : 1e-4
            strength = live && turn == 2 ? -0.125 : 0.25
            numeric = QuadrupoleSpec{T}(;L=0.4,x_offset=offset,key=>strength)
            execute!(TrackingTask((numeric,);policy=cpu),reference)
        end
        actual = coordinate_arrays(updated)
        @test all(a -> all(isfinite,a),actual)
        @test actual == coordinate_arrays(reference) != coordinate_arrays(bare)
    end
end

@testset "A named thin strength survives beside a live field" begin
    # The raw door stores `k1l` as given. Only the compile folds it, so
    # compare a live element with the numeric spec changed the same way.
    cpu = CPUThreadsExecutionPolicy(threads=1)
    ctors = ((ThinMultipoleSpec,:k1l,:k2sl),(ThinDipoleSpec,:k0l,:k0sl),
             (ThinQuadrupoleSpec,:k1l,:k1sl),(ThinSextupoleSpec,:k2l,:k2sl))
    for T in (Float32,Float64), (ctor,named,other) in ctors
        make(offset,kick) = begin
            s = ctor{T}(;x_offset=offset)
            Octopus.set_param!(s,named,T(0.05))
            Octopus.set_param!(s,other,kick)
            s
        end
        live = make(0.,TurnValue([0.,0.02];nominal=0.01,name="skew"))
        moved = make(TurnValue([1e-4,0.];name="dx"),T(0.02))
        for (dynamic,numeric) in ((live,(make(0.,T(0.)),make(0.,T(0.02)))),
                                  (moved,(make(T(1e-4),T(0.02)),make(0.,T(0.02)))))
            a, b = _tv_coordinates(T,false), _tv_coordinates(T,false)
            start = map(copy,coordinate_arrays(b))
            execute!(TrackingTask((dynamic,);policy=cpu),a;turns=2)
            foreach(s -> execute!(TrackingTask((s,);policy=cpu),b),numeric)
            @test map(copy,coordinate_arrays(a)) == map(copy,coordinate_arrays(b)) != start
        end
    end
end

struct _TurnSeeded
    rng::Random.Xoshiro
end
Base.iterate(s::_TurnSeeded,r=copy(s.rng)) = (q = copy(r); (1e-6*randn(q),q))

@testset "Knob expressions share, switch, refuse and recover by name" begin
    O = Octopus
    msg(f) = try f(); "accepted" catch err; sprint(showerror,err) end
    # A graph with 2^20 paths. Each knob is visited once.
    first_knob = O._knob_define!(gensym(:tvdag),2.0)
    static = foldl((k,_) -> O._knob_define!(gensym(:tvdag),k+k),1:20;init=first_knob)
    @test knob_value(static) == 2.0^21
    visits = O._reads_turn_value(static+static,Set{Symbol}())
    @test !visits
    set_knob!(first_knob,1.0)
    seen = Set{Symbol}()
    @test !O._reads_turn_value(static,seen) && length(seen) == 20
    @test knob_value(static) == 2.0^20
    source = O._knob_define!(gensym(:tvdag),1.0*TURN)
    program = foldl((k,_) -> O._knob_define!(gensym(:tvdag),k+k),1:20;init=source)
    row = O._TurnRow()
    slot = O._turn_field!(row,program)
    @test length(row.tape) == 21
    O._fill_turn_row!(row,3)
    @test O._turn_read(slot) == 3*2.0^20 == turn_value(program,3)
    # A Bool knob is a switch in both kinds of expression.
    on = @knob tvknob.on::Bool = true
    v = @knob tvknob.v = 2.0
    @test turn_value(v*(1+on*TURN),1) == 4.0
    set_knob!(on,false)
    @test turn_value(v*(1+on*TURN),1) == 2.0
    @test string(pi*TURN) == string(@knob_expr(pi*TURN)) && turn_value(TURN*pi,2) === 2.0*Float64(pi)
    @test -(@knob_expr(5.0)) == knob_expression(string(-(@knob_expr(5.0))))
    raw = @knob tvknob.raw::Expr = :(a+$(1+2))
    @test knob_value(raw) == :(a+3)
    # A quote is a plain value, evaluated once and with any interpolation.
    calls = Ref(0)
    part = :b
    raw = @knob tvknob.raw::Expr = :(a+$part+$(calls[] += 1))
    @test knob_value(raw) == :(a+b+1) && calls[] == 1
    tau = pi
    @test turn_value(@knob_expr($tau*TURN),2) === 2.0*Float64(pi)
    # Forgotten and declared again, a name still reaches its readers, by
    # every route that declares one and after a refused snapshot.
    a = @knob tvback.a = 1.0
    b = @knob tvback.b = 2*tvback.a
    follows() = (knob_value(b); set_knob!(a,6.0); knob_value(b) == 12.0)
    stored = machine_toml(Machine(Lattice(BeamLine("R",CorrectorSpec(name="C",hkick=1e-6*a));knob_root=:tvback)))
    stored = replace(stored,r"\n[^\n]*(?<!\.)\bb = [^\n]*" => "")
    @test occursin("\na = 1.0\n",stored)
    snapshot(value) = replace(stored,"\na = 1.0\n" => "\na = $value\n")
    declare() = @knob tvback.a = 5.0
    function refused()
        @test_throws ArgumentError parse_machine(replace(snapshot("5.0"),"\"corrector\"" => "\"nonsense\""))
        @test !(Symbol("tvback.a") in list_knobs())
        declare()
    end
    unset() = (parse_machine(snapshot("{ type = \"Float64\", unset = true }")); set_knob!(a,5.0))
    function restored()
        state = O._measure_knob_state()
        declare()
        set_knob!(a,3.0)
        @test O._measure_restore_knobs!(state)
        declare()
    end
    for route in (declare,refused,unset,restored)
        O._forget_knob!(a)
        route()
        @test knob_value(b) == 10.0
        @test follows()
    end
    noise = @knob tvknob.noise = WhiteNoise(1e-3;rng_id=83101)
    @test occursin("Keep the source itself",msg(()->delay(noise,1)))
    energy = @knob tvknob.E = TurnProgram([2.5e9,2.6e9])
    alias = @knob tvknob.alias = tvknob.E
    task(E) = execute!(TrackingTask((DriftSpec(L=1.),);reference_program=ReferenceParticle(:proton;E0=E)),
                       _tv_coordinates(Float64,false))
    @test occursin("alias of tvknob.E",msg(()->task(alias)))
    @test occursin("no single value to set",msg(()->set_knob!(energy,3e9)))
    @test occursin("holds a turn value",msg(()->knob_derivative(energy,energy)))
    for table in (zeros(2,2,2),(1.,2.),(;x=1.))
        @test occursin("vector or a matrix",msg(()->TurnValue(table;name="t",nominal=0)))
    end
    # A position kept in the iterator itself, however it is wrapped.
    inner = Iterators.Stateful([1.,2.,3.])
    rng = Random.Xoshiro(1)
    for g in (inner,(x for x in inner),Iterators.take(inner,2),zip(1:3,inner),(rand(rng) for _ in 1:3),
              (x for x in Channel{Float64}(3)))
        @test occursin("state returned by iterate",msg(()->TurnValue(g;name="g",nominal=0)))
    end
    scale = 2.0
    @test TurnValue((scale*x for x in 1:3 if x > 0);name="g",nominal=0) isa TurnValue
    # This one keeps its generator as a seed and copies it to start.
    seeded(seed) = CorrectorSpec(hkick=TurnValue(_TurnSeeded(Random.Xoshiro(seed));name="g",nominal=0))
    kicked(seed) = (r = _tv_coordinates(Float64,false); execute!(TrackingTask((seeded(seed),)),r;turns=3); copy(r.px))
    @test kicked(1) == kicked(1) != kicked(2)
end

@testset "A refusal names the turn value, its fields, the element and a bad nominal" begin
    cpu = CPUThreadsExecutionPolicy(threads=1)
    msg(f) = try f(); "accepted" catch err; sprint(showerror,err) end
    run(line;turns=3) = msg(()->execute!(TrackingTask(line;policy=cpu),_tv_coordinates(Float64,false);turns))
    ok = TurnValue(n->1e-9n;name="healthy",nominal=0.)
    bad = TurnValue(n->n == 1 ? NaN : 0.;name="regulator",nominal=0.)
    line = (CorrectorSpec(hkick=ok),CorrectorSpec(hkick=ok,vkick=2bad),CorrectorSpec(name="C3",hkick=ok))
    for k in (0,3)
        m = msg(()->execute!(TrackingTask(line;policy=CPUThreadsExecutionPolicy(threads=1,turn_value_buffer=k)),
                             _tv_coordinates(Float64,false);turns=3))
        @test occursin("\"regulator\" for #2.vkick refused turn 1",m) && !occursin("healthy",m) && !occursin("C3",m)
    end
    # A failure prepared ahead belongs to its own turn. An earlier turn that
    # refuses for another reason does not mention it.
    later = TurnValue(n->n == 3 ? NaN : 0.;name="regulator",nominal=0.)
    line = (CorrectorSpec(name="C1",hkick=later),CorrectorSpec(name="C2",hkick=1e-9*sqrt(0.5-TURN)))
    for k in (0,2,:auto)
        m = msg(()->execute!(TrackingTask(line;policy=CPUThreadsExecutionPolicy(threads=1,turn_value_buffer=k)),
                             _tv_coordinates(Float64,false);turns=5))
        @test occursin("turn expression for C2.hkick reading \"TURN\" refused turn 1",m)
    end
    # A broken energy chain, on a line without a reference program.
    gamma(n) = (2.5e9+(n == 2)*1e8)/PMASS_EV
    cavity(g,name) = ThinRFCavitySpec(;frequency=1e8,strength=1e-4,gamma0=g,name)
    m = run((cavity(gamma(0),"A"),cavity(TurnValue(gamma;name="g",nominal=gamma(0)),"B")))
    @test occursin("cavity reference chain refused turn 2",m) && occursin("B",m) && !occursin("reference_program",m)
    quad = QuadrupoleSpec{Float32}(L=0.4,k1=ok)
    m = msg(()->execute!(TrackingTask((quad,);policy=cpu),_tv_coordinates(Float64,false)))
    @test startswith(m,"ArgumentError: LatticeMagnet: ") && occursin("QuadrupoleSpec{Float64}",m)
    # An expression that leaves its domain, and a value the element refuses.
    m = run((CorrectorSpec(hkick=ok),CorrectorSpec(name="C2",hkick=1e-9*sqrt(1-TURN))))
    @test occursin("turn expression for C2.hkick reading \"TURN\" refused turn 2",m)
    size = TurnValue([1.,-1.];name="collimator",nominal=1.)
    m = run((BeamLine("G",ApertureSpec(name="A",x_limit=size);tilt=1e-3),);turns=2)
    @test occursin("G/A (x_limit) reading \"collimator\" refused turn 1",m)
    m = run((CorrectorSpec(hkick=TurnValue([0.];name="short")),CorrectorSpec(hkick=ok)))
    @test occursin("turn value for #1.hkick",m) && !occursin("#2",m)
    # The nominal, not a turn, is out of range.
    for bad_nominal in (ApertureSpec(name="A",x_limit=TurnValue([1e-3];name="x")),
                        CorrectorSpec(name="A",hkick=1e-6/TURN),CorrectorSpec(name="A",hkick=sqrt(TURN-1)))
        m = run((bad_nominal,);turns=1)
        @test occursin("A: ",m) && occursin("at its nominal setting",m) && occursin("`nominal` keyword",m)
    end
    @test occursin("quadrupole Q: L feeds the line survey",run((QuadrupoleSpec(name="Q",L=0.4*(1+ok),k1=1.),)))
    beam(i) = Beam(8,cpu,Float64;reference=ReferenceParticle(:proton;E0=1e10),npart=1e9,
                   emit=(1e-8,1e-8,1e-5),rng_id=73200+i)
    pair = StrongStrongTask((CorrectorSpec(name="C",hkick=ok),),(CorrectorSpec(name="C",hkick=bad),);policy=cpu)
    @test occursin("in beam 2's line: turn source \"regulator\"",msg(()->execute!(pair,beam(1),beam(2);turns=3)))
end

@testset "A Float32 linear map with a Float64 override refreshes as it compiles" begin
    cpu = CPUThreadsExecutionPolicy(threads=1)
    O = Octopus
    optics = (;beta1=(1.7,2.3,5.1),alpha1=(0.3,-0.4,0.1),zeta1=(1e-3,2e-4,0.,0.),eta1=(0.31,-0.02,0.01,0.),
               R1=(0.05,0.02,-0.03,0.04))
    dmu(n) = (0.21+0.013n,0.37,0.011)
    phase = TurnValue([first(dmu(n)) for n in 1:3];nominal=first(dmu(0)),name="tune")
    for T in (Float32,Float64), key in keys(optics)
        make(advance) = begin
            s = Linear6DSpec{T}(;optics...,dmu=advance)
            O.set_param!(s,key,getfield(optics,key))  # Float64 on either element
            s
        end
        live = make((phase,dmu(0)[2:3]...))
        # The refresh at the nominal value is the base element itself.
        row = O._TurnRow()
        base = compile_runtime(live).base
        f = O._turn_realiser(row,live,base,nothing,nothing)
        O._reset_turn_row!(row)
        @test f(base,nothing).matrix == base.matrix
        @test least_allocated(() -> (f(base,nothing); nothing)) == 0
        a, b = _tv_coordinates(T,false), _tv_coordinates(T,false)
        execute!(TrackingTask((live,);policy=cpu),a;turns=3)
        foreach(n -> execute!(TrackingTask((make(dmu(n)),);policy=cpu),b),1:3)
        @test map(copy,coordinate_arrays(a)) == map(copy,coordinate_arrays(b))
    end
end

@testset "A refused window leaves the owner of a generator as it was" begin
    cpu = CPUThreadsExecutionPolicy(threads=1)
    msg(f) = try f(); "accepted" catch err; sprint(showerror,err) end
    rep() = _tv_coordinates(Float64,false)
    for k in (0,:auto)
        policy = CPUThreadsExecutionPolicy(threads=1,turn_value_buffer=k)
        walk = RandomWalk(1e-6;rng_id=83301)
        kick = CorrectorSpec(hkick=walk)
        task = TrackingTask((kick,);policy)
        other = TrackingTask((CorrectorSpec(hkick=walk),);policy)
        execute!(task,rep();turns=2)
        kick.hkick = 0.
        execute!(task,rep();turns=2)     # the generator leaves the line
        kick.hkick = walk
        for _ in 1:3                      # and every return is refused alike
            @test occursin("after a gap",msg(()->execute!(task,rep();turns=2,start_turn=0)))
            @test occursin("another task",msg(()->execute!(other,rep();turns=2)))
        end
        # A claim made by the refused window itself is given back.
        fresh = RandomWalk(1e-6;rng_id=83302)
        fails = CorrectorSpec(hkick=fresh,vkick=TurnValue([0.];name="short"))
        @test occursin("short",msg(()->execute!(TrackingTask((fails,);policy),rep();turns=2)))
        @test msg(()->execute!(TrackingTask((CorrectorSpec(hkick=fresh),);policy),rep();turns=2)) == "accepted"
    end
end

struct _TurnRetuneAt{F} <: Octopus.AbstractBeamAction
    turn::Int
    change::F
end
Octopus.apply_action!(a::_TurnRetuneAt,ctx,rep) = (ctx.turn == a.turn && a.change(); nothing)

@testset "Removed names, table types and inert inputs answer when they are used" begin
    msg(f) = try f(); "accepted" catch err; sprint(showerror,err) end
    # As a script writes them, without the module's name.
    for (f,word) in ((()->TurnTable([1.];name="x"),"TurnValue"),(()->ReferenceRamp([1.]),"reference_program"),
                     (()->action_option_schema(ReferenceRamp),"reference_program"),(()->realize(1),"turn_value"),
                     (()->update_line(1),"TurnValue"),(()->Octopus.update(1),"TurnValue"),
                     (()->TurnModulated(1,2),"TurnValue"),(()->turn_modulation_provenance(1),"turn_value_provenance"))
        @test occursin("removed",msg(f)) || occursin("retired",msg(f))
        @test occursin(word,msg(f))
    end
    @test occursin("Convert it to Float64",msg(()->TurnValue([1//2];name="r")))
    # A noise input stored in an overlay is refused by its removed name. Its
    # old value type is no longer registered.
    ring = Machine(Lattice(BeamLine("R",ThinRFCavitySpec(;name="C",frequency=1e8,strength=1e-3,gamma0=3.0))))
    for (key,value) in (("phase_noise","{ type = \"WhiteNoise\", sigma = 0.1, rng_id = 5 }"),
                        ("strength_noise","{ type = \"PinkNoise\", sigma = 0.1, rng_id = 5, octaves = 4 }"))
        overlay = parse_overlay("overlay = 1\nname = \"o\"\n[[overrides]]\nkind = \"thin_rf_cavity\"\nset = { $key = $value }\n")
        said = msg(()->apply_overlay(ring,overlay))
        @test occursin(key,said) && occursin("removed in the turn-value migration",said)
        @test !occursin("unknown object type",said)
    end
    @test Set(keys(turn_source_option_schema(TurnProgram))) == Set(Base.kwarg_decl(only(methods(TurnProgram))))
    @test Set(keys(turn_source_option_schema(TurnValue))) == Set((:name,:nominal))
    help(kind) = sprint(io->element_help(kind;io))
    @test occursin(r"Accept a turn value \(TurnValue\):.* kn,",help(:quadrupole))
    @test !occursin(r"Accept a turn value.*(\bL\b|nst|fringe)",help(:quadrupole))
    @test all(key -> occursin(Regex("Accept a turn value.* $key(,|\\n)"),help(:gaussian_strong_beam)),
              (:kbb,:klum,:beta,:alpha,:sigma,:covariance,:sigz))
    width = TurnValue([7e-3,9e-3];nominal=8e-3,name="sigz")
    beam(;kw...) = GaussianStrongBeamSpec(;kbb=1e-9,beta=(1.,1.),sigma=(1e-4,1e-4),ns=3,sigz=width,kw...)
    explicit = (;slice_center=(-1e-2,0.,1e-2),slice_weight=(0.25,0.5,0.25))
    @test occursin("sigz would go unread",msg(()->compile_runtime(beam(;explicit...))))
    @test msg(()->compile_runtime(beam())) == "accepted"
    # A 6 x 6 covariance reads sigz to check it, with explicit slices too.
    let cov(s) = (c = Matrix{Any}(Matrix{Float64}(I,6,6)); foreach(i->c[i,i] = 1e-8,1:4); c[5,5] = s*s; c)
        task(s) = TrackingTask((GaussianStrongBeamSpec(;kbb=1e-9,ns=3,covariance=cov(width),sigz=s,explicit...),))
        track(s) = msg(()->execute!(task(s),_tv_coordinates(Float64,false);turns=2))
        @test track(width) == "accepted"
        @test occursin("refused turn 0",track(1.1*width)) || occursin("nominal",track(1.1*width))
    end
    # The effect of a static retune has no column in the record.
    e = @knob tvretune.E = TurnProgram([2.5e9,2.6e9,2.7e9,2.8e9])
    g = @knob tvretune.g = 1e-6
    ref = ReferenceParticle(:proton;E0=e)
    hook = _TurnRetuneAt(2,()->set_knob!("tvretune.g",2e-6))
    art = RunArtifact(;storage=:memory,record_turn_values=true)
    line = (CorrectorSpec(hkick=1e-6*TURN),CorrectorSpec(hkick=g))
    task = TrackingTask(line;reference_program=ref,hooks=(hook,),artifact=art,
                        policy=CPUThreadsExecutionPolicy(threads=1))
    @test_logs (:warn,r"before turn 2.*If a static element reads the change") match_mode=:any execute!(
        task,_tv_coordinates(Float64,false);turns=3)
end

@testset "Linear6D refresh with every optics tuple live uses the realiser workspace" begin
    O = Octopus
    for T in (Float32, Float64)
        source = TurnProgram([0.1,0.2])
        function optics(x)
            v = (x,x,x,x)
            t = (x,x,x)
            return Linear6DSpec{T}(; beta1=t,beta2=t,alpha1=t,alpha2=t,dmu=t,
                                    zeta1=v,zeta2=v,eta1=v,eta2=v,R1=v,R2=v)
        end
        task = TrackingTask((optics(source),);loss_report=false)
        O._runtime_entries(task)
        p = O._turn_plan(task)
        O._turn_window!(p,0,2)
        binding = only(p.bindings)
        for i in 0:1
            O._refresh_plan!(p,nothing,i)
            @test binding.cell.value.matrix === compile_runtime(optics((0.1,0.2)[i+1])).matrix
            @test least_allocated(() -> (O._refresh_plan!(p,nothing,i); nothing)) == 0
        end
        O._restore_plan!(p)
    end
end

@testset "A mixed optics tuple with one live phase keeps its allocation bound" begin
    O = Octopus
    for T in (Float32,Float64)
        v = TurnProgram([0.2,0.4])
        lens = Linear6DSpec{T}(;beta1=(1.,2.,3.),dmu=(v,0.3,0.5))
        task = TrackingTask((lens,);loss_report=false)
        O._runtime_entries(task)
        p = O._turn_plan(task)
        O._turn_window!(p,0,2)
        O._refresh_plan!(p,nothing,1)
        @test least_allocated(() -> (O._refresh_plan!(p,nothing,1); nothing)) == 0
        O._restore_plan!(p)
    end
end

# Hold the argument through a dynamic cell as the device piece builder
# does. Check the real conversion even on CI, with a line requiring no
# device allocation. The bound allows two KiB per small entry for an
# indexed walk, but excludes one copy of the whole line per operation.
Base.@nospecializeinfer function _segment_conversion_cost(f::F, @nospecialize(ops::Tuple)) where F
    Base.@noinline
    out = Ref{Any}(nothing)
    measure() = (out[] = f(ops); nothing)
    measure()
    bytes = least_allocated(measure)
    return out[], bytes
end

@testset "Device argument conversion preserves live entries with linear storage" begin
    O = Octopus
    for (T,n) in ((Float32,31),(Float32,40),(Float32,130),(Float64,300))
        task = TrackingTask(_tv_chain(T,n,TurnProgram([0.1,0.2]));loss_report=false)
        ops = O._physics_line(O._runtime_entries(task))
        converted,bytes = _segment_conversion_cost(O._convert_segment,ops)
        expected,raw = _segment_conversion_cost(O.CUDA.cudaconvert,ops)
        @test isbits(converted) && converted === expected
        # The short tuple already has a cheap direct conversion. Allow
        # one small fixed box but no extra copy of its entire payload.
        @test bytes <= (n == 31 ? raw + 256 : 2048n)
    end
end

# A user adaptor can specialize a whole tuple even when each outer
# entry is an Octopus wrapper. Its interpretation takes precedence.
struct _SegmentDirectProbe end
Octopus.Adapt.adapt(::_SegmentDirectProbe,ops::NTuple{32,Any}) = reverse(ops)
struct _SegmentTupleProbe end
Octopus.Adapt.adapt_structure(::_SegmentTupleProbe,ops::NTuple{32,Any}) = reverse(ops)
@testset "Prepared device arguments respect whole tuple adaptation" begin
    O = Octopus
    ops = ntuple(i -> isodd(i) ? O.CompositeLine((compile_runtime(MarkerSpec()),)) :
                  compile_runtime(DriftSpec(L=i*1e-3)),32)
    @test !(ops isa NTuple)
    for probe in (_SegmentTupleProbe(),_SegmentDirectProbe())
        expected = O.Adapt.adapt(probe,ops)
        @test expected != ops
        @test O.Adapt.adapt(probe,O._SegmentInput(ops)) === expected
    end
end
