using Octopus, Test
policy = MultiProcessExecutionPolicy(shard=:balanced,turn_value_buffer=7)
rep = Octopus._contract_default_initial_rep(16)
for report in (configuration_report(policy), configuration_report(policy,rep),
               configuration_report(TrackingTask((DriftSpec(L=0.),);policy),rep).policy)
    @show map(e->e.name,report)
    @test count(e -> e.name === :shard && e.requested === :balanced, report) == 1
end
