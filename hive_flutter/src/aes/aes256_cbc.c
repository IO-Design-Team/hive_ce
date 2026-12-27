#include <stddef.h>
#include <stdint.h>
#include <string.h>

#ifdef _WIN32
#define HIVE_EXPORT __declspec(dllexport)
#else
#define HIVE_EXPORT __attribute__((visibility("default")))
#endif

static const uint8_t SBOX[256] = {
  0x63,0x7c,0x77,0x7b,0xf2,0x6b,0x6f,0xc5,0x30,0x01,0x67,0x2b,0xfe,0xd7,0xab,0x76,
  0xca,0x82,0xc9,0x7d,0xfa,0x59,0x47,0xf0,0xad,0xd4,0xa2,0xaf,0x9c,0xa4,0x72,0xc0,
  0xb7,0xfd,0x93,0x26,0x36,0x3f,0xf7,0xcc,0x34,0xa5,0xe5,0xf1,0x71,0xd8,0x31,0x15,
  0x04,0xc7,0x23,0xc3,0x18,0x96,0x05,0x9a,0x07,0x12,0x80,0xe2,0xeb,0x27,0xb2,0x75,
  0x09,0x83,0x2c,0x1a,0x1b,0x6e,0x5a,0xa0,0x52,0x3b,0xd6,0xb3,0x29,0xe3,0x2f,0x84,
  0x53,0xd1,0x00,0xed,0x20,0xfc,0xb1,0x5b,0x6a,0xcb,0xbe,0x39,0x4a,0x4c,0x58,0xcf,
  0xd0,0xef,0xaa,0xfb,0x43,0x4d,0x33,0x85,0x45,0xf9,0x02,0x7f,0x50,0x3c,0x9f,0xa8,
  0x51,0xa3,0x40,0x8f,0x92,0x9d,0x38,0xf5,0xbc,0xb6,0xda,0x21,0x10,0xff,0xf3,0xd2,
  0xcd,0x0c,0x13,0xec,0x5f,0x97,0x44,0x17,0xc4,0xa7,0x7e,0x3d,0x64,0x5d,0x19,0x73,
  0x60,0x81,0x4f,0xdc,0x22,0x2a,0x90,0x88,0x46,0xee,0xb8,0x14,0xde,0x5e,0x0b,0xdb,
  0xe0,0x32,0x3a,0x0a,0x49,0x06,0x24,0x5c,0xc2,0xd3,0xac,0x62,0x91,0x95,0xe4,0x79,
  0xe7,0xc8,0x37,0x6d,0x8d,0xd5,0x4e,0xa9,0x6c,0x56,0xf4,0xea,0x65,0x7a,0xae,0x08,
  0xba,0x78,0x25,0x2e,0x1c,0xa6,0xb4,0xc6,0xe8,0xdd,0x74,0x1f,0x4b,0xbd,0x8b,0x8a,
  0x70,0x3e,0xb5,0x66,0x48,0x03,0xf6,0x0e,0x61,0x35,0x57,0xb9,0x86,0xc1,0x1d,0x9e,
  0xe1,0xf8,0x98,0x11,0x69,0xd9,0x8e,0x94,0x9b,0x1e,0x87,0xe9,0xce,0x55,0x28,0xdf,
  0x8c,0xa1,0x89,0x0d,0xbf,0xe6,0x42,0x68,0x41,0x99,0x2d,0x0f,0xb0,0x54,0xbb,0x16
};

