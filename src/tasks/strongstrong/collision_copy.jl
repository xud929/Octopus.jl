# Slice ordering and Float64 beams on a Float32 solver
# (docs/design/float32_solver_on_float64_beams.md).
#
# The collision runs on a copy of each beam in the solver's type, and the beam
# receives the change of each coordinate in mixed precision. At the same
# precision this is just a permutation, including pz in both directions.

# One beam's copy. `order[k]` is the beam's index of the copy's particle k. On
# a GPU the copy holds one slice after the other, so that a kernel over a slice
# reads contiguous memory. That is most of the gain at large particle counts.
# On the CPU `order` is `nothing`: the folds there are cut by particle index
# and must not depend on it.
struct _CollisionCopy{R<:Phase6DRep,O,P}
    rep::R
    order::O
    places::P   # 1:n on the device, whose ranges serve as the slices' index lists
end

# The slices of the copies in force, by representation, so that the solver does
# not slice them a second time.
const _PREPARED_SLICES = Base.ScopedValues.ScopedValue{Any}(())
function _prepared_slices(rep, slicing)
    for p in _PREPARED_SLICES[]
        p.rep === rep && p.slicing == slicing && return p.slices
    end
    return nothing
end

"""
    _collision_reads_pz(solver) -> Bool

Whether the solver's kick depends on `pz`. It does not under the Hirata drift,
where `pz` only receives a change. The mixed-precision copy then starts from `pz = 0` and
returns the change alone. In Float32 a proton's change, near 1e-9, would
otherwise be added to an energy deviation near 7e-4 and lose its digits. That
happens under the soft-Gaussian solver's `:chromatic` and `:exact` drifts, which
read `pz`: the proton's change is then wrong by about a fifth, 3e-7 of the
energy spread per collision.
"""
_collision_reads_pz(::AbstractPoissonSolver) = true
_collision_reads_pz(::Union{PICPoissonSolver,GaussianPICPoissonSolver,SpectralPoissonSolver}) = false
_collision_reads_pz(solver::GaussianPoissonSolver) = !(solver.virtual_drift isa HirataParaxialDrift)

_solver_slicings(solver) = (solver.slicing1, solver.slicing2)
_solver_slicings(solver::GaussianPICPoissonSolver) = _solver_slicings(solver.pic)

# Copying both beams costs two passes and storage. Keep small collisions
# and short slice lists on the direct path. The second dispatch (on the
# prepared copies themselves) must enter the actual solver.
function _order_native_collision(solver, beam1, beam2, backend)
    backend === CUDABackend || return false
    # Bare collide! takes its backend separately from its beams. A host
    # copy has no prepared slices, so redispatching it here would recurse.
    beam1 isa Beam{CUDABackend} && beam2 isa Beam{CUDABackend} || return false
    _solver_numeric_type(solver) in (Float32, Float64) || return false
    # The Float64 soft Gaussian was slower at one million and within the
    # timing spread at ten million (audit_cuda_slice_order_2026_12_25).
    solver isa GaussianPoissonSolver{Float64} && return false
    min(length(beam1.rep), length(beam2.rep)) >= 1_000_000 || return false
    s1, s2 = _solver_slicings(solver)
    min(s1.nslices, s2.nslices) >= 15 || return false
    return _prepared_slices(beam1.rep, s1) === nothing
end

_cuda_collision_ready(solver, beam1, beam2) =
    _solver_in_beams_type(solver, beam1, beam2) &&
    !_order_native_collision(solver, beam1, beam2, CUDABackend)

# Whole-beam spectral box reductions follow the original lane order.
function _collision_input(rep)
    for p in _PREPARED_SLICES[]
        p.rep === rep && return p.input
    end
    return rep
end

"""The type a resolved solver collides these beams in."""
_collision_type(solver, beam1, beam2) =
    something(_solver_numeric_type(solver), _collide_working_type(beam1, beam2))

function _new_collision_copy(::Type{T}, rep::Phase6DRep) where {T}
    n = length(rep)
    copy = Phase6DRep((similar(a, T) for a in coordinate_arrays(rep))...)
    return _CollisionCopy(copy, _collision_order(rep.x, n)...)
end
_collision_order(x, n) = (nothing, nothing)

_on_one_device(a, b) = true

# `cache` is a task's runtime cache, or `nothing` for a bare `collide!`. One
# pair per solver precision serves all collisions of a task, one at a time.
_collision_copies!(::Nothing, ::Type{T}, beam1, beam2) where {T} =
    (_new_collision_copy(T, beam1.rep), _new_collision_copy(T, beam2.rep))
function _collision_copies!(cache, ::Type{T}, beam1, beam2) where {T}
    held = get(cache, (:collision_copies, T), nothing)
    fits(c, b) = length(c.rep) == length(b.rep) && c.rep.x isa typeof(similar(b.rep.x, T, 0)) &&
                 _on_one_device(c.rep.x, b.rep.x)
    held !== nothing && fits(held[1], beam1) && fits(held[2], beam2) && return held
    return cache[(:collision_copies, T)] = _collision_copies!(nothing, T, beam1, beam2)
