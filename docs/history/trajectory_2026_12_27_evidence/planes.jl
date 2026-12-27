# Julia --project=. --threads=4 planes.jl backend=cuda out=<fresh>
# Same 8 inputs, CUDA events, Float64 dense reference and exact controls
# as the frozen sorted experiment. Report peak-normalized errors, no new
# tolerances. Measure each arm in rotating order. TSV on stdout.
include("../diagnostics_2026_12_27_evidence/probe.jl")
include("integer.jl")

# Reuse the frozen independent wall checks and all four reference errors.
# Add the new arm to boundary(), and label its repeat row unambiguously.
function variant(start,stop,changes...)
    path = joinpath(@__DIR__,"../diagnostics_2026_12_27_evidence/probe.jl")
    body = first(split(last(split(read(path,String),start)),stop;limit=2))
    body = start*body
    for (old,new) in changes
        @assert count(old,body) == (old=="\"sorted\"" ? 2 : 1)
        body = replace(body,old=>new)
    end
    include_string(Main,body,path)
end
variant("function boundary(","# A synthetic",
        "function boundary("=>"function walls(",
        "nothing,scratch(T,n,7,7)"=>"nothing,scratch(T,n,7,7),Bins(n,7,7)")
variant("function repeats(","function batch!",
        "function repeats("=>"function fixed_repeat(",
        "\"sorted\""=>"\"fixed\"") # two labels, checked below

function stress(T)
    for n in (1,7,8,31,32,33,255,256,257,170667)
        x = zeros(T,n)
        s = setup(((x,x,x,x),zero(T),1.,1.,T,7,7))
        b = Bins(n+256,7,7)
        fill!(b.loss,NaN)
        for pass in 1:2
            step!(s,b,Val(false))
            q = Array(b.q)
            @assert q[4,4] == UInt64(n)<<scale_bits(n)
            @assert count(!iszero,q)==1 && only(Array(s.w.dropped))==0
            @assert Array(s.w.rho)[4,4]==T(n)
        end
        row("pileup",T,n,scale_bits(n),Array(b.q)[4,4])
    end
end

function bias()
    n = 170667
    for y in (0.,-0.5+0.5/257)
        x = fill(-0.75+2.0^-49,n)
        z = zeros(n)
        s = setup(((x,z,fill(y,n),z),0.,1.,1.,Float64,7,7))
        b = Bins(n,7,7)
        step!(s,b,Val(false))
        units = sum(UInt128,Array(b.q))
        lost = only(Array(s.w.dropped))
        diff = Int128(units)-(Int128(n)<<scale_bits(n))
        @assert diff==(iszero(y) ? 0 : -n) && lost==0
        row("bias",n,scale_bits(n),first(x),y,diff,ldexp(Float64(diff),-scale_bits(n)),lost)
    end
end

function profile3(s,buffers,label,mode)
    beg,fin = CUDA.CuEvent(),CUDA.CuEvent()
    names = (:atomic,:sorted,:fixed)
    clock(b) = event_us(s,b,mode,beg,fin)
    for b in buffers
        clock(b)
        alloc(s,b,mode)
    end
    bytes = map(b -> alloc(s,b,mode),buffers)
    times = zeros(3,18)
    for j in axes(times,2)
        order = isodd(j) ? (1,2,3) : (3,2,1)
        for k in order
            i = mod1(k+j,3)
            times[i,j] = clock(buffers[i])
        end
    end
    @assert all(>(0),times)
    for i in axes(times,1)
        row("clock",label...,mode==Val(true) ? "plane" : "deposit",names[i],
            BATCH,bytes[i]...,median(times[i,:]),times[i,:]...)
    end
end

function plane_sample(family,route,sample)
    a,d,lx,ly,T,nx,ny = sample
    label = (family,T,route)
    n = length(last(a))
    h = digest_arrays(a)
    s = setup(sample)
    ordered,bins = scratch(T,n,nx,ny),Bins(n,nx,ny)
    row("inputs",label...,n,nx,ny,h,scale_bits(n),sum(sizeof,values(ordered)),sizeof(bins.q)+sizeof(bins.loss))
    ref = reference(sample)
    for b in (nothing,ordered)
        repeats(s,b,label,ref)
    end
    _,r,f = fixed_repeat(s,bins,label,ref)
    GC.gc(true)
    for mode in (Val(false),Val(true))
        profile3(s,(nothing,ordered,bins),label,mode)
    end
    @assert digest_arrays(map(Array,s.a))==h
    r,f
end

function run_planes()
    BLAS.set_num_threads(1)
    row("host",VERSION,Threads.nthreads(),BLAS.get_num_threads(),Base.pkgversion(CUDA),
        CUDA.driver_version(),CUDA.runtime_version(),CUDA.name(CUDA.device()))
    @assert NT==256 && CUDA.functional()
    for T in (Float32,Float64)
        stress(T)
        foreach(r->walls(T,r),(:indexed,:gathered))
    end
    bias()
    allow_lost_particles() do
        for T in (Float32,Float64)
            samples = capture(T)
            for r in (:indexed,:gathered)
                plane_sample("api",r,samples[r])
            end
            a,b = large_sample(T)
            @assert plane_sample("flat",:indexed,a)==plane_sample("flat",:gathered,b)
        end
    end
    row("complete","planes")
end
run_planes()
