# Run inside Magic116: source build50.tcl
#
# Each trial runs in its own directory.
# A completed route is copied back as core_50k_candidate.mag.

namespace eval build50 {
    proc read_text {path} {
        set f [open $path r]
        try {
            return [read $f]
        } finally {
            close $f
        }
    }

    proc write_text {path text} {
        set f [open $path {WRONLY CREAT EXCL}]
        try {
            puts -nonewline $f $text
        } finally {
            close $f
        }
    }

    proc run {dir} {
        set start_dir [pwd]
        set output [file join $dir core_50k_candidate.mag]
        if {[file exists $output]} {
            error "core_50k_candidate.mag already exists. Move it aside first."
        }

        set helpers {
            routeclk.tcl
            route50.tcl
            route_compact_final_core.tcl
            place_and_route_core_tapfix.tcl
            core_route_endpoints.tsv
            sff_redesigned_v2.mag
            add8_area_reduced.mag
            subtract9_area_reduced.mag
            core_acc_clear8.mag
            core_max_next8.mag
            core_zero8.mag
            clkdrv_core.mag
        }

        foreach name $helpers {
            if {![file isfile [file join $dir $name]]} {
                error "Missing $name in $dir"
            }
        }

        set placer [read_text [file join $dir place_compact_final_core.tcl]]
        set marker {set geometry {}}
        if {[string first $marker $placer] < 0} {
            error "Could not find the row-placement block."
        }

        # Indices refer to the eight rows in the existing placer.
        # Keep groups of adjacent SFFs intact for the row-power bridges.
        set trials {
            {{Arithmetic near input registers} {0 1 2 3 5 4 6 7}}
            {{Adder between input-register rows} {0 1 3 2 4 5 6 7}}
            {{Adder and subtractor below the input bank} {0 1 2 5 3 4 6 7}}
        }

        try {
            # Give each trial unique cell names as well as a directory.
            # Magic caches loaded cells by name across trials.
            set run_dir [file join $dir "build50_[pid]"]
            file mkdir $run_dir

            set trial 0
            foreach choice $trials {
                incr trial
                lassign $choice description order
                set trial_dir [file join $run_dir trial_$trial]
                file mkdir $trial_dir
                foreach name $helpers {
                    file copy [file join $dir $name] [file join $trial_dir $name]
                }

                set placement "core_50k_placement_t${trial}.mag"
                set powered "core_50k_row_power_t${trial}.mag"
                set routed "core_50k_row_routed_t${trial}.mag"
                set names [list \
                    core_50k_row_routed.mag $routed \
                    core_50k_placement.mag $placement \
                    core_50k_row_power.mag $powered \
                    core_50k_row_routed [file rootname $routed] \
                    core_50k_route_staging_ "core_50k_route_staging_t${trial}_" \
                ]

                foreach script {route50.tcl route_compact_final_core.tcl} {
                    set path [file join $trial_dir $script]
                    set code [string map $names [read_text $path]]
                    set f [open $path w]
                    puts -nonewline $f $code
                    close $f
                }

                set reorder [format {
                    set original_rows $rows
                    set rows {}
                    foreach row_index {%s} {
                        lappend rows [lindex $original_rows $row_index]
                    }
                    set geometry {}
                } $order]

                set code [string map [list $marker $reorder] $placer]
                set code [string map $names $code]
                write_text [file join $trial_dir place_trial.tcl] $code

                puts "=== Trial $trial/3: $description ==="
                flush stdout
                cd $trial_dir

                if {[catch {uplevel #0 [list source place_trial.tcl]} msg opts]} {
                    return -options $opts $msg
                }
                if {[catch {uplevel #0 [list source routeclk.tcl]} msg opts]} {
                    if {[lrange [dict get $opts -errorcode] 0 1] ne {COREWIRE ESCAPE}} {
                        return -options $opts $msg
                    }
                    puts "Trial $trial blocked: $msg"
                    flush stdout
                    continue
                }

                if {![file isfile $routed]} {
                    error "Trial $trial finished without writing $routed."
                }
                file copy $routed $output
                puts "Saved $output from trial $trial."
                return
            }

            error "All three floorplans hit an escape blockage. See the last blocked net and pin for each trial."
        } finally {
            cd $start_dir
        }
    }
}

build50::run [file dirname [file normalize [info script]]]
