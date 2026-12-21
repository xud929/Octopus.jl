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
    # :turn_modulation provenance receipt, the duplicate-stream warning and the
    # knob composition (nominal from the knob, offset from the rule).
    # Strong-strong is deliberately NOT exercised here: the shared segment
    # executor carries the update, and a strong-strong noise test is stage 2 or
    # later.
    kcc = 2 * pi * 394.0e6 / Octopus.CLIGHT
    cavity(; kw...) = ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), phase=(0.0,), kw...)
    noisy(; kw...) = cavity(; phase_noise=(WhiteNoise(1.0e-2; rng_id=7),), kw...)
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
    modulation_receipts(audit) = filter(r -> r.consumer === :turn_modulation, execution_receipts(audit))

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
    execute!(TrackingTask((cavity(phase_noise=()),)), quiet; turns=6)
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
                         ("table", TurnTable(collect(0.01:0.01:0.10); name="amp")))
        spec = cavity(phase_noise=(rule,))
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
    five = cavity(phase_noise=(TurnTable(fill(0.02, 5); name="five"),))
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
    @test occursin("never wraps", sprint(showerror, err5))
    @test occursin("\"five\"", sprint(showerror, err5))
    @test same(rep5, before)
    @test task5.next_turn[] == 0
    execute!(task5, rep5; turns=5)
    @test task5.next_turn[] == 5
    @test !same(rep5, before)
    after5 = copyrep(rep5)
    @test_throws ArgumentError execute!(task5, rep5; turns=1)
    @test same(rep5, after5)
    @test task5.next_turn[] == 5

    # (d) The provenance receipt: one `:turn_modulation` receipt per `execute!`,
    # one entry per modulated element with its ACTIVE slots in the pinned shape
    # and the window realised; a table reports its digest, name and length; an
    # unmodulated line records none while the timing receipt is still there.
    audit_w = ExecutionAudit()
    with_execution_audit(audit_w) do
        execute!(TrackingTask((DriftSpec(L=0.5), noisy())), zrep(); turns=2, start_turn=3)
    end
    @test length(modulation_receipts(audit_w)) == 1
    rcpt = only(modulation_receipts(audit_w))
    @test length(rcpt.values.elements) == 1
    @test rcpt.values.elements[1].element == "ThinCrabCavity"
    @test rcpt.values.elements[1].beam == 1
    @test length(rcpt.values.elements[1].slots) == 1
    slot_w = rcpt.values.elements[1].slots[1]
    @test propertynames(slot_w) == (:slot, :kind, :rng_id, :digest, :name, :length, :sigma, :octaves)
    @test slot_w.slot == "phase_noise[1]" && slot_w.kind === :white && slot_w.rng_id == 7
    @test rcpt.values.first_turn == 3 && rcpt.values.turns == 2
    table = TurnTable(collect(0.01:0.01:0.10); name="amp")
    audit_t = ExecutionAudit()
    with_execution_audit(audit_t) do
        execute!(TrackingTask((cavity(strength_noise=(table,)),)), zrep(); turns=2)
    end
    slot_t = only(modulation_receipts(audit_t)).values.elements[1].slots[1]
    @test slot_t.slot == "strength_noise[1]" && slot_t.kind === :table
    @test slot_t.length == 10 && slot_t.digest == table.digest && slot_t.name == "amp"
    @test slot_t.rng_id == 0
    audit_0 = ExecutionAudit()
    with_execution_audit(audit_0) do
        execute!(TrackingTask((cavity(),)), zrep(); turns=2)
    end
    @test isempty(modulation_receipts(audit_0))
    @test length(timing_receipts(audit_0)) == 1

    # (e) The duplicate-stream warning: two CAVITIES sharing an rng_id draw
    # identical offsets and warn at task construction; distinct ids do not;
    # one id on both harmonics of ONE cavity does not (the slots keep the draws
    # independent).
    @test_logs (:warn, r"share an rng_id") match_mode = :any TrackingTask(
        (noisy(), DriftSpec(L=1.0), noisy()))
    # The distinct id sits above the registry's counter and every literal id
    # of the suite: the registry warns once when a class first claims an id
    # an auto-assigned consumer or another class holds (fix group C,
    # 2026-10-16), which a small literal in a strict silence pin would be.
    @test_logs TrackingTask((noisy(), DriftSpec(L=1.0),
                             cavity(phase_noise=(WhiteNoise(1.0e-2; rng_id=Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)),))))
    @test_logs TrackingTask((ThinCrabCavitySpec{2}(394.0e6; strengthX=(2.0e-3, 1.0e-3), phase=(0.0, 0.0),
                                                    phase_noise=(WhiteNoise(1.0e-2; rng_id=7),
                                                                 WhiteNoise(1.0e-2; rng_id=7))),))
    # Rules given ONLY through placement overrides warn too: the collector
    # reads the spec a placement COMPILES (`_effective_spec`, the entry's
    # overrides merged as `compile_runtime(entry)` merges them), so the warning
    # and the compiled line agree -- two wrappers sharing rng_id 7 either way.
    # Before, every `LineEntry` collector read the raw spec: measured
    # `warned=false` against a receipt of `rng_ids: [7, 7]` (2026-10-13
    # neighbour audit, U1-2).
    overridden = BeamLine("L", cavity(), DriftSpec(L=1.0), cavity())
    for i in (1, 3)
        line_entries(overridden)[i].phase_noise = (WhiteNoise(1.0e-2; rng_id=7),)
    end
    @test Octopus._collect_turn_modulation_ids!(UInt64[], Octopus._element_tuple(overridden)) == [7, 7]
    # The line handed directly dissolves into its placements: the compiled line
    # carries the two wrappers at top level, and the warning agrees with it.
    task_ov = @test_logs (:warn, r"share an rng_id") match_mode = :any TrackingTask(overridden)
    @test count(e -> e isa TurnModulated,
                Octopus._physics_line(Octopus._runtime_entries(task_ov, zrep()))) == 2
    # The same line inside a tuple stays one kept-whole `CompositeLine`; the
    # collector descends the line spec's entries and warns as well.
    @test_logs (:warn, r"share an rng_id") match_mode = :any TrackingTask((overridden,))
    # ...a mixed pair, one rule on the spec and one through an override...
    mixed = BeamLine("M", noisy(), DriftSpec(L=1.0), cavity())
    line_entries(mixed)[3].phase_noise = (WhiteNoise(1.0e-2; rng_id=7),)
    @test_logs (:warn, r"share an rng_id") match_mode = :any TrackingTask(mixed)
    # ...and an override that REPLACES a shared id with a distinct one is
    # silent (the raw-spec read warned here: a false positive).
    split_ids = BeamLine("S", noisy(), DriftSpec(L=1.0), noisy())
    line_entries(split_ids)[3].phase_noise = (WhiteNoise(1.0e-2; rng_id=9),)
    @test_logs TrackingTask(split_ids)

    # (f) The knob composition: a rule may sit beside a knob-driven nominal; the
    # knob resolves into the NOMINAL (`base`), the rule's offset is added at run
    # time on top of it, and a recompile after `set_knob!` moves the nominal.
    @knob tm_test_phase::Float64
    set_knob!(:tm_test_phase, 0.3)
    knobbed() = ElementSpec{:thin_crab_cavity}(; N=1, frequency=394.0e6, strengthX=(2.0e-3,),
                                               strengthY=(0.0,), phase=(@knob_expr(tm_test_phase),),
                                               phase_noise=(WhiteNoise(1.0e-2; rng_id=7),))
    wk = compile_runtime(knobbed())
    @test wk isa TurnModulated
    @test wk.base.phase[1] == 0.3
    @test Octopus._realize(wk.rule, wk.base, TrackingContext(turn=1, seed=42))[1].phase[1] ==
          0.3 + 1.0e-2 * Octopus.octopus_normal(UInt64(42), Octopus.global_rng_method_code(),
                                                 Int64(1), UInt64(7), 0,
                                                 Octopus._RULE_COMPONENT_BASE + 1, Float64)
    set_knob!(:tm_test_phase, 0.4)
    @test compile_runtime(knobbed()).base.phase[1] == 0.4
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
    # 2026-10-12, turn-by-turn modulation stage 1 (docs/design/turn_modulation.md;
    # its section 8 lists the tests owed). The element-level half: tests 2, 4,
    # 5, 7 and 8 -- what compiles, what the rules refuse, what `realize`,
    # `update` and `update_line` produce, which walks see through the wrapper,
    # and the metadata. Tests 1 and 3 and the receipt are in "Turn modulation:
    # effectiveness at the kernel boundary, chunking and repositioning"; test 6
    # in "Turn modulation: CPU/CUDA identity and the device conversion".
    set_global_rng!(seed=0x5eed, method=:philox)
    nominal_spec(; kw...) = ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), phase=(0.0,), kw...)
    noisy_spec(; kw...) = nominal_spec(; phase_noise=(WhiteNoise(1.0e-2; rng_id=7),), kw...)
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
    @test compile_runtime(nominal_spec(phase_noise=(nothing,))) === bare
    w = compile_runtime(noisy_spec())
    @test w isa TurnModulated
    @test w.inner === w.base
    @test w.base === bare
    @test isbits(w)
    @test w.rule isa Octopus.CrabCavityNoise
    w_table = compile_runtime(nominal_spec(phase_noise=(TurnTable([0.1, 0.2, 0.3]),)))
    @test w_table isa TurnModulated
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
        cav, rules = Octopus._realize(w.rule, w.base, TrackingContext(turn=turn, seed=42))
        @test typeof(cav) === typeof(w.base) && typeof(rules) === typeof(w.rule)
        @test cav.phase[1] == 1.0e-2 * draw(turn)
        @test cav.strengthX == w.base.strengthX && cav.strengthY == w.base.strengthY
    end
    @test isapprox(Octopus._realize(w.rule, w.base, TrackingContext(turn=1, seed=42))[1].phase[1],
                   -6.5957e-3; atol=5e-7)
    # S1 regression: on a shared rng_id the realised draw is neither the cell a
    # noisy BPM reads (occurrence 0, component 1) nor the one a radiation
    # element reads (particle 1, component 1); before the band the first was
    # bitwise the same normal on every turn.
    other_cell(turn, particle, component) =
        Octopus.octopus_normal(UInt64(42), Octopus.global_rng_method_code(), Int64(turn),
                               UInt64(7), particle, component, Float64)
    for turn in 1:8
        realised_phase = Octopus._realize(w.rule, w.base, TrackingContext(turn=turn, seed=42))[1].phase[1]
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
    up = Octopus._update_line(line40, ctx3)
    @test typeof(up) === typeof(line40)
    @test all(e.inner.phase[1] == 1.0e-2 * draw(3) for e in up if e isa TurnModulated)
    @test all(e === disp for e in up if !(e isa TurnModulated))
    alloc_update(line, ctx) = least_allocated(() -> Octopus._update_line(line, ctx))
    alloc_update(line40, ctx3)
    @test alloc_update(line40, ctx3) == 0
    # The pin above is on a HOMOGENEOUS container (every slot a WhiteNoise),
    # where `rules.phase[i]` has one concrete type whatever `i` is. A MIXED
    # container -- `nothing` beside a rule, a `PinkNoise` (whose loop keeps the
    # realisation closure from being inlineable), a `TurnTable` slot -- built
    # its draws with `ntuple(i -> _turn_offset(rules.phase[i], ...), Val(N))`,
    # whose per-index type is known only through constant propagation into the
    # closure, which Julia skips when the closure is not inlineable: the draws
    # tuple and the successor container inferred as Unions, and `update` on a
    # `(nothing, WhiteNoise)` cavity allocated 640 B on the main checkout and
    # 720 B with the recording hook, 14400 B per turn on this 40-element line
    # (review F1, 2026-10-15; the measurements in docs/design/turn_modulation.md
    # section 7; the draws are now unrolled by `_slot_draws`). Pinned at 0 B
    # per shape on the plain hook and on the recording hook with a sink (a
    # hand-built recorder whose buffers are sized ahead, so no `push!` grows
    # them), each row named; the sink must also have met every wrapped element
    # once with the draws of the realisation.
    mixed_table = TurnTable(collect(0.001:0.001:0.012); name="amp")
    mixed_spec(; kw...) = ThinCrabCavitySpec{2}(394.0e6; strengthX=(2.0e-3, 1.0e-3), strengthY=(0.0, 5.0e-4),
                                                phase=(0.1, 0.2), kw...)
    mixed_shapes = (
        ("(nothing, WhiteNoise) phase", mixed_spec(phase_noise=(nothing, WhiteNoise(2.0e-3; rng_id=8)))),
        ("(nothing, PinkNoise) phase", mixed_spec(phase_noise=(nothing, PinkNoise(2.0e-3; rng_id=8, octaves=4)))),
        ("(nothing, TurnTable) strength", mixed_spec(strength_noise=(nothing, mixed_table))),
        ("(WhiteNoise, PinkNoise) phase, (nothing, TurnTable) strength",
         mixed_spec(phase_noise=(WhiteNoise(1.0e-2; rng_id=7), PinkNoise(2.0e-3; rng_id=8, octaves=4)),
                    strength_noise=(nothing, mixed_table))),
    )
    alloc_update_sink(line, ctx, rec) = least_allocated(() -> (Octopus._tm_begin_turn!(rec); Octopus._update_line(line, ctx, rec)))   # each reading one turn
    active_slots(wm) = [k for (k, (_, r)) in enumerate(Octopus._slot_rules(wm.rule)) if r !== nothing]
    p_sink = tempname() * ".h5"
    Octopus.HDF5.h5open(p_sink, "w") do f_sink
        for (shape, spec) in mixed_shapes
            wm = compile_runtime(spec)
            line_m = Tuple(isodd(i) ? wm : disp for i in 1:40)
            bufs = [sizehint!(Float64[], 4096) for _ in 1:20]
            rec = Octopus.TurnModulationRecorder(f_sink, 10^6, 1, ["k$(i)" for i in 1:20],
                                                 [active_slots(wm) for _ in 1:20], bufs, 0, 0)
            up_m = Octopus._update_line(line_m, ctx3)
            alloc_update(line_m, ctx3)
            alloc_update_sink(line_m, ctx3, rec)
            @testset let shape = shape
                @test wm isa TurnModulated
                @test typeof(up_m) === typeof(line_m)
                Octopus._tm_begin_turn!(rec)
                @test typeof(Octopus._update_line(line_m, ctx3, rec)) === typeof(line_m)
                @test alloc_update(line_m, ctx3) == 0
                @test alloc_update_sink(line_m, ctx3, rec) == 0
                Octopus._tm_begin_turn!(rec)
                foreach(empty!, bufs)
                Octopus._update_line(line_m, ctx3, rec)
                @test rec.cursor == 20
                draws_m = Octopus._realize_draws(wm.rule, wm.base, ctx3)[3]
                @test all(bufs[k] == [draws_m[s] for s in active_slots(wm)] for k in 1:20)
            end
        end
    end
    # HETEROGENEOUS lines (2026-10-16 neighbour audit, finding U1-1): the
    # pins above cycle one wrapped type with one plain type, and under that
    # shape the `ntuple(i -> ..., Val(N))` form of `update_line` stayed
    # concrete. Once a line held about four distinct element types with two or
    # more wrapped (three sufficed with the recording sink) Julia stopped
    # propagating `i` into `line[i]`, the result inferred as an
    # `NTuple{40, Union{...}}` and the hook allocated 246 kB per turn plain
    # and 129 kB with the sink on the four-type line, 204 kB with the sink on
    # the three-wrapped line -- the per-turn hot path of any ring carrying a
    # noisy crab cavity and a noisy RF cavity. `update_line` now unrolls with
    # literal indices; pinned at 0 B on both hooks, type preserved, the sink
    # meeting every wrapped element once.
    hetero_rf(rule) = compile_runtime(ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=275.0e9,
                                                       mc2=PMASS_EV, phase_noise=rule))
    hetero_drift = compile_runtime(DriftSpec(L=0.1))
    hetero_crab_pink = compile_runtime(mixed_spec(phase_noise=(nothing, PinkNoise(2.0e-3; rng_id=32, octaves=4))))
    hetero_shapes = (
        ("crab white, dispersion, RF white, drift (4 types, 2 wrapped kinds)",
         (w, disp, hetero_rf(WhiteNoise(1.0e-2; rng_id=31)), hetero_drift)),
        ("crab white, crab (nothing, pink), RF table, dispersion (4 types, 3 wrapped kinds)",
         (w, hetero_crab_pink, hetero_rf(mixed_table), disp)),
    )
    p_sink_h = tempname() * ".h5"
    Octopus.HDF5.h5open(p_sink_h, "w") do f_sink
        for (shape, cycle) in hetero_shapes
            line_h = Tuple(cycle[mod1(i, length(cycle))] for i in 1:40)
            wrapped = [e for e in line_h if e isa TurnModulated]
            bufs_h = [sizehint!(Float64[], 4096) for _ in wrapped]
            rec_h = Octopus.TurnModulationRecorder(f_sink, 10^6, 1, ["h$(i)" for i in eachindex(wrapped)],
                                                   [active_slots(e) for e in wrapped], bufs_h, 0, 0)
            up_h = Octopus._update_line(line_h, ctx3)
            alloc_update(line_h, ctx3)
            alloc_update_sink(line_h, ctx3, rec_h)
            @testset let shape = shape
                @test length(unique(typeof.(line_h))) == 4
                @test typeof(up_h) === typeof(line_h)
                Octopus._tm_begin_turn!(rec_h)
                @test typeof(Octopus._update_line(line_h, ctx3, rec_h)) === typeof(line_h)
                @test alloc_update(line_h, ctx3) == 0
                @test alloc_update_sink(line_h, ctx3, rec_h) == 0
                Octopus._tm_begin_turn!(rec_h)
                foreach(empty!, bufs_h)
                Octopus._update_line(line_h, ctx3, rec_h)
                @test rec_h.cursor == length(wrapped)
            end
        end
    end
    rm(p_sink_h; force=true)
    rm(p_sink; force=true)

    # (e) Test 5, the guardrails. Construction refuses what no run could use;
    # compile refuses a table of the wrong numeric type (never promoted), a
    # wrong entry count and a non-rule entry -- on the friendly constructor AND
    # on a raw spec that bypassed it; the table indexes absolute turns and runs
    # off its end with a BoundsError on the by-hand path; `strength_noise`
    # scales BOTH planes by one relative factor, S (1 + d), and leaves the
    # phase alone; the stream collector reports each distinct id of one cavity
    # once.
    @test_throws ArgumentError TurnTable(Float64[])
    @test_throws ArgumentError TurnTable([NaN])
    @test_throws ArgumentError TurnTable([1.0, Inf])
    @test_throws ArgumentError WhiteNoise(-1.0)
    @test_throws ArgumentError WhiteNoise(NaN)
    # The stream id follows the radiation convention (U14-2): 0, the default,
    # assigns a fresh id and two defaults differ; an explicit id is CLAIMED so
    # the automatic sequence steps over it instead of reissuing it (since fix
    # group F, 2026-10-16, a claim no longer raises the counter past its id:
    # the sequence continues below the claim); a refused rule claims none.
    fresh_white, fresh_pink = WhiteNoise(1.0e-2), PinkNoise(1.0e-2)
    @test fresh_white.rng_id > 0 && fresh_pink.rng_id > 0 && fresh_white.rng_id != fresh_pink.rng_id
    # Every id this block claims or probes is asked of the registry
    # (`_unheld_rng_id`), never computed as the counter plus an offset: the
    # counter's position is what the testsets before this one left, and an
    # offset from it can land on an id an earlier testset claimed by literal.
    # Run as a worker of the parallel gate, without `core.jl` in front of it,
    # `next_rng_id!() + 100` was such an id and the refused-claim pin read it
    # as held (stage 1, 2026-12-05; docs/experiences.md, "A 'fresh id above
    # the counter' is a hand-copy of the counter's semantics").
    claimed = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1)
    @test WhiteNoise(1.0e-2; rng_id=claimed).rng_id == claimed
    @test Octopus._rng_id_held(claimed)
    after_claim = Octopus.next_rng_id!()
    @test after_claim != claimed && after_claim > claimed        # stepped over, never reissued
    far = Octopus._unheld_rng_id(claimed + 500)
    @test PinkNoise(1.0e-2; rng_id=far).rng_id == far
    @test Octopus._rng_id_held(far) && Octopus.next_rng_id!() < far   # a far claim leaves the sequence where it was
    before_refused = Octopus.next_rng_id!()
    unheld = Octopus._unheld_rng_id(before_refused + 100)
    @test_throws ArgumentError WhiteNoise(-1.0; rng_id=unheld)
    @test_throws ArgumentError PinkNoise(1.0; rng_id=unheld, octaves=0)
    @test !Octopus._rng_id_held(unheld)                 # a refused rule claims none
    # The stream id must be a non-negative integer, refused with an
    # ArgumentError naming the keyword and the value (2026-10-13 neighbour
    # audit, U7-6: a negative id died with an InexactError in `UInt64`, a
    # non-integer one with a TypeError at the keyword); a refused id claims no
    # stream, and `0` still assigns a fresh one.
    for bad in (1.5, -1, 2.5)
        err_id = try
            WhiteNoise(1.0e-3; rng_id=bad)
            nothing
        catch e
            e
        end
        @test err_id isa ArgumentError
        @test err_id isa ArgumentError && occursin("rng_id", err_id.msg) && occursin(string(bad), err_id.msg)
        @test_throws ArgumentError PinkNoise(1.0e-3; rng_id=bad)
    end
    @test !Octopus._rng_id_held(unheld)
    @test WhiteNoise(1.0e-3; rng_id=0).rng_id > before_refused         # 0 still assigns a fresh one
    # The window check names an unnamed table as such, not as "".
    err_unnamed = try
        Octopus._check_rule_window(TurnTable([0.1]), Int64(0), 2, "ThinCrabCavity phase_noise[1]")
        nothing
    catch e
        e
    end
    @test err_unnamed isa ArgumentError
    @test occursin("unnamed turn table on ThinCrabCavity phase_noise[1]", sprint(showerror, err_unnamed))
    err32 = try
        compile_runtime(nominal_spec(phase_noise=(TurnTable(Float32[0.1]),)))
        nothing
    catch e
        e
    end
    @test err32 isa ArgumentError
    @test occursin("Float32", sprint(showerror, err32))
    @test_throws ArgumentError ThinCrabCavitySpec{1}(394.0e6; phase_noise=(WhiteNoise(1.0e-2), WhiteNoise(1.0e-2)))
    @test_throws ArgumentError ThinCrabCavitySpec{1}(394.0e6; phase_noise=(1.0,))
    raw(; kw...) = ElementSpec{:thin_crab_cavity}(; N=1, frequency=394.0e6, strengthX=(2.0e-3,),
                                                  strengthY=(0.0,), phase=(0.0,), kw...)
    @test_throws ArgumentError compile_runtime(raw(phase_noise=(WhiteNoise(1.0e-2), WhiteNoise(1.0e-2))))
    @test_throws ArgumentError compile_runtime(raw(strength_noise=(1.0,)))
    @test compile_runtime(raw(phase_noise=(WhiteNoise(1.0e-2; rng_id=7),))) isa TurnModulated
    @test compile_runtime(nominal_spec(phase_noise=(nothing,), strength_noise=(nothing,))) isa Octopus.ThinCrabCavity
    @test Octopus._realize(w_table.rule, w_table.base, TrackingContext(turn=0, seed=1))[1].phase[1] == 0.1
    @test Octopus._realize(w_table.rule, w_table.base, TrackingContext(turn=2, seed=1))[1].phase[1] == 0.3
    @test_throws BoundsError Octopus._realize(w_table.rule, w_table.base, TrackingContext(turn=3, seed=1))
    ws = compile_runtime(ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), strengthY=(1.0e-3,), phase=(0.1,),
                                                strength_noise=(WhiteNoise(1.0e-4; rng_id=3),)))
    cav5 = Octopus._realize(ws.rule, ws.base, TrackingContext(turn=5, seed=42))[1]
    d5 = 1.0e-4 * draw(5, 42, 2, 3)         # strength harmonic 1 of N = 1 is slot N + 1 = 2
    @test d5 != 0.0
    # RELATIVE scaling (owner decision 2026-10-15, docs/design/turn_modulation_record.md
    # section 5): the one draw d of a harmonic scales BOTH planes, S (1 + d), one
    # voltage driver per cavity. `nominal * (1 + d)` is the representable pin;
    # the superseded additive pin `nominal + d` (2026-10-12) is asserted false.
    @test cav5.strengthX[1] == 2.0e-3 * (1 + d5)
    @test cav5.strengthY[1] == 1.0e-3 * (1 + d5)
    @test cav5.strengthX[1] != 2.0e-3 + d5 && cav5.strengthY[1] != 1.0e-3 + d5
    @test cav5.strengthX[1] != 2.0e-3 * (1 + 1.0e-4 * draw(5, 42, 1, 3))   # slot 1 is the phase's draw
    @test cav5.phase == ws.base.phase
    # The falsifier of the decision: a cavity whose vertical strength is zero
    # acquires NO vertical kick from amplitude noise -- strengthY[1] is EXACTLY
    # 0.0 on every turn (0 * (1 + d) with 1 + d > 0), while strengthX[1] is
    # Sx (1 + d) bitwise for the hook's own draw d (slot N + 1 = 4 here); under
    # the additive semantics strengthY[1] was d itself. Harmonics 2 and 3 are
    # inactive and stay bitwise untouched.
    wh = compile_runtime(ThinCrabCavitySpec{3}(394.0e6; strengthX=(2.0e-3, 0.0, 0.0), phase=(0.0, 0.0, 0.0),
                                                strength_noise=(WhiteNoise(1.0e-4; rng_id=3), nothing, nothing)))
    for turn in 0:7
        ctx = TrackingContext(turn=turn, seed=42)
        cavh = Octopus._realize(wh.rule, wh.base, ctx)[1]
        dh = Octopus._turn_offset(wh.rule.strength[1], ctx, 4, Float64)[1]
        @test dh == 1.0e-4 * draw(turn, 42, 4, 3) && dh != 0.0
        @test cavh.strengthY[1] === 0.0
        @test cavh.strengthX[1] == 2.0e-3 * (1 + dh)
        @test cavh.strengthX[2:3] === (0.0, 0.0) && cavh.strengthY[2:3] === (0.0, 0.0) && cavh.phase === wh.base.phase
    end
    # A strength table holds RELATIVE factors: all zeros leave both strengths
    # bitwise unchanged on every turn (S * (1 + 0.0) is S), 0.5 scales both by
    # exactly 1.5 (S * 1.5 is the pin).
    wz = compile_runtime(ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), strengthY=(1.0e-3,), phase=(0.1,),
                                                strength_noise=(TurnTable([0.0, 0.0, 0.0]; name="zero"),)))
    for turn in 0:2
        cz = Octopus._realize(wz.rule, wz.base, TrackingContext(turn=turn, seed=1))[1]
        @test cz.strengthX === wz.base.strengthX && cz.strengthY === wz.base.strengthY && cz.phase === wz.base.phase
    end
    whalf = compile_runtime(ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), strengthY=(1.0e-3,), phase=(0.1,),
                                                   strength_noise=(TurnTable([0.5]; name="half"),)))
    chalf = Octopus._realize(whalf.rule, whalf.base, TrackingContext(turn=0, seed=1))[1]
    @test chalf.strengthX[1] == 2.0e-3 * 1.5 && chalf.strengthY[1] == 1.0e-3 * 1.5 && chalf.phase === whalf.base.phase
    @test Octopus._collect_turn_modulation_ids!(UInt64[], ThinCrabCavitySpec{2}(394.0e6;
              phase_noise=(WhiteNoise(1.0e-2; rng_id=7), WhiteNoise(1.0e-2; rng_id=7)))) == UInt64[7]
    @test Octopus._collect_turn_modulation_ids!(UInt64[], ThinCrabCavitySpec{2}(394.0e6;
              phase_noise=(WhiteNoise(1.0e-2; rng_id=7), nothing),
              strength_noise=(nothing, WhiteNoise(1.0e-2; rng_id=9)))) == UInt64[7, 9]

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
    realised = Octopus._realize(comp.inner.rule, comp.inner.base, TrackingContext(turn=0))[1]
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

    # (h) Test 8, the metadata: the validators pass with the new parameters and
    # rule types, both `element_help` forms show them, the schema carries the
    # unit, the keyword is declared, and the public names are exported.
    @test validate_element_metadata().passed
    @test validate_configuration_metadata() === true
    for help in (sprint(io -> element_help(io, :thin_crab_cavity)),
                 sprint(io -> element_help(io, ThinCrabCavitySpec)))
        @test occursin("phase_noise", help) && occursin("strength_noise", help)
        # The help's Example line renders the registered example, which never
        # set a rule: it carries NEITHER spelling of inactive -- not the stored
        # coercion `(nothing, nothing)` beside the `default=()` the parameter
        # lines print, nor `()` (2026-10-13 neighbour audit, U6-4) -- while the
        # example's real values stay. The line after "Example:", not the
        # construction help, which also spells `ElementSpec{:thin_crab_cavity}(;`.
        help_lines = split(help, '\n')
        example_line = help_lines[only(findall(==("Example:"), help_lines)) + 1]
        @test startswith(example_line, "  ElementSpec{:thin_crab_cavity}(;")
        @test !occursin("phase_noise", example_line) && !occursin("strength_noise", example_line)
        # the example's values read through the registry, not copied (plan step 8 moved them to machine values)
        ex = Octopus.params(Octopus.ELEMENT_META_BY_KIND[:thin_crab_cavity].example)
        @test occursin("strengthX=$(repr(ex[:strengthX]))", example_line) && occursin("phase=$(repr(ex[:phase]))", example_line)
    end
    # `?ThinCrabCavitySpec` -- the abstract type's docstring, the one `@doc`
    # resolves -- explains both parameters: the paragraph once sat on the
    # `function (::Type{ThinCrabCavitySpec{N}})(...)` constructor, whose
    # docstring binds to `Core.Type`, where no `?` lookup finds it (U6-1); the
    # RF kind, whose constructor is a plain method on the name, for symmetry.
    @test occursin("phase_noise", string(@doc ThinCrabCavitySpec)) &&
          occursin("strength_noise", string(@doc ThinCrabCavitySpec))
    @test occursin("phase_noise", string(@doc ThinRFCavitySpec)) &&
          occursin("strength_noise", string(@doc ThinRFCavitySpec))
    schema = parameter_schema(ElementSpec{:thin_crab_cavity})
    @test haskey(schema, :phase_noise) && schema.phase_noise.unit == "rad"
    @test haskey(schema, :strength_noise)
    @test :turn_modulation in physics_keywords(ElementSpec{:thin_crab_cavity})
    for name in (:update, :update_line, :realize)
        @test !(name in names(Octopus))
        @test_throws ArgumentError getfield(Octopus,name)(w,ctx_d)
    end
    @test_throws ArgumentError TurnModulated(w.base,w.rule)
    for name in (:WhiteNoise, :PinkNoise, :TurnTable, :TurnModulated, :TurnValue, :TurnProgram,
                 :turn_value, :TURN, :turn_modulation_provenance)
        @test name in names(Octopus)
    end

    # (i) The rule catalogue TRIPWIRE (2026-10-12 review, C3/D4). The set of
    # concrete rules is DERIVED from the `AbstractTurnRule` tree, never
    # hand-copied: every member must own `_turn_offset` and `_rule_kind`
    # methods narrower than Any, pass the crab cavity's `_is_turn_rule`, build
    # its provenance slot through the generic `_push_rule_slot!`, and be named
    # by `construction_help`, the `phase_noise` meaning and `_turn_rule_names()`
    # (the string the `_rule_tuple` messages print). The instance table is this
    # test's SINGLE declared list, pinned against the derived set in both
    # directions, so a fourth rule fails here by name.
    # (the table holds two turns so part (k) below can realise it at turns 0
    # and 1; nothing in (i) reads its length; the spectral rule's 64-turn
    # table covers them and its 32 bins sit at the few-bins warning's edge,
    # silent -- 2026-10-16, the fourth rule: it resolves to a TurnTable at
    # compile, so its own `_turn_offset` refuses by name and (k) compares the
    # draw against the slot's COMPILED rule)
    rule_instances = Dict{Any,Any}(WhiteNoise => WhiteNoise(1.0; rng_id=1),
                                   PinkNoise => PinkNoise(1.0; rng_id=1),
                                   TurnTable => TurnTable([0.0, 0.0]),
                                   SpectralNoise => SpectralNoise(1.0, (1 / 64, 0.5), :flat; rng_id=1, turns=64))
    derived_rules = Set(Any[Octopus._concrete_octopus_subtypes(Octopus.AbstractTurnRule)...])
    @test derived_rules == Set(Any[WhiteNoise, PinkNoise, TurnTable, SpectralNoise])
    @test Set(Any[keys(rule_instances)...]) == derived_rules
    owns_rule_method(f, pos, R) = any(methods(f)) do m
        P = Base.unwrap_unionall(m.sig).parameters
        length(P) > pos || return false
        S = Base.rewrap_unionall(P[pos + 1], m.sig)
        return S !== Any && R <: S
    end
    help_text = construction_help(ThinCrabCavitySpec)
    meaning_text = parameter_schema(ElementSpec{:thin_crab_cavity}).phase_noise.meaning
    catalogue = Octopus._turn_rule_names()
    @test catalogue == join(sort!(string.(nameof.(collect(derived_rules)))), ", ")
    for R in derived_rules
        @testset let rule = nameof(R)
            @test haskey(rule_instances, R)
            @test occursin(string(nameof(R)), help_text)
            @test occursin(string(nameof(R)), meaning_text)
            @test occursin(string(nameof(R)), catalogue)
            @test owns_rule_method(Octopus._turn_offset, 1, R)
            # The kind label is declared on the TYPE since 2026-10-16 (so the
            # vocabulary `_turn_rule_kinds()` derives without an instance); the
            # instance form is one generic forwarder, so the pin probes `Type{R}`.
            @test owns_rule_method(Octopus._rule_kind, 1, Type{R})
            @test Octopus._rule_kind(R) === Octopus._rule_kind(rule_instances[R])
            @test Octopus._rule_kind(R) in Octopus._turn_rule_kinds()
            @test haskey(rule_instances, R) && Octopus._is_turn_rule(rule_instances[R])
            @test haskey(rule_instances, R) &&
                  Octopus._push_rule_slot!(Any[], rule_instances[R], "phase_noise[1]")[1].kind ===
                  Octopus._rule_kind(rule_instances[R])
        end
    end
    @test Octopus._is_turn_rule(nothing) && !Octopus._is_turn_rule(1.0)
    # The refusal messages print the derived catalogue and name the slot, so a
    # new rule is named there without a hand edit.
    err_cat = try
        ThinCrabCavitySpec{1}(394.0e6; phase_noise=(1.0,))
    catch e
        e
    end
    @test err_cat isa ArgumentError && occursin(catalogue, sprint(showerror, err_cat))
    @test occursin("phase_noise[1]", sprint(showerror, err_cat))

    # (j) The KIND and CONTAINER tripwires (stage 3, 2026-10-13: the RF cavity
    # by the same wrap). The set of modulated kinds is DERIVED from the methods
    # of `_turn_modulation_wrap` whose spec parameter is narrower than Any and
    # pinned in both directions against the two known kinds. Every member must
    # declare the `:turn_modulation` keyword and both rule parameters (both
    # meanings naming every rule of the derived catalogue, the `phase_noise`
    # one with the rad unit; review F4, 2026-10-16: the strength meanings
    # were unchecked and the crab's had lost PinkNoise), mention
    # both in `construction_help`, hold both exemption rows of the
    # effectiveness contract (`DEFAULT_INACTIVE_ELEMENT_PARAMS`), own a specific
    # `_turn_rule_values` method, and compile its registered example with a
    # white rule on `phase_noise` -- in the kind's own shape, derived from the
    # example's stored value -- to a `TurnModulated` whose container owns a
    # `_slot_rules` method whose first slot IS that rule. Then the container
    # sets of `realize` (the arithmetic) and `_slot_rules` (the declaration)
    # must coincide: a container with one and not the other fails here by name.
    wrap_kinds = Set(Any[])
    for m in methods(Octopus._turn_modulation_wrap)
        S = Base.unwrap_unionall(m.sig).parameters[2]
        S === Any || push!(wrap_kinds, Base.rewrap_unionall(S, m.sig))
    end
    @test wrap_kinds == Set(Any[ElementSpec{:thin_crab_cavity}, ElementSpec{:thin_rf_cavity}])
    owns_first_method(f, X) = any(methods(f)) do m
        P = Base.unwrap_unionall(m.sig).parameters
        length(P) >= 2 || return false
        S = Base.rewrap_unionall(P[2], m.sig)
        return S !== Any && X <: S && !(ElementSpec <: S)
    end
    for K in wrap_kinds
        @testset let modulated_kind = kind(K)
            @test :turn_modulation in physics_keywords(K)
            schema_k = parameter_schema(K)
            @test haskey(schema_k, :phase_noise) && haskey(schema_k, :strength_noise)
            @test haskey(schema_k, :phase_noise) && schema_k.phase_noise.unit == "rad"
            for R in derived_rules
                @test haskey(schema_k, :phase_noise) &&
                      occursin(string(nameof(R)), schema_k.phase_noise.meaning)
            end
            @test haskey(schema_k, :strength_noise) && occursin("rule", schema_k.strength_noise.meaning)
            for R in derived_rules
                @test haskey(schema_k, :strength_noise) &&
                      occursin(string(nameof(R)), schema_k.strength_noise.meaning)
            end
            help_k = construction_help(K)
            @test occursin("phase_noise", help_k) && occursin("strength_noise", help_k)
            # ...and names every rule of the derived catalogue: the per-rule
            # loop in (i) binds the crab help alone, so a fourth rule missing
            # from another kind's hand-written help passed here (2026-10-13
            # neighbour audit, U6-5).
            for R in derived_rules
                @test occursin(string(nameof(R)), help_k)
            end
            @test haskey(Octopus.DEFAULT_INACTIVE_ELEMENT_PARAMS, (kind(K), :phase_noise))
            @test haskey(Octopus.DEFAULT_INACTIVE_ELEMENT_PARAMS, (kind(K), :strength_noise))
            @test owns_first_method(Octopus._turn_rule_values, K)
            meta_k = element_meta(K)
            @test meta_k !== nothing && meta_k.friendly_constructor !== nothing
            if meta_k !== nothing && meta_k.friendly_constructor !== nothing
                ex = example_spec(K)
                white_k = WhiteNoise(1.0e-2; rng_id=1)
                stored = getparam(ex, :phase_noise, nothing)
                # The kind's shape from its example: a per-slot tuple keeps its
                # length with the rule in slot 1; a scalar is the rule itself.
                value_k = stored isa Tuple ? ntuple(i -> i == 1 ? white_k : nothing, length(stored)) : white_k
                kw_k = Dict{Symbol,Any}(params(ex))
                kw_k[:phase_noise] = value_k
                wk = compile_runtime(meta_k.friendly_constructor(; kw_k...))
                @test wk isa TurnModulated
                if wk isa TurnModulated
                    @test owns_first_method(Octopus._slot_rules, typeof(wk.rule))
                    slots_k = Octopus._slot_rules(wk.rule)
                    @test slots_k isa Tuple && all(p -> p isa Tuple && p[1] isa String, slots_k)
                    @test first(slots_k)[2] === white_k
                    @test startswith(first(slots_k)[1], "phase_noise")
                    @test Octopus._turn_modulation_slots(wk.rule)[1].rng_id == 1
                end
            end
        end
    end
    # The CONVERSE of the kind tripwire (U6-5): the kinds carrying the
    # `:turn_modulation` keyword and the kinds owning a specific
    # `_turn_rule_values` method are exactly the wrap kinds, so a kind that
    # declares the keyword without the wrap, or the collector method without
    # the keyword, fails here by name (the hand assertion on
    # `:thin_accelerating_cavity` in the RF testset is one instance of this).
    keyword_kinds = Set(Any[T for T in registered_element_specs() if :turn_modulation in physics_keywords(T)])
    @test keyword_kinds == wrap_kinds
    values_kinds = Set(Any[Base.rewrap_unionall(Base.unwrap_unionall(m.sig).parameters[2], m.sig)
                           for m in methods(Octopus._turn_rule_values)
                           if Base.unwrap_unionall(m.sig).parameters[2] !== Any])
    @test values_kinds == wrap_kinds
    container_set(f) = Set(Any[Base.unwrap_unionall(Base.unwrap_unionall(m.sig).parameters[2]).name.wrapper
                               for m in methods(f)])
    @test container_set(Octopus._realize) == container_set(Octopus._slot_rules)
    @test container_set(Octopus._realize) == Set(Any[Octopus.CrabCavityNoise, Octopus.RFCavityNoise])
    # The record's shared evaluation and the nominals (2026-10-15,
    # docs/design/turn_modulation_record.md D3 and D5): every container with a
    # `_slot_rules` declaration owns `_realize_draws` (the one evaluation
    # `realize` projects, whose draws the run artifact records) and
    # `_slot_nominals` (the nominals written beside the provenance); a future
    # container missing either fails here by name.
    @test container_set(Octopus._realize_draws) == container_set(Octopus._slot_rules)
    @test container_set(Octopus._slot_nominals) == container_set(Octopus._slot_rules)

    # (k) The STATELESS-RULE tripwire (2026-10-13 neighbour audit, U1-1; design
    # D6). The task layer keeps a rule's SUCCESSOR only within one `execute!`
    # call on the fast loop (a bare task rebinds a local that dies with the
    # call) and within one plan on the general loop (a plan-key flip restarts
    # from the compiled elements), so the `execute!` promise that split calls
    # equal one call rests on every shipped rule returning ITSELF from
    # `realize`: measured with a counting probe rule, fast 2x5 restarted at
    # the second call, (5,0),(6,1), where general 2x5 continued, (5,5),(6,6).
    # Pinned for every rule of the derived catalogue in every shipped
    # container: the containers are reached through the wrap kinds' registered
    # examples (the rule in the first phase slot, the kind's own shape), and
    # the set reached must be the container set of `_slot_rules`, so the first
    # stateful rule or an unreachable container fails here by name and must
    # confront the two loops (persist successors or forbid state: the owner's
    # call, docs/todo.md).
    containers_seen = Set(Any[])
    for K in wrap_kinds, R in sort!(collect(derived_rules); by=string)
        meta_k = element_meta(K)
        (meta_k !== nothing && meta_k.friendly_constructor !== nothing) || continue
        ex = example_spec(K)
        stored = getparam(ex, :phase_noise, nothing)
        rule_k = rule_instances[R]
        value_k = stored isa Tuple ? ntuple(i -> i == 1 ? rule_k : nothing, length(stored)) : rule_k
        kw_k = Dict{Symbol,Any}(params(ex))
        kw_k[:phase_noise] = value_k
        wk = compile_runtime(meta_k.friendly_constructor(; kw_k...))
        @testset let modulated_kind = kind(K), rule = nameof(R)
            @test wk isa TurnModulated
            if wk isa TurnModulated
                push!(containers_seen, typeof(wk.rule).name.wrapper)
                for turn in (0, 1)
                    ctx_k = TrackingContext(turn=turn, seed=42)
                    realised, successor = Octopus._realize(wk.rule, wk.base, ctx_k)
                    @test successor === wk.rule
                    @test typeof(realised) === typeof(wk.base)
                    # The ONE shared evaluation (record note D5): `realize` is
                    # the projection of `_realize_draws`, whose draws tuple has
                    # one entry per declared slot, the first slot's entry being
                    # the rule's own `_turn_offset` at this turn; and the
                    # nominals align with the slots, one NamedTuple each.
                    r3 = Octopus._realize_draws(wk.rule, wk.base, ctx_k)
                    @test length(r3) == 3 && r3[1] === realised && r3[2] === successor
                    draws_k = r3[3]
                    @test draws_k isa Tuple && length(draws_k) == length(Octopus._slot_rules(wk.rule))
                    # The first slot's rule AS COMPILED: a live rule or a table is the
                    # instance itself; a `SpectralNoise` has resolved to the `TurnTable`
                    # the slot now holds (2026-10-16), the spec-level rule never
                    # realising a turn (its own `_turn_offset` refuses by name).
                    slot1_k = first(Octopus._slot_rules(wk.rule))[2]
                    @test R === SpectralNoise ? slot1_k isa TurnTable : slot1_k === rule_k
                    @test draws_k[1] === Octopus._turn_offset(slot1_k, ctx_k, 1, typeof(draws_k[1]))[1]
                    noms_k = Octopus._slot_nominals(wk.rule, wk.base)
                    @test noms_k isa Tuple && length(noms_k) == length(Octopus._slot_rules(wk.rule))
                    @test all(n -> n isa NamedTuple && haskey(n, :phase), noms_k)
                    @test length(only(Octopus._turn_modulation_columns!(Any[], (wk,))).active) ==
                          length(Octopus._turn_modulation_slots(wk.rule))
                end
                # ...and through the hook the task loops call: the rebuilt
                # wrapper carries the identical rule.
                @test Octopus._update(wk, TrackingContext(turn=1, seed=42)).rule === wk.rule
            end
        end
    end
    @test containers_seen == container_set(Octopus._slot_rules)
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

    # (1) U1-2: `realize`, `update` and `update_line` allocation-free past the
    # splat threshold. `(dphi..., d...)` in the crab cavity's `_realize_draws`
    # was a runtime `Core._apply_iterate` from 33 harmonics on
    # (`max_tuple_splat` = 32): 2176 / 1136 B per call at N = 33, 2624 / 1360 B
    # at N = 40, on the plain hook too; 0 B at 32. `_slot_concat` unrolls it.
    # Pinned at the old threshold, one past it and the design's forty, on the
    # all-white, the one-white and the one-table shapes.
    set_global_rng!(seed=42, method=:philox)
    ctx = TrackingContext(turn=3, seed=42)
    crab(N; kw...) = ThinCrabCavitySpec{N}(394.0e6; strengthX=ntuple(_ -> 2.0e-3, N),
                                           strengthY=ntuple(_ -> 5.0e-4, N), phase=ntuple(_ -> 0.1, N), kw...)
    a_realize(e, c) = least_allocated(() -> Octopus._realize(e.rule, e.base, c))
    a_update(e, c) = least_allocated(() -> Octopus._update(e, c))
    a_line(l, c) = least_allocated(() -> Octopus._update_line(l, c))
    for N in (32, 33, 40)
        shapes = ("white on every slot" => crab(N; phase_noise=ntuple(_ -> WhiteNoise(1.0e-2), N),
                                                strength_noise=ntuple(_ -> WhiteNoise(1.0e-2), N)),
                  "white on the last phase only" => crab(N; phase_noise=(ntuple(_ -> nothing, N - 1)..., WhiteNoise(1.0e-2))),
                  "table on the last strength only" => crab(N; strength_noise=(ntuple(_ -> nothing, N - 1)...,
                                                                               TurnTable(collect(0.001:0.001:0.064); name="t64"))))
        for (label, spec) in shapes
            e = compile_runtime(spec)
            @test e isa Octopus.TurnModulated
            for _ in 1:2
                a_realize(e, ctx); a_update(e, ctx); a_line((e,), ctx)
            end
            @testset let N = N, shape = label
                @test a_realize(e, ctx) == 0
                @test a_update(e, ctx) == 0
                @test a_line((e,), ctx) == 0
                @test typeof(Octopus._update(e, ctx)) === typeof(e)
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
@testset "Turn modulation: slot bounds and labels at the wrap" begin
    # 2026-10-13 neighbour audit, U7-1 (and the label half of U5-2). A pink
    # generator k of slot s draws component `_RULE_COMPONENT_BASE + s +
    # _PINK_COMPONENT_STRIDE (k + 1)`, a white rule on slot s the component
    # `_RULE_COMPONENT_BASE + s`, so on a container of more than 64 slots a
    # `PinkNoise` collides with another rule on the same rng_id: measured on
    # the unfixed tree, N = 33 harmonics (66 slots) with a pink rule on slot 1
    # and a white rule on slot 65 drew IDENTICAL normals on 64 of 64 turns
    # (corr 0.287 over 16384 turns; two pinks on slots 1 and 65 correlate at
    # 0.958 under a time scaling), N = 32 (64 slots) 0 of 64. The bound was
    # documented and unenforced. The two-argument `TurnModulated(base, rule)`
    # constructor -- the one choke point every modulated element passes -- now
    # applies `_check_slot_rules`, which refuses that and also validates the
    # slot labels the window message and the run artifact's group use
    # (non-empty, free of '/', unique within the container).
    crabN(N; phase_noise=ntuple(_ -> nothing, N), strength_noise=ntuple(_ -> nothing, N)) =
        ThinCrabCavitySpec{N}(394.0e6; strengthX=ntuple(_ -> 2.0e-3, N), phase=ntuple(_ -> 0.0, N),
                              phase_noise=phase_noise, strength_noise=strength_noise)
    one_at(N, i, rule) = ntuple(j -> j == i ? rule : nothing, N)
    sb_ctx(turn) = TrackingContext(turn=turn, seed=42, rng_method=:philox)

    # (a) N = 33 with one PinkNoise on any slot is refused at compile, the
    # message naming the 66 slots, the stride 64 and the way out (32 harmonics,
    # or white and table rules only); through a task the compile is the first
    # execute!, which throws the same.
    for (pn, sn) in ((one_at(33, 1, PinkNoise(1.0; rng_id=7)), ntuple(_ -> nothing, 33)),
                     (ntuple(_ -> nothing, 33), one_at(33, 33, PinkNoise(1.0e-3; rng_id=7))),
                     (one_at(33, 17, PinkNoise(1.0; rng_id=7)), one_at(33, 2, WhiteNoise(1.0; rng_id=7))))
        err = try
            compile_runtime(crabN(33; phase_noise=pn, strength_noise=sn))
            nothing
        catch e
            e
        end
        @test err isa ArgumentError
        @test err isa ArgumentError && occursin("66", err.msg) && occursin("64", err.msg) &&
              occursin("PinkNoise", err.msg) && occursin("32", err.msg) && occursin("rng_id", err.msg)
    end
    rep33 = Phase6DRep(zeros(4), zeros(4), zeros(4), zeros(4), zeros(4), zeros(4))
    @test_throws ArgumentError execute!(
        TrackingTask((crabN(33; phase_noise=one_at(33, 1, PinkNoise(1.0; rng_id=7))),)), rep33; turns=1)

    # (b) N = 32 with a PinkNoise on slot 64 (the last strength slot) compiles,
    # realises on that slot alone and tracks through execute!.
    spec32 = crabN(32; strength_noise=one_at(32, 32, PinkNoise(1.0e-4; rng_id=7)))
    w32 = compile_runtime(spec32)
    @test w32 isa TurnModulated
    @test length(Octopus._slot_rules(w32.rule)) == 64
    r32 = Octopus._realize(w32.rule, w32.base, sb_ctx(3))[1]
    off64 = Octopus._turn_offset(PinkNoise(1.0e-4; rng_id=7), sb_ctx(3), 64, Float64)[1]
    @test off64 != 0.0
    # Relative scaling (2026-10-15): `nominal * (1 + d)` is the representable pin,
    # one factor on both planes; strengthY is 0 on this fixture and stays
    # EXACTLY 0.0 (a horizontal cavity's amplitude noise kicks nothing vertically).
    @test r32.strengthX[32] == w32.base.strengthX[32] * (1 + off64) && r32.strengthY[32] === 0.0
    @test r32.strengthX[32] != w32.base.strengthX[32] + off64   # the superseded additive pin
    @test r32.strengthX[1:31] == w32.base.strengthX[1:31] && r32.phase == w32.base.phase
    n32 = 20
    rep32 = Phase6DRep(collect(range(-1.0e-3, 1.0e-3; length=n32)), zeros(n32), zeros(n32), zeros(n32),
                       zeros(n32), zeros(n32))
    execute!(TrackingTask((spec32,)), rep32; turns=2)
    @test any(!=(0.0), rep32.pz)

    # (c) N = 33 with white and table rules only compiles: the bound is the
    # pink rule's, not the harmonic count's; the shipped containers pass their
    # own check.
    w33 = compile_runtime(crabN(33; phase_noise=one_at(33, 1, WhiteNoise(1.0e-2; rng_id=7)),
                                strength_noise=one_at(33, 33, TurnTable([1.0e-5, 2.0e-5]; name="t"))))
    @test w33 isa TurnModulated && length(Octopus._slot_rules(w33.rule)) == 66
    @test Octopus._check_slot_rules(w33.rule) === nothing
    @test Octopus._check_slot_rules(w32.rule) === nothing
    @test Octopus._check_slot_rules(Octopus.RFCavityNoise(PinkNoise(1.0; rng_id=7), nothing)) === nothing
    @test Octopus._check_slot_rules(Octopus.RFCavityNoise(nothing, nothing)) === nothing

    # (d) The label half, on hand-built slot tables (the containers have no
    # abstract root a test could subtype, and a test-local `_slot_rules` method
    # would enter the container tripwire; `_check_slot_table` is the function
    # `_check_slot_rules` applies to `_slot_rules(rule)`): a duplicate, an
    # empty and a '/'-carrying label are each refused naming the label, a
    # 65-slot table is refused with a pink rule and accepted without one, and
    # 64 slots with a pink rule on the last one pass.
    err_dup = try
        Octopus._check_slot_table((("phase_noise[1]", nothing), ("strength_noise[1]", nothing),
                                   ("phase_noise[1]", WhiteNoise(1.0; rng_id=7))))
        nothing
    catch e
        e
    end
    @test err_dup isa ArgumentError && occursin("phase_noise[1]", err_dup.msg) && occursin("twice", err_dup.msg)
    err_empty = try
        Octopus._check_slot_table((("phase_noise", nothing), ("", nothing)))
        nothing
    catch e
        e
    end
    @test err_empty isa ArgumentError && occursin("empty", err_empty.msg)
    err_slash = try
        Octopus._check_slot_table((("phase/noise", nothing),))
        nothing
    catch e
        e
    end
    @test err_slash isa ArgumentError && occursin("phase/noise", err_slash.msg) && occursin("'/'", err_slash.msg)
    table(n, rule, at) = ntuple(i -> ("slot[$(i)]", i == at ? rule : nothing), n)
    err65 = try
        Octopus._check_slot_table(table(65, PinkNoise(1.0; rng_id=7), 3))
        nothing
    catch e
        e
    end
    @test err65 isa ArgumentError && occursin("65", err65.msg) && occursin("64", err65.msg)
    @test Octopus._check_slot_table(table(65, WhiteNoise(1.0; rng_id=7), 65)) === nothing
    @test Octopus._check_slot_table(table(64, PinkNoise(1.0; rng_id=7), 64)) === nothing
    @test Octopus._check_slot_table(()) === nothing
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
    # mirrors by a stated margin; on the main checkout the function is absent,
    # so running this block there errors rather than informs.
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
        @test t isa TurnTable{Float64}
        tables[label] = (t, sp_check1(t.offsets, S, lb, ub, sp_N, sp_sigma; label=label))
    end
    for (label, preset, S) in (("flat N=64 Nyquist", :flat, sp_shapes.flat), ("pink N=64 Nyquist", :pink, sp_shapes.pink))
        t64 = @test_logs spectral_turn_table(preset, sp_sigma, (1 / 64, 0.5); turns=64, seed=sp_seed, rng_id=sp_id)
        r64 = sp_check1(t64.offsets, S, 1 / 64, 0.5, 64, sp_sigma; label=label)
        @test length(r64.ks) == 32 && r64.ks[end] == 32
        @test abs(imag(sp_rfft(t64.offsets)[33])) <= 1.0e-12 * abs(sp_rfft(t64.offsets)[33])   # the Nyquist entry is real
    end
    # the Nyquist bin sign follows the phase: + when cos(phi) >= 0
    t_nyq = @test_logs spectral_turn_table(:flat, 1.0, (1 / 64, 0.5); turns=64, seed=sp_seed, rng_id=sp_id)
    phi_nyq = 2pi * Octopus.octopus_uniform01(UInt64(sp_seed), Octopus.RNG_PHILOX, 0, UInt64(sp_id), 32, 1, Float64)
    @test sign(real(sp_rfft(t_nyq.offsets)[33])) == (cos(phi_nyq) >= 0 ? 1.0 : -1.0)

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
    slope_flat = sp_slope([log2(sp_octave(sp_periodogram(t_flat_wide.offsets), j)) for j in 2:13])
    t_brown = spectral_turn_table("brown" => f -> 1 / f^2, sp_sigma, (2.0^-14, 0.5); turns=sp_N, seed=sp_seed, rng_id=sp_id)
    slope_brown = sp_slope([log2(sp_octave(sp_periodogram(t_brown.offsets), j)) for j in 2:13])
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
    @test t_brown.name == "spectral(brown; sigma=1.0e-5, band=6.103515625e-5..0.5, turns=65536, seed=2026, rng_id=11, slot=0, amplitudes=fixed)"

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
    x_flat = tables["flat"][1].offsets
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
    @test t_again.digest == t_pink.digest && t_again.offsets == t_pink.offsets && t_again.name == t_pink.name
    @test t_pink.name == "spectral(pink; sigma=1.0e-5, band=6.103515625e-5..0.5, turns=65536, seed=2026, rng_id=11, slot=0, amplitudes=fixed)"
    @test tables["flat"][1].name == "spectral(flat; sigma=1.0e-5, band=0.001..0.01, turns=65536, seed=2026, rng_id=11, slot=0, amplitudes=fixed)"
    @test spectral_turn_table(:flat, sp_sigma, (1.0e-3, 1.0e-2); turns=sp_N, seed=sp_seed, rng_id=sp_id, name="mine").name == "mine"
    t_next = spectral_turn_table(:pink, sp_sigma, (2.0^-14, 0.5); turns=sp_N, seed=sp_seed, rng_id=sp_id + 1)
    t_seed = spectral_turn_table(:pink, sp_sigma, (2.0^-14, 0.5); turns=sp_N, seed=sp_seed + 1, rng_id=sp_id)
    keff_pink = sp_keff(sp_shapes.pink, tables["pink"][2].ks, sp_N)
    @testset let K = length(tables["pink"][2].ks), K_eff = keff_pink, corr_next = sp_corr(t_pink.offsets, t_next.offsets),
                 corr_seed = sp_corr(t_pink.offsets, t_seed.offsets), bound = 4 / sqrt(2 * keff_pink)
        @test t_next.digest != t_pink.digest && t_seed.digest != t_pink.digest && t_next.digest != t_seed.digest
        @test abs(corr_next) <= bound       # measured -0.084 against 0.165 (K_eff 294 of 32765 bins)
        @test abs(corr_seed) <= bound
        @test abs(K_eff - 294.4) < 1.0
    end
    full = spectral_turn_table(:flat, sp_sigma, (1 / sp_N, 0.5); turns=sp_N, seed=sp_seed, rng_id=sp_id)
    full_next = spectral_turn_table(:flat, sp_sigma, (1 / sp_N, 0.5); turns=sp_N, seed=sp_seed, rng_id=sp_id + 1)
    @test length(sp_bins(1 / sp_N, 0.5, sp_N)) == sp_N ÷ 2
    @test abs(sp_corr(full.offsets, full_next.offsets)) <= 4 / sqrt(sp_N)   # the note's bound: K_eff = N/2 here
    t_hz = spectral_turn_table(:pink, sp_sigma, (2.0^-14 * 65536.0, 0.5 * 65536.0); turns=sp_N, seed=sp_seed, rng_id=sp_id, f_rev=65536.0)
    @test t_hz.offsets == t_pink.offsets && t_hz.name == t_pink.name
    t_hz_real = spectral_turn_table(:pink, sp_sigma, (100.0, 39100.0); turns=sp_N, seed=sp_seed, rng_id=sp_id, f_rev=78.2e3)
    sp_check1(t_hz_real.offsets, sp_shapes.pink, 100.0 / 78.2e3, 39100.0 / 78.2e3, sp_N, sp_sigma; label="pink in hertz, f_rev 78.2 kHz")
    @test occursin("band=$(repr(100.0 / 78.2e3))..$(repr(39100.0 / 78.2e3))", t_hz_real.name)
    t_32 = spectral_turn_table(:pink, sp_sigma, (2.0^-14, 0.5); turns=sp_N, seed=sp_seed, rng_id=sp_id, T=Float32)
    @test t_32 isa TurnTable{Float32} && t_32.offsets == Float32.(t_pink.offsets)
    @test spectral_turn_table(:flat, 0, (1 / 32, 0.5); turns=1024, seed=1, rng_id=1).offsets == zeros(1024)   # sigma 0: a quiet table
    # The `slot` keyword (review F1, 2026-10-16): the table's slot enters the
    # bin keying as the counter RNG's turn field. `slot = 0` is the default
    # and the offline table, bitwise the default's (its phases are the ones
    # (e) pinned, turn field 0); slot 1 under the same (seed, rng_id) is
    # another table, named `slot=1`, with the sample correlation of two
    # independent tables of one spectrum (the bound above), its phases the
    # documented draws with 1 in the turn field; slots 1 and 2 differ from
    # each other likewise; the Rayleigh moduli follow the slot as the phases
    # do. `_resolve_turn_rule` passes a rule's slot (the consumer testset).
    t_slot0 = spectral_turn_table(:pink, sp_sigma, (2.0^-14, 0.5); turns=sp_N, seed=sp_seed, rng_id=sp_id, slot=0)
    t_slot1 = spectral_turn_table(:pink, sp_sigma, (2.0^-14, 0.5); turns=sp_N, seed=sp_seed, rng_id=sp_id, slot=1)
    t_slot2 = spectral_turn_table(:pink, sp_sigma, (2.0^-14, 0.5); turns=sp_N, seed=sp_seed, rng_id=sp_id, slot=2)
    @test t_slot0.offsets == t_pink.offsets && t_slot0.digest == t_pink.digest && t_slot0.name == t_pink.name
    @test occursin("rng_id=11, slot=0, amplitudes=fixed", t_pink.name)
    @test t_slot1.name == replace(t_pink.name, "slot=0" => "slot=1") && t_slot2.name == replace(t_pink.name, "slot=0" => "slot=2")
    @testset let K_eff = keff_pink, corr_01 = sp_corr(t_pink.offsets, t_slot1.offsets),
                 corr_12 = sp_corr(t_slot1.offsets, t_slot2.offsets), bound = 4 / sqrt(2 * keff_pink)
        @test t_slot1.digest != t_pink.digest && t_slot2.digest != t_pink.digest && t_slot2.digest != t_slot1.digest
        @test abs(corr_01) <= bound
        @test abs(corr_12) <= bound
    end
    ks_slot = tables["pink"][2].ks
    X_slot1 = sp_rfft(t_slot1.offsets)
    phase_slot1 = [cis(2pi * Octopus.octopus_uniform01(UInt64(sp_seed), Octopus.RNG_PHILOX, 1, UInt64(sp_id), k, 1, Float64)) for k in ks_slot]
    @test maximum(abs(X_slot1[k + 1] / abs(X_slot1[k + 1]) - phase_slot1[j]) for (j, k) in enumerate(ks_slot) if k != sp_N ÷ 2) <= 1.0e-9
    @test maximum(abs(X_slot1[k + 1] / abs(X_slot1[k + 1]) - sp_rfft(t_pink.offsets)[k + 1] / abs(sp_rfft(t_pink.offsets)[k + 1]))
                  for k in ks_slot if k != sp_N ÷ 2) > 1.0          # the slot-0 phases are NOT slot 1's (the comparison can fail)
    t_slot1_r = spectral_turn_table(:pink, sp_sigma, (2.0^-14, 0.5); turns=sp_N, seed=sp_seed, rng_id=sp_id, slot=1, amplitudes=:rayleigh)
    rho_slot1 = [sqrt(sum(abs2, Octopus.octopus_normal_pair(UInt64(sp_seed), Octopus.RNG_PHILOX, 1, UInt64(sp_id), k, 2, Float64)) / 2) for k in ks_slot]
    q_slot1 = [sp_rfft(t_slot1_r.offsets)[k + 1] / X_slot1[k + 1] for k in ks_slot]
    @test maximum(abs(imag(z)) / abs(z) for z in q_slot1) <= 1.0e-10
    @test maximum(abs.(real.(q_slot1) .- rho_slot1) ./ rho_slot1) <= 1.0e-10
    @test t_slot1_r.name == replace(t_slot1.name, "amplitudes=fixed" => "amplitudes=rayleigh")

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
        Pr = sp_periodogram(tr.offsets)
        ratio = [Pr[k + 1] / (c^2 * S(k / sp_N)) for k in ks]
        mean_ratio = sum(ratio) / K
        var_ratio = sum(abs2, ratio .- mean_ratio) / K
        peak = maximum(Pr[k + 1] for k in ks)
        Xf = sp_rfft(tf.offsets)
        Xr = sp_rfft(tr.offsets)
        q = [Xr[k + 1] / Xf[k + 1] for k in ks]
        rho = [sqrt(sum(abs2, Octopus.octopus_normal_pair(UInt64(sp_seed), Octopus.RNG_PHILOX, 0, UInt64(sp_id), k, 2, Float64)) / 2)
               for k in ks]
        @testset let table = label * " rayleigh", K = K, K_eff = keff, mean_ratio = mean_ratio, var_ratio = var_ratio,
                     rms_rel = sp_rms(tr.offsets) / sp_sigma - 1, outside_over_peak = maximum(Pr[.!rf.inband]) / peak,
                     dc_over_peak = Pr[1] / peak, max_ratio_dev = maximum(abs.(ratio .- 1)),
                     fixed_var_ratio = sum(abs2, [rf.P[k + 1] / (c^2 * S(k / sp_N)) for k in ks] .- 1) / K
            @test tr isa TurnTable{Float64} && length(tr.offsets) == sp_N
            @test tr.name == replace(tf.name, "amplitudes=fixed" => "amplitudes=rayleigh")
            @test tr.digest != tf.digest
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
        @test spectral_turn_table(preset, sp_sigma, (lb, ub); turns=sp_N, seed=sp_seed, rng_id=sp_id, amplitudes=:rayleigh).digest == tr.digest
        tr_next = spectral_turn_table(preset, sp_sigma, (lb, ub); turns=sp_N, seed=sp_seed, rng_id=sp_id + 1, amplitudes=:rayleigh)
        @testset let table = label * " rayleigh", corr_next = sp_corr(tr.offsets, tr_next.offsets), bound = 4 / sqrt(keff)
            @test tr_next.digest != tr.digest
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
    @testset let kurt_rayleigh_flat_wide = sp_kurt(tr_flat_wide.offsets), kurt_fixed_flat_wide = sp_kurt(t_flat_wide.offsets),
                 kurt_rayleigh_pink_wide_printed = sp_kurt(rayleigh["pink"].offsets), kurt_fixed_two_bins = sp_kurt(t_two.offsets)
        println("spectral kurtosis: rayleigh flat wide ", kurt_rayleigh_flat_wide, "  fixed flat wide ", kurt_fixed_flat_wide,
                "  rayleigh pink wide (printed, not pinned) ", kurt_rayleigh_pink_wide_printed,
                "  fixed two bins ", kurt_fixed_two_bins)
        @test abs(kurt_rayleigh_flat_wide) <= 0.15
        @test abs(kurt_fixed_flat_wide) <= 0.15
        @test length(sp_bins((1000 - 0.5) / sp_N, (1001 + 0.5) / sp_N, sp_N)) == 2
        @test kurt_fixed_two_bins < -0.5
        @test abs(kurt_fixed_two_bins + 0.75) <= 1.0e-6
    end

    # (h) The equal-digest warning at the task constructor (D4, owner Q6): two
    # elements carrying tables of equal digest warn, naming the digest, the
    # element kind, the slot and the table's name; distinct digests are
    # silent; one table on two slots of ONE cavity is silent; the strong-strong
    # constructor checks both lines through the same call; the collector
    # reports each element's distinct digests once.
    sp_cav(tab) = ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), phase=(0.0,), phase_noise=(tab,))
    @test_logs (:warn, r"same digest") match_mode = :any TrackingTask((sp_cav(t_pink), DriftSpec(L=1.0), sp_cav(t_again)))
    @test_logs TrackingTask((sp_cav(t_pink), DriftSpec(L=1.0), sp_cav(t_next)))
    @test_logs TrackingTask((ThinCrabCavitySpec{2}(394.0e6; strengthX=(2.0e-3, 1.0e-3), phase=(0.0, 0.0),
                                                   phase_noise=(t_pink, t_pink)),))
    @test_logs TrackingTask((ThinCrabCavitySpec{2}(394.0e6; strengthX=(2.0e-3, 1.0e-3), phase=(0.0, 0.0),
                                                   phase_noise=(t_pink, nothing), strength_noise=(nothing, t_pink)),))
    sp_ip = StrongStrongCollision(:ip)
    @test_logs (:warn, r"same digest") match_mode = :any StrongStrongTask((sp_ip, sp_cav(t_pink)), (sp_ip, sp_cav(t_again)))
    @test_logs StrongStrongTask((sp_ip, sp_cav(t_pink)), (sp_ip, sp_cav(t_next)))
    # a crab cavity and an RF cavity sharing one record warn too (the digest is the table's, not the kind's)
    sp_rf(; kw...) = ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=PMASS_EV, kw...)
    @test_logs (:warn, r"same digest") match_mode = :any TrackingTask((sp_cav(t_pink), sp_rf(phase_noise=t_pink)))
    logs_dup, _ = Test.collect_test_logs(() -> TrackingTask((sp_cav(t_pink), DriftSpec(L=1.0), sp_cav(t_again))))
    @test length(logs_dup) == 1
    if length(logs_dup) == 1
        kw = Dict(logs_dup[1].kwargs)
        @test kw[:digests] == [t_pink.digest]
        @test length(kw[:tables]) == 2 && all(occursin("thin_crab_cavity slot 1", s) && occursin(t_pink.name, s) for s in kw[:tables])
    end
    collected = Octopus._collect_turn_tables!(NamedTuple[], (sp_cav(t_pink), DriftSpec(L=1.0), sp_cav(t_next),
                                                             ThinCrabCavitySpec{2}(394.0e6; strengthX=(2.0e-3, 1.0e-3), phase=(0.0, 0.0),
                                                                                   phase_noise=(t_pink, t_pink))))
    @test [e.digest for e in collected] == [t_pink.digest, t_next.digest, t_pink.digest]
    @test [e.slot for e in collected] == [1, 1, 1] && all(e.element === :thin_crab_cavity for e in collected)

    # (i) Check 5, the refusals of D6 by message, each carrying its numbers, on
    # the factory; the few-bins warning with its count and band (32 bins is
    # silent, 31 warns); `rng_id = 0` refused on the factory by name.
    sp_ok(; kw...) = spectral_turn_table(:flat, sp_sigma, (0.1, 0.5); turns=64, seed=1, rng_id=1, kw...)
    refusals = [
        ("turns < 2", () -> spectral_turn_table(:flat, sp_sigma, (0.1, 0.2); turns=1, seed=1, rng_id=1), ["turns", "got 1"]),
        ("turns not an integer", () -> spectral_turn_table(:flat, sp_sigma, (0.1, 0.5); turns=64.0, seed=1, rng_id=1), ["turns", "64.0"]),
        ("no bin", () -> spectral_turn_table(:flat, sp_sigma, (1.0e-3, 2.0e-3); turns=64, seed=1, rng_id=1), ["0.001", "0.002", "64", "0.015625"]),
        ("lb = 0", () -> spectral_turn_table(:flat, sp_sigma, (0.0, 0.2); turns=64, seed=1, rng_id=1), ["lower edge", "lb = 0.0"]),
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
        ("rng_id = 0", () -> spectral_turn_table(:flat, sp_sigma, (0.1, 0.5); turns=64, seed=1, rng_id=0), ["rng_id", "positive", "claims no stream", "SpectralNoise"]),
        ("f_rev = 0", () -> sp_ok(f_rev=0.0), ["f_rev", "positive", "0.0"]),
        ("f_rev < 0", () -> sp_ok(f_rev=-1.0), ["f_rev", "-1.0"]),
        ("f_rev NaN", () -> sp_ok(f_rev=NaN), ["f_rev", "NaN"]),
        ("slot < 0", () -> sp_ok(slot=-1), ["slot", "non-negative", "-1"]),
        ("slot not an integer", () -> sp_ok(slot=1.0), ["slot", "1.0"]),
        ("S not callable", () -> spectral_turn_table("const" => 1.0, sp_sigma, (0.1, 0.5); turns=64, seed=1, rng_id=1), ["callable", "1.0"]),
        ("S of two arguments", () -> spectral_turn_table("pair" => (f, g) -> 1.0, sp_sigma, (0.1, 0.5); turns=64, seed=1, rng_id=1), ["callable"]),
    ]
    for (label, f, needles) in refusals
        err = Test.collect_test_logs(() -> sp_err(f))[2]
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
    @test length(logs_few) == 1 && length(t_few.offsets) == 1024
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
    logs_f2, _ = Test.collect_test_logs() do
        SpectralNoise(sp_sigma, (0.1, 0.11), :flat; turns=1024)
        SpectralNoise(2 * sp_sigma, (0.1, 0.11), :pink; turns=1024)
        spectral_turn_table(:flat, 3 * sp_sigma, (0.1, 0.11); turns=1024, seed=1, rng_id=1)
    end
    @testset let few_bin_constructions = 3, warnings = length(logs_f2)
        @test warnings == 3
        @test all(l -> l.level == Base.CoreLogging.Warn && occursin("only 10 bin", l.message), logs_f2)
        @test [l.message[1:findfirst(':', l.message)] for l in logs_f2] == ["SpectralNoise:", "SpectralNoise:", "spectral_turn_table:"]
    end
    logs_f2b, _ = Test.collect_test_logs() do
        rr_f2 = SpectralNoise(sp_sigma, (0.1, 0.11), :flat; turns=1024)
        sp_f2 = ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), phase=(0.0,), phase_noise=(rr_f2,))
        compile_runtime(sp_f2)
        compile_runtime(sp_f2)
    end
    @testset let construction_then_two_compiles = true, warnings = length(logs_f2b)
        @test warnings == 1
    end
    @test_logs spectral_turn_table(:flat, sp_sigma, (1 / 64, 0.5); turns=64, seed=1, rng_id=1)
    @test_logs (:warn, r"only 31 bin") match_mode = :any spectral_turn_table(:flat, sp_sigma, (2 / 64, 0.5); turns=64, seed=1, rng_id=1)
    @test_logs (:warn, r"only 2 bin") match_mode = :any spectral_turn_table(:pink, sp_sigma, (1 / 1024, 2 / 1024); turns=1024, seed=1, rng_id=1)
    # the DC bin is never evaluated: `:pink` over a band starting at the first bin diverges at zero and is accepted
    @test length(spectral_turn_table(:pink, sp_sigma, (1 / 1024, 0.5); turns=1024, seed=1, rng_id=1).offsets) == 1024

    # (j) `SpectralNoise`, the spec-level rule (owner decision 2026-10-16): the
    # same refusals by name at CONSTRUCTION (prefixed `SpectralNoise:`), the
    # same few-bins warning, `rng_id` through `_rule_stream_id` (0 assigns a
    # fresh stream, an explicit id is claimed so the counter never reissues
    # it), a refused rule claiming no stream; its fields carry the band in
    # tunes, the label, the shape, `turns`, `amplitudes` and `f_rev`.
    sp_refused_id = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)   # handed to every refused rule below; must stay unheld
    rule_refusals = [
        ("turns < 2", () -> SpectralNoise(sp_sigma, (0.1, 0.5), :flat; rng_id=1, turns=1), ["turns", "got 1"]),
        ("no bin", () -> SpectralNoise(sp_sigma, (1.0e-3, 2.0e-3), :flat; rng_id=sp_refused_id, turns=64), ["0.001", "0.002", "64", "0.015625"]),
        ("lb = 0", () -> SpectralNoise(sp_sigma, (0.0, 0.2), :flat; rng_id=sp_refused_id, turns=64), ["lower edge", "lb = 0.0"]),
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
        err = Test.collect_test_logs(() -> sp_err(f))[2]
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
    @test_logs (:warn, r"only 10 bin") match_mode = :any SpectralNoise(sp_sigma, (0.1, 0.11), :flat; rng_id=1, turns=1024)
    r_auto1 = SpectralNoise(sp_sigma, (1 / 64, 0.5), :flat; turns=64)
    r_auto2 = SpectralNoise(sp_sigma, (1 / 64, 0.5), :flat; turns=64)
    @test r_auto1.rng_id != r_auto2.rng_id && r_auto1.rng_id > 0 && r_auto2.rng_id > r_auto1.rng_id
    r_explicit = SpectralNoise(sp_sigma, (1 / 64, 0.5), :pink; rng_id=r_auto2.rng_id + 1000, turns=64, amplitudes=:rayleigh)
    @test r_explicit.rng_id == r_auto2.rng_id + 1000
    @test Octopus._rng_id_held(r_explicit.rng_id) && Octopus.next_rng_id!() != r_explicit.rng_id   # claimed: held, never reissued
    @test r_explicit isa SpectralNoise && r_explicit isa Octopus.AbstractTurnRule
    @test (r_explicit.sigma, r_explicit.lb, r_explicit.ub, r_explicit.label, r_explicit.turns, r_explicit.amplitudes, r_explicit.f_rev) ==
          (sp_sigma, 1 / 64, 0.5, "pink", 64, :rayleigh, nothing)
    @test r_explicit.S(0.25) == 4.0 && r_explicit.band == (1 / 64, 0.5)
    r_hz = SpectralNoise(sp_sigma, (100.0, 39100.0), :pink; rng_id=1, turns=sp_N, f_rev=78.2e3)
    @test (r_hz.lb, r_hz.ub, r_hz.f_rev, r_hz.band) == (100.0 / 78.2e3, 39100.0 / 78.2e3, 78.2e3, (100.0, 39100.0))
    r_custom = SpectralNoise(sp_sigma, (1 / 64, 0.5), "measured LLRF" => f -> 1 + f; rng_id=1, turns=64)
    @test r_custom.label == "measured LLRF" && r_custom.S(1.0) == 2.0
    # the spec-level rule never realises a turn by itself: its `_turn_offset`
    # refuses by name (a compiled line holds the resolved table instead; the
    # consumer testset pins that)
    err_off = sp_err(() -> Octopus._turn_offset(r_auto1, TrackingContext(turn=0, seed=1), 1, Float64))
    @test err_off isa ArgumentError && occursin("resolves to a TurnTable", sp_msg(err_off))
    @test Octopus._rule_kind(r_auto1) === :spectral
end
@testset "Spectral turn table: the producer through the consumer and the recorder" begin
    # docs/design/spectral_turn_table.md section 6, checks 6 and 7, and the
    # owner's 2026-10-16 decision that `SpectralNoise` resolves to the table at
    # compile: a run with a spectral table on one slot writes the canonical
    # name and the digest into the `:turn_modulation` receipt and the
    # artifact's slot group (read back through `turn_modulation_provenance`);
    # a one-particle `TrackingTask` with `record_turn_modulation = true` over
    # N = 4096 turns records the table bitwise and the recorded series passes
    # check 1, on CPU threads and on CUDA; the same through `SpectralNoise`,
    # whose recorded series equals the offline table built with the global
    # seed and the rule's rng_id, bit for bit. The one-particle probe testset
    # itself needs no change: a table is a table (the design states it).
    sc_rfft = Octopus.FFTW.rfft
    sc_bins(lb, ub, N) = [k for k in 1:N÷2 if lb <= k / N <= ub]
    sc_scale(S, ks, N, sigma) = sigma * N / sqrt(sum(((iseven(N) && k == N ÷ 2) ? 1.0 : 2.0) * S(k / N) for k in ks))
    sc_rms(x) = (m = sum(x) / length(x); sqrt(sum(abs2, x .- m) / length(x)))
    # check 1 of the producer testset, on a recorded series
    function sc_check1(x, S, lb, ub, N, sigma; label)
        ks = sc_bins(lb, ub, N)
        c = sc_scale(S, ks, N, sigma)
        P = abs2.(sc_rfft(x))
        inband = falses(N ÷ 2 + 1)
        for k in ks
            inband[k + 1] = true
        end
        peak = maximum(P[k + 1] for k in ks)
        @testset let series = label, bins = length(ks), rms_rel = sc_rms(x) / sigma - 1,
                     periodogram_rel = maximum(abs(P[k + 1] / c^2 - S(k / N)) / S(k / N) for k in ks),
                     outside_over_peak = maximum(P[.!inband]) / peak, dc_over_peak = P[1] / peak
            @test length(x) == N
            @test abs(rms_rel) <= 1.0e-12
            @test periodogram_rel <= 1.0e-10
            @test outside_over_peak <= 1.0e-12
            @test dc_over_peak <= 1.0e-12
        end
    end
    sc_pink(f) = 1.0 / f
    sc_crab(rule) = ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), phase=(0.0,), phase_noise=(rule,))
    sc_receipt(audit) = only(filter(r -> r.consumer === :turn_modulation, execution_receipts(audit))).values
    # One execute! of a one-particle beam under the given policy, the artifact
    # recording; returns the slot read back, the element entry, the receipt
    # and the particle's px.
    function sc_one_particle(spec, policy, path; turns, seed)
        set_global_rng!(seed=seed, method=:philox)
        beam = Beam(1, policy, Float64;
            beta=(0.8, 0.072, 90.9), alpha=(0.0, 0.0, 0.0), emit=(1.0e-40, 1.0e-40, 1.0e-40), cutoff=5.0, rng_id=1,
            charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=1.0e11,
            zeta=(0.0, 0.0, 0.0, 0.0), eta=(0.0, 0.0, 0.0, 0.0), R=(0.0, 0.0, 0.0, 0.0),
            initial_offset=(1.0e-4, 0.0, 0.0, 0.0, 1.0e-2, 0.0))
        task = TrackingTask((spec,); policy=policy,
                            artifact=RunArtifact(path; capacity=256, record_turn_modulation=true))
        audit = ExecutionAudit()
        with_execution_audit(audit) do
            execute!(task, beam; turns=turns)
        end
        el = only(only(turn_modulation_provenance(path)).elements)
        return (slot = only(el.slots), element = el, receipt = sc_receipt(audit),
                px = Float64(Array(coordinate_arrays(beam.rep)[2])[1]), task = task)
    end

    # (a) Check 6: provenance. The receipt and the artifact carry the
    # canonical name and the digest of the offline table; the reader and the
    # TaskOutput route agree; the slot group's `name` attribute is the text.
    N6 = 256
    tab6 = spectral_turn_table(:flat, 1.0e-3, (1 / 16, 1 / 4); turns=N6, seed=7, rng_id=3)   # 49 bins
    @test tab6.name == "spectral(flat; sigma=0.001, band=0.0625..0.25, turns=256, seed=7, rng_id=3, slot=0, amplitudes=fixed)"
    p6 = tempname() * ".h5"
    set_global_rng!(seed=0x5eed, method=:philox)
    audit6 = ExecutionAudit()
    with_execution_audit(audit6) do
        execute!(TrackingTask((sc_crab(tab6),); artifact=RunArtifact(p6)),
                 Phase6DRep([1.0e-4], [0.0], [0.0], [0.0], [0.0], [0.0]); turns=8)
    end
    rcpt6 = sc_receipt(audit6)
    slot6 = only(only(rcpt6.elements).slots)
    @test slot6.slot == "phase_noise[1]" && slot6.kind === :table && slot6.rng_id == 0
    @test slot6.name == tab6.name && slot6.digest == tab6.digest && slot6.length == N6
    @test rcpt6.first_turn == 0 && rcpt6.turns == 8
    prov6 = turn_modulation_provenance(p6)
    pslot6 = only(only(only(prov6).elements).slots)
    @test pslot6.kind === :table && pslot6.name == tab6.name && pslot6.digest == tab6.digest && pslot6.length == N6
    @test occursin("slot=0", pslot6.name)                              # an offline table keeps its slot-0 name on the element
    @test pslot6.series === nothing                                   # not recorded: provenance only
    @test read(TaskOutput(p6), :turn_modulation) == prov6
    Octopus.HDF5.h5open(p6, "r") do f
        g = f["turn_modulation"]["1"]["1"]["phase_noise[1]"]
        @test read(Octopus.HDF5.attributes(g)["name"]) == tab6.name
        @test read(Octopus.HDF5.attributes(g)["kind"]) == "table"
    end

    # (b) Check 7: the producer and the consumer together, through the
    # recorder. An offline `:pink` table of N = 4096 over (1/256, 1/2) (2033
    # bins, the Nyquist bin included) on one phase slot; the recorded series IS
    # the table bit for bit and passes check 1; the particle was kicked; a run
    # one turn longer than the table is refused by the consumer's window check
    # naming the table (the factory's `turns` is covered by it, not by a check
    # of its own).
    N7 = 4096
    sigma7 = 1.0e-5
    tab7 = spectral_turn_table(:pink, sigma7, (1 / 256, 1 / 2); turns=N7, seed=11, rng_id=5)
    @test length(sc_bins(1 / 256, 1 / 2, N7)) == 2033
    p7 = tempname() * ".h5"
    r7 = sc_one_particle(sc_crab(tab7), CPUThreadsExecutionPolicy(), p7; turns=N7, seed=0x5eed)
    @test r7.slot.series isa Vector{Float64} && length(r7.slot.series) == N7
    @test all(r7.slot.series .=== tab7.offsets)
    @test r7.slot.kind === :table && r7.slot.name == tab7.name && r7.slot.digest == tab7.digest
    @test r7.element.first_turn == 0 && r7.element.turns == N7
    @test r7.receipt.first_turn == 0 && r7.receipt.turns == N7
    @test only(only(r7.receipt.elements).slots).digest == tab7.digest
    @test r7.px != 0.0
    sc_check1(r7.slot.series, sc_pink, 1 / 256, 1 / 2, N7, sigma7; label="cpu recorded :pink table")
    err_window = try
        execute!(TrackingTask((sc_crab(tab7),)), Phase6DRep([1.0e-4], [0.0], [0.0], [0.0], [0.0], [0.0]); turns=N7 + 1)
        nothing
    catch e
        e
    end
    @test err_window isa ArgumentError && occursin("never wraps", sprint(showerror, err_window)) &&
          occursin(tab7.name, sprint(showerror, err_window))
    if CUDA_TESTS_ACTIVE
        p7c = tempname() * ".h5"
        r7c = sc_one_particle(sc_crab(tab7), CUDAExecutionPolicy(), p7c; turns=N7, seed=0x5eed)
        @test all(r7c.slot.series .=== tab7.offsets)          # host-side draws: the CUDA run records the same table bit for bit
        @test r7c.slot.name == tab7.name && r7c.slot.digest == tab7.digest
        @test r7c.px != 0.0
        sc_check1(r7c.slot.series, sc_pink, 1 / 256, 1 / 2, N7, sigma7; label="cuda recorded :pink table")
        rm(p7c; force=true)
    else
        @test_skip "CUDA device not available -- the spectral table's CUDA recorder arm skipped"
    end

    # (c) `SpectralNoise` resolves at compile (owner, 2026-10-16). A compiled
    # line holds no `SpectralNoise` -- the slot holds the `TurnTable{T}` --
    # on the crab cavity, on the RF cavity, and through a task's runtime
    # entries; `compile_runtime` twice under one global seed gives equal
    # digests; another global seed gives another digest and the name says
    # which seed; two rules with `rng_id = 0` auto-assign distinct ids and
    # resolve to distinct tables; the digest equals the offline table's for
    # the same (seed, rng_id, slot). (The rng-id counter is not reset here: an
    # absolute reset let later auto-assigned ids collide with explicit ones
    # order-dependently, review F3 2026-10-16; every id assertion is relative.)
    rule_c = SpectralNoise(sigma7, (1 / 256, 1 / 2), :pink; rng_id=7, turns=N7)
    spec_c = sc_crab(rule_c)
    @test rule_c in Octopus._turn_rule_values(spec_c)                 # the spec keeps the rule
    set_global_rng!(seed=99, method=:philox)
    w1 = compile_runtime(spec_c)
    w2 = compile_runtime(spec_c)
    @test w1 isa TurnModulated && !any(p -> p[2] isa SpectralNoise, Octopus._slot_rules(w1.rule))
    slot_rule = first(Octopus._slot_rules(w1.rule))[2]
    @test slot_rule isa TurnTable{Float64} && length(slot_rule.offsets) == N7
    # the tie: phase_noise[1] is slot 1, so the table is the factory's at
    # `slot = 1` (review F1, 2026-10-16), not the offline slot-0 table of the
    # same (seed, rng_id)
    ref99 = spectral_turn_table(:pink, sigma7, (1 / 256, 1 / 2); turns=N7, seed=99, rng_id=7, slot=1)
    ref99_offline = spectral_turn_table(:pink, sigma7, (1 / 256, 1 / 2); turns=N7, seed=99, rng_id=7)
    @test slot_rule.digest == ref99.digest && slot_rule.offsets == ref99.offsets && slot_rule.name == ref99.name
    @test slot_rule.digest != ref99_offline.digest && occursin("slot=0", ref99_offline.name)
    @test occursin("seed=99", slot_rule.name) && occursin("rng_id=7", slot_rule.name) && occursin("slot=1", slot_rule.name)
    @test first(Octopus._slot_rules(w2.rule))[2].digest == slot_rule.digest
    set_global_rng!(seed=100, method=:philox)
    w3 = compile_runtime(spec_c)
    slot_rule3 = first(Octopus._slot_rules(w3.rule))[2]
    @test slot_rule3.digest != slot_rule.digest && occursin("seed=100", slot_rule3.name)
    @test slot_rule3.digest == spectral_turn_table(:pink, sigma7, (1 / 256, 1 / 2); turns=N7, seed=100, rng_id=7, slot=1).digest
    # the second tie, on a STRENGTH slot: the RF cavity's strength is slot 2,
    # under the seed in force (100)
    rf_c = ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=PMASS_EV,
                            strength_noise=SpectralNoise(1.0e-4, (1 / 64, 0.5), :flat; rng_id=8, turns=64))
    wrf = compile_runtime(rf_c)
    @test wrf isa TurnModulated && [typeof(p[2]).name.name for p in Octopus._slot_rules(wrf.rule)] == [:Nothing, :TurnTable]
    @test !any(p -> p[2] isa SpectralNoise, Octopus._slot_rules(wrf.rule))
    @test Octopus._turn_modulation_slots(wrf.rule)[1].kind === :table
    @test occursin("spectral(flat;", Octopus._turn_modulation_slots(wrf.rule)[1].name)
    rf_slot2 = Octopus._slot_rules(wrf.rule)[2][2]
    ref_rf = spectral_turn_table(:flat, 1.0e-4, (1 / 64, 0.5); turns=64, seed=100, rng_id=8, slot=2)
    @test rf_slot2.offsets == ref_rf.offsets && rf_slot2.digest == ref_rf.digest && rf_slot2.name == ref_rf.name
    @test occursin("seed=100, rng_id=8, slot=2, amplitudes=fixed", rf_slot2.name)
    @test rf_slot2.digest != spectral_turn_table(:flat, 1.0e-4, (1 / 64, 0.5); turns=64, seed=100, rng_id=8, slot=1).digest
    r0a = SpectralNoise(sigma7, (1 / 256, 1 / 2), :pink; turns=N7)
    r0b = SpectralNoise(sigma7, (1 / 256, 1 / 2), :pink; turns=N7)
    @test r0a.rng_id != r0b.rng_id
    ta = first(Octopus._slot_rules(compile_runtime(sc_crab(r0a)).rule))[2]
    tb = first(Octopus._slot_rules(compile_runtime(sc_crab(r0b)).rule))[2]
    @test ta.digest != tb.digest && occursin("rng_id=$(r0a.rng_id)", ta.name) && occursin("rng_id=$(r0b.rng_id)", tb.name)
    # the line's own element type: the mixed container's other slots are
    # untouched, and `rule_c` on phase_noise[2] resolves at slot 2 -- the
    # factory's slot-2 table under the seed in force (100), not the slot-1
    # table it gave on phase_noise[1]
    spec_mixed = ThinCrabCavitySpec{2}(394.0e6; strengthX=(2.0e-3, 1.0e-3), phase=(0.0, 0.0),
                                       phase_noise=(WhiteNoise(1.0e-2; rng_id=31), rule_c),
                                       strength_noise=(nothing, TurnTable(fill(1.0e-4, N7); name="flat_rel")))
    wm = compile_runtime(spec_mixed)
    kinds_m = [typeof(p[2]).name.name for p in Octopus._slot_rules(wm.rule)]
    @test kinds_m == [:WhiteNoise, :TurnTable, :Nothing, :TurnTable]
    @test first(Octopus._slot_rules(wm.rule))[2] === WhiteNoise(1.0e-2; rng_id=31) || Octopus._slot_rules(wm.rule)[1][2].rng_id == 31
    mixed_slot2 = Octopus._slot_rules(wm.rule)[2][2]
    @test mixed_slot2.digest == spectral_turn_table(:pink, sigma7, (1 / 256, 1 / 2); turns=N7, seed=100, rng_id=7, slot=2).digest
    @test mixed_slot2.digest != slot_rule3.digest && occursin("slot=2", mixed_slot2.name)

    # (d) The tie through a task: a one-particle run with the rule under
    # `set_global_rng!(seed = s)` records the series of
    # `spectral_turn_table(...; seed = s, rng_id = 7)` bit for bit, the
    # provenance reads kind `:table` with the canonical name, and the runtime
    # line holds no `SpectralNoise`; on CPU and, gated, on CUDA.
    for (backend, policy, active) in (("cpu", CPUThreadsExecutionPolicy(), true),
                                      ("cuda", CUDA_TESTS_ACTIVE ? CUDAExecutionPolicy() : nothing, CUDA_TESTS_ACTIVE))
        if !active
            @test_skip "CUDA device not available -- the SpectralNoise tie's CUDA arm skipped"
            continue
        end
        pt = tempname() * ".h5"
        rt = sc_one_particle(spec_c, policy, pt; turns=N7, seed=99)
        @testset let backend = backend
            @test rt.slot.kind === :table
            @test rt.slot.name == ref99.name && rt.slot.digest == ref99.digest
            @test occursin("rng_id=7, slot=1, amplitudes=fixed", rt.slot.name)   # the provenance carries the slot
            @test all(rt.slot.series .=== ref99.offsets)
            @test rt.px != 0.0
            @test only(only(rt.receipt.elements).slots).name == ref99.name
            line_rt = Octopus._physics_line(Octopus._runtime_entries(rt.task))
            @test count(e -> e isa TurnModulated, line_rt) == 1
            @test !any(e -> e isa TurnModulated && any(q -> q[2] isa SpectralNoise, Octopus._slot_rules(e.rule)), line_rt)
        end
        sc_check1(rt.slot.series, sc_pink, 1 / 256, 1 / 2, N7, sigma7; label=backend * " recorded SpectralNoise")
        rm(pt; force=true)
    end
    # The documented difference from the live rules: the table takes the seed
    # in force when the line compiles (the first execute!), and a later
    # `set_global_rng!` does not move it until a recompile -- the second
    # window's receipt carries the same digest and the first seed's name, and
    # since 2026-10-16 (neighbour audit fix B, U3-2) that window warns that
    # the table stays as synthesised; the first window, under the seed it
    # compiled with, does not.
    task_s = TrackingTask((spec_c,))
    rep_s = Phase6DRep([1.0e-4], [0.0], [0.0], [0.0], [0.0], [0.0])
    set_global_rng!(seed=99, method=:philox)
    audit_1 = ExecutionAudit()
    with_execution_audit(audit_1) do
        @test_logs execute!(task_s, rep_s; turns=2)
    end
    set_global_rng!(seed=100, method=:philox)
    audit_2 = ExecutionAudit()
    with_execution_audit(audit_2) do
        @test_logs (:warn, r"stay as synthesised") match_mode = :any execute!(task_s, rep_s; turns=2)
    end
    d1 = only(only(sc_receipt(audit_1).elements).slots)
    d2 = only(only(sc_receipt(audit_2).elements).slots)
    @test d1.digest == ref99.digest && d2.digest == d1.digest && d2.name == d1.name && occursin("seed=99", d2.name)
    @test sc_receipt(audit_2).first_turn == 2

    # (e) Two `SpectralNoise` rules with one explicit rng_id on two cavities
    # resolve to identical tables under one seed: the shared-stream warning
    # fires at task construction (the live rules' registry semantics);
    # distinct ids are silent; the equal-digest warning covers the offline
    # tables of (a) and (b) built with one (seed, rng_id).
    @test_logs (:warn, r"share an rng_id") match_mode = :any TrackingTask(
        (sc_crab(SpectralNoise(sigma7, (1 / 64, 0.5), :flat; rng_id=41, turns=64)), DriftSpec(L=1.0),
         sc_crab(SpectralNoise(sigma7, (1 / 64, 0.5), :flat; rng_id=41, turns=64))))
    sc_fresh = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)   # above the counter, every literal id and every other test's claim (fix groups C and F, 2026-10-16)
    @test_logs TrackingTask(
        (sc_crab(SpectralNoise(sigma7, (1 / 64, 0.5), :flat; rng_id=sc_fresh, turns=64)), DriftSpec(L=1.0),
         sc_crab(SpectralNoise(sigma7, (1 / 64, 0.5), :flat; rng_id=sc_fresh + 1, turns=64))))
    same_tab = spectral_turn_table(:flat, sigma7, (1 / 64, 0.5); turns=64, seed=5, rng_id=44)
    @test_logs (:warn, r"same digest") match_mode = :any TrackingTask((sc_crab(same_tab), DriftSpec(L=1.0), sc_crab(same_tab)))

    # (f) Review F1 (2026-10-16), the regression: one explicit rng_id on two
    # slots of ONE element resolves to two INDEPENDENT tables, as the live
    # rules promise ("one rng_id on every entry of one cavity still gives
    # independent draws per entry"), because the resolution keys the table on
    # its slot. Before the fix the synthesis keyed on (seed, rng_id, bin)
    # alone and the two slots were one table -- digests equal, correlation
    # 1.0 -- with no warning, the task constructor being rightly silent for
    # one id within one cavity (red on the pre-fix tree, the reviewer's P1
    # and P1b). Two phase slots of a crab cavity, a phase and a strength slot
    # of a one-harmonic crab cavity (slots 1 and N + 1 = 2) and the RF
    # cavity's two slots; the correlation bound is the producer testset's,
    # 4/sqrt(2 K_eff) for fixed amplitudes (0.147 here, K_eff = 372.6).
    N_f1 = 4096
    ks_f1 = sc_bins(1 / 256, 1 / 2, N_f1)
    w_f1 = [((iseven(N_f1) && k == N_f1 ÷ 2) ? 1.0 : 2.0) * sc_pink(k / N_f1) for k in ks_f1]
    bound_f1 = 4 / sqrt(2 * sum(w_f1)^2 / sum(abs2, w_f1))
    sc_corr(a, b) = (ma = sum(a) / length(a); mb = sum(b) / length(b);
                     sum((a .- ma) .* (b .- mb)) / sqrt(sum(abs2, a .- ma) * sum(abs2, b .- mb)))
    set_global_rng!(seed=2026, method=:philox)
    spec_f1 = ThinCrabCavitySpec{2}(394.0e6; strengthX=(2.0e-3, 1.0e-3), phase=(0.0, 0.0),
                                    phase_noise=(SpectralNoise(sigma7, (1 / 256, 1 / 2), :pink; rng_id=501, turns=N_f1),
                                                 SpectralNoise(sigma7, (1 / 256, 1 / 2), :pink; rng_id=501, turns=N_f1)))
    @test_logs TrackingTask((spec_f1,))                                # one id within one cavity: no shared stream
    spec_f1b = ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), phase=(0.0,),
                                     phase_noise=(SpectralNoise(1.0e-4, (1 / 256, 1 / 2), :pink; rng_id=502, turns=N_f1),),
                                     strength_noise=(SpectralNoise(1.0e-4, (1 / 256, 1 / 2), :pink; rng_id=502, turns=N_f1),))
    rf_f1 = ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=PMASS_EV,
                             phase_noise=SpectralNoise(sigma7, (1 / 256, 1 / 2), :pink; rng_id=503, turns=N_f1),
                             strength_noise=SpectralNoise(1.0e-4, (1 / 256, 1 / 2), :pink; rng_id=503, turns=N_f1))
    for (label, spec_pair) in (("crab phase_noise[1] vs phase_noise[2], one id", spec_f1),
                               ("crab phase_noise[1] vs strength_noise[1], one id", spec_f1b),
                               ("rf phase_noise vs strength_noise, one id", rf_f1))
        slots_pair = Octopus._slot_rules(compile_runtime(spec_pair).rule)
        t1, t2 = slots_pair[1][2], slots_pair[2][2]
        @testset let case = label, corr = sc_corr(t1.offsets, t2.offsets), bound = bound_f1
            @test t1 isa TurnTable && t2 isa TurnTable
            @test t1.digest != t2.digest
            @test abs(corr) <= bound
            @test occursin("slot=1,", t1.name) && occursin("slot=2,", t2.name)
        end
    end
    set_global_rng!(seed=0x5eed, method=:philox)
    foreach(x -> rm(x; force=true), (p6, p7))
