# Direct language boundary witness; no package or accelerator engine needed.
for separator in ("\n", "\r", "\u2028", "\u2029")
    generated=Module(gensym(:CommentProbe))
    Base.include_string(generated,"# data"*separator*"__madx_injected__=true#\n42")
    println(repr(separator)," comment_terminated=",
            Base.invokelatest(isdefined,generated,:__madx_injected__))
end
