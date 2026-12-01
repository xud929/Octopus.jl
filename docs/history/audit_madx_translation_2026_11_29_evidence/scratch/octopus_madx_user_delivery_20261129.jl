using Octopus, TOML, SHA, Dates

project_root="/cfs/ad/dxu/Library/Julia/Octopus"
output_root=joinpath(project_root,"result","madx_translation_20261129")
source_root="/tmp/octopus-madx-user-delivery-sources-20261129"
archive_root=joinpath(source_root,"EIC-HSR-main")
esr_input="/cfs/ad/dxu/Downloads/261129/esr-main-10GeV-HSR275-1IP.seq"
source_hashes=TOML.parsefile("/tmp/octopus-madx-user-source-hashes-20261129.toml")
expected_archive_sources=Dict(row["entry"]=>row["sha256"] for row in source_hashes["sources"])
archive_input=source_hashes["archive_path"]
sha(path)=bytes2hex(sha256(read(path)))
@assert sha(archive_input)==source_hashes["archive_sha256"]
reference_path=joinpath(project_root,"validation","reference","madx_translation_ptc_5.09.03.toml")
reference=TOML.parsefile(reference_path)
reference_cases=reference["cases"]
esr_case=first(c for c in reference_cases if c["kind"]=="esr" && isempty(get(c,"source_append","")))
hsr_cases=Dict(c["archive_entry"]=>c for c in reference_cases if c["kind"]=="hsr")
fallback_hsr=first(c for c in reference_cases if c["kind"]=="hsr")
generated_at=Dates.format(Dates.now(Dates.UTC),dateformat"yyyy-mm-ddTHH:MM:SS")*"Z"

function source_record(path)
    digest=sha(path)
    if path==realpath(esr_input)
        return Dict("path"=>esr_input,"sha256"=>digest,"kind"=>"madx_file")
    end
    entry=replace(relpath(path,realpath(source_root)),'\\'=>'/')
    @assert haskey(expected_archive_sources,entry)
    @assert digest==expected_archive_sources[entry]
    return Dict("path"=>entry,"sha256"=>digest,"kind"=>"archive_member",
                "archive_path"=>archive_input,"archive_sha256"=>source_hashes["archive_sha256"])
end
function source_label(path)
    path==realpath(esr_input) && return esr_input
    replace(relpath(path,realpath(source_root)),'\\'=>'/')
end
function diagnostic_record(d)
    Dict("severity"=>String(d.severity),"code"=>String(d.code),"command"=>d.command,
         "file"=>source_label(d.location.file),"line"=>d.location.line,
         "column"=>d.location.column,"message"=>d.message)
end
function plain(x)
    x isa NamedTuple && return Dict(String(k)=>plain(v) for (k,v) in pairs(x))
    x isa Symbol && return String(x)
    x isa AbstractDict && return Dict(String(k)=>plain(v) for (k,v) in x)
    x isa Tuple && return [plain(v) for v in x]
    x isa AbstractVector && return [plain(v) for v in x]
    x
end
function write_toml(path,data)
    mkpath(dirname(path))
    open(path,"w") do io
        TOML.print(io,data;sorted=true)
    end
end
function metadata(t,input,relative_output,reference_case)
    ref=t.lattice.reference
    diagnostics=diagnostic_record.(t.diagnostics)
    counts=Dict{String,Int}()
    for d in t.diagnostics
        key=String(d.code); counts[key]=get(counts,key,0)+1
    end
    Dict("format_version"=>1,"status"=>"translated","generated_at_utc"=>generated_at,
         "input"=>input,"julia_file"=>relative_output,"lattice_name"=>t.lattice.name,
         "native_placements"=>length(t.lattice.line),"source_file_count"=>length(t.sources),
         "circumference_m"=>Octopus.total_length(t.lattice.line),
         "configuration"=>plain(t.options),"configuration_reference_case"=>reference_case["id"],
         "reference"=>Dict("charge_e"=>ref.charge,"mc2_eV"=>ref.mc2,"energy_key"=>String(ref.energy_key),
             "typed_energy_value"=>getproperty(ref,ref.energy_key),"E0_eV"=>ref.E0,"p0c_eV"=>ref.p0c,
             "beta0"=>ref.beta0,"gamma0"=>ref.gamma0,"native_brho_Tm"=>ref.brho),
         "variables"=>Dict(name=>String(path) for (name,path) in t.variables),
         "diagnostic_counts"=>counts,"diagnostics"=>diagnostics,
         "sources"=>source_record.(t.sources),"emitted_julia_sha256"=>sha(joinpath(output_root,relative_output)),
         "native_julia_roundtrip"=>"passed",
         "validation_scope"=>"Native Julia is loaded unchanged in a fresh module and compared structurally; physics acceptance is recorded separately by the PTC campaign.")
