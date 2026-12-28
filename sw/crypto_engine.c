#include "crypto_engine.h"
#include <string.h>

static uint32_t load_le32(const uint8_t *p)
{
    return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}

static void store_le32(uint8_t *p, uint32_t v)
{
    p[0] = (uint8_t)v;
    p[1] = (uint8_t)(v >> 8);
    p[2] = (uint8_t)(v >> 16);
    p[3] = (uint8_t)(v >> 24);
}

void crypto_init(crypto_engine_t *eng, uintptr_t base)
{
    eng->base = base;
}

uint32_t crypto_read(crypto_engine_t *eng, uint32_t off)
{
    return *(volatile uint32_t *)(eng->base + off);
}

void crypto_write(crypto_engine_t *eng, uint32_t off, uint32_t val)
{
    *(volatile uint32_t *)(eng->base + off) = val;
}

int crypto_wait(crypto_engine_t *eng, uint32_t timeout)
{
    while (timeout--) {
        uint32_t st = crypto_read(eng, CRYPTO_STATUS);
        if (st & CRYPTO_STATUS_DONE) {
            crypto_write(eng, CRYPTO_IRQ, 0x3);
            return (st & CRYPTO_STATUS_ERROR) ? -1 : 0;
        }
    }
    return -2;
}

static void crypto_start(crypto_engine_t *eng, uint32_t op, int dma)
{
    uint32_t ctrl = 1u | ((op & 0xFu) << 4) | (dma ? 4u : 0u);
    crypto_write(eng, CRYPTO_CTRL, ctrl);
}

int crypto_aes_ecb_block(crypto_engine_t *eng, int decrypt,
                         const uint8_t key[16], const uint8_t in[16], uint8_t out[16])
{
    int i;
    for (i = 0; i < 4; i++) {
        crypto_write(eng, CRYPTO_KEY0 + 4u * i, load_le32(key + 4 * i));
        crypto_write(eng, CRYPTO_DIN0 + 4u * i, load_le32(in + 4 * i));
    }
    crypto_write(eng, CRYPTO_CONFIG, decrypt ? 0x4u : 0x0u);
    crypto_write(eng, CRYPTO_LENGTH, 16);
    crypto_write(eng, CRYPTO_AAD_LEN, 0);
    crypto_start(eng, CRYPTO_OP_AES, 0);
    if (crypto_wait(eng, 1000000u) != 0)
        return -1;
    for (i = 0; i < 4; i++)
        store_le32(out + 4 * i, crypto_read(eng, CRYPTO_DOUT0 + 4u * i));
    return 0;
}

int crypto_sha256(crypto_engine_t *eng, const uint8_t *msg, uint32_t len, uint8_t digest[32])
{
    uint32_t i;
    crypto_write(eng, CRYPTO_BUF_INDEX, 0);
    for (i = 0; i < len; i += 4) {
        uint8_t tmp[4] = {0, 0, 0, 0};
        uint32_t n = (len - i) > 4 ? 4 : (len - i);
        memcpy(tmp, msg + i, n);
        crypto_write(eng, CRYPTO_BUF_DATA, load_le32(tmp));
    }
    crypto_write(eng, CRYPTO_LENGTH, len);
    crypto_start(eng, CRYPTO_OP_SHA, 0);
    if (crypto_wait(eng, 1000000u) != 0)
        return -1;
    for (i = 0; i < 8; i++)
        store_le32(digest + 4 * i, crypto_read(eng, CRYPTO_DIGEST0 + 4u * i));
    return 0;
}

int crypto_pka_modmul(crypto_engine_t *eng, const uint32_t a[8], const uint32_t b[8],
                      const uint32_t n[8], uint32_t r[8])
{
    int i;
    for (i = 0; i < 8; i++) {
        crypto_write(eng, CRYPTO_PKA_A + 4u * i, a[i]);
        crypto_write(eng, CRYPTO_PKA_B + 4u * i, b[i]);
        crypto_write(eng, CRYPTO_PKA_N + 4u * i, n[i]);
    }
    crypto_write(eng, CRYPTO_CONFIG, CRYPTO_PKA_MODMUL << 8);
    crypto_start(eng, CRYPTO_OP_PKA, 0);
    if (crypto_wait(eng, 10000000u) != 0)
        return -1;
    for (i = 0; i < 8; i++)
        r[i] = crypto_read(eng, CRYPTO_PKA_R + 4u * i);
    return 0;
}

int crypto_trng_u32(crypto_engine_t *eng, uint32_t *out)
{
    crypto_start(eng, CRYPTO_OP_TRNG, 0);
    if (crypto_wait(eng, 1000000u) != 0)
        return -1;
    *out = crypto_read(eng, CRYPTO_TRNG_DATA);
    return 0;
}

int crypto_load_key_slot(crypto_engine_t *eng, uint32_t slot, const uint8_t *key, uint32_t key_len)
{
    uint32_t i;
    uint8_t tmp[32];
    memset(tmp, 0, sizeof(tmp));
    memcpy(tmp, key, key_len);
    for (i = 0; i < 8; i++)
        crypto_write(eng, CRYPTO_KEY0 + 4u * i, load_le32(tmp + 4 * i));
    crypto_write(eng, CRYPTO_KEY_SLOT, slot);
    crypto_write(eng, CRYPTO_KEY_CTRL, 0x1); /* load slot from KEY registers */
    return 0;
}
