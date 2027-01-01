# core.jl: suite units moved from runtests.jl by test/move_testsets.jl

@testset "CUDA coverage status" begin
    # The files carrying CUDABackend code, DERIVED from the tree for the banner
    # below (2026-10-18 audit F-146/U28-1: the hand list said "Twelve" while
    # thirteen did, `Tasks.jl` missing; the list before it named only the
    # three *_cuda.jl solvers, 2026-08-05_b audit U17b-6). The scan is shown
    # to see the tree: every `*_cuda.jl` file is in it, in both branches.
    cuda_src_root = joinpath(pkgdir(Octopus), "src")
    cuda_src_files = [relpath(joinpath(root, f), cuda_src_root) for (root, _, files) in walkdir(cuda_src_root)
                      for f in files if endswith(f, ".jl")]
    cuda_files = sort!(filter(f -> occursin("CUDABackend", read(joinpath(cuda_src_root, f), String)), cuda_src_files))
    @test !isempty(cuda_files)
    @test all(f -> f in cuda_files, filter(endswith("_cuda.jl"), cuda_src_files))
    if CUDA_TESTS_ACTIVE
        # Implied by the branch: `CUDA_TESTS_ACTIVE` IS
        # `_HAS_CUDA && CUDA.functional()` (2026-08-05_b audit, U17b-5). It
        # exists so this visibility testset is non-empty on a GPU host rather
        # than reporting zero assertions, which would read as "not run".
        @test Octopus.CUDA.functional()
    else
        # No count here on purpose. This message said "Nine" while the real
        # number had grown past twenty, because a hand-maintained tally of a set
        # that grows with every new CUDA testset has nothing to keep it honest
        # (2026-08-05_b audit, U20-11). The skipped testsets now announce
        # themselves individually in the summary's Broken column, which is the
        # count that cannot drift.
        @info """
        NO CUDA DEVICE: the GPU half of this suite did NOT run.
        Every CUDA-gated testset was skipped, including all CPU/CUDA parity
        checks; each reports itself as Broken/skipped in the summary below.
        A green run here says nothing about ANY CUDA path. $(length(cuda_files)) source
        files carry CUDABackend code (derived from the tree, not a hand list):
        $(join(cuda_files, ", "))
        -- and none of it ran.
        Run on a GPU host before trusting a CUDA change."""
        @test_skip "CUDA device not available -- GPU half of the suite skipped"
    end
end
@testset "Architecture integrity" begin
    metadata = validate_element_metadata(; throw_on_error=true)
    # Implied, not independent (2026-08-05_b audit, U17b-5):
    # `throw_on_error=true` already throws whenever `!passed`, so reaching this
    # line means it passed. Kept as documentation of intent; do not count it as
    # coverage.
    @test metadata.passed
    @test validate_configuration_metadata()
    # 2026-08-05_b audit, U12-3: the U3-4 repair totalized this validator's
    # solver and observer loops by walking the type tree, and stopped there --
    # execution policies and schedules kept hand-written tuples, so a new
    # concrete type was unchecked until someone edited an enumeration.
    # `PlaceholderPolicy` already sat outside the policy tuple, which showed the
    # omission was live rather than theoretical.
    #
    # The walk RECURSES, and that is the load-bearing part: the policy tree is
    # two deep (CUDAExecutionPolicy lives under AbstractGPUExecutionPolicy;
    # GPUExecutionPolicy beside it until the API cleanup, owner decision 6,
    # 2026-12-05), so a one-level `subtypes` guard would have walked past the
    # policy that matters most and still reported clean.
    let found = Octopus._concrete_octopus_subtypes(Octopus.AbstractExecutionPolicy)
        @test CUDAExecutionPolicy in found          # depth 2
        @test CPUThreadsExecutionPolicy in found    # depth 1
    end
    @test !isempty(Octopus._concrete_octopus_subtypes(Octopus.AbstractSchedule))

    snapshot_path = joinpath(pkgdir(Octopus), "docs", "registry_snapshot.md")
    @test registry_snapshot_markdown() == read(snapshot_path, String)

    # Every document under docs/ is reachable from docs/README.md, by its own
    # file name or by its directory's (the audit unit-report folders are
    # indexed as folders). The rule "every new document is in docs/README.md"
    # had no tripwire, and the soft-Gaussian wavefront record of 2026-09-04
    # sat unindexed for a day until the next session's design review noticed
    # (2026-09-04). Hidden directories (editor checkpoints) are skipped.
    # The directory shortcut is DECLARED, not inferred (2026-09-07). It read
    # `occursin(basename(root) * "/", index)`, meaning "some file's parent
    # directory name appears somewhere in the index". `history/` appears in
    # every one of the ~70 per-file links below it AND in its own section
    # heading, so that clause was true for every file under `docs/history/` and
    # not one of them was ever checked individually -- the largest documentation
    # directory, and the one this testset's own comment says it exists to
    # police. Measured when this was fixed: 94 files were indexed by name and 48
    # relied on the shortcut, all 48 in the two audit unit-report bundles that
    # genuinely are covered wholesale.
    #
    # No substring rule can separate "the index declares this directory covered"
    # from "the index links a file that lives in it", so the exemption is an
    # explicit marker in README.md. And a marker for a directory that no longer
    # exists FAILS, so the exemption list cannot outlive its subject -- the same
    # stale-exemption discipline the solver-option contract uses.
    let docs = joinpath(pkgdir(Octopus), "docs"),
        index = read(joinpath(docs, "README.md"), String),
        unindexed = String[],
        stale = String[]
        wholesale = Set{String}(String(m.captures[1]) for m in
            eachmatch(r"<!--\s*indexed-wholesale:\s*(\S+?)/?\s*-->", index))
        for d in sort!(collect(wholesale))
            isdir(joinpath(docs, d)) || push!(stale, d)
        end
        # Every FILE of every type, matched by its WHOLE relative path against
        # the index's link targets, never by basename (2026-10-18 audit
        # F-149/U28-4, U52-13): `endswith(f, ".md") || continue` left the two
        # history records that are not markdown (a `.txt` capture, a `.tsv`
        # benchmark table) outside the rule, and `occursin(f, index)` waved a
        # file through whenever any link named ANOTHER file of the same
        # basename -- 27 basenames are duplicated across the audit bundles,
        # four files passed only through someone else's link, and a newcomer
        # `U1_report.md` in a fresh directory would have passed the same way.
        # A wholesale marker covers its directory and the directories nested
        # in it (the bundles carry `bin/` subdirectories of probe scripts).
        targets = Set{String}(replace(String(split(String(m.captures[1]), '#')[1]), r"^\./" => "") for m in
            eachmatch(r"\]\(([^)\s]+)\)", index))
        covered(dir) = any(w -> dir == w || startswith(dir, w * "/"), wholesale)
        for (root, dirs, files) in walkdir(docs)
            filter!(d -> !startswith(d, "."), dirs)
            for f in files
                f == "README.md" && root == docs && continue
                rel = relpath(joinpath(root, f), docs)
                (rel in targets || covered(relpath(root, docs))) || push!(unindexed, rel)
            end
        end
        @test isempty(unindexed)
        isempty(unindexed) || @info "documents missing from docs/README.md" unindexed
        # and the other direction: no link target names a file that is not there
        dangling = sort!([t for t in targets if !startswith(t, "http") && !ispath(joinpath(docs, t))])
        @test isempty(dangling)
        isempty(dangling) || @info "docs/README.md links naming no file" dangling
        @test isempty(stale)
        isempty(stale) || @info "indexed-wholesale markers naming no directory" stale
        # The exemption is narrow: it must not have swallowed `history/` again.
        @test !("history" in wholesale)
        @test !isempty(wholesale)          # and the marker syntax still parses

        # The rule shown failing, on a synthetic index rather than by writing
        # into docs/: an index that merely LINKS files inside a directory must
        # not thereby exempt that directory (the old directory clause's hole),
        # and a link to ANOTHER file of the same basename must not index this
        # one (the old name clause's hole, F-149). Both holes of the old rule
        # are shown open and both closed by the path rule.
        let fake = "see [`a.md`](history/a.md) and [`U1_report.md`](bundle_a/U1_report.md) (`history/`)\n" *
                   "<!-- indexed-wholesale: bundle_a -->\n",
            old_rule(f, dir, idx) = occursin(f, idx) || occursin(dir * "/", idx),
            marks(idx) = Set{String}(String(m.captures[1]) for m in
                eachmatch(r"<!--\s*indexed-wholesale:\s*(\S+?)/?\s*-->", idx)),
            links(idx) = Set{String}(String(m.captures[1]) for m in eachmatch(r"\]\(([^)\s]+)\)", idx)),
            path_rule(rel, dir, idx) = rel in links(idx) || any(w -> dir == w || startswith(dir, w * "/"), marks(idx))
            @test old_rule("b.md", "history", fake)                  # the directory hole: waved through
            @test !path_rule("history/b.md", "history", fake)         # caught
            @test path_rule("history/a.md", "history", fake)          # named files still pass
            @test old_rule("U1_report.md", "fresh", fake)             # the basename hole: another directory's file of the same name
            @test !path_rule("fresh/U1_report.md", "fresh", fake)     # caught by the whole path
            @test path_rule("bundle_a/U1_report.md", "bundle_a", fake)
            # a declared directory is exempt, its nested directories with it
            # (what the audit bundles rely on), and an undeclared one is not
            @test path_rule("bundle_a/bin/x.jl", "bundle_a/bin", fake)
            @test !path_rule("bundle_b/x.jl", "bundle_b", fake)
        end
    end

    # Every directory under src/ has an ownership bullet in AGENTS.md's source
    # map. The map once named 7 of 13 directories (2026-08-05_b audit, U26-12;
    # docs/history/comprehensive_audit_2026_08_05_b_unit_reports/U26_report.md);
    # a hand-maintained count rots, so this derives the list from the tree --
    # the WHOLE tree (2026-10-18 audit F-191/U27-9: the walk read the top
    # level only while AGENTS.md states the rule for every directory, and
    # `src/tasks/strongstrong/` went unchecked). A nested directory passes
    # with a bullet of its own or named, as `<name>/`, inside its parent's
    # bullet paragraph; hidden directories (editor checkpoints) and
    # directories holding no source are skipped.
    agents_md = read(joinpath(pkgdir(Octopus), "AGENTS.md"), String)
    src_root = joinpath(pkgdir(Octopus), "src")
    # The bullet paragraph for `src/<dir>/`: its first line and the indented
    # continuation lines, up to the next bullet or a blank line.
    source_map_bullet(text, dir) = begin
        m = match(Regex("^- `src/" * dir * "/`:.*?(?=\\n- |\\n\\n|\\z)", "ms"), text)
        m === nothing ? nothing : m.match
    end
    source_map_names(text, dir) = source_map_bullet(text, dir) !== nothing ||
        (occursin("/", dir) && (parent = source_map_bullet(text, dirname(dir));
                                parent !== nothing && occursin("`" * basename(dir) * "/`", parent)))
    walked = String[]
    for (root, dirs, files) in walkdir(src_root)
        filter!(d -> !startswith(d, "."), dirs)
        root == src_root && continue
        any(f -> endswith(f, ".jl"), files) || continue
        push!(walked, relpath(root, src_root))
    end
    for d in walked
        @testset let d = d
            @test source_map_names(agents_md, d)
        end
    end
    @test "tasks/strongstrong" in walked          # the nested directory that motivated the walk is reached
    # The rule shown failing on a synthetic map: the old top-level check is
    # satisfied while the nested directory goes unnamed; the new one catches
    # it, accepts either way of naming it, and does not accept a mention
    # outside the parent's bullet.
    let fake = "- `src/tasks/`: workflow composition and execution.\n- `src/track/`: tracking.\n"
        @test occursin("- `src/tasks/`:", fake)
        @test !source_map_names(fake, "tasks/strongstrong")
        @test source_map_names(fake * "- `src/tasks/strongstrong/`: solvers.\n", "tasks/strongstrong")
        @test source_map_names("- `src/tasks/`: composition; `strongstrong/` holds the\n  solvers.\n",
                               "tasks/strongstrong")
        @test !source_map_names("- `src/tasks/`: composition.\n\n`strongstrong/` elsewhere.\n",
                                "tasks/strongstrong")
    end

    # `summarize_registry()` lists every category's CONCRETE members, as
    # AGENTS.md says; the registry and the snapshot's sections keep the
    # abstract taxonomy nodes, each with a description (2026-10-18 audit
    # F-191/U27-10: the summary listed `AbstractGPUExecutionPolicy` among six
    # policies and three abstract contract nodes among nineteen contracts, so
    # a consumer counting members from it over-counted). Derived from the
    # registry the summary consumes: the summary is exactly its concrete part.
    let s = summarize_registry(), reg = build_registry()
        for section in (:tracking_methods, :solvers, :policies, :contracts, :analyses, :tasks)
            members = getproperty(reg, section)
            @test Set(getproperty(s, section)) == Set(Octopus.name.(filter(!isabstracttype, members)))
        end
        @test any(isabstracttype, reg.policies) && any(isabstracttype, reg.contracts)   # the walk still carries the taxonomy
        @test !(:AbstractGPUExecutionPolicy in s.policies) && !(:AbstractPhysicsContract in s.contracts)
        @test occursin("`AbstractGPUExecutionPolicy`", registry_snapshot_markdown(reg))  # and the snapshot still publishes it
    end
end
@testset "every public configuration schema is exported" begin
    # `strong_strong_task_option_schema` was the only one that was not, so the
    # metadata the U3-5 fix added was reachable only by knowing the internal
    # name -- undiscoverable through the API every other configuration surface
    # uses (2026-08-05_b audit, U5-11). Derived from the module's own names, so
    # a new schema added without an export fails here.
    schema_names = filter(names(Octopus; all = true)) do n
        s = String(n)
        # `names(...; all=true)` also lists each function's `#name` method-table
        # binding and any `_`-prefixed internal, neither of which is a surface.
        endswith(s, "_option_schema") && !startswith(s, "#") && !startswith(s, "_")
    end
    exported = Set(names(Octopus))
    @test length(schema_names) >= 8
    for n in schema_names
        @test n in exported
    end
    @test :strong_strong_task_option_schema in exported
    # (:luminosity_path, :luminosity_append) until 2026-08-17, when phase 2
    # of the unification retired the keywords; (:luminosity, :artifact)
    # through the run artifact's step 1; and (:artifact,) alone since step 4
    # retired the text observer (2026-08-18): the artifact IS the output.
    # `machine` joined in API migration stage 5 (the provenance option, ruling 30);
    # `loss_report` in plan step 4 (owner decision 18, the TrackingTask's switch per beam).
    @test keys(strong_strong_task_option_schema()) == (:artifact, :loss_report, :machine, :reference_programs)
    # The TrackingTask twin (2026-09-07). Same shape as the line above: a new
    # public task option is invisible until it appears in the schema.
    # `artifact` and `loss_report` joined 2026-10-16 (neighbour audit S4-10:
    # both were public keywords with no schema entry).
    @test keys(tracking_task_option_schema()) ==
          (:record_turn_times, :luminosity_tracking, :artifact, :loss_report, :machine, :reference_program)   # `machine`: stage 5
    # The public validator uses the same checker. Inject both omissions
    # and extras, including delegated fields that pass a schema-to-field test.
    ip = StrongStrongCollision(:probe)
    for (task, schema) in ((TrackingTask(()), tracking_task_option_schema()),
                           (StrongStrongTask((ip,), (ip,)), strong_strong_task_option_schema()))
        check = s -> Octopus._task_metadata_errors(task, s)
        @test isempty(check(schema))
        missing = Base.structdiff(schema, (; loss_report=nothing))
        @test any(occursin("loss_report is missing", e) for e in check(missing))
        for key in (:policy, :bogus)
            extra = merge(schema, NamedTuple{(key,)}((schema.artifact,)))
            @test any(occursin("$key is not a task option", e) for e in check(extra))
        end
    end
