#!/usr/bin/env python3
"""Compare two directories of TOML records value for value, with declared predictions.

Usage: api_migration_compare_toml.py OLD NEW [--ignore key,key,...] [--declare DECLARATIONS.json]
                                     [--instrument ramp|acceleration|existing_driver]
                                     [--report-unmet-declarations] [--self-test]
The records of the API migration's ramp instrument (`validation/api_migration_ramp_preservation.jl`), its
acceleration witness (`api_migration_acceleration_baseline.jl`) and its existing-driver wrapper
(`api_migration_existing_driver.jl`) are TOML files without the preservation instrument's `final_hashes`,
so `api_migration_compare.py` does not read them; this tool does. Promoted in API migration stage 7
(ruling 50) from the evidence script `compare_toml_dirs.py` of the 3+4 pair's evidence directory, which
compared values and had no declarations and no self-controls.

Every *.toml present in either directory is compared after parsing: a key named in --ignore is dropped at
any depth (timings, allocation bytes, the out= path); floats compare exactly (NaN equal to NaN); a list
under the key `receipts` whose items hold `consumer` and `values` is compared as a MULTISET per consumer
(receipts interleave), the values strings exact unless a declaration transforms them. Exit 1 on any
difference not attributed to a declaration, a file present on one side only and not declared, or an unmet
declaration (a prediction whose records show no such difference; `--report-unmet-declarations` downgrades
that to a report). The output lists every difference, every attribution and every declaration's records.

Declarations (`toml_declarations` in the JSON file; the same file carries the preservation comparator's):
  file_presence: {files: [globs], side: "old"|"new"} -- a file expected on that side only.
  value: {path: glob over the value's path inside the file (`rows[*]/beam_reference_E0`), records: [file
    globs], old: expectation, new: expectation, presence: "both" (default) | "new_only" | "old_only"};
    an expectation is {equals: v} | {equals_path: "other/path" with `{i}` for the matched path's first
    index and `{indices}` for the matched leaf's whole index chain} | {startswith: s} | {regex: r} |
    {any: true} | {normalized_equals_old: [{pattern, repl}], regex: r}.
  receipts: {consumer, records, transforms: [{pattern, repl}] applied to both sides' values strings,
    old/new: "present"|"absent" (default present), old_match/new_match: [regexes every raw values string of
    that side must match], count: "equal"|"fewer_in_new"|"fewer_or_equal_in_new"|"more_in_new"|
    "equals_rows" (new count == len(rows)), per_window: n, indexed_checks: [{regex, equals_path}] -- the
    group of `regex` in the k-th new receipt (k = index // per_window) parsed as a float must equal the
    value at `equals_path` with `{k}` substituted, after `rounding: record_precision` (Float32 when the
    record's name says Float32: a receipt formed in the beam's type) where declared}.
A declaration is matched in a record when the difference it predicts is there and the expectation holds;
unmet when the record applies and no such difference exists; a difference no declaration explains fails.
"""
import argparse
import fnmatch
import hashlib
import json
import math
import re
import struct
import sys
import tempfile
from collections import Counter, defaultdict
from pathlib import Path
import tomllib

TOML_KINDS = ("file_presence", "value", "receipts")


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def load(path):
    with open(path, "rb") as f:
        return tomllib.load(f)


def same(a, b):
    if isinstance(a, float) and isinstance(b, float):
        return a == b or (math.isnan(a) and math.isnan(b))
    if type(a) is not type(b):
        return False
    if isinstance(a, dict):
        return a.keys() == b.keys() and all(same(a[k], b[k]) for k in a)
    if isinstance(a, list):
        return len(a) == len(b) and all(same(x, y) for x, y in zip(a, b))
    return a == b


