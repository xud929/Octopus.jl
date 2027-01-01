# API migration stage 5 (docs/design/api_reference_and_task_interfaces.md, "Stage 5 Attach default
# beams and select tasks explicitly", rulings 28-35): the lattice's live `beam` slot, the tasks'
# ordered source-lattice slots, the two execution tables, the refusals before any state moves, the
# process-wide storage admission, the strong-strong per-task guard, the `machine` provenance option
# and (API migration stage 7, ruling 46) the refusal of a Machine where a line is expected, the
# Machine-taking task constructors stage 5 retired and stage 7 removed. Fixtures are small CPU lines with
# deterministic coordinates (no draw), so every comparison is bitwise.

const _TS_PROTON = ReferenceParticle(; charge=1.0, mc2=PMASS_EV, E0=275.0e9)
const _TS_ELECTRON = ReferenceParticle(; charge=-1.0, mc2=EMASS_EV, E0=10.0e9)
# Deterministic coordinates: a smooth spread scaled by `s`, distinct per coordinate.
_ts_coords(n, s, ::Type{T}) where {T} =
    ntuple(k -> T[T(s * 1.0e-4 * k * sin(0.37 * i + k)) for i in 1:n], 6)
_ts_rep(n=64, s=1.0, ::Type{T}=Float64) where {T} = Phase6DRep(_ts_coords(n, s, T)...)
_ts_beam(n=64, s=1.0, ::Type{T}=Float64; ref=_TS_PROTON) where {T} =
    Beam(_ts_rep(n, s, T), CPUThreadsBackend; reference=ref, npart=1.0e10)
_ts_bytes(b) = [copy(a) for a in coordinate_arrays(b isa Beam ? b.rep : b)]
_ts_msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end

@testset "Task selection: the lattice's beam slot admits nothing and any Beam without specializing, and only the slot is replaceable" begin
    # Ruling 28: a mutable record whose structural fields are const and whose one replaceable
    # field is typed Union{Nothing,Beam}, the UnionAll, so an empty slot cannot specialize.
    @test ismutabletype(Lattice) && isconcretetype(Lattice)
    @test fieldtype(Lattice, :beam) === Union{Nothing,Beam}
    @test all(f -> isconst(Lattice, f), (:line, :knob_roots, :eltype)) && !isconst(Lattice, :beam)
    line = BeamLine("TS_SLOT", DriftSpec(L=1.0))
    lat = Lattice(line)
    @test lat.beam === nothing && propertynames(lat) == (:name, :line, :knob_roots, :eltype, :beam)
    b64, b32 = _ts_beam(8), _ts_beam(8, 1.0, Float32)
    for b in (b64, b32, nothing, b64)
        lat.beam = b
        @test lat.beam === b
    end
    if CUDA_TESTS_ACTIVE
        bgpu = Beam(Phase6DRep(map(Octopus.CUDA.CuArray, _ts_coords(8, 1.0, Float64))...), CUDABackend;
                    reference=_TS_PROTON, npart=1.0e10)
        lat.beam = bgpu
        @test lat.beam === bgpu
        lat.beam = b64
    end
    # The builder takes the slot as an option on every spelling.
    @test Lattice(line; beam=b32).beam === b32
    @test Lattice("TS_SLOT_C", DriftSpec(L=1.0); beam=b64).beam === b64
    # Only the slot is replaceable, each refusal by name (the structural fields and the
    # forwarded name), and the slot takes a Beam or nothing: a bare representation is refused.
    for (key, value) in ((:line, line), (:knob_roots, ()), (:eltype, Float32), (:name, "X"))
        m = _ts_msg(() -> setproperty!(lat, key, value))
        @test occursin("`$(key)`", m) && occursin("fixed", m) && occursin("with_overrides", m)
    end
    @test lat.line === line && lat.beam === b64
    rep = _ts_rep(8)
    m = _ts_msg(() -> (lat.beam = rep))
    @test occursin("attach a Beam", m) && occursin("Beam(rep, backend; reference, npart)", m) && lat.beam === b64
    m = _ts_msg(() -> Lattice(line; beam=rep))
    @test occursin("attach a Beam", m)
end

@testset "Task selection: a lattice's attachment is excluded from equality, hash and snapshots, reads back as nothing, and a derived lattice starts empty" begin
    mkline(name) = BeamLine(name, DriftSpec(L=1.0), QuadrupoleSpec(; L=0.2, k1=0.5), DriftSpec(L=1.0))
    a, b = Lattice(mkline("TS_EQ")), Lattice(mkline("TS_EQ"))
    text_before = machine_toml(Machine(a))
    beam = _ts_beam(8)
    a.beam = beam
    @test a == b && hash(a) == hash(b) && Machine(a) == Machine(b) && hash(Machine(a)) == hash(Machine(b))
    @test machine_toml(Machine(a)) == text_before            # byte for byte: nothing of the beam is written
    @test parse_machine(machine_toml(Machine(a)))[:TS_EQ].beam === nothing
    mktempdir() do dir
        path = joinpath(dir, "ts_eq.toml")
        write_machine(path, a)
        @test read_lattice(path).beam === nothing && read_machine(path)[:TS_EQ].beam === nothing
        @test read_lattice(path) == a
    end
    # A derived lattice starts with nothing; the source keeps its beam (D5-15: no keyword).
    variant = with_overrides(a, QuadrupoleSpec => (kn = (0.0, 0.7),))
    @test variant.beam === nothing && a.beam === beam
    k = Lattice(mkline("TS_OTHER"))
    k.beam = _ts_beam(8, 2.0)
    m = Machine("TS_M"; lattices=(a, k))
    mv = with_overrides(m, :TS_EQ, QuadrupoleSpec => (kn = (0.0, 0.7),))
    @test mv[:TS_EQ].beam === nothing && mv[:TS_OTHER] === k && mv[:TS_OTHER].beam === k.beam
    # An unchanged lattice shared by two machines is one live object.
    m1 = Machine("TS_M1"; lattices=(a,))
    m2 = Machine("TS_M2"; lattices=(a, k))
    @test m1[:TS_EQ] === m2[:TS_EQ] === a
    other = _ts_beam(8, 3.0)
    m1[:TS_EQ].beam = other
    @test m2[:TS_EQ].beam === other
    # The record is mutable, so `===` is object identity (D5-19, ruling 28): two lattices adopting
    # one line are distinct objects of one name, which no machine can hold together, so the
    # strong-strong task built from them records no machine; one object given twice records
    # its one-lattice machine.
    L = mkline("TS_SAME")
    x, y = Lattice(L), Lattice(L)
    @test x == y && x !== y
    @test StrongStrongTask(x, y).machine === nothing
    @test StrongStrongTask(x, x).machine == Machine(x)
end

# A strong-strong pair: two lines sharing one soft-Gaussian collision marker, a Linear6D map each
# (the machine-description testsets' pair), as two lattices.
_ts_l6(b, t) = Linear6DSpec{Float64}(; beta1=b, beta2=b, alpha1=(0.0, 0.0, 0.0), alpha2=(0.0, 0.0, 0.0),
                                     dmu=2pi .* t)
function _ts_ss_lattices(n1="TS_E", n2="TS_P")
    ip = StrongStrongCollision(:ip; poisson_solver=GaussianPoissonSolver())
    return (Lattice(BeamLine(n1, ip, _ts_l6((0.55, 0.056, 12.7), (0.08, 0.14, -0.069)))),
            Lattice(BeamLine(n2, ip, _ts_l6((0.8, 0.072, 90.9), (0.228, 0.210, -0.01)))))
end
_ts_ss_beams(n=64) = (_ts_beam(n, 1.0; ref=_TS_ELECTRON), _ts_beam(n + 16, 0.8; ref=_TS_PROTON))
_ts_ws_lattice(name="TS_W") = Lattice(BeamLine(name, DriftSpec(L=1.0), QuadrupoleSpec(; L=0.2, k1=0.5), DriftSpec(L=1.0)))

@testset "Task selection: each task retains its ordered source-lattice slots, the objects it was built from, never chosen by a machine" begin
    la, lb = _ts_ss_lattices("TS_SA", "TS_SB")
    @test TrackingTask(la).source_lattice === la
    @test TrackingTask(la.line).source_lattice === nothing && TrackingTask((DriftSpec(L=1.0),)).source_lattice === nothing
    @test StrongStrongTask(la, lb).source_lattices === (la, lb)
    @test StrongStrongTask(lb, la).source_lattices === (lb, la)
    @test StrongStrongTask(la, la).source_lattices === (la, la)
    @test StrongStrongTask(la, la.line).source_lattices === (la, nothing)
    @test StrongStrongTask(la.line, la.line).source_lattices === (nothing, nothing)
    # The provenance option never selects: a machine listing the two lattices in the other order.
    m = Machine("TS_SM"; lattices=(lb, la))
    t = StrongStrongTask(la, lb; machine=m)
    @test t.source_lattices === (la, lb) && t.machine === m
    @test TrackingTask(la; machine=m).source_lattice === la && TrackingTask(la; machine=m).machine === m
end

@testset "Task selection: the machine option is provenance only, refused for a lattice it does not hold, embedded by the artifact, carried by the run-artifact receipt, and inert without them" begin
    la, lb = _ts_ss_lattices("TS_PA", "TS_PB")
    w = _ts_ws_lattice("TS_PW")
    m = Machine("TS_PM"; lattices=(la, lb, w), data=Dict(:note => "provenance"))
    # Refused by name before anything is built: a lattice the machine does not hold (an equal copy is
    # another lattice), a task without a lattice, a strong-strong slot without one, the machine twice.
    copy_w = Lattice(w.line)
    msg = _ts_msg(() -> TrackingTask(copy_w; machine=m))
    @test occursin("lattice \"TS_PW\" is not one of the machine's lattices", msg) && occursin("by identity", msg) &&
          occursin("machine[:TS_PW]", msg)
    msg = _ts_msg(() -> TrackingTask((DriftSpec(L=1.0),); machine=m))
    @test occursin("has no lattice for the machine to describe", msg)
    msg = _ts_msg(() -> StrongStrongTask(la, lb.line; machine=m))
    @test occursin("(slot 2) was built from a tuple, a vector or a bare line", msg)
    msg = _ts_msg(() -> StrongStrongTask(la, copy_w; machine=m))
    @test occursin("lattice \"TS_PW\" (slot 2) is not one of the machine's lattices", msg)
    mktempdir() do dir
        # The artifact embeds the given machine (its name, its other lattices, its data); without the option
        # the derived machine, as before; the :run_artifact_output receipt names the machine it was handed.
        for (task, expected) in ((TrackingTask(w; machine=m, artifact=joinpath(dir, "with.h5")), m),
                                 (TrackingTask(w; artifact=joinpath(dir, "without.h5")), Machine(w)))
            audit = ExecutionAudit()
            with_execution_audit(() -> execute!(task, _ts_beam(32); turns=2), audit)
            ra = only(filter(r -> r.consumer === :run_artifact_output, execution_receipts(audit))).values
            @test ra.machine == getfield(expected, :name) && ra.machine_recorded === :snapshot
            @test read_machine(TaskOutput(task.artifact.path)) == expected
        end
        b1, b2 = _ts_ss_beams()
        task = StrongStrongTask(la, lb; machine=m, artifact=joinpath(dir, "ss.h5"))
        audit = ExecutionAudit()
        with_execution_audit(() -> execute!(task, b1, b2; turns=1), audit)
        @test only(filter(r -> r.consumer === :run_artifact_output, execution_receipts(audit))).values.machine == "TS_PM"
        @test read_machine(TaskOutput(task.artifact.path)) == m
    end
    # Inactive without an artifact, a ramp and an accelerating cavity, the option's three readers (stage-5 review lead
    # S5-2): the coordinates are those of the task without it. The premise is observed at the readers: none of their
    # receipts is recorded.
    readers = (:run_artifact_output, :turn_values, :beam_references)
    x, y = _ts_beam(32), _ts_beam(32)
    audit_w = ExecutionAudit()
    with_execution_audit(() -> execute!(TrackingTask(w; machine=m), x; turns=3), audit_w)
    @test !any(r -> r.consumer in readers, execution_receipts(audit_w))
    execute!(TrackingTask(w), y; turns=3)
    @test _ts_bytes(x) == _ts_bytes(y)
    b1, b2 = _ts_ss_beams(); c1, c2 = _ts_ss_beams()
    audit_s = ExecutionAudit()
    with_execution_audit(() -> execute!(StrongStrongTask(la, lb; machine=m), b1, b2; turns=2), audit_s)
    @test !any(r -> r.consumer in readers, execution_receipts(audit_s))
    execute!(StrongStrongTask(la, lb), c1, c2; turns=2)
    @test _ts_bytes(b1) == _ts_bytes(c1) && _ts_bytes(b2) == _ts_bytes(c2)
    # Read by a line that can move its reference, with neither an artifact nor a ramp: the `:beam_references`
    # receipt's `design` is the reference the option's machine saved for the tracked lattice, `nothing` without the
    # option, and the coordinates are untouched (the receipt is non-physics, ruling 43). Both task kinds.
    ref = ReferenceParticle(; charge=-1.0, mc2=EMASS_EV, E0=1.0e9)
    # the cavity on the beam's own reference (plan step 8, the owner's answer 9: a cavity declaring another species,
    # here a positron's default charge 1 on an electron beam, is refused by name)
    acc = ThinAcceleratingCavitySpec(1.3e9; voltage=25.0e6, reference=ref)
    designs(task, beams...) = (ad = ExecutionAudit(); with_execution_audit(() -> execute!(task, beams...; turns=1), ad);
                               [r.values.design for r in execution_receipts(ad) if r.consumer === :beam_references])
    wa = Lattice(BeamLine("TS_PACC", DriftSpec(L=1.0), acc, DriftSpec(L=1.0)))
    ma = Machine(wa; data=Dict(:design_references => Dict{Symbol,Any}(:TS_PACC => ref)))
    x, y = _ts_beam(32; ref=ref), _ts_beam(32; ref=ref)
    @test designs(TrackingTask(wa; machine=ma), x) == [Octopus._ra_reference_receipt(ref)]
    @test designs(TrackingTask(wa), y) == [nothing]
    @test _ts_bytes(x) == _ts_bytes(y)
    ip = StrongStrongCollision(:ip; poisson_solver=GaussianPoissonSolver())
    sa, sb = Lattice(BeamLine("TS_PSS1", acc, ip)), Lattice(BeamLine("TS_PSS2", ip))
    ms = Machine("TS_PSSM"; lattices=(sa, sb), data=Dict(:design_references => Dict{Symbol,Any}(:TS_PSS1 => ref)))
    (p1, p2), (q1, q2) = ((_ts_beam(32; ref=ref), _ts_beam(48, 0.8)) for _ in 1:2)
    @test designs(StrongStrongTask(sa, sb; machine=ms), p1, p2) == [Octopus._ra_reference_receipt(ref)]
    @test designs(StrongStrongTask(sa, sb), q1, q2) == [nothing]
    @test _ts_bytes(p1) == _ts_bytes(q1) && _ts_bytes(p2) == _ts_bytes(q2)
    # The schema entries, one per task (ruling 30); the text names every reader, and no longer calls the option
    # inactive where the `:beam_references` receipt reads it (S5-2).
    for schema in (tracking_task_option_schema(), strong_strong_task_option_schema())
        @test schema.machine.default === nothing && schema.machine.category === :output &&
              schema.machine.consumer === :run_artifact_output
        meaning = schema.machine.meaning
        @test occursin("read_machine(out)", meaning) && occursin("reference_program", meaning) &&
              occursin(":beam_references", meaning) && occursin("accelerating cavity", meaning)
        @test !occursin("Inactive without an artifact and without a reference_program", meaning)
    end