static const uint8_t INV_SBOX[256] = {
  0x52,0x09,0x6a,0xd5,0x30,0x36,0xa5,0x38,0xbf,0x40,0xa3,0x9e,0x81,0xf3,0xd7,0xfb,
  0x7c,0xe3,0x39,0x82,0x9b,0x2f,0xff,0x87,0x34,0x8e,0x43,0x44,0xc4,0xde,0xe9,0xcb,
  0x54,0x7b,0x94,0x32,0xa6,0xc2,0x23,0x3d,0xee,0x4c,0x95,0x0b,0x42,0xfa,0xc3,0x4e,
  0x08,0x2e,0xa1,0x66,0x28,0xd9,0x24,0xb2,0x76,0x5b,0xa2,0x49,0x6d,0x8b,0xd1,0x25,
  0x72,0xf8,0xf6,0x64,0x86,0x68,0x98,0x16,0xd4,0xa4,0x5c,0xcc,0x5d,0x65,0xb6,0x92,
  0x6c,0x70,0x48,0x50,0xfd,0xed,0xb9,0xda,0x5e,0x15,0x46,0x57,0xa7,0x8d,0x9d,0x84,
  0x90,0xd8,0xab,0x00,0x8c,0xbc,0xd3,0x0a,0xf7,0xe4,0x58,0x05,0xb8,0xb3,0x45,0x06,
  0xd0,0x2c,0x1e,0x8f,0xca,0x3f,0x0f,0x02,0xc1,0xaf,0xbd,0x03,0x01,0x13,0x8a,0x6b,
  0x3a,0x91,0x11,0x41,0x4f,0x67,0xdc,0xea,0x97,0xf2,0xcf,0xce,0xf0,0xb4,0xe6,0x73,
  0x96,0xac,0x74,0x22,0xe7,0xad,0x35,0x85,0xe2,0xf9,0x37,0xe8,0x1c,0x75,0xdf,0x6e,
  0x47,0xf1,0x1a,0x71,0x1d,0x29,0xc5,0x89,0x6f,0xb7,0x62,0x0e,0xaa,0x18,0xbe,0x1b,
  0xfc,0x56,0x3e,0x4b,0xc6,0xd2,0x79,0x20,0x9a,0xdb,0xc0,0xfe,0x78,0xcd,0x5a,0xf4,
  0x1f,0xdd,0xa8,0x33,0x88,0x07,0xc7,0x31,0xb1,0x12,0x10,0x59,0x27,0x80,0xec,0x5f,
  0x60,0x51,0x7f,0xa9,0x19,0xb5,0x4a,0x0d,0x2d,0xe5,0x7a,0x9f,0x93,0xc9,0x9c,0xef,
  0xa0,0xe0,0x3b,0x4d,0xae,0x2a,0xf5,0xb0,0xc8,0xeb,0xbb,0x3c,0x83,0x53,0x99,0x61,
  0x17,0x2b,0x04,0x7e,0xba,0x77,0xd6,0x26,0xe1,0x69,0x14,0x63,0x55,0x21,0x0c,0x7d
};

#if defined(_WIN32)
#include <windows.h>
static INIT_ONCE tables_once = INIT_ONCE_STATIC_INIT;
#else
#include <pthread.h>
static pthread_once_t tables_once = PTHREAD_ONCE_INIT;
#endif

static uint32_t T0[256], T1[256], T2[256], T3[256];
static uint32_t D0[256], D1[256], D2[256], D3[256];

static inline uint8_t xtime(uint8_t x) {
  return (uint8_t)((x << 1) ^ ((x & 0x80) ? 0x1b : 0));
}

static inline uint8_t gmul(uint8_t a, uint8_t b) {
  uint8_t p = 0;
  for (int i = 0; i < 8; i++) {
    if (b & 1) p ^= a;
    a = xtime(a);
    b >>= 1;
  }
  return p;
}

static inline uint32_t load_le32(const uint8_t* p) {
  return ((uint32_t)p[0]) | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) |
         ((uint32_t)p[3] << 24);
}

static inline void store_le32(uint8_t* p, uint32_t v) {
  p[0] = (uint8_t)v;
  p[1] = (uint8_t)(v >> 8);
  p[2] = (uint8_t)(v >> 16);
  p[3] = (uint8_t)(v >> 24);
}

static inline uint32_t rotl32(uint32_t x, int n) {
  return (x << n) | (x >> (32 - n));
}

