# Same two-process experiment as the prior study, substituting only the
# accumulator. Run in fresh processes. See README.md for inputs and timing.
original = joinpath(@__DIR__,"../trajectory_2026_12_27_evidence/trajectory.jl")
body = read(original,String)
old = "include(\"integer.jl\")"
@assert count(old,body)==1
body = replace(body,"include(\"route.jl\")"=>"include("*repr(joinpath(dirname(original),"route.jl"))*")")
include_string(Main,replace(body,old=>"include("*repr(joinpath(@__DIR__,"constant.jl"))*")"),original)
