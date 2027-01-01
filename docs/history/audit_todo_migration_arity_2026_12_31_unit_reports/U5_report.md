# U5 · Attached migration return count

3e49b63925aa4308ac78eb8685ead960

Read-only at `4b71377831cc0c5fe5eeabf3495fa08edfb5a150`, Unix 1798770350–1798770381. `git rev-parse HEAD` matched and `git status --short` was empty at both ends. Read `validation/api_migration_preservation.jl:1–150,310–332,395–422,484–547` line by line. Executed the three functions below in Julia 1.12.4 with one CPU thread and CUDA hidden.

### LEAD U5-1 [Minor, confidence high] validation/api_migration_preservation.jl:319

Claim: Eight of 16 attached calls accepted a return with the wrong beam count.
Mechanism: The input check at lines 314–315 counts lattices. After scalar normalization, `zip` stops at the shorter tuple and `all` accepts an empty iterator. `observed_run` keeps the receipts and drops the result. The snapshots at lines 493, 416 and 519 read the original beam collections.
Repro: Run the probe below. One beam accepts six returns against two exact matches. Two beams accept five against one exact match. Each accepts four wrong counts, including an empty tuple.

```sh
julia --startup-file=no --project=. - <<'JL'
for e in Meta.parseall(read("validation/api_migration_preservation.jl",String)).args
    e isa Expr && e.head == :function &&
        e.args[1].args[1] in (:arguments,:preservation_execute!,:assert_same_initial) && eval(e)
end
mutable struct Lattice; beam; end
struct TrackingTask; source_lattice; result; end
execute!(t,bs...;turns,start_turn) = isempty(bs) ? t.result : bs
ok(f)=try f(); true catch e; e isa ErrorException || rethrow(); false end
a,b,c=Ref(1),Ref(2),Ref(1)
for bs in ((a,), (a,b))
    t(x)=length(bs)==1 ? TrackingTask(Lattice(nothing),x) :
        (source_lattices=(Lattice(nothing),Lattice(nothing)),result=x)
    xs=((),a,(a,),(c,),(a,b),(b,a),(a,c),(a,b,c))
    global ROUTE="attached"
    println(map(x->ok(()->(@assert preservation_execute!(t(x),bs;turns=1)===x)),xs))
    println(map(x->(x isa Tuple ? x : (x,))===bs,xs))
    global ROUTE="explicit"
    @assert all(preservation_execute!(t(x),bs;turns=1)===bs for x in xs)
end
global ROUTE="attached"
@assert !ok(()->preservation_execute!(TrackingTask(Lattice(nothing),a),(a,b);turns=1))
@assert !ok(()->preservation_execute!(TrackingTask(nothing,a),(a,);turns=1))
@assert !any(k->ok(()->arguments(k)), (["route=X"],["route=attached","mode=compilation"],["route=attached","mode=performance"]))
println(map(z->ok(()->assert_same_initial([1,2],z,"test")),((),(1,),(1,2),(2,1),(1,2,3))))
JL
```

## Controls and limits

The reversed pair and equal-valued replacement failed identity. Both input errors stopped at the lattice check. Invalid and inactive routes were refused. All 16 explicit calls forwarded the supplied beams. The initial digest check at lines 396–399 accepted only `(1,2)` and precedes both sibling coordinate comparisons at lines 417 and 520. These comparisons use snapshots mapped from the fixture collections. The probe substituted task, lattice and `execute!` implementations to isolate return validation. It did not exercise real tracking, receipts, GPU, MPI, artifacts or the suite.
