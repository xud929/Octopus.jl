# MAD-X source -> native Julia validation against stored PTC 5.09.03 results.
# Reference: madx_translation_reference.py; MODEL=1, EXACT=true, TIME=false,
# TOTALPATH=0, nocharge=true, method/NST recorded in each independent case.
# Coordinates: current PTC_TRACK T = Octopus z, PT = delta; no extra sign flip.
# Metrics: max coordinate/entry residual and floored relative residual, with
# separate tolerances for geometry, nonlinear tracks, finite differences,
# Taylor maps and periodic physical optics. Tolerances are declared below.
# Inputs: TOML oracle artifact; self-contained portable sources stored inside;
# original ESR/HSR inputs are required only for selected full-input cases.
# Outputs: TOML result with every comparison, residual, tolerance and status.
# No environment variables are read. key=value CLI options:
#   reference=validation/reference/madx_translation_ptc_5.09.03.toml
#   output=result/madx_translation_ptc.toml kinds=portable,esr,hsr
#   defect=none|sextupole_factorial|crab_sign|rf_voltage
#   esr=/path/to/esr.seq hsr=/path/to/EIC-HSR-main.zip limit=0
# Run: julia --project=. --threads=4 validation/madx_translation_ptc.jl
# Oracle regeneration requires optional cpymad; this comparator never runs it.
# HSR archive extraction uses the system unzip executable, never input eval.

using Octopus
using TOML
using SHA
using LinearAlgebra

const _MPTC_REFERENCE_DEFAULT = joinpath(@__DIR__, "reference", "madx_translation_ptc_5.09.03.toml")
const _MPTC_DEFECTS = (:none, :sextupole_factorial, :crab_sign, :rf_voltage)

# The new runtime and the oracle use the SAME finite-step splitting. These
# bounds cover floating arithmetic; they are not integrator-model tolerances.
const _MPTC_TOLERANCES = (
    survey_position=(atol=3e-9,rtol=0.0),
    survey_frame=(atol=3e-12,rtol=0.0),
    portable_tracking=(atol=3e-12,rtol=1e-11),
    full_tracking=(atol=3e-9,rtol=1e-9),
    portable_taylor=(atol=2e-10,rtol=2e-10),
    full_taylor=(atol=2e-7,rtol=2e-8),
    finite_difference=(atol=3e-7,rtol=1e-6),
    portable_optics=(atol=3e-8,rtol=3e-8),
    full_optics=(atol=3e-5,rtol=3e-6),
    tune=(atol=3e-8,rtol=0.0),
)

_mptc_matrix(rows) = reduce(vcat, permutedims.(Float64.(row) for row in rows))
_mptc_hash(path) = bytes2hex(sha256(read(path)))
_mptc_name(s) = replace(lowercase(String(s)), r":\d+$"=>"")
function _mptc_implicit_oracle_row(raw)
    name=lowercase(String(raw))
    # MAD-X get_drift creates new_elem_node(drift,0), whereas source
    # occurrences start at1. Keep the raw suffix until after this decision:
    # an explicit drift_1:1 may coexist with an implicit drift_1:0.
    return occursin(r"^drift_\d+:0$",name) ||
        endswith(_mptc_name(name),"\$start") || endswith(_mptc_name(name),"\$end")
end

function _mptc_compare!(checks, quantity, actual, expected, tolerance)
    a, b = Float64.(collect(actual)), Float64.(collect(expected))
    isempty(a) && error("$quantity: an empty comparison is not evidence")
    size(a) == size(b) || error("$quantity: size $(size(a)) differs from reference $(size(b))")
    all(isfinite,a) && all(isfinite,b) || error("$quantity: nonfinite comparison")
    residual = abs.(a .- b)
    bound = tolerance.atol .+ tolerance.rtol .* max.(1.0,abs.(b))
    ratio = maximum(map(residual,bound) do delta,limit
        iszero(limit) ? (iszero(delta) ? 0.0 : Inf) : delta/limit
    end)
    push!(checks,Dict("quantity"=>String(quantity),"count"=>length(a),
        "max_abs"=>maximum(residual),"max_ratio"=>ratio,
        "atol"=>tolerance.atol,"rtol"=>tolerance.rtol,"passed"=>ratio<=1))
    return ratio<=1
end

