#!/usr/bin/env python3
"""Compare frozen API-preservation records without loading either Julia source.

Usage: python3 validation/api_migration_compare.py OLD NEW [--report-only]
                                       [--allow-configuration-differences]
                                       [--declare DECLARATIONS.json] [--report-unmet-declarations]
                                       [--device-floors ARCHIVE] [--tolerance-factor 2.0]
A TOML with beam hashes or both beam states is compared in three parts.
physics: the initial and final coordinate bytes of every beam, the physical
  state, turns, losses, primary and repeat artifact observables, kick-scale
  receipts and the compiled-operation projection `<record>_compiled.txt` byte
  for byte (missing on one side is a difference; absent on both is recorded
  as absent).
configuration: EVERY execution receipt, consumer, backend and values, as a
  multiset per consumer (receipts recorded from worker tasks may interleave),
  after the volatile fields declared in VOLATILE_RECEIPT_FIELDS below.
provenance: both roots as absolute paths, each root's environment_rank*.toml
  identity (driver, manifest, Julia, source, process threads, request), the
  SHA-256 of every file compared, and this tool's own SHA-256.
Exit status is nonzero on a physics or compiled difference, a missing or extra
record and, by default, any configuration difference. The option
--allow-configuration-differences is for deliberate cross-thread comparisons,
whose worker counts differ by construction: configuration differences are
still reported in full and the relaxation is recorded; physics is never
relaxed. --report-only records differences (e.g. unchanged CUDA atomic
controls) and exits 0; it does not turn a difference into a preservation pass
(`status` stays `different`). Preparation and warm timings remain raw evidence,
summarized separately; the stage-7 performance comparison follows the owner
ruling of 2026-12-01 (docs/design/api_reference_and_task_interfaces.md, last
section).

For OLD, NEW and any matching ARCHIVE record, verify each binary against
its digest and all six component lengths against that endpoint's local_n
for that beam and rank. Invalid coordinates identify the affected inputs
and cannot contribute a distance or pass a device bound.

Exact comparisons include each recorded control's own window in repeat order.
A split execution retains only the suffix from turn 1. control_output_counts
reports saved windows per side (zero for older artifacts without repeat
outputs, null for bare or non-root records). Only a known pre-stage-7
writer can omit every control output. control_output_provenance reports
the generation from the rank environment and reference/api_migration_writers.json.
Unknown provenance cannot justify missing observations, including in ARCHIVE.
One-sided or partial coverage fails exact comparison.

Declarations (API migration stage 7, ruling 50). A cross-tree comparison carries
the differences the stages decided (a new receipt field, a new output group, a
renamed compiled type) as PREDICTIONS in a JSON file, `--declare`: each entry
names its kind, the records it is expected in (globs over record file names),
the old and new shapes or values, its reason and the ruling that made it. Every
difference the comparison finds is attributed to exactly one declaration or
fails as before; a declaration whose records show NO such difference is an
UNMET prediction, reported under `declarations_unmet` and failing by default
(`--report-unmet-declarations` downgrades it to a report, for a deliberate
partial roster). Nothing is relaxed by a blanket: a declared field is dropped
from the comparison only where the declaration's expectation about it holds.
Kinds: receipt_field (consumer, path, old/new presence, an optional new-value
expectation), receipt_count (consumer whose receipt SET is unchanged while the
count moves in the declared direction), receipt_consumer (a consumer present on
one side only), output_key (an artifact outputs key present on one side only),
compiled_text (regex normalizations that must make the two projections equal),
weak_strong_artifact (the exact step-9 channel, position and probe path,
including the receipt and every saved control window, deterministic CPU only).
The last prediction must stand alone on its records and uses no device floors.

Device floors (ruling 48, the CUDA arm). `--device-floors ARCHIVE` judges the
records whose device reductions are not deterministic (the atomic deposits of
PIC, Gaussian-PIC and Spectral): a record whose repeat-control floor is zero on
the archive, OLD and NEW is judged bitwise as on CPU; otherwise its initial
coordinates, turns, losses, physical state, scales and compiled projection stay
exact (after declarations) and its final coordinates are accepted when the
largest absolute difference is at most `--tolerance-factor` (default 2) times
`F_r`, the largest of the three control floors of that record; its artifact
observables are judged by the same rule on floors measured from the repeat
controls' own outputs (`controls[*].outputs`, recorded by the instrument since
stage 7). `F_r`, every ratio and the partition class are printed per record;
a record above its bound is `different`, never relaxed.
"""
import argparse
import collections
import copy
import fnmatch
import hashlib
import itertools
import json
import math
import os
from pathlib import Path
import re
import statistics
import struct
import sys
import tomllib

# Receipt fields that differ between two runs of one configuration on one tree
# for reasons that are neither physics nor consumed configuration. Derived
# 2026-12-01 from an inventory of every consumer and key in the six archived
# numerical arms (docs/history/audit_api_migration_stage0_2026_12_01_evidence/
# comparisons_2026_12_01/receipt_key_inventory.txt). A field not listed here
# is compared exactly. "basename" keeps the file name and drops the directory;
# "drop" removes the field.
_OUT_DIRECTORY = ("absolute path under the run's out= directory, which differs "
                  "between arms by construction; the file name (the record label) "
                  "is still compared")
_DATAFLOW = ("set by message arrival timing in the dataflow schedule "
             "(src/tasks/strongstrong/pic_cpu_sliced.jl); the batched schedule "
             "the fixtures run records a constant 0")
VOLATILE_RECEIPT_FIELDS = {
    ("turn_values", "row_and_realiser_ns_per_turn"): ("drop", "host refresh clock, measured per execution"),
    ("run_artifact_output", "artifact"): ("basename", _OUT_DIRECTORY),
    ("tracking_output", "artifact"): ("basename", _OUT_DIRECTORY),
    ("strong_strong_output", "artifact"): ("basename", _OUT_DIRECTORY),
    ("pic_slice_exchange", "wait_ns"): ("drop", "nanoseconds spent waiting, a clock; " + _DATAFLOW),
    ("pic_slice_exchange", "wait_calls"): ("drop", "number of blocking waits, " + _DATAFLOW),
    ("pic_slice_exchange", "scans"): ("drop", "number of progress-loop scans, " + _DATAFLOW),
}
# The artifact's outputs blocks that are not physics: the execution ledger
# (wall-clock `elapsed`) and the machine design snapshot. The ledger's
# continuation is still visible to the configuration part through the
# `run_artifact_output` receipt's `append`, `continued` and `execution`.
# `beam_references` (API migration stage 6, ruling 41): the per-execute! provenance of the design, initial,
# current and construction references -- bookkeeping of what the run was given and where the executor left
# the beam's reference, never a physics observable (the coordinates, losses and observables are compared).
NON_PHYSICS_OUTPUTS = ("execution", "machine", "beam_references")
IDENTITY_KEYS = ("driver_sha256", "manifest_sha256", "julia", "source", "project", "threads",
                 "rank", "ranks", "cuda", "device", "placement", "config")
DECLARATION_KINDS = ("receipt_field", "receipt_count", "receipt_consumer", "output_key", "compiled_text", "weak_strong_artifact")
PHYSICS_SCALE_CONSUMERS = ("strong_beam_scale", "strong_strong_collision")


def sha256(data):
    return None if data is None else hashlib.sha256(data).hexdigest()


def same(a, b):
    if type(a) is not type(b):
        return False
    if isinstance(a, float) and math.isnan(a) and math.isnan(b):
        return True
    if isinstance(a, dict):
        return a.keys() == b.keys() and all(same(a[k], b[k]) for k in a)
    if isinstance(a, list):
        return len(a) == len(b) and all(same(x, y) for x, y in zip(a, b))
    return a == b


# ---------------------------------------------------------------- declarations

