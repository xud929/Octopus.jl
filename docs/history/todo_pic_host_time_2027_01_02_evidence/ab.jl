# The repaired tree, with its original expressions behind switches, in one process.
# The methods below are the ones the repair added or changed on this route. Arm "new" is the repair. The others keep the
# slicing scratch for the collector, as the base does. "plans" keeps plans, "packed" packs long launches, "old" does neither.
# ARGS: budget in seconds, precision, arms, tag. PIC_KIND=gpic selects the hybrid, PIC_CACHE=false turns the Green cache off.
include("common.jl")
const BUDGET = something(tryparse(Float64, get(ARGS, 1, "180")), 180.0)
const TT = get(ARGS, 2, "Float32") == "Float64" ? Float64 : Float32
const ARMS = String.(split(get(ARGS, 3, "old,new"), ","))
const TAG = get(ARGS, 4, "ab")
const SPAN = parse(Int, get(ENV, "PIC_SPAN", "10"))
const CACHE = get(ENV, "PIC_CACHE", "true") == "true"
const KIND = Symbol(get(ENV, "PIC_KIND", "pic"))
const GRID = parse(Int, get(ENV, "PIC_GRID", "128"))
const P = Octopus
Core.eval(P, quote
    const OLD_FFT = Ref(false); const OLD_LAUNCH = Ref(false); const OLD_SCRATCH = Ref(false)
    const NEW_FORWARD = Ref(0); const OLD_FORWARD = Ref(0); const PACKED = Ref(0); const UNPACKED = Ref(0)
    function _cuda_pic_forward_fft!(spectral, plans, planes)
        OLD_FFT[] && (OLD_FORWARD[] += 1; return fft(planes, (1, 2)))
        NEW_FORWARD[] += 1
        spectral .= planes
        _cuda_pic_plan!(plan_fft!, plans, spectral) * spectral
        return spectral
    end
    function _cuda_pic_inverse_fft!(charge, plans, spectral)
        OLD_FFT[] && return real(ifft(spectral, (1, 2)))
        _cuda_pic_plan!(plan_bfft!, plans, spectral) * spectral
        scale = one(eltype(charge)) / (size(charge, 1) * size(charge, 2))
        charge .= real.(spectral) .* scale
        return charge
    end
end)
let txt = read(joinpath(dirname(pathof(P)), "tasks", "strongstrong", "pic_cuda.jl"), String)
    a = first(findfirst("        @inline function _cuda_launch_capped!(", txt)); b = last(findnext("\n        end\n", txt, a))
    body = txt[a:b]; at = "N >= 32 && return"
    @assert length(findall(at, body)) == 1
    Core.eval(P, Meta.parse(replace(body, at => "N >= 32 && (OLD_LAUNCH[] ? (UNPACKED[] += 1) : (PACKED[] += 1)); N >= 32 && !OLD_LAUNCH[] && return")))
end
let txt = read(joinpath(dirname(pathof(P)), "tasks", "strongstrong", "pic_cuda.jl"), String), at = "CUDA.unsafe_free!("
    for (head, n) in (("_cuda_indices_from_mask(mask)", 2), ("_cuda_slices_from_boundaries(", 1))
        a = first(findfirst("        function " * head, txt)); b = last(findnext("\n        end\n", txt, a))
        @assert length(findall(at, txt[a:b])) == n
        Core.eval(P, Meta.parse(replace(txt[a:b], at => "OLD_SCRATCH[] || " * at)))
    end
end
# The plan cache of CUDA.jl: collections it asks for and plans it builds.
const CC_ = parentmodule(CUDA.HandleCache)
const POP_GC = Ref(0); const NEWPLAN = Ref(0)
let txt = read(joinpath(dirname(pathof(CC_)), "utils", "cache.jl"), String)
    a = first(findfirst("function Base.pop!(cache::HandleCache", txt)); b = last(findnext("\nend\n", txt, a))
    body = replace(txt[a:b], "GC.gc(false)" => "(Main.POP_GC[] += 1; GC.gc(false))", "handle = cache.ctor(key)" => "Main.NEWPLAN[] += 1; handle = cache.ctor(key)")
    Core.eval(CC_, Meta.parse(body))
end
counts() = (POP_GC[], NEWPLAN[], P.OLD_FORWARD[], P.NEW_FORWARD[], P.UNPACKED[], P.PACKED[])
function arm!(a)
    P.OLD_FFT[] = a in ("old", "packed"); P.OLD_LAUNCH[] = a in ("old", "plans"); P.OLD_SCRATCH[] = a != "new"
end
header()
function window(round, a, c, turns)
    arm!(a); g = Base.gc_num().pause; n0 = counts()
    w = @timed execute!(c.task, c.bs...; turns)
    tt = turn_timings(c.task); n = (counts() .- n0) ./ turns
    @assert length(tt) == turns && all(b -> count_dead(b) == 0, c.bs)
    round > 0 || return nothing
    @printf("window\t%d\t%s\twall %.3f\tmedian %.3f\tmin %.3f\tmax %.3f\tgc %.3f\tngc %.2f\tMB %.3f\tcompile %.3f\tplangc %.2f\tnewplans %.2f\toldfft %.1f\tnewfft %.1f\tunpacked %.1f\tpacked %.1f\tcachedGB %.2f\tactive %d\tload %s\n",
            round, a, 1e3w.time / turns, 1e3median(tt), 1e3minimum(tt), 1e3maximum(tt), 1e3w.gctime / turns, (Base.gc_num().pause - g) / turns,
            w.bytes / turns / 1e6, w.compile_time, n..., CUDA.cached_memory() / 1e9, length(CUDA.cuFFT.idle_handles.active_handles), loadavg())
    println("turns\t", round, "\t", a, "\t", join((@sprintf("%.2f", 1e3t) for t in tt), ",")); flush(stdout)
end
const CTX = Dict(a => context(TT; cache=CACHE, kind=KIND, grid=GRID) for a in ARMS)
for a in ARMS; window(0, a, CTX[a], PREP); end
println("# ready after ", round(time() - T_START; digits=1), " s"); flush(stdout)
for r in 1:60
    time() - T_START > BUDGET && break
    for a in (isodd(r) ? ARMS : reverse(ARMS)); window(r, a, CTX[a], SPAN); end
end
println("# end load ", loadavg(), " gpu ", gpu_clients(), " elapsed ", round(time() - T_START; digits=1))
