#!/usr/bin/env python3
"""API migration stage 7 (ruling 47): move every BITWISE `sigma` site of the round-trip table to the
expression form `emit = <sigma> .^ 2 ./ <beta>`, and annotate every kept site (non-bitwise, unvalued,
negative sentinel) with the one-line comment the ruling asks for. Usage:
    sigma_move.py TABLE.tsv [--apply] [--root REPO]
Without --apply it prints every planned edit (file:<call line> census=<census line>, old keyword text, new keyword
text; the report is the edit list itself) and exits 0; with
--apply it rewrites the files, largest line first per file so earlier line numbers stay valid.
How a site is edited: the table's rows are grouped by census line (one statement: its calls, found from that
line forward to the next census line of the file, and all the rows the table holds for them, one per valued
instantiation); the statement's decision is one (every row bitwise: move each call; any row missing: keep,
annotated with the worst per-plane deviation; any row unvalued: keep as unvalued; a sentinel: keep). Each
call is scanned from its head's `(` to the matching `)` with a balanced scanner (parentheses, brackets,
braces, strings, comments), the depth-1
`sigma = <value>` keyword is located, and its value becomes `(<value>) .^ 2 ./ <beta>` under the name `emit`,
where <beta> is the call's own depth-1 `beta` value text, `<optics>.twiss.beta` for a call giving `optics`,
and nothing (the unit default, `emit = (<value>) .^ 2`) for a call giving neither; the keyword spelling
(`sigma=` / `sigma = `) keeps the site's spacing. Sites of class BOTH (passing `sigma` beside `emit`) are
never moved. A kept site gets `  # sigma kept: <status> (API migration stage 7 table)` appended to its
`sigma` line unless the line already carries a stage-7 comment; the frozen instruments, the deprecated
route's pins and the constructors' own forwarding in `src/` are not touched (the table's `frozen`, `pin` and
`src` groups). The census reports a nested call by its statement's first line, so the call is searched
forward from that line (`find_calls`)."""
import argparse
import csv
import re
import sys
from collections import defaultdict
from pathlib import Path

HEADS = ("Beam", "Octopus.Beam", "LumpedRadSpec", "LumpedRadSpec{", "Octopus.LumpedRadSpec", "ElementSpec{:lumped_radiation}")


def scan_call(text, start):
    """From the index of an opening '(' return the index of its matching ')' (strings, comments, nesting)."""
    depth = 0
    i = start
    n = len(text)
    while i < n:
        c = text[i]
        if c == '"':
            j = i + 1
            while j < n and text[j] != '"':
                j += 2 if text[j] == "\\" else 1
            i = j + 1
            continue
        if c == "#":
            while i < n and text[i] != "\n":
                i += 1
            continue
        if c in "([{":
            depth += 1
        elif c in ")]}":
            depth -= 1
            if depth == 0:
                return i
        i += 1
    raise ValueError("unbalanced call")


def depth1_keywords(text, open_idx, close_idx):
    """{name: (value_start, value_end)} for the depth-1 `name = value` keywords of the call's arguments."""
    i = open_idx + 1
    depth = 0
    result = {}
    arg_start = i
    def finish(a, b):
        seg = text[a:b]
        if seg.strip().endswith("..."):
            result["..."] = (a, b)          # a splat: keywords (beta among them, perhaps) the call text does not show
            return
        m = re.match(r"\s*;?\s*([A-Za-z_][A-Za-z_0-9!]*)\s*=(?!=)", seg)
        if m:
            name = m.group(1)
            vs = a + m.end()
            while vs < b and text[vs] in " \t\n":
                vs += 1
            ve = b
            while ve > vs and text[ve - 1] in " \t\n":
                ve -= 1
            result[name] = (vs, ve)
    while i < close_idx:
        c = text[i]
        if c == '"':
            j = i + 1
            while j < close_idx and text[j] != '"':
                j += 2 if text[j] == "\\" else 1
            i = j + 1
            continue
        if c == "#":
            while i < close_idx and text[i] != "\n":
                i += 1
            continue
        if c in "([{":
            depth += 1
        elif c in ")]}":
            depth -= 1
        elif depth == 0 and (c == "," or c == ";"):
            finish(arg_start, i)
            arg_start = i + 1
        i += 1
    finish(arg_start, close_idx)
    return result