def load_declarations(path):
    """The predictions file: a list (or {"declarations": [...]}) of entries, each complete."""
    data = json.loads(Path(path).read_text())
    entries = data["declarations"] if isinstance(data, dict) else data
    required = ("id", "kind", "records", "reason", "source")
    seen = set()
    for d in entries:
        missing = [k for k in required if k not in d]
        if missing:
            raise SystemExit(f"declaration {d.get('id', '?')}: missing {missing}")
        if d["kind"] not in DECLARATION_KINDS:
            raise SystemExit(f"declaration {d['id']}: unknown kind {d['kind']} (kinds: {DECLARATION_KINDS})")
        if d["id"] in seen:
            raise SystemExit(f"declaration id {d['id']} appears twice")
        seen.add(d["id"])
        if isinstance(d["records"], str):
            d["records"] = [d["records"]]
        if d["kind"] in ("receipt_field", "receipt_count", "receipt_consumer") and "consumer" not in d:
            raise SystemExit(f"declaration {d['id']}: a {d['kind']} declaration names its consumer")
        if d["kind"] == "receipt_field":
            if "path" not in d:
                raise SystemExit(f"declaration {d['id']}: receipt_field needs `path` (a list of keys into values)")
            if isinstance(d["path"], str):
                d["path"] = [d["path"]]
            for side in ("old", "new"):
                if d.get(side) not in ("present", "absent"):
                    raise SystemExit(f"declaration {d['id']}: receipt_field `{side}` is present or absent")
            if d["old"] == d["new"]:
                raise SystemExit(f"declaration {d['id']}: a receipt_field declaration predicts a change of presence")
        if d["kind"] == "receipt_count" and d.get("direction") not in ("fewer_in_new", "more_in_new"):
            raise SystemExit(f"declaration {d['id']}: receipt_count `direction` is fewer_in_new or more_in_new")
        if d["kind"] in ("receipt_consumer", "output_key"):
            if {d.get("old"), d.get("new")} != {"present", "absent"}:
                raise SystemExit(f"declaration {d['id']}: {d['kind']} predicts presence on exactly one side")
            if d["kind"] == "output_key" and "key" not in d:
                raise SystemExit(f"declaration {d['id']}: output_key needs `key`")
        if d["kind"] == "weak_strong_artifact":
            if not same(d.get("old"), STEP9_OLD) or not same(d.get("new"), STEP9_NEW):
                raise SystemExit(f"declaration {d['id']}: expected {STEP9_OLD} -> {STEP9_NEW}")
        if d["kind"] == "receipt_field" and (d.get("new_value") or {}).get("type") == "string_by_record":
            entries_by_record = d["new_value"].get("values")
            if not entries_by_record or not all(isinstance(e.get("records"), list) and e["records"] and isinstance(e.get("equals"), str)
                                                for e in entries_by_record):
                raise SystemExit(f"declaration {d['id']}: string_by_record needs `values`, a list of {{records: [globs], equals: string}}")
        if d["kind"] == "compiled_text":
            if not d.get("normalize"):
                raise SystemExit(f"declaration {d['id']}: compiled_text needs `normalize`, a list of pattern/repl")
            for n in d["normalize"]:
                re.compile(n["pattern"])
            # The normalizer equates the declared text only (stage-7 review lead U4-2): one that strips a
            # `, Nothing}` of ANY type name would hide an unrelated insertion, so a probe of another name must
            # stay a difference.
            if normalize_text("Foo{X, Nothing}", d["normalize"]) == normalize_text("Foo{X}", d["normalize"]):
                raise SystemExit(f"declaration {d['id']}: the compiled_text normalizer is not anchored to the declared type "
                                 f"name: it equates Foo{{X, Nothing}} with Foo{{X}}")
    return entries


def applies(decl, record_name):
    return any(fnmatch.fnmatch(record_name, g) for g in decl["records"])


def get_path(values, path):
    """(found, value) for a list of keys into nested dicts."""
    cursor = values
    for key in path:
        if not isinstance(cursor, dict) or key not in cursor:
            return False, None
        cursor = cursor[key]
    return True, cursor


def drop_path(values, path):
    """A copy of `values` without `path` (no-op when absent)."""
    if not isinstance(values, dict) or path[0] not in values:
        return values
    copy = dict(values)
    if len(path) == 1:
        del copy[path[0]]
    else:
        copy[path[0]] = drop_path(copy[path[0]], path[1:])
    return copy


def value_expectation_holds(expect, value, values, record_name=None):
    """A `new_value` expectation of a receipt_field declaration (`record_name`: the record file's name, read
    by the per-record kinds)."""
    if expect is None:
        return True
    if "type" in expect:
        kind = expect["type"]
        if kind == "string_or_nothing":
            return isinstance(value, str)          # TOML has no null: `nothing` is written "nothing"
        if kind == "string":
            return isinstance(value, str) and value != "nothing"
        if kind == "number":
            return isinstance(value, (int, float)) and not isinstance(value, bool)
        if kind == "string_by_record":
            # The expected string per record glob (stage-7 review lead U4-3): exactly one entry's globs name the
            # record and the value equals its `equals`; a record no entry names, or two name, holds nothing.
            hits = [e for e in expect["values"] if any(fnmatch.fnmatch(record_name or "", g) for g in e["records"])]
            return len(hits) == 1 and isinstance(value, str) and value == hits[0]["equals"]
        raise SystemExit(f"unknown new_value type {kind}")
    if "equals" in expect:
        return same(value, expect["equals"])
    if "equals_path" in expect:
        found, other = get_path(values, expect["equals_path"])
        return found and same(value, other)
    raise SystemExit(f"unknown new_value expectation {expect}")


def receipt_field_status(decl, a, b, record_name=None):
    """matched when the field's presence changes as declared in every receipt of the consumer on each side
    and the declared value expectation holds; unmet when the record applies and the change is not there."""
    sides = {}
    for name, record in (("old", a), ("new", b)):
        receipts = [r for r in record.get("receipts", []) if r["consumer"] == decl["consumer"]]
        if not receipts:
            return "unmet", f"no {decl['consumer']} receipt on the {name} side"
        presence = [get_path(r["values"], decl["path"])[0] for r in receipts]
        want = decl[name] == "present"
        if not all(p == want for p in presence):
            return "unmet", f"{decl['consumer']} {'/'.join(decl['path'])} not {decl[name]} in every {name} receipt"
        if name == "new" and want:
            for r in receipts:
                found, value = get_path(r["values"], decl["path"])
                if not value_expectation_holds(decl.get("new_value"), value, r["values"], record_name):
                    return "unmet", f"new value {value!r} does not satisfy {decl.get('new_value')}"
        sides[name] = receipts
    return "matched", None


def receipt_consumer_status(decl, a, b):
    present = {name: any(r["consumer"] == decl["consumer"] for r in record.get("receipts", []))
               for name, record in (("old", a), ("new", b))}
    for name in ("old", "new"):
        if present[name] != (decl[name] == "present"):
            return "unmet", f"{decl['consumer']} {'present' if present[name] else 'absent'} on the {name} side"
    return "matched", None


def output_key_status(decl, a, b):
    for name, record in (("old", a), ("new", b)):
        for i, window in enumerate([record, *record.get("controls", ())]):
            outputs = window.get("outputs")
            if i and not isinstance(outputs, dict):
                continue  # No prediction about an unrecorded window.
            has = isinstance(outputs, dict) and decl["key"] in outputs
            if has != (decl[name] == "present"):
                where = f" control {i}" if i else ""
                return "unmet", f"outputs key {decl['key']} {'present' if has else 'absent'} on the {name} side{where}"
    return "matched", None


def normalize_text(text, normalizers):
    for n in normalizers:
        text = re.sub(n["pattern"], n["repl"], text)
    return text


# ------------------------------------------------------------------- receipts

def canonical_receipt(consumer, backend, values, drops=()):
    """One receipt as a sortable string, after the declared volatile fields and the declared drops."""
    kept = dict(values)
    for (name, field), (treatment, _) in VOLATILE_RECEIPT_FIELDS.items():
        if name == consumer and field in kept:
            if treatment == "drop":
                del kept[field]
            else:
                kept[field] = os.path.basename(str(kept[field]))
    for path in drops:
        kept = drop_path(kept, path)
    return json.dumps({"backend": backend, "values": kept}, sort_keys=True)


def records(root, identities=None):
    # A final omitted repeat leaves no gap in the repeat IDs. Only the
    # environment can distinguish it from a deliberately shorter run.
    if identities is None:
        identities = environments(root)
    counts = {r["rank"]: int(r["config"]["repeats"]) for r in identities
              if r.get("config") and "repeats" in r["config"]}
    result = {}
    for path in Path(root).glob("*.toml"):
        value = tomllib.loads(path.read_text())
        if "initial_hashes" in value or "final_hashes" in value or {"initial_state", "final_state"} <= value.keys():
            rank = re.search(r"_rank([0-9]+)$", path.stem)
            expected = counts.get(int(rank[1])) if rank else None
            if expected is not None and len(value.get("controls", ())) != expected:
                raise ValueError(f"{path.name}: expected {expected} repeat controls")
            result[path.name] = (path, value)
    return result


