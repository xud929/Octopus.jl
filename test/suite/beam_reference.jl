# Beam reference: stage 4 of the API migration (docs/design/api_reference_and_task_interfaces.md, "Stage 4
# Give the beam one authoritative reference", and the coordinator rulings 10-20 with amendments 21-24). A
# beam's physics is one record: the numeric ReferenceParticle it was built from and its population.
# `Beam(rep, backend; reference, npart)` adopts an existing representation as a beam this process holds
# whole (it replaced the positional `Beam{B,P,R}(params, rep)`); `_beam_with_rep` is the internal backend
# copy, every field carried; `_beam_scalars` is the one entry every consumer of the physical values reads,
# in the coordinate type. Every helper carries the `_br_` prefix.

# A deterministic representation: six distinct smooth columns, no random stream claimed.
_br_rep(n; T=Float64, shift=0.0) = Phase6DRep((T[1.0e-4 * sin(0.7 * i + k + shift) for i in 1:n] for k in 1:6)...)
_br_msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
# Every field of `b` but its representation, compared with `===`: the fields are read from the record's
# type, so the comparison follows the record as it changes.
_br_same_record(a, b) = typeof(a) === typeof(b) &&
    all(f -> f === :rep || getfield(a, f) === getfield(b, f), fieldnames(typeof(b)))

@testset "Beam reference: Beam(rep, backend) adopts a representation as a beam held whole, its physics given as keywords" begin
    ref = ReferenceParticle(:proton; E0=275.0e9)
    rep = _br_rep(64)
    s(b) = Octopus._beam_scalars(b)
    # Coordinate-only: no physics keyword. The population defaults to the macroparticle count, recorded as
    # not given; the arrays are adopted, not copied; the beam is held whole.
    b0 = Beam(rep, CPUThreadsBackend)
    @test b0 isa Beam{CPUThreadsBackend} && b0.rep === rep && b0.rep.x === rep.x && b0.reference === nothing
    @test b0.n_global == 64 && !b0.npart_given && s(b0) === BeamParams{Float64}(0.0, 0.0, 0.0, 0.0, 64.0)
    b1 = Beam(rep, CPUThreadsBackend; npart=1.0e11)
    @test b1.npart_given && s(b1) === BeamParams{Float64}(0.0, 0.0, 0.0, 0.0, 1.0e11)
    # A reference, or the flat triple: the scalars the count-taking constructor stores for either spelling
    # (beam_core.jl, "Reference particle: Beam takes the reference ..."), the classical radius derived.
    br = Beam(rep, CPUThreadsBackend; reference=ref, npart=1.0e11)
    bf = Beam(rep, CPUThreadsBackend; charge=1, mc2=PMASS_EV, E0=275.0e9, npart=1.0e11)
    @test br.reference === ref && br.npart_given && bf.npart_given
    @test s(br) === s(bf) === BeamParams{Float64}(1.0, PMASS_EV, 275.0e9, RE * ME0 / PMASS_EV, 1.0e11)
    # The coordinate type is the representation's: a Float32 representation holds Float32 scalars, rounded
    # from the reference (275e9 is not a Float32; it rounds to 275000000512).
    b32 = Beam(_br_rep(8; T=Float32), CPUThreadsBackend; reference=ref, npart=1.0e11)
    @test s(b32) isa BeamParams{Float32} && s(b32).E0 === Float32(275.0e9) && Float64(s(b32).E0) == 275000000512.0
    # The policy form takes the policy's backend; the representation's length is the whole beam's count.
    bp = Beam(_br_rep(16), CPUThreadsExecutionPolicy(threads=1); npart=16)
    @test bp isa Beam{CPUThreadsBackend} && bp.n_global == 16 && bp.npart_given
end

@testset "Beam reference: Beam(rep, backend) refuses another backend's storage, the drawing keywords and a multi-process policy, by name" begin
    rep = _br_rep(8)
    m = _br_msg(() -> Beam(rep, CPUThreadsBackend; emit=(1.0, 1.0, 1.0), rng_id=5))
    @test occursin("Beam(rep, backend) adopts an existing representation", m) && occursin("emit, rng_id", m) &&
          occursin("Beam(N, backend, T; ...)", m)
    @test occursin("`r0` is not an input", _br_msg(() -> Beam(rep, CPUThreadsBackend; r0=1.0)))   # R3, as everywhere
    @test occursin("cannot be given beside it",
                   _br_msg(() -> Beam(rep, CPUThreadsBackend; reference=ReferenceParticle(:proton; E0=275.0e9), E0=1.0)))
    m = _br_msg(() -> Beam(rep, MultiProcessExecutionPolicy(threads=1, ranks=2)))
    @test occursin("MultiProcessExecutionPolicy", m) && occursin("Beam(n_global, policy, T; ...)", m)
    m = _br_msg(() -> Beam(rep, Octopus.CUDABackend))
    @test occursin("host storage", m) && occursin("not CUDABackend's", m) && occursin("give CPUThreadsBackend", m)
    if CUDA_TESTS_ACTIVE
        grep = Phase6DRep((Octopus.CUDA.CuArray(a) for a in coordinate_arrays(rep))...)
        m = _br_msg(() -> Beam(grep, CPUThreadsBackend))
        @test occursin("CUDA storage", m) && occursin("give CUDABackend", m)
        g = Beam(grep, Octopus.CUDABackend; npart=8)
        @test g isa Beam{Octopus.CUDABackend} && g.rep === grep && g.n_global == 8
    end
end

@testset "Beam reference: the backend copy carries every field, and the shard copy keeps the whole beam's count" begin
    ref = ReferenceParticle(:electron; E0=10.0e9)
    rid = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)
    b = Beam(64, CPUThreadsBackend; rng_id=rid, reference=ref, npart=1.7e11)
    copy64 = _br_rep(64; shift=1.0)
    c = Octopus._beam_with_rep(b, copy64, CPUThreadsBackend)
    @test _br_same_record(c, b) && c.rep === copy64 && Octopus._beam_scalars(c) === Octopus._beam_scalars(b)
    # A flat beam whose population was defaulted keeps both facts through the copy (the positional copy the
    # contracts used before stage 4 recorded `npart` as given and dropped the reference).
    flat = Beam(64, CPUThreadsBackend; rng_id=rid, charge=-1, mc2=EMASS_EV, E0=10.0e9)
    cf = Octopus._beam_with_rep(flat, _br_rep(64), CPUThreadsBackend)
    @test _br_same_record(cf, flat) && !cf.npart_given
    # The shard copy is the backend copy over this rank's range: the whole beam's count and physics kept.
    sh = Octopus._shard_initialized_beam(b, 17:32)
    @test length(sh.rep) == 16 && sh.n_global == 64 && _br_same_record(sh, b) && sh.rep.x == b.rep.x[17:32]
    m = _br_msg(() -> Octopus._beam_with_rep(b, _br_rep(64), Octopus.CUDABackend))
    @test occursin("the beam's backend copy", m) && occursin("host storage", m)
    if CUDA_TESTS_ACTIVE
        # CPU to CUDA and back: the coordinates bit for bit, every field carried.
        g = Octopus._beam_with_rep(b, Phase6DRep((Octopus.CUDA.CuArray(a) for a in coordinate_arrays(b.rep))...),
                                   Octopus.CUDABackend)
        back = Octopus._beam_with_rep(g, Phase6DRep((Array(a) for a in coordinate_arrays(g.rep))...), CPUThreadsBackend)
        @test g isa Beam{Octopus.CUDABackend} && _br_same_record(back, b)
        @test all(map((x, y) -> x == y, coordinate_arrays(back.rep), coordinate_arrays(b.rep)))
    end
end

# A CPU policy that counts its activations: a refused Beam must not have activated it.
struct _BRCountingPolicy <: Octopus.AbstractExecutionPolicy
    activations::Base.RefValue{Int}
end
Octopus.description(::Type{_BRCountingPolicy}) =
    "Test-only CPU policy that counts Beam activations (the beam reference's refusal probes)."
Octopus.backend_type(::_BRCountingPolicy) = CPUThreadsBackend
function Octopus.activate_policy!(policy::_BRCountingPolicy)
    policy.activations[] += 1
    return policy
end
# The bytes one derivation of the scalars allocates, behind a function barrier.
_br_scalars_bytes(b) = least_allocated(() -> Octopus._beam_scalars(b))
# Both remedies of a refusal of the beam's physics, by name.
_br_remedies(m) = occursin("reference = ReferenceParticle(...)", m) && occursin("coordinate-only", m) &&
                  occursin("kbb1 =", m) && occursin("klum =", m)

@testset "Beam reference: Beam is one mutable record of the representation, the reference and the population; params is no field and the positional forms are gone" begin
    b = Beam(_br_rep(8), CPUThreadsBackend; npart=8)
    B = typeof(b)
    @test ismutabletype(B) && B === Beam{CPUThreadsBackend,typeof(b.rep)}
    # `construction_reference` since API migration stage 6 (ruling 38): the reference the beam was built on,
    # constant; `reference` is the CURRENT one, moved by the executor's transition alone.
    # `recipe` since plan step 9 part (c): how the beam was built, constant.
    @test fieldnames(Beam) == (:rep, :reference, :construction_reference, :npart, :npart_given, :n_global, :reference_spelling,
                               :recipe)
    @test propertynames(b) == fieldnames(Beam) && !hasproperty(b, :params) && !hasfield(B, :params)
    @test all(f -> isconst(B, f), (:rep, :construction_reference, :npart, :npart_given, :n_global, :reference_spelling,
                                   :recipe)) &&
          !isconst(B, :reference)
    @test fieldtype(B, :npart) === Float64 && fieldtype(B, :reference) === Union{Nothing,ReferenceParticle{Float64}}
    @test length(Base.unwrap_unionall(Beam).parameters) == 2                # Beam{BTAG,REP}: BPAR is gone
    # The positional forms are gone: three parameters are Julia's own TypeError, and the record's two-parameter
    # type takes no positional fields (its one inner constructor takes a private token).
    p = BeamParams{Float64}(npart=8)
    @test_throws TypeError Beam{CPUThreadsBackend,typeof(p),typeof(b.rep)}(p, b.rep)
    @test_throws MethodError Beam{CPUThreadsBackend,typeof(b.rep)}(b.rep, nothing, 8.0, true, 8, :none)
end

@testset "Beam reference: a bare beam.reference = x is refused by name with the remedy, and the constant fields refuse assignment" begin
    ref = ReferenceParticle(:proton; E0=275.0e9)
    b = Beam(_br_rep(8), CPUThreadsBackend; reference=ref, npart=1.0e11)
    m = _br_msg(() -> (b.reference = ReferenceParticle(:proton; E0=100.0e9)))
    @test occursin("a Beam's reference changes only together with its coordinates' normalization", m) &&
          occursin("API migration stage 6", m) && occursin("construct another Beam", m)
    @test b.reference === ref                                               # nothing changed
    for (f, v) in ((:npart, 1.0), (:npart_given, false), (:n_global, 1), (:reference_spelling, :none), (:rep, _br_rep(8)))
        @testset let field = f
            @test occursin("const field", _br_msg(() -> setproperty!(b, f, v)))
        end
    end
