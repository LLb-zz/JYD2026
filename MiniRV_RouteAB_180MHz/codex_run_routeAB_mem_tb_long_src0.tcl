set project_dir [file dirname [file normalize [info script]]]
if {[llength $argv] > 0} {
    set run_ns [lindex $argv 0]
} else {
    set run_ns 200000
}
set sim_runtime_ns [expr {$run_ns + 50000}]

open_project [file join $project_dir MiniRV.xpr]

set ::codex_prepare_no_autorun 1
source [file join $project_dir "codex_prepare_testcase.tcl"]
unset ::codex_prepare_no_autorun
prepare_testcase src0

set_property top tb_miniRV_mem [get_filesets sim_1]
set_property -name {xsim.simulate.runtime} -value "${sim_runtime_ns}ns" -objects [get_filesets sim_1]
set_property -name {xsim.simulate.xsim.more_options} -value "-testplusarg RUN_NS=$run_ns" -objects [get_filesets sim_1]
launch_simulation -simset sim_1 -mode behavioral
close_sim
close_project
