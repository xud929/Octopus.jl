export PlaceholderPolicy, CPUThreadsExecutionPolicy,
       MultiProcessExecutionPolicy,
       AbstractGPUExecutionPolicy, CUDALaunchConfig, CUDAExecutionPolicy,
       AbstractLineSegments, MaxSegment, SegmentCuts, SubLines,
       GPUExecutionPolicy, backend_type, activate_policy!,
       ConfigurationOptionMeta, ConfigurationEntry, policy_option_schema,
       configuration_report, validate_configuration_metadata,
       ExecutionAudit, ExecutionAuditReceipt,
       with_execution_audit, execution_receipts

"""
    ConfigurationOptionMeta(option_type, default, meaning; ...)

Structured metadata for a public configuration option. `consumer` names the
runtime boundary that must apply the resolved value; `supported_backends` and
`dependencies` explain when the option can be active.
"""
struct ConfigurationOptionMeta
    option_type::Any
    default::Any
    meaning::String
    category::Symbol
    supported_backends::Tuple
    dependencies::Tuple{Vararg{Symbol}}
    consumer::Symbol
    # Does turning this on change the throughput of the very run it observes?
    # (2026-09-07, brought over from `DiagnosticsOptionMeta`, which has carried
    # it since the diagnostics schema was written.)
    #
    # TRUE means the cost is an artifact of OBSERVING: inserted synchronization,
    # logging inside a hot loop, instrumentation-only reductions. A user reading
    # a benchmark with such an option on is measuring their instrument.
    #
    # FALSE means the option selects WHAT WORK IS DONE -- a thread count, a
    # grid, an algorithm, a physics toggle. Those change timing too, but that is
    # the point rather than an observation artifact. The distinction is
    # "observing changed the measurement" against "you asked for different
    # work", and it is why the default is false: most configuration is the
    # second kind.
    #
    # AUDITED when the field landed (2026-09-07): all 44 `ConfigurationOptionMeta`
    # declarations in `src/` were classified against their runtime consumers, and
    # exactly ONE is true -- `tracking_task_option_schema().record_turn_times`,
    # which drains the device at every complete-turn boundary purely so the clock
    # read means something. The nine policy options select worker counts, rank
    # counts, devices and launch geometry; the twenty-one observer options are
    # arithmetic on the reported value. The tree's own calibration agrees: the
    # diagnostics twin `cache_stats` merely prints host-side counters already
    # being maintained and is declared false, while every true one perturbs the
    # EXECUTION PIPELINE -- CUDA syncs, per-N-turn allocator logging, NVTX
    # ranges. `artifact` was the one arguable case (synchronous HDF5 inside the
    # per-turn loop, priced at 2.3 ms/turn on a networked filesystem) and is
    # false: it is `category=:output`, and it buys a durable product the caller
    # asked for rather than a reading about the run.
    perturbs_timing::Bool
end

ConfigurationOptionMeta(option_type, default, meaning;
                        category=:execution,
                        supported_backends=(),
                        dependencies=(),
                        consumer=:unspecified,
                        perturbs_timing=false) =
    ConfigurationOptionMeta(option_type, default, String(meaning), Symbol(category),
                            Tuple(supported_backends), Tuple(Symbol.(dependencies)),
                            Symbol(consumer), _require_bool("ConfigurationOptionMeta", :perturbs_timing, perturbs_timing))

"""
    CONFIGURATION_STATUSES

Every status a [`ConfigurationEntry`](@ref) may carry.

  * `:resolved` -- the requested value is in force.
  * `:unresolved` -- still awaiting runtime information.
  * `:inherited` -- taken from an enclosing object rather than set here.
  * `:inactive_backend` -- meaningless on the backend in use.
  * `:inactive_dependency` -- meaningless given another option's value.

Pinned against the source in the suite (2026-08-05_b audit, U12-12).
"""
const CONFIGURATION_STATUSES = (:resolved, :unresolved, :inherited,
                                :inactive_backend, :inactive_dependency)

"""One requested/resolved configuration value and its effectiveness status."""
struct ConfigurationEntry
    name::Symbol
    requested::Any
    resolved::Any
    status::Symbol
    reason::String
    consumer::Symbol
end

"""A receipt emitted at an actual execution consumer boundary."""
struct ExecutionAuditReceipt
    consumer::Symbol
    backend::Any
    values::NamedTuple
end

"""
    ExecutionAudit()

Opt-in collection of configuration-effectiveness receipts. Normal execution
does not allocate receipts and does not synchronize merely for auditing.
"""
mutable struct ExecutionAudit
    receipts::Vector{ExecutionAuditReceipt}
    # `_record_execution!` is reached from inside worker tasks: the CPU PIC pair
    # loop runs batches of slice pairs concurrently and each pair's per-particle
    # maps call `_run_logical_workers` again, which records. Two tasks pushing
    # to one Vector is a corrupted vector, not a reordered one, so the push is
    # locked. Auditing is opt-in, so uninstrumented runs never take this lock --
    # `_record_execution!` returns on the `audit === nothing` check first.
    lock::ReentrantLock
end
ExecutionAudit(receipts::Vector{ExecutionAuditReceipt}) =
    ExecutionAudit(receipts, ReentrantLock())
ExecutionAudit() = ExecutionAudit(ExecutionAuditReceipt[])

const _ACTIVE_EXECUTION_AUDIT = Base.ScopedValues.ScopedValue{Any}(nothing)
const _ACTIVE_RESOLVED_POLICY = Base.ScopedValues.ScopedValue{Any}(nothing)

"""
True while `_run_logical_workers` is running its bodies on SPAWNED TASKS -- the
`@sync`/`Threads.@spawn` branch only, never the two inline branches.

Half of the `:funneled` tripwire, and the deterministic half. The other half
asks `Threads.threadid() != 1`, which is not the same question and whose answer
depends on how Julia was STARTED. Measured, Julia 1.12.4, 256 spawned tasks:

| invocation | interactive threads | driver id | spawned ids | on the driver's id |
|---|---|---|---|---|
| `--threads=4` | 1 | 1 | 2..5 | 0 |
| `--threads=auto` | 1 | 1 | 2.. | 0 |
| `JULIA_NUM_THREADS=4` | 1 | 1 | 2..5 | 0 |
| `--threads=4,0` | 0 | 1 | 1..4 | **104** |

With an interactive thread -- which every ordinary invocation gives, this
suite's `--threads=4` included -- the default pool excludes the driver's thread
and the thread test does catch every spawned worker. Without one the pool
CONTAINS it, and roughly forty per cent of workers read `threadid() == 1` and
are waved through. So the exposure is real but narrower than the 2026-09-06
neighbour audit stated: the audit said workers run on thread 1 "frequently",
which holds only for `--threads=N,0`, and that is why the gate never saw it.

A `ScopedValue` is inherited by spawned tasks and is unaffected by which OS
thread runs them, so this half answers the same under every invocation and on
every rank. That is the point: a tripwire must not depend on how the process
was launched.

NOT bound on the inline branches, and that is the whole subtlety: a body run
inline executes on the caller's own task, on the main thread, where a collective
is LEGAL at `:funneled`. The divided PIC collide depends on exactly that -- it
forces `pool_workers = 1` when divided so its per-pair collectives run one at a
time on the main thread (`pic_cpu.jl`, "ONE pair worker when divided"). A flag
meaning "lexically inside a worker body" would refuse that legitimate path; this
one means "on a task that is not the driver's", which is what the tripwire is
actually about (2026-09-06 neighbour audit, and the blast-radius sweep that
caught the first draft refusing the `:node` collide).
"""
const _ON_SPAWNED_WORKER = Base.ScopedValues.ScopedValue{Bool}(false)

"""
    execution_receipts(audit) -> Vector

The receipts recorded inside a `with_execution_audit` block: one entry per
consumer-boundary `_record_execution!`, which is how the effectiveness
contracts prove a configuration value was READ rather than merely stored.
"""
function execution_receipts(audit::ExecutionAudit)
    lock(audit.lock)
    try
        return copy(audit.receipts)
    finally
        unlock(audit.lock)
    end
end

"""Run `f()` while recording actual configuration consumers into `audit`."""
function with_execution_audit(f::F, audit::ExecutionAudit=ExecutionAudit()) where {F}
    Base.ScopedValues.with(_ACTIVE_EXECUTION_AUDIT => audit) do
        f()
    end
    return audit
end

function _record_execution!(consumer::Symbol, backend, values::NamedTuple)
    audit = _ACTIVE_EXECUTION_AUDIT[]
    audit === nothing && return nothing
    receipt = ExecutionAuditReceipt(consumer, backend, values)
    lock(audit.lock)
    try
        push!(audit.receipts, receipt)
    finally
        unlock(audit.lock)
    end
    return nothing
end

function _with_resolved_policy(f::F, policy) where {F}
    return Base.ScopedValues.with(_ACTIVE_RESOLVED_POLICY => policy) do
        f()
    end
end

"""
    PlaceholderPolicy()

Placeholder execution policy used for examples and metadata until a real
execution choice is required. It intentionally does not imply slicing,
accuracy, MPI, or backend behavior.
"""
struct PlaceholderPolicy <: AbstractExecutionPolicy end

# The window and all of its beam plans are needed to resolve the row count.
# Keep the request intact through policy resolution and activation.
const _TURN_VALUE_BUFFER_BUDGET = 64 * 1024^2
const _TURN_VALUE_BUFFER_MEANING =
    "`turn_value_buffer=0` (default) evaluates each row at the start of its turn. " *
    "A positive integer K prepares up to K rows at a time in turn order, within the " *
    "current execution window. `:auto` sizes the chunk for a " *
    "$(div(_TURN_VALUE_BUFFER_BUDGET, 1024^2)) MiB host budget per process shared across " *
    "concurrent windows and both beam plans. If another window leaves less than one " *
    "row free, `:auto` uses zero lookahead. A lone window can buffer one oversized row. " *
    "MPI ranks use the smallest available automatic capacity. " *
    "Validation still runs before tracking each turn. The option is inactive without " *
    "a turn-value plan. The `:turn_values` receipt records the request, resolved " *
    "row count, bytes and actual fills."

_validated_turn_value_buffer(k) =
    k === :auto ? :auto : _turn_index(k, "turn_value_buffer (unless :auto)")

"""
    CPUThreadsExecutionPolicy(; threads=:auto, turn_value_buffer=0)

Run with a fixed number of Octopus logical workers in Julia's default thread
pool. `:auto` resolves to `Threads.nthreads(:default)`. An integer must be in
`1:Threads.nthreads(:default)`; values are rejected rather than clamped.

Logical workers are work partitions/tasks. Julia's scheduler decides which OS
threads execute them, so this policy does not promise thread pinning.

$(_TURN_VALUE_BUFFER_MEANING)
"""
struct CPUThreadsExecutionPolicy <: AbstractExecutionPolicy
    threads::Union{Int,Symbol}
    turn_value_buffer::Union{Int,Symbol}
    function CPUThreadsExecutionPolicy(threads::Union{Integer,Symbol}, turn_value_buffer=0)
        buffer = _validated_turn_value_buffer(turn_value_buffer)
        if threads isa Symbol
            threads === :auto || throw(ArgumentError(
                "CPU threads must be :auto or an integer; got $(repr(threads))."))
            return new(:auto, buffer)
        end
        n = Int(threads)
        max_threads = Threads.nthreads(:default)
        1 <= n <= max_threads || throw(ArgumentError(
            "CPU threads must be in 1:$(max_threads); got $(n)."))
        return new(n, buffer)
    end
end
CPUThreadsExecutionPolicy(; threads=:auto, turn_value_buffer=0) =
    CPUThreadsExecutionPolicy(threads, turn_value_buffer)

