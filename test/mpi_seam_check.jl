# Child process for the suite's multi-process section: the one place the MPI
# half of the seam and the sharded tracking path actually execute.
#
# Run by `test/runtests.jl` under MPICH_jll's `mpiexec` at one, two and four
# ranks under the policy's default shard rule, and at two and three ranks
# under `OCTOPUS_MPI_CHECK_SHARD=balanced` -- the three-rank launch needs it,
# because the default rule refuses a rank count that does not divide the 64
# reduction chunks, and the suite launches that refusal too. Also runnable by
# hand:
#
#     mpiexec -n 2 julia --project=<env with Octopus and MPI> test/mpi_seam_check.jl
#     OCTOPUS_MPI_CHECK_SHARD=balanced mpiexec -n 3 julia --project=<...> test/mpi_seam_check.jl
#
# Every line it prints that the suite asserts on begins with `MPI-`. It exits
# non-zero on the first failure, so a rank that dies takes the launcher down
# with it rather than hanging the others at the next collective.
#
# Those lines go to a PER-RANK FILE, not to the shared stdout the launcher
# merges. Measured 2026-09-06 over twenty child runs: three came back corrupted
# -- two receipts concatenated with the newline lost, one truncated mid-line,
# and one with bytes dropped so a rank's value never appeared -- because a
# launcher forwarding several processes through one stream interleaves and
# drops under load. Every value that survived was correct, so the pin that read
# that stream reported a broken bit-identity claim about arithmetic that was
# never wrong, roughly one gate in ten. Bytes go MISSING, so no cleverer parse
# of the merged stream would have been safe either. `OCTOPUS_MPI_RECEIPT_DIR`
# names the directory; the suite makes a fresh one per launch and reads
# `rank_<r>.txt` back in rank order. Run by hand without it and the receipts
# go to stdout as before, which is fine for reading but not for asserting on.
using Octopus
using MPI
using Printf
using Logging

include(joinpath(@__DIR__, "mpi_seam_check_fixture.jl"))

# The shard rule this run requests, from the environment the parent sets:
# `chunk_aligned` (the policy's default: whole reduction chunks per rank, a
# rank count that does not divide them refused by name) or `balanced` (any
# rank count: the aligned rule where the count divides the chunks, equal
# contiguous ranges with a rank-ordered fold where it does not). ONE helper
# builds every multi-process policy below, and the suite holds this file to
# that, so no section can run the default rule under a launch the parent
# believes ran the other; every shard range a section derives for itself
# names the same rule, for the same reason.
const _CHECK_SHARD = Symbol(get(ENV, "OCTOPUS_MPI_CHECK_SHARD", "chunk_aligned"))
mp_policy(; kw...) = MultiProcessExecutionPolicy(; shard=_CHECK_SHARD, kw...)

# MPI is initialised HERE rather than left to the policy's first activation,
# because the receipt file is named by rank and has to exist before the first
# receipt is written. `MPI.Init` is idempotent through `MPI.Initialized()` and
# the extension's own activation does exactly this call, so nothing downstream
# can tell the difference.
MPI.Initialized() || MPI.Init(threadlevel = :funneled)

const _RECEIPT_DIR = get(ENV, "OCTOPUS_MPI_RECEIPT_DIR", "")
const _RECEIPT_IO = if isempty(_RECEIPT_DIR)
    nothing
else
    mkpath(_RECEIPT_DIR)
    open(joinpath(_RECEIPT_DIR, "rank_$(MPI.Comm_rank(MPI.COMM_WORLD)).txt"), "w")
end
if _RECEIPT_IO !== nothing
    # Every receipt site writes with `println`/`@printf` to `stdout`, so one
    # redirect moves all of them at once and no call site has to know. stderr
    # is left alone: a rank that dies still says so on the stream the launcher
    # merges, which is what that stream is good for.
    redirect_stdout(_RECEIPT_IO)
    atexit(() -> (flush(_RECEIPT_IO); close(_RECEIPT_IO)))
end

# A failure goes to BOTH: the file, so the suite's assertions see it, and
# stderr, so it is visible in the launcher's output even if the process dies
# before the receipt file is flushed.
function fail(msg)
    println("MPI-CHECK FAIL ", msg)
    flush(stdout)
    _RECEIPT_IO === nothing || flush(_RECEIPT_IO)
    println(stderr, "MPI-CHECK FAIL ", msg)
    flush(stderr)
    exit(1)
end

"""
    refusal_direction(f, token) -> Bool

Run `f()` and say which way it went: `true` when it threw the expected
refusal, an `ArgumentError` whose message carries `token`; `false` when it
ran. ANY other exception fails the child by name, with the exception's text.

Every refusal arm below wrote this fold inline as
`err isa ArgumentError && occursin(token, ...)` until the 2026-10-19 fix
batch, and that fold maps an unrelated crash to `false` -- the value the "runs
at one rank" half expects -- so a fixture that crashed at one rank passed that
half. Both action fixtures did (F-222): `BeamSwapAction(identity)` threw a
`MethodError` and the line-action task threw the artifact-view
`ArgumentError`, and the child printed `action=false` as if they had run.
"""
function refusal_direction(f, token::AbstractString)
    try
        f()
        return false
    catch err
        text = sprint(showerror, err)
        err isa ArgumentError && occursin(token, text) && return true
        fail("expected the \"$(token)\" refusal or a clean run, got " *
             "$(nameof(typeof(err))): $(first(text, 600))")
    end
end

"""
A solver nobody has divided, standing in for the one someone adds next.

Declared in the CHILD and nowhere else: it exists only to exercise the
throwing half of `_reject_undivided_solver`, which no solver in the roster can
reach any more, and a new `AbstractPoissonSolver` subtype visible to the parent
would be picked up by the suite's solver-tree coverage tripwires and demand a
contract, a schema and a backend it has no business having.
"""
struct _MPICheckUndividedSolver <: Octopus.AbstractPoissonSolver end

# Labelling comes from the communicator, not from `Octopus._mp_rank()`: that
# accessor reads the policy in force and correctly reports a single process
# OUTSIDE an execution scope, which is where these lines are printed. MPI is
# initialised at the top of this file for the receipt path, so the guard is
# now belt and braces rather than load-order care.
child_rank() = MPI.Initialized() ? MPI.Comm_rank(MPI.COMM_WORLD) : 0

# The extension must be LOADED, not merely resolvable: a child that silently
# ran the serial passthrough would report `nranks = 1` and pass every
# rank-agnostic assertion below while proving nothing about MPI.
ext = Base.get_extension(Octopus, :OctopusMPIExt)
ext === nothing && fail("OctopusMPIExt is not loaded in the child process")

# The run artifacts the steps below write (3b, 3c, 4b, 4c) land in a
# PER-LAUNCH directory every rank names alike: the parent's receipt directory
# when there is one (fresh per launch, `mktempdir()` in `run_ranks`), else one
# rank 0 makes and broadcasts, so a hand run leaves nothing behind either.
# They were FIXED names under the shared `tempdir()`
# (`octopus_mpi_seam_check_3c.h5` and siblings) until the 2026-10-19 fix
# batch, and two children on one machine overwrote each other's files:
# measured 2026-10-19, when a second suite's launcher testset failed on the
# first suite's artifacts (F-223). Through `MPI` directly, not the seam: the
# policy scope that makes `_mp_bcast` a collective is not in force here.
const _ARTIFACT_DIR = if isempty(_RECEIPT_DIR)
    MPI.bcast(child_rank() == 0 ? mktempdir() : "", 0, MPI.COMM_WORLD)
else
    _RECEIPT_DIR
end

rep = Phase6DRep([1.0e-4], [0.0], [0.0], [0.0], [0.0], [0.0])
resolved = Octopus._resolve_execution_policy(mp_policy(), rep)
audit = ExecutionAudit()

with_execution_audit(audit) do
    Octopus._with_execution_policy(resolved) do
        nranks = Octopus._mp_nranks()
        rank = Octopus._mp_rank()

        # --- the seam ---------------------------------------------------
        #
        # Rank r contributes 10^r, so the total names every contributing rank
        # in its digits and a dropped or doubled rank is visible rather than
        # merely wrong in the last bits.
        contribution = [Float64(10.0^rank), Float64(rank + 1)]
        Octopus._mp_allsum!(contribution)
        expected = [sum(10.0^r for r in 0:(nranks - 1)), sum(1.0 * (r + 1) for r in 0:(nranks - 1))]
        contribution == expected ||
            fail("allsum on rank $(rank): got $(contribution), expected $(expected)")

        lanes = [Float64(rank + 1), Float64(-(rank + 1))]
        Octopus._mp_lane_fold!(lanes)
        lane_expected = [sum(1.0 * (r + 1) for r in 0:(nranks - 1)),
                         -sum(1.0 * (r + 1) for r in 0:(nranks - 1))]
        lanes == lane_expected ||
            fail("lane fold on rank $(rank): got $(lanes), expected $(lane_expected)")

        lo, hi = Octopus._mp_allminmax(Float64(rank), Float64(rank))
        (lo == 0.0 && hi == Float64(nranks - 1)) ||
            fail("allminmax on rank $(rank): got ($(lo), $(hi))")

        carried = [Float64(rank), Float64(rank)]
        Octopus._mp_bcast!(carried)
        carried == [0.0, 0.0] || fail("bcast on rank $(rank): got $(carried)")
        Octopus._mp_bcast(rank) == 0 || fail("scalar bcast on rank $(rank)")
        Octopus._mp_barrier()

        receipts = filter(r -> r.consumer === :multi_process_communicator,
                          execution_receipts(audit))
        isempty(receipts) && fail("no communicator receipt")
        receipt = last(receipts)
        receipt.values.resolved_by === :mpi_communicator ||
            fail("receipt says $(receipt.values.resolved_by), not :mpi_communicator")
        receipt.values.nranks == nranks && receipt.values.rank == rank ||
            fail("receipt disagrees with the communicator")
        # The shard rule, as the receipt records it: the request is the one
        # this child was given, and the alignment in force follows the rule
        # (whole chunks under the default always, under `:balanced` exactly
        # when the rank count divides them). Then the rule is APPLIED to the
        # fixture's beam size at this rank count before any OK is written: a
        # count the requested rule refuses fails the child here, by the rule's
        # own message, rather than at the first `Beam(...)` below with an OK
        # receipt already on file.
        receipt.values.shard === _CHECK_SHARD ||
            fail("receipt says shard=$(receipt.values.shard), not $(_CHECK_SHARD)")
        expected_aligned = _CHECK_SHARD === :chunk_aligned || Octopus._REDUCTION_CHUNKS % nranks == 0
        receipt.values.chunk_aligned === expected_aligned ||
            fail("receipt says chunk_aligned=$(receipt.values.chunk_aligned) at $(nranks) rank(s) under $(_CHECK_SHARD)")
        try
            Octopus._mp_shard_range(_mpi_check_global_n(), nranks, rank; shard=_CHECK_SHARD)
        catch err
            fail("the $(_CHECK_SHARD) shard rule refused $(nranks) rank(s): " * sprint(showerror, err))
        end

        @printf("MPI-CHECK rank=%d nranks=%d resolved_by=%s OK\n",
                rank, nranks, receipt.values.resolved_by)
        @printf("MPI-SHARD rank=%d nranks=%d shard=%s chunk_aligned=%s OK\n",
                rank, nranks, receipt.values.shard, receipt.values.chunk_aligned)
    end
