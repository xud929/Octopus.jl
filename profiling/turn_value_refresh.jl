#=
GATE-CUDA-ARM: args smoke mixed ; verdict "TURN-VALUE REFRESH COMPLETE cpu+cuda"

Measure turn refresh and complete turns. Run at the project root on a quiet GPU machine.
  julia --startup-file=no --project=. --threads=4 profiling/turn_value_refresh.jl
No environment switches. Optional "smoke" uses 257 particles. Pass "mixed", "crab" or "nested" to limit the roster.
The crab grid uses 1, 10 and 50 varying phases (where they fit) on lines of
40, 130 or 300 entries. The nested case includes turns behind static frames.
The TSV reports medians in ns, allocation bytes per 100 refreshes and the
raw samples in execution order. The one-turn window wall time includes setup.
The host target (strictly below 1%) applies to production CUDA rows only.
Record every miss. Wall times are diagnostic and are never CI thresholds.
Use "host" or "device" to repeat a single backend.
The production point is 10^4 macroparticles on four CPU workers, 10^6 on
CUDA. Both arms track identical numbers, one through a constant program.
Time the actual row and host preparation outside tracking after warmup.
The task clock includes CUDA synchronization at complete turn boundaries.
Alternate plain/program windows, compare their final coordinates exactly.
=#
using Octopus, Statistics, SHA
import CUDA
const O = Octopus

function fixture(T, count, active, dynamic; fixed_shape=true)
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
    if count == 8
        # Keep both arms on the same GPU specialization. A static skew
        # term prevents a zero normal coefficient from dropping an order.
        # The separate device control also runs the zero-skew case.
        skew = fixed_shape ? 0.001 : 0.0
        group = BeamLine("doublet", QuadrupoleSpec{T}(; L=0.10, k1=0.2+x, k1s=skew),
                         CorrectorSpec{T}(; L=0.01, hkick=1e-5*x),
                         QuadrupoleSpec{T}(; L=0.10, k1=-0.2-x, k1s=skew); x_offset=1e-6)
        return (drift, BeamLine("girder",group; ref_tilt=1e-3), drift,
                SolenoidSpec{T}(; L=0.2, ks=x), ThinSextupoleSpec{T}(; k2l=x, k2sl=skew),
                CrabDispersionSpec{T}(; zeta1=x), crab, drift)
    end
    return Tuple(i <= 2active && isodd(i) ? crab : drift for i in 1:count)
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

function digest_pair(beams)
    x,y = map(b -> map(Array,coordinate_arrays(b)),beams)
    @assert all(a -> all(isfinite,a),x) && isequal(x,y)
    return bytes2hex(sha256(reinterpret(UInt8,vcat(x...))))
end

function windows(tasks,beams,turns,reps)
    data = (Float64[],Float64[])
    wall = (Float64[],Float64[])
    for w in 1:reps
        for i in (isodd(w) ? (1,2) : (2,1))
            start = time_ns()
            execute!(tasks[i],beams[i];turns)
            elapsed = time_ns()-start
            times = turn_timings(tasks[i])
            @assert length(times) == turns
            append!(data[i],times .* 1e9)
            push!(wall[i],elapsed/turns)
        end
    end
    return data,wall,digest_pair(beams)
end

