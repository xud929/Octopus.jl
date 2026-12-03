#!/bin/bash
# Stage 6's Part A inventory (API migration stage 6, plan Part A), reconstructed from the table it printed
# (stage6/inventory_f0c0145.txt, first made by an inline loop): per pattern, the number of lines `grep -rn -F`
# finds in each of src test validation profiling examples docs, then three site lists. Run from the root of
# the tree to inventory (the record ran it on an export of f0c0145):
#   bash inventory_stage6.sh > inventory_f0c0145.txt
echo "# inventory re-grep on $(git rev-parse --short HEAD 2>/dev/null || echo f0c0145) $(date '+%F %T %Z'); columns: src test validation profiling examples docs (grep -rn count of lines)"
while IFS= read -r p; do
  printf '%-30s' "$p"
  for d in src test validation profiling examples docs; do
    printf '%6d' "$(grep -rn -F -- "$p" "$d" 2>/dev/null | wc -l)"
  done
  printf '\n'
done <<'PATTERNS'
ReferenceRamp
ReferenceRamp(
_ramp_
_ramp_rescale!
TurnModulated
TurnModulated(
_RULE_COMPONENT_BASE
realize(
_realize_draws
_slot_rules
update_line(
adapt_structure
TrackingContext(
_acc_kick
ThinAcceleratingCavitySpec
has_accelerating_cavity
_validate_reference_chain
_bind_survey
_bind_apertures
ds_turn
_strong_beam_factors
_STRONG_BEAM_FACTORS
_beam_scalars(
_strong_strong_kbb1
_strong_strong_kbb2
strong_beam_scale
_runtime_entries
knob_epoch
_same_reference
beam_references
voltage *=
harmon *=
construction_reference
_REFERENCE_CONTEXT
source_lattice
_admit_storage!
_lattice_resolve!
PATTERNS
echo "# TurnModulated( construction sites in src:"
grep -rn -F "TurnModulated(" src
echo "# _beam_scalars( call sites:"
grep -rn -F "_beam_scalars(" src
echo "# _strong_beam_factors / _STRONG_BEAM_FACTORS sites:"
grep -rn -e "_strong_beam_factors" -e "_STRONG_BEAM_FACTORS" src
