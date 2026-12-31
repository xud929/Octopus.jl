# OCT-DEPLOY-PLAN U2 — admission and claim

7e4f9804764a4e109182533a8a2c3c3a

Unix start 1798674734, end 1798674841. Verified HEAD `7ad26e31707fff4198cbc51fcab06505c208715f` twice.

Read `tools/harness/campaign.py`, `campaign_store.py`, `AGENTS.md`, `docs/HANDOFF.md`, `docs/comprehensive_audit.md` and `docs/guides/campaign.md` in full. Consulted selected `test_campaign.py` cases, protected titles, deployment ledger rows, the audit index and October full audit summary and queue. Executed Python 3.13.14 probes with in-memory SQLite. No repository edits.

### LEAD U2-1 [Moderate, confidence high] tools/harness/campaign.py:183
Claim: Standalone claim spends an attempt after intake flags a frozen issue inactive.
Mechanism: `campaign_store.py:221` sets `stale`, but only freeze rechecks it at `campaign.py:145`. Claim checks the plan digest and limits without checking current submission status.
Repro: Run `stale()` below. Measured `1 1` for stale flag and attempts. Worker execution remains unchecked.

### LEAD U2-2 [Major, confidence high] tools/harness/campaign.py:129
Claim: Standalone admission permits worker replacement of extensionless and uppercase Python check scripts.
Mechanism: The verifier overlap check recognizes six case-sensitive suffixes. `programs` only hashes absolute paths.
Repro: Run the first list below. Measured `[0, 1, 1]` for admitted batches.

### LEAD U2-3 [Minor, confidence high] tools/harness/campaign.py:123
Claim: A standalone task can reserve mutually impossible outputs.
Mechanism: Equality misses a file also required as a directory.
Repro: Run the second list below. Measured `[0, 1]`.

```sh
PYTHONPATH=tools/harness python3 -B - <<'PY'
import sqlite3
from pathlib import Path
from unittest.mock import patch
import campaign as c, campaign_store as s
def fixture(outputs, checker):
 d=sqlite3.connect(':memory:', isolation_level=None)
 d.row_factory=sqlite3.Row
 d.executescript(s.SCHEMA)
 d.execute('PRAGMA foreign_keys=ON')
 t=s.submit(d,'github:a/b#1','trace input','count')
 task=dict(id=t['id'],digest=t['digest'],priority=0,needs=[],threads=1,resources=[],timeout=60,inputs=[],outputs=outputs,check=['/usr/bin/python3',checker],expect='pass')
 p=dict(head='base',goal='test',seconds=60,max_attempts=1,no_progress=2,retries=0,threads=1,resources=[],worker=['/bin/true'],tasks=[task])
 with patch.object(s,'checkout'):
  batch=c.approve(d,Path('.'),p)['batch']
 return d,batch,t['id']
def stale():
 d,b,i=fixture(['out'],'verify.py')
 issue=dict(number=1,state='closed',title='trace input',body='### Completion condition\ncount')
 with patch.object(s,'issue_pages',return_value=[issue]): s.import_issues(d,'a/b')
 c.claim(d,b,i)
 print(s.status(d)['inbox'][0]['stale'],len(s.status(d,b)['attempts']))
def admitted(paths,check):
 try: fixture(paths,check)
 except ValueError: return 0
 return 1
stale()
print([admitted([p],p) for p in ('verify.py','verify','verify.PY')])
print([admitted(['out',p],'verify.py') for p in ('out','out/a')])
PY
```

## Controls and boundaries

`import_ledger` and `eligible_task` yielded 70 rows, 19 blocked, 51 proposed, five protected refusals and 46 eligible. Wrong route, callback failure, exact expiry and two failures each left zero attempts. A simulated chat review blocked standalone freeze through `one_batch` (`campaign_store.py:30`) and refused retirement (`campaign.py:278`). Preserve dedicated chat state through transfer. No Julia, external services, worker, publisher, chat callback integration or full suites exercised under the reading-only assignment.