"""
What a `MultiProcessExecutionPolicy` asked for, before any communicator has
been consulted. Resolution is PURE: it may not initialise MPI, because
`configuration_report` resolves a policy just to describe it, and the
strong-strong task resolves once per beam.
"""
struct MultiProcessRequest
    ranks::Union{Int,Symbol}
    shard::Symbol
end
MultiProcessRequest(ranks::Union{Int,Symbol}) = MultiProcessRequest(ranks, :chunk_aligned)

"""
What the run actually got: the communicator (`nothing` in the serial
passthrough), the rank count and this process's rank READ FROM IT at
activation, the request they are checked against, and which branch produced
them. Built by `_activate_resolved_policy!`, never by resolution -- the rank
count a receipt reports must be the communicator's, not the policy's field
(the "a configuration you set is not a configuration the code read"
invariant).
"""
struct MultiProcessContext
    comm::Any
    nranks::Int
    rank::Int
    ranks::Union{Int,Symbol}
    resolved_by::Symbol
    shard::Symbol            # the rule requested: :chunk_aligned or :balanced
    chunk_aligned::Bool      # the rule IN FORCE: whole-chunk shards (always under
                             # :chunk_aligned; under :balanced when the rank count
                             # divides the chunks), else balanced contiguous ranges
end
MultiProcessContext(comm, nranks::Int, rank::Int, ranks::Union{Int,Symbol}, resolved_by::Symbol) =
    MultiProcessContext(comm, nranks, rank, ranks, resolved_by, :chunk_aligned, true)

"""
    MultiProcessExecutionPolicy(; threads=:auto, ranks=:auto, shard=:chunk_aligned,
                                  turn_value_buffer=0)

Run one Octopus process per MPI rank, each with its own CPU logical workers.
Each rank runs the requested CPU thread and turn-value buffer settings.
At one rank the partitions, folds and results match the CPU policy bit for bit.

$(_TURN_VALUE_BUFFER_MEANING)

`ranks` is `:auto` (accept whatever the launcher started) or an integer the
run must match exactly; a communicator of another size is rejected rather
than silently accepted. Without `MPI` loaded the process is its own
communicator of one, so `ranks = 1` is accepted and any larger integer is
not: the collective seam runs its serial passthrough and `nranks` is 1.

A `TrackingTask` and a `StrongStrongTask` run divided across the ranks on
EVERY solver in the roster -- soft-Gaussian, PIC, Gaussian-PIC and spectral
(multi-process steps 3a-3c and 4a-4h; the design and the per-step records
are in `docs/design/multi_process_policy.md`). What still refuses at more
than one rank, naming what is missing: task and line ACTIONS and observers
on a `PredicateSchedule` (callbacks Octopus cannot reason about), and
`:equal_count` slicing (a global sort). CPU storage only.

`shard` is how the beam is cut into rank shards. `:chunk_aligned` (the
default) gives every rank a contiguous run of whole reduction chunks, which
makes every cross-rank fold the single-process sum bit for bit and REQUIRES a
rank count that divides the `_REDUCTION_CHUNKS` (64) chunks -- any other count
is refused by name. `:balanced` accepts any rank count: where the count divides
the chunks it is the aligned rule, bit for bit; where it does not, every rank
gets an equal contiguous particle range, keeps all 64 chunks for its own
reductions (so a rank's result is still independent of its thread count), and
the cross-rank folds sum the ranks' partials in rank order -- repeatable at a
fixed rank count, and within the CPU/CUDA parity tolerance of a single process
rather than bitwise. The receipt `:multi_process_communicator` records the
rule requested (`shard`) and the one in force (`chunk_aligned`).
"""
struct MultiProcessExecutionPolicy <: AbstractExecutionPolicy
    threads::Union{Int,Symbol}
    ranks::Union{Int,Symbol}
    shard::Symbol
    turn_value_buffer::Union{Int,Symbol}
    function MultiProcessExecutionPolicy(threads::Union{Integer,Symbol},
                                         ranks::Union{Integer,Symbol},
                                         shard::Symbol=:chunk_aligned,
                                         turn_value_buffer=0)
        cpu = CPUThreadsExecutionPolicy(threads, turn_value_buffer)
        shard in _MULTI_PROCESS_SHARD_RULES || throw(ArgumentError(
            "shard must be one of $(_MULTI_PROCESS_SHARD_RULES); got $(repr(shard))."))
        if ranks isa Symbol
            ranks === :auto || throw(ArgumentError(
                "ranks must be :auto or a positive integer; got $(repr(ranks))."))
            return new(cpu.threads, :auto, shard, cpu.turn_value_buffer)
        end
        n = Int(ranks)
        n >= 1 || throw(ArgumentError("ranks must be a positive integer; got $(n)."))
        return new(cpu.threads, n, shard, cpu.turn_value_buffer)
    end
end
MultiProcessExecutionPolicy(; threads=:auto, ranks=:auto, shard::Symbol=:chunk_aligned,
                            turn_value_buffer=0) =
    MultiProcessExecutionPolicy(threads, ranks, shard, turn_value_buffer)

"The shard rules `MultiProcessExecutionPolicy(; shard)` accepts."
const _MULTI_PROCESS_SHARD_RULES = (:chunk_aligned, :balanced)

"""The CPU policy a `MultiProcessExecutionPolicy` runs inside each rank."""
_composed_cpu_policy(policy::MultiProcessExecutionPolicy) =
    CPUThreadsExecutionPolicy(policy.threads, policy.turn_value_buffer)

"""
Root of GPU execution policies (`CUDAExecutionPolicy`; the legacy
`GPUExecutionPolicy` beside it was removed in the API cleanup, owner decision
6, 2026-12-05), so GPU-generic code can dispatch on the family without naming
a vendor. (Docstring added by the 2026-08-05 audit; this and
`ElementParameterEffectivenessContract` were the two public registry
objects without one since part 1 of the prior audit.)
"""
abstract type AbstractGPUExecutionPolicy <: AbstractExecutionPolicy end

"""
    AbstractLineSegments

The root of the explicit forms of `CUDALaunchConfig(; segments = ...)`:
[`MaxSegment`](@ref), [`SegmentCuts`](@ref) and [`SubLines`](@ref). The fourth
form, the default, is the symbol `:auto`: one kernel when the line's compiled
tuple fits the device's kernel-parameter limit (today's route, bit for bit),
otherwise the fewest fitting segments. A fused CUDA line is ONE kernel whose
argument is the whole compiled line, and CUDA.jl refuses a launch whose
arguments exceed the device's parameter limit (32764 B on sm_70+ with PTX 8.1+);
a segment is a contiguous run of the line's compiled operations launched as the
same kernel on that run, every turn, in line order, on one stream, under the
turn's context. The design, its measurements and the split's rounding class are
`docs/design/gpu_line_segments.md`; a CPU policy has no segments.
"""
abstract type AbstractLineSegments end

"""
    MaxSegment(; elements = n)
    MaxSegment(; bytes = b)

A `segments` form of `CUDALaunchConfig`: segments of at most `n` compiled
operations, or of at most `b` bytes of element payload (the `aligned_sizeof`
of the segment's converted tuple, the share of the kernel's arguments the line
contributes), filled greedily in line order. The device's own limit applies as
well; both are upper bounds, and the `:cuda_fused_launch` receipt records the
cuts and each segment's bytes. Exactly one keyword, a positive integer, is
accepted, refused by name otherwise. A size rule: it applies at the launch, so
the bare `track!` and every task route take it.
"""
struct MaxSegment <: AbstractLineSegments
    elements::Union{Nothing,Int}
    bytes::Union{Nothing,Int}
    function MaxSegment(elements::Union{Nothing,Integer}, bytes::Union{Nothing,Integer})
        (elements === nothing) == (bytes === nothing) && throw(ArgumentError(
            "`MaxSegment` takes exactly one of `elements = n` or `bytes = b`; got " *
            (elements === nothing ? "neither" : "both") *
            ": give one, e.g. `MaxSegment(elements = 200)` or `MaxSegment(bytes = 16384)`"))
        for (name, v) in ((:elements, elements), (:bytes, bytes))
            v === nothing && continue
            (v isa Bool || v < 1) && throw(ArgumentError(
                "`MaxSegment($(name) = $(repr(v)))`: $(name) must be a positive integer, e.g. " *
                "`MaxSegment($(name) = $(name === :elements ? 200 : 16384))`"))
        end
        return new(elements === nothing ? nothing : Int(elements), bytes === nothing ? nothing : Int(bytes))
    end
end
MaxSegment(; elements=nothing, bytes=nothing) = _max_segment(elements, bytes)
_max_segment(elements::Union{Nothing,Integer}, bytes::Union{Nothing,Integer}) = MaxSegment(elements, bytes)
_max_segment(elements, bytes) = throw(ArgumentError(
    "`MaxSegment(elements = $(repr(elements)), bytes = $(repr(bytes)))`: each keyword is a positive " *
    "integer or absent; give one, e.g. `MaxSegment(elements = 200)`"))

"""
    SegmentCuts(cuts...)

A `segments` form of `CUDALaunchConfig`: exact cuts of a `TrackingTask`'s
compiled line. A cut is an `Integer`, the 1-based position on the compiled
line of the operation that STARTS a new segment (2 or more: position 1 starts
the line), or a `String` in the placement selector grammar
(`find_placements`, `line_tree`), cutting before each maximal run of
consecutive operations the selector matches (a sub-line occurrence is such a
run). Resolved once per compile against the task's placements: a position
outside the line, a selector matching nothing, a cut inside a kept-whole line
(one operation) and a piece that does not fit the device's limit are each
refused by name before any turn, the last with the cuts that would make it fit.
A bare `track!` and a `StrongStrongTask` refuse it by name (no placements to
resolve against); they take `:auto` or `MaxSegment`.
"""
struct SegmentCuts <: AbstractLineSegments
    cuts::Tuple{Vararg{Union{Int,String}}}
    function SegmentCuts(cuts::Tuple)
        isempty(cuts) && throw(ArgumentError(
            "`SegmentCuts()` names no cut: give positions or placement selectors, e.g. " *
            "`SegmentCuts(41)` or `SegmentCuts(\"RING/CELL[5]\")`"))
        out = Union{Int,String}[]
        for c in cuts
            if c isa Integer && !(c isa Bool)
                c >= 2 || throw(ArgumentError(
                    "`SegmentCuts($(c))`: position $(c) " * (c == 1 ? "starts the line and cuts nothing" :
                    "is not a position on a line") * "; give the position of an operation that starts " *
                    "a later segment, e.g. `SegmentCuts(41)`"))
                push!(out, Int(c))
            elseif c isa AbstractString
                isempty(strip(c)) && throw(ArgumentError(
                    "`SegmentCuts(\"\")`: an empty selector names no placement; give a path, e.g. " *
                    "`SegmentCuts(\"RING/CELL[5]\")`"))
                _parse_selector(c)   # a malformed selector is refused here, by its parser's message
                push!(out, String(c))
            else
                throw(ArgumentError(
                    "`SegmentCuts($(repr(c)))`: a cut is a position (an integer of at least 2) or a " *
                    "placement selector (a string), e.g. `SegmentCuts(41, \"RING/CELL[5]\")`"))
            end
        end
        allunique(out) || throw(ArgumentError(
            "`SegmentCuts$(Tuple(out))` repeats a cut; give each once"))
        return new(Tuple(out))
    end
end
SegmentCuts(cuts...) = SegmentCuts(cuts)

