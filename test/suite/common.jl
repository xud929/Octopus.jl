# ---------------------------------------------------------------------------
# What every suite file may reach for (docs/design/testing_lanes.md, section 1).
#
# The suite is `test/runtests.jl` (the driver: the lanes, `only=`, the layout
# tripwire, the include list, the accounting banner) plus the files of this
# directory, included in the order `_SUITE_FILES` states. Every file is
# self-contained but for this one: the driver's tripwire fails a file that
# reaches for a helper another file defines, so that
# `Pkg.test(test_args=["only=<file>"])` runs a file in the state the full lane
# gives it. A helper two files need lives here and nowhere else; a helper one
# file needs lives in that file. `test/move_testsets.jl` moves either.
# ---------------------------------------------------------------------------

# The suite's files in include order. `core.jl` holds the structural sweeps
# every lane and every `only=` run executes (they test the tree, not a
# feature); each file after it is an area, selectable alone through
# `only=<name>` (the basename without `.jl`). The eight areas right after
# `core.jl` are the last of `legacy.jl`, the body of the single-file suite as
# it stood on 2026-11-27, peeled on 2026-12-05 (stage 2 of the parallel gate)
# in the order of the peel lists (docs/history/suite_split_2026_11_27_peels.md);
# `legacy.jl` no longer exists. The driver's tripwire holds this list equal
# to the directory's contents.
const _SUITE_FILES = ["core.jl", "analysis_twiss.jl", "lattice_machine.jl", "elements_tracking.jl", "beam_core.jl", "strong_strong.jl", "cuda.jl", "turn_modulation.jl", "contracts_metadata.jl", "artifact_observers.jl", "strong_beam_scales.jl", "machine_composition.jl", "madx_geometry.jl", "madx_expressions.jl", "ptc_elements.jl", "madx_translator.jl", "madx_reference.jl", "madx_ptc.jl", "large_lattice_execution.jl", "element_constructors.jl", "lattice_identity.jl", "emittance_interface.jl", "beam_reference.jl", "task_selection.jl", "reference_preparation.jl", "mpi.jl", "examples_validation.jl", "cuda_validation.jl", "rounding_float64.jl", "rounding_float32.jl"]
_suite_dir() = joinpath(pkgdir(Octopus), "test", "suite")
# Every file of the suite by its package path -- the driver, this file, then
# `_SUITE_FILES` in order -- and the suite's text as one vector of lines: what
# the pins that audit the suite's own text read (the stage 6 pin tripwire
# `_st6_pin_lines`, the GPU-only block count, the seed-copy check, the
# declared-classes pin, the wrapper-walk pin). By package path, not
# `@__FILE__`, so an extract of such a testset still audits the suite.
_suite_files_all() = vcat(joinpath(pkgdir(Octopus), "test", "runtests.jl"),
                          joinpath(_suite_dir(), "common.jl"),
                          [joinpath(_suite_dir(), f) for f in _SUITE_FILES])
_suite_lines() = reduce(vcat, (readlines(f) for f in _suite_files_all()))
_suite_text() = join(_suite_lines(), "\n")

# A test action with observable scheduling and failure, independent of beam storage.
struct _CountingTurnAction <: Octopus.AbstractBeamAction
    calls::Base.RefValue{Int}
    fail::Bool
end
_CountingTurnAction(calls=Ref(0)) = _CountingTurnAction(calls, false)
function Octopus.apply_action!(a::_CountingTurnAction, ctx::Octopus.TrackingContext, rep)
    a.calls[] += 1
    a.fail && error("deliberate action failure")
    return nothing
end

# The suite files' measured minutes as workers of the parallel gate: its order,
# slowest first, and CI's shards (`test/suite_minutes.tsv`, read by the
# driver's `pw_read_minutes`; the layout testset in test/runtests.jl holds its
# files equal to `_SUITE_FILES`). No verdict depends on them.
const _SUITE_MINUTES = pw_read_minutes(joinpath(@__DIR__, "..", "suite_minutes.tsv"))

# Whether the CUDA half of this suite ran at all must be visible in the summary,
# not inferable only by noticing that some testsets printed fewer assertions.
#
# More than twenty testsets are gated behind `_HAS_CUDA && CUDA.functional()`
# (the 2026-08-05 audit counted 24+ in the back half alone and replaced the
# three `else @test true` green-lies with honest skips; gated sets without an
# else still vanish silently — prefer `else @test_skip` in new ones). CI
# (`.github/workflows/ci.yml`) runs on
# `ubuntu-latest` with no GPU, so on CI **every** CUDA test is skipped while the
# run still reports "Testing Octopus tests passed".
#
# That matters more than it looks. The correctness argument for `pic_cuda.jl`
# rests almost entirely on CPU/CUDA parity: the CPU side is independently
# verified (hand-derived kernels, analytic references), the CUDA plane layout has
# no CPU counterpart to be verified against, and the measured parity residual is
# ~1e-15 against a ~1e-5 signal for any plane-level error. Take the parity tests
# away and that argument evaporates -- silently. `AGENTS.md` states the rule for
# contracts ("do not report an unrun check as passed"); this is the same rule for
# the suite.
#
# Ordering caveat (2026-08-05 audit, U17-7): this file aborts at the first
# failing testset, and the tightest physics backstops -- the symplecticity
# validation, the 8% high-energy weak-strong limit, the Yokoya coherent-mode
# contract with its executed negative control -- run at the very END, after
# the whole CUDA block. An abort anywhere earlier silently drops the only
# tests with real discriminating power on absolute beam-beam physics, so a
# red run's summary says nothing about them: fix the first failure and rerun
# before drawing any physics conclusion from what did pass.
const CUDA_TESTS_ACTIVE = Octopus._HAS_CUDA && Octopus.CUDA.functional()

# The CPUs this process may run on. libuv's count honours the affinity mask
# (`taskset`, a cpuset), where `Sys.CPU_THREADS` reports the machine: 128
# under `taskset -c 0-3` on the gate host (plan step 9b, CI run 522). Every
# count of side-by-side subprocesses the suite derives starts here.
_available_cpus() = max(Int(ccall(:uv_available_parallelism, Cuint, ())), 1)

# How many workers run at a time when `parallel=` does not say: half the
# logical CPUs available to the process over each worker's threads (a worker's child
# processes -- the MPI launches, the example and CUDA-arm scripts -- take the
# other half), at most one per 6 GiB of memory, at most the count past which
# the slowest selected file bounds the wall (the selected files' measured
# minutes in `test/suite_minutes.tsv`, the run's device column, summed over
# the slowest one's and rounded up: more workers than that only wait on it),
# and at least 1. Computed at the run from the files it selected, and printed
# in the banner (AGENTS.md, the matrix). A fixed cap of 8 held the third place
# until 2026-12-13: set when the suite summed to less than 8 times its slowest
# file (the parallel gate's stage 2, 2026-12-05), it became the gate's limit
# once the suite outgrew that (291.7 worker-minutes against a slowest file of
# 29.0 on the 2026-12-12 gate: 8 workers took 37.6 min, the slowest file 29.0).
_default_workers_terms(files, minutes; cuda::Bool, available=_available_cpus()) =
    let m = Float64[pw_minutes_of(minutes, f; cuda=cuda) for f in files], longest = isempty(m) ? 0.0 : maximum(m)
        (available=available, threads=available ÷ (2 * Threads.nthreads()), memory=Int(Sys.total_memory() ÷ (6 * 2^30)),
         critical=longest > 0 ? ceil(Int, sum(m) / longest) : max(length(m), 1), total=sum(m; init=0.0), longest=longest)
    end
_default_workers(t) = max(min(t.threads, t.memory, t.critical), 1)

# How many script subprocesses a testset runs at once (the CUDA arm's
# scripts, the example scripts): a few on a node with cores to spare, one at a
# time on a small machine (CI's four cores), so the wall falls towards the
# sum of the scripts' own times over the count with no verdict changing.
_subprocess_slots() = clamp(_available_cpus() ÷ (4 * Threads.nthreads()), 1, 4)

# The suite's one bounded wait on a launched subprocess (CI run 522, plan step 9b):
# `Octopus._wait_or_kill` -- at most `limit` seconds, then SIGKILL to the launcher
# and every descendant it has (an MPI launch's ranks run in sessions of their own)
# and to any process of this user still holding the output pipe (one re-parented
# after the launcher exited), never the SIGTERM whose graceful exit can stall --
# with its watchdog line printed under `label` and, given the capture buffer `out`,
# appended to it, so a caller's failure report shows "killed by the watchdog after
# N s: ..." beside the output. Returns the wait's named tuple; a caller judges `w.ok`
# (exit 0 within the bound) or `w.timed_out`, never `success(proc)`, which waits
# again and would block on an output still held open. A caller that stops a launch
# on purpose uses `Octopus._kill_and_wait`. The tripwires in core.jl ("No watchdog
# sends a launched process SIGTERM ...") fail a `Timer` that kills with SIGTERM and
# a bare `wait` on a process its own scope killed, anywhere in the tree.
function wait_or_kill(proc::Base.Process, limit::Real; label::AbstractString, out::Union{Nothing,IO}=nothing)
    w = Octopus._wait_or_kill(proc, limit)
    if w.timed_out
        println("    WATCHDOG: ", label, ": ", w.message)
        out === nothing || print(out, "\n", label, ": ", w.message, "\n")
    end
    return w
end

# The bytes a call allocates, as an allocation pin reads them: the LEAST of `readings` measurements of
# `f()`. `@allocated` reads a counter every thread of the process adds to (measured on Julia 1.12.4: an
# allocation-free loop read 1.5 MB while another thread allocated), so a collection's finalizers, the
# parallel worker's housekeeping task or another task landing in the window inflate one measurement,
# while the cost a pin names -- a per-call copy, a box, a growth -- is in every one; a pin of exactly zero
# reads zero as soon as one window is quiet. One CUDA luminosity pin read 3.58 MB once against its 200 kB
# bound in the stage 2 repeat gate (docs/experiences.md, "`@allocated` reads the whole process, so a pin
# reads the least of several measurements"). Every `@allocated` of the suite goes through here or sits on
# `_ALLOCATED_EXEMPT` with its reason; the tripwire in core.jl ("Every allocation pin reads the least of
# several measurements ...") holds that through the parser. `f` runs `readings` times: a pin whose call
# changes state between readings must say why every reading still measures the cost it names, or give
# `setup`, which runs before each reading OUTSIDE the measured window and hands its result to `f` (`f(s)`),
# so every reading measures the same call on a state of its own (a recorder that cannot be read twice: plan
# step 5b, review lead R2-6 of plan step 4, which ended the suite's one host-side exemption).
function least_allocated(f; readings::Integer=3, setup=nothing)
    readings >= 1 || throw(ArgumentError("least_allocated: readings = $(readings); give at least 1"))
    least = typemax(Int)
    for _ in 1:readings
        if setup === nothing
            least = min(least, @allocated f())
        else
            s = setup()
            least = min(least, @allocated f(s))
        end
    end
    return least
