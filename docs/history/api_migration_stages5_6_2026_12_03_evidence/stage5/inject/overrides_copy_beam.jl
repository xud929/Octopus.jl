# STAGE5-RED injection (4.10): a derived lattice copies the source's attachment.
@eval Octopus function with_overrides(lattice::Lattice, pairs::Pair...; name::AbstractString=_lattice_name(lattice))
    line = _overrides_line(getfield(lattice, :line), pairs, "with_overrides"; name=String(name))
    roots = getfield(lattice, :knob_roots)
    return Lattice(line; knob_root=isempty(roots) ? nothing : roots, eltype=getfield(lattice, :eltype),
                   beam=getfield(lattice, :beam))
end
