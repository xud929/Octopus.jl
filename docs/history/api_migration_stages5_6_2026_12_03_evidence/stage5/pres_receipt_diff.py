# Stage 5: read an api_migration_compare.py report (OLD = a pre-5B record set, NEW = a 5B one) and verify that its
# only configuration difference is the `machine` field the `:run_artifact_output` receipt gained (D5-3, ruling 30):
# physics exact, every differing consumer is run_artifact_output, and each new receipt minus `machine` equals an
# old one (multisets, per case). Prints one verdict line; exit 1 otherwise. Usage: pres_receipt_diff.py report.json
import json, sys, collections
r = json.load(open(sys.argv[1]))
problems, cases_with_field, receipts = [], 0, 0
if r["physics_status"] != "exact" or r["missing"] or r["extra"]:
    problems.append(f"physics_status={r['physics_status']} missing={r['missing']} extra={r['extra']}")
for case in r["cases"]:
    rows = case["configuration"]["differences"]
    if not rows:
        continue
    for row in rows:
        if row["consumer"] != "run_artifact_output":
            problems.append(f"{case['case']}: consumer {row['consumer']} differs")
            continue
        if row["only_in_old"] != row["only_in_new"] or row["only_in_old"] > 6:
            problems.append(f"{case['case']}: {row['only_in_old']} old vs {row['only_in_new']} new receipts (or more than the 6 examples)")
        def key(e, drop):
            v = dict(e["values"]); machine = v.pop("machine", "ABSENT") if drop else None
            return json.dumps({"backend": e.get("backend"), "values": v, "count": e["count"]}, sort_keys=True), machine
        old = collections.Counter(key(e, False)[0] for e in row["examples_only_in_old"])
        new_pairs = [key(e, True) for e in row["examples_only_in_new"]]
        if any(m == "ABSENT" for _, m in new_pairs) or any("machine" in e["values"] for e in row["examples_only_in_old"]):
            problems.append(f"{case['case']}: the field is not the new receipts' alone")
        if collections.Counter(k for k, _ in new_pairs) != old:
            problems.append(f"{case['case']}: the receipts differ beyond the machine field")
        cases_with_field += 1; receipts += row["only_in_new"]
print(("RECEIPT-DIFF PASS" if not problems else "RECEIPT-DIFF FAIL"),
      f"records={r['records_compared']} physics={r['physics_status']} configuration={r['configuration_status']}",
      f"records_differing_only_by_machine_field={cases_with_field} receipts={receipts}", *problems[:10], sep=" | ")
sys.exit(1 if problems else 0)
