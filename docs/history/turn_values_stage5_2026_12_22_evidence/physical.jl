using Octopus, Test
@testset "physical energy" begin
    for T in (Float32, Float64)
        a=compile_runtime(ThinAcceleratingCavitySpec{T}(1e8;voltage=4e9,e0=2e9,mc2=1e9))
        u = a(0T(1),zero(T),zero(T),zero(T),a.beta0*T(pi)/a.k,zero(T))
        @show T u
        @test !all(isfinite,u)
        c = compile_runtime(ThinRFCavitySpec{T}(1e8;voltage=4e9,e0=2e9,mc2=1e9,phase=-pi/2))
        w = c(ntuple(i->zero(T),6)...)
        @show w
        @test !all(isfinite,w)
    end
end