end

# --- the migration exchange keeps one buffer per role, whatever the column count ---
#
# `_mp_exchange_columns` is step 4d's migration: every turn ships the particles
# that change slice or rank as whole columns, and their count is different every
# turn. Until the 2026-11-23 fix the extension cached its send and receive
# matrices per (role, eltype, rows, COLUMNS), so every turn retained one or two
# fresh `8 x n` matrices for the life of the process: 530 entries and 1587 MiB
# per rank after 300 turns at two ranks on the owner's scan case, and a 64-rank
# Perlmutter node out of memory between turns 4000 and 4999
# (`docs/history/multi_process_exchange_leak_2026_11_23.md`). Forty exchanges
# with forty different column counts must leave the cache with at most one send
# and one receive buffer for this (eltype, rows), and every delivery is checked
# against the documented layout: sender rank order, the sender's column order.
# The all-sum cache, keyed by padded length and block, is reported beside it.
Octopus._with_execution_policy(resolved) do
    nranks = Octopus._mp_nranks()
    rank = Octopus._mp_rank()
    before = length(ext._MP_EXCHANGE_BUFFERS)
    trials = 40
    for trial in 1:trials
        n = 50 + 7 * trial + rank                  # a new count every call, as the migration's is
        cols = Matrix{Float64}(undef, 3, n)
        dest = Vector{Int}(undef, n)
        for j in 1:n
            dest[j] = (j + rank) % nranks
            cols[1, j] = rank; cols[2, j] = j; cols[3, j] = trial
        end
        received, counts = Octopus._mp_exchange_columns(cols, dest)
        expected_counts = [count(j -> (j + q) % nranks == rank, 1:(50 + 7 * trial + q)) for q in 0:(nranks - 1)]
        counts == expected_counts ||
            fail("exchange counts on rank $(rank), trial $(trial): got $(counts), expected $(expected_counts)")
        size(received, 1) == 3 && size(received, 2) == sum(counts) ||
            fail("exchange size on rank $(rank), trial $(trial): $(size(received)) for counts $(counts)")
        col = 0
        for q in 0:(nranks - 1), j in 1:(50 + 7 * trial + q)
            (j + q) % nranks == rank || continue
            col += 1
            (received[1, col] == q && received[2, col] == j && received[3, col] == trial) ||
                fail("exchange layout on rank $(rank), trial $(trial), column $(col): got $(received[:, col]), expected [$(q), $(j), $(trial)]")
        end
    end
    after = length(ext._MP_EXCHANGE_BUFFERS)
    bytes = sum(sizeof, values(ext._MP_EXCHANGE_BUFFERS); init=0)
    @printf("MPI-XCHG rank=%d nranks=%d trials=%d buffers_before=%d buffers_after=%d bytes=%d allsum_buffers=%d OK\n",
            rank, nranks, trials, before, after, bytes, length(ext._MP_ALLSUM_BUFFERS))
end

# --- bounded initialization: the constructor returns this rank's shard ---
#
# The undivided reference uses a backend tag, so it does not request an
# ordinary CPU policy inside an MPI launcher. Each constructor below runs
# outside a policy scope: it must open the communicator itself. Global
# population/count receipts are checked beside local coordinates, since a
# constructor that returned every particle on every rank could otherwise
# pass a same-seed comparison. No parent parsing depends on this new marker;
# any failed property exits through fail() before the existing seam finishes.
let rank = child_rank(), nranks = MPI.Comm_size(MPI.COMM_WORLD)
    policy = mp_policy(threads=1, ranks=nranks)
    lower = (-1.0, -0.5, 0.0, -0.5, 0.125, 0.0)
    upper = (1.0, 0.5, 1.0, 0.5, 0.125, 0.0)
    counts = (5, 3, 3, 2, 1, 1)
    spacing = (0.5, 0.5, 0.5, 1.0, 0.0, 0.0)
    rid = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)
    checked = 0
    for T in (Float32, Float64), form in (:uniform, :grid_size, :grid_step)
        distribution = form === :uniform ? :uniform : :grid
        constructor = if form === :uniform
            # An odd count straddles the fixed chunk partition differently
            # at one, two and four ranks, and the balanced partition at
            # three; physical population stays global.
            backend -> Beam(257, backend, T; distribution=:uniform,
                lower=lower, upper=upper, rng_id=rid, npart=7.0e10)
        elseif form === :grid_size
            backend -> Beam(backend, T; lower=lower, upper=upper, grid_size=counts)
        else
            backend -> Beam(backend, T; lower=lower, upper=upper, grid_step=spacing)
        end
        whole = constructor(CPUThreadsBackend)
        holder = Ref{Any}()
        init_audit = with_execution_audit() do
            holder[] = constructor(policy)
        end
        shard = holder[]
        global_n = length(whole.rep)
        expected_range = Octopus._mp_shard_range(global_n, nranks, rank; shard=_CHECK_SHARD)
        length(shard.rep) == length(expected_range) ||
            fail("bounded initialization $(form)/$(T) rank $(rank): wrong local count")
        for (local_values, all_values) in zip(coordinate_arrays(shard), coordinate_arrays(whole))
            local_values == all_values[expected_range] ||
                fail("bounded initialization $(form)/$(T) rank $(rank): coordinates differ from the undivided slice")
        end
        expected_population = form === :uniform ? T(7.0e10) : T(global_n)
        Octopus._beam_scalars(shard).npart == expected_population ||   # the coordinate type's population (`params`, a view deprecated in API migration stage 4, was removed in the API cleanup)
            fail("bounded initialization $(form)/$(T) rank $(rank): physical population became local")
        receipts = filter(r -> r.consumer === :beam_initialization, execution_receipts(init_audit))
        length(receipts) == 1 || fail("bounded initialization $(form)/$(T): expected one initialization receipt")
        receipt = only(receipts)
        receipt.backend === CPUThreadsBackend && receipt.values.distribution === distribution &&
            receipt.values.n_macro == global_n && receipt.values.coordinate_type === T ||
            fail("bounded initialization $(form)/$(T): receipt does not describe the global construction")
        checked += 1
    end
    @printf("MPI-BOUNDINIT rank=%d nranks=%d cases=%d OK\n", rank, nranks, checked)
end

