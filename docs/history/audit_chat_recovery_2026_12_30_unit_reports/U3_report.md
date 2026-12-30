# U3 review of staged publication

e094dddc25204fb8baff4ddcabdf080c

Attempt `51c23ed24426429ba87941d8166cabe4` at
`61138cc06b72723b8c5d6ca30ae3e3aa6c9bb553`. The first shell timestamp
was `1798658666.526715784`. The last was `1798658737.769200153`.
The client sent the lead before an interruption. The coordinator
requested only coverage and timing from that same client to complete
this report. The end time includes that exchange. There was no
separate timestamp for the end of the probe.

The reviewer read AGENTS.md, the audit protocol,
`tools/harness/campaign_publish.py:1–258` and
`tools/harness/campaign_store.py:1–257` in full. Selected callers and
fixtures came from `test_campaign.py`, `campaign_trial.py`,
`test_workflow.py`, `campaign.py`, `campaign_run.py` and `checks.py`
under `tools/harness/`. The reviewer consulted handoff, ledger, guide
and prior audit excerpts.

### LEAD U3-1 [Major, confidence high] tools/harness/campaign_publish.py:193

Claim: A receipt alias can select a log that existed before binding.

Mechanism: Binding checks for a log beside the resolved receipt.
Confirmation checks the resolved receipt name but reads the sibling
log from the argument as supplied.

Repro: In a temporary fixture based on
`Queue.test_published_once_after_commit`, make a second receipt name
point to the first and put the synthetic LOG beside the second.
Use that alias for binding and confirmation and name the second log in
the checksum line. The reviewer measured `False True` for existence
of the canonical log and successful publication. The coordinator
independently used the canonical path at bind and the alias at
confirmation. Run `python3 -B tools/harness/test_campaign.py -v Recovery.test_receipt_alias`
with this round's test and the old publisher. It fails with
`ValueError not raised`.

One read-only temporary Python probe ran. The reviewer ran no named
unittest directly, no full integration, Julia gate or external service.
The coordinator owns the regression, fix and combined verification.