end

# A test observer that holds a call inside tracking until released (the admission witnesses) and one
# that throws at a given turn (the release on failure).
struct _TSGate <: Octopus.AbstractBeamObserver
    arrived::Channel{Nothing}
    release::Channel{Nothing}
end
_ts_gate() = _TSGate(Channel{Nothing}(8), Channel{Nothing}(8))
Octopus.observe!(g::_TSGate, ctx, rep) = (put!(g.arrived, nothing); take!(g.release); nothing)
struct _TSFail <: Octopus.AbstractBeamObserver end
Octopus.observe!(::_TSFail, ctx, rep) = error("deliberate failure inside tracking")
_ts_empty_admission() = isempty(Octopus._ADMITTED_STORAGE) && isempty(Octopus._RESOLVED_LATTICES)
# Wait (bounded) until a held call reached the gate, or its task ended; the premise of every witness.
_ts_wait(gate, job) = (timedwait(() -> isready(gate.arrived) || istaskdone(job), 60.0; pollint=0.01);
                       isready(gate.arrived) && (take!(gate.arrived); true))

@testset "Task selection: the tracking execution table resolves the source lattice's attached beam, and an explicit beam overrides it without touching the attachment" begin
    # The design's table, verbatim: execute!(task) or execute!(task, nothing) -> the source lattice's
    # attached beam; execute!(task, new_beam) -> new_beam. Each call tracks in place and returns the beam.
    lat = _ts_ws_lattice("TS_TT")
    task = TrackingTask(lat)
    a, ref = _ts_beam(32, 1.0), _ts_beam(32, 1.0)
    lat.beam = a
    @test execute!(task; turns=2) === a                    # tracked in place: the very object
    execute!(TrackingTask(lat.line), ref; turns=2)
    @test _ts_bytes(a) == _ts_bytes(ref) && lat.beam === a
    @test execute!(task, nothing; turns=1, start_turn=0) === a
    execute!(TrackingTask(lat.line), ref; turns=1)          # the reference continues its own window
    @test _ts_bytes(a) == _ts_bytes(ref)
    b, before_a = _ts_beam(32, 2.0), _ts_bytes(a)
    @test execute!(task, b; turns=1) === b && lat.beam === a && _ts_bytes(a) == before_a
    # The coordinate-only route stays: a representation, no Beam context, attachment untouched.
    rep = _ts_rep(32, 3.0)
    @test execute!(task, rep; turns=1) === rep && lat.beam === a && _ts_bytes(a) == before_a
    @test _ts_empty_admission()
end

@testset "Task selection: the strong-strong execution table resolves each slot in order, the omitted second argument is the second default, and two explicit beams through one lattice run" begin
    la, lb = _ts_ss_lattices("TS_S1", "TS_S2")
    task = StrongStrongTask(la, lb)
    reference(b1, b2; turns=1) = (execute!(StrongStrongTask(la.line, lb.line), b1, b2; turns=turns); (b1, b2))
    # (task) and (task, nothing, nothing): both defaults, slot 1 from lattice 1, slot 2 from lattice 2.
    d1, d2 = _ts_ss_beams(); r1, r2 = _ts_ss_beams()
    la.beam, lb.beam = d1, d2
    @test execute!(task; turns=1) === (d1, d2)
    reference(r1, r2)
    @test _ts_bytes(d1) == _ts_bytes(r1) && _ts_bytes(d2) == _ts_bytes(r2)
    @test execute!(task, nothing, nothing; turns=1, start_turn=0) === (d1, d2)
    reference(r1, r2)
    @test _ts_bytes(d1) == _ts_bytes(r1) && _ts_bytes(d2) == _ts_bytes(r2)
    # (task, nothing, new) and (task, new, nothing): one default, one explicit; the attachments untouched.
    e1, e2 = _ts_ss_beams()
    keep2 = _ts_bytes(d2)
    @test execute!(task, nothing, e2; turns=1, start_turn=0) === (d1, e2)
    @test la.beam === d1 && lb.beam === d2 && _ts_bytes(d2) == keep2     # slot 2 explicit: d2 untouched
    keep1 = _ts_bytes(d1)
    @test execute!(task, e1, nothing; turns=1, start_turn=0) === (e1, d2)
    @test _ts_bytes(d1) == keep1 && _ts_bytes(d2) != keep2                 # slot 1 explicit: d1 untouched
    # The omitted second argument is the second DEFAULT, never a copy of the first (ruling 29).
    g1 = _ts_ss_beams()[1]
    @test execute!(task, g1; turns=1, start_turn=0) === (g1, d2)
    # (task, new1, new2): both explicit.
    h1, h2 = _ts_ss_beams(); k1, k2 = _ts_ss_beams()
    @test execute!(task, h1, h2; turns=1, start_turn=0) === (h1, h2)
    reference(k1, k2)
    @test _ts_bytes(h1) == _ts_bytes(k1) && _ts_bytes(h2) == _ts_bytes(k2) && la.beam === d1 && lb.beam === d2
    # Same lattice, two independent beams: legal at construction with nothing attached, and tracked as
    # the tuple spelling tracks them; one default in slot 1 beside an explicit slot 2 runs too.
    lat = _ts_ss_lattices("TS_SAME1", "TS_SAME2")[1]
    same = StrongStrongTask(lat, lat)
    @test lat.beam === nothing && same.source_lattices === (lat, lat)
    p1, p2 = _ts_ss_beams(); q1, q2 = _ts_ss_beams()
    @test execute!(same, p1, p2; turns=2) === (p1, p2)
    execute!(StrongStrongTask(lat.line, lat.line), q1, q2; turns=2)
    @test _ts_bytes(p1) == _ts_bytes(q1) && _ts_bytes(p2) == _ts_bytes(q2)
    lat.beam = p1
    @test execute!(same, nothing, p2; turns=1) === (p1, p2)
    @test _ts_empty_admission()
end

# The stage's refusal instrument (shared by the refusal testsets below, never copied): everything a refused
# call must leave as it found it (the design's list, and the strong-strong window's three earlier mutations:
# the luminosity-schedule epoch and the two timing vectors), and whether the call recorded any receipt.
_ts_state(task, beams...) = (next_turn=task.next_turn[], bytes=map(_ts_bytes, beams), refs=map(b -> b.reference, beams),
    records=task isa TrackingTask ? (task.loss_record[], task.loss_owner[]) : (map(r -> r[], task.loss_records), map(r -> r[], task.loss_owners)),
    caches=task isa TrackingTask ? (task.runtime_entries_cache[],) : (task.runtime_entries_cache1[], task.runtime_entries_cache2[]),
    times=task isa TrackingTask ? copy(task.turn_times) : (copy(task.turn_times), copy(task.pic_phase_times)),
    epoch=Octopus._LUM_SCHEDULE_EPOCH[], guard=task.execution_guard[])
_ts_same_state(x, y) = x.next_turn == y.next_turn && x.bytes == y.bytes && x.refs === y.refs &&
    all(p -> p[1] === p[2], zip(x.records, y.records)) && all(p -> p[1] === p[2], zip(x.caches, y.caches)) &&
    x.times == y.times && x.epoch == y.epoch && x.guard == y.guard
_ts_refused(f) = (audit = ExecutionAudit(); m = _ts_msg(() -> with_execution_audit(f, audit)); (m, isempty(execution_receipts(audit))))

@testset "Task selection: a missing slot, one Beam in both slots and shared coordinate storage are refused before any state, output or receipt moves, and a valid call follows" begin
    mktempdir() do dir
        # Tracking: a tuple task has no default; a lattice with nothing attached gives none.
        w = _ts_ws_lattice("TS_RW")
        art = joinpath(dir, "tracking.h5")
        tt = TrackingTask(w; artifact=art)
        b = _ts_beam(32)
        execute!(tt, b; turns=1)                                           # a prior window on file
        bytes_before = read(art)
        s0 = _ts_state(tt, b)
        m, quiet = _ts_refused(() -> execute!(tt; turns=1))
        @test occursin("lattice \"TS_RW\" has no attached beam", m) && occursin("lattice.beam = beam", m) && quiet
        @test _ts_same_state(s0, _ts_state(tt, b)) && read(art) == bytes_before && w.beam === nothing
        m, quiet = _ts_refused(() -> execute!(TrackingTask(w.line); turns=1))
        @test occursin("built from a tuple, a vector or a bare line", m) && quiet
        w.beam = b
        @test execute!(tt; turns=1) === b && tt.next_turn[] == 2                     # the valid continuation
        # Strong-strong: both slots resolved first, every missing slot named at once.
        la, lb = _ts_ss_lattices("TS_R1", "TS_R2")
        ssa = joinpath(dir, "ss.h5")
        st = StrongStrongTask(la, lb; artifact=ssa)
        b1, b2 = _ts_ss_beams()
        execute!(st, b1, b2; turns=1)
        ss_bytes = read(ssa)
        s0 = _ts_state(st, b1, b2)
        m, quiet = _ts_refused(() -> execute!(st; turns=1))
        @test occursin("slot 1: lattice \"TS_R1\" has no attached beam", m) &&
              occursin("slot 2: lattice \"TS_R2\" has no attached beam", m) && quiet
        @test _ts_same_state(s0, _ts_state(st, b1, b2)) && read(ssa) == ss_bytes
        m, quiet = _ts_refused(() -> execute!(StrongStrongTask(la.line, lb); turns=1))
        @test occursin("slot 1 has no default (line 1 was built from a tuple, a vector or a bare line)", m) && quiet
        # One Beam in both slots: two defaults of one lattice, one beam attached to two lattices, an explicit
        # beam equal to the other slot's default, two explicit.
        la.beam = b1; lb.beam = b1
        for call in (() -> execute!(st; turns=1), () -> execute!(st, nothing, b1; turns=1),
                     () -> execute!(st, b1, b1; turns=1))
            m, quiet = _ts_refused(call)
            @test occursin("are the same Beam", m) && quiet
            @test _ts_same_state(s0, _ts_state(st, b1, b2)) && read(ssa) == ss_bytes
        end
        same = StrongStrongTask(la, la)
        m, quiet = _ts_refused(() -> execute!(same; turns=1))
        @test occursin("slot 1 (lattice \"TS_R1\"'s attached beam) and slot 2 (lattice \"TS_R1\"'s attached beam) are the same Beam", m) && quiet
        # Shared storage: views of one buffer (disjoint elements, one buffer: ruling 32), a reshape, one shared
        # array of six; equal numbers in separate arrays are two beams and run.
        X = _ts_coords(64, 1.0, Float64)
        buf = [vcat(x, 0.5 .* x) for x in X]
        v1 = Beam(Phase6DRep(map(x -> view(x, 1:64), buf)...), CPUThreadsBackend; reference=_TS_ELECTRON, npart=1.0e10)
        v2 = Beam(Phase6DRep(map(x -> view(x, 65:128), buf)...), CPUThreadsBackend; reference=_TS_PROTON, npart=1.0e10)
        r2 = Beam(Phase6DRep(map(x -> reshape(view(x, 1:64), 64), buf)...), CPUThreadsBackend; reference=_TS_PROTON, npart=1.0e10)
        own = map(copy, X)
        one_shared = Beam(Phase6DRep(X[1], own[2:6]...), CPUThreadsBackend; reference=_TS_PROTON, npart=1.0e10)
        x1 = Beam(Phase6DRep(X...), CPUThreadsBackend; reference=_TS_ELECTRON, npart=1.0e10)
        for (p, q, coordinate) in ((v1, v2, "x of slot 1 with x of slot 2"), (v1, r2, "pz of slot 1 with pz of slot 2"),
                                   (x1, one_shared, "x of slot 1 with x of slot 2"))
            sp = _ts_state(st, p, q)
            m, quiet = _ts_refused(() -> execute!(st, p, q; turns=1))
            @test occursin("share coordinate storage", m) && occursin(coordinate, m) && quiet
            @test _ts_same_state(sp, _ts_state(st, p, q))
        end
        twin = Beam(Phase6DRep(map(copy, X)...), CPUThreadsBackend; reference=_TS_PROTON, npart=1.0e10)
        @test execute!(st, x1, twin; turns=1) === (x1, twin)               # equal numbers are not aliasing
        # A rank can own no slots in either beam. Independent empty
        # arrays can have equal dataids, but remain distinct owners.
        a0,b0 = ntuple(_ -> Phase6DRep(ntuple(_ -> Float64[],6)...),2)
        @test isempty(Octopus._shared_coordinates(a0,b0))
        @test length(Octopus._shared_coordinates(a0,a0)) == 6
        @test Octopus._storage_ids(view(a0.x,:)) == Octopus._storage_ids(a0.x)
        # Device storage: CUDA.jl derives a contiguous view or a reshape of a CuArray as a CuArray at a byte offset
        # into the same allocation, whose `Base.dataids` is its own (offset) pointer; one device buffer is one storage.
        if CUDA_TESTS_ACTIVE
            G = map(x -> Octopus.CUDA.CuArray(vcat(x, 0.5 .* x)), X)
            g1 = Beam(Phase6DRep(map(x -> view(x, 1:64), G)...), CUDABackend; reference=_TS_ELECTRON, npart=1.0e10)
            g2 = Beam(Phase6DRep(map(x -> view(x, 65:128), G)...), CUDABackend; reference=_TS_PROTON, npart=1.0e10)
            gbefore = map(Array, G)
            m, quiet = _ts_refused(() -> execute!(StrongStrongTask(la.line, lb.line), g1, g2; turns=1))
            @test occursin("share coordinate storage", m) && occursin("x of slot 1 with x of slot 2", m) && quiet
            @test map(Array, G) == gbefore
        else
            @test_skip "device views of one CUDA buffer are one storage (no functional CUDA device)"
        end
        @test _ts_empty_admission()
    end
end