end
@testset "No method grows a Core.Box outside the argued allowlist" begin
    # The concurrency sweep (archived todo row): two of the three 2026-08-03
    # threading defects were one Julia trap -- a name assigned both in a `do`
    # block and its enclosing function is one shared Core.Box across every
    # worker. The sweep is on LOWERED code because a text sweep gave six
    # false positives and missed a real one. Every current box is serial
    # except one, argued below; a NEW box anywhere fails this test and must
    # either be fixed or argued onto the list.
    expr_has_box(x) = x isa GlobalRef ? (x.mod === Core && x.name === :Box) :
                      x isa Expr ? any(expr_has_box, x.args) : false
    clean_name(m) = begin
        s = String(m.name)
        startswith(s, "#") || return s
        parts = split(s, '#'; keepempty=false)
        isempty(parts) ? s : String(parts[1])
    end
    allowed = Set([
        # serial file I/O
        ("read_beam_coordinates", "Beam.jl"),
        # (`_initialize_moment_file!` left with the legacy moment observers on
        # 2026-08-11 and sat here unhit until the 2026-10-18 audit, F-214/U33-2;
        # the used-entry tripwire below retires the next one on the spot.)
        # serial contract validation helpers
        ("validate", "Contracts.jl"),
        ("_contract_default_initial_rep", "Contracts.jl"),
        # serial constructor (branch-reassigned locals captured by ntuple lambdas)
        ("GaussianStrongBeam", "strong_beam.jl"),
        # one-shot adapter activation; self-recursive local closures
        ("_activate_symbolics_adapter!", "symbolic.jl"),
        # `_spectral_collide_longitudinal!` was THE one concurrent-closure box
        # (the per-batch luminosity accumulator, read through typeof inside
        # the worker closure and written outside it, argued benign in audit
        # parts 1 and 6). It left this list 2026-09-04: the fold now runs after
        # the closures, by collision position, and the sweep finds no box.
    ])
    offenders = String[]
    hit = Set{Tuple{String,String}}()
    seen = Set{Method}()
    # Enumerate over EVERY loaded module's bindings, not just Octopus's own
    # (2026-08-05_b audit, U18-1). `names(Octopus)` cannot reach a method
    # Octopus adds to a generic owned by another module -- the binding lives in
    # Base or Adapt, so `getfield(Octopus, name)` never yields the function even
    # though `m.module === Octopus` holds for the method. Measured: 2224
    # methods seen that way against 2494 with `m.module === Octopus`, a
    # 270-method blind spot covering `Base.show` (7), `Base.==` (5),
    # `Base.getindex` (5), `Base.hash` (5), the arithmetic operators (12), the
    # property interface (12), `Adapt.adapt_structure` (3) and more. None of
    # them carries a box today, so the sweep was blind rather than wrong -- but
    # a box added to `Base.show(io, ::Beam)` tomorrow would have been invisible
    # to the tripwire that exists to catch exactly that.
    scan_modules = Module[Octopus]
    for name in names(Main; all=true, imported=true)
        isdefined(Main, name) || continue
        v = try getfield(Main, name) catch; continue end
        v isa Module && !(v in scan_modules) && push!(scan_modules, v)
    end
    for M in (Base, Core, Main), name in names(M; all=true, imported=true)
        isdefined(M, name) || continue
        v = try getfield(M, name) catch; continue end
        v isa Module && !(v in scan_modules) && push!(scan_modules, v)
    end
    candidates = Any[]
    for M in scan_modules, name in names(M; all=true, imported=true)
        isdefined(M, name) || continue
        f = try getfield(M, name) catch; continue end
        f isa Union{Function,Type} || continue
        f isa Core.Builtin && continue
        push!(candidates, f)
    end
    # methods(typeof(worker)) lists constructors. Captured closures also
    # have a call method, which can itself introduce a box. Enumerate those
    # signatures by their module-local callable types in the current world.
    call_methods(F) = (match.method for match in
                       Base._methods_by_ftype(Tuple{F,Vararg{Any}}, -1, Base.get_world_counter()))
    captured = Set{Method}()
    for name in names(Octopus; all=true)
        isdefined(Octopus, name) || continue
        F = getfield(Octopus, name)
        F isa Type && F <: Function && parentmodule(F) === Octopus || continue
        for m in call_methods(F)
            m.module === Octopus && push!(captured, m)
        end
    end
    for f in candidates
        ms = try
            methods(f)
        catch
            continue
        end
        for m in ms
            m.module === Octopus && push!(seen, m)
        end
    end
    @test any(m -> occursin("_track_fused_luminous!", string(m.name)), setdiff(captured, seen))
    nmethods = length(seen)
    union!(seen, captured)
    for m in seen
        ci = try
            Base.uncompressed_ir(m)
        catch
            continue
        end
        ci === nothing && continue
        any(expr_has_box, ci.code) || continue
        file = basename(String(m.file))
        file == "none" && continue          # @generated bodies: compile-time, serial
        if (clean_name(m), file) in allowed
            push!(hit, (clean_name(m), file))
            continue
        end
        push!(offenders, "$(m.name) @ $(file):$(m.line)")
    end
    # Ratcheted to the structural count (U18-1): 2494 methods have
    # `m.module === Octopus`, against the 2224 the binding-based enumeration
    # could reach. `> 2000` tolerated losing the entire 270-method blind spot
    # without a word.
    @test nmethods >= 2450             # the sweep actually swept, and widely
    @test isempty(offenders)
    isempty(offenders) || foreach(o -> @info("new Core.Box: " * o), offenders)
    # Every allowlist entry was HIT (2026-10-18 audit F-214/U33-2): a box that
    # left the tree leaves the list, so an argued exemption cannot outlive its
    # box and blanket a future function of the same name.
    @testset let unused_allowlist_entries = sort!(collect(setdiff(allowed, hit)))
        @test isempty(unused_allowlist_entries)
    end
    # The detector itself, fed a known box and a known non-box in THIS process
    # (the same audit: `expr_has_box` had never been shown a defect): a local
    # assigned inside a closure AND outside it is one shared `Core.Box`; a
    # `Ref` written the same way is not.
    function corebox_positive(n)
        acc = 0
        f = () -> (acc += n)
        f(); acc += 1
        return acc
    end
    function corebox_negative(n)
        acc = Ref(0)
        f = () -> (acc[] += n)
        f(); acc[] += 1
        return acc[]
    end
    # Confirm that the signature lookup sees a real captured box.
    @test any(m -> any(expr_has_box, Base.uncompressed_ir(m).code),
              call_methods(typeof(corebox_positive)))
    @test any(expr_has_box, Base.uncompressed_ir(only(methods(corebox_positive))).code)
    @test !any(expr_has_box, Base.uncompressed_ir(only(methods(corebox_negative))).code)
end
@testset "Every export is documented" begin
    # 76 of 335 exports lacked documentation when the 2026-08-05 audit swept
    # them (U13-5); the sweep also found ten exports whose complete
    # docstrings had silently DETACHED because a comment line sat between
    # the docstring and the definition — on this Julia that attaches the
    # docs to nothing, with no warning. This keeps both classes closed: a
    # new undocumented export and a docstring detached by a later comment
    # both land here by name.
    undocumented = [n for n in names(Octopus)
                    if n !== :Octopus && occursin("No documentation found",
                        string(Base.Docs.doc(Base.Docs.Binding(Octopus, n))))]
    @test isempty(undocumented)
end
@testset "Observer schema keys must name public fields" begin
    # U4-18, re-enabled 2026-09-07. `validate_configuration_metadata` compares
    # each observer's schema keys against its `configuration_report` entry
    # names. That is REAL for the two observers with hand-written reports and an
    # IDENTITY for `BPMObserver`, whose report is built by iterating the same
    # `_BPM_OBSERVER_OPTION_SCHEMA` const the schema accessor returns
    # (BPMObserver.jl:412 and :416) -- both sides are `keys` of one object, so
    # it passes for any schema, correct or not.
    #
    # The coverage that comparison cannot give a derived report is a FIELD
    # check, which was tried in 2026-08 and reverted because three observers
    # then exposed `capacity` while storing `buffer_capacity`. Those observers
    # were deleted and the option retired, so it is back -- and this is the
    # check being shown to fail, which is the whole point of the row.
    @test validate_configuration_metadata()
    try
        @eval Octopus observer_option_schema(::Type{BPMObserver}) =
            merge(_BPM_OBSERVER_OPTION_SCHEMA,
                  (not_a_field = ConfigurationOptionMeta(Int, 0, "injected probe"),))
        err = try
            validate_configuration_metadata()
            ""
        catch e
            sprint(showerror, e)
        end
        @test occursin("BPMObserver schema keys are not fields", err)
        @test occursin("not_a_field", err)
    finally
        @eval Octopus observer_option_schema(::Type{BPMObserver}) =
            _BPM_OBSERVER_OPTION_SCHEMA
    end
    @test validate_configuration_metadata()       # restored
end
@testset "The module precompiles without overwriting its own methods" begin
    # Part 6 §8.7: a same-signature method silently overwrote another, PASSED
    # the full suite (both methods behaved identically), and was caught only
    # by accident when an unrelated verification happened to load the package
    # in a fresh process. This guard makes that check deliberate. Two
    # subtleties bought by measurement: a plain runtime `include` is SILENT
    # about overwrites on this Julia, so the guard must force an actual
    # precompile (`Base.compilecache` is unconditional); and the driver can
    # exit 0 even when the worker reports the collision, so the assertion is
    # on the message, not the exit code. Costs one full precompile (~1 min).
    #
    # The probe compiles into a depot of its own (2026-11-28; record
    # docs/history/ci_segfault_root_cause_2026_11_28.md, the closed "CI segfault" row).
    # `Base.compilecache` writes into DEPOT_PATH[1] under a name keyed by the
    # project, the julia binary, the flags and the preferences -- the name this
    # process loaded its own Octopus image from -- so the probe REPLACED, on
    # disk, the package image this process has mapped. Julia's package images
    # carry no .eh_frame_hdr, so libunwind re-opens the image FILE for every
    # lookup into it and takes `.eh_frame`'s address from the new build: every
    # later backtrace through Octopus code walked the old build's bytes at the
    # new build's offset, and a walk that met unmapped memory killed the test
    # process with every signal blocked -- signal 11 and no Julia banner, the
    # intermittent CI death of run 504 and the local F-244. The pins after the
    # probe are the regression check: it compiled, into its own depot, and no
    # Octopus cache file in this process's depots changed (by inode and size:
    # a rewrite lands under a new inode; loading `touch`es a .ji's mtime).
    caches(dirs) = Set((path, stat(path).inode, stat(path).size)
                       for dir in dirs if isdir(dir) for path in joinpath.(dir, readdir(dir)))
    cachedir(depot) = joinpath(depot, "compiled", "v$(VERSION.major).$(VERSION.minor)", "Octopus")
    probe_depot = mktempdir()
    before = caches(cachedir.(DEPOT_PATH))
    prog = "Base.compilecache(Base.identify_package(\"Octopus\"))"
    err = IOBuffer()
    cmd = addenv(`$(Base.julia_cmd()) --startup-file=no --project=$(pkgdir(Octopus)) -e $prog`,
                 "JULIA_DEPOT_PATH" => join([probe_depot; DEPOT_PATH], Sys.iswindows() ? ';' : ':'))
    p = run(pipeline(cmd, stderr=err, stdout=devnull); wait=false)
    stopped = wait_or_kill(p, 600; label="precompile probe", out=err)
    text = String(take!(err))
    @test stopped.ok
    @test !occursin("Method overwriting is not permitted", text)
    @test !occursin(r"Method definition .* overwritten", text)
    @test any(c -> endswith(c[1], ".ji"), caches([cachedir(probe_depot)]))   # it compiled, into its own depot
    @test symdiff(caches(cachedir.(DEPOT_PATH)), before) == Set()          # and left this process's images alone
    rm(probe_depot; recursive=true, force=true)
end
# The U12-8 control's scratch friendly constructor (owner decision 10, 2026-12-05): a type of its own that
# BUILDS THE WRONG ELEMENT (a drift), so the control no longer claims `DriftSpec`, which
# `register_element_meta!` now refuses before anything changes.
struct _U12_8ProbeSpec
    _U12_8ProbeSpec(; kwargs...) = DriftSpec(; kwargs...)
end
@testset "Metadata queries and the validator check declarations, not themselves" begin
    # Audit part 7, K2/K3/K5/K6/K8.

    # K2: the three named-strength thin constructors build bit-identical
    # runtimes to the PTC-validated ThinMultipoleSpec spellings, which is what
    # justifies their PTCConsistencyContract declaration transitively -- the
    # PTC table exercises thin_multipole, and these are the same runtime.
    same(x, y) = typeof(x) == typeof(y) &&
        all(getfield(x, f) == getfield(y, f) for f in fieldnames(typeof(x)))
    let a = 0.037
        @test same(compile_runtime(ThinDipoleSpec(k0l=a)),
                   compile_runtime(ThinMultipoleSpec(knl=(a,))))
        @test same(compile_runtime(ThinDipoleSpec(k0sl=a)),
                   compile_runtime(ThinMultipoleSpec(ksl=(a,))))
        @test same(compile_runtime(ThinQuadrupoleSpec(k1l=a)),
                   compile_runtime(ThinMultipoleSpec(knl=(0.0, a))))
        @test same(compile_runtime(ThinQuadrupoleSpec(k1sl=a)),
                   compile_runtime(ThinMultipoleSpec(ksl=(0.0, a))))
        @test same(compile_runtime(ThinSextupoleSpec(k2l=a)),
                   compile_runtime(ThinMultipoleSpec(knl=(0.0, 0.0, a))))
        @test same(compile_runtime(ThinSextupoleSpec(k2sl=a)),
                   compile_runtime(ThinMultipoleSpec(ksl=(0.0, 0.0, a))))
    end

    # K5: list-returning queries hand out copies; mutating one must not
    # corrupt the registry.
    let c = required_contracts(ElementSpec{:sbend})
        push!(c, Int64)
        @test !(Int64 in required_contracts(ElementSpec{:sbend}))
        @test validate_element_metadata().passed
    end

    # K8: a line has no tracking method of its own; an explicit request is
    # rejected rather than silently discarded.
    let line = BeamLine("L", DriftSpec(L=1.0))
        @test compile_runtime(line) isa Octopus.CompositeLine
        @test_throws ArgumentError compile_runtime(line, Symplectic6DMap())
    end

    # K3/K6: probe metas registered temporarily, removed afterwards so the
    # snapshot test still sees only the real registry.
    registry_saved = _element_registry_state()
    try
        # K6: friendly_constructor = nothing is permitted metadata and must
        # be reported, not crash snapshot generation.
        Octopus.register_element_meta!(Octopus.ElementMeta(;
            kind=:k6_probe, spec_type=ElementSpec{:k6_probe},
            friendly_constructor=nothing,
            example=ElementSpec{:k6_probe}(Dict{Symbol,Any}())))
        @test occursin("(no friendly constructor)", registry_snapshot_markdown())

        # K3: the injected-defect scenario that used to validate clean -- a
        # meta whose contract is not a contract, whose analysis is not an
        # analysis, and whose example cannot compile -- must now FAIL.
        Octopus.register_element_meta!(Octopus.ElementMeta(;
            kind=:k3_liar, spec_type=ElementSpec{:k3_liar},
            tracking_methods=[Symplectic6DMap], runtime_type=Octopus.LatticeMagnet,
            contracts=[Int64], analyses=[String],
            example=ElementSpec{:k3_liar}(Dict{Symbol,Any}())))
        r = validate_element_metadata()
        @test !r.passed
        @test any(e -> occursin("k3_liar", e) && occursin("not an AbstractContract", e), r.errors)
        @test any(e -> occursin("k3_liar", e) && occursin("not an AbstractAnalysis", e), r.errors)
        @test any(e -> occursin("k3_liar", e) && occursin("does not compile", e), r.errors)
    finally
        _restore_element_registry!(registry_saved)
    end
    @test validate_element_metadata().passed      # registry restored

    # U12-6, closed 2026-09-07: `ParamMeta.unit` was free text, and it is not
    # decoration -- `_perturb_is_physical` (Contracts.jl) reads
    # `pmeta.unit in ("m", "rad")` to choose whether the parameter-effectiveness
    # contract perturbs an integer-declared parameter physically or by an
    # enum-style step. A misspelt unit therefore downgrades a physical parameter
    # to a weaker probe SILENTLY, with the contract still passing. It now draws
    # from `ALLOWED_PARAM_UNITS`, and this is that check shown failing.
    try
        Octopus.register_element_meta!(Octopus.ElementMeta(;
            kind=:u12_6_probe, spec_type=ElementSpec{:u12_6_probe},
            runtime_type=Octopus.LatticeMagnet,
            parameters=(bogus=Octopus.ParamMeta(; unit="furlong", meaning="probe"),),
            example=ElementSpec{:u12_6_probe}(Dict{Symbol,Any}())))
        r = validate_element_metadata()
        @test !r.passed
        @test any(e -> occursin("u12_6_probe", e) &&
                       occursin("unrecognised unit", e) &&
                       occursin("furlong", e), r.errors)
    finally
        _restore_element_registry!(registry_saved)
    end
    @test validate_element_metadata().passed      # registry restored

    # U12-8, repaired 2026-09-07. The three friendly-constructor checks
    # (schema, construction_help, example kind) were TAUTOLOGIES: every
    # accessor they used is `_element_meta_or_nothing(x)` followed by a field
    # read, and the spec type and the friendly constructor are registered to the
    # SAME `ElementMeta`, so each compared one field of one object with itself.
    # They could not fail for any content while claiming the friendly
    # constructor had been checked against the raw spec.
    #
    # The pair that replaced them must reject the defect the old three passed:
    # a friendly constructor whose table binding is perfectly consistent but
    # which BUILDS THE WRONG ELEMENT. `_U12_8ProbeSpec` builds `ElementSpec{:drift}`;
    # declaring it as the friendly constructor of another kind is exactly that.
    # Until 2026-12-05 the control declared `DriftSpec` itself, which took over the
    # drift's registry entry and class form (the restore below had to reinstall
    # both); owner decision 10 refuses that claim at registration, so the control
    # has a scratch type of its own, and the table-binding half (1) is staged in
    # the table itself, since the alias door refuses it too (lead R2-5).
    try
        Octopus.register_element_meta!(Octopus.ElementMeta(;
            kind=:u12_8_probe, spec_type=ElementSpec{:u12_8_probe},
            runtime_type=Octopus.LatticeMagnet,
            friendly_constructor=_U12_8ProbeSpec,
            example=ElementSpec{:u12_8_probe}(Dict{Symbol,Any}(:L => 1.0))))
        r = validate_element_metadata()
        @test !r.passed
        # (2) what the constructor BUILDS -- the non-circular half.
        @test any(e -> occursin("u12_8_probe", e) &&
                       occursin("builds drift, not the declared", e), r.errors)
        # (1) the table binding. The alias door refuses handing the probe's type
        # to the drift (the API cleanup's neighbour review, lead R2-5: until then it
        # rebound silently, which is how this control staged the hazard), so the
        # rebinding is staged in the table itself, and the validator still names it.
        before = Octopus.ELEMENT_META_BY_FRIENDLY_TYPE[_U12_8ProbeSpec]
        alias_err = try; Octopus.register_friendly_alias!(_U12_8ProbeSpec, :drift); nothing; catch e; e; end
        @test alias_err isa ArgumentError && occursin("is the friendly constructor of kind :u12_8_probe", sprint(showerror, alias_err))
        @test Octopus.ELEMENT_META_BY_FRIENDLY_TYPE[_U12_8ProbeSpec] === before        # nothing changed
        @test Octopus.register_friendly_alias!(RBendSpec, :sbend).kind === :sbend      # the shipped alias, a no-op
        Octopus.ELEMENT_META_BY_FRIENDLY_TYPE[_U12_8ProbeSpec] = Octopus.element_meta(:drift)
        r = validate_element_metadata()
        @test any(e -> occursin("friendly_constructor _U12_8ProbeSpec resolves to ElementMeta drift", e), r.errors)
    finally
        _restore_element_registry!(registry_saved)
    end
    @test Octopus.ELEMENT_META_BY_FRIENDLY_TYPE[DriftSpec].kind === :drift   # never touched
    @test validate_element_metadata().passed      # registry restored again
