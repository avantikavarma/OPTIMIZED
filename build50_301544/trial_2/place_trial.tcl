# Linux terminal: tclsh place_compact_final_core.tcl
# Output: core_50k_placement_t2.mag

proc cell_info {name} {
    set path "${name}.mag"
    if {![file isfile $path]} {error "Missing $path"}
    set f [open $path r]
    try {
        set data [read $f]
    } finally {
        close $f
    }

    if {![regexp -line {^timestamp\s+([0-9]+)} $data -> stamp]} {
        error "Missing timestamp in $path"
    }

    set layer ""
    set bounds {}
    foreach line [split $data "\n"] {
        if {[regexp {^<<\s*(\S+)\s*>>} $line -> section]} {
            set layer $section
            continue
        }
        if {[string match {*paint} $layer] ||
            [string match {error*} $layer]} {
            continue
        }
        if {![regexp {^rect\s+(-?\d+)\s+(-?\d+)\s+(-?\d+)\s+(-?\d+)\s*$} \
                $line -> l b r t]} {
            continue
        }

        if {$bounds eq {}} {
            set bounds [list $l $b $r $t]
        } else {
            lassign $bounds x1 y1 x2 y2
            set bounds [list \
                [expr {min($l,$x1)}] [expr {min($b,$y1)}] \
                [expr {max($r,$x2)}] [expr {max($t,$y2)}]]
        }
    }

    if {$bounds eq {}} {error "No layout geometry in $path"}
    return [list $stamp $bounds]
}

cd [file dirname [file normalize [info script]]]

set cells [dict create \
    u_add       add8_area_reduced \
    u_sub       subtract9_area_reduced \
    u_acc_clear core_acc_clear8 \
    u_max_next  core_max_next8 \
    u_zero      core_zero8 \
    u_clkdrv    clkdrv_core]

for {set bit 0} {$bit < 8} {incr bit} {
    foreach instance [list u_reg_in$bit u_acc_ff$bit u_max_ff$bit] {
        dict set cells $instance sff_redesigned_v2
    }
}
dict set cells u_reg_clear sff_redesigned_v2
dict set cells u_reg_zero sff_redesigned_v2

# Rows are ordered bottom to top.
set rows {
    {u_acc_ff0 u_acc_ff1 u_acc_ff2 u_acc_ff3 u_acc_ff4}
    {u_acc_ff5 u_acc_ff6 u_acc_ff7 u_reg_clear u_reg_zero}
    {u_add u_acc_clear}
    {u_reg_in0 u_reg_in1 u_reg_in2 u_reg_in3 u_reg_in4}
    {u_reg_in5 u_reg_in6 u_reg_in7 u_max_ff0 u_max_ff1}
    {u_sub u_zero}
    {u_max_ff2 u_max_ff3 u_max_ff4 u_max_ff5 u_max_ff6}
    {u_max_ff7 u_max_next u_clkdrv}
}


                    set original_rows $rows
                    set rows {}
                    foreach row_index {0 1 3 2 4 5 6 7} {
                        lappend rows [lindex $original_rows $row_index]
                    }
                    set geometry {}
                
foreach name [lsort -unique [dict values $cells]] {
    dict set geometry $name [cell_info $name]
}

set gap 20
set y 0
set width 0
set height 0
set placed {}
set layout "magic\ntech scmos\ntimestamp 0\n"

foreach row $rows {
    set x 0
    set row_height 0
    foreach instance $row {
        if {$instance in $placed} {error "Duplicate instance $instance"}
        lappend placed $instance

        set name [dict get $cells $instance]
        lassign [dict get $geometry $name] stamp bounds
        lassign $bounds l b r t
        set dx [expr {$x-$l}]
        set dy [expr {$y-$b}]
        append layout "use $name $instance\ntimestamp $stamp\n"
        append layout "transform 1 0 $dx 0 1 $dy\n"
        append layout "box [join $bounds { }]\n"

        set right [expr {$x+$r-$l}]
        set row_height [expr {max($row_height,$t-$b)}]
        set width [expr {max($width,$right)}]
        set x [expr {$right+$gap}]
    }
    set height [expr {$y+$row_height}]
    set y [expr {$height+$gap}]
}

if {[lsort $placed] ne [lsort [dict keys $cells]]} {
    error "The floorplan does not contain the complete instance list."
}
append layout "<< end >>\n"

set output core_50k_placement_t2.mag
set f [open $output {WRONLY CREAT EXCL}]
try {
    puts -nonewline $f $layout
} finally {
    close $f
}
set area [expr {$width*$height*0.0081}]
puts [format "%s: %d instances, %d x %d lambda, %.2f um^2" \
    $output [llength $placed] $width $height $area]
