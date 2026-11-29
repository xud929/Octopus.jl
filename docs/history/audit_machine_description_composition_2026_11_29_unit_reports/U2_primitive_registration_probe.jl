using Octopus, Test
struct U2AuditString <: AbstractString
    value::String
end
Base.String(x::U2AuditString) = x.value

@testset "U2 primitive registration guard covers every early branch" begin
    for (i, T) in enumerate((Nothing, Type, DataType, Complex{Float16}, U2AuditString,
                            Union{Nothing,Vector{Int}}))
        @test_throws ArgumentError register_machine_data_type!(T;
            name="U2PrimitiveGuard$(i)", encode=identity, decode=identity)
    end
end