HEAD_RE = r"(Octopus\.)?(Beam|LumpedRadSpec(?:\{[^}]*\})?|ElementSpec\{:lumped_radiation\})\s*\("


def find_calls(text, line_starts, line, bound):
    """The sigma-carrying calls whose head sits on a line in [line, bound], in source order, as (open, close,
    kws) triples. The census reports a call by the first line of the statement holding it (a call nested in a
    multi-line definition sits below, a `fixtures = (` table's entry tens of lines below), so a row's calls are
    searched from its census line forward, never past the next census line of the file (the next statement's
    calls are not this row's)."""
    found = []
    for ln in range(line, bound + 1):
        if ln - 1 >= len(line_starts):
            break
        a = line_starts[ln - 1]
        b = line_starts[ln] if ln < len(line_starts) else len(text)
        for m in re.finditer(HEAD_RE, text[a:b]):
            open_idx = a + m.end() - 1
            try:
                close_idx = scan_call(text, open_idx)
            except ValueError:
                continue
            kws = depth1_keywords(text, open_idx, close_idx)
            if "sigma" in kws and "emit" not in kws and all(open_idx != f[0] for f in found):   # sigma beside emit: a refusal probe, never touched
                found.append((open_idx, close_idx, kws))
    return found


def parenthesized(value):
    """True when `value` is one parenthesized expression or tuple (its first '(' closes at its last char)."""
    if not (value.startswith("(") and value.endswith(")")):
        return False
    try:
        return scan_call(value, 0) == len(value) - 1
    except ValueError:
        return False


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("table")
    ap.add_argument("--apply", action="store_true")
    ap.add_argument("--root", default="/cfs/ad/dxu/Library/Julia/Octopus")
    args = ap.parse_args()
    rows = list(csv.DictReader(open(args.table), delimiter="\t"))
    by_file = defaultdict(list)
    all_lines = defaultdict(set)                # every census line of a file, the untouched groups included: the bounds
    for r in rows:
        if None in r.values() or not r.get("file") or not (Path(args.root) / r["file"]).is_file():
            raise SystemExit(f"malformed table row: {r}")
        all_lines[r["file"]].add(int(r["line"]))
        if r["group"] in ("frozen", "pin", "src") or r["class"] == "BOTH":
            continue
        by_file[r["file"]].append(r)
    planned, kept, skipped, notes = [], [], [], []
    ulps_of = lambda r: max([float(x) for x in re.findall(r"-?\d+(?:\.\d+)?", r.get("ulps") or "")] or [0.0])   # the per-plane tuple's worst
    for rel, sites in sorted(by_file.items()):
        path = Path(args.root) / rel
        text = path.read_text()
        line_starts = [0] + [m.end() for m in re.finditer("\n", text)]
        edits = []   # (start, end, replacement)
        by_line = defaultdict(list)                 # one census line: one statement, its calls, all its rows
        for r in sites:
            by_line[int(r["line"])].append(r)
        census_lines = sorted(by_line)
        bounds = sorted(all_lines[rel])
        for idx in range(len(census_lines) - 1, -1, -1):        # largest line first: earlier offsets stay valid
            line = census_lines[idx]
            rows_l = by_line[line]
            # the statement's calls lie between this census line and the next census line of the file, of any
            # group (every sigma-carrying call of these heads is a census line of its own statement): the bound
            later = [l for l in bounds if l > line]
            bound = (later[0] - 1) if later else len(line_starts)
            calls = find_calls(text, line_starts, line, bound=bound)
            statuses = {r["status"] for r in rows_l}
            if not calls:
                skipped.append((rel, line, f"no sigma-carrying call between this census line and the next ({len(rows_l)} rows, statuses {sorted(statuses)})"))
                continue
            if len(calls) != len({r["T"].split(" ")[0] + r["sigma"] for r in rows_l}) and len(calls) != len(rows_l):
                notes.append((rel, line, f"{len(rows_l)} rows, {len(calls)} calls: one decision for the statement"))
            # the statement's decision: every row bitwise -> move; any miss -> keep with the worst deviation;
            # any unvalued row (an instantiation the table could not value) -> keep as unvalued; a sentinel -> keep
            if statuses == {"bitwise"}:
                decision = "bitwise"
            elif "non-bitwise" in statuses:
                decision = "non-bitwise"
            elif "negative sentinel" in statuses and statuses <= {"negative sentinel", "bitwise"}:
                decision = "negative sentinel"
            else:
                decision = "unvalued"
            worst = max((ulps_of(r) for r in rows_l if r["status"] == "non-bitwise"), default=0.0)
            for open_idx, close_idx, kws in calls:
                vs, ve = kws["sigma"]
                name_start = text.rfind("sigma", open_idx, vs)     # the keyword name's start, back from the value
                call_decision = decision
                if decision == "bitwise" and "..." in kws and not ("beta" in kws or "optics" in kws):
                    call_decision = "splat"                        # beta arrives through the splat: no `./ beta` to write
                if call_decision == "bitwise":
                    value = text[vs:ve]
                    simple = re.fullmatch(r"[A-Za-z_][\w.]*", value) is not None or parenthesized(value)
                    base = value if simple else f"({value})"
                    if "beta" in kws:
                        new_value = f"{base} .^ 2 ./ {text[kws['beta'][0]:kws['beta'][1]]}"
                    elif "optics" in kws:
                        new_value = f"{base} .^ 2 ./ {text[kws['optics'][0]:kws['optics'][1]]}.twiss.beta"
                    else:
                        new_value = f"{base} .^ 2"                     # the constructor's unit default beta
                    edits.append((name_start, ve, "emit" + text[name_start + 5:vs] + new_value))
                    call_line = text.count("\n", 0, open_idx) + 1                 # the edited call's own line, beside the census line
                    planned.append((rel, f"{call_line} census={line}", text[name_start:ve].replace("\n", " ")[:120], ("emit" + text[name_start + 5:vs] + new_value).replace("\n", " ")[:160]))
                else:
                    ls = text.rfind("\n", 0, name_start) + 1
                    le = text.find("\n", name_start)
                    le = len(text) if le < 0 else le
                    if "API migration stage 7" in text[ls:le]:
                        continue
                    row_notes = " ".join(r.get("note") or "" for r in rows_l)
                    unvalued_why = ("a refusal probe, the call throws before the size is read" if "refusal probe" in row_notes else
                                    "the keywords are splatted, beta unknown to the table" if "splatted" in row_notes else
                                    "unvalued by the table")
                    note = {"non-bitwise": f"the emit round trip misses by up to {worst:g} ulp (per plane in the table)", "unvalued": unvalued_why,
                            "negative sentinel": "the negative sentinel has no emit spelling",
                            "splat": "beta arrives through a keyword splat, no expression form on the call"}[call_decision]
                    edits.append((le, le, f"  # sigma kept: {note} (API migration stage 7 table)"))
                    kept.append((rel, f"{text.count(chr(10), 0, open_idx) + 1} census={line}", call_decision))
        if args.apply and edits:
            for start, end, repl in sorted(edits, key=lambda e: -e[0]):
                text = text[:start] + repl + text[end:]
            path.write_text(text)
    for n in notes:
        print("NOTE", n[0] + ":" + str(n[1]), "|", n[2])
    for p in planned:
        print("MOVE", p[0] + ":" + str(p[1]), "|", p[2], "->", p[3])
    for k in kept:
        print("KEEP", k[0] + ":" + str(k[1]), "|", k[2])
    for s in skipped:
        print("SKIP", s[0] + ":" + str(s[1]), "|", s[2])
    print(f"planned moves {len(planned)}, kept sites annotated {len(kept)}, skipped {len(skipped)}, statements with a joint decision {len(notes)}, applied={args.apply}")
    return 1 if skipped else 0


if __name__ == "__main__":
    raise SystemExit(main())
