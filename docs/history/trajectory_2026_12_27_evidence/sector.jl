# julia --project=. --threads=4 --startup-file=no sector.jl <new-directory>
# Float64 compensated momentum experiment for the order-four eight-cell
# reference. Use the existing scaled row test (limit one) and report errors
# against a 256-bit sector rotation. No tune fit or production overrides.
using Octopus, LinearAlgebra, SHA, Statistics
include("../audit_trajectory_2026_12_27_unit_reports/sector_control.jl")
const SC = SectorControl
const O = Octopus
const N = 8
const K = 1/256
const stage = only(ARGS)
mkdir(stage)
BLAS.set_num_threads(1)
emit(io,x...) = println(io,join(x,'\t'))

# Make an isolated named copy in the module that owns the helpers.
# One FMA per real component, with a precomputed residual of the stored
# cosine. Leave pxr and psr, the rest of the design and all branches alone.
product(p::Float64,c,lo) = fma(p,c,p*lo)
product(p::ComplexF64,c,lo) = complex(product(real(p),c,lo),product(imag(p),c,lo))
function clone_body()
    file = joinpath(pkgdir(O),"src/elements/lattice_magnets.jl")
    src = read(file,String)
    println("lattice_magnets.jl ",bytes2hex(sha256(src)))
    firstbyte = first(only(findall("@inline function _lattice_bend(h::",src)))
    _,nextbyte = Meta.parse(src,firstbyte)
    body = src[firstbyte:prevind(src,nextbyte)]
    for (a,b) in (("_lattice_bend(h::"=>"_probe_sector(lo,h::"),
                  ("dp = px * c + s *"=>"dp = Main.product(px,c,lo) + s *"))
        @assert count(a,body)==1
        body = replace(body,a=>b)
    end
    Base.include_string(O,body,file)
end
clone_body()
residual(m,i) = Float64(cos(BigFloat(m.h)*BigFloat(m.d[i]))-BigFloat(m.design[i].c))
compensated(m,i,v) = O._probe_sector(m.lo[i],m.h,m.b,m.d[i],m.design[i],v...)
function standalone(m,i,v)
    # Substep-only control, outside the timed intervals.
    O._probe_sector(residual(m,i),m.h,m.b,m.d[i],m.design[i],v...)
end

function magnet(spec)
    e = compile_runtime(spec)
    @assert e isa LatticeMagnet{Symplectic6DMap,Float64,2,4}
    @assert e.L==1 && e.h==e.b0==pi/8 && length(e.design)==2
    a,b,u,v = O._forest_ruth_coefficients(Float64) .* (e.L/e.nst)
    m = (;h=e.h,b=e.b0,d=(a,b),k=(u,v),design=e.design,e)
    @assert a>0>b && all(i->e.design[i].c==Float64(cos(BigFloat(e.h)*m.d[i])),1:2)
    merge(m,(;lo=ntuple(i->residual(m,i),2)))
end
function pair(n)
    bend(g) = SBendSpec(L=1.,angle=pi/8,k1=g,nst=n,integrator_order=4,bend_model=:exact)
    f,d,g = bend(0.75),DriftSpec(L=0.25),bend(-0.75)
    line = BeamLine("CF",ntuple(i->(f,d,g,d)[mod1(i,4)],4*N)...)
    a,b = magnet(f),magnet(g)
    @assert a.e.kn[2]==-b.e.kn[2]==0.75 && a.e.nst==b.e.nst==n
    (;line,a,b,drift=compile_runtime(d))
end

# In the reference, widen the compiled kick potential before differentiating
# it. Evaluate its sparse monomials directly, independently of Horner order.
function kick(::typeof(SC.cartesian),m,i,v)
    x,px,y,py,z,pz = v
    L = BigFloat(m.k[i])
    w = isqrt(length(m.e.psi))
    @assert w^2==length(m.e.psi)
    dx = dy = zero(x)
    for (j,a) in enumerate(m.e.psi)
        iszero(a) && continue
        iy,ix = divrem(j-1,w)
        ix>0 && (dx+=BigFloat(a)*ix*x^(ix-1)*y^iy)
        iy>0 && (dy+=BigFloat(a)*iy*x^ix*y^(iy-1))
    end
    (x,px+L*dx,y,py+L*dy,z,pz)
end
kick(step,m,i,v) = O._step_kick(m.e,m.k[i],v...)
function magnet_map(step,m,v)
    v = O._entrance(m.e,v...)
    for _ in 1:m.e.nst
        v = step(m,1,v)
        v = kick(step,m,1,v)
        v = step(m,2,v)
        v = kick(step,m,2,v)
        v = step(m,2,v)
        v = kick(step,m,1,v)
        v = step(m,1,v)
    end
    O._exit(m.e,v...)
