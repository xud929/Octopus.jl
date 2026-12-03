# Stage 6: both metadata validators, the registry snapshot equality (before writing), the element parameter
# effectiveness contract with its ratchets and the RF cavities' rows, the public-configuration effectiveness
# contract, the RF schemas' new entries.
#   julia --project=. --threads=4 result/api_migration_2026_12_01/stage6/metrics6.jl <label> [skip_public]
using Octopus
const O = Octopus
label = isempty(ARGS) ? "run" : ARGS[1]
skip_public = length(ARGS) > 1 && ARGS[2] == "skip_public"
println("label: ", label, "  head: ", strip(read(`git rev-parse --short HEAD`, String)))
println("validate_configuration_metadata: ", validate_configuration_metadata())
m = validate_element_metadata()
println("validate_element_metadata passed: ", m.passed, " errors: ", length(m.errors), " default_pairs: ", m.default_pairs,
        " defaults_checked: ", m.defaults_checked)
for e in m.errors
    println("  error: ", e)
end
snap = read(joinpath(pkgdir(O), "docs", "registry_snapshot.md"), String)
println("snapshot equal: ", registry_snapshot_markdown() == snap)
for T in (ThinRFCavitySpec, ThinAcceleratingCavitySpec)
    s = parameter_schema(T)
    println(nameof(T), " schema: ", join(("$(k)[$(s[k].required ? "req" : "opt"),$(repr(s[k].unit))]" for k in (:voltage, :e0, :mc2, :charge, :strength, :beta0, :gamma0) if haskey(s, k)), " "))
end
t0 = time()
r = validate(ElementParameterEffectivenessContract())
println("ElementParameterEffectivenessContract status: ", r.status, "  passed: ", r.passed, "  wall s: ", round(time() - t0; digits=1))
r.passed || println("  message: ", r.message)
println("  checked: ", r.metrics[:checked], "  ignored: ", r.metrics[:ignored], "  rejected: ", r.metrics[:rejected],
        "  unperturbable: ", r.metrics[:unperturbable], "  expression_checked: ", r.metrics[:expression_checked],
        "  weak_evidence_count: ", r.metrics[:weak_evidence_count])
for k in ("thin_rf_cavity", "thin_accelerating_cavity"), p in ("voltage", "e0", "mc2", "charge", "strength", "beta0", "gamma0", "frequency", "phase", "L")
    name = "$(k).$(p)"
    dev = get(r.metrics[:deviations], name, nothing)
    println("  ", name, ": deviation=", dev === nothing ? "none" : repr(dev),
            name in r.metrics[:rejected_names] ? "  REJECTED " * r.metrics[:rejected_reasons][name] : "",
            name in r.metrics[:unperturbable_names] ? "  UNPERTURBABLE " * string(r.metrics[:unperturbable_reasons][name]) : "",
            name in r.metrics[:expression_checked_names] ? "  expr-checked" : "")
end
println("  rejected_names: ", r.metrics[:rejected_names])
println("  expression_refused_unnamed: ", r.metrics[:expression_refused_unnamed])
println("  expression_failures: ", r.metrics[:expression_failures])
if !skip_public
    t0 = time()
    rp = validate(PublicConfigurationEffectivenessContract())
    println("PublicConfigurationEffectivenessContract status: ", rp.status, "  passed: ", rp.passed, "  wall s: ", round(time() - t0; digits=1))
    rp.passed || println("  message: ", rp.message)
end
println("METRICS DONE")
