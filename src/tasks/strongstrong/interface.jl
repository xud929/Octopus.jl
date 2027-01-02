export AbstractPoissonSolver, LongitudinalSlicing, longitudinal_slices,
       slicing_option_schema,
       gaussian_slice_centers, collision_pair_batches,
       GaussianPoissonSolver, PICPoissonSolver,
       CUDAPICLaunchConfig, cuda_pic_launch_option_schema,
       SolverOptionMeta, solver_option_schema, solver_configuration, solver_help,
       StrongStrongGaussianPoissonSolver, StrongStrongCollision,
       StrongStrongDiagnostics, DiagnosticsOptionMeta, diagnostics_option_schema,
       diagnostics_help, StrongStrongTask, strong_strong_task_option_schema,
       turn_timings, max_turn_timings, run_communicator,
       pic_phase_timings, diagnostic_summary, collide!

"""
    AbstractPoissonSolver

Interface for live-beam beam-beam solvers used by `StrongStrongTask`. A solver
advances two `Beam` objects at one collision point and returns a luminosity
estimate:

```julia
collide!(solver, beam1, beam2, backend) -> luminosity
```

Concrete solvers: `GaussianPoissonSolver` (sliced soft-Gaussian / Bassetti-
Erskine), `PICPoissonSolver` (grid particle-in-cell), `SpectralPoissonSolver`
(Dirichlet-box sine series), and `GaussianPICPoissonSolver` (Gaussian-subtracted
PIC hybrid). All support the CPU and, except where noted, the CUDA backend.

# Unified constructor interface

Every solver shares the same keyword for a given role, so a keyword means the
same thing across solvers. Solver-specific numerics use their own keywords,
documented on each solver's docstring and discoverable with `solver_help(T)`.

Shared by **all** solvers:

- `kbb1`, `kbb2`: optional physical beam-1/beam-2 kick-scale overrides (same
  convention as `ThinStrongBeam`). `nothing` derives them from each beam's
  reference and population (`beam.reference`, `beam.npart`, read in the
  coordinate type; API migration stage 4).
- `luminosity_scale`: optional luminosity-normalization override.
- `slicing::LongitudinalSlicing` (and `slicing1` / `slicing2` per-beam
  overrides): longitudinal slicing configuration.
- `longitudinal_kick::Bool`: apply the synchro-beam potential-difference `pz`
  kick and virtual-drift terms (`true`), or a transverse-only map (`false`).

All three scale overrides (`kbb1`, `kbb2`, `luminosity_scale`) are checked
when converted. A finite nonzero scale that overflows or rounds to zero
in the solver's type is refused by name.

Shared where the role applies:

- `grid::Tuple{Int,Int}` — transverse mesh `(Nx, Ny)`, for the mesh-based solvers
  (`PICPoissonSolver`, `SpectralPoissonSolver`, `GaussianPICPoissonSolver`);
  the soft-Gaussian solver is grid-free and has no `grid`.
- `batch_mode::Symbol` — slice-pair scheduling, `:sequential` (one pair at a
  time in collision-time order) or `:wavefront` (conflict-free batches from
  `collision_pair_batches`, the default). Every solver takes it, and every
  route that reads it records a `<solver>_pair_schedule` receipt whose
  `batch_mode` is the schedule that RAN -- a literal from the branch that
  executed -- beside the request in `requested` (2026-09-04: one keyword, one
  meaning). Where it acts: `GaussianPoissonSolver` on both backends;
  `PICPoissonSolver` and `GaussianPICPoissonSolver` on both backends, except
  that `interaction_grid=:source_slice` cannot batch whatever is asked (its
  mesh is a union over the partner beam taken at first use, so `_pic_batchable`
  keeps it sequential and the configuration report marks the option inactive);
  and `SpectralPoissonSolver` on the CPU 6D path only -- its transverse-only
  map is order-free, and its CUDA route solves each pair through one workspace
  with no batched field solve, so the device always runs in collision-time
  order and the schema declares the option CPU-only. Wherever a schedule is
  batched it reproduces the sequential one BIT FOR BIT: a batch never repeats
  a beam-1 or a beam-2 slice, so each slice still meets its partners in
  collision-time order, and the luminosity folds by position in that order
  rather than by arrival.
- `luminosity_schedule` — every solver takes it; skipped turns still apply
  the beam-beam kicks, return `NaN`, and leave no row in the artifact's
  luminosity channel. For the solvers where luminosity is a separable cost
  (`PICPoissonSolver`, `GaussianPICPoissonSolver`, `SpectralPoissonSolver`)
  the schedule also skips the evaluation itself. For `GaussianPoissonSolver`
  it gates REPORTING only: its luminosity is a by-product of the per-particle
  kick (the Gaussian density factor is already needed for the `pz` term,
  measured at 0% of the kick loop), so unscheduled turns still compute the
  value — there is nothing to save, only rows to suppress. (It gained the
  keyword 2026-08-19: the artifact made the schedule mean "which turns get a
  row", and that half applies to every solver.)

Branch flags that select a numerical variant are named by their role and are
solver-local, e.g. `deposit_method` (`:CIC`/`:TSC`), `green_type`
(`:integrated`/`:standard`), and `green_cache` for PIC; `method`
(`:grid`/`:grid_free`) and `field_precision` (`:double`/`:single`) for spectral.

Inspect and compare any solver's resolved configuration with `solver_help`,
`solver_option_schema`, and `solver_configuration`.
"""
abstract type AbstractPoissonSolver <: AbstractOctopusObject end

const _CUDA_PIC_LAUNCH_FAMILIES = (
    :gather_scatter, :deposition, :kick, :field, :spectral, :green, :luminosity,
)

"""
    CUDAPICLaunchConfig(; gather_scatter_threads=nothing,
                         deposition_threads=nothing, kick_threads=nothing,
                         field_threads=nothing, spectral_threads=nothing,
                         green_threads=nothing, luminosity_threads=nothing)

Optional CUDA-only PIC launch overrides. `nothing` inherits the thread count
from `CUDAExecutionPolicy`. PIC block counts remain derived from the particle,
grid, spectral, or reduction topology. Luminosity threads must be a power of
two because the current overlap kernel uses a tree reduction. Every other
family accepts any count in 1:1024: the wavefront bounds reductions that
`field_threads` also feeds are correct for a partial last warp (2026-10-18
audit, F-1), and a count a register-heavy kernel cannot launch at is reduced
by `_cuda_launch_capped!` with a `:cuda_strong_strong_thread_cap` receipt
rather than failing at run time (F-2).

**Applies only through a `StrongStrongTask`.** The resolved configuration is
installed as a scoped value by `execute!`; a bare
`collide!(solver, beam1, beam2, CUDABackend)` installs nothing, so
`_cuda_pic_threads` falls back to a fixed 256 for every family and this whole
object is inert on that path. That is a property of where the resolution happens,
not a bug, but it was silent until the 2026-08-03 part 5 audit — attaching a
config and calling `collide!` directly produced **zero** `:cuda_pic_launch`
receipts while the same solver through a task produced twelve. `collide!` now
warns rather than discarding it quietly.
"""
struct CUDAPICLaunchConfig <: AbstractOctopusObject
    gather_scatter_threads::Union{Nothing,Int}
    deposition_threads::Union{Nothing,Int}
    kick_threads::Union{Nothing,Int}
    field_threads::Union{Nothing,Int}
    spectral_threads::Union{Nothing,Int}
    green_threads::Union{Nothing,Int}
    luminosity_threads::Union{Nothing,Int}
end

function CUDAPICLaunchConfig(; gather_scatter_threads=nothing,
                             deposition_threads=nothing,
                             kick_threads=nothing,
                             field_threads=nothing,
                             spectral_threads=nothing,
                             green_threads=nothing,
                             luminosity_threads=nothing)
    values = map(
        value -> value === nothing ? nothing : Int(value),
        (gather_scatter_threads, deposition_threads, kick_threads, field_threads,
         spectral_threads, green_threads, luminosity_threads),
    )
    all(value -> value === nothing || 1 <= value <= 1024, values) ||
        throw(ArgumentError("CUDA PIC thread counts must be nothing or integers in 1:1024"))
    lum = values[7]
    lum === nothing || ispow2(lum) || throw(ArgumentError(
        "luminosity_threads must be a power of two for the current tree reduction; got $(lum)"))
    return CUDAPICLaunchConfig(values...)
end

struct ResolvedCUDAPICLaunchConfig
    gather_scatter::Int
    deposition::Int
    kick::Int
    field::Int
    spectral::Int
    green::Int
    luminosity::Int
end

const _CUDA_PIC_LAUNCH_OPTION_SCHEMA = (
    gather_scatter_threads=ConfigurationOptionMeta(Union{Nothing,Int}, nothing,
        "Threads for slice gather/scatter and mask-index construction.";
        supported_backends=(CUDABackend,), consumer=:cuda_pic_launch),
    deposition_threads=ConfigurationOptionMeta(Union{Nothing,Int}, nothing,
        "Threads for particle-to-grid deposition.";
        supported_backends=(CUDABackend,), consumer=:cuda_pic_launch),
    kick_threads=ConfigurationOptionMeta(Union{Nothing,Int}, nothing,
        "Threads for field interpolation and particle kicks.";
        supported_backends=(CUDABackend,), consumer=:cuda_pic_launch),
    field_threads=ConfigurationOptionMeta(Union{Nothing,Int}, nothing,
        "Threads for transverse field derivatives and the wavefront interaction-bounds reductions.";
        supported_backends=(CUDABackend,), consumer=:cuda_pic_launch),
    spectral_threads=ConfigurationOptionMeta(Union{Nothing,Int}, nothing,
        "Threads for Octopus spectral multiply kernels; cuFFT remains library-managed.";
        supported_backends=(CUDABackend,), consumer=:cuda_pic_launch),
    green_threads=ConfigurationOptionMeta(Union{Nothing,Int}, nothing,
        "Threads for Green-kernel construction.";
        supported_backends=(CUDABackend,), consumer=:cuda_pic_launch),
    luminosity_threads=ConfigurationOptionMeta(Union{Nothing,Int}, nothing,
        "Power-of-two thread count for luminosity deposition/reduction.";
        supported_backends=(CUDABackend,), consumer=:cuda_pic_launch),
)

"""
    cuda_pic_launch_option_schema([config_or_type])

The `CUDAPICLaunchConfig` fields as a `NamedTuple` of
`ConfigurationOptionMeta`. Consumed by `configuration_report` and checked by
`validate_configuration_metadata()`.
"""
function cuda_pic_launch_option_schema end

cuda_pic_launch_option_schema(::Type{CUDAPICLaunchConfig}=CUDAPICLaunchConfig) =
    _CUDA_PIC_LAUNCH_OPTION_SCHEMA
cuda_pic_launch_option_schema(::CUDAPICLaunchConfig) = _CUDA_PIC_LAUNCH_OPTION_SCHEMA

function configuration_report(config::CUDAPICLaunchConfig,
                              policy::CUDAExecutionPolicy=CUDAExecutionPolicy())
    return Tuple(ConfigurationEntry(name, getproperty(config, name),
        something(getproperty(config, name), policy.launch.threads),
        getproperty(config, name) === nothing ? :inherited : :resolved,
        getproperty(config, name) === nothing ? "inherited from CUDAExecutionPolicy" :
                                               "explicit CUDA PIC override",
        meta.consumer) for (name, meta) in pairs(cuda_pic_launch_option_schema(config)))
end

const _ACTIVE_CUDA_PIC_LAUNCH_CONFIG = Base.ScopedValues.ScopedValue{Any}(nothing)

function _cuda_pic_configuration(solver)
    configs = solver.backend_configurations
    matches = filter(config -> config isa CUDAPICLaunchConfig, configs)
    length(matches) <= 1 || throw(ArgumentError(
        "PICPoissonSolver accepts at most one CUDAPICLaunchConfig"))
    return isempty(matches) ? nothing : first(matches)
end

function _resolve_cuda_pic_configuration(solver, policy::ResolvedCUDAExecutionPolicy)
    config = _cuda_pic_configuration(solver)
    value(field) = config === nothing ? nothing : getproperty(config, field)
    inherited(field) = something(value(field), policy.threads)
    resolved = ResolvedCUDAPICLaunchConfig(
        inherited(:gather_scatter_threads), inherited(:deposition_threads),
        inherited(:kick_threads), inherited(:field_threads),
        inherited(:spectral_threads), inherited(:green_threads),
        inherited(:luminosity_threads),
    )
    ispow2(resolved.luminosity) || throw(ArgumentError(
        "resolved luminosity threads must be a power of two; got $(resolved.luminosity). " *
        "Set CUDAPICLaunchConfig(luminosity_threads=...) when the generic CUDA thread count is not a power of two."))
    device = CUDA.CuDevice(policy.device)
    max_threads = CUDA.attribute(device, CUDA.DEVICE_ATTRIBUTE_MAX_THREADS_PER_BLOCK)
    for family in _CUDA_PIC_LAUNCH_FAMILIES
        threads = getproperty(resolved, family)
        threads <= max_threads || throw(ArgumentError(
            "CUDA PIC $(family) threads $(threads) exceed device $(policy.device) maximum $(max_threads)"))
    end
    return resolved
end

"""
    _pic_launch_solver(solver) -> PICPoissonSolver or nothing

The PIC solver that owns `backend_configurations` for `solver`, or `nothing`
when the solver has no CUDA PIC launch surface.

Dispatch, not `isa`: a solver may *compose* a `PICPoissonSolver` rather than
subtype it, and `GaussianPICPoissonSolver` does exactly that while reaching the
same `_cuda_pic_threads` consumers in `gaussian_pic_cuda.jl`. An `isa` test here
silently dropped its launch configuration and its inherited policy thread count.
The composing method is defined beside the composing type in `gaussian_pic.jl`,
and the `PICPoissonSolver` method below its own definition.
"""
_pic_launch_solver(::AbstractPoissonSolver) = nothing

function _with_solver_execution_configuration(f::F, solver, policy) where {F}
    launch_solver = _pic_launch_solver(solver)
    if launch_solver !== nothing && policy isa ResolvedCUDAExecutionPolicy
        resolved = _resolve_cuda_pic_configuration(launch_solver, policy)
        return Base.ScopedValues.with(_ACTIVE_CUDA_PIC_LAUNCH_CONFIG => resolved) do
            f()
        end
    end
    if launch_solver !== nothing && !isempty(launch_solver.backend_configurations)
        _record_execution!(:cuda_pic_configuration, backend_type(policy),
                           (status=:inactive_backend,))
    end
    return f()
end

"""
    _warn_inactive_pic_launch_config(solver)

Warn when a solver carries a `CUDAPICLaunchConfig` on a code path that cannot
install it.

`_with_solver_execution_configuration` installs the resolved configuration as a
scoped value, and its only caller is the `StrongStrongTask` path. A bare
`collide!(solver, beam1, beam2, CUDABackend)` therefore never installs anything,
and `_cuda_pic_threads` returns its fixed fallback for every family — so the
user's launch overrides, *and* the device `MAX_THREADS_PER_BLOCK` validation that
`_resolve_cuda_pic_configuration` performs, are both skipped.

Measured: a solver carrying `CUDAPICLaunchConfig(kick_threads=64,
deposition_threads=64, field_threads=64)` produced **0** `:cuda_pic_launch`
receipts through a bare `collide!` and **12** (threads {64, 128}) through a task.

This is the same class as audit part 2's S1 — a public tuning surface that
silently does nothing — and `AGENTS.md` is explicit that a silently ignored
non-default request is not acceptable. The path cannot simply honour the
configuration, because resolution needs a `ResolvedCUDAExecutionPolicy` to
inherit from and a bare `collide!` has no policy at all; inventing a default
would be a design change, not an audit fix. So it is made loud instead, matching
how `_with_solver_execution_configuration` already records `:inactive_backend`
for the mirror case.
"""
function _warn_inactive_pic_launch_config(solver)
    launch_solver = _pic_launch_solver(solver)
    launch_solver === nothing && return nothing
    isempty(launch_solver.backend_configurations) && return nothing
    _ACTIVE_CUDA_PIC_LAUNCH_CONFIG[] isa ResolvedCUDAPICLaunchConfig && return nothing
    _record_execution!(:cuda_pic_configuration, CUDABackend, (status=:inactive_path,))
    @warn """
    CUDAPICLaunchConfig ignored: a bare `collide!` cannot install a resolved launch \
    configuration, so every PIC launch family falls back to its default thread count \
    and the device max-threads validation is skipped. Run through a StrongStrongTask \
    (`execute!`) for the configuration to take effect.""" maxlog = 1
    return nothing
end

function _cuda_pic_threads(family::Symbol)
    family in _CUDA_PIC_LAUNCH_FAMILIES || throw(ArgumentError(
        "unknown CUDA PIC launch family $(family)"))
    config = _ACTIVE_CUDA_PIC_LAUNCH_CONFIG[]
    config isa ResolvedCUDAPICLaunchConfig || return 256
    threads = getproperty(config, family)
    _record_execution!(:cuda_pic_launch, CUDABackend, (family=family, threads=threads))
    return threads
end

"""
    StrongStrongDiagnostics(; record_turn_times=false, memory_log_every=0,
                              pic_timing=false, pic_timing_detail=false,
                              cache_stats=false, nvtx=false)

Explicit diagnostic and profiling configuration for `StrongStrongTask`.
Detailed PIC timing synchronizes CUDA subphases and can perturb throughput;
leave it disabled for production timing. `memory_log_every=0` disables memory
logging. These options observe execution and must not change tracking results.
"""
struct StrongStrongDiagnostics <: AbstractOctopusObject
    record_turn_times::Bool
    memory_log_every::Int
    pic_timing::Bool
    pic_timing_detail::Bool
    cache_stats::Bool
    nvtx::Bool
end

function StrongStrongDiagnostics(; record_turn_times=false,
                                 memory_log_every::Integer=0,
                                 pic_timing=false,
                                 pic_timing_detail=false,
                                 cache_stats=false,
                                 nvtx=false)
    # The five switches are refused by name unless Bool (`_require_bool`; a `::Bool` annotation
    # answers Julia 1.12's unnamed "non-boolean used in boolean context").
    _require_bool("StrongStrongDiagnostics", :record_turn_times, record_turn_times)
    _require_bool("StrongStrongDiagnostics", :pic_timing, pic_timing)
    _require_bool("StrongStrongDiagnostics", :pic_timing_detail, pic_timing_detail)
    _require_bool("StrongStrongDiagnostics", :cache_stats, cache_stats)
    _require_bool("StrongStrongDiagnostics", :nvtx, nvtx)
    memory_log_every >= 0 || throw(ArgumentError("memory_log_every must be nonnegative"))
    return StrongStrongDiagnostics(record_turn_times, Int(memory_log_every), pic_timing,
                                   pic_timing_detail, cache_stats, nvtx)
end

"""Structured metadata for one `StrongStrongDiagnostics` option."""
struct DiagnosticsOptionMeta
    option_type::Any
    default::Any
    meaning::String
    supported_backends::Tuple
    perturbs_timing::Bool
    consumer::Symbol
end

DiagnosticsOptionMeta(option_type, default, meaning;
                      supported_backends=(CPUThreadsBackend, CUDABackend),
                      perturbs_timing=false, consumer=:strong_strong_diagnostics) =
    DiagnosticsOptionMeta(option_type, default, String(meaning), Tuple(supported_backends),
                          _require_bool("DiagnosticsOptionMeta", :perturbs_timing, perturbs_timing), Symbol(consumer))

const _STRONG_STRONG_DIAGNOSTICS_OPTION_SCHEMA = (
    record_turn_times=DiagnosticsOptionMeta(Bool, false,
        "Synchronize at complete-turn boundaries and record wall-clock seconds."; perturbs_timing=true),
    memory_log_every=DiagnosticsOptionMeta(Int, 0,
        "Print CUDA allocator state every N turns; zero disables logging.";
        supported_backends=(CUDABackend,), perturbs_timing=true),
    pic_timing=DiagnosticsOptionMeta(Bool, false,
        "Collect and print CUDA PIC phase timing records.";
        supported_backends=(CUDABackend,), perturbs_timing=true),
    pic_timing_detail=DiagnosticsOptionMeta(Bool, false,
        "Synchronize CUDA PIC subphases for an additive detailed breakdown.";
        supported_backends=(CUDABackend,), perturbs_timing=true),
    cache_stats=DiagnosticsOptionMeta(Bool, false,
        "Print PIC Green-cache reuse and rebuild counters."),
    nvtx=DiagnosticsOptionMeta(Bool, false,
        "Emit CUDA NVTX ranges for external profilers.";
        supported_backends=(CUDABackend,), perturbs_timing=true),
)

"""Return structured metadata for every `StrongStrongDiagnostics` option."""
diagnostics_option_schema(::Type{StrongStrongDiagnostics}=StrongStrongDiagnostics) =
    _STRONG_STRONG_DIAGNOSTICS_OPTION_SCHEMA
diagnostics_option_schema(::StrongStrongDiagnostics) = _STRONG_STRONG_DIAGNOSTICS_OPTION_SCHEMA

"""Print discoverable help for `StrongStrongDiagnostics` options."""
function diagnostics_help(; io::IO=stdout)
    println(io, "StrongStrongDiagnostics options:")
    for (name, meta) in pairs(diagnostics_option_schema())
        backends = join(string.(meta.supported_backends), ", ")
        println(io, "  - ", name, "::", meta.option_type, " = ", repr(meta.default))
        println(io, "      ", meta.meaning)
        println(io, "      backends=", backends, "; perturbs_timing=", meta.perturbs_timing,
                "; consumer=", meta.consumer)
    end
    return nothing
end
diagnostics_help(io::IO) = diagnostics_help(; io)

const _DEFAULT_STRONG_STRONG_DIAGNOSTICS = StrongStrongDiagnostics()
const _ACTIVE_STRONG_STRONG_DIAGNOSTICS = Base.ScopedValues.ScopedValue(_DEFAULT_STRONG_STRONG_DIAGNOSTICS)
const _ACTIVE_PIC_PHASE_TIMING_SINK = Base.ScopedValues.ScopedValue{Any}(nothing)
const _ACTIVE_PIC_TIMING_CONTEXT = Base.ScopedValues.ScopedValue{Any}(nothing)
# Per-slice-pair luminosity trace, populated on BOTH backends by every route
# that computes luminosity:
#
#   CPU   the push sits in the single collision loop that serves every
#         configuration (and its gpic twin in `gaussian_pic.jl`).
#   CUDA  every route pushes through `_cuda_pic_push_pair_luminosity!` --
#         sequential sync/node, the async pair route, the batched-FFT pair
#         route, the non-indexed and indexed wavefront routes, and the gpic
#         sequential/wavefront/indexed twins. Until 2026-08-07 only the
#         fully-indexed wavefront sub-route pushed (2026-08-05_b, U1-1:
#         0 records on `cuda_indexed_wavefront=false`, `wavefront_fft=false`
#         and `cuda_async=false`, against 16 on every CPU route), which made
#         `StrongStrongPICBackendConsistencyContract` fail honestly at
#         `batch_mode=:sequential`. A new CUDA route must call the helper
#         wherever it resolves a per-pair value; the helper warns rather than
#         silently skipping when a route cannot attribute its pair.
#
# `StrongStrongPICBackendConsistencyContract` still decides whether a trace was
# expected from what the CPU reference produced, never from `batch_mode`: that
# stays the honest criterion even now that every route reports, because it is
# the one that cannot be fooled by a future route regressing to silence.
const _ACTIVE_PIC_LUMINOSITY_PAIR_SINK = Base.ScopedValues.ScopedValue{Any}(nothing)

"""
    _PICMeshCellRecord()

The cells one collision's PIC field solves actually ran on over one `execute!`
window (plan step 7, the owner's answer 14: the cross-turn Green cache solves
on a grown mesh, cells about 1.35x the request at the default
`green_cache_growth = 0.25`, and the run artifact records the effective cell).
Accumulated by `_pic_record_mesh_cell!` where each route settles the mesh pair
a solve uses (the CPU `_pic_cached_green!` and `_pic_node_mesh`, the CUDA
`_cuda_pic_cached_green_prep!`, `_cuda_pic_node_mesh!` and the uncached
branches beside them), from the request and the mesh returned: `solves` (mesh
settlements, one per slice pair and direction on `:slice_pair` and
`:source_slice`, one per node and direction on `:node`), `cached` (those whose
mesh the Green cache decided, a hit or a fresh grown entry), and per axis the
sums of the requested cell, the effective cell and their ratio, with the
ratio's minimum and maximum -- each kept per DIRECTION, by the beam whose
charge the mesh is solved from (`source_beam` 1: beam 1's charge acting on
beam 2; 2: the reverse; the owner's answer 5 of 2026-12-08, plan step 8: for
strongly asymmetric beams the two directions' meshes differ). Written as one
`/pic_mesh_cells` row per collision label and direction at the window's end
(`_record_strong_strong_mesh_cells!`). The lock guards concurrent pair
workers; the record is task state, kept in `task.runtime_cache` under
`(:pic_mesh_cells, label)` and replaced at every window's start. CPU slice
pairs stage their six summands by collision position. The lock alone cannot
make floating-point addition independent of the order workers finish.
"""
mutable struct _PICMeshCellRecord
    lock::ReentrantLock
    solves::Vector{Int}           # per source beam (1, 2)
    cached::Vector{Int}
    # rows: requested hx, hy; effective hx, hy; ratio x, ratio y -- columns: source beam 1, 2
    sums::Matrix{Float64}
    ratio_min::Matrix{Float64}    # rows: axis x, y -- columns: source beam 1, 2
    ratio_max::Matrix{Float64}
    pair_pos::Union{Nothing,Dict{Tuple{Int,Int},Int}}
    pending::Vector{Union{Nothing,NTuple{6,Float64}}}
end
_PICMeshCellRecord() = _PICMeshCellRecord(ReentrantLock(), zeros(Int, 2), zeros(Int, 2), zeros(6, 2),
                                          fill(Inf, 2, 2), fill(-Inf, 2, 2), nothing,
                                          Union{Nothing,NTuple{6,Float64}}[])

"""The window's mesh-cell record of collision `label` (`_PICMeshCellRecord`), read by
`_strong_strong_collide!` into `_ACTIVE_PIC_MESH_CELL_SINK`; `nothing` when the task
has no artifact or the window opened none."""
_pic_mesh_cell_sink(task, label::Symbol) =
    task.artifact === nothing ? nothing : get(task.runtime_cache, (:pic_mesh_cells, label), nothing)

"""Where the PIC routes record the mesh each solve settled on (`_pic_record_mesh_cell!`):
the collision's `_PICMeshCellRecord` inside a task's collide with an artifact, else
`nothing` (one scoped read per settlement, nothing recorded)."""
const _ACTIVE_PIC_MESH_CELL_SINK = Base.ScopedValues.ScopedValue{Any}(nothing)

# Borrow the luminosity loop's pair order for one collision. Each direction
# has its own slot. Empty pairs and meshes owned by another rank leave holes.
function _pic_begin_mesh_pairs!(solver, pair_pos)
    sink = _ACTIVE_PIC_MESH_CELL_SINK[]
    sink === nothing && return nothing
    # Node meshes are recorded during serial prebuild. Source-slice meshes
    # reuse a key across pairs and always run sequentially, as does the
    # unbatched reference. Only wavefront slice pairs can finish out of order.
    (_pic_batching_requested(solver) && !_pic_node_grid_mode(solver)) || return nothing
    rec = sink::_PICMeshCellRecord
    rec.pair_pos = pair_pos
    fill!(resize!(rec.pending, 2 * length(pair_pos)), nothing)
    return rec
end

@inline function _pic_add_mesh_cells!(sums, d, cells)
    for i in eachindex(cells)
        sums[i, d] += cells[i]
    end
end

_pic_finish_mesh_pairs!(::Nothing) = nothing
function _pic_finish_mesh_pairs!(rec::_PICMeshCellRecord)
    # All workers have joined. Fold directly into the running window sums,
    # so crossing a turn boundary leaves the serial addition order intact.
    for (slot, cells) in pairs(rec.pending)
        cells === nothing || _pic_add_mesh_cells!(rec.sums, isodd(slot) ? 1 : 2, cells)
    end
    rec.pair_pos = nothing
    return nothing
end

"""
    _pic_record_mesh_cell!(solver, source_beam, requested_grid, used_grid, cached::Bool, key=nothing)

Record one settled mesh into the active `_PICMeshCellRecord`, under its
direction `source_beam` (1: the mesh is solved from beam 1's charge and kicks
beam 2; 2: the reverse -- every route knows it: the last entry of the CPU
routes' and the CUDA slice-pair routes' cache key `(i, j, d)`, the node
meshes' direction, `prep12`/`prep21` on the CUDA batched routes): the
requested source grid (what the extents asked for) and the grid the solve uses
(the cache's entry, or the request itself when no cache decided), each cell
`width / (nx - 1)`, `height / (ny - 1)` of the solver's grid. `cached` is
whether a Green cache decided the mesh. A no-op without a sink; a direction
other than 1 or 2 under a sink is an internal error (a route that cannot name
its direction). Host code only (the CUDA routes call it on the host, where
they settle the mesh).

A mesh every rank settles alike is counted once, on rank 0
(`_pic_mesh_settled_redundantly`): the recorded counts are then the undivided
run's at every rank count (plan step 7's review, lead R2-7; until then the
per-pair MPI routes recorded `P` times the solves of the same physics).
"""
function _pic_record_mesh_cell!(solver, source_beam::Integer, requested, used, cached::Bool, key=nothing)
    sink = _ACTIVE_PIC_MESH_CELL_SINK[]
    sink === nothing && return nothing
    (source_beam == 1 || source_beam == 2) || error(
        "internal error: a PIC mesh settlement recorded for /pic_mesh_cells names source beam ",
        source_beam, "; every route records the direction it solved (1: beam 1's charge acting on beam 2, ",
        "2: the reverse)")
    _pic_mesh_settled_redundantly(solver) && !_mp_is_root() && return nothing
    nx, ny = solver.grid
    rx = Float64(requested.width) / (nx - 1); ry = Float64(requested.height) / (ny - 1)
    ex = Float64(used.width) / (nx - 1); ey = Float64(used.height) / (ny - 1)
    qx = ex / rx; qy = ey / ry
    rec = sink::_PICMeshCellRecord
    d = Int(source_beam)
    lock(rec.lock)
    try
        cells = (rx, ry, ex, ey, qx, qy)
        positions = rec.pair_pos
        if positions === nothing
            _pic_add_mesh_cells!(rec.sums, d, cells)
        else
            slot = 2 * (positions[(key[1], key[2])] - 1) + d
            rec.pending[slot] === nothing || error("duplicate PIC mesh settlement for pair $key")
            rec.pending[slot] = cells
        end
        rec.solves[d] += 1
        rec.cached[d] += cached
        rec.ratio_min[1, d] = min(rec.ratio_min[1, d], qx); rec.ratio_min[2, d] = min(rec.ratio_min[2, d], qy)
        rec.ratio_max[1, d] = max(rec.ratio_max[1, d], qx); rec.ratio_max[2, d] = max(rec.ratio_max[2, d], qy)
    finally
        unlock(rec.lock)
    end
    return nothing
end

"""
    _pic_cache_key_direction(key) -> 0, 1 or 2

The direction (source beam) a PIC route's cache key names, the key's last
entry (`(i, j, d)` on the slice-pair and source-slice routes, `(i, node, d)`
on the node route); `0` for no key (a bare interaction call outside a task,
where no mesh record is active).
"""
_pic_cache_key_direction(::Nothing) = 0
_pic_cache_key_direction(key::Tuple) = Int(last(key))

"""
    _pic_mesh_settled_redundantly(solver) -> Bool

Whether every rank settles every mesh of this collide: the per-pair divided
routes, `interaction_grid = :node` or `:source_slice` at more than one rank,
where the deposits are all-summed per pair and each rank then solves the
identical field (the meshes come from global extents, so each rank's
settlement, cache decision and cell are the others'). There the solve is
counted on rank 0 alone, as an undivided run counts it. The slice-aligned
`:slice_pair` route (and the Gaussian-PIC hybrid, which runs only it) settles
each mesh on its owner rank alone, so every rank counts its own and the
all-sum is again the undivided count. One rank: never redundant.
"""
_pic_mesh_settled_redundantly(solver) =
    _mp_nranks() > 1 && (_pic_node_grid_mode(solver) || _pic_source_slice_grid(solver))

"""
    _pic_record_uncached_meshes!(solver, prep12, prep21)
    _pic_record_uncached_meshes!(solver, source_beam, prep)

Record settled meshes that no cache decided: each `prep`'s source grid is both
the request and the mesh the solve uses (`_pic_record_mesh_cell!`, `cached =
false`). The pair form takes a slice pair's two directions, `prep12` solved
from beam 1's charge (source beam 1) and `prep21` from beam 2's; the single
form names its direction.
"""
function _pic_record_uncached_meshes!(solver, prep12, prep21)
    _ACTIVE_PIC_MESH_CELL_SINK[] === nothing && return nothing
    _pic_record_mesh_cell!(solver, 1, prep12.source_grid, prep12.source_grid, false)
    _pic_record_mesh_cell!(solver, 2, prep21.source_grid, prep21.source_grid, false)
    return nothing
end
function _pic_record_uncached_meshes!(solver, source_beam::Integer, prep)
    _ACTIVE_PIC_MESH_CELL_SINK[] === nothing && return nothing
    _pic_record_mesh_cell!(solver, source_beam, prep.source_grid, prep.source_grid, false)
    return nothing
end

"""
Worker budget for one `_pic_map_particles` call, or `0` for "the whole pool".

The CPU PIC solver parallelizes at two levels: conflict-free batches of slice
pairs on the outside, and the index-local per-particle maps inside each pair.
Both read the same worker count, so without a budget the inner level multiplies
the outer one and a 64-thread pool gets 600+ runnable tasks.

A scoped value rather than a parameter because the two levels are separated by
`_pic_interaction!`'s whole signature, and threading a worker count through it
would put a scheduling concern into every physics call site. Scoped values are
inherited by spawned tasks, which is exactly the propagation this needs.

It cannot change a result: it only sets how many chunks an index-local map is
split into, and those maps fold nothing (see `_pic_map_particles`).
"""
const _PIC_MAP_WORKER_BUDGET = Base.ScopedValues.ScopedValue{Int}(0)
_strong_strong_diagnostics() = _ACTIVE_STRONG_STRONG_DIAGNOSTICS[]

"""Structured metadata for one public solver constructor option."""
struct SolverOptionMeta
    option_type::Any
    default::Any
    meaning::String
    supported_backends::Tuple
    category::Symbol
    environment_override::Union{Nothing,String}
    dependencies::Tuple{Vararg{Symbol}}
    consumer::Symbol
end

SolverOptionMeta(option_type, default, meaning;
                 supported_backends=(CPUThreadsBackend, CUDABackend),
                 category=:numerical, environment_override=nothing,
                 dependencies=(), consumer=:solver_runtime) =
    SolverOptionMeta(option_type, default, String(meaning), Tuple(supported_backends),
                     Symbol(category), environment_override === nothing ? nothing : String(environment_override),
                     Tuple(Symbol.(dependencies)), Symbol(consumer))

"""Return structured constructor-option metadata for a solver type or instance."""
solver_option_schema(::Type{<:AbstractPoissonSolver}) = NamedTuple()
solver_option_schema(solver::AbstractPoissonSolver) = solver_option_schema(typeof(solver))

"""Return current public option fields, plus solver-specific resolved values,
plus the solver's `numeric_type`, for a solver that has one
(`_solver_numeric_type`): `(type = T, source = :chosen)` for a typed solver,
`(type = :unresolved, source = :derived)` for an untyped one that has not met
beams (its type is the beams', unknown until then), and `(type = T, source =
:derived)` once `_resolve_solver_type` rebuilt it in the beams' type `T`."""
function _solver_configured_values(solver::AbstractPoissonSolver)
    schema = solver_option_schema(solver)
    values = (; (name => getproperty(solver, name) for name in keys(schema))...)
    T = _solver_numeric_type(solver)
    T === nothing && return values
    src = _solver_type_source(solver)
    return merge(values, (numeric_type=src === :untyped ? (type=:unresolved, source=:derived) :
                                       (type=T, source=src),))
end
"""
    solver_configuration(solver::AbstractPoissonSolver)

Current values of the solver's public option fields (the keys of its
`solver_option_schema`), plus solver-specific resolved values, as a
`NamedTuple`. `validate_configuration_metadata()` compares a default-built
solver's values against the schema defaults.
"""
solver_configuration(solver::AbstractPoissonSolver) = _solver_configured_values(solver)

# ---------------------------------------------------------------------------
# One numeric type through a strong-strong collision, the solver's, which may
# be Float32 for Float64 beams (the owner's rules of 2026-12-07 and 2026-12-24,
# docs/design/float32_solver_on_float64_beams.md).
# ---------------------------------------------------------------------------
"""
    _solver_numeric_type(solver) -> Type or nothing
    _solver_type_source(solver) -> :chosen, :untyped or :derived

The numeric type a solver runs in, the first parameter of each in-repo solver
type (`PICPoissonSolver{T}`, `GaussianPoissonSolver{T,D,Coupled,Longitudinal}`,
`SpectralPoissonSolver{T}`, `GaussianPICPoissonSolver{T}`), and where it came
from: `:chosen` by the typed constructor (`PICPoissonSolver{Float32}(; ...)`),
`:untyped` by the untyped one (`PICPoissonSolver(; ...)`, which builds at
`Float64` as a placeholder and takes the beams' type at compile), `:derived`
once `_resolve_solver_type` rebuilt it in the beams' type. A
solver type with no `type_source` field (a user-defined solver) has no numeric
type here (`nothing`) and the rule does not judge it.
"""
_solver_numeric_type(::AbstractPoissonSolver) = nothing
_solver_type_source(solver::AbstractPoissonSolver) =
    hasfield(typeof(solver), :type_source) ? getfield(solver, :type_source) : :chosen

"""
    _with_type_source(solver, source::Symbol) -> solver

The same solver with its `type_source` set (`:chosen`, `:untyped` or `:derived`): the
untyped constructors' last step and `_solver_at_type`'s. The hybrid's method
(gaussian_pic.jl) sets its embedded PIC solver's too.
"""
function _with_type_source(solver::S, source::Symbol) where {S<:AbstractPoissonSolver}
    source in (:chosen, :untyped, :derived) || throw(ArgumentError(
        "internal error: a solver's type_source is :chosen, :untyped or :derived; got $(repr(source))"))
    return S((f === :type_source ? source : getfield(solver, f) for f in fieldnames(S))...)
end

"""
    _resolve_solver_type(solver, beam1, beam2, site) -> solver in the type it runs in

A strong-strong collision runs in ONE numeric type, the solver's, kicks,
moments and luminosity alike. That is the beams' type (`_collide_working_type`)
unless the solver was typed `Float32` for `Float64` beams. The collision then
runs on Float32 copies and the beams receive the change
(`_collide_on_copies`, the owner's rule of 2026-12-24).

- A solver whose numeric type is the beams' is returned as it is.
- An UNTYPED solver (`:untyped`, `PICPoissonSolver(; ...)` and siblings; or an
  already `:derived` one) is rebuilt in the beams' type by `_solver_at_type`,
  every value it was given converted to that type, marked `:derived`; one whose
  placeholder type is already the beams' is the same solver marked `:derived`.
- An explicitly typed `Float32` solver (`:chosen`) meets `Float64` beams as it
  is.
- Any other explicitly typed solver of another type is refused by name. A
  `Float64` solver would add no accuracy to `Float32` beams. The message names
  `site`, the solver, its type, the beams' type and the working remedies.
- A pair of beams of two numeric types (a Float32 beam colliding a Float64
  one) is refused by name before the solver is judged, whatever the solver
  (untyped, typed in either type, or one with no numeric type):
  `_refuse_mixed_beam_pair`, the owner's answer 2 of 2026-12-08 (plan step 8).
  Until then such a pair ran in the two types' promotion under an untyped or a
  matching typed solver.

Every route that pairs a solver with beams goes through here: the task's
preflight (`_refuse_strong_strong_solver_types` before anything moves, then
`_preflight_solver_configurations!`, which hands the turn loop the resolved
solvers), `configuration_report(task, beam1, beam2)`, and every public
`collide!` method (the suite's coverage tripwire walks `methods(collide!)`).
A solver with no numeric type (`_solver_numeric_type` is `nothing`) passes.
"""
function _resolve_solver_type(solver::AbstractPoissonSolver, beam1, beam2, site::AbstractString)
    _refuse_mixed_beam_pair(solver, beam1, beam2, site)
    S = _solver_numeric_type(solver)
    S === nothing && return solver
    B = _collide_working_type(beam1, beam2)
    source = _solver_type_source(solver)
    S === B && return source === :untyped ? _with_type_source(solver, :derived) : solver
    source === :chosen || return _solver_at_type(solver, B, site)
    S === Float32 && B === Float64 && return solver
    name = nameof(typeof(solver))
    # The beams are of one type here (`_refuse_mixed_beam_pair` above): until plan step 8 a mixed pair
    # reached this message with both beams named and their promotion (plan step 7's review, lead R2-1).
    throw(ArgumentError(
        "$(site): the $(name) was constructed with the numeric type $(S) ($(name){$(S)}(; ...)) and " *
        "the beams are $(B): a strong-strong collision runs in the solver's numeric type, and a solver " *
        "wider than the beams adds no accuracy, so only a Float32 solver on Float64 beams may differ from " *
        "them. Construct the solver untyped, $(name)(; ...), which takes the beams' type at compile, or as " *
        "$(name){$(B)}(; ...); or build the beams in $(S)."))
end

"""
    _beam_pair_of_one_type(beam1, beam2) -> Bool
    _refuse_mixed_beam_pair(solver, beam1, beam2, site) -> nothing

The owner's answer 2 of 2026-12-08 (plan step 8; `docs/HANDOFF.md` section 8):
a strong-strong collision runs in ONE numeric type, the beams', so a pair of
beams whose coordinate types differ (a Float32 beam colliding a Float64 one)
is refused by name, whatever the solver -- untyped, typed in either type, or a
solver with no numeric type -- rather than run in the two types' promotion, as
it did until then. The message names `site`, the solver, both beams' types and
the remedy (both beams built in one type). Called first by
`_resolve_solver_type`, so every route that pairs a solver with beams refuses:
the task before policy activation, its guard and storage admission
(`_refuse_strong_strong_solver_types`), its preflight,
`configuration_report(task, beam1, beam2)`, and every public `collide!` method
(their fast test `_solver_in_beams_type` is `false` on a mixed pair).
"""
@inline _beam_pair_of_one_type(beam1, beam2) = eltype(beam1.rep.x) === eltype(beam2.rep.x)
function _refuse_mixed_beam_pair(solver, beam1, beam2, site::AbstractString)
    _beam_pair_of_one_type(beam1, beam2) && return nothing
    b1, b2 = eltype(beam1.rep.x), eltype(beam2.rep.x)
    throw(ArgumentError(
        "$(site): beam 1 is $(b1) and beam 2 is $(b2), and the $(_solver_type_label(solver)) would collide " *
        "them: a strong-strong collision runs in one numeric type, its kicks, moments and luminosity alike, " *
        "so a pair of beams of two numeric types is refused rather than run in their promotion. Build both " *
        "beams in one type: Beam(N, backend, $(b1); ...) for both, or Beam(N, backend, $(b2); ...) for both " *
        "(a beam from coordinates: Beam(Phase6DRep(T.(x), T.(px), T.(y), T.(py), T.(z), T.(pz)), backend; ...))."))
end

"""
    _solver_at_type(solver, T, site) -> the untyped solver rebuilt in T

The untyped solver's options (`solver_option_schema`, the values
`solver_configuration` holds, as the TOML snapshot rebuilds a solver) passed to
the typed keyword constructor `Solver{T}(; ...)`, the result marked `:derived`.
A given value the conversion would change in kind -- finite and nonzero in the
solver, `Inf` or zero in `T` (a `kbb1 = 1e40` on Float32 beams) -- is refused
by name with the option, the value and the remedy, rather than converted
silently. The values were converted to `Float64` at construction; for a
`Float64` or `Float32` given value `T(Float64(v)) == T(v)`, so the conversion
is the given value's.
"""
function _solver_at_type(solver::AbstractPoissonSolver, ::Type{T}, site::AbstractString) where {T}
    schema = solver_option_schema(solver)
    names = keys(schema)
    conf = solver_configuration(solver)
    sname = nameof(typeof(solver))
    for name in names
        _check_solver_value_in_type(sname, name, getproperty(conf, name), T, site)
    end
    kwargs = NamedTuple{names}(map(n -> getproperty(conf, n), names))
    W = Base.typename(typeof(solver)).wrapper
    return _with_type_source(W{T}(; kwargs...), :derived)
end

_check_solver_value_in_type(sname, name, value, ::Type{T}, site) where {T} = nothing
function _check_solver_value_in_type(sname, name, value::Tuple, ::Type{T}, site) where {T}
    foreach(v -> _check_solver_value_in_type(sname, name, v, T, site), value)
    return nothing
end
function _solver_range_loss(value, converted::T) where {T<:AbstractFloat}
    isfinite(value) && !isfinite(converted) && return "beyond its range (floatmax($(T)) = $(floatmax(T)))"
    !iszero(value) && iszero(converted) && return "below its range (it rounds to zero)"
    return nothing
end
function _check_solver_value_in_type(sname, name, value::AbstractFloat, ::Type{T}, site) where {T<:AbstractFloat}
    converted = T(value)
    lost = _solver_range_loss(value, converted)
    lost === nothing && return nothing
    throw(ArgumentError(
        "$(site): the untyped $(sname) takes the beams' type $(T) at compile, and its option " *
        "$(name) = $(value) is $(lost) in $(T), so the collision would run with $(name) = $(converted). " *
        "Build the beams in Float64, or give $(name) a value representable in $(T)."))
end

"""
    _refuse_strong_strong_solver_types(task, beam1, beam2) -> nothing

The rule's refusal for a task, before anything moves: run by
`_execute_strong_strong!` before activation, the per-task guard and storage
admission. Beam and solver types must match across MPI ranks. Walks the
collision markers of both lines as the compile pairs them
(`_strong_strong_collisions`) and judges each pair's solvers as the preflight
will (`_resolved_collision_solver`: each resolved into the beams' type, then
compared).
"""
function _refuse_strong_strong_solver_types(task, beam1, beam2)
    c1 = _strong_strong_collisions(task.line1)
    c2 = _strong_strong_collisions(task.line2)
    for (a, b) in zip(c1, c2)
        _resolved_collision_solver(task, a, b, beam1, beam2, "StrongStrongTask collision $(a.label)")
    end
    return nothing
end

"""
    _strong_strong_collisions(line) -> Vector{StrongStrongCollision}

The collision markers of one line in line order, found by the walk the compile
cuts the line by (`_append_strong_strong_line!`'s methods: a tuple or vector
recursed, a marker bare or in a `LineEntry`), without compiling anything.
"""
function _strong_strong_collisions(line)
    out = Any[]
    _collect_strong_strong_collisions!(out, line)
    return out
end

"""
    _strong_strong_collision_arcs(line) -> Vector{Tuple{Symbol,Float64}}

Each collision marker of one line, in line order, with its arc length in that
line (plan step 9, owner decision 17 (ii): the luminosity channel's `s_beam1`
and `s_beam2`): the markers found by the walk the compile cuts the line by
(`_strong_strong_collisions`' methods), the arc advanced over every other item
by the one arc walker (`_collect_spec_s!`, matching no kind, under the
stamped-arc tag the probes' walk carries), so the markers are exactly the
compile's and the arc exactly the probes': NaN for a marker behind a runtime
object with no length (`_runtime_arc_length`; since plan step 9 part (c) a
runtime object of known length advances the walk by it; review lead R1-4).
"""
function _strong_strong_collision_arcs(line)
    out = Any[]
    _collect_strong_strong_collisions!(out, line, Ref(0.0))
    return Tuple{Symbol,Float64}[(c.label, s) for (c, s) in out]
end
_collect_strong_strong_collisions!(out, line::Union{Tuple,AbstractVector}, arc=nothing) =
    foreach(item -> _collect_strong_strong_collisions!(out, item, arc), line)
function _collect_strong_strong_collisions!(out, entry::LineEntry, arc=nothing)
    spec = getfield(entry, :spec)
    spec isa StrongStrongCollision && return _collect_strong_strong_collisions!(out, spec, arc)
    _strong_strong_advance_arc!(arc, entry)
    return nothing
end
function _collect_strong_strong_collisions!(out, item, arc=nothing)
    if item isa StrongStrongCollision
        push!(out, arc === nothing ? item : (item, arc[]))
    else
        _strong_strong_advance_arc!(arc, item)
    end
    return nothing
end
_strong_strong_advance_arc!(::Nothing, item) = nothing
_strong_strong_advance_arc!(arc::Base.RefValue{Float64}, item) =
    (_collect_spec_s!(Tuple{Float64,Float64,Any}[], item, arc, Val(:__stamped_arc__)); nothing)

"""
    _strong_strong_channel_attrs(task, labels) -> Vector{NamedTuple}

Each strong-strong luminosity channel's own attributes (plan step 9, owner
decision 17 (ii)), aligned with `labels` (the collision labels in the blocks'
order): `(s_beam1 = ..., s_beam2 = ...)`, the collision marker's arc length in
beam 1's and beam 2's line (`_strong_strong_collision_arcs`), stamped on the
channel as `s_beam1` and `s_beam2`. The markers are the ones the compile cut
each line by, matched by the compile already; a disagreement with `labels` is
an internal error naming both.
"""
function _strong_strong_channel_attrs(task, labels)
    a1 = _strong_strong_collision_arcs(task.line1)
    a2 = _strong_strong_collision_arcs(task.line2)
    want = Symbol.(labels)
    (first.(a1) == want && first.(a2) == want) || error(
        "the strong-strong luminosity channels $(want) are not the collision markers the arc " *
        "walk finds in the two lines ($(first.(a1)), $(first.(a2)))")
    # A marker behind a runtime object with no length in either line has no
    # known arc (NaN, `_collect_spec_s!`'s `AbstractTrackOp` arm reading
    # `_runtime_arc_length`; review lead R1-4): the pair
    # is stamped whole or not at all, as `_ra_lum_s` reads it.
    return NamedTuple[(isnan(a1[i][2]) || isnan(a2[i][2])) ? (s_beam1=nothing, s_beam2=nothing) :
                      (s_beam1=a1[i][2], s_beam2=a2[i][2]) for i in eachindex(labels)]
end

"""
    _solver_in_beams_type(solver, beam1, beam2) -> Bool

Whether the beams are of one numeric type and the solver already runs in it
(or has none): the type-stable fast test every public `collide!` method makes
first; on `false` the method goes on with `_collide_resolved`: the untyped solver
rebuilt in the beams' type, a Float32 solver on copies of Float64 beams, or a
refusal by name (a mixed beam pair, or a typed solver of any other type).
"""
@inline function _solver_in_beams_type(solver, beam1, beam2)
    _beam_pair_of_one_type(beam1, beam2) || return false   # a mixed pair: refused (`_refuse_mixed_beam_pair`)
    S = _solver_numeric_type(solver)
    return S === nothing || S === _collide_working_type(beam1, beam2)
end

"""
    _solver_type_label(solver) -> String

A solver's type as a reader names it: `PICPoissonSolver{Float32} (typed)`,
`PICPoissonSolver (untyped, a Float64 placeholder until it meets beams)`,
`PICPoissonSolver{Float32} (untyped, rebuilt in the beams' type)`; the bare
type for a solver with no numeric type.
"""
function _solver_type_label(solver)
    T = _solver_numeric_type(solver)
    name = nameof(typeof(solver))
    T === nothing && return string(typeof(solver))
    source = _solver_type_source(solver)
    source === :chosen && return "$(name){$(T)} (typed)"
    source === :untyped && return "$(name) (untyped, a $(T) placeholder until it meets beams)"
    return "$(name){$(T)} (untyped, rebuilt in the beams' type)"
end

"""
    _require_resolved_solver(solver, beam1, beam2) -> Bool

The task's per-collision check that the preflight resolved the solver it was
handed (`_resolve_solver_type`), an internal error otherwise. Returns whether
the solver runs in the beams' own type, `false` for a Float32 solver on Float64
beams, which collides copies.
"""
function _require_resolved_solver(solver, beam1, beam2)
    _solver_in_beams_type(solver, beam1, beam2) && return true
    S = _solver_numeric_type(solver)
    _beam_pair_of_one_type(beam1, beam2) && S === Float32 && eltype(beam1.rep.x) === Float64 &&
        _solver_type_source(solver) === :chosen && return false
    error("internal error: a $(nameof(typeof(solver))) in $(S) reached a collision of a ",
          "$(eltype(beam1.rep.x)) and a $(eltype(beam2.rep.x)) beam; the task refuses a mixed beam pair and ",
          "resolves every solver before the first turn (`_resolve_solver_type`)")
end

"""
    _solver_numeric_type_entry(solver) -> ConfigurationEntry or nothing

The `:numeric_type` entry every in-repo solver's `configuration_report` ends
with: a typed solver's chosen type (`:resolved`), or, for an untyped one,
`requested = :derived` and `:unresolved` until beams are known, `:inherited`
with the beams' type once rebuilt in it (the task's report,
`_solver_report_with_derived_kicks`, resolves an unresolved entry to the beams'
type). Consumer `:strong_strong_collision`, whose receipt and the
`:solver_runtime` receipt's `configuration.numeric_type` carry the type that ran.
"""
function _solver_numeric_type_entry(solver::AbstractPoissonSolver)
    T = _solver_numeric_type(solver)
    T === nothing && return nothing
    source = _solver_type_source(solver)
    source === :chosen &&
        return ConfigurationEntry(:numeric_type, T, T, :resolved,
            "chosen by the typed constructor" * (T === Float32 ?
                "; Float64 beams collide through Float32 copies" : "; beams of another type are refused"),
            :strong_strong_collision)
    source === :derived &&
        return ConfigurationEntry(:numeric_type, :derived, T, :inherited,
            "the untyped solver, rebuilt in the beams' type at compile", :strong_strong_collision)
    return ConfigurationEntry(:numeric_type, :derived, nothing, :unresolved,
        "the untyped constructor: the solver takes the beams' type at compile (a $(T) placeholder until then)",
        :strong_strong_collision)
end

"""
    _solver_field_workspace_type(solver, backend, T) -> Type or nothing

The numeric type of the solver's internal field workspace -- the mesh its field
solve deposits, transforms and differentiates on -- when it collides beams of
type `T` on `backend`; `nothing` for a solver with no field workspace (the soft
Gaussian, whose field is analytic in the slice moments, and a user-defined
solver). The owner's answer 3 of 2026-12-08 (plan step 8): the one-type rule
(`_resolve_solver_type`) covers the beam-facing quantities only -- kicks,
moments, luminosity -- and an internal field workspace is the solver's own
numerics, recorded rather than refused: here, in each solver's
`configuration_report` (`:field_workspace_type`, `_solver_field_workspace_entry`)
and in the `:strong_strong_collision` receipt (`field_workspace_type`). Two
routes differ from the beams' type today (the plan step 8 survey):
`SpectralPoissonSolver` on the CPU solves in `Float64` whatever the beams
(`_SpectralGridWS`, and the `:grid_free` mode's arrays), and on CUDA under
`field_precision = :single` in `Float32` whatever the beams; the CUDA spectral
collide sizes its workspace through this function. The PIC and Gaussian-PIC
field meshes are in the collision's type on both backends, Float32 when a
Float32 solver collides Float64 beams.
"""
_solver_field_workspace_type(::AbstractPoissonSolver, backend, ::Type) = nothing

"""
    _solver_field_workspace_reason(solver) -> String

The `:field_workspace_type` report entry's reason: where the solver's field
workspace takes its type from (`_solver_field_workspace_type`).
"""
_solver_field_workspace_reason(::Type{<:AbstractPoissonSolver}) = "no field workspace"
_solver_field_workspace_reason(solver::AbstractPoissonSolver) = _solver_field_workspace_reason(typeof(solver))

"""
    _solver_field_workspace_entry(solver, backend) -> ConfigurationEntry or nothing

The `:field_workspace_type` entry every in-repo solver's `configuration_report`
ends with, after `:numeric_type` (`_solver_field_workspace_type`): `requested =
:internal` (the solver's own numerics, not an option), `resolved` the workspace
type when the solver's type and the backend decide it (`nothing`, status
`:resolved`, for a solver with no field workspace), status `:unresolved` while
the beams' type (an untyped solver before beams) or the backend (a
backend-dependent workspace reported without one) is unknown. Consumer
`:strong_strong_collision`, whose receipt carries the type the collide sized
its workspace in.
"""
function _solver_field_workspace_entry(solver::AbstractPoissonSolver, backend)
    T = _solver_numeric_type(solver)
    T === nothing && return nothing
    beams = _solver_type_source(solver) === :untyped ? (Float32, Float64) : (T,)
    backends = backend === nothing ? (CPUThreadsBackend, CUDABackend) : (backend,)
    candidates = unique(_solver_field_workspace_type(solver, b, B) for b in backends for B in beams)
    reason = _solver_field_workspace_reason(solver)
    length(candidates) == 1 &&
        return ConfigurationEntry(:field_workspace_type, :internal, only(candidates), :resolved,
            reason, :strong_strong_collision)
    return ConfigurationEntry(:field_workspace_type, :internal, nothing, :unresolved,
        reason * (length(beams) > 1 ? "; the beams' type is known at compile" : "") *
        (length(backends) > 1 ? "; the backend decides it" : ""), :strong_strong_collision)
end

"""Print structured solver configuration help."""
function solver_help(; io::IO=stdout)
    println(io, "Available strong-strong solvers:")
    for T in build_registry().solvers
        println(io, "  - ", T)
    end
    println(io, "Use solver_help(PICPoissonSolver) or solver_option_schema(PICPoissonSolver).")
    return nothing
end

function solver_help(solver_type::Type{<:AbstractPoissonSolver}; io::IO=stdout)
    println(io, "Solver: ", solver_type)
    schema = solver_option_schema(solver_type)
    isempty(keys(schema)) && return println(io, "No structured solver-option metadata is registered.")
    println(io, "Numeric type: chosen by the typed constructor, ", nameof(solver_type), "{T}(; ...), ",
            "where {Float32} also takes Float64 beams, through Float32 copies, and any other mismatch is ",
            "refused; the untyped ", nameof(solver_type), "(; ...) ",
            "takes the beams' type at compile. Kicks, moments and the luminosity run in it; a pair of ",
            "beams of two numeric types is refused.")
    # The internal field workspace, the solver's own numerics (the owner's answer 3 of 2026-12-08).
    println(io, "Field workspace: ", _solver_field_workspace_reason(solver_type), ".")
    println(io, "Options:")
    for (name, meta) in pairs(schema)
        backends = join((string(B) for B in meta.supported_backends), ", ")
        println(io, "  - ", name, "::", meta.option_type, " = ", repr(meta.default))
        println(io, "      ", meta.meaning)
        println(io, "      category=", meta.category, "; backends=", backends,
                "; consumer=", meta.consumer)
        meta.environment_override === nothing ||
            println(io, "      debug override=", meta.environment_override)
        isempty(meta.dependencies) || println(io, "      dependencies=", join(meta.dependencies, ", "))
    end
    return nothing
end
function solver_help(solver::AbstractPoissonSolver; io::IO=stdout)
    solver_help(typeof(solver); io=io)
    println(io, "Current/resolved values:")
    for (name, value) in pairs(solver_configuration(solver))
        println(io, "  - ", name, " = ", repr(value))
    end
    return nothing
end
solver_help(io::IO) = solver_help(; io=io)
solver_help(io::IO, solver) = solver_help(solver; io=io)

collide!(solver::AbstractPoissonSolver, beam1::Beam, beam2::Beam, backend, ctx::TrackingContext) =
    collide!(solver, beam1, beam2, backend)

"""
    _nonfinite_coordinate_error(role, coords; context=nothing)

Fail-fast guard for non-finite (`NaN`/`Inf`) particle coordinates in the
strong-strong solvers.

Detection is keyed on **coordinates**, never on reduction outputs such as the
luminosity (`NaN` there is the legitimate "not evaluated this turn" schedule
sentinel). The hot paths pay nothing: the existing grid-bound and moment
reductions already scan every coordinate and propagate a non-finite value into
their O(1) results, so callers check those results and reach this function only
on failure. Here the offending slice is scanned once to identify how many
particles are non-finite, the first offending index, and its coordinates, and an
`ArgumentError` naming the collision label, turn, and slice context is thrown.

Fail-fast is the default policy, and `allow_lost_particles` is the one way to
opt out of it. With that flag on, a non-finite particle means *lost* rather than
*broken*: the reductions upstream of every caller skip it, so it never reaches
this function, and what does reach it came from live input and is still a bug.

The flag does not change the kick scale. `_pic_kbb1`/`_pic_kbb2` keep dividing by
the full macroparticle count, so a lost particle simply stops depositing and the
bunch carries proportionally less charge -- which is what losing a particle
physically means. Renormalizing by the survivor count instead would hold the
bunch charge fixed while particles disappear, and that is the wrong physics.

`coords` is a NamedTuple of same-length coordinate arrays (CPU or CUDA; CUDA
arrays are copied to host here, on the failure path only). `context` is an
optional string with slice/beam identification.
"""
function _nonfinite_coordinate_error(role::Symbol, coords::NamedTuple{K};
                                     context=nothing) where {K}
    host = map(a -> a isa Array ? a : Array(a), coords)
    n = length(first(host))
    bad = 0
    first_index = 0
    detail = ""
    for i in 1:n
        finite = true
        for name in K
            finite &= isfinite(host[name][i])
        end
        if !finite
            bad += 1
            if first_index == 0
                first_index = i
                detail = join(("$(name)=$(host[name][i])" for name in K), ", ")
            end
        end
    end
    ctx = _ACTIVE_PIC_TIMING_CONTEXT[]
    where_parts = String[]
    ctx === nothing || push!(where_parts, "collision=$(ctx.label)", "turn=$(ctx.turn)")
    context === nothing || push!(where_parts, String(context))
    where_str = isempty(where_parts) ? "" : " (" * join(where_parts, ", ") * ")"
    if bad == 0
        # The caller detected a non-finite DERIVED quantity and asked this to name
        # the culprit, but every scanned coordinate is finite. Two ways that
        # happens, and the old message described neither: a drifted position
        # `x + px*s` can overflow to +-Inf from finite `x` and `px` when the drift
        # is large, and on the CUDA fused wavefront path the flag is raised by a
        # slice MOMENT, whose beam need not be the beam scanned here (the kick
        # crosses beams, so beam 1's coordinates are poisoned by beam 2's moments).
        #
        # Reporting "0 of N macroparticles have a non-finite coordinate; first at
        # index 0 with ." asserted something this scan had just disproved and sent
        # the reader to the particles when the fault is upstream of them.
        throw(ArgumentError(
            "non-finite value detected during a strong-strong collision$(where_str), " *
            "but all $(n) $(role) macroparticle coordinates ($(join(K, ", "))) are " *
            "finite. The non-finite value is therefore in a DERIVED quantity, not in " *
            "the coordinates: either a drifted position `x + px*s` that overflowed " *
            "from finite inputs because the drift distance is large, or a slice " *
            "moment. On the CUDA fused wavefront route the raising beam need not be " *
            "the beam named here, because the kick crosses beams. Inspect the slice " *
            "separation and the slice moments rather than the particle array."))
    end
    throw(ArgumentError(
        "non-finite particle coordinate(s) detected in the $(role) particles of a " *
        "strong-strong collision$(where_str): $(bad) of $(n) macroparticles have a " *
        "non-finite coordinate; first at index $(first_index) with $(detail). " *
        "Non-finite coordinates cannot be represented on the interaction mesh " *
        "(they previously poisoned the whole CUDA charge grid through the atomic " *
        "deposit, or threw an unlocated InexactError on CPU), so the solver fails " *
        "fast instead. Inspect upstream tracking for the source of the divergence. " *
        "If these particles were deliberately lost rather than broken, run inside " *
        "`allow_lost_particles() do ... end`, which excludes them from every " *
        "reduction instead of failing."))
end

"""Format a slice-pair cache key `(i, j, direction)` as error context."""
_pic_slice_context(::Nothing) = nothing
_pic_slice_context(key::Tuple{Int,Int,Int}) =
    "slice pair ($(key[1]), $(key[2])), direction $(key[3])"
_pic_slice_context(key::Tuple{Int,Int}) = "slice pair ($(key[1]), $(key[2]))"

# Internal performance thresholds. Below these slice sizes, serial CPU work is
# usually cheaper than thread scheduling and per-thread reduction overhead.
const _STRONG_STRONG_PARALLEL_MOMENT_MIN = 4096
const _STRONG_STRONG_PARALLEL_KICK_MIN = 4096
# Absolute floor for the deposit; the binding condition is the mesh-scaled one
# below. A particle count alone cannot decide this, because the threaded
# deposit's overhead is set by the GRID, not by n.
const _PIC_PARALLEL_DEPOSIT_MIN = 4096

# Particles per grid cell required before the chunked deposit pays for itself.
#
# `_pic_deposit_threaded!` costs `_PIC_DEPOSIT_CHUNKS` x (`fill!` + `.+=`) over a
# 2nx x 2ny padded grid before it touches a particle, so its fixed cost scales
# with the MESH while the win scales with n. Gating on n alone (the state after
# the U5-1 worker-count removal) therefore routed tiny slices on big grids
# straight into the expensive path: measured 28x slower at grid 128 / n = 4096,
# and a 5% particle-count increase across the threshold cost 1.5x per turn
# end-to-end (2026-08-05_b audit, U6-2).
#
# Measured threaded/serial break-even on this host (8 threads, CIC, drifted
# deposit), as particles per cell:
#
#     grid  16 (256 cells)    ~140     grid  64 (4096 cells)   ~49
#     grid  32 (1024 cells)   ~156     grid 128 (16384 cells)  ~30
#
# It is not constant -- the serial path also slows on larger meshes -- so one
# number cannot sit exactly on every crossover. 160 is chosen to sit at or above
# the worst of them, because the penalties are wildly asymmetric: choosing
# serial when threaded would have won costs at most ~1.4x, while choosing
# threaded when serial would have won costs up to 57x. The EIC production point
# (2.56M particles, 15 slices, grid 128 => ~171k/slice) measures 2.2x SLOWER on
# the threaded path, so it belongs on the serial side and now takes it.
#
# Like the floor above, this depends only on data and mesh size -- never on the
# worker count -- so the thread-count invariance pinned in U5-1/U5-2 is
# unaffected: the same input takes the same path at 1, 4 and 8 workers.
const _PIC_DEPOSIT_PARTICLES_PER_CELL = 160

"""
Whether the chunked (threaded) deposit is worth its grid-sized fixed cost for
`n` particles on an `nx` x `ny` mesh. Data and mesh only, never worker count.
"""
_pic_deposit_parallel(n::Integer, nx::Integer, ny::Integer) =
    n >= _PIC_PARALLEL_DEPOSIT_MIN &&
    n >= _PIC_DEPOSIT_PARTICLES_PER_CELL * nx * ny

# Fixed chunk counts for the count-invariant parallel reductions. Chunk
# boundaries must depend only on the DATA size, never on the active worker
# count: the pre-fix chunking used `_cpu_worker_count()`, so above the
# thresholds the chunk-ordered float folds changed with the thread setting —
# coordinates by ~8e-15 and transverse moments by up to 131,072 ulps between
# 1/4/8 workers (2026-08-05 audit, U5-1/2, confirmed from the test side by
# U16-3). Logical workers multiplex over chunks, so a fixed count caps
# deposit parallelism at 16 concurrent padded grids (bounded memory) and the
# cheap-partial reductions at 64 chunks; both merge sequentially in chunk
# order, which is what makes the result identical at every worker count.
const _PIC_DEPOSIT_CHUNKS = 16
const _REDUCTION_CHUNKS = 64

# Cells per chunk of the threaded Green-table build. A cell is four
# `_pic_kernel_integral` evaluations (an `atan` and a `log` each), so it carries
# far more work than a particle in the kick map -- the count that reaches the
# same per-chunk cost is correspondingly smaller.
const _PIC_GREEN_MIN_CHUNK_CELLS = 2048

# Safety margin, in grid cells, required before reusing a shifted PIC Green
# template for a new source/field domain.
const _PIC_TEMPLATE_MARGIN_CELLS = 1.5

struct _PICFieldWorkspace{T}
    phi::Matrix{T}
    Ex::Matrix{T}
    Ey::Matrix{T}
end

struct _PICCPUWorkspace{T,L}
    charge::Matrix{T}
    spectral::Matrix{Complex{T}}
    green::Matrix{T}
    green_fft::Matrix{Complex{T}}
    fft_plan::Any
    ifft_plan::Any
    local_charge::Vector{Matrix{T}}
    left::_PICFieldWorkspace{T}
    right::_PICFieldWorkspace{T}
    # Third field plane, used only by slice_interpolation = :quadratic. Held
    # behind a Ref so the two-node default never pays for it; see
    # `_pic_mid_field!`.
    mid::Base.RefValue{Union{Nothing,_PICFieldWorkspace{T}}}
    # Particles that fell outside the mesh and were dropped by the zero-weight
    # branch. Always zero under `grid_extent = :extrema`; non-zero means a robust
    # estimator under-covered and the field lost charge. Never silent.
    dropped::Base.RefValue{Int}
    # The luminosity overlap's deposits, in the LUMINOSITY's type `L`
    # (`_pic_luminosity_type`): the collide's one numeric type, the beams', since
    # the owner's rule of 2026-12-07 (until then the promote with a stated
    # luminosity scale's type, plan step 6, review lead R2-1).
    luminosity_q1::Matrix{L}
    luminosity_q2::Matrix{L}
    # Virtual source positions at the luminosity overlap plane, one reusable
    # pair of buffers per DIRECTION of a slice pair. Both directions' results
    # are alive at once -- `_pic_luminosity` consumes all four together -- so
    # two slots are needed and one would alias.
    #
    # These used to be freshly allocated inside every interaction: 3.82 MB per
    # pair, 450 interactions per turn, 0.86 GiB per collide of the 1.68 that
    # remained after the slice hoist. Since the wall-time ceiling on this box is
    # memory bandwidth, allocating and first-touching that much fresh memory
    # every turn is exactly the wrong thing to be doing.
    virtual_x::Vector{Vector{T}}
    virtual_y::Vector{Vector{T}}
end

mutable struct _PICGreenCacheEntry{T}
    source_grid::Any
    field_grid::Any
    green_fft::Matrix{Complex{T}}
    uses::Int
    rebuilds::Int
end

mutable struct _PICGreenCache{T}
    entries::Dict{Tuple{Int,Int,Int},_PICGreenCacheEntry{T}}
    hits::Int
    misses::Int
    rebuilds::Int
    # The CPU pair loop runs conflict-free batches of pairs concurrently
    # (`_pic_batchable`), and they share this one cache. The lock is a field
    # rather than a parameter threaded through `_pic_cached_green!` so that
    # every call site is protected by construction — a future caller cannot
    # forget to pass it. It guards ONLY the `entries` Dict and the three
    # counters; the expensive rebuild happens outside it, in the worker's own
    # workspace.
    #
    # Concurrency does not change what this cache returns. Under `:slice_pair`
    # every key is `(i, j, direction)`, so distinct pairs touch distinct keys
    # and each key's hit/miss/rebuild sequence is exactly the one the sequential
    # loop produced.
    lock::ReentrantLock
end

# `luminosity_grid` sizes the two luminosity overlap buffers: `_pic_luminosity`
# wants `_pic_luminosity_grid(solver) .+ 1`, which is the solver grid only
# while `luminosity_grid` is unset. Sized from the solver grid regardless, any
# other `luminosity_grid` failed the consumer's size check and took the
# allocating fallback for every slice pair of every turn, silently (68 kB per
# call at (64, 64) against 416 B; 2026-10-18 audit, F-26). The collide paths
# and the pool pass the luminosity grid; the default keeps the direct callers
# (tests, validation) that size their own arrays unchanged.
function _pic_cpu_workspace(::Type{T}, nx::Integer, ny::Integer;
                            luminosity_grid=(nx, ny), luminosity_type::Type{L}=T) where {T,L}
    lnx, lny = Int(luminosity_grid[1]), Int(luminosity_grid[2])
    charge = zeros(T, 2nx, 2ny)
    spectral = zeros(Complex{T}, 2nx, 2ny)
    green = zeros(T, 2nx, 2ny)
    green_fft = zeros(Complex{T}, 2nx, 2ny)
    fft_plan = plan_fft!(spectral)
    ifft_plan = plan_ifft!(spectral)
    local_charge = [similar(charge) for _ in 1:_PIC_DEPOSIT_CHUNKS]
    left = _PICFieldWorkspace(zeros(T, nx, ny), zeros(T, nx, ny), zeros(T, nx, ny))
    right = _PICFieldWorkspace(zeros(T, nx, ny), zeros(T, nx, ny), zeros(T, nx, ny))
    mid = Base.RefValue{Union{Nothing,_PICFieldWorkspace{T}}}(nothing)
    return _PICCPUWorkspace{T,L}(
        charge, spectral, green, green_fft, fft_plan, ifft_plan, local_charge, left, right, mid,
        Base.RefValue(0), zeros(L, lnx + 1, lny + 1), zeros(L, lnx + 1, lny + 1),
        [T[], T[]], [T[], T[]],
    )
end

"""
    LongitudinalSlicing(; nslices=1, method=:equal_area, resolution=100,
                         center_position=:centroid, positions=Float64[])

Longitudinal slicing configuration for live-beam collisions.

Supported methods:

- `:equal_area`: choose slice boundaries so each slice has nearly equal
  macroparticle count using a histogram/interpolation estimate.
- `:equal_count`: choose exact empirical equal-count slices by sorting the
  current macroparticles by longitudinal coordinate. Membership is by RANK,
  not by interval: when several particles share one z value (routine for a
  Float32 beam or z loaded at limited precision), the tie group is split
  across slices to keep the counts exact, so a tied particle can sit exactly
  ON its slice's reported `boundary` and outside the half-open interval
  `[lb, rb)` -- measured at 238 of 2000 particles for z quantized to 64
  levels, and zero for continuous z (audit part 6, R2). The reported
  boundaries are still the correct slice extents to within one tie width,
  which is what the PIC and spectral consumers use them for.
- `:equal_width`: choose uniformly spaced boundaries between the current
  minimum and maximum longitudinal coordinates.
- `:normal_quantile`: choose equal-probability normal-distribution quantile
  boundaries from the current longitudinal mean/rms. Slice centers are still
  controlled by `center_position`, and slice weights come from the
  macroparticle counts in each slice.
- `:specified`: use `positions` as internal boundaries in units of beam
  longitudinal rms around the beam mean. The positions must be finite (refused
  by name at construction) and are sorted at use. A position beyond the live
  beam's extent is CLAMPED to that extremum, so the slices past it are empty
  except for the extremum particle itself, which lands alone in the last
  slice (measured: positions `[-0.5, 0.5, 100, 200]` on 500 particles give
  counts `[163, 182, 154, 0, 1]`); a one-particle slice has zero transverse
  spread and, under the soft-Gaussian solver, delivers no kick for its share
  of the charge. The clamp is the convention every boundary-based method
  shares (`:normal_quantile` clamps the same way on a beam whose sample
  extremum lies inside an outer quantile); choose positions inside the beam.

Three further values are accepted as ALIASES, and were undeclared until the
2026-08-05_b audit (U5-12) -- behaviour keyed off something no docstring or
schema entry mentioned:

- `:equal_spaced` — alias for `:equal_width`.
- `:gaussian`, `:Gaussian` — aliases for `:normal_quantile`.

`center_position` may be `:centroid` or `:midpoint`.
"""
struct LongitudinalSlicing <: AbstractOctopusObject
    nslices::Int
    method::Symbol
    resolution::Int
    center_position::Symbol
    positions::Vector{Float64}
end

Base.:(==)(a::LongitudinalSlicing, b::LongitudinalSlicing) =
    a.nslices == b.nslices && a.method == b.method &&
    a.resolution == b.resolution && a.center_position == b.center_position &&
    a.positions == b.positions
Base.isequal(a::LongitudinalSlicing, b::LongitudinalSlicing) = a == b
Base.hash(s::LongitudinalSlicing, h::UInt) =
    hash((s.nslices, s.method, s.resolution, s.center_position, s.positions), h)

# ONE source for the accepted `LongitudinalSlicing.method` symbols: each
# canonical method with its aliases, the canonical name first. The constructor's
# membership test, the CPU dispatch (`longitudinal_slices`, slicing.jl) and the
# CUDA dispatch (`_cuda_longitudinal_slices`, pic_cuda.jl) all read it through
# `_longitudinal_slicing_method`, so a method cannot be accepted by one and
# unknown to another; the suite walks the table and slices with every alias
# (2026-10-18 audit, F-21: three hand-copied lists, two aliases no test used).
const _LONGITUDINAL_SLICING_METHODS = (
    equal_area=(:equal_area,),
    equal_count=(:equal_count,),
    equal_width=(:equal_width, :equal_spaced),
    normal_quantile=(:normal_quantile, :gaussian, :Gaussian),
    specified=(:specified,),
)

"""
    _longitudinal_slicing_method(method::Symbol) -> canonical Symbol or nothing

The canonical slicing method `method` names (an alias resolves to its
canonical name), or `nothing` when `_LONGITUDINAL_SLICING_METHODS` does not
list it.
"""
function _longitudinal_slicing_method(method::Symbol)
    for (canonical, aliases) in pairs(_LONGITUDINAL_SLICING_METHODS)
        method in aliases && return canonical
    end
    return nothing
end

function LongitudinalSlicing(; nslices::Integer=1, method::Symbol=:equal_area,
                             resolution::Integer=100,
                             center_position::Symbol=:centroid,
                             positions=Float64[])
    nslices > 0 || throw(ArgumentError("nslices must be positive"))
    resolution > 0 || throw(ArgumentError("slicing resolution must be positive"))
    _longitudinal_slicing_method(method) === nothing &&
        throw(ArgumentError("unsupported longitudinal slicing method $(repr(method))"))
    center_position in (:centroid, :midpoint) || throw(ArgumentError(
        "center_position must be :centroid or :midpoint"))
    values = Float64.(positions)
    method === :specified && length(values) != nslices - 1 && throw(ArgumentError(
        "specified slicing requires nslices-1 internal positions"))
    # A non-finite position used to be accepted here and diagnosed two calls
    # later, at `_finish_longitudinal_slices`, as a non-finite DERIVED beam
    # quantity ("all ... coordinates (z) are finite ... inspect the slice
    # separation and the slice moments") -- a message written for drift
    # overflow -- while `-Inf`/`Inf` clamped to the extrema and ran. Refused by
    # name where it is configured (2026-10-18 audit, F-72; fix batch 4b).
    method === :specified && !all(isfinite, values) && throw(ArgumentError(
        "specified slicing positions must be finite (in units of the longitudinal rms " *
        "about the mean); got positions = $(values)"))
    return LongitudinalSlicing(Int(nslices), method, Int(resolution), center_position, values)
end

function LongitudinalSlicing(nslices::Integer; kwargs...)
    return LongitudinalSlicing(; nslices=Int(nslices), kwargs...)
end

const _LONGITUDINAL_SLICING_OPTION_SCHEMA = (
    nslices=ConfigurationOptionMeta(Int, 1, "Number of longitudinal slices.";
        category=:physics, consumer=:longitudinal_slicing),
    method=ConfigurationOptionMeta(Symbol, :equal_area, "Slice-boundary construction method.";
        category=:numerical, consumer=:longitudinal_slicing),
    resolution=ConfigurationOptionMeta(Int, 100, "Histogram resolution per slice.";
        category=:numerical, dependencies=(:method,), consumer=:longitudinal_slicing),
    center_position=ConfigurationOptionMeta(Symbol, :centroid, "Slice center convention.";
        category=:physics, consumer=:longitudinal_slicing),
    positions=ConfigurationOptionMeta(Vector{Float64}, Float64[],
        "Internal boundaries for :specified slicing.";
        category=:physics, dependencies=(:method,), consumer=:longitudinal_slicing),
)
"""
    slicing_option_schema([slicing_or_type])

The `LongitudinalSlicing` fields as a `NamedTuple` of
`ConfigurationOptionMeta`. Consumed by `configuration_report` and checked by
`validate_configuration_metadata()`.
"""
function slicing_option_schema end

slicing_option_schema(::Type{LongitudinalSlicing}=LongitudinalSlicing) =
    _LONGITUDINAL_SLICING_OPTION_SCHEMA
slicing_option_schema(::LongitudinalSlicing) = _LONGITUDINAL_SLICING_OPTION_SCHEMA

function configuration_report(slicing::LongitudinalSlicing)
    return Tuple(ConfigurationEntry(name, getproperty(slicing, name), getproperty(slicing, name),
        (name === :resolution && slicing.method !== :equal_area) ||
        (name === :positions && slicing.method !== :specified) ? :inactive_dependency : :resolved,
        name === :resolution && slicing.method !== :equal_area ?
            "resolution is unused by the selected slicing method" :
        name === :positions && slicing.method !== :specified ?
            "positions are used only by :specified slicing" :
            "validated longitudinal slicing configuration",
        meta.consumer) for (name, meta) in pairs(slicing_option_schema(slicing)))
end

"""
    GaussianPoissonSolver(; kbb1=nothing, kbb2=nothing,
                           luminosity_scale=nothing,
                           slicing=LongitudinalSlicing(),
                           slicing1=nothing, slicing2=nothing,
                           min_sigma=0.0,
                           field_evaluator=:standard, gaussian_when_luminosity=2,
                           ignore_centroid1=false,
                           ignore_centroid2=false,
                           longitudinal_kick=true,
                           virtual_drift=:hirata,
                           include_sigma_xy=false,
                           batch_mode=:wavefront,
                           luminosity_schedule=nothing)

$(_GAUSSIAN_FIELD_HELP)

`GaussianPoissonSolver(; field_evaluator=:quadrature)` selects the analytic
kick in both directions, with the same slice schedule and luminosity model.
`solver_help(solver)` shows the request. `configuration_report` resolves it
for the solver precision. Panel counts depend on the transported moments.

Soft-Gaussian strong-strong collision solver. At each collision it computes
longitudinal slices of both live beams, orders slice-pair collisions by
collision time, applies thin Gaussian beam-beam kicks to both beams, and returns
a luminosity estimate. For each slice pair, the source slice is represented by
its transverse Gaussian moments at the slice center; each field particle uses a
per-particle drifted source moment at its own collision point. This follows the
no-interpolation soft-Gaussian path.

With the default `virtual_drift=:hirata`, the solver applies the same canonical
collision-point map as `ThinStrongBeam`: forward virtual drift, Gaussian kick,
moving-centroid and transported-covariance longitudinal terms, and inverse
virtual drift. `:chromatic` and `:exact` select the other physical virtual-drift
Hamiltonians. Set `longitudinal_kick=false` only for compatibility with the
former transverse-only, non-symplectic map.

`include_sigma_xy=true` measures the full slice covariance in
`(x, px, y, py)`, including `sigma_xy` and its collision-point derivative,
rotates the Gaussian kick to its instantaneous principal axes, and includes
the rotation derivative in the longitudinal kick. The default `false` retains
the specialized uncoupled hot path. `batch_mode` may be `:sequential` or
`:wavefront`; the latter groups dependency-safe slice pairs, on either backend.
The two schedules produce identical results — the batched CPU route folds
luminosity by position in the collision order and keeps each kick's own
chunk-ordered accumulator, so it re-associates nothing.

`kbb1` scales the kick applied to beam 1 by beam 2. `kbb2` scales the kick
applied to beam 2 by beam 1. If either is `nothing`, it is derived from each
beam's reference (`charge`, `r0`, `mc2`, `E0`) and population (`npart`),
read in the coordinate type (API migration stage 4), as:

```julia
kbb1 = beam1.charge * beam2.charge * beam1.r0 * beam2.npart * beam1.mc2 / beam1.E0
kbb2 = beam1.charge * beam2.charge * beam2.r0 * beam1.npart * beam2.mc2 / beam2.E0
```

`luminosity_scale` defaults to a macroparticle-to-physical-particle
normalization for the beam sampled by the luminosity estimate,
`beam1.npart * beam2.npart / n_total`, with `n_total` the sampled beam's WHOLE
macroparticle count, dead included, as the slicing folded it
(`LongitudinalSlices.total`): the same convention as the slice weights
(`members / total`), so under `allow_lost_particles` a dead macroparticle
takes its `npart / n_total` share of the bunch out of the kick and the
luminosity alike -- the weak-strong element's and PIC's convention, the
framework's since the owner's ruling of 2026-11-28
(`docs/history/strong_strong_loss_convention_2026_11_28.md`; until then this
solver renormalized to the live count, the 2026-10-18 audit's F-8 having made
the luminosity follow a kick that already did). This solver is a sliced
moment-based Poisson approximation, not a grid PIC solver.

`luminosity_schedule` gates luminosity REPORTING (2026-08-19): this solver's
luminosity is an inseparable free by-product of the kick, so unscheduled
turns still apply identical kicks and still compute the value — they return
`NaN` by the family convention and leave no row in the run artifact's
luminosity channel. `nothing` (default) reports every turn;
`AtTurns(Int[])` suppresses the channel entirely.

`min_sigma` is an optional physical lower bound on each transverse slice RMS,
in the same length units as the particle coordinates. Its default `0` applies no
artificial floor and leaves every nonzero RMS data-derived. Supply a positive
value only when a physical minimum source size is part of the model.

The solver's scalar type `T` is the working precision: slice moments, kicks and
the luminosity accumulate at `promote_type(eltype(rep.x), T)` on BOTH backends
(via `min_sigma`'s type on the CPU, and the moment-partials/luminosity buffer
types on CUDA; unified 2026-08-07, U3-4/U3-7), and since the owner's rule of
2026-12-07 (one numeric type through a collision) that promote is the beams'
type itself: `GaussianPoissonSolver{Float32}(; ...)` chooses Float32, on
Float32 beams or on Float32 copies of Float64 beams (the owner's rule of
2026-12-24, `docs/design/float32_solver_on_float64_beams.md`), while the
untyped `GaussianPoissonSolver(; ...)` takes the beams' type at
compile, every value given converted to it. Float32 beams therefore get Float32
moments and a Float32 luminosity from the default solver on both backends (until
the rule the untyped solver was a Float64 one and promoted them to Float64).
`collide!` returns the luminosity in that type on every route of both backends
(the CUDA sequential route returned Float64 under
`GaussianPoissonSolver{Float32}` until 2026-12-07, 2026-10-18 audit F-30), as
every solver does; the task records it widened to Float64 in the artifact's
channel, exactly.

`slicing` applies the same longitudinal slicing to both beams. Use `slicing1`
and `slicing2` to specify different slicing configurations for beam 1 and beam
2.
"""
struct GaussianPoissonSolver{T<:Real,D<:AbstractVirtualDrift,Coupled,Longitudinal} <: AbstractPoissonSolver
    kbb1::Union{Nothing,T}
    kbb2::Union{Nothing,T}
    luminosity_scale::Union{Nothing,T}
    slicing::LongitudinalSlicing
    slicing1::LongitudinalSlicing
    slicing2::LongitudinalSlicing
    requested_slicing1::Union{Nothing,LongitudinalSlicing}
    requested_slicing2::Union{Nothing,LongitudinalSlicing}
    min_sigma::T
    field_evaluator::Symbol
    gaussian_when_luminosity::Int
    ignore_centroid1::Bool
    ignore_centroid2::Bool
    longitudinal_kick::Bool
    virtual_drift::D
    include_sigma_xy::Bool
    batch_mode::Symbol
    # Reporting-only schedule (2026-08-19, owner direction): the soft-Gaussian
    # luminosity is an inseparable free by-product of the kick (~0% measured),
    # so unscheduled turns still compute it -- they return NaN by the family
    # convention and leave no row in the artifact's channel.
    luminosity_schedule::Union{Nothing,AbstractSchedule}
    # Where `T` came from (the owner's rule of 2026-12-07, `_resolve_solver_type`):
    # `:chosen` by the typed constructor, `:untyped` by the untyped one until it
    # meets beams, `:derived` once rebuilt in the beams' type at compile, which
    # takes the beams' type at compile. Not an option; never in the schema.
    type_source::Symbol
end

function _optional_solver_value(::Type{T}, name, value) where {T<:Real}
    value === nothing && return nothing
    converted = T(value)
    if T <: AbstractFloat
        lost = _solver_range_loss(value, converted)
        lost === nothing || throw(ArgumentError(
            "Solver option $(name) = $(value) is $(lost) in $(T). " *
            "Give $(name) a value representable in $(T) or use a wider solver type."))
    end
    return converted
end

function GaussianPoissonSolver{T}(; kbb1=nothing, kbb2=nothing,
                                  luminosity_scale=nothing,
                                  slicing::LongitudinalSlicing=LongitudinalSlicing(),
                                  slicing1=nothing,
                                  slicing2=nothing,
                                  min_sigma=zero(T),
                                  field_evaluator=_DEFAULT_GAUSSIAN_FIELD,
                                  gaussian_when_luminosity::Integer=2,
                                  ignore_centroid1=false,
                                  ignore_centroid2=false,
                                  longitudinal_kick=true,
                                  virtual_drift=:hirata,
                                  include_sigma_xy=false,
                                  batch_mode::Symbol=:wavefront,
                                  luminosity_schedule::Union{Nothing,AbstractSchedule}=nothing) where {T<:Real}
    # The switches refused by name unless Bool, not typed (`_require_bool`, plan step 5b).
    _require_bool("GaussianPoissonSolver", :ignore_centroid1, ignore_centroid1)
    _require_bool("GaussianPoissonSolver", :ignore_centroid2, ignore_centroid2)
    _require_bool("GaussianPoissonSolver", :longitudinal_kick, longitudinal_kick)
    _require_bool("GaussianPoissonSolver", :include_sigma_xy, include_sigma_xy)
    s1 = slicing1 === nothing ? slicing : slicing1
    s2 = slicing2 === nothing ? slicing : slicing2
    sigma_floor = T(min_sigma)
    isfinite(sigma_floor) && sigma_floor >= zero(T) || throw(ArgumentError(
        "min_sigma must be finite and nonnegative; got $(min_sigma)."))
    _gaussian_field_tag(field_evaluator, T)
    gaussian_when_luminosity in (1, 2) || throw(ArgumentError(
        "gaussian_when_luminosity must be 1 or 2"))
    batch_mode in (:sequential, :wavefront) || throw(ArgumentError(
        "batch_mode must be :sequential or :wavefront"))
    drift = _virtual_drift(virtual_drift)
    return GaussianPoissonSolver{T,typeof(drift),include_sigma_xy,longitudinal_kick}(
        _optional_solver_value(T, :kbb1, kbb1),
        _optional_solver_value(T, :kbb2, kbb2),
        _optional_solver_value(T, :luminosity_scale, luminosity_scale),
        slicing,
        s1,
        s2,
        slicing1,
        slicing2,
        sigma_floor,
        field_evaluator,
        Int(gaussian_when_luminosity),
        ignore_centroid1,
        ignore_centroid2,
        longitudinal_kick,
        drift,
        include_sigma_xy,
        batch_mode,
        luminosity_schedule,
        :chosen,
    )
end

GaussianPoissonSolver(; kwargs...) = _with_type_source(GaussianPoissonSolver{Float64}(; kwargs...), :untyped)
_solver_numeric_type(::GaussianPoissonSolver{T}) where {T} = T
_solver_field_workspace_reason(::Type{<:GaussianPoissonSolver}) =
    "no field workspace: the soft-Gaussian field is analytic in the slice moments, which run in the beams' type"

function solver_configuration(solver::GaussianPoissonSolver)
    configured = _solver_configured_values(solver)
    return merge(configured, (
        slicing1=solver.requested_slicing1,
        slicing2=solver.requested_slicing2,
        resolved_slicing1=solver.slicing1,
        resolved_slicing2=solver.slicing2,
    ))
end

_field_evaluator_option(extra="") = SolverOptionMeta(Symbol, _DEFAULT_GAUSSIAN_FIELD,
    _GAUSSIAN_FIELD_HELP * extra; category=:accuracy_performance, consumer=:gaussian_field)
_solver_field_tag(solver) = _gaussian_field_tag(solver.field_evaluator, _solver_numeric_type(solver))

function _gaussian_field_entry(solver)
    meta = solver_option_schema(solver).field_evaluator
    return ConfigurationEntry(:field_evaluator, solver.field_evaluator, _field_name(_solver_field_tag(solver)),
        :resolved, meta.meaning * " Panel counts depend on live particle coordinates and slice moments.", meta.consumer)
end

function _record_gaussian_field!(solver, backend)
    _ACTIVE_EXECUTION_AUDIT[] === nothing && return nothing
    _record_execution!(:gaussian_field, backend,
        (solver=nameof(typeof(solver)), requested=solver.field_evaluator,
         field_evaluator=_field_name(_solver_field_tag(solver))))
end

const _GAUSSIAN_SOLVER_OPTION_SCHEMA = (
    field_evaluator=_field_evaluator_option(),
    kbb1=SolverOptionMeta(Union{Nothing,Real}, nothing,
        "Optional beam-1 kick-scale override."; category=:physics_override),
    kbb2=SolverOptionMeta(Union{Nothing,Real}, nothing,
        "Optional beam-2 kick-scale override."; category=:physics_override),
    luminosity_scale=SolverOptionMeta(Union{Nothing,Real}, nothing,
        "Optional luminosity normalization override."; category=:physics_override),
    slicing=SolverOptionMeta(LongitudinalSlicing, LongitudinalSlicing(),
        "Shared longitudinal slicing configuration."; category=:physics),
    slicing1=SolverOptionMeta(Union{Nothing,LongitudinalSlicing}, nothing,
        "Optional beam-1 slicing override."; category=:physics, dependencies=(:slicing,)),
    slicing2=SolverOptionMeta(Union{Nothing,LongitudinalSlicing}, nothing,
        "Optional beam-2 slicing override."; category=:physics, dependencies=(:slicing,)),
    min_sigma=SolverOptionMeta(Real, 0.0,
        "Optional physical lower transverse RMS bound in particle-coordinate length units; 0 applies no artificial floor.";
        category=:numerical),
    gaussian_when_luminosity=SolverOptionMeta(Int, 2,
        "Select beam 1 or beam 2 macroparticle sampling for luminosity."; category=:numerical),
    ignore_centroid1=SolverOptionMeta(Bool, false,
        "Ignore beam-1 slice centroids in Gaussian moments."; category=:physics),
    ignore_centroid2=SolverOptionMeta(Bool, false,
        "Ignore beam-2 slice centroids in Gaussian moments."; category=:physics),
    longitudinal_kick=SolverOptionMeta(Bool, true,
        "Apply the canonical synchro-beam longitudinal kick."; category=:physics),
    virtual_drift=SolverOptionMeta(Union{Symbol,AbstractVirtualDrift}, HirataParaxialDrift(),
        "Collision-point virtual-drift Hamiltonian."; category=:physics),
    include_sigma_xy=SolverOptionMeta(Bool, false,
        "Include the full coupled transverse slice covariance."; category=:physics),
    # `consumer` names the receipt emitted by the code that BRANCHES on this
    # value, not the solver dump (2026-08-05_b audit, U4-6). Without it the
    # option fell back to `:solver_runtime`, whose receipt is
    # `solver_configuration(solver)` -- a verbatim copy of the object the
    # contract had just constructed, emitted before any backend dispatch. The
    # effectiveness check "the value reached a runtime consumer" was therefore
    # true by construction: if the CUDA soft-Gaussian route stopped reading
    # `batch_mode` tomorrow, both halves of the check would still hold. This is
    # the very option the contract's docstring cites as its motivating defect.
    # ONE keyword, one meaning, both backends (2026-09-04). `batch_mode` was
    # CUDA-only because the CPU collide never batched; now that it does, the
    # switch is this field rather than a CPU-shaped sibling, `supported_backends`
    # names both, and `consumer` names a receipt BOTH routes emit -- the CUDA
    # ones alongside `:cuda_gaussian_algorithm`, which keeps carrying the rest
    # of the device algorithm. A backend-tagged consumer symbol could not have
    # certified the CPU half: `_solver_contract_receipt_carries` filters
    # receipts by backend before it looks at the name.
    batch_mode=SolverOptionMeta(Symbol, :wavefront,
        "Slice-pair scheduling mode (:sequential or :wavefront); read on both backends, and the two schedules agree bit for bit.";
        supported_backends=(CPUThreadsBackend, CUDABackend), category=:performance,
        consumer=:gaussian_pair_schedule),
    luminosity_schedule=SolverOptionMeta(Union{Nothing,AbstractSchedule}, nothing,
        "Schedule for luminosity REPORTING; nothing reports every turn. Evaluation is an inseparable free by-product of the kick for this solver, so unscheduled turns still apply identical kicks, return NaN, and leave no row in the artifact's channel.";
        category=:diagnostic),
)

solver_option_schema(::Type{<:GaussianPoissonSolver}) = _GAUSSIAN_SOLVER_OPTION_SCHEMA

"""
Alias for `GaussianPoissonSolver`, the sliced soft-Gaussian strong-strong
collision solver; see that type's docstring for the option set.
"""
const StrongStrongGaussianPoissonSolver = GaussianPoissonSolver

function _solver_transverse_extent(::Type{T}, value) where {T<:Real}
    requested = if value isa Real
        (value, value)
    elseif value isa Tuple && length(value) == 2 &&
           value[1] isa Real && value[2] isa Real
        value
    else
        throw(ArgumentError(
            "min_transverse_extent must be a real scalar or a two-real tuple; got $(repr(value))."))
    end
    extent = (T(requested[1]), T(requested[2]))
    all(isfinite, extent) && all(>=(zero(T)), extent) || throw(ArgumentError(
        "min_transverse_extent values must be finite and nonnegative; got $(repr(value))."))
    return extent
end

"""
    PICPoissonSolver(; kbb1=nothing, kbb2=nothing, luminosity_scale=nothing,
                      grid=(128, 128), deposit_method=:CIC,
                      green_type=:integrated,
                      slice_interpolation=:linear,
                      grid_extent=:extrema, grid_extent_sigma=6.0,
                      min_transverse_extent=(0.0, 0.0), grid_quantize=0.0,
                      green_cache=true,
                      green_cache_min_ratio=0.50,
                      green_cache_growth=0.25,
                      longitudinal_kick=true,
                      batch_mode=:wavefront,
                      cuda_async=true,
                      cuda_batch_fft=true,
                      cuda_wavefront_fft=true,
                      cuda_indexed_wavefront=true,
                      luminosity_grid=nothing,
                      luminosity_deposit_method=nothing,
                      luminosity_schedule=nothing,
                      slicing=LongitudinalSlicing(),
                      slicing1=nothing, slicing2=nothing,
                      field_derivative=:second, interaction_grid=:slice_pair,
                      backend_configurations=())

`backend_configurations` is the ONLY way to attach a `CUDAPICLaunchConfig` and
so to set the per-family CUDA thread counts; it takes a tuple of backend
configuration objects. It went unmentioned in this docstring, and
`CUDAPICLaunchConfig`'s own docstring does not say how to attach it either, so
its only public appearance was a line in `docs/current_runtime.md`
(2026-08-05_b audit, U5-15):

    PICPoissonSolver(; grid=(128, 128),
                     backend_configurations=(CUDAPICLaunchConfig(kick_threads=256),))

Grid particle-in-cell strong-strong collision solver. Each directed slice-pair
interaction deposits the source slice onto a transverse mesh at the left and
right longitudinal boundaries of the field slice, solves the open 2D Poisson
problem by zero-padded FFT convolution with a logarithmic Green function,
interpolates the transverse field onto the field particles according to their
longitudinal coordinates, and applies the resulting kick.

If `longitudinal_kick=true`, the field particles also receive the
potential-difference longitudinal kick and the corresponding virtual-drift
`pz` terms used by the Hirata-map branch of the reference PIC algorithm.
This is the default. Set `longitudinal_kick=false` for a transverse-only map.

!!! warning "`green_type=:lattice` is EXPERIMENTAL"
    `:lattice` is provided for **flat-beam field-accuracy studies only**. It is
    **not recommended for production tracking**: it costs 1.74x runtime and
    ~645 MB at `grid=(128,128)`, and its benefit is in *systematic* field error,
    which is not expected to change shot-noise-driven multi-turn results. It is
    correct and covered by CPU/CUDA parity tests, but it is not a supported
    production configuration and its caching behaviour may change.

`green_type=:lattice` inverts the five-point discrete Laplacian exactly instead
of discretizing the continuum `-ln r`. Derivation, measurements and the cost
analysis are in `docs/theory/pic_free_space_kernels.md` Sections 3.4-3.5.

It is **better for flat beams and worse for round ones**: at the 11:1 production
aspect ratio the median field error is 1.30x lower than `:integrated` (1.48x if
the aspect ratio is matched exactly) and 1.37x lower at 25:1, but up to 2.8x
*worse* for round beams, because the kernel contributes essentially none of the
round-beam error.

The cost is the reason for the experimental label. The kernel depends on the
aspect ratio `hx/hy` and is cached per `(grid, aspect)`, but production generates
hundreds of distinct aspect ratios (306 in an 18-turn, 15-slice run), and the
quantization cannot be coarsened to shrink that: beyond ~2% aspect error the
lattice kernel is *worse* than `:integrated`. Measured on CUDA at 1.024M
particles/beam, 15 slices: 0.191 -> 0.249 s/turn at grid 64 (1.30x) and
0.253 -> 0.440 s/turn at grid 128 (1.74x). The table cache is capped to bound
memory, and the cap must stay generous -- a small cap thrashes and the cost rises
to 6.8x a turn.

`:lattice` requires integer-aligned interaction grids and therefore cannot be
combined with the half-cell offset that `:standard` uses; it throws rather than
silently producing a wrong kernel.

`deposit_method` may be `:CIC` or `:TSC`. `green_type` may be `:integrated`,
`:standard`, or the experimental `:lattice` described above; the integrated Green
function is the robust default and uses a cell-integrated logarithmic kernel. **`:standard` is unsuitable for flat beams**:
at 25:1 aspect ratio its p95 field error is ~17x the integrated kernel's (and
~3x the median), while for round beams the two are indistinguishable.

`field_derivative` selects the finite-difference order used to obtain
`E = -grad(phi)` on the mesh. `:second` (default) is the two-point central
stencil and is bit-compatible with all results recorded before this option
existed. `:fourth` uses the four-point central stencil in the interior, which
lowers the median field error by ~1.6x at production grids for negligible cost
(the derivative is <1% of a turn). It does not reach the 4x a pure fourth-order
step would suggest, because the CIC deposition and interpolation are themselves
second order and dominate the remaining error.

`slice_interpolation` selects how the source-slice field is reconstructed between
longitudinal solve nodes. `:linear` (default) solves at the two field-slice
boundaries and blends linearly; it is bit-compatible with all results recorded
before this option existed. `:quadratic` adds a third solve at the slice midpoint
and uses the quadratic Lagrange basis, which
1. lowers the transverse interpolation error from `O(dz^2)` to `O(dz^3)`, and
2. replaces the longitudinal kick's per-slice constant with a `z`-linear form,
   cutting its slice-boundary discontinuity from `O(dz)` to `O(dz^3)`.

Both nodes at the slice boundaries are retained, so the transverse kick stays
continuous across slice boundaries in either mode. The cost is one extra field
solve per slice pair per direction (~50% of the field-solve stage); the cached
slice-pair Green FFT is reused by the third plane. Measured CPU turn-time
penalty is 1.01x-1.14x and *falls* with particle count as deposition and the
kick loop come to dominate: **+5%** at 1M particles/beam, 15 slices, grid 128. Point 2 is the main reason to
enable it: with `:linear` the longitudinal kick is a discontinuous sawtooth in
`z`, which synchrotron motion samples and which can drive artificial emittance
growth. Derivation and error constants are in
`docs/theory/slice_longitudinal_interpolation.md`; measure with
`validation/slice_longitudinal_zscan.jl`.

On CUDA, `:quadratic` runs on the sequential non-async route and on the
batched-FFT routes — including the production indexed wavefront — via a
6-planes-per-pair path (L/M/R per direction with a per-plane Green stack,
the same mechanism as `interaction_grid = :node`). The one unsupported CUDA
combination is the non-batched async route (`cuda_async=true` with
`cuda_batch_fft=false`), which throws rather than dropping the midpoint plane.

`interaction_grid` controls transverse mesh sizing. `:slice_pair` (default) sizes
the mesh from each slice pair's own particle bounding box, which is bit-compatible
with earlier results but makes the mesh — and therefore the PIC discretization
error — differ between adjacent field slices, so the transverse kick jumps at every
slice boundary (measured `~1e-3` relative, about 5x the longitudinal interpolation
error beside it). `:source_slice` sizes one mesh from the union over all field
slices sharing a source slice, so adjacent field slices reuse it and the jump
disappears (measured `1e-3` -> `2e-9` relative). Cells coarsen by 11-36% in
exchange, raising the smooth `O(h^2)` field error.

`:source_slice` is also **faster**: it collapses the Green cache from
450 entries to 30 at 15 slices, lifting the hit rate from 0.68 to 0.97, which is
worth 0.61x turn time at 100k particles/grid 64 and 0.90x at 1M/grid 128. In the
multi-turn test it lowered artificial vertical emittance growth by 8% (electron)
and 31% (proton), the only option resolved on both beams.

!!! warning "Check BOTH collision directions before enabling"
    The shared mesh must cover the source slice drifted across the field beam's
    **entire** longitudinal range, and a drifted slice grows as
    `sigma * sqrt(1 + (s/beta*)^2)`. The drift span is set by the *field* beam's
    bunch length while the blow-up is evaluated on the *source* beam's optics, so
    the governing ratio is `sigma_z,field / beta*,source` — and a collider runs
    both directions every turn.

    For EIC-like parameters (electron `sigma_z=7mm, beta*_y=56mm`; proton
    `sigma_z=60mm, beta*_y=72mm`), measured `hy` coarsening against the
    per-slice-pair mesh at 15 slices:

        proton source -> electron field   ratio 0.10   hy 1.26-1.32
        electron source -> proton field   ratio 1.07   hy 2.70

    So even this "mild" case pays 2.7x vertical coarsening — roughly 7x worse
    `O(h^2)` field error — in one of its two directions. Measured emittance growth
    still fell (see the history record), so the discontinuity removal won on net
    at `grid=(64,64)`; that balance is **not** verified at production grids, where
    the systematic `h^2` term matters more relative to the discontinuity.

    Rule of thumb: safe below `sigma_z,field/beta*,source ~ 0.5`, needs measuring
    above ~1. The proper fix is to index the mesh by the interpolation *node*
    rather than the slice, which restores exact continuity at every boundary
    without any union over the field beam; see the grid-determination
    program, complete, in `docs/history/todo_ledger_archive.md`.

`grid_extent` selects how a slice's mesh extent is estimated. `:extrema` (default)
uses the sample min/max: it always covers every particle, but an extremum is
`O(1)`-noisy (~5% jitter, measured), and that jitter is what makes adjacent slices
and consecutive turns get different meshes. `:sigma` uses `centroid +-
grid_extent_sigma * sd`, whose noise is `O(1/sqrt(n))` -- measured 4-8x stabler.
`:sigma` does **not** guarantee coverage; particles outside the mesh are dropped
by the zero-weight branch in the deposition stencil and counted, never silently
smeared onto the boundary cell.

`grid_quantize` snaps the mesh extent to a `2^q` ladder and origins to whole cells
(`0` disables). A *nearly* identical mesh still produces a full-size
discretization jump, so what matters is collapsing meshes onto exactly equal
values: at `q = 0.125` with `:sigma`, 225 distinct slice-pair meshes become 7.

`green_cache` is `true` (the default) or `false`. On, the Green FFTs persist
across turns in the solver's workspace, one entry per mesh the
`interaction_grid` defines: per slice pair and beam-beam direction under
`:slice_pair` (reused for the left/right source-boundary charge planes),
per source slice and direction under `:source_slice`, and per source slice,
direction and node under `:node` (per direction, the source beam's slices
times the other beam's nodes: `nslices1 * (nslices2 + 1) + nslices2 * (nslices1 + 1)`
entries in all; every node mesh is decided at collide start from the turn-start
boxes it is sized from, so the decision does not depend on the pair schedule,
and on a multi-process run from the exchanged boxes, so every rank holds the
same cache). An entry is reused while the current source and
field domains still fit inside its grids. `green_cache_min_ratio` controls
when a cached grid is considered too large for the current domain; a value of
`0.50` means the current requested width and height must both be at least half
of the cached width and height. `green_cache_growth` is the fractional grid
enlargement used when building or rebuilding an entry; a value of `0.25` builds
a grid 1.25 times larger than the current request. The cache is therefore NOT
pure memoization: a reused entry evaluates the Green function on a larger
domain than the request (measured 1.96e-3 relative in coordinates at the
default growth, against `green_cache = false`; under `:node`, 3.2e-3 relative
in coordinates (worst coordinate array, `norm(d) / norm(ref)`) and 3.0e-4 in
luminosity after six turns at 150k particles per beam, 15 slices, grid 128,
CPU, where `:slice_pair` measured 3.3e-3 and 2.8e-4 on the same beams, plan
step 5). Over a long run the held mesh biases the luminosity: at the
strong-strong example's production point (1M electrons, 400k protons, 1124
turns, five seeds, CPU) the default growth against an uncached run on the
same effective cells gives a mean luminosity 0.099 % higher (t = 19.5) and a
turn-to-turn spread 3.9 % smaller, the proton tune footprint equal to 0.05 %
of the beam-beam tune shift (plan step 8, unit ST); a luminosity compared at
the 1e-3 level names its cache setting. `green_cache_growth = 0` is
EXACT reuse: an entry is built on the request itself and reused only when a
later request is the same mesh, so the result is the uncached one bit for bit
(on the CPU; on CUDA within the run-to-run floor of its atomic deposits and, on
the slice-pair wavefront routes, the last ulp by which the per-pair Green build
differs from the fused one `green_cache = false` takes), and
`green_cache_min_ratio` is not read. Exact reuse pays off where meshes repeat
exactly, as `grid_quantize > 0` makes them. The spellings `green_cache =
:slice_pair` and `:none` and the knobs `slice_pair_green_min_ratio` and
`slice_pair_green_growth` were removed with the switch (owner decision 19) and
are refused by name.
`batch_mode` may be `:sequential` or `:wavefront`, on either backend. Sequential
mode runs one slice pair at a time in collision-time order. Wavefront mode
groups ready, non-overlapping slice pairs with `collision_pair_batches` and
reproduces the sequential result bit for bit; on CPU the batch is the pair-level
parallelism (each pair of a batch on its own workspace, up to the policy's
worker count; a one-worker pool still runs the batches, one pair at a time,
with the inner maps handed the whole pool), on CUDA it is the batched-FFT
wavefront route. `interaction_grid=:source_slice` cannot batch -- its mesh is a
union over the partner beam taken at first use -- so under it the run stays
sequential whatever `batch_mode` says, and the configuration report marks the
option inactive. Both backends record a `:pic_pair_schedule` receipt of one shape
(`_pic_pair_schedule_receipt`) whose `batch_mode` is the schedule that RAN and
whose `requested` is the field.
The CUDA execution options are explicit solver configuration. `cuda_async`
enables overlapping CUDA field work, `cuda_batch_fft` enables batched FFT
solves, `cuda_wavefront_fft` enables the wavefront FFT path, and
`cuda_indexed_wavefront` operates directly through slice indices without
reordering canonical particle storage. Shell examples may map environment
variables into these constructor options; runtime code does not read them.
`luminosity_schedule` may be `nothing` or a schedule such as
`EveryNSteps(step=10)` or `AtTurns([0, 100])`. `nothing` computes luminosity
on every turn. When the schedule does not run, PIC still applies beam-beam
kicks but returns `NaN` for luminosity to mark that it was intentionally not
computed. `StrongStrongTask` does not write those skipped turns to its
luminosity output file; the file contains only evaluated turns. A luminosity
that evaluates to `NaN` on a scheduled turn is still written so numerical
failures remain visible and are not confused with schedule skips.
The first output row contains `turn` followed by collision labels in line
order, so each luminosity column remains identifiable for multiple IPs.
`luminosity_grid` may be `nothing` or a transverse `(nx, ny)` mesh. `nothing`
inherits the dimensions of `grid`, preserving the historical behavior; the
luminosity deposition workspace remains separate from the force grids. An
explicit value changes only luminosity deposition and does not change the PIC
force solve.
`luminosity_deposit_method` may be `nothing`, `:CIC`, or `:TSC`. `nothing`
inherits `deposit_method`; an explicit method changes only luminosity
deposition. This keeps force and luminosity deposition consistent by default
while allowing controlled quadrature studies.

CUDA execution uses atomic grid deposition and CUDA FFT convolution. The first
CUDA implementation is correctness-oriented; later versions may replace atomic
deposition with binned or tiled reductions for dense beams.

`kbb1` and `kbb2` are the physical kick scales, using the same convention as
`GaussianPoissonSolver` and `ThinStrongBeam`:

```julia
kbb1 = beam1.charge * beam2.charge * beam1.r0 * beam2.npart * beam1.mc2 / beam1.E0
kbb2 = beam1.charge * beam2.charge * beam2.r0 * beam1.npart * beam2.mc2 / beam2.E0
```

If either is `nothing` it is derived from each beam's reference and population
(`beam.reference`, `beam.npart`, in the coordinate type). Because PIC builds the
field by depositing the source beam's macroparticles, the physical scale is
divided internally by the source macroparticle count; a user-supplied override
therefore means the same physical quantity as it does for `GaussianPoissonSolver`.
`luminosity_scale` overrides the PIC grid-overlap luminosity normalization
`beam1.npart * beam2.npart / (n_macro1 * n_macro2)`; it differs in form from the
soft-Gaussian sampled estimator because PIC deposits both beams onto grids. The
counts are the beams' FULL macroparticle counts, dead particles included: a
dead particle stops depositing and the bunch carries proportionally less
charge, so the luminosity follows the charge. Since the owner's ruling of
2026-11-28 the soft-Gaussian and spectral solvers share this charge-reducing
convention (their slice weights and luminosity scales divide by the whole
count, `LongitudinalSlices.total`); until then they renormalized to the live
count.

Precision: one numeric type through a collision, the solver's (the owner's
rules of 2026-12-07 and 2026-12-24), defined when it is constructed.
`PICPoissonSolver{Float32}(; ...)` runs in Float32. Float64 beams collide
through Float32 copies and receive the change of each coordinate, so the line
stays in Float64 (`docs/design/float32_solver_on_float64_beams.md`). A Float64
solver on Float32 beams is refused by name (`_resolve_solver_type`). The untyped `PICPoissonSolver(; ...)` takes the
beams' type at compile, every value given converted to it (a value that would
become `Inf` or zero there is refused by name). Kicks, moments and the luminosity
are all in that one type on every route of both backends: Float32 beams give a
Float32 luminosity. On Float32 beams the overlap is therefore a Float32 overlap:
measured on the CPU 5.0e-7 (grid 32, 4000 particles) to 2.9e-6 (grid 128,
100,000 particles) relative from the same coordinates widened to Float64 (plan
step 6, review lead R2b-2; up to 5.1e-6 at grid 256), and a scale times overlap
beyond `floatmax(Float32)` (3.4e38) is non-finite -- `Inf` on the CPU routes,
`NaN` on the CUDA routes, which scale each overlap cell before summing (a zero
cell times an `Inf` scale; plan step 7's review, lead R2-5) -- which `StrongStrongTask` warns
once per task and collision, by name, and records (`_warn_nonfinite_luminosity`);
build the beams in `Float64` for a luminosity beyond that range. Until the rule
the PIC luminosity was returned as `Float64` on every route (2026-08-07 neighbour
audit, N7) and a stated Float64 `luminosity_scale` kept the CPU overlap of
Float32 beams in Float64 (plan step 6, review lead R2-1).

On `Float64` beams the CPU and CUDA collides agree at the backend contract's
1e-10 class (measured 8e-14 of a plane's largest value). On `Float32` beams
they differ by CUDA's own run-to-run spread, the float-atomic deposit's
reordering in Float32, not a backend difference (2026-10-18 audit, F-27): the
CPU/CUDA gap measured 0.6 to 1.5 times the spread between CUDA runs of the same
configuration per plane and norm-relative over the coordinates, and 0.6 to 4.8
times in the luminosity, at every point of plan step 6's sweep (RTX 4500 Ada,
the suite's fixture: 3 `:normal_quantile` slices, 2 turns, derived scales,
`longitudinal_kick = true`; grids 32, 64, 128, 256; 4000 and 50,000 particles
per beam; the wavefront and sequential routes; three CUDA runs per point). The
spread is not one class: it grows as the grid refines and as the particles per
cell fall -- from 5e-5 of a plane's largest value at grid 32 to 1.5e-2 at grid
256 with 4000 particles, 3e-3 with 50,000. So the class is declared at its
measured points, as (of a plane's largest value, norm-relative over the
coordinates, relative in the luminosity):

- grid 32, 4000 + 4000 particles: 2e-4, 1e-5, 2e-6 (measured at most 5.2e-5,
  1.4e-6, 3.8e-7; CUDA against itself 7.2e-5, 1.3e-6, 3.1e-7);
- the default grid 128, 50,000 + 50,000 particles: 2e-3, 4e-5, 1e-5 (measured at
  most 4.8e-4, 9.0e-6, 2.0e-6; CUDA against itself 4.6e-4, 7.1e-6, 1.3e-6).

Elsewhere the class is a small multiple of the spread at that point (the gap
measured 0.6 to 1.5 times it for the coordinates and up to 4.8 times in the
luminosity, plan step 6's sweep above; review lead R2b-3), measured by running
CUDA at least twice (review lead R2-2 of plan step 6: the grid-32 bounds, declared as THE
class, were exceeded 2x at grid 128 and up to 13x at grid 256, by CUDA against
itself as much as by the CPU). The suite's "Float32 beams: CPU and CUDA PIC
agree at the declared Float32 class at its two measured points, the size of
CUDA's own run-to-run spread (F-27)" holds both points and, at the default
grid, the gap within the larger of four times the spread measured in the same
run and the point's declared class, so a deterministic CUDA deposit (a spread
of zero, an improvement) is held to the class rather than failed.

`min_transverse_extent` is a physical lower bound on the unpadded interaction
mesh width in `(x, y)`, in the same length units as the particle coordinates. A
scalar applies to both axes. The default `(0, 0)` leaves every nonzero extent
data-derived. A zero-width axis is not a well-defined 2D PIC problem and is
rejected unless a positive bound is supplied for that axis.

`slicing` applies the same longitudinal slicing to both beams. Use `slicing1`
and `slicing2` to specify different slicing configurations for beam 1 and beam
2.
"""
struct PICPoissonSolver{T<:Real} <: AbstractPoissonSolver
    kbb1::Union{Nothing,T}
    kbb2::Union{Nothing,T}
    luminosity_scale::Union{Nothing,T}
    grid::Tuple{Int,Int}
    deposit_method::Symbol
    green_type::Symbol
    green_cache::Bool
    field_derivative::Symbol
    slice_interpolation::Symbol
    interaction_grid::Symbol
    grid_extent::Symbol
    grid_extent_sigma::T
    min_transverse_extent::Tuple{T,T}
    grid_quantize::T
    green_cache_min_ratio::T
    green_cache_growth::T
    longitudinal_kick::Bool
    batch_mode::Symbol
    cuda_async::Bool
    cuda_batch_fft::Bool
    cuda_wavefront_fft::Bool
    cuda_indexed_wavefront::Bool
    luminosity_grid::Union{Nothing,Tuple{Int,Int}}
    luminosity_deposit_method::Union{Nothing,Symbol}
    luminosity_schedule::Union{Nothing,AbstractSchedule}
    slicing::LongitudinalSlicing
    slicing1::LongitudinalSlicing
    slicing2::LongitudinalSlicing
    requested_slicing1::Union{Nothing,LongitudinalSlicing}
    requested_slicing2::Union{Nothing,LongitudinalSlicing}
    backend_configurations::Tuple
    # `:chosen` (the typed constructor), `:untyped` (the untyped one, before it
    # meets beams) or `:derived` (rebuilt in the beams' type at compile; the
    # beams' type at compile), `_resolve_solver_type`. Not an option.
    type_source::Symbol
end

function PICPoissonSolver{T}(; kbb1=nothing, kbb2=nothing,
                             luminosity_scale=nothing,
                             grid=(128, 128),
                             deposit_method::Symbol=:CIC,
                             green_type::Symbol=:integrated,
                             green_cache=true,
                             field_derivative::Symbol=:second,
                             slice_interpolation::Symbol=:linear,
                             interaction_grid::Symbol=:slice_pair,
                             grid_extent::Symbol=:extrema,
                             grid_extent_sigma=6.0,
                             min_transverse_extent=(0.0, 0.0),
                             grid_quantize=0.0,
                             green_cache_min_ratio=0.50,
                             green_cache_growth=0.25,
                             longitudinal_kick=true,
                             batch_mode::Symbol=:wavefront,
                             cuda_async=true,
                             cuda_batch_fft=true,
                             cuda_wavefront_fft=true,
                             cuda_indexed_wavefront=true,
                             luminosity_grid=nothing,
                             luminosity_deposit_method::Union{Nothing,Symbol}=nothing,
                             luminosity_schedule::Union{Nothing,AbstractSchedule}=nothing,
                             slicing::LongitudinalSlicing=LongitudinalSlicing(),
                             slicing1=nothing,
                             slicing2=nothing,
                             backend_configurations=(),
                             kwargs...) where {T<:Real}
    # The removed spellings first, by name (owner decision 19; the one table
    # `_REMOVED_OPTION_SPELLINGS`), then any other unknown keyword by name.
    _refuse_removed_option_spellings(:PICPoissonSolver, kwargs; source="PICPoissonSolver")
    _refuse_removed_option_value(:PICPoissonSolver, :green_cache, green_cache; source="PICPoissonSolver")
    _refuse_unknown_keywords(kwargs; source="PICPoissonSolver", known=keys(_PIC_SOLVER_OPTION_SCHEMA))
    # Checked, not typed: a `::Bool` keyword answers a wrong type with Julia's
    # unnamed "non-boolean used in boolean context" (docs/experiences.md, "A
    # typed keyword is not a named refusal"); every switch through `_require_bool`.
    _require_bool("PICPoissonSolver", :green_cache, green_cache)
    _require_bool("PICPoissonSolver", :longitudinal_kick, longitudinal_kick)
    _require_bool("PICPoissonSolver", :cuda_async, cuda_async)
    _require_bool("PICPoissonSolver", :cuda_batch_fft, cuda_batch_fft)
    _require_bool("PICPoissonSolver", :cuda_wavefront_fft, cuda_wavefront_fft)
    _require_bool("PICPoissonSolver", :cuda_indexed_wavefront, cuda_indexed_wavefront)
    s1 = slicing1 === nothing ? slicing : slicing1
    s2 = slicing2 === nothing ? slicing : slicing2
    min_ratio = T(green_cache_min_ratio)
    growth = T(green_cache_growth)
    zero(T) < min_ratio <= one(T) || throw(ArgumentError(
        "green_cache_min_ratio must be in (0, 1]; got $(green_cache_min_ratio)."
    ))
    (isfinite(growth) && growth >= zero(T)) || throw(ArgumentError(
        "green_cache_growth must be finite and non-negative; got $(green_cache_growth)."
    ))
    grid_value = (Int(grid[1]), Int(grid[2]))
    all(>=(5), grid_value) || throw(ArgumentError(
        "PICPoissonSolver grid dimensions must both be at least 5; got $(grid)."))
    deposit_method in _PIC_DEPOSIT_METHODS || throw(ArgumentError(
        "deposit_method must be one of $(join(repr.(_PIC_DEPOSIT_METHODS), " or ")); got $(repr(deposit_method))."))
    green_type in _PIC_GREEN_TYPES || throw(ArgumentError(
        "green_type must be one of $(join(repr.(_PIC_GREEN_TYPES), " or ")); got $(repr(green_type))."))
    field_derivative in (:second, :fourth) || throw(ArgumentError(
        "field_derivative must be :second or :fourth; got $(repr(field_derivative))."))
    slice_interpolation in (:linear, :quadratic) || throw(ArgumentError(
        "slice_interpolation must be :linear or :quadratic; got $(repr(slice_interpolation))."))
    grid_extent in (:extrema, :sigma) || throw(ArgumentError(
        "grid_extent must be :extrema or :sigma; got $(repr(grid_extent))."))
    T(grid_extent_sigma) > zero(T) || throw(ArgumentError(
        "grid_extent_sigma must be positive; got $(grid_extent_sigma)."))
    extent_floor = _solver_transverse_extent(T, min_transverse_extent)
    T(grid_quantize) >= zero(T) || throw(ArgumentError(
        "grid_quantize must be non-negative (0 disables); got $(grid_quantize)."))
    interaction_grid in (:slice_pair, :source_slice, :node) || throw(ArgumentError(
        "interaction_grid must be :slice_pair, :source_slice or :node; got $(repr(interaction_grid))."))
    # `grid_extent` is consumed by `_pic_axis_extent`, which only the per-slice-pair
    # sizing path calls: `:source_slice` sizes from `_pic_union_bounds` and `:node`
    # from `_pic_build_node_grids!`, both plain min/max. A non-default value here
    # was accepted and produced bit-identical results. Caught at construction
    # because the incompatibility is static, unlike the backend/route checks in
    # `_require_cuda_pic_options`; `_validate_pic_solver` repeats it at collide
    # time, as it does for every other option validated here.
    (interaction_grid === :slice_pair || grid_extent === :extrema) || throw(ArgumentError(
        "grid_extent = $(repr(grid_extent)) is not implemented for interaction_grid = " *
        "$(repr(interaction_grid)): that mode sizes its mesh from the union/per-node " *
        "extrema of its own particle sets and applies no extent estimator, so a " *
        "non-default value would be silently ignored. Use interaction_grid = " *
        ":slice_pair, or set grid_extent = :extrema."))
    batch_mode in (:sequential, :wavefront) || throw(ArgumentError(
        "batch_mode must be :sequential or :wavefront; got $(repr(batch_mode))."))
    lum_grid = luminosity_grid === nothing ? nothing :
        (Int(luminosity_grid[1]), Int(luminosity_grid[2]))
    lum_grid === nothing || all(>=(3), lum_grid) || throw(ArgumentError(
        "luminosity_grid dimensions must both be at least 3; got $(luminosity_grid)."
    ))
    (luminosity_deposit_method === nothing ||
     luminosity_deposit_method in _PIC_DEPOSIT_METHODS) ||
        throw(ArgumentError(
            "luminosity_deposit_method must be nothing or one of $(join(repr.(_PIC_DEPOSIT_METHODS), " or ")); got $(repr(luminosity_deposit_method))."
        ))
    configs = Tuple(backend_configurations)
    all(config -> config isa CUDAPICLaunchConfig, configs) || throw(ArgumentError(
        "PIC backend_configurations currently accepts only CUDAPICLaunchConfig values"))
    count(config -> config isa CUDAPICLaunchConfig, configs) <= 1 || throw(ArgumentError(
        "PICPoissonSolver accepts at most one CUDAPICLaunchConfig"))
    return PICPoissonSolver{T}(
        _optional_solver_value(T, :kbb1, kbb1),
        _optional_solver_value(T, :kbb2, kbb2),
        _optional_solver_value(T, :luminosity_scale, luminosity_scale),
        grid_value,
        deposit_method,
        green_type,
        green_cache,
        field_derivative,
        slice_interpolation,
        interaction_grid,
        grid_extent,
        T(grid_extent_sigma),
        extent_floor,
        T(grid_quantize),
        min_ratio,
        growth,
        longitudinal_kick,
        batch_mode,
        cuda_async,
        cuda_batch_fft,
        cuda_wavefront_fft,
        cuda_indexed_wavefront,
        lum_grid,
        luminosity_deposit_method,
        luminosity_schedule,
        slicing,
        s1,
        s2,
        slicing1,
        slicing2,
        configs,
        :chosen,
    )
end

PICPoissonSolver(; kwargs...) = _with_type_source(PICPoissonSolver{Float64}(; kwargs...), :untyped)
_solver_numeric_type(::PICPoissonSolver{T}) where {T} = T
_solver_field_workspace_type(::PICPoissonSolver, backend, ::Type{T}) where {T} = T
_solver_field_workspace_reason(::Type{<:PICPoissonSolver}) =
    "the PIC field mesh (deposit, Green function FFT, field) is in the collision's type on both backends " *
    "(the :lattice Green function is tabulated once in Float64 and rounded into it)"

# ONE source for the PIC deposition/interpolation methods: the constructor's
# `deposit_method` and `luminosity_deposit_method` checks, `_validate_pic_solver`
# (pic_cpu.jl) and the backend-consistency contract's own refusals
# (Contracts.jl) all read this tuple, and the suite's sweep holds the literal to
# this one site (2026-10-18 audit, F-25: three hand copies in src/, two more in
# the suite's loops). The CUDA launch sites encode the method as its position in
# this tuple through `_pic_deposit_code` below, and the kernels decode it against
# `_PIC_DEPOSIT_CODE_CIC`.
const _PIC_DEPOSIT_METHODS = (:CIC, :TSC)

"""
    _pic_deposit_code(method::Symbol) -> Int32

The device code of a PIC deposit method: its position in `_PIC_DEPOSIT_METHODS`
(`:CIC` = 1, `:TSC` = 2), the `method_code::Int32` argument every CUDA deposit,
field-interpolation and luminosity kernel takes. Every CUDA launch site calls
this; the kernels compare against `_PIC_DEPOSIT_CODE_CIC`, derived here too, so
the encoding and the decoding read one tuple. Until plan step 4 (owner decision
18 of 2026-12-05; batch 3 unit E's priced leftover) eighteen launch sites spelled
`Symbol(solver.deposit_method) == :CIC ? Int32(1) : Int32(2)` and eight kernels
`method_code == 1`, so a reordered or extended tuple would have kept every
refusal right and handed a kernel the wrong stencil. Host-side, an isbits
`Int32`, no allocation; a method outside the tuple is refused (the constructors
refuse it first, so this is the defensive end of the same rule).
"""
@inline function _pic_deposit_code(method::Symbol)
    i = findfirst(==(method), _PIC_DEPOSIT_METHODS)
    i === nothing && throw(ArgumentError(
        "PIC deposit method $(repr(method)) is not one of $(_PIC_DEPOSIT_METHODS); it has no CUDA kernel code."))
    return Int32(i)
end

"""The device code of `:CIC`, the branch every CUDA PIC kernel tests (`_pic_deposit_code`)."""
const _PIC_DEPOSIT_CODE_CIC = _pic_deposit_code(:CIC)

# ONE source for the PIC Green kernels, the deposit methods' twin (plan step 5,
# the leftovers row's item d): the constructor's `green_type` check and
# `_validate_pic_solver` (pic_cpu.jl) read this tuple, and the two CUDA Green
# launch sites encode the kernel as its position here through `_pic_green_code`,
# which the Green kernels decode against `_PIC_GREEN_CODE_INTEGRATED`.
const _PIC_GREEN_TYPES = (:integrated, :standard, :lattice)

"""
    _pic_green_code(green_type) -> Int32

The device code of a PIC Green kernel: its position in `_PIC_GREEN_TYPES`
(`:integrated` = 1, `:standard` = 2, `:lattice` = 3), the `green_code::Int32`
argument of `_cuda_pic_green_kernel!` and `_cuda_pic_green_stack_kernel!`. Both
CUDA launch sites call this and the kernels compare against
`_PIC_GREEN_CODE_INTEGRATED`, derived here too (`:lattice` is built on the host
and never reaches a kernel; the kernels' other branch is `:standard`). Until
plan step 5 both sites spelled `Symbol(solver.green_type) == :integrated ?
Int32(1) : Int32(2)` and both kernels `green_code == Int32(1)`. Host-side, an
isbits `Int32`, no allocation; a kernel outside the tuple is refused (the
constructor refuses it first, so this is the defensive end of the same rule).
"""
@inline function _pic_green_code(green_type)
    g = Symbol(green_type)
    i = findfirst(==(g), _PIC_GREEN_TYPES)
    i === nothing && throw(ArgumentError(
        "PIC green_type $(repr(g)) is not one of $(_PIC_GREEN_TYPES); it has no CUDA kernel code."))
    return Int32(i)
end

"""The device code of `:integrated`, the branch both CUDA PIC Green kernels test (`_pic_green_code`)."""
const _PIC_GREEN_CODE_INTEGRATED = _pic_green_code(:integrated)
"""The device code of `:standard`, the kernels' other decoded branch; any other code writes a NaN
table the non-finite guards report (plan step 5's review, lead R2-6). A new kernel in
`_PIC_GREEN_TYPES` extends both CUDA kernels and the CPU's `_pic_green_columns!` (the suite's
tripwire "The PIC Green kernels decode exactly the device kernel types" pins the set)."""
const _PIC_GREEN_CODE_STANDARD = _pic_green_code(:standard)

_pic_launch_solver(solver::PICPoissonSolver) = solver

_pic_luminosity_grid(solver::PICPoissonSolver) =
    solver.luminosity_grid === nothing ? solver.grid : solver.luminosity_grid

_pic_luminosity_deposit_method(solver::PICPoissonSolver) =
    solver.luminosity_deposit_method === nothing ? solver.deposit_method : solver.luminosity_deposit_method

function solver_configuration(solver::PICPoissonSolver)
    configured = _solver_configured_values(solver)
    return merge(configured, (
        slicing1=solver.requested_slicing1,
        slicing2=solver.requested_slicing2,
        resolved_slicing1=solver.slicing1,
        resolved_slicing2=solver.slicing2,
        resolved_luminosity_grid=_pic_luminosity_grid(solver),
        resolved_luminosity_deposit_method=_pic_luminosity_deposit_method(solver),
    ))
end

const _PIC_SOLVER_OPTION_SCHEMA = (
    kbb1 = SolverOptionMeta(Union{Nothing,Real}, nothing,
        "Optional beam-1 kick-scale override."; category=:physics_override),
    kbb2 = SolverOptionMeta(Union{Nothing,Real}, nothing,
        "Optional beam-2 kick-scale override."; category=:physics_override),
    luminosity_scale = SolverOptionMeta(Union{Nothing,Real}, nothing,
        "Optional luminosity normalization override."; category=:physics_override),
    grid = SolverOptionMeta(Tuple{Int,Int}, (128, 128),
        "Physical transverse PIC mesh dimensions."),
    deposit_method = SolverOptionMeta(Symbol, :CIC,
        "Particle-to-grid deposition and field-interpolation method; :CIC or :TSC."),
    green_type = SolverOptionMeta(Symbol, :integrated,
        "Open-boundary Green kernel; :integrated (cell-averaged log), :standard (node-sampled log), or :lattice (EXPERIMENTAL: exact inverse of the five-point discrete Laplacian; better for flat beams, worse for round, 1.74x runtime -- field-accuracy studies only, not production)."),
    green_cache = SolverOptionMeta(Bool, true,
        "Persist the Green FFTs across turns, one entry per mesh the interaction_grid \
defines (slice pair and direction under :slice_pair, source slice and direction under \
:source_slice, source slice, direction and node under :node, the node meshes decided at \
collide start); true or false. NOT a pure execution choice: an entry is built \
`green_cache_growth` larger than the request and reused, so the Green function is \
evaluated on a different domain than false would use. Measured 1.96e-3 relative \
coordinate difference at the default growth of 0.25 (3.2e-3 under :node at 150k \
particles per beam, 15 slices, grid 128, where :slice_pair gave 3.3e-3); growth = 0 is exact reuse (an \
entry reused only for the same mesh), the uncached result bit for bit on the CPU. \
Replaces :slice_pair (true) and :none (false), refused by name.";
        category=:accuracy_performance),
    field_derivative = SolverOptionMeta(Symbol, :second,
        "Finite-difference order used to take E = -grad(phi) on the mesh; :second (default, \
bit-compatible) or :fourth (~1.6x lower median field error for ~0 extra cost).";
        category=:accuracy_performance),
    slice_interpolation = SolverOptionMeta(Symbol, :linear,
        "Longitudinal interpolation of the slice field between solve nodes; :linear \
(default, bit-compatible: two solves at the field-slice boundaries) or :quadratic \
(three solves adding the slice midpoint; transverse interpolation error drops from \
O(dz^2) to O(dz^3) and the longitudinal kick becomes z-linear instead of a \
discontinuous per-slice constant, for ~50% more field-solve work). See \
docs/theory/slice_longitudinal_interpolation.md.";
        category=:accuracy_performance),
    interaction_grid = SolverOptionMeta(Symbol, :slice_pair,
        "Transverse interaction-mesh sizing; :slice_pair (default, bit-compatible: \
each source/field slice pair gets a mesh sized to its own particle bounding box), \
:source_slice (all field slices sharing a source slice share one mesh sized to \
their union -- removes the boundary discontinuity and is faster, but coarsens \
cells by the field beam's hourglass factor, up to 2.7x on production EIC \
parameters), or :node (one mesh per interpolation NODE, shared by the two slices \
adjacent to it -- removes the discontinuity with only ~1.05-1.12x coarsening and \
no hourglass sensitivity, at +50% field-solve work). See \
docs/theory/slice_longitudinal_interpolation.md Sections 5, 10.2 and 10.4.";
        category=:accuracy_performance),
    grid_extent = SolverOptionMeta(Symbol, :extrema,
        "How the transverse mesh extent is estimated from a slice's particles; \
:extrema (default, bit-compatible: sample min/max, always covers every particle \
but is O(1)-noisy -- measured ~5% slice-to-slice and turn-to-turn jitter) or \
:sigma (centroid +- grid_extent_sigma * sd, O(1/sqrt(n)) noise, measured 4-8x \
stabler; does not guarantee coverage, so out-of-range particles are dropped and \
counted). A :quantile estimator was measured and removed as strictly worse. See \
validation/pic_grid_extent_stability.jl.";
        category=:accuracy_performance),
    grid_extent_sigma = SolverOptionMeta(Real, 6.0,
        "Half-width of the :sigma mesh extent in standard deviations. The default 6 \
keeps dropped charge below ~1e-5 for a 5-sigma-cutoff beam; dropping a fraction f \
of charge at radius R costs a field error ~ f*(sigma/R), so f must stay small.";
        category=:accuracy_performance, dependencies=(:grid_extent,)),
    min_transverse_extent = SolverOptionMeta(Union{Real,Tuple{Real,Real}}, (0.0, 0.0),
        "Physical lower bound on the unpadded PIC mesh width in (x,y), in particle-coordinate length units; a scalar applies to both axes and (0,0) keeps nonzero extents data-derived.";
        category=:numerical),
    grid_quantize = SolverOptionMeta(Real, 0.0,
        "Snap the mesh extent to a 2^q ladder and origins to whole cells; 0 disables \
(default, bit-compatible). Nearly-identical meshes still produce a full-size \
discretization jump, so collapsing them onto exactly equal values is what removes \
it. At q = 0.125 (~9% steps) with grid_extent = :sigma, 225 distinct slice-pair \
meshes collapse to 7.";
        category=:accuracy_performance),
    green_cache_min_ratio = SolverOptionMeta(Real, 0.50,
        "Minimum requested-to-cached domain ratio before rebuilding a Green cache entry, in \
(0, 1]; read only while green_cache is on and green_cache_growth > 0 (growth 0 reuses \
an entry only for the same mesh). Replaces slice_pair_green_min_ratio, refused by name.";
        category=:accuracy_performance, dependencies=(:green_cache, :green_cache_growth)),
    green_cache_growth = SolverOptionMeta(Real, 0.25,
        "Fractional domain enlargement when building a Green cache entry, finite and >= 0; \
0 is exact reuse. Replaces slice_pair_green_growth, refused by name.";
        category=:accuracy_performance, dependencies=(:green_cache,)),
    longitudinal_kick = SolverOptionMeta(Bool, true,
        "Apply the Hirata-map potential-difference longitudinal kick."; category=:physics),
    # One keyword, one meaning, both backends (2026-09-04). This was declared
    # CUDA-only while the CPU pair loop scheduled by its own rule and never
    # read the field, so `PICPoissonSolver(batch_mode=:sequential)` still
    # batched on CPU -- warned about at task level, silent through a bare
    # `collide!`. The CPU loop now reads it, and the consumer is a receipt BOTH
    # backends emit: `_solver_contract_receipt_carries` filters by backend
    # before it matches the name, so the CUDA-tagged algorithm receipt could
    # never have certified the CPU half. `:source_slice` is the declared
    # dependency -- its union mesh cannot batch -- and `_pic_option_active`
    # reports the option inactive under it.
    batch_mode = SolverOptionMeta(Symbol, :wavefront,
        "Slice-pair scheduling mode on both backends; :wavefront (conflict-free batches, \
bit-identical to :sequential) or :sequential (one pair at a time in collision-time order). \
Inactive under interaction_grid=:source_slice, whose union mesh cannot batch.";
        supported_backends=(CPUThreadsBackend, CUDABackend), category=:execution,
        dependencies=(:interaction_grid,), consumer=:pic_pair_schedule),
    cuda_async = SolverOptionMeta(Bool, true,
        "Overlap independent CUDA field work.";
        supported_backends=(CUDABackend,), category=:execution,
        consumer=:cuda_pic_algorithm),
    cuda_batch_fft = SolverOptionMeta(Bool, true,
        "Use batched CUDA FFT field solves.";
        supported_backends=(CUDABackend,), category=:execution,
        dependencies=(:cuda_async,), consumer=:cuda_pic_algorithm),
    cuda_wavefront_fft = SolverOptionMeta(Bool, true,
        "Batch FFT planes across each CUDA collision wavefront.";
        supported_backends=(CUDABackend,), category=:execution,
        dependencies=(:batch_mode, :cuda_async, :cuda_batch_fft),
        consumer=:cuda_pic_algorithm),
    cuda_indexed_wavefront = SolverOptionMeta(Bool, true,
        "Track slice membership by indices without gathering, sorting, or changing particle IDs.";
        supported_backends=(CUDABackend,), category=:execution,
        dependencies=(:batch_mode, :cuda_async, :cuda_batch_fft, :cuda_wavefront_fft),
        consumer=:cuda_pic_algorithm),
    luminosity_grid = SolverOptionMeta(Union{Nothing,Tuple{Int,Int}}, nothing,
        "Optional luminosity-only transverse mesh; nothing inherits the PIC force-grid dimensions.";
        category=:accuracy_performance),
    luminosity_deposit_method = SolverOptionMeta(Union{Nothing,Symbol}, nothing,
        "Luminosity deposition method; nothing inherits deposit_method, or set :CIC/:TSC explicitly.";
        category=:accuracy_performance, dependencies=(:deposit_method,)),
    luminosity_schedule = SolverOptionMeta(Union{Nothing,AbstractSchedule}, nothing,
        "Schedule for luminosity evaluation; nothing evaluates every turn."; category=:diagnostic),
    slicing = SolverOptionMeta(LongitudinalSlicing, LongitudinalSlicing(),
        "Shared longitudinal slicing configuration for both beams."; category=:physics),
    slicing1 = SolverOptionMeta(Union{Nothing,LongitudinalSlicing}, nothing,
        "Optional beam-1 slicing override."; category=:physics, dependencies=(:slicing,)),
    slicing2 = SolverOptionMeta(Union{Nothing,LongitudinalSlicing}, nothing,
        "Optional beam-2 slicing override."; category=:physics, dependencies=(:slicing,)),
    backend_configurations = SolverOptionMeta(Tuple, (),
        "Optional backend-specific implementation configuration, currently CUDAPICLaunchConfig.";
        supported_backends=(CUDABackend,), category=:execution,
        # Its consumer is the launch-family resolution, not the generic solver
        # runtime. It defaulted to :solver_runtime, which named a consumer that
        # never reads it -- the metadata equivalent of the defect above.
        consumer=:cuda_pic_launch),
)

solver_option_schema(::Type{<:PICPoissonSolver}) = _PIC_SOLVER_OPTION_SCHEMA

# The spellings the `green_cache` switch removed (owner decision 19 of
# 2026-12-05, plan step 5, under decision 6's rule; the rows
# `_GREEN_CACHE_REMOVED_SPELLINGS`, src/knowledge/Knowledge.jl), registered in
# the one table of removed option spellings for both solvers that take them.
for owner in (:PICPoissonSolver, :GaussianPICPoissonSolver), row in _GREEN_CACHE_REMOVED_SPELLINGS
    _register_removed_option_spelling!(owner, row.key, row.replacement; value=row.value)
end

function _pic_option_active(name::Symbol, solver::PICPoissonSolver)
    # `grid_extent_sigma` declares `dependencies=(:grid_extent,)` and this
    # function did not implement it, so `configuration_report` called it
    # `:resolved` -- "validated solver configuration" -- under the default
    # `grid_extent = :extrema`, where it is provably inert: its only consumer is
    # the `:sigma` branch of `_pic_axis_extent`. Measured: with `:extrema`,
    # sigma 6.0 against 2.0 leaves coordinates bit-identical and the luminosity
    # rows identical; with `:sigma` they differ. The `:inactive_dependency`
    # machinery exists precisely to tell a value that acts from one that does
    # not, and it misclassified the one PIC option whose declared dependency it
    # skipped (2026-08-05_b audit, U5-5).
    name === :grid_extent_sigma && return solver.grid_extent === :sigma
    # `:source_slice` shares one union mesh across a source slice's field
    # slices, sized at that slice's first use, so its value depends on how much
    # of the turn has already been applied and only the sequential schedule is
    # correct there. The option is inert under that mode on either backend, and
    # the report says so instead of calling a value it cannot act on
    # `:resolved` (2026-09-04). DERIVED from `_pic_batchable`, the one place
    # the mesh rule lives, so the report cannot disagree with the loop.
    name === :batch_mode && return _pic_batchable(solver)
    # The cache's knobs act while the cache is on; the ratio only where an entry
    # may be reused for another mesh (growth 0 is exact reuse, `_pic_green_entry_usable`).
    name === :green_cache_min_ratio && return solver.green_cache && solver.green_cache_growth > 0
    name === :green_cache_growth && return solver.green_cache
    # The CUDA flags' chain is the route rule's, `_cuda_pic_route` (gaussian_pic.jl,
    # plan step 4): a flag acts when the route reaches the step it gates.
    name === :cuda_batch_fft && return _cuda_pic_route(solver).cuda_async
    name === :cuda_wavefront_fft &&
        return (r = _cuda_pic_route(solver); r.batch_mode === :wavefront && r.cuda_batch_fft)
    name === :cuda_indexed_wavefront && return _cuda_pic_route(solver).cuda_wavefront_fft
    return true
end

function configuration_report(solver::PICPoissonSolver;
                              policy::Union{Nothing,AbstractExecutionPolicy}=nothing,
                              backend=nothing)
    selected_backend = backend === nothing ?
        (policy === nothing ? nothing : backend_type(policy)) : backend
    configured = solver_configuration(solver)
    entries = ConfigurationEntry[]
    for (name, meta) in pairs(solver_option_schema(solver))
        requested = getproperty(configured, name)
        if selected_backend !== nothing && !(selected_backend in meta.supported_backends)
            push!(entries, ConfigurationEntry(name, requested, requested, :inactive_backend,
                "option does not apply to $(selected_backend)", meta.consumer))
        elseif !_pic_option_active(name, solver)
            push!(entries, ConfigurationEntry(name, requested, requested, :inactive_dependency,
                "one or more declared dependencies disable this option", meta.consumer))
        else
            resolved = name === :luminosity_grid ? configured.resolved_luminosity_grid :
                       name === :luminosity_deposit_method ? configured.resolved_luminosity_deposit_method :
                       name === :slicing1 ? configured.resolved_slicing1 :
                       name === :slicing2 ? configured.resolved_slicing2 : requested
            status = requested === nothing && resolved !== nothing ? :inherited : :resolved
            push!(entries, ConfigurationEntry(name, requested, resolved, status,
                status === :inherited ? "inherited from the associated shared option" :
                                        "validated solver configuration",
                meta.consumer))
        end
    end
    if selected_backend === CUDABackend
        generic_threads = policy isa CUDAExecutionPolicy ? policy.launch.threads : 256
        config = _cuda_pic_configuration(solver)
        for family in _CUDA_PIC_LAUNCH_FAMILIES
            field = Symbol(family, :_threads)
            requested = config === nothing ? nothing : getproperty(config, field)
            resolved = something(requested, generic_threads)
            push!(entries, ConfigurationEntry(Symbol(:cuda_pic_, family, :_threads),
                requested, resolved, requested === nothing ? :inherited : :resolved,
                requested === nothing ? "inherited from CUDAExecutionPolicy" :
                                        "explicit CUDAPICLaunchConfig override",
                :cuda_pic_launch))
        end
    end
    push!(entries, _solver_numeric_type_entry(solver))
    push!(entries, _solver_field_workspace_entry(solver, selected_backend))
    return Tuple(entries)
end

function configuration_report(solver::GaussianPoissonSolver;
                              policy::Union{Nothing,AbstractExecutionPolicy}=nothing,
                              backend=nothing)
    # `backend` was accepted and then ignored, so `batch_mode` -- CUDA-only at
    # the time, consumed by `collide!(::GaussianPoissonSolver, ..., ::Type{CUDABackend})` -- was reported `:resolved`
    # on CPU, where the collision-time order was fixed. The PIC report already
    # made this distinction; both now answer the question the caller asked.
    # (Since 2026-09-04 the CPU route reads `batch_mode` too, so no option on
    # this solver is backend-inactive today; the branch stays for the next
    # option that is.)
    selected_backend = backend === nothing ?
        (policy === nothing ? nothing : backend_type(policy)) : backend
    configured = solver_configuration(solver)
    entries = ConfigurationEntry[]
    for (name, meta) in pairs(solver_option_schema(solver))
        if name === :field_evaluator
            push!(entries, _gaussian_field_entry(solver))
            continue
        end
        requested = getproperty(configured, name)
        if selected_backend !== nothing && !(selected_backend in meta.supported_backends)
            push!(entries, ConfigurationEntry(name, requested, requested, :inactive_backend,
                "option does not apply to $(selected_backend)", meta.consumer))
            continue
        end
        resolved = name === :slicing1 ? configured.resolved_slicing1 :
                   name === :slicing2 ? configured.resolved_slicing2 : requested
        status = requested === nothing && resolved !== nothing ? :inherited : :resolved
        push!(entries, ConfigurationEntry(name, requested, resolved, status,
            status === :inherited ? "inherited from shared slicing" :
                                    "validated Gaussian solver configuration",
            meta.consumer))
    end
    push!(entries, _solver_numeric_type_entry(solver))
    push!(entries, _solver_field_workspace_entry(solver, selected_backend))
    return Tuple(entries)
end

function configuration_report(diagnostics::StrongStrongDiagnostics; backend=nothing)
    entries = ConfigurationEntry[]
    for (name, meta) in pairs(diagnostics_option_schema(diagnostics))
        requested = getproperty(diagnostics, name)
        if backend !== nothing && !(backend in meta.supported_backends)
            push!(entries, ConfigurationEntry(name, requested, requested, :inactive_backend,
                "diagnostic does not apply to $(backend)", meta.consumer))
        else
            push!(entries, ConfigurationEntry(name, requested, requested, :resolved,
                "validated diagnostic configuration", meta.consumer))
        end
    end
    return Tuple(entries)
end

"""
    strong_strong_task_option_schema()

Declared metadata for `StrongStrongTask`'s own public options, as a `NamedTuple`
of [`ConfigurationOptionMeta`](@ref) — the same shape as
[`slicing_option_schema`](@ref), [`solver_option_schema`](@ref),
[`diagnostics_option_schema`](@ref) and
[`cuda_pic_launch_option_schema`](@ref), and discoverable the same way.

The line pair is positional. Policy and solver selections belong to their
own objects, and `record_turn_times` configures `diagnostics`. Retired seed
and luminosity keywords only raise migration errors. The forwarding line
constructor checks its keywords against the accepting builder.

Added by the 2026-08-05 audit (U3-5): `luminosity_append` landed with a
configuration-report entry but no schema, so nothing mechanical paired its
documented default with the constructor. It was then the only public
configuration schema in the repository that was neither exported nor given a
signature line, so the metadata that fix added was reachable only by knowing the
internal name — undiscoverable through the API every other configuration surface
uses (2026-08-05_b audit, U5-11).
"""
strong_strong_task_option_schema() = (
    artifact=ConfigurationOptionMeta(Union{Nothing,RunArtifact}, nothing,
        "The run artifact (docs/design/run_artifact.md): one HDF5 file per " *
        "task carrying the per-collision luminosity channel on independent " *
        "turn axes, the loss accounting of each beam whose line carries an " *
        "aperture (/losses/beam_<i>, the TrackingTask's /losses layout per beam) " *
        "and the per-execution ledger; a bare path is constructor " *
        "sugar. THE luminosity/loss/probe output since the 2026-08-18 " *
        "retirement of the standalone files (text .lum, per-observer h5, " *
        "loss log): read it back with read(TaskOutput(path), kind; ...) " *
        "and MomentOutput(path; name=...). The :strong_strong_output receipt, " *
        "recorded once per execute! after the artifact is prepared, carries the " *
        "path and the collision labels its luminosity channels opened with; the " *
        "artifact's own options (append, capacity, record_turn_values) are " *
        "carried as resolved by the :run_artifact_output receipt its prepare records.";
        category=:output, consumer=:strong_strong_output),
    loss_report=ConfigurationOptionMeta(Bool, true,
        "Reconcile each beam's loss accounting once per execute! (one O(N) non-finite " *
        "reduction per beam, not per turn), the TrackingTask's rule applied to each beam " *
        "whether or not its line carries an aperture, and report it: silent when nothing " *
        "was lost; with an artifact attached, quiet on the console and written into " *
        "/losses/beam_<i> for a line with an aperture; otherwise on stdout, labelled by " *
        "beam ('beam <i>: loss summary: ...', per aperture); and a warning whenever " *
        "particles went non-finite with no aperture responsible (`unattributed != 0`). " *
        "`false` skips the reduction, and with it the detection: no unattributed warning, " *
        "no console summary, no summary attributes in /losses/beam_<i>; the per-particle " *
        "loss records and rows of a line with an aperture are unaffected. Never inactive: " *
        "every execute! reads it for both beams. A value that is not a Bool is refused by " *
        "name before anything is built. Before it existed (plan step 4) only a line with an " *
        "aperture was reconciled, so an aperture-free run that lost particles under " *
        "allow_lost_particles printed nothing. The :strong_strong_output receipt carries it.";
        category=:diagnostics, consumer=:strong_strong_output),
    machine=ConfigurationOptionMeta(Union{Nothing,Machine}, nothing,
        "The machine the task records. Provenance only, never selection (API migration stage 5, ruling 30): " *
        "the lattices are the positional arguments, and each must be one of this machine's lattices by " *
        "identity; a lattice it does not hold, or a task built from a tuple, a vector or a bare line, is refused " *
        "by name. `nothing` (default): the machine derived from the input, Machine(lattice) for a lattice, the " *
        "pair's machine for two lattices, none for tuples and lines. Two readers here: the run artifact embeds " *
        "its snapshot (read_machine(out), read(out, :machine)); and the :beam_references receipt of a line " *
        "holding an accelerating cavity, with or without an artifact, carries the design reference the machine " *
        "saved for that beam's lattice (data[:design_references][:NAME]) as `design`. Each active " *
        "reference_programs entry checks that lattice's saved design. Inactive without an artifact, " *
        "accelerating cavity or program. The :run_artifact_output receipt carries the recorded " *
        "machine's name as `machine` (nothing without one).";
        category=:output, consumer=:run_artifact_output),
    reference_programs=ConfigurationOptionMeta(NTuple{2,Union{Nothing,ReferenceParticle}}, (nothing,nothing),
        "One entrance reference per beam with energy supplied by a TurnProgram knob. " *
        "Use nothing for a beam without a program. A numeric reference or static knob is refused. " *
        "Accelerating stations set the local energy, otherwise momenta change units at turn end. " *
        "Derived collision scales use the energy of each kicked beam at that marker.";
        consumer=:turn_values),
)

"""
Every concrete Octopus-owned subtype of `T`, at any depth.

Only types DEFINED IN OCTOPUS: the suite defines throwaway subtypes in `Main`,
and a tree guard flagging those failed the public-configuration contract in
suite context only (2026-08-05 campaign shakeout). Parametric types are
`UnionAll`s, for which `isconcretetype` is false, so abstractness is the gate.
"""
function _concrete_octopus_subtypes(T::Type, acc=Any[])
    for S in subtypes(T)
        if isabstracttype(S)
            _concrete_octopus_subtypes(S, acc)
        elseif parentmodule(S) === (@__MODULE__)
            push!(acc, S)
        end
    end
    return acc
end

"""Check constructor-only Beam metadata against the initialization consumers.

The schema default describes the count-taking constructor. The no-count
constructor has a different distribution default, so it is observed separately.
An explicit local RNG keeps this metadata query out of the global stream registry.
The optional schema argument lets the suite inject metadata drift without replacing
module methods or making subsequent checks depend on their execution order.
"""
function _beam_initialization_metadata_errors(schema=beam_initialization_option_schema())
    errors = String[]
    constructor_keywords = Set(k for method in methods(_initialize_beam)
                               for k in Base.kwarg_decl(method))
    Set(keys(schema)) ⊆ constructor_keywords || push!(errors,
        "Beam initialization schema names a keyword the constructor does not accept")
    for (name, meta) in pairs(schema)
        meta.consumer === :beam_initialization || push!(errors,
            "Beam.$(name) metadata does not name its beam_initialization consumer")
        # The probe below passes an explicit `rng` (to keep the query out of the stream registry), so its
        # receipt cannot judge the schema's `rng` default: that default is judged here against the
        # counter RNG's receipt form, the receipt a run without `rng` records (`_beam_rng_receipt`:
        # `nothing` when the counter RNG drew), as the effectiveness contract's baseline compares it
        # with an observed counter draw (plan step 5b's review, lead R1-7).
        name === :rng && !isequal(_beam_rng_receipt(meta.default), _beam_rng_receipt(nothing)) && push!(errors,
            "Beam.rng metadata default $(repr(meta.default)) is not the counter RNG's (a run without `rng` " *
            "draws from the counter RNG and records rng = nothing; this default's receipt would be " *
            "$(repr(_beam_rng_receipt(meta.default))))")
        Set(meta.supported_backends) == Set((CPUThreadsBackend, CUDABackend)) || push!(errors,
            "Beam.$(name) metadata must support CPUThreadsBackend and CUDABackend")
    end
    try
        # the probe's one non-default request; its receipt form is the expected `rng` field
        probe_rng = MersenneTwister(0)
        default_audit = with_execution_audit() do
            Beam(4, CPUThreadsBackend; rng=probe_rng)
        end
        default_receipts = filter(r -> r.consumer === :beam_initialization,
                                  execution_receipts(default_audit))
        if length(default_receipts) != 1
            push!(errors, "default Beam construction did not record exactly one initialization receipt")
        else
            observed = only(default_receipts).values
            # Constructor-only options have no corresponding Beam fields.
            # Derive their complete set from the consumer receipt, separating
            # only the receipt's provenance fields. A subset check against
            # constructor keywords cannot notice a schema key that disappeared.
            # A `requested_<option>` field is the request beside a resolved
            # option (grid_size, grid_step, rng_id), derived by its prefix.
            requested(name) = Symbol(:requested_, name)
            auxiliary = Set{Symbol}((:n_macro, :coordinate_type, :rebuilt))
            for k in keys(observed)
                startswith(String(k), "requested_") && push!(auxiliary, k)
            end
            observed_options = setdiff(Set(keys(observed)), auxiliary)
            Set(keys(schema)) == observed_options || push!(errors,
                "Beam initialization schema keys disagree with the initialization consumer fields")
            for (name, meta) in pairs(schema)
                # the default is compared with the REQUEST where the receipt keeps one
                # (rng_id 0 resolves to the stream it assigned); `rng` is the probe's own
                expected = name === :rng ? _beam_rng_receipt(probe_rng) : meta.default
                value = haskey(observed, requested(name)) ? observed[requested(name)] : get(observed, name, nothing)
                if !haskey(observed, name)
                    push!(errors, "Beam.$(name) has no field at its initialization consumer")
                elseif !isequal(value, expected)
                    push!(errors, "Beam.$(name) metadata default disagrees with the count-taking constructor")
                end
            end
        end
        grid_audit = with_execution_audit() do
            Beam(CPUThreadsBackend; lower=ntuple(_ -> 0.0, 6),
                 upper=ntuple(_ -> 0.0, 6), grid_size=ntuple(_ -> 1, 6))
        end
        grid_receipts = filter(r -> r.consumer === :beam_initialization,
                               execution_receipts(grid_audit))
        (length(grid_receipts) == 1 &&
         only(grid_receipts).values.distribution === :grid &&
         only(grid_receipts).values.n_macro == 1) || push!(errors,
            "the no-count Beam constructor did not default to a one-point grid")
    catch err
        push!(errors, "Beam initialization metadata probe failed: $(sprint(showerror, err))")
    end
    return errors
end

"""
    validate_configuration_metadata() -> Bool

Cross-check every public configuration schema against its constructor:
execution policies, `LongitudinalSlicing`, `CUDAPICLaunchConfig`, the Poisson
solvers, `StrongStrongTask` options, diagnostics, schedules, observers, and
the Beam initialization options (distribution and bounds, Gaussian, RNG).
Checks both task schemas against their accepting builders in both directions,
that schema keys match public fields, metadata defaults match
constructor defaults, every option names a runtime consumer, and every
concrete solver/observer defined in Octopus is covered. Throws an
`ArgumentError` listing every violation; returns `true` when clean. Run by
`validate(::PublicConfigurationEffectivenessContract)`.
"""
function validate_configuration_metadata()
    errors = String[]
    append!(errors, _machine_description_metadata_errors())
    append!(errors, _madx_translation_metadata_errors())
    append!(errors, _beam_initialization_metadata_errors())
    # Completeness by TYPE TREE, not hand list. The U3-4 repair totalized the
    # solver and observer loops this way and stopped at them: policies and
    # schedules kept their hand-written tuples, so a new concrete
    # `AbstractExecutionPolicy` or `AbstractSchedule` was unchecked until
    # someone edited an enumeration. `PlaceholderPolicy` sitting outside the
    # tuple already showed the omission was live rather than theoretical
    # (2026-08-05_b audit, U12-3).
    #
    # The walk RECURSES, unlike the solver and observer guards: the policy tree
    # is two deep (CUDAExecutionPolicy sits under AbstractGPUExecutionPolicy;
    # the deprecated GPUExecutionPolicy beside it was removed in the API
    # cleanup, owner decision 6, 2026-12-05), so a one-level `subtypes` would
    # have walked straight past the policy that matters most and reported clean.
    _policy_types = (CPUThreadsExecutionPolicy, MultiProcessExecutionPolicy,
                     CUDAExecutionPolicy, PlaceholderPolicy)
    for T in _concrete_octopus_subtypes(AbstractExecutionPolicy)
        T in _policy_types || push!(errors,
            "$(T) is a concrete Octopus execution policy with no block in " *
            "validate_configuration_metadata; add one (see the solver tree guard)")
    end
    for policy_type in _policy_types
        schema = policy_option_schema(policy_type)
        for (name, meta) in pairs(schema)
            meta.consumer === :unspecified && push!(errors,
                "$(policy_type).$(name) has no runtime consumer")
        end
        policy_type === PlaceholderPolicy && continue
        policy = policy_type()
        if !haskey(schema, :turn_value_buffer)
            push!(errors, "$(policy_type) has no turn_value_buffer metadata")
            continue
        end
        buffer = schema.turn_value_buffer
        buffer.default === policy.turn_value_buffer || push!(errors,
            "$(policy_type).turn_value_buffer metadata default disagrees with constructor")
        buffer.option_type === fieldtype(policy_type, :turn_value_buffer) &&
            buffer.consumer === :turn_values &&
            buffer.supported_backends == (backend_type(policy),) || push!(errors,
            "$(policy_type).turn_value_buffer metadata disagrees with the policy or its consumer")
    end
    # Every policy default against a CONSTRUCTED default policy -- the U5-4
    # rule every other block of this function follows. The CPU `threads` and
    # the legacy GPU `threads`/`blocks` were compared with LITERALS (`:auto`,
    # `256`): a copy of the schema beside the schema, so a keyword-default
    # drift on either constructor passed with the message "disagrees with
    # constructor" unable to fire, and `default_cpu` was constructed and never
    # read (2026-10-18 comprehensive audit, F-169 / U25-2 / U6-9). The two
    # `device` defaults had no check at all.
    default_cpu = CPUThreadsExecutionPolicy()
    policy_option_schema(default_cpu).threads.default === default_cpu.threads ||
        push!(errors, "CPU policy metadata threads default disagrees with constructor")
    default_mp = MultiProcessExecutionPolicy()
    mp_schema = policy_option_schema(default_mp)
    mp_schema.threads.default === default_mp.threads ||
        push!(errors, "multi-process policy metadata threads default disagrees with constructor")
    mp_schema.ranks.default === default_mp.ranks ||
        push!(errors, "multi-process policy metadata ranks default disagrees with constructor")
    mp_schema.shard.default === default_mp.shard ||
        push!(errors, "multi-process policy metadata shard default disagrees with constructor")
    default_cuda = CUDAExecutionPolicy()
    cuda_schema = policy_option_schema(default_cuda)
    default_cuda.device === cuda_schema.device.default ||
        push!(errors, "CUDA device metadata default disagrees with constructor")
    default_cuda.launch.threads == cuda_schema.threads.default ||
        push!(errors, "CUDA thread metadata default disagrees with constructor")
    default_cuda.launch.blocks == cuda_schema.blocks.default ||
        push!(errors, "CUDA block metadata default disagrees with constructor")
    default_cuda.launch.segments === cuda_schema.segments.default ||
        push!(errors, "CUDA segments metadata default disagrees with constructor")
    Set(fieldnames(CUDALaunchConfig)) == Set((:threads, :blocks, :segments)) ||
        push!(errors, "CUDALaunchConfig public fields changed without metadata review")

    Set(keys(slicing_option_schema())) == Set(fieldnames(LongitudinalSlicing)) ||
        push!(errors, "LongitudinalSlicing fields and metadata keys disagree")
    default_slicing = LongitudinalSlicing()
    for (name, meta) in pairs(slicing_option_schema())
        meta.consumer === :unspecified && push!(errors,
            "LongitudinalSlicing.$(name) has no runtime consumer")
        isequal(getproperty(default_slicing, name), meta.default) || push!(errors,
            "LongitudinalSlicing.$(name) metadata default disagrees with constructor")
    end

    Set(keys(cuda_pic_launch_option_schema())) == Set(fieldnames(CUDAPICLaunchConfig)) ||
        push!(errors, "CUDAPICLaunchConfig fields and metadata keys disagree")
    default_cuda_pic = CUDAPICLaunchConfig()
    for (name, meta) in pairs(cuda_pic_launch_option_schema())
        meta.consumer === :unspecified && push!(errors,
            "CUDAPICLaunchConfig.$(name) has no runtime consumer")
        # The DEFAULT check, which this surface had never had -- it got the
        # key-set check and the consumer check and not this one, unlike
        # LongitudinalSlicing, the four solvers, the diagnostics and the task
        # (2026-08-05_b audit, U5-14). Its option names map 1:1 onto its
        # fields, so unlike the observers it needs no sentinel convention.
        isequal(getproperty(default_cuda_pic, name), meta.default) || push!(errors,
            "CUDAPICLaunchConfig.$(name) metadata default disagrees with constructor")
    end
    solver_fields = Set(fieldnames(PICPoissonSolver))
    schema_fields = Set(keys(solver_option_schema(PICPoissonSolver)))
    # `type_source` is where the numeric type came from (`:chosen`, `:untyped`, `:derived`,
    # the owner's rule of 2026-12-07), not a keyword: reported as `numeric_type`.
    internal_fields = Set((:requested_slicing1, :requested_slicing2, :type_source))
    schema_fields == setdiff(solver_fields, internal_fields) || push!(errors,
        "PICPoissonSolver fields and solver_option_schema keys disagree")
    for (name, meta) in pairs(solver_option_schema(PICPoissonSolver))
        meta.consumer === :unspecified && push!(errors,
            "PICPoissonSolver.$(name) has no runtime consumer")
    end
    default_pic = solver_configuration(PICPoissonSolver())
    for (name, meta) in pairs(solver_option_schema(PICPoissonSolver))
        isequal(getproperty(default_pic, name), meta.default) || push!(errors,
            "PICPoissonSolver.$(name) metadata default disagrees with constructor")
    end
    gaussian_fields = Set(fieldnames(GaussianPoissonSolver))
    gaussian_schema_fields = Set(keys(solver_option_schema(GaussianPoissonSolver)))
    gaussian_schema_fields == setdiff(gaussian_fields, internal_fields) || push!(errors,
        "GaussianPoissonSolver fields and solver_option_schema keys disagree")
    default_gaussian = solver_configuration(GaussianPoissonSolver())
    for (name, meta) in pairs(solver_option_schema(GaussianPoissonSolver))
        meta.consumer === :unspecified && push!(errors,
            "GaussianPoissonSolver.$(name) has no runtime consumer")
        isequal(getproperty(default_gaussian, name), meta.default) || push!(errors,
            "GaussianPoissonSolver.$(name) metadata default disagrees with constructor")
    end
    spectral_fields = Set(fieldnames(SpectralPoissonSolver))
    spectral_schema_fields = Set(keys(solver_option_schema(SpectralPoissonSolver)))
    spectral_schema_fields == setdiff(spectral_fields, internal_fields) || push!(errors,
        "SpectralPoissonSolver fields and solver_option_schema keys disagree")
    default_spectral = solver_configuration(SpectralPoissonSolver())
    for (name, meta) in pairs(solver_option_schema(SpectralPoissonSolver))
        meta.consumer === :unspecified && push!(errors,
            "SpectralPoissonSolver.$(name) has no runtime consumer")
        isequal(getproperty(default_spectral, name), meta.default) || push!(errors,
            "SpectralPoissonSolver.$(name) metadata default disagrees with constructor")
    end

    # GaussianPICPoissonSolver (2026-08-05 audit, U3-4: this solver was
    # absent from the function entirely, so margin_sigma / neutralize /
    # coupling_tol had no default or consumer checks). Its schema is the
    # composed view — the inner PIC solver's options plus its own three — so
    # the structural check is that its OWN fields are all schema-covered.
    gpic_schema = solver_option_schema(GaussianPICPoissonSolver)
    issubset(setdiff(Set(fieldnames(GaussianPICPoissonSolver)), Set((:pic, :type_source))),
             Set(keys(gpic_schema))) || push!(errors,
        "GaussianPICPoissonSolver own fields missing from solver_option_schema")
    default_gpic = solver_configuration(GaussianPICPoissonSolver())
    for (name, meta) in pairs(gpic_schema)
        meta.consumer === :unspecified && push!(errors,
            "GaussianPICPoissonSolver.$(name) has no runtime consumer")
        isequal(getproperty(default_gpic, name), meta.default) || push!(errors,
            "GaussianPICPoissonSolver.$(name) metadata default disagrees with constructor")
    end

    # Completeness by TYPE TREE, not hand list (U3-4): a new concrete solver
    # fails here until it gets its block, instead of going unchecked until
    # someone edits an enumeration.
    #
    # Through `_concrete_octopus_subtypes`, which RECURSES, since 2026-09-07.
    # It was a bare one-level `subtypes` that skipped abstract children rather
    # than descending into them, so an intermediate abstract solver type would
    # have hidden every concrete leaf beneath it and this guard would have
    # reported clean -- the exact trap U12-3 had already fixed for the policy
    # walk above, and which `_solver_contract_types` (`Contracts.jl`, U4-7)
    # already avoids for the very same type tree. Two of the four walks over
    # this file's trees followed the rule and two did not. No abstract
    # intermediate exists under either tree today, so this changes no result
    # now; it is the latent half of a trap already sprung twice.
    for T in _concrete_octopus_subtypes(AbstractPoissonSolver)
        T in (PICPoissonSolver, GaussianPoissonSolver, SpectralPoissonSolver,
              GaussianPICPoissonSolver) || push!(errors,
            "$(T) is a concrete AbstractPoissonSolver with no validate_configuration_metadata block")
    end

    # StrongStrongTask's own options (U3-5).
    # A CONSTRUCTED task, not a second copy of the defaults. This read
    # `task_defaults = (luminosity_path=nothing, luminosity_append=false)` -- a
    # literal written in this same function -- so the docstring's claim that
    # "metadata defaults match constructor defaults" was unbacked for
    # StrongStrongTask: changing `luminosity_append::Bool=false` in the
    # constructor left the check passing. Every sibling block already builds a
    # real object (`solver_configuration(PICPoissonSolver())`,
    # `LongitudinalSlicing()`, `StrongStrongDiagnostics()`), and a real probe
    # was available here too (2026-08-05_b audit, U5-4).
    default_task = StrongStrongTask((StrongStrongCollision(:probe),),
                                    (StrongStrongCollision(:probe),))
    append!(errors, _task_metadata_errors(default_task, strong_strong_task_option_schema()))
    append!(errors, _task_metadata_errors(TrackingTask(()), tracking_task_option_schema()))
    # RunArtifact's own options (2026-10-15, with `record_turn_values`;
    # `append` and `capacity` had shipped without a schema), the same three
    # checks against a CONSTRUCTED artifact -- the constructor touches no file,
    # so the probe path is never created.
    default_artifact = RunArtifact("validate_configuration_metadata_probe.h5")
    Set(keys(run_artifact_option_schema())) ⊆ Set(fieldnames(RunArtifact)) ||
        push!(errors, "RunArtifact schema names a key the type does not have")
    for (name, meta) in pairs(run_artifact_option_schema())
        meta.consumer === :unspecified && push!(errors,
            "RunArtifact.$(name) has no runtime consumer")
        isequal(getproperty(default_artifact, name), meta.default) || push!(errors,
            "RunArtifact.$(name) metadata default disagrees with constructor")
    end
    # `perturbs_timing` is a DECLARED fact, and a declared fact with no consumer
    # is the shape this campaign keeps closing. Its consumer is cross-schema
    # AGREEMENT: a keyword declared in more than one schema must answer this the
    # same way in both. `record_turn_times` is declared twice today -- as a
    # `DiagnosticsOptionMeta` on the strong-strong diagnostics and as a
    # `ConfigurationOptionMeta` on `TrackingTask` -- and one keyword with one
    # meaning cannot perturb timing on one task and not on the other. The check
    # is non-vacuous the moment two schemas share a name, and it is silent when
    # they share none (2026-09-07).
    let ss = diagnostics_option_schema(), tt = tracking_task_option_schema()
        shared = sort!(collect(intersect(Set(keys(ss)), Set(keys(tt)))))
        isempty(shared) && push!(errors,
            "no keyword is shared between the diagnostics and TrackingTask " *
            "schemas, so the perturbs_timing agreement check is vacuous; " *
            "remove it or restore the shared keyword")
        for name in shared
            a = getproperty(ss, name).perturbs_timing
            b = getproperty(tt, name).perturbs_timing
            a == b || push!(errors,
                "$(name) declares perturbs_timing=$(a) as a strong-strong " *
                "diagnostic and $(b) as a TrackingTask option; one keyword, " *
                "one meaning")
        end
    end
    # The FIFTH tree walk, added with the second task schema rather than after
    # it (2026-09-07). The other four are the policy, solver, schedule and
    # observer walks; tasks were the family whose completeness rested on a
    # reviewer noticing, and this repository's record is that it does not: U3-5
    # added a task option with no schema, U5-11 shipped a schema unexported.
    # `StrongStrongTask` is parametric, so the walk sees a UnionAll -- which is
    # exactly why `_concrete_octopus_subtypes` gates on abstractness rather than
    # on `isconcretetype`.
    for T in _concrete_octopus_subtypes(AbstractTask)
        T in (TrackingTask, StrongStrongTask) || push!(errors,
            "$(T) is a concrete Octopus task with no block in " *
            "validate_configuration_metadata; add one (see the solver tree guard)")
    end
    Set(keys(diagnostics_option_schema())) == Set(fieldnames(StrongStrongDiagnostics)) ||
        push!(errors, "StrongStrongDiagnostics fields and metadata keys disagree")
    default_diagnostics = StrongStrongDiagnostics()
    for (name, meta) in pairs(diagnostics_option_schema())
        meta.consumer === :unspecified && push!(errors,
            "StrongStrongDiagnostics.$(name) has no runtime consumer")
        isequal(getproperty(default_diagnostics, name), meta.default) || push!(errors,
            "StrongStrongDiagnostics.$(name) metadata default disagrees with constructor")
    end
    # Same tree guard as the policies above (U12-3): a new concrete schedule
    # fails here until it gets a block. PredicateSchedule is checked separately
    # below, so it is listed as covered rather than flagged.
    _schedule_types = (AlwaysSchedule, EveryNSteps, AtTurns, PredicateSchedule)
    for T in _concrete_octopus_subtypes(AbstractSchedule)
        T in _schedule_types || push!(errors,
            "$(T) is a concrete Octopus schedule with no block in " *
            "validate_configuration_metadata; add one (see the solver tree guard)")
    end
    for schedule_type in (AlwaysSchedule, EveryNSteps, AtTurns)
        for (name, meta) in pairs(schedule_option_schema(schedule_type))
            meta.consumer === :unspecified && push!(errors,
                "$(schedule_type).$(name) has no runtime consumer")
        end
    end
    default_every = EveryNSteps()
    for (name, meta) in pairs(schedule_option_schema(default_every))
        isequal(getproperty(default_every, name), meta.default) || push!(errors,
            "EveryNSteps.$(name) metadata default disagrees with constructor")
    end
    for (_, meta) in pairs(schedule_option_schema(PredicateSchedule(identity)))
        meta.consumer === :unspecified && push!(errors,
            "PredicateSchedule has no runtime consumer")
    end
    # The other two schedules, which had consumer checks and no default check
    # (2026-08-05_b audit, U5-14). `AtTurns` takes its list positionally, so
    # "the default" is what the schema declares for an instance built from it;
    # `AlwaysSchedule` declares no options at all, and asserting that makes
    # "no default check here" a stated fact rather than an omission that looks
    # like the same oversight.
    isempty(schedule_option_schema(AlwaysSchedule())) || push!(errors,
        "AlwaysSchedule declares options but validate_configuration_metadata " *
        "assumes it has none; add a default check alongside EveryNSteps'")
    # `AtTurns`' one option is a required positional, so its declared default is
    # the EMPTY construction -- checking against a populated instance would be
    # checking that a schema default equals a caller's argument, which is not a
    # claim about anything.
    let probe = AtTurns(Int[])
        for (name, meta) in pairs(schedule_option_schema(probe))
            isequal(getproperty(probe, name), meta.default) || push!(errors,
                "AtTurns.$(name) metadata default disagrees with the empty construction")
        end
    end
    observer_instances = (
        MomentObserver(; name="metadata"),
        CoordinateSnapshotObserver(; name="metadata"),
        BPMObserver(),
    )
    # BPMObserver was absent from these lists (U3-4); the tree guard below
    # keeps the next observer from repeating that.
    # Recursive for the same reason as the solver walk above (2026-09-07).
    # Actions by TYPE TREE, as the observers below: one `action_option_schema`
    # per concrete `AbstractBeamAction`, every option with a consumer.
    for T in _concrete_octopus_subtypes(AbstractBeamAction)
        if !hasmethod(action_option_schema, Tuple{Type{T}})
            push!(errors, "$(T) is a concrete Octopus beam action with no action_option_schema")
            continue
        end
        for (name, meta) in pairs(action_option_schema(T))
            meta.consumer === :unspecified && push!(errors,
                "$(T).$(name) has no runtime consumer")
        end
    end
    for T in _concrete_octopus_subtypes(AbstractBeamObserver)
        any(o -> o isa T, observer_instances) || push!(errors,
            "$(T) is a concrete AbstractBeamObserver with no validate_configuration_metadata coverage")
    end
    for observer_type in (MomentObserver, CoordinateSnapshotObserver, BPMObserver)
        for (name, meta) in pairs(observer_option_schema(observer_type))
            meta.consumer === :unspecified && push!(errors,
                "$(observer_type).$(name) has no runtime consumer")
        end
    end
    for observer in observer_instances
        schema_names = Set(keys(observer_option_schema(observer)))
        report_names = Set(entry.name for entry in configuration_report(observer))
        schema_names == report_names || push!(errors,
            "$(typeof(observer)) schema and configuration-report keys disagree")
        # NOTE (2026-08-05_b audit, U4-18; re-measured 2026-09-07): the
        # comparison above is REAL for the two observers whose reports are
        # hand-written tuples -- `MomentObserver` (BeamObservers.jl:795-802) and
        # `CoordinateSnapshotObserver` (:804-812), each naming its entry symbols
        # literally against a separately written schema -- and an IDENTITY for
        # `BPMObserver`, whose report is built by iterating the same
        # `_BPM_OBSERVER_OPTION_SCHEMA` const its schema accessor returns
        # (BPMObserver.jl:412 and :416), so both sides are `keys` of one object
        # and the check passes for any schema, correct or not. It is kept for
        # the two it bites on rather than dropped; the coverage it CANNOT give
        # for a derived report is supplied by the field check below.
        #
        # (The note here used to say "five observers". That was true when
        # written: 2026-08-11's legacy cut and the 2026-08-18/19 artifact sweep
        # took the concrete observer count from six to three, so the vacuous
        # fraction went from 1-in-6 to 1-in-3.)
    end
    # Every observer schema key must name a public FIELD.
    #
    # This was tried once and REVERTED, and the note recording that is why it
    # stayed absent: an option is a CONSTRUCTOR KEYWORD, not necessarily a
    # field, and three observers then exposed `capacity` while storing
    # `buffer_capacity`. Both of those observers were deleted in the 2026-08-11
    # legacy-observer cut, and the per-observer `capacity` option retired
    # 2026-08-18 -- `capacity=ConfigurationOptionMeta` appears nowhere in src/
    # today. The obstacle is gone, so the check is re-enabled rather than left
    # recorded as impossible.
    #
    # MEASURED BEFORE ENABLING: all three observers' schema keys are fields
    # today (2 of 2, 2 of 2, 12 of 12), so this passes on a correct tree. It is
    # a subset test, not equality: observers carry buffers and cursors that are
    # not options, which is why `BPMObserver` has 20 fields behind 12 options.
    #
    # It is also the check the docstring above has claimed all along ("schema
    # keys match public fields"); observers were the one family without it,
    # while every sibling has had it (LongitudinalSlicing, CUDAPICLaunchConfig,
    # the four solvers, StrongStrongTask, the diagnostics, both schedules).
    for observer_type in (MomentObserver, CoordinateSnapshotObserver, BPMObserver)
        stray = setdiff(Set(keys(observer_option_schema(observer_type))),
                        Set(fieldnames(observer_type)))
        isempty(stray) || push!(errors,
            "$(observer_type) schema keys are not fields: " *
            join(sort!(collect(stray)), ", "))
    end
    # ---- Stage 4b: the analysis block and the AbstractAnalysis tree guard
    # (LongitudinalSlicing form; design "Certification", campaign record 4b).
    _analysis_types = (TwissDispersionAnalysis, RingIntegrationAnalysis, PlaceholderAnalysis)
    for T in _analysis_types
        schema = analysis_option_schema(T)
        Set(keys(schema)) == Set(fieldnames(T)) ||
            push!(errors, "$(T) fields and metadata keys disagree")
        default = T()
        for (name, meta) in pairs(schema)
            meta.consumer === :unspecified && push!(errors, "$(T).$(name) has no runtime consumer")
            hasfield(T, name) || continue
            isequal(getproperty(default, name), meta.default) ||
                push!(errors, "$(T).$(name) metadata default disagrees with constructor")
        end
    end
    for T in _concrete_octopus_subtypes(AbstractAnalysis)
        T in _analysis_types || push!(errors,
            "$(T) is a concrete Octopus analysis with no block in " *
            "validate_configuration_metadata; add one (see the policy tree guard)")
    end
    isempty(errors) || throw(ArgumentError(join(errors, '\n')))
    return true
end

"""
    StrongStrongCollision(label; poisson_solver=nothing)

Line-level strong-strong collision marker. Place matching markers in both beam
lines at the physical collision location.

The marker may carry a collision-specific `poisson_solver`. If it does not,
`StrongStrongTask` uses its default solver.

```julia
ip = StrongStrongCollision(:ip; poisson_solver=GaussianPoissonSolver())
line1 = (arc1_to_ip, ip, arc1_after_ip)
line2 = (arc2_to_ip, ip, arc2_after_ip)
```

Outside a strong-strong task the marker is INERT (R2 of
`docs/design/machine_description_followups.md`, owner decision 2026-11-26): a
line holding it handed to `TrackingTask`, `one_turn_matrix` or `analyze`
appends nothing and changes nothing, so the lattice tracks bitwise as the same
lattice without the marker and its one-turn matrix is the same matrix. One
lattice of record thus serves the strong-strong machine, weak-strong tracking
(a `GaussianStrongBeamSpec` placed at the IP beside the inert marker) and the
analyses. Nothing warns: the task's binding receipt
(`:tracking_line_binding`, `:strong_strong_line_binding`) and
`configuration_report` carry `collision_markers`, the count a line holds.
"""
struct StrongStrongCollision{S} <: AbstractOctopusObject
    label::Symbol
    poisson_solver::S
end

StrongStrongCollision(label; poisson_solver=nothing) =
    StrongStrongCollision(Symbol(label), poisson_solver)

# The inert-member predicate of the single-beam compile (`_inert_in_single_beam`,
# src/elements/beam_line.jl): the strong-strong compile never consults it --
# `_append_strong_strong_line!` cuts the line at the marker before the element
# walk sees it -- so the two routes cannot disagree about who owns the marker.
_inert_in_single_beam(::StrongStrongCollision) = true

"""
    _strong_strong_hidden_markers(line) -> Vector{Tuple{Any,Vector{Tuple{Any,String}}}}

Every item of one strong-strong line that the cut compiles WHOLE while it holds
collision markers, with those markers and their placement paths
(`_collision_marker_sites`). The walk descends exactly what the cut descends
(`_append_strong_strong_line!`'s methods: a tuple or a vector recursed, a
marker bare or in a `LineEntry` a cut); every other item goes to the element
compile in one piece -- a line placed in a tuple or a vector, a line carrying
parameters of its own (bare, or a placement of a line), a line placement with
occurrence overrides -- and a marker inside it is compiled away as inert
(`_inert_in_single_beam`). The suite holds the two walks' container sets equal
through their methods.
"""
_strong_strong_hidden_markers(line) = _collect_hidden_collision_markers!(Any[], line)
_collect_hidden_collision_markers!(out, line::Tuple) =
    (foreach(item -> _collect_hidden_collision_markers!(out, item), line); out)
_collect_hidden_collision_markers!(out, line::AbstractVector) =
    (foreach(item -> _collect_hidden_collision_markers!(out, item), line); out)
_collect_hidden_collision_markers!(out, ::StrongStrongCollision) = out
_collect_hidden_collision_markers!(out, entry::LineEntry) =
    getfield(entry, :spec) isa StrongStrongCollision ? out : _collect_whole_item_markers!(out, entry)
_collect_hidden_collision_markers!(out, item) = _collect_whole_item_markers!(out, item)
function _collect_whole_item_markers!(out, item)
    sites = _collision_marker_sites(item)
    isempty(sites) || push!(out, (item, sites))
    return out
end

"""
    _refuse_hidden_collision_markers(line, which) -> nothing

Refuse, by name, a collision marker the strong-strong cut cannot see (plan
step 9 (c), the owner's answer 5): a marker inside an item the cut compiles
whole (`_strong_strong_hidden_markers`). Before it, one line doing it gave the
two lines' marker-count refusal and both lines doing it ran with no collision
at all, silently. Called by the task's construction for each line after
`_element_tuple` (the one site the tuple, vector, `BeamLine` and `Lattice`
inputs arrive at), so nothing is built, run or written. The message names the
line, the markers with their paths, the sub-line, why it compiles whole and a
remedy that puts the marker at the line's top level. A `TrackingTask` is not
touched: there a marker is inert wherever it sits and is counted (R2 of
docs/design/machine_description_followups.md).
"""
function _refuse_hidden_collision_markers(line, which::Integer)
    hidden = _strong_strong_hidden_markers(line)
    isempty(hidden) && return nothing
    item, sites = first(hidden)
    spec = item isa LineEntry ? getfield(item, :spec) : item
    subname = spec isa ElementSpec{:line} ? line_name(spec) : string(nameof(typeof(spec)))
    # A line's own state by the one rule the cut keeps it whole by (`_line_own_state_keys`; a label such as the
    # class form's `template` is not state: review lead R1-4 of plan step 9 (c)).
    own = spec isa ElementSpec{:line} ? string.(_line_own_state_keys(spec)) : String[]
    overridden = item isa LineEntry && !isempty(getfield(item, :overrides))
    why, remedy = if !isempty(own) || overridden
        keys_ = !isempty(own) ? own : sort!(string.(collect(keys(getfield(item, :overrides)))))
        ((!isempty(own) ? "it carries parameters of its own ($(join(own, ", ")))" :
                          "its placement carries occurrence overrides ($(join(keys_, ", ")))") *
         ", so it stays one placement the compile encloses whole",
         "split $(repr(subname)) at the marker and place the marker between the two parts at the " *
         "line's top level, each part carrying $(repr(subname))'s $(join(keys_, ", ")), " *
         "BeamLine(name, <before>..., BeamLine(\"<part a>\", <placements>...; $(first(keys_)) = ...), " *
         "marker, BeamLine(\"<part b>\", <placements>...; $(first(keys_)) = ...), <after>...) " *
         "(the parts then move separately: check that is the geometry meant), or drop the " *
         "$(!isempty(own) ? "parameters" : "overrides") so $(repr(subname)) dissolves into its placements")
    else
        ("it is placed inside a tuple or a vector, where a line is not dissolved",
         "give the line as a BeamLine, BeamLine(name, <children>...), whose structural sub-lines " *
         "dissolve into their placements at the task's admission, or splice $(repr(subname))'s " *
         "placements into the tuple, (..., line_entries(sub)..., ...)")
    end
    markers = join(("collision marker :$(getfield(m, :label)) at $(isempty(p) ? repr(subname) : p)"
                    for (m, p) in sites), ", ")
    more = length(hidden) > 1 ? " ($(length(hidden) - 1) more sub-line(s) of line$(which) hide markers too)" : ""
    throw(ArgumentError(
        "StrongStrongTask: line$(which) holds the $(markers) inside the sub-line $(repr(subname))$(more), " *
        "which the strong-strong cut compiles whole -- $(why) -- so the cut cannot see the marker " *
        "and its collision would never run (hidden in one line, the two lines' marker counts " *
        "disagree; hidden in both, no collision runs at all). A collision marker must be at the " *
        "top level of its line: $(remedy)."))
end

"""
    StrongStrongTask(line1, line2; policy=nothing,
                     default_poisson_solver=GaussianPoissonSolver(),
                     artifact=nothing, diagnostics=StrongStrongDiagnostics(),
                     loss_report=true, machine=nothing, reference_programs=(nothing, nothing))

Track two live beams through ordinary tracking lines containing matching
`StrongStrongCollision` markers.

The two lines must contain the same ordered collision labels, each marker at
the top level of its line (bare or placed in a `BeamLine`; a structural
sub-line of a `BeamLine` or a `Lattice` dissolves, so its marker counts): a
marker inside a sub-line the cut compiles whole -- a line placed in a tuple or
a vector, a line carrying parameters of its own, a line placement with
occurrence overrides -- is refused by name at construction (plan step 9 (c)).
Lines with no marker are a valid task: the two beams are tracked with no
collision, and a run artifact opens with no luminosity channel. Ordinary elements
before, between, and after collision markers are compiled into fused tracking
segments whenever possible. With `policy=nothing`, an execution policy is
inferred from the two beam containers passed to `execute!`. An explicit policy
must match both beams, including the CUDA device, and is resolved once for both
line streams and collision solvers. The immutable
`TrackingContext` used by context-aware stochastic tracking snapshots the
Octopus global RNG state at execution time.

```julia
ip = StrongStrongCollision(:ip; poisson_solver=solver)
line1 = (arc1_to_ip, ip, arc1_after_ip)
line2 = (arc2_to_ip, ip, arc2_after_ip)
task = StrongStrongTask(line1, line2)
execute!(task, beam1, beam2; turns=10)
```

Supply `reference_programs=(ref1, ref2)` in beam order. Each entry is
`nothing` or a ReferenceParticle with a TurnProgram energy knob. The beam
must start on its program at the first turn of the window. Accelerating
stations change units locally and must reach the next entrance. Without
stations the change of units follows the last segment. Each collision
uses the kicked beam's local energy unless its scale is explicit.
The task commits both references and its generator positions together
after successful output. On failure restore both beams' entrance
coordinates before retrying. The file may hold a tracked prefix.

`artifact` attaches the run artifact ([`RunArtifact`](@ref), or a bare path
as sugar): one HDF5 file per task -- THE output since the standalone files
retired (text luminosity 2026-08-18; the path keywords 2026-08-17). It
carries the per-collision luminosity channel on INDEPENDENT turn axes
(per-IP schedules may disagree freely: each collision writes a row exactly
when its own schedule evaluated), each stamped with the marker's arc length in
each beam's line (`s_beam1`, `s_beam2`; read as `s = (beam_1 = ..., beam_2 =
...)`, plan step 9), the named probe groups, and the
per-execution ledger. `RunArtifact(path; append=true)` continues one file
across `execute!` calls, tasks sharing the path, and process restarts, with
replayed windows dropped per group and a collision-label mismatch refused.
Read it back with one handle -- `read(TaskOutput(path), kind; ...)` --
and `MomentOutput(path; name=...)`. Design:
docs/design/run_artifact.md.

# Line binding and loss accounting

Each line compiles exactly as a `TrackingTask` line does (one shared
`_bind_line_entries`, since the 2026-10-19 fix batch): every `ThinRFCavitySpec`
is surveyed against ITS line's own arc length (`ds_turn`, a `harmon=`
frequency), every aperture is bound to that beam's loss record, and a
reference chain that does not compose is refused with the same message. A
`StrongStrongTask` therefore holds one loss record per beam:
`loss_record(task, 1)`, `loss_record(task, 2)`, and `loss_summary(beam, task)`
reconciles the beam it is handed (or `loss_summary(beam, task, which)`).
`loss_report = true` (the default, the TrackingTask's switch per beam) makes
every `execute!` reconcile BOTH beams, aperture or not, once (one `O(N)`
non-finite reduction per beam, not per turn) and report the accounting:
silent when nothing was lost; into the artifact's `/losses/beam_<i>` group
when one is attached and that beam's line carries an aperture (read back with
`read(TaskOutput(path), :losses).beam_1`), console-quiet with an artifact; on
`stdout` otherwise, labelled by beam and per aperture; with a warning whenever
particles went non-finite with no aperture responsible. `loss_report = false`
skips the reduction and with it the detection (the per-particle loss rows are
still written); the `:strong_strong_output` receipt carries the switch. Until
it existed (2026-12-06) a line with no aperture was not reconciled, so an
aperture-free run that lost particles under `allow_lost_particles` printed
nothing. Without `allow_lost_particles` a
collision refuses the particles an aperture killed, naming the aperture, the
beam and the remedy. The `:strong_strong_line_binding` receipt records, per
beam, what the compile bound.

Pass `diagnostics=StrongStrongDiagnostics(record_turn_times=true)` to
synchronize once at each turn boundary and record complete-turn wall time.
Retrieve structured results with `diagnostic_summary(task)`. The legacy
`record_turn_times` task keyword remains as a compatibility adapter.

Use `validate(StrongStrongGaussianBackendConsistencyContract())` to check the
soft-Gaussian solver across CPU and CUDA. Use
`validate(StrongStrongPICBackendConsistencyContract())` to check PIC
coordinates, luminosity, and persistent cache history.

# The machine description

Two [`Lattice`](@ref)s are accepted in place of the two lines
(`StrongStrongTask(lattice1, lattice2; ...)`): each enters through the one site
a line enters by (`_element_tuple`, design D15), so the task holds exactly the
placements the two bare lines give, and holds each lattice in its ordered
source-lattice slot (`task.source_lattices`), whose attached beam `execute!`
resolves when given `nothing` (or nothing) for that slot. A [`Machine`](@ref)'s
lattices are selected by name, `StrongStrongTask(machine[:ESR], machine[:HSR];
machine = machine)` (beam 1 with the first; the same lattice twice is two
beams in one ring); the `machine` option is provenance only (the snapshot the
run artifact embeds, the saved data the run checks read), each slot's lattice
one of its lattices by identity, refused by name otherwise, and without it the
task records the machine the two lattices derive (API migration stage 5,
ruling 30). The Machine-taking forms `StrongStrongTask(machine, :ESR, :HSR)`,
`StrongStrongTask(machine)` and a `Machine` given as a line, deprecated in stage
5, were removed in API migration stage 7 (ruling 46): each is refused by name
with the explicit selection as the remedy, nothing built, no warning.
"""
struct StrongStrongTask{L1<:Tuple,L2<:Tuple,S<:AbstractPoissonSolver} <: AbstractTask
    line1::L1
    line2::L2
    policy::Union{Nothing,AbstractExecutionPolicy}
    default_poisson_solver::S
    # The run artifact (docs/design/run_artifact.md): the one-HDF5-per-task
    # sink -- the task's ONE output -- carrying the per-collision luminosity
    # channel with independent turn axes, the named probe views, and the
    # execution ledger. Optional: with no artifact, nothing is written.
    artifact::Union{Nothing,RunArtifact}
    diagnostics::StrongStrongDiagnostics
    # The end-of-run loss accounting switch, the TrackingTask's `loss_report`
    # per beam (plan step 4, owner decision 18): `_report_strong_strong_losses!`
    # reads it; the `:strong_strong_output` receipt carries it.
    loss_report::Bool
    turn_times::Vector{Float64}
    completed_window::_WindowRecord
    pic_phase_times::Vector{Any}
    next_turn::Base.RefValue{Int64}
    turn_streams::_TurnStreams
    runtime_entries_cache1::Base.RefValue{Any}
    runtime_entries_cache2::Base.RefValue{Any}
    plan_cache1::Dict{Any,Any}
    plan_cache2::Dict{Any,Any}
    runtime_cache::Dict{Any,Any}
    # One loss record per BEAM (a particle is lost once; the two beams are
    # two populations), each allocated on first use for the representation
    # that line runs and keyed on its storage exactly as the TrackingTask's
    # `loss_record`/`loss_owner` pair is (`_ensure_loss_record!`, the shared
    # allocation in src/tasks/Tasks.jl). Until the 2026-10-19 fix batch (unit
    # R) the task had no record at all: an aperture in a strong-strong line
    # killed with no count, no row and no /losses group.
    loss_records::NTuple{2,Base.RefValue{Any}}
    loss_owners::NTuple{2,Base.RefValue{Any}}
    # What the constructor's sharing warnings named over both lines, read by
    # the resolved-line equal-digest check so one cause warns once
    # (`ReportedSharing`, src/tasks/Tasks.jl; 2026-10-16, fix group F).
    reported_sharing::ReportedSharing
    # The machine the task was given, by spelling (design D14). The
    # reference programs check the saved designs. `prepare_run_artifact!`
    # embeds its TOML snapshot in the run artifact (`read(out,
    # :machine)`, `read_machine(out)`). The two machine forms store the
    # machine they were handed; `StrongStrongTask(lattice1, lattice2)` stores
    # the two-lattice machine `Machine("<name1>+<name2>"; lattices = (l1, l2))`
    # with the roots both lattices declare as its shared ones, `Machine(l1)`
    # when one lattice object is both lines (two beams in one ring), and
    # `nothing`, with no warning, when no machine can hold the pair (two
    # distinct lattices of one name, since the names are a machine's keys;
    # roots that overlap as dotted prefixes). Two tuples, vectors or bare
    # lines are `nothing` too.
    machine::Union{Nothing,Machine}
    description_boundaries::Tuple
    # The rendered snapshot of `machine` keyed on the knob and spec epochs, the
    # TrackingTask's `machine_snapshot_cache` twin (R9, 2026-11-26): the
    # artifact renders and digests the machine once per distinct machine
    # state. `nothing` until the first prepare; never read by the tracking.
    machine_snapshot_cache::Base.RefValue{Any}
    # The ordered source-lattice slots (API migration stage 5, rulings 28-35): slot `i` holds
    # the `Lattice` line `i` was built from, the object itself, or `nothing` for a tuple, a
    # vector or a bare line. `execute!` resolves a slot's attached beam when given `nothing`
    # (or nothing at all) for it; the provenance `machine` records and never selects.
    source_lattices::NTuple{2,Union{Nothing,Lattice}}
    reference_programs::NTuple{2,Union{Nothing,ReferenceParticle}}
    # The per-task guard (API migration stage 5, ruling 32): a strong-strong task's caches, loss
    # records and plans have one owner, as the TrackingTask's do.
    execution_guard::Threads.Atomic{Int}
    # The observer objects each line places, in line order (`_each_placed_observer` over `line1` and
    # `line2`, once, at construction: the lines are immutable tuples of immutable placements), read by
    # the shared-observer refusal of every `execute!` before anything moves (ruling 33; the stage-5
    # review's lead S5-4). Walked per call instead, they cost 24-115 kB per `execute!` on the probe
    # lines of the pair-5+6 record (docs/history/api_migration_stages5_6_2026_12_03.md).
    placed_observers::NTuple{2,Vector{Any}}
end

"""
    configuration_report(task::StrongStrongTask)
    configuration_report(task::StrongStrongTask, beam1, beam2 = nothing)
    configuration_report(task::StrongStrongTask, beam1::Beam, beam2::Beam)

The task's configuration for the pair it would track. With no beams, or with
`nothing` in a slot, the pair `execute!` tracks for the same arguments: each
`nothing` slot's default, the attached beam of the `Lattice` that slot's line
was built from, resolved through the one helper `execute!` uses, with its
refusals and their text (every missing slot named at once; the same Beam in
both slots and shared coordinate storage refused as `execute!` refuses them;
owner decision 9b, 2026-12-05); the report is then
`configuration_report(task, beam1, beam2)` of the resolved pair: the policy
entries for beam 1's storage, the output entry, the diagnostics, each
collision solver's entries with its derived kick scales, and each line's
spec-level binding.
"""
configuration_report(task::StrongStrongTask) = configuration_report(task, nothing, nothing)
configuration_report(task::StrongStrongTask, beam1::Union{Nothing,Beam}) = configuration_report(task, beam1, nothing)
# At least one slot is `nothing` (the Beam, Beam method below is more specific): the slot forms of
# `execute!`, resolved by the same helper, with the same pair refusals before the report is built.
function configuration_report(task::StrongStrongTask, beam1::Union{Nothing,Beam}, beam2::Union{Nothing,Beam})
    return _with_strong_strong_beams(task, beam1, beam2) do b1, b2, sources
        _refuse_strong_strong_pair(b1, b2, sources)
        configuration_report(task, b1, b2)
    end
end

function configuration_report(task::StrongStrongTask, beam1::Beam, beam2::Beam)
    policy = _resolve_strong_strong_policy(task, beam1, beam2)
    public_policy = task.policy === nothing ?
        (backend_type(policy) === CPUThreadsBackend ? CPUThreadsExecutionPolicy() : CUDAExecutionPolicy()) :
        task.policy
    blocks1 = Base.ScopedValues.with(_REFERENCE_CONTEXT => beam1.reference) do
        _strong_strong_runtime_blocks(task, 1)
    end
    blocks2 = Base.ScopedValues.with(_REFERENCE_CONTEXT => beam2.reference) do
        _strong_strong_runtime_blocks(task, 2)
    end
    _validate_strong_strong_blocks(blocks1, blocks2)
    moving = ntuple(i -> _strong_strong_reference_source(task,i) !== :beam,2)
    # Each in the beams' numeric type, refused as execute! refuses (`_resolve_solver_type`).
    solvers = unique(_resolved_collision_solver(task, block1.collision, block2.collision, beam1, beam2,
                                                "configuration_report(task, ...) collision $(block1.collision.label)")
                     for (block1, block2) in zip(blocks1, blocks2)
                     if block1.collision !== nothing)
    return (
        policy=configuration_report(public_policy, beam1.rep),
        # The one artifact entry both task reports share (`_ra_artifact_entry`,
        # src/tasks/RunArtifact.jl): `:unresolved` while `append` or
        # `record_turn_values` is requested, since both are decided at
        # prepare and reported by the `:run_artifact_output` receipt -- this
        # entry used to call the request `:resolved` (2026-10-16, S4-2).
        # `loss_report` beside it, the TrackingTask report's pair (plan step 4).
        output=(_ra_artifact_entry(task.artifact, :strong_strong_output),
                ConfigurationEntry(:loss_report, task.loss_report, task.loss_report, :resolved,
                    task.loss_report ?
                    "each beam's loss accounting is reconciled and reported" :
                    "the loss reconciliation is skipped for both beams: no unattributed warning, no " *
                    "console summary, no summary in the artifact's /losses/beam_<i> groups",
                    :strong_strong_output)),
        diagnostics=configuration_report(task.diagnostics; backend=backend_type(policy)),
        # Each solver's entries, with a kick scale the solver leaves to the
        # beams resolved to the value the collide will use (R5, 2026-11-26).
        solvers=Tuple(_solver_report_with_derived_kicks(
                          configuration_report(solver; policy=public_policy,
                                               backend=backend_type(policy)),
                          solver, beam1, beam2, moving) for solver in solvers),
        reference_programs=task.reference_programs,
        gaussian_fields=(_line_field_report(task.line1), _line_field_report(task.line2)),
        # What each line's compile binds (`_bind_line_entries`): the spec-level
        # half -- aperture count, surveyed cavities, the circumference `ds_turn`
        # wraps -- which a report can state before the run. Whether a loss
        # record is attached is decided at execute!, per beam, and carried by
        # the `:strong_strong_line_binding` receipt, not guessed here.
        binding=(beam1=_binding_report(blocks1.binding),
                 beam2=_binding_report(blocks2.binding)),
    )
end

_binding_report(binding::NamedTuple) =
    (apertures=binding.apertures, rf_cavities=binding.rf_cavities,
     accelerating_cavities=binding.accelerating_cavities, circumference=binding.circumference,
     collision_markers=binding.collision_markers)

required_contracts(::Type{<:StrongStrongTask}) =
    DataType[StrongStrongGaussianBackendConsistencyContract,
             StrongStrongPICBackendConsistencyContract,
             StrongStrongPICMultiProcessConsistencyContract]
required_contracts(::StrongStrongTask) =
    DataType[StrongStrongGaussianBackendConsistencyContract,
             StrongStrongPICBackendConsistencyContract,
             StrongStrongPICMultiProcessConsistencyContract]

function StrongStrongTask(line1, line2; kwargs...)
    haskey(kwargs,:reference_program) && throw(ArgumentError(
        "StrongStrongTask takes reference_programs=(ref1, ref2), with nothing for a beam without a program."))
    _strong_strong_refuse_unknown_keywords(kwargs)
    return _strong_strong_task(line1, line2; kwargs...)
end

"""
    _strong_strong_task(line1, line2; machine = nothing, kwargs...) -> StrongStrongTask

The line form's body. The `machine` field (design D14) is the `machine` option when one is given
(API migration stage 5, ruling 30: provenance only, each slot's lattice one of its lattices by
identity, refused by name otherwise), else derived from the two lines (`_strong_strong_machine`);
the retired machine forms pass the machine they were handed as that option. Every keyword,
refusal and warning of `StrongStrongTask(line1, line2; kwargs...)` lives here.
"""
function _strong_strong_task(line1, line2;
                          reference_programs=(nothing,nothing),
                          machine::Union{Nothing,Machine}=nothing,
                          policy::Union{Nothing,AbstractExecutionPolicy}=nothing,
                          seed=_NOT_GIVEN,               # retired 2026-10-16; throws below, `nothing` included
                          default_poisson_solver::AbstractPoissonSolver=GaussianPoissonSolver(),
                          poisson_solver::Union{Nothing,AbstractPoissonSolver}=nothing,
                          luminosity_path=_NOT_GIVEN,    # retired 2026-08-17; throws below, `nothing` included
                          luminosity_append=_NOT_GIVEN,  # retired 2026-08-17; throws below, `nothing` included
                          luminosity=_NOT_GIVEN,         # retired 2026-08-18; throws below, `nothing` included
                          artifact::Union{Nothing,RunArtifact,AbstractString}=nothing,
                          diagnostics::StrongStrongDiagnostics=StrongStrongDiagnostics(),
                          loss_report=true,  # a Bool, refused by name otherwise (below)
                          record_turn_times=nothing)  # `nothing` (not given) or a Bool, refused by name otherwise
    reference_programs isa NTuple{2,Union{Nothing,ReferenceParticle}} || throw(ArgumentError(
        "StrongStrongTask reference_programs must be a pair of ReferenceParticle or nothing entries"))
    for i in 1:2
        try
            _checked_reference_program(reference_programs[i])
        catch err
            err isa ArgumentError || rethrow()
            throw(ArgumentError("StrongStrongTask reference_programs[$i]: $(err.msg)"))
        end
    end
    loss_report = _require_bool("StrongStrongTask", :loss_report, loss_report)
    record_turn_times === nothing || _require_bool("StrongStrongTask", :record_turn_times, record_turn_times)
    line_tuple1 = _element_tuple(line1)
    line_tuple2 = _element_tuple(line2)
    # A collision marker the cut cannot see, refused by name before anything is
    # built (plan step 9 (c), the owner's answer 5).
    _refuse_hidden_collision_markers(line_tuple1, 1)
    _refuse_hidden_collision_markers(line_tuple2, 2)
    # The task's line inputs as given: a Machine never reaches this point (`_element_tuple` above refuses it by
    # name since API migration stage 7, ruling 46; the retired fourth route that stood for its lattice is gone).
    input1 = line1
    input2 = line2
    # The ordered slots and the provenance, judged before any warning or object (ruling 30).
    slots = (_task_source_lattice(input1), _task_source_lattice(input2))
    provenance = if machine === nothing
        _strong_strong_machine(input1, input2)
    else
        _check_provenance_slot(slots[1], machine, "StrongStrongTask", " (slot 1)")
        _check_provenance_slot(slots[2], machine, "StrongStrongTask", " (slot 2)")
        machine
    end
    _warn_duplicate_radiation_streams((line_tuple1..., line_tuple2...))
    reported_sharing = ReportedSharing()
    # Retired with the TrackingTask twin (2026-10-16 neighbour audit, U3-1):
    # the keyword warned and then ignored the value.
    # A retired keyword is refused by its PRESENCE (`_given`; plan step 5b, the owner's answer 6 of
    # 2026-12-06), so a given `nothing` is refused too.
    _given(seed) && throw(ArgumentError(
        "the StrongStrongTask seed keyword was retired (it was ignored after a " *
        "deprecation warning): seed the counter RNG with " *
        "set_global_rng!(seed=$(_retired_seed_value(seed))) before constructing the task"))
    solver = poisson_solver === nothing ? default_poisson_solver : poisson_solver
    # The retired keywords are kept in the signature only to throw a precise
    # error naming the replacement (a non-default request is honoured or
    # rejected, never silently dropped; a bare unknown-keyword MethodError
    # would not say what to do instead). Retired 2026-08-17, phase 2 of the
    # unification -- they were sugar for the observer since phase 1.
    (_given(luminosity_path) || _given(luminosity_append) || _given(luminosity)) && throw(ArgumentError(
        "StrongStrongTask: " *
        join(("`$(k)`" for (k, v) in ((:luminosity_path, luminosity_path), (:luminosity_append, luminosity_append),
                                       (:luminosity, luminosity)) if _given(v)), ", ") * ": " *
        "the standalone luminosity outputs were retired (text observer " *
        "2026-08-18; the path keywords 2026-08-17): pass " *
        "artifact=RunArtifact(path; append=..., capacity=...) or " *
        "artifact=path, and read it back with " *
        "read(TaskOutput(path), :luminosity)."))
    art = artifact === nothing ? nothing :
          artifact isa RunArtifact ? artifact : RunArtifact(String(artifact))
    if record_turn_times !== nothing
        diagnostics == StrongStrongDiagnostics() || throw(ArgumentError(
            "use either diagnostics or the compatibility record_turn_times keyword, not both"
        ))
        diagnostics = StrongStrongDiagnostics(record_turn_times=record_turn_times)
    end
    task = StrongStrongTask(
        line_tuple1,
        line_tuple2,
        policy,
        solver,
        art,
        diagnostics,
        loss_report,
        Float64[],
        _window_record(),
        Any[],
        Ref{Int64}(0),
        _TurnStreams(),
        Ref{Any}(nothing),
        Ref{Any}(nothing),
        Dict{Any,Any}(),
        Dict{Any,Any}(),
        Dict{Any,Any}(),
        (Ref{Any}(nothing), Ref{Any}(nothing)),
        (Ref{Any}(WeakRef(nothing)), Ref{Any}(WeakRef(nothing))),
        reported_sharing,
        provenance,
        (_description_boundaries(input1), _description_boundaries(input2)),
        Ref{Any}(nothing),
        slots,
        reference_programs,
        Threads.Atomic{Int}(0),
        (_placed_observers(line_tuple1), _placed_observers(line_tuple2)),
    )
    return task
end

# The builder's keyword roster, read from its method rather than copied by hand
# (`only`: a second method would need a second roster, and fails loudly here).
_strong_strong_builder_keywords() = Tuple(Base.kwarg_decl(only(methods(_strong_strong_task))))
const _STRONG_STRONG_KEYWORDS = _strong_strong_builder_keywords()

# The public line builders own the accepted keywords. A forwarding splat
# contributes no option. The paired builder also owns the rejection roster.
_task_nonoptions(::Type{TrackingTask}) = (
    structural=(:hooks, :contracts, :analyses), delegated=(:policy,),
    retired=(:seed, :actions, :observers, :loss_log, :luminosity))
_task_nonoptions(::Type{StrongStrongTask}) = (
    structural=(), delegated=(:policy, :default_poisson_solver, :poisson_solver, :diagnostics, :record_turn_times),
    retired=(:seed, :luminosity_path, :luminosity_append, :luminosity))

function _task_metadata_errors(task, schema)
    T = task isa StrongStrongTask ? StrongStrongTask : TrackingTask
    errors = String[]
    accepted = Set(k for m in methods(T) if m.module === (@__MODULE__)
                     for k in Base.kwarg_decl(m) if !endswith(String(k), "..."))
    if T === StrongStrongTask
        builder = _strong_strong_builder_keywords()
        builder == _STRONG_STRONG_KEYWORDS || push!(errors, "StrongStrongTask forwarding disagrees with its builder")
        union!(accepted, builder)
    end
    exceptions = Set(Iterators.flatten(values(_task_nonoptions(T))))
    for key in setdiff(exceptions, accepted)
        push!(errors, "$T.$key is exempt but absent from the constructor")
    end
    expected = setdiff(accepted, exceptions)
    for key in setdiff(expected, keys(schema))
        push!(errors, "$T.$key is missing from the task schema")
    end
    for (key, meta) in pairs(schema)
        key in expected || push!(errors, "$T.$key is not a task option")
        meta.consumer === :unspecified && push!(errors, "$T.$key has no runtime consumer")
        if !hasfield(typeof(task), key)
            push!(errors, "$T schema names a key the type does not have: $key")
        elseif !isequal(getproperty(task, key), meta.default)
            push!(errors, "$T.$key metadata default disagrees with constructor")
        end
    end
    return errors
end

"""
    _strong_strong_refuse_unknown_keywords(kwargs) -> nothing

Refuse, by name, a keyword the line form's body (`_strong_strong_task`) does
not take, before a public form forwards its keywords to it. Since the stage-4
split the public `StrongStrongTask(line1, line2; kwargs...)` is a wrapper, so
an unknown keyword's `MethodError` named the inner builder
(`no method matching _strong_strong_task(::Tuple, ::Tuple, ::Nothing; foo=1)`)
and not the constructor the caller wrote; the two machine forms forwarded the
same way (machine-description stage 5 neighbour audit, unit B, 2026-11-25).
The roster is the builder's own keyword list (`_STRONG_STRONG_KEYWORDS`); the
retired keywords stay in it since each throws its own message naming the
replacement.
"""
function _strong_strong_refuse_unknown_keywords(kwargs)
    for key in keys(kwargs)
        key in _STRONG_STRONG_KEYWORDS && continue
        throw(ArgumentError(
            "StrongStrongTask: unknown keyword `$(key)`; the keywords are " *
            join(string.(_STRONG_STRONG_KEYWORDS), ", ")))
    end
    return nothing
end

"""
    _strong_strong_machine(line1, line2) -> Union{Nothing,Machine}

The machine a `StrongStrongTask` built from two lines records (design D14).
Two `Lattice`s: one object given twice is its implicit one-lattice machine
(`Machine(l1)`, two beams in one ring); two lattices of different names are
the two-lattice machine `Machine("<name1>+<name2>"; lattices = (l1, l2))`
whose shared roots are the roots both declare (so the machine-level tripwire
of D7 accepts what the two lattices already read together); and `nothing`,
with no warning, when no machine can hold the pair: two distinct lattices of
one name (the names are a machine's keys) or roots that overlap as dotted
prefixes (`_knob_root_overlaps`). Anything else (tuples, vectors, bare lines,
a lattice beside a tuple) is `nothing`: there is no lattice context to
snapshot. Never refuses: the line form accepted every such pair before the
field existed and still does.
"""
_strong_strong_machine(line1, line2) = nothing
function _strong_strong_machine(l1::Lattice, l2::Lattice)
    l1 === l2 && return Machine(l1)
    name1, name2 = _lattice_name(l1), _lattice_name(l2)
    name1 == name2 && return nothing
    roots1, roots2 = getfield(l1, :knob_roots), getfield(l2, :knob_roots)
    any(_knob_root_overlaps(a, b) for a in roots1 for b in roots2) && return nothing
    shared = Tuple(r for r in roots1 if r in roots2)
    return Machine(name1 * "+" * name2; lattices=(l1, l2),
                   knob_root=isempty(shared) ? nothing : shared)
end

"""
    StrongStrongTask(machine::Machine; kwargs...)
    StrongStrongTask(machine::Machine, lattice1, lattice2; kwargs...)

Refused by name (API migration stage 7, ruling 46). The Machine-taking forms that
chose a machine's lattices by count or declaration order, deprecated in stage 5,
were removed; the two arities nothing else catches stay as refusals naming the
replacement, `StrongStrongTask(machine[:A], machine[:B]; machine = machine)` (beam 1
with `:A`; the same lattice twice is legal, two beams in one ring), the machine
kept as the task's provenance through the `machine` option. A `Machine` given as a
line is refused by `_element_tuple` on the same terms.
"""
function StrongStrongTask(machine::Machine, lattice1::Union{Symbol,AbstractString},
                          lattice2::Union{Symbol,AbstractString}; kwargs...)
    throw(ArgumentError(_strong_strong_machine_refusal(machine, "StrongStrongTask(machine, $(repr(lattice1)), $(repr(lattice2)))")))
end
StrongStrongTask(machine::Machine; kwargs...) =
    throw(ArgumentError(_strong_strong_machine_refusal(machine, "StrongStrongTask(machine)")))
_strong_strong_machine_refusal(machine::Machine, spelling::AbstractString) =
    "$(spelling): a Machine is not a line pair; $(_machine_holds(machine)). Select the lattices by name and keep the " *
    "machine as the task's provenance, StrongStrongTask(machine[:A], machine[:B]; machine = machine) (beam 1 with :A; " *
    "the same lattice twice is two beams in one ring)$(_machine_pair_hint(machine)), or " *
    "TrackingTask(machine[:NAME]; machine = machine) for one line. API migration stage 7 removed the Machine-taking " *
    "StrongStrongTask forms (deprecated spellings since stage 5)"

"""Return a copy of this rank's complete-turn timings in seconds. See [`max_turn_timings`](@ref)."""
turn_timings(task::StrongStrongTask) = copy(task.turn_times)

"""
    run_communicator(task::Union{TrackingTask,StrongStrongTask})

Read the completed multi-process window's zero-based `rank`, communicator
size `nranks`, `resolved_by` (`:mpi_communicator` or `:serial_passthrough`)
and resolved worker count `threads` on this rank. This local query needs
no audit and makes no MPI calls. Returns `nothing` for ordinary CPU or
CUDA policies, before execution and while the timing buffer belongs to
an unfinished window.
"""
function run_communicator(task::Union{TrackingTask,StrongStrongTask})
    window = task.completed_window[]
    (window === nothing || window.policy === nothing) && return nothing
    policy = window.policy
    context = policy.multi_process::MultiProcessContext
    return (rank=context.rank, nranks=context.nranks,
            resolved_by=context.resolved_by, threads=policy.threads)
end

"""
    max_turn_timings(task::Union{TrackingTask,StrongStrongTask}) -> Vector{Float64}

Return the largest complete-turn time in seconds at each turn of the
completed window. With MPI every rank must call this collective on the
same window in the same order from the main thread after `execute!`
and before `MPI.Finalize()`. No reduction occurs inside the turn loop.
The series is empty when timing was disabled on every rank. A single
process gets a copy. [`turn_timings`](@ref) stays local and unchanged.
"""
function max_turn_timings(task::Union{TrackingTask,StrongStrongTask})
    window = task.completed_window[]
    window === nothing && throw(ArgumentError("max_turn_timings requires a completed execution window"))
    series = turn_timings(task)
    policy = window.policy
    (policy === nothing || policy.multi_process.nranks == 1) && return series
    return _with_resolved_policy(policy) do
        _check_collective_thread(:max_turn_timings)
        _mp_finalized(_mp_comm()) && throw(ArgumentError("call max_turn_timings before MPI.Finalize()"))
        # Vote on the absolute window and count before any variable-size
        # transfer. A missing series on just one rank must fail everywhere.
        for value in (window.first_turn, window.turns, length(series))
            lo, hi = _mp_allminmax(value, value)
            lo == hi || throw(ArgumentError("max_turn_timings: window or timing count differs across ranks"))
        end
        isempty(series) && return series
        _mp_allmax!(series)
        return series
    end
end

"""Return structured CUDA PIC phase records from the most recent execution."""
pic_phase_timings(task::StrongStrongTask) = copy(task.pic_phase_times)
"""Return explicit diagnostic configuration and collected timing results."""
diagnostic_summary(task::StrongStrongTask) = (
    configuration=task.diagnostics,
    turn_timings=turn_timings(task),
    pic_phase_timings=pic_phase_timings(task),
)

"""
    execute!(task::StrongStrongTask; turns=1, start_turn=nothing)
    execute!(task::StrongStrongTask, beam1; turns=1, start_turn=nothing)
    execute!(task::StrongStrongTask, beam1, beam2; turns=1, start_turn=nothing)

Execute a strong-strong task in place. Which pair a call tracks (API migration stage 5, the
design's execution table; `nothing` keeps a slot's default, and an omitted second argument is
`nothing`, never a copy of the first):

| Strong-strong execution | Resolved ordered pair |
|---|---|
| `execute!(task)` or `execute!(task, nothing, nothing)` | Both source lattice defaults. |
| `execute!(task, nothing, new_beam)` | First default, explicit second beam. |
| `execute!(task, new_beam, nothing)` | Explicit first beam, second default. |
| `execute!(task, new_beam1, new_beam2)` | Both explicit beams. |

A slot's default is the attached beam (`lattice.beam`) of the `Lattice` that slot's line was built
from, read once at the call's entry and tracked in place. Both slots are resolved first; then a
missing slot (a line built from a tuple, a vector or a bare line, or a lattice with no attached
beam), the same `Beam` in both slots (two defaults of one lattice included), or two beams sharing
coordinate storage (a view, reshape or reinterpretation of one buffer; equal numbers in separate
arrays are two beams) are refused by name before the stored turn, the coordinates, the
references, the loss records or the artifact move, and so is one observer object
placed in both lines (one lattice in both slots, or one object in two lines; ruling 33), whose
readings would record both beams in one place. Two independent beams through one lattice
(`StrongStrongTask(lat, lat)`) are valid, its observers excepted. The call is then admitted by the per-task
guard (a strong-strong task cannot execute concurrently or recursively) and the process-wide
storage table (no other `execute!` in progress may be tracking either beam's coordinates), both
released on every exit. Under a multi-process policy use matching attachments and
storage backends on all ranks. After beam selection the active communicator agrees
on local admission, including storage ownership, before resolving the shards. Successful calls continue from the task's next absolute turn so schedules, stochastic
elements, diagnostics, and luminosity output retain global turn numbering across chunked runs; a
replaced default keeps that turn. A nonnegative `start_turn` can reposition
addressable inputs. A generator on either line requires contiguous windows
from turn zero. Both lines can share one generator. A failed call leaves the
stored turn and generator state at the window entrance. Coordinates from
earlier turns may already have changed.

Returns the tracked `(beam1, beam2)`.
"""
function execute!(task::StrongStrongTask, beam1::Beam, beam2::Beam;
                  turns::Integer=1, start_turn=nothing)
    return _execute_strong_strong!(task, beam1, beam2, (nothing, nothing); turns=turns, start_turn=start_turn)
end
execute!(task::StrongStrongTask; turns::Integer=1, start_turn=nothing) =
    execute!(task, nothing, nothing; turns=turns, start_turn=start_turn)
execute!(task::StrongStrongTask, beam1::Union{Nothing,Beam}; turns::Integer=1, start_turn=nothing) =
    execute!(task, beam1, nothing; turns=turns, start_turn=start_turn)
# At least one slot is `nothing` (the Beam, Beam method is more specific): both slots are
# resolved, each default counted in flight, before anything is judged (`_with_strong_strong_beams`,
# the one resolution the report shares).
function execute!(task::StrongStrongTask, beam1::Union{Nothing,Beam}, beam2::Union{Nothing,Beam};
                  turns::Integer=1, start_turn=nothing)
    return _with_strong_strong_beams(task, beam1, beam2) do r1, r2, sources
        _execute_strong_strong!(task, r1, r2, sources; turns=turns, start_turn=start_turn)
    end
end

"""
    _with_strong_strong_beams(f, task::StrongStrongTask, beam1, beam2) -> f(r1, r2, sources)

The one resolution of a strong-strong task's ordered pair (API migration stage 5, the execution
table; owner decision 9b, 2026-12-05), shared by `execute!(task, ...)` and
`configuration_report(task)`: a `nothing` slot takes the attached beam of the lattice that slot's
line was built from, both slots resolved and each default counted in flight before anything is
judged, released on every exit. Every missing slot (a line built from a tuple, a vector or a bare
line; a lattice with nothing attached) is named in one refusal, one text for both callers, before
`f` runs. `sources` holds the lattice a default came from, `nothing` for an explicit beam.
"""
function _with_strong_strong_beams(f::F, task::StrongStrongTask, beam1::Union{Nothing,Beam},
                                   beam2::Union{Nothing,Beam}) where {F}
    held = Lattice[]
    try
        r1 = _strong_strong_default!(held, task, 1, beam1)
        r2 = _strong_strong_default!(held, task, 2, beam2)
        missing_slots = String[]
        for (which, given, resolved) in ((1, beam1, r1), (2, beam2, r2))
            resolved === nothing || continue
            lattice = task.source_lattices[which]
            push!(missing_slots, lattice === nothing ?
                "slot $(which) has no default (line $(which) was built from a tuple, a vector or a bare line)" :
                "slot $(which): lattice $(repr(_lattice_name(lattice))) has no attached beam")
        end
        isempty(missing_slots) || throw(ArgumentError(
            "the default beams of execute!(task, ...) and configuration_report(task): " * join(missing_slots, "; ") *
            ". Attach a beam, lattice.beam = beam, or pass it, execute!(task, beam1, beam2), where nothing keeps a " *
            "slot's default, or configuration_report(task, beam1, beam2)"))
        sources = (beam1 === nothing ? task.source_lattices[1] : nothing,
                   beam2 === nothing ? task.source_lattices[2] : nothing)
        return f(r1, r2, sources)
    finally
        foreach(_lattice_release!, held)
    end
end
_strong_strong_default!(held, task, which, given::Beam) = given
function _strong_strong_default!(held, task, which, ::Nothing)
    lattice = task.source_lattices[which]
    lattice === nothing && return nothing
    push!(held, lattice)
    return _lattice_resolve!(lattice)
end
_strong_strong_source(::Nothing) = "an explicit beam"
_strong_strong_source(lattice::Lattice) = "lattice $(repr(_lattice_name(lattice)))'s attached beam"

# ---------------------------------------------------------------------------
# Each live beam keeps its entrance reference until the whole window
# succeeds, including the writer on rank zero.
# ---------------------------------------------------------------------------
_strong_strong_line(task::StrongStrongTask, which::Integer) = which == 1 ? task.line1 : task.line2
_strong_strong_cache(task, which) = which == 1 ? task.runtime_entries_cache1 : task.runtime_entries_cache2
_strong_strong_reference_source(task::StrongStrongTask, which::Integer) =
    task.reference_programs[which] !== nothing ? :ramp :
    _has_accelerating_cavity(_strong_strong_line(task, which)) ? :accelerating : :beam

function _strong_strong_exit_reference(task::StrongStrongTask, beam::Beam, which::Integer, next_turn::Integer)
    current = beam.reference
    current === nothing && return nothing
    cached = _strong_strong_cache(task,which)[]
    cached === nothing && return current
    plan = cached[1].turn_plan
    ref = task.reference_programs[which]
    ref === nothing || return _reference_at(ref,plan.program,next_turn)
    iszero(next_turn) && return current
    _has_accelerating_cavity(_strong_strong_line(task, which)) || return current
    moved = _turn_exit_reference(plan)
    moved === nothing || return moved
    exit = _accelerating_exit_reference(_strong_strong_physics_line(cached[1]), current)
    return exit === nothing ? current : exit
end

"""
    _open_strong_strong_mesh_cells!(task, labels)

A fresh `_PICMeshCellRecord` per collision label for the window about to run,
in `task.runtime_cache` under `(:pic_mesh_cells, label)`, where
`_strong_strong_collide!` hands it to the PIC routes (`_pic_mesh_cell_sink`).
Every rank opens the same set (the labels are the task's), so the window's end
reduces the same records on every rank. Only with an artifact.
"""
function _open_strong_strong_mesh_cells!(task::StrongStrongTask, labels)
    labels === nothing && return nothing
    for label in labels
        task.runtime_cache[(:pic_mesh_cells, Symbol(label))] = _PICMeshCellRecord()
    end
    return nothing
end

"""
    _record_strong_strong_mesh_cells!(task, labels)

The window's `/pic_mesh_cells` rows (`_ra_write_pic_mesh_cells!`), one per
collision label and direction (`source_beam` 1, then 2; the owner's answer 5
of 2026-12-08) whose solves settled at least one mesh, in label order: the
counts and the cell sums all-summed (each mesh counted by one rank, its owner
on the slice-aligned route, rank 0 where every rank settles it,
`_pic_mesh_settled_redundantly`), the ratio extremes all-min'ed and
all-max'ed across the ranks under MPI (three collectives per label, both
directions in each, issued on every rank: the record set is the same on every
rank and the verdict "no solves" is taken on the summed count), written by
rank 0. Means are the sums over the summed count. A no-op without an artifact.
"""
function _record_strong_strong_mesh_cells!(task::StrongStrongTask, labels)
    art = task.artifact
    (art === nothing || labels === nothing) && return nothing
    rows = NamedTuple[]
    for label in labels
        rec = get(task.runtime_cache, (:pic_mesh_cells, Symbol(label)), nothing)
        rec isa _PICMeshCellRecord || continue
        # Per direction d (a column): solves, cached, the six sums; flattened for the collectives.
        totals = vec(vcat(Float64.(rec.solves'), Float64.(rec.cached'), rec.sums))
        lo = vec(copy(rec.ratio_min))
        hi = vec(copy(rec.ratio_max))
        if _mp_nranks() > 1
            _mp_allsum!(totals)
            _mp_allmin!(lo)
            _mp_allmax!(hi)
        end
        t = reshape(totals, 8, 2); l = reshape(lo, 2, 2); h = reshape(hi, 2, 2)
        for d in 1:2
            n = t[1, d]
            n > 0 || continue
            push!(rows, (label=String(label), source_beam=d, solves=Int(n), cached_solves=Int(t[2, d]),
                         requested_cell_x=t[3, d] / n, requested_cell_y=t[4, d] / n,
                         effective_cell_x=t[5, d] / n, effective_cell_y=t[6, d] / n,
                         ratio_x_min=l[1, d], ratio_x_mean=t[7, d] / n, ratio_x_max=h[1, d],
                         ratio_y_min=l[2, d], ratio_y_mean=t[8, d] / n, ratio_y_max=h[2, d]))
        end
    end
    _ra_write_pic_mesh_cells!(art, rows)
    return nothing
end

function _record_strong_strong_reference_outcome!(task::StrongStrongTask, beams::Tuple, policy, next_turn)
    exits = [(which, _strong_strong_exit_reference(task, beams[which], which, next_turn)) for which in 1:2]
    art = task.artifact
    art === nothing || _ra_complete_beam_references!(art, exits)
    for which in 1:2
        source = _strong_strong_reference_source(task,which)
        source === :beam && continue
        beam = beams[which]
        _record_execution!(:beam_references, backend_type(policy),
            (slot=art === nothing ? 0 : art.execution_slot, beam=which,
             source=beam.reference === nothing ? :none : source,
             design=_ra_reference_receipt(_saved_design_reference(task.machine, task.source_lattices[which])),
             initial=_ra_reference_receipt(beam.reference), current=_ra_reference_receipt(exits[which][2]),
             construction=_ra_reference_receipt(beam.construction_reference)))
    end
    return nothing
end

# The pair refusals of a resolved strong-strong pair: one Beam in both slots, or two beams sharing
# coordinate storage. Run by `_execute_strong_strong!` and by the report's slot forms (owner decision
# 9b: the report gives `execute!`'s refusals in their text).
function _refuse_strong_strong_pair(beam1::Beam, beam2::Beam, sources)
    beam1 === beam2 && throw(ArgumentError(
        "execute!(task, ...): slot 1 ($(_strong_strong_source(sources[1]))) and slot 2 " *
        "($(_strong_strong_source(sources[2]))) are the same Beam; a strong-strong collision tracks two beams: " *
        "pass the second explicitly, execute!(task, nothing, other_beam)"))
    shared = _shared_coordinates(beam1.rep, beam2.rep)
    isempty(shared) || throw(ArgumentError(
        "execute!(task, ...): slot 1 ($(_strong_strong_source(sources[1]))) and slot 2 " *
        "($(_strong_strong_source(sources[2]))) share coordinate storage (" *
        join(("$(a) of slot 1 with $(b) of slot 2" for (a, b) in shared), ", ") * "): one buffer is one beam, " *
        "whatever views, reshapes or reinterpretations of it are taken; build each beam on its own arrays"))
    return nothing
end

# The one place a StrongStrongTask receives its resolved pair (ruling 35): the pair refusals,
# then the per-task guard and the storage admission, then the window.
function _execute_strong_strong!(task::StrongStrongTask, beam1::Beam, beam2::Beam, sources;
                                 turns::Integer=1, start_turn=nothing)
    distributed = task.policy isa MultiProcessExecutionPolicy
    distributed || _refuse_strong_strong_pair(beam1,beam2,sources)
    # The shared numeric configuration is checked before any activation
    # receipt. Storage identity is local to each process.
    _refuse_strong_strong_solver_types(task,beam1,beam2)
    _refuse_shared_placed_observers(task)
    if distributed
        # A conflicting storage owner may be local to one process.
        # Activate the communicator before any rank can refuse admission.
        policy = _resolve_strong_strong_policy(task,beam1,beam2)
        return _with_execution_policy(policy) do
            _admit_strong_strong_window!(task,beam1,beam2,sources,turns,start_turn,policy)
        end
    end
    return _admit_strong_strong_window!(task,beam1,beam2,sources,turns,start_turn,nothing)
end

function _admit_strong_strong_window!(task,beam1,beam2,sources,turns,start_turn,active)
    guarded = false
    admission = nothing
    divided = active !== nothing && _mp_nranks() > 1
    try
        window = try
            active === nothing || _refuse_strong_strong_pair(beam1,beam2,sources)
            _begin_tracking_task_mutation!(task,
                "a StrongStrongTask cannot execute concurrently or recursively; use independent tasks for parallel runs")
            guarded = true
            admission = _admit_storage!((beam1.rep,beam2.rep))
            _strong_strong_inputs(task,beam1,beam2,turns,start_turn)
        catch err
            if divided
                _mp_global_count(1)
                throw(ArgumentError("a rank refused the strong-strong window: $(sprint(showerror,err))"))
            end
            rethrow()
        end
        divided && _mp_global_count(0) != 0 &&
            throw(ArgumentError("a rank refused the strong-strong window"))
        return Base.ScopedValues.with(_EXECUTING_BEAMS => (beam1, beam2)) do
            active === nothing || return _run_strong_strong_window!(task,beam1,beam2,active,window...)
            policy = _resolve_strong_strong_policy(task,beam1,beam2)
            _with_execution_policy(policy) do
                _run_strong_strong_window!(task,beam1,beam2,policy,window...)
            end
        end
    finally
        if guarded
            _discard_turn_streams!(task.turn_streams)
            _release_storage!(admission)
            _end_tracking_task_mutation!(task)
        end
    end
end

function _strong_strong_inputs(task,beam1,beam2,turns,start_turn)
    window = _task_execution_window(task.next_turn[],turns,start_turn)
    nturns, first_turn, _ = window
    for (i, beam) in enumerate((beam1,beam2))
        ref = task.reference_programs[i]
        if ref !== nothing
            beam.reference === nothing && throw(ArgumentError(
                "reference_programs[$i] needs a beam with a numeric reference"))
            try
                program = _checked_reference_program(ref)
                _check_program_entrance(ref,program,beam,task.machine,task.source_lattices[i],first_turn)
            catch err
                err isa ArgumentError || rethrow()
                throw(ArgumentError("reference_programs[$i]: $(err.msg)"))
            end
        elseif (nturns > 1 || first_turn != 0) && _has_accelerating_cavity(_strong_strong_line(task,i))
            throw(ArgumentError(
                "line $(i) of this StrongStrongTask contains an accelerating cavity and the requested " *
                "window (turns = $(nturns), starting at turn $(first_turn)) re-traverses it: the second pass " *
                "would track that beam against a stale reference energy, silently. An accelerating line is " *
                "SINGLE-PASS without reference_programs[$i]. Execute exactly one turn from turn 0 or supply a program."))
        end
    end
    return window
end

function _run_strong_strong_window!(task,beam1,beam2,policy,nturns,first_turn,next_turn)
    # A new run: the luminosity-schedule memo's key changes, so no verdict a
    # previous run (this task's or another's sharing the schedule object)
    # memoised at the same turn is handed to this one (F-6; the memo's comment).
    _LUM_SCHEDULE_EPOCH[] += 1
    task.completed_window[] = nothing
    empty!(task.turn_times)
    empty!(task.pic_phase_times)
    result = try
        _with_beam_shards(beam1.rep, beam2.rep) do
            _execute_strong_strong_task!(task,beam1,beam2,nturns,first_turn,policy)
        end
    catch err
        # A collision's non-finite refusal, when an aperture in a line of this
        # task made the corpses it refuses, is re-thrown naming the aperture,
        # the beam and the remedy (`_aperture_attributed_refusal`, 2026-10-19
        # fix batch, unit R); every other error propagates unchanged.
        attributed = _aperture_attributed_refusal(task, err)
        attributed === nothing && rethrow()
        throw(attributed)
    end
    # Resolve both targets before publishing either position. Species
    # and numeric inputs were checked at admission, before tracking.
    exits = (_strong_strong_exit_reference(task,beam1,1,next_turn),
             _strong_strong_exit_reference(task,beam2,2,next_turn))
    for (i,beam) in enumerate((beam1,beam2))
        target = exits[i]
        target === nothing || target === beam.reference || _transition_reference!(beam,target)
    end
    _commit_turn_streams!(task.turn_streams,nturns)
    task.next_turn[] = next_turn
    _record_window!(task, _ACTIVE_RESOLVED_POLICY[], first_turn, nturns)
    return result
end

"""
    _ensure_loss_record!(task::StrongStrongTask, which, rep) -> LossRecord or nothing

Beam `which`'s loss record, allocated on first use for `rep` or reused: the
shared allocation of src/tasks/Tasks.jl with this task's per-beam refs and
that beam's line. One record per beam, because a particle is lost once and
the two beams are two populations. `rep === nothing` (a report, a bare
compile) returns what the task holds.
"""
_ensure_loss_record!(task::StrongStrongTask, which::Integer, rep) =
    _ensure_loss_record!(task.loss_records[which], task.loss_owners[which],
                         which == 1 ? task.line1 : task.line2, rep, task.artifact !== nothing)

"""
    loss_record(task::StrongStrongTask, which) -> LossRecord or nothing

Beam `which`'s (1 or 2) loss record, or `nothing` when that beam's line has
no aperture or the task has not run yet: the strong-strong form of the
TrackingTask accessor, one record per beam (2026-10-19 fix batch, unit R).
The unindexed form refuses -- a strong-strong task holds two records, and an
accessor guessing which was wanted would guess silently.
"""
function loss_record(task::StrongStrongTask, which::Integer)
    which in (1, 2) || throw(ArgumentError(
        "a StrongStrongTask has beams 1 and 2; got which = $(which)"))
    return task.loss_records[which][]
end
loss_record(task::StrongStrongTask) = throw(ArgumentError(
    "a StrongStrongTask holds one loss record per beam; pass which beam: " *
    "loss_record(task, 1) or loss_record(task, 2)"))

"""
    loss_summary(rep_or_beam, task::StrongStrongTask[, which]) -> NamedTuple

The loss reconciliation of one beam of a strong-strong task
(`loss_summary(rep, record)`, src/elements/aperture.jl) against that beam's
record. Without `which` the beam is identified by its STORAGE -- the task
remembers which representation each line last ran (`_ensure_loss_record!`)
-- and a representation that is neither beam is refused by name rather than
reconciled against a guessed record. `loss_summary(rep, task)` was a
`MethodError` before the 2026-10-19 fix batch (unit R): the generic method
took the task for a record and asked it for `loss_counts`.
"""
function loss_summary(rep::Phase6DRep, task::StrongStrongTask, which::Integer)
    which in (1, 2) || throw(ArgumentError(
        "a StrongStrongTask has beams 1 and 2; got which = $(which)"))
    return loss_summary(rep, task.loss_records[which][])
end
loss_summary(beam, task::StrongStrongTask, which::Integer) = loss_summary(beam.rep, task, which)
function loss_summary(rep::Phase6DRep, task::StrongStrongTask)
    storage = first(coordinate_arrays(rep))
    matches = [which for which in 1:2 if task.loss_owners[which][].value === storage]
    length(matches) == 1 || throw(ArgumentError(isempty(matches) ?
        "this representation is not one of the two beams this StrongStrongTask " *
        "last ran (or the task has not run yet); pass the beam explicitly: " *
        "loss_summary(rep, task, 1) or loss_summary(rep, task, 2)" :
        "this representation ran as both beams of this StrongStrongTask; pass the " *
        "beam explicitly: loss_summary(rep, task, 1) or loss_summary(rep, task, 2)"))
    return loss_summary(rep, task, only(matches))
end
loss_summary(beam::Beam, task::StrongStrongTask) = loss_summary(beam.rep, task)

"""
    _aperture_attributed_refusal(task::StrongStrongTask, err) -> ArgumentError or nothing

The collision's non-finite refusal (`_nonfinite_coordinate_error`) names the
beam whose particles are non-finite and not what made them so. When an
aperture in a line of this task killed particles and `allow_lost_particles`
is off -- the one way an aperture's corpses reach a collision -- the refusal
is rebuilt to name the aperture, the beam, the count and the remedy in front
of the collision's own message (2026-10-19 fix batch, unit R: the audit's
probe read "non-finite particle coordinate(s) ... in the beam particles" for
two particles COLL_A had killed). Anything else returns `nothing` and
propagates unchanged: the refusal with no aperture kill behind it, its "all
coordinates finite" variant, every other error. Failure path only: the
counts come off the device here, never per turn.
"""
function _aperture_attributed_refusal(task::StrongStrongTask, err)
    (err isa ArgumentError && occursin("non-finite particle coordinate(s)", err.msg) &&
     !allow_lost_particles()) || return nothing
    killed = String[]
    for which in 1:2
        record = task.loss_records[which][]
        record === nothing && continue
        for (name, count) in zip(aperture_names(record), loss_counts(record))
            count > 0 && push!(killed, "beam $(which): $(name) killed $(count)")
        end
    end
    isempty(killed) && return nothing
    return ArgumentError(
        "an aperture in this StrongStrongTask killed particles before a collision " *
        "refused them (" * join(killed, "; ") * "). A killed particle is NaN in every " *
        "coordinate, and without allow_lost_particles the collision treats a non-finite " *
        "coordinate as a defect. Run inside `allow_lost_particles() do ... end` to track " *
        "with losses: the dead are excluded from every reduction, counted per aperture by " *
        "loss_record(task, beam) and reconciled by loss_summary(beam, task); with an " *
        "artifact they land in its /losses/beam_<i> group. The collision's own refusal: " *
        err.msg)
end

"""
    _report_strong_strong_losses!(task::StrongStrongTask, beams; crashed) -> nothing

The strong-strong end-of-run loss accounting, per beam: the TrackingTask's
rule applied twice, under the task's `loss_report` (plan step 4, owner
decision 18). On the SUCCESS path EVERY beam is reconciled when
`loss_report` is on -- aperture or not, because a line with nothing
collimating is exactly where a particle can go non-finite with nothing to
blame (the TrackingTask's reason) -- folded across the ranks
(`_global_loss_summary`) and reported (`_report_losses` labels the beam;
silent when nothing was lost, stdout without an artifact, quiet with one, the
`unattributed` warning either way); a line with an aperture also writes its
record, with that summary, folded into the artifact's `/losses/beam_<i>`.
`loss_report = false` skips the reduction and the report; the rows of a line
with an aperture are still written, without the summary attributes. On the
CRASH path (`crashed = true`, from the turn loop's `finally`, while an
exception is in flight and the artifact is still open) each rank writes, for
a line with an aperture, what IT saw, unfolded and with NO collective -- no
gather, no all-sum: the ranks may not agree on having thrown, which is why
the TrackingTask runs its crash flush outside the scope -- and prints
nothing, the refusal that stopped the run carrying the attribution
(`_aperture_attributed_refusal`). Until `loss_report` (2026-12-06) a line with
no aperture was not reconciled at all (unit R, 2026-10-19).
"""
function _report_strong_strong_losses!(task::StrongStrongTask, beams::Tuple; crashed::Bool)
    art = task.artifact
    for which in 1:2
        record = task.loss_records[which][]
        beam = beams[which]
        line = which == 1 ? task.line1 : task.line2
        offset = first(_mp_current_shard(beam.rep))
        if crashed
            record === nothing && continue
            partial = !task.loss_report ? nothing : try
                loss_summary(beam.rep, record)
            catch
                nothing
            end
            art === nothing || _ra_write_losses!(art, record, _aperture_s_positions(line), partial,
                                                 offset; folded=false, beam=which, gather=false)
        else
            summary = task.loss_report ? _global_loss_summary(loss_summary(beam.rep, record)) : nothing
            # Only rank zero prints. A refused report or position walk
            # cannot leave a peer entering the next gather.
            positions = _agree_local("a rank refused beam $which loss reporting") do
                _report_losses(task,beam.rep,summary,art !== nothing;beam=which)
                art === nothing || record === nothing ? nothing : _aperture_s_positions(line)
            end
            positions === nothing && continue
            _agree_local("a rank failed writing beam $which losses") do
                _ra_write_losses!(art,record,positions,summary,offset;folded=true,beam=which)
            end
        end
    end
    return nothing
end

"""
    _solver_divides(solver) -> Bool

Whether this solver's collide has been divided across MPI ranks.

DENY BY DEFAULT: the fallback is `false`, so a solver added after the
multi-process campaign refuses under a multi-process policy until someone
divides it and says so here. That is the direction that fails loudly; the
other direction would let each rank collide its own shard alone and report the
answer as the whole beam's, silently. The suite asserts both halves -- that
every solver in the roster answers `true`, and that the fallback is `false`.
"""
_solver_divides(::AbstractPoissonSolver) = false
_solver_divides(::GaussianPoissonSolver) = true          # step 4a
_solver_divides(::PICPoissonSolver) = true               # steps 4c, 4d, 4e
# `GaussianPICPoissonSolver` (4f) and `SpectralPoissonSolver` (4g) declare
# theirs beside their own definitions; those types do not exist yet here.

"""
Refuse, at more than one rank, a solver whose collide has not been divided.

Every solver in the roster divides: the soft-Gaussian (step 4a), PIC (4c, and
the slice-aligned collide of 4d/4e), Gaussian-PIC (4f) and spectral (4g -- the
slice-aligned 6D map, and the order-free transverse map on the home layout).
The check stays as the tripwire `_solver_divides` describes. Called at the
task's preflight AND at the CPU collide entry of the solvers that route through
one, so a bare `collide!` refuses too.
"""
function _reject_undivided_solver(solver::AbstractPoissonSolver)
    nranks = _mp_nranks()
    nranks > 1 || return nothing
    _solver_divides(solver) && return nothing
    throw(ArgumentError(
        "$(nameof(typeof(solver))) does not divide across the $(nranks) MPI " *
        "ranks in force: the multi-process campaign divided every solver in " *
        "the roster (soft-Gaussian 4a, PIC 4c/4d/4e, Gaussian-PIC 4f, spectral " *
        "4g), and a solver added since divides only once someone divides it and " *
        "declares it in `_solver_divides`. Until then each rank would collide " *
        "its own shard alone and report the result as the whole beam's. Divide " *
        "it, run one rank, or use CPUThreadsExecutionPolicy."))
end

"""
Refuse, at more than one rank, the parts of a strong-strong task that are
still not divided: line ACTIONS in either line, which Octopus cannot reason
about (a callback the user wrote, handed the rep this rank holds), and line
observers on a `PredicateSchedule`, whose predicate is user code and whose
answer gates a collective every rank must issue. Both are in the loop below;
the docstring named only the actions until the 2026-09-06 neighbour audit.

Line observers are otherwise Octopus's own and divide (steps 3b and 3c);
apertures divide (3c); every solver in the roster divides (4a, 4c-4e, 4f,
4g-4h); the turn loop, the luminosity channel and the artifact divide here
(4b).
"""
function _reject_unsharded_strong_strong_features(blocks1, blocks2)
    _mp_nranks() > 1 || return nothing
    for (which, blocks) in ((1, blocks1), (2, blocks2)), block in blocks
        what = _has_line_actions(block.entries) ? "a line action" :
               _has_predicate_scheduled_line_observers(block.entries) ?
                   "a line observer on a PredicateSchedule" : nothing
        what === nothing && continue
        throw(ArgumentError(
            "line$(which) of this StrongStrongTask carries $(what), which a run " *
            "divided across the $(_mp_nranks()) ranks in force refuses by " *
            "design: it is user code handed one rank's shard -- an action " *
            "would report its answer as the whole beam's, and a schedule " *
            "predicate gates a collective every rank must issue. Run one " *
            "rank, use CPUThreadsExecutionPolicy, or drop it."))
    end
    return nothing
end

"""
    _check_strong_strong_turn_window(plan, beam, first_turn, turns)

Check a line's turn sources before either beam moves. Report the beam
even when the two lines have identical placement names.
"""
function _check_strong_strong_turn_window(plan, beam::Int, first_turn::Int64, turns::Int)
    try
        _turn_window!(plan, first_turn, turns)
    catch err
        err isa ArgumentError || rethrow()
        throw(ArgumentError("in beam $(beam)'s line: " * err.msg))
    end
    return nothing
end

"""
    _check_strong_strong_beam_eltype(elems::Tuple, beam::Int, rep)

The `_check_beam_eltype` walk (src/tasks/Tasks.jl) over one beam's physics
line against THAT beam's element type, its refusal re-thrown with the beam in
front exactly as `_check_strong_strong_turn_window` does: the same kind may
sit in both lines and the two beams may differ in type, so the message says
which line to fix. The strong-strong twin of the `_runtime_entries` check
(fix D, 2026-10-16); runs before any turn, after the window checks.
"""
function _check_strong_strong_beam_eltype(elems::Tuple, beam::Int, rep)
    try
        B = eltype(first(coordinate_arrays(rep)))
        _check_beam_eltype(elems, B)
        # The draw preflight (plan step 9 part (c), the owner's answer 4;
        # `_refuse_undrawable_counter_draws`): before any turn of either beam.
        _refuse_undrawable_counter_draws(elems, B, "the StrongStrongTask")
    catch err
        err isa ArgumentError || rethrow()
        throw(ArgumentError("in beam $(beam)'s line: " * err.msg))
    end
    return nothing
end

function _execute_strong_strong_task!(
        task, beam1, beam2, turns::Int, first_turn::Int64, policy)
    _warn_inactive_diagnostics(task.diagnostics, backend_type(policy))
    _record_execution!(:strong_strong_diagnostics, backend_type(policy), (
        record_turn_times=task.diagnostics.record_turn_times,
        memory_log_every=task.diagnostics.memory_log_every,
        pic_timing=task.diagnostics.pic_timing,
        pic_timing_detail=task.diagnostics.pic_timing_detail,
        cache_stats=task.diagnostics.cache_stats,
        nvtx=task.diagnostics.nvtx,
    ))
    # The `:strong_strong_output` receipt is recorded below, AFTER the artifact
    # is prepared, the observers are prepared and the window is committed
    # (2026-10-16 fix batch, S4-2; fix batch 3, U6-5): recorded here it carried the
    # artifact's `append` and `record_turn_values` as REQUESTED, before
    # the prepare decided whether the file was continued or created fresh and
    # whether the line had anything to record (Measured Lesson 11). Those two
    # are the artifact's options and travel in the `:run_artifact_output`
    # receipt the prepare records with what it resolved.
    # Compiled and BOUND for these beams: each line's apertures onto that
    # beam's loss record, its cavities onto its own survey, its reference
    # chain validated (`_split_strong_strong_line`; unit R, 2026-10-19).
    # Each line compiles with its own beam's reference in scope (API migration
    # stage 6, ruling 42): a physical-input cavity in line 1 is beam 1's.
    blocks1,blocks2,solvers = _agree_line_compile() do
        first_line = Base.ScopedValues.with(_REFERENCE_CONTEXT => beam1.reference) do
            _strong_strong_runtime_blocks(task, 1, beam1.rep)
        end
        second_line = Base.ScopedValues.with(_REFERENCE_CONTEXT => beam2.reference) do
            _strong_strong_runtime_blocks(task, 2, beam2.rep)
        end
        _validate_strong_strong_blocks(first_line, second_line)
        _refuse_shared_line_observers(first_line, second_line)
        _reject_unsharded_strong_strong_features(first_line, second_line)
        # A beam whose element type differs from any element's in its line (one
        # precision rule for every kind, owner decision 2026-10-16) is refused
        # HERE by name, per line, as the TrackingTask twin refuses in
        # `_runtime_entries` (fix D put three kinds behind it, fix H every kind).
        _check_strong_strong_beam_eltype(_strong_strong_physics_line(first_line), 1, beam1.rep)
        _check_strong_strong_beam_eltype(_strong_strong_physics_line(second_line), 2, beam2.rep)
        checked = _preflight_solver_configurations!(task, first_line, second_line, policy, beam1, beam2)
        _preflight_solver_kbb(task, checked, beam1, beam2)
        (first_line,second_line,checked)
    end
    plans = (blocks1.turn_plan, blocks2.turn_plan)
    draws = _start_turn_plans!(task,plans,policy,first_turn,turns,
                                (blocks1.physics,blocks2.physics),(beam1.rep,beam2.rep))
    layout = task.artifact === nothing ? nothing : _turn_layout(plans)
    kicks = _collision_handles(task,blocks1,blocks2,beam1,beam2,solvers)
    # Every task commits its cursor and generators after the final write.
    share = task.artifact !== nothing && _mp_nranks() > 1
    # Both lines must admit the first turn before a replay can replace
    # existing rows. A failed second beam restores the first one's handles.
    first_steps = if task.artifact !== nothing && turns > 0
        try
            first_ctx = with_turn(TrackingContext(),first_turn)
            _strong_strong_preflight_turn!(beam1.rep,blocks1,task.plan_cache1,
                beam2.rep,blocks2,task.plan_cache2,policy,first_ctx,first_ctx)
            _refresh_collision_turn!(task,blocks1,blocks2,beam1,beam2,kicks,first_turn)
        catch
            foreach(_restore_plan!,plans)
            rethrow()
        end
    else
        (nothing,nothing)
    end
    # Validate every output preparer BEFORE any of them commits, then commit.
    #
    # Ordering alone cannot fix this and the history shows why: the 2026-08-05
    # audit (U4-4) moved the luminosity prepare ahead of `prepare_observers!`
    # so a `.lum` refusal could not leave a truncated moment table — which
    # merely reversed the window, so an observer refusal destroyed the `.lum`
    # instead. Measured at 3 rows -> 0 in replace mode and 5 -> 2 in append,
    # by an `execute!` that then tracked nothing (2026-08-05_b audit, F2).
    #
    # So (as long as the text planner lived): it did all of its reading,
    # header matching and corruption refusal without writing;
    # `prepare_observers!` then did its own validation-and-commit; only then
    # was the luminosity file written. A refusal on either side left BOTH
    # outputs as they were -- and the artifact keeps that shape, now by one
    # mechanism (2026-10-19 fix batch, F-56/F-58): its prepare validates
    # (every refusal of `_RA_PREPARE_CHECKS`) without truncating anything,
    # every probe bind validates without touching its group, and
    # `commit_run_artifact!` below applies the replay rule to all of them once
    # the last bind is in. Before it the prepare truncated the luminosity
    # channels and each bind its own group, so a refusal here left the
    # earlier groups cut back.
    #
    # The artifact opens FIRST: named probes in either line bind to it
    # during their prepare through the active-artifact scope. Typed: `blocks1`
    # holds `Any`, so a line with no collision marker (a valid task, the two
    # beams tracked with no collision) gave an empty `Vector{Any}` the prepare
    # has no method for (plan step 9 (c), the owner's answer 5).
    labels = task.artifact === nothing ? nothing :
             String[String(b.collision.label) for b in blocks1 if b.collision !== nothing]
    if task.artifact !== nothing
        # The apertures each beam records losses for (its record's names; none
        # when that line has no aperture): a continued file's /losses/beam_<i>
        # must name exactly these (`_ra_check_loss_apertures`; units R and S of
        # the 2026-10-19 fix batch, joined at integration).
        beam_apertures = ntuple(2) do which
            record = task.loss_records[which][]
            record === nothing ? String[] : aperture_names(record)
        end
        # The window's `/beam_recipes` entries, one per beam (plan step 9 part (c)), rendered before the prepare
        # on every rank so a recipe the codec refuses is refused alike before the artifact opens.
        recipe_entries = _agree_local("a rank refused the beam recipes") do
            _ra_window_beam_recipes((beam1, beam2))
        end
        prepare_run_artifact!(task.artifact, labels, Int(first_turn), Int(turns);
                              turn_values=_turn_header(layout),
                              aperture_names=(beam_1=beam_apertures[1], beam_2=beam_apertures[2]),
                              task_kind=string(nameof(typeof(task))),
                              machine=task.machine, machine_cache=task.machine_snapshot_cache,
                              channel_attrs=_strong_strong_channel_attrs(task, labels))
    end
    # Absolute window, matching Tasks.jl: `should_run` sees `first_turn + offset`.
    # A refusal here (a duplicate probe name, a continued group's column
    # mismatch) must not leave the artifact open: the task would then refuse
    # its next execute! as "already open" and the path would refuse a fresh
    # task's truncation while this process holds the handle (2026-10-16
    # neighbour audit, lead U5-2; the TrackingTask twin closes through its
    # `finally`). Close it and rethrow, as the turn loop's crash path does.
    # The window's writes after the prepare sit inside it too (review lead R1-1 of plan step 9 (c): they sat
    # between the prepare and this `try`, so a refusal there left the artifact open and its lock held, and the
    # next execute! on it was refused "already open").
    try
        if task.artifact !== nothing
            # The window's `/beam_references` rows, one per beam (API migration stage 6, ruling 41).
            _ra_write_beam_references!(task.artifact,
                [_beam_reference_row((beam1, beam2)[which], which, _strong_strong_reference_source(task, which),
                                     _saved_design_reference(task.machine, task.source_lattices[which]),
                                     _program_profile(task.reference_programs[which], (blocks1, blocks2)[which].turn_plan))
                 for which in 1:2])
            _ra_write_window_beam_recipes!(task.artifact, recipe_entries, first_turn)
            # A fresh mesh-cell record per collision for this window (`/pic_mesh_cells`, plan step 7).
            _open_strong_strong_mesh_cells!(task, labels)
        end
        Base.ScopedValues.with(_ACTIVE_RUN_ARTIFACT => task.artifact,
                               _ACTIVE_PROBE_S_MAP =>
                                   (task.artifact === nothing ? nothing :
                                    _line_probe_placements(task.line1, task.line2))) do
            prepare_observers!(_line_observers(blocks1), _strong_strong_physics_line(blocks1);
                               turns=Int(turns), first_turn=Int(first_turn))
            prepare_observers!(_line_observers(blocks2), _strong_strong_physics_line(blocks2);
                               turns=Int(turns), first_turn=Int(first_turn))
        end
        # The unfireable-schedule warning, derived from the one hook table as
        # the TrackingTask's is (`_run_scheduled_hooks` over `_HOOK_KINDS`,
        # fix batch 3, unit F): once per line, over that line's in-line hook
        # entries, which the blocks resolved at compile. The strong-strong task
        # has no task-level hooks, so the task tuples are empty. Until
        # 2026-10-21 nothing asked here, and a line observer scheduled outside
        # the window observed nothing and said nothing (unit E's report,
        # integrator item 2).
        for blocks in (blocks1, blocks2)
            hook_entries = Tuple(reduce(vcat, (b isa StrongStrongBlock ? b.hooks : Any[] for b in blocks);
                                        init=Any[]))
            _warn_unfireable_schedules(_run_scheduled_hooks((observers=(), actions=()), hook_entries),
                                       Int(turns), Int(first_turn))
        end
        # Every bind validated: the artifact commits the window, the replay
        # rule applied to every channel and bound probe at once (F-56/F-58).
        # Inside the same try, so a commit that fails closes the artifact too.
        task.artifact === nothing || commit_run_artifact!(task.artifact)
        if task.artifact !== nothing || _ACTIVE_EXECUTION_AUDIT[] !== nothing
            fields = NamedTuple[]
            for (beam, blocks) in enumerate((blocks1, blocks2))
                ops = _strong_beams_of(_strong_strong_physics_line(blocks))
                append!(fields, _line_field_rows(ops, nothing, beam))
            end
            _record_line_fields!(fields, policy)
            for (block, solver) in zip(blocks1, solvers)
                solver isa Union{GaussianPoissonSolver,GaussianPICPoissonSolver} || continue
                for beam in 1:2
                    push!(fields, (; beam, label=String(block.collision.label), source=String(nameof(typeof(solver))),
                                   requested=String(solver.field_evaluator), actual=String(_field_name(_solver_field_tag(solver)))))
                end
            end
            _ra_write_gaussian_fields!(task.artifact, fields)
        end
    catch err
        share && _mp_global_count(1)
        task.artifact === nothing || finalize_run_artifact!(task.artifact)
        rethrow()
    end
    if share && _mp_global_count(0) != 0
        finalize_run_artifact!(task.artifact)
        throw(ArgumentError("another rank refused output preparation. Its own error names the reason."))
    end
    # The task's output receipt, the consumer `strong_strong_task_option_schema().artifact`
    # names: the path and the collision labels the artifact's luminosity
    # channels opened with. AFTER the artifact's prepare, the observers'
    # prepare and the commit -- the last refusals that can stop the run -- so
    # a refused run leaves no output receipt claiming it ran. It moved past
    # the artifact's prepare in the 2026-10-16 fix batch (S4-2) and past the
    # observers' prepare in the 2026-10-18 audit's fix batch 3 (U6-5: a
    # duplicate probe name refused the run with `channels = ["ip"]` already
    # in the audit; the TrackingTask twin's `:tracking_output` moved the same
    # way, unit F).
    _record_execution!(:strong_strong_output, backend_type(policy),
                       _ra_task_output_receipt(task.artifact, labels; loss_report=task.loss_report))
    # What each line's compile bound -- the aperture count and whether this
    # beam's loss record (and its per-particle rows) is attached, the surveyed
    # cavities and the circumference `ds_turn` wraps -- one receipt per beam,
    # with the other per-run receipts after the last refusal (U3-6).
    for (which, blocks) in ((1, blocks1), (2, blocks2))
        _record_execution!(:strong_strong_line_binding, backend_type(policy),
                           (; beam=which, blocks.binding...))
    end
    line_observers_finalized = false
    losses_written = false
    try
        ctx = TrackingContext()
        Base.ScopedValues.with(_ACTIVE_STRONG_STRONG_DIAGNOSTICS => task.diagnostics,
                               _ACTIVE_PIC_PHASE_TIMING_SINK => task.pic_phase_times,
                               _SPECTRAL_DRAWS => draws) do
            try
                _execute_strong_strong_turns!(
                    task, beam1, beam2, blocks1, blocks2, solvers, policy, ctx,
                    turns, first_turn, task.artifact, layout, kicks, first_steps)
            finally
                foreach(_restore_plan!,task.turn_streams.plans)
            end
        end
        # Success path: line observers flush their buffered tails INTO the
        # artifact first -- a probe view's tail lives in memory until its
        # finalize -- and only then does the artifact close. Closing first
        # sent the moment tails into a closed file (caught by the example
        # scripts, 2026-08-18; pinned in the run-artifact testset). A
        # finalize failure here IS the failure (an output that cannot be
        # written must raise), matching the task-observer rule.
        _agree_local("a rank refused the strong-strong observer flush") do
            _finalize_strong_strong_line_observers!(blocks1)
            _finalize_strong_strong_line_observers!(blocks2)
        end
        line_observers_finalized = true
        # The loss accounting of each beam (`loss_report`; an aperture-free
        # line's beam included since plan step 4), INSIDE the scope (its fold
        # is a collective) and before the artifact closes: reported, and
        # written folded into /losses/beam_<i> for a line that keeps a loss
        # record. A
        # failure here is the failure, the task-observer rule.
        _report_strong_strong_losses!(task, (beam1, beam2); crashed=false)
        losses_written = true
        # Reduce every mesh before the reference writer can fail.
        # Nothing below the final gather may advance a peer on its own.
        try
            _record_strong_strong_mesh_cells!(task, labels)
            _record_strong_strong_reference_outcome!(task, (beam1,beam2), policy, first_turn+turns)
            task.artifact === nothing || finalize_run_artifact!(task.artifact)
        catch err
            share && _ra_share_prepare_outcome(err)
            rethrow()
        end
        share && _ra_share_prepare_outcome(nothing)
    finally
        # Failure path, same order best-effort: flush what the observers
        # hold while the artifact is still open, then close it -- and
        # neither step may replace the error that stopped the run.
        if !line_observers_finalized
            try
                _finalize_strong_strong_line_observers!(blocks1)
                _finalize_strong_strong_line_observers!(blocks2)
            catch observer_error
                @warn "line-observer finalize failed while another error " *
                      "was already propagating; the error that stopped " *
                      "the run is the one below" observer_error
            end
        end
        if task.artifact !== nothing && task.artifact.file !== nothing
            # A crashed run still flushes the loss accounting recorded so far
            # into the still-open artifact (the TrackingTask's rule, audit part
            # 7, T6): what THIS rank saw, unfolded, no collective. Best-effort,
            # never replacing the error that stopped the run; skipped when the
            # success path already wrote the folded groups and only the close
            # failed.
            if !losses_written
                try
                    _report_strong_strong_losses!(task, (beam1, beam2); crashed=true)
                catch loss_error
                    @warn "the crashed run's loss accounting could not be flushed; " *
                          "the error that stopped the run is the one below" loss_error
                end
            end
            try
                finalize_run_artifact!(task.artifact)
            catch finalize_error
                @warn "run-artifact finalize failed while another error was " *
                      "already propagating; the error that stopped the run " *
                      "is the one below" finalize_error
            end
        end
    end
    return beam1, beam2
end

function _preflight_solver_configurations!(task, blocks1, blocks2, policy, beam1, beam2)
    inactive = Set{Symbol}()
    # Resolved per-block solvers, returned for the turn loop: solvers are
    # immutable and the blocks are fixed for the whole execute!, so the
    # identity-vs-configuration comparison in `_collision_solver` cannot
    # change between turns — yet the turn loop used to redo it per collision
    # per TURN, costing 58,704 bytes and 78.3 µs per call for
    # distinct-but-equal solvers, a size-independent ~200 µs/turn
    # (2026-08-05_b audit, U5-8). This walk already visits every collision
    # exactly once, so it is the natural owner of the resolution.
    solvers = Vector{Any}(nothing, length(blocks1))
    for (k, (block1, block2)) in enumerate(zip(blocks1, blocks2))
        block1.collision === nothing && continue
        # In the beams' numeric type (`_resolve_solver_type`, the owner's rule of
        # 2026-12-07): an untyped solver rebuilt in it, once per execute!, and
        # the turn loop collides with the resolved solver.
        solver = _resolved_collision_solver(task, block1.collision, block2.collision, beam1, beam2,
                                            "StrongStrongTask collision $(block1.collision.label)")
        solvers[k] = solver
        _reject_undivided_solver(solver)
        if policy isa ResolvedCUDAExecutionPolicy
            solver isa GaussianPICPoissonSolver && _check_gpic_coupling(solver)
            launch_solver = _pic_launch_solver(solver)
            launch_solver === nothing ||
                _resolve_cuda_pic_configuration(launch_solver, policy)
        else
            # Every solver, not only PIC: a CUDA-only option carries the same
            # obligation wherever it is declared, and the soft-Gaussian
            # `batch_mode` (then consumed only by `collide!(::GaussianPoissonSolver, ..., ::Type{CUDABackend})`) was silently
            # ignored on CPU because this loop skipped non-PIC solvers. Since
            # 2026-09-04 every solver's `batch_mode` is read on CPU, so this
            # warning no longer names it; the PIC `cuda_*` flags and spectral's
            # `field_precision` are what it catches today.
            configured = solver_configuration(solver)
            for (name, meta) in pairs(solver_option_schema(solver))
                CPUThreadsBackend in meta.supported_backends && continue
                isequal(getproperty(configured, name), meta.default) ||
                    push!(inactive, name)
            end
        end
    end
    isempty(inactive) || @warn "non-default CUDA-only solver options are inactive on CPU storage" options=sort!(collect(inactive))
    return solvers
end

"""
    _preflight_solver_kbb(task, solvers, beam1, beam2) -> Nothing

The derived beam-beam strengths of every resolved collision solver, evaluated
BEFORE the first turn: `_strong_strong_kbb1` / `_strong_strong_kbb2` refuse a
beam whose `E0` is not finite and nonzero when the solver gives no `kbb`, and
until the 2026-10-20 fix batch that refusal fired inside the collide, after
the upstream elements of both lines had tracked -- a refusal after a mutation
(2026-10-18 audit, F-54; measured on the public-configuration contract's own
fixture: `beams unchanged after that throw => false`). Both inputs are known
here, so the same `ArgumentError` lands with the beams untouched. Solvers
without `kbb1`/`kbb2` fields (a user-defined solver) are not consulted. The
values are discarded: the collide derives them again, as before.

Since 2026-11-26 (R5 of docs/design/machine_description_followups.md, closing
the audit's C-5) a DERIVED scale -- the solver gives no `kbb` -- is also
checked for the factors that used to zero it silently (`_check_derived_kick`):
a zero `charge`, `mc2` or `r0` of either beam that enters the product is
refused by name with the beam, the factor and the two remedies (a reference on
the beam, or `kbb` on the solver); and the population of the beam whose
`npart` the scale multiplies is examined when it was left at its default, the
macro-particle count: refused by name when that beam was built from a
`ReferenceParticle` (a physical beam whose kick would be the population's
fraction too weak; the owner's rule of 2026-11-26), warned once per task
otherwise (many fixtures are small beams whose macro count is the population).
Nothing changes for an explicit `kbb`, which never derives.
"""
function _preflight_solver_kbb(task::StrongStrongTask, solvers, beam1, beam2)
    for candidate in solvers
        candidate === nothing && continue
        solver = _kick_solver(candidate)
        if hasproperty(solver, :kbb1)
            _strong_strong_kbb1(solver, beam1, beam2)
            solver.kbb1 === nothing && _check_derived_kick(task, solver, :kbb1, beam1, beam2, 1, 2)
        end
        if hasproperty(solver, :kbb2)
            _strong_strong_kbb2(solver, beam1, beam2)
            solver.kbb2 === nothing && _check_derived_kick(task, solver, :kbb2, beam2, beam1, 2, 1)
        end
    end
    return nothing
end

"""
    _check_derived_kick(task, solver, which, kicked, source, ki, si)

The R5 checks of one derived kick scale `which` (`:kbb1` or `:kbb2`): `kicked`
is the beam the scale kicks (its `charge`, `r0`, `mc2` and `E0` enter the
product), `source` the beam whose `charge` and `npart` enter it, `ki` and `si`
their numbers. A zero or non-finite factor is refused by name; a `source` whose
`npart` was defaulted is refused when it was built with `reference =` (spelling
`:reference`) and warned once per task (keyed on the task and the beam) when it
was built from the flat `charge`, `mc2` and `E0` (`:flat`), which also carries
a reference since API migration stage 4: the rule reads the spelling, not
whether a reference is present. The `E0` refusal
stays with `_strong_strong_kbb1`/`_strong_strong_kbb2`, which the caller runs
first.
"""
function _check_derived_kick(task::StrongStrongTask, solver, which::Symbol, kicked::Beam,
                             source::Beam, ki::Int, si::Int)
    sname = nameof(typeof(solver))
    formula = "charge_$(ki) * charge_$(si) * r0_$(ki) * npart_$(si) * mc2_$(ki) / E0_$(ki)"
    for (bi, beam, name) in ((ki, kicked, :mc2), (ki, kicked, :r0), (ki, kicked, :charge),
                             (si, source, :charge))
        v = getproperty(_beam_scalars(beam), name)
        (isfinite(v) && !iszero(v)) || throw(ArgumentError(
            "StrongStrongTask: the kick scale $(which) of the $(sname) solver is derived from " *
            "the beams ($(formula)) when $(which) is not specified, and beam $(bi)'s `$(name)` " *
            "is $(v): the beam-beam force would be zero while the luminosity is still computed " *
            "and written. Give beam $(bi) `reference = ReferenceParticle(...)` (or `charge`, " *
            "`mc2` and `E0`), or set `$(which) = ` on the solver to bypass the derivation."))
    end
    source.npart_given && return nothing
    n = _beam_scalars(source).npart
    if source.reference_spelling === :reference
        throw(ArgumentError(
            "StrongStrongTask: the kick scale $(which) of the $(sname) solver is derived from " *
            "the beams ($(formula)) when $(which) is not specified, and beam $(si) was built " *
            "from a ReferenceParticle without `npart`, so its population defaults to its " *
            "macro-particle count ($(n)) and the force would be that count's fraction of the " *
            "bunch population too weak. Give beam $(si) `npart = <bunch population>`, or set " *
            "`$(which) = ` on the solver to bypass the derivation."))
    end
    @warn "StrongStrongTask: beam $(si)'s `npart` defaults to its macro-particle count ($(n)): " *
          "the derived kick scale $(which) ($(formula)) treats every macro-particle as one " *
          "particle of the bunch. Give `npart = <bunch population>` on the beam if it stands " *
          "for a real bunch, or set `$(which) = ` on the solver." maxlog = 1 _id = Symbol(
          "octopus_npart_default_", si, "_", objectid(task))
    return nothing
end

"""
    _solver_kick_scales(solver, beam1, beam2) -> (kbb1, kbb2)

The kick scales the collide uses, the solver's own when given and the derived
ones otherwise (`_strong_strong_kbb1`/`_strong_strong_kbb2`), for the
`:strong_strong_collision` receipt (R5: a zero or suspiciously small scale is
visible after the fact); `(nothing, nothing)` for a solver without the fields.
"""
function _solver_kick_scales(candidate, beam1, beam2,
                             energy1=_collision_energy(beam1),energy2=_collision_energy(beam2))
    solver = _kick_solver(candidate)
    (hasproperty(solver, :kbb1) && hasproperty(solver, :kbb2)) || return (nothing, nothing)
    return (_strong_strong_kbb1(solver, beam1, beam2, energy1),
            _strong_strong_kbb2(solver, beam1, beam2, energy2))
end

# The hybrid's physical overrides belong to its embedded PIC solver.
_kick_solver(solver) = solver

# The task holds a separate pair per marker, even when markers share
# one immutable solver. The prepared solver uses the ordinary explicit
# input path. In particular PIC still divides by the global slot count.
struct _CollisionKicks{T}
    energy1::Float64
    energy2::Float64
    kbb1::T
    kbb2::T
end
function _with_collision_kicks(solver::S,kicks) where S
    fields = ntuple(Val(fieldcount(S))) do i
        name = fieldname(S,i)
        name === :kbb1 ? kicks.kbb1 : name === :kbb2 ? kicks.kbb2 : getfield(solver,i)
    end
    return S(fields...)
end

"""
    _solver_report_with_derived_kicks(report, solver, beam1, beam2) -> Tuple

A solver's `configuration_report` entries with `kbb1` and `kbb2` resolved to the
scales the collide will use when the solver gives none (R5): `requested =
nothing`, `resolved` the derived value, status `:inherited` (taken from the
beams rather than set on the solver), the reason naming the formula; an
explicit `kbb` keeps its `:resolved` entry. A derivation the beams refuse (a
zero `E0`) leaves `resolved = nothing` with the refusal's message as the
reason, so the report never throws. A solver without the fields passes through.
"""
function _solver_report_with_derived_kicks(report::Tuple, candidate, beam1, beam2, moving=(false,false))
    solver = _kick_solver(candidate)
    (hasproperty(solver, :kbb1) && hasproperty(solver, :kbb2)) ||
        any(e -> e.name === :numeric_type, report) || return report
    out = ConfigurationEntry[]
    for e in report
        if e.name === :numeric_type && e.requested === :derived
            # The untyped solver's type, taken from the beams (the owner's rule of 2026-12-07).
            push!(out, ConfigurationEntry(:numeric_type, :derived, _collide_working_type(beam1, beam2),
                :inherited, "the untyped solver takes the beams' type at compile; kicks, moments and " *
                "the luminosity run in it", e.consumer))
        elseif (e.name === :kbb1 || e.name === :kbb2) && e.requested === nothing
            if moving[e.name === :kbb1 ? 1 : 2]
                push!(out, ConfigurationEntry(e.name, nothing, nothing, :unresolved,
                    "derived at each collision from the local reference. See the :strong_strong_collision receipt.", e.consumer))
                continue
            end
            derive = e.name === :kbb1 ? _strong_strong_kbb1 : _strong_strong_kbb2
            formula = e.name === :kbb1 ? "charge1 * charge2 * r0_1 * npart_2 * mc2_1 / E0_1" :
                                         "charge1 * charge2 * r0_2 * npart_1 * mc2_2 / E0_2"
            value, reason = try
                (derive(solver, beam1, beam2),
                 "derived from the beams as $(formula); give $(e.name) on the solver to bypass")
            catch err
                err isa ArgumentError || rethrow()
                (nothing, "cannot be derived from the beams: " * sprint(showerror, err))
            end
            push!(out, ConfigurationEntry(e.name, nothing, value, :inherited, reason, e.consumer))
        else
            push!(out, e)
        end
    end
    return Tuple(out)
end

function _warn_inactive_diagnostics(diagnostics::StrongStrongDiagnostics, backend)
    inactive = Symbol[]
    for (name, meta) in pairs(diagnostics_option_schema(diagnostics))
        backend in meta.supported_backends && continue
        isequal(getproperty(diagnostics, name), meta.default) || push!(inactive, name)
    end
    isempty(inactive) || @warn "non-default diagnostics are inactive on the selected backend" backend options=inactive
    return nothing
end

function _resolve_strong_strong_policy(task::StrongStrongTask,
                                       beam1::Beam{BTAG1}, beam2::Beam{BTAG2}) where {BTAG1<:AbstractExecutionBackend,BTAG2<:AbstractExecutionBackend}
    BTAG1 === BTAG2 || throw(ArgumentError(
        "strong-strong tracking requires both beams to use the same backend; got $(BTAG1) and $(BTAG2)."
    ))
    policy1 = _resolve_execution_policy(task.policy, beam1.rep)
    policy2 = _resolve_execution_policy(task.policy, beam2.rep)
    # `SegmentCuts`/`SubLines` name one line's placements; a strong-strong task has two (refused by name
    # in this batch, docs/design/gpu_line_segments.md D5 and Q3); the size rules apply at the launch.
    _reject_explicit_segments(policy1, "a `StrongStrongTask`")
    typeof(policy1) === typeof(policy2) || throw(ArgumentError(
        "strong-strong beams resolved to different execution policies"))
    if policy1 isa ResolvedCUDAExecutionPolicy
        policy1.device == policy2.device || throw(ArgumentError(
            "strong-strong CUDA beams must reside on the same device; got $(policy1.device) and $(policy2.device)"))
    end
    return policy1
end

function _runtime_entries_stale(task::StrongStrongTask)
    for i in 1:2
        task.reference_programs[i] === nothing && continue
        c = _strong_strong_cache(task,i)[]
        (c === nothing || (c[2] && c[3] != knob_epoch()) || c[4] != _spec_epoch()) && return true
    end
    return false
end

# A solver can have many configuration fields. Resolve only the two
# typed overrides here, once per marker. Retain the concrete plan and
# reference types at the refresh boundary so dispatch does not copy
# the whole task into a temporary box on every turn.
struct _KickInputs{T}
    kbb1::Union{Nothing,T}
    kbb2::Union{Nothing,T}
end
struct _PairedTurn{P,R,T}
    plans::P
    refs::R
    inputs::Vector{_KickInputs{T}}
    values::Vector{_CollisionKicks{T}}
end
function _collision_handles(task,a,b,beam1,beam2,solvers)
    all(isnothing,task.reference_programs) && isempty(a.stations) && isempty(b.stations) && return nothing
    T = _collide_working_type(beam1,beam2)
    inputs = _KickInputs{T}[]
    for j in 1:length(a)-1
        s = _kick_solver(solvers[j])
        hasproperty(s,:kbb1) && hasproperty(s,:kbb2) || throw(ArgumentError(
            "collision $(a[j].collision.label) needs a solver with kbb1 and kbb2"))
        push!(inputs,_KickInputs{T}(s.kbb1,s.kbb2))
    end
    return _PairedTurn((a.turn_plan,b.turn_plan),task.reference_programs,inputs,
                       Vector{_CollisionKicks{T}}(undef,length(inputs)))
end

function _local_collision_energy(blocks,plan,ref,beam,j,turn)
    if ref !== nothing
        plan.links isa _ProgrammedRing && return plan.links.refs[blocks.stations[j]::Int].E0
        return _reference_at(ref,plan.program,turn).E0
    end
    station = isempty(blocks.stations) ? nothing : blocks.stations[j]
    (station === nothing || beam.reference === nothing) && return _collision_energy(beam)
    op = station isa _TurnCell ? station.value : station
    # A second guard. The compile already refused a derivative here (`_follow_station!`).
    _plain_number(_chain_exit(op), "a collision needs a plain energy at its station")
    return _turn_exit_gamma(op)*beam.reference.mc2
end

function _prepare_collision_kicks!(h,a,b,beam1,beam2,turn)
    for j in eachindex(h.values)
        e1 = _local_collision_energy(a,h.plans[1],h.refs[1],beam1,j,turn)
        e2 = _local_collision_energy(b,h.plans[2],h.refs[2],beam2,j,turn)
        k1,k2 = _solver_kick_scales(h.inputs[j],beam1,beam2,e1,e2)
        isfinite(k1) && isfinite(k2) || throw(ArgumentError("nonfinite collision kick at turn $turn"))
        h.values[j] = _CollisionKicks(e1,e2,k1,k2)
    end
    return nothing
end

# Both lines can hold the same placement names, so say which one refused.
@inline function _refresh_beam_plan!(beam::Int,plan,args...)
    try
        return _refresh_plan!(plan,args...)
    catch err
        err isa ArgumentError || rethrow()
        throw(ArgumentError("in beam $beam's line: $(err.msg)"))
    end
end

function _refresh_collision_turn!(task,a,b,beam1,beam2,h,turn)
    if h === nothing
        _refresh_beam_plan!(1,a.turn_plan,nothing,turn,b.turn_plan)
        _refresh_beam_plan!(2,b.turn_plan,nothing,turn)
        return nothing,nothing
    end
    p,q = h.plans
    refs = h.refs
    # Loading the first row also fills its companion chunk, so a
    # shared generator supplies a single value to both beams.
    s1 = p === nothing ? nothing : _refresh_beam_plan!(1,p,refs[1],turn,q,task,beam1.rep)
    s2 = q === nothing ? nothing : _refresh_beam_plan!(2,q,refs[2],turn,nothing,task,beam2.rep)
    if _mp_nranks() > 1
        signature = try
            _prepare_collision_kicks!(h,a,b,beam1,beam2,turn)
            _turn_digest(h.values,length(h.values))
        catch err
            _turn_vote(false,nothing,turn,UInt64(0),err)
            rethrow()
        end
        _turn_vote(true,nothing,turn,signature,"","collision energies or kick scales differ")
    else
        _prepare_collision_kicks!(h,a,b,beam1,beam2,turn)
    end
    return s1,s2
end

# A serial in-line action can retune a static knob. Rebind both
# owners of a shared draw together. Carry the buffered outputs into
# the replacement tapes, including the original generator histories.
function _rebind_collision_lines!(task,old,beams,turn,remaining)
    plans = map(b -> b.turn_plan,old)
    blocks = ntuple(2) do i
        ref = task.reference_programs[i]
        # Only lines with a program observe a static move inside a window.
        ref === nothing && return old[i]
        prev = plans[i]
        if _turn_program(reference_energy(ref)) !== prev.program
            throw(ArgumentError("reference_programs[$i] changed inside the window before turn $turn"))
        end
        _restore_turn_bindings!(prev)
        fresh = Base.ScopedValues.with(_REFERENCE_CONTEXT => beams[i].reference, _RECOMPILE_ROW => prev.row) do
            _strong_strong_runtime_blocks(task,i,beams[i].rep)
        end
        fresh === old[i] && return fresh
        _check_strong_strong_beam_eltype(fresh.physics,i,beams[i].rep)
        # The replacement can acquire the old buffer and generator
        # handles before its companion is admitted. On any later error
        # the outer cleanup must release the newly cached plan.
        task.turn_streams.plans = Base.setindex(task.turn_streams.plans,fresh.turn_plan,i)
        _check_field_rebind(_strong_beams_of(old[i].physics), _strong_beams_of(fresh.physics), turn)
        _continue_turn_window!(fresh.turn_plan,prev,turn,remaining)
        return fresh
    end
    current = map(b -> b.turn_plan,blocks)
    _same_turn_layout(_turn_layout(plans),_turn_layout(current),turn)
    _check_turn_sources!(task.reported_sharing,current,turn,remaining,
                         map(b -> b.physics,blocks),map(b -> b.rep,beams),task.turn_streams)
    return blocks
end

function _execute_strong_strong_turns!(
        task, beam1, beam2, blocks1, blocks2, solvers, policy, ctx,
        turns::Int, first_turn::Int64, art, layout, kicks, first_steps)
    backend = backend_type(policy)
    streams = _strong_strong_segment_streams(policy)
    memory_log_every = _strong_strong_cuda_memory_log_every(backend)
    # Each beam's line tracks under its OWN global index offset (step 4b):
    # the two beams are sharded separately, so a radiating element or an
    # aperture in line 1 keys on beam 1's global indices and one in line 2 on
    # beam 2's. Read from the shards scoped at the run's entry -- no
    # collective here -- and zero in every single-process run. The collide
    # takes the turn-only context; it reads its offsets from the same scope.
    shard_offset1 = first(_mp_current_shard(beam1.rep))
    shard_offset2 = first(_mp_current_shard(beam2.rep))
    # The OPENING complete-turn boundary (2026-09-07). The schema promises
    # "Synchronize at complete-turn boundaries"; the tail sync below honoured
    # every boundary except the first, so turn 1 -- and only turn 1 -- absorbed
    # whatever was still queued on the device when this loop began: the beam
    # upload, warm-up launches, anything the caller left in flight. CUDA
    # launches are asynchronous (`_cuda_launch_track_policy!`,
    # src/track/phase6d_track.jl:282-297, queues and returns), so `turn_t0` was
    # taken with work already pending and the tail `synchronize()` waited for
    # all of it. Turns 2..N were always correct, because the previous
    # iteration's sync had drained the queue -- which is why the defect is
    # invisible to any reader that averages over a later window, as the
    # 2026-09-06 production benchmark did (turns 100-200).
    if task.diagnostics.record_turn_times
        backend === CUDABackend && CUDA.synchronize()
    end
    retune = !all(isnothing,task.reference_programs) && _mp_nranks() == 1
    recompiles = (0,0)
    for offset in 0:(turns - 1)
        turn = first_turn + offset
        turn_t0 = task.diagnostics.record_turn_times ? time_ns() : UInt64(0)
        ctx = with_turn(ctx, turn)
        ctx1 = with_index_offset(ctx, shard_offset1)
        ctx2 = with_index_offset(ctx, shard_offset2)
        if retune && offset > 0 && _runtime_entries_stale(task)
            a,b = _rebind_collision_lines!(task,(blocks1,blocks2),(beam1,beam2),turn,turns-offset)
            recompiles = (recompiles[1]+(a !== blocks1),recompiles[2]+(b !== blocks2))
            blocks1,blocks2 = a,b
            kicks = _collision_handles(task,a,b,beam1,beam2,solvers)
            layout === nothing || (layout = _turn_layout((a.turn_plan,b.turn_plan)))
            _warn_unrecorded_retune(art,turn)
        end
        # every kernel of both lines' block plans checked before the turn's first launch (R3b-1)
        if offset != 0 || art === nothing
            _strong_strong_preflight_turn!(beam1.rep, blocks1, task.plan_cache1, beam2.rep, blocks2, task.plan_cache2,
                                           policy, ctx1, ctx2)
        end
        # The ledger's live-progress column, set BEFORE any channel push: a
        # capacity-boundary flush fires DURING this turn's collision, and it
        # must persist THIS turn -- assigned at the loop tail it lagged one
        # turn behind the channel cursor (ledger 798 against
        # rows_valid_through_turn 799, owner-observed 2026-08-19; the
        # weak-strong loop always had the assignment first).
        steps = if offset == 0 && art !== nothing
            first_steps
        else
            _refresh_collision_turn!(task,blocks1,blocks2,beam1,beam2,kicks,turn)
        end
        art === nothing || (art.current_turn = Int64(ctx.turn))
        turn_range = _cuda_nvtx_push(backend, "strongstrong turn")
        for j in eachindex(blocks1)
            # Each block read once per turn (a pointer load, see
            # `_split_strong_strong_line`), never re-indexed below.
            block1 = blocks1[j]
            block2 = blocks2[j]
            line_range = _cuda_nvtx_push(backend, "strongstrong line tracking")
            _execute_strong_strong_segment_pair!(
                beam1.rep, block1, task.plan_cache1,
                beam2.rep, block2, task.plan_cache2,
                policy, ctx1, ctx2, streams, j,
            )
            _cuda_nvtx_pop(backend, line_range)
            collision = block1.collision
            if collision !== nothing
                # Resolved once per execute! by the preflight walk (U5-8);
                # solvers are immutable, so the answer cannot change per turn.
                solver = solvers[j]
                collision_range = _cuda_nvtx_push(backend, "strongstrong collision")
                lum = _strong_strong_collide!(
                    task, collision.label, solver, beam1, beam2, policy, ctx,
                    kicks === nothing ? nothing : kicks.values[j],
                )
                _cuda_nvtx_pop(backend, collision_range)
                # The artifact's channel: THIS collision's own turn axis, a
                # row exactly when its own schedule evaluated -- no other
                # collision's schedule is consulted (the design's point; the
                # text row's whole-row drop rule below applies only to the
                # fixed-width mirror).
                evaluated = _strong_strong_luminosity_evaluated(solver, ctx)
                # A non-finite luminosity on a turn it was evaluated (the Float32
                # overflow: scale times overlap beyond floatmax(Float32)) warns
                # once per task and collision, by name, on rank 0; tracking goes
                # on and the row is kept (the owner's rule of 2026-12-07).
                evaluated && !isfinite(lum) &&
                    _warn_nonfinite_luminosity(task, collision.label, solver, lum, ctx.turn)
                if art !== nothing && evaluated
                    push_luminosity!(art, String(collision.label),
                                     ctx.turn, Float64(lum))
                end
            end
        end
        _cuda_nvtx_pop(backend, turn_range)
        # Station maps already changed momentum units. Only a beam
        # following an external program has a remaining boundary step.
        steps[1] === nothing || _ramp_rescale!(beam1.rep,steps[1])
        steps[2] === nothing || _ramp_rescale!(beam2.rep,steps[2])
        art === nothing || _record_turn_values!(art,turn,layout)
        _strong_strong_maybe_log_cuda_memory(backend, ctx.turn, memory_log_every)
        if task.diagnostics.record_turn_times
            backend === CUDABackend && CUDA.synchronize()
            push!(task.turn_times, (time_ns() - turn_t0) * 1.0e-9)
        end
    end
    for (i,blocks) in enumerate((blocks1,blocks2))
        plan = blocks.turn_plan
        receipt = _program_receipt(task.reference_programs[i],plan,task.machine,
                                   task.source_lattices[i],first_turn,turns;paired=true)
        _record_turn_plan!(plan,policy,first_turn,turns;beam=i,program=receipt,recompiles=recompiles[i])
    end
    return nothing
end

"""
    _warn_nonfinite_luminosity(task, label, solver, lum, turn) -> nothing

The owner's rule of 2026-12-07 (iv): a luminosity evaluated on a turn and not
finite warns ONCE per task and collision (`maxlog = 1` under the content-keyed
id `octopus_nonfinite_luminosity_<label>_<task>`), at its first occurrence, by
name, on rank 0 only under `MultiProcessExecutionPolicy` (the luminosity is
every rank's after the reduction, so rank 0 speaks for the run). A host check
after the reduction, in the turn loop (`_execute_strong_strong_task!`): tracking
continues and the run artifact keeps the row. On `Float32` beams the message
names the cause the rule expects, the scale times the overlap beyond
`floatmax(Float32)` (3.4e38), how a route reads it (`Inf` where the overlap is
summed before it is scaled, the CPU routes; `NaN` where each cell is scaled
first, the CUDA PIC routes), and the remedy, `Float64` beams, or a `Float64`
solver where the beams are that already; on `Float64`
beams it says the estimate failed numerically. An unscheduled turn's `NaN`
(the family convention) is not evaluated and never reaches here.
"""
function _warn_nonfinite_luminosity(task, label::Symbol, solver, lum, turn)
    _mp_is_root() || return nothing
    # Once per task and collision whatever logger is installed (a logger's
    # `maxlog` count is its own, so a fresh logger would repeat it): the task's
    # runtime cache remembers the collision it warned for.
    key = (:nonfinite_luminosity_warned, label)
    haskey(task.runtime_cache, key) && return nothing
    task.runtime_cache[key] = true
    T = something(_solver_numeric_type(solver), typeof(lum))
    cause = T === Float32 ?
        "the collision runs in Float32, whose range ends at floatmax(Float32) = " *
        "$(floatmax(Float32)): the luminosity scale times the overlap passed it (a route that sums the " *
        "overlap before scaling it reads Inf, as the CPU routes do; one that scales each overlap cell " *
        "before summing reads NaN where a zero cell meets an Inf scale, as the CUDA PIC routes do). " *
        (typeof(lum) === Float32 ? "Build the beams in Float64" : "Use a Float64 solver") *
        " for a luminosity beyond the Float32 range (a strong-strong collision runs in one " *
        "numeric type, its kicks, moments and luminosity alike)" :
        "the estimate failed numerically in $(T) (an overflow of the scale times the overlap, or a " *
        "non-finite coordinate reaching the overlap)"
    @warn "StrongStrongTask: collision $(label)'s luminosity is non-finite ($(lum)) at turn $(turn) " *
          "($(nameof(typeof(solver))), $(T)): $(cause). Tracking continues and the run artifact keeps " *
          "the row; this prints once per task and collision." collision = label turn = turn luminosity = lum maxlog = 1 _id = Symbol(
          "octopus_nonfinite_luminosity_", label, "_", objectid(task))
    return nothing
end

"""
    _record_solver_configuration!(solver, backend)

Emit one `:solver_runtime` receipt carrying the solver's whole resolved
configuration, for **every** solver rather than only `PICPoissonSolver`.

Two things were wrong with the hand-written NamedTuple this replaces. It named
eleven of `PICPoissonSolver`'s twenty-nine options, so adding an option silently
left it unobservable; and it sat behind `solver isa PICPoissonSolver`, so the
soft-Gaussian, spectral and Gaussian-PIC solvers emitted nothing at all — 59 of
the 88 declared solver options across the four solvers, every one of them
declaring `consumer = :solver_runtime` by default, a consumer that never fired
for them. `validate_configuration_metadata()` did not notice, because it checks
that a consumer is *named*, not that it ever runs.

Deriving the receipt from `solver_option_schema`/`solver_configuration` keeps it
complete by construction. Costs nothing unless an `ExecutionAudit` is active.
"""
function _record_solver_configuration!(solver::AbstractPoissonSolver, backend)
    # The guard has to be HERE, not inside `_record_execution!` (2026-08-05_b
    # audit, U5-7). That function checks the active audit inside its own body,
    # and Julia evaluates the argument eagerly at the call site -- so the
    # docstring's "costs nothing unless an ExecutionAudit is active" was false:
    # `solver_configuration` built a 26-key NamedTuple for a PIC solver on every
    # collision of every turn, audit or no audit, and the result was thrown
    # away. This is called from `_strong_strong_collide!`, i.e. per collision
    # per turn.
    _ACTIVE_EXECUTION_AUDIT[] === nothing && return nothing
    _record_execution!(:solver_runtime, backend, (
        solver=Symbol(nameof(typeof(solver))),
        configuration=solver_configuration(solver),
    ))
    return nothing
end

function _strong_strong_collide!(task::StrongStrongTask, label::Symbol,
                                 solver::AbstractPoissonSolver,
                                 beam1::Beam, beam2::Beam, policy, ctx::TrackingContext, kicks=nothing)
    return Base.ScopedValues.with(_ACTIVE_PIC_TIMING_CONTEXT => (label=label, turn=ctx.turn),
                                  _ACTIVE_PIC_MESH_CELL_SINK => _pic_mesh_cell_sink(task, label)) do
        # The kick scales beside the solver and the turn (R5): the derived
        # values are on record where a zero or a suspiciously small one can be
        # read after the fact.
        # The preflight resolved the solver (`_resolve_solver_type`). One that
        # bypassed it is a defect of the caller, refused rather than run.
        in_beams_type = _require_resolved_solver(solver, beam1, beam2)
        active = kicks === nothing ? solver : _with_collision_kicks(solver,kicks)
        use_copies = !in_beams_type || _order_native_collision(active, beam1, beam2, backend_type(policy))
        if _ACTIVE_EXECUTION_AUDIT[] !== nothing
            kbb1, kbb2 = _solver_kick_scales(active, beam1, beam2)
            in_beams_type || ((kbb1, kbb2) = _solver_numeric_type(solver).((kbb1, kbb2)))
            values = (solver=Symbol(nameof(typeof(solver))), turn=ctx.turn, kbb1=kbb1, kbb2=kbb2,
                      numeric_type=_solver_numeric_type(solver), type_source=_solver_type_source(solver),
                      beam_type=_collide_working_type(beam1, beam2),
                      slice_ordered=use_copies && backend_type(policy) === CUDABackend,
                      field_workspace_type=_solver_field_workspace_type(
                          solver, backend_type(policy), _collision_type(solver, beam1, beam2)))
            _record_execution!(:strong_strong_collision, backend_type(policy), kicks === nothing ? values :
                (;values...,label,E0_1=kicks.energy1,E0_2=kicks.energy2))
        end
        _record_solver_configuration!(solver, backend_type(policy))
        _with_solver_execution_configuration(solver, policy) do
            !use_copies && return _strong_strong_collide_backend!(
                task, label, active, beam1, beam2, backend_type(policy), ctx)
            return _collide_on_copies(task.runtime_cache, active, beam1, beam2) do copy1, copy2
                _strong_strong_collide_backend!(task, label, active, copy1, copy2, backend_type(policy), ctx)
            end
        end
    end
end

function _strong_strong_collide_backend!(task, label, solver, beam1, beam2, backend, ctx)
    return collide!(solver, beam1, beam2, backend, ctx)
end

# One-slot memo for the luminosity schedule's answer.
#
# The schedule is consulted TWICE per collision per turn: once by the
# file-writing gate (`_strong_strong_luminosity_evaluated`, pushed into
# `luminosity_evaluated`) and once by the solver itself, back to back in the
# same loop iteration. For a pure predicate that is merely wasteful; for a
# STATEFUL `PredicateSchedule` the two calls return different answers, and the
# gate writing "evaluated" while the solver declined produces a row of NaN --
# the value this file's own docstring reserves for "evaluated and numerically
# failed". Measured on a schedule alternating true/false: 2 calls for one turn,
# gate = true, solver = false (2026-08-05_b audit, U5-2).
#
# One slot is enough and cannot grow: the two calls are adjacent, and a later
# collision in the same turn simply replaces the entry. Keyed by the SCHEDULE's
# identity rather than the solver's so two collisions sharing one schedule
# object still get one evaluation per (schedule, turn) -- and by the RUN:
# `_LUM_SCHEDULE_EPOCH` counts the strong-strong `execute!` calls of the
# process, so the key is (schedule, run, turn). Keyed by (schedule, turn)
# alone, a second task sharing the schedule OBJECT inherited the first task's
# verdict at the same turn without consulting it (measured: task A turn 0 ->
# one predicate call, task B turn 0 -> none), and a run repositioned with
# `start_turn` onto a memoised turn did the same (2026-10-18 audit, F-6). The
# epoch is bumped at `execute!` entry on every rank alike, so the divided
# broadcast below still runs the same number of times everywhere.
const _LUM_SCHEDULE_MEMO = Ref{Tuple{UInt,UInt64,Int64,Bool}}((UInt(0), UInt64(0), typemin(Int64), false))
const _LUM_SCHEDULE_EPOCH = Ref{UInt64}(0)

_pic_compute_luminosity(::PICPoissonSolver, ::Nothing) = true
_pic_compute_luminosity(solver::PICPoissonSolver, ctx::TrackingContext) =
    _luminosity_schedule_evaluated(solver.luminosity_schedule, ctx)

# The one memoized consult shared by EVERY solver's schedule (the PIC gate's
# body, extracted 2026-08-19 when the soft-Gaussian gained its reporting-only
# schedule): same one-slot memo, same broadcast, per-solver receipt name.
#
# `consumer` exists so the spectral solver keeps its own receipt stream while
# sharing this body. It had a private copy of this whole function until
# 2026-09-07 -- with its own `should_run` call, its own receipt, and NO MEMO --
# so the U5-2 defect the memo was written to fix was live in it: measured on a
# schedule alternating true/false, spectral consulted 8 times over 4 turns and
# the gate disagreed with the solver on every one of them, which is exactly the
# "gate says evaluated, solver declined, artifact gets a NaN row" failure. The
# other three solvers, sharing this body, consulted 4 times and agreed
# (2026-09-06 neighbour audit, found while closing its hand-copy row).
#
# The memo is keyed on the SCHEDULE and the RUN (`_LUM_SCHEDULE_EPOCH`), not on
# the consumer, so two solvers sharing one schedule object in one turn of one
# run get one evaluation and one receipt, named for whichever consulted first.
# That is the memo's contract: two solvers sharing a schedule object in one run
# still owe the same answer, while two RUNS sharing it do not (F-6).
function _luminosity_schedule_evaluated(schedule, ctx::TrackingContext,
                                        consumer::Symbol=:pic_luminosity_schedule)
    if schedule !== nothing
        key = objectid(schedule)
        memo = _LUM_SCHEDULE_MEMO[]
        if memo[1] == key && memo[2] == _LUM_SCHEDULE_EPOCH[] && memo[3] == Int64(ctx.turn)
            return memo[4]
        end
    end
    evaluated = schedule === nothing || should_run(schedule, ctx)
    # Divided: rank 0's verdict on every rank, because a `PredicateSchedule` is
    # user code and its answer gates COLLECTIVES and point-to-point messages
    # downstream -- a rank that decides differently deadlocks its peers. This
    # lived as four copies, one per solver, until 2026-09-07; the fourth was
    # never written, which is how the Gaussian-PIC deadlock got in (the
    # 2026-09-06 audit's F1). One source now, so a solver added later cannot
    # omit it.
    #
    # Inside the memo miss, and only for a real schedule: a `nothing` schedule
    # is `true` on every rank by construction, and every rank reaches this
    # point the same number of times per turn, so the broadcast counts match.
    if schedule !== nothing && _mp_nranks() > 1
        evaluated = _mp_bcast(evaluated)
    end
    schedule === nothing ||
        (_LUM_SCHEDULE_MEMO[] = (objectid(schedule), _LUM_SCHEDULE_EPOCH[], Int64(ctx.turn), evaluated))
    active_policy = _ACTIVE_RESOLVED_POLICY[]
    active_backend = active_policy isa AbstractResolvedExecutionPolicy ?
        backend_type(active_policy) : :unknown
    _record_execution!(consumer, active_backend,
                       (turn=ctx.turn, evaluated=evaluated,
                        schedule=schedule === nothing ? :every_turn : Symbol(nameof(typeof(schedule)))))
    return evaluated
end

_strong_strong_luminosity_evaluated(::AbstractPoissonSolver, ::TrackingContext) = true
_strong_strong_luminosity_evaluated(solver::PICPoissonSolver, ctx::TrackingContext) =
    _pic_compute_luminosity(solver, ctx)
_strong_strong_luminosity_evaluated(solver::GaussianPoissonSolver, ctx::TrackingContext) =
    _luminosity_schedule_evaluated(solver.luminosity_schedule, ctx)

# The soft-Gaussian's scheduled-reporting wrapper (2026-08-19, owner
# direction): kicks and the by-product luminosity computation are untouched
# on every turn -- an unscheduled turn merely RETURNS NaN by the family
# convention and (through the evaluated gate above) leaves no row in the
# artifact's channel. Rides on the 4-arg backend methods, CPU and CUDA alike.
function collide!(solver::GaussianPoissonSolver, beam1::Beam, beam2::Beam, backend,
                  ctx::TrackingContext)
    lum = collide!(solver, beam1, beam2, backend)
    return _strong_strong_luminosity_evaluated(solver, ctx) ? lum : oftype(lum, NaN)
end

_cuda_nvtx_enabled() = _strong_strong_diagnostics().nvtx

function _cuda_nvtx_push(backend, message::AbstractString)
    backend === CUDABackend || return false
    (_HAS_CUDA && _cuda_nvtx_enabled()) || return false
    NVTX.range_push(message=String(message))
    return true
end

function _cuda_nvtx_pop(backend, active::Bool)
    (backend === CUDABackend && active && _HAS_CUDA) || return nothing
    NVTX.range_pop()
    return nothing
end

function _strong_strong_cuda_memory_log_every(backend)
    backend === CUDABackend || return 0
    return _strong_strong_diagnostics().memory_log_every
end

function _strong_strong_maybe_log_cuda_memory(backend, turn::Integer, every::Integer)
    backend === CUDABackend || return nothing
    every > 0 || return nothing
    (turn == 0 || (turn + 1) % every == 0) || return nothing
    _HAS_CUDA || return nothing
    free = CUDA.free_memory()
    total = CUDA.total_memory()
    reserved = CUDA.cached_memory()
    used = CUDA.used_memory()
    println(
        "CUDA memory after turn $(turn): " *
        "free=$(Base.format_bytes(free)), total=$(Base.format_bytes(total)), " *
        "pool_used=$(Base.format_bytes(used)), pool_reserved=$(Base.format_bytes(reserved))"
    )
    return nothing
end

# One context per beam: they differ only in `index_offset`, each beam's own
# shard offset under a divided run (step 4b), and are the same object in a
# single-process run.
# A compiled segment of a strong-strong line: the entries between two
# collisions (or before the first / after the last), the collision that
# closes it (`nothing` for the trailing block) and the hoisted hooks.
struct StrongStrongBlock{E,C}
    entries::E
    collision::C
    # The block's in-line hook entries, resolved once here so the per-turn plan
    # key never walks the heterogeneous entries tuple (U1-3 / U9-3, 2026-10-16).
    hooks::Vector{Any}
end
StrongStrongBlock(entries::Tuple, collision) =
    StrongStrongBlock{typeof(entries),typeof(collision)}(entries, collision,
                                                         _line_hook_entries(entries))

"""
    StrongStrongBlocks <: AbstractVector{Any}

One beam's compiled strong-strong line as `_strong_strong_runtime_blocks`
caches it: the `StrongStrongBlock`s in their `Vector{Any}`, indexed and
iterated through this wrapper exactly as the vector is (the turn loop reads a
block per turn as a pointer load, see `_split_strong_strong_line`), beside the
two tuples the once-per-`execute!` walks derive from them -- the line's
compiled physics elements with the hook entries dropped
(`_strong_strong_physics_line`) and its line observers (`_line_observers`).
Both are built ONCE, when the blocks compile, and go stale exactly when the
blocks do: a recompile (the compile cache's predicate
`_strong_strong_cache_current`: the knob epoch of a knob-dependent line, the
spec epoch of any line) replaces the whole object. Rebuilt per call, the
physics line cost 12,064 B on two 41-element lines of nine types, twelve
calls per `execute!` (2026-10-16 neighbour audit U9-4; fix group F's open
point, fix J). The two tuple fields are abstractly typed on purpose: a read
is a pointer load of the tuple boxed once at the fill, and the turn loop
stays compiled for ONE container type whatever the line's element types, as
it was for the bare vector. `binding` is what the compile bound into this
line (`_bind_line_entries`, src/tasks/Tasks.jl: apertures and their record,
surveyed cavities, the circumference), recorded per beam in the
`:strong_strong_line_binding` receipt and reported by `configuration_report`
(2026-10-19 fix batch, unit R).
"""
struct StrongStrongBlocks <: AbstractVector{Any}
    blocks::Vector{Any}
    physics::Tuple
    observers::Tuple
    binding::NamedTuple
    turn_plan::Union{Nothing,TurnValuePlan}
    # Per marker, the index after the last local gain (programmed
    # ring), or that gain's map or live cell (single pass).
    stations::Vector{Any}
end
Base.size(blocks::StrongStrongBlocks) = size(blocks.blocks)
Base.IndexStyle(::Type{StrongStrongBlocks}) = IndexLinear()
Base.@propagate_inbounds Base.getindex(blocks::StrongStrongBlocks, i::Int) = blocks.blocks[i]
Base.iterate(blocks::StrongStrongBlocks, state...) = iterate(blocks.blocks, state...)

function _execute_strong_strong_segment_pair!(rep1, block1::StrongStrongBlock, plan_cache1,
                                              rep2, block2::StrongStrongBlock, plan_cache2,
                                              policy, ctx1, ctx2, streams, block_index::Integer)
    if policy isa ResolvedCUDAExecutionPolicy && streams !== nothing
        _execute_strong_strong_segment!(rep1, block1, plan_cache1, policy, ctx1, block_index,
                                        streams[1])
        _execute_strong_strong_segment!(rep2, block2, plan_cache2, policy, ctx2, block_index,
                                        streams[2])
        CUDA.synchronize(streams[1])
        CUDA.synchronize(streams[2])
    else
        _execute_strong_strong_segment!(rep1, block1, plan_cache1, policy, ctx1, block_index,
                                        nothing)
        _execute_strong_strong_segment!(rep2, block2, plan_cache2, policy, ctx2, block_index,
                                        nothing)
    end
    return nothing
end

function _strong_strong_segment_streams(policy)
    if policy isa ResolvedCUDAExecutionPolicy
        _HAS_CUDA || error("CUDABackend requires CUDA.jl to be available.")
        return (CUDA.CuStream(), CUDA.CuStream())
    end
    return nothing
end

function _execute_strong_strong_segment!(rep, block::StrongStrongBlock, plan_cache, policy, ctx,
                                         block_index::Integer, stream=nothing)
    entries = block.entries
    isempty(entries) && return nothing
    # Active-hook state alone is not unique: blocks before and after a collision
    # commonly have the same hook state but contain different physics elements.
    # `:isolated` explicitly: a strong-strong block never carries a weak-strong
    # luminosity route, and the plan key gained a third element (2026-09-08).
    # The key reads the block's hoisted hooks and the cache is probed without a
    # closure (the do-block would copy the entries tuple every turn): U1-3.
    # The CUDA preflight already chose the active hooks. Use exactly
    # that plan even when a predicate has side effects. Integer slots
    # hold one pointer per block, distinct from the tuple cache keys.
    plan = policy isa ResolvedCUDAExecutionPolicy ? plan_cache[block_index] :
           _strong_strong_block_plan!(rep, block, plan_cache, policy, ctx, block_index)
    _execute_tracking_plan_turn!(rep, plan, policy, ctx; stream=stream)
    return nothing
end

# The plan of one block of a strong-strong line at `ctx`: cached, or built, pre-flighted on CUDA
# (`_cuda_preflight_plan!`) and cached -- the one lookup the block's execution and the turn's pre-flight
# below both call.
function _strong_strong_block_plan!(rep, block::StrongStrongBlock, plan_cache, policy, ctx, block_index::Integer)
    plan_key = (Int(block_index), _active_plan_key(block.hooks, ctx, false, :isolated))
    cache_key = _checked_plan_key(plan_key,rep,policy)
    plan = get(plan_cache, cache_key, nothing)
    if plan === nothing
        plan = _build_tracking_plan(block.entries, plan_key[2])
        _cuda_preflight_plan!(plan, rep, policy, ctx)
        plan_cache[cache_key] = plan
    end
    return plan
end

# The pre-flight of a strong-strong turn on CUDA (reviewer R3's lead R3b-1, "validate before you mutate"): every
# block plan of both lines resolved and its kernels checked against the policy's thread count before the turn's
# first launch, so a block whose kernel cannot launch is refused before line block 1 or a collision moves either
# beam. The collisions' kernels need no check: every one launches through the thread cap at its kernel's own
# maximum (`_cuda_launch_capped!`, the 2026-10-18 audit's F-2) or at a count the suite pins launchable, never
# refusing a count. Inert on the host.
_strong_strong_preflight_turn!(rep1, blocks1, cache1, rep2, blocks2, cache2, policy, ctx1, ctx2) = nothing
function _strong_strong_preflight_turn!(rep1, blocks1, cache1, rep2, blocks2, cache2,
                                        policy::ResolvedCUDAExecutionPolicy, ctx1, ctx2)
    for j in eachindex(blocks1)
        block1 = blocks1[j]
        if !isempty(block1.entries)
            cache1[j] = _strong_strong_block_plan!(rep1, block1, cache1, policy, ctx1, j)
        end
        block2 = blocks2[j]
        if !isempty(block2.entries)
            cache2[j] = _strong_strong_block_plan!(rep2, block2, cache2, policy, ctx2, j)
        end
    end
    return nothing
end

# Whether a line's compile cache entry `(blocks, knob_dependent, kepoch,
# sepoch)` is current: knob-dependent lines recompile when the knob epoch has
# moved; any line recompiles when a spec parameter was mutated in place (see
# _runtime_entries in Tasks.jl). One predicate for the fill below and for the
# once-per-pair check it runs.
_strong_strong_cache_current(cached) =
    cached !== nothing && (!cached[2] || cached[3] == knob_epoch()) && cached[4] == _spec_epoch() &&
    (!cached[6] || isequal(cached[7], _REFERENCE_CONTEXT[]))

# The compiled blocks of beam `which`'s line, bound for `rep` (the beam's
# representation; `nothing` from a report or a bare call, where the apertures
# bind to the record the task already holds, or to none). The record is
# allocated or reused here, as `_runtime_entries` does for a TrackingTask, and
# the cache entry `(blocks, knob_dependent, kepoch, sepoch, record)` is keyed
# on its identity too: a different beam has a different record and so a
# recompiled line (2026-10-19 fix batch, unit R).
function _strong_strong_runtime_blocks(task::StrongStrongTask, which::Integer, rep=nothing)
    cache = _strong_strong_cache(task,which)
    line = _strong_strong_line(task,which)
    # A report requested by an in-line hook must not replace the
    # admitted plans, their epoch, loss record or generator handles.
    reporting = rep === nothing && task.execution_guard[] != 0
    record = reporting ? nothing : _ensure_loss_record!(task, which, rep)
    cached = cache[]
    !reporting && _strong_strong_cache_current(cached) && cached[5] === record && return cached[1]
    _check_description_boundaries(task.description_boundaries[which])
    kepoch = knob_epoch()
    sepoch = _spec_epoch()
    ref = task.reference_programs[which]
    nominal = ref === nothing ? _REFERENCE_CONTEXT[] : _turn_nominal(ref)
    spectra = reporting ? nothing : _SpectralBuild(task.turn_streams.spectra)
    blocks = Base.ScopedValues.with(_REFERENCE_CONTEXT => nominal) do
        _split_strong_strong_line(line, record, ref, spectra)
    end
    reporting && return blocks
    spectra.cache.lines[which] = spectra.pending
    # The entry's sixth and seventh fields key a line holding a reference-declaring cavity on the reference it
    # compiled against (API migration stage 6; every such cavity since plan step 8, checked against the beam's
    # reference at compile, `_chain_beam_link`), as `_runtime_entries` keys the single-beam line.
    cache[] = (blocks, ref !== nothing || _has_knob_parameters(line), kepoch, sepoch, record,
               ref === nothing && _has_reference_cavity(line), _REFERENCE_CONTEXT[])
    empty!(which == 1 ? task.plan_cache1 : task.plan_cache2)
    return blocks
end

"""
    _split_strong_strong_line(line::Tuple, record=nothing, ref=nothing, spectra=nothing) -> StrongStrongBlocks

Compile one beam's line into its blocks: the entries between collision
markers, each block closed by its marker (`nothing` for the trailing one).

The line is compiled FLAT first, every element through the same
`_append_runtime_line!` the TrackingTask compile uses, with the position of
each collision marker noted; the flat tuple then goes through the ONE binding
function both task kinds share, `_bind_line_entries` (src/tasks/Tasks.jl) --
the loss `record` onto every aperture, the survey onto every cavity, the
reference chain validated -- and only then is it cut into blocks at the noted
positions. Until the 2026-10-19 fix batch (unit R; comprehensive audit
2026-10-18, F-4) the elements were appended block by block and none of the
three steps ran: a ThinRFCavity in a strong-strong line tracked `ds_turn =
NaN` (the s = 0 boundary of a bare compile, max|dz| 0.1986 at sigma_z 1e-2
against the same line through a TrackingTask), the two-E0 lattice was
accepted, an aperture killed with no record.

The circumference each cavity's `ds_turn` wraps around is THIS line's total
arc length, walked over its own specs by `_bind_survey`: a strong-strong task
has two lines and two circumferences, one per beam, and a
`StrongStrongCollision` is not an element spec, so the arc walker steps over
it at zero length. The hook counter runs over the whole line, so hook indices
stay line-global as before.
"""
function _split_strong_strong_line(line::Tuple, record=nothing, ref=nothing, spectra=nothing)
    entries = Any[]
    cuts = Int[]           # entries[1:cuts[k]] end at the k-th collision marker
    collisions = Any[]
    hook_counter = Ref(0)
    build = _TurnBuild(ref,record)
    if ref !== nothing && _has_accelerating_cavity(line)
        build.ring = _ProgrammedRing(_REFERENCE_CONTEXT[])
    end
    Base.ScopedValues.with(_TURN_BUILD => build) do
        _append_strong_strong_line!(entries, cuts, collisions, line, hook_counter)
    end
    _has_phase_space_reset(Tuple(entries)) && throw(ArgumentError(
        "PhaseSpaceReset is supported by TrackingTask only; StrongStrongTask would need a joint reset of both live beams and solver state"))
    _has_particle_tunes(Tuple(entries)) && throw(ArgumentError(
        "ParticleLinear6D is supported by TrackingTask only; StrongStrongTask has no persistent particle-tune binding lifecycle"))
    _check_program_line(ref,line,Tuple(entries))
    bound, binding = Base.ScopedValues.with(_TURN_BUILD => build) do
        _bind_line_entries(Tuple(entries), line, record)
    end
    blocks = Any[]
    start = 1
    for (cut, collision) in zip(cuts, collisions)
        push!(blocks, StrongStrongBlock(bound[start:cut], collision))
        start = cut + 1
    end
    push!(blocks, StrongStrongBlock(bound[start:end], nothing))
    # A `Vector{Any}`, not a Tuple: the turn loop indexes the blocks with a
    # runtime index, and `getindex` on a heterogeneous tuple of isbits blocks
    # BOXES A COPY of the whole block (its entries tuple inline) at every
    # access -- about 56 kB per turn on two 41-element lines of nine element
    # types (2026-10-16 neighbour audit, U9-3). Boxed once here, a block is a
    # pointer load per turn and the segment call specialises on it. The
    # vector travels inside `StrongStrongBlocks`, which indexes as it does,
    # beside the line's physics and observer tuples built here, once per
    # compilation, from the same blocks (fix J, 2026-10-17).
    physics, observers = _build_strong_strong_line_tuples(blocks)
    plan = Base.ScopedValues.with(_TURN_BUILD => build) do
        _finish_turn_plan(build, bound, binding.circumference, spectra)
    end
    stations = _collision_stations(blocks,build,binding)
    return StrongStrongBlocks(blocks, physics, observers, binding, plan, stations)
end

# Count occurrences on the same bound traversal used by the chain.
# Adjacent markers can share a station. Repeated placements of the
# same cavity can supply different references.
function _collision_stations(blocks,build,binding)
    stations = Any[]
    binding.accelerating_cavities == 0 && return stations
    chain = [c for c in build.chain if kind(c.spec) === :thin_accelerating_cavity]
    index = 0
    last_gain = nothing
    for block in blocks
        cavities = Any[]
        _foreach_unrolled(entry -> _collect_compiled_cavities!(cavities,entry),block.entries)
        for op in cavities
            op isa ThinAcceleratingCavity || continue
            index += 1
            cell = isempty(chain) ? 0 : chain[index].index
            last_gain = cell == 0 ? op : build.requests[cell].cell
        end
        push!(stations, build.ring === nothing ? last_gain : index+1)
    end
    index == binding.accelerating_cavities || error("collision and reference walks disagree on station count")
    return stations
end

function _append_strong_strong_line!(entries, cuts, collisions, line::Tuple, hook_counter)
    for item in line
        _append_strong_strong_line!(entries, cuts, collisions, item, hook_counter)
    end
    return nothing
end

function _append_strong_strong_line!(entries, cuts, collisions, line::AbstractVector, hook_counter)
    for item in line
        _append_strong_strong_line!(entries, cuts, collisions, item, hook_counter)
    end
    return nothing
end

function _append_strong_strong_line!(entries, cuts, collisions, collision::StrongStrongCollision,
                                     hook_counter)
    _count_line_position!()
    push!(cuts, length(entries))
    push!(collisions, collision)
    return nothing
end

# A collision marker placed in a line (`BeamLine("B1", arc, ip)`, so a
# `LineEntry` whose spec is the marker: the `BeamLine`, `Lattice` and `Machine`
# spellings of a strong-strong line) cuts the line exactly as the bare marker
# does. Found by the stage 3 compiled-runtime pin (machine-description stage 3,
# unit A): the entry fell to the element method below, was compiled as a
# physics entry and was called as a map at the first turn; the stage 2 pin
# compared the task's entries only and never compiled them.
function _append_strong_strong_line!(entries, cuts, collisions, entry::LineEntry, hook_counter)
    spec = getfield(entry, :spec)
    spec isa StrongStrongCollision &&
        return _append_strong_strong_line!(entries, cuts, collisions, spec, hook_counter)
    return _append_strong_strong_element!(entries, entry, hook_counter)
end

_append_strong_strong_line!(entries, cuts, collisions, element, hook_counter) =
    _append_strong_strong_element!(entries, element, hook_counter)

function _append_strong_strong_element!(entries, element, hook_counter)
    before = length(entries)
    _append_runtime_line!(entries, element, hook_counter)
    length(entries) >= before || error("internal strong-strong line construction error")
    return nothing
end

function _validate_strong_strong_blocks(blocks1::AbstractVector, blocks2::AbstractVector)
    length(blocks1) == length(blocks2) ||
        throw(ArgumentError("line1 and line2 must contain the same number of StrongStrongCollision markers"))
    for (i, (b1, b2)) in enumerate(zip(blocks1, blocks2))
        c1, c2 = b1.collision, b2.collision
        if c1 === nothing || c2 === nothing
            c1 === c2 || throw(ArgumentError("line1 and line2 collision marker mismatch at block $i"))
        elseif c1.label != c2.label
            throw(ArgumentError("line1 collision $(c1.label) does not match line2 collision $(c2.label) at block $i"))
        end
    end
    return nothing
end

"""
    _solver_option_differences(s1, s2) -> Vector{String}
    _solver_type_differences_clause(s1, s2) -> String

What a refusal of two lines' solvers adds to name the difference (plan step
7's review, lead R2-13; the owner's answer 4 of 2026-12-08; plan step 8's
review, lead R2-3). For two solvers of one family and one numeric type, every
public option (`solver_option_schema`) whose value differs, with both values,
`"include_sigma_xy (false in line1, true in line2)"`: the options carried as
type parameters (`GaussianPoissonSolver`'s `include_sigma_xy`,
`longitudinal_kick`, `virtual_drift`) make two such solvers two types, and the
type labels alone cannot show it. The clause is `", which differ in ..."`;
empty for two families or two numeric types (whose labels already differ and
whose values are not comparable as given), and the two full types should no
option differ. Until FX-SS the clause required the two full labels to match,
which two resolved solvers whose type sources differ (one untyped, one typed)
never do, so an untyped solver beside a typed one differing in a flag was
refused without the flag named.
"""
function _solver_option_differences(s1, s2)
    (Base.typename(typeof(s1)) === Base.typename(typeof(s2)) &&
     _solver_numeric_type(s1) === _solver_numeric_type(s2)) || return nothing
    schema = solver_option_schema(s1)
    c1, c2 = solver_configuration(s1), solver_configuration(s2)
    diffs = String[]
    for name in keys(schema)
        (hasproperty(c1, name) && hasproperty(c2, name)) || continue
        v1, v2 = getproperty(c1, name), getproperty(c2, name)
        isequal(v1, v2) || push!(diffs, "$(name) ($(repr(v1)) in line1, $(repr(v2)) in line2)")
    end
    return diffs
end
function _solver_type_differences_clause(s1, s2)
    diffs = _solver_option_differences(s1, s2)
    diffs === nothing && return ""
    isempty(diffs) && return ", of the types $(typeof(s1)) and $(typeof(s2))"
    return ", which differ in " * join(diffs, ", ")
end

"""
    _compared_solver_label(solver, resolved) -> String

A solver's name in a refusal of two lines' solvers: its `_solver_type_label`
beam-less, and after resolution (`resolved = true`) the family and the numeric
type alone, `GaussianPoissonSolver{Float64}`: where the type came from
(untyped or typed) is no difference after resolution, so the refusal does not
name it (plan step 8's review, lead R2-3).
"""
function _compared_solver_label(solver, resolved::Bool)
    T = _solver_numeric_type(solver)
    (resolved && T !== nothing) || return _solver_type_label(solver)
    return "$(nameof(typeof(solver))){$(T)}"
end

function _collision_solver(task::StrongStrongTask, c1::StrongStrongCollision, c2::StrongStrongCollision)
    s1 = c1.poisson_solver
    s2 = c2.poisson_solver
    s1 !== nothing && s2 !== nothing && s1 !== s2 && _refuse_unequal_collision_solvers(c1.label, s1, s2)
    s1 !== nothing && return s1
    s2 !== nothing && return s2
    return task.default_poisson_solver
end

"""
    _refuse_unequal_collision_solvers(label, s1, s2; resolved=false) -> nothing

`_collision_solver`'s comparison of the two lines' solvers (one type and one
configuration, or a refusal naming the types or the configurations). With
`resolved = true` (both solvers already in the beams' type,
`_resolved_collision_solver`) the configurations' `numeric_type` entries are
compared by type alone: where the type came from (`:chosen` or `:derived`) is
not a difference between two solvers that run alike.
"""
function _refuse_unequal_collision_solvers(label, s1, s2; resolved::Bool=false)
    # Solvers are immutable configuration records — workspaces and caches
    # key on size/precision, never on solver identity — so two objects of
    # the same type and resolved configuration are the same solver in
    # every observable way. Comparing by identity refused a caller who
    # built the two lines independently (2026-08-05 audit, U4
    # observation); a genuine configuration mismatch still throws.
    #
    # A solver type with NO registered `solver_option_schema` falls back to
    # `NamedTuple()`, so `solver_configuration` is empty for it and
    # `() == ()` accepted any two such objects however differently
    # configured -- line 2's solver was then discarded with no warning
    # (2026-08-05_b audit, U5-6). That only affects user-defined solvers,
    # since all four in-repo solvers have schemas, but `AbstractPoissonSolver`
    # is the documented "how to write a solver" extension point, and the
    # rule this replaced (`s1 !== s2` throws) did not have the hole. With no
    # schema there is nothing to compare, so identity is the only honest
    # test and we fall back to it.
    cfg1 = _compared_solver_configuration(s1, resolved)
    same_type = typeof(s1) === typeof(s2)
    comparable = same_type && !isempty(cfg1)
    agree = comparable ? cfg1 == _compared_solver_configuration(s2, resolved) : false
    # The reason names what differs (plan step 7's review, lead R2-10): two
    # solver TYPES (an untyped solver's Float64 placeholder beside a typed
    # Float32 one is two types) are not a missing schema.
    # After resolution (FX-SS, lead R2-3) the configuration sentence names the differing options too, and the
    # two-types sentence names the solvers by family and type, never by where the type came from.
    agree ||
        throw(ArgumentError(
            "collision $(label) specifies different Poisson solver " *
            (same_type ? "configurations in line1 and line2" *
                (comparable ? (resolved ? _solver_type_differences_clause(s1, s2) : "") :
                 "; $(nameof(typeof(s1))) registers no solver_option_schema, so " *
                 "its configuration cannot be compared and the two objects must " *
                 "be identical") :
             "types in line1 and line2: $(_compared_solver_label(s1, resolved)) and " *
             "$(_compared_solver_label(s2, resolved))" *
             _solver_type_differences_clause(s1, s2) * "; give both lines the same solver")))
    return nothing
end

function _compared_solver_configuration(solver, resolved::Bool)
    cfg = solver_configuration(solver)
    (resolved && hasproperty(cfg, :numeric_type) && cfg.numeric_type isa NamedTuple) || return cfg
    return merge(cfg, (numeric_type=cfg.numeric_type.type,))
end

"""
    _resolved_collision_solver(task, c1, c2, beam1, beam2, site) -> the collision's solver in the beams' type

The two lines' solvers compared AFTER each is resolved into the beams' type
(`_resolve_solver_type`), the rule plan step 7's record described (section 7,
question 4) and the owner approved (2026-12-08; plan step 8): an untyped solver
beside a typed solver of the beams' type with equal options pairs and runs, as
two equal solvers do. In order: a mixed beam pair is refused
(`_refuse_mixed_beam_pair`); two TYPED solvers of different numeric types are
refused with the two-types message of `_collision_solver` (lead R2-10),
whatever the beams; each solver is resolved (`_resolve_solver_type`), which can
refuse it; the resolved pair is compared
as `_collision_solver` compares (one type, one configuration up to where the
type came from), and the resolved solver returned is the TYPED member's when
one line's solver is typed and the other's untyped, whichever line carries it
(its `type_source` `:chosen`, the type the user wrote; plan step 8's review,
lead R2-4: line 1's before, so the receipt's `type_source` changed with the
line order), else line 1's. A refusal after resolution names the options that
differ, never a type source (`_compared_solver_label`). One solver, or the
task's default, is resolved alone. Every route that pairs the lines' solvers
with beams calls it -- the task's refusal walk
(`_refuse_strong_strong_solver_types`), its preflight and
`configuration_report(task, beam1, beam2)` -- and the verdict reads only the
solvers and the beams' types, the same on every rank under MPI.
"""
function _resolved_collision_solver(task::StrongStrongTask, c1::StrongStrongCollision,
                                    c2::StrongStrongCollision, beam1, beam2, site::AbstractString)
    s1, s2 = c1.poisson_solver, c2.poisson_solver
    (s1 === nothing || s2 === nothing || s1 === s2) &&
        return _resolve_solver_type(_collision_solver(task, c1, c2), beam1, beam2, site)
    _refuse_mixed_beam_pair(s1, beam1, beam2, site)
    T1, T2 = _solver_numeric_type(s1), _solver_numeric_type(s2)
    typed = _solver_type_source(s1) === :chosen && _solver_type_source(s2) === :chosen
    typed && T1 !== T2 && _refuse_unequal_collision_solvers(c1.label, s1, s2)
    r1 = _resolve_solver_type(s1, beam1, beam2, site)
    r2 = _resolve_solver_type(s2, beam1, beam2, site)
    _refuse_unequal_collision_solvers(c1.label, r1, r2; resolved=true)
    return _solver_type_source(r2) === :chosen && _solver_type_source(r1) !== :chosen ? r2 : r1
end

# The line's two tuples are built ONCE per compilation, at the end of
# `_split_strong_strong_line`, and read off `StrongStrongBlocks` by every
# call after that (fix J, 2026-10-17): `_strong_strong_physics_line` and
# `_line_observers` were walks that rebuilt their tuples per call -- 12,064 B
# and 32 B on two 41-element lines of nine types, fourteen calls per
# `execute!` -- over blocks that were themselves compiled once and cached.
# The build walks each block's entries tuple unrolled (`_foreach_unrolled`,
# src/elements/turn_modulated.jl) behind a per-block function barrier: a
# `for` over the heterogeneous isbits tuple boxed it per element, and reading
# `block.entries` off the `Vector{Any}` of blocks in the caller boxed a copy
# of the tuple per block -- 39 kB and 27 kB per call before the unroll
# (2026-10-16 neighbour audit, U9-4). Through the boxed `Any[]` the result
# elements are boxed once more, now with the compile that allocates the line
# itself and never per `execute!`.
function _build_strong_strong_line_tuples(blocks::Vector{Any})
    elems = Any[]
    observers = Any[]
    for block in blocks
        _push_block_physics!(elems, block)
        _push_block_observers!(observers, block)
    end
    return Tuple(elems), Tuple(observers)
end
function _push_block_observers!(observers::Vector{Any}, block::StrongStrongBlock)
    _foreach_unrolled(block.entries) do entry
        entry isa LineObserverEntry && push!(observers, entry.observer)
        nothing
    end
    return observers
end

function _push_block_physics!(elems::Vector{Any}, block::StrongStrongBlock)
    _foreach_unrolled(block.entries) do entry
        entry isa PhysicsEntry && push!(elems, entry.element)
        nothing
    end
    return elems
end

"""
    _strong_strong_physics_line(blocks::StrongStrongBlocks) -> Tuple

One beam's compiled physics elements in line order, the hook entries dropped
(the strong-strong twin of `_physics_line`, src/tasks/Tasks.jl): the tuple
built when the blocks compiled, so a call allocates nothing and every call on
the same blocks returns the same object. A bare `Vector` of blocks has no
method here on purpose: the tuples live with the compiled line.
"""
_strong_strong_physics_line(blocks::StrongStrongBlocks) = blocks.physics

"""
    _line_observers(blocks::StrongStrongBlocks) -> Tuple

One beam's line observers in line order, built when the blocks compiled
(`StrongStrongBlocks`); `prepare_observers!` takes them beside the physics
line, once per `execute!`.
"""
_line_observers(blocks::StrongStrongBlocks) = blocks.observers

"""
    _refuse_shared_placed_observers(task::StrongStrongTask) -> nothing

Refuse, by cause, one observer object placed in BOTH lines of a strong-strong task (API migration
stage 5, ruling 33): one lattice in both slots (`StrongStrongTask(lat, lat)`, two beams in one ring)
or one object placed in two lines. Its readings would record both beams in one place: a memory-mode
`BPMObserver` interleaved the two beams' turns in one reading series, `[0, 0, 1, 1]` over two turns
(measured on the stage-5 tree before this refusal), and an artifact view (`MomentObserver`,
`CoordinateSnapshotObserver`) reached the artifact's bind twice and was refused there as a
"duplicate probe name", a message about a name for one object placed twice (the F-89 class, which
`_refuse_repeated_line_observers` closes within one line). Losses and runtime buffers are per beam
by construction (one loss record and one compiled line per slot); an observer is the user's object,
so the remedy is one object per beam.

Run per `execute!` by `_execute_strong_strong!` beside the slot and aliasing refusals, so a refused
call moves nothing: no turn, coordinate, loss record, compiled line, timing, schedule epoch, receipt
or output (the stage's refusal instrument; stage-5 review lead S5-4, measured on the stage-5 tree:
the refusal then ran on the compiled lines, after the `:strong_strong_diagnostics` receipt, the
epoch bump, both compiles and the loss-record binding). It reads the observers the task's lines
place, collected once at construction (`task.placed_observers`, through `_placed_observers`: the
lines are immutable tuples of immutable placements, so the objects they place are fixed for the
task's life), and compares the two vectors by `===`, allocating nothing.
"""
function _refuse_shared_placed_observers(task::StrongStrongTask)
    placed1, placed2 = task.placed_observers
    for observer in placed1, other in placed2
        other === observer && throw(_shared_line_observer_error(observer))
    end
    return nothing
end

# The observer objects one line places, in line order: the walk below, collected (at construction).
function _placed_observers(line)
    out = Any[]
    _each_placed_observer(o -> push!(out, o), line)
    return out
end

_shared_line_observer_error(observer) = ArgumentError(
    "$(nameof(typeof(observer)))(name=$(repr(_observer_display_name(observer)))) is placed in both lines of " *
    "this StrongStrongTask (one lattice in both slots, or one observer object in two lines), so its readings " *
    "would record both beams in one place: give each beam's line its own observer object, for two beams in " *
    "one ring a second lattice built with its own observers")

"""
    _each_placed_observer(f, line) -> nothing

Call `f(observer)` for every observer object a strong-strong line places, in line order, on the
line as the task holds it, before any compile (through `_placed_observers`, once per task
construction): an `AbstractBeamObserver` or a `ScheduledObserver` reached through tuples, vectors
and placements (`LineEntry`) whose spec is not an element spec, exactly where the compile's walk
(`_append_strong_strong_line!` into `_append_runtime_line!`) makes a `LineObserverEntry` through
`_line_entry_or_nothing`. An element spec (a whole line included: a hook inside one is refused by
name at compile, F-81), a collision marker, an action and a runtime element place none. The suite pins this walk equal, object for object, to the compiled
line's observer tuple (`_line_observers`) over every placement form it builds, and the classifier's
methods to the two observer forms read here, so a new placement type fails there first.
"""
_each_placed_observer(f, items::Tuple) = (foreach(item -> _each_placed_observer(f, item), items); nothing)
Base.@nospecializeinfer function _each_placed_observer(f, @nospecialize(items::_LongHostTuple))
    for i in 1:length(items)
        _each_placed_observer(f, getfield(items, i))
    end
    return nothing
end
_each_placed_observer(f, items::AbstractVector) = (foreach(item -> _each_placed_observer(f, item), items); nothing)
function _each_placed_observer(f, entry::LineEntry)
    spec = getfield(entry, :spec)
    spec isa AbstractElementSpec && return nothing
    return _each_placed_observer(f, spec)
end
_each_placed_observer(f, item::ScheduledObserver) = (f(item.observer); nothing)
_each_placed_observer(f, item::AbstractBeamObserver) = (f(item); nothing)
_each_placed_observer(f, item) = nothing

"""
    _refuse_shared_line_observers(blocks1, blocks2) -> nothing

The backstop of `_refuse_shared_placed_observers` on the COMPILED lines, with the one text
(`_shared_line_observer_error`): run per `execute!` after both lines compile, before any observer is
prepared, for a placement form the source walk would not know (the suite's tripwire holds the two
walks equal over every form it builds, so on the current tree it never fires first). It walks the
two observer tuples and allocates nothing.
"""
function _refuse_shared_line_observers(blocks1, blocks2)
    for a in _line_observers(blocks1), b in _line_observers(blocks2)
        observer = _as_scheduled_observer(a).observer
        observer === _as_scheduled_observer(b).observer || continue
        throw(_shared_line_observer_error(observer))
    end
    return nothing
end

function _finalize_strong_strong_line_observers!(lines::AbstractVector)
    for block in lines
        _finalize_line_observers!(block.entries)
    end
    return nothing
end
