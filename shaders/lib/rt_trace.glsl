#ifndef INCLUDE_RT_TRACE
#define INCLUDE_RT_TRACE


#include "rt_common.glsl"

#define RT_MAX_CELLS 128
#define RT_EPS 1e-4


struct RTHit {
    float t;
    uint quad;
    uint tri;
    vec2 bary;
    vec3 normal;
    bool translucent;
    bool water;
};


float rayExitDist(in vec3 ro, in vec3 rd, in float maxDist) {
    vec3 safeRd = mix(rd, vec3(1e-7), lessThan(abs(rd), vec3(1e-7)));
    vec3 tFar = (sign(safeRd) * maxDist - ro) / safeRd;
    return min(min(tFar.x, tFar.y), tFar.z);
}


void rtGetQuad(in uint q, out vec3 p[4]) {
    ivec2 b = rtQuadTexel(q);
    p[0] = rtUnpackLocal(imageLoad(vertexPositions, b).xy);
    p[1] = rtUnpackLocal(imageLoad(vertexPositions, b + ivec2(1, 0)).xy);
    p[2] = rtUnpackLocal(imageLoad(vertexPositions, b + ivec2(0, 1)).xy);
    p[3] = rtUnpackLocal(imageLoad(vertexPositions, b + ivec2(1, 1)).xy);
}

void rtHitSurface(in RTHit h, out vec2 uv, out vec3 tint, out vec2 light) {
    ivec2 b = rtQuadTexel(h.quad);
    uint c1 = (h.tri == 0u)? 1u : 2u;
    uint c2 = (h.tri == 0u)? 2u : 3u;
    vec2 uv0, uv1, uv2;
    vec3 t0, t1, t2;
    vec2 l0, l1, l2;
    rtUnpackAttr(imageLoad(vertexAttributes, b).xy, uv0, t0, l0);
    rtUnpackAttr(imageLoad(vertexAttributes, b + rtCornerOffset(c1)).xy, uv1, t1, l1);
    rtUnpackAttr(imageLoad(vertexAttributes, b + rtCornerOffset(c2)).xy, uv2, t2, l2);
    float w0 = 1.0 - h.bary.x - h.bary.y;
    uv = w0 * uv0 + h.bary.x * uv1 + h.bary.y * uv2;
    tint = w0 * t0 + h.bary.x * t1 + h.bary.y * t2;
    light = w0 * l0 + h.bary.x * l1 + h.bary.y * l2;
}


bool rtIntersectTri(in vec3 o, in vec3 d, in vec3 a, in vec3 b, in vec3 c, float tMax, out float t, out vec2 bary) {
    vec3 e1 = b - a;
    vec3 e2 = c - a;
    vec3 p = cross(d, e2);
    float det = dot(e1, p);
    t = 0.0;
    bary = vec2(0.0);
    if (abs(det) < 1e-10) return false;
    float inv = 1.0 / det;
    vec3 s = o - a;
    float u = dot(s, p) * inv;
    if (u < -1e-4 || u > 1.0001) return false;
    vec3 q = cross(s, e1);
    float v = dot(d, q) * inv;
    if (v < -1e-4 || u + v > 1.0001) return false;
    t = dot(e2, q) * inv;
    bary = vec2(u, v);
    return t > RT_EPS && t < tMax;
}

bool rtIntersectQuad(in uint q, in vec3 o, in vec3 d, inout RTHit hit) {
    vec3 p[4];
    rtGetQuad(q, p);

    bool found = false;
    float t;
    vec2 bary;

    for (uint tri = 0u; tri < 2u; tri++) {
        vec3 a = p[0];
        vec3 b = (tri == 0u)? p[1] : p[2];
        vec3 c = (tri == 0u)? p[2] : p[3];
        if (!rtIntersectTri(o, d, a, b, c, hit.t, t, bary)) continue;

        RTHit h = hit;
        h.t = t;
        h.quad = q;
        h.tri = tri;
        h.bary = bary;

        #ifdef RT_ATLAS_SAMPLER
            vec2 uv; vec3 tint; vec2 light;
            rtHitSurface(h, uv, tint, light);
            if (textureLod(RT_ATLAS_SAMPLER, uv, 0.0).a < 0.1) continue;
        #endif

        vec3 n = normalize(cross(b - a, c - a));
        h.normal = (dot(n, d) > 0.0)? -n : n;
        hit = h;
        found = true;
    }
    return found;
}