end

# The U12-8 probe's restore, checked from OUTSIDE its block (the class form is
# a method the registration `@eval`s, so the same block would see its own
# world). Since 2026-11-26 `register_element_meta!` also installs the class
# form (`_install_class_form!`, R11 of the machine-description follow-ups):
# registering the probe with `DriftSpec` as its friendly constructor rebound
# `DriftSpec(template; ...)` to derive a `u12_8_probe`, a method no registry
# container holds and the probe's four-container restore never reinstalled.
# Unnoticed in the single-file suite, where every consumer of the drift's
# class form ran before the probe; red on 2026-11-27 when the split put this
# sweep first and "Machine description: the class form derives a spec from a
# template of its kind ..." walked the registry after it.
@testset "The U12-8 probe leaves the drift's class form as it found it" begin
    d = DriftSpec(DriftSpec(L=1.0); name="u12_8_after")
    @test Octopus.kind(d) === :drift && getparam(d, :name) == "u12_8_after"
    @test Octopus.ELEMENT_META_BY_FRIENDLY_TYPE[DriftSpec].kind === :drift
end
# Owner decision 10 (2026-12-05; record docs/history/owner_decisions_2026_12_05.md, section 5.3): a kind
# declaring a friendly constructor another kind owns is refused at registration, before anything changes --
# no container written, no class form installed -- and the message names both kinds and the type. Measured
# on the unchanged source (3e67513): the registration passed silently, `ELEMENT_META_BY_FRIENDLY_TYPE[DriftSpec]`
# named the new kind and `DriftSpec(template; name)` refused every drift template.
@testset "register_element_meta! refuses a second kind's claim on a friendly type before anything changes (owner decision 10)" begin
    snapshot() = (kinds=copy(Octopus.ELEMENT_META_BY_KIND), specs=copy(Octopus.ELEMENT_META_BY_SPEC_TYPE),
                  friendly=copy(Octopus.ELEMENT_META_BY_FRIENDLY_TYPE), registered=copy(Octopus.REGISTERED_ELEMENT_SPECS),
                  drift_methods=length(methods(DriftSpec)))
    before = snapshot()
    logs, err = Test.collect_test_logs() do
        try
            Octopus.register_element_meta!(Octopus.ElementMeta(;
                kind=:my_kicker, spec_type=ElementSpec{:my_kicker},
                friendly_constructor=DriftSpec,              # the copy-paste mistake of record section 5.3
                tracking_methods=[Symplectic6DMap], example=nothing))
            nothing
        catch e
            e
        end
    end
    @test err isa ArgumentError
    @test sprint(showerror, err) ==
          "ArgumentError: register_element_meta!: kind :my_kicker declares friendly_constructor = DriftSpec, which kind " *
          ":drift already owns; the registration would take over DriftSpec's registry entry and its class form " *
          "DriftSpec(template; ...), which would then refuse every drift template. Refused before anything changed " *
          "(no container written, no class form installed; owner decision 10, 2026-12-05). Give :my_kicker a " *
          "constructor of its own (friendly_constructor = YourSpec), or friendly_constructor = nothing"
    @test isempty(logs)
    after = snapshot()
    @test after.kinds == before.kinds && after.specs == before.specs && after.friendly == before.friendly &&
          after.registered == before.registered && after.drift_methods == before.drift_methods
    # The same kind keeps its own type: the check passes it (a re-registration is the U12-7 warning's to judge).
    @test Octopus._refuse_friendly_type_claim(Octopus.ELEMENT_META_BY_KIND[:drift]) === nothing
end
# ... and checked from OUTSIDE that block (the class form is an `@eval`ed method, a world-age matter inside it).
@testset "A refused friendly-type claim leaves the drift's class form and the registry as it found them" begin
    template = DriftSpec(L=1.0)
    d = DriftSpec(template; name="d_after")
    @test Octopus.kind(d) === :drift && getparam(d, :name) == "d_after" && getparam(d, :L) == 1.0
    @test Octopus.ELEMENT_META_BY_FRIENDLY_TYPE[DriftSpec].kind === :drift
    @test !haskey(Octopus.ELEMENT_META_BY_KIND, :my_kicker) && !(ElementSpec{:my_kicker} in Octopus.REGISTERED_ELEMENT_SPECS)
    @test validate_element_metadata().passed
end
# The element registry's one save and restore (`_element_registry_state`, `_restore_element_registry!`,
# common.jl; the hygiene batch, 2026-12-06) replaced the suite's hand-listed restores (the five sibling
# sites of the 2026-10-23 batch 4b record, section 4, and two later twins). Its containers are derived
# from the registering functions' source; this holds them to an independent measurement -- every
# constant container of Octopus compared before and after a scratch registration -- holds the restore
# to the state before it, shows the rule failing on each container a derivation could omit, and sweeps
# the suite's `finally` blocks for a hand-written restore of a registry container.
struct _RegistryRestoreProbe end
@testset "The element registry's save and restore cover every container a registration writes" begin
    every = [n for n in names(Octopus; all=true) if isdefined(Octopus, n) && isconst(Octopus, n) &&
             getfield(Octopus, n) isa Union{AbstractDict,AbstractVector,AbstractSet}]
    before = Dict(n => copy(getfield(Octopus, n)) for n in every)
    changed() = sort!([n for n in every if !isequal(before[n], getfield(Octopus, n))])
    unrestored(derived, written) = sort!(collect(setdiff(written, derived)))
    saved = _element_registry_state()
    written = Symbol[]
    try
        Octopus.register_element_meta!(Octopus.ElementMeta(;
            kind=:registry_restore_probe, spec_type=ElementSpec{:registry_restore_probe},
            friendly_constructor=_RegistryRestoreProbe, runtime_type=Octopus.LatticeMagnet,
            example=ElementSpec{:registry_restore_probe}(Dict{Symbol,Any}(:L => 1.0))))
        written = changed()
    finally
        _restore_element_registry!(saved)
    end
    @testset let written = written, derived = _ELEMENT_REGISTRY_CONTAINERS
        @test length(written) >= 3                                   # anti-vacuity: the registration wrote
        @test unrestored(_ELEMENT_REGISTRY_CONTAINERS, written) == Symbol[]
        @test changed() == Symbol[]                                  # and the restore put every one back
    end
    for c in written                                                 # the rule, shown failing on each omission
        @test unrestored(filter(!=(c), _ELEMENT_REGISTRY_CONTAINERS), written) == [c]
    end
    @test validate_element_metadata().passed
    # No suite file restores a registry container by hand in a `finally` block (through the parser).
    names_container(x) = x isa Symbol ? x in _ELEMENT_REGISTRY_CONTAINERS :
                         x isa QuoteNode ? names_container(x.value) : x isa Expr && any(names_container, x.args)
    function hand_restores!(out, x, where)
        x isa Expr || return out
        x.head === :try && length(x.args) >= 4 && names_container(x.args[4]) && push!(out, where)
        foreach(a -> hand_restores!(out, a, where), x.args)
        return out
    end
    found = String[]
    for f in _SUITE_FILES, u in suite_units(read(joinpath(_suite_dir(), f), String); filename=f)
        hand_restores!(found, u.expr, "$(f):$(u.first) $(u.name)")
    end
    @test found == String[]
    @test hand_restores!(String[], Meta.parse("try; nothing; finally; delete!(Octopus.ELEMENT_META_BY_KIND, :k); end"),
                         "synthetic") == ["synthetic"]
end
# `@allocated` reads a process-wide counter (common.jl, `least_allocated`; the stage 2 follow-ups,
# 2026-12-06): every allocation pin of the suite reads the least of several measurements through the one
# helper, or sits on `_ALLOCATED_EXEMPT` with its reason. Through the parser, every `@allocated` (any
# module's spelling) of every suite file: outside the helper's own definition, each is an exemption, and
# each exemption names a site that exists. Shown failing on a synthetic bare site; the helper shown to
# take the least of its readings.
@testset "Every allocation pin reads the least of several measurements, or is exempt by name with its reason" begin
    is_allocated(m) = m === Symbol("@allocated") ||
                      (m isa Expr && m.head === :. && m.args[end] isa QuoteNode && m.args[end].value === Symbol("@allocated"))
    defname(sig) = sig isa Expr && sig.head in (:where, :(::)) ? defname(sig.args[1]) :
                   sig isa Expr && sig.head === :call ? sig.args[1] : nothing
    function sites!(out, x, file, in_helper)
        x isa Expr || return out
        x.head === :macrocall && is_allocated(x.args[1]) &&
            push!(out, (file=file, expr=string(x.args[end]), in_helper=in_helper))
        in_helper |= x.head in (:function, :(=)) && length(x.args) == 2 && defname(x.args[1]) === :least_allocated
        foreach(a -> sites!(out, a, file, in_helper), x.args)
        return out
    end
    exempt(s) = any(e -> e.file == s.file && e.expr == s.expr, _ALLOCATED_EXEMPT)
    found = []
    for f in vcat("common.jl", _SUITE_FILES), u in suite_units(read(joinpath(_suite_dir(), f), String); filename=f)
        sites!(found, u.expr, f, false)
    end
    helper_sites = filter(s -> s.in_helper, found)          # the helper's own readings, with and without `setup`
    @test !isempty(helper_sites) && all(s -> s.file == "common.jl", helper_sites)
    @test [s for s in found if !s.in_helper && !exempt(s)] == []
    for e in _ALLOCATED_EXEMPT
        @testset let exemption = e.expr
            @test any(s -> s.file == e.file && s.expr == e.expr, found) && length(e.reason) > 40
        end
    end
    bare = sites!([], Meta.parse("x = Octopus.CUDA.@allocated f(y)"), "synthetic.jl", false)
    @test length(bare) == 1 && !exempt(only(bare))
    # the least of its readings: a call that allocates on its first reading only reads zero
    k = Ref(0)
    first_only() = (k[] += 1; k[] == 1 ? sum(zeros(10^5)) : 0.0)
    @test least_allocated(first_only) == 0 && k[] == 3
    @test least_allocated(() -> zeros(10^5); readings=2) >= 8 * 10^5
    @test_throws ArgumentError least_allocated(() -> nothing; readings=0)
    # `setup` (plan step 5b, R2-6): it runs before every reading, outside the window, and each reading's call
    # gets the state its own setup made; what the call allocates is still read
    made = Ref(0)
    @test least_allocated(s -> (s[] == 0 || error("a reading saw another reading's state"); s[] += 1; nothing);
                          setup=() -> (made[] += 1; zeros(10^5); Ref(0))) == 0 && made[] == 3
    @test least_allocated(s -> zeros(10^5); setup=() -> nothing) >= 8 * 10^5