# --- persistent particle tunes: global slots, empty shards, all-rank refusal ---
include(joinpath(@__DIR__, "particle_tunes_probe.jl"))
let rank = child_rank(), nranks = MPI.Comm_size(MPI.COMM_WORLD)
    policy = mp_policy(threads=1, ranks=nranks)
    checked = 0
    for T in (Float64, Float32), n in (17, 2)
        result = pt_probe_dense(policy; T=T, n=n, turns=3, rank=rank, nranks=nranks)
        result.comparison.equal || fail("particle-tune dense oracle differs on rank $(rank): $(result.comparison)")
        table = only(result.tables)
        interval = Octopus._mp_shard_range(n, nranks, rank; shard=_CHECK_SHARD)
        table.global_range == interval && table.global_particles == n || fail("particle-tune global interval is wrong")
        table.local_particles == length(interval) || fail("particle-tune local count is wrong")
        for (local_labels, global_labels) in zip(values(table.tunes), values(result.labels))
            local_labels == global_labels[interval] || fail("particle-tune global direct-array slice is wrong")
        end
        receipts = filter(r -> r.consumer === :particle_tune_initialization, result.receipts)
        length(receipts) == 1 || fail("particle-tune preparation did not record exactly once")
        receipt = only(receipts)
        receipt.values.global_n == n && receipt.values.n_local == length(interval) &&
            receipt.values.index_offset == first(interval)-1 || fail("particle-tune MPI receipt does not match the actual shard")
        checked += 1
    end
    # Uneven shards compare the same keyed sampler against an undivided task.
    # The serial reference runs outside the MPI policy scope on each rank, so
    # it cannot inherit the shard-offset route it is intended to check.
    for T in (Float64, Float32)
        n = 17
        spec = Linear6DSpec{T}(; pt_probe_optics(T)...,
            particle_tunes=(nux=TuneDistribution(PTProbeVariableDraws()),
                            nuz=TuneDistribution(PTProbeUniform(-0.02, -0.01))),
            rng_id=UInt64(0x5054554e) + UInt64(T === Float32))
        initial = pt_probe_initial(T; n=n)
        local_rep = pt_probe_copy(initial, policy; rank=rank, nranks=nranks)
        sharded = TrackingTask((spec,); policy=policy)
        set_global_rng!(seed=pt_probe_seed(), method=:philox)
        execute!(sharded, local_rep; turns=1, start_turn=11)
        saved = only(particle_tune_tables(sharded))
        execute!(sharded, local_rep; turns=2)
        only(particle_tune_tables(sharded)).tunes == saved.tunes || fail("particle tunes redrew across MPI continuation")
        serial = TrackingTask((spec,); policy=CPUThreadsExecutionPolicy(threads=1))
        whole = pt_probe_copy(initial, CPUThreadsExecutionPolicy(threads=1))
        set_global_rng!(seed=pt_probe_seed(), method=:philox)
        execute!(serial, whole; turns=3, start_turn=0)
        reference = only(particle_tune_tables(serial))
        interval = Octopus._mp_shard_range(n, nranks, rank; shard=_CHECK_SHARD)
        for (local_labels, global_labels) in zip(values(saved.tunes), values(reference.tunes))
            local_labels == global_labels[interval] || fail("MPI RNG used local rather than global particle IDs")
        end
        pt_probe_difference(pt_probe_rows(local_rep), pt_probe_rows(whole)[interval, :], T; turns=3).equal || fail("MPI sampled map differs from undivided response")
        checked += 1
    end
    # A sampler failure on exactly one rank must make every rank refuse before
    # installing a table. Four ranks, in the suite launcher, cover asymmetric
    # failures that a two-rank mutual-mismatch fixture cannot represent.
    n = 17
    initial = pt_probe_initial(Float64; n=n)
    calls = Ref(0)
    source = (nux=(args...) -> (calls[] += 1; rank == nranks-1 && calls[] == 2 ? NaN : 0.2),)
    refusing = TrackingTask((Linear6DSpec(; pt_probe_optics(Float64)..., particle_tunes=source),); policy=policy)
    rep = pt_probe_copy(initial, policy; rank=rank, nranks=nranks)
    before = pt_probe_rows(rep)
    refusal_direction(() -> execute!(refusing, rep; turns=1), "particle-tune initialization failed") || fail("one-rank callback failure was accepted")
    all(t -> !t.bound, particle_tune_tables(refusing)) || fail("one-rank callback failure partially committed labels")
    isequal(pt_probe_rows(rep), before) || fail("one-rank callback failure applied a map")
    # On retry, the same source no longer fails (its call counter passed two).
    execute!(refusing, rep; turns=1)
    only(particle_tune_tables(refusing)).bound || fail("valid MPI retry did not initialize")
    finite_calls = Ref(0)
    finite = TrackingTask((Linear6DSpec(; pt_probe_optics(Float64)...,
        particle_tunes=(nuy=(args...) -> (finite_calls[] += 1; 0.3),)),); policy=policy)
    dead = pt_probe_copy(initial, policy; rank=rank, nranks=nranks)
    rank == nranks-1 && (dead.z[end] = NaN)
    refusal_direction(() -> execute!(finite, dead; turns=1), "entrance validation failed") || fail("nonfinite entrance on one rank was accepted")
    finite_calls[] == 0 || fail("callback ran before collective finite-entrance verdict")
    schema_checks = 0
    if nranks > 1
        for case in (:presence, :planes, :stream, :nominal, :seed, :method, :optics, :precision)
            optics = pt_probe_optics(Float64)
            spec = if case === :presence
                rank == 0 ? Linear6DSpec(; optics..., particle_tunes=(nux=0.21,)) : Linear6DSpec(; optics...)
            elseif case === :planes
                Linear6DSpec(; optics..., particle_tunes=rank == 0 ? (nux=0.21,) : (nuy=0.21,))
            elseif case === :stream
                Linear6DSpec(; optics..., particle_tunes=(nux=TuneDistribution(PTProbeUniform(0.2, 0.21)),),
                    rng_id=rank == 0 ? 0x505470 : 0x505471)
            elseif case === :nominal
                changed = merge(optics, (dmu=rank == 0 ? optics.dmu : (optics.dmu[1], optics.dmu[2]+0.1, optics.dmu[3]),))
                Linear6DSpec(; changed..., particle_tunes=(nux=0.21,))
            elseif case === :optics
                changed = merge(optics, (beta2=rank == 0 ? optics.beta2 : (2.3, optics.beta2[2], optics.beta2[3]),))
                Linear6DSpec(; changed..., particle_tunes=(nux=0.21,))
            elseif case === :precision
                T = rank == 0 ? Float64 : Float32
                Linear6DSpec{T}(; pt_probe_optics(T; unit=true)...,
                    particle_tunes=(nux=T(0.25), nuy=T(0.375), nuz=T(-0.03125)))
            else
                Linear6DSpec(; optics..., particle_tunes=(nux=TuneDistribution(PTProbeUniform(0.2, 0.21)),), rng_id=0x505472)
            end
            set_global_rng!(seed=case === :seed && rank != 0 ? pt_probe_seed()+1 : pt_probe_seed(),
                method=case === :method && rank != 0 ? :splitmix : :philox)
            inconsistent = TrackingTask((spec,); policy=policy)
            fixture = case === :precision && rank != 0 ? pt_probe_initial(Float32; n=n) : initial
            trial = pt_probe_copy(fixture, policy; rank=rank, nranks=nranks)
            saved_rows = pt_probe_rows(trial)
            token = case === :presence ? "presence or task state differs" : "differ across MPI ranks"
            refusal_direction(() -> execute!(inconsistent, trial; turns=1), token) || fail("MPI particle-tune $(case) mismatch was accepted")
            isequal(pt_probe_rows(trial), saved_rows) || fail("MPI particle-tune $(case) mismatch moved coordinates")
            all(t -> !t.bound, particle_tune_tables(inconsistent)) || fail("MPI particle-tune $(case) mismatch installed a table")
            schema_checks += 1
        end
    end
    @printf("MPI-TUNES rank=%d nranks=%d cases=%d schema_checks=%d one_rank_failure=true empty_shards=true OK\n", rank, nranks, checked, schema_checks)
end

include(joinpath(@__DIR__, "mpi_program_check.jl"))