end
@testset "A turn-modulation provenance entry carries the rule's sigma and octaves" begin
    # Fix batch 3 (2026-10-21), unit G: comprehensive audit F-66 (U15-1). The
    # slot entry recorded `slot, kind, rng_id, digest, name, length`: a table
    # is identified by its digest and name, but a live rule's free parameters
    # -- `sigma` (white and pink) and `octaves` (pink) -- were not read, so two
    # runs differing in a rule's rms were byte-identical in their receipts and
    # in `/turn_modulation` (probe3: white sigma 1e-5 vs 2e-5 "equal = true",
    # pink 8 vs 16 octaves "equal = true"). The entry, the artifact's slot
    # attributes and the reader carry both now (0.0 and 0 where the kind has
    # none: a table's scale lives in its digest), and a file written before
    # the attributes existed reads back with those defaults.
    id = Octopus._unheld_rng_id(next_rng_id!() + 3_000_000)
    mk(rule) = compile_runtime(ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), phase_noise=(rule,)))
    slots(rule) = Octopus._turn_modulation_slots(mk(rule).rule)
    e1, e2 = slots(WhiteNoise(1.0e-5; rng_id=id)), slots(WhiteNoise(2.0e-5; rng_id=id))
    @test propertynames(e1[1]) == (:slot, :kind, :rng_id, :digest, :name, :length, :sigma, :octaves)
    @test e1 != e2 && e1[1].sigma == 1.0e-5 && e2[1].sigma == 2.0e-5           # was e1 == e2
    @test e1[1].octaves == 0 && e1[1].kind === :white && e1[1].rng_id == id
    e3, e4 = slots(PinkNoise(1.0e-5; rng_id=id, octaves=8)), slots(PinkNoise(1.0e-5; rng_id=id, octaves=16))
    @test e3 != e4 && e3[1].octaves == 8 && e4[1].octaves == 16 && e3[1].sigma == 1.0e-5   # was e3 == e4
    table = TurnTable(collect(0.01:0.01:0.10); name="amp")
    et = slots(table)
    @test et[1].kind === :table && et[1].sigma == 0.0 && et[1].octaves == 0 && et[1].digest == table.digest
    @test slots(WhiteNoise(1.0f-5; rng_id=id))[1].sigma === Float64(1.0f-5)     # recorded as Float64 whatever T
    # the receipt, the artifact's attributes and the reader
    mktempdir() do dir
        p = joinpath(dir, "prov.h5")
        zrep() = Phase6DRep([0.0], [0.0], [0.0], [0.0], [0.0], [0.0])
        cav = ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), phase_noise=(PinkNoise(3.0e-5; rng_id=id, octaves=12),))
        audit = with_execution_audit() do
            execute!(TrackingTask((DriftSpec(L=0.5), cav); artifact=RunArtifact(p)), zrep(); turns=2)
        end
        rc = only(r for r in execution_receipts(audit) if r.consumer === :turn_modulation).values
        s = rc.elements[1].slots[1]
        @test s.kind === :pink && s.sigma == 3.0e-5 && s.octaves == 12
        prov = turn_modulation_provenance(p)
        ps = prov[1].elements[1].slots[1]
        @test ps.sigma == 3.0e-5 && ps.octaves == 12                               # was absent
        @test propertynames(ps) == (:slot, :kind, :rng_id, :digest, :name, :length, :sigma, :octaves, :nominal, :series)
        HDF5 = Octopus.HDF5
        HDF5.h5open(p, "r") do f
            a = HDF5.attributes(f["turn_modulation/1/1/phase_noise[1]"])
            @test read(a["sigma"]) == 3.0e-5 && read(a["octaves"]) == 12
        end
        # a file from before the attributes existed: deleted here, read with
        # the defaults, no refusal (the nominals' posture)
        HDF5.h5open(p, "r+") do f
            g = f["turn_modulation/1/1/phase_noise[1]"]
            HDF5.delete_attribute(g, "sigma")
            HDF5.delete_attribute(g, "octaves")
        end
        old = turn_modulation_provenance(p)[1].elements[1].slots[1]
        @test old.sigma == 0.0 && old.octaves == 0 && old.kind === :pink
    end
