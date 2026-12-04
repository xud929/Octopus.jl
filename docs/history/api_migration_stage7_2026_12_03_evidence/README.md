# API migration stage 7: evidence directory

The evidence behind [`api_migration_stage7_2026_12_03.md`](../api_migration_stage7_2026_12_03.md), grouped
by its sections. Small files only (tables, comparator outputs, scripts, receipts); the arms' record
directories, the lane logs and every log over about 1 MB live in the git-ignored store
`result/evidence_store/api_migration_stage7_2026_12_03/`, which `archive_manifest.json` here verifies
(the command below). `.log` members of this directory are committed with `git add -f` (`.gitignore`
ignores `*.log`).

| Group | Contents |
|---|---|
| `runs/` | `runs.txt`, every Julia launch of the stage (start, exit, wall, log name, the live check's verdict; refused launches included) |
| `comparisons/` | `declarations.json`, the predictions both comparators read (ruling 50); the comparator outputs of the instrument tests on existing records (`cmp_tests/`), of the regenerated OLD CPU arm against the stage-0 archive (`compare_old_cpu4_vs_stage0_archive.json`, 7A-0's both-tree run) and of the 7B matrix (`compare_<row>.json`) |
| `instruments/` | the red and green logs of the 7A-0 instrument edits (the R1-4 refusal, the wrapper's tripwire) |
| `removals/` | the three caller censuses before and after the removals (the static census logs, the run-time census counts, the examples' and the parity driver's warning scans), the red and green logs of the refusal testset |
| `sigma/` | `sigma_roundtrip.jl` (the static table, the run-time merge by block, the moved-tree check), `sigma_census_prelude.jl` (the run-time part: the `Beam` and `LumpedRadSpec` hooks), `sigma_move.py` (the mover: one decision per census statement), `both_site_patch.py` (the BOTH site's two arms), `summarize_table.py`; the table `sigma_roundtrip_table.tsv` (and the static-only `sigma_roundtrip_static.tsv`), the censuses' count summaries, the run-time records, the dry run and the applied moves, the moved-tree check, `sigma_summary.txt`, `kept_sites.tsv` |
| `rewalk/` | the stages 1-6 retired-spelling census on the final tree |
| `environment/` | the archive's instrument copies and frozen-driver hashes, the MPI environments' one-line path diff, `pathof(Octopus)` printed from inside every arm |

Verify the store from the repository root:

```bash
python3 -c 'import json,hashlib,os; D="docs/history/api_migration_stage7_2026_12_03_evidence"; S="result/evidence_store/api_migration_stage7_2026_12_03"; m=json.load(open(D+"/archive_manifest.json")); r=[hashlib.sha256(open(os.path.join(S,n),"rb").read()).hexdigest()==e for n,e in m.items()]; print("ok",sum(r),"bad",len(r)-sum(r))'
```