static void build_tables(void) {
  for (int i = 0; i < 256; i++) {
    uint8_t s = SBOX[i];
    uint8_t s2 = xtime(s);
    uint8_t s3 = (uint8_t)(s2 ^ s);
    uint32_t t = ((uint32_t)s2) | ((uint32_t)s << 8) | ((uint32_t)s << 16) |
                 ((uint32_t)s3 << 24);
    T0[i] = t;
    T1[i] = rotl32(t, 8);
    T2[i] = rotl32(t, 16);
    T3[i] = rotl32(t, 24);

    uint8_t si = INV_SBOX[i];
    uint32_t d = ((uint32_t)gmul(si, 0x0e)) | ((uint32_t)gmul(si, 0x09) << 8) |
                 ((uint32_t)gmul(si, 0x0d) << 16) |
                 ((uint32_t)gmul(si, 0x0b) << 24);
    D0[i] = d;
    D1[i] = rotl32(d, 8);
    D2[i] = rotl32(d, 16);
    D3[i] = rotl32(d, 24);
  }
}

#if defined(_WIN32)
static BOOL CALLBACK init_tables_win(PINIT_ONCE once, PVOID param, PVOID* ctx) {
  (void)once;
  (void)param;
  (void)ctx;
  build_tables();
  return TRUE;
}
static void init_tables(void) {
  InitOnceExecuteOnce(&tables_once, init_tables_win, NULL, NULL);
}
#else
static void init_tables(void) {
  pthread_once(&tables_once, build_tables);
}
#endif

static inline uint32_t sub_word(uint32_t x) {
  return ((uint32_t)SBOX[x & 0xff]) | ((uint32_t)SBOX[(x >> 8) & 0xff] << 8) |
         ((uint32_t)SBOX[(x >> 16) & 0xff] << 16) |
         ((uint32_t)SBOX[(x >> 24) & 0xff] << 24);
}

static void expand_key(const uint8_t key[32], uint32_t rk[60], int decrypt) {
  for (int i = 0; i < 8; i++) {
    rk[i] = load_le32(key + i * 4);
  }
  uint32_t rcon = 1;
  for (int i = 8; i < 60; i += 8) {
    uint32_t t = sub_word((rk[i - 1] >> 8) | (rk[i - 1] << 24)) ^ rcon;
    rcon <<= 1;
    rk[i] = rk[i - 8] ^ t;
    rk[i + 1] = rk[i - 7] ^ rk[i];
    rk[i + 2] = rk[i - 6] ^ rk[i + 1];
    rk[i + 3] = rk[i - 5] ^ rk[i + 2];
    if (i + 4 >= 60) break;
    rk[i + 4] = rk[i - 4] ^ sub_word(rk[i + 3]);
    rk[i + 5] = rk[i - 3] ^ rk[i + 4];
    rk[i + 6] = rk[i - 2] ^ rk[i + 5];
    rk[i + 7] = rk[i - 1] ^ rk[i + 6];
  }
  if (decrypt) {
    for (int i = 4; i < 56; i++) {
      uint32_t w = rk[i];
      rk[i] = D0[SBOX[w & 0xff]] ^ D1[SBOX[(w >> 8) & 0xff]] ^
              D2[SBOX[(w >> 16) & 0xff]] ^ D3[SBOX[(w >> 24) & 0xff]];
    }
  }
}