end
@testset "No watchdog sends a launched process SIGTERM: a Timer callback that kills uses SIGKILL (CI run 522)" begin
    # CI run 522 (plan step 9b): the MPI seam's watchdog was `Timer(1800) do _;
    # process_running(proc) && kill(proc); end`, i.e. SIGTERM to `mpiexec`, which a
    # process may ignore and on which Julia starts a graceful exit that can stall
    # (docs/experiences.md, "Julia's first SIGTERM is a graceful exit that can
    # stall"); the pattern was hand-copied into five suite sites, the PIC
    # multi-process contract and a profiling driver. Every bounded wait now goes
    # through `Octopus._wait_or_kill` (the suite's `wait_or_kill`, common.jl). This
    # sweep reads every `.jl` file of the package's code, tests, validation,
    # profiling and examples through the parser and fails any `Timer` whose
    # callback (a `do` block or a `->` argument) sends a kill with no signal or
    # with SIGTERM: `kill(p)`, `kill(p, SIGTERM)`, `kill(p, 15)`, or
    # `ccall(:kill, ...)` with SIGTERM or 15. A callback passed by name is not
    # followed (a stated limit; the tree has none).
    is_name(f, name) = f === name || (f isa Expr && f.head === :. && f.args[end] == QuoteNode(name))
    is_sigterm(a) = a === :SIGTERM || a == 15 || is_name(a, :SIGTERM)
    function soft_kill(x)
        x isa Expr || return false
        if x.head === :call
            args = [a for a in x.args[2:end] if !(a isa Expr && a.head === :parameters)]
            is_name(x.args[1], :kill) && (length(args) == 1 || (length(args) >= 2 && is_sigterm(args[2]))) && return true
            x.args[1] === :ccall && !isempty(args) && args[1] == QuoteNode(:kill) && is_sigterm(args[end]) && return true
        end
        return any(soft_kill, x.args)
    end
    function timer_sites!(sites, x, file, line)
        x isa Expr || return sites
        # a `do` block's callback is the :do's second argument (its call holds no `->`); a `->` argument
        # is the other form
        lambdas = x.head === :call && is_name(x.args[1], :Timer) ? [a for a in x.args[2:end] if a isa Expr && a.head === :->] : []
        timer = x.head === :do && x.args[1] isa Expr && x.args[1].head === :call && is_name(x.args[1].args[1], :Timer) ? x.args[2] :
                isempty(lambdas) ? nothing : Expr(:block, lambdas...)
        timer === nothing || push!(sites, (file=file, line=line[], kills=soft_kill(timer)))
        for a in x.args
            a isa LineNumberNode ? (line[] = a.line) : timer_sites!(sites, a, file, line)
        end
        return sites
    end
    scan(text, file) = timer_sites!(NamedTuple[], Meta.parseall(text; filename=file), file, Ref(0))
    root = pkgdir(Octopus)
    files = [joinpath(d, f) for top in ("src", "ext", "test", "validation", "profiling", "examples")
             if isdir(joinpath(root, top)) for (d, _, fs) in walkdir(joinpath(root, top)) for f in fs if endswith(f, ".jl")]
    sites = reduce(vcat, (scan(read(f, String), relpath(f, root)) for f in files); init=NamedTuple[])
    @test length(files) >= 200                                       # the tree was read, not an empty walk
    # The helper's own timers are found (the sweep sees `Timer` sites at all) and kill nothing
    @test count(s -> s.file == joinpath("src", "contracts", "Contracts.jl"), sites) >= 2
    @test [string(s.file, ":", s.line) for s in sites if s.kills] == String[]
    # Shown failing: the pattern CI run 522 hung on, and its spellings, are each found; SIGKILL is not
    soft = ["watchdog = Timer(1800) do _\n    process_running(proc) && kill(proc)\nend",
            "Timer(_ -> kill(p, Base.SIGTERM), 5)",
            "Base.Timer(5) do _\n    Base.kill(p, SIGTERM)\nend",
            "Timer(5) do t\n    ccall(:kill, Cint, (Cint, Cint), pid, 15)\nend",
            "Timer(5) do _\n    if process_running(p)\n        timed_out[] = true\n        kill(p)\n    end\nend"]
    for text in soft
        @testset let snippet = text
            @test [s.kills for s in scan(text, "synthetic.jl")] == [true]
        end
    end
    @test [s.kills for s in scan("Timer(5) do _\n    kill(p, Base.SIGKILL)\nend", "synthetic.jl")] == [false]
    @test [s.kills for s in scan("Timer(_ -> notify(done), 5)", "synthetic.jl")] == [false]
    @test scan("kill(p)", "synthetic.jl") == NamedTuple[]           # a kill outside a Timer is not this sweep's
end
@testset "No scope waits bare on a process it killed: a stop goes through Octopus._kill_and_wait, or is exempt by name with its reason (plan step 9b, review lead R2-4)" begin
    # `wait(proc)` waits for the output copy too (CI run 522), so `kill(proc, SIGKILL); wait(proc)`
    # bounds nothing if a descendant of the launcher holds the pipe: four MPI launches of mpi.jl
    # stopped that way and were bounded only because MPICH's proxy SIGKILLs the ranks once mpiexec
    # dies (plan step 9b's second review, R2-4). The stop is `Octopus._kill_and_wait` (the launcher's
    # tree and any holder of the output, then a bounded wait) or `_wait_or_kill`. This sweep reads every
    # `.jl` file of the package's code, tests, validation, profiling and examples through the parser and
    # fails a function, `->` or top-level unit (an inner function is a scope of its own) that both calls
    # `kill(x, ...)` and a one-argument `wait(x)` on the same expression `x`, unless the unit is exempt
    # below with its reason. Stated limits: the pair is matched by spelling, within one scope; a process
    # waited on without a kill is not this sweep's (an unbounded wait on a short subprocess, a todo row).
    is_name(f, name) = f === name || (f isa Expr && f.head === :. && f.args[end] == QuoteNode(name))
    function calls!(out, x, name)
        x isa Expr || return out
        x.head in (:function, :->) && return out
        if x.head === :call && is_name(x.args[1], name)
            args = [a for a in x.args[2:end] if !(a isa Expr && a.head === :parameters)]
            isempty(args) || push!(out, (target=string(args[1]), n=length(args)))
        end
        foreach(a -> calls!(out, a, name), x.args)
        return out
    end
    function scopes!(found, x, body_of)
        x isa Expr || return found
        body = body_of !== nothing ? body_of : x.head in (:function, :->) ? x.args[end] : nothing
        if body !== nothing
            killed = Set(c.target for c in calls!([], body, :kill))
            append!(found, unique(c.target for c in calls!([], body, :wait) if c.n == 1 && c.target in killed))
        end
        foreach(a -> scopes!(found, a, nothing), (body_of !== nothing ? (body_of,) : x.args))
        return found
    end
    title(x) = x isa Expr && x.head === :macrocall && length(x.args) >= 3 && x.args[3] isa String ? x.args[3] :
               x isa Expr && x.head === :if && x.args[1] isa Expr && x.args[1].head === :call &&
                   x.args[1].args[1] === :_lane_gate ? x.args[1].args[2] :
               x isa Expr && x.head === :function ? string(x.args[1] isa Expr ? x.args[1].args[1] : x.args[1]) : nothing
    function scan(text, file)
        sites = NamedTuple[]
        line = 0
        for x in Meta.parseall(text; filename=file).args
            x isa LineNumberNode && (line = x.line; continue)
            for target in unique(scopes!(String[], x, x))
                push!(sites, (file=file, unit=something(title(x), "line $(line)"), target=target))
            end
        end
        return sites
    end
    exempt = [
        (file=joinpath("test", "suite", "core.jl"),
         unit="The bounded wait stops a launched process that ignores SIGTERM, with its descendants in sessions of their own",
         reason="the control arm: it shows the old SIGTERM leaving the wait unbounded, then SIGKILLs the launcher and its child by pid before its `wait`, so the wait cannot block"),
    ]
    root = pkgdir(Octopus)
    files = [joinpath(d, f) for top in ("src", "ext", "test", "validation", "profiling", "examples")
             if isdir(joinpath(root, top)) for (d, _, fs) in walkdir(joinpath(root, top)) for f in fs if endswith(f, ".jl")]
    sites = reduce(vcat, (scan(read(f, String), relpath(f, root)) for f in files); init=NamedTuple[])
    is_exempt(s) = any(e -> e.file == s.file && e.unit == s.unit, exempt)
    @test length(files) >= 200
    @test [string(s.file, " | ", s.unit, " | ", s.target) for s in sites if !is_exempt(s)] == String[]
    for e in exempt                                     # each exemption is used, and argued
        @testset let unit = first(e.unit, 60)
            @test any(s -> s.file == e.file && s.unit == e.unit, sites) && length(e.reason) > 60
        end
    end
    # Shown failing: mpi.jl's former stops, in a closure and in a testset body; a SIGKILL then a wait in a
    # `do` block; and not a wait on another process, nor a stop through the helper.
    flagged(text) = [s.target for s in scan(text, "synthetic.jl")]
    @test flagged("stop() = begin\n    process_running(proc) && kill(proc, Base.SIGKILL)\n    wait(proc)\nend") == ["proc"]
    @test flagged("@testset \"t\" begin\n    hung && kill(proc, Base.SIGKILL)\n    wait(proc)\nend") == ["proc"]
    @test flagged("mktempdir() do d\n    kill(p)\n    wait(p)\nend") == ["p"]
    @test flagged("@testset \"t\" begin\n    kill(p, Base.SIGKILL)\n    wait(q)\nend") == String[]
    @test flagged("@testset \"t\" begin\n    Octopus._kill_and_wait(proc)\nend") == String[]
end
@testset "The bounded wait stops a launched process that ignores SIGTERM, with its descendants in sessions of their own" begin
    # The class CI run 522 belongs to: a launched process that does not exit on
    # SIGTERM (here a shell that ignores it, its child in a session of its own
    # holding the output pipe, as an MPI rank under hydra) keeps `wait` blocked
    # under the old watchdog; `Octopus._wait_or_kill` (SIGKILL to the launcher
    # and its tree) returns at the bound with the process and the child gone.
    if !Sys.islinux() || Sys.which("setsid") === nothing
        @test_skip false          # the tree is read from /proc; visible in the summary
    else
        launch(dir) = begin
            out = IOBuffer()
            script = "trap '' TERM; setsid sleep 600 & echo \$! > $(joinpath(dir, "child.pid")); echo started; wait"
            proc = run(pipeline(`sh -c $(script)`; stdout=out, stderr=out); wait=false)
            t = time()
            while !isfile(joinpath(dir, "child.pid")) && time() - t < 30
                sleep(0.05)
            end
            sleep(0.2)
            (proc, out, parse(Int, strip(read(joinpath(dir, "child.pid"), String))))
        end
        gone(pid) = try
            stat = read("/proc/$(pid)/stat", String)
            split(stat[findlast(')', stat)+2:end])[1] in ("Z", "X")      # a zombie has exited
        catch
            true                                                        # no /proc entry: gone
        end
        function gone_within(pid, seconds)
            t = time()
            while !gone(pid) && time() - t < seconds
                sleep(0.05)
            end
            return gone(pid)
        end
        # The control, the old watchdog's signal (not through a Timer, which the sweep above forbids):
        # SIGTERM to the launcher, and the wait has not returned five seconds later.
        mktempdir() do dir
            proc, out, child = launch(dir)
            returned = Ref(false)
            waiter = @async (wait(proc); returned[] = true)
            kill(proc)
            sleep(5.0)
            @test !returned[] && process_running(proc) && !gone(child)
            foreach(p -> ccall(:kill, Cint, (Cint, Cint), p, Base.SIGKILL), (child, getpid(proc)))
            @test gone_within(child, 10) && (wait(proc); !process_running(proc))
        end
        # The bounded wait: back at the bound, killed, launcher and child gone, the line a caller reports.
        mktempdir() do dir
            proc, out, child = launch(dir)
            t = time()
            w = Octopus._wait_or_kill(proc, 2.0)
            @test w.timed_out && w.killed && !w.ok && w.ended && w.stopped == 2 && isempty(w.holders)
            @test 2.0 <= w.seconds < 15.0 && time() - t < 15.0
            @test startswith(w.message, "killed by the watchdog after 2.0 s: the launcher (pid ")
            @test endswith(w.message, " was running, SIGKILL to it and 1 descendant(s)")
            @test !process_running(proc) && gone_within(child, 10)
            @test occursin("started", String(take!(out)))
        end
        # Within the bound nothing is killed and the exit status is read.
        quick = Octopus._wait_or_kill(run(pipeline(`sh -c "exit 0"`; stdout=devnull); wait=false), 30.0)
        @test quick.ok && !quick.timed_out && !quick.killed && quick.ended && quick.stopped == 0 && isempty(quick.message)
        failing = Octopus._wait_or_kill(run(pipeline(`sh -c "exit 3"`; stdout=devnull); wait=false), 30.0)
        @test !failing.ok && !failing.timed_out && !failing.killed && failing.ended
        # The launcher has exited and an orphan in a session of its own holds the output (review lead R2-2 of
        # plan step 9b): found by the pipe, SIGKILLed, and the message says what happened. The holder's pid is
        # recorded by the holder itself, and it is killed in `finally` whatever the assertions read.
        mktempdir() do dir
            pidfile = joinpath(dir, "holder.pid")
            script = "setsid sh -c 'echo \$\$ > $(pidfile); exec sleep 300' & echo launched; exit 0"
            out = IOBuffer()
            proc = run(pipeline(`sh -c $(script)`; stdout=out, stderr=out); wait=false)
            holder = 0
            try
                t = time()
                while !isfile(pidfile) && time() - t < 30
                    sleep(0.05)
                end
                holder = parse(Int, strip(read(pidfile, String)))
                sleep(0.5)
                @test !process_running(proc) && !gone(holder)          # the launcher exited, the orphan holds on
                w = Octopus._wait_or_kill(proc, 2.0; grace=5.0)
                @test w.timed_out && w.killed && w.ended && !w.ok && w.holders == [holder] && w.stopped == 1
                @test w.seconds < 7.5                                     # the output closed at the kill
                @test w.message == "killed by the watchdog after 2.0 s: the launcher had exited (code 0); " *
                                   "its output was held open by pid(s) $(holder), SIGKILLed"
                @test gone_within(holder, 10)
                @test occursin("launched", String(take!(out)))
            finally
                holder > 0 && !gone(holder) && ccall(:kill, Cint, (Cint, Cint), holder, Base.SIGKILL)
            end
        end
        # A stop on purpose (`_kill_and_wait`): the launcher, its child in a session of its own, then the wait.
        mktempdir() do dir
            proc, out, child = launch(dir)
            s = Octopus._kill_and_wait(proc; grace=10.0)
            @test s.killed && s.ended && s.stopped == 2 && isempty(s.holders)
            @test startswith(s.message, "the launcher (pid ") && endswith(s.message, " was running, SIGKILL to it and 1 descendant(s)")
            @test !process_running(proc) && gone_within(child, 10)
        end
        # The suite's wrapper prints the watchdog line and appends it to the capture.
        mktempdir() do dir
            proc, out, child = launch(dir)
            w = wait_or_kill(proc, 1.0; label="synthetic launch", out=out)
            @test w.timed_out && occursin("synthetic launch: killed by the watchdog after 1.0 s: the launcher", String(take!(out)))
            gone_within(child, 10)
        end
    end
