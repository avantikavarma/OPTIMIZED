# In Magic116: source route_inputs8_cross.tcl

set dir [file dirname [file normalize [info script]]]
set f [open [file join $dir route_inputs8.tcl] r]
try {
    set driver [read $f]
} finally {
    close $f
}

set marker {        if {!$connected} {
            error "No local Metal4 or Metal5 path for $net. No layout was painted."
        }}

if {[string first $marker $driver] < 0} {
    error "Expected the version of route_inputs8.tcl with the Metal5 fallback."
}

set crossing {
        if {!$connected} {
            set middle_y [expr {($ay+$qy)/2}]
            foreach offset [::corewire::offsets 24 480] {
                set track [expr {$middle_y+$offset}]
                if {abs($track-$ay) < 20 || abs($track-$qy) < 20} {
                    continue
                }

                foreach shift_a {16 -16 24 -24 32 -32 48 -48} {
                    set col_a [expr {$ax+$shift_a}]
                    set stub_a [::corewire::lead $ax $ay $col_a $ay 8]
                    set foot_a [::corewire::pad $col_a $ay 8]
                    set top_a [::corewire::pad $col_a $track 8]
                    set leg_a [::corewire::lead $col_a $ay $col_a $track 8]
                    if {![available 4 $stub_a $net] ||
                        ![available 5 $leg_a $net] ||
                        ![::corewire::via_free m5c $foot_a] ||
                        ![::corewire::via_free m6c $top_a]} {
                        continue
                    }

                    foreach shift_q {16 -16 24 -24 32 -32 48 -48} {
                        set col_q [expr {$qx+$shift_q}]
                        if {abs($col_a-$col_q) < 16} {continue}

                        set stub_q [::corewire::lead $qx $qy $col_q $qy 8]
                        set foot_q [::corewire::pad $col_q $qy 8]
                        set top_q [::corewire::pad $col_q $track 8]
                        set leg_q [::corewire::lead $col_q $qy $col_q $track 8]
                        set bridge [::corewire::lead $col_a $track $col_q $track 8]

                        if {![available 4 $stub_q $net] ||
                            ![available 5 $leg_q $net] ||
                            ![available 6 $bridge $net] ||
                            ![::corewire::via_free m5c $foot_q] ||
                            ![::corewire::via_free m6c $top_q]} {
                            continue
                        }

                        foreach {layer rect} [list \
                            m4 $stub_a m5c $foot_a m5 $leg_a m6c $top_a \
                            m6 $bridge \
                            m6c $top_q m5 $leg_q m5c $foot_q m4 $stub_q] {
                            ::corewire::emit $net $layer $rect
                        }
                        puts "  $net: crossed on Metal6 at y=$track"
                        set connected 1
                        break
                    }
                    if {$connected} {break}
                }
                if {$connected} {break}
            }
        }
        if {!$connected} {
            error "No checked Metal4-Metal6 route for $net. No layout was painted."
        }
}

eval [string map [list $marker $crossing] $driver]
