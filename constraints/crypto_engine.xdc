# Educational ring-oscillator TRNG. The loops are intentional.
set_property ALLOW_COMBINATORIAL_LOOPS TRUE [get_nets -hierarchical -quiet -filter {NAME =~ *u_trng/ro0*}]
set_property ALLOW_COMBINATORIAL_LOOPS TRUE [get_nets -hierarchical -quiet -filter {NAME =~ *u_trng/ro1*}]
set_property ALLOW_COMBINATORIAL_LOOPS TRUE [get_nets -hierarchical -quiet -filter {NAME =~ *u_trng/ro2*}]
set_property ALLOW_COMBINATORIAL_LOOPS TRUE [get_nets -hierarchical -quiet -filter {NAME =~ *u_trng/ro3*}]
