#ifndef INCLUDE_VERTEX_UTIL
#define INCLUDE_VERTEX_UTIL


#include "settings.glsl"


#define RT_SECTION_COUNT 15000u
#define RT_OCC_WORDS ((RT_SECTION_COUNT + 31u) / 32u)


// bufferObject.0 = 914208 + 12 * MAX_QUADS when BVH_REUSE is enabled
layout(std430, binding = 0) buffer Counters {
    uint quadCount;
    uint vertexCount;

    uint captureFlag;
    uint frameVertexCount;

    uint textureHashes[1024];
    ivec2 texSize[1024];
    
    uint sectionHashes[RT_SECTION_COUNT];

    uvec2 sectionRange[RT_SECTION_COUNT];
    uvec2 sectionBvhRange[RT_SECTION_COUNT];
    uint sectionOccupied[RT_OCC_WORDS];
#ifdef BVH_REUSE
    uint sectionCount[RT_SECTION_COUNT];
    uint sectionDirtyCount[RT_SECTION_COUNT];
    uvec2 sectionDirtyRange[RT_SECTION_COUNT];
    uvec2 sectionSortRange[RT_SECTION_COUNT];
    uvec4 sectionSortHashes[RT_SECTION_COUNT];

    uint dirtyQuadCount;
    uint validQuadCount;
    uint dirtyValidQuadCount;
    uint sortCacheBank;

    uint sortCacheKeysA[MAX_QUADS];
    uint sortCacheKeysB[MAX_QUADS];
    uint sortCacheRanks[MAX_QUADS];
#endif
} TriCounter;


bool hashMatches(in uint slot) {
    uint hash = TriCounter.sectionHashes[slot];
    uint curr = hash & 0xFFFFu;
    uint prev = hash >> 16u;

    return curr == prev;
}

#ifdef BVH_REUSE
bool sectionSortMatches(in uint slot) {
    uvec2 range = TriCounter.sectionSortRange[slot];
    uvec4 hashes = TriCounter.sectionSortHashes[slot];
    return hashes.x == hashes.z && hashes.y == hashes.w && TriCounter.sectionCount[slot] == range.y - range.x;
}
#endif

bool sectionCacheMatches(in uint slot) {
    #ifdef BVH_REUSE
        bool sameGeometry = sectionSortMatches(slot);
    #else
        bool sameGeometry = hashMatches(slot);
    #endif
    return sameGeometry && all(equal(TriCounter.sectionRange[slot], TriCounter.sectionBvhRange[slot]));
}


#endif