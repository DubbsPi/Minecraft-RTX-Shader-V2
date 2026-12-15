#version 430

#include "lib/settings.glsl"
#ifdef RTX_FEATURES
    #include "lib/rt_common.glsl"
#endif


layout(local_size_x = 256) in;
#include "lib/rt_workgroups.glsl"


#ifdef RTX_FEATURES
#ifdef BVH_REUSE
    layout(std430, binding = 8) restrict readonly buffer SortKeys { uint keys[]; };
    #define VISIT_COUNT TriCounter.sortCacheRanks
#else
    layout(std430, binding = 1) restrict readonly buffer SortKeys { uint keys[]; };
    layout(std430, binding = 9) coherent buffer Visits { uint visitCount[]; };
    #define VISIT_COUNT visitCount
#endif
    layout(std430, binding = 4) restrict writeonly buffer Children { uvec2 childOf[]; };
    layout(std430, binding = 5) restrict writeonly buffer Parents { uint parentOf[]; };
#endif


int lo;
int hi;


int delta(in int i, in int j) {
    if (j < lo || j > hi) return -1;
    uint x = keys[i] ^ keys[j];
    return (x != 0u)? (31 - findMSB(x)) : (63 - findMSB(uint(i ^ j)));
}


void main() {
    #ifdef RTX_FEATURES
        int g = int(gl_GlobalInvocationID.x);
        if (g >= int(TriCounter.quadCount)) return;

        uint s = keys[g] >> 18u;
        if (s >= RT_SECTION_COUNT) return;

        uvec2 range = TriCounter.sectionRange[s];
        lo = int(range.x);
        hi = int(range.y) - 1;
        int n = hi - lo + 1;
        int self = g - lo;
        uint base = 2u * uint(lo);

        if (g < hi) VISIT_COUNT[uint(g)] = 0u;
        if (sectionCacheMatches(s)) return;

        if (self == 0) parentOf[base] = RT_NONE;
        if (g == hi) return;

        int d = (delta(g, g + 1) > delta(g, g - 1))? 1 : -1;
        int dmin = delta(g, g - d);

        int lmax = 2;
        while (delta(g, g + lmax * d) > dmin) lmax *= 2;

        int len = 0;
        for (int t = lmax / 2; t > 0; t /= 2) {
            if (delta(g, g + (len + t) * d) > dmin) len += t;
        }
        int j = g + len * d;

        int dnode = delta(g, j);
        int split = 0;
        int t = len;
        do {
            t = (t + 1) >> 1;
            if (delta(g, g + (split + t) * d) > dnode) split += t;
        } while (t > 1);
        int gamma = g + split * d + min(d, 0);

        uint L = (min(g, j) == gamma)?     uint(n - 1 + gamma - lo) : uint(gamma - lo);
        uint R = (max(g, j) == gamma + 1)? uint(n + gamma - lo)     : uint(gamma + 1 - lo);

        childOf[uint(g)] = uvec2(L, R);
        parentOf[base + L] = uint(self);
        parentOf[base + R] = uint(self);
    #endif
}