end
# The `@allocated` sites that do not read through `least_allocated`, each with its reason, keyed by file
# and the measured expression as the parser prints it (`string` of the macro's argument).
const _ALLOCATED_EXEMPT = (
    (file="strong_strong.jl", expr="collide!(s, b1, b2, Octopus.CUDABackend)",
     reason="`CUDA.@allocated` reads the device pool's allocation counter, which no background task of " *
            "the suite advances (the host-side noise of `@allocated` does not reach it)"),
)

# The element registry as ONE state, saved before a block registers scratch kinds and restored after
# it (the hygiene batch, 2026-12-06): the suite's restore sites hand-listed the containers they deleted
# from, correct for the registration they were written against and silent about the next one
# (docs/experiences.md, "A restore written against yesterday's registration misses today's side
# effect"; the 2026-10-23 batch 4b record, section 4). The containers are derived, not listed: every
# constant container of Octopus that the registering functions name -- `register_element_meta!`,
# `register_element_spec!` and what they call in src/knowledge/Knowledge.jl, read through the parser.
# The tripwire in core.jl ("The element registry's save and restore cover every container a
# registration writes") holds them to what a registration measurably writes. A restore leaves what
# did not change in place (a dictionary's iteration order with it). Not a container and not restored:
# the class form a registration `@eval`s on its friendly type; owner decision 10 refuses a claim on
# another kind's type before anything is installed, so a scratch kind's form lands on its own scratch
# type, and "The U12-8 probe leaves the drift's class form as it found it" checks the drift's.
function _element_registry_containers()
    top = Meta.parseall(read(joinpath(pkgdir(Octopus), "src", "knowledge", "Knowledge.jl"), String))
    defs = Dict{Symbol,Vector{Any}}()
    name(sig) = sig isa Expr && sig.head in (:where, :(::)) ? name(sig.args[1]) :
                sig isa Expr && sig.head === :call && sig.args[1] isa Symbol ? sig.args[1] : nothing
    function collect_defs(x)
        x isa Expr || return
        x.head in (:function, :(=)) && length(x.args) == 2 && (n = name(x.args[1])) !== nothing &&
            push!(get!(defs, n, Any[]), x.args[2])
        foreach(collect_defs, x.args)
    end
    collect_defs(top)
    container(s) = isdefined(Octopus, s) && isconst(Octopus, s) &&
                   getfield(Octopus, s) isa Union{AbstractDict,AbstractVector,AbstractSet}
    todo, seen, found = [:register_element_meta!, :register_element_spec!], Set{Symbol}(), Set{Symbol}()
    all(f -> haskey(defs, f), todo) || error("the registering functions are no longer defined in Knowledge.jl")
    while !isempty(todo)
        f = pop!(todo)
        f in seen && continue
        push!(seen, f)
        for body in defs[f], s in _su_symbols!(Set{Symbol}(), body)
            haskey(defs, s) ? push!(todo, s) : (container(s) && push!(found, s))
        end
    end
    return Tuple(sort!(collect(found)))
end
const _ELEMENT_REGISTRY_CONTAINERS = _element_registry_containers()
_element_registry_state() =
    NamedTuple{_ELEMENT_REGISTRY_CONTAINERS}(map(c -> copy(getfield(Octopus, c)), _ELEMENT_REGISTRY_CONTAINERS))
function _restore_element_registry!(saved::NamedTuple)
    keys(saved) == _ELEMENT_REGISTRY_CONTAINERS ||
        error("a registry state of $(keys(saved)), not of the derived containers $(_ELEMENT_REGISTRY_CONTAINERS)")
    for c in _ELEMENT_REGISTRY_CONTAINERS
        live, then = getfield(Octopus, c), saved[c]
        if live isa AbstractDict
            foreach(k -> haskey(then, k) || delete!(live, k), collect(keys(live)))
            for (k, v) in then
                haskey(live, k) && live[k] === v || (live[k] = v)
            end
        else
            isequal(live, then) || (empty!(live); live isa AbstractVector ? append!(live, then) : union!(live, then))
        end
    end
    return nothing
end

# The process-wide state every testset unit starts from, saved before each unit
# and restored after it in both forms (the driver's `pw_bracket`, applied by
# test/runtests.jl; audit lead U33-5: nine testsets set the global seed and
# left it set, so a later pin's verdict could depend on the order the units
# ran in): Octopus's global counter-RNG
# seed and method, and `Random`'s default RNG with the task's seed (each
# `@testset` restores both for its own body and starts it from that seed, the
# last `Random.seed!`, measured 2026-12-05: so a `Random.seed!` in a block
# unit's code outside its testsets reseeded every testset after it), saved and
# restored as Test's own `@testset` does. Not the stream-id counter and its
# registry: an id is an identity, and handing one out twice in a process would
# let two live beams share a stream.
_suite_rng_save() = (Octopus.global_rng_seed(), Octopus.global_rng_method(),
                     copy(Random.default_rng()), copy(Random.get_tls_seed()))
function _suite_rng_restore(saved)
    Octopus.set_global_rng!(; seed=saved[1], method=saved[2])
    copy!(Random.default_rng(), saved[3])
    copy!(Random.get_tls_seed(), saved[4])
    return nothing
end
const _SUITE_BRACKET = pw_bracket(_suite_rng_save, _suite_rng_restore)

# Two `ReferenceParticle`s describing one physical reference whatever key each
# was typed with (API migration ruling 17, design D4-14): TEST SUPPORT ONLY, no
# runtime path calls it (stage 6 is its first runtime consumer). The structural
# `==` stays the record's identity (typed key and value), so `E0 = x` and the
# `p0c` derived from it are two records; this compares the resolved physics.
#
# The bound, derived from the rounding count of the four-key conversions of
# `_reference_derive` (src/beam/reference.jl), u = eps(Float64)/2, to first
# order. A reference typed with E0 stores it exactly. Its derived fields carry
# their forward roundings: gamma0 = E0/mc2 one (u); p0c = sqrt((E0 - mc2) *
# (E0 + mc2)) the two sums of exact inputs (u each) and the product (u), halved
# by the square root, plus its own (2.5u); brho = p0c / c_q, c_q = CLIGHT *
# |charge| (u when |charge| is not a power of two), and the division (u):
# 4.5u. A second reference typed with that field rebuilds E0 with relative
# error at most: from gamma0, the product gamma0 * mc2 (u + u = 2u); from p0c,
# sqrt(p0c^2 + mc2^2), where the input's error enters weighted by beta0^2 <= 1
# and the two squares, the sum and the root add 2u (2.5u + 2u = 4.5u); from
# brho, p = brho * c_q first (4.5u + u + u = 6.5u), then the p0c rule (6.5u +
# 2u = 8.5u). Two spellings of one reference, each at most 8.5u from the E0
# they share, therefore differ by at most 17u: that is the default `rtol`,
# derived, not fitted (second-order terms are below 1e2 u^2, 30 orders down).
# Its measurement on the round trips is the testset "Beam reference: one
# reference spelled through the four keys ..." in beam_reference.jl.
# Runtime code since API migration stage 6 (ruling 40, D6-14): the bound and the comparison live in
# `src/beam/reference.jl` (`Octopus._SAME_REFERENCE_RTOL`, `Octopus._same_reference`), where the ramp's
# entrance check and the executor's window transition read them; the suite keeps its spelling through
# these forwards, so every pin reads the one definition.
const _SAME_REFERENCE_RTOL = Octopus._SAME_REFERENCE_RTOL
_same_reference(a::ReferenceParticle, b::ReferenceParticle; rtol::Real=_SAME_REFERENCE_RTOL) =
    Octopus._same_reference(a, b; rtol=rtol)

# The tree-side pin on the identity contract's ratios at their frozen multipliers: ONE constant for the two
# testsets that assert it, the stage 6 testset (analysis_twiss.jl; every row and the worst) and "Physics
# contracts" (contracts_metadata.jl; the worst), which is why it lives in this file since the 2026-12-05 peel. The one-tenth rule (H15) is a property of the two MEASURED arms (the multiplier table's
# comments: every row under 0.1 natively and under -C haswell, both arms' worst 0.0948). The suite also runs on CPU
# classes nobody measured: CI run 436 (2026-09-13, the ubuntu runner) put three rows at 0.154, 0.125 and 0.115
# (the multiplier-1 residual of c_d8_round_trip is one ulp there, half an ulp in both arms). The pin is therefore
# one half: more than five times the arms' worst (0.0948), 3.25 times the runner's observed worst (0.154) and half
# the contract's own threshold, so a row that trips it has lost more than half its H15 headroom. A failure names
# its row (the let contexts), and the stage 6 testset prints the full slug table so that a CI log measures the
# runner's class row by row. The value lives here ONCE: the run-436 fix (21bce7d) moved the stage 6 testset's two
# literal 0.1 pins (the worst row and the per-row loop) to 0.5 and left the third literal in "Physics contracts",
# and CI run 437 (ce43179) was red there at the same 0.1537; `_st6_pin_lines` and the tripwire at the end of the
# stage 6 testset read the suite by its package path (so an extract of the testset still audits the suite) and
# require every ratio pin of the two blocks to name the constant.
# The RE-OPEN rule (the run-436 history section, "Not fixed here, still carried", restated with the run-437 fix): the
# pin is one half, but a row whose ratio at its frozen c sits above 0.25 in a readable CI table (the runner class) or
# in either measured arm re-opens that row's measurement before the pin trips: the H15 table gets a documented
# third-arm entry or the row's kappa is re-examined (the "ratio that moves with the CPU target" tell of
# docs/experiences.md), never a hand move of c or of the pin. It is not H15's ten-times rule: H15 sets c from the two
# measured arms' maxima (c = max(8, 2^ceil(log2(10 max)))); the re-open rule reads the ratios at the frozen c and
# says when a row must be measured again. The ::notice chunks in the stage 6 testset carry the runner's table.
const _ST6_PIN = 0.5
struct TestNoopObserver <: Octopus.AbstractBeamObserver end
Octopus.observe!(::TestNoopObserver, ctx::Octopus.TrackingContext, rep) = nothing
mutable struct TestTurnObserver <: Octopus.AbstractBeamObserver
    turns::Vector{Int}
end
Octopus.observe!(
    observer::TestTurnObserver, ctx::Octopus.TrackingContext, rep) =
    push!(observer.turns, Int(ctx.turn))