static inline void encrypt_block(const uint32_t rk[60], uint32_t* c0,
                                 uint32_t* c1, uint32_t* c2, uint32_t* c3) {
  uint32_t s0 = *c0 ^ rk[0];
  uint32_t s1 = *c1 ^ rk[1];
  uint32_t s2 = *c2 ^ rk[2];
  uint32_t s3 = *c3 ^ rk[3];
  uint32_t t0, t1, t2, t3;

  for (int r = 4; r < 52; r += 8) {
    t0 = T0[s0 & 0xff] ^ T1[(s1 >> 8) & 0xff] ^ T2[(s2 >> 16) & 0xff] ^
         T3[(s3 >> 24) & 0xff] ^ rk[r];
    t1 = T0[s1 & 0xff] ^ T1[(s2 >> 8) & 0xff] ^ T2[(s3 >> 16) & 0xff] ^
         T3[(s0 >> 24) & 0xff] ^ rk[r + 1];
    t2 = T0[s2 & 0xff] ^ T1[(s3 >> 8) & 0xff] ^ T2[(s0 >> 16) & 0xff] ^
         T3[(s1 >> 24) & 0xff] ^ rk[r + 2];
    t3 = T0[s3 & 0xff] ^ T1[(s0 >> 8) & 0xff] ^ T2[(s1 >> 16) & 0xff] ^
         T3[(s2 >> 24) & 0xff] ^ rk[r + 3];

    s0 = T0[t0 & 0xff] ^ T1[(t1 >> 8) & 0xff] ^ T2[(t2 >> 16) & 0xff] ^
         T3[(t3 >> 24) & 0xff] ^ rk[r + 4];
    s1 = T0[t1 & 0xff] ^ T1[(t2 >> 8) & 0xff] ^ T2[(t3 >> 16) & 0xff] ^
         T3[(t0 >> 24) & 0xff] ^ rk[r + 5];
    s2 = T0[t2 & 0xff] ^ T1[(t3 >> 8) & 0xff] ^ T2[(t0 >> 16) & 0xff] ^
         T3[(t1 >> 24) & 0xff] ^ rk[r + 6];
    s3 = T0[t3 & 0xff] ^ T1[(t0 >> 8) & 0xff] ^ T2[(t1 >> 16) & 0xff] ^
         T3[(t2 >> 24) & 0xff] ^ rk[r + 7];
  }

  t0 = T0[s0 & 0xff] ^ T1[(s1 >> 8) & 0xff] ^ T2[(s2 >> 16) & 0xff] ^
       T3[(s3 >> 24) & 0xff] ^ rk[52];
  t1 = T0[s1 & 0xff] ^ T1[(s2 >> 8) & 0xff] ^ T2[(s3 >> 16) & 0xff] ^
       T3[(s0 >> 24) & 0xff] ^ rk[53];
  t2 = T0[s2 & 0xff] ^ T1[(s3 >> 8) & 0xff] ^ T2[(s0 >> 16) & 0xff] ^
       T3[(s1 >> 24) & 0xff] ^ rk[54];
  t3 = T0[s3 & 0xff] ^ T1[(s0 >> 8) & 0xff] ^ T2[(s1 >> 16) & 0xff] ^
       T3[(s2 >> 24) & 0xff] ^ rk[55];

  *c0 = ((uint32_t)SBOX[t0 & 0xff]) ^ ((uint32_t)SBOX[(t1 >> 8) & 0xff] << 8) ^
        ((uint32_t)SBOX[(t2 >> 16) & 0xff] << 16) ^
        ((uint32_t)SBOX[(t3 >> 24) & 0xff] << 24) ^ rk[56];
  *c1 = ((uint32_t)SBOX[t1 & 0xff]) ^ ((uint32_t)SBOX[(t2 >> 8) & 0xff] << 8) ^
        ((uint32_t)SBOX[(t3 >> 16) & 0xff] << 16) ^
        ((uint32_t)SBOX[(t0 >> 24) & 0xff] << 24) ^ rk[57];
  *c2 = ((uint32_t)SBOX[t2 & 0xff]) ^ ((uint32_t)SBOX[(t3 >> 8) & 0xff] << 8) ^
        ((uint32_t)SBOX[(t0 >> 16) & 0xff] << 16) ^
        ((uint32_t)SBOX[(t1 >> 24) & 0xff] << 24) ^ rk[58];
  *c3 = ((uint32_t)SBOX[t3 & 0xff]) ^ ((uint32_t)SBOX[(t0 >> 8) & 0xff] << 8) ^
        ((uint32_t)SBOX[(t1 >> 16) & 0xff] << 16) ^
        ((uint32_t)SBOX[(t2 >> 24) & 0xff] << 24) ^ rk[59];
}

