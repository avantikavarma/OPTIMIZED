# In Magic116: source route_after_sum.tcl

set dir [file dirname [file normalize [info script]]]
set checkpoint [file join $dir core_sum_bus_through_7.mag]
if {![file isfile $checkpoint]} {
    error "Missing $checkpoint"
}

set f [open [file join $dir route_resume.tcl] r]
try {
    set code [read $f]
} finally {
    close $f
}

set filter {if {$net eq "sum3"} {continue}}
if {[string first $filter $code] < 0} {
    error "Expected route_resume.tcl with the sum3 filter."
}

eval [string map [list \
    core_sum3_pilot.mag core_sum_bus_through_7.mag \
    core_50k_sum3_power core_50k_sumbus_power \
    core_50k_routed_v2 core_50k_routed_v3 \
    $filter {if {[regexp {^sum[0-7]$} $net]} {continue}} \
] $code]
