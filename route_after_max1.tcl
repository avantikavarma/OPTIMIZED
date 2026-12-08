# In Magic116: source route_after_max1.tcl

set dir [file dirname [file normalize [info script]]]

if {![file isfile [file join $dir core_max1_pilot.mag]]} {
    error "Missing core_max1_pilot.mag."
}

set f [open [file join $dir route_rest.tcl] r]
try {
    set code [read $f]
} finally {
    close $f
}

set marker {lassign [split $row "\t"] net endpoint}
if {[string first $marker $code] < 0} {
    error "Expected the original route_rest.tcl."
}

set filter {
        lassign [split $row "\t"] net endpoint

        # Keep the eight verified adder-to-clear routes.
        if {[regexp {^sum[0-7]$} $net]} {continue}

        # Keep the verified max1 branch to the subtractor.
        if {$net eq "max1" && $endpoint eq "u_sub/B1"} {continue}
}

eval [string map [list \
    core_inputs8_pilot.mag core_max1_pilot.mag \
    core_50k_pilot_power core_50k_max1_power \
    core_50k_complete_candidate core_50k_routed_v4 \
    $marker $filter \
] $code]
