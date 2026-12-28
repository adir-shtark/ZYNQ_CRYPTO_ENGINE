#include "crypto_engine.h"
#include "xil_printf.h"
#include "xparameters.h"
#include <string.h>

#ifndef CRYPTO_ENGINE_BASE
#ifdef XPAR_CRYPTO_ENGINE_0_S_AXI_BASEADDR
#define CRYPTO_ENGINE_BASE XPAR_CRYPTO_ENGINE_0_S_AXI_BASEADDR
#elif defined(XPAR_CRYPTO_ENGINE_0_BASEADDR)
#define CRYPTO_ENGINE_BASE XPAR_CRYPTO_ENGINE_0_BASEADDR
#else
#define CRYPTO_ENGINE_BASE CRYPTO_BASEADDR_DEFAULT
#endif
#endif

static int expect_eq(const char *name, const uint8_t *got, const uint8_t *exp, int n)
{
    if (memcmp(got, exp, n) != 0) {
        xil_printf("FAIL %s\r\n", name);
        return 1;
    }
    xil_printf("PASS %s\r\n", name);
    return 0;
}

int main(void)
{
    crypto_engine_t eng;
    uint8_t out[32];
    uint32_t rnd = 0;
    uint32_t a[8] = {5, 0, 0, 0, 0, 0, 0, 0};
    uint32_t b[8] = {7, 0, 0, 0, 0, 0, 0, 0};
    uint32_t n[8] = {19, 0, 0, 0, 0, 0, 0, 0x80000000u};
    uint32_t r[8] = {0};
    int fails = 0;

    static const uint8_t aes_key[16] = {
        0x00,0x01,0x02,0x03,0x04,0x05,0x06,0x07,0x08,0x09,0x0a,0x0b,0x0c,0x0d,0x0e,0x0f
    };
    static const uint8_t aes_pt[16] = {
        0x00,0x11,0x22,0x33,0x44,0x55,0x66,0x77,0x88,0x99,0xaa,0xbb,0xcc,0xdd,0xee,0xff
    };
    static const uint8_t aes_ct[16] = {
        0x69,0xc4,0xe0,0xd8,0x6a,0x7b,0x04,0x30,0xd8,0xcd,0xb7,0x80,0x70,0xb4,0xc5,0x5a
    };
    static const uint8_t sha_exp[32] = {
        0xba,0x78,0x16,0xbf,0x8f,0x01,0xcf,0xea,0x41,0x41,0x40,0xde,0x5d,0xae,0x22,0x23,
        0xb0,0x03,0x61,0xa3,0x96,0x17,0x7a,0x9c,0xb4,0x10,0xff,0x61,0xf2,0x00,0x15,0xad
    };

    crypto_init(&eng, CRYPTO_ENGINE_BASE);
    xil_printf("Zynq crypto engine version %08x\r\n", crypto_read(&eng, CRYPTO_VERSION));

    fails += crypto_aes_ecb_block(&eng, 0, aes_key, aes_pt, out) != 0;
    fails += expect_eq("AES-128 ECB", out, aes_ct, 16);

    fails += crypto_aes_ecb_block(&eng, 1, aes_key, aes_ct, out) != 0;
    fails += expect_eq("AES-128 ECB decrypt", out, aes_pt, 16);

    fails += crypto_sha256(&eng, (const uint8_t *)"abc", 3, out) != 0;
    fails += expect_eq("SHA-256 abc", out, sha_exp, 32);

    fails += crypto_pka_modmul(&eng, a, b, n, r) != 0;
    if (r[0] != 35) {
        xil_printf("FAIL PKA modmul %u\r\n", r[0]);
        fails++;
    } else {
        xil_printf("PASS PKA modmul\r\n");
    }

    fails += crypto_trng_u32(&eng, &rnd) != 0;
    xil_printf("TRNG %08x\r\n", rnd);

    if (fails == 0)
        xil_printf("ALL DRIVER TESTS PASSED\r\n");
    else
        xil_printf("%d DRIVER TESTS FAILED\r\n", fails);
    return fails;
}
