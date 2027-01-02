# In-place stamps and switches for the CUDA PIC route, read from the loaded source text.
# Every anchor must match exactly once, or the install throws. A stamp is a no-op while ST_ON is false.
# A switch left false runs the original expression.
const O = Octopus
Core.eval(O, quote
    const ST_ON = Ref(false)
    const ST_MAX = 2_000_000
    const ST_KEY = zeros(Int16, ST_MAX)
    const ST_T = zeros(Int64, ST_MAX)      # ns
    const ST_GC = zeros(Int64, ST_MAX)     # cumulative collector ns
    const ST_P = zeros(Int32, ST_MAX)      # cumulative number of collections
    const ST_B = zeros(Int64, ST_MAX)      # cumulative host bytes
    const ST_I = Ref(0)
    const ST_BYTES = Ref{Int64}(0)
    @noinline function st_slow!(k)
        i = (ST_I[] += 1)
        g = Base.gc_num()
        ccall(:jl_gc_get_total_bytes, Cvoid, (Ref{Int64},), ST_BYTES)
        @inbounds (ST_KEY[i] = k; ST_GC[i] = g.total_time; ST_P[i] = g.pause; ST_B[i] = ST_BYTES[]; ST_T[i] = time_ns())
        return nothing
    end
    @inline st!(k) = ST_ON[] ? st_slow!(k) : nothing
    # the plan cache: collections it asks for and plans it builds
    const POP_N = Ref(0); const POP_GC_N = Ref(0); const POP_GC_T = Ref(0); const POP_NEW_N = Ref(0); const POP_NEW_T = Ref(0)
    # switches
    const SW_RELEASE = Ref(false)   # return each FFT handle after use. UNUSABLE on CUDA.jl before 6.6, see the report
    const SW_PERSIST = Ref(false)   # plans and the complex buffer held by the workspace, transforms in place
    const SW_GROUP = Ref(false)     # longitudinal pair kick launched with nine tuples instead of 45 arguments
    const SW_CAP = Ref(false)       # thread cap remembered per kernel signature, then one direct @cuda
end)

const CC_ = parentmodule(CUDA.HandleCache)
Core.eval(CC_, quote
    function Base.pop!(cache::HandleCache{K,V}, key::K) where {K,V}
        $(O).POP_N[] += 1
        handle, num_active_handles = @lock cache.lock begin
            if haskey(cache.idle_handles, key) && !isempty(cache.idle_handles[key])
                pop!(cache.idle_handles[key]), length(cache.active_handles)
            else
                nothing, length(cache.active_handles)
            end
        end
        if handle === nothing && num_active_handles > cache.max_entries
            t0 = time_ns()
            GC.gc(false)
            $(O).POP_GC_N[] += 1; $(O).POP_GC_T[] += time_ns() - t0
            @lock cache.lock begin
                if haskey(cache.idle_handles, key) && !isempty(cache.idle_handles[key])
                    handle = pop!(cache.idle_handles[key])
                end
            end
        end
        if handle === nothing
            maybe_collect()
            t0 = time_ns()
            handle = cache.ctor(key)
            $(O).POP_NEW_N[] += 1; $(O).POP_NEW_T[] += time_ns() - t0
        end
        @lock cache.lock begin
            push!(cache.active_handles, key=>handle)
        end
        return handle::V
    end
end)

# collections asked for by CUDA's memory-pressure rule
let txt = read(joinpath(dirname(pathof(CC_)), "memory.jl"), String)
    a = first(findfirst("function maybe_collect(", txt)); b = last(findnext("\nend\n", txt, a))
    body = txt[a:b]; at = "gc_time = Base.@elapsed GC.gc(false)"
    @assert length(findall(at, body)) == 1
    Core.eval(CC_, :(const PRESSURE_GC = Ref(0)))
    Core.eval(CC_, Meta.parse(replace(body, at => "PRESSURE_GC[] += 1\n  " * at)))
end

const NAMES = String[]
key_of(n) = (i = findfirst(==(n), NAMES); i === nothing ? (push!(NAMES, n); length(NAMES)) : i)
const SRC = joinpath(dirname(pathof(O)), "tasks", "strongstrong")
const TXT = Dict(f => read(joinpath(SRC, f), String) for f in ("pic_cuda.jl", "collision_copy.jl"))
# The text of one function, from its `function` line to the matching `end` at the same indent.
function block(file, head, indent)
    txt = TXT[file]
    r = findall(" "^indent * head, txt)
    length(r) == 1 || error("$(length(r)) matches for $head")
    a = first(r[1])
    b = findnext("\n" * " "^indent * "end\n", txt, a)
    return txt[a:last(b)]
end
function edit(text, edits...)
    for (a, b) in edits
        c = length(findall(a, text))
        c == 1 || error("$c matches for anchor: $a")
        text = replace(text, a => b)
    end
    return replace(text, r"ST<([^>]+)>" => s -> "st!($(key_of(s[4:end-1])))")
