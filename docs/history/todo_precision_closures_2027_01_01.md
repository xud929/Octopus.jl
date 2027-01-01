# Closure states for the two precision reviews

The [CUDA admission review](audit_todo_cuda_precision_preflight_2027_01_01.md#ledger-archive)
and [Float16 damping review](audit_todo_float16_damping_2027_01_01.md#ledger-archive)
preserved the incoming rows with `State on entry`. Both report a
closure in prose. This supplement records the corresponding exit
states without changing either report.

The coverage check at `tools/harness/test_workflow.py:136–158`
reconciles inherited titles against the original ledger. It only
counts tables headed `Item | State` under `Ledger archive`.
Replaying its Markdown inputs through `catalog.markdown` at
`59c5f2f7` passed. At `0006bb70` it missed 68.4 and at `ba3097e7`
it missed both 68.4 and 68.3. Run the same check after adding the
two rows below.

```sh
python3 -B tools/harness/test_workflow.py -v Records.test_declarations_and_item_coverage
```

## Ledger archive

| Item | State | Completion test | Source |
|---|---|---|---|
| Mixed-precision bare CUDA tracking | Closed | Try a Float16 beam through a Float64 noisy cavity and test for a named refusal before device compilation. Compare the matched control, LumpedRad preflight and task rule. | [68.4](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L68) [record](machine_description_items_2026_12_09.md) [2](plan_step9c_2026_12_09_evidence/reports/AP_report.md#L130-L136) |
| Float16 damping-only validation | Closed | Reproduce the LumpedRadSpec sigma = (−1, −1, −1) refusal and compare isolated and compiled validation on this host. | [68.3](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L68) [record](machine_description_items_2026_12_09.md) |
