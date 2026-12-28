#ifndef CRYPTO_ENGINE_H
#define CRYPTO_ENGINE_H

#include <stdint.h>

#define CRYPTO_BASEADDR_DEFAULT  0x43C00000u

#define CRYPTO_CTRL        0x000
#define CRYPTO_STATUS      0x004
#define CRYPTO_IRQ         0x008
#define CRYPTO_CONFIG      0x00C
#define CRYPTO_KEY_SLOT    0x010
#define CRYPTO_KEY_CTRL    0x014
#define CRYPTO_LENGTH      0x018
#define CRYPTO_SRC_ADDR    0x01C
#define CRYPTO_DST_ADDR    0x020
#define CRYPTO_AAD_LEN     0x024
#define CRYPTO_TRNG_DATA   0x028
#define CRYPTO_VERSION     0x02C
#define CRYPTO_ERROR       0x030
#define CRYPTO_BUF_INDEX   0x034
#define CRYPTO_BUF_DATA    0x038
#define CRYPTO_IV0         0x040
#define CRYPTO_TAG0        0x050
#define CRYPTO_DIN0        0x060
#define CRYPTO_DOUT0       0x070
#define CRYPTO_KEY0        0x080
#define CRYPTO_DIGEST0     0x0A0
#define CRYPTO_PKA_A       0x100
#define CRYPTO_PKA_B       0x120
#define CRYPTO_PKA_N       0x140
#define CRYPTO_PKA_R       0x160

#define CRYPTO_OP_AES      0
#define CRYPTO_OP_SHA      1
#define CRYPTO_OP_PKA      2
#define CRYPTO_OP_TRNG     3
#define CRYPTO_OP_KEYMGMT  4

#define CRYPTO_AES_ECB     0
#define CRYPTO_AES_CBC     1
#define CRYPTO_AES_CTR     2
#define CRYPTO_AES_GCM     3

#define CRYPTO_PKA_MODMUL  0
#define CRYPTO_PKA_MODEXP  1
#define CRYPTO_PKA_MODADD  2
#define CRYPTO_PKA_MODINV  3

#define CRYPTO_STATUS_BUSY     (1u << 0)
#define CRYPTO_STATUS_DONE     (1u << 1)
#define CRYPTO_STATUS_ERROR    (1u << 2)
#define CRYPTO_STATUS_TAG_OK   (1u << 3)
#define CRYPTO_STATUS_KEY_OK   (1u << 4)

typedef struct {
    uintptr_t base;
} crypto_engine_t;

void crypto_init(crypto_engine_t *eng, uintptr_t base);
uint32_t crypto_read(crypto_engine_t *eng, uint32_t off);
void crypto_write(crypto_engine_t *eng, uint32_t off, uint32_t val);
int crypto_wait(crypto_engine_t *eng, uint32_t timeout);

int crypto_aes_ecb_block(crypto_engine_t *eng, int decrypt,
                         const uint8_t key[16], const uint8_t in[16], uint8_t out[16]);
int crypto_sha256(crypto_engine_t *eng, const uint8_t *msg, uint32_t len, uint8_t digest[32]);
int crypto_pka_modmul(crypto_engine_t *eng, const uint32_t a[8], const uint32_t b[8],
                      const uint32_t n[8], uint32_t r[8]);
int crypto_trng_u32(crypto_engine_t *eng, uint32_t *out);
int crypto_load_key_slot(crypto_engine_t *eng, uint32_t slot, const uint8_t *key, uint32_t key_len);

#endif
