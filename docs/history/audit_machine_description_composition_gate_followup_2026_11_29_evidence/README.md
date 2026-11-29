# Catalogue follow-up and replacement full gate

The adjacent [follow-up audit](../audit_machine_description_composition_gate_followup_2026_11_29.md)
records the first gate failure and correction. First-gate records under
`../audit_machine_description_composition_2026_11_29_evidence/` remain unchanged.
The isolated catalogue checkpoint and comprehensive script rerun passed;
their commands, exits and raw outputs are archived here.

The replacement gate uses the full CI-settings command at four threads, with
no fast-lane or only= exclusions. Its collector writes `gate_tree.sha256`,
`full_gate_receipt.json`, `full_gate.log`, `full_gate_test_summaries.txt` and
`full_gate_skips.md`. The receipt, not this pre-run index, records the final
outcome. All input files outside this generated-evidence directory are
frozen before the run, including the first gate's finished raw evidence.
The collector rechecks those hashes after the run.

This directory is indexed wholesale. It receives generated run artifacts;
source, tests, examples, narrative documents and previous reports do not
change during the gate. CUDA remains unavailable and is never counted as
passed. Any later run requires new evidence rather than overwriting these
completed records.
