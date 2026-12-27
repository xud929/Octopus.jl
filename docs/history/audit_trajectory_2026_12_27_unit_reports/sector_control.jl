# Independent sector-body check, Julia 1.12.4, from the repository root:
# julia --project=. --threads=4 --startup-file=no sector_control.jl
# Prints discrepancies by coordinate and 6D Jacobian, in canonical units.
# Only reference self-checks and the planted-error control have cutoffs.
# The 1e-44 threshold allows truncation O(2^-160) and division noise
# O(2^-166) at 256 bits. It is not an acceptance criterion for tracking.
module SectorControl
using Octopus, LinearAlgebra
const O = Octopus
const GRID = unique(parse(Int,first(split(r))) for r in
    eachline(joinpath(pkgdir(O),"docs/history/numerical_2026_12_26_evidence/gradient.tsv")))
const OFFSET = (0.001,-0.0002,-0.0008,0.0003,0.002,0.0007)
# Hamilton's equations for a pure sector give R' = -h px, px' = h R,
# R = ps - b(x+1/h). Integrate the oscillator, then solve for x.
# Δ follows by integrating d asin(px/w)/ds = h - b(1+h*x)/ps.
function cartesian(m, i, v)
    h, b, d = BigFloat.((m.h,m.b,m.d[i]))
    x, px, y, py, z, pz = v
    w = sqrt((1+pz)^2 - py^2)
    R = sqrt(w^2-px^2) - b*(x+inv(h))
    s, c = sincos(h*d)
    p, r = c*px+s*R, c*R-s*px
    X = (sqrt(w^2-p^2)-r)/b-inv(h)
    delta = (h*d + asin(px/w)-asin(p/w))/b
    (X,p,y+py*delta,py,z+d-(1+pz)*delta,pz)
end
production(m,i,v) = O._lattice_bend(m.h,m.b,m.d[i],m.design[i],v...)
function chain(step,m,mode,a; flipped=false)
    mode == :positive && return step(m,1,a)
    mode == :negative && return step(m,2,a)
    @assert mode == :coupled
    x,px,y,py,z,pz = step(m,1,a)
    # A canonical thin skew kick from the generator -k*x*y.
    k = flipped ? -0.0625 : 0.0625
    step(m,2,(x,px+k*y,y,py+k*x,z,pz))
end
function jacobian(f,x,dt,central)
    cols = map(1:6) do j
        v = ntuple(i->i==j ? dt : zero(dt),6)
        central ? collect((f(x.+v).-f(x.-v))./(2dt)) :
            collect(imag.(f(x.+im.*v))./dt)
    end
    hcat(cols...)
end
function ratio(M)
    O._symplectic_defect(O._scale_map(O._reciprocal_scaling(M,:auto),M)).row_ratio
end
function checkstep(m,n,mode,point,p,steps)
    x = BigFloat.(p)
    ref(a) = chain(cartesian,m,mode,a)
    truth = ref(x)
    J = jacobian(ref,x,BigFloat(2)^(-90),true)
    J2 = jacobian(ref,x,BigFloat(2)^(-80),true)
    S = BigFloat.(O._symplectic_form(6))
    refine = maximum(abs,J-J2)
    defect = maximum(abs,J'*S*J-S)
    @assert max(refine,defect)<big"1e-44"
    if mode == :coupled
        @assert maximum(abs,J[1:2,3:4])>0.01
        bad(a) = chain(production,m,mode,a;flipped=true)
        B = jacobian(bad,p,O._COMPLEX_STEP,false)
        mismatch = maximum(abs,B-J)
        @assert ratio(B)<=1 && mismatch>0.1
    else
        mismatch = 0
    end
    for (name,step) in steps
        f(a) = chain(step,m,mode,a)
        err = abs.(f(p).-truth)
        A = jacobian(f,p,O._COMPLEX_STEP,false)
        @assert all(isfinite,A) && all(isfinite,err)
        println(join((n,mode,point,name,Float64.(err)...,Float64(maximum(abs,A-J)),ratio(A),
            Float64(refine),Float64(defect),Float64(mismatch)),'\t'))
    end
end
function main(steps=(:production=>production,))
    @assert VERSION==v"1.12.4" && Threads.nthreads()==4
    setprecision(BigFloat,256) do
        println("nst\tmode\tpoint\tvariant\tabs_x\tabs_px\tabs_y\tabs_py\tabs_z\tabs_pz\tjac_max\trow_ratio6\tref_refinement\tref_defect\tflipped_jac_max")
        for n in GRID
            b=compile_runtime(SBendSpec(L=1.,angle=pi/8,k1=0.75,integrator_order=4,
                                        nst=n,bend_model=:exact))
            @assert b isa LatticeMagnet{Symplectic6DMap,Float64,2,4}
            @assert b.h==b.b0==pi/8 && b.nst==n && b.L==1 && length(b.design)==2
            d = O._forest_ruth_coefficients(Float64)[1:2].*(b.L/b.nst)
            m=(h=b.h,b=b.b0,d=d,design=b.design)
            @assert d[1]>0>d[2] && all(i->b.design[i].c==Float64(cos(BigFloat(b.h)*d[i])),1:2)
            for mode in (:positive,:negative,:coupled), (point,p) in
                ((:origin,zero.(OFFSET)),(:off,OFFSET))
                checkstep(m,n,mode,point,p,steps)
            end
        end
    end
end
end
if abspath(PROGRAM_FILE)==@__FILE__
    SectorControl.main()
end
