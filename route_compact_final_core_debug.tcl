# In Magic116: source route_compact_final_core_debug.tcl

namespace eval compact50_debug {
    proc run {dir} {
        set path [file join $dir route_compact_final_core.tcl]
        set f [open $path r]
        try {
            set builder [read $f]
        } finally {
            close $f
        }

        set marker {uplevel #0 $code}
        if {[string first $marker $builder] < 0} {
            error "Could not find the router launch line in $path"
        }

        set launch {
            # Log each net and the exact endpoint being routed.
            set code [replace_required $code \
                {foreach point $points {lappend cols [escape $net $point $bus_y]}} {
                    puts "Routing $net: [llength $points] endpoints, M6 y=$bus_y"
                    set endpoint_number 0
                    foreach point $points {
                        incr endpoint_number
                        set endpoint [lindex $point 0]
                        puts "  $endpoint_number/[llength $points] $endpoint"
                        flush stdout
                        set column [escape $net $point $bus_y]
                        lappend cols $column
                        puts "    Connected $endpoint via M5 x=$column"
                        flush stdout
                    }
                }]

            # Show progress through difficult escapes without stopping early.
            set code [replace_required $code \
                {set stem_x [offsets $step [expr {$fine ? 48 : 36}]]} {
                    set stem_x [offsets $step [expr {$fine ? 48 : 36}]]
                    set candidates 0
                    set total [expr {[llength $stem_x] * [llength $stem_y]}]
                }]

            set code [replace_required $code \
                {set ex [expr {$x+$dx}]} {
                    incr candidates
                    if {$candidates % 100 == 0} {
                        puts "    $id: checked $candidates/$total escape positions"
                        flush stdout
                    }
                    set ex [expr {$x+$dx}]
                }]

            uplevel #0 $code
        }

        uplevel #0 [string map [list $marker $launch] $builder]
    }
}

compact50_debug::run [file dirname [file normalize [info script]]]
