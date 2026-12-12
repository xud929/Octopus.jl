# numactl --cpunodebind=0 --membind=0 jl-F1 --project=. --threads=4 f1_rv17_member_rule.jl (unit F1, 2026-12-12; lead RV-17):
# the member rule in one place (`_rounding_declared_of`) against the two it replaced, on every row of the instance set in
# both precisions: the reader's former rule (a declared instance: one spec, one op, the first declared op found is it;
# a line's members: every declared op found where the instance holds more than one spec) and the contract's former G rule
# (on the ops alone, the declarations bounding CPU against CUDA in T: a declared instance where one op is the only one
# found; otherwise every one found blocks G). Printed: every row where a former rule and the new one differ, and the
# counts of declared instances and of rows with line members.
using Octopus, Logging
const O = Octopus
const TREE = try readchomp(pipeline(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`; stderr=devnull)) catch; "exported tree at $(pkgdir(Octopus))" end
println("# tree $(TREE), threads $(Threads.nthreads())")
for T in (Float64, Float32)
    rows = Logging.with_logger(() -> O._rounding_instances(T), Logging.NullLogger())
    ndecl = 0; nmem = 0; ndiff = 0
    for row in rows
        ops = O._rounding_compiled_ops(row.element)
        P1 = O._rounding_spec_count(row.element)
        found = O._rounding_declared_members(ops, T)
        old_declared = (P1 == 1 && length(ops) == 1 && !isempty(found) && found[1][1] === ops[1]) ? found[1][2] : nothing
        old_members = P1 > 1 ? found : Tuple{Any,O.DeclaredClass}[]
        g_found = [(op, d) for (op, d) in found if O._declared_cpu_cuda(d, T) !== nothing]
        old_g_declared = (length(ops) == 1 && length(g_found) == 1 && g_found[1][1] === first(ops)) ? g_found[1][2] : nothing
        old_g_blocks = old_g_declared === nothing && !isempty(g_found)
        new = O._rounding_declared_of(ops, T, P1)
        new_g = O._rounding_declared_of(ops, T)                   # the contract's call: nspecs = length(ops)
        new_g_blocks = any(O._declared_cpu_cuda(d, T) !== nothing for (_, d) in new_g.members)
        new_g_declared = (new_g.declared !== nothing && O._declared_cpu_cuda(new_g.declared, T) !== nothing) ? new_g.declared : nothing
        # the reader's own G, through `_rounding_g` with nspecs = P1
        reader_g_blocks = any(O._declared_cpu_cuda(d, T) !== nothing for (_, d) in new.members)
        old_reader_g_blocks = any(O._declared_cpu_cuda(d, T) !== nothing for (_, d) in old_members)
        ndecl += new.declared !== nothing
        nmem += !isempty(new.members)
        diffs = String[]
        (old_declared === new.declared) || push!(diffs, "reader declared: $(old_declared === nothing ? "none" : old_declared.regime) -> $(new.declared === nothing ? "none" : new.declared.regime)")
        length(old_members) == length(new.members) || push!(diffs, "reader members: $(length(old_members)) -> $(length(new.members))")
        old_reader_g_blocks == reader_g_blocks || push!(diffs, "reader G blocked: $(old_reader_g_blocks) -> $(reader_g_blocks)")
        (old_g_declared === new_g_declared) || push!(diffs, "contract G declared: $(old_g_declared === nothing ? "none" : old_g_declared.regime) -> $(new_g_declared === nothing ? "none" : new_g_declared.regime)")
        old_g_blocks == new_g_blocks || push!(diffs, "contract G blocked: $(old_g_blocks) -> $(new_g_blocks)")
        isempty(diffs) && continue
        ndiff += 1
        println("  DIFF $(row.label) [$(T)] (specs $(P1), ops $(length(ops)), declared ops found $(length(found))): ", join(diffs, "; "))
    end
    println("$(T): $(length(rows)) rows; declared instances $(ndecl), rows with line members $(nmem); rows where a former rule differs: $(ndiff)")
end
