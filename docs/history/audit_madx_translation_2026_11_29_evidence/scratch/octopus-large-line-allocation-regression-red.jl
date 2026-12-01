expressions=Meta.parseall(read("test/suite/large_lattice_execution.jl",String)).args
for expression in expressions
    _large_declaration_name(expression) in (:_large_line_allocation_ops,:_large_line_ctor_bytes,
        :_large_line_type_bytes,:_large_line_guard_bytes,:_large_line_walk_bytes) || continue
    Core.eval(Main,expression)
end
for expression in expressions
    if expression isa Expr && expression.head==:macrocall && length(expression.args)>=3 &&
            expression.args[3]=="Large heterogeneous admission and composite walks allocate linearly"
        try
            Core.eval(Main,expression)
        catch error
            error isa Test.TestSetException || rethrow()
            println("OLD CONSTRUCTOR ALLOCATION CONTROL FAILED AS EXPECTED")
        end
    end
end
println("FINAL LOADED-PROCESS NUMERIC CHECKS COMPLETE")
flush(stdout)
