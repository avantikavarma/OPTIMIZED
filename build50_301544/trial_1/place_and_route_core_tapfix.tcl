# Run inside Magic116: source place_and_route_core_tapfix.tcl
# Inputs: core.mag, its child .mag files, and core_route_endpoints.tsv.
# Optional: set CORE_CLOCK_PINS {driver_input_label driver_output_label}
#           before sourcing if core.mag contains u_clkdrv.
# Output: core_routed_tapfix.mag. M4 local escapes, M5 columns, M6 buses.
namespace eval corewire {
    variable dir [file dirname [file normalize [info script]]]
    variable shapes {}
    variable fixed [dict create]
    variable planned [dict create]
    variable instances [dict create]
    variable endpoints [dict create]
    variable top 0
    variable fine 0
    variable fixed_vias {}
    variable metal1_contacts {}
    variable new_vias {}
    variable fixed_index [dict create]
    variable planned_index [dict create]

    proc lines {file} {
        set f [open $file r]
        try {return [split [read $f] \n]} finally {close $f}
    }
    proc layers {name} {
        if {[regexp {^(?:metal|m)([1-6])$} $name -> n]} {return [list $n]}
        if {[regexp {^m([2-6])(?:contact|c)$} $name -> n]} {
            return [list [expr {$n-1}] $n]
        }
        if {[regexp {^m([1-5])([2-6])([3-6])?(?:contact|c)$} $name -> a b c]} {
            return [split "$a$b$c" {}]
        }
        if {$name in {pc polycontact ndc ndcontact pdc pdcontact psc psubstratepcontact nsc nsubstratencontact}} {
            return {1}
        }
        if {[regexp {^(?:p|nd|pd)m12(?:contact|c)$} $name]} {return {1 2}}
        return {}
    }
    proc read_layout {file dx dy parent} {
        variable fixed
        variable fixed_vias
        variable metal1_contacts
        variable instances
        variable top
        set layer {}
        set pending {}
        foreach row [lines $file] {
            if {[regexp {^<<\s*(\S+)\s*>>} $row -> layer_name]} {
                set layer $layer_name
            } elseif {[regexp {^use\s+(\S+)\s+(\S+)} $row -> child id]} {
                if {!$parent} {error "Nested child in $file; flatten its copy before routing."}
                set pending [list $child $id]
            } elseif {$pending ne {} && [regexp {^transform\s+1\s+0\s+(-?\d+)\s+0\s+1\s+(-?\d+)\s*$} $row -> tx ty]} {
                lassign $pending child id
                dict set instances $id [list $child $tx $ty]
                read_layout [file join [file dirname $file] ${child}.mag] $tx $ty 0
                set pending {}
            } elseif {$pending ne {} && [string match {transform *} $row]} {
                error "Unsupported cell transform for $pending."
            } elseif {[regexp {^\s*rect\s+(-?\d+)\s+(-?\d+)\s+(-?\d+)\s+(-?\d+)} $row -> x1 y1 x2 y2]} {
                set r [list [expr {$x1+$dx}] [expr {$y1+$dy}] [expr {$x2+$dx}] [expr {$y2+$dy}]]
                set top [expr {max($top,$y2+$dy)}]
                set metals [layers $layer]
                foreach m $metals {dict lappend fixed $m $r}
                if {[llength $metals] > 1} {lappend fixed_vias [list $metals $r]}
                if {$layer in {
                    pc polycontact ndc ndcontact pdc pdcontact
                    psc psubstratepcontact nsc nsubstratencontact
                }} {
                    lappend metal1_contacts $r
                }
            }
        }
        if {$pending ne {}} {error "Incomplete transform for $pending."}
    }
    proc near {a b gap} {
        lassign $a ax ay bx by
        lassign $b cx cy dx dy
        expr {$ax < $dx+$gap && $bx > $cx-$gap &&
              $ay < $dy+$gap && $by > $cy-$gap}
    }
    proc touches {a b} {
        lassign $a ax ay bx by
        lassign $b cx cy dx dy
        expr {min($bx,$dx)>=max($ax,$cx) && min($by,$dy)>=max($ay,$cy) &&
              (min($bx,$dx)>max($ax,$cx) || min($by,$dy)>max($ay,$cy))}
    }
    proc pad {x y w} {
        set a [expr {$w/2}]
        list [expr {$x-$a}] [expr {$y-$a}] [expr {$x-$a+$w}] [expr {$y-$a+$w}]
    }
    proc lead {x y xx yy width} {
        set h [expr {$width/2}]
        list [expr {min($x,$xx)-$h}] [expr {min($y,$yy)-$h}]              [expr {max($x,$xx)-$h+$width}] [expr {max($y,$yy)-$h+$width}]
    }
    proc owns {m pin} {
        variable fixed
        if {![dict exists $fixed $m]} {return {}}
        set owned [dict create]
        set queue [list $pin]
        for {set i 0} {$i < [llength $queue]} {incr i} {
            set seed [lindex $queue $i]
            foreach r [indexed fixed_index $m $seed 1] {
                if {![dict exists $owned $r] &&
                    ([touches $seed $r] || ($i == 0 && [near $seed $r 1]))} {
                    dict set owned $r 1
                    lappend queue $r
                }
            }
        }
        return $owned
    }
    proc index_add {var metal rect entry} {
        variable $var
        upvar 0 [namespace current]::$var index
        lassign $rect left bottom right top
        for {set x [expr {$left/64}]} {$x <= $right/64} {incr x} {
            dict lappend index "$metal,$x" $entry
        }
    }
    proc indexed {var metal rect gap} {
        upvar 0 [namespace current]::$var index
        lassign $rect left bottom right top
        set result {}
        for {set x [expr {($left-$gap)/64}]} {$x <= ($right+$gap)/64} {incr x} {
            set key "$metal,$x"
            if {[dict exists $index $key]} {
                lappend result {*}[dict get $index $key]
            }
        }
        return $result
    }
    proc free {m r net {owned {}}} {
        variable fixed
        variable planned
        # Extra clearance on upper layers. Magic DRC remains authoritative.
        set gap [expr {$m >= 4 ? 8 : 4}]
        if {[dict exists $fixed $m]} {
            foreach old [indexed fixed_index $m $r $gap] {
                if {![dict exists $owned $old] && [near $r $old $gap]} {return 0}
            }
        }
        if {[dict exists $planned $m]} {
            foreach entry [indexed planned_index $m $r $gap] {
                lassign $entry other old
                if {$other ne $net && [near $r $old $gap]} {return 0}
            }
        }
        return 1
    }
    proc via_free {name r} {
        variable fixed_vias
        variable new_vias
        variable metal1_contacts
        if {$name eq "m2c"} {
            # A power label can be on a tap. Run Metal 1 to a clear
            # landing instead of painting an M2 via over the contact.
            foreach contact $metal1_contacts {
                if {[near $r $contact 2]} {return 0}
            }
        }
        set metals [layers $name]
        foreach entry [concat $fixed_vias $new_vias] {
            lassign $entry other old
            if {![near $r $old 4]} {continue}
            foreach m $metals {
                if {$m in $other} {return 0}
            }
        }
        return 1
    }