def load_declarations(path, instrument=None):
    """The `toml_declarations` of the predictions file; with `instrument` given, the entries tagged for that
    instrument only (one file serves the ramp, acceleration and existing-driver records), every entry then
    needing a tag."""
    data = json.loads(Path(path).read_text())
    entries = data.get("toml_declarations", []) if isinstance(data, dict) else data
    if instrument is not None:
        untagged = [d.get("id", "?") for d in entries if "instrument" not in d]
        if untagged:
            raise SystemExit(f"toml declarations without an `instrument` tag: {untagged}")
        entries = [d for d in entries if d["instrument"] == instrument]
        if not entries:
            raise SystemExit(f"no toml declaration is tagged instrument={instrument!r}")
    seen = set()
    for d in entries:
        for k in ("id", "kind", "reason", "source"):
            if k not in d:
                raise SystemExit(f"toml declaration {d.get('id', '?')}: missing {k}")
        if d["kind"] not in TOML_KINDS:
            raise SystemExit(f"toml declaration {d['id']}: unknown kind {d['kind']}")
        if d["id"] in seen:
            raise SystemExit(f"toml declaration id {d['id']} appears twice")
        seen.add(d["id"])
        if d["kind"] == "file_presence":
            if d.get("side") not in ("old", "new") or not d.get("files"):
                raise SystemExit(f"toml declaration {d['id']}: file_presence needs files and side old|new")
        else:
            if not d.get("records"):
                raise SystemExit(f"toml declaration {d['id']}: needs records (file globs)")
            if isinstance(d["records"], str):
                d["records"] = [d["records"]]
        if d["kind"] == "value" and "path" not in d:
            raise SystemExit(f"toml declaration {d['id']}: value needs path")
        if d["kind"] == "receipts" and "consumer" not in d:
            raise SystemExit(f"toml declaration {d['id']}: receipts needs consumer")
        for t in d.get("transforms", []):
            re.compile(t["pattern"])
    return entries


def applies(decl, name):
    return any(fnmatch.fnmatch(name, g) for g in decl["records"])


# ------------------------------------------------------------------ the walk

def is_receipt_list(x):
    return isinstance(x, list) and bool(x) and all(isinstance(r, dict) and "consumer" in r and "values" in r for r in x)


def walk(a, b, path, ignore, out, receipt_sites):
    """Positional value comparison; a `receipts` list is set aside for the multiset comparison."""
    if isinstance(a, dict) and isinstance(b, dict):
        for k in sorted(set(a) | set(b)):
            if k in ignore:
                continue
            sub = f"{path}/{k}" if path else k
            if k not in a or k not in b:
                out.append({"path": sub, "kind": "presence", "side": "new" if k not in a else "old",
                            "value": b[k] if k not in a else a[k]})
                continue
            if k == "receipts" and (is_receipt_list(a[k]) or is_receipt_list(b[k])):
                receipt_sites.append((sub, a[k], b[k]))
                continue
            walk(a[k], b[k], sub, ignore, out, receipt_sites)
    elif isinstance(a, list) and isinstance(b, list):
        if len(a) != len(b):
            out.append({"path": path, "kind": "length", "old": len(a), "new": len(b)})
            return
        for i, (x, y) in enumerate(zip(a, b)):
            walk(x, y, f"{path}[{i}]", ignore, out, receipt_sites)
    elif not same(a, b):
        out.append({"path": path, "kind": "value", "old": a, "new": b})


def get_path(record, path):
    """A value by a path string `a/b[3]/c`."""
    cursor = record
    for part in [p for p in path.split("/") if p]:
        m = re.fullmatch(r"([^\[\]]+)((?:\[\d+\])*)", part)
        if not m:
            return False, None
        key, indices = m.group(1), re.findall(r"\[(\d+)\]", m.group(2))
        if not isinstance(cursor, dict) or key not in cursor:
            return False, None
        cursor = cursor[key]
        for idx in indices:
            if not isinstance(cursor, list) or int(idx) >= len(cursor):
                return False, None
            cursor = cursor[int(idx)]
    return True, cursor


def path_matches(glob, path):
    """A path glob (`rows[*]/beam_reference_E0`, `beam*/reference`): `*` matches any run of characters, every
    other character literally -- fnmatch would read `[*]` as a character class."""
    return re.fullmatch(".*".join(re.escape(part) for part in glob.split("*")), path) is not None


