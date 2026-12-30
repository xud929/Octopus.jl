"""Reproduce the first migration from the two published Git baselines."""
import collections
import json
import re

from catalog import BASE, LEDGER, digest, git, headings, inspect, markdown, require, tracked
from routes import check_keys, ledger, topics


def check_lessons(docs, original):
    matches = list(re.finditer(r"^## .+", original, re.M))
    expected = {
        f"L{original.count(chr(10), 0, m.start())+1:04}": original[
            m.start() : matches[i + 1].start() if i + 1 < len(matches) else None
        ].rstrip()
        for i, m in enumerate(matches)
    }
    require(docs["docs/experiences.md"].startswith(original[: matches[0].start()]), "lost preamble")
    actual = {}
    for path, _, _ in topics().values():
        parts = re.split(r"^<!-- (L\d+) -->\n", docs[path], flags=re.M)
        for key, text in zip(parts[1::2], parts[2::2]):
            require(key not in actual, "duplicate lesson " + key)
            restored = text.rstrip().replace("](../", "](")
            require(expected.get(key) == restored, "changed lesson or lost evidence " + key)
            actual[key] = path
    require(set(expected) == actual.keys(), "orphaned lesson")
    require(len(set(expected.values())) == len(expected), "duplicate section bodies")
    return actual


def check_ledger(docs):
    old = git("show", LEDGER + ":docs/todo.md").splitlines()
    expected = {}
    for i, row in enumerate(old, 1):
        if row.startswith("| ") and not row.startswith("| item |"):
            notes = row.split(" | ")[2]
            numbers = re.findall(r"(?:^|\s)\((\d+)\)", notes)
            expected[str(i)] = [f"{i}.{n}" for n in numbers] or [str(i)]
    actual = {}
    mapping = []
    check_keys(docs["docs/todo.md"])
    for page in ("todo", "decisions", "deferred"):
        for key, title, state, action in ledger(docs["docs/" + page + ".md"]):
            require(key not in actual, "duplicate source " + key)
            require(
                state == dict(todo="Open", decisions="Pending", deferred="Deferred")[page], "wrong state"
            )
            actual[key] = page
            mapping.append((key, page, title))
    keys = {key for row in expected.values() for key in row}
    require(actual.keys() == keys, "unmatched ledger keys " + str(keys ^ actual.keys()))
    # Frozen migration fingerprint. Equal counts can hide a transposed
    # source key, even when both findings came from the same row.
    require(
        digest(repr(sorted(mapping)))
        == "49b0d60dd0c87e2b356fdb7119dd8e503281e8a2cedd683bf447fcde9ef7f8a9",
        "source, destination or title changed since the reviewed migration",
    )
    return dict(
        inherited=len(expected),
        items=len(keys),
        split_rows=sum(len(r) > 1 for r in expected.values()),
        destinations=dict(collections.Counter(actual.values())),
        moved=sum(p != "todo" for p in actual.values()),
    )


def run():
    initial = markdown(BASE)
    old = initial["docs/experiences.md"]
    docs = markdown()
    actual = check_lessons(docs, old)
    summary, broken = inspect(docs, tracked())
    require(not broken, f"unresolved links {broken[:3]}")
    return dict(
        original=inspect(initial, git("ls-tree", "-r", "--name-only", BASE).splitlines())[0],
        current=summary,
        original_lines=len(old.splitlines()),
        verified_h2=len(actual),
        nested_headings=sum(h[1] == 3 for h in headings(old)),
        topics=len(set(actual.values())),
        ledger=check_ledger(docs),
    )


if __name__ == "__main__":
    print(json.dumps(run(), indent=2))