function _mptc_entries(line)
    result=Any[]
    function descend(object)
        spec=object isa LineEntry ? getfield(object,:spec) : object
        if spec isa ElementSpec{:line}
            for entry in line_entries(spec); descend(entry); end
        else
            push!(result,object)
        end
    end
    descend(line)
    isempty(result) && error("translated lattice has no physical placements")
    return result
end

function _mptc_runtime_map(line)
    # A long real machine is compiled placement by placement, then its SAME
    # native maps are walked dynamically. Unrolling 5,000 placements into one
    # generated function would obscure the comparison with compilation cost.
    ops=Any[compile_runtime(entry) for entry in _mptc_entries(line)]
    return (coords...) -> begin
        state=coords
        for op in ops
            state=op(state...)
        end
        state
    end
end

function _mptc_rotation(theta,phi,psi)
    cy,sy=cos(theta),sin(theta);cx,sx=cos(phi),sin(phi);cz,sz=cos(psi),sin(psi)
    # MAD-X W = Ry(theta) Rx(-phi) Rz(psi), row major.
    return (cy*cz-sy*sx*sz,-cy*sz-sy*sx*cz,sy*cx,
            cx*sz,cx*cz,sx,
            -sy*cz-cy*sx*sz,sy*sz-cy*sx*cz,cy*cx)
end

function _mptc_survey!(checks,line,reference,source_names)
    entries=_mptc_entries(line)
    frames=survey(line)
    length(frames)==length(entries)>0 || error("native survey dropped placements")
    n=length(reference["name"])
    n>0 || error("oracle survey is empty")
    all(length(reference[key])==n for key in ("s","x","y","z","theta","phi","psi")) ||
        error("oracle survey columns differ in length")
    all(all(isfinite,Float64.(reference[key])) for key in ("s","x","y","z","theta","phi","psi")) ||
        error("oracle survey contains nonfinite coordinates")
    explicit=Set(_mptc_name(name) for name in source_names)
    isempty(explicit) && error("source placement-name inventory is empty")
    buckets=Dict{String,Vector{Int}}()
    for (i,name) in enumerate(reference["name"])
        _mptc_implicit_oracle_row(name) && continue
        key=_mptc_name(name)
        push!(get!(buckets,key,Int[]),i)
    end
    missing=setdiff(Set(keys(buckets)),explicit)
    isempty(missing) || error("translator omitted original source-survey elements: $(sort!(collect(missing)))")
    seen=Dict{String,Int}(); actual=Float64[];expected=Float64[]
    actual_w=Float64[];expected_w=Float64[]
    compared=0
    for (entry,frame) in zip(entries,frames)
        # A LineEntry's own :name is its path vector. Source element labels
        # are stored on the spec and survive repeated placements unchanged.
        spec=entry isa LineEntry ? getfield(entry,:spec) : entry
        name=_mptc_name(getparam(spec,:name,""))
        name in explicit || continue
        occurrence=get(seen,name,0)+1;seen[name]=occurrence
        haskey(buckets,name) || error("native placement $name has no original source-survey row")
        occurrence<=length(buckets[name]) || error("native occurrence $name[$occurrence] has no reference")
        i=buckets[name][occurrence]
        append!(actual,(frame.s,frame.position...))
        append!(expected,(reference["s"][i],reference["x"][i],reference["y"][i],reference["z"][i]))
        append!(actual_w,frame.w)
        append!(expected_w,_mptc_rotation(reference["theta"][i],reference["phi"][i],reference["psi"][i]))
        compared+=1
    end
    compared==sum(length,values(buckets))>0 || error("survey did not compare every explicit source occurrence")
    _mptc_compare!(checks,"survey positions and arc",actual,expected,_MPTC_TOLERANCES.survey_position)
    _mptc_compare!(checks,"survey orientation frames",actual_w,expected_w,_MPTC_TOLERANCES.survey_frame)
    return compared
end

function _mptc_defect_source(source,defect)
    defect===:none && return source
    defect===:sextupole_factorial && return source*"\nks=2*ks;\n"
    defect===:crab_sign && return source*"\nvcrab=-vcrab;\n"
    defect===:rf_voltage && return source*"\nvrf=vrf*0.95;\n"
    error("unrecognized defect $defect")
end