# --- coherent turn values on sharded beams ---------------------------------
let rank = child_rank(), nranks = MPI.Comm_size(MPI.COMM_WORLD)
    policy(k) = mp_policy(threads=1, ranks=nranks, turn_value_buffer=k)
    # One source supplies the body and its placement on both beams.
    line(T, x) = (ThinCrabCavitySpec{1,T}(394e6; strengthX=(1e-4,), phase=(x,),x_offset=x*1e-4),)
    make(x, k=0; artifact=nothing) = TrackingTask(line(Float64, x); policy=policy(k), loss_report=false, artifact)
    function window(k, task, beams, first_turn, turns; start_turn=nothing,
                    resolved=k === :auto ? turns : min(turns, k))
        audit = with_execution_audit(() -> execute!(task, beams...; turns, start_turn))
        comm = only(r.values for r in execution_receipts(audit) if r.consumer === :multi_process_communicator)
        comm.resolved_by === :mpi_communicator && comm.nranks == nranks && comm.rank == rank &&
            comm.shard === _CHECK_SHARD ||
            fail("turn values did not run under the requested communicator")
        plans = [r.values for r in execution_receipts(audit) if r.consumer === :turn_values]
        getproperty.(plans, :beam) == collect(eachindex(beams)) || fail("missing turn-value plan")
        rows = max(1, resolved)
        if nranks > 1
            digests = count(r -> r.consumer === :multi_process_collective &&
                            r.values.kind === :allmin && r.values.count == 3, execution_receipts(audit))
            digests == length(plans)*cld(turns,rows) || fail("wrong number of fill digest votes: $digests")
        end
        for r in plans
            r.active && r.first_turn == first_turn && r.turns == turns &&
                r.requested_turn_value_buffer === k && r.turn_value_buffer == r.lookahead == resolved &&
                r.rows == rows && r.fills == cld(turns, rows) &&
                r.row_bytes > 0 && r.bytes == rows * r.row_bytes && r.budget == 64 * 1024^2 ||
                fail("wrong turn-value receipt for buffer $k at turn $first_turn: $r")
        end
        return sum(r.row_bytes for r in plans)
    end

    # Addressable input can jump. Replay the same turns with fresh numeric
    # cavities, retaining the two-turn prefix for the interrupted runs below.
    buffers = (0, 1, 7, :auto)
    numeric = _mpi_check_build_beam(policy(0))
    for turn in 0:1
        execute!(make(0.1 * turn), numeric; start_turn=turn)
    end
    prefix = map(copy, coordinate_arrays(numeric))
    for turn in 4:12
        execute!(make(0.1 * turn), numeric; start_turn=turn)
    end
    for k in buffers
        beam = _mpi_check_build_beam(policy(k))
        path = _mpi_check_artifact_path(_ARTIFACT_DIR, "turn_jump_$k")
        art = RunArtifact(path; append=true, record_turn_values=false, machine_snapshot=false)
        live = make(TurnValue(n -> 0.1 * n; name="coherent", nominal=0.2), k; artifact=art)
        window(k, live, (beam,), 0, 2)
        isequal(coordinate_arrays(beam), prefix) || fail("turn value differs from numeric replay")
        window(k, live, (beam,), 4, 9; start_turn=4)
        isequal(coordinate_arrays(beam), coordinate_arrays(numeric)) || fail("turn-value reposition failed at $k")
        if rank == 0
            records = turn_value_provenance(path)
            [r.first_turn for r in records] == [0, 4] &&
                all(r -> !r.recording && r.rows == 0 && r.values === r.fields === nothing, records) ||
                fail("wrong provenance with recording off at buffer $k")
        end
    end

    # An unrelated task can use a different fraction of each rank's
    # process budget. Both beams still need identical fill boundaries.
    let budget = Octopus._TURN_VALUE_BUFFER_BUDGET, holder = Octopus._TurnStreams()
        pair() = StrongStrongTask(ntuple(_ -> line(Float64,0.1 * TURN),2)...;
                                  policy=policy(:auto), loss_report=false)
        beams() = ntuple(_ -> _mpi_check_build_beam(policy(:auto)),2)
        reference = beams()
        bytes = window(:auto,pair(),reference,0,5)
        for width in (0,2)
            actual = beams()
            try
                if rank == nranks-1
                    Octopus._reserve_turn_buffer!(holder,:auto,1,budget-width*bytes)
                end
                window(:auto,pair(),actual,0,5; resolved=width)
                Octopus._TURN_BUFFER_RESERVED[] == holder.reserved || fail("turn buffer leaked")
                all(isequal(coordinate_arrays(x),coordinate_arrays(y)) for (x,y) in zip(actual,reference)) ||
                    fail("automatic turn buffer changed coordinates at width $width")
            finally
                Octopus._discard_turn_streams!(holder)
            end
        end
    end

    # A marker-free pair isolates the two refreshes from solver reductions.
    # Both beams share the same generators. The independent single-beam run
    # has no recorder, while rank zero saves both beams with a flush boundary
    # deliberately different from the seven-row fill.
    phase() = RandomWalk(0.01; rng_id=0x5171, name="walk") +
              OrnsteinUhlenbeck(0.02, 2.0; rng_id=0x5172, name="ou")
    windows = ((0, 9), (9, 3))
    cases = 0
    for T in (Float32, Float64)
        baseline = Any[]
        saved = nothing
        for k in buffers
            p = policy(k)
            path = _mpi_check_artifact_path(_ARTIFACT_DIR, "turns_$(T)_$k")
            art = RunArtifact(path; append=true, capacity=4, record_turn_values=true, machine_snapshot=false)
            shared = line(T, phase())
            pair = StrongStrongTask(shared, shared; policy=p, artifact=art, loss_report=false)
            single = TrackingTask(line(T, phase()); policy=p, loss_report=false)
            one, two, three = ntuple(_ -> _mpi_check_build_beam(p, T), 3)
            for (i, (first_turn, turns)) in enumerate(windows)
                window(k, single, (one,), first_turn, turns)
                window(k, pair, (two, three), first_turn, turns)
                coords = coordinate_arrays(one)
                k == 0 && push!(baseline, map(copy, coords))
                all(a -> all(isfinite, a), coords) &&
                    all(b -> isequal(coordinate_arrays(b), baseline[i]), (one, two, three)) ||
                    fail("$T generator coordinates differ at turn $first_turn with buffer $k")
            end
            if rank == 0
                records = turn_value_provenance(path)
                length(records) == length(windows) || fail("missing generator continuation at buffer $k")
                for (entry, (first_turn, turns)) in zip(records, windows)
                    entry.recording && entry.first_turn == first_turn && entry.rows == entry.turns == turns &&
                        size(entry.values) == (turns,2) && size(entry.fields) == (turns,4) &&
                        Set(s.name for s in entry.sources) == Set(("walk", "ou")) &&
                        all(j -> !allequal(entry.values[:, j]), 1:2) &&
                        [s.beam for s in entry.placements] == [1,1,2,2] &&
                        [s.field for s in entry.placements] == repeat(["phase[1]","x_offset"],2) ||
                        fail("wrong shared generator layout at buffer $k")
                    inputs = entry.values[:, 1] + entry.values[:, 2]
                    all(j -> isequal(entry.fields[:, j], inputs) &&
                             isequal(entry.fields[:, j+1],inputs .* 1e-4), (1,3)) ||
                        fail("shared generator register drift at buffer $k")
                end
                k == 0 && (saved = records)
                isequal(records, saved) || fail("generator record depends on buffer $k")
            end
            # The parent joins every shard and compares with the one-rank job.
            k == 0 && println("MPI-TURN-BEAM-$T ", rank, " ", _mpi_check_shard_line(one.rep))
            cases += 1
        end
        rank == 0 && println("MPI-TURN-ROWS-$T ", join((_mpi_check_values(a) for e in saved
                                                        for a in (e.values, e.fields)), " | "))
    end

    checks = 0
    if nranks > 1
        token = "turn values disagree across ranks"
        beam = _mpi_check_build_beam(policy(0))
        before = map(copy, coordinate_arrays(beam))
        for source in (n -> 0.1 * rank, n -> rank == 1 ? error("one rank") : 0.1)
            trial = make(TurnValue(source; name="divergent", nominal=0.0))
            refusal_direction(() -> execute!(trial, beam), token) || fail("accepted a rank-dependent source")
            trial.next_turn[] == 0 && isequal(coordinate_arrays(beam), before) ||
                fail("a rank tracked before the row agreement")
            checks += 1
        end

        # Only one rank has a different value or fails in the middle of the
        # first chunk. Valid earlier turns must run on every shard.
        for fault in (:value, :throw, :interrupt)
            function sample(n)
                n == 2 && rank == nranks-1 || return 0.1 * n
                fault === :value && return -0.2
                fault === :interrupt && throw(InterruptException())
                error("one rank")
            end
            source = TurnValue((sample(n) for n in 0:8); name="divergent generator", nominal=0.0)
            path = _mpi_check_artifact_path(_ARTIFACT_DIR, "turn_failure_$fault")
            art = RunArtifact(path; capacity=4, record_turn_values=true, machine_snapshot=false)
            # A refusal on the second beam must stop the first beam too.
            trial = fault === :value ? make(source, 7; artifact=art) :
                StrongStrongTask(line(Float64, 0.1 * TURN), line(Float64, source);
                                 policy=policy(7), artifact=art, loss_report=false)
            beams = ntuple(_ -> _mpi_check_build_beam(policy(7)), fault === :value ? 1 : 2)
            refusal_direction(() -> execute!(trial, beams...; turns=9), token) ||
                fail("accepted a generator $fault mismatch")
            all(b -> isequal(coordinate_arrays(b), prefix), beams) ||
                fail("wrong tracked prefix after generator $fault mismatch")
            if rank == 0
                entry = only(turn_value_provenance(path))
                entry.rows == 2 && entry.values[:, end] == entry.fields[:, end-1] == [0.0, 0.1] &&
                    entry.fields[:,end] == [0.0,0.1*1e-4] &&
                    only(read(TaskOutput(path), :execution).current_turn) == 1 ||
                    fail("the generator $fault failure reported untracked turns")
            end
            checks += 1
        end

        # Presence and chunk sizes must agree even on the ranks that would
        # otherwise skip refresh. Only one rank reuses a claimed generator.
        fresh() = TurnValue((0.1 * n for n in 0:8); name="owned", nominal=0.0)
        held, candidate = fresh(), fresh()
        owner = make(held, 7)
        other = _mpi_check_build_beam(policy(7))
        execute!(owner, other)
        for (reason, trial) in ((:presence, make(rank == 0 ? 0.0 : TURN, 7)),
                                (:buffer, make(TURN, rank == 0 ? 1 : 7)),
                                (:owner, make(rank == nranks-1 ? held : candidate, 7)))
            refusal_direction(() -> execute!(trial, beam; turns=9), token) ||
                fail("accepted turn-value $reason mismatch")
            trial.next_turn[] == 0 && isequal(coordinate_arrays(beam), before) ||
                fail("turn-value $reason mismatch moved a shard")
            checks += 1
        end
        # One rank overflows the frame at compile or at the first
        # realised turn. The second line must also stop the first one.
        for pair in (false,true), nominal in (false,true)
            a,b = ntuple(_ -> _mpi_check_build_beam(policy(7),Float32),2)
            initial = map(x -> map(copy,coordinate_arrays(x)), (a,b))
            big = rank == nranks-1 ? 1e100 : 0.
            x = TurnValue([nominal ? 0. : big];name="shift",nominal=nominal ? big : 0.)
            g = (DriftSpec{Float32}(L=.1,x_offset=x),)
            trial = pair ? StrongStrongTask((DriftSpec{Float32}(L=.1),),g;policy=policy(7),loss_report=false) :
                           TrackingTask(g;policy=policy(7),loss_report=false)
            direction = nominal ? "rank refused line compilation" : token
            refusal_direction(() -> execute!(trial,(pair ? (a,b) : (a,))...),direction) ||
                fail("accepted a mismatched placement on pair=$pair, nominal=$nominal")
            trial.next_turn[] == 0 && all(isequal(coordinate_arrays(x),y) for (x,y) in zip((a,b),initial)) ||
                fail("a placement refusal changed a shard")
            checks += 1
        end
        # A collective refusal leaves existing ownership and free sources intact.
        execute!(owner, other)
        execute!(make(candidate, 7), beam; turns=2)
        isequal(coordinate_arrays(beam), prefix) && isequal(coordinate_arrays(other), prefix) ||
            fail("generator ownership changed on failed admission")
    end
    println("MPI-TURN-VALUES rank=$rank nranks=$nranks cases=$cases refusal_checks=$checks OK")
end

# --- repeated reset trials: real sharded tracking and loss revival ------
include(joinpath(@__DIR__, "phase_space_reset_probe.jl"))
let rank = child_rank(), nranks = MPI.Comm_size(MPI.COMM_WORLD)
    policy = mp_policy(threads=1, ranks=nranks)
    checked = 0
    for (T, kind, losses) in ((Float64, :table, true), (Float32, :table, true),
                               (Float64, :radiation, false))
        result = psr_probe_verify(policy, _ARTIFACT_DIR; T=T, kind=kind, losses=losses,
            n=17, turns=4, chunks=(1, 3), rank=rank, nranks=nranks,
            prefix="reset_$(T)_$(kind)")
        psr_probe_pass(result) || fail("phase-space reset differs from repeated one-turn tracking")
        if rank == 0
            # A second, undivided scalar oracle does not share the MPI
            # policy's shard-offset path. Radiation therefore checks the
            # actual global particle RNG keys, not just agreement between
            # two calls that could both have used the same wrong offset.
            # The table drives the first cavity's phase. Evaluate that
            # expression directly and compile a fresh numerical cavity so
            # this oracle does not depend on task refresh or its cache.
            spec = first(result.line)
            suffix = map(compile_runtime, Base.tail(result.line))
            rows = Matrix{Float64}(undef, 17 * 4, 8)
            for turn in 0:3
                ctx = TrackingContext(turn=turn, seed=psr_probe_seed(),
                                      rng_method=:philox, index_offset=0)
                phase = turn_value(only(param(spec, :phase)), turn; seed=psr_probe_seed(), method=:philox)
                cavity = ThinCrabCavitySpec{1,T}(param(spec, :frequency);
                    strengthX=param(spec, :strengthX), strengthY=param(spec, :strengthY), phase=(phase,))
                updated = (compile_runtime(cavity), suffix...)
                for particle in 1:17
                    coordinates = ntuple(i -> coordinate_arrays(result.initial)[i][particle], 6)
                    response = Octopus.fusedTrack(ctx, updated, particle, coordinates...)
                    rows[turn * 17 + particle, :] .= (Float64(turn), Float64(particle), response...)
                end
            end
            psr_probe_difference(result.rows, rows).equal ||
                fail("phase-space reset MPI result differs from undivided global-ID scalar oracle")
        end
        state = result.task.phase_space_reset[]
        expected = Octopus._mp_shard_range(17, nranks, rank; shard=_CHECK_SHARD)
        state.signature.global_n == 17 && state.signature.n == length(expected) ||
            fail("phase-space reset snapshot did not remain rank-local")
        state.signature.offset == first(expected) - 1 ||
            fail("phase-space reset changed the global particle index interval")
        initial = psr_probe_initial(T; n=17)
        for (saved, whole) in zip(coordinate_arrays(state.snapshot), coordinate_arrays(initial))
            isequal(saved, whole[expected]) || fail("phase-space reset snapshot is not this rank's original shard")
        end
        summary = phase_space_reset_summary(result.task)
        summary.completed_trials == 3 && summary.attempted_particle_trials == 51 ||
            fail("phase-space reset summary is not the last global execution window")
        summary.last_trial.folded || fail("phase-space reset successful summary was not folded")
        if rank == 0 && losses
            result.losses.bitwise || fail("reset repeated-loss events differ from reference")
            sum(result.trials.logged) == size(result.reset_loss_rows, 1) ||
                fail("reset loss rows disagree with per-trial global counters")
        end
        checked += 1
    end
    # Only one rank has an invalid capture. Every rank must refuse before a
    # later collective, rather than the finite ranks entering the turn loop.
    local_rep = psr_probe_copy(psr_probe_initial(Float64; n=17), policy; rank=rank, nranks=nranks)
    rank == 0 && (local_rep.z[1] = NaN)
    refused = refusal_direction(() -> execute!(TrackingTask((PhaseSpaceResetSpec(),); policy=policy),
                                               local_rep; turns=2), "finite initial coordinates")
    refused || fail("phase-space reset accepted a nonfinite reference on another rank")
    rank == 0 && @printf("MPI-RESET-ORACLE nranks=%d cases=%d scalar_exact=true OK\n", nranks, checked)
    @printf("MPI-RESET rank=%d nranks=%d cases=%d finite_refused=%s OK\n", rank, nranks, checked, refused)
