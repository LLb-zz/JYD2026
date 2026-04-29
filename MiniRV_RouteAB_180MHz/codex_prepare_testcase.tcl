set project_path [file normalize [file join [file dirname [info script]] "MiniRV.xpr"]]
set project_dir  [file dirname $project_path]
set coe_root     [file normalize [file join $project_dir ".." "coe"]]
set irom_mem     [file normalize [file join $project_dir "MiniRV.srcs" "sources_1" "new" "irom_init.mem"]]
set dram_mem     [file normalize [file join $project_dir "MiniRV.srcs" "sources_1" "new" "dram_init.mem"]]

proc coe_to_mem {coe_path mem_path} {
    if {![file exists $coe_path]} {
        error "Missing COE file: $coe_path"
    }

    set fin [open $coe_path r]
    set text [read $fin]
    close $fin

    if {![regexp -nocase {memory_initialization_radix\s*=\s*([0-9]+)\s*;} $text -> radix]} {
        error "Cannot find memory_initialization_radix in $coe_path"
    }
    if {![regexp -nocase {memory_initialization_vector\s*=\s*([^;]+)\s*;} $text -> vector]} {
        error "Cannot find memory_initialization_vector in $coe_path"
    }

    set clean_vector [string map [list "\r" "" "\n" "" "\t" "" " " ""] $vector]
    set fout [open $mem_path w]
    foreach raw_value [split $clean_vector ","] {
        set value [string trim $raw_value]
        if {$value eq ""} {
            continue
        }

        if {$radix == 16} {
            puts $fout [string tolower $value]
        } elseif {$radix == 10} {
            puts $fout [format "%08x" $value]
        } else {
            close $fout
            error "Unsupported COE radix $radix in $coe_path"
        }
    }
    close $fout
}

proc ensure_dram_mem_file {dram_mem} {
    if {[llength [get_files -quiet $dram_mem]] == 0} {
        add_files -fileset sources_1 -norecurse $dram_mem
    }

    set mem_file [get_files -quiet $dram_mem]
    if {[llength $mem_file] != 0} {
        set_property USED_IN {synthesis simulation} $mem_file
    }
}

proc ensure_irom_mem_file {irom_mem} {
    if {[llength [get_files -quiet $irom_mem]] == 0} {
        add_files -fileset sources_1 -norecurse $irom_mem
    }

    set mem_file [get_files -quiet $irom_mem]
    if {[llength $mem_file] != 0} {
        set_property USED_IN {synthesis simulation} $mem_file
    }
}

proc mirror_mem_for_runs {project_dir irom_mem dram_mem} {
    foreach target_dir [list \
        [file join $project_dir "MiniRV.sim" "sim_1" "behav" "xsim"] \
        [file join $project_dir "MiniRV.runs" "synth_1"] \
        [file join $project_dir "MiniRV.runs" "impl_1"] \
    ] {
        if {[file exists $target_dir]} {
            file copy -force $irom_mem [file join $target_dir "irom_init.mem"]
            file copy -force $dram_mem [file join $target_dir "dram_init.mem"]
        }
    }
}

proc prepare_testcase {case_name} {
    global project_dir coe_root irom_mem dram_mem

    set case_dir [file normalize [file join $coe_root $case_name]]
    set irom_coe [file join $case_dir "irom.coe"]
    set dram_coe [file join $case_dir "dram.coe"]

    if {![file exists $irom_coe]} {
        error "Missing IROM COE: $irom_coe"
    }
    if {![file exists $dram_coe]} {
        error "Missing DRAM COE: $dram_coe"
    }

    puts "CODEX_PREPARE_CASE=$case_name"
    puts "CODEX_IROM_COE=$irom_coe"
    puts "CODEX_DRAM_COE=$dram_coe"

    coe_to_mem $irom_coe $irom_mem
    coe_to_mem $dram_coe $dram_mem
    ensure_irom_mem_file $irom_mem
    ensure_dram_mem_file $dram_mem
    mirror_mem_for_runs $project_dir $irom_mem $dram_mem

    update_compile_order -fileset sources_1
}

if {![info exists ::codex_prepare_no_autorun]} {
    set opened_here 0
    if {[catch {current_project}]} {
        open_project $project_path
        set opened_here 1
    }

    if {[llength $argv] > 0} {
        set testcase [lindex $argv 0]
    } elseif {![info exists testcase]} {
        set testcase "src0"
    }

    prepare_testcase $testcase

    if {$opened_here} {
        close_project
    }
}