end
@testset "No docstring is detached by comment lines" begin
    # 2026-08-05_b audit, U12-9. On Julia 1.12 a string literal followed by
    # COMMENT lines and then a definition attaches to nothing, silently. The
    # "Every export is documented" tripwire closed this class for exports, but
    # it iterates `names(Octopus)` and therefore structurally cannot see a
    # non-exported one -- and both instances in the repo were non-exported:
    # `_compiled_matches_runtime` (inserted by the U13-4 FIX, in the very audit
    # that recorded the gotcha) and `_alloc_randn`.
    #
    # This scans the source for the pattern instead, so it sees what the
    # export-based check cannot. A docstring's explanation belongs INSIDE the
    # docstring; a comment between the two is the bug.
    #
    # Only the COMMENT shape is scanned, deliberately. The sibling mistake --
    # a docstring immediately followed by another docstring, so the first
    # documents the second -- is a hard precompile error ("cannot document the
    # following expression"), so Julia catches it before this file can run, and
    # a check here for it could never fire. Tried and reverted (2026-08-05_b
    # audit, U4-13); the silent shape is the one that needs a scan.
    # The scan is a function of the lines it is handed, so the planted shapes
    # below can be fed to it (2026-10-18 audit F-216/U34-4: the definition
    # test was blind to `Base.`-qualified and `where` short forms, to a block
    # docstring closing on its last text line and to a documented global
    # assignment -- Julia leaves all of them undocumented -- and the scanner
    # had never been shown a defect).
    is_definition(target) =
        occursin(r"^(function|const|macro|struct|abstract type|mutable struct|primitive type|@\w+)\b", target) ||
        occursin(r"^[A-Za-z_][A-Za-z0-9_!.]*(\{[^=]*\})?\(.*\)(\s+where\s*(\{.*\}|[A-Za-z_][A-Za-z0-9_]*))?\s*=", target) ||
        occursin(r"^[A-Za-z_][A-Za-z0-9_!]*\s*(::[^=]+)?=(?!=)", target)
    function detached_in(lines, label)
        out = String[]
        i = 1
        while i <= length(lines)
            stripped = strip(lines[i])
            # A one-line docstring, the bare closing line of a block docstring,
            # or a block docstring closing on its last text line.
            closes = (startswith(stripped, "\"\"\"") && endswith(stripped, "\"\"\"") && length(stripped) > 6) ||
                     stripped == "\"\"\"" ||
                     (endswith(stripped, "\"\"\"") && !startswith(stripped, "\"\"\"") && !occursin("= \"\"\"", stripped))
            if closes
                j = i + 1
                saw_comment = false
                while j <= length(lines)
                    nxt = strip(lines[j])
                    if isempty(nxt)
                        j += 1
                    elseif startswith(nxt, "#")
                        saw_comment = true
                        j += 1
                    else
                        break
                    end
                end
                # Only a definition would have been documented.
                if saw_comment && j <= length(lines) && is_definition(strip(lines[j]))
                    push!(out, "$(label):$(i) -> $(first(strip(lines[j]), 60))")
                end
                i = j
            else
                i += 1
            end
        end
        return out
    end
    detached = String[]
    for (root, _, files) in walkdir(joinpath(pkgdir(Octopus), "src")), f in files
        endswith(f, ".jl") || continue
        append!(detached, detached_in(readlines(joinpath(root, f)), f))
    end
    isempty(detached) || foreach(d -> @info("detached docstring: " * d), detached)
    @test isempty(detached)
    # The scanner shown its defects: each planted shape (a docstring, comment
    # lines, then a definition Julia would have documented) is reported once,
    # and the two sound shapes are not.
    planted = (
        ("function", "\"\"\"doc\"\"\"\n# why\nfunction f_planted end"),
        ("const", "\"\"\"doc\"\"\"\n# why\nconst X_PLANTED = 1"),
        ("qualified_shortform", "\"\"\"doc\"\"\"\n# why\nBase.show(io::IO, x::Planted) = print(io, 1)"),
        ("where_shortform", "\"\"\"doc\"\"\"\n# why\ng_planted(x::T) where {T} = x"),
        ("text_closing_line", "\"\"\"\ndoc\nmore.\"\"\"\n# why\nfunction h_planted end"),
        ("global_assignment", "\"\"\"doc\"\"\"\n# why\nY_PLANTED = 1"),
        ("macro_definition", "\"\"\"doc\"\"\"\n# why\n@inline k_planted(x) = x"),
    )
    sound = (
        ("adjacent", "\"\"\"doc\"\"\"\nfunction f_sound end"),
        ("not_a_definition", "\"\"\"doc\"\"\"\n# why\nf_sound(1) + 2"),
    )
    for (name, text) in planted
        @testset let shape = name
            @test length(detached_in(split(text, "\n"), name)) == 1
        end
    end
    for (name, text) in sound
        @testset let shape = name
            @test isempty(detached_in(split(text, "\n"), name))
        end
    end

    # The sibling shape (2026-10-13 neighbour audit, U6-1): a docstring that
    # attaches, but to a binding no `?Name` shows. A docstring above a
    # `function (::Type{Name{N}})(...)` constructor binds to `Core.Type` with
    # the method's signature, so `@doc Name` -- the abstract type's docstring --
    # never mentions what it explains; the crab cavity's `phase_noise`
    # paragraph sat there. Every binding documented from Octopus but owned by
    # another module must be a FUNCTION being extended (`Base.read`,
    # `Base.repeat`, `Base.reverse`, `Base.setproperty!` today; `?read` finds
    # those); a non-function foreign binding is that constructor shape.
    foreign = String[]
    for (binding, multidoc) in Base.Docs.meta(Octopus)
        binding.mod === Octopus && continue
        resolved = isdefined(binding.mod, binding.var) ? getfield(binding.mod, binding.var) : nothing
        resolved isa Function && continue
        push!(foreign, string(binding) * " <- " * join(string.(collect(keys(multidoc.docs))), "; "))
    end
    isempty(foreign) || foreach(f -> @info("docstring bound outside Octopus: " * f), foreign)
    @test isempty(foreign)
end
@testset "No tracked source or document holds a control character other than newline and tab" begin
    # Plan step 9b's second review pass (lead R2-6, fix unit FXR): a theory-note paragraph written through a tool
    # that read backslash escapes committed `\times` as TAB + "imes", `\theta_{\rm end}` as TAB + "heta_{" + a
    # line break + "m end}" and `\approx` as BEL + "pprox"; nothing read the file's bytes. The sweep reads every
    # .jl, .md and .toml under the package's source, test, documentation, validation, example, profiling and
    # extension directories (the history's raw evidence logs are not among these extensions) and names each file
    # holding a byte below 0x20 other than LF and TAB, or DEL. Red on f362710 (the theory note's BEL); shown able to
    # fail on synthetic strings below.
    bad(bytes) = any(b -> (b < 0x20 && b != 0x0a && b != 0x09) || b == 0x7f, bytes)
    root = pkgdir(Octopus)
    offenders = String[]
    nfiles = 0
    for dir in ("src", "test", "docs", "validation", "examples", "profiling", "ext"), (d, _, fs) in walkdir(joinpath(root, dir)), f in fs
        any(e -> endswith(f, e), (".jl", ".md", ".toml")) || continue
        nfiles += 1
        bad(read(joinpath(d, f))) && push!(offenders, relpath(joinpath(d, f), root))
    end
    @test nfiles > 300
    @testset let files_with_a_control_character = sort!(offenders)
        @test isempty(files_with_a_control_character)
    end
    @test bad(Vector{UInt8}("q\approx0.25")) && bad(Vector{UInt8}("x\r\ny")) && !bad(Vector{UInt8}("a\tb\nc"))
end
@testset "The removed rounding machinery stays removed: no removed symbol and no old metric key under src, test, validation, profiling, examples or ext" begin
    # The rounding simplification batch (docs/design/rounding_simplification.md, section 4.3, "What keeps a removed
    # thing from coming back"; unit U1b, 2026-12-12) removed the per-kind cross-backend rounding classes and the
    # machinery that judged them at a measurement point; the one reader (`_rounding_read`), the declared classes
    # (`DeclaredClass`) and the element contract's G replaced them. This sweep reads every text file under the
    # code directories (comments count: a comment naming a removed helper points a reader at nothing) and names each
    # occurrence of a removed symbol, of an old regime edge's prefix and of the contract's old metric keys (their
    # prefix, which the name of the removed constructor does not match: all eight keys, judged, violations, note,
    # summary, diagnostic, turns, regime and measured). docs/ is not read: its history is a frozen record. The sweep
    # skips its own lines, located by this testset's title. Red on 82f9806 (every removed symbol in use); shown able
    # to fail on synthetic text below.
    removed = ["CrossBackendRounding", "_rounding_class", "_rounding_written_over", "_rounding_through",
               "_check_rounding_class", "_check_rounding_bound", "_ROUNDING_CLASSES", "_bitwise_coordinates",
               "_ulp_coordinates", "_untouched_coordinates", "_all_bitwise", "_composed_regime",
               "_cross_backend_rounding", "_tracked_rounding_class", "_cross_backend_judgement",
               "_cross_backend_violations", "_cross_backend_bound", "_cross_backend_summary",
               "_cross_backend_measured_particles", "_cross_backend_measured_turns", "_cross_backend_may_be_unmeasured",
               "_within_cross_backend_point_beam", "_MEASURED_LINES", "_MEASURED_LINES_LOCK", "_measured_lines",
               "_LINE_RECORDER", "_LINE_FRAME", "_in_line_frame", "line_bound", "_cross_backend_regime_instances",
               "_ROUNDING_KEPT_EDGES", "dk_departure_k1", "_dk_design_departure", "_lattice_body_rounding",
               "_misaligned_frame_class", "_sad_soft_edge_unmeasured", "_dk_dipole_mismatch", "_dk_design_term",
               "_dk_step_focusing", "_dk_kick_design_gradient", "_thin_kick_rounds_alike", "_virtual_drift_writes_z",
               "_FACE_BOUND", "_FACE_BOUND_FLOAT32", "_DK_ORDER4_BOUND", "_DK_ORDER4_BOUND_FLOAT32", "_DK_ORDER2_BOUND",
               "_DK_ORDER2_BOUND_FLOAT32", "_DK_ORDER4_WHY", "_DK_ORDER2_WHY", "_TRANSLATION_FAR_BOUND",
               "_NEAR_ROUND_STRONG_BEAM_BOUND", "_NEAR_ROUND_STRONG_BEAM_BOUND_FLOAT32", "_ELLIPTIC_STRONG_BEAM_BOUND",
               "_ELLIPTIC_STRONG_BEAM_BOUND_FLOAT32", "_ELLIPTIC_STRONG_BEAM_WHY", "_NEAR_ROUND_STRONG_BEAM_WHY",
               "_CHROMATIC_DRIFT_NOTE", "_contract_rounding_class_verdict!"]
    # a whole identifier (Julia's identifier characters around it), a prefix, a substring
    patterns = vcat([(name, Regex("(?<![A-Za-z0-9_!])" * replace(name, "!" => "\\!") * "(?![A-Za-z0-9_!])"))
                     for name in removed],
                    [("the regime edges' prefix _ROUNDING_EDGE_", r"_ROUNDING_EDGE_"),
                     ("the old metric keys' prefix rounding_class_", r"rounding_class_")])
    title = "The removed rounding machinery stays removed"
    function hits(text::AbstractString, path::AbstractString)
        found = String[]
        lines = split(text, '\n')
        own = occursin("@testset \"" * title, text) ?
            (s = findfirst(l -> occursin("@testset \"" * title, l), lines);
             e = findnext(==("end"), lines, s); s:e) : 1:0
        for (i, line) in enumerate(lines), (name, rx) in patterns
            i in own && continue
            occursin(rx, line) && push!(found, "$(path):$(i): $(name)")
        end
        return found
    end
    root = pkgdir(Octopus)
    offenders = String[]
    nfiles = 0
    for dir in ("src", "test", "validation", "profiling", "examples", "ext"), (d, _, fs) in walkdir(joinpath(root, dir)), f in fs
        any(e -> endswith(f, e), (".jl", ".md", ".toml", ".sh", ".py", ".txt", ".tsv")) || continue
        nfiles += 1
        append!(offenders, hits(read(joinpath(d, f), String), relpath(joinpath(d, f), root)))
    end
    @test nfiles > 300
    @testset let occurrences_of_removed_rounding_machinery = offenders
        @test isempty(occurrences_of_removed_rounding_machinery)
    end
    # the sweep fires: a reintroduced symbol, a regime edge, an old metric key, a comment naming a removed helper;
    # and it passes what stays (the reader, the declared classes, the agreement, the CUDA split class)
    @test !isempty(hits("Octopus._cross_backend_rounding(op)", "x.jl"))
    @test !isempty(hits("const _ROUNDING_EDGE_FACE = 0.1", "x.jl"))
    @test !isempty(hits("get(r.metrics, :rounding_class_violations, String[])", "x.jl"))
    @test !isempty(hits("# read through `_tracked_rounding_class`", "x.jl"))
    @test !isempty(hits("x = _rounding_class(untouched=(:x,))", "x.jl"))
    @test isempty(hits("_rounding_read(label, el, Float64; turns=3); _declared_class(op); DeclaredClass(...); " *
                       "_cross_backend_agreement(a, b); _cuda_split_at_point(line; turns, beam, rng); " *
                       "metrics[:rounding_judged]; _rounding_instances(T); _contract_rounding_verdict!", "x.jl"))
end

@testset "The documented configuration-status vocabulary is the real one" begin
    # 2026-08-05_b audit, U12-12. The public `configuration_report` docstring
    # listed six statuses in prose and two were wrong: `:library_managed` exists
    # nowhere in the codebase (the only "library-managed" text is a MEANING
    # string about cuFFT), and "inactive" is really two symbols,
    # `:inactive_backend` and `:inactive_dependency`, neither of them
    # `:inactive`. A hand-copied vocabulary with nothing checking it is the
    # drift Measured Lesson 4 names, so this derives the set from the source.
    declared = Set(Octopus.CONFIGURATION_STATUSES)
    @test :inactive_backend in declared && :inactive_dependency in declared
    @test :resolved in declared && :unresolved in declared
    @test :inherited in declared
    @test :deprecated ∉ declared        # its one producer, GPUExecutionPolicy, was removed in the API cleanup (decision 6)
    @test length(declared) == 5

    # Both directions over LIVE reports (2026-10-18 audit F-215/U34-1: a regex
    # over the source stood here, blind to `:inherited` -- assigned through a
    # variable -- and the promised `declared ⊆ found` was never written). The
    # producers are chosen so that each declared status has one: `:inherited`
    # (a solver's `slicing1/2` taken from the shared slicing), `:inactive_dependency`
    # (`grid_extent_sigma` under `:extrema`), `:inactive_backend` (a CUDA-only
    # option reported for the CPU backend), `:unresolved` (a CUDA policy's
    # device before activation), `:resolved` (everything else; `:deprecated`
    # left with `GPUExecutionPolicy`, removed in the API cleanup, owner decision
    # 6, 2026-12-05). A declared status nothing produces, or a produced status
    # the constant does not declare, fails by name.
    live = Dict{Symbol,Vector{String}}()
    producers = (CPUThreadsExecutionPolicy(), CUDAExecutionPolicy(),
                 PICPoissonSolver(grid=(16, 16)), GaussianPoissonSolver(),
                 GaussianPICPoissonSolver(grid=(16, 16)), SpectralPoissonSolver(grid=(16, 16)))
    for obj in producers, e in configuration_report(obj)
        push!(get!(live, e.status, String[]), "$(nameof(typeof(obj))).$(e.name)")
    end
    for e in configuration_report(PICPoissonSolver(grid=(16, 16)); backend=CPUThreadsBackend)
        push!(get!(live, e.status, String[]), "PICPoissonSolver(CPU).$(e.name)")
    end
    @test :library_managed ∉ keys(live)     # the docstring's ghost
    @test :inactive ∉ keys(live)            # ...and its wrong spelling
    @testset let declared_not_produced = sort!(string.(collect(setdiff(declared, keys(live))))),
                 produced_not_declared = sort!(string.(collect(setdiff(keys(live), declared))))
        @test isempty(declared_not_produced)
        @test isempty(produced_not_declared)
    end
end
@testset "Every exported API name appears in the registry snapshot" begin
    # Source helpers and lifecycle/query functions are public objects too, but
    # are neither Core Objects nor tracking runtimes. The export-derived index
    # publishes them without inventing an architectural category for them.
    exported = Set(string(n) for n in names(Octopus) if n !== :Octopus)
    snapshot = registry_snapshot_markdown()
    tokens(text) = Set(String(m.captures[1]) for m in eachmatch(r"`([^`\r\n]+)`", text))
    missing(text) = setdiff(exported, tokens(text))
    @test occursin("## Exported API", snapshot)
    @test isempty(missing(snapshot))
    for name in (:TuneFunction, :TuneDistribution, :TuneHistogram,
                 :runtime_variants, :runtime_examples,
                 :clear_particle_tunes!, :particle_tune_tables)
        @test string(name) in exported
        @test string(name) in tokens(snapshot)
    end
    # Deleting every exact occurrence must be detected even if a name also
    # appears in another section (for example through an example catalogue).
    omitted = replace(snapshot, "`TuneFunction`" => "`removed-public-name`")
    @test missing(omitted) == Set(["TuneFunction"])
end
@testset "Every registry type describes itself" begin
    # 2026-08-05_b audit, U12-17. `description(T)` falls back to element
    # metadata, which is `nothing` for every non-element type, and then returns
    # "" rather than signalling -- so 15 of the 35 types the registry publishes
    # described themselves as the empty string to any agent that asked,
    # including all four Poisson solvers, both flagship task types and all three
    # example categories. `description`'s own docstring says these types "should
    # extend this method", and nothing checked. Contrast the 336/336
    # export-docstring tripwire, which does.
    bare = Octopus.registry_types_without_description()
    @test isempty(bare)
    isempty(bare) || @info("undescribed registry types: " *
                           join(("$(s).$(nameof(T))" for (s, T) in bare), ", "))

    # The tripwire must be able to fail, or it is decoration: a type planted
    # into a registry section with no `description` method must be reported,
    # by section and type (2026-10-18 audit F-216/U34-3: the line here compared
    # `isempty(x)` with itself).
    let reg = Octopus.build_registry(), fields = fieldnames(Octopus.OctopusRegistry)
        plant(f, v) = Octopus.OctopusRegistry((g === f ? v : getfield(reg, g) for g in fields)...)
        @test :solvers in fields
        planted = Octopus.registry_types_without_description(plant(:solvers, vcat(reg.solvers, Any[Int])))
        @test any(x -> x[2] === Int, planted)
        @test isempty(Octopus.registry_types_without_description(reg))
    end
    # ...and the ones this lead named must now be non-empty, by name.
    for T in (TrackingTask, StrongStrongTask, PICPoissonSolver,
              GaussianPoissonSolver, GaussianPICPoissonSolver,
              SpectralPoissonSolver, PTCConsistencyContract,
              ElementParameterEffectivenessContract)
        @test !isempty(Octopus.description(T))
    end
