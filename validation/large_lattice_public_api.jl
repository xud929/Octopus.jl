# Full-machine public API acceptance and first-call/warm compilation receipt.
# Reference: docs/design/large_lattice_execution.md and the independently
# generated MAD-X PTC table used by madx_translation_ptc.jl. The comparator's
# tolerances and periodic-optics checks are reused, not copied.
# Configuration: CPUThreadsExecutionPolicy(threads=4), one turn, original
# PTC particles/expansion point and recorded method/NST. Public analyze uses
# symplectic_rtol=1e-10, closed_orbit=:warn and scaling=:none: PTC coasting
# closed orbits do not constrain the longitudinal path coordinate. A degraded
# coasting status is recorded, never relabelled a six-dimensional fixed point.
# Inputs: the PTC reference TOML and the original ESR/HSR inputs; system unzip
# for HSR extraction. No MAD-X, cpymad or Python is executed by this script.
# Outputs: output/receipt.toml, emitted native Julia files and timed metrics.
# Timing scope: first call for each input, then a repeat in ONE Julia process;
# emitted ESR and HSR reuse code compiled while processing source ESR.
# Environment overrides: none. key=value CLI options:
#   reference=validation/reference/madx_translation_ptc_5.09.03.toml
#   esr=/path/to/esr.seq hsr=/path/to/EIC-HSR-main.zip
#   esr_case=esr_000 hsr_case=hsr_02 output=result/large_lattice_public_api
# Run from the repository root, with no competing Julia jobs for timing:
#   julia --compiled-modules=existing --project=. --threads=4 validation/large_lattice_public_api.jl
# No GPU tracking is performed; this is not a substitute for the CUDA gate.

include(joinpath(@__DIR__, "madx_translation_ptc.jl"))

function _large_public_timed!(measurements, label, f)
    run = @timed f()
    push!(measurements, Dict("operation"=>label, "seconds"=>run.time,
        "allocated_bytes"=>run.bytes, "gc_seconds"=>run.gctime,
        "compile_seconds"=>run.compile_time))
    println("LARGE-PUBLIC ",label," seconds=",run.time," bytes=",run.bytes)
    flush(stdout)
    return run.value
end

function _large_public_rep(initial)
    return Phase6DRep(([Float64(point[j]) for point in initial] for j in 1:6)...)
end

function _large_public_value(value)
    value === nothing && return "nothing"
    value isa Symbol && return string(value)
    value isa NamedTuple && return Dict(string(k)=>_large_public_value(v) for (k,v) in pairs(value))
    value isa Union{Tuple,AbstractArray} && return [_large_public_value(v) for v in value]
    value isa Union{AbstractString,Integer,AbstractFloat,Bool} && return value
    return repr(value)
end

function _large_public_configuration(result)
    entries = configuration_report(result)
    for (name,expected) in pairs((symplectic_rtol=1e-10,scaling=:none,closed_orbit=:warn,strict=false))
        entry = only(filter(e->e.name===name,entries))
        entry.status===:resolved && isequal(entry.resolved,expected) ||
            error("public analysis did not read its requested $(name)")
    end
    return [Dict("name"=>string(e.name),"requested"=>_large_public_value(e.requested),
        "resolved"=>_large_public_value(e.resolved),"status"=>string(e.status),
        "reason"=>e.reason,"consumer"=>string(e.consumer)) for e in entries]
end

function _large_public_determined(value)
    result = Dict{String,Any}("status"=>string(value.status),
        "reason"=>string(value.reason),"detail"=>value.detail)
    is_determined(value) && (result["value"] = _large_public_value(determined_value(value)))
    return result
end

