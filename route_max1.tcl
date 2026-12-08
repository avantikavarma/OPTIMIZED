# In Magic116: source route_max1.tcl

set dir [file dirname [file normalize [info script]]]
set f [open [file join $dir route_sum3.tcl] r]
try {
    set code [read $f]
} finally {
    close $f
}

set edits [list \
    core_inputs8_pilot.mag core_sum_bus_through_7.mag \
    core_sum3_pilot core_max1_pilot \
    {escape $net u_acc_clear S3 {}} {escape $net u_sub B1 {}} \
    {escape $net u_add S3 {}} {escape $net u_max_ff1 Q {}} \
    sum3 max1 \
]

foreach {old new} $edits {
    if {[string first $old $code] < 0} {
        error "Expected the Metal5 route_sum3.tcl. Missing: $old"
    }
}

eval [string map $edits $code]
