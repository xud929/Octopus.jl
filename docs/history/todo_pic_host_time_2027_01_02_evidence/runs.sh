#!/bin/bash
# Every measurement of the record, as run on January 2, 2027 in several batches, each new source measured again. B is the base, W the committed source.
# Each is a waiter of its own on the campaign's GPU lock. The .run file beside each output has the source's Git ID.
cd "$(dirname "$0")"; B=/var/tmp/octopus-claude-20270102/c4/base; W=/var/tmp/octopus-claude-20270102/c4/work
PIC_GCOFF=plain ./measure.sh $B account3 account.jl 170 Float32 untouched,plain,stamped account3 &
PIC_INSTALL=install_fix.jl ./measure.sh $W account_fix account.jl 140 Float32 plain,stamped account_fix &
./measure.sh $W ab32 ab.jl 180 Float32 old,plans,packed,new ab32 &
PIC_SPAN=8 ./measure.sh $W ab64 ab.jl 190 Float64 old,new ab64 &
PIC_GRID=256 ./measure.sh $W mesh256 ab.jl 170 Float32 old,new mesh256 &
PIC_KIND=gpic LIMIT=8m ./measure.sh $W hybrid32 ab.jl 400 Float32 old,new hybrid32 &
./measure.sh $W trace_fix trace_fix.jl Float32,Float64 pic &
for t in new base; do
  [ $t = new ] && tree=$W || tree=$B
  ./measure.sh $tree scratch_$t scratch.jl &
  ./measure.sh $tree pool32_$t pool.jl Float32 128 10 40 50 100 200 400 &
  ./measure.sh $tree pool64_256_$t pool.jl Float64 256 10 40 50 100 &
done
wait
