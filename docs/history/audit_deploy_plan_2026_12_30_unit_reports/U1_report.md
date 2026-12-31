# U1 — Interrupted checks, launches and reused state

e726418ef4d24bda8d02ea97a0e45fba

Unix start 1798674727, end 1798674893. HEAD `7ad26e31707fff4198cbc51fcab06505c208715f` verified twice. Clean clone at exit.

Read `tools/harness/campaign_chat.py` lines 1–312, `AGENTS.md`, `docs/HANDOFF.md`, `docs/comprehensive_audit.md` and `docs/guides/campaign.md` in full. Consulted `tools/harness/test_campaign.py` chat fixtures and tests, the disposable setup helper and the October 18 audit summary and queue. Executed Python 3.13.14 probes in temporary fixtures only.

### LEAD U1-1 [Moderate, confidence high] tools/harness/campaign_chat.py:159
Claim: An interrupted clone can strand an unsent assignment.
Mechanism: `send` populates the fixed job path before committing `sent`. Repeating `send` attempts another clone into the occupied directory.
Repro: Run probe 1 below. Observed `None` and Git exit 128 before any client launch.

### LEAD U1-2 [Moderate, confidence high] tools/harness/campaign_chat.py:232
Claim: An interrupted retry can display the failed verifier as the current checking process.
Mechanism: Reclaiming `working` retains the previous verifier until `record` runs. No new event distinguishes a pre-registration interruption.
Repro: Run probe 2. Observed `checking True True` for status, unchanged process identity and unchanged events.

### LEAD U1-3 [Moderate, confidence high] tools/harness/campaign_chat.py:248
Claim: An interruption between checks loses durable evidence of the first check’s successful exit.
Mechanism: `record` persists the identity alone. Exit, log, digest and candidate head remain in memory until combined completion. `KeyboardInterrupt` bypasses `except Exception`.
Repro: Run probe 3. Observed `[0] None` and one `chat checking` event containing process identity alone. Repeating `finish` separately returned `check already claimed`.

## Reproduction

```sh
PYTHONPATH=tools/harness python3 -B - <<'PY'
from test_campaign import *
for i in (1,2,3):
    f=ChatFixture()
    f.setUp()
    try:
        t=f.begin()
        a=SimpleNamespace(action="finish",batch=f.batch,coordinator="one",unit="A")
        if i==1:
            a.attempt=f.call("take","one",t)["attempt"]
            a.action="send"
        else:
            k=f.reviews("one",t)
            f.commit_round("one")
            t=f.call("finish","one",k)["ticket"]
            a.coordinator="two"
            a.attempt=f.reviews("two",t)
            if i==2: (f.root/"invalidate").touch()
            h=f.commit_round("two",final=True)
            if i==2: f.call("finish","two",a.attempt,error="combined check failed")
        with store.database(f.state) as (d,r), store.lock(str(r)) as lock:
            def run(): return chat.act(d,r,f.state,a,lock)
            def snapshot(): return store.status(d,f.batch)
            old=snapshot()
            v=old["attempts"][-1]["verifier"]
            def stop(*x,**y):
                if i==1: runner.clone(*x,**y)
                if i==3 and not vlist:
                    vlist.append(runner.invoke(*x,**y))
                    return vlist[0]
                raise KeyboardInterrupt
            vlist=[]
            with patch.object(chat,"clone" if i==1 else "invoke",stop):
                try:run()
                except KeyboardInterrupt:pass
            new=snapshot()
            b=new["attempts"][-1]
            if i==1:
                print(chat.status(d,f.batch)["rounds"][0]["jobs"][0]["sent"])
                try:run()
                except subprocess.CalledProcessError as e: print(e.returncode)
            if i==2: print(b["status"],v==b["verifier"],old["events"]==new["events"])
            if i==3: print(vlist,b["receipt"],new["events"][len(old["events"]):])
    finally:f.doCleanups()
PY
```

## Controls and limits

Six `test_campaign.Loop` tests passed in 27.253 seconds — `test_lost_verdict`, `test_interrupted_check`, `test_claim_and_monitor`, `test_retained_logs`, `test_reused_closeout`, `test_identity_roles`. These exercised duplicate refusal, monitor loss, retained evidence and identity separation. No duplicate execution observed. Live launches, external services, Julia, gates and other modules excluded by scope.