# Deterministic beam of `n` particles, with `dead` marked non-finite in a
# rotating choice of coordinate. Poisoning different coordinates matters: a
# particle killed through `py` keeps a perfectly ordinary `x` and `z`, so a mask
# that tested only the coordinates a given reduction reads would keep it.
function loss_test_coords(n)
    s(scale, phase) = [scale * sin(0.7 * i + phase) for i in 1:n]
    return Dict(:x => s(1.0e-4, 0.0), :px => s(1.0e-5, 0.3),
                :y => s(1.0e-4, 0.9), :py => s(1.0e-5, 1.2),
                :z => s(1.0e-2, 2.0), :pz => s(1.0e-4, 2.5))
end
const _LOSS_FIELDS = (:x, :pz, :py, :z, :px, :y)
function loss_test_rep(n, dead; values=nothing)
    c = loss_test_coords(n)
    for (k, d) in enumerate(dead)
        field = _LOSS_FIELDS[mod1(k, 6)]
        c[field][d] = values === nothing ? (isodd(k) ? NaN : Inf) : values
    end
    return Phase6DRep(c[:x], c[:px], c[:y], c[:py], c[:z], c[:pz])
end
function loss_survivor_rep(n, dead)
    c = loss_test_coords(n)
    keep = setdiff(1:n, dead)
    return Phase6DRep((c[k][keep] for k in (:x, :px, :y, :py, :z, :pz))...)
end
aperture_beam(n; seed=7) = begin
    set_global_rng!(seed=seed, method=:philox)
    Beam(n, CPUThreadsBackend, Float64; beta=(0.5, 0.5, 10.0), alpha=(0.0, 0.0, 0.0),
         emit=(1.0e-3, 1.0e-3, 1.0e-2) .^ 2 ./ (0.5, 0.5, 10.0), cutoff=4.0, rng_id=1,
         charge=-1.0, mc2=EMASS_EV, E0=1.0e10, npart=1.0e11)
end
# `===` elementwise, so NaN compares equal to NaN. Ordinary `==` would call two
# identically-dead beams different. Both sides are pulled to host first: `===`
# cannot be broadcast across a device and a host array.
coords_identical(a, b) = all(all(Array(x) .=== Array(y))
                             for (x, y) in zip(coordinate_arrays(a), coordinate_arrays(b)))
# The source walker of the derived-list tripwires (plan step 4, unit A1: the
# `:auto` block rule, the deposit-method codes, the pair-schedule receipt
# builder): every expression of `files` for which `pred(expr)` holds, with the
# line of the nearest preceding line node and the innermost enclosing function's
# name (`nothing` at top level). Through the parser, so a comment that quotes a
# retired spelling never matches and a reformatted site still does.
_src_jl_files(dirs::AbstractString...) = sort([joinpath(root, f) for d in dirs
                                               for (root, _, fs) in walkdir(joinpath(pkgdir(Octopus), d))
                                               for f in fs if endswith(f, ".jl")])
_src_jl_files() = _src_jl_files("src")
_callee_name(f) = f isa Symbol ? f :
                  f isa Expr && f.head === :. && f.args[2] isa QuoteNode ? f.args[2].value : nothing
function _defined_function_name(ex::Expr)
    ex.head === :function || (ex.head === :(=) && ex.args[1] isa Expr &&
                              ex.args[1].head in (:call, :where)) || return nothing
    sig = ex.args[1]
    while sig isa Expr && sig.head in (:where, :(::))
        sig = sig.args[1]
    end
    return sig isa Expr && sig.head === :call ? _callee_name(sig.args[1]) : nothing
end
function _src_expr_sites(pred, files)
    out = NamedTuple{(:file, :line, :func, :expr),Tuple{String,Int,Any,Expr}}[]
    for file in files
        line = Ref(0)
        walk(ex, func) = begin
            if ex isa LineNumberNode
                line[] = ex.line
            elseif ex isa Expr
                inner = something(_defined_function_name(ex), Some(func))
                pred(ex) && push!(out, (file=relpath(file, pkgdir(Octopus)), line=line[], func=inner, expr=ex))
                foreach(a -> walk(a, inner), ex.args)
            end
            return nothing
        end
        walk(Meta.parseall(read(file, String); filename=file), nothing)
    end
    return out
end

# ---------------------------------------------------------------------------
# The rounding reader's suite judgement (test/suite/rounding_float64.jl and rounding_float32.jl, one
# precision each, each a worker of its own; docs/design/rounding_simplification.md, section 10): every
# instance of `_rounding_instances(T)` read by `_rounding_read` at the suite's 400 particles, turn by turn
# up to the instance's turns, CUDA active (the `:cpu` rows on the CPU arm alone); on a host with no GPU
# (CI) the CPU halves run and the CUDA halves skip loudly. Built by the batch's unit U1a; the per-kind
# class testset of elements_tracking.jl it replaced was removed by unit U1b.
# ---------------------------------------------------------------------------
# The reader's test kinds (runtime ops of the suite, so no registered kind carries them; the CPU arm alone, through
# `track!`): a thin kick px -= k x^3 whose x is read through Float64 when `N` (the narrowing a Float64-grade helper
# inside a 256-bit data path would be; rounding_float64.jl's red witness of the review lead RV-2).
struct RoundingNudgeKick{K,N} <: Octopus.AbstractTrackOp
    k::K
end
@inline function (op::RoundingNudgeKick{K,N})(x, px, y, py, z, pz) where {K,N}
    xs = N ? oftype(x, Float64(x)) : x
    return (x, px - op.k * xs * xs * xs, y, py, z, pz)
end

# The same kick in a kind that declares no 256-bit route (`_no_exact_route`; the red-witness testset's witness of the
# no-route branch, the review lead RV-7): no registered kind declares one, so the branch is reached by this one alone.
struct RoundingNoRouteKick{K} <: Octopus.AbstractTrackOp
    k::K
end
@inline (op::RoundingNoRouteKick)(x, px, y, py, z, pz) = (x, px - op.k * x * x * x, y, py, z, pz)
Octopus._no_exact_route(::RoundingNoRouteKick) = "a test kind of the suite declares none (test/suite/common.jl)"

# The instance set of one precision, built once per process (its compile is most of its 1 to 2 minutes), with its moved
# pins reported, not thrown (`_rounding_instance_set`; the second review pass's lead RV-11): a row whose survival moved
# off its pinned turns is red by name in the turns testset (`rounding_suite_turns`) and judged at its pinned turns or
# the fewer it now survives, the other rows judged as usual. The validation scripts keep the refusal
# (`_rounding_instances`).
const _ROUNDING_SUITE_SETS = Dict{DataType,Any}()
rounding_suite_set(::Type{T}) where {T} =
    get!(() -> Logging.with_logger(() -> Octopus._rounding_instance_set(T), Logging.NullLogger()), _ROUNDING_SUITE_SETS, T)
rounding_suite_instances(::Type{T}) where {T} = rounding_suite_set(T).rows
# Each instance's reading by the set's judgement, (T, label) => the reader's result, kept for the declarations'
# bounds tripwire in the same process (`rounding_suite_declared_reading`; unit F2 of the batch's third session).
const _ROUNDING_SUITE_READS = Dict{Tuple{DataType,String},Any}()

function rounding_suite_judge(::Type{T}) where {T}
    O = Octopus
    cuda = CUDA_TESTS_ACTIVE ? O._contract_policy(CUDABackend) : nothing
    instances = rounding_suite_instances(T)
    cuda === nothing && @test_skip "CUDA inactive: the CUDA arm of every $(T) instance of the rounding set (G, X and " *
                                   "the untouched check on the CUDA arm) is not exercised"
    println("rounding reader, $(T): $(length(instances)) instances, ",
            count(r -> r.arms === :cpu, instances), " on the CPU arm alone, CUDA ", cuda === nothing ? "inactive" : "active")
    moved = Dict(m.label => m for m in rounding_suite_set(T).moved)
    isempty(moved) || println("rounding reader, $(T): $(length(moved)) rows OFF THEIR PINNED TURNS (red by name in the ",
                              "turns testset), each judged at its pinned turns or the fewer it now survives")
    t_all = time()
    for inst in instances
        t0 = time()
        r = try
            Logging.with_logger(Logging.NullLogger()) do
                O._rounding_read(inst.label, inst.element, T; turns=max(inst.turns, 1), arms=inst.arms, cuda=cuda,
                                 runtime_label=inst.runtime_label)
            end
        catch err
            # one instance that throws is red by name; the set goes on
            println("  ", rpad(inst.label, 70), " ", T, " THREW: ", first(sprint(showerror, err), 400))
            @testset let instance = inst.label, T = T, threw = first(sprint(showerror, err), 400)
                @test false
            end
            continue
        end
        _ROUNDING_SUITE_READS[(T, inst.label)] = r
        # THE rule, the triage's too (`_rounding_verdict`; the review lead RV-11): the row's turns, the reference verified
        # or no route declared (named), no loss an aperture did not stop, no violation
        v = O._rounding_verdict(r; row_turns=inst.turns)
        println("  ", rpad(inst.label, 70), " ", T, " ", inst.turns, " turns ", round(time() - t0; digits=1), " s",
                r.declared === nothing ? "" : " [declared: $(r.declared.regime)]",
                isempty(r.members) ? "" : " [declared members: $(length(r.members))]")
        haskey(moved, inst.label) &&
            println("      MOVED pinned at $(moved[inst.label].pinned) turns, derived $(moved[inst.label].derived): judged at ",
                    inst.turns, " (red in the turns testset)")
        println("      CHECK ", r.reference_check)   # the reference's verification, its numbers (the nudge, the 512-bit gap)
        foreach(v -> println("      NAMED ", v), r.named)
        foreach(v -> println("      RED ", v), r.violations)
        # a declared instance's re-reading on this tree: the worst of either arm from exact and of CPU against CUDA over
        # the declaration's coordinates at every turn, beside its bounds in T (the bounds are the census's x 4)
        if r.declared !== nothing
            k = T === Float64 ? 1 : 2
            println("      DECLARED worst (from exact, CPU-CUDA) in ulps of the element-boundary scale: ",
                    join(("t$(t) ($(O._rounding_sig(v.d, 4)), $(O._rounding_sig(v.cc, 4)))" for (t, v) in sort!(collect(r.declared_worst); by=first)), ", "),
                    "; bounds exact $(r.declared.exact_bound[k])$(r.declared.exact_scaled ? " (x max(envX, 1) where a cause scales)" : ""), ",
                    "CPU-CUDA $(r.declared.cpu_cuda_bound[k])",
                    join(" ($(first(c.regime, 24)): x $(c.cpu_cuda_scale))" for c in Octopus._declared_causes(r.declared) if c.cpu_cuda_scale != 1))
        end
        foreach(x -> println("      RED ", x), (x for x in v.reasons if !(x in r.violations)))   # the rule's own reasons
        @testset let instance = inst.label, T = T, reasons = v.reasons
            @test v.checks.turns                  # a lattice magnet of the row survives at least one pass
            @test v.checks.reference              # the reference routes and verifies in 256 bits, or no route is declared (named)
            @test v.checks.losses                 # the CPU arm's own beam alive over the row's turns (an aperture's losses exempt)
            @test v.checks.violations
        end
    end
    println("rounding reader, $(T): ", round((time() - t_all) / 60; digits=2), " min for the set")
    return nothing
