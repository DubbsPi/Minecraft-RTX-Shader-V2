#ifndef INCLUDE_VERTEX_UTIL
#define INCLUDE_VERTEX_UTIL


#include "settings.glsl"


#define RT_SECTION_COUNT 15000u
#define RT_OCC_WORDS ((RT_SECTION_COUNT + 31u) / 32u)


// bufferObject.0 = 12304 + 8 * 15000 + 4 * RT_OCC_WORDS
layout(std430, binding = 0) buffer Counters {
    uint quadCount;
    uint vertexCount;

    uint captureFlag;
    uint frameVertexCount;

    uint textureHashes[1024];
    ivec2 texSize[1024];
    
    uvec2 sectionRange[RT_SECTION_COUNT];
    uint sectionOccupied[RT_OCC_WORDS];
} TriCounter;


#endif