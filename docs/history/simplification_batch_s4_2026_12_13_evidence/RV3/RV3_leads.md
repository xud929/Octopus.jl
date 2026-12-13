# Reviewer RV3: leads on the rounding simplification batch's fourth session, its third review pass (2026-12-13, read-only)

The session's independent review (`docs/design/rounding_simplification.md`; scope approved by the owner on 2026-12-13,
`docs/HANDOFF.md` sections 3, 4 and 8: "one reviewer over W and D", S where time allows, then the integrated tree).
Format of `docs/comprehensive_audit.md` and of the second pass's
`../simplification_batch_s3_2026_12_12_evidence/RV2/RV2_leads.md`: each lead with its id, severity, the brief's line
and the code anchor, the claim, the reproduction and its output, the suggested direction (never a patch). Probes in
`probes/`, outputs in `out/` (first lines of each: the command, the pinning, the tree, the GPU's co-tenants). Every Julia
run through `result/simplification_batch_s4_2026_12_13/bin/jl-RV3` (a depot of its own) by `probes/run_logged.sh`,
`numactl --cpunodebind=1 --membind=1`, a scratch environment holding ForwardDiff stacked on the load path; the threads
each output's first line names. Baselines on the session's base `04d71c19` before any unit landed; each unit read on
`main` as it landed (this branch rebased). No file outside this directory changed; every `@eval` ran in its probe's
process only.

(The summary table and the leads follow as each unit's part is done.)
