# U5 claim and dispatch review

cf8c37b8559c4978b89ef1051fb591c3

Native read-only review for attempt `9dd72e88c4344e659fd6549db50ba16d`.
The first and last shell times were `1798659830.554595883` and
`1798659960.802840972` Unix seconds. Both revision checks returned
`eb8e42591efd94654542f828f9df787d15f44825`. The detached clone
finished clean.

The reviewer read AGENTS.md, the audit protocol, and each line of
`tools/harness/campaign_chat.py:1–138,213–243` and
`tools/harness/campaign.py:1–193,334–369`. The reference was
`test_campaign.py:808–916` and `docs/guides/campaign.md:48–130`.
Python 3.13 ran disposable local CLI fixtures. For each reproduction
on the reviewed revision, use `PYTHONPATH=tools/harness python3 -B`
with this prelude and finish with `t.doCleanups()`.

```python
from test_campaign import Chat, store
import json
t = Chat()
t.setUp()
```

### LEAD U5-1 [Moderate, confidence high] tools/harness/campaign_chat.py:123

Claim: A prior reviewer can coordinate the next round and accept
the previous coordinator as a reviewer.

Mechanism: The two tables enforce uniqueness separately. Attach
compares only the current coordinator and take checks no past clients.

Repro: Both assignments succeeded. A complete second round with
both sends before either report finished without a successor and
recorded `[('one',['oneA','oneB']),('oneA',['one','twoB'])]`.

```python
k = t.reviews("one", t.begin())
t.commit_round("one")
ticket = t.call("finish", "one", k)["ticket"]
k = t.call("take", "oneA", ticket)["attempt"]
j = t.call("send", "oneA", k, "A")
t.call("attach", "oneA", k, "A", j["job"], "one")
```

### LEAD U5-2 [Moderate, confidence high] tools/harness/campaign_chat.py:215

Claim: Repeated fields can change an approved duration or assignment.

Mechanism: JSON decoding keeps the last value before validation.
The standalone approval parser at `campaign.py:362` also uses this
decoder. The reviewer exercised the chat path.

Repro: This printed 600. A second fixture with another A before
the original A in the reviews object kept only the original paths.

```python
p = t.folder / "plan.json"
p.write_text('{"seconds":1,' + json.dumps(t.plan)[1:])
b = t.call("start", p)["batch"]
with store.database(t.state) as (db, root):
    print(store.get_batch(db, b)[1]["seconds"])
```

### LEAD U5-3 [Moderate, confidence high] tools/harness/campaign_chat.py:61

Claim: An accepted report file can also be another report's directory.

Mechanism: An equality check misses ancestor paths.

Repro: Two reservations succeeded. The second write raised errno 20.

```python
a = t.plan["tasks"][0]["reviews"]
a["B"] = a["A"] + "/inner.md"
k = t.call("take", "one", t.begin())["attempt"]
jobs = [t.call("send", "one", k, u) for u in ("A", "B")]
p, q = [t.root / j["report"] for j in jobs]
p.parent.mkdir(parents=True, exist_ok=True)
p.write_text(jobs[0]["job"] + "\n")
q.write_text(jobs[1]["job"] + "\n")
```

### LEAD U5-4 [Minor, confidence med] tools/harness/campaign_chat.py:59

Claim: Surrounding whitespace distinguishes two units that the
line validator maps to one name.

Mechanism: Start discards the validated unit. The coordinator and
client paths retain stripped names. The guide left this unspecified.

Repro: The following printed 2 and 1.

```python
a = t.plan["tasks"][0]["reviews"]
a[" A"] = a.pop("B")
keys = t.call("take", "one", t.begin())["reviews"]
print(len(keys), len(set(map(store.line, keys))))
```

## Controls and limits

Competing takes produced one winner and one spent-ticket refusal.
Competing sends produced one winner and one lock refusal. Status showed
one dispatch for A. A duplicate active batch, duplicate task, stale
digest, awaiting handoff, wrong job, current coordinator as reviewer,
and repeated names within one role were refused. A report written
before the second send dirtied the checkout and blocked that send.
No live provider, Julia, GPU, publication or full suite ran. The
reviewer left finish internals to U6. The coordinator owns integration.
