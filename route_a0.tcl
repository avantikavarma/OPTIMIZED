# In Magic116: source route_a0.tcl

namespace eval a0_pilot {
    proc text {path} {
        set f [open $path r]
        try {
            return [read $f]
        } finally {
            close $f
        }
    }

    proc pin {id name} {
        lassign [dict get $::corewire::instances $id] cell dx dy
        set matches {}
        foreach line [split [text "${cell}.mag"] "\n"] {
            if {[regexp {^rlabel\s+metal2\s+(-?\d+)\s+(-?\d+)\s+(-?\d+)\s+(-?\d+)\s+-?\d+\s+(\S+)\s*$} \
                    $line -> x1 y1 x2 y2 label] && $label eq $name} {
                lappend matches [list \
                    [expr {$x1+$dx}] [expr {$y1+$dy}] \
                    [expr {$x2+$dx}] [expr {$y2+$dy}]]
            }
        }
        if {[llength $matches] != 1} {
            error "Expected one Metal2 label for $id/$name."
        }
        return [lindex $matches 0]
    }

    proc inside {rect} {
        lassign $rect l b r t
        return [expr {$l >= -12 && $b >= -8 && $r <= 2692 && $t <= 2272}]
    }

    proc available {metal rect net {owned {}}} {
        return [expr {[inside $rect] &&
            [::corewire::free $metal $rect $net $owned]}]
    }

    proc escape {net id name preferred} {
        set pin_box [pin $id $name]
        lassign $pin_box x1 y1 x2 y2
        set x [expr {($x1+$x2)/2}]
        set y [expr {($y1+$y2)/2}]
        set owned [::corewire::owns 2 $pin_box]
        if {[dict size $owned] == 0} {
            error "$id/$name does not touch Metal2."
        }

        puts "Finding a local escape for $id/$name at ($x,$y)"
        set candidates $preferred
        foreach dy [::corewire::offsets 3 54] {
            foreach dx [::corewire::offsets 3 36] {
                lappend candidates [list $dx $dy]
            }
        }

        foreach candidate $candidates {
            lassign $candidate dx dy
            set vx [expr {$x+$dx}]
            set vy [expr {$y+$dy}]
            set via3 [::corewire::pad $vx $vy 6]
            if {![available 2 $via3 $net $owned] ||
                ![::corewire::via_free m3c $via3]} {
                continue
            }

            # Try both possible Metal2 bends.
            foreach corner [list [list $x $vy] [list $vx $y]] {
                lassign $corner cx cy
                set first [::corewire::lead $x $y $cx $cy 4]
                set second [::corewire::lead $cx $cy $vx $vy 4]
                if {![available 2 $first $net $owned] ||
                    ![available 2 $second $net $owned]} {
                    continue
                }

                # Stagger the M3 and M4 contacts by 12 lambda.
                foreach step {{0 12} {0 -12} {-12 0} {12 0}} {
                    lassign $step sx sy
                    set ux [expr {$vx+$sx}]
                    set uy [expr {$vy+$sy}]
                    set via4 [::corewire::pad $ux $uy 8]
                    set link [::corewire::lead $vx $vy $ux $uy 8]
                    if {![available 3 $link $net] ||
                        ![available 4 $via4 $net] ||
                        ![::corewire::via_free m4c $via4]} {
                        continue
                    }

                    ::corewire::emit $net m2 $first
                    ::corewire::emit $net m2 $second
                    ::corewire::emit $net m2 $via3
                    ::corewire::emit $net m3c $via3
                    ::corewire::emit $net m3 $link
                    ::corewire::emit $net m4c $via4
                    puts "  Metal4 landing at ($ux,$uy)"
                    return [list $ux $uy]
                }
            }
        }
        error "No local Metal4 escape found for $id/$name."
    }

    proc run {dir} {
        cd $dir
        set source core_50k_placement.mag
        set output core_a0_pilot
        if {[file exists "${output}.mag"]} {
            error "${output}.mag already exists. Move it aside before rerunning."
        }

        set code [text place_and_route_core_tapfix.tcl]
        if {[regsub -line {^corewire::build[ \t]*$} $code {} code] != 1} {
            error "Could not find the router's final build command."
        }
        uplevel #0 $code

        foreach variable {
            fixed fixed_index fixed_vias metal1_contacts
            instances planned planned_index shapes new_vias
        } {
            set ::corewire::$variable {}
        }
        set ::corewire::top 0
        ::corewire::read_layout $source 0 0 1
        dict for {metal rects} $::corewire::fixed {
            foreach rect $rects {
                ::corewire::index_add fixed_index $metal $rect $rect
            }
        }

        set net in0_r
        lassign [escape $net u_add A0 {{-9 -36}}] ax ay
        lassign [escape $net u_reg_in0 Q {}] qx qy

        set connected 0
        foreach corner [list [list $ax $qy] [list $qx $ay]] {
            lassign $corner cx cy
            set first [::corewire::lead $ax $ay $cx $cy 8]
            set second [::corewire::lead $cx $cy $qx $qy 8]
            if {[available 4 $first $net] && [available 4 $second $net]} {
                ::corewire::emit $net m4 $first
                ::corewire::emit $net m4 $second
                set connected 1
                break
            }
        }
        if {!$connected} {
            error "Both pins escaped to Metal4, but both local bends were blocked."
        }

        # Leave the original placement intact. Paint only a separate copy.
        file copy $source "${output}.mag"
        load $output
        snap internal
        foreach shape $::corewire::shapes {
            lassign $shape layer rect
            box {*}$rect
            paint $layer
        }
        box $ax $ay $ax $ay
        label in0_r m4
        save $output
        drc check
        drc catchup
        drc count
        extract all
        puts "Saved ${output}.mag. Verify the two endpoints in ${output}.ext."
    }
}

a0_pilot::run [file dirname [file normalize [info script]]]
