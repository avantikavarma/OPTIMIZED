# In Magic116: source build_redesigned_sff_v2.tcl

set dir [file dirname [file normalize [info script]]]
cd $dir

set f [open build_redesigned_sff.tcl r]
try {
    set code [read $f]
} finally {
    close $f
}

set edits [list \
    {set cell sff_redesigned} \
    {set cell sff_redesigned_v2} \
    {set nx [expr {$x+4}]} \
    {set nx $x} \
    {square m2c $gx 62 5} \
    {wire m1 $gx 62 $gx 53 5
            square m2c $gx 53 5} \
    {drop $pgate $gx 62 62} \
    {drop $pgate $gx 53 53} \
]

foreach {old new} $edits {
    if {[string first $old $code] < 0} {
        error "Could not find the expected line in the original generator: $old"
    }
}

eval [string map $edits $code]