function _large_public_benchmark(lattice, case, label)
    measurements = Dict{String,Any}[]
    checks = Dict{String,Any}[]
    policy = CPUThreadsExecutionPolicy(threads=4)
    task = _large_public_timed!(measurements,label*" task construction",
        ()->TrackingTask(lattice;policy,loss_report=false))
    first_rep, warm_rep = _large_public_rep(case["initial"]), _large_public_rep(case["initial"])
    _large_public_timed!(measurements,label*" execute first call",
        ()->execute!(task,first_rep;turns=1,start_turn=0))
    _large_public_timed!(measurements,label*" execute warm",
        ()->execute!(task,warm_rep;turns=1,start_turn=0))
    actual = [collect(first_rep[i]) for i in 1:length(first_rep)]
    warm = [collect(warm_rep[i]) for i in 1:length(warm_rep)]
    isequal(actual,warm) || error("public repeated tracking changed coordinates")
    _mptc_compare!(checks,"public TrackingTask PTC coordinates",
        reduce(vcat,actual),reduce(vcat,case["final"]),_MPTC_TOLERANCES.full_tracking)
    point = Tuple(Float64.(case["twiss"]["point"]))
    lm = _large_public_timed!(measurements,label*" one_turn_matrix first call",
        ()->one_turn_matrix(lattice;point))
    warm_lm = _large_public_timed!(measurements,label*" one_turn_matrix warm",
        ()->one_turn_matrix(lattice;point))
    isequal(lm.matrix,warm_lm.matrix) || error("public repeated linearization changed the matrix")
    expected = _mptc_matrix(case["twiss"]["matrix"])
    case["twiss"]["icase"]==5 && (expected[5,5]=1.0)
    _mptc_compare!(checks,"public one_turn_matrix PTC Taylor map",
        lm.matrix,expected,_MPTC_TOLERANCES.full_taylor)
    analysis = TwissDispersionAnalysis(strict=false,scaling=:none,
        symplectic_rtol=1e-10,closed_orbit=:warn)
    optics = _large_public_timed!(measurements,label*" analyze first call",()->analyze(analysis,lm))
    warm_optics = _large_public_timed!(measurements,label*" analyze warm",()->analyze(analysis,warm_lm))
    optics.status==warm_optics.status || error("public analysis status changed on a repeat")
    optics.status===:failed && error("public full-machine analysis failed")
    direct_optics = _large_public_timed!(measurements,label*" analyze lattice",
        ()->analyze(analysis,lattice;point))
    direct_optics.status==optics.status || error("direct lattice analysis changed its status")
    isequal(direct_optics.physical.tunes,optics.physical.tunes) ||
        error("direct lattice analysis changed its physical tunes")
    configuration = _large_public_configuration(optics)
    direct_configuration = _large_public_configuration(direct_optics)
    # The same independent periodic optics comparisons as the main oracle,
    # now evaluated through the scalable public linearization's cached map.
    periodic = _mptc_periodic!(checks,case,Octopus._linearizable(lattice))
    get(periodic,"comparison_failed",false) && error("public periodic optics differ from PTC")
    all(c["passed"] for c in checks) || error("public full-machine PTC comparison failed")
    audit_rep = _large_public_rep(case["initial"])
    audit = with_execution_audit() do
        execute!(task,audit_rep;turns=1,start_turn=0)
    end
    plans = filter(r->r.consumer===:cpu_tracking_plan,execution_receipts(audit))
    isempty(plans) && error("the full-machine public task never recorded its bounded execution plan")
    all(r.values.workers==4 for r in plans) || error("the public task ignored its worker request")
    all(r.values.strategy===:elementwise for r in plans) ||
        error("the native full-machine task lost its elementwise execution route")
    return Dict("label"=>label,"placements"=>length(lattice.line),
        "particles"=>length(actual),"matrix_max_abs"=>maximum(abs,lm.matrix),
        "fixed_point_residual"=>collect(lm.provenance.fixed_point_residual),
        "analysis_status"=>string(optics.status),
        "direct_lattice_analysis_status"=>string(direct_optics.status),
        "analysis_configuration"=>configuration,"direct_analysis_configuration"=>direct_configuration,
        "symplectic_defect"=>_large_public_value(optics.symplectic_defect),
        "symplectic_rule"=>string(optics.diagnostics.symplectic_rule),
        "closed_orbit_diagnostic"=>_large_public_determined(optics.diagnostics.closed_orbit),
        "closed_orbit_residual"=>_large_public_determined(optics.closed_orbit),
        "strategy"=>string(first(plans).values.strategy),
        "workers"=>first(plans).values.workers,"measurements"=>measurements,
        "checks"=>checks,"periodic"=>periodic,
        "final_coordinates"=>actual,"matrix"=>[collect(row) for row in eachrow(lm.matrix)],
        "passed"=>true)
