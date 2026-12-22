using Octopus
function test()
    a,b = ntuple(i -> Phase6DRep(ntuple(_ -> Float64[],6)...),2)
    @show pathof(Octopus) a.x===b.x Base.dataids(a.x) Base.dataids(b.x) length(Octopus._shared_coordinates(a,b))
    @assert isempty(Octopus._shared_coordinates(a,b))
    x=ones(2)
    v=Phase6DRep(ntuple(_->view(x,1:1),6)...)
    w=Phase6DRep(ntuple(_->view(x,2:2),6)...)
    @assert length(Octopus._shared_coordinates(v,w))==36
    println("Empty arrays independent. Views of one nonempty root still alias.")
end
test()