end

# The parallel gate's driver (test/parallel_driver.jl; docs/design/testing_lanes.md,
# section 6) on synthetic workers, in every run: its failure paths are the gate's
# least-run code, and a gate that cannot report a dead worker silences every other
# check. Real julia workers run three small suite files through the driver's own
# include: one passes, its blocks holding the forms a wrapper could change (a block
# assigning a global, defining a function and a const used after it, a `return`
# inside a `let`, a lane-gated block that runs no testset; the 2026-12-05 review,
# F1, F2, F9); one fails its second testset, so its third never runs; one kills
# itself inside a testset; the failing one again with `keep_going`, and the
# passing one again with every lane gate closed, as the fast lane runs it. Shell
# workers, which start at once, are stopped for silence (one with a child process
# of its own, which must die with it, one that ignores SIGTERM, which takes the
# SIGKILL), stopped at the wall limit while printing (F7), exit 0 without a report,
# or exit 0 leaving a child in their group, which the driver stops (F3). A worker
# whose parent dies stops itself, after its housekeeping flushed what it printed
# (F4, F6). Then the accounting on fabricated reports: each violation of the
# exactly-once rule and of the settings rule is named, and a clean set names none.
# Last, the log comparator (test/compare_gate_logs.jl) finds a summary's row under
# the stderr lines a merged log puts between the row and its header.
@testset "The parallel gate's driver reports a failing, a crashed, a hung and a missing worker, and every testset not run exactly once" begin
    testdir = joinpath(pkgdir(Octopus), "test")
    mktempdir() do dir
        write(joinpath(dir, "worker.jl"), """
            include($(repr(joinpath(testdir, "suite_structure.jl"))))
            include($(repr(joinpath(testdir, "parallel_driver.jl"))))
            _lane_gate(name) = get(ARGS, 3, "") != "fast"
            rep = pw_open_report(ARGS[2], basename(ARGS[1]), pw_process_facts())
            n, failed = pw_include(ARGS[1], rep; keep_going=get(ARGS, 3, "") == "keep_going")
            pw_write(rep.io, "complete", basename(ARGS[1]))
            failed > 0 && exit(1)
            """)
        suites = Dict(
            "ok.jl" => raw"""
                @testset "ok one" begin
                    @test true
                    @test_broken false
                end
                if _lane_gate("ok gated")
                @testset "ok gated" begin
                    @test 1 == 1
                end
                end
                @testset "ok loop $i" for i in 1:2
                    @test i > 0
                end
                const OK_K = 2
                for b in (:x, :y)
                    @testset "ok block $b" begin
                        @test b in (:x, :y)
                        @test OK_K == 2
                    end
                end
                ok_x = 1
                if true
                    ok_x = 2
                    @testset "ok assigns a global" begin
                        @test ok_x == 2
                    end
                end
                @testset "ok reads the global after the block" begin
                    @test ok_x == 2
                end
                if true
                    ok_helper() = 7
                    const OK_CONST = 3
                    @testset "ok defines inside a block" begin
                        @test ok_helper() == 7
                    end
                end
                @testset "ok uses the block's definitions after it" begin
                    @test ok_helper() == 7 && OK_CONST == 3
                end
                let
                    @testset "ok inside a let" begin
                        @test true
                    end
                    true && return
                end
                if _lane_gate("ok gated, nothing to run")
                    for b in Symbol[]
                        @testset "never $b" begin
                            @test false
                        end
                    end
                end
                """,
            "fail.jl" => "@testset \"fail one\" begin\n    @test true\nend\n@testset \"fail two\" begin\n    @test 1 == 2\n    @test true\nend\n@testset \"fail three\" begin\n    @test true\nend\n",
            "crash.jl" => "@testset \"crash one\" begin\n    @test true\nend\n@testset \"crash two\" begin\n    ccall(:kill, Cint, (Cint, Cint), getpid(), 9)\n    sleep(60)\nend\n")
        for (f, text) in suites
            write(joinpath(dir, f), text)
        end
        julia_item(f, name=f, extra=String[]) =
            PWItem(name, Cmd(`$(Base.julia_cmd()) --startup-file=no $(joinpath(dir, "worker.jl")) $(joinpath(dir, f)) $(joinpath(dir, name[1:end-3], "report.tsv")) $(extra)`; dir=dir),
                   joinpath(dir, name[1:end-3]))
        out = IOBuffer()
        rj = pw_run([julia_item("ok.jl"), julia_item("fail.jl"), julia_item("crash.jl"),
                     julia_item("fail.jl", "fail_kg.jl", ["keep_going"]), julia_item("ok.jl", "ok_fast.jl", ["fast"])];
                    slots=5, idle_limit=600, poll=0.2, heartbeat=0, io=out)
        byname = Dict(r.item.name => r for r in rj)
        @test [pw_verdict(byname[f]) for f in ("ok.jl", "fail.jl", "crash.jl")] == [:ok, :failed, :crashed]
        @test byname["crash.jl"].termsignal == 9
        # The outcome lines carry the counts the testsets produced, each unit's
        # summed over the testsets it ran, and the unit's kind; the blocks ran as
        # `include` runs them (their global, function and const reached the units
        # after them), the `let` with a `return` ended with its line, and the gate
        # that opened on nothing is done, not skipped.
        lines(f, ev) = [l for l in byname[f].report if l[1] == ev]
        @test [l[5:9] for l in lines("ok.jl", "done")] ==
              [["ok one", "1", "0", "0", "1"], ["ok gated", "1", "0", "0", "0"], ["", "2", "0", "0", "0"],
               ["", "4", "0", "0", "0"], ["", "1", "0", "0", "0"], ["ok reads the global after the block", "1", "0", "0", "0"],
               ["", "1", "0", "0", "0"], ["ok uses the block's definitions after it", "1", "0", "0", "0"],
               ["", "1", "0", "0", "0"], ["ok gated, nothing to run", "0", "0", "0", "0"]]
        @test [l[4] for l in lines("ok.jl", "done")] ==
              ["testset", "gated", "testset", "block", "block", "testset", "block", "testset", "block", "gated"]
        @test [l[5:9] for l in lines("fail.jl", "fail")] == [["fail two", "1", "1", "0", "0"]]
        @test pw_outcomes(byname["crash.jl"]).open == "crash two"
        # Keep going: the same red file runs on to its third testset and still ends red.
        @test pw_verdict(byname["fail_kg.jl"]) === :failed
        @test [l[1] for l in byname["fail_kg.jl"].report if l[1] in ("done", "fail")] == ["done", "fail", "done"]
        @test pw_outcomes(byname["fail_kg.jl"]).red == "fail two"
        # The fast lane: each lane gate that answered false is its unit's `skip`.
        @test pw_verdict(byname["ok_fast.jl"]) === :ok
        @test [l[5] for l in byname["ok_fast.jl"].report if l[1] == "skip"] == ["ok gated", "ok gated, nothing to run"]
        @test lines("ok.jl", "file-complete") == [["file-complete", "ok.jl", "12"]]   # the consts and the global counted, not bracketed
        # Exactly once over these three: the failed worker's third testset and the
        # crashed worker's second are the units that never reported.
        units = Dict(f => suite_units(suites[f]; filename=f) for f in keys(suites))
        expected = pw_expected_units(units)
        @test length(expected) == 15
        totals = Dict(f => length(u) for (f, u) in units)
        @test pw_exactly_once(expected, rj[1:3]; lane_full=true, totals=totals) ==
              ["not run: crash.jl unit 2 \"crash two\"", "not run: fail.jl unit 3 \"fail three\""]
        # A unit with no literal title (a block, an interpolated testset) is named by its kind
        # (CI run 515's join printed `core.jl unit 22 ""`).
        @test pw_exactly_once([(file="b.jl", k=2, kind="block", title="")], PWResult[]; lane_full=true) ==
              ["not run: b.jl unit 2 (a block with no literal title)"]
        # Silence, the wall limit, a missing report, a leftover child: shell workers
        # start at once, so a short limit cannot catch a slow start.
        shell_item(name, script) = PWItem(name, Cmd(`sh -c $(script)`; dir=dir), joinpath(dir, name))
        child_pid_file = joinpath(dir, "child.pid")
        orphan_pid_file = joinpath(dir, "orphan.pid")
        report_line = "printf 'worker\\t%s\\t1\\nstart\\t%s\\t1\\ttestset\\tsilent\\n'"
        rs = pw_run([shell_item("hang.jl", "$(report_line) hang.jl hang.jl > hang.jl/report.tsv; sleep 3600 & echo \$! > $(child_pid_file); wait"),
                     shell_item("stubborn.jl", "trap '' TERM; $(report_line) stubborn.jl stubborn.jl > stubborn.jl/report.tsv; while :; do sleep 1; done"),
                     shell_item("chatty.jl", "$(report_line) chatty.jl chatty.jl > chatty.jl/report.tsv; while :; do echo still printing; sleep 0.2; done"),
                     shell_item("missing.jl", "exit 0"),
                     shell_item("orphan.jl", "sleep 300 & echo \$! > $(orphan_pid_file); exit 0")];
                    slots=5, idle_limit=2, max_wall=6, poll=0.2, grace=2, heartbeat=0, io=out)
        bys = Dict(r.item.name => r for r in rs)
        @test [pw_verdict(bys[f]) for f in ("hang.jl", "stubborn.jl", "chatty.jl", "missing.jl", "orphan.jl")] ==
              [:hung, :hung, :hung, :missing, :missing]
        @test bys["hang.jl"].stopped && bys["hang.jl"].stop_reason == "silence" && bys["hang.jl"].idle_at_stop >= 2
        @test bys["chatty.jl"].stop_reason == "wall"              # it printed all along, so silence never caught it
        @test bys["stubborn.jl"].termsignal == 9                 # TERM ignored: the KILL after the grace
        @test pw_outcomes(bys["hang.jl"]).open == "silent"
        @test bys["orphan.jl"].leftover && !bys["missing.jl"].leftover
        # The stops took the children too (Linux: a gone or zombie /proc entry).
        gone(pid) = !isdir("/proc/$(pid)") || occursin(r"\) Z ", try read("/proc/$(pid)/stat", String) catch; ") Z " end)
        for f in (child_pid_file, orphan_pid_file)
            pid = parse(Int, strip(read(f, String)))
            @test timedwait(() -> gone(pid), 10.0; pollint=0.1) === :ok
        end
        @test isempty(bys["missing.jl"].report)
        log_text = String(take!(out))
        @test occursin("hang.jl made no progress", log_text) && occursin("chatty.jl ran past the wall limit", log_text)
        @test occursin("orphan.jl left processes in its process group", log_text)
        # A worker whose parent dies stops its own group; before that, its
        # housekeeping flushed what it printed into its (block-buffered) log.
        # The stop is the housekeeping task's own (the watch off Linux): the
        # group watch the housekeeping starts on Linux is stopped first, or it
        # would do the stopping (review lead R2-2 of plan step 5b).
        hk = joinpath(dir, "hk.jl")
        write(hk, """
            include($(repr(joinpath(testdir, "suite_structure.jl"))))
            include($(repr(joinpath(testdir, "parallel_driver.jl"))))
            pw_worker_housekeeping(parse(Int, ARGS[1]); interval=0.5)
            w = _PW_GROUP_WATCH[]
            w === nothing || (kill(w, Base.SIGKILL); wait(w))
            println("HK alive")
            sleep(300)
            """)
        hk_log, hk_pid = joinpath(dir, "hk.log"), joinpath(dir, "hk.pid")
        jl = join(Base.shell_escape.(vcat(Base.julia_cmd().exec, "--startup-file=no", hk)), ' ')
        shp = run(Cmd(`sh -c $("$(jl) \$\$ > $(hk_log) 2>&1 & echo \$! > $(hk_pid); sleep 300")`; detach=true); wait=false)
        shpid = getpid(shp)
        @test timedwait(() -> isfile(hk_log) && occursin("HK alive", read(hk_log, String)), 120.0; pollint=0.2) === :ok
        hpid = parse(Int, strip(read(hk_pid, String)))
        @test !gone(hpid)                                       # the line came by the flush, not at exit
        kill(shp)                                               # its parent dies without stopping it
        @test timedwait(() -> gone(hpid), 30.0; pollint=0.2) === :ok
        _pw_group_alive(shpid) && ccall(:kill, Cint, (Cint, Cint), -shpid, 9)   # nothing left behind
        # A worker still loading its packages when its parent dies: a load never
        # yields, so the housekeeping task's timer cannot fire (a housekeeping
        # started before a main task like this one flushed nothing in 120 s and
        # stopped nothing in 30 s, 2026-12-06); the kernel's parent-death signal,
        # asked for before the loads, needs no task (Linux; elsewhere the watch
        # reports that it was not asked). And in test/runtests.jl the watch comes
        # before every top-level `using`, the housekeeping after them (the stage 2
        # record, section 6: a worker stopped by hand ran its whole load first).
        # The load's signal is SIGKILL: under SIGTERM a loading worker outlived its
        # dead parent by more than 30 s on CI run 515 (Julia's first SIGTERM is a
        # graceful exit its signal listener says can stall); the exit hook that
        # never returns stands in for that stall, so a SIGTERM watch is red here.
        if Sys.islinux()
            # what a worker that outlived its wait was doing, for the log of a red run
            function still_there(pid, log)
                io = IOBuffer()
                println(io, "process $(pid) outlived its wait; from /proc:")
                for l in eachline(IOBuffer(try read("/proc/$(pid)/status", String) catch; "" end))
                    occursin(r"^(State|PPid|Threads|SigPnd|ShdPnd|SigBlk|SigIgn|SigCgt):", l) && println(io, "  ", l)
                end
                tasks = try readdir("/proc/$(pid)/task") catch; String[] end
                println(io, "  ", length(tasks), " threads, the first ten:")
                for t in first(tasks, 10)
                    wchan = try read("/proc/$(pid)/task/$(t)/wchan", String) catch; "?" end
                    st = try read("/proc/$(pid)/task/$(t)/stat", String) catch; "?" end
                    println(io, "  thread $(t): wchan $(wchan); stat $(first(st, 100))")
                end
                text = try read(log, String) catch; "(no log)" end
                println(io, "its log (", length(text), " bytes, the first 3000):\n", first(text, 3000))
                return String(take!(io))
            end
            waited(f, limit, pid, log) = timedwait(f, limit; pollint=0.2) === :ok || (println(stderr, still_there(pid, log)); false)
            ld = joinpath(dir, "load.jl")
            write(ld, """
                include($(repr(joinpath(testdir, "suite_structure.jl"))))
                include($(repr(joinpath(testdir, "parallel_driver.jl"))))
                pw_worker_parent_watch(parse(Int, ARGS[1])) || exit(3)
                atexit(() -> (t0 = time(); while time() - t0 < 300 end))   # a graceful exit that stalls
                println("LOADING ", _pw_parent_death_signal_now()); flush(stdout)
                let t0 = time()                  # a load: the main task never yields
                    while time() - t0 < 300
                        GC.safepoint()
                    end
                end
                """)
            ld_log, ld_pid = joinpath(dir, "load.log"), joinpath(dir, "load.pid")
            jl = join(Base.shell_escape.(vcat(Base.julia_cmd().exec, "--startup-file=no", ld)), ' ')
            shl = run(Cmd(`sh -c $("$(jl) \$\$ > $(ld_log) 2>&1 & echo \$! > $(ld_pid); sleep 300")`; detach=true); wait=false)
            shlpid = getpid(shl)
            @test timedwait(() -> isfile(ld_log) && occursin("LOADING", read(ld_log, String)), 120.0; pollint=0.2) === :ok
            lpid = parse(Int, strip(read(ld_pid, String)))
            @test !gone(lpid)
            @test occursin("LOADING 9\n", read(ld_log, String))   # the kernel holds SIGKILL for the load
            kill(shl)                                           # its parent dies mid-load
            @test waited(() -> gone(lpid), 30.0, lpid, ld_log)
            gone(lpid) || ccall(:kill, Cint, (Cint, Cint), lpid, 9)
            _pw_group_alive(shlpid) && ccall(:kill, Cint, (Cint, Cint), -shlpid, 9)
            # The kernel's SIGKILL lasts the worker's whole life (the owner's answer of
            # 2026-12-06), and after the loads the group watch, a shell process in a
            # session of its own, takes the worker's children down once the parent is
            # gone, though the main task never yields (the housekeeping's own check
            # cannot run) and an exit hook would stall the exit. The SIGTERM form this
            # replaced stalled here under load: the worker printed Julia's "signal 15"
            # backtrace and waited in a futex before its exit hooks (plan step 5b). A
            # worker that ends on its own, its parent alive, leaves its child for the
            # parent's sweep; either way the group watch does not outlive the worker.
            wq = joinpath(dir, "whole_life.jl")
            write(wq, """
                include($(repr(joinpath(testdir, "suite_structure.jl"))))
                include($(repr(joinpath(testdir, "parallel_driver.jl"))))
                parent = parse(Int, ARGS[1])
                pw_worker_parent_watch(parent) || exit(3)
                ARGS[3] == "exit" || atexit(() -> (t0 = time(); while time() - t0 < 300 end))   # a hook that stalls
                pw_worker_housekeeping(parent; interval=0.5)
                same = run(`sleep 300`; wait=false)          # a child in the worker's group, as the suite's are
                write(ARGS[2], string(getpid(same), " ", getpid(_PW_GROUP_WATCH[])))
                println("BUSY ", _pw_parent_death_signal_now()); flush(stdout)
                ARGS[3] == "exit" && exit(0)
                let t0 = time()                  # the main task never yields
                    while time() - t0 < 300
                        GC.safepoint()
                    end
                end
                """)
            for mode in ("orphaned", "exit")
                wq_log, wq_pid, wq_kids = (joinpath(dir, "whole_life_$(mode).$(x)") for x in ("log", "pid", "kids"))
                jl = join(Base.shell_escape.(vcat(Base.julia_cmd().exec, "--startup-file=no", wq)), ' ')
                shq = run(Cmd(`sh -c $("$(jl) \$\$ $(wq_kids) $(mode) > $(wq_log) 2>&1 & echo \$! > $(wq_pid); sleep 300")`; detach=true); wait=false)
                shqpid = getpid(shq)
                @test timedwait(() -> isfile(wq_log) && occursin("BUSY", read(wq_log, String)), 120.0; pollint=0.2) === :ok
                qpid = parse(Int, strip(read(wq_pid, String)))
                child, watch = parse.(Int, split(strip(read(wq_kids, String))))
                @test occursin("BUSY 9\n", read(wq_log, String))   # the kernel holds SIGKILL after the loads too
                if mode == "orphaned"
                    @test !gone(qpid) && !gone(child) && !gone(watch)
                    # the watch leads a group (and session) of its own, outside the worker's, so the parent's
                    # leftover sweep of the worker's group does not count it (review lead R2-8)
                    wst = read("/proc/$(watch)/stat", String)
                    wf = split(wst[findlast(')', wst)+2:end])
                    @test parse(Int, wf[3]) == watch && parse(Int, wf[4]) == watch && watch != shqpid
                    kill(shq)                                   # its parent dies while the main task spins
                    @test waited(() -> gone(qpid), 30.0, qpid, wq_log)                  # the kernel's SIGKILL
                    @test waited(() -> gone(child) && gone(watch), 30.0, child, wq_log) # the group watch's
                else
                    @test waited(() -> gone(qpid), 60.0, qpid, wq_log)   # it exited on its own, its parent alive
                    @test waited(() -> gone(watch), 30.0, watch, wq_log) # the watch followed it out
                    @test !gone(child)                          # its child left for the parent's sweep
                    kill(shq)
                end
                for k in (child, watch)
                    gone(k) || ccall(:kill, Cint, (Cint, Cint), k, 9)
                end
                gone(qpid) || ccall(:kill, Cint, (Cint, Cint), qpid, 9)
                _pw_group_alive(shqpid) && ccall(:kill, Cint, (Cint, Cint), -shqpid, 9)
            end
        else
            @test !pw_worker_parent_watch(ccall(:getppid, Cint, ()))   # not asked: the parent alive, the call returns
        end
        rt_units = suite_units(read(joinpath(testdir, "runtests.jl"), String); filename="runtests.jl")
        calls(f) = x -> x isa Expr && ((x.head === :call && x.args[1] === f) || any(calls(f), x.args))
        watch_at = findall(u -> calls(:pw_worker_parent_watch)(u.expr), rt_units)
        hk_at = findall(u -> calls(:pw_worker_housekeeping)(u.expr), rt_units)
        using_at = findall(u -> u.kind === :using, rt_units)
        @test length(watch_at) == 1 && length(hk_at) == 1 && !isempty(using_at)
        @test only(watch_at) < minimum(using_at) && only(hk_at) > maximum(using_at)
        # Fabricated reports: each violation named, a clean set none.
        item(f) = PWItem(f, `true`, dir)
        res(f, ls...) = PWResult(item(f), 1, 0.0, 1.0, 0, 0, false, "", 0.0, false, "", [collect(String, l) for l in ls])
        exp2 = [(file="a.jl", k=1, kind="testset", title="A"), (file="a.jl", k=3, kind="gated", title="G"),
                (file="b.jl", k=2, kind="testset", title="B")]
        clean = [res("a.jl", ("done", "a.jl", "1", "testset", "A", "1", "0", "0", "0", "0.1"),
                             ("done", "a.jl", "3", "gated", "G", "1", "0", "0", "0", "0.1")),
                 res("b.jl", ("done", "b.jl", "2", "testset", "B", "1", "0", "0", "0", "0.1"))]
        @test pw_exactly_once(exp2, clean; lane_full=true) == String[]
        short = [res("a.jl", clean[1].report..., ["file-complete", "a.jl", "2"]), clean[2]]
        @test pw_exactly_once(exp2, short; lane_full=true, totals=Dict("a.jl" => 3, "b.jl" => 2)) ==
              ["a.jl: the file ended after 2 top-level expressions, the parser counts 3"]
        nofc = [res("a.jl", clean[1].report..., ["complete", "a.jl"]), clean[2]]
        @test pw_exactly_once(exp2, nofc; lane_full=true, totals=Dict("a.jl" => 3, "b.jl" => 2)) ==
              ["a.jl: the worker completed without a file-complete line"]
        skipped = [res("a.jl", ("done", "a.jl", "1", "testset", "A", "1", "0", "0", "0", "0.1"),
                               ("skip", "a.jl", "3", "gated", "G", "0", "0", "0", "0", "0.0")), clean[2]]
        @test pw_exactly_once(exp2, skipped; lane_full=false) == String[]
        @test pw_exactly_once(exp2, skipped; lane_full=true) == ["skipped in the full lane: a.jl unit 3 \"G\""]
        bad = [res("a.jl", ("done", "a.jl", "1", "testset", "A", "1", "0", "0", "0", "0.1"),
                           ("done", "a.jl", "1", "testset", "A", "1", "0", "0", "0", "0.1"),
                           ("done", "a.jl", "9", "testset", "X", "1", "0", "0", "0", "0.1")),
               res("b.jl", ("done", "a.jl", "3", "gated", "G", "1", "0", "0", "0", "0.1"),
                           ("done", "b.jl", "2", "testset", "B2", "1", "0", "0", "0", "0.1"))]
        @test pw_exactly_once(exp2, bad; lane_full=true) ==
              sort!(["reported 2 times: a.jl unit 1 \"A\", by a.jl, a.jl",
                     "reported by the worker of b.jl, not of a.jl: a.jl unit 3 \"G\"",
                     "reported under the title \"B2\": b.jl unit 2 \"B\"",
                     "reported but not expected: a.jl unit 9 \"X\", by a.jl"])
        @test pw_outcomes(res("a.jl", ("start", "a.jl", "5", "block", ""))).open == "unit 5 (block)"   # an untitled unit is named
        facts = ["VERSION" => "1", "threads" => "4,1"]
        @test pw_fact_mismatches(facts, res("a.jl", ("worker", "a.jl", "7"), ("fact", "VERSION", "1"), ("fact", "threads", "4,1"))) == String[]
        @test pw_fact_mismatches(facts, res("a.jl", ("worker", "a.jl", "7"), ("fact", "VERSION", "1"), ("fact", "threads", "4,0"))) ==
              ["threads: parent \"4,1\", worker \"4,0\""]
        @test pw_fact_mismatches(facts, res("a.jl", ("worker", "a.jl", "7"), ("fact", "VERSION", "1"))) ==
              ["threads: parent \"4,1\", worker (none)"]
        # The report's fields survive any text, and a torn last line is counted, not dropped.
        path = joinpath(dir, "escape.tsv")
        title = "tab\there, newline\nhere, back\\slash, \"quoted\", unicode β"
        open(path, "w") do io
            pw_write(io, "start", "e.jl", 1, :testset, title)
            write(io, "done\te.jl\t1\ttestset\tbroken\\")
        end
        back = pw_read_report(path)
        @test back[1] == ["start", "e.jl", "1", "testset", title]
        @test length(back) == 2 && back[end][1] == "torn"
        @test_throws ErrorException pw_write(IOBuffer(), "no-such-event")
        # The log comparator (test/compare_gate_logs.jl), the equivalence instrument,
        # reads stdout and stderr together; stdout is block-buffered, so a warning can
        # land between a summary's header and its row (the sequential gate log of
        # 2026-12-05 held two, which its first version missed). The row is still found
        # under its header, and a stray `|` line without counts is not taken for it.
        cgl = Module(:CompareGateLogs)
        Core.eval(cgl, :(include(path) = Base.include($(cgl), path)))
        Base.include(cgl, joinpath(testdir, "compare_gate_logs.jl"))
        summary_header(cols) = "Test Summary: | " * cols
        logpath = joinpath(dir, "gate.log")
        write(logpath, join([summary_header("Pass  Total  Time"),
                             rpad("first", 14) * "|    3      3  0.1s",
                             summary_header("Pass  Broken  Total  Time"),
                             "┌ Warning: written while the block was open",
                             "└ @ Main a.jl:1",
                             rpad("a table", 14) * "| of words",
                             "\e[1m" * rpad("second", 14) * "\e[22m|    2       1      3  0.2s",
                             summary_header("Pass  Total  Time"),
                             rpad("third", 14) * "|  100    100  ┌ Warning: stderr inside the row itself",
                             "└ @ Main b.jl:2",
                             summary_header("Pass  Total  Time"),
                             rpad("fourth", 14) * "|    1      1  2 3",
                             summary_header("Pass  Total  Time"),
                             rpad("fifth", 14) * "|  100  ┌ Warning: stderr after the row's first count",
                             "└ @ Main c.jl:3",
                             summary_header("Pass  Broken  Total  Time"),
                             rpad("sixth", 14) * "|    3  ┌ Warning: stderr before the Broken count",
                             summary_header("Total  Time"),
                             rpad("a table", 14) * "| of words",
                             rpad("seventh", 14) * "|    0  0.0s"], "\n"))
        # the third row's counts are read past the warning that cut it (the sequential
        # gate of 2026-12-06); a row with a number where its time belongs is not a row;
        # the fifth, cut after its FIRST count (the sequential gate of 0ed6280), keeps
        # every one of its Pass, Fail, Error and Broken columns, so it is read with its
        # Total the sum; the sixth lost its Broken column and is not; under a header with no
        # such column (an empty testset's), a line with no count is not its row
        @test [(r.title, r.pass, r.fail, r.broken, r.total) for r in Base.invokelatest(() -> cgl.summary_rows(logpath))] ==
              [("first", 3, 0, 0, 3), ("second", 2, 0, 1, 3), ("third", 100, 0, 0, 100), ("fifth", 100, 0, 0, 100),
               ("seventh", 0, 0, 0, 0)]
    end
