# U2 receipt review

45b046dd4f3d4b84b6a2163c1f73d6c5

Attempt `93c330c915534e3e961178cdd458e8b2`. Start `1798658224.063010931`, end `1798658320.751421477` from `date +%s.%N`.

I read `tools/harness/checks.py:1–167` and `tools/harness/test_workflow.py:1–477` line by line at `70f7efce`. I executed synthetic fixtures in temporary directories with Python 3.13.14.

### LEAD U2-1 [Moderate, confidence high] tools/harness/checks.py:115

Claim: A receipt with two contradictory PID values in one process stamp is accepted on observation and returns the same gate totals as the valid stamp after exit.

Mechanism: `json.loads` keeps the final value of a duplicate key. Counting stamp lines misses contradictory identities within one line.

Repro: Run the script below. It prints live `unverified`, then valid totals, two `unverified: ValueError` results, then the same valid totals twice. Totals include 2 units, 7 passes and 1 broken.

### LEAD U2-2 [Moderate, confidence high] tools/harness/checks.py:74

Claim: A log reporting parallelism 1 in the header and 42 in the summary passes after exit.

Mechanism: `gate_log` checks only the summary worker count. `gate` at line 121 accepts the matching width anywhere in the log.

Repro: The final iteration below returns 2 units and 7 passes.

```bash
PYTHONPATH=tools/harness python3 -B - <<'PY'
from test_workflow import *
c=Clients()
c.setUp()
try:
    c.call("prepare","Benchmark","--begin","observe")
    p=receipt(c.root)
    good=p.read_text()
    with subprocess.Popen(["sleep","15"]) as child:
        try:
            s=subprocess.check_output(["tools/agent","identity",str(child.pid)],cwd=c.root,text=True)
            bad=s.replace('"pid":','"pid":-1,"pid":')
            p.write_text(bad+good)
            print(c.call("observe",str(child.pid),"--receipt",str(p))["checks"][0]["gate"])
        finally:
            child.terminate()
    for stamp in (s,"",s+s,bad):
        p.write_text(stamp+good)
        print(c.call("resume")["checks"][0]["gate"])
    receipt(c.root,LOG.replace("workers, at most 1","workers, at most 42"))
    p.write_text(s+p.read_text())
    print(c.call("resume")["checks"][0]["gate"])
finally:
    c.doCleanups()
PY
```

Five existing tests passed with `python3 -B tools/harness/test_workflow.py -v Records.test_checkout_and_receipts Clients.test_bound_receipt Clients.test_rejected_observation Clients.test_old_receipt Clients.test_process`. Independent probes rejected a different process claiming the same path and the original process claiming another path. A wrong stamp after exit remained unverified.

Minimum controls should cover absent, unrelated, duplicated and internally contradictory identities, changed bindings, changed checkout or digest, conflicting widths, and one positive control observed alive then exited. No Julia, real gate, GPU, external calls or broader integration checks ran under the assigned scope.