function one(T,count,active,device,smoke)
    n = smoke ? 257 : device ? 10^6 : 10^4
    policy = device ? CUDAExecutionPolicy() : CPUThreadsExecutionPolicy(threads=4)
    arrays = ntuple(i -> T[sin(j*0.017+i)*1e-6 for j in 1:n],6)
    fresh() = Phase6DRep(map(a -> device ? CUDA.CuArray(a) : copy(a),arrays)...)
    make(flag) = TrackingTask(fixture(T,count,active,flag);policy,record_turn_times=true,loss_report=false)
    tasks = (make(false),make(true))
    beams = (fresh(),fresh())
    for i in 1:2
        audit = with_execution_audit(()->execute!(tasks[i],beams[i];turns=2))
        receipts = execution_receipts(audit)
        rows = filter(r->r.consumer === :turn_values,receipts)
        if i == 2
            row = only(rows).values
            @assert row.fills == 2 && length(row.fields) == active && row.sources == 1
        else
            @assert isempty(rows)
        end
        if device
            launches = filter(r->r.consumer === :cuda_fused_launch,receipts)
            @assert length(launches) == 2 && all(r->r.backend === CUDABackend,launches)
        else
            @assert any(r->r.consumer === :cpu_logical_workers &&
                r.values.workers == r.values.pool_threads == 4,receipts)
        end
    end
    @assert O._turn_plan(tasks[1]) === nothing
    @assert !O._line_needs_refresh(typeof(O._physics_line(tasks[1].runtime_entries_cache[][1])))
    @assert all(t -> length(t.elements) == count, tasks)
    prep = preparation(tasks[2],beams[2],policy)
    plain = preparation(tasks[1],beams[1],policy)
    @assert length(first(prep).row.sources) == 1 && length(first(prep).bindings) == active
    raw,ready = device ? conversion_times(prep[2][]) : (missing,missing)
    raw0,ready0 = device ? conversion_times(plain[2][]) : (missing,missing)
    bytes,host = sample(prep...)
    reps = smoke ? 2 : 6
    data,wall,digest = windows(tasks,beams,reps,reps)
    _,short,short_digest = windows(tasks,beams,1,reps)
    bare,live = median.(data)
    single0,single1 = median.(short)
    share = 100host/live
    verdict = !device || smoke ? "diagnostic" : share < 1 ? "met" : "miss"
    samples(x) = join(round.(Int,x),',')
    println(join((device ? "cuda" : "cpu",T,n,count,active,bytes,host,raw,ready,bare,live,share,
                  100*(live/bare-1),digest,verdict,raw0,ready0,single0,single1,100*(single1/single0-1),
                  short_digest,samples.(data)...,samples.(wall)...,samples.(short)...),'\t'))
    flush(stdout)
    return bytes == 0
end

function main()
    all(a -> a in ("smoke","mixed","crab","nested","host","device"),ARGS) ||
        error("expected smoke, mixed, crab, nested, host or device")
    modes = filter(a->a in ("mixed","crab","nested"),ARGS)
    length(modes) <= 1 || error("choose one fixture family")
    requested(s) = isempty(modes) || only(modes) == s
    grid = Tuple{Int,Int}[]
    requested("mixed") && push!(grid,(7,6))
    requested("nested") && push!(grid,(8,7))
    if requested("crab")
        for count in (40,130,300), active in (1,10,50)
            2active <= count && push!(grid,(count,active))
        end
    end
    "host" in ARGS && "device" in ARGS && error("choose one backend or omit both")
    devices = "host" in ARGS ? (false,) : "device" in ARGS ? (true,) : (false,true)
    "host" in ARGS || CUDA.functional() || error("CUDA required")
    println(stderr, "source=", pathof(O), ", Julia=", VERSION, ", pool=", Threads.nthreads(:default),
            ", GPU=", true in devices ? CUDA.name(CUDA.device()) : "inactive")
    println(join(split("backend type n length dynamic bytes_per_100 host_ns convert_raw_ns convert_ready_ns " *
          "plain_ns live_ns host_pct total_pct digest target plain_raw_ns plain_ready_ns short_plain_ns " *
          "short_live_ns short_pct short_digest plain_turns live_turns plain_windows live_windows plain_singles live_singles"),'\t'))
    ok = true
    for device in devices, T in (Float32,Float64), (count,active) in grid
        ok &= one(T,count,active,device,"smoke" in ARGS)
    end
    ok || error("host refresh allocated, see bytes_per_100")
    if "smoke" in ARGS && length(devices) == 2
        println("TURN-VALUE REFRESH COMPLETE cpu+cuda")
    end
end
abspath(PROGRAM_FILE) == (@__FILE__) && main()
