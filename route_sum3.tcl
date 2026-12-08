# In Magic116: source route_sum3.tcl

set dir [file dirname [file normalize [info script]]]
set f [open [file join $dir route_a0.tcl] r]
try {
    set code [read $f]
} finally {
    close $f
}

set first [string first {set connected 0} $code]
set last [string first {# Leave the original placement intact.} $code]
if {$first < 0 || $last <= $first} {
    error "Expected the original route_a0.tcl."
}

set bridge {
    set connected 0

    # Offset the M5 contacts from the existing M4 contacts.
    foreach shift_a {16 -16 24 -24 32 -32 48 -48} {
        set xa [expr {$ax+$shift_a}]
        set stub_a [::corewire::lead $ax $ay $xa $ay 8]
        set via_a [::corewire::pad $xa $ay 8]
        if {![available 4 $stub_a $net] ||
            ![available 5 $via_a $net] ||
            ![::corewire::via_free m5c $via_a]} {
            continue
        }

        foreach shift_q {16 -16 24 -24 32 -32 48 -48} {
            set xq [expr {$qx+$shift_q}]
            set stub_q [::corewire::lead $qx $qy $xq $qy 8]
            set via_q [::corewire::pad $xq $qy 8]
            if {![available 4 $stub_q $net] ||
                ![available 5 $via_q $net] ||
                ![::corewire::via_free m5c $via_q] ||
                [::corewire::near $via_a $via_q 4]} {
                continue
            }

            set middle [expr {($ay+$qy)/2}]
            foreach offset [::corewire::offsets 12 240] {
                set track [expr {$middle+$offset}]
                set leg_a [::corewire::lead $xa $ay $xa $track 8]
                set wire [::corewire::lead $xa $track $xq $track 8]
                set leg_q [::corewire::lead $xq $track $xq $qy 8]

                if {![available 5 $leg_a $net] ||
                    ![available 5 $wire $net] ||
                    ![available 5 $leg_q $net]} {
                    continue
                }

                foreach {layer rect} [list \
                    m4 $stub_a m5c $via_a \
                    m5 $leg_a m5 $wire m5 $leg_q \
                    m5c $via_q m4 $stub_q] {
                    ::corewire::emit $net $layer $rect
                }
                puts "$net: Metal5 crossing at y=$track"
                set connected 1
                break
            }
            if {$connected} {break}
        }
        if {$connected} {break}
    }

    if {!$connected} {
        error "No checked Metal5 crossing for sum3. No layout was painted."
    }
}

set code [string replace $code $first [expr {$last-1}] "$bridge\n        "]
set code [string map [list \
    core_50k_placement.mag core_inputs8_pilot.mag \
    core_a0_pilot core_sum3_pilot \
    {set net in0_r} {set net sum3} \
    {escape $net u_add A0 {{-9 -36}}} {escape $net u_acc_clear S3 {}} \
    {escape $net u_reg_in0 Q {}} {escape $net u_add S3 {}} \
    {label in0_r m4} {label sum3 m4} \
] $code]
eval $code
