set project_dir [file dirname [file normalize [info script]]]
open_project [file join $project_dir MiniRV.xpr]

set ::codex_prepare_no_autorun 1
source [file join $project_dir "codex_prepare_testcase.tcl"]
unset ::codex_prepare_no_autorun
prepare_testcase src0

set_property top tb_miniRV_mem [get_filesets sim_1]
set_property -name {xsim.simulate.runtime} -value {6000ns} -objects [get_filesets sim_1]
launch_simulation -simset sim_1 -mode behavioral
close_sim
close_project
