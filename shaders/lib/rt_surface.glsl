#ifndef INCLUDE_RT_SURFACE
#define INCLUDE_RT_SURFACE


#include "settings.glsl"


struct RTSurface {
    vec3 normal;
    vec2 uv;
    vec3 albedo;
    float alpha;
    vec2 lm;
};

RTSurface fetchSurface(in RTHit hit, in vec3 rd, in bool faceRay) {
    vec2 uv; vec3 tint; vec2 light;
    rtHitSurface(hit, uv, tint, light);
    vec4 tex = textureLod(RT_ATLAS_SAMPLER, uv, 0.0);

    RTSurface s;
    s.normal = hit.normal;
    s.uv = uv;
    s.albedo = pow(tex.rgb * tint, vec3(2.2));
    s.alpha = tex.a;
    s.lm = light;
    return s;
}


bool rtTraceTinted(in vec3 ro, in vec3 rd, in float tMax, out RTHit hit, out vec3 trans) {
    trans = vec3(1);
    float travelled = 0.0;
    RTHit h;
    for (int i = 0; i < RT_TINT_STEPS; i++) {
        if (!rtTraceClosest(ro + rd * travelled, rd, tMax - travelled, h)) {
            h.t = tMax;
            hit = h;
            return false;
        }
        h.t += travelled;
        if (!h.translucent) {
            hit = h;
            return true;
        }
        RTSurface s = fetchSurface(h, rd, true);
        trans *= mix(vec3(1), s.albedo, s.alpha);
        travelled = h.t + 0.003;
    }
    h.t = tMax;
    hit = h;
    return false;
}

vec3 rtTraceShadow(in vec3 ro, in vec3 rd, in float tMax) {
    vec3 trans; RTHit h;
    if (rtTraceTinted(ro, rd, tMax, h, trans)) return 1.0 - trans;
    return vec3(1);
}


#endif