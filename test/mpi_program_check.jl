# Included by mpi_seam_check.jl under the real launcher. The parent joins
# the six columns in global slot order and compares each run with one rank.
struct _MPIProgramProbe{F} <: AbstractBeamObserver
    check::F
end
Octopus.observe!(o::_MPIProgramProbe,ctx,rep) = o.check(ctx.turn)

struct _MPITearReference <: AbstractBeamObserver
    art::RunArtifact
end
Octopus.observe!(o::_MPITearReference,c,r) = nothing
function Octopus.finalize_observer!(o::_MPITearReference)
    o.art.file === nothing && return
    Octopus.HDF5.delete_object(o.art.file["beam_references"],"current_value")
end

let rank = child_rank(), ranks = MPI.Comm_size(MPI.COMM_WORLD)
    set_global_rng!(seed=123456789, method=:philox)
    policy(k) = mp_policy(threads=2, ranks=ranks, turn_value_buffer=k)
    energy(n) = 2.5e9 + n*1e6
    knob = @knob mpi_program.energy = TurnProgram(energy.(0:12))
    ref = ReferenceParticle(:proton; E0=knob)
    function beam(T,p; n=129, reference=ref)
        local b = Beam(n,p,T; reference,npart=1e10,emit=(1e-9,1e-9,1e-6),rng_id=61160)
        all(x -> eltype(x) === T,coordinate_arrays(b)) && b.n_global == n || fail("program beam type or count")
        return b
    end
    function trial(T,ring,k,path; program=ref, f=n->n*1e-7, hooks=(), execution=policy(k))
        signal = TurnValue(f; name="steer",nominal=0.) +
                 WhiteNoise(1e-7;rng_id=61161,name="white") +
                 RandomWalk(1e-7;rng_id=61162,name="walk")
        common = (CorrectorSpec{T}(hkick=signal),DriftSpec{T}(L=1.25))
        station(v) = ThinAcceleratingCavitySpec{T}(4e8;voltage=v)
        gain = 6e5 + 1e4*TURN
        line = ring ? (station(gain),common...,station(1e6-gain)) : common
        art = path === nothing ? nothing : RunArtifact(path;append=true,capacity=4,
                                                       record_turn_values=true,machine_snapshot=false)
        TrackingTask(line;policy=execution,hooks,reference_program=program,artifact=art,loss_report=false)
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
            # Inspect the actual host profile on every rank, before
            # the next row replaces it. The steer acts at the middle energy.
            holder = Ref{TrackingTask}()
            visits = Int[]
            monitor = _MPIProgramProbe() do n
                push!(visits,n)
                ring || return
                refs = Octopus._turn_plan(holder[]).links.refs
                [r.E0 for r in refs] == [energy(n),energy(n)+6e5+1e4*n,energy(n+1)] ||
                    fail("wrong station energies at $n")
            end
            t = holder[] = trial(T,ring,k,path;hooks=(monitor,))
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
                if ranks > 1
                    votes = [r.values.count for r in execution_receipts(audit)
                             if r.consumer === :multi_process_collective && r.values.kind === :allmin]
                    count(==(5),votes) == tv.fills && count(==(3),votes) == n-tv.fills ||
                        fail("program digest or validation vote missing at $tag $k")
                end
            end
            visits == collect(0:11) || fail("missing program turn")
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

    checked = 0
    if ranks > 1
        odd = rank == ranks-1
        token = "turn values disagree across ranks"
        # A different program value at the first excluded entrance is
        # invisible to a digest of the rows already in the buffer.
        for (fault,stop) in ((:function,0),(:function,2),(:function,8),
                             (:boundary,0),(:boundary,8))
            path = path_for("$(fault)_$stop")
            inject = Ref(odd && fault === :function)
            different = n -> n*1e-7 + (inject[] && n == stop ? 0.1 : 0.)
            values = energy.(0:12)
            odd && fault === :boundary && (values[stop+2] += 1.)
            e = Octopus._knob_define!(gensym(:energy),TurnProgram(values))
            program = ReferenceParticle(:proton;E0=e)
            b = beam(Float64,policy(7))
            good = beam(Float64,policy(7))
            control = path_for("control_$(fault)_$stop")
            goodtask = trial(Float64,false,7,control)
            stop > 0 && execute!(goodtask,good;turns=stop)
            t = trial(Float64,false,7,path;program,f=different)
            refusal_direction(()->execute!(t,b;turns=9),"refused turn $stop") ||
                fail("accepted $fault at $stop")
            isequal(coordinate_arrays(b),coordinate_arrays(good)) &&
                t.next_turn[] == 0 && b.reference.E0 == energy(0) ||
                fail("wrong tracked or committed prefix for $fault at $stop")
            if rank == 0
                if stop == 0
                    !isfile(path) || fail("created artifact on initial $fault refusal")
                else
                    rec = only(turn_value_provenance(path))
                    clean = only(turn_value_provenance(control))
                    out = TaskOutput(path)
                    rec.rows == stop && rec.fields == clean.fields && rec.values == clean.values &&
                        only(read(out,:execution).current_turn) == stop-1 &&
                        only(read(out,:beam_references).completed) == 0 ||
                        fail("wrong artifact prefix on $fault at $stop")
                end
            end
            if stop > 0 && fault === :function
                inject[] = false
                retry = beam(Float64,policy(7))
                execute!(t,retry;turns=stop)
                isequal(coordinate_arrays(retry),coordinate_arrays(good)) ||
                    fail("generator advanced on a refused fill")
            end
            checked += 1
        end

        # Use identical input registers. The two gains close under both
        # splits. Opposite phases change the map but leave all energies
        # unchanged. No source comparison alone distinguishes these.
        station(v,ϕ=0.) = ThinAcceleratingCavitySpec(4e8;voltage=v,phase=ϕ)
        for fault in (:split,:phase,:station,:profile,:species,:presence,:output,:timing)
            path = path_for(string(fault))
            altered = odd && fault === :split
            angle = fault === :phase ? (odd ? -0.25 : 0.25) : 0.
            v1 = altered ? 5e5 : 6e5
            v2 = odd && fault === :station ? 5e5 : 1e6-v1
            program = odd && fault === :species ? ReferenceParticle(:electron;E0=knob) : ref
            b = beam(Float64,policy(7);reference=program)
            before = map(copy,coordinate_arrays(b))
            line = if fault === :presence && odd
                (CorrectorSpec(hkick=knob),)
            elseif fault in (:species,:timing,:output,:presence) || (fault === :profile && odd)
                (DriftSpec(L=1.),)
            else
                (station(v1/cos(angle),angle),station(v2))
            end
            art = odd && fault === :output ? nothing : RunArtifact(path)
            t = TrackingTask(line;policy=policy(7),artifact=art,record_turn_times=true,
                             reference_program=fault === :presence && odd ? nothing : program)
            turns = fault in (:profile,:species,:presence) ? 0 :
                    fault === :timing && odd ? typemax(Int) : 1
            msg = fault === :station && odd ? "do not close" : token
            refusal_direction(()->execute!(t,b;turns),msg) || fail("accepted $fault")
            isequal(coordinate_arrays(b),before) && t.next_turn[] == 0 && b.reference.E0 == energy(0) &&
                !isfile(path) || fail("program $fault refusal left output or moved a shard")
            checked += 1
        end

        # Two gains round to the same E0, but recovering the first
        # momentum from that E0 differs from carrying it through.
        momentum = @knob mpi_program.p = TurnProgram([100.,44_732_538.49280212])
        slow = ReferenceParticle(;charge=1,mc2=1e9,p0c=momentum)
        low = beam(Float64,policy(7);reference=slow)
        snapshot = map(copy,coordinate_arrays(low))
        near = TrackingTask((station(odd ? 1e-9 : 0.),station(1e6));
                            policy=policy(7),reference_program=slow)
        refusal_direction(()->execute!(near,low),"station maps differ") ||
            fail("accepted different intermediate momenta")
        isequal(snapshot,coordinate_arrays(low)) && near.next_turn[] == 0 ||
            fail("near-rest mismatch moved the beam")
        checked += 1

        # Force rank zero's final reference write to fail after the
        # loss gather. No peer may advance its task or beam alone.
        art = RunArtifact(path_for("torn_reference"))
        broken = TrackingTask((DriftSpec(L=1.),);policy=policy(7),reference_program=ref,
                              hooks=(_MPITearReference(art),),artifact=art)
        incoming = beam(Float64,policy(7))
        refusal_direction(()->execute!(broken,incoming),"current_value") ||
            fail("missed the writer's failure")
        broken.next_turn[] == 0 && incoming.reference.E0 == energy(0) && art.file === nothing ||
            fail("a rank committed on a failed reference write")
        checked += 1

        # A read-only observer that violates its contract may invalidate
        # just one rank's tape after the whole first chunk was agreed.
        scale = @knob mpi_program.scale = 1.e-7
        probe = _MPIProgramProbe(n -> (odd && n==0 && set_knob!("mpi_program.scale",2.e-7)))
        mutable_line = (CorrectorSpec(hkick=scale*TURN),)
        changed = TrackingTask(mutable_line;policy=policy(7),reference_program=ref,hooks=(probe,))
        sample = beam(Float64,policy(7))
        initial = map(copy,coordinate_arrays(sample))
        refusal_direction(()->execute!(changed,sample;turns=3),"refused turn 1") ||
            fail("accepted a locally invalidated tape")
        Octopus._ramp_rescale!(Phase6DRep(initial...),sample.reference.p0c /
                                ReferenceParticle(:proton;E0=energy(1)).p0c)
        isequal(coordinate_arrays(sample),initial) && changed.next_turn[] == 0 ||
            fail("wrong prefix after local invalidation")
        checked += 1

        # Every refusal on a continued window preserves the original
        # file and generator position. Retry the same task on every rank.
        path = path_for("continued")
        t = trial(Float64,false,7,path)
        b = beam(Float64,policy(7))
        execute!(t,b;turns=2)
        before = map(copy,coordinate_arrays(b))
        bytes = rank == 0 ? read(path) : nothing
        for fault in (:length,:invalid,:species)
            turns = odd && fault === :length ? 1 : odd && fault === :invalid ? -1 : 2
            bad = odd && fault === :species ? beam(Float64,policy(7);
                  reference=ReferenceParticle(:electron;E0=energy(2))) : b
            submitted = map(copy,coordinate_arrays(bad))
            refusal_direction(()->execute!(t,bad;turns),token) || fail("accepted $fault")
            bad.reference.E0 == b.reference.E0 == energy(2) && t.next_turn[] == 2 &&
                isequal(submitted,coordinate_arrays(bad)) && isequal(before,coordinate_arrays(b)) ||
                fail("continued $fault moved a shard")
            checked += 1
            rank == 0 && read(path) != bytes && fail("continued $fault changed the file")
        end
        execute!(t,b;turns=2)
        expected = beam(Float64,policy(7))
        execute!(trial(Float64,false,0,nothing),expected;turns=4)
        isequal(coordinate_arrays(expected),coordinate_arrays(b)) || fail("generator retry")
    end
    println("MPI-PROGRAM rank=$rank nranks=$ranks refusals=$checked OK")
end