function _mptc_case_input(case,work;esr=nothing,hsr=nothing,defect=:none)
    kind=case["kind"]
    if kind=="portable"
        source=case["source"]
        bytes2hex(sha256(source))==case["source_sha256"] || error("portable source hash mismatch")
        file=joinpath(work,"input.madx")
        write(file,_mptc_defect_source(source,defect))
        return file
    end
    defect===:none || error("intentional source defects apply to portable fixtures only")
    original=kind=="esr" ? something(esr,case["source_path"]) : something(hsr,case["source_path"])
    isfile(original) || error("$kind source absent: $original; pass $kind=...")
    _mptc_hash(original)==case["source_sha256"] || error("$kind original input hash differs from oracle")
    if kind=="esr"
        file=joinpath(work,"input.madx")
        write(file,read(original,String)*get(case,"source_append",""))
        return file
    end
    unzip=Sys.which("unzip")
    unzip===nothing && error("HSR archive comparison requires system unzip")
    archive_dir=joinpath(work,"archive");mkpath(archive_dir)
    run(`$unzip -q $original -d $archive_dir`)
    return joinpath(archive_dir,case["archive_entry"])
end

function _mptc_periodic!(checks,case,f)
    external=case["twiss"]
    external["status"]=="available" || return Dict("status"=>"reference unavailable","reason"=>external["reason"])
    point=Tuple(Float64.(external["point"]))
    expected=_mptc_matrix(external["matrix"])
    icase=external["icase"]
    icase==5 && (expected[5,5]=1.0) # PTC deliberately omits neutral coordinate.
    native=one_turn_matrix(f;point)
    full=case["kind"]!="portable"
    tolerance=full ? _MPTC_TOLERANCES.full_taylor : _MPTC_TOLERANCES.portable_taylor
    _mptc_compare!(checks,"Taylor map at PTC expansion point",native.matrix,expected,tolerance)
    if haskey(external,"point_end")
        actual_end=collect(f(point...));expected_end=external["point_end"]
        # Coasting PTC_TWISS suppresses the unconstrained path coordinate.
        indices=icase==5 ? [1,2,3,4,6] : collect(1:6)
        trajectory_tol=full ? _MPTC_TOLERANCES.full_tracking : _MPTC_TOLERANCES.portable_tracking
        _mptc_compare!(checks,"PTC optics expansion trajectory",actual_end[indices],expected_end[indices],trajectory_tol)
    end
    if get(external,"kind","")=="initial value"
        # The supplied unmatched lattice need not have a periodic reference.
        # Propagate each independent entrance mode's covariance with the
        # derivative of the actual tracking map, and compare the external
        # initial-value Twiss transport without inventing periodic tunes.
        beta0=permutedims(_mptc_matrix(external["beta"]))/(1+point[6])
        alpha0=permutedims(_mptc_matrix(external["alpha"]))
        beta_end=permutedims(_mptc_matrix(external["beta_end"]))/(1+external["point_end"][6])
        alpha_end=permutedims(_mptc_matrix(external["alpha_end"]))
        actual_beta=zeros(2,2);actual_alpha=zeros(2,2)
        for mode in 1:2
            sigma=zeros(6,6)
            q=2mode-1;p=2mode
            sigma[q,q]=beta0[mode,mode]
            sigma[q,p]=sigma[p,q]=-alpha0[mode,mode]
            sigma[p,p]=(1+alpha0[mode,mode]^2)/beta0[mode,mode]
            transported=native.matrix*sigma*transpose(native.matrix)
            for plane in 1:2
                actual_beta[mode,plane]=transported[2plane-1,2plane-1]
                actual_alpha[mode,plane]=-transported[2plane-1,2plane]
            end
        end
        optic_tol=full ? _MPTC_TOLERANCES.full_optics : _MPTC_TOLERANCES.portable_optics
        _mptc_compare!(checks,"initial-value physical beta transport",actual_beta,beta_end[1:2,1:2],optic_tol)
        _mptc_compare!(checks,"initial-value physical alpha transport",actual_alpha,alpha_end[1:2,1:2],optic_tol)
        return Dict("status"=>"initial-value transport","periodic_verified"=>false,
            "reason"=>"PTC periodic search and damped Newton did not converge; initial-value Twiss reference was computed",
            "expansion_point"=>collect(point),"fixed_point_residual"=>maximum(abs,native.provenance.fixed_point_residual))
    end
    # Compare actual analysis outputs from the tracked map. The PTC periodic
    # orbit is used as an independent expansion point, never refitted here.
    # PTC's coasting orbit is fixed transversely; its accumulated path is
    # unconstrained. Keep the full residual visible instead of falsely
    # claiming an exact six-dimensional fixed point of a coasting ring.
    options=(strict=false,scaling=:none,nonsymplectic=:flag,closed_orbit=:warn)
    tune_ref=Float64.(external["tunes"])
    analysis=icase==6 && abs(tune_ref[3])>1e-12 ?
        TwissDispersionAnalysis(;options...,longitudinal_mode=2pi*mod(abs(tune_ref[3]),1.0)) :
        TwissDispersionAnalysis(;options...)
    result=analyze(analysis,native)
    details=Dict{String,Any}("status"=>string(result.status),"degradations"=>string.(result.degradations),
        "failures"=>string.(result.failures),"fixed_point_residual"=>maximum(abs,native.provenance.fixed_point_residual))
    dimension=icase==5 ? 4 : 6
    external_eigenvalues=eigvals(expected[1:dimension,1:dimension])
    if any(abs(abs(value)-1)>1e-7 for value in external_eigenvalues)
        # PTC can print finite BETA/MU columns even after its converged
        # off-axis orbit has a hyperbolic linear spectrum. Those columns are
        # not a physically valid periodic Twiss reference. Check the actual
        # instability and the native analysis's stable-mode count instead.
        native_eigenvalues=eigvals(native.matrix[1:dimension,1:dimension])
        unused=collect(eachindex(native_eigenvalues));matched=ComplexF64[]
        for value in external_eigenvalues
            index=argmin(i->abs(native_eigenvalues[i]-value),unused)
            push!(matched,native_eigenvalues[index]);deleteat!(unused,findfirst(==(index),unused))
        end
        _mptc_compare!(checks,"unstable linear spectrum",vcat(real.(matched),imag.(matched)),
            vcat(real.(external_eigenvalues),imag.(external_eigenvalues)),tolerance)
        stable_count=Base.count(value->abs(abs(value)-1)<=1e-7 && imag(value)>1e-8,external_eigenvalues)
        # physical.tunes belongs to a COMPLETE normal-mode frame and is
        # empty by contract when any transverse pair is hyperbolic. Partial
        # stable modes live in the resolved ModeCluster.modes records.
        clusters=result.clusters.clusters
        native_stable_count=sum(is_determined(cluster.modes) ? length(determined_value(cluster.modes)) : 0 for cluster in clusters)
        _mptc_compare!(checks,"stable transverse cluster mode count",[native_stable_count],[stable_count],(atol=0.,rtol=0.))
        _mptc_compare!(checks,"unstable analysis cluster classification",
            [result.clusters.degeneracy_status===:unstable && any(c->c.classification===:unstable,clusters)],[true],(atol=0.,rtol=0.))
        _mptc_compare!(checks,"unstable whole-frame optics unavailable",
            [!is_determined(result.physical.normalizer) && !is_determined(result.physical.beta) &&
             result.physical.normalizer.reason===:unstable_spectrum && isempty(result.physical.tunes)],[true],(atol=0.,rtol=0.))
        details["analysis_status"]=string(result.status)
        details["status"]="unstable periodic orbit"
        details["periodic_verified"]=false
        details["linear_stability_verified"]=true
        details["stable_mode_count"]=stable_count
        details["native_stable_cluster_mode_count"]=native_stable_count
        details["native_physical_tunes"]=result.physical.tunes
        details["native_normalizer_reason"]=string(result.physical.normalizer.reason)
        details["native_cluster_classifications"]=string.(getproperty.(clusters,:classification))
        details["reference_eigenvalue_real"]=real.(external_eigenvalues)
        details["reference_eigenvalue_imag"]=imag.(external_eigenvalues)
        details["reason"]="reference Taylor spectrum is hyperbolic; printed PTC beta/tunes are not accepted as stable periodic optics"
        return details
    end
    result.status===:failed && return merge(details,Dict("comparison_failed"=>true))
    count=icase==5 ? 2 : 3
    tunes=result.physical.tunes
    length(tunes)>=count || return merge(details,Dict("comparison_failed"=>true,"reason"=>"too few native modes"))
    permutations=count==2 ? ((1,2),(2,1)) : ((1,2,3),(1,3,2),(2,1,3),(2,3,1),(3,1,2),(3,2,1))
    mismatch(p)=sum(abs(cos(tunes[p[i]])-cos(2pi*tune_ref[i])) for i in 1:count)
    perm=argmin(mismatch,permutations)
    _mptc_compare!(checks,"periodic tune cosines",[cos(tunes[perm[i]]) for i in 1:count],
        cos.(2pi.*tune_ref[1:count]),_MPTC_TOLERANCES.tune)
    beta,alpha=result.physical.beta,result.physical.alpha
    if !is_determined(beta) || !is_determined(alpha)
        details["comparison_failed"]=true;details["reason"]="native physical beta/alpha undetermined"
        return details
    end
    bm,am=determined_value(beta),determined_value(alpha)
    # PTC indexes (plane,mode), physical.* indexes (mode,plane). PTC's
    # reported beta also uses the closed-orbit momentum as its scale; the
    # tracked canonical momenta remain normalized to the lattice P0.
    eb=permutedims(_mptc_matrix(external["beta"]))/(1+point[6])
    ea=permutedims(_mptc_matrix(external["alpha"]))
    # Current PTC_TRACK/Twiss RE use canonical table z, but PTC's ALFA_j3
    # optics columns retain their internal (delta, opposite-z) plane order.
    # Beta is even; alpha is odd. Independently pinned by its eigenvectors.
    count==3 && (ea[:,3].*=-1)
    optic_tol=full ? _MPTC_TOLERANCES.full_optics : _MPTC_TOLERANCES.portable_optics
    _mptc_compare!(checks,"periodic physical beta",[bm[perm[i],j] for i in 1:count for j in 1:count],
        [eb[i,j] for i in 1:count for j in 1:count],optic_tol)
    _mptc_compare!(checks,"periodic physical alpha",[am[perm[i],j] for i in 1:count for j in 1:count],
        [ea[i,j] for i in 1:count for j in 1:count],optic_tol)
    eta=result.physical.eta
    if icase==5
        if is_determined(eta)
            _mptc_compare!(checks,"periodic physical dispersion",determined_value(eta),external["dispersion"],optic_tol)
        else
            details["comparison_failed"]=true;details["reason"]="native coasting dispersion undetermined"
        end
    end
    details["mode_permutation"]=collect(perm)
    return details
