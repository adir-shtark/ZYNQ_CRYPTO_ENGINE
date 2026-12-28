# Zynq Crypto Engine

This project is an educational Zynq-7000 system that puts a memory-mapped crypto engine in the FPGA fabric and lets the ARM processor drive it. The ARM software writes control registers over AXI-Lite. The hardware then runs AES, SHA-256, 256-bit public-key arithmetic, key-store operations, or a random-number request. Results come back through registers, a 4 KB buffer, or DMA into DDR.

The default target is the **ZC702** board (`xc7z020clg484-1`) with **Vivado 2023.1**. The programmable-logic clock is **50 MHz**, which gives the 256-bit PKA adder enough time to meet timing.

This is a teaching design. The PKA width, simulated device secrets, and TRNG are useful for learning SoC integration. They are not a certified production HSM.

## What the system does

On the Zynq chip there are two sides:

- **PS (processing system):** dual ARM Cortex-A9, DDR, UART, and the AXI ports that talk to the FPGA.
- **PL (programmable logic):** the custom `crypto_engine` and the interconnect that attaches it to the ARM.

The software never bit-bangs AES rounds. It programs the engine, starts a job, waits for DONE, and reads the result.

```
  ARM Cortex-A9  (sw/main.c + sw/crypto_engine.c)
           |
           |  AXI-Lite  GP0     registers, keys, PIO data
           v
  +--------------------------------------------------+
  | crypto_engine_top / crypto_engine                |
  |                                                  |
  |  AXI-Lite slave     job FSM      4 KB in/out RAM |
  |  AES-128/256        SHA-256      GHASH (GCM)     |
  |  PKA-256            key store    TRNG            |
  |  AXI4 DMA master                                 |
  +--------------------------------------------------+
           |
           |  AXI4  HP0      DDR read/write, up to 4 KB
           v
         PS DDR
```

The crypto engine is mapped at **`0x43C00000`**. UART1 is enabled so the demo program can print PASS/FAIL on the serial console.

## How a job runs

Every operation follows the same software/hardware handshake:

1. The driver writes the opcode-specific registers: key, IV, length, input data, PKA operands, and so on.
2. The driver writes `CTRL` with `START=1` and the opcode in bits `[7:4]`.
3. The engine sets `BUSY`, clears `DONE`, and the job FSM takes over.
4. When the job finishes, `BUSY` drops and `DONE` rises. If `IRQ_EN` is set, `irq` is asserted toward the PS.
5. The driver polls `STATUS` (or could wait on the interrupt), reads the result, then writes `IRQ` to clear `DONE`/`ERROR`.

Opcodes:

| Opcode | Name | What the engine does |
| --- | --- | --- |
| 0 | AES | Encrypt or decrypt with AES-128/256 in ECB, CBC, CTR, or GCM |
| 1 | SHA-256 | Hash the bytes in the input buffer, with hardware padding |
| 2 | PKA | 256-bit modular add, multiply, exponentiation, or inverse |
| 3 | TRNG | Return one 32-bit random word |
| 4 | Key management | Complete a key-store job slot in the FSM |

`CONFIG` selects the AES mode and key source, or the PKA sub-operation:

- AES: bits `[1:0]` mode (`0` ECB, `1` CBC, `2` CTR, `3` GCM), bit `[2]` decrypt, bit `[3]` AES-256, bit `[4]` use a key-store slot
- PKA: bits `[11:8]` (`0` MODMUL, `1` MODEXP, `2` MODADD, `3` MODINV)

## Data paths

There are three ways to feed payload data into the engine.

**Single-block PIO.** For one AES block with no AAD and a mode other than GCM, software writes 16 bytes into `DIN0`–`DIN3` and reads the result from `DOUT0`–`DOUT3`. The demo AES test uses this path.

**On-chip buffer.** Software sets `BUF_INDEX`, then writes words to `BUF_DATA`. Each write stores one 32-bit word in the 4 KB input RAM and advances the index by 4. SHA-256 and multi-block / GCM AES jobs read from this buffer. The demo SHA-256 test uses this path.

