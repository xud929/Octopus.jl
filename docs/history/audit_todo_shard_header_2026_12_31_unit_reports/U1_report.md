# U1 · Reading shard headers

a8aebafc58c64d66a3b79efa89442644

OCT-SHARD-HEADER. Unix seconds 1798767894 to 1798767941.
Verified HEAD `7837e0303cf0353ddb4e5c802a7672e45cdc3b87`.

Read every line of `test/parallel_driver.jl` 77–136 and 1035–1091,
`AGENTS.md`, and the reading-unit brief. Executed isolated writer and
reader probes with Julia 1.12.4, one CPU thread, a private first depot
and CUDA hidden. The following shell helper reproduces the reader
probes from the repository root.

```bash
probe_shard_reader() {
    sed -n '/^function pw_read_report(/,/^end$/p;/^function pw_read_shard_report(/,/^end$/p' test/parallel_driver.jl |
    JULIA_DEPOT_PATH="$(mktemp -d):$HOME/.julia:" CUDA_VISIBLE_DEVICES='' julia --startup-file=no --threads=1 -e 'include_string(Main,read(stdin,String)); mktemp() do p,io; close(io); h="shard\t1\t2\tfull\td\n"; d=replace(h,"full"=>"diagnostic-full"); w="shard-worker\tcore\tpass\t1\ncomplete\n"; r(s)=(write(p,s);pw_read_shard_report(p)); '"$1"' end'
}
```

### LEAD U1-1 [high, confidence high] test/parallel_driver.jl:1078

Claim: A later valid header can silently replace a diagnostic header,
an identical header, a short header or an unparseable shard number,
even after worker records.

Mechanism: The loop assigns all four identity fields for every `shard`
with at least five fields and skips short headers before the first worker.
It preserves previously accumulated workers and facts. The writer emits
a single leading header. A minimal rejection strategy requires the first
decoded event to be a five-field `shard` and treats every subsequent
`shard` of any arity as invalid, independently of parsed `k`. Keep the
existing missing-header sentinel or other invalid state sticky through
the return.

Repro: `probe_shard_reader 'println(count(x->r(x*h*w)==r(h*w),[h,d,"shard\n",replace(h,"1"=>"x")])," ",r(d*w*h)==r(h*w));'`
produced `4 true`. Rejection should give zero equivalent prefixes and
`false` for the post-worker replacement if using the sentinel.

### LEAD U1-2 [medium, confidence high] test/parallel_driver.jl:1080

Claim: Outside the duplicate-header hypothesis, malformed report records
can disappear or lose surplus fields when the reader parses them.

Mechanism: Minimum field counts accept surplus header and worker fields.
Before the first worker, the absence of a fallback discards an unescape
failure marked `torn`, an unknown event, and a short fact. A malformed
escaped first header becomes `torn`, so counting decoded `shard` events
alone misses that case.

Repro: `probe_shard_reader 'println(count(x->r(x)==r(h*w),[replace(h,"d\n"=>"d\tx\n")*w,"\\q\n"*h*w,h*"unknown\n"*w,h*"shard-fact\tk\n"*w,replace(h*w,"1\ncomplete"=>"1\tx\ncomplete")]));'`
produced `5` indistinguishable malformed variants.

### LEAD U1-3 [medium, confidence high] test/parallel_driver.jl:1081

Claim: Outside the duplicate-header hypothesis, a `shard-fact` after a worker
becomes a parent fact.

Mechanism: The fact branch remains active after worker parsing starts,
while the writer emits every parent fact before the first worker. The
reader removes evidence of the original ordering.

Repro: `probe_shard_reader 'println(r(h*w*"shard-fact\tk\tv\n")==r(h*"shard-fact\tk\tv\n"*w));'` produced `true`.

**Clean checks.** The writer emitted `diagnostic-full` with `keep_going=true`
and `full` by default. Tabs, newlines and backslashes in facts round-tripped.
Empty and missing reports yielded four `nothing` fields with empty facts
and workers. An unterminated line following a worker remained
`["torn","shard"]` in that worker’s report.

**Unchecked.** The downstream join, worker validation, suites, and GPU checks
were outside this assignment. The measurements establish reader behavior
only. No repository files changed.
