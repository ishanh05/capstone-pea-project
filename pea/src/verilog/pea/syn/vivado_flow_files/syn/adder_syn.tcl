set demoDir /afs/glue.umd.edu/home/glue/l/p/lpan1/home/enee408c-dev/reference-code/lab04/vivado_flow_files/syn


set TIME_start [clock seconds] 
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
create_project -in_memory -part xczu5ev-fbvb900-2-i

set_param project.singleFileAddWarning.threshold 0
set_param project.compositeFile.enableAutoGeneration 0
set_param synth.vivado.isSynthRun true
set_property webtalk.parent_dir $demoDir/demo.cache/wt [current_project]
set_property parent.project_path $demoDir/demo.xpr [current_project]
set_property default_lib xil_defaultlib [current_project]
set_property target_language Verilog [current_project]
set_property ip_output_repo $demoDir/demo.cache/ip [current_project]
set_property ip_cache_permissions {read write} [current_project]
read_verilog -library xil_defaultlib $demoDir/7bitadder.v
read_verilog -library xil_defaultlib $demoDir/synthesis_top.v
#read_verilog -library xil_defaultlib {
#    $demoDir/7bitadder.v
#    $demoDir/synthesis_top.v
#}
# Mark all dcp files as not used in implementation to prevent them from being
# stitched into the results of this synthesis run. Any black boxes in the
# design are intentionally left as such for best results. Dcp files will be
# stitched into the design at a later time, either when this synthesis run is
# opened, or when it is stitched into a dependent implementation run.
foreach dcp [get_files -quiet -all -filter file_type=="Design\ Checkpoint"] {
  set_property used_in_implementation false $dcp
}
read_xdc $demoDir/adder_test.xdc
set_property used_in_implementation false [get_files $demoDir/adder_test.xdc]

set_param ips.enableIPCacheLiteLoad 1
close [open __synthesis_is_running__ w]

synth_design -top adder -part xczu5ev-fbvb900-2-i

# disable binary constraint mode for synth run checkpoints
set_param constraints.enableBinaryConstraints false
write_checkpoint -force -noxdef adder.dcp
write_verilog -force adder_syn_netlist.v
create_report "synth_1_synth_report_utilization_0" "report_utilization -file adder_utilization_synth.rpt -pb adder_utilization_synth.pb"
file delete __synthesis_is_running__
close [open __synthesis_is_complete__ w]
report_power -file adder_power.rpt
exit
