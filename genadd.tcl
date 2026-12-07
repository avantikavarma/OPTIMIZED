# Run inside Magic116: source genadd.tcl
# Keep genadd.tcl and gensub.tcl in the same directory.
# A0..A7 + B0..B7 -> S0..S8. S8 is the final carry-out.

apply {{} {
    set directory [file dirname [file normalize [info script]]]
    set original [file join $directory gensub.tcl]

    if {![file isfile $original]} {
        error "genadd.tcl needs gensub.tcl in the same directory."
    }

    set file_id [open $original r]
    set script [read $file_id]
    close $file_id

    set start_marker \
        "# Ground and VDD inputs for zero extension and the initial carry."
    set end_marker "# Bottom rail, wells, and edge dummies."

    set start [string first $start_marker $script]
    set end [string first $end_marker $script]
    if {$start < 0 || $end <= $start} {
        error "gensub.tcl does not match the subtractor script you pasted."
    }

    set prefix [string range $script 0 [expr {$start - 1}]]
    set suffix [string range $script $end end]
    set prefix [string map [list \
        {set cell subtract9_reference_compact} \
        {set cell add8_reference_compact} \
        {set power_cells {0}} \
        {set power_cells {}}] $prefix]

    if {[string first {set cell add8_reference_compact} $prefix] < 0} {
        error "Could not set the adder output cell name."
    }

    set adder_logic {
        # Tie the first carry-in to GND for addition.
        rect m2c 12 1 17 6
        addpin Gnd 13 1

        set carry Gnd
        for {set i 0} {$i < 8} {incr i} {
            lappend ports A$i B$i S$i

            # Two XNORs produce A XOR B XOR carry.
            xnor_nor A$i B$i P$i
            xnor_nor P$i $carry S$i

            if {$i == 7} {
                set next_carry S8
            } else {
                set next_carry c[expr {$i + 1}]
            }

            # Reuse the first NOR from each XNOR for carry-out.
            g_nor2 P${i}_t S${i}_t $next_carry
            set carry $next_carry
        }
        lappend ports S8
    }

    # Run the layout generator in Magic's global scope.
    uplevel #0 "${prefix}\n${adder_logic}\n${suffix}"
}}
