# In Magic116: source route_sum_bus.tcl

set dir [file dirname [file normalize [info script]]]
cd $dir

set f [open route_sum3.tcl r]
try {
    set template [read $f]
} finally {
    close $f
}

set previous core_sum3_pilot
if {![file isfile "${previous}.mag"]} {
    error "Missing ${previous}.mag"
}

foreach bit {4 0 1 2 5 6 7} {
    set next core_sum_bus_through_${bit}
    puts "Routing sum$bit: u_add/S$bit -> u_acc_clear/S$bit"
    flush stdout

    set script [string map [list \
        core_inputs8_pilot.mag "${previous}.mag" \
        core_sum3_pilot $next \
        S3 S$bit \
        sum3 sum$bit \
    ] $template]

    if {[catch {uplevel #0 $script} message options]} {
        puts "Last saved checkpoint: ${previous}.mag"
        return -options $options $message
    }
    if {![file isfile "${next}.mag"]} {
        error "Expected ${next}.mag after routing sum$bit."
    }
    set previous $next
}

puts "Full sum-bus checkpoint: ${previous}.mag"
