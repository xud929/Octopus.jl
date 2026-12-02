# 4C-4: regenerate the tracked example snapshots in format 3 (package mode, one process).
using Octopus
const S = "/tmp/claude-320114/api_migration/snap4c4"
const R = "/cfs/ad/dxu/Library/Julia/Octopus"
# 1. The weak-strong file of record: read with the explicit migration, written in format 3.
m, r = read_machine(joinpath(S, "old_weak_strong_machine_description.toml"); migrate_references=true, receipt=true)
println("weak-strong: format ", r.format, ", migrated ", r.migrated_references, ", design_references ", m.data[:design_references])
write_machine(joinpath(S, "new_weak_strong_body.toml"), m)
@assert read_machine(joinpath(S, "new_weak_strong_body.toml")) == m
# 2. The machine-description example's `variant`, by the committed recipe
#    (docs/history/audit_machine_description_composition_2026_11_29_evidence/machine_description_examples.jl).
cd(R)
include(joinpath(R, "examples", "machine_description.jl"))
mkpath(joinpath(S, "new"))
write_machine(joinpath(S, "new", "machine_description.toml"), variant)
write_machine(joinpath(S, "new", "machine_description_bundle.toml"), variant; split=:section)
@assert isempty(machine_diff(joinpath(S, "new", "machine_description.toml"), joinpath(S, "new", "machine_description_bundle.toml")))
@assert read_machine(joinpath(S, "new", "machine_description.toml")) == variant
println("machine-description: design_references ", variant.data[:design_references])
println("REGENERATE-4C4-PASS")
