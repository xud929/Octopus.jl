# Included by mpi_seam_check.jl under the real launcher. The parent joins
# the six columns in global slot order and compares each run with one rank.
let rank = child_rank(), ranks = MPI.Comm_size(MPI.COMM_WORLD)
    set_global_rng!(seed=123456789, method=:philox)
    policy(k) = mp_policy(threads=2, ranks=ranks, turn_value_buffer=k)
    energy(n) = 2.5e9 + n*1e6
    knob = @knob mpi_program.energy = TurnProgram(energy.(0:12))
    ref = ReferenceParticle(:proton; E0=knob)
    function beam(T,p; n=129, reference=ref)
        Beam(n,p,T; reference,npart=1e10,emit=(1e-9,1e-9,1e-6),rng_id=61160)
    end
    function trial(T,ring,k,path; program=ref, f=n->n*1e-7, split=6e5, total=1e6, execution=policy(k))
        signal = TurnValue(f; name="steer",nominal=0.) +
                 WhiteNoise(1e-7;rng_id=61161,name="white") +
                 RandomWalk(1e-7;rng_id=61162,name="walk")
        common = (CorrectorSpec{T}(hkick=signal),DriftSpec{T}(L=1.25))
        station(v) = ThinAcceleratingCavitySpec{T}(4e8;voltage=v)
        gain = split + 1e4*TURN
        line = ring ? (station(gain),common...,station(total-gain)) : common
        art = path === nothing ? nothing : RunArtifact(path;append=true,capacity=4,
                                                       record_turn_values=true,machine_snapshot=false)
        TrackingTask(line;policy=execution,reference_program=program,artifact=art,loss_report=false)
    end
    receipt(a,c) = only(r.values for r in execution_receipts(a) if r.consumer === c)
    path_for(name) = _mpi_check_artifact_path(_ARTIFACT_DIR, "program_$name")
    for T in (Float32,Float64), ring in (false,true)
        profile = ring ? :per_cavity : :boundary
        tag = "$T-$profile"
        saved = nothing
        baseline = nothing
        for k in (0,1,7,:auto)
            path = path_for("$(tag)_$k")
            t = trial(T,ring,k,path)
            b = beam(T,policy(k))
            for (slot,(first,n)) in enumerate(((0,9),(9,3)))
                audit = with_execution_audit(()->execute!(t,b;turns=n))
                comm = receipt(audit,:multi_process_communicator)
                comm.resolved_by === :mpi_communicator && comm.nranks == ranks &&
                    comm.rank == rank && comm.shard === _CHECK_SHARD || fail("program communicator")
                tv = receipt(audit,:turn_values)
                rr = receipt(audit,:beam_references)
                out = receipt(audit,:run_artifact_output)
                width = k === :auto ? n : min(k,n)
                tv.requested_turn_value_buffer === k && tv.turn_value_buffer == width &&
                    tv.fills == cld(n,max(1,width)) && tv.reference_program.profile === profile &&
                    tv.reference_program.steps == n && tv.first_turn == first &&
                    tv.reference_program.E0_first == rr.initial.value == energy(first) &&
                    tv.reference_program.E0_last == rr.current.value == b.reference.E0 == energy(first+n) &&
                    t.next_turn[] == first+n || fail("program window $tag $k $first")
                out.recording && out.execution === (rank == 0 ? slot : nothing) ||
                    fail("program artifact ownership")
                if ring
                    refs = Octopus._turn_plan(t).links.refs
                    last = first+n-1
                    [r.E0 for r in refs] == [energy(last),energy(last)+6e5+1e4*last,energy(last+1)] ||
                        fail("wrong station energies at $last")
                end
            end
            coords = coordinate_arrays(b)
            all(a -> all(isfinite,a),coords) || fail("lost program particle")
            k == 0 && (baseline = map(copy,coords))
            isequal(coords,baseline) || fail("program coordinates depend on K")
            if rank == 0
                records = turn_value_provenance(path)
                rows = read(TaskOutput(path),:beam_references)
                rows.completed == [1,1] && rows.source == ["ramp","ramp"] &&
                    rows.initial_value == energy.([0,9]) && rows.current_value == energy.([9,12]) ||
                    fail("wrong reference history")
                [r.rows for r in records] == [9,3] || fail("missing program rows")
                for r in records
                    ns = r.first_turn .+ (0:r.rows-1)
                    field(key) = only(j for (j,p) in pairs(r.placements) if p.field == key)
                    col(key) = r.values[:,only(j for (j,s) in pairs(r.sources) if s.name == key)]
                    col("steer") == ns .* 1e-7 && !allequal(col("white")) && !allequal(col("walk")) &&
                        r.fields[:,field("hkick")] == col("steer")+col("white")+col("walk") &&
                        r.fields[:,field("E0")] == energy.(ns) || fail("wrong program inputs")
                    if ring
                        v = r.fields[:,findall(p->p.field=="voltage",r.placements)]
                        v == hcat(6e5 .+ 1e4 .* ns,4e5 .- 1e4 .* ns) || fail("wrong station gains")
                    end
                end
                k == 0 && (saved = (records,rows))
                isequal((records,rows),saved) || fail("program artifact depends on K")
                k == 0 && println("MPI-PROGRAM-ROWS-$tag ",join((_mpi_check_values(x)
                    for r in records for x in (r.values,r.fields)), " | "), " | ",
                    _mpi_check_values(rows.initial_value), " | ", _mpi_check_values(rows.current_value))
            end
        end
        println("MPI-PROGRAM-BEAM-$tag ",rank," ",join(map(_mpi_check_values,baseline)," | "))
    end

    # Exercise the no-file path, a changed live mask and (at P > 1)
    # ranks with no slots. Compare the shard with the same global draw.
    for n in (1,17)
        p = policy(7)
        b = beam(Float64,p;n)
        slots = Octopus._mp_shard_range(n,ranks,rank;shard=_CHECK_SHARD)
        whole = beam(Float64,CPUThreadsExecutionPolicy(threads=1);n)
        localtask = trial(Float64,true,7,nothing)
        cpu = trial(Float64,true,7,nothing; execution=CPUThreadsExecutionPolicy(threads=1))
        for m in (0,2,1)
            if n > 1 && m == 1
                whole.rep.z[end] = NaN
                n in slots && (b.rep.z[end] = NaN)
            end
            audit = with_execution_audit(()->execute!(localtask,b;turns=m))
            execute!(cpu,whole;turns=m)
            receipt(audit,:turn_values).fills == Int(m>0) &&
                b.reference == whole.reference &&
                isequal(coordinate_arrays(b),map(a->a[slots],coordinate_arrays(whole))) ||
                fail("program shard differs after $m turns on $n slots")
        end
    end

    if ranks > 1
        odd = rank == ranks-1
        token = "turn values disagree across ranks"
        # A different program value at the first excluded entrance is
        # invisible to a digest of the rows already in the buffer.
        for (fault,stop) in ((:function,0),(:function,2),(:function,8),
                             (:boundary,0),(:boundary,8),(:station,0),(:profile,0))
            path = path_for("$(fault)_$stop")
            different = n -> n*1e-7 + (odd && n == stop && fault === :function ? 0.1 : 0.)
            values = energy.(0:12)
            odd && fault === :boundary && (values[stop+2] += 1.)
            e = Octopus._knob_define!(gensym(:energy),TurnProgram(values))
            program = ReferenceParticle(:proton;E0=e)
            ring = fault === :station || (fault === :profile && odd)
            total = odd && fault === :station ? 2e6 : 1e6
            b = beam(Float64,policy(7))
            good = beam(Float64,policy(7))
            goodtask = trial(Float64,false,7,nothing)
            stop > 0 && execute!(goodtask,good;turns=stop)
            t = trial(Float64,ring,7,path;program,f=different,total)
            refusal_direction(()->execute!(t,b;turns=9),token) || fail("accepted $fault at $stop")
            isequal(coordinate_arrays(b),coordinate_arrays(good)) &&
                t.next_turn[] == 0 && b.reference.E0 == energy(0) ||
                fail("wrong tracked or committed prefix for $fault at $stop")
            if rank == 0
                if stop == 0
                    !isfile(path) || fail("created artifact on initial $fault refusal")
                else
                    rec = only(turn_value_provenance(path))
                    out = TaskOutput(path)
                    rec.rows == stop && rec.fields[:,1] == energy.(0:stop-1) &&
                        only(read(out,:execution).current_turn) == stop-1 &&
                        only(read(out,:beam_references).completed) == 0 ||
                        fail("wrong artifact prefix on $fault at $stop")
                end
            end
        end
        # Every refusal on a continued window preserves the original
        # file and generator position. Retry the same task on every rank.
        path = path_for("continued")
        t = trial(Float64,false,7,path)
        b = beam(Float64,policy(7))
        execute!(t,b;turns=2)
        before = map(copy,coordinate_arrays(b))
        bytes = rank == 0 ? read(path) : nothing
        for fault in (:length,:invalid,:species,:presence,:output)
            turns = odd && fault === :length ? 1 : odd && fault === :invalid ? -1 : 2
            bad = odd && fault === :species ? beam(Float64,policy(7);
                  reference=ReferenceParticle(:electron;E0=energy(2))) : b
            candidate = odd && fault === :presence ? trial(Float64,false,7,path;program=nothing) :
                        odd && fault === :output ? trial(Float64,false,7,nothing) : t
            refusal_direction(()->execute!(candidate,bad;turns),token) || fail("accepted $fault")
            b.reference.E0 == energy(2) && t.next_turn[] == 2 &&
                isequal(before,coordinate_arrays(b)) || fail("continued $fault moved a shard")
            rank == 0 && read(path) != bytes && fail("continued $fault changed the file")
        end
        execute!(t,b;turns=2)
        expected = beam(Float64,policy(7))
        execute!(trial(Float64,false,0,nothing),expected;turns=4)
        isequal(coordinate_arrays(expected),coordinate_arrays(b)) || fail("generator retry")
    end
    println("MPI-PROGRAM rank=$rank nranks=$ranks OK")
end