end

function _mptc_emitted_lattice(path)
    # The generated code is trusted output being tested, never MAD-X eval.
    # A fresh module catches reliance on the translator's local bindings.
    mod=Module(gensym(:TranslatedMADX))
    Base.include(mod,path)
    # Julia 1.12 applies world age to newly introduced global bindings too.
    # Inspect the included module in its new world, as an external caller
    # after include would, rather than reporting invisible fresh bindings.
    return Base.invokelatest() do
        isdefined(mod,:machine) && isdefined(mod,:lattice) || error("generated script omitted machine/lattice bindings")
        getfield(mod,:lattice)
    end
end

function _mptc_compare_case(case;esr=nothing,hsr=nothing,defect=:none)
    checks=Dict{String,Any}[]
    return mktempdir(prefix="octopus-madx-comparison-") do work
        input=_mptc_case_input(case,work;esr,hsr,defect)
        output=joinpath(work,"translated.jl")
        translated=translate_madx(input;output,nst=case["nst"],integrator_order=case["method"],sequence=case["sequence"])
        private_paths=collect(values(translated.variables))
        try
        diag=string.(translated.diagnostics)
        if case["kind"]=="portable" || case["kind"]=="hsr"
            any(occursin("match",lowercase(d)) for d in diag) || error("MATCH was not reported")
            any(occursin("survey",lowercase(d)) for d in diag) || error("SURVEY was not reported")
        end
        compared=_mptc_survey!(checks,translated.lattice.line,case["survey"],keys(translated.elements))
        f=_mptc_runtime_map(translated.lattice.line)
        actual=[collect(f(Float64.(point)...)) for point in case["initial"]]
        length(actual)==length(case["initial"])==length(case["final"])>=15 || error("tracking population incomplete")
        track_tol=case["kind"]=="portable" ? _MPTC_TOLERANCES.portable_tracking : _MPTC_TOLERANCES.full_tracking
        _mptc_compare!(checks,"nonlinear source tracking",reduce(vcat,actual),reduce(vcat,case["final"]),track_tol)
        step=Float64(case["difference_step"])
        matrix=reduce(hcat,[(actual[4+2i]-actual[5+2i])/(2step) for i in 0:5])
        _mptc_compare!(checks,"origin finite-difference map",matrix,_mptc_matrix(case["origin_difference_matrix"]),_MPTC_TOLERANCES.finite_difference)
        periodic=_mptc_periodic!(checks,case,f)
        # A module isolates Julia bindings, not Octopus's global knob table.
        # Remove the source translator's private roots so emitted code must
        # recreate every declaration itself. Hide all copied MAD-X inputs too.
        for path in reverse(private_paths);Octopus._forget_knob!(path);end
        for source in translated.sources
            startswith(abspath(source),abspath(work)*string(Base.Filesystem.path_separator)) ||
                error("validation refuses to rename an input outside its scratch directory")
            mv(source,source*".hidden")
        end
        emitted=_mptc_emitted_lattice(output)
        f_emitted=_mptc_runtime_map(emitted.line)
        emitted_actual=[collect(f_emitted(Float64.(point)...)) for point in case["initial"]]
        _mptc_compare!(checks,"emitted Julia tracking",reduce(vcat,emitted_actual),reduce(vcat,case["final"]),track_tol)
        emitted_checks=Dict{String,Any}[]
        emitted_compared=_mptc_survey!(emitted_checks,emitted.line,case["survey"],keys(translated.elements))
        emitted_periodic=_mptc_periodic!(emitted_checks,case,f_emitted)
        for check in emitted_checks
            check["quantity"]="emitted Julia "*check["quantity"]
            push!(checks,check)
        end
        passed=all(c["passed"] for c in checks) && !get(periodic,"comparison_failed",false) &&
            !get(emitted_periodic,"comparison_failed",false)
        complete=periodic["status"] in ("passed","degraded")
        report=Dict{String,Any}("id"=>case["id"],"kind"=>case["kind"],"passed"=>passed,
            "periodic_reference_available"=>complete,
            "checks"=>checks,"periodic"=>periodic,"survey_occurrences"=>compared,
            "emitted_periodic"=>emitted_periodic,"emitted_survey_occurrences"=>emitted_compared,
            "emitted_source_independence"=>true,
            "tracked_particles"=>length(actual),"diagnostic_count"=>length(diag),"diagnostics"=>diag)
        verdict=!passed ? "FAIL" : complete ? "PASS" : periodic["status"]=="unstable periodic orbit" ? "UNSTABLE" : "PARTIAL"
        println("MADX-PTC ",case["id"]," ",verdict," worst_ratio=",maximum(c["max_ratio"] for c in checks),
            " optics=",periodic["status"]," surveyed=",compared," tracked=",length(actual))
        flush(stdout)
        return report
        finally
            for path in reverse(private_paths);Octopus._forget_knob!(path);end
        end
    end
