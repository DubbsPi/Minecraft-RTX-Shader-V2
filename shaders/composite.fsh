#version 430 compatibility


#define RT_ATLAS_SAMPLER colortex8

#include "lib/common.glsl"
#include "lib/settings.glsl"
#include "lib/random.glsl"
#include "lib/shadow_util.glsl"
#include "lib/sky.glsl"
#include "lib/pbr.glsl"


in vec2 texcoord;

#include "lib/lighting.glsl"


/* RENDERTARGETS: 0,4,12,14 */
layout(location = 0) out vec4 outColor;
layout(location = 1) out vec4 reflWeight;
layout(location = 2) out vec4 outAmbient;
layout(location = 3) out vec4 outBlock;


void main() {
    uint rngState = randInt(uvec2(gl_FragCoord.xy), uvec2(viewWidth, viewHeight), uint(frameCounter));

    vec4 src = texture(colortex0, texcoord);
    float depth = texture(depthtex0, texcoord).r;

    vec3 color = vec3(0);
    reflWeight = vec4(0);
    vec3 ambient = vec3(0);
    vec3 blockDirect = vec3(0);

    vec3 NDCPos = vec3(texcoord, depth) * 2.0 - 1.0;
    vec3 viewPos = projectAndDivide(gbufferProjectionInverse, NDCPos);

    vec3 rayDirView = normalize(viewPos);
    vec3 rayDirWorld = normalize((gbufferModelViewInverse * vec4(rayDirView, 0.0)).xyz);

    // Sky
    bool isSky = depth >= 1.0;
    if (isSky) {
        #ifdef VANILLA_STARS
            const bool useVanilla = true;
        #else
            const bool useVanilla = false;
        #endif

        vec3 spaceDir = moonRelativeDirection(rayDirWorld);
        ambient = sampleSky(rayDirWorld, spaceDir, src.rgb, useVanilla);
    } else {
        vec3 albedo = pow(max(src.rgb, vec3(0)), vec3(2.2));
        vec3 N = normalize(texture(colortex1, texcoord).xyz * 2.0 - 1.0);
        vec2 lightmap = texture(colortex2, texcoord).xy;

        PBRMaterial mat = getMaterial(texture(colortex3, texcoord));
        
        color = getLighting(
            albedo, N, viewPos,
            lightmap, mat, rngState,
            reflWeight, ambient, blockDirect
        );
    }

    outColor = vec4(color, 1);
    outAmbient = vec4(ambient, 1);
    outBlock = vec4(blockDirect, 1);
}
