# U4 review of process and receipt evidence

ddf89478f43049f2b952391053aac44d

Attempt `51c23ed24426429ba87941d8166cabe4` at
`61138cc06b72723b8c5d6ca30ae3e3aa6c9bb553` at both boundaries.
The shell timestamps were `1798658690.416587814` and
`1798658825.878798304`.

The reviewer read AGENTS.md, the audit protocol,
`tools/harness/checks.py:1–167` and `tools/harness/session.py:1–162`
in full, and the process controls and synthetic receipt helpers in
`test_workflow.py`. Python 3.13.14 ran with bytecode writing disabled,
temporary Git fixtures, local procfs and injected read failures. Run
the following probes from the prior revision with
`PYTHONPATH=tools/harness python3 -B`.

### LEAD U4-1 [Major, confidence high] tools/harness/checks.py:49

Claim: An unavailable local identity can make a foreign process appear
to have exited.

Mechanism: The numeric PID probe still runs when the host, boot and
namespace comparison could not run. The reviewer also observed
`session.status` change from unknown and unverified to exited with two
gate units.

Repro: This printed `unknown`, then `exited`.

```python
from test_workflow import *
p = dict(checks.process(os.getpid()), namespace="elsewhere", pid=2147483647)
print(checks.liveness(p))
with patch("checks.process", side_effect=PermissionError):
    print(checks.liveness(p))
```

### LEAD U4-2 [Major, confidence high] tools/harness/checks.py:97

Claim: A run can borrow old or reversed CUDA messages.

Mechanism: The reader searches the whole log without checking order.
Both cases returned two units even with the GPU requirement enabled.

Repro: The valid, missing, stale and reversed cases produced
`[True, False, True, True]`.

```python
from test_workflow import *
h, a, b, t = LOG.split("\n", 3)
cases = [LOG, h+"\n"+t, "\n".join((a,b,h,t)), "\n".join((h,b,a,t))]
print([checks.gate_log(x, {"sample.jl"})["cuda"] for x in cases])
```

### LEAD U4-3 [Moderate, confidence high] tools/harness/checks.py:127

Claim: A negated worktree assertion or contradictory lane still passes.

Mechanism: A suffix matches the negation. Counting only valid positive
widths overlooks conflicting declarations.

Repro: Each of the three receipts returned two units.

```python
from test_workflow import *
with tempfile.TemporaryDirectory() as d:
    root = Path(d)
    checkout(root)
    p = receipt(root)
    s = p.read_text()
    for bad in (s.replace("worktree equals", "NOT worktree equals"),
                "full lane, four threads, parallel=0\n"+s,
                "fast lane, four threads, parallel=1\n"+s):
        p.write_text(bad)
        print(checks.gate(p,root)["units"])
```

### LEAD U4-4 [Moderate, confidence high] tools/harness/checks.py:80

Claim: Extra counters can hide a failure. A negative broken count passes.

Mechanism: Only the final seven tokens are parsed. Broken has no lower
bound.

Repro: The broken counts were `[1, 1, -1]`. The single failure tuple
alone raised `worker incomplete`.

```python
from test_workflow import *
s = "2 0 0 7 0 0 1"
cases = [s, "2 0 1 7 0 0 1 "+s, s[:-1]+"-1"]
print([checks.gate_log(LOG.replace(s,x), {"sample.jl"})["broken"] for x in cases])
```

The local live identity, different start and different namespace
returned running, PID reused and unknown respectively. Conflicting
valid trees, multiple exits, a different ending tree and missing
required CUDA markers were refused. The reviewer also observed PID
reused for a malformed saved identity with an extra key or null start.
No normal observation produced those records. The reviewer left
producer ordering, GPU and Julia execution, concurrent SQLite
recovery and external systems to separate checks.
