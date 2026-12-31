# A passing verifier with an empty receipt

The live release of [the planning round](audit_deploy_plan_2026_12_30.md)
stopped before issuing a successor. On `53a7a5ab` the nine Schedule
tests exited zero in 35.940 seconds. The queue recorded exit 0 and
the SHA-256 of the empty file,
`e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`.
The original claim remained active with one failed check. The earlier
development commands had merged the output streams.

The coordinator followed `campaign_run.py:100–114` and
`campaign_chat.py:322–338`. The harness requires a verdict line on
standard output and a successful exit. Python's default unittest
runner wrote the actual summary to standard error. The command
used by CI at `.github/workflows/ci.yml:34` checks the exit and
does not parse either stream. The sibling workflow test script is
not a scheduled predicate. No Julia or scientific code is involved.

The new `Schedule.test_verdict_stream` ran the real script with
separate streams. Before correction it failed with an empty stdout
instead of the one-test summary. The command now selects a unittest
runner that sends the test transcript to stdout. The regression
passed in 1.606 seconds on Python 3.13.14. Its inner command ran one
test, and a nonexistent test name returned nonzero without an OK
line. Neither the approved verifier nor the evidence reader accepts
a new success criterion. Repeat with

```sh
python3 -B tools/harness/test_campaign.py -v Schedule.test_verdict_stream
```

The correction uses the single permitted retry on the original
attempt. Check the release outcome in the campaign record. The
combined full CUDA gate is still due.
