#version 430 compatibility

#include "lib/common.glsl"
#include "lib/settings.glsl"
#include "lib/shadow_util.glsl"
#include "lib/waves.glsl"
#include "lib/blocklights.glsl"

#ifdef RTX_FEATURES
    #include "lib/vertex_util.glsl"
    #define RT_CAPTURE
    #include "lib/rt_common.glsl"
#endif


#ifdef USE_SUBGROUPS
    #extension GL_KHR_shader_subgroup_basic : require
    #extension GL_KHR_shader_subgroup_ballot : require
    #extension GL_KHR_shader_subgroup_shuffle : require
#endif


in vec3 mc_Entity;
in vec4 at_midBlock;

out vec2 texcoord;
out vec4 glcolor;
flat out float vIsWater;


void main() {
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    glcolor = gl_Color;

    vec4 rawShadowClipPos = ftransform();
    gl_Position = rawShadowClipPos;
    gl_Position.xyz = distortShadowClipPos(gl_Position.xyz);

    int blockId = int(mc_Entity.x);
    vIsWater = (blockId == 10001)? 1.0 : 0.0;


    #ifdef RTX_FEATURES
        bool valid = frameCounter >= BVH_DELAY_FRAMES;
        bool isWater = vIsWater > 0.5;

        vec2 lm = (gl_TextureMatrix[1] * gl_MultiTexCoord1).xy;
        vec2 lightmap = clamp((lm - 1.0 * 0.03125) * 1.06666666667, 0.0, 1.0);

        bool isOpaque = !isWater;
    #endif

    vec3 feetPos = vec3(0);
    if (valid) {
        vec3 shadowViewPos = (gl_ProjectionMatrixInverse * rawShadowClipPos).xyz;
        feetPos = (gl_ModelViewMatrixInverse * vec4(shadowViewPos, 1)).xyz;
    }

    vec3 rel = feetPos + cameraPositionFract;
    ivec3 blockPos = ivec3(floor(rel + at_midBlock.xyz * 0.015625)) + cameraPositionInt;

    #ifdef RTX_FEATURES
        if (valid) {
            vec3 world = feetPos + cameraPosition;

            #ifdef TRACE_WATER
                if (isWater) {
                    float surface = step(0.05, fract(world.y + 0.01));
                    feetPos += evaluateWaterDisplacement(world.xz, frameTimeCounter) * surface;
                }
            #else
                if (isWater) valid = false;
            #endif
        }

        #include "lib/vertex_write.glsl"
    #endif
    

    #ifdef RTX_FEATURES
        if (corner == 0u && isEmissive(blockId))
    #else
        if ((gl_VertexID & 3) == 0 && isEmissive(blockId))
    #endif
        registerEmitter(blockPos, blockId - EMIT_ID_BASE);
}
