# U2. Run artifact integrity

The independent reader compared the 442 added lines of
`src/tasks/RunArtifact.jl` and the 487 added lines of
`test/suite/artifact_observers.jl` against `429c24e6`. The inspected blobs
were `9744092c` and `e70724fc`. Adjacent prepare, replay, cursor, save,
finalize and reader paths were checked against D11, D14, T7 and the legacy
recovery rule. The reader made no Julia runs or edits. Line numbers
refer to that integration. The coordinator ran the probes below.

## LEAD U2-1 [Major, confidence high] src/tasks/RunArtifact.jl:5050

Claim: An interrupted ledger append could be read as a complete slot.
Mechanism: The marker and header preceded the row, but the reader
checked just `start_turn` and `turns`. Continuation checked column names
alone, so missing values could be padded.
Repro: Run `red.jl`, function `torn`. Both the provenance read and
append succeeded. The subsequent whole ledger read failed converting
a null string, so the predicted printed seed vector was unverified.

## LEAD U2-2 [Major, confidence high] src/tasks/RunArtifact.jl:2605

Claim: A foreign ledger object could stop a prepare after it changed the file.
Mechanism: A group or fixed-length dataset named `rng_seed` passed the
presence test. Earlier columns and the new header were written before
the extent change failed.
Repro: The ledger block of `red3.jl` produced two start rows and a new
header for both invalid replacements.

## LEAD U2-3 [Minor, confidence high] src/tasks/RunArtifact.jl:5065

Claim: A reserved state group could hold foreign checkpoint attributes.
Mechanism: The reader checked child links only and returned `state=nothing`.
Repro: The state arm of `red4.jl` accepted attribute `foreign=7`.

## LEAD U2-4 [Moderate, confidence medium] src/tasks/RunArtifact.jl:2819

Claim: A producer could omit stochastic metadata or source ids from a
self-consistent header.
Mechanism: The common decoder checked six shared keys and treated
`source_ids` as optional. A digest preserves the omission. This was an
internal writer fixture. No ordinary task was seen to omit these keys.
Repro: Run `red4.jl` with the incomplete white source and the corresponding
`source_ids` tear in `artifact_observers.jl`.

## Other comparisons and limits

The reader traced version checks, canonical slot names, the ledger digest,
missing headers, both cursors and both series shapes and types. The recorder
advances only after both input sets are copied and commits the cursor only
after both writes. Save and finalize share the flush path. Direct moments
and execution reads bypass legacy modulation decoding. The recovery commit
has the original reader. Native HDF5 probes of large string attributes
did not establish a failure in the installed libraries. Large-scale Julia
attribute limits and throughput were outside this reading unit.
