# Small summaries of the preservation comparator's JSON outputs (validation/api_migration_compare.py) for the
# stage-3 and stage-4 instrument arms: the verdicts, the record counts, the two trees' configurations and
# driver/manifest digests, and the per-case exactness counts. The JSONs themselves (about 114-148 kB each) stay in
# the git-ignored result/api_migration_2026_12_01/ and are regenerable by the comparator from the archives.
# Usage (Python 3, no dependencies): python3 -I summarize_comparisons.py <json>... > comparator_summaries.txt
import json, sys, collections
for path in sys.argv[1:]:
    d = json.load(open(path))
    print("==", path.split("/result/")[-1] if "/result/" in path else path)
    print("   status:", d.get("status"), " physics:", d.get("physics_status"), " configuration:", d.get("configuration_status"),
          " records_compared:", d.get("records_compared"), " missing:", len(d.get("missing", [])), " extra:", len(d.get("extra", [])),
          " exit_code:", d.get("exit_code"))
    for side in ("old", "new"):
        envs = d.get("provenance", {}).get(side, {}).get("environments", [])
        for e in envs[:1]:
            c = e.get("config", {})
            print(f"   {side}: out={c.get('out')} backend={c.get('backend')} precision={c.get('precision')} mode={c.get('mode')} "
                  f"threads={c.get('threads')} device={e.get('device')} julia={e.get('julia')} "
                  f"driver_sha256={str(e.get('driver_sha256'))[:16]} manifest_sha256={str(e.get('manifest_sha256'))[:16]}")
    counts = collections.Counter()
    for c in d.get("cases", []):
        counts[("exact" if c.get("exact") else "not exact", "physics exact" if c.get("physics_exact") else "physics differs")] += 1
    for k, v in sorted(counts.items()):
        print(f"   cases {k[0]}, {k[1]}: {v}")
