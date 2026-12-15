#version 430 compatibility

#include "lib/common.glsl"
#include "lib/settings.glsl"
#include "lib/blocklights.glsl"


layout(local_size_x = 128) in;
const ivec3 workGroups = ivec3(64, 1, 1);


void main() {
    uint i = gl_GlobalInvocationID.x;
    if (i >= min(Lights.lightCount, uint(MAX_LIGHTS))) return;

    uvec2 L = Lights.lights[i];
    ivec3 raw = ivec3(L.x & 1023u, (L.x >> 10) & 1023u, (L.x >> 20) & 1023u);
    ivec3 rel = ((raw - ivec3(floor(cameraPosition)) + 512) & 1023) - 512;
    vec3 pos = vec3(rel) + 0.5 - fract(cameraPosition);

    uint e = L.y;
    vec3 col = pow(EMIT_COL[e].rgb, vec3(2.2)) * EMIT_COL[e].a;
    float level = EMIT_LEVEL[e];
    Lights.resolved[i] = LightData(vec4(pos, level), vec4(col, EMIT_SIZE[e]));

    vec3 a = pos + cameraPosition;
    float r = level - 2.0;
    ivec3 lo = ivec3(floor((a - r) / CELL_SIZE));
    ivec3 hi = ivec3(floor((a + r) / CELL_SIZE));

    // I really like how this structuring of for loops looks
    // I'll probably start doing this more
    for (int z = lo.z; z <= hi.z; ++z)
    for (int y = lo.y; y <= hi.y; ++y)
    for (int x = lo.x; x <= hi.x; ++x) {
        uint cell = cellIndex(ivec3(x, y, z));
        uint slot = atomicAdd(Lights.cellCount[cell], 1u);
        if (slot < uint(K)) Lights.cellLights[cell * uint(K) + slot] = i;
    }
}