"""
    SubLines(; level = 1, per_segment = 1)

A `segments` form of `CUDALaunchConfig`: cut a `TrackingTask`'s compiled line at
its sub-lines of depth `level` (read from the placement paths, which survive a
line's dissolution: `RING/CELL[3]/QF[1]` lies in the level-1 sub-line
`RING/CELL[3]`), `per_segment` consecutive sub-lines per segment; operations
placed between sub-lines form one group per maximal run. Equal sub-lines compile
to equal segment types, so a ring of identical cells compiles ONE kernel for
all of them. A segment that does not fit the device's limit is cut back to
single groups, a group that still does not fit is cut at its own sub-lines
(`level + 1`), recursively, and at its leaves by size; ONE warning per run names
the first piece cut that way, and the receipt carries every cut. A level the
line does not have is refused by name with the deepest level it has. A bare
`track!` and a `StrongStrongTask` refuse it by name.
"""
struct SubLines <: AbstractLineSegments
    level::Int
    per_segment::Int
    function SubLines(level::Integer, per_segment::Integer)
        for (name, v) in ((:level, level), (:per_segment, per_segment))
            (v isa Bool || v < 1) && throw(ArgumentError(
                "`SubLines($(name) = $(repr(v)))`: $(name) must be a positive integer, e.g. " *
                "`SubLines(level = 1, per_segment = 1)`"))
        end
        return new(Int(level), Int(per_segment))
    end
end
SubLines(; level=1, per_segment=1) = _sub_lines(level, per_segment)
_sub_lines(level::Integer, per_segment::Integer) = SubLines(level, per_segment)
_sub_lines(level, per_segment) = throw(ArgumentError(
    "`SubLines(level = $(repr(level)), per_segment = $(repr(per_segment)))`: both are positive integers, " *
    "e.g. `SubLines(level = 1, per_segment = 1)`"))

# Printed as written, so a refusal, a receipt and a report name the form in its own spelling.
Base.show(io::IO, s::MaxSegment) = print(io, "MaxSegment(",
    s.elements === nothing ? "bytes = $(s.bytes)" : "elements = $(s.elements)", ")")
Base.show(io::IO, s::SegmentCuts) = print(io, "SegmentCuts(", join(map(repr, s.cuts), ", "), ")")
Base.show(io::IO, s::SubLines) = print(io, "SubLines(level = ", s.level, ", per_segment = ", s.per_segment, ")")

_segments_form(x::AbstractLineSegments) = x
function _segments_form(x)
    x === :auto && return :auto
    throw(ArgumentError(
        "`segments = $(repr(x))`: `segments` is `:auto`, `MaxSegment(...)`, `SegmentCuts(...)` or " *
        "`SubLines(...)` (docs/design/gpu_line_segments.md); the default is `:auto`"))
end
# The two forms resolved against a task's placements (`SegmentCuts`, `SubLines`) and the two the
# launch applies to any tuple (`:auto`, `MaxSegment`).
_explicit_segments(x) = x isa Union{SegmentCuts,SubLines}

"""
    CUDALaunchConfig(; threads=256, blocks=:auto, segments=:auto)

Launch geometry for fused CUDA tracking. `blocks=:auto` uses occupancy and
particle coverage; a positive integer preserves an explicit tuning choice.
`threads` is checked against the device's ceiling when the policy resolves and,
before each fused launch, against the compiled kernel's own maximum (a line's
register use can leave fewer threads per block than the device allows): a
count above it is refused by name with that maximum, never reduced.
`segments` says how a line is cut into fused kernels: `:auto` (one kernel when
the line fits the device's kernel-parameter limit, today's route bit for bit,
otherwise the fewest fitting segments), `MaxSegment(...)`, `SegmentCuts(...)`
or `SubLines(...)` ([`AbstractLineSegments`](@ref);
`docs/design/gpu_line_segments.md`).
"""
struct CUDALaunchConfig
    threads::Int
    blocks::Union{Int,Symbol}
    segments::Union{Symbol,AbstractLineSegments}
    function CUDALaunchConfig(threads::Integer, blocks::Union{Integer,Symbol}, segments=:auto)
        nt = Int(threads)
        nt > 0 || throw(ArgumentError("CUDA threads must be positive; got $(nt)."))
        seg = _segments_form(segments)
        if blocks isa Symbol
            blocks === :auto || throw(ArgumentError(
                "CUDA blocks must be :auto or a positive integer; got $(repr(blocks))."))
            return new(nt, :auto, seg)
        end
        nb = Int(blocks)
        nb > 0 || throw(ArgumentError("CUDA blocks must be positive; got $(nb)."))
        return new(nt, nb, seg)
    end
end
CUDALaunchConfig(; threads::Integer=256, blocks=:auto, segments=:auto) =
    CUDALaunchConfig(threads, blocks, segments)

"""
    CUDAExecutionPolicy(; device=nothing, launch=CUDALaunchConfig(), turn_value_buffer=0)

Execution policy for CUDA storage. `device=nothing` resolves from particle
storage when tracking and keeps the current CUDA device only while allocating a
new `Beam`. CUDA-specific launch choices live in `CUDALaunchConfig`.

$(_TURN_VALUE_BUFFER_MEANING)
"""
struct CUDAExecutionPolicy <: AbstractGPUExecutionPolicy
    device::Union{Nothing,Int}
    launch::CUDALaunchConfig
    turn_value_buffer::Union{Int,Symbol}
    function CUDAExecutionPolicy(device, launch::CUDALaunchConfig, turn_value_buffer=0)
        dev = device === nothing ? nothing : Int(device)
        dev === nothing || dev >= 0 || throw(ArgumentError(
            "CUDA device must be a nonnegative index or nothing; got $(repr(device))."))
        return new(dev, launch, _validated_turn_value_buffer(turn_value_buffer))
    end
end
CUDAExecutionPolicy(; device=nothing, launch::CUDALaunchConfig=CUDALaunchConfig(),
                     turn_value_buffer=0) =
    CUDAExecutionPolicy(device, launch, turn_value_buffer)

"""
    GPUExecutionPolicy(...)

Removed in the API cleanup (owner decision 6, 2026-12-05). The historical
CUDA-only `GPU` policy was a deprecated compatibility type; every call is
refused by name with the replacement written out,
`CUDAExecutionPolicy(device = ..., launch = CUDALaunchConfig(threads = ..., blocks = ...))`,
carrying the `threads`, `blocks` and `device` the call gave (256, 256 and
`nothing` were its defaults). Nothing is built and nothing warns.

The name stays an exported function, not a type, so that a script written
against the old policy meets this refusal rather than an `UndefVarError` that
names no replacement; it is not an execution policy and no policy walk,
schema or report lists it.
"""
function GPUExecutionPolicy(args...; kwargs...)
    threads = length(args) >= 1 ? args[1] : get(kwargs, :threads, 256)
    blocks = length(args) >= 2 ? args[2] : get(kwargs, :blocks, 256)
    device = length(args) >= 3 ? args[3] : get(kwargs, :device, nothing)
    throw(ArgumentError(
        "`GPUExecutionPolicy(...)` was $(_REMOVED_IN_API_CLEANUP): " *
        "use `CUDAExecutionPolicy(device = $(repr(device)), launch = CUDALaunchConfig(threads = " *
        "$(repr(threads)), blocks = $(repr(blocks))))`"))
end

abstract type AbstractResolvedExecutionPolicy end

"""
A resolved CPU execution policy: the logical-worker count, plus the
multi-process state when the run was launched through a
`MultiProcessExecutionPolicy`.

The multi-process state is a SLOT on the CPU policy rather than a wrapper
type around it, deliberately. Eight methods and `_cpu_worker_count()`
dispatch on this concrete type, and the public `track!`, `Beam`, task and
`configuration_report` paths all pass a resolved policy positionally; a
wrapper would have to be unwrapped at each of them, and one missed site is a
`MethodError` for the public entry (or, worse, a silently different code
path). With a slot, a one-rank run IS today's run, by construction rather
than by argument. `nothing` is the ordinary single-process case; a
`MultiProcessRequest` is what resolution produces; a `MultiProcessContext` is
what activation puts back.
"""
struct ResolvedCPUExecutionPolicy <: AbstractResolvedExecutionPolicy
    threads::Int
    multi_process::Union{Nothing,MultiProcessRequest,MultiProcessContext}
    turn_value_buffer::Union{Int,Symbol}
end
ResolvedCPUExecutionPolicy(threads::Integer, multi_process=nothing) =
    ResolvedCPUExecutionPolicy(Int(threads), multi_process, 0)
struct ResolvedCUDAExecutionPolicy <: AbstractResolvedExecutionPolicy
    device::Int
    threads::Int
    blocks::Union{Int,Symbol}
    # `CUDALaunchConfig.segments` (docs/design/gpu_line_segments.md): `:auto` or a size rule reaches
    # the launch; a task replaces an explicit form (`SegmentCuts`, `SubLines`) by `:auto` once its plan
    # has applied the cuts, and a bare `track!` refuses one at the launch, by name.
    segments::Union{Symbol,AbstractLineSegments}
    turn_value_buffer::Union{Int,Symbol}
end
ResolvedCUDAExecutionPolicy(device::Integer, threads::Integer, blocks, segments=:auto) =
    ResolvedCUDAExecutionPolicy(device, threads, blocks, segments, 0)
# The same resolved policy with another `segments` form (the task's launch policy, D5).
_with_segments(p::ResolvedCUDAExecutionPolicy, segments) =
    ResolvedCUDAExecutionPolicy(p.device, p.threads, p.blocks, segments, p.turn_value_buffer)
_with_segments(p, segments) = p

_turn_value_buffer(policy) = 0
_turn_value_buffer(policy::Union{CPUThreadsExecutionPolicy,MultiProcessExecutionPolicy,CUDAExecutionPolicy,
                                 ResolvedCPUExecutionPolicy,ResolvedCUDAExecutionPolicy}) = policy.turn_value_buffer

"""
    backend_type(policy) -> Type{<:AbstractExecutionBackend}

The backend TAG a policy executes on — the bridge from the HOW (policy) to
the WHERE (backend dispatch).
"""
backend_type(::CPUThreadsExecutionPolicy) = CPUThreadsBackend
backend_type(::MultiProcessExecutionPolicy) = CPUThreadsBackend
# ONE method on the family, not one per vendor policy. `AbstractGPUExecutionPolicy`
# was a taxonomy node whose docstring said it exists "so GPU-generic code can
# dispatch on the family without naming a vendor", and no method in the
# repository dispatched on it -- a published abstraction documenting a
# capability the code did not have (2026-08-05_b audit, U12-15). This is that
# capability, and it is not invented for the occasion: `CUDAExecutionPolicy` and
# the deprecated `GPUExecutionPolicy` (removed in the API cleanup, owner decision
# 6, 2026-12-05) had identical bodies here. A second vendor policy would inherit it.
backend_type(::AbstractGPUExecutionPolicy) = CUDABackend
backend_type(::ResolvedCPUExecutionPolicy) = CPUThreadsBackend
backend_type(::ResolvedCUDAExecutionPolicy) = CUDABackend
backend_type(::PlaceholderPolicy) = error(
    "PlaceholderPolicy has no execution backend. Use CPUThreadsExecutionPolicy or CUDAExecutionPolicy to execute a task.")

_resolved_cpu_threads(policy::CPUThreadsExecutionPolicy) =
    policy.threads === :auto ? Threads.nthreads(:default) : policy.threads

function _cpu_worker_count()
    policy = _ACTIVE_RESOLVED_POLICY[]
    return policy isa ResolvedCPUExecutionPolicy ? policy.threads : Threads.nthreads(:default)
end

"""
Tag the MPI extension dispatches on.

Core defines the fallback on `::Any`, the extension the method on this exact
type, so the extension ADDS a method instead of overwriting one -- an
extension that redefines a method its parent already defined for the same
signature fails to precompile.
"""
struct MPIBackendTag end

"""
The communicator the MPI extension offers, or `nothing` when it is not
loaded. `OctopusMPIExt` defines the `::MPIBackendTag` method; this fallback
is what a process without `MPI` sees.
"""
_mp_open_communicator(::Any) = nothing
_mp_finalized(::Nothing) = false

