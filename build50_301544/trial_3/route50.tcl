# In Magic116: source route_compact_row_power.tcl

namespace eval row_power {
    variable feeds {}

    proc read_text {path} {
        set f [open $path r]
        try {
            return [read $f]
        } finally {
            close $f
        }
    }

    proc prepare {source target} {
        variable feeds
        set feeds {}

        set layout [read_text $source]
        set groups {}
        set id ""

        foreach line [split $layout "\n"] {
            if {[regexp {^use\s+(\S+)\s+(\S+)\s*$} $line -> child instance]} {
                set id ""
                if {$child eq "sff_redesigned_v2"} {
                    set id $instance
                }
            } elseif {$id ne "" &&
                      [regexp {^transform\s+1\s+0\s+(-?\d+)\s+0\s+1\s+(-?\d+)\s*$} \
                          $line -> x y]} {
                dict lappend groups $y [list $x $id]
                set id ""
            }
        }

        if {[dict size $groups] != 6} {
            error "Expected six SFF rows in $source."
        }

        # The redesigned SFF has full-width M1 rails at y=0..8
        # and y=98..106 in its own coordinates.
        set metal "<< metal1 >>\n"
        set count 0
        dict for {y entries} $groups {
            set entries [lsort -integer -index 0 $entries]
            incr count [llength $entries]
            lassign [lindex $entries 0] previous feed
            dict set feeds $feed 1

            foreach entry [lrange $entries 1 end] {
                lassign $entry x instance
                if {$x-$previous != 540} {
                    error "Unexpected SFF spacing before $instance. Expected 520 lambda plus a 20 lambda gap."
                }
                set left [expr {$previous+516}]
                set right [expr {$x+4}]
                append metal "rect $left $y $right [expr {$y+8}]\n"
                append metal "rect $left [expr {$y+98}] $right [expr {$y+106}]\n"
                set previous $x
            }
        }

        if {$count != 26} {error "Expected 26 SFFs. Found $count."}
        set first_use [string first "\nuse " $layout]
        if {$first_use < 0} {error "No instances found in $source."}

        # Write a separate placement with the M1 bridges between SFFs.
        set layout [string replace $layout $first_use $first_use "\n$metal"]
        set f [open $target w]
        try {
            puts -nonewline $f $layout
        } finally {
            close $f
        }
        puts "Prepared six SFF row feeds for Vdd and six for Gnd."
    }

    proc run {dir} {
        cd $dir
        if {[file exists core_50k_row_routed_t3.mag]} {
            error "core_50k_row_routed_t3.mag already exists. Move it aside before rerouting."
        }
        prepare core_50k_placement_t3.mag core_50k_row_power_t3.mag

        set builder [read_text route_compact_final_core.tcl]
        set add_marker {lappend rows [join [linsert [pin $instances $endpoint] 0 $net] "\t"]}
        set launch_marker {uplevel #0 $code}
        foreach marker [list $add_marker $launch_marker] {
            if {[string first $marker $builder] < 0} {
                error "Unexpected version of route_compact_final_core.tcl."
            }
        }

        set filter {
            lassign [split $endpoint /] id pin_name
            lassign [dict get $instances $id] child dx dy
            if {$net in {Vdd Gnd} && $child eq "sff_redesigned_v2" &&
                ![dict exists $::row_power::feeds $id]} {
                return
            }
            lappend rows [join [linsert [pin $instances $endpoint] 0 $net] "\t"]
        }

        set launch {
            set code [replace_required $code \
                {foreach pattern {acc_next* max_next* *}} \
                {foreach pattern {Vdd Gnd buffered_clk acc_next* max_next* *}}]

            set code [replace_required $code \
                {foreach point $points {lappend cols [escape $net $point $bus_y]}} {
                    set position 0
                    foreach point $points {
                        incr position
                        puts "Routing $net $position/[llength $points]: [lindex $point 0]"
                        flush stdout
                        lappend cols [escape $net $point $bus_y]
                    }
                }]

            set code [replace_required $code \
                {set stem_x [offsets $step [expr {$fine ? 48 : 36}]]} {
                    set stem_x [offsets $step [expr {$fine ? 48 : 36}]]
                    set candidates 0
                }]

            set code [replace_required $code \
                {set ex [expr {$x+$dx}]} {
                    incr candidates
                    if {$candidates % 200 == 0} {
                        puts "  $id: checked $candidates candidate positions"
                        flush stdout
                    }
                    if {$candidates > 1600} {
                        return -code error -errorcode [list COREWIRE ESCAPE $net] \
                            "Search limit reached for $net at $id ($x,$y)."
                    }
                    set ex [expr {$x+$dx}]
                }]

            uplevel #0 $code
        }

        set builder [string map [list \
            core_50k_placement_t3.mag core_50k_row_power_t3.mag \
            core_50k_routed core_50k_row_routed_t3 \
            $add_marker $filter \
            $launch_marker $launch \
        ] $builder]
        uplevel #0 $builder
    }
}

row_power::run [file dirname [file normalize [info script]]]
