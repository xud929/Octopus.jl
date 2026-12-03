#!/bin/bash
# Stage 5 inventory greps (Part A). Run from the repository root; prints, per grep, the command
# and the count of matching lines by file. Trees: src ext test validation profiling examples, and
# docs without docs/history (frozen; counted separately as one total).
cd "$(git rev-parse --show-toplevel)" || exit 1
echo "HEAD $(git rev-parse --short HEAD) dirty=$(git status --porcelain | wc -l)"
T="src ext test validation profiling examples docs"
run() {  # $1 label, $2 ERE pattern
  echo; echo "== $1"; echo "   grep -rnE '$2' $T (docs/history excluded below)"
  grep -rnE "$2" $T --include='*.jl' --include='*.md' --include='*.toml' 2>/dev/null \
    | grep -v '^docs/history/' | grep -v '\.ipynb_checkpoints' | awk -F: '{print $1}' | sort | uniq -c | sort -nr | head -25
  echo "   total(non-history): $(grep -rnE "$2" $T --include='*.jl' --include='*.md' --include='*.toml' 2>/dev/null | grep -v '^docs/history/' | grep -v '\.ipynb_checkpoints' | wc -l)   docs/history lines: $(grep -rnE "$2" docs/history 2>/dev/null | wc -l)"
}
run "S1 TrackingTask( constructions and mentions" 'TrackingTask\('
run "S2 StrongStrongTask( constructions and mentions" 'StrongStrongTask\('
run "S3 StrongStrongTask(machine, :A, :B) pairing by name (one line)" 'StrongStrongTask\([^(),]*,[[:space:]]*(:[A-Za-z_]|"[A-Za-z_])'
run "S4 TrackingTask(Machine(...)) inline" 'TrackingTask\([[:space:]]*Machine\('
run "S5 the amendment-27 remedy spelling Machine(m[:NAME]; data = m.data)" 'Machine\([A-Za-z_0-9]+\[[:"]'
run "S6 TrackingTask(machine)/StrongStrongTask(machine) spelled with a machine-named variable" '(TrackingTask|StrongStrongTask)\((machine|mach|m|eic|model|run_model|mrad|two|one|m1)[;,)]'
run "S7 execute!( calls and mentions" 'execute!\('
run "S8 the task's machine field and its derivation" '_task_machine|task\.machine\b|_strong_strong_machine|machine_snapshot_cache'
run "S9 _machine_only_lattice (its remedy names StrongStrongTask(machine, :A, :B))" '_machine_only_lattice'
run "S10 per-task admission guard" 'execution_guard|_begin_tracking_task_mutation!|_end_tracking_task_mutation!|concurrently or recursively'
run "S11 loss owners (beam-keyed storage)" 'loss_owner|loss_owners|_coordinate_storage_owner|_RetainedCoordinateOwner'
run "S12 next_turn / start_turn" 'next_turn|start_turn'
run "S13 an existing .beam property read (collision check for lattice.beam)" '\.beam\b'
run "S14 Lattice property/field pins" 'propertynames\([^)]*\)|fieldnames\(Lattice\)'
run "S15 particle-tune and reset owners and clears" 'clear_particle_tunes!|clear_phase_space_reset!|_prepare_particle_tunes!|_prepare_phase_space_reset!'
run "S16 the strong-beam factor scope" '_STRONG_BEAM_FACTORS|_strong_beam_factors'
run "S17 derived lattices" 'with_overrides\('
run "S18 snapshot readers" 'read_machine\(|read_lattice\(|parse_machine\('
run "S19 selection by name machine[:NAME]" '(machine|mach|eic|m|model|back|good|m1)\[[:"][A-Za-z_]'
run "S20 thread spawns near tasks (existing concurrency tests)" 'Threads\.@spawn|@spawn |Threads\.@threads'
run "S21 output receipts the task options name" ':tracking_output|:strong_strong_output|:run_artifact_output'
run "S22 the strong-strong per-call epoch and diagnostics resets" '_LUM_SCHEDULE_EPOCH|pic_phase_times|turn_times'
run "S23 Machine-taking analysis conveniences" '_linearizable\(machine|one_turn_matrix\(machine|analyze\([^)]*machine'
run "S24 machine_description_parity routes" 'routes=|OCTOPUS_PARITY_CASE'
