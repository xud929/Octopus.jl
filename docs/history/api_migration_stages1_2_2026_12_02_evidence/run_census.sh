#!/bin/bash
# Stage 2 Part A dynamic census: run every suite testset that builds a Lattice or Machine,
# extracted, with the logging prelude. One Julia process; refuses beside a live one.
cd /cfs/ad/dxu/Library/Julia/Octopus || exit 2
live=$(ps -eo pid,stat,cmd | grep -E "[j]ulia --|[m]piexec" | awk '$2 !~ /^Z/')
if [ -n "$live" ]; then echo "LIVE JULIA PROCESS FOUND, not starting:"; echo "$live"; exit 3; fi
mapfile -t TITLES < <(grep -v '^$' /tmp/claude-320114/api_migration/stage2_lattice_titles.txt)
echo "titles: ${#TITLES[@]}"
log=/tmp/claude-320114/api_migration/stage2_census_run.log
{
  echo "start: $(date '+%F %T %Z')  head: $(git rev-parse --short HEAD)"
  JULIA_LOAD_PATH="@:/tmp/claude-320114/api_migration/fdenv:@stdlib" \
  OCTOPUS_EXTRACT_PRELUDE=/tmp/claude-320114/api_migration/stage2_census_prelude.jl \
    timeout 5400 julia --project=. --threads=4 test/run_extracted_testsets.jl "${TITLES[@]}"
  echo "exit: $?"
  echo "end: $(date '+%F %T %Z')"
} > "$log" 2>&1
tail -3 "$log"
