# U1. Comparison coverage and archive compatibility

I read the first candidate of `validation/api_migration_compare.py` in full
(SHA-256 prefix 44081f9b), the changes through 38344b63 around the checks,
`api_record` in `validation/turn_value_preservation.py`, `compare_api` in
`validation/turn_value_distances.py` and the 101 lines of `readers.py` in
the closure evidence. I compared the producer at
`validation/api_migration_preservation.jl` 273–309 and 484–546 with
rulings 48 and 58 in `docs/design/api_reference_and_task_interfaces.md`.
I ran Python probes on saved records, with no Julia or device execution.

From the root run the following, using the archives in `result/evidence_store`.

```bash
U=docs/history/audit_closure_2026_12_27_unit_reports
PYTHONPATH=validation python3 -B "$U/archives.py"
PYTHONPATH=validation python3 -B "$U/probe.py"
PYTHONPATH=validation python3 -B "$U/directory.py"
```

## Review leads on intermediate versions

### LEAD U1-1 [Moderate, confidence high] validation/api_migration_compare.py:487
Claim: The first candidate rejected 36 valid archived weak-strong artifacts.
Mechanism: The luminosity key in these records is `strong_beam_1`. Requiring `ip` treated its three turns as absent.
Repro: `PYTHONPATH=validation python3 -B "$U/archives.py"` counted four `ip: wrong observer turns` per arm on 44081f9b.

### LEAD U1-2 [Moderate, confidence high] validation/api_migration_compare.py:490
Claim: A deleted split moment or a moment omitted across all records escaped the first candidate.
Mechanism: Only columns present were checked and the split path ended before key comparison.
Repro: `PYTHONPATH=validation python3 -B "$U/probe.py"
PYTHONPATH=validation python3 -B "$U/directory.py"` showed acceptance for `split_delete` and `all_delete` in the same-damage and collector columns on 44081f9b.

### LEAD U1-3 [Moderate, confidence high] validation/api_migration_compare.py:442
Claim: Missing, substituted or malformed controls could change a floor.
Mechanism: Examining only the differences skipped repeat and digest validation. A Boolean passed the finite number test. An intermediate guard on repeat presence also allowed a missing repeat and digest pair.
Repro: `PYTHONPATH=validation python3 -B "$U/probe.py"
PYTHONPATH=validation python3 -B "$U/directory.py"` on 44081f9b accepted deleting whole repeat 6, shrinking the beam 1 m100000 floor from 3.1741556133719e-13 to 8.286723053357783e-14. A Boolean yielded an endpoint floor of one. On 9f3876ec, deleting all controls gave zero.

### LEAD U1-4 [Moderate, confidence high] validation/api_migration_compare.py:520
Claim: A later candidate refused valid MPI nonroot records.
Mechanism: Every rank records an artifact receipt, while only rank zero reads the file. Other ranks record execution and outputs as `"nothing"`.
Repro: `PYTHONPATH=validation python3 -B "$U/archives.py"` on cb00ed0c reported 20 refusals per two-rank arm and 40 per three-rank arm, 180 total.

### LEAD U1-5 [Minor, confidence high] validation/api_migration_compare.py:530
Claim: Initial digests do not identify when repeat outputs became mandatory.
Mechanism: The driver immediately before stage 7 wrote initial digests but no repeat outputs. This differs from the earliest stage-0 archive, which omitted both.
Repro: `git show 439e8314^:validation/api_migration_preservation.jl | sed -n '504p'` gives the control fields. `archives.py` also synthesizes this intermediate shape from 60 intact early artifacts.

### LEAD U1-6 [Moderate, confidence high] validation/api_migration_compare.py:307
Claim: Losing both digest fields on one record in both roots left a shorter exact comparison.
Mechanism: The directory scanner identified records from either digest field alone, omitting a record whose two state arrays still identified it.
Repro: `PYTHONPATH=validation python3 -B "$U/directory.py"` on 2eaea81f yielded `exact 2` intact, rejected a missing last repeat using environment metadata, and yielded `exact 1` after both hash fields disappeared on one case.

## Second read and limits

On 38344b63, all nine archive arms passed self-comparison. I checked
each initial and final coordinate file hash before supplying exact
comparisons. Of 720 records, 72 had nonzero endpoint floors. The 180
root artifacts and 180 nonroot sentinels passed, with 320 retained
split suffixes and 120 measured sets of output floors. All 60 additional
legacy shapes passed. These are reader checks on CPU, including MPI
records used as input to the device rule to exercise sentinel handling.

The 11 malformed shapes from `whole_delete` through `repeat_id_delete`
failed with ValueError in each of the new-only, identical damage,
archive-only and collector checks. The intact control passed all four.
The last-repeat experiment has a different precondition. Without the
environment's requested count a six-repeat prefix of seven is itself a
legal record. Its endpoint floor is 2.3283064365386963e-10, half the
original. The collector has the count and refused it. This probe covers
the record helper, without the directory's environment file. No
between-process physics diagnosis was attempted.
