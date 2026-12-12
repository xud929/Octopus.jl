export ContractResult, passed, validate,
       PublicConfigurationEffectivenessContract,
       KnobEffectivenessContract,
       ElementTrackingBackendConsistencyContract,
       StrongStrongGaussianBackendConsistencyContract,
       StrongStrongPICBackendConsistencyContract,
       StrongStrongPICMultiProcessConsistencyContract,
       SymplecticityContract,
       HighEnergyWeakStrongLimitContract,
       PTCConsistencyContract,
       MADXSurveyConsistencyContract,
       ElementParameterEffectivenessContract,
       CoherentModePhysicsContract,
       SolverOptionEffectivenessContract

"""
    ContractResult(passed, message; residual=nothing, metrics=Dict())
    ContractResult(status, message; residual=nothing, metrics=Dict())

Result returned by physics-contract validation.

`status` is normally `:passed`, `:failed`, or `:skipped`. `residual` is an
optional scalar error norm, and `metrics` holds contract-specific diagnostics.
"""
struct ContractResult
    passed::Bool
    status::Symbol
    message::String
    residual::Union{Nothing,Float64}
    metrics::Dict{Symbol,Any}
end
ContractResult(passed::Bool, message::AbstractString; residual=nothing,
               metrics=Dict{Symbol,Any}()) =
    ContractResult(passed, passed ? :passed : :failed, String(message),
                   residual === nothing ? nothing : Float64(residual),
                   Dict{Symbol,Any}(metrics))
ContractResult(status::Symbol, message::AbstractString; residual=nothing,
               metrics=Dict{Symbol,Any}()) =
    ContractResult(status == :passed, status, String(message),
                   residual === nothing ? nothing : Float64(residual),
                   Dict{Symbol,Any}(metrics))

"""Return `true` when a `ContractResult` passed."""
passed(result::ContractResult) = result.passed

"""
    ElementTrackingBackendConsistencyContract(; line, initial_rep=nothing,
        n_particles=1024, turns=1, backend_a=CPUThreadsBackend,
        backend_b=CPUThreadsBackend, seed=123456789, rng_method=:philox,
        atol=1e-10, rtol=1e-10)

Validate that the same tracking line produces consistent coordinates on two
execution backends. The contract constructs identical initial phase-space
coordinates, snapshots the same Octopus global RNG state, executes a
`TrackingTask` on each backend, and compares all six coordinates.

Use `backend_b=CUDABackend` for a CPU/CUDA check. If CUDA is unavailable to
Julia, validation returns `status == :skipped` instead of failing. The two
backend fields take an execution backend type (`CPUThreadsBackend`,
`CUDABackend`); any other type is refused at construction, and
`_contract_backends_available` throws an `ArgumentError` for one -- until the
2026-10-20 fix batch an unsupported type was reported as `:skipped`, the
status reserved for an unavailable resource, so a mistyped backend in a test
was green on a CPU-only host (2026-10-18 audit, F-48).

When both backends are `CPUThreadsBackend`, this is a same-process deterministic
repeatability check. Exact zero coordinate error is expected for the current
elementwise fused path because particles do not share reductions and stochastic
samples are keyed by particle index, turn, seed, and `rng_id`; the verdict is
still the stated `atol`/`rtol` (so a CPU/CUDA caller can reuse the same
fields), and `metrics[:bitwise]` records whether the two runs agreed to the
bit, which the suite pins for the CPU/CPU case (measured 0.0 on the
2026-10-18 audit's re-run; F-50).

Across two DIFFERENT backends the contract also judges the declared
cross-backend rounding class (`CrossBackendRounding`, src/track/Track.jl) of
the line it TRACKED -- the compiled, survey-bound line of the task it ran,
whatever form `line` takes (a spec, a tuple, a `BeamLine` with its line-level
placement, a `Lattice`; `_tracked_rounding_class`) -- by the one rule every
reader of a class calls (`_cross_backend_judgement`): the class is judged AT
OR BELOW its measurement point, that is when `turns <= class.turns`, the beam
tracked from is the point's beam at a count the classes were measured at (the
default beam, `initial_rep = nothing`, with `n_particles` one of
`_cross_backend_measured_particles()` -- the default 1024 is one -- or an
`initial_rep` equal to the first particles of that count, in Float64 or in
Float32, `_CROSS_BACKEND_POINT_PARTICLES`; a Float32 line is judged against
its class's own Float32 bound, `_cross_backend_bound`), `seed` and
`rng_method` are the defaults (the point's RNG state,
`_cross_backend_point_rng`) and the instance lies inside a measured regime. Then a coordinate declared bitwise must agree to the bit and a
ulp-class one within the declared bound in ulps of its scale
(`_cross_backend_violations`), and a violation fails the contract by name
beside the `atol`/`rtol` verdict (plan step 6; owner decision 2026-10-24,
option 1a). Above the point -- more turns, another particle count, another seed, another
beam -- or outside every measured regime the class is NOT JUDGED, which is
never a pass OF THE CLASS: `metrics[:rounding_class_judged]` is `false`, the
measurement is recorded as a diagnostic (`:rounding_class_diagnostic`) and the
message says NOT JUDGED and, with `:rounding_class_note`, which side of the
point the run stood on. A NOT JUDGED class does not change `status` or
`passed`: they are then the `atol`/`rtol` verdict alone, as they were before
the classes were judged (a run at 4 turns lies legitimately outside a 3-turn
class, and its tolerance verdict is not withheld for that). So a caller that
stands for the rounding class reads `metrics[:rounding_class_judged]` where it
tracks at the point, and a caller that reads only the status checks the stated
tolerance only (plan step 6, the review's lead S1-1). The metrics name the
class's `turns`, `regime`, `measured` and the per-coordinate summary. The measured instances of every regime are
`_cross_backend_regime_instances()`, which `validation/tracking_backend_consistency.jl`
runs through this contract one by one at each class's turns.
"""
Base.@kwdef struct ElementTrackingBackendConsistencyContract <: AbstractBackendConsistencyContract
    line
    initial_rep = nothing
    n_particles::Int = 1024
    turns::Int = 1
    backend_a::Type{<:AbstractExecutionBackend} = CPUThreadsBackend
    backend_b::Type{<:AbstractExecutionBackend} = CPUThreadsBackend
    seed::UInt64 = UInt64(123456789)
    rng_method::Symbol = :philox
    atol::Float64 = 1e-10
    rtol::Float64 = 1e-10
end

"""
    StrongStrongGaussianBackendConsistencyContract(; n_particles=1024, turns=2,
        nslices=3, seed=123456789, atol=1e-10, rtol=1e-10,
        luminosity_rtol=1e-10)

Validate CPU/CUDA consistency for a live-beam strong-strong soft-Gaussian
collision. The contract constructs identical electron/proton beams, executes
matching `StrongStrongTask`s, and compares both final six-dimensional beam
states and luminosity.

The allowances and where they come from (2026-10-18 audit, F-50): `atol =
rtol = luminosity_rtol = 1e-10` is the repository's class for "the same
result by another route", the convention every strong-strong backend contract
and `SolverOptionEffectivenessContract`'s device floor use. It is not fitted
to this comparison's floor: measured on the defaults (RTX 4500 Ada, 2026-10-19
re-run) the CPU/CUDA difference is `max_abs_error = 1.53e-17`,
`global_rel_error = 6.5e-16`, `luminosity_rel_error = 1.38e-16`, i.e. six
orders inside the allowance, and the CUDA soft-Gaussian route is bitwise
repeatable run to run (repeat spread 0.0). What the allowance must stay above
is the class of a reordered float sum on the device (the PIC deposit's
run-to-run spread, 1.7e-11 relative, measured by the same audit) and what it
must stay below is any algorithmic divergence (2e-3 for a Green-cache route
change, 5e-3 for a spectral method switch): 1e-10 sits six orders below the
latter and the Gaussian route has none of the former. The `MultiProcess`
sibling chose tighter values from its own measured legs because its claim is
about rank counts, not devices.

If CUDA is unavailable, validation returns `status=:skipped`.
"""
Base.@kwdef struct StrongStrongGaussianBackendConsistencyContract <: AbstractBackendConsistencyContract
    n_particles::Int = 1024
    turns::Int = 2
    nslices::Int = 3
    seed::UInt64 = UInt64(123456789)
    atol::Float64 = 1e-10
    rtol::Float64 = 1e-10
    luminosity_rtol::Float64 = 1e-10
end

"""
    StrongStrongPICBackendConsistencyContract(; n_particles=1024, turns=2,
        grid=(32, 32), nslices=3, deposit_method=:CIC,
        luminosity_deposit_method=nothing,
        green_type=:integrated, green_cache=true,
        green_cache_min_ratio=0.50, green_cache_growth=0.25,
        batch_mode=:wavefront, interaction_grid=:slice_pair, seed=123456789,
        atol=1e-10, rtol=1e-10, luminosity_rtol=1e-10, beam_precision=Float64)

Validate CPU/CUDA consistency for a live-beam strong-strong PIC collision.
The contract constructs identical electron/proton beams, executes matching
`StrongStrongTask`s, compares both final six-dimensional beam states and
luminosity, and—when `green_cache=true`—requires identical cache
hit/miss/rebuild histories with at least one reuse. The removed spellings
`green_cache = :slice_pair`/`:none`, `slice_pair_green_min_ratio` and
`slice_pair_green_growth` (owner decision 19) are refused by name, as the
solver refuses them; any other unknown keyword is refused naming the fields.
Set `deposit_method=:CIC` or `:TSC` to validate either force deposition path.
`luminosity_deposit_method=nothing` inherits that method; explicit `:CIC` or
`:TSC` validates an independent luminosity-deposition choice. `green_type`
selects the free-space kernel (`:integrated`, the default; `:standard`;
`:lattice`), so the `:standard` route under the default cache -- the route
the 2026-10-18 audit's F-3 found a whole cell apart between the backends,
fixed by the 2026-10-19 batch's unit Q -- is contractable at the controls'
class (measured 2026-10-20 at the defaults, RTX 4500 Ada: `global_rel_error`
2.4e-15 for `:integrated` and 7.0e-16 for `:standard`, per-pair luminosity
9.3e-15 and 1.1e-14 relative, identical cache histories (17, 18, 1); the CPU
reference luminosity moves by 2.5e-3 relative between the two kernels, which
is the field reaching the solver); a value the solver refuses is a
`:failed` result naming it, judged before the CUDA gate. Every slice pair of
every turn is compared through the per-pair luminosity trace in both batch
modes: the expected record count is DERIVED from the configuration,
`nslices^2 * turns` (the CPU reference pushes one record per slice pair from
the single loop that serves every route), and a run whose CPU trace has
fewer rows fails by that count -- until the 2026-10-20 fix batch the
expectation was read off the CPU output itself, so a sink that fell silent on
both backends passed with 0 records compared (2026-10-18 audit, F-46). The
per-turn luminosity series is compared whole in both modes.

`interaction_grid` is the solver's (`:slice_pair`, the default, or `:node`;
plan step 5b), so the `:node` route's cross-turn Green cache is contracted on
both backends: the meshes, the physics and the cache's hit/miss/rebuild
history. The CUDA backend implements `:node` on two routes, the fully indexed
wavefront (`batch_mode = :wavefront`, the solver's CUDA defaults) and the
sequential route without the async path; under `batch_mode = :sequential`
the contract's solver takes `cuda_async = false`, the one sequential CUDA
route that reads node meshes (the CPU ignores the flag). That flag is the
contract's own fixed choice, not a field: the owner accepted it (answer 10 of
2026-12-07) rather than expose the CUDA flags on the contract, and the receipt
records it as `cuda_async_fixed` (`false` there, `nothing` wherever the solver
keeps its default; `_pic_contract_cuda_async`, the one source the solver is
built from) beside the route that ran. The route that ran is
recorded as `cuda_route`, the CUDA collides' own `:cuda_pic_algorithm`
receipt (plan step 5b's review, lead R2-9; until then the route the solver
requested), and the cache's entry count on each backend as
`cpu_cache_entries`/`gpu_cache_entries` (`2 * nslices * (nslices + 1)` node
meshes against `2 * nslices^2` slice-pair ones when every slice is
populated). A grid the CUDA PIC backend does not implement (`:source_slice`)
is a `:failed` result naming it, judged before the CUDA gate as every refusal
of the solver's CUDA route is.

The allowances `atol = rtol = luminosity_rtol = 1e-10` are the repository's
class for "the same result by another route" (the soft-Gaussian sibling's
docstring derives it); measured on the defaults (2026-10-19 re-run) the
CPU/CUDA difference is `max_abs_error = 5.5e-17`, `global_rel_error =
2.3e-15`, per-pair luminosity 8.2e-15 relative over 18 records, and the CUDA
deposit's run-to-run spread (float atomics reorder) is 1.7e-11 relative, so
the allowance is six times that noise class and six orders inside any
algorithmic divergence (F-50). The contract builds Float64 beams; on Float32
beams the two backends differ by CUDA's own run-to-run spread (the Float32
deposit's float-atomic reordering; 0.6 to 1.5 times it per plane and
norm-relative, 0.6 to 4.8 times in the luminosity, grids 32 to 256), which
grows as the grid refines and the particles per cell fall, so the Float32 class
is declared at its measured points in `PICPoissonSolver`'s docstring: grid 32
with 4000 + 4000 particles 2e-4 of a plane's largest value, 1e-5 norm-relative,
2e-6 in the luminosity; the default grid 128 with 50,000 + 50,000 particles
2e-3, 4e-5, 1e-5 (2026-10-18 audit F-27; plan step 6, review lead R2-2). The
suite holds both points outside this contract.

`beam_precision` (`Float64`, the default, or `Float32`; the owner's answer 4c
of 2026-12-07) is the coordinate type of the beams the contract builds, and so,
by the one-numeric-type rule (`_resolve_solver_type`), the type its untyped PIC
solver runs in on both legs: kicks, moments and luminosity. The result records
the precision it VALIDATED, read from the run, not echoed: `beam_precision` (the
field), `cpu_beam_eltype` and `gpu_beam_eltype` (the coordinate types of the
beams each leg tracked) and `cpu_solver_numeric_type` and
`gpu_solver_numeric_type` (the types the legs' `:strong_strong_collision`
receipts say the solver ran in); `precision_passed` is whether all four equal
the field, and the contract passes only when it does. Any other type is a
`:failed` result naming it, judged before the CUDA gate. The tolerances are not
retyped: a `Float32` validation states the Float32 class at its point (the
measured points above), since the Float64 defaults judge a Float32 run at a
class it does not have.

If CUDA is unavailable, validation returns `status=:skipped`.
"""
struct StrongStrongPICBackendConsistencyContract <: AbstractBackendConsistencyContract
    n_particles::Int
    turns::Int
    grid::Tuple{Int,Int}
    nslices::Int
    deposit_method::Symbol
    luminosity_deposit_method::Union{Nothing,Symbol}
    green_type::Symbol
    green_cache::Bool
    green_cache_min_ratio::Float64
    green_cache_growth::Float64
    batch_mode::Symbol
    interaction_grid::Symbol
    seed::UInt64
    atol::Float64
    rtol::Float64
    luminosity_rtol::Float64
    # The beams' coordinate type, and so the solver's (the owner's answer 4c).
    beam_precision::DataType
end

# The keyword defaults, one per field in field order (`_contract_from_keywords`
# checks the correspondence); a `Base.@kwdef` until plan step 5, which needed
# the keyword door to refuse the removed spellings by name.
const _PIC_BACKEND_CONTRACT_DEFAULTS = (
    n_particles=1024, turns=2, grid=(32, 32), nslices=3, deposit_method=:CIC,
    luminosity_deposit_method=nothing, green_type=:integrated, green_cache=true,
    green_cache_min_ratio=0.50, green_cache_growth=0.25, batch_mode=:wavefront,
    interaction_grid=:slice_pair,
    seed=UInt64(123456789), atol=1e-10, rtol=1e-10, luminosity_rtol=1e-10,
    beam_precision=Float64)

# The precisions the PIC backend contract validates (`beam_precision`).
const _PIC_CONTRACT_BEAM_PRECISIONS = (Float64, Float32)

"""
    _contract_from_keywords(C, defaults, kwargs) -> C

The keyword constructor of a contract whose keyword defaults are the
NamedTuple `defaults` (one entry per field of `C`, in field order, checked):
the removed option spellings of `C` (`_REMOVED_OPTION_SPELLINGS`) refused by
name with their replacement, any other unknown keyword refused naming the
fields, a `Bool` field given a non-`Bool` refused by name (a typed field
converts `1` to `true` silently), then `C` built from the defaults merged with
the keywords.
"""
function _contract_from_keywords(::Type{C}, defaults::NamedTuple, kwargs) where {C}
    owner = nameof(C)
    keys(defaults) == fieldnames(C) || throw(ArgumentError(
        "_contract_from_keywords: the defaults of $(owner) name $(keys(defaults)), not its fields $(fieldnames(C))"))
    _refuse_removed_option_spellings(owner, kwargs; source=String(owner))
    _refuse_unknown_keywords(Base.structdiff(values(kwargs), defaults); source=String(owner), known=fieldnames(C))
    given = merge(defaults, values(kwargs))
    for f in fieldnames(C)
        fieldtype(C, f) === Bool && _require_bool(owner, f, given[f])
    end
    return C((given[f] for f in fieldnames(C))...)
end

StrongStrongPICBackendConsistencyContract(; kwargs...) =
    _contract_from_keywords(StrongStrongPICBackendConsistencyContract, _PIC_BACKEND_CONTRACT_DEFAULTS, kwargs)

"""
    StrongStrongPICMultiProcessConsistencyContract(; n_particles=1024, turns=2,
        grid=(32, 32), nslices=3, deposit_method=:CIC, green_type=:integrated,
        green_cache=true,
        ranks=(1, 2), threads_per_rank=1, shard=:chunk_aligned, mpiexec=nothing,
        timeout=1800, atol=1e-18, rtol=1e-11, luminosity_rtol=1e-12, cuda=true,
        seed=123456789)

The three-way consistency statement for the PIC collide (multi-process step
4c): CPU against MPI at every rank count in `ranks`, and -- when `cuda` -- CPU
against CUDA through `StrongStrongPICBackendConsistencyContract` on the same
beams and solver, so MPI against CUDA follows by composition (the metrics
carry the triangle bound). The claim per leg:

- **one rank under MPI reproduces the CPU policy bit for bit** -- coordinates
  of both beams and the whole luminosity series compared with `==`;
- **more ranks agree at the parity class** -- under the slice-aligned
  collide (step 4d) a slice's deposits are folded over the ranks of its
  group in a fixed order and the luminosity over pairs in pair order, so a
  divided grid differs from the undivided one by accumulation order (with
  `P <= nslices` a whole slice deposits in the serial member order and the
  class shrinks); `rtol`/`atol` on the coordinates pointwise through
  `_contract_coordinate_metrics`, `luminosity_rtol` on every turn. Measured
  on the defaults under the slice-aligned collide (2026-09-05): 2, 4 and 8
  ranks differ from the CPU by at most 5.8e-17 absolute, 0.12 of the default
  1e-11 pointwise allowance, and 1.9e-15 relative on the luminosity -- the
  same class at every rank count (4c's chunk layout measured 5.5e-17,
  2.3e-15 against the beam scale, 1.6e-15). The pointwise ratio is the
  criterion, the global one the number to read; both are in the metrics per
  rank count;
- **CPU against CUDA** at that contract's own tolerance.

`shard` is the `MultiProcessExecutionPolicy(; shard)` rule the children run
under, `:chunk_aligned` (the default) or `:balanced`; any other value fails the
contract by name before a process is launched. Under `:chunk_aligned` a rank
count in `ranks` that does not divide the `_REDUCTION_CHUNKS` (64) reduction
chunks is refused the same way, as the policy itself would refuse it; under
`:balanced` any positive rank count is accepted, and where the count does not
divide the chunks the ranks hold equal contiguous particle ranges and the
cross-rank folds sum the ranks' partials in rank order. The claim is the same
under both rules, because it was never cross-rank bit identity for more than
one rank: one rank is the CPU policy bit for bit under either rule (64 % 1 ==
0, so the aligned rule is in force), and more ranks agree at the stated
tolerances, which already cover the rank-ordered fold of a balanced shard (the
CPU/CUDA parity class; 2026-11-23). Each child records the rule its
communicator ran under and the rule in force (`MultiProcessContext.shard`,
`.chunk_aligned`): a leg whose recorded rule is not the requested one fails,
and the metrics carry the request as `shard` and the rule in force per rank
count as `mpi_<P>_chunk_aligned`.

The MPI legs run in launched subprocesses, because a rank count is a property
of a launched process: `mpiexec` is the launcher command (`MPICH_jll.mpiexec()`
in the suite), each child is `src/contracts/mpi_pic_consistency_child.jl` under
the CURRENT project and load path -- an environment that carries `MPI`, or the
child cannot load the extension and the leg fails with its output -- and each
child writes the beams gathered onto rank 0 and the luminosity series to a file
this process reads. With `mpiexec = nothing` the result is `:skipped`, naming
what was not exercised; an unrun leg is never reported as a pass. A child that
blocks is killed after `timeout` seconds -- SIGKILL to the launcher and its
ranks, never SIGTERM (`_wait_or_kill`) -- and reported as a failure.

Which fields reach the legs is DERIVED, not listed (2026-10-18 audit, F-53):
every field not in `_MPI_PIC_CONTRACT_OWN_FIELDS` (the launch and tolerance
fields this contract keeps for itself) is forwarded to the CPU reference, to
the child's command line and to the CUDA leg's
`StrongStrongPICBackendConsistencyContract`, and must be a field of that
contract (`_mpi_pic_contract_forwarded` refuses one that is not, by name).
`green_type` joined both contracts that way in the 2026-10-20 fix batch.
"""
struct StrongStrongPICMultiProcessConsistencyContract <: AbstractBackendConsistencyContract
    n_particles::Int
    turns::Int
    grid::Tuple{Int,Int}
    nslices::Int
    deposit_method::Symbol
    green_type::Symbol
    green_cache::Bool
    ranks::Tuple{Vararg{Int}}
    threads_per_rank::Int
    shard::Symbol
    mpiexec::Union{Nothing,Cmd,String}
    timeout::Float64
    atol::Float64
    rtol::Float64
    luminosity_rtol::Float64
    cuda::Bool
    seed::UInt64
end

# The keyword defaults, one per field in field order (`_contract_from_keywords`).
const _PIC_MULTI_PROCESS_CONTRACT_DEFAULTS = (
    n_particles=1024, turns=2, grid=(32, 32), nslices=3, deposit_method=:CIC,
    green_type=:integrated, green_cache=true, ranks=(1, 2), threads_per_rank=1,
    shard=:chunk_aligned, mpiexec=nothing, timeout=1800.0, atol=1e-18, rtol=1e-11,
    luminosity_rtol=1e-12, cuda=true, seed=UInt64(123456789))

StrongStrongPICMultiProcessConsistencyContract(; kwargs...) =
    _contract_from_keywords(StrongStrongPICMultiProcessConsistencyContract,
                            _PIC_MULTI_PROCESS_CONTRACT_DEFAULTS, kwargs)

# The spellings the `green_cache` switch removed (owner decision 19), refused by
# name by both PIC consistency contracts, as by the solvers
# (`_GREEN_CACHE_REMOVED_SPELLINGS`, src/knowledge/Knowledge.jl):
# the backend contract takes the cache's two knobs, the multi-process contract
# only the switch.
for row in _GREEN_CACHE_REMOVED_SPELLINGS
    _register_removed_option_spelling!(:StrongStrongPICBackendConsistencyContract, row.key,
                                       row.replacement; value=row.value)
    row.key === :green_cache && _register_removed_option_spelling!(
        :StrongStrongPICMultiProcessConsistencyContract, row.key, row.replacement; value=row.value)
end

"""
    PublicConfigurationEffectivenessContract(; n_particles=256,
        cuda_threads=128, cuda_blocks=3, cuda_pic_threads=64)

Verify that public execution configuration reaches actual runtime consumers.
The contract checks CPU logical-worker receipts, explicit and automatic fused
CUDA launch receipts, policy/storage mismatch rejection before mutation, and
all CUDA PIC launch-family overrides. Execution-geometry changes must preserve
the deterministic fused tracking result.

`cuda_threads` is the generic CUDA thread count of the policies the contract
installs; `cuda_pic_threads` is the per-family override it requests through
`CUDAPICLaunchConfig` for every family of `_CUDA_PIC_LAUNCH_FAMILIES`. The two
MUST differ (both powers of two, the luminosity family's requirement), and
the contract refuses to run otherwise: the launch-family check reads the
`:cuda_pic_launch` receipts and requires every family to carry
`cuda_pic_threads`, then runs the same task with no override and requires
every family to carry `cuda_threads` (the fallback, observed). Until the
2026-10-20 fix batch both numbers were `cuda_threads`, so a consumer that
dropped the override and inherited the policy's count read exactly what the
override asked for and the check could not fail (2026-10-18 audit, F-10).

The output boundary is checked for coverage, not only for gaps: the schema
owners are derived (`RunArtifact`, the two task kinds and every concrete
`AbstractBeamObserver`), `metrics[:output_receipt_pairs_checked]` counts the
(owner, option) pairs whose declared consumer is an output receipt, and a run
that checked none fails (F-52).

Beam initialization is checked on both available backends. The five bounded
initialization options must reach their declared receipts and change the
coordinates as specified: uniform draws stay inside their box,
moving either bound changes the affine image of the same draws, and Cartesian
grids agree with independently enumerated point products. The Gaussian class
(`beta`, `alpha`, `emit`, `cutoff`) and the RNG class (`rng_id`, `rng`) are
judged on the Gaussian draw against the decoupled normal form and the counter
stream's own draws, and the explicit `rng` by reproducibility (plan step 5b).
Coverage is derived from `beam_initialization_option_schema()` and a missing
probe fails.

If CUDA is unavailable, CPU/schema checks run and the overall result is
`status=:skipped`; an unavailable CUDA check is never reported as passed. The
same holds for the logical-worker invariance comparison: on a single-threaded
Julia it cannot run, so the result is `status=:skipped` naming it (until the
2026-10-20 fix batch a `-t1` run was `:passed` with `cpu_worker_effective =
:not_measured`; F-47).
"""
Base.@kwdef struct PublicConfigurationEffectivenessContract <: AbstractImplementationContract
    n_particles::Int = 256
    cuda_threads::Int = 128
    cuda_blocks::Int = 3
    cuda_pic_threads::Int = 64
end

"""
    KnobEffectivenessContract(; n_particles=64)

Verify that knob control reaches its runtime consumer (`compile_runtime` via
`resolve_knobs`): a knob-expression element parameter produces identical
tracking to the directly-parameterized element; assigning an independent input
(through the `knobs` namespace) recompiles the *same task object* through the
knob-epoch cache invalidation; binding a knob to an element *after
construction* (`spec.zeta1 = @knob_expr(...)`) reaches an already-built task
through the spec-epoch cache invalidation; a `:knob_resolution` audit receipt
is emitted; and the definition-time guards fire (unset knob evaluation,
dependency cycles, and assigning a dependent knob are all rejected). Uses a
private `__knob_contract__` namespace and removes it afterwards.
"""
Base.@kwdef struct KnobEffectivenessContract <: AbstractImplementationContract
    n_particles::Int = 64
end

"""
    validate(contract, args...; kwargs...)

Run a validation contract against the supplied objects. Concrete contracts should
extend this method and return `ContractResult`.
"""
function validate(contract::AbstractContract, args...; kwargs...)
    _reject_unknown_validate_kwargs(contract, kwargs)
    return ContractResult(false,
        "No validation implementation registered for $(nameof(typeof(contract))).")
end

"""
    _reject_unknown_validate_kwargs(contract, kwargs)

Refuse keyword arguments no `validate` method reads.

Every `validate` signature is `(contract; kwargs...)` and no body has ever read
`kwargs`, so a misspelled or invented keyword was silently accepted and dropped
-- `validate(SymplecticityContract(); tolerance=1e-30, this_kwarg_does_not_exist=42)`
returned a result byte-identical to the no-keyword call (2026-08-05_b audit,
U4-13). That is the unknown-keyword family, inside the file whose job is to catch
it, and the contracts themselves assert the opposite for everyone else:
`PublicConfigurationEffectivenessContract` FAILS if `Beam` silently ignores an
unknown keyword. Contract structs are `Base.@kwdef` and already `MethodError`;
only this entry point was permissive.

Tuning belongs in the contract's own fields, which is why nothing reads kwargs.
"""
function _reject_unknown_validate_kwargs(contract, kwargs)
    isempty(kwargs) && return nothing
    names = join(sort!(collect(String.(keys(kwargs)))), ", ")
    throw(ArgumentError(
        "validate($(nameof(typeof(contract)))) does not accept keyword arguments; " *
        "got $(names). Contract settings are fields: construct the contract with " *
        "them, e.g. $(nameof(typeof(contract)))(; ...)."))
end


description(::Type{ElementTrackingBackendConsistencyContract}) =
    "Checks coordinate consistency for the same tracking line across two execution backends."

description(::Type{StrongStrongGaussianBackendConsistencyContract}) =
    "Checks strong-strong soft-Gaussian coordinates and luminosity across CPU and CUDA."

description(::Type{StrongStrongPICBackendConsistencyContract}) =
    "Checks strong-strong PIC coordinates, luminosity, and cache history across CPU and CUDA."

description(::Type{PublicConfigurationEffectivenessContract}) =
    "Checks that public configuration values reach their declared runtime consumers."

description(::Type{KnobEffectivenessContract}) =
    "Checks that knob expressions reach compiled runtime elements and that knob changes recompile them."

function validate(contract::KnobEffectivenessContract; kwargs...)
    _reject_unknown_validate_kwargs(contract, kwargs)
    metrics = Dict{Symbol,Any}()
    contract_paths = (
        Symbol("__knob_contract__.current"), Symbol("__knob_contract__.transfer"),
        Symbol("__knob_contract__.brho"), Symbol("__knob_contract__.k1"),
        Symbol("__knob_contract__.unset"),
    )
    try
        @knob __knob_contract__.current = 1000.0
        @knob __knob_contract__.transfer = 0.05
        @knob __knob_contract__.brho = 81.1
        @knob __knob_contract__.k1 =
            __knob_contract__.current * __knob_contract__.transfer / __knob_contract__.brho
        expected(current) = current * 0.05 / 81.1

        base = _contract_default_initial_rep(contract.n_particles, Float64)
        policy = CPUThreadsExecutionPolicy(threads=1)
        # The flexible form requires every parameter the runtime constructor
        # reads, exactly as the element's construction_help documents.
        knob_spec = ElementSpec{:crab_dispersion}(;
            zeta1=@knob_expr(__knob_contract__.k1),
            zeta2=0.0, zeta3=0.0, zeta4=0.0,
            tracking_method=Symplectic6DMap())
        knob_task = TrackingTask((knob_spec,); policy=policy)
        run_knob!() = begin
            rep = _contract_rep_for_backend(base, CPUThreadsBackend)
            execute!(knob_task, rep; turns=1)
            rep
        end
        run_reference!(zeta1) = begin
            rep = _contract_rep_for_backend(base, CPUThreadsBackend)
            execute!(TrackingTask((CrabDispersionSpec{Float64}(zeta1=zeta1),);
                                  policy=policy), rep; turns=1)
            rep
        end

        audit = ExecutionAudit()
        local rep_initial
        with_execution_audit(audit) do
            rep_initial = run_knob!()
        end
        initial = _contract_coordinate_metrics(rep_initial, run_reference!(expected(1000.0)), 0.0, 0.0)
        receipt_emitted = any(r -> r.consumer === :knob_resolution, execution_receipts(audit))

        knobs.__knob_contract__.current = 400.0   # namespace assignment => set_knob!
        updated = _contract_coordinate_metrics(run_knob!(), run_reference!(expected(400.0)), 0.0, 0.0)

        # Post-construction binding: a task built from a plainly-parameterized
        # spec picks up a knob bound afterwards via property assignment (the
        # spec epoch recompiles its runtime line at the next execute!).
        bind_spec = ElementSpec{:crab_dispersion}(;
            zeta1=0.0, zeta2=0.0, zeta3=0.0, zeta4=0.0,
            tracking_method=Symplectic6DMap())
        bind_task = TrackingTask((bind_spec,); policy=policy)
        rep_bind0 = _contract_rep_for_backend(base, CPUThreadsBackend)
        execute!(bind_task, rep_bind0; turns=1)
        bind_spec.zeta1 = @knob_expr(__knob_contract__.k1)
        rep_bind = _contract_rep_for_backend(base, CPUThreadsBackend)
        execute!(bind_task, rep_bind; turns=1)
        bound = _contract_coordinate_metrics(rep_bind, run_reference!(expected(400.0)), 0.0, 0.0)

        # The unset-knob guard, by ITS message. Every parameter the runtime
        # constructor reads is supplied, so the only thing that can refuse is
        # the knob: this probe used to pass `zeta1` alone and accept any
        # ArgumentError, and was sound only because the knob guard fired before
        # the missing `zeta2` did -- which was a raw `KeyError` then and is an
        # `ArgumentError` naming the parameter since the 2026-10-20 fix batch
        # (2026-10-18 audit, F-55), so the decoy would have satisfied it.
        unset_rejected = try
            @knob __knob_contract__.unset
            compile_runtime(ElementSpec{:crab_dispersion}(;
                zeta1=@knob_expr(__knob_contract__.unset),
                zeta2=0.0, zeta3=0.0, zeta4=0.0,
                tracking_method=Symplectic6DMap()))
            false
        catch err
            err isa ArgumentError && occursin("has no value", sprint(showerror, err))
        end
        cycle_rejected = try
            _knob_define!(Symbol("__knob_contract__.brho"),
                          Meta.parse("__knob_contract__.k1 * 2.0"))
            false
        catch err
            err isa ArgumentError
        end
        dependent_set_rejected = try
            set_knob!("__knob_contract__.k1", 1.0)
            false
        catch err
            err isa ArgumentError
        end

        metrics[:initial_max_abs_error] = initial[:max_abs_error]
        metrics[:updated_max_abs_error] = updated[:max_abs_error]
        metrics[:post_bind_max_abs_error] = bound[:max_abs_error]
        metrics[:knob_resolution_receipt] = receipt_emitted
        metrics[:unset_rejected] = unset_rejected
        metrics[:cycle_rejected] = cycle_rejected
        metrics[:dependent_set_rejected] = dependent_set_rejected
        metrics[:n_particles] = contract.n_particles

        ok = initial[:max_abs_error] == 0.0 && updated[:max_abs_error] == 0.0 &&
             bound[:max_abs_error] == 0.0 &&
             receipt_emitted && unset_rejected && cycle_rejected && dependent_set_rejected
        message = ok ?
            "Knob expressions reach compiled runtime elements, knob changes and post-construction bindings recompile them, and definition-time guards fire." :
            "Knob control did not reach its runtime consumer or a definition-time guard failed."
        return ContractResult(ok, message;
                              residual=max(initial[:max_abs_error], updated[:max_abs_error],
                                           bound[:max_abs_error]),
                              metrics=metrics)
    finally
        for path in contract_paths
            _forget_knob!(path)
        end
    end
end

"""
    _output_receipt_gaps(receipts, schemas) -> Vector{String}

The output boundary's option-to-receipt pairing, DERIVED from the metadata and
checked against recorded receipts (2026-10-16 fix batch; neighbour audit S4-1,
S4-3, S4-10). `schemas` pairs each schema owner's type name with its schema
(`:RunArtifact => run_artifact_option_schema()`, `:TrackingTask =>
tracking_task_option_schema()`, `:MomentObserver =>
observer_option_schema(MomentObserver)`, ...). The OUTPUT consumers are the
consumers named by every option of category `:output` across `schemas`; every
option -- of any category -- whose consumer is one of them must be carried by
that consumer's receipts belonging to its owner: at least one such receipt
recorded, and every one of them carrying a field named after the option. A
receipt belongs to an owner when it carries no `observer` field (the task and
artifact receipts) or when its `observer` field is the owner's name (the
probes share the `:observer_output` consumer and each carries its own
options). Each miss is one line naming the owner, the option, the consumer
and what is missing; an empty vector is the pass. Options whose consumer is
not an output receipt are outside this check: the BPM's reading terms
(`:bpm_reading`, recorded per reading since 2026-10-21, F-90) are paired with
their receipt and their `/bpm` attributes by the suite's own derived check
("The BPM device model is on record ..."), the rest belong to the
schema-driven sweep of `docs/todo.md` row 28.
"""
function _output_receipt_gaps(receipts, schemas)
    consumers = Set{Symbol}()
    for (_, schema) in schemas, meta in schema
        meta.category === :output && push!(consumers, meta.consumer)
    end
    gaps = String[]
    for (owner, schema) in schemas
        for (option, meta) in pairs(schema)
            meta.consumer in consumers || continue
            mine = [r for r in receipts if r.consumer === meta.consumer &&
                    (!haskey(r.values, :observer) || r.values.observer === owner)]
            if isempty(mine)
                push!(gaps, "$(owner).$(option): no $(meta.consumer) receipt was recorded")
            elseif !all(r -> haskey(r.values, option), mine)
                push!(gaps, "$(owner).$(option): the $(meta.consumer) receipt carries no " *
                            "field named $(option) (fields: " *
                            join(string.(propertynames(first(mine).values)), ", ") * ")")
            end
        end
    end
    return gaps
end

"""
    _output_receipt_pairs(schemas) -> Int

How many (owner, option) pairs [`_output_receipt_gaps`](@ref) judges on
`schemas`: the options, of any category, whose declared consumer is one of the
consumers the `:output`-category options name. The gap check returns only
what it found wrong, so an empty gap list was the same pass whether every
option was carried or no schema option declared `:output` at all and nothing
was checked (2026-10-18 audit, F-52); the public-configuration contract
publishes this count and fails when it is zero.
"""
function _output_receipt_pairs(schemas)
    consumers = Set{Symbol}()
    for (_, schema) in schemas, meta in schema
        meta.category === :output && push!(consumers, meta.consumer)
    end
    return sum(count(meta -> meta.consumer in consumers, schema) for (_, schema) in schemas; init=0)
end

"""Run one Beam constructor while retaining both its coordinates and receipts.

The two injected functions are internal test seams: a deliberately corrupted
constructor or dropped receipt must fail the effectiveness judgment, even if
the other half is still correct. They are not public configuration options.
"""
function _beam_initialization_observation(constructor, backend, args, kwargs,
                                         receipt_transform)
    beam_ref = Ref{Any}()
    audit = with_execution_audit() do
        beam_ref[] = constructor(args...; kwargs...)
    end
    beam = beam_ref[]
    beam isa Beam{backend} || throw(ArgumentError(
        "Beam initialization returned storage tagged for a different backend"))
    storage_matches = backend === CPUThreadsBackend ?
        all(a -> a isa Vector{Float64}, coordinate_arrays(beam)) :
        backend === CUDABackend && all(a -> a isa CUDA.CuArray{Float64,1}, coordinate_arrays(beam))
    storage_matches || throw(ArgumentError(
        "Beam initialization coordinates do not use the requested backend and Float64 storage"))
    return (beam=beam, coordinates=map(Array, coordinate_arrays(beam)),
            receipts=receipt_transform(execution_receipts(audit)))
end

"""
    _beam_initialization_effectiveness(backend; constructor=Beam, receipt_transform=identity)

Check the bounded constructor options at their runtime consumer and on the
actual coordinates. The fixture axes use exactly representable binary spacings,
so grid comparisons are exact. The uniform affine comparisons allow 32 ulps
of their coordinate scale for the division used to recover a baseline draw.
The deterministic Cartesian oracle enumerates literal axis values and shares
no range-building or linear-index decoder with the initialization implementation.
"""
function _beam_initialization_effectiveness(backend; constructor=Beam,
                                           receipt_transform=identity)
    metrics = Dict{Symbol,Any}(:backend => backend, :cases_checked => 0,
                              :receipts_checked => 0, :options_checked => Symbol[])
    errors = String[]
    # These are probe owners, not a copy of an implementation enumeration.
    # Their exact set is compared with the public schema in both directions.
    option_probes = (distribution=:uniform, lower=:lower, upper=:upper,
                     grid_size=:grid_size_changed, grid_step=:grid_step_changed,
                     beta=:beta, alpha=:alpha, emit=:emit, cutoff=:cutoff,
                     rng_id=:rng_id, rng=:rng)
    schema = beam_initialization_option_schema()
    if Set(keys(option_probes)) != Set(keys(schema))
        return ContractResult(false,
            "Beam initialization effectiveness probes and schema keys disagree."; metrics=metrics)
    end
    for (name, meta) in pairs(schema)
        (meta.consumer === :beam_initialization && backend in meta.supported_backends) ||
            push!(errors, "Beam.$(name) does not declare the tested initialization consumer/backend")
    end
    isempty(errors) || return ContractResult(false, join(errors, "; "); metrics=metrics)

    lower = (10.0, 20.0, 30.0, 40.0, 50.0, 60.0)
    upper = (12.0, 24.0, 36.0, 48.0, 60.0, 72.0)
    lowered = map(x -> x - 1.0, lower)
    raised = map(x -> x + 1.0, upper)
    grid_lower = (2.0, -1.0, 0.0, 1.0, 3.0, -2.0)
    grid_upper = (4.0, 1.0, 0.0, 1.0, 3.0, -2.0)
    coarse_size = (3, 2, 1, 1, 1, 1)
    fine_size = (5, 2, 1, 1, 1, 1)
    coarse_step = (1.0, 2.0, 0.0, 0.0, 0.0, 0.0)
    fine_step = (0.5, 2.0, 0.0, 0.0, 0.0, 0.0)
    coarse_axes = ([2.0, 3.0, 4.0], [-1.0, 1.0], [0.0], [1.0], [3.0], [-2.0])
    fine_axes = ([2.0, 2.5, 3.0, 3.5, 4.0], [-1.0, 1.0], [0.0], [1.0], [3.0], [-2.0])
    # Ask the registry, rather than assuming that a high literal is unclaimed.
    rid = _unheld_rng_id(next_rng_id!(consumer=:beam) + 1_000_000)
    cases = (
        (name=:uniform, args=(512, backend),
         kwargs=(distribution=:uniform, lower=lower, upper=upper, rng_id=rid),
         distribution=:uniform, lower=lower, upper=upper,
         grid_size=nothing, grid_step=nothing, axes=nothing),
        (name=:lower, args=(512, backend),
         kwargs=(distribution=:uniform, lower=lowered, upper=upper, rng_id=rid),
         distribution=:uniform, lower=lowered, upper=upper,
         grid_size=nothing, grid_step=nothing, axes=nothing),
        (name=:upper, args=(512, backend),
         kwargs=(distribution=:uniform, lower=lower, upper=raised, rng_id=rid),
         distribution=:uniform, lower=lower, upper=raised,
         grid_size=nothing, grid_step=nothing, axes=nothing),
        (name=:grid_size, args=(backend,),
         kwargs=(distribution=:grid, lower=grid_lower, upper=grid_upper, grid_size=coarse_size),
         distribution=:grid, lower=grid_lower, upper=grid_upper,
         grid_size=coarse_size, grid_step=coarse_step, axes=coarse_axes),
        (name=:grid_size_changed, args=(backend,),
         kwargs=(distribution=:grid, lower=grid_lower, upper=grid_upper, grid_size=fine_size),
         distribution=:grid, lower=grid_lower, upper=grid_upper,
         grid_size=fine_size, grid_step=fine_step, axes=fine_axes),
        (name=:grid_step, args=(backend,),
         kwargs=(distribution=:grid, lower=grid_lower, upper=grid_upper, grid_step=coarse_step),
         distribution=:grid, lower=grid_lower, upper=grid_upper,
         grid_size=coarse_size, grid_step=coarse_step, axes=coarse_axes),
        (name=:grid_step_changed, args=(backend,),
         kwargs=(distribution=:grid, lower=grid_lower, upper=grid_upper, grid_step=fine_step),
         distribution=:grid, lower=grid_lower, upper=grid_upper,
         grid_size=fine_size, grid_step=fine_step, axes=fine_axes),
    )
    observations = Dict{Symbol,Any}()
    for fixture in cases
        try
            observation = _beam_initialization_observation(constructor, backend,
                fixture.args, fixture.kwargs, receipt_transform)
            observations[fixture.name] = observation
            expected_count = fixture.axes === nothing ? first(fixture.args) :
                             prod(length.(fixture.axes))
            all(a -> length(a) == expected_count && all(isfinite, a),
                observation.coordinates) || push!(errors,
                "$(fixture.name): coordinate count or finiteness disagrees with the constructor request")
            _beam_scalars(observation.beam).npart == expected_count || push!(errors,
                "$(fixture.name): the default physical population differs from the global macroparticle count")
            receipts = filter(r -> r.consumer === :beam_initialization, observation.receipts)
            if length(receipts) != 1
                push!(errors, "$(fixture.name): expected exactly one beam_initialization receipt")
            else
                receipt = only(receipts)
                receipt.backend === backend || push!(errors,
                    "$(fixture.name): initialization receipt names the wrong backend")
                uniform = fixture.distribution === :uniform
                # the Gaussian class is inactive on both bounded forms, the RNG class on :grid
                expected = (distribution=fixture.distribution, lower=fixture.lower,
                            upper=fixture.upper, grid_size=fixture.grid_size,
                            grid_step=fixture.grid_step, n_macro=expected_count,
                            coordinate_type=Float64,
                            requested_grid_size=get(fixture.kwargs, :grid_size, nothing),
                            requested_grid_step=get(fixture.kwargs, :grid_step, nothing),
                            beta=nothing, alpha=nothing, emit=nothing, cutoff=nothing,
                            rng_id=uniform ? UInt64(rid) : nothing,
                            requested_rng_id=uniform ? rid : nothing, rng=nothing)
                for (name, value) in pairs(expected)
                    (haskey(receipt.values, name) && isequal(receipt.values[name], value)) ||
                        push!(errors, "$(fixture.name): initialization receipt did not resolve $(name)")
                end
                metrics[:receipts_checked] += 1
            end
            if fixture.axes === nothing
                for dim in 1:6
                    values = observation.coordinates[dim]
                    all(x -> fixture.lower[dim] <= x <= fixture.upper[dim], values) ||
                        push!(errors, "$(fixture.name): coordinate $(dim) left its uniform bounds")
                    length(unique(values)) > 1 || push!(errors,
                        "$(fixture.name): coordinate $(dim) did not sample the nonconstant interval")
                end
            else
                points = vec(collect(Iterators.product(fixture.axes...)))
                for dim in 1:6
                    observation.coordinates[dim] == [p[dim] for p in points] ||
                        push!(errors, "$(fixture.name): coordinate $(dim) differs from the Cartesian-product oracle")
                end
            end
            metrics[:cases_checked] += 1
        catch err
            push!(errors, "$(fixture.name): initialization probe failed: $(sprint(showerror, err))")
        end
    end
    # The SAME stream must move affinely when just one bound changes. Both
    # bounds use intervals well away from zero, so a Gaussian/default route,
    # ignored bound, or sample standardization cannot satisfy these witnesses.
    if all(name -> haskey(observations, name), (:uniform, :lower, :upper))
        reference = observations[:uniform].coordinates
        for name in (:lower, :upper)
            candidate = observations[name].coordinates
            destination_lower = name === :lower ? lowered : lower
            destination_upper = name === :upper ? raised : upper
            for dim in 1:6
                normalized = (reference[dim] .- lower[dim]) ./ (upper[dim] - lower[dim])
                expected = destination_lower[dim] .+
                           (destination_upper[dim] - destination_lower[dim]) .* normalized
                tolerance = 32eps(Float64) * max(1.0, abs(destination_lower[dim]), abs(destination_upper[dim]))
                (length(candidate[dim]) == length(expected) &&
                 all(isapprox.(candidate[dim], expected; atol=tolerance, rtol=0))) ||
                    push!(errors, "$(name): changing the bound did not apply the same uniform draws affinely")
                candidate[dim] != reference[dim] || push!(errors,
                    "$(name): the non-default bound was ineffective on coordinate $(dim)")
            end
        end
    end
    _beam_gaussian_class_effectiveness!(observations, errors, metrics, constructor, backend,
                                        receipt_transform, schema, rid)
    metrics[:options_checked] = [name for (name, fixture) in pairs(option_probes)
                                 if haskey(observations, fixture)]
    metrics[:errors] = errors
    return ContractResult(isempty(errors), isempty(errors) ?
        "Beam initialization options reached their consumers and generated the requested coordinates." :
        join(errors, "; "); metrics=metrics)
end

"""
The Gaussian class (`beta`, `alpha`, `emit`, `cutoff`) and the RNG class
(`rng_id`, `rng`) of `beam_initialization_option_schema` at their consumer,
the Gaussian draw (plan step 5b, the owner's answer 3 of 2026-12-06). Each
probe changes one option from a baseline on one counter stream and is judged
on the coordinates by an oracle written from the decoupled normal form, not
from the implementation: with unit sizes `x = u`, `px = (u' - alpha u) / beta`;
with `emit` and `beta = 1`, `(x, px) = sqrt(emit) (u, u')`; `(u, u')` the
standardized draws, which the oracle re-derives from the counter RNG
(`octopus_normal` on the stream, clipped at the cutoff, standardized with the
population mean and variance) for the baseline, the cutoff and the stream
probes. Tolerance: 16 eps relative to the coordinate's scale (the oracle's sums
may round in another order; the twins are a handful of operations). The
explicit `rng` is judged by reproducibility (a second generator of one seed
draws the same beam, the counter baseline another) and by standardization
(|mean| and |variance - 1| at most 1e-12). Every receipt field of the two
classes is compared with the request, or with the schema default where the
case leaves the option out.
"""
function _beam_gaussian_class_effectiveness!(observations, errors, metrics, constructor, backend,
                                             receipt_transform, schema, rid)
    n = 512
    rid2 = _unheld_rng_id(rid + 1)
    seed, method = global_rng_seed(), global_rng_method_code()
    rng_seed = 20261206
    beta = (4.0, 0.25, 2.0); alpha = (0.5, -0.25, 0.125); emit = (4.0e-6, 2.5e-7, 1.0e-3)
    cases = (
        (name=:gaussian, kwargs=(rng_id=rid,)),
        (name=:beta, kwargs=(beta=beta, rng_id=rid)),
        (name=:alpha, kwargs=(alpha=alpha, rng_id=rid)),
        (name=:emit, kwargs=(emit=emit, rng_id=rid)),
        (name=:cutoff, kwargs=(cutoff=1.5, rng_id=rid)),
        (name=:rng_id, kwargs=(rng_id=rid2,)),
        (name=:rng, kwargs=(rng=MersenneTwister(rng_seed),)),
        (name=:rng_repeat, kwargs=(rng=MersenneTwister(rng_seed),)),
    )
    # the standardized counter draws of one stream, re-derived: clip, then population mean and variance
    function oracle_draws(stream, cutoff)
        return ntuple(6) do dim
            raw = [clamp(octopus_normal(seed, method, 0, stream, i, dim, Float64), -cutoff, cutoff) for i in 1:n]
            centred = raw .- sum(raw) / n
            centred ./ sqrt(sum(abs2, centred) / n)
        end
    end
    near(a, b) = length(a) == length(b) &&
                 all(abs(x - y) <= 16eps(Float64) * max(1.0, maximum(abs, b)) for (x, y) in zip(a, b))
    for case in cases
        try
            observation = _beam_initialization_observation(constructor, backend, (n, backend),
                case.kwargs, receipt_transform)
            observations[case.name] = observation
            receipts = filter(r -> r.consumer === :beam_initialization, observation.receipts)
            if length(receipts) != 1
                push!(errors, "$(case.name): expected exactly one beam_initialization receipt")
            else
                receipt = only(receipts)
                kw = case.kwargs
                explicit = haskey(kw, :rng)
                expected = (distribution=:gaussian, n_macro=n, coordinate_type=Float64,
                            beta=haskey(kw, :beta) ? kw.beta : schema.beta.default,
                            alpha=haskey(kw, :alpha) ? kw.alpha : schema.alpha.default,
                            emit=haskey(kw, :emit) ? kw.emit : schema.emit.default,
                            cutoff=Float64(haskey(kw, :cutoff) ? kw.cutoff : schema.cutoff.default),
                            rng_id=explicit ? nothing : UInt64(kw.rng_id),
                            requested_rng_id=haskey(kw, :rng_id) ? kw.rng_id : schema.rng_id.default,
                            rng=_beam_rng_receipt(explicit ? kw.rng : schema.rng.default))
                for (name, value) in pairs(expected)
                    (haskey(receipt.values, name) && isequal(receipt.values[name], value)) ||
                        push!(errors, "$(case.name): initialization receipt did not resolve $(name)")
                end
                metrics[:receipts_checked] += 1
            end
            all(a -> length(a) == n && all(isfinite, a), observation.coordinates) ||
                push!(errors, "$(case.name): coordinate count or finiteness disagrees with the constructor request")
            metrics[:cases_checked] += 1
        catch err
            push!(errors, "$(case.name): initialization probe failed: $(sprint(showerror, err))")
        end
    end
    have(names...) = all(name -> haskey(observations, name), names)
    have(:gaussian) || return nothing
    base = observations[:gaussian].coordinates
    expected_base = oracle_draws(rid, 5.0)
    all(d -> near(base[d], expected_base[d]), 1:6) || push!(errors,
        "gaussian: the baseline coordinates are not the standardized counter draw of its stream")
    for p in 1:3
        u, v = base[2p - 1], base[2p]
        if have(:beta)
            b = observations[:beta].coordinates
            (near(b[2p - 1], u) && near(b[2p], v ./ beta[p])) || push!(errors,
                "beta: plane $(p) coordinates are not px = u' / beta at unit size")
            b[2p] != v || push!(errors, "beta: the non-default beta was ineffective on plane $(p)")
        end
        if have(:alpha)
            a = observations[:alpha].coordinates
            (near(a[2p - 1], u) && near(a[2p], v .- alpha[p] .* u)) || push!(errors,
                "alpha: plane $(p) coordinates are not px = u' - alpha u at unit size")
            a[2p] != v || push!(errors, "alpha: the non-default alpha was ineffective on plane $(p)")
        end
        if have(:emit)
            e = observations[:emit].coordinates
            (near(e[2p - 1], sqrt(emit[p]) .* u) && near(e[2p], sqrt(emit[p]) .* v)) || push!(errors,
                "emit: plane $(p) coordinates are not sqrt(emit) times the unit draw at beta = 1")
            e[2p - 1] != u || push!(errors, "emit: the non-default emit was ineffective on plane $(p)")
        end
    end
    if have(:cutoff)
        c = observations[:cutoff].coordinates
        expected_cut = oracle_draws(rid, 1.5)
        all(d -> near(c[d], expected_cut[d]), 1:6) || push!(errors,
            "cutoff: the coordinates are not the stream's draws clipped at the cutoff and standardized")
        c[1] != base[1] || push!(errors, "cutoff: the non-default cutoff was ineffective")
    end
    if have(:rng_id)
        s2 = observations[:rng_id].coordinates
        expected_stream = oracle_draws(rid2, 5.0)
        all(d -> near(s2[d], expected_stream[d]), 1:6) || push!(errors,
            "rng_id: the coordinates are not the standardized counter draw of the requested stream")
        s2[1] != base[1] || push!(errors, "rng_id: another stream drew the same coordinates")
    end
    if have(:rng, :rng_repeat)
        r = observations[:rng].coordinates; r2 = observations[:rng_repeat].coordinates
        all(d -> near(r[d], r2[d]), 1:6) || push!(errors,
            "rng: two generators of one seed drew different coordinates")
        r[1] != base[1] || push!(errors, "rng: the explicit rng did not draw (the coordinates are the counter baseline's)")
        all(a -> abs(sum(a) / n) <= 1.0e-12 && abs(sum(abs2, a) / n - 1) <= 1.0e-12, r) || push!(errors,
            "rng: the explicit rng's coordinates are not standardized")
    end
    return nothing
end

"""
    _particle_tune_effectiveness(backend; spec_transform=identity,
                                 receipt_transform=identity)

Exercise every nonempty plane subset at the TrackingTask consumer, comparing
six coordinates with independent unit-optics rotations. Two distinct streams
must also change histogram assignments and tracked coordinates. Internal
transforms provide failing-control seams; these are not public options.
"""
function _particle_tune_effectiveness(backend; spec_transform=identity,
                                      receipt_transform=identity)
    metrics = Dict{Symbol,Any}(:backend => backend, :subsets_checked => 0,
                              :receipts_checked => 0)
    errors = String[]
    n = 4
    initial = ([0.002, 0.003, -0.001, -0.004], [0.001, -0.002, 0.003, 0.001],
               [-0.003, 0.002, 0.004, -0.001], [0.002, 0.001, -0.002, 0.003],
               [0.004, -0.001, 0.002, 0.003], [-0.001, 0.002, 0.001, -0.002])
    base = Phase6DRep(map(copy, initial)...)
    planes = (:nux, :nuy, :nuz)
    nominal = (0.05, 0.07, -0.01)
    phase = map(nu -> 2pi * nu, nominal)
    minimum_movement = Inf
    worst_error = 0.0
    tolerance = 256eps(Float64) * maximum(maximum(abs, a) for a in initial)
    try
        for mask in 1:7
            selected = Tuple(planes[k] for k in 1:3 if !iszero(mask & (1 << (k-1))))
            sources = NamedTuple{selected}(Tuple(
                [0.17 + 0.03k + 0.011i for i in 1:n]
                for k in 1:3 if !iszero(mask & (1 << (k-1)))))
            spec = spec_transform(Linear6DSpec(beta1=(1.0, 1.0, 1.0), dmu=phase,
                                               particle_tunes=sources))
            rep = _contract_rep_for_backend(base, backend)
            audit = with_execution_audit() do
                execute!(TrackingTask((spec,); policy=_contract_policy(backend)), rep; turns=1)
            end
            actual = map(Array, coordinate_arrays(rep))
            receipts = filter(r -> r.consumer === :particle_tune_initialization,
                              receipt_transform(execution_receipts(audit)))
            if length(receipts) != 1
                push!(errors, "mask $(mask): missing unique particle-tune initialization receipt")
            else
                receipt = only(receipts).values
                (Set(receipt.planes) == Set(selected) && receipt.n_local == n &&
                 receipt.global_n == n && receipt.index_offset == 0 && receipt.epoch == 0) ||
                    push!(errors, "mask $(mask): receipt does not describe the consumed tune assignment")
                metrics[:receipts_checked] += 1
            end
            for k in 1:3, i in 1:n
                active = planes[k] in selected
                tune = active ? getproperty(sources, planes[k])[i] : nominal[k]
                c, sn = cos(2pi * tune), sin(2pi * tune)
                x, p = initial[2k-1][i], initial[2k][i]
                expected_x, expected_p = c*x + sn*p, -sn*x + c*p
                worst_error = max(worst_error, abs(actual[2k-1][i]-expected_x),
                                  abs(actual[2k][i]-expected_p))
                if active
                    cn, snn = cos(phase[k]), sin(phase[k])
                    movement = hypot(actual[2k-1][i]-(cn*x+snn*p),
                                     actual[2k][i]-(-snn*x+cn*p))
                    minimum_movement = min(minimum_movement, movement)
                end
            end
            metrics[:subsets_checked] += 1
        end
        worst_error <= tolerance || push!(errors,
            "particle_tunes did not reach every selected plane or changed an omitted plane")
        minimum_movement > 1.0e-5 || push!(errors,
            "an active particle_tunes override did not move the tracked coordinates")

        histogram = TuneHistogram([0.11, 0.18, 0.26], [1.0, 3.0])
        stream_outputs = Any[]
        stream_ids = UInt64[]
        for trial in 1:2
            # The registry query avoids a literal id shared with another suite fixture.
            stream = _unheld_rng_id(_GLOBAL_RNG_ID_COUNTER[] + 1_000_000)
            push!(stream_ids, stream)
            spec = spec_transform(Linear6DSpec(beta1=(1.0, 1.0, 1.0), dmu=phase,
                particle_tunes=(nux=TuneDistribution(histogram),), rng_id=stream))
            rep = _contract_rep_for_backend(base, backend)
            audit = with_execution_audit() do
                execute!(TrackingTask((spec,); policy=_contract_policy(backend)), rep; turns=1)
            end
            push!(stream_outputs, map(Array, coordinate_arrays(rep)))
            receipts = filter(r -> r.consumer === :particle_tune_initialization,
                              receipt_transform(execution_receipts(audit)))
            if length(receipts) != 1
                push!(errors, "stream $(trial): missing unique particle-tune initialization receipt")
            else
                receipt = only(receipts).values
                (receipt.rng_id == stream && receipt.seed == global_rng_seed() &&
                 receipt.rng_method == global_rng_method() && receipt.epoch == 0 &&
                 receipt.n_local == n && receipt.global_n == n) || push!(errors,
                    "rng_id/seed/method did not reach the particle-tune initialization consumer")
                metrics[:receipts_checked] += 1
            end
        end
        stream_movement = maximum(maximum(abs.(stream_outputs[1][k] .- stream_outputs[2][k]))
                                  for k in 1:2)
        stream_movement > 1.0e-8 || push!(errors,
            "distinct particle-tune rng_id values did not change tracked coordinates")
        metrics[:rng_id] = stream_movement
        metrics[:streams] = Tuple(stream_ids)
    catch err
        push!(errors, sprint(showerror, err))
    end
    metrics[:particle_tunes] = minimum_movement
    metrics[:max_coordinate_error] = worst_error
    metrics[:coordinate_tolerance] = tolerance
    return ContractResult(isempty(errors), isempty(errors) ?
        "All seven particle-tune subsets and distinct stochastic streams reached tracking." :
        join(errors, "; "); metrics=metrics)
end

function validate(contract::PublicConfigurationEffectivenessContract; kwargs...)
    _reject_unknown_validate_kwargs(contract, kwargs)
    metrics = Dict{Symbol,Any}()
    # The override and the fallback it would be ignored in favour of must be
    # distinguishable, or the launch-family check below proves nothing (F-10).
    (ispow2(contract.cuda_threads) && ispow2(contract.cuda_pic_threads) &&
     contract.cuda_pic_threads != contract.cuda_threads) || return ContractResult(false,
        "cuda_pic_threads ($(contract.cuda_pic_threads)) must be a power of two different from " *
        "cuda_threads ($(contract.cuda_threads), also a power of two): the launch-family check " *
        "tells an honoured override from the inherited policy count only when the two differ.";
        metrics=metrics)
    # The strong-strong base beams FIRST, before anything auto-assigns a
    # counter-RNG stream (2026-10-18 audit, F-49): they claim `rng_id = 1` and
    # `2` explicitly, and the registry's automatic sequence steps over recorded
    # ids, so the metadata validator's default `BPMObserver()` and the output
    # probe's rules land above them. Built after those, in a fresh process the
    # two claims met auto-assigned holders and drew two registry warnings about
    # the contract's own fixture, while the comment at the output probe
    # described a mitigation the code did not have.
    base_beam1, base_beam2 = _strong_strong_contract_base_beams(
        StrongStrongPICBackendConsistencyContract(n_particles=contract.n_particles,
            turns=2, grid=(16, 16), nslices=3, green_cache=false))
    try
        validate_configuration_metadata()
    catch err
        return ContractResult(false, "configuration metadata validation failed: $(sprint(showerror, err))";
                              metrics=metrics)
    end

    initialization_cpu = _beam_initialization_effectiveness(CPUThreadsBackend)
    description_check = _machine_description_effectiveness()
    metrics[:machine_description] = description_check.metrics
    description_check.passed || return ContractResult(false,
        "Machine-description effectiveness failed: $(description_check.message)"; metrics=metrics)
    translation_check = _madx_translation_effectiveness()
    metrics[:madx_translation] = translation_check.metrics
    translation_check.passed || return ContractResult(false,
        "MAD-X translation effectiveness failed: $(translation_check.message)"; metrics=metrics)
    metrics[:beam_initialization_cpu] = initialization_cpu.metrics
    initialization_cpu.passed || return ContractResult(false,
        "CPU Beam initialization effectiveness failed: $(initialization_cpu.message)"; metrics=metrics)

    tunes_cpu = _particle_tune_effectiveness(CPUThreadsBackend)
    metrics[:particle_tunes_cpu] = tunes_cpu.metrics
    tunes_cpu.passed || return ContractResult(false,
        "CPU particle tune effectiveness failed: $(tunes_cpu.message)"; metrics=metrics)

    base = _contract_default_initial_rep(contract.n_particles, Float64)
    line = (CrabDispersionSpec{Float64}(zeta1=0.02, zeta3=-0.01),)
    worker_sweep = unique((1, min(2, Threads.nthreads(:default)),
                           Threads.nthreads(:default)))
    rep_cpu = nothing
    cpu_receipt_counts = Dict{Int,Int}()
    cpu_coordinate_error = 0.0
    for workers in worker_sweep
        candidate = _contract_rep_for_backend(base, CPUThreadsBackend)
        cpu_audit = ExecutionAudit()
        with_execution_audit(cpu_audit) do
            execute!(TrackingTask(line; policy=CPUThreadsExecutionPolicy(threads=workers)),
                     candidate; turns=2)
        end
        cpu_receipts = filter(r -> r.consumer === :cpu_logical_workers,
                              execution_receipts(cpu_audit))
        effective = !isempty(cpu_receipts) &&
                    all(r -> r.values.workers == workers, cpu_receipts)
        effective || return ContractResult(false,
            "CPUThreadsExecutionPolicy($(workers)) did not reach the logical-worker consumer.";
            metrics=metrics)
        cpu_receipt_counts[workers] = length(cpu_receipts)
        if rep_cpu === nothing
            rep_cpu = candidate
        else
            comparison = _contract_coordinate_metrics(rep_cpu, candidate, 0.0, 0.0)
            cpu_coordinate_error = max(cpu_coordinate_error, comparison[:max_abs_error])
            comparison[:max_abs_error] == 0.0 || return ContractResult(false,
                "CPU logical-worker count changed independent-particle tracking results.";
                residual=comparison[:max_abs_error], metrics=metrics)
        end
    end
    metrics[:cpu_workers_tested] = worker_sweep
    metrics[:cpu_worker_receipts] = cpu_receipt_counts

    # The multi-process policy, in the serial passthrough this process is.
    #
    # Two things must be true and both are OBSERVED, not argued: the composed
    # thread count reaches the same logical-worker consumer the CPU policy
    # reaches (so `threads` is not decoration on the new type), and the rank
    # count in the receipt is the one read FROM the communicator handshake,
    # with the branch that produced it named. Without MPI loaded that branch
    # is the passthrough, which is the honest thing to report -- the MPI
    # branch is exercised where it can be, under a launcher, in the suite's
    # multi-process section.
    mp_workers = first(worker_sweep)
    mp_rep = _contract_rep_for_backend(base, CPUThreadsBackend)
    mp_audit = ExecutionAudit()
    with_execution_audit(mp_audit) do
        execute!(TrackingTask(line;
                              policy=MultiProcessExecutionPolicy(threads=mp_workers)),
                 mp_rep; turns=2)
    end
    mp_receipts = filter(r -> r.consumer === :multi_process_communicator,
                         execution_receipts(mp_audit))
    mp_worker_receipts = filter(r -> r.consumer === :cpu_logical_workers,
                                execution_receipts(mp_audit))
    isempty(mp_receipts) && return ContractResult(false,
        "MultiProcessExecutionPolicy did not reach the communicator consumer.";
        metrics=metrics)
    all(r -> r.values.nranks >= 1 && r.values.rank >= 0 &&
             r.values.threads == mp_workers &&
             r.values.resolved_by in (:serial_passthrough, :mpi_communicator),
        mp_receipts) || return ContractResult(false,
        "MultiProcessExecutionPolicy communicator receipt is malformed.";
        metrics=metrics)
    (!isempty(mp_worker_receipts) &&
     all(r -> r.values.workers == mp_workers, mp_worker_receipts)) ||
        return ContractResult(false,
        "MultiProcessExecutionPolicy($(mp_workers)) did not reach the logical-worker consumer.";
        metrics=metrics)
    mp_comparison = _contract_coordinate_metrics(rep_cpu, mp_rep, 0.0, 0.0)
    mp_comparison[:max_abs_error] == 0.0 || return ContractResult(false,
        "MultiProcessExecutionPolicy changed tracking results against the CPU policy it composes.";
        residual=mp_comparison[:max_abs_error], metrics=metrics)
    metrics[:multi_process_nranks] = first(mp_receipts).values.nranks
    metrics[:multi_process_resolved_by] = first(mp_receipts).values.resolved_by
    metrics[:multi_process_receipts] = length(mp_receipts)
    metrics[:multi_process_coordinate_max_abs_error] = mp_comparison[:max_abs_error]
    # The INVARIANCE comparison needs two worker counts to compare. On a
    # single-threaded Julia the sweep collapses to [1], the comparison branch
    # never runs, `cpu_coordinate_error` keeps its 0.0 initialiser -- and this
    # used to publish `max_abs_error = 0.0` and `effective = true` regardless,
    # i.e. a measurement that was never taken, reported as passed
    # (2026-08-05_b audit, U4-10). Measured at `-t1`: `status = passed`,
    # `cpu_workers_tested = [1]`, error 0.0, effective true. `validate` is
    # public API, and the CI gate's --threads=4 is what kept the suite honest,
    # not the contract.
    # ... and since the 2026-10-20 fix batch the unmeasured comparison reaches
    # the VERDICT: a run that could not compare worker counts ends `:skipped`
    # naming it, never `:passed` (2026-10-18 audit, F-47), exactly as an
    # unavailable CUDA device does below.
    worker_skip = nothing
    if length(worker_sweep) >= 2
        metrics[:cpu_worker_coordinate_max_abs_error] = cpu_coordinate_error
        metrics[:cpu_worker_effective] = true
    else
        metrics[:cpu_worker_coordinate_max_abs_error] = :not_measured
        metrics[:cpu_worker_effective] = :not_measured
        worker_skip =
            "only one logical-worker count is available on this Julia " *
            "(--threads=$(Threads.nthreads(:default))); worker-invariance was " *
            "not compared. Run with at least two threads to measure it."
        metrics[:cpu_worker_invariance_note] = worker_skip
    end

    invalid_rejected = try
        CPUThreadsExecutionPolicy(threads=Threads.nthreads(:default) + 1)
        false
    catch err
        err isa ArgumentError
    end
    metrics[:invalid_cpu_threads_rejected] = invalid_rejected
    invalid_rejected || return ContractResult(false,
        "invalid CPU thread count was not rejected."; metrics=metrics)

    beam_typo_rejected = try
        Beam(4, CPUThreadsExecutionPolicy(threads=1), Float64; typo_option=1)
        false
    catch err
        err isa ArgumentError
    end
    metrics[:unknown_beam_keyword_rejected] = beam_typo_rejected
    beam_typo_rejected || return ContractResult(false,
        "unknown Beam keyword was silently ignored."; metrics=metrics)

    schedule_effective = mktempdir() do dir
        observer = MomentObserver(; name="moments", orders=1)
        scheduled = ScheduledObserver(observer, EveryNSteps(start=0, stop=5, step=2))
        rep = _contract_rep_for_backend(base, CPUThreadsBackend)
        audit = ExecutionAudit()
        with_execution_audit(audit) do
            execute!(TrackingTask((line..., scheduled);
                                  policy=CPUThreadsExecutionPolicy(threads=first(worker_sweep)),
                                  artifact=RunArtifact(joinpath(dir, "run.h5"); capacity=2)),
                     rep; turns=5)
        end
        receipts = execution_receipts(audit)
        schedule_receipts = filter(r -> r.consumer === :hook_schedule, receipts)
        output_receipts = filter(r -> r.consumer === :observer_output &&
                                      r.values.observer === :MomentObserver, receipts)
        active_turns = [r.values.turn for r in schedule_receipts if r.values.active]
        return active_turns == [0, 2, 4] && length(output_receipts) == 3 &&
               all(r -> r.values.capacity == 2, output_receipts)
    end
    metrics[:schedule_and_capacity_effective] = schedule_effective
    schedule_effective || return ContractResult(false,
        "observer schedule or buffer capacity did not reach its runtime consumer.";
        metrics=metrics)

    # The output boundary (2026-10-16 fix batch; neighbour audit S4-1, S4-2,
    # S4-3, S4-10): every option whose declared consumer is an output receipt
    # is carried by that receipt -- derived from the schemas, never a hand
    # list -- under BOTH task kinds, and the artifact's receipt carries what
    # the prepare RESOLVED, not the request: `append=true` on a path that does
    # not exist resolves to `continued=false`, then `true` when the same task
    # continues its own file; `record_turn_modulation=true` resolves to
    # `recording=true` with a modulated element in the line and `false`
    # without one (the strong-strong fixture). Every artifact option is away
    # from its default across the fixtures -- `storage` in the memory fixture
    # below (2026-11-03) -- as is each task's `loss_report` (the strong-strong
    # task's since plan step 4).
    output_gaps, output_pairs, output_resolution = mktempdir() do dir
        cpu = CPUThreadsExecutionPolicy(threads=first(worker_sweep))
        # The rule's and the BPM's stream ids sit above the registry's counter
        # and are unheld (the suite's fresh-id convention, `_unheld_rng_id`):
        # the contract's own fixtures then auto-assign nothing in the small-id
        # range the strong-strong base beams claim (`rng_id = 1`, `2`; built
        # first, at the top of this function, F-49). A `WhiteNoise` without an
        # id took the next automatic id, 2 in a fresh process.
        modulated = ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), phase=(0.0,),
                                          phase_noise=(WhiteNoise(1.0e-3;
                                              rng_id=_unheld_rng_id(_GLOBAL_RNG_ID_COUNTER[] + 1_000_000)),))
        hooks = (ScheduledObserver(MomentObserver(; name="m", orders=1)),
                 ScheduledObserver(CoordinateSnapshotObserver(; name="s", npart=2)),
                 ScheduledObserver(BPMObserver("b"; artifact=true,
                                               rng_id=_unheld_rng_id(_GLOBAL_RNG_ID_COUNTER[] + 1_000_000))))
        task = TrackingTask((line..., modulated, hooks...); policy=cpu, loss_report=false,
                            artifact=RunArtifact(joinpath(dir, "output.h5"); append=true,
                                                 capacity=2, record_turn_modulation=true))
        rep = _contract_rep_for_backend(base, CPUThreadsBackend)
        audit_fresh, audit_continued = ExecutionAudit(), ExecutionAudit()
        with_execution_audit(audit_fresh) do
            execute!(task, rep; turns=3)
        end
        with_execution_audit(audit_continued) do          # the same task continues its file
            execute!(task, rep; turns=3)
        end
        # Explicit kbb, as the equal-configuration probe below: the contract's
        # bare beams carry no E0, and the collide itself must be reached.
        ss_beam1 = Beam(16, cpu, Float64; rng_id=105)
        ss_beam2 = Beam(16, cpu, Float64; rng_id=106)
        ss_ip() = StrongStrongCollision(:output;
                                        poisson_solver=GaussianPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6))
        ss_task = StrongStrongTask((line[1], ss_ip()), (line[1], ss_ip()); policy=cpu, loss_report=false,
                                   artifact=RunArtifact(joinpath(dir, "output_ss.h5"); append=true,
                                                        capacity=2, record_turn_modulation=true))
        audit_ss = ExecutionAudit()
        with_execution_audit(audit_ss) do
            execute!(ss_task, ss_beam1, ss_beam2; turns=1)
        end
        # The in-memory storage (2026-11-03): the one artifact option the two
        # fixtures above leave at its default, away from it here beside every
        # other -- `append=true` continuing the image in the process,
        # `capacity=2`, `record_turn_modulation=true` with a modulated
        # element, the three probes -- under a TrackingTask. Its receipts must
        # carry `storage=:memory` and resolve the continuation as the file
        # fixture's do, nothing may reach disk until `save_run_artifact`, and
        # the saved file must read as the image does.
        mem_path = joinpath(dir, "output_memory.h5")
        mem_modulated = ThinCrabCavitySpec{1}(394.0e6; strengthX=(2.0e-3,), phase=(0.0,),
                                              phase_noise=(WhiteNoise(1.0e-3;
                                                  rng_id=_unheld_rng_id(_GLOBAL_RNG_ID_COUNTER[] + 1_000_000)),))
        mem_hooks = (ScheduledObserver(MomentObserver(; name="m", orders=1)),
                     ScheduledObserver(CoordinateSnapshotObserver(; name="s", npart=2)),
                     ScheduledObserver(BPMObserver("b"; artifact=true,
                                                   rng_id=_unheld_rng_id(_GLOBAL_RNG_ID_COUNTER[] + 1_000_000))))
        mem_task = TrackingTask((line..., mem_modulated, mem_hooks...); policy=cpu, loss_report=false,
                                artifact=RunArtifact(mem_path; storage=:memory, append=true,
                                                     capacity=2, record_turn_modulation=true))
        mem_rep = _contract_rep_for_backend(base, CPUThreadsBackend)
        audit_mem_fresh, audit_mem_continued = ExecutionAudit(), ExecutionAudit()
        with_execution_audit(audit_mem_fresh) do
            execute!(mem_task, mem_rep; turns=3)
        end
        with_execution_audit(audit_mem_continued) do      # the same task continues its image
            execute!(mem_task, mem_rep; turns=3)
        end
        mem_nothing_on_disk = !isfile(mem_path) && !isfile(mem_path * ".lock")
        mem_live = read(TaskOutput(mem_task.artifact), :moments; name="m")
        mem_saved_path = save_run_artifact(mem_task.artifact)
        mem_saved = read(TaskOutput(mem_saved_path), :moments; name="m")
        # The schema owners are DERIVED: the artifact, the task kind, and every
        # concrete observer Octopus defines (F-52; the three observer names were
        # a hand list). A fourth observer kind lands here without an edit, and
        # since the probe's `hooks` above instantiate the three by hand, its
        # output options then fail the gap check by name ("no observer_output
        # receipt was recorded") until the probe carries it -- loud, not
        # silently uncovered.
        observer_schemas = Pair{Symbol,Any}[nameof(T) => observer_option_schema(T)
                                            for T in _concrete_octopus_subtypes(AbstractBeamObserver)]
        tracking_schemas = vcat(Pair{Symbol,Any}[:RunArtifact => run_artifact_option_schema(),
                                                 :TrackingTask => tracking_task_option_schema()],
                                observer_schemas)
        strong_strong_schemas = Pair{Symbol,Any}[:RunArtifact => run_artifact_option_schema(),
                                                 :StrongStrongTask => strong_strong_task_option_schema()]
        gaps = vcat(_output_receipt_gaps(execution_receipts(audit_fresh), tracking_schemas),
                    _output_receipt_gaps(execution_receipts(audit_continued), tracking_schemas),
                    _output_receipt_gaps(execution_receipts(audit_mem_fresh), tracking_schemas),
                    _output_receipt_gaps(execution_receipts(audit_mem_continued), tracking_schemas),
                    _output_receipt_gaps(execution_receipts(audit_ss), strong_strong_schemas))
        # What the gap check COVERED, per fixture (tracking fresh, tracking
        # continued, strong-strong): the pairs it judged, not only its misses.
        pairs = (tracking=_output_receipt_pairs(tracking_schemas),
                 strong_strong=_output_receipt_pairs(strong_strong_schemas))
        one(audit, consumer) = only(filter(r -> r.consumer === consumer, execution_receipts(audit))).values
        ra_fresh, ra_continued, ra_ss = one(audit_fresh, :run_artifact_output),
                                        one(audit_continued, :run_artifact_output),
                                        one(audit_ss, :run_artifact_output)
        ra_mem_fresh, ra_mem_continued = one(audit_mem_fresh, :run_artifact_output),
                                         one(audit_mem_continued, :run_artifact_output)
        resolution = (
            # `storage` as applied: the file fixtures' receipts say `:file`,
            # the memory fixture's `:memory`; the image continued in the
            # process resolves `continued` as a continued file does and
            # records with the modulated element; disk holds nothing until the
            # save, which writes the artifact's own path; the saved file's
            # moments equal the live image's (2026-11-03).
            storage_resolved=ra_fresh.storage === :file && ra_ss.storage === :file &&
                             ra_mem_fresh.storage === :memory && ra_mem_continued.storage === :memory,
            memory_continued=ra_mem_fresh.continued === false && ra_mem_continued.continued === true &&
                             (ra_mem_fresh.execution, ra_mem_continued.execution) == (1, 2) &&
                             ra_mem_fresh.recording === true && ra_mem_fresh.artifact == mem_path,
            memory_on_disk_only_when_saved=mem_nothing_on_disk && mem_saved_path == mem_path &&
                                           isfile(mem_path) && !isfile(mem_path * ".lock"),
            memory_rows_equal_saved=mem_live.turn == collect(0.0:5.0) && mem_live == mem_saved,
            append_resolved=ra_fresh.append === true && ra_fresh.continued === false &&
                            ra_continued.continued === true,
            recording_resolved=ra_fresh.record_turn_modulation === true && ra_fresh.recording === true &&
                               ra_ss.record_turn_modulation === true && ra_ss.recording === false,
            capacity_carried=ra_fresh.capacity == 2 && ra_ss.capacity == 2,
            execution_rows=(ra_fresh.execution, ra_continued.execution, ra_ss.execution) == (1, 2, 1),
            task_kinds=(ra_fresh.task, ra_ss.task) == (:TrackingTask, :StrongStrongTask),
            tracking_output=one(audit_fresh, :tracking_output).loss_report === false &&
                            one(audit_fresh, :tracking_output).artifact == task.artifact.path,
            strong_strong_output=one(audit_ss, :strong_strong_output).channels == ["output"] &&
                                 one(audit_ss, :strong_strong_output).loss_report === false,
        )
        return gaps, pairs, resolution
    end
    metrics[:output_receipt_gaps] = output_gaps
    # Four tracking audits (the file fixture's two windows, the memory
    # fixture's two) and one strong-strong.
    metrics[:output_receipt_pairs_checked] = 4 * output_pairs.tracking + output_pairs.strong_strong
    metrics[:output_receipt_pairs_by_task] = output_pairs
    metrics[:output_receipt_resolution] = output_resolution
    (output_pairs.tracking > 0 && output_pairs.strong_strong > 0) || return ContractResult(false,
        "the output boundary checked no (owner, option) pair for " *
        (output_pairs.tracking > 0 ? "the strong-strong task" :
         output_pairs.strong_strong > 0 ? "the tracking task" : "either task kind") *
        ": no schema option declares category :output, so no consumer is an output receipt " *
        "and an empty gap list is not a pass (F-52).";
        metrics=metrics)
    isempty(output_gaps) || return ContractResult(false,
        "output options are not carried by their declared receipts: " * join(output_gaps, "; ");
        metrics=metrics)
    all(values(output_resolution)) || return ContractResult(false,
        "the output receipts do not carry what the artifact resolved: $(output_resolution)";
        metrics=metrics)

    report_solver = PICPoissonSolver(grid=(16, 16), deposit_method=:TSC,
        backend_configurations=(CUDAPICLaunchConfig(deposition_threads=64),))
    report_entries = configuration_report(report_solver;
        policy=CPUThreadsExecutionPolicy(threads=first(worker_sweep)),
        backend=CPUThreadsBackend)
    report_by_name = Dict(entry.name => entry for entry in report_entries)
    inherited_reported = report_by_name[:luminosity_grid].status === :inherited &&
                         report_by_name[:luminosity_grid].resolved == (16, 16) &&
                         report_by_name[:luminosity_deposit_method].status === :inherited &&
                         report_by_name[:luminosity_deposit_method].resolved === :TSC
    inactive_reported = report_by_name[:backend_configurations].status === :inactive_backend
    metrics[:inherited_configuration_reported] = inherited_reported
    metrics[:inactive_configuration_reported] = inactive_reported
    (inherited_reported && inactive_reported) || return ContractResult(false,
        "configuration report did not distinguish inherited and inactive settings.";
        metrics=metrics)

    mismatch_beam1 = Beam(16, CPUThreadsExecutionPolicy(threads=first(worker_sweep)),
                          Float64; rng_id=101)
    mismatch_beam2 = Beam(16, CPUThreadsExecutionPolicy(threads=first(worker_sweep)),
                          Float64; rng_id=102)
    mismatch_before1 = map(copy, coordinate_arrays(mismatch_beam1.rep))
    mismatch_before2 = map(copy, coordinate_arrays(mismatch_beam2.rep))
    # A GENUINE configuration mismatch: same type, different resolved
    # configuration. Two identical GaussianPoissonSolver() objects sat here
    # before the U4-observation fix — the old identity rule threw on them,
    # but identical configurations are the same solver in every observable
    # way and are accepted by design now, so the probe must disagree in
    # substance, not in objectid (2026-08-05 queue session).
    mismatch_ip1 = StrongStrongCollision(:mismatch;
        poisson_solver=GaussianPoissonSolver())
    mismatch_ip2 = StrongStrongCollision(:mismatch;
        poisson_solver=GaussianPoissonSolver(min_sigma=1.0e-12))
    solver_mismatch_rejected = try
        execute!(StrongStrongTask((line[1], mismatch_ip1), (line[1], mismatch_ip2);
            policy=CPUThreadsExecutionPolicy(threads=first(worker_sweep))),
            mismatch_beam1, mismatch_beam2; turns=1)
        false
    catch err
        err isa ArgumentError
    end
    solver_mismatch_unchanged =
        all(map(==, mismatch_before1, coordinate_arrays(mismatch_beam1.rep))) &&
        all(map(==, mismatch_before2, coordinate_arrays(mismatch_beam2.rep)))
    metrics[:solver_mismatch_rejected] = solver_mismatch_rejected
    metrics[:solver_mismatch_unchanged] = solver_mismatch_unchanged
    (solver_mismatch_rejected && solver_mismatch_unchanged) || return ContractResult(false,
        "strong-strong solver mismatch was not rejected before line mutation.";
        metrics=metrics)

    # The complement pins the other half of the rule: equal configurations
    # in DISTINCT objects are the same solver and must be ACCEPTED, so the
    # rejection above keys on the configuration and not on the object.
    equal_beam1 = Beam(16, CPUThreadsExecutionPolicy(threads=first(worker_sweep)),
                       Float64; rng_id=103)
    equal_beam2 = Beam(16, CPUThreadsExecutionPolicy(threads=first(worker_sweep)),
                       Float64; rng_id=104)
    # Explicit kbb on both: the contract's bare probe beams carry no E0, and
    # a beam-derived kbb would throw AFTER the solver-equality gate — this
    # probe must reach the collide itself to prove acceptance.
    equal_ip1 = StrongStrongCollision(:equalcfg;
        poisson_solver=GaussianPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6))
    equal_ip2 = StrongStrongCollision(:equalcfg;
        poisson_solver=GaussianPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6))
    solver_equal_config_accepted = try
        execute!(StrongStrongTask((line[1], equal_ip1), (line[1], equal_ip2);
            policy=CPUThreadsExecutionPolicy(threads=first(worker_sweep))),
            equal_beam1, equal_beam2; turns=1)
        true
    catch
        false
    end
    metrics[:solver_equal_config_accepted] = solver_equal_config_accepted
    solver_equal_config_accepted || return ContractResult(false,
        "structurally identical solver objects were rejected as a configuration mismatch.";
        metrics=metrics)

    # The derived-kbb refusal fires BEFORE the lines mutate the beams (2026-10-18
    # audit, F-54; `_preflight_solver_kbb` in the strong-strong preflight since
    # the 2026-10-20 fix batch). These beams carry no E0 and the solver no
    # `kbb`, so the strength cannot be derived; the refusal used to land inside
    # the collide, after the crab element ahead of the IP had tracked both
    # beams -- a refusal after a mutation, the class the mismatch probe above
    # separates from with its `unchanged` conjunct. Rejected AND unchanged, by
    # the refusal's own message, not any ArgumentError.
    kbb_policy = CPUThreadsExecutionPolicy(threads=first(worker_sweep))
    kbb_beam1 = Beam(16, kbb_policy, Float64; rng_id=107)
    kbb_beam2 = Beam(16, kbb_policy, Float64; rng_id=108)
    kbb_before1 = map(copy, coordinate_arrays(kbb_beam1.rep))
    kbb_before2 = map(copy, coordinate_arrays(kbb_beam2.rep))
    kbb_ip = StrongStrongCollision(:derivedkbb; poisson_solver=GaussianPoissonSolver())
    derived_kbb_rejected = try
        execute!(StrongStrongTask((line[1], kbb_ip), (line[1], kbb_ip); policy=kbb_policy),
                 kbb_beam1, kbb_beam2; turns=1)
        false
    catch err
        err isa ArgumentError && occursin("kbb1 is not specified", sprint(showerror, err))
    end
    derived_kbb_unchanged =
        all(map(==, kbb_before1, coordinate_arrays(kbb_beam1.rep))) &&
        all(map(==, kbb_before2, coordinate_arrays(kbb_beam2.rep)))
    metrics[:derived_kbb_refusal_rejected] = derived_kbb_rejected
    metrics[:derived_kbb_refusal_unchanged] = derived_kbb_unchanged
    (derived_kbb_rejected && derived_kbb_unchanged) || return ContractResult(false,
        "the derived-kbb refusal (a beam without E0, a solver without kbb) did not fire before " *
        "line mutation: rejected by name = $(derived_kbb_rejected), beams unchanged = $(derived_kbb_unchanged).";
        metrics=metrics)

    available, reason = _contract_backends_available(CUDABackend)
    if !available
        metrics[:cuda_status] = :skipped
        return ContractResult(:skipped,
            "CPU configuration checks passed; CUDA effectiveness was skipped: $(reason)" *
            (worker_skip === nothing ? "" : "; the logical-worker invariance was NOT compared: " * worker_skip);
            metrics=metrics)
    end

    initialization_cuda = _beam_initialization_effectiveness(CUDABackend)
    metrics[:beam_initialization_cuda] = initialization_cuda.metrics
    initialization_cuda.passed || return ContractResult(false,
        "CUDA Beam initialization effectiveness failed: $(initialization_cuda.message)"; metrics=metrics)

    tunes_cuda = _particle_tune_effectiveness(CUDABackend)
    metrics[:particle_tunes_cuda] = tunes_cuda.metrics
    tunes_cuda.passed || return ContractResult(false,
        "CUDA particle tune effectiveness failed: $(tunes_cuda.message)"; metrics=metrics)

    cuda_threads_sweep = (64, 128, 256, 512)
    cuda_launch_receipts = Dict{Tuple{Int,Any},Int}()
    cuda_coordinate_error = 0.0
    rep_cuda = nothing
    for threads in cuda_threads_sweep, requested_blocks in (contract.cuda_blocks, :auto)
        candidate = _contract_rep_for_backend(base, CUDABackend)
        cuda_audit = ExecutionAudit()
        policy = CUDAExecutionPolicy(launch=CUDALaunchConfig(
            threads=threads, blocks=requested_blocks))
        with_execution_audit(cuda_audit) do
            execute!(TrackingTask(line; policy=policy), candidate; turns=2)
            CUDA.synchronize()
        end
        receipts = filter(r -> r.consumer === :cuda_fused_launch,
                          execution_receipts(cuda_audit))
        effective = !isempty(receipts) && all(r ->
            r.values.threads == threads &&
            r.values.requested_blocks == requested_blocks &&
            (requested_blocks === :auto ? r.values.blocks > 0 :
                                          r.values.blocks == requested_blocks), receipts)
        effective || return ContractResult(false,
            "CUDA launch ($(threads), $(requested_blocks)) did not reach fused tracking.";
            metrics=metrics)
        cuda_launch_receipts[(threads, requested_blocks)] = length(receipts)
        comparison = _contract_coordinate_metrics(rep_cpu, candidate, 1e-12, 1e-12)
        cuda_coordinate_error = max(cuda_coordinate_error, comparison[:max_abs_error])
        comparison[:passed_tolerance] || return ContractResult(false,
            "CUDA launch geometry changed deterministic fused tracking results.";
            residual=comparison[:max_abs_error], metrics=metrics)
        rep_cuda = candidate
    end
    metrics[:cuda_threads_tested] = cuda_threads_sweep
    metrics[:cuda_fused_receipts] = cuda_launch_receipts
    # `segments` (docs/design/gpu_line_segments.md, D11): each form changes what the launch does, read off
    # its receipts, and a split of these kinds is the one kernel's arithmetic (bitwise in the split probe)
    segments_check = _segments_effectiveness((line..., MomentumDispersionSpec{Float64}(eta1=0.2),
                                              DriftSpec{Float64}(L=0.5)), base)
    metrics[:cuda_segments] = segments_check.metrics
    segments_check.passed || return ContractResult(false,
        "CUDA segments effectiveness failed: $(segments_check.message)"; metrics=metrics)
    metrics[:cuda_explicit_launch_effective] = true
    metrics[:cuda_auto_launch_effective] = true
    metrics[:cuda_coordinate_max_abs_error] = cuda_coordinate_error

    before = Array(rep_cuda.x)
    wrong_device = CUDA.deviceid(CUDA.device(rep_cuda.x)) + 1
    mismatch_rejected = try
        execute!(TrackingTask(line; policy=CUDAExecutionPolicy(device=wrong_device)),
                 rep_cuda; turns=1)
        false
    catch err
        err isa ArgumentError
    end
    mismatch_unchanged = before == Array(rep_cuda.x)
    metrics[:cuda_device_mismatch_rejected] = mismatch_rejected
    metrics[:cuda_device_mismatch_unchanged] = mismatch_unchanged
    (mismatch_rejected && mismatch_unchanged) || return ContractResult(false,
        "CUDA device mismatch was not rejected before particle mutation."; metrics=metrics)

    # `base_beam1`, `base_beam2` were built at the top of this function (F-49).
    invalid_beam1 = _strong_strong_contract_beam(base_beam1, CUDABackend)
    invalid_beam2 = _strong_strong_contract_beam(base_beam2, CUDABackend)
    invalid_before1 = map(Array, coordinate_arrays(invalid_beam1.rep))
    invalid_before2 = map(Array, coordinate_arrays(invalid_beam2.rep))
    invalid_solver = PICPoissonSolver(grid=(16, 16), green_cache=false,
        slicing=LongitudinalSlicing(method=:normal_quantile, nslices=3,
                                    center_position=:centroid))
    invalid_ip = StrongStrongCollision(:invalid; poisson_solver=invalid_solver)
    invalid_pic_rejected = try
        execute!(StrongStrongTask((line[1], invalid_ip), (line[1], invalid_ip);
            policy=CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=96, blocks=3))),
            invalid_beam1, invalid_beam2; turns=1)
        false
    catch err
        err isa ArgumentError
    end
    invalid_pic_unchanged = all(map(==, invalid_before1,
                                    map(Array, coordinate_arrays(invalid_beam1.rep)))) &&
                            all(map(==, invalid_before2,
                                    map(Array, coordinate_arrays(invalid_beam2.rep))))
    metrics[:invalid_cuda_pic_launch_rejected] = invalid_pic_rejected
    metrics[:invalid_cuda_pic_launch_unchanged] = invalid_pic_unchanged
    (invalid_pic_rejected && invalid_pic_unchanged) || return ContractResult(false,
        "invalid inherited CUDA PIC launch was not rejected before line mutation.";
        metrics=metrics)

    # The launch-family check, in two runs (2026-10-18 audit, F-10). Every
    # family is overridden to `cuda_pic_threads` -- the keywords DERIVED from
    # `_CUDA_PIC_LAUNCH_FAMILIES`, so a family added to the tuple is requested
    # here without a hand edit -- under a policy whose generic count is
    # `cuda_threads`, and the two differ by the guard at the top. The first run
    # requires every family's `:cuda_pic_launch` receipts to read the override;
    # the second runs the SAME task with no override and requires every family
    # to read the policy's count, so the fallback the override displaces is
    # observed and not argued. Before this both numbers were `cuda_threads`
    # and a consumer that dropped the override passed (measured: the predicate
    # was true with `backend_configurations = ()`).
    pic_launch = CUDAPICLaunchConfig(; (Symbol(family, :_threads) => contract.cuda_pic_threads
                                         for family in _CUDA_PIC_LAUNCH_FAMILIES)...)
    slicing = LongitudinalSlicing(method=:normal_quantile, nslices=3,
                                  center_position=:centroid)
    explicit_policy = CUDAExecutionPolicy(
        launch=CUDALaunchConfig(threads=contract.cuda_threads,
                                blocks=contract.cuda_blocks))
    # family => the sorted distinct thread counts the launch consumer read, and
    # every receipt of the run (the algorithm receipts are read off the first run)
    wavefront_pic_solver(configurations) = PICPoissonSolver(grid=(16, 16), slicing=slicing,
        green_cache=false, cuda_indexed_wavefront=false, backend_configurations=configurations)
    pic_family_threads = function (configurations, b1, b2)
        solver = wavefront_pic_solver(configurations)
        ip = StrongStrongCollision(:ip; poisson_solver=solver)
        audit = ExecutionAudit()
        with_execution_audit(audit) do
            execute!(StrongStrongTask((ip,), (ip,); policy=explicit_policy), b1, b2; turns=1)
            CUDA.synchronize()
        end
        receipts = execution_receipts(audit)
        per_family = Dict{Symbol,Vector{Int}}()
        for r in receipts
            r.consumer === :cuda_pic_launch || continue
            push!(get!(Vector{Int}, per_family, r.values.family), Int(r.values.threads))
        end
        foreach(v -> sort!(unique!(v)), values(per_family))
        return per_family, receipts
    end
    required_families = Set(_CUDA_PIC_LAUNCH_FAMILIES)
    overridden, pic_receipts = pic_family_threads((pic_launch,),
        _strong_strong_contract_beam(base_beam1, CUDABackend),
        _strong_strong_contract_beam(base_beam2, CUDABackend))
    override_effective = required_families <= Set(keys(overridden)) &&
        all(threads == [contract.cuda_pic_threads] for threads in values(overridden))
    inherited, _ = pic_family_threads((),
        _strong_strong_contract_beam(base_beam1, CUDABackend),
        _strong_strong_contract_beam(base_beam2, CUDABackend))
    fallback_effective = required_families <= Set(keys(inherited)) &&
        all(threads == [contract.cuda_threads] for threads in values(inherited))
    algorithm_receipts = filter(r -> r.consumer === :cuda_pic_algorithm, pic_receipts)
    # The expected flags are the route the solver selects, from the one route
    # source the CUDA collide branches on (`_cuda_pic_route`), not a hand copy of
    # it (plan step 5b; plan step 4's lead A1-4).
    wavefront_algorithm_effective = !isempty(algorithm_receipts) && all(r ->
        _cuda_pic_algorithm_ran(r.values, wavefront_pic_solver((pic_launch,))), algorithm_receipts)
    metrics[:cuda_pic_wavefront_algorithm_expected] = _cuda_pic_route(wavefront_pic_solver((pic_launch,)))
    metrics[:cuda_pic_families_observed] = sort!(collect(keys(overridden)))
    metrics[:cuda_pic_threads_requested] = contract.cuda_pic_threads
    metrics[:cuda_pic_threads_observed] = overridden
    metrics[:cuda_pic_fallback_observed] = inherited
    metrics[:cuda_pic_launch_effective] = override_effective && fallback_effective
    metrics[:cuda_pic_wavefront_algorithm_effective] = wavefront_algorithm_effective
    override_effective || return ContractResult(false,
        "CUDA PIC launch-family overrides did not reach the launch consumer: every family was " *
        "requested at $(contract.cuda_pic_threads) threads under a $(contract.cuda_threads)-thread " *
        "policy, the :cuda_pic_launch receipts read $(overridden)" *
        (required_families <= Set(keys(overridden)) ? "" :
         "; families with no receipt: $(sort!(collect(setdiff(required_families, keys(overridden)))))") * ".";
        metrics=metrics)
    fallback_effective || return ContractResult(false,
        "the inherited CUDA PIC launch did not read the policy's $(contract.cuda_threads) threads on " *
        "every family: the :cuda_pic_launch receipts read $(inherited).";
        metrics=metrics)
    wavefront_algorithm_effective || return ContractResult(false,
        "the default wavefront CUDA PIC algorithm settings did not reach their consumer.";
        metrics=metrics)

    sequential_beam1 = _strong_strong_contract_beam(base_beam1, CUDABackend)
    sequential_beam2 = _strong_strong_contract_beam(base_beam2, CUDABackend)
    sequential_solver = PICPoissonSolver(grid=(16, 16), slicing=slicing,
        green_cache=false, batch_mode=:sequential, cuda_async=false,
        cuda_batch_fft=false, cuda_wavefront_fft=false,
        cuda_indexed_wavefront=false, backend_configurations=(pic_launch,))
    sequential_ip = StrongStrongCollision(:sequential; poisson_solver=sequential_solver)
    sequential_audit = ExecutionAudit()
    with_execution_audit(sequential_audit) do
        execute!(StrongStrongTask((sequential_ip,), (sequential_ip,);
            policy=explicit_policy), sequential_beam1, sequential_beam2; turns=1)
        CUDA.synchronize()
    end
    sequential_receipts = filter(r -> r.consumer === :cuda_pic_algorithm,
                                 execution_receipts(sequential_audit))
    sequential_effective = !isempty(sequential_receipts) && all(r ->
        _cuda_pic_algorithm_ran(r.values, sequential_solver), sequential_receipts)
    metrics[:cuda_pic_sequential_algorithm_expected] = _cuda_pic_route(sequential_solver)
    metrics[:cuda_pic_sequential_algorithm_effective] = sequential_effective
    sequential_effective || return ContractResult(false,
        "non-default sequential CUDA PIC settings did not reach their consumer.";
        metrics=metrics)

    metrics[:cuda_status] = :passed
    # A comparison that could not run is a skip, never a pass (F-47).
    worker_skip === nothing || return ContractResult(:skipped,
        "Public configuration reached CPU, fused CUDA, and CUDA PIC consumers; the logical-worker " *
        "invariance was NOT compared: " * worker_skip;
        residual=cuda_coordinate_error, metrics=metrics)
    return ContractResult(true,
        "Public configuration reached CPU, fused CUDA, and CUDA PIC consumers.";
        residual=cuda_coordinate_error, metrics=metrics)
end

"""
    _cuda_pic_algorithm_ran(values, solver) -> Bool

Whether a `:cuda_pic_algorithm` receipt's `values` record the route `solver`
selects, key by key over `_cuda_pic_route(solver)`, the one route source the
CUDA PIC collides branch on and record: the launch-config effectiveness
contract's expectation for its two fixed solvers, derived rather than spelled
flag by flag (plan step 5b; until then the contract wrote each solver's five
expected flags by hand, plan step 4's lead A1-4). A receipt missing a route key
does not match.
"""
function _cuda_pic_algorithm_ran(values, solver)
    expected = _cuda_pic_route(solver)
    return all(k -> hasproperty(values, k) && getproperty(values, k) === getproperty(expected, k),
               keys(expected))
end

function validate(contract::ElementTrackingBackendConsistencyContract; kwargs...)
    _reject_unknown_validate_kwargs(contract, kwargs)
    available, reason = _contract_backends_available(contract.backend_a, contract.backend_b)
    if !available
        return ContractResult(:skipped, reason; metrics=Dict(
            :backend_a => nameof(contract.backend_a),
            :backend_b => nameof(contract.backend_b),
        ))
    end

    base = contract.initial_rep === nothing ?
        _contract_default_initial_rep(contract.n_particles, Float64) :
        contract.initial_rep
    rep_a = _contract_rep_for_backend(base, contract.backend_a)
    rep_b = _contract_rep_for_backend(base, contract.backend_b)

    old_seed = global_rng_seed()
    old_method = global_rng_method()
    task_a = TrackingTask(contract.line; policy=_contract_policy(contract.backend_a))
    try
        set_global_rng!(seed=contract.seed, method=contract.rng_method)
        execute!(task_a, rep_a; turns=contract.turns)
        set_global_rng!(seed=contract.seed, method=contract.rng_method)
        execute!(TrackingTask(contract.line; policy=_contract_policy(contract.backend_b)),
                 rep_b; turns=contract.turns)
    finally
        set_global_rng!(seed=old_seed, method=old_method)
    end

    metrics = _contract_coordinate_metrics(rep_a, rep_b, contract.atol, contract.rtol)
    metrics[:backend_a] = nameof(contract.backend_a)
    metrics[:backend_b] = nameof(contract.backend_b)
    metrics[:cpu_threads] = Threads.nthreads()
    metrics[:turns] = contract.turns
    metrics[:n_particles] = length(rep_a)
    metrics[:seed] = contract.seed
    metrics[:rng_method] = contract.rng_method
    # Bit identity, observed: the CPU/CPU docstring's expectation as a metric
    # the suite pins, beside the stated-tolerance verdict (F-50).
    metrics[:bitwise] = metrics[:max_abs_error] == 0.0 && metrics[:lost_one_backend] == 0 &&
                        metrics[:compared_coordinates] > 0

    ok = Bool(metrics[:passed_tolerance])
    message = ok ?
        "Tracking backends agree within tolerance." :
        "Tracking backends disagree beyond tolerance."
    class_ok, class_note = _contract_rounding_class_verdict!(metrics, contract, task_a, base, rep_a, rep_b)
    message *= class_note
    return ContractResult(ok && class_ok, message; residual=metrics[:max_abs_error], metrics=metrics)
end

"""
    _contract_rounding_class_verdict!(metrics, contract, task, base, rep_a, rep_b) -> (ok, note)

The element backend-consistency contract's judgement of the declared
cross-backend rounding class (`CrossBackendRounding`) of the line `task`
TRACKED (`_tracked_rounding_class`: the compiled, survey-bound line, whatever
form `contract.line` took), by the one rule every reader calls
(`_cross_backend_judgement`): across two different backends, at or below the
class's point (`contract.turns <= class.turns`, `base` the point's beam at a
measured count, the class measured) the violations decide `ok`; above it, or
across one backend, the class is not judged and `ok` is `true` -- NOT JUDGED is
never a pass of the class (`:rounding_class_judged` is `false`, the note says
NOT JUDGED) and leaves the contract's status to its `atol`/`rtol` verdict (the
review's lead S1-1) -- the measurement is recorded as a diagnostic and `note`
says why. Records `:rounding_class_judged`,
`:rounding_class_turns`, `:rounding_class_regime`, `:rounding_class_measured`,
`:rounding_class_summary`, `:rounding_class_note` and
`:rounding_class_violations` (or `:rounding_class_diagnostic`).
"""
function _contract_rounding_class_verdict!(metrics, contract, task, base, rep_a, rep_b)
    metrics[:rounding_class_judged] = false
    contract.backend_a === contract.backend_b && return true, ""
    class = _tracked_rounding_class(task)
    agreement = _cross_backend_agreement(rep_a, rep_b)
    judgement = _cross_backend_judgement(class, agreement; turns=contract.turns, beam=base,
                                         rng=(seed=contract.seed, method=contract.rng_method), label="the line")
    metrics[:rounding_class_turns] = class.turns
    metrics[:rounding_class_regime] = class.regime
    metrics[:rounding_class_measured] = class.measured
    metrics[:rounding_class_summary] = _cross_backend_summary(class, agreement)
    metrics[:rounding_class_note] = judgement.note
    if !judgement.judged
        metrics[:rounding_class_diagnostic] = judgement.violations
        return true, " The declared cross-backend rounding class is " * judgement.note * "."
    end
    metrics[:rounding_class_judged] = true
    metrics[:rounding_class_violations] = judgement.violations
    isempty(judgement.violations) &&
        return true, " Within the declared cross-backend rounding class at or below its point ($(class.turns) turn(s))."
    return false, " The declared cross-backend rounding class is violated at or below its point " *
                  "($(class.turns) turn(s)): " * join(judgement.violations, "; ")
end

"""
    _tracked_rounding_class(task_or_element) -> CrossBackendRounding

THE reader of the cross-backend rounding class of what is TRACKED (plan step
6, the review's leads R1-1 and R1-2), called by the suite's class testset,
`validation/tracking_backend_consistency.jl` and
`ElementTrackingBackendConsistencyContract` alike: for a `TrackingTask`, the
class of its compiled, survey-bound physics line (`_runtime_entries`, read
from the task's cache when it has tracked, so the class is that of the very
entries it ran: the line-level placement of a `BeamLine` kept, a lone cavity's
survey bound); for any line form `TrackingTask` accepts (a spec, a tuple, a
`BeamLine`, a `Lattice`), the class of the task it builds; for a runtime op,
which a task cannot be handed and `track!` tracks bare, the op's own class.
"""
function _tracked_rounding_class(line)
    # (no `::TrackingTask` signature: this file is included before src/tasks/)
    line isa AbstractTrackOp && return _cross_backend_rounding(line)
    task = line isa TrackingTask ? line : TrackingTask(line)
    cached = task.runtime_entries_cache[]
    entries = cached === nothing ? _runtime_entries(task) : cached[1]
    return _cross_backend_rounding(_physics_line(entries))
end

"""
    _cross_backend_measured_turns(element, class) -> UnitRange{Int}

The turn counts a class is MEASURED at: every count from the tracking
protocol's first (1; 2 for a task-managed kind, `_cross_backend_track!`) up to
the class's `turns`. A class is judged at or below its point
(`_cross_backend_judgement`), and the difference in ulps of a coordinate's
scale is not monotone in the turns -- the scale itself moves with the phase
advance: a bend turning just under 1.56 rad per turn measured px 152.5 ulps of
its scale at 2 turns against 64 and within it at 3 (plan step 6, FX1) -- so
the measurement behind a bound covers every turn count it is judged at.
"""
_cross_backend_measured_turns(element, class) =
    ((element isa ElementSpec && _requires_tracking_task(typeof(element))) ? 2 : 1):class.turns

"""
    _cross_backend_track!(rep, element, policy, turns) -> rep

The one tracking protocol of a cross-backend class measurement (the suite's
class testset and the backend-consistency script's per-kind arm): a runtime op
through `track!`; a task-managed kind (a phase-space reset) in a task, one
turn, every coordinate changed, then `turns - 1` more, after which it must
have restored its captured state (a reset alone would measure an identity;
the protocol needs `turns >= 2`, refused by name otherwise, so a class is
never measured at a turn count it does not state -- the review's lead R1-9);
anything else through a `TrackingTask` for exactly `turns` turns. The caller
sets the RNG state before each backend.
"""
function _cross_backend_track!(rep, element, policy, turns::Integer)
    if element isa AbstractTrackOp
        track!(rep, (element,), turns; policy=policy)
    elseif element isa ElementSpec && _requires_tracking_task(typeof(element))
        turns >= 2 || throw(ArgumentError(
            "_cross_backend_track!: a task-managed $(kind(element)) is measured by mutate and " *
            "restore, which needs at least 2 turns; its class states $(turns)"))
        saved = Tuple(copy(Array(a)) for a in coordinate_arrays(rep))
        task = TrackingTask((element,); policy=policy)
        execute!(task, rep; turns=1)
        for (i, array) in enumerate(coordinate_arrays(rep))
            array .+= eltype(array)(i)
        end
        execute!(task, rep; turns=turns - 1)
        all(isequal(Array(a), b) for (a, b) in zip(coordinate_arrays(rep), saved)) || throw(ArgumentError(
            "_cross_backend_track!: the task-managed $(kind(element)) did not restore its captured state"))
    else
        execute!(TrackingTask(element isa Tuple ? element : (element,); policy=policy), rep; turns=turns)
    end
    return rep
end

"""
    _cross_backend_runtime_rows(P, survey) -> NTuple{4,Tuple{String,AbstractTrackOp}}

The regime table's four runtime rows (the bare RF cavity kernels, thin and
thick, reachable through `track!` on a compiled op, and the same cavities
surveyed by `survey` metres), `(label, op)` in the table's order, each the
`compile_runtime` of its spec mapped by `P` (the table's
`_cross_backend_in_precision(., T)`). The one builder of these rows: the
table calls it in `T`, and their 256-bit reference
(`_cross_backend_runtime_reference`) calls it with the widening through `T`.
"""
function _cross_backend_runtime_rows(P, survey)
    rf_off(L) = _attach_survey(compile_runtime(P(ThinRFCavitySpec(400.8e6; voltage=0.0, e0=2.5e9, mc2=PMASS_EV, L=L))), survey)
    return (("rf bare, zero voltage, thin", compile_runtime(P(ThinRFCavitySpec(400.8e6; voltage=0.0, e0=275.0e9, mc2=PMASS_EV)))),
            ("rf bare, zero voltage, thick", compile_runtime(P(ThinRFCavitySpec(400.8e6; voltage=0.0, e0=275.0e9, mc2=PMASS_EV, L=0.5)))),
            ("rf surveyed, zero voltage, thin", rf_off(0.0)),
            ("rf surveyed, zero voltage, thick", rf_off(0.5)))
end

"""
    _cross_backend_runtime_reference(label, T) -> AbstractTrackOp

The 256-bit reference of the runtime row `label` built in `T`
(`_cross_backend_runtime_rows`): the row's own builder with each spec built in
`T` and widened through `T` (`_cross_backend_in_precision(., BigFloat)`), the
survey length rounded through `T`. A label that is no runtime row is refused by
name. Before 2026-12-11 (the rounding simplification batch, unit U2) these
rows had no 256-bit build.
"""
function _cross_backend_runtime_reference(label::AbstractString, ::Type{T}) where {T<:Union{Float32,Float64}}
    P(spec) = _cross_backend_in_precision(_cross_backend_in_precision(spec, T), BigFloat)
    for (l, op) in _cross_backend_runtime_rows(P, Float64(T(100.0)))
        l == label && return op
    end
    throw(ArgumentError("_cross_backend_runtime_reference: $(repr(label)) is no runtime row of the regime table"))
end

"""
    _cross_backend_regime_instances(T=Float64) -> Vector{NamedTuple{(:label, :element, :edge, :line_bound)}}

THE table of measured instances beyond the registry examples, one source for
the suite's class testset, `validation/tracking_backend_consistency.jl` and
`ElementTrackingBackendConsistencyContract` (plan step 6; owner decision
2026-10-24, option 1a). Each row is a `label` and an `element`: a spec (or a
`BeamLine`) tracked through a `TrackingTask`, or a runtime op tracked by
`track!` where no spec reaches the regime (a surveyed cavity at zero voltage:
a task binds a lone cavity's survey to its own length). Every row is measured
CPU against CUDA at its class's `turns` (`CrossBackendRounding`) against its
declaration. Together with the registry examples the rows reach every
`regime` a `_cross_backend_rounding` method can return: the suite reads the
regimes from the source through the parser and fails on one no row reaches.
The rows that carry a REGIME GUARD's instance (2026-10-18 audit F-162, F-118,
the radiation element's coupled dispersive class) are the measurement behind
that guard's bound. A guard that reads a range (plan step 6, unit FX1; the
review's leads R1-3, R1-4, R1-5) has its limit in a `_ROUNDING_EDGE_*`
constant beside its method, and the table carries two rows built from it,
tagged `edge = (name, :inside)` (the range the limit closes, at the limit, or
just under it for a strict edge) and `edge = (name, :outside)` (just past it:
the next range, or the UNMEASURED class beyond the last); the suite derives
the constants through the parser and requires both rows for each, on two
different regimes. Every other row has `edge = nothing`. Only an outside row
may carry an UNMEASURED class (`_cross_backend_may_be_unmeasured`). A row
that measures a LINE of several rounding members carries `line_bound =
(Float64, Float32)`, its own measurement times four, which the line rule
reads for that line (`_measured_lines`; fix unit FXB, the review's lead R1-1);
`line_bound = :not_measured` keeps a line no measurement covers as a row that
must read NOT JUDGED; every other row has `line_bound = nothing`.

`T`, a precision of the measurement point (`_CROSS_BACKEND_POINT_PRECISIONS`;
the owner's answer of 2026-12-07 to plan step 6's question 9), builds every
row in that type: a spec through `_cross_backend_in_precision` (a line with
its members), a runtime row from its spec in `T`, a turn table in `T`. The
Float64 table is the rows as written, untouched; the Float32 table is the same
rows, label for label, so every regime measured in Float64 is measured in
Float32 by the same instance.
"""
function _cross_backend_regime_instances(::Type{T}=Float64) where {T<:AbstractFloat}
    T in _CROSS_BACKEND_POINT_PRECISIONS || throw(ArgumentError(
        "_cross_backend_regime_instances: $(T) is no precision of the measurement point " *
        "($(join(_CROSS_BACKEND_POINT_PRECISIONS, ", ")))"))
    P(spec) = _cross_backend_in_precision(spec, T)
    # An inside edge row's value as T holds it: the largest T at or below the edge (in Float64 the edge
    # itself), so a Float32 row rounded above its edge does not leave the range it stands for.
    edge_in(e) = (t = T(e); Float64(t) > e ? Float64(prevfloat(t)) : e)
    # The defocusing gradient of an order-2 drift-kick sector body (angle 0.3, nst 4) whose on-axis particle's largest
    # |px| or |h x| over the class's three turns is `target` (`_dk_design_departure`, the survival edge's quantity;
    # plan step 9d fix unit FX1), bisected on the row as built in T: the departure grows with |k1| there (px 0.099 at
    # k1 -2, 0.325 at -3, 0.9 at -4, lost beyond -5), so the row lands on the side of its edge it is built for in
    # each precision.
    function dk_departure_k1(target)
        dep(k1) = _dk_design_departure(compile_runtime(P(SBendSpec(L=1.0, angle=0.3, k1=k1, nst=4, bend_model=:drift_kick))), 3)
        lo, hi = -2.0, -4.0
        (dep(lo) < target < dep(hi)) || error("dk_departure_k1: the bracket (-2, -4) no longer holds the departure $(target)")
        for _ in 1:60
            mid = (lo + hi) / 2
            dep(mid) <= target ? (lo = mid) : (hi = mid)
        end
        return target < _ROUNDING_EDGE_DK_DESIGN_DEPARTURE ? lo : hi
    end
    zpz_map = [1.0 0 0 0 0 0; 0 1.0 0 0 0 0; 0 0 1.0 0 0 0; 0 0 0 1.0 0 0; 0 0 0 0 1.0 -20.0; 0 0 0 0 0 1.0]
    coupled = transverse_covariance(; beta=(1.0, 1.0), sigma=(1.0e-4, 1.0e-4))
    coupled[1, 4] = coupled[4, 1] = 0.3 * sqrt(coupled[1, 1] * coupled[4, 4])
    maps = (; beta=(0.7, 0.9, 1.1), alpha=(0.2, -0.1, 0.05), zeta=(0.01, -0.02, 0.03, -0.04),
              eta=(0.05, -0.06, 0.07, -0.08), R=(0.01, 0.02, -0.015, 0.005))
    # a nearly round beam of roundness `eta` (beta (1, 1), alpha 0: eta the same at every S)
    near_round(eta; kw...) = GaussianStrongBeamSpec(; ns=1, thin=_thin_strong_beam_spec(; kbb=1.0e-8, beta=(1.0, 1.0),
        sigma=(100.0e-6 * sqrt((1 + eta) / (1 - eta)), 100.0e-6), kw...))
    fresh_id() = _unheld_rng_id(_GLOBAL_RNG_ID_COUNTER[] + 1_000_000)
    rows = Any[
        # lattice magnets: the straight drift at two lengths, the curved frame, the fringes, the faces
        ("drift L=0.35", DriftSpec(L=0.35)),
        ("drift L=100", DriftSpec(L=100.0)),
        ("drift curved", DriftSpec(L=0.35, h=0.02)),
        ("quad fringe+offset", QuadrupoleSpec(L=0.4, k1=0.8, nst=2, fringe=:all, va=0.03, vs=1.0e-4, x_offset=1.0e-4)),
        ("sext tilt", SextupoleSpec(L=0.25, k2=6.0, nst=2, tilt=0.01)),
        ("sbend fringe ref_tilt", SBendSpec(L=1.1, angle=0.05, k1=0.2, e1=0.02, e2=0.015, fringe=:all, nst=2, ref_tilt=0.05)),
        ("sbend pole faces 0.1", SBendSpec(L=1.1, angle=0.198, e1=0.1, e2=0.1, nst=4)),
        ("sbend quarter turn (F-162)", SBendSpec(L=1.0, h=2.5, b0=2.5)),
        ("quad pole face, no dipole (F-162)", QuadrupoleSpec(L=0.3, k1=1.2, e1=0.1)),
        ("quad pole face with dipole", QuadrupoleSpec(L=0.3, k1=1.2, kn=(0.1,), e1=0.1)),
        ("quad pole face, dipole 1e-9 (R1-4)", QuadrupoleSpec(L=0.3, k1=1.2, kn=(1.0e-9,), e1=0.1)),
        ("quad pole faces 0.5, every fringe", QuadrupoleSpec(L=0.4, k1=0.8, e1=0.5, e2=0.5, fringe=:all, nst=2)),
        # the face classes with the soft-edge quadrupole fringe RUNNING between the two face maps (va, vs != 0;
        # plan step 8's review lead R1-8, fix unit FX-KR: every face row above has va = vs = 0, where that fringe
        # is the identity; with it running the face classes were violated 70-650x until its momentum update
        # between the face maps was written as an increment)
        ("quad pole faces at the 0.1 rad edge, every fringe, soft edge", QuadrupoleSpec(L=0.3, k1=1.2, e1=edge_in(_ROUNDING_EDGE_FACE), e2=edge_in(_ROUNDING_EDGE_FACE),
                                                                                          fringe=:all, va=0.03, vs=1.0e-4, nst=2), (:_ROUNDING_EDGE_FACE, :inside)),
        ("quad pole faces 0.49/0.45, every fringe, soft edge", QuadrupoleSpec(L=0.3, k1=1.2, e1=0.49, e2=0.45, fringe=:all, va=0.03, vs=1.0e-4, nst=2)),
        ("skew quad pole faces 0.3, every fringe, soft edge", QuadrupoleSpec(L=0.3, kn=(0.0, 1.2), ks=(0.0, 0.3), e1=0.3, e2=0.3, fringe=:all, va=0.03, vs=1.0e-4, nst=2)),
        ("quad pole faces at the 0.5 rad edge, every fringe, soft edge", QuadrupoleSpec(L=0.3, k1=1.2, e1=edge_in(_ROUNDING_EDGE_FACE_MAX), e2=0.45,
                                                                                          fringe=:all, va=0.03, vs=1.0e-4, nst=2), (:_ROUNDING_EDGE_FACE_MAX, :inside)),
        ("sbend k1 pole faces at the 0.5 rad edge, every fringe, soft edge", SBendSpec(L=1.1, angle=0.05, k1=0.2, e1=edge_in(_ROUNDING_EDGE_FACE_MAX), e2=edge_in(_ROUNDING_EDGE_FACE_MAX),
                                                                                          fringe=:all, va=0.03, vs=1.0e-4, nst=2), (:_ROUNDING_EDGE_FACE_MAX, :inside)),
        ("sbend k1 pole faces 0.1, every fringe, soft edge", SBendSpec(L=1.1, angle=0.05, k1=0.2, e1=0.1, e2=0.1, fringe=:all, va=0.03, vs=1.0e-4, nst=2)),
        ("sbend stepped, 0.75 rad per body step (R1-3)", SBendSpec(L=1.0, h=3.0, b0=3.0, k1=0.1, nst=2)),
        # SAD's hard-edge dipole fringe (plan step 7 (c), `bend_fringe_model = :sad`): its face
        # map is no regime of its own (the guards read the body and the face angles, not the
        # model), so its rows sit in the classes they reach, a bend's, a faced bend's and a
        # straight magnet's with a dipole, and are measured there
        ("sbend, SAD fringe", SBendSpec(L=1.1, angle=0.198, bend_fringe_model=:sad)),
        ("sbend, SAD fringe, pole faces 0.1, every fringe",
         SBendSpec(L=1.1, angle=0.05, k1=0.2, e1=0.1, e2=0.1, fringe=:all, nst=2, bend_fringe_model=:sad)),
        ("quad with a dipole, SAD fringe",
         QuadrupoleSpec(L=0.4, k1=0.8, kn=(0.05,), nst=2, bend_fringe=true, bend_fringe_model=:sad)),
        # SAD's soft edge beside its hard edge (plan step 8: `:sad` with fint*hgap, F_B = 12 FINT HGAP): no
        # regime of its own inside its measured extents, so its rows sit in the classes they reach, and two
        # edges bound the extents measured (`_ROUNDING_EDGE_SAD_SOFT_MIN`, `_MAX`; `_sad_soft_edge_unmeasured`)
        ("sbend, SAD fringe with a soft edge",
         SBendSpec(L=1.1, angle=0.198, fint1=0.5, hgap1=0.03, fint2=0.5, hgap2=0.03, bend_fringe_model=:sad)),
        ("sbend, SAD fringe with a soft edge, pole faces 0.1, every fringe",
         SBendSpec(L=1.1, angle=0.05, k1=0.2, e1=0.1, e2=0.1, fringe=:all, nst=2, fint1=0.5, hgap1=0.03, fint2=0.5, hgap2=0.03,
                   bend_fringe_model=:sad)),
        ("quad with a dipole, SAD fringe with a soft edge",
         QuadrupoleSpec(L=0.4, k1=0.8, kn=(0.05,), nst=2, bend_fringe=true, fint1=0.5, hgap1=0.03, bend_fringe_model=:sad)),
        ("sbend, SAD soft edge at its smallest measured extent",
         SBendSpec(L=1.1, angle=0.198, fint1=0.5, hgap1=_ROUNDING_EDGE_SAD_SOFT_MIN / 6 * (1 + 1.0e-6), fint2=0.5,
                   hgap2=_ROUNDING_EDGE_SAD_SOFT_MIN / 6 * (1 + 1.0e-6), bend_fringe_model=:sad), (:_ROUNDING_EDGE_SAD_SOFT_MIN, :inside)),
        ("sbend, SAD soft edge below its smallest measured extent",
         SBendSpec(L=1.1, angle=0.198, fint1=0.5, hgap1=_ROUNDING_EDGE_SAD_SOFT_MIN / 6 * (1 - 1.0e-6), fint2=0.5,
                   hgap2=_ROUNDING_EDGE_SAD_SOFT_MIN / 6 * (1 - 1.0e-6), bend_fringe_model=:sad), (:_ROUNDING_EDGE_SAD_SOFT_MIN, :outside)),
        ("sbend, SAD soft edge at its largest measured extent",
         SBendSpec(L=1.1, angle=0.198, fint1=0.5, hgap1=_ROUNDING_EDGE_SAD_SOFT_MAX / 6 * (1 - 1.0e-6), fint2=0.5,
                   hgap2=_ROUNDING_EDGE_SAD_SOFT_MAX / 6 * (1 - 1.0e-6), bend_fringe_model=:sad), (:_ROUNDING_EDGE_SAD_SOFT_MAX, :inside)),
        ("sbend, SAD soft edge beyond its largest measured extent",
         SBendSpec(L=1.1, angle=0.198, fint1=0.5, hgap1=_ROUNDING_EDGE_SAD_SOFT_MAX / 6 * (1 + 1.0e-6), fint2=0.5,
                   hgap2=_ROUNDING_EDGE_SAD_SOFT_MAX / 6 * (1 + 1.0e-6), bend_fringe_model=:sad), (:_ROUNDING_EDGE_SAD_SOFT_MAX, :outside)),
        # beyond the quarter-turn edge WITH pole faces: the unmeasured pair (an outside row of that edge, the
        # only rows that may be unmeasured: `_cross_backend_may_be_unmeasured`; the review's lead S1-2)
        ("sbend quarter turn with pole faces", SBendSpec(L=1.0, h=2.5, b0=2.5, e1=0.05), (:_ROUNDING_EDGE_QUARTER_TURN, :outside)),
        # the regime edges (plan step 6, FX1): built from the guards' constants, both sides of each
        ("curved drift, 0.5 rad per pass", DriftSpec(L=1.0, h=0.5)),
        ("sbend at the 1.2 rad per pass edge", SBendSpec(L=1.0, h=edge_in(_ROUNDING_EDGE_BEND_PASS), b0=edge_in(_ROUNDING_EDGE_BEND_PASS)),
         (:_ROUNDING_EDGE_BEND_PASS, :inside)),
        ("sbend beyond the 1.2 rad per pass edge", SBendSpec(L=1.0, h=_ROUNDING_EDGE_BEND_PASS * (1 + 1.0e-6), b0=_ROUNDING_EDGE_BEND_PASS * (1 + 1.0e-6)),
         (:_ROUNDING_EDGE_BEND_PASS, :outside)),
        ("sbend just under the quarter-turn edge", SBendSpec(L=1.0, h=prevfloat(_ROUNDING_EDGE_QUARTER_TURN), b0=prevfloat(_ROUNDING_EDGE_QUARTER_TURN)),
         (:_ROUNDING_EDGE_QUARTER_TURN, :inside)),
        ("sbend at the quarter-turn edge", SBendSpec(L=1.0, h=_ROUNDING_EDGE_QUARTER_TURN, b0=_ROUNDING_EDGE_QUARTER_TURN),
         (:_ROUNDING_EDGE_QUARTER_TURN, :outside)),
        ("sbend at the half-turn edge", SBendSpec(L=1.0, h=edge_in(_ROUNDING_EDGE_HALF_TURN), b0=edge_in(_ROUNDING_EDGE_HALF_TURN)),
         (:_ROUNDING_EDGE_HALF_TURN, :inside)),
        ("sbend beyond the half-turn edge", SBendSpec(L=1.0, h=_ROUNDING_EDGE_HALF_TURN * (1 + 1.0e-6), b0=_ROUNDING_EDGE_HALF_TURN * (1 + 1.0e-6)),
         (:_ROUNDING_EDGE_HALF_TURN, :outside)),
        ("sbend fringes, faces at the 0.1 rad edge", SBendSpec(L=1.1, angle=0.05, k1=0.2, e1=edge_in(_ROUNDING_EDGE_FACE), e2=edge_in(_ROUNDING_EDGE_FACE), fringe=:all, nst=2),
         (:_ROUNDING_EDGE_FACE, :inside)),
        ("sbend fringes, faces beyond the 0.1 rad edge", SBendSpec(L=1.1, angle=0.05, k1=0.2, e1=_ROUNDING_EDGE_FACE * (1 + 1.0e-6), e2=_ROUNDING_EDGE_FACE, fringe=:all, nst=2),
         (:_ROUNDING_EDGE_FACE, :outside)),
        ("sbend fringes, faces at the 0.5 rad edge", SBendSpec(L=1.1, angle=0.05, k1=0.2, e1=edge_in(_ROUNDING_EDGE_FACE_MAX), e2=edge_in(_ROUNDING_EDGE_FACE_MAX), fringe=:all, nst=2),
         (:_ROUNDING_EDGE_FACE_MAX, :inside)),
        ("sbend fringes, faces beyond the 0.5 rad edge", SBendSpec(L=1.1, angle=0.05, k1=0.2, e1=_ROUNDING_EDGE_FACE_MAX * (1 + 1.0e-6), e2=_ROUNDING_EDGE_FACE_MAX, fringe=:all, nst=2),
         (:_ROUNDING_EDGE_FACE_MAX, :outside)),
        # the face classes' worst instance until plan step 8, a FIELD-FREE magnet (no field sets px's
        # scale; the review's lead S1-3): a bend of angle 1e-9 at each face edge. A drift with pole faces
        # was one too; since plan step 8 its pole-face pair, the identity in exact arithmetic, is left out
        # at compile (`_face_pair_is_identity`), so its rows are the straight drift's and no edge's.
        ("drift, both pole faces at 0.1 rad (the pair left out)", DriftSpec(L=0.5, e1=edge_in(_ROUNDING_EDGE_FACE), e2=edge_in(_ROUNDING_EDGE_FACE))),
        ("bend of angle 1e-9, pole faces at the 0.1 rad edge", SBendSpec(L=0.5, angle=1.0e-9, e1=edge_in(_ROUNDING_EDGE_FACE), e2=edge_in(_ROUNDING_EDGE_FACE)),
         (:_ROUNDING_EDGE_FACE, :inside)),
        ("drift, an entry pole face at 0.5 rad (the pair left out)", DriftSpec(L=0.5, e1=edge_in(_ROUNDING_EDGE_FACE_MAX))),
        ("bend of angle 1e-9, pole faces at the 0.5 rad edge", SBendSpec(L=0.5, angle=1.0e-9, e1=edge_in(_ROUNDING_EDGE_FACE_MAX), e2=edge_in(_ROUNDING_EDGE_FACE_MAX)),
         (:_ROUNDING_EDGE_FACE_MAX, :inside)),
        ("bend of angle 1e-9, a pole face beyond the 0.5 rad edge", SBendSpec(L=0.5, angle=1.0e-9, e1=_ROUNDING_EDGE_FACE_MAX * (1 + 1.0e-6)),
         (:_ROUNDING_EDGE_FACE_MAX, :outside)),
        # Plan step 9b unit DK: the drift-kick body (`bend_model = :drift_kick`; `BEND = :drift_kick`, the curved
        # drift's turn composed with the kick's design term, `_dk_design`), which no row ran until the rounding
        # triage found the curved body's and the faces' class of 128 violated at its point (CPU-CUDA px 607 / 788,
        # each backend 3000 ulps of scale from its 256-bit result, before the rewrite): the triage's instance, the
        # body alone, a weaker (0.00125 rad) and a stronger (0.5 rad) turn per body step, integrator order 4, the
        # curved potential, and both sides of the route's K0 switch (`_DK_ROUTE_KAPPA`: a route between two
        # accurate bodies inside one class, not a class edge). Measured after the rewrite in the classes they
        # read (the faces' and the curved body's 128, Float64 and Float32). Since plan step 9d fix unit FX1 (the
        # second review pass's lead R2-1) the order-2 body has a regime of its own (`_DK_ORDER2_BOUND`): the
        # combined-function row reads it, and the pure dipole at 0.5 rad per body step (its kicks' design term 1
        # rad per step) is beyond its design-term edge, an outside row there.
        ("drift-kick body, faces 0.05 and fint (the triage's instance)",
         SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick, e1=0.05, e2=0.05, fint1=0.5, hgap1=0.02)),
        ("drift-kick body", SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick)),
        ("drift-kick body, 0.00125 rad per body step", SBendSpec(L=1.0, angle=0.01, nst=4, bend_model=:drift_kick)),
        ("drift-kick body, 0.5 rad per body step", SBendSpec(L=1.0, angle=1.0, nst=1, bend_model=:drift_kick),
         (:_ROUNDING_EDGE_DK_DESIGN_TERM, :outside)),
        ("drift-kick body, integrator order 4", SBendSpec(L=1.0, angle=0.1, nst=3, integrator_order=4, bend_model=:drift_kick)),
        ("drift-kick combined-function body", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=4, bend_model=:drift_kick)),
        ("curved multipole, K0 at h/2 (the drift-kick body)", MultipoleSpec(L=1.0, h=0.1, kn=(0.05,), nst=4)),
        ("curved multipole, K0 under h/2 (the plain body)", MultipoleSpec(L=1.0, h=0.1, kn=(0.0499,), nst=4)),
        # Plan step 9b, unit WB: the body's path-length excess where its chord form acts at weak fields (the
        # rounding triage's weak bend, `dphi / b0`, 282 to 2.69e6 ulps of z's scale from exact before; its
        # Float32 class violated at 1e-5 rad), without pole faces (the faced 1e-9 rows are above): sector
        # bends of 1e-5, 1e-7 and 1e-9 rad, a straight-frame bend of b0 = 2e-9, and a weak curved frame on
        # both sides of `_lattice_bend`'s switch |b0| = |h|/2 (the departure form and the frame-arc form).
        ("sbend angle 1e-5, no pole faces", SBendSpec(L=0.5, angle=1.0e-5)),
        ("sbend angle 1e-7, no pole faces", SBendSpec(L=0.5, angle=1.0e-7)),
        ("sbend angle 1e-9, no pole faces", SBendSpec(L=0.5, angle=1.0e-9)),
        ("straight-frame bend b0 2e-9", SBendSpec(L=0.5, h=0.0, b0=2.0e-9)),
        ("weak curved frame h 2e-5, b0 1.1e-5 (departure form)", SBendSpec(L=0.5, h=2.0e-5, b0=1.1e-5)),
        ("weak curved frame h 2e-5, b0 0.9e-5 (frame-arc form)", SBendSpec(L=0.5, h=2.0e-5, b0=0.9e-5)),
        # Plan step 9b fix unit FXR (the review's lead R1-3): where unit WB's chord form acted hardest, a STRAIGHT
        # magnet with a dipole component at a moderate b0 (the curved body's class: `curved` reads b0). No row ran
        # one until now, and on 76e8c4a the quadrupole's class was violated there, CPU against CUDA z 687 / 728
        # ulps of scale (Float64 / Float32) against 128, z 218 / 183 from its 256-bit result on both backends.
        ("straight quadrupole with b0 0.01, order 4 (the chord form)", QuadrupoleSpec(L=0.4, k1=1.7, b0=0.01, nst=4, integrator_order=4)),
        ("straight sextupole with b0 -0.02, order 4 (the chord form)", SextupoleSpec(L=0.3, k2=5.0, b0=-0.02, nst=3, integrator_order=4)),
        # Plan step 9b fix unit FXR (the review's lead R1-2): the drift-kick body under the Forest-Ruth integrator, a
        # regime of its own (`_DK_ORDER4_BOUND`; the kicks' design terms stay in the departure): the review's instance
        # (k1 1.0, nst 3: CPU-CUDA px 390 / 432 against the curved body's 128, which it read until now), k1 0.3, the
        # measured grid's worst (k1 3, nst 6, at the 1.2 rad per pass edge), a pure dipole at 0.6 rad per step (z 176
        # against 128 in Float64), and each side of the three edges of its range (`_ROUNDING_EDGE_DK_DESIGN_TERM`,
        # `_ROUNDING_EDGE_DK_STEP_FOCUSING`, `_ROUNDING_EDGE_BEND_PASS`), built from the constants with a relative margin
        # of 1e-6 inside and 1e-5 outside (the guard reads a product of the precision's fields). Plan step 9d unit O4:
        # the design takes the full kick, so the kicks' design terms no longer round in the departure; the rows read
        # (CPU-CUDA, every count, Float64 / Float32) the review's instance 67 / 88.5, k1 0.3 11 / 11, the grid's worst
        # row 1136 / 960 (the point's third-turn scale collapse, where no kernel holding its state in the precision
        # reaches 128), the pure dipole at 0.6 rad per step z 88 / 100, each edge's inside row at most 59, the regime's
        # bound 8192 / 4096 then, 8192 / 8192 since fix unit FX1's grid (`_DK_ORDER4_BOUND`, `_DK_ORDER4_WHY`).
        ("drift-kick body under Forest-Ruth, k1 1.0, nst 3 (R1-2)", SBendSpec(L=1.0, angle=0.1, k1=1.0, nst=3, integrator_order=4, bend_model=:drift_kick),
         (:_ROUNDING_EDGE_DK_EXTRA_CONTENT, :inside)),
        # the second review pass (R2-1): content beyond the dipole and a normal gradient is UNMEASURED: a skew
        # gradient (its design terms in y and py; k1s 6 to 10 turn the map sensitive) and a sextupole. A row whose
        # point's beam dies (k2 100 at 0.4 rad per step) cannot stand here: every row's contract status is read,
        # and a dead beam fails it even CPU against CPU (validation/tracking_backend_consistency.jl, fix unit FXR's
        # second task); the suite holds that instance UNMEASURED by name instead.
        ("drift-kick body under Forest-Ruth with a skew gradient k1s 1, 0.1 rad per step",
         SBendSpec(L=1.0, angle=0.3, k1s=1.0, nst=3, integrator_order=4, bend_model=:drift_kick), (:_ROUNDING_EDGE_DK_EXTRA_CONTENT, :outside)),
        ("drift-kick body under Forest-Ruth with a sextupole k2 5", SBendSpec(L=1.0, angle=0.1, k2=5.0, nst=3, integrator_order=4, bend_model=:drift_kick),
         (:_ROUNDING_EDGE_DK_EXTRA_CONTENT, :outside)),
        # (R2-5) the dipole alone keeps the curved body's class up to 0.07 rad per body step (|h| times the
        # Forest-Ruth drift _FR_D1 hstep, at nst 3: angle = 3 turn / _FR_D1), the regime's bound above it
        ("drift-kick pure dipole under Forest-Ruth at the 0.07 rad per body step edge",
         SBendSpec(L=1.0, angle=_ROUNDING_EDGE_DK_DIPOLE_TURN * (1 - 1.0e-6) * 3 / max(abs(_FR_D1), abs(_FR_D2)), nst=3, integrator_order=4,
                   bend_model=:drift_kick), (:_ROUNDING_EDGE_DK_DIPOLE_TURN, :inside)),
        ("drift-kick pure dipole under Forest-Ruth beyond the 0.07 rad per body step edge",
         SBendSpec(L=1.0, angle=_ROUNDING_EDGE_DK_DIPOLE_TURN * (1 + 1.0e-5) * 3 / max(abs(_FR_D1), abs(_FR_D2)), nst=3, integrator_order=4,
                   bend_model=:drift_kick), (:_ROUNDING_EDGE_DK_DIPOLE_TURN, :outside)),
        ("drift-kick body under Forest-Ruth, k1 0.3, nst 3", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=3, integrator_order=4, bend_model=:drift_kick)),
        ("drift-kick body under Forest-Ruth, k1 3, nst 6, at the 1.2 rad per pass edge (the grid's worst)",
         SBendSpec(L=1.0, h=edge_in(_ROUNDING_EDGE_BEND_PASS), b0=edge_in(_ROUNDING_EDGE_BEND_PASS), k1=3.0, nst=6, integrator_order=4, bend_model=:drift_kick)),
        ("drift-kick pure dipole under Forest-Ruth, 0.6 rad per step, at the 1.2 rad per pass edge",
         SBendSpec(L=1.0, h=edge_in(_ROUNDING_EDGE_BEND_PASS), b0=edge_in(_ROUNDING_EDGE_BEND_PASS), nst=2, integrator_order=4, bend_model=:drift_kick),
         (:_ROUNDING_EDGE_BEND_PASS, :inside)),
        ("drift-kick pure dipole under Forest-Ruth, beyond the 1.2 rad per pass edge",
         SBendSpec(L=1.0, h=_ROUNDING_EDGE_BEND_PASS * (1 + 1.0e-6), b0=_ROUNDING_EDGE_BEND_PASS * (1 + 1.0e-6), nst=2, integrator_order=4,
                   bend_model=:drift_kick), (:_ROUNDING_EDGE_BEND_PASS, :outside)),
        # q = |k1 + h K0| |h| hstep^3 at angle 0.3 in one step: k1 = q / 0.3 - 0.09
        ("drift-kick body under Forest-Ruth, its design term at the 0.25 rad per step edge",
         SBendSpec(L=1.0, angle=0.3, k1=_ROUNDING_EDGE_DK_DESIGN_TERM * (1 - 1.0e-6) / 0.3 - 0.09, nst=1, integrator_order=4, bend_model=:drift_kick),
         (:_ROUNDING_EDGE_DK_DESIGN_TERM, :inside)),
        ("drift-kick body under Forest-Ruth, its design term beyond the 0.25 rad per step edge",
         SBendSpec(L=1.0, angle=0.3, k1=_ROUNDING_EDGE_DK_DESIGN_TERM * (1 + 1.0e-5) / 0.3 - 0.09, nst=1, integrator_order=4, bend_model=:drift_kick),
         (:_ROUNDING_EDGE_DK_DESIGN_TERM, :outside)),
        # |k1 + h K0| hstep^2 at angle 0.03 in one step: k1 = focusing - 0.0009
        ("drift-kick body under Forest-Ruth, its step focusing at the edge 1",
         SBendSpec(L=1.0, angle=0.03, k1=_ROUNDING_EDGE_DK_STEP_FOCUSING * (1 - 1.0e-6) - 0.0009, nst=1, integrator_order=4, bend_model=:drift_kick),
         (:_ROUNDING_EDGE_DK_STEP_FOCUSING, :inside)),
        ("drift-kick body under Forest-Ruth, its step focusing beyond the edge 1",
         SBendSpec(L=1.0, angle=0.03, k1=_ROUNDING_EDGE_DK_STEP_FOCUSING * (1 + 1.0e-5) - 0.0009, nst=1, integrator_order=4, bend_model=:drift_kick),
         (:_ROUNDING_EDGE_DK_STEP_FOCUSING, :outside)),
        # Plan step 9d fix unit FX1 (the second review pass's leads R2-1 and R2-4): the order-2 drift-kick body's
        # regime (`_DK_ORDER2_BOUND`) and the two edges every drift-kick class reads. R2-1's instance (CPU-CUDA px
        # 680 / 944 against the curved body's 128 it read until FX1), the order-2 grid's worst (angle 0.3, nst 4,
        # k1 1, K0 at the 0.001 h mismatch edge: 1408 / 1728), each side of the order-2 edges (the turn per pass,
        # the dipole alone's turn per body step; the design term and the step focusing inside, their outside rows
        # above), each side of the kick dipole's mismatch edge (under Forest-Ruth, k1 1, h 0.1), and each side of
        # the survival edge: the defocusing gradient at which the on-axis particle's largest px or h x over the class's
        # three turns reaches 0.4 (`dk_departure_k1`, bisected in the row's precision; the beam lives on both
        # sides, it dies near px 0.9 at k1 -4 and beyond).
        ("drift-kick body at order 2, k1 1.0, nst 6, 0.3 rad per pass (R2-1)", SBendSpec(L=1.0, angle=0.3, k1=1.0, nst=6, bend_model=:drift_kick)),
        ("drift-kick body at order 2, k1 1, nst 4, its kick dipole at the 0.001 h mismatch edge (the order-2 grid's worst)",
         MultipoleSpec(L=1.0, h=0.3, kn=(0.3 * (1 + _ROUNDING_EDGE_DK_DIPOLE_MISMATCH * (1 - 1.0e-3)), 1.0), nst=4),
         (:_ROUNDING_EDGE_DK_DIPOLE_MISMATCH, :inside)),
        ("drift-kick body under Forest-Ruth, k1 1, its kick dipole at the 0.001 h mismatch edge",
         MultipoleSpec(L=1.0, h=0.1, kn=(0.1 * (1 - _ROUNDING_EDGE_DK_DIPOLE_MISMATCH * (1 - 1.0e-3)), 1.0), nst=3, integrator_order=4),
         (:_ROUNDING_EDGE_DK_DIPOLE_MISMATCH, :inside)),
        ("drift-kick body under Forest-Ruth, k1 1, its kick dipole beyond the 0.001 h mismatch edge",
         MultipoleSpec(L=1.0, h=0.1, kn=(0.1 * (1 - _ROUNDING_EDGE_DK_DIPOLE_MISMATCH * (1 + 1.0e-3)), 1.0), nst=3, integrator_order=4),
         (:_ROUNDING_EDGE_DK_DIPOLE_MISMATCH, :outside)),
        ("drift-kick body at order 2, k1 0.3, nst 4, at the 1 rad per pass edge",
         SBendSpec(L=1.0, h=edge_in(_ROUNDING_EDGE_DK_ORDER2_PASS), b0=edge_in(_ROUNDING_EDGE_DK_ORDER2_PASS), k1=0.3, nst=4, bend_model=:drift_kick),
         (:_ROUNDING_EDGE_DK_ORDER2_PASS, :inside)),
        ("drift-kick body at order 2, k1 0.3, nst 4, beyond the 1 rad per pass edge",
         SBendSpec(L=1.0, h=_ROUNDING_EDGE_DK_ORDER2_PASS * (1 + 1.0e-6), b0=_ROUNDING_EDGE_DK_ORDER2_PASS * (1 + 1.0e-6), k1=0.3, nst=4,
                   bend_model=:drift_kick), (:_ROUNDING_EDGE_DK_ORDER2_PASS, :outside)),
        # the dipole alone at order 2 turns |h| hstep / 2 per body step: at nst 3, angle = 6 turn
        ("drift-kick pure dipole at order 2 at the 0.05 rad per body step edge",
         SBendSpec(L=1.0, angle=_ROUNDING_EDGE_DK_ORDER2_DIPOLE_TURN * (1 - 1.0e-6) * 6, nst=3, bend_model=:drift_kick),
         (:_ROUNDING_EDGE_DK_ORDER2_DIPOLE_TURN, :inside)),
        ("drift-kick pure dipole at order 2 beyond the 0.05 rad per body step edge",
         SBendSpec(L=1.0, angle=_ROUNDING_EDGE_DK_ORDER2_DIPOLE_TURN * (1 + 1.0e-5) * 6, nst=3, bend_model=:drift_kick),
         (:_ROUNDING_EDGE_DK_ORDER2_DIPOLE_TURN, :outside)),
        ("drift-kick body at order 2, its design term at the 0.25 rad per step edge",
         SBendSpec(L=1.0, angle=0.3, k1=_ROUNDING_EDGE_DK_DESIGN_TERM * (1 - 1.0e-6) / 0.3 - 0.09, nst=1, bend_model=:drift_kick),
         (:_ROUNDING_EDGE_DK_DESIGN_TERM, :inside)),
        ("drift-kick body at order 2, its step focusing at the edge 1",
         SBendSpec(L=1.0, angle=0.03, k1=_ROUNDING_EDGE_DK_STEP_FOCUSING * (1 - 1.0e-6) - 0.0009, nst=1, bend_model=:drift_kick),
         (:_ROUNDING_EDGE_DK_STEP_FOCUSING, :inside)),
        ("drift-kick body at order 2, its on-axis particle at the 0.4 survival edge",
         SBendSpec(L=1.0, angle=0.3, k1=dk_departure_k1(_ROUNDING_EDGE_DK_DESIGN_DEPARTURE * (1 - 1.0e-4)), nst=4, bend_model=:drift_kick),
         (:_ROUNDING_EDGE_DK_DESIGN_DEPARTURE, :inside)),
        ("drift-kick body at order 2, its on-axis particle beyond the 0.4 survival edge",
         SBendSpec(L=1.0, angle=0.3, k1=dk_departure_k1(_ROUNDING_EDGE_DK_DESIGN_DEPARTURE * (1 + 1.0e-4)), nst=4, bend_model=:drift_kick),
         (:_ROUNDING_EDGE_DK_DESIGN_DEPARTURE, :outside)),
        ("solenoid kn", SolenoidSpec(L=0.8, ks=0.3, kn=(0.0, 0.2), nst=2)),
        ("solenoid kn, 1.1 rad per body step", SolenoidSpec(L=0.8, ks=11.0, kn=(0.0, 0.2), nst=2)),
        ("solenoid at the 3.14 rad per step edge", SolenoidSpec(L=2.0, ks=edge_in(_ROUNDING_EDGE_SOLENOID_STEP)),
         (:_ROUNDING_EDGE_SOLENOID_STEP, :inside)),
        ("solenoid beyond the 3.14 rad per step edge", SolenoidSpec(L=2.0, ks=_ROUNDING_EDGE_SOLENOID_STEP * (1 + 1.0e-6)),
         (:_ROUNDING_EDGE_SOLENOID_STEP, :outside)),
        # thin kicks and cavities
        ("thin skew+normal quad", ThinQuadrupoleSpec(k1l=0.05, k1sl=0.02)),
        ("rf thick", ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=PMASS_EV, phase=0.3, L=0.5)),
        # a lone cavity in a task is surveyed by its own length (the task's class, R1-2); the BARE
        # kernels, reachable through `track!` on a compiled op, are their own rows
        ("rf zero voltage, thin", ThinRFCavitySpec(400.8e6; voltage=0.0, e0=275.0e9, mc2=PMASS_EV)),
        ("rf zero voltage, thick", ThinRFCavitySpec(400.8e6; voltage=0.0, e0=275.0e9, mc2=PMASS_EV, L=0.5)),
        _cross_backend_runtime_rows(P, 100.0)...,
        ("rf modulated", ThinRFCavitySpec(197.0e6; strength=1.0e-4, gamma0=reference_gamma(51.1e6, 0.511e6),
                                          phase_noise=TurnTable(T[0.02 * cos(2pi * k / 5) for k in 1:16]; name="regime_rf_phase"),
                                          strength_noise=WhiteNoise(5.0e-3; rng_id=fresh_id()))),
        ("crab modulated", ThinCrabCavitySpec{2}(197.0e6; strengthX=(1.0e-5, -2.0e-6), strengthY=(3.0e-6, 0.0), phase=(0.0, 0.2),
                                                 phase_noise=(WhiteNoise(2.0e-3; rng_id=fresh_id()), nothing))),
        ("thin crab at the harmonic edge", ThinCrabCavitySpec(; frequency=1.0e8, strengthX=ntuple(i -> 1.0 / i, _ROUNDING_EDGE_CRAB_HARMONICS),
                                                             strengthY=ntuple(i -> 0.5 / i, _ROUNDING_EDGE_CRAB_HARMONICS),
                                                             phase=ntuple(i -> 0.1 * i, _ROUNDING_EDGE_CRAB_HARMONICS)),
         (:_ROUNDING_EDGE_CRAB_HARMONICS, :inside)),
        ("thin crab beyond the harmonic edge", ThinCrabCavitySpec(; frequency=1.0e8, strengthX=ntuple(i -> 1.0 / i, _ROUNDING_EDGE_CRAB_HARMONICS + 1)),
         (:_ROUNDING_EDGE_CRAB_HARMONICS, :outside)),
        ("thin crab at the strength edge", ThinCrabCavitySpec(; frequency=1.0e8, strengthX=(_ROUNDING_EDGE_CRAB_STRENGTH, 0.5 * _ROUNDING_EDGE_CRAB_STRENGTH),
                                                             strengthY=(0.25 * _ROUNDING_EDGE_CRAB_STRENGTH, 0.0), phase=(0.0, 0.1)),
         (:_ROUNDING_EDGE_CRAB_STRENGTH, :inside)),
        ("thin crab beyond the strength edge", ThinCrabCavitySpec(; frequency=1.0e8, strengthX=(_ROUNDING_EDGE_CRAB_STRENGTH * (1 + 1.0e-6), 0.0)),
         (:_ROUNDING_EDGE_CRAB_STRENGTH, :outside)),
        ("accelerating cavity thick", ThinAcceleratingCavitySpec(1.3e9; voltage=25.0e6, e0=1.0e9, mc2=EMASS_EV, L=0.5)),
        ("accelerating cavity zero voltage, thin", ThinAcceleratingCavitySpec(1.3e9; voltage=0.0, e0=1.0e9, mc2=EMASS_EV)),
        ("accelerating cavity zero voltage, thick", ThinAcceleratingCavitySpec(1.3e9; voltage=0.0, e0=1.0e9, mc2=EMASS_EV, L=0.5)),
        ("corrector zero length", CorrectorSpec(L=0.0, hkick=0.002, vkick=-0.001)),
        ("ptc cavity zero length", RFCavitySpec(L=0.0, frequency=197.0e6, strength=0.003, phase=0.2, gamma0=3.2)),
        ("ptc crab cavity zero length", CrabCavitySpec(L=0.0, frequency=197.0e6, strengthX=0.002, strengthY=-0.001, gamma0=3.2)),
        # radiation: excitation, the maps (the regime guard), the identity
        ("radiation exciting", LumpedRadSpec(damping_turns=(1000.0, 1000.0, 500.0), emit=(1.0e-4, 8.0e-5, 1.0e-2) .^ 2)),
        ("radiation exciting in maps", LumpedRadSpec(; damping_turns=(10.0, 20.0, 30.0), emit=(1.0e-4, 8.0e-5, 1.0e-2) .^ 2, maps...)),
        ("radiation damping in maps", LumpedRadSpec(; damping_turns=(10.0, 20.0, 30.0), is_excitation=false, maps...)),
        ("radiation neither", LumpedRadSpec(damping_turns=(1000.0, 1000.0, 500.0), is_damping=false, is_excitation=false)),
        # strong beams: the virtual drifts, the elliptic beam, beams round at the IP only (the regime guard)
        ("strong beam chromatic", GaussianStrongBeamSpec(; ns=1, thin=_thin_strong_beam_spec(; kbb=1.0e-4, beta=(1.0, 1.0), sigma=(1.0e-3, 1.0e-3), virtual_drift=ChromaticDrift()))),
        ("strong beam chromatic, 3 slices", GaussianStrongBeamSpec(; thin=_thin_strong_beam_spec(; kbb=1.0e-4, beta=(1.0, 1.0), sigma=(1.0e-3, 1.0e-3), virtual_drift=ChromaticDrift()),
                                                                ns=3, sigz=7.0e-3, slice_method=:equal_area)),
        ("strong beam elliptic chromatic", GaussianStrongBeamSpec(; ns=1, thin=_thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0, beta=(0.82, 0.075), alpha=(0.01, -0.02), sigma=(110.0e-6, 12.0e-6),
                                                 virtual_drift=ChromaticDrift()))),
        ("strong beam exact", GaussianStrongBeamSpec(; ns=1, thin=_thin_strong_beam_spec(; kbb=1.0e-4, beta=(1.0, 1.0), sigma=(1.0e-3, 1.0e-3), virtual_drift=ExactHamiltonianDrift()))),
        ("strong beam elliptic", GaussianStrongBeamSpec(; ns=1, thin=_thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0, beta=(0.82, 0.075), alpha=(0.01, -0.02), sigma=(110.0e-6, 12.0e-6)))),
        ("strong beam elliptic exact", GaussianStrongBeamSpec(; ns=1, thin=_thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0, beta=(0.82, 0.075), alpha=(0.01, -0.02), sigma=(110.0e-6, 12.0e-6),
                                                 virtual_drift=ExactHamiltonianDrift()))),
        ("strong beam round at IP, alpha (F-118)", GaussianStrongBeamSpec(; ns=1, thin=_thin_strong_beam_spec(; kbb=1.0e-8, beta=(1.0, 1.0), alpha=(0.5, 0.0), sigma=(1.0e-4, 1.0e-4)))),
        ("strong beam round at IP, beta (F-118)", GaussianStrongBeamSpec(; ns=1, thin=_thin_strong_beam_spec(; kbb=1.0e-8, beta=(1.0, 0.1), sigma=(1.0e-4, 1.0e-4)))),
        ("strong beam round at IP, x-py (F-118)", GaussianStrongBeamSpec(; ns=1, thin=_thin_strong_beam_spec(; kbb=1.0e-8, covariance=coupled))),
        # nearly round beams (plan step 7; the owner's answer of 2026-12-07 to plan step 6's question 7):
        # the regime edge on the kernel's roundness eta, both sides, the series blend, the drifts
        ("strong beam near round, eta 0.002", near_round(0.002)),
        ("strong beam near round at the 0.01 eta edge", near_round(_ROUNDING_EDGE_NEAR_ROUND_ETA * (1 - 1.0e-9)),
         (:_ROUNDING_EDGE_NEAR_ROUND_ETA, :inside)),
        ("strong beam near round beyond the 0.01 eta edge", near_round(_ROUNDING_EDGE_NEAR_ROUND_ETA * (1 + 1.0e-6)),
         (:_ROUNDING_EDGE_NEAR_ROUND_ETA, :outside)),
        ("strong beam near round, eta 0.001", near_round(0.001)),
        ("strong beam near round, eta 5e-4", near_round(5.0e-4)),
        ("strong beam near round, eta 3e-4 (the series blend)", near_round(3.0e-4)),
        ("strong beam near round, eta 0.002, exact drift", near_round(0.002; virtual_drift=ExactHamiltonianDrift())),
        ("strong beam near round, eta 0.002, chromatic drift", near_round(0.002; virtual_drift=ChromaticDrift())),
        ("strong beam round at IP, 3 slices (F-118)",
         GaussianStrongBeamSpec(; thin=_thin_strong_beam_spec(; kbb=1.0e-8, beta=(1.0, 1.0), alpha=(0.5, 0.0), sigma=(1.0e-4, 1.0e-4)),
                                ns=3, sigz=7.0e-3, slice_method=:equal_area)),
        # linear maps
        ("chromaticity kick with zeta", ChromaticityKickSpec(xi=(1.2, -0.8), beta=(0.82, 0.075), alpha=(0.01, -0.02),
                                                             zeta=(0.002, -0.001, 0.0, 0.0), eta=(0.001, 0.0, -0.001, 0.0),
                                                             R=(0.001, -0.0005, 0.0003, 0.0007))),
        ("linear6d z-pz row", Linear6DSpec(matrix=zpz_map)),
        ("linear6d particle tunes", Linear6DSpec(; beta1=(0.82, 0.075, 91.0), beta2=(0.8, 0.072, 90.0), alpha1=(0.01, -0.02, 0.0),
                                                 alpha2=(0.0, 0.0, 0.0), dmu=(0.08, 0.12, 0.02),
                                                 particle_tunes=(nux=0.0127, nuz=-0.0031))),
        ("crab dispersion zero", CrabDispersionSpec(zeta1=0.0)),
        ("momentum dispersion zero", MomentumDispersionSpec(eta1=0.0)),
        ("patch", PatchSpec(dx=1.0e-5, dz=2.0e-5, angle_x=1.0e-4, angle_s=0.01)),
        ("patch at the angle edge", PatchSpec(angle_x=edge_in(_ROUNDING_EDGE_PATCH_ANGLE), angle_y=edge_in(_ROUNDING_EDGE_PATCH_ANGLE), angle_s=edge_in(_ROUNDING_EDGE_PATCH_ANGLE)),
         (:_ROUNDING_EDGE_PATCH_ANGLE, :inside)),
        ("patch beyond the angle edge", PatchSpec(angle_y=_ROUNDING_EDGE_PATCH_ANGLE * (1 + 1.0e-6)), (:_ROUNDING_EDGE_PATCH_ANGLE, :outside)),
        ("patch at the offset edge", PatchSpec(dx=edge_in(_ROUNDING_EDGE_PATCH_OFFSET), dy=edge_in(_ROUNDING_EDGE_PATCH_OFFSET), dz=edge_in(_ROUNDING_EDGE_PATCH_OFFSET)),
         (:_ROUNDING_EDGE_PATCH_OFFSET, :inside)),
        ("patch beyond the offset edge", PatchSpec(dz=_ROUNDING_EDGE_PATCH_OFFSET * (1 + 1.0e-6)), (:_ROUNDING_EDGE_PATCH_OFFSET, :outside)),
        ("xy coupling at the edge", XYCouplingSpec(r1=edge_in(_ROUNDING_EDGE_XY_COUPLING), r2=-edge_in(_ROUNDING_EDGE_XY_COUPLING), r3=edge_in(_ROUNDING_EDGE_XY_COUPLING), r4=edge_in(_ROUNDING_EDGE_XY_COUPLING)),
         (:_ROUNDING_EDGE_XY_COUPLING, :inside)),
        ("xy coupling beyond the edge", XYCouplingSpec(r1=_ROUNDING_EDGE_XY_COUPLING * (1 + 1.0e-6)), (:_ROUNDING_EDGE_XY_COUPLING, :outside)),
        # the half crossing angle in two measured ranges (plan step 7: up to 0.05 rad, the owner's
        # answer of 2026-12-07; SuperKEKB's 41.5 mrad inside the second)
        ("lorentz boost at the 0.03 rad edge", LorentzBoostSpec(edge_in(_ROUNDING_EDGE_BOOST)), (:_ROUNDING_EDGE_BOOST, :inside)),
        ("lorentz boost beyond the 0.03 rad edge", LorentzBoostSpec(_ROUNDING_EDGE_BOOST * (1 + 1.0e-6)), (:_ROUNDING_EDGE_BOOST, :outside)),
        ("lorentz boost at 41.5 mrad (SuperKEKB)", LorentzBoostSpec(0.0415)),
        ("lorentz boost at the 0.05 rad edge", LorentzBoostSpec(edge_in(_ROUNDING_EDGE_BOOST_MAX)), (:_ROUNDING_EDGE_BOOST_MAX, :inside)),
        ("lorentz boost beyond the 0.05 rad edge", LorentzBoostSpec(_ROUNDING_EDGE_BOOST_MAX * (1 + 1.0e-6)), (:_ROUNDING_EDGE_BOOST_MAX, :outside)),
        ("inverse lorentz boost at the 0.03 rad edge", RevLorentzBoostSpec(edge_in(_ROUNDING_EDGE_BOOST)), (:_ROUNDING_EDGE_BOOST, :inside)),
        ("inverse lorentz boost beyond the 0.03 rad edge", RevLorentzBoostSpec(_ROUNDING_EDGE_BOOST * (1 + 1.0e-6)), (:_ROUNDING_EDGE_BOOST, :outside)),
        ("inverse lorentz boost at 41.5 mrad (SuperKEKB)", RevLorentzBoostSpec(0.0415)),
        ("inverse lorentz boost at the 0.05 rad edge", RevLorentzBoostSpec(edge_in(_ROUNDING_EDGE_BOOST_MAX)), (:_ROUNDING_EDGE_BOOST_MAX, :inside)),
        ("inverse lorentz boost beyond the 0.05 rad edge", RevLorentzBoostSpec(_ROUNDING_EDGE_BOOST_MAX * (1 + 1.0e-6)), (:_ROUNDING_EDGE_BOOST_MAX, :outside)),
        # the frame wrappers and lines
        ("marker x_offset", MarkerSpec(x_offset=1.0e-4)),
        ("marker z_offset", MarkerSpec(z_offset=1.0e-3)),
        ("marker x_pitch", MarkerSpec(x_pitch=1.0e-3)),
        ("marker y_pitch at the 1 mrad edge", MarkerSpec(y_pitch=edge_in(_ROUNDING_EDGE_PITCH)), (:_ROUNDING_EDGE_PITCH, :inside)),
        ("marker y_pitch beyond the 1 mrad edge", MarkerSpec(y_pitch=_ROUNDING_EDGE_PITCH * (1 + 1.0e-6)), (:_ROUNDING_EDGE_PITCH, :outside)),
        ("marker y_pitch at the 10 mrad edge", MarkerSpec(y_pitch=edge_in(_ROUNDING_EDGE_PITCH_MAX)), (:_ROUNDING_EDGE_PITCH_MAX, :inside)),
        ("marker y_pitch beyond the 10 mrad edge", MarkerSpec(y_pitch=_ROUNDING_EDGE_PITCH_MAX * (1 + 1.0e-6)), (:_ROUNDING_EDGE_PITCH_MAX, :outside)),
        ("marker roll", MarkerSpec(tilt=1.5)),
        ("marker ref_tilt", MarkerSpec(ref_tilt=0.01)),
        ("marker ref_tilt 3.0", MarkerSpec(ref_tilt=3.0)),
        ("marker ref_tilt -2.0", MarkerSpec(ref_tilt=-2.0)),
        # A line of several rounding members is measured only as a line (fix unit FXB, the review's lead
        # R1-1): `line_bound`, its measurement times four in (Float64, Float32), the fourth entry. Measured
        # 2026-12-07 (RTX 4500 Ada, every turn count up to 3 and every measured count, the worst ulps of a
        # coordinate's scale; /tmp/claude-octopus-plan7/RC/logs/fxb_lines.log), Float64 / Float32:
        # line misaligned 5 / 6; FODO 20 / 22; FODO+sext 44 / 48; DBA 235 / 259 (px at 2 turns: its scale
        # passes near its smallest there); DBA+sext 141 / 139; TBA 115 / 97; TBA+sext 55 / 55.
        ("line misaligned", BeamLine("G", DriftSpec(L=0.5), QuadrupoleSpec(L=0.4, k1=1.7, nst=2); x_offset=1.0e-4), nothing,
         (32, 32)),
        ("line markers", BeamLine("M", MarkerSpec(), MarkerSpec())),
        # the cells validation/lattice_cells.jl and the suite judge (`_lattice_cell_specs`)
        ("lattice cell FODO", _lattice_cell_specs(:fodo), nothing, (128, 128)),
        ("lattice cell FODO+sext", _lattice_cell_specs(:fodo; sextupole=true), nothing, (256, 256)),
        ("lattice cell DBA", _lattice_cell_specs(:dba), nothing, (1024, 2048)),
        ("lattice cell DBA+sext", _lattice_cell_specs(:dba; sextupole=true), nothing, (1024, 1024)),
        ("lattice cell TBA", _lattice_cell_specs(:tba), nothing, (512, 512)),
        ("lattice cell TBA+sext", _lattice_cell_specs(:tba; sextupole=true), nothing, (256, 256)),
        # the lines test/suite/cuda.jl's CPU/CUDA readers judge (the wrapped-beam table's two sub-lines, the
        # two-beam attribution) and the backend-consistency script's composed line: measured as rows, so the
        # readers JUDGED before fix unit FXB stay JUDGED (the coordinator's ruling); cuda.jl builds its lines
        # from these rows (`_cross_backend_strong_beam_line`). Measured 2026-12-07 as the rows above
        # (/tmp/claude-octopus-plan7/RC/logs/fxb_lines2.log), Float64 / Float32: round between drifts 4 / 4;
        # elliptic between drifts 914.8 / 18.6; two beams 1427.2 / 34.1; the composed line 516 / 40.
        ("a round strong beam between drifts (cuda.jl sub-line)", _cross_backend_strong_beam_line(:round_between_drifts),
         nothing, (16, 16)),
        ("an elliptic strong beam between drifts, misaligned (cuda.jl sub-line)",
         _cross_backend_strong_beam_line(:elliptic_between_drifts), nothing, (4096, 128)),
        ("two strong beams in one misaligned line (cuda.jl attribution)", _cross_backend_strong_beam_line(:two_beams),
         nothing, (8192, 256)),
        ("the backend-consistency script's composed line", _cross_backend_composed_line(T), nothing, (4096, 256)),
        # the review's counterexample (R1-1): a thin lens imaging x onto px, then a 1 cm drift; x measured 512
        # ulps of its scale against a summed 24 -- a line nobody measures, which must read NOT JUDGED
        ("thin lens k1l 100 then a 1 cm drift (R1-1)", (ThinQuadrupoleSpec(k1l=100.0, k1sl=0.1), DriftSpec(L=0.01)),
         nothing, :not_measured),
        # the review's R1-7: a ulp-class lens (k1l = -100 with a skew part) and an EXACT one (+100) bringing px back
        # to its scale; px measured 512 to 768 ulps against the rounding member's 16 -- a line no row measures
        ("thin lens -100 with skew, then an exact +100 lens (R1-7)", (ThinQuadrupoleSpec(k1l=-100.0, k1sl=0.1),
                                                                      ThinQuadrupoleSpec(k1l=100.0)), nothing, :not_measured),
        # the transverse translation's first edge (fix unit FXE, the review's lead R1-8): the magnets whose field
        # leaves the displaced coordinate nearly unchanged (sextupole, octupole), at the edge and just beyond it
        ("sextupole translated at the 0.0001 m edge", SextupoleSpec(L=0.25, k2=6.0, nst=2, x_offset=edge_in(_ROUNDING_EDGE_TRANSLATION),
                                                                    y_offset=edge_in(_ROUNDING_EDGE_TRANSLATION)),
         (:_ROUNDING_EDGE_TRANSLATION, :inside)),
        ("octupole translated at the 0.0001 m edge", OctupoleSpec(L=0.15, k3=80.0, nst=2, x_offset=edge_in(_ROUNDING_EDGE_TRANSLATION),
                                                                  y_offset=edge_in(_ROUNDING_EDGE_TRANSLATION)),
         (:_ROUNDING_EDGE_TRANSLATION, :inside)),
        ("sextupole translated beyond the 0.0001 m edge", SextupoleSpec(L=0.25, k2=6.0, nst=2, x_offset=_ROUNDING_EDGE_TRANSLATION * (1 + 1.0e-6)),
         (:_ROUNDING_EDGE_TRANSLATION, :outside)),
        # the second range, up to 1 cm (the coordinator's follow-up of fix unit FXE): R1-8's two counterexamples
        # (x 128 and y 256 against 64) at its edge, judged within its own bound, and every kind the translated
        # rows cover there, and a 10 mrad pitch on a 1 m sextupole (a 5 mm pivot shift); beyond 1 cm unmeasured
        ("sextupole at x_offset 1 cm (R1-8)", SextupoleSpec(L=0.25, k2=6.0, nst=2, x_offset=edge_in(_ROUNDING_EDGE_TRANSLATION_MAX)),
         (:_ROUNDING_EDGE_TRANSLATION_MAX, :inside)),
        ("octupole at x and y offsets 1 cm (R1-8)", OctupoleSpec(L=0.15, k3=80.0, nst=2, x_offset=edge_in(_ROUNDING_EDGE_TRANSLATION_MAX),
                                                                 y_offset=edge_in(_ROUNDING_EDGE_TRANSLATION_MAX)),
         (:_ROUNDING_EDGE_TRANSLATION_MAX, :inside)),
        ("quadrupole with fringes at x and y offsets 1 cm", QuadrupoleSpec(L=0.4, k1=0.8, nst=2, fringe=:all, va=0.03, vs=1.0e-4,
                                                                           x_offset=edge_in(_ROUNDING_EDGE_TRANSLATION_MAX),
                                                                           y_offset=edge_in(_ROUNDING_EDGE_TRANSLATION_MAX)),
         (:_ROUNDING_EDGE_TRANSLATION_MAX, :inside)),
        ("multipole at y_offset 1 cm", MultipoleSpec(L=0.3, k1=0.5, k2=4.0, nst=2, y_offset=edge_in(_ROUNDING_EDGE_TRANSLATION_MAX)),
         (:_ROUNDING_EDGE_TRANSLATION_MAX, :inside)),
        ("marker at x_offset 1 cm", MarkerSpec(x_offset=edge_in(_ROUNDING_EDGE_TRANSLATION_MAX)), (:_ROUNDING_EDGE_TRANSLATION_MAX, :inside)),
        ("elliptic strong beam at x_offset 1 cm", GaussianStrongBeamSpec(; ns=1, x_offset=edge_in(_ROUNDING_EDGE_TRANSLATION_MAX),
            thin=_thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0, beta=(0.82, 0.075), alpha=(0.01, -0.02), sigma=(110.0e-6, 12.0e-6)))),
        ("sextupole of 1 m pitched by 10 mrad (a 5 mm pivot shift)", SextupoleSpec(L=1.0, k2=6.0, nst=2, x_pitch=edge_in(_ROUNDING_EDGE_PITCH_MAX))),
        ("sextupole translated beyond the 0.01 m edge", SextupoleSpec(L=0.25, k2=6.0, nst=2, x_offset=_ROUNDING_EDGE_TRANSLATION_MAX * (1 + 1.0e-6)),
         (:_ROUNDING_EDGE_TRANSLATION_MAX, :outside)),
        # a PITCHED frame carrying an offset takes the same edge (the coordinator's follow-up of fix unit FXE): the
        # frame's entry and exit displacements (the pivot's L/2 sin(pitch) included) read against it -- inside, a
        # 0.5 mrad pitch on a 0.25 m sextupole (6.25e-5 m); beyond, the same magnet pitched by 1 mrad at 1 cm
        ("pitched sextupole inside the 0.0001 m offset edge", SextupoleSpec(L=0.25, k2=6.0, nst=2, x_pitch=5.0e-4),
         (:_ROUNDING_EDGE_TRANSLATION, :inside)),
        ("pitched sextupole at x_offset 1 cm", SextupoleSpec(L=0.25, k2=6.0, nst=2, x_pitch=1.0e-3, x_offset=1.0e-2),
         (:_ROUNDING_EDGE_TRANSLATION_MAX, :outside)),     # 1 cm plus the pivot's 0.125 mm: beyond
        ("aperture killing", ApertureSpec(shape=:ellipse, x_limit=7.0e-5, y_limit=5.6e-5)),
    ]
    convert_element(e) = e isa ElementSpec ? P(e) : e isa Tuple ? map(P, e) : e
    return [(label=String(first(r)), element=convert_element(r[2]), edge=length(r) >= 3 ? r[3] : nothing,
             line_bound=length(r) >= 4 ? r[4] : nothing)
            for r in rows]
end

"""
    _cross_backend_composed_line(T=Float64; table_turns=16) -> Tuple

The composed line of `validation/tracking_backend_consistency.jl` (one source:
the script builds its line here, the regime table measures it as a row), every
registered kind's instance in one line, the two modulated cavities' turn tables
`table_turns` long and in `T` (the script's `max(OCTOPUS_CONTRACT_TURNS, 16)`;
16 at its default), each member built in `T` (`_cross_backend_in_precision`).
A line of many rounding members, judged only as the measured row "the
backend-consistency script's composed line" (fix unit FXB, the review's lead
R1-1; the coordinator's ruling that a reader JUDGED before stays JUDGED).
"""
function _cross_backend_composed_line(::Type{T}=Float64; table_turns::Integer=16) where {T<:AbstractFloat}
    line = (
        Linear6DSpec{Float64}(;
            beta1=(0.8, 0.072, 90.0),
            beta2=(0.82, 0.075, 91.0),
            alpha1=(0.0, 0.0, 0.0),
            alpha2=(0.01, -0.02, 0.0),
            dmu=(0.08, 0.12, 0.02),
        ),
        # Same registered kind, distinct indexed runtime: a kind-only census
        # cannot prove that this variant reaches the CPU/CUDA consumer.
        Linear6DSpec{Float64}(;
            beta1=(0.82, 0.075, 91.0), beta2=(0.8, 0.072, 90.0),
            alpha1=(0.01, -0.02, 0.0), alpha2=(0.0, 0.0, 0.0),
            dmu=(0.08, 0.12, 0.02), particle_tunes=(nux=0.0127, nuz=-0.0031),
        ),
        CrabDispersionSpec{Float64}(zeta1=0.02, zeta2=-0.01, zeta3=0.004, zeta4=0.002),
        MomentumDispersionSpec{Float64}(eta1=0.03, eta2=-0.006, eta3=0.002, eta4=0.01),
        XYCouplingSpec{Float64}(r1=0.01, r2=-0.003, r3=0.002, r4=0.004),
        LorentzBoostSpec(0.01),
        ThinCrabCavitySpec{2}(197.0e6;
            strengthX=(1.0e-5, -2.0e-6),
            strengthY=(3.0e-6, 0.0),
            phase=(0.0, 0.2),
        ),
        RevLorentzBoostSpec(0.01),
        ChromaticityKickSpec{Float64}(;
            xi=(1.2, -0.8),
            beta=(0.82, 0.075),
            alpha=(0.01, -0.02),
            zeta=(0.002, -0.001, 0.0, 0.0),
            eta=(0.001, 0.0, -0.001, 0.0),
            R=(0.001, -0.0005, 0.0003, 0.0007),
        ),
        # The one-slice strong beam: until the API cleanup (owner decision 6 and the
        # ruling of 2026-12-05) the bare thin kind, built through its internal
        # builder; the kind is now only the Gaussian element's stored kernel and a
        # standalone one in a line is refused by name, so the one-slice case is the
        # Gaussian with ns = 1, bit for bit the one-slice kernel (its CPU route and
        # its wrapped CUDA route below are the kernel's, measured here).
        GaussianStrongBeamSpec{Float64}(;
            kbb=1.0e-8,
            klum=1.0,
            beta=(0.82, 0.075),
            alpha=(0.01, -0.02),
            sigma=(110.0e-6, 12.0e-6),
            center=(2.0e-6, -1.0e-6, 0.0),
            angle=(0.0, 0.0, 0.0),
            ns=1,
        ),
        GaussianStrongBeamSpec{Float64}(;
            kbb=8.0e-9,
            klum=1.0,
            beta=(0.82, 0.075),
            alpha=(0.01, -0.02),
            sigma=(115.0e-6, 13.0e-6),
            center=(-1.0e-6, 1.5e-6, 0.0),
            angle=(0.0, 0.0, 0.0),
            ns=3,
            sigz=7.0e-3,
            slice_method=:equal_area,
        ),
        # The misaligned thin strong beam (fix M, 2026-10-18): a strong beam behind
        # a `MisalignedElement` reached the fused CUDA launch as a kernel argument
        # and failed it (`KernelError: passing non-bitstype argument`); it is now
        # lifted out through the wrapper and tracked by the wrapped-strong-beam
        # kernel (`_track_cuda_wrapped_strong_beam!`, src/track/strong_beam_track.jl),
        # which this instance exercises in the line and alone (the per-kind arm
        # below, tagged "(misaligned)"). The one-slice instance above, translated.
        GaussianStrongBeamSpec{Float64}(;
            kbb=1.0e-8,
            klum=1.0,
            beta=(0.82, 0.075),
            alpha=(0.01, -0.02),
            sigma=(110.0e-6, 12.0e-6),
            center=(2.0e-6, -1.0e-6, 0.0),
            angle=(0.0, 0.0, 0.0),
            ns=1,
            x_offset=1.0e-4,
        ),
        LumpedRadSpec{Float64}(;
            damping_turns=(4000.0, 4000.0, 2000.0),
            beta=(0.8, 0.072, 90.0),
            alpha=(0.0, 0.0, 0.0),
            emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.0),
            rng_id=101,
        ),
        # Every kind that declares ElementTrackingBackendConsistencyContract in
        # its metadata tracks here. The line used to carry 11 hand-picked kinds
        # while 18 declaring kinds — the whole thick-magnet family and every thin
        # element — were covered by neither this script nor the suite's
        # composed-cell testset; the tripwire after the contract definitions
        # fails the run when a newly declaring kind is not added (2026-08-05
        # audit, U21-5). Strengths are mild and the aperture generous: this is a
        # parity check, and a lost or wildly nonlinear particle tests less of the
        # map, not more.
        DriftSpec(L=0.35, h=0.02),
        QuadrupoleSpec(L=0.4, k1=0.8, nst=2, fringe=:all, va=0.03, vs=1.0e-4,
                       x_offset=1.0e-4),
        SextupoleSpec(L=0.25, k2=6.0, nst=2, tilt=0.01),
        OctupoleSpec(L=0.15, k3=80.0, nst=2),
        MultipoleSpec(L=0.3, k1=0.5, k2=4.0, nst=2, y_offset=1.0e-4),
        SBendSpec(L=1.1, angle=0.05, k1=0.2, e1=0.02, e2=0.015, fringe=:all,
                  nst=2, ref_tilt=0.05),
        SolenoidSpec(L=0.8, ks=0.3, kn=(0.0, 0.2), nst=2),
        # Derived pair, not hand-picked: the U14-4 reference-pair invariant rejected
        # (0.99, 100.0) from 2026-08-07 -- this script was un-runnable for three
        # days because the invariant's blast radius was not re-walked over the
        # validations that construct cavities. Since the API cleanup (owner
        # decisions 4 and 6, 2026-12-05) the cavity takes gamma0 alone and derives
        # beta0 at compile, bit for bit the reference_beta this call typed.
        ThinRFCavitySpec(197.0e6; strength=1.0e-4,
                         gamma0=reference_gamma(51.1e6, 0.511e6)),
        # The two cavities WITH turn-modulation rules (2026-10-16 neighbour audit,
        # S2-1). The bare cavities above cover the kernels; these cover what a
        # rule adds -- the `TurnModulated` wrap, its device conversion
        # (`adapt_structure` drops to the realised element at the launch) and the
        # per-turn `update_line` on the host -- which the Verification Matrix names
        # this script for and which no case here exercised. A white rule on a
        # fixed stream id (realised on the host, identically for both backends,
        # from the seed in force, the id, the turn and the slot) beside a table of
        # `table_turns` entries (the task refuses a shorter window, by name: the
        # line contracts run `turns` and the per-kind arm each instance's class
        # turns, 3 for both cavities since plan step 6, so the table covers the
        # larger, 16 at least), so a
        # stream rule and a table rule each ride both cavity kinds; mild
        # strengths, as for every element here. The wrap tripwire after the
        # coverage tripwire fails the run if a cavity kind compiles to no wrapper.
        ThinCrabCavitySpec{2}(197.0e6;
            strengthX=(1.0e-5, -2.0e-6),
            strengthY=(3.0e-6, 0.0),
            phase=(0.0, 0.2),
            phase_noise=(WhiteNoise(2.0e-3; rng_id=7001), nothing),
            strength_noise=(nothing, TurnTable(T[0.05 * sin(2pi * k / 7) for k in 1:table_turns];
                                               name="contract_crab_amp")),
        ),
        ThinRFCavitySpec(197.0e6; strength=1.0e-4,
                         gamma0=reference_gamma(51.1e6, 0.511e6),
                         phase_noise=TurnTable(T[0.02 * cos(2pi * k / 5) for k in 1:table_turns];
                                               name="contract_rf_phase"),
                         strength_noise=WhiteNoise(5.0e-3; rng_id=7002)),
        # The accelerating cavity is NOT here: it is single-pass by contract and
        # rides its own one-turn line below.
        PatchSpec(dx=1.0e-5, dz=2.0e-5, angle_x=1.0e-4, angle_s=0.01),
        MarkerSpec(),
        ThinMultipoleSpec(knl=(0.0, 0.05, 1.2)),
        ThinDipoleSpec(k0l=1.0e-3),
        ThinQuadrupoleSpec(k1l=0.05),
        ThinSextupoleSpec(k2l=1.2),
        HKickerSpec(hkick=1.0e-4),
        VKickerSpec(vkick=1.0e-4),
        KickerSpec(hkick=1.0e-4, vkick=-5.0e-5),
        # Distributed field maps: finite length and active fields make their
        # integration stages and the coupled crab longitudinal kick observable.
        CorrectorSpec(L=0.23, hkick=1.0e-4, vkick=-5.0e-5, nst=2),
        # The PTC cavities declare the line's ONE reference, the thin cavities'
        # gamma0 above: since plan step 6 (unit QE, owner answer 7) a PTC
        # cavity's gamma0 is a link of the line's reference chain, and the 22.4
        # these carried until then beside the thin ring cavities' 100 was refused
        # by name at the first `validate` (the review's leads R1-7 and R2-3).
        RFCavitySpec(L=0.31, frequency=197.0e6, strength=1.0e-4,
                     gamma0=reference_gamma(51.1e6, 0.511e6), phase=0.17, nst=2),
        CrabCavitySpec(L=0.29, frequency=197.0e6, strengthX=1.0e-5,
                       strengthY=-3.0e-6, gamma0=reference_gamma(51.1e6, 0.511e6), phase=-0.13, nst=2),
        ApertureSpec(shape=:ellipse, x_limit=1.0, y_limit=1.0),
    )
    return map(s -> _cross_backend_in_precision(s, T), line)
end

"""
    _cross_backend_strong_beam_line(which) -> ElementSpec{:line}

The strong-beam lines test/suite/cuda.jl's CPU/CUDA readers judge, one source
for those readers and the regime table's rows (fix unit FXB): `:round_between_drifts`
(a round one-slice beam between two 0.5 m drifts), `:elliptic_between_drifts`
(the 110 by 12 um beam between them, the line offset by 0.1 mm) and
`:two_beams` (two elliptic one-slice beams, kbb 1e-8 and 2e-8, around a 0.3 m
drift, the line offset by 0.1 mm). The kernels are the readers' (`_thin_strong_beam_spec`,
each placed as a one-slice Gaussian).
"""
function _cross_backend_strong_beam_line(which::Symbol)
    elliptic(; kw...) = _thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0, beta=(0.82, 0.075), alpha=(0.01, -0.02),
                                              sigma=(110.0e-6, 12.0e-6), kw...)
    one_slice(kernel) = GaussianStrongBeamSpec(; thin=kernel, ns=1)
    which === :round_between_drifts && return BeamLine("ip", DriftSpec(L=0.5),
        one_slice(_thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0, beta=(1.0, 1.0), sigma=(1.0e-4, 1.0e-4))), DriftSpec(L=0.5))
    which === :elliptic_between_drifts && return BeamLine("ipm", DriftSpec(L=0.5), one_slice(elliptic()), DriftSpec(L=0.5);
                                                          x_offset=1.0e-4)
    which === :two_beams && return BeamLine("two", one_slice(elliptic()), DriftSpec(L=0.3), one_slice(elliptic(kbb=2.0e-8));
                                            x_offset=1.0e-4)
    throw(ArgumentError("_cross_backend_strong_beam_line: the lines are :round_between_drifts, " *
                        ":elliptic_between_drifts and :two_beams; got $(repr(which))"))
end

"""
    _LATTICE_CELL_WORKING_POINTS

The quadrupole strengths of the FODO, DBA and TBA cells of
`validation/lattice_cells.jl`, the points its stability scan finds (the script
checks its scan against these and fails by name if they part): the cells are
rows of `_cross_backend_regime_instances` measured as lines, so the cells the
script judges are these.
"""
const _LATTICE_CELL_WORKING_POINTS = (fodo=(kq=1.6,), dba=(kf=1.5, kd=-1.1), tba=(kf=0.9, kd=-1.0))

"""
    _lattice_cell_specs(cell, point=_LATTICE_CELL_WORKING_POINTS[cell]; sextupole=false) -> Tuple

The specs of a lattice cell of `validation/lattice_cells.jl`, in order, nst 4
and integrator order 4 on every magnet (the ONE source of the cells: the script
builds its scan and its cells here, the regime table its measured rows):
`:fodo` (focus, drift, defocus, drift; `kq`), `:dba` (a double-bend achromat
wrapped in defocusing quadrupoles; `kf`, `kd`), `:tba` (a triple-bend
achromat; `kf`, `kd`), with a chromatic sextupole appended when `sextupole`.
"""
function _lattice_cell_specs(cell::Symbol, point=_LATTICE_CELL_WORKING_POINTS[cell]; sextupole::Bool=false)
    q(L, k) = QuadrupoleSpec(L=L, kn=(0.0, k), nst=4, integrator_order=4)
    b(L, angle) = SBendSpec(L=L, h=angle / L, b0=angle / L, nst=4, integrator_order=4)
    body = if cell === :fodo
        (q(0.3, point.kq), DriftSpec(L=1.2), q(0.3, -point.kq), DriftSpec(L=1.2))
    elseif cell === :dba
        d = DriftSpec(L=0.6)
        bend = b(1.0, 0.20)
        (q(0.25, point.kd), d, bend, d, q(0.35, point.kf), d, bend, d, q(0.25, point.kd))
    elseif cell === :tba
        d = DriftSpec(L=0.5)
        bend = b(0.9, 0.14)
        (q(0.25, point.kd), d, bend, d, q(0.3, point.kf), d, bend, d, q(0.3, point.kf), d, bend, d, q(0.25, point.kd))
    else
        throw(ArgumentError("_lattice_cell_specs: the cells are :fodo, :dba and :tba; got $(repr(cell))"))
    end
    sextupole || return body
    return (body..., SextupoleSpec(L=0.2, kn=(0.0, 0.0, 8.0), nst=4, integrator_order=4))
end

"""
    _segments_effectiveness(line, base) -> NamedTuple{(:passed, :message, :metrics)}

The consumer-boundary check of `CUDALaunchConfig(segments = ...)` (D11 of
docs/design/gpu_line_segments.md), run by `PublicConfigurationEffectivenessContract`
on CUDA: a line of three operations through a `TrackingTask` under `:auto` (one
fused launch a turn, `segments = 1` on its receipt), `MaxSegment(elements = 1)`
(three segments on the receipt, starts 1, 2, 3) and `SegmentCuts(2)` (the plan
cut before the second operation, on the `:tracking_turn_timing` receipt), each
tracked result bitwise equal to `:auto`'s; and a bare `track!` refusing
`SegmentCuts` by name before it tracks anything.
"""
function _segments_effectiveness(line, base)
    metrics = Dict{Symbol,Any}()
    run(seg) = begin
        rep = _contract_rep_for_backend(base, CUDABackend)
        audit = ExecutionAudit()
        with_execution_audit(audit) do
            execute!(TrackingTask(line; policy=CUDAExecutionPolicy(launch=CUDALaunchConfig(segments=seg)),
                                  loss_report=false), rep; turns=2)
            CUDA.synchronize()
        end
        (map(Array, coordinate_arrays(rep)), execution_receipts(audit))
    end
    fused(r) = [x.values for x in r if x.consumer === :cuda_fused_launch]
    timing(r) = only(x.values for x in r if x.consumer === :tracking_turn_timing)
    auto, ra = run(:auto)
    one_kernel = all(v -> v.segments == 1 && v.segment_starts == (1,), fused(ra))
    metrics[:auto_one_kernel] = one_kernel
    one_kernel || return (passed=false, message="`:auto` on a line that fits did not take one kernel", metrics=metrics)
    split, rs = run(MaxSegment(elements=1))
    n = length(line)
    cut = all(v -> v.segments == n && v.segment_starts == Tuple(1:n), fused(rs)) && !isempty(fused(rs))
    metrics[:max_segment_cut] = cut
    metrics[:max_segment_bitwise] = split == auto
    (cut && split == auto) || return (passed=false, metrics=metrics,
        message="`MaxSegment(elements = 1)` did not cut the launch into $(n) segments with the one kernel's result")
    named, rc = run(SegmentCuts(2))
    planned = timing(rc).segment_cuts == (2,) && timing(rc).fast_path === false && length(fused(rc)) == 2 * 2
    metrics[:segment_cuts_planned] = planned
    metrics[:segment_cuts_bitwise] = named == auto
    (planned && named == auto) || return (passed=false, metrics=metrics,
        message="`SegmentCuts(2)` did not cut the task's plan before the second operation with the one kernel's result")
    bare = _contract_rep_for_backend(base, CUDABackend)
    before = map(Array, coordinate_arrays(bare))
    refused = try
        track!(bare, Tuple(compile_runtime(s) for s in line), 1;
               policy=CUDAExecutionPolicy(launch=CUDALaunchConfig(segments=SegmentCuts(2))))
        false
    catch err
        err isa ArgumentError && occursin("resolved against a `TrackingTask`", sprint(showerror, err))
    end
    metrics[:bare_track_refused] = refused && before == map(Array, coordinate_arrays(bare))
    metrics[:bare_track_refused] || return (passed=false, metrics=metrics,
        message="a bare `track!` did not refuse `SegmentCuts` by name before tracking")
    return (passed=true, message="", metrics=metrics)
end

"""
    _cuda_split_point_lines(T) -> Vector{Tuple{String,Tuple}}

The lines of the CUDA split class's measurement point (`_CUDA_SPLIT_BOUNDS`,
src/track/Track.jl; docs/design/gpu_line_segments.md, D13), built in `T`, the
one source `validation/gpu_line_segments_split.jl` measures and
`_cuda_split_at_point` keys: the three lattice cells with a sextupole, the
stage-0 cycle of eight thin kinds eight times (64 operations), the BBSCL case L
ring at eight cells (81 operations, nst 1, order 2) and the mixed line where the
class's maximum lies (a FODO working point with two misaligned quadrupoles, a
ring cavity with a turn-table phase, two crab cavities with white phase and
turn-table amplitude noise, a tilted sextupole, a sector bend with `ref_tilt`,
pole faces and fringes, a thin multipole, a patch and a marker). Every cavity
declares a 275 GeV proton, the reference the script's beam carries.
"""
function _cuda_split_point_lines(::Type{T}) where {T<:AbstractFloat}
    P(s) = _cross_backend_in_precision(s, T)
    cell(c) = Tuple(P(s) for s in _lattice_cell_specs(c; sextupole=true))
    cycle = (DriftSpec(L=0.01), ThinQuadrupoleSpec(k1l=1e-5), ThinSextupoleSpec(k2l=1e-5), MarkerSpec(),
             XYCouplingSpec(r1=1e-5), MomentumDispersionSpec(eta1=1e-4), CrabDispersionSpec(zeta1=1e-4),
             ChromaticityKickSpec(xi=(1e-4, 2e-4), beta=(2, 4, 8)))
    stage0 = Tuple(P(cycle[mod1(i, length(cycle))]) for i in 1:64)
    # case L (validation/bbscl_comparison/octopus_lattice_bbscl.jl) at eight cells
    beta0, _ = reference_beta_gamma(275.0e9, PMASS_EV)
    ncell, angle = 8, 2pi / 16
    qf = P(QuadrupoleSpec(; L=0.5, k1=0.36, nst=1, integrator_order=2, fringe=:none))
    qd = P(QuadrupoleSpec(; L=0.5, k1=-0.36, nst=1, integrator_order=2, fringe=:none))
    sf = P(SextupoleSpec(; L=0.2, k2=1.0, nst=1, integrator_order=2, fringe=:none))
    sd = P(SextupoleSpec(; L=0.2, k2=-2.0, nst=1, integrator_order=2, fringe=:none))
    d18, d20 = P(DriftSpec(; L=1.8)), P(DriftSpec(; L=2.0))
    bend = P(SBendSpec(; L=3.0, angle=angle, nst=1, integrator_order=2, bend_fringe=true, fringe=:none))
    rf = P(ThinRFCavitySpec(320 * beta0 * 299792458.0 / (ncell * 15.0); voltage=2.0e6, e0=275.0e9, mc2=PMASS_EV,
                            charge=1, phase=0.0))
    case_l = (rf, ntuple(i -> (qf, sf, d18, bend, d20, qd, sd, d18, bend, d20)[mod1(i, 10)], 10 * ncell)...)
    # the mixed line
    nt = 64
    crab(sx, sy, ph, rng, table) = P(ThinCrabCavitySpec{2}(197.0e6; strengthX=sx, strengthY=sy, phase=ph,
        phase_noise=(WhiteNoise(2.0e-3; rng_id=rng), nothing),
        strength_noise=(nothing, TurnTable(T[table(k) for k in 1:nt]; name="split_point_crab_$(rng)"))))
    mixed = (P(ThinRFCavitySpec(beta0 * 299792458.0 * 320 / 120.0; voltage=2.0e6, e0=275.0e9, mc2=PMASS_EV, charge=1,
                                phase=0.0, phase_noise=TurnTable(T[0.02 * cos(2pi * k / 5) for k in 1:nt]; name="split_point_rf"))),
             P(QuadrupoleSpec(L=0.3, k1=1.6, nst=2, x_offset=1.0e-4, y_offset=-5.0e-5)),
             P(DriftSpec(L=0.35)),
             crab((1.0e-5, -2.0e-6), (3.0e-6, 0.0), (0.0, 0.2), 7101, k -> 0.05 * sin(2pi * k / 7)),
             P(ThinMultipoleSpec(knl=(0.0, 0.01, 1.2))),
             P(DriftSpec(L=0.35)),
             P(SextupoleSpec(L=0.2, k2=6.0, nst=2, tilt=0.01)),
             P(DriftSpec(L=0.35)),
             P(QuadrupoleSpec(L=0.3, k1=-1.6, nst=2, x_offset=-5.0e-5, y_offset=1.0e-4)),
             P(SBendSpec(L=0.3, angle=0.01, k1=0.05, e1=0.004, e2=0.003, fringe=:all, nst=2, ref_tilt=0.05)),
             P(PatchSpec(dx=1.0e-6, dz=2.0e-6, angle_x=1.0e-5, angle_s=0.01)),
             P(MarkerSpec()),
             P(DriftSpec(L=0.35)),
             crab((8.0e-6, 1.0e-6), (2.0e-6, 0.0), (0.1, 0.3), 7102, k -> 0.04 * cos(2pi * k / 9)),
             P(DriftSpec(L=0.35)))
    return Tuple{String,Tuple}[("FODO cell + sextupole", cell(:fodo)), ("DBA cell + sextupole", cell(:dba)),
                               ("TBA cell + sextupole", cell(:tba)), ("stage-0 cycle x 8", stage0),
                               ("BBSCL case L, 8 cells", case_l), ("mixed line", mixed)]
end

"""
    _cuda_split_stage0_fixture(T) -> Tuple

The stage-0 fixture of 1024 operations (the eight-kind cycle of
`validation/api_migration_preservation.jl`'s performance arm), built in `T`:
the large-tuple row's closure test (docs/design/gpu_line_segments.md, D14),
launched above the old one-kernel cap in two segments (Float32) and three
(Float64) under `segments = :auto`, its CPU-against-CUDA agreement held to a
bound stated in the test (test/suite/cuda.jl), not a row of the regime table.
"""
function _cuda_split_stage0_fixture(::Type{T}) where {T<:AbstractFloat}
    cycle = (DriftSpec{T}(L=0.01), ThinQuadrupoleSpec{T}(k1l=1e-5), ThinSextupoleSpec{T}(k2l=1e-5),
             MarkerSpec(numeric_type=T), XYCouplingSpec{T}(r1=1e-5), MomentumDispersionSpec{T}(eta1=1e-4),
             CrabDispersionSpec{T}(zeta1=1e-4), ChromaticityKickSpec{T}(xi=(1e-4, 2e-4), beta=(2, 4, 8)))
    return Tuple(cycle[mod1(i, length(cycle))] for i in 1:1024)
end

"""
    _cross_backend_in_precision(element, T) -> element

`element` built in the precision `T` for a cross-backend measurement in that
precision (`_cross_backend_regime_instances(T)`, the class testset's registry
examples): a spec with `numeric_type = T` (`_with_numeric_type`; the Gaussian
compiles its thin in its own type), a line with its members converted the same
way, its placements and its own keywords kept. In Float64 the element itself,
untouched (the rows as written). A runtime op or a turn table is built in `T`
by its row, not converted here.
"""
function _cross_backend_in_precision(spec, ::Type{T}) where {T}
    T === Float64 && return spec
    spec isa ElementSpec || throw(ArgumentError(
        "_cross_backend_in_precision: a $(nameof(typeof(spec))) is built in $(T) by its row, not converted"))
    spec isa ElementSpec{:line} || return _with_numeric_type(spec, T)
    params = copy(getfield(spec, :params))
    params[:entries] = LineEntry[LineEntry(_cross_backend_in_precision(getfield(e, :spec), T), copy(getfield(e, :path)),
                                           copy(getfield(e, :tags)), copy(getfield(e, :overrides)))
                                 for e in params[:entries]]
    params[:numeric_type] = T
    return ElementSpec{:line}(params)
end

"""
    _cross_backend_in_precision(element, BigFloat) -> element

The 256-bit reference of an instance built in `T` (`T` the element's stored
`numeric_type`, else `numeric_type(element)`): the exact problem the arm in
`T` solves (`docs/design/rounding_simplification.md`, section 3; the owner's
question 11 of the rounding simplification batch, 2026-12-11). Every stored
floating-point parameter is rounded through `T` first and then widened
exactly (`BigFloat(T(p))`; a Float64 instance's values are unchanged), at
every depth: nested specs, tuples, arrays, a line's members and its
placements' overrides, a turn table's entries (`TurnTable{BigFloat}`, its
`resolved_seed` kept), a white- or pink-noise rule's `sigma`
(`WhiteNoise{BigFloat}`, `PinkNoise{BigFloat}`: converted at use, `T(sigma)`,
so a stored Float64 would be a narrow leaf of the compiled reference), a
constant or array particle-tune source (to BigFloat for the same reason), an
`Irrational` (to its value in `T`). Integers (counts, seeds, stream ids),
functions and knob expressions are kept. So the reference runs the arm's
parameters and the distance it measures is the arithmetic of `T` alone; the
rounding of the literals to `T` is the physics of choosing `T`, which the
rounding triage reports as a column (the distance between this reference
and the literal one). Until 2026-12-11 a Float32 instance's widening kept
its Float64 literals and the reference ran the literal problem (unit M's
finding: half of case L's Float32 distance at 20 turns was the parameters'
rounding, `M/m3_f32_params.out`).

What the widening does not reach (code constants, written as Float64
literals in kernels and rounded to `T` by the arm while the reference
widens the Float64 value): `SQRTPI` and `SQRT2` in the strong beam's kick
(`faddeeva_w(::Complex{BigFloat})` names them with the round Gaussian's
series, the floors of that reference), and the order-4 kernels' Forest-Ruth
coefficients d1 and k1 (`_forest_ruth_coefficients`, src/elements/lattice_magnets.jl:
`T(_FR_D1)` and `T(_FR_K1)` rounded once, d2 and k2 formed from them exactly,
so the set is consistent in every T and the reference's 256-bit set is
consistent too). What remains between a Float32 arm and this reference is
d1's and k1's own rounding, an integrator whose fourth-order condition is off
by about eps(Float32), no longer a first-order error per step: until the
simplification batch's second session (unit U5, the owner's answer 1) the
kernels rounded all four constants one by one, `2 d1 + 2 d2` and `2 k1 + k2`
missed 1 in Float32, and the Float32 order-4 lines grew per pass against this
reference (unit U0's census, `U0/out/c3_fr_coeff.out`; after the fix,
`simplification_batch_s2_2026_12_11_evidence/U5/`).

A parameterized type this does not widen stays narrow in the compiled
reference and is red by name at the reference's leaf check (every float leaf
a BigFloat; `validation/rounding_triage.jl`, `verify_reference!`). The build
runs, and the reference runs, inside `_with_exact_reference`, which sets the
draw seam.
"""
function _cross_backend_in_precision(spec, ::Type{BigFloat})
    spec isa ElementSpec || throw(ArgumentError(
        "_cross_backend_in_precision: a $(nameof(typeof(spec))) is built in BigFloat by its row, not converted"))
    S = _widening_source_type(spec)
    widened = _widen_through(S, spec)
    spec isa ElementSpec{:line} || return _with_numeric_type(widened, BigFloat)
    params = copy(getfield(widened, :params))
    params[:entries] = LineEntry[LineEntry(_cross_backend_in_precision(getfield(e, :spec), BigFloat), copy(getfield(e, :path)),
                                           copy(getfield(e, :tags)), copy(getfield(e, :overrides)))
                                 for e in params[:entries]]
    params[:numeric_type] = BigFloat
    return ElementSpec{:line}(params)
end

# The type an instance was built in, the one its BigFloat widening rounds through.
function _widening_source_type(spec::ElementSpec)
    stored = get(getfield(spec, :params), :numeric_type, nothing)
    return stored isa Type ? stored : numeric_type(spec)
end

"""
    _widen_through(S, x) -> x

`x` with every floating-point value rounded through `S` (Float32 or Float64;
any other `S`, BigFloat when a reference is rebuilt at 512 bits, rounds
nothing) and every value read at use rather than at compile widened to
BigFloat: the helper of `_cross_backend_in_precision(element, BigFloat)`,
which lists what it reaches. A spec's own `numeric_type` is kept (the caller
sets it); a nested spec is rounded through the outer `S`, as its owner
compiles it in the owner's type. The methods for types defined after this
file sit beside their structs: `LineEntry` (src/elements/beam_line.jl), the
turn rules (src/elements/turn_modulated.jl), the particle-tune sources
(src/elements/particle_tunes.jl).
"""
_widen_through(::Type, x) = x
_widen_through(::Type{S}, x::AbstractFloat) where {S<:Union{Float32,Float64}} = oftype(x, S(x))
_widen_through(::Type{S}, x::Irrational) where {S<:Union{Float32,Float64}} = Float64(S(x))
_widen_through(::Type{S}, x::Tuple) where {S} = map(v -> _widen_through(S, v), x)
_widen_through(::Type{S}, x::NamedTuple) where {S} = map(v -> _widen_through(S, v), x)
_widen_through(::Type{S}, x::AbstractArray) where {S} = map(v -> _widen_through(S, v), x)
function _widen_through(::Type{S}, spec::ElementSpec{K}) where {S,K}
    params = Dict{Symbol,Any}(k => (k === :numeric_type ? v : _widen_through(S, v)) for (k, v) in getfield(spec, :params))
    haskey(params, :entries) && (params[:entries] = LineEntry[_widen_through(S, e) for e in params[:entries]])
    return ElementSpec{K}(params)
end
_widen_big(::Type{S}, x::AbstractFloat) where {S} = BigFloat(_widen_through(S, x))

"""
    _with_exact_reference(f, T) -> f()

The one entry that runs a 256-bit reference of an arm in `T` (Float32 or
Float64): `f` (the reference's build and its tracking) runs with the draw
seam set to `T` (`_DRAW_SHADOW`, src/math/counter_rng.jl), so a drawing
element in BigFloat draws the arm's numbers widened exactly and the draw
preflight lets the BigFloat line through. Never set by hand: outside this
scope a BigFloat draw is refused by name. The CPU route's worker tasks are
spawned inside the scope and inherit it.

Before `f` runs, MPFR's constant caches are filled on this task at
`max(4096, 4 precision(BigFloat))` bits (`_warm_mpfr_constant_caches`), so no
worker grows one inside the reference. MPFR keeps one cache per constant
(pi, log 2, Euler's, Catalan's) behind a process-wide lock, and growing it
(a request above the cached precision: the 512-bit check after a 256-bit
run, the w(z) forms' working precisions) reallocates through Julia's
allocator while holding that lock; when the allocation triggers a garbage
collection, the threads blocked on the lock never reach a safepoint and the
process deadlocks with every thread asleep. Found 2026-12-11 by the rounding
triage's full run at 16 threads on af36b2b (the strong beam's 512-bit check,
two workers in `mpfr_cache` under `expm1`, the rest waiting for the GC; the
backtrace in the unit's report).
"""
function _with_exact_reference(f, ::Type{T}) where {T<:Union{Float32,Float64}}
    _warm_mpfr_constant_caches(max(4096, 4 * precision(BigFloat)))
    return Base.ScopedValues.with(f, _DRAW_SHADOW => T)
end

"""
    _warm_mpfr_constant_caches(bits) -> nothing

Fill MPFR's process-wide constant caches (pi, log 2, Euler's and Catalan's
constants; `exp`, `log`, `expm1` and the trigonometric functions read them) at
`bits` bits on the calling task: a later request at or below `bits` only
reads the caches, so no thread reallocates one under MPFR's lock
(`_with_exact_reference` says why that deadlocks). Called at every entry
rather than remembered, since a cache already that wide is only read
(microseconds) and MPFR may free its caches.
"""
function _warm_mpfr_constant_caches(bits::Integer)
    setprecision(BigFloat, bits) do
        BigFloat(pi); BigFloat(MathConstants.eulergamma); BigFloat(MathConstants.catalan)
        exp(BigFloat(1)); log(BigFloat(3)); expm1(BigFloat(1) / 3)
    end
    return nothing
end

"""
    _cross_backend_exact_reference(element, T; label=nothing) -> element in BigFloat

The 256-bit reference's build of an instance built in `T` (Float32 or
Float64): a spec (a line with its members) or a tuple of specs through
`_cross_backend_in_precision(., BigFloat)`, the widening through `T`; a
runtime row of the regime table through its own builder
(`_cross_backend_runtime_reference(label, T)`, `label` the row's). Any other
runtime op is refused by name (it is built by its row). Call it, and track
what it returns, inside `_with_exact_reference(T)` (the draw seam). A kind
whose build fails here declares why (`_no_exact_route`), or the suite's route
tripwire is red by name.
"""
function _cross_backend_exact_reference(element, ::Type{T}; label=nothing) where {T<:Union{Float32,Float64}}
    element isa Tuple && return map(e -> _cross_backend_exact_reference(e, T), element)
    element isa AbstractTrackOp && label !== nothing && return _cross_backend_runtime_reference(label, T)
    return _cross_backend_in_precision(element, BigFloat)
end

"""
    _no_exact_route(element) -> Union{Nothing,String}

Declared, not inferred (`docs/design/rounding_simplification.md`, section 3):
the reason a kind has no 256-bit reference (`_cross_backend_exact_reference`
fails on it), or `nothing`, the routed default. A kind without a route adds a
method beside its struct, on its spec type (`ElementSpec{:kind}`) or its
runtime op, returning the reason; a tuple or a line has no route when a member
has none. No kind declares one today (2026-12-11: every instance of the
rounding triage's and the census's set routes and verifies). The suite's
tripwire ("Every instance has a 256-bit route or declares why",
`test/suite/elements_tracking.jl`) runs both ways over the derived instance
list (the registry's kinds at their measurement points, the frozen
examples, the regime table, both precisions): a build that fails with no
declared reason is red by name, and a declared reason whose instance builds
and tracks is red too (a stale declaration).
"""
_no_exact_route(element) = nothing
_no_exact_route(element::Tuple) = _first_no_exact_route(element)
function _no_exact_route(spec::ElementSpec{:line})
    entries = get(getfield(spec, :params), :entries, LineEntry[])
    return _first_no_exact_route(Tuple(getfield(e, :spec) for e in entries))
end
function _first_no_exact_route(members::Tuple)
    for m in members
        reason = _no_exact_route(m)
        reason === nothing || return reason
    end
    return nothing
end

"""
    _cross_backend_may_be_unmeasured(row) -> Bool

Whether a row of `_cross_backend_regime_instances()` may carry an UNMEASURED
class (`measured = false`, reported NOT JUDGED): only a row built beyond a
regime edge, tagged `edge = (name, :outside)`, or a line kept as a regression
row that no measurement covers, tagged `line_bound = :not_measured` (fix unit
FXB, the review's lead R1-1: a line of several rounding members is NOT JUDGED
unless a row measures it). A registry example (not a row:
pass `nothing`) or any other row must be measured, so a regime that loses its
measurement (an edge constant lowered under a row, a guard that misplaces an
instance) fails by name rather than turning a verdict into a printed NOT
JUDGED (plan step 6, the review's lead S1-2). The one rule of the suite's class
testset and `validation/tracking_backend_consistency.jl`.
"""
_cross_backend_may_be_unmeasured(row) = row !== nothing &&
    ((row.edge !== nothing && row.edge[2] === :outside) || get(row, :line_bound, nothing) === :not_measured)

"""
    _example_measurement_point(kind::Symbol) -> spec

The instance the registry's example-derived MEASUREMENTS of a kind are taken
at: its cross-backend rounding class, measured and pinned by the suite's class
testsets ("Cross-backend rounding classes ..."), and the element-parameter
effectiveness contract's probe of a kind without a curated one
(`_effectiveness_probe`). It is the kind's registry example, except for a kind
whose example moved to machine values in plan step 8 (the owner's answer 14
of 2026-12-08: registry examples physically sensible at a typical beam), where
it is the example as it stood at `7def736`, rebuilt here by the same
constructor call (`_FROZEN_EXAMPLE_POINTS`). The classes, their bounds and the
regime coverage were measured there (plan steps 6 and 7, CUDA active), and the
effectiveness contract's deviations were taken there, so the move leaves
every measurement valid rather than moving it silently (at the machine values
some keys would move the map below roundoff: the thin crab cavity's
`frequency` enters its 5e-4 m^-1 kick only through the cubic of sin(k z),
under the probe's 1.5 mm, and the expression arm's first move left the
element bit for bit unchanged, measured). A re-measurement at the new examples
is a later choice, not owed by the move. The suite's tripwire ("Example
measurement points: ...", test/suite/elements_tracking.jl) requires each frozen
point to be of its kind and to DIFFER from the current example (an entry
whose example came back is removed, not kept as a copy).
"""
function _example_measurement_point(kind::Symbol)
    f = get(_FROZEN_EXAMPLE_POINTS, kind, nothing)
    f === nothing || return f()
    return ELEMENT_META_BY_KIND[kind].example
end

# The registry examples of `7def736` for the kinds plan step 8 moved (the batch record's table), each a thunk:
# the element constructors are defined after the contracts.
const _FROZEN_EXAMPLE_POINTS = Dict{Symbol,Function}(
    :thin_accelerating_cavity => () -> ThinAcceleratingCavitySpec(1.3e9; voltage=25.0e6, e0=1.0e9, mc2=EMASS_EV),
    :corrector => () -> CorrectorSpec(L=0.3, hkick=0.002, vkick=-0.001, nst=2),
    :rf_cavity => () -> RFCavitySpec(L=0.6, frequency=197.0e6, strength=0.003, phase=0.2, gamma0=3.2, nst=2),
    :crab_cavity => () -> CrabCavitySpec(L=0.6, frequency=197.0e6, strengthX=0.002, strengthY=-0.001, phase=0.2,
                                         gamma0=3.2, nst=2),
    :thin_crab_cavity => () -> ThinCrabCavitySpec(; frequency=1.0e8, strengthX=(1.0, 0.5), strengthY=(0.25, 0.125),
                                                  phase=(0.0, 0.1)),
    :crab_dispersion => () -> CrabDispersionSpec(zeta1=0.1),
    :solenoid => () -> SolenoidSpec(L=2.0, ks=0.35),
    :thin_strong_beam => () -> _thin_strong_beam_spec(; kbb=1e-4, beta=(1.0, 1.0), sigma=(1e-3, 1e-3)),
    :gaussian_strong_beam => () -> GaussianStrongBeamSpec(kbb=1e-4, beta=(1.0, 1.0), sigma=(1e-3, 1e-3), ns=3, sigz=0.01),
    # the six magnet examples fix unit FX-CV moved (reviewer lead R1-7)
    :quadrupole => () -> QuadrupoleSpec(L=0.3, k1=1.2),
    :sextupole => () -> SextupoleSpec(L=0.2, k2=12.0),
    :octupole => () -> OctupoleSpec(L=0.1, k3=300.0),
    :multipole => () -> MultipoleSpec(L=0.2, k1=1.0, k2=5.0),
    :sbend => () -> SBendSpec(L=1.0, angle=0.05),
    :line => () -> BeamLine("CELL", QuadrupoleSpec(L=0.4, k1=1.7, nst=2)),
)

function validate(contract::StrongStrongGaussianBackendConsistencyContract; kwargs...)
    _reject_unknown_validate_kwargs(contract, kwargs)
    available, reason = _contract_backends_available(CPUThreadsBackend, CUDABackend)
    if !available
        return ContractResult(:skipped, reason; metrics=Dict(
            :backend_a => :CPUThreadsBackend,
            :backend_b => :CUDABackend,
        ))
    end
    contract.n_particles > 0 || return ContractResult(false, "n_particles must be positive.")
    contract.turns > 0 || return ContractResult(false, "turns must be positive.")
    contract.nslices > 0 || return ContractResult(false, "nslices must be positive.")

    old_seed = global_rng_seed()
    old_method = global_rng_method()
    try
        set_global_rng!(seed=contract.seed, method=:philox)
        base1, base2 = _strong_strong_contract_base_beams(contract)
        cpu1 = _strong_strong_contract_beam(base1, CPUThreadsBackend)
        cpu2 = _strong_strong_contract_beam(base2, CPUThreadsBackend)
        gpu1 = _strong_strong_contract_beam(base1, CUDABackend)
        gpu2 = _strong_strong_contract_beam(base2, CUDABackend)

        return mktempdir() do tempdir
            cpu_path = joinpath(tempdir, "cpu.h5")
            gpu_path = joinpath(tempdir, "gpu.h5")
            cpu_task = _strong_strong_gaussian_contract_task(contract, cpu_path)
            gpu_task = _strong_strong_gaussian_contract_task(contract, gpu_path)

            execute!(cpu_task, cpu1, cpu2; turns=contract.turns)
            execute!(gpu_task, gpu1, gpu2; turns=contract.turns)
            CUDA.synchronize()

            beam1_metrics = _contract_coordinate_metrics(
                cpu1.rep, gpu1.rep, contract.atol, contract.rtol)
            beam2_metrics = _contract_coordinate_metrics(
                cpu2.rep, gpu2.rep, contract.atol, contract.rtol)
            coordinate_ok = Bool(beam1_metrics[:passed_tolerance]) &&
                            Bool(beam2_metrics[:passed_tolerance])
            max_abs = max(beam1_metrics[:max_abs_error], beam2_metrics[:max_abs_error])
            max_ratio = max(beam1_metrics[:max_allowed_ratio], beam2_metrics[:max_allowed_ratio])
            # The pointwise ratio is a diagnostic, not the criterion: it is
            # divided by each component's own magnitude, so a near-zero
            # coordinate inflates it without any disagreement. `global_rel` is
            # the one to read -- the same difference against the beam scale --
            # and `max_component_rel_scale` says what the pointwise ratio was
            # divided by. The pass/fail test is `max_allowed_ratio <= 1`.
            worst_beam = beam1_metrics[:max_component_rel_error] >=
                         beam2_metrics[:max_component_rel_error] ?
                         beam1_metrics : beam2_metrics
            max_component_rel = worst_beam[:max_component_rel_error]
            max_component_rel_scale = worst_beam[:max_component_rel_scale]
            global_rel = max(beam1_metrics[:global_rel_error],
                             beam2_metrics[:global_rel_error])

            cpu_luminosity_series = _strong_strong_contract_luminosity_series(cpu_path)
            gpu_luminosity_series = _strong_strong_contract_luminosity_series(gpu_path)
            length(cpu_luminosity_series) == length(gpu_luminosity_series) ||
                error("CPU/CUDA luminosity series lengths differ")
            luminosity_rel = maximum(
                abs(gpu - cpu) / max(abs(cpu), eps(Float64))
                for (cpu, gpu) in zip(cpu_luminosity_series, gpu_luminosity_series)
            )
            luminosity_ok = luminosity_rel <= contract.luminosity_rtol
            cpu_luminosity = last(cpu_luminosity_series)
            gpu_luminosity = last(gpu_luminosity_series)
            metrics = Dict{Symbol,Any}(
                :backend_a => :CPUThreadsBackend,
                :backend_b => :CUDABackend,
                :n_particles => contract.n_particles,
                :turns => contract.turns,
                :nslices => contract.nslices,
                :max_abs_error => max_abs,
                :max_allowed_ratio => max_ratio,
                :global_rel_error => global_rel,
                :max_component_rel_error => max_component_rel,
                :max_component_rel_scale => max_component_rel_scale,
                :coordinate_passed_tolerance => coordinate_ok,
                :cpu_luminosity => cpu_luminosity,
                :gpu_luminosity => gpu_luminosity,
                :luminosity_records_compared => length(cpu_luminosity_series),
                :luminosity_rel_error => luminosity_rel,
                :luminosity_rtol => contract.luminosity_rtol,
                :luminosity_passed_tolerance => luminosity_ok,
                :cpu_threads => Threads.nthreads(),
            )
            ok = coordinate_ok && luminosity_ok
            message = ok ?
                "Strong-strong Gaussian CPU and CUDA results agree within tolerance." :
                "Strong-strong Gaussian CPU and CUDA results disagree beyond tolerance."
            return ContractResult(ok, message; residual=max_abs, metrics=metrics)
        end
    finally
        set_global_rng!(seed=old_seed, method=old_method)
    end
end

function validate(contract::StrongStrongPICBackendConsistencyContract; kwargs...)
    _reject_unknown_validate_kwargs(contract, kwargs)
    # The solver's own refusals (a `green_type`, a `deposit_method` it does not
    # know) are judged BEFORE the CUDA gate, so a CPU-only process reports a
    # misconfigured contract as `:failed` by the solver's message rather than
    # as a skip (the 2026-08-05_b audit's U4-9 remark on the guards' position).
    solver_refusal = try
        _strong_strong_contract_solver(contract)
        nothing
    catch err
        err isa ArgumentError ? sprint(showerror, err) : rethrow()
    end
    solver_refusal === nothing || return ContractResult(false,
        "the PIC solver refused the contract's configuration: " * solver_refusal)
    # The CUDA route's own refusals (`_require_cuda_pic_options`, the check the
    # CUDA collide runs first), judged here too: an `interaction_grid` the CUDA
    # backend does not implement is `:failed` by name on every process rather
    # than thrown from inside the CUDA leg (plan step 5b).
    solver = _strong_strong_contract_solver(contract)
    cuda_refusal = try
        _require_cuda_pic_options(solver)
        nothing
    catch err
        err isa ArgumentError ? sprint(showerror, err) : rethrow()
    end
    cuda_refusal === nothing || return ContractResult(false,
        "the CUDA PIC backend refused the contract's configuration " *
        "(interaction_grid = $(repr(contract.interaction_grid)), batch_mode = " *
        "$(repr(contract.batch_mode))): " * cuda_refusal)
    contract.beam_precision in _PIC_CONTRACT_BEAM_PRECISIONS || return ContractResult(false,
        "beam_precision must be one of $(_PIC_CONTRACT_BEAM_PRECISIONS); got $(contract.beam_precision).")
    available, reason = _contract_backends_available(CPUThreadsBackend, CUDABackend)
    if !available
        return ContractResult(:skipped, reason; metrics=Dict(
            :backend_a => :CPUThreadsBackend,
            :backend_b => :CUDABackend,
        ))
    end
    contract.n_particles > 0 || return ContractResult(false, "n_particles must be positive.")
    contract.turns > 0 || return ContractResult(false, "turns must be positive.")
    contract.nslices > 0 || return ContractResult(false, "nslices must be positive.")
    # The solver's own tuple, `_PIC_DEPOSIT_METHODS` (interface.jl), not a copy
    # of it (2026-10-18 audit, F-25).
    contract.deposit_method in _PIC_DEPOSIT_METHODS || return ContractResult(false,
        "deposit_method must be one of $(_PIC_DEPOSIT_METHODS); got $(contract.deposit_method).")
    (contract.luminosity_deposit_method === nothing ||
     contract.luminosity_deposit_method in _PIC_DEPOSIT_METHODS) || return ContractResult(false,
        "luminosity_deposit_method must be nothing or one of $(_PIC_DEPOSIT_METHODS); got $(contract.luminosity_deposit_method).")
    if contract.green_cache && contract.turns < 2
        return ContractResult(false,
            "Green cache consistency requires at least two turns to exercise reuse.")
    end
    # The per-pair luminosity trace's expected size, from the CONFIGURATION:
    # one record per slice pair per turn on the CPU reference (F-46).
    pair_records_expected = contract.nslices^2 * contract.turns

    old_seed = global_rng_seed()
    old_method = global_rng_method()
    try
        set_global_rng!(seed=contract.seed, method=:philox)
        base1, base2 = _strong_strong_contract_base_beams(contract)
        cpu1 = _strong_strong_contract_beam(base1, CPUThreadsBackend)
        cpu2 = _strong_strong_contract_beam(base2, CPUThreadsBackend)
        gpu1 = _strong_strong_contract_beam(base1, CUDABackend)
        gpu2 = _strong_strong_contract_beam(base2, CUDABackend)

        return mktempdir() do tempdir
            cpu_path = joinpath(tempdir, "cpu.h5")
            gpu_path = joinpath(tempdir, "gpu.h5")
            cpu_task = _strong_strong_contract_task(contract, cpu_path)
            gpu_task = _strong_strong_contract_task(contract, gpu_path)

            cpu_pair_luminosities = Any[]
            gpu_pair_luminosities = Any[]
            # Under an audit, so the type the solver RAN in is read from the
            # leg's `:strong_strong_collision` receipts (`beam_precision`).
            cpu_audit = with_execution_audit() do
                Base.ScopedValues.with(
                    _ACTIVE_PIC_LUMINOSITY_PAIR_SINK => cpu_pair_luminosities,
                ) do
                    execute!(cpu_task, cpu1, cpu2; turns=contract.turns)
                end
            end
            # The CUDA leg under an audit, so the route it RAN is read from its
            # `:cuda_pic_algorithm` receipts, not recomputed from the solver
            # (plan step 5b's review, lead R2-9: `_cuda_pic_route(solver)` is the
            # request, blind to what `pic_timing_detail` turns off).
            gpu_audit = with_execution_audit() do
                Base.ScopedValues.with(
                    _ACTIVE_PIC_LUMINOSITY_PAIR_SINK => gpu_pair_luminosities,
                ) do
                    execute!(gpu_task, gpu1, gpu2; turns=contract.turns)
                end
            end
            CUDA.synchronize()
            gpu_routes = unique([r.values for r in execution_receipts(gpu_audit)
                                 if r.consumer === :cuda_pic_algorithm])
            # The precision each leg ran, from the run (the owner's answer 4c).
            ran_type(audit) = (types = unique([r.values.numeric_type for r in execution_receipts(audit)
                                               if r.consumer === :strong_strong_collision]);
                               length(types) == 1 ? only(types) : types)
            cpu_solver_type = ran_type(cpu_audit)
            gpu_solver_type = ran_type(gpu_audit)
            cpu_beam_eltype = eltype(cpu1.rep.x)
            gpu_beam_eltype = eltype(gpu1.rep.x)
            precision_ok = cpu_beam_eltype === gpu_beam_eltype === contract.beam_precision &&
                           cpu_solver_type === gpu_solver_type === contract.beam_precision

            beam1_metrics = _contract_coordinate_metrics(
                cpu1.rep, gpu1.rep, contract.atol, contract.rtol)
            beam2_metrics = _contract_coordinate_metrics(
                cpu2.rep, gpu2.rep, contract.atol, contract.rtol)
            coordinate_ok = Bool(beam1_metrics[:passed_tolerance]) &&
                            Bool(beam2_metrics[:passed_tolerance])
            max_abs = max(beam1_metrics[:max_abs_error], beam2_metrics[:max_abs_error])
            max_ratio = max(beam1_metrics[:max_allowed_ratio], beam2_metrics[:max_allowed_ratio])
            # The pointwise ratio is a diagnostic, not the criterion: it is
            # divided by each component's own magnitude, so a near-zero
            # coordinate inflates it without any disagreement. `global_rel` is
            # the one to read -- the same difference against the beam scale --
            # and `max_component_rel_scale` says what the pointwise ratio was
            # divided by. The pass/fail test is `max_allowed_ratio <= 1`.
            worst_beam = beam1_metrics[:max_component_rel_error] >=
                         beam2_metrics[:max_component_rel_error] ?
                         beam1_metrics : beam2_metrics
            max_component_rel = worst_beam[:max_component_rel_error]
            max_component_rel_scale = worst_beam[:max_component_rel_scale]
            global_rel = max(beam1_metrics[:global_rel_error],
                             beam2_metrics[:global_rel_error])

            cpu_luminosity_series = _strong_strong_contract_luminosity_series(cpu_path)
            gpu_luminosity_series = _strong_strong_contract_luminosity_series(gpu_path)
            length(cpu_luminosity_series) == length(gpu_luminosity_series) ||
                error("CPU/CUDA luminosity series lengths differ")
            luminosity_rel = maximum(
                abs(gpu - cpu) / max(abs(cpu), eps(Float64))
                for (cpu, gpu) in zip(cpu_luminosity_series, gpu_luminosity_series)
            )
            luminosity_ok = luminosity_rel <= contract.luminosity_rtol
            cpu_luminosity = last(cpu_luminosity_series)
            gpu_luminosity = last(gpu_luminosity_series)
            cpu_pair_map = Dict((row.turn, row.i, row.j) => row.luminosity
                                for row in cpu_pair_luminosities)
            gpu_pair_map = Dict((row.turn, row.i, row.j) => row.luminosity
                                for row in gpu_pair_luminosities)
            # Whether a per-pair trace is expected is decided by what the CPU
            # reference actually produced, NOT by `batch_mode`. Keying it off
            # `batch_mode == :wavefront` was wrong twice over (2026-08-05_b
            # audit, U1-1): with `:sequential` the whole comparison was skipped
            # and the contract still reported `passed`, having compared nothing
            # -- an unrun check reported as a passed one, which the repository
            # forbids -- and even under `:wavefront` the flag does not predict
            # the trace, because only the fully-indexed sub-route populates the
            # sink (measured: 16 records on the indexed default, 0 on
            # `indexed=false`, `wavefront_fft=false` and `async=false`, against
            # 16 on every CPU route).
            #
            # The CPU pushes one record per slice pair from the single loop that
            # serves every configuration, so the trace has `nslices^2 * turns`
            # records whenever every slice is populated -- and that number is
            # the contract's expectation, derived above from its own fields
            # (2026-10-18 audit, F-46). Until the 2026-10-20 fix batch the
            # expectation was `!isempty(cpu_pair_map)`, read off the CPU output
            # itself, so a sink that fell silent on both backends compared zero
            # records and passed as `:not_applicable`; measured: 18 of 18 on the
            # defaults, 0 of 0 "passed" with the push dropped. A CPU trace short
            # of the expectation (an empty slice at a tiny `n_particles`, a
            # route that stopped pushing) fails by the two counts; a non-empty
            # CPU trace with an empty GPU one is a real backend divergence.
            pair_keys_match = keys(cpu_pair_map) == keys(gpu_pair_map)
            pair_records_compared = pair_keys_match ? length(cpu_pair_map) : 0
            pair_luminosity_rel = pair_keys_match && !isempty(cpu_pair_map) ? maximum(
                abs(gpu_pair_map[key] - cpu_pair_map[key]) /
                max(abs(cpu_pair_map[key]), eps(Float64)) for key in keys(cpu_pair_map)
            ) : Inf
            pair_luminosity_ok = pair_keys_match && pair_records_compared == pair_records_expected &&
                                 pair_luminosity_rel <= contract.luminosity_rtol

            cpu_history = _strong_strong_contract_cpu_cache_history(cpu_task)
            gpu_history = _strong_strong_contract_cuda_cache_history(gpu_task)
            cpu_entries = _strong_strong_contract_cpu_cache_entries(cpu_task)
            gpu_entries = _strong_strong_contract_cuda_cache_entries(gpu_task)
            # `:not_applicable`, not `true`, when there is nothing to compare
            # (2026-08-05_b audit, U4-9). With `green_cache = false` neither
            # side has a cache, so `cpu_history == gpu_history` reduces to
            # `(0,0,0) == (0,0,0)` and `cache_reuse_ok` short-circuits on the
            # mode -- and the contract then published
            # `cache_reuse_observed = true` with zero caches, which is exactly
            # the misreport AGENTS.md forbids. Same for the pair-luminosity
            # trace under `batch_mode = :sequential`, where 0 records compared
            # were reported as a passing 0.0 relative error.
            cache_compared = contract.green_cache
            cache_history_ok = cache_compared ? cpu_history == gpu_history : :not_applicable
            cache_reuse_ok = cache_compared ? cpu_history[1] > 0 : :not_applicable

            metrics = Dict{Symbol,Any}(
                :backend_a => :CPUThreadsBackend,
                :backend_b => :CUDABackend,
                :n_particles => contract.n_particles,
                :turns => contract.turns,
                :grid => contract.grid,
                :nslices => contract.nslices,
                :deposit_method => contract.deposit_method,
                :luminosity_deposit_method => contract.luminosity_deposit_method,
                :resolved_luminosity_deposit_method =>
                    something(contract.luminosity_deposit_method, contract.deposit_method),
                :green_type => contract.green_type,
                :green_cache => contract.green_cache,
                :green_cache_min_ratio => contract.green_cache_min_ratio,
                :green_cache_growth => contract.green_cache_growth,
                :batch_mode => contract.batch_mode,
                :interaction_grid => contract.interaction_grid,
                # What the CUDA leg ran: its collides' `:cuda_pic_algorithm`
                # receipt (one route for every collide of the run; the vector of
                # the distinct receipts, empty when none was recorded, otherwise).
                :cuda_route => length(gpu_routes) == 1 ? only(gpu_routes) : gpu_routes,
                # The CUDA flag the contract fixed on its solver, `nothing` where
                # the solver kept its default (the owner's answer 10).
                :cuda_async_fixed => _pic_contract_cuda_async(contract),
                :max_abs_error => max_abs,
                :max_allowed_ratio => max_ratio,
                :global_rel_error => global_rel,
                :max_component_rel_error => max_component_rel,
                :max_component_rel_scale => max_component_rel_scale,
                :coordinate_passed_tolerance => coordinate_ok,
                :cpu_luminosity => cpu_luminosity,
                :gpu_luminosity => gpu_luminosity,
                :luminosity_records_compared => length(cpu_luminosity_series),
                # The number of pairs actually compared, not the number the CPU
                # offered: if the keys disagree nothing was compared, and that
                # must read as 0 rather than as the CPU's count (U1-1).
                :slice_pair_luminosity_records_compared => pair_records_compared,
                :slice_pair_luminosity_records_expected => pair_records_expected,
                :slice_pair_luminosity_cpu_records => length(cpu_pair_map),
                :slice_pair_luminosity_gpu_records => length(gpu_pair_map),
                :slice_pair_luminosity_rel_error => pair_luminosity_rel,
                :slice_pair_luminosity_passed_tolerance => pair_luminosity_ok,
                :luminosity_rel_error => luminosity_rel,
                :luminosity_rtol => contract.luminosity_rtol,
                :luminosity_passed_tolerance => luminosity_ok,
                :cpu_cache_history => cpu_history,
                :gpu_cache_history => gpu_history,
                :cpu_cache_entries => cpu_entries,
                :gpu_cache_entries => gpu_entries,
                :cache_histories_match => cache_history_ok,
                :cache_reuse_observed => cache_reuse_ok,
                :cpu_threads => Threads.nthreads(),
                :beam_precision => contract.beam_precision,
                :cpu_beam_eltype => cpu_beam_eltype,
                :gpu_beam_eltype => gpu_beam_eltype,
                :cpu_solver_numeric_type => cpu_solver_type,
                :gpu_solver_numeric_type => gpu_solver_type,
                :precision_passed => precision_ok,
            )
            # `:not_applicable` does not block the verdict, and does not
            # contribute a passing one either -- it says the question was not
            # asked (U4-9). Anything that WAS compared must still pass. The
            # per-pair trace is always asked (F-46), so its verdict is a Bool.
            _decided(v) = v === :not_applicable ? true : v
            ok = coordinate_ok && luminosity_ok && pair_luminosity_ok &&
                 _decided(cache_history_ok) && _decided(cache_reuse_ok) && precision_ok
            message = ok ?
                "Strong-strong PIC CPU and CUDA results agree within tolerance." :
                !precision_ok ?
                "Strong-strong PIC: the run's precision is not the contract's beam_precision " *
                "$(contract.beam_precision) (beams $(cpu_beam_eltype) on the CPU, $(gpu_beam_eltype) on CUDA; " *
                "solver $(cpu_solver_type) on the CPU, $(gpu_solver_type) on CUDA)." :
                pair_luminosity_ok ?
                "Strong-strong PIC CPU and CUDA results disagree or cache histories diverge." :
                "Strong-strong PIC per-pair luminosity trace: $(pair_records_compared) of the " *
                "$(pair_records_expected) slice-pair records the configuration implies " *
                "(nslices^2 * turns) were compared (CPU trace $(length(cpu_pair_map)), " *
                "CUDA trace $(length(gpu_pair_map)), keys match $(pair_keys_match), worst relative " *
                "difference $(pair_luminosity_rel))" *
                (coordinate_ok && luminosity_ok ? "." : "; the coordinates or the luminosity series also disagree.")
            return ContractResult(ok, message; residual=max_abs, metrics=metrics)
        end
    finally
        set_global_rng!(seed=old_seed, method=old_method)
    end
end

function _contract_backends_available(backends::DataType...)
    for backend in backends
        backend === CPUThreadsBackend && continue
        if backend === CUDABackend
            if !(isdefined(@__MODULE__, :_HAS_CUDA) && _HAS_CUDA)
                return false, "CUDA backend requested, but CUDA.jl is not loaded."
            end
            functional = try
                CUDA.functional(false)
            catch err
                false
            end
            functional || return false, "CUDA backend requested, but no functional CUDA device is visible to Julia."
            continue
        end
        # A type that is not a backend is a caller's error, not an unavailable
        # resource: refused, never `:skipped` (2026-10-18 audit, F-48; the
        # contracts' struct fields refuse it earlier still).
        throw(ArgumentError(
            "unsupported backend type $(backend): a backend-consistency contract takes " *
            "CPUThreadsBackend or CUDABackend, and an unavailable device is the only reason it skips."))
    end
    return true, ""
end

"""
    _require_gpu_contract() -> Bool

Whether `OCTOPUS_REQUIRE_GPU_CONTRACT` demands that a skipped GPU check be an
error rather than a printed skip.

One definition, because the alternative is what was here: six validation
scripts each parsing the same variable, in three different ways, and three of
them not honouring it at all -- so on a CPU-only machine those three exited 0
having run a fraction of their documented checks, indistinguishable from a full
pass (2026-08-05_b audit, U25-10). "Loud beats silent" needs the skip to be
assertable, not just visible.
"""
_require_gpu_contract() =
    lowercase(get(ENV, "OCTOPUS_REQUIRE_GPU_CONTRACT", "0")) in ("1", "true", "yes", "on")

"""
    _gpu_skip_or_error(label, reason)

Report an unavailable GPU leg: `error` when `OCTOPUS_REQUIRE_GPU_CONTRACT` is
set, otherwise print `label skipped: reason` and return.
"""
function _gpu_skip_or_error(label::AbstractString, reason::AbstractString)
    _require_gpu_contract() && error(
        "$(label) requires a CUDA device and OCTOPUS_REQUIRE_GPU_CONTRACT is set: $(reason)")
    println(label, " skipped: ", reason)
    return nothing
end

_contract_policy(::Type{CPUThreadsBackend}) = CPUThreadsExecutionPolicy()
_contract_policy(::Type{CUDABackend}) = CUDAExecutionPolicy()

function _contract_default_initial_rep(N::Integer, ::Type{T}=Float64) where {T}
    n = Int(N)
    s(i, scale, phase=0) = T(scale) * sin(T(0.017) * T(i) + T(phase))
    c(i, scale, phase=0) = T(scale) * cos(T(0.013) * T(i) + T(phase))
    return Phase6DRep(
        [s(i, 1.0e-4) for i in 1:n],
        [c(i, 2.0e-5, 0.1) for i in 1:n],
        [s(i, 8.0e-5, 0.2) for i in 1:n],
        [c(i, 1.5e-5, 0.3) for i in 1:n],
        [s(i, 1.0e-2, 0.4) for i in 1:n],
        [c(i, 5.0e-4, 0.5) for i in 1:n],
    )
end

function _contract_rep_for_backend(rep, ::Type{CPUThreadsBackend})
    return Phase6DRep((_contract_host_copy(a) for a in coordinate_arrays(rep))...)
end

function _contract_rep_for_backend(rep, ::Type{CUDABackend})
    _HAS_CUDA || error("CUDABackend requires CUDA.jl to be available.")
    return Phase6DRep((CUDA.CuArray(_contract_host_copy(a)) for a in coordinate_arrays(rep))...)
end

_contract_host_copy(a::AbstractArray) = copy(Array(a))

function _contract_coordinate_metrics(rep_a, rep_b, atol, rtol)
    arrays_a = coordinate_arrays(rep_a)
    arrays_b = coordinate_arrays(rep_b)
    max_abs = 0.0
    max_scale = 0.0
    max_component_rel = 0.0
    max_component_rel_scale = 0.0
    max_allowed_ratio = 0.0
    lost_both = 0        # both backends killed this coordinate: agreement
    lost_mismatch = 0    # exactly one did: the worst kind of disagreement
    compared = 0         # coordinate pairs that actually entered a tolerance
    for dim in 1:6
        a = Array(arrays_a[dim])
        b = Array(arrays_b[dim])
        length(a) == length(b) || throw(ArgumentError("coordinate length mismatch in dimension $dim"))
        for i in eachindex(a)
            av = Float64(a[i])
            bv = Float64(b[i])
            # A lost particle is a comparison, not a poison pill (2026-08-05_b
            # audit, U25-4). `_aperture_kill` writes NaN into all six
            # coordinates, `abs(NaN - NaN)` is NaN, and `max(x, NaN)` is NaN in
            # Julia -- so a single lost particle turned every metric into NaN
            # and `passed_tolerance` into false, EVEN WHEN both backends lost
            # exactly the same particles. That made the aperture untestable: the
            # validation line had to keep limits no particle could ever reach,
            # so `:aperture` was covered by name and by nothing else.
            #
            # Both NaN means the two backends agree that this particle is gone,
            # which is the agreement this contract exists to measure. Exactly
            # one NaN is a real disagreement of the worst kind -- one backend
            # kept a particle the other killed -- and is counted separately and
            # forced to fail below, rather than being averaged into a tolerance.
            if isnan(av) && isnan(bv)
                lost_both += 1
                continue
            elseif isnan(av) || isnan(bv)
                lost_mismatch += 1
                continue
            end
            compared += 1
            diff = abs(av - bv)
            scale = max(abs(av), abs(bv))
            allowed = Float64(atol) + Float64(rtol) * scale
            max_abs = max(max_abs, diff)
            max_scale = max(max_scale, scale)
            component_rel = diff / max(scale, eps(Float64))
            if component_rel > max_component_rel
                max_component_rel = component_rel
                # Keep the magnitude this ratio was divided by. Without it the
                # ratio is uninterpretable: a round-off difference on a
                # coordinate near a zero crossing produces a large number that
                # says nothing about agreement.
                max_component_rel_scale = scale
            end
            max_allowed_ratio = max(max_allowed_ratio, diff / max(allowed, eps(Float64)))
        end
    end
    global_rel = max_abs / max(max_scale, eps(Float64))
    # `compared > 0` is not pedantry. Skipping NaN pairs means a run in which
    # EVERY particle died on both backends would leave max_allowed_ratio at its
    # initial 0.0 and report a pass having compared nothing -- the green lie
    # AGENTS.md forbids. A comparison with nothing in it is not a pass.
    return Dict{Symbol,Any}(
        :max_abs_error => max_abs,
        :global_rel_error => global_rel,
        :max_component_rel_error => max_component_rel,
        :max_component_rel_scale => max_component_rel_scale,
        :max_allowed_ratio => max_allowed_ratio,
        :atol => Float64(atol),
        :rtol => Float64(rtol),
        :lost_both_backends => lost_both,
        :lost_one_backend => lost_mismatch,
        :compared_coordinates => compared,
        :passed_tolerance => max_allowed_ratio <= 1.0 && lost_mismatch == 0 && compared > 0,
    )
end

_contract_beam_precision(contract::StrongStrongPICBackendConsistencyContract) = contract.beam_precision
_contract_beam_precision(::Any) = Float64

function _strong_strong_contract_base_beams(contract::Union{
        StrongStrongGaussianBackendConsistencyContract,
        StrongStrongPICBackendConsistencyContract},
        builder=CPUThreadsBackend)
    # `builder` is a backend type or an execution policy: under
    # `MultiProcessExecutionPolicy` the constructor draws the whole beam and
    # keeps this rank's shard, bit-identical to the undivided beam by
    # construction, which is what lets the multi-process contract's child build
    # the SAME beams the parent compares against.
    n = contract.n_particles
    # The beams' coordinate type: the PIC contract's `beam_precision`, Float64 otherwise.
    T = _contract_beam_precision(contract)
    # The EIC rms sizes spelled as emittances (API migration stage 3): sqrt(beta * emit)
    # gives each size back bit for bit in Float64, so these are the beams sigma built.
    beam1 = Beam(n, builder, T;
        beta=(0.55, 0.056, 0.7e-2 / 5.5e-4), alpha=(0.0, 0.0, 0.0),
        emit=(106e-6, 9.5e-6, 0.7e-2) .^ 2 ./ (0.55, 0.056, 0.7e-2 / 5.5e-4), cutoff=5.0, rng_id=1,
        charge=-1.0, mc2=EMASS_EV, E0=10e9, npart=1.7203e11)
    beam2 = Beam(n, builder, T;
        beta=(0.8, 0.072, 6e-2 / 6.6e-4), alpha=(0.0, 0.0, 0.0),
        emit=(95e-6, 8.5e-6, 6e-2) .^ 2 ./ (0.8, 0.072, 6e-2 / 6.6e-4), cutoff=5.0, rng_id=2,
        charge=1.0, mc2=PMASS_EV, E0=275e9, npart=0.6881e11)
    return beam1, beam2
end

function _strong_strong_gaussian_contract_task(
        contract::StrongStrongGaussianBackendConsistencyContract, artifact_path)
    slicing = LongitudinalSlicing(
        method=:normal_quantile,
        nslices=contract.nslices,
        center_position=:centroid,
    )
    solver = GaussianPoissonSolver(slicing=slicing)
    ip = StrongStrongCollision(:ip; poisson_solver=solver)
    return StrongStrongTask((ip,), (ip,); artifact=artifact_path)
end

# The beam on the contract's backend, every field carried (API migration
# stage 4; the positional two-field copy dropped the reference and recorded
# `npart` as given, which the contracts' flat beams with `npart` gave anyway).
function _strong_strong_contract_beam(beam, ::Type{CPUThreadsBackend})
    rep = _contract_rep_for_backend(beam.rep, CPUThreadsBackend)
    return _beam_with_rep(beam, rep, CPUThreadsBackend)
end

function _strong_strong_contract_beam(beam, ::Type{CUDABackend})
    rep = _contract_rep_for_backend(beam.rep, CUDABackend)
    return _beam_with_rep(beam, rep, CUDABackend)
end

"""
    _pic_contract_cuda_async(contract) -> Union{Nothing,Bool}

The `cuda_async` the PIC backend-consistency contract fixes on its solver, or
`nothing` where the solver keeps its default: `false` under `interaction_grid =
:node` with `batch_mode = :sequential`, because the one sequential CUDA route
that reads node meshes is the one without the async path
(`_require_cuda_pic_options`); the CPU ignores the flag. The owner's answer 10
of 2026-12-07 accepted the fixed flag; the solver is built from this function
and the receipt records it as `cuda_async_fixed`, beside `cuda_route`.
"""
_pic_contract_cuda_async(contract::StrongStrongPICBackendConsistencyContract) =
    contract.interaction_grid === :node && contract.batch_mode === :sequential ? false : nothing

"""
The PIC solver of the contract's task, built from its fields alone (so the
solver's own refusal of a field value is judged before anything runs).
"""
function _strong_strong_contract_solver(contract::StrongStrongPICBackendConsistencyContract)
    fixed = _pic_contract_cuda_async(contract)
    slicing = LongitudinalSlicing(
        method=:normal_quantile,
        nslices=contract.nslices,
        center_position=:centroid,
    )
    return PICPoissonSolver(;
        slicing=slicing,
        grid=contract.grid,
        deposit_method=contract.deposit_method,
        luminosity_deposit_method=contract.luminosity_deposit_method,
        green_type=contract.green_type,
        green_cache=contract.green_cache,
        green_cache_min_ratio=contract.green_cache_min_ratio,
        green_cache_growth=contract.green_cache_growth,
        batch_mode=contract.batch_mode,
        interaction_grid=contract.interaction_grid,
        longitudinal_kick=true,
        luminosity_schedule=nothing,
        # The one sequential CUDA route that reads node meshes is the one
        # without the async path (`_pic_contract_cuda_async`); every other
        # configuration keeps the solver's default.
        (fixed === nothing ? NamedTuple() : (cuda_async=fixed,))...,
    )
end

function _strong_strong_contract_task(contract::StrongStrongPICBackendConsistencyContract,
                                      artifact_path; policy=nothing)
    ip = StrongStrongCollision(:ip; poisson_solver=_strong_strong_contract_solver(contract))
    return StrongStrongTask((ip,), (ip,); artifact=artifact_path, policy=policy)
end

"""
The fields of `StrongStrongPICMultiProcessConsistencyContract` that describe the
LAUNCH and the MPI legs' own tolerances, kept by that contract and forwarded
to no leg. Every other field is forwarded (`_mpi_pic_contract_forwarded`). The
launch fields the child's policy is built from still travel to its command
line, by `_mpi_pic_contract_child_policy_fields`.
"""
const _MPI_PIC_CONTRACT_OWN_FIELDS = (:ranks, :threads_per_rank, :shard, :mpiexec, :timeout,
                                      :atol, :rtol, :luminosity_rtol, :cuda)

"""
The launch fields the child's `MultiProcessExecutionPolicy` is built from, declared
once; `_mpi_pic_contract_child_policy_fields` checks and returns them.
"""
const _MPI_PIC_CONTRACT_CHILD_POLICY_FIELDS = (:threads_per_rank, :shard)

"""
    _mpi_pic_contract_child_policy_fields() -> Tuple{Vararg{Symbol}}

The launch fields the child's `MultiProcessExecutionPolicy` is built from --
`threads_per_rank` and `shard` -- kept by the contract (they are in
`_MPI_PIC_CONTRACT_OWN_FIELDS`: the CUDA leg has no rank shard) yet carried to
the child's command line and parsed back by the contract's own field type, in
the same loop as the forwarded fields: a policy option the child did not
receive fails by name, never falls back to the policy's default (F-53's rule,
applied to the launch when `shard` joined on 2026-11-23). A name here the
contract does not keep as a launch field is refused, by name.
"""
function _mpi_pic_contract_child_policy_fields()
    foreign = [f for f in _MPI_PIC_CONTRACT_CHILD_POLICY_FIELDS if !(f in _MPI_PIC_CONTRACT_OWN_FIELDS)]
    isempty(foreign) || throw(ArgumentError(
        "the child's policy is built from $(foreign), which " *
        "StrongStrongPICMultiProcessConsistencyContract does not keep as a launch field: " *
        "list it in _MPI_PIC_CONTRACT_OWN_FIELDS"))
    return _MPI_PIC_CONTRACT_CHILD_POLICY_FIELDS
end

"""
    _mpi_pic_contract_forwarded() -> Tuple{Vararg{Symbol}}

The fields the multi-process contract forwards to its three legs -- the CPU
reference, the child's command line and the CUDA leg's
`StrongStrongPICBackendConsistencyContract` -- DERIVED as every field of the
contract not in `_MPI_PIC_CONTRACT_OWN_FIELDS`, each required to be a field
of the PIC contract (an `ArgumentError` names one that is not). Three hand
lists did this before (`_mpi_pic_contract_base`, `_args`, `_spec`), with the
suite round-tripping a fourth copy field by field; a field added to the
contract and forwarded in none of them was silently inert on every leg, both
legs falling back to the same PIC default, so no leg failed and the three-way
claim was made for a configuration nobody ran (2026-10-18 audit, F-53).
"""
function _mpi_pic_contract_forwarded()
    forwarded = Tuple(f for f in fieldnames(StrongStrongPICMultiProcessConsistencyContract)
                      if !(f in _MPI_PIC_CONTRACT_OWN_FIELDS))
    foreign = [f for f in forwarded if !(f in fieldnames(StrongStrongPICBackendConsistencyContract))]
    isempty(foreign) || throw(ArgumentError(
        "StrongStrongPICMultiProcessConsistencyContract forwards $(foreign) to its legs, but " *
        "StrongStrongPICBackendConsistencyContract has no such field: add it there, or list it in " *
        "_MPI_PIC_CONTRACT_OWN_FIELDS as a field the launch keeps"))
    return forwarded
end

"""
The PIC contract whose beams and task the multi-process contract's legs share.
"""
_mpi_pic_contract_base(c::StrongStrongPICMultiProcessConsistencyContract) =
    StrongStrongPICBackendConsistencyContract(;
        (f => getfield(c, f) for f in _mpi_pic_contract_forwarded())...)

# One command-line word per forwarded value, and its parse by the PIC
# contract's field TYPE: a type without a parser here fails by name when the
# child reads it, never a silent default (F-53).
_mpi_pic_contract_word(x::Tuple) = join(x, ",")
_mpi_pic_contract_word(x) = string(x)
_mpi_pic_contract_parse(::Type{Int}, word) = parse(Int, word)
_mpi_pic_contract_parse(::Type{UInt64}, word) = parse(UInt64, word)
_mpi_pic_contract_parse(::Type{Float64}, word) = parse(Float64, word)
# `parse(Bool, ...)` also reads "1" and "0"; the parent writes `string(::Bool)`,
# so anything but the two words is refused by name.
_mpi_pic_contract_parse(::Type{Bool}, word) = word == "true" ? true : word == "false" ? false :
    throw(ArgumentError("a Bool field of the MPI PIC contract's child command line must read true or false; got $(repr(word))"))
_mpi_pic_contract_parse(::Type{Symbol}, word) = Symbol(word)
_mpi_pic_contract_parse(::Type{Tuple{Int,Int}}, word) = Tuple(parse.(Int, split(word, ",")))
_mpi_pic_contract_parse(::Type{T}, word) where {T} = throw(ArgumentError(
    "no command-line parser for a forwarded contract field of type $(T) (word $(repr(word))): " *
    "add a _mpi_pic_contract_parse method beside the others"))

"""
The keyword arguments the child rebuilds the contract from, as `key=value`
command-line words (the child parses them back with `_mpi_pic_contract_spec`):
every forwarded field, then the launch fields the child's policy is built from
(`_mpi_pic_contract_child_policy_fields`), then `ranks` and `out`.
"""
function _mpi_pic_contract_args(c::StrongStrongPICMultiProcessConsistencyContract, ranks::Int,
                                out::AbstractString)
    words = String[string(f, "=", _mpi_pic_contract_word(getfield(c, f)))
                   for f in (_mpi_pic_contract_forwarded()..., _mpi_pic_contract_child_policy_fields()...)]
    return vcat(words, String["ranks=$(ranks)", "out=$(out)"])
end

function _mpi_pic_contract_spec(args)
    kv = Dict{String,String}()
    for a in args
        k, v = split(a, "="; limit=2)
        kv[String(k)] = String(v)
    end
    forwarded = _mpi_pic_contract_forwarded()
    launch = _mpi_pic_contract_child_policy_fields()
    # The command line is a route the contract is built from: a removed spelling
    # is refused by name through the one table (`_REMOVED_OPTION_SPELLINGS`, a
    # word compared as text), and any other word the child does not read is
    # refused by name rather than ignored (plan step 5's review, lead R1-2).
    owner = :StrongStrongPICMultiProcessConsistencyContract
    words = (; (Symbol(k) => v for (k, v) in kv)...)
    _refuse_removed_option_spellings(owner, words; source="the MPI PIC contract's child command line")
    known = (forwarded..., launch..., :ranks, :out)
    _refuse_unknown_keywords(Base.structdiff(words, NamedTuple{known}); source="the MPI PIC contract's child command line",
                             known=known)
    absent = [f for f in (forwarded..., launch...) if !haskey(kv, string(f))]
    isempty(absent) || throw(ArgumentError(
        "the child's command line carries no value for the field(s) $(absent)"))
    values = (f => _mpi_pic_contract_parse(fieldtype(StrongStrongPICBackendConsistencyContract, f), kv[string(f)])
              for f in forwarded)
    policy = (f => _mpi_pic_contract_parse(fieldtype(StrongStrongPICMultiProcessConsistencyContract, f), kv[string(f)])
              for f in launch)
    return (; values..., policy..., ranks=parse(Int, kv["ranks"]), out=kv["out"])
end

"""
    _wait_or_kill(proc, limit; grace=30.0) -> NamedTuple

The one bounded wait on a launched process (CI run 522, plan step 9b): wait
for `proc` -- its exit and the copy of its output into the caller's buffer,
what `wait(proc)` waits for -- at most `limit` seconds; past the bound, stop it
with `_kill_and_wait`. Never SIGTERM: Julia's first SIGTERM is a graceful exit
that runs the exit hooks and can stall (docs/experiences.md), and a bound
reached through it does not bound. Returns `(; ok, timed_out, killed, ended,
seconds, stopped, holders, message)`: `ok` the process exited 0 within the
bound; `timed_out` the bound passed; the rest as `_kill_and_wait` reports them
(all zero or empty when the bound did not pass). The pipes the output arrives
through are read at the start, while the launcher still holds them
(`_process_output_pipes`). The suite reaches it through `wait_or_kill`
(test/suite/common.jl); a tripwire in test/suite/core.jl fails any `Timer`
callback that sends a process SIGTERM, and any bare `wait` on a process its own
scope killed.
"""
function _wait_or_kill(proc::Base.Process, limit::Real; grace::Real=30.0)
    t0 = time()
    pipes = _process_output_pipes(proc)
    finished = Ref(false)
    done = Base.Event(true)
    _notify_on_exit(proc, finished, done)
    timer = Timer(_ -> notify(done), limit)
    wait(done)
    close(timer)
    if finished[]
        ok = proc.exitcode == 0 && proc.termsignal == 0
        return (; ok, timed_out=false, killed=false, ended=true, seconds=time() - t0, stopped=0, holders=Int[],
                message="")
    end
    s = _kill_and_wait(proc; grace=grace, pipes=pipes, finished=finished, done=done)
    return (; ok=false, timed_out=true, s.killed, s.ended, seconds=time() - t0, s.stopped, s.holders,
            message=string(s.killed ? "killed by the watchdog" : "stopped by the watchdog", " after ", limit, " s: ",
                           s.message))
end

"""
    _kill_and_wait(proc; grace=30.0) -> NamedTuple

Stop a launched process now and wait, bounded, for its output (the stop
`_wait_or_kill` makes past its bound, and the one a caller makes when it has
what it needs from a launch): SIGKILL to the launcher, if it is still running,
and to every descendant it has (read from `/proc` by parent id before anything
dies: MPICH's hydra starts its proxy and the ranks in sessions of their own,
so a signal to the launcher's process group would miss them); then SIGKILL to
every process of this user, other than this one, that still holds one of the
pipes the output arrives through (`/proc/<pid>/fd` links equal to the pipe's
`pipe:[inode]`): a descendant re-parented after the launcher exited is found
that way and no other process is touched -- never a process group, never a
name; then at most `grace` seconds for the output copy. Returns `(; killed,
ended, stopped, holders, message)`: `killed` some SIGKILL was sent; `ended`
the wait completed (false only when the output is still open `grace` seconds
later: the caller must not call `wait`/`success` on `proc` then, which would
block); `stopped` how many processes a SIGKILL reached; `holders` the pids
found holding the output pipe; `message` what happened, in words. Off Linux
only the launcher is signalled.
"""
function _kill_and_wait(proc::Base.Process; grace::Real=30.0, pipes::Vector{String}=_process_output_pipes(proc),
                        finished::Union{Nothing,Base.RefValue{Bool}}=nothing,
                        done::Union{Nothing,Base.Event}=nothing)
    own = finished === nothing
    fin = own ? Ref(false) : finished
    ev = own ? Base.Event(true) : something(done)
    own && (_notify_on_exit(proc, fin, ev); yield())
    stopped = 0
    root = try
        process_running(proc) ? Int(getpid(proc)) : 0
    catch
        0
    end
    launcher = root > 0 ? "the launcher (pid $(root)) was running" :
               string("the launcher had exited (", proc.termsignal == 0 ? "code $(proc.exitcode)" : "signal $(proc.termsignal)", ")")
    tree = root > 0 ? vcat(root, _process_descendants(root)) : Int[]
    for pid in tree
        ccall(:kill, Cint, (Cint, Cint), pid, Base.SIGKILL) == 0 && (stopped += 1)
    end
    process_running(proc) && kill(proc, Base.SIGKILL)
    descendants = isempty(tree) ? "" : string(", SIGKILL to it and ", length(tree) - 1, " descendant(s)")
    holders = fin[] ? Int[] : setdiff(_pipe_holders(pipes), tree)     # the tree's own fds close as it dies
    for pid in holders
        ccall(:kill, Cint, (Cint, Cint), pid, Base.SIGKILL) == 0 && (stopped += 1)
    end
    held = isempty(holders) ? "" : string("; its output was held open by pid(s) ", join(holders, ", "), ", SIGKILLed")
    if !fin[]
        settle = Timer(_ -> notify(ev), grace)
        wait(ev)
        close(settle)
    end
    still = fin[] ? "" :
        string("; its output was still open ", grace, " s later",
               isempty(pipes) ? " (its pipes could not be read, so no holder was looked for)" :
               " (no process of this user holding it was left to stop)")
    return (; killed=stopped > 0, ended=fin[], stopped, holders,
            message=string(launcher, descendants, held, still))
end

# Set `finished[]` and notify `done` once `proc` has exited and its output has been copied (`wait(proc)`), from a
# task of its own: the waiting side of `_wait_or_kill` and `_kill_and_wait`.
function _notify_on_exit(proc::Base.Process, finished::Base.RefValue{Bool}, done::Base.Event)
    @async begin
        try
            wait(proc)
        catch
        end
        finished[] = true
        notify(done)
    end
    return nothing
end

# The pipes a launched process's output arrives through, as /proc link targets (`pipe:[inode]`): the read ends
# this process holds for the output copy (the `PipeEndpoint`s of the copy tasks Base keeps on the Process,
# `proc.syncd`) and the launcher's own fd 1 and 2 while it runs. Linux; empty elsewhere or when none is readable.
function _process_output_pipes(proc::Base.Process)
    isdir("/proc/self/fd") || return String[]
    found = String[]
    for t in proc.syncd
        code = try
            t.code
        catch
            continue
        end
        for f in fieldnames(typeof(code))
            v = getfield(code, f)
            v isa Base.PipeEndpoint || continue
            link = try
                readlink("/proc/self/fd/$(Int(Base.cconvert(Cint, Base._fd(v))))")
            catch
                continue
            end
            startswith(link, "pipe:") && push!(found, link)
        end
    end
    pid = try
        process_running(proc) ? Int(getpid(proc)) : 0
    catch
        0
    end
    for fd in (1, 2)
        pid > 0 || break
        link = try
            readlink("/proc/$(pid)/fd/$(fd)")
        catch
            continue
        end
        startswith(link, "pipe:") && push!(found, link)
    end
    return unique(found)
end

# The processes of this user, this one excluded, holding any of `pipes` (`pipe:[inode]` link targets) open, read
# from /proc/<pid>/fd; empty off Linux.
function _pipe_holders(pipes::Vector{String})
    (isempty(pipes) || !isdir("/proc")) && return Int[]
    me = getpid()
    uid = ccall(:getuid, Cuint, ())
    holders = Int[]
    for entry in readdir("/proc")
        all(isdigit, entry) || continue
        pid = parse(Int, entry)
        pid == me && continue
        owner = try
            stat(joinpath("/proc", entry)).uid
        catch
            continue
        end
        owner == uid || continue
        fds = try
            readdir(joinpath("/proc", entry, "fd"))
        catch
            continue
        end
        for fd in fds
            link = try
                readlink(joinpath("/proc", entry, "fd", fd))
            catch
                continue
            end
            if link in pipes
                push!(holders, pid)
                break
            end
        end
    end
    return holders
end

# Every descendant of process `root` now, by parent id from /proc (Linux); empty elsewhere.
function _process_descendants(root::Integer)
    isdir("/proc") || return Int[]
    children = Dict{Int,Vector{Int}}()
    for entry in readdir("/proc")
        all(isdigit, entry) || continue
        stat = try
            read(joinpath("/proc", entry, "stat"), String)
        catch
            continue
        end
        close_paren = findlast(')', stat)
        close_paren === nothing && continue
        fields = split(stat[close_paren+1:end])
        length(fields) >= 2 || continue
        ppid = tryparse(Int, fields[2])
        ppid === nothing || push!(get!(children, ppid, Int[]), parse(Int, entry))
    end
    found = Int[]
    frontier = [Int(root)]
    while !isempty(frontier)
        for child in get(children, pop!(frontier), Int[])
            child in found && continue
            push!(found, child)
            push!(frontier, child)
        end
    end
    return found
end

"""
Run one MPI leg: launch the child at `ranks` ranks under the launcher, bounded
by the contract's `timeout` (`_wait_or_kill`: SIGKILL to the launcher and its
ranks past it), and return `(ok, output)`; a killed leg's output ends with the
watchdog's line.
"""
function _mpi_pic_contract_launch(c::StrongStrongPICMultiProcessConsistencyContract,
                                  ranks::Int, out::AbstractString)
    launcher = c.mpiexec isa Cmd ? c.mpiexec : Cmd([String(c.mpiexec)])
    child = joinpath(pkgdir(@__MODULE__), "src", "contracts", "mpi_pic_consistency_child.jl")
    args = _mpi_pic_contract_args(c, ranks, out)
    cmd = `$(launcher) -n $(ranks) $(Base.julia_cmd()) --startup-file=no --threads=$(c.threads_per_rank) $(child) $(args)`
    env = Pair{String,String}["JULIA_LOAD_PATH" => join(Base.LOAD_PATH, ":")]
    project = Base.active_project()
    project === nothing || push!(env, "JULIA_PROJECT" => project)
    cmd = addenv(cmd, env...)
    buffer = IOBuffer()
    proc = run(pipeline(cmd; stdout=buffer, stderr=buffer); wait=false)
    w = _wait_or_kill(proc, c.timeout)
    output = String(take!(buffer))
    return w.ok, w.timed_out ? string(output, "\n", w.message) : output
end

function _mpi_pic_contract_read(out::AbstractString)
    return HDF5.h5open(out, "r") do f
        rows(name) = read(f[name])
        toRep(m) = Phase6DRep(m[:, 1], m[:, 2], m[:, 3], m[:, 4], m[:, 5], m[:, 6])
        (rep1=toRep(rows("beam1")), rep2=toRep(rows("beam2")),
         turns=Vector{Int}(read(f["turns"])), values=Vector{Float64}(read(f["values"])),
         nranks=Int(read(f["nranks"])),
         # the shard rule the child's communicator recorded: requested, and in force
         shard=Symbol(read(f["shard"])), chunk_aligned=read(f["chunk_aligned"]) != 0)
    end
end

description(::Type{StrongStrongPICMultiProcessConsistencyContract}) =
    "Checks the PIC collide's CPU, MPI (per rank count) and CUDA results against each other: one rank bitwise, more ranks and the device at their stated tolerances."

function validate(contract::StrongStrongPICMultiProcessConsistencyContract; kwargs...)
    _reject_unknown_validate_kwargs(contract, kwargs)
    metrics = Dict{Symbol,Any}(:ranks => collect(contract.ranks), :shard => contract.shard,
                               :mpi_ranks_checked => 0, :cuda_status => :not_run)
    # The launch checks, before any process is launched: the shard rule is one
    # of the policy's, every rank count is positive, and under :chunk_aligned
    # every rank count divides the reduction chunks -- the policy's own refusal
    # (`_mp_shard_range`), which :balanced lifts (2026-11-23).
    contract.shard in _MULTI_PROCESS_SHARD_RULES || return ContractResult(false,
        "shard must be one of $(_MULTI_PROCESS_SHARD_RULES); got $(repr(contract.shard))";
        metrics=metrics)
    nonpositive = [p for p in contract.ranks if p < 1]
    isempty(nonpositive) || return ContractResult(false,
        "rank counts must be positive; got $(nonpositive)"; metrics=metrics)
    bad = contract.shard === :chunk_aligned ?
        [p for p in contract.ranks if _REDUCTION_CHUNKS % p != 0] : Int[]
    isempty(bad) || return ContractResult(false,
        "rank counts $(bad) cannot divide the $(_REDUCTION_CHUNKS) reduction chunks; " *
        "the chunk-aligned shard rule accepts " *
        join((p for p in 1:_REDUCTION_CHUNKS if _REDUCTION_CHUNKS % p == 0), ", ") *
        "; shard = :balanced accepts any rank count (more ranks then agree at the stated tolerances)";
        metrics=metrics)
    if contract.mpiexec === nothing
        metrics[:mpi_status] = :skipped
        return ContractResult(:skipped,
            "no MPI launcher given: pass mpiexec=<launcher command> " *
            "(MPICH_jll.mpiexec() in the suite). The CPU/MPI legs were NOT exercised.";
            metrics=metrics)
    end
    base = _mpi_pic_contract_base(contract)
    old_seed = global_rng_seed()
    old_method = global_rng_method()
    failures = String[]
    worst_rel = 0.0
    worst_lum_rel = 0.0
    cuda_skip = nothing
    try
        # The CPU reference, in this process, at the child's worker count.
        set_global_rng!(seed=contract.seed, method=:philox)
        base1, base2 = _strong_strong_contract_base_beams(base)
        beam1 = _strong_strong_contract_beam(base1, CPUThreadsBackend)
        beam2 = _strong_strong_contract_beam(base2, CPUThreadsBackend)
        cpu = mktempdir() do dir
            path = joinpath(dir, "cpu.h5")
            task = _strong_strong_contract_task(
                base, path; policy=CPUThreadsExecutionPolicy(threads=contract.threads_per_rank))
            execute!(task, beam1, beam2; turns=contract.turns)
            (rep1=beam1.rep, rep2=beam2.rep,
             values=_strong_strong_contract_luminosity_series(path))
        end
        for P in contract.ranks
            leg = mktempdir() do dir
                out = joinpath(dir, "mpi_$(P).h5")
                ok, output = _mpi_pic_contract_launch(contract, P, out)
                ok && isfile(out) || return (ok=false, output=output, result=nothing)
                (ok=true, output=output, result=_mpi_pic_contract_read(out))
            end
            if !leg.ok
                tail = last(leg.output, 2000)
                push!(failures, "the $(P)-rank child failed or timed out: " * tail)
                metrics[Symbol("mpi_$(P)_status")] = :failed
                continue
            end
            r = leg.result
            metrics[:mpi_ranks_checked] += 1
            r.nranks == P || push!(failures,
                "the $(P)-rank child reported $(r.nranks) rank(s): the launcher did not divide it")
            # The shard rule the child's communicator recorded, against the
            # request (a configuration set is not a configuration the code read).
            metrics[Symbol("mpi_$(P)_chunk_aligned")] = r.chunk_aligned
            r.shard === contract.shard || push!(failures,
                "the $(P)-rank child ran under shard = $(repr(r.shard)), not the requested $(repr(contract.shard))")
            r.chunk_aligned == _mp_chunk_aligned(P, contract.shard) || push!(failures,
                "the $(P)-rank child recorded chunk_aligned = $(r.chunk_aligned), but " *
                "$(repr(contract.shard)) at $(P) ranks is $(_mp_chunk_aligned(P, contract.shard) ? "" : "not ")chunk-aligned")
            length(r.values) == length(cpu.values) || push!(failures,
                "the $(P)-rank luminosity series has $(length(r.values)) turns, the CPU one $(length(cpu.values))")
            m1 = _contract_coordinate_metrics(cpu.rep1, r.rep1, contract.atol, contract.rtol)
            m2 = _contract_coordinate_metrics(cpu.rep2, r.rep2, contract.atol, contract.rtol)
            lum_rel = length(r.values) == length(cpu.values) ?
                maximum(abs(b - a) / max(abs(a), eps(Float64)) for (a, b) in zip(cpu.values, r.values); init=0.0) : Inf
            bitwise = all(map(==, coordinate_arrays(cpu.rep1), coordinate_arrays(r.rep1))) &&
                      all(map(==, coordinate_arrays(cpu.rep2), coordinate_arrays(r.rep2))) &&
                      r.values == cpu.values
            metrics[Symbol("mpi_$(P)_status")] = :compared
            metrics[Symbol("mpi_$(P)_bitwise")] = bitwise
            metrics[Symbol("mpi_$(P)_max_abs_error")] = max(m1[:max_abs_error], m2[:max_abs_error])
            # The criterion and its margin: the pointwise ratio to what
            # atol/rtol allow (pass is <= 1), and the same difference against
            # the beam scale, which is the number to read.
            metrics[Symbol("mpi_$(P)_max_allowed_ratio")] =
                max(m1[:max_allowed_ratio], m2[:max_allowed_ratio])
            metrics[Symbol("mpi_$(P)_global_rel_error")] =
                max(m1[:global_rel_error], m2[:global_rel_error])
            metrics[Symbol("mpi_$(P)_luminosity_rel_error")] = lum_rel
            worst_rel = max(worst_rel, m1[:max_abs_error], m2[:max_abs_error])
            worst_lum_rel = max(worst_lum_rel, lum_rel)
            if P == 1
                # The campaign's literal requirement: one rank IS the CPU policy.
                bitwise || push!(failures,
                    "one rank under MPI does not reproduce the CPU policy bit for bit " *
                    "(max abs coordinate error $(metrics[Symbol("mpi_1_max_abs_error")]), " *
                    "luminosity rel $(lum_rel))")
            else
                (m1[:passed_tolerance] && m2[:passed_tolerance]) || push!(failures,
                    "$(P) ranks moved the coordinates past atol=$(contract.atol), rtol=$(contract.rtol) " *
                    "(max abs error $(metrics[Symbol("mpi_$(P)_max_abs_error")]))")
                lum_rel <= contract.luminosity_rtol || push!(failures,
                    "$(P) ranks moved the luminosity by $(lum_rel) relative, past $(contract.luminosity_rtol)")
            end
        end
        metrics[:mpi_status] = metrics[:mpi_ranks_checked] == length(contract.ranks) ? :compared : :incomplete
        if contract.cuda
            cuda = validate(base)
            metrics[:cuda_status] = cuda.status
            if cuda.status === :passed
                metrics[:cuda_max_abs_error] = cuda.metrics[:max_abs_error]
                metrics[:cuda_luminosity_rel_error] = cuda.metrics[:luminosity_rel_error]
                # MPI against CUDA, by composition: each leg's distance from the
                # CPU bounds their distance from each other.
                metrics[:mpi_cuda_luminosity_bound] = worst_lum_rel + cuda.metrics[:luminosity_rel_error]
            elseif cuda.status === :failed
                push!(failures, "the CPU/CUDA leg failed: " * cuda.message)
            else
                cuda_skip = cuda.message
            end
        end
    finally
        set_global_rng!(seed=old_seed, method=old_method)
    end
    isempty(failures) || return ContractResult(false,
        "strong-strong PIC CPU/MPI/CUDA consistency: " * join(failures, "; "); metrics=metrics)
    mpi_note = "one rank under MPI is the CPU policy bit for bit; " *
        "$(join(string.(filter(>(1), contract.ranks)), ", ")) ranks agree with it to " *
        "$(round(worst_rel; sigdigits=3)) abs / $(round(worst_lum_rel; sigdigits=3)) rel luminosity " *
        "(shard = $(repr(contract.shard)))"
    # A requested leg that did not run is not a pass: the MPI legs' outcome is
    # reported, and the status says the three-way claim was NOT established.
    cuda_skip === nothing || return ContractResult(:skipped,
        "strong-strong PIC: " * mpi_note * "; the CPU/CUDA leg was NOT exercised (" *
        cuda_skip * "). Pass cuda=false to claim the CPU/MPI legs alone."; metrics=metrics)
    cuda_note = contract.cuda ? "CPU/CUDA at its contract's tolerance" : "CUDA leg not requested"
    return ContractResult(true, "strong-strong PIC: " * mpi_note * "; " * cuda_note * ".";
        residual=worst_rel, metrics=metrics)
end

function _strong_strong_contract_luminosity_series(path)
    series = read(TaskOutput(path), :luminosity; name="ip")
    isempty(series.value) && error("strong-strong contract produced no luminosity records")
    return collect(series.value)
end

function _strong_strong_contract_cpu_cache_history(task)
    caches = [value for value in values(task.runtime_cache)
              if value isa _PICGreenCache]
    isempty(caches) && return (0, 0, 0)
    length(caches) == 1 || error("expected one CPU PIC Green cache")
    cache = only(caches)
    return (cache.hits, cache.misses, cache.rebuilds)
end

function _strong_strong_contract_cuda_cache_history(task)
    workspaces = [value for value in values(task.runtime_cache)
                  if hasproperty(value, :mesh_green_cache)]
    isempty(workspaces) && return (0, 0, 0)
    length(workspaces) == 1 || error("expected one CUDA PIC workspace")
    cache = only(workspaces).mesh_green_cache
    return (cache.hits, cache.misses, cache.rebuilds)
end

# The number of meshes each backend's Green cache holds after the run: one
# entry per mesh the interaction grid defines, so it says which grid ran
# (`2 * nslices^2` slice-pair meshes, `2 * nslices * (nslices + 1)` node meshes).
function _strong_strong_contract_cpu_cache_entries(task)
    caches = [value for value in values(task.runtime_cache) if value isa _PICGreenCache]
    isempty(caches) && return 0
    return length(only(caches).entries)
end

function _strong_strong_contract_cuda_cache_entries(task)
    workspaces = [value for value in values(task.runtime_cache)
                  if hasproperty(value, :mesh_green_cache)]
    isempty(workspaces) && return 0
    return length(only(workspaces).mesh_green_cache.entries)
end

# ---------------------------------------------------------------------------
# Physics contracts (concrete AbstractPhysicsContract implementations)
# ---------------------------------------------------------------------------

"""
    SymplecticityContract(; step=3.0e-7, default_tolerance=1.0e-11, lorentz_angle=0.01,
                          lorentz_inverse_tolerance=1.0e-10,
                          lorentz_determinant_tolerance=2.0e-7)

Finite-difference symplecticity of the six-dimensional runtime maps: for each
checked element the Jacobian `J` of the map at a reference phase-space point
must satisfy `norm(J' * S * J - S, Inf) <= max(case tolerance, default_tolerance)`.
Covers the declared `Symplectic6DMap` runtime variants, including ordinary
`Linear6D` and `ParticleLinear6D` with its coordinate source evaluated once
before finite differences. The lattice maps include thick magnets, thin
kickers and multipoles, markers, RF cavities and the weak-strong beam-beam maps
(`ThinStrongBeam`, `GaussianStrongBeam`, whose synchro-beam slingshot term
exists precisely to keep the sliced 6D kick symplectic). Hirata's crossing
Lorentz maps are checked separately as *quasi*-symplectic: exact inverse
transformations with Jacobian determinants `sec(angle)^3` / `cos(angle)^3`,
which must not be judged by `J' * S * J`. The stochastic radiation map is
intentionally out of scope. Mirrors `validation/symplecticity_validation.jl`.

Reading the residuals: linear maps sit at roundoff (~1e-13) because central
differences are exact for them; the nonlinear beam-beam kicks sit at ~8e-8 at
the default step, and a step scan shows that number scales exactly as
`step^2` (7.9e-10 at 3e-8 through 7.9e-4 at 3e-5) — it is the finite
difference's truncation error, not the map's defect, which is bounded below
~1e-9.
"""
Base.@kwdef struct SymplecticityContract <: AbstractPhysicsContract
    step::Float64 = 3.0e-7
    # A floor, applied as `max(case.tolerance, default_tolerance)`, so raising
    # it relaxes every case at once. It must therefore sit at or below the
    # tightest per-case tolerance, or that case's declared value never binds:
    # at the former 5.0e-7 the four 5.0e-8 linear-map cases were judged ten
    # times looser than they declare, against measured residuals of ~1.5e-13.
    default_tolerance::Float64 = 1.0e-11
    lorentz_angle::Float64 = 0.01
    # The Lorentz half's two criteria, as FIELDS (2026-08-05_b audit, U4-16).
    # They were literals in the function body -- `inverse_residual <= 1.0e-10 &&
    # determinant_error <= 2.0e-7` -- so `default_tolerance`, which the struct
    # documents as the knob, reached only the twelve case residuals and not the
    # crossing-map half of what this contract checks. A caller tightening it to
    # probe a regression saw the Lorentz verdict never move. Values unchanged;
    # they are simply reachable now, and the boost pair is quasi-symplectic by
    # construction (det = sec^3 / cos^3), so these are not the case tolerance
    # under another name and are deliberately separate knobs.
    lorentz_inverse_tolerance::Float64 = 1.0e-10
    lorentz_determinant_tolerance::Float64 = 2.0e-7
end

description(::Type{SymplecticityContract}) =
    "Checks finite-difference 6D symplecticity of the runtime maps, including the weak-strong beam-beam kicks."

"""
The single probe point every `SymplecticityContract` case is evaluated at, and
the one `validation/symplecticity_validation.jl` mirrors.

Named rather than written out three times (twice here, once in the validation
script) so the mirror cannot drift -- the same reasoning that made the case list
itself shared (2026-08-05_b audit, U24-7). Off-axis in all six coordinates, so
no term of a map can vanish by accident of the probe.
"""
const SYMPLECTICITY_PROBE_POINT = [4.0e-4, 1.0e-4, -2.0e-4, -1.5e-4, 1.2e-3, 2.0e-4]

function _symplectic_form6()
    S = zeros(Float64, 6, 6)
    for coordinate in (1, 3, 5)
        S[coordinate, coordinate + 1] = 1.0
        S[coordinate + 1, coordinate] = -1.0
    end
    return S
end

function _contract_fd_jacobian6(map, q0, step)
    q = collect(Float64, q0)
    jacobian = Matrix{Float64}(undef, 6, 6)
    for column in 1:6
        h = step * max(abs(q[column]), 1.0)
        dq = zeros(Float64, 6)
        dq[column] = h
        plus = collect(Float64, map(q .+ dq))
        minus = collect(Float64, map(q .- dq))
        jacobian[:, column] .= (plus .- minus) ./ (2h)
    end
    return jacobian
end

"""Bind one particle once; finite differences below keep its tune labels frozen."""
function _particle_tune_symplecticity_fixture(q0)
    calls = Ref(0)
    source = TuneFunction((x, px, y, py, z, pz) -> begin
        calls[] += 1
        (0.21 + 0.4x, 0.32 + 0.3y, -0.04 + 0.2z)
    end; planes=(:nux, :nuy, :nuz))
    spec = Linear6DSpec(beta1=(0.8, 0.072, 90.0), beta2=(0.82, 0.075, 91.0),
        alpha1=(0.03, -0.02, 0.01), alpha2=(0.01, -0.03, 0.02),
        dmu=(0.08, 0.12, 0.02), particle_tunes=source,
        zeta1=(0.002, -0.001, 0.0, 0.0), eta1=(0.001, 0.0, -0.001, 0.0),
        R1=(0.001, -0.0005, 0.0003, 0.0007),
        zeta2=(0.001, 0.0005, -0.0003, 0.0002),
        eta2=(-0.0004, 0.0001, 0.0002, -0.0001),
        R2=(0.0006, 0.0002, -0.0001, 0.0005))
    rep = Phase6DRep(ntuple(k -> [q0[k]], 6)...)
    task = TrackingTask((spec,); policy=CPUThreadsExecutionPolicy(threads=1))
    execute!(task, rep; turns=1)
    op = only(values(task.particle_tunes[].bindings)).op
    return (name=:ParticleLinear6D, element=op, q0=q0, tolerance=2.0e-11,
            context=TrackingContext(), source_calls=calls)
end

"""Apply a symplecticity case with its prepared label/context, when present."""
_symplecticity_case_track(case, q) = hasproperty(case, :context) ?
    case.element(case.context, 1, q...) : case.element(q...)

function _symplecticity_contract_cases()
    linear = Linear6D(Linear6DSpec{Float64}(;
        beta1=(0.8, 0.072, 90.0), beta2=(0.82, 0.075, 91.0),
        alpha1=(0.0, 0.0, 0.0), alpha2=(0.01, -0.02, 0.0),
        dmu=(0.08, 0.12, 0.02),
        zeta1=(0.002, -0.001, 0.0, 0.0), eta1=(0.001, 0.0, -0.001, 0.0),
        R1=(0.001, -0.0005, 0.0003, 0.0007),
        zeta2=(0.001, 0.0005, -0.0003, 0.0002),
        eta2=(-0.0004, 0.0001, 0.0002, -0.0001),
        R2=(0.0006, 0.0002, -0.0001, 0.0005)))
    covariance = [
        1.21e-8   1.0e-9   2.4e-9  -3.0e-10
        1.0e-9    4.0e-8   2.0e-10  1.5e-9
        2.4e-9    2.0e-10  6.4e-9  -6.0e-10
       -3.0e-10   1.5e-9  -6.0e-10  2.25e-8
    ]
    # One builder, three drifts: the kernel's docstring (`?ThinStrongBeamSpec`) documents all three named
    # virtual drifts as "exact flows of their own Hamiltonian, so all three are
    # symplectic", and only `:hirata` was ever checked. Measured residuals are
    # identical across the three (7.908e-8 at step 3e-7, scaling as step^2), so
    # the shared Gaussian kick sets the truncation floor and the drift choice
    # adds nothing to it.
    # The thin kind through its internal builder (its public constructor was
    # removed in the API cleanup; the kind stays as the Gaussian's stored
    # kernel and its runtime as the per-slice kernel), the Gaussian in its
    # self-contained form (stage 2).
    thin_with(drift) = ThinStrongBeam(_thin_strong_beam_spec(Float64;
        kbb=1.0e-8, covariance=covariance, center=(2.0e-5, -1.0e-5, 3.0e-4),
        angle=(3.0e-4, -2.0e-4, 0.0), virtual_drift=drift))
    thin = thin_with(:hirata)
    gaussian = GaussianStrongBeam(GaussianStrongBeamSpec{Float64}(;
        kbb=8.0e-9, covariance=covariance, center=(-1.0e-5, 2.0e-5, -2.0e-4),
        angle=(2.0e-4, -1.0e-4, 0.0), virtual_drift=:hirata,
        ns=3, sigz=7.0e-3, slice_method=:equal_area))
    q0 = copy(SYMPLECTICITY_PROBE_POINT)
    # The twelve older cases' tolerances, re-frozen at ~100x their measured
    # residual (2026-10-18 audit, F-51; the principle the fifteen newer cases
    # below state). They were the file's older round numbers, 3e5 to 1.2e7
    # times the residual: a linear map whose matrix acquired a 1e-9
    # non-symplectic entry passed at 5e-8 (measured: a CrabDispersion kernel
    # writing `pz += 1e-9 x` gives residual 1.0e-9, passed at 5e-8, fails at
    # 2e-11). Measured 2026-10-20 in both CPU arms (native sapphirerapids and
    # `-C haswell` with Haswell OpenBLAS kernels, identical to four digits):
    # Linear6D 1.502e-13, CrabDispersion 1.319e-13, MomentumDispersion
    # 1.807e-13, XYCoupling 1.319e-13, ThinCrabCavity 1.319e-13,
    # ChromaticityKick 4.163e-13, Solenoid 5.413e-13, SolenoidCurvedMultipole
    # 2.118e-10; the four beam-beam cases sit at 7.908e-8 and 4.24e-8 against
    # 5e-7 (ratio 0.158 / 0.085), the finite-difference truncation floor the
    # docstring explains, and keep their value.
    return (
        (name=:Linear6D, element=linear, q0=q0, tolerance=2.0e-11),
        _particle_tune_symplecticity_fixture(q0),
        (name=:CrabDispersion,
         element=CrabDispersion(CrabDispersionSpec{Float64}(
             zeta1=0.02, zeta2=-0.01, zeta3=0.004, zeta4=0.002)),
         q0=q0, tolerance=2.0e-11),
        (name=:MomentumDispersion,
         element=MomentumDispersion(MomentumDispersionSpec{Float64}(
             eta1=0.03, eta2=-0.006, eta3=0.002, eta4=0.01)),
         q0=q0, tolerance=2.0e-11),
        (name=:XYCoupling, element=XYCoupling(0.01, -0.003, 0.002, 0.004),
         q0=q0, tolerance=2.0e-11),
        (name=:ThinCrabCavity,
         element=ThinCrabCavity{2}(197.0e6; strengthX=(1.0e-5, -2.0e-6),
             strengthY=(3.0e-6, 0.0), phase=(0.0, 0.2)),
         q0=q0, tolerance=2.0e-11),
        (name=:ChromaticityKick,
         element=ChromaticityKick(ChromaticityKickSpec{Float64}(;
             xi=(1.2, -0.8), beta=(0.82, 0.075), alpha=(0.01, -0.02),
             zeta=(0.002, -0.001, 0.0, 0.0), eta=(0.001, 0.0, -0.001, 0.0),
             R=(0.001, -0.0005, 0.0003, 0.0007))),
         q0=q0, tolerance=5.0e-11),
        (name=:ThinStrongBeam, element=thin, q0=q0, tolerance=5.0e-7),
        (name=:ThinStrongBeamChromatic, element=thin_with(:chromatic), q0=q0,
         tolerance=5.0e-7),
        (name=:ThinStrongBeamExact, element=thin_with(:exact), q0=q0,
         tolerance=5.0e-7),
        (name=:GaussianStrongBeam, element=gaussian, q0=q0, tolerance=5.0e-7),
        # The solenoid DECLARES this contract in its metadata; the tripwire in
        # `validate` fails when a declaring kind is missing from this list —
        # the declaration existed with no case and nothing noticed
        # (2026-08-05 audit, U3-3).
        (name=:Solenoid,
         element=Solenoid(SolenoidSpec(L=1.3, ks=1.7, nst=1)), q0=q0,
         tolerance=1.0e-10),
        (name=:SolenoidCurvedMultipole,
         element=Solenoid(SolenoidSpec(L=1.3, ks=1.7, h=0.18, kskew=(0.05,),
                                       nst=8)), q0=q0, tolerance=5.0e-8),
        # The other fifteen kinds that declare Symplectic6DMap (2026-08-05_b
        # audit, U4-8). Before this the list held 12 cases for 7 of the 22
        # declaring kinds, and the tripwire below derived its obligation from
        # `meta.contracts` -- a set containing exactly ONE element, :solenoid --
        # so removing any of the other eleven cases would not have tripped it.
        # The lattice magnets among these are checked against PTC, which is a
        # different claim (agreement with an external code, not
        # ||J'SJ - S|| <= tol); the thin kickers, marker and RF cavity were
        # checked by neither.
        #
        # Tolerances are ~100x the measured residual rather than the file's
        # older round numbers, so they can actually catch a break: measured
        # here, thin elements 1.3e-13, drift/quad/sext/oct/multipole 2.0e-11 to
        # 7.8e-11, sbend 2.6e-10, thin RF cavity 5.5e-11 on the old inconsistent
        # pair (below 2e-13 on the consistent pair, see the cavity case).
        (name=:Drift, element=compile_runtime(DriftSpec(L=0.35, h=0.02)),
         q0=q0, tolerance=1.0e-8),
        (name=:Quadrupole,
         element=compile_runtime(QuadrupoleSpec(L=0.4, k1=0.8, nst=2)),
         q0=q0, tolerance=1.0e-8),
        (name=:Sextupole,
         element=compile_runtime(SextupoleSpec(L=0.25, k2=6.0, nst=2)),
         q0=q0, tolerance=1.0e-8),
        (name=:Octupole,
         element=compile_runtime(OctupoleSpec(L=0.15, k3=80.0, nst=2)),
         q0=q0, tolerance=1.0e-8),
        (name=:Multipole,
         element=compile_runtime(MultipoleSpec(L=0.3, k1=0.5, k2=4.0, nst=2)),
         q0=q0, tolerance=1.0e-8),
        (name=:SBend,
         element=compile_runtime(SBendSpec(L=1.1, angle=0.05, k1=0.2, e1=0.02,
                                           e2=0.015, nst=2)),
         q0=q0, tolerance=1.0e-8),
        # The same bend with SAD's hard-edge dipole fringe (`bend_fringe_model
        # = :sad`, plan step 7 (c)): exactly symplectic, the flow of its own
        # generator (theory note, Section 6.3.3); measured 2026-12-07 1.07e-11,
        # the finite-difference floor (the :exact case above 7.6e-12 the same
        # day), held to about 100 times that.
        (name=:SBendSADFringe,
         element=compile_runtime(SBendSpec(L=1.1, angle=0.05, k1=0.2, e1=0.02,
                                           e2=0.015, nst=2, bend_fringe_model=:sad)),
         q0=q0, tolerance=1.0e-9),
        # beta0 DERIVED from gamma0, not chosen alongside it. This case
        # carried `beta0=0.99, gamma0=100.0` -- a pair no particle can have,
        # since gamma0 = 100 means beta0 = 0.99994999... The two conversions it
        # exercises are mutual inverses only on a consistent pair, so the
        # fixture was asking the contract to certify a map built on impossible
        # physics; it passed at 1.5e-10 by accident of how the old cancelling
        # forms were written. On the consistent pair the same case measures
        # 1.8e-13 (2026-08-05_b audit, U14-4). Since the API cleanup
        # (owner decisions 4 and 6, 2026-12-05) the cavity takes `gamma0` alone
        # and derives beta0 = sqrt((100 - 1)(100 + 1))/100 at compile, the
        # number this fixture typed, bit for bit; no pair can be typed.
        (name=:ThinRFCavity,
         element=compile_runtime(ThinRFCavitySpec(197.0e6; strength=1.0e-4, gamma0=100.0)),
         q0=q0, tolerance=1.0e-11),
        (name=:ThinMultipole,
         element=compile_runtime(ThinMultipoleSpec(knl=(0.0, 0.05, 1.2))),
         q0=q0, tolerance=1.0e-11),
        (name=:ThinDipole, element=compile_runtime(ThinDipoleSpec(k0l=1.0e-3)),
         q0=q0, tolerance=1.0e-11),
        (name=:ThinQuadrupole,
         element=compile_runtime(ThinQuadrupoleSpec(k1l=0.05)),
         q0=q0, tolerance=1.0e-11),
        (name=:ThinSextupole, element=compile_runtime(ThinSextupoleSpec(k2l=1.2)),
         q0=q0, tolerance=1.0e-11),
        (name=:HKicker, element=compile_runtime(HKickerSpec(hkick=1.0e-4)),
         q0=q0, tolerance=1.0e-11),
        (name=:VKicker, element=compile_runtime(VKickerSpec(vkick=1.0e-4)),
         q0=q0, tolerance=1.0e-11),
        (name=:Kicker,
         element=compile_runtime(KickerSpec(hkick=1.0e-4, vkick=-5.0e-5)),
         q0=q0, tolerance=1.0e-11),
        # New distributed maps, 2026-11-29 native CPU measurement:
        # residuals 7.23e-13 / 1.20e-12 / 4.21e-13; bounds about 100x.
        (name=:Corrector,
         element=compile_runtime(CorrectorSpec(L=0.6, hkick=0.002,
                                               vkick=-0.001, nst=3)),
         q0=q0, tolerance=1.0e-10),
        # The cavities' reference is `gamma0` since the hygiene batch (beta0
        # 0.9524 derived, against the 0.95 typed before).
        (name=:RFCavity,
         element=compile_runtime(RFCavitySpec(L=0.6, frequency=197.0e6,
             strength=0.003, phase=0.2, gamma0=3.2, nst=3)),
         q0=q0, tolerance=2.0e-10),
        (name=:CrabCavity,
         element=compile_runtime(CrabCavitySpec(L=0.6, frequency=197.0e6,
             strengthX=0.002, strengthY=-0.001, phase=0.2,
             gamma0=3.2, nst=3)),
         q0=q0, tolerance=5.0e-11),
        # Structurally trivial -- the identity is symplectic by inspection --
        # but the obligation is derived, and an exemption here would be a
        # hand-maintained hole of exactly the kind this tripwire exists to close.
        (name=:Marker, element=compile_runtime(MarkerSpec()),
         q0=q0, tolerance=1.0e-11),
    )
end

function validate(contract::SymplecticityContract; kwargs...)
    _reject_unknown_validate_kwargs(contract, kwargs)
    metrics = Dict{Symbol,Any}()
    S = _symplectic_form6()
    worst_ratio = 0.0
    all_passed = true
    cases = _symplecticity_contract_cases()
    for case in cases
        J = _contract_fd_jacobian6(q -> _symplecticity_case_track(case, q), case.q0, contract.step)
        residual = norm(transpose(J) * S * J - S, Inf)
        tolerance = max(case.tolerance, contract.default_tolerance)
        metrics[Symbol(case.name, :_residual)] = residual
        worst_ratio = max(worst_ratio, residual / tolerance)
        all_passed &= residual <= tolerance
        if hasproperty(case, :source_calls)
            metrics[Symbol(case.name, :_source_calls)] = case.source_calls[]
            all_passed &= case.source_calls[] == 1
        end
    end

    # Hirata Lorentz crossing maps: quasi-symplectic pair.
    q0 = copy(SYMPLECTICITY_PROBE_POINT)
    forward = LorentzBoost(contract.lorentz_angle)
    reverse = RevLorentzBoost(contract.lorentz_angle)
    forward_det = det(_contract_fd_jacobian6(q -> forward(q...), q0, contract.step))
    reverse_det = det(_contract_fd_jacobian6(q -> reverse(q...), q0, contract.step))
    inverse_residual = max(
        norm(collect(reverse(forward(q0...)...)) .- q0, Inf),
        norm(collect(forward(reverse(q0...)...)) .- q0, Inf))
    determinant_error = max(abs(forward_det - sec(contract.lorentz_angle)^3),
                            abs(reverse_det - cos(contract.lorentz_angle)^3))
    metrics[:lorentz_inverse_residual] = inverse_residual
    metrics[:lorentz_determinant_error] = determinant_error
    lorentz_passed = inverse_residual <= contract.lorentz_inverse_tolerance &&
                     determinant_error <= contract.lorentz_determinant_tolerance
    all_passed &= lorentz_passed

    # Declaration↔case tripwire (2026-08-05 audit, U3-3), derived from the
    # STRUCTURAL declaration rather than the contract list (2026-08-05_b audit,
    # U4-8).
    #
    # The obligation used to be `SymplecticityContract ∈ meta.contracts`, and
    # that set was measured to be exactly `[:solenoid]` -- one kind. Eleven of
    # the twelve cases could have been deleted without tripping anything, and a
    # new symplectic element added the way the existing 21 were (declaring only
    # ElementTrackingBackendConsistencyContract) was invisible. Deriving from
    # `Symplectic6DMap ∈ meta.tracking_methods` moves the obligation from a
    # declaration nobody maintains to one the element cannot avoid making: it is
    # how the element says how it tracks. That took the guarded set from 1 kind
    # to 22, of which 7 had a case.
    uncovered = Symbol[]
    uncovered_variants = String[]
    for T in registered_element_specs()
        meta = _element_meta_or_nothing(T)
        meta === nothing && continue
        any(M -> M === Symplectic6DMap, meta.tracking_methods) || continue
        variants = runtime_variants(T, Symplectic6DMap)
        isempty(variants) && push!(uncovered, meta.kind)
        for runtime in variants
            if !(runtime isa Type && any(case -> case.element isa runtime, cases))
                push!(uncovered, meta.kind)
                push!(uncovered_variants, "$(meta.kind).$(runtime)")
            end
        end
    end
    unique!(uncovered)
    metrics[:kinds_declaring_without_case] = length(uncovered)
    metrics[:runtime_variants_declaring_without_case] = length(uncovered_variants)
    all_passed &= isempty(uncovered)

    message = if !isempty(uncovered)
        "kinds tracking with Symplectic6DMap have no case in the contract's list: " *
        join(sort(uncovered), ", ") * "; uncovered runtime variants: " *
        join(sort(uncovered_variants), ", ")
    elseif all_passed
        "All 6D runtime maps are finite-difference symplectic within tolerance; the Lorentz crossing pair is exact-inverse quasi-symplectic."
    else
        "A runtime map failed the finite-difference symplecticity check."
    end
    return ContractResult(all_passed, message; residual=worst_ratio, metrics=metrics)
end

"""
    HighEnergyWeakStrongLimitContract(; n_particles=20000, nslices=5, pic_grid=96,
                                      electron_gev=1.0e100,
                                      gaussian_atol=2.0e-14,
                                      gaussian_luminosity_rtol=2.0e-12,
                                      pic_luminosity_rtol=0.08, pic_size_rtol=0.08)

Verify the high-energy weak-strong limit of the strong-strong collision: with
the electron energy made effectively infinite, the electron beam must be
unchanged and the proton beam must receive exactly the frozen-source
weak-strong kick.

The soft-Gaussian half is held to machine precision (2e-14) against a
frozen-source reference, and what that establishes is precise: at infinite
source energy the strong-strong SCHEDULING reduces to the weak-strong
construction -- slice ordering, slice weights, `kbb`, `klum` and the virtual
drift plumbing. It is **not** an independent check of the kick itself.
`_wsl_weakstrong_reference!` calls `_slice_collision_order`,
`_slice_transverse_moments` and `_slice_slice_gaussian_kick!`, each with
exactly one method in the package. The production side reaches the SAME
arithmetic by a different entry, because this contract builds its solver with
`batch_mode = :wavefront`: `collide!` takes the wavefront branch, whose moments
come from `_cpu_gaussian_batch_moments` -- which calls the same
`_slice_moment_local_sums!` and `_slice_moments_finalize` that
`_slice_transverse_moments` calls -- and whose kick is
`_cpu_gaussian_kick_chunk!` over the same per-slice accumulation. So the two
sides still share their arithmetic, and the reference still differs only in
loop structure: a defect inside the kick cancels exactly on both sides and this
tolerance cannot see it. (This paragraph named `_gaussian_collide_pair!`, which
is not in the tree, and the sequential route's entries, until the 2026-09-06
neighbour audit.)

The docstring previously called this "the analytic weak-strong reference (this
is the sharp limit statement)", which reads as a claim about the kick
(2026-08-05_b audit, U4-11).

The PIC half IS a genuine cross-implementation comparison -- a grid solver
against the soft-Gaussian construction -- and its 8% tolerance is where this
contract's independent evidence about the kick actually lives. The spectral
solvers' high-energy limit remains covered by
`validation/high_energy_weakstrong_limit.jl`, which this contract mirrors.

Both halves judge the electron. At infinite energy the electron is a frozen
source whatever the solver, so the PIC electron's `max |change|` is held at
`gaussian_atol` beside the soft-Gaussian one (metric
`pic_electron_max_abs_change`; measured 5.4e-20 at the defaults, the slice
drift's roundoff) -- until the 2026-10-22 fix batch the PIC half asserted the
proton's luminosity and size and nothing about the electron (2026-10-18 audit,
F-114; the validation script gained the same assertion as F-239 in fix batch
2). A failure names every arm that broke, by its measured value and its
tolerance.
"""
Base.@kwdef struct HighEnergyWeakStrongLimitContract <: AbstractPhysicsContract
    n_particles::Int = 20000
    nslices::Int = 5
    pic_grid::Int = 96
    electron_gev::Float64 = 1.0e100
    gaussian_atol::Float64 = 2.0e-14
    gaussian_luminosity_rtol::Float64 = 2.0e-12
    pic_luminosity_rtol::Float64 = 0.08
    pic_size_rtol::Float64 = 0.08
end

description(::Type{HighEnergyWeakStrongLimitContract}) =
    "Checks that the strong-strong collision reduces to the frozen-source weak-strong kick at infinite source energy."

function _wsl_clone_cpu_beam(beam)
    rep = Phase6DRep((copy(Array(a)) for a in coordinate_arrays(beam.rep))...)
    return _beam_with_rep(beam, rep, CPUThreadsBackend)
end

_wsl_mean(values) = sum(values) / length(values)

function _wsl_centered_rms(rep)
    return [begin
        center = _wsl_mean(a)
        sqrt(_wsl_mean(abs2.(a .- center)))
    end for a in coordinate_arrays(rep)]
end

_wsl_max_abs(rep_a, rep_b) =
    maximum(maximum(abs.(Array(a) .- Array(b)))
            for (a, b) in zip(coordinate_arrays(rep_a), coordinate_arrays(rep_b)))

function _wsl_weakstrong_reference!(source, probe, solver)
    slices_source = longitudinal_slices(source.rep, solver.slicing1)
    slices_probe = longitudinal_slices(probe.rep, solver.slicing2)
    kbb = _strong_strong_kbb2(solver, source, probe)
    _, klum_probe = _strong_strong_luminosity_scales(solver, source, probe, slices_source, slices_probe)
    luminosity = zero(eltype(probe.rep.x))
    for (_, i, j) in _slice_collision_order(slices_source, slices_probe)
        moments = _slice_transverse_moments(
            source.rep, slices_source.indices[i],
            solver.ignore_centroid1, solver.min_sigma,
            Val(solver.include_sigma_xy))
        luminosity += _slice_slice_gaussian_kick!(
            probe.rep, slices_probe.indices[j],
            moments, slices_source.center[i],
            slices_source.weight[i] * kbb,
            slices_source.weight[i] * klum_probe,
            solver.min_sigma, solver.virtual_drift,
            Val(solver.longitudinal_kick), true)
    end
    return luminosity
end

function validate(contract::HighEnergyWeakStrongLimitContract; kwargs...)
    _reject_unknown_validate_kwargs(contract, kwargs)
    metrics = Dict{Symbol,Any}()
    # The global RNG is contract input, not contract property: save and
    # restore it, as every other RNG-touching contract in this file does
    # (2026-08-05 audit, U3-1: this validate left its fixed seed behind
    # for whatever ran next).
    old_seed = global_rng_seed()
    old_method = global_rng_method()
    try
        set_global_rng!(seed=0x123456789abcdef, method=:philox)
        # The EIC rms sizes spelled as emittances (API migration stage 3): sqrt(beta * emit)
        # gives each size back bit for bit in Float64, so these are the beams sigma built.
        electron = Beam(contract.n_particles, CPUThreadsBackend, Float64;
            beta=(0.55, 0.056, 0.7e-2 / 5.5e-4), alpha=(0.0, 0.0, 0.0),
            emit=(106e-6, 9.5e-6, 0.7e-2) .^ 2 ./ (0.55, 0.056, 0.7e-2 / 5.5e-4), cutoff=5.0, rng_id=11,
            charge=-1.0, mc2=EMASS_EV, E0=contract.electron_gev * 1.0e9, npart=1.7203e11)
        proton = Beam(contract.n_particles, CPUThreadsBackend, Float64;
            beta=(0.8, 0.072, 6e-2 / 6.6e-4), alpha=(0.0, 0.0, 0.0),
            emit=(95e-6, 8.5e-6, 6e-2) .^ 2 ./ (0.8, 0.072, 6e-2 / 6.6e-4), cutoff=5.0, rng_id=12,
            charge=1.0, mc2=PMASS_EV, E0=275e9, npart=0.6881e11)
        slicing = LongitudinalSlicing(
            method=:normal_quantile, nslices=contract.nslices, center_position=:centroid)
        gaussian = GaussianPoissonSolver(
            slicing=slicing, virtual_drift=:hirata, include_sigma_xy=false,
            gaussian_when_luminosity=1, batch_mode=:wavefront)
        pic = PICPoissonSolver(
            slicing=slicing, grid=(contract.pic_grid, contract.pic_grid),
            deposit_method=:CIC, green_type=:integrated, green_cache=true,
            longitudinal_kick=true, batch_mode=:wavefront)

        reference_electron = _wsl_clone_cpu_beam(electron)
        reference_proton = _wsl_clone_cpu_beam(proton)
        reference_luminosity = _wsl_weakstrong_reference!(
            reference_electron, reference_proton, gaussian)

        gaussian_electron = _wsl_clone_cpu_beam(electron)
        gaussian_proton = _wsl_clone_cpu_beam(proton)
        gaussian_luminosity = collide!(gaussian, gaussian_electron, gaussian_proton,
                                       CPUThreadsBackend)
        pic_electron = _wsl_clone_cpu_beam(electron)
        pic_proton = _wsl_clone_cpu_beam(proton)
        pic_luminosity = collide!(pic, pic_electron, pic_proton, CPUThreadsBackend)

        gaussian_proton_error = _wsl_max_abs(gaussian_proton.rep, reference_proton.rep)
        gaussian_electron_change = _wsl_max_abs(gaussian_electron.rep, electron.rep)
        # The infinite-energy electron must come out of the PIC collision as it
        # went in, too: the limit is "the electron is a frozen source" for
        # every solver, and until the 2026-10-22 fix batch this half asserted
        # the proton's luminosity and size and nothing about the electron
        # (2026-10-18 audit, F-114; the mirror script's F-239). The same
        # absolute tolerance as the soft-Gaussian electron, because the
        # electron's immunity is the energy's, not the solver's (measured
        # 5.4e-20 at the defaults, the slice drift's roundoff).
        pic_electron_change = _wsl_max_abs(pic_electron.rep, electron.rep)
        gaussian_lum_rel = abs(gaussian_luminosity - reference_luminosity) /
            max(abs(reference_luminosity), eps(Float64))
        reference_rms = _wsl_centered_rms(reference_proton.rep)
        pic_size_rel = maximum(abs.(_wsl_centered_rms(pic_proton.rep) .- reference_rms) ./
                               max.(reference_rms, eps(Float64)))
        pic_lum_rel = abs(pic_luminosity - reference_luminosity) /
            max(abs(reference_luminosity), eps(Float64))

        metrics[:gaussian_proton_max_abs_error] = gaussian_proton_error
        metrics[:gaussian_electron_max_abs_change] = gaussian_electron_change
        metrics[:gaussian_luminosity_relative_error] = gaussian_lum_rel
        metrics[:pic_luminosity_relative_error] = pic_lum_rel
        metrics[:pic_proton_size_relative_error] = pic_size_rel
        metrics[:pic_electron_max_abs_change] = pic_electron_change
        metrics[:n_particles] = contract.n_particles

        # Each arm is judged by name, so a failure says WHICH claim broke; the
        # message used to read "soft-Gaussian exactness or PIC model
        # tolerance" and named no arm (F-114).
        failures = String[]
        gaussian_proton_error <= contract.gaussian_atol || push!(failures,
            "soft-Gaussian proton deviates from the frozen-source reference by " *
            "$(gaussian_proton_error) > $(contract.gaussian_atol)")
        gaussian_electron_change <= contract.gaussian_atol || push!(failures,
            "soft-Gaussian electron moved by $(gaussian_electron_change) > $(contract.gaussian_atol)")
        gaussian_lum_rel <= contract.gaussian_luminosity_rtol || push!(failures,
            "soft-Gaussian luminosity off by $(gaussian_lum_rel) relative > " *
            "$(contract.gaussian_luminosity_rtol)")
        pic_lum_rel <= contract.pic_luminosity_rtol || push!(failures,
            "PIC luminosity off by $(pic_lum_rel) relative > $(contract.pic_luminosity_rtol)")
        pic_size_rel <= contract.pic_size_rtol || push!(failures,
            "PIC proton size off by $(pic_size_rel) relative > $(contract.pic_size_rtol)")
        pic_electron_change <= contract.gaussian_atol || push!(failures,
            "PIC electron moved by $(pic_electron_change) > $(contract.gaussian_atol) " *
            "(the infinite-energy electron is a frozen source for every solver)")
        passed = isempty(failures)
        message = passed ?
            "Strong-strong collisions reduce to the frozen-source weak-strong kick at infinite source energy (soft-Gaussian exact and both electrons unmoved; PIC within model tolerance)." :
            "The high-energy weak-strong limit failed: " * join(failures, "; ")
        return ContractResult(passed, message;
                              residual=max(gaussian_proton_error, pic_lum_rel),
                              metrics=metrics)
    finally
        set_global_rng!(seed=old_seed, method=old_method)
    end
end

"""
    CoherentModePhysicsContract(; solver=:pic, turns=1024, n_macro=20000,
                                grid=(64, 64), xi_target=0.005,
                                offset_sigma=0.1, tune=(0.31, 0.32),
                                lambda_band=(1.12, 1.30),
                                sigma_mode_atol=2.0e-4)

Coherent beam-beam mode physics for one solver: two identical round e+ e-
beams collide at one IP (single slice, rigid linear lattice); beam 1 is
launched with a small dipole offset; the sigma/pi mode tunes come from
Hann-windowed FFTs of the sum/difference centroid signals. The contract states
the *physics*, per plane:

- the sigma mode sits at the bare tune (unshifted for identical beams);
- the Yokoya factor `Lambda = (Q_pi - Q_sigma)/xi` falls inside the
  self-consistent Vlasov band (1.2-1.3 at converged settings, round beams at
  the low end; the default band is widened for the contract's reduced turn
  count).

`solver` selects what is judged against that physics: `:pic`
(`PICPoissonSolver`), `:gaussian_pic` (`GaussianPICPoissonSolver`), or
`:gaussian` (`GaussianPoissonSolver`). The PIC-based solvers pass. The
soft-Gaussian solver **fails, and is expected to fail**: a moment closure
cannot carry the pi mode beyond the rigid-bunch value (it measures
Lambda ~ 1.10, below the Vlasov band) — the pi-mode excess is carried by
distribution-shape feedback the closure does not represent. The regression
suite asserts this failure as the documented model limitation; it is a
statement about the model, not a defect in the solver implementation.

Mirrors `validation/coherent_beam_beam_modes.jl` (full-resolution first run:
PIC Lambda = 1.199/1.206 x/y, GaussianPIC 1.200/1.207, soft-Gaussian
1.096/1.101, against the round-beam Vlasov value ~1.2 of Yokoya & Koiso and a
BeamBeam3D cross-code run at 1.197/1.210). The symmetric configuration is
essential: the Vlasov band applies to equal beams, tunes, and xi.
"""
Base.@kwdef struct CoherentModePhysicsContract <: AbstractPhysicsContract
    solver::Symbol = :pic
    turns::Int = 1024
    n_macro::Int = 20000
    grid::Tuple{Int,Int} = (64, 64)
    xi_target::Float64 = 0.005
    offset_sigma::Float64 = 0.1
    tune::Tuple{Float64,Float64} = (0.31, 0.32)
    lambda_band::Tuple{Float64,Float64} = (1.12, 1.30)
    sigma_mode_atol::Float64 = 2.0e-4
end

description(::Type{CoherentModePhysicsContract}) =
    "Checks that a strong-strong solver reproduces the Vlasov-band coherent-mode Yokoya factor (moment closures fail by design)."

function _coherent_fractional_tune(signal)
    n = length(signal)
    center = _wsl_mean(signal)
    w = [0.5 - 0.5 * cospi(2 * (i - 1) / n) for i in 1:n]
    a = abs.(FFTW.rfft((signal .- center) .* w))
    interior = 2:(length(a) - 1)
    k = interior[argmax(view(a, interior))]
    y1, y2, y3 = a[k - 1], a[k], a[k + 1]
    denom = y1 - 2y2 + y3
    delta = denom == 0 ? 0.0 : 0.5 * (y1 - y3) / denom
    return (k - 1 + delta) / n
end

function _coherent_mode_lambdas(contract::CoherentModePhysicsContract, kind::Symbol)
    set_global_rng!(seed=20260727, method=:philox)
    policy = CPUThreadsExecutionPolicy()
    beta = (0.55, 0.55, 0.7e-2 / 5.5e-4)
    sigma = (106.0e-6, 106.0e-6, 0.7e-2)
    energy = 10.0e9
    gamma_rel = energy / EMASS_EV
    r0 = RE * ME0 / EMASS_EV
    npart = contract.xi_target * 4pi * gamma_rel * sigma[1]^2 / (r0 * beta[1])
    xi = (npart * r0 * beta[1] / (4pi * gamma_rel * sigma[1]^2),
          npart * r0 * beta[2] / (4pi * gamma_rel * sigma[2]^2))

    offset1 = (contract.offset_sigma * sigma[1], 0.0,
               contract.offset_sigma * sigma[2], 0.0, 0.0, 0.0)
    # The EIC rms sizes spelled as emittances (API migration stage 3): sqrt(beta * emit)
    # gives each size back bit for bit in Float64, so these are the beams sigma built.
    beam1 = Beam(contract.n_macro, policy, Float64;
        beta=beta, alpha=(0.0, 0.0, 0.0), emit=sigma .^ 2 ./ beta, cutoff=5.0, rng_id=1,
        charge=-1.0, mc2=EMASS_EV, E0=energy, npart=npart,
        initial_offset=offset1)
    beam2 = Beam(contract.n_macro, policy, Float64;
        beta=beta, alpha=(0.0, 0.0, 0.0), emit=sigma .^ 2 ./ beta, cutoff=5.0, rng_id=2,
        charge=+1.0, mc2=EMASS_EV, E0=energy, npart=npart)

    slicing = LongitudinalSlicing(; method=:normal_quantile, nslices=1,
                                  center_position=:centroid)
    solver = if kind === :gaussian
        GaussianPoissonSolver(; slicing=slicing, longitudinal_kick=false)
    elseif kind === :pic
        PICPoissonSolver(; slicing=slicing, grid=contract.grid,
            deposit_method=:CIC, green_type=:integrated,
            green_cache=true, longitudinal_kick=false)
    elseif kind === :gaussian_pic
        GaussianPICPoissonSolver(; slicing=slicing, grid=contract.grid,
            longitudinal_kick=false)
    else
        throw(ArgumentError(
            "CoherentModePhysicsContract solver must be :pic, :gaussian_pic, " *
            "or :gaussian; got $(kind)"))
    end
    ip = StrongStrongCollision(:ip; poisson_solver=solver)
    one_turn = Linear6DSpec{Float64}(;
        beta1=beta, beta2=beta, alpha1=(0.0, 0.0, 0.0), alpha2=(0.0, 0.0, 0.0),
        dmu=2pi .* (contract.tune[1], contract.tune[2], -0.01))
    task = StrongStrongTask((ip, one_turn), (ip, one_turn); policy=policy)

    n = contract.turns
    x1 = Vector{Float64}(undef, n); x2 = Vector{Float64}(undef, n)
    y1 = Vector{Float64}(undef, n); y2 = Vector{Float64}(undef, n)
    for t in 1:n
        execute!(task, beam1, beam2; turns=1)
        x1[t] = _wsl_mean(beam1.rep.x); x2[t] = _wsl_mean(beam2.rep.x)
        y1[t] = _wsl_mean(beam1.rep.y); y2[t] = _wsl_mean(beam2.rep.y)
    end
    out = Dict{Symbol,Any}()
    for (plane, c1, c2, q0, xip) in ((:x, x1, x2, contract.tune[1], xi[1]),
                                     (:y, y1, y2, contract.tune[2], xi[2]))
        q_sigma = _coherent_fractional_tune(c1 .+ c2)
        q_pi = _coherent_fractional_tune(c1 .- c2)
        out[Symbol(plane, :_sigma_drift)] = q_sigma - q0
        out[Symbol(plane, :_lambda)] = (q_pi - q_sigma) / xip
    end
    return out
end

function validate(contract::CoherentModePhysicsContract; kwargs...)
    _reject_unknown_validate_kwargs(contract, kwargs)
    metrics = Dict{Symbol,Any}()
    # Save/restore the global RNG around _coherent_mode_lambdas, which
    # seeds it (2026-08-05 audit, U3-1).
    old_seed = global_rng_seed()
    old_method = global_rng_method()
    try
        result = _coherent_mode_lambdas(contract, contract.solver)
        metrics[:solver] = contract.solver
        passed = true
        worst_drift = 0.0
        for plane in (:x, :y)
            lambda = result[Symbol(plane, :_lambda)]
            drift = result[Symbol(plane, :_sigma_drift)]
            metrics[Symbol(:lambda_, plane)] = lambda
            metrics[Symbol(:sigma_drift_, plane)] = drift
            worst_drift = max(worst_drift, abs(drift))
            passed &= contract.lambda_band[1] <= lambda <= contract.lambda_band[2]
        end
        passed &= worst_drift <= contract.sigma_mode_atol
        message = passed ?
            "The $(contract.solver) solver reproduces the Vlasov-band coherent-mode Yokoya factor with the sigma mode unshifted." :
            "The $(contract.solver) solver does not reproduce the Vlasov-band Yokoya factor (expected for moment-closure solvers: the pi-mode excess over the rigid value requires distribution-shape feedback)."
        return ContractResult(passed, message; residual=worst_drift, metrics=metrics)
    finally
        set_global_rng!(seed=old_seed, method=old_method)
    end
end

"""
    PTCConsistencyContract(; path=nothing, atol=Dict(), default_atol=1e-11)

Compare `LatticeMagnet` tracking against a committed PTC reference table.

PTC is Forest's code, distributed inside MAD-X, and it uses convention #3
natively under `TIME=FALSE` -- the same longitudinal pair Octopus tracks -- so a
comparison needs no coordinate conversion and cannot hide a convention error
inside one. The reference is generated once by
`validation/generate_ptc_reference.jl` and committed, so this contract runs
without MAD-X installed.

The table stores Octopus coordinates: PTC's `T` column is negated on write,
because its longitudinal variable is conjugate to `delta` with the opposite
orientation (theory note Sections 2.1, 5.3, 6.4).

`atol` overrides the tolerance per case name; `_PTC_DEFAULT_ATOL` is the
hook for future per-case defaults and is currently EMPTY, so every case runs
at `default_atol = 1e-11` unless overridden (this docstring once pointed at
"per-case defaults below" that never existed; 2026-08-05 audit, U3-9).
Agreement is not uniform across elements and the differences are physical,
not numerical -- see `docs/theory/lattice_hamiltonian_and_conventions.md`.

The table is read whole or refused: a data row that is not 14 tab-separated
fields (case, particle index, six coordinates in, six out) FAILS naming its
line, every declared case must carry the generator's particles `1:P` exactly
(the generator tracks one `PARTICLES` list through every case, so the table's
own uniformity is the expectation and a case with a missing or doubled row
fails by name), and a row naming a case the contract does not declare is
counted in `metrics[:rows_unmatched]`. Until the 2026-10-22 fix batch a
malformed row was skipped and a case kept its coverage after one surviving
row, so a table that lost rows narrowed the comparison under a passing verdict
(2026-10-18 audit, F-115).
"""
Base.@kwdef struct PTCConsistencyContract <: AbstractImplementationContract
    path::Union{Nothing,String} = nothing
    default_atol::Float64 = 1e-11
    atol::Dict{String,Float64} = Dict{String,Float64}()
end

"Specs matching the cases in the committed PTC reference table."
function _ptc_reference_specs()
    return Dict{String,Any}(
        "drift" => DriftSpec(L=0.7),
        # Both polarities: a solenoid sign error is invisible in anything even
        # in ks, so one working point proves nothing. See docs/theory/solenoid.md.
        "solenoid_pos" => SolenoidSpec(L=1.3, ks=0.35),
        "solenoid_neg" => SolenoidSpec(L=1.3, ks=-0.35),
        "solenoid_strong" => SolenoidSpec(L=2.0, ks=1.7),
        # Strang splitting against PTC's KICK_SOL/KICKMUL interleave. Two step
        # counts, so the comparison tests convergence rather than one lucky
        # working point.
        "solenoid_k1_n8" => SolenoidSpec(L=1.3, ks=0.35, k1=0.6, nst=8),
        "solenoid_k1_n32" => SolenoidSpec(L=1.3, ks=0.35, k1=0.6, nst=32),
        "quadrupole_m2_n1" => QuadrupoleSpec(L=0.4, kn=(0.0, 1.7), nst=1, integrator_order=2),
        "quadrupole_m2_n8" => QuadrupoleSpec(L=0.4, kn=(0.0, 1.7), nst=8, integrator_order=2),
        "quadrupole_m4_n3" => QuadrupoleSpec(L=0.4, kn=(0.0, 1.7), nst=3, integrator_order=4),
        "quadrupole_skew" => QuadrupoleSpec(L=0.4, ks=(0.0, 0.9), nst=4, integrator_order=2),
        "sextupole_m2_n4" => SextupoleSpec(L=0.25, kn=(0.0, 0.0, 14.0), nst=4, integrator_order=2),
        "sextupole_m4_n2" => SextupoleSpec(L=0.25, kn=(0.0, 0.0, 14.0), nst=2, integrator_order=4),
        "octupole_m2_n4" => OctupoleSpec(L=0.15, kn=(0.0, 0.0, 0.0, 220.0), nst=4, integrator_order=2),
        "multipole_m2_n4" => MultipoleSpec(L=0.3, kn=(0.0, 1.2, 8.0), nst=4,
                                           integrator_order=2),
        "multipole_m4_n2" => MultipoleSpec(L=0.3, kn=(0.0, 1.2, 8.0, 90.0), nst=2,
                                           integrator_order=4),
        # Two settings are required for a bend to match PTC, and both are
        # physics rather than tuning. MODEL=1 splits a bend into curved drift
        # plus dipole kick, so bend_model must match. And PTC applies the
        # hard-edge dipole fringe at both faces of an exact bend regardless of
        # the pole-face angle -- it is Maxwell-required, and omitting it leaves
        # a bend exact on axis but wrong at transverse amplitude.
        "sbend_m2_n1" => SBendSpec(L=1.1, h=0.18, b0=0.18, nst=1,
                                   bend_model=:drift_kick, bend_fringe=true),
        "sbend_m2_n4" => SBendSpec(L=1.1, h=0.18, b0=0.18, nst=4,
                                   bend_model=:drift_kick, bend_fringe=true),
        "sbend_m4_n2" => SBendSpec(L=1.1, h=0.18, b0=0.18, nst=2, integrator_order=4,
                                   bend_model=:drift_kick, bend_fringe=true),
        "cfbend_m2_n4" => SBendSpec(L=1.1, h=0.18, b0=0.18, kn=(0.0, 0.6), nst=4,
                                    bend_model=:drift_kick, bend_fringe=true),
        "cfbend_m4_n2" => SBendSpec(L=1.1, h=0.18, b0=0.18, kn=(0.0, 0.6, 5.0), nst=2,
                                    integrator_order=4,
                                    bend_model=:drift_kick, bend_fringe=true),
        # The curved-potential channels the polygon benchmark isolated
        # (2026-08-16). A PURE curved quadrupole (b0 = 0, h != 0) has no
        # MAD-X 5.03.06 spelling -- SBEND's k0 is measured ignored by its PTC
        # translation -- so the quadrupole-dominated bend at the polygon's
        # working point stands in for it; cfbend_skew is the odd,
        # Psi_1-seeded branch of the Section 4.4 recursion, previously
        # uncompared; cfbend_k3 needs curved_order >= 4 to exist at all.
        "cfbend_quad_heavy" => SBendSpec(L=0.7, h=0.21, b0=0.21, kn=(0.0, 1.7), nst=4,
                                         bend_model=:drift_kick, bend_fringe=true),
        "cfbend_skew" => SBendSpec(L=1.1, h=0.18, b0=0.18, ks=(0.0, 0.9), nst=4,
                                   bend_model=:drift_kick, bend_fringe=true),
        "cfbend_k3" => SBendSpec(L=1.1, h=0.18, b0=0.18, kn=(0.0, 0.6, 5.0, 40.0), nst=2,
                                 integrator_order=4,
                                 bend_model=:drift_kick, bend_fringe=true),
        # Orders above K3, reaching MAD-X through EFCOMP field errors (dkn/dks
        # are INTEGRATED, so these kn entries are dkn/L). cfbend_k5 compares
        # the truncated curved potentials across implementations at orders
        # where truncation is structural: K4 needs curved_order >= 5, K5
        # needs >= 6, both inside the default 8.
        "cfbend_k5" => SBendSpec(L=1.1, h=0.18, b0=0.18,
                                 kn=(0.0, 0.6, 0.0, 0.0, 400.0, 5000.0), nst=4,
                                 bend_model=:drift_kick, bend_fringe=true),
        "multipole_k5" => MultipoleSpec(L=0.3, kn=(0.0, 1.2, 0.0, 0.0, 400.0, 5000.0),
                                        ks=(0.0, 0.0, 0.0, 0.0, 0.0, -300.0), nst=4,
                                        integrator_order=2),
        "thin_multipole_k5" => [ThinMultipoleSpec(knl=(0.0, 0.05, 1.2, 30.0, 400.0, 5000.0),
                                                  ksl=(0.0, 0.0, 0.0, 0.0, 0.0, -300.0)),
                                DriftSpec(L=0.2)],
        # Hard-edge multipole fringe. `highest_fringe=2` is PTC's own
        # HIGHEST_FRINGE default, not a tuning knob: without it the comparison
        # would include sextupole and higher fringe terms that PTC truncates.
        "quadrupole_fringe" => QuadrupoleSpec(L=0.4, k1=1.7, nst=4,
                                              fringe=:multipole, highest_fringe=2),
        "multipole_fringe" => MultipoleSpec(L=0.3, k1=1.2, k2=8.0, nst=4,
                                            fringe=:multipole, highest_fringe=2),
        # A pure dipole has one multipole order, so PTC skips the multipole
        # fringe entirely (NMUL<=1); with bend_model=:drift_kick the dipole sits
        # in kn[1], which is exactly the case that used to be double-counted.
        "sbend_fringe" => SBendSpec(L=1.1, angle=0.198, nst=4,
                                    bend_model=:drift_kick, bend_fringe=true,
                                    fringe=:multipole, highest_fringe=2),
        "cfbend_fringe" => SBendSpec(L=1.1, angle=0.198, k1=0.6, nst=4,
                                     bend_model=:drift_kick, bend_fringe=true,
                                     fringe=:multipole, highest_fringe=2),
        # Pole-face angles. Fringes off, which selects PTC's MAD8_WEDGE branch,
        # so wedge_coeff keeps its (1,2) default.
        "sbend_edge" => SBendSpec(L=1.1, angle=0.198, e1=0.1, e2=0.1, nst=4,
                                  bend_model=:drift_kick, bend_fringe=true),
        "cfbend_edge" => SBendSpec(L=1.1, angle=0.198, k1=0.6, e1=0.1, e2=0.1, nst=4,
                                   bend_model=:drift_kick, bend_fringe=true),
        "sbend_fint" => SBendSpec(L=1.1, angle=0.198, e1=0.1, e2=0.1,
                                  fint1=0.5, fint2=0.5, hgap1=0.03, hgap2=0.03, nst=4,
                                  bend_model=:drift_kick, bend_fringe=true),
        # Misalignments, one degree of freedom each. MAD-X references a
        # misalignment to the ENTRANCE frame (MAD_MISALIGN_FIBRE), not the
        # centre, so these pin misalign_convention = :madx along with the
        # keyword mapping. One rotation at a time cannot distinguish the two
        # composition orders, which agree there; the cases that separate them
        # are quad_mis_all and cfbend_mis_all below.
        "quad_mis_dx" => QuadrupoleSpec(L=0.4, k1=1.7, nst=4,
                                        misalign_convention=:madx, x_offset=1.0e-3),
        "quad_mis_dy" => QuadrupoleSpec(L=0.4, k1=1.7, nst=4,
                                        misalign_convention=:madx, y_offset=-8.0e-4),
        "quad_mis_ds" => QuadrupoleSpec(L=0.4, k1=1.7, nst=4,
                                        misalign_convention=:madx, z_offset=2.0e-3),
        "quad_mis_dtheta" => QuadrupoleSpec(L=0.4, k1=1.7, nst=4,
                                            misalign_convention=:madx, x_pitch=3.0e-3),
        "quad_mis_dphi" => QuadrupoleSpec(L=0.4, k1=1.7, nst=4,
                                          misalign_convention=:madx, y_pitch=3.0e-3),
        "quad_mis_dpsi" => QuadrupoleSpec(L=0.4, k1=1.7, nst=4,
                                          misalign_convention=:madx, tilt=0.03),
        "sext_mis_dx" => SextupoleSpec(L=0.25, k2=14.0, nst=4,
                                       misalign_convention=:madx, x_offset=1.0e-3),
        # All six together, which is the only thing that distinguishes MAD-X's
        # intrinsic R_z R_x R_y composition from Bmad's fixed-axis R_y R_x R_z.
        "quad_mis_all" => QuadrupoleSpec(L=0.4, k1=1.7, nst=4, misalign_convention=:madx,
                                         x_offset=1.0e-3, y_offset=-8.0e-4, z_offset=2.0e-3,
                                         x_pitch=1.0e-3, y_pitch=-7.0e-4, tilt=0.02),
        # Misaligned bends. The survey follows h, so the exit transform is built
        # from a design frame that has turned by hL since the entrance.
        "cfbend_mis_dx" => SBendSpec(L=1.1, angle=0.198, k1=0.6, nst=4,
                                     bend_model=:drift_kick, bend_fringe=true,
                                     misalign_convention=:madx, x_offset=1.0e-3),
        "cfbend_mis_all" => SBendSpec(L=1.1, angle=0.198, k1=0.6, nst=4,
                                      bend_model=:drift_kick, bend_fringe=true,
                                      misalign_convention=:madx,
                                      x_offset=1.0e-3, y_offset=-8.0e-4, z_offset=2.0e-3,
                                      x_pitch=1.0e-3, y_pitch=-7.0e-4, tilt=0.02),
        # ref_tilt: the design-orbit roll, which MAD-X spells as the bend's own
        # `tilt` keyword. Note what these specs do NOT say -- `tilt=0.3` would
        # be a body roll and a different magnet. Getting that mapping backwards
        # is the whole reason these cases exist.
        "sbend_reftilt" => SBendSpec(L=1.1, angle=0.198, nst=4,
                                     bend_model=:drift_kick, bend_fringe=true,
                                     ref_tilt=0.3),
        # A vertical bend: inexpressible before ref_tilt existed, and the case
        # a sign error cannot survive, since the dispersion moves plane.
        "sbend_reftilt_vertical" => SBendSpec(L=1.1, angle=0.198, nst=4,
                                              bend_model=:drift_kick, bend_fringe=true,
                                              ref_tilt=pi / 2),
        "cfbend_reftilt" => SBendSpec(L=1.1, angle=0.198, k1=0.6, nst=4,
                                      bend_model=:drift_kick, bend_fringe=true,
                                      ref_tilt=0.3),
        # The ordering cases. `ref_tilt` composes OUTSIDE the misalignment, so
        # the body error is taken relative to the already-rolled design orbit;
        # MAD_MISALIGN_FIBRE displaces a fibre whose frames already carry the
        # tilt. Both parameters must be nonzero for the composition order to be
        # observable at all, which is why there is no one-parameter version.
        "cfbend_reftilt_mis_dx" => SBendSpec(L=1.1, angle=0.198, k1=0.6, nst=4,
                                             bend_model=:drift_kick, bend_fringe=true,
                                             ref_tilt=0.3,
                                             misalign_convention=:madx, x_offset=1.0e-3),
        "cfbend_reftilt_mis_all" => SBendSpec(L=1.1, angle=0.198, k1=0.6, nst=4,
                                              bend_model=:drift_kick, bend_fringe=true,
                                              ref_tilt=0.3, misalign_convention=:madx,
                                              x_offset=1.0e-3, y_offset=-8.0e-4,
                                              z_offset=2.0e-3, x_pitch=1.0e-3,
                                              y_pitch=-7.0e-4, tilt=0.02),
        # A spread of roll angles. The map has no branch and no quadrant logic,
        # so these test MAD-X's freedom to normalise or special-case `tilt` more
        # than they test ours. `quarter` is the angle where cos = sin and a swap
        # of the two would hide; `neg_mis_all` repeats the ordering case at a
        # negative roll, where a sign slip in the R_z(-psi) conjugation would
        # survive every positive-angle case above.
        "sbend_reftilt_neg" => SBendSpec(L=1.1, angle=0.198, nst=4,
                                         bend_model=:drift_kick, bend_fringe=true,
                                         ref_tilt=-0.7),
        "cfbend_reftilt_quarter" => SBendSpec(L=1.1, angle=0.198, k1=0.6, nst=4,
                                              bend_model=:drift_kick, bend_fringe=true,
                                              ref_tilt=pi / 4),
        "sbend_reftilt_obtuse" => SBendSpec(L=1.1, angle=0.198, nst=4,
                                            bend_model=:drift_kick, bend_fringe=true,
                                            ref_tilt=2.4),
        "sbend_reftilt_pi" => SBendSpec(L=1.1, angle=0.198, nst=4,
                                        bend_model=:drift_kick, bend_fringe=true,
                                        ref_tilt=pi),
        "sbend_reftilt_small" => SBendSpec(L=1.1, angle=0.198, nst=4,
                                           bend_model=:drift_kick, bend_fringe=true,
                                           ref_tilt=1.0e-3),
        "cfbend_reftilt_neg_mis_all" => SBendSpec(L=1.1, angle=0.198, k1=0.6, nst=4,
                                                  bend_model=:drift_kick, bend_fringe=true,
                                                  ref_tilt=-0.7, misalign_convention=:madx,
                                                  x_offset=1.0e-3, y_offset=-8.0e-4,
                                                  z_offset=2.0e-3, x_pitch=1.0e-3,
                                                  y_pitch=-7.0e-4, tilt=0.02),
        # RBEND is the sector-bend map with angle/2 on each face.
        "rbend" => RBendSpec(L=1.1, angle=0.198, nst=4,
                             bend_model=:drift_kick, bend_fringe=true),
        "rbend_k1" => RBendSpec(L=1.1, angle=0.198, k1=0.6, nst=4,
                                bend_model=:drift_kick, bend_fringe=true),
        # A rolled RBEND reaches the sector map through the angle/2 face
        # conversion, so the roll has to survive that and compose with the
        # resulting pole faces. Tested rather than inherited from the SBEND.
        "rbend_reftilt" => RBendSpec(L=1.1, angle=0.198, nst=4,
                                     bend_model=:drift_kick, bend_fringe=true,
                                     ref_tilt=0.3),
        "rbend_reftilt_vertical" => RBendSpec(L=1.1, angle=0.198, nst=4,
                                              bend_model=:drift_kick, bend_fringe=true,
                                              ref_tilt=pi / 2),
        "rbend_k1_reftilt_mis_all" => RBendSpec(L=1.1, angle=0.198, k1=0.6, nst=4,
                                                bend_model=:drift_kick, bend_fringe=true,
                                                ref_tilt=0.3, misalign_convention=:madx,
                                                x_offset=1.0e-3, y_offset=-8.0e-4,
                                                z_offset=2.0e-3, x_pitch=1.0e-3,
                                                y_pitch=-7.0e-4, tilt=0.02),
        # Thin elements: MAD-X MULTIPOLE, integrated strengths.
        "thin_multipole" => [ThinMultipoleSpec(knl=(0.0, 0.05, 1.2)), DriftSpec(L=0.2)],
        "thin_multipole_skew" => [ThinMultipoleSpec(knl=(0.0, 0.05), ksl=(0.0, 0.0, 0.8)), DriftSpec(L=0.2)],
    )
end

const _PTC_DEFAULT_ATOL = Dict{String,Float64}()

function _ptc_reference_path(contract::PTCConsistencyContract)
    contract.path !== nothing && return contract.path
    # @__DIR__ rather than pkgdir, so the contract resolves whether Octopus was
    # loaded as a package or by include.
    dir = normpath(joinpath(@__DIR__, "..", "..", "validation", "reference"))
    isdir(dir) || return nothing
    files = filter(f -> startswith(f, "ptc_madx_") && endswith(f, ".tsv"), readdir(dir))
    isempty(files) && return nothing
    # Newest by NUMERIC version fields, not lexicographic: as strings,
    # "5.10" sorts before "5.09" and a newer table would be silently
    # shadowed (2026-08-05 audit, U21-7).
    natkey(f) = [something(tryparse(Int, m.match), 0) for m in eachmatch(r"\d+", f)]
    return joinpath(dir, last(sort(files; by=natkey)))
end

function validate(contract::PTCConsistencyContract; kwargs...)
    _reject_unknown_validate_kwargs(contract, kwargs)
    path = _ptc_reference_path(contract)
    if path === nothing || !isfile(path)
        return ContractResult(:skipped,
            "no committed PTC reference table found; regenerate with " *
            "validation/generate_ptc_reference.jl on a machine with MAD-X")
    end
    specs = _ptc_reference_specs()
    version = "unknown"
    worst = Dict{String,Float64}()
    particles = Dict{String,Vector{Int}}()   # case => the particle indices its rows carry
    malformed = String[]
    rows = 0
    rows_unmatched = 0
    for (lineno, line) in enumerate(eachline(path))
        if startswith(line, "#")
            m = match(r"MAD-X version:\s*(\S+)", line)
            m === nothing || (version = m.captures[1])
            continue
        end
        startswith(line, "case\t") && continue
        isempty(strip(line)) && continue
        f = split(line, '\t')
        # A data row that is not 14 tab-separated fields -- the case, a particle
        # index and twelve coordinates -- is a corrupt table, reported by its
        # line, never skipped: until the 2026-10-22 fix batch `length(f) == 14
        # || continue` dropped it silently and the case kept its coverage on the
        # rows that survived (2026-10-18 audit, F-115).
        particle = length(f) == 14 ? tryparse(Int, f[2]) : nothing
        numbers = length(f) == 14 ? [tryparse(Float64, s) for s in f[3:14]] : nothing
        if particle === nothing || numbers === nothing || any(isnothing, numbers)
            push!(malformed, "line $(lineno) ($(length(f)) fields): " * first(line, 60))
            continue
        end
        name = f[1]
        if !haskey(specs, name)
            # A row for a case this contract no longer declares: right to skip,
            # counted so it is visible (`:rows_unmatched`).
            rows_unmatched += 1
            continue
        end
        v = Vector{Float64}(numbers)
        push!(get!(Vector{Int}, particles, name), particle)
        # A case may name one spec or a short line: MAD-X cannot hold a
        # zero-length sequence, so a thin element is referenced as itself
        # followed by a drift.
        entry = specs[name]
        line_specs = entry isa AbstractVector ? entry : (entry,)
        out = collect(foldl((c, s) -> compile_runtime(s)(c...), line_specs;
                            init=(v[1], v[2], v[3], v[4], v[5], v[6])))
        worst[name] = max(get(worst, name, 0.0), maximum(abs, out .- v[7:12]))
        rows += 1
    end
    isempty(malformed) || return ContractResult(false,
        "PTC reference table $(path) has $(length(malformed)) malformed row(s) " *
        "(14 tab-separated fields expected: case, particle, six coordinates in, six out): " *
        join(malformed, "; ") * ". Regenerate it with validation/generate_ptc_reference.jl " *
        "on a machine with MAD-X.")
    rows == 0 && return ContractResult(false, "PTC reference table $(path) had no usable rows")
    # Every declared spec must have been compared. The row loop skips a name the
    # table does not carry (`haskey(specs, name) || continue`), which is right
    # for a stale row but silently narrows coverage when a spec is added and the
    # table is not regenerated -- and the contract would still report PASS on
    # the cases that remain. Coverage was 55 of 55 when this was added.
    untested = sort!(collect(setdiff(keys(specs), keys(worst))))
    isempty(untested) || return ContractResult(false,
        "PTC reference table $(path) has no rows for $(length(untested)) declared " *
        "case(s): " * join(untested, ", ") * ". Regenerate it with " *
        "validation/generate_ptc_reference.jl on a machine with MAD-X.")
    # Every case carries the SAME particles, 1:P, because the generator tracks
    # one `PARTICLES` list through every case and refuses a case that returned
    # fewer (validation/generate_ptc_reference.jl); the table's own uniformity
    # is the expectation, derived here, never a count copied from the
    # generator. A case whose particle set is not exactly 1:P lost a row or
    # gained one, which the coverage check above -- a case with NO rows --
    # cannot see (F-115; measured on the unfixed tree: one `drift` row dropped
    # was `:passed` with 304 rows).
    particles_per_case = maximum(length(v) for v in values(particles))
    incomplete = String[]
    for name in sort!(collect(keys(particles)))
        seen = sort(particles[name])
        seen == collect(1:particles_per_case) && continue
        twice = unique(x for x in seen if count(==(x), seen) > 1)
        push!(incomplete, "$(name) carries particles $(unique(seen)) of 1:$(particles_per_case)" *
                          (isempty(twice) ? "" : " with $(join(twice, ", ")) listed twice"))
    end
    isempty(incomplete) || return ContractResult(false,
        "PTC reference table $(path) is incomplete (every case carries the generator's " *
        "particles 1:$(particles_per_case) alike): " * join(incomplete, "; ") *
        ". Regenerate it with validation/generate_ptc_reference.jl on a machine with MAD-X.")

    failures = String[]
    for (name, d) in worst
        tol = get(contract.atol, name, get(_PTC_DEFAULT_ATOL, name, contract.default_atol))
        d <= tol || push!(failures, "$(name): $(d) > $(tol)")
    end
    metrics = Dict{Symbol,Any}(:madx_version => version, :rows => rows,
                               :cases => length(worst),
                               :particles_per_case => particles_per_case,
                               :rows_unmatched => rows_unmatched,
                               :max_deviation => maximum(values(worst)))
    for (name, d) in worst
        metrics[Symbol("dev_", name)] = d
    end
    isempty(failures) && return ContractResult(true,
        "matches PTC (MAD-X $(version)) across $(length(worst)) cases, " *
        "worst deviation $(round(maximum(values(worst)); sigdigits=3))";
        residual=maximum(values(worst)), metrics=metrics)
    return ContractResult(false,
        "PTC comparison (MAD-X $(version)) failed: " * join(failures, "; ");
        residual=maximum(values(worst)), metrics=metrics)
end


"""
    MADXSurveyConsistencyContract(; path=nothing, atol=1e-12)

Check both surveys — the arc walker (`s_positions`, placement lengths,
`total_length`) and the floor plan (`survey`: global `X, Y, Z`,
`θ, φ, ψ`) — against a committed MAD-X `SURVEY` reference, element for
element.

The fixtures (`_madx_survey_reference_lines`) exercise the structures the
survey walker must get right: a flat cell, nested sub-lines expanded twice,
a reflected half (`reverse` here, `-half` in MAD-X — two independent
expansions of the same structure), heavily curved bends (arc-length
semantics at large angle), an `RBendSpec` emitted as SBEND with explicit
half-angle faces, and RF cavities whose `L` buys drift space. Each fixture
has a hand-written MAD-X twin in `validation/generate_madx_survey_reference.jl`;
the pairing is by eye, and *this comparison* is what keeps the two honest —
any drift between them fails on count, length, or position.

A recorded cross-code caveat: MAD-X's `RBEND` (default `RBARC=true`) treats
the stated `L` as the **chord** and surveys the computed arc (measured:
`L=2, angle=0.5` surveys `2.020986251`), while Octopus's `RBendSpec` takes
`L` as the **arc** (it is sugar over `SBendSpec`). The `rbend_faces` fixture
sidesteps this by mirroring rbend content as SBEND + face angles, where the
two codes agree by construction; the `rbend_chord` fixture MEETS it — a true
MAD-X `rbend` against `RBendSpec(chord=..., angle=...)`, whose construction
fold `L = chord·(θ/2)/sin(θ/2)` must land on exactly the arc MAD-X surveys.

Like the PTC contract, the reference is committed
(`validation/reference/survey_madx_*.tsv`) so validation needs no MAD-X;
regeneration does.
"""
Base.@kwdef struct MADXSurveyConsistencyContract <: AbstractImplementationContract
    path::Union{Nothing,String} = nothing
    atol::Float64 = 1e-12
end

"Fixture lines matching the cases in the committed MAD-X survey table."
function _madx_survey_reference_lines()
    qf = QuadrupoleSpec(L=0.45, k1=0.31)
    qd = QuadrupoleSpec(L=0.45, k1=-0.29)
    d1 = DriftSpec(L=1.15)
    d2 = DriftSpec(L=0.35)
    sx = SextupoleSpec(L=0.18, k2=1.1)
    b1 = SBendSpec(L=2.2, angle=0.12)
    b7 = SBendSpec(L=2.2, angle=0.7)
    cav(L) = ThinRFCavitySpec(2.99792458e6; voltage=1.0e6, e0=2.5e9,
                              mc2=PMASS_EV, L=L)
    cell = BeamLine("cell", qf, d1, b1, d1, qd)
    half = BeamLine("half", cell, cell, b1)
    return Dict{String,Any}(
        "flat_fodo" => BeamLine("flat_fodo", qf, d2, sx, d1, b1, d1, qd, d2),
        "nested_reflected" => BeamLine("nested_reflected", half, reverse(half)),
        "curved_heavy" => BeamLine("curved_heavy", b7, d2, b7, d1, b7),
        "rbend_faces" => BeamLine("rbend_faces", d1,
                                  RBendSpec(L=2.0, angle=0.5), d1),
        # A TRUE MAD-X rbend against RBendSpec's chord keyword: MAD-X (RBARC
        # default) reads its written L as the chord and surveys the computed
        # arc; chord= reproduces that fold at construction, so the surveys
        # must agree exactly. This is the one fixture where the two codes'
        # rbend length semantics MEET rather than being sidestepped.
        "rbend_chord" => BeamLine("rbend_chord", d2,
                                  RBendSpec(chord=2.0, angle=0.5), d2),
        "with_cavity" => BeamLine("with_cavity", DriftSpec(L=3.0), cav(0.6),
                                  DriftSpec(L=5.0), cav(0.0), DriftSpec(L=1.4)),
        # Floor-plan fixtures (docs/theory/floor_plan_survey.md §4). The
        # vertical bend pins ref_tilt's sign AS MAD-X's tilt; the patch pair
        # pins the rotation senses — note the srot twin carries angle = -0.2
        # in the deck, the measured U16-5 roll inversion between `angle_s`
        # and MAD-X's psi sense.
        "vertical_bend" => BeamLine("vertical_bend", d2,
                                    SBendSpec(L=2.2, angle=0.5, ref_tilt=pi/2),
                                    d2),
        "patch_srot" => BeamLine("patch_srot", d1, PatchSpec(angle_s=0.2), d1),
        "patch_yrot" => BeamLine("patch_yrot", d1, PatchSpec(angle_y=0.1), d1),
    )
end

function _madx_survey_reference_path(contract::MADXSurveyConsistencyContract)
    contract.path !== nothing && return contract.path
    dir = normpath(joinpath(@__DIR__, "..", "..", "validation", "reference"))
    isdir(dir) || return nothing
    files = filter(f -> startswith(f, "survey_madx_") && endswith(f, ".tsv"),
                   readdir(dir))
    isempty(files) && return nothing
    # Numeric version sort, not lexicographic (U21-7, as the PTC contract).
    natkey(f) = [something(tryparse(Int, m.match), 0) for m in eachmatch(r"\d+", f)]
    return joinpath(dir, last(sort(files; by=natkey)))
end

function validate(contract::MADXSurveyConsistencyContract; kwargs...)
    _reject_unknown_validate_kwargs(contract, kwargs)
    path = _madx_survey_reference_path(contract)
    if path === nothing || !isfile(path)
        return ContractResult(:skipped,
            "no committed MAD-X survey table found; regenerate with " *
            "validation/generate_madx_survey_reference.jl on a machine with MAD-X")
    end
    lines = _madx_survey_reference_lines()
    version = "unknown"
    # case => [(L, s_end, X, Y, Z, THETA, PHI, PSI)]. A six-column table from
    # before the floor-plan extension parses as zero usable rows, so the
    # coverage check below reports every case as missing and names the
    # regeneration script -- stale-reference failure, not a silent skip.
    table = Dict{String,Vector{NTuple{8,Float64}}}()
    for row in eachline(path)
        if startswith(row, "#")
            m = match(r"MAD-X version:\s*(\S+)", row)
            m === nothing || (version = m.captures[1])
            continue
        end
        (startswith(row, "case") || isempty(strip(row))) && continue
        f = split(row, '\t')
        length(f) == 12 || continue
        push!(get!(Vector{NTuple{8,Float64}}, table, String(f[1])),
              ntuple(i -> parse(Float64, f[4 + i]), 8))
    end
    untested = sort!(collect(setdiff(keys(lines), keys(table))))
    isempty(untested) || return ContractResult(false,
        "MAD-X survey table $(path) has no rows for: " * join(untested, ", ") *
        ". Regenerate it with validation/generate_madx_survey_reference.jl.")

    failures = String[]
    worst = 0.0
    for (name, line) in lines
        rows = table[name]
        entries = line_entries(line)
        s = s_positions(line)
        frames = survey(line)
        if length(entries) != length(rows) || length(frames) != length(rows)
            push!(failures, "$(name): $(length(entries)) entries / " *
                            "$(length(frames)) survey frames vs " *
                            "$(length(rows)) MAD-X rows")
            continue
        end
        for (i, row) in enumerate(rows)
            Lref, send = row[1], row[2]
            Li = _placement_length(entries[i])
            f = frames[i]
            # Arc columns from the arc walker; floor columns from the
            # floor-plan survey -- one MAD-X table checks both walkers.
            dev = max(abs(Li - Lref), abs(s[i] + Li - send),
                      abs(f.position[1] - row[3]), abs(f.position[2] - row[4]),
                      abs(f.position[3] - row[5]), abs(f.theta - row[6]),
                      abs(f.phi - row[7]), abs(f.psi - row[8]))
            worst = max(worst, dev)
            dev <= contract.atol || push!(failures,
                "$(name)[$(i)]: L $(Li) vs $(Lref), s_end $(s[i] + Li) vs " *
                "$(send), floor $(f.position)/$(f.theta)/$(f.phi)/$(f.psi) " *
                "vs $(row[3:8])")
        end
        tdev = abs(total_length(line) - rows[end][2])
        worst = max(worst, tdev)
        tdev <= contract.atol ||
            push!(failures, "$(name): total_length $(total_length(line)) vs " *
                            "$(rows[end][2])")
    end
    metrics = Dict{Symbol,Any}(:madx_version => version,
                               :cases => length(lines), :max_deviation => worst)
    isempty(failures) && return ContractResult(true,
        "survey matches MAD-X $(version) across $(length(lines)) fixture " *
        "lines, worst deviation $(round(worst; sigdigits=3))";
        residual=worst, metrics=metrics)
    return ContractResult(false,
        "MAD-X survey comparison failed: " * join(failures, "; ");
        residual=worst, metrics=metrics)
end


# The bend-family working point merged into every lattice-magnet probe except
# the sbend's (whose own probe already carries it, with `angle` sugar on top).
# The completed body schemas (U9-2) declare all the `_LATTICE_BODY_KEYS` on all
# six kinds, and these are the keys that are conditional on each other: the
# FINT/HGAP correction needs the dipole field and both factors nonzero,
# `curved_order` and `curved` need a curved frame (and 3, not the default 8,
# because at 8 the next order moves nothing measurable), `wedge_coeff` needs a
# pole-face angle against a quadrupole component. One table, five merges, so a
# working-point fix lands everywhere at once. Defined ABOVE the probe table's
# docstring, not between it and its const, per the detachment tripwire.
# `bend_fringe=true` on purpose: the straight kinds declare it false (PTC's
# BEND_FRINGE is a bend's; 2026-10-18 audit, F-160), and fint/hgap feed only
# the fringe it switches, so the probe turns it on to keep them reachable and
# to make the Bool flip a real change.
const _LATTICE_BODY_PROBE = (h=0.05, b0=0.15, e1=0.1, e2=0.1,
                             fint1=0.5, fint2=0.5, hgap1=0.03, hgap2=0.03,
                             hface1=0.02, hface2=0.02, curved_order=3, bend_fringe=true)

"""
    ElementParameterEffectivenessContract(; probes=DEFAULT_ELEMENT_PARAM_PROBES,
                                          inactive=DEFAULT_INACTIVE_ELEMENT_PARAMS,
                                          atol=0.0)

Check that every declared element parameter reaches the compiled map.

For each element kind with a probe, this builds a representative element
**through its friendly constructor**, perturbs one declared parameter at a time,
compiles, and tracks a test particle. A parameter whose perturbation leaves the
coordinates bitwise identical is declared but not consumed -- the failure mode
AGENTS.md calls a silently ignored non-default request, and exactly what let
thin elements accept `x_offset` and drop it while `validate_element_metadata`
still passed. Metadata validation checks that a parameter is declared and
documented, not that anything reads it; this closes that gap mechanically.

Task-managed elements use the same executable probe hook as metadata
validation. Phase-space reset captures a reference, changes every coordinate,
and restores through a task; unsupported placements are tested as explicit
refusals rather than used to construct an invalid baseline.

Construction goes through the friendly constructor on purpose. Several
parameters are construction-time sugar -- `k1` folds into `kn`, `angle` into
`h`/`b0` -- and setting them on a raw `ElementSpec` correctly does nothing, so a
raw probe would report a design property as a defect.

`probes` gives the base keywords per kind, chosen so conditional parameters are
in a configuration where they can act: `va` needs a soft-edge fringe enabled,
`wedge_coeff` needs both a pole-face angle and a quadrupole component. A kind
with no probe is skipped and counted, rather than silently passing.

`inactive` lists `(kind, parameter)` pairs that are genuinely inert and must say
why -- a marker's `x_offset` is the honest example, since the identity map
commutes with every rigid placement.
"""
const DEFAULT_ELEMENT_PARAM_PROBES = Dict{Symbol,Any}(
    # Body content on the DRIFT probe is deliberate, not decorative: the one
    # shared runtime reads kn/ks/b0 on every kind, so the completed drift
    # schema declares them, and probing them needs a configuration where the
    # conditional ones can act -- `nst` and `integrator_order` split a loaded
    # drift exactly as they split a quadrupole (their old inactive exemptions
    # are gone because they are simply effective now), while `fringe`, `va`,
    # `vs`, `highest_fringe` and `wedge_coeff` act only against multipole
    # content the pure drift lacks.
    :drift => merge(_LATTICE_BODY_PROBE,
                    (L=0.7, kn=(0.0, 1.7, 5.0), nst=2, fringe=:all, va=0.03,
                     vs=1.0e-4, highest_fringe=2)),
    :quadrupole => merge(_LATTICE_BODY_PROBE,
                    (L=0.4, kn=(0.0, 1.7, 5.0), nst=2, fringe=:all, va=0.03, vs=1.0e-4,
                     highest_fringe=2, x_offset=1.0e-3)),
    :sextupole => merge(_LATTICE_BODY_PROBE,
                    (L=0.25, kn=(0.0, 1.2, 14.0), nst=2, fringe=:all, va=0.03, vs=1.0e-4,
                     highest_fringe=2, x_offset=1.0e-3)),
    :octupole => merge(_LATTICE_BODY_PROBE,
                    (L=0.15, kn=(0.0, 1.2, 0.0, 220.0), nst=2, fringe=:all, va=0.03, vs=1.0e-4,
                     highest_fringe=2, x_offset=1.0e-3)),
    # The general multipole overrides the shared working point, because the
    # truncation and the content it truncates pull against each other:
    # measured, a normal K_n needs curved_order >= n+1 to reach the curved
    # body at all (K3/K4/K5 moved 0.0 at the shared curved_order=3), while
    # the curved_order STEP is invisible without high-order content to
    # correct (6 -> 7 moved 0.0 over a K1/K2-only baseline, 2.2e-16 once
    # k3/k4/k5 are set). curved_order=6 with named content at every order is
    # the point where all six named strengths AND the truncation order move
    # the map (k5s is the smallest at 8.7e-19 -- one bit is enough at
    # atol=0). Skew content stays OUT of the baseline: a named skew beside a
    # nonzero ks-tuple entry hits the fold contradiction guard and would
    # flip ks from checked to constructor-rejected.
    # The two highest SKEW orders carry content too (fix batch 4b, F-112):
    # from a zero baseline their only candidate is +0.13, a fifth-order kick
    # of 2.6e-18 at the probe's 2.3 mm (roundoff's size, physics' origin);
    # with content the x1.37 candidate moves the map by the strength's own
    # scale. The fold-contradiction guard only fires for a named strength
    # beside a nonzero tuple entry of the SAME order, and the `ks` candidate
    # `(0.0, 0.31)` sets order 1, so `ks` stays checked (measured: 23 refused,
    # unchanged).
    :multipole => merge(_LATTICE_BODY_PROBE,
                   (L=0.3, k1=1.2, k2=8.0, k3=40.0, k4=900.0, k5=20000.0,
                    k4s=900.0, k5s=20000.0,
                    curved_order=6, nst=2, fringe=:all, va=0.03, vs=1.0e-4,
                    highest_fringe=2, x_offset=1.0e-3)),
    # `highest_fringe = 2`, not 1. At 1 the multipole fringe is capped below the
    # quadrupole order, so `fringe` in {:none, :multipole, :soft_quad, :all} all
    # compile to a BITWISE IDENTICAL map -- measured 0.0 difference for all four
    # -- which violates this table's own stated rule that probes are "chosen so
    # conditional parameters are in a configuration where they can act". At 2
    # (PTC's own default, and what the PTC contract's sbend_fringe/cfbend_fringe
    # cases use) `:none` and `:soft_quad` separate from `:all` by 7.8e-9, so the
    # parameter is reachable (2026-08-05_b audit, U4-4).
    #
    # This makes the probe capable, and since the ParamMeta `alternatives`
    # keystone (2026-08-15) the contract DOES check `fringe`: a Symbol
    # parameter's declared alternatives are its perturbations (the U4-2
    # remnant this comment used to record as open).
    :sbend => (L=1.1, angle=0.198, k1=0.6, k2=5.0, nst=2, e1=0.1, e2=0.1,
               fint1=0.5, fint2=0.5, hgap1=0.03, hgap2=0.03, hface1=0.02,
               hface2=0.02, fringe=:all, highest_fringe=2, curved_order=3,
               x_offset=1.0e-3),
    # The optics form, deliberately without `matrix`: Linear6D uses a stored
    # matrix when there is one, so probing the example (which stores the folded
    # matrix) would report every optics input as ignored.
    :linear6d => (beta1=(3.0, 5.0, 90.0), beta2=(3.2, 4.7, 88.0),
                  alpha1=(0.1, -0.2, 0.0), alpha2=(0.05, -0.15, 0.0),
                  dmu=(0.31, 0.27, 0.011), eta1=(0.4, 0.02, 0.0, 0.0),
                  eta2=(0.38, 0.03, 0.0, 0.0), zeta1=(0.01, 0.0, 0.0, 0.0),
                  zeta2=(0.012, 0.0, 0.0, 0.0), R1=(0.02, 0.01, 0.0, 0.0),
                  R2=(0.021, 0.011, 0.0, 0.0)),
    :marker => NamedTuple(),
    # Fourth- and fifth-order content, normal and skew (the PTC case
    # `thin_multipole_k5`'s values), so the x1.37 candidate moves the map by
    # the strength's scale; from a zero baseline +0.13 moved it by 1e-16 at
    # fifth order (fix batch 4b, F-112).
    :thin_multipole => (k1l=0.05, k2l=1.2, k4l=400.0, k5l=5000.0, k4sl=300.0, k5sl=-300.0,
                        x_offset=1.0e-3),
    :thin_dipole => (k0l=1.0e-3, x_offset=1.0e-3),
    :thin_quadrupole => (k1l=0.05, x_offset=1.0e-3),
    :thin_sextupole => (k2l=1.2, x_offset=1.0e-3),
    :hkicker => (hkick=1.0e-4, x_offset=1.0e-3),
    :vkicker => (vkick=1.0e-4, x_offset=1.0e-3),
    :kicker => (hkick=1.0e-4, vkick=-5.0e-5, x_offset=1.0e-3),
    :corrector => (L=0.6, hkick=0.002, vkick=-0.001, nst=2,
                   x_offset=1.0e-3),
    # In the default :bmad placement a pure body roll commutes with this
    # axisymmetric map. In :madx's rotation order a roll also turns the
    # nonzero pitch axes, so the complete placement makes tilt observable.
    :rf_cavity => (L=0.6, frequency=197.0e6, strength=0.003,
                   phase=0.2, gamma0=3.2, nst=2, x_offset=1.0e-3,
                   misalign_convention=:madx),
    :crab_cavity => (L=0.6, frequency=197.0e6, strengthX=0.002,
                     strengthY=-0.001, phase=0.2, gamma0=3.2,
                     nst=2, x_offset=1.0e-3),
    # The SURVIVABLE corner probe (U4-1, 2026-08-16). The old probe killed the
    # particle, which was this contract's blind spot, not its cleverness: the
    # baseline was six NaNs, `NaN <= atol` is false, and every aperture
    # parameter was scored effective whatever the map did -- the contract
    # could not fail here. An aperture's map is the identity for survivors,
    # so the only strong observable is the alive/dead FLIP, which needs a
    # baseline that LIVES. The particle sits in the rectangle's CORNER,
    # inside the rectangle but outside the inscribed ellipse (frame position
    # after the merged placement DOF: x ~ +1.29e-3 against x_limit=1.45e-3,
    # y ~ -1.02e-3 against y_limit=1.15e-3), so that -- all measured:
    #   * shape's declared alternatives (:ellipse, :rectellipse) both KILL;
    #   * the limits' declared shrunken alternatives (1.0e-3, 8.0e-4) KILL;
    #   * dx/dy/x_offset/y_offset at the generic +0.13 move KILL;
    #   * tilt/ref_tilt at +0.13 rad rotate the corner out and KILL (the
    #     margins 1.6e-4/1.3e-4 sit inside the ~2e-4 arc that rotation
    #     sweeps at this radius).
    # z_offset, x_pitch, y_pitch and misalign_convention cannot flip at any
    # generic candidate (their boundary-relative shifts are O(px*dz, theta^2)
    # ~ 1e-5, below the margins); they are checked through the placement
    # wrap's measured last-bit deviations (1e-19..1e-17, deterministic IEEE
    # arithmetic) -- weak but genuine consumption evidence: the frame
    # arithmetic runs on the value.
    :aperture => (shape=:rectangle, x_limit=1.45e-3, y_limit=1.15e-3,
                  dx=1.0e-5, dy=2.0e-5),
    # Multipoles must be present for `nst` to do anything: a pure solenoid is
    # the exact flow and ignores the step count, so probing it without them
    # would report `nst` ignored when it is only inapplicable.
    :solenoid => (L=1.3, ks=0.35, kn=(0.0, 0.6), kskew=(0.0, 0.2), nst=2),
    :patch => (dx=1.0e-3, dy=-2.0e-3, dz=0.05,
               angle_x=1.2e-2, angle_y=-0.8e-2, angle_s=0.3, t_offset=2.0e-3),
    # All four coefficients nonzero, unlike the one-coefficient curated
    # examples: a placement offset acts on these linear maps only through the
    # coordinates the map READS (a zeta2/eta2/r-coefficient channel), so the
    # single-coefficient examples leave most placement conjugations exactly
    # inert when the physics is not (2026-08-05 audit, U13-2 completion).
    :crab_dispersion => (zeta1=0.1, zeta2=0.07, zeta3=-0.06, zeta4=0.05),
    :momentum_dispersion => (eta1=0.4, eta2=0.02, eta3=0.05, eta4=-0.01),
    :xy_coupling => (r1=0.01, r2=0.02, r3=-0.015, r4=0.012),
    # Unequal transverse damping rates: the curated example damps x and y
    # equally, and an isotropic transverse map commutes with a roll about s,
    # so `tilt` would read as inert when it is only unprobeable there.
    # A nonzero R (and the three-plane Twiss a LinearOptics point needs) so that
    # `form`, probed by the joint move below, is the only thing that changes
    # between the two specs (design docs/design/linear_optics.md, D11).
    :lumped_radiation => (damping_turns=(1000.0, 800.0, 500.0), rng_id=1,
                          beta=(0.82, 0.075, 90.0), alpha=(0.01, -0.02, 0.0), R=(0.02, 0.01, 0.0, 0.0)),
    # The same symmetry for the chromaticity kick: its example has
    # `xi = (1, 1)`, `beta = (1, 1)`, an isotropic map that commutes with a
    # roll, so `tilt` was credited on the conjugation's roundoff (6.5e-19;
    # 2026-10-18 audit, F-112). Unequal chromaticities and betas make the
    # roll physical.
    :chromaticity_kick => (xi=(1.2, -0.8), beta=(0.82, 0.075, 90.0), alpha=(0.01, -0.02, 0.0),
                           R=(0.02, 0.01, 0.0, 0.0)),
)
"""
Parameters that every kind CARRIES rather than consumes.

`DEFAULT_INACTIVE_ELEMENT_PARAMS` is keyed by `(kind, parameter)`, which is
right for an exemption that depends on the map -- `marker.x_offset` is inert
because the identity commutes with a placement, and that is a statement about
markers. `:name` is not like that: no tracking kernel reads it for ANY kind, by
design, and it became a parameter of all thirty when the beam-line walker's
provenance paths were made declarable (2026-08-05_b audit, U15-12). Thirty
copies of one reason is worse than one, and each copy would need its own
staleness bookkeeping.

Counted in its own `:carried` metric rather than dropped, because what the
contract does not decide has to be visible (U4-2).

Built from the one table of the labels (`_SPEC_LABELS`,
src/knowledge/Knowledge.jl; plan step 9 part (c)): `name` and the class
form's `template` label, each with its reason. `template` is declared by no
kind's schema (it is the class form's provenance, accepted by every kind
through `_KIND_INDEPENDENT_SPEC_KEYS`), so this sweep never meets it and the
`:carried` metric counts `name` alone; its entry states the decision where
the contract's other exemptions live, and the suite pins that a spec with and
without the label compiles to the same runtime for every kind ("The class
form's `template` label ...", test/suite/lattice_machine.jl).
"""
const CARRIED_ELEMENT_PARAMS = Dict{Symbol,String}(k => String(reason) for (k, reason) in pairs(_SPEC_LABELS))

const DEFAULT_INACTIVE_ELEMENT_PARAMS = Dict{Tuple{Symbol,Symbol},String}(
    # (:drift, :nst) and (:drift, :integrator_order) lived here with "the drift
    # is exact" reasons until the body schemas were completed (U9-2): the drift
    # probe now carries kn content because the shared runtime reads it, and a
    # loaded drift genuinely splits, so both parameters moved from documented-
    # inactive to CHECKED. An exemption for an effective parameter is the bad
    # direction -- it keeps excusing forever, silently.
    (:thin_rf_cavity, :harmon) => "consumed at TASK BIND, not at the bare compile this probe uses: the harmonic number resolves to a frequency against the line's circumference in _bind_survey, and a bare-compiled harmon cavity deliberately refuses to track at all. Effectiveness is pinned instead by the harmon-vs-explicit-frequency ring identity testset",
    (:marker, :tracking_method) => "a marker is the identity under every method",
    # Since the rounding simplification batch's second session (unit U5, the owner's answer 4) the probe's placement
    # wrap of a marker is short-circuited (`_misaligned_identity`), and the wrap was where this probe saw the type:
    # its Float32 frames rounded the coordinates (lattice_machine.jl's expression arm read "declared but not
    # consumed: marker.numeric_type" without this row).
    (:marker, :numeric_type) => "the identity map has no arithmetic for a type to reach: a misaligned marker compiles to the bare marker (`_misaligned_identity`), so this probe's move to Float32 cannot reach the map; the type is consumed by the one precision rule (`_required_beam_eltype`: a task refuses a beam of another type by name), pinned by the testset `the marker completes the one precision rule`",
    (:line, :numeric_type) => "the kept-whole composite's own type floor, read by the misalignment wrap (_wrap_numeric_type): with Float64 members the wrap promotes to Float64 whatever the line stores, so this probe's move to Float32 cannot reach the map; it acts only when every member is narrower (a Float32 girder), which the Lattice numeric-type testset pins (machine description stage 2)",
    (:line, :L) => "survey metadata, not tracking input: consumed by the arc-length walkers (s_positions, total_length, aperture_s and the misaligned-parent survey), not by the coordinate map this contract measures — declared by the 2026-08-05 campaign so nested own-state lines survey at their real length",
    # These are consumed, but not through the single deterministic
    # coordinate map this contract measures. The distinction matters: they are
    # not inert, they are invisible to this probe, and a stronger check would
    # need a stochastic path and a diagnostic boundary rather than one call.
    # Stage 3 of the API migration: the emittance replaces sigma as the
    # excitation's input (sigma left the schema in plan step 4, its stored form
    # refused on every route); its effectiveness is pinned at the consumer boundary
    # instead (test/suite/emittance_interface.jl: the compiled excitation tuple
    # moves with it, and the tracked equilibrium is beta * emit).
    (:lumped_radiation, :emit) => "feeds the stochastic excitation, which one deterministic call does not exercise",
    (:lumped_radiation, :is_excitation) => "gates the stochastic excitation path, not the damping map probed here",
    (:lumped_radiation, :rng_id) => "selects a counter-RNG stream, observable only through stochastic samples",
    (:lumped_radiation, :alpha) => "optics input used to build the damping/excitation moments, folded before the map",
    (:lumped_radiation, :beta) => "optics input folded before the map, as alpha is",
    (:thin_strong_beam, :klum) => "reaches the runtime but feeds the luminosity diagnostic, not the coordinate map",
    # Turn-modulation rule parameters (docs/design/turn_modulation.md): each
    # entry is `nothing` or a rule object, and the realised offset is added by
    # the per-turn `update` the task loops call, which the bare deterministic
    # call below never runs (design decision D5). A decision, not a crash
    # guard: `_perturb_candidates` forms no candidate for a tuple of rules, so
    # without these rows the two pairs are merely counted unperturbable
    # (measured 2026-10-12: 43 instead of 41, the contract still passing); the
    # rows say WHY they are inert here and where their effect is pinned.
    (:thin_crab_cavity, :phase_noise) => "a per-turn rule object, not a number; the generic perturbation cannot form a rule and the bare deterministic call never runs an update -- its effect is pinned at the kernel boundary by the turn-modulation testsets",
    (:thin_crab_cavity, :strength_noise) => "a per-turn rule object, not a number; the generic perturbation cannot form a rule and the bare deterministic call never runs an update -- its effect is pinned at the kernel boundary by the turn-modulation testsets",
    # The RF cavity's scalar rule parameters (turn-modulation stage 3): the
    # same decision, a different pin. Their default is `nothing`, for which
    # `_perturb_candidates` offers (true, false, 1e-3, 1) -- none a rule, each
    # refused by the constructor, so the sweep counts the pair REJECTED, not
    # unperturbable (the crab rows above protect `unperturbable`, these two
    # protect `rejected`: measured 2026-10-13, neighbour audit U6-3, shipped
    # 41 unperturbable / 23 rejected; without the RF rows 41 / 25, without the
    # crab rows 43 / 23, the contract passing in every variant). The suite's
    # ratchet pins `rejected <= 23`, so dropping these rows fails there; the
    # rows say why the pair is inert here and where its effect is pinned ("Turn
    # modulation: the RF cavity by the same wrap").
    (:thin_rf_cavity, :phase_noise) => "a per-turn rule object or nothing, not a number; the generic perturbation cannot form a rule and the bare deterministic call never runs an update -- its effect is pinned at the kernel boundary by the turn-modulation testsets",
    (:thin_rf_cavity, :strength_noise) => "a per-turn rule object or nothing, not a number; the generic perturbation cannot form a rule and the bare deterministic call never runs an update -- its effect is pinned at the kernel boundary by the turn-modulation testsets",
    # A function, a string and an output handle have no meaningful perturbation:
    # there is no "slightly different" predicate or label whose effect this
    # contract could measure. They are declared inert here rather than left to
    # look ignored, which is the distinction the contract exists to draw.
    (:aperture, :alive) => "a predicate has no perturbation this contract can form; its effect is covered by the shape-versus-predicate equivalence test",
    (:aperture, :element_id) => "stamped into loss records by the task; does not enter the coordinate map",
    (:aperture, :loss_record) => "an output handle written on the loss transition, not an input to the map",
    # Placement parameters (declared for every kind since the schemas learned
    # to carry them; 2026-08-05 audit, U13-2 completion). These entries are
    # derived from MAP STRUCTURE, not from a bitwise sweep: a mathematically
    # inert conjugation can still move the last bit through the (v - d) + d
    # frame round trip, so a sweep splits hairs the physics does not.
    (:marker, :x_offset) => "the identity map commutes with every rigid placement: the exit frame change undoes the entrance one, and a misaligned marker compiles to the bare marker (`_misaligned_identity`, since 2026-12-11), so the sweep reads 0 exactly",
    (:marker, :y_offset) => "identity map; see marker.x_offset",
    (:marker, :z_offset) => "identity map; see marker.x_offset",
    (:marker, :x_pitch) => "identity map; see marker.x_offset",
    (:marker, :y_pitch) => "identity map; see marker.x_offset",
    (:marker, :tilt) => "identity map; see marker.x_offset",
    (:marker, :ref_tilt) => "identity map; the design-roll conjugation cancels to roundoff",
    # Twelve rows RETIRED (2026-10-18 audit, F-107; fix batch 2, 2026-10-20): the
    # `x_offset`/`y_offset` of thin_dipole, hkicker, vkicker, kicker and
    # thin_rf_cavity, and the `y_offset` of lorentz_boost and rev_lorentz_boost.
    # Their reasons ("a constant kick commutes with transverse displacements",
    # "reads z, writes pt", "writes y without reading it") hold for a pure
    # translation and not for the probe every kind runs, which carries all six
    # placement degrees of freedom (`_PLACEMENT_PROBE_DOF`): the pitch turns a
    # transverse offset into a longitudinal displacement `offset * pitch`, the
    # kick changes the momentum between the two frame changes, and the net move
    # is `kick * offset * pitch` -- physics, not roundoff. Measured at the
    # shipped probe: thin_dipole.x_offset 1.039e-7 (= 1e-3 k0l x 0.13 x 0.8e-3
    # x_pitch to three digits), hkicker/vkicker/kicker.x_offset ~1.04e-8,
    # .y_offset ~7.8e-9, thin_rf_cavity.x_offset 3.8e-8 / .y_offset 2.9e-8,
    # lorentz_boost.y_offset and rev_lorentz_boost.y_offset 2.34e-6 (through
    # the tilt, the boost reads x); the marker rows above move by 4e-19..4e-17
    # and stay. An exemption excusing an effective parameter is the bad
    # direction (the table's own comment at the top): with the placement wrap
    # skipped for every kind, the sweep named quadrupole.x_offset and NOT one
    # of these twelve, because an exempted pair is never judged. All twelve are
    # swept now (`checked` 530 -> 542, `exemptions_declared` 38 -> 26).
    (:thin_rf_cavity, :tilt) => "the map is independent of the transverse coordinates, so a roll about s commutes (cancels to roundoff)",
    # `(:thin_rf_cavity, :ref_tilt)` RETIRED (fix batch 4b, F-112): "a design
    # roll commutes like tilt does" was false under the six-DOF probe. The
    # design roll composes OUTSIDE the misalignment (the PTC `reftilt_mis`
    # cases exist for exactly that order), so it turns the pitches' axes and
    # with them the longitudinal displacement `offset * pitch` the cavity
    # reads: measured 2.9e-13 at the shipped probe, six orders above the
    # marker's conjugation roundoff (4e-19..4e-17), the same class of false
    # exemption as F-107's twelve. Swept now; its evidence sits below the
    # weak-evidence floor and the contract lists it as such.
    # The same roll on the accelerating cavity, whose kick reads z and pz and
    # scales px, py by one factor, commutes exactly (F-112; the thin RF
    # cavity's row above said it of its kind and this kind had none).
    (:thin_accelerating_cavity, :tilt) => "the kick reads z and pz only and scales px, py by one factor, so a roll about s commutes (cancels to roundoff; measured 8.7e-19 at the six-DOF probe)",
    # The marker's eighth placement parameter, by the same identity-map reason
    # as its seven rows above (F-112): either composition order of a
    # conjugation that cancels is invisible (measured 4.3e-19).
    (:marker, :misalign_convention) => "identity map; either composition order of a conjugation that cancels exactly is invisible (see marker.x_offset)",
)

"""
The elliptical thin strong beam the Gaussian strong beam's probe wraps
(`ELEMENT_PARAM_PROBE_OVERRIDES`): the example's `kbb` and `beta`, with
`sigma_x = 2 sigma_y` so a roll about s is physical. A function, called when
the probe is built, since the strong-beam constructors are not defined where the
override table is evaluated; defined ABOVE the table so the table can name it.
"""
_elliptical_thin_strong_beam_probe() =
    _thin_strong_beam_spec(; kbb=1.0e-4, beta=(1.0, 1.0), sigma=(2.0e-3, 1.0e-3))

"""
Keys merged ONTO a kind's probe (whether that probe is curated or the kind's own
example), for conditional parameters that are structurally inert in the shipped
configuration.

This is a merge rather than a probe entry because the value that unlocks the
parameter often sits beside required keywords the probe would otherwise have to
restate -- and because those keywords are element types that are not yet defined
where `DEFAULT_ELEMENT_PARAM_PROBES` is evaluated.

`gaussian_strong_beam.slice_width` is consumed only by `:equal_width` slicing
(its own declared meaning says so), while the example spec slices by
`:sqrt_density`. It was therefore reported declared-but-not-consumed the moment
the sweep widened enough to reach it, when it is in fact perfectly effective at
the configuration where it applies (2026-08-05_b audit, U4-2/U4-3).

The strong beams' probes (their examples' measurement points, `_example_measurement_point`:
the 7def736 examples, kept when plan step 8 moved the examples to the EIC electron bunch) are ROUND (`sigma = (1e-3, 1e-3)`, `beta = (1, 1)`),
and a round Gaussian kick commutes with a roll about s, so `tilt` on both kinds
was credited on the conjugation's roundoff (1.4e-17; 2026-10-18 audit, F-112).
An elliptical beam (sigma_x = 2 sigma_y) makes the roll physical: the thin
beam's stored 4 x 4 `covariance` is overridden directly, the Gaussian beam's
`thin` sub-spec through a zero-argument FUNCTION -- an override value that is
a function is called when the probe is built, because an element spec cannot
be constructed where this table is evaluated (the contracts are included
before the elements). `thin` stays unperturbable (a sub-spec) and
`covariance` unperturbable (a matrix), so neither bucket moves.
"""
const ELEMENT_PARAM_PROBE_OVERRIDES = Dict{Symbol,Any}(
    :thin_strong_beam => (covariance=[4.0e-6 0.0 0.0 0.0; 0.0 4.0e-6 0.0 0.0;
                                      0.0 0.0 1.0e-6 0.0; 0.0 0.0 0.0 1.0e-6],),
    :gaussian_strong_beam => (slice_method=:equal_width, slice_width=3.0e-3,
                              thin=_elliptical_thin_strong_beam_probe),
)

"""
    ElementParameterEffectivenessContract <: AbstractImplementationContract

Contract checking that every declared element parameter reaches the compiled
map. `validate(contract)` builds each probed kind through its friendly
constructor, perturbs one declared parameter at a time, and tracks a test
particle through the compiled runtime; a perturbation that moves no
coordinate by more than `atol` (default `0.0`, i.e. bitwise identical) is
reported as declared-but-ignored unless its `(kind, parameter)` pair is
listed in `inactive` with a reason. The probe keywords and default inactive
list, and why probing goes through the friendly constructor, are documented
on [`DEFAULT_ELEMENT_PARAM_PROBES`](@ref).

A key with a PER-KEY BASELINE (`_effectiveness_key_baseline`, plan step 8:
today `bend_fringe_model`, at a gap-free point on every kind that declares it)
is proved from a working point of its own, the baseline map and every
candidate taken there; those pairs are listed in `metrics[:key_baselines]`.

Every candidate perturbation runs and the LARGEST movement is the evidence
(until the 2026-10-22 fix batch the loop stopped at the first bit that moved,
before the scale-correct x1.37 candidate was tried, so `thin_rf_cavity.frequency`
was credited by +0.13 Hz at 1.2e-16; 2026-10-18 audit, F-112). The evidence
is published per parameter in `metrics[:deviations]`, and a checked parameter
whose largest movement lies below `weak_evidence_floor` is listed in
`metrics[:weak_evidence]` and named in the message: below that size the sweep
cannot tell physics from roundoff by magnitude alone, and the reader must
consult structure. The floor is REPORTING, not a verdict (the verdict stays
`atol`), and no floor could be one: the inert-conjugation roundoff class
measured on the marker's placement rows was 4e-19..4e-17 at the probe's 1e-3
coordinates (its `ref_tilt` row's still; its misalignment rows read 0 since
the misaligned marker compiles to the bare one, 2026-12-11), while genuine physics at the same probe sits as low as 1e-16 for
a fifth-order multipole strength; `1e-12` is the audit's own threshold, five
orders above the roundoff class and where the suite's smallest pinned physics
(the thin kinds' misalignment-convention step, 2.2e-12) begins.

The two undecided buckets are NAMED and classified (F-111):
`metrics[:unperturbable_reasons]` maps each pair to why no perturbation could
be formed ([`_perturb_candidates_or_reason`](@ref)), with the Symbol
parameters whose `alternatives` the schema never declared listed in
`metrics[:undeclared_alternatives]`; `metrics[:rejected_reasons]` maps each
pair to the first refusal with its stage, `constructor:` or `compile_or_map:`
-- a candidate the constructor accepts and the compile or the map then throws
on is an element's validation seam, not a constructor's refusal, and reads
differently.
"""
Base.@kwdef struct ElementParameterEffectivenessContract <: AbstractImplementationContract
    probes::Dict{Symbol,Any} = DEFAULT_ELEMENT_PARAM_PROBES
    inactive::Dict{Tuple{Symbol,Symbol},String} = DEFAULT_INACTIVE_ELEMENT_PARAMS
    atol::Float64 = 0.0
    weak_evidence_floor::Float64 = 1.0e-12
end

# Candidate perturbations for a declared parameter, most physical first. The
# CONSTRUCTOR arbitrates: the caller tries them in order and keeps the first one
# accepted, so validity is decided by the element rather than guessed here. An
# empty tuple means the parameter is not something this contract can vary (a
# tracking method, a symbol enum).
#
# A single guess left ~15 parameters permanently unverifiable while the
# "a rejected value is consumed by definition" reasoning counted them as fine
# (2026-08-05_b audit, U4-3):
#
#   * Placement parameters declare an INTEGER default of `0` with unit "m" or
#     "rad", so the `Integer` branch perturbed them by 1 metre or 1 radian.
#     Seven threw DomainError inside the map and were dropped -- yet a 1e-3
#     perturbation moves the sbend map by 6.8e-4 (y_offset), 4.1e-5 (x_pitch),
#     4.7e-5 (y_pitch). They were checkable all along, at a physical amplitude.
#   * `curved` declares a default of `nothing`, which the caller substitutes
#     with `0.0`; the `Real` branch then produced `0.13` and the constructor
#     raised `InexactError: Bool(0.13)`. `drift.curved`, `sbend.curved` and
#     `solenoid.curved` were never verified -- the parameter audit F17 was
#     about.
#   * `integrator_order` accepts only `(2, 4)`, so `2 -> 3` was rejected on
#     quadrupole, sextupole, octupole, multipole and sbend -- while
#     `(:drift, :integrator_order)` sits in the inactive table WITH a reason,
#     which reads as a claim that the others are checked.
# A placement parameter is physical whatever its ParamMeta says. The unit is
# consulted first because it is the general signal, but several kinds carry the
# spliced placement entries with an EMPTY unit (measured: `sbend.y_offset` has
# `unit = ""` while `_PLACEMENT_PARAMS` declares "m"), so the authoritative key
# list backs it up rather than a hand-copied name list here.
_perturb_is_physical(key, pmeta) =
    key in _PLACEMENT_PARAM_KEYS ||
    (pmeta isa ParamMeta && pmeta.unit in ("m", "rad"))

# The six placement degrees of freedom merged into every effectiveness probe
# (see the merge site in validate); magnitudes at the U4-12 working point.
const _PLACEMENT_PROBE_DOF = (
    x_offset=1.0e-3, y_offset=-0.7e-3, z_offset=0.5e-3,
    x_pitch=0.8e-3, y_pitch=-0.6e-3, tilt=0.9e-3)

"""
    _perturb_candidates_or_reason(key, current, pmeta) -> Tuple | Symbol

Candidate perturbations for a declared parameter (a `Tuple`, most physical
first), or the REASON none can be formed (a `Symbol`), so the sweep can name
why a pair is unperturbable instead of counting it (2026-10-18 audit, F-111):
`:tracking_method` (a declaration, not a value with a neighbourhood);
`:undeclared_alternatives` (a Symbol-valued enum -- by its value or by its
declared default, since a probe may carry the object a Symbol selected, as the
strong beam's `virtual_drift` does -- whose `ParamMeta` declares no
`alternatives`: the schema's omission, not this contract's, and the one reason
an owner can retire by declaring them); `:rule_or_object_tuple` (a tuple
holding a turn-modulation rule object or `nothing`, the per-harmonic
`phase_noise` shape, which has no numeric neighbourhood -- never a
`Float64(nothing)`; 2026-10-12 review, C4); `:no_candidate_for_type` (a
matrix, a sub-spec, a line's entries). [`_perturb_candidates`](@ref) returns
`()` for every reason.

Declared alternatives win outright: they are the schema saying "these are
this parameter's other legitimate values", which is strictly more information
than any generic type rule -- and the only road to a Symbol/flag parameter
(U4-12). A `nothing` default carries no type at all, so the shapes an element
parameter actually takes are offered and the constructor picks. An
integer-declared physical quantity is perturbed by a physical amount before
the enum-style step. Real parameters get an additive AND a multiplicative
candidate: a fixed +0.13 is unphysical for any small-scale quantity, and
unphysical is not the same as ineffective -- `gaussian_strong_beam.slice_width`
is a length in metres against a 7 mm bunch, so +0.13 m puts every particle in
one slice and the map does not move -- while for a large-scale quantity (a
cavity frequency of 4e8 Hz) +0.13 moves the map by roundoff only and the x1.37
candidate is the physical one; the sweep runs every candidate and keeps the
largest movement (F-112).
"""
function _perturb_candidates_or_reason(key::Symbol, current, pmeta)
    key === :tracking_method && return :tracking_method
    if pmeta isa ParamMeta && !isempty(pmeta.alternatives)
        alts = Tuple(a for a in pmeta.alternatives if a != current)
        isempty(alts) || return alts
    end
    current isa Bool && return (!current,)
    (current isa Symbol || (pmeta isa ParamMeta && pmeta.default isa Symbol)) &&
        return :undeclared_alternatives
    if current isa Tuple
        isempty(current) && return ((0.0, 0.31),)
        all(entry -> entry isa Real, current) || return :rule_or_object_tuple
        return (ntuple(i -> Float64(current[i]) + 0.17 * i, length(current)),)
    end
    current === nothing && return (true, false, 1.0e-3, 1)
    if current isa Integer
        return _perturb_is_physical(key, pmeta) ? (1.0e-3, Int(current) + 1) :
                                                  (Int(current) + 1, Int(current) + 2)
    end
    current isa Real && return (Float64(current) + 0.13, Float64(current) * 1.37)
    return :no_candidate_for_type
end

"""
    _perturb_candidates(key, current, pmeta) -> Tuple

The candidate perturbations of [`_perturb_candidates_or_reason`](@ref), with
`()` for a parameter that has none.
"""
function _perturb_candidates(key::Symbol, current, pmeta)
    candidates = _perturb_candidates_or_reason(key, current, pmeta)
    return candidates isa Symbol ? () : candidates
end

# Parameters that are not INDEPENDENTLY variable, and the joint moves that
# perturb them legally.
#
# The thin cavities' reference was a constrained PAIR until the API cleanup:
# `beta0` and `gamma0` were two views of one reference energy, `beta0^2 =
# (gamma0^2-1)/gamma0^2`, moving one alone built a reference particle that
# cannot exist, and the generic perturbation once "checked" `beta0` at `0.99 +
# 0.13 = 1.12` -- faster than light (2026-08-05_b audit, U14-4); both keys got
# one joint move along the manifold. Since owner decisions 4 and 6
# (2026-12-05) the cavities take ONE reference input, `gamma0`, and derive
# `beta0` at compile, so `gamma0` moves alone and `beta0` is no parameter. What
# remains joint is the cavities' two exclusive SPELLINGS (below): the probes are
# voltage-built, so `strength` and `gamma0` are proved through the strength
# spelling, the voltage inputs withdrawn. Returns `nothing` for the ordinary
# case.
"""
    _effectiveness_key_baseline(kind, key, probe) -> Union{Nothing,Dict{Symbol,Any}}

A PER-KEY BASELINE of the element-parameter effectiveness contract (plan step
8, the owner's answer 10 (iii) of 2026-12-08): the overrides that move a
kind's probe to a working point of the KEY's own, from which the key is
proved by the generic move alone, both the baseline and the moved map taken
there, so the deviation is the key's and nothing else's; `nothing` (the
kind's probe) for every other key. The rules are keyed by the PARAMETER
(`_EFFECTIVENESS_KEY_BASELINES`) and apply to every kind whose schema
declares it, read from the registry (`parameter_schema`), never a kind list;
each rule builds its overrides from that schema. Today one rule:
`bend_fringe_model`, at a gap-free point with the dipole fringe on (`hgap1 =
hgap2 = 0` and `bend_fringe = true` where the kind declares them), so the
generic `:exact -> :sad` move measures the hard-edge model alone. The shared
probes carry `fint * hgap` on both faces to keep the integrals reachable:
plan step 7 (c) refused them under `:sad`, and a COUPLED move withdrew the
gaps beside the model with a coupled baseline withdrawing them from the
comparison (fix unit FXB, the review's lead R1-5); plan step 8 replaced both
with this one point. Since plan step 8 (unit SF, the owner's answer 10)
`:sad` carries the integrals as SAD's soft edge, so the move would also be
accepted at the shared probe, where it would credit the soft edge too; the
gap-free point keeps the proof to the model's hard edge (the soft edge is
proved by its own testsets). The suite's tripwire ("Effectiveness contract: a
per-key baseline ...", test/suite/contracts_metadata.jl) compares the pairs the
contract reports in `metrics[:key_baselines]` with the pairs derived from the
registry, and is shown red on a synthetic omission.
"""
function _effectiveness_key_baseline(kind::Symbol, key::Symbol, probe)
    rule = get(_EFFECTIVENESS_KEY_BASELINES, key, nothing)
    rule === nothing && return nothing
    meta = get(ELEMENT_META_BY_KIND, kind, nothing)
    meta === nothing && return nothing
    schema = parameter_schema(meta.spec_type)
    haskey(schema, key) || return nothing
    return rule(schema, probe)
end

# The per-key baseline rules, by parameter: `(schema, probe) -> overrides` (see `_effectiveness_key_baseline`).
const _EFFECTIVENESS_KEY_BASELINES = Dict{Symbol,Function}(
    :bend_fringe_model => (schema, probe) -> begin
        o = Dict{Symbol,Any}()
        for h in (:hgap1, :hgap2)
            haskey(schema, h) && (o[h] = 0.0)
        end
        haskey(schema, :bend_fringe) && (o[:bend_fringe] = true)
        o
    end,
)

function _perturb_coupled_overrides(kind::Symbol, key::Symbol, probe)
    # The PTC finite-length cavities stored `beta0` alone until the hygiene
    # batch and needed an inward move here (both generic candidates, +0.13 and
    # x1.37, are superluminal at a 0.95 baseline). They take `gamma0` now, the
    # thin cavities' one reference input, whose generic moves (3.2 -> 3.33,
    # 4.384) stay above 1: no coupled move is needed.
    # The thin strong beam's `angle` and `curvature` are 3-tuples whose third
    # component (the strong beam's own pz offset, resp. its slope along s) is
    # read by no kick and refused by name when non-zero (2026-10-18 audit,
    # F-124; fix batch 3). The generic tuple move perturbs every component, so
    # the two parameters would be counted REJECTED instead of checked. The
    # legal move perturbs the two transverse components and keeps the third at
    # zero: what is proved is that the transverse angle (curvature) reaches
    # the map, which is the whole of what the parameter carries.
    # The lattice magnets' `bend_fringe_model` is proved from a per-key baseline since plan step 8
    # (`_effectiveness_key_baseline`: a gap-free point, the generic move alone); the coupled move that withdrew the
    # gaps beside the model, and its coupled baseline (fix unit FXB), were removed with it.
    if kind === :thin_strong_beam && (key === :angle || key === :curvature)
        current = get(probe, key, (0.0, 0.0, 0.0))
        return [Dict{Symbol,Any}(key => (Float64(current[1]) + 0.17, Float64(current[2]) + 0.34, 0.0))]
    end
    # The strong beams' physics form (design docs/design/strong_beam_element.md,
    # S8): `charge` and `npart` are exclusive with the explicit example's
    # `kbb`/`klum`, so the generic move (one key added beside them) is refused
    # by the constructor and the two parameters would be counted REJECTED. The
    # legal move re-spells the probe in the physics form -- `kbb` and `klum`
    # withdrawn (`nothing` is "not given" to these constructors), the bunch's
    # charge and population given, the perturbed one moved -- and the probe
    # compiles under the probes' fixed tracked-beam factors
    # (`_element_metadata_probe` for the two kinds, `_STRONG_BEAM_PROBE_FACTORS`),
    # so what is proved is that charge and npart reach the map through the
    # derived kick coefficient.
    if (kind === :gaussian_strong_beam || kind === :thin_strong_beam) && (key === :charge || key === :npart)
        move = Dict{Symbol,Any}(:kbb => nothing, :klum => nothing,
                                :charge => (key === :charge ? -0.7 : -1.0),
                                :npart => (key === :npart ? 1.3e11 : 1.0e11))
        # The Gaussian probe carries its kernel (`thin`, the stored form) with
        # the explicit scale inside it; the physics form needs that kernel
        # unscaled, or the element would hold the scale twice.
        kernel = get(probe, :thin, nothing)
        if kernel isa ElementSpec{:thin_strong_beam}
            move[:thin] = ElementSpec{:thin_strong_beam}(Dict{Symbol,Any}(
                k => v for (k, v) in params(kernel) if k !== :kbb && k !== :klum))
        end
        return [move]
    end
    # Form 2 reaches the chromaticity kick and the lumped radiation element
    # only through a LinearOptics point (design docs/design/linear_optics.md,
    # D11): the flat `form=2` is refused by name, so the generic alternative
    # would be counted REJECTED. The legal move re-spells the probe's optics as
    # the same point in form 2 and withdraws the flat keywords (`nothing` is
    # "not given" to these constructors). The probe carries a nonzero R, so the
    # only difference between the two specs is the form, and what is proved is
    # that `form` reaches the map.
    if (kind === :chromaticity_kick || kind === :lumped_radiation) && key === :form
        point = LinearOptics(; beta=probe[:beta], alpha=probe[:alpha], R=probe[:R],
                             zeta=get(probe, :zeta, (0.0, 0.0, 0.0, 0.0)),
                             eta=get(probe, :eta, (0.0, 0.0, 0.0, 0.0)), form=2)
        return [Dict{Symbol,Any}(:form => nothing, :beta => nothing, :alpha => nothing, :zeta => nothing,
                                 :eta => nothing, :R => nothing, :optics => point)]
    end
    # The PTC finite-length cavities' voltage route (plan step 7, the owner's answer 12 of 2026-12-07) is the
    # thin cavities' second spelling the other way round: their probes are strength-built (`strength` or
    # `strengthX`/`strengthY` with `gamma0`), so a voltage input is proved through the voltage spelling, the
    # strength keys and `gamma0` withdrawn, the probe's own reference written as the proton energy `e0 = gamma0
    # mc2` and its strengths as the voltages that reproduce them (`V = s beta0 e0 / charge`), with the key under
    # test moved: a voltage or `charge` by the factor, `e0` and `mc2` along the Lorentz factor `1 + factor (gamma0
    # - 1)` (which stays a particle). What is proved is that each input reaches the map.
    if kind in (:rf_cavity, :crab_cavity) && key in (:voltage, :voltageX, :voltageY, :e0, :mc2, :charge) &&
       haskey(probe, :gamma0)
        return _ptc_voltage_route_moves(kind, key, probe)
    end
    kind in (:thin_rf_cavity, :thin_accelerating_cavity) || return nothing
    # The RF cavities' two spellings are exclusive (API migration stage 6: the
    # voltage route stores voltage, e0, mc2 and charge, the strength route
    # `strength` and `gamma0`; both kinds' examples are voltage-built). The
    # strength route's two inputs are therefore proved through the strength
    # spelling: the voltage inputs withdrawn (`_PROBE_WITHDRAWN`: absent, since
    # an explicit `nothing` is refused there by name), the probe's own derived
    # `strength` and `gamma0` put in their place with the key under test moved
    # (`gamma0` along `1 + factor (gamma0 - 1)`, which stays a particle; `beta0`
    # is derived from it at compile). What is proved is that the reference, or
    # the strength, reaches the map, which is what the parameter carries.
    if key in (:strength, :gamma0) && haskey(probe, :voltage) && haskey(probe, :e0)
        e0_v = Float64(probe[:e0])
        mc2_v = Float64(probe[:mc2])
        charge_v = Float64(get(probe, :charge, 1))
        b_v, g_v = reference_beta_gamma(e0_v, mc2_v)
        s_v = rf_strength(; voltage=Float64(probe[:voltage]), e0=e0_v, charge=charge_v, beta0=b_v)
        withdraw = Dict{Symbol,Any}(:voltage => _PROBE_WITHDRAWN, :e0 => _PROBE_WITHDRAWN,
                                    :mc2 => _PROBE_WITHDRAWN, :charge => _PROBE_WITHDRAWN)
        key === :strength && return [merge(withdraw, Dict{Symbol,Any}(:strength => s_v * factor, :gamma0 => g_v))
                                     for factor in (1.37, 3.0)]
        return [merge(withdraw, Dict{Symbol,Any}(:strength => s_v, :gamma0 => 1 + factor * (g_v - 1)))
                for factor in (1.37, 3.0)]
    end
    return nothing
end

"""
    _ptc_voltage_route_moves(kind, key, probe) -> Union{Nothing,Vector{Dict{Symbol,Any}}}

The PTC cavities' voltage-route moves of `_perturb_coupled_overrides` (plan step 7): the strength keys and
`gamma0` withdrawn, the probe's reference as the proton energy `e0 = gamma0 mc2` and its strengths as the voltages
that reproduce them, the key under test moved by the factors 1.37 and 3 (a voltage or `charge` scaled, `e0` and
`mc2` along the Lorentz factor `1 + factor (gamma0 - 1)`). A function of its own so no closure of the caller
captures a twice-assigned local (the suite's Core.Box sweep).
"""
function _ptc_voltage_route_moves(kind::Symbol, key::Symbol, probe)
    vkeys = _ptc_voltage_keys(kind); skeys = _ptc_strength_keys(kind)
    (key in (:e0, :mc2, :charge) || key in vkeys) || return nothing
    g_p = Float64(probe[:gamma0]); mc2_p = Float64(PMASS_EV); e0_p = g_p * mc2_p
    b_p = first(reference_beta_gamma(e0_p, mc2_p))
    moves = Dict{Symbol,Any}[]
    for factor in (1.37, 3.0)
        d = Dict{Symbol,Any}(:gamma0 => _PROBE_WITHDRAWN, :e0 => e0_p, :mc2 => mc2_p, :charge => 1.0)
        for (vk, sk) in zip(vkeys, skeys)
            d[sk] = _PROBE_WITHDRAWN
            d[vk] = Float64(get(probe, sk, 0)) * b_p * e0_p
        end
        if key in vkeys
            d[key] = d[key] * factor
        elseif key === :charge
            d[:charge] = factor
        elseif key === :e0
            d[:e0] = mc2_p * (1 + factor * (g_p - 1))
        else
            d[:mc2] = e0_p / (1 + factor * (g_p - 1))
        end
        push!(moves, d)
    end
    return moves
end

# A coupled override's "not given": the key is REMOVED from the probe by
# `_probe_merge`, where `nothing` would be an explicit value the constructor
# refuses by name (the RF cavities' reference keywords).
struct _ProbeWithdrawn end
const _PROBE_WITHDRAWN = _ProbeWithdrawn()
function _probe_merge(probe, override)
    merged = merge(probe, override)
    for (k, v) in override
        v === _PROBE_WITHDRAWN && delete!(merged, k)
    end
    return merged
end

# Retained for callers and tests that want the single primary perturbation.
function _perturb_param(key::Symbol, current, pmeta=nothing)
    candidates = _perturb_candidates(key, current, pmeta)
    return isempty(candidates) ? nothing : first(candidates)
end

"""
NaN-aware coordinate deviation for the effectiveness sweep (U4-1).

A killed particle is NaN in every coordinate, and plain `maximum(abs, moved
.- baseline)` turned that into a verdict nothing had earned: `NaN <= atol` is
false, so a dead-baseline pair fell through BOTH comparisons into "checked",
and the aperture half of this contract could not fail -- all 11 of its
parameters scored effective whatever the map did, verified directly when the
U4-1 row was written.

The rule here: a slot where both sides are NaN is UNCHANGED (`isequal`), a
NaN against a finite value is a definite change -- the alive/dead flip, the
only strong observable an identity-for-survivors map has -- and finite pairs
compare as before. A fully dead baseline whose perturbations all die too now
reads IGNORED, loudly, instead of silently passing.
"""
function _probe_deviation(moved, baseline)
    dev = 0.0
    for (m, b) in zip(moved, baseline)
        if isnan(m) || isnan(b)
            isequal(m, b) || return Inf
        else
            dev = max(dev, abs(m - b))
        end
    end
    return dev
end

"""
    _effectiveness_probe(contract, T, meta) -> Dict{Symbol,Any} | nothing

The probe keywords of one kind for the element-parameter sweep, shared by the
numeric sweep and the expression arm (design D10) so the two probe the same
element. The curated probe when `contract.probes` has one; without an
explicit probe, the kind's own curated example -- already the representative
element, and for elements with no construction-time sugar its stored
parameters are exactly the constructor keywords -- or `nothing` when the
example is not an `ElementSpec`. Then the `ELEMENT_PARAM_PROBE_OVERRIDES` (a
zero-argument function is evaluated HERE: an override whose value is an
element spec cannot be built where the table is, the contracts being included
before the elements), and every placement degree of freedom the probe does
not set: the misalignment CONVENTION is observable only with every DOF
nonzero (one rotation at a time cannot distinguish the composition orders --
U4-12, measured 0.0 at single offsets and 1.294e-4 at the full quad_mis_all
shape), and a probe that cannot show a declared alternative would report the
parameter ignored when it is only unasked. Central, so the example-derived
fallback probes are enriched identically to the curated ones.
"""
function _effectiveness_probe(contract::ElementParameterEffectivenessContract, T, meta)
    probe = if haskey(contract.probes, meta.kind)
        Dict{Symbol,Any}(pairs(contract.probes[meta.kind]))
    else
        # the example's measurement point: the example, or the 7def736 example of a kind plan step 8 moved
        ex = _example_measurement_point(meta.kind)
        ex isa ElementSpec ? Dict{Symbol,Any}(params(ex)) : nothing
    end
    probe === nothing && return nothing
    if haskey(ELEMENT_PARAM_PROBE_OVERRIDES, meta.kind)
        for (k, v) in pairs(ELEMENT_PARAM_PROBE_OVERRIDES[meta.kind])
            probe[k] = v isa Function ? v() : v
        end
    end
    if _element_probe_placement_supported(T)
        for (k, v) in pairs(_PLACEMENT_PROBE_DOF)
            haskey(probe, k) || (probe[k] = v)
        end
    end
    return probe
end

"""
    _expression_arm_layout(current, moved) -> (index, knob_value, moved_value) triples or a reason

Where the expression arm places its knobs for one parameter: a floating-point
scalar takes one knob; a tuple takes one knob per entry the move changes
(every entry under the sweep's tuple rule, the two transverse ones under the
strong beam's coupled `angle` move), the others staying numbers. A Symbol
names why there is no layout: `:move_changes_nothing` when the tuple move
leaves every entry as it is, `:move_not_a_float_or_float_tuple` when the pair
is not a floating-point scalar or a tuple of them; the arm records it as the
parameter's inapplicability reason.
"""
function _expression_arm_layout(current, moved)
    if current isa AbstractFloat && moved isa Real
        return [(1, Float64(current), Float64(moved))]
    end
    if current isa Tuple && moved isa Tuple && length(current) == length(moved) &&
       all(v -> v isa AbstractFloat, current) && all(v -> v isa Real, moved)
        layout = [(i, Float64(current[i]), Float64(moved[i]))
                  for i in eachindex(current) if moved[i] != current[i]]
        return isempty(layout) ? :move_changes_nothing : layout
    end
    return :move_not_a_float_or_float_tuple
end

# A refusal is BY NAME when its message says "knob expression", names the
# parameter it refuses (the probe's key as a whole word: `beta`, `angle[3]`,
# "when angle is a knob expression") and names a remedy: the flexible form,
# `knob_value`, or another parameter to carry the knob. The generic
# eager-conversion error of `(::Type{<:Number})(::AbstractKnobExpression)`
# (Knobs.jl) says "knob expression" and offers two remedies but names no
# parameter: it is what a site never widened throws, so it is UNNAMED here
# whatever else it carries, and the arm fails on it (stage 2 review of unit C,
# finding 1: before this rule a reverted site counted as refused by name).
const _EXPRESSION_GENERIC_REFUSAL = "cannot be converted to a number eagerly"
function _expression_refusal_named(msg::AbstractString, key::Symbol)
    occursin("knob expression", msg) || return false
    occursin(_EXPRESSION_GENERIC_REFUSAL, msg) && return false
    occursin(Regex("(?<![A-Za-z0-9_])" * string(key) * "(?![A-Za-z0-9_])"), msg) || return false
    return occursin("ElementSpec{", msg) || occursin("knob_value", msg) || occursin("instead", msg) ||
           occursin("flexible form", msg)
end

"""
    _element_expression_arm(contract, u) -> NamedTuple

The expression arm of the element-parameter sweep (design D10,
`docs/design/machine_description.md`): for every kind with a friendly
constructor and every probe parameter the constructor accepts whose value is
a floating-point scalar or a tuple of them, the spec built with knob
references in place of the numbers (fresh knobs under
`md2c_effect.<kind>.<parameter>`, holding the same values) must compile to
the same runtime as the spec built with the numbers -- the tracked probe
vector bitwise equal, the runtime objects `==` where they are isbits and the
kind claims no RNG stream -- and a knob move by the sweep's own perturbation
rule (`_perturb_candidates_or_reason`; the coupled overrides of
`_perturb_coupled_overrides` honoured, so a voltage-built RF cavity's
`strength` and `gamma0` move through the strength spelling) must change the
recompiled runtime. A constructor that refuses
the expression is recorded with its message, by name when the message says
"knob expression", names the parameter and names a remedy. A parameter the constructor accepted
and then dropped (the runtime unchanged after the move) is a FAILURE named by
kind and parameter; so is a kind with a constructor whose every candidate was
refused without the name and the remedy. Integers, flags, Symbols, rule
objects, matrices and sub-specs are listed as inapplicable with the reason, as
are the sweep's `inactive` and carried parameters and a move every candidate
of which the compile refused. Every knob the arm declares is forgotten before
it returns, whatever happens.
"""
function _element_expression_arm(contract::ElementParameterEffectivenessContract, u)
    checked = String[]
    refused = Pair{String,String}[]
    unnamed = String[]
    inapplicable = Pair{String,Symbol}[]
    failures = String[]
    without_constructor = Symbol[]
    kinds_checked = Symbol[]
    kinds_refused_only = Symbol[]
    kinds_without_candidates = Symbol[]
    declared = Symbol[]
    try
        for T in registered_element_specs()
            meta = _element_meta_or_nothing(T)
            meta === nothing && continue
            ctor = meta.friendly_constructor
            if ctor === nothing
                push!(without_constructor, meta.kind)
                continue
            end
            probe = _effectiveness_probe(contract, T, meta)
            probe === nothing && continue
            schema = parameter_schema(T)
            baseline = nothing
            n_checked = 0
            n_named = 0
            n_unnamed = 0
            for key in sort!(collect(keys(probe)))
                name = "$(meta.kind).$(key)"
                current = probe[key]
                if haskey(CARRIED_ELEMENT_PARAMS, key)
                    push!(inapplicable, name => :carried)
                    continue
                elseif haskey(contract.inactive, (meta.kind, key))
                    push!(inapplicable, name => :inactive)
                    continue
                elseif current isa Bool || current isa Integer
                    push!(inapplicable, name => :integer_or_flag)
                    continue
                elseif !(current isa AbstractFloat || (current isa Tuple && !isempty(current) &&
                                                       all(v -> v isa AbstractFloat, current)))
                    push!(inapplicable, name => :not_a_float_or_float_tuple)
                    continue
                end
                pmeta = get(schema, key, nothing)
                coupled = _perturb_coupled_overrides(meta.kind, key, probe)
                candidates = coupled === nothing ? _perturb_candidates_or_reason(key, current, pmeta) : coupled
                if candidates isa Symbol
                    push!(inapplicable, name => candidates)
                    continue
                end
                # Each candidate move as Dict(key => moved): the plain rule moves
                # one key, a coupled override may move several.
                moves = [c isa Dict{Symbol,Any} ? c : Dict{Symbol,Any}(key => c) for c in candidates]
                if baseline === nothing
                    baseline = try
                        _element_metadata_probe(ctor(; probe...), u)
                    catch err
                        :threw   # the numeric sweep reports the broken kind
                    end
                end
                if baseline === :threw
                    push!(inapplicable, name => :baseline_threw)
                    continue
                end
                outcome = _expression_arm_case(T, ctor, probe, meta.kind, key, moves, baseline, u, declared)
                if outcome[1] === :checked
                    push!(checked, name)
                    n_checked += 1
                elseif outcome[1] === :refused
                    push!(refused, name => outcome[2])
                    if _expression_refusal_named(outcome[2], key)
                        n_named += 1
                    else
                        push!(unnamed, name)
                        n_unnamed += 1
                    end
                elseif outcome[1] === :failed
                    push!(failures, name * ": " * outcome[2])
                else
                    push!(inapplicable, name => outcome[2])
                end
            end
            if n_checked > 0
                push!(kinds_checked, meta.kind)
            elseif n_unnamed > 0
                push!(failures, "$(meta.kind): no parameter could be checked with a knob expression and " *
                                "$(n_unnamed) refusal(s) do not name the knob expression and a remedy")
            elseif n_named > 0
                push!(kinds_refused_only, meta.kind)
            else
                push!(kinds_without_candidates, meta.kind)
            end
        end
    finally
        for path in declared
            _forget_knob!(path)
        end
    end
    return (; checked, refused, unnamed, inapplicable, failures, without_constructor,
              kinds_checked, kinds_refused_only, kinds_without_candidates)
end

# One (kind, parameter) case of the expression arm: the knobs declared (their
# paths appended to `declared` for the caller's cleanup), the spec built with
# the references, the equality against `baseline`, then the move. Returns a
# tagged tuple: `(:checked,)`, `(:refused, message)`, `(:failed, message)` or
# `(:inapplicable, reason)`.
function _expression_arm_case(T, ctor, probe, kind::Symbol, key::Symbol, moves, baseline, u, declared)
    # The knob layout follows the FIRST move; every move must fit it (a coupled
    # override moves the same keys each time).
    layouts = Dict{Symbol,Vector{Tuple{Int,Float64,Float64}}}()
    for (k, moved) in moves[1]
        layout = _expression_arm_layout(probe[k], moved)
        layout isa Symbol && return (:inapplicable, layout)
        layouts[k] = layout
    end
    kw = copy(probe)
    for (k, layout) in layouts
        current = probe[k]
        if current isa AbstractFloat
            path = Symbol("md2c_effect.$(kind).$(k)")
            _knob_define!(path, layout[1][2])
            push!(declared, path)
            kw[k] = KnobRef(path)
        else
            refs = Dict{Int,KnobRef}()
            for (i, value, _) in layout
                path = Symbol("md2c_effect.$(kind).$(k)_$(i)")
                _knob_define!(path, value)
                push!(declared, path)
                refs[i] = KnobRef(path)
            end
            kw[k] = ntuple(i -> haskey(refs, i) ? refs[i] : current[i], length(current))
        end
    end
    spec_b = try
        ctor(; kw...)
    catch err
        return (:refused, first(split(sprint(showerror, err), '\n')))
    end
    moved_b = try
        _element_metadata_probe(spec_b, u)
    catch err
        return (:failed, "the constructor accepted the knob expression but the compile or the map threw at " *
                         "the knob's current value: " * first(split(sprint(showerror, err), '\n')))
    end
    isequal(moved_b, baseline) || return (:failed,
        "built with a knob expression holding the probe's value, the compiled element tracks differently " *
        "from the numeric one (max |diff| $(_probe_deviation(moved_b, baseline)))")
    if !_requires_tracking_task(T) && !haskey(parameter_schema(T), :rng_id)
        ra = compile_runtime(ctor(; probe...))
        rb = compile_runtime(spec_b)
        isbits(ra) && !(ra == rb) && return (:failed,
            "the isbits runtime objects differ although the tracked probe agrees")
    end
    # The move: every candidate in turn, the first the compile accepts decides.
    for move in moves
        for (k, moved) in move
            layout = get(layouts, k, nothing)
            layout === nothing && continue
            for (i, _, _) in layout
                path = probe[k] isa AbstractFloat ? Symbol("md2c_effect.$(kind).$(k)") :
                                                    Symbol("md2c_effect.$(kind).$(k)_$(i)")
                set_knob!(path, probe[k] isa AbstractFloat ? Float64(moved) : Float64(moved[i]))
            end
        end
        after = try
            _element_metadata_probe(spec_b, u)
        catch err
            nothing
        end
        after === nothing && continue
        isequal(after, baseline) && return (:failed,
            "the knob move left the compiled element unchanged: the constructor accepted the knob " *
            "expression and the element never read it")
        return (:checked,)
    end
    return (:inapplicable, :every_move_refused_at_compile)
end

validate(contract::ElementParameterEffectivenessContract; kwargs...) =
    _validate_element_parameter_effectiveness(contract; kwargs...)

# The body: the sweep builds every kind through its friendly
# constructor, the stored kernel `:thin_strong_beam` through its internal
# builder, and compiles it alone (`compile_runtime`; the kernel is refused only
# as a standalone element in a line or a task, `_refuse_stored_kernel`).
function _validate_element_parameter_effectiveness(contract::ElementParameterEffectivenessContract; kwargs...)
    _reject_unknown_validate_kwargs(contract, kwargs)
    u = (2.3e-3, 4.1e-4, -1.7e-3, -3.2e-4, 1.5e-3, 9.0e-4)
    ignored = String[]
    broken = String[]
    checked = 0
    skipped = Symbol[]
    # Every parameter this contract does NOT decide has to be visible
    # (2026-08-05_b audit, U4-2). Of 501 declared parameters, 353 were checked,
    # 36 were documented-inactive, and 112 were dropped by the two `continue`s
    # below without being counted anywhere -- while the success message read
    # "every declared element parameter reached the map (353 checked, 0 kinds
    # without a probe)", which a reader takes for completeness. That is the
    # AGENTS.md rule "do not report an unrun check as passed", in the file whose
    # job is to enforce it.
    unperturbable_reasons = Dict{String,Symbol}()   # pair => why no perturbation could be formed (F-111)
    rejected_reasons = Dict{String,String}()        # pair => "constructor: ..." or "compile_or_map: ..." (F-111)
    deviations = Dict{String,Float64}()             # pair => the largest movement an accepted candidate made (F-112)
    carried = String[]         # carried by every kind, consumed by none (see CARRIED_ELEMENT_PARAMS)
    exemptions_seen = Set{Tuple{Symbol,Symbol}}()   # U4-17: which `inactive` entries applied
    key_baselines = String[]   # the kind.key pairs proved from a per-key baseline (`_effectiveness_key_baseline`)
    tune_effectiveness = nothing
    for T in registered_element_specs()
        meta = _element_meta_or_nothing(T)
        meta === nothing && continue
        ctor = meta.friendly_constructor
        if ctor === nothing
            push!(skipped, meta.kind)
            continue
        end
        probe = _effectiveness_probe(contract, T, meta)
        if probe === nothing
            push!(skipped, meta.kind)
            continue
        end
        baseline = try
            _element_metadata_probe(ctor(; probe...), u)
        catch err
            # A throwing baseline is a BROKEN kind, not an unprobeable one:
            # silently skipping it converted a defect on the probe path into
            # lost coverage under a passing report, guarded only by the
            # zero-headroom skipped-count pin (2026-08-05 audit, U3-7).
            push!(broken, "$(meta.kind): $(sprint(showerror, err))")
            continue
        end
        for (key, pmeta) in pairs(parameter_schema(T))
            pmeta isa ParamMeta || continue
            # Record which exemptions were consulted, so a stale one can be
            # reported (2026-08-05_b audit, U4-17). An exemption for a
            # (kind, parameter) pair that no longer exists excuses nothing and
            # nobody notices; worse, an exemption whose parameter later becomes
            # genuinely ignored keeps excusing it forever, silently, which is
            # the direction that matters.
            # Kind-independent exemptions first: a per-kind `inactive` entry for
            # one of these would never be consulted and would then read as
            # stale (see `CARRIED_ELEMENT_PARAMS`).
            if haskey(CARRIED_ELEMENT_PARAMS, key)
                push!(carried, "$(meta.kind).$(key)")
                continue
            end
            if haskey(contract.inactive, (meta.kind, key))
                push!(exemptions_seen, (meta.kind, key))
                continue
            end
            # Stateful source options need their actual task consumer, with a
            # probe that covers every plane and observes the initialization receipt.
            # The ordinary optics probe deliberately carries placement parameters,
            # which this variant rejects rather than silently sampling another frame.
            if meta.kind === :linear6d && key in (:particle_tunes, :rng_id)
                if tune_effectiveness === nothing
                    tune_effectiveness = _particle_tune_effectiveness(CPUThreadsBackend)
                end
                if tune_effectiveness.passed
                    checked += 1
                    deviations["$(meta.kind).$(key)"] = tune_effectiveness.metrics[key]
                else
                    push!(broken, "$(meta.kind).$(key): $(tune_effectiveness.message)")
                end
                continue
            end
            # The raw default, INCLUDING `nothing`. Substituting 0.0 here threw
            # away the only type information a `nothing`-defaulted parameter
            # has, sending `curved` down the Real branch to `InexactError:
            # Bool(0.13)` (U4-3). `_perturb_candidates` handles `nothing` by
            # offering the shapes an element parameter takes.
            # A per-key baseline (plan step 8, the owner's answer 10 (iii); `_effectiveness_key_baseline`): the key
            # is proved from a working point of its own, the probe with the key's overrides merged, the baseline
            # map and every candidate taken there; `nothing` keeps the kind's probe and baseline.
            key_over = _effectiveness_key_baseline(meta.kind, key, probe)
            key_probe = key_over === nothing ? probe : _probe_merge(probe, key_over)
            key_over === nothing || push!(key_baselines, "$(meta.kind).$(key)")
            current = get(key_probe, key, pmeta.default)
            coupled = _perturb_coupled_overrides(meta.kind, key, key_probe)
            candidates = coupled === nothing ?
                _perturb_candidates_or_reason(key, current, pmeta) : coupled
            if candidates isa Symbol
                unperturbable_reasons["$(meta.kind).$(key)"] = candidates
                continue
            end
            # The question is "does this parameter reach the map AT ALL", so
            # every valid alternative gets a turn and the largest movement wins.
            # Taking only the first accepted candidate answers a narrower
            # question and gets it wrong: `drift`'s probe has `h = 0.05`, so
            # `curved = true` is what the frame already chose and moves nothing,
            # while `curved = false` -- the value audit F17 was about -- moves
            # the map. "A rejected value is consumed by definition" was the old
            # reasoning for skipping outright, and it is wrong for a
            # perturbation that is unphysical rather than invalid, so the
            # constructor arbitrates validity and the map arbitrates effect
            # (2026-08-05_b audit, U4-3). EVERY candidate runs: the loop used
            # to break at the first movement above `atol`, i.e. at the first
            # bit, which credited a 4e8 Hz frequency on +0.13 Hz before x1.37
            # was tried (F-112). Construction and compile-or-track are judged
            # apart, so a refusal is named by its stage (F-111).
            # The per-key baseline's map, so the deviation is the key's alone (a baseline that throws is the key's
            # rejection, named by its stage).
            key_baseline = key_over === nothing ? baseline : try
                _element_metadata_probe(ctor(; key_probe...), u)
            catch err
                "baseline: " * first(split(sprint(showerror, err), '\n'))
            end
            if key_baseline isa String
                rejected_reasons["$(meta.kind).$(key)"] = key_baseline
                continue
            end
            accepted = false
            deviation = 0.0
            refusals = String[]
            for candidate in candidates
                override = candidate isa Dict{Symbol,Any} ?
                    candidate : Dict{Symbol,Any}(key => candidate)
                spec = try
                    ctor(; _probe_merge(key_probe, override)...)
                catch err
                    push!(refusals, "constructor: " * first(split(sprint(showerror, err), '\n')))
                    nothing
                end
                spec === nothing && continue
                moved = try
                    _element_metadata_probe(spec, u)
                catch err
                    push!(refusals, "compile_or_map: " * first(split(sprint(showerror, err), '\n')))
                    nothing
                end
                moved === nothing && continue
                accepted = true
                deviation = max(deviation, _probe_deviation(moved, key_baseline))
            end
            if !accepted
                downstream = findfirst(startswith("compile_or_map:"), refusals)
                rejected_reasons["$(meta.kind).$(key)"] =
                    downstream === nothing ? first(refusals) : refusals[downstream]
                continue
            end
            checked += 1
            deviations["$(meta.kind).$(key)"] = deviation
            deviation <= contract.atol && push!(ignored, "$(meta.kind).$(key)")
        end
    end
    # An exemption naming a pair the sweep never reaches is stale: the kind or
    # the parameter is gone, or a probe change moved it out of range, and the
    # entry now documents something that does not exist (U4-17).
    stale_exemptions = sort!([string(k, ".", p) for (k, p) in keys(contract.inactive)
                              if !((k, p) in exemptions_seen)])
    # Weak evidence (F-112): checked, but on a movement below the floor, where
    # the sweep cannot tell physics from roundoff by size alone. Listed and
    # named, never silently credited; the verdict stays `atol`.
    weak = Dict{String,Float64}(name => d for (name, d) in deviations
                                if contract.atol < d < contract.weak_evidence_floor)
    unperturbable_names = sort!(collect(keys(unperturbable_reasons)))
    rejected_names = sort!(collect(keys(rejected_reasons)))
    undeclared = sort!([name for (name, why) in unperturbable_reasons
                        if why === :undeclared_alternatives])
    # The expression arm (design D10): its metrics under their own keys, so the
    # numeric sweep's counts and the suite's ratchets on them are untouched.
    arm = _element_expression_arm(contract, u)
    metrics = Dict{Symbol,Any}(:checked => checked, :ignored => length(ignored),
                               :expression_checked => length(arm.checked),
                               :expression_checked_names => arm.checked,
                               :expression_refused => arm.refused,
                               :expression_refused_unnamed => arm.unnamed,
                               :expression_inapplicable => arm.inapplicable,
                               :expression_failures => arm.failures,
                               :expression_kinds_checked => arm.kinds_checked,
                               :expression_kinds_refused_only => arm.kinds_refused_only,
                               :expression_kinds_without_candidates => arm.kinds_without_candidates,
                               :expression_kinds_without_constructor => arm.without_constructor,
                               :skipped_kinds => length(skipped),
                               :broken_kinds => length(broken),
                               :unperturbable => length(unperturbable_names),
                               :rejected => length(rejected_names),
                               :carried => length(carried),
                               :undecided => length(unperturbable_names) + length(rejected_names),
                               :unperturbable_names => unperturbable_names,
                               :unperturbable_reasons => unperturbable_reasons,
                               :undeclared_alternatives => undeclared,
                               :rejected_names => rejected_names,
                               :rejected_reasons => rejected_reasons,
                               :deviations => deviations,
                               :key_baselines => sort!(key_baselines),
                               :weak_evidence_floor => contract.weak_evidence_floor,
                               :weak_evidence => weak,
                               :weak_evidence_count => length(weak),
                               :exemptions_declared => length(contract.inactive),
                               :exemptions_applied => length(exemptions_seen),
                               :stale_exemptions => length(stale_exemptions))
    isempty(broken) || return ContractResult(false,
        "probe baselines threw (a broken kind, not a missing probe): " *
        join(sort(broken), "; "); metrics=metrics)
    isempty(stale_exemptions) || return ContractResult(false,
        "declared inactive but never reached by the sweep (stale exemptions -- the " *
        "kind or parameter is gone, or a probe change moved it out of range): " *
        join(stale_exemptions, ", "); metrics=metrics)
    isempty(arm.failures) || return ContractResult(false,
        "expression arm (design D10): " * join(arm.failures, "; "); metrics=metrics)
    isempty(ignored) && return ContractResult(true,
        "every parameter this contract could decide reached the map " *
        "($(checked) checked, $(length(skipped)) kinds without a probe); " *
        "undecided and NOT verified: " *
        _effectiveness_undecided_summary(unperturbable_reasons, rejected_reasons) *
        (isempty(weak) ? "" :
         "; $(length(weak)) checked on weak evidence (largest movement below " *
         "$(contract.weak_evidence_floor)): " * join(sort!(collect(keys(weak))), ", ")) *
        "; expression arm: $(length(arm.checked)) parameters built with a knob expression compile " *
        "equal to their numeric twin and move with the knob, $(length(arm.refused)) refused by the " *
        "constructor ($(length(arm.unnamed)) without the name and the remedy)";
        metrics=metrics)
    return ContractResult(false,
        "declared but not consumed: " * join(sort(ignored), ", "); metrics=metrics)
end

"""
    _effectiveness_undecided_summary(unperturbable_reasons, rejected_reasons) -> String

The two undecided buckets of the element-parameter sweep by REASON and by
name (2026-10-18 audit, F-111): the tracking-method declarations as a count
(one per kind, structural), every other unperturbable group by name, and the
refusals split by the stage that refused -- so a reader of the pass message
can tell a declaration from an enum nobody declared, and a constructor's
refusal from a value the constructor accepted and the map died on.
"""
function _effectiveness_undecided_summary(unperturbable_reasons, rejected_reasons)
    by_reason = Dict{Symbol,Vector{String}}()
    for (name, why) in unperturbable_reasons
        push!(get!(Vector{String}, by_reason, why), name)
    end
    parts = String[]
    n_tracking = length(get(by_reason, :tracking_method, String[]))
    n_tracking == 0 || push!(parts, "$(n_tracking) tracking_method declarations")
    for (why, label) in ((:undeclared_alternatives, "Symbol parameters with undeclared alternatives"),
                         (:rule_or_object_tuple, "tuples of rule objects"),
                         (:no_candidate_for_type, "values of a type the sweep cannot vary"))
        names = sort(get(by_reason, why, String[]))
        isempty(names) || push!(parts, "$(length(names)) $(label): " * join(names, ", "))
    end
    by_constructor = count(startswith("constructor:"), values(rejected_reasons))
    downstream = sort!([name for (name, why) in rejected_reasons
                        if !startswith(why, "constructor:")])
    return "$(length(unperturbable_reasons)) with no formable perturbation (" *
           join(parts, "; ") * "), $(length(rejected_reasons)) whose every candidate " *
           "was refused ($(by_constructor) by the constructor" *
           (isempty(downstream) ? "" :
            "; $(length(downstream)) accepted at construction and failing at compile or in the map: " *
            join(downstream, ", ")) * ")"
end

# ---------------------------------------------------------------------------
# Solver option effectiveness
# ---------------------------------------------------------------------------

"""
Base keywords per solver, chosen so conditional options sit in a configuration
where they can act: `grid_extent_sigma` needs `grid_extent = :sigma`, the
Green cache's ratio needs `green_cache = true` (the default), and every slicing
option needs more than one slice.
"""
_default_solver_option_probes() = Dict{Symbol,Any}(
    :GaussianPoissonSolver => (
        slicing=LongitudinalSlicing(nslices=3, method=:normal_quantile),),
    :PICPoissonSolver => (
        grid=(24, 24), green_cache=true, grid_extent=:sigma,
        slicing=LongitudinalSlicing(nslices=3, method=:normal_quantile)),
    # No `grid_extent = :sigma` here: the hybrid rejects it outright, since it
    # sizes its own box. The PIC probe keeps it so `grid_extent_sigma` can act.
    :GaussianPICPoissonSolver => (
        grid=(24, 24), green_cache=true, deposit_method=:TSC,
        slicing=LongitudinalSlicing(nslices=3, method=:normal_quantile)),
    :SpectralPoissonSolver => (
        grid=(24, 24),
        slicing=LongitudinalSlicing(nslices=3, method=:normal_quantile)),
)

"""
A valid non-default value for each declared solver option.

There is no generic perturbation for a solver option the way there is for a
numeric element parameter: most are `Symbol` enumerations whose alternatives are
constrained by the constructor. The table is explicit for that reason, and the
contract **fails** when an option has neither an entry here nor a stated reason
in `DEFAULT_INACTIVE_SOLVER_OPTIONS`, so it cannot silently fall behind the
schema.
"""
_pic_family_alternatives() = Dict{Symbol,Any}(
    :kbb1 => 2.0e-8, :kbb2 => 2.0e-8, :luminosity_scale => 3.0e7,
    :grid => (32, 32),
    :deposit_method => :TSC,
    :green_type => :standard,
    :green_cache => false,
    :field_derivative => :fourth,
    :slice_interpolation => :quadratic,
    # A NamedTuple alternative carries a companion setting: `:source_slice` sizes
    # its mesh from `_pic_union_bounds`, which applies no extent estimator, so it
    # now rejects the probe's `grid_extent = :sigma` instead of dropping it
    # silently. The companion is applied to the *baseline* too, so the check still
    # isolates `interaction_grid`.
    :interaction_grid => (interaction_grid=:source_slice, grid_extent=:extrema),
    :grid_extent => :extrema,
    :grid_extent_sigma => 4.0,
    :min_transverse_extent => (2.0e-3, 2.0e-3),
    :grid_quantize => 0.125,
    :green_cache_min_ratio => 0.9,
    :green_cache_growth => 0.6,
    :longitudinal_kick => false,
    :batch_mode => :sequential,
    :cuda_async => false,
    :cuda_batch_fft => false,
    :cuda_wavefront_fft => false,
    :cuda_indexed_wavefront => false,
    :luminosity_grid => (32, 32),
    :luminosity_deposit_method => :TSC,
    :luminosity_schedule => EveryNSteps(step=2),
    :slicing => LongitudinalSlicing(nslices=4, method=:equal_count),
    :slicing1 => LongitudinalSlicing(nslices=5, method=:equal_width),
    :slicing2 => LongitudinalSlicing(nslices=5, method=:equal_width),
    :backend_configurations => (CUDAPICLaunchConfig(kick_threads=64),),
)

_default_solver_option_alternatives() = Dict{Symbol,Any}(
    :GaussianPoissonSolver => Dict{Symbol,Any}(
        :kbb1 => 2.0e-8, :kbb2 => 2.0e-8, :luminosity_scale => 3.0e7,
        :slicing => LongitudinalSlicing(nslices=4, method=:equal_count),
        :slicing1 => LongitudinalSlicing(nslices=5, method=:equal_width),
        :slicing2 => LongitudinalSlicing(nslices=5, method=:equal_width),
        :min_sigma => 1.0e-3,
        :gaussian_when_luminosity => 1,
        :ignore_centroid1 => true, :ignore_centroid2 => true,
        :longitudinal_kick => false,
        :virtual_drift => :chromatic,
        :include_sigma_xy => true,
        :batch_mode => :sequential,
        # Reporting-only on this solver (2026-08-19): the two-turn probe sees
        # the step-2 schedule as [value, NaN] against the baseline's
        # [value, value] -- moved by isequal, exactly the PIC/spectral shape.
        :luminosity_schedule => EveryNSteps(step=2),
    ),
    :PICPoissonSolver => _pic_family_alternatives(),
    :GaussianPICPoissonSolver => merge(_pic_family_alternatives(), Dict{Symbol,Any}(
        :margin_sigma => 2.0, :neutralize => false, :coupling_tol => 0.0,
        # The probe sets :TSC (the docstring recommends it for the hybrid), so
        # these alternatives have to move away from the probe, not from the
        # schema default -- luminosity_deposit_method inherits deposit_method,
        # so :TSC would have resolved to the probe's own value.
        :deposit_method => :CIC,
        :luminosity_deposit_method => :CIC,
    )),
    :SpectralPoissonSolver => Dict{Symbol,Any}(
        :kbb1 => 2.0e-8, :kbb2 => 2.0e-8, :luminosity_scale => 3.0e7,
        :grid => (32, 32),
        :domain_factor => 8.0,
        :min_domain_halfwidth => 2.0e-3,
        :method => :grid_free,
        :longitudinal_kick => false,
        # One keyword across the solvers (2026-09-04): the CPU 6D pair loop
        # reads it, and the two schedules must agree EXACTLY -- this contract
        # compares execution options with `!=` on coordinates and `isequal` on
        # luminosity, which is why the spectral fold is by collision position
        # on both routes.
        :batch_mode => :sequential,
        :field_precision => :single,
        :luminosity_schedule => EveryNSteps(step=2),
        :slicing => LongitudinalSlicing(nslices=4, method=:equal_count),
        :slicing1 => LongitudinalSlicing(nslices=5, method=:equal_width),
        :slicing2 => LongitudinalSlicing(nslices=5, method=:equal_width),
    ),
)

"""
`(solver, option)` pairs that cannot be judged by this contract, each with the
reason. Being listed here is a claim that the option is covered elsewhere or has
no observable this contract can form -- not that it is inert.
"""
const DEFAULT_INACTIVE_SOLVER_OPTIONS = Dict{Tuple{Symbol,Symbol},String}(
    (:SpectralPoissonSolver, :field_precision) =>
        "CUDA field-solve precision; the CPU path is always double, and CPU/CUDA parity covers it",
    # Both are rejected outright by the hybrid with a message naming the
    # supported paths, which is the correct handling of an unsupported request
    # and leaves nothing for this contract to observe.
    (:GaussianPICPoissonSolver, :interaction_grid) =>
        "GaussianPICPoissonSolver throws for :source_slice and :node; only the CPU PIC path implements them",
    (:GaussianPICPoissonSolver, :slice_interpolation) =>
        "GaussianPICPoissonSolver throws for :quadratic; only the CPU PIC path implements it",
    # Read by the plain PIC CUDA routes only; the hybrid picks its route from
    # batch_mode and cuda_indexed_wavefront and now rejects the rest rather than
    # dropping them, so there is nothing left for this contract to observe.
    (:GaussianPICPoissonSolver, :cuda_async) =>
        "the CUDA GaussianPIC route is chosen by batch_mode and cuda_indexed_wavefront; it rejects a non-default value",
    (:GaussianPICPoissonSolver, :cuda_batch_fft) =>
        "the CUDA GaussianPIC route is chosen by batch_mode and cuda_indexed_wavefront; it rejects a non-default value",
    (:GaussianPICPoissonSolver, :cuda_wavefront_fft) =>
        "the CUDA GaussianPIC route is chosen by batch_mode and cuda_indexed_wavefront; it rejects a non-default value",
    (:GaussianPICPoissonSolver, :grid_extent) =>
        "GaussianPICPoissonSolver sizes its box from margin_sigma and now throws rather than dropping a non-default estimator",
    (:GaussianPICPoissonSolver, :grid_extent_sigma) =>
        "half-width of an estimator GaussianPICPoissonSolver does not use; rejected with grid_extent itself",
    # The ratio steers when a cached Green entry is rebuilt: its effect is on the
    # cache's hit/miss/rebuild history across collisions, which this one-turn
    # probe cannot see. The suite varies it and asserts the history and the
    # result move on every interaction grid ("green_cache_min_ratio reaches its
    # consumer on every interaction grid", test/suite/strong_strong.jl; plan step
    # 5's review, lead R1-5: the consistency contract named here before compares
    # two runs of the SAME ratio).
    (:PICPoissonSolver, :green_cache_min_ratio) =>
        "steers Green-cache rebuild decisions across collisions; the suite's testset \"green_cache_min_ratio reaches its consumer on every interaction grid\" varies it",
    (:GaussianPICPoissonSolver, :green_cache_min_ratio) =>
        "steers Green-cache rebuild decisions across collisions; the suite's testset \"green_cache_min_ratio reaches its consumer on every interaction grid\" varies it (the hybrid shares PIC's cache)",
)

"""
    SolverOptionEffectivenessContract(; n_particles=256, probes=..., alternatives=...,
                                      inactive=..., cuda_threads=64)

Check that every declared strong-strong solver option reaches a runtime
consumer — the solver-level analogue of
[`ElementParameterEffectivenessContract`](@ref).

For each solver and each option in its `solver_option_schema`, the option is set
to a declared non-default value and one collision is run against a baseline:

- **Physics and numerical categories** (`:physics`, `:numerical`,
  `:physics_override`, `:accuracy_performance`, `:diagnostic`) must change the
  observable — the six coordinate arrays of both beams *or* the returned
  luminosity. Luminosity is part of the observable because
  `gaussian_when_luminosity`, `luminosity_grid` and `luminosity_deposit_method`
  are meant to move it and nothing else.
- **Execution categories** (`:execution`, `:performance`) must *not* change the
  observable — that is what makes them execution choices — but must appear in an
  execution receipt named by the option's declared `consumer`.

The execution half is the part that matters. `GaussianPICPoissonSolver`
discarded every `CUDAPICLaunchConfig` and the inherited policy thread count
while `configuration_report` called them resolved, because the installer tested
`isa` against a solver that *composes* `PICPoissonSolver` rather than subtyping
it; and a CUDA-only `batch_mode` on the soft-Gaussian solver was inactive on CPU
with no warning anywhere (that one is now HONORED on CPU rather than merely
warned about — the soft-Gaussian collide batches on both backends, and this
contract's CPU half is what certifies it). Neither is visible to a coordinate
comparison, and
`validate_configuration_metadata()` passed throughout — it checks that a
consumer is named, not that it runs.

An option with neither an alternative nor a stated reason **fails** the
contract, so the tables cannot fall behind the schema.

Options are checked on CUDA when the device is the only backend that reads
them, and ALSO when both backends read them and the option is an execution or
performance choice — otherwise an option that gains a CPU consumer silently
stops being checked on the device, which is how `GaussianPoissonSolver.batch_mode`
would have left the device half the day the CPU route learned to read it. If no
device is visible the contract returns `status=:skipped` rather than reporting
an unrun check as passed -- after the stale-exemption tripwire, which runs on
every process: an `inactive` row naming a `(solver, option)` the sweep never
reaches FAILS the contract with or without a device (until the 2026-10-20 fix
batch the tripwire sat after the CUDA half, so CI, which has no GPU, never
ran it; 2026-10-18 audit, F-108).

The CUDA launch surfaces are checked with every launch family requested at
`cuda_threads` under a policy of `_SOLVER_CONTRACT_CUDA_POLICY_THREADS`
threads; the two must differ, or an override the consumer dropped would read
exactly the inherited count (the public-configuration contract's F-10), and
the contract refuses a `cuda_threads` equal to it.

Three guards of the 2026-10-22 fix batch (2026-10-18 audit, F-109, F-110,
F-113), each judged on every process before any device runs. A declared
alternative equal to the value the BASELINE solver actually carries -- the
probe's own value, or the schema default the probe leaves in place, read off
`solver_configuration` of the very baseline that half compares against, the
device probe for a CUDA-only option -- FAILS by name: the sweep would compare
the solver against itself (the guard used to read the probe's value only, so a
default the probe did not set was never consulted and `batch_mode =>
:wavefront` counted as checked). An execution or performance option whose
declared consumer is `:solver_runtime`, the dump of the solver under test,
FAILS by name unless an `inactive` row covers it: the dump proves storage,
not consumption, and the matcher no longer reads a requested value back out
of it. The device half's comparator is NaN-aware (`_solver_contract_spread`:
both-NaN unchanged, NaN against finite a definite change) and a baseline whose
two calibration runs disagree on a NaN slot fails the solver instead of
calibrating an infinite floor.
"""
Base.@kwdef struct SolverOptionEffectivenessContract <: AbstractImplementationContract
    n_particles::Int = 256
    seed::UInt64 = UInt64(123456789)
    probes::Dict{Symbol,Any} = _default_solver_option_probes()
    alternatives::Dict{Symbol,Any} = _default_solver_option_alternatives()
    inactive::Dict{Tuple{Symbol,Symbol},String} = DEFAULT_INACTIVE_SOLVER_OPTIONS
    cuda_threads::Int = 64
end

"""
The generic CUDA thread count of the policies `SolverOptionEffectivenessContract`
installs for its device runs: the fallback every launch family inherits when
no `CUDAPICLaunchConfig` override reaches it, so the contract's `cuda_threads`
(the override it requests) must differ from it.
"""
const _SOLVER_CONTRACT_CUDA_POLICY_THREADS = 256

description(::Type{SolverOptionEffectivenessContract}) =
    "Checks that every declared strong-strong solver option reaches a runtime consumer."

"""
Concrete Poisson solvers the option sweep iterates.

DERIVED, not listed (2026-08-05_b audit, U4-7). This was a four-element
hand-written tuple while the enumeration tripwire beside it guarded
`contract.probes` — two different sets. `probes ⊇ derived` does not imply
`swept ⊇ derived`, so the natural response to a firing tripwire (add a probe
entry) made the contract report `:passed` with its unchanged "68 on CPU, 10
CUDA-only options, 2 launch surfaces" while the new solver's schema was never
read once. Demonstrated with an injected Octopus-defined solver.

`_concrete_octopus_subtypes` recurses, which `subtypes` does not: a future
intermediate abstract solver type would otherwise hide every concrete leaf
beneath it, the same trap U12-3 fixed for execution policies.
"""
_solver_contract_types() = Tuple(_concrete_octopus_subtypes(AbstractPoissonSolver))

_solver_option_is_execution(meta) = meta.category in (:execution, :performance)

# A declared alternative is normally the bare non-default value. It may instead be
# a `NamedTuple` when that value is only legal alongside a companion setting --
# `interaction_grid = :source_slice` requires `grid_extent = :extrema`, because
# that mode applies no extent estimator and now rejects a non-default rather than
# ignoring it. The companion is folded into the option's baseline as well, so the
# comparison still isolates the option under test.
# A plain `Tuple` (`grid = (32, 32)`) is a value, not a settings bundle.
_solver_alternative_value(name::Symbol, alt) = alt isa NamedTuple ? getproperty(alt, name) : alt
_solver_alternative_companions(name::Symbol, alt) =
    alt isa NamedTuple ? Base.structdiff(alt, NamedTuple((name => nothing,))) : NamedTuple()

"""
Run two consecutive collisions and return `(coordinates, luminosities, receipts)`.

Two, not one, and through the `TrackingContext` method rather than the bare
`collide!`, because a single context-free collision cannot see two whole classes
of option. `luminosity_schedule` is evaluated against a context, and the
context-free path passes `nothing`, which means "every turn"; and the slice-pair
Green cache has nothing to reuse until a second collision, so
`green_cache_min_ratio` and `green_cache_growth` never bind. Both
looked like ignored options until the probe was fixed rather than the code.
"""
function _solver_contract_observable(solver, base1, base2, backend)
    beam1 = _strong_strong_contract_beam(base1, backend)
    beam2 = _strong_strong_contract_beam(base2, backend)
    audit = ExecutionAudit()
    luminosities = Float64[]
    with_execution_audit(audit) do
        base_ctx = TrackingContext()
        for turn in 0:1
            push!(luminosities,
                  Float64(collide!(solver, beam1, beam2, backend,
                                   with_turn(base_ctx, turn))))
        end
    end
    coords = vcat((Array(a) for a in coordinate_arrays(beam1.rep))...,
                  (Array(a) for a in coordinate_arrays(beam2.rep))...)
    return coords, luminosities, execution_receipts(audit)
end

"""
Largest relative difference between two observables, over coordinates and
luminosities together. Used instead of an exact comparison wherever float atomic
reordering makes bitwise equality unavailable.

NaN-aware, by `_probe_deviation`'s rule (U4-1): a slot where both sides are
NaN is unchanged, a NaN against a finite value is a definite change (`Inf`),
finite pairs compare relatively. Until the 2026-10-22 fix batch the coordinate
loop had no NaN handling, `max` propagated the NaN, and `NaN > floor` is
false, so an option that turned a coordinate into NaN passed the device half's
"must not move" and a NaN in a calibration baseline made the floor itself NaN
(2026-10-18 audit, F-110; measured `NaN false NaN` on the audit's repro).
"""
function _solver_contract_spread(a, b)
    worst = 0.0
    for (x, y) in zip(a[1], b[1])
        if isnan(x) || isnan(y)
            isequal(x, y) || return Inf
            continue
        end
        worst = max(worst, abs(x - y) / max(abs(x), abs(y), eps()))
    end
    for (x, y) in zip(a[2], b[2])
        if isnan(x) || isnan(y)
            isequal(x, y) || return Inf
            continue
        end
        worst = max(worst, abs(x - y) / max(abs(x), abs(y), eps()))
    end
    return worst
end

"""
    _solver_contract_cuda_floor(a, b) -> Float64 | nothing

The device half's noise floor from two runs of the same baseline: one hundred
times their repeat spread, floored at the tolerance the strong-strong
backend-consistency contracts already use for "the same result" across routes
(rtol = 1e-10), so self-calibration can only RAISE it if the hardware is
noisier than that. The CUDA grid solvers are not bitwise reproducible run to
run (float atomic deposition reorders), and the repository's own convention
-- "bit-parity (~1e-15)" with coordinate residuals ~1e-12 -- is that such a
difference is not a change; a genuine algorithmic difference sits seven or
more orders above it (green_cache moved the CPU result by 2e-3, the spectral
method switch by 5e-3). `nothing` when the two runs disagree on a NaN slot:
no floor can be calibrated from a baseline that is not repeatable, and the
caller fails the solver by name instead of judging its options against
`Inf` (F-110).
"""
function _solver_contract_cuda_floor(a, b)
    spread = _solver_contract_spread(a, b)
    isfinite(spread) || return nothing
    return max(spread * 100, 1.0e-10)
end

"""
    _solver_contract_circular_consumer(meta) -> Bool

Whether an option's declared consumer would certify it circularly: an
execution or performance option whose `consumer` is `:solver_runtime`, the
receipt that dumps the solver object under test. That receipt proves the value
was STORED, not read, so the contract refuses such an option by name unless an
`inactive` row covers it (2026-10-18 audit, F-113: the matcher's
`:configuration` branch read the requested value back out of the dump, a
circular acceptance path that was dormant only because no execution option
named the consumer, with nothing guarding that).
"""
_solver_contract_circular_consumer(meta) =
    _solver_option_is_execution(meta) && meta.consumer === :solver_runtime

"""
    _solver_contract_cuda_probe(T, probe) -> NamedTuple

The probe the device half of `SolverOptionEffectivenessContract` runs for
solver `T`: `grid_extent = :extrema` where the solver declares the keyword,
since the CUDA PIC backend rejects the CPU probe's `:sigma` outright rather
than ignoring it (which is the behaviour this whole contract is about), and
the CPU probe unchanged otherwise (the soft-Gaussian solver has no such
keyword and rejected it). One function for both halves, so the vacuity guard
judges the very baseline the device half compares against (F-109).
"""
_solver_contract_cuda_probe(T, probe) =
    haskey(solver_option_schema(T), :grid_extent) ?
        merge(NamedTuple(probe), (grid_extent=:extrema,)) : NamedTuple(probe)

"""
    _solver_contract_baseline_value(solver, name) -> Any

The value option `name` holds on a constructed baseline solver, read from
`solver_configuration` (the resolved configuration every solver publishes,
the hybrid merging its composed PIC's) and from the property when the
configuration lacks the key; an option neither exposes throws, and the caller
reports it by name.
"""
function _solver_contract_baseline_value(solver, name::Symbol)
    cfg = solver_configuration(solver)
    haskey(cfg, name) && return cfg[name]
    return getproperty(solver, name)
end

"""
Run one CUDA turn through a `StrongStrongTask` and return
`(coordinates, luminosities, receipts)`.

A task rather than a bare `collide!`, because the scoped launch configuration
and the resolved policy are installed by `execute!`; calling the solver directly
would test a configuration the device never sees.
"""
function _solver_contract_cuda_observable(solver, base1, base2)
    beam1 = _strong_strong_contract_beam(base1, CUDABackend)
    beam2 = _strong_strong_contract_beam(base2, CUDABackend)
    ip = StrongStrongCollision(:solver_option; poisson_solver=solver)
    audit = ExecutionAudit()
    luminosities = Float64[]
    mktempdir() do dir
        path = joinpath(dir, "run.h5")
        with_execution_audit(audit) do
            execute!(StrongStrongTask((ip,), (ip,);
                policy=CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=_SOLVER_CONTRACT_CUDA_POLICY_THREADS)),
                artifact=path), beam1, beam2; turns=1)
            CUDA.synchronize()
        end
        series = read(TaskOutput(path), :luminosity; name="solver_option")
        append!(luminosities, series.value)
    end
    coords = vcat((Array(a) for a in coordinate_arrays(beam1.rep))...,
                  (Array(a) for a in coordinate_arrays(beam2.rep))...)
    return coords, luminosities, execution_receipts(audit)
end

_solver_contract_moved(a, b) =
    a[1] != b[1] || !isequal(a[2], b[2])

# Did a receipt named by the option's declared consumer carry the requested
# value, as a field named after the option? The specialised consumers publish
# their own fields. The `:solver_runtime` receipt -- a dump of the solver
# object under test -- is NOT consulted: reading the requested value back out
# of its `configuration` certified storage, not consumption (previous audit
# U4-6's mechanism; the branch that did so was removed in the 2026-10-22 fix
# batch, F-113, and the sweep refuses an execution option that names that
# consumer, `_solver_contract_circular_consumer`).
function _solver_contract_receipt_carries(receipts, consumer::Symbol,
                                          name::Symbol, value,
                                          backend::Union{Nothing,DataType}=nothing)
    # The BACKEND tag is finally read (2026-08-05_b audit, U12-13). Every
    # `_record_execution!` writes it at all ~30 consumer boundaries and nothing
    # in src/, test/ or validation/ had ever consulted it -- the contracts
    # filtered on `r.consumer` and read `r.values` only. Several consumer
    # symbols are genuinely backend-polymorphic (`:observer_output`,
    # `:hook_schedule`, `:isolated_tracking`, `:solver_runtime`, the
    # strong-strong and schedule ones), so a CUDA-declared option could be
    # certified effective by a receipt emitted on CPU. The discriminator was in
    # the data all along.
    receipts = backend === nothing ? receipts :
               filter(r -> r.backend === backend, receipts)
    # Handled across the whole receipt set, not per receipt: one receipt per
    # family means the evidence for a multi-family configuration is spread over
    # several of them (U4-5).
    consumer === :cuda_pic_launch &&
        return _cuda_pic_launch_receipts_carry(receipts, value)
    for r in receipts
        r.consumer === consumer || continue
        haskey(r.values, name) && isequal(getproperty(r.values, name), value) && return true
        # cuda_pic_launch publishes one receipt per FAMILY rather than per
        # option, so the generic paths above cannot match. See
        # `_cuda_pic_launch_receipts_carry` before the loop -- this branch used
        # to short-circuit to `true` for every option name that was not the
        # literal `:threads` or `:blocks`, and no option in the entire schema is
        # named either (2026-08-05_b audit, U4-5). The two options that reach
        # here are `PICPoissonSolver.backend_configurations` and
        # `GaussianPICPoissonSolver.backend_configurations`, so the branch was
        # vacuous for 100% of its traffic and the arm comparing against
        # `getproperty(r.values, name)` was dead code that could only ever have
        # thrown FieldError.
    end
    return false
end

"""
    _cuda_pic_launch_receipts_carry(receipts, configurations) -> Bool

Whether the `:cuda_pic_launch` receipts show every per-family thread count that
`configurations` requested.

This is the real question for `backend_configurations`, whose declared consumer
is `:cuda_pic_launch`: the receipts are published one per family with
`(family, threads)`, so no field on them is named after the option. Asking
whether a receipt merely EXISTS is what the previous form amounted to
(2026-08-05_b audit, U4-5).

A configuration requesting nothing is not evidence of anything, so it returns
`false` rather than vacuously `true`.
"""
function _cuda_pic_launch_receipts_carry(receipts, configurations)
    requested = Dict{Symbol,Int}()
    for cfg in (configurations isa Tuple ? configurations : (configurations,))
        cfg isa CUDAPICLaunchConfig || continue
        for family in _CUDA_PIC_LAUNCH_FAMILIES
            want = getproperty(cfg, Symbol(family, :_threads))
            want === nothing || (requested[family] = Int(want))
        end
    end
    isempty(requested) && return false
    for (family, want) in requested
        any(r -> r.consumer === :cuda_pic_launch &&
                 haskey(r.values, :family) && r.values.family === family &&
                 haskey(r.values, :threads) && r.values.threads == want,
            receipts) || return false
    end
    return true
end

function validate(contract::SolverOptionEffectivenessContract; kwargs...)
    _reject_unknown_validate_kwargs(contract, kwargs)
    # Solver enumeration guard (2026-08-05 audit, U3-4's sibling): every
    # concrete Poisson solver must carry a probe entry, or a NEW solver is
    # silently outside the sweep — the staleness mode the contract otherwise
    # only guards per-option.
    # The guarded set and the SWEPT set are now the same function
    # (`_solver_contract_types`), so a probe entry can no longer satisfy the
    # tripwire for a solver the sweep never visits (U4-7).
    for T in _solver_contract_types()
        haskey(contract.probes, nameof(T)) || return ContractResult(false,
            "$(nameof(T)) has no solver-option probe entry; the sweep would silently skip it")
    end
    # The override and the fallback must differ, or the launch-surface check
    # cannot tell a dropped override from an honoured one (F-10's shape).
    contract.cuda_threads != _SOLVER_CONTRACT_CUDA_POLICY_THREADS || return ContractResult(false,
        "cuda_threads ($(contract.cuda_threads)) equals the contract's CUDA policy thread count " *
        "$(_SOLVER_CONTRACT_CUDA_POLICY_THREADS): a launch family that dropped the override would read " *
        "exactly the requested value; choose another power of two")
    old_seed = global_rng_seed()
    old_method = global_rng_method()
    try
        return _validate_solver_options(contract)
    finally
        set_global_rng!(seed=old_seed, method=old_method)
    end
end

function _validate_solver_options(contract::SolverOptionEffectivenessContract)
    metrics = Dict{Symbol,Any}()
    failures = String[]
    checked = 0
    deferred_cuda = Tuple{Symbol,Symbol}[]
    vacuous = Set{Tuple{Symbol,Symbol}}()   # alternative equal to its baseline value (F-109): judged by neither half
    solver_exemptions_seen = Set{Tuple{Symbol,Symbol}}()   # U4-17
    # Pin the RNG, as every other strong-strong contract does. Without this the
    # probe beams depend on whatever global state the caller left behind: this
    # contract passed standalone and failed inside the test suite, where earlier
    # testsets had moved the global seed. A contract whose result depends on its
    # caller is not a contract.
    set_global_rng!(seed=contract.seed, method=:philox)
    base1, base2 = _strong_strong_contract_base_beams(
        StrongStrongPICBackendConsistencyContract(n_particles=contract.n_particles))

    for T in _solver_contract_types()
        kind = nameof(T)
        probe = get(contract.probes, kind, NamedTuple())
        alternatives = get(contract.alternatives, kind, Dict{Symbol,Any}())
        cuda_probe = _solver_contract_cuda_probe(T, probe)
        baseline_solver = T(; probe...)
        baseline = _solver_contract_observable(baseline_solver, base1, base2,
                                               CPUThreadsBackend)
        for (name, meta) in pairs(solver_option_schema(T))
            if haskey(contract.inactive, (kind, name))
                push!(solver_exemptions_seen, (kind, name))    # U4-17
                continue
            end
            if !haskey(alternatives, name)
                push!(failures,
                      "$(kind).$(name) has no declared alternative and no stated reason")
                continue
            end
            # An execution or performance option whose declared consumer is
            # the `:solver_runtime` dump cannot be certified here: the dump
            # proves the value was stored, not read (F-113). Refused by name,
            # before any collision and on every process.
            if _solver_contract_circular_consumer(meta)
                push!(failures,
                      "$(kind).$(name) declares consumer :solver_runtime, the dump of the solver " *
                      "under test, which cannot certify a $(meta.category) option; name the " *
                      "consumer boundary that reads it, or exempt it with a reason")
                continue
            end
            on_cpu = CPUThreadsBackend in meta.supported_backends
            alt_value = _solver_alternative_value(name, alternatives[name])
            companions = _solver_alternative_companions(name, alternatives[name])
            # The vacuity guard, against the BASELINE the option's half runs
            # (the CPU probe, or the device probe for a CUDA-only option, with
            # the companions folded in) on every process, device or not: an
            # alternative equal to the value the baseline solver actually
            # carries -- the probe's own, or the schema default the probe
            # leaves in place -- would compare the solver against itself.
            # Until the 2026-10-22 fix batch the guard compared with the
            # probe's value only, after the CUDA-only deferral, so a default
            # the probe did not set was never consulted (2026-10-18 audit,
            # F-109: `batch_mode => :wavefront` counted as checked).
            option_probe = merge(on_cpu ? NamedTuple(probe) : cuda_probe, companions)
            baseline_value = try
                _solver_contract_baseline_value(T(; option_probe...), name)
            catch err
                push!(failures, "$(kind).$(name) baseline could not be built or read: " *
                                first(split(sprint(showerror, err), '\n')))
                continue
            end
            if isequal(baseline_value, alt_value)
                push!(vacuous, (kind, name))
                push!(failures,
                      "$(kind).$(name) declares an alternative equal to its baseline value " *
                      "($(repr(alt_value)); " *
                      (haskey(option_probe, name) ? "its own probe value" :
                                                    "the schema default the probe leaves in place") *
                      "): the sweep would compare the solver against itself")
                continue
            end
            if !on_cpu
                push!(deferred_cuda, (kind, name))
                continue
            end
            solver = try
                T(; merge(option_probe, NamedTuple((name => alt_value,)))...)
            catch err
                push!(failures, "$(kind).$(name) rejected its declared alternative: " *
                                first(split(sprint(showerror, err), '\n')))
                continue
            end
            # With a companion setting the baseline has to move with it, or the
            # comparison would measure the companion rather than the option.
            option_baseline = try
                isempty(companions) ? baseline :
                    _solver_contract_observable(T(; option_probe...), base1, base2,
                                                CPUThreadsBackend)
            catch err
                push!(failures, "$(kind).$(name) companion baseline threw: " *
                                first(split(sprint(showerror, err), '\n')))
                continue
            end
            observed = try
                _solver_contract_observable(solver, base1, base2, CPUThreadsBackend)
            catch err
                push!(failures, "$(kind).$(name) threw during collision: " *
                                first(split(sprint(showerror, err), '\n')))
                continue
            end
            checked += 1
            moved = _solver_contract_moved(option_baseline, observed)
            if _solver_option_is_execution(meta)
                moved && push!(failures,
                    "$(kind).$(name) is declared $(meta.category) but changed the collision result")
                _solver_contract_receipt_carries(observed[3], meta.consumer, name,
                                                 alt_value, CPUThreadsBackend) ||
                    push!(failures,
                        "$(kind).$(name) reached no receipt named by its consumer $(meta.consumer)")
            else
                moved || push!(failures,
                    "$(kind).$(name) is declared $(meta.category) but changed nothing " *
                    "(coordinates and luminosity both identical)")
            end
        end
    end

    metrics[:cpu_options_checked] = checked
    metrics[:cuda_only_options] = length(deferred_cuda)

    # The staleness tripwire, HERE -- after the CPU loop, which consults every
    # exemption of every solver whatever its backends, and before the CUDA
    # gate (2026-10-18 audit, F-108). It sat after the CUDA half, so on a
    # process with no visible device (CI) the contract returned `:skipped`
    # before it ran, and a stale `(solver, option)` row was never reported
    # where CI runs (measured under CUDA_VISIBLE_DEVICES="": `:skipped`, no
    # `:stale_exemptions` metric; now `:failed` naming the row). Same rule as
    # the element table (U4-17): an exemption naming a pair the sweep never
    # reaches excuses nothing, and an entry whose option later becomes
    # genuinely ignored would keep excusing it forever with no signal.
    stale = sort!([string(k, ".", n) for (k, n) in keys(contract.inactive)
                   if !((k, n) in solver_exemptions_seen)])
    metrics[:exemptions_declared] = length(contract.inactive)
    metrics[:exemptions_applied] = length(solver_exemptions_seen)
    metrics[:stale_exemptions] = length(stale)
    isempty(stale) || return ContractResult(false,
        "declared inactive but never reached by the sweep (stale exemptions): " *
        join(stale, ", "); metrics=metrics)

    available, reason = _contract_backends_available(CUDABackend)
    if !available
        metrics[:cuda_status] = :skipped
        isempty(failures) || return ContractResult(false,
            "solver options did not reach their consumers: " * join(sort(failures), "; ");
            metrics=metrics)
        return ContractResult(:skipped,
            "$(checked) CPU-visible solver options reached a consumer; " *
            "$(length(deferred_cuda)) CUDA-only options were skipped: $(reason)";
            metrics=metrics)
    end

    # The CUDA half: a launch configuration must reach the launch families, for
    # every solver that has a launch surface. This is the S1 regression.
    cuda_checked = 0
    cuda_options_checked = 0
    for T in _solver_contract_types()
        kind = nameof(T)
        probe = get(contract.probes, kind, NamedTuple())
        alternatives = get(contract.alternatives, kind, Dict{Symbol,Any}())
        # Every CUDA-only option, on the device. These are execution and
        # performance categories, so the assertion is the mirror of the CPU
        # half: the result must NOT move, and the value must appear in a
        # receipt named by the option's declared consumer.
        # The device probe, the ONE function the CPU loop's vacuity guard also
        # judged against (`_solver_contract_cuda_probe`, F-109).
        cuda_probe = _solver_contract_cuda_probe(T, probe)
        # Every option the DEVICE must honour, which is not the same set as
        # "the options only the device has". An option that BOTH backends read
        # and that is an execution or performance choice belongs here too:
        # `GaussianPoissonSolver.batch_mode` was CUDA-only, was checked here,
        # and the day the CPU route learned to read it (2026-09-04) a filter
        # keyed on CPU-invisibility silently stopped checking the device half.
        # Nothing went red -- coverage disappearing is not an assertion
        # failure, which is this repository's dominant recorded failure class.
        # `_solver_option_is_execution` is what keeps physics options out: the
        # assertion below is "the result must NOT move", which is the wrong
        # claim for anything the CPU half checks by making it move.
        # ... minus the options the CPU loop already refused by name: an
        # alternative equal to its baseline (F-109) or a circular consumer
        # (F-113) would be judged vacuously here.
        cuda_only = [(name, meta) for (name, meta) in pairs(solver_option_schema(T))
                     if CUDABackend in meta.supported_backends &&
                        (!(CPUThreadsBackend in meta.supported_backends) ||
                         _solver_option_is_execution(meta)) &&
                        !haskey(contract.inactive, (kind, name)) &&
                        haskey(alternatives, name) &&
                        !((kind, name) in vacuous) &&
                        !_solver_contract_circular_consumer(meta)]
        if !isempty(cuda_only)
            # Run the baseline TWICE and take the spread as the noise floor.
            # The CUDA grid solvers are not bitwise reproducible run to run --
            # float atomic deposition reorders -- so an exact comparison calls
            # every option a change, which is exactly what a first version of
            # this loop reported. Calibrating against the solver's own repeat
            # spread separates a reordered sum from an algorithmic difference
            # without hard-coding a tolerance.
            cuda_baseline, cuda_floor = try
                a = _solver_contract_cuda_observable(T(; cuda_probe...), base1, base2)
                b = _solver_contract_cuda_observable(T(; cuda_probe...), base1, base2)
                # 100x the repeat spread, floored at the repository's 1e-10
                # class, or `nothing` for a baseline that is not repeatable
                # (the derivation is `_solver_contract_cuda_floor`'s).
                a, _solver_contract_cuda_floor(a, b)
            catch err
                push!(failures, "$(kind) CUDA baseline threw: " *
                                first(split(sprint(showerror, err), '\n')))
                nothing, nothing
            end
            if cuda_baseline !== nothing && cuda_floor === nothing
                # A NaN slot the two calibration runs disagree on: no floor can
                # be calibrated, and judging the options against `Inf` would
                # pass every one of them (F-110). Failed by name instead.
                push!(failures, "$(kind) CUDA baseline is not repeatable: its two calibration " *
                                "runs disagree on a NaN slot, so no noise floor can be calibrated " *
                                "and its $(length(cuda_only)) device option(s) were not judged")
            elseif cuda_baseline !== nothing
                for (name, meta) in cuda_only
                    cuda_alt = _solver_alternative_value(name, alternatives[name])
                    solver = try
                        T(; merge(cuda_probe,
                                  _solver_alternative_companions(name, alternatives[name]),
                                  NamedTuple((name => cuda_alt,)))...)
                    catch err
                        push!(failures, "$(kind).$(name) rejected its alternative: " *
                                        first(split(sprint(showerror, err), '\n')))
                        continue
                    end
                    observed = try
                        _solver_contract_cuda_observable(solver, base1, base2)
                    catch err
                        push!(failures, "$(kind).$(name) threw on CUDA: " *
                                        first(split(sprint(showerror, err), '\n')))
                        continue
                    end
                    cuda_options_checked += 1
                    spread = _solver_contract_spread(cuda_baseline, observed)
                    spread > cuda_floor && push!(failures,
                        "$(kind).$(name) is declared $(meta.category) but moved the CUDA " *
                        "result by $(round(spread; sigdigits=3)), above this solver's own " *
                        "repeat spread of $(round(cuda_floor; sigdigits=3))")
                    _solver_contract_receipt_carries(observed[3], meta.consumer, name,
                                                     cuda_alt, CUDABackend) ||
                        push!(failures,
                            "$(kind).$(name) reached no receipt named by its consumer " *
                            "$(meta.consumer) on CUDA")
                end
            end
        end
        # Decide what to test from the SCHEMA, never from `_pic_launch_solver`.
        # Asking the installer which solvers have a launch surface makes the
        # check circular: the defect this contract exists to catch is precisely
        # that the installer failed to recognise a solver, and a first version
        # written that way silently skipped GaussianPICPoissonSolver instead of
        # failing it. The declaration is the obligation.
        haskey(solver_option_schema(T), :backend_configurations) || continue
        config = CUDAPICLaunchConfig(
            gather_scatter_threads=contract.cuda_threads,
            deposition_threads=contract.cuda_threads,
            kick_threads=contract.cuda_threads,
            field_threads=contract.cuda_threads,
            spectral_threads=contract.cuda_threads,
            green_threads=contract.cuda_threads,
            luminosity_threads=contract.cuda_threads)
        # The CPU probe sets `grid_extent = :sigma` so `grid_extent_sigma` can
        # act; the CUDA PIC backend rejects it outright rather than ignoring it
        # silently, which is the behaviour this whole contract is about. Use the
        # CUDA-supported estimator here -- the launch families are what is under
        # test, and they do not depend on it.
        solver = T(; merge(NamedTuple(probe),
                           (grid_extent=:extrema, backend_configurations=(config,)))...)
        ip = StrongStrongCollision(:solver_option; poisson_solver=solver)
        beam1 = _strong_strong_contract_beam(base1, CUDABackend)
        beam2 = _strong_strong_contract_beam(base2, CUDABackend)
        audit = ExecutionAudit()
        with_execution_audit(audit) do
            execute!(StrongStrongTask((ip,), (ip,);
                policy=CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=_SOLVER_CONTRACT_CUDA_POLICY_THREADS))),
                beam1, beam2; turns=1)
            CUDA.synchronize()
        end
        receipts = filter(r -> r.consumer === :cuda_pic_launch,
                          execution_receipts(audit))
        cuda_checked += 1
        if isempty(receipts)
            push!(failures,
                "$(kind) emitted no :cuda_pic_launch receipt, so its CUDAPICLaunchConfig " *
                "never reached a launch family")
        elseif !all(r -> r.values.threads == contract.cuda_threads, receipts)
            push!(failures,
                "$(kind) launched with thread counts other than the requested " *
                "$(contract.cuda_threads)")
        end
    end
    metrics[:cuda_launch_solvers_checked] = cuda_checked
    metrics[:cuda_options_checked] = cuda_options_checked
    # (The staleness tripwire runs above the CUDA gate, F-108.)

    isempty(failures) || return ContractResult(false,
        "solver options did not reach their consumers: " * join(sort(failures), "; ");
        metrics=metrics)
    return ContractResult(true,
        "every declared solver option reached a runtime consumer " *
        "($(checked) on CPU, $(cuda_options_checked) on CUDA, " *
        "$(cuda_checked) launch surfaces)";
        metrics=metrics)
end
