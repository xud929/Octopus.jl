# From the project root run julia --startup-file=no --project=. <this file>.
# Repeat translation, compilation and declaration lookup without a GPU.
# Reconcile every case with the recorded decisions and measurements.
include("cases.jl")
@assert realpath(pathof(O)) == realpath("src/Octopus.jl")

function verify()
    old = readlines(joinpath(@__DIR__, "legacy.tsv"))
    live = readlines(joinpath(@__DIR__, "live.tsv"))
    @assert length(old) == length(live) == 49
    seen = Set()
    sweep() do r
        push!(seen, key(r))
        i = length(seen) + 1
        # The historical division rounded in T before a Float64 comparison.
        # Derive the ratio independently from the exact stored numbers.
        ratio = Float64(r.T(abs(big(r.h)-big(r.k)) / abs(big(r.h))))
        eligible = r.step < 0 || (r.step == 0 && r.T === Float64)
        @assert old[i] == tsv(key(r)..., ratio, eligible, eligible)

        dec = O._rounding_declared_of([r.op], r.T; turns=3)
        @assert isnothing(dec.declared) && isempty(dec.members)
        fields = split(live[i], '\t')
        @assert length(fields) == 10 && join(fields[1:7], '\t') == tsv(key(r)..., 400, 18)
        # These archived maxima fit even at unit envelope. A fresh
        # measurement uses the full generic rule in live.jl.
        cpu, cuda, gap = parse.(Float64, fields[8:10])
        @assert 0 <= cpu <= O._rounding_C_A(1) && 0 <= cuda <= O._rounding_C_A(1)
        @assert 0 <= gap <= O._ROUNDING_G
    end
    @assert length(seen) == 48
end

verify()
println("48 stored and compiled fields checked against the archived boundary and live declarations")
println("60.4 verified")
