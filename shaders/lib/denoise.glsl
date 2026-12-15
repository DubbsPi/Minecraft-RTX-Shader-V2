#ifndef INCLUDE_DENOISE
#define INCLUDE_DENOISE


#include "common.glsl"
#include "settings.glsl"


bool hasTranslucentSurface(in vec4 translucentData) {
    return dot(translucentData.xyz, translucentData.xyz) >= 0.25;
}

bool hasTranslucentSurface(in ivec2 px) {
    return hasTranslucentSurface(texelFetch(colortex6, px, 0));
}

vec3 getDenoiseNormal(in ivec2 px, in vec4 translucentData) {
    return hasTranslucentSurface(translucentData)
        ? normalize(translucentData.xyz * 2.0 - 1.0)
        : getNormal(px);
}

vec3 getDenoiseNormal(in ivec2 px) {
    return getDenoiseNormal(px, texelFetch(colortex6, px, 0));
}

float getDenoiseDepth(in ivec2 px, in vec4 translucentData) {
    return hasTranslucentSurface(translucentData)
        ? texelFetch(depthtex1, px, 0).r
        : texelFetch(depthtex0, px, 0).r;
}

float getDenoiseDepth(in ivec2 px) {
    return getDenoiseDepth(px, texelFetch(colortex6, px, 0));
}

float getDenoiseRoughness(in ivec2 px) {
    vec4 translucentData = texelFetch(colortex6, px, 0);
    return translucentData.w >= 1.5? WATER_ROUGHNESS : getRoughness(px);
}


vec3 getViewPos(vec2 uv, float depth) {
    vec4 p = gbufferProjectionInverse * vec4(vec3(uv, depth) * 2.0 - 1.0, 1.0);
    return p.xyz / p.w;
}


vec2 octEncode(in vec3 n) {
    n /= (abs(n.x) + abs(n.y) + abs(n.z));
    vec2 s = vec2(n.x >= 0.0? 1.0 : -1.0, n.y >= 0.0? 1.0 : -1.0);
    vec2 e = n.z >= 0.0? n.xy : (1.0 - abs(n.yx)) * s;
    return e * 0.5 + 0.5;
}

vec3 octDecode(in vec2 f) {
    f = f * 2.0 - 1.0;
    vec3 n = vec3(f, 1.0 - abs(f.x) - abs(f.y));
    float t = max(-n.z, 0.0);
    n.xy += vec2(n.x >= 0.0? -t : t, n.y >= 0.0? -t : t);
    return normalize(n);
}


#ifndef BLOCK_SHADOW_DENOISER
    vec4 loadAccum(in ivec2 px) {
        return even? texelFetch(shadowAccumBSampler, px, 0) : texelFetch(shadowAccumASampler, px, 0);
    }

    vec4 loadAux(in ivec2 px) {
        return even? texelFetch(shadowAuxBSampler, px, 0) : texelFetch(shadowAuxASampler, px, 0);
    }
#else
    vec4 loadAccum(in ivec2 px) {
        return even? texelFetch(blockAccumBSampler, px, 0) : texelFetch(blockAccumASampler, px, 0);
    }

    vec4 loadAux(in ivec2 px) {
        return even? texelFetch(blockAuxBSampler, px, 0) : texelFetch(blockAuxASampler, px, 0);
    }
#endif


#endif