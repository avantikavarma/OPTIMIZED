# In Magic116: source subtract9_reference_compact.tcl
# Inputs: A0..A7, B0..B7
# Outputs: D0..D8. D8 is the sign of A - B.
# The ninth input bits are zero-extended internally.

snap internal
tech unlock *

proc rect {layer x1 y1 x2 y2} {
    box $x1 $y1 $x2 $y2
    paint $layer
}

proc pt_label {text layer x y} {
    box $x $y $x $y
    label $text c $layer
}

proc addpin {net sx ys} {
    lappend ::PINS [list $net $sx $ys]
}

proc tbase {x0} {
    lappend ::power_cells $x0
    rect poly [expr {$x0-1}] 11 [expr {$x0+1}] 85
    set tx [expr {$x0+3}]
    rect psc $tx 2 [expr {$tx+4}] 6
    rect nsc $tx 88 [expr {$tx+4}] 92
}

proc nc {x} {
    rect ndc $x 14 [expr {$x+4}] 18
}

proc pcn {x} {
    rect pdc $x 77 [expr {$x+4}] 81
}

proc nrail {x} {
    nc $x
    rect m1 $x 8 [expr {$x+4}] 18
}

proc prail {x} {
    pcn $x
    rect m1 $x 77 [expr {$x+4}] 86
}

proc bvia {vx vy net} {
    rect m2c $vx $vy [expr {$vx+5}] [expr {$vy+5}]
    if {$net ne ""} {
        addpin $net [expr {$vx+1}] $vy
    }
}

proc gate {xg net} {
    set ya [expr {$::GI % 2 == 0 ? 99 : 108}]
    incr ::GI
    set vx [expr {$xg-7}]

    # One continuous functional poly strip through both diffusion rows.
    rect poly $xg 11 [expr {$xg+2}] [expr {$ya+4}]
    rect poly [expr {$xg-1}] $ya [expr {$xg+3}] [expr {$ya+4}]
    rect pc [expr {$xg-1}] $ya [expr {$xg+3}] [expr {$ya+4}]
    rect m1 $vx $ya [expr {$xg+3}] [expr {$ya+5}]
    rect m2c $vx $ya [expr {$vx+5}] [expr {$ya+5}]

    addpin $net [expr {$vx+1}] $ya
}

proc g_inv {a y} {
    set x0 $::X
    tbase $x0

    rect ndiffusion [expr {$x0+2}] 14 [expr {$x0+18}] 18
    rect pdiffusion [expr {$x0+2}] 76 [expr {$x0+18}] 82

    nrail [expr {$x0+3}]
    prail [expr {$x0+3}]
    nc [expr {$x0+13}]
    pcn [expr {$x0+13}]

    rect m1 [expr {$x0+13}] 14 [expr {$x0+17}] 81
    bvia [expr {$x0+13}] 60 $y
    gate [expr {$x0+9}] $a
    incr ::X 20
}

proc g_nor2 {a b y} {
    set x0 $::X
    tbase $x0

    # Shared diffusion across the two transistor columns.
    rect ndiffusion [expr {$x0+2}] 14 [expr {$x0+28}] 18
    rect pdiffusion [expr {$x0+2}] 76 [expr {$x0+28}] 82

    nrail [expr {$x0+3}]
    nrail [expr {$x0+23}]
    prail [expr {$x0+3}]

    nc [expr {$x0+13}]
    rect m1 [expr {$x0+13}] 14 [expr {$x0+17}] 29
    pcn [expr {$x0+23}]
    rect m1 [expr {$x0+23}] 24 [expr {$x0+27}] 81

    bvia [expr {$x0+13}] 24 {}
    bvia [expr {$x0+23}] 24 $y
    rect m2 [expr {$x0+13}] 25 [expr {$x0+28}] 28

    gate [expr {$x0+9}] $a
    gate [expr {$x0+19}] $b
    incr ::X 30
}

proc xnor_nor {a b out} {
    g_nor2 $a $b ${out}_t
    g_nor2 $a ${out}_t ${out}_u
    g_nor2 $b ${out}_t ${out}_v
    g_nor2 ${out}_u ${out}_v $out
}

