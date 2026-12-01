#ifndef VPI_RNG_H
#define VPI_RNG_H

/* Gerador pseudoaleatório xorshift32 compartilhado pelos módulos VPI */

#define RNG_STREAMS 8

typedef struct { unsigned s; } rng_t;

static inline void rng_seed(rng_t *r, unsigned seed) {
    r->s = seed ? seed : 0x2545F491u;   /* semente 0 travaria o xorshift */
}

static inline unsigned rng_next(rng_t *r) {
    unsigned x = r->s;
    x ^= x << 13;
    x ^= x >> 17;
    x ^= x << 5;
    return r->s = x;
}

static inline int rng_range(rng_t *r, int lo, int hi) {
    if (hi <= lo) return lo;
    return lo + (int)(rng_next(r) % (unsigned)(hi - lo + 1));
}

#endif
