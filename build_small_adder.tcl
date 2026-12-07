# Run in Magic116: source build_small_adder.tcl
# Keep genadd.tcl and gensub.tcl in the same folder.

proc small_adder_read {path} {
    set f [open $path r]
    try {
        return [read $f]
    } finally {
        close $f
    }
}

set dir [file dirname [file normalize [info script]]]
set code [small_adder_read [file join $dir genadd.tcl]]

set edits [list \
    {set cell add8_reference_compact} {set cell add8_area_reduced} \
    {lappend ports A$i B$i S$i} {
        lappend ports A$i B$i S$i

        # Bit 0 has carry-in 0, so it needs only a half-adder.
        if {$i == 0} {
            xnor_nor A0 B0 P0
            g_inv P0 S0
            g_nor2 S0 P0_t c1
            set carry c1
            continue
        }
    } \
    {close $file_id} {
        close $file_id
        set script [string map [list \
            {rect psc $tx 2 [expr {$tx+4}] 6} \
            {rect psc $tx 3 [expr {$tx+4}] 7} \
            {126+12*[llength $ends]} {126+11*[llength $ends]} \
            {119+12*$k} {119+11*$k} \
        ] $script]
    } \
]

foreach {old new} $edits {
    if {[string first $old $code] < 0} {
        error "Unexpected genadd.tcl version. Missing: $old"
    }
}

set previous_dir [pwd]
try {
    cd $dir
    eval [string map $edits $code]
} finally {
    cd $previous_dir
}
