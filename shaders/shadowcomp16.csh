#version 430

#include "lib/settings.glsl"

#define RT_WIDE_WRITE
#include "lib/rt_common.glsl"


layout(local_size_x = 256) in;
#include "lib/rt_workgroups.glsl"


#if defined RTX_FEATURES && defined RT_BVH4

layout(std430, binding = 1) restrict readonly buffer SortKeys { uint keys[]; };
layout(std430, binding = 4) restrict readonly buffer Children { uvec2 childOf[]; };
layout(std430, binding = 5) restrict readonly buffer Parents { uint parentOf[]; };


void main() {
    uint g = gl_GlobalInvocationID.x;
    if (g >= TriCounter.quadCount) return;

    uint s = keys[g] >> 18u;
    if (s >= RT_SECTION_COUNT) return;

    uvec2 range = TriCounter.sectionRange[s];
    uint lo = range.x;
    uint n = range.y - range.x;
    if (g + 1u == range.y) return;
    uint self = g - lo;
    uint base = 2u * lo;

    // Even depth only
    uint cur = self;
    uint depth = 0u;
    for (int i = 0; i < 64; i++) {
        uint p = parentOf[base + cur];
        if (p == RT_NONE) break;
        depth++;
        cur = p;
    }
    if ((depth & 1u) != 0u) return;

    uint ent[4];
    int cnt = 0;
    uvec2 ch = childOf[lo + self];
    for (int a = 0; a < 2; a++) {
        uint c = (a == 0)? ch.x : ch.y;
        if (c >= n - 1u) {
            ent[cnt++] = c;
        } else {
            uvec2 gc = childOf[lo + c];
            ent[cnt++] = gc.x;
            ent[cnt++] = gc.y;
        }
    }

    uvec2 boxes[4];
    uint ptrs[4];
    for (int j = 0; j < 4; j++) {
        if (j < cnt) {
            uint e = ent[j];
            uvec4 nd = imageLoad(bvhNodes, rtNodeTexel(base + e));
            boxes[j] = nd.xy;
            if (e >= n - 1u) {
                ptrs[j] = nd.w;
            } else {
                uint childId = lo + e;
                ptrs[j] = childId;
                imageStore(bvhWide, rtNodeTexel(4u * childId + 3u), uvec4((g << 2u) | uint(j), 0u, 0u, 0u));
            }
        } else {
            boxes[j] = uvec2(rtPackBox(uvec3(1023u)), 0u);
            ptrs[j] = RT_NONE;
        }
    }

    uint nb = 4u * g;
    imageStore(bvhWide, rtNodeTexel(nb), uvec4(boxes[0], boxes[1]));
    imageStore(bvhWide, rtNodeTexel(nb + 1u), uvec4(boxes[2], boxes[3]));
    imageStore(bvhWide, rtNodeTexel(nb + 2u), uvec4(ptrs[0], ptrs[1], ptrs[2], ptrs[3]));
    if (self == 0u) imageStore(bvhWide, rtNodeTexel(nb + 3u), uvec4(RT_NONE, 0u, 0u, 0u));
}

#else
void main() {}
#endif