**DMA.** If `CTRL.DMA_EN` is set, the AXI master reads `LENGTH` bytes (plus `AAD_LEN` for GCM) from `SRC_ADDR` in DDR into the input buffer, runs the job, then writes the output buffer back to `DST_ADDR`. Transfers are limited to 4 KB.

AES ciphertext is also copied into `DOUT` for the last processed block, so a short PIO job can be read without walking the output buffer.

## Hardware blocks

### `crypto_engine_top`

Verilog wrapper around the SystemVerilog `crypto_engine`. Vivado uses this module as a block-design cell. It exposes:

- `s_axi`: AXI-Lite slave, 32-bit data, 12-bit address
- `m_axi`: AXI4 master, 32-bit data, 32-bit address
- `irq`: level-high interrupt
- `tamper`: when high, the key store is wiped

In the ZC702 block design, `tamper` is tied to constant 0.

### Job controller (`crypto_engine.sv`)

This is the top of the custom logic. It implements the AXI-Lite register file, two 1024 x 32 RAMs, and a job FSM. The FSM can:

- DMA-read DDR into the input buffer
- copy `DIN` into the buffer for a single AES block
- fetch 16-byte windows and store results
- run AES, GCM, SHA-256, PKA, TRNG, or key management
- DMA-write the output buffer back to DDR

If `LENGTH` is 0 on an AES start, the engine treats the job as one 16-byte block.

### AES (`aes_core.sv`, `aes_pkg.sv`)

Iterative AES-128/256. After key expansion it computes one round per clock. Block and key bytes use FIPS-197 order. The engine wraps this core with the selected mode:

- **ECB:** each 16-byte block is encrypted or decrypted independently
- **CBC:** each plaintext block is XORed with the previous ciphertext (or IV) before encryption; decrypt reverses that
- **CTR:** AES encrypts a counter; the keystream is XORed with the data
- **GCM:** CTR encryption plus GHASH authentication over AAD and ciphertext, producing a 128-bit tag

For GCM, AAD is stored at the front of the input buffer and the payload follows it. `LENGTH` is the payload size; `AAD_LEN` is the AAD size. On decrypt, a tag mismatch sets `ERROR` code 4 and clears `TAG_OK`.

### SHA-256 (`sha256_core.sv`)

Iterative compression: one round per clock. The job controller splits the input into 512-bit blocks and applies SHA-256 padding in hardware, including the extra padding block when the message length requires it. The 256-bit digest is readable from `DIGEST0`–`DIGEST7`.

### GHASH (`ghash_core.sv`)

Bit-serial multiply in GF(2^128) used by AES-GCM. One multiply takes 128 clocks.

### PKA (`pka_core.sv`)

Educational 256-bit modular arithmetic:

- modular add
- modular multiply (shift-and-add)
- modular exponentiation (square-and-multiply)
- modular inverse via Fermat: `a^(n-2) mod n`

Operands are eight little-endian 32-bit limbs in `PKA_A`, `PKA_B`, `PKA_N`, and `PKA_R`. The modulus must have bit 255 set. Production RSA/ECC uses larger moduli and a Montgomery datapath; this core is here to show the arithmetic and the SoC register interface.

### Key store (`key_store.sv`)

Eight write-only slots. Software can load a slot from the `KEY0`–`KEY7` registers, load a simulated eFUSE-derived key, zeroize one slot, or zeroize all slots. Slot contents can be used by AES when `CONFIG` bit 4 is set. They cannot be read back over AXI.

Reset or `tamper` clears every slot. The eFUSE / PUF / BBRAM roots in this file are constants that stand in for real Zynq device secrets.

`KEY_CTRL` bits:

| Bit | Action |
| --- | --- |
| 0 | Load selected slot from `KEY` registers |
| 1 | Load selected slot from the simulated eFUSE root |
| 2 | Zeroize selected slot |
| 3 | Zeroize all slots |

### TRNG (`trng.sv`)

In synthesis the entropy source is four ring oscillators of different lengths, XORed and sampled by the 50 MHz clock. In simulation a zero-delay ring cannot oscillate, so the RTL uses an LFSR model instead.

Bits are shifted into a 32-bit word, mixed, and presented on `TRNG_DATA`. A simple health check flags a stuck bit if the raw sample stays constant for more than 1024 clocks. The `.xdc` file allows the intentional combinatorial loops in the oscillators.