end

# A value that is not finite stays so in the copy: zero times NaN or Inf is NaN.
@inline _copied_pz(::Type{T}, pz, reads_pz) where {T} = reads_pz ? T(pz) : T(zero(pz) * pz)
# The beam's coordinate after the collision. One the copy could not hold, not
# finite or beyond the range of T, took no part and is left alone.
@inline function _changed(a, b::T) where {T}
    start = T(a)
    return isfinite(start) ? a + oftype(a, b - start) : a
end
@inline _changed_pz(a, b, reads_pz) = reads_pz ? _changed(a, b) : isfinite(a) ? a + oftype(a, b) : a

function _load_collision_copy!(c::_CollisionCopy, rep::Phase6DRep, slicing, reads_pz)
    _copy_collision_chunks!(coordinate_arrays(c.rep), coordinate_arrays(rep), reads_pz)
    return nothing
end
function _copy_collision_chunks!(dst, src, reads_pz)
    T = eltype(dst[1])
    n = length(dst[1])
    _run_logical_workers(_REDUCTION_CHUNKS) do chunk, _
        lo, hi = _chunk_bounds(n, _REDUCTION_CHUNKS, chunk)
        for k in 1:5
            d, s = dst[k], src[k]
            @inbounds @simd for i in lo:hi
                d[i] = T(s[i])
            end
        end
        d, s = dst[6], src[6]
        @inbounds @simd for i in lo:hi
            d[i] = _copied_pz(T, s[i], reads_pz)
        end
    end
    return nothing
end

function _store_collision_copy!(rep::Phase6DRep, c::_CollisionCopy, reads_pz)
    dst, src = coordinate_arrays(rep), coordinate_arrays(c.rep)
    n = length(rep)
    _run_logical_workers(_REDUCTION_CHUNKS) do chunk, _
        lo, hi = _chunk_bounds(n, _REDUCTION_CHUNKS, chunk)
        for k in 1:5
            d, s = dst[k], src[k]
            @inbounds @simd for i in lo:hi
                d[i] = _changed(d[i], s[i])
            end
        end
        d, s = dst[6], src[6]
        @inbounds @simd for i in lo:hi
            d[i] = _changed_pz(d[i], s[i], reads_pz)
        end
    end
    return nothing
end

# The solver found a value that is not finite and names a particle by its place
# in the copy. Name it by the beam's, or say that the copy made the value.
function _explain_nonfinite(err, ::Type{T}, beams) where {T}
    err isa ArgumentError && occursin("non-finite", err.msg) && !allow_lost_particles() || return nothing
    names = (:x, :px, :y, :py, :z, :pz)
    for (which, beam) in enumerate(beams)
        coords = NamedTuple{names}(coordinate_arrays(beam.rep))
        all(a -> all(isfinite, a), coords) || _nonfinite_coordinate_error(:beam, coords; context="beam $(which)")
    end
    T === eltype(beams[1].rep.x) && return nothing
    throw(ArgumentError("a strong-strong collision of $(eltype(beams[1].rep.x)) beams in $(T) produced a value " *
        "beyond the range of $(T) (floatmax $(floatmax(T))), although both beams are finite. Check the size of the " *
        "coordinates and of the solver's kbb1 and kbb2, or use a $(eltype(beams[1].rep.x)) solver."))
end

"""
    _collide_on_copies(f, cache, solver, beam1, beam2) -> luminosity

Run `f(copy1, copy2)`, one collision, on copies of the beams in the type of the
resolved `solver`, then scatter their coordinates (in mixed precision, their changes). If `f`
throws, the beams are unchanged. The luminosity is returned in the beams' type.
"""
function _collide_on_copies(f::F, cache, solver, beam1::Beam, beam2::Beam) where {F}
    T = _solver_numeric_type(solver)
    copies = _collision_copies!(cache, T, beam1, beam2)
    beams = (beam1, beam2)
    native = T === eltype(beam1.rep.x)
    reads_pz = native || _collision_reads_pz(solver)
    slicings = _solver_slicings(solver)
    shards = map(b -> _mp_current_shard(b.rep), beams)
    work = map((b, c) -> _beam_with_rep(b, c.rep, _infer_backend(c.rep)), beams, copies)
    luminosity = _with_shard(copies[1].rep, shards[1]) do
        _with_shard(copies[2].rep, shards[2]) do
            try
                slices = map((c, b, s) -> _load_collision_copy!(c, b.rep, s, reads_pz), copies, beams, slicings)
                prepared = Tuple((; rep=copies[i].rep, slicing=slicings[i], slices=slices[i],
                                    input=native ? beams[i].rep : copies[i].rep)
                                 for i in 1:2 if slices[i] !== nothing)
                Base.ScopedValues.with(() -> f(work...), _PREPARED_SLICES => prepared)
            catch err
                _explain_nonfinite(err, T, beams)
                rethrow()
            end
        end
    end
    foreach((b, c) -> _store_collision_copy!(b.rep, c, reads_pz), beams, copies)
    # The next two tracking segments can run on independent streams.
    _HAS_CUDA && copies[1].order !== nothing && CUDA.synchronize(CUDA.stream())
    return convert(eltype(beam1.rep.x), luminosity)
