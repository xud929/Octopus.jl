using Octopus
import CUDA
const O = Octopus
@assert CUDA.functional()
set_global_rng!(seed=0x5eed,method=:philox)
println("Julia ", VERSION, " threads=", Threads.nthreads(), " CUDA.jl ",pkgversion(CUDA)," runtime=",CUDA.runtime_version()," ", CUDA.name(CUDA.device()))
noisy = ThinRFCavitySpec{Float64}(197.0e6; strength=1.0e-4*(1+WhiteNoise(5e-3; rng_id=6804)), gamma0=100.0)
cav = compile_runtime(noisy)
rad = compile_runtime(LumpedRadSpec{Float64}(; damping_turns=(4000.,4000.,2000.), beta=(0.8,0.072,90.),alpha=(0.,0.,0.),emit=(1e-8,1e-9,1e-6)))
println("nominal=",cav.inner===cav.base, " ",typeof(cav.inner)," draw=", O._counter_draw_type(cav,Float16), " rad=", O._counter_draw_type(rad,Float16))
function runprobe(label, T, elem; task=false)
    r = Phase6DRep(ntuple(d -> CUDA.CuArray(T[1e-4*d*i for i in 1:3]), 6)...)
    saved=map(Array,coordinate_arrays(r))
    policy=CUDAExecutionPolicy()
    println(label, " ",T," ",O._resolve_execution_policy(policy,r))
    err = try
        if task
            execute!(TrackingTask((elem,);policy),r;turns=1)
        else
            track!(r,elem,1;policy)
        end
        CUDA.synchronize()
        nothing
    catch e
        e
    end
    after=map(Array,coordinate_arrays(r))
    println("unchanged=",isequal(saved,after), " result=",err===nothing ? repr(after) : string(nameof(typeof(err))," ",first(sprint(showerror,err),500)))
    flush(stdout)
end
runprobe("bare",Float16,cav)
runprobe("nominal",Float16,cav.inner)
runprobe("radiation",Float16,rad)
runprobe("task",Float16,noisy;task=true)
runprobe("matched",Float64,cav)
runprobe("matched repeat",Float64,cav)
runprobe("task matched",Float64,noisy;task=true)
runprobe("marker",Float32,compile_runtime(MarkerSpec()))
