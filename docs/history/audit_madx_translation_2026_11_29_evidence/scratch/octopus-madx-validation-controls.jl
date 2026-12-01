include("/cfs/ad/dxu/Library/Julia/Octopus/validation/madx_translation_ptc.jl")
using Test
controls=Dict{String,Any}("julia_version"=>string(VERSION),"threads"=>Threads.nthreads(),"defects"=>Dict{String,Any}[])
@testset "PTC validation controls" begin
    live4=_mptc_live_field_sweep()
    controls["method4_live_fields"]=Dict(string(k)=>v for (k,v) in pairs(live4))
    live2=_mptc_live_field_sweep("/cfs/ad/dxu/Library/Julia/Octopus/validation/reference/madx_translation_ptc_method2_5.09.03.toml")
    controls["method2_live_fields"]=Dict(string(k)=>v for (k,v) in pairs(live2))
    @test live4.configurations==32 && live4.particles==480 && live4.max_abs<=3e-12
    @test live2.configurations==4 && live2.particles==60 && live2.max_abs<=3e-12
    for defect in (:sextupole_factorial,:crab_sign,:rf_voltage)
        result=madx_translation_ptc_validation(;limit=2,defect)
        @test !result["passed"]
        active=last(result["cases"])
        source=only(filter(c->c["quantity"]=="nonlinear source tracking",active["checks"]))
        @test !source["passed"]
        push!(controls["defects"],Dict("defect"=>string(defect),"zero_passed"=>first(result["cases"])["passed"],
            "active_rejected"=>!active["passed"],"active_tracking_max_abs"=>source["max_abs"],"active_tracking_max_ratio"=>source["max_ratio"]))
    end
    data=TOML.parsefile(_MPTC_REFERENCE_DEFAULT)
    for (id,stable_modes) in (("hsr_09",1),("hsr_10",0))
        case=only(filter(c->c["id"]==id,data["cases"]))
        matrix=_mptc_matrix(case["twiss"]["matrix"]);matrix[5,5]=1
        point=Float64.(case["twiss"]["point"])
        tracked=(u...)->Tuple(point+matrix*(collect(u)-point))
        checks=Dict{String,Any}[]
        result=_mptc_periodic!(checks,case,tracked)
        @test result["status"]=="unstable periodic orbit"
        @test result["stable_mode_count"]==stable_modes
        @test !result["periodic_verified"]
        @test all(c->c["passed"],checks)
        println("MADX-PTC INSTABILITY ",id," stable_modes=",stable_modes," PASS")
    end
end
open("/cfs/ad/dxu/Library/Julia/Octopus/validation/reference/madx_translation_controls_20261129.toml","w") do io
    TOML.print(io,controls)
end