def arrays(path, precision):
    return _decode_arrays(path.read_bytes(), precision)


def _decode_arrays(data, precision, local_n=None):
    """Decode six length-prefixed vectors, checking each header before unpacking."""
    if precision not in ("Float32", "Float64"):
        raise ValueError(f"unsupported coordinate precision {precision!r}")
    code, width = ("f", 4) if precision == "Float32" else ("d", 8)
    cursor = 0
    result = []
    for component in range(1, 7):
        if cursor + 8 > len(data):
            raise ValueError(f"missing coordinate length for component {component}")
        n = struct.unpack_from("<q", data, cursor)[0]
        cursor += 8
        if local_n is not None and n != local_n:
            raise ValueError(f"coordinate {component} has length {n}, expected local_n={local_n}")
        if n < 0 or cursor + n * width > len(data):
            raise ValueError(f"invalid coordinate payload for component {component}")
        result.append(struct.unpack_from(f"<{n}{code}", data, cursor))
        cursor += n * width
    if cursor != len(data):
        raise ValueError("trailing coordinate data")
    return result


def compare_coordinates(inputs):
    """Return coordinate rows and file digests for the named (path, record) inputs.

    ARCHIVE supplies a floor only. Its vectors must describe its own local
    particles, but the distance is always between OLD and NEW.
    """
    try:
        counts = [beam_count(record) for _, record in inputs.values()]
        matching = len(set(counts)) == 1
    except ValueError:
        matching = False
    if not matching:
        beams = [len(record.get("final_hashes", ())) for _, record in inputs.values()]
        return [{"stage": "all", "exact": False, "beams": beams}], {}

    rows, files = [], {}
    stem = inputs["old"][0].stem
    for stage in ("initial", "final"):
        for i in range(counts[0]):
            filename = f"{stem}_{stage}_{i+1}.bin"
            hashes = files[filename] = {}
            decoded, invalid = {}, {}
            for side, (path, record) in inputs.items():
                try:
                    data = path.with_name(filename).read_bytes()
                    hashes[side] = sha256(data)
                    if hashes[side] != record[stage + "_hashes"][i]:
                        raise ValueError("coordinate bytes differ from the record's hash")
                    state = record[stage + "_state"][i]
                    local_n = state.get("local_n") if isinstance(state, dict) else None
                    if type(local_n) is not int or local_n < 0:
                        raise ValueError(f"invalid coordinate count local_n={local_n!r}")
                    decoded[side] = _decode_arrays(data, record["precision"], local_n)
                except FileNotFoundError:
                    invalid[side] = f"missing coordinate file {filename}"
                except ValueError as exc:
                    invalid[side] = str(exc)
            row = {"stage": stage, "beam": i+1}
            if not invalid and len(decoded["old"][0]) != len(decoded["new"][0]):
                invalid["pair"] = "different local_n across coordinate files"
            if invalid:
                row.update(exact=False, invalid=invalid)
            else:
                row.update(exact=hashes["old"] == hashes["new"],
                           max_abs_difference=difference(decoded["old"], decoded["new"]))
            rows.append(row)
    return rows, files


def physical(value, scale_drops=None, excluded_outputs=()):
    """Project scales and each saved observation window after declared drops."""
    result = {key: value[key] for key in ("case", "precision", "output", "turns", "next_turn", "initial_state", "final_state", "losses")}
    outputs = value.get("outputs")
    if isinstance(outputs, dict):
        result["outputs"] = physics_outputs(value, excluded_outputs)
        # Pair like windows across runs. The split suffix is not a second
        # full series and never enters the whole-window device floor.
        result["control_outputs"] = [
            {"repeat": c.get("repeat"), "split": c.get("split"), "next_turn": c.get("next_turn"),
             "outputs": physics_outputs(c, excluded_outputs)}
            for c in value.get("controls", ()) if isinstance(c.get("outputs"), dict)
        ]
    scales = []
    for r in value["receipts"]:
        if r["consumer"] in PHYSICS_SCALE_CONSUMERS:
            kept = r["values"]
            for path in (scale_drops or {}).get(r["consumer"], []):
                kept = drop_path(kept, path)
            scales.append(kept)
    result["scales"] = scales
    return result


def difference(left, right):
    maximum = 0.0
    for a, b in zip(left, right, strict=True):
        for x, y in zip(a, b, strict=True):
            if x == y or (math.isnan(x) and math.isnan(y)):
                continue
            if not math.isfinite(x) or not math.isfinite(y):
                return math.inf
            maximum = max(maximum, abs(x - y))
    return maximum


def receipts_by_consumer(value, drops=None):
    result = collections.defaultdict(collections.Counter)
    for r in value.get("receipts", []):
        result[r["consumer"]][canonical_receipt(r["consumer"], r.get("backend"), r["values"],
                                                (drops or {}).get(r["consumer"], ()))] += 1
    return result


def configuration(a, b, decls=(), limit=6):
    """Every receipt of the two records; one row per consumer whose multiset differs after the declared
    transforms; the consumer-level declarations that explained a difference are listed as attributed."""
    drops = collections.defaultdict(list)
    for d in decls:
        if d["kind"] == "receipt_field":
            drops[d["consumer"]].append(d["path"])
    consumer_decls = {d["consumer"]: d for d in decls if d["kind"] == "receipt_consumer"}
    count_decls = {d["consumer"]: d for d in decls if d["kind"] == "receipt_count"}
    left, right = receipts_by_consumer(a, drops), receipts_by_consumer(b, drops)
    rows, attributed = [], []
    for consumer in sorted(set(left) | set(right)):
        x, y = left.get(consumer, collections.Counter()), right.get(consumer, collections.Counter())
        if x == y:
            continue
        if consumer in consumer_decls:
            d = consumer_decls[consumer]
            if (bool(x) == (d["old"] == "present")) and (bool(y) == (d["new"] == "present")):
                attributed.append({"declaration": d["id"], "consumer": consumer,
                                   "old_receipts": sum(x.values()), "new_receipts": sum(y.values())})
                continue
        if consumer in count_decls and set(x) == set(y):
            d = count_decls[consumer]
            nx, ny = sum(x.values()), sum(y.values())
            if (d["direction"] == "fewer_in_new" and ny < nx) or (d["direction"] == "more_in_new" and ny > nx):
                attributed.append({"declaration": d["id"], "consumer": consumer, "old_receipts": nx, "new_receipts": ny})
                continue
        only_old, only_new = x - y, y - x
        rows.append({"consumer": consumer, "old_receipts": sum(x.values()), "new_receipts": sum(y.values()),
                     "only_in_old": sum(only_old.values()), "only_in_new": sum(only_new.values()),
                     "examples_only_in_old": [{"count": n, **json.loads(k)} for k, n in sorted(only_old.items())[:limit]],
                     "examples_only_in_new": [{"count": n, **json.loads(k)} for k, n in sorted(only_new.items())[:limit]]})
    compared = sum(sum(c.values()) for c in left.values()), sum(sum(c.values()) for c in right.values())
    return {"equal": not rows, "receipts_compared": {"old": compared[0], "new": compared[1]},
            "consumers_compared": len(set(left) | set(right)), "differences": rows, "attributed": attributed}


def compiled(old, new, stem, normalizers=()):
    """The compiled-operation projection, byte for byte, or equal after the declared normalizations."""
    paths = Path(old) / f"{stem}_compiled.txt", Path(new) / f"{stem}_compiled.txt"
    a, b = (p.read_bytes() if p.is_file() else None for p in paths)
    row = {"old_sha256": sha256(a), "new_sha256": sha256(b)}
    if a is None and b is None:
        return {**row, "status": "absent_on_both", "equal": True, "raw_equal": True}
    if a is None or b is None:
        return {**row, "status": "missing_on_one_side", "equal": False, "raw_equal": False,
                "missing_in": "old" if a is None else "new"}
    if a == b:
        return {**row, "status": "exact", "equal": True, "raw_equal": True}
    if normalizers and normalize_text(a.decode(), normalizers) == normalize_text(b.decode(), normalizers):
        return {**row, "status": "exact_after_declarations", "equal": True, "raw_equal": False,
                "old_bytes": len(a), "new_bytes": len(b)}
    offset = next((i for i, (x, y) in enumerate(zip(a, b)) if x != y), min(len(a), len(b)))
    return {**row, "status": "different", "equal": False, "raw_equal": False, "old_bytes": len(a), "new_bytes": len(b),
            "first_differing_byte": offset}


