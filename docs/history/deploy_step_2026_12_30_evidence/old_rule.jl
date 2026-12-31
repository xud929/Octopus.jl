# Process-local negative control. Restore F5's former 1 m rule for both models.
@eval Octopus _dk_survival_lost(v) = !all(isfinite,v) || max(abs(v[1]),abs(v[3])) > 1.0
