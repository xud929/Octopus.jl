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
