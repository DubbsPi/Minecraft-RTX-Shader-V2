#version 430

#include "lib/settings.glsl"
#ifdef RTX_FEATURES
    #define RT_NODES_WRITE
    #include "lib/rt_common.glsl"
    #include "lib/vertex_util.glsl"
#endif


layout(local_size_x = 256) in;
#include "lib/rt_workgroups.glsl"


#ifdef RTX_FEATURES
#ifdef BVH_REUSE
layout(std430, binding = 8) restrict readonly buffer SortKeys { uint keys[]; };
layout(std430, binding = 9) restrict readonly buffer SortVals { uint vals[]; };
#define VISIT_COUNT TriCounter.sortCacheRanks
#else
layout(std430, binding = 1) restrict readonly buffer SortKeys { uint keys[]; };
layout(std430, binding = 2) restrict readonly buffer SortVals { uint vals[]; };
layout(std430, binding = 9) coherent buffer Visits { uint visitCount[]; };
#define VISIT_COUNT visitCount
#endif
layout(std430, binding = 4) restrict readonly buffer Children { uvec2 childOf[]; };
layout(std430, binding = 5) restrict readonly buffer Parents { uint parentOf[]; };


uint lo;
uint base;


uint computeSkip(uint local) {
    uint cur = local;
    for (int i = 0; i < 64; i++) {
        uint p = parentOf[base + cur];
        if (p == RT_NONE) return RT_NONE;
        uvec2 ch = childOf[lo + p];
        if (ch.x == cur) return base + ch.y;
        cur = p;
    }
    return RT_NONE;
}


void main() {
    uint g = gl_GlobalInvocationID.x;
#ifdef BVH_REUSE
    if (g < RT_SECTION_COUNT) TriCounter.sectionSortRange[g] = TriCounter.sectionRange[g];
    if (g == 0u) TriCounter.sortCacheBank ^= 1u;
#endif
    if (g >= TriCounter.quadCount) return;

    uint s = keys[g] >> 18u;
    if (s >= RT_SECTION_COUNT) return;

    uvec2 range = TriCounter.sectionRange[s];
    lo = range.x;
    uint n = range.y - range.x;
    base = 2u * lo;

    uint quad = vals[g];
    uint leaf = (n - 1u) + (g - lo);

    // Leaf box from the quad
    ivec2 qb = rtQuadTexel(quad);
    vec3 p0 = rtUnpackLocal(imageLoad(vertexPositions, qb).xy);
    vec3 p1 = rtUnpackLocal(imageLoad(vertexPositions, qb + ivec2(1, 0)).xy);
    vec3 p2 = rtUnpackLocal(imageLoad(vertexPositions, qb + ivec2(0, 1)).xy);
    vec3 p3 = rtUnpackLocal(imageLoad(vertexPositions, qb + ivec2(1, 1)).xy);
    vec3 mn = min(min(p0, p1), min(p2, p3)) - 0.002;
    vec3 mx = max(max(p0, p1), max(p2, p3)) + 0.002;

    imageStore(
        bvhNodes, rtNodeTexel(base + leaf),
        uvec4(rtPackBox(rtQuantize(mn)), rtPackBox(rtQuantize(mx)), computeSkip(leaf), RT_LEAF_BIT | quad)
    );

    uint cur = leaf;
    for (int i = 0; i < 64; i++) {
        uint p = parentOf[base + cur];
        if (p == RT_NONE) break;

        memoryBarrier();
        uint old = atomicAdd(VISIT_COUNT[lo + p], 1u);
        if (old == 0u) break;

        uvec2 ch = childOf[lo + p];
        uvec4 a = imageLoad(bvhNodes, rtNodeTexel(base + ch.x));
        uvec4 b = imageLoad(bvhNodes, rtNodeTexel(base + ch.y));
        uvec3 qmin = min(rtUnpackBox(a.x), rtUnpackBox(b.x));
        uvec3 qmax = max(rtUnpackBox(a.y), rtUnpackBox(b.y));

        imageStore(bvhNodes, rtNodeTexel(base + p), uvec4(rtPackBox(qmin), rtPackBox(qmax), computeSkip(p), base + ch.x));
        cur = p;
    }

    if (sectionCacheMatches(s)) return;
    if (g + 1u == range.y) TriCounter.sectionBvhRange[s] = range;
}
#else
void main() {}
#endif