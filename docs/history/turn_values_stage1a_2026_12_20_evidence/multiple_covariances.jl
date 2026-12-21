# Independent device control for two varying covariances in one frame.
# Run from the project root with julia --project=. --threads=4 --check-bounds=yes.
using Octopus, LinearAlgebra
import CUDA
function probe(T)
    function lens(x)
        cov = Matrix{Any}(Matrix{T}(I,6,6))
        cov[1,3] = cov[3,1] = x
        cov[2,5] = cov[5,2] = x
        return GaussianStrongBeamSpec{T}(; kbb=1e-9, covariance=cov, ns=3)
    end
    function task(x,y)
        line = BeamLine("girder", lens(x), DriftSpec{T}(L=0.005), lens(y); x_offset=1e-6)
        return TrackingTask((line,); policy=CUDAExecutionPolicy(), loss_report=false)
    end
    initial = ntuple(i->T[1e-5*sin(j*0.7+i) for j in 1:17],6)
    fresh() = Phase6DRep(map(CUDA.CuArray,initial)...)
    a, b = fresh(),fresh()
    turns = [0.0 0.02; 0.013 0.0; 0.0 0.0; 0.01 0.012]
    v = TurnValue(turns; name="correlations")
    live = task(v[1], v[2])
    execute!(live,a;turns=size(turns,1))
    for (i,row) in enumerate(eachrow(turns))
        execute!(task(row...),b;start_turn=i-1)
    end
    x,y = map(r->map(Array,coordinate_arrays(r)),(a,b))
    d = map((u,v)->maximum(abs.(u.-v)),x,y)
    scale = map((u,v)->eps(T)*max(maximum(abs,u),maximum(abs,v)),initial,y)
    println(T, "  max_abs=",d,"  ulps_of_scale=", d ./ scale)
    @assert all(d .<= 32 .* scale)
end
@assert CUDA.functional()
for T in (Float32,Float64)
    probe(T)
end
