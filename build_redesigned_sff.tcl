# Run in Magic116: source build_redesigned_sff.tcl
namespace eval redesigned_sff {
    variable pin_locations {}
    variable tracks {}

    proc rect {layer x1 y1 x2 y2} {
        box $x1 $y1 $x2 $y2
        paint $layer
    }

    proc square {layer x y width} {
        set h [expr {$width / 2}]
        rect $layer [expr {$x-$h}] [expr {$y-$h}] \
            [expr {$x-$h+$width}] [expr {$y-$h+$width}]
    }

    proc wire {layer x y xx yy width} {
        if {$x != $xx && $y != $yy} {error "Expected a Manhattan wire."}
        set h [expr {$width / 2}]
        rect $layer [expr {min($x,$xx)-$h}] [expr {min($y,$yy)-$h}] \
            [expr {max($x,$xx)-$h+$width}] [expr {max($y,$yy)-$h+$width}]
    }

    proc note_pin {net layer x y} {
        box $x $y $x $y
        label $net c $layer
    }

    proc drop {net x low high} {
        variable tracks
        variable pin_locations
        set y [dict get $tracks $net]
        wire m2 $x $low $x [expr {max($high,$y)}] 6
        square m3c $x $y 6
        dict lappend pin_locations $net $x
    }

    proc pair {x pgate ngate psource nsource drain} {
        set gx [expr {$x+20}]
        set sx [expr {$x+10}]
        set dx [expr {$x+30}]
        set nx [expr {$x+4}]

        # Two isolated devices. The gate strips align in x.
        rect ndiffusion [expr {$x+6}] 20 [expr {$x+34}] 24
        rect pdiffusion [expr {$x+6}] 82 [expr {$x+34}] 88
        square ndc $sx 22 4
        square ndc $dx 22 4
        square pdc $sx 85 4
        square pdc $dx 85 4

        # Each pair has a common drain. Stitch through Metal2.
        wire m1 $dx 22 $dx 32 5
        wire m1 $dx 85 $dx 73 5
        square m2c $dx 32 5
        square m2c $dx 73 5
        drop $drain $dx 32 73

        if {$psource eq "Vdd" && $nsource eq "Gnd"} {
            wire m1 $sx 22 $sx 4 4
            wire m1 $sx 85 $sx 102 4
        } elseif {$psource eq $nsource} {
            # The transmission-gate devices share both source and drain.
            wire m1 $sx 22 $sx 32 5
            wire m1 $sx 85 $sx 73 5
            square m2c $sx 32 5
            square m2c $sx 73 5
            drop $psource $sx 32 73
        } else {
            error "Unexpected source pairing at x=$x."
        }

        if {$pgate eq $ngate} {
            rect poly [expr {$gx-1}] 17 [expr {$gx+1}] 91
            square pc $gx 62 4
            square m2c $gx 62 5
            drop $pgate $gx 62 62
        } else {
            # Separate PMOS and NMOS gate strips for complementary controls.
            rect poly [expr {$gx-1}] 17 [expr {$gx+1}] 45
            rect poly [expr {$gx-1}] 59 [expr {$gx+1}] 91
            square pc $gx 42 4
            square pc $gx 62 4
            wire m1 $nx 42 $gx 42 5
            square m2c $nx 42 5
            square m2c $gx 62 5
            drop $ngate $nx 42 42
            drop $pgate $gx 62 62
        }

        # Well and substrate taps on the supply rails.
        square psc [expr {$x+35}] 4 4
        square nsc [expr {$x+35}] 102 4
    }

    proc run {} {
        variable pin_locations
        variable tracks
        set cell sff_redesigned
        if {[file exists "$cell.mag"]} {
            error "$cell.mag already exists. Move it aside before rebuilding."
        }

        set pin_locations {}
        set tracks {}
        set y 121
        foreach net {CLK CB C D DB X M MB SB Y Q QB Q_bar} {
            dict set tracks $net $y
            incr y 10
        }

        load $cell
        snap internal
        tech unlock *
        rect pwell 0 -6 520 53
        rect nwell 0 53 520 112
        rect m1 0 0 520 8
        rect m1 0 98 520 106

        # PMOS gate, NMOS gate, PMOS source, NMOS source, common drain.
        set x 0
        foreach {pg ng ps ns d} {
            CLK CLK Vdd Gnd CB
            CB  CB  Vdd Gnd C
            D   D   Vdd Gnd DB
            C   CB  DB  DB  X
            X   X   Vdd Gnd M
            M   M   Vdd Gnd MB
            CB  C   MB  MB  X
            M   M   Vdd Gnd SB
            CB  C   SB  SB  Y
            Y   Y   Vdd Gnd Q
            Q   Q   Vdd Gnd QB
            C   CB  QB  QB  Y
            Q   Q   Vdd Gnd Q_bar
        } {
            pair $x $pg $ng $ps $ns $d
            incr x 40
        }

        dict for {net xs} $pin_locations {
            set xs [lsort -integer $xs]
            set y [dict get $tracks $net]
            wire m3 [lindex $xs 0] $y [lindex $xs end] $y 6
        }

        foreach net {D CLK Q Q_bar} {
            set x [lindex [dict get $pin_locations $net] 0]
            set y [dict get $tracks $net]
            note_pin $net m2 $x [expr {$y-5}]
        }
        note_pin Gnd m1 4 4
        note_pin Vdd m1 4 102

        save $cell
        drc check
        drc catchup
        drc count
        puts "Saved $cell.mag. Verify DRC and extraction before using it."
    }
}

redesigned_sff::run
