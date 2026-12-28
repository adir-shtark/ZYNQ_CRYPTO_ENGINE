# Create the Zynq-7000 SoC crypto-engine Vivado project.
# Default board: ZC702. Override with:
#   vivado -mode batch -source vivado/create_project.tcl -tclargs xc7z020clg484-1

set proj_name  zynq_crypto_engine
set script_dir [file dirname [file normalize [info script]]]
set root_dir   [file normalize [file join $script_dir ..]]
set proj_dir   [file join $root_dir vivado_proj]
set part       xc7z020clg484-1
set board      xilinx.com:zc702:part0:1.4

if { $argc >= 1 } {
  set part [lindex $argv 0]
  set board ""
}

create_project $proj_name $proj_dir -part $part -force
if { $board ne "" } {
  set_property board_part $board [current_project]
}

set rtl_sv [glob -nocomplain [file join $root_dir rtl *.sv]]
set rtl_v  [glob -nocomplain [file join $root_dir rtl *.v]]
add_files -norecurse $rtl_sv
add_files -norecurse $rtl_v
set_property file_type SystemVerilog [get_files $rtl_sv]
add_files -fileset constrs_1 -norecurse [file join $root_dir constraints crypto_engine.xdc]
update_compile_order -fileset sources_1

create_bd_design "system"
create_bd_cell -type ip -vlnv xilinx.com:ip:processing_system7:5.5 processing_system7_0

if { $board ne "" } {
  apply_bd_automation -rule xilinx.com:bd_rule:processing_system7 \
    -config {make_external "FIXED_IO, DDR" apply_board_preset "1" Master "Disable" Slave "Disable"} \
    [get_bd_cells processing_system7_0]
} else {
  apply_bd_automation -rule xilinx.com:bd_rule:processing_system7 \
    -config {make_external "FIXED_IO, DDR" Master "Disable" Slave "Disable"} \
    [get_bd_cells processing_system7_0]
}

set_property -dict [list \
  CONFIG.PCW_USE_M_AXI_GP0 {1} \
  CONFIG.PCW_USE_S_AXI_HP0 {1} \
  CONFIG.PCW_USE_FABRIC_INTERRUPT {1} \
  CONFIG.PCW_IRQ_F2P_INTR {1} \
  CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ {50} \
  CONFIG.PCW_UART1_PERIPHERAL_ENABLE {1} \
] [get_bd_cells processing_system7_0]

create_bd_cell -type module -reference crypto_engine_top crypto_engine_0
create_bd_cell -type ip -vlnv xilinx.com:ip:proc_sys_reset:5.0 proc_sys_reset_0
create_bd_cell -type ip -vlnv xilinx.com:ip:axi_interconnect:2.1 axi_ic_ctrl
create_bd_cell -type ip -vlnv xilinx.com:ip:axi_interconnect:2.1 axi_ic_dma
create_bd_cell -type ip -vlnv xilinx.com:ip:xlconstant:1.1 const_zero

set_property -dict [list CONFIG.NUM_MI {1}] [get_bd_cells axi_ic_ctrl]
set_property -dict [list CONFIG.NUM_SI {1} CONFIG.NUM_MI {1}] [get_bd_cells axi_ic_dma]
set_property -dict [list CONFIG.CONST_VAL {0} CONFIG.CONST_WIDTH {1}] [get_bd_cells const_zero]

connect_bd_net [get_bd_pins processing_system7_0/FCLK_CLK0] \
  [get_bd_pins processing_system7_0/M_AXI_GP0_ACLK] \
  [get_bd_pins processing_system7_0/S_AXI_HP0_ACLK] \
  [get_bd_pins proc_sys_reset_0/slowest_sync_clk] \
  [get_bd_pins crypto_engine_0/s_axi_aclk] \
  [get_bd_pins axi_ic_ctrl/ACLK] \
  [get_bd_pins axi_ic_ctrl/S00_ACLK] \
  [get_bd_pins axi_ic_ctrl/M00_ACLK] \
  [get_bd_pins axi_ic_dma/ACLK] \
  [get_bd_pins axi_ic_dma/S00_ACLK] \
  [get_bd_pins axi_ic_dma/M00_ACLK]

connect_bd_net [get_bd_pins processing_system7_0/FCLK_RESET0_N] \
  [get_bd_pins proc_sys_reset_0/ext_reset_in]

connect_bd_net [get_bd_pins proc_sys_reset_0/peripheral_aresetn] \
  [get_bd_pins crypto_engine_0/s_axi_aresetn] \
  [get_bd_pins axi_ic_ctrl/ARESETN] \
  [get_bd_pins axi_ic_ctrl/S00_ARESETN] \
  [get_bd_pins axi_ic_ctrl/M00_ARESETN] \
  [get_bd_pins axi_ic_dma/ARESETN] \
  [get_bd_pins axi_ic_dma/S00_ARESETN] \
  [get_bd_pins axi_ic_dma/M00_ARESETN]

connect_bd_intf_net [get_bd_intf_pins processing_system7_0/M_AXI_GP0] [get_bd_intf_pins axi_ic_ctrl/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins axi_ic_ctrl/M00_AXI] [get_bd_intf_pins crypto_engine_0/s_axi]
connect_bd_intf_net [get_bd_intf_pins crypto_engine_0/m_axi] [get_bd_intf_pins axi_ic_dma/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins axi_ic_dma/M00_AXI] [get_bd_intf_pins processing_system7_0/S_AXI_HP0]

if { [llength [get_bd_pins -quiet processing_system7_0/IRQ_F2P]] } {
  connect_bd_net [get_bd_pins crypto_engine_0/irq] [get_bd_pins processing_system7_0/IRQ_F2P]
} else {
  puts "WARNING: PS IRQ_F2P pin not found; interrupt left unconnected"
  foreach p [get_bd_pins processing_system7_0/*] { puts "PS pin: $p" }
}
connect_bd_net [get_bd_pins const_zero/dout] [get_bd_pins crypto_engine_0/tamper]

assign_bd_address
set_property offset 0x43C00000 [get_bd_addr_segs {processing_system7_0/Data/SEG_crypto_engine_0_reg0}]
set_property range 64K [get_bd_addr_segs {processing_system7_0/Data/SEG_crypto_engine_0_reg0}]

validate_bd_design
save_bd_design

make_wrapper -files [get_files system.bd] -top
add_files -norecurse [file join $proj_dir ${proj_name}.gen sources_1 bd system hdl system_wrapper.v]
set_property top system_wrapper [current_fileset]
update_compile_order -fileset sources_1

puts "Project created at $proj_dir"
puts "Open with: vivado [file join $proj_dir ${proj_name}.xpr]"
