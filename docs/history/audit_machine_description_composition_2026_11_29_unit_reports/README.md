# Independent machine-description reading units

Archived verbatim from session scratch after the units' final bounded
rereads. The original reports contain leads and their original reading-tree
line numbers; they are not a claim of Julia execution. Root ran the probes,
confirmed/dispositioned leads and applied fixes. See the adjacent main audit
record and its raw evidence for execution outcomes. No agent edited
repository source or ran a Julia process.

`run_probes.jl` and `run_followups.jl` catch errors to continue collecting
leads. Exit0 from those harnesses is not a pass: read their red receipts.
Most probes can run from the project root with `julia --project=. <path>`;
U1's old-task probes deliberately meet the new rebuild-task refusal after
the fix, so use the current suite for positive regression validation.
Historical `/tmp` locations in reports remain as execution provenance.
The U2 Char print diagnostic was later wrapped to reach its unchanged
refusal assertion; the original red log is retained separately.
