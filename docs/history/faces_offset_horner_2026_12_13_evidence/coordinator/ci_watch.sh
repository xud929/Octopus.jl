#!/bin/sh
# Waits for a GitHub Actions run of xud929/Octopus.jl to complete (public API, no token), then prints its jobs.
# Usage: ci_watch.sh <run id> <out file>
id=$1; out=$2
while :; do
  st=$(curl -s "https://api.github.com/repos/xud929/Octopus.jl/actions/runs/$id" | python3 -I -c 'import json,sys; d=json.load(sys.stdin); print(d.get("status"), d.get("conclusion"))')
  case "$st" in completed*) break;; esac
  sleep 120
done
{ date -u; echo "run $id: $st"
  curl -s "https://api.github.com/repos/xud929/Octopus.jl/actions/runs/$id" | python3 -I -c 'import json,sys; d=json.load(sys.stdin); print(d["run_number"], d["head_sha"], d["created_at"], d["updated_at"], d["conclusion"])'
  curl -s "https://api.github.com/repos/xud929/Octopus.jl/actions/runs/$id/jobs?per_page=50" | python3 -I -c 'import json,sys; d=json.load(sys.stdin); [print(j["id"], j["name"], j["conclusion"], j["started_at"], j["completed_at"]) for j in d["jobs"]]'
} > "$out" 2>&1
cat "$out"