end

# The declared classes' witnesses (docs/design/rounding_simplification.md, section 4.1): for every regime literal a
# `DeclaredClass(...)` call states under src/ (read by the parser), one inside instance (the census's witness,
# U0/out/witness.txt; a pitched sextupole in place of the pitched marker, a single beam in place of the two-beam line,
# since a line's declared member is not judged by X), one per precision where the two differ, and one outside
# instance, each a row of `_rounding_instances`. The precisions a declaration is read in are not listed here: they are
# its own, read off the cause the inside row declares (`_declared_in` in each T; review lead RV-11 of the batch's
# first review pass, unit F2 of its third session).
const ROUNDING_DECLARATION_WITNESSES = Dict(
    "a curved body without kicks turning 1.56 rad or more per pass (a quarter or half turn), with or without pole faces" =>
        (inside="sbend quarter turn with pole faces", outside="sbend just under the quarter-turn edge",
         beyond=("stepped body with a gradient at a quarter turn per body step (F2)",)),
    "a drift-kick body whose kick carries more than the dipole and a normal gradient (a skew gradient, a sextupole)" =>
        (inside="drift-kick body under Forest-Ruth with a skew gradient k1s 1, 0.1 rad per step",
         outside="drift-kick body under Forest-Ruth, k1 1.0, nst 3 (R1-2)"),
    "a curved body with kicks of 32 or more body steps, 20 or more in Float32 (a drift-kick or `:exact` body)" =>
        (inside="added: faces twin drift_kick: h 0.1 b0 0.08 kn1 0.02 nst 64 o4, faces 0.05, bend_fringe off",
         outside="drift-kick body"),
    # the pitched frame's momenta (unit P of the fourth session, review lead RV3-20): its outside row is pitched below a
    # pitch sine of 2^-15 (the faces' offset cause beside it removed by the faces' offset session, unit F: z within X)
    "a pitched frame's momenta (a misalignment's pitch sine from 2^-15 up to 10 mrad)" =>
        (inside="sextupole of 1 m pitched by 10 mrad (a 5 mm pivot shift)", outside="quadrupole of 3 m pitched by 0.02 mrad in x and y (RV3-20)",
         beyond=("quadrupole of 1 cm y_pitch beyond the 10 mrad edge",)),
    "a transverse translation above 0.1 mm (the element rounds at the displaced beam's scale)" =>
        (inside="octupole at x and y offsets 1 cm (R1-8)", outside="sextupole translated at the 0.0001 m edge"),
    # (renamed by unit F of the faces' offset session: guarded on the frame's axes turning, girders holding a bend too)
    "a misaligned curved element or beam line holding a bend (its frame's axes turn)" =>
        (inside=(Float64="added: sbend angle 0.1 nst 2, tilt 0.01 only", Float32="added: sbend angle 0.1 nst 2, x_offset 1e-4 only"),
         outside="sbend fringe ref_tilt"),
    # (the faces' offset session, review lead RV4-10) a curved frame pitched from 2^-15 up: px beyond the merged 32768's
    # census; outside, the same bend pitched below 2^-15
    "a pitched curved frame's px (a curved element or beam line holding a bend, its pitch sine from 2^-15 up to 10 mrad)" =>
        (inside="added: sbend L 3 angle 0.3 k1 0.2 nst 8 o4, y_pitch 2e-3", outside="added: sbend L 3 angle 0.3 k1 0.2 nst 8 o4, y_pitch 2e-5"),
    "a solenoid (plain, or with multipoles at nst 1) turning from 0.13 rad below to 0.16 rad above pi per body step (ks d/2), |ks| up to 8.5 per m" =>
        (inside=(Float64="solenoid at the 3.14 rad per step edge", Float32="solenoid beyond the 3.14 rad per step edge"),
         outside="solenoid L 0.1 at pi per step (the band's largest reading)"),
    "a solenoid (plain, or with multipoles at nst 1) turning from 0.13 rad below to 0.16 rad above pi per body step (ks d/2), |ks| from 8.5 to 140 per m" =>
        (inside="solenoid L 0.1 at pi per step (the band's largest reading)",
         outside="solenoid 3.35 rad per body step (beyond the pi band)",
         beyond=("solenoid with a quadrupole at 3.14 rad per body step (a documented limit, undeclared)",
                 "solenoid L 0.03 at pi per step (|ks| 209, beyond the declared 140 per m: a documented limit)")),
    "damping only inside dispersion or coupling maps" =>
        (inside="radiation damping in maps", outside="radiation exciting in maps"),
    "a patch whose offset turned by its angles exceeds 1 mm" =>
        (inside="backlog: patch angles 0.05 with offsets (_patch_map radicand)", outside="patch beyond the angle edge"),
)

# Every regime literal of a `DeclaredClass(...)` call under src/ (the parser: a declaration is reached by its literal).
function rounding_declared_regimes()
    out = String[]
    for file in _src_jl_files()
        for m in eachmatch(r"DeclaredClass\(\s*\"((?:[^\"\\]|\\.)*)\"", read(file, String))
            push!(out, unescape_string(m.captures[1]))
        end
    end
    return sort!(unique!(out))
end

# Every cause the ops of an instance declare, in any precision (`_declared_causes` of each op's `_declared_class` at the
# turns the row is read, a wrapped line's members included, as `_rounding_declared_members` walks them, without its
# precision filter).
function rounding_declared_causes(element, turns::Integer=Octopus._DECLARED_SURVIVAL_TURNS)
    O = Octopus
    out = O.DeclaredClass[]
    for (_, d) in O._rounding_declared_members(O._rounding_compiled_ops(element); turns=turns)
        append!(out, O._declared_causes(d))
    end
    return out
end

# Format only after deciding. Ratios and the bound rule keep their full precision.
function rounding_declaration_line(T, regime, inside, r, outside)
    string("  declared in $(T): \"$(regime)\": witness $(inside.label) at $(Octopus._rounding_fmt(r.witness.ratio)) of C_A(P) ",
                "max(envX, 1) ($(r.witness.arm) $(r.witness.coordinate), $(r.witness.turn) turns, envX ",
                "$(Octopus._rounding_fmt(r.witness.envX))); outside $(outside.label)")
end
function rounding_bound_line(T, key, stated, rule, q, at)
    string("  declared bound in $(T): \"$(key[1])\" $(key[2]) $(stated[key]) against the rule's $(rule) from ",
                "$(Octopus._rounding_fmt(q)) ulps ($(at), $(Octopus._CROSS_BACKEND_SUITE_PARTICLES) particles)")
end

# The declarations' tripwires in one precision (the note's section 4.1): every declaration has a witness entry and
# every entry a declaration; each declaration's inside instance reaches it and its outside instance does not; its
# rows are open rows of docs/todo.md; its witness reads beyond C_A(P) max(envX, 1) (envX run for it).
function rounding_suite_declarations(::Type{T}) where {T}
    O = Octopus
    regimes = rounding_declared_regimes()
    # the parser read the declarations: no hand-copied count (unit U3's removal of the device declaration left a
    # stale `>= 12` here, 2026-12-12); the two checks below tie every parsed regime to the witness table and back,
    # so a parser that reads nothing leaves every witness entry stale, red by name
    @test !isempty(regimes)
    @testset let unwitnessed = setdiff(regimes, keys(ROUNDING_DECLARATION_WITNESSES))
        @test isempty(unwitnessed)                         # a declaration with no witness is red by name
    end
    @testset let stale_entries = setdiff(keys(ROUNDING_DECLARATION_WITNESSES), regimes)
        @test isempty(stale_entries)                       # a witness of a removed declaration
    end
    instances = rounding_suite_instances(T)
    by_label = Dict(r.label => r for r in instances)
    # the rows' tripwire reads docs/todo.md from the package directory: an installation without its docs skips it
    # loudly, named and counted per declaration (small observation (7) of the batch's second session), never silently
    open_rows = O._todo_open_rows()
    open_rows === nothing && println("  declared in $(T): docs/todo.md is absent at $(O._todo_path()): every declaration's ",
                                     "docs/todo.md rows are NOT CHECKED (an installation without its docs)")
    cuda = CUDA_TESTS_ACTIVE ? O._contract_policy(CUDABackend) : nothing
    declared_of(r) = join((d.regime for (_, d) in O._rounding_declared_members(O._rounding_compiled_ops(r.element), T; turns=max(r.turns, 1))), " || ")
    for regime in sort!(collect(keys(ROUNDING_DECLARATION_WITNESSES)))
        w = ROUNDING_DECLARATION_WITNESSES[regime]
        inside = by_label[w.inside isa AbstractString ? w.inside : getfield(w.inside, Symbol(T))]
        outside = by_label[w.outside]
        # the precisions a declaration is read in are its own (RV-11): the cause of this regime that the inside row's
        # ops declare, bounding something in T (`_declared_in`); no hand-copied list
        causes = rounding_declared_causes(inside.element, max(inside.turns, 1))
        cause = findfirst(c -> c.regime == regime, causes)
        @testset let regime = regime, witness_label = inside.label
            @test cause !== nothing                       # the inside row reaches the declaration in some precision
        end
        cause === nothing && continue
        if !O._declared_in(causes[cause], T)
            println("  declared in $(T): \"$(regime)\": bounds nothing in $(T) (its declaration's own bounds), not read here")
            continue
        end
        r = Logging.with_logger(Logging.NullLogger()) do
            O._rounding_read(inside.label, inside.element, T; turns=inside.turns, arms=inside.arms, cuda=cuda,
                             runtime_label=inside.runtime_label, witness=true)
        end
        problems = r.declared === nothing ? ["the witness reads no declaration"] :
                   O._rounding_declaration_problems(r.declared, r.witness; open_rows=open_rows)
        open_rows === nothing && @test_skip "\"$(regime)\": its docs/todo.md rows $(r.declared === nothing ? "" : r.declared.todo_rows) " *
                                            "NOT CHECKED: docs/todo.md is absent at $(O._todo_path())"
        println(rounding_declaration_line(T, regime, inside, r, outside))
        foreach(p -> println("      RED ", p), problems)
        @testset let regime = regime, T = T, witness_label = inside.label, outside_label = outside.label
            @test occursin(regime, declared_of(inside))   # the inside instance reaches the declaration
            @test !occursin(regime, declared_of(outside)) # the outside instance does not
            @test r.declared !== nothing && occursin(regime, r.declared.regime)
            @test isempty(problems)                       # its rows open, its witness beyond C_A(P) max(envX, 1)
            @test isempty(r.violations)
        end
        # a row beyond the range's upper edge (`_rounding_declaration_beyond_rows`, review lead RV-8): undeclared, and X
        # reads its B red by name, so the edge is where X takes over
        for label in get(w, :beyond, ())
            b = only(x for x in O._rounding_declaration_beyond_rows(T) if x.label == label)
            rb = Logging.with_logger(Logging.NullLogger()) do
                O._rounding_read(b.label, b.element, T; turns=b.turns, arms=b.arms, cuda=cuda)
            end
            println("  declared in $(T): \"$(regime)\": beyond its range, $(label): ",
                    isempty(rb.violations) ? "no violation" : first(rb.violations))
            @testset let regime = regime, T = T, beyond_label = label
                @test b.turns >= 1 && rb.verified
                @test !occursin(regime, declared_of(b))   # beyond the range: undeclared
                @test any(v -> occursin("a design signal (category B)", v), rb.violations)
            end
        end
    end
    rounding_suite_declared_bounds(T)
    return nothing
