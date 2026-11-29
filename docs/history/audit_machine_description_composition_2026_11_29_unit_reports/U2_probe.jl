using Octopus, Test, TOML

u2_model(data) = Machine(Lattice("RING"; line=BeamLine("RING", DriftSpec(; L=1.0))); data=data)
u2_text(doc) = sprint(io -> TOML.print(io, doc; sorted=true))

struct U2AuditVector <: AbstractVector{Float64}
    values::Vector{Float64}
end
Base.size(v::U2AuditVector) = size(v.values)
Base.IndexStyle(::Type{U2AuditVector}) = IndexLinear()
Base.getindex(v::U2AuditVector, i::Int) = v.values[i]

@testset "U2 saved-data audit probes" begin
    @testset "BigFloat optics preserve content and per-value precision" begin
        original = setprecision(BigFloat, 256) do
            value = BigFloat("1.2345678901234567890123456789012345678901234567890123456789")
            LinearOptics{BigFloat}(; beta=(value, value + 1, value + 2),
                alpha=(value / 10, value / 20, value / 30),
                mu=(value, value / 2, value / 3), s=value, frame=:audit)
        end
        model = u2_model((ip=original,))
        text = machine_toml(model)
        same_precision = setprecision(BigFloat, 256) do
            parse_machine(text)
        end
        same_point = same_precision.data[:ip]
        println("U2_BIGFLOAT_SAME numeric_type=", typeof(same_point),
                " beta_fields_equal=", isequal(original.twiss.beta, same_point.twiss.beta),
                " machine_equal=", model == same_precision,
                " machine_diff_count=", length(machine_diff(model, same_precision)))
        @test isequal(original.twiss.beta, same_point.twiss.beta)
        @test isempty(machine_diff(model, same_precision))
        @test model == same_precision
        narrowed = setprecision(BigFloat, 128) do
            parse_machine(text)
        end
        decoded = narrowed.data[:ip]
        println("U2_BIGFLOAT_NARROW original_precision=", precision(original.twiss.beta[1]),
                " decoded_precision=", precision(decoded.twiss.beta[1]),
                " numeric_fields_equal=", isequal(original.twiss.beta, decoded.twiss.beta),
                " machine_diff_count=", length(machine_diff(model, narrowed)))
        @test decoded isa LinearOptics{BigFloat}
        @test precision(decoded.twiss.beta[1]) == precision(original.twiss.beta[1])
        @test isequal(decoded.twiss.beta, original.twiss.beta)
        @test isequal(decoded.mu, original.mu)
        @test isequal(decoded.s, original.s)
    end
    @testset "Tagged payloads refuse unknown entry keys and wrong Char types" begin
        doc = TOML.parse(machine_toml(u2_model((dictionary=Dict("key"=>1), character='x'))))
        dict_bad = deepcopy(doc)
        dict_bad["data"]["dictionary"]["entries"][1]["typo"] = "should not disappear"
        @test_throws ArgumentError parse_machine(u2_text(dict_bad))
        char_bad = deepcopy(doc)
        char_bad["data"]["character"]["value"] = [7]
        # Keep diagnostics from aborting the test once malformed data is
        # correctly refused. The refusal assertion remains unchanged.
        try
            char_result = parse_machine(u2_text(char_bad))
            println("U2_BAD_CHAR decoded_type=", typeof(char_result.data[:character]),
                    " decoded_value=", char_result.data[:character])
        catch err
            println("U2_BAD_CHAR refused=", sprint(showerror, err))
        end
        @test_throws ArgumentError parse_machine(u2_text(char_bad))
    end
    @testset "Exact custom-container registrations are effective" begin
        encoded = Ref(0)
        register_machine_data_type!(U2AuditVector; name="U2AuditVectorV1",
            encode=v -> begin
                encoded[] += 1
                (values=v.values,)
            end,
            decode=d -> U2AuditVector(d.values))
        model = u2_model((custom=U2AuditVector([1.0, 2.0]),))
        text = machine_toml(model)
        restored = parse_machine(text)
        println("U2_CUSTOM_VECTOR encode_calls=", encoded[],
                " restored_type=", typeof(restored.data[:custom]))
        @test encoded[] == 1
        @test restored.data[:custom] isa U2AuditVector
        @test restored.data[:custom] == [1.0, 2.0]
    end
end
