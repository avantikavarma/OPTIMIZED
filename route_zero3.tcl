# In Magic116: source zero3.tcl

set dir [file dirname [file normalize [info script]]]

proc zero3_read {path} {
    set f [open $path r]
    try {
        return [read $f]
    } finally {
        close $f
    }
}

set bus [zero3_read [file join $dir route_sum_bus6.tcl]]
if {![regexp {(?s)set fallback \{\n(.*?)\n    \}\n\s*set template} \
        $bus -> fallback]} {
    error "Could not find the Metal6 fallback in route_sum_bus6.tcl."
}

set code [zero3_read [file join $dir route_sum3.tcl]]
set stop_block {    if {!$connected} {
        error "No checked Metal5 crossing for sum3. No layout was painted."
    }}

set edits [list \
    $stop_block $fallback \
    core_inputs8_pilot.mag core_max1_pilot.mag \
    core_sum3_pilot core_zero3_pilot \
    {escape $net u_acc_clear S3 {}} {escape $net u_zero in3 {}} \
    {escape $net u_add S3 {}} {escape $net u_reg_in3 Q {}} \
    sum3 in3_r \
]

foreach {old new} $edits {
    if {[string first $old $code] < 0} {
        error "Expected the working Metal5 version of route_sum3.tcl. Missing: $old"
    }
}

# Add the fallback first, then rename the net and endpoints.
set code [string map [lrange $edits 0 1] $code]
eval [string map [lrange $edits 2 end] $code]
