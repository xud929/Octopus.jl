# Run from the project root with --project=. --threads=4 --check-bounds=yes.
# Recreate the alternate CUDA argument types at fixed particle coordinates.
# Each control uses the very same live Gaussian object and device workspace.
using LinearAlgebra, Test
include(joinpath(pwd(), "src", "Octopus.jl"))
using .Octopus
const O=Octopus
const C=Octopus.CUDA
println("load ",C.functional()," ",C.name(C.device()));flush(stdout)
data(T) = ntuple(i -> T[1e-5*sin(j*0.7+i) for j in 1:17],6)
rep(d) = Phase6DRep(map(C.CuArray,d)...)
save(a) = map(Array,coordinate_arrays(a))
function spec(T,n,x)
    cov=Matrix{Any}(Matrix{T}(I,n,n))
    cov[1,3]=cov[3,1]=x
    n==6 && (cov[2,5]=cov[5,2]=x)
    GaussianStrongBeamSpec{T}(;kbb=1e-9,covariance=cov,ns=3,sigz=n==4 ? 0.01 : nothing)
end
function diff(a,b)
    "n="*string(map((x,y)->count(x .!= y),a,b))*" max="*string(map((x,y)->maximum(abs.(x .- y)),a,b))
end
function crab(d,x)
    a=rep(d)
    c=ThinCrabCavitySpec{1,eltype(d[1])}(394e6;strengthX=(1e-4,),phase=(x,))
    execute!(TrackingTask((c,);policy=CUDAExecutionPolicy(),loss_report=false),a)
    return save(a)
end
function liveangle(b)
    any(!iszero,b.slice_pxoffset) || any(!iszero,b.slice_pyoffset)
end
function argtrack(d,b,toggle)
    a=rep(d)
    (_,args,ws)=O._cuda_strong_beam_kernel(a,b,1)
    O._refresh_gaussian_slice_buffers!(ws,b)
    t=b.thin.moments
    m=toggle in (:both,:tag) ? O._moment_tag(t,Val(!O._xy_uncoupled(t))) : t
    angles=toggle in (:both,:angles) ? liveangle(b) : O._has_slice_angles(b)
    args=(args[1:8]...,angles ? ws.slice_pxoffset : nothing,angles ? ws.slice_pyoffset : nothing,Val(angles),m,args[13:end]...)
    kernel=C.@cuda launch=false O.cuda_track_gaussian_strong_beam_kernel!(args...)
    O._cuda_check_kernel_threads(kernel,128,a,"Gaussian coupling control")
    kernel(args...;threads=128,blocks=1)
    return save(a)
end
function run(n,T)
    function line(x)
        g=spec(T,n,x)
        c=ThinCrabCavitySpec{1,T}(394e6;strengthX=(1e-4,),phase=(x,))
        return (c,g,c)
    end
    src=TurnValue([0.,0.013];name="rho")
    policy=CUDAExecutionPolicy()
    a,b=rep(data(T)),rep(data(T))
    task=TrackingTask(line(src);policy,loss_report=false)
    execute!(task,a;turns=2)
    for (i,x) in enumerate((0.,0.013))
        execute!(TrackingTask(line(x);policy,loss_report=false),b;start_turn=i-1)
    end
    println("mixed ",T," ",n," ",diff(save(a),save(b)));flush(stdout)
    @test isequal(save(a),save(b))
    g=compile_runtime(spec(T,n,src))
    row=O._TurnRow()
    f=O._turn_realiser(row,spec(T,n,src),g,nothing,nothing)
    # The `:neither` control recreates the variable-tag device branch.
    # The `:tag` control chooses the coupled or uncoupled kernel on the host.
    # The `:angles` control specializes the slice angle flag independently.
    for toggle in (:neither,:tag,:angles,:both)
        d=data(T)
        for (i,x) in enumerate((0.,0.013))
            d=crab(d,x)
            O._fill_turn_row!(row,i-1)
            f(g,nothing)
            d=argtrack(d,g,toggle)
            d=crab(d,x)
        end
        println("args ",T," ",n," ",toggle," ",diff(d,save(b)));flush(stdout)
        if toggle in (:tag,:both)
            @test isequal(d,save(b))
        end
    end
end
@testset "Gaussian coupling selected at launch" begin
    for T in (Float32,Float64), n in (6,4)
        run(n,T)
    end
end
