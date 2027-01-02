# Device time per kernel on the repaired tree, old and new expressions. ARGS: precisions, kinds
include_string(Main, first(split(read(joinpath(@__DIR__, "ab.jl"), String), "header()\n")), joinpath(@__DIR__, "ab.jl"))
const tools = only(m for m in values(Base.loaded_modules) if nameof(m) === :CUDATools)
const ev = tools.Profile.CUPTI
header()
function device_only(f)
    cfg = ev.ActivityConfig([ev.CUPTI_ACTIVITY_KIND_CONCURRENT_KERNEL, ev.CUPTI_ACTIVITY_KIND_MEMCPY, ev.CUPTI_ACTIVITY_KIND_MEMSET])
    CUDA.synchronize()
    ev.@enable! cfg begin f(); CUDA.synchronize() end
    tools.Profile.capture(cfg)
end
for kind in Symbol.(split(get(ARGS, 2, "pic"), ",")), T in map(s -> s == "Float64" ? Float64 : Float32, split(get(ARGS, 1, "Float32,Float64"), ","))
    for a in ("old", "new")
        c = context(T; cache=CACHE, kind, grid=GRID); arm!(a)
        execute!(c.task, c.bs...; turns=PREP)
        for r in 1:3
            tl = device_only(() -> execute!(c.task, c.bs...; turns=5)).device
            tot = Dict{String,Tuple{Int,Float64}}()
            for i in eachindex(tl.start)
                k = first(replace(string(tl.name[i]), r"^julia_|_\d+$" => ""), 90)
                n, t = get(tot, k, (0, 0.0)); tot[k] = (n + 1, t + 1e3 * (tl.stop[i] - tl.start[i]) / 5)
            end
            ix = sortperm(tl.start); busy = 0.0; e = -Inf
            for i in ix; busy += max(0.0, tl.stop[i] - max(tl.start[i], e)); e = max(e, tl.stop[i]); end
            println("trace\t", kind, "\t", T, "\t", a, "\t", r, "\tops_per_turn ", length(ix) / 5, "\tbusy_ms_per_turn ", round(1e3busy / 5; digits=3))
            r == 2 && for (k, v) in first(sort(collect(tot); by=x -> -x[2][2]), 14); println("kernel\t", kind, "\t", T, "\t", a, "\t", v[1] / 5, "\t", round(v[2]; digits=4), "\t", k); end
            flush(stdout)
        end
        # the registers of the pair kick, packed or not
        for k in values(CUDA.CUDACore._kernel_instances)
            occursin("kick", string(typeof(k))) && println("registers\t", a, "\t", CUDA.registers(k), "\tmaxthreads ", CUDA.maxthreads(k), "\tmemory ", CUDA.memory(k), "\t", first(string(typeof(k.f)), 90))
        end
    end
end