end

# --- sharded tracking (step 3a) -----------------------------------------
#
# Built and tracked exactly as a user would, through the public constructor
# and `execute!`, under the multi-process policy. Every coordinate is printed
# at full precision; the parent concatenates the shards in rank order and
# compares the result with a single-process run of the same line. String
# comparison, so the cross-rank concatenation involves no arithmetic and a
# bitwise claim stays bitwise.
let policy = mp_policy(threads=1)
    beam = _mpi_check_build_beam(policy)
    resolved = Octopus._resolve_execution_policy(policy, beam.rep)
    Octopus._with_execution_policy(resolved) do
        rank, nranks = Octopus._mp_rank(), Octopus._mp_nranks()
        offset, global_n = Octopus._mp_resolve_shard(length(beam.rep))
        global_n == _mpi_check_global_n() ||
            fail("global count $(global_n) is not $(_mpi_check_global_n())")
        @printf("MPI-SHARDOFFSET rank=%d nranks=%d n=%d offset=%d\n",
                rank, nranks, length(beam.rep), offset)
    end
    execute!(TrackingTask(_mpi_check_radiating_line(); policy=policy), beam; turns=3)
    println("MPI-TRACK ", child_rank(), " ", _mpi_check_shard_line(beam.rep))

    # The strong beam's luminosity fold spans ranks: each rank folds the
    # reduction chunks it owns and the partials go back in chunk order.
    lum_beam = _mpi_check_build_beam(policy)
    element = _mpi_check_strong_beam()
    lum_resolved = Octopus._resolve_execution_policy(policy, lum_beam.rep)
    Octopus._with_execution_policy(lum_resolved) do
        Octopus.track!(lum_beam.rep, element, 2, lum_resolved)
    end
    println("MPI-LUM ", child_rank(), " ", repr(element.last_luminosity))

end

# --- step 3b: the scalar diagnostics divide ------------------------------
#
# One run, one output file, written by rank 0; every rank runs the observer,
# because its reduction is a collective and a rank that skipped it would hang
# its peers. The proof that only rank 0 wrote is the ROW COUNT: if every rank
# wrote, a P-rank run would leave P rows per turn instead of one.
let policy = mp_policy(threads=1)
    path = _mpi_check_artifact_path(_ARTIFACT_DIR, "3b")
    beam = _mpi_check_build_beam(policy)
    resolved = Octopus._resolve_execution_policy(policy, beam.rep)
    Octopus._with_execution_policy(resolved) do
        Octopus._mp_is_root() && isfile(path) && rm(path)
        Octopus._mp_barrier()
    end
    task = TrackingTask(_mpi_check_radiating_line(); policy=policy, artifact=path,
                        hooks=(MomentObserver(name="m", orders=1:2),))
    execute!(task, beam; turns=3)
    if child_rank() == 0
        rows = read(MomentOutput(path; name="m"))
        println("MPI-MOMROWS ", size(rows, 1))
        println("MPI-MOM ", join((repr(v) for v in rows[end, :]), " "))
    end

    # Loss accounting spans the ranks: the counts a divided run reports are
    # the whole beam's, not this rank's shard's.
    poisoned = allow_lost_particles() do
        b = _mpi_check_poisoned_beam(policy)
        execute!(TrackingTask(_mpi_check_line(); policy=policy), b; turns=1)
        b
    end
    Octopus._with_execution_policy(
        Octopus._resolve_execution_policy(policy, poisoned.rep)) do
        summary = Octopus._global_loss_summary(
            Octopus.loss_summary(poisoned.rep, nothing))
        Octopus._mp_is_root() && println("MPI-LOSS particles=", summary.particles,
                                         " dead=", summary.dead,
                                         " live=", summary.live,
                                         " unattributed=", summary.unattributed)
    end
end

# --- step 3c: the per-particle output gathers onto rank 0 -----------------
#
# An aperture writes one row per lost particle and a snapshot observer one row
# per particle per turn. Neither can be reduced, only moved, so both go
# through the seam's gather and land in rank 0's file -- carrying the GLOBAL
# particle id, not the slot index the rank happened to use.
let policy = mp_policy(threads=1)
    path = _mpi_check_artifact_path(_ARTIFACT_DIR, "3c")
    beam = _mpi_check_build_beam(policy)
    resolved = Octopus._resolve_execution_policy(policy, beam.rep)
    Octopus._with_execution_policy(resolved) do
        Octopus._mp_is_root() && isfile(path) && rm(path)
        Octopus._mp_barrier()
    end
    task = TrackingTask(_mpi_check_walled_line(); policy=policy, artifact=path,
                        hooks=(CoordinateSnapshotObserver(name="snap", npart=12),))
    allow_lost_particles() do
        execute!(task, beam; turns=2)
    end
    if child_rank() == 0
        sig = _mpi_check_perparticle_signature(path)
        println("MPI-SNAPIDS ", join(sig.snapshot_ids, ","))
        println("MPI-SNAPTURNS ", join(sig.snapshot_turns, ","))
        println("MPI-LOSSIDS ", length(sig.loss_ids), " ", join(sig.loss_ids, ","))
        # The summary written INTO the file, which is the reduction that has
        # to have happened inside the policy scope.
        println("MPI-LOSSSUM particles=", sig.summary.particles,
                " dead=", sig.summary.dead, " live=", sig.summary.live)
    end

    # An action is the one thing left that Octopus cannot reason about, and it
    # must still refuse rather than hand a callback one rank's shard -- and at
    # one rank the task must RUN it. The provider's call count is what makes
    # that half a check: once, before the one tracked turn (`run_actions!`);
    # zero above one rank, where the refusal fires before any turn. Until the
    # 2026-10-19 fix batch this was `BeamSwapAction(identity)`, whose
    # `identity(ctx)` hands the TrackingContext back as the beam: the one-rank
    # half threw a `MethodError` that the inline fold read as "ran" (F-222).
    swap, swap_calls = _mpi_check_swap_provider(_mpi_check_build_beam(policy))
    threw = refusal_direction("task actions") do
        execute!(TrackingTask(_mpi_check_line(); policy=policy,
                              hooks=(Octopus.BeamSwapAction(swap),)),
                 _mpi_check_build_beam(policy); turns=1)
    end
    Octopus._with_execution_policy(resolved) do
        expected = Octopus._mp_nranks() > 1
        threw == expected ||
            fail("action refusal was $(threw) at $(Octopus._mp_nranks()) rank(s)")
        swap_calls[] == (expected ? 0 : 1) ||
            fail("the task action's provider was called $(swap_calls[]) time(s) " *
                 "at $(Octopus._mp_nranks()) rank(s)")
        # Every rank checked the direction above; rank 0 alone reports it.
        Octopus._mp_is_root() &&
            println("MPI-TRACKREFUSE action=", threw, " action_calls=", swap_calls[])
    end
end

# --- step 4a: the soft-Gaussian collide divides ---------------------------
#
# Strong-strong is a different shape from tracking: both beams are sliced and
# every slice pair interacts, so the reductions are per slice rather than per
# beam. What has to span the ranks is the slicing (its statistics AND the
# histogram its boundaries are cut from), each slice's transverse moments and
# weight, and the luminosity. The kick itself is local.
let policy = mp_policy(threads=1)
    b1, b2 = _mpi_check_collide_beams(policy)
    # A second, identical pair for the sequential schedule: the collide below
    # kicks the beams it is given, so the two schedules cannot share one.
    sb1, sb2 = _mpi_check_collide_beams(policy)
    resolved = Octopus._resolve_execution_policy(policy, b1.rep)
    Octopus._with_execution_policy(resolved) do
        Octopus._with_beam_shards(b1.rep, b2.rep, sb1.rep, sb2.rep) do
            slices = Octopus.longitudinal_slices(
                b1.rep, Octopus.LongitudinalSlicing(nslices=5, method=:equal_area))
            if Octopus._mp_is_root()
                println("MPI-SLICE bound ", join((repr(v) for v in slices.boundary), " "))
                println("MPI-SLICE weight ", join((repr(v) for v in slices.weight), " "))
            end
            lum = collide!(_mpi_check_gaussian_solver(), b1, b2, CPUThreadsBackend)
            sig = _mpi_check_collide_signature(b1.rep)
            Octopus._mp_is_root() && println("MPI-COLLIDE lum=", repr(lum),
                                             " maxpx=", repr(sig.maxpx),
                                             " rmspx=", repr(sig.rmspx),
                                             " rmspy=", repr(sig.rmspy))

            # `batch_mode` under division. The solver's default is
            # `:wavefront`, so the line above is the BATCHED schedule; this is
            # the sequential one, and the parent asserts the two agree to the
            # character. A batch repeats no beam-1 and no beam-2 slice, so each
            # slice still meets its partners in collision-time order, and the
            # luminosity folds by position in that order rather than by
            # arrival -- the schedule is free, at any rank count, and this is
            # where "at any rank count" is measured rather than argued.
            seq_lum = collide!(_mpi_check_gaussian_solver(batch_mode=:sequential),
                               sb1, sb2, CPUThreadsBackend)
            seq_sig = _mpi_check_collide_signature(sb1.rep)
            Octopus._mp_is_root() && println("MPI-COLLIDESEQ lum=", repr(seq_lum),
                                             " maxpx=", repr(seq_sig.maxpx),
                                             " rmspx=", repr(seq_sig.rmspx),
                                             " rmspy=", repr(seq_sig.rmspy))

            # `:equal_count` orders the whole beam, which is a sort and not a
            # fold, so it refuses rather than cutting a shard's boundaries.
            threw = refusal_direction("global ordering") do
                Octopus.longitudinal_slices(
                    b1.rep, Octopus.LongitudinalSlicing(nslices=5, method=:equal_count))
            end
            threw == (Octopus._mp_nranks() > 1) ||
                fail("equal_count refusal was $(threw) at $(Octopus._mp_nranks()) rank(s)")
        end
    end
end