end

# Stage 2 of the parallel gate (2026-12-05; docs/design/testing_lanes.md,
# section 6). The bracket: the suite's real `_SUITE_BRACKET` through both
# includes, the sequential one and a worker's, restores Octopus's global
# counter-RNG seed and method and `Random`'s default RNG after a testset unit and
# after a block unit, and without it the same file leaks them (audit lead U33-5).
# The measured minutes: the table reader refuses a malformed, a repeated and a
# negative entry; the order is slowest first; the shards cover the files exactly
# once, deterministically. The join: a clean pair of shard reports joins green
# after a round trip through the report file, and a missing shard, a repeated
# shard, another suite, the fast lane, other settings, a shard that ran another
# share, a worker not ok and a unit reported by two shards are each named.
@testset "The parallel gate's stage 2: the bracket restores the RNG after every unit in both includes, the minutes order the workers and split the shards, and the shard join names every violation" begin
    testdir = joinpath(pkgdir(Octopus), "test")
    saved = _suite_rng_save()
    depth = length(_PW_BRACKET_SAVED)            # this unit's own bracket holds one entry in a real run
    mktempdir() do dir
        other = Octopus.global_rng_method() === :philox ? :splitmix : :philox
        file = joinpath(dir, "bracket.jl")
        write(file, """
            using Test, Octopus, Random
            @testset "bracket one" begin
                BRACKET_SEEN[:before] = (Octopus.global_rng_seed(), Octopus.global_rng_method(), rand())
                Octopus.set_global_rng!(; seed=0x5eed0b0e, method=$(repr(other)))
                @test Octopus.global_rng_seed() == 0x5eed0b0e
            end
            if true
                Octopus.set_global_rng!(; seed=0x0b0e)
                Random.seed!(1234)
                @testset "bracket block" begin
                    @test true
                end
            end
            if true
                BRACKET_SEEN[:raw1] = copy(Random.default_rng())
                rand(100)
                @testset "bracket draws outside its testset" begin
                    @test true
                end
            end
            if _lane_gate("bracket gated")
                BRACKET_SEEN[:raw2] = copy(Random.default_rng())
                Octopus.set_global_rng!(; seed=0x6a7e)
                @testset "bracket gated" begin
                    @test true
                end
            end
            @testset "bracket two" begin
                BRACKET_SEEN[:after] = (Octopus.global_rng_seed(), Octopus.global_rng_method(), rand())
            end
            """)
        # each probe module gets its own dict, read here through the local binding
        probe() = (seen = Dict{Symbol,Any}(); m = Module(:BracketProbe); Core.eval(m, :(const BRACKET_SEEN = $(seen)));
                   Core.eval(m, :(_lane_gate(name) = true)); (m, seen))
        (m1, seen1), (m0, seen0), (m2, seen2) = probe(), probe(), probe()
        @test pw_include_sequential(file; into=m1, bracket=_SUITE_BRACKET) == 6
        @test seen1[:after] == seen1[:before]
        @test seen1[:raw2] == seen1[:raw1]                       # the draws outside a testset were undone too
        @test (Octopus.global_rng_seed(), Octopus.global_rng_method()) == saved[1:2]
        pw_include_sequential(file; into=m0)                     # without the bracket, the same file leaks
        @test seen0[:after][1] == 0x6a7e && seen0[:after][2] === other   # the gated unit's seed, the first unit's method
        @test seen0[:after][3] != seen0[:before][3]              # every later testset reseeded from 1234
        @test seen0[:raw2] != seen0[:raw1]                       # and the draws outside a testset stayed drawn
        _suite_rng_restore(saved)
        rep = pw_open_report(joinpath(dir, "bracket_report.tsv"), "bracket.jl", pw_process_facts())
        @test pw_include(file, rep; into=m2, bracket=_SUITE_BRACKET) == (6, 0)
        close(rep.io)
        @test seen2[:after] == seen2[:before] && seen2[:raw2] == seen2[:raw1]
        @test [(l[1], l[4]) for l in pw_read_report(joinpath(dir, "bracket_report.tsv")) if l[1] in ("done", "fail")] ==
              [("done", "testset"), ("done", "block"), ("done", "block"), ("done", "gated"), ("done", "testset")]
        @test length(_PW_BRACKET_SAVED) == depth                   # every save of the probes was restored
        # The minutes table: refused when malformed, repeated or negative; read otherwise.
        tbl(text) = (p = joinpath(dir, "m.tsv"); write(p, text); p)
        @test pw_read_minutes(tbl("# c\na.jl\t1.5\t0.5\n\nb.jl\t0\t2\n")) ==
              Dict("a.jl" => (cuda=1.5, cpu=0.5), "b.jl" => (cuda=0.0, cpu=2.0))
        @test_throws ErrorException pw_read_minutes(tbl("a.jl\t1.5\n"))
        @test_throws ErrorException pw_read_minutes(tbl("a.jl\t1\t1\na.jl\t2\t2\n"))
        @test_throws ErrorException pw_read_minutes(tbl("a.jl\t-1\t1\n"))
        @test_throws ErrorException pw_read_minutes(tbl("a.jl\tNaN\t1\n"))
        @test_throws ErrorException pw_minutes_of(Dict("a.jl" => (cuda=1.0, cpu=1.0)), "b.jl"; cuda=true)
        @test pw_suite_files(joinpath(_suite_dir(), "common.jl")) == _SUITE_FILES
        # The order and the shards: slowest first on the device's column, each
        # file in exactly one shard, the least-loaded shard taking the next file.
        mins = Dict("a.jl" => (cuda=5.0, cpu=1.0), "b.jl" => (cuda=3.0, cpu=4.0),
                    "c.jl" => (cuda=3.0, cpu=2.0), "d.jl" => (cuda=1.0, cpu=3.0))
        # Restricting affinity must constrain the parent as well as
        # its children. Use equal-duration jobs to expose the CPU limit.
        even = Dict(string(i) => (cuda=1.0,cpu=1.0) for i in 1:8)
        actual = _default_workers_terms(keys(even),even;cuda=false)
        @test actual.threads == _available_cpus() ÷ (2 * Threads.nthreads())
        for (available, expected) in ((1,1),(4*Threads.nthreads(),2),(32*Threads.nthreads(),8))
            t = _default_workers_terms(keys(even),even;cuda=true,available)
            @test _default_workers(t) == max(1,min(t.memory,expected))
        end
        @test pw_order(keys(mins), mins; cuda=true) == ["a.jl", "b.jl", "c.jl", "d.jl"]
        @test pw_order(keys(mins), mins; cuda=false) == ["b.jl", "d.jl", "c.jl", "a.jl"]
        @test pw_shards(keys(mins), mins, 2; cuda=true) == [["a.jl", "d.jl"], ["b.jl", "c.jl"]]
        @test pw_shards(keys(mins), mins, 2; cuda=false) == [["b.jl", "a.jl"], ["d.jl", "c.jl"]]
        @test pw_shards(keys(mins), mins, 6; cuda=false) == [["b.jl"], ["d.jl"], ["c.jl"], ["a.jl"], String[], String[]]
        for n in 1:8, cuda in (true, false)
            sh = pw_shards(_SUITE_FILES, _SUITE_MINUTES, n; cuda=cuda)
            @test sort(reduce(vcat, sh)) == sort(_SUITE_FILES) && length(sh) == n
            @test sh == pw_shards(reverse(_SUITE_FILES), _SUITE_MINUTES, n; cuda=cuda)   # the split ignores the list's order
        end
        @test_throws ErrorException pw_shards(keys(mins), mins, 0; cuda=true)
        # The join: three files, two shards (a.jl alone; b.jl and c.jl), every
        # worker's report as a worker writes it.
        texts = Dict("a.jl" => "@testset \"A1\" begin\nend\n@testset \"A2\" begin\nend\n",
                     "b.jl" => "@testset \"B1\" begin\nend\n",
                     "c.jl" => "helper() = 1\n@testset \"C1\" begin\nend\n")
        units = Dict(f => suite_units(t; filename=f) for (f, t) in texts)
        expected = pw_expected_units(units)
        totals = Dict(f => length(u) for (f, u) in units)
        jm = Dict("a.jl" => (cuda=1.0, cpu=3.0), "b.jl" => (cuda=1.0, cpu=2.0), "c.jl" => (cuda=1.0, cpu=1.5))
        @test pw_shards(keys(jm), jm, 2; cuda=false) == [["a.jl"], ["b.jl", "c.jl"]]
        facts = ["VERSION" => "1", "threads" => "4,1", "CUDA_TESTS_ACTIVE" => "false", "pwd" => "/one",
                 "commit" => "c0ffee", "test_manifest_sha256" => "m1"]
        wlines(f, ks; fs=facts) = vcat([["worker", f, "7"]], [["fact", a, b] for (a, b) in fs],
                                       [["done", f, string(k), "testset", t, "1", "0", "0", "0", "0.1", "1"] for (k, t) in ks],
                                       [["file-complete", f, string(totals[f])], ["complete", f]])
        wres(f, ks; exitcode=0, fs=facts) =
            PWResult(PWItem(f, `true`, dir), 1, 0.0, 60.0, exitcode, 0, false, "", 0.0, false, "", wlines(f, ks; fs=fs))
        a, b, c = wres("a.jl", [(1, "A1"), (2, "A2")]), wres("b.jl", [(1, "B1")]), wres("c.jl", [(2, "C1")])
        function shard(k, rs; lane="full", digest="D", fs=facts, n=2, keep_going=false)
            p = joinpath(dir, "shard_$(k)_$(rand(UInt32)).tsv")
            pw_write_shard_report(p, k, n, lane, digest, fs, rs; keep_going)
            return pw_read_shard_report(p)
        end
        joined(reports; n=2, commit="unknown") = pw_join_shards(reports, n; suite_files=collect(keys(texts)), expected=expected,
                                                               totals=totals, minutes=jm, digest="D", commit=commit)
        s1, s2 = shard(1, [a]), shard(2, [b, c])
        @test (s1.k, s1.n, s1.lane, s1.digest, length(s1.workers)) == (1, 2, "full", "D", 1)
        @test s2.workers[2].report == c.report && s2.workers[2].seconds == 60.0
        @test joined([s1, s2]) == String[]
        @test joined([s2, s1]) == String[]                         # the order of the reports does not matter
        has(v, needle) = any(x -> occursin(needle, x), v)
        # A second header inside one file must not disappear before the join
        # counts reports. Keep the final header and every worker valid.
        path = joinpath(dir, "duplicate_header.tsv")
        pw_write_shard_report(path, 1, 2, "full", "D", facts, [a])
        clean = read(path, String)
        header = first(eachline(IOBuffer(clean); keep=true))
        @test isempty(joined([pw_read_shard_report(path), s2]))
        for prefix in (header, replace(header, "full" => "diagnostic-full"), "shard\n")
            write(path, prefix * clean)
            bad = pw_read_shard_report(path)
            @test (bad.k, bad.n, bad.lane, bad.digest) == (nothing, nothing, nothing, nothing)
            @test has(joined([bad, s2]), "duplicate shard header")
        end
        for text in (clean * header, clean * chomp(header), "shard\t1\t2\tfull\t\\q\n" * clean)
            write(path, text)
            @test !isempty(joined([pw_read_shard_report(path), s2]))
        end
        for value in ("4,1", "1,1")
            repeated = vcat(["threads" => value], facts)
            @test has(joined([shard(1, [a]; fs=repeated), s2]), "duplicate shard fact")
            dup = wres("a.jl", [(1, "A1"), (2, "A2")]; fs=repeated)
            @test has(joined([shard(1, [dup]), s2]), "duplicate worker fact")
        end
        @test has(joined([s1]), "1 shard reports, want 2") && has(joined([s1]), "shard 2/2: 0 reports") &&
              has(joined([s1]), "not run: b.jl unit 1")
        @test has(joined([s1, s1]), "shard 1/2: 2 reports") && has(joined([s1, s1]), "shard 2/2: 0 reports")
        @test has(joined([s1, shard(2, [b, c]; digest="E")]), "ran another suite")
        @test has(joined([s1, shard(2, [b, c]; lane="fast")]), "lane \"fast\"")
        @test has(joined([s1, shard(2, [b, c]; keep_going=true)]), "lane \"diagnostic-full\"")
        other_facts = ["VERSION" => "1", "threads" => "2,1", "CUDA_TESTS_ACTIVE" => "false", "pwd" => "/two"]
        v = joined([s1, shard(2, [b, c]; fs=other_facts)])
        @test has(v, "differs from shard 1 in threads") && !has(v, "in pwd")     # paths differ by design
        @test has(v, "c.jl ran under other settings than its shard")            # its own lines say 4,1
        @test has(joined([shard(1, [b]), shard(2, [a, c])]), "shard 1/2 ran b.jl, its share is a.jl")
        @test has(joined([s1, shard(2, [b, wres("c.jl", [(2, "C1")]; exitcode=1)])]), "shard 2/2: c.jl ended failed")
        twice = wres("a.jl", [(1, "A1"), (2, "A2")])
        @test has(joined([s1, shard(2, [b, c, twice])]), "reported 2 times: a.jl unit 1")
        @test has(joined([shard(1, [a]), shard(2, [b])]), "not run: c.jl unit 2")
        @test has(joined([s1, shard(2, [b, c]; n=3)]), "reports 3 shards, want 2")
        @test joined([s1, s2]; commit="c0ffee") == String[]
        @test has(joined([s1, s2]; commit="decaf"), "ran commit c0ffee, this checkout is decaf")
        other_manifest = [k == "test_manifest_sha256" ? k => "m2" : k => v for (k, v) in facts]
        @test has(joined([s1, shard(2, [wres("b.jl", [(1, "B1")]; fs=other_manifest), wres("c.jl", [(2, "C1")]; fs=other_manifest)];
                                    fs=other_manifest)]), "differs from shard 1 in test_manifest_sha256")
        # A device-active shard pair is split by the cuda column: here a.jl and c.jl, then b.jl.
        @test pw_shards(keys(jm), jm, 2; cuda=true) == [["a.jl", "c.jl"], ["b.jl"]]
        cf = [k == "CUDA_TESTS_ACTIVE" ? k => "true" : k => v for (k, v) in facts]
        ca, cb, cc = wres("a.jl", [(1, "A1"), (2, "A2")]; fs=cf), wres("b.jl", [(1, "B1")]; fs=cf), wres("c.jl", [(2, "C1")]; fs=cf)
        @test joined([shard(1, [ca, cc]; fs=cf), shard(2, [cb]; fs=cf)]) == String[]
        @test has(joined([shard(1, [ca]; fs=cf), shard(2, [cb, cc]; fs=cf)]), "shard 1/2 ran a.jl, its share is a.jl, c.jl")
        # The sweep of the bracket's blind spot: what runs as a file loads, outside every unit.
        escapes = pw_rng_escapes(Dict("e.jl" => suite_units("""
            const E1 = rand(3)
            const E2 = let rng = Xoshiro(1)
                rand(rng, 3)
            end
            e3(x) = rand()
            function e4()
                Random.seed!(1)
            end
            Random.seed!(5)
            Octopus.set_global_rng!(seed=1)
            @testset "e unit" begin
                rand()
            end
            if true
                Random.seed!(2)
                @testset "e block unit" begin
                end
            end
            """; filename="e.jl")))
        @test escapes == ["e.jl:1 (top-level statement 1) calls rand outside any testset unit",
                          "e.jl:9 (top-level statement 5) calls seed! outside any testset unit",
                          "e.jl:10 (top-level statement 6) calls set_global_rng! outside any testset unit"]
        # A typed binding evaluates its initializer now. A return annotation
        # leaves the method body deferred, including under a statement wrapper.
        typed = suite_units("""
            a = rand()
            b::Float64 = rand()
            const c::Float64 = Random.randn()
            global d::Float64 = rand(rng)
            f()::Float64 = rand()
            (g(x::T)::T) where T = rand()
            @inline h(x)::Float64 = rand()
            begin k()::Float64 = rand() end
            global m()::Float64 = rand()
            callback::Function = x -> rand()
            sampler::Function = function sample(x)::Float64; rand(); end
            y::Float64 = (() -> rand())()
            z = map(i -> rand(), 1:2)
            w::Float64 = @something rand() (i -> i)
            """; filename="typed.jl")
        @test pw_rng_escapes(Dict("typed.jl" => typed)) == [
            "typed.jl:1 (top-level statement 1) calls rand outside any testset unit",
            "typed.jl:2 (top-level statement 2) calls rand outside any testset unit",
            "typed.jl:3 (top-level statement 3) calls randn outside any testset unit",
            "typed.jl:12 (top-level statement 12) calls rand outside any testset unit",
            "typed.jl:13 (top-level statement 13) calls rand outside any testset unit",
            "typed.jl:14 (top-level statement 14) calls rand outside any testset unit"]
        # Julia evaluates argument types and where bounds when it defines
        # the method. Defaults, return annotations and bodies run on calls.
        signatures = suite_units("""
            f(x::typeof(rand()))::typeof(randn()) = randexp()
            function g(::typeof(Random.randn())...); rand(); end
            (h(x::T)::typeof(rand())) where {T<:typeof(randexp())} = x
            p(x::typeof(rand()) = randn()) = x
            q(x; y::typeof(randn()) = rand()) = y
            @inline (op::Op{typeof(rand())})(x) = randn()
            cb = (x::typeof(rand())) -> randn()
            anon = function (::typeof(rand())); randn(); end
            r(x = rand(); y = randn())::typeof(randexp()) = rand()
            function s(x::T)::typeof(rand()) where T; randn(); end
            t(x::typeof(rand(rng))) = x
            rand(x::Float64) = x
            """; filename="sig.jl")
        @test pw_rng_escapes(Dict("sig.jl" => signatures)) == [
            "sig.jl:$i (top-level statement $i) calls $name outside any testset unit"
            for (i, name) in enumerate((:rand, :randn, :randexp, :rand, :randn, :rand, :rand, :rand))]
        # The join's command line, with no report at all: red, and says so.
        out = IOBuffer()
        p = run(pipeline(ignorestatus(`$(Base.julia_cmd()) --startup-file=no $(joinpath(testdir, "join_shard_reports.jl")) auto`);
                         stdout=out, stderr=out))
        @test p.exitcode == 1 && occursin("no shard reports at all", String(take!(out)))
        r2, r3 = joinpath(dir, "auto_2.tsv"), joinpath(dir, "auto_3.tsv")
        pw_write_shard_report(r2, 1, 2, "full", "D", facts, [a])
        pw_write_shard_report(r3, 2, 3, "full", "D", facts, [b])
        p = run(pipeline(ignorestatus(`$(Base.julia_cmd()) --startup-file=no $(joinpath(testdir, "join_shard_reports.jl")) auto $(r2) $(r3)`);
                         stdout=out, stderr=out))
        @test p.exitcode == 1 && occursin("different numbers of shards", String(take!(out)))
    end
    _suite_rng_restore(saved)
