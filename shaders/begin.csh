#version 430 compatibility

#include "lib/settings.glsl"
#include "lib/blocklights.glsl"
#ifdef RTX_FEATURES
    #include "lib/vertex_util.glsl"
#endif


layout(local_size_x = 256) in;
#ifdef BVH_REUSE
    const ivec3 workGroups = ivec3(MAX_QUADS_OVER_4096, 1, 1);
#else
    const ivec3 workGroups = ivec3(59, 1, 1);
#endif


void main() {
    uint i = gl_GlobalInvocationID.x;

    if (i == 0u) Lights.lightCount = 0u;
    if (i * 2 < TABLE_SIZE) { Lights.table[2u * i] = 0u; Lights.table[2u * i + 1u] = 0u; };

    if (i * 4 < CELL_TOTAL) {
        Lights.cellCount[i * 4u] = 0u;
        Lights.cellCount[i * 4u + 1] = 0u;
        Lights.cellCount[i * 4u + 2] = 0u;
        Lights.cellCount[i * 4u + 3] = 0u;
    }

    #ifdef RTX_FEATURES
        if (i == 0u) {
            TriCounter.quadCount = 0u;
            TriCounter.vertexCount = 0u;
            TriCounter.frameVertexCount = 0u;
            TriCounter.captureFlag = 1u;
            #ifdef BVH_REUSE
                TriCounter.dirtyQuadCount = 0u;
                TriCounter.validQuadCount = 0u;
                TriCounter.dirtyValidQuadCount = 0u;
            #endif
        }
        if (i < RT_SECTION_COUNT) {
            TriCounter.sectionRange[i] = uvec2(0u);
            TriCounter.sectionHashes[i] = (TriCounter.sectionHashes[i] & 0xFFFFu) << 16u;
            #ifdef BVH_REUSE
                TriCounter.sectionCount[i] = 0u;
                TriCounter.sectionDirtyCount[i] = 0u;
                uvec4 sortHashes = TriCounter.sectionSortHashes[i];
                TriCounter.sectionSortHashes[i] = uvec4(0u, 0u, sortHashes.x, sortHashes.y);
            #endif
        }
        if (i < RT_OCC_WORDS) TriCounter.sectionOccupied[i] = 0u;
        #ifdef BVH_REUSE
            uint stride = uint(gl_NumWorkGroups.x * gl_WorkGroupSize.x);
            for (uint rank = i; rank < uint(MAX_QUADS); rank += stride) {
                TriCounter.sortCacheRanks[rank] = 0u;
            }
        #endif
    #endif
}
