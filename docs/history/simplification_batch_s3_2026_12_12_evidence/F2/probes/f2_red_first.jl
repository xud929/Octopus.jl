# numactl --cpunodebind=0 --membind=0 jl-F2 --project=<tree> --threads=4 f2_red_first.jl (unit F2, 2026-12-12): the
# behaviours unit F2 changes, each asserted as the new tests assert it, on the tree the project names (the base's archive
# copy, then F2's tree): PASS, FAIL or ERROR per assertion. Red first: every line FAIL or ERROR on the base, PASS after.
using Octopus, Logging
const O = Octopus
P(s, T) = O._cross_backend_in_precision(s, T)
op(s, T=Float64) = only(O._rounding_compiled_ops(P(s, T)))
regimes(s, T) = join((d.regime for (_, d) in O._rounding_declared_members(O._rounding_compiled_ops(P(s, T)), T)), " || ")
declares(s, T, words) = occursin(words, regimes(s, T))
function check(name, f)
    v = try
        f() ? "PASS" : "FAIL"
    catch err
        "ERROR (" * first(sprint(showerror, err), 120) * ")"
    end
    println(rpad(v, 6), " ", name); flush(stdout)
end
tree = isfile(joinpath(pkgdir(Octopus), "TREE")) ? readchomp(joinpath(pkgdir(Octopus), "TREE")) * " (archive copy)" :
       readchomp(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`) * " + worktree"
println("# tree ", tree, " at ", pkgdir(Octopus))
faced = SBendSpec(L=1.0, angle=0.1, e1=0.1, e2=0.1, tilt=0.3)
# RV-13: per coordinate, the precision's causes only
check("RV-13: the faced bend tilted 0.3 rad names no Float32-only cause in Float64", () -> !occursin("Float32", regimes(faced, Float64)))
check("RV-13: its y bounded in Float64 by the translation alone (the merge's summary 8192 is the misaligned curved element's, which does not name y)",
      () -> (d = O._declared_class(op(faced)); O._declared_exact(d, Float64, :y) ==
             O._declared_exact(only(k for k in O._declared_causes(d) if occursin("translation", k.regime)), Float64) < 8192))
# small observation (7)
check("(7): docs/todo.md absent reads `nothing`, not an error", () -> O._todo_open_rows(O._todo_text(joinpath(mktempdir(), "todo.md"))) === nothing)
# RV-4 and small observations (3) to (6): the guards at the measured onsets
check("RV-4 pitch: a 0.1 mrad pitch on a sextupole is below the pitched frame's lower edge",
      () -> !declares(SextupoleSpec(L=0.25, k2=6.0, nst=2, x_pitch=1.0e-4), Float64, "pitched frame"))
check("RV-4 pitch: a 0.2 mrad pitch on a sextupole is inside it", () -> declares(SextupoleSpec(L=0.25, k2=6.0, nst=2, x_pitch=2.0e-4), Float64, "pitched frame"))
check("(3): a Float32 bend with x_offset 1e-4 alone picks up no pitched frame from rounding",
      () -> !declares(SBendSpec(L=1.0, angle=0.1, nst=2, x_offset=1.0e-4), Float32, "pitched frame"))
check("RV-4 translation: a 0.5 mm offset is not declared, 1.5 mm is",
      () -> !declares(SextupoleSpec(L=0.25, k2=6.0, nst=2, x_offset=5.0e-4), Float64, "translation") &&
            declares(SextupoleSpec(L=0.25, k2=6.0, nst=2, x_offset=1.5e-3), Float64, "translation"))
check("RV-4 skew: a Forest-Ruth drift-kick body with a sextupole k2 5 is not declared",
      () -> !declares(SBendSpec(L=1.0, angle=0.1, k2=5.0, nst=3, integrator_order=4, bend_model=:drift_kick), Float64, "drift-kick body"))
check("RV-4 skew: a skew gradient at order 2 is not declared",
      () -> !declares(SBendSpec(L=1.0, angle=0.3, k1s=1.0, nst=4, bend_model=:drift_kick), Float64, "drift-kick body"))
check("RV-4 many steps: a Float64 body of 32 steps is not declared, 64 is",
      () -> !declares(SBendSpec(L=1.0, angle=0.1, nst=32, integrator_order=4, bend_model=:drift_kick), Float64, "body steps") &&
            declares(SBendSpec(L=1.0, angle=0.1, nst=64, integrator_order=4, bend_model=:drift_kick), Float64, "body steps"))
check("RV-4 many steps: a Float32 body of 24 steps (1.51 of C_A max(envX, 1) on the base) is declared",
      () -> declares(SBendSpec(L=1.0, angle=0.1, nst=24, integrator_order=4, bend_model=:drift_kick), Float32, "body steps"))
check("RV-4 near round: a beam of eta 0.1 is not declared, 0.07 is",
      () -> (nr(eta) = GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, beta=(1.0, 1.0),
                 sigma=(100.0e-6 * sqrt((1 + eta) / (1 - eta)), 100.0e-6)));
             !declares(nr(0.1), Float64, "nearly round") && declares(nr(0.07), Float64, "nearly round")))
check("(5) solenoid: 3.0 and 3.3 rad per step are not declared, 3.14 is",
      () -> !declares(SolenoidSpec(L=2.0, ks=3.0), Float64, "solenoid") && !declares(SolenoidSpec(L=2.0, ks=3.3), Float64, "solenoid") &&
            declares(SolenoidSpec(L=2.0, ks=3.14), Float64, "solenoid"))
check("(6) patch: 1 cm turned by 0.05 rad is not declared, 5 cm is",
      () -> !declares(PatchSpec(dz=0.01, angle_x=0.05, angle_y=-0.03, angle_s=0.05), Float64, "patch") &&
            declares(PatchSpec(dz=0.05, angle_x=0.05, angle_y=-0.03, angle_s=0.05), Float64, "patch"))
check("(4) quarter turn: a Float32 bend at the 1.56 edge is inside, as in Float64",
      () -> declares(SBendSpec(L=1.0, h=1.56, b0=1.56), Float32, "quarter or half turn") && declares(SBendSpec(L=1.0, h=1.56, b0=1.56), Float64, "quarter or half turn"))
# RV-3: the two wide bounds by the rule
nr2 = GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, beta=(1.0, 1.0), sigma=(100.0e-6 * sqrt(1.02 / 0.98), 100.0e-6)))
check("RV-3: the near-round exact bound in Float64 is 1024", () -> O._declared_exact(O._declared_class(op(nr2)), Float64) == 1024)
check("RV-3: the skew body's Float32 exact bound is 1024",
      () -> O._declared_exact(O._declared_class(op(SBendSpec(L=1.0, angle=0.3, k1s=1.0, nst=3, integrator_order=4, bend_model=:drift_kick), Float32)), Float32) == 1024)