end

@testset "Beam reference: the removed property params is refused by name with beam.reference and beam.npart written out, in silence" begin
    # The API cleanup (owner decision 6, 2026-12-05, docs/history/owner_decisions_2026_12_05.md): `beam.params`,
    # the deprecated derived view since API migration stage 4, is removed and refused by name. Unfixed (45cd7cf)
    # it returned the BeamParams view with a once-per-process deprecation warning. The replacements answer, and
    # the internal view the scale consumers read (`_beam_scalars`) is unchanged.
    ref = ReferenceParticle(:proton; E0=275.0e9)
    b64 = Beam(_br_rep(8), CPUThreadsBackend; reference=ref, npart=1.0e11)
    b32 = Beam(_br_rep(8; T=Float32), CPUThreadsBackend; reference=ref, npart=1.0e11)
    none32 = Beam(_br_rep(8; T=Float32), CPUThreadsBackend)
    for (label, b) in (("Float64", b64), ("Float32", b32), ("coordinate-only", none32))
        @testset let beam = label
            for read in (() -> b.params, () -> getproperty(b, :params))
                logs, m = Test.collect_test_logs(() -> _br_msg(read))
                @test startswith(m, "ArgumentError: the `Beam` property `params` was removed in the API cleanup " *
                                    "(owner decision 6, 2026-12-05)")
                @test occursin("read beam.reference (the ReferenceParticle: charge, mc2, E0, r0, ...; nothing for a " *
                               "coordinate-only beam) and beam.npart (the population)", m)
                @test isempty(logs)
            end
            @test !hasproperty(b, :params) && !(:params in propertynames(b))
        end
    end
    @test b64.reference === ref && b32.reference === ref && none32.reference === nothing
    @test Octopus._beam_scalars(b64) === BeamParams{Float64}(1.0, PMASS_EV, 275.0e9, RE * ME0 / PMASS_EV, 1.0e11)
    @test Octopus._beam_scalars(b32) === BeamParams{Float32}(1.0f0, Float32(PMASS_EV), Float32(275.0e9), Float32(RE * ME0 / PMASS_EV), Float32(1.0e11))
    @test Octopus._beam_scalars(none32) === BeamParams{Float32}(0.0f0, 0.0f0, 0.0f0, 0.0f0, 8.0f0)
    @test b64.npart === 1.0e11 && b32.npart === 1.0e11 && none32.npart === 8.0  # the population as given, in Float64
end

@testset "Beam reference: the removed keyword seed is refused by name with set_global_rng! written out, on every distribution, before a stream is taken, in silence" begin
    # The API cleanup (owner decision 6, 2026-12-05): the per-beam `seed`, which overrode the global counter
    # seed for one beam's draw, warned "deprecated" through a bare `@warn` outside the deprecation table, so the
    # decision's census missed it; found at the batch's integration and removed by the decision's rule. Unfixed
    # it built the beam (with an explicit rng it warned "ignored" instead), so every row below read "ACCEPTED".
    # A refused construction takes no stream id: the counter does not move.
    rid = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)
    forms = (
        "gaussian" => () -> Beam(16, CPUThreadsBackend; seed=7),
        "gaussian, explicit id" => () -> Beam(16, CPUThreadsBackend; seed=7, rng_id=rid),
        "gaussian, explicit rng" => () -> Beam(16, CPUThreadsBackend; seed=7, rng=Random.MersenneTwister(1)),
        "gaussian, policy" => () -> Beam(16, CPUThreadsExecutionPolicy(); seed=7),
        "uniform" => () -> Beam(16, CPUThreadsBackend; distribution=:uniform, lower=zeros(6), upper=ones(6), seed=7),
        "grid" => () -> Beam(CPUThreadsBackend; distribution=:grid, lower=zeros(6), upper=ones(6),
                             grid_size=(2, 1, 1, 1, 1, 1), seed=7),
    )
    for (label, f) in forms
        @testset let form = label
            before = Octopus.next_rng_id!()
            logs, m = Test.collect_test_logs(() -> _br_msg(f))
            @test m == "ArgumentError: the `Beam` keyword `seed` was removed in the API cleanup (owner decision 6, " *
                       "2026-12-05); seed the counter RNG once per process, set_global_rng!(seed = 7), before building " *
                       "the beam, and give each beam its own stream with rng_id"
            @test isempty(logs)                                                  # refused, nothing warned first
            @test Octopus.next_rng_id!() == before + 1                           # no stream taken by the refusal
        end
    end
    # The representation form refuses the removed keywords in their own words, not by sending the caller to
    # `Beam(N, ...)`, which refuses them too (lead R1-8; unfixed, 5be9a7a, its generic "cannot be given").
    @test startswith(_br_msg(() -> Beam(_br_rep(8), CPUThreadsBackend; seed=7)), "ArgumentError: the `Beam` keyword `seed` was removed")
    @test startswith(_br_msg(() -> Beam(_br_rep(8), CPUThreadsBackend; sigma=(1.0, 1.0, 1.0))), "ArgumentError: the `Beam` keyword `sigma` was removed")
    @test startswith(_br_msg(() -> Beam(_br_rep(8), CPUThreadsBackend; alpha=(0.0, 0.0))), "ArgumentError: a two-component `Beam` `alpha` was removed")
    # A user moving `seed = 7` to `rng = 7` is refused by name before the policy is activated (the neighbour
    # review's lead R1-6; unfixed, 5be9a7a, a MethodError from `randn` after the activation, a CUDA error on a
    # CUDA policy); the uniform form refused it already, in its own words.
    for (label, f) in ("backend tag" => () -> Beam(16, CPUThreadsBackend; rng=7),
                       "policy" => () -> Beam(16, CPUThreadsExecutionPolicy(); rng=7))
        @testset let form = label
            @test startswith(_br_msg(f), "ArgumentError: Beam rng must be an AbstractRNG or nothing; got 7")
        end
    end
    # A seed the removed keyword itself refused (negative, non-integer) gets the remedy without a value that
    # set_global_rng! would refuse in turn (lead R1-10).
    @test occursin("set_global_rng!(seed = <a non-negative integer>)", _br_msg(() -> Beam(16, CPUThreadsBackend; seed=-1)))
    # The remedy the message writes out is deterministic: the global seed and the explicit stream fix the
    # draw, bit for bit. (That it draws what the removed keyword drew was pinned until the removal, by the
    # "Uniform Beam samples the requested box ..." testset of beam_core.jl; it is not re-derivable here.)
    old_seed, old_method = global_rng_seed(), global_rng_method()
    try
        set_global_rng!(seed=7, method=:philox)
        a = Beam(16, CPUThreadsBackend; rng_id=rid)
        set_global_rng!(seed=7, method=:philox)
        b = Beam(16, CPUThreadsBackend; rng_id=rid)
        @test all(i -> coordinate_arrays(a.rep)[i] == coordinate_arrays(b.rep)[i], 1:6)
    finally
        set_global_rng!(seed=old_seed, method=old_method)
    end
end

@testset "Beam reference: the flat charge, mc2 and E0 build the beam's reference, spelled :flat beside :reference and :none, on every constructor" begin
    rid = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)
    ref = ReferenceParticle(:proton; E0=275.0e9)
    old_seed, old_method = global_rng_seed(), global_rng_method()
    try
        set_global_rng!(seed=20261202, method=:philox)
        flat = Beam(16, CPUThreadsBackend; rng_id=rid, charge=1, mc2=PMASS_EV, E0=275.0e9, npart=1.0e11)
        viaref = Beam(16, CPUThreadsBackend; rng_id=rid, reference=ref, npart=1.0e11)
        none = Beam(16, CPUThreadsBackend; rng_id=rid)
        @test flat.reference == ReferenceParticle(; charge=1.0, mc2=PMASS_EV, E0=275.0e9) == ref
        @test flat.reference isa ReferenceParticle{Float64} && flat.reference.charge === 1.0   # an Int charge, as scripts write it
        @test (flat.reference_spelling, viaref.reference_spelling, none.reference_spelling) === (:flat, :reference, :none)
        @test Octopus._beam_scalars(flat) === Octopus._beam_scalars(viaref) && coordinate_arrays(flat) == coordinate_arrays(viaref)
        @test flat.npart === 1.0e11 && flat.npart_given && none.npart === 16.0 && !none.npart_given && none.reference === nothing
        # Every route spells it alike: the uniform box, the grid, the adopted representation.
        lower, upper = (-1.0, 0.0, 0.0, 0.0, 0.0, 0.0), (1.0, 0.0, 0.0, 0.0, 0.0, 0.0)
        uni = Beam(8, CPUThreadsBackend; distribution=:uniform, lower, upper, rng_id=rid, charge=-1, mc2=EMASS_EV, E0=10.0e9)
        grid = Beam(CPUThreadsBackend; lower, upper, grid_size=(2, 1, 1, 1, 1, 1), reference=ref)
        ad = Beam(_br_rep(8), CPUThreadsBackend; charge=-1, mc2=EMASS_EV, E0=10.0e9)
        @test (uni.reference_spelling, grid.reference_spelling, ad.reference_spelling) === (:flat, :reference, :flat)
        @test uni.reference == ad.reference == ReferenceParticle(; charge=-1.0, mc2=EMASS_EV, E0=10.0e9) && grid.reference === ref
        @test grid.npart === 2.0 && !grid.npart_given && grid.n_global == 2
    finally
        set_global_rng!(seed=old_seed, method=old_method)
    end
end