def first_index(path):
    m = re.search(r"\[(\d+)\]", path)
    return None if m is None else int(m.group(1))


def expectation_holds(expect, value, record, path, other=None):
    if expect is None or expect.get("any"):
        return True
    if "equals" in expect:
        return same(value, expect["equals"]) if not isinstance(expect["equals"], (int, float)) or isinstance(expect["equals"], bool) \
            else (isinstance(value, (int, float)) and not isinstance(value, bool) and float(value) == float(expect["equals"]))
    if "equals_path" in expect:
        idx = first_index(path)
        target = expect["equals_path"].replace("{i}", "" if idx is None else str(idx))
        target = target.replace("{indices}", "".join(re.findall(r"\[\d+\]", path.rsplit("/", 1)[-1])))
        found, ref = get_path(record, target)
        return found and same(value, ref)
    if "startswith" in expect:
        return isinstance(value, str) and value.startswith(expect["startswith"])
    if "normalized_equals_old" in expect:
        if not isinstance(value, str) or not isinstance(other, str):
            return False
        text = value
        for t in expect["normalized_equals_old"]:
            text = re.sub(t["pattern"], t["repl"], text)
        if text != other:
            return False
        return re.search(expect["regex"], value) is not None if "regex" in expect else True
    if "regex" in expect:
        return isinstance(value, str) and re.search(expect["regex"], value) is not None
    raise SystemExit(f"unknown expectation {expect}")


def value_declaration_status(decl, name, diffs, old, new):
    """Attribute the value/presence differences this declaration predicts in record `name`."""
    attributed, failed = [], []
    for d in diffs:
        rel = d["path"]
        if not path_matches(decl["path"], rel):
            continue
        presence = decl.get("presence", "both")
        if d["kind"] == "presence":
            if (presence == "new_only" and d["side"] == "new") or (presence == "old_only" and d["side"] == "old"):
                side_expect = decl.get("new") if d["side"] == "new" else decl.get("old")
                record = new if d["side"] == "new" else old
                if expectation_holds(side_expect, d["value"], record, rel):
                    attributed.append(d)
                else:
                    failed.append({**d, "declaration": decl["id"], "why": "the present value does not satisfy the expectation"})
            continue
        if d["kind"] != "value" or presence != "both":
            continue
        if expectation_holds(decl.get("old"), d["old"], old, rel) and \
                expectation_holds(decl.get("new"), d["new"], new, rel, other=d["old"]):
            attributed.append(d)
        else:
            failed.append({**d, "declaration": decl["id"], "why": "old or new value outside the declared expectation"})
    return attributed, failed


def receipts_by_consumer(items, consumer, transforms):
    raw, transformed = [], Counter()
    for r in items:
        if r["consumer"] != consumer:
            continue
        text = str(r["values"])
        raw.append(text)
        for t in transforms:
            text = re.sub(t["pattern"], t["repl"], text)
        transformed[text] += 1
    return raw, transformed