end

# The reading of one instance of the set at the suite's N: the set's judgement's in this process, else read here.
function rounding_suite_declared_reading(::Type{T}, inst) where {T}
    get!(_ROUNDING_SUITE_READS, (T, inst.label)) do
        cuda = CUDA_TESTS_ACTIVE ? Octopus._contract_policy(CUDABackend) : nothing
        Logging.with_logger(Logging.NullLogger()) do
            Octopus._rounding_read(inst.label, inst.element, T; turns=max(inst.turns, 1), arms=inst.arms, cuda=cuda,
                                   runtime_label=inst.runtime_label)
        end
    end
end

# The declared bounds' tripwire (the note's section 4.1; review lead RV-3 of the batch's first review pass): every
# cause's stated bound in T, each arm from the 256-bit result and CPU against CUDA, is the census's rule on this tree
# within a factor 2: the rule's bound from the suite's own reading (the worst, over the set's instances the cause is
# declared on, of either arm at every turn up to the row's on each coordinate it names, times four, rounded up to a
# power of two; the census reads 2000 particles beside the suite's 400, so the stated bound may be one power of two
# above the suite's rule, no more). A bound left wider (U1a's near-round 8192 after unit U3 moved its kernel: 8 times
# the rule) hides a regression up to it, and reads red here by name. Every cause naming a coordinate is held to its
# readings, as the census reads a cause over the instances inside its guard (unit D of the batch's fourth session:
# until then only the bounding cause, the merge's larger bound, was, so raising one of two merged causes, the pitched
# frame over the misaligned curved element on a rolled curved frame, left the other held to the readings of the
# instances it alone is declared on); a cause bounding no coordinate anywhere is red by name below.
function rounding_suite_declared_bounds(::Type{T}) where {T}
    O = Octopus
    pow2up(x) = x <= 0 ? 0 : 2^ceil(Int, log2(x))
    worst = Dict{Tuple{String,Symbol},Tuple{Float64,String}}()     # (regime, :exact or :cpu_cuda) => (ulps, where)
    stated = Dict{Tuple{String,Symbol},Int}()
    seen = Set{String}()                                            # every cause a declared instance of the set reads in T
    bounding = Set{String}()                                        # every cause that is the bounding cause of some coordinate
    for inst in rounding_suite_instances(T)
        isempty(O._rounding_declared_members(O._rounding_compiled_ops(inst.element), T; turns=max(inst.turns, 1))) && continue
        r = rounding_suite_declared_reading(T, inst)
        r.declared === nothing && continue           # a line holding a declared member: its member's bound is not read
        foreach(k -> push!(seen, k.regime), O._declared_causes(r.declared))
        for (kind, bound) in ((:exact, O._declared_exact), (:cpu_cuda, O._declared_cpu_cuda)), c in r.declared.coordinates
            b = bound(r.declared, T, c)
            b === nothing && continue
            # a reading per turn: either arm from exact, or CPU against CUDA; an exact bound that scales by max(envX, 1)
            # (`exact_scaled`, unit D of the fourth session) is read in its own form, d / max(envX, 1), d itself where
            # the reader ran no envX (the reading within the absolute bound: an upper bound of the scaled one)
            raw(row) = kind === :exact ? max(isnan(row.d_cpu) ? 0.0 : row.d_cpu, isnan(row.d_cuda) ? 0.0 : row.d_cuda) :
                                         (isnan(row.cc) ? 0.0 : row.cc)
            # every cause naming c with a bound in T is held to the reading; the bounding cause of c (the cause naming c
            # whose bound, as it applies here, is the merge's) is noted for the check below. A CPU-against-CUDA bound
            # applied at a scale (`cpu_cuda_scale`, the pitched frame's quantum) is read in its stated form, cc / scale.
            for k in O._declared_causes(r.declared)
                (c in k.coordinates && bound(k, T) !== nothing) || continue
                bound(k, T, c) == b && push!(bounding, k.regime)
                scaled = kind === :exact && k.exact_scaled
                ccs = kind === :cpu_cuda ? k.cpu_cuda_scale : 1.0
                q = maximum((scaled && !isnan(row.envX) ? raw(row) / max(row.envX, 1.0) : raw(row) / ccs for row in r.rows if row.c == c); init=0.0)
                stated[(k.regime, kind)] = bound(k, T)
                q > get(worst, (k.regime, kind), (-1.0, ""))[1] &&
                    (worst[(k.regime, kind)] = (q, "$(inst.label) $(c)$(scaled ? ", over max(envX, 1)" : "")$(ccs == 1 ? "" : ", over its scale $(ccs)")"))
            end
        end
    end
    # a cause that bounds no coordinate on any instance of the set that reads it in T (another cause names each of its
    # coordinates with a bound at least as wide wherever it is declared): it changes no verdict and its bound is held to
    # no reading; red by name (the Float32 face cause of the misaligned curved element, removed by unit D of the batch's
    # fourth session, small observation (3))
    println("  declared causes in $(T): $(length(seen)) read on the set's declared instances, $(length(bounding)) bounding a coordinate")
    @testset let T = T, causes_bounding_nothing = sort!(collect(setdiff(seen, bounding)))
        @test isempty(causes_bounding_nothing)
    end
    for key in sort!(collect(keys(stated)))
        q, at = get(worst, key, (0.0, "none"))
        # Without a CUDA arm (CI's runners have no GPU) no instance reads CPU against CUDA, so a CPU-against-CUDA
        # bound has no rule to be held to: named and skipped, never judged against a rule of 0 (CI run 528 read
        # `32768 <= 0` on the quarter turn and `4096 <= 0` on many steps in Float32 and stopped both files there).
        if key[2] === :cpu_cuda && !CUDA_TESTS_ACTIVE
            println("  declared bound in $(T): \"$(key[1])\" cpu_cuda $(stated[key]) NOT JUDGED: CUDA inactive, no ",
                    "CPU-against-CUDA reading")
            @test_skip "CUDA inactive: the CPU-against-CUDA bound $(stated[key]) of \"$(key[1])\" in $(T) has no reading"
            continue
        end
        rule = pow2up(4 * q)
        println(rounding_bound_line(T, key, stated, rule, q, at))
        @testset let regime = key[1], T = T, bound = key[2], stated_bound = stated[key], rule = rule, worst = q, at = at
            @test stated_bound <= 2 * rule
        end
    end
    return nothing
end

# The pitched frame's cause in one precision (`_declared_class(::MisalignedElement, ...)`, src/elements/misalignment.jl;
# review lead RV3-20 of the batch's fourth session, its unit P): the momenta (x, px, py) declared only from a pitch sine
# of 2^-15, a binade under where their quantum's B begins, their CPU-against-CUDA bound from 2^-14. Below the threshold
# X reads x, px and py: a defect planted on the CUDA arm's px (256 ulps of its scale, the reader's CUDA arm the CPU arm's
# own series moved) is read by the CUDA arm's X, where the base's exact bound, 32768 at any pitch, let it pass. z is X's
# at every pitch in both precisions since the faces' offset session (2026-12-13, unit F): the faces' longitudinal offset
# is formed from small quantities (`_misalign_matrix_delta`), and the cause that declared it (Float64 8192 at any pitch,
# Float32 4096 from 2^-15) is gone, so a z defect planted below and above the threshold is read by X in each precision
# (red on 465e4705, where the face offset's bound held it). Unit D's finding: a Float32 sector bend offset in x alone
# reads a pitch sine of 7.45e-9 (the frame's rounding residue), which took the pitched frame's cause and held py at
# 32768; it is below the threshold, so no pitched cause is in force there, and its reading is green with py by X. Red on
# the base of unit P (7fa7721f): the planted px and z read by G alone, the guards' regimes absent, the bend's py declared.
function rounding_suite_pitched_frame(::Type{T}) where {T}
    O = Octopus
    momenta = "a pitched frame's momenta"
    op(spec) = only(O._rounding_compiled_ops(O._cross_backend_in_precision(spec, T)))
    regimes(spec) = (d = O._declared_for(O._declared_class(op(spec)), T); d === nothing ? String[] : [k.regime for k in O._declared_causes(d)])
    sext(p) = SextupoleSpec(L=0.25, k2=6.0, nst=2, x_pitch=p)
    # the guards: below a pitch sine of 2^-15 (3.05e-5) nothing; from it the momenta, their CPU-against-CUDA bound from
    # 2^-14 (6.1e-5); beyond 10 mrad none; z declared by no pitched cause at any pitch
    for p in (1.0e-8, 1.0e-6, 3.0e-5, 3.1e-5, 6.0e-5, 6.2e-5, 1.0e-4, 1.0e-3, 0.0099, 0.0101)
        rs = regimes(sext(p))
        d = O._declared_class(op(sext(p)))
        # below 2^-15 nothing is declared at all (the faces' offset's cause gone): each bound read as `nothing` there
        ex(c) = d === nothing ? nothing : O._declared_exact(d, T, c)
        cc(c) = d === nothing ? nothing : O._declared_cpu_cuda(d, T, c)
        @testset let T = T, pitch = p, regimes = rs
            @test any(r -> startswith(r, momenta), rs) == (3.1e-5 <= p < 0.01)
            @test (d === nothing) == (p < 3.1e-5)
            @test !any(r -> occursin("face offset", r), rs) && ex(:z) === nothing
            # (beyond 10 mrad the sextupole's ends move 1.26 mm: px is the translation's, 4096)
            @test ex(:px) === (3.1e-5 <= p < 0.01 ? 32768 : p < 0.01 ? nothing : 4096)
            @test (cc(:px) !== nothing) == (6.2e-5 <= p < 0.01)
        end
    end
    base = O._contract_default_initial_rep(400, T)
    function planted(C1, k, i)
        out = Dict{Int,Any}()
        for (t, rep) in C1
            r = O._rounding_host(rep)
            a = coordinate_arrays(r)[i]
            q = eps(T(max(O._rounding_maxabs(base)[i], O._rounding_maxabs(rep)[i])))
            for j in eachindex(a)
                isfinite(a[j]) && (a[j] += (isodd(j) ? 1 : -1) * k * q)
            end
            out[t] = r
        end
        return out
    end
    # the CUDA arm's X reads a planted px below the threshold, at 1 mrad the momenta's bound holds it; X reads a planted z
    # below and above it in each precision (the face offset's bound held it in Float64 at both, in Float32 at 1 mrad)
    quad(p) = O._cross_backend_in_precision(QuadrupoleSpec(L=0.4, k1=0.8, nst=2, y_pitch=p), T)
    cases = Any[(1.0e-5, :px, 2, 256, true), (1.0e-5, :px, 2, 0, false), (1.0e-3, :px, 2, 256, false),
                (1.0e-5, :z, 5, 256, true), (1.0e-3, :z, 5, 256, true), (1.0e-3, :z, 5, 0, false)]
    for (p, c, i, k, caught) in cases
        r = Logging.with_logger(Logging.NullLogger()) do
            O._rounding_read("pitched $(p), $(c) planted $(k)", quad(p), T; turns=3, cuda_series=C1 -> planted(C1, k, i))
        end
        xread = any(v -> occursin("CUDA $(c) ", v) && occursin("from the 256-bit result", v), r.violations)
        @testset let T = T, pitch = p, coordinate = c, k = k, violations = r.violations
            @test xread == caught
        end
    end
    # unit D's finding: the offset-only bend (a pitch sine of 7.45e-9 in Float32, 0 in Float64)
    bend = O._cross_backend_in_precision(SBendSpec(L=1.0, angle=0.1, nst=4, x_offset=1.0e-4), T)
    sine = Float64(O._frame_pitch_sine(only(O._rounding_compiled_ops(bend))))
    rb = Logging.with_logger(() -> O._rounding_read("offset-only bend", bend, T; turns=3, arms=:cpu), Logging.NullLogger())
    @testset let T = T, sine = sine, violations = rb.violations
        @test T === Float32 ? 0 < sine < 2.0^-14 : sine == 0
        # in Float64 its axes are exactly the identity, a translation: the curved cause, guarded on the axes turning since
        # the faces' offset session (review lead RV4-5), declares nothing, and X reads it within (0.06 of C_A max(envX,
        # 1)); in Float32 the axes' residue keeps it declared
        @test (rb.declared === nothing) == (T === Float64)
        @test rb.declared === nothing || (!any(k -> startswith(k.regime, "a pitched frame"), O._declared_causes(rb.declared)) &&
                                          :py ∉ rb.declared.coordinates)
        @test isempty(rb.violations)
    end
    return nothing