# --- step 4b: the strong-strong TASK divides --------------------------------
#
# The collide divided in 4a; this runs it through `execute!` with everything
# a task adds: two lines that each draw per particle, a line-placed moment
# observer in each, the luminosity channel and the run artifact. Two beams of
# DIFFERENT sizes, because a run holding two beams is where one scoped shard
# handed the second beam the first beam's offset.
let policy = mp_policy(threads=1)
    path = _mpi_check_artifact_path(_ARTIFACT_DIR, "4b")
    b1, b2 = _mpi_check_ss_beams(policy)
    resolved = Octopus._resolve_execution_policy(policy, b1.rep)
    Octopus._with_execution_policy(resolved) do
        Octopus._mp_is_root() && isfile(path) && rm(path)
        Octopus._mp_barrier()
        # Each beam's shard as this rank resolved it. The parent asserts the
        # offsets: a wrong shift origin or a wrong radiation key on beam 2
        # would look like ordinary last-bit noise everywhere else.
        Octopus._with_beam_shards(b1.rep, b2.rep) do
            s1 = Octopus._mp_current_shard(b1.rep)
            s2 = Octopus._mp_current_shard(b2.rep)
            @printf("MPI-SSSHARD rank=%d b1=%d/%d b2=%d/%d\n",
                    Octopus._mp_rank(), s1[1], s1[2], s2[1], s2[2])
        end
    end
    execute!(_mpi_check_ss_task(policy, path), b1, b2; turns=3)
    # Whole-beam fingerprints of both beams after three turns, through the
    # collectives, so a shard's own root-mean-square is never mistaken for the
    # beam's (the 4a lesson).
    Octopus._with_execution_policy(resolved) do
        Octopus._with_beam_shards(b1.rep, b2.rep) do
            s1 = _mpi_check_collide_signature(b1.rep)
            s2 = _mpi_check_collide_signature(b2.rep)
            if Octopus._mp_is_root()
                println("MPI-SSBEAM1 ", repr(s1.maxpx), " ", repr(s1.rmspx), " ", repr(s1.rmspy))
                println("MPI-SSBEAM2 ", repr(s2.maxpx), " ", repr(s2.rmspx), " ", repr(s2.rmspy))
            end
        end
    end
    # The beams' recipes (plan step 9 part (c)): every rank prints its own beams' recipe digests and whether
    # `Beam(recipe, policy)` rebuilds this rank's shard of a fresh draw bit for bit, each into its own receipt
    # file; rank 0 alone reads the artifact's `/beam_recipes` rows, written once by rank 0, and decodes them.
    let (f1, f2) = _mpi_check_ss_beams(policy)
        bits(b) = [reinterpret(UInt64, Array(a)) for a in coordinate_arrays(b)]
        rebuilt = bits(Beam(b1.recipe, policy)) == bits(f1) && bits(Beam(b2.recipe, policy)) == bits(f2)
        @printf("MPI-SSRECIPE rank=%d b1=%s b2=%s rebuild=%s\n", child_rank(),
                Octopus._ra_beam_recipe_entry(b1.recipe)[2], Octopus._ra_beam_recipe_entry(b2.recipe)[2], rebuilt)
    end
    if child_rank() == 0
        rows = read(TaskOutput(path), :beam_recipes)
        println("MPI-SSRECIPEROWS ", join(rows.slot, ","), " ", join(rows.beam, ","), " ", join(rows.source, ","), " ",
                join(rows.recipe_sha256, ","), " decoded=", rows.recipe == [b1.recipe, b2.recipe])
    end
    if child_rank() == 0
        rec = _mpi_check_ss_record(path)
        println("MPI-SSLUMTURNS ", join(rec.turns, ","))
        println("MPI-SSLUM ", join((repr(v) for v in rec.values), " "))
        println("MPI-SSMOMROWS ", rec.m1rows, " ", rec.m2rows)
        println("MPI-SSMOM1 ", join((repr(v) for v in rec.m1), " "))
        println("MPI-SSMOM2 ", join((repr(v) for v in rec.m2), " "))
    end

    # What still refuses at more than one rank, and runs at one: a line action,
    # the one thing left that Octopus cannot reason about. Where the
    # undivided-solver refusal used to be asserted there is now its opposite:
    # spectral was the last solver the campaign had not divided (step 4g), and
    # the whole TASK around it must run at every rank count.
    spectral_ran = try
        pb1, pb2 = _mpi_check_ss_beams(policy)
        execute!(_mpi_check_ss_task(policy, nothing; solver=_mpi_check_spectral_solver(),
                                    observers=false),
                 pb1, pb2; turns=1)
        true
    catch err
        Octopus._mp_is_root() &&
            write(stdout, "MPI-SPECTASKERR " * sprint(showerror, err) * "\n")
        false
    end
    # The line action's provider is called once at one rank, in line 1's
    # action segment of the one turn, and never above one rank, where the
    # refusal fires before any turn. Until the 2026-10-19 fix batch the
    # fixture was `BeamSwapAction(identity)` beside line observers in a task
    # with no artifact: at one rank it threw the artifact-view `ArgumentError`
    # and the inline fold read that as "ran" (F-222).
    swap, swap_calls = _mpi_check_swap_provider(_mpi_check_ss_beams(policy)[1])
    threw_action = refusal_direction("line action") do
        ab1, ab2 = _mpi_check_ss_beams(policy)
        execute!(_mpi_check_ss_task_with_action(policy, swap), ab1, ab2; turns=1)
    end
    Octopus._with_execution_policy(resolved) do
        expected = Octopus._mp_nranks() > 1
        spectral_ran ||
            fail("the spectral strong-strong task failed at $(Octopus._mp_nranks()) rank(s)")
        threw_action == expected ||
            fail("line-action refusal was $(threw_action) at $(Octopus._mp_nranks()) rank(s)")
        swap_calls[] == (expected ? 0 : 1) ||
            fail("the line action's provider was called $(swap_calls[]) time(s) " *
                 "at $(Octopus._mp_nranks()) rank(s)")
        # Every rank checked the direction above; rank 0 alone reports it.
        Octopus._mp_is_root() && println("MPI-SSREFUSE spectral_ran=", spectral_ran,
                                         " action=", threw_action,
                                         " action_calls=", swap_calls[])
    end
end

