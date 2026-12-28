# Precision, parameter derivatives and signed-step attribution, order four.
# CPU study with signed 256-bit independent dynamics. See README for metrics.
using Octopus, LinearAlgebra, SHA, Statistics
prior = joinpath(@__DIR__,"../trajectory_2026_12_27_evidence/sector.jl")
source = read(prior,String)
# Share the very same sector clone, direct polynomial and 256-bit rotation
# as the first comparison. Do not run its Float64-only driver here.
function section(start,stop)
    i = first(only(findall(start,source)))
    j = first(only(findall(stop,source)))
    source[i:prevind(source,j)]
end
include_string(Main,first(split(source,"function magnet(spec)")),prior)
include_string(Main,section("# In the reference","function sample("),prior)
product(p::Float32,c,lo) = fma(p,c,p*lo)
product(p::ComplexF32,c,lo) = complex(product(real(p),c,lo),product(imag(p),c,lo))
const arms = (:production=>SC.production, :compensated=>compensated)
const cpu_header = ("T","nst","mode","point","arm","ratio4","ratio6","native4","native6",
                    "jac_error","imax","jmax","signed_error","state_error","ref_defect","ref_refinement")
delta(::Type{Float32}) = Float32(2.0^-40)
delta(::Type{Float64}) = O._COMPLEX_STEP

function formed(spec,T)
    e = compile_runtime(spec)
    @assert e isa LatticeMagnet{Symplectic6DMap,T,2,4}
    @assert e.L==1 && e.h==e.b0==T(pi/8) && length(e.design)==2
    a,b,u,v = O._forest_ruth_coefficients(T) .* (e.L/e.nst)
    m = (;h=e.h,b=e.b0,d=(a,b),k=(u,v),design=e.design,e)
    @assert a>0>b && all(i->e.design[i].c==T(cos(BigFloat(e.h)*m.d[i])),1:2)
    merge(m,(;lo=ntuple(i->T(residual(m,i)),2)))
end
function lattice(T,n)
    bend(g) = SBendSpec{T}(L=T(1),angle=T(pi/8),k1=T(g),nst=n,integrator_order=4,bend_model=:exact)
    f,d,g = bend(0.75),DriftSpec{T}(L=T(0.25)),bend(-0.75)
    line = BeamLine("CF",ntuple(i->(f,d,g,d)[mod1(i,4)],4*N)...)
    a,b = formed(f,T),formed(g,T)
    @assert a.e.kn[2]==-b.e.kn[2]==0.75 && a.e.nst==b.e.nst==n
    line,(;a,b,drift=compile_runtime(d))
end
function native(M::Matrix{T}) where T
    A = O._scale_map(O._reciprocal_scaling(M,:auto),M)
    B = size(A,1)==4 ? O._embed_4to6(A) : A
    O._linear6d_symplectic_error(O._matrix66_tuple(B,T)).ratio
end
function record(io,T,n,mode,point,name,M,J,y,z,defect,refine)
    @assert eltype(M)==T && all(isfinite,M) && all(isfinite,y)
    E = BigFloat.(M)-J
    err,ix = findmax(abs,E)
    A = M[1:4,1:4]
    emit(io,T,n,mode,point,name,stats(A).row_ratio,stats(M).row_ratio,native(A),native(M),
         Float64(err),Tuple(ix)...,Float64(E[ix]),Float64(maximum(abs,y.-z)),defect,refine)
end
function signed(step,m,mode,v)
    mode==:positive && return step(m,1,v)
    mode==:negative && return step(m,2,v)
    x,px,y,py,z,pz = step(m,1,v)
    k = oftype(x,1/16)
    step(m,2,(x,px+k*y,y,py+k*x,z,pz))
