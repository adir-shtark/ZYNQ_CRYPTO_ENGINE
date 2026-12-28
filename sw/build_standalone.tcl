# Generate a standalone BSP from the exported XSA.
# Usage: xsct sw/build_standalone.tcl

set root [file normalize [file join [file dirname [info script]] ..]]
set xsa  [file join $root vivado_proj zynq_crypto_engine.xsa]
set bsp  [file join $root vitis_ws standalone_bsp]

if { ![file exists $xsa] } {
  puts "Missing $xsa. Run vivado -mode batch -source vivado/build_hw.tcl first."
  exit 1
}

file mkdir $bsp
hsi::open_hw_design $xsa
hsi::generate_bsp -dir $bsp -proc ps7_cortexa9_0 -os standalone
puts "BSP generated at $bsp"
