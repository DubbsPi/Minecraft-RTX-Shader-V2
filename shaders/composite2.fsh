#version 430 compatibility

#include "lib/common.glsl"
#include "lib/settings.glsl"
#include "lib/random.glsl"
#include "lib/ssr.glsl"
#include "lib/sky.glsl"
#include "lib/pbr.glsl"


#define RT_ATLAS_SAMPLER colortex8

#define REFLECTION_BUFFER
#include "lib/lighting.glsl"


in vec2 texcoord;

/* RENDERTARGETS: 4,7 */
layout(location = 0) out vec4 outColor;
layout(location = 1) out vec4 relfDepth;


vec3 skyFromWorld(in vec3 dirW, in vec3 scene) {
    return sampleSky(dirW, moonRelativeDirection(dirW), scene, true);
}

vec3 sampleGlossyReflection(in vec3 V, in vec3 N, in float roughness, inout uint rngState) {
    float alpha = max(roughness * roughness, 1e-6);
    vec3 up = abs(N.z) < 0.999? vec3(0, 0, 1) : vec3(1, 0, 0);
    vec3 T = normalize(cross(up, N));
    vec3 B = cross(N, T);

    vec3 Ve = vec3(dot(V, T), dot(V, B), dot(V, N));
    vec3 Hl = sampleGGXVNDF(Ve, alpha, vec2(rand(rngState), rand(rngState)));
    
    vec3 H = T * Hl.x + B * Hl.y + N * Hl.z;
    vec3 R = reflect(-V, H);
    if (dot(R, N) <= 0.0) R = reflect(-V, N);

    return R;
}

bool traceScreenReflection(in vec3 P, in vec3 N, in vec3 R, in float jitter, in float edgeWidth, out vec3 col, out float fade) {
    col = vec3(0);
    fade = 0.0;
    vec2 hitUV;
    if (!traceSSR(P + N * 0.03, R, jitter, hitUV)) return false;

    vec2 e = min(hitUV, 1.0 - hitUV);
    fade = smoothstep(0.0, edgeWidth, min(e.x, e.y));
    col = texture(colortex0, hitUV).rgb;
    return true;
}


