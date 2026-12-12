#!/bin/bash
# red_first.sh <src tree> <log> (unit F7): this tree's test/run_extracted_testsets.jl and test/suite/ (the two testsets
# unit F7 added or re-pointed) run against the src/ of <src tree> (the base: an archive copy of 687f14d4, `git archive
# 687f14d4 src Project.toml Manifest.toml ext` with this tree's test/ and docs/ copied in, the runner reading the
# suite files from the project it loads; or "." for this tree). Run from the worktree's root.
E=docs/history/simplification_batch_s3_2026_12_12_evidence/F7
T1="The declared guards reach the B's the second review pass read just outside the edges unit F2 had narrowed them to, in each precision the B is declared in (review lead RV2-9; the rounding simplification batch's third session, unit F7)"
T2="The drift-kick body's declared class is reached by its kick's content beyond the dipole and a normal gradient, on a surviving magnet, and the route is unchanged (plan step 9b fix unit FXR, R2-1 and R2-5; re-pointed by the rounding simplification batch)"
"$E/probes/run_f7.sh" "$2" --project="$1" --threads=4 test/run_extracted_testsets.jl "$T1" "$T2"
sed -i "1i # red_first.sh: the src/ under test is $1 (the second --project wins)" "$2"
