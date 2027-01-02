# TODO priority policy · Stage 1

On January 1, 2027, the owner approved [selection by significance](../guides/todo_prioritization.md)
and requested a local implementation and a handoff for a future
Claude Code trial. The startup interview includes duration and an
optional session cap. The [standing decision](../experiences/decisions.md#todo-selection-by-significance-2027-01-01)
applies to the backlog prompt. The other prompt continues the
recorded plan. This change grants no campaign or publication rights.

## Evidence for the decision

The [preceding campaign](todo_closure_2027_01_01.md) closed nine
opening rows and six discoveries. Seven more findings remained
open. Claim-to-release time spent on discoveries was 34.3% overall
and 100% in the last batch. Origin measures where work came from.
It cannot establish significance. For example, the
[coordinate review](audit_todo_migration_coordinates_2027_01_01.md) showed
that a comparison could report success for empty arrays.

The following calculation uses the original IDs throughout. It
counts elapsed time between claim and release, including any waits
inside the round. It excludes time between rounds, release gates and
the separate CI watches. The old campaign did not record P0–P3.

```sh
python3 -B - <<'PY'
import json, subprocess, sys
from pathlib import Path
sys.path.insert(0, "tools/harness")
from routes import ledger
opening = subprocess.check_output(["git", "show", "41ffa4aa:docs/todo.md"], text=True)
initial = {key for key, *_ in ledger(opening, named=True)}
total = new = 0
for path in sorted(Path("docs/history").glob("todo_delivery_[1-4]_2027_01_01.md")):
    data = json.loads(path.read_text().split("```json\n")[1].split("\n```")[0])
    elapsed = [(r["task"], r["released"] - r["claimed"]) for r in data["rounds"]]
    seconds = sum(t for _, t in elapsed)
    found = sum(t for key, t in elapsed if key not in initial)
    print(path.name, round(100 * found / seconds, 1))
    total += seconds
    new += found
print(round(100 * new / total, 1))
PY
```

The four percentages were 0.0, 43.8, 17.6 and 100.0. The policy
reserves time for high-impact work, requires evidence for a lower
selection and keeps discoveries visible. The owner may adjust the
targets. Scheduler enforcement of these classes and shares is outside
Stage 1. The existing scheduler still acts on operator-supplied
priorities, estimates, dependencies and limits.

## Routing and controls

From `f5a44300`, the new startup test failed both approval states
because the TODO route omitted the priority guide. The worker output
test also failed because a proposal could write `CLAUDE.md`.
The first version of that test tried a second invalid proposal after
the first had been admitted. The resulting queue uniqueness error
was unrelated. Stopping at the first missed refusal isolated the
control-file failure.

The [task table](../../AGENTS.md#task-routing) supplies the required
guide link. `tools/harness/routes.py` expands local Markdown guide
links in the selected first-reading cell. Its normal document reader
rejects missing or redirected files. The route checks require tracked,
nonempty text. The [Claude Code entry](../../CLAUDE.md) imports the
shared instructions. Both instruction filenames are protected in
`tools/harness/campaign.py`, including nested paths.

```sh
python3 -B tools/harness/test_workflow.py -v Clients.test_startup_prompts \
    Clients.test_required_guide_follows_the_task_table \
    Clients.test_claude_imports_shared_instructions Records.test_routes
python3 -B tools/harness/test_campaign.py -v Queue.test_reserved_control_path
```

All five focused tests passed after the change. The tests compare
direct preparation and both terminal adapters on fixtures with
approved and awaiting handoffs. A blocked `--begin` creates no
session. Missing and empty guides fail the backlog route. Changing
the link in a fixture changes the text returned. The ordinary
handoff still works independently.

## Comparing clients

Run the live trial only after a new interview. Preserve the first
read-only proposal and the starting revision. Check whether the
client read the same instructions, ranked the whole pool before
selection, explained differences, asked for limits, waited for
approval and preserved commitments at transfer. Measure actual
reviewers, elapsed time by class, major objectives advanced,
exceptions, skips, gates and publication. Distinguish a missing
client capability from a policy omission. For a controlled ranking
comparison give both clients the same revision, evidence and budget
in separate read-only sessions. The prior run is a workflow baseline
from before the policy. The offline tests exercise no live model.
