set project_path [file normalize [file join [file dirname [info script]] "MiniRV.xpr"]]
set project_dir  [file dirname $project_path]
set out_dir      [file join $project_dir "generated_bits"]
set timestamp    [clock format [clock seconds] -format "%Y%m%d_%H%M"]
set freq_tag     "180MHz"

file mkdir $out_dir

open_project $project_path
set_property top miniRV_SoC [current_fileset]
update_compile_order -fileset sources_1

set ::codex_prepare_no_autorun 1
source [file join $project_dir "codex_prepare_testcase.tcl"]
unset ::codex_prepare_no_autorun

proc run_one_case {case_name out_dir timestamp freq_tag} {
    puts "CODEX_CASE_BEGIN=$case_name"

    prepare_testcase $case_name

    if {[llength [get_runs -quiet synth_1]] != 0} {
        reset_run synth_1
    }
    if {[llength [get_runs -quiet impl_1]] != 0} {
        reset_run impl_1
    }

    launch_runs impl_1 -to_step write_bitstream -jobs 4
    wait_on_run impl_1

    set impl_status [get_property STATUS [get_runs impl_1]]
    set run_bit     [file join [get_property DIRECTORY [get_runs impl_1]] "miniRV_SoC.bit"]
    puts "CODEX_IMPL_RUN_STATUS=$case_name:$impl_status"
    if {![string match "*Complete*" $impl_status] && ![file exists $run_bit]} {
        error "Implementation did not complete for $case_name: $impl_status"
    }

    open_run impl_1

    set base_name "miniRV_SoC_${freq_tag}_routeAB_${case_name}_${timestamp}"
    set timing_path [file join $out_dir "${base_name}.timing.rpt"]
    set util_path   [file join $out_dir "${base_name}.util.rpt"]
    set bit_path    [file join $out_dir "${base_name}.bit"]

    report_timing_summary -delay_type max -max_paths 50 -file $timing_path
    report_utilization -file $util_path
    if {[file exists $run_bit]} {
        file copy -force $run_bit $bit_path
    } else {
        write_bitstream -force $bit_path
    }

    puts "CODEX_CASE_BIT=$case_name:$bit_path"
    puts "CODEX_CASE_TIMING=$case_name:$timing_path"
    close_design
    puts "CODEX_CASE_DONE=$case_name"
}

foreach case_name {src1 src2} {
    if {[catch {run_one_case $case_name $out_dir $timestamp $freq_tag} err]} {
        puts "CODEX_CASE_FAILED=$case_name:$err"
        close_project
        error $err
    }
}

puts "CODEX_ALL_CASES_DONE"
close_project
