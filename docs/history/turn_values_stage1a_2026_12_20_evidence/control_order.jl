# Run on the stage 0 checkout with julia --project=. --threads=4.
# Isolate the order sensitivity of the existing diagnostic and the atomic
# deposit. Neither experiment is a replacement for the observed controls.
using Octopus
import CUDA
const O = Octopus
function means(order)
    record = O._PICMeshCellRecord()
    solver = PICPoissonSolver(; grid=(32,32))
    Base.ScopedValues.with(O._ACTIVE_PIC_MESH_CELL_SINK=>record) do
        for i in order
            requested = (width=0.003 + i*1e-5, height=0.005 - i*2e-5)
            used = (width=requested.width * (1+0.001i), height=requested.height * (1+0.002i))
            O._pic_record_mesh_cell!(solver, 1, requested, used, true)
        end
    end
    @assert record.solves[1] == length(order) == record.cached[1]
    return record.sums[:,1] ./ record.solves[1]
end
forward, backward = means(1:27), means(27:-1:1)
@assert forward == means(1:27) && forward != backward
println("PIC identical settlements in opposite lock acquisition orders")
@show forward backward abs.(forward-backward)
function deposits(T)
    n, m = 1025, 32
    x = CUDA.CuArray(T[0.2sin(i*0.71) for i in 1:n])
    y = CUDA.CuArray(T[0.2cos(i*0.37) for i in 1:n])
    rho, dropped = CUDA.zeros(T,m,m), CUDA.zeros(Float64,1)
    function one()
        fill!(rho,0)
        CUDA.@cuda threads=128 blocks=cld(n,128) O._cuda_spectral_deposit_kernel!(
            rho,x,y,T(1),T(1),T(2/33),T(2/33),m,m,dropped)
        return Array(rho)
    end
    reference = one()
    ds = [maximum(abs.(reference-one())) for _ in 1:32]
    @assert only(Array(dropped)) == 0
    println("spectral grid ",T,", equal inputs, clipped charge 0, nonidentical repeats ",
            count(!iszero,ds),"/32, largest absolute cell delta ",maximum(ds))
end
@assert CUDA.functional()
deposits(Float32)
deposits(Float64)