@testset "Task selection: a replaced default keeps the task's absolute turn, and the loss record follows the beam" begin
    rid = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)
    crab = ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), phase=(WhiteNoise(1.0e-3; rng_id=rid),))
    lat = Lattice(BeamLine("TS_TURN", crab, CrabDispersionSpec(zeta1=0.1),
                           ApertureSpec(; x_limit=1.0, y_limit=1.0, name="ts_turn_ap")))
    task = TrackingTask(lat)
    a, b, bref, bzero = _ts_beam(16), _ts_beam(16, 2.0), _ts_beam(16, 2.0), _ts_beam(16, 2.0)
    lat.beam = a
    execute!(task; turns=3)
    rec_a = task.loss_record[]
    lat.beam = b
    execute!(task; turns=2)
    @test task.next_turn[] == 5
    @test task.loss_record[] !== rec_a && task.loss_owner[].value === b.rep.x && sum(Octopus.loss_counts(task.loss_record[])) == 0
    # The swapped beam ran the program's turns 3 and 4, not 0 and 1 (a fresh run from turn 0 differs).
    execute!(TrackingTask(lat.line), bref; turns=2, start_turn=3)
    execute!(TrackingTask(lat.line), bzero; turns=2)
    @test _ts_bytes(b) == _ts_bytes(bref) && _ts_bytes(b) != _ts_bytes(bzero)
    # The explicit reset is start_turn.
    c, cref = _ts_beam(16, 3.0), _ts_beam(16, 3.0)
    lat.beam = c
    execute!(task; turns=1, start_turn=0)
    execute!(TrackingTask(lat.line), cref; turns=1)
    @test _ts_bytes(c) == _ts_bytes(cref) && task.next_turn[] == 1
end

@testset "Task selection: a replaced default is refused by the particle-tune and phase-space-reset owners until cleared, with the turn, the attachment and the beam untouched" begin
    # The design's "loss/tune/reset owners" (stage-5 acceptance) on the default route; the loss owner is pinned above
    # (stage-5 review lead S5-5: no test exercised the other two; their behaviour measured sound in the review's Q5).
    # A task-held binding keyed on the first beam's storage refuses the attached replacement by name before tracking,
    # until the matching clear admits it.
    tune = Linear6DSpec(beta1=(1.0, 1.0, 1.0), dmu=(0.3, 0.4, -0.05), particle_tunes=(nux=0.21,))
    for (owner, lat, clear!, needle) in
            (("particle tunes", Lattice(BeamLine("TS_TUNE", tune)), clear_particle_tunes!,
              "particle-tune binding belongs to different coordinate storage, device or MPI partition; call clear_particle_tunes!(task) first"),
             ("phase-space reset", Lattice(BeamLine("TS_RESET", PhaseSpaceResetSpec(), HKickerSpec(hkick=0.001))),
              clear_phase_space_reset!,
              "PhaseSpaceReset reference belongs to different coordinate storage, device, name or MPI partition; call clear_phase_space_reset!(task)"))
        task = TrackingTask(lat; policy=CPUThreadsExecutionPolicy(threads=1))
        a, b = _ts_beam(16), _ts_beam(16, 2.0)
        lat.beam = a
        first_call = execute!(task; turns=1)
        turn = task.next_turn[]
        lat.beam = b
        keep = _ts_bytes(b)
        m = _ts_msg(() -> execute!(task; turns=1))
        @testset let owner = owner
            @test first_call === a && turn == 1
            @test occursin(needle, m)                                            # refused by the owner, by name
            @test task.next_turn[] == turn && lat.beam === b && _ts_bytes(b) == keep && _ts_empty_admission()
            clear!(task)
            @test execute!(task; turns=1) === b && task.next_turn[] == turn + 1 && _ts_bytes(b) != keep
            @test _ts_empty_admission()
        end
    end
end

@testset "Task selection: a swap recompiles only a line whose loss record follows the beam, keeps a spectral table at an unchanged seed, and holds the new beam to the program position" begin
    table(task) = only(Octopus._turn_plan(task).row.tables)
    crab() = ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,),
        phase=(SpectralNoise(1.0e-4, (1 / 64, 1 / 4), :flat;
                              rng_id=Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000), turns=8),))
    with_ap = Lattice(BeamLine("TS_SWAP_AP", crab(), CrabDispersionSpec(zeta1=0.1),
                               ApertureSpec(; x_limit=1.0, y_limit=1.0, name="ts_swap_ap")))
    without = Lattice(BeamLine("TS_SWAP", crab(), CrabDispersionSpec(zeta1=0.1)))
    for (lat, recompiles) in ((with_ap, true), (without, false))
        task = TrackingTask(lat)
        lat.beam = _ts_beam(16)
        execute!(task; turns=2)
        cache, t1 = task.runtime_entries_cache[], table(task)
        lat.beam = _ts_beam(16, 2.0)
        execute!(task; turns=2)
        t2 = table(task)
        @testset let line = lat.name
            @test (task.runtime_entries_cache[] !== cache) == recompiles
            @test t2.digest == t1.digest && t2 === t1
            # An 8-turn table cannot serve turns 4 to 9: the new beam is refused as the old one would be.
            lat.beam = _ts_beam(16, 3.0)
            before = (task.next_turn[], _ts_bytes(lat.beam))
            m = _ts_msg(() -> execute!(task; turns=6))
            @test occursin("covers 8 rows", m) && occursin("insufficient for 6 turns from 4", m)
            @test (task.next_turn[], _ts_bytes(lat.beam)) == before
        end
    end
end

@testset "Task selection: one process-wide admission refuses overlapping executions on shared storage and a replacement during a call, releases on every exit, and a refused caller releases nothing of the holder" begin
    @test Threads.nthreads(:default) >= 2
    gate = _ts_gate()
    lat = _ts_ws_lattice("TS_ADMIT")
    held = TrackingTask(lat; hooks=(gate,))
    other = TrackingTask(lat)                                   # shares the lattice's attachment
    lat.beam = _ts_beam(16)
    job = Threads.@spawn execute!(held; turns=1)
    @test _ts_wait(gate, job)                                   # the premise: the holder is inside tracking
    m1 = _ts_msg(() -> execute!(other; turns=1))
    @test occursin("being tracked by another execute! in progress", m1)
    view_beam = Beam(Phase6DRep(map(a -> view(a, 1:8), coordinate_arrays(lat.beam.rep))...), CPUThreadsBackend;
                     reference=_TS_PROTON, npart=1.0e10)
    @test occursin("being tracked by another execute! in progress", _ts_msg(() -> execute!(TrackingTask(lat.line), view_beam; turns=1)))
    @test _ts_msg(() -> execute!(TrackingTask(lat.line), _ts_beam(16, 2.0); turns=1)) == "ACCEPTED"   # independent storage
    @test occursin("in use by an execute! in progress", _ts_msg(() -> (lat.beam = _ts_beam(16, 3.0))))
    @test occursin("concurrently or recursively", _ts_msg(() -> execute!(held; turns=1)))   # the per-task guard first
    # The refusals released nothing of the holder: another caller is still refused.
    @test occursin("being tracked by another execute! in progress", _ts_msg(() -> execute!(other; turns=1)))
    put!(gate.release, nothing)
    @test timedwait(() -> istaskdone(job), 60.0) === :ok && !istaskfailed(job)
    @test _ts_empty_admission()
    @test _ts_msg(() -> execute!(other; turns=1)) == "ACCEPTED"
    replacement = _ts_beam(16, 3.0)
    lat.beam = replacement
    @test lat.beam === replacement
    # A failing call releases the table too, and the next call is admitted.
    failing = TrackingTask(lat; hooks=(_TSFail(),))
    @test occursin("deliberate failure inside tracking", _ts_msg(() -> execute!(failing; turns=1)))
    @test _ts_empty_admission() && execute!(other; turns=1) === replacement
end

@testset "Task selection: a StrongStrongTask cannot execute concurrently or recursively, and its held beams are admitted storage for every other task" begin
    @test Threads.nthreads(:default) >= 2
    gate = _ts_gate()
    ip = StrongStrongCollision(:ip; poisson_solver=GaussianPoissonSolver())
    l1 = Lattice(BeamLine("TS_G1", ip, _ts_l6((0.55, 0.056, 12.7), (0.08, 0.14, -0.069)), ScheduledObserver(gate)))
    l2 = Lattice(BeamLine("TS_G2", ip, _ts_l6((0.8, 0.072, 90.9), (0.228, 0.210, -0.01))))
    task = StrongStrongTask(l1, l2)
    b1, b2 = _ts_ss_beams(); c1, c2 = _ts_ss_beams()
    job = Threads.@spawn execute!(task, b1, b2; turns=1)
    @test _ts_wait(gate, job)
    # Two independent pairs on one task: the per-task guard (ruling 32), not the storage table. Run in a task
    # of its own with a bounded wait: without the guard the second call would block at the gate, which must
    # read as a failure here, not hang the suite.
    second = Threads.@spawn _ts_msg(() -> execute!(task, c1, c2; turns=1))
    second_done = timedwait(() -> istaskdone(second), 30.0) === :ok
    @test second_done && occursin("a StrongStrongTask cannot execute concurrently or recursively", fetch(second))
    # A tracking task handed the held slot-2 beam: the storage table.
    @test occursin("being tracked by another execute! in progress",
                   _ts_msg(() -> execute!(TrackingTask(_ts_ws_lattice("TS_G3")), b2; turns=1)))
    put!(gate.release, nothing)                                 # the holder
    second_done || put!(gate.release, nothing)                  # a second call held at the gate (no guard)
    @test timedwait(() -> istaskdone(job), 60.0) === :ok && !istaskfailed(job)
    timedwait(() -> istaskdone(second), 60.0)
    while isready(gate.arrived); take!(gate.arrived); end
    @test _ts_empty_admission() && task.execution_guard[] == 0
    put!(gate.release, nothing)                                 # the next call's one gate passes at once
    @test execute!(task, c1, c2; turns=1) === (c1, c2)
    isready(gate.arrived) && take!(gate.arrived)
    @test _ts_empty_admission()
end

@testset "Task selection: the default route adds no per-turn cost: its allocation slope equals the explicit route's on a heterogeneous line and on a large line" begin
    hetero = Tuple(ThinCrabCavitySpec{mod1(i, 8)}(394.0e6; strengthX=ntuple(_ -> 2.0e-3, mod1(i, 8)),
                   strengthY=ntuple(_ -> 5.0e-4, mod1(i, 8)), phase=ntuple(_ -> 0.1, mod1(i, 8))) for i in 1:40)
    large = Tuple(DriftSpec(L=0.01) for _ in 1:1024)
    for (name, elements) in (("TS_COST_HETERO", hetero), ("TS_COST_LARGE", large))
        lat = Lattice(BeamLine(name, elements...))
        task_d, task_e = TrackingTask(lat), TrackingTask(lat.line)
        bd, be = _ts_beam(8), _ts_beam(8)
        lat.beam = bd
        for _ in 1:3
            execute!(task_d; turns=1)
            execute!(task_e, be; turns=1)
        end
        run_d(n) = execute!(task_d; turns=n)
        run_e(n) = execute!(task_e, be; turns=n)
        run_d(1); run_e(1)
        # The 2026-10-16 slope form, the median of three per route: ONE route's slope varies between repetitions
        # on the large line (measured on the stage-5 tree, `stage5/slope_probe_5b3.log`: 20-44 B/turn at four
        # threads, 24 B/turn at one, out of 2-5 MB/turn), and is exact on the heterogeneous line (21216 B/turn,
        # five of five). Bound 1 kB/turn: a per-element dynamic dispatch on the 1024-entry line would add at
        # least one 16-byte box per element and turn (16 kB/turn), a per-particle one on the 40-element line
        # 40 x 8 x 16 B = 5 kB/turn. The per-call difference (the resolution, one dispatch, the admission;
        # measured 240-300 B) is bounded separately.
        slope(f) = (least_allocated(() -> f(9)) - least_allocated(() -> f(1))) / 8
        med3(g) = sort!([g() for _ in 1:3])[2]
        sd, se = med3(() -> slope(run_d)), med3(() -> slope(run_e))
        call_d, call_e = least_allocated(() -> run_d(1)), least_allocated(() -> run_e(1))
        @testset let line = name, default_slope = sd, explicit_slope = se, default_call = call_d, explicit_call = call_e
            @test abs(sd - se) <= 1024
            @test call_d - call_e < 4096
            @test typeof(task_d.runtime_entries_cache[][1]) === typeof(task_e.runtime_entries_cache[][1])
        end
    end
end

@testset "Task selection: the attached and the explicit route of one beam record the same receipts and compile the same runtime" begin
    # Ruling 34 (D5-17): no receipt names the route. One beam is drawn (its initialization receipts recorded at
    # construction, before any route exists) and copied into two Beams of the same reference and population; the
    # attached route tracks one, the explicit route the other: the execution receipts, the coordinates and the
    # compiled runtime agree.
    rid = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)
    set_global_rng!(seed=20261202, method=:philox)
    audit0, b0 = ExecutionAudit(), Ref{Any}(nothing)        # with_execution_audit returns the audit
    # Physical sizes (a unit-size draw loses particles to non-finite coordinates in the quadrupole, and NaN != NaN).
    with_execution_audit(() -> (b0[] = Beam(64, CPUThreadsBackend; rng_id=rid, beta=(1.0, 1.0, 1.0),
                                            emit=(1.0e-9, 1.0e-9, 1.0e-6), reference=_TS_PROTON, npart=1.0e10)), audit0)
    @test any(r -> r.consumer === :beam_initialization, execution_receipts(audit0))
    twin() = Beam(Phase6DRep(map(copy, coordinate_arrays(b0[].rep))...), CPUThreadsBackend; reference=_TS_PROTON, npart=1.0e10)
    ba, be = twin(), twin()
    strip(rs) = [(r.consumer, r.backend, r.values) for r in rs]
    la, le = _ts_ws_lattice("TS_ROUTE"), _ts_ws_lattice("TS_ROUTE")
    ta, te = TrackingTask(la), TrackingTask(le)
    la.beam = ba
    audit_a, audit_e = ExecutionAudit(), ExecutionAudit()
    with_execution_audit(() -> execute!(ta; turns=2), audit_a)
    with_execution_audit(() -> execute!(te, be; turns=2), audit_e)
    @test !isempty(execution_receipts(audit_a)) && strip(execution_receipts(audit_a)) == strip(execution_receipts(audit_e))
    @test all(isfinite, reduce(vcat, _ts_bytes(ba))) && _ts_bytes(ba) == _ts_bytes(be)
    @test typeof(ta.runtime_entries_cache[][1]) === typeof(te.runtime_entries_cache[][1])
end

