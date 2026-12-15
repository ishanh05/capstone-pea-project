set demoDir [file normalize [file dirname [info script]]]
set srcDir  [file normalize $demoDir/../../design_1]
set topName pea_invoke_top_module_FSM_1
set part    xczu5ev-fbvb900-2-i

proc create_report { reportName command } {
  set status "."
  append status $reportName ".fail"
  if { [file exists $status] } {
    eval file delete [glob $status]
  }
  send_msg_id runtcl-4 info "Executing : $command"
  set retval [eval catch { $command } msg]
  if { $retval != 0 } {
    set fp [open $status w]
    close $fp
    send_msg_id runtcl-5 warning "$msg"
  }
}

set_param chipscope.maxJobs 6
set_msg_config -id {Synth 8-256} -limit 10000
set_msg_config -id {Synth 8-638} -limit 10000
create_project -in_memory -part $part

set_param project.singleFileAddWarning.threshold 0
set_param project.compositeFile.enableAutoGeneration 0
set_param synth.vivado.isSynthRun true
set_property webtalk.parent_dir $demoDir/demo.cache/wt [current_project]
set_property parent.project_path $demoDir/demo.xpr [current_project]
set_property default_lib xil_defaultlib [current_project]
set_property target_language Verilog [current_project]
set_property ip_output_repo $demoDir/demo.cache/ip [current_project]
set_property ip_cache_permissions {read write} [current_project]

# PEA+ sources, leaf modules first. fifo.v and pea_plus_enable.v are not part of the
# actor core (they are instantiated by the testbench), so they are not read.
read_verilog -library xil_defaultlib [list \
    $srcDir/single_port_ram.v \
    $srcDir/stp_load_FSM_3.v \
    $srcDir/eval_FSM_3.v \
    $srcDir/pea_plus_firing_state_FSM_2.v \
    $srcDir/pea_plus_invoke_top_FSM_1.v \
]

foreach dcp [get_files -quiet -all -filter file_type=="Design\ Checkpoint"] {
  set_property used_in_implementation false $dcp
}
read_xdc $demoDir/pea.xdc
set_property used_in_implementation false [get_files $demoDir/pea.xdc]

set_param ips.enableIPCacheLiteLoad 1
close [open __synthesis_is_running__ w]

synth_design -top $topName -part $part

set_param constraints.enableBinaryConstraints false
write_checkpoint -force -noxdef pea.dcp
write_verilog -force pea_syn_netlist.v
create_report "synth_1_synth_report_utilization_0" "report_utilization -file pea_utilization_synth.rpt -pb pea_utilization_synth.pb"
report_timing_summary -max_paths 10 -file pea_timing_synth.rpt
file delete __synthesis_is_running__
close [open __synthesis_is_complete__ w]
report_power -file pea_power.rpt
exit
