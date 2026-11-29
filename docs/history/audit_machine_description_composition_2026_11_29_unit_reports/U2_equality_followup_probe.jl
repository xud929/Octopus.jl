using Octopus, Test
struct U2LabeledVector <: AbstractVector{Float64}
    values::Vector{Float64}
    label::String
end
Base.size(v::U2LabeledVector) = size(v.values)
Base.IndexStyle(::Type{U2LabeledVector}) = IndexLinear()
Base.getindex(v::U2LabeledVector, i::Int) = v.values[i]
Base.isequal(a::U2LabeledVector, b::U2LabeledVector) = a.label == b.label && isequal(a.values, b.values)
Base.:(==)(a::U2LabeledVector, b::U2LabeledVector) = isequal(a, b)
Base.hash(a::U2LabeledVector, h::UInt) = hash((a.label, a.values), h)

@testset "U2 localized data equality neighbours" begin
    lattice = Lattice("RING"; line=BeamLine("RING", DriftSpec(; L=1.0)))
    @testset "Custom container equality retains user meaning" begin
        register_machine_data_type!(U2LabeledVector; name="U2LabeledVectorV1",
            encode=v -> (values=v.values, label=v.label),
            decode=d -> U2LabeledVector(d.values, d.label))
        a, b = U2LabeledVector([1.0], "first"), U2LabeledVector([1.0], "second")
        ma, mb = Machine(lattice; data=(custom=a,)), Machine(lattice; data=(custom=b,))
        @test !isequal(a, b)
        @test !isempty(machine_diff(ma, mb))
        @test ma != mb
    end
    @testset "Identity is reflexive for data refused only at persistence" begin
        cycle = Dict{String,Any}()
        cycle["self"] = cycle
        m = Machine(lattice; data=(cycle=cycle,))
        copy = Machine(lattice; data=m.data)
        @test m == m
        @test m == copy
        @test hash(m) == hash(copy)
        @test_throws ArgumentError machine_toml(m)
    end
end
