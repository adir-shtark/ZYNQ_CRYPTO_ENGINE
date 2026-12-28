# Crypto engine register map

Base address on the ZC702 design: `0x43C00000`.

| Offset | Name | Access | Description |
| --- | --- | --- | --- |
| `0x000` | CTRL | RW | bit0 START, bit1 IRQ_EN, bit2 DMA_EN, bits[7:4] opcode |
| `0x004` | STATUS | R | BUSY, DONE, ERROR, TAG_OK, KEY_VALID, TRNG_VALID, TRNG_HEALTH |
| `0x008` | IRQ | W1C | write bit0 to clear DONE, bit1 to clear ERROR |
| `0x00C` | CONFIG | RW | AES mode/decrypt/key size/slot, PKA opcode in bits[11:8] |
| `0x010` | KEY_SLOT | RW | key-store slot 0..7 |
| `0x014` | KEY_CTRL | W | load slot, load from simulated eFUSE, zeroize |
| `0x018` | LENGTH | RW | payload length in bytes, max 4096 |
| `0x01C` | SRC_ADDR | RW | DMA source in DDR |
| `0x020` | DST_ADDR | RW | DMA destination in DDR |
| `0x024` | AAD_LEN | RW | GCM AAD length; AAD is stored in front of the payload |
| `0x028` | TRNG_DATA | R | latest 32-bit random word |
| `0x02C` | VERSION | R | `0x00010000` |
| `0x030` | ERROR | R | 1 length, 2 DMA, 3 PKA, 4 GCM tag, 5 bad opcode |
| `0x034` | BUF_INDEX | RW | byte index into the 4 KB input buffer |
| `0x038` | BUF_DATA | RW | buffer word; write auto-increments index by 4 |
| `0x040` | IV0-3 | RW | 128-bit IV / counter, little-endian bytes |
| `0x050` | TAG0-3 | RW | GCM tag |
| `0x060` | DIN0-3 | RW | single-block PIO input |
| `0x070` | DOUT0-3 | R | single-block PIO output |
| `0x080` | KEY0-7 | W | write-only key registers |
| `0x0A0` | DIGEST0-7 | R | SHA-256 digest |
| `0x100` | PKA_A | RW | 256-bit operand, 8 little-endian limbs |
| `0x120` | PKA_B | RW | multiplier / exponent |
| `0x140` | PKA_N | RW | modulus, bit 255 must be set |
| `0x160` | PKA_R | R | result |

Opcodes: 0 AES, 1 SHA-256, 2 PKA, 3 TRNG, 4 key management.

AES CONFIG bits: `[1:0]` mode (0 ECB, 1 CBC, 2 CTR, 3 GCM), `[2]` decrypt, `[3]` AES-256, `[4]` use key slot.
