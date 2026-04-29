set project_path [file normalize [file join [file dirname [info script]] "MiniRV.xpr"]]
set project_dir  [file dirname $project_path]

open_project $project_path
set_property top miniRV_SoC [current_fileset]
update_compile_order -fileset sources_1

set ::codex_prepare_no_autorun 1
source [file join $project_dir "codex_prepare_testcase.tcl"]
unset ::codex_prepare_no_autorun
prepare_testcase src0

if {[llength [get_runs -quiet synth_1]] != 0} {
    reset_run synth_1
}
if {[llength [get_runs -quiet impl_1]] != 0} {
    reset_run impl_1
}

launch_runs impl_1 -to_step route_design -jobs 4
wait_on_run impl_1

set progress [get_property PROGRESS [get_runs impl_1]]
set status   [get_property STATUS [get_runs impl_1]]
puts "CODEX_IMPL_STATUS: $progress - $status"
if {$progress ne "100%"} {
    error "Implementation did not finish: $progress - $status"
}

open_run impl_1
report_timing_summary -delay_type max -max_paths 50 -file [file join $project_dir "codex_routeAB_180_timing_summary.rpt"]
report_utilization -file [file join $project_dir "codex_routeAB_180_utilization.rpt"]
report_route_status -file [file join $project_dir "codex_routeAB_180_route_status.rpt"]
report_clock_utilization -file [file join $project_dir "codex_routeAB_180_clocks.rpt"]
close_design
close_project