"""Size of and this process's rank in a communicator; the extension owns both."""
_mp_communicator_size(comm) = error("no method to size $(typeof(comm)); OctopusMPIExt supplies it")
_mp_communicator_rank(comm) = error("no method to rank $(typeof(comm)); OctopusMPIExt supplies it")

"""
The rank count the LAUNCHER announces, or `nothing` when no launcher
variable is set.

`mpiexec -n 4 julia ...` with `MPI` never loaded would otherwise give four
processes that each believe they are a communicator of one, run the whole job,
and write the same output file over each other -- silently, four times. Every
launcher exports its size; a disagreement with the communicator Octopus
actually has is a defect, so it throws.

The GLOBAL counts are consulted first (`PMI_SIZE`: MPICH's Hydra and Intel
MPI; `OMPI_COMM_WORLD_SIZE`: Open MPI; `PMIX_SIZE`: PMIx launchers;
`MV2_COMM_WORLD_SIZE`: MVAPICH2; `SLURM_NTASKS`: `srun`). `MPI_LOCALNRANKS` is
consulted LAST, only when none of those is set: it is the number of ranks on
THIS NODE (Hydra and MVAPICH2 export it beside `MPI_LOCALRANKID`), so it can
only under-report -- a one-rank-per-node job reads as 1 -- and it used to sit
third in this list, ahead of three global counts, which left both consumers of
this count silent for exactly that layout under a launcher without `PMI_SIZE`
(2026-10-18 comprehensive audit, F-173).
"""
function _launcher_rank_count()
    for name in ("PMI_SIZE", "OMPI_COMM_WORLD_SIZE", "PMIX_SIZE",
                 "MV2_COMM_WORLD_SIZE", "SLURM_NTASKS", "MPI_LOCALNRANKS")
        value = get(ENV, name, nothing)
        value === nothing && continue
        parsed = tryparse(Int, value)
        parsed === nothing && continue
        return (name, parsed)
    end
    return nothing
end

"""
The multi-process state of the policy in force, or `nothing` outside a
multi-process run. After activation this is a [`MultiProcessContext`](@ref).
"""
function _multi_process_state()
    policy = _ACTIVE_RESOLVED_POLICY[]
    policy isa ResolvedCPUExecutionPolicy || return nothing
    return policy.multi_process
end

function _multi_process_context()
    state = _multi_process_state()
    return state isa MultiProcessContext ? state : nothing
end

"""The communicator in force, or `nothing` in the serial passthrough."""
function _mp_comm()
    context = _multi_process_context()
    return context === nothing ? nothing : context.comm
end

"""Whether the active policy is a multi-process one, at ANY rank count --
one rank included, where the collectives are their passthroughs and the
messages are to oneself. The slice-aligned collide (step 4d) runs on it."""
function _mp_multi_process_active()
    policy = _ACTIVE_RESOLVED_POLICY[]
    return policy isa ResolvedCPUExecutionPolicy && policy.multi_process !== nothing
end

"""
    _mp_nranks() -> Int
    _mp_rank() -> Int

The size of the communicator in force and this process's rank in it: `1` and
`0` outside a multi-process run, and `1` and `0` in the serial passthrough.
"""
_mp_nranks() = (context = _multi_process_context(); context === nothing ? 1 : context.nranks)
_mp_rank() = (context = _multi_process_context(); context === nothing ? 0 : context.rank)

"""Whether this rank owns the run's single-writer output (rank 0, always)."""
_mp_is_root() = _mp_rank() == 0

"""
    _mp_collective_times() -> Dict{Symbol,Tuple{Int,Int}} or nothing

Per kind of collective, `(calls, nanoseconds)` spent inside the extension's
MPI calls since the last `_mp_reset_collective_times!()`: the number that
says what division costs, which the receipts (a count and a size per call)
cannot. `nothing` in the passthrough, where nothing is communicated. Rank
local; the benchmark prints rank 0's.
"""
_mp_collective_times() = _mp_collective_times_impl(MPIBackendTag())
_mp_reset_collective_times!() = _mp_reset_collective_times_impl!(MPIBackendTag())
# `::Any`, so the extension's `::MPIBackendTag` methods ADD rather than
# overwrite (an overwrite is refused at precompilation).
_mp_collective_times_impl(::Any) = nothing
_mp_reset_collective_times_impl!(::Any) = nothing

function _check_collective_thread(kind::Symbol)
    # MPI is initialised at `:funneled`: only the main thread may issue a
    # collective. Every seam function records BEFORE it communicates, so this
    # is the one tripwire the design promised (step 4b lands it): a collective
    # reached from a worker task throws a named error instead of corrupting
    # the communicator or hanging. Nothing to check at one rank, where every
    # collective is its passthrough.
    # Two tests, because they catch different things and neither subsumes the
    # other. `_ON_SPAWNED_WORKER[]` catches every worker body, deterministically
    # and identically on every rank -- including the workers that happen to run
    # ON thread 1, which the thread test waves through and which are a large
    # share of them. `threadid() != 1` still catches a collective issued from
    # some other task entirely, which no worker flag would see. Ordered so the
    # cheap rank check short-circuits first: at one rank every collective is its
    # passthrough and there is nothing to police.
    if _mp_nranks() > 1 && (_ON_SPAWNED_WORKER[] || Threads.threadid() != 1)
        throw(ArgumentError(
            "a multi-process collective ($(kind)) was issued " *
            (_ON_SPAWNED_WORKER[] ?
             "from a spawned _run_logical_workers worker" :
             "from thread $(Threads.threadid())") *
            "; MPI runs at :funneled and Octopus issues collectives from the " *
            "task driver on the main thread only, never from inside " *
            "_run_logical_workers."))
    end
    return nothing
end

function _record_collective!(kind::Symbol, count::Integer, bytes::Integer)
    _check_collective_thread(kind)
    # The `audit === nothing` check inside `_record_execution!` runs before
    # anything is built, and this NamedTuple is small and concrete, so an
    # unaudited collective pays a load and a branch.
    _record_execution!(:multi_process_collective, CPUThreadsBackend,
                       (kind=kind, count=Int(count), bytes=Int(bytes),
                        nranks=_mp_nranks()))
    return nothing
end

# --- the collective seam -----------------------------------------------------
#
# The seam's operations, each with a serial passthrough in core and an MPI
# method in the extension, dispatching on the communicator so the two never
# collide. The first six are step 2's; the rest arrived with the steps that
# needed them (the design note carries the same sentence, and this copy said
# "Six operations" until the 2026-09-06 neighbour audit).
# Every floating-point reduction is an ALLGATHER FOLLOWED BY A FOLD IN RANK
# ORDER, never `MPI_SUM`: a library sum may associate as it likes and by rank
# count, which would make a result depend on how many processes computed it.
# Rank-ordered folding gives every rank the same bits, and the same bits a
# different rank count would give when the shard boundaries align with the
# fold's own partition (`docs/design/multi_process_policy.md`).

"""
    _mp_allsum!(A) -> A

Sum `A` elementwise across the communicator, in rank order, leaving the total
in `A` on every rank. The passthrough returns `A` untouched.
"""
function _mp_allsum!(A::AbstractArray)
    _record_collective!(:allsum, length(A), length(A) * sizeof(eltype(A)))
    return _mp_allsum_impl!(A, _mp_comm())
end
_mp_allsum_impl!(A, ::Nothing) = A

"""
    _mp_lane_fold!(lanes) -> lanes

The lane-partial form of [`_mp_allsum!`](@ref): each rank holds the partials of
the lanes it owns, and every rank leaves with the whole lane vector. Named
apart from `_mp_allsum!` because the shard contract differs -- lanes are
block-cyclic, grids are elementwise -- even though the passthrough and the
collective are the same operation today.
"""
function _mp_lane_fold!(lanes::AbstractVector)
    _record_collective!(:lane_fold, length(lanes), sizeof(lanes))
    return _mp_allsum_impl!(lanes, _mp_comm())
end

"""
    _mp_allminmax(lo, hi) -> (lo, hi)

The global minimum of `lo` and maximum of `hi`. Order-independent (min and max
associate freely), so this one needs no rank-ordered fold -- which is why mesh
and box sizing can use it without a determinism argument.

A NaN is NOT a signal here. The extension maps these to `MPI_MIN`/`MPI_MAX`,
whose result with a NaN input is rank-divergent (measured under MPICH at two
ranks: the rank holding the NaN received it back, its peer received the finite
value; at four ranks the finite values themselves differed by rank), so a rank
that read a bound to decide whether to throw would leave its peers waiting at
the next collective. A non-finite verdict is taken on LOCAL data, agreed as an
integer count (`_mp_global_count`), and thrown on every rank before any
exchanged bound is consumed -- `_pic_interaction!`, `_pic_build_node_grids!`
and `_pic_union_bounds` all follow that order. Same for `_mp_allmin!` and
`_mp_allmax!`.
"""
function _mp_allminmax(lo::Real, hi::Real)
    _record_collective!(:allminmax, 2, 2 * sizeof(lo))
    return _mp_allminmax_impl(lo, hi, _mp_comm())
end
_mp_allminmax_impl(lo, hi, ::Nothing) = (lo, hi)

"""
    _mp_allmin!(A) -> A
    _mp_allmax!(A) -> A

Element-wise global minimum (maximum) of `A` across the ranks, in place. The
vector form of `_mp_allminmax`, for the mesh sizing that reduces many
extrema at once (a node mesh holds one box per slice boundary); the same
free association makes both a plain all-reduce. Multi-process step 4c.
"""
function _mp_allmin!(A::AbstractArray)
    _record_collective!(:allmin, length(A), length(A) * sizeof(eltype(A)))
    return _mp_allmin_impl!(A, _mp_comm())
end
_mp_allmin_impl!(A, ::Nothing) = A
function _mp_allmax!(A::AbstractArray)
    _record_collective!(:allmax, length(A), length(A) * sizeof(eltype(A)))
    return _mp_allmax_impl!(A, _mp_comm())
end
_mp_allmax_impl!(A, ::Nothing) = A

"""
    _mp_bcast!(A, root=0) -> A

Replace `A` with rank `root`'s copy on every rank.
"""
function _mp_bcast!(A::AbstractArray, root::Integer=0)
    _record_collective!(:bcast, length(A), sizeof(A))
    return _mp_bcast_impl!(A, Int(root), _mp_comm())
end
_mp_bcast_impl!(A, root, ::Nothing) = A

"""
    _mp_bcast(value, root=0)

Scalar [`_mp_bcast!`](@ref): every rank leaves with rank `root`'s `value`. Used
for decisions that must not diverge (a schedule predicate, a slicing choice):
a rank that decides differently from the others deadlocks the next collective.
"""
function _mp_bcast(value, root::Integer=0)
    _record_collective!(:bcast_scalar, 1, sizeof(value))
    return _mp_bcast_scalar_impl(value, Int(root), _mp_comm())
end
_mp_bcast_scalar_impl(value, root, ::Nothing) = value

# --- the rank shard ----------------------------------------------------------
#
# A tracking task is per-particle work: every element whose map is a function
# of one particle needs no communication at all to be divided. Only two things
# in a line reduce across particles -- a strong beam's luminosity and an
# aperture's loss records -- so the shard rule is chosen by what those
# reductions need, not by the tracking.