def environments(root):
    """Each root's identity, from every environment_rank*.toml it holds."""
    rows = []
    for path in sorted(Path(root).glob("environment_rank*.toml")):
        data = path.read_bytes()
        value = tomllib.loads(data.decode())
        rows.append({"file": path.name, "sha256": sha256(data), **{k: value.get(k) for k in IDENTITY_KEYS}})
    return rows


# --------------------------------------------------------------- device floors

def beam_count(value):
    """Both stages must enumerate every beam, even on two identically damaged records."""
    n = len(value["initial_state"])
    fields = ("initial_hashes", "final_hashes", "final_state", "losses")
    if n != (1 if value["case"].startswith("ws_") else 2) or any(len(value.get(k, ())) != n for k in fields):
        raise ValueError("incomplete initial or final beam coverage")
    return n


def control_floor(value):
    """All controls, including split executions, measure the endpoint."""
    differences = []
    n = len(value["final_hashes"])
    if not value.get("controls"):
        raise ValueError("missing repeat controls")
    for i, c in enumerate(value["controls"], 1):
        if "case" in value:
            # The writer alternates split and whole windows for runs longer than one turn.
            if (c.get("repeat") != i or c.get("split") is not (i % 2 == 1 and value["turns"] > 1)
                    or c.get("next_turn") != value["next_turn"] or len(c.get("digests", ())) != n
                    or c.get("initial_digests", value["initial_hashes"]) != value["initial_hashes"]):
                raise ValueError(f"control {i}: incomplete beam or window coverage")
        ds = c.get("differences", ())
        if len(ds) != n or not all(type(d) in (int, float) and math.isfinite(d) and d >= 0 for d in ds):
            raise ValueError(f"control {i}: incomplete or invalid endpoint differences")
        differences.extend(ds)
    return max(differences, default=0.0)


def leaves(node, prefix=""):
    """{path: [floats]} over the numeric content of nested outputs (dicts and lists)."""
    result = {}
    if isinstance(node, dict):
        for k in sorted(node):
            result.update(leaves(node[k], f"{prefix}/{k}"))
    elif isinstance(node, list):
        if node and all(isinstance(v, (int, float)) and not isinstance(v, bool) for v in node):
            result[prefix] = [float(v) for v in node]
        else:
            for i, v in enumerate(node):
                result.update(leaves(v, f"{prefix}[{i}]"))
    elif isinstance(node, (int, float)) and not isinstance(node, bool):
        result[prefix] = [float(node)]
    return result


def physics_outputs(value, excluded_outputs=()):
    outputs = value.get("outputs")
    if not isinstance(outputs, dict):
        return {}
    return {k: v for k, v in outputs.items() if k not in NON_PHYSICS_OUTPUTS and k not in excluded_outputs}


def series_difference(x, y):
    if len(x) != len(y):
        return math.inf
    return max((0.0 if (a == b or (math.isnan(a) and math.isnan(b))) else
                (math.inf if not (math.isfinite(a) and math.isfinite(b)) else abs(a - b))) for a, b in zip(x, y)) if x else 0.0


# MomentObserver(orders=1:2) on the fixture's six phase coordinates.
MOMENT_KEYS = {"m" + "".join(str(term.count(i)) for i in range(6))
               for order in (1, 2) for term in itertools.combinations_with_replacement(range(6), order)}


def check_observers(outputs, turns, beams, start):
    """The preservation fixture records every turn, including the retained split suffix."""
    expected = list(range(start, turns))
    moments = outputs.get("moments", {})
    if set(moments) != {f"beam{i+1}" for i in range(beams)}:
        raise ValueError("incomplete moment beam coverage")
    # Early weak-strong archives named the single collision strong_beam_1.
    lum = outputs.get("luminosity", {})
    if set(lum) != {"ip"} and not (beams == 1 and set(lum) == {"strong_beam_1"}):
        raise ValueError("incomplete luminosity coverage")
    for name, group in [*moments.items(), *lum.items()]:
        if group.get("turn") != expected:
            raise ValueError(f"{name}: wrong observer turns")
        columns = ["value"] if name in lum else [k for k in group if k.startswith("m") and k[1:].isdigit()]
        if name in moments and set(columns) != MOMENT_KEYS:
            raise ValueError(f"{name}: incomplete moment columns")
        for k in columns:
            xs = group.get(k)
            if (not isinstance(xs, list) or len(xs) != len(expected)
                    or not all(type(x) in (float, int) and math.isfinite(x) for x in xs)):
                raise ValueError(f"{name}/{k}: incomplete or nonfinite observer series")


# Frozen by docs/history/todo_migration_format_2027_01_01_evidence/writers.py.
# The driver can run against an older project. Its own bytes date the
# repeat-output change, independently of the project's artifact format.
WRITER_DATA = (Path(__file__).resolve().parent / "reference/api_migration_writers.json").read_bytes()
WRITERS = json.loads(WRITER_DATA)


def control_producer(name, record, identities):
    """Match the rank-zero writer to the run before granting the legacy exception."""
    if not isinstance(record.get("outputs"), dict):
        return None  # Bare runs and other ranks save no observations.
    filename = "environment_rank0.toml"
    roots = [r for r in identities if r["rank"] == 0 or r["file"] == filename]
    if len(roots) != 1 or name != f'{record["case"]}_{record["precision"]}_artifact_rank0.toml':
        return "unavailable"
    env, = roots
    cfg, digest = env["config"], env["driver_sha256"]
    if (env["file"] != filename or type(env["rank"]) is not int or env["rank"] != 0
            or not isinstance(digest, str) or not isinstance(cfg, dict)
            or cfg.get("mode") != "numerics" or cfg.get("case") not in ("all", record["case"])
            or cfg.get("route", "explicit") != record.get("route", "explicit")
            or cfg.get("precision") not in ("both", record["precision"].removeprefix("Float"))):
        return "unavailable"
    # The driver stores the original request strings, including any leading zeros.
    try:
        turns, repeats, particles = (int(cfg[key], 10) for key in ("turns", "repeats", "n"))
    except (KeyError, TypeError, ValueError):
        return "unavailable"
    if (turns != record["turns"] or repeats != len(record.get("controls", ()))
            or not record["initial_state"] or particles != record["initial_state"][0].get("global_n")):
        return "unavailable"
    return WRITERS.get(digest, "unavailable")


def control_artifacts(value, producer="unavailable"):
    """Return controls with artifacts, allowing an output-free legacy set."""
    controls = value.get("controls", [])
    recorded = isinstance(value.get("outputs"), dict)
    if not recorded and value.get("output") and (value.get("outputs") != "nothing" or any(
            r["consumer"] == "run_artifact_output" and r["values"].get("execution") != "nothing"
            for r in value.get("receipts", []))):
        raise ValueError("missing run artifact")
    if not any("outputs" in c for c in controls):
        if recorded:
            if "turn_values" in value["outputs"] or producer == "stage_7_or_later":
                raise ValueError("missing control artifacts")
            if producer != "pre_stage_7":
                raise ValueError("missing control artifacts: writer provenance unavailable")
            if not controls:
                raise ValueError("missing repeat controls")
        return ()
    for i, c in enumerate(controls, 1):
        if isinstance(c.get("outputs"), dict) != recorded:
            raise ValueError(f"control {i}: missing or unexpected artifact")
    return controls if recorded else ()


