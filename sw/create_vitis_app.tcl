# xsct sw/create_vitis_app.tcl
set root [file normalize [file join [file dirname [info script]] ..]]
set xsa  [file join $root vivado_proj zynq_crypto_engine.xsa]
set ws   [file join $root vitis_ws]

if { ![file exists $xsa] } {
  puts "Missing $xsa. Run vivado -mode batch -source vivado/build_hw.tcl first."
  exit 1
}

setws $ws
platform create -name zynq_crypto_plat -hw $xsa -proc ps7_cortexa9_0 -os standalone
platform generate
app create -name crypto_demo -platform zynq_crypto_plat -domain standalone_domain -template {Empty Application}
importsources -name crypto_demo -path [file join $root sw]
app build -name crypto_demo
puts "Built ELF under $ws/crypto_demo"