end

"""
    _collide_resolved(solver, beam1, beam2, backend, ctx...) -> luminosity

Resolve the solver (`_resolve_solver_type`), then collide the beams directly
or use working copies for mixed precision and CUDA slice ordering.
"""
function _collide_resolved(solver, beam1, beam2, backend, ctx...)
    resolved = _resolve_solver_type(solver, beam1, beam2, "collide!")
    _solver_in_beams_type(resolved, beam1, beam2) && !_order_native_collision(resolved, beam1, beam2, backend) &&
        return collide!(resolved, beam1, beam2, backend, ctx...)
    return _collide_on_copies(nothing, resolved, beam1, beam2) do copy1, copy2
        collide!(resolved, copy1, copy2, backend, ctx...)
    end
end

if _HAS_CUDA
    @eval begin
        _collision_order(x::CUDA.CuArray, n) = (CUDA.CuArray{Int32}(undef, n), CUDA.CuArray(1:n))
        _on_one_device(a::CUDA.CuArray, b::CUDA.CuArray) = CUDA.device(a) == CUDA.device(b)

        function _cuda_collision_gather_kernel!(dst, src, order, reads_pz)
            k = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            T = eltype(dst[1])
            @inbounds while k <= length(order)
                i = order[k]
                dst[1][k] = T(src[1][i])
                dst[2][k] = T(src[2][i])
                dst[3][k] = T(src[3][i])
                dst[4][k] = T(src[4][i])
                dst[5][k] = T(src[5][i])
                dst[6][k] = _copied_pz(T, src[6][i], reads_pz)
                k += stride
            end
            return nothing
        end
        function _cuda_collision_scatter_kernel!(dst, src, order, reads_pz)
            k = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            @inbounds while k <= length(order)
                i = order[k]
                if eltype(src[1]) === eltype(dst[1])
                    # Direct assignment preserves even a tiny result after a
                    # large kick cancels the original coordinate.
                    for j in 1:6
                        dst[j][i] = src[j][k]
                    end
                else
                    dst[1][i] = _changed(dst[1][i], src[1][k])
                    dst[2][i] = _changed(dst[2][i], src[2][k])
                    dst[3][i] = _changed(dst[3][i], src[3][k])
                    dst[4][i] = _changed(dst[4][i], src[4][k])
                    dst[5][i] = _changed(dst[5][i], src[5][k])
                    dst[6][i] = _changed_pz(dst[6][i], src[6][k], reads_pz)
                end
                k += stride
            end
            return nothing
        end
        # One launch over a copy of n particles, for `_cuda_launch_capped!`: the
        # count may exceed what the kernel's registers allow.
        function _cuda_copy_launch(n)
            threads = _cuda_pic_threads(:gather_scatter)
            return (threads=threads, blocks=max(1, cld(n, threads)))
        end

        # Particles in no slice, the lost ones, come after the last slice.
        function _cuda_slice_order!(order, indices)
            at = 0
            for idx in indices
                isempty(idx) && continue
                view(order, at+1:at+length(idx)) .= idx
                at += length(idx)
            end
            n = length(order)
            at == n && return nothing
            rest = CUDA.ones(Bool, n)
            at == 0 || (view(rest, order[1:at]) .= false)
            view(order, at+1:n) .= _cuda_indices_from_mask(rest)
            return nothing
        end

        function _load_collision_copy!(c::_CollisionCopy{<:Phase6DRep,<:CUDA.CuArray}, rep::Phase6DRep,
                                       slicing, reads_pz)
            dst, src = coordinate_arrays(c.rep), coordinate_arrays(rep)
            # Slice in the beam's order first. The slicer reads z, and all six
            # coordinates when lost particles are allowed.
            input = if eltype(dst[1]) === eltype(src[1])
                rep
            else
                if allow_lost_particles()
                    foreach((d, s) -> d .= s, dst, src)
                else
                    dst[5] .= src[5]
                end
                c.rep
            end
            found = _cuda_longitudinal_slices(input, slicing)
            _cuda_slice_order!(c.order, found.indices)
            _cuda_launch_capped!(_cuda_collision_gather_kernel!, _cuda_copy_launch(length(c.order)), nothing,
                                 dst, src, c.order, reads_pz)
            stops = cumsum(length.(found.indices))
            indices = Any[view(c.places, stop-length(idx)+1:stop) for (idx, stop) in zip(found.indices, stops)]
            return LongitudinalSlices(found.center, found.weight, found.boundary, indices, found.live, found.total)
        end
        function _store_collision_copy!(rep::Phase6DRep, c::_CollisionCopy{<:Phase6DRep,<:CUDA.CuArray}, reads_pz)
            _cuda_launch_capped!(_cuda_collision_scatter_kernel!, _cuda_copy_launch(length(c.order)), nothing,
                                 coordinate_arrays(rep), coordinate_arrays(c.rep), c.order, reads_pz)
            return nothing
        end
    end
end
