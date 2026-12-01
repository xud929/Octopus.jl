include("/cfs/ad/dxu/Library/Julia/Octopus/validation/madx_translation_ptc.jl")
data=TOML.parsefile(_MPTC_REFERENCE_DEFAULT)
case=only(filter(c->c["id"]=="hsr_09",data["cases"]))
matrix=_mptc_matrix(case["twiss"]["matrix"]);matrix[5,5]=1
point=Float64.(case["twiss"]["point"])
tracked=(u...)->Tuple(point+matrix*(collect(u)-point))
native=one_turn_matrix(tracked;point=Tuple(point))
result=analyze(TwissDispersionAnalysis(;strict=false,scaling=:none,nonsymplectic=:flag,closed_orbit=:warn),native)
for name in propertynames(result)
    println("RESULT ",name," ",getproperty(result,name))
end
