#version 430 compatibility

#define BLOCK_SHADOW_DENOISER
#include "/lib/denoise.glsl"


layout (local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
const vec2 workGroupsRender = vec2(1.0, 1.0);


#define ATROUS_STEP 2

#define SIGMA_N 48.0
#define SIGMA_L 3.0


layout(rgba16f, binding = 1) uniform restrict writeonly image2D colorimg13;


const float K[3] = float[](1.0, 2.0 / 3.0, 1.0 / 6.0);


vec4 loadCurrentAccum(in ivec2 px) {
    return even? texelFetch(blockAccumASampler, px, 0) : texelFetch(blockAccumBSampler, px, 0);
}

vec4 loadCurrentAux(in ivec2 px) {
    return even? texelFetch(blockAuxASampler, px, 0) : texelFetch(blockAuxBSampler, px, 0);
}


void main() {
    ivec2 px = ivec2(gl_GlobalInvocationID.xy);
    ivec2 size = ivec2(viewSize);
    if (any(greaterThanEqual(px, size))) return;
    vec2 texcoord = (vec2(px) + 0.5) / viewSize;

    ivec2 maxP = size - 1;
    vec4 c0 = loadCurrentAccum(px);
    vec4 translucentData = texelFetch(colortex6, px, 0);
    float depth = getDenoiseDepth(px, translucentData);
    bool translucent = hasTranslucentSurface(translucentData);

    if (depth >= 1.0 || depth < 0.56) {
        imageStore(colorimg13, px, vec4(c0.rgb, 0.0));
        return;
    }

    vec3 n = getDenoiseNormal(px, translucentData);
    vec3 pos = getViewPos(texcoord, depth);
    float dist = length(pos);
    float lum0 = luma(c0.rgb);

    float var = 0.0;
    for (int y = -1; y <= 1; y++)
    for (int x = -1; x <= 1; x++) {
        float k = (x == 0? 0.5 : 0.25) * (y == 0? 0.5 : 0.25);
        ivec2 q = clamp(px + ivec2(x, y), ivec2(0), maxP);
        vec3 cq = loadCurrentAccum(q).rgb;
        float m2 = loadCurrentAux(q).a;
        float lum = luma(cq);
        var += k * max(m2 - lum * lum, 0.0);
    }
    float sigmaL = SIGMA_L * sqrt(max(var, 0.0)) + 1e-4;

    vec3 sum = vec3(0);
    float vsum = 0.0, wsum = 0.0;

    for (int y = -2; y <= 2; y++) {
        for (int x = -2; x <= 2; x++) {
            ivec2 q = px + ivec2(x, y) * ATROUS_STEP;
            if (any(lessThan(q, ivec2(0))) || any(greaterThan(q, maxP))) continue;
            vec4 translucentDataQ = texelFetch(colortex6, q, 0);
            bool translucentQ = hasTranslucentSurface(translucentDataQ);
            if (translucentQ != translucent) continue;

            vec4 cq = loadCurrentAccum(q);
            float dq = getDenoiseDepth(q, translucentDataQ);
            if (dq >= 1.0 || dq < 0.56) continue;

            vec3 posq = getViewPos((vec2(q) + 0.5) / viewSize, dq);
            float wN = pow(clamp(dot(n, getDenoiseNormal(q, translucentDataQ)), 0.0, 1.0), SIGMA_N);
            float wZ = exp(-abs(dot(n, posq - pos)) / (0.01 * dist + 0.02));
            float wL = exp(-abs(lum0 - luma(cq.rgb)) / sigmaL);

            float w = K[abs(x)] * K[abs(y)] * wN * wZ * wL;
            sum += w * cq.rgb;
            float lumq = luma(cq.rgb);
            float varianceQ = max(loadCurrentAux(q).a - lumq * lumq, 0.0);
            vsum += w * w * varianceQ;
            wsum += w;
        }
    }

    wsum = max(wsum, 1e-5);
    imageStore(colorimg13, px, vec4(sum / wsum, vsum / (wsum * wsum)));
}