bool rtTraceSection(in uint root, in vec3 o, in vec3 d, in vec3 inv, in bool anyHit, inout RTHit hit) {
    bool found = false;
    uint node = root;
    while (node != RT_NONE) {
        uvec4 nd = imageLoad(bvhNodes, rtNodeTexel(node));

        vec3 bmin, bmax;
        rtDecodeBox(nd.xy, bmin, bmax);
        vec3 t0 = (bmin - o) * inv;
        vec3 t1 = (bmax - o) * inv;
        vec3 tlo = min(t0, t1);
        vec3 thi = max(t0, t1);
        float tn = max(max(tlo.x, tlo.y), max(tlo.z, 0.0));
        float tf = min(min(thi.x, thi.y), min(thi.z, hit.t));

        if (tn <= tf) {
            if ((nd.w & RT_LEAF_BIT) != 0u) {
                if (rtIntersectQuad(nd.w & ~RT_LEAF_BIT, o, d, hit)) {
                    found = true;
                    if (anyHit) return true;
                }
                node = nd.z;
            } else {
                node = nd.w;
            }
        } else {
            node = nd.z;
        }
    }
    return found;
}

bool rtBoxHit(in uvec2 w, in vec3 o, in vec3 inv, in float tHit) {
    vec3 bmin, bmax;
    rtDecodeBox(w, bmin, bmax);
    vec3 t0 = (bmin - o) * inv;
    vec3 t1 = (bmax - o) * inv;
    vec3 tlo = min(t0, t1);
    vec3 thi = max(t0, t1);
    float tn = max(max(tlo.x, tlo.y), max(tlo.z, 0.0));
    float tf = min(min(thi.x, thi.y), min(thi.z, tHit));
    return tn <= tf;
}
 
 
bool rtTraceCore(in vec3 origin, in vec3 dir, in float tMax, in bool anyHit, out RTHit hit) {
    hit.t = tMax;
    hit.translucent = false;
    hit.water = false;
    hit.quad = 0xFFFFFFFFu;
    hit.tri = 0u;
    hit.bary = vec2(0.0);
    hit.normal = vec3(0.0);
 
    vec3 P = origin + cameraPositionFract + vec3(cameraPositionInt & 15);
    ivec3 camSec = cameraPositionInt >> 4;
 
    ivec3 cell = ivec3(floor(P * (1.0 / 16.0)));
    vec3 sd = vec3(greaterThanEqual(dir, vec3(0.0))) * 2.0 - 1.0;
    vec3 inv = sd / max(abs(dir), vec3(1e-7));
    ivec3 stp = ivec3(sd);
    vec3 tDelta = abs(inv) * 16.0;
    vec3 tNext = (vec3(cell + max(stp, ivec3(0))) * 16.0 - P) * inv;
 
    bool found = false;
    for (int i = 0; i < RT_MAX_CELLS; i++) {
        if (abs(cell.x) > RT_RADIUS || abs(cell.z) > RT_RADIUS) break;
 
        ivec3 sc = camSec + cell;
        int ly = sc.y - RT_MIN_SECTION_Y;
        if ((ly < 0 && stp.y < 0) || (ly >= RT_SECTIONS_Y && stp.y > 0)) break;
 
        float tExit = min(min(tNext.x, tNext.y), tNext.z);
 
        if (ly >= 0 && ly < RT_SECTIONS_Y) {
            uvec2 r = TriCounter.sectionRange[rtSectionSlot(sc)];
            if (r.y > r.x) {
                vec3 o = P - vec3(cell) * 16.0;
                bool sectionHit = rtTraceSection(2u * r.x, o, dir, inv, anyHit, hit);

                if (sectionHit) {
                    found = true;
                    if (anyHit) return true;
                }
            }
        }
 
        if (tExit >= hit.t) break;
 
        if (tNext.x <= tNext.y && tNext.x <= tNext.z) {
            cell.x += stp.x;
            tNext.x += tDelta.x;
        } else if (tNext.y <= tNext.z) {
            cell.y += stp.y;
            tNext.y += tDelta.y;
        } else {
            cell.z += stp.z;
            tNext.z += tDelta.z;
        }
    }
    return found;
}


bool rtTrace(in vec3 origin, in vec3 dir, in float tMax, in bool anyHit, out RTHit hit) {
    bool found = rtTraceCore(origin, dir, tMax, anyHit, hit);
    if (found && !anyHit) {
        uint f = imageLoad(vertexPositions, rtQuadTexel(hit.quad)).y >> 30u;
        hit.translucent = (f & 1u) == 0u;
        hit.water = (f & 2u) != 0u;
    }
    return found;
}

bool rtTraceClosest(vec3 origin, vec3 dir, float tMax, out RTHit hit) {
    return rtTrace(origin, dir, tMax, false, hit);
}

bool rtTraceAny(vec3 origin, vec3 dir, float tMax) {
    RTHit h;
    return rtTrace(origin, dir, tMax, true, h);
}


#endif