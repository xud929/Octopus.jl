#!/bin/sh
# Polls CI run 524 (id 48718885255) through the public Actions API until it completes; prints its jobs.
while :; do
  st=$(curl -s https://api.github.com/repos/xud929/Octopus.jl/actions/runs/48718885255 | python3 -I -c 'import json,sys; d=json.load(sys.stdin); print(d.get("status"), d.get("conclusion"), d.get("updated_at"))')
  case "$st" in completed*) break;; esac
  sleep 90
done
echo "RUN: $st"
curl -s "https://api.github.com/repos/xud929/Octopus.jl/actions/runs/48718885255/jobs?per_page=50" | python3 -I -c 'import json,sys; d=json.load(sys.stdin); [print(j["id"], j["name"], j["status"], j["conclusion"], j["started_at"], j["completed_at"]) for j in d["jobs"]]'