#ifdef RTX_FEATURES
    #include "lib/rt_trace.glsl"
    #include "lib/rt_surface.glsl"

    bool hitIsTranslucent(in RTHit hit, in RTSurface s) { return hit.translucent; }

    bool hitIsWater(in RTHit hit, in RTSurface s) { return hit.water; }


    struct Medium {
        bool inside;
        vec3 sigma;
        vec3 scatter;
        float ior;
    };

    Medium airMedium() { return Medium(false, vec3(0), vec3(0), 1.0); }


    vec3 shadeFromScreen(in vec3 hitPosWorld) {
        vec3 hitView = (gbufferModelView * vec4(hitPosWorld, 1.0)).xyz;
        vec4 clip = gbufferProjection * vec4(hitView, 1.0);
        if (clip.w <= 0.0) return vec3(-1);
        vec2 uv = clip.xy / clip.w * 0.5 + 0.5;

        if (any(lessThan(uv, vec2(0))) || any(greaterThanEqual(uv, vec2(1)))) return vec3(-1);

        ivec2 pixel = ivec2(uv * viewSize);
        float depth = texelFetch(depthtex0, pixel, 0).r;
        if (depth >= 1.0) return vec3(-1);

        const vec2 invViewSize = 1.0 / viewSize;
        vec2 pixelUV = (vec2(pixel) + 0.5) * invViewSize;
        vec3 visibleView = toView(pixelUV, depth);

        float depthError = abs(visibleView.z - hitView.z);
        float tolerance = max(0.03, abs(hitView.z) * 0.002);
        if (depthError > tolerance) return vec3(-1);

        return texelFetch(colortex0, pixel, 0).rgb;
    }

    vec3 shadeRTSurface(in RTSurface s, in vec3 hitPosWorld, in vec3 rdW, inout uint rngState, out vec4 reflW) {
        reflW = vec4(0);
        #ifdef RTX_LIGHTING_DEBUG
            return vec3(s.lm, 0);
        #endif

        vec3 viewPos = (gbufferModelView * vec4(hitPosWorld, 1.0)).xyz;
        vec3 nView = normalize(mat3(gbufferModelView) * s.normal);

        PBRMaterial mat;
        if (s.uv.x < 0.0) {
            mat.roughness = 1.0;
            mat.metallic = 0.0;
            mat.f0 = 0.04;
        } else {
            vec4 specular = textureLod(colortex10, s.uv, 0.0);
            mat = getMaterial(vec4(pow(1.0 - specular.r, 2.0), specular.g, 0.0, 1.0));
        }

        vec3 Vview = normalize(mat3(gbufferModelView) * -rdW);
        vec3 ambient; vec3 blockDirect;
        return getLightingV(s.albedo, nView, viewPos, Vview, s.lm, mat, rngState, reflW, ambient, blockDirect);
    }


    vec3 tracePath(in vec3 roW, in vec3 rdW, in vec3 scene, in Medium med, in float day, inout uint rngState, out float firstT, out bool escapedRange) {
        vec3 radiance = vec3(0);
        vec3 thr = vec3(1);
        firstT = 0.0;
        escapedRange = false;

        for (int i = 0; i < RT_MAX_SEGMENTS; i++) {
            float maxThr = max(thr.r, max(thr.g, thr.b));
            if (i > 0 && maxThr < RT_MIN_THROUGHPUT) break;

            float tExit = rayExitDist(roW, rdW, ACTUAL_MAX_DIST);

            RTHit hit;
            vec3 trans = vec3(1);
            bool didHit = false;
            if (tExit > 0.1) {
                if (i < RT_INTERFACE_SEGMENTS) didHit = rtTraceClosest(roW, rdW, tExit, hit);
                else didHit = rtTraceTinted(roW, rdW, tExit, hit, trans);
            }
            thr *= trans;

            if (!didHit && i == 0) {
                escapedRange = true;
                break;
            }

            float segT = didHit? hit.t : max(tExit, 0.0);
            if (i == 0) firstT = segT;

            // Beer Lambert
            if (med.inside) {
                vec3 Tseg = exp(-med.sigma * segT);
                radiance += thr * med.scatter * (vec3(1) - Tseg);
                thr *= Tseg;
            }

            if (!didHit) {
                radiance += thr * skyFromWorld(rdW, scene);
                break;
            }
            
            vec3 pW = roW + rdW * hit.t;

            if (!hit.translucent) {
                vec3 screenColor = shadeFromScreen(pW);
                if (screenColor.r > -0.5) {radiance += thr * screenColor; break;}
            }
            
            RTSurface s = fetchSurface(hit, rdW, true);
            vec3 nW = s.normal;

            // Water/glass
            if (hitIsTranslucent(hit, s)) {
                bool isWater = hitIsWater(hit, s);
                float n2 = isWater? WATER_IOR : 1.5;
                float eta = med.inside? n2 : 1.0 / n2;

                float cosI = clamp(dot(-rdW, nW), 1e-3, 1.0);
                vec3 Rr = refract(rdW, nW, eta);
                bool tir = dot(Rr, Rr) <= 0.0;

                float cosF = med.inside? sqrt(max(1.0 - eta * eta * (1.0 - cosI * cosI), 0.0)) : cosI;
                float F0 = pow((n2 - 1.0) / (n2 + 1.0), 2.0);
                float F = F0 + (1.0 - F0) * pow(1.0 - cosF, 5.0);
                if (isWater) F = clamp(F * WATER_REFLECTION_STRENGTH, 0.0, 1.0);
                if (tir) F = 1.0;

                if (rand(rngState) < F) {
                    rdW = reflect(rdW, nW);
                    roW = pW + nW * 0.003;
                } else {
                    rdW = Rr;
                    roW = pW - nW * 0.003;
                    if (med.inside) {
                        med = airMedium();
                    } else {
                        vec3 tint = mix(vec3(1.0), s.albedo, s.alpha);
                        med.inside = true;
                        med.ior = n2;
                        if (isWater) {
                            med.sigma   = (vec3(1.0) - tint) * WATER_DENSITY;
                            med.scatter = tint * mix(0.02, 0.30, day) * s.lm.y;
                        } else {
                            med.sigma = vec3(0);
                            med.scatter = vec3(0);
                            thr *= tint;
                        }
                    }
                }
                continue;
            }

            vec4 rw;
            vec3 lit = shadeRTSurface(s, pW, rdW, rngState, rw);
            radiance += thr * lit;

            vec3 w = thr * rw.rgb;
            bool glossy = rw.a < RT_BOUNCE_MAX_ROUGHNESS && luma(w) > 0.01;
            if (!glossy) break;

            if (i == RT_MAX_SEGMENTS - 1) {
                vec3 Rf = reflect(rdW, nW);
                radiance += w * skyFromWorld(Rf, scene) * s.lm.y;
                break;
            }

            thr = w;
            rdW = sampleGlossyReflection(-rdW, nW, rw.a, rngState);
            roW = pW + nW * 0.003;
        }
        return radiance;
    }

    bool traceRTPath(in vec3 P, in vec3 N, in vec3 dirView, in float originOffset, in vec3 scene, in Medium med, in float day, inout uint rngState, out vec3 col, out float dist) {
        col = vec3(0);
        dist = 0.0;

        vec3 roW = (gbufferModelViewInverse * vec4(P + N * originOffset, 1)).xyz;
        vec3 rdW = normalize(mat3(gbufferModelViewInverse) * dirView);
        if (any(greaterThanEqual(abs(roW), vec3(ACTUAL_MAX_DIST)))) return false;

        bool escapedRange = false;
        col = tracePath(roW, rdW, scene, med, day, rngState, dist, escapedRange);

        return !escapedRange;
    }