@testset "Beam reference: a partial or invalid flat set is refused by name with both remedies, on every constructor, before any stream, claim or policy effect" begin
    partial = ((charge=-1.0, E0=10.0e9), (mc2=PMASS_EV, E0=275.0e9), (charge=1.0, mc2=PMASS_EV),
               (charge=1.0,), (mc2=PMASS_EV,), (E0=275.0e9,))
    invalid = ((charge=0.0, mc2=PMASS_EV, E0=275.0e9), (charge=1.0, mc2=0.0, E0=275.0e9),
               (charge=1.0, mc2=PMASS_EV, E0=PMASS_EV), (charge=1.0, mc2=PMASS_EV, E0=NaN),
               (charge=1.0, mc2=PMASS_EV, E0="275e9"))
    lower, upper = (-1.0, 0.0, 0.0, 0.0, 0.0, 0.0), (1.0, 0.0, 0.0, 0.0, 0.0, 0.0)
    would_be = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1)     # what the next automatic consumer receives
    for kw in partial
        @testset let kw = kw
            for build in (() -> Beam(16, CPUThreadsBackend; kw...),
                          () -> Beam(8, CPUThreadsBackend; distribution=:uniform, lower, upper, kw...),
                          () -> Beam(CPUThreadsBackend; lower, upper, grid_size=(2, 1, 1, 1, 1, 1), kw...),
                          () -> Beam(_br_rep(8), CPUThreadsBackend; kw...))
                m = _br_msg(build)
                @test occursin("spell the beam's reference all three together", m) && _br_remedies(m)
            end
        end
    end
    for kw in invalid
        @testset let kw = kw
            m = _br_msg(() -> Beam(16, CPUThreadsBackend; kw...))
            @test (occursin("and the reference refuses them", m) || occursin("must be a number", m)) && _br_remedies(m)
        end
    end
    @test Octopus.next_rng_id!() == would_be                               # the refusals took no automatic stream
    rid = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)
    activations = Ref(0)
    for kw in (partial..., invalid...)
        @test _br_msg(() -> Beam(16, CPUThreadsBackend; rng_id=rid, kw...)) != "ACCEPTED"
        @test _br_msg(() -> Beam(16, _BRCountingPolicy(activations); kw...)) != "ACCEPTED"
    end
    @test !Octopus._rng_id_held(rid) && activations[] == 0                  # nor claimed one, nor activated the policy
    @test Beam(16, _BRCountingPolicy(activations); charge=1.0, mc2=PMASS_EV, E0=275.0e9) isa Beam && activations[] == 1
    @test Beam(16, CPUThreadsBackend; rng_id=rid, charge=1.0, mc2=PMASS_EV, E0=275.0e9) isa Beam && Octopus._rng_id_held(rid)
end

@testset "Beam reference: the derived-scale admission keeps its outcome per spelling on both task families, flat warned, reference-built refused, coordinate-only refused for its zero factor" begin
    # R5 read per spelling (plan 2.4, C2): a flat beam carries a reference since stage 4, and the rule reads
    # `reference_spelling`, so a defaulted `npart` still only warns for it. An admission that read
    # `reference !== nothing` would refuse the flat case (the injected red run of the stage-4 record).
    cpu = CPUThreadsExecutionPolicy(threads=1)
    rid = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)
    rid2 = Octopus._unheld_rng_id(rid + 1)
    old_seed, old_method = global_rng_seed(), global_rng_method()
    try
        set_global_rng!(seed=20261202, method=:philox)
        mk(id; kw...) = Beam(64, cpu; rng_id=id, beta=(0.5, 0.5, 10.0), alpha=(0.0, 0.0, 0.0),
                             emit=(2.0e-8, 2.0e-8, 1.0e-5), cutoff=5.0, kw...)
        partner = mk(rid2; reference=ReferenceParticle(:proton; E0=275.0e9), npart=0.7e11)
        flat() = mk(rid; charge=-1.0, mc2=EMASS_EV, E0=10.0e9)              # npart defaulted
        refbuilt() = mk(rid; reference=ReferenceParticle(:electron; E0=10.0e9))   # npart defaulted
        none() = mk(rid)                                                     # coordinate-only
        # Strong-strong, the derived kick: the beam under test is the source of kbb1 (beam 2).
        ip = StrongStrongCollision(:br_r7; poisson_solver=GaussianPoissonSolver())
        sstask() = StrongStrongTask((DriftSpec(L=0.1), ip), (DriftSpec(L=0.1), ip); policy=cpu)
        ss(b) = Test.collect_test_logs(() -> _br_msg(() -> execute!(sstask(), partner, b; turns=1)))
        logs, m = ss(flat())
        @test m == "ACCEPTED" && count(l -> occursin("beam 2's `npart` defaults to its macro-particle count", string(l.message)), logs) == 1
        _, m = ss(refbuilt())
        @test occursin("beam 2 was built from a ReferenceParticle without `npart`", m)
        _, m = ss(none())
        @test occursin("beam 2's `charge` is 0.0", m)
        # Weak-strong, a physics-form strong beam: the beam under test is the tracked beam.
        strong = GaussianStrongBeamSpec(; charge=1, npart=0.7e11, beta=(0.5, 0.5), sigma=(1.0e-4, 1.0e-4), ns=1)
        ws(b) = Test.collect_test_logs(() -> _br_msg(() -> execute!(TrackingTask((DriftSpec(L=0.1), strong); policy=cpu), b; turns=1)))
        logs, m = ws(flat())
        @test m == "ACCEPTED" && count(l -> occursin("the tracked beam's `npart` defaults to its macro-particle count", string(l.message)), logs) == 1
        _, m = ws(refbuilt())
        @test occursin("the tracked beam was built from a ReferenceParticle without `npart`", m)
        _, m = ws(none())
        @test occursin("the tracked beam's `charge` is 0.0", m)
    finally
        set_global_rng!(seed=old_seed, method=old_method)
    end
end

@testset "Beam reference: the Float32 witness, at 275 GeV the scales read the beam's Float32 values and not the Float64 reference" begin
    # Plan 2.3, V2. 275e9 is not a Float32 (it rounds to 275000000512): every consumer reads the coordinate
    # type's values, `_beam_scalars`, as it read the stored record before stage 4. The pins are the values the
    # record before stage 4 gave (measured on the 4B-2 tree, result/api_migration_2026_12_01/stage4/v2_values_4b2.log);
    # a consumer reading `beam.reference.E0` instead fails them (the strong-strong scale turns Float64, the
    # weak-strong factor turns 275e9): the injected red run of the stage-4 record.
    ref_p, ref_e = ReferenceParticle(:proton; E0=275.0e9), ReferenceParticle(:electron; E0=10.0e9)
    @test Float64(Float32(275.0e9)) == 275000000512.0 != 275.0e9
    p = Beam(_br_rep(64; T=Float32), CPUThreadsBackend; reference=ref_p, npart=0.6881e11)
    e = Beam(_br_rep(64; T=Float32, shift=0.5), CPUThreadsBackend; reference=ref_e, npart=1.7203e11)
    solver = GaussianPoissonSolver{Float32}()
    k1, k2 = Octopus._strong_strong_kbb1(solver, p, e), Octopus._strong_strong_kbb2(solver, p, e)
    @test k1 === -9.0078944f-10 && k2 === -9.908395f-9                    # bits 0xb0779b6c, 0xb22a3995
    # The formula in Float32 over Float32-rounded inputs (the strong-strong scale is formed in the beam's type) ...
    f = Float32
    @test k1 === f(1.0) * f(-1.0) * f(ref_p.r0) * f(1.7203e11) * f(PMASS_EV) / f(275.0e9)
    # ... which the Float64 reference energy in its place would not give: another type, another value.
    sub = f(1.0) * f(-1.0) * f(ref_p.r0) * f(1.7203e11) * f(PMASS_EV) / ref_p.E0
    @test sub isa Float64 && sub != Float64(k1)
    # Weak-strong: the factors are Float64(Float32(x)), the derived typed scalars, never the reference's Float64.
    fac = Octopus._strong_beam_factors(p)
    @test fac.E0 === 275000000512.0 && fac.E0 != ref_p.E0 && fac.npart === Float64(Float32(0.6881e11)) &&
          fac.r0 === Float64(Float32(ref_p.r0)) && fac.mc2 === Float64(Float32(PMASS_EV)) && fac.charge === 1.0
    strong = GaussianStrongBeamSpec{Float32}(; charge=-1, npart=1.7203e11, beta=(0.55, 0.056), sigma=(1.0e-4, 2.0e-5), ns=1)
    thin = Base.ScopedValues.with(Octopus._STRONG_BEAM_FACTORS => fac) do
        compile_runtime(strong).thin
    end
    @test thin.kbb === -9.0078944f-10 && thin.klum === 1.8495912f20      # bits 0xb0779b6c, 0x61206d2d
end

# One particle, off the axis and off momentum, so the kick, the slip and the momentum scaling all act.
const _BR_POINT = (0.003, 0.002, -0.0001, -0.0003, 0.035, 0.002)
const _BR_LOW = ReferenceParticle(; charge=1.0, mc2=1.0e9, E0=3.0e9)
"The particle `q` in `T`, and the object a task tracks: the representation, or a Beam with the physics `kw`."
function _br_carrier(::Type{T}, kw; q=_BR_POINT) where {T}
    rep = Phase6DRep((T[v] for v in q)...)
    return rep, kw === nothing ? rep : Beam(rep, CPUThreadsBackend; kw...)
end
"One pass of `spec`: the exit coordinates, the tracked object and the task."
function _br_pass(spec, kw; q=_BR_POINT)
    rep, obj = _br_carrier(Octopus.numeric_type(spec), kw; q)
    task = TrackingTask((spec,))
    execute!(task, obj; turns=1)
    return (exit=map(only, coordinate_arrays(rep)), obj=obj, task=task)
end

@testset "Beam reference: dual coordinates give the beam's factors the numeric beam's values, and a derivative in a factor is refused" begin
    O = Octopus
    # The factors enter the compile key and the derived kick as Float64. Every source is a Float64 field, so a
    # dual coordinate type can only add zero partials to them.
    @test fieldtype(Beam, :npart) === Float64
    @test all(f -> fieldtype(ReferenceParticle{Float64}, f) in (Float64, UInt8), fieldnames(ReferenceParticle{Float64}))
    ref = ReferenceParticle(:proton; E0=275.0e9 + 13)
    for V in (Float32, Float64)
        D = ForwardDiff.Dual{Nothing,V,2}
        for T in (D, ForwardDiff.Dual{Nothing,D,1}),
            kw in ((; reference=ref, npart=0.6881e11), (; charge=ref.charge, mc2=ref.mc2, E0=ref.E0), (; npart=7.0), (;))
            dual, plain = last(_br_carrier(T, kw)), last(_br_carrier(V, kw))
            @test O._strong_beam_factors(dual) === O._strong_beam_factors(plain)
            moved = ReferenceParticle(; charge=ref.charge, mc2=ref.mc2, E0=3.0e11 + 7)
            dual.reference === nothing && continue
            foreach(b -> O._transition_reference!(b, moved), (dual, plain))
            f = O._strong_beam_factors(plain)
            @test f.E0_current === Float64(V(moved.E0)) != f.E0
            @test O._strong_beam_factors(dual) === f
            # The same number for a strong beam behind an accelerating cavity.
            @test O._at_local_energy(f, ref.E0, T) === O._at_local_energy(f, ref.E0, V)
        end
    end
    fixed, active = ForwardDiff.Dual(2.5, 0.0), ForwardDiff.Dual(2.5, 1.0)
    @test O._beam_number(fixed) === O._beam_number(ForwardDiff.Dual(fixed, zero(fixed))) === 2.5
    # An active partial at any level: first order, hidden behind a zero outer one, mixed, second seed, NaN.
    for x in (active, ForwardDiff.Dual(active, zero(active)), ForwardDiff.Dual(fixed, ForwardDiff.Dual(0.0, 1.0)),
              ForwardDiff.Dual(2.5, 0.0, 1.0), ForwardDiff.Dual(2.5, NaN))
        @test_throws "carry no derivative" O._beam_number(x)
    end