end
@testset "Turn modulation: white and pink spectra" begin
    # 2026-10-12, turn-by-turn modulation stage 2, test 9 of
    # docs/design/turn_modulation.md section 8: the reduced-size twin of
    # validation/turn_modulation_spectra.jl (16384 turns against the script's
    # 65536; the same rules, seed, bands and estimator, the script's slope
    # tolerances and this size's own pink rms bound, stated at the test;
    # measured there white +0.957, pink -0.039, pink rms 0.8799 at this size
    # under the rule component band of 2026-10-12), plus the
    # pink rule's guardrails, its keying by the documented formula, its
    # component band beside a white rule sharing the rng_id on one cavity,
    # chunking invariance through execute!, zero allocation in realize, the
    # provenance slot, the strength_noise placement and the duplicate-stream
    # warning. Every sequence goes through the PUBLIC path a run tracks:
    # compile_runtime on a ThinCrabCavitySpec{1} and realize per absolute turn.
    sp_turns = 16384
    sp_seed = UInt64(42)
    sp_ctx(turn) = TrackingContext(turn=turn, seed=sp_seed, rng_method=:philox)
    sp_cavity(; kw...) = ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), phase=(0.0,), kw...)
    sp_compiled(rule) = compile_runtime(sp_cavity(phase_noise=(rule,)))
    sp_offset(w, turn) = Octopus._realize(w.rule, w.base, sp_ctx(turn))[1].phase[1] - w.base.phase[1]
    sp_sequence(rule) = (w = sp_compiled(rule); [sp_offset(w, t) for t in 0:sp_turns-1])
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

    # (c) Guardrails: the octave range, a negative or non-finite sigma; the
    # bounds themselves construct; zero is a quiet rule; Float32 is kept.
    @test_throws ArgumentError PinkNoise(1.0; octaves=0)
    @test_throws ArgumentError PinkNoise(1.0; octaves=63)
    @test_throws ArgumentError PinkNoise(-1.0)
    @test_throws ArgumentError PinkNoise(NaN)
    @test_throws ArgumentError PinkNoise(Inf; octaves=4)
    @test PinkNoise(1.0; octaves=1).octaves == 1 && PinkNoise(1.0; octaves=62).octaves == 62
    # rng_id 0, the default, assigns a FRESH stream (the claim semantics are
    # pinned in "Turn modulation: rules, wrapper and the pure hook").
    @test PinkNoise(1.0).octaves == 16 && PinkNoise(1.0).rng_id > 0
    @test PinkNoise(1.0f0; rng_id=3) isa PinkNoise{Float32}
    @test sp_offset(sp_compiled(PinkNoise(0.0; rng_id=7)), 12) == 0.0
    err = try
        PinkNoise(1.0; octaves=70)
    catch e
        e
    end
    @test err isa ArgumentError && occursin("PinkNoise", err.msg) && occursin("octaves", err.msg)
    err2 = try
        ThinCrabCavitySpec{1}(394.0e6; phase_noise=(1.0,))
    catch e
        e
    end
    @test err2 isa ArgumentError && occursin("PinkNoise", err2.msg)
    @test occursin("PinkNoise", construction_help(ThinCrabCavitySpec))

    # (d) A white and a pink rule on two slots of ONE cavity sharing the
    # rng_id draw from disjoint component bands (white: _RULE_COMPONENT_BASE +
    # slot; pink: _RULE_COMPONENT_BASE + slot + _PINK_COMPONENT_STRIDE (k + 1)),
    # so the two offsets differ on turn 0, and the pink one is the formula on
    # slot 2.
    mixed = compile_runtime(ThinCrabCavitySpec{2}(394.0e6; strengthX=(2.0e-3, 1.0e-3), phase=(0.0, 0.0),
                                                  phase_noise=(WhiteNoise(1.0; rng_id=7), PinkNoise(1.0; rng_id=7))))
    @test mixed isa TurnModulated
    realised0 = Octopus._realize(mixed.rule, mixed.base, sp_ctx(0))[1]
    @test realised0.phase[1] != realised0.phase[2]
    @test realised0.phase[1] == Octopus.octopus_normal(sp_seed, Octopus.RNG_PHILOX, 0, UInt64(7), 0,
                                                       Octopus._RULE_COMPONENT_BASE + 1, Float64)
    @test realised0.phase[2] == sp_formula(0, 2)

    # (e) Chunking invariance through execute!: one call of six turns equals
    # six calls of one turn bitwise on a small beam, and the noise acted.
    n = 50
    sp_zrep() = Phase6DRep(collect(range(-1.0e-3, 1.0e-3; length=n)), zeros(n),
                           collect(range(0.5e-3, -0.5e-3; length=n)), zeros(n), zeros(n), zeros(n))
    sp_same(a, b) = all(all(getfield(a, f) .=== getfield(b, f)) for f in (:x, :px, :y, :py, :z, :pz))
    pink_spec = sp_cavity(phase_noise=(PinkNoise(1.0e-2; rng_id=7),))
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

    # (f) realize with a pink rule is type-preserving and allocates nothing,
    # the hook's contract (the K-draw loop is a scalar accumulation).
    wp = sp_compiled(pink)
    alloc_realize(w, ctx) = least_allocated(() -> Octopus._realize(w.rule, w.base, ctx))
    alloc_realize(wp, sp_ctx(5))
    @test alloc_realize(wp, sp_ctx(6)) == 0
    @test typeof(Octopus._realize(wp.rule, wp.base, sp_ctx(7))[1]) === typeof(wp.base)
    @test Octopus._realize(wp.rule, wp.base, sp_ctx(7))[2] === wp.rule

    # (g) The provenance slot: kind :pink with the rng_id, zeros elsewhere
    # (octaves is a spec parameter, not provenance), through the compiled
    # wrapper's walk as execute! records it.
    prov = Octopus._turn_modulation_provenance!(Any[], (wp,))
    @test length(prov) == 1 && prov[1].element == "ThinCrabCavity"
    slots = prov[1].slots
    @test length(slots) == 1
    @test slots[1].slot == "phase_noise[1]" && slots[1].kind === :pink && slots[1].rng_id == 7
    @test slots[1].digest == 0 && slots[1].name == "" && slots[1].length == 0
    @test propertynames(slots[1]) == (:slot, :kind, :rng_id, :digest, :name, :length, :sigma, :octaves)

    # (h) strength_noise accepts a pink rule: one realised relative factor d
    # (slot N + 1 = 2, the formula with rng_id 9) scales both planes of its
    # harmonic as S (1 + d) bitwise (2026-10-15) and leaves the phase alone; the
    # vertical nominal is 0 here and stays EXACTLY 0.0.
    ws = compile_runtime(sp_cavity(strength_noise=(PinkNoise(1.0e-3; rng_id=9),)))
    @test ws isa TurnModulated
    rs = Octopus._realize(ws.rule, ws.base, sp_ctx(3))[1]
    off_s = sp_formula(3, 2; sigma=1.0e-3, rng_id=9)
    @test off_s != 0 && rs.strengthX[1] == ws.base.strengthX[1] * (1 + off_s)
    @test rs.strengthY[1] === 0.0 && rs.phase[1] == ws.base.phase[1]
    @test rs.strengthX[1] != ws.base.strengthX[1] + off_s   # the superseded additive pin
    @test Octopus._turn_modulation_slots(ws.rule)[1].slot == "strength_noise[1]"

    # (i) Two cavities sharing a pink rng_id warn like two white ones; a pink
    # and a white rule on one cavity with one id do not (distinct slots).
    @test_logs (:warn, r"share an rng_id") match_mode = :any TrackingTask(
        (sp_cavity(phase_noise=(PinkNoise(1.0e-2; rng_id=11),)), DriftSpec(L=1.0),
         sp_cavity(phase_noise=(PinkNoise(1.0e-2; rng_id=11),))))
    @test_logs TrackingTask((ThinCrabCavitySpec{2}(394.0e6; strengthX=(2.0e-3, 1.0e-3), phase=(0.0, 0.0),
                                                  phase_noise=(WhiteNoise(1.0e-2; rng_id=11), PinkNoise(1.0e-2; rng_id=11))),))