end

# ---------------------------------------------------------------------------
# Unit U2's two 256-bit testsets, moved into the rounding files by unit U1b (one precision each): the widening
# through T and the no-route tripwire over the instance set.
# ---------------------------------------------------------------------------
# The widening through T (`_cross_backend_in_precision(element, BigFloat)`, the owner's question 11 of the rounding
# simplification batch): a T instance's parameters rounded through T, then widened exactly (`BigFloat(T(p))`), rule
# parameters, sources and table entries included, so the reference solves the arm's problem. Red on 3962dce: the
# Float32 instance's reference kept the Float64 literals (a drift's L 0.35 the literal, 1.7e-8 relative from
# Float32(0.35)), and the leaf check failed on the rows below (they had no route at all: the turn table, the draws,
# ParticleLinear6D's refusal; with unit M's seams, a WhiteNoise sigma and a particle-tune source stayed Float64
# leaves, M/m2_n2000.out, M/m3_particle_tunes.out).
function rounding_suite_widening(::Type{T}) where {T}
    O = Octopus
    setprecision(BigFloat, 256) do
        d = compile_runtime(O._cross_backend_in_precision(O._cross_backend_in_precision(DriftSpec(L=0.35), T), BigFloat))
        @test d.L isa BigFloat && d.L == BigFloat(T(0.35))
        s = QuadrupoleSpec(L=0.35, k1=1.2)
        if T === Float64
            # the Float64 conversion is the element itself, and a widened Float64 value is unchanged
            @test O._cross_backend_in_precision(s, Float64) === s
            @test O._widen_through(Float64, (0.1, [0.2, 0.3])) == (0.1, [0.2, 0.3])
        else
            # the Float32 conversion is unchanged; rules, tables and an Irrational rounded through T and widened;
            # integers kept
            @test getfield(O._cross_backend_in_precision(s, Float32), :params) == getfield(O._with_numeric_type(s, Float32), :params)
            @test getparam(O._cross_backend_in_precision(O._cross_backend_in_precision(s, Float32), BigFloat), :kn) ===
                  (0.0, Float64(Float32(1.2)))
            w = O._widen_through(Float32, WhiteNoise(5.0e-3; rng_id=9_121_101))
            @test w.source.sigma === 5.0e-3 && w.source.rng_id == UInt64(9_121_101)
            t = O._widen_through(Float32, TurnValue(Float32[0.1, -0.2]; name="u2"))
            @test vec(t.source.values) == BigFloat.(Float32[0.1, -0.2]) && t.source.name == "u2"
            @test O._widen_through(Float32, pi) === Float64(Float32(pi)) && O._widen_through(Float32, 7) === 7
        end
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
    rows = Dict(r.label => r.element for r in rounding_suite_instances(T))
    for label in ("rf modulated", "crab modulated", "linear6d particle tunes", "the backend-consistency script's composed line")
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
    rounding_suite_widened_spec(T)
    return nothing
end

# The tripwire on the widened SPEC (lead RV-6 of the batch's first review; unit F3 of its third session): the leaf
# check above sees a compiled reference's leaves BigFloat, so a value rounded nowhere and then widened passes it (a
# SpectralNoise table synthesised in Float64 for a Float32 arm, a knob literal: 64 of 64 entries and one strength off
# the arm's on 3 Float32 cases, F3/out/f3_widen_base.out). Here every float of the widened spec of every spec instance
# of the set, at any depth (a struct's fields included), is a value of T, but the fields a type declares read in
# Float64 by the arm's compile (`_widening_kept_fields`, src); every value the widening's recursion hands its fallback
# `x -> x` holds no float (a type with a float field and no method is red by name); and three cases outside the set,
# RV's, compile a reference whose tables are the arm's widened entry by entry and whose knob quadrupole is its literal
# twin's leaf by leaf. Red on df4f7f0 for each case (F3/out/f3_widen_red.out).
const _WIDENING_OPAQUE = Union{Module,Function,DataType,UnionAll,Symbol,AbstractString,Task,IO,Type}
function _widening_off_T!(acc, x, path, ::Type{T}, depth=0) where {T}
    depth > 24 && (push!(acc, "$(path): deeper than 24 levels, unread"); return acc)
    if x isa AbstractFloat
        (isfinite(x) && T(x) != x) && push!(acc, "$(path) = $(x) ($(typeof(x))) is not a $(T) value")
    elseif x isa Complex
        _widening_off_T!(acc, real(x), path * ".re", T, depth + 1); _widening_off_T!(acc, imag(x), path * ".im", T, depth + 1)
    elseif x isa ElementSpec
        foreach(((k, v),) -> _widening_off_T!(acc, v, "$(path).$(k)", T, depth + 1), getfield(x, :params))
    elseif x isa Union{Tuple,NamedTuple,AbstractArray}
        foreach(((i, v),) -> _widening_off_T!(acc, v, "$(path)[$(i)]", T, depth + 1), pairs(x))
    elseif x isa AbstractDict
        foreach(((k, v),) -> _widening_off_T!(acc, v, "$(path)[$(repr(k))]", T, depth + 1), x)
    elseif !(x isa _WIDENING_OPAQUE || x isa Number || x === nothing) && isstructtype(typeof(x))
        kept = Octopus._widening_kept_fields(x)
        for f in fieldnames(typeof(x))
            (f in kept || !isdefined(x, f)) && continue
            _widening_off_T!(acc, getfield(x, f), "$(path).$(f)", T, depth + 1)
        end
    end
    return acc
end
function _widening_has_float(x, depth=0)
    depth > 24 && return true
    x isa Union{AbstractFloat,Complex} && return true
    x isa ElementSpec && return any(v -> _widening_has_float(v, depth + 1), values(getfield(x, :params)))
    x isa Union{Tuple,NamedTuple,AbstractArray} && return any(v -> _widening_has_float(v, depth + 1), x)
    x isa AbstractDict && return any(v -> _widening_has_float(v, depth + 1), values(x))
    (x isa _WIDENING_OPAQUE || x isa Number || x === nothing || !isstructtype(typeof(x))) && return false
    return any(f -> isdefined(x, f) && _widening_has_float(getfield(x, f), depth + 1), fieldnames(typeof(x)))
end
function _widening_fallback_floats!(acc, ::Type{S}, x, path) where {S}
    if which(Octopus._widen_through, Tuple{Type{S},typeof(x)}) == which(Octopus._widen_through, Tuple{Type{S},Any})
        _widening_has_float(x) && push!(acc, "$(path): a $(typeof(x)) reaches the widening's fallback x -> x and holds a float")
    elseif x isa ElementSpec
        for (k, v) in getfield(x, :params)
            k === :numeric_type || _widening_fallback_floats!(acc, S, v, "$(path).$(k)")
        end
    elseif x isa Octopus.LineEntry
        _widening_fallback_floats!(acc, S, getfield(x, :spec), path * ".spec")
        foreach(((k, v),) -> _widening_fallback_floats!(acc, S, v, "$(path).overrides.$(k)"), getfield(x, :overrides))
    elseif x isa Union{Tuple,NamedTuple,AbstractArray} && !(x isa AbstractArray{<:AbstractFloat})
        foreach(((i, v),) -> _widening_fallback_floats!(acc, S, v, "$(path)[$(i)]"), pairs(x))
    end
    return acc
end
function _widening_tables(spec)
    task = TrackingTask((spec,))
    Octopus._runtime_entries(task)
    plan = Octopus._turn_plan(task)
    plan === nothing && return []
    Octopus._refresh_plan!(plan,nothing,1)
    return [plan.row.values[j] for (j,t) in zip(plan.row.offsets,plan.row.tables) if t !== nothing]
end
function _widening_float_leaves(x, acc=BigFloat[], depth=0)
    depth > 16 && return acc
    if x isa AbstractFloat
        push!(acc, BigFloat(x))
    elseif x isa Union{Tuple,NamedTuple,AbstractArray}
        foreach(v -> _widening_float_leaves(v, acc, depth + 1), x)
    elseif !(x isa _WIDENING_OPAQUE || x isa Number || x === nothing) && isstructtype(typeof(x))
        foreach(f -> isdefined(x, f) && _widening_float_leaves(getfield(x, f), acc, depth + 1), fieldnames(typeof(x)))
    end
    return acc
