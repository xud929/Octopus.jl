# Use the same arithmetic and geometry. Change just the quadrature order.
let src=read(joinpath(@__DIR__, "candidate.jl"),String)
    entry="const CAMPAIGN_RULE = campaign_gl(24)"
    @assert count(entry,src)==1
    include_string(@__MODULE__,replace(src,entry=>"const CAMPAIGN_RULE = campaign_gl(16)"))
end
@assert length(CAMPAIGN_RULE)==16