@testset "API migration checks the number and identity of attached beams" begin
    # Exercise the driver's actual return check without running its top-level CLI.
    # Stub the task, lattices and execute! to return malformed results. The
    # execution tables above check the real producers.
    path = joinpath(_suite_dir(), "..", "..", "validation", "api_migration_preservation.jl")
    wrapper = only(u.expr for u in suite_units(read(path, String); filename=path)
                   if u.kind == :def && u.name == "preservation_execute!")
    probe = Core.eval(Module(:AttachedReturns), quote
        const ROUTE = "attached"
        mutable struct Lattice
            beam
        end
        struct TrackingTask
            source_lattice
            result
        end
        execute!(task; turns, start_turn) = task.result
        $wrapper
        function run_case(beams, result)
            task = length(beams) == 1 ? TrackingTask(Lattice(nothing), result) :
                (; source_lattices=(Lattice(nothing), Lattice(nothing)), result)
            preservation_execute!(task, beams; turns=1)
        end
    end)
    check(beams, result) = Base.invokelatest(probe, beams, result)
    a, b = [1], [2]
    @test check((a,), a) === a
    @test check((a,), (a,)) === (a,)
    @test check((a,b), (a,b)) === (a,b)
    for beams in ((a,), (a,b))
        # Include a wrong first object at the wrong length. Count must fail first.
        for result in ((), (beams..., a), (b, beams...))
            message = "route=attached beam count mismatch (got $(length(result)), expected $(length(beams)))"
            @test_throws message check(beams, result)
        end
    end
    for result in (a, (a,), (b,))
        @test_throws "route=attached beam count mismatch (got 1, expected 2)" check((a,b), result)
    end
    for (beams, result) in (((a,), copy(a)), ((a,b), (b,a)), ((a,b), (a,copy(b))))
        @test_throws "tracked other beams" check(beams, result)
    end
end

@testset "Task selection: an observer object in both lines of a strong-strong task is refused by its cause, and one per line runs" begin
    # Ruling 33 (D5-8), on the stage-5 measurement: a memory-mode BPM in a lattice used for both lines read both
    # beams into one series ([0, 0, 1, 1] over two turns), and an artifact view reached the artifact twice and was
    # refused as a duplicate name. The refusal precedes every state change, output and receipt, beside the slot and
    # aliasing refusals (stage-5 review lead S5-4, measured: it ran after the `:strong_strong_diagnostics` receipt,
    # the luminosity-schedule epoch bump, both compiles and the loss-record binding, which an aperture in the line
    # makes visible): the stage's instrument (`_ts_state`, `_ts_refused`) around every placement.
    l6 = _ts_l6((0.55, 0.056, 12.7), (0.08, 0.14, -0.069))
    ip() = StrongStrongCollision(:ip; poisson_solver=GaussianPoissonSolver())
    mk(name, observer, extra...) = Lattice(BeamLine(name, ip(), l6, ScheduledObserver(observer), extra...))
    mktempdir() do dir
        for (observer, art) in ((BPMObserver("ts_shared_bpm"; artifact=false), nothing),
                                (MomentObserver(; name="ts_shared_moments", orders=1:2), "m.h5"),
                                (CoordinateSnapshotObserver(; name="ts_shared_snap"), "s.h5"))
            same = mk("TS_OBS", observer)
            same_ap = mk("TS_OBS_AP", observer, ApertureSpec(; x_limit=1.0, y_limit=1.0, name="ts_obs_ap"))
            # One lattice in both slots, with and without an aperture; one object in two lattices; two tuple lines,
            # the object bare in one and nested in the other.
            for (placement, l1, l2) in (("one lattice", same, same), ("one lattice with an aperture", same_ap, same_ap),
                                         ("two lattices", same, mk("TS_OBS_B", observer)),
                                         ("two tuples", (ip(), l6, observer), (ip(), (l6, (observer,)))))
                path = art === nothing ? nothing : joinpath(dir, replace(placement, " " => "_") * "_" * art)
                task = StrongStrongTask(l1, l2; artifact=path)
                b1, b2 = _ts_ss_beams()
                s0 = _ts_state(task, b1, b2)
                m, quiet = _ts_refused(() -> execute!(task, b1, b2; turns=2))
                @testset let kind = nameof(typeof(observer)), placement = placement   # not `observer`: the let would shadow the object
                    @test occursin("is placed in both lines of this StrongStrongTask", m) && occursin("its own observer object", m)
                    @test quiet                                                 # no receipt
                    @test _ts_same_state(s0, _ts_state(task, b1, b2))            # no turn, byte, record, cache, timing or epoch moved
                    @test path === nothing || !ispath(path)                      # no output
                    observer isa BPMObserver && @test isempty(first(readings(observer)))      # nothing recorded
                end
            end
        end
    end
    # One object per line: two lattices, each with its own BPM, each reading its own beam.
    p, q = BPMObserver("ts_bpm_1"; artifact=false), BPMObserver("ts_bpm_2"; artifact=false)
    t = StrongStrongTask(mk("TS_OBS1", p), mk("TS_OBS2", q))
    b1, b2 = _ts_ss_beams()
    execute!(t, b1, b2; turns=2)
    @test first(readings(p)) == [0, 1] && first(readings(q)) == [0, 1]
    # The refusal reads the observers each line places, collected once at construction (`placed_observers`, through
    # `_each_placed_observer` over the lines the task holds, before any compile): that list is exactly the compiled
    # line's observers, object for object and in order, over every placement form (a lattice's placements, a bare
    # observer and a ScheduledObserver in a tuple, a nested tuple, a vector, none), and the classifier the walk mirrors
    # (`_line_entry_or_nothing`) has exactly the methods it knows, so a new placement type fails here until the walk
    # learns it. The per-call refusal allocates nothing on a long heterogeneous lattice with observers (the walk itself,
    # run per call in this batch's first version, cost 24-115 kB per `execute!`). The compiled-line refusal stays as
    # the backstop, with the one text.
    compiled(task, which) = Any[Octopus._as_scheduled_observer(o).observer
                                for o in Octopus._line_observers(Octopus._strong_strong_runtime_blocks(task, which))]
    u, v = BPMObserver("ts_walk_u"; artifact=false), MomentObserver(; name="ts_walk_v", orders=1:2)
    for (form, line) in (("lattice", Lattice(BeamLine("TS_WALK", ip(), l6, ScheduledObserver(u), DriftSpec(L=1.0), v))),
                         ("tuple", (ip(), u, l6, ScheduledObserver(v))),
                         ("nested tuple and vector", (ip(), (l6, (u,)), [ScheduledObserver(v), DriftSpec(L=1.0)])),
                         ("none", (ip(), l6)))
        task = StrongStrongTask(line, (ip(), l6))
        seen, built = task.placed_observers[1], compiled(task, 1)
        @testset let form = form
            @test length(seen) == length(built) == (form == "none" ? 0 : 2) && all(p -> p[1] === p[2], zip(seen, built))
        end
    end
    crabs = Tuple(ThinCrabCavitySpec{mod1(i, 8)}(394.0e6; strengthX=ntuple(_ -> 2.0e-3, mod1(i, 8)),
                  strengthY=ntuple(_ -> 5.0e-4, mod1(i, 8)), phase=ntuple(_ -> 0.1, mod1(i, 8))) for i in 1:40)
    bpms(tag) = Tuple(ScheduledObserver(BPMObserver("ts_walk_$(tag)_$(k)"; artifact=false)) for k in 1:4)
    long = StrongStrongTask(Lattice(BeamLine("TS_WALK_LA", ip(), crabs..., bpms("a")..., l6)),
                            Lattice(BeamLine("TS_WALK_LB", ip(), crabs..., bpms("b")..., l6)))
    measure_refusal(t) = (Octopus._refuse_shared_placed_observers(t); least_allocated(() -> Octopus._refuse_shared_placed_observers(t)))
    @testset let refusal_bytes = measure_refusal(long)
        @test map(length, long.placed_observers) == (4, 4) && refusal_bytes <= 64
    end
    @test Set(m.sig.parameters[2] for m in methods(Octopus._line_entry_or_nothing)) ==
          Set([Any, ScheduledObserver, Octopus.AbstractBeamObserver, Octopus.ScheduledAction, Octopus.AbstractBeamAction])
    shared = mk("TS_OBS_BACKSTOP", u)
    blocks = Octopus._strong_strong_runtime_blocks(StrongStrongTask(shared, shared), 1)
    @test occursin("is placed in both lines of this StrongStrongTask", _ts_msg(() -> Octopus._refuse_shared_line_observers(blocks, blocks)))
end

@testset "Task selection: a Machine where a line is expected is refused by name, nothing built, no warning (the Machine-taking task constructors removed in stage 7)" begin
    # Ruling 46 (API migration stage 7): the four spellings stage 5 retired by deprecate-and-keep are gone.
    # One refusal where every task's line input arrives (`_element_tuple(::Machine)`) covers
    # `TrackingTask(machine)` and a Machine given as a StrongStrongTask line; two stubs cover the arities
    # nothing else catches, `StrongStrongTask(machine)` and `StrongStrongTask(machine, :A, :B)`. Each names
    # both replacements and the stage, builds nothing (no task, no receipt), and warns nothing.
    la, lb = _ts_ss_lattices("TS_RM_A", "TS_RM_B")
    m2 = Machine("TS_RM"; lattices=(la, lb))
    w = _ts_ws_lattice("TS_RM_W")
    m1 = Machine("TS_RM1"; lattices=(w,))
    for (spelling, f) in (("TrackingTask(machine)", () -> TrackingTask(m1)),
                          ("TrackingTask(machine of two)", () -> TrackingTask(m2)),
                          ("TrackingTask(machine; machine)", () -> TrackingTask(m1; machine=m1)),
                          ("StrongStrongTask(machine)", () -> StrongStrongTask(m2)),
                          ("StrongStrongTask(machine of one)", () -> StrongStrongTask(m1)),
                          ("StrongStrongTask(machine, :A, :B)", () -> StrongStrongTask(m2, :TS_RM_A, :TS_RM_B)),
                          ("StrongStrongTask(machine, :A, :B; machine)", () -> StrongStrongTask(m2, :TS_RM_A, :TS_RM_B; machine=m2)),
                          ("Machine, Machine", () -> StrongStrongTask(Machine(la), Machine(lb))),
                          ("Machine, Lattice", () -> StrongStrongTask(Machine(la), lb)),
                          ("Lattice, Machine", () -> StrongStrongTask(la, Machine(lb))))
        @testset let spelling = spelling
            audit = ExecutionAudit()
            message = Ref("")          # `with_execution_audit(f, audit)` returns the audit, so the message is kept here
            logs, _ = Test.collect_test_logs(() -> with_execution_audit(() -> (message[] = _ts_msg(f)), audit))
            m = message[]
            @test startswith(m, "ArgumentError")
            @test occursin("TrackingTask(machine[:NAME]; machine = machine)", m)
            @test occursin("StrongStrongTask(machine[:A], machine[:B]; machine = machine)", m)
            @test occursin("API migration stage 7", m)
            @test occursin("TS_RM", m)                                  # the machine and its lattices named
            @test isempty(logs)                                        # no warning, deprecated or otherwise
            @test isempty(execution_receipts(audit))                   # nothing built, nothing recorded
        end
    end
    # The removed spellings have no record: the deprecation table itself left with its last entries in the API
    # cleanup (owner decision 6, 2026-12-05).
    @test !isdefined(Octopus, :_DEPRECATIONS)
    # The by-count helper under the "task admission" label went with the forms (the stage-7 review's lead U1-1,
    # the 7D correction batch): `_description_boundaries` has no `::Machine` method, a machine falling to the
    # generic `nothing` as any non-line input does, and the task path refuses a machine before the helper is
    # reached (`_element_tuple`, above). Red on the unfixed tree: the method existed and answered the one-lattice
    # machine by its count, the two-lattice one with an ArgumentError naming "task admission".
    @test which(Octopus._description_boundaries, Tuple{Machine}) === which(Octopus._description_boundaries, Tuple{Int})
    @test Octopus._description_boundaries(m2) === nothing
    @test Octopus._description_boundaries(m1) === nothing
    # A Machine inside a task's element tuple meets the stage-2 child refusal, whose second remedy names the
    # explicit selection and no longer the removed `TrackingTask(machine)` route (the review's lead U1-2).
    child = _ts_msg(() -> TrackingTask((Machine(w),)))
    @test startswith(child, "ArgumentError") && occursin("is not a child", child) && occursin("TS_RM_W", child)
    @test occursin("TrackingTask(machine[:NAME]; machine = machine)", child)
    @test !occursin("where a task takes one", child)
    # What remains: the explicit selection with the machine as provenance builds and tracks.
    t = TrackingTask(w; machine=m1)
    @test t.machine === m1 && t.source_lattice === w
    x = _ts_beam(16)
    execute!(t, x; turns=1)
    @test t.next_turn[] == 1
    s = StrongStrongTask(la, lb; machine=m2)
    @test s.machine === m2 && s.source_lattices === (la, lb)
    # The analysis convenience is not retired (the design's last sentence of the task-selection paragraph).
    @test one_turn_matrix(m1).matrix == one_turn_matrix(w).matrix