def output_floors(value, excluded_outputs=(), *, producer="unavailable"):
    """Validate every retained series. Only whole controls feed output floors."""
    controls = control_artifacts(value, producer)
    if isinstance(value.get("outputs"), dict) and "turns" in value:
        check_observers(value["outputs"], value["turns"], len(value["initial_hashes"]), 0)
    if not controls:
        return None
    run = leaves(physics_outputs(value, excluded_outputs))
    whole = []
    for i, c in enumerate(controls, 1):
        split = c.get("split", False)
        if "turns" in value:
            check_observers(c["outputs"], value["turns"], len(value["initial_hashes"]), int(split))
        if split:
            continue
        control = leaves(physics_outputs(c, excluded_outputs))
        if control.keys() != run.keys():
            raise ValueError(f"control {i}: different output series {sorted(control.keys() ^ run.keys())}")
        for path, x in run.items():
            y = control[path]
            if len(x) != len(y) or not all(map(math.isfinite, x)) or not all(map(math.isfinite, y)):
                raise ValueError(f"control {i}: incomplete or nonfinite series {path}")
        whole.append(control)
    if not whole:
        return None
    floors = {}
    for path, x in run.items():
        floor = max(series_difference(x, c[path]) for c in whole)
        if not math.isfinite(floor):
            raise ValueError(f"nonfinite output distance {path}")
        floors[path] = floor
    return floors


def device_judgement(a, b, archive_value, coordinates, before_physics, after_physics, factor, excluded_outputs,
                     *, producers=None):
    """Ruling 48: the partition by control floors and the per-record verdict."""
    n = beam_count(a)
    if beam_count(b) != n or (archive_value is not None and beam_count(archive_value) != n):
        raise ValueError("different beam counts")
    expected = {(stage, i+1) for stage in ("initial", "final") for i in range(n)}
    if len(coordinates) != len(expected) or {(c["stage"], c.get("beam")) for c in coordinates} != expected:
        raise ValueError("incomplete or duplicate coordinate comparisons")
    for c in coordinates:
        if "invalid" in c:
            detail = ", ".join(f"{side}: {reason}" for side, reason in c["invalid"].items())
            raise ValueError(f"{c['stage']} beam {c['beam']}: {detail}")
    # Validate both records even for exact endpoints and a zero control floor.
    producers = producers or {}
    old_floors = output_floors(a, excluded_outputs, producer=producers.get("old"))
    new_floors = output_floors(b, excluded_outputs, producer=producers.get("new"))
    if archive_value is not None and archive_value is not a and archive_value is not b:
        output_floors(archive_value, excluded_outputs, producer=producers.get("archive"))
    floors = {"archive": control_floor(archive_value) if archive_value is not None else None,
              "old": control_floor(a), "new": control_floor(b)}
    f_r = max(v for v in floors.values() if v is not None)
    row = {"floors": floors, "archive_record": archive_value is not None, "F_r": f_r, "factor": factor}
    if f_r == 0.0:
        row["class"] = "deterministic"
        row["accepted"] = same(before_physics, after_physics) and all(c["exact"] for c in coordinates)
        return row
    row["class"] = "non_deterministic"
    exact_parts = {k: same(before_physics.get(k), after_physics.get(k))
                   for k in ("case", "precision", "output", "turns", "next_turn", "initial_state", "final_state", "losses", "scales")}
    initial_exact = all(c["exact"] for c in coordinates if c["stage"] == "initial")
    finals = [c for c in coordinates if c["stage"] == "final"]
    final_diff = max(c["max_abs_difference"] for c in finals)
    coordinate_ok = final_diff <= factor * f_r
    old_leaves, new_leaves = leaves(physics_outputs(a, excluded_outputs)), leaves(physics_outputs(b, excluded_outputs))
    outputs = []
    outputs_ok = old_leaves.keys() == new_leaves.keys()
    for path in sorted(old_leaves.keys() | new_leaves.keys()):
        d = series_difference(old_leaves.get(path, []), new_leaves.get(path, []))
        fo = None if old_floors is None else old_floors.get(path)
        fn = None if new_floors is None else new_floors.get(path)
        floor = max(v for v in (fo, fn, 0.0) if v is not None)
        accepted = d == 0.0 or (floor > 0.0 and d <= factor * floor)
        outputs_ok = outputs_ok and accepted
        if d > 0.0 or (fo or 0.0) > 0.0 or (fn or 0.0) > 0.0:
            outputs.append({"path": path, "max_abs_difference": d, "floor_old": fo, "floor_new": fn,
                            "ratio": (d / floor if floor > 0.0 else (0.0 if d == 0.0 else math.inf)), "accepted": accepted})
    row.update({"exact_parts": exact_parts, "initial_exact": initial_exact,
                "final_max_abs_difference": final_diff, "final_ratio": final_diff / f_r, "final_accepted": coordinate_ok,
                "outputs": outputs, "outputs_accepted": outputs_ok,
                "output_floors_recorded": {"old": old_floors is not None, "new": new_floors is not None}})
    row["accepted"] = all(exact_parts.values()) and initial_exact and coordinate_ok and outputs_ok
    return row


# -------------------------------------------------------------------- compare

# Plan step 9, owner decision 17 (ii)–(iv). The prediction belongs to the
# preservation fixture, not to arbitrary artifacts or strong-strong IPs.
STEP9_OLD = {"channel": "strong_beam_1"}
STEP9_NEW = {"channel": "ip", "s": 0.125, "path": "ring1/beam1"}


def step9_record(record, name, expected):
    """Validate one CPU fixture and return a private copy in the old spelling."""
    value = copy.deepcopy(record)
    case, precision, turns = value["case"], value["precision"], value["turns"]
    if (case not in ("ws_derived", "ws_explicit") or precision not in ("Float32", "Float64")
            or name != f"{case}_{precision}_artifact_rank0.toml" or value["output"] is not True
            or type(turns) is not int or turns < 1 or value["next_turn"] != turns
            or beam_count(value) != 1 or control_floor(value) != 0):
        raise ValueError("expected a deterministic weak-strong artifact on rank 0")
    if any(set(r) != {"consumer", "backend", "values"} for r in value["receipts"]):
        raise ValueError("unexpected receipt fields")
    tracking = [r for r in value["receipts"] if r["consumer"] == "tracking_output"]
    label = expected["channel"]
    if (len(tracking) != 1 or tracking[0]["backend"] != "CPUThreadsBackend"
            or tracking[0]["values"]["channels"] != [label]):
        raise ValueError("tracking_output.channels does not identify the expected channel")
    tracking[0]["values"]["channels"] = [STEP9_OLD["channel"]]

    # append=false leaves only the second window of a split control. The
    # primary and every whole control retain all turns. A missing control
    # output (stage 0) cannot certify this later, stage-7 record format.
    for i, item in enumerate([value, *value["controls"]]):
        if i and (item["initial_digests"] != value["initial_hashes"] or item["digests"] != value["final_hashes"]):
            raise ValueError(f"window {i}: wrong control endpoint")
        start = int(i > 0 and item["split"])
        out = item.get("outputs")
        if not isinstance(out, dict):
            raise ValueError(f"window {i}: missing artifact")
        check_observers(out, turns, 1, start)
        lum, probe = out["luminosity"], out["moments"]["beam1"]
        if set(lum) != {label} or not same(probe.get("s"), STEP9_NEW["s"]):
            raise ValueError(f"window {i}: wrong channel or existing probe position")
        channel = lum.pop(label)
        if expected == STEP9_NEW:
            if not same(channel.pop("s", None), expected["s"]) or probe.pop("path", None) != expected["path"]:
                raise ValueError(f"window {i}: wrong channel position or probe path")
        if set(channel) != {"turn", "value"} or set(probe) != MOMENT_KEYS | {"turn", "attrs", "s"}:
            raise ValueError(f"window {i}: unexpected observer fields")
        if (not same(channel["turn"], list(range(start, turns)))
                or not same(probe["turn"], list(map(float, range(start, turns))))):
            raise ValueError(f"window {i}: wrong observer turn type")
        lum[STEP9_OLD["channel"]] = channel
        # Keep even the execution ledger except for its measured wall clock.
        elapsed = out["execution"].pop("elapsed")
        if (not isinstance(elapsed, list) or len(elapsed) != 1 or type(elapsed[0]) is not float
                or not math.isfinite(elapsed[0]) or elapsed[0] < 0):
            raise ValueError(f"window {i}: invalid execution time")
    return value