proc route_row {ports} {
    foreach pin $::PINS {
        lassign $pin net sx ys
        lappend points($net) [list $sx $ys]
    }

    set nets {}
    foreach net [array names points] {
        set isport [expr {[lsearch -exact $ports $net] >= 0}]
        if {[llength $points($net)] < 2 && !$isport} {
            continue
        }

        set xs {}
        foreach point $points($net) {
            lappend xs [lindex $point 0]
        }
        set xs [lsort -integer $xs]
        lappend nets [list $net [lindex $xs 0] [lindex $xs end] $isport]
    }

    # Nets with separated horizontal spans can reuse a routing lane.
    set nets [lsort -integer -index 1 $nets]
    set ends {}
    foreach entry $nets {
        lassign $entry net xmin xmax isport
        if {[llength $points($net)] < 2} {
            set lane($net) -1
            continue
        }

        set k 0
        foreach end $ends {
            if {$end + 10 < $xmin} {
                break
            }
            incr k
        }

        if {$k == [llength $ends]} {
            lappend ends $xmax
        } else {
            lset ends $k $xmax
        }
        set lane($net) $k
    }

    set ytop [expr {126+12*[llength $ends]}]
    foreach entry $nets {
        lassign $entry net xmin xmax isport
        set k $lane($net)
        set first 1

        foreach point [lsort -integer -index 0 $points($net)] {
            lassign $point sx ys
            if {$k >= 0} {
                set ly [expr {119+12*$k}]
                rect m2c [expr {$sx-1}] $ly \
                    [expr {$sx+4}] [expr {$ly+5}]
                rect m2 [expr {$sx-1}] $ly \
                    [expr {$sx+4}] [expr {$ly+5}]
                set stub_top [expr {$isport && $first ? $ytop : $ly+5}]
            } else {
                set stub_top $ytop
            }

            rect m2 $sx $ys [expr {$sx+3}] $stub_top

            if {$isport && $first} {
                pt_label $net m2 [expr {$sx+1}] [expr {$ytop-2}]
            }
            set first 0
        }

        if {$k >= 0} {
            set ly [expr {119+12*$k}]
            rect m1 [expr {$xmin-2}] [expr {$ly-1}] \
                [expr {$xmax+5}] [expr {$ly+6}]

            if {!$isport} {
                pt_label $net m1 [expr {$xmin+1}] [expr {$ly+2}]
            }
        }
    }

    return $ytop
}

set cell subtract9_reference_compact
if {[file exists ${cell}.mag]} {
    error "${cell}.mag already exists. Rename it before generating again."
}

load $cell
set X 30
set GI 0
set PINS {}
set power_cells {0}
set ports {}

# Ground and VDD inputs for zero extension and the initial carry.
rect m2c 12 1 17 6
addpin Gnd 13 1
rect nsc 3 88 7 92
rect m1 3 86 25 94
rect m2c 20 87 25 92
addpin Vdd 21 87

set carry Vdd
for {set i 0} {$i < 9} {incr i} {
    if {$i < 8} {
        lappend ports A$i B$i D$i
        g_inv B$i nb$i
        set a A$i
        set b nb$i
    } else {
        set a Gnd
        set b Vdd
        lappend ports D8
    }

    xnor_nor $a $b P$i
    xnor_nor P$i $carry D$i

    if {$i < 8} {
        set carry c[expr {$i+1}]
        g_nor2 P${i}_t D${i}_t $carry
    }
}

# Bottom rail, wells, and edge dummies.
set W $X
rect m1 0 0 $W 8
rect pwell -6 0 [expr {$W+6}] 47
rect nwell -6 47 [expr {$W+6}] 96
rect poly -11 11 -9 85
rect poly [expr {$W-1}] 11 [expr {$W+1}] 85
rect poly [expr {$W+9}] 11 [expr {$W+11}] 85
pt_label Gnd m1 4 4

set routing_top [route_row $ports]

# Top VDD rail and individual drops across the signal-routing channel.
set upper [expr {$routing_top+22}]
rect m1 -12 $upper [expr {$W+12}] [expr {$upper+8}]
pt_label Vdd m1 4 [expr {$upper+4}]

foreach x0 $power_cells {
    set j [expr {$x0+3}]
    set jright [expr {$j+5}]

    rect m1 $j 82 $jright 94
    rect m2c $j 82 $jright 87
    rect m2 $j 73 $jright 87
    rect m3c $j 73 $jright 78
    rect m3 $j 73 $jright [expr {$upper-5}]
    rect m3c $j [expr {$upper-10}] $jright [expr {$upper-5}]
    rect m2 $j [expr {$upper-10}] $jright [expr {$upper+6}]
    rect m2c $j [expr {$upper+1}] $jright [expr {$upper+6}]
}

save $cell
puts "Generated $cell: [expr {$W+24}] x [expr {$upper+8}] lambda"
drc check
drc catchup
drc count
