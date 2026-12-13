#version 430

#include "lib/settings.glsl"
#ifdef RTX_FEATURES
    #include "lib/vertex_util.glsl"


    layout(local_size_x = 256) in;
    #include "lib/rt_workgroups.glsl"


    layout(std430, binding = 1) restrict readonly buffer SortKeys { uint keys[]; };


    void main() {
        uint i = gl_GlobalInvocationID.x;
        uint n = TriCounter.quadCount;
        if (i >= n) return;

        uint s = keys[i] >> 18u;
        if (s >= RT_SECTION_COUNT) return;

        if (i == 0u || (keys[i - 1u] >> 18u) != s) TriCounter.sectionRange[s].x = i;
        if (i + 1u == n || (keys[i + 1u] >> 18u) != s) {
            TriCounter.sectionRange[s].y = i + 1u;
            atomicOr(TriCounter.sectionOccupied[s >> 5u], 1u << (s & 31u));
        }
    }
#else
    void main() {}
#endif