# In Magic116: source route_resume.tcl

set dir [file dirname [file normalize [info script]]]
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
        if {$net eq "sum3"} {continue}
}

eval [string map [list \
    core_inputs8_pilot.mag core_sum3_pilot.mag \
    core_50k_pilot_power core_50k_sum3_power \
    core_50k_complete_candidate core_50k_routed_v2 \
    $marker $filter \
] $code]