end
@testset "Task selection: configuration_report(task) resolves the default beams through the helper execute! uses, gives its refusals in the same text, and the same task executes with the beams it reported (owner decision 9b)" begin
    # Owner decision 9b (2026-12-05; the todo row "`configuration_report` of a task's default beams"):
    # `configuration_report(task)` resolves the source lattices' attached beams as `execute!(task)` does,
    # through ONE helper both call (`_with_default_beam`, `_with_strong_strong_beams`), so the report and
    # the run cannot disagree about which beam a default is or when a default is missing.
    # --- TrackingTask --------------------------------------------------------------------------------
    lat = _ts_ws_lattice("TS_CR")
    task = TrackingTask(lat)
    a = _ts_beam(32, 1.0)
    lat.beam = a
    report = configuration_report(task)
    @test isequal(report, configuration_report(task, a)) && isequal(report, configuration_report(task, a.rep))
    @test lat.beam === a && _ts_empty_admission()                     # resolved, then released
    seen = Ref{Any}(nothing)
    Octopus._with_default_beam(b -> (seen[] = b), task)
    @test seen[] === a                                                 # the helper's beam is the report's
    # The executing pin: the same task, given nothing, tracks the beam the report described.
    ref = _ts_beam(32, 1.0)
    @test execute!(task; turns=2) === a
    execute!(TrackingTask(lat.line), ref; turns=2)
    @test _ts_bytes(a) == _ts_bytes(ref) && _ts_bytes(a) != _ts_bytes(_ts_beam(32, 1.0))
    # The refusals: a lattice with nothing attached, a task built from a bare line; one text each.
    w = _ts_ws_lattice("TS_CRW")
    for (label, t, words) in (("no attached beam", TrackingTask(w), "lattice \"TS_CRW\" has no attached beam"),
                              ("bare line", TrackingTask(w.line), "built from a tuple, a vector or a bare line"))
        m_exec, m_report = _ts_msg(() -> execute!(t; turns=1)), _ts_msg(() -> configuration_report(t))
        @testset let refusal = label
            @test m_report == m_exec
            @test startswith(m_report, "ArgumentError: ") && occursin(words, m_report)
            @test occursin("configuration_report(task, beam)", m_report) && occursin("execute!(task, beam)", m_report)
        end
    end
    @test w.beam === nothing && _ts_empty_admission()
    # --- StrongStrongTask ----------------------------------------------------------------------------
    la, lb = _ts_ss_lattices("TS_CR1", "TS_CR2")
    st = StrongStrongTask(la, lb)
    d1, d2 = _ts_ss_beams()
    la.beam, lb.beam = d1, d2
    ss_report = configuration_report(st)
    @test isequal(ss_report, configuration_report(st, d1, d2))
    @test la.beam === d1 && lb.beam === d2 && _ts_empty_admission()
    pair = Ref{Any}(nothing)
    Octopus._with_strong_strong_beams((b1, b2, sources) -> (pair[] = (b1, b2, sources)), st, nothing, nothing)
    @test pair[][1] === d1 && pair[][2] === d2 && pair[][3] === (la, lb)
    r1, r2 = _ts_ss_beams()
    @test execute!(st; turns=1) === (d1, d2)
    execute!(StrongStrongTask(la.line, lb.line), r1, r2; turns=1)
    @test _ts_bytes(d1) == _ts_bytes(r1) && _ts_bytes(d2) == _ts_bytes(r2)
    lc, ld = _ts_ss_lattices("TS_CR3", "TS_CR4")
    for (label, t, words) in (("no attached beams", StrongStrongTask(lc, ld),
                               ("slot 1: lattice \"TS_CR3\" has no attached beam", "slot 2: lattice \"TS_CR4\" has no attached beam")),
                              ("bare first line", StrongStrongTask(lc.line, ld),
                               ("slot 1 has no default (line 1 was built from a tuple, a vector or a bare line)",
                                "slot 2: lattice \"TS_CR4\" has no attached beam")))
        m_exec, m_report = _ts_msg(() -> execute!(t; turns=1)), _ts_msg(() -> configuration_report(t))
        @testset let refusal = label
            @test m_report == m_exec
            @test startswith(m_report, "ArgumentError: ") && all(x -> occursin(x, m_report), words)
            @test occursin("configuration_report(task, beam1, beam2)", m_report)
        end
    end
    @test _ts_empty_admission()
    # The slot forms (the neighbour review of the API cleanup, leads R1-2 and R1-3): `nothing` keeps a slot's
    # default in the report as in `execute!`, and the pair refusals `execute!` gives a resolved pair -- one Beam
    # attached to both lattices, two beams sharing coordinate storage -- the report gives in the same text.
    # Unfixed (5be9a7a) the slot forms were MethodErrors and the shared-Beam report returned a report.
    @test isequal(configuration_report(st, d1, nothing), ss_report) && isequal(configuration_report(st, nothing, d2), ss_report)
    @test isequal(configuration_report(st, d1), ss_report)
    @test isequal(configuration_report(task, nothing), report)
    @test _ts_empty_admission()
    le, lf = _ts_ss_lattices("TS_CR5", "TS_CR6")
    same = first(_ts_ss_beams())
    le.beam = lf.beam = same
    e1, e2 = _ts_ss_beams()
    twin = Beam(e2.rep, CPUThreadsBackend)                     # e2's coordinate storage, another Beam
    for (label, t, args, words) in (("one Beam attached to both lattices", StrongStrongTask(le, lf), (), "are the same Beam"),
                                    ("shared storage, one slot defaulted", StrongStrongTask(lc, ld), (e2, nothing), "share coordinate storage"))
        label == "shared storage, one slot defaulted" && (ld.beam = twin)
        m_exec, m_report = _ts_msg(() -> execute!(t, args...; turns=1)), _ts_msg(() -> configuration_report(t, args...))
        @testset let refusal = label
            @test m_report == m_exec
            @test startswith(m_report, "ArgumentError: ") && occursin(words, m_report)
        end
    end
    @test _ts_empty_admission()
end

# ---------------------------------------------------------------------------------------------------------
# The execution measurement (plan step 8, owner decision 3): `measure_execution` runs a task under several
# execution policies on copies, `best` ranks the report. Fixtures: the small CPU line above with an observer
# in the line and one in the hooks, so a copy that shared either would show in the caller's task.
# ---------------------------------------------------------------------------------------------------------
_ts_me_line(obs) = (QuadrupoleSpec(; L=0.5, k1=0.3), DriftSpec(L=1.0), SextupoleSpec(; L=0.2, k2=1.0),
                    ScheduledObserver(obs, AlwaysSchedule()))
_ts_me_cpu(threads...) = ["t$(t)" => CPUThreadsExecutionPolicy(threads=t) for t in threads]
# An observer's whole state, its buffer copied, for an untouched-ness comparison.
_ts_me_obs(o::MomentObserver) = (record_count=o.record_count, buffer_length=o.buffer_length, buffer=copy(o.buffer),
                                 initialized=o.initialized, artifact_ref=o.artifact_ref, artifact_key=o.artifact_key)
_ts_me_same_obs(x, y) = x.record_count == y.record_count && x.buffer_length == y.buffer_length &&
    isequal(x.buffer, y.buffer) && x.initialized == y.initialized && x.artifact_ref === y.artifact_ref &&
    x.artifact_key == y.artifact_key
# Bitwise equality of two host coordinate arrays (`===` per element: -0.0 is not 0.0).
_ts_me_bitwise(a, b) = length(a) == length(b) && all(p -> p[1] === p[2], zip(a, b))
_ts_me_host(b) = [Array(a) for a in coordinate_arrays(b)]
# A copy's fresh field against the constructor's: the same empty state in a new object.
function _ts_me_fresh(a, b)
    typeof(a) === typeof(b) || return false
    a isa Tuple && return length(a) == length(b) && all(p -> _ts_me_fresh(p...), zip(a, b))
    a === b && return false
    a isa Base.RefValue && return isequal(a[], b[])
    a isa Union{AbstractDict,AbstractVector} && return isempty(a) && isempty(b)
    a isa Threads.Atomic && return a[] == b[]
    return false
end
# Whether a variant's every timed call ended bitwise where its first call did (its run-to-run spread is zero).
_ts_me_repeats(v) = all(r -> r.bitwise, v.repeat_spread)
# A task-level action that moves x by up to three ulps from Julia's own RNG (outside the counter RNG, so no two
# calls repeat it) under a two-worker CPU policy only: a variant whose runs do not repeat bitwise beside one whose do.
struct _TSNoisyAtTwoWorkers <: Octopus.AbstractBeamAction end
function Octopus.apply_action!(::_TSNoisyAtTwoWorkers, ctx, rep)
    Octopus._cpu_worker_count() == 2 || return nothing
    for i in eachindex(rep.x)
        rep.x[i] += rand(-3:3) * eps(rep.x[i])
    end
    return nothing
end
# A task kind no measurement serves.
struct _TSMeasureOtherTask <: Octopus.AbstractTask end

# The names a run could reach the measurement through: every function DEFINED in
# src/tasks/ExecutionMeasurement.jl (`measure_execution`, `best` and every internal, `_measure`,
# `_measure_call`, `_measure_task_copy`, ...) that no other file of src/ defines and that is not a qualified
# extension (`Base.show`), read through the parser, so an internal added later is watched with no edit here
# (reviewer R2's lead R2-5: the first form watched the bare name `measure_execution` alone).
function _ts_me_def_name(sig)
    while sig isa Expr && sig.head in (:where, :(::))
        sig = sig.args[1]
    end
    sig isa Symbol && return sig
    sig isa Expr && sig.head === :call || return nothing
    f = sig.args[1]
    return f isa Symbol ? f : f isa Expr && f.head === :. ? Symbol(string(f)) : nothing
end
_ts_me_is_def(ex) = ex isa Expr && (ex.head === :function ||
    (ex.head === :(=) && ex.args[1] isa Expr && ex.args[1].head in (:call, :where, :(::))))
function _ts_me_defs!(names, ex)
    ex isa Expr || return names
    if _ts_me_is_def(ex)
        name = _ts_me_def_name(ex.args[1])
        name === nothing || push!(names, name)
    end
    foreach(a -> _ts_me_defs!(names, a), ex.args)
    return names
end
_ts_me_parse(path) = Meta.parseall(read(path, String); filename=basename(path))
_ts_me_src_files() = [joinpath(root, f) for (root, _, files) in walkdir(joinpath(pkgdir(Octopus), "src")) for f in files
                      if endswith(f, ".jl")]
function _ts_me_watched()
    own = joinpath(pkgdir(Octopus), "src", "tasks", "ExecutionMeasurement.jl")
    defined = _ts_me_defs!(Set{Symbol}(), _ts_me_parse(own))
    elsewhere = Set{Symbol}()
    for f in _ts_me_src_files()
        f == own || _ts_me_defs!(elsewhere, _ts_me_parse(f))
    end
    return Set(n for n in defined if !(n in elsewhere) && !occursin('.', string(n)))
end
# The names a definition binds itself (its arguments, its assignment and loop targets): a local `best = ...`
# in an analysis routine is not the measurement's `best`.
function _ts_me_locals!(out, ex)
    if ex isa Expr
        if ex.head === :(=) || ex.head === :kw
            lhs = ex.args[1]
            lhs isa Symbol && push!(out, lhs)
            lhs isa Expr && lhs.head in (:tuple, :(::)) && foreach(a -> a isa Symbol && push!(out, a), lhs.args)
        elseif ex.head === :local
            foreach(a -> a isa Symbol && push!(out, a), ex.args)
        end
        foreach(a -> _ts_me_locals!(out, a), ex.args)
    end
    return out
end
function _ts_me_arg_names(sig)
    while sig isa Expr && sig.head in (:where, :(::))
        sig = sig.args[1]
    end
    names = Set{Symbol}()
    sig isa Expr && sig.head === :call || return names
    for a in sig.args[2:end]
        a isa Expr && a.head === :parameters && (foreach(p -> union!(names, _ts_me_arg_names(Expr(:call, :f, p))), a.args); continue)
        a isa Expr && a.head === :kw && (a = a.args[1])
        a isa Expr && a.head === :(::) && (a = a.args[1])
        a isa Symbol && push!(names, a)
    end
    return names
end
# Every occurrence of a watched name -- bare, or qualified (`Octopus.measure_execution` parses to a
# `QuoteNode`) -- outside the watched definitions themselves, outside an `export`, and not where the
# enclosing definition binds the name itself, with the definition it sits in.
# `own` holds the definitions whose bodies belong to the measurement: the watched ones, and in its own file
# the methods it adds to other functions (`Base.show` of its report types).
function _ts_me_callers!(out, ex, where_::Symbol, watched, own=watched, locals=Set{Symbol}())
    ex isa Symbol && (ex in watched && !(ex in locals) && push!(out, where_); return out)
    ex isa QuoteNode && (ex.value isa Symbol && ex.value in watched && push!(out, where_); return out)
    ex isa Expr || return out
    ex.head === :export && return out
    if ex.head === :struct
        # An outer constructor puts the type name on the watch list.
        # Its declaration and typed fields are not calls. Still walk
        # methods, initializers and other expressions inside the body.
        for field in ex.args[end].args
            field isa Expr && field.head === :(::) && continue
            _ts_me_callers!(out, field, where_, watched, own, locals)
        end
        return out
    end
    if _ts_me_is_def(ex)
        name = _ts_me_def_name(ex.args[1])
        name !== nothing && name in own && return out
        if name !== nothing && length(ex.args) >= 2
            inner = union(locals, _ts_me_arg_names(ex.args[1]), _ts_me_locals!(Set{Symbol}(), ex.args[2]))
            return _ts_me_callers!(out, ex.args[2], name, watched, own, inner)
        end
    end
    foreach(a -> _ts_me_callers!(out, a, where_, watched, own, locals), ex.args)
    return out
end
function _ts_me_src_callers(extra=(); watched=_ts_me_watched())
    out = Symbol[]
    own_file = joinpath(pkgdir(Octopus), "src", "tasks", "ExecutionMeasurement.jl")
    for f in _ts_me_src_files()
        ex = _ts_me_parse(f)
        own = f == own_file ? union(watched, (n for n in _ts_me_defs!(Set{Symbol}(), ex) if occursin('.', string(n)))) :
                              watched
        _ts_me_callers!(out, ex, :toplevel, watched, own)
    end
    foreach(ex -> _ts_me_callers!(out, ex, :toplevel, watched), extra)
    return out
end

@testset "Execution measurement: measure_execution is reached from no execute! method, nor from any other source definition" begin
    # The tripwire of owner decision 3 ("never from execute!"), read through the parser over every file of
    # src/: the measurement's names occur only inside its own definitions and its export.
    watched = _ts_me_watched()
    @test issubset((:measure_execution, :best, :_measure, :_measure_call, :_measure_task_copy), watched)
    @test !(:execute! in watched) && !any(n -> occursin('.', string(n)), watched)
    @test isempty(_ts_me_src_callers(; watched=watched))
    @test :ExecutionVariantMeasurement in watched
    witness = Meta.parse("struct TestRecord; rows::Vector{ExecutionVariantMeasurement}; TestRecord() = new([ExecutionVariantMeasurement()]); end")
    @test _ts_me_callers!(Symbol[], witness, :toplevel, watched) == [:TestRecord]
    # The synthetic omissions: an execute! method calling it bare, one calling it qualified, one calling an
    # internal, and a function passing an internal on as a value; each is named (R2-5: the qualified and the
    # internal forms were invisible to the first walker).
    injected = (Meta.parse("execute!(task::Int; turns=1) = measure_execution(task; variants=[])"),
                Meta.parse("function execute!(task::Int8; turns=1)\n    Octopus.measure_execution(task; variants=[])\nend"),
                Meta.parse("function execute!(task::Int16; turns=1)\n    _measure(task, (), [], 1, 1, nothing)\nend"),
                Meta.parse("function _ts_me_probe(task)\n    f = Octopus._measure_call\n    f(task)\nend"))
    @test _ts_me_src_callers(injected; watched=watched) == [:execute!, :execute!, :execute!, :_ts_me_probe]
    # A local of the same name (an analysis routine's `best = ...`) is not the measurement's; a call of it is.
    shadow = (Meta.parse("function execute!(task::Int32)\n    best = 1\n    best + task\nend"),
              Meta.parse("execute!(task::Int64) = best(task; planned_turns=1)"))
    @test _ts_me_src_callers(shadow; watched=watched) == [:execute!]
end