"""
    _mp_shard_range(global_n, nranks, rank) -> UnitRange

The global particle indices rank `rank` owns.

The rule is: a contiguous run of WHOLE reduction chunks. Every count-invariant
float fold in the CPU stack partitions the beam into `_REDUCTION_CHUNKS` fixed
chunks and sums the partials in chunk order, and that order is what makes a
result independent of the worker count. Give each rank whole chunks and the
same property extends across processes for free: the ranks' partials, gathered
and folded in chunk order, are the single-process sum bit for bit. Give them
anything else and the fold has to be rearranged, which moves last bits for no
physical reason.

The price is that the rank count must divide `_REDUCTION_CHUNKS`. That is a
real restriction and under `shard = :chunk_aligned` (the default) it is
enforced rather than worked around: a rank count that would silently cost
bitwise reproducibility is rejected. `shard = :balanced` is the explicit way
out (2026-11-23, the owner's 128-rank scan): where the rank count divides the
chunks it IS the aligned rule, so no run that was accepted before changes a
bit; where it does not, rank `r` gets the `r`-th of `nranks` equal contiguous
ranges (`_chunk_bounds(global_n, nranks, r + 1)`), each rank keeps all
`_REDUCTION_CHUNKS` chunks for its own reductions, and `_mp_chunk_fold` sums
the ranks' partials in rank order: repeatable at a fixed rank count, within the
CPU/CUDA parity tolerance of a single process rather than bitwise.
"""
function _mp_shard_range(global_n::Integer, nranks::Integer, rank::Integer;
                         shard::Symbol=:chunk_aligned)
    chunks = _REDUCTION_CHUNKS
    per_rank, leftover = divrem(chunks, Int(nranks))
    if leftover != 0
        shard === :chunk_aligned && throw(ArgumentError(
            "$(nranks) ranks cannot divide the $(chunks) fixed reduction chunks " *
            "evenly, so no shard of the beam is chunk-aligned and a cross-rank " *
            "fold could not reproduce the single-process sum bit for bit. Use a " *
            "rank count that divides $(chunks): " *
            join((p for p in 1:chunks if chunks % p == 0), ", ") * "; or construct " *
            "the policy with `shard = :balanced` to accept any rank count at the " *
            "cost of cross-rank bit identity (results repeatable at a fixed rank " *
            "count, within the CPU/CUDA parity tolerance of a single process)."))
        lo, hi = _chunk_bounds(Int(global_n), Int(nranks), Int(rank) + 1)
        return lo:hi
    end
    lo = _chunk_bounds(Int(global_n), chunks, Int(rank) * per_rank + 1)[1]
    hi = _chunk_bounds(Int(global_n), chunks, (Int(rank) + 1) * per_rank)[2]
    return lo:hi
end

"""
    _mp_chunk_aligned(nranks, shard) -> Bool

Whether the shards of a run with `nranks` ranks under rule `shard` are runs of
whole reduction chunks (the rule in force that `MultiProcessContext.chunk_aligned`
and the receipt record): always under `:chunk_aligned`, and under `:balanced`
exactly when the rank count divides the chunks.
"""
_mp_chunk_aligned(nranks::Integer, shard::Symbol) =
    shard === :chunk_aligned || _REDUCTION_CHUNKS % Int(nranks) == 0

"""
    _mp_resolve_shard(local_n) -> (offset, global_n)

Derive this rank's place in the global beam from the counts the ranks actually
hold, and VERIFY that the local count is the one the shard rule prescribes.

Derived rather than stored: nothing in the particle representation records
which slice of a larger beam it is, and a field that said so could disagree
with the array beside it. Summing the counts and re-deriving the rule cannot
disagree with itself, and a beam that was built or split some other way fails
here, loudly, instead of tracking with the wrong RNG streams and reducing into
the wrong chunk slots.

Issues one integer collective, so every rank must reach it -- it belongs at a
run's entry, not inside a per-turn loop.

The verdict is SYMMETRIC: it is taken on the all-summed count vector, which
every rank holds alike, and for every rank (`_mp_shard_verdict`), so a misbuilt
beam throws on all ranks or on none. It used to be taken on this rank's own
count alone, which at four ranks holding (256, 256, 255, 257) let ranks 0 and 1
proceed to the next collective while 2 and 3 threw -- the deadlock shape the
design rules out ("throws on every rank or none"); measured under `mpiexec`,
the proceeding ranks sat in the next all-sum until the launcher was killed
(2026-10-18 comprehensive audit, F-170). At two ranks a mismatch is always
mutual by arithmetic, which is why the single-rank test survived the launcher
testset.
"""
function _mp_resolve_shard(local_n::Integer)
    context = _multi_process_context()
    (context === nothing || context.nranks == 1) && return (0, Int(local_n))
    nranks = context.nranks
    counts = zeros(Int, nranks)
    counts[context.rank + 1] = Int(local_n)
    _mp_allsum!(counts)
    global_n = sum(counts)
    shard = context.shard
    wrong = _mp_shard_verdict(counts, nranks; shard=shard)
    isempty(wrong) || throw(ArgumentError(
        "the particle counts the $(nranks) ranks hold, $(counts), are not the " *
        "$(context.chunk_aligned ? "chunk-aligned" : "balanced") shards of a $(global_n)-particle beam, " *
        "$([length(_mp_shard_range(global_n, nranks, r; shard=shard)) for r in 0:(nranks - 1)]): " *
        "rank(s) $(join(wrong, ", ")) hold the wrong count (this is rank " *
        "$(context.rank); the same error is thrown on every rank, from the same " *
        "all-summed counts). Build the beam with " *
        "`Beam(n_global, MultiProcessExecutionPolicy(...), ...)`, which shards it " *
        "by this rule, or split it yourself on the same boundaries."))
    mine = _mp_shard_range(global_n, nranks, context.rank; shard=shard)
    return (first(mine) - 1, global_n)
end

"""
    _mp_shard_verdict(counts, nranks) -> Vector{Int}

The ranks (0-based) whose particle count is not the chunk-aligned shard
`_mp_shard_range` prescribes for a beam of `sum(counts)` particles over
`nranks` ranks; empty when the layout is the rule's. Pure arithmetic on the
all-summed count vector, so every rank holding that vector reaches the same
verdict -- the property `_mp_resolve_shard` needs and did not have (F-170).
"""
function _mp_shard_verdict(counts::AbstractVector{<:Integer}, nranks::Integer;
                           shard::Symbol=:chunk_aligned)
    global_n = sum(counts)
    return [r for r in 0:(Int(nranks) - 1)
            if length(_mp_shard_range(global_n, nranks, r; shard=shard)) != counts[r + 1]]
end

"""
    _masked_global_sum(term, islive, local_n) -> Float64

Sum `term(k)` over the live local particles, then across the ranks in rank
order.

The local half is the SAME left-to-right accumulation it has always been, so
at one rank this is byte for byte the number the undivided run produced and
no recorded moment moves.

That is a deliberate trade, and it is the answer to the question the ledger
left open. The alternative was to fold these reductions on the fixed chunk
grid, which would make a divided beam's moments the undivided beam's moments
bit for bit -- but a chunk grid partitions the SLOTS, and a masked beam has
more slots than survivors, so the grid over a beam with dead particles is not
the grid over the survivors alone. Measured: adopting it broke "a lost
particle is excluded from every reduction, exactly" -- the masked row stopped
equalling the survivors-only row in the last bits -- and moved recorded means
by up to 206 ulps at the production size. The masking invariant is worth more
than cross-rank bitwise agreement here, and the campaign's own posture already
prices cross-rank agreement at the parity tolerance class rather than at the
bit (`docs/design/multi_process_policy.md`).

So: bit-repeatable at a fixed rank count, and agreeing with an undivided run
to the accumulation difference between one serial sum and P of them -- of
order `eps` times the particle count, measured at 1e-14 relative for a
1,024,000-particle beam.
"""
function _masked_global_sum(term::F, islive::L, local_n::Integer) where {F,L}
    s = 0.0
    @inbounds for k in 1:Int(local_n)
        islive(k) && (s += term(k))
    end
    _mp_nranks() == 1 && return s
    partial = [s]
    _mp_allsum!(partial)
    return partial[1]
end

"""
    _mp_global_sum(value) -> value

One scalar summed across the ranks, in rank order. The passthrough returns it
unchanged, so a single-process run does no arithmetic it did not do before.
"""
function _mp_global_sum(value::T) where {T<:Real}
    _mp_nranks() == 1 && return value
    packed = T[value]
    _mp_allsum!(packed)
    return packed[1]
end

"""
    _mp_global_count(n) -> Int

The whole beam's count of something each rank counted for its own shard.
Integer, so the cross-rank sum is exact whatever order it takes.
"""
function _mp_global_count(n::Integer)
    _mp_nranks() == 1 && return Int(n)
    counts = [Int(n)]
    _mp_allsum!(counts)
    return counts[1]
end

"""
    _masked_global_count(islive, local_n) -> Int

How many live particles the WHOLE beam has. Integer, so the cross-rank sum is
exact whatever order it takes.
"""
function _masked_global_count(islive::L, local_n::Integer) where {L}
    n = 0
    @inbounds for k in 1:Int(local_n)
        islive(k) && (n += 1)
    end
    _mp_nranks() == 1 && return n
    counts = [n]
    _mp_allsum!(counts)
    return counts[1]
end

"""
One beam's place in a divided run: the identity of its representation, the
particle count this rank holds of it, and the `(offset, global_n)` the shard
rule gives that count.

Keyed by the REPRESENTATION, not by the count (multi-process step 4b). A
strong-strong task holds two beams of different sizes, and a scope that
stored one `(offset, global_n)` handed the second beam the first beam's
offset. Keying by local count instead is ambiguous in principle -- two beams
of 256 and 257 particles give rank 1 of 2 the same 128-particle shard with
different offsets -- so the key is the object every consumer already has in
hand. `Beam` is immutable and tracking mutates its arrays in place, so a
beam's `rep` is the same object for the whole run.
"""
struct _ShardEntry
    rep::Any            # matched by `===`: exact, no hash, and it keeps the rep alive
    local_n::Int
    offset::Int
    global_n::Int
end

"""
This run's shards, one entry per beam, set once at a run's entry so the
per-turn folds inside it need no collective of their own. `nothing` outside
a run.
"""
const _ACTIVE_SHARD = Base.ScopedValues.ScopedValue{Any}(nothing)

_shard_entry(rep, shard::Tuple) =
    _ShardEntry(rep, length(rep), Int(shard[1]), Int(shard[2]))

"""Whether `rep` already has a shard in scope."""
function _mp_shard_scoped(rep)
    entries = _ACTIVE_SHARD[]
    entries === nothing && return false
    return any(e -> e.rep === rep, entries)
end

"""
    _with_shards(f, entries)

Run `f` with these `_ShardEntry`s in scope; the ones the enclosing scope
already held stay visible, so a nested run of another beam does not hide the
outer beam's shard.
"""
function _with_shards(f::F, entries::Tuple{Vararg{_ShardEntry}}) where {F}
    outer = _ACTIVE_SHARD[]
    combined = outer === nothing ? entries : (entries..., outer...)
    return Base.ScopedValues.with(f, _ACTIVE_SHARD => combined)
end

"""
    _with_shard(f, rep, shard)

Run `f` with `rep`'s `(offset, global_n)` in scope.
"""
_with_shard(f::F, rep, shard::Tuple) where {F} = _with_shards(f, (_shard_entry(rep, shard),))

"""
    _with_beam_shards(f, reps...)

Resolve every beam's shard that is not already in scope -- one integer
collective each, in the order given, which every rank must therefore call in
the same order -- and run `f` with all of them in scope. The entry point of
any run that holds more than one beam; a bare `collide!` enters it too, so a
consumer inside never resolves a shard of its own, and a collide reached
through a task that already scoped its beams pays nothing here.
"""
function _with_beam_shards(f::F, reps...) where {F}
    fresh = Tuple(rep for rep in reps if !_mp_shard_scoped(rep))
    entries = Tuple(_shard_entry(rep, _mp_resolve_shard(length(rep))) for rep in fresh)
    return _with_shards(f, entries)
end

