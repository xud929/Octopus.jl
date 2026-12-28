# Isolate the Gaussian part of the GPIC update. Inputs use source moments at
# s=0 and field coordinates at the IP. Exercise both z boundaries and interior.
# Common Gaussian normalization is k*ns, because the PIC field is scaled by 2k.
function addback_fixture(width, eta, coupled, residual)
    sx=width*sqrt((1+eta)/(1-eta)); sy=width
    mom=(n=257, mx=0.023sx,mpx=0.17sx, my=-0.015sy,mpy=-0.14sy,
         varx=sx^2,vary=sy^2,varpx=1.5sx^2,varpy=1.1sy^2,
         cxpx=0.16sx^2,cypy=-0.09sy^2,
         cxy=coupled ? 0.04sx*sy : 0.,cxpy=coupled ? -0.11sx*sy : 0.,
         cypx=coupled ? 0.17sx*sy : 0.,cpxpy=coupled ? 0.03sx*sy : 0.)
    center=0.002
    bounds=(-0.019,0.024)
    k=-1.e-9/mom.n
    coords=collect(zip((0.,0.028,-0.18,0.48,-1.2,3.45), (0.0,-0.012,0.024,-0.55,0.22,-1.0),
                       (0.,1.,0.31,0.82,0.49,0.07)))
    data=ntuple(6) do j
        [begin
            z=bounds[1]+a*(bounds[2]-bounds[1])
            px=0.04sx; py=-0.05sy
            s=(z-center)/2
            (x*sx+mom.mx-(mom.mpx+px)*s,px,
             y*sy+mom.my-(mom.mpy+py)*s,py,z,0.)[j]
        end for (x,y,a) in coords]
    end
    # Constant potential and field planes give a known interpolation answer.
    # This is a manufactured residual, not a new Poisson solve.
    mesh=residual ? (0.6,0.13*mom.n/sx,0.22*mom.n/sy,
                     -0.3,-0.08*mom.n/sx,0.015*mom.n/sy) : ntuple(i->0.,6)
    (;sx,sy,mom,center,bounds,k,data,mesh,coupled)
end

# Integrate the covariance-matrix heat kernel in the lab frame. No principal
# axes, BE, Legendre nodes or production helpers enter this BigFloat reference.
# u=V(1-t)/t, B=I+t(Σ/V-I), w=B⁻¹r. Then K=∫ w exp(-t r'w /2V)/(V√detB)dt
# and H=-k ns ∫ (B⁻¹-t ww'/V) exp(-t r'w /2V)/(V√detB)dt.
function lab_kernel(m,s,x,y,keff,j)
    a=m.varx+s*(2m.cxpx+s*m.varpx)
    d=m.vary+s*(2m.cypy+s*m.varpy)
    b=m.cxy+s*(m.cypx+m.cxpy+s*m.cpxpy)
    da=2(m.cxpx+s*m.varpx); dd=2(m.cypy+s*m.varpy)
    db=m.cxpy+m.cypx+2s*m.cpxpy
    rx=x-m.mx-s*m.mpx; ry=y-m.my-s*m.mpy
    v=(a+d)/2
    kx=ky=cov=zero(v)
    for i in -5j:5j
        z=BigFloat(i)/j; p=BigFloat(pi)/2; h=p*sinh(z)
        t=(1+tanh(h))/2
        dt=p*cosh(z)/(2j*cosh(h)^2)
        A=1+t*(a/v-1); D=1+t*(d/v-1); B=t*b/v
        det=A*D-B^2
        wx=(D*rx-B*ry)/det; wy=(A*ry-B*rx)/det
        rho=dt*exp(-t*(rx*wx+ry*wy)/(2v))/(v*sqrt(det))
        kx += wx*rho; ky += wy*rho
        cov += ((D*da+A*dd-2B*db)/det - t/v*(wx^2*da+wy^2*dd+2wx*wy*db))*rho
    end
    return keff*kx,keff*ky,-keff*cov/4
end

function addback_ref(f,j)
    m=map(BigFloat,f.mom)
    k=BigFloat(f.k); keff=k*m.n
    center=BigFloat(f.center); lb,rb=BigFloat.(f.bounds)
    pL,exL,eyL,pR,exR,eyR=BigFloat.(f.mesh)
    map(eachindex(f.data[1])) do i
        x,px,y,py,z,pz=map(c -> BigFloat(c[i]), f.data)
        drift=(z-center)/2
        w=clamp((rb-z)/(rb-lb),0,1)
        left=lab_kernel(m,(center-lb)/2,x+px*drift,y+py*drift,keff,j)
        right=lab_kernel(m,(center-rb)/2,x+px*drift,y+py*drift,keff,j)
        dx,dy,cov=w.*left .+ (1-w).*right
        centroid=(dx*m.mpx+dy*m.mpy)/2
        rx=2k*(w*exL+(1-w)*exR)
        ry=2k*(w*eyL+(1-w)*eyR)
        rz=2k*(pL-pR)/(rb-lb)
        ux=px+dx+rx; uy=py+dy+ry
        uz=pz+cov+centroid+rz+(ux^2+uy^2-px^2-py^2)/4
        ((x+drift*(px-ux),ux,y+drift*(py-uy),uy,z,uz),
         (dx,dy,cov,centroid,rx,ry,rz))
    end
end

function verify_addback(modules)
    for (width,eta) in ((2e-3,0.005),(100e-6,0.005),(10e-6,99/101)), coupled in (false,true), residual in (false,true)
        f=addback_fixture(width,eta,coupled,residual)
        scales=(f.sx,abs(f.k*f.mom.n)/f.sx,f.sy,abs(f.k*f.mom.n)/f.sy,0.01,abs(f.k*f.mom.n))
        lo,hi=setprecision(BigFloat,256) do
            addback_ref(f,32),addback_ref(f,64)
        end
        refinement=maximum(maximum(abs.((a[1].-b[1])./scales)) for (a,b) in zip(lo,hi))
        @assert refinement < 1e-24
        # Omitted-term controls must be many orders above the screening floor.
        controls=ntuple(j->Float64(maximum(abs(a[2][j]) for a in hi)/scales[(2,4,6,6,2,4,6)[j]]),7)
        @assert minimum(controls[1:(residual ? 7 : 4)])>1e-4
        outputs=map(M->M.addback(f),modules)
        moved=count(j->!isequal(outputs.Standard[j],outputs.Variant[j]),1:6)
        if width==100e-6 && !coupled && !residual
            @assert moved>0
        end
        for (id,result) in pairs(outputs)
            err=ntuple(6) do j
                Float64(maximum(abs(BigFloat(result[j][i])-hi[i][1][j])/scales[j] for i in eachindex(hi)))
            end
            @assert maximum(err) < 1e-10
            println("addback ", (;id,width,eta,coupled,residual,moved,refinement=Float64(refinement),err,controls))
        end
    end
end
