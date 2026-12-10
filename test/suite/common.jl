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
const _SUITE_FILES = ["core.jl", "analysis_twiss.jl", "lattice_machine.jl", "elements_tracking.jl", "beam_core.jl", "strong_strong.jl", "cuda.jl", "turn_modulation.jl", "contracts_metadata.jl", "artifact_observers.jl", "strong_beam_scales.jl", "machine_composition.jl", "madx_geometry.jl", "madx_expressions.jl", "ptc_elements.jl", "madx_translator.jl", "madx_reference.jl", "madx_ptc.jl", "large_lattice_execution.jl", "element_constructors.jl", "lattice_identity.jl", "emittance_interface.jl", "beam_reference.jl", "task_selection.jl", "reference_preparation.jl", "mpi.jl", "examples_validation.jl", "cuda_validation.jl"]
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