@testset "Execution measurement: the copy rules cover every field of both task kinds, a field without a rule is named, and a copy's fresh state is the constructor's" begin
    for T in (TrackingTask, StrongStrongTask)
        gaps = Octopus._measure_copy_rule_gaps(T)
        @testset let task_kind = T
            @test isempty(gaps.missing) && isempty(gaps.extra) && isempty(gaps.unknown)
            @test Set(keys(Octopus._measure_copy_rules(T))) == Set(fieldnames(T))
        end
    end
    # The synthetic omissions: a table without the plan cache's rule, one naming a field the task lacks, one
    # whose rule is of no kind; each is named.
    rules = Octopus._measure_copy_rules(TrackingTask)
    @test Octopus._measure_copy_rule_gaps(TrackingTask, Base.structdiff(rules, NamedTuple{(:plan_cache,)})).missing ==
          [:plan_cache]
    @test Octopus._measure_copy_rule_gaps(TrackingTask, merge(rules, (bogus=:share,))).extra == [:bogus]
    @test Octopus._measure_copy_rule_gaps(TrackingTask, merge(rules, (plan_cache=:keep,))).unknown == [:plan_cache]
    # A task with state (two turns run, its caches, loss record and artifact image filled) and its copy.
    lobs, hook = MomentObserver(; name="me_line"), MomentObserver(; name="me_hook")
    art = RunArtifact(; storage=:memory, capacity=16)
    task = TrackingTask(_ts_me_line(lobs); artifact=art, hooks=(ScheduledObserver(hook, AlwaysSchedule()),))
    execute!(task, _ts_beam(32); turns=2)
    fresh = TrackingTask(_ts_me_line(MomentObserver(; name="me_line")); artifact=RunArtifact(; storage=:memory))
    policy = CPUThreadsExecutionPolicy(threads=2)
    c = Octopus._measure_task_copy(task, policy)
    for (f, rule) in pairs(rules)
        a, t = getfield(c, f), getfield(task, f)
        @testset let field = f, rule = rule
            rule === :variant && @test a === policy
            rule === :share && @test a === t
            rule === :position && @test a !== t && a[] == t[] == 2
            rule in (:fresh, :fresh_owner) && @test _ts_me_fresh(a, getfield(fresh, f))
            rule === :artifact && @test a !== t && a.storage === :memory && !Octopus._ra_has_path(a) &&
                                        !a.append && a.capacity == 16 && a.file === nothing && a.image === nothing
            rule === :deepcopy && @test typeof(a) === typeof(t) && (!ismutable(t) || a !== t)
        end
    end
    # The hooks are the copy's own objects, the line's observer too.
    @test c.elements[4].observer !== lobs && c.observers[1].observer !== hook
    @test c.elements[4].observer.name == "me_line" && c.observers[1].observer.name == "me_hook"
    # The strong-strong rules, on a task with state, against a fresh one.
    la, lb = _ts_ss_lattices("TS_ME_C1", "TS_ME_C2")
    ss = StrongStrongTask(la, lb)
    execute!(ss, _ts_ss_beams()...; turns=1)
    ssc = Octopus._measure_task_copy(ss, policy)
    ssfresh = StrongStrongTask(la, lb)
    for (f, rule) in pairs(Octopus._measure_copy_rules(StrongStrongTask))
        a, t = getfield(ssc, f), getfield(ss, f)
        @testset let field = f, rule = rule
            rule === :share && @test a === t
            rule === :position && @test a !== t && a[] == t[] == 1
            rule in (:fresh, :fresh_owner) && @test _ts_me_fresh(a, getfield(ssfresh, f))
            rule === :artifact && @test a === nothing
        end
    end
    @test ssc.source_lattices === (la, lb) && ssc.policy === policy
    @test _ts_empty_admission()
end

@testset "Execution measurement: CPU thread variants of a TrackingTask run on copies, report every variant, agree bitwise as independent runs do, and leave the caller's task, hooks, beam and artifact path as they were" begin
    dir = mktempdir()
    path = joinpath(dir, "me.h5")
    lobs, hook = MomentObserver(; name="me_line"), MomentObserver(; name="me_hook")
    task = TrackingTask(_ts_me_line(lobs); artifact=path, hooks=(ScheduledObserver(hook, AlwaysSchedule()),))
    execute!(task, _ts_beam(256); turns=2)          # a task with state: turn 2, caches, a loss record, a file
    beam = _ts_beam(256, 0.7)
    files, bytes, state = readdir(dir), read(path), _ts_state(task, beam)
    plans, observers = copy(task.plan_cache), map(_ts_me_obs, (lobs, hook))
    audit = ExecutionAudit()
    report = nothing
    with_execution_audit(audit) do
        report = measure_execution(task, beam; variants=_ts_me_cpu(1, 2, 4), turns=3, repeats=2)
    end
    # Nothing the caller passed moved: the task's turn, caches, plans, loss record, timings and guard, its
    # observers, the beam (coordinates and reference), the artifact's file and directory, the caller's audit.
    @test _ts_same_state(state, _ts_state(task, beam))
    @test length(task.plan_cache) == length(plans) && all(k -> task.plan_cache[k] === plans[k], keys(plans))
    @test all(p -> _ts_me_same_obs(p...), zip(observers, map(_ts_me_obs, (lobs, hook))))
    @test readdir(dir) == files && read(path) == bytes && task.artifact.path == path && task.policy === nothing
    @test isempty(execution_receipts(audit)) && _ts_empty_admission()
    # The report's shape.
    @test report isa ExecutionMeasurement && report.task === :TrackingTask && report.turns == 3 &&
          report.repeats == 2 && report.start_turn == 2 && report.particles == [256] && report.eltype === Float64 &&
          startswith(report.match_rule, "bitwise, or within 4x the larger of the two runs")
    @test [v.label for v in report.variants] == ["t1", "t2", "t4"]
    for (v, t) in zip(report.variants, (1, 2, 4))
        @testset let variant = v.label
            @test v.policy == CPUThreadsExecutionPolicy(threads=t) && v.backend === CPUThreadsBackend && !v.storage_moved
            @test only(e for e in v.configuration if e.name === :threads).resolved == t
            @test length(v.call_seconds) == 2 && all(>(0), v.call_seconds) && v.first_call_seconds > 0
            @test v.error === nothing && v.fit.other_turns == 1 && length(v.fit.other_calls) == 2
            @test v.fit.setup_seconds + 3v.fit.slope_seconds ≈ v.turn_seconds.median * 3
            ts = v.turn_seconds
            @test 0 < ts.min <= ts.q25 <= ts.median <= ts.q75 <= ts.max
            @test v.compile_seconds ≈ v.first_call_seconds - ts.median * 3 && v.allocated_bytes >= 0
            @test _ts_me_repeats(v) && v.judged_by === (t == 1 ? :reference : :bitwise) && [r.coordinate for r in v.comparison] == [:x, :px, :y, :py, :z, :pz]
            # The first call's receipts: the throwaway artifact in memory, the variant's worker count.
            @test any(r -> r.consumer === :run_artifact_output && r.values.storage === :memory, v.receipts)
            @test any(r -> r.consumer === :cpu_logical_workers && r.values.workers == t, v.receipts)
        end
    end
    # Bitwise across thread counts, verified by independent runs of fresh tasks (not assumed), and the
    # report's verdict agrees with them coordinate by coordinate.
    finals = map((1, 2, 4)) do t
        b = _ts_beam(256, 0.7)
        execute!(TrackingTask(_ts_me_line(MomentObserver(; name="me_line")); policy=CPUThreadsExecutionPolicy(threads=t),
                              artifact=RunArtifact(; storage=:memory)), b; turns=3, start_turn=2)
        _ts_me_host(b)
    end
    for (v, final) in zip(report.variants, finals)
        @test [r.bitwise for r in v.comparison] == [_ts_me_bitwise(final[k], finals[1][k]) for k in 1:6]
        @test v.matches && all(r -> r.max_ulps == 0 && r.fraction_differing == 0 && r.nonfinite_mismatch == 0, v.comparison)
    end
    @test finals[1] != _ts_bytes(beam)                  # the run moved the copies' coordinates
    shown = sprint(show, MIME"text/plain"(), report)
    @test occursin("ExecutionMeasurement of a TrackingTask: 3 turn(s) from turn 2", shown) && occursin("t4 | CPUThreadsBackend", shown)
end

@testset "Execution measurement: the default beam is resolved and refused as execute!(task) resolves it, read as found and released" begin
    lat = _ts_ws_lattice("TS_ME_W")
    task = TrackingTask(lat)
    variants = _ts_me_cpu(1, 2)
    m_exec = _ts_msg(() -> execute!(task; turns=1))
    @test _ts_msg(() -> measure_execution(task; variants=variants)) == m_exec && occursin("has no attached beam", m_exec)
    tuple_task = TrackingTask((DriftSpec(L=1.0),))
    @test _ts_msg(() -> measure_execution(tuple_task; variants=variants)) == _ts_msg(() -> execute!(tuple_task; turns=1))
    b = _ts_beam(64)
    lat.beam = b
    keep, ref = _ts_bytes(b), b.reference
    report = measure_execution(task; variants=variants, turns=2, repeats=1)
    @test report.particles == [64] && all(v -> v.matches, report.variants)
    @test lat.beam === b && _ts_bytes(b) == keep && b.reference === ref && task.next_turn[] == 0
    @test _ts_empty_admission()
end

@testset "Execution measurement: every invalid argument is refused by name before anything is copied or run" begin
    task = TrackingTask((DriftSpec(L=1.0),))
    beam = _ts_beam(32)
    state = _ts_state(task, beam)
    ok = _ts_me_cpu(1)
    cuda_case = CUDA_TESTS_ACTIVE ?
        ("a CUDA launch the device refuses", (variants=[CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=4096))],),
         "variant 1 ($(Octopus._measure_label(CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=4096))))): " *
         "CUDA threads 4096 exceed device") :
        ("a CUDA variant without a functional device", (variants=[CUDAExecutionPolicy()],),
         "variant 1 is a CUDAExecutionPolicy but CUDA is not functional")
    cases = (
        ("no variants", (;), "give the variants to measure"),
        ("an empty set", (variants=[],), "variants is empty"),
        ("a policy where a set is expected", (variants=CPUThreadsExecutionPolicy(),), "must be a vector or tuple"),
        ("a non-policy", (variants=[CPUThreadsExecutionPolicy(), 3],), "variant 2 is a Int64, not an execution policy"),
        ("a multi-process policy", (variants=[MultiProcessExecutionPolicy(threads=1)],),
         "variant 1 is a MultiProcessExecutionPolicy, which this measurement does not run"),
        ("the placeholder policy", (variants=[PlaceholderPolicy()],), "variant 1 is a PlaceholderPolicy, which no task executes"),
        ("a label of another type", (variants=[1 => CPUThreadsExecutionPolicy()],), "variant 1's label is a Int64"),
        ("two variants of one label", (variants=[CPUThreadsExecutionPolicy(threads=1), CPUThreadsExecutionPolicy(threads=1)],),
         "variants 1 and 2 have the same label \"cpu threads=1\""),
        ("zero turns", (variants=ok, turns=0), "turns must be an integer of at least 1; got 0"),
        ("a Bool for turns", (variants=ok, turns=true), "turns must be an integer of at least 1; got true"),
        ("zero repeats", (variants=ok, repeats=0), "repeats must be an integer of at least 1; got 0"),
        ("a match rule that is no function of a row", (variants=ok, match_rule=3), "match_rule must be nothing (default) or a function"),
        cuda_case,
    )
    # The default label reads every field of the launch configuration (unit SG's `segments` among them).
    @test Octopus._measure_label(CUDAExecutionPolicy()) ==
          "cuda " * join(("$(f)=$(getfield(CUDALaunchConfig(), f))" for f in fieldnames(CUDALaunchConfig)), " ") &&
          :segments in fieldnames(CUDALaunchConfig)
    for (label, kwargs, words) in cases
        m, quiet = _ts_refused(() -> measure_execution(task, beam; kwargs...))
        @testset let refusal = label
            @test startswith(m, "ArgumentError: measure_execution") && occursin(words, m) && quiet
        end
    end
    m, quiet = _ts_refused(() -> measure_execution(task, beam, beam; variants=ok))
    @test occursin("takes one Beam or Phase6DRep after the task", m) && quiet
    @test occursin("measures a TrackingTask or a StrongStrongTask; got a _TSMeasureOtherTask",
                   _ts_msg(() -> measure_execution(_TSMeasureOtherTask(); variants=ok)))
    @test occursin("takes a task (a TrackingTask or a StrongStrongTask) first; got a Int64",
                   _ts_msg(() -> measure_execution(42; variants=ok)))
    @test _ts_same_state(state, _ts_state(task, beam)) && _ts_empty_admission()
end

struct _TSFailAtTwoWorkers <: Octopus.AbstractBeamAction end
function Octopus.apply_action!(::_TSFailAtTwoWorkers, ctx, rep)
    rand()
    Octopus._cpu_worker_count() == 2 && error("injected second-worker failure")
    return nothing
end

@testset "Execution measurement: isolate failures and RNG even when the reference fails" begin
    task = TrackingTask((DriftSpec(L=0.1),);
        hooks=(ScheduledAction(_TSFailAtTwoWorkers(), AlwaysSchedule()),))
    rep = _ts_rep(32)
    keep = _ts_bytes(rep)
    for workers in ((1, 2, 4), (2, 1, 4))
        saved = copy(Random.default_rng())
        report = @test_logs (:warn, r"measure_execution: variant .*t2.*failed") measure_execution(
            task, rep; variants=_ts_me_cpu(workers...), turns=3, repeats=2)
        @test saved == copy(Random.default_rng())
        @test [v.label for v in report.variants] == ["t$t" for t in workers]
        failed = only(v for v in report.variants if v.label == "t2")
        @test failed.judged_by === :failed && !failed.matches
        @test occursin("injected second-worker failure", failed.error)
        @test isempty(failed.comparison) && isempty(failed.call_seconds) && failed.fit === nothing
        @test occursin("injected second-worker failure", sprint(show, MIME"text/plain"(), report))
        if first(workers) == 2
            @test all(v -> !v.matches, report.variants)
            @test report.variants[2].judged_by === :no_reference
            @test_throws ArgumentError best(report; planned_turns=1)
        else
            rank = best(report; planned_turns=1)
            @test Set(r.label for r in rank.ranked) == Set(["t1", "t4"])
            @test only(rank.excluded).label == "t2"
        end
    end
    crab = ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,),phase=(TurnValue(fill(0.02,5);name="five"),))
    short = TrackingTask((crab,))
    report = @test_logs (:warn, r"t1.*failed") (:warn, r"t2.*failed") measure_execution(
        short, rep; variants=_ts_me_cpu(1, 2), turns=6)
    @test all(v -> !v.matches && occursin("insufficient", v.error), report.variants)
    @test_throws ArgumentError best(report; planned_turns=5)
    # The first call succeeds and the calibration length fails. Never
    # publish a partial fit or rank a row with a late error.
    one_turn = ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,),
        phase=(TurnValue([0.02];name="single"),))
    late = @test_logs (:warn, r"t1.*failed at 2 turns") measure_execution(
        TrackingTask((one_turn,)), rep; variants=_ts_me_cpu(1), turns=1)
    @test only(late.variants).fit === nothing && only(late.variants).judged_by === :failed
    @test _ts_bytes(rep) == keep && task.next_turn[] == 0 && task.runtime_entries_cache[] === nothing
    @test _ts_empty_admission()
end

@testset "Execution measurement: two lengths predict held-out turns and flag unresolved slopes" begin
    fit = Octopus._measure_fit(10, [13.0, 13.0, 14.0], 2, [5.0, 5.0, 5.0])
    @test fit.setup_seconds == 3 && fit.slope_seconds == 1
    @test fit.setup_seconds + 6fit.slope_seconds == 9
    @test fit.resolved
    noisy = Octopus._measure_fit(1, [4.0, 6.0], 2, [3.0, 4.0])
    @test !noisy.resolved && noisy.slope_seconds < 0
    @test noisy.slope_range[1] <= noisy.slope_seconds <= noisy.slope_range[2]
end

