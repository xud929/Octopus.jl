# Stage 5: the public-configuration effectiveness contract, both metadata validators, the registry
# snapshot equality (before writing), the two task schemas' `machine` entries.
#   julia --project=. --threads=4 result/api_migration_2026_12_01/stage5/metrics5.jl <label>
using Octopus
const O = Octopus
label = isempty(ARGS) ? "run" : ARGS[1]
println("label: ", label, "  head: ", strip(read(`git rev-parse --short HEAD`, String)))
t0 = time()
r = validate(PublicConfigurationEffectivenessContract())
println("PublicConfigurationEffectivenessContract status: ", r.status, "  passed: ", r.passed, "  wall s: ", round(time() - t0; digits=1))
r.passed || println("  message: ", r.message)
for k in (:output_receipt_gaps, :output_receipt_pairs_checked, :output_receipt_pairs_by_task)
    haskey(r.metrics, k) && println("  metric ", k, " = ", repr(r.metrics[k]))
end
println("validate_configuration_metadata: ", validate_configuration_metadata())
m = validate_element_metadata()
println("validate_element_metadata passed: ", m.passed, " errors: ", length(m.errors), " default_pairs: ", m.default_pairs,
        " defaults_checked: ", m.defaults_checked)
snap = read(joinpath(pkgdir(O), "docs", "registry_snapshot.md"), String)
println("snapshot equal: ", registry_snapshot_markdown() == snap)
for (owner, schema) in (("TrackingTask", tracking_task_option_schema()), ("StrongStrongTask", strong_strong_task_option_schema()))
    println(owner, " schema keys: ", keys(schema), haskey(schema, :machine) ?
            "  machine: category=$(schema.machine.category) consumer=$(schema.machine.consumer) default=$(repr(schema.machine.default))" : "")
end
