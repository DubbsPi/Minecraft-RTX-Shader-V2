#version 430

#include "lib/settings.glsl"
#ifdef RTX_FEATURES
    #include "lib/vertex_util.glsl"
#endif


layout(local_size_x = 256) in;
const ivec3 workGroups = ivec3(59, 1, 1);


void main() {
    #ifdef RTX_FEATURES
        uint i = gl_GlobalInvocationID.x;
        if (i == 0u) {
            TriCounter.quadCount = 0u;
            TriCounter.vertexCount = 0u;
            TriCounter.frameVertexCount = 0u;
            TriCounter.captureFlag = 1u;
        }
        if (i < RT_SECTION_COUNT) TriCounter.sectionRange[i] = uvec2(0u);
        if (i < RT_OCC_WORDS) TriCounter.sectionOccupied[i] = 0u;
    #endif
}