def step9_pair(a, b, name):
    """Return matched records only when every other field also agrees."""
    left = step9_record(a, name, STEP9_OLD)
    right = step9_record(b, name, STEP9_NEW)
    # Preserve the usual multiset ordering and path rules for receipts.
    config = configuration(left, right)
    changes = [d["consumer"] for d in config["differences"]]
    for key in sorted((left.keys() | right.keys()) - {"receipts"}):
        if key not in left or key not in right or not same(left[key], right[key]):
            changes.append(key)
    if changes:
        raise ValueError("undeclared changes in " + ", ".join(changes))
    return left, right


def compare(old, new, decls=(), device=None, factor=2.0):
    roots = {"old": old, "new": new}
    if device:
        roots["archive"] = device
    identities = {side: environments(path) for side, path in roots.items()}
    before, after = records(old, identities["old"]), records(new, identities["new"])
    archive = records(device, identities["archive"]) if device else {}
    missing, extra = sorted(before.keys() - after.keys()), sorted(after.keys() - before.keys())
    rows = []
    statuses = collections.defaultdict(list)       # declaration id -> [(record, status, detail)]
    for name in sorted(before.keys() & after.keys()):
        a_path, a = before[name]
        _, b = after[name]
        record_decls = [d for d in decls if applies(d, name)]
        sources = {"old": before[name], "new": after[name]}
        if name in archive:
            sources["archive"] = archive[name]
        coordinates, files = compare_coordinates(sources)
        files[name] = {side: sha256(path.read_bytes()) for side, (path, _) in sources.items()}
        # The declarations of this record: their statuses, and the transforms they allow.
        declared = []
        output_keys = [d["key"] for d in record_decls if d["kind"] == "output_key"]
        if len(set(output_keys)) != len(output_keys):
            raise ValueError(f"{name}: multiple declarations for the same output key")
        step9 = None
        for d in record_decls:
            if d["kind"] == "receipt_field":
                status, detail = receipt_field_status(d, a, b, name)
            elif d["kind"] == "receipt_consumer":
                status, detail = receipt_consumer_status(d, a, b)
            elif d["kind"] == "output_key":
                status, detail = output_key_status(d, a, b)
            elif d["kind"] == "weak_strong_artifact":
                if len(record_decls) != 1 or device is not None:
                    raise ValueError(f"{name}: weak_strong_artifact requires an exclusive exact comparison")
                try:
                    a, b = step9_pair(a, b, name)
                except (KeyError, TypeError, ValueError) as exc:
                    status, detail = "unmet", str(exc)
                else:
                    status, detail = "matched", None
                    step9 = d["id"]
            else:
                status, detail = "pending", None
            declared.append({"id": d["id"], "kind": d["kind"], "status": status, "detail": detail})
        # A declaration whose expectation does not hold in this record relaxes nothing here.
        active = [d for d, s in zip(record_decls, declared) if s["status"] in ("matched", "pending")]
        scale_drops = collections.defaultdict(list)
        for d in active:
            if d["kind"] == "receipt_field" and d["consumer"] in PHYSICS_SCALE_CONSUMERS:
                scale_drops[d["consumer"]].append(d["path"])
        excluded_outputs = tuple(d["key"] for d in active if d["kind"] == "output_key")
        normalizers = [n for d in active if d["kind"] == "compiled_text" for n in d["normalize"]]
        before_physics, after_physics = physical(a, scale_drops, excluded_outputs), physical(b, scale_drops, excluded_outputs)
        physics_equal = same(before_physics, after_physics)
        projection = compiled(old, new, a_path.stem, normalizers)
        if step9 is not None and projection["status"] == "absent_on_both":
            raise ValueError(f"{name}: weak_strong_artifact needs both compiled projections")
        for s, d in zip(declared, record_decls):
            if d["kind"] == "compiled_text":
                s["status"] = "matched" if (not projection["raw_equal"] and projection["equal"]) else "unmet"
                s["detail"] = None if s["status"] == "matched" else f"compiled projection {projection['status']}"
        if projection["status"] != "absent_on_both":
            files[f"{a_path.stem}_compiled.txt"] = {"old": projection["old_sha256"], "new": projection["new_sha256"]}
        receipts = configuration(a, b, active)
        if step9 is not None:
            receipts["attributed"].append({"declaration": step9, "consumer": "tracking_output",
                                           "old_receipts": 1, "new_receipts": 1})
        attributed_ids = {r["declaration"] for r in receipts["attributed"]}
        for s, d in zip(declared, record_decls):
            if d["kind"] in ("receipt_count",):
                s["status"] = "matched" if d["id"] in attributed_ids else "unmet"
                s["detail"] = None if s["status"] == "matched" else "the receipt set or count did not move as declared"
            if d["kind"] == "receipt_consumer" and s["status"] == "matched" and d["id"] not in attributed_ids:
                s["status"], s["detail"] = "unmet", "the consumer's receipts did not differ as a whole"
        for s in declared:
            statuses[s["id"]].append((name, s["status"], s["detail"]))
        physics_exact = physics_equal and projection["equal"] and all(r["exact"] for r in coordinates)
        row = {"case": name, "files": files, "coordinates": coordinates,
               "control_output_counts": {side: len(v["control_outputs"]) if "control_outputs" in v else None
                                         for side, v in (("old", before_physics), ("new", after_physics))},
               "physical_and_observable_values_equal": physics_equal,
               "physics_differences": sorted(k for k in before_physics.keys() | after_physics.keys()
                                             if not same(before_physics.get(k), after_physics.get(k))),
               "compiled": projection, "configuration": receipts, "declarations": declared,
               "physics_exact": physics_exact}
        inputs = {"old": a, "new": b}
        if name in archive:
            inputs["archive"] = archive[name][1]
        producers = row["control_output_provenance"] = {}
        for side, record in inputs.items():
            producers[side] = control_producer(name, record, identities[side])
            try:
                control_artifacts(record, producers[side])
            except ValueError as exc:
                row.setdefault("invalid_artifacts", {})[side] = str(exc)
                row["physics_exact"] = physics_exact = False
        if device is not None:
            try:
                if "invalid_artifacts" in row:
                    raise ValueError(", ".join(f"{side}: {error}" for side, error in row["invalid_artifacts"].items()))
                judgement = device_judgement(a, b, inputs.get("archive"), coordinates,
                                             before_physics, after_physics, factor, excluded_outputs,
                                             producers=producers)
            except ValueError as exc:
                judgement = {"class": "invalid", "accepted": False, "reason": str(exc)}
                row["physics_exact"] = physics_exact = False
            judgement["accepted"] = judgement["accepted"] and projection["equal"]
            row["device_rule"] = judgement
            row["physics_accepted"] = judgement["accepted"]
        else:
            row["physics_accepted"] = physics_exact
        row["exact"] = (physics_exact and receipts["equal"] and not receipts["attributed"] and projection["raw_equal"]
                        and not any(s["status"] == "matched" for s in declared))
        rows.append(row)
    physics_exact = bool(before) and not missing and not extra and all(r["physics_exact"] for r in rows)
    physics_accepted = bool(before) and not missing and not extra and all(r["physics_accepted"] for r in rows)
    configuration_exact = all(r["configuration"]["equal"] for r in rows)
    raw_exact = all(r["exact"] for r in rows) and physics_exact
    declaration_rows = []
    for d in decls:
        found = statuses.get(d["id"], [])
        declaration_rows.append({"id": d["id"], "kind": d["kind"], "source": d["source"], "reason": d["reason"],
                                 "applicable_records": len(found),
                                 "matched_records": sorted(n for n, s, _ in found if s == "matched"),
                                 "unmet_records": [{"record": n, "detail": t} for n, s, t in found if s != "matched"]})
    unmet = sum(len(r["unmet_records"]) for r in declaration_rows)
    no_applicable = [r["id"] for r in declaration_rows if r["applicable_records"] == 0]
    physics_status = ("exact" if physics_exact else
                      "within_device_floors" if physics_accepted and device is not None else "different")
    configuration_status = ("exact" if configuration_exact and not any(r["configuration"]["attributed"] for r in rows) else
                            "exact_after_declarations" if configuration_exact else "different")
    status = ("exact" if raw_exact and configuration_status == "exact" else
              "different" if not (physics_accepted and configuration_exact) else
              "within_device_floors" if physics_status == "within_device_floors" else "exact_after_declarations")
    return {"status": status, "physics_status": physics_status, "configuration_status": configuration_status,
            "environments": identities,
            "declarations_status": ("none" if not decls else "unmet" if unmet or no_applicable else "met"),
            "declarations_unmet": unmet, "declarations_without_applicable_records": no_applicable,
            "declarations": declaration_rows,
            "missing": missing, "extra": extra, "empty": not before, "records_compared": len(rows),
            "compiled_absent_on_both": sum(r["compiled"]["status"] == "absent_on_both" for r in rows),
            "device_classes": (collections.Counter(r["device_rule"]["class"] for r in rows) if device is not None else None),
            "cases": rows}