end

mkpath(output_root)
entries=Dict{String,Any}[]
inputs=[(path=esr_input,entry=esr_input,output="esr.jl",case=esr_case)]
for (directory,_,files) in walkdir(archive_root)
    "hsr.madx" in files && directory!=archive_root || continue
    path=joinpath(directory,"hsr.madx")
    entry=replace(relpath(path,source_root),'\\'=>'/')
    scenario=replace(relpath(directory,archive_root),'\\'=>'/')
    output=joinpath("hsr",scenario*".jl")
    case=get(hsr_cases,entry,fallback_hsr)
    push!(inputs,(path=path,entry=entry,output=output,case=case))
end
sort!(inputs;by=item->item.output=="esr.jl" ? "" : item.output)
for item in inputs
    path,entry,relative_output,case=item.path,item.entry,item.output,item.case
    native_path=joinpath(output_root,relative_output)
    mkpath(dirname(native_path))
    try
        t=translate_madx(path;output=native_path,nst=case["nst"],integrator_order=case["method"])
        @assert !occursin("translate_madx(",t.julia)
        generated=Module(gensym(:OctopusNativeDelivery))
        restored=Base.include(generated,native_path)
        @assert restored isa Machine
        @assert isempty(machine_diff(t.machine,restored))
        receipt=metadata(t,entry,relative_output,case)
        diagnostic_path=splitext(native_path)[1]*".toml"
        write_toml(diagnostic_path,receipt)
        push!(entries,Dict("status"=>"translated","input"=>entry,
             "julia_file"=>replace(relative_output,'\\'=>'/'),"diagnostics_file"=>replace(relpath(diagnostic_path,output_root),'\\'=>'/'),
             "julia_sha256"=>sha(native_path),"diagnostics_sha256"=>sha(diagnostic_path),
             "native_placements"=>length(t.lattice.line),"circumference_m"=>Octopus.total_length(t.lattice.line)))
        println("DELIVERY PASS ",relative_output," placements=",length(t.lattice.line))
        for knob in reverse(collect(values(t.variables))); Octopus._forget_knob!(knob); end
    catch e
        expected=occursin("/lo-8s-2s/041-05-collision/",path) && e isa MADXTranslationError && occursin("ir12_lo",e.message)
        expected || rethrow()
        p=Octopus._MADXProgram(dirname(path))
        Octopus._madx_read!(p,path,MADXSourceLocation(path,1,1))
        invalid_path=joinpath(output_root,"invalid","hsr_lo-8s-2s_041-05-collision.toml")
        receipt=Dict("format_version"=>1,"status"=>"source_error","generated_at_utc"=>generated_at,
            "input"=>entry,"error_type"=>"MADXTranslationError","message"=>e.message,
            "file"=>source_label(e.location.file),"line"=>e.location.line,"column"=>e.location.column,
            "native_julia_written"=>false,"sources"=>source_record.(p.sources),
            "diagnostics"=>diagnostic_record.(p.diagnostics),
            "explanation"=>"The supplied low-energy line references ir12_lo and ir02s_lo, which are not defined in the archive; no replacement geometry was invented.")
        write_toml(invalid_path,receipt)
        push!(entries,Dict("status"=>"source_error","input"=>entry,
            "error_receipt"=>replace(relpath(invalid_path,output_root),'\\'=>'/'),"error_receipt_sha256"=>sha(invalid_path)))
        println("DELIVERY EXPECTED SOURCE ERROR ",entry)
    end
end
@assert count(row->row["status"]=="translated",entries)==12
@assert count(row->row["status"]=="source_error",entries)==1
translator_files=["src/lattice/madx_parser.jl","src/lattice/madx_translate.jl","src/elements/ptc_finite_length.jl"]
manifest=Dict("format_version"=>1,"generated_at_utc"=>generated_at,
    "translated_count"=>12,"rejected_source_count"=>1,
    "description"=>"Editable native Octopus Julia lattices and source-located translation diagnostics. MATCH, SURVEY and TWISS workflows were not executed or translated.",
    "usage"=>"julia --project=/path/to/Octopus -e 'machine = include(\"esr.jl\"); lattice = only(machine.lattices)'",
    "original_inputs"=>[Dict("path"=>esr_input,"sha256"=>sha(esr_input)),
                        Dict("path"=>archive_input,"sha256"=>sha(archive_input))],
    "translator_sources"=>[Dict("path"=>path,"sha256"=>sha(joinpath(project_root,path))) for path in translator_files],
    "ptc_reference_table"=>Dict("path"=>relpath(reference_path,project_root),"sha256"=>sha(reference_path)),
    "outputs"=>entries)
write_toml(joinpath(output_root,"manifest.toml"),manifest)
println("DELIVERY COMPLETE ",output_root," translated=12 source_errors=1")
