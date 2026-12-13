import json, sys
# usage: extract_report.py <transcript.jsonl> <heading prefix> <out>
# Finds the last assistant text OR tool_use input string containing the heading (a SubagentHandback carries the report
# in its tool input).
path, prefix, out = sys.argv[1], sys.argv[2], sys.argv[3]
best = None
def strings(x):
    if isinstance(x, str):
        yield x
    elif isinstance(x, dict):
        for v in x.values():
            yield from strings(v)
    elif isinstance(x, list):
        for v in x:
            yield from strings(v)
for line in open(path):
    try:
        d = json.loads(line)
    except Exception:
        continue
    msg = d.get("message") or {}
    if msg.get("role") != "assistant":
        continue
    for t in strings(msg.get("content")):
        i = t.find(prefix)
        if i >= 0:
            best = t[i:]
if best is None:
    sys.exit("no message with that heading")
open(out, "w").write(best.rstrip() + "\n")
print(len(best.splitlines()), "lines")
