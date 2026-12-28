# Zynq SoC crypto engine

Educational Zynq-7000 project that implements a memory-mapped crypto engine in programmable logic:

```
ARM Cortex-A9 driver
        |  AXI-Lite
        v
+--------------------------------------+
| crypto_engine                        |
|  AES-128/256  SHA-256  PKA-256       |
|  key store    TRNG     AXI DMA       |
+--------------------------------------+
        |  AXI4 DMA
        v
      DDR via S_AXI_HP0
```

Default board: **ZC702** (`xc7z020clg484-1`). Vivado 2023.1 is required. The PL fabric clock is 50 MHz so the 256-bit PKA adder meets timing.

## What is implemented

- AXI-Lite control/status, interrupt, and a 4 KB PIO buffer
- AES-128/256 in ECB, CBC, CTR, and GCM
- SHA-256 with hardware padding
- 256-bit PKA: modular add, multiply, exponentiation, inverse
- 8-slot write-only key store with simulated eFUSE/PUF/BBRAM roots
- FPGA TRNG (ring oscillators in synthesis, LFSR model in simulation)
- AXI DMA master for DDR transfers up to 4 KB

This is a teaching architecture. The PKA width, simulated device secrets, and TRNG are not a certified production HSM.

## Simulate

```powershell
.\scripts\run_sim.ps1
```

The core testbench checks FIPS-197 AES, SHA-256(`abc`), GHASH, and PKA. The engine testbench drives AXI-Lite and checks AES, SHA, PKA, TRNG, and NIST AES-GCM test case 4.

On Vivado 2023.1, elaborate with `xelab -O0`. The default optimizer can crash on this design.

## Create the Vivado project

```powershell
vivado -mode batch -source vivado\create_project.tcl
```

Open `vivado_proj\zynq_crypto_engine.xpr`. To synthesize, implement, and export an XSA:

```powershell
vivado -mode batch -source vivado\build_hw.tcl
```

The crypto engine is mapped at `0x43C00000`. The ARM driver is in `sw/`. After exporting `zynq_crypto_engine.xsa`, build the standalone demo with:

```powershell
.\sw\build_standalone.ps1
```

Then run `vitis_ws\crypto_demo\crypto_demo.elf` on the board and watch UART1. `sw\create_vitis_app.tcl` is the Vitis IDE flow if XSCT can start the Vitis UI.

Register details are in `docs/REGISTER_MAP.md`.

## Retarget another Zynq-7000 part

```powershell
vivado -mode batch -source vivado\create_project.tcl -tclargs xc7z020clg400-1
```

Board presets are applied only for the default ZC702 flow.