end
function rounding_suite_widened_spec(::Type{T}) where {T}
    O = Octopus
    widened(el) = O._with_exact_reference(T) do
        setprecision(BigFloat, 256) do
            O._cross_backend_exact_reference(el, T)
        end
    end
    # (1) every spec instance of the set
    nspec = 0
    for r in rounding_suite_instances(T)
        r.element isa O.AbstractTrackOp && continue
        nspec += 1
        off = _widening_off_T!(String[], widened(r.element), "ref", T)
        fallback = String[]
        for e in (r.element isa Tuple ? r.element : (r.element,))
            _widening_fallback_floats!(fallback, O._widening_source_type(e), e, "spec")
        end
        isempty(off) && isempty(fallback) && continue
        @testset let row = r.label, T = T
            @test isempty(off)
            @test isempty(fallback)
        end
    end
    println("  the widened spec in $(T): $(nspec) spec instances of the set walked, every float a $(T) value but the declared fields")
    @test nspec > 0
    # (2) RV's cases, built in T: SpectralNoise on a crab cavity's phase and strength and on an RF cavity's strength
    # (its table synthesised in T at the reference's compile, through the draw seam), a quadrupole whose k1 is a knob
    # expression (resolved and rounded through T)
    rule(sigma,spectrum,lane) = Logging.with_logger(Logging.NullLogger()) do
        SpectralNoise(sigma,(1.0e-3,0.3),spectrum;turns=64,rng_id=9120180,lane)
    end
    crab = ThinCrabCavitySpec{1}(394e6; strengthX=(2e-3*(1+rule(3e-2,:flat,2)),),
                                     phase=(0.1+rule(1e-3,:pink,1),))
    rf = ThinRFCavitySpec(197e6; strength=1e-4*(1+rule(3e-2,:flat,2)),gamma0=reference_gamma(51.1e6,0.511e6))
    quad = QuadrupoleSpec(L=0.3, k1=knob_expression("0.3 * 4"))
    literal = QuadrupoleSpec(L=0.3, k1=1.2)
    for (label, spec, ntables) in (("crab cavity, SpectralNoise on phase and strength", crab, 2),
                                   ("rf cavity, SpectralNoise on strength", rf, 1), ("quadrupole, k1 the knob expression 0.3 * 4", quad, 0))
        arm = O._cross_backend_in_precision(spec, T)
        off = _widening_off_T!(String[], widened(arm), "ref", T)
        fallback = _widening_fallback_floats!(String[], T, arm, "spec")
        ref_ops, ref_lit = O._with_exact_reference(T) do
            setprecision(BigFloat, 256) do
                (O._rounding_compiled_ops(O._cross_backend_exact_reference(arm, T)),
                 O._rounding_compiled_ops(O._cross_backend_exact_reference(O._cross_backend_in_precision(literal, T), T)))
            end
        end
        ref_tables = O._with_exact_reference(T) do
            _widening_tables(widened(arm))
        end
        arm_tables = _widening_tables(arm)
        differ = ref_tables .!= BigFloat.(arm_tables)
        @testset let case = label, T = T
            @test isempty(off)
            @test isempty(fallback)
            @test length(ref_tables) == length(arm_tables) == ntables
            @test all(t -> t isa BigFloat, ref_tables) && all(==(0), differ)
            spec === quad && @test _widening_float_leaves(only(ref_ops)) == _widening_float_leaves(only(ref_lit))
        end
        println("  $(label) [$(T)]: widened-spec floats off $(T): $(length(off)); tables $(length(ref_tables)), entries off the arm's: $(differ)")
    end
    return nothing
end

# The no-route tripwire, both ways (`_no_exact_route`; the note's section 3), over the instance set in T
# (`_rounding_instances`, a runtime row by its own builder): the reference built (`_cross_backend_exact_reference`)
# and tracked one turn (two for a task-managed kind, which measures by mutate and restore) on two particles inside
# the draw seam (`_with_exact_reference`). A build that fails with no declared reason is red by name, a declared
# reason whose build runs is red (stale), and every method declaring one is reached by an instance. Red on 3962dce:
# 36 instance-precisions had no route and no declaration (the strong beams, the drawing rows, the turn-table cavity,
# the runtime rows, the particle tunes; the note's section 3). The suite's judgement verifies the same references
# further (`_verify_exact_reference`, `rounding_suite_judge`).
function rounding_suite_routes(::Type{T}) where {T}
    O = Octopus
    policy = O._contract_policy(CPUThreadsBackend)
    # one turn (an accelerating line is single-pass); two for a task-managed kind (mutate and restore)
    turns(el) = el isa ElementSpec && O._requires_tracking_task(typeof(el)) ? 2 : 1
    function route(el, label)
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
    instances = rounding_suite_instances(T)
    declared_reached = Set{Any}()
    for inst in instances
        declared = O._no_exact_route(inst.element)
        failure = route(inst.element, inst.runtime_label)
        declared === nothing || push!(declared_reached, typeof(inst.element))
        @testset let instance = inst.label, T = T, failure = failure, declared = declared
            @test failure === nothing || declared !== nothing          # no route and no declared reason: red by name
            @test declared === nothing || failure !== nothing          # a stale declaration
        end
    end
    @test length(instances) >= length(O.ELEMENT_META_BY_KIND)
    # every declaring method (beyond the routed default and the tuple and line walks) is reached by an instance; a method
    # on a type outside Octopus (the suite's own test kind, `RoundingNoRouteKick`, the reader's no-route witness) is not
    # the set's to reach
    structural = (Any, Tuple, ElementSpec{:line})
    declaring = [m.sig.parameters[2] for m in methods(O._no_exact_route)
                 if !(m.sig.parameters[2] in structural) && parentmodule(Base.unwrap_unionall(m.sig.parameters[2])) === O]
    for S in declaring
        @testset let declaring_method = S
            @test any(t -> t <: S, declared_reached)
        end
    end
    # the witness: an element with no route and no declaration is what the first test reads as red (a runtime op
    # handed without its row's label is built by its row, not converted)
    op = compile_runtime(DriftSpec{T}(L=1.0))
    @test route(op, nothing) !== nothing && O._no_exact_route(op) === nothing
    return nothing
end

# The instance set by label (`_rounding_instances(T; labels)`, for a caller that runs a few named rows: the triage's
# quick mode, which built all 274 rows per precision for five): each named row exactly as the whole set builds it (its
# label, turns, arms, runtime label, aperture and its compiled line by value, the printed `_line_key`, a type printing by
# its name), in the set's order whatever the order named, the survival edge's bisection and case L among them; an
# unknown label and a bare label refused by name. Red on dd5ae9f (no such keyword: a MethodError).
# One instance in every build (the first review pass's lead RV-15, unit F4 of the third session): EVERY row built alone
# and a second whole build in this process, equal to the set the judge read row by row; the drawing rows' stream ids
# (`_ROUNDING_STREAM_IDS`) claimed by their own class alone, no automatic assignment before them. Red on df4f7f0 (the
# six drawing rows took their ids from the process's counter: 268 of 274 rows equal between two whole builds, five of
# them built alone differing from the whole set's).
function rounding_suite_labels(::Type{T}) where {T}
    O = Octopus
    function key(r)
        line = r.element isa Tuple ? r.element : (r.element,)
        return sprint(show, O._cuda_split_line_key(line); context=:limit => false)
    end
    same(a, b) = (a.label, a.turns, a.arms, a.runtime_label, a.aperture) == (b.label, b.turns, b.arms, b.runtime_label, b.aperture)
    set = rounding_suite_instances(T)
    keys_set = Dict(r.label => key(r) for r in set)
    picked = ["backlog: sbend angle 1.0e-9, L 0.5 (z through dphi / b0)", "added: case L, BBSCL ring at 32 cells (321 elements)",
              "rf bare, zero voltage, thin", "drift-kick body at order 2, just beyond the survival threshold at 3 turns",
              "class point: gaussian_strong_beam", "class point: drift"]
    build(labels) = Logging.with_logger(() -> O._rounding_instance_set(T; labels=labels).rows, Logging.NullLogger())
    sub = build(picked)
    whole = [r for r in set if r.label in picked]
    @test length(whole) == length(picked)
    @test [r.label for r in sub] == [r.label for r in whole]
    for (a, b) in zip(sub, whole)
        @testset let row = a.label, T = T, built = "named with five others"
            @test same(a, b)
            @test key(a) == keys_set[b.label]
        end
    end
    # every row alone, then a second whole build
    for b in set
        a = only(build([b.label]))
        @testset let row = b.label, T = T, built = "alone"
            @test same(a, b)
            @test key(a) == keys_set[b.label]
        end
    end
    again = build(nothing)
    @test [r.label for r in again] == [r.label for r in set]
    for (a, b) in zip(again, set)
        @testset let row = b.label, T = T, built = "a second whole build"
            @test same(a, b)
            @test key(a) == keys_set[b.label]
        end
    end
    # the drawing rows' ids: each a label of the set, distinct, claimed by its row's class alone with no automatic
    # assignment before the claim (unheld by construction: far above any counter this suite reaches)
    ids = O._ROUNDING_STREAM_IDS
    @test !isempty(ids) && issubset(keys(ids), Set(r.label for r in set)) && allunique(values(ids))
    for (label, id) in ids
        claim = get(O._RNG_ID_REGISTRY.explicit, id, nothing)
        class = startswith(label, "radiation") ? :lumped_radiation : :turn_rule
        @testset let row = label, id = id
            @test claim !== nothing && claim.auto === nothing && claim.classes == [class]
            @test occursin(repr(id), keys_set[label]) || occursin(string(id), keys_set[label])
        end
    end
    @test_throws "holds no row labelled \"no such row\"" O._rounding_instances(T; labels=["class point: drift", "no such row"])
    @test_throws "not one label" O._rounding_instances(T; labels="class point: drift")
    return nothing
end