@testset "Execution measurement: G uses the same input and a lazy CPU envelope" begin
    T = Float64
    input = (ntuple(_ -> T[1.0], 6),)
    moved(n) = (ntuple(_ -> T[nextfloat(1.0,n)], 6),)
    calls = Int[]
    member(m) = (push!(calls,m); moved(2))
    @test Octopus._measure_g(input, input, moved(32), () -> input, member)[1]
    @test isempty(calls)
    @test Octopus._measure_g(input, input, moved(64), () -> input, member)[1]
    @test calls == collect(1:Octopus._ROUNDING_MEMBERS)
    @test !Octopus._measure_g(input, input, moved(65), () -> input, member)[1]
    lost = (ntuple(_ -> T[NaN], 6),)
    @test !Octopus._measure_g(input, input, lost, () -> input, member)[1]
    @test Octopus._measure_g(input, lost, lost, () -> input, member)[3] === :not_judged
end

@testset "Execution measurement: the comparison counts ulps of the coordinate's scale, the differing fraction and finiteness mismatches, and matches is bitwise unless a rule is given" begin
    ref = (ntuple(_ -> [1.0, 0.5, -0.25, 0.0], 6),)
    got = (ntuple(k -> k == 2 ? [1.0, 0.5 + 3 * eps(1.0), -0.25, NaN] : k == 5 ? [1.0, 0.5, -0.25, -0.0] : copy(ref[1][k]), 6),)
    rows = Octopus._measure_compare(ref, got)
    @test [r.coordinate for r in rows] == [:x, :px, :y, :py, :z, :pz] && all(r -> r.beam == 1, rows)
    @test !rows[2].bitwise && rows[2].max_ulps == 3.0 && rows[2].fraction_differing == 0.5 && rows[2].nonfinite_mismatch == 1
    @test !rows[5].bitwise && rows[5].max_ulps == 0.0 && rows[5].fraction_differing == 0.25   # -0.0 is not 0.0 bitwise
    @test all(r -> r.bitwise && r.max_ulps == 0.0, rows[[1, 3, 4, 6]])
    # In the coordinate's own type: Float32 ulps of a Float32 scale.
    r32 = Octopus._measure_compare(((Float32[2, 1],),), ((Float32[2, 1 + 2 * eps(2.0f0)],),))
    @test r32[1].max_ulps == 2.0 && !r32[1].bitwise
    ok, why = Octopus._measure_judge(rows, nothing)
    @test !ok && occursin("no match_rule was given", why) && occursin("largest: beam 1 px, 3.0 ulps", why)
    ok, why = Octopus._measure_judge(rows, r -> r.max_ulps <= 4 && r.nonfinite_mismatch == 0)
    @test !ok && occursin("refused by match_rule at beam 1 px", why) && !occursin(" z ", why)
    @test Octopus._measure_judge(rows, r -> r.max_ulps <= 4) == (true, "accepted by match_rule on every coordinate")
    @test Octopus._measure_judge(rows[[1, 3]], nothing) == (true, "bitwise equal to the reference")
    @test occursin("must answer true or false", _ts_msg(() -> Octopus._measure_judge(rows, r -> r.max_ulps)))
end

# A synthetic variant row for the ranking tests: `compile` seconds, `per_turn` seconds per turn.
_ts_me_row(label, compile, per_turn; matches=true, reason="", judged_by=:bitwise, fit=nothing) = ExecutionVariantMeasurement(
    label, CPUThreadsExecutionPolicy(threads=1), CPUThreadsBackend, false, (), Octopus.ExecutionAuditReceipt[],
    compile + per_turn, compile, 0.0, [per_turn], (median=per_turn, min=per_turn, q25=per_turn, q75=per_turn, max=per_turn),
    0, Any[], Any[], matches, reason, judged_by, fit, nothing)
_ts_me_report(rows) = ExecutionMeasurement(:TrackingTask, 1, 1, 0, [1], Float64, "bitwise", collect(rows),
    (julia_threads=1, load_average_before=[0.0, 0.0, 0.0], load_average_after=[0.0, 0.0, 0.0], cuda_device=nothing))

@testset "Execution measurement: best ranks by compile, setup and slope, ties share a rank in report order, and a non-matching variant is excluded with its reason" begin
    report = _ts_me_report((_ts_me_row("A", 10.0, 1.0), _ts_me_row("B", 1.0, 1.5), _ts_me_row("C", -0.25, 2.0),
                            _ts_me_row("D", 0.0, 0.1; matches=false, reason="not bitwise equal")))
    setup = Octopus._measure_fit(2, [12.,12.], 1, [11.,11.])
    slope = Octopus._measure_fit(2, [4.,4.], 1, [2.,2.])
    fitted = _ts_me_report((_ts_me_row("setup", 0., 6.; fit=setup), _ts_me_row("slope", 0., 2.; fit=slope)))
    @test best(fitted; planned_turns=1).label == "slope"
    long = best(fitted; planned_turns=100)
    @test long.label == "setup" && long.ranked[1].score_seconds == 110
    r18 = best(report; planned_turns=18)       # A = 10 + 18, B = 1 + 27: a tie; C = 0 + 36 (compile clamped at 0)
    @test [(r.rank, r.label, r.score_seconds) for r in r18.ranked] == [(1, "A", 28.0), (1, "B", 28.0), (3, "C", 36.0)]
    original = first(report.variants)
    legacy = ExecutionVariantMeasurement(ntuple(i -> getfield(original, i), 17)...)
    @test legacy.fit === nothing && legacy.error === nothing
    @test best(_ts_me_report((legacy,)); planned_turns=18).ranked[1].score_seconds == 28.0
    @test r18.label == "A" && r18.policy === report.variants[1].policy && r18.planned_turns == 18
    @test r18.excluded == [(label="D", reason="not bitwise equal")]
    @test [r.label for r in best(report; planned_turns=1).ranked] == ["C", "B", "A"]
    @test [r.label for r in best(report; planned_turns=100).ranked] == ["A", "B", "C"]
    shown = sprint(show, MIME"text/plain"(), r18)
    @test occursin("best \"A\"", shown) && occursin("excluded: D: not bitwise equal", shown)
    for bad in (0, -3, 1.5, true, nothing)
        @test occursin("best: planned_turns must be an integer of at least 1", _ts_msg(() -> best(report; planned_turns=bad)))
    end
    @test occursin("planned_turns", _ts_msg(() -> best(report)))
    none = _ts_me_report((_ts_me_row("X", 0.0, 1.0; matches=false, reason="r1"),))
    @test occursin("best: no variant of the report matches its reference; every variant was excluded: X: r1",
                   _ts_msg(() -> best(none; planned_turns=5)))
end

@testset "Execution measurement: a CUDA segment change selects G unless the caller supplies a match rule" begin
    task = TrackingTask((DriftSpec(L=1.0), MarkerSpec()); loss_report=false)
    auto = CUDAExecutionPolicy()
    cut = CUDAExecutionPolicy(launch=CUDALaunchConfig(segments=SegmentCuts(2)))
    both = CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=128, segments=SegmentCuts(2)))
    split = Octopus._measure_split_variant
    @test split(task, auto, cut, nothing) && split(task, auto, both, nothing)
    @test !split(task, auto, cut, r -> true)
    @test !split(task, auto, CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=128)), nothing)
    @test !split(task, CPUThreadsExecutionPolicy(threads=1), cut, nothing)
    @test !split(nothing, auto, cut, nothing)
    @test occursin("threads 128 against 256", Octopus._measure_geometry_note(auto, both))
    @test Octopus._measure_geometry_note(auto, cut) == ""
    report = _ts_me_report((_ts_me_row("A", 0.0, 1.0),
                            _ts_me_row("B", 0.0, 0.5; matches=false, reason="NOT JUDGED", judged_by=:not_judged)))
    ranking = best(report; planned_turns=10)
    @test only(ranking.ranked).label == "A"
    @test only(ranking.excluded) == (label="B", reason="NOT JUDGED")
end

@testset "Execution measurement: a StrongStrongTask's CPU variants run on copies of both beams, compare both beams as independent runs do, and leave the pair and the task as they were" begin
    la, lb = _ts_ss_lattices("TS_ME_S1", "TS_ME_S2")
    task = StrongStrongTask(la, lb)
    variants = _ts_me_cpu(1, 2)
    @test _ts_msg(() -> measure_execution(task; variants=variants)) == _ts_msg(() -> execute!(task; turns=1))
    execute!(task, _ts_ss_beams()...; turns=1)      # a task with state: turn 1, caches, loss records
    b1, b2 = _ts_ss_beams()
    # The luminosity-schedule epoch is a process-wide memo key every strong-strong execute! advances, the
    # copies' included; it is not the task's state and is left out of the comparison.
    unepoch(s) = merge(s, (epoch=0,))
    state = unepoch(_ts_state(task, b1, b2))
    report = measure_execution(task, b1, b2; variants=variants, turns=2, repeats=2)
    @test _ts_same_state(state, unepoch(_ts_state(task, b1, b2))) && _ts_empty_admission()
    @test report.task === :StrongStrongTask && report.particles == [64, 80] && report.start_turn == 1
    for v in report.variants
        @test [r.beam for r in v.comparison] == repeat([1, 2]; inner=6) && _ts_me_repeats(v)
    end
    finals = map((1, 2)) do t
        c1, c2 = _ts_ss_beams()
        execute!(StrongStrongTask(la.line, lb.line; policy=CPUThreadsExecutionPolicy(threads=t)), c1, c2;
                 turns=2, start_turn=1)
        (_ts_me_host(c1), _ts_me_host(c2))
    end
    expected = [_ts_me_bitwise(finals[2][b][k], finals[1][b][k]) for b in 1:2 for k in 1:6]
    @test [r.bitwise for r in report.variants[2].comparison] == expected
    @test report.variants[2].matches == all(expected) && report.variants[1].matches
    @test finals[1][1] != _ts_bytes(b1)
end

@testset "Execution measurement: reference programs leave the caller's knobs, turn and coordinates intact" begin
    @knob tsme1.E0 = 2.5e9
    ref = ReferenceParticle(:proton; E0=@knob_expr(tsme1.E0))
    C, alpha_c = 100.0, 0.2
    rot(beta, mu) = (cos(mu), beta * sin(mu), -sin(mu) / beta, cos(mu))
    ax, bx, cx, dx = rot(10.0, 2pi * 0.31)
    ay, by, cy, dy = rot(5.0, 2pi * 0.27)
    ring = Linear6DSpec(matrix=[ax bx 0 0 0 0; cx dx 0 0 0 0; 0 0 ay by 0 0; 0 0 cy dy 0 0;
                                0 0 0 0 1.0 -alpha_c * C; 0 0 0 0 0 1.0])
    program = [2.5e9 + 1.0e7 * floor(n / 10) for n in 0:99]
    @knob tsme1.E0 = TurnProgram(program; name="tsme1")
    mach = Machine(Lattice(BeamLine("tsme1", ring); knob_root=:tsme1);
                   data=Dict(:design_references => Dict{Symbol,Any}(:tsme1 => ref)))
    fresh_rep() = (rng = Random.MersenneTwister(7); g(sig) = sig .* randn(rng, 256);
                   Phase6DRep(g(1.0e-4), g(1.0e-5), g(5.0e-5), g(1.0e-5), g(1.0e-2), g(1.0e-4)))
    task = TrackingTask(mach[:tsme1]; machine=mach, reference_program=ref)
    rep = fresh_rep()
    keep, epoch0 = _ts_bytes(rep), knob_epoch()
    report = measure_execution(task, rep; variants=_ts_me_cpu(1, 2), turns=10, repeats=2)
    @test turn_value("tsme1.E0", 0) == 2.5e9 && knob_epoch() == epoch0
    # Every call started from the caller's knobs: both variants ran, each repeat ended where its first call did.
    @test all(_ts_me_repeats, report.variants) && report.variants[2].matches
    @test _ts_bytes(rep) == keep && task.next_turn[] == 0
    # The caller's own next run from its turn 0 runs, and equals an unmeasured twin's from the same knobs.
    mine = fresh_rep()
    execute!(task, mine; turns=10)
    @test turn_value("tsme1.E0",task.next_turn[]) == 2.51e9 && knob_epoch() == epoch0
    twin = fresh_rep()
    execute!(TrackingTask(mach[:tsme1]; machine=mach, reference_program=ref), twin; turns=10)
    @test _ts_bytes(mine) == _ts_bytes(twin)
    @knob tsme1.E0 = 2.5e9
    # The snapshot and restore themselves: a move inside is undone, an untouched table is left as it is (no bump).
    state = Octopus._measure_knob_state()
    set_knob!("tsme1.E0", 3.0e9)
    @test Octopus._measure_restore_knobs!(state) && knob_value("tsme1.E0") == 2.5e9
    e = knob_epoch()
    @test !Octopus._measure_restore_knobs!(Octopus._measure_knob_state()) && knob_epoch() == e
end

@testset "Execution measurement: every timed call runs on a fresh copy, so a PIC StrongStrongTask with the default Green cache repeats its first call bitwise, while one task run twice over the window does not (R2-2)" begin
    # Reviewer R2's lead R2-2 (probe me_ss_pic_cache.jl): the timed calls reused the first call's task copy, whose
    # runtime cache holds the PIC Green cache the previous call grew, so they solved another problem than the call
    # whose result was compared and `compile_seconds` carried the cold-to-warm cache difference.
    sl = LongitudinalSlicing(nslices=5, method=:equal_count)
    solver = PICPoissonSolver(; grid=(32, 32), slicing=sl)          # green_cache on: the default
    l1 = (StrongStrongCollision(:ip; poisson_solver=solver), _ts_l6((0.55, 0.056, 12.7), (0.08, 0.14, -0.069)))
    l2 = (StrongStrongCollision(:ip; poisson_solver=solver), _ts_l6((0.8, 0.072, 90.9), (0.228, 0.210, -0.01)))
    # Gaussian beams of R2's probe (a smooth deterministic fixture leaves the cache's growth unexercised), drawn
    # once on a fresh stream and copied, so every run starts from the same coordinates.
    set_global_rng!(seed=5, method=:philox)
    draw(charge, mc2, E0) = Beam(2000, CPUThreadsExecutionPolicy(), Float64; beta=(0.55, 0.056, 12.7),
        alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0,
        charge=charge, mc2=mc2, E0=E0, npart=1.0e10)
    drawn = (draw(-1.0, EMASS_EV, 10.0e9), draw(1.0, PMASS_EV, 275.0e9))
    pair() = map(b -> Octopus._beam_with_rep(b, Phase6DRep(map(copy, coordinate_arrays(b.rep))...), CPUThreadsBackend), drawn)
    report = measure_execution(StrongStrongTask(l1, l2), pair()...; variants=_ts_me_cpu(1, 2), turns=3, repeats=2)
    @test all(_ts_me_repeats, report.variants)
    @test report.variants[2].judged_by === :bitwise && report.variants[2].matches
    # The anti-vacuity control: the state a copy would carry moves the result (one task, the same window twice).
    t = StrongStrongTask(l1, l2; policy=CPUThreadsExecutionPolicy(threads=1))
    a, c = pair(), pair()
    execute!(t, a...; turns=3, start_turn=0)
    execute!(t, c...; turns=3, start_turn=0)
    @test _ts_bytes(a[1]) != _ts_bytes(c[1])