### DMA (`axi_dma_master.sv`)

Simple 32-bit AXI4 master. It issues INCR bursts, moves up to 4 KB, and reports a bus error back to the job FSM.

## Block design

`vivado/create_project.tcl` rebuilds the Vivado project and the `system` block design:

| Cell | Role |
| --- | --- |
| `processing_system7_0` | Zynq PS7 with GP0 master, HP0 slave, fabric IRQ, UART1, 50 MHz `FCLK_CLK0` |
| `crypto_engine_0` | Custom crypto engine |
| `axi_ic_ctrl` | Connects PS GP0 to the engine AXI-Lite slave |
| `axi_ic_dma` | Connects the engine AXI master to PS HP0 / DDR |
| `proc_sys_reset_0` | Fabric reset from `FCLK_RESET0_N` |
| `const_zero` | Ties `tamper` low |

A saved copy of that design is in `vivado_proj/zynq_crypto_engine.srcs/sources_1/bd/system/system.bd`. The restore script recreates the design from the Tcl, so the `.bd` file is a reference snapshot of the intended connections and address map.

`vivado_proj/zynq_crypto_engine.xsa` is the exported hardware handoff, including the bitstream, for Vitis / standalone software builds.

## Software

The ARM side is a bare-metal driver plus a UART self-test.

| File | Role |
| --- | --- |
| `sw/crypto_engine.h` | Register offsets, opcodes, status bits, driver API |
| `sw/crypto_engine.c` | MMIO helpers and wrappers for AES-ECB, SHA-256, PKA MODMUL, TRNG, and key-slot load |
| `sw/main.c` | Demo that runs the driver tests and prints results |
| `sw/lscript.ld` | Linker script that places the ELF in PS DDR starting at `0x00100000` |

`crypto_read` / `crypto_write` are volatile 32-bit accesses at `base + offset`. `crypto_wait` polls `STATUS.DONE`, then clears the interrupt flags.

`main.c` checks:

- AES-128 ECB encrypt and decrypt against the FIPS-197 known-answer vectors
- SHA-256(`"abc"`)
- PKA `5 * 7 mod (2^255 + 19)` = 35
- one TRNG word

It prints `ALL DRIVER TESTS PASSED` on UART1 when every check succeeds.

The driver in this repository uses the PIO / buffer paths. DMA is implemented in hardware and can be started by setting `CTRL` bit 2 together with `SRC_ADDR`, `DST_ADDR`, and `LENGTH`.

## Register map

Base address: `0x43C00000`. All registers are 32-bit.

| Offset | Name | Access | Description |
| --- | --- | --- | --- |
| `0x000` | CTRL | RW | bit0 START, bit1 IRQ_EN, bit2 DMA_EN, bits[7:4] opcode |
| `0x004` | STATUS | R | bit0 BUSY, bit1 DONE, bit2 ERROR, bit3 TAG_OK, bit4 KEY_VALID, bit5 TRNG_VALID, bit6 TRNG_HEALTH |
| `0x008` | IRQ | W1C | write bit0 to clear DONE, bit1 to clear ERROR |
| `0x00C` | CONFIG | RW | AES mode / decrypt / key size / slot, or PKA opcode in bits[11:8] |
| `0x010` | KEY_SLOT | RW | key-store slot 0..7 |
| `0x014` | KEY_CTRL | W | load slot, load from simulated eFUSE, zeroize |
| `0x018` | LENGTH | RW | payload length in bytes, max 4096 |
| `0x01C` | SRC_ADDR | RW | DMA source address in DDR |
| `0x020` | DST_ADDR | RW | DMA destination address in DDR |
| `0x024` | AAD_LEN | RW | GCM AAD length; AAD sits in front of the payload |
| `0x028` | TRNG_DATA | R | latest 32-bit random word |
| `0x02C` | VERSION | R | `0x00010000` |
| `0x030` | ERROR | R | 1 length, 2 DMA, 3 PKA, 4 GCM tag, 5 bad opcode |
| `0x034` | BUF_INDEX | RW | byte index into the 4 KB input buffer |
| `0x038` | BUF_DATA | RW | buffer word; a write advances the index by 4 |
| `0x040` | IV0–IV3 | RW | 128-bit IV / counter |
| `0x050` | TAG0–TAG3 | RW | GCM tag |
| `0x060` | DIN0–DIN3 | RW | single-block PIO input |
| `0x070` | DOUT0–DOUT3 | R | single-block PIO output |
| `0x080` | KEY0–KEY7 | W | write-only key registers |
| `0x0A0` | DIGEST0–DIGEST7 | R | SHA-256 digest |
| `0x100` | PKA_A | RW | 256-bit operand A, 8 little-endian limbs |
| `0x120` | PKA_B | RW | operand B / exponent |
| `0x140` | PKA_N | RW | modulus; bit 255 must be set |
| `0x160` | PKA_R | R | result |