end
function drift(::typeof(SC.cartesian),e,v)
    x,px,y,py,z,pz = v
    t = e.L/sqrt((1+pz)^2-px^2-py^2)
    (x+px*t,px,y+py*t,py,z+e.L-(1+pz)*t,pz)
end
drift(step,e,v) = O.track_particle(Symplectic6DMap(),e,v...)
function tour(step::S,r,coupling,v) where S
    for _ in 1:N
        v = drift(step,r.drift,magnet_map(step,r.a,v))
        v = drift(step,r.drift,magnet_map(step,r.b,v))
        if coupling!=0
            x,px,y,py,z,pz = v
            v = (x,px+coupling*y,y,py+coupling*x,z,pz)
        end
    end
    v
end

function reference(r,k,p)
    f(v) = tour(SC.cartesian,r,k,v)
    a = BigFloat.(p)
    M = SC.jacobian(f,a,BigFloat(2)^(-84),true)
    S = BigFloat.(O._symplectic_form(6))
    defect = maximum(abs,M'*S*M-S)
    refinement = maximum(abs,M-SC.jacobian(f,a,BigFloat(2)^(-76),true))
    f(a),M,Float64(defect),Float64(refinement)
end
function stats(M)
    O._symplectic_defect(O._scale_map(O._reciprocal_scaling(M,:auto),M))
end

function sample(io,r,k,point,p)
    n = r.a.e.nst
    exact,J,refdef,refinement = reference(r,k,p)
    @assert max(refdef,refinement)<1e-36
    for (name,step) in ((:production,SC.production),(:compensated,compensated))
        f(v...) = tour(step,r,k,v)
        lm = one_turn_matrix(f;point=p)
        @assert lm.provenance.method isa ComplexStepLinearization
        M = lm.matrix
        if k==0 && name===:production
            live = one_turn_matrix(r.line;point=p)
            @assert M==live.matrix && lm.provenance.fixed_point_residual==live.provenance.fixed_point_residual
        end
        cross = maximum(abs,M[1:2,3:4])
        k!=0 && @assert cross>1e-4
        a,b = stats(M[1:4,1:4]),stats(M)
        err = Float64.(abs.(f(p...).-exact))
        dx = maximum(abs,BigFloat.(M)-J)
        emit(io,n,k,point,name,a.row_ratio,b.row_ratio,a.row_residual,a.row_tolerance,
             b.row_residual,b.row_tolerance,cross,Float64(dx),refdef,refinement,err...)
    end
    flush(io)
end

# Matched CPU windows at a displaced point. The result of every evaluation
# enters a running sum. Build the design and low parts outside the timer.
function window(step::S,r,reps) where S
    s = zeros(6)
    for i in 1:reps
        p = SC.OFFSET .+ (i*2.0^-35,0.,0.,0.,0.,0.)
        s .+= tour(step,r,K,p)
    end
    s
end
function timed_window(step::S,r) where S
    @timed window(step,r,128)
end
function measure(io,r)
    steps = (SC.production,compensated)
    for step in steps
        timed_window(step,r)
    end
    for j in 1:14, i in (isodd(j) ? (1,2) : (2,1))
        t = timed_window(steps[i],r)
        @assert all(isfinite,t.value)
        emit(io,r.a.e.nst,j,i,128,t.time,t.bytes,t.gctime,t.compile_time,
             bytes2hex(sha256(reinterpret(UInt8,t.value))))
    end
end
function study()
    println("Julia ",VERSION," threads ",Threads.nthreads()," BLAS ",BLAS.get_num_threads(),
            " target ",Sys.CPU_NAME," precision ",precision(BigFloat))
    open(joinpath(stage,"substeps.tsv"),"w") do io
        redirect_stdout(io) do
            SC.main((:production=>SC.production,:compensated=>standalone))
        end
    end
    open(joinpath(stage,"ring.tsv"),"w") do io
        println(io,"nst\tskew\tpoint\tarm\tratio4\tratio6\tres4\ttol4\tres6\ttol6\tcross\tjac_error\tref_defect\tref_refinement\tx\tpx\ty\tpy\tz\tpz")
        for n in SC.GRID
            r = pair(n)
            println("step ",n," signed lengths ",r.a.d," cosine tails ",r.a.lo)
            for k in (0.,K), (point,p) in ((:origin,zero.(SC.OFFSET)),(:offset,SC.OFFSET))
                sample(io,r,k,point,p)
            end
        end
    end
    open(joinpath(stage,"ring_cost.tsv"),"w") do io
        println(io,"nst\trepeat\tarm\ttours\tseconds\tbytes\tgc\tcompile\tdigest")
        foreach(n->measure(io,pair(n)),SC.GRID)
    end
    println("complete")
end
setprecision(study,BigFloat,256)
