set script_dir [file dirname [file normalize [info script]]]
set root_dir   [file normalize [file join $script_dir ..]]
set part       xc7z020clg484-1

create_project -in_memory -part $part
read_verilog -sv [list \
  [file join $root_dir rtl crypto_pkg.sv] \
  [file join $root_dir rtl aes_pkg.sv] \
  [file join $root_dir rtl aes_core.sv] \
  [file join $root_dir rtl sha256_core.sv] \
  [file join $root_dir rtl ghash_core.sv] \
  [file join $root_dir rtl pka_core.sv] \
  [file join $root_dir rtl async_ram_1kx32.sv] \
  [file join $root_dir rtl key_store.sv] \
  [file join $root_dir rtl trng.sv] \
  [file join $root_dir rtl axi_dma_master.sv] \
  [file join $root_dir rtl crypto_engine.sv] \
]
read_verilog [file join $root_dir rtl crypto_engine_top.v]
synth_design -top crypto_engine_top -part $part
report_utilization -file [file join $root_dir vivado_proj crypto_engine_utilization_synth.rpt]
puts "CRYPTO_ENGINE_SYNTH_DONE"
