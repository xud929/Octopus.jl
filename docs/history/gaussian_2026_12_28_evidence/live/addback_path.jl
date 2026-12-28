# Feed the production GPIC analytic addition at the interpolation boundary.
function addback_kernel!(data,mesh,grid,center,hzi,zbias,k,g,code)
    i=C.threadIdx().x
    i<=length(data[1]) || return nothing
    n=Int32(size(mesh[1],1))
    O._cuda_gpic_apply_indexed_longitudinal_kick!(data[1],data[2],data[3],data[4],data[6],data[5],i,
        mesh[1],mesh[2],mesh[3],mesh[4],mesh[5],mesh[6],
        grid.x0,grid.y0,grid.width/(n-1),grid.height/(n-1),n,n,code,center,hzi,zbias,k,g)
    return nothing
end
function addback(f)
    (;sx,sy,mom,center,bounds,k,data,coupled)=f
    n=32
    pic=O.GaussianPICPoissonSolver(;grid=(n,n),deposit_method=:TSC,longitudinal_kick=true,
                                    coupling_tol=coupled ? 0. : Inf).pic
    sL,sR=(center .- bounds)./2
    bL=O._gpic_boundary(mom,sL,coupled)
    bR=O._gpic_boundary(mom,sR,coupled)
    mode=O._gpic_control_variate_mode(mom.n,coupled ? 0. : Inf,bL,bR)
    @assert mode===(coupled ? :coupled : :uncoupled)
    hzi,zbias=O._slice_interpolation_parameters(bounds...)
    grid=(x0=-5sx,y0=-5sy,width=10sx,height=10sy)
    mesh=map(a->fill(a,n,n),f.mesh)
    if cfg.cuda
        g=O._cuda_gpic_gtuple(Float64,(;mode,mom,bL,bR,sL,sR,do_gauss=true))
        gpu_data=map(C.CuArray,data)
        gpu_mesh=map(C.CuArray,mesh)
        code=O._pic_deposit_code(pic.deposit_method)
        C.@cuda threads=32 blocks=1 addback_kernel!(gpu_data,gpu_mesh,grid,center,hzi,zbias,k,g,code)
        return map(Array,gpu_data)
    end
    field=O.Phase6DRep(map(copy,data)...)
    for i in eachindex(field.x)
        s=(field.z[i]-center)/2
        field.x[i]+=s*field.px[i]; field.y[i]+=s*field.py[i]
        field.pz[i]-=(field.px[i]^2+field.py[i]^2)/4
    end
    left=merge(bL,(;s=sL)); right=merge(bR,(;s=sR))
    O._gpic_apply_kick_range!(pic,field,grid,mesh...,left,right,O._gpic_coupled_moments(mom),
                               2k,mom.n/2,k*mom.n,mom.mpx,mom.mpy,hzi,zbias,center,coupled,Float64,1,length(field.x))
    return O.coordinate_arrays(field)
end
