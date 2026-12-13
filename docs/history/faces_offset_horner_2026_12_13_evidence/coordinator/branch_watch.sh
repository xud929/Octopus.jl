#!/bin/sh
# Exits (printing the new heads) when any of the given branches moves or disappears. Usage: branch_watch.sh <branch>...
cd /cfs/ad/dxu/Library/Julia/Octopus || exit 2
start=""; for b in "$@"; do start="$start $b=$(git rev-parse -q --verify $b 2>/dev/null)"; done
while :; do
  now=""; for b in "$@"; do now="$now $b=$(git rev-parse -q --verify $b 2>/dev/null)"; done
  [ "$now" != "$start" ] && break
  sleep 60
done
echo "WAS:$start"; echo "NOW:$now"; date -u
