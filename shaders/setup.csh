#version 430 compatibility

#include "lib/settings.glsl"
#include "lib/vertex_util.glsl"
#include "lib/lut_uitl.glsl"
#include "lib/sky.glsl"


layout(local_size_x = 16, local_size_y = 16, local_size_z = 1) in;
const ivec3 workGroups = ivec3(128, 128, 1);


layout(rgb10_a2, binding = 0) uniform image2D skyLut;
layout(rgb10_a2, binding = 1) uniform image2D starLut;


void main() {
    ivec2 texelCoord = ivec2(gl_GlobalInvocationID.xy);
    ivec2 lutSize = imageSize(skyLut);

    if (any(greaterThanEqual(texelCoord, lutSize))) return;

    vec2 uv = (vec2(texelCoord) + 0.5) / vec2(lutSize);
    vec3 rayDir = equirectToDir(uv);
    
    vec3 space = getSkyLut(rayDir);
    space = clamp(space, vec3(0), vec3(999));
    
    imageStore(skyLut, texelCoord, vec4(space, 1));
}