"""
    _mp_current_shard(rep) -> (offset, global_n)

The shard in force for this representation, matched by identity. Outside any
run (no scope) the shard is resolved -- one collective, symmetric because
every rank is equally outside. Inside a run, a representation the run did
not scope is an ERROR at more than one rank rather than a resolve: a resolve
here would be a collective hidden inside a per-slice or per-turn function,
and the design puts every shard resolution at a run's entry. At one rank it
is simply the whole beam. Every decision below is a function of the scope,
which every rank holds alike, so no branch can strand a peer.
"""
function _mp_current_shard(rep::AbstractPhaseRep)
    entries = _ACTIVE_SHARD[]
    entries === nothing && return _mp_resolve_shard(length(rep))
    for e in entries
        e.rep === rep || continue
        e.local_n == length(rep) || throw(ArgumentError(
            "the representation in scope held $(e.local_n) particles when its " *
            "shard was resolved and holds $(length(rep)) now; a beam does not " *
            "change size inside a run."))
        return (e.offset, e.global_n)
    end
    _mp_nranks() == 1 && return (0, Int(length(rep)))
    throw(ArgumentError(
        "this representation has no shard in scope on the $(_mp_nranks()) ranks " *
        "in force: enter the run through execute!, collide!, or " *
        "_with_beam_shards, which resolve every beam's shard at the entry."))
end

"""
    _mp_current_shard(local_n) -> (offset, global_n)

The count-keyed form, for a caller that holds a coordinate array and not the
representation it belongs to. Every decision is made from facts every rank
shares -- the scope's entries and their GLOBAL sizes -- never from this
rank's own counts, because a rule keyed on local counts throws on the ranks
where two beams' shards happen to coincide and proceeds on the others, which
is a deadlock at the next collective. So: no scope, resolve; scoped beams of
one global size, that shard (they all have the same one on this rank);
scoped beams of several sizes, throw on every rank -- pass the
representation instead.
"""
function _mp_current_shard(local_n::Integer)
    entries = _ACTIVE_SHARD[]
    entries === nothing && return _mp_resolve_shard(local_n)
    sizes = unique(e.global_n for e in entries)
    length(sizes) == 1 || throw(ArgumentError(
        "$(length(sizes)) beams of different sizes ($(join(sort(sizes), ", ")) " *
        "particles) are in scope; a count cannot say which is meant -- call " *
        "_mp_current_shard with the beam's representation."))
    e = entries[1]
    e.local_n == Int(local_n) && return (e.offset, e.global_n)
    _mp_nranks() == 1 && return (0, Int(local_n))
    throw(ArgumentError(
        "a count of $(local_n) is not the scoped beam's $(e.local_n) particles " *
        "on this rank; call _mp_current_shard with the beam's representation."))
end

"""
    _mp_chunk_fold(partials, first_chunk) -> value

Fold this rank's chunk partials -- which occupy the global chunk slots
`first_chunk` onwards, `_mp_first_chunk()` -- into the global chunk-ordered sum.

The single-process fold is `sum(partials)` over `_REDUCTION_CHUNKS` entries in
chunk order. Across chunk-aligned ranks each rank holds a contiguous run of
those entries, so scattering them into their global slots, one all-sum, and the
same ordered sum reproduces it exactly. The all-sum is over `_REDUCTION_CHUNKS`
numbers, once per fold, whatever the beam size. (The signature line read
`(partials, offset_chunk, nchunks_local)` until the 2026-10-20 fix batch; the
one method and its three callers have always taken two arguments -- F-175.)

Under a balanced shard that is not chunk-aligned (`shard = :balanced` at a
rank count that does not divide the chunks) every rank holds all
`_REDUCTION_CHUNKS` partials of its own range: each rank folds them in chunk
order to one number and the ranks' numbers are summed in rank order through
the same gather-and-fold all-sum, so the result is repeatable at a fixed rank
count and differs from the single-process sum only by the reassociation --
the CPU/CUDA parity tolerance class.
"""
function _mp_chunk_fold(partials::AbstractVector{T}, first_chunk::Integer) where {T}
    context = _multi_process_context()
    (context === nothing || context.nranks == 1) && return sum(partials)
    if !context.chunk_aligned
        ranks_sum = zeros(T, context.nranks)
        ranks_sum[context.rank + 1] = sum(partials)
        _mp_allsum!(ranks_sum)
        return sum(ranks_sum)
    end
    global_partials = zeros(T, _REDUCTION_CHUNKS)
    @inbounds for (j, value) in enumerate(partials)
        global_partials[Int(first_chunk) + j - 1] = value
    end
    _mp_allsum!(global_partials)
    return sum(global_partials)
end

"""The first global reduction chunk this rank owns (1 outside a sharded run,
and 1 under a balanced shard that is not chunk-aligned, where every rank
folds all the chunks of its own range)."""
function _mp_first_chunk()
    context = _multi_process_context()
    (context === nothing || context.nranks == 1 || !context.chunk_aligned) && return 1
    return context.rank * div(_REDUCTION_CHUNKS, context.nranks) + 1
end

"""The number of reduction chunks this rank owns: its share of the global
chunks when the shards are chunk-aligned, all of them otherwise."""
function _mp_local_chunks()
    context = _multi_process_context()
    (context === nothing || context.nranks == 1 || !context.chunk_aligned) && return _REDUCTION_CHUNKS
    return div(_REDUCTION_CHUNKS, context.nranks)
end

"""
The reduction chunk grid of one rank's shard, for the consumers that fold a
per-particle quantity through `_mp_chunk_fold` (`_track_thin_strong_beam!`,
`_track_gaussian_strong_beam!`, `_track_fused_luminous!`): `first_chunk` and
`local_chunks` are `_mp_first_chunk()` and `_mp_local_chunks()`, `offset` and
`global_n` the shard's, `local_n` this rank's particle count, and `aligned`
whether the shard is a run of whole global chunks
(`MultiProcessContext.chunk_aligned`; always outside a divided run). Built by
`_mp_chunk_grid`, read by `_mp_chunk_local_bounds`; immutable, so a worker
closure that captures it boxes nothing.
"""
struct _MPChunkGrid
    first_chunk::Int
    local_chunks::Int
    offset::Int
    global_n::Int
    local_n::Int
    aligned::Bool
end

"""
    _mp_chunk_grid(rep) -> _MPChunkGrid

This rank's reduction chunk grid for `rep`, resolved once per call site: the
shard through `_mp_current_shard`, the alignment from the context in force.
"""
function _mp_chunk_grid(rep)
    offset, global_n = _mp_current_shard(rep)
    context = _multi_process_context()
    aligned = context === nothing || context.nranks == 1 || context.chunk_aligned
    return _MPChunkGrid(_mp_first_chunk(), _mp_local_chunks(), Int(offset), Int(global_n),
                        Int(length(rep)), aligned)
end

"""
    _mp_chunk_local_bounds(grid, chunk) -> (first_i, last_i)

The LOCAL index bounds of this rank's `chunk`-th reduction chunk. Under a
chunk-aligned shard the chunks are the fixed GLOBAL `_REDUCTION_CHUNKS`
partition mapped through the shard offset (`grid.first_chunk` is the first
global chunk this rank owns), so the local partition IS the global one and the
cross-rank fold reproduces the single-process sum bit for bit. Under a balanced
shard that is not chunk-aligned (`shard = :balanced` at a rank count that does
not divide the chunks) every rank keeps all the chunks for its own range
(`grid.local_chunks` is all of them, `grid.first_chunk` is 1), so they are the
same fixed partition of the LOCAL range: thread-count invariant within the
rank, folded by `_mp_chunk_fold` to one number per rank and the ranks in
order. Mapping the global partition through the offset there indexed outside
the shard: measured 2026-11-23 by the suite's multi-process test unit, the
three-rank balanced launcher child died in `_track_gaussian_strong_beam!` with
`BoundsError: attempt to access 85-element Vector{Float64} at index [-84]` on
rank 1 and `86-element ... at index [-169]` on rank 2.
"""
function _mp_chunk_local_bounds(grid::_MPChunkGrid, chunk::Integer)
    if grid.aligned
        lo, hi = _chunk_bounds(grid.global_n, _REDUCTION_CHUNKS, grid.first_chunk + Int(chunk) - 1)
        return lo - grid.offset, hi - grid.offset
    end
    return _chunk_bounds(grid.local_n, _REDUCTION_CHUNKS, Int(chunk))
end

"""
    _mp_gather_rows(rows) -> Matrix

Collect every rank's rows onto rank 0, in rank order, and return them there;
the other ranks get an empty matrix with the same columns.

The seventh collective, and the one that is not a reduction. Everything above
turns the beam into scalars, which is why the first six sufficed; per-particle
output cannot be reduced, only moved. Losses and coordinate snapshots are the
two consumers, and both are sparse in practice -- a loss row exists only for a
particle that died -- so the message is small even at the production size.

Rank order, so the rows arrive in the order the shards do, which is global
particle order. Rank 0 only, because rank 0 owns the file: gathering onto
every rank would multiply the traffic by the rank count to no purpose.
"""
function _mp_gather_rows(rows::AbstractMatrix)
    _record_collective!(:gather_rows, length(rows), sizeof(rows))
    return _mp_gather_rows_impl(rows, _mp_comm())
end
_mp_gather_rows_impl(rows::AbstractMatrix, ::Nothing) = rows

"""
    _mp_exchange_columns(cols::AbstractMatrix, dest::AbstractVector{<:Integer})
        -> (received::Matrix, from_counts::Vector{Int})

Column `j` of `cols` (a particle: its coordinates and whatever travels with
them) goes to rank `dest[j]` (0-based). Every rank receives the columns sent
to it in sender rank order and, within a sender, in the sender's column
order -- a deterministic layout -- and learns how many came from each rank.
Step 4d's migration, in and out of the slice-aligned collide. The
passthrough returns `cols` itself and `[size(cols, 2)]`.
"""
function _mp_exchange_columns(cols::AbstractMatrix, dest::AbstractVector{<:Integer})
    _record_collective!(:exchange_columns, length(cols), length(cols) * sizeof(eltype(cols)))
    return _mp_exchange_columns_impl(cols, dest, _mp_comm())
end
_mp_exchange_columns_impl(cols::AbstractMatrix, dest, ::Nothing) = (cols, Int[size(cols, 2)])

"""
    _mp_isend(A, dest, tag) -> request
    _mp_irecv!(A, source, tag) -> request
    _mp_wait_all(requests, stage)
    _mp_requests() -> an empty request list

Point-to-point messages for the slice-aligned collide (step 4d): posted from
the main thread between the stages of a batch (MPI runs at `:funneled`; the
same tripwire as the collectives'), `A` an `Array` or a contiguous view that
must stay untouched until `_mp_wait_all` returns, which also empties the
list. `tag` is the message's identity -- pair, stage, direction and plane --
so two messages between the same ranks never cross; `stage` names the wait
in the receipts and the extension's clocks (`:wait_extents`,
`:wait_deposits`, ...), because wait time per stage is the imbalance signal.

At one rank every message is to oneself: the passthrough keeps the sent copy
in a mailbox and delivers it into the matching receive at the wait, so the
sliced collide runs at one rank on the same code -- which is what lets the
one-rank bitwise pin touch it.
"""
function _mp_isend(A::AbstractArray, dest::Integer, tag::Integer)
    _record_collective!(:isend, length(A), length(A) * sizeof(eltype(A)))
    return _mp_isend_impl(A, Int(dest), Int(tag), _mp_comm())
end
function _mp_irecv!(A::AbstractArray, source::Integer, tag::Integer)
    _record_collective!(:irecv, length(A), length(A) * sizeof(eltype(A)))
    return _mp_irecv_impl!(A, Int(source), Int(tag), _mp_comm())
