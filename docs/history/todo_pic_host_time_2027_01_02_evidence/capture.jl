# U6 GPU probe 1. Every kernel of 32+ arguments, captured at its real launch on its real route: registers, ceiling, memory of the
# plain and of the packed form; a bitwise comparison of one launch of each on the same inputs; then the cap's warning and receipt
# of both forms with kick_threads = 1024.  ARGS: beam type, solver type
using Octopus, Test, Logging; import CUDA
const O = Octopus; const T0 = time()
const TB = get(ARGS, 1, "Float64") == "Float32" ? Float32 : Float64
const TS = get(ARGS, 2, "Float32") == "Float32" ? Float32 : Float64
const ONLY = length(ARGS) > 2 ? parse.(Int, split(ARGS[3], ",")) : collect(1:10)
Core.eval(O, :(const U6_PACK = Ref(true); const U6_HOOK = Ref{Any}(nothing)))
let txt = read(joinpath(pkgdir(O), "src", "tasks", "strongstrong", "pic_cuda.jl"), String)
    a = first(findfirst("        @inline function _cuda_launch_capped!(", txt)); b = last(findnext("\n        end\n", txt, a))
    body = txt[a:b]; at = "N >= 32 && return"
    @assert length(findall(at, body)) == 1
    Core.eval(O, Meta.parse(replace(body, at => "N >= 32 && U6_HOOK[] !== nothing && Base.invokelatest(U6_HOOK[], f, launch, stream, args)\n N >= 32 && U6_PACK[] && return")))
end
println("# ", pathof(O), " bounds ", Base.JLOptions().check_bounds, " beams ", TB, " solver ", TS)
const SEEN = Dict{Any,Int}()
short(T) = replace(string(T), "CUDA.CUDACore." => "", "CuDeviceArray" => "Cu", "Tuple" => "Tu")
dense(a) = a isa CUDA.CuArray && ndims(a) == 1 && eltype(a) <: AbstractFloat
function hook(f, launch, stream, args)
    key = (f, typeof(args))
    n = get(SEEN, key, 0); SEEN[key] = n + 1
    n == 0 || return nothing
    k1 = CUDA.@cuda launch = false f(args...)
    pk = O._CUDAPackedKernel(f); packs = O._cuda_packs(args)
    k2 = CUDA.@cuda launch = false pk(packs...)
    CUDA.synchronize()
    coords = [a for a in args if dense(a)]; uniq = unique(a -> pointer(a), coords)
    keep = map(copy, uniq)
    th = min(launch.threads, CUDA.maxthreads(k1), CUDA.maxthreads(k2)); bl = cld(launch.threads * launch.blocks, th)
    k1(args...; threads=th, blocks=bl); CUDA.synchronize(); CUDA.synchronize(CUDA.stream()); o1 = map(Array, uniq)
    foreach(copyto!, uniq, keep); CUDA.synchronize()
    k2(packs...; threads=th, blocks=bl); CUDA.synchronize(); o2 = map(Array, uniq)
    foreach(copyto!, uniq, keep); CUDA.synchronize()
    moved = count(i -> o1[i] != Array(keep[i]), eachindex(uniq))
    same = all(isequal(o1[i], o2[i]) for i in eachindex(uniq))
    println("kernel\t", nameof(f), "\targs ", length(args), "\tregs ", CUDA.registers(k1), " ", CUDA.registers(k2), "\tmaxthreads ", CUDA.maxthreads(k1), " ", CUDA.maxthreads(k2),
            "\tmemory ", CUDA.memory(k1), " ", CUDA.memory(k2), "\tbitwise same ", same, "\tarrays moved ", moved, " of ", length(uniq), "\tthreads ", th, " blocks ", bl)
    println("types\t", nameof(f), "\t", join(unique(short.(map(a -> Core.Typeof(CUDA.cudaconvert(a)), args))), " ; "))
    flush(stdout); return nothing
end
const sl = LongitudinalSlicing(nslices=3, method=:normal_quantile)
const pol = CUDAExecutionPolicy()
mkb() = Beam(2000, pol, TB; beta=(0.55, 0.056, 12.7), alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7),
             cutoff=5.0, rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
const KT = (CUDAPICLaunchConfig(kick_threads=1024),)
pic(; kw...) = PICPoissonSolver{TS}(; slicing=sl, grid=(16, 16), longitudinal_kick=true, backend_configurations=KT, kw...)
gpic(; kw...) = GaussianPICPoissonSolver{TS}(; slicing=sl, grid=(16, 16), longitudinal_kick=true, backend_configurations=KT, kw...)
const ROUTES = Any[
    "pic indexed" => () -> pic(), "pic indexed transverse" => () -> pic(longitudinal_kick=false),
    "pic gathered quadratic" => () -> pic(cuda_indexed_wavefront=false, slice_interpolation=:quadratic),
    "pic sequential quadratic, plane" => () -> pic(batch_mode=:sequential, cuda_batch_fft=false, cuda_async=false, slice_interpolation=:quadratic),
    "pic sequential node" => () -> pic(batch_mode=:sequential, cuda_batch_fft=false, cuda_async=false, interaction_grid=:node),
    "gpic indexed" => () -> gpic(), "gpic indexed transverse" => () -> gpic(longitudinal_kick=false),
    "gpic gathered" => () -> gpic(cuda_indexed_wavefront=false, coupling_tol=Inf), "gpic gathered transverse" => () -> gpic(cuda_indexed_wavefront=false, longitudinal_kick=false, coupling_tol=Inf),
    "gpic sequential" => () -> gpic(batch_mode=:sequential, coupling_tol=Inf)]
function once(mk, packed)
    O.U6_PACK[] = packed
    set_global_rng!(seed=123, method=:philox)
    task = StrongStrongTask((StrongStrongCollision(:ip; poisson_solver=mk()),), (StrongStrongCollision(:ip; poisson_solver=mk()),); policy=pol)
    audit = ExecutionAudit()
    logs, _ = Test.collect_test_logs(; min_level=Logging.Warn) do
        with_execution_audit(audit) do; execute!(task, mkb(), mkb(); turns=1); end
    end
    w = [(l.id, get(Dict(l.kwargs), :maxlog, nothing), l.message) for l in logs if occursin("launch threads reduced", string(l.message))]
    r = [x.values for x in execution_receipts(audit) if x.consumer === :cuda_strong_strong_thread_cap]
    return w, r
end
for i in ONLY
    (name, mk) = ROUTES[i]
    try
        O.U6_HOOK[] = hook; wp, rp = once(mk, true)
        O.U6_HOOK[] = nothing; wo, ro = once(mk, false); wp2, rp2 = once(mk, true)
        println("cap\t", name, "\twarnings same ", wo == wp2 == wp, " n ", length(wo), "\treceipts same ", ro == rp2 == rp, " n ", length(ro), "\t", unique(ro), "\t", [(x[1], x[2]) for x in unique(wo)])
        i == 1 && println("text\t", isempty(wp) ? "none" : wp[end][3])
    catch e
        println("FAILED\t", name, "\t", first(sprint(showerror, e), 500))
    end
    flush(stdout)
end
println("# seconds ", round(time() - T0; digits=1))