end
put(text) = (Core.eval(O, Meta.parse(text)); nothing)

# ---- collision_copy.jl
put(edit(block("collision_copy.jl", "function _collide_on_copies(f::F", 0),
    "    T = _solver_numeric_type(solver)\n" => "    ST<turn: outside the collision>\n    T = _solver_numeric_type(solver)\n",
    "                prepared = Tuple(" => "                ST<load: rest>\n                prepared = Tuple(",
    "    foreach((b, c) -> _store_collision_copy!(b.rep, c, reads_pz), beams, copies)\n" =>
    "    ST<collide: return>\n    foreach((b, c) -> _store_collision_copy!(b.rep, c, reads_pz), beams, copies)\n    ST<store: scatter submit>\n",
    "CUDA.synchronize(CUDA.stream())\n" => "CUDA.synchronize(CUDA.stream())\n    ST<store: WAIT>\n"))
put(edit(block("collision_copy.jl", "function _load_collision_copy!(c::_CollisionCopy{<:Phase6DRep,<:CUDA.CuArray}", 8),
    "            dst, src = coordinate_arrays(c.rep), coordinate_arrays(rep)\n" =>
    "            ST<load: enter>\n            dst, src = coordinate_arrays(c.rep), coordinate_arrays(rep)\n",
    "            found = _cuda_longitudinal_slices(input, slicing)\n" =>
    "            ST<load: z copy submit>\n            found = _cuda_longitudinal_slices(input, slicing)\n            ST<slice: rest>\n",
    "            _cuda_slice_order!(c.order, found.indices)\n" => "            _cuda_slice_order!(c.order, found.indices)\n            ST<load: order submit>\n",
    "            stops = cumsum" => "            ST<load: gather submit>\n            stops = cumsum"))
# ---- pic_cuda.jl, slicing
put(edit(block("pic_cuda.jl", "function _cuda_indices_from_mask(mask)", 8),
    "            positions = cumsum(flags)\n" => "            positions = cumsum(flags)\n            ST<slice: mask and cumsum submit>\n",
    "            idx = CUDA.CuArray{Int}(undef, n)\n" => "            ST<slice: count WAIT>\n            idx = CUDA.CuArray{Int}(undef, n)\n"))
put(edit(block("pic_cuda.jl", "function _cuda_gaussian_slices(", 8),
    "            zmin = stats.zmin\n" => "            ST<slice: z stats WAIT x4>\n            zmin = stats.zmin\n"))
put(edit(block("pic_cuda.jl", "function _cuda_slices_from_boundaries(", 8),
    "                        centers[s] = T(_cuda_lane_fold(lane_sums) / count)\n" =>
    "                        ST<slice: index and centroid submit>\n                        centers[s] = T(_cuda_lane_fold(lane_sums) / count)\n                        ST<slice: centroid WAIT>\n"))
# ---- wavefront loop
put(edit(block("pic_cuda.jl", "function _cuda_pic_collide_wavefront!(", 8),
    "            timing = _cuda_pic_timing_stats()\n" => "            ST<collide: enter>\n            timing = _cuda_pic_timing_stats()\n",
    "            for batch in batches\n" => "            ST<collide: setup>\n            for batch in batches\n",
    "                    pair_count += length(indexed)\n" => "                    ST<batch: pair records>\n                    pair_count += length(indexed)\n",
    "                    compute_luminosity && (luminosity += lum)\n                    _cuda_pic_add_time!(timing, :interaction, t_interaction)\n                    _cuda_nvtx_pop(CUDABackend, pair_range)\n                    t_reclaim = time_ns()\n                    _cuda_pic_maybe_reclaim(pair_count, reclaim_policy)\n                    _cuda_pic_add_time!(timing, :reclaim, t_reclaim)\n                    continue\n" =>
    "                    compute_luminosity && (luminosity += lum)\n                    _cuda_pic_maybe_reclaim(pair_count, reclaim_policy)\n                    ST<batch: memory query>\n                    continue\n",
    "            CUDA.synchronize(CUDA.stream())\n            _cuda_pic_report_dropped(workspace)\n" =>
    "            ST<collide: memory query>\n            CUDA.synchronize(CUDA.stream())\n            _cuda_pic_report_dropped(workspace)\n            ST<collide: drop count WAIT>\n"))
put(edit(block("pic_cuda.jl", "function _cuda_pic_collide!(", 8),
    "                _cuda_pic_release_plans!(workspace)\n" => "                _cuda_pic_release_plans!(workspace)\n                ST<collide: plans returned>\n"))