end

@testset "Beam reference: a one-cavity task keeps the derivatives of dual coordinates through a Beam, as it does through the bare representation" begin
    # Two seeds: the cavity's strength and the incoming z. Each is compared with a central difference of numeric
    # runs through the same kind of beam, and the whole dual with the bare representation's.
    s, h = 0.01, 2.0^-18
    seed(x, k) = ForwardDiff.Dual(x, k == 1 ? 1.0 : 0.0, k == 2 ? 1.0 : 0.0)
    shifted(dz) = ntuple(i -> _BR_POINT[i] + (i == 5 ? dz : 0.0), 6)
    dualq = ntuple(i -> seed(_BR_POINT[i], i == 5 ? 2 : 0), 6)
    partial(x, k) = ForwardDiff.partials(x)[k]
    none, flat = (;), (; charge=1.0, mc2=1.0e9, E0=3.0e9)
    crab(a) = ThinCrabCavitySpec(394.0e6; strengthX=(a,), phase=(0.31,))
    ring(a) = ThinRFCavitySpec(394.0e6; strength=a, gamma0=3.0, phase=0.31, L=0.625)
    station(a) = ThinAcceleratingCavitySpec(394.0e6; strength=a, gamma0=3.0, phase=0.31)
    thick(a) = RFCavitySpec(; L=0.5, frequency=394.0e6, strength=a, gamma0=3.0)
    every = (none, flat, (; reference=_BR_LOW))
    for (cavity, kws) in ((crab, every), (thick, every), (ring, (none,)), (station, (none,)))
        bare = _br_pass(cavity(seed(s, 1)), nothing; q=dualq)
        for kw in kws
            at(a, dz) = _br_pass(cavity(a), kw; q=shifted(dz)).exit
            value = at(s, 0.0)
            @test value === _br_pass(cavity(s), nothing).exit             # the numeric control
            slopes = ((at(s + h, 0.0) .- at(s - h, 0.0)) ./ 2h, (at(s, h) .- at(s, -h)) ./ 2h)
            dual = _br_pass(cavity(seed(s, 1)), kw; q=dualq)
            @test dual.exit === bare.exit && dual.task.next_turn[] == 1
            @test maximum(abs.(ForwardDiff.value.(dual.exit) .- value)) <= 16eps(Float64)
            for k in 1:2
                @test maximum(abs, slopes[k]) > 1.0e-3        # a lost derivative misses by this, not by 1e-10
                @test maximum(abs.(partial.(dual.exit, k) .- slopes[k])) <= 1.0e-10
            end
            # A second derivative, and a zero outer partial around an active inner one.
            for a in (ForwardDiff.Dual(ForwardDiff.Dual(s, 1.0), 1.0), ForwardDiff.Dual(ForwardDiff.Dual(s, 1.0), 0.0))
                @test _br_pass(cavity(a), kw).exit === _br_pass(cavity(a), nothing).exit
            end
        end
    end
end

@testset "Beam reference: a strong beam's derived kick and the line's compile key read a dual beam's factors as they read a numeric beam's" begin
    # The factors' one consumer: the kick is proportional to the strong bunch's population and to 1 / E0, so its
    # derivative in the population checks every factor it multiplies.
    strong(q) = GaussianStrongBeamSpec{typeof(q)}(; charge=-1.0, npart=1.7203e9 * (1 + q), beta=(0.55, 0.056),
                                                  sigma=(95.0e-6, 8.5e-6), ns=3, sigz=0.007)
    point = (1.0e-4, 2.0e-5, -3.0e-5, -1.0e-5, 0.004, 1.0e-4)
    physics(E0) = (; reference=ReferenceParticle(; charge=1.0, mc2=1.0e9, E0), npart=0.6881e11)
    h = 2.0^-10
    function agrees(exit, E0)
        value, plus, minus = (_br_pass(strong(x), physics(E0); q=point).exit for x in (0.0, h, -h))
        slope = (plus .- minus) ./ 2h
        @test abs(slope[2]) > 1.0e-6
        @test maximum(abs.(ForwardDiff.value.(exit) .- value)) <= 16eps(1.0e-4)
        @test maximum(abs.(only.(ForwardDiff.partials.(exit)) .- slope)) <= 1.0e-12
        return slope[2]
    end
    spec = strong(ForwardDiff.Dual(0.0, 1.0))
    first_pass = _br_pass(spec, physics(3.0e9); q=point)
    low = agrees(first_pass.exit, 3.0e9)
    task, cached = first_pass.task, first_pass.task.runtime_entries_cache[]
    again(E0) = ((rep, beam) = _br_carrier(Octopus.numeric_type(spec), physics(E0); q=point);
                 execute!(task, beam; turns=1); map(only, coordinate_arrays(rep)))
    @test again(3.0e9) === first_pass.exit && task.runtime_entries_cache[] === cached
    high = agrees(again(6.0e9), 6.0e9)
    @test task.runtime_entries_cache[] !== cached && 0.45 < high / low < 0.55      # a stale kick would give 1
    # Under a program each turn hands the kick that turn's reference energy.
    @knob br_dual.E0 = TurnProgram([3.0e9, 6.0e9, 6.0e9])
    program = ReferenceParticle(; charge=1.0, mc2=1.0e9, E0=@knob_expr(br_dual.E0))
    function programmed(::Type{T}) where {T}
        rep, beam = _br_carrier(T, physics(3.0e9); q=point)
        execute!(TrackingTask((strong(zero(T)),); reference_program=program), beam; turns=2)
        @test beam.reference.E0 === 6.0e9
        return map(only, coordinate_arrays(rep))
    end
    dual, plain = programmed(typeof(spec.charge)), programmed(Float64)
    @test ForwardDiff.value.(dual) === plain && all(x -> iszero(only(ForwardDiff.partials(x))), dual)
end

@testset "Beam reference: a derivative that moves an accelerating cavity's exit energy is refused through a referenced Beam before tracking, and the named remedy keeps it" begin
    d(x) = ForwardDiff.Dual(x, 1.0)
    h = 2.0^-18
    station(; strength=0.01, gamma0=3.0, phase=0.31) = ThinAcceleratingCavitySpec(394.0e6; strength, gamma0, phase)
    volts(v; kw...) = ThinAcceleratingCavitySpec(394.0e6; voltage=v, phase=0.31, kw...)
    drive = TurnValue([0.31]; nominal=0.19, name="phase")
    # Each row: the seeded spec, the remedy's spec (the cavity with a reference of its own) and the numeric one.
    rows = (
        (station(strength=d(0.01)), station(strength=d(0.01)), x -> station(strength=0.01 + x)),
        (station(strength=d(0.01), phase=drive), station(strength=d(0.01), phase=drive), x -> station(strength=0.01 + x)),
        (station(phase=d(0.31)), station(phase=d(0.31)), x -> station(phase=0.31 + x)),
        (station(gamma0=d(3.0)), station(gamma0=d(3.0)), x -> station(gamma0=3.0 + x)),
        (volts(1.0e7 * d(1.0)), volts(1.0e7 * d(1.0); reference=_BR_LOW), x -> volts(1.0e7 * (1.0 + x); reference=_BR_LOW)),
    )
    for (spec, remedy, numeric) in rows
        rep, beam = _br_carrier(Octopus.numeric_type(spec), (; reference=_BR_LOW))
        before = map(copy, coordinate_arrays(rep))
        task = TrackingTask((spec,))
        m = _br_msg(() -> execute!(task, beam; turns=1))
        @test occursin("a Beam's reference stores as a plain number", m) && occursin("track the Phase6DRep, or a Beam", m) &&
              occursin("Every cavity then declares its own reference", m)
        @test map(only, coordinate_arrays(rep)) === map(only, before)
        @test beam.reference === _BR_LOW && task.next_turn[] == 0
        # The remedy, both spellings: the representation, and a Beam built with no reference.
        slope = (_br_pass(numeric(h), nothing).exit .- _br_pass(numeric(-h), nothing).exit) ./ 2h
        @test maximum(abs, slope) > 1.0e-4                    # the weakest, gamma0's, is 1.4e-4
        for kw in (nothing, (;))
            exit = _br_pass(remedy, kw).exit
            @test maximum(abs.(only.(ForwardDiff.partials.(exit)) .- slope)) <= 1.0e-10
        end
    end
    # The compile key holds the reference: a line this task compiled for a bare pass is not reused for the beam.
    spec = station(strength=d(0.01))
    task = TrackingTask((spec,))
    execute!(task, first(_br_carrier(Octopus.numeric_type(spec), nothing)); turns=1)
    rep, beam = _br_carrier(Octopus.numeric_type(spec), (; reference=_BR_LOW))
    @test_throws "a Beam's reference stores as a plain number" execute!(task, beam; turns=1, start_turn=0)
    @test map(ForwardDiff.value ∘ only, coordinate_arrays(rep)) === _BR_POINT && task.next_turn[] == 1
    # A partial hidden behind a zero outer one is still a derivative.
    hidden = ForwardDiff.Dual(d(0.01), zero(d(0.01)))
    @test_throws "a Beam's reference stores as a plain number" _br_pass(station(strength=hidden), (; reference=_BR_LOW))
    # The seed decides and not the point: a phase at the crest, a station switched off, and one that only the nominal
    # switches off. The flat keywords make a reference too.
    off = TurnValue([0.01]; nominal=0.0, name="strength")
    for spec in (station(phase=d(0.0)), station(strength=0.0, phase=d(0.31)), station(strength=off, phase=d(0.31))),
        kw in ((; reference=_BR_LOW), (; charge=1.0, mc2=1.0e9, E0=3.0e9))
        rep, beam = _br_carrier(Octopus.numeric_type(spec), kw)
        @test_throws "a Beam's reference stores as a plain number" execute!(TrackingTask((spec,)), beam; turns=1)
        @test map(ForwardDiff.value ∘ only, coordinate_arrays(rep)) === _BR_POINT
    end
end