end

function madx_translation_ptc_validation(;reference=_MPTC_REFERENCE_DEFAULT,output=nothing,
        kinds=("portable",),defect=:none,esr=nothing,hsr=nothing,limit=0)
    defect in _MPTC_DEFECTS || throw(ArgumentError("defect must be one of $_MPTC_DEFECTS"))
    limit>=0 || throw(ArgumentError("limit must be nonnegative"))
    isempty(kinds) && throw(ArgumentError("at least one kind is required"))
    all(k in ("portable","esr","hsr") for k in kinds) || throw(ArgumentError("unknown source kind"))
    reference_bytes=read(reference)
    reference_hash=bytes2hex(sha256(reference_bytes))
    data=TOML.parse(String(reference_bytes))
    data["format_version"]==1 || error("unsupported reference format")
    by_id=Dict(c["id"]=>c for c in data["cases"])
    length(by_id)==length(data["cases"]) || error("duplicate reference case ids")
    for case in data["cases"]
        if haskey(case,"survey_case")
            case["survey"]=by_id[case["survey_case"]]["survey"]
        end
    end
    selected=filter(c->c["kind"] in kinds,data["cases"])
    isempty(selected) && error("no reference cases match requested kinds")
    limit>0 && (selected=selected[1:min(limit,length(selected))])
    # Intentional defect checks require an active source, not the zero case.
    if defect!==:none
        key=defect===:sextupole_factorial ? "k2" : defect===:crab_sign ? "crab_voltage_MV" : "rf_voltage_MV"
        any(!iszero(c["sample"][key]) for c in selected) || error("selected defect has no active witness")
    end
    println("MADX-PTC BEGIN selected=",length(selected)," defect=",defect)
    flush(stdout)
    reports=[_mptc_compare_case(case;esr,hsr,defect) for case in selected]
    result=Dict{String,Any}("passed"=>all(r["passed"] for r in reports),"seed"=>data["seed"],
        "periodic_reference_unavailable"=>[r["id"] for r in reports if !r["periodic_reference_available"]],
        "reference_sha256"=>reference_hash,"reference"=>abspath(reference),
        "defect"=>string(defect),"cases"=>reports,
        "not_verified"=>["CUDA execution","radiation and stochastic effects","global/RF fringe and radial Bessel models",
            "unbounded or universally quantified random configurations"])
    if output!==nothing
        mkpath(dirname(abspath(output)))
        open(output,"w") do io;TOML.print(io,result);end
    end
    println("MADX-PTC DIGEST cases=",length(reports)," failures=",count(r->!r["passed"],reports),
        " periodic_agreement=",count(r->r["passed"] && r["periodic_reference_available"],reports),
        " initial_value_agreement=",count(r->r["passed"] && r["periodic"]["status"]=="initial-value transport",reports),
        " instability_agreement=",count(r->r["passed"] && r["periodic"]["status"]=="unstable periodic orbit",reports),
        " unavailable_periodic_references=",count(r->!r["periodic_reference_available"],reports))
    return result
