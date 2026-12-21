#=
GATE-CUDA-ARM: args smoke mixed ; verdict "TURN-VALUE REFRESH COMPLETE cpu+cuda"

Measure a stage 1a turn. Run at the project root on a quiet GPU machine.
  julia --startup-file=no --project=. --threads=4 profiling/turn_value_refresh.jl
No environment switches. Optional "smoke" uses 257 particles. Pass "mixed" or "crab" to limit the roster.
Use "host" for a CPU-only repeat of the timed arms.
The production point is 10^4 macroparticles on four CPU workers, 10^6 on
CUDA. Both arms track identical numbers, one through a constant program.
Time the actual row and host preparation outside tracking after warmup.
The task clock includes CUDA synchronization at complete turn boundaries.
Alternate plain/program windows, compare their final coordinates exactly.
=#
using Octopus, Statistics, SHA
import CUDA
const O = Octopus

function fixture(T, count, dynamic)
    source = TurnProgram(fill(0.01,3); name="phase")
    x = dynamic ? source : 0.01
    crab = ThinCrabCavitySpec{1,T}(394e6; strengthX=(1e-5,),phase=(x,))
    drift = DriftSpec{T}(L=0.01)
    if count == 7
        ref = ReferenceParticle(:proton; E0=2.5e9)
        return (drift, crab,
                Linear6DSpec{T}(; beta1=(1.0,1.0,1.0),dmu=(x,0.1,0.04)),
                ThinRFCavitySpec{T}(; harmon=1,voltage=2e3,phase=x,reference=ref),
                RFCavitySpec{T}(; L=0.2,frequency=197e6,voltage=2e3,phase=x,reference=ref),
                CrabCavitySpec{T}(; L=0.2,frequency=394e6,voltageX=2e3,phase=x,reference=ref),
                GaussianStrongBeamSpec{T}(; beta=(1.,1.),sigma=(x,0.02), kbb=1e-10,ns=3,sigz=0.02))
    end
    return Tuple(i <= 20 && isodd(i) ? crab : drift for i in 1:count)
end

function refresh(plan,line,ctx)
    O._refresh_plan!(plan,nothing,ctx.turn)
    if line isa Tuple
        return O._segment_update(line,ctx,nothing,nothing)
    end
    O._refresh_segment!(line,ctx,nothing)
    return nothing
end

# Store a returned short tuple into its typed cell, as the general loop
# does. Keep a live read of that result in the timed loop.
function cost!(cell,plan,ctx,n)
    start = time_ns()
    for _ in 1:n
        op = refresh(plan,cell[],ctx)
        op === nothing || (cell[] = op)
    end
    return (time_ns()-start)/n
end

function preparation(task,rep,policy)
    p = O._turn_plan(task)
    elems = O._physics_line(task.runtime_entries_cache[][1])
    ctx = TrackingContext()
    resolved = O._resolve_execution_policy(policy,rep)
    line = O._prepare_segment(rep,elems,resolved,ctx)
    return p, Ref(line === nothing ? elems : line), ctx
end
function sample(p,cell,ctx)
    for _ in 1:3
        cost!(cell,p,ctx,100)
    end
    bytes = minimum(@allocated(cost!(cell,p,ctx,100)) for _ in 1:5)
    ns = median(cost!(cell,p,ctx,1000) for _ in 1:9)
    O._restore_plan!(p)
    return bytes,ns
end

# Measure adaptation directly, including the store of the converted
# kernel argument. The original and prepared forms must contain the same
# data. A function barrier keeps the element tuple type concrete.
Base.@noinline function convert_once!(result, input)
    result[] = CUDA.cudaconvert(input[])
    return nothing
end
function conversion(piece)
    x,y = Ref(piece.host),Ref(piece.ready)
    result = Ref(CUDA.cudaconvert(x[]))
    @assert isequal(result[],CUDA.cudaconvert(y[]))
    function timed(input)
        for _ in 1:3
            convert_once!(result,input)
        end
        return median(1:5) do _
            start = time_ns()
            for _ in 1:100
                convert_once!(result,input)
            end
            (time_ns()-start)/100
        end
    end
    return timed(x),timed(y)
end
function conversion_times(line)
    line isa O._DeviceRuns && return conversion_times(first(line.runs))
    raw,ready = 0.0,0.0
    for piece in line.pieces
        a,b = conversion(piece)
        raw += a
        ready += b
    end
    return raw,ready
end

function one(T,count,device,smoke)
    n = smoke ? 257 : device ? 10^6 : 10^4
    policy = device ? CUDAExecutionPolicy() : CPUThreadsExecutionPolicy(threads=4)
    arrays = ntuple(i -> T[sin(j*0.017+i)*1e-6 for j in 1:n],6)
    fresh() = Phase6DRep(map(a -> device ? CUDA.CuArray(a) : copy(a),arrays)...)
    make(flag) = TrackingTask(fixture(T,count,flag);policy,record_turn_times=true,loss_report=false)
    tasks = (make(false),make(true))
    beams = (fresh(),fresh())
    data = (Float64[],Float64[])
    for i in 1:2
        audit = with_execution_audit(()->execute!(tasks[i],beams[i];turns=2))
        receipts = execution_receipts(audit)
        @assert any(r->r.consumer === :turn_values,receipts) == (i==2)
        if device
            launches = filter(r->r.consumer === :cuda_fused_launch,receipts)
            @assert length(launches) == 2 && all(r->r.backend === CUDABackend,launches)
        else
            @assert Threads.nthreads(:default) == 4
        end
    end
    @assert O._turn_plan(tasks[1]) === nothing
    prep = preparation(tasks[2],beams[2],policy)
    plan = first(prep)
    dynamic = count == 7 ? 6 : 10
    @assert length(plan.row.sources) == 1 && length(plan.bindings) == dynamic
    raw,ready = device ? conversion_times(prep[2][]) : (missing,missing)
    bytes,host = sample(prep...)
    for w in 1:(smoke ? 2 : 6)
        for i in (isodd(w) ? (1,2) : (2,1))
            execute!(tasks[i],beams[i];turns=smoke ? 2 : 6)
            append!(data[i],turn_timings(tasks[i]))
        end
    end
    x,y = map(b -> map(Array,coordinate_arrays(b)),beams)
    @assert all(a -> all(isfinite,a),x) && isequal(x,y)
    digest = bytes2hex(sha256(reinterpret(UInt8,vcat(x...))))
    bare,live = map(t -> median(t)*1e9,data)
    println(join((device ? "cuda" : "cpu",T,n,count,dynamic,bytes,host,raw,ready,bare,live,100host/live,
                  100*(live/bare-1),digest),'\t'))
    flush(stdout)
end

function main()
    all(a -> a in ("smoke","mixed","crab","host"),ARGS) || error("expected smoke, mixed, crab or host")
    counts = "mixed" in ARGS ? (7,) : "crab" in ARGS ? (40,130,300) : (7,40,130,300)
    devices = "host" in ARGS ? (false,) : (false,true)
    "host" in ARGS || CUDA.functional() || error("CUDA required")
    println("backend\ttype\tn\tlength\tdynamic\tbytes_per_100\thost_ns\tconvert_raw_ns\tconvert_ready_ns\tplain_ns\tlive_ns\thost_pct\ttotal_pct\tdigest")
    for device in devices, T in (Float32,Float64), count in counts
        one(T,count,device,"smoke" in ARGS)
    end
    if "smoke" in ARGS && true in devices
        println("TURN-VALUE REFRESH COMPLETE cpu+cuda")
    end
end
main()