end
function _mp_wait_all(requests, stage::Symbol)
    _record_collective!(stage, length(requests), 0)
    _mp_wait_all_impl(requests, stage, _mp_comm())
    empty!(requests)
    return nothing
end
_mp_requests() = _mp_requests_impl(_mp_comm())

"""
    _mp_check_tag_bound(tag)

Refuse a protocol whose largest tag the communicator will not carry. The MPI
standard guarantees only 32767, and a slice-aligned collide's tags grow with
the pair count times the codes per pair, so this is checked rather than
assumed (the 4e review).
"""
function _mp_check_tag_bound(tag::Integer)
    bound = _mp_tag_upper_bound(_mp_comm())
    tag <= bound || throw(ArgumentError(
        "this collide would use MPI tag $(tag), above the communicator's limit of $(bound); " *
        "fewer slices, or a protocol with fewer tags per pair, is needed."))
    return nothing
end
_mp_tag_upper_bound(::Nothing) = typemax(Int)

"""
    _mp_test_all(requests) -> Bool
    _mp_wait_any(requests, stage)

The dataflow pair (step 4e). `_mp_test_all` says whether every request in
the list has completed, without blocking, and empties the list when so;
`_mp_wait_any` blocks until at least one has, so a rank with nothing ready
sleeps on its messages instead of spinning. At one rank a receive completes
when its tag has been sent (the mailbox delivers at the test), and waiting
with nothing deliverable is a protocol error and says so.

`_mp_test_all` records no receipt: a dataflow loop polls thousands of times
per collide and an audit would drown in them, so the collide counts its own
polls instead. The `:funneled` tripwire is still honoured -- it is the
receipt's first act, and is done by hand there. `_mp_wait_any` blocks once
per stage rather than once per poll, so it records under the stage name like
every other wait. (This said "neither" until the 2026-09-06 neighbour audit,
while the body below recorded on every call.)
"""
function _mp_test_all(requests)
    # The same two tests as `_record_collective!`, by hand: this one records no
    # receipt (see the docstring), so it cannot inherit them.
    if _mp_nranks() > 1 && (_ON_SPAWNED_WORKER[] || Threads.threadid() != 1)
        throw(ArgumentError(
            "a multi-process completion test was issued " *
            (_ON_SPAWNED_WORKER[] ?
             "from a spawned _run_logical_workers worker" :
             "from thread $(Threads.threadid())") *
            "; MPI runs at :funneled and Octopus polls from the main thread only."))
    end
    done = _mp_test_all_impl(requests, _mp_comm())
    done && empty!(requests)
    return done
end
function _mp_wait_any(requests, stage::Symbol)
    _record_collective!(stage, length(requests), 0)
    return _mp_wait_any_impl(requests, stage, _mp_comm())
end

# The passthrough's self-delivery: sends keep a copy by tag, receives queue
# their buffers, the wait matches them. Main thread only, like every seam
# call; a tag sent twice before a wait, or received without a send, is a
# protocol error and says so.
const _MP_SELF_MAILBOX = Dict{Int,Any}()
const _MP_SELF_PENDING = Vector{Tuple{Int,Any}}()
function _mp_isend_impl(A, dest::Int, tag::Int, ::Nothing)
    dest == 0 || error("a one-rank run sent to rank $(dest)")
    haskey(_MP_SELF_MAILBOX, tag) && error("tag $(tag) sent twice before a wait")
    # By REFERENCE, not a copy: the seam's contract is that a send's buffer
    # stays untouched until the send completes, and both collide loops honour
    # it (the batched one waits per stage, the dataflow one tests its send
    # list before returning a buffer to its pool). Copying here made a
    # one-rank run allocate the whole protocol -- 250 MiB of a 560 MiB
    # collide, measured -- for nothing.
    _MP_SELF_MAILBOX[tag] = A
    return (:send, tag)
end
function _mp_irecv_impl!(A, source::Int, tag::Int, ::Nothing)
    source == 0 || error("a one-rank run received from rank $(source)")
    push!(_MP_SELF_PENDING, (tag, A))
    return (:recv, tag)
end
function _mp_wait_all_impl(requests, stage::Symbol, ::Nothing)
    for (tag, buf) in _MP_SELF_PENDING
        haskey(_MP_SELF_MAILBOX, tag) || error("no message tagged $(tag) was sent before the $(stage) wait")
        sent = pop!(_MP_SELF_MAILBOX, tag)
        length(sent) == length(buf) || error("message tagged $(tag): $(length(sent)) elements sent into a $(length(buf))-element receive")
        copyto!(buf, 1, sent, 1, length(sent))
    end
    empty!(_MP_SELF_PENDING)
    return nothing
end
_mp_requests_impl(::Nothing) = Any[]
# Self-delivery for the dataflow: a pending receive whose tag has been sent
# is delivered and dropped from the queue; the test is whether any receive
# is still pending. (A rank's requests list holds its receives; the sends to
# oneself are complete on posting.) The queue is shared by every pair in
# flight, so the test delivers whatever is deliverable, not only the
# caller's -- harmless, since each buffer belongs to one tag.
function _mp_deliver_self!()
    keep = Tuple{Int,Any}[]
    for (tag, buf) in _MP_SELF_PENDING
        if haskey(_MP_SELF_MAILBOX, tag)
            sent = pop!(_MP_SELF_MAILBOX, tag)
            length(sent) == length(buf) || error("message tagged $(tag): $(length(sent)) elements sent into a $(length(buf))-element receive")
            copyto!(buf, 1, sent, 1, length(sent))
        else
            push!(keep, (tag, buf))
        end
    end
    empty!(_MP_SELF_PENDING)
    append!(_MP_SELF_PENDING, keep)
    return nothing
end
# A caller's receives are complete when none of ITS tags is still pending.
_mp_self_pending(requests) = any(r -> r isa Tuple && r[1] === :recv &&
                                      any(p -> p[1] == r[2], _MP_SELF_PENDING), requests)
function _mp_test_all_impl(requests, ::Nothing)
    _mp_deliver_self!()
    return !_mp_self_pending(requests)
end
function _mp_wait_any_impl(requests, stage::Symbol, ::Nothing)
    _mp_deliver_self!()
    _mp_self_pending(requests) && error(
        "a one-rank run waited (" * String(stage) * ") on receives nothing has sent: tags " *
        join((string(r[2]) for r in requests if r isa Tuple && r[1] === :recv &&
              any(p -> p[1] == r[2], _MP_SELF_PENDING)), ", "))
    return nothing
end

"""    _mp_barrier()

Wait until every rank arrives. A no-op in the passthrough."""
function _mp_barrier()
    _record_collective!(:barrier, 0, 0)
    return _mp_barrier_impl(_mp_comm())
end
_mp_barrier_impl(::Nothing) = nothing

function _run_logical_workers(f::F, workers::Integer=_cpu_worker_count()) where {F}
    nworkers = Int(workers)
    nworkers > 0 || throw(ArgumentError("logical worker count must be positive"))
    _record_execution!(:cpu_logical_workers, CPUThreadsBackend,
                       (workers=nworkers, pool_threads=Threads.nthreads(:default)))
    if nworkers == 1
        f(1, 1)
        return nothing
    end
    if Threads.nthreads(:default) == 1
        # A pool of one cannot run two things at once, so spawning `nworkers`
        # tasks buys nothing and costs a spawn and a join each. Running them
        # inline IN WORKER ORDER writes exactly the same slots -- the callers
        # give each worker its own -- so the fold that follows is unchanged
        # and this is a pure removal of overhead. It matters because the
        # fixed chunk grids are 16 and 64 wide whatever the pool is: a
        # strong-strong collide issues about 900 of these per turn, which at
        # one thread was ~57,600 spawns for no parallelism, and one thread per
        # rank is the configuration that scales best under MPI
        # (docs/history/multi_process_strongstrong_scaling_2026_09_04.md).
        for worker in 1:nworkers
            f(worker, nworkers)
        end
        return nothing
    end
    # The load-time warm-up covers ordinary tracking and the design
    # builders. Workers inherit Julia's current precision. For wider user
    # scopes prepare the same margin as the exact reader before spawning.
    bits = precision(BigFloat)
    bits > _DESIGN_MPFR_WARM_BITS ÷ 4 && _warm_mpfr_constant_caches(4bits)
    # `_ON_SPAWNED_WORKER` is bound HERE and nowhere else: this is the only
    # branch whose bodies leave the driver's task, and leaving it is what the
    # `:funneled` tripwire is about. The two inline branches above run on the
    # caller's own task and are deliberately left `false` -- the divided PIC
    # collide routes its per-pair collectives through `nworkers == 1` for
    # exactly that reason. One binding covers every worker: a `ScopedValue` is
    # inherited by tasks spawned inside the scope.
    Base.ScopedValues.with(_ON_SPAWNED_WORKER => true) do
        try
            @sync for worker in 1:nworkers
                Threads.@spawn f(worker, nworkers)
            end
        catch err
            _rethrow_worker_failure(err)
        end
    end
    return nothing
end

"""
    _rethrow_worker_failure(err)

Rethrow what a worker actually threw, not the wrapper `@sync` builds around it.

A fail-fast throw from inside a worker arrives as
`CompositeException([TaskFailedException(task), ...])`, so a caller matching on
`ArgumentError` sees neither the type nor the message. That matters here beyond
tidiness: every non-finite chokepoint in this repository throws an
`ArgumentError` whose message names the slice pair, the count and the first
offending particle, and tells the caller about `allow_lost_particles` — a
diagnostic that is worthless buried two exception layers down.

The rule this restores is that the same input fails the same way whether the
work ran serially or across workers. Which is exactly what a worker count is
not allowed to change: `nworkers == 1` takes the branch above and never wraps.

Only the FIRST cause is unwrapped. Concurrent workers that fail together are
almost always seeing one poisoned input from their own share of it, so the first
is representative; if nothing can be unwrapped the original is rethrown intact
rather than being replaced by something less informative.
"""
function _rethrow_worker_failure(err)
    cause = err
    while true
        if cause isa CompositeException && !isempty(cause.exceptions)
            cause = first(cause.exceptions)
        elseif cause isa TaskFailedException
            result = cause.task.result
            result isa Exception || break
            cause = result
        else
            break
        end
    end
    throw(cause)
end

"""
Launch geometry for the strong-strong CUDA kernels.

This is the SECOND consumer of `CUDAExecutionPolicy`'s `threads`/`blocks`, and
it used to be an undeclared one: it applies them to real kernels
(`_cuda_gaussian_reduce_partials_kernel!`, `_cuda_gaussian_build_moments_kernel!`,
`_cuda_gaussian_fused_kick_kernel!`) while the schema named only
`:cuda_fused_launch` and only `_cuda_launch_track_policy!` emitted a receipt. So
`configuration_report` under-reported where the value goes, and the
effectiveness contracts could not observe it here at all (2026-08-05_b audit,
U12-11).

It also resolves `:auto` by a different rule than the fused tracker's — particle
coverage capped at `_CUDA_COVERAGE_BLOCK_CAP` blocks, not occupancy — and
substitutes a fixed `(256, 256)` when no CUDA policy is in scope. Both are
recorded in the receipt rather than left for a reader to infer, `resolved_by`
naming which rule ran.

The coverage rule is not spelled here: the blocks come from
`_cuda_resolve_coverage_blocks` and the verdict from `_cuda_blocks_resolved_by`
(src/track/phase6d_track.jl), the two functions the per-element strong-beam
launches call, so one change of the rule reaches both consumers. Until plan step
4 (owner decision 18 of 2026-12-05; fix batch 4b's lead TR) this function kept its
own copy, `min(cld(nitems, threads), 256)` and its own `blocks isa Int` test,
which the suite's cap-site scan could not see (it read src/track only); the scan
now reads the whole of src/. The one thing added here is the zero-item floor of
one block (the kernels are grid-strided; a zero-block launch is refused by the
driver), where the per-element launches return without launching when the rule
gives zero blocks.
"""
function _active_cuda_launch(nitems::Integer)
    policy = _ACTIVE_RESOLVED_POLICY[]
    if !(policy isa ResolvedCUDAExecutionPolicy)
        _record_execution!(:cuda_strong_strong_launch, CUDABackend,
            (threads=256, blocks=256, requested_blocks=:none,
             items=Int(nitems), resolved_by=:no_active_policy))
        return (threads=256, blocks=256)
    end
    blocks = max(_cuda_resolve_coverage_blocks(policy, nitems), 1)
    _record_execution!(:cuda_strong_strong_launch, CUDABackend,
        (threads=policy.threads, blocks=blocks, requested_blocks=policy.blocks,
         items=Int(nitems), resolved_by=_cuda_blocks_resolved_by(policy)))
    return (threads=policy.threads, blocks=blocks)
