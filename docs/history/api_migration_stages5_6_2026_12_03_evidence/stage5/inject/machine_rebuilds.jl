# STAGE5-RED injection (4.10): a Machine stores rebuilt lattices instead of the given objects.
@eval Octopus function _machine_lattices(name::String, lattices)
    ls = lattices isa Lattice ? (lattices,) : Tuple(lattices)
    return Tuple(Lattice[Lattice(getfield(l, :line); knob_root=isempty(getfield(l, :knob_roots)) ? nothing : getfield(l, :knob_roots),
                                 eltype=getfield(l, :eltype)) for l in ls])
end
