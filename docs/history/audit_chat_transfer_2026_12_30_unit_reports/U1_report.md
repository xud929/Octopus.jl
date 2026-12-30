# U1 read-only review of staged recovery

a26a5352b86b400c94cded21704461d4

Revision `70f7efce5d66968569945ca81902a37a311c6c5d`, attempt
`93c330c915534e3e961178cdd458e8b2`. Start `1798658215.291328793`,
end `1798658305.002965929`.

Read `AGENTS.md`, `docs/comprehensive_audit.md`, all of
`tools/harness/campaign_publish.py` and `tools/harness/test_campaign.py`,
and `tools/harness/campaign.py:266–282` line by line.

### LEAD U1-1 [Major, confidence high] tools/harness/campaign_publish.py:190

Claim: A failed bound gate strands the identical staged candidate in the reviewed publication workflow.

Mechanism: `publish` rejects every subsequent binding when `batch["gate"]` exists, before examining the old process or receipt. Restaging requires `review` at line 229. `retire` checks for a clean checkout and excludes `staged` at `campaign.py:270–272`. A separate disposable run returned `already staged or published`, `checkout changed`, and, after fixture commit, `incomplete receipt` on failed confirmation. The approved base and staged tree matched at retry.

Repro: Run from the repository root. Observed `1 exited`, `retry gate already bound`, `staged 1 1` (one task attempt, one binding).

```bash
PYTHONDONTWRITEBYTECODE=1 PYTHONPATH=tools/harness python3 -B - <<'PY'
from test_campaign import *
q=Queue()
q.setUp()
try:
    q.approve()
    assert q.run_batch()=="review"
    t=q.publish()["tree"]
    q.publish("stage",tree=t)
    (q.root/"result").mkdir()
    for i,name in enumerate(("full","retry")):
        f=q.root/"result"/(name+".receipt")
        with subprocess.Popen([PYTHON,"-B","-c","input();exit(1)"],stdin=subprocess.PIPE) as p:
            ident=checks.process(p.pid)
            s="process "+json.dumps(ident)+"\n"
            f.write_text(s)
            try:q.publish("bind",receipt=f,pid=p.pid)
            except ValueError as e:print(name,e)
            finally:p.communicate(b"x\n")
        if not i:
            b=git("rev-parse","HEAD^{tree}",root=q.root)
            f.write_text(s+receipt(q.root).read_text().replace(b,t).replace("exit 0","exit 1"))
            assert f.read_text().count(t)==2 and publication.tree(q.root)==t
            print(p.returncode,checks.liveness(ident))
    print(q.info()["status"],len(q.info()["attempts"]),sum(e["event"]=="gate bound" for e in q.info()["events"]))
finally:q.doCleanups()
PY
```

The receipt helper defaults to the committed tree. The reproduction corrects both entries.

**Controls.** Python 3.13.14 and Git 2.48.1 passed five `Queue` tests in 11.450 seconds, covering interrupted staging, altered final evidence, exactly-once publication, missing binding and partial-budget retirement (`test_campaign.py:248–256,360–405,524–533`).

Require explicit attended retry, proven termination and failure, preserved prior evidence, unchanged base/candidate/checks, a fresh live process and receipt, and atomic replacement. Reject live, uncertain, successful, stale or published bindings. Verify one publication and no repeated worker.

No checkout edits. Julia, actual gates, remote CI, concurrent replacements and other recovery paths were outside scope.
