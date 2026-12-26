# Perlmutter evidence, reviewed 2026-12-26

The [A100 comparison](../perlmutter_a100_2026_12_26.md) and the
[MPI heartbeat test](../perlmutter_heartbeat_2026_12_26.md) were separate
jobs. [Slurm accounting](jobs.tsv) uses Pacific time. Both ran on
December 25 PST, which was December 26 UTC. Rows ending in `.0` describe
the actual compute steps. A blank field means Slurm did not report a
value on that row.

| File | Contents |
|---|---|
| [repeat.txt](repeat.txt) | Five task times per solver precision and measurement point, with Float64 beams. |
| [probe.txt](probe.txt) | Single-type timings and relative RMS and maximum kick differences. Trailing spaces removed. |
| [heartbeat.txt](heartbeat.txt) | All six measured arms and the timing, stderr and verdict lines from rank zero. Watcher PIDs removed. |
| [ranks.tsv](ranks.tsv) | All 48 measured rank records, with wall seconds and final coordinate digests. The warmup is excluded. |
| [archive.sha256](archive.sha256) and [members.sha256](members.sha256) | SHA-256 of the returned archive and its original manifest of 314 files. |

## Local verification

On the development machine the archive and a private extracted copy are
in the ignored `result/evidence_store/perlmutter_2026_12_26/` directory.
The originals include machine names, account and path information, batch
scripts, compiler output, rank files, the unedited summary, seven HDF5
files and both source exports. Only the portable measurements and file
digests accompany the public records.

From the repository root with Git, Python 3.9 or later, h5py and both
revisions in local Git history, run

```bash
e=docs/history/perlmutter_2026_12_26_evidence
store=result/evidence_store/perlmutter_2026_12_26
python3 "$e/verify.py" "$store/Octopus-Perlmutter-63927013-63927014.tar.gz"
```

The [verifier](verify.py) reads the archive without running code from it.
It checks the outer digest, all 314 members, the 62-entry review manifest,
three GPU checksums and 24 heartbeat checksums. These lists overlap.
It checks 137 checkout files against `c81104ee` and 112 solver export
files against `9a5441b6`, including all source and extension files and
both Julia environments' project and manifest files. The MPI-specific
preferences and separate MPI environment are covered by the archive
manifest. It recomputes timing medians, the heartbeat decision and
luminosity equality, then compares the five extracts with the checked-in
copies. Use `--export <new-directory>` to regenerate the extracts elsewhere.

The raw job logs contain an unrelated npm prefix diagnostic from shell
startup. The initial MPI setup diagnostic was corrected before job release.
Neither produced a rank stderr line in the measured run. Both Slurm jobs
completed with exit code `0:0`. The hardware-specific results were reviewed
offline on the development machine. The jobs were not resubmitted.