end

# The bracket, live: the driver brackets every unit of this file, in a worker
# and in the sequential form alike, so the unit after the first one below starts
# from the global RNG state and the task's seed the first one found, whatever the
# first leaves set (its code outside its testset included: it is a block unit).
# Only in the suite's driver: the first unit is an untitled block, which the
# extracted runner cannot address, so the second, extracted alone, is red by its
# first assertion.
if true
    global _BRACKET_LIVE_FOUND = (Octopus.global_rng_seed(), Octopus.global_rng_method(), copy(Random.get_tls_seed()))
    Octopus.set_global_rng!(; seed=xor(_BRACKET_LIVE_FOUND[1], 0x1),
                            method=_BRACKET_LIVE_FOUND[2] === :philox ? :splitmix : :philox)
    Random.seed!(0x0b0e)
    @testset "The suite's bracket, live (1 of 2): this unit moves the global RNG and the task's seed and leaves them moved" begin
        @test (Octopus.global_rng_seed(), Octopus.global_rng_method()) != _BRACKET_LIVE_FOUND[1:2]
        @test copy(Random.get_tls_seed()) != _BRACKET_LIVE_FOUND[3]
    end
end
@testset "The suite's bracket, live (2 of 2): the next unit starts from the state the last one found" begin
    @test @isdefined(_BRACKET_LIVE_FOUND)
    @test (Octopus.global_rng_seed(), Octopus.global_rng_method()) == _BRACKET_LIVE_FOUND[1:2]
    @test copy(Random.get_tls_seed()) == _BRACKET_LIVE_FOUND[3]
end
