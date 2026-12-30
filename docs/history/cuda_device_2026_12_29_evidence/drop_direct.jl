s=read("src/tasks/turn_segments.jl",String)
s=replace(s,"which(Adapt.adapt,sig).module !== Adapt || "=>"")
i=first(findfirst("function Adapt.adapt_structure(to, input::_SegmentInput)",s))
Core.eval(Octopus,Meta.parse(s,i)[1])