end

@testset "Execution measurement: when either run does not repeat bitwise, a variant is judged within four times the larger of the two runs' own spreads, the verdict is the same in either order, and the report names the rule that judged it (R2-9, R2-11)" begin
    # Synthetic rows (a CUDA PIC run's nondeterminism is not reproducible on demand): one run's spread is 2 ulps on
    # px and 0 elsewhere, the other's 0 everywhere.
    row(c, ulps; nonfinite=0) = (beam=1, coordinate=c, bitwise=ulps == 0 && nonfinite == 0, max_ulps=Float64(ulps),
                                 fraction_differing=ulps == 0 ? 0.0 : 0.5, nonfinite_mismatch=nonfinite)
    coords = (:x, :px, :y, :py, :z, :pz)
    noisy = [row(c, c === :px ? 2 : 0) for c in coords]
    quiet = [row(c, 0) for c in coords]
    within = [row(c, c === :px ? 8 : 0) for c in coords]
    beyond = [row(c, c === :px ? 9 : 0) for c in coords]
    elsewhere = [row(c, c === :x ? 1 : 0) for c in coords]
    lost = [row(c, 0; nonfinite=c === :px ? 1 : 0) for c in coords]
    J = Octopus._measure_judgement
    ok, why, by = J(within, nothing, noisy, quiet)
    @test ok && by === :run_spread && occursin("within 4x the larger of the two runs' own run-to-run spreads", why)
    ok, why, by = J(beyond, nothing, noisy, quiet)
    @test !ok && by === :run_spread && occursin("px", why) && occursin("9.0 ulps", why) && occursin("4 x 2.0", why)
    # Symmetric: the same verdict and reason whichever run is the reference (R2-11).
    for rows in (within, beyond, elsewhere, lost)
        @test J(rows, nothing, noisy, quiet) == J(rows, nothing, quiet, noisy)
    end
    @test !J(elsewhere, nothing, noisy, quiet)[1]    # a coordinate both runs repeat bitwise stays bitwise
    @test !J(lost, nothing, noisy, quiet)[1]         # finite on one side only is never noise
    # Two runs that both repeat bitwise keep the bitwise judgement; a rule given by the caller decides either way.
    @test J(within, nothing, quiet, quiet)[3] === :bitwise && !J(within, nothing, quiet, quiet)[1]
    @test J(beyond, r -> r.max_ulps <= 10, noisy, quiet) == (true, "accepted by match_rule on every coordinate", :match_rule)
    @test Octopus._MEASURE_SPREAD_FACTOR == 4
end

@testset "Execution measurement: a run's own spread is recorded by the path the measurement takes, and the same two policies get the same verdict in either order (R2-11, R2-15)" begin
    # A variant whose runs do not repeat bitwise beside one whose do, on the CPU: a task-level action that moves
    # x by a few ulps from Julia's own RNG under a two-worker policy only (`_TSNoisyAtTwoWorkers`).
    task = TrackingTask((QuadrupoleSpec(; L=0.5, k1=0.3), DriftSpec(L=1.0));
                        hooks=(ScheduledAction(_TSNoisyAtTwoWorkers(), AlwaysSchedule()),))
    beam = _ts_beam(256, 0.7)
    first_quiet = measure_execution(task, beam; variants=_ts_me_cpu(1, 2), turns=3, repeats=3)
    first_noisy = measure_execution(task, beam; variants=_ts_me_cpu(2, 1), turns=3, repeats=3)
    q, n = first_quiet.variants
    # The spread as the run records it (`repeat_spread`, merged by `_measure_spread_merge` over the timed calls):
    # zero for the quiet policy, nonzero on the coordinates the noise reaches for the noisy one.
    @test _ts_me_repeats(q) && !_ts_me_repeats(n)
    @test [r.coordinate for r in n.repeat_spread if !r.bitwise] == [:x, :px]
    @test _ts_me_repeats(first_noisy.variants[2]) && !_ts_me_repeats(first_noisy.variants[1])
    # The same verdict in both orders (it was bitwise-and-excluded with the quiet run first, accepted within the
    # noisy run's spread with the noisy one first).
    @test n.judged_by === :run_spread && first_noisy.variants[2].judged_by === :run_spread
    @test n.matches && first_noisy.variants[2].matches
    # `_measure_spread_merge`, the merge the run applies, row by row to the largest.
    a = [(beam=1, coordinate=:x, bitwise=false, max_ulps=1.0, fraction_differing=0.5, nonfinite_mismatch=0)]
    b = [(beam=1, coordinate=:x, bitwise=true, max_ulps=0.0, fraction_differing=0.0, nonfinite_mismatch=2)]
    @test Octopus._measure_spread_merge(Any[], b) == b
    @test only(Octopus._measure_spread_merge(a, b)) ==
          (beam=1, coordinate=:x, bitwise=false, max_ulps=1.0, fraction_differing=0.5, nonfinite_mismatch=2)
    @test !isdefined(Octopus, :_measure_spread)      # the unused helper R2-15 found is gone
end

@testset "Execution measurement: best says what its compile term is, the code this process generated on a variant's first call, charged to the first variant that needed it (R2-7)" begin
    report = _ts_me_report((_ts_me_row("A", 10.0, 1.0), _ts_me_row("B", 0.0, 1.0)))
    shown = sprint(show, MIME"text/plain"(), best(report; planned_turns=5))
    @test occursin("compile is what this process generated on the variant's first call", shown)
    @test occursin("compare cold compile costs in a fresh process per variant", shown)
    @test occursin("process generated", string(@doc best))
end

@testset "Execution measurement on CUDA: a strong-strong PIC task records its reference's run-to-run spread, and a launch variant is judged by the rule the spread calls for (R2-9)" begin
    if CUDA_TESTS_ACTIVE
        CU = Octopus.CUDA
        cu(b) = Octopus._beam_with_rep(b, Phase6DRep((CU.CuArray(copy(a)) for a in coordinate_arrays(b.rep))...), CUDABackend)
        sl = LongitudinalSlicing(nslices=5, method=:equal_count)
        solver = PICPoissonSolver(; grid=(32, 32), slicing=sl)
        l1 = (StrongStrongCollision(:ip; poisson_solver=solver), _ts_l6((0.55, 0.056, 12.7), (0.08, 0.14, -0.069)))
        l2 = (StrongStrongCollision(:ip; poisson_solver=solver), _ts_l6((0.8, 0.072, 90.9), (0.228, 0.210, -0.01)))
        b1, b2 = map(cu, _ts_ss_beams(4000))
        report = measure_execution(StrongStrongTask(l1, l2), b1, b2;
                                   variants=["t128" => CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=128)),
                                             "t256" => CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=256))],
                                   turns=2, repeats=3)
        ref, v = report.variants
        @test length(ref.repeat_spread) == 12 && all(r -> r.nonfinite_mismatch == 0, ref.repeat_spread)
        # The rule follows the reference: bitwise when it repeats, its own spread times four when it does not.
        @test v.judged_by === (_ts_me_repeats(ref) && _ts_me_repeats(v) ? :bitwise : :run_spread)
        @test v.matches == Octopus._measure_judgement(v.comparison, nothing, ref.repeat_spread, v.repeat_spread)[1]
        @info "measure_execution, CUDA PIC: reference spread (max ulps) $(maximum(r.max_ulps for r in ref.repeat_spread)), " *
              "t256 against it $(maximum(r.max_ulps for r in v.comparison)), judged by $(v.judged_by): $(v.match_reason)"
        @test _ts_empty_admission()
    else
        @test_skip "CUDA not active: the CUDA PIC measurement testset did not run"
    end
end

@testset "Execution measurement on CUDA: a variant changing the launch geometry and the segments together is judged by G with the geometry named, and a StrongStrongTask's SegmentCuts variant is refused before any variant runs (R2-12, R2-13)" begin
    if CUDA_TESTS_ACTIVE
        CU = Octopus.CUDA
        rng = Octopus._cross_backend_point_rng()
        mixed = only(l for (k, l) in Octopus._cuda_split_point_lines(Float64) if k == "mixed line")
        beam() = Beam(Phase6DRep((CU.CuArray(copy(a)) for a in coordinate_arrays(Octopus._cuda_split_point_beam(Float64)))...),
                      CUDAExecutionPolicy(); reference=ReferenceParticle(:proton; E0=275.0e9))
        variants = ["one kernel" => CUDAExecutionPolicy(),
                    "t128" => CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=128)),
                    "t128 cut 11" => CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=128, segments=SegmentCuts(11)))]
        set_global_rng!(seed=rng.seed, method=rng.method)
        report = measure_execution(TrackingTask(mixed; loss_report=false), beam(); variants=variants, turns=1, repeats=1)
        geometry, both = report.variants[2], report.variants[3]
        @test all(r -> r.bitwise, geometry.comparison) && geometry.judged_by === :bitwise   # the geometry alone: bitwise
        @test !all(r -> r.bitwise, both.comparison)                                          # the cut moves (anti-vacuity)
        # R2-12: G judges the segments, the geometry named beside them (it was excluded as not bitwise).
        @test both.judged_by === :generic && both.matches
        @test occursin("also differs from the reference in its launch geometry (threads: threads 128 against 256)", both.match_reason)
        # R2-13: a `SegmentCuts` variant of a StrongStrongTask is refused by the task's own policy check before any
        # variant runs (it was refused at its own first call, after the reference had run): no variant fails, so
        # no error is logged, and the refusal names the variant.
        cu(b) = Octopus._beam_with_rep(b, Phase6DRep((CU.CuArray(copy(a)) for a in coordinate_arrays(b.rep))...), CUDABackend)
        la, lb = _ts_ss_lattices("TS_ME_SEG1", "TS_ME_SEG2")
        b1, b2 = map(cu, _ts_ss_beams())
        m = ""
        @test_logs min_level=Logging.Error begin
            m = _ts_msg(() -> measure_execution(StrongStrongTask(la, lb), b1, b2; variants=[CUDAExecutionPolicy(),
                              "cut" => CUDAExecutionPolicy(launch=CUDALaunchConfig(segments=SegmentCuts(2)))]))
        end
        @test startswith(m, "ArgumentError: measure_execution: variant 2 (cut): `segments = ") && occursin("StrongStrongTask", m)
        @test _ts_empty_admission()
    else
        @test_skip "CUDA not active: the combined-variant and strong-strong segments measurement testset did not run"
    end
end

@testset "Execution measurement on CUDA: two launch geometries of one TrackingTask agree as independent runs do, and a CPU variant tracks a copy moved to host storage" begin
    if CUDA_TESTS_ACTIVE
        cu_beam(s) = Beam(Phase6DRep(map(Octopus.CUDA.CuArray, _ts_coords(2048, s, Float64))...), CUDABackend;
                          reference=_TS_PROTON, npart=1.0e10)
        mk_task(policy=nothing) = TrackingTask(_ts_me_line(MomentObserver(; name="me_line")); policy=policy,
                                               artifact=RunArtifact(; storage=:memory))
        task = mk_task()
        beam = cu_beam(0.7)
        keep = _ts_me_host(beam)
        geometries = (CUDALaunchConfig(threads=128), CUDALaunchConfig(threads=256, blocks=4))
        variants = ["t128" => CUDAExecutionPolicy(launch=geometries[1]), "t256b4" => CUDAExecutionPolicy(launch=geometries[2]),
                    "cpu" => CPUThreadsExecutionPolicy(threads=2)]
        report = measure_execution(task, beam; variants=variants, turns=2, repeats=2)
        @test _ts_me_host(beam) == keep && task.next_turn[] == 0 && task.runtime_entries_cache[] === nothing
        @test [v.backend for v in report.variants] == [CUDABackend, CUDABackend, CPUThreadsBackend]
        @test [v.storage_moved for v in report.variants] == [false, false, true]
        @test only(e for e in report.variants[2].configuration if e.name === :threads).resolved == 256
        @test only(e for e in report.variants[2].configuration if e.name === :blocks).resolved == 4
        @test report.environment.cuda_device isa String && all(_ts_me_repeats, report.variants)
        finals = map(geometries) do g
            b = cu_beam(0.7)
            execute!(mk_task(CUDAExecutionPolicy(launch=g)), b; turns=2)
            _ts_me_host(b)
        end
        @test [r.bitwise for r in report.variants[2].comparison] == [_ts_me_bitwise(finals[2][k], finals[1][k]) for k in 1:6]
        @test report.variants[2].matches == all(r -> r.bitwise, report.variants[2].comparison)
        @test report.variants[3].judged_by === :generic && report.variants[3].matches
        strict = measure_execution(task, beam; variants=reverse(variants[2:3]), turns=2, repeats=1,
                                   match_rule=r -> false)
        @test !strict.variants[2].matches && strict.variants[2].judged_by === :match_rule
        @test all(r -> r.nonfinite_mismatch == 0, report.variants[3].comparison)
        @test _ts_empty_admission()
    else
        @test_skip "CUDA not active: the CUDA measurement testset did not run"
    end
end

@testset "Task selection: the admission table is empty late in the suite" begin
    # Ruling 32: pinned once late in the suite as well (this file runs last): every execute! the suite ran
    # released its storage identities and its resolved attachments.
    @test isempty(Octopus._ADMITTED_STORAGE) && isempty(Octopus._RESOLVED_LATTICES)
end

@testset "Both collision slots accept explicit and attached replacement windows" begin
    mktempdir() do dir
        for slot in 1:2, attached in (true, false)
            la, lb = _ts_ss_lattices()
            beams = _ts_ss_beams()
            la.beam, lb.beam = beams
            path = joinpath(dir, "pair_$(slot)_$(attached).h5")
            t = StrongStrongTask(la, lb; artifact=RunArtifact(path; append=true))
            execute!(t)
            old = _ts_bytes(beams[slot])
            ref = slot == 1 ? ReferenceParticle(:electron; E0=11e9) : ReferenceParticle(:proton; E0=250e9)
            new = _ts_beam(beams[slot].n_global, 1.5; ref)
            current = Base.setindex(beams, new, slot)
            control = deepcopy(current)
            execute!(StrongStrongTask(la.line,lb.line),control...;start_turn=1)
            if attached
                (la,lb)[slot].beam = new
                execute!(t)
            else
                execute!(t,current...)
            end
            @test t.next_turn[] == 2 && old == _ts_bytes(beams[slot])
            @test map(_ts_bytes,current) == map(_ts_bytes,control)
            out = TaskOutput(path)
            @test read(out,:execution).start_turn == [0,1]
            recipes = read(out,:beam_recipes)
            @test recipes.turn == [0,0,1,1] && recipes.beam == [1,2,1,2]
            @test recipes.recipe == [b.recipe for b in (beams...,current...)]
            rows = read(out,:beam_references)
            @test rows.current_value == [b.reference.E0 for b in (beams...,current...)]
            @test rows.profile == fill("none",4)
        end
    end
end
