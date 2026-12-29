unit_method_owners(u::SuiteUnit) = u.kind===:method ? unit_symbols(u) : ()
