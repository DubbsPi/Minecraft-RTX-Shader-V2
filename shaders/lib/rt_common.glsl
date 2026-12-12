#ifndef INCLUDE_RT_COMMON
#define INCLUDE_RT_COMMON


#include "common.glsl"
#include "settings.glsl"
#include "vertex_util.glsl"


#define RT_MIN_SECTION_Y (-4)
#define RT_SECTIONS_Y 24
#define RT_BAD_SECTION 16383u
#if (2 * RT_RADIUS + 1) * (2 * RT_RADIUS + 1) * RT_SECTIONS_Y > 15000
    #error RT_RADIUS too large for 15000 sections / 14 key bits
#endif


#if MAX_QUADS == 4194304
    #define RT_IMG 4096
#elif MAX_QUADS == 2359296
    #define RT_IMG 3072
#elif MAX_QUADS == 1048576
    #define RT_IMG 2048
#elif MAX_QUADS == 589824
    #define RT_IMG 1536
#elif MAX_QUADS == 262144
    #define RT_IMG 1024
#endif
#define RT_QUAD_ROW (RT_IMG / 2)


const uint RT_LEAF_BIT = 0x80000000u;
const uint RT_NONE = 0xFFFFFFFFu;


#if defined RT_CAPTURE
    layout(rg32ui, binding = 0) uniform writeonly restrict uimage2D vertexPositions;
    layout(rg32ui, binding = 1) uniform writeonly restrict uimage2D vertexAttributes;
#else
    layout(rg32ui, binding = 0) uniform readonly restrict uimage2D vertexPositions;
    layout(rg32ui, binding = 1) uniform readonly restrict uimage2D vertexAttributes;
#endif

#if defined RT_NODES_WRITE
    layout(rgba32ui, binding = 2) uniform coherent uimage2D bvhNodes;
#elif !defined RT_CAPTURE
    layout(rgba32ui, binding = 2) uniform readonly restrict uimage2D bvhNodes;
#endif

#ifdef RT_BVH4
    #if defined RT_WIDE_WRITE
        layout(rgba32ui, binding = 5) uniform writeonly restrict uimage2D bvhWide;
    #elif !defined RT_CAPTURE
        layout(rgba32ui, binding = 5) uniform readonly restrict uimage2D bvhWide;
    #endif
#endif


ivec2 rtQuadTexel(in uint q) {
    return ivec2(int(q % uint(RT_QUAD_ROW)), int(q / uint(RT_QUAD_ROW))) * 2;
}

ivec2 rtCornerOffset(in uint c) {
    return ivec2(int(c & 1u), int(c >> 1u));
}

ivec2 rtNodeTexel(uint n) {
    return ivec2(int(n % uint(RT_IMG)), int(n / uint(RT_IMG)));
}


uvec3 rtPackLocal(in vec3 p) {
    return uvec3(clamp((p + 8.0) * 2048.0 + 0.5, 0.0, 65535.0));
}

vec3 rtUnpackLocal(in uvec2 t) {
    return vec3(float(t.x & 0xFFFFu), float(t.x >> 16u), float(t.y & 0xFFFFu)) * 0.00048828125 - 8.0;
}


uvec2 rtPackAttr(in vec2 uv, in vec3 color, in vec2 light) {
    uvec2 l = uvec2(clamp(light, 0.0, 1.0) * 15.0 + 0.5);
    const float inv255 = 1.0 / 255.0;
    float lb = float(l.x | (l.y << 4u)) * inv255;
    return uvec2(packUnorm2x16(uv), packUnorm4x8(vec4(color, lb)));
}

void rtUnpackAttr(in uvec2 a, out vec2 uv, out vec3 color, out vec2 light) {
    uv = unpackUnorm2x16(a.x);
    vec4 c = unpackUnorm4x8(a.y);
    color = c.rgb;
    uint lb = uint(c.a * 255.0 + 0.5);
    light = vec2(float(lb & 15u), float(lb >> 4u)) * 0.0666666667;
}


uint rtPackBox(in uvec3 q) {
    return q.x | (q.y << 10u) | (q.z << 20u);
}

uvec3 rtUnpackBox(in uint v) {
    return uvec3(v & 1023u, (v >> 10u) & 1023u, (v >> 20u) & 1023u);
}

uvec3 rtQuantize(in vec3 p) {
    return uvec3(clamp(floor((p + 8.0) * 32.0), 0.0, 1023.0));
}

void rtDecodeBox(in uvec2 w, out vec3 bmin, out vec3 bmax) {
    bmin = vec3(rtUnpackBox(w.x)) * 0.03125 - 8.0;
    bmax = (vec3(rtUnpackBox(w.y)) + 1.0) * 0.03125 - 8.0;
}


// Section grid
int rtMod(in int a, in int b) { return ((a % b) + b) % b; }

uint rtSectionSlot(in ivec3 s) {
    ivec3 g = ivec3(2 * RT_RADIUS + 1, RT_SECTIONS_Y, 2 * RT_RADIUS + 1);
    ivec3 w = ivec3(rtMod(s.x, g.x), rtMod(s.y - RT_MIN_SECTION_Y, g.y), rtMod(s.z, g.z));
    return uint(w.x + g.x * (w.y + g.y * w.z));
}

uint rtSectionSlotChecked(in ivec3 s) {
    ivec3 d = s - (cameraPositionInt >> 4);
    int ly = s.y - RT_MIN_SECTION_Y;
    if (abs(d.x) > RT_RADIUS || abs(d.z) > RT_RADIUS || ly < 0 || ly >= RT_SECTIONS_Y) return RT_BAD_SECTION;
    return rtSectionSlot(s);
}


#endif