end

function _large_public_main(args)
    Threads.nthreads(:default)==4 || error("run the public API probe with --threads=4")
    opts = Dict(split(arg,'=';limit=2)[1]=>split(arg,'=';limit=2)[2] for arg in args)
    allowed = Set(("reference","output","esr","hsr","esr_case","hsr_case"))
    isempty(setdiff(Set(keys(opts)),allowed)) || error("unknown public API probe option")
    reference = get(opts,"reference",_MPTC_REFERENCE_DEFAULT)
    directory = abspath(get(opts,"output",joinpath(@__DIR__,"..","result","large_lattice_public_api")))
    mkpath(directory)
    data = TOML.parsefile(reference)
    rows = Dict{String,Any}[]
    requested = (get(opts,"esr_case","esr_000"),get(opts,"hsr_case","hsr_02"))
    for (index,id) in enumerate(requested)
        case = only(filter(c->c["id"]==id,data["cases"]))
        occursin(r"^[A-Za-z0-9_]+$",id) || error("invalid reference case id")
        mktempdir(prefix="octopus-large-public-") do work
            source = _mptc_case_input(case,work;
                esr=get(opts,"esr",nothing),hsr=get(opts,"hsr",nothing),defect=:none)
            generated = joinpath(directory,id*"_translated.jl")
            translation_measurements = Dict{String,Any}[]
            translated = _large_public_timed!(translation_measurements,id*" source translation",
                ()->translate_madx(source;output=generated,sequence=case["sequence"],
                    namespace=Symbol("large_public_",index),nst=case["nst"],integrator_order=case["method"]))
            result = _large_public_benchmark(translated.lattice,case,id*" source")
            result["id"] = id
            result["translation_measurements"] = translation_measurements
            result["diagnostics"] = string.(translated.diagnostics)
            result["generated_sha256"] = bytes2hex(sha256(read(generated)))
            if case["kind"]=="esr"
                # A fresh Julia module is not a fresh global knob registry.
                # Forget these private paths so the artifact must recreate
                # them, and hide scratch source inputs before loading it.
                for path in reverse(collect(values(translated.variables)))
                    Octopus._forget_knob!(path)
                end
                for file in translated.sources
                    startswith(abspath(file),abspath(work)*string(Base.Filesystem.path_separator)) ||
                        error("refusing to hide a source outside the scratch directory")
                    mv(file,file*".hidden")
                end
                emitted = _mptc_emitted_lattice(generated)
                emitted_result = _large_public_benchmark(emitted,case,id*" emitted Julia")
                isequal(result["final_coordinates"],emitted_result["final_coordinates"]) ||
                    error("source and emitted public tasks differ")
                isequal(result["matrix"],emitted_result["matrix"]) ||
                    error("source and emitted public matrices differ")
                result["emitted"] = emitted_result
                result["emitted_source_independence"] = true
            end
            push!(rows,result)
            open(joinpath(directory,"receipt.toml"),"w") do io
                TOML.print(io,Dict("julia_version"=>string(VERSION),"threads"=>Threads.nthreads(:default),
                    "gpu_execution"=>false,"reference"=>abspath(reference),
                    "timing_scope"=>"first call per input and warm repeat in one shared Julia process; later inputs reuse compiled code",
                    "reference_sha256"=>_mptc_hash(reference),"cases"=>rows);sorted=true)
            end
            println("LARGE-PUBLIC CASE PASS ",id)
            flush(stdout)
        end
    end
    println("LARGE-PUBLIC PASS cases=",length(rows)," emitted_esr=true gpu_execution=false")
end

abspath(PROGRAM_FILE)==(@__FILE__) && _large_public_main(ARGS)
