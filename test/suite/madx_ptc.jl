# Stored external references keep this suite independent of MAD-X/cpymad and
# of the owner's original Downloads directory. The full-input campaign is a
# standalone validation; its stored provenance is checked here too.

@testset "MAD-X PTC references contain active seeded fields and both supplied input families" begin
    table=Octopus.TOML.parsefile(joinpath(@__DIR__,"..","..","validation","reference","madx_translation_ptc_5.09.03.toml"))
    @test table["format_version"]==1
    @test table["seed"]==261129
    cases=table["cases"]
    portable=filter(c->c["kind"]=="portable",cases)
    @test length(portable)>=32
    @test count(c->c["kind"]=="esr",cases)>=8
    @test count(c->c["kind"]=="hsr",cases)>=11
    @test length(table["invalid_inputs"])==1
    @test occursin("line contains unknown element: ir12_lo",only(table["invalid_inputs"])["log_tail"])
    @test length(table["source_files"])>=5
    @test length(table["generator_versions"]["libmadx_sha256"])==64
    for key in ("hkick","vkick","k2","rf_voltage_MV","crab_voltage_MV")
        values=[c["sample"][key] for c in portable]
        @test any(iszero,values)
        @test any(>(0),values)
        @test any(<(0),values)
    end
    @test any(c->c["sample"]["charge"]<0,portable)
    @test all(c->length(c["initial"])==length(c["final"])>=15,cases)
    @test all(c->all(w->w["turn"]==1 && isapprox(w["s"],c["length"];atol=2e-8),c["endpoint_witnesses"]),cases)
    @test all(c->c["recorded_configuration"]["flags"]["TIME"]=="FALSE",cases)
    @test all(c->c["recorded_configuration"]["effective_charge"]==1,cases)
    for case in filter(c->haskey(c,"sample"),cases)
        @test !isempty(case["consumed_source_fields"])
        @test all(isapprox(value,case["sample"][key];rtol=2e-14,atol=1e-18)
                  for (key,value) in case["consumed_source_fields"])
    end
end

if _lane_gate("MAD-X source and emitted Julia agree with stored PTC tracking, survey and Twiss")
@testset "MAD-X source and emitted Julia agree with stored PTC tracking, survey and Twiss" begin
    include(joinpath(@__DIR__,"..","..","validation","madx_translation_ptc.jl"))
    result=madx_translation_ptc_validation()
    @test result["passed"]
    @test length(result["cases"])>=32
    @test all(c->c["survey_occurrences"]>0,result["cases"])
    @test all(c->c["tracked_particles"]>=15,result["cases"])
    @test all(c->length(c["checks"])>=8,result["cases"])
end

@testset "MAD-X PTC comparison detects sextupole, crab sign and RF normalization defects" begin
    # The preceding include is a full-lane resource shared in this file only.
    # First two cases contain a zero witness and a simultaneously active one.
    for defect in (:sextupole_factorial,:crab_sign,:rf_voltage)
        result=madx_translation_ptc_validation(;limit=2,defect)
        @test !result["passed"]
        @test any(c->any(check->!check["passed"] && check["quantity"]=="nonlinear source tracking",c["checks"]),result["cases"])
    end
end

@testset "MAD-X survey coverage includes explicitly named drift_1 and rejects nonfinite rows" begin
    line=BeamLine("coverage",DriftSpec(name="drift_1",L=1),MarkerSpec(name="q"))
    reference=Dict{String,Any}("name"=>["drift_1:1","q:1"],"s"=>[1.,1.],
        "x"=>[0.,0.],"y"=>[0.,0.],"z"=>[1.,1.],"theta"=>[0.,0.],"phi"=>[0.,0.],"psi"=>[0.,0.])
    checks=Dict{String,Any}[]
    @test _mptc_survey!(checks,line,reference,["drift_1","q"])==2
    @test all(c->c["passed"],checks)
    bad=deepcopy(reference);bad["z"][1]=NaN
    @test_throws ErrorException _mptc_survey!(Dict{String,Any}[],line,bad,["drift_1","q"])
    dropped=BeamLine("dropped",MarkerSpec(name="q"))
    @test_throws ErrorException _mptc_survey!(Dict{String,Any}[],dropped,reference,["q"])
    @test _mptc_implicit_oracle_row("drift_1:0")
    @test !_mptc_implicit_oracle_row("drift_1:1")
