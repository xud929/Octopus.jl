# U3 — Session recovery

The read-only reviewer inspected the staged CLI, client adapter,
session and check modules and terminal guide in full against the audit
protocol and suite output. Python probes used archived logs and both
command adapters in disposable Git fixtures. Julia, installed clients
and native hooks were outside this review.

The previous log returned 30 workers, 1,102 units, 211,000 passes, one
broken assertion and 94 accounting passes. The interrupted log, a missing
accounting row, a diagnostic banner and an ordinary unstaged edit failed.
EOF preserved pending review across clients. Repeated closeout produced
the same outcome. Locations below refer to the draft.

### LEAD U3-1 [Major, confidence high] tools/harness/checks.py:86

In a disposable checkout with a matching receipt, mark the entry file
assume-unchanged and append a comment. The original reader still
credited the gate and called the source clean. Clearing the flag exposed
the mismatch. Reproduction in `test_checkout_and_receipts`.

### LEAD U3-2 [Major, confidence high] tools/harness/session.py:97

Observe a fresh sleep process with an old passing receipt. Both running
and exited states displayed 94 passing accounting checks for the wrong
process. Reproductions in `test_old_receipt` and `test_bound_receipt`.

### LEAD U3-3 [Moderate, confidence high] tools/harness/session.py:43

Observing before beginning a session rolled back table creation but
left a database. Status, doctor and startup then failed on a missing
sessions table. See `test_rejected_observation`.

### LEAD U3-4 [Moderate, confidence high] tools/agent:70

Rename a task after starting it. Resume indexed the live table by the
previous name and failed before showing the pending review. Status
still showed it. See `test_route_change`.
