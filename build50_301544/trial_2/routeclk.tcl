# In Magic116: source routeclk.tcl

set dir [file dirname [file normalize [info script]]]
set path [file join $dir route50.tcl]

set f [open $path r]
try {
    set builder [read $f]
} finally {
    close $f
}

# Change the order that route50.tcl requests.
set old_order {foreach pattern {Vdd Gnd buffered_clk acc_next* max_next* *}}
set new_order {foreach pattern {buffered_clk Vdd Gnd acc_next* max_next* *}}

if {[string first $old_order $builder] < 0} {
    error "Could not find the row-power routing order in route50.tcl."
}
set builder [string map [list $old_order $new_order] $builder]

# Find the launch block itself.
if {![regexp -indices -line {^[ \t]*set launch[ \t]+\{[ \t]*$} \
        $builder match]} {
    error "Could not find the launch block in route50.tcl."
}
set insert_at [expr {[lindex $match 1] + 1}]

set patch {
    # Try the clock driver's known local exit before other offsets.
    set code [replace_required $code \
        {set stem_x [offsets $step [expr {$fine ? 48 : 36}]]} {
            set stem_x [offsets $step [expr {$fine ? 48 : 36}]]
            if {$id eq "u_clkdrv/clk_out"} {
                set stem_y [linsert \
                    [lsearch -all -inline -not -exact $stem_y 27] 0 27]
            }
        }]

    # Put the clock driver first and reserve a separate M6 clock track.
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
                if {$driver eq {}} {
                    error "Missing buffered-clock driver output."
                }
                set points [linsert $sinks 0 $driver]
            }
        }]

    # Keep the normal track sequence for the remaining nets.
    set code [replace_required $code \
        {incr bus_y 28} \
        {set bus_y [expr {$normal_bus_y+28}]}]
}

set before [string range $builder 0 [expr {$insert_at-1}]]
set after [string range $builder $insert_at end]
eval "$before\n$patch\n$after"