def receipts_declaration_status(decl, old_items, new_items, old_record, new_record, record_name=""):
    """matched / unmet / failed for one receipts declaration in one record."""
    consumer = decl["consumer"]
    old_raw, old_t = receipts_by_consumer(old_items, consumer, decl.get("transforms", []))
    new_raw, new_t = receipts_by_consumer(new_items, consumer, decl.get("transforms", []))
    want_old, want_new = decl.get("old", "present") == "present", decl.get("new", "present") == "present"
    if bool(old_raw) != want_old or bool(new_raw) != want_new:
        return "unmet", f"{consumer}: old {'present' if old_raw else 'absent'}, new {'present' if new_raw else 'absent'}"
    old_plain, new_plain = Counter(old_raw), Counter(new_raw)
    if old_plain == new_plain:
        return "unmet", f"{consumer}: the receipts do not differ"
    for pattern in decl.get("old_match", []):
        bad = [s for s in old_raw if re.search(pattern, s) is None]
        if bad:
            return "failed", f"{consumer}: an old receipt does not match {pattern!r}: {bad[0][:160]}"
    for pattern in decl.get("new_match", []):
        bad = [s for s in new_raw if re.search(pattern, s) is None]
        if bad:
            return "failed", f"{consumer}: a new receipt does not match {pattern!r}: {bad[0][:160]}"
    count = decl.get("count", "equal")
    n_old, n_new = sum(old_t.values()), sum(new_t.values())
    if count == "equals_rows":
        rows = new_record.get("rows", [])
        if n_new != len(rows) * decl.get("per_window", 1):
            return "failed", f"{consumer}: {n_new} new receipts for {len(rows)} rows"
    else:
        if want_old and want_new and set(old_t) != set(new_t):
            only_old = sorted(set(old_t) - set(new_t)); only_new = sorted(set(new_t) - set(old_t))
            return "failed", f"{consumer}: the transformed receipt sets differ (only old {only_old[:1]}, only new {only_new[:1]})"
        ok = {"equal": n_old == n_new, "fewer_in_new": n_new < n_old, "fewer_or_equal_in_new": n_new <= n_old,
              "more_in_new": n_new > n_old}.get(count)
        if ok is None:
            raise SystemExit(f"declaration {decl['id']}: unknown count rule {count}")
        if not ok:
            return "failed", f"{consumer}: counts old {n_old}, new {n_new} violate {count}"
    per = decl.get("per_window", 1)
    for check in decl.get("indexed_checks", []):
        for k, text in enumerate(new_raw):
            m = re.search(check["regex"], text)
            if m is None:
                return "failed", f"{consumer}: receipt {k} does not match {check['regex']!r}"
            found, ref = get_path(new_record, check["equals_path"].replace("{k}", str(k // per)))
            expected = None if not found else rounded(float(ref), check.get("rounding"), record_name)
            if not found or float(m.group(1)) != expected:
                return "failed", f"{consumer}: receipt {k} value {m.group(1)} != {check['equals_path']} = {ref}" + \
                    (f" rounded to {expected!r} ({check.get('rounding')})" if check.get("rounding") else "")
    return "matched", None


def rounded(value, rounding, record_name):
    """`record_precision`: the value as the record's numeric type holds it (Float32 when the record's name
    says so: a receipt formed in the beam's type carries that rounding); otherwise the value itself."""
    if rounding == "record_precision" and "Float32" in record_name:
        return struct.unpack("f", struct.pack("f", value))[0]
    if rounding not in (None, "record_precision"):
        raise SystemExit(f"unknown rounding {rounding}")
    return value


def compare(old_dir, new_dir, ignore, decls, report_unmet):
    old, new = Path(old_dir), Path(new_dir)
    names = sorted({p.name for p in old.glob("*.toml")} | {p.name for p in new.glob("*.toml")})
    unexplained, attributed, files, statuses = [], [], {}, defaultdict(list)
    presence_decls = [d for d in decls if d["kind"] == "file_presence"]
    for n in names:
        has_old, has_new = (old / n).exists(), (new / n).exists()
        files[n] = {"old": sha256((old / n).read_bytes()) if has_old else None,
                    "new": sha256((new / n).read_bytes()) if has_new else None}
        if not (has_old and has_new):
            side = "old" if has_old else "new"
            match = [d for d in presence_decls if d["side"] == side and any(fnmatch.fnmatch(n, g) for g in d["files"])]
            if match:
                attributed.append({"file": n, "declaration": match[0]["id"], "kind": "file_presence", "side": side})
                statuses[match[0]["id"]].append((n, "matched", None))
            else:
                unexplained.append({"file": n, "path": "", "kind": "file_presence", "side": side})
            continue
        a, b = load(old / n), load(new / n)
        diffs, receipt_sites = [], []
        walk(a, b, "", ignore, diffs, receipt_sites)
        explained = []
        for d in decls:
            if d["kind"] != "value" or not applies(d, n):
                continue
            got, failed = value_declaration_status(d, n, diffs, a, b)
            if failed:
                statuses[d["id"]].append((n, "failed", failed[0]["why"]))
                unexplained.extend({"file": n, **f} for f in failed)
                explained.extend(failed)
            elif got:
                statuses[d["id"]].append((n, "matched", None))
                attributed.extend({"file": n, "declaration": d["id"], **x} for x in got)
                explained.extend(got)
            else:
                statuses[d["id"]].append((n, "unmet", f"no difference at {d['path']}"))
        unexplained.extend({"file": n, **x} for x in diffs if not any(x is e for e in explained))
        for site, old_items, new_items in receipt_sites:
            old_items = old_items if isinstance(old_items, list) else []
            new_items = new_items if isinstance(new_items, list) else []
            consumers = sorted({r["consumer"] for r in old_items} | {r["consumer"] for r in new_items})
            for consumer in consumers:
                decl = next((d for d in decls if d["kind"] == "receipts" and d["consumer"] == consumer and applies(d, n)), None)
                old_raw, old_t = receipts_by_consumer(old_items, consumer, decl.get("transforms", []) if decl else [])
                new_raw, new_t = receipts_by_consumer(new_items, consumer, decl.get("transforms", []) if decl else [])
                if Counter(old_raw) == Counter(new_raw):
                    if decl is not None:
                        statuses[decl["id"]].append((n, "unmet", f"{consumer}: the receipts do not differ"))
                    continue
                if decl is None:
                    only_old, only_new = Counter(old_raw) - Counter(new_raw), Counter(new_raw) - Counter(old_raw)
                    unexplained.append({"file": n, "path": f"{site}/{consumer}", "kind": "receipts", "old_count": len(old_raw),
                                        "new_count": len(new_raw), "only_in_old": sorted(only_old.elements())[:3],
                                        "only_in_new": sorted(only_new.elements())[:3]})
                    continue
                status, detail = receipts_declaration_status(decl, old_items, new_items, a, b, n)
                statuses[decl["id"]].append((n, status, detail))
                row = {"file": n, "path": f"{site}/{consumer}", "kind": "receipts", "declaration": decl["id"],
                       "old_count": len(old_raw), "new_count": len(new_raw)}
                (attributed if status == "matched" else unexplained).append(row if status == "matched" else {**row, "why": detail})
        # Receipts declarations that apply to this record but whose consumer never appeared on either side.
        for d in decls:
            if d["kind"] == "receipts" and applies(d, n) and not any(s[0] == n for s in statuses[d["id"]]):
                statuses[d["id"]].append((n, "unmet", f"{d['consumer']}: absent on both sides"))
    declaration_rows = []
    for d in decls:
        found = statuses.get(d["id"], [])
        declaration_rows.append({"id": d["id"], "kind": d["kind"], "source": d["source"], "reason": d["reason"],
                                 "applicable_records": len(found),
                                 "matched_records": sorted(n for n, s, _ in found if s == "matched"),
                                 "unmet_records": [{"record": n, "detail": t} for n, s, t in found if s != "matched"]})
    unmet = sum(len(r["unmet_records"]) for r in declaration_rows)
    no_applicable = [r["id"] for r in declaration_rows if r["applicable_records"] == 0]
    compared = sum(1 for n in names if (old / n).exists() and (new / n).exists())
    status = ("exact" if not unexplained and not attributed else
              "exact_after_declarations" if not unexplained else "different")
    declarations_status = "none" if not decls else ("unmet" if unmet or no_applicable else "met")
    failed = bool(unexplained) or compared == 0 or (declarations_status == "unmet" and not report_unmet)
    return {"status": status, "declarations_status": declarations_status, "declarations_unmet": unmet,
            "declarations_without_applicable_records": no_applicable, "files_compared": compared,
            "file_names": len(names), "ignored_keys": sorted(ignore), "unexplained": unexplained,
            "attributed": attributed, "declarations": declaration_rows, "files": files, "exit_code": 1 if failed else 0}


def self_test():
    """Every verdict this tool gives must be able to fail; run before every comparison."""
    decls = [{"id": "e0", "kind": "value", "path": "rows[*]/beam_reference_E0", "records": ["r_*.toml"],
              "old": {"equals": 2.5e9}, "new": {"equals_path": "rows[{i}]/exit_E0"}, "reason": "t", "source": "t"},
             {"id": "c0", "kind": "value", "path": "rows[*]/construction_E0", "records": ["r_*.toml"],
              "presence": "new_only", "new": {"equals": 2.5e9}, "reason": "t", "source": "t"},
             {"id": "f0", "kind": "file_presence", "files": ["only_new_*.toml"], "side": "new", "reason": "t", "source": "t"},
             {"id": "k0", "kind": "receipts", "consumer": "knob", "records": ["r_*.toml"],
              "transforms": [{"pattern": "epoch = [0-9]+, ", "repl": ""}], "count": "fewer_or_equal_in_new",
              "new_match": ["e0 = "], "indexed_checks": [{"regex": "e0 = ([0-9.e+]+)", "equals_path": "rows[{k}]/entrance_E0"}],
              "reason": "t", "source": "t"}]
    def write(d, name, rows, receipts, extra=None):
        text = "\n".join(f'[[rows]]\nbeam_reference_E0 = {r[0]!r}\nentrance_E0 = {r[1]!r}\nexit_E0 = {r[2]!r}' +
                         (f"\nconstruction_E0 = {r[3]!r}" if len(r) > 3 else "") for r in rows)
        text += "\n" + "\n".join(f'[[receipts]]\nconsumer = "knob"\nvalues = "{v}"' for v in receipts) + "\n" + (extra or "")
        (Path(d) / name).write_text(text)
    with tempfile.TemporaryDirectory() as tmp:
        o, n = Path(tmp) / "old", Path(tmp) / "new"
        o.mkdir(); n.mkdir()
        write(o, "r_1.toml", [(2.5e9, 2.5e9, 2.5001e9)], ["(epoch = 1, e0 = 2.5e9)", "(epoch = 2, e0 = 2.5e9)"])
        write(n, "r_1.toml", [(2.5001e9, 2.5e9, 2.5001e9, 2.5e9)], ["(epoch = 7, e0 = 2.5e9)"])
        write(n, "only_new_1.toml", [(1.0, 1.0, 1.0)], [])
        ok = compare(o, n, set(), decls, False)
        assert ok["exit_code"] == 0 and ok["status"] == "exact_after_declarations", ok
        assert {r["id"]: len(r["matched_records"]) for r in ok["declarations"]} == {"e0": 1, "c0": 1, "f0": 1, "k0": 1}, ok["declarations"]
        # Undeclared: the same differences fail.
        assert compare(o, n, set(), [], False)["exit_code"] == 1
        # The wrong new value fails its declaration (beam_reference_E0 not the exit energy).
        write(n, "r_1.toml", [(2.6e9, 2.5e9, 2.5001e9, 2.5e9)], ["(epoch = 7, e0 = 2.5e9)"])
        bad = compare(o, n, set(), decls, False)
        assert bad["exit_code"] == 1 and any(u.get("declaration") == "e0" for u in bad["unexplained"]), bad["unexplained"]
        # An unmet prediction: identical records under a declaration that predicts a change.
        write(n, "r_1.toml", [(2.5e9, 2.5e9, 2.5001e9)], ["(epoch = 1, e0 = 2.5e9)", "(epoch = 2, e0 = 2.5e9)"])
        (n / "only_new_1.toml").unlink()
        unmet = compare(o, n, set(), decls, False)
        assert unmet["exit_code"] == 1 and unmet["declarations_status"] == "unmet" and unmet["declarations_unmet"] >= 3, unmet["declarations"]
        assert compare(o, n, set(), decls, True)["exit_code"] == 0            # reported, not failed
        # The record-precision rounding: a Float32 record's receipt carries Float32(2.5001e9) = 2500100096.0.
        f32 = [{"id": "s0", "kind": "receipts", "consumer": "knob", "records": ["f_*.toml"],
                "transforms": [{"pattern": ", e0 = [0-9.e+]+", "repl": ""}], "new_match": ["e0 = "], "count": "equal",
                "indexed_checks": [{"regex": "e0 = ([0-9.e+]+)", "equals_path": "rows[{k}]/entrance_E0", "rounding": "record_precision"}],
                "reason": "t", "source": "t"}]
        write(o, "f_Float32.toml", [(2.5e9, 2.5001e9, 2.5002e9)], ["(x = 1)"])
        write(n, "f_Float32.toml", [(2.5e9, 2.5001e9, 2.5002e9)], ["(x = 1, e0 = 2.500100096e9)"])
        assert compare(o, n, set(), f32, False)["exit_code"] == 0, compare(o, n, set(), f32, False)["unexplained"]
        f32[0]["indexed_checks"][0].pop("rounding")
        assert compare(o, n, set(), f32, False)["exit_code"] == 1       # without the rounding the value is wrong
        (o / "f_Float32.toml").unlink(); (n / "f_Float32.toml").unlink()
        # A receipt indexed check that fails: the e0 value is not the row's entrance energy.
        write(n, "r_1.toml", [(2.5001e9, 2.5e9, 2.5001e9, 2.5e9)], ["(epoch = 7, e0 = 2.6e9)"])
        (n / "only_new_1.toml").write_text("x = 1\n")
        failed = compare(o, n, set(), decls, True)
        assert failed["exit_code"] == 1 and any(u.get("declaration") == "k0" for u in failed["unexplained"]), failed["unexplained"]
        # A missing file on one side with no declaration fails; an ignored key is not compared.
        (n / "only_new_1.toml").unlink(); (o / "x_2.toml").write_text("seconds = 1.0\nx = 1\n"); (n / "x_2.toml").write_text("seconds = 2.0\nx = 1\n")
        write(n, "r_1.toml", [(2.5001e9, 2.5e9, 2.5001e9, 2.5e9)], ["(epoch = 7, e0 = 2.5e9)"])
        assert compare(o, n, set(), decls, True)["exit_code"] == 1           # f0 unmet, seconds differ
        assert compare(o, n, {"seconds"}, [d for d in decls if d["id"] != "f0"], False)["exit_code"] == 0


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("old", nargs="?")
    parser.add_argument("new", nargs="?")
    parser.add_argument("--ignore", default="", help="comma-separated keys dropped at any depth")
    parser.add_argument("--declare", default=None)
    parser.add_argument("--instrument", default=None,
                        help="select the declarations tagged for this instrument (ramp, acceleration, existing_driver)")
    parser.add_argument("--report-unmet-declarations", action="store_true")
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    self_test()
    if args.self_test:
        print("api_migration_compare_toml: self-test passed")
        return 0
    if not (args.old and args.new):
        parser.error("OLD and NEW directories are required")
    ignore = {k for k in args.ignore.split(",") if k}
    decls = load_declarations(args.declare, args.instrument) if args.declare else []
    report = compare(args.old, args.new, ignore, decls, args.report_unmet_declarations)
    tool = Path(__file__).resolve()
    report["provenance"] = {"tool": {"path": str(tool), "sha256": sha256(tool.read_bytes())},
                            "old": str(Path(args.old).resolve()), "new": str(Path(args.new).resolve()),
                            "declarations": None if not args.declare else
                            {"path": str(Path(args.declare).resolve()), "sha256": sha256(Path(args.declare).read_bytes()),
                             "instrument": args.instrument, "count": len(decls)},
                            "unmet_declarations_reported_only": args.report_unmet_declarations}
    print(json.dumps(report, indent=2, sort_keys=True, default=str))
    return report["exit_code"]


if __name__ == "__main__":
    raise SystemExit(main())
