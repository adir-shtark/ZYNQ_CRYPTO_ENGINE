set script_dir [file dirname [file normalize [info script]]]
set root_dir   [file normalize [file join $script_dir ..]]
set xpr        [file join $root_dir vivado_proj zynq_crypto_engine.xpr]

if { ![file exists $xpr] } {
  source [file join $script_dir create_project.tcl]
} else {
  open_project $xpr
  set rtl_sv [glob -nocomplain [file join $root_dir rtl *.sv]]
  set rtl_v  [glob -nocomplain [file join $root_dir rtl *.v]]
  foreach f [concat $rtl_sv $rtl_v] {
    if { [llength [get_files -quiet $f]] == 0 } {
      add_files -norecurse $f
    }
  }
  if { [llength $rtl_sv] } {
    set_property file_type SystemVerilog [get_files $rtl_sv]
  }
  set xdc [file join $root_dir constraints crypto_engine.xdc]
  if { [file exists $xdc] && [llength [get_files -quiet $xdc]] == 0 } {
    add_files -fileset constrs_1 -norecurse $xdc
  }
  update_compile_order -fileset sources_1
}

launch_runs synth_1 -jobs 8
wait_on_run synth_1
launch_runs impl_1 -to_step write_bitstream -jobs 8
wait_on_run impl_1

write_hw_platform -fixed -include_bit -force -file [file join $root_dir vivado_proj zynq_crypto_engine.xsa]
puts "Bitstream and XSA written under vivado_proj/"