end
function checksigned(io,r,T,n,point,p)
    for mode in (:positive,:negative,:coupled)
        m = r.a
        f(a) = signed(SC.cartesian,m,mode,a)
        x = BigFloat.(p)
        J = SC.jacobian(f,x,big"2.0"^(-90),true)
        J2 = SC.jacobian(f,x,big"2.0"^(-80),true)
        S = BigFloat.(O._symplectic_form(6))
        defect,refine = maximum(abs,J'*S*J-S),maximum(abs,J-J2)
        @assert max(defect,refine)<big"1e-44"
        for (arm,step) in arms
            g(a) = signed(step,m,mode,a)
            M = SC.jacobian(g,p,delta(T),false)
            record(io,T,n,mode,point,arm,M,J,g(p),f(x),Float64(defect),Float64(refine))
        end
    end
end

# Re-form each perturbed design. Centered differences of 256-bit dynamics
# give the derivative independently. The same two secants at the actual
# machine inputs separate stencil truncation from tracking error.
function parameters(io,r,T,n,point,p)
    for i in 1:2, j in 1:3
        a = (r.a.h,r.a.b,r.a.d[i])
        changed(t) = Base.setindex(a,t,j)
        function fromstep(step,t)
            h,b,d = changed(t)
            ds = O._formed_design(T,O._bend_step_design,(h,b,d))
            lo = T(cos(BigFloat(h)*d)-BigFloat(ds.c))
            step((;h,b,d=(d,),design=(ds,),lo=(lo,)),1,p)
        end
        exact(t) = begin
            h,b,d = Base.setindex(BigFloat.(a),t,j)
            SC.cartesian((;h,b,d=(d,)),1,BigFloat.(p))
        end
        secant(f,l,h) = (f(h).-f(l))./(h-l)
        x = BigFloat(a[j])
        df(dt) = secant(exact,x-dt,x+dt)
        truth = df(big"2.0"^(-84))
        refine = maximum(abs,truth.-df(big"2.0"^(-76)))
        @assert refine<big"1e-40"
        for e in (T===Float32 ? (-8,-9) : (-17,-18))
            h = T(2)^e
            l,u = a[j]-h,a[j]+h
            ideal = secant(exact,BigFloat(l),BigFloat(u))
            for (name,step) in arms
                v = secant(t->fromstep(step,t),l,u)
                @assert all(isfinite,v)
                emit(io,T,n,i,point,(:h,:b0,:length)[j],name,e,Float64(maximum(abs,truth)),
                    Float64(maximum(abs,v.-truth)),Float64(maximum(abs,v.-ideal)),
                    Float64(maximum(abs,ideal.-truth)),Float64(refine))
            end
        end
    end
end

# Compare the full ring's response to a common multiplier of the body
# multipole kicks, with the entry and exit maps held fixed.
# The compiled polynomial and its length share a type in _curved_kick.
# Give the real coefficients zero imaginary parts for this probe alone.
function kick(step::Union{typeof(SC.production),typeof(compensated)},m,i,v)
    L = m.k[i]
    if L isa Complex
        w = isqrt(length(m.e.psi))
        @assert w^2==length(m.e.psi) && w>1
        return O._curved_kick(complex.(m.e.psi),Val(w-1),L,v...)
    end
    O._step_kick(m.e,L,v...)
end
function gain(r,u)
    mag(m) = merge(m,(;k=m.k .* u))
    (;a=mag(r.a),b=mag(r.b),drift=r.drift)
end
function checkring(io,gainio,attrib,line,r,T,n,point,p,k)
    mode = k==0 ? :plain : :skew
    exact,J,defect,refine = reference(r,k,p)
    @assert max(defect,refine)<1e-36
    f(u) = tour(SC.cartesian,gain(r,u),BigFloat(k),BigFloat.(p))
    diff(h) = (f(1+h).-f(1-h))./(2h)
    ref = diff(big"2.0"^(-84))
    convergence = maximum(abs,diff(big"2.0"^(-76)).-ref)
    @assert convergence<1e-36
    Js = Matrix{T}[]
    for (name,step) in arms
        g(a) = tour(step,r,k,a)
        M = SC.jacobian(g,p,delta(T),false)
        if iszero(k) && name===:production && T===Float64
            @assert M==one_turn_matrix(line;point=p).matrix
        end
        push!(Js,M)
        record(io,T,n,mode,point,name,M,J,g(p),exact,defect,refine)
        v = tour(step,gain(r,complex(one(T),delta(T))),k,complex.(p))
        d = imag.(v)./delta(T)
        @assert all(isfinite,d)
        emit(gainio,T,n,mode,point,name,Float64(maximum(abs,ref)),
             Float64(maximum(abs,d.-ref)),Float64(convergence))
    end
    # Turn each sign's correction off separately at the same stored inputs.
    if T===Float64
        for mask in ((1,0),(0,1))
            half(m) = merge(m,(;lo=m.lo .* mask))
            rr = (;a=half(r.a),b=half(r.b),drift=r.drift)
            push!(Js,SC.jacobian(x->tour(compensated,rr,k,x),p,delta(T),false))
        end
        for ix in unique([argmax(abs.(BigFloat.(A)-J)) for A in Js[1:2]])
            emit(attrib,n,mode,point,Tuple(ix)...,Float64(J[ix]),
                 (Float64(BigFloat(M[ix])-J[ix]) for M in Js)...)
        end
    end
end
function study_both()
    println("Julia ",VERSION," threads ",Threads.nthreads()," BLAS ",BLAS.get_num_threads(),
            " target ",Sys.CPU_NAME," precision ",precision(BigFloat))
    @assert Threads.nthreads()==4 && precision(BigFloat)==256
    files = ("steps","parameters","ring","gain","attribution")
    ios = map(f->open(joinpath(stage,f*".tsv"),"w"),files)
    sub,params,rings,gains,attr = ios
    try
        for io in (sub,rings); emit(io,cpu_header...); end
        emit(params,"T","nst","sign_index","point","parameter","arm","power","ref","error","secant_error","truncation","refinement")
        emit(gains,"T","nst","mode","point","arm","gain_ref","error","refinement")
        emit(attr,"nst","mode","point","i","j","exact","production","both","positive","negative")
        for T in (Float64,Float32), n in SC.GRID
            line,r = lattice(T,n)
            println(T," ",n," steps ",r.a.d," tail ",r.a.lo)
            for (point,p) in ((:origin,zero.(T.(SC.OFFSET))),(:offset,T.(SC.OFFSET)))
                checksigned(sub,r,T,n,point,p)
                parameters(params,r,T,n,point,p)
                for k in (zero(T),T(K))
                    checkring(rings,gains,attr,line,r,T,n,point,p,k)
                end
            end
            foreach(flush,ios)
        end
    finally
        foreach(close,ios)
    end
    println("complete")
end
abspath(PROGRAM_FILE)==(@__FILE__) && setprecision(study_both,BigFloat,256)