put(edit(block("pic_cuda.jl", "function _cuda_pic_prepare_interaction_wavefront_indexed!(", 8),
    "            T = eltype(rep1.x)\n" => "            ST<batch: workspace views>\n            T = eltype(rep1.x)\n",
    "            for n in 1:npairs\n                item = valid[n]\n                center1 = T(item.p1.center)\n                center2 = T(item.p2.center)\n                sL12 = half * (center1 - T(item.p2.lb))\n                sR12 = half * (center1 - T(item.p2.rb))\n                sL21 = half * (center2 - T(item.p1.lb))\n                sR21 = half * (center2 - T(item.p1.rb))\n                blocks1" =>
    "            ST<bounds: init submit>\n            for n in 1:npairs\n                n > 1 && ST<bounds: pair submit>\n                item = valid[n]\n                center1 = T(item.p1.center)\n                center2 = T(item.p2.center)\n                sL12 = half * (center1 - T(item.p2.lb))\n                sR12 = half * (center1 - T(item.p2.rb))\n                sL21 = half * (center2 - T(item.p1.lb))\n                sR21 = half * (center2 - T(item.p1.rb))\n                blocks1",
    "            if compute_luminosity\n                CUDA.@cuda threads=block_cap" => "            ST<bounds: pair submit>\n            if compute_luminosity\n                CUDA.@cuda threads=block_cap",
    "            copyto!(wf.bounds_host, 1, wf.bounds, 1, length(wf.bounds))\n" =>
    "            ST<bounds: finalize submit>\n            copyto!(wf.bounds_host, 1, wf.bounds, 1, length(wf.bounds))\n            ST<bounds: readback WAIT>\n"))
put(edit(block("pic_cuda.jl", "function _cuda_pic_wavefront_luminosity_indexed(", 8),
    "            npairs = length(valid)\n" => "            ST<green: cache lookup>\n            npairs = length(valid)\n",
    "            scale_host = Vector{T}(undef, npairs)\n" => "            ST<lumi: views and clear>\n            scale_host = Vector{T}(undef, npairs)\n",
    "                    q2, Int32(n), rep2.x, rep2.px, rep2.y, rep2.py, item.idx2, s2,\n                    xmin, ymin, hx, hy, Int32(nx + 1), Int32(ny + 1), method_code,\n                )\n" =>
    "                    q2, Int32(n), rep2.x, rep2.px, rep2.y, rep2.py, item.idx2, s2,\n                    xmin, ymin, hx, hy, Int32(nx + 1), Int32(ny + 1), method_code,\n                )\n                ST<lumi: pair submit>\n",
    "            blocks_per_pair = cld(" => "            ST<lumi: scale upload>\n            blocks_per_pair = cld(",
    "            luminosity = sum(wf.luminosity_overlap_partials)\n" =>
    "            ST<lumi: overlap submit>\n            luminosity = sum(wf.luminosity_overlap_partials)\n            ST<lumi: sum WAIT>\n"))
put(edit(block("pic_cuda.jl", "function _cuda_pic_solve_wavefront_fields_indexed_batched_fft!(", 8),
    "            fill!(charge, zero(T))\n" => "            ST<field: enter>\n            fill!(charge, zero(T))\n",
    "            t_deposit = time_ns()\n" => "            ST<field: clear submit>\n            t_deposit = time_ns()\n",
    "                hy_host[offset + 4] = hy21\n" => "                hy_host[offset + 4] = hy21\n                ST<field: deposit pair submit>\n",
    "            copyto!(wf.hy, hy_host)\n" => "            copyto!(wf.hy, hy_host)\n            ST<field: cell size upload>\n",
    "            spectral = _cuda_pic_forward_fft!(wf.spectral, wf.plans, charge)\n" =>
    "            spectral = _cuda_pic_forward_fft!(wf.spectral, wf.plans, charge)\n            ST<fft: forward submit>\n",
    "            phi_batch = _cuda_pic_inverse_fft!(charge, wf.plans, spectral)\n" =>
    "            ST<field: green stack and multiply submit>\n            phi_batch = _cuda_pic_inverse_fft!(charge, wf.plans, spectral)\n            ST<fft: inverse submit>\n",
    "            return phi_batch, wf.Ex, wf.Ey\n" => "            ST<field: derivative submit>\n            return phi_batch, wf.Ex, wf.Ey\n"))
put(edit(block("pic_cuda.jl", "function _cuda_pic_interaction_wavefront_indexed_batched_fft!(", 8),
    "            for n in 1:npairs\n                item = valid[n]\n                if solver.green_cache\n" =>
    "            ST<bounds: meshes on host>\n            for n in 1:npairs\n                item = valid[n]\n                if solver.green_cache\n",
    "                    stream,\n                )\n            end\n            CUDA.synchronize(stream)\n" =>
    "                    stream,\n                )\n                ST<kick: pair submit>\n            end\n            CUDA.synchronize(stream)\n            ST<kick: WAIT>\n"))