static inline void decrypt_block(const uint32_t rk[60], uint32_t* c0,
                                 uint32_t* c1, uint32_t* c2, uint32_t* c3) {
  uint32_t s0 = *c0 ^ rk[56];
  uint32_t s1 = *c1 ^ rk[57];
  uint32_t s2 = *c2 ^ rk[58];
  uint32_t s3 = *c3 ^ rk[59];
  uint32_t t0, t1, t2, t3;

  for (int r = 52; r > 4; r -= 8) {
    t0 = D0[s0 & 0xff] ^ D1[(s3 >> 8) & 0xff] ^ D2[(s2 >> 16) & 0xff] ^
         D3[(s1 >> 24) & 0xff] ^ rk[r];
    t1 = D0[s1 & 0xff] ^ D1[(s0 >> 8) & 0xff] ^ D2[(s3 >> 16) & 0xff] ^
         D3[(s2 >> 24) & 0xff] ^ rk[r + 1];
    t2 = D0[s2 & 0xff] ^ D1[(s1 >> 8) & 0xff] ^ D2[(s0 >> 16) & 0xff] ^
         D3[(s3 >> 24) & 0xff] ^ rk[r + 2];
    t3 = D0[s3 & 0xff] ^ D1[(s2 >> 8) & 0xff] ^ D2[(s1 >> 16) & 0xff] ^
         D3[(s0 >> 24) & 0xff] ^ rk[r + 3];

    s0 = D0[t0 & 0xff] ^ D1[(t3 >> 8) & 0xff] ^ D2[(t2 >> 16) & 0xff] ^
         D3[(t1 >> 24) & 0xff] ^ rk[r - 4];
    s1 = D0[t1 & 0xff] ^ D1[(t0 >> 8) & 0xff] ^ D2[(t3 >> 16) & 0xff] ^
         D3[(t2 >> 24) & 0xff] ^ rk[r - 3];
    s2 = D0[t2 & 0xff] ^ D1[(t1 >> 8) & 0xff] ^ D2[(t0 >> 16) & 0xff] ^
         D3[(t3 >> 24) & 0xff] ^ rk[r - 2];
    s3 = D0[t3 & 0xff] ^ D1[(t2 >> 8) & 0xff] ^ D2[(t1 >> 16) & 0xff] ^
         D3[(t0 >> 24) & 0xff] ^ rk[r - 1];
  }

  t0 = D0[s0 & 0xff] ^ D1[(s3 >> 8) & 0xff] ^ D2[(s2 >> 16) & 0xff] ^
       D3[(s1 >> 24) & 0xff] ^ rk[4];
  t1 = D0[s1 & 0xff] ^ D1[(s0 >> 8) & 0xff] ^ D2[(s3 >> 16) & 0xff] ^
       D3[(s2 >> 24) & 0xff] ^ rk[5];
  t2 = D0[s2 & 0xff] ^ D1[(s1 >> 8) & 0xff] ^ D2[(s0 >> 16) & 0xff] ^
       D3[(s3 >> 24) & 0xff] ^ rk[6];
  t3 = D0[s3 & 0xff] ^ D1[(s2 >> 8) & 0xff] ^ D2[(s1 >> 16) & 0xff] ^
       D3[(s0 >> 24) & 0xff] ^ rk[7];

  *c0 = ((uint32_t)INV_SBOX[t0 & 0xff]) ^
        ((uint32_t)INV_SBOX[(t3 >> 8) & 0xff] << 8) ^
        ((uint32_t)INV_SBOX[(t2 >> 16) & 0xff] << 16) ^
        ((uint32_t)INV_SBOX[(t1 >> 24) & 0xff] << 24) ^ rk[0];
  *c1 = ((uint32_t)INV_SBOX[t1 & 0xff]) ^
        ((uint32_t)INV_SBOX[(t0 >> 8) & 0xff] << 8) ^
        ((uint32_t)INV_SBOX[(t3 >> 16) & 0xff] << 16) ^
        ((uint32_t)INV_SBOX[(t2 >> 24) & 0xff] << 24) ^ rk[1];
  *c2 = ((uint32_t)INV_SBOX[t2 & 0xff]) ^
        ((uint32_t)INV_SBOX[(t1 >> 8) & 0xff] << 8) ^
        ((uint32_t)INV_SBOX[(t0 >> 16) & 0xff] << 16) ^
        ((uint32_t)INV_SBOX[(t3 >> 24) & 0xff] << 24) ^ rk[2];
  *c3 = ((uint32_t)INV_SBOX[t3 & 0xff]) ^
        ((uint32_t)INV_SBOX[(t2 >> 8) & 0xff] << 8) ^
        ((uint32_t)INV_SBOX[(t1 >> 16) & 0xff] << 16) ^
        ((uint32_t)INV_SBOX[(t0 >> 24) & 0xff] << 24) ^ rk[3];
}

