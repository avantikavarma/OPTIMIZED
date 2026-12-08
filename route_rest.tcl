# In Magic116: source route_rest.tcl
# Input:  core_inputs8_pilot.mag
# Output: core_50k_complete_candidate.mag, if every net routes.

set dir [file dirname [file normalize [info script]]]
cd $dir

foreach path {route50.tcl core_inputs8_pilot.mag} {
    if {![file isfile $path]} {error "Missing $path in $dir"}
}

set f [open route50.tcl r]
try {
    set builder [read $f]
} finally {
    close $f
}

set builder [string map {
    core_50k_placement.mag core_inputs8_pilot.mag
    core_50k_row_power core_50k_pilot_power
    core_50k_row_routed core_50k_complete_candidate
    {foreach pattern {Vdd Gnd buffered_clk acc_next* max_next* *}}
    {foreach pattern {buffered_clk Vdd Gnd acc_next* max_next* *}}
} $builder]

if {![regexp -indices -line {^[ \t]*set launch[ \t]+\{[ \t]*$} \
        $builder match]} {
    error "Could not find the launch block in route50.tcl."
}
set insert_at [expr {[lindex $match 1] + 1}]

set patch {
    # The existing layout already connects each registered Q
    # to its matching adder A pin. Keep Q in the routing queue
    # so the router can branch from it to the other sinks.
    set remaining {}
    set skipped 0
    foreach row $::compact50::rows {
        lassign [split $row "\t"] net endpoint
        if {[regexp {^in([0-7])_r$} $net -> bit] &&
            $endpoint eq "u_add/A$bit"} {
            incr skipped
            continue
        }
        lappend remaining $row
    }
    if {$skipped != 8} {
        error "Expected eight verified adder inputs in the routing table, found $skipped."
    }
    set ::compact50::rows $remaining
    puts "Keeping eight pre-routed adder inputs. Routing remaining endpoints."
    flush stdout

    # Clock driver first, on a reserved M6 track.
    set code [replace_required $code \
        {set points [dict get $endpoints $net]} {
            set normal_bus_y $bus_y
            set points [dict get $endpoints $net]
            if {$net eq "buffered_clk"} {
                set bus_y 2110
                set driver {}
                set sinks {}
                foreach point $points {
                    if {[lindex $point 0] eq "u_clkdrv/clk_out"} {
                        set driver $point
                    } else {
                        lappend sinks $point
                    }
                }
                if {$driver eq {}} {error "Missing clock-driver output."}
                set points [linsert $sinks 0 $driver]
            }
        }]

    set code [replace_required $code \
        {incr bus_y 28} \
        {set bus_y [expr {$normal_bus_y+28}]}]

    # Try the preferred clock-driver escape before the general search.
    set code [replace_required $code \
        {set stem_x [offsets $step [expr {$fine ? 48 : 36}]]} {
            set stem_x [offsets $step [expr {$fine ? 48 : 36}]]
            if {$id eq "u_clkdrv/clk_out"} {
                set stem_y [linsert \
                    [lsearch -all -inline -not -exact $stem_y 27] 0 27]
            }
        }]
}

set before [string range $builder 0 [expr {$insert_at-1}]]
set after [string range $builder $insert_at end]
eval "$before\n$patch\n$after"