# --- step 4c: the PIC collide divides -----------------------------------------
#
# Each rank deposits its own particles of a slice and the deposited charge grid
# is all-summed before the field solve; the mesh extents (and, under :sigma,
# the shift origin) are the beam's; every rank then solves the identical field
# and kicks its own particles. Run through the task first -- two lines that
# draw per particle, the artifact, two turns -- then one bare collide per
# option variant, since each selects a different route through the code.
let policy = mp_policy(threads=1)
    path = _mpi_check_artifact_path(_ARTIFACT_DIR, "4c")
    b1, b2 = _mpi_check_ss_beams(policy)
    resolved = Octopus._resolve_execution_policy(policy, b1.rep)
    Octopus._with_execution_policy(resolved) do
        Octopus._mp_is_root() && isfile(path) && rm(path)
        Octopus._mp_barrier()
    end
    audit = ExecutionAudit()
    with_execution_audit(audit) do
        execute!(_mpi_check_ss_task(policy, path; solver=_mpi_check_pic_solver()),
                 b1, b2; turns=2)
    end
    # What the sliced collide moved, summed over the ranks (each rank records
    # its own): the partial planes, the planes solved, the pairs coordinated.
    picsums = Octopus._with_execution_policy(resolved) do
        ex = [r.values for r in execution_receipts(audit) if r.consumer === :pic_slice_exchange]
        (partials=Octopus._mp_global_count(sum(e.partials_sent for e in ex; init=0)),
         solved=Octopus._mp_global_count(sum(e.planes_solved for e in ex; init=0)),
         coordinated=Octopus._mp_global_count(sum(e.pairs_coordinated for e in ex; init=0)),
         cross=Octopus._mp_global_count(sum(e.cross_batch_starts for e in ex; init=0)),
         binflight=Octopus._mp_global_count(maximum(e.batches_in_flight_max for e in ex; init=0)),
         maxflight=Octopus._mp_global_count(maximum(e.max_in_flight for e in ex; init=0)))
    end
    Octopus._with_execution_policy(resolved) do
        Octopus._with_beam_shards(b1.rep, b2.rep) do
            s1 = _mpi_check_collide_signature(b1.rep)
            s2 = _mpi_check_collide_signature(b2.rep)
            if Octopus._mp_is_root()
                println("MPI-PICBEAM1 ", repr(s1.maxpx), " ", repr(s1.rmspx), " ", repr(s1.rmspy))
                println("MPI-PICBEAM2 ", repr(s2.maxpx), " ", repr(s2.rmspx), " ", repr(s2.rmspy))
            end
        end
    end
    if child_rank() == 0
        rec = _mpi_check_ss_record(path)
        println("MPI-PICLUM ", join((repr(v) for v in rec.values), " "))
        println("MPI-PICMOMROWS ", rec.m1rows, " ", rec.m2rows)
        # The cells the divided solves ran on, as the artifact recorded them after the
        # cross-rank reduction (plan step 7, `/pic_mesh_cells`).
        println("MPI-PICMESHCELLS ", _mpi_check_mesh_cells_line(path))
        # What the run recorded: the schedule ran one pair at a time on the
        # main thread at more than one rank, and the deposits were exchanged
        # -- an all-sum of the padded grid per plane is what divides PIC, so
        # a divided run that issued none never divided anything.
        sched = [r.values for r in execution_receipts(audit) if r.consumer === :pic_pair_schedule]
        println("MPI-PICSCHED ranks=", sched[1].ranks, " pair_workers=", sched[1].pair_workers,
                " batch_mode=", sched[1].batch_mode, " exchange=", sched[1].exchange,
                " schedule=", sched[1].schedule,
                " partials=", picsums.partials, " solved=", picsums.solved,
                " coordinated=", picsums.coordinated)
        # What the dataflow loop overlapped: pairs that started while a pair
        # of an EARLIER wavefront batch was still in flight on the same rank,
        # and the widest set of batches in flight at once. Zero of the first
        # would mean the loop ran batch by batch after all.
        println("MPI-PICFLOW cross_batch_starts=", picsums.cross, " batches_in_flight_max=",
                picsums.binflight, " max_in_flight=", picsums.maxflight)
        layouts = [r.values for r in execution_receipts(audit) if r.consumer === :pic_slice_layout]
        for l in layouts[1:2]      # the first turn's, one per beam
            println("MPI-PICLAYOUT beam=", l.beam, " groups=", join(l.groups, ","),
                    " out=", l.migrated_out, " in=", l.migrated_in)
        end
    end
    # One WRITE per line, and the ranks take turns: two ranks printing at the
    # same moment had their lines merged mid-line in the launcher's stdout
    # (`MPI-PICVAR MPI-PICVARLUM node 1 ...`), and a `println` of several
    # arguments is several writes. `emit` is one write; `emit_by_rank` is one
    # write per rank, rank order, a barrier between -- inside the policy
    # scope, where the barrier is a collective and not a no-op.
    emit(line) = (write(stdout, line * "\n"); flush(stdout); nothing)
    emit_by_rank(line) = Octopus._with_execution_policy(resolved) do
        for r in 0:(Octopus._mp_nranks() - 1)
            Octopus._mp_rank() == r && emit(line)
            Octopus._mp_barrier()
        end
    end
    for (name, solver, threads, _) in _mpi_check_pic_variants()
        vpolicy = threads == 1 ? policy : mp_policy(threads=threads)
        r = _mpi_check_pic_collide_line(vpolicy, solver)
        # EVERY rank reports its luminosity: it is computed redundantly per
        # rank from the all-summed grids and the identical extents, and the
        # design's "every rank solves the identical field" is asserted by
        # nothing else -- so the parent holds the ranks to the same bits.
        emit_by_rank("MPI-PICVARLUM $(name) $(child_rank()) $(r.lum)")
        emit_by_rank("MPI-PICVARZ $(name) $(child_rank()) $(r.restored)")
        if child_rank() == 0
            emit("MPI-PICVAR $(name) $(r.line)")
            emit("MPI-PICVARDROP $(name) $(r.dropped)")
            emit("MPI-PICVARSCHED $(name) pair_workers=$(r.pair_workers) inner_workers=$(r.inner_workers) exchange=$(r.exchange) schedule=$(r.schedule)")
        end
        # Twice: at a fixed rank count the collide is bit-repeatable whatever
        # order the messages arrived in. `:skewed` has a multi-rank group,
        # `:sparse` has 64 slices and the widest interleaving of pairs.
        if name in (:skewed, :sparse)
            r2 = _mpi_check_pic_collide_line(vpolicy, solver)
            child_rank() == 0 && emit("MPI-PICVAR2 $(name) $(r2.line)")
        end
    end
    # --- plan step 5: the :node mesh's cross-turn Green cache, divided --------
    # Three collides through one persistent cache. Every rank prints its own
    # counters and keys: the decisions are taken on the exchanged boxes, so
    # every rank must hold the same cache as every other and as one rank.
    let r = _mpi_check_pic_node_cache_line(policy)
        emit_by_rank("MPI-PICNODECACHE $(child_rank()) $(r.counts)")
        emit_by_rank("MPI-PICNODEKEYS $(child_rank()) $(r.keys)")
        child_rank() == 0 && emit("MPI-PICNODELINE $(r.line)")
    end
    # --- plan step 7: the :lattice aspect warning, rank 0 only ---------------
    # Every rank reports how many times it printed the warning over two
    # collides of a flat pair (cells about 30:1): the run's count is the sum,
    # and the owner's answer 4d of 2026-12-07 makes it one, from rank 0.
    let r = _mpi_check_pic_aspect_line(policy)
        emit_by_rank("MPI-PICASPECT $(child_rank()) $(r.warned)")
    end
    # --- step 4f: Gaussian-PIC on the same transport ------------------------
    for (name, solver, threads, _) in _mpi_check_gpic_variants()
        vpolicy = threads == 1 ? policy : mp_policy(threads=threads)
        r = _mpi_check_pic_collide_line(vpolicy, solver)
        emit_by_rank("MPI-PICVARLUM $(name) $(child_rank()) $(r.lum)")
        emit_by_rank("MPI-PICVARZ $(name) $(child_rank()) $(r.restored)")
        if child_rank() == 0
            emit("MPI-PICVAR $(name) $(r.line)")
            emit("MPI-PICVARSCHED $(name) pair_workers=$(r.pair_workers) inner_workers=$(r.inner_workers) exchange=$(r.exchange) schedule=$(r.schedule)")
        end
    end
    # The refusal the tripwire still owes. Every solver in the roster divides,
    # so nothing in it can exercise the throwing half of
    # `_reject_undivided_solver` -- and that half is the whole point of a
    # DENY-BY-DEFAULT rule. A solver type declared HERE, in the child, stands
    # for the one someone adds next: it never reaches the parent process, so
    # the suite's solver-tree tripwires do not see it. It must refuse above one
    # rank and pass at one, which is the same direction the line-action refusal
    # is held to below.
    #
    # INSIDE the policy scope, and reported by the COMMUNICATOR's rank: both
    # `_mp_nranks` and `_mp_is_root` read the policy in force and correctly
    # report a single process outside a scope, so the first draft of this arm
    # asserted `false == false` on all four ranks and printed itself four
    # times. That is the shape of a check that cannot fail.
    Octopus._with_execution_policy(resolved) do
        dummy = _MPICheckUndividedSolver()
        threw = refusal_direction("_solver_divides") do
            Octopus._reject_undivided_solver(dummy)
        end
        expected = Octopus._mp_nranks() > 1
        threw == expected || fail(
            "the deny-by-default solver tripwire was $(threw) at $(Octopus._mp_nranks()) rank(s)")
        child_rank() == 0 && emit("MPI-SPECDENY undivided_refused=$(threw) " *
                                  "divides=$(Octopus._solver_divides(dummy))")
    end

    # --- step 4g: spectral, the last solver the campaign divided -----------
    #
    # Two routes, and the receipt says which ran: the 6D map on the
    # slice-aligned layout (`exchange = :sliced`) and the transverse-only map
    # on the home layout (`:order_free`). `MPI-SPECVARWORK` is this rank's
    # share of the sliced route's work; the parent sums it over the ranks and
    # holds the total to the pair count, so a rank that did nothing shows up.
    for (name, solver, threads, _) in _mpi_check_spectral_variants()
        vpolicy = threads == 1 ? policy : mp_policy(threads=threads)
        r = _mpi_check_spectral_collide_line(vpolicy, solver)
        emit_by_rank("MPI-SPECVARLUM $(name) $(child_rank()) $(r.lum)")
        emit_by_rank("MPI-SPECVARZ $(name) $(child_rank()) $(r.restored)")
        emit_by_rank("MPI-SPECVARWORK $(name) $(child_rank()) $(r.planes_solved) $(r.pairs_coordinated)")
        if child_rank() == 0
            emit("MPI-SPECVAR $(name) $(r.line)")
            emit("MPI-SPECVARSCHED $(name) batch_mode=$(r.batch_mode) " *
                 "exchange=$(r.exchange) schedule=$(r.schedule)")
        end
        # The two loops of the 6D map are two independent implementations of one
        # collide -- a batch-at-a-time walk and an event loop over the same
        # dependency graph -- so holding them to the same BITS at every rank
        # count is the strongest correctness check the transport has. It is also
        # the only thing that would catch a dataflow gate that let a pair read a
        # slice before its predecessor kicked it: the answer would still look
        # plausible.
        if solver.longitudinal_kick
            rb = _mpi_check_spectral_collide_line(vpolicy, solver; loop=:batched)
            rd = _mpi_check_spectral_collide_line(vpolicy, solver; loop=:dataflow)
            child_rank() == 0 && emit(
                "MPI-SPECLOOP $(name) identical=$(rb.line == rd.line) " *
                "batched=$(rb.schedule) dataflow=$(rd.schedule) " *
                "z=$(rb.restored && rd.restored)")
        end
    end
    # The threaded deposit, which the small beams never reach.
    big = _mpi_check_pic_big_line(policy)
    emit_by_rank("MPI-PICBIGLUM $(child_rank()) $(big.lum)")
    child_rank() == 0 && emit("MPI-PICBIG $(big.line)")
end
flush(stdout)

# --- step 4c on a per-pair route: `/pic_mesh_cells` counts are the undivided ones ---
#
# Plan step 7's review, lead R2-7: on the per-pair divided routes (`:node`,
# `:source_slice`) every rank settles every mesh, and the window's all-sum
# recorded P times the undivided solves. Each such mesh is counted on rank 0
# alone now (`_pic_mesh_settled_redundantly`), so the row is the undivided
# run's at every rank count; the parent holds it against that row.
# Both per-pair routes, each the rule's branch (R2-9b added `:source_slice`).
for (grid, tag) in ((:node, "MPI-PICMESHCELLSNODE "), (:source_slice, "MPI-PICMESHCELLSSRC "))
  let policy = mp_policy(threads=1)
    path = _mpi_check_artifact_path(_ARTIFACT_DIR, "4c_" * String(grid))
    b1, b2 = _mpi_check_ss_beams(policy)
    resolved = Octopus._resolve_execution_policy(policy, b1.rep)
    Octopus._with_execution_policy(resolved) do
        Octopus._mp_is_root() && isfile(path) && rm(path)
        Octopus._mp_barrier()
    end
    execute!(_mpi_check_ss_task(policy, path; solver=_mpi_check_pic_solver(interaction_grid=grid)),
             b1, b2; turns=2)
    child_rank() == 0 && println(tag, _mpi_check_mesh_cells_line(path))
  end
end
flush(stdout)

# --- step 4b, above the chunked thresholds ---------------------------------
#
# The pair above never enters the chunked moment and kick branches; this one
# does on every rank at 1, 2 and 4 ranks (see the fixture). Signatures and the
# luminosity series only: the moment observers' first-order columns sit near
# zero by construction at this size, and a relative comparison there measures
# chance rather than agreement.
let policy = mp_policy(threads=1)
    path = _mpi_check_artifact_path(_ARTIFACT_DIR, "4b_big")
    b1, b2 = _mpi_check_ss_big_beams(policy)
    resolved = Octopus._resolve_execution_policy(policy, b1.rep)
    Octopus._with_execution_policy(resolved) do
        Octopus._mp_is_root() && isfile(path) && rm(path)
        Octopus._mp_barrier()
    end
    execute!(_mpi_check_ss_task(policy, path; solver=_mpi_check_ss_big_solver(),
                                observers=false), b1, b2; turns=2)
    Octopus._with_execution_policy(resolved) do
        Octopus._with_beam_shards(b1.rep, b2.rep) do
            s1 = _mpi_check_collide_signature(b1.rep)
            s2 = _mpi_check_collide_signature(b2.rep)
            if Octopus._mp_is_root()
                println("MPI-SSBIGBEAM1 ", repr(s1.maxpx), " ", repr(s1.rmspx), " ", repr(s1.rmspy))
                println("MPI-SSBIGBEAM2 ", repr(s2.maxpx), " ", repr(s2.rmspx), " ", repr(s2.rmspy))
            end
        end
    end
    if child_rank() == 0
        series = read(Octopus.TaskOutput(path), :luminosity; name="ip")
        println("MPI-SSBIGLUM ", join((repr(Float64(v)) for v in series.value), " "))
    end
