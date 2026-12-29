# Check bound and anonymous callable receivers alongside return annotations.
using Test
include(abspath("test/suite_structure.jl"))
@testset "Callable tests" begin
    for src in ("(m::Probe)(x)=x", "function (m::Probe{T})(x)::T where T; x; end",
                "@inline (::Probe)(x)=x", "function (m::Probe)(x); x; end")
        u=only(suite_units(src))
        @show u.name u.kind
        @test (u.name,u.kind)==("Probe",:method)
    end
    @test only(suite_units("f(x)::Float64=x")).name=="f"
end
