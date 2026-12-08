# In Magic116: source route_sum_bus6.tcl

set dir [file dirname [file normalize [info script]]]
set f [open [file join $dir route_sum_bus.tcl] r]
try {
    set batch [read $f]
} finally {
    close $f
}

set hook {set previous core_sum3_pilot}
if {[string first $hook $batch] < 0} {
    error "Expected the original route_sum_bus.tcl."
}

set addition {
    set stop_block {    if {!$connected} {
        error "No checked Metal5 crossing for sum3. No layout was painted."
    }}

    if {[string first $stop_block $template] < 0} {
        error "Expected the Metal5 version of route_sum3.tcl."
    }

    set fallback {
        if {!$connected} {
            set shifts {
                {16 0} {-16 0} {0 16} {0 -16}
                {24 0} {-24 0} {0 24} {0 -24}
                {32 0} {-32 0} {0 32} {0 -32}
                {48 0} {-48 0} {0 48} {0 -48}
            }

            set middle [expr {($ay+$qy)/2}]
            foreach offset [::corewire::offsets 20 480] {
                set track [expr {$middle+$offset}]
                set ends {}

                foreach {x y} [list $ax $ay $qx $qy] {
                    set choices {}
                    foreach shift $shifts {
                        lassign $shift dx dy
                        set col [expr {$x+$dx}]
                        set foot_y [expr {$y+$dy}]
                        if {abs($track-$foot_y) < 20} {continue}

                        set stub [::corewire::lead $x $y $col $foot_y 8]
                        set foot [::corewire::pad $col $foot_y 8]
                        set leg [::corewire::lead $col $foot_y $col $track 8]
                        set cap [::corewire::pad $col $track 8]

                        if {![available 4 $stub $net] ||
                            ![available 5 $leg $net] ||
                            ![available 6 $cap $net] ||
                            ![::corewire::via_free m5c $foot] ||
                            ![::corewire::via_free m6c $cap]} {
                            continue
                        }
                        lappend choices [list $col $stub $foot $leg $cap]
                    }
                    lappend ends $choices
                }

                lassign $ends first_choices last_choices
                foreach a $first_choices {
                    lassign $a xa stub_a foot_a leg_a cap_a
                    foreach q $last_choices {
                        lassign $q xq stub_q foot_q leg_q cap_q
                        if {abs($xa-$xq) < 16} {continue}

                        set span [::corewire::lead $xa $track $xq $track 8]
                        if {![available 6 $span $net]} {continue}

                        foreach {layer rect} [list \
                            m4 $stub_a m5c $foot_a m5 $leg_a m6c $cap_a \
                            m6 $span \
                            m6c $cap_q m5 $leg_q m5c $foot_q m4 $stub_q] {
                            ::corewire::emit $net $layer $rect
                        }
                        puts "$net: Metal6 crossing at y=$track"
                        set connected 1
                        break
                    }
                    if {$connected} {break}
                }
                if {$connected} {break}
            }
        }

        if {!$connected} {
            error "No checked Metal5 or Metal6 crossing for $net. No layout was painted."
        }
    }

    set template [string map [list $stop_block $fallback] $template]
    set previous core_sum3_pilot
}

eval [string map [list $hook $addition] $batch]