end

# --- step 4b: a shard with no live particle must not hang its peers --------
#
# Found by the 4b design review and reproduced under a launcher on the tree
# that closed 4a: the slicing refused an all-dead SHARD on that rank's own
# count while its peers went on into the first collective and waited there.
# Both refusals now read the whole beam's counts. Global particles 129..256
# are killed -- all of rank 1's shard at two ranks, ranks 2 and 3 at four,
# and the last rank's balanced third (171:256, from the rule) at three -- so
# some ranks hold no live particle while the beam does; every rank must
# slice. Then every particle is killed, and every rank must refuse alike.
let policy = mp_policy(threads=1)
    b1, b2 = _mpi_check_ss_beams(policy)
    resolved = Octopus._resolve_execution_policy(policy, b1.rep)
    slc = Octopus.LongitudinalSlicing(nslices=5, method=:equal_area)
    Octopus._with_execution_policy(resolved) do
        offset, global_n = Octopus._mp_resolve_shard(length(b1.rep))
        # Anti-vacuity, from the rule rather than from a list of rank counts:
        # above one rank some rank's WHOLE shard lies in the killed range, or
        # the half-dead case has no all-dead shard to test.
        nranks = Octopus._mp_nranks()
        nranks == 1 ||
            any(r -> issubset(Octopus._mp_shard_range(global_n, nranks, r; shard=_CHECK_SHARD), 129:256),
                0:(nranks - 1)) ||
            fail("no rank's shard lies within the killed particles 129:256 at $(nranks) ranks")
        for g in 129:256
            local_i = g - offset
            1 <= local_i <= length(b1.rep) || continue
            for a in Octopus.coordinate_arrays(b1.rep)
                a[local_i] = NaN
            end
        end
        # One rank holds no live field particle of beam 1. Its local
        # source-slice extrema must participate in the collective as neutral
        # bounds. The parent compares the overlap with the undivided run.
        solver = _mpi_check_pic_solver(interaction_grid=:source_slice)
        overlap = allow_lost_particles() do
            collide!(solver, b1, b2, CPUThreadsBackend)
        end
        Octopus._mp_is_root() && println("MPI-SOURCEEMPTY ", repr(overlap))
        Octopus._with_beam_shards(b1.rep) do
            sliced = allow_lost_particles() do
                Octopus.longitudinal_slices(b1.rep, slc)
            end
            weights = sliced.weight
            # The weights are the slices' shares of the WHOLE beam (owner
            # ruling 2026-11-28, history/strong_strong_loss_convention_2026_11_28.md):
            # with particles 129..256 dead they sum to the live fraction, 128
            # of 256, the same on every rank, and the record carries both
            # counts of the whole beam, never a shard's. (Until that day they
            # summed to one over the survivors.)
            killed = length(129:256)
            live_frac = (global_n - killed) / global_n
            isapprox(sum(weights), live_frac; rtol=1.0e-12) ||
                fail("half-dead beam sliced to weights $(weights), sum $(sum(weights)) where the live fraction " *
                     "is $(live_frac), on rank $(Octopus._mp_rank())")
            (sliced.live == global_n - killed && sliced.total == global_n) ||
                fail("half-dead beam's counts live = $(sliced.live), total = $(sliced.total) on rank " *
                     "$(Octopus._mp_rank()); expected $(global_n - killed) and $(global_n)")
            for a in Octopus.coordinate_arrays(b1.rep)
                fill!(a, NaN)
            end
            threw = refusal_direction("live particle") do
                allow_lost_particles() do
                    Octopus.longitudinal_slices(b1.rep, slc)
                end
            end
            threw || fail("all-dead beam did not refuse on rank $(Octopus._mp_rank())")
            Octopus._mp_is_root() &&
                println("MPI-SSPOISON half_dead_sliced=true all_dead_refused=true")
        end
    end
end
flush(stdout)
_RECEIPT_IO === nothing || flush(_RECEIPT_IO)

# --- plan step 8: a mixed Float32/Float64 beam pair, refused on EVERY rank -------
#
# The owner's answer 2 of 2026-12-08: a strong-strong collision runs in one numeric
# type, so a Float32 beam colliding a Float64 one is refused by name before
# anything moves (`_refuse_mixed_beam_pair`, through `_refuse_strong_strong_solver_types`
# ahead of policy activation, the guard and storage admission). The numeric
# types are the same on every rank. Each rank prints its own line (the parent
# counts one per rank) for the untyped PIC and soft-Gaussian solvers and a PIC
# solver typed in beam 2's type (plan step 8's review, lead R2-8: the mixed-pair
# refusal reached with a typed solver too). What this block does NOT run (reviewer
# R2's second pass, lead R2-10): the comparison of two lines' DIFFERENT solvers after
# each is resolved into the beams' type. `_mpi_check_ss_task` puts one solver object
# in both lines, so that comparison returns at once (`s1 === s2`), and the mixed pair
# is refused before it anyway. It was run under MPICH's mpiexec at P = 2, 3 and 4
# (P = 3, 4 with `shard = :balanced`) by the reviewer's own probe
# (`mpi_after_resolution.jl`, plan step 8's record): a one-type Float64 pair, line 1
# untyped and line 2 typed, ran on every rank in both orders with equal PIC options,
# and a grid difference and a soft-Gaussian flag difference were refused on every
# rank with the same message, no rank hanging.
let policy = mp_policy(threads=1)
    Octopus.set_global_rng!(seed=4242, method=:philox)
    b1 = Octopus.Beam(256, policy, Float32; rng_id=1, beta=(1.0, 1.0, 1.0),
                      emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11)
    b2 = Octopus.Beam(192, policy, Float64; rng_id=2, beta=(1.0, 1.0, 1.0),
                      emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11)
    verdicts = Bool[]
    typed_pic = Octopus.PICPoissonSolver{Float64}(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0,
        grid=(16, 16), green_cache=true, slicing=Octopus.LongitudinalSlicing(nslices=3, method=:equal_area))
    for solver in (_mpi_check_pic_solver(), _mpi_check_gaussian_solver(), typed_pic)
        path = tempname() * ".h5"
        task = _mpi_check_ss_task(policy, path; solver=solver)
        push!(verdicts, refusal_direction(() -> execute!(task, b1, b2; turns=1),
                                          "beam 1 is Float32 and beam 2 is Float64"))
        isfile(path) && fail("the refused mixed-pair task left an artifact at $(path) on rank $(child_rank())")
    end
    all(verdicts) || fail("a mixed Float32/Float64 beam pair ran on rank $(child_rank()): $(verdicts)")
    println("MPI-SSMIXED rank=", child_rank(), " refused=", join(verdicts, ","))
end
flush(stdout)
_RECEIPT_IO === nothing || flush(_RECEIPT_IO)

# --- plan step 9, review lead R1-6: the weak-strong channel labels on every rank --------
#
# The labels a weak-strong run applies are rank 0's decision -- a continued file holding the
# positional labels keeps them, read from the file only rank 0 opens -- so the `:tracking_output`
# receipt's `channels` is the labels applied on rank 0 and `nothing` on every other rank, said
# rather than guessed (the `continued`/`execution` convention of `:run_artifact_output`); on
# d03cafa a non-root rank listed the labels requested. And the label-clash warning is rank 0's,
# once per task over two windows of it; on d03cafa every rank warned at every `execute!`. Each
# rank prints its own line, so a rank that disagreed or never got there shows by its line.
struct _MPICheckWarnCounter <: Logging.AbstractLogger
    pattern::String
    n::Base.RefValue{Int}
end
Logging.min_enabled_level(::_MPICheckWarnCounter) = Logging.Warn
Logging.shouldlog(::_MPICheckWarnCounter, args...) = true
Logging.catch_exceptions(::_MPICheckWarnCounter) = false
Logging.handle_message(c::_MPICheckWarnCounter, level, msg, args...; kw...) =
    (occursin(c.pattern, string(msg)) && (c.n[] += 1); nothing)
let policy = mp_policy(threads=1)
    sb = GaussianStrongBeamSpec(; kbb=1.0e-6, beta=(1.0, 1.0), sigma=(1.0e-1, 1.0e-1), klum=1.0, ns=1)
    named(n) = GaussianStrongBeamSpec(sb; name=n)
    drift = DriftSpec(L=1.0)
    channels_of(f) = (audit = ExecutionAudit(); with_execution_audit(f, audit);
                      only(r for r in execution_receipts(audit) if r.consumer === :tracking_output).values.channels)
    pclash = _mpi_check_artifact_path(_ARTIFACT_DIR, "ws_clash")
    prenamed = _mpi_check_artifact_path(_ARTIFACT_DIR, "ws_renamed")
    beam = _mpi_check_build_beam(policy)
    Octopus._with_execution_policy(Octopus._resolve_execution_policy(policy, beam.rep)) do
        Octopus._mp_is_root() && foreach(p -> isfile(p) && rm(p), (pclash, prenamed))
        Octopus._mp_barrier()
    end
    # A clash the names make (`IP[1]` beside two `IP`): every channel positional, warned once.
    counter = _MPICheckWarnCounter("not unique", Ref(0))
    clash = TrackingTask((named("IP"), drift, named("IP"), drift, named("IP[1]")); policy=policy,
                         artifact=RunArtifact(pclash; append=true))
    clashed = with_logger(counter) do
        execute!(clash, _mpi_check_build_beam(policy); turns=1)
        channels_of(() -> execute!(clash, _mpi_check_build_beam(policy); turns=1, start_turn=1))
    end
    # A positional file continued by the same line with its strong beams named: rank 0 keeps the
    # file's labels.
    execute!(TrackingTask((sb, drift, sb); policy=policy, artifact=RunArtifact(prenamed; append=true)),
             _mpi_check_build_beam(policy); turns=1)
    renamed = channels_of(() -> execute!(TrackingTask((named("IP6"), drift, named("IP8")); policy=policy,
                                                      artifact=RunArtifact(prenamed; append=true)),
                                         _mpi_check_build_beam(policy); turns=1, start_turn=1))
    println("MPI-WSCHAN rank=", child_rank(), " clash=", repr(clashed), " warnings=", counter.n[],
            " renamed=", repr(renamed))
end

# Keep the other fixtures' buffer counts and stream setup independent.
if MPI.Comm_size(MPI.COMM_WORLD) <= 2
    include(joinpath(@__DIR__, "mpi_artifact_check.jl"))
    _check_completed_runs(_ARTIFACT_DIR, mp_policy(threads=Threads.nthreads()))
end

flush(stdout)
_RECEIPT_IO === nothing || flush(_RECEIPT_IO)