end

function _mptc_main(args)
    options=Dict{String,String}()
    allowed=("reference","output","kinds","defect","esr","hsr","limit")
    for arg in args
        pair=split(arg,'=';limit=2)
        length(pair)==2 && pair[1] in allowed || error("expected key=value; supported keys: $allowed")
        haskey(options,pair[1]) && error("duplicate option $(pair[1])")
        options[pair[1]]=pair[2]
    end
    result=madx_translation_ptc_validation(reference=get(options,"reference",_MPTC_REFERENCE_DEFAULT),
        output=get(options,"output",joinpath(@__DIR__,"..","result","madx_translation_ptc.toml")),
        kinds=Tuple(split(get(options,"kinds","portable"),',')),defect=Symbol(get(options,"defect","none")),
        esr=get(options,"esr",nothing),hsr=get(options,"hsr",nothing),limit=parse(Int,get(options,"limit","0")))
    result["passed"] || error("MAD-X/PTC translated-lattice comparisons failed")
    return result
end

function _mptc_live_field_sweep(reference=_MPTC_REFERENCE_DEFAULT)
    data=TOML.parsefile(reference)
    cases=filter(c->c["kind"]=="portable",data["cases"])
    length(cases)>=2 || error("live field sweep needs zero and active references")
    return mktempdir(prefix="octopus-madx-live-fields-") do work
        input=joinpath(work,"source.madx")
        write(input,first(cases)["source"])
        tr=translate_madx(input;nst=first(cases)["nst"],integrator_order=first(cases)["method"])
        private_paths=collect(values(tr.variables))
        worst=0.;checked=0
        try
            for key in ("kh","kv","ks","vrf","vcrab")
                haskey(tr.variables,key) || error("source field $key was frozen instead of remaining a live knob")
            end
            # Keep ONE translated lattice throughout the sweep. Source-valued
            # field knobs use MV / normalized magnetic coefficients; phase
            # overrides are explicitly in the native API's radians.
            for case in cases
                case["method"]==first(cases)["method"] && case["nst"]==first(cases)["nst"] ||
                    error("live sweep requires a common integration configuration")
                p=case["sample"]
                for (source,key) in (("kh","hkick"),("kv","vkick"),("ks","k2"),("vrf","rf_voltage_MV"),("vcrab","crab_voltage_MV"))
                    set_knob!(tr.variables[source],p[key])
                end
                set_param!(tr.elements["rf"],:phase,-2pi*p["rf_lag"])
                set_param!(tr.elements["cc"],:phase,-2pi*p["crab_lag"])
                f=_mptc_runtime_map(tr.lattice.line)
                for (point,expected) in zip(case["initial"],case["final"])
                    residual=maximum(abs.(collect(f(point...)).-expected))
                    worst=max(worst,residual)
                    residual<=3e-12 || error("live field sweep $(case["id"]) differs by $residual")
                    checked+=1
                end
            end
            println("MADX-PTC LIVE fields=5 configurations=",length(cases)," particles=",checked," max_abs=",worst)
            return (configurations=length(cases),particles=checked,max_abs=worst)
        finally
            for path in reverse(private_paths);Octopus._forget_knob!(path);end
        end
    end
end

abspath(PROGRAM_FILE)==(@__FILE__) && _mptc_main(ARGS)
