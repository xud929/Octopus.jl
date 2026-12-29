using Octopus,Test
# Format only after deciding. Ratios and the bound rule keep their full precision.
function rounding_declaration_line(T, regime, inside, r, outside)
    string("  declared in $(T): \"$(regime)\": witness $(inside.label) at $(Octopus._rounding_fmt(r.witness.ratio)) of C_A(P) ",
                "max(envX, 1) ($(r.witness.arm) $(r.witness.coordinate), $(r.witness.turn) turns, envX ",
                "$(Octopus._rounding_fmt(r.witness.envX))); outside $(outside.label)")
end
function rounding_bound_line(T, key, stated, rule, q, at)
    string("  declared bound in $(T): \"$(key[1])\" $(key[2]) $(stated[key]) against the rule's $(rule) from ",
                "$(Octopus._rounding_fmt(q)) ulps ($(at), $(Octopus._CROSS_BACKEND_SUITE_PARTICLES) particles)")
end

@testset "Declaration reports use the rounding reader's significant digits" begin
    for T in (Float32, Float64)
        ratio = T(1.0001)
        q = T(68.8123)
        witness = (; ratio, arm="CPU", coordinate=:px, turn=2, envX=T(.00456), ulps=q)
        key = ("example",:exact)
        inside, outside = (label="inside",), (label="outside",)
        text = rounding_declaration_line(T, first(key), inside, (;witness), outside)
        @test occursin("inside at 1.0 of C_A(P)", text)
        @test occursin("envX 0.0046)", text)
        bound = rounding_bound_line(T, key, Dict(key=>512), 512, q, "inside px")
        @test occursin("rule's 512 from 68.8 ulps", bound)
        @test isempty(Octopus._rounding_declaration_problems(
            Octopus.DeclaredClass("example", (:px,), (nothing,nothing), (512,512), 3, ("sample",), "test"),
            witness; open_rows=Dict("sample"=>"open")))
    end
end