end
@testset "Turn modulation: the RF cavity by the same wrap" begin
    # 2026-10-13, turn-by-turn modulation stage 3 (docs/design/turn_modulation.md,
    # section 9 item 3): the thin RF cavity's phase and strength by the SAME
    # `TurnModulated` wrap, which is what proves the wrapper element-agnostic
    # before any generalisation of the rule set. The RF cavity's parameters are
    # SCALARS -- `phase_noise` is slot 1, `strength_noise` slot 2, no tuple --
    # and its survey channel (`ds_turn`; a harmon cavity's `k`) is bound by the
    # task on the wrapper's NOMINAL cavity and carried into every realised one.
    # The pins are measured values at seed 42 / rng_id 21 / sigma 1e-2 (the
    # stage 3 record prints the fixture).
    set_global_rng!(seed=42, method=:philox)
    rf(; kw...) = ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=PMASS_EV, kw...)
    noisy(; kw...) = rf(; phase_noise=WhiteNoise(1.0e-2; rng_id=21), kw...)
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
    modulation_receipts(audit) = filter(r -> r.consumer === :turn_modulation, execution_receipts(audit))

    # (a) What compiles. A rule-free spec is the bare cavity (`nothing` IS the
    # inactive value); one white rule wraps it, isbits, `inner === base`; a
    # table makes the wrapper non-isbits; a tuple or vector is refused by name
    # (the parameters are scalars) with the derived catalogue in the message; a
    # non-rule is refused; a Float32 table on a Float64 cavity is refused rather
    # than promoted; a pink rule is accepted on the strength; a raw spec that
    # bypassed the constructor is checked at compile; the harmon keyword form
    # inherits the rule keywords.
    bare = compile_runtime(rf())
    @test bare isa Octopus.ThinRFCavity
    @test compile_runtime(rf(phase_noise=nothing, strength_noise=nothing)) === bare
    w = compile_runtime(noisy())
    @test w isa TurnModulated{<:Octopus.ThinRFCavity}
    @test w.inner === w.base && w.base === bare
    @test isbits(w)
    @test w.rule isa Octopus.RFCavityNoise
    @test w.rule.phase isa WhiteNoise && w.rule.strength === nothing
    w_table = compile_runtime(rf(strength_noise=TurnTable([1.0e-7, 2.0e-7, 3.0e-7]; name="amp")))
    @test w_table isa TurnModulated && !isbits(w_table) && isbits(w_table.base)
    err_tuple = try
        rf(phase_noise=(WhiteNoise(1.0; rng_id=21),))
        nothing
    catch e
        e
    end
    @test err_tuple isa ArgumentError
    @test occursin("scalar", sprint(showerror, err_tuple))
    @test occursin(Octopus._turn_rule_names(), sprint(showerror, err_tuple))
    @test_throws ArgumentError rf(strength_noise=[WhiteNoise(1.0; rng_id=21)])
    @test_throws ArgumentError rf(phase_noise=1.0e-2)
    err32 = try
        compile_runtime(rf(phase_noise=TurnTable(Float32[0.1])))
        nothing
    catch e
        e
    end
    @test err32 isa ArgumentError && occursin("Float32", sprint(showerror, err32))
    @test compile_runtime(rf(strength_noise=PinkNoise(1.0e-7; rng_id=22))) isa TurnModulated
    raw(; kw...) = ElementSpec{:thin_rf_cavity}(; frequency=400.8e6, strength=bare.strength,
                                                gamma0=bare.gamma0, kw...)
    @test compile_runtime(raw()) === bare
    @test_throws ArgumentError compile_runtime(raw(phase_noise=(WhiteNoise(1.0; rng_id=21),)))
    @test_throws ArgumentError compile_runtime(raw(strength_noise=0.5))
    @test compile_runtime(raw(phase_noise=WhiteNoise(1.0e-2; rng_id=21))) isa TurnModulated
    hspec = ThinRFCavitySpec(harmon=360; voltage=12.0e6, e0=275.0e9, mc2=PMASS_EV,
                             phase_noise=WhiteNoise(1.0e-2; rng_id=23))
    @test getparam(hspec, :phase_noise, nothing) isa WhiteNoise
    @test getparam(hspec, :strength_noise, 1) === nothing
    @test !hasparam(hspec, :frequency) && hasparam(hspec, :harmon)

    # (b) `realize`: the slot-1 draw times sigma lands on `phase` as
    # `nominal + offset`, the slot-2 draw d on `strength` as `nominal * (1 + d)`,
    # V (1 + d) for the voltage (relative, 2026-10-15; the representable pins);
    # every other field -- `method`, `k`, `L`, `beta0`, `gamma0`, the survey
    # `ds_turn` -- is carried bit for bit; the type is preserved and the call
    # allocates nothing. The measured fixture: the realised phase on turns 0..3.
    both = compile_runtime(rf(phase_noise=WhiteNoise(1.0e-2; rng_id=21),
                              strength_noise=WhiteNoise(1.0e-7; rng_id=21)))
    for turn in 0:3
        cav, rules = Octopus._realize(both.rule, both.base, TrackingContext(turn=turn, seed=42))
        @test typeof(cav) === typeof(both.base) && typeof(rules) === typeof(both.rule)
        @test cav.phase == both.base.phase + 1.0e-2 * draw(turn, 1)
        @test cav.strength == both.base.strength * (1 + 1.0e-7 * draw(turn, 2))   # V (1 + d)
        @test cav.strength != both.base.strength + 1.0e-7 * draw(turn, 2)         # the superseded additive pin
        @test cav.phase != both.base.phase + 1.0e-2 * draw(turn, 2)   # slot 2 is the strength's
        @test cav.method === both.base.method && cav.k === both.base.k && cav.L === both.base.L
        @test cav.beta0 === both.base.beta0 && cav.gamma0 === both.base.gamma0
        @test cav.ds_turn === both.base.ds_turn && isnan(cav.ds_turn)   # bare: no survey
    end
    offsets = [Octopus._realize(w.rule, w.base, TrackingContext(turn=t, seed=42))[1].phase for t in 0:3]
    @test isapprox(offsets, [-1.431204e-2, 1.905802e-2, 1.415707e-2, -1.372681e-2]; atol=5.0e-7)
    # A strength table holds RELATIVE factors: zeros leave the strength bitwise
    # unchanged (V * (1 + 0.0) is V), 0.5 scales it by exactly 1.5 (V * 1.5 is
    # the pin).
    wz = compile_runtime(rf(strength_noise=TurnTable([0.0, 0.0]; name="zero")))
    for turn in 0:1
        @test Octopus._realize(wz.rule, wz.base, TrackingContext(turn=turn, seed=42))[1].strength === wz.base.strength
    end
    whalf = compile_runtime(rf(strength_noise=TurnTable([0.5]; name="half")))
    @test Octopus._realize(whalf.rule, whalf.base, TrackingContext(turn=0, seed=42))[1].strength == whalf.base.strength * 1.5
    ctx1 = TrackingContext(turn=1, seed=42)
    alloc_realize(rule, base, ctx) = least_allocated(() -> Octopus._realize(rule, base, ctx))
    alloc_realize(both.rule, both.base, ctx1)
    @test alloc_realize(both.rule, both.base, ctx1) == 0

    # (c) The nominal path (design D5): a contextless `track!` never updates, so
    # the wrapped cavity tracks the NOMINAL one bit for bit on particles with
    # nonzero z, while `update` yields a wrapper of the same type whose inner
    # cavity carries the turn's phase and tracks differently.
    rep_w, rep_b = mkrep(), mkrep()
    track!(rep_w, (w,), 3)
    track!(rep_b, (w.base,), 3)
    @test same(rep_w, rep_b)
    u = Octopus._update(w, ctx1)
    @test typeof(u) === typeof(w) && u.base === w.base && u.inner !== w.base
    @test u.inner.phase == 1.0e-2 * draw(1, 1)
    rep_u, rep_b1 = mkrep(), mkrep()
    track!(rep_u, (u,), 1)
    track!(rep_b1, (w.base,), 1)
    @test !same(rep_u, rep_b1)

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
            ctx_t = TrackingContext(turn=t, seed=seed)
            track!(rep_hand, (drift_rt, Octopus._realize(wt.rule, wt.base, ctx_t)[1]), 1)
            track!(rep_hand_bare, (drift_rt, Octopus._realize(w.rule, w.base, ctx_t)[1]), 1)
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
    for (rule_kind, kw) in (("white", (phase_noise=WhiteNoise(1.0e-2; rng_id=21),)),
                            ("table", (strength_noise=TurnTable(collect(1.0e-7:1.0e-7:8.0e-7); name="volt"),)))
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
    hu = Octopus._update(hw, TrackingContext(turn=2, seed=42))
    @test typeof(hu) === typeof(hw)
    @test hu.inner.k === hw.base.k && hu.inner.ds_turn === hw.base.ds_turn
    @test hu.inner.phase == 1.0e-2 * draw(2, 1, 23)
    execute!(htask, hrep; turns=2)
    @test any(!=(0.0), hrep.pz)
    hb = compile_runtime(hspec)
    @test hb isa TurnModulated && isnan(hb.base.k) && isnan(hb.base.ds_turn)
    hb_up = Octopus._update(hb, TrackingContext(turn=0, seed=42))
    @test isnan(hb_up.inner.k) && hb_up.inner.phase != 0.0
    # `_survey_rebind` of a wrapper walks the NOMINAL cavity once and starts
    # the rebound wrapper over from it (`inner === base`), whatever `inner` it
    # was handed: on an UPDATED wrapper (`inner !== base`, unreachable through
    # a task, which binds freshly compiled entries) the cavity counter advances
    # ONCE and the realised cavity is dropped -- the next `update` realises it
    # from `base` again. The old else branch walked `inner` as a second cavity:
    # counter advanced twice, `inner` bound to the NEXT cavity's `ds`
    # (2026-10-13 neighbour audit, U2-1).
    let id = Ref(0), acc = Ref(0)
        @test hb_up.inner !== hb_up.base
        rb = Octopus._survey_rebind(hb_up, [1.0, 2.0], [0.5, 1.0], Any[hspec, hspec], 100.0, id, acc)
        @test id[] == 1
        @test rb isa TurnModulated && rb.inner === rb.base && rb.rule === hb_up.rule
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

    # (g) The duplicate-stream warning across KINDS: a crab cavity and an RF
    # cavity sharing an rng_id warn at task construction (the generic collector
    # reads both kinds' `_turn_rule_values`); distinct ids are silent, as is one
    # id on both slots of ONE RF cavity (distinct slots); a table has no stream.
    crab_id(id) = ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), phase=(0.0,),
                                        phase_noise=(WhiteNoise(1.0e-2; rng_id=id),))
    @test_logs (:warn, r"share an rng_id") match_mode = :any TrackingTask(
        (crab_id(25), DriftSpec(L=1.0), rf(phase_noise=WhiteNoise(1.0e-2; rng_id=25))))
    # The distinct ids sit above the registry's counter and every literal id
    # of the suite: the registry warns once when a class first claims an id
    # an auto-assigned consumer or another class holds (fix group C,
    # 2026-10-16), which a small literal in a strict silence pin would be.
    rf_fresh = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)
    @test_logs TrackingTask((crab_id(25), DriftSpec(L=1.0), rf(phase_noise=WhiteNoise(1.0e-2; rng_id=rf_fresh))))
    @test_logs TrackingTask((rf(phase_noise=WhiteNoise(1.0e-2; rng_id=rf_fresh + 1),
                                strength_noise=PinkNoise(1.0e-7; rng_id=rf_fresh + 1)),))
    @test Octopus._collect_turn_modulation_ids!(UInt64[], rf(phase_noise=WhiteNoise(1.0e-2; rng_id=rf_fresh + 1),
                                                            strength_noise=PinkNoise(1.0e-7; rng_id=rf_fresh + 1))) == UInt64[rf_fresh + 1]
    @test Octopus._collect_turn_modulation_ids!(UInt64[], rf(strength_noise=TurnTable([1.0e-7]))) == UInt64[]
    @test Octopus._collect_turn_modulation_ids!(UInt64[], rf()) == UInt64[]
    @test Octopus._collect_turn_modulation_ids!(UInt64[], (crab_id(25), DriftSpec(L=1.0),
                                                           rf(phase_noise=WhiteNoise(1.0e-2; rng_id=25)))) == UInt64[25, 25]

    # (h) The provenance receipt: the element is "ThinRFCavity", beam 1, the
    # slot labels are the bare parameter names (no harmonic index); a white
    # rule reports its stream, a table its digest, name and length; the window
    # is recorded; `_turn_modulation_slots` and `_slot_rules` have the pinned
    # shapes; the window refusal names the slot "ThinRFCavity strength_noise"
    # and the table.
    audit_w = ExecutionAudit()
    with_execution_audit(audit_w) do
        execute!(TrackingTask((DriftSpec(L=0.5), noisy())), zrep(); turns=2, start_turn=3)
    end
    rcpt = only(modulation_receipts(audit_w))
    @test length(rcpt.values.elements) == 1
    @test rcpt.values.elements[1].element == "ThinRFCavity"
    @test rcpt.values.elements[1].beam == 1
    @test length(rcpt.values.elements[1].slots) == 1
    slot_w = rcpt.values.elements[1].slots[1]
    @test propertynames(slot_w) == (:slot, :kind, :rng_id, :digest, :name, :length, :sigma, :octaves)
    @test slot_w.slot == "phase_noise" && slot_w.kind === :white && slot_w.rng_id == 21
    @test slot_w.digest == 0 && slot_w.name == "" && slot_w.length == 0
    @test rcpt.values.first_turn == 3 && rcpt.values.turns == 2
    table_h = TurnTable(collect(1.0e-7:1.0e-7:1.0e-6); name="volt")
    audit_t = ExecutionAudit()
    with_execution_audit(audit_t) do
        execute!(TrackingTask((rf(strength_noise=table_h),)), zrep(); turns=2)
    end
    slot_t = only(modulation_receipts(audit_t)).values.elements[1].slots[1]
    @test slot_t.slot == "strength_noise" && slot_t.kind === :table
    @test slot_t.length == 10 && slot_t.digest == table_h.digest && slot_t.name == "volt"
    @test slot_t.rng_id == 0
    both_slots = Octopus._turn_modulation_slots(compile_runtime(rf(phase_noise=WhiteNoise(1.0e-2; rng_id=21),
                                                                   strength_noise=table_h)).rule)
    @test [s.slot for s in both_slots] == ["phase_noise", "strength_noise"]
    @test [s.kind for s in both_slots] == [:white, :table]
    only_slot = only(Octopus._turn_modulation_slots(w.rule))
    @test only_slot.slot == "phase_noise" && only_slot.kind === :white && only_slot.rng_id == 21
    @test Octopus._slot_rules(w.rule) == (("phase_noise", w.rule.phase), ("strength_noise", nothing))
    err_win = try
        execute!(TrackingTask((rf(strength_noise=TurnTable([1.0e-7]; name="one")),)), zrep(); turns=2)
        nothing
    catch e
        e
    end
    @test err_win isa ArgumentError
    @test occursin("ThinRFCavity strength_noise", sprint(showerror, err_win))
    @test occursin("\"one\"", sprint(showerror, err_win)) && occursin("never wraps", sprint(showerror, err_win))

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
            realised_i = Octopus._realize(wi.rule, wi.base, TrackingContext(turn=t, seed=42))[1]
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

    # (j) The metadata: the validators pass, both `element_help` forms name the
    # parameters, the schema carries the unit, the `nothing` defaults and the
    # keyword, the exemption rows exist, and the accelerating cavity declares
    # none of it (single-pass). The effectiveness contract itself runs in its
    # own lane-gated testset (minutes), not here.
    @test validate_element_metadata().passed
    @test validate_configuration_metadata() === true
    for help in (sprint(io -> element_help(io, :thin_rf_cavity)),
                 sprint(io -> element_help(io, ThinRFCavitySpec)))
        @test occursin("phase_noise", help) && occursin("strength_noise", help)
    end
    schema_rf = parameter_schema(ElementSpec{:thin_rf_cavity})
    @test schema_rf.phase_noise.unit == "rad" && schema_rf.phase_noise.default === nothing
    @test schema_rf.strength_noise.default === nothing
    @test :turn_modulation in physics_keywords(ElementSpec{:thin_rf_cavity})
    @test haskey(Octopus.DEFAULT_INACTIVE_ELEMENT_PARAMS, (:thin_rf_cavity, :phase_noise))
    @test haskey(Octopus.DEFAULT_INACTIVE_ELEMENT_PARAMS, (:thin_rf_cavity, :strength_noise))
    @test !haskey(parameter_schema(ElementSpec{:thin_accelerating_cavity}), :phase_noise)
    @test !(:turn_modulation in physics_keywords(ElementSpec{:thin_accelerating_cavity}))
    # The effectiveness contract with the two new exemption rows: it passes, no
    # row is stale and every declared row applied (measured 24.6 s on the stage
    # 3 machine, 38 rows then; 26 since fix batch 2 retired twelve, F-107). It
    # runs here in the full lane and in an extracted
    # run; the fast lane leaves it to its lane-gated testset, loudly.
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
                                    phase_noise=(WhiteNoise(1.0e-3; rng_id=4108), nothing))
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
    err_table = try
        compile_runtime(ThinCrabCavitySpec{1,Float32}(394.0f6; strengthX=(2.0f-3,),
                                                       phase_noise=(TurnTable([0.01, 0.02]),)))
        nothing
    catch e
        e
    end
    @test occursin("phase_noise[1]: a Float64 turn table on a Float32 cavity", message(err_table))
    @test compile_runtime(ThinCrabCavitySpec{1,Float32}(394.0f6; strengthX=(2.0f-3,),
                                                         phase_noise=(TurnTable([0.01f0, 0.02f0]),))) isa TurnModulated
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
    @test compile_runtime(ThinRFCavitySpec(197.0f6; voltage=1.0f6, e0=275.0f9, mc2=Float32(PMASS_EV),
                                           strength_noise=TurnTable([0.01, 0.02]))) isa TurnModulated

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
    mod32 = ThinCrabCavitySpec{1,Float32}(394.0f6; strengthX=(2.0f-3,), strengthY=(1.0f-3,), phase=(0.1f0,),
                                          phase_noise=(PinkNoise(1.0e-2; rng_id=4109),),
                                          strength_noise=(WhiteNoise(1.0e-3; rng_id=4110),))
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
@testset "A turn table's refusal advice is followed: a BigFloat table digests over its Float64 values, and the Float64 and Float32 digests are unchanged (the rounding simplification batch, unit U2)" begin
    # The refusal "a Float64 turn table on a BigFloat cavity is refused rather than promoted; convert the table to
    # BigFloat" (rf_cavity.jl, crab_cavity.jl) could not be followed on 3962dce: `TurnTable(::Vector{BigFloat})` threw
    # at its digest (`reinterpret(UInt8, ...)` of a non-bits type), and a table built around it was refused by the
    # compile's re-digest (unit M's repro_turntable_bigfloat.jl). `_turn_table_digest`: a Float16/32/64 table digests
    # its own bytes (unchanged), any other float type its entries' Float64 values.
    O = Octopus
    message(err) = err isa Exception ? sprint(showerror, err) : repr(err)
    t64 = TurnTable([0.01, -0.02, 0.03]; name="u2-advice")
    t32 = TurnTable(Float32[0.01, -0.02, 0.03]; name="u2-advice32")
    # the Float64 and Float32 digests are the bytes' FNV-1a, as they were (no reader of a digest moves)
    @test t64.digest == O._fnv1a64(reinterpret(UInt8, [0.01, -0.02, 0.03]))
    @test t32.digest == O._fnv1a64(reinterpret(UInt8, Float32[0.01, -0.02, 0.03]))
    gamma0 = reference_gamma(51.1e6, 0.511e6)
    err = try
        compile_runtime(ThinRFCavitySpec{BigFloat}(197.0e6; strength=1.0e-4, gamma0=gamma0, phase_noise=t64)); nothing
    catch e
        e
    end
    @test occursin("a Float64 turn table on a BigFloat cavity is refused rather than promoted; convert the table to BigFloat",
                   message(err))
    setprecision(BigFloat, 256) do
        # the advice, followed: the table converted to BigFloat builds, digests as its Float64 values, compiles and tracks
        tB = TurnTable(BigFloat.(t64.offsets); name=t64.name)
        @test tB isa TurnTable{BigFloat} && tB.digest == t64.digest
        @test TurnTable(BigFloat.(t32.offsets); name="w").digest == O._fnv1a64(reinterpret(UInt8, Float64.(t32.offsets)))
        spec = ThinRFCavitySpec{BigFloat}(197.0e6; strength=1.0e-4, gamma0=gamma0, phase_noise=tB)
        @test compile_runtime(spec) isa TurnModulated
        rep = Phase6DRep((BigFloat.(a) for a in coordinate_arrays(O._contract_default_initial_rep(4, Float64)))...)
        execute!(TrackingTask((spec,); loss_report=false), rep; turns=3)
        @test eltype(rep.x) === BigFloat && all(isfinite, rep.pz)
        # the crab cavity's advice too
        crab = ThinCrabCavitySpec{1,BigFloat}(394.0e6; strengthX=(2.0e-3,), phase_noise=(TurnTable(BigFloat[0.01, 0.02]),))
        @test compile_runtime(crab) isa TurnModulated
        # an entry that is not a Float64 value is refused by name (its digest would name its rounding)
        @test occursin("is not a Float64 value", message(try
            TurnTable([big(1) / 3]); nothing
        catch e
            e
        end))
        # the compile's re-digest still catches an edited BigFloat table
        tE = TurnTable(BigFloat[0.5, 0.25]; name="edited")
        tE.offsets[1] = big(0.75)
        @test occursin("the offsets were changed after construction", message(try
            compile_runtime(ThinRFCavitySpec{BigFloat}(197.0e6; strength=1.0e-4, gamma0=gamma0, phase_noise=tE)); nothing
        catch e
            e
        end))
    end
end
@testset "Turn modulation at execute!: the global-seed drift warning for resolved spectral tables and the equal-digest check over the resolved line" begin
    # 2026-10-16 crab-cavity noise neighbour audit, fix B (findings U3-2 and
    # U1-6 / S3-2 / U3-3 / U7-2 / S5-3). A `SpectralNoise` resolves to a
    # `TurnTable` under the global seed in force when the line compiles and
    # the table then stays as synthesised, while `WhiteNoise` and `PinkNoise`
    # read the seed every turn: before the fix a `set_global_rng!` between two
    # windows left the receipt's canonical name as the only evidence. Now
    # every `execute!` of either task kind warns while the current seed
    # differs from the seed a resolved table carries (`TurnTable.resolved_seed`,
    # set by `_resolve_turn_rule` alone), naming the element, the slot, both
    # seeds and the remedy; the table is unchanged. And the constructor's two
    # sharing checks read the SPEC layer, where a `SpectralNoise` has no digest
    # yet, so a rule and its offline twin (`spectral_turn_table` of the same
    # seed, rng_id and slot) on two elements compiled to one table silently:
    # once per compilation the RESOLVED line is walked and equal digests on
    # two modulated elements warn by name, worded for two placements of one
    # spec or for two distinct elements, on both task kinds.
    drift_re = r"stay as synthesised"
    dup_re = r"slots of the compiled line hold turn-modulation tables of the same digest"
    placed_re = r"placements of one element spec hold turn-modulation tables of the same digest"
    band = (1 / 64, 1 / 4)
    sig = 1.0e-4
    crab(; phase_noise=(), strength_noise=()) =
        ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), phase=(0.0,),
                              phase_noise=phase_noise, strength_noise=strength_noise)
    disp = CrabDispersionSpec{Float64}(zeta1=0.1)
    mkp() = Phase6DRep([1.0e-4], [0.0], [3.0e-5], [0.0], [1.0e-2], [0.0])
    warns(f, re) = [l for l in Test.collect_test_logs(f)[1]
                    if l.level == Base.CoreLogging.Warn && occursin(re, string(l.message))]
    tm_receipt(audit) = only(filter(r -> r.consumer === :turn_modulation, execution_receipts(audit))).values
    first_table(task) = Octopus._slot_rules(Octopus._physics_line(Octopus._runtime_entries(task))[1].rule)[1][2]
    try
        # (a) TrackingTask: two windows under one seed are silent; after a seed
        # change every window warns, naming the element, the slot, the table's
        # seed and the global seed; the table is the object compiled under the
        # first seed (no recompile, same digest and name in the receipt); the
        # live slot is not named; the seed restored, the warning stops.
        set_global_rng!(seed=1001, method=:philox)
        sn = SpectralNoise(sig, band, :flat; rng_id=1101, turns=256)
        wn = WhiteNoise(sig; rng_id=1102)
        t = TrackingTask((crab(phase_noise=(sn,), strength_noise=(wn,)), disp))
        rep = mkp()
        @test isempty(warns(() -> execute!(t, rep; turns=2), drift_re))
        @test isempty(warns(() -> execute!(t, rep; turns=2), drift_re))
        tbl = first_table(t)
        @test tbl isa TurnTable{Float64} && occursin("seed=1001", tbl.name)
        @test hasfield(typeof(tbl), :resolved_seed) && tbl.resolved_seed == UInt64(1001)
        set_global_rng!(seed=2002, method=:philox)
        audit2 = ExecutionAudit()
        logs2 = Any[]
        with_execution_audit(audit2) do
            append!(logs2, warns(() -> execute!(t, rep; turns=2), drift_re))
        end
        @test length(logs2) == 1
        if length(logs2) == 1
            msg = string(logs2[1].message)
            sites = logs2[1].kwargs[:tables]
            @test occursin("seed is 2002", msg) && occursin("rebuild the task", msg)
            @test length(sites) == 1 && occursin("ThinCrabCavity phase_noise[1]", sites[1]) &&
                  occursin("seed 1001", sites[1])
            @test !any(s -> occursin("strength_noise", s), sites)
            @test logs2[1].kwargs[:global_seed] == UInt64(2002)
        end
        s2 = tm_receipt(audit2).elements[1].slots[1]
        @test s2.digest == tbl.digest && s2.name == tbl.name && occursin("seed=1001", s2.name)
        @test first_table(t) === tbl
        @test length(warns(() -> execute!(t, rep; turns=2), drift_re)) == 1
        set_global_rng!(seed=1001, method=:philox)
        @test isempty(warns(() -> execute!(t, rep; turns=2), drift_re))
        # (a2) The live rules are unaffected: a white-only line never warns and
        # its recorded second window follows the new seed.
        mktempdir() do dir
            set_global_rng!(seed=1001, method=:philox)
            pw = joinpath(dir, "white.h5")
            tw = TrackingTask((crab(phase_noise=(WhiteNoise(sig; rng_id=1104),)), disp);
                              artifact=RunArtifact(pw; append=true, record_turn_modulation=true))
            repw = mkp()
            execute!(tw, repw; turns=2)
            set_global_rng!(seed=2002, method=:philox)
            @test isempty(warns(() -> execute!(tw, repw; turns=2), drift_re))
            rule_w = first_table(tw)
            @test rule_w isa WhiteNoise
            replay(seed, turns) = Float64[Octopus._turn_offset(rule_w, TrackingContext(turn=tt, seed=UInt64(seed)), 1, Float64)[1]
                                          for tt in turns]
            prov = turn_modulation_provenance(pw)
            @test length(prov) == 2
            @test prov[1].elements[1].slots[1].series == replay(1001, 0:1)
            @test prov[2].elements[1].slots[1].series == replay(2002, 2:3)
        end
        # (b) StrongStrongTask: the same warning, the site naming the beam's
        # line; silent under one seed and again once the seed is restored.
        ip = StrongStrongCollision(:ip)
        mkb(rng_id, charge, mc2, E0) = Beam(64, CPUThreadsExecutionPolicy(), Float64;
            beta=(0.55, 0.056, 12.7), alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7),
            cutoff=5.0, rng_id=rng_id, charge=charge, mc2=mc2, E0=E0, npart=1.0e10)
        set_global_rng!(seed=1001, method=:philox)
        b1, b2 = mkb(1, -1.0, EMASS_EV, 10.0e9), mkb(2, 1.0, PMASS_EV, 275.0e9)
        cav_s2 = crab(phase_noise=(SpectralNoise(sig, band, :flat; rng_id=1105, turns=256),))
        cav_w2 = crab(phase_noise=(WhiteNoise(sig; rng_id=1106),))
        ss = StrongStrongTask((ip, cav_w2), (ip, DriftSpec(L=0.2), cav_s2))
        @test isempty(warns(() -> execute!(ss, b1, b2; turns=2), drift_re))
        set_global_rng!(seed=2002, method=:philox)
        audit_ss = ExecutionAudit()
        logs_ss = Any[]
        with_execution_audit(audit_ss) do
            append!(logs_ss, warns(() -> execute!(ss, b1, b2; turns=2), drift_re))
        end
        @test length(logs_ss) == 1
        if length(logs_ss) == 1
            sites = logs_ss[1].kwargs[:tables]
            @test length(sites) == 1 && occursin("beam 2's line", sites[1]) &&
                  occursin("ThinCrabCavity phase_noise[1]", sites[1]) && occursin("seed 1001", sites[1])
        end
        rc = tm_receipt(audit_ss)
        @test [e.beam for e in rc.elements] == [1, 2] && occursin("seed=1001", rc.elements[2].slots[1].name)
        set_global_rng!(seed=1001, method=:philox)
        @test isempty(warns(() -> execute!(ss, b1, b2; turns=2), drift_re))
        # (c) The equal-digest check over the resolved line: a `SpectralNoise`
        # and its offline twin on two elements construct silently (the spec
        # layer sees one id and one digest) and warn at the first `execute!`,
        # naming both sites, the digest and the remedy; the next `execute!`
        # of the same compiled line is silent (once per compilation).
        set_global_rng!(seed=1001, method=:philox)
        off = spectral_turn_table(:flat, sig, band; turns=256, seed=1001, rng_id=1107, slot=1)
        specA = crab(phase_noise=(SpectralNoise(sig, band, :flat; rng_id=1107, turns=256),))
        specB = crab(phase_noise=(off,))
        t3 = @test_logs TrackingTask((specA, disp, specB))
        rep3 = mkp()
        logs3 = warns(() -> execute!(t3, rep3; turns=2), dup_re)
        @test length(logs3) == 1
        if length(logs3) == 1
            msg = string(logs3[1].message)
            @test occursin("modulated element 1", msg) && occursin("modulated element 2", msg)
            @test occursin("ThinCrabCavity phase_noise[1]", msg) && occursin(repr(off.digest), msg)
            @test occursin("rng_id", msg) && occursin("slot", msg) && !occursin(placed_re, msg)
            @test logs3[1].kwargs[:digest] == off.digest
        end
        @test first_table(t3).digest == off.digest
        @test isempty(warns(() -> execute!(t3, rep3; turns=2), dup_re))
        # (d) Negative controls: the twin under another seed or another slot,
        # a second `SpectralNoise` with its own id, and one table on two slots
        # of ONE element (the deliberate common-mode choice of D4) are silent.
        off_seed = spectral_turn_table(:flat, sig, band; turns=256, seed=1002, rng_id=1107, slot=1)
        off_slot = spectral_turn_table(:flat, sig, band; turns=256, seed=1001, rng_id=1107, slot=2)
        for other in (off_seed, off_slot)
            t4 = TrackingTask((specA, disp, crab(phase_noise=(other,))))
            @test isempty(warns(() -> execute!(t4, mkp(); turns=2), dup_re))
        end
        t4b = TrackingTask((specA, disp, crab(phase_noise=(SpectralNoise(sig, band, :flat; rng_id=1108, turns=256),))))
        @test isempty(warns(() -> execute!(t4b, mkp(); turns=2), dup_re))
        t4c = TrackingTask((ThinCrabCavitySpec{2}(394.0e6; strengthX=(2.0e-3, 1.0e-3), phase=(0.0, 0.0),
                                                  phase_noise=(off, off)), disp))
        @test isempty(warns(() -> execute!(t4c, mkp(); turns=2), r"same digest"))
        # (e) One spec object placed twice is ONE cause: the constructor names
        # it as placements (fix group F, 2026-10-16: "2 placements of one
        # element spec share an rng_id" for the `SpectralNoise` spec, "... carry
        # turn-modulation tables of the same digest" for the table spec), and
        # the resolved check, reading the task's `reported_sharing`, stays
        # silent for it -- until then it named the pair again, worded as
        # placements, two warnings for one cause (fix B's open point). The
        # placement wording of the resolved check remains for a rule added
        # after construction (the fix-F testset pins it).
        t5 = @test_logs (:warn, r"placements of one element spec share an rng_id") match_mode = :any TrackingTask(
            (specA, disp, specA))
        @test isempty(warns(() -> execute!(t5, mkp(); turns=2), r"same digest"))
        t5b = @test_logs (:warn, r"placements of one element spec carry turn-modulation tables of the same digest") match_mode = :any TrackingTask(
            (specB, disp, specB))
        @test isempty(warns(() -> execute!(t5b, mkp(); turns=2), r"same digest"))
        # (f) Both lines of a StrongStrongTask are one resolved line for the
        # check: the rule in beam 1's line and its twin in beam 2's warn once,
        # naming both lines.
        set_global_rng!(seed=1001, method=:philox)
        ss2 = StrongStrongTask((ip, specA), (ip, DriftSpec(L=0.2), specB))
        logs6 = warns(() -> execute!(ss2, b1, b2; turns=1), dup_re)
        @test length(logs6) == 1
        if length(logs6) == 1
            msg = string(logs6[1].message)
            @test occursin("beam 1's line", msg) && occursin("beam 2's line", msg) && occursin(repr(off.digest), msg)
        end
        @test isempty(warns(() -> execute!(ss2, b1, b2; turns=1), dup_re))
    finally
        set_global_rng!(seed=0x5eed, method=:philox)
    end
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
    tbl5 = TurnTable([0.001, 0.002, 0.003, 0.004, 0.005]; name="five")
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
                # `:tracking_turn_timing` nor the `:turn_modulation` receipt -- the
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
                execute!(TrackingTask((crab(phase_noise=(tbl5,)), sb, disp); artifact=RunArtifact(p_lab; append=true)),
                         mkp(); turns=2)
                refused = (("hidden strong beam",
                            TrackingTask((crab(phase_noise=(tbl5,)), sb_hidden, disp);
                                         artifact=RunArtifact(joinpath(dir, "hidden.h5"); record_turn_modulation=true)),
                            r"hidden behind a wrapper"),
                           ("artifact label mismatch",
                            TrackingTask((crab(phase_noise=(tbl5,)), disp); artifact=RunArtifact(p_lab; append=true)),
                            r"do not match this task's collision labels"),
                           ("duplicate probe name",
                            TrackingTask((crab(phase_noise=(tbl5,)), dup_probe()...);
                                         artifact=RunArtifact(joinpath(dir, "dup.h5"))),
                            r"duplicate probe name"))
                for (label, task, re) in refused
                    audit, err = attempt(() -> execute!(task, mkp(); turns=3))
                    @testset let refusal = label
                        @test err isa ArgumentError && occursin(re, sprint(showerror, err))
                        @test isempty(rcpts(audit, :turn_modulation))
                        @test isempty(rcpts(audit, :tracking_turn_timing))
                        @test task.next_turn[] == 0
                    end
                end
                if CUDA_TESTS_ACTIVE
                    tcu = TrackingTask((crab(phase_noise=(tbl5,)), sb, disp);
                                       artifact=RunArtifact(joinpath(dir, "fused_cuda.h5")),
                                       luminosity_tracking=:fused, policy=CUDAExecutionPolicy())
                    bcu = mkb(0, -1.0, EMASS_EV, 10.0e9; policy=CUDAExecutionPolicy())
                    audit_cu, err_cu = attempt(() -> execute!(tcu, bcu; turns=3))
                    @test err_cu isa ArgumentError && occursin("CPU threads backend only", sprint(showerror, err_cu))
                    @test isempty(rcpts(audit_cu, :turn_modulation)) && isempty(rcpts(audit_cu, :tracking_turn_timing))
                else
                    @test_skip "CUDA inactive: the :fused-on-CUDA refusal leaves no receipt (not exercised)"
                end
                ok = TrackingTask((crab(phase_noise=(tbl5,)), sb, disp);
                                  artifact=RunArtifact(joinpath(dir, "ok.h5"); record_turn_modulation=true))
                audit_ok, err_ok = attempt(() -> execute!(ok, mkp(); turns=3))
                @test err_ok === nothing
                @test length(rcpts(audit_ok, :turn_modulation)) == 1 && length(rcpts(audit_ok, :tracking_turn_timing)) == 1
                @test only(rcpts(audit_ok, :turn_modulation)).values.turns == 3
                @test only(rcpts(audit_ok, :tracking_turn_timing)).values.fast_path == false
                fast = TrackingTask((crab(phase_noise=(tbl5,)), disp))
                audit_f, err_f = attempt(() -> execute!(fast, mkp(); turns=2))
                @test err_f === nothing && length(rcpts(audit_f, :turn_modulation)) == 1
                @test only(rcpts(audit_f, :tracking_turn_timing)).values.fast_path == true
                tss = StrongStrongTask((ip, crab(phase_noise=(tbl5,)), dup_probe()...), (ip, DriftSpec(L=0.1));
                                       artifact=RunArtifact(joinpath(dir, "dup_ss.h5"); record_turn_modulation=true))
                audit_ss, err_ss = attempt(() -> execute!(tss, b1, b2; turns=2))
                @test err_ss isa ArgumentError && occursin("duplicate probe name", sprint(showerror, err_ss))
                @test isempty(rcpts(audit_ss, :turn_modulation))
                @test tss.artifact.file === nothing
                ss_ok = StrongStrongTask((ip, crab(phase_noise=(tbl5,))), (ip, DriftSpec(L=0.1)))
                audit_sso, err_sso = attempt(() -> execute!(ss_ok, b1, b2; turns=2))
                @test err_sso === nothing && length(rcpts(audit_sso, :turn_modulation)) == 1

            end
            @testset "(b) one warning per cause" begin
                # (b) U8-16 and fix B's open point: one cause, one warning. The
                # constructor's stream and table checks word one spec object placed
                # twice as placements (kwargs `placements`) and distinct specs as
                # distinct elements, noting a mixture; the resolved-line check is
                # silent for what the constructor named (a SpectralNoise spec placed
                # twice, a table spec placed twice, two offline copies of one table,
                # two SpectralNoise rules on one explicit id, on both task kinds) and
                # names what the spec layer could not see -- the rule beside its
                # offline twin, exactly once; a rule added after construction -- the
                # memo being the task's `reported_sharing`.
                set_global_rng!(seed=1001, method=:philox)
                idW = fresh()
                w = crab(phase_noise=(WhiteNoise(sig; rng_id=idW),))
                w2 = crab(phase_noise=(WhiteNoise(sig; rng_id=idW),))
                lw = warns(() -> TrackingTask((w, disp, w)), r"share an rng_id")
                @test length(lw) == 1
                if length(lw) == 1
                    @test occursin("2 placements of one element spec", string(lw[1].message))
                    @test !occursin("different elements", string(lw[1].message)) && occursin("second spec", string(lw[1].message))
                    @test lw[1].kwargs[:rng_ids] == [idW] && lw[1].kwargs[:placements] == [2]
                end
                ld = warns(() -> TrackingTask((w, disp, w2)), r"share an rng_id")
                @test length(ld) == 1 && occursin("distinct elements", string(ld[1].message)) &&
                      !occursin("placements of one", string(ld[1].message)) && ld[1].kwargs[:rng_ids] == [idW]
                lm = warns(() -> TrackingTask((w, disp, w2, w)), r"share an rng_id")
                @test length(lm) == 1 && occursin("distinct elements", string(lm[1].message)) &&
                      occursin("placements of one spec object", string(lm[1].message))
                idA = fresh()
                specA = crab(phase_noise=(SpectralNoise(sig, band, :flat; rng_id=idA, turns=256),))
                off = spectral_turn_table(:flat, sig, band; turns=256, seed=1001, rng_id=idA, slot=1)
                specB = crab(phase_noise=(off,))
                specB2 = crab(phase_noise=(off,))
                lt = warns(() -> TrackingTask((specB, disp, specB)), r"same digest")
                @test length(lt) == 1
                if length(lt) == 1
                    @test occursin("2 placements of one element spec", string(lt[1].message)) &&
                          !occursin("different elements", string(lt[1].message))
                    @test lt[1].kwargs[:digests] == [off.digest] && length(lt[1].kwargs[:tables]) == 2
                end
                lt2 = warns(() -> TrackingTask((specB, disp, specB2)), r"same digest")
                @test length(lt2) == 1 && occursin("distinct elements", string(lt2[1].message)) &&
                      lt2[1].kwargs[:digests] == [off.digest]
                for (label, specs) in (("SpectralNoise spec placed twice", (specA, disp, specA)),
                                       ("table spec placed twice", (specB, disp, specB)),
                                       ("two offline copies of one table", (specB, disp, specB2)))
                    t = Test.collect_test_logs(() -> TrackingTask(specs))[2]
                    @testset let case = label
                        @test isempty(warns(() -> execute!(t, mkp(); turns=2), r"same digest"))
                    end
                end
                idD = fresh()
                specD1 = crab(phase_noise=(SpectralNoise(sig, band, :flat; rng_id=idD, turns=256),))
                specD2 = crab(phase_noise=(SpectralNoise(sig, band, :flat; rng_id=idD, turns=256),))
                tD = @test_logs (:warn, r"distinct elements share an rng_id") match_mode = :any TrackingTask((specD1, disp, specD2))
                @test isempty(warns(() -> execute!(tD, mkp(); turns=2), r"same digest"))
                table_of(task, k) = Octopus._slot_rules(Octopus._physics_line(Octopus._runtime_entries(task))[k].rule)[1][2]
                @test table_of(tD, 1).digest == table_of(tD, 3).digest     # equal indeed; the constructor covered it
                @test tD.reported_sharing.rng_ids == Set([idD]) && isempty(tD.reported_sharing.digests)
                t6 = @test_logs TrackingTask((specA, disp, specB))
                @test isempty(t6.reported_sharing.rng_ids) && isempty(t6.reported_sharing.digests)
                l6 = warns(() -> execute!(t6, mkp(); turns=2), r"same digest")
                @test length(l6) == 1 && occursin("slots of the compiled line", string(l6[1].message))
                @test isempty(warns(() -> execute!(t6, mkp(); turns=2), r"same digest"))
                late = crab()
                t7 = @test_logs TrackingTask((late, disp, late))
                set_param!(late, :phase_noise, (SpectralNoise(sig, band, :flat; rng_id=fresh(), turns=256),))
                l7 = warns(() -> execute!(t7, mkp(); turns=2), r"same digest")
                @test length(l7) == 1 && occursin("placements of one element spec hold", string(l7[1].message))
                ss_p = @test_logs (:warn, r"placements of one element spec carry") match_mode = :any StrongStrongTask(
                    (ip, specB), (ip, DriftSpec(L=0.2), specB))
                @test isempty(warns(() -> execute!(ss_p, b1, b2; turns=1), r"same digest"))
                set_global_rng!(seed=0x5eed, method=:philox)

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
                                   ("rule", () -> SpectralNoise(sig, band, "Pink " => f -> 1.0; rng_id=0, turns=64)))
                    err, msg = refusal(f)
                    @testset let case = label
                        @test err isa ArgumentError
                        @test occursin("preset", msg) && occursin("label", msg) && occursin("digest", msg) && occursin("_custom", msg)
                    end
                end
                idP = fresh()
                @test spectral_turn_table("flat_custom" => f -> 1 / f, sig, band; turns=64, seed=1, rng_id=idP) isa TurnTable
                @test spectral_turn_table(:flat, sig, band; turns=64, seed=1, rng_id=idP).name ==
                      spectral_turn_table("flat" => Octopus._spectral_flat, sig, band; turns=64, seed=1, rng_id=idP).name
                @test compile_runtime(crab(phase_noise=(SpectralNoise(sig, band, :pink; rng_id=fresh(), turns=64),))) isa TurnModulated
                v = [0.001, 0.002, 0.003]
                tv = TurnTable(v; name="own")
                v[1] = 9.0
                @test tv.offsets == [0.001, 0.002, 0.003] && tv.digest == TurnTable([0.001, 0.002, 0.003]).digest
                @test compile_runtime(crab(phase_noise=(tv,))) isa TurnModulated
                tv.offsets[2] = 5.0
                err_m, msg_m = refusal(() -> compile_runtime(crab(phase_noise=(tv,))))
                @test err_m isa ArgumentError
                @test occursin("\"own\"", msg_m) && occursin("changed after construction", msg_m) && occursin("slot 1", msg_m)
                @test occursin(repr(tv.digest), msg_m) && occursin(repr(Octopus._fnv1a64(reinterpret(UInt8, tv.offsets))), msg_m)
                @test_throws ArgumentError execute!(TrackingTask((crab(phase_noise=(tv,)), disp)), mkp(); turns=1)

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
                f_tw(e) = least_allocated(() -> Octopus._check_turn_window(e, Int64(0), 1))
                f_te(e) = least_allocated(() -> Octopus._turn_modulation_entries(e, 1))
                f_tc(e) = least_allocated(() -> Octopus._turn_modulation_columns!(Any[], e))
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
                         ("_turn_modulation_entries", () -> f_te(elems)), ("_turn_modulation_columns!", () -> f_tc(elems)),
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
            @test r.c3.same_as_read         # turn_modulation_provenance == read(out, :turn_modulation)
            @test r.c3.nominal_recorded     # the slot groups' nominals are the spec's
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
    # stored turn stays 0, both beams are untouched and no `:turn_modulation`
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
    table3 = TurnTable([0.001, 0.002, 0.003]; name="three")
    cav_tab = ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), phase=(0.0,),
                                    strength_noise=(table3,))
    cav_w = ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), phase=(0.0,),
                                  phase_noise=(WhiteNoise(1.0e-2; rng_id=31),))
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
    @test occursin("\"three\"", msg) && occursin("strength_noise[1]", msg) && occursin("never wraps", msg)
    @test occursin("beam 2", msg) && !occursin("beam 1", msg)
    @test task.next_turn[] == 0
    @test snap(b1) == s1 && snap(b2) == s2
    @test !any(r -> r.consumer === :turn_modulation, execution_receipts(audit_bad))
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
    rcpts = filter(r -> r.consumer === :turn_modulation, execution_receipts(audit))
    @test length(rcpts) == 1
    rc = only(rcpts).values
    @test [e.beam for e in rc.elements] == [1, 2]
    @test [e.element for e in rc.elements] == ["ThinCrabCavity", "ThinCrabCavity"]
    @test [e.slots[1].slot for e in rc.elements] == ["phase_noise[1]", "strength_noise[1]"]
    @test [e.slots[1].kind for e in rc.elements] == [:white, :table]
    @test rc.elements[2].slots[1].name == "three" && rc.elements[2].slots[1].length == 3
    @test rc.first_turn == 0 && rc.turns == 3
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
            w = compile_runtime(cavity(phase_noise=(rule,)))
            d_rt = compile_runtime(disp)
            rep = policy isa CUDAExecutionPolicy ? device(host()) : host()
            for t in 0:2
                realised = Octopus._realize(w.rule, w.base, TrackingContext(turn=t))[1]
                track!(rep, (realised, d_rt), 1; policy=policy)
            end
            Octopus.CUDA.synchronize()
            return rep
        end
        nominal_gpu = run_on(CUDAExecutionPolicy(), (cavity(), disp))
        for (kind, rule) in (("white", WhiteNoise(1.0e-2; rng_id=7)),
                             ("table", TurnTable(collect(0.01:0.01:0.10); name="amp")))
            line = (cavity(phase_noise=(rule,)), disp)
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
        w_table = compile_runtime(cavity(phase_noise=(TurnTable([0.1, 0.2, 0.3]),)))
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
        noisy = cavity(phase_noise=(WhiteNoise(1.0e-2; rng_id=7),))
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
function _tv_refresh_bytes(tv,line,ctx)
    return least_allocated(() -> begin
        Octopus._refresh_plan!(tv,nothing,ctx.turn)
        Octopus._refresh_segment!(line,ctx,nothing)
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
    @test_throws "phase" O._check_turn_readers(spec,Base.IdSet{Any}(),"cavity")
    for T in registered_element_specs()
        k = kind(T)
        meta = O.ELEMENT_META_BY_KIND[k]
        sample = example_spec(T)
        for (key,param) in pairs(meta.parameters)
            declared = param.type
            if declared === Bool || (declared isa Type && declared <: Integer) ||
               key in O._PLACEMENT_PARAM_KEYS || key in (:L,:harmon,:tracking_method)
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
        if any(t -> first(t) === kind(spec),expected)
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
            a = ApertureSpec{T}(;x_limit=limit, name="jaw",ref_tilt=0.01)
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
    for key in (:nst,:integrator_order,:fringe,:curved_order,:x_offset,:tilt,:ref_tilt)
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
