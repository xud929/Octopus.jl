# Stage 7 correction batch (7D) notes -- octopus-api-late, 2026-12-04
Brief: result/api_migration_2026_12_01/stage7_corrections_brief.md. Dispositions: the review report's last heading.
Order: U7-1 (copies) -> U7-2/3/4 (text) -> U4-2/U4-3 (compare.py + declarations, python reruns) -> U4-1 (wrapper, 3-4 julia runs)
-> U1-1/U1-2 (tests red on unfixed src, src edits, green) -> close (sweeps, metrics7, docs index, diff --check, record, README, manifest, todo, experiences).
Julia: one process at a time through lib.sh run_logged (ps -C julia,mpiexec,mpiexec.hydra, Z filtered); every launch in stage7/runs.txt.
Logs: result/api_migration_2026_12_01/stage7/d/.
