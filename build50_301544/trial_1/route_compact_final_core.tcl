# Run inside Magic116: source route_compact_final_core.tcl
# Input:  core_50k_placement_t1.mag and its child cells
# Output: core_50k_routed.mag

namespace eval compact50 {
    variable pin_cache {}
    variable rows {}

    proc read_text {path} {
        set f [open $path r]
        try {
            return [read $f]
        } finally {
            close $f
        }
    }

    proc replace_required {code old new} {
        if {[string first $old $code] < 0} {
            error "Unexpected router version. Missing: $old"
        }
        return [string map [list $old $new] $code]
    }

    proc instance_map {placement} {
        set result {}
        set pending {}
        foreach line [split [read_text $placement] "\n"] {
            if {[regexp {^use\s+(\S+)\s+(\S+)\s*$} $line -> child id]} {
                set pending [list $id $child]
            } elseif {$pending ne {} &&
                      [regexp {^transform\s+1\s+0\s+(-?\d+)\s+0\s+1\s+(-?\d+)\s*$} \
                          $line -> dx dy]} {
                lassign $pending id child
                dict set result $id [list $child $dx $dy]
                set pending {}
            } elseif {$pending ne {} && [string match {transform *} $line]} {
                error "Unsupported transform for $pending"
            }
        }
        if {$pending ne {} || [dict size $result] != 32} {
            error "Expected a complete placement with 32 instances."
        }
        return $result
    }

    proc pin {instances endpoint} {
        variable pin_cache
        lassign [split $endpoint /] id name
        lassign [dict get $instances $id] child dx dy

        if {![dict exists $pin_cache $child]} {
            set labels {}
            foreach line [split [read_text "${child}.mag"] "\n"] {
                if {[regexp {^rlabel\s+(\S+)\s+(-?\d+)\s+(-?\d+)\s+(-?\d+)\s+(-?\d+)\s+-?\d+\s+(\S+)\s*$} \
                        $line -> layer x1 y1 x2 y2 text]} {
                    dict lappend labels $text [list $layer $x1 $y1 $x2 $y2]
                }
            }
            dict set pin_cache $child $labels
        }

        if {![dict exists $pin_cache $child $name]} {
            error "Missing pin $endpoint in ${child}.mag"
        }
        set matches [dict get $pin_cache $child $name]
        if {[llength $matches] != 1} {
            error "Expected one label for $endpoint in ${child}.mag"
        }
        lassign [lindex $matches 0] layer x1 y1 x2 y2
        return [list $endpoint $layer \
            [expr {$x1+$dx}] [expr {$y1+$dy}] \
            [expr {$x2+$dx}] [expr {$y2+$dy}]]
    }

    proc add {instances net endpoint} {
        variable rows
        lappend rows [join [linsert [pin $instances $endpoint] 0 $net] "\t"]
    }

    proc make_rows {instances table} {
        variable rows
        variable pin_cache
        set pin_cache {}
        set rows [list "net\tpin\tlayer\tx1\ty1\tx2\ty2"]

        # Reuse the original table for logical net names only.
        foreach line [lrange [split [read_text $table] "\n"] 1 end] {
            if {[string trim $line] eq ""} {continue}
            lassign [split [string trimright $line "\r"] "\t"] net endpoint
            if {[regexp {^in[0-7]$} $net] || $net eq "clear"} {
                set net "${net}_r"
            } elseif {$net eq "zero"} {
                set net zero_comb
            }
            add $instances $net $endpoint
        }

        foreach signal {in0 in1 in2 in3 in4 in5 in6 in7 clear zero} {
            set id u_reg_$signal
            if {$signal eq "zero"} {
                add $instances zero_comb $id/D
                add $instances zero $id/Q
            } else {
                add $instances $signal $id/D
                add $instances "${signal}_r" $id/Q
            }
            add $instances buffered_clk $id/CLK
            add $instances Vdd $id/Vdd
            add $instances Gnd $id/Gnd
        }
    }

    proc inside {rect} {
        lassign $rect l b r t
        return [expr {$l >= -12 && $b >= -8 && $r <= 2692 && $t <= 2272}]
    }

    proc run {dir} {
        cd $dir
        set placement core_50k_placement_t1.mag

        foreach file {
            core_50k_placement_t1.mag
            core_route_endpoints.tsv
            place_and_route_core_tapfix.tcl
        } {
            if {![file isfile $file]} {error "Missing $file in $dir"}
        }
        if {[file exists core_50k_routed.mag]} {
            error "core_50k_routed.mag already exists. Move it aside before rerouting."
        }

        make_rows [instance_map $placement] core_route_endpoints.tsv
        set code [read_text place_and_route_core_tapfix.tcl]
        if {[regsub -line {^corewire::build[ \t]*$} $code {} code] != 1} {
            error "Could not find the router's final build command."
        }

        set code [replace_required $code \
            {set tsv [lines [file join $dir core_route_endpoints.tsv]]} \
            {set tsv $::compact50::rows}]

        # Endpoints are already in coordinates of the fixed placement.
        set code [replace_required $code \
            {[translate_pin [lrange $fields 1 end]]} \
            {[lrange $fields 1 end]}]

        # Spread the 65 Metal6 tracks across the placed cells.
        set code [replace_required $code \
            {set bus_y [expr {$top+48}]} {set bus_y 100}]
        set code [replace_required $code \
            {incr bus_y 30} {incr bus_y 28}]
        set code [replace_required $code \
            {set left [expr {$left-24}]} {set left [expr {max(-6,$left-24)}]}]

        # Reject an out-of-bounds route while searching for escapes.
        set code [replace_required $code \
            {proc free {m r net {owned {}}} } \
            {proc free {m r net {owned {}}} }]
        set code [replace_required $code \
            {set gap [expr {$m >= 4 ? 8 : 4}]} \
            {if {![::compact50::inside $r]} {return 0}
             set gap [expr {$m >= 4 ? 8 : 4}]}]

        # Require every final shape to fit before any painting.
        set code [replace_required $code \
            {set staging core_route_staging_[pid]} {
                foreach shape $shapes {
                    lassign $shape layer rect
                    if {![::compact50::inside $rect]} {
                        error "Route outside area limit: $layer $rect"
                    }
                }
                set staging core_50k_route_staging_t1_[pid]
            }]

        set code [string map {core_routed_tapfix core_50k_routed} $code]
        uplevel #0 $code
        set ::corewire::dir $dir
        set ::CORE_CLOCK_PINS {clk_in clk_out}
        corewire::run $placement
    }
}

compact50::run [file dirname [file normalize [info script]]]
