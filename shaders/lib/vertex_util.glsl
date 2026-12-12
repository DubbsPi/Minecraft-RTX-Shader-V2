#ifndef INCLUDE_VERTEX_UTIL
#define INCLUDE_VERTEX_UTIL


#include "settings.glsl"


#define RT_SECTION_COUNT 15000u


// bufferObject.0 = 12304 + 8 * 15000 = 132304 bytes
layout(std430, binding = 0) buffer Counters {
    uint quadCount;
    uint vertexCount;

    uint captureFlag;
    uint frameVertexCount;

    uint textureHashes[1024];
    ivec2 texSize[1024];
    
    uvec2 sectionRange[RT_SECTION_COUNT];
} TriCounter;


#endif