#version 430

#include "lib/settings.glsl"
#ifdef RTX_FEATURES
    #include "lib/rt_common.glsl"


    layout(local_size_x = 256) in;
    #include "lib/rt_workgroups.glsl"

#ifdef BVH_REUSE
    layout(std430, binding = 1) restrict readonly buffer DirtyKeys { uint dirtyKeys[]; };
    layout(std430, binding = 2) restrict readonly buffer DirtyVals { uint dirtyVals[]; };
    layout(std430, binding = 8) restrict writeonly buffer SortedKeys { uint sortedKeys[]; };
    layout(std430, binding = 9) restrict writeonly buffer SortedVals { uint sortedVals[]; };

    uint spread6(in uint v) {
        v = (v | (v << 8u)) & 0x300Fu;
        v = (v | (v << 4u)) & 0x30C3u;
        v = (v | (v << 2u)) & 0x9249u;
        return v;
    }

    uint currentQuadKey(in uint quad) {
        ivec2 b = rtQuadTexel(quad);
        uvec2 t0 = imageLoad(vertexPositions, b).xy;
        uvec2 t1 = imageLoad(vertexPositions, b + ivec2(1, 0)).xy;
        uvec2 t2 = imageLoad(vertexPositions, b + ivec2(0, 1)).xy;
        uvec2 t3 = imageLoad(vertexPositions, b + ivec2(1, 1)).xy;

        uint s0 = (t0.y >> 16u) & 0x3FFFu;
        uint s1 = (t1.y >> 16u) & 0x3FFFu;
        uint s2 = (t2.y >> 16u) & 0x3FFFu;
        uint s3 = (t3.y >> 16u) & 0x3FFFu;
        bool bad = s0 >= RT_SECTION_COUNT || s0 != s1 || s0 != s2 || s0 != s3;

        vec3 c = 0.5 * (rtUnpackLocal(t0) + rtUnpackLocal(t2));
        uvec3 q = uvec3(clamp((c + 2.0) * (64.0 / 20.0), 0.0, 63.0));
        uint morton = spread6(q.x) | (spread6(q.y) << 1u) | (spread6(q.z) << 2u);
        return bad? 0xFFFFFFFFu : ((s0 << 18u) | morton);
    }

    uint cachedKey(in uint i) {
        return TriCounter.sortCacheBank == 0u
            ? TriCounter.sortCacheKeysA[i]
            : TriCounter.sortCacheKeysB[i];
    }

    void writeCacheKey(in uint i, in uint key) {
        if (TriCounter.sortCacheBank == 0u) TriCounter.sortCacheKeysB[i] = key;
        else TriCounter.sortCacheKeysA[i] = key;
    }

    void writeSorted(in uint dst, in uint key, in uint val) {
        sortedKeys[dst] = key;
        sortedVals[dst] = val;
        writeCacheKey(dst, key);
    }
#else
    layout(std430, binding = 1) restrict readonly buffer SortKeys { uint keys[]; };
#endif


    void main() {
        uint i = gl_GlobalInvocationID.x;
#ifdef BVH_REUSE
        if (i < TriCounter.dirtyQuadCount) {
            uint key = dirtyKeys[i];
            uint val = dirtyVals[i];
            uint section = key >> 18u;
            uint dst;

            if (section < RT_SECTION_COUNT) {
                uvec2 dirtyRange = TriCounter.sectionDirtyRange[section];
                dst = TriCounter.sectionRange[section].x + (i - dirtyRange.x);
            } else {
                dst = TriCounter.validQuadCount + (i - TriCounter.dirtyValidQuadCount);
            }
            writeSorted(dst, key, val);
        }

        if (i >= TriCounter.quadCount) return;
        uint key = currentQuadKey(i);
        uint section = key >> 18u;
        if (section >= RT_SECTION_COUNT || !sectionSortMatches(section)) return;

        uvec2 oldRange = TriCounter.sectionSortRange[section];
        uint left = oldRange.x;
        uint right = oldRange.y;
        while (left < right) {
            uint mid = left + ((right - left) >> 1u);
            if (cachedKey(mid) < key) left = mid + 1u;
            else right = mid;
        }
        if (left >= oldRange.y || cachedKey(left) != key) return;

        uint rank = atomicAdd(TriCounter.sortCacheRanks[left], 1u);
        uint dst = TriCounter.sectionRange[section].x +
            (left - oldRange.x) + rank;
        writeSorted(dst, key, i);
#else
        uint n = TriCounter.quadCount;
        if (i >= n) return;

        uint s = keys[i] >> 18u;
        if (s >= RT_SECTION_COUNT) return;

        if (i == 0u || (keys[i - 1u] >> 18u) != s) TriCounter.sectionRange[s].x = i;
        if (i + 1u == n || (keys[i + 1u] >> 18u) != s) {
            TriCounter.sectionRange[s].y = i + 1u;
            atomicOr(TriCounter.sectionOccupied[s >> 5u], 1u << (s & 31u));
        }
        if (hashMatches(s)) return;
#endif
    }
#else
    void main() {}
#endif