# The instance set's turns pinned (the first review pass's lead RV-14, unit F4 of the third session): each row's turns
# are its stated value (`_ROUNDING_ROW_TURNS`, 3 for a row it does not list), the derived value (the survival check,
# `_rounding_survival_turns`) asserted equal at build time; a magnet surviving one pass less than its row's turns, or
# one more where the row stops below its stated turns, makes the build red by name (the row, its pinned and its derived
# turns). The survival check is scoped through `_ROUNDING_SURVIVAL`. Red on df4f7f0 (the turns derived and pinned
# nowhere: a shortened survival lowered the row's turns and the build stayed green).
# A moved pin is one red, not the file (the second review pass's lead RV-11): the suite's set reports it
# (`_rounding_instance_set`), this testset names it red by row, the row stays in the set at its pinned turns or the
# fewer it now survives and every other row is judged; `_rounding_instances` (the validation scripts') still refuses.
# Red on 04d71c19 (no reporting form: the refusal made every testset of the file error at its first read of the set).
function rounding_suite_turns(::Type{T}) where {T}
    O = Octopus
    built = rounding_suite_set(T)
    set = built.rows
    table = O._ROUNDING_ROW_TURNS
    moved = Dict(m.label => m for m in built.moved)
    for r in set
        derived = haskey(moved, r.label) ? moved[r.label].derived : r.turns
        @testset let row = r.label, T = T, pinned = get(table, r.label, 3), derived = derived
            @test !haskey(moved, r.label) && r.turns == get(table, r.label, 3) >= 1
        end
    end
    for stale in built.stale
        @testset let T = T, stale = stale
            @test false
        end
    end
    @test issubset(keys(table), Set(r.label for r in set)) && all(!=(3), values(table))
    build(label, survives) = Base.ScopedValues.with(O._ROUNDING_SURVIVAL => survives) do
        Logging.with_logger(() -> O._rounding_instances(T; labels=[label]), Logging.NullLogger())
    end
    cut(n) = (m, t) -> t >= n ? Inf : O._lattice_survives(m, t)      # every magnet dies at pass n
    long = "added: strong long magnet straight quadrupole o4 L2.5 k1 2.5 nst8"
    point = "class point: quadrupole"
    @test only(build(long, O._lattice_survives)).turns == table[long] == 2
    @test only(build(point, O._lattice_survives)).turns == 3
    @test_throws "\"$(long)\" pinned at 2 turns, derived 1" build(long, cut(2))     # one pass less
    @test_throws "\"$(point)\" pinned at 3 turns, derived 2" build(point, cut(3))
    @test_throws "\"$(long)\" pinned at 2 turns, derived 3" build(long, (m, t) -> 0.0)   # one pass more
    # a row stopped by its stated turns or by a single pass is pinned there whatever its magnets survive
    @test only(build("the backend-consistency script's composed line", (m, t) -> 0.0)).turns == 2
    @test only(build("accelerating cavity thick", (m, t) -> 0.0)).turns == 1
    # the suite's reporting form: the moved row named with both turns and kept at min(pinned, derived), a row that did
    # not move as built, nothing thrown; the refusing form throws on the same build
    report(labels, survives) = Base.ScopedValues.with(O._ROUNDING_SURVIVAL => survives) do
        Logging.with_logger(() -> O._rounding_instance_set(T; labels=labels), Logging.NullLogger())
    end
    two = [long, "accelerating cavity thick"]
    for (survives, derived) in ((cut(2), 1), ((m, t) -> 0.0, 3))
        got = report(two, survives)
        @testset let derived = derived
            @test [(m.label, m.pinned, m.derived) for m in got.moved] == [(long, 2, derived)]
            @test [r.label for r in got.rows] == [r.label for r in set if r.label in two]
            @test Dict(r.label => r.turns for r in got.rows) == Dict(long => min(2, derived), "accelerating cavity thick" => 1)
            @test isempty(got.stale)
            @test_throws "\"$(long)\" pinned at 2 turns, derived $(derived)" Base.ScopedValues.with(
                () -> Logging.with_logger(() -> O._rounding_instances(T; labels=two), Logging.NullLogger()),
                O._ROUNDING_SURVIVAL => survives)
        end
    end
    return nothing
end

# G (the rounding policy's generic rule) on a test's own CPU and CUDA runs of `line` (what a `TrackingTask` takes)
# from `input` over `turns`, the global RNG at `rng` before each arm: `Octopus._rounding_g`, the element contract's
# one implementation, envT measured on the same line, turns and RNG state from inputs moved one ulp, lazily
# (docs/design/rounding_simplification.md, section 1, item 2). `track_member(rep)`, when given, tracks a host rep on
# the CPU as the test's CPU arm did (default: a fresh CPU task, `turns` turns).
function rounding_g_on_runs(line, input, cpu_out, cuda_out; turns::Integer, rng=Octopus._cross_backend_point_rng(),
                            label="the line", track_member=nothing)
    O = Octopus
    ops = O._element_boundary_plan(O._physics_line(O._runtime_entries(TrackingTask(line))))
    member = track_member !== nothing ? track_member : rep -> begin
        set_global_rng!(seed=rng.seed, method=rng.method)
        execute!(TrackingTask(line; policy=CPUThreadsExecutionPolicy()), rep; turns=turns)
        rep
    end
    return O._rounding_g(ops, input, cpu_out, cuda_out, member; turns=turns, label=label)
end

# Count bisection probes separately from selecting the finished row's turns.
function rounding_suite_survival(::Type{T}) where {T}
    O = Octopus
    edge = only(filter(s -> occursin("just beyond the survival threshold", s), keys(O._ROUNDING_ROW_TURNS)))
    under(f, predicate) = Base.ScopedValues.with(f, O._ROUNDING_SURVIVAL => predicate)
    build() = only(O._rounding_instances(T; labels=[edge]))
    events = Tuple{T,Int,Float64}[]
    function probe(m, t)
        v = O._lattice_survives(m, t)
        push!(events, (m.kn[2], t, v))
        return v
    end
    row = under(build, probe)
    trace = copy(events)
    empty!(events)
    @test under(() -> O._rounding_survival_turns(row.element), probe) == row.turns == 2
    @test last(trace, length(events)) == events
    @test getindex.(events, 2) == [3, 2]
    @test first(events)[3] > O._LATTICE_SURVIVAL_THRESHOLD >= last(events)[3]
    search = first(trace, length(trace) - length(events))
    @test length(search) == 2 + 60
    @test first.(first(search, 2)) == T[-1, -4]
    @test all(e -> e[2] == 3, search)
    @test O.params(build().element)[:kn] == O.params(row.element)[:kn]
    @test_throws "survival_edge_k1: the bracket" under(build, (m, t) -> 0.0)

    # Compare actual survivor IDs. Wrapping F7 must give the direct placement,
    # and both a short drift and a second quadrupole still lose beam on pass two.
    args = (L=2.5, k1=2.5, nst=8, integrator_order=4)
    offset = (x_offset=0.45e-3, y_offset=0.45e-3)
    q = QuadrupoleSpec(; args...)
    P(s) = O._cross_backend_in_precision(s, T)
    cpu = O._contract_policy(CPUThreadsBackend)
    beam = O._contract_default_initial_rep(400, T)
    function kept(el)
        series = O._rounding_series(el, cpu, beam, 2)
        return [O._rounding_kept(series[t]) for t in 1:2]
    end
    direct = P(QuadrupoleSpec(; args..., offset...))
    expected = kept(direct)
    @test length(expected[1]) == 400 > length(expected[2]) > 0
    @test O._rounding_survival_turns(direct) == 1
    @test O._rounding_survival_turns(P(q)) == 2
    @test length(last(kept(P(q)))) == 400
    for members in ((q,), (q, MarkerSpec()), (q, DriftSpec(L=0.01)), (q, QuadrupoleSpec(L=0.01, k1=1.0)))
        el = P(BeamLine("placed", members...; offset...))
        op = only(O._rounding_compiled_ops(el))
        @test op isa O.MisalignedElement{<:O.CompositeLine}
        actual = kept(el)
        @test length(actual[1]) == 400 > length(actual[2]) > 0
        if length(members) == 1 || O.kind(last(members)) === :marker
            @test actual == expected
        end
        @test O._rounding_survival_turns(el) == 1
        @test O._declared_class(op, 1) !== nothing && O._declared_class(op, 2) === nothing
        @test isempty(O._rounding_declared_members([op], T; turns=2))
    end
    # A non-magnet cannot be folded into a magnet probe. In particular an
    # aperture's losses are judged separately, even inside a frame.
    mixed = P(BeamLine("mixed", q, ApertureSpec(x_limit=1e-9, y_limit=1e-9); offset...))
    @test O._rounding_survival_turns(mixed) == O._rounding_survival_turns(P(q))
    @test O._survival_magnet(only(O._rounding_compiled_ops(mixed))) === nothing

    # The two guards are independent. Opposite kicks cancel at the exit
    # despite an unsafe member, and two individually safe kicks can add up.
    for (k1, k2) in ((0.375, -0.375), (0.1875, 0.1875))
        a = MultipoleSpec(L=1.0, kn=(k1,), x_offset=0.0005)
        b = MultipoleSpec(L=1.0, kn=(k2,))
        line = P(BeamLine("kicks", a, b; y_offset=0.0005))
        op = only(O._rounding_compiled_ops(line))
        @test O._lattice_survives(first(op.inner.ops), 1) == k1
        @test O._lattice_survives(op, 1) == k1 + k2
        @test O._rounding_survival_turns(line) == 0
        # Only the outer translation can declare, and only for the cancelling pair.
        ds = O._rounding_declared_members([op], T; turns=1)
        @test first.(ds) == (k2 < 0 ? [op] : [])
    end

    # The old three-pass read had survivors on earlier turns. The empty final
    # sample must stay red without reporting a numerical verification failure.
    pitched = P(QuadrupoleSpec(L=3.0, k1=0.5, nst=8, x_pitch=0.01, y_pitch=0.01))
    readrow(el, t; kw...) = O._rounding_read("reference", el, T; turns=t, arms=:cpu, kw...)
    emptyrow = readrow(pitched, 3)
    @test emptyrow.judged_turns == [1, 2] && emptyrow.alive[3] == 0
    @test !emptyrow.verified && !O._rounding_verdict(emptyrow).green
    @test any(v -> occursin("no survivors at turn 3", v), emptyrow.violations)
    @test !any(v -> occursin("failed its verification", v), emptyrow.violations)
    @test occursin("nudge and 512-bit comparison NOT RUN", emptyrow.reference_check)
    @test readrow(pitched, 1).verified
    drift = P(DriftSpec(L=0.35))
    narrow = readrow(drift, 1; exact_build=() -> compile_runtime(DriftSpec(L=0.35)))
    @test !narrow.verified && !O._rounding_verdict(narrow).green
    @test any(v -> occursin("failed its verification: float leaves not BigFloat", v), narrow.violations)
    both = readrow(drift, 1; exact_build=() -> compile_runtime(ApertureSpec(x_limit=1e-9, y_limit=1e-9)))
    reasons = join(O._rounding_verdict(both).reasons)
    @test occursin("no survivors", reasons) && occursin("float leaves not BigFloat", reasons)

    # Change only the 512-bit rebuild, losing some or all sampled particles.
    # A loop skipping nonfinite pairs used to report zero gap for both.
    for limit in (1.0, 6e-5, 1e-9)
        rebuild() = compile_runtime(ApertureSpec{BigFloat}(
            x_limit=precision(BigFloat) == 256 ? 1.0 : limit, y_limit=1.0))
        r = readrow(P(ApertureSpec(x_limit=1.0, y_limit=1.0)), 1; exact_build=rebuild)
        @test r.verified == (limit == 1.0)
        @test O._rounding_verdict(r).green == r.verified
        @test any(v -> occursin("512-bit survivors", v), r.violations) == !r.verified
    end
end