end

@testset "MAD-X emitted Julia recreates knobs without translator state" begin
    mktempdir() do dir
        input=joinpath(dir,"source.madx");output=joinpath(dir,"native.jl")
        write(input,"beam,energy=3; ks=.3; s:sextupole,l=.2,k2:=ks; ring:line=(s);use,period=ring;")
        tr=translate_madx(input;output)
        private_paths=collect(values(tr.variables))
        try
            @test !isempty(private_paths)
            for path in private_paths;Octopus._forget_knob!(path);end
            # The source is removed and every declaration is deliberately
            # omitted: a fresh module alone must not let leaked knobs mask it.
            mv(input,input*".hidden")
            write(output,replace(tr.julia,r"(?m)^@knob[^\n]*\n"=>""))
            failure=try
                lattice=_mptc_emitted_lattice(output)
                _mptc_runtime_map(lattice.line)
                nothing
            catch e
                e
            end
            @test failure!==nothing
            @test occursin("knob",lowercase(sprint(showerror,failure)))
        finally
            for path in private_paths;Octopus._forget_knob!(path);end
        end
    end
end

@testset "MAD-X current PTC frame-change signs and longitudinal path offsets" begin
    table=Octopus.TOML.parsefile(joinpath(@__DIR__,"..","..","validation","reference","madx_translation_ptc_5.09.03.toml"))
    @test Set(c["name"] for c in table["patch_witnesses"])==Set(("translation","xrotation","yrotation","srotation"))
    mktempdir() do dir
        for witness in table["patch_witnesses"]
            input=joinpath(dir,witness["name"]*".madx")
            write(input,witness["source"])
            tr=translate_madx(input;nst=witness["recorded_configuration"]["nst"],integrator_order=witness["recorded_configuration"]["method"])
            f=_mptc_runtime_map(tr.lattice.line)
            for (point,reference) in zip(witness["initial"],witness["final"])
                @test maximum(abs.(collect(f(point...)).-reference))<5e-14
            end
        end
    end
end

@testset "MAD-X translated field knobs vary against every seeded PTC configuration" begin
    receipt=_mptc_live_field_sweep()
    @test receipt.configurations>=32
    @test receipt.particles>=15*receipt.configurations
    @test receipt.max_abs<=3e-12
end

@testset "MAD-X default second-order integration agrees with independent PTC references" begin
    path=joinpath(@__DIR__,"..","..","validation","reference","madx_translation_ptc_method2_5.09.03.toml")
    table=Octopus.TOML.parsefile(path)
    @test length(table["cases"])==4
    @test all(c->c["method"]==2 && c["recorded_configuration"]["method"]==2,table["cases"])
    result=madx_translation_ptc_validation(;reference=path)
    @test result["passed"]
    @test all(c->c["emitted_source_independence"],result["cases"])
    live=_mptc_live_field_sweep(path)
    @test live.configurations==4 && live.particles==60
    @test live.max_abs<=3e-12
end

@testset "MAD-X PTC optics classifier rejects printed beta at hyperbolic periodic points" begin
    table=Octopus.TOML.parsefile(joinpath(@__DIR__,"..","..","validation","reference","madx_translation_ptc_5.09.03.toml"))
    for (id,stable_modes) in (("hsr_09",1),("hsr_10",0))
        case=only(filter(c->c["id"]==id,table["cases"]))
        matrix=_mptc_matrix(case["twiss"]["matrix"]);matrix[5,5]=1
        point=Float64.(case["twiss"]["point"])
        tracked=(u...)->Tuple(point+matrix*(collect(u)-point))
        checks=Dict{String,Any}[]
        result=_mptc_periodic!(checks,case,tracked)
        @test result["status"]=="unstable periodic orbit"
        @test result["stable_mode_count"]==stable_modes
        @test result["native_stable_cluster_mode_count"]==stable_modes
        @test isempty(result["native_physical_tunes"])
        @test result["native_normalizer_reason"]=="unstable_spectrum"
        @test !result["periodic_verified"]
        @test all(c->c["passed"],checks)
    end
end
end
