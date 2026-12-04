# 7B/7C worker notes (scratch; written as work proceeds)

## State at start (2026-12-04T00:15Z)
- HEAD 439e831 = stage 7A; working tree clean; 15 local commits above origin/main 7e0b74a; no whitespace follow-up commit.
- Julia free at start: ps -C julia,mpiexec,mpiexec.hydra shows 14 defunct (Z) julia zombies, nothing live.
- The seven instruments: HEAD == archive copy byte for byte (sha256, all SAME); frozen drivers + Project/Manifest SAME.
  => 7A's OLD arms old_cpu4_explicit (row 1), old_accel (row 15), old_ramp_cpu (row 11) are REUSED: their instrument text
     is the one that runs on NEW, unchanged since they ran (plan section 4 rule 1 satisfied).
- MPI envs: /tmp/octopus_api_mpi_env (NEW, path=/cfs/ad/dxu/Library/Julia/Octopus) and /tmp/octopus_api_mpi_env_old
  (Manifest.toml:627 path=/tmp/claude-320114/api_migration/old_7e0b74a; Project.toml identical). Neither precompiled on the current trees.
- GPU: nvidia-smi from this shell: NVIDIA RTX 4500 Ada Generation, driver 580.119.02, 24570 MiB.
- Host: 128 logical CPUs, node 0 = 0-31,64-95; load 0.88 at start.

## Order
P (precompiles: NEW MPI env, OLD MPI env, pathof from one rank) -> rows 2,3 -> CUDA rule into the record -> rows 4,5 ->
rows 6-10 -> 12,13,14,16 -> 17-21 -> 22 -> 7C (nine fixtures + ramp, old/new/new/old under numactl) -> row 23 -> record.

## Progress log
- 00:20Z chain 1 launched (b/b1_chain.sh): P probes exit 1 (my probe read MPI.Comm_size before MPI.Init; the precompiles
  and pathof lines achieved: NEW -> checkout, OLD -> archive, OctopusMPIExt attached); corrected verification folded into b3.
- 00:25Z instruments_7b_check.sha256 written (12 SAME). Record: 7B section opening + CUDA rule inserted before "## Runs" (edit accepted).
- Scripts ready: b2_cuda_chain.sh (rows 4,5), b3_mpi_chain.sh (rows 6-10 + P verify), b4_ramp_accel_chain.sh (12,13,14,16),
  b5_parity_chain.sh (17-21), b6_probe_chain.sh (22), timing/run_fixture.sh (7C per fixture), timing/judge_timing.py (self-test 7/7),
  b/make_matrix.py, b/make_floors.py.
- 00:46Z chain 1 done: row 2 new_cpu4_explicit 710.6 s exit 0; row 3 new_cpu4_attached 743.4 s exit 0; compare_2 exact_after_declarations
  (4 declarations met 20/8/20/40, physics exact, 40 records); compare_3 exact (40/40); compare_3_vs_1 as compare_2. CLEAN.
- 00:48Z chain 2 (CUDA rows 4,5) launched.
- 01:17Z chain 2 done: old_cuda_explicit 880.4 s, new_cuda_explicit 882.9 s (exit 0, 245 files each; device RTX 4500 Ada).
  compare_5: 16 det bitwise, 24 non-det final coords within 2F_r (ratios 0.25-1.0), configuration exact after decl (20/8/20/40),
  BUT 3 Float32 artifact records refused on ONE moment leaf each (ratios 2.19, 2.75, 2.11 of the 3-whole-window-control floor):
  GaussianPIC_F32_artifact m100010(beam1); PIC_explicit_F32_artifact m000011(beam2); Spectral_explicit_F32_artifact m000101(beam2).
  Same-tree control compare_4_vs_stage0_archive: 10 of 24 records exceed 2x output bound (ratios up to 4.66, inf) -> between-process
  device noise > within-process floor on ONE tree. Reported to the coordinator 01:2xZ (options A/B/C); row 5 stands `different`.
- 01:18Z chain 3 (MPI rows 6-10) launched; waiter armed with 10 min timeout (re-arm on expiry).
- 01:21Z chain 3 (MPI) FAILED: all five arms refused in ~30 s by the R1-4 check racing between ranks (environment_rank<r>.toml
  written by the first rank, seen by a sibling's check). Outputs moved to b/failed_mpi_attempt1/. Reported to the coordinator
  with the one-line fix (barrier() after :743). Awaiting ruling (fix yes/no; rows 1-5 stand or rerun).
- 01:2xZ coordinator ruling on row 5 = amendment 58, option B. 01:24Z chain 7 (between-process experiment, 18 procs, precision=32)
  launched; analysis script comparisons/cuda_between_process.py written (mechanics check on arms+archive: 18 rows, exit 0).
- Next after B7: b_rows12_22.sh (chains 4,5,6), then 7C; MPI rows when ruled.
- 02:18Z chain 7 (between-process experiment) done: 18/18 exit 0 (160-212 s each), 9 OLD -> archive, 9 NEW -> checkout.
  cuda_between_process.py: every refused leaf device_noise (OLD n=17, NEW n=16 ensembles OVERLAP at every turn, gap 0;
  ranges 2.2e-15/3.1e-15, 2.5e-14/3.9e-14, 1.3e-15/1.0e-15 vs arm diffs 2.9e-15, 2.4e-14, 8.7e-16); luminosity ensembles
  overlap, equal medians. No physics finding. Row 5 = floor rule `different (3 refused)` beside diagnosis `device_noise`.
- 02:2xZ instrument fix applied (barrier() after the refusal, :744-751 comment; header sentence). Next: b3a (copy to archive,
  re-hash, R1-4 green pair, MPI chain ~2 h), then b_rows12_22, then 7C.
- 02:22Z R1-4 green under the fix: run1 exit 0 (89.0 s), run2 exit 1 refused by name (environment_rank0.toml), env sha unchanged.
  Fixed instrument sha 3f60ceef... copied to the archive (instruments_7b_check_after_fix.sha256: 7 SAME). MPI chain started 02:22Z.
- 02:35Z race GREEN: old_mpi2_explicit under the fix exit 0, 777.9 s, 470 files (80 per-rank records), rank 1 source = archive.
  Chain continues: new_mpi2_explicit 02:35Z, then new_mpi2_attached, old_mpi3_explicit, new_mpi3_explicit, comparisons (~03:30Z).
- 03:29Z MPI chain done: 5 arms exit 0 (778-807 s; 470/695 files; every rank's source the right tree). compare_8 (NEW explicit vs
  attached, 2 ranks): exact 80/80. compare_7 / 8_vs_6 / 10: physics exact, configuration exact after decl, r30 40/40 (60/60),
  r38 16/16 (24/24), r36 80/80 (120/120), BUT r41 (beam_references output key) matched only in the rank-0 artifact records (20),
  UNMET in rank>=1 artifact records (20 / 40: "outputs key beam_references absent on the new side") -> exit 1. FINDING to report.
- 03:29Z rows 12-22 driver started (b_rest.sh), 7C follows automatically.
- 03:33Z r41 narrowed to *_artifact_rank0.toml (coordinator's ruling; declarations.json sha 0373b737 -> 4ba78d61); compare_7,
  8_vs_6, 10 rerun: exact_after_declarations, r41 20/20 each, exit 0; first attempt kept as compare_<row>_attempt_r41_glob.json.
  (zsh word-splitting mishap in between: three misnamed empty comparisons removed, ledger correction line added.)
- Row 5 diagnosis ACCEPTED by the coordinator as reported. Remaining: rows 12-22 (running), 7C, then record/README/manifest first.
