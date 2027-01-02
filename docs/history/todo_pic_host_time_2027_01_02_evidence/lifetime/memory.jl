# Device memory over many turns. ARGS: solver type, grid, turns, sampling step, [interaction grid]
include("common.jl")
const TT = ARGS[1] == "Float32" ? Float32 : Float64
const G = parse(Int, ARGS[2]); const TURNS = parse(Int, ARGS[3]); const STEP = parse(Int, ARGS[4])
const IG = Symbol(get(ARGS, 5, "slice_pair")); const CACHE = get(ARGS, 6, "cache") == "cache"
bs = pair(1_000_000)
s = PICPoissonSolver{TT}(; slicing=slicing(15), grid=(G, G), longitudinal_kick=true, interaction_grid=IG, green_cache=CACHE)
t = newtask(s)
MB(x) = x / 2^20
@printf("# beams only: used %.0f MiB, reserved %.0f MiB, smi %d MiB\n", MB(CUDA.used_memory()), MB(CUDA.cached_memory()), smi())
done = 0
while done < TURNS
    n = done == 0 ? 1 : done == 1 ? min(STEP, TURNS) - 1 : min(STEP, TURNS - done)
    g0 = Base.gc_num().pause; w = @elapsed execute!(t, bs...; turns=n); gcs = (Base.gc_num().pause - g0) / n
    global done += n
    @printf("turn %4d  used %6.0f  reserved %6.0f  smi %6d MiB  active %3d  idle %3d  keys %3d  plans %d  ms/turn %.1f  collections/turn %.2f\n", done,
            MB(CUDA.used_memory()), MB(CUDA.cached_memory()), smi(), active(), idle(), length(F.idle_handles.idle_handles), nplans(t), 1e3w / n, gcs)
    flush(stdout)
end
# The high-water marks of the driver's pool.
pool = CC.pool_create(CUDA.device())
hi(a) = try MB(CC.attribute(UInt64, pool, a)) catch e; NaN end
@printf("# pool high-water: reserved %.0f MiB, used %.0f MiB\n", hi(CC.MEMPOOL_ATTR_RESERVED_MEM_HIGH), hi(CC.MEMPOOL_ATTR_USED_MEM_HIGH))
# Work areas: the size cuFFT reports for every handle the process owns.
total = 0; byshape = Dict{Any,Vector{Int}}()
size_of(h) = (r = Ref{Csize_t}(0); F.cufftGetSize(h, r); Int(r[]))
for (k, hs) in F.idle_handles.idle_handles, h in hs; push!(get!(() -> Int[], byshape, k[4]), size_of(h)); end
for (k, h) in F.idle_handles.active_handles; push!(get!(() -> Int[], byshape, k[4]), size_of(h)); end
for k in sort(collect(keys(byshape)); by=k -> (length(k), k)); println("# work area ", k, " handles ", length(byshape[k]), " MiB each ", round(MB(byshape[k][1]); digits=2)); end
@printf("# work areas in all: %.0f MiB in %d handles\n", MB(sum(sum, values(byshape))), sum(length, values(byshape)))
for w in workspaces(t), (k, e) in w.wavefront_cache
    e isa NamedTuple || continue
    println("# workspace ", k, " capacity ", e.capacity, ": ", join((string(n, " ", round(MB(sizeof(a)); digits=1)) for (n, a) in pairs(e.arrays) if sizeof(a) > 2^19), ", "), " MiB")
end
GC.gc(); GC.gc(); CUDA.reclaim()
@printf("# after a full collection and reclaim: used %.0f, reserved %.0f, smi %d MiB, active %d, idle %d\n", MB(CUDA.used_memory()), MB(CUDA.cached_memory()), smi(), active(), idle())
println("# elapsed ", round(time() - T0; digits=1))
