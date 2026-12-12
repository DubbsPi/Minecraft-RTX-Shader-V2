#version 430 compatibility

#include "lib/common.glsl"


in vec2 texcoord;

/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outColor;


vec3 acesTonemap(in vec3 color) {
    const float a = 2.51f;
    const float b = 0.03f;
    const float c = 2.43f;
    const float d = 0.59f;
    const float e = 0.14f;
    return clamp((color * (a * color + b)) / (color * (c * color + d) + e), 0.0f, 1.0f);
}

float bayerDither(in vec2 p) {
    int x = int(p.x) & 3;
    int y = int(p.y) & 3;
    
    int i = x + y * 4;
    
    const float pattern[16] = float[16](
        0.0 / 16.0, 8.0 / 16.0, 2.0 / 16.0, 10.0 / 16.0,
        12.0 / 16.0, 4.0 / 16.0, 14.0 / 16.0, 6.0 / 16.0,
        3.0 / 16.0, 11.0 / 16.0, 1.0 / 16.0, 9.0 / 16.0,
        15.0 / 16.0, 7.0 / 16.0, 13.0 / 16.0, 5.0 / 16.0
    );
    
    return pattern[i] - 0.5;
}


void main() {
    vec3 scene = texture(colortex0, texcoord).rgb;
    vec3 layer = texture(colortex4, texcoord).rgb;
    vec3 translucentNormal = texture(colortex6, texcoord).xyz;
    bool hasTranslucentLayer = dot(translucentNormal, translucentNormal) >= 0.25;
    vec3 color = hasTranslucentLayer? layer : scene + layer;

    // Tonemap + gamma
    color = acesTonemap(color);
    color = pow(color, vec3(0.454545454545));

    // Dithering
    float dither = bayerDither(gl_FragCoord.xy);
    const float ditherDepth = 1.0 / 255.0;
    color += dither * ditherDepth;

    outColor = vec4(color, 1);
}