#endif


void main() {
    uint rngState = randInt(uvec2(gl_FragCoord.xy), uvec2(viewWidth, viewHeight), uint(frameCounter));

    vec4 nd = texture(colortex6, texcoord);
    bool translucent = dot(nd.xyz, nd.xyz) >= 0.25;
    float d0 = texture(depthtex0, texcoord).r;
    outColor = vec4(0);
    relfDepth = vec4(1, 0, 0, 1);

    vec4 rw = vec4(0);
    if (!translucent) {
        rw = texture(colortex4, texcoord);
        if (d0 >= 1.0 || luma(rw.rgb) <= 0.01) {
            outColor = vec4(0, 0, 0, rw.a);
            return;
        }
        relfDepth = vec4(d0, 0, 1, 1);
    }

    vec3 scene = vec3(0);
    vec4 tr = vec4(0);
    float d1 = d0;
    if (translucent) {
        scene = texture(colortex0, texcoord).rgb;
        tr = texture(colortex5, texcoord);
        d1 = texture(depthtex1, texcoord).r;

        #if WATER_DEBUG == 1
            outColor = vec4(tr.rgb, 1.0); return;
        #elif WATER_DEBUG == 2
            outColor = vec4(nd.xyz * 0.5 + 0.5, 1.0); return;
        #elif WATER_DEBUG == 3
            outColor = vec4(vec3(nd.w / 3.0), 1.0); return;
        #elif WATER_DEBUG == 4
            outColor = vec4(scene, 1.0); return;
        #elif WATER_DEBUG == 5
            outColor = vec4(vec3(d0 != d1? 1.0 : 0.0), 1.0); return;
        #endif
    }

    float day = smoothstep(-0.1, 0.25, dot(normalize(sunPosition), normalize(upPosition)));

    vec3 P = toView(texcoord, d0);
    vec3 V = normalize(-P);
    vec3 N;
    vec3 R;
    bool doTrace = true;

    if (translucent) {
        N = normalize(nd.xyz);
        R = reflect(-V, N);
    } else {
        N = normalize(texture(colortex1, texcoord).xyz * 2.0 - 1.0);
        R = sampleGlossyReflection(V, N, rw.a, rngState);
        doTrace = rw.a < SSR_MAX_ROUGHNESS;
    }

    bool backface = dot(N, V) < 0.0;
    vec3 Nf = backface? -N : N;

    bool isWater = translucent && nd.w >= 1.5;
    bool waterViewedFromBelow = isWater && backface;
    float skyL = isWater? nd.w - 2.0 : nd.w;
    vec3 tint = (translucent && tr.a > 0.001)? pow(tr.rgb / tr.a, vec3(2.2)) : vec3(1);

    #ifdef RTX_FEATURES
        Medium airMed = airMedium();
        Medium waterMed = Medium(true, (vec3(1) - tint) * WATER_DENSITY, tint * mix(0.02, 0.30, day) * skyL, WATER_IOR);
        Medium glassMed = Medium(true, vec3(0), vec3(0), 1.5);
    #endif


    float edgeWidth = translucent? 0.1 : 0.05;
    vec3 ssCol = vec3(0);
    float ssFade = 0.0;
    bool rtUsed = false;
    vec3 rtCol = vec3(0);
    float rtDist = 0.0;
    
    #ifdef SSR_FIRST
        if (doTrace && R.z < 0.0) traceScreenReflection(P, Nf, R, rand(rngState), edgeWidth, ssCol, ssFade);
    #endif

    #if defined RTX_FEATURES && defined RTX_REFLECTIONS
        if (doTrace && ssFade < 1.0) {
            Medium reflMed = waterViewedFromBelow? waterMed : airMed;
            rtUsed = traceRTPath(P, Nf, R, 0.03, scene, reflMed, day, rngState, rtCol, rtDist);
        }
    #endif

    #ifndef SSR_FIRST
        if (doTrace && !rtUsed && R.z < 0.0) traceScreenReflection(P, Nf, R, rand(rngState), edgeWidth, ssCol, ssFade);
    #endif

    vec3 baseCol = vec3(0);
    if (rtUsed) {
        baseCol = rtCol;
        float virtDist = min(length(P) + rtDist, VIRT_MAX);
        relfDepth = vec4(virtDist / VIRT_MAX, translucent? 0.0 : 1.0, 0, 1);
    } else if (ssFade < 1.0) {
        baseCol = skyFromWorld(normalize(mat3(gbufferModelViewInverse) * R), scene);
    }
    vec3 refl = mix(baseCol, ssCol, ssFade);

    if (!translucent) {
        outColor = vec4(refl * rw.rgb, rw.a);
        return;
    }


    // Water/glass
    float NdotV = max(abs(dot(N, V)), 1e-3);

    // Refraction
    float t0 = (d1 >= 1.0)? 32.0 : distance(P, toView(texcoord, d1));
    float ior = isWater
        ? (waterViewedFromBelow? WATER_IOR : 1.0 / WATER_IOR)
        : 1.0 / 1.5;
    vec3 refractionNormal = waterViewedFromBelow? -N : N;
    vec3 Rr = refract(-V, refractionNormal, ior);
    bool tir = dot(Rr, Rr) <= 0.0;

    bool glassRT = false;
    #if defined RTX_REFRACTION && defined RTX_FEATURES && RT_GLASS_PATHS
        glassRT = !isWater;
    #endif

    vec2 uvR = texcoord;
    bool ssRefractOK = false;

    #ifdef SS_REFRACTION_FIRST
        if (!tir && !glassRT) {
            vec3 RrSS = isWater? Rr : -V;
            vec2 u = viewToScreen(P + RrSS * t0).xy;
            bool onScreen = all(greaterThan(u, vec2(0.0))) && all(lessThan(u, vec2(1.0)));
            if (onScreen && viewZ(texture(depthtex0, u).r) <= viewZ(d0) + 0.5) {
                uvR = u;
                ssRefractOK = true;
            }
        }
    #endif

    vec3 behind = vec3(0);
    bool refractionDone = false;

    #if defined RTX_REFRACTION && defined RTX_FEATURES
        if (!tir && !ssRefractOK) {
            Medium m = waterViewedFromBelow? airMed : (isWater? waterMed : glassMed);
            float dummy;
            refractionDone = traceRTPath(P, Rr, Rr, 0.01, scene, m, day, rngState, behind, dummy);
        }
    #endif

    #ifndef SS_REFRACTION_FIRST
        if (!tir && !glassRT && !refractionDone) {
            vec3 RrSS = isWater? Rr : -V;
            vec2 u = viewToScreen(P + RrSS * t0).xy;
            bool onScreen = all(greaterThan(u, vec2(0.0))) && all(lessThan(u, vec2(1.0)));
            if (onScreen && viewZ(texture(depthtex0, u).r) <= viewZ(d0) + 0.5) {
                uvR = u;
                ssRefractOK = true;
            }
        }
    #endif

    // Transmission
    vec3 transmitted;
    if (refractionDone) {
        transmitted = isWater? behind : behind * mix(vec3(1), tint, tr.a);
    } else {
        float dR = texture(depthtex1, uvR).r;
        float thick = (dR >= 1.0)? 32.0 : distance(P, toView(uvR, dR));
        behind = texture(colortex0, uvR).rgb;

        if (isWater) {
            vec3 sigma = (vec3(1) - tint) * WATER_DENSITY;
            vec3 T = exp(-sigma * thick);
            vec3 scatter = tint * mix(0.02, 0.30, day) * skyL;
            transmitted = behind * T + scatter * (vec3(1) - T);
        } else {
            transmitted = behind * mix(vec3(1), tint, tr.a);
        }
    }

    // Fresnel
    float F0 = isWater? 0.02 : 0.04;
    float cosF = NdotV;
    if (waterViewedFromBelow && !tir) {
        cosF = sqrt(max(1.0 - ior * ior * (1.0 - NdotV * NdotV), 0.0));
    }
    float F = fresnelSchlick(cosF, vec3(F0)).x;
    if (!isWater && !refractionDone) {
        F = 2.0 * F / (1.0 + F);
    }
    if (isWater) F = clamp(F * WATER_REFLECTION_STRENGTH, 0.0, 1.0);
    if (tir) F = 1.0;  // nothing gets through, it's all mirror

    // Glint
    PBRMaterial wm;
    wm.roughness = WATER_ROUGHNESS;
    wm.metallic  = 0.0;
    wm.f0 = F0;

    #ifndef MOON_LIGHT_STRENGTH
        #define MOON_LIGHT_STRENGTH 0.03
    #endif

    vec3 glint = vec3(0);
    vec3 Ls = normalize(sunPosition);

    float sunVis = smoothstep(-0.05, 0.05, sunDirW.y);
    Lobes lbS = evalLobes(N, V, Ls, wm, vec3(0), vec3(F0));
    glint += lbS.spec * sunTransmittance(sunDirW, cameraPosition.y) * PI * max(dot(N, Ls), 0.0) * sunVis;

    vec3 Lm = normalize(moonPosition);
    float moonVis = smoothstep(-0.05, 0.05, moonDirW.y);
    Lobes lbM = evalLobes(N, V, Lm, wm, vec3(0), vec3(F0));
    glint += lbM.spec * sunTransmittance(moonDirW, cameraPosition.y) * PI * MOON_LIGHT_STRENGTH * max(dot(N, Lm), 0.0) * moonVis;
    
    glint *= skyL * skyL;

    vec3 color = transmitted * (1.0 - F) + refl * F + glint;

    #if WATER_DEBUG == 6
        bool bad = any(isnan(color)) || any(isinf(color)) || any(lessThan(color, vec3(-0.001))) || any(greaterThan(color, vec3(500.0)));
        outColor = vec4(bad? vec3(1.0, 0.0, 1.0) : color, wm.roughness);
    #else
        outColor = vec4(color, wm.roughness);
    #endif
}
