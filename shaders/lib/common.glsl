#ifndef INCLUDE_COMMON
#define INCLUDE_COMMON


uniform sampler2D colortex0;  // albedo
uniform sampler2D colortex1;  // view space normal
uniform sampler2D colortex2;  // lightmap
uniform sampler2D colortex3;  // pbr data
uniform sampler2D colortex4;  // reflection weight
uniform sampler2D colortex5;  // translucent tint
uniform sampler2D colortex6;  // translucent normal
uniform sampler2D colortex7;  // reflection depth
uniform sampler2D colortex8;  // texture atlas
uniform sampler2D colortex9;  // normal atlas
uniform sampler2D colortex10; // specular atlas
uniform sampler2D colortex11; // current shadows
uniform sampler2D colortex12; // ambient lighting
uniform sampler2D colortex13; // block shadows
uniform sampler2D colortex14; // block lighting

uniform sampler2D depthtex0;
uniform sampler2D depthtex1;

uniform sampler2D shadowtex0;
uniform sampler2D shadowtex1;

uniform sampler2D shadowcolor0;

uniform sampler2D skyLutSampler;

uniform sampler2D entityAtlasSampler;
uniform isampler2D triangleTestSampler;

uniform sampler2D sceneAccumSampler;
uniform sampler2D sceneAuxSampler;

uniform sampler2D shadowAccumASampler;
uniform sampler2D shadowAuxASampler;
uniform sampler2D shadowAccumBSampler;
uniform sampler2D shadowAuxBSampler;

uniform sampler2D blockAccumASampler;
uniform sampler2D blockAuxASampler;
uniform sampler2D blockAccumBSampler;
uniform sampler2D blockAuxBSampler;

uniform sampler2D noisetex;


uniform mat4 shadowProjection;
uniform mat4 shadowModelView;
uniform mat4 gbufferProjection;
uniform mat4 gbufferModelView;

uniform mat4 gbufferModelViewInverse;
uniform mat4 gbufferProjectionInverse;

uniform mat4 gbufferPreviousModelView;
uniform mat4 gbufferPreviousProjection;


uniform int frameCounter;
uniform float frameTimeCounter; 

uniform vec3 cameraPosition;
uniform vec3 previousCameraPosition;
uniform ivec3 cameraPositionInt;
uniform vec3 cameraPositionFract;

uniform bool firstPersonCamera;
uniform bool isRightHanded;
uniform int heldBlockLightValue;
uniform int heldBlockLightValue2;
uniform vec3 eyePosition;
uniform vec3 playerBodyVector;

uniform vec3 upPosition;
uniform vec3 sunPosition;
uniform vec3 moonPosition;
uniform vec3 shadowLightPosition;

uniform vec3 fogColor;
uniform float far;

uniform float viewWidth;
uniform float viewHeight;


uniform int moonPhase;
uniform float moonPhaseMult;
uniform float nightFactor;
uniform vec3 sunDirW;
uniform vec3 moonDirW;

uniform float sunMuS;
uniform float moonMuS;
uniform float sunLightFade;
uniform float moonLightFade;
uniform float moonSkyIntensity;
uniform float moonWashFactor;
uniform float skyY0;
uniform vec2 moonSpin;

uniform bool even;


#define viewSize vec2(viewWidth, viewHeight)


const float PI = 3.14159265359;
const float TAU = 6.28318530718;
const float INV_PI = 0.31830988618;
const float TWO_INV_PI = 0.636619772;


struct Atmosphere {
    vec3 betaRayleigh;
    float betaMie;
    float mieG;
    float rayleighHeight;
    float mieHeight;
    float atmosphereHeight;
};


struct Vertex {
    uint xy;
    uint zw;
};


float luma(in vec3 c) {return dot(c, vec3(0.2126, 0.7152, 0.0722));}

vec3 projectAndDivide(in mat4 projectionMatrix, in vec3 position){
    vec4 homPos = projectionMatrix * vec4(position, 1);
    return homPos.xyz / homPos.w;
}


vec3 getNormal(in ivec2 px) {
    return normalize(texelFetch(colortex1, px, 0).xyz * 2.0 - 1.0);
}

float getRoughness(in ivec2 px) {
    return sqrt(texelFetch(colortex3, px, 0).r);
}


bool isEmissive(in int blockId) { return (blockId >= 10032) && (blockId <= 10063); }


#endif