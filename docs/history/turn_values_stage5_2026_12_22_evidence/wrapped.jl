using Test, Octopus
import CUDA
@assert CUDA.functional()
@testset "zero turns and zero particles" begin
    r = Phase6DRep(ntuple(i->CUDA.zeros(Float64,0),6)...)
    for k in (:thin_strong_beam,:gaussian_strong_beam), wrapped in (false,true), blocks in (:auto,1)
        b = compile_runtime(example_spec(ElementSpec{k}))
        line = wrapped ? (Octopus.RefTilted(b,1.,0.),) : (b,)
        pol = blocks === :auto ? CUDAExecutionPolicy() : CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=32,blocks=1))
        b.last_luminosity=3.
        track!(r,line,0;policy=pol)
        @test b.last_luminosity == 3.
        audit=with_execution_audit(()->track!(r,line,1;policy=pol))
        @test b.last_luminosity == 0.
        @test !any(s->s.consumer===:cuda_weak_strong_launch,execution_receipts(audit))
    end
end
