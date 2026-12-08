# In Magic116: source route_inputs8.tcl

set dir [file dirname [file normalize [info script]]]
set f [open [file join $dir route_a0.tcl] r]
try {
    set code [read $f]
} finally {
    close $f
}

set first [string first {set net in0_r} $code]
set last [string first {# Leave the original placement intact.} $code]
set old_label "box \$ax \$ay \$ax \$ay\n        label in0_r m4"

if {$first < 0 || $last <= $first ||
    [string first $old_label $code] < 0} {
    error "Expected the original route_a0.tcl pilot script."
}

set routes {
    set landing_labels {}
    for {set bit 0} {$bit < 8} {incr bit} {
        set net in${bit}_r
        puts "Planning bit $bit: u_reg_in$bit/Q -> u_add/A$bit"
        flush stdout

        set preferred {}
        if {$bit == 0} {set preferred {{-9 -36}}}
        lassign [escape $net u_add A$bit $preferred] ax ay
        lassign [escape $net u_reg_in$bit Q {}] qx qy

        # Try two L-shaped paths and several Metal4 detours.
        set paths [list \
            [list $ax $ay $ax $qy $qx $qy] \
            [list $ax $ay $qx $ay $qx $qy]]
        set mid_y [expr {($ay+$qy)/2}]
        foreach offset [::corewire::offsets 16 192] {
            set track [expr {$mid_y+$offset}]
            lappend paths [list $ax $ay $ax $track $qx $track $qx $qy]
        }

        set connected 0
        foreach path $paths {
            set shapes {}
            set ok 1
            for {set i 0} {$i < [llength $path]-2} {incr i 2} {
                lassign [lrange $path $i [expr {$i+3}]] x y xx yy
                set rect [::corewire::lead $x $y $xx $yy 8]
                if {![available 4 $rect $net]} {
                    set ok 0
                    break
                }
                lappend shapes $rect
            }
            if {$ok} {
                foreach rect $shapes {
                    ::corewire::emit $net m4 $rect
                }
                set connected 1
                break
            }
        }

        # If Metal4 is blocked, cross vertically on Metal5.
        if {!$connected} {
            set middle [expr {($ax+$qx)/2}]
            foreach offset [::corewire::offsets 16 1344] {
                set col [expr {$middle+$offset}]
                set first_leg [::corewire::lead $ax $ay $col $ay 8]
                set trunk [::corewire::lead $col $ay $col $qy 8]
                set last_leg [::corewire::lead $col $qy $qx $qy 8]
                set via_a [::corewire::pad $col $ay 8]
                set via_q [::corewire::pad $col $qy 8]

                if {[::corewire::near $via_a $via_q 4] ||
                    ![::corewire::via_free m5c $via_a] ||
                    ![::corewire::via_free m5c $via_q] ||
                    ![available 4 $first_leg $net] ||
                    ![available 4 $last_leg $net] ||
                    ![available 5 $trunk $net]} {
                    continue
                }

                ::corewire::emit $net m4 $first_leg
                ::corewire::emit $net m5c $via_a
                ::corewire::emit $net m5 $trunk
                ::corewire::emit $net m5c $via_q
                ::corewire::emit $net m4 $last_leg
                puts "  $net: crossed on Metal5 at x=$col"
                set connected 1
                break
            }
        }

        if {!$connected} {
            error "No local Metal4 or Metal5 path for $net. No layout was painted."
        }
        lappend landing_labels [list $net $ax $ay]
        puts "  Planned $net"
        flush stdout
    }
}

set labels {
    foreach landing $landing_labels {
        lassign $landing net x y
        box $x $y $x $y
        label $net m4
    }
}

set code [string replace $code $first [expr {$last-1}] "$routes\n        "]
set code [string map [list \
    core_a0_pilot core_inputs8_pilot \
    $old_label $labels \
] $code]
eval $code
