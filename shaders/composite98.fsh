#version 430 compatibility

#include "/lib/common.glsl"
#include "/lib/settings.glsl"
#include "/lib/denoise.glsl"


#ifndef SCENE_MAX_LEN
#define SCENE_MAX_LEN 12.0
#endif
#ifndef SCENE_GAMMA
#define SCENE_GAMMA 2.5
#endif
#ifndef SCENE_SIGMA_FLOOR
#define SCENE_SIGMA_FLOOR 0.05
#endif
#ifndef SCENE_NORMAL_TOL
#define SCENE_NORMAL_TOL 0.92
#endif
#ifndef SCENE_CLAMP_RESET
#define SCENE_CLAMP_RESET 4.0
#endif


layout(rgba16f) uniform image2D sceneAccum0;
layout(rgba16f) uniform image2D sceneAccum1;
layout(rgba16f) uniform image2D sceneAux0;
layout(rgba16f) uniform image2D sceneAux1;

in vec2 texcoord;

/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outSignal;


bool odd() {
    return (frameCounter & 1) == 1;
}

vec4 loadAccum(in ivec2 p) {
    return odd()? imageLoad(sceneAccum1, p) : imageLoad(sceneAccum0, p);
}

vec4 loadAux(in ivec2 p) {
    return odd()? imageLoad(sceneAux1, p) : imageLoad(sceneAux0, p);
}

void storeBoth(in ivec2 p, vec4 acc, vec4 aux) {
    if (odd()) { imageStore(sceneAccum0, p, acc); imageStore(sceneAux0, p, aux); }
    else { imageStore(sceneAccum1, p, acc); imageStore(sceneAux1, p, aux); }
}


vec2 projectPrev(in vec3 pv) {
    vec4 c = gbufferPreviousProjection * vec4(pv, 1.0);
    return c.xy / c.w * 0.5 + 0.5;
}

bool validTap(in vec4 aux, in ivec2 q, in vec3 nW, in vec3 prevView) {
    if (dot(octDecode(aux.gb), nW) < SCENE_NORMAL_TOL) return false;

    vec3 nPV = mat3(gbufferPreviousModelView) * nW;
    vec3 rd = normalize(getViewPos((vec2(q) + 0.5) / viewSize, 0.5));

    float denom = dot(nPV, rd);
    if (abs(denom) < 1e-3) return false;

    float t = dot(nPV, prevView) / denom;
    return t > 0.0 && abs(aux.r - t) < 0.03 * t + 0.05;
}


void main() {
    ivec2 px = ivec2(gl_FragCoord.xy);
    vec4 raw = texelFetch(colortex0, px, 0);
    float depth = getDenoiseDepth(px);

    if (depth >= 1.0) {
        outSignal = vec4(raw.rgb, 0);
        storeBoth(px, vec4(raw.rgb, 1.0), vec4(0));
        return;
    }

    vec3 vp = getViewPos(texcoord, depth);
    float dist = length(vp);
    vec3 nW = mat3(gbufferModelViewInverse) * getDenoiseNormal(px);

    vec3 rel = (gbufferModelViewInverse * vec4(vp, 1.0)).xyz;
    vec3 camDelta = cameraPosition - previousCameraPosition;
    vec3 prevView = (gbufferPreviousModelView * vec4(rel + camDelta, 1.0)).xyz;
    vec2 prevUV = projectPrev(prevView);

    vec3 m1 = vec3(0), m2 = vec3(0);
    float sl = 0.0, sl2 = 0.0;
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            ivec2 q = clamp(px + ivec2(x, y), ivec2(0), ivec2(viewSize) - 1);
            vec3 c = texelFetch(colortex0, q, 0).rgb;
            float l = luma(c);
            m1 += c; m2 += c * c; sl += l; sl2 += l * l;
        }
    }
    const float oneOverNine = 1.0 / 9.0;
    m1 *= oneOverNine;
    m2 *= oneOverNine;
    vec3 sigma = sqrt(max(m2 - m1 * m1, 0.0)) + SCENE_SIGMA_FLOOR;
    float varSpatial = max(sl2 * oneOverNine - (sl * oneOverNine) * (sl * oneOverNine), 0.0);

    vec2 pf = prevUV * viewSize - 0.5;
    ivec2 p0 = ivec2(floor(pf));
    vec2 f = fract(pf);
    vec4 hist = vec4(0.0);
    float histM2 = 0.0, wsum = 0.0;
    for (int i = 0; i < 4; i++) {
        ivec2 q = p0 + ivec2(i & 1, i >> 1);
        if (any(lessThan(q, ivec2(0))) || any(greaterThanEqual(q, ivec2(viewSize)))) continue;
        float bw = ((i & 1) == 1 ? f.x : 1.0 - f.x) * ((i >> 1) == 1 ? f.y : 1.0 - f.y);
        vec4 aux = loadAux(q);

        if (!validTap(aux, q, nW, prevView)) continue;
        hist += loadAccum(q) * bw;
        histM2 += aux.a * bw;
        wsum += bw;
    }

    float len = 1.0;
    vec3 result = raw.rgb;
    float m2New = luma(raw.rgb);
    m2New *= m2New;

    if (wsum > 1e-3) {
        hist /= wsum; histM2 /= wsum;

        float maxLen = SCENE_MAX_LEN * mix(0.25, 1.0, wsum);
        len = min(hist.a + 1.0, maxLen);

        vec3 histC = clamp(hist.rgb, m1 - SCENE_GAMMA * sigma, m1 + SCENE_GAMMA * sigma);

        float clampDelta = luma(abs(hist.rgb - histC));
        len = mix(len, 1.0 + (len - 1.0) * 0.25, clamp(clampDelta * SCENE_CLAMP_RESET, 0.0, 1.0));

        float alpha = 1.0 / len;
        result = mix(histC, raw.rgb, alpha);
        float lr = luma(raw.rgb);
        m2New = mix(histM2, lr * lr, alpha);
    }

    float mean = luma(result);
    float varTemporal = max(m2New - mean * mean, 0.0);
    float variance = mix(varSpatial, varTemporal, clamp((len - 1.0) * 0.333333, 0.0, 1.0));

    storeBoth(px, vec4(result, len), vec4(dist, octEncode(nW), m2New));
    outSignal = vec4(result, variance);
}