@testset "Beam reference: the remedy for a seeded accelerating cavity keeps the kick of a strong beam and of a collision behind it" begin
    # Behind the cavity the kick falls as 1 / E0. The remedy has no beam reference, so the kick scale is explicit and
    # must follow the exit. A plain one gives the same values and misses the derivative.
    s, h = 0.01, 2.0^-18
    d = ForwardDiff.Dual(s, 1.0)
    T = typeof(d)
    fixed = ForwardDiff.Dual(s, 0.0)
    drive = TurnValue([0.31]; nominal=0.31, name="phase")
    partials(x) = map(y -> only(ForwardDiff.partials(y)), x)
    values(x) = map(ForwardDiff.value, x)
    refused = "explicit kick scale formed with the gamma at its place"
    station(a, phase=0.31) = ThinAcceleratingCavitySpec(394.0e6; strength=a, gamma0=3.0, phase)
    exit_gamma(a) = compile_runtime(station(a)).gamma1
    proton = ReferenceParticle(; charge=1.0, mc2=1.0e9, E0=3.0e9)
    # A strong beam, then a ring cavity on the exit energy.
    point = (1.0e-4, 2.0e-5, -3.0e-5, -1.0e-5, 0.004, 1.0e-4)
    weak, charge, npart = 0.6881e11, -1.0, 1.7203e12
    optics = (beta=(0.55, 0.056), sigma=(95.0e-6, 8.5e-6), ns=3, sigz=0.007)
    physics(a, phase=0.31) = (station(a, phase), GaussianStrongBeamSpec{typeof(a)}(; charge, npart, optics...),
                              ThinRFCavitySpec(394.0e6; strength=a, gamma0=exit_gamma(a), phase=0.2))
    scale(g) = proton.charge * charge * npart * proton.r0 / g
    explicit(a, g, phase=0.31) = (station(a, phase), GaussianStrongBeamSpec{typeof(a)}(; kbb=scale(g), klum=npart * weak, optics...),
                                  ThinRFCavitySpec(394.0e6; strength=a, gamma0=exit_gamma(a), phase=0.2))
    function track(line, kw)
        rep, obj = _br_carrier(promote_type(map(numeric_type, line)...), kw; q=point)
        m = _br_msg(() -> execute!(TrackingTask(line), obj; turns=1))
        return m == "ACCEPTED" ? map(only, coordinate_arrays(rep)) : (@test values(map(only, coordinate_arrays(rep))) === point; m)
    end
    beam = (; reference=proton, npart=weak)
    value = track(physics(s), beam)
    slope = (track(physics(s + h), beam) .- track(physics(s - h), beam)) ./ 2h
    for phase in (0.31, drive)
        @test occursin(refused, track(physics(d, phase), beam))
        for kw in (nothing, (;))
            follows = track(explicit(d, exit_gamma(d), phase), kw)
            plain = track(explicit(d, ForwardDiff.value(exit_gamma(d)), phase), kw)
            @test maximum(abs.(values(follows) .- value)) <= 16eps(1.0e-2) && values(plain) === values(follows)
            @test maximum(abs.(partials(follows) .- slope)) <= 1.0e-10
            @test abs(partials(plain)[2] - slope[2]) > 1.0e-4
        end
    end
    # A seeded entrance reference moves the kick before the cavity as well. A voltage takes the beam's charge and mc2.
    electron = ReferenceParticle(; charge=-1.0, mc2=1.0e9, E0=3.0e9)
    at(g) = (; reference=ReferenceParticle(; charge=-1.0, mc2=1.0e9, E0=g * 1.0e9), npart=weak)
    entry(g) = ThinAcceleratingCavitySpec(394.0e6; strength=s, gamma0=g, phase=0.31)
    given(g) = (GaussianStrongBeamSpec(; charge, npart, optics...), entry(g), ThinRFCavitySpec(394.0e6; voltage=1.0e7, phase=0.2))
    function written(g, kick=g; kw...)
        V, behind = typeof(g), compile_runtime(entry(g)).gamma1
        return (GaussianStrongBeamSpec{V}(; kbb=-scale(kick), klum=npart * weak, optics...), entry(g),
                ThinRFCavitySpec{V}(394.0e6; voltage=1.0e7, phase=0.2, e0=behind * 1.0e9, mc2=1.0e9, kw...))
    end
    g = ForwardDiff.Dual(3.0, 1.0)
    value = track(given(3.0), at(3.0))
    slope = (track(given(3.0 + h), at(3.0 + h)) .- track(given(3.0 - h), at(3.0 - h))) ./ 2h
    @test occursin(refused, track(written(g; charge=-1.0), at(3.0)))
    follows, plain = track(written(g; charge=-1.0), nothing), track(written(g, 3.0; charge=-1.0), nothing)
    @test maximum(abs.(values(follows) .- value)) <= 16eps(1.0e-2) && values(plain) === values(follows)
    @test maximum(abs.(partials(follows) .- slope)) <= 1.0e-10
    @test abs(partials(plain)[2] - slope[2]) > 1.0e-3
    @test abs(values(track(written(g), nothing))[6] - value[6]) > 1.0e-3      # the default charge is 1
    # A collision in a StrongStrongTask. Its energy behind the station is read on every turn.
    slicing = LongitudinalSlicing(3; method=:equal_count)
    start(k) = [(k == 5 ? 1.0e-2 : 1.0e-4) * sin(0.7i * k + k) for i in 1:32]
    function collide(a, solver; refs=(proton, electron), phase=0.31)
        V = typeof(a)
        reps = ntuple(_ -> Phase6DRep((V.(start(k)) for k in 1:6)...), 2)
        pair = ntuple(i -> refs === nothing ? Beam(reps[i], CPUThreadsBackend; npart=1.0e12) :
                           Beam(reps[i], CPUThreadsBackend; reference=refs[i], npart=1.0e12), 2)
        ip = StrongStrongCollision(:ip; poisson_solver=solver)
        task = StrongStrongTask((station(a, phase), ip), (ip,))
        audit = Ref{Any}(nothing)
        m = _br_msg(() -> (audit[] = with_execution_audit(() -> execute!(task, pair...; turns=1))))
        x = reduce(vcat, (reduce(vcat, coordinate_arrays(r)) for r in reps))
        m == "ACCEPTED" || return (; m, x)
        hit = only(r.values for r in execution_receipts(audit[]) if r.consumer === :strong_strong_collision)
        return (; m, x, E0=hit.E0_1, reference=pair[1].reference)
    end
    derived = GaussianPoissonSolver(; slicing)
    numeric = collide(s, derived)
    slope = (collide(s + h, derived).x .- collide(s - h, derived).x) ./ 2h
    @test numeric.E0 === numeric.reference.E0 && numeric.E0 > 3.02e9
    for phase in (0.31, drive)
        reached = collide(fixed, derived; phase)
        @test reached.E0 === numeric.E0 && reached.reference.E0 === numeric.E0
        @test maximum(abs.(values(reached.x) .- numeric.x)) <= 16eps(1.0e-2) && all(iszero, partials(reached.x))
        stopped = collide(d, derived; phase)
        @test occursin(refused, stopped.m) && values(stopped.x) == repeat(reduce(vcat, map(start, 1:6)), 2)
    end
    k1(g) = proton.charge * electron.charge * proton.r0 * 1.0e12 / g
    k2 = proton.charge * electron.charge * electron.r0 * 1.0e12 / 3.0
    explicit_solver(g) = GaussianPoissonSolver{T}(; slicing, kbb1=k1(g), kbb2=k2)
    follows = collide(d, explicit_solver(exit_gamma(d)); refs=nothing)
    plain = collide(d, explicit_solver(ForwardDiff.value(exit_gamma(d))); refs=nothing)
    @test maximum(abs, slope) > 1.0e-3
    @test maximum(abs.(values(follows.x) .- numeric.x)) <= 16eps(1.0e-2) && values(plain.x) == values(follows.x)
    @test maximum(abs.(partials(follows.x) .- slope)) <= 1.0e-9
    @test maximum(abs.(partials(plain.x) .- slope)) > 1.0e-3
end

@testset "Beam reference: a thin cavity checked against the beam's reference keeps the derivatives of dual coordinates, static and live phase" begin
    # A referenced beam is the entry link of the cavity reference chain, so one thin cavity runs that check too.
    s, h = 0.01, 2.0^-18
    seed(x, k) = ForwardDiff.Dual(x, k == 1 ? 1.0 : 0.0, k == 2 ? 1.0 : 0.0)
    shifted(dz) = ntuple(i -> _BR_POINT[i] + (i == 5 ? dz : 0.0), 6)
    dualq = ntuple(i -> seed(_BR_POINT[i], i == 5 ? 2 : 0), 6)
    kw = (; reference=_BR_LOW)
    for (ctor, k0) in ((ThinRFCavitySpec, 1), (ThinAcceleratingCavitySpec, 0)),
        phase in (0.31, TurnValue([0.31]; nominal=0.19, name="phase"))
        # The accelerating cavity's strength is dual with zero partials: seeded, it is refused above.
        cavity(a) = ctor(394.0e6; strength=a, gamma0=3.0, phase)
        at(a, dz) = _br_pass(cavity(a), kw; q=shifted(dz))
        numeric = at(s, 0.0)
        dual = _br_pass(cavity(seed(s, k0)), kw; q=dualq)
        @test dual.exit === _br_pass(cavity(seed(s, k0)), nothing; q=dualq).exit
        @test maximum(abs.(ForwardDiff.value.(dual.exit) .- numeric.exit)) <= 16eps(Float64)
        @test dual.obj.reference.E0 === numeric.obj.reference.E0
        @test (dual.obj.reference === _BR_LOW) == (ctor === ThinRFCavitySpec)
        slopes = ((at(s + h, 0.0).exit .- at(s - h, 0.0).exit) ./ 2h, (at(s, h).exit .- at(s, -h).exit) ./ 2h)
        for k in (k0 == 1 ? (1, 2) : (2,))
            @test maximum(abs, slopes[k]) > 1.0e-3
            @test maximum(abs.(map(x -> ForwardDiff.partials(x)[k], dual.exit) .- slopes[k])) <= 1.0e-10
        end
    end
    # A strong beam behind the station reads the exit energy, compiled and live, in the dual type as in Float64.
    for phase in (0.31, TurnValue([0.31]; nominal=0.19, name="phase"))
        function exits(::Type{T}) where {T}
            strong = GaussianStrongBeamSpec{T}(; charge=-1.0, npart=1.7203e12, beta=(0.55, 0.056), sigma=(95.0e-6, 8.5e-6),
                                               ns=3, sigz=0.007)
            rep, beam = _br_carrier(T, (; reference=_BR_LOW, npart=0.6881e11); q=(1.0e-4, 2.0e-5, -3.0e-5, -1.0e-5, 0.004, 1.0e-4))
            execute!(TrackingTask((ThinAcceleratingCavitySpec{T}(394.0e6; strength=0.1, gamma0=3.0, phase), strong)), beam; turns=1)
            return map(only, coordinate_arrays(rep))
        end
        dual, plain = exits(ForwardDiff.Dual{Nothing,Float64,1}), exits(Float64)
        @test maximum(abs.(ForwardDiff.value.(dual) .- plain)) <= 16eps(1.0e-2)
        @test all(x -> iszero(only(ForwardDiff.partials(x))), dual)
    end
end

@testset "Beam reference: the derived scalars allocate nothing, for every spelling and both coordinate types" begin
    # Plan 2.3, V3: derived at each read from the record, an isbits value, no stored copy and no allocation.
    ref = ReferenceParticle(:proton; E0=275.0e9)
    for T in (Float32, Float64)
        for (spelling, b) in ((:reference, Beam(_br_rep(8; T), CPUThreadsBackend; reference=ref, npart=1.0e11)),
                              (:flat, Beam(_br_rep(8; T), CPUThreadsBackend; charge=1, mc2=PMASS_EV, E0=275.0e9)),
                              (:none, Beam(_br_rep(8; T), CPUThreadsBackend)))
            _br_scalars_bytes(b)                                            # warm
            @testset let T = T, spelling = spelling
                @test _br_scalars_bytes(b) == 0
            end
        end
    end
