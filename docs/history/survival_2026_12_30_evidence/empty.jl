using Octopus, Test
const O=Octopus
@testset "No empty 512 comparison" begin
    for T in (Float32,Float64)
        P(s)=O._cross_backend_in_precision(s,T)
        readrow(el,build)=O._rounding_read("empty",P(el),T;turns=1,arms=:cpu,exact_build=build)
        empty = readrow(DriftSpec(L=0.35), () -> compile_runtime(ApertureSpec(x_limit=1e-9,y_limit=1e-9)))
        reason = join(O._rounding_verdict(empty).reasons)
        @show T reason empty.reference_check
        @test occursin("no survivors", reason) && occursin("float leaves not BigFloat",reason)
        for limit in (1.0, 1e-9, 6e-5)
            build() = compile_runtime(ApertureSpec{BigFloat}(x_limit=precision(BigFloat)==256 ? 1.0 : limit,y_limit=1.0))
            r = readrow(ApertureSpec(x_limit=1.0,y_limit=1.0),build)
            @show T limit r.verified r.reference_check r.violations
            @test r.verified == (limit==1.0)
        end
    end
end
