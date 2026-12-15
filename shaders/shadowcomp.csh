#version 430

#include "lib/rt_common.glsl"


layout(local_size_x = 256) in;
#include "lib/rt_workgroups.glsl"


#ifdef RTX_FEATURES
    layout(std430, binding = 1) restrict writeonly buffer SortKeys { uint keys[]; };
    layout(std430, binding = 2) restrict writeonly buffer SortVals { uint vals[]; };
#endif


uint spread6(in uint v) {
    v = (v | (v << 8u)) & 0x300Fu;
    v = (v | (v << 4u)) & 0x30C3u;
    v = (v | (v << 2u)) & 0x9249u;
    return v;
}

uint hashKey(in uint x) {
    x ^= x >> 16u;
    x *= 0x7FEB352Du;
    x ^= x >> 15u;
    x *= 0x846CA68Bu;
    return x ^ (x >> 16u);
}


void main() {
    uint i = gl_GlobalInvocationID.x;
    uint n = min(TriCounter.vertexCount >> 2u, uint(MAX_QUADS));
    if (i == 0u) TriCounter.quadCount = n;
    if (i >= n) return;

    ivec2 b = rtQuadTexel(i);
    uvec2 t0 = imageLoad(vertexPositions, b).xy;
    uvec2 t1 = imageLoad(vertexPositions, b + ivec2(1, 0)).xy;
    uvec2 t2 = imageLoad(vertexPositions, b + ivec2(0, 1)).xy;
    uvec2 t3 = imageLoad(vertexPositions, b + ivec2(1, 1)).xy;

    uint s0 = (t0.y >> 16u) & 0x3FFFu;
    uint s1 = (t1.y >> 16u) & 0x3FFFu;
    uint s2 = (t2.y >> 16u) & 0x3FFFu;
    uint s3 = (t3.y >> 16u) & 0x3FFFu;

    // Out of range or a half wrote
    bool bad = s0 >= RT_SECTION_COUNT || s0 != s1 || s0 != s2 || s0 != s3;

    vec3 c = 0.5 * (rtUnpackLocal(t0) + rtUnpackLocal(t2));
    uvec3 q = uvec3(clamp((c + 2.0) * (64.0 / 20.0), 0.0, 63.0));
    uint morton = spread6(q.x) | (spread6(q.y) << 1u) | (spread6(q.z) << 2u);

    uint key = bad? 0xFFFFFFFFu : ((s0 << 18u) | morton);
    keys[i] = key;
    vals[i] = i;
#ifdef BVH_REUSE
    if (!bad) {
        atomicAdd(TriCounter.sectionCount[s0], 1u);
        atomicXor(TriCounter.sectionHashes[s0], (morton ^ (morton >> 16u)) & 0xFFFFu);
        atomicAdd(TriCounter.sectionSortHashes[s0].x, hashKey(key));
        atomicXor(TriCounter.sectionSortHashes[s0].y, hashKey(key ^ 0x9E3779B9u));
    }
#endif
}