end

# API migration stage 4C-1 (plan 2.7; rulings 13 and 16, D4-15): a `ReferenceParticle` is built-in saved
# machine data, so a design reference can live in `Machine.data` before the lattice stops carrying one. The
# saved table holds `charge`, `mc2`, the typed `energy_key` and its `energy` (a number or a knob expression,
# by the lattice codec's rules) and `knob_roots`, the declared roots the energy's knobs sit under (the root
# provenance), re-checked on reading. Unfixed (ad539e9) `machine_toml` refused every such value: "needs a
# registered machine-data codec".
_br_saved_refs(x) = x isa AbstractDict ? (get(x, "type", nothing) == "ReferenceParticle" ? Any[x] :
                                         reduce(vcat, (_br_saved_refs(v) for v in values(x)); init=Any[])) :
                    x isa AbstractVector ? reduce(vcat, (_br_saved_refs(v) for v in x); init=Any[]) : Any[]

@testset "Beam reference: a ReferenceParticle is saved machine data, its typed key and value, a knob energy as a tree and its knob roots round-tripping through every reader" begin
    @knob br4c.E0 = 275.0e9
    @knob br4c.half = 137.5e9
    refs = Dict{Symbol,Any}(:E0 => ReferenceParticle(:proton; E0=275.0e9),
                            :p0c => ReferenceParticle(:proton; p0c=274.99e9),
                            :gamma0 => ReferenceParticle(:electron; gamma0=19569.5),
                            :brho => ReferenceParticle(; charge=79.0, mc2=183.47e9, brho=831.0),
                            :knob => ReferenceParticle(:proton; E0=@knob_expr(br4c.E0)),
                            :compound => ReferenceParticle(:proton; E0=@knob_expr(2 * br4c.half)))
    lat = Lattice(BeamLine("BR4C", DriftSpec(L=1.0)); knob_root=:br4c)
    data = Dict(:design_references => refs, :pair => (refs[:E0], refs[:knob]),
                :named => (design=refs[:p0c], ramp=refs[:compound]),
                :typed => Dict(:A => refs[:E0], :B => refs[:p0c]))
    m = Machine("BR4C_M"; lattices=(lat,), data=data)
    text = machine_toml(m)
    back = parse_machine(text)
    @test back == m && isempty(machine_diff(m, back))
    got = back.data[:design_references]
    for k in sort!(collect(keys(refs)))
        @testset let key = k
            a, b = refs[k], got[k]
            @test a == b && typeof(a) === typeof(b) && a.energy_key === b.energy_key
            if a isa ReferenceParticle{Float64}
                @test all(f -> getfield(a, f) === getfield(b, f), fieldnames(ReferenceParticle))   # every bit
            else
                @test string(reference_energy(a)) == string(reference_energy(b))                    # the same tree
                @test all(f -> Octopus._resolve_knob_param(getfield(a, f)) === Octopus._resolve_knob_param(getfield(b, f)),
                          (:E0, :p0c, :gamma0, :beta0, :brho))
            end
        end
    end
    @test got[:p0c].energy_key === :p0c && got[:p0c].p0c === 274.99e9
    @test back.data[:typed] isa Dict{Symbol,ReferenceParticle{Float64}} && back.data[:typed] == data[:typed]
    @test back.data[:pair] == data[:pair] && back.data[:named] == data[:named]
    # the root provenance: the declared roots a knob energy reads, none for a number
    saved = _br_saved_refs(Octopus.TOML.parse(text)["data"])
    @test length(saved) == 12
    @test sort!([(s["energy_key"], s["knob_roots"]) for s in saved if s["energy"] isa AbstractDict]) ==
          [("E0", ["br4c"]), ("E0", ["br4c"]), ("E0", ["br4c"]), ("E0", ["br4c"])]
    @test all(s -> s["knob_roots"] == String[] || s["energy"] isa AbstractDict, saved)
    # the files: a whole snapshot, and a split bundle (its entry file includes the lattice fragments)
    mktempdir() do dir
        whole, parts = joinpath(dir, "br4c.toml"), joinpath(dir, "br4c_split.toml")
        write_machine(whole, m)
        write_machine(parts, m; split=:lattice)
        @test read_machine(whole) == m && read_machine(parts) == m
        @test haskey(Octopus.TOML.parsefile(parts), "include")
    end
    # the knob still drives the read-back reference
    set_knob!("br4c.E0", 100.0e9)
    @test Octopus._resolve_knob_param(got[:knob].E0) === 100.0e9
    set_knob!("br4c.E0", 275.0e9)
end

@testset "Beam reference: a saved ReferenceParticle is refused by name: a knob under no declared root on writing, a knob outside its recorded roots or a recorded root the machine does not declare on reading, a missing, unknown or second energy key" begin
    @knob br4c_k.E0 = 100.0e9
    @knob br4c_o.E0 = 100.0e9
    lat = Lattice(BeamLine("BR4CK", DriftSpec(L=1.0)); knob_root=:br4c_k)
    ref = ReferenceParticle(:proton; E0=@knob_expr(br4c_k.E0))
    msg(f) = try f(); "ACCEPTED" catch e; sprint(showerror, e) end
    text = machine_toml(Machine("BR4CK_M"; lattices=(lat,), data=Dict(:r => ref, :n => ReferenceParticle(:proton; E0=250.0e9))))
    @test parse_machine(text).data[:r] == ref
    # writing: the energy reads a knob under none of the machine's or its lattices' roots (the lattice's D7 rule)
    w = msg(() -> machine_toml(Machine("BR4CK_M"; lattices=(lat,), data=Dict(:r => ReferenceParticle(:proton; E0=@knob_expr(br4c_o.E0))))))
    @test occursin("br4c_o.E0", w) && occursin("br4c_k", w) && occursin("knob root", w) && occursin("data", w)
    # reading: an edited saved table
    edited(f) = (doc = Octopus.TOML.parse(text); f(doc["data"]["r"]); msg(() -> parse_machine(sprint(Octopus.TOML.print, doc))))
    @test edited(t -> nothing) == "ACCEPTED"                    # the control: re-printed unedited, it reads
    m1 = edited(t -> (t["knob_roots"] = String[]))
    @test occursin("br4c_k.E0", m1) && occursin("recorded", m1) && occursin("data.r", m1)
    m2 = edited(t -> push!(t["knob_roots"], "br4c_nowhere"))
    @test occursin("br4c_nowhere", m2) && occursin("declare", m2) && occursin("data.r", m2)
    m3 = edited(t -> delete!(t, "energy_key"))
    @test occursin("energy_key", m3) && occursin("data.r", m3) && m3 != "ACCEPTED"
    m4 = edited(t -> (t["E0"] = 1.0e11))
    @test occursin("unknown", m4) && occursin("E0", m4)
    m5 = edited(t -> (t["comment"] = "x"))
    @test occursin("unknown", m5) && occursin("comment", m5)
    m6 = edited(t -> (t["energy_key"] = "Ek"))
    @test occursin("Ek", m6) && occursin("E0, p0c, gamma0", m6)
    numeric(f) = (doc = Octopus.TOML.parse(text); f(doc["data"]["n"]); msg(() -> parse_machine(sprint(Octopus.TOML.print, doc))))
    m7 = numeric(t -> (t["energy"] = 1.0))                        # an energy at rest: the record's own refusal, with the path
    @test occursin("ReferenceParticle", m7) && occursin("data.n", m7) && occursin("E0", m7)
    m8 = numeric(t -> (t["knob_roots"] = ["br4c_k"]))              # a number reads no knob: a recorded root is refused
    @test occursin("knob_roots", m8) && occursin("data.n", m8)
    # a codec cannot replace the built-in record
    @test occursin("built-in", msg(() -> register_machine_data_type!(ReferenceParticle; name="MyRef", encode=r -> (;), decode=d -> nothing)))
end

# API migration stage 4C-4 (plan 2.9; ruling 13, D4-7 to D4-10): a lattice carries no reference, so a lattice
# table has none and the writer writes format 3 only; a design reference is saved data,
# `data[:design_references][:NAME]`. A format-1 or -2 file whose lattice table carries a `reference` is refused
# unless read with `migrate_references = true`, which moves each reference unchanged into the saved design
# references. Unfixed (4C-3's tree) the writer emitted format 1 or 2 and no reader took `migrate_references`.
_br_ctx() = Octopus._TomlContext(Float64, Dict{String,Any}(), String[])
# The lattice codec's own line for a reference (`_toml_reference_table`, which the ramp's hook codec still
# writes): what a writer of format 1 or 2 put in a lattice table.
_br_old_reference_line(r) = strip(sprint(Octopus._toml_emit,
    Octopus._TomlBlock("reference" => Octopus._toml_reference_table(r, _br_ctx()))))
_br_inject_reference(text, name, r) = replace(text, "[lattices.$(name)]\n" => "[lattices.$(name)]\n$(_br_old_reference_line(r))\n")

@testset "Beam reference: a snapshot is written in format 3, its lattice tables carry no reference, and design references round-trip as saved data, standalone and in both split bundles" begin
    @knob br4d.E0 = 18.0e9
    hsr = Lattice(BeamLine("HSR", QuadrupoleSpec(; name="Q", L=0.2, k1=0.5), DriftSpec(; name="D", L=1.0)); knob_root=:br4d)
    esr = Lattice(BeamLine("ESR", DriftSpec(; name="D", L=2.0)))
    design = Dict{Symbol,Any}(:HSR => ReferenceParticle(:proton; p0c=274.99e9),
                              :ESR => ReferenceParticle(:electron; E0=@knob_expr(br4d.E0)))
    m = Machine("BR4D"; lattices=(hsr, esr), data=Dict(:design_references => design))
    text = machine_toml(m)
    @test startswith(text, "format = 3\n") && !occursin(r"^reference = "m, text) && occursin("design_references", text)
    @test startswith(machine_toml(Machine(esr)), "format = 3\n")      # no data: still format 3 (D4-10)
    back = parse_machine(text)
    @test back == m && isempty(machine_diff(m, back))
    @test back.data[:design_references][:HSR] == design[:HSR] && back.data[:design_references][:HSR].p0c === 274.99e9
    @test string(reference_energy(back.data[:design_references][:ESR])) == "br4d.E0"
    mktempdir() do dir
        for split in (:none, :lattice, :section)
            @testset let split = split
                path = joinpath(dir, "br4d_$(split).toml")
                write_machine(path, m; split=split)
                @test startswith(read(path, String), "format = 3\n")
                loaded, r = read_machine(path; receipt=true)
                @test loaded == m && isempty(machine_diff(m, loaded)) && r.format == 3 && r.migrated_references == String[]
                @test split === :none || length(r.files) > 1
                @test all(f -> !occursin(r"^reference = "m, read(f, String)), r.files)
            end
        end
        # a run artifact embeds the same format-3 text (a one-lattice machine: a task tracks one); its
        # reader takes the keyword too
        one = Machine(hsr; data=Dict(:design_references => Dict{Symbol,Any}(:HSR => design[:HSR])))
        art = joinpath(dir, "br4d.h5")
        execute!(TrackingTask(hsr; machine=one, artifact=RunArtifact(art)), _br_rep(8); turns=1)
        out = TaskOutput(art)
        @test startswith(read(out, :machine), "format = 3\n")
        @test read_machine(out) == one && read_machine(out; migrate_references=true) == one
    end
