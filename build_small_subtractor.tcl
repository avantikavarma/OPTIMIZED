# In Magic116: source build_small_subtractor.tcl

set dir [file dirname [file normalize [info script]]]
set file_id [open [file join $dir gensub.tcl] r]
try {
    set code [read $file_id]
} finally {
    close $file_id
}

set first [string first {set carry Vdd} $code]
set last [string first {# Bottom rail, wells, and edge dummies.} $code]

if {$first < 0 || $last <= $first ||
    [string first {set cell subtract9_reference_compact} $code] < 0} {
    error "Expected the original gensub.tcl from SUBBTRACTOR."
}

set logic {
    # Bit 0: A0 + NOT(B0) + 1.
    # D0 is A0 XOR B0. D0_t is NOR(A0, NOT(B0)).
    # Inverting D0_t gives the carry into bit 1.
    lappend ports A0 B0 D0
    g_inv B0 nb0
    xnor_nor A0 nb0 D0
    g_inv D0_t c1
    set carry c1

    # Bits 1 through 7: full ripple-carry stages.
    for {set i 1} {$i < 8} {incr i} {
        lappend ports A$i B$i D$i
        g_inv B$i nb$i
        xnor_nor A$i nb$i P$i
        xnor_nor P$i $carry D$i

        set carry c[expr {$i+1}]
        g_nor2 P${i}_t D${i}_t $carry
    }

    # The zero-extended ninth stage computes 0 + 1 + c8.
    # Its sum bit is NOT(c8), which is high when A < B.
    lappend ports D8
    g_inv $carry D8
}

set code [string replace $code $first [expr {$last-1}] "$logic\n"]
set code [string map [list \
    {set cell subtract9_reference_compact} \
    {set cell subtract9_area_reduced} \
    {rect psc $tx 2 [expr {$tx+4}] 6} \
    {rect psc $tx 3 [expr {$tx+4}] 7} \
    {126+12*[llength $ends]} {126+11*[llength $ends]} \
    {119+12*$k} {119+11*$k} \
] $code]

set previous_dir [pwd]
try {
    cd $dir
    eval $code
} finally {
    cd $previous_dir
}