def timings(root):
    result = {}
    for path in Path(root).glob("performance_*.toml"):
        value = tomllib.loads(path.read_text())
        rows = value["rows"]
        seconds = [r["seconds"] / value["turns"] for r in rows]
        result[path.name] = {"repeats": len(rows), "seconds_per_turn": seconds,
            "median_seconds_per_turn": statistics.median(seconds),
            "min_seconds_per_turn": min(seconds), "max_seconds_per_turn": max(seconds),
            "bytes_per_turn": [r["bytes"] / value["turns"] for r in rows],
            "cache_bytes": [r["cache_bytes"] for r in rows],
            "all_warm_digests_equal": all(r["digests"] == rows[0]["digests"] for r in rows),
            "construction": value["construction"], "compile_and_bind": value["compile_and_bind"],
            "first_execution_after_bind": value["first_execution_after_bind"]}
    return result


def self_controls():
    """Each comparison this tool makes must be able to fail; checked on every run."""
    assert not same({"turn": 3}, {"turn": 4})
    assert not same({"luminosity": [1.0]}, {"luminosity": [math.nextafter(1.0, 2.0)]})
    assert difference([(1.0,)], [(math.nextafter(1.0, 2.0),)]) > 0.0
    def workers(n):
        return {"receipts": [{"consumer": "cpu_logical_workers", "backend": "CPUThreadsBackend",
                              "values": {"workers": n, "pool_threads": 4}}]}
    assert configuration(workers(4), workers(4))["equal"]
    assert not configuration(workers(4), workers(2))["equal"]
    assert not configuration(workers(4), {"receipts": workers(4)["receipts"] * 2})["equal"]
    def artifact(path):
        return canonical_receipt("run_artifact_output", "CPUThreadsBackend", {"artifact": path, "continued": False})
    assert artifact("/a/x.h5") == artifact("/b/x.h5") and artifact("/a/x.h5") != artifact("/a/y.h5")
    def exchange(ns, messages):
        return canonical_receipt("pic_slice_exchange", "CPUThreadsBackend", {"wait_ns": ns, "messages": messages})
    assert exchange(1, 2) == exchange(5, 2) and exchange(1, 2) != exchange(1, 3)
    # Declarations: a declared field attributes the difference it names and nothing else; the same field
    # present on both sides is an unmet prediction; an undeclared difference still fails.
    def ra(values):
        return {"receipts": [{"consumer": "run_artifact_output", "backend": "CPUThreadsBackend", "values": values}]}
    machine = {"id": "t", "kind": "receipt_field", "consumer": "run_artifact_output", "path": ["machine"],
               "old": "absent", "new": "present", "new_value": {"type": "string_or_nothing"},
               "records": ["*"], "reason": "test", "source": "test"}
    a, b = ra({"append": False}), ra({"append": False, "machine": "ring1"})
    assert not configuration(a, b)["equal"] and configuration(a, b, [machine])["equal"]
    assert receipt_field_status(machine, a, b) == ("matched", None)
    assert receipt_field_status(machine, b, b)[0] == "unmet"                    # present on both: no change
    assert receipt_field_status(machine, a, ra({"append": False, "machine": 3}))[0] == "unmet"   # the wrong shape
    assert not configuration(a, ra({"append": True, "machine": "ring1"}), [machine])["equal"]   # an undeclared field
    # A value expected per record glob (stage-7 review lead U4-3): the right name matches, a wrong name, the other
    # class's name and a record no entry names are unmet.
    by_record = {**machine, "id": "t2", "new_value": {"type": "string_by_record", "values": [
        {"records": ["ws_*_artifact_rank*.toml"], "equals": "ring1"},
        {"records": ["*PoissonSolver*_artifact_rank*.toml"], "equals": "ring1+ring2"}]}}
    assert receipt_field_status(by_record, a, b, "ws_explicit_Float64_artifact_rank0.toml") == ("matched", None)
    assert receipt_field_status(by_record, a, ra({"append": False, "machine": "ring1+ring2"}),
                                "PICPoissonSolver_Float32_artifact_rank1.toml") == ("matched", None)
    assert receipt_field_status(by_record, a, b, "PICPoissonSolver_Float32_artifact_rank1.toml")[0] == "unmet"   # the other class's name
    assert receipt_field_status(by_record, a, ra({"append": False, "machine": "WRONG"}), "ws_explicit_Float64_artifact_rank0.toml")[0] == "unmet"
    assert receipt_field_status(by_record, a, b, "other_artifact_rank0.toml")[0] == "unmet"                       # no entry names it
    wrong = ra({"append": False, "machine": "WRONG"})          # as the record loop gates it: an unmet declaration relaxes nothing
    active = [by_record] if receipt_field_status(by_record, a, wrong, "ws_explicit_Float64_artifact_rank0.toml")[0] in ("matched", "pending") else []
    assert active == [] and not configuration(a, wrong, active)["equal"]
    count = {"id": "c", "kind": "receipt_count", "consumer": "knob_resolution", "direction": "fewer_in_new",
             "records": ["*"], "reason": "test", "source": "test"}
    def kr(n):
        return {"receipts": [{"consumer": "knob_resolution", "backend": "nothing", "values": {"element": "rf"}}] * n}
    assert configuration(kr(5), kr(3), [count])["attributed"] and not configuration(kr(3), kr(5), [count])["equal"]
    # The compiled-text normalizer, anchored to the declared type name with balanced braces inside it (stage-7
    # review lead U4-2): the declared insertion is equated, a `, Nothing}` of another type name is not.
    normalizer = [{"pattern": r"TurnModulated\{((?:[^{}]|\{(?:[^{}]|\{(?:[^{}]|\{[^{}]*\})*\})*\})*), Nothing\}",
                   "repl": r"TurnModulated{\1}"}, {"pattern": r", :dependence => nothing", "repl": ""}]
    assert normalize_text("TurnModulated{A, B, Nothing}, :dependence => nothing", normalizer) == "TurnModulated{A, B}"
    assert normalize_text("TurnModulated{A{B{C, Nothing}}, Tuple{Nothing, Nothing}, Nothing}", normalizer) == \
        "TurnModulated{A{B{C, Nothing}}, Tuple{Nothing, Nothing}}"
    assert normalize_text("TurnModulated{A, C}", normalizer) != normalize_text("TurnModulated{A, B}", normalizer)
    assert normalize_text("Tuple{Nothing, Nothing}", normalizer) == "Tuple{Nothing, Nothing}"            # another name: untouched
    assert normalize_text("Foo{X, Nothing}", normalizer) != normalize_text("Foo{X}", normalizer)        # ... and still a difference
    assert normalize_text("Foo{X, Nothing}", [{"pattern": r", Nothing\}", "repl": "}"}]) == "Foo{X}"   # the unanchored form's over-reach, the shape load_declarations refuses
    # Device floors: the partition and the bound.
    def rec(controls, final):
        return {"controls": controls, "outputs": {"luminosity": {"ip": {"value": final}}}}
    assert control_floor({"final_hashes": ["a", "b"], "controls": [{"differences": [0.0, 2.0e-10]}]}) == 2.0e-10
    assert output_floors(rec([{"differences": [0.0], "outputs": {"luminosity": {"ip": {"value": [1.25]}}}}], [1.0])) == {"/luminosity/ip/value": 0.25}
    legacy = rec([{"differences": [0.0]}], [1.0])
    assert output_floors(legacy, producer="pre_stage_7") is None
    # A split control's outputs feed no floor; a malformed whole control must fail.
    assert output_floors(rec([{"differences": [0.0], "split": True, "outputs": {"luminosity": {"ip": {"value": [1.25]}}}}], [1.0])) is None
    def refused(fn, *args):
        try:
            fn(*args)
        except ValueError:
            return
        raise AssertionError("incomplete comparison accepted")
    # An empty shard is valid only at its own recorded local count.
    empty = struct.pack("<q", 0) * 6
    assert _decode_arrays(empty, "Float64", 0) == [()] * 6
    refused(_decode_arrays, empty, "Float64", 1)
    refused(_decode_arrays, struct.pack("<qd", 1, 0.) * 5 + empty[:8], "Float64", 1)
    refused(output_floors, legacy)
    refused(control_artifacts, legacy, "stage_7_or_later")
    for xs in ([], [1.25, 1.0], [math.inf], [math.nan]):
        refused(output_floors, rec([{"outputs": {"luminosity": {"ip": {"value": xs}}}}], [1.0]))
    base = {"case": "ws_test", "precision": "Float64", "output": True, "turns": 1, "next_turn": 1,
            "initial_state": [{}], "final_state": [{}], "losses": [{}], "receipts": [],
            "initial_hashes": ["initial"], "final_hashes": ["final"]}
    def full(controls, lum):
        record = {**base, **rec(controls, lum)}
        for i, c in enumerate(controls, 1):
            c.update(repeat=i, split=False, next_turn=1, digests=["control"])
        for item in [record, *controls]:
            if "outputs" in item:
                item["outputs"]["luminosity"]["ip"]["turn"] = [0]
                item["outputs"]["moments"] = {"beam1": {"turn": [0], **dict.fromkeys(MOMENT_KEYS, [0.0])}}
        return record
    # The step-9 metadata change never excuses a changed probe or control.
    def weak(named):
        label = "ip" if named else "strong_beam_1"
        channel = {"turn": [0], "value": [1.0]}
        probe = {**dict.fromkeys(MOMENT_KEYS, [0.0]), "turn": [0.0], "s": 0.125, "attrs": {}}
        if named:
            channel["s"] = 0.125
            probe["path"] = "ring1/beam1"
        out = {"luminosity": {label: channel}, "moments": {"beam1": probe}, "execution": {"elapsed": [1.0]}}
        receipt = {"consumer": "tracking_output", "backend": "CPUThreadsBackend", "values": {"channels": [label]}}
        control = {"repeat": 1, "next_turn": 1, "split": False, "initial_digests": ["initial"],
                   "digests": ["final"], "differences": [0.0], "outputs": copy.deepcopy(out)}
        return dict(base, case="ws_derived", outputs=out, receipts=[receipt], controls=[control])

    name = "ws_derived_Float64_artifact_rank0.toml"
    old, new = weak(False), weak(True)
    assert same(*step9_pair(old, new, name))
    pristine = physical(weak(True))
    assert same(pristine, physical(new))
    new["controls"][0]["outputs"]["moments"]["beam1"]["m100000"] = [1.0]
    assert not same(pristine, physical(new))
    refused(step9_pair, old, new, name)
    refused(step9_pair, old, old, name)
    new = weak(True)
    new["outputs"]["luminosity"]["ip"]["value"] = [math.nextafter(1.0, 2.0)]
    refused(step9_pair, old, new, name)
    coords_ok = [{"stage": "initial", "beam": 1, "exact": True, "max_abs_difference": 0.0},
                 {"stage": "final", "beam": 1, "exact": False, "max_abs_difference": 1.9e-10}]
    valid = full([{"differences": [1e-10]}], [1.0])
    for rows in ([], coords_ok[1:], coords_ok[:1], coords_ok[:1] * 2,
                 [{"stage": "all", "exact": False}], [coords_ok[0], dict(coords_ok[1], beam=2)]):
        refused(device_judgement, valid, valid, None, rows, physical(valid), physical(valid), 2.0, ())
    j = device_judgement(full([{"differences": [1e-10], "outputs": {"luminosity": {"ip": {"value": [1.0 + 2e-9]}}}}], [1.0]),
                         full([{"differences": [0.5e-10], "outputs": {"luminosity": {"ip": {"value": [1.0 + 1e-9]}}}}], [1.0 + 3e-9]),
                         None, coords_ok, physical(full([], [1.0])), physical(full([], [1.0 + 3e-9])), 2.0, ())
    assert j["class"] == "non_deterministic" and j["F_r"] == 1e-10 and j["final_accepted"] and j["outputs_accepted"] and j["accepted"]
    legacy_pair = {"old": "pre_stage_7", "new": "pre_stage_7"}
    j2 = device_judgement(full([{"differences": [1e-10]}], [1.0]), full([{"differences": [0.5e-10]}], [1.0]), None,
                          [coords_ok[0], {**coords_ok[1], "max_abs_difference": 2.1e-10}],
                          physical(full([], [1.0])), physical(full([], [1.0])), 2.0, (), producers=legacy_pair)
    assert not j2["final_accepted"] and not j2["accepted"]
    j3 = device_judgement(full([{"differences": [0.0]}], [1.0]), full([{"differences": [0.0]}], [1.0]), None,
                          [coords_ok[0], {**coords_ok[1], "max_abs_difference": 1e-300}],
                          physical(full([], [1.0])), physical(full([], [1.0])), 2.0, (), producers=legacy_pair)
    assert j3["class"] == "deterministic" and not j3["accepted"]


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("old")
    parser.add_argument("new")
    parser.add_argument("--report-only", action="store_true")
    parser.add_argument("--allow-configuration-differences", action="store_true")
    parser.add_argument("--declare", default=None, help="the declarations (predictions) JSON file")
    parser.add_argument("--report-unmet-declarations", action="store_true",
                        help="report an unmet declaration instead of failing on it (a deliberate partial roster)")
    parser.add_argument("--device-floors", default=None, metavar="ARCHIVE",
                        help="judge non-deterministic device records by control floors; ARCHIVE holds the stage-0 arm")
    parser.add_argument("--tolerance-factor", type=float, default=2.0)
    args = parser.parse_args()
    self_controls()
    tool = Path(__file__).resolve()
    decls = load_declarations(args.declare) if args.declare else []
    try:
        report = compare(args.old, args.new, decls, args.device_floors, args.tolerance_factor)
    except ValueError as exc:
        parser.error(str(exc))
    identities = report.pop("environments")
    report["provenance"] = {
        "writer_catalogue_sha256": sha256(WRITER_DATA),
        "tool": {"path": str(tool), "sha256": sha256(tool.read_bytes())},
        "old": {"root": str(Path(args.old).resolve()), "environments": identities["old"]},
        "new": {"root": str(Path(args.new).resolve()), "environments": identities["new"]},
        "declarations": (None if not args.declare else
                         {"path": str(Path(args.declare).resolve()), "sha256": sha256(Path(args.declare).read_bytes()),
                          "count": len(decls)}),
        "device_floors": (None if not args.device_floors else
                          {"archive": str(Path(args.device_floors).resolve()), "environments": identities["archive"],
                           "tolerance_factor": args.tolerance_factor}),
        "volatile_receipt_fields": [{"consumer": c, "field": f, "treatment": t, "reason": r}
                                    for (c, f), (t, r) in sorted(VOLATILE_RECEIPT_FIELDS.items())],
        "non_physics_outputs": list(NON_PHYSICS_OUTPUTS)}
    report["old_timings"] = timings(args.old)
    report["new_timings"] = timings(args.new)
    report["report_only"] = args.report_only
    report["configuration_differences_allowed"] = args.allow_configuration_differences
    report["unmet_declarations_reported_only"] = args.report_unmet_declarations
    if args.allow_configuration_differences:
        report["relaxation"] = ("--allow-configuration-differences: configuration differences are reported, "
                                "not failed (a deliberate cross-thread comparison); physics is not relaxed")
    failed = (report["physics_status"] == "different" or report["missing"] or report["extra"] or report["empty"] or
              (report["configuration_status"] == "different" and not args.allow_configuration_differences) or
              (report["declarations_status"] == "unmet" and not args.report_unmet_declarations))
    report["exit_code"] = 0 if args.report_only or not failed else 1
    for side in ("old", "new"):
        if not report["provenance"][side]["environments"]:
            print(f"api_migration_compare: the {side} root holds no environment_rank*.toml, "
                  "so its provenance is unrecorded", file=sys.stderr)
    print(json.dumps(report, indent=2, sort_keys=True))
    return report["exit_code"]


if __name__ == "__main__":
    raise SystemExit(main())
