#version 430 compatibility

#include "lib/settings.glsl"
#include "lib/vertex_util.glsl"
#include "lib/lut_uitl.glsl"
#include "lib/sky.glsl"


layout(local_size_x = 16, local_size_y = 16, local_size_z = 1) in;
const ivec3 workGroups = ivec3(128, 128, 1);


layout(rgb10_a2, binding = 0) uniform image2D skyLut;


void main() {
    #ifdef RTX_FEATURES
        if (all(equal(gl_GlobalInvocationID, uvec3(0u)))) {
            TriCounter.quadCount = 0u;
            TriCounter.vertexCount = 0u;
            TriCounter.dynamicQuadCount = 0u;
            TriCounter.dynamicVertexCount = 0u;
            TriCounter.rebuildFlag = 1u;
            TriCounter.captureFlag = 0u;
            TriCounter.vertexCountPrev = 0u;
            TriCounter.frameVertexCount = 0u;
        }
    #endif

    ivec2 texelCoord = ivec2(gl_GlobalInvocationID.xy);
    ivec2 lutSize = imageSize(skyLut);

    if (any(greaterThanEqual(texelCoord, lutSize))) return;

    vec2 uv = (vec2(texelCoord) + 0.5) / vec2(lutSize);
    vec3 rayDir = equirectToDir(uv);
    vec3 color = getSkyLut(rayDir);

    color = clamp(color, vec3(0), vec3(999));
    
    imageStore(skyLut, texelCoord, vec4(color, 1));
}