    proc emit {net name r} {
        variable shapes
        variable planned
        variable new_vias
        lappend shapes [list $name $r]
        if {[llength [layers $name]] > 1} {
            lappend new_vias [list [layers $name] $r]
        }
        foreach m [layers $name] {
            dict lappend planned $m [list $net $r]
            index_add planned_index $m $r [list $net $r]
        }
    }
    proc offsets {pitch limit} {
        set out {0}
        for {set d $pitch} {$d <= $limit} {incr d $pitch} {
            lappend out $d [expr {-$d}]
        }
        return $out
    }
    proc escape {net point bus_y} {
        lassign $point id layer x1 y1 x2 y2
        set ms [layers $layer]
        if {$ms eq {}} {error "Unsupported pin layer $layer at $id."}
        set base [lindex $ms end]
        if {$base ni {1 2}} {error "Expected a Metal 1 or 2 pin at $id."}
        set x [expr {($x1+$x2)/2}]
        set y [expr {($y1+$y2)/2}]
        set owned [owns $base [list $x1 $y1 $x2 $y2]]
        if {[dict size $owned] == 0} {error "Pin $id does not touch its stated metal."}
        set wide [expr {$net in {Vdd Gnd clk buffered_clk} ? 12 : 8}]
        variable fine
        set step [expr {$fine ? 1 : 3}]
        set stem_y [offsets $step [expr {$fine ? 94 : 54}]]
        if {$layer eq "metal2" && [string match {u_*/*} $id]} {
            set preferred [expr {-18*((($x+5)/10)%3)}]
            set stem_y [linsert [lsearch -all -inline -not -exact $stem_y $preferred] 0 $preferred]
        }
        set stem_x [offsets $step [expr {$fine ? 48 : 36}]]
        foreach dy $stem_y {
            set ey [expr {$y+$dy}]
            foreach dx $stem_x {
                set ex [expr {$x+$dx}]
                set access [pad $ex $ey 6]
                set ok 0
                foreach corner [list [list $x $ey] [list $ex $y]] {
                    lassign $corner jx jy
                    set lower [list [lead $x $y $jx $jy 4] \
                        [lead $jx $jy $ex $ey 4] $access]
                    set ok 1
                    foreach r $lower {
                        if {![free $base $r $net $owned]} {set ok 0; break}
                    }
                    if {$ok} {break}
                }
                if {!$ok} {continue}
                if {$base == 1 && (![free 2 $access $net] ||
                    ![via_free m2c $access])} {continue}

                # Stagger consecutive contacts and use a metal landing
                # on the shared layer to connect them.
                set directions {{0 12} {0 -12} {12 0} {-12 0}}
                set m2_steps [expr {$base == 1 ? $directions : {{0 0}}}]
                foreach delta $m2_steps {
                    lassign $delta sx sy
                    set vx [expr {$ex+$sx}]
                    set vy [expr {$ey+$sy}]
                    set via3 [pad $vx $vy 6]
                    set m2_link [lead $ex $ey $vx $vy 6]
                    if {($base == 1 && ![free 2 $m2_link $net]) ||
                        ![via_free m3c $via3]} {continue}

                    foreach delta3 $directions {
                        lassign $delta3 sx3 sy3
                        set ux [expr {$vx+$sx3}]
                        set uy [expr {$vy+$sy3}]
                        set via4 [pad $ux $uy 8]
                        set m3_link [lead $vx $vy $ux $uy 8]

                        if {![free 3 $m3_link $net] ||
                            ![free 4 $via4 $net] ||
                            ![via_free m4c $via4] ||
                            ($base == 1 && [near $via4 $access 4])} {continue}

                        foreach rise [offsets 12 [expr {$fine ? 72 : 36}]] {
                            set jy [expr {$uy+$rise}]
                            set jog [lead $ux $uy $ux $jy $wide]
                            if {![free 4 $jog $net]} {continue}

                            foreach shift [offsets 12 252] {
                                set col [expr {$ux+$shift}]
                                set bridge [lead $ux $jy $col $jy $wide]
                                set foot [pad $col $jy 8]
                                set crown [pad $col $bus_y 8]
                                set trunk [lead $col $jy $col $bus_y $wide]

                                if {[near $via4 $foot 4] || [near $foot $crown 4] ||
                                    ![via_free m5c $foot] ||
                                    ![free 4 $bridge $net] || ![free 4 $foot $net] ||
                                    ![free 5 $foot $net] || ![free 5 $trunk $net] ||
                                    ![via_free m6c $crown] ||
                                    ![free 5 $crown $net] || ![free 6 $crown $net]} {continue}

                                foreach r $lower {emit $net m$base $r}
                                if {$base == 1} {
                                    emit $net m2c $access
                                    emit $net m2 $m2_link
                                }
                                emit $net m3c $via3
                                emit $net m3 $m3_link
                                emit $net m4c $via4
                                emit $net m4 $jog
                                emit $net m4 $bridge
                                emit $net m5c $foot
                                emit $net m5 $trunk
                                emit $net m6c $crown
                                return $col
                            }
                        }
                    }
                }
            }
        }
        return -code error -errorcode [list COREWIRE ESCAPE $net] "No checked escape for $net at $id ($layer, $x,$y). Nothing has been painted."
    }
    proc driver_pin {pin} {
        variable instances
        variable dir
        lassign [dict get $instances u_clkdrv] child dx dy
        set found {}
        foreach row [lines [file join $dir ${child}.mag]] {
            if {[regexp {^rlabel\s+(\S+)\s+(-?\d+)\s+(-?\d+)\s+(-?\d+)\s+(-?\d+)\s+-?\d+\s+(\S+)\s*$}                     $row -> layer x1 y1 x2 y2 label] && $label eq $pin} {
                lappend found [list u_clkdrv/$pin $layer [expr {$x1+$dx}] [expr {$y1+$dy}]                     [expr {$x2+$dx}] [expr {$y2+$dy}]]
            }
        }
        if {[llength $found] != 1} {error "Expected one clock-driver label named $pin."}
        return [lindex $found 0]
    }
    proc plan {order} {
        variable top
        variable endpoints
        set bus_y [expr {$top+48}]
        set ports {}
        foreach net $order {
            set points [dict get $endpoints $net]
            set cols {}
            foreach point $points {lappend cols [escape $net $point $bus_y]}
            set cols [lsort -integer $cols]
            set width [expr {$net in {Vdd Gnd clk buffered_clk} ? 12 : 8}]
            set left [lindex $cols 0]
            set right [lindex $cols end]
            if {[regexp {^(in[0-7]|acc[0-7]|max[0-7]|clear|clk|zero|Vdd|Gnd)$} $net]} {
                set left [expr {$left-24}]
                lappend ports [list $net $left $bus_y]
            }
            set bus [lead $left $bus_y $right $bus_y $width]
            if {![free 6 $bus $net]} {error "Metal 6 collision on $net; nothing has been painted."}
            emit $net m6 $bus
            incr bus_y 30
        }

        return $ports
    }

    proc place_candidate {source attempt} {
        variable dir
        variable moves
        set moves [dict create]
        set entries [dict create]
        set id {}
        foreach row [lines $source] {
            if {[regexp {^use\s+(\S+)\s+(\S+)\s*$} $row -> child id]} {
                set entry [list $child]
            } elseif {$id ne {} && [regexp {^timestamp\s+(\d+)} $row -> stamp]} {
                lappend entry $stamp
            } elseif {$id ne {} && [regexp {^transform\s+1\s+0\s+(-?\d+)\s+0\s+1\s+(-?\d+)} $row -> tx ty]} {
                lappend entry $tx $ty
            } elseif {$id ne {} && [regexp {^box\s+(-?\d+)\s+(-?\d+)\s+(-?\d+)\s+(-?\d+)} $row -> x1 y1 x2 y2]} {
                if {[llength $entry] != 4} {error "Incomplete placement for $id."}
                dict set entries $id [concat $entry [list $x1 $y1 $x2 $y2]]
                set id {}
            }
        }
        set ordered {}
        foreach pattern {u_add u_acc_clear u_acc_ff* u_sub u_max_next u_max_ff* u_zero *} {
            foreach id [lsort -dictionary [dict keys $entries $pattern]] {
                if {$id ni $ordered} {lappend ordered $id}
            }
        }
        set gap [expr {180+120*$attempt}]
        set cursor 0
        set row_count 0
        set out "magic\ntech scmos\ntimestamp 0\n"
        foreach id $ordered {
            lassign [dict get $entries $id] child stamp ox oy x1 y1 x2 y2
            # Dedicated x windows keep vertical Metal 5 columns of
            # neighboring cells from competing across stacked rows.
            set x [expr {$cursor-$x1}]
            set tier [expr {($row_count+$attempt)%3}]
            set y [expr {$tier*(280+40*$attempt)-$y1}]
            dict set moves $id [list [expr {$x-$ox}] [expr {$y-$oy}]]
            append out "use $child $id\ntimestamp $stamp\n"
            append out "transform 1 0 $x 0 1 $y\nbox $x1 $y1 $x2 $y2\n"
            set cursor [expr {$cursor+$x2-$x1+$gap}]
            incr row_count
        }
        append out "<< end >>\n"
        return $out
    }

    proc translate_pin {fields} {
        variable moves
        lassign $fields id layer x1 y1 x2 y2
        set instance [lindex [split $id /] 0]
        lassign [dict get $moves $instance] dx dy
        return [list $id $layer [expr {$x1+$dx}] [expr {$y1+$dy}] \
            [expr {$x2+$dx}] [expr {$y2+$dy}]]
    }

    proc run {placement} {
        variable fixed_vias
        variable new_vias
        variable metal1_contacts
        set metal1_contacts {}
        set fixed_vias {}
        variable fixed
        variable planned
        variable dir
        variable top
        variable endpoints
        variable instances
        variable shapes
        set fixed [dict create]
        set planned [dict create]
        set instances [dict create]
        set endpoints [dict create]
        set shapes {}
        set top 0
        cd $dir
        if {[file exists core_routed_tapfix.mag]} {error "Rename core_routed_tapfix.mag before rerunning."}
        read_layout $placement 0 0 1
        variable fixed_index
        variable planned_index
        set fixed_index [dict create]
        dict for {metal rects} $fixed {
            foreach r $rects {index_add fixed_index $metal $r $r}
        }

        set tsv [lines [file join $dir core_route_endpoints.tsv]]
        foreach row [lrange $tsv 1 end] {
            if {[string trim $row] eq {}} {continue}
            set fields [split $row \t]
            if {[llength $fields] != 7} {error "Bad TSV row: $row"}
            dict lappend endpoints [lindex $fields 0] [translate_pin [lrange $fields 1 end]]
        }
        foreach required {Vdd Gnd clear zero compare_sign buffered_clk} {
            if {![dict exists $endpoints $required]} {error "Missing TSV net $required."}
        }
        if {[dict exists $instances u_clkdrv]} {
            if {![info exists ::CORE_CLOCK_PINS] || [llength $::CORE_CLOCK_PINS] != 2} {
                error "Set CORE_CLOCK_PINS to the driver input and output label names before sourcing."
            }
            lassign $::CORE_CLOCK_PINS din dout
            dict lappend endpoints clk [driver_pin $din]
            dict lappend endpoints buffered_clk [driver_pin $dout]
            dict lappend endpoints Vdd [driver_pin Vdd]
            dict lappend endpoints Gnd [driver_pin Gnd]
        } else {
            dict set endpoints clk [dict get $endpoints buffered_clk]
            dict unset endpoints buffered_clk
            puts "No u_clkdrv instance: clk is a direct test input for the 16 CLK pins."
        }

        # Reserve the densely spaced next-value pin exits before bus fanout.
        set order {}
        foreach pattern {acc_next* max_next* *} {
            foreach net [dict keys $endpoints $pattern] {
                if {$net ni $order} {lappend order $net}
            }
        }
        variable fine
        set completed 0
        for {set attempt 0} {$attempt < 3} {incr attempt} {
            set shapes {}
            set new_vias {}
            set planned [dict create]
            set planned_index [dict create]
            set fine [expr {$attempt > 0}]
            puts "Planning routes: attempt [expr {$attempt+1}] of 3."
            if {![catch {plan $order} result options]} {
                set ports $result
                set completed 1
                break
            }
            set code [dict get $options -errorcode]
            if {[lrange $code 0 1] ne {COREWIRE ESCAPE}} {
                return -options $options $result
            }
            puts $result
            set blocked [lindex $code 2]
            if {[lindex $order 0] eq $blocked && $fine} {
                return -options $options $result
            }
            set order [linsert [lsearch -all -inline -not -exact $order $blocked] 0 $blocked]
        }
        if {!$completed} {return -options $options $result}

        # Copy parent hierarchy first. All route planning completed above.
        # The original core.mag and child cells are never written.
        # Paint a staging cell. Only publish the routed filename after save.
        set staging core_route_staging_[pid]
        file copy $placement ${staging}.mag
        load $staging
        snap internal
        foreach shape $shapes {
            lassign $shape layer r
            box {*}$r
            paint $layer
        }
        foreach port $ports {
            lassign $port name x y
            box $x $y $x $y
            label $name c m6
        }
        save core_routed_tapfix
        file delete -- ${staging}.mag
        drc check
        drc catchup
        drc count
        puts "Saved core_routed_tapfix.mag with [dict size $endpoints] routed nets. Check DRC and extraction before use."
    }
}
proc corewire::build {} {
    variable dir
    set temporary [file join $dir core_candidate_[pid].mag]
    try {
        for {set n 0} {$n < 3} {incr n} {
            puts "Trying floorplan [expr {$n+1}] of 3."
            set parent [place_candidate [file join $dir core.mag] $n]
            set f [open $temporary w]
            try {puts -nonewline $f $parent} finally {close $f}
            if {![catch {run $temporary} message options]} {return}
            set code [dict get $options -errorcode]
            if {[lrange $code 0 1] ne {COREWIRE ESCAPE}} {
                return -options $options $message
            }
            puts "Floorplan rejected: $message"
        }
        return -options $options $message
    } finally {
        file delete -- $temporary
    }
}
corewire::build

