# U6 verification and closeout review

cf8cc744edc243ecb38e4f37ba746516

Native read-only review for attempt `9dd72e88c4344e659fd6549db50ba16d`.
Shell timestamps `1798659851.963427743` and `1798660005.161939302`
bound the work. The assigned detached clone began and ended at
`eb8e42591efd94654542f828f9df787d15f44825` and ended clean.

The reviewer read AGENTS.md, the audit protocol, and all lines of
`tools/harness/campaign_chat.py:139–212`, `session.py:1–161` and
`campaign_run.py:1–283`. The reviewer compared checked_runs with
finish, consulted `test_campaign.py:808–919`,
`docs/guides/campaign.md:48–168` and the 2026-10-18 audit summary
and open queue. Python 3.13.14 ran disposable Git and SQLite fixtures.
Run each snippet on the approved reviewed revision using
`PYTHONPATH=tools/harness python3 -B` with the prelude below and
`t.doCleanups()` at exit.

```python
from test_campaign import Chat, git, patch, PYTHON, digest
import session, routes
t = Chat()
t.setUp()
```

### LEAD U6-1 [Moderate, confidence high] tools/harness/campaign_chat.py:169

Claim: A closed session for unrelated work can authorize the next ticket.

Mechanism: Finish compares only the coordinator name and presence of
a review. The guide requires a fresh session opened after take.

Repro: This printed `True OCT-COUNT 1` with the earlier session intact.

```python
with patch("session.handoff", return_value="approved"):
    session.begin("one", dict(blocked=False, routes=[], topics=[], item="DIFFERENT"), t.root)
    session.review(dict(no_change="earlier"), "one", t.root)
old = session.snapshot(t.root)
key = t.reviews("one", t.begin())
for doc in ["HANDOFF", "todo"]:
    with (t.root / f"docs/{doc}.md").open("a") as f:
        f.write("\nRound one\n")
git("add", ".", root=t.root)
git("commit", "-q", "-F", str(t.folder / "message"), root=t.root)
r = t.call("finish", "one", key)
print(old == session.snapshot(t.root), r["next"], int(bool(r["ticket"])))
```

### LEAD U6-2 [Moderate, confidence high] tools/harness/session.py:42

Claim: An explicit-root session can begin on an awaiting handoff
and report approval.

Mechanism: Transaction and status read the default checkout's
handoff while using a different checkout's session database.

Repro: The explicit-root API printed `awaiting approval approved 1`.

```python
p = t.root / "docs/HANDOFF.md"
p.write_text(p.read_text().replace("approved,", "awaiting approval,"))
session.begin("one", dict(blocked=False, routes=[], topics=[], item="OCT-EXIT"), t.root)
print(routes.handoff(t.root), session.status(t.root)["handoff"], int(bool(session.snapshot(t.root))))
```

### LEAD U6-3 [Minor, confidence high] tools/harness/campaign_chat.py:150

Claim: A dangling link replacing a registered short report can pass finish.

Mechanism: Git stores the link target as a blob. Comparing its bytes
misses the mode. Only short reports fit the host's link length limit.

Repro: The result included `False`, mode `120000` and `OCT-COUNT`.

```python
key = t.reviews("one", t.begin())
p = t.root / t.plan["tasks"][0]["reviews"]["A"]
data = p.read_text()
p.unlink()
p.symlink_to(data)
t.commit_round("one")
print(p.is_file(), git("ls-files", "-s", "--", str(p), root=t.root), t.call("finish", "one", key)["next"])
```

### LEAD U6-4 [Minor, confidence high] tools/harness/campaign_chat.py:189

Claim: A combined receipt can contain a stale log hash at issue.

Mechanism: A later verifier can change an earlier log after the
reader hashes it. The fixture models cleanup by a trusted program.

Repro: Both checks ran. The result was `None 2 [False, True]`.

```python
t.plan["tasks"][1]["check"] = [PYTHON, "-c",
    f"from pathlib import Path; [p.write_text('changed') for p in Path({str(t.state)!r}).glob('*.txt') if p.stat().st_size]; print('verified')"]
key = t.reviews("one", t.begin())
t.commit_round("one")
r = t.call("finish", "one", key)
key = t.reviews("two", r["ticket"])
t.commit_round("two", final=True)
f = t.call("finish", "two", key)
print(f["next"], len(f["checks"]), [digest((t.state[r["log"]]).read_bytes()) == r["hash"] for r in f["checks"]])
```

## Controls and limits

A missing closeout and a changed report both failed before release.
The reviewer stopped the disposable finish parent after its verifier
recorded a PID and started a three-second sleep. Repeating finish
immediately and after 3.2 seconds returned exit 1 both times with
`check already claimed`, one recorded PID and no result. An altered
prior log still allowed two fresh checks during the next round.
The reviewer ran no live provider, Julia, publication, external
service, host crash, competing checkout writer or full suite.
