#version 430 compatibility

#include "lib/common.glsl"


in vec2 texcoord;

/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outColor;


void main() {
    vec3 color = texture(colortex0, texcoord).rgb;
    vec3 ambient = texture(colortex12, texcoord).rgb;
    vec3 blockLight = texture(colortex14, texcoord).rgb;
    float depth = texture(depthtex0, texcoord).r;

    vec2 pUV = texcoord;
    if (depth >= 0.56) {
        vec3 NDCPos = vec3(texcoord, depth) * 2.0 - 1.0;
        vec3 viewPos = projectAndDivide(gbufferProjectionInverse, NDCPos);
        vec3 feet = (gbufferModelViewInverse * vec4(viewPos, 1)).xyz;
        vec3 pv = (gbufferPreviousModelView * vec4(feet + (cameraPosition - previousCameraPosition), 1)).xyz;
        vec4 pc = gbufferPreviousProjection * vec4(pv, 1);
        pUV  = pc.xy / pc.w * 0.5 + 0.5;
    }

    vec3 sunShadow = texture(colortex11, pUV).rgb;
    vec3 blockLightShadow = texture(colortex13, texcoord).rgb;

    color *= sunShadow;
    blockLight *= blockLightShadow;

    outColor = vec4(color + ambient + blockLight, 1);
}