HIVE_EXPORT int32_t hive_aes256_cbc_crypt(
    int32_t encrypt,
    const uint8_t* key,
    const uint8_t* iv,
    const uint8_t* inp,
    size_t inp_len,
    uint8_t* out,
    size_t out_avail,
    uint64_t* out_len) {
  init_tables();

  uint32_t rk[60];
  if (encrypt) {
    size_t full_blocks = inp_len / 16;
    size_t rem = inp_len % 16;
    size_t total = (full_blocks + 1) * 16;
    if (out_avail < total) return -1;

    expand_key(key, rk, 0);
    uint32_t c0 = load_le32(iv);
    uint32_t c1 = load_le32(iv + 4);
    uint32_t c2 = load_le32(iv + 8);
    uint32_t c3 = load_le32(iv + 12);

    size_t off = 0;
    for (size_t b = 0; b < full_blocks; b++, off += 16) {
      c0 ^= load_le32(inp + off);
      c1 ^= load_le32(inp + off + 4);
      c2 ^= load_le32(inp + off + 8);
      c3 ^= load_le32(inp + off + 12);
      encrypt_block(rk, &c0, &c1, &c2, &c3);
      store_le32(out + off, c0);
      store_le32(out + off + 4, c1);
      store_le32(out + off + 8, c2);
      store_le32(out + off + 12, c3);
    }

    uint8_t last[16];
    if (rem > 0) memcpy(last, inp + off, rem);
    memset(last + rem, (int)(16 - rem), 16 - rem);
    c0 ^= load_le32(last);
    c1 ^= load_le32(last + 4);
    c2 ^= load_le32(last + 8);
    c3 ^= load_le32(last + 12);
    encrypt_block(rk, &c0, &c1, &c2, &c3);
    store_le32(out + off, c0);
    store_le32(out + off + 4, c1);
    store_le32(out + off + 8, c2);
    store_le32(out + off + 12, c3);

    *out_len = (uint64_t)total;
    return 0;
  } else {
    if (inp_len < 16 || (inp_len & 15) != 0) return -2;

    expand_key(key, rk, 1);
    uint32_t prev0 = load_le32(iv);
    uint32_t prev1 = load_le32(iv + 4);
    uint32_t prev2 = load_le32(iv + 8);
    uint32_t prev3 = load_le32(iv + 12);

    size_t blocks = inp_len / 16;
    size_t off = 0;
    for (size_t b = 0; b + 1 < blocks; b++, off += 16) {
      if (out_avail < off + 16) return -1;
      uint32_t in0 = load_le32(inp + off);
      uint32_t in1 = load_le32(inp + off + 4);
      uint32_t in2 = load_le32(inp + off + 8);
      uint32_t in3 = load_le32(inp + off + 12);
      uint32_t c0 = in0, c1 = in1, c2 = in2, c3 = in3;
      decrypt_block(rk, &c0, &c1, &c2, &c3);
      store_le32(out + off, c0 ^ prev0);
      store_le32(out + off + 4, c1 ^ prev1);
      store_le32(out + off + 8, c2 ^ prev2);
      store_le32(out + off + 12, c3 ^ prev3);
      prev0 = in0;
      prev1 = in1;
      prev2 = in2;
      prev3 = in3;
    }

    uint32_t c0 = load_le32(inp + off);
    uint32_t c1 = load_le32(inp + off + 4);
    uint32_t c2 = load_le32(inp + off + 8);
    uint32_t c3 = load_le32(inp + off + 12);
    decrypt_block(rk, &c0, &c1, &c2, &c3);
    uint8_t last[16];
    store_le32(last, c0 ^ prev0);
    store_le32(last + 4, c1 ^ prev1);
    store_le32(last + 8, c2 ^ prev2);
    store_le32(last + 12, c3 ^ prev3);

    uint8_t pad = last[15];
    if (pad == 0 || pad > 16) return -3;
    for (uint8_t i = 1; i < pad; i++) {
      if (last[15 - i] != pad) return -3;
    }
    size_t tail = 16 - pad;
    if (out_avail < off + tail) return -1;
    if (tail > 0) memcpy(out + off, last, tail);
    *out_len = (uint64_t)(off + tail);
    return 0;
  }
}