end

"""Activate allocation-time side effects associated with an execution policy."""
activate_policy!(policy::AbstractExecutionPolicy) = policy
function activate_policy!(policy::CUDAExecutionPolicy)
    device = policy.device
    device === nothing && return policy
    @isdefined(_HAS_CUDA) && _HAS_CUDA || error("CUDA policy requires CUDA.jl to be available.")
    CUDA.device!(device)
    return policy
end

_turn_value_buffer_meta(backend) =
    ConfigurationOptionMeta(Union{Int,Symbol}, 0, _TURN_VALUE_BUFFER_MEANING;
                            supported_backends=(backend,), consumer=:turn_values)

const _CPU_POLICY_OPTION_SCHEMA = (
    threads=ConfigurationOptionMeta(Union{Int,Symbol}, :auto,
        "Number of Octopus logical workers in Julia's default thread pool.";
        supported_backends=(CPUThreadsBackend,), consumer=:cpu_logical_workers),
    turn_value_buffer=_turn_value_buffer_meta(CPUThreadsBackend),
)

const _MULTI_PROCESS_POLICY_OPTION_SCHEMA = (
    threads=ConfigurationOptionMeta(Union{Int,Symbol}, :auto,
        "Number of Octopus logical workers per rank, in Julia's default thread pool.";
        supported_backends=(CPUThreadsBackend,), consumer=:cpu_logical_workers),
    ranks=ConfigurationOptionMeta(Union{Int,Symbol}, :auto,
        "Required MPI rank count; :auto accepts the communicator the launcher \
         provided. Read back from the communicator at execution, never assumed.";
        supported_backends=(CPUThreadsBackend,),
        consumer=:multi_process_communicator),
    shard=ConfigurationOptionMeta(Symbol, :chunk_aligned,
        "How the beam is cut into rank shards. :chunk_aligned gives every rank \
         whole reduction chunks, so every cross-rank fold is the single-process \
         sum bit for bit, and refuses a rank count that does not divide the 64 \
         chunks. :balanced accepts any rank count: the aligned rule where the \
         count divides the chunks, else equal contiguous ranges with a \
         rank-ordered fold, repeatable at a fixed rank count and within the \
         CPU/CUDA parity tolerance of a single process. The receipt records the \
         rule requested and the alignment in force.";
        supported_backends=(CPUThreadsBackend,),
        consumer=:multi_process_communicator),
    turn_value_buffer=_turn_value_buffer_meta(CPUThreadsBackend),
)

const _CUDA_POLICY_OPTION_SCHEMA = (
    device=ConfigurationOptionMeta(Union{Nothing,Int}, nothing,
        "CUDA device index; nothing resolves from particle storage.";
        supported_backends=(CUDABackend,), consumer=:cuda_device),
    threads=ConfigurationOptionMeta(Int, 256,
        "Threads per block for fused CUDA tracking AND for the strong-strong \
         CUDA kernels; both consume this value.";
        supported_backends=(CUDABackend,), consumer=:cuda_fused_launch),
    blocks=ConfigurationOptionMeta(Union{Int,Symbol}, :auto,
        "Blocks per launch. TWO consumers resolve :auto by different rules: \
         the fused tracker (:cuda_fused_launch) uses occupancy and particle \
         coverage, while the strong-strong kernels \
         (:cuda_strong_strong_launch) use particle coverage capped at 256 \
         blocks, and fall back to a fixed 256 when no CUDA policy is in scope. \
         The receipts carry `resolved_by` so which rule ran is observable. \
         `consumer` below names only the fused tracker because the field holds \
         ONE symbol; the second consumer is observable through its own \
         :cuda_strong_strong_launch receipt.";
        supported_backends=(CUDABackend,), dependencies=(:threads,),
        consumer=:cuda_fused_launch),
    segments=ConfigurationOptionMeta(Union{Symbol,AbstractLineSegments}, :auto,
        "How a line is cut into fused CUDA kernels (docs/design/gpu_line_segments.md): \
         :auto (one kernel when the compiled line fits the device's kernel-parameter \
         limit, today's route bit for bit, else the fewest fitting segments), \
         MaxSegment(elements = n) or MaxSegment(bytes = b) (size rules applied at the \
         launch), SegmentCuts(...) and SubLines(...) (resolved against a TrackingTask's \
         placements; refused by name on a bare track! and a StrongStrongTask). The \
         :cuda_fused_launch receipt records the rule, the segment starts and bytes, the \
         fixed bytes and the limit; a split's rounding against one kernel is one measured \
         class per precision (_cuda_split_bound).";
        supported_backends=(CUDABackend,), consumer=:cuda_fused_launch),
    turn_value_buffer=_turn_value_buffer_meta(CUDABackend),
)

"""
    policy_option_schema(policy_or_type) -> NamedTuple

Declared metadata (`ConfigurationOptionMeta`) for a policy's public options:
type, default, meaning, category, and the runtime consumer each option must
reach. `validate_configuration_metadata()` pins these against the
constructors.
"""
policy_option_schema(::Type{CPUThreadsExecutionPolicy}) = _CPU_POLICY_OPTION_SCHEMA
policy_option_schema(::CPUThreadsExecutionPolicy) = _CPU_POLICY_OPTION_SCHEMA
policy_option_schema(::Type{MultiProcessExecutionPolicy}) = _MULTI_PROCESS_POLICY_OPTION_SCHEMA
policy_option_schema(::MultiProcessExecutionPolicy) = _MULTI_PROCESS_POLICY_OPTION_SCHEMA
policy_option_schema(::Type{CUDAExecutionPolicy}) = _CUDA_POLICY_OPTION_SCHEMA
policy_option_schema(::CUDAExecutionPolicy) = _CUDA_POLICY_OPTION_SCHEMA
policy_option_schema(::Type{PlaceholderPolicy}) = NamedTuple()
policy_option_schema(::PlaceholderPolicy) = NamedTuple()

# Storage validation alone knows neither the window length nor the plans.
_turn_value_buffer_entry(policy) =
    ConfigurationEntry(:turn_value_buffer, _turn_value_buffer(policy), nothing, :unresolved,
        "Resolved per execution window from the active turn-value plans. Inactive without a plan.",
        :turn_values)

"""
    configuration_report(object[, storage...])

Return structured `ConfigurationEntry` values for a policy, solver, slicing
configuration, task, schedule, observer, or diagnostics object. Each entry
separates the requested value from its resolved value and reports its status,
one of [`CONFIGURATION_STATUSES`](@ref). Execution audits provide the separate
evidence that a resolved value reached its concrete consumer.

This list used to be prose -- "resolved, inherited, inactive, library-managed,
deprecated, or still awaiting runtime information" -- and two sixths of it were
wrong: there is no `:library_managed` status anywhere in the codebase, and
"inactive" is two distinct symbols, `:inactive_backend` and
`:inactive_dependency`, neither of them `:inactive` (2026-08-05_b audit, U12-12).
A hand-copied vocabulary with nothing checking it is the drift shape Measured
Lesson 4 names, so it is a constant now and the suite pins it against what the
source actually constructs.
"""
function configuration_report(policy::CPUThreadsExecutionPolicy)
    resolved = _resolved_cpu_threads(policy)
    return (
        ConfigurationEntry(:threads, policy.threads, resolved, :resolved,
            policy.threads === :auto ? "inherited from Julia's default thread pool" :
                                       "explicit logical-worker count",
            :cpu_logical_workers),
        _turn_value_buffer_entry(policy),
    )
end

function configuration_report(policy::MultiProcessExecutionPolicy)
    resolved_threads = _resolved_cpu_threads(_composed_cpu_policy(policy))
    return (
        ConfigurationEntry(:threads, policy.threads, resolved_threads, :resolved,
            policy.threads === :auto ? "inherited from Julia's default thread pool" :
                                       "explicit logical-worker count, per rank",
            :cpu_logical_workers),
        # `:unresolved`, and it stays `:unresolved` in this report however the
        # policy was constructed: the rank count in force is the
        # COMMUNICATOR's, read at activation, and a report that resolved it
        # from the field would be reporting the request as though it were the
        # answer.
        ConfigurationEntry(:ranks, policy.ranks, policy.ranks, :unresolved,
            policy.ranks === :auto ?
                "read from the MPI communicator at execution" :
                "checked against the MPI communicator at execution",
            :multi_process_communicator),
        # The rule requested; whether the shards in force are chunk-aligned
        # depends on the communicator's rank count, read at activation.
        ConfigurationEntry(:shard, policy.shard, policy.shard, :unresolved,
            policy.shard === :chunk_aligned ?
                "whole reduction chunks per rank; a rank count that does not divide them is refused" :
                "the aligned rule where the rank count divides the chunks, else balanced contiguous ranges (alignment in force recorded at execution)",
            :multi_process_communicator),
        _turn_value_buffer_entry(policy),
    )
end

function configuration_report(policy::CUDAExecutionPolicy)
    return (
        ConfigurationEntry(:device, policy.device, policy.device, :unresolved,
            policy.device === nothing ? "resolved from CUDA particle storage at execution" :
                                        "validated against CUDA particle storage at execution",
            :cuda_device),
        ConfigurationEntry(:threads, policy.launch.threads, policy.launch.threads, :resolved,
            "explicit fused CUDA thread count", :cuda_fused_launch),
        ConfigurationEntry(:blocks, policy.launch.blocks, policy.launch.blocks,
            policy.launch.blocks === :auto ? :unresolved : :resolved,
            policy.launch.blocks === :auto ? "resolved from kernel occupancy and particle coverage" :
                                             "explicit fused CUDA block count",
            :cuda_fused_launch),
        _segments_configuration_entry(policy.launch.segments, policy.launch.segments),
        _turn_value_buffer_entry(policy),
    )
end
configuration_report(::PlaceholderPolicy) = ()

# The `segments` row of a CUDA policy's report (both `configuration_report` methods): `:auto` is
# resolved at each launch from the line it receives; an explicit form is what the launch or the
# task's plan applies.
_segments_configuration_entry(requested, resolved) =
    ConfigurationEntry(:segments, requested, resolved, requested === :auto ? :unresolved : :resolved,
        requested === :auto ? "one kernel when the line fits the kernel-parameter limit, else the fewest fitting segments, resolved at each launch" :
        _explicit_segments(requested) ? "cuts resolved against a TrackingTask's placements at its compile (refused on a bare track! and a StrongStrongTask)" :
                                        "a size rule applied at each fused launch",
        :cuda_fused_launch)

description(::Type{PlaceholderPolicy}) = "Placeholder policy with no executable backend."
description(::Type{CPUThreadsExecutionPolicy}) = "Runs with a bounded number of CPU logical workers."
description(::Type{MultiProcessExecutionPolicy}) = "Runs one process per MPI rank, each with a bounded number of CPU logical workers."
description(::Type{CUDAExecutionPolicy}) = "Runs CUDA kernels with backend-specific launch configuration."