end

@testset "Beam reference: a format-1 or -2 snapshot whose lattice carries a reference is refused unless read with migrate_references = true, which moves it unchanged into data[:design_references]; format 3 refuses one by its own rule" begin
    @knob br4e.E0 = 250.0e9
    @knob br4e_out.E0 = 250.0e9
    hsr = Lattice(BeamLine("HSR", DriftSpec(; name="D", L=1.0)); knob_root=:br4e)
    esr = Lattice(BeamLine("ESR", DriftSpec(; name="D", L=2.0)))
    hsr_ref = ReferenceParticle(:proton; E0=@knob_expr(br4e.E0))
    esr_ref = ReferenceParticle(:electron; p0c=9.99e9)
    @test _br_old_reference_line(esr_ref) == "reference = { charge = -1.0, mc2 = $(EMASS_EV), p0c = 9.99e9 }"
    old3 = _br_inject_reference(_br_inject_reference(machine_toml(Machine("BR4E"; lattices=(hsr, esr))), "HSR", hsr_ref), "ESR", esr_ref)
    old1 = replace(old3, "format = 3\n" => "format = 1\n")
    with_note = machine_toml(Machine("BR4E"; lattices=(hsr, esr), data=Dict(:note => "kept")))
    old2 = replace(_br_inject_reference(_br_inject_reference(with_note, "HSR", hsr_ref), "ESR", esr_ref), "format = 3\n" => "format = 2\n")
    migrated = Machine("BR4E"; lattices=(hsr, esr), data=Dict(:design_references => Dict{Symbol,Any}(:HSR => hsr_ref, :ESR => esr_ref)))
    for (fmt, old) in ((1, old1), (2, old2))
        @testset let fmt = fmt
            m = _br_msg(() -> parse_machine(old))
            @test occursin("migrate_references = true", m) && occursin("[lattices.HSR]", m) && occursin("(format $(fmt))", m) &&
                  occursin("data[:design_references][:HSR]", m) && occursin("Nothing is migrated silently", m)
            back, r = parse_machine(old; migrate_references=true, receipt=true)
            @test r.migrated_references == ["HSR", "ESR"] && r.format == fmt
            refs = back.data[:design_references]
            @test refs isa Dict{Symbol,Any} && Set(keys(refs)) == Set([:HSR, :ESR])
            @test refs[:HSR] == hsr_ref && string(reference_energy(refs[:HSR])) == "br4e.E0"        # the tree under its key
            @test refs[:ESR] == esr_ref && refs[:ESR].energy_key === :p0c && refs[:ESR].p0c === 9.99e9 # the typed key, every bit
            @test back[:HSR] == hsr && back[:ESR] == esr
            if fmt == 1
                @test back == migrated
            else
                @test back.data[:note] == "kept" && length(back.data) == 2
            end
            again = machine_toml(back)                       # written back: format 3, the references in [data]
            @test startswith(again, "format = 3\n") && !occursin(r"^reference = "m, again)
            @test parse_machine(again) == back && isempty(machine_diff(back, parse_machine(again)))
        end
    end
    # format 3 refuses a lattice reference by its own rule, the keyword given or not
    for kw in ((;), (; migrate_references=true))
        m = _br_msg(() -> parse_machine(old3; kw...))
        @test occursin("format 3", m) && occursin("[data] design_references", m) && occursin("lattices.HSR.reference", m)
    end
    # a file that already saves design references is refused rather than merged
    clash = replace(_br_inject_reference(machine_toml(Machine("BR4E"; lattices=(hsr, esr),
        data=Dict(:design_references => Dict{Symbol,Any}(:ESR => esr_ref)))), "HSR", hsr_ref), "format = 3\n" => "format = 2\n")
    let m = _br_msg(() -> parse_machine(clash; migrate_references=true))
        @test occursin("refused rather than merged", m) && occursin("HSR", m)
    end
    # a migrated knob energy outside its lattice's roots is refused by name: the rule the lattice applied
    stray = replace(_br_inject_reference(machine_toml(Machine("BR4E_OUT"; lattices=(hsr, esr), knob_root=:br4e_out)),
                                         "ESR", ReferenceParticle(:proton; E0=@knob_expr(br4e_out.E0))), "format = 3\n" => "format = 1\n")
    let m = _br_msg(() -> parse_machine(stray; migrate_references=true))
        @test occursin("br4e_out.E0", m) && occursin("outside the lattice's knob roots (none)", m) && occursin("lattices.ESR.reference", m)
    end
    # the old codec's own refusals still run on a migrated reference (an energy at rest, two energy keys)
    let m = _br_msg(() -> parse_machine(replace(old1, "p0c = 9.99e9" => "p0c = 0.0"); migrate_references=true))
        @test occursin("lattices.ESR.reference", m) && occursin("ReferenceParticle", m)
    end
    let m = _br_msg(() -> parse_machine(replace(old1, "p0c = 9.99e9" => "p0c = 9.99e9, E0 = 1.0e10"); migrate_references=true))
        @test occursin("exactly one of", m) && occursin("lattices.ESR.reference", m)
    end
    mktempdir() do dir
        # a format-2 split bundle whose fragments carry the references migrates the same way: the include
        # walker merges the fragments into one document for the one parser
        entry = joinpath(dir, "br4e.toml")
        write_machine(entry, Machine("BR4E"; lattices=(hsr, esr)); split=:section)
        write(entry, replace(read(entry, String), "format = 3\n" => "format = 2\n"))
        hits = 0
        for (root, _, files) in walkdir(dir), f in files
            f == "lattice.toml" || continue
            p = joinpath(root, f)
            txt = read(p, String)
            name = occursin("[lattices.HSR]", txt) ? "HSR" : "ESR"
            write(p, _br_inject_reference(txt, name, name == "HSR" ? hsr_ref : esr_ref))
            hits += 1
        end
        @test hits == 2
        let m = _br_msg(() -> read_machine(entry))
            @test occursin("migrate_references = true", m) && occursin("(format 2)", m)
        end
        back, r = read_machine(entry; migrate_references=true, receipt=true)
        @test r.migrated_references == ["HSR", "ESR"] && length(r.files) > 2 && back == migrated
        # two one-lattice files, each saving its own lattice's design reference, assemble with both
        pa, pb = joinpath(dir, "a.toml"), joinpath(dir, "b.toml")
        write_machine(pa, Machine(hsr; data=Dict(:design_references => Dict{Symbol,Any}(:HSR => hsr_ref))))
        write_machine(pb, Machine(esr; data=Dict(:design_references => Dict{Symbol,Any}(:ESR => esr_ref))))
        both = read_machine(pa, pb; name="BR4E")
        @test both.data[:design_references] == Dict{Symbol,Any}(:HSR => hsr_ref, :ESR => esr_ref)
        write_machine(pb, Machine(esr; data=Dict(:design_references => Dict{Symbol,Any}(:HSR => esr_ref))))
        @test occursin("conflicting design reference :HSR", _br_msg(() -> read_machine(pa, pb; name="BR4E")))
    end
end

# Ruling 17 (D4-14): `_same_reference` (test support, `common.jl`) compares the resolved physics of two references
# spelled through different keys; its bound, 17u, is derived beside it from the rounding count of the four-key
# conversions. Measured here on the round trips: a reference typed with E0, the same physics typed with each
# derived field, over species with unit, non-unit and non-power-of-two charge and energies from just above rest
# to gamma 2e4.
@testset "Beam reference: one reference spelled through the four keys is one record per key to ==, and one physics to _same_reference within its derived bound" begin
    u = eps(Float64) / 2
    worst = Dict(:p0c => 0.0, :gamma0 => 0.0, :brho => 0.0)
    pair_worst = 0.0
    for (charge, mc2) in ((1.0, PMASS_EV), (-1.0, EMASS_EV), (79.0, 183.47e9), (-2.0, 2.0e9)),
        g in (1.0000001, 1.001, 1.3, 7.0, 293.1, 2.0e4)
        a = ReferenceParticle(; charge, mc2, E0=g * mc2)
        spelled = [k => ReferenceParticle(; charge, mc2, (k => getproperty(a, k),)...) for k in (:p0c, :gamma0, :brho)]
        for (k, b) in spelled
            worst[k] = max(worst[k], abs(b.E0 - a.E0) / (u * a.E0))
            @test _same_reference(a, b) && _same_reference(b, a) && a != b && b.energy_key === k
        end
        for (_, b1) in spelled, (_, b2) in spelled
            pair_worst = max(pair_worst, abs(b1.E0 - b2.E0) / (u * max(b1.E0, b2.E0)))
            @test _same_reference(b1, b2)
        end
    end
    # The measured worst round trips in units of u, against the derived single-trip bounds (gamma0 2u, p0c
    # 4.5u, brho 8.5u) and the pair bound 17u that `_SAME_REFERENCE_RTOL` states.
    println("same-reference round trips, worst |dE0|/(u E0): ", sort!(collect(worst); by=first), "; worst pair ", pair_worst)
    @test worst[:gamma0] <= 2 && worst[:p0c] <= 4.5 && worst[:brho] <= 8.5 && pair_worst <= 17
    @test _SAME_REFERENCE_RTOL == 17u
    # The controls: an energy two bounds away, another charge, another mass are not one physics; half a bound is.
    a = ReferenceParticle(:proton; E0=275.0e9)
    @test !_same_reference(a, ReferenceParticle(:proton; E0=275.0e9 * (1 + 2 * _SAME_REFERENCE_RTOL)))
    @test _same_reference(a, ReferenceParticle(:proton; E0=275.0e9 * (1 + _SAME_REFERENCE_RTOL / 2)))
    @test !_same_reference(a, ReferenceParticle(; charge=2.0, mc2=PMASS_EV, E0=275.0e9))
    @test !_same_reference(a, ReferenceParticle(; charge=1.0, mc2=nextfloat(PMASS_EV), E0=275.0e9))
    @knob br4f.E0 = 275.0e9
    @test occursin("numeric references", _br_msg(() -> _same_reference(a, ReferenceParticle(:proton; E0=@knob_expr(br4f.E0)))))
end

