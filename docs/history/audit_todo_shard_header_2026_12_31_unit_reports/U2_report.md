# U2 · Joining shard reports

94b1a2da99fa4cdab32b98a1c1814b84

U2 · OCT-SHARD-HEADER · Start 1798767911 · End 1798768092

HEAD `7837e0303cf0353ddb4e5c802a7672e45cdc3b87`

Read every line of `test/join_shard_reports.jl`, `test/parallel_driver.jl:1092–1204`
and `test/suite/core.jl:1877–1966`. Executed standalone probes with Julia 1.12.4,
one CPU thread, a fresh first depot and CUDA hidden. Used the writer and the
suite fixture’s three synthetic workers for direct joins. For CLI probes,
generated synthetic worker reports from the checkout’s parser, CPU partition,
digest and commit covering all 30 files and 1,106 units. No suite testsets,
CUDA checks or actual workers ran. No repository changes.

### LEAD U2-1 [Moderate, confidence high] test/join_shard_reports.jl:49

Claim: Both explicit and automatic joins return green for duplicate headers,
including contradictory headers when the valid one appears last.

Mechanism: `auto` checks one parsed `.n` per path. Both modes pass one parsed
record per path to `pw_join_shards` at line 89. The counters at
`test/parallel_driver.jl:1107–1115` see only the surviving header. The reader
returned `(1,2,"full")` after a `2/3 fast` header followed by `1/2 full`.
Duplicate-report coverage at `test/suite/core.jl:1904` exercises two paths,
leaving multiplicity within a path unchecked.

Repro: With `p` and `q` a clean pair of checkout-matching reports for shards
1 and 2, run `t=$(mktemp); { cat "$p"; head -n 1 "$p"; } > "$t"; for m in 2 auto; do julia --startup-file=no --threads=1 test/join_shard_reports.jl "$m" "$t" "$q"; echo "$?"; done`.
Observed `0,0`. Replacing the mutation with
`{ printf 'shard\t2\t3\tfast\tD\n'; cat "$p"; } > "$t"` tests the same
overwrite path. The measured conflicting prefix preserved the original
digest and returned `0,0`. Appending the conflicting header returned `1,1`.

### LEAD U2-2 [Minor, confidence high] test/parallel_driver.jl:1118

Claim: Outside the header hypothesis, conflicting duplicate facts can also be accepted.

Mechanism: `Dict(r.facts)` and `stable(r)` collapse duplicate keys. A false
`threads` or `commit` row inserted immediately after the header disappeared
under the later correct value. The worker fact comparison at line 1142
also accepted an extra conflicting `threads` row before its correct counterpart.

Repro: In the three-worker fixture after writing `p` for shard 1, run
`write(p,replace(read(p,String), "\n"=>"\nshard-fact\tcommit\tdecaf\n";count=1)); println(length(joined([pw_read_shard_report(p),s2];commit="c0ffee")))`.
Expected from the measured checkout-sized equivalent is `0` violations.
The checkout-sized probe with a wrong thread value first gave `0`
violations and the same value last gave `16`.

### LEAD U2-3 [Minor, confidence high] test/parallel_driver.jl:1160

Claim: Outside the header hypothesis, the RNG sweep misses top-level
random draws assigned to typed globals.

Mechanism: `_pw_is_definition` classifies every assignment whose left
side has head `::` as a definition. This skips typed global initializers
alongside functions with annotated return types.

Repro: `julia --startup-file=no --threads=1 -e 'include("test/suite_structure.jl"); include("test/parallel_driver.jl"); for s in ("x = rand()", "x::Float64 = rand()", "const x::Float64 = rand()", "f()::Float64 = rand()"); println(length(pw_rng_escapes(Dict("e.jl"=>suite_units(s;filename="e.jl"))))); end'`
produced `1,0,0,0`. The two middle statements execute their draws at load time.

**Controls and discriminating tests.** The clean CLI pair returned `0,0`.
A conflicting final header yielded 594 explicit violations and automatic
rejection of `[3,2]`. The three-worker fixture gave zero violations for
clean, identical duplicate, conflicting prefix and truncated prefix, and
six each for missing and conflicting final headers. Bare or four-column
`shard` rows on either side of a valid report also gave zero violations
in the checkout-sized direct join. Include both orders, identical
duplicates and a truncated marker in the regression. Keep the valid
payload unchanged and assert the header diagnostic. The suite’s miniature
reports carry a synthetic digest and file roster, so a failing CLI exit
alone on those reports cannot discriminate this defect. The reader
implementation and worker fact comparison internals were outside the
assigned read region.
