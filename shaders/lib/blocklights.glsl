#ifndef INCLUDE_BLOCK_LOOKUP_TABLES
#define INCLUDE_BLOCK_LOOKUP_TABLES


#include "random.glsl"


#define EMIT_ID_BASE 10032
#define EMIT_COUNT 32

#define MAX_LIGHTS 8192
#define TABLE_SIZE 16384

#define K 16
#define CELL_SIZE 8.0
#define CELLS 32
#define CELL_TOTAL (CELLS * CELLS * CELLS)


const float oneOverFifteen = 1.0 / 15.0;


// Hue, power
const vec4 EMIT_COL[EMIT_COUNT] = vec4[](
    vec4(0.85, 0.95, 1, 1.0),  // 10032 sea lantern
    vec4(0.95, 0.9, 1, 0.7),   // 10033 end rod
    vec4(0.7, 0.9, 0.8, 0.3),  // 10034 glow lichen
    vec4(1, 0.78, 0.4, 1.0),   // 10035 strong golden (glowstone, lantern, lamp)
    vec4(1, 0.62, 0.25, 0.8),  // 10036 medium golden (torch, campfire, furnaces)
    vec4(1, 0.7, 0.3, 0.3),    // 10037 cave vine berries
    vec4(1, 0.12, 0.08, 0.4),  // 10038 redstone components
    vec4(1, 0.4, 0.08, 1.0),   // 10039 lava
    vec4(1, 0.5, 0.15, 0.8),   // 10040 fire, magma, shroomlight
    vec4(1, 0.7, 0.3, 0.3),    // 10041 brewing stand
    vec4(1, 0.6, 0.2, 1.0),    // 10042 jack o lantern
    vec4(0.25, 0.7, 1, 0.9),   // 10043 soul lights
    vec4(0.8, 0.95, 1, 1.0),   // 10044 beacon
    vec4(0.3, 0.9, 0.7, 0.3),  // 10045 end portal frame (with eye)
    vec4(0.1, 0.6, 0.7, 0.3),  // 10046 sculk
    vec4(0.8, 0.25, 0.9, 0.6), // 10047 pink glow (spawner, crying obsidian)
    vec4(0.4, 1, 0.7, 0.6),    // 10048 sea pickle
    vec4(0.7, 0.3, 0.6, 0.3),  // 10049 nether fungi
    vec4(1, 0.65, 0.3, 0.5),   // 10050 candles
    vec4(1, 0.75, 0.25, 1.0),  // 10051 ochre froglight
    vec4(0.5, 1, 0.4, 1.0),    // 10052 verdant froglight
    vec4(0.95, 0.6, 1, 1.0),   // 10053 pearlescent froglight
    vec4(0.45, 0.6, 1, 0.5),   // 10054 enchanting table
    vec4(0.65, 0.4, 1, 0.5),   // 10055 amethyst
    vec4(0.2, 0.7, 1, 0.3),    // 10056 calibrated sculk sensor
    vec4(0.3, 0.9, 1, 0.6),    // 10057 active sculk sensor
    vec4(1, 0.1, 0.05, 0.6),   // 10058 redstone block
    vec4(1, 0.45, 0.15, 0.5),  // 10059 open eyeblossom
    vec4(0.3, 1, 0.65, 0.9),   // 10060 copper torch/lanterns
    vec4(1, 0.8, 0.55, 0.8),   // 10061 copper bulbs
    vec4(0.6, 0.2, 1, 0.7),    // 10062 nether portal
    vec4(0.2, 0.8, 0.8, 0.5)   // 10063 end portal/gateway
);


const float EMIT_LEVEL[EMIT_COUNT] = float[](
    15, 14, 7, 15, 14, 8, 7, 15,
    12, 3, 15, 1, 15, 3, 4, 1,
    8, 4, 9, 15, 15, 15, 7, 6,
    3, 5, 8, 5, 14, 11, 11, 8
);

const float EMIT_SIZE[EMIT_COUNT] = float[](
    0.5, 0.25, 0.3, 0.5, 0.1, 0.3, 0.2, 0.5,
    0.4, 0.2, 0.5, 0.2, 0.5, 0.2, 0.4, 0.4,
    0.2, 0.2, 0.15, 0.5, 0.5, 0.5, 0.4, 0.3,
    0.4, 0.4, 0.5, 0.2, 0.15, 0.3, 0.5, 0.5
);


struct LightData {
    vec4 posLevel;
    vec4 colSize;
};

struct LightPick {
    vec3 total;
    float wSum;
    vec3 pos;
    float size;
};


// 4 + 16384 * 4 + 16384 * 8 + 32768 * 4 + 524288 * 4 + 8192 * 32
layout(std430, binding = 3) buffer LightBuf {
    uint lightCount;
    uint table[TABLE_SIZE];
    uvec2 lights[MAX_LIGHTS];

    uint cellCount[CELL_TOTAL];
    uint cellLights[CELL_TOTAL * K];
    LightData resolved[MAX_LIGHTS];
} Lights;


void registerEmitter(in ivec3 bp, in uint id) {
    uint key = (uint(bp.x) & 1023u) | ((uint(bp.y) & 1023u) << 10) | ((uint(bp.z) & 1023u) << 20) | (1u << 30);
    uint h = hash(key) & (EMIT_COUNT - 1u);

    for (int i = 0; i < 16; ++i) {
        uint cur = Lights.table[h];
        if (cur == key) return;
        if (cur == 0u) {
            uint old = atomicCompSwap(Lights.table[h], 0u, key);
            if (old == 0u) {
                uint idx = atomicAdd(Lights.lightCount, 1u);
                if (idx < MAX_LIGHTS) Lights.lights[idx] = uvec2(key, id);
                return;
            }
            if (old == key) return;
        }
        h = (h + 1u) & (EMIT_COUNT - 1u);
    }
}


uint cellIndex(ivec3 c) {
    c &= (CELLS - 1);
    return uint(c.x + c.y * CELLS + c.z * CELLS * CELLS);
}

void considerLight(inout LightPick s, inout uint rng, in vec3 pos, in float size, in vec3 col, in float level, in vec3 feetPos, in vec3 worldN) {
    vec3 tl = pos - feetPos;
    float d = max(length(tl), 1e-3);
    float ndl = dot(tl / d, worldN);
    if (d >= level || ndl <= 0.0) return;

    float a = clamp((level - d) * oneOverFifteen, 0.0, 1.0);
    a = a * a * a * 2.0;
    vec3 c = col * (a * ndl);
    float w = luma(c);

    s.total += c;
    s.wSum  += w;
    if (rand(rng) * s.wSum < w) {
        s.pos = pos;
        s.size = size;
    }
}


#endif