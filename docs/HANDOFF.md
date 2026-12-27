# Artifact and MPI gate receipt and delivery

**Status: awaiting approval.**

## 1. State and verification

Use the development checkout on `main`. Leave the detached paper
checkout at `800d7465` untouched. The planning commits were `495f762c`
and `666fa754` above `b912b89f`. The implementation is `fef6f0cb`.
The closing commit records the full gate result in its message.
Check for later changes before proceeding.

```bash
git status -sb
git worktree list
git log -4 --oneline
git log -1 --format=%B
git rev-parse HEAD HEAD^{tree} origin/main
git ls-remote origin refs/heads/main
cat result/artifact_mpi_20261226/full1/full.receipt
sha256sum result/artifact_mpi_20261226/full1/full.log
nvidia-smi --query-compute-apps=pid,process_name --format=csv
```

At startup and at the preflight, GitHub reported `b912b89f`.
The configured SSH key lacked an available signing agent and HTTPS
had no writer credentials. Verify the actual remote tip. If SSH is
unavailable, check the GitHub branch through the authenticated connector.

## 2. Completed work

The [targeted audit](history/audit_artifact_mpi_2026_12_26.md) records
the measurements and dispositions of all six items and two ledger
checks. The integrated run used local MPICH. Neither Perlmutter
job needs repeating. The full gate for this tree is the four-thread
CUDA run above. Check the tree, exit status, accounting and named
exclusions in the receipt, log and commit message.

## 3. Next task

Check delivery before choosing new work. If local commits remain ahead
of `origin/main`, verify that the passing receipt covers the exact tree
and that a fast-forward is still possible. If the push landed, read the
CI result separately. Do not overwrite a newer branch. Follow the
“Start or end a session of a multi-session plan” and “Finish and commit
any change” rows. An ungated change needs the verification matrix for
the resulting batch. The [ledger](todo.md) carries the remaining options.
No new implementation campaign is assigned.

## 4. Recommended setup

Use a checkout with authenticated Git access. Julia 1.12.4, local MPICH
and the RTX 4500 Ada are available for a new gate if required. One suite
at a time. No cluster allocation is needed.

## 5. Reading list

Read `AGENTS.md`, the [session guide](guides/session_handoff.md), the
[record](history/audit_artifact_mpi_2026_12_26.md), the ledger and the
[lessons](experiences.md) before editing.

## 6. Decisions and open questions

The owner authorized a fast-forward push of this batch after its
full gate passes, subject to authenticated access. Confirm any new
scope and its delivery at the next interview. Runtime schema coverage,
memory sizing and a live text mirror remain open separately.

## 7. Risks

The local MPI timing spread cannot establish the long-run cost on
another fabric. Use the recorded lock and per-rank outputs. Do not
recreate local commits through the GitHub API to bypass a missing
signing agent. That changes their IDs.

## 8. Approval

Record the next session's approval here before any new work.