# API migration stage 4C-5 (plan 2.8; ruling 13, D4-7): the lattice's reference field and option are gone, every
# consumer having moved (the beam carries the live reference; a design reference is saved data, the ramp's run
# check reads the saved one, amendment 26). Unfixed (4C-4's tree) `Lattice(...; reference = ref)` was accepted and
# stored, and `lattice.reference` read it.
@testset "Beam reference: a Lattice carries no reference: the former option is refused by name with both remedies on every spelling, and the record, its derived copy, equality, hash and show hold none" begin
    ref = ReferenceParticle(:proton; E0=275.0e9)
    line = BeamLine("BR4G", DriftSpec(; name="D", L=1.0))
    spellings = ("adopt" => () -> Lattice(line; reference=ref),
                 "keyword line" => () -> Lattice(; line=line, reference=ref),
                 "compose" => () -> Lattice("BR4G2", DriftSpec(; L=1.0); reference=ref),
                 "nothing" => () -> Lattice(line; reference=nothing),
                 "beside the options" => () -> Lattice(line; reference=ref, knob_root=:br4g, eltype=Float64))
    for (label, f) in spellings
        @testset let label = label
            m = _br_msg(f)
            @test startswith(m, "ArgumentError: Lattice") && occursin("`reference` is no longer a lattice option", m) &&
                  occursin("Beam(...; reference = ref)", m) &&
                  occursin("Machine(lattice; data = Dict(:design_references => Dict(:NAME => ref)))", m)
        end
    end
    lat = Lattice(line; knob_root=:br4g)
    @test !(:reference in fieldnames(Lattice)) && !(:reference in propertynames(lat))
    @test occursin("reference", _br_msg(() -> lat.reference))        # no such field: refused, naming it
    @test !occursin("reference", sprint(show, lat))
    variant = with_overrides(lat, "BR4G/D" => (L=2.0,))
    @test propertynames(variant) == propertynames(lat) && variant != lat
    @test Lattice(line; knob_root=:br4g) == lat && hash(Lattice(line; knob_root=:br4g)) == hash(lat)
    # The design reference lives in the machine's saved data and round-trips there.
    m = Machine(lat; data=Dict(:design_references => Dict{Symbol,Any}(:BR4G => ref)))
    @test parse_machine(machine_toml(m)) == m && parse_machine(machine_toml(m)).data[:design_references][:BR4G] == ref
end

# The pair's correction batch (2026-12-02; S4-1 of the stage-4 review, amendment 27 of the design note): the
# ramp's run check compares the design reference the task's machine saves FOR THE LATTICE THE TASK TRACKS (the
# entry of `data[:design_references]` under the lattice's name), and a task with a lattice but no such entry
# warns once per process, naming the skipped check and the data-preserving route, since API migration stage 5
# (ruling 30) `TrackingTask(machine[:NAME]; machine = machine)` (the lattice the task tracks is its slot's), until
# then `Machine(machine[:NAME]; data = machine.data)`; a tuple task, which never had the check, stays silent.
# Unfixed (b3d8aa5) a lattice selected from a saved machine (`machine[:NAME]`, `read_lattice`) ran a ramp whose
# line is built on another knob in silence (the review's phase-2 Q2: "ACCEPTED", the knob stepped), and the
# check compared every entry the machine saved, so the data-preserving route of a machine saving one reference
# per lattice was refused on the OTHER lattice's entry.
@testset "Beam reference: the ramp's run check compares the design reference saved for the lattice the task tracks, a lattice task with none warns once naming the data-preserving route, and a tuple task stays silent" begin
    skipped(logs) = filter(l -> l.level == Base.CoreLogging.Warn &&
                                occursin("runs without its design-reference check", string(l.message)), logs)
    cpu = CPUThreadsExecutionPolicy(threads=1)
    @knob br4r.E0 = 2.5e9
    @knob br4r_o.E0 = 2.5e9
    ref = ReferenceParticle(:proton; E0=@knob_expr(br4r.E0))
    other = ReferenceParticle(:proton; E0=@knob_expr(br4r_o.E0))
    C = 100.0
    ring = Linear6DSpec(matrix=[1.0 0 0 0 0 0; 0 1.0 0 0 0 0; 0 0 1.0 0 0 0; 0 0 0 1.0 0 0;
                                0 0 0 0 1.0 -0.2 * C; 0 0 0 0 0 1.0])
    D = DriftSpec(L=C)                                 # the harmon cavities resolve their frequency against it
    program = [2.5e9, 2.6e9, 2.7e9]
    @knob br4r.E0 = TurnProgram(program)
    one() = Phase6DRep([1.0e-4], [0.0], [0.0], [0.0], [0.0], [0.0])
    # One window from turn 0 (the knob on the program's first value), its logs and its outcome.
    window(task) = (Test.collect_test_logs(() -> _br_msg(() -> execute!(task, one(); turns=1))))
    refused_for(m, name) = occursin("is not the design reference saved for lattice \"$(name)\"", m)
    # The review's scenario, in its stage-6 form: the line's cavity on the ramp's knob, the machine saving the
    # OTHER knob's reference (until API migration stage 6 the cavity sat on the other knob; the stronger guard
    # of ruling 37 now refuses that line before the design check has anything to skip, pinned below).
    cav = ThinRFCavitySpec(; harmon=1, voltage=2.0e5, phase=asin(0.5), reference=ref)
    cav_o = ThinRFCavitySpec(; harmon=1, voltage=2.0e5, phase=asin(0.5), reference=other)
    m1 = Machine(Lattice(BeamLine("BR4R", D, ring, cav); knob_root=(:br4r, :br4r_o));
                 data=Dict(:design_references => Dict{Symbol,Any}(:BR4R => other)))
    # A, the control: the machine itself refuses, naming the entry and the knob it saves.
    logs, m = window(TrackingTask(m1[:BR4R]; machine=m1, reference_program=ref, policy=cpu))
    @test refused_for(m, "BR4R") && occursin("br4r_o.E0", m) && occursin("data[:design_references][:BR4R]", m)
    @test isempty(skipped(logs))
    # B and C: the lattice selected by name, or read back alone, runs without the check and says so, once, naming
    # the lattice and the route that keeps the machine's data.
    logs, m = window(TrackingTask(m1[:BR4R]; reference_program=ref, policy=cpu))
    w = skipped(logs)
    @test m == "ACCEPTED" && length(w) == 1
    @test !isempty(w) && occursin("lattice \"BR4R\"", string(w[1].message)) &&
          occursin("TrackingTask(machine[:BR4R]; machine = machine)", string(w[1].message)) &&
          occursin("read_lattice", string(w[1].message)) && occursin("once per process", string(w[1].message))
    mktempdir() do dir
        path = joinpath(dir, "br4r.toml")
        write_machine(path, m1)
        logs, m = window(TrackingTask(read_lattice(path); reference_program=ref, policy=cpu))
        @test m == "ACCEPTED" && length(skipped(logs)) == 1
        # The data-preserving route from the file keeps the saved entry, and the check refuses the other knob.
        back = read_machine(path)
        logs, m = window(TrackingTask(back[:BR4R]; machine=back, reference_program=ref, policy=cpu))
        @test refused_for(m, "BR4R") && isempty(skipped(logs))
    end
    # Once per process: two windows in one capture leave one record (Test's logger counts maxlog per logger).
    logs, _ = Test.collect_test_logs() do
        for _ in 1:2
            _br_msg(() -> execute!(TrackingTask(m1[:BR4R]; reference_program=ref, policy=cpu), one(); turns=1))
        end
    end
    @test length(skipped(logs)) == 1
    # The data-preserving route: the wrong knob refused, the right one passes in silence, and a continued
    # window passes too (the check compares records, never a program position).
    logs, m = window(TrackingTask(m1[:BR4R]; machine=m1, reference_program=ref, policy=cpu))
    @test refused_for(m, "BR4R") && isempty(skipped(logs))
    good = Machine(Lattice(BeamLine("BR4R_GOOD", D, ring, cav); knob_root=:br4r);
                   data=Dict(:design_references => Dict{Symbol,Any}(:BR4R_GOOD => ref)))
    task = TrackingTask(good[:BR4R_GOOD]; machine=good, reference_program=ref, policy=cpu)
    logs, m = window(task)
    @test m == "ACCEPTED" && isempty(skipped(logs)) && turn_value("br4r.E0", task.next_turn[]) == program[2]
    logs, m = Test.collect_test_logs(() -> _br_msg(() -> execute!(task, one(); turns=1)))
    @test m == "ACCEPTED" && isempty(skipped(logs)) && task.next_turn[] == 2
    # A tuple task never had the check: it runs the line in silence, as before stage 4C.
    logs, m = window(TrackingTask((D, ring, cav); reference_program=ref, policy=cpu))
    @test m == "ACCEPTED" && isempty(skipped(logs))
    # The stronger guard (API migration stage 6, ruling 37; amendment 26): the cavity on the OTHER knob is refused
    # by name on a tuple task as on a lattice task, both knobs named, no warning (the refusal precedes the window).
    logs, m = window(TrackingTask((D, ring, cav_o); reference_program=ref, policy=cpu))
    @test occursin("does not depend on the reference_program's knob br4r.E0", m) && occursin("br4r_o.E0", m) &&
          isempty(skipped(logs))
    # Two lattices, one saved reference each (the Machine docstring's EIC shape, electron and proton): the proton
    # ramp on the HSR selection compares HSR's entry and runs; on the ESR selection it compares ESR's own entry and
    # is refused naming it. Unfixed, the HSR selection was refused on ESR's entry.
    electron = ReferenceParticle(:electron; E0=10.0e9)
    eic = Machine("BR4R_EIC"; lattices=(Lattice(BeamLine("BR4R_ESR", D, ring); knob_root=:br4r),
                                         Lattice(BeamLine("BR4R_HSR", D, ring, cav); knob_root=:br4r)),
                  knob_root=:br4r, data=Dict(:design_references => Dict{Symbol,Any}(:BR4R_ESR => electron, :BR4R_HSR => ref)))
    logs, m = window(TrackingTask(eic[:BR4R_HSR]; machine=eic, reference_program=ref, policy=cpu))
    @test m == "ACCEPTED" && isempty(skipped(logs))
    logs, m = window(TrackingTask(eic[:BR4R_ESR]; machine=eic, reference_program=ref, policy=cpu))
    @test refused_for(m, "BR4R_ESR") && occursin("charge -1.0", m) && !occursin("BR4R_HSR", m)
    # The two-lattice refusal names the data-preserving route beside the selection.
    m = _br_msg(() -> TrackingTask(eic; reference_program=ref, policy=cpu))
    @test occursin("machine[:BR4R_ESR]", m) && occursin("TrackingTask(machine[:BR4R_ESR]; machine = machine)", m) &&
          occursin("StrongStrongTask(machine[:BR4R_ESR], machine[:BR4R_HSR]; machine = machine)", m)
end
