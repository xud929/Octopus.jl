# Publication, evidence and ledger review

Read-only review of the draft at `42031500`. I inspected campaign.py,
campaign_store.py, campaign_run.py, campaign_publish.py, campaign_trial.py,
the routes, CLI and adapters, checks, session, catalog, reconciliation
and workflow tests. I used in-memory probes and inspected existing
evidence. The writer ran the [regressions](../../../tools/harness/test_campaign.py).

### LEAD P-1 [Major, confidence high] tools/harness/campaign_publish.py:41

Claim: A later task could invalidate an earlier completion predicate.

Mechanism: The first draft verified each prefix independently and never
tested the complete assembled tree.

Repro: Queue.test_earlier_condition_invalidated requires the second
output to be absent for the first check. The draft exported both.

### LEAD P-2 [Major, confidence high] tools/harness/campaign.py:100

Claim: An exhausted plan could leave no path for a partial result.

Mechanism: A stopped batch could neither export nor release its verified
task. A synthetic SQLite state showed both refusals.

Repro: Queue.test_partial_budget sets the attempt limit to one.

### LEAD P-3 [Major, confidence high] tools/harness/campaign_publish.py:58

Claim: Archiving an open row verbatim broke relative links and left
qualified open states unchanged.

Mechanism: The destination is one level deeper. Replacing an exact
Open cell missed the two qualified states. The workflow coverage test
assumed a single historical archive.

Repro: Queue.test_archive_state_and_links uses the named graph row.
Compare linked targets under docs and docs/history, and verify the
archive against the original source keys.

### LEAD P-4 [Moderate, confidence high] tools/harness/campaign_trial.py:23

Claim: Python optimization could disable the trial's independent checks.

Mechanism: Every numerical comparison used assert. A probe with
PYTHONOPTIMIZE=1 and two empty objects printed the positive verdict.

Repro: Protocol.test_trial_checks_survive_optimization uses the
interpreter's optimization switch.

### LEAD P-5 [Moderate, confidence high] tools/harness/campaign_publish.py:86

Claim: A receipt from an unrelated process could receive credit.

Mechanism: The original publication path did not supply an expected
identity to the existing gate reader. The trial observed the parent,
leaving uncertainty about the actual verifier.

Repro: Queue.test_gate_must_be_bound and Queue.test_published_once_after_commit
use an unrelated identity and a changed tree.

### LEAD P-6 [Moderate, confidence high] tools/harness/campaign_store.py:184

Claim: A changed GitHub completion condition left the previous version
eligible for approval.

Mechanism: Submission rejected the changed source as a duplicate
without invalidating the old digest. An in-memory fixture reproduced it.

Repro: Queue.test_github_intake imports changed text for the same issue
and attempts to approve the original digest.

I found explicit draft checks for prior patches, hashes, echoed IDs
and repeated publication. I did not run live agents, network requests,
Julia, Git delivery or interruption experiments.