AES and SHA byte streams that travel through `DIN`, `DOUT`, `KEY`, `IV`, `TAG`, and `BUF_DATA` are packed little-endian: the first byte of a block is bits `[7:0]` of the first word.

## Simulation

Two testbenches are included.

`tb/tb_cores.sv` instantiates the primitive cores and checks:

- FIPS-197 AES-128 encrypt/decrypt
- FIPS-197 AES-256 encrypt
- SHA-256(`"abc"`) on a pre-padded block
- GHASH of zero
- PKA modular multiply and exponentiation

`tb/tb_crypto_engine.sv` drives the engine through AXI-Lite, models a small AXI memory for the DMA port, and checks version, AES-128 PIO, SHA-256, PKA, TRNG, and NIST AES-GCM test case 4.

On Vivado 2023.1, elaborate with `xelab -O0`. The default optimizer can crash on this design.

Example core simulation from the repository root, with Vivado 2023.1 on `PATH`:

```powershell
mkdir sim_cores -Force | Out-Null
cd sim_cores
xvlog --sv ..\rtl\crypto_pkg.sv ..\rtl\aes_pkg.sv ..\rtl\aes_core.sv ..\rtl\sha256_core.sv ..\rtl\ghash_core.sv ..\rtl\pka_core.sv ..\tb\tb_cores.sv
xelab tb_cores -s tb_cores_sim -O0
xsim tb_cores_sim -runall
```

Example engine simulation:

```powershell
mkdir sim_engine -Force | Out-Null
cd sim_engine
xvlog --sv ..\rtl\crypto_pkg.sv ..\rtl\aes_pkg.sv ..\rtl\aes_core.sv ..\rtl\sha256_core.sv ..\rtl\ghash_core.sv ..\rtl\pka_core.sv ..\rtl\async_ram_1kx32.sv ..\rtl\key_store.sv ..\rtl\trng.sv ..\rtl\axi_dma_master.sv ..\rtl\crypto_engine.sv ..\tb\tb_crypto_engine.sv
xelab tb_crypto_engine -s tb_crypto_engine_sim -O0
xsim tb_crypto_engine_sim -runall
```

## Restore the Vivado project

From the repository root:

```powershell
vivado -mode batch -source vivado\create_project.tcl
```

That script creates `vivado_proj\zynq_crypto_engine.xpr`, adds the RTL and constraints, rebuilds the block design, and sets `system_wrapper` as top. Open the project with:

```powershell
vivado vivado_proj\zynq_crypto_engine.xpr
```

Then run synthesis, implementation, and bitstream generation in Vivado. After a bitstream exists, export hardware with bitstream to refresh the XSA if you need a new software handoff.

To retarget another Zynq-7000 part:

```powershell
vivado -mode batch -source vivado\create_project.tcl -tclargs xc7z020clg400-1
```

Board presets are applied only for the default ZC702 flow.

## Repository contents

This repository keeps the minimum files needed to restore and understand the project:

```
.gitignore
README.md
rtl/                  SystemVerilog / Verilog sources
tb/                   core and engine testbenches
constraints/          TRNG loop constraints
vivado/create_project.tcl
sw/                   ARM driver, demo, linker script
vivado_proj/.../system.bd
vivado_proj/zynq_crypto_engine.xsa
```

Generated Vivado run products, simulation work libraries, and Vitis workspaces are left out of git. They are recreated by the restore script, Vivado, and the software tools.
