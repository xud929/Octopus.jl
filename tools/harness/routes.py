"""Select from the live task table and the public topic links."""
import re

from catalog import read, require, tracked, LEDGER


def table(text):
    for line in text.splitlines():
        if line.startswith("| ") and line.endswith(" |"):
            yield line[2:-2].split(" | ")


def tasks():
    section = read("AGENTS.md").split("## Task Routing\n")[1].split("\n## ")[0]
    rows = list(table(section))[1:]
    require(rows and all(len(row) == 4 for row in rows), "bad task table")
    return {name: (first, guide, finish) for name, first, guide, finish in rows}


def topics():
    routes = {}
    labels = tasks()
    for link, when, reason in list(table(read("docs/experiences.md")))[1:]:
        path = re.search(r"\((experiences/([^/]+).md)\)", link)
        require(path, "missing topic link")
        selected = set()
        for phrase in when.split(", "):
            if phrase == "all":
                selected.update(labels)
            elif phrase != "component":
                hits = [task for task in labels if phrase.lower() in task.lower()]
                require(hits, "stale task phrase " + phrase)
                selected.update(hits)
        require(path[2] not in routes, "duplicate topic")
        routes[path[2]] = ("docs/" + path[1], selected, reason)
    require(
        {v[0] for v in routes.values()}
        == {f for f in tracked() if f.startswith("docs/experiences/") and f.endswith(".md")},
        "unrouted topic or broken topic link",
    )
    return routes


def ledger(text, *, named=False):
    for row in list(table(text))[1:]:
        require(len(row) == 4, "expected four ledger cells")
        title, state, action, source = row
        match = re.search(r"\[(\d+(?:\.\d+)?)\]\([^)]*/" + LEDGER + r"/docs/todo.md#L(\d+)\)", source)
        if match:
            require(match[1].split(".")[0] == match[2] and action.strip(), "bad ledger source")
            yield match[1], title, state, action
        elif named:
            ids = re.findall(r"<!-- task: (OCT-[a-zA-Z0-9-]+) -->", source)
            require(len(ids) == 1 and action.strip(), "missing or duplicate task ID for " + title)
            yield ids[0], title, state, action


def check_keys(text):
    protected = {r.split("\t")[1] for r in read("tools/harness/protected.tsv").splitlines()}
    require(protected, "empty protected set")
    titles = [r[0] for r in list(table(text))[1:] if not r[1].lower().startswith("**closed")]
    require(
        len(titles) == len(set(titles)) and protected <= set(titles),
        "missing or duplicate rounding title",
    )


def handoff(root=None):
    text = read("docs/HANDOFF.md") if root is None else (root / "docs/HANDOFF.md").read_text()
    status = re.search(
        r"^\*\*Status: (awaiting approval|approved|consumed)[,.]", text, re.M
    )
    require(status, "unknown handoff status")
    return status[1]


def prepare(phrases, components, item):
    route, topic = tasks(), topics()
    selections = []
    for phrase in phrases:
        labels = [k for k in route if phrase and phrase.lower() in k.lower()]
        require(len(labels) == 1, f"unknown or ambiguous task {phrase}. See tasks")
        (label,) = labels
        first, guide, finish = route[label]
        selections.append(dict(task=label, first=first, guide=guide, finish=finish))
    require(set(components) <= set(topic), "unknown component. See tasks")
    chosen = {s["task"] for s in selections}
    reading = {
        path: reason
        for key, (path, labels, reason) in topic.items()
        if key in components or chosen & labels
    }
    blocked = []
    status = handoff()
    if status == "awaiting approval":
        blocked.append("Verify the transfer and obtain owner approval before editing.")
    constraint = None
    if item:
        matches = [
            (path, title, state, action)
            for path in ("todo", "decisions", "deferred")
            for key, title, state, action in ledger(read("docs/" + path + ".md"), named=True)
            if key == item
        ]
        require(len(matches) == 1, "no unique ledger item")
        path, title, state, action = matches[0]
        constraint = dict(title=title, state=state, action=action)
        if path != "todo":
            blocked.append(state + " — " + action)
    return dict(
        handoff=status,
        routes=selections,
        topics=reading,
        item=constraint,
        blocked=blocked,
        common=["AGENTS.md", "docs/experiences.md", "docs/decisions.md"],
        permissions="Check the request and the recorded approval. No automatic edits, installs or push.",
        verification=read("AGENTS.md").split("## Verification Matrix\n")[1].split("\n## ")[0].strip(),
    )
