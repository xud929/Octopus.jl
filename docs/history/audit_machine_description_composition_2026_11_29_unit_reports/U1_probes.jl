using Octopus

function u1_late_alignment()
    q = QuadrupoleSpec(; name="Q", L=0.4, k1=1.0)
    cell = BeamLine("CELL", q)
    ring = BeamLine("R", cell; expand=false)
    policy = CPUThreadsExecutionPolicy(threads=1)
    old = TrackingTask(ring; policy=policy)
    freshrep() = Phase6DRep([0.0], [0.0], [0.0], [0.0], [0.0], [0.0])
    execute!(old, freshrep(); turns=1)
    ring[1].x_offset = 1e-3
    a, b = freshrep(), freshrep()
    execute!(old, a; turns=1)
    execute!(TrackingTask(ring; policy=policy), b; turns=1)
    println("U1-1 existing_task=", coordinate_arrays(a), " fresh_task=", coordinate_arrays(b))
    println("U1-1 equal=", coordinate_arrays(a) == coordinate_arrays(b))
end

function u1_line_override_keys()
    cell = BeamLine("CELL", DriftSpec(; name="D", L=1.0))
    lattice = Lattice("R"; line=BeamLine("R", cell; expand=false))
    inplace = try
        lattice.line[1].expand = false
        "ACCEPTED"
    catch err
        sprint(showerror, err)
    end
    derived = try
        variant = with_overrides(lattice, "R/CELL" => (expand=false,))
        "ACCEPTED; stored expand=" * repr(getparam(variant.line[1], :expand))
    catch err
        sprint(showerror, err)
    end
    println("U1-2 inplace=", inplace)
    println("U1-2 derived=", derived)
end

function u1_expansion_depth()
    cell = BeamLine("CELL", DriftSpec(; name="D", L=1.0), DriftSpec(; name="E", L=2.0))
    nested = BeamLine("N", cell, cell; expand=false)
    expanded = BeamLine("OUT", nested; expand=true)
    println("U1-3 expanded children=", length(expanded), " kinds=", kind.(getfield.(line_entries(expanded), :spec)),
            " leaves=", length(placement_table(expanded)))
end

function u1_knob_report_paths()
    @knob mdc_audit_u1.k1 = 1.0
    q = QuadrupoleSpec(; name="Q", L=0.2, k1=@knob_expr(mdc_audit_u1.k1))
    cell = BeamLine("CELL", q)
    ring = BeamLine("R", cell, cell; expand=false)
    println("U1-4 placement paths=", [r.path for r in placement_table(ring)])
    println("U1-4 knob report:")
    knob_report(ring)
end

function u1_reverse_order()
    q = QuadrupoleSpec(; name="Q", L=0.4, k1=1.0)
    d = DriftSpec(; name="D", L=1.0)
    cell = BeamLine("CELL", q, d)
    flat = reverse(BeamLine("R", cell, cell))
    nested = reverse(BeamLine("R", cell, cell; expand=false))
    println("U1-5 flat order=", [getparam(e.spec, :name) for e in Octopus._element_tuple(flat)])
    println("U1-5 nested order=", [getparam(e.spec, :name) for e in Octopus._element_tuple(nested)])
    rep() = Phase6DRep([1e-4], [0.0], [0.0], [0.0], [0.0], [0.0])
    a, b = rep(), rep()
    policy = CPUThreadsExecutionPolicy(threads=1)
    execute!(TrackingTask(flat; policy=policy), a; turns=1)
    execute!(TrackingTask(nested; policy=policy), b; turns=1)
    println("U1-5 flat=", coordinate_arrays(a), " nested=", coordinate_arrays(b),
            " equal=", coordinate_arrays(a) == coordinate_arrays(b))
end

function u1_entries_replacement()
    cell = BeamLine("CELL", DriftSpec(; name="D", L=1.0))
    ring = BeamLine("R", cell; expand=false)
    policy = CPUThreadsExecutionPolicy(threads=1)
    old = TrackingTask(ring; policy=policy)
    cell.entries = line_entries(BeamLine("REPLACEMENT", DriftSpec(; name="D", L=2.0)))
    rep() = Phase6DRep([0.0], [1e-4], [0.0], [0.0], [0.0], [0.0])
    a, b = rep(), rep()
    execute!(old, a; turns=1)
    execute!(TrackingTask(ring; policy=policy), b; turns=1)
    println("U1-6 original_task=", coordinate_arrays(a), " rebuilt_task=", coordinate_arrays(b),
            " equal=", coordinate_arrays(a) == coordinate_arrays(b))
end

for probe in (u1_late_alignment, u1_line_override_keys, u1_expansion_depth, u1_knob_report_paths, u1_reverse_order, u1_entries_replacement)
    try
        probe()
    catch err
        println("PROBE ERROR ", nameof(probe), ": ", sprint(showerror, err, catch_backtrace